// 河南考公 App 个人自用 · 原生重构 P0（安卓 Room 层）
// 拟入仓路径：kaogong-ios/android/app/src/main/java/com/kaogong/app/ai/KgNativeStore.kt
// 本文件只新增数据层，不改 NativeActivity.kt 现有 JSON 进度/同步逻辑；P0 阶段双写影子运行。
// 表/列/类型/可空性/索引以共享 schema 为唯一事实源：shared/native-schema-v1.sql；
// 列名 snake_case 与 iOS 一致，Kotlin 属性 camelCase + @ColumnInfo 映射。
// 约定（同共享 schema）：所有 *_at / due_at / last_review_at 为 INTEGER、Unix epoch 秒（UTC）；
// *_json 为 TEXT 存 JSON 原文；questions.answer 口径（下标字符串或字母）由导入器统一后全库一致。
// 红线：同步码 / API Key 绝不写入 meta / progress，本库只存题库、课程、内容、复习卡与学习进度。
package com.kaogong.app.ai

import android.content.Context
import androidx.room.ColumnInfo
import androidx.room.Dao
import androidx.room.Database
import androidx.room.Entity
import androidx.room.ForeignKey
import androidx.room.Index
import androidx.room.PrimaryKey
import androidx.room.Query
import androidx.room.RawQuery
import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.room.Upsert
import androidx.room.withTransaction
import androidx.sqlite.db.SimpleSQLiteQuery
import androidx.sqlite.db.SupportSQLiteDatabase
import androidx.sqlite.db.SupportSQLiteQuery
import kotlinx.coroutines.flow.Flow
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToLong

// ---------------------------------------------------------------------------
// 实体（7 张表：meta / questions / lessons / lesson_steps / content_items /
//        review_cards / progress；questions_fts 为原生 SQL 虚表，见文件末尾）
// 注：共享 DDL 里的 CHECK 约束（scored/required ∈{0,1}、kind、state 枚举）
// Room 注解无法表达，安卓侧由应用层写入前保证（fail-closed 默认值已对齐）；
// 若汇总要求两端 DDL 逐字一致，需改走原生 SQL 建表，见 WIRING.md 风险项。
// ---------------------------------------------------------------------------

/** 键值元信息：如 shizheng_etag、shizheng_fetched_at（epoch 秒文本）。共享 schema 中 meta 只有 key/value 两列。 */
@Entity(tableName = "meta")
data class KgMetaEntity(
    @PrimaryKey @ColumnInfo(name = "key") val key: String,
    @ColumnInfo(name = "value") val value: String? = null,
)

/**
 * 题库题目。所有题全混主题库、按 module/sub 刷，不设任何单独入口（靠 module/sub 字段区分即可）。
 * options_json：选项数组 JSON 原文；answer：正解标识，口径由导入器统一（下标字符串或字母，二选一全库一致）。
 * scored：是否进计分池，默认 0（未经门禁判定不进计分池，fail-closed）。
 * source/license：来源与许可证署名随题保留，不可丢弃。
 */
@Entity(
    tableName = "questions",
    indices = [
        Index(value = ["module", "sub", "scored", "id"], name = "idx_questions_module_sub_scored"),
    ],
)
data class KgQuestionEntity(
    @PrimaryKey @ColumnInfo(name = "id") val id: String,
    @ColumnInfo(name = "module") val module: String,
    @ColumnInfo(name = "sub") val sub: String? = null,
    @ColumnInfo(name = "stem") val stem: String,
    @ColumnInfo(name = "options_json") val optionsJson: String,
    @ColumnInfo(name = "answer") val answer: String,
    @ColumnInfo(name = "analysis") val analysis: String? = null,
    @ColumnInfo(name = "source") val source: String? = null,
    @ColumnInfo(name = "license") val license: String? = null,
    @ColumnInfo(name = "scored", defaultValue = "0") val scored: Boolean = false,
    @ColumnInfo(name = "difficulty") val difficulty: Double? = null,
    @ColumnInfo(name = "updated_at") val updatedAt: Long? = null,
)

/**
 * 课程（微课）。human_line 是给零基础看的人话一行说明（这节干嘛），每屏先给人话再给术语。
 * required 默认 1（必修）；payload_json 为课程结构化载荷原文，步骤明细拆到 lesson_steps。
 */
@Entity(
    tableName = "lessons",
    indices = [Index(value = ["seq"], name = "idx_lessons_seq")],
)
data class KgLessonEntity(
    @PrimaryKey @ColumnInfo(name = "id") val id: String,
    @ColumnInfo(name = "seq") val seq: Int,
    @ColumnInfo(name = "module") val module: String? = null,
    @ColumnInfo(name = "title") val title: String,
    @ColumnInfo(name = "human_line") val humanLine: String? = null,
    @ColumnInfo(name = "required", defaultValue = "1") val required: Boolean = true,
    @ColumnInfo(name = "payload_json") val payloadJson: String? = null,
)

