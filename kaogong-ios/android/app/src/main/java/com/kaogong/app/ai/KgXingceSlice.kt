// 河南考公 App 个人自用 · 原生重构 v144 安卓行测垂直切片
// 拟入仓路径：kaogong-ios/android/app/src/main/java/com/kaogong/app/ai/KgXingceSlice.kt
// 依赖同包 P0 文件：KgNativeStore.kt（Room 数据层）+ KgBookshelfLayout.kt（书架/底栏组件）。
// 只用工程现有依赖（Compose Material3 / activity-compose / coroutines 1.8.1 / 框架 org.json），
// 不新增导航、ViewModel 等依赖；Room 由 gradle 最小 diff 引入（见 gradle.diff）。
//
// 教学口径（定版）：每屏人话写明干嘛 + 先给例子、术语后置；一条线唯一主按钮；
// 不打卡、不点卡进二级页；把握度系统判断、不让用户点。底栏五大项与 iOS 一致：
// 行测 / 申论 / 学习（中间、默认）/ 课程 / 我的（KG_BOTTOM_TABS / KG_DEFAULT_TAB_INDEX）。
// 题库全混主题库按模块刷，不设任何地区专项/模拟/补充单独入口；地区只是题目字段。
// 出题只出计分池（scoredOnly=true，未经门禁判定的题不进刷题，fail-closed）。
// 所有 DAO 调用 suspend + Dispatchers.IO，绝不在主线程查库、不开 allowMainThreadQueries。
// 红线：同步码 / API Key 绝不写入 progress / meta；本文件不碰同步与共行逻辑。
// 状态：未编译、未真机验证（见 slices-complete/README.md）。
// v144 补齐（slices-complete）：申论/课程/我的不再占位/空书架——由集成层把旧页
// 以 legacy 槽位嵌进来（legacyEssay/legacyCourses/legacyMine，旧页自带同步/批改/
// 带练/错题收藏）；模考/今日教学/全部工具以回调进旧 Screen 栈（onOpenMock/
// onOpenTodayTeaching/onOpenTools），不重写。安卓推荐入口是 KgSliceTabContent
// 嵌进旧 RootContent（旧栈/三锁/底栏全保留），KgXingceSliceRoot 保留给独立灰度。
// 子任务 E 功能完全补残余：分类练（onOpenCats→旧 CategoryPageView 大类/小类/
// 入门5·标准10·强化20）、时政答题链（onOpenShizhengLegacy→旧 ShizhengView 带练+
// 刷题+错题重做，缓存列表只作离线看条目、不替代答题链）、出口到期复测
// （学习页直接嵌旧 ExitReviewDueCard，无到期自隐藏）、双账对齐（切片答题写穿
// 旧 Store 单账 + 展示互读取大，见 kgRecordAnswerToLegacy）。
// 子任务 F 练习锁统一：切片所有刷题入口（行测模块/学习书架直达/继续刷题/
// 题目列表/做题页）统一旧 PracticeView 口径——未过关 1 节必修只显锁卡+去学
// 入口，判定走旧 practiceUnlocked（必修过关>=1，选修不计），守卫收在
// KgSliceCore 一处（入口层不再另判，避免双锁口径漂移）。分类练走旧栈守卫、
// 模考走旧页 6 课锁、时政/范文首日不锁先带练，均不在此重复加锁。
package com.kaogong.app.ai

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import kotlin.random.Random

// ---------------------------------------------------------------------------
// 行测模块（key 与现有 NativeActivity 的 MODULES / FENBI_CATS 对齐，导入器必须映射到这组 key）
// 图形推理在现有分类里是判断推理的子类（sub），不单独成模块、更不单独成入口。
// ---------------------------------------------------------------------------

data class KgXingceModule(
    val key: String,
    val title: String,
    val coverLabel: String,
    /** 人话一行：这块到底考什么，零基础先看这句。 */
    val humanLine: String,
    /** 一句小例子，先看例子再做题。 */
    val example: String,
)

val KG_XINGCE_MODULES: List<KgXingceModule> = listOf(
    KgXingceModule(
        "politics", "政治理论", "政",
        "考党和国家的大政方针，靠平时积累，不靠算。",
        "例：问「新质生产力的特点」，先想课上讲过的原话，再对选项。",
    ),
    KgXingceModule(
        "common", "常识判断", "常",
        "法律、科技、历史、地理什么都问一点，知道就是知道。",
        "例：问哪部法律管劳动合同，先排除明显不对的，再选最像的。",
    ),
    KgXingceModule(
        "verbal", "言语理解与表达", "言",
        "读一段话，选最贴合原意的一句；或给空缺处选最合适的词。",
        "例：段落说「他坚持了十年」，主旨多半落在「坚持」上，不选只讲细节的选项。",
    ),
    KgXingceModule(
        "math", "数量关系", "数",
        "小学到初中难度的数学题，考的是列式子、找捷径，不是硬算。",
        "例：两人相向而行求相遇时间，先写「路程 ÷ 速度和」，再代数。",
    ),
    KgXingceModule(
        "logic", "判断推理", "判",
        "给规则让你推：图形找规律、定义对号入座、逻辑推结论。",
        "例：图形一排小方块越来越多，先数个数，再看位置怎么动。",
    ),
    KgXingceModule(
        "data", "资料分析", "资",
        "给一张统计表或一段数据，算增长率、比重这类数。",
        "例：今年比去年多多少，先找两个数，再用「差 ÷ 去年」。",
    ),
)

fun kgXingceModule(key: String): KgXingceModule? = KG_XINGCE_MODULES.firstOrNull { it.key == key }

// ---------------------------------------------------------------------------
// 切片进度（写 Room progress 表，key 固定；只存学习进度，绝不存同步码/Key）
// value_json 结构 v1：{v,module,questionId,offset,index,done,right,lastAt,
//                      perModule:{<module>:{done,right}}}
// ---------------------------------------------------------------------------

const val KG_XINGCE_PROGRESS_KEY: String = "xingce_slice_progress_v1"

data class KgXingceProgress(
    val module: String? = null,
    val questionId: String? = null,
    val offset: Int = 0,
    val index: Int = 0,
    val done: Int = 0,
    val right: Int = 0,
    val lastAtSec: Long = 0L,
    val perModule: Map<String, Pair<Int, Int>> = emptyMap(),
) {
    fun toJson(): String {
        val per = JSONObject()
        perModule.forEach { (k, v) ->
            per.put(k, JSONObject().put("done", v.first).put("right", v.second))
        }
        return JSONObject()
            .put("v", 1)
            .put("module", module ?: JSONObject.NULL)
            .put("questionId", questionId ?: JSONObject.NULL)
            .put("offset", offset)
            .put("index", index)
            .put("done", done)
            .put("right", right)
            .put("lastAt", lastAtSec)
            .put("perModule", per)
            .toString()
    }

    companion object {
        fun fromJson(raw: String?): KgXingceProgress {
            if (raw.isNullOrBlank()) return KgXingceProgress()
            return try {
                val o = JSONObject(raw)
                val per = mutableMapOf<String, Pair<Int, Int>>()
                val perObj = o.optJSONObject("perModule")
                if (perObj != null) {
                    val keys = perObj.keys()
                    while (keys.hasNext()) {
                        val k = keys.next()
                        val v = perObj.optJSONObject(k)
                        if (v != null) per[k] = v.optInt("done", 0) to v.optInt("right", 0)
                    }
                }
                KgXingceProgress(
                    module = o.optString("module").takeIf { it.isNotEmpty() && it != "null" },
                    questionId = o.optString("questionId").takeIf { it.isNotEmpty() && it != "null" },
                    offset = o.optInt("offset", 0).coerceAtLeast(0),
                    index = o.optInt("index", 0).coerceAtLeast(0),
                    done = o.optInt("done", 0).coerceAtLeast(0),
                    right = o.optInt("right", 0).coerceAtLeast(0),
                    lastAtSec = o.optLong("lastAt", 0L),
                    perModule = per,
                )
            } catch (_: Exception) {
                // 进度 JSON 坏了就从零开始，不让坏数据把页面带崩；旧进度仍在旧快照里（双写期）。
                KgXingceProgress()
            }
        }
    }
}

// ---------------------------------------------------------------------------
// 选项 / 答案解析（options_json / answer 口径见共享 schema：导入器统一一种口径）
// 容错：options_json 为字符串数组或 [{text|label|content}]；answer 为下标字符串或字母。
// 解析不出正解时返回 -1，做题页明示「答案口径异常」且不判对错、不写进度（fail-closed）。
// ---------------------------------------------------------------------------

