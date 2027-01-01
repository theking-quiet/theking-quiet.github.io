// 河南考公 App 个人自用 · 原生 v144 安卓全量灌库导入器
// 拟入仓路径：kaogong-ios/android/app/src/main/java/com/kaogong/app/ai/KgBankImporter.kt
// 首次启动后台把全量计分池（基线 55,957 题）分模块分批灌入 Room，logic 先行，
// 其余模块随后；断点续灌、幂等、失败降级不崩、不挡首屏。
// 进度口径：已灌 scored 题数 / 55,957（meta 与回调同口径）。
//
// 数据源全部复用现有 App 机制，本文件不新增明文落仓、不复制任何密钥：
// - 主库分片：legacy Store.fetchData(file) 在线拉取 + 本机缓存
//   （DATA_BASE https://theking-quiet.github.io/kaogong-100/data/，分片表取 MODULES，
//    logic-01..06 + graphic-01 归 logic，其余 verbal/math/data/common；
//    politics 无主库分片，只来自题包）。manifest.json / subcategories.json 同路拉取。
// - 题包：默认读 legacy Store.isoPack()（现有随包 assets/iso-bundle.json 解密后
//   落本机的题包，解密与密钥派生在 NativeActivity 内部，本文件不引用、不复制），
//   只灌 pool=true 全量。loadIsoBundleIfNeeded 现为 private：接入时二选一——
//   ① 主管把该函数去掉 private，构造时传 isoPackProvider 调它再读 isoPack()；
//   ② 保持现有启动链（RootView LaunchedEffect 已 pullIsoPack），导入器延后启动
//      读本机题包，读不到则主库先灌、题包下次启动补（模块不标 done）。
// - 隔离名单：isIsolatedQ(id)（含 GATED_SET 动态名单 / BADQ83 / DISPUTED_GRAPHIC）；
//   仲裁修正 FIXQ。只灌 scored=1，不计分题不入表。
// - id 命名空间 main:<id> / iso:<qid>；answer 定版 0 起下标字符串；source/license 保留。
// - 题包中文 module 映射：判断/图形/图形推理/判断推理->logic，言语->verbal，
//   数量->math，资料->data，常识->common，政治->politics（切片六模块 key 双端统一：
//   politics/common/verbal/math/logic/data；所有题全混主题库按模块刷，无单独入口）。
// - 落库走 Room：KgDatabase 单例（与 KgNativeStore.open 同一实例），
//   questionDao().upsertAll 分批 1000，IO 协程执行。
// - 不碰同步码/共行；明文只落设备本地 SQLite（与现行本机题包同级）。
// 状态：未编译、未真机验证（见 REPORT.md）。
package com.kaogong.app.ai

import android.content.Context
import androidx.room.withTransaction
import androidx.sqlite.db.SimpleSQLiteQuery
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.atomic.AtomicBoolean

/**
 * FTS 策略（可切换）：全量 FTS（stem+analysis trigram）模拟机实测库体积 287MB、
 * rebuild 约 33s（本机模拟），默认只建 stem 并延迟到全部灌完再 rebuild 一次；
 * 需要解析全文搜时切 FULL_DEFERRED。OFF 不建 FTS 表，搜索自动回退 LIKE
 * （KgNativeStore.searchQuestions 已内建回退）。
 */
enum class KgFtsMode(val metaValue: String) {
    STEM_ONLY_DEFERRED("stem_only_deferred"),
    FULL_DEFERRED("full_deferred"),
    OFF("off"),
}

/** 灌库进度：imported 为库内 scored=1 实数，expected 为基线 55,957。 */
data class KgBankImportProgress(
    val imported: Int,
    val expected: Int,
    val modulesDone: List<String>,
    /** running / complete / complete_with_warnings / failed_retry_next_launch */
    val state: String,
    val packVersion: Int?,
) {
    val text: String get() = "已灌 $imported/$expected"
}