/**
 * 课程步骤：看老师做 → 照点/二选一 → 半成品填空 → 拼装模仿 → 独立短题，kind 区分步骤类型。
 * 复合主键 (lesson_id, seq)，删课级联删步骤（外键同共享 DDL）。
 */
@Entity(
    tableName = "lesson_steps",
    primaryKeys = ["lesson_id", "seq"],
    foreignKeys = [
        ForeignKey(
            entity = KgLessonEntity::class,
            parentColumns = ["id"],
            childColumns = ["lesson_id"],
            onDelete = ForeignKey.CASCADE,
        ),
    ],
)
data class KgLessonStepEntity(
    @ColumnInfo(name = "lesson_id") val lessonId: String,
    @ColumnInfo(name = "seq") val seq: Int,
    @ColumnInfo(name = "kind") val kind: String,
    @ColumnInfo(name = "payload_json") val payloadJson: String? = null,
)

/**
 * 内容条目：每月时政（kind="shizheng"）/ 每日范文（kind="fanwen"），共享 DDL 以 CHECK 限定此二值。
 * month 为 "YYYY-MM"（可排序，NOT NULL）；idx 为同月内顺序；date 为 "YYYY-MM-DD"，
 * 区间日期取起始日、原始区间字符串保留在 payload_json。
 * url 为原文链接（App 内 WebView 打开，不跳浏览器）。
 */
@Entity(
    tableName = "content_items",
    indices = [
        Index(value = ["kind", "month", "idx"], name = "idx_content_items_kind_month_idx"),
    ],
)
data class KgContentItemEntity(
    @PrimaryKey @ColumnInfo(name = "id") val id: String,
    @ColumnInfo(name = "kind") val kind: String,
    @ColumnInfo(name = "month") val month: String,
    @ColumnInfo(name = "idx") val idx: Int,
    @ColumnInfo(name = "date") val date: String? = null,
    @ColumnInfo(name = "title") val title: String,
    @ColumnInfo(name = "body") val body: String? = null,
    @ColumnInfo(name = "source") val source: String? = null,
    @ColumnInfo(name = "url") val url: String? = null,
    @ColumnInfo(name = "payload_json") val payloadJson: String? = null,
)

/**
 * FSRS 试点复习卡（pilot / 影子运行，见 KgFsrsPilot）。
 * state 文本枚举：new / learning / review / relearning（同共享 DDL CHECK）。
 * stability 单位天、difficulty 1..10，均可空（新卡未评分为空）；
 * due_at / last_review_at 为 epoch 秒，可空。
 * question_id 外键到 questions、删题级联删卡（同共享 DDL；非题库卡不在 P0 范围）。
 */
@Entity(
    tableName = "review_cards",
    foreignKeys = [
        ForeignKey(
            entity = KgQuestionEntity::class,
            parentColumns = ["id"],
            childColumns = ["question_id"],
            onDelete = ForeignKey.CASCADE,
        ),
    ],
    indices = [
        Index(value = ["due_at"], name = "idx_review_cards_due_at"),
        Index(value = ["question_id"], name = "idx_review_cards_question_id"),
    ],
)
data class KgReviewCardEntity(
    @PrimaryKey @ColumnInfo(name = "card_id") val cardId: String,
    @ColumnInfo(name = "question_id") val questionId: String,
    @ColumnInfo(name = "stability") val stability: Double? = null,
    @ColumnInfo(name = "difficulty") val difficulty: Double? = null,
    @ColumnInfo(name = "due_at") val dueAt: Long? = null,
    @ColumnInfo(name = "last_review_at") val lastReviewAt: Long? = null,
    @ColumnInfo(name = "reps", defaultValue = "0") val reps: Int = 0,
    @ColumnInfo(name = "lapses", defaultValue = "0") val lapses: Int = 0,
    @ColumnInfo(name = "state", defaultValue = "'new'") val state: String = KgFsrsPilot.STATE_NEW,
)

/** 学习进度键值：value_json 为进度 JSON 原文，与现有快照字段同义，P0 双写影子；updated_at 为 epoch 秒。 */
@Entity(tableName = "progress")
data class KgProgressEntity(
    @PrimaryKey @ColumnInfo(name = "key") val key: String,
    @ColumnInfo(name = "value_json") val valueJson: String? = null,
    @ColumnInfo(name = "updated_at") val updatedAt: Long? = null,
)

// ---------------------------------------------------------------------------
// DAO
// ---------------------------------------------------------------------------

@Dao
interface KgMetaDao {
    @Query("SELECT * FROM meta WHERE `key` = :key")
    suspend fun get(key: String): KgMetaEntity?

    @Query("SELECT * FROM meta WHERE `key` = :key")
    fun observe(key: String): Flow<KgMetaEntity?>

    @Upsert
    suspend fun upsert(item: KgMetaEntity)

    @Upsert
    suspend fun upsertAll(items: List<KgMetaEntity>)

    @Query("DELETE FROM meta WHERE `key` = :key")
    suspend fun delete(key: String)
}

@Dao
interface KgQuestionDao {
    @Upsert
    suspend fun upsertAll(items: List<KgQuestionEntity>)