fun kgParseOptions(optionsJson: String): List<String> {
    return try {
        val arr = JSONArray(optionsJson)
        val out = mutableListOf<String>()
        for (i in 0 until arr.length()) {
            val item = arr.opt(i)
            val text = when (item) {
                is String -> item
                is JSONObject -> item.optString("text")
                    .ifEmpty { item.optString("label") }
                    .ifEmpty { item.optString("content") }
                    .ifEmpty { item.optString("title") }
                else -> item?.toString() ?: ""
            }
            // 去掉选项自带的「A.」前缀，页面统一自己标字母，避免 A. A. 重复。
            out += text.trim().replace(Regex("^[A-Ha-h][.、．:：]\\s*"), "")
        }
        out // v152 不过滤空选项,保留原始下标防判分错位
    } catch (_: Exception) {
        emptyList()
    }
}

/** answer → 0 起下标；字母 A-H 或数字下标（0 起；若全库为 1 起，导入器须先统一，见 REPORT 风险）。 */
fun kgParseAnswerIndex(answer: String, optionCount: Int): Int {
    val a = answer.trim().uppercase()
    if (a.isEmpty() || optionCount <= 0) return -1
    val idx = when {
        a.length == 1 && a[0] in 'A'..'H' -> a[0] - 'A'
        a.all { it.isDigit() } -> a.toIntOrNull() ?: -1
        else -> -1
    }
    return if (idx in 0 until optionCount) idx else -1
}

/** 原始选项（不剥「A.」前缀）：写穿旧账时用，与旧刷题 record 的 qKey 口径一致。 */
fun kgRawOptions(optionsJson: String): List<String> = try {
    val arr = JSONArray(optionsJson)
    (0 until arr.length()).map { i ->
        val item = arr.opt(i)
        when (item) {
            is String -> item
            is JSONObject -> item.optString("text")
                .ifEmpty { item.optString("label") }
                .ifEmpty { item.optString("content") }
                .ifEmpty { item.optString("title") }
            else -> item?.toString() ?: ""
        }
    }
} catch (_: Exception) {
    emptyList()
}

/**
 * 双账对齐（子任务 E）：旧 Store 是唯一权威账（已做/答对/错题/复测/同步），
 * 切片 progress 只留续学位置与本机计数兜底。切片每答一题（已判分、选项已锁定，
 * 不重复触发）同步写穿旧账，口径与旧刷题一致：
 * - iso:<qid> 题包题：只记题号/勾选/模块长名（recordIsoAnswer）+ 本地错题计数
 *   （recordIsoWrong/clearIsoWrong），题面绝不进 WrongItem/reviewQueue/同步明文；
 * - main:<id> 主库题：走旧 record() 全套（错题本/1-3-7-14 复测/事件账本），
 *   材料按导入器合并标记拆回 d/s、选项用原始文本，qKey 与旧刷题同题一致；
 *   doneByMod 记「大类/小类」（小类须在 FENBI_CATS 该大类下才记小类，否则记大类）；
 * - 未知 id 命名空间：fail-closed 不写旧账（导入器只产 main:/iso: 两类）。
 * pickedOriginal/correctOriginal 均为洗牌前原下标。展示侧互读：模块已做/答对
 * 取 max(旧账 doneOfCat/rightOfCat, 切片 perModule)，写穿后旧账恒不小于切片，
 * max 只兜写穿上线前的切片本机计数（切片未曾交付，该计数实际为零）。
 */
fun kgRecordAnswerToLegacy(
    ctx: android.content.Context,
    legacy: Store,
    moduleKey: String,
    question: KgQuestionEntity,
    pickedOriginal: Int,
    correctOriginal: Int,
    correct: Boolean,
) {
    val longName = kgXingceModule(moduleKey)?.title ?: moduleKey
    when {
        question.id.startsWith("iso:") -> {
            val qid = question.id.removePrefix("iso:")
            if (qid.isEmpty()) return
            legacy.recordIsoAnswer(qid, correct, pickedOriginal, longName)
            val legacyQid = legacy.isoLegacyQid(qid)
            if (correct) clearIsoWrong(ctx, qid, legacyQid)
            else recordIsoWrong(ctx, qid, legacyQid)
        }
        question.id.startsWith("main:") -> {
            val mainId = question.id.removePrefix("main:").toIntOrNull() ?: return
            val marker = "\n【材料结束】\n"
            val cut = question.stem.indexOf(marker)
            val material = if (cut >= 0) question.stem.substring(0, cut) else ""
            val stemOnly = if (cut >= 0) question.stem.substring(cut + marker.length) else question.stem
            val sub = question.sub?.trim().orEmpty()
            val subValid = sub.isNotEmpty() && FENBI_CATS.firstOrNull { it.name == longName }
                ?.subs?.any { it.name == sub } == true
            val catKey = if (subValid) "$longName/$sub" else longName
            legacy.record(
                catKey,
                Question(
                    id = mainId, s = stemOnly, o = kgRawOptions(question.optionsJson),
                    a = correctOriginal, w = question.analysis ?: "", d = material,
                    mod = longName, subcat = if (subValid) catKey else "",
                ),
                correct, pickedOriginal, "新版行测切片",
            )
        }
        else -> Unit // 未知命名空间不写旧账，防污染统计/错题
    }
}

// ---------------------------------------------------------------------------
// 路由（切片内部一条线，不引导航库；返回逐级退）
// ---------------------------------------------------------------------------

private sealed interface KgSliceRoute {
    data object Root : KgSliceRoute
    data class QuestionList(val moduleKey: String) : KgSliceRoute
    data class Quiz(
        val moduleKey: String,
        val questions: List<KgQuestionEntity>,
        val startIndex: Int,
        val baseOffset: Int,
    ) : KgSliceRoute

    data object ShizhengList : KgSliceRoute
    data class ShizhengDetail(val item: KgContentItemEntity) : KgSliceRoute
    data class LessonDetail(val lesson: KgLessonEntity) : KgSliceRoute
}

/**
 * 行测垂直切片根组件（独立五页壳，灰度/回滚用）。
 * 申论/课程/我的优先嵌旧页：legacyEssay/legacyCourses/legacyMine 非空时直接渲染
 * 旧页（旧页须由集成层用同一 legacy Store 构造并接好其内部导航回调）；
 * 为空才回退占位/新库书架/新库我的——翻入口时三槽必须传满，否则功能仍丢。
 * 模考/今日教学/全部工具走回调进旧导航栈，本文件不重写整卷计时与带练。
 */
@Composable
fun KgXingceSliceRoot(
    store: KgNativeStore,
    onExitToLegacy: (() -> Unit)? = null,
    modifier: Modifier = Modifier,
    legacyEssay: (@Composable () -> Unit)? = null,
    legacyCourses: (@Composable () -> Unit)? = null,
    legacyMine: (@Composable () -> Unit)? = null,
    onOpenMock: (() -> Unit)? = null,
    onOpenTodayTeaching: (() -> Unit)? = null,
    onOpenTools: (() -> Unit)? = null,
    // 子任务 E：旧 Store（出口复测卡+答题写穿单账）与分类练/时政答题链入口，
    // 独立灰度也须传满，否则对应功能无入口（与模考等回调同口径）。
    // 子任务 F：legacyStore 也是练习锁判定源，未传时 fail-closed 只显锁卡。
    legacyStore: Store? = null,
    onOpenCats: (() -> Unit)? = null,
    onOpenShizhengLegacy: (() -> Unit)? = null,
    // v148学习页范文/错题直达(与iOS切片对齐,不再只藏全部工具里多一跳)
    onOpenFanwen: (() -> Unit)? = null,
    onOpenWrong: (() -> Unit)? = null,
) {
    var tab by rememberSaveable { mutableIntStateOf(KG_DEFAULT_TAB_INDEX) }
    KgSliceCore(
        store = store,
        tab = tab,
        onGoTab = { tab = it },
        showBottomBar = true,
        legacyEssay = legacyEssay,
        legacyCourses = legacyCourses,
        legacyMine = legacyMine,
        onOpenMock = onOpenMock,
        onOpenTodayTeaching = onOpenTodayTeaching,
        onOpenTools = onOpenTools,
        onExitToLegacy = onExitToLegacy,
        legacyStore = legacyStore,
        onOpenCats = onOpenCats,
        onOpenShizhengLegacy = onOpenShizhengLegacy,
        onOpenFanwen = onOpenFanwen,
        onOpenWrong = onOpenWrong,
        modifier = modifier,
    )
}

/**
 * 推荐入口（安卓）：只接管行测(tab=0)/学习(tab=2) 两页内容，不自带 Scaffold/底栏，
 * 嵌在旧 RootContent 里——旧 Screen 栈（申论详情/课程带练 Coach/模考 MockList+
 * MockExam 计时/全部工具/错题收藏）、三锁守卫、底栏、启动链全部原样保留，
 * 翻入口后申论/课程/我的仍是旧页，功能不丢。集成层须在同一调用点渲染本组件
 * （tab 0/2 共用一处），否则内部 route 状态在切页时重置。
 * onOpenMock/onOpenTodayTeaching/onOpenTools 由集成层 push 旧 Screen；
 * onGoTab 切旧底栏页签；onExitToLegacy 写开关 false 并切回旧行测/学习页。
 */
