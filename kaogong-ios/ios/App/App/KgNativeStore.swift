// KgNativeStore.swift
// 拟入仓路径: kaogong-ios/ios/App/App/KgNativeStore.swift
// 原生重构 P0 子任务 B: iOS SwiftUI + GRDB 数据层(个人自用)。
// 说明:
// - 本文件独立新增,不改 NativeApp.swift;集成点见同目录 WIRING.md。
// - 表结构与共享 schema 一致(meta/questions/lessons/lesson_steps/content_items/review_cards/progress)。
// - 所有题混主题库按 module/sub 分页取题;不设任何单独地区入口。
// - FSRS 部分为试点纯函数(pilot),非完整 FSRS 参数模型;现行到期仍以 1/3/7/14 固定档为准,
//   试点结果只作影子记录,未经批准不改变到期日。
// - 未编译、未真机验证(见 CHECKS.md)。
// - 依赖 GRDB.swift(https://github.com/groue/GRDB.swift),MIT License,
//   Copyright (c) Gwendal Roué;个人自用,保留此署名。

import Foundation
import GRDB

// MARK: - Record 结构体(列名与共享 schema 一一对应)

/// meta(key, value):键值元数据,如时政缓存 etag / 拉取时间(epoch 秒文本)、题包版本。与共享 schema 一致,只有两列。
struct KgMeta: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "meta"
    var key: String
    var value: String?
    enum CodingKeys: String, CodingKey {
        case key, value
    }
}

/// questions(id, module, sub, stem, options_json, answer, analysis, source, license, scored, difficulty, updated_at)
/// id 用文本主键:主库题号与题包题号统一成字符串,避免两套编号撞号。
/// options_json:选项数组的 JSON 文本,如 ["甲","乙","丙","丁"];answer:正解标识文本(口径由导入器统一,全库一致);updated_at 为 epoch 秒。
/// scored:是否进计分池(未经双盲解+门禁的候选题必须为 false)。
struct KgQuestion: Codable, FetchableRecord, PersistableRecord, Identifiable {
    static let databaseTableName = "questions"
    var id: String
    var module: String
    var sub: String?
    var stem: String
    var optionsJson: String
    var answer: String
    var analysis: String?
    var source: String?
    var license: String?
    var scored: Bool
    var difficulty: Double?
    var updatedAt: Int64?
    enum CodingKeys: String, CodingKey {
        case id, module, sub, stem, answer, analysis, source, license, scored, difficulty
        case optionsJson = "options_json"
        case updatedAt = "updated_at"
    }
    /// 选项数组(解析 options_json;解析失败返回空数组,调用方应把空选项当残题隔离,不展示)。
    var options: [String] {
        guard let data = optionsJson.data(using: .utf8),
              let arr = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return arr
    }
}

/// lessons(id, seq, module, title, human_line, required, payload_json)
/// human_line:人话副标题(先说干嘛,术语后置);required:必修 true / 选修 false。
struct KgLesson: Codable, FetchableRecord, PersistableRecord, Identifiable {
    static let databaseTableName = "lessons"
    var id: String
    var seq: Int
    var module: String?
    var title: String
    var humanLine: String?
    var isRequired: Bool
    var payloadJson: String?
    enum CodingKeys: String, CodingKey {
        case id, seq, module, title
        case humanLine = "human_line"
        case isRequired = "required"
        case payloadJson = "payload_json"
    }
}

/// lesson_steps(lesson_id, seq, kind, payload_json)
/// kind 例:demo(看老师做)/tap(照点·二选一)/fill(半成品填空)/assemble(拼装模仿)/solo(独立短题)。
struct KgLessonStep: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "lesson_steps"
    var lessonId: String
    var seq: Int
    var kind: String
    var payloadJson: String?
    enum CodingKeys: String, CodingKey {
        case seq, kind
        case lessonId = "lesson_id"
        case payloadJson = "payload_json"
    }
}