    @Query("SELECT * FROM questions WHERE id = :id")
    suspend fun byId(id: String): KgQuestionEntity?

    @Query("SELECT * FROM questions WHERE id IN (:ids)")
    suspend fun byIds(ids: List<String>): List<KgQuestionEntity>

    /**
     * 分页刷题：module 必填，sub 传 null 表示整个模块；scoredOnlyFlag=1 只取计分池。
     * ORDER BY id 保证分页稳定并走 idx_questions_module_sub_scored 序；
     * 随机出题在上层对 id 列表洗牌后 byIds，不要改这里的稳定排序。
     */
    @Query(
        """
        SELECT * FROM questions
        WHERE module = :module
          AND (:sub IS NULL OR sub = :sub)
          AND (:scoredOnlyFlag = 0 OR scored = 1)
        ORDER BY id ASC
        LIMIT :limit OFFSET :offset
        """,
    )
    suspend fun page(module: String, sub: String?, scoredOnlyFlag: Int, limit: Int, offset: Int): List<KgQuestionEntity>

    @Query(
        """
        SELECT COUNT(*) FROM questions
        WHERE module = :module
          AND (:sub IS NULL OR sub = :sub)
          AND (:scoredOnlyFlag = 0 OR scored = 1)
        """,
    )
    suspend fun count(module: String, sub: String?, scoredOnlyFlag: Int): Int

    /**
     * LIKE 子串搜索（回退路）：1~2 字短词 trigram FTS 搜不到、或设备无 FTS5 时用。
     * q 必须已经过 KgNativeStore.escapeLike 转义；中文子串 LIKE 可直接命中。
     * 5 万题量级全表 LIKE 耗时需真机实测，未实测前不宣称性能达标。
     */
    @Query(
        """
        SELECT * FROM questions
        WHERE (stem LIKE '%' || :q || '%' ESCAPE '\'
            OR analysis LIKE '%' || :q || '%' ESCAPE '\'
            OR module LIKE '%' || :q || '%' ESCAPE '\'
            OR sub LIKE '%' || :q || '%' ESCAPE '\')
          AND (:scoredOnlyFlag = 0 OR scored = 1)
        ORDER BY module ASC, id ASC
        LIMIT :limit OFFSET :offset
        """,
    )
    suspend fun searchLike(q: String, scoredOnlyFlag: Int, limit: Int, offset: Int): List<KgQuestionEntity>

    /**
     * FTS5 全文搜索（主路，>=3 字）：questions_fts 是原生 SQL 虚表、不在 Room schema 内，
     * 故用 @RawQuery 绕过编译期 SQL 校验；SQL 组装在 KgNativeStore.searchQuestions。
     */
    @RawQuery(observedEntities = [KgQuestionEntity::class])
    suspend fun searchFtsRaw(query: SupportSQLiteQuery): List<KgQuestionEntity>

    @Query("SELECT COUNT(*) FROM questions")
    suspend fun totalCount(): Int

    @Query("DELETE FROM questions WHERE id IN (:ids)")
    suspend fun deleteByIds(ids: List<String>)
}

@Dao
interface KgLessonDao {
    @Upsert
    suspend fun upsertAll(items: List<KgLessonEntity>)

    @Upsert
    suspend fun upsertSteps(items: List<KgLessonStepEntity>)

    /** 课程分页：module 传 null 表示全部课程，按 seq 升序（学习一条线顺序）。 */
    @Query(
        """
        SELECT * FROM lessons
        WHERE (:module IS NULL OR module = :module)
        ORDER BY seq ASC, id ASC
        LIMIT :limit OFFSET :offset
        """,
    )
    suspend fun page(module: String?, limit: Int, offset: Int): List<KgLessonEntity>

    @Query("SELECT * FROM lessons WHERE id = :id")
    suspend fun byId(id: String): KgLessonEntity?

    @Query("SELECT * FROM lesson_steps WHERE lesson_id = :lessonId ORDER BY seq ASC")
    suspend fun steps(lessonId: String): List<KgLessonStepEntity>

    @Query("SELECT COUNT(*) FROM lessons")
    suspend fun totalCount(): Int
}

@Dao
interface KgContentDao {
    @Upsert
    suspend fun upsertAll(items: List<KgContentItemEntity>)

    /**
     * 内容分页：kind 必填（"shizheng"/"fanwen"），month 传 null 表示全部月份。
     * 新月份在前、同月按 idx 升序，与现有时政列表顺序一致；走 idx_content_items_kind_month_idx。
     */
    @Query(
        """
        SELECT * FROM content_items
        WHERE kind = :kind
          AND (:month IS NULL OR month = :month)
        ORDER BY month DESC, idx ASC, id ASC
        LIMIT :limit OFFSET :offset
        """,
    )
    suspend fun contentPage(kind: String, month: String?, limit: Int, offset: Int): List<KgContentItemEntity>

    @Query(
        """
        SELECT COUNT(*) FROM content_items
        WHERE kind = :kind
          AND (:month IS NULL OR month = :month)
        """,
    )
    suspend fun count(kind: String, month: String?): Int

