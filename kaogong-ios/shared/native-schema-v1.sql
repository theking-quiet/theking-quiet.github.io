-- native-schema-v1.sql
-- 河南考公 App 原生重构 P0：iOS (GRDB) / Android (Room) 共用 SQLite schema v1
-- 同表同列同类型；两端都以本文件为唯一事实源，ORM 实体只做映射，不各自发明字段。
-- FTS5 虚拟表与触发器无法由 Room/GRDB 实体完整表达，两端均以原始 SQL 执行本文件对应段落。
--
-- 连接级 PRAGMA（每条连接打开时设置，不写进迁移事务）：
--   PRAGMA journal_mode = WAL;      -- 读写并发、崩溃恢复更好；数据库文件旁会生成 -wal/-shm，
--                                   -- 备份/拷贝数据库时必须连同 -wal 一起处理或先 checkpoint。
--   PRAGMA synchronous = NORMAL;    -- WAL 下的常规搭配（断电极端情况下可能丢最后一个事务）。
--   PRAGMA foreign_keys = ON;       -- SQLite 默认关，必须每条连接显式开，外键才生效。
--   PRAGMA busy_timeout = 5000;     -- 并发写时等待而非立刻报 SQLITE_BUSY。
--
-- 约定：
--   * 所有 *_at / due_at / last_review_at 为 INTEGER，Unix epoch 秒（UTC）。
--   * *_json 为 TEXT 存 JSON 字符串；结构由应用层版本化，数据库不校验内部结构。
--   * questions.answer 为 TEXT（存选项下标字符串或字母，由导入器统一一种口径后全库一致，
--     导入真实题库前必须定版并在导入器里断言，不允许两种口径混存）。
--   * questions.scored 默认 0：未经门禁判定的题不进计分池（fail-closed）。
--   * content_items.month 为 'YYYY-MM'（可排序）；date 为 'YYYY-MM-DD'（区间日期取起始日，
--     原始区间字符串保留在 payload_json）。
--   * 本文件只建结构，不含任何数据；重复执行靠 IF NOT EXISTS 幂等，但正式迁移仍应按
--     user_version 分版本文件管理，不要靠改本文件做增量升级。

PRAGMA user_version = 1;

-- ---------------------------------------------------------------------------
-- meta：键值杂项（schema 标记、在线内容 etag/fetched_at、数据包版本等）
-- 例：('shizheng_etag', '"abc123"')、('shizheng_fetched_at', '1767225600')
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS meta (
    key   TEXT PRIMARY KEY,
    value TEXT
);

-- ---------------------------------------------------------------------------
-- questions：题库（目标规模：展示 51423 / 计分 48251）
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS questions (
    id           TEXT PRIMARY KEY,
    module       TEXT NOT NULL,
    sub          TEXT,
    stem         TEXT NOT NULL,
    options_json TEXT NOT NULL,
    answer       TEXT NOT NULL,
    analysis     TEXT,
    source       TEXT,
    license      TEXT,
    scored       INTEGER NOT NULL DEFAULT 0 CHECK (scored IN (0, 1)),
    difficulty   REAL,
    updated_at   INTEGER
);

-- 按模块/子模块刷题分页的主索引：WHERE module=? AND sub=? AND scored=1 ORDER BY id LIMIT ? OFFSET ?
-- 末列带 id 使 ORDER BY id 直接走索引序、免临时排序（模拟机 EXPLAIN 实测无 TEMP B-TREE）。
CREATE INDEX IF NOT EXISTS idx_questions_module_sub_scored
    ON questions (module, sub, scored, id);

-- ---------------------------------------------------------------------------
-- lessons / lesson_steps：66 课与课内步骤（payload_json 存步骤内容结构）
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS lessons (
    id           TEXT PRIMARY KEY,
    seq          INTEGER NOT NULL,
    module       TEXT,
    title        TEXT NOT NULL,
    human_line   TEXT,
    required     INTEGER NOT NULL DEFAULT 1 CHECK (required IN (0, 1)),
    payload_json TEXT
);

CREATE INDEX IF NOT EXISTS idx_lessons_seq ON lessons (seq);

CREATE TABLE IF NOT EXISTS lesson_steps (
    lesson_id    TEXT NOT NULL REFERENCES lessons (id) ON DELETE CASCADE,
    seq          INTEGER NOT NULL,
    kind         TEXT NOT NULL,
    payload_json TEXT,
    PRIMARY KEY (lesson_id, seq)
);