@Composable
fun KgSliceTabContent(
    store: KgNativeStore,
    tab: Int,
    onGoTab: (Int) -> Unit,
    onOpenMock: () -> Unit,
    onOpenTodayTeaching: () -> Unit,
    onOpenTools: () -> Unit,
    onExitToLegacy: (() -> Unit)? = null,
    modifier: Modifier = Modifier,
    // 子任务 E：legacyStore=旧 Store 同一实例（出口复测卡/单账写穿/展示互读）；
    // onOpenCats/onOpenShizhengLegacy 由集成层 push 旧 Screen.Cats/Screen.Shizheng
    // （分类练与时政答题链走旧页全套，练习锁由旧栈守卫统一判定）。
    // 子任务 F：legacyStore 同时是切片刷题练习锁判定源，集成层必须传满。
    legacyStore: Store? = null,
    onOpenCats: (() -> Unit)? = null,
    onOpenShizhengLegacy: (() -> Unit)? = null,
    // v148学习页范文/错题直达(与iOS切片对齐,不再只藏全部工具里多一跳)
    onOpenFanwen: (() -> Unit)? = null,
    onOpenWrong: (() -> Unit)? = null,
) {
    KgSliceCore(
        store = store,
        tab = tab,
        onGoTab = onGoTab,
        showBottomBar = false,
        legacyEssay = null,
        legacyCourses = null,
        legacyMine = null,
        onOpenMock = onOpenMock,
        onOpenTodayTeaching = onOpenTodayTeaching,
        onOpenTools = onOpenTools,
        onExitToLegacy = onExitToLegacy,
        legacyStore = legacyStore,
        onOpenCats = onOpenCats,
        onOpenShizhengLegacy = onOpenShizhengLegacy,
        onOpenFanwen = onOpenFanwen,
        onOpenWrong = onOpenWrong,
        modifier = modifier,
    )
}

@Composable
private fun KgSliceCore(
    store: KgNativeStore,
    tab: Int,
    onGoTab: (Int) -> Unit,
    showBottomBar: Boolean,
    legacyEssay: (@Composable () -> Unit)? = null,
    legacyCourses: (@Composable () -> Unit)? = null,
    legacyMine: (@Composable () -> Unit)? = null,
    onOpenMock: (() -> Unit)?,
    onOpenTodayTeaching: (() -> Unit)?,
    onOpenTools: (() -> Unit)?,
    onExitToLegacy: (() -> Unit)?,
    legacyStore: Store?,
    onOpenCats: (() -> Unit)?,
    onOpenShizhengLegacy: (() -> Unit)?,
    onOpenFanwen: (() -> Unit)? = null,
    onOpenWrong: (() -> Unit)? = null,
    modifier: Modifier = Modifier,
) {
    val ctx = LocalContext.current
    var route by remember { mutableStateOf<KgSliceRoute>(KgSliceRoute.Root) }
    var progress by remember { mutableStateOf(KgXingceProgress()) }
    var counts by remember { mutableStateOf<Map<String, Int>?>(null) }
    val scope = rememberCoroutineScope()

    // 首屏：读进度（续学位置）+ 各模块计分池题数，全走 IO。
    LaunchedEffect(store) {
      try {
        val loaded = withContext(Dispatchers.IO) {
            val p = KgXingceProgress.fromJson(store.progressGet(KG_XINGCE_PROGRESS_KEY))
            val c = KG_XINGCE_MODULES.associate { m ->
                m.key to store.questionsCount(m.key, sub = null, scoredOnly = true)
            }
            p to c
        }
        progress = loaded.first
        counts = loaded.second
      } catch (_: Throwable) { /* v145:灌库竞态/锁库不闪退,计数留空 */ }
    }

    fun recordAnswer(
        moduleKey: String, question: KgQuestionEntity, offset: Int, index: Int,
        correct: Boolean, pickedOriginal: Int, correctOriginal: Int,
    ) {
        val nowSec = System.currentTimeMillis() / 1000L
        val per = progress.perModule.toMutableMap()
        val old = per[moduleKey] ?: (0 to 0)
        per[moduleKey] = (old.first + 1) to (old.second + if (correct) 1 else 0)
        val next = progress.copy(
            module = moduleKey,
            questionId = question.id,
            offset = offset,
            index = index,
            done = progress.done + 1,
            right = progress.right + if (correct) 1 else 0,
            lastAtSec = nowSec,
            perModule = per,
        )
        progress = next
        scope.launch(Dispatchers.IO) {
            try { store.progressPut(KG_XINGCE_PROGRESS_KEY, next.toJson(), nowSec) } catch (_: Throwable) {}
        }
        // 单账写穿：旧 Store 为权威账（错题/复测/同步都在旧账），切片计数只兜底展示。
        if (legacyStore != null) {
            kgRecordAnswerToLegacy(
                ctx.applicationContext, legacyStore, moduleKey, question,
                pickedOriginal, correctOriginal, correct,
            )
        }
    }

    // 展示互读：旧账各模块已做/答对（doneVersion 状态变化触发重组刷新）。
    val legacyCounts: Map<String, Pair<Int, Int>> = if (legacyStore == null) {
        emptyMap()
    } else {
        KG_XINGCE_MODULES.associate { m ->
            m.key to (legacyStore.doneOfCat(m.title) to legacyStore.rightOfCat(m.title))
        }
    }
    val legacyDoneTotal = legacyStore?.doneDisplay ?: 0
    val legacyRightTotal = legacyStore?.rightCount ?: 0

    // v147 用户定:课程与刷题全部开放,practiceUnlocked 恒 true;
    // legacyStore 未传时同样放行,不再显锁卡。
    val practiceOk = remember(legacyStore?.roundPassed, legacyStore?.lessonPassed) {
        legacyStore?.let { practiceUnlocked(ctx, it) } ?: true
    }
    // 锁卡「去学」出路：优先今日教学一条线（旧 Coach 带练）；独立灰度未传
    // 回调时回学习页（今日教学卡在那里），不留点了没反应的空按钮。
    val goLearn: () -> Unit = {
        if (onOpenTodayTeaching != null) onOpenTodayTeaching()
        else onGoTab(KG_DEFAULT_TAB_INDEX)
    }

    fun back() {
        route = when (val r = route) {
            is KgSliceRoute.Quiz -> KgSliceRoute.QuestionList(r.moduleKey)
            is KgSliceRoute.ShizhengDetail -> KgSliceRoute.ShizhengList
            else -> KgSliceRoute.Root
        }
    }
    // 嵌旧 RootContent 时：route 非 Root 本 handler 后注册优先退一层；
    // route=Root 时禁用，旧栈/切页/双击退出 handler 原样生效。
    BackHandler(enabled = route !is KgSliceRoute.Root) { back() }

    val content: @Composable () -> Unit = {
        when (val r = route) {
            is KgSliceRoute.Root -> when (tab) {
                // 行测页练习锁：未过关 1 节必修只显锁卡+去学（同旧
                // PracticeView，模考/分类/模块入口一并藏在锁后不绕锁）。
                0 -> if (!practiceOk) {
                    KgPracticeLockedScreen(onGoLearn = goLearn)
                } else KgModuleListScreen(
                    counts = counts,
                    progress = progress,
                    legacyCounts = legacyCounts,
                    onOpenCats = onOpenCats,
                    onOpenModule = { route = KgSliceRoute.QuestionList(it) },
                    onContinue = {
                        val m = progress.module
                        if (m != null && kgXingceModule(m) != null) {
                            route = KgSliceRoute.QuestionList(m)
                        } else {
                            onGoTab(KG_DEFAULT_TAB_INDEX)
                        }
                    },
                    onOpenMock = onOpenMock,
                )

                // 申论：旧页全套（真题/范文/批改/教程）优先，槽空才占位（独立灰度兜底）
                1 -> if (legacyEssay != null) legacyEssay() else
                    KgShenlunPlaceholderScreen(onGoStudy = { onGoTab(KG_DEFAULT_TAB_INDEX) })
                // 课程：旧 RepeatView/Coach 带练优先，不再是可能为空的新库书架
                3 -> if (legacyCourses != null) legacyCourses() else KgCoursesScreen(
                    store = store,
                    onOpenLesson = { route = KgSliceRoute.LessonDetail(it) },
                    onGoStudy = { onGoTab(KG_DEFAULT_TAB_INDEX) },
                )

                // 我的：旧 MineView（同步/错题/收藏/设置/版本）优先
                4 -> if (legacyMine != null) legacyMine() else KgMineScreen(
                    progress = progress,
                    onContinue = { onGoTab(KG_DEFAULT_TAB_INDEX) },
                    onExitToLegacy = onExitToLegacy,
                )

                else -> KgStudyHomeScreen(
                    counts = counts,
                    progress = progress,
                    practiceOk = practiceOk,
                    onGoLearn = goLearn,
                    legacyStore = legacyStore,
                    legacyCounts = legacyCounts,
                    legacyDoneTotal = legacyDoneTotal,
                    legacyRightTotal = legacyRightTotal,
                    onOpenShizhengLegacy = onOpenShizhengLegacy,
                    onOpenModule = { key ->
                        onGoTab(0)
                        route = KgSliceRoute.QuestionList(key)
                    },
                    onContinue = {
                        val m = progress.module
                        if (m != null && kgXingceModule(m) != null) {
                            onGoTab(0)
                            route = KgSliceRoute.QuestionList(m)
                        } else {
                            onGoTab(0)
                        }
                    },
                    onOpenShizheng = { route = KgSliceRoute.ShizhengList },
                    onOpenTodayTeaching = onOpenTodayTeaching,
                    onOpenMock = onOpenMock,
                    onOpenTools = onOpenTools,
                    onOpenFanwen = onOpenFanwen,
                    onOpenWrong = onOpenWrong,
                )
            }

            // 题目列表守卫：书架直达/续学 route/状态恢复绕过入口呈现时，
            // 这里仍只显锁卡，不出题面（与旧 Quiz 页守卫同口径）。
            is KgSliceRoute.QuestionList -> if (!practiceOk) {
                KgPracticeLockedScreen(onGoLearn = goLearn)
            } else KgQuestionListScreen(
                store = store,
                moduleKey = r.moduleKey,
                resumeOffset = if (progress.module == r.moduleKey) progress.offset else 0,
                onBack = { back() },
                onOpenQuiz = { questions, startIndex, baseOffset ->
                    route = KgSliceRoute.Quiz(r.moduleKey, questions, startIndex, baseOffset)
                },
            )

            // 做题页守卫：同上，未解锁不进做题、不记账。
            is KgSliceRoute.Quiz -> if (!practiceOk) {
                KgPracticeLockedScreen(onGoLearn = goLearn)
            } else KgQuizScreen(
                moduleKey = r.moduleKey,
                questions = r.questions,
                startIndex = r.startIndex,
                baseOffset = r.baseOffset,
                onBack = { back() },
                onAnswered = { question, offset, index, correct, pickedOriginal, correctOriginal ->
                    recordAnswer(
                        r.moduleKey, question, offset, index, correct,
                        pickedOriginal, correctOriginal,
                    )
                },
                onFinished = { back() },
            )

            is KgSliceRoute.ShizhengList -> KgShizhengListScreen(
                store = store,
                onBack = { back() },
                onOpen = { route = KgSliceRoute.ShizhengDetail(it) },
            )

            is KgSliceRoute.ShizhengDetail -> Column(Modifier.fillMaxSize()) {
                KgTopBar(title = "时政详情", onBack = { back() })
                KgReadingPage(
                    title = r.item.title,
                    humanLine = listOfNotNull(
                        r.item.date?.takeIf { it.isNotBlank() },
                        r.item.source?.takeIf { it.isNotBlank() }?.let { "来源：$it" },
                    ).joinToString(" · ").ifEmpty { "先看标题和第一段，记住时间、地点、做了什么。" },
                    paragraphs = (r.item.body ?: "")
                        .split(Regex("\\n+"))
                        .map { it.trim() }
                        .filter { it.isNotEmpty() }
                        .ifEmpty { listOf("这条时政暂时只有标题，正文还没缓存下来。先记住标题里的时间和事，正文补上后这里会显示全文。") },
                    modifier = Modifier.weight(1f),
                )
            }

            is KgSliceRoute.LessonDetail -> Column(Modifier.fillMaxSize()) {
                KgTopBar(title = "课程", onBack = { back() })
                KgReadingPage(
                    title = r.lesson.title,
                    humanLine = r.lesson.humanLine?.takeIf { it.isNotBlank() }
                        ?: "这节课先看老师怎么做，再照着点，不用一上来自己写。",
                    paragraphs = listOf(
                        "这节课的步骤播放（看老师做 → 照点 → 半成品填空 → 拼装模仿 → 独立短题）下一批接入。",
                        "例：先看老师把一道题拆成三步，你照着点一遍，再自己做一道短的，过关才刷题。",
                    ),
                    modifier = Modifier.weight(1f),
                )
            }
        }
    }

    if (showBottomBar) {
        Scaffold(
            modifier = modifier.fillMaxSize(),
            containerColor = MaterialTheme.colorScheme.background,
            bottomBar = {
                if (route is KgSliceRoute.Root) {
                    KgBottomBar(
                        selectedIndex = tab,
                        onSelect = { onGoTab(it) },
                    )
                }
            },
        ) { padding ->
            Box(Modifier.fillMaxSize().padding(padding)) { content() }
        }
    } else {
        // 嵌旧 RootContent：外层 Scaffold 已给底栏与安全区 padding，此处不再套一层，
        // 避免双底栏/双倍内边距。
        Box(modifier.fillMaxSize()) { content() }
    }
}