    @Query("SELECT DISTINCT month FROM content_items WHERE kind = :kind ORDER BY month DESC")
    suspend fun months(kind: String): List<String>

    @Query("SELECT * FROM content_items WHERE id = :id")
    suspend fun byId(id: String): KgContentItemEntity?

    /** 整类替换缓存前清旧（时政整包刷新时用，须放在事务里，见 KgNativeStore.cacheShizheng）。 */
    @Query("DELETE FROM content_items WHERE kind = :kind")
    suspend fun deleteByKind(kind: String)
}

@Dao
interface KgReviewCardDao {
    @Upsert
    suspend fun upsert(card: KgReviewCardEntity)

    @Upsert
    suspend fun upsertAll(cards: List<KgReviewCardEntity>)

    @Query("SELECT * FROM review_cards WHERE card_id = :cardId")
    suspend fun byId(cardId: String): KgReviewCardEntity?

    @Query("SELECT * FROM review_cards WHERE question_id = :questionId ORDER BY due_at ASC")
    suspend fun byQuestion(questionId: String): List<KgReviewCardEntity>

    /** 到期卡：due_at 非空且 <= nowSec，按到期先后取一批；新卡 due_at 为空不算到期，由上层决定何时建卡排期。 */
    @Query(
        """
        SELECT * FROM review_cards
        WHERE due_at IS NOT NULL AND due_at <= :nowSec
        ORDER BY due_at ASC, card_id ASC
        LIMIT :limit
        """,
    )
    suspend fun dueCards(nowSec: Long, limit: Int): List<KgReviewCardEntity>

    @Query("SELECT COUNT(*) FROM review_cards WHERE due_at IS NOT NULL AND due_at <= :nowSec")
    suspend fun dueCount(nowSec: Long): Int

    @Query("DELETE FROM review_cards WHERE card_id = :cardId")
    suspend fun delete(cardId: String)
}

@Dao
interface KgProgressDao {
    @Query("SELECT * FROM progress WHERE `key` = :key")
    suspend fun get(key: String): KgProgressEntity?

    @Query("SELECT * FROM progress WHERE `key` = :key")
    fun observe(key: String): Flow<KgProgressEntity?>

    @Query("SELECT * FROM progress ORDER BY `key` ASC")
    suspend fun all(): List<KgProgressEntity>

    @Upsert
    suspend fun upsert(item: KgProgressEntity)

    @Upsert
    suspend fun upsertAll(items: List<KgProgressEntity>)

    @Query("DELETE FROM progress WHERE `key` = :key")
    suspend fun delete(key: String)
}

// ---------------------------------------------------------------------------
// Database
// ---------------------------------------------------------------------------

@Database(
    entities = [
        KgMetaEntity::class,
        KgQuestionEntity::class,
        KgLessonEntity::class,
        KgLessonStepEntity::class,
        KgContentItemEntity::class,
        KgReviewCardEntity::class,
        KgProgressEntity::class,
    ],
    version = 1,
    exportSchema = true,
)
abstract class KgDatabase : RoomDatabase() {
    abstract fun metaDao(): KgMetaDao
    abstract fun questionDao(): KgQuestionDao
    abstract fun lessonDao(): KgLessonDao
    abstract fun contentDao(): KgContentDao
    abstract fun reviewCardDao(): KgReviewCardDao
    abstract fun progressDao(): KgProgressDao