class KgBankImporter(
    context: Context,
    private val legacyStore: Store,
    private val ftsMode: KgFtsMode = KgFtsMode.STEM_ONLY_DEFERRED,
    /** 题包来源注入点：默认读本机已解密题包；接入说明见文件头。 */
    private val isoPackProvider: suspend () -> IsoPack? = { legacyStore.isoPack() },
) {
    private val db: KgDatabase = KgDatabase.get(context.applicationContext)
    private val batchSize = 1_000

    companion object {
        /** 计分池基线：主库计分 35,774 + 题包 pool=true 20,183 = 55,957。 */
        const val EXPECTED_SCORED_COUNT = 55_957

        /** 灌库顺序：logic 先行（题量最大、先打通），其余依次补齐六模块。 */
        val MODULE_ORDER = listOf("logic", "verbal", "math", "data", "common", "politics")
        const val LICENSE_TEXT =
            "personal-use-only; 不外传不商用，题面版权归原平台与命题机构，保留 source 署名"
        const val MAIN_SOURCE_FALLBACK =
            "ERRRC/kaogong-shuati + GongkaoNaoku(ERRRC/xingcezhenti 加工版)，见 manifest.source"

        private val running = AtomicBoolean(false)

        /** 题包中文 module（可带 "/小类"）-> 切片六模块 key；认不出返回 null 并计数告警。 */
        fun isoModuleKey(raw: String): String? =
            when (raw.substringBefore("/").trim()) {
                "判断", "图形", "图形推理", "判断推理", "logic", "graphic" -> "logic"
                "言语", "言语理解", "言语理解与表达", "verbal" -> "verbal"
                "数量", "数量关系", "math" -> "math"
                "资料", "资料分析", "data" -> "data"
                "常识", "常识判断", "common" -> "common"
                "政治", "政治理论", "politics" -> "politics"
                else -> null
            }
    }

    /**
     * 首屏出现后调用：延后 2 秒、IO 协程执行，不挡首屏。
     * 重复调用靠静态 running 锁去重；失败只置 meta 状态，下次启动自动续灌。
     */
    fun startInBackground(
        scope: CoroutineScope = CoroutineScope(SupervisorJob() + Dispatchers.IO),
        onProgress: ((KgBankImportProgress) -> Unit)? = null,
    ) {
        if (!running.compareAndSet(false, true)) return
        scope.launch {
            try {
                delay(2_000)
                importAll(onProgress)
            } finally {
                running.set(false)
            }
        }
    }

    /** v147 串行启动队列专用:调用方已等到空闲,这里不再延后;静态锁去重。 */
    suspend fun runOnce(
        onProgress: ((KgBankImportProgress) -> Unit)? = null,
    ): KgBankImportProgress? {
        if (!running.compareAndSet(false, true)) return null
        return try {
            importAll(onProgress)
        } finally {
            running.set(false)
        }
    }

    /** 全量导入（永不抛错）：逐模块灌，单模块失败不拖垮其余模块，下次启动只补未完成模块。 */
    suspend fun importAll(
        onProgress: ((KgBankImportProgress) -> Unit)? = null,
    ): KgBankImportProgress = withContext(Dispatchers.IO) {
        // v147 快路径:已灌完且题包版本=当前随包版本时直接返回——不读题包、
        // 不查云、不拉 manifest、不刷新治理名单。旧版每启动整包解析多次+
        // 解密多份副本,是内存峰值主因之一。只做 meta 小查+计数+清旧 FTS 残留。
        if (metaValue("bank_import_state") == "complete" &&
            metaValue("bank_pack_version")?.toIntOrNull() == ISO_PACK_VERSION &&
            MODULE_ORDER.all { metaValue("bank_module_${it}_state") == "done" } &&
            scoredCount() >= EXPECTED_SCORED_COUNT
        ) {
            if (ftsMode == KgFtsMode.OFF) dropFtsIfPresent()
            else finalizeFtsIfNeeded()
            val p = progress("complete", ISO_PACK_VERSION)
            onProgress?.invoke(p)
            return@withContext p
        }
        val now = System.currentTimeMillis() / 1000L
        setMeta(
            mapOf(
                "bank_import_state" to "running",
                "bank_expected_count" to EXPECTED_SCORED_COUNT.toString(),
                "bank_answer_format" to "zero_based_index_string",
                "bank_fts_mode" to ftsMode.metaValue,
                "bank_import_started_at" to now.toString(),
            ),
        )

        // 隔离名单先刷新（失败保持内嵌名单兜底，不阻断灌库）。
        try {
            legacyStore.refreshQualityIndex()
        } catch (_: Exception) {
        }
        val pack = try {
            isoPackProvider()
        } catch (_: Exception) {
            null
        }
        val isoByModule = groupIsoQuestions(pack)
        val manifest = fetchManifest()
        val subIndex = fetchSubIndex()

        // 已全部灌完且版本一致：只确保 FTS 收尾完成，直接报进度（幂等跳过）。
        if (isComplete(pack?.version, manifest?.stamp)) {
            finalizeFtsIfNeeded()
            val p = progress("complete", pack?.version)
            onProgress?.invoke(p)
            return@withContext p
        }

        prepareFtsForBulkImport()
        var warnings = false
        if (pack == null) warnings = true // 题包没就绪：主库先灌，题包下次启动补
        if (isoByModule.unknownCount > 0) {
            warnings = true
            setMeta(mapOf("bank_iso_unknown_module_count" to isoByModule.unknownCount.toString()))
        }

        for (module in MODULE_ORDER) {
            if (moduleIsDone(module, pack?.version, manifest?.stamp)) {
                onProgress?.invoke(progress("running", pack?.version))
                continue
            }
            try {
                val rows = buildModuleRows(
                    module = module,
                    isoQuestions = isoByModule.byModule[module].orEmpty(),
                    packVersion = pack?.version,
                    manifestSource = manifest?.source,
                    subIndex = subIndex,
                    now = now,
                )
                // 题包未就绪时不把模块标 done，避免主库灌完就误报全量完成。
                writeModule(module, rows, markDone = pack != null, onProgress, pack?.version)
                if (pack == null) warnings = true
            } catch (e: Exception) {
                warnings = true
                setMeta(
                    mapOf(
                        "bank_module_${module}_state" to "failed",
                        "bank_module_${module}_error" to (e.message ?: e.javaClass.simpleName),
                    ),
                )
            }
            onProgress?.invoke(progress("running", pack?.version))
        }

        finalizeFts()
        val done = MODULE_ORDER.filter { metaValue("bank_module_${it}_state") == "done" }
        val imported = scoredCount()
        val state = when {
            done.size == MODULE_ORDER.size && warnings -> "complete_with_warnings"
            done.size == MODULE_ORDER.size -> "complete"
            else -> "failed_retry_next_launch"
        }
        val meta = mutableMapOf(
            "bank_import_state" to state,
            "bank_imported_count" to imported.toString(),
            "bank_modules_imported" to done.joinToString(","),
            "bank_count_mismatch" to if (imported == EXPECTED_SCORED_COUNT) "0" else "1",
            "bank_imported_at" to (System.currentTimeMillis() / 1000L).toString(),
        )
        pack?.let { meta["bank_pack_version"] = it.version.toString() }
        manifest?.let { meta["bank_main_manifest_stamp"] = it.stamp }
        setMeta(meta)
        val p = progress(state, pack?.version)
        onProgress?.invoke(p)
        p
    }

    // -----------------------------------------------------------------------
    // 模块行构建（映射 + 断言；任一题断言失败整模块不落，下次重试）
    // -----------------------------------------------------------------------

    /** 切片模块 -> 主库分片所属模块（graphic 主库分片归 logic，小类记图形推理）。 */
    private fun mainShardModules(module: String): List<String> = when (module) {
        "logic" -> listOf("logic", "graphic")
        "politics" -> emptyList()
        else -> listOf(module)
    }

    /** 分片文件名：优先现有 MODULES 表，取不到时用已知文件名兜底。 */
    private fun chunkFiles(shardModule: String): List<String> {
        val fromModules = MODULES.firstOrNull { it.id == shardModule }?.chunks
        if (!fromModules.isNullOrEmpty()) return fromModules
        return when (shardModule) {
            "logic" -> (1..6).map { "logic-%02d.json".format(it) }
            "verbal" -> (1..5).map { "verbal-%02d.json".format(it) }
            "math" -> listOf("math-01.json", "math-02.json")
            "data" -> listOf("data-01.json", "data-02.json", "data-03.json")
            "common" -> listOf("common-01.json", "common-02.json")
            "graphic" -> listOf("graphic-01.json")
            else -> emptyList()
        }
    }

    private suspend fun buildModuleRows(
        module: String,
        isoQuestions: List<IsoQuestion>,
        packVersion: Int?,
        manifestSource: String?,
        subIndex: Map<Int, String>,
        now: Long,
    ): List<KgQuestionEntity> {
        val rows = mutableListOf<KgQuestionEntity>()
        val seen = mutableSetOf<String>()

        for (shardModule in mainShardModules(module)) {
            for (file in chunkFiles(shardModule)) {
                val arr = JSONArray(legacyStore.fetchData(file))
                for (i in 0 until arr.length()) {
                    val q = arr.getJSONObject(i)
                    val id = q.optInt("id", -1)
                    require(id >= 0) { "main question missing id in $file" }
                    if (isIsolatedQ(id)) continue // 隔离名单：不计分，不入表
                    val fix = FIXQ[id]
                    val answerNum = (q.opt("a") as? Number)?.toInt()
                        ?: throw IllegalArgumentException("main:$id answer not int")
                    val answer = fix?.first ?: answerNum
                    val analysis = fix?.second ?: q.optString("w")
                    val material = q.optString("d")
                    val stem = if (material.isNotEmpty()) {
                        material + "\n【材料结束】\n" + q.optString("s")
                    } else {
                        q.optString("s")
                    }
                    val optsArr = q.optJSONArray("o") ?: JSONArray()
                    val options = (0 until optsArr.length()).map { optsArr.optString(it) }
                    val row = makeRow(
                        id = "main:$id",
                        module = module,
                        sub = subIndex[id] ?: if (shardModule == "graphic") "图形推理" else null,
                        stem = stem,
                        options = options,
                        answer = answer,
                        analysis = analysis,
                        source = q.optString("paper").ifEmpty { q.optString("source") }
                            .ifEmpty { manifestSource ?: MAIN_SOURCE_FALLBACK },
                        now = now,
                    )
                    require(seen.add(row.id)) { "duplicate id ${row.id}" }
                    rows += row
                }
            }
        }

        for (q in isoQuestions) { // 已过滤 pool=true 且模块已映射
            val row = makeRow(
                id = "iso:${q.qid}",
                module = module,
                sub = null,
                stem = q.stem,
                options = q.options,
                answer = q.answer,
                analysis = q.explanation,
                source = reflectString(q, "source") ?: reflectString(q, "paper")
                    ?: "题包 v${packVersion ?: 0}（个人自用，保留原署名）",
                now = now,
            )
            require(seen.add(row.id)) { "duplicate id ${row.id}" }
            rows += row
        }
        return rows
    }

    /** 字段断言（IMPORT-SPEC §5）：题干非空、选项 >=2、答案下标在范围内、解析非空、来源非空。 */
    private fun makeRow(
        id: String,
        module: String,
        sub: String?,
        stem: String,
        options: List<String>,
        answer: Int,
        analysis: String,
        source: String,
        now: Long,
    ): KgQuestionEntity {
        require(stem.isNotBlank()) { "$id stem empty" }
        require(options.size >= 2) { "$id options < 2" }
        require(answer in options.indices) { "$id answer out of range" }
        require(analysis.isNotBlank()) { "$id analysis empty" }
        require(source.isNotBlank()) { "$id source empty" }
        return KgQuestionEntity(
            id = id,
            module = module,
            sub = sub,
            stem = stem,
            // 手工 put 构造，避免 JSONArray(Collection)/JSONArray(Object) 重载歧义
            // （后者抛 JSONException 且语义是反射数组，与选项列表无关）。
            optionsJson = JSONArray().apply { options.forEach { put(it) } }.toString(),
            answer = answer.toString(),
            analysis = analysis,
            source = source,
            license = LICENSE_TEXT,
            scored = true,
            difficulty = null,
            updatedAt = now,
        )
    }

    // -----------------------------------------------------------------------
    // 题包分组
    // -----------------------------------------------------------------------

    private data class IsoGrouping(
        val byModule: Map<String, List<IsoQuestion>>,
        val unknownCount: Int,
    )

    private fun groupIsoQuestions(pack: IsoPack?): IsoGrouping {
        if (pack == null) return IsoGrouping(emptyMap(), 0)
        val byModule = mutableMapOf<String, MutableList<IsoQuestion>>()
        var unknown = 0
        for (q in pack.questions) {
            if (!q.pool) continue // 只灌 pool=true 计分池
            val module = isoModuleKey(q.module)
            if (module == null) {
                unknown++
            } else {
                byModule.getOrPut(module) { mutableListOf() } += q
            }
        }
        return IsoGrouping(byModule, unknown)
    }

    /** 现有 IsoQuestion 未必有 source/paper 字段（旧副本无）：有则保留原署名，无则回退串。 */
    private fun reflectString(q: IsoQuestion, field: String): String? = try {
        val value = q.javaClass.getDeclaredField(field).apply { isAccessible = true }.get(q)
        (value as? String)?.takeIf { it.isNotBlank() }
    } catch (_: Exception) {
        null
    }

    // -----------------------------------------------------------------------
    // manifest / 小类索引（拉不到不阻断：分片表与小类有兜底）
    // -----------------------------------------------------------------------

    private data class ManifestInfo(val stamp: String, val source: String?)

    private suspend fun fetchManifest(): ManifestInfo? = try {
        val text = legacyStore.fetchData("manifest.json")
        val root = JSONObject(text)
        var h = 5381
        for (b in text.toByteArray(Charsets.UTF_8)) h = (h shl 5) + h + b
        val stamp = "${root.optInt("total", 0)}题·v" +
            (h.toLong() and 0xFFFFFFFFL).toString(36)
        ManifestInfo(stamp, root.optString("source").takeIf { it.isNotBlank() })
    } catch (_: Exception) {
        null
    }

    // subcategories.json 结构：index 下按模块/小类分组，文件名为键、id 数组为值。
    private suspend fun fetchSubIndex(): Map<Int, String> = try {
        val index = JSONObject(legacyStore.fetchData("subcategories.json"))
            .optJSONObject("index") ?: JSONObject()
        val out = mutableMapOf<Int, String>()
        val keys = index.keys()
        while (keys.hasNext()) {
            val key = keys.next()
            val sub = key.substringAfter("/", "")
            if (sub.isEmpty()) continue
            val files = index.optJSONObject(key) ?: continue
            val fileKeys = files.keys()
            while (fileKeys.hasNext()) {
                val ids = files.optJSONArray(fileKeys.next()) ?: continue
                for (i in 0 until ids.length()) out[ids.optInt(i)] = sub
            }
        }
        out
    } catch (_: Exception) {
        emptyMap()
    }

    // -----------------------------------------------------------------------
    // 落库（upsertAll 分批 1000；模块收尾清陈旧行 + 记 meta）
    // -----------------------------------------------------------------------

    private suspend fun writeModule(
        module: String,
        rows: List<KgQuestionEntity>,
        markDone: Boolean,
        onProgress: ((KgBankImportProgress) -> Unit)?,
        packVersion: Int?,
    ) {
        for (batch in rows.chunked(batchSize)) {
            db.questionDao().upsertAll(batch)
            setMeta(mapOf("bank_imported_count" to scoredCount().toString()))
            onProgress?.invoke(progress("running", packVersion))
        }
        // 陈旧行清理：本模块库内 id 不在本次集合内的删掉（题包/主库更新后不留旧题）。
        val keep = rows.map { it.id }.toSet()
        db.withTransaction {
            val sqlite = db.openHelper.writableDatabase
            sqlite.execSQL("CREATE TEMP TABLE IF NOT EXISTS kg_import_keep (id TEXT PRIMARY KEY)")
            sqlite.execSQL("DELETE FROM kg_import_keep")
            for (id in keep) {
                sqlite.execSQL("INSERT OR IGNORE INTO kg_import_keep (id) VALUES (?)", arrayOf<Any>(id))
            }
            sqlite.execSQL(
                "DELETE FROM questions WHERE module = ? " +
                    "AND id NOT IN (SELECT id FROM kg_import_keep)",
                arrayOf<Any>(module),
            )
            sqlite.execSQL("DROP TABLE IF EXISTS kg_import_keep")
        }
        val count = moduleCount(module)
        require(count == rows.size) { "module $module count $count != ${rows.size}" }
        setMeta(
            mapOf(
                "bank_module_${module}_state" to if (markDone) "done" else "partial_no_pack",
                "bank_module_${module}_count" to count.toString(),
                "bank_imported_count" to scoredCount().toString(),
            ),
        )
    }

    // -----------------------------------------------------------------------
    // 完成判定 / meta / 计数
    // -----------------------------------------------------------------------

    private suspend fun isComplete(packVersion: Int?, manifestStamp: String?): Boolean =
        MODULE_ORDER.all { moduleIsDone(it, packVersion, manifestStamp) } && scoredCount() > 0

    /** 模块已灌完：meta 标 done、库内实数与 meta 一致、题包/主库版本未变（未知版本不推翻已灌结果）。 */
    private suspend fun moduleIsDone(
        module: String,
        packVersion: Int?,
        manifestStamp: String?,
    ): Boolean {
        if (metaValue("bank_module_${module}_state") != "done") return false
        val recorded = metaValue("bank_module_${module}_count")?.toIntOrNull() ?: return false
        if (recorded <= 0 || recorded != moduleCount(module)) return false
        if (packVersion != null) {
            val recordedPack = metaValue("bank_pack_version")?.toIntOrNull()
            if (recordedPack != null && recordedPack != packVersion) return false
        }
        if (manifestStamp != null) {
            val recordedStamp = metaValue("bank_main_manifest_stamp")
            if (recordedStamp != null && recordedStamp != manifestStamp) return false
        }
        return true
    }

    private suspend fun progress(state: String, packVersion: Int?): KgBankImportProgress =
        KgBankImportProgress(
            imported = scoredCount(),
            expected = EXPECTED_SCORED_COUNT,
            modulesDone = MODULE_ORDER.filter { metaValue("bank_module_${it}_state") == "done" },
            state = state,
            packVersion = packVersion,
        )

    private fun rawCount(sql: String, args: Array<Any> = emptyArray()): Int = try {
        // 走 SimpleSQLiteQuery 重载（与 KgNativeStore.searchQuestions 同路），
        // 不用 query(String, Object[]) 的 @Nullable 数组签名。
        db.openHelper.readableDatabase.query(SimpleSQLiteQuery(sql, args)).use { cursor ->
            if (cursor.moveToFirst()) cursor.getInt(0) else 0
        }
    } catch (_: Exception) {
        0
    }

    private fun scoredCount(): Int =
        rawCount("SELECT COUNT(*) FROM questions WHERE scored = 1")

    private fun moduleCount(module: String): Int =
        rawCount("SELECT COUNT(*) FROM questions WHERE module = ? AND scored = 1", arrayOf<Any>(module))

    private suspend fun metaValue(key: String): String? = db.metaDao().get(key)?.value

    private suspend fun setMeta(pairs: Map<String, String>) {
        try {
            db.metaDao().upsertAll(pairs.map { (k, v) -> KgMetaEntity(k, v) })
        } catch (_: Exception) {
            // meta 写失败不阻断灌库；下次启动靠库内实数与模块状态续灌。
        }
    }

    // -----------------------------------------------------------------------
    // FTS 批量导入处理（停触发器 -> 灌完 rebuild -> 恢复触发器）
    // -----------------------------------------------------------------------

    private val ftsColumns: List<String>
        get() = when (ftsMode) {
            KgFtsMode.STEM_ONLY_DEFERRED -> listOf("stem")
            KgFtsMode.FULL_DEFERRED -> listOf("stem", "analysis")
            KgFtsMode.OFF -> emptyList()
        }

    /**
     * 灌前：按策略重建 FTS 表（列不一致才重建）并停掉同步触发器，避免逐行维护索引。
     * 崩溃/杀进程后 meta bank_fts_state=importing，下次启动续灌并在收尾恢复（自愈）。
     * v147:开库回调已不再建 FTS(onOpen 只读),FTS 建/删只归本导入器;
     * 进程中途被杀靠 meta bank_fts_state=importing 下次续灌收尾。
     */
    private suspend fun prepareFtsForBulkImport() {
        try {
            val sqlite = db.openHelper.writableDatabase
            for (trigger in listOf(
                "trg_questions_fts_insert", "trg_questions_fts_delete",
                "trg_questions_fts_update",
                "questions_fts_ai", "questions_fts_ad", "questions_fts_au",
            )) {
                sqlite.execSQL("DROP TRIGGER IF EXISTS $trigger")
            }
            val existing = try {
                sqlite.query(
                    "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'questions_fts'",
                ).use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) ?: "" else "" }
            } catch (_: Exception) {
                ""
            }
            val wantAnalysis = ftsMode == KgFtsMode.FULL_DEFERRED
            val hasAnalysis = existing.contains("analysis")
            when {
                ftsMode == KgFtsMode.OFF ->
                    sqlite.execSQL("DROP TABLE IF EXISTS questions_fts")

                existing.isEmpty() || hasAnalysis != wantAnalysis -> {
                    sqlite.execSQL("DROP TABLE IF EXISTS questions_fts")
                    sqlite.execSQL(
                        "CREATE VIRTUAL TABLE questions_fts USING fts5(" +
                            ftsColumns.joinToString(", ") +
                            ", content='questions', content_rowid='rowid', tokenize='trigram')",
                    )
                }
            }
            setMeta(mapOf("bank_fts_state" to "importing"))
        } catch (_: Exception) {
            // FTS 处理失败只降级搜索（LIKE 回退），不阻断灌库。
        }
    }

    private suspend fun finalizeFtsIfNeeded() {
        if (metaValue("bank_fts_state") != "ready") finalizeFts()
    }

    /** v147 OFF 收尾:删旧 FTS 表+触发器(旧版 onOpen 建回的残留),只在存在时删。 */
    private fun dropFtsIfPresent() {
        try {
            val sqlite = db.openHelper.writableDatabase
            val exists = sqlite.query(
                "SELECT name FROM sqlite_master WHERE name IN " +
                    "('questions_fts','trg_questions_fts_insert'," +
                    "'trg_questions_fts_delete','trg_questions_fts_update')",
            ).use { it.moveToFirst() }
            if (!exists) return
            for (trigger in listOf(
                "trg_questions_fts_insert", "trg_questions_fts_delete",
                "trg_questions_fts_update",
                "questions_fts_ai", "questions_fts_ad", "questions_fts_au",
            )) {
                sqlite.execSQL("DROP TRIGGER IF EXISTS $trigger")
            }
            sqlite.execSQL("DROP TABLE IF EXISTS questions_fts")
        } catch (_: Exception) {
            // 清残留失败只降级搜索(LIKE 回退),不阻断灌库/启动。
        }
    }

    /** 灌后：rebuild 一次 + 恢复同步触发器；FTS 不可用（设备未编入 trigram）只降级搜索不崩。 */
    private suspend fun finalizeFts() {
        try {
            val sqlite = db.openHelper.writableDatabase
            if (ftsMode == KgFtsMode.OFF) {
                // v147:OFF 必须真删表+触发器(旧版只置 ready,残留索引继续占内存/IO)
                dropFtsIfPresent()
            } else {
                val cols = ftsColumns.joinToString(", ")
                val newCols = ftsColumns.joinToString(", ") { "new.$it" }
                val oldCols = ftsColumns.joinToString(", ") { "old.$it" }
                // 先删后建：旧残留全量列触发器若留着,IF NOT EXISTS 会误留坏触发器。
                for (trigger in listOf(
                    "trg_questions_fts_insert", "trg_questions_fts_delete",
                    "trg_questions_fts_update",
                    "questions_fts_ai", "questions_fts_ad", "questions_fts_au",
                )) {
                    sqlite.execSQL("DROP TRIGGER IF EXISTS $trigger")
                }
                sqlite.execSQL("INSERT INTO questions_fts(questions_fts) VALUES('rebuild')")
                sqlite.execSQL(
                    "CREATE TRIGGER IF NOT EXISTS trg_questions_fts_insert " +
                        "AFTER INSERT ON questions BEGIN " +
                        "INSERT INTO questions_fts (rowid, $cols) VALUES (new.rowid, $newCols); END",
                )
                sqlite.execSQL(
                    "CREATE TRIGGER IF NOT EXISTS trg_questions_fts_delete " +
                        "AFTER DELETE ON questions BEGIN " +
                        "INSERT INTO questions_fts (questions_fts, rowid, $cols) " +
                        "VALUES ('delete', old.rowid, $oldCols); END",
                )
                sqlite.execSQL(
                    "CREATE TRIGGER IF NOT EXISTS trg_questions_fts_update " +
                        "AFTER UPDATE OF $cols ON questions BEGIN " +
                        "INSERT INTO questions_fts (questions_fts, rowid, $cols) " +
                        "VALUES ('delete', old.rowid, $oldCols); " +
                        "INSERT INTO questions_fts (rowid, $cols) VALUES (new.rowid, $newCols); END",
                )
            }
            setMeta(
                mapOf(
                    "bank_fts_state" to "ready",
                    "bank_fts_mode" to ftsMode.metaValue,
                ),
            )
        } catch (e: Exception) {
            setMeta(
                mapOf(
                    "bank_fts_state" to "unavailable",
                    "bank_fts_error" to (e.message ?: e.javaClass.simpleName),
                ),
            )
        }
    }
}