// ---------------------------------------------------------------------------
// 通用小组件（人话头 / 顶栏 / 空状态，全部原创）
// ---------------------------------------------------------------------------

@Composable
private fun KgTopBar(title: String, onBack: () -> Unit) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        TextButton(onClick = onBack) { Text("← 返回", fontSize = 15.sp) }
        Text(title, fontSize = 17.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant, thickness = 1.dp)
}

/** 每屏开头：先人话说干嘛，再给一句例子，术语不先行。 */
@Composable
private fun KgHumanHeader(title: String, humanLine: String, example: String) {
    Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp)) {
        // v155 文库8风五页统一英文小字(只借布局)
        val english = when (title) {
            "行测练哪一块" -> "00 / APTITUDE TEST"
            "今天学什么" -> "02 / STUDY"
            else -> ""
        }
        if (english.isNotEmpty()) Text(english, fontSize = 11.sp, letterSpacing = 2.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant)
        Text(title, fontSize = 24.sp, fontWeight = FontWeight.Bold)
        Spacer(Modifier.height(4.dp))
        Text(humanLine, fontSize = 14.sp, lineHeight = 20.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Spacer(Modifier.height(8.dp))
        Surface(
            shape = RoundedCornerShape(22.dp),
            color = MaterialTheme.colorScheme.surfaceVariant,
            modifier = Modifier.fillMaxWidth(),
        ) {
            Text(
                example,
                fontSize = 13.sp,
                lineHeight = 19.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(12.dp),
            )
        }
    }
}