    companion object {
        const val DB_NAME = "kg_native.db"

        @Volatile
        private var instance: KgDatabase? = null

        fun get(context: Context): KgDatabase =
            instance ?: synchronized(this) {
                instance ?: build(context.applicationContext).also { instance = it }
            }

        private fun build(appContext: Context): KgDatabase =
            Room.databaseBuilder(appContext, KgDatabase::class.java, DB_NAME)
                // WAL 与共享 schema 连接约定一致；Room 另默认开启 foreign_keys。
                // 备份/拷贝数据库时须连同 -wal 一起处理或先 checkpoint（见 WIRING.md）。
                .setJournalMode(RoomDatabase.JournalMode.WRITE_AHEAD_LOGGING)
                // 不用 fallbackToDestructiveMigration：进度/复习卡丢了不可恢复，
                // 升版必须写 Migration 并与 iOS 侧 DDL 同步（见 WIRING.md）。
                .addCallback(object : RoomDatabase.Callback() {
                    override fun onCreate(db: SupportSQLiteDatabase) {
                        super.onCreate(db)
                        db.execSQL(
                            "INSERT OR IGNORE INTO meta (`key`, value) VALUES (?, ?)",
                            arrayOf<Any>("schema_version", "1"),
                        )
                        db.execSQL(
                            "INSERT OR IGNORE INTO meta (`key`, value) VALUES (?, ?)",
                            arrayOf<Any>("fsrs_mode", "pilot_shadow"),
                        )
                        ensureFts(db)
                    }

                    override fun onOpen(db: SupportSQLiteDatabase) {
                        super.onOpen(db)
                        // 旧库/FTS 建失败后重试：虚表不存在且已有题目时补建并 rebuild。
                        ensureFts(db)
                    }
                })
                .build()

        /**
         * 原生 SQL 建 FTS5 虚表 + 同步触发器，DDL 与 shared/native-schema-v1.sql 对应段落逐字一致
         * （external content、content_rowid='rowid'、tokenize='trigram'）。
         * 设备 SQLite 若未编入 FTS5/trigram，建表会抛异常：此处吞掉并记 meta fts5_available=0，
         * 搜索自动回退 LIKE，绝不因全文索引让建库/开库失败。真机是否支持未验证（见 WIRING.md）。
         */
        private fun ensureFts(db: SupportSQLiteDatabase) {
            try {
                val exists = db.query(
                    "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'questions_fts'",
                ).use { cursor -> cursor.moveToFirst() }
                if (!exists) {
                    db.execSQL(
                        """
                        CREATE VIRTUAL TABLE IF NOT EXISTS questions_fts USING fts5(
                            stem,
                            analysis,
                            content = 'questions',
                            content_rowid = 'rowid',
                            tokenize = 'trigram'
                        )
                        """.trimIndent(),
                    )
                    // 虚表新建时若 questions 已有数据，外部内容表需 rebuild 才有索引。
                    db.execSQL("INSERT INTO questions_fts(questions_fts) VALUES('rebuild')")
                }
                db.execSQL(
                    """
                    CREATE TRIGGER IF NOT EXISTS trg_questions_fts_insert
                    AFTER INSERT ON questions BEGIN
                        INSERT INTO questions_fts (rowid, stem, analysis)
                        VALUES (new.rowid, new.stem, new.analysis);
                    END
                    """.trimIndent(),
                )
                db.execSQL(
                    """
                    CREATE TRIGGER IF NOT EXISTS trg_questions_fts_delete
                    AFTER DELETE ON questions BEGIN
                        INSERT INTO questions_fts (questions_fts, rowid, stem, analysis)
                        VALUES ('delete', old.rowid, old.stem, old.analysis);
                    END
                    """.trimIndent(),
                )
                db.execSQL(
                    """
                    CREATE TRIGGER IF NOT EXISTS trg_questions_fts_update
                    AFTER UPDATE OF stem, analysis ON questions BEGIN
                        INSERT INTO questions_fts (questions_fts, rowid, stem, analysis)
                        VALUES ('delete', old.rowid, old.stem, old.analysis);
                        INSERT INTO questions_fts (rowid, stem, analysis)
                        VALUES (new.rowid, new.stem, new.analysis);
                    END
                    """.trimIndent(),
                )
                db.execSQL(
                    "INSERT OR REPLACE INTO meta (`key`, value) VALUES (?, ?)",
                    arrayOf<Any>("fts5_available", "1"),
                )
            } catch (e: Exception) {
                // FTS 不可用只降级搜索，不阻断开库；异常细节不外抛，靠 meta 标记排查。
                try {
                    db.execSQL(
                        "INSERT OR REPLACE INTO meta (`key`, value) VALUES (?, ?)",
                        arrayOf<Any>("fts5_available", "0"),
                    )
                } catch (_: Exception) {
                    // meta 都写不了说明库本身异常，交由 Room 后续操作暴露，不在此掩盖。
                }
            }
        }
    }
}

// ---------------------------------------------------------------------------
// FSRS 试点纯函数（pilot）
// ---------------------------------------------------------------------------

/**
 * FSRS 试点（pilot / 影子运行）：只写 review_cards 做对照记录，
 * 不改变现有 1/3/7/14 天到期逻辑；验证（留存率对照）通过前不得切为正式调度。
 *
 * 遗忘曲线采用 FSRS 幂律形式：R = (1 + 19/81 * t / S) ^ -0.5
 *   t = 距上次复习天数，S = 稳定性（天）。当 t = S 时 R = 0.9，即 S 的定义。
 * rating：1=Again（忘了） 2=Hard（吃力） 3=Good（记得） 4=Easy（轻松）。
 * 下面的稳定性增长系数是试点简化参数，不是完整 FSRS 权重拟合结果，标注 pilot 以免误认。
 * 时间入参/出参均为 epoch 秒（同共享 schema）。
 */
object KgFsrsPilot {
    const val STATE_NEW = "new"
    const val STATE_LEARNING = "learning"
    const val STATE_REVIEW = "review"
    const val STATE_RELEARNING = "relearning"

    const val RATING_AGAIN = 1
    const val RATING_HARD = 2
    const val RATING_GOOD = 3
    const val RATING_EASY = 4

    private const val DAY_SEC = 86_400.0
    private const val MIN_STABILITY_DAYS = 0.3
    private const val MAX_STABILITY_DAYS = 3650.0
    private const val AGAIN_DELAY_SEC = 10L * 60L // 忘了：10 分钟后重学