-- ---------------------------------------------------------------------------
-- content_items：时政（kind='shizheng'）/ 范文（kind='fanwen'）等按月内容
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS content_items (
    id           TEXT PRIMARY KEY,
    kind         TEXT NOT NULL CHECK (kind IN ('shizheng', 'fanwen')),
    month        TEXT NOT NULL,
    idx          INTEGER NOT NULL,
    date         TEXT,
    title        TEXT NOT NULL,
    body         TEXT,
    source       TEXT,
    url          TEXT,
    payload_json TEXT
);

-- 按月分页：WHERE kind=? AND month=? ORDER BY idx LIMIT ? OFFSET ?
CREATE INDEX IF NOT EXISTS idx_content_items_kind_month_idx
    ON content_items (kind, month, idx);

-- ---------------------------------------------------------------------------
-- review_cards：FSRS 复习卡（试点调度见 sim/build_and_test.py，非完整 FSRS 参数模型）
-- stability 单位为天；difficulty 取 FSRS 惯例 1..10；state: new/learning/review/relearning
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS review_cards (
    card_id        TEXT PRIMARY KEY,
    question_id    TEXT NOT NULL REFERENCES questions (id) ON DELETE CASCADE,
    stability      REAL,
    difficulty     REAL,
    due_at         INTEGER,
    last_review_at INTEGER,
    reps           INTEGER NOT NULL DEFAULT 0,
    lapses         INTEGER NOT NULL DEFAULT 0,
    state          TEXT NOT NULL DEFAULT 'new'
                   CHECK (state IN ('new', 'learning', 'review', 'relearning'))
);

-- 到期队列：WHERE due_at <= ? ORDER BY due_at
CREATE INDEX IF NOT EXISTS idx_review_cards_due_at ON review_cards (due_at);
-- 由题查卡（额外索引，规格外但两端共用，避免各自加）
CREATE INDEX IF NOT EXISTS idx_review_cards_question_id ON review_cards (question_id);

-- ---------------------------------------------------------------------------
-- progress：学习进度键值（value_json 存结构化进度，如课次位置、模块统计快照）
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS progress (
    key        TEXT PRIMARY KEY,
    value_json TEXT,
    updated_at INTEGER
);

-- ---------------------------------------------------------------------------
-- questions_fts：FTS5 全文检索（external content，内容存 questions 本表）
-- tokenize='trigram'：中文无空格分词，trigram 支持 >=3 个汉字的子串检索；
-- 1~2 字短词 trigram 搜不到，应用层须回退 LIKE '%词%'（题量 5 万级 LIKE 全表扫需实测耗时）。
-- 注意：questions.id 是 TEXT 主键，FTS 以隐式 rowid 关联（content_rowid='rowid'），
-- 因此 questions 不得改成 WITHOUT ROWID；导入器批量导入后应执行
--   INSERT INTO questions_fts(questions_fts) VALUES('rebuild');
-- 或依赖下方触发器逐行同步（二选一，批量导入时先停触发器再 rebuild 更快，须实测）。
-- 设备端 SQLite 是否编入 FTS5+trigram 需 iOS/Android 真机各自验证（本轮未验证）。
-- ---------------------------------------------------------------------------
CREATE VIRTUAL TABLE IF NOT EXISTS questions_fts USING fts5(
    stem,
    analysis,
    content = 'questions',
    content_rowid = 'rowid',
    tokenize = 'trigram'
);

CREATE TRIGGER IF NOT EXISTS trg_questions_fts_insert
AFTER INSERT ON questions BEGIN
    INSERT INTO questions_fts (rowid, stem, analysis)
    VALUES (new.rowid, new.stem, new.analysis);
END;

CREATE TRIGGER IF NOT EXISTS trg_questions_fts_delete
AFTER DELETE ON questions BEGIN
    INSERT INTO questions_fts (questions_fts, rowid, stem, analysis)
    VALUES ('delete', old.rowid, old.stem, old.analysis);
END;

CREATE TRIGGER IF NOT EXISTS trg_questions_fts_update
AFTER UPDATE OF stem, analysis ON questions BEGIN
    INSERT INTO questions_fts (questions_fts, rowid, stem, analysis)
    VALUES ('delete', old.rowid, old.stem, old.analysis);
    INSERT INTO questions_fts (rowid, stem, analysis)
    VALUES (new.rowid, new.stem, new.analysis);
END;