/// content_items(id, kind, month, idx, date, title, body, source, url, payload_json)
/// kind 例:shizheng(每月时政)/fanwen(每日范文);month 形如 "2026-12";idx 为月内序号。
struct KgContentItem: Codable, FetchableRecord, PersistableRecord, Identifiable {
    static let databaseTableName = "content_items"
    var id: String
    var kind: String
    var month: String
    var idx: Int
    var date: String?
    var title: String
    var body: String?
    var source: String?
    var url: String?
    var payloadJson: String?
    enum CodingKeys: String, CodingKey {
        case id, kind, month, idx, date, title, body, source, url
        case payloadJson = "payload_json"
    }
}

/// review_cards(card_id, question_id, stability, difficulty, due_at, last_review_at, reps, lapses, state)
/// state 例:new/learning/review/relearning(与共享 schema CHECK 一致);due_at/last_review_at 为 epoch 秒。
struct KgReviewCard: Codable, FetchableRecord, PersistableRecord, Identifiable {
    static let databaseTableName = "review_cards"
    var cardId: String
    var questionId: String
    var stability: Double?
    var difficulty: Double?
    var dueAt: Int64?
    var lastReviewAt: Int64?
    var reps: Int
    var lapses: Int
    var state: String
    var id: String { cardId }
    enum CodingKeys: String, CodingKey {
        case stability, difficulty, reps, lapses, state
        case cardId = "card_id"
        case questionId = "question_id"
        case dueAt = "due_at"
        case lastReviewAt = "last_review_at"
    }
}

/// progress(key, value_json, updated_at):学习进度键值(JSON 文本),与同步层按 key 取新。
struct KgProgress: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "progress"
    var key: String
    var valueJson: String?
    var updatedAt: Int64?
    enum CodingKeys: String, CodingKey {
        case key
        case valueJson = "value_json"
        case updatedAt = "updated_at"
    }
}

// MARK: - FSRS 试点纯函数(pilot,非完整模型)

/// FSRS 试点:只借可提取率曲线形状做影子估算,不是完整 FSRS 参数模型
/// (无 17/19 参数拟合、无历史复习日志训练)。现行到期仍走 1/3/7/14 固定档;
/// 本组函数结果只写影子字段,未经批准不得改 due_at。
enum KgFsrsPilot {
    /// 可提取率 R = (1 + 19/81 * t/S)^-0.5,t=距上次复习天数,S=稳定性(天)。
    /// t<=0 返回 1;S<=0 返回 0(无稳定性视为已忘)。
    static func retrievability(elapsedDays t: Double, stability s: Double) -> Double {
        guard s > 0 else { return 0 }
        guard t > 0 else { return 1 }
        return pow(1.0 + 19.0 / 81.0 * t / s, -0.5)
    }

    /// 目标保持率下间隔天数:由上式反解 t = S * 81/19 * (R^-2 - 1)。R 夹到 0.70...0.97。
    static func intervalDays(stability s: Double, desiredRetention r: Double = 0.9) -> Double {
        guard s > 0 else { return 0 }
        let rr = min(max(r, 0.70), 0.97)
        return s * 81.0 / 19.0 * (pow(rr, -2.0) - 1.0)
    }

    /// 首次评分的初始稳定性(天),rating 1...4(again/hard/good/easy)。试点固定表,非拟合参数。
    static func initialStability(rating: Int) -> Double {
        switch rating {
        case 1: return 0.4
        case 2: return 0.9
        case 3: return 2.4
        default: return 5.8
        }
    }

    /// 试点稳定性更新:按 rating 放大/缩小,难度越高涨幅越小。结果夹到 0.1...3650 天。
    /// rating=1(again)大幅回落;lapses 由调用方累加,本函数不改卡状态。
    static func nextStability(stability s: Double, difficulty d: Double, rating: Int) -> Double {
        let base = s > 0 ? s : initialStability(rating: rating)
        let diffFactor = min(max((11.0 - d) / 10.0, 0.1), 1.0) // d=1 -> 1.0,d=10 -> 0.1
        let factor: Double
        switch rating {
        case 1: factor = 0.35
        case 2: factor = 1.0 + 0.35 * diffFactor
        case 3: factor = 1.0 + 0.90 * diffFactor
        default: factor = 1.0 + 1.60 * diffFactor
        }
        return min(max(base * factor, 0.1), 3650.0)
    }