    // 新卡首次评分的试点初始稳定性（天）与难度，按 rating 1..4 索引（下标 0 不用）。
    private val INITIAL_STABILITY = doubleArrayOf(0.0, 0.5, 1.0, 2.5, 6.0)
    private val INITIAL_DIFFICULTY = doubleArrayOf(0.0, 7.0, 6.0, 5.0, 4.0)

    data class Result(
        val card: KgReviewCardEntity,
        /** 本次复习前按遗忘曲线估算的回忆概率 R（新卡为 1.0）。 */
        val retrievabilityBefore: Double,
        /** 下次间隔天数（Again 为 10 分钟，约 0.0069 天）。 */
        val intervalDays: Double,
    )

    /** R = (1 + 19/81 * t / S) ^ -0.5。S<=0（新卡）返回 0.0，t<0 按 0 处理。 */
    fun retrievability(elapsedDays: Double, stabilityDays: Double): Double {
        if (stabilityDays <= 0.0) return 0.0
        val t = max(0.0, elapsedDays)
        return (1.0 + 19.0 / 81.0 * t / stabilityDays).pow(-0.5)
    }

    /** 目标留存率 targetR 下的间隔天数：由遗忘曲线反解 t = S * 81/19 * (R^-2 - 1)；R=0.9 时 t=S。 */
    fun intervalDaysForRetention(stabilityDays: Double, targetR: Double = 0.9): Double {
        require(targetR > 0.0 && targetR < 1.0) { "targetR 必须在 (0,1) 内，实际 $targetR" }
        if (stabilityDays <= 0.0) return 0.0
        return stabilityDays * 81.0 / 19.0 * (targetR.pow(-2.0) - 1.0)
    }

    /**
     * 纯函数：输入旧卡 + rating + 当前时间（epoch 秒），输出新卡
     * （不落库，落库由 KgNativeStore.recordPilotReview 做）。
     * 同输入必同输出，可单测；不读系统时钟、不碰 Android API。
     */
    fun review(card: KgReviewCardEntity, rating: Int, nowSec: Long): Result {
        require(rating in RATING_AGAIN..RATING_EASY) { "rating 必须 1..4，实际 $rating" }
        val oldStability = card.stability ?: 0.0
        val oldDifficulty = (card.difficulty ?: 5.0).coerceIn(1.0, 10.0)
        val isNew = card.state == STATE_NEW || card.lastReviewAt == null || oldStability <= 0.0
        val elapsedDays = if (isNew) 0.0 else max(0.0, (nowSec - (card.lastReviewAt ?: nowSec)) / DAY_SEC)
        val rBefore = if (isNew) 1.0 else retrievability(elapsedDays, oldStability)

        val newStability: Double
        val newDifficulty: Double
        val newState: String
        val newLapses: Int
        if (isNew) {
            newStability = INITIAL_STABILITY[rating]
            newDifficulty = INITIAL_DIFFICULTY[rating]
            newState = if (rating == RATING_AGAIN) STATE_LEARNING else STATE_REVIEW
            newLapses = card.lapses
        } else {
            // 难度越低、忘得越多（R 越低）时答对的稳定性增长越大；系数为 pilot 简化值。
            val difficultyFactor = 0.7 + 0.06 * (10.0 - oldDifficulty)
            val growth = when (rating) {
                RATING_AGAIN -> 0.35
                RATING_HARD -> (1.15 + 0.5 * (1.0 - rBefore)) * difficultyFactor
                RATING_GOOD -> (1.8 + 1.2 * (1.0 - rBefore)) * difficultyFactor
                else -> (2.6 + 1.6 * (1.0 - rBefore)) * difficultyFactor // RATING_EASY
            }
            newStability = (oldStability * growth).coerceIn(MIN_STABILITY_DAYS, MAX_STABILITY_DAYS)
            newDifficulty = when (rating) {
                RATING_AGAIN -> min(10.0, oldDifficulty + 0.8)
                RATING_HARD -> min(10.0, oldDifficulty + 0.3)
                RATING_GOOD -> max(1.0, oldDifficulty - 0.1)
                else -> max(1.0, oldDifficulty - 0.5) // RATING_EASY
            }
            newState = if (rating == RATING_AGAIN) STATE_RELEARNING else STATE_REVIEW
            newLapses = if (rating == RATING_AGAIN && card.state == STATE_REVIEW) card.lapses + 1 else card.lapses
        }

        val intervalDays: Double
        val dueAt: Long
        if (rating == RATING_AGAIN) {
            intervalDays = AGAIN_DELAY_SEC / DAY_SEC
            dueAt = nowSec + AGAIN_DELAY_SEC
        } else {
            intervalDays = max(0.5, intervalDaysForRetention(newStability, 0.9))
            dueAt = nowSec + (intervalDays * DAY_SEC).roundToLong()
        }

        val updated = card.copy(
            stability = newStability,
            difficulty = newDifficulty,
            dueAt = dueAt,
            lastReviewAt = nowSec,
            reps = card.reps + 1,
            lapses = newLapses,
            state = newState,
        )
        return Result(card = updated, retrievabilityBefore = rBefore, intervalDays = intervalDays)
    }
}