@Composable
private fun KgLoadingLine(text: String = "正在打开，稍等一下…") {
    Row(
        Modifier.fillMaxWidth().padding(24.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        CircularProgressIndicator()
        Spacer(Modifier.width(12.dp))
        Text(text, fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun KgPrimaryButton(label: String, enabled: Boolean = true, onClick: () -> Unit) {
    Button(
        onClick = onClick,
        enabled = enabled,
        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp).height(52.dp),
        shape = RoundedCornerShape(18.dp),
    ) {
        Text(label, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
    }
}

// ---------------------------------------------------------------------------
// 练习锁卡（子任务 F：双端统一旧口径，未过关 1 节必修只显锁卡+去学入口）
// ---------------------------------------------------------------------------

/** 锁卡本体：直接用旧 LockedCard，文案双端一致，不另造一套锁样式。 */
@Composable
private fun KgPracticeLockedCard(onGoLearn: () -> Unit) {
    LockedCard(
        "行测已开放",
        "课程与刷题已全部开放，直接练。建议先学一课再刷对口题。",
        "去学当前必修课",
        onGoLearn,
    )
}

/** 整页锁（行测页/题目列表/做题页）：只显锁卡+去学，不出模块与题面。 */
@Composable
private fun KgPracticeLockedScreen(onGoLearn: () -> Unit) {
    Column(Modifier.fillMaxSize().padding(horizontal = 16.dp, vertical = 12.dp)) {
        KgPracticeLockedCard(onGoLearn = onGoLearn)
    }
}

// ---------------------------------------------------------------------------
// 学习首页（默认页）：继续学习卡（唯一主按钮）+ 模块书架 + 时政入口
// ---------------------------------------------------------------------------

/** 旧页入口卡（模考/今日教学/全部工具）：人话一行 + 例子式副题，点开进旧页，不重写。 */
@Composable
private fun KgLegacyEntryCard(
    title: String,
    sub: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Card(
        modifier = modifier.fillMaxWidth().clickable(role = Role.Button) { onClick() },
        shape = RoundedCornerShape(20.dp),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
        elevation = CardDefaults.cardElevation(defaultElevation = 1.dp),
    ) {
        Row(Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(title, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
                Spacer(Modifier.height(2.dp))
                Text(
                    sub, fontSize = 13.sp, lineHeight = 18.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            Text("›", fontSize = 20.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
private fun KgStudyHomeScreen(
    counts: Map<String, Int>?,
    progress: KgXingceProgress,
    // 子任务 F：练习锁状态与去学出路由 KgSliceCore 统一判定后传入；
    // 未解锁时继续刷题卡+书架直达换成锁卡，今日教学/时政/工具等不锁。
    practiceOk: Boolean,
    onGoLearn: () -> Unit,
    onOpenModule: (String) -> Unit,
    onContinue: () -> Unit,
    onOpenShizheng: () -> Unit,
    onOpenTodayTeaching: (() -> Unit)? = null,
    onOpenMock: (() -> Unit)? = null,
    onOpenTools: (() -> Unit)? = null,
    legacyStore: Store? = null,
    legacyCounts: Map<String, Pair<Int, Int>> = emptyMap(),
    legacyDoneTotal: Int = 0,
    legacyRightTotal: Int = 0,
    onOpenShizhengLegacy: (() -> Unit)? = null,
    onOpenFanwen: (() -> Unit)? = null,
    onOpenWrong: (() -> Unit)? = null,
) {
    val lastModule = progress.module?.let { kgXingceModule(it) }
    val totalScored = counts?.values?.sum() ?: 0
    val progress01 = if (totalScored > 0) {
        (maxOf(progress.done, legacyDoneTotal).toFloat() / totalScored).coerceIn(0f, 1f)
    } else {
        0f
    }
    // 展示互读取大：写穿后旧账为准，切片本机计数只兜上线前存量。
    val shownDoneTotal = maxOf(progress.done, legacyDoneTotal)
    val shownRightTotal = maxOf(progress.right, legacyRightTotal)
    val shelfItems = KG_XINGCE_MODULES.map { m ->
        val count = counts?.get(m.key)
        val done = maxOf(progress.perModule[m.key]?.first ?: 0, legacyCounts[m.key]?.first ?: 0)
        KgShelfItem(
            id = m.key,
            title = m.title,
            coverLabel = m.coverLabel,
            subtitle = when {
                count == null -> "正在数题…"
                count == 0 -> "题还没灌进来"
                else -> "计分池 $count 题 · 已做 $done"
            },
            humanLine = m.humanLine,
            progress01 = if (count != null && count > 0) (done.toFloat() / count).coerceIn(0f, 1f) else null,
        )
    }
    // 页头抽成一份：解锁时作书架网格 header，未解锁时单独成列
    // （书架不渲染，刷题入口只剩锁卡），两处不复制今日教学/时政等入口。
    val headerContent: @Composable () -> Unit = {
            Column {
                KgHumanHeader(
                    title = "学习",
                    humanLine = if (practiceOk) {
                        "不用想先学哪、先刷哪。点下面大按钮接着上次走；想换一块，就点书架上的卡。"
                    } else {
                        "先过关 1 节必修课，刷题和书架自动开。先点下面今日教学，老师带你做一课。"
                    },
                    example = if (practiceOk) {
                        "例：上次做到言语理解第 5 题，点「继续学习」就回到那一块，不用重新找。"
                    } else {
                        "例：先看老师做一题，再照着点、填空，过关这一课就能开始刷题。"
                    },
                )
                // 出口到期复测（旧 ExitReviewDueCard 原样嵌：无到期自隐藏，有到期
                // 1 道变式点选、答完按 1/3/7 天推进，与旧学习页同口径不重写）。
                if (legacyStore != null && exitReviewDueLessons(legacyStore).isNotEmpty()) {
                    Box(Modifier.padding(horizontal = 16.dp)) {
                        ExitReviewDueCard(legacyStore)
                    }
                    Spacer(Modifier.height(10.dp))
                }
                // 今日教学一条线（旧 Coach 带练：看老师做→照点→填空→拼装→独立短题）
                // 排在刷题续学之前：教学优先，不对空白写。回调为空（独立灰度）不显示。
                if (onOpenTodayTeaching != null) {
                    KgLegacyEntryCard(
                        title = "今日教学一条线",
                        sub = "老师带你做：先看老师做，再照着点、填空，最后自己做一题。点开就是今天这一课。",
                        onClick = onOpenTodayTeaching,
                        modifier = Modifier.padding(horizontal = 16.dp),
                    )
                    Spacer(Modifier.height(10.dp))
                }
                if (!practiceOk) {
                    // 书架直达/继续刷题的锁：只显锁卡+去学（今日教学卡
                    // 在上方、时政/工具在下方，均按旧口径不锁先带练）。
                    Box(Modifier.padding(horizontal = 16.dp)) {
                        KgPracticeLockedCard(onGoLearn = onGoLearn)
                    }
                } else Box(Modifier.padding(horizontal = 16.dp)) {
                    KgContinueLearningCard(
                        state = KgContinueState(
                            title = if (lastModule != null) "接着做：${lastModule.title}" else "从第一块开始",
                            humanLine = if (lastModule != null) {
                                "已做 $shownDoneTotal 题、对 $shownRightTotal 题。点按钮回到上次那一块，接着往下做。"
                            } else {
                                "还没开始过。点按钮先看行测有哪几块，挑一块顺眼的，点进去做第一题。"
                            },
                            progress01 = progress01,
                            primaryLabel = "继续学习",
                        ),
                        onContinue = onContinue,
                    )
                }
                Spacer(Modifier.height(12.dp))
                if (onOpenMock != null) {
                    KgLegacyEntryCard(
                        title = "模拟考试（整卷限时）",
                        sub = "120 题整卷，点开选一套，进考场自动计时；没解锁会告诉你还差几课。",
                        onClick = onOpenMock,
                        modifier = Modifier.padding(horizontal = 16.dp),
                    )
                    Spacer(Modifier.height(10.dp))
                }
                if (onOpenFanwen != null) {
                    KgLegacyEntryCard(
                        title = "每日范文（先带练再仿写）",
                        sub = "先看老师拆结构，再照点、填空、拼装，最后自己仿一段，不对空白写。",
                        onClick = onOpenFanwen,
                        modifier = Modifier.padding(horizontal = 16.dp),
                    )
                    Spacer(Modifier.height(10.dp))
                }
                if (onOpenWrong != null) {
                    KgLegacyEntryCard(
                        title = "错题本（按类重练）",
                        sub = "答错的自动收进来，点开看解析和系统猜测的错因（可能不准），再做同类题。",
                        onClick = onOpenWrong,
                        modifier = Modifier.padding(horizontal = 16.dp),
                    )
                    Spacer(Modifier.height(10.dp))
                }
                if (onOpenTools != null) {
                    KgLegacyEntryCard(
                        title = "全部工具",
                        sub = "每日范文、错题、弱项、背诵、申论教程都在这里，先带练再动手。",
                        onClick = onOpenTools,
                        modifier = Modifier.padding(horizontal = 16.dp),
                    )
                    Spacer(Modifier.height(10.dp))
                }
                // 时政答题链走旧页全套（带练→条目→刷题→错题重做→记账）；
                // 下方缓存列表只作离线看条目，不替代答题链（功能不等价，见 README）。
                if (onOpenShizhengLegacy != null) {
                    KgLegacyEntryCard(
                        title = "每月时政（带练 + 做题）",
                        sub = "先带练怎么记，再看条目做题，错题自动收好可重做，原文在 App 内看。",
                        onClick = onOpenShizhengLegacy,
                        modifier = Modifier.padding(horizontal = 16.dp),
                    )
                    Spacer(Modifier.height(10.dp))
                }
                OutlinedButton(
                    onClick = onOpenShizheng,
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp).height(48.dp),
                    shape = RoundedCornerShape(18.dp),
                ) {
                    Text("离线看时政条目（已缓存的，打开不用等）", fontSize = 15.sp)
                }
                Spacer(Modifier.height(4.dp))
            }
    }
    if (practiceOk) {
        KgBookshelfGrid(
            items = shelfItems,
            onOpen = onOpenModule,
            header = headerContent,
        )
    } else {
        // 未解锁不渲染书架网格（点一本直达刷题的入口整体收起），
        // 页头单列滚动，锁卡与教学/时政/工具入口照常可达。
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(16.dp),
        ) {
            item(key = "__kg_study_locked__") { headerContent() }
        }
    }
}

// ---------------------------------------------------------------------------
// 行测模块列表
// ---------------------------------------------------------------------------

@Composable
private fun KgModuleListScreen(
    counts: Map<String, Int>?,
    progress: KgXingceProgress,
    onOpenModule: (String) -> Unit,
    onContinue: () -> Unit,
    onOpenMock: (() -> Unit)? = null,
    legacyCounts: Map<String, Pair<Int, Int>> = emptyMap(),
    onOpenCats: (() -> Unit)? = null,
) {
    val lastModule = progress.module?.let { kgXingceModule(it) }
    Column(Modifier.fillMaxSize()) {
        KgHumanHeader(
            title = "行测",
            humanLine = "行测就这六块，所有题混在一起按块刷。点一块进去，一题一题做，点答案立刻知道对错。",
            example = "例：点「言语理解与表达」，先看一道题的题干，再从四个选项里选一个，不用计时、不用打卡。",
        )
        LazyColumn(
            modifier = Modifier.weight(1f),
            contentPadding = PaddingValues(horizontal = 16.dp, vertical = 4.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            // 整卷模考入口与旧行测页一致放在模块之前：计时只在模考内，进考场自动计。
            if (onOpenMock != null) {
                item(key = "__kg_mock__") {
                    KgLegacyEntryCard(
                        title = "模拟考试（整卷限时）",
                        sub = "120 题整卷，点开选一套，进考场自动计时；没解锁会告诉你还差几课。",
                        onClick = onOpenMock,
                    )
                }
            }
            // 分类练走旧 CategoryPageView 全套（大类→小类→入门5/标准10/强化20，
            // 含题量/已做/正确率与练法建议）；模块刷题不替代分类练法。
            if (onOpenCats != null) {
                item(key = "__kg_cats__") {
                    KgLegacyEntryCard(
                        title = "按大类小类练",
                        sub = "点开选大类、再选小类，按入门 5 题、标准 10 题、强化 20 题练，哪类弱补哪类。",
                        onClick = onOpenCats,
                    )
                }
            }
            items(KG_XINGCE_MODULES, key = { it.key }) { m ->
                val count = counts?.get(m.key)
                // 展示互读取大：旧账（含分类练/模考/带练）与切片计数谁大显示谁。
                val sliceDoneRight = progress.perModule[m.key]
                val legacyDoneRight = legacyCounts[m.key]
                val doneRight = when {
                    sliceDoneRight == null && legacyDoneRight == null -> null
                    else -> maxOf(sliceDoneRight?.first ?: 0, legacyDoneRight?.first ?: 0) to
                        maxOf(sliceDoneRight?.second ?: 0, legacyDoneRight?.second ?: 0)
                }
                Card(
                    modifier = Modifier.fillMaxWidth()
                        .clickable(role = Role.Button) { onOpenModule(m.key) },
                    shape = RoundedCornerShape(20.dp),
                    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
                    elevation = CardDefaults.cardElevation(defaultElevation = 1.dp),
                ) {
                    Row(Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                        Box(
                            Modifier.width(52.dp).height(52.dp)
                                .clip(RoundedCornerShape(18.dp))
                                .background(MaterialTheme.colorScheme.primaryContainer),
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(
                                m.coverLabel, fontSize = 20.sp, fontWeight = FontWeight.Bold,
                                color = MaterialTheme.colorScheme.onPrimaryContainer,
                            )
                        }
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f)) {
                            Text(m.title, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
                            Spacer(Modifier.height(2.dp))
                            Text(
                                m.humanLine, fontSize = 13.sp, lineHeight = 18.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                            Spacer(Modifier.height(4.dp))
                            Text(
                                when {
                                    count == null -> "正在数题…"
                                    count == 0 -> "这一块题还没灌进来，灌好后这里显示题数"
                                    doneRight != null -> "计分池 $count 题 · 已做 ${doneRight.first} · 对 ${doneRight.second}"
                                    else -> "计分池 $count 题 · 还没做过"
                                },
                                fontSize = 12.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                        Text("›", fontSize = 20.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }
        }
        KgPrimaryButton(
            label = if (lastModule != null) "继续上次：${lastModule.title}" else "先去学习页看顺序",
            onClick = onContinue,
        )
    }
}

// ---------------------------------------------------------------------------
// 题目分页列表（计分池，LIMIT/OFFSET 手写分页，不引 Paging）
// ---------------------------------------------------------------------------

private const val KG_PAGE_SIZE: Int = 20

@Composable
private fun KgQuestionListScreen(
    store: KgNativeStore,
    moduleKey: String,
    resumeOffset: Int,
    onBack: () -> Unit,
    onOpenQuiz: (questions: List<KgQuestionEntity>, startIndex: Int, baseOffset: Int) -> Unit,
) {
    val module = kgXingceModule(moduleKey)
    var questions by remember(moduleKey) { mutableStateOf<List<KgQuestionEntity>>(emptyList()) }
    var total by remember(moduleKey) { mutableIntStateOf(-1) }
    var loading by remember(moduleKey) { mutableStateOf(true) }
    var loadFailed by remember(moduleKey) { mutableStateOf(false) }
    var pageTrigger by remember(moduleKey) { mutableIntStateOf(0) }

    LaunchedEffect(store, moduleKey, pageTrigger) {
        loading = true
        try {
            val (page, count) = withContext(Dispatchers.IO) {
                val offset = if (pageTrigger == 0) resumeOffset else resumeOffset + questions.size
                val p = store.questionsPage(
                    module = moduleKey, sub = null, scoredOnly = true,
                    limit = KG_PAGE_SIZE, offset = offset,
                )
                val c = if (total < 0) {
                    store.questionsCount(moduleKey, sub = null, scoredOnly = true)
                } else {
                    total
                }
                p to c
            }
            total = count
            questions = if (pageTrigger == 0) page else questions + page
            loadFailed = false
        } catch (_: Exception) {
            loadFailed = true
        }
        loading = false
    }

    Column(Modifier.fillMaxSize()) {
        KgTopBar(title = module?.title ?: "行测", onBack = onBack)
        KgHumanHeader(
            title = "选一题开始",
            humanLine = module?.humanLine ?: "点任意一题进去做，做完一题点「下一题」，不用一次做完。",
            example = module?.example ?: "例：先读题干最后一句问什么，再看选项。",
        )
        when {
            loading && questions.isEmpty() -> KgLoadingLine("正在把题目拿出来…")
            loadFailed && questions.isEmpty() -> Column(Modifier.padding(horizontal = 16.dp)) {
                Text(
                    "题目没拿出来，可能是题库还没灌进新库。先回上一页，灌库完成后这里会自动有题。",
                    fontSize = 14.sp, lineHeight = 20.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }

            questions.isEmpty() -> Column(Modifier.padding(horizontal = 16.dp)) {
                Text(
                    "这一块暂时没有能计分的题。不是你操作错了，是题还没灌进来、或还没过筛查门禁。",
                    fontSize = 14.sp, lineHeight = 20.sp,
                )
                Spacer(Modifier.height(10.dp))
                Surface(
                    shape = RoundedCornerShape(18.dp),
                    color = MaterialTheme.colorScheme.surfaceVariant,
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Text(
                        "先看长什么样（示例，不计分）：\n题干：他坚持晨跑十年，身体明显变好。这段话主要想说？\nA. 晨跑要早起　B. 坚持运动有益健康　C. 十年很长　D. 身体重要\n答案 B：整段都在讲坚持带来的好处。",
                        fontSize = 13.sp, lineHeight = 20.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(12.dp),
                    )
                }
            }

            else -> LazyColumn(
                modifier = Modifier.weight(1f),
                contentPadding = PaddingValues(horizontal = 16.dp, vertical = 4.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                itemsIndexed(questions, key = { _, q -> q.id }) { index, q ->
                    Card(
                        modifier = Modifier.fillMaxWidth()
                            .clickable(role = Role.Button) {
                                onOpenQuiz(questions, index, resumeOffset)
                            },
                        shape = RoundedCornerShape(18.dp),
                        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
                        elevation = CardDefaults.cardElevation(defaultElevation = 1.dp),
                    ) {
                        Column(Modifier.padding(12.dp)) {
                            Text(
                                "第 ${resumeOffset + index + 1} 题" +
                                    (q.sub?.takeIf { it.isNotBlank() }?.let { " · $it" } ?: ""),
                                fontSize = 12.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                            Spacer(Modifier.height(4.dp))
                            Text(
                                cleanHtml(q.stem.substringAfter("\n【材料结束】\n", q.stem)), fontSize = 15.sp, lineHeight = 21.sp,
                                maxLines = 3, overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                }
            }
        }
        val hasMore = total > resumeOffset + questions.size
        KgPrimaryButton(
            label = when {
                loading -> "正在拿题…"
                questions.isEmpty() -> "回上一页"
                hasMore -> "再拿 ${KG_PAGE_SIZE} 题（共 $total 题）"
                else -> "这一块的题都在上面了，回上一页"
            },
            enabled = !loading,
            onClick = {
                if (questions.isNotEmpty() && hasMore) pageTrigger += 1 else onBack()
            },
        )
    }
}

// ---------------------------------------------------------------------------
// 做题页：题干 + 选项（洗牌）+ 即时反馈 + 解析 + 进度写 Room
// ---------------------------------------------------------------------------

@Composable
private fun KgQuizScreen(
    moduleKey: String,
    questions: List<KgQuestionEntity>,
    startIndex: Int,
    baseOffset: Int,
    onBack: () -> Unit,
    onAnswered: (
        question: KgQuestionEntity, offset: Int, index: Int, correct: Boolean,
        pickedOriginal: Int, correctOriginal: Int,
    ) -> Unit,
    onFinished: () -> Unit,
) {
    val module = kgXingceModule(moduleKey)
    var index by remember(questions, startIndex) {
        mutableIntStateOf(startIndex.coerceIn(0, maxOf(0, questions.size - 1)))
    }
    var selectedDisplay by remember(questions) { mutableStateOf<Int?>(null) }
    var sessionRight by remember(questions) { mutableIntStateOf(0) }
    var sessionDone by remember(questions) { mutableIntStateOf(0) }

    if (questions.isEmpty()) {
        Column(Modifier.fillMaxSize()) {
            KgTopBar(title = module?.title ?: "做题", onBack = onBack)
            KgHumanHeader(
                title = "这页没有题",
                humanLine = "回列表重新选一题就行，不用在这里等。",
                example = "例：列表里点任意一题，就能开始做。",
            )
            Spacer(Modifier.weight(1f))
            KgPrimaryButton(label = "回题目列表", onClick = onFinished)
        }
        return
    }

    val question = questions[index]
    val options = remember(question.id) { kgParseOptions(question.optionsJson) }
    val correctOriginal = remember(question.id, options.size) {
        kgParseAnswerIndex(question.answer, options.size)
    }
    // 选项洗牌：正解不老在同一位置；用题 id 做种子，同一题每次进来顺序一致、不乱跳。
    val displayOrder = remember(question.id, options.size) {
        options.indices.shuffled(Random(question.id.hashCode()))
    }
    val correctDisplay = displayOrder.indexOf(correctOriginal)
    val answered = selectedDisplay != null
    val answerBroken = correctOriginal < 0 || options.size < 2
    val isCorrect = answered && !answerBroken && selectedDisplay == correctDisplay

    Column(Modifier.fillMaxSize()) {
        KgTopBar(
            title = "${module?.title ?: "行测"} · 第 ${baseOffset + index + 1} 题",
            onBack = onBack,
        )
        LazyColumn(
            modifier = Modifier.weight(1f),
            contentPadding = PaddingValues(horizontal = 16.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            item(key = "__kg_quiz_human__") {
                Text(
                    "先读题干最后一句问什么，再点一个选项。点完立刻知道对错，并看解析为什么。",
                    fontSize = 13.sp, lineHeight = 19.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Spacer(Modifier.height(6.dp))
                Text(
                    "本页第 ${index + 1}/${questions.size} 题 · 这轮已做 $sessionDone · 对 $sessionRight",
                    fontSize = 12.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            item(key = "__kg_quiz_stem_${question.id}__") {
                Surface(
                    shape = RoundedCornerShape(20.dp),
                    color = MaterialTheme.colorScheme.surface,
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Column(Modifier.padding(14.dp)) {
                        val parts = question.stem.split("\n【材料结束】\n", limit = 2)
                        if (parts.size == 2) {
                            Text("材料", fontSize = 12.sp, fontWeight = FontWeight.Bold,
                                color = MaterialTheme.colorScheme.onSurfaceVariant)
                            Spacer(Modifier.height(6.dp))
                            RichText(parts[0], fontSize = 15, imgMaxHeightDp = 300)
                            Spacer(Modifier.height(10.dp))
                        }
                        RichText(parts.last(), fontSize = 16, imgMaxHeightDp = 300)
                    }
                }
            }
            itemsIndexed(displayOrder, key = { _, original -> "${question.id}_$original" }) { displayIdx, originalIdx ->
                val letter = ('A' + displayIdx).toString()
                val isSelected = selectedDisplay == displayIdx
                val isCorrectOption = displayIdx == correctDisplay
                val container = when {
                    answered && !answerBroken && isCorrectOption -> MaterialTheme.colorScheme.primaryContainer
                    answered && isSelected && !isCorrectOption -> MaterialTheme.colorScheme.errorContainer
                    isSelected -> MaterialTheme.colorScheme.secondaryContainer
                    else -> MaterialTheme.colorScheme.surface
                }
                Card(
                    modifier = Modifier.fillMaxWidth()
                        .clickable(role = Role.Button, enabled = !answered) {
                            selectedDisplay = displayIdx
                            if (!answerBroken) {
                                val correct = displayIdx == correctDisplay
                                sessionDone += 1
                                if (correct) sessionRight += 1
                                onAnswered(
                                    question, baseOffset, index, correct,
                                    originalIdx, correctOriginal,
                                )
                            }
                        },
                    shape = RoundedCornerShape(18.dp),
                    colors = CardDefaults.cardColors(containerColor = container),
                    elevation = CardDefaults.cardElevation(defaultElevation = 1.dp),
                ) {
                    Row(Modifier.padding(14.dp), verticalAlignment = Alignment.Top) {
                        Text(
                            letter, fontSize = 16.sp, fontWeight = FontWeight.Bold,
                            modifier = Modifier.width(28.dp),
                        )
                        Box(Modifier.weight(1f)) { RichText(options[originalIdx], fontSize = 15, imgMaxHeightDp = 120) }
                        if (answered && !answerBroken && isCorrectOption) {
                            Text("✓ 正解", fontSize = 13.sp, fontWeight = FontWeight.Bold)
                        } else if (answered && isSelected && !isCorrectOption) {
                            Text("✗ 你选的", fontSize = 13.sp, fontWeight = FontWeight.Bold)
                        }
                    }
                }
            }
            if (answered) {
                item(key = "__kg_quiz_feedback_${question.id}__") {
                    Surface(
                        shape = RoundedCornerShape(20.dp),
                        color = MaterialTheme.colorScheme.surfaceVariant,
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Column(Modifier.padding(14.dp)) {
                            Text(
                                when {
                                    answerBroken -> "这题的答案数据对不上，先不判对错、也不记进度。看下面解析，或点下一题。"
                                    isCorrect -> "对了。就按这个思路：先抓题干问什么，再排除不对的。"
                                    else -> "不对，正解是 ${('A' + correctDisplay)}。别急，看解析里错在哪一步，下题同类就稳了。"
                                },
                                fontSize = 15.sp, lineHeight = 22.sp, fontWeight = FontWeight.SemiBold,
                            )
                            Spacer(Modifier.height(8.dp))
                            if (question.analysis.isNullOrBlank()) {
                                Text("这题暂时没有解析。先记住正解，解析补全后这里会逐项讲每个选项为什么对、为什么错。",
                                    fontSize = 14.sp, lineHeight = 21.sp,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant)
                            } else {
                                RichText(question.analysis!!, fontSize = 14, imgMaxHeightDp = 240)
                            }
                            val src = listOfNotNull(
                                question.source?.takeIf { it.isNotBlank() }?.let { "来源：$it" },
                                question.license?.takeIf { it.isNotBlank() }?.let { "许可：$it" },
                            ).joinToString(" · ")
                            if (src.isNotEmpty()) {
                                Spacer(Modifier.height(8.dp))
                                Text(src, fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                        }
                    }
                }
            }
        }
        KgPrimaryButton(
            label = when {
                !answered -> "先选一个答案"
                index < questions.size - 1 -> "下一题"
                else -> "做完这一页，回列表"
            },
            enabled = answered,
            onClick = {
                if (index < questions.size - 1) {
                    index += 1
                    selectedDisplay = null
                } else {
                    onFinished()
                }
            },
        )
    }
}

// ---------------------------------------------------------------------------
// 时政列表（读 Room 缓存，在线拉取/etag 由接入层负责，本页只读缓存秒开）
// ---------------------------------------------------------------------------

@Composable
private fun KgShizhengListScreen(
    store: KgNativeStore,
    onBack: () -> Unit,
    onOpen: (KgContentItemEntity) -> Unit,
) {
    var items by remember { mutableStateOf<List<KgContentItemEntity>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var loadFailed by remember { mutableStateOf(false) }
    var fetchedAt by remember { mutableStateOf<Long?>(null) }
    var pageTrigger by remember { mutableIntStateOf(0) }
    var exhausted by remember { mutableStateOf(false) }

    LaunchedEffect(store, pageTrigger) {
        loading = true
        try {
            val (page, fetched) = withContext(Dispatchers.IO) {
                val p = store.contentPage(
                    kind = KgNativeStore.KIND_SHIZHENG, month = null,
                    limit = 50, offset = items.size,
                )
                p to store.shizhengFetchedAt()
            }
            fetchedAt = fetched
            if (page.isEmpty()) exhausted = true
            items = items + page
            loadFailed = false
        } catch (_: Exception) {
            loadFailed = true
        }
        loading = false
    }

    Column(Modifier.fillMaxSize()) {
        KgTopBar(title = "每月时政", onBack = onBack)
        KgHumanHeader(
            title = "时政先看标题",
            humanLine = "不用背全文。先扫标题，记住时间、谁、做了什么；点一条进去看正文，都在 App 里看，不跳浏览器。",
            example = "例：标题里有会议名和日期，先记「几月开了什么会、定了什么事」，这就是考点。",
        )
        when {
            loading && items.isEmpty() -> KgLoadingLine("正在打开已缓存的时政…")
            items.isEmpty() -> Column(Modifier.padding(horizontal = 16.dp)) {
                Text(
                    if (loadFailed) {
                        "缓存没读出来。先回上一页，在线更新接入后这里会自动有内容。"
                    } else {
                        "还没缓存到时政。联网更新一次后，这里按月列好，打开不用等。"
                    },
                    fontSize = 14.sp, lineHeight = 20.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }

            else -> LazyColumn(
                modifier = Modifier.weight(1f),
                contentPadding = PaddingValues(horizontal = 16.dp, vertical = 4.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                if (fetchedAt != null) {
                    item(key = "__kg_sz_fetched__") {
                        Text(
                            "已缓存 ${items.size} 条 · 上次更新时间戳 ${fetchedAt}（秒）",
                            fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
                items(items, key = { it.id }) { item ->
                    Card(
                        modifier = Modifier.fillMaxWidth()
                            .clickable(role = Role.Button) { onOpen(item) },
                        shape = RoundedCornerShape(18.dp),
                        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
                        elevation = CardDefaults.cardElevation(defaultElevation = 1.dp),
                    ) {
                        Column(Modifier.padding(12.dp)) {
                            Text(
                                listOfNotNull(
                                    item.month,
                                    item.date?.takeIf { it.isNotBlank() },
                                ).joinToString(" · "),
                                fontSize = 12.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                            Spacer(Modifier.height(4.dp))
                            Text(item.title, fontSize = 15.sp, lineHeight = 21.sp, fontWeight = FontWeight.Medium)
                            val body = item.body?.takeIf { it.isNotBlank() }
                            if (body != null) {
                                Spacer(Modifier.height(4.dp))
                                Text(
                                    body, fontSize = 13.sp, lineHeight = 19.sp,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    maxLines = 2, overflow = TextOverflow.Ellipsis,
                                )
                            }
                        }
                    }
                }
            }
        }
        KgPrimaryButton(
            label = when {
                loading -> "正在打开…"
                items.isEmpty() -> "回上一页"
                exhausted -> "都看完了，回上一页"
                else -> "再看 50 条"
            },
            enabled = !loading,
            onClick = {
                if (items.isNotEmpty() && !exhausted) pageTrigger += 1 else onBack()
            },
        )
    }
}

// ---------------------------------------------------------------------------
// 课程（书架）/ 申论占位 / 我的
// ---------------------------------------------------------------------------

@Composable
private fun KgCoursesScreen(
    store: KgNativeStore,
    onOpenLesson: (KgLessonEntity) -> Unit,
    onGoStudy: () -> Unit,
) {
    var lessons by remember { mutableStateOf<List<KgLessonEntity>?>(null) }
    var loadFailed by remember { mutableStateOf(false) }

    LaunchedEffect(store) {
        try {
            lessons = withContext(Dispatchers.IO) {
                store.lessonsPage(module = null, limit = 100, offset = 0)
            }
        } catch (_: Exception) {
            loadFailed = true
            lessons = emptyList()
        }
    }

    val loaded = lessons
    when {
        loaded == null -> Column(Modifier.fillMaxSize()) {
            KgHumanHeader(
                title = "课程",
                humanLine = "课程按顺序排好，一节一节来：先看老师做，再照着点，过关才刷题。",
                example = "例：第一节先学会看题干问什么，再进下一节，不跳步。",
            )
            KgLoadingLine("正在把课程摆上书架…")
        }

        loaded.isEmpty() -> Column(Modifier.fillMaxSize()) {
            KgHumanHeader(
                title = "课程",
                humanLine = if (loadFailed) {
                    "课程没读出来，先回学习页做行测，课程灌库后这里自动摆好。"
                } else {
                    "课程还没灌进新库。灌好后这里像书架一样一节一格，按顺序点就行。"
                },
                example = "例：言语第一节「先看问什么」，看老师拆一道题，你照着点一遍，再自己做短题。",
            )
            Spacer(Modifier.weight(1f))
            KgPrimaryButton(label = "回学习页继续", onClick = onGoStudy)
        }

        else -> KgBookshelfGrid(
            items = loaded.map { lesson ->
                KgShelfItem(
                    id = lesson.id,
                    title = lesson.title,
                    coverLabel = lesson.module?.let { kgXingceModule(it)?.coverLabel } ?: "课",
                    subtitle = "第 ${lesson.seq} 节" + if (lesson.required) " · 必修" else " · 选修",
                    humanLine = lesson.humanLine ?: "",
                )
            },
            onOpen = { id -> loaded.firstOrNull { it.id == id }?.let(onOpenLesson) },
            header = {
                KgHumanHeader(
                    title = "课程",
                    humanLine = "按顺序点：一节里先看老师做，再照着点、填空、拼装，最后自己做短题。过关才刷题。",
                    example = "例：点第一节，先看老师把题拆成三步，你照着点一遍，不用对着空白想。",
                )
            },
        )
    }
}

@Composable
private fun KgShenlunPlaceholderScreen(onGoStudy: () -> Unit) {
    Column(Modifier.fillMaxSize()) {
        KgHumanHeader(
            title = "申论",
            humanLine = "申论答案就在材料里：先把能得分的句子划出来，抄出来删一删，就是答案。不对着空白框硬想。",
            example = "例：材料说「村里修了路，农产品运得出去」，划出这句，删成「修路助农产品外运」，就是一个得分点。",
        )
        Column(Modifier.padding(horizontal = 16.dp)) {
            Text(
                "申论旧页还没接进来（集成层未传 legacyEssay 槽位）。正式翻入口的包里这里是申论全套：真题、范文、批改、教程。先回学习页，看到这页说明接线没接满，不要当成申论没了。",
                fontSize = 14.sp, lineHeight = 21.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        Spacer(Modifier.weight(1f))
        KgPrimaryButton(label = "回学习页继续", onClick = onGoStudy)
    }
}

@Composable
private fun KgMineScreen(
    progress: KgXingceProgress,
    onContinue: () -> Unit,
    onExitToLegacy: (() -> Unit)?,
) {
    val accuracy = if (progress.done > 0) {
        "%.0f%%".format(progress.right * 100.0 / progress.done)
    } else {
        "还没做题"
    }
    Column(Modifier.fillMaxSize()) {
        KgHumanHeader(
            title = "我的",
            humanLine = "这里只看你做过多少、对了多少。把握度系统自己判断，不用你打卡、不用你点。",
            example = "例：做 10 题对 7 题，这里显示正确率 70%，哪块弱就回哪块多练。",
        )
        LazyColumn(
            modifier = Modifier.weight(1f),
            contentPadding = PaddingValues(horizontal = 16.dp, vertical = 4.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            item(key = "__kg_mine_total__") {
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(20.dp),
                    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.primaryContainer),
                    elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),
                ) {
                    Column(Modifier.padding(16.dp)) {
                        Text(
                            "已做 ${progress.done} 题 · 对 ${progress.right} 题 · 正确率 $accuracy",
                            fontSize = 16.sp, fontWeight = FontWeight.Bold,
                            color = MaterialTheme.colorScheme.onPrimaryContainer,
                        )
                        Spacer(Modifier.height(4.dp))
                        Text(
                            "进度存在本机新库里，退出重进接着做。版本号在设置里看。",
                            fontSize = 13.sp, lineHeight = 19.sp,
                            color = MaterialTheme.colorScheme.onPrimaryContainer,
                        )
                    }
                }
            }
            items(KG_XINGCE_MODULES, key = { it.key }) { m ->
                val doneRight = progress.perModule[m.key]
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(18.dp),
                    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
                    elevation = CardDefaults.cardElevation(defaultElevation = 1.dp),
                ) {
                    Row(Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(m.title, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                        Text(
                            if (doneRight == null) "还没做过" else "做 ${doneRight.first} · 对 ${doneRight.second}",
                            fontSize = 13.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
            }
            if (onExitToLegacy != null) {
                item(key = "__kg_mine_legacy__") {
                    OutlinedButton(
                        onClick = onExitToLegacy,
                        modifier = Modifier.fillMaxWidth().height(48.dp),
                        shape = RoundedCornerShape(18.dp),
                    ) {
                        Text("回旧版界面（灰度回滚）", fontSize = 15.sp)
                    }
                }
            }
        }
        KgPrimaryButton(label = "继续学习", onClick = onContinue)
    }
}