    /// 试点难度更新:rating 越低难度上调,夹到 1...10。
    static func nextDifficulty(difficulty d: Double, rating: Int) -> Double {
        let delta: Double
        switch rating {
        case 1: delta = 0.8
        case 2: delta = 0.3
        case 3: delta = -0.1
        default: delta = -0.4
        }
        return min(max(d + delta, 1.0), 10.0)
    }
}

// MARK: - 数据层

/// GRDB 数据层:DatabasePool(WAL)+ DatabaseMigrator v1。
/// 线程:pool.read/write 自带并发保护;但大查询请勿在主线程同步调用,集成时用后台 Task 包一层。
/// @unchecked Sendable:DatabasePool 本身线程安全,本类无其它可变状态,供后台队列捕获。
final class KgNativeStore: @unchecked Sendable {
    let pool: DatabasePool

    /// 默认库文件:Application Support/kg-native.sqlite(不放 Documents,避免被文件共享暴露)。
    convenience init() throws {
        let dir = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true)
        try self.init(path: dir.appendingPathComponent("kg-native.sqlite").path)
    }

    init(path: String) throws {
        var config = Configuration()
        config.prepareDatabase { db in
            // WAL:读写不互斥,刷题写进度时列表查询不被堵;synchronous=NORMAL 为 WAL 常用档。
            try db.execute(sql: "PRAGMA journal_mode = WAL")
            try db.execute(sql: "PRAGMA synchronous = NORMAL")
            try db.execute(sql: "PRAGMA foreign_keys = ON")
        }
        pool = try DatabasePool(path: path, configuration: config)
        try Self.migrator.migrate(pool)
    }

    /// 内存库(模拟机走查/单测用;DatabasePool 不支持纯内存时由调用方改临时文件路径)。
    static func temporary() throws -> KgNativeStore {
        let path = NSTemporaryDirectory() + "kg-native-\(UUID().uuidString).sqlite"
        return try KgNativeStore(path: path)
    }

    // MARK: 迁移 v1(与共享 schema 一致;后续改表只加 v2,不改 v1)

    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            try db.create(table: "meta") { t in
                t.column("key", .text).primaryKey()
                t.column("value", .text)
            }
            try db.create(table: "questions") { t in
                t.column("id", .text).primaryKey()
                t.column("module", .text).notNull()
                t.column("sub", .text)
                t.column("stem", .text).notNull()
                t.column("options_json", .text).notNull()
                t.column("answer", .text).notNull()
                t.column("analysis", .text)
                t.column("source", .text)
                t.column("license", .text)
                t.column("scored", .boolean).notNull().defaults(to: false)
                t.column("difficulty", .double)
                t.column("updated_at", .integer)
            }
            try db.create(table: "lessons") { t in
                t.column("id", .text).primaryKey()
                t.column("seq", .integer).notNull()
                t.column("module", .text)
                t.column("title", .text).notNull()
                t.column("human_line", .text)
                t.column("required", .boolean).notNull().defaults(to: true)
                t.column("payload_json", .text)
            }
            try db.create(table: "lesson_steps") { t in
                t.column("lesson_id", .text).notNull()
                    .references("lessons", onDelete: .cascade)
                t.column("seq", .integer).notNull()
                t.column("kind", .text).notNull()
                t.column("payload_json", .text)
                t.primaryKey(["lesson_id", "seq"])
            }
            try db.create(table: "content_items") { t in
                t.column("id", .text).primaryKey()
                t.column("kind", .text).notNull()
                t.column("month", .text).notNull()
                t.column("idx", .integer).notNull().defaults(to: 0)
                t.column("date", .text)
                t.column("title", .text).notNull()
                t.column("body", .text)
                t.column("source", .text)
                t.column("url", .text)
                t.column("payload_json", .text)
            }
            try db.create(table: "review_cards") { t in
                t.column("card_id", .text).primaryKey()
                t.column("question_id", .text).notNull()
                    .references("questions", onDelete: .cascade)
                t.column("stability", .double)
                t.column("difficulty", .double)
                t.column("due_at", .integer)
                t.column("last_review_at", .integer)
                t.column("reps", .integer).notNull().defaults(to: 0)
                t.column("lapses", .integer).notNull().defaults(to: 0)
                t.column("state", .text).notNull().defaults(to: "new")
            }
            try db.create(table: "progress") { t in
                t.column("key", .text).primaryKey()
                t.column("value_json", .text)
                t.column("updated_at", .integer)
            }
            // 索引:分页/到期/内容列表的常用过滤组合
            try db.create(index: "idx_questions_module_sub_scored",
                          on: "questions", columns: ["module", "sub", "scored", "id"])
            try db.create(index: "idx_lessons_seq",
                          on: "lessons", columns: ["seq"])
            try db.create(index: "idx_content_items_kind_month_idx",
                          on: "content_items", columns: ["kind", "month", "idx"])
            try db.create(index: "idx_review_cards_due_at",
                          on: "review_cards", columns: ["due_at"])
            try db.create(index: "idx_review_cards_question_id",
                          on: "review_cards", columns: ["question_id"])
            // FTS5:题干+解析全文检索,与共享 schema 一致用 trigram 外部内容表+触发器。
            // 设备 SQLite 是否编入 trigram 需真机验证;1-2 字短词由调用方 LIKE 回退。
            try db.execute(sql: """
                CREATE VIRTUAL TABLE questions_fts USING fts5(
                    stem, analysis, content='questions', content_rowid='rowid',
                    tokenize='trigram');
                CREATE TRIGGER questions_fts_ai AFTER INSERT ON questions BEGIN
                    INSERT INTO questions_fts(rowid, stem, analysis)
                    VALUES (new.rowid, new.stem, new.analysis);
                END;
                CREATE TRIGGER questions_fts_ad AFTER DELETE ON questions BEGIN
                    INSERT INTO questions_fts(questions_fts, rowid, stem, analysis)
                    VALUES ('delete', old.rowid, old.stem, old.analysis);
                END;
                CREATE TRIGGER questions_fts_au AFTER UPDATE ON questions BEGIN
                    INSERT INTO questions_fts(questions_fts, rowid, stem, analysis)
                    VALUES ('delete', old.rowid, old.stem, old.analysis);
                    INSERT INTO questions_fts(rowid, stem, analysis)
                    VALUES (new.rowid, new.stem, new.analysis);
                END;
                """)
        }
        return migrator
    }

    // MARK: 分页 API

    private func clampPage(offset: Int, limit: Int) -> (offset: Int, limit: Int) {
        (offset: max(offset, 0), limit: min(max(limit, 1), 200))
    }

    /// 按模块(可带小类)分页取题。sub=nil 表示该模块全部小类。
    /// 只返回计分池题(scored=1):候选/隔离题不进刷题;需要看候选池时走单独的只读排查路径,不在此放开。
    /// 排序按 id 稳定分页;随机抽题由调用方在页内洗牌,正解位置洗牌也在展示层做。
    func questions(module: String, sub: String? = nil, offset: Int, limit: Int) throws -> [KgQuestion] {
        let page = clampPage(offset: offset, limit: limit)
        return try pool.read { db in
            try KgQuestion.fetchAll(db, sql: """
                SELECT * FROM questions
                WHERE module = :module AND scored = 1
                  AND (:sub IS NULL OR sub = :sub)
                ORDER BY id
                LIMIT :limit OFFSET :offset
                """, arguments: ["module": module, "sub": sub,
                                 "limit": page.limit, "offset": page.offset])
        }
    }

    /// FTS5 全文搜题干/解析。query 按整句短语匹配(内部转义引号),只返回计分池题,按相关度排序。
    /// 空查询返回空数组,不全表扫描。
    func searchFTS(_ query: String, offset: Int = 0, limit: Int = 50) throws -> [KgQuestion] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let page = clampPage(offset: offset, limit: limit)
        let phrase = "\"" + trimmed.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        return try pool.read { db in
            try KgQuestion.fetchAll(db, sql: """
                SELECT q.* FROM questions_fts
                JOIN questions q ON q.rowid = questions_fts.rowid
                WHERE questions_fts MATCH :phrase AND q.scored = 1
                ORDER BY questions_fts.rank
                LIMIT :limit OFFSET :offset
                """, arguments: ["phrase": phrase,
                                 "limit": page.limit, "offset": page.offset])
        }
    }

    /// 内容分页:时政/范文等按 kind(+month)取一页,月内按 idx 排。
    func contentPage(kind: String, month: String? = nil, offset: Int, limit: Int) throws -> [KgContentItem] {
        let page = clampPage(offset: offset, limit: limit)
        return try pool.read { db in
            try KgContentItem.fetchAll(db, sql: """
                SELECT * FROM content_items
                WHERE kind = :kind AND (:month IS NULL OR month = :month)
                ORDER BY month DESC, idx ASC, id ASC
                LIMIT :limit OFFSET :offset
                """, arguments: ["kind": kind, "month": month,
                                 "limit": page.limit, "offset": page.offset])
        }
    }

    /// 到期复习卡:due_at <= now,最早到期先出。due_at 为空的新卡不在此列(新卡走学习流,不进复测队列)。
    func dueCards(now: Int64 = Int64(Date().timeIntervalSince1970), limit: Int = 50) throws -> [KgReviewCard] {
        let page = clampPage(offset: 0, limit: limit)
        return try pool.read { db in
            try KgReviewCard.fetchAll(db, sql: """
                SELECT * FROM review_cards
                WHERE due_at IS NOT NULL AND due_at <= :now
                ORDER BY due_at ASC, card_id ASC
                LIMIT :limit
                """, arguments: ["now": now, "limit": page.limit])
        }
    }

    // MARK: 时政在线缓存

    /// 时政等在线内容落缓存:按 id upsert(不整表删,旧月份保留),并把 etag/拉取时间写 meta。
    /// meta 键:<kind>_etag、<kind>_fetched_at(epoch 秒文本),与安卓/共享 schema 示例一致。
    /// items 为空时不写任何东西(拿不到 kind,也避免把 etag 更新成"已是最新"却没数据),返回 0。
    /// 返回实际写入条数。调用方须给稳定 id(如 shizheng-2026-12-03),否则重复拉取会堆重复行。
    @discardableResult
    func upsertContentCache(etag: String?, fetchedAt: Date, items: [KgContentItem]) throws -> Int {
        guard let kind = items.first?.kind else { return 0 }
        let fetchedEpoch = String(Int64(fetchedAt.timeIntervalSince1970))
        return try pool.write { db in
            for item in items {
                try item.save(db) // 主键冲突即更新(PersistableRecord 非 mutating save)
            }
            if let etag {
                try KgMeta(key: "\(kind)_etag", value: etag).save(db)
            }
            try KgMeta(key: "\(kind)_fetched_at", value: fetchedEpoch).save(db)
            return items.count
        }
    }

    /// 读某类内容的缓存 etag(发 If-None-Match 用);无缓存返回 nil。
    func contentEtag(kind: String) throws -> String? {
        try pool.read { db in
            try KgMeta.fetchOne(db, key: "\(kind)_etag")?.value
        }
    }

    // MARK: 进度键值(集成时与现有同步层对接的最小面)

    func progressValue(key: String) throws -> String? {
        try pool.read { db in try KgProgress.fetchOne(db, key: key)?.valueJson }
    }

    func setProgress(key: String, valueJson: String, updatedAt: Int64 = Int64(Date().timeIntervalSince1970)) throws {
        try pool.write { db in
            try KgProgress(key: key, valueJson: valueJson, updatedAt: updatedAt).save(db)
        }
    }
}