// ---------------------------------------------------------------------------
// 门面（上层只依赖这一层，分页参数在此收口防呆；时间一律 epoch 秒）
// ---------------------------------------------------------------------------

class KgNativeStore(private val db: KgDatabase) {

    companion object {
        const val KIND_SHIZHENG = "shizheng"
        const val KIND_FANWEN = "fanwen"
        const val META_SHIZHENG_ETAG = "shizheng_etag"
        const val META_SHIZHENG_FETCHED_AT = "shizheng_fetched_at"
        const val MAX_PAGE_SIZE = 200

        fun open(context: Context): KgNativeStore = KgNativeStore(KgDatabase.get(context))

        /** LIKE 转义：先转义反斜杠本身，再转义 % 与 _，与 DAO 的 ESCAPE '\' 配套。 */
        fun escapeLike(raw: String): String =
            raw.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")

        private fun safeLimit(limit: Int): Int = limit.coerceIn(1, MAX_PAGE_SIZE)
        private fun safeOffset(offset: Int): Int = max(0, offset)
    }

    // ---- 题库 ----

    suspend fun questionsPage(
        module: String,
        sub: String? = null,
        scoredOnly: Boolean = true,
        limit: Int = 50,
        offset: Int = 0,
    ): List<KgQuestionEntity> =
        db.questionDao().page(module, sub, if (scoredOnly) 1 else 0, safeLimit(limit), safeOffset(offset))

    suspend fun questionsCount(module: String, sub: String? = null, scoredOnly: Boolean = true): Int =
        db.questionDao().count(module, sub, if (scoredOnly) 1 else 0)

    /**
     * 搜索：>=3 字先走 FTS5 trigram（整句短语匹配、按 rank 排序），
     * 1~2 字短词或 FTS 不可用/报错时回退 LIKE 子串（同共享 schema 说明）。
     */
    suspend fun searchQuestions(
        query: String,
        scoredOnly: Boolean = true,
        limit: Int = 50,
        offset: Int = 0,
    ): List<KgQuestionEntity> {
        val q = query.trim()
        if (q.isEmpty()) return emptyList()
        val safeLimit = safeLimit(limit)
        val safeOffset = safeOffset(offset)
        if (q.length >= 3) {
            try {
                val phrase = "\"" + q.replace("\"", "\"\"") + "\""
                val sql = """
                    SELECT q.* FROM questions_fts
                    JOIN questions q ON q.rowid = questions_fts.rowid
                    WHERE questions_fts MATCH ?
                      AND (? = 0 OR q.scored = 1)
                    ORDER BY questions_fts.rank
                    LIMIT ? OFFSET ?
                """.trimIndent()
                return db.questionDao().searchFtsRaw(
                    SimpleSQLiteQuery(sql, arrayOf<Any>(phrase, if (scoredOnly) 1 else 0, safeLimit, safeOffset)),
                )
            } catch (e: Exception) {
                // FTS 虚表缺失/设备不支持时落到 LIKE，不让搜索整页失败。
            }
        }
        return db.questionDao().searchLike(escapeLike(q), if (scoredOnly) 1 else 0, safeLimit, safeOffset)
    }

    /**
     * 题包导入：分批 upsert（每批 500，调用方在 IO 线程执行），保留 source/license 原样。
     * FTS 索引靠触发器逐行同步；大批量导入后可另行 rebuild 对照耗时（见共享 schema 注释，未实测）。
     */
    suspend fun importQuestions(items: List<KgQuestionEntity>) {
        if (items.isEmpty()) return
        db.withTransaction {
            items.chunked(500).forEach { chunk -> db.questionDao().upsertAll(chunk) }
        }
    }

    // ---- 课程 ----

    suspend fun lessonsPage(module: String? = null, limit: Int = 50, offset: Int = 0): List<KgLessonEntity> =
        db.lessonDao().page(module, safeLimit(limit), safeOffset(offset))

    suspend fun lessonSteps(lessonId: String): List<KgLessonStepEntity> = db.lessonDao().steps(lessonId)

    suspend fun importLessons(lessons: List<KgLessonEntity>, steps: List<KgLessonStepEntity>) {
        db.withTransaction {
            if (lessons.isNotEmpty()) db.lessonDao().upsertAll(lessons)
            if (steps.isNotEmpty()) db.lessonDao().upsertSteps(steps)
        }
    }

    // ---- 内容 / 时政缓存 ----

    suspend fun contentPage(
        kind: String,
        month: String? = null,
        limit: Int = 50,
        offset: Int = 0,
    ): List<KgContentItemEntity> =
        db.contentDao().contentPage(kind, month, safeLimit(limit), safeOffset(offset))

    suspend fun contentMonths(kind: String): List<String> = db.contentDao().months(kind)

    suspend fun shizhengEtag(): String? = db.metaDao().get(META_SHIZHENG_ETAG)?.value?.takeIf { it.isNotEmpty() }

    /** 时政上次拉取时间（epoch 秒），meta 中以文本存（同共享 schema 示例）。 */
    suspend fun shizhengFetchedAt(): Long? = db.metaDao().get(META_SHIZHENG_FETCHED_AT)?.value?.toLongOrNull()

    /**
     * 时政整包缓存落库：事务内清旧类 + 批量 upsert + 写 meta(etag/拉取时间)，三者原子。
     * 在线拉取层拿 shizhengEtag() 发 If-None-Match，304 时不调用本函数、直接读 contentPage 旧缓存；
     * 200 时把新条目与新 etag 一起传进来。etag 为空串表示服务端没给，仍更新拉取时间。
     * 注：整类替换会清掉旧月份；若在线包只含增量月份，应改走 upsertContent 增量路，接入时核对包形态。
     */
    suspend fun cacheShizheng(items: List<KgContentItemEntity>, etag: String, nowSec: Long) {
        require(items.all { it.kind == KIND_SHIZHENG }) { "cacheShizheng 只接受 kind=shizheng 条目" }
        db.withTransaction {
            db.contentDao().deleteByKind(KIND_SHIZHENG)
            if (items.isNotEmpty()) {
                items.chunked(500).forEach { chunk -> db.contentDao().upsertAll(chunk) }
            }
            db.metaDao().upsertAll(
                listOf(
                    KgMetaEntity(META_SHIZHENG_ETAG, etag),
                    KgMetaEntity(META_SHIZHENG_FETCHED_AT, nowSec.toString()),
                ),
            )
        }
    }

    /** 增量 upsert 内容（范文等，或时政增量包），不整类清除。kind 只接受 shizheng/fanwen（同共享 CHECK）。 */
    suspend fun upsertContent(items: List<KgContentItemEntity>) {
        require(items.all { it.kind == KIND_SHIZHENG || it.kind == KIND_FANWEN }) {
            "content_items.kind 只接受 shizheng/fanwen"
        }
        if (items.isEmpty()) return
        db.withTransaction {
            items.chunked(500).forEach { chunk -> db.contentDao().upsertAll(chunk) }
        }
    }

    // ---- 复习卡（FSRS pilot 影子） ----

    suspend fun dueCards(nowSec: Long, limit: Int = 50): List<KgReviewCardEntity> =
        db.reviewCardDao().dueCards(nowSec, safeLimit(limit))

    suspend fun dueCount(nowSec: Long): Int = db.reviewCardDao().dueCount(nowSec)

    /** 记录一次试点评分并落库，返回更新后的卡与 R/间隔，供影子对照日志使用。 */
    suspend fun recordPilotReview(card: KgReviewCardEntity, rating: Int, nowSec: Long): KgFsrsPilot.Result {
        val result = KgFsrsPilot.review(card, rating, nowSec)
        db.reviewCardDao().upsert(result.card)
        return result
    }

    // ---- 进度 / meta ----

    suspend fun progressGet(key: String): String? = db.progressDao().get(key)?.valueJson

    suspend fun progressPut(key: String, valueJson: String, nowSec: Long) {
        db.progressDao().upsert(KgProgressEntity(key, valueJson, nowSec))
    }

    fun progressObserve(key: String): Flow<KgProgressEntity?> = db.progressDao().observe(key)

    suspend fun metaGet(key: String): String? = db.metaDao().get(key)?.value

    suspend fun metaPut(key: String, value: String?) {
        db.metaDao().upsert(KgMetaEntity(key, value))
    }
}

// ---------------------------------------------------------------------------
// FTS5 选型说明（二选一，本文件已选定：原生 SQL，不用 @Fts5 注解）
// ---------------------------------------------------------------------------
// 选定：原生 SQL。questions_fts 虚表 + 三个同步触发器在 KgDatabase.Callback 里
// 以与 shared/native-schema-v1.sql 逐字一致的 DDL 创建（external content、
// content_rowid='rowid'、tokenize='trigram'），查询走 @RawQuery 的 MATCH。
// 未选 @Fts5 的原因：
//   1) @Fts5 生成的影子表结构与触发器由 Room 决定，无法保证与共享 DDL/iOS GRDB 侧
//      逐字一致，两边容易漂移；共享 schema 已明确两端均以原始 SQL 执行对应段落；
//   2) trigram 分词器与 external content 的组合在注解里表达不完整（需手写 SQL 兜底），
//      不如全程原生 SQL 一条路；
//   3) 设备 SQLite 是否编入 FTS5+trigram 未真机验证：原生 SQL 路可在建表失败时
//      吞异常、记 meta fts5_available=0 并回退 LIKE，不阻断建库；
//      @Fts5 则把虚表纳入 Room schema，建库失败即整库失败。
// 配套约定（同共享 schema）：
//   - trigram 只支持 >=3 字子串，1~2 字短词 searchQuestions 自动回退 LIKE；
//   - questions 不得改 WITHOUT ROWID（FTS 以隐式 rowid 关联 TEXT 主键表）；
//   - 批量导入靠触发器逐行同步，大包导入后 rebuild 的耗时对照未实测，接入时测。
