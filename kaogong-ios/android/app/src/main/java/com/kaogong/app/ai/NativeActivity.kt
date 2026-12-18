package com.kaogong.app.ai

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Bundle
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.rememberTransformableState
import androidx.compose.foundation.gestures.transformable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items as gridItems
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

// 考公100 安卓原生版（对齐 iOS 原生）：首页/计划/22课讲解+随堂测/6模块刷题/收藏笔记/
// 时政/模考/申论全文+写作+DeepSeek批改/错题本/Supabase同步（兼容网页版 kaogong_progress）。
// 数据：题库分片从用户自己的 GitHub Pages 按需下载，缓存本地，之后离线可用。
// 进度：本地存储 + Supabase 同步（state 结构与网页版 snapshotState/applyState 一致，
// 未知字段原样保留不丢弃）；DeepSeek/Supabase key 只存本机，不进同步。

// 三版界面（我的→目标分与数据切换）：A 清爽青（默认） B 粉笔蓝 C 专注墨；与 iOS 同步（安卓无输入法外一致）
var Teal by mutableStateOf(Color(0xFF0D9488))
fun applyUiVersion(v: Int) {
    Teal = when (v) { 1 -> Color(0xFF2563EB); 2 -> Color(0xFFB45309); else -> Color(0xFF0D9488) }
}
const val DATA_BASE = "https://theking-quiet.github.io/kaogong-100/data/"
const val SUPABASE_URL = "https://gnvvqutyssoornkscpiu.supabase.co"
// anon/publishable key 由 CI 构建时从 GitHub 机密 SUPABASE_ANON_KEY 注入替换占位（与网页版/iOS 同款）；
// 本地未注入时视为未配置。绝不放 service/secret key。
const val SUPABASE_ANON_KEY_INJECTED = "__SUPABASE_ANON_KEY__"

data class Question(val id: Int, val s: String, val o: List<String>, val a: Int, val w: String, val d: String, val mod: String = "")
data class ModuleInfo(val id: String, val name: String, val count: Int, val chunks: List<String>, val icon: String)
data class WrongItem(val qid: Int, val module: String, val stem: String, val options: List<String>,
                     val answer: Int, val explain: String, val material: String, var wrongCount: Int,
                     val key: String = "", val src: String = "", val lastPicked: Int = -1)
data class FavItem(val key: String, val qid: Int, val module: String, val stem: String,
                   val options: List<String>, val answer: Int, val explain: String,
                   val material: String, val src: String, val note: String, val day: String, val updatedAt: Long = 0)
data class Lesson(val id: String, val mod: String, val title: String, val mins: Int,
                  val intro: List<String>, val method: List<String>, val ex: Question?,
                  val ex2: Question?, val traps: List<String>, val sum: String,
                  val quiz: List<Question>, val data: String)
data class MockHist(val day: String, val id: String, val title: String, val score: Int,
                    val total: Int, val perMod: Map<String, Pair<Int, Int>>)

// 与网页版 qKey 一致：题干+选项+答案的 djb2 指纹（base36），跨端同一道题同一 key
fun qKeyOf(s: String, o: List<String>, a: Int): String {
    val str = s + "\u0001" + o.joinToString("\u0001") + "\u0001" + a
    var h = 5381
    for (c in str) h = ((h shl 5) + h + c.code)
    return "q" + (h.toLong() and 0xFFFFFFFFL).toString(36)
}
fun qKeyOf(q: Question): String = qKeyOf(q.s, q.o, q.a)
// 网页版 todayKey 格式：2026-12-4（月日不补零），同步字段 day/checkins 用它
fun webDay(d: Date = Date()): String {
    val c = Calendar.getInstance().apply { time = d }
    return "${c.get(Calendar.YEAR)}-${c.get(Calendar.MONTH) + 1}-${c.get(Calendar.DAY_OF_MONTH)}"
}
data class EssayEntry(val id: String, val title: String, val type: String, val cat: String, val mins: Int, val max: Int)

val MODULES = listOf(
    ModuleInfo("verbal", "言语理解", 11466, listOf("verbal-01.json","verbal-02.json","verbal-03.json","verbal-04.json","verbal-05.json"), "言"),
    ModuleInfo("logic", "判断推理", 14895, listOf("logic-01.json","logic-02.json","logic-03.json","logic-04.json","logic-05.json","logic-06.json"), "判"),
    ModuleInfo("math", "数量关系", 4041, listOf("math-01.json","math-02.json"), "数"),
    ModuleInfo("data", "资料分析", 3673, listOf("data-01.json","data-02.json","data-03.json"), "资"),
    ModuleInfo("common", "常识判断", 3322, listOf("common-01.json","common-02.json"), "常"),
    ModuleInfo("graphic", "图形推理", 1879, listOf("graphic-01.json"), "图")
)

// 粉笔式行测分类：大类下小类（题数与 data/fenbi-categories.json 一致，索引按需下载）
data class FenbiSub(val name: String, val count: Int)
data class FenbiCat(val id: String, val name: String, val icon: String, val count: Int, val subs: List<FenbiSub>)
val FENBI_CATS = listOf(
    FenbiCat("politics", "政治理论", "政", 852, listOf(FenbiSub("马克思主义", 102), FenbiSub("新思想", 365), FenbiSub("时事政治", 169), FenbiSub("毛中特", 47), FenbiSub("其他政治", 169))),
    FenbiCat("common", "常识判断", "常", 2470, listOf(FenbiSub("法律常识", 750), FenbiSub("科技常识", 360), FenbiSub("人文常识", 582), FenbiSub("地理国情", 114), FenbiSub("经济常识", 150), FenbiSub("河南", 40), FenbiSub("其他", 474))),
    FenbiCat("verbal", "言语理解与表达", "言", 11466, listOf(FenbiSub("逻辑填空", 4325), FenbiSub("片段阅读", 4976), FenbiSub("语句表达", 1462), FenbiSub("细节判断", 343), FenbiSub("其他", 360))),
    FenbiCat("math", "数量关系", "数", 4041, listOf(FenbiSub("方程与经济利润", 632), FenbiSub("行程与工程", 301), FenbiSub("排列组合与概率", 226), FenbiSub("几何", 481), FenbiSub("数列", 354), FenbiSub("浓度与年龄", 201), FenbiSub("最值与统筹", 50), FenbiSub("其他", 1796))),
    FenbiCat("logic", "判断推理", "判", 16774, listOf(FenbiSub("图形推理", 1893), FenbiSub("定义判断", 3978), FenbiSub("类比推理", 1519), FenbiSub("逻辑判断", 2251), FenbiSub("分析推理", 813), FenbiSub("真假推理", 79), FenbiSub("其他", 6241))),
    FenbiCat("data", "资料分析", "资", 3673, listOf(FenbiSub("增长", 1267), FenbiSub("比重与平均数", 1820), FenbiSub("倍数", 135), FenbiSub("综合分析", 451))),
)

val PLAN: List<Pair<Int, String>> = listOf(
    1 to "言语开篇：逻辑填空 · 实词与成语",
    2 to "片段阅读：主旨与意图",
    3 to "语句排序与衔接",
    4 to "图形推理开篇：构成、数量、位置与样式（弱项，重点）",
    5 to "定义判断与类比推理",
    6 to "逻辑判断：加强削弱与翻译推理",
    7 to "方程、比例与经济利润＋图形错题延迟重测",
    8 to "行程、工程与排列组合（数量高频）",
    9 to "资料分析开篇：增长率与增长量",
    10 to "机动日：补漏与休息",
    11 to "比重、平均数与倍数＋数量错题延迟重测",
    12 to "法律常识：宪法与民法＋数量错题延迟重测",
    13 to "科技人文与河南",
    14 to "申论：归纳概括",
    15 to "申论：对策与公文",
    16 to "细节判断与标题选择",
    17 to "阶段复习：错题本与前两周薄弱点",
    18 to "真假推理与朴素逻辑",
    19 to "几何与概率（数量高频，只抓常考题型）",
    20 to "浓度、年龄与周期问题",
    21 to "综合分析与速算技巧",
    22 to "政治理论、经济与地理＋数量错题延迟重测",
    23 to "申论：综合分析＋数量错题延迟重测",
    24 to "机动日：补漏与休息",
    25 to "申论：文章写作（22 课收官）",
    26 to "阶段复习：全模块错题本",
    27 to "强化：资料分析专项（D4）",
    28 to "P1 收官：错题复盘与阶段小结",
    29 to "P2 开篇：资料分析打底＋P1 错题复盘",
    30 to "资料分析强化（D4）",
    31 to "周复习：错题本＋本周薄弱点",
    32 to "图形推理专项（1）：构成与数量",
    33 to "图形推理专项（2）：位置与样式",
    34 to "图形推理专项（3）：数量规律",
    35 to "图形推理专项（4）：综合图形",
    36 to "图形推理专项（5）：图形错题总复盘",
    37 to "申论写作第 1 篇：归纳概括＋图形专项收尾",
    38 to "周复习：错题本＋图形薄弱点",
    39 to "数量高频专项（1）：工程问题",
    40 to "数量高频专项（2）：行程问题",
    41 to "数量高频专项（3）：排列组合",
    42 to "数量高频专项（4）：概率",
    43 to "数量高频专项（5）：四类考点轮换综合",
    44 to "申论写作第 2 篇：贯彻执行（倡议书）",
    45 to "周复习：错题本＋数量薄弱点",
    46 to "言语＋判断综合（1）：逻辑填空强化",
    47 to "言语＋判断综合（2）：片段阅读",
    48 to "言语＋判断综合（3）：判断推理强化",
    49 to "言语＋判断综合（4）：图形推理再测",
    50 to "言语＋判断综合（5）：言语判断轮换",
    51 to "申论写作第 3 篇：综合分析",
    52 to "周复习：错题本＋言语判断薄弱点",
    53 to "常识＋时政（1）：法律常识",
    54 to "常识＋时政（2）：科技人文",
    55 to "常识＋时政（3）：常识强化（D5）",
    56 to "常识＋时政（4）：政治理论与河南",
    57 to "常识＋时政（5）：常识强化（二）",
    58 to "申论写作第 4 篇：大作文",
    59 to "机动日：P2 阶段末尾补漏与休息",
    60 to "P3 开篇：资料分析＋言语轮换",
    61 to "判断轮换：图形推理换新题重测",
    62 to "申论写作第 5 篇：归纳概括",
    63 to "数量轮换：高频考点",
    64 to "模考前夜：常识＋时政＋错题",
    65 to "第 1 套行测限时模考（120 题 120 分钟）",
    66 to "复盘模考 1：错题逐题过",
    67 to "判断轮换：定义判断与类比",
    68 to "言语轮换：逻辑填空",
    69 to "申论写作第 6 篇：贯彻执行（倡议书）",
    70 to "数量轮换：错题换新题重测",
    71 to "模考前夜：常识＋时政＋错题",
    72 to "第 2 套行测限时模考（120 题 120 分钟）",
    73 to "复盘模考 2：错题逐题过",
    74 to "言语轮换：片段阅读",
    75 to "判断轮换：图形推理换新题重测",
    76 to "申论写作第 7 篇：综合分析",
    77 to "数量轮换：工程行程综合",
    78 to "模考前夜：常识＋时政＋错题",
    79 to "第 3 套行测限时模考（120 题 120 分钟）",
    80 to "复盘模考 3：错题逐题过",
    81 to "判断轮换：逻辑判断",
    82 to "言语轮换：语句排序与细节判断",
    83 to "申论写作第 8 篇：大作文",
    84 to "数量轮换：错题换新题重测",
    85 to "模考前夜：资料＋常识＋时政＋错题",
    86 to "第 4 套行测限时模考（120 题 120 分钟）",
    87 to "复盘模考 4：错题逐题过＋P3 小结",
    88 to "考前冲刺：错题本＋言语",
    89 to "考前冲刺：错题本＋判断",
    90 to "考前冲刺：错题本＋资料分析",
    91 to "考前冲刺：错题本＋数量高频公式",
    92 to "模考前夜：错题本＋常识时政",
    93 to "第 5 套行测限时模考（120 题 120 分钟）",
    94 to "机动日：考前补漏与休息",
    95 to "复盘模考 5：错题逐题过",
    96 to "考前冲刺：错题本＋判断",
    97 to "第 6 套行测限时模考（最后一套，120 题 120 分钟）",
    98 to "复盘模考 6：最后一套错题逐题过",
    99 to "考前一天：轻量复习，早睡",
    100 to "考试日（预估，以官方公告为准）"
)

fun todayStr(): String {
    val c = Calendar.getInstance()
    return "%04d-%02d-%02d".format(c.get(Calendar.YEAR), c.get(Calendar.MONTH) + 1, c.get(Calendar.DAY_OF_MONTH))
}
fun dayNumber(): Int {
    val start = Calendar.getInstance().apply { set(2026, 11, 4, 0, 0, 0); set(Calendar.MILLISECOND, 0) }
    val today = Calendar.getInstance().apply {
        set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
    }
    val diff = ((today.timeInMillis - start.timeInMillis) / 86400000L).toInt()
    return (diff + 1).coerceIn(1, 100)
}

fun daysToExam(): Int {
    val exam = Calendar.getInstance().apply { set(2027, 2, 13, 0, 0, 0); set(Calendar.MILLISECOND, 0) }
    val today = Calendar.getInstance().apply {
        set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
    }
    return ((exam.timeInMillis - today.timeInMillis) / 86400000L).toInt().coerceAtLeast(0)
}

class Store(ctx: Context) {
    private val prefs = ctx.getSharedPreferences("kaogong-native", Context.MODE_PRIVATE)
    private val dir = File(ctx.filesDir, "kaogong-native").apply { mkdirs() }
    val cacheDir = File(dir, "cache").apply { mkdirs() }
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    // 性能：小索引内存缓存 + 分类索引只解析一次 + 题库分片 LRU（最多3个分片）
    private val memCache = java.util.concurrent.ConcurrentHashMap<String, String>()
    @Volatile private var fenbiCache: Map<String, Map<String, List<Int>>>? = null
    private val fenbiMutex = Mutex()
    private val chunkCache = object : LinkedHashMap<String, List<Question>>(8, 0.75f, true) {
        override fun removeEldestEntry(e: MutableMap.MutableEntry<String, List<Question>>) = size > 3
    }

    var doneCount by mutableIntStateOf(prefs.getInt("done", 0))
    var rightCount by mutableIntStateOf(prefs.getInt("right", 0))
    var checkins by mutableStateOf(prefs.getStringSet("checkins", emptySet())?.toSet() ?: emptySet())
    var wrong by mutableStateOf(loadWrong())
    var favs by mutableStateOf(loadFavs())
    var favDeleted: MutableMap<String, Long> = loadDeleted("fav-deleted.json")
    var wrongDeleted: MutableMap<String, Long> = loadDeleted("wrong-deleted.json")
    // 课程：passed=已过关集合，lessonBest=id->(最高分,总题数)
    var lessonPassed by mutableStateOf(loadStringSet("lessonPassed"))
    var lessonBest by mutableStateOf(loadBest())
    // 申论草稿/批改：id->文本 / id->批改JSON字符串
    var essayDrafts by mutableStateOf(loadStringMap("essay-drafts.json"))
    var aiGrades by mutableStateOf(loadStringMap("ai-grades.json"))
    var mockHistory by mutableStateOf(loadMockHistory())
    var mockProgressJson by mutableStateOf(readFileOrNull("mock-progress.json"))
    var fullReviewJson by mutableStateOf(readFileOrNull("full-review.json"))
    // 时政刷题：history=[{day,score,total,mode}]，wrongs=[题目下标]
    var szHistory by mutableStateOf(loadSzHistory())
    var szWrongs by mutableStateOf(loadIntList("sz-wrongs"))
    // key 只存本机（不进同步 state）
    var deepseekKey by mutableStateOf(prefs.getString("deepseek-key", "") ?: "")
    var supabaseKey by mutableStateOf((prefs.getString("supabase-anon-key", "") ?: "").ifEmpty {
        SUPABASE_ANON_KEY_INJECTED.trim().takeUnless { it.startsWith("__SUPABASE") } ?: ""
    })
    var syncStatus by mutableStateOf(if (supabaseKey.isEmpty()) "未配置" else "未同步")
    var syncNote by mutableStateOf("")
    var doneVersion by mutableIntStateOf(0)
    private var syncBusy = false
    private var lastSyncAt: String? = prefs.getString("sync-last-at", null)
    private var lastHash: String = prefs.getString("sync-last-hash", "") ?: ""
    // 云端 state 里本端不认识的字段原样保留，推送时带回去，绝不丢网页版进度
    private var cloudBase: JSONObject = try {
        JSONObject(readFileOrNull("cloud-base.json") ?: "{}")
    } catch (e: Exception) { JSONObject() }
    // 通用同步字段（results/log/doneByMod）以 JSON 形式保存
    private var resultsJson: JSONObject = try {
        JSONObject(prefs.getString("sync-results", "{}") ?: "{}")
    } catch (e: Exception) { JSONObject() }
    private var logJson: JSONArray = try {
        JSONArray(prefs.getString("sync-log", "[]") ?: "[]")
    } catch (e: Exception) { JSONArray() }
    private var doneByModJson: JSONObject = try {
        JSONObject(prefs.getString("sync-donebymod", "{}") ?: "{}")
    } catch (e: Exception) { JSONObject() }
    private var rightByModJson: JSONObject = try {
        JSONObject(prefs.getString("rightbymod", "{}") ?: "{}")
    } catch (e: Exception) { JSONObject() }
    var autoNext by mutableStateOf(prefs.getBoolean("auto-next", true))
    fun updateAutoNext(v: Boolean) { autoNext = v; prefs.edit().putBoolean("auto-next", v).apply() }
    fun rightOf(key: String): Int { doneVersion; return rightByModJson.optInt(key) }
    fun rightOfCat(name: String): Int { doneVersion; var sum = 0
        rightByModJson.keys().forEach { k -> if (k == name || k.startsWith(name + "/")) sum += rightByModJson.optInt(k) }
        return sum }
    fun accText(done: Int, right: Int): String = if (done > 0) " · 正确率 ${(right * 100 / done).coerceIn(0, 100)}%" else ""
    fun preload(files: List<String>) { files.take(2).forEach { f ->
        CoroutineScope(Dispatchers.IO + SupervisorJob()).launch { try { fetchData(f) } catch (e: Exception) { } } } }

    private fun readFileOrNull(name: String): String? {
        val f = File(dir, name)
        return if (f.exists() && f.length() > 2) try { f.readText() } catch (e: Exception) { null } else null
    }
    private fun writeFile(name: String, text: String) {
        // 原子写:先写临时文件再改名,杀进程/断电不截断原JSON
        try {
            val tmp = File(dir, name + ".tmp"); tmp.writeText(text)
            val dst = File(dir, name)
            if (!tmp.renameTo(dst)) { dst.writeText(text); tmp.delete() }
        } catch (e: Exception) { }
    }
    private fun loadStringSet(k: String): Set<String> =
        prefs.getStringSet(k, emptySet())?.toSet() ?: emptySet()
    private fun loadBest(): Map<String, Pair<Int, Int>> {
        return try {
            val o = JSONObject(prefs.getString("lessonBest", "{}") ?: "{}")
            o.keys().asSequence().associateWith { k ->
                val v = o.optJSONObject(k); (v?.optInt("score") ?: 0) to (v?.optInt("total") ?: 0)
            }
        } catch (e: Exception) { emptyMap() }
    }
    private fun loadStringMap(file: String): Map<String, String> {
        val raw = readFileOrNull(file) ?: return emptyMap()
        return try {
            val o = JSONObject(raw)
            o.keys().asSequence().associateWith { o.optString(it) }
        } catch (e: Exception) { emptyMap() }
    }
    private fun saveStringMap(file: String, m: Map<String, String>) {
        writeFile(file, JSONObject(m).toString())
    }
    private fun loadIntList(k: String): List<Int> = try {
        val a = JSONArray(prefs.getString(k, "[]") ?: "[]")
        (0 until a.length()).map { a.optInt(it) }
    } catch (e: Exception) { emptyList() }

    // ---- 错题本（兼容旧原生格式与网页版格式 {key,s,o,a,w,d,mod,src,wrongCount,lastPicked}）----
    private fun loadWrong(): List<WrongItem> {
        val raw = readFileOrNull("wrong.json") ?: return emptyList()
        return try {
            val arr = JSONArray(raw)
            (0 until arr.length()).mapNotNull { i ->
                val o = arr.optJSONObject(i) ?: return@mapNotNull null
                val optsArr = o.optJSONArray("o") ?: o.optJSONArray("options") ?: return@mapNotNull null
                val opts = (0 until optsArr.length()).map { optsArr.optString(it) }
                val stem = o.optString("s").ifEmpty { o.optString("stem") }
                val ans = if (o.has("a")) o.optInt("a") else o.optInt("answer")
                WrongItem(o.optInt("qid"), o.optString("mod").ifEmpty { o.optString("module") },
                    stem, opts, ans,
                    o.optString("w").ifEmpty { o.optString("explain") },
                    o.optString("d").ifEmpty { o.optString("material") },
                    o.optInt("wrongCount", 1),
                    o.optString("key").ifEmpty { qKeyOf(stem, opts, ans) },
                    o.optString("src"), o.optInt("lastPicked", -1))
            }
        } catch (e: Exception) { emptyList() }
    }
    private fun wrongToJson(w: WrongItem): JSONObject = JSONObject().apply {
        put("key", w.key.ifEmpty { qKeyOf(w.stem, w.options, w.answer) })
        put("s", w.stem); put("o", JSONArray(w.options)); put("a", w.answer)
        put("w", w.explain); put("d", if (w.material.isEmpty()) JSONObject.NULL else w.material)
        put("f", JSONObject.NULL); put("mod", w.module); put("src", w.src)
        put("wrongCount", w.wrongCount); put("lastPicked", w.lastPicked)
        put("lastDay", webDay()); put("qid", if (w.qid == 0) JSONObject.NULL else w.qid)
    }
    private fun saveWrong() {
        val arr = JSONArray(); wrong.forEach { arr.put(wrongToJson(it)) }
        writeFile("wrong.json", arr.toString())
    }
    fun recordWrong(module: String, q: Question, picked: Int, src: String) {
        val key = qKeyOf(q); if (wrongDeleted.remove(key) != null) saveDeleted()
        val existing = wrong.firstOrNull { it.key == key }
        wrong = if (existing != null) {
            wrong.map { if (it.key == key) it.copy(wrongCount = it.wrongCount + 1,
                lastPicked = picked, src = src) else it }
        } else {
            listOf(WrongItem(q.id, module, q.s, q.o, q.a, q.w, q.d, 1, key, src, picked)) + wrong
        }
        saveWrong()
    }
    fun record(module: String, q: Question, correct: Boolean, picked: Int = -1, src: String = "") {
        doneCount += 1
        if (correct) rightCount += 1 else recordWrong(module, q, picked, src)
        doneByModJson.put(module, doneByModJson.optInt(module) + 1)
        if (correct) rightByModJson.put(module, rightByModJson.optInt(module) + 1)
        doneVersion += 1
        prefs.edit().putInt("done", doneCount).putInt("right", rightCount)
            .putString("sync-donebymod", doneByModJson.toString())
            .putString("rightbymod", rightByModJson.toString()).apply()
        markDirty()
    }
    var biliWatched: Set<String>
        get() = prefs.getStringSet("bili-watched", emptySet())?.toSet() ?: emptySet()
        set(v) { prefs.edit().putStringSet("bili-watched", v).apply() }
    // 计划落地：逐日任务打勾（id="day-idx"），本机持久化
    var planDone by mutableStateOf(loadStringSet("plan-done"))
    var planDoneVersion by mutableIntStateOf(0)
    fun isPlanDone(id: String): Boolean = id in planDone
    fun togglePlanDone(id: String): Boolean {
        planDone = if (id in planDone) planDone - id else planDone + id
        prefs.edit().putStringSet("plan-done", planDone).apply()
        planDoneVersion += 1
        return id in planDone
    }
    var dailyDay: String
        get() = prefs.getString("daily-day", "") ?: ""
        set(v) { prefs.edit().putString("daily-day", v).apply() }
    var dailyScore: String
        get() = prefs.getString("daily-score", "") ?: ""
        set(v) { prefs.edit().putString("daily-score", v).apply() }
    var targetXz: Int
        get() = prefs.getInt("target-xz", 65)
        set(v) { prefs.edit().putInt("target-xz", v).apply() }
    var targetSl: Int
        get() = prefs.getInt("target-sl", 60)
        set(v) { prefs.edit().putInt("target-sl", v).apply() }
    fun markBad(qid: Int) {
        val cur = prefs.getStringSet("bad-questions", emptySet())?.toMutableSet() ?: mutableSetOf()
        cur.add(qid.toString())
        prefs.edit().putStringSet("bad-questions", cur).apply()
    }
    fun doneOf(key: String): Int { doneVersion; return doneByModJson.optInt(key) }
    fun doneOfCat(name: String): Int {
        doneVersion
        var sum = 0
        doneByModJson.keys().forEach { k ->
            if (k == name || k.startsWith(name + "/")) sum += doneByModJson.optInt(k)
        }
        return sum
    }
    fun removeWrong(item: WrongItem) {
        val key = item.key.ifEmpty { qKeyOf(item.stem, item.options, item.answer) }
        wrongDeleted[key] = System.currentTimeMillis(); saveDeleted()
        wrong = wrong.filter { (it.key.ifEmpty { qKeyOf(it.stem, it.options, it.answer) }) != key }
        saveWrong(); markDirty()
    }

    // ---- 收藏 + 笔记（字段与网页版 fav 一致）----
    private fun loadFavs(): List<FavItem> {
        val raw = readFileOrNull("fav.json") ?: return emptyList()
        return try {
            val arr = JSONArray(raw)
            (0 until arr.length()).mapNotNull { i ->
                val o = arr.optJSONObject(i) ?: return@mapNotNull null
                val optsArr = o.optJSONArray("o") ?: return@mapNotNull null
                val opts = (0 until optsArr.length()).map { optsArr.optString(it) }
                val stem = o.optString("s"); val ans = o.optInt("a")
                FavItem(o.optString("key").ifEmpty { qKeyOf(stem, opts, ans) },
                    o.optInt("qid"), o.optString("mod"), stem, opts, ans,
                    o.optString("w"), o.optString("d"), o.optString("src"),
                    o.optString("note"), o.optString("day"), o.optLong("updatedAt"))
            }
        } catch (e: Exception) { emptyList() }
    }
    private fun loadDeleted(file: String): MutableMap<String, Long> {
        val raw = readFileOrNull(file) ?: return mutableMapOf()
        return try { val o = JSONObject(raw)
            o.keys().asSequence().associateWith { o.optLong(it) }.toMutableMap()
        } catch (e: Exception) { mutableMapOf() }
    }
    private fun saveDeleted() {
        writeFile("fav-deleted.json", JSONObject(favDeleted as Map<*, *>).toString())
        writeFile("wrong-deleted.json", JSONObject(wrongDeleted as Map<*, *>).toString())
    }
    private fun favToJson(f: FavItem): JSONObject = JSONObject().apply {
        put("key", f.key); put("s", f.stem); put("o", JSONArray(f.options)); put("a", f.answer)
        put("w", f.explain); put("f", JSONObject.NULL)
        put("d", if (f.material.isEmpty()) JSONObject.NULL else f.material)
        put("mod", f.module); put("src", f.src); put("note", f.note); put("day", f.day); put("updatedAt", f.updatedAt)
        put("qid", if (f.qid == 0) JSONObject.NULL else f.qid)
    }
    private fun saveFavs() {
        val arr = JSONArray(); favs.forEach { arr.put(favToJson(it)) }
        writeFile("fav.json", arr.toString())
    }
    fun isFav(q: Question): Boolean = favs.any { it.key == qKeyOf(q) }
    fun favOf(q: Question): FavItem? = favs.firstOrNull { it.key == qKeyOf(q) }
    fun toggleFav(module: String, q: Question, src: String) {
        val key = qKeyOf(q)
        if (favs.any { it.key == key }) {
            favDeleted[key] = System.currentTimeMillis(); saveDeleted()
            favs = favs.filter { it.key != key }
        } else {
            favDeleted.remove(key); saveDeleted()
            favs = listOf(FavItem(key, q.id, module, q.s, q.o, q.a, q.w, q.d, src, "", webDay(), System.currentTimeMillis())) + favs
        }
        saveFavs(); markDirty()
    }
    fun saveNote(module: String, q: Question, src: String, note: String) {
        val key = qKeyOf(q); favDeleted.remove(key); saveDeleted()
        favs = if (favs.any { it.key == key }) {
            favs.map { if (it.key == key) it.copy(note = note, updatedAt = System.currentTimeMillis()) else it }
        } else {
            listOf(FavItem(key, q.id, module, q.s, q.o, q.a, q.w, q.d, src, note, webDay(), System.currentTimeMillis())) + favs
        }
        saveFavs(); markDirty()
    }
    fun updateFavNote(key: String, note: String) {
        favs = favs.map { if (it.key == key) it.copy(note = note, updatedAt = System.currentTimeMillis()) else it }
        saveFavs(); markDirty()
    }
    fun removeFav(key: String) {
        favDeleted[key] = System.currentTimeMillis(); saveDeleted()
        favs = favs.filter { it.key != key }; saveFavs(); markDirty()
    }

    // ---- 课程成绩 ----
    fun recordLesson(lesson: Lesson, score: Int, total: Int, passLine: Int) {
        val best = lessonBest[lesson.id]
        if (best == null || score > best.first) {
            lessonBest = lessonBest + (lesson.id to (score to total))
            val o = JSONObject()
            lessonBest.forEach { (k, v) -> o.put(k, JSONObject().put("score", v.first).put("total", v.second)) }
            prefs.edit().putString("lessonBest", o.toString()).apply()
        }
        if (score >= passLine && lesson.id !in lessonPassed) {
            lessonPassed = lessonPassed + lesson.id
            prefs.edit().putStringSet("lessonPassed", lessonPassed).apply()
        }
        resultsJson.put(lesson.id, JSONObject().put("score", score).put("total", total)
            .put("mod", lesson.mod).put("name", lesson.title + " · 随堂测"))
        addLog(lesson.title + " · 随堂测", score, total)
        prefs.edit().putString("sync-results", resultsJson.toString()).apply()
        markDirty()
    }
    fun addLog(name: String, score: Int, total: Int) {
        val entry = JSONObject().put("name", name).put("score", score)
            .put("total", total).put("day", webDay())
        val arr = JSONArray(); arr.put(entry)
        for (i in 0 until minOf(logJson.length(), 199)) arr.put(logJson.get(i))
        logJson = arr
        prefs.edit().putString("sync-log", logJson.toString()).apply()
    }

    // ---- 申论草稿 / AI 批改 ----
    fun saveEssayDraft(id: String, text: String) {
        if (text.isEmpty() && id !in essayDrafts) return // 空草稿不覆盖云端
        if (essayDrafts[id] == text) return
        essayDrafts = essayDrafts + (id to text)
        saveStringMap("essay-drafts.json", essayDrafts); markDirty()
    }
    fun saveAiGrade(id: String, gradeJson: String) {
        aiGrades = aiGrades + (id to gradeJson)
        saveStringMap("ai-grades.json", aiGrades); markDirty()
    }
    fun saveDeepseekKey(k: String) {
        deepseekKey = k.trim()
        prefs.edit().putString("deepseek-key", deepseekKey).apply()
    }
    fun saveSupabaseKey(k: String) {
        supabaseKey = k.trim()
        prefs.edit().putString("supabase-anon-key", supabaseKey).apply()
        syncStatus = if (supabaseKey.isEmpty()) "未配置" else "未同步"
    }

    // ---- 模考 ----
    private fun loadMockHistory(): List<MockHist> {
        val raw = readFileOrNull("mock-history.json") ?: return emptyList()
        return try {
            val arr = JSONArray(raw)
            (0 until arr.length()).mapNotNull { i ->
                val o = arr.optJSONObject(i) ?: return@mapNotNull null
                val pm = o.optJSONObject("perMod") ?: JSONObject()
                val map = pm.keys().asSequence().associateWith { k ->
                    val v = pm.optJSONObject(k); (v?.optInt("s") ?: 0) to (v?.optInt("t") ?: 0)
                }
                MockHist(o.optString("day"), o.optString("id"), o.optString("title"),
                    o.optInt("score"), o.optInt("total"), map)
            }
        } catch (e: Exception) { emptyList() }
    }
    private fun mockHistToJson(h: MockHist): JSONObject {
        val pm = JSONObject()
        h.perMod.forEach { (k, v) -> pm.put(k, JSONObject().put("s", v.first).put("t", v.second)) }
        return JSONObject().put("day", h.day).put("id", h.id).put("title", h.title)
            .put("score", h.score).put("total", h.total).put("perMod", pm)
    }
    fun addMockHistory(h: MockHist) {
        mockHistory = (mockHistory + h).takeLast(50)
        val arr = JSONArray(); mockHistory.forEach { arr.put(mockHistToJson(it)) }
        writeFile("mock-history.json", arr.toString())
        resultsJson.put(h.id.uppercase(), JSONObject().put("score", h.score)
            .put("total", h.total).put("mod", "综合").put("name", h.title))
        prefs.edit().putString("sync-results", resultsJson.toString()).apply()
        addLog(h.title, h.score, h.total)
        markDirty()
    }
    fun saveMockProgress(json: String?) {
        mockProgressJson = json
        if (json == null) { try { File(dir, "mock-progress.json").delete() } catch (e: Exception) { } }
        else writeFile("mock-progress.json", json)
    }
    fun saveFullReview(json: String) {
        fullReviewJson = json; writeFile("full-review.json", json); markDirty()
    }

    // ---- 时政 ----
    private fun loadSzHistory(): List<Triple<String, Int, Int>> {
        val raw = prefs.getString("sz-history", "[]") ?: "[]"
        return try {
            val arr = JSONArray(raw)
            (0 until arr.length()).mapNotNull { i ->
                val o = arr.optJSONObject(i) ?: return@mapNotNull null
                Triple(o.optString("day"), o.optInt("score"), o.optInt("total"))
            }
        } catch (e: Exception) { emptyList() }
    }
    fun recordSz(score: Int, total: Int, wrongIds: List<Int>, redo: Boolean) {
        szHistory = szHistory + Triple(webDay(), score, total)
        val arr = JSONArray()
        szHistory.forEach { arr.put(JSONObject().put("day", it.first)
            .put("score", it.second).put("total", it.third)) }
        szWrongs = if (redo) wrongIds else (szWrongs + wrongIds).distinct()
        prefs.edit().putString("sz-history", arr.toString())
            .putString("sz-wrongs", JSONArray(szWrongs).toString()).apply()
    }
    fun clearSzWrongs() {
        szWrongs = emptyList()
        prefs.edit().putString("sz-wrongs", "[]").apply()
    }

    private fun today(): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
    val checkedToday: Boolean get() = checkins.contains(today())
    fun checkinToday() {
        if (!checkedToday) {
            checkins = checkins + today()
            prefs.edit().putStringSet("checkins", checkins).apply()
            markDirty()
        }
    }

    // 分类索引只解析一次（39,276 个 id），之后刷题直接查内存
    suspend fun fenbiIndex(): Map<String, Map<String, List<Int>>> {
        fenbiCache?.let { return it }
        return fenbiMutex.withLock {
            fenbiCache?.let { return@withLock it }
            withContext(Dispatchers.Default) {
                val index = JSONObject(fetchData("fenbi-categories.json")).getJSONObject("index")
                val out = mutableMapOf<String, Map<String, List<Int>>>()
                index.keys().forEach { key ->
                    val chunks = index.getJSONObject(key)
                    val m = mutableMapOf<String, List<Int>>()
                    chunks.keys().forEach { chunk ->
                        val ids = chunks.getJSONArray(chunk)
                        m[chunk] = (0 until ids.length()).map { ids.getInt(it) }
                    }
                    out[key] = m
                }
                fenbiCache = out
                out
            }
        }
    }

    // 分片后台解析 + LRU 缓存；只回抽样后的少量题，避免整片上千道进刷题池再洗牌
    suspend fun chunkQuestions(file: String, want: Set<Int>,
                               limit: Int = Int.MAX_VALUE): List<Question> {
        synchronized(chunkCache) { chunkCache[file] }?.let { cached ->
            val hit = cached.filter { it.id in want }
            return if (hit.size > limit) hit.shuffled().take(limit) else hit
        }
        val all = withContext(Dispatchers.Default) { parseQuestions(fetchData(file)) }
        synchronized(chunkCache) { chunkCache[file] = all }
        val hit = all.filter { it.id in want }
        return if (hit.size > limit) hit.shuffled().take(limit) else hit
    }

    // 启动后空闲预取小索引（合计约1MB），刷题/申论/时政打开即用；不预下大题库分片省流量
    fun prefetch() {
        scope.launch(Dispatchers.IO) {
            // 刷题最先用分类索引：不等待、先下先解析，用户点进刷题时多半已就绪
            try { fenbiIndex() } catch (e: Exception) { }
            delay(1000)
            for (f in listOf("essays-index.json", "shizheng.json", "essay-materials.json")) {
                try { fetchData(f) } catch (e: Exception) { }
            }
        }
    }

    fun cached(file: String): Boolean = File(cacheDir, file).let { it.exists() && it.length() > 100 }

    suspend fun fetchData(file: String, forceFresh: Boolean = false): String {
        if (!forceFresh) memCache[file]?.let { return it }
        return withContext(Dispatchers.IO) {
            val local = File(cacheDir, file)
            if (!forceFresh && local.exists() && local.length() > 100) {
                val text = local.readText()
                if (looksJson(text)) {
                    if (text.length < 700_000) memCache[file] = text
                    return@withContext text
                }
            }
            var lastErr: Exception? = null
            repeat(2) { attempt ->
                try {
                    val text = httpGet(DATA_BASE + file, emptyMap(), 30000)
                    if (!looksJson(text)) throw Exception("数据下载失败，请检查网络后重试")
                    local.writeText(text)
                    if (text.length < 700_000) memCache[file] = text
                    return@withContext text
                } catch (e: Exception) {
                    lastErr = e
                    if (attempt == 0) delay(800)
                }
            }
            // 刷新失败时退回旧缓存，离线不崩
            if (local.exists() && local.length() > 100) {
                val text = local.readText()
                if (looksJson(text)) return@withContext text
            }
            throw lastErr ?: Exception("数据下载失败，请检查网络后重试")
        }
    }

    private fun looksJson(t: String): Boolean {
        val c = t.firstOrNull { !it.isWhitespace() } ?: return false
        return c == '[' || c == '{'
    }

    // ---- HTTP 基础（Supabase / DeepSeek / 时政云端共用）----
    fun httpGet(url: String, headers: Map<String, String>, timeoutMs: Int): String {
        val conn = URL(url).openConnection() as HttpURLConnection
        conn.connectTimeout = 15000; conn.readTimeout = timeoutMs
        conn.setRequestProperty("User-Agent", "KaogongNative/1.0")
        headers.forEach { (k, v) -> conn.setRequestProperty(k, v) }
        try {
            val code = conn.responseCode
            if (code != 200) throw HttpError(code)
            return conn.inputStream.bufferedReader().readText()
        } finally { conn.disconnect() }
    }
    fun httpPostJson(url: String, headers: Map<String, String>, body: String, timeoutMs: Int): String {
        val conn = URL(url).openConnection() as HttpURLConnection
        conn.requestMethod = "POST"
        conn.connectTimeout = 15000; conn.readTimeout = timeoutMs
        conn.doOutput = true
        conn.setRequestProperty("User-Agent", "KaogongNative/1.0")
        conn.setRequestProperty("Content-Type", "application/json")
        headers.forEach { (k, v) -> conn.setRequestProperty(k, v) }
        try {
            OutputStreamWriter(conn.outputStream, "UTF-8").use { it.write(body) }
            val code = conn.responseCode
            val text = try {
                (if (code in 200..299) conn.inputStream else conn.errorStream)
                    ?.bufferedReader()?.readText() ?: ""
            } catch (e: Exception) { "" }
            if (code !in 200..299) throw HttpError(code, text)
            return text
        } finally { conn.disconnect() }
    }
    class HttpError(val code: Int, val body: String = "") :
        Exception("HTTP $code")

    // ---- Supabase 同步：兼容网页版 kaogong_progress id=main 的 state 结构 ----
    private fun snapshotState(): JSONObject {
        val s = try { JSONObject(cloudBase.toString()) } catch (e: Exception) { JSONObject() }
        val passed = JSONObject(); lessonPassed.forEach { passed.put(it, true) }
        // 合并云端已有 passed（本端没学过的课不抹掉）
        cloudBase.optJSONObject("passed")?.let { cp ->
            cp.keys().forEach { k -> if (cp.optBoolean(k)) passed.put(k, true) }
        }
        s.put("passed", passed)
        val results = try { JSONObject(cloudBase.optJSONObject("results")?.toString() ?: "{}") }
            catch (e: Exception) { JSONObject() }
        resultsJson.keys().forEach { k -> results.put(k, resultsJson.opt(k)) }
        s.put("results", results)
        val cloudLog = cloudBase.optJSONArray("log")
        s.put("log", if (cloudLog != null && cloudLog.length() > logJson.length()) cloudLog else logJson)
        // 收藏/错题/墓碑按key与云端合并,不整表覆盖(防跨设备删除复活/新增被抹)
        val mergedFavDel = mutableMapOf<String, Long>()
        cloudBase.optJSONObject("favDeleted")?.let { o -> o.keys().forEach { mergedFavDel[it] = o.optLong(it) } }
        favDeleted.forEach { (k, v) -> mergedFavDel[k] = maxOf(mergedFavDel[k] ?: 0, v) }
        val mergedWrongDel = mutableMapOf<String, Long>()
        cloudBase.optJSONObject("wrongDeleted")?.let { o -> o.keys().forEach { mergedWrongDel[it] = o.optLong(it) } }
        wrongDeleted.forEach { (k, v) -> mergedWrongDel[k] = maxOf(mergedWrongDel[k] ?: 0, v) }
        val wrongByKey = linkedMapOf<String, JSONObject>()
        cloudBase.optJSONArray("wrong")?.let { arr -> for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            val k = o.optString("key"); if (k.isNotEmpty() && k !in mergedWrongDel) wrongByKey[k] = o } }
        wrong.forEach { val o = wrongToJson(it); val k = o.optString("key")
            if (k !in mergedWrongDel) wrongByKey[k] = o }
        val wrongArr = JSONArray(); wrongByKey.values.forEach { wrongArr.put(it) }
        s.put("wrong", wrongArr)
        val favByKey = linkedMapOf<String, JSONObject>()
        cloudBase.optJSONArray("fav")?.let { arr -> for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            val k = o.optString("key")
            if (k.isNotEmpty() && (mergedFavDel[k] ?: 0) < o.optLong("updatedAt")) favByKey[k] = o } }
        favs.forEach { val o = favToJson(it); val k = o.optString("key")
            val cur = favByKey[k]
            if ((mergedFavDel[k] ?: 0) < o.optLong("updatedAt") &&
                (cur == null || o.optLong("updatedAt") >= cur.optLong("updatedAt"))) favByKey[k] = o }
        val favArr = JSONArray(); favByKey.values.forEach { favArr.put(it) }
        s.put("fav", favArr)
        s.put("favDeleted", JSONObject(mergedFavDel as Map<*, *>))
        s.put("wrongDeleted", JSONObject(mergedWrongDel as Map<*, *>))
        val essays = try { JSONObject(cloudBase.optJSONObject("essays")?.toString() ?: "{}") }
            catch (e: Exception) { JSONObject() }
        essayDrafts.forEach { (id, text) ->
            val prev = essays.optJSONObject(id) ?: JSONObject()
            prev.put("text", text); prev.put("day", webDay())
            if (!prev.has("scores")) prev.put("scores", JSONObject.NULL)
            if (!prev.has("total")) prev.put("total", 0)
            if (!prev.has("max")) prev.put("max", 0)
            essays.put(id, prev)
        }
        s.put("essays", essays)
        val grades = try { JSONObject(cloudBase.optJSONObject("aiGrades")?.toString() ?: "{}") }
            catch (e: Exception) { JSONObject() }
        aiGrades.forEach { (id, g) ->
            try { grades.put(id, JSONObject(g)) } catch (e: Exception) { }
        }
        s.put("aiGrades", grades)
        val doneByMod = try { JSONObject(cloudBase.optJSONObject("doneByMod")?.toString() ?: "{}") }
            catch (e: Exception) { JSONObject() }
        doneByModJson.keys().forEach { k ->
            doneByMod.put(k, maxOf(doneByMod.optInt(k), doneByModJson.optInt(k)))
        }
        s.put("doneByMod", doneByMod)
        val rightByMod = try { JSONObject(cloudBase.optJSONObject("rightByMod")?.toString() ?: "{}") }
            catch (e: Exception) { JSONObject() }
        rightByModJson.keys().forEach { k ->
            rightByMod.put(k, maxOf(rightByMod.optInt(k), rightByModJson.optInt(k)))
        }
        s.put("rightByMod", rightByMod)
        if (!s.has("doneBySubcat")) s.put("doneBySubcat", JSONObject())
        if (!s.has("topicMaster")) s.put("topicMaster", JSONObject())
        if (!s.has("flags")) s.put("flags", JSONObject()
            .put("learned", false).put("quizzed", false).put("reviewed", false).put("accum", false))
        val mh = JSONArray(); mockHistory.forEach { mh.put(mockHistToJson(it)) }
        if (mh.length() > 0 || !s.has("mockHistory")) s.put("mockHistory", mh)
        s.put("mockProgress", mockProgressJson?.let {
            try { JSONObject(it) } catch (e: Exception) { JSONObject.NULL }
        } ?: JSONObject.NULL)
        fullReviewJson?.let {
            try { s.put("fullExamReview", JSONObject(it)) } catch (e: Exception) { }
        }
        val checkinObj = try { JSONObject(cloudBase.optJSONObject("checkins")?.toString() ?: "{}") }
            catch (e: Exception) { JSONObject() }
        checkins.forEach { d ->
            val parts = d.split("-")
            val web = if (parts.size == 3)
                "${parts[0]}-${parts[1].toIntOrNull() ?: 1}-${parts[2].toIntOrNull() ?: 1}" else d
            checkinObj.put(web, true)
        }
        s.put("checkins", checkinObj)
        s.put("checkedIn", checkedToday)
        s.put("day", webDay())
        return s
    }
    private fun stateHash(state: JSONObject = snapshotState()): String {
        val str = state.toString()
        var h = 5381
        for (c in str) h = ((h shl 5) + h + c.code)
        return "h" + (h.toLong() and 0xFFFFFFFFL).toString(36) + ":" + str.length
    }
    private fun localEmpty(): Boolean =
        lessonPassed.isEmpty() && wrong.isEmpty() && favs.isEmpty() &&
            essayDrafts.isEmpty() && doneCount == 0 && mockHistory.isEmpty()

    private fun applyCloudState(state: JSONObject) {
        state.optJSONObject("favDeleted")?.let { o ->
            o.keys().forEach { k -> favDeleted[k] = maxOf(favDeleted[k] ?: 0, o.optLong(k)) } }
        state.optJSONObject("wrongDeleted")?.let { o ->
            o.keys().forEach { k -> wrongDeleted[k] = maxOf(wrongDeleted[k] ?: 0, o.optLong(k)) } }
        saveDeleted()
        favs = favs.filter { (favDeleted[it.key] ?: 0) < it.updatedAt || favDeleted[it.key] == null }
        wrong = wrong.filter { wrongDeleted[it.key] == null }
        cloudBase = state
        writeFile("cloud-base.json", state.toString())
        state.optJSONObject("passed")?.let { p ->
            val add = p.keys().asSequence().filter { p.optBoolean(it) }.toSet()
            if (add.isNotEmpty()) {
                lessonPassed = lessonPassed + add
                prefs.edit().putStringSet("lessonPassed", lessonPassed).apply()
            }
        }
        state.optJSONObject("results")?.let { r ->
            r.keys().forEach { k ->
                if (!resultsJson.has(k)) resultsJson.put(k, r.opt(k))
                val v = r.optJSONObject(k)
                if (v != null && k.startsWith("L")) {
                    val cur = lessonBest[k]
                    if (cur == null || v.optInt("score") > cur.first) {
                        lessonBest = lessonBest + (k to (v.optInt("score") to v.optInt("total")))
                    }
                }
            }
            prefs.edit().putString("sync-results", resultsJson.toString()).apply()
            val o = JSONObject()
            lessonBest.forEach { (k, v) -> o.put(k, JSONObject().put("score", v.first).put("total", v.second)) }
            prefs.edit().putString("lessonBest", o.toString()).apply()
        }
        state.optJSONArray("log")?.let { if (it.length() > logJson.length()) {
            logJson = it; prefs.edit().putString("sync-log", it.toString()).apply()
        } }
        state.optJSONArray("wrong")?.let { arr ->
            if (arr.length() > 0) {
                val byKey = wrong.associateBy { it.key }.toMutableMap()
                for (i in 0 until arr.length()) {
                    val o = arr.optJSONObject(i) ?: continue
                    val optsArr = o.optJSONArray("o") ?: continue
                    val opts = (0 until optsArr.length()).map { optsArr.optString(it) }
                    val stem = o.optString("s"); val ans = o.optInt("a")
                    val key = o.optString("key").ifEmpty { qKeyOf(stem, opts, ans) }
                    val item = WrongItem(o.optInt("qid"), o.optString("mod"), stem, opts, ans,
                        o.optString("w"), o.optString("d"), o.optInt("wrongCount", 1),
                        key, o.optString("src"), o.optInt("lastPicked", -1))
                    if (wrongDeleted[key] != null) continue
                    val cur = byKey[key]
                    if (cur == null || item.wrongCount > cur.wrongCount) byKey[key] = item
                }
                wrong = byKey.values.toList(); saveWrong()
            }
        }
        state.optJSONArray("fav")?.let { arr ->
            if (arr.length() > 0) {
                val byKey = favs.associateBy { it.key }.toMutableMap()
                for (i in 0 until arr.length()) {
                    val o = arr.optJSONObject(i) ?: continue
                    val optsArr = o.optJSONArray("o") ?: continue
                    val opts = (0 until optsArr.length()).map { optsArr.optString(it) }
                    val stem = o.optString("s"); val ans = o.optInt("a")
                    val key = o.optString("key").ifEmpty { qKeyOf(stem, opts, ans) }
                    val item = FavItem(key, o.optInt("qid"), o.optString("mod"), stem, opts, ans,
                        o.optString("w"), o.optString("d"), o.optString("src"),
                        o.optString("note"), o.optString("day"), o.optLong("updatedAt"))
                    if ((favDeleted[key] ?: 0) >= item.updatedAt && favDeleted[key] != null) continue
                    val cur = byKey[key]
                    if (cur == null || item.updatedAt > cur.updatedAt ||
                        (item.updatedAt == 0L && cur.updatedAt == 0L && item.note.length > cur.note.length)) byKey[key] = item
                }
                favs = byKey.values.toList(); saveFavs()
            }
        }
        state.optJSONObject("essays")?.let { e ->
            var changed = false
            e.keys().forEach { id ->
                val text = e.optJSONObject(id)?.optString("text") ?: ""
                if (text.length > (essayDrafts[id]?.length ?: 0)) {
                    essayDrafts = essayDrafts + (id to text); changed = true
                }
            }
            if (changed) saveStringMap("essay-drafts.json", essayDrafts)
        }
        state.optJSONObject("aiGrades")?.let { g ->
            var changed = false
            g.keys().forEach { id ->
                if (id !in aiGrades) {
                    aiGrades = aiGrades + (id to (g.optJSONObject(id)?.toString() ?: "")); changed = true
                }
            }
            if (changed) saveStringMap("ai-grades.json", aiGrades)
        }
        state.optJSONObject("checkins")?.let { c ->
            val add = c.keys().asSequence().filter { c.optBoolean(it) }.map { d ->
                val p = d.split("-")
                if (p.size == 3) "%s-%02d-%02d".format(p[0], p[1].toIntOrNull() ?: 1, p[2].toIntOrNull() ?: 1) else d
            }.toSet()
            if (add.isNotEmpty()) {
                checkins = checkins + add
                prefs.edit().putStringSet("checkins", checkins).apply()
            }
        }
        state.optJSONObject("doneByMod")?.let { o ->
            o.keys().forEach { k -> doneByModJson.put(k, maxOf(doneByModJson.optInt(k), o.optInt(k))) }
            prefs.edit().putString("sync-donebymod", doneByModJson.toString()).apply(); doneVersion += 1
        }
        state.optJSONObject("rightByMod")?.let { o ->
            o.keys().forEach { k -> rightByModJson.put(k, maxOf(rightByModJson.optInt(k), o.optInt(k))) }
            prefs.edit().putString("rightbymod", rightByModJson.toString()).apply(); doneVersion += 1
        }
        state.optJSONArray("mockHistory")?.let { arr ->
            if (arr.length() > mockHistory.size) {
                writeFile("mock-history.json", arr.toString())
                mockHistory = loadMockHistory()
            }
        }
        if (mockProgressJson == null) {
            state.optJSONObject("mockProgress")?.let { saveMockProgress(it.toString()) }
        }
        if (fullReviewJson == null) {
            state.optJSONObject("fullExamReview")?.let {
                fullReviewJson = it.toString(); writeFile("full-review.json", it.toString())
            }
        }
    }

    private fun sbHeaders(): Map<String, String> = mapOf(
        "apikey" to supabaseKey, "Authorization" to "Bearer $supabaseKey",
        "Accept" to "application/json")

    suspend fun cloudPull() {
        if (supabaseKey.isEmpty()) { syncStatus = "未配置"; syncNote = "在「我的」里粘贴 Supabase anon key 后自动同步"; return }
        if (syncBusy) return
        syncBusy = true; syncStatus = "同步中…"
        try {
            val text = withContext(Dispatchers.IO) {
                httpGet("$SUPABASE_URL/rest/v1/kaogong_progress?id=eq.main&select=state,updated_at",
                    sbHeaders(), 20000)
            }
            val rows = JSONArray(text)
            if (rows.length() == 0) { syncBusy = false; cloudPush(force = true); return }
            val row = rows.getJSONObject(0)
            val cloudAt = row.optString("updated_at")
            val localClean = (lastHash.isNotEmpty() && stateHash() == lastHash) ||
                (lastSyncAt == null && localEmpty())
            if (!localClean) {
                // 本机有未同步进度：先把云端合并进来（错题/收藏/草稿取并集、
                // 未知字段保留），再推送，避免覆盖网页版的新进度
                row.optJSONObject("state")?.let { applyCloudState(it) }
                syncBusy = false; cloudPush(force = true); return
            }
            if (cloudAt.isNotEmpty() && lastSyncAt != null && cloudAt <= lastSyncAt!!) {
                syncStatus = "已同步"; syncNote = "云端与本机一致"; syncBusy = false; return
            }
            row.optJSONObject("state")?.let { applyCloudState(it) }
            lastSyncAt = cloudAt; lastHash = stateHash()
            prefs.edit().putString("sync-last-at", lastSyncAt)
                .putString("sync-last-hash", lastHash).apply()
            syncStatus = "已同步"; syncNote = "已拉取云端进度"
        } catch (e: HttpError) {
            syncStatus = if (e.code == 404) "云端表未建" else "同步失败"
            syncNote = "本机进度不受影响，联网后点「立即同步」重试（${e.code}）"
        } catch (e: Exception) {
            syncStatus = "离线 · 仅本机进度"; syncNote = "联网后会自动同步"
        } finally { syncBusy = false }
    }

    suspend fun cloudPush(force: Boolean = false) {
        if (supabaseKey.isEmpty()) { syncStatus = "未配置"; return }
        if (syncBusy) return
        val h = stateHash()
        if (!force && h == lastHash && lastSyncAt != null) { syncStatus = "已同步"; return }
        syncBusy = true; syncStatus = "同步中…"
        try {
            val now = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US)
                .apply { timeZone = java.util.TimeZone.getTimeZone("UTC") }.format(Date())
            val sent = snapshotState(); val sentHash = stateHash(sent)
            val body = JSONObject().put("id", "main").put("state", sent)
                .put("updated_at", now).toString()
            withContext(Dispatchers.IO) {
                httpPostJson("$SUPABASE_URL/rest/v1/kaogong_progress?on_conflict=id",
                    sbHeaders() + ("Prefer" to "resolution=merge-duplicates,return=minimal"),
                    body, 30000)
            }
            cloudBase = sent // 只记已发送快照,推送期间的新修改不能误标已同步
            writeFile("cloud-base.json", cloudBase.toString())
            lastSyncAt = now; lastHash = sentHash
            prefs.edit().putString("sync-last-at", lastSyncAt)
                .putString("sync-last-hash", lastHash).apply()
            syncStatus = "已同步"; syncNote = "云端与本机一致"
            if (stateHash() != sentHash) { syncBusy = false; markDirty() }
        } catch (e: HttpError) {
            syncStatus = if (e.code == 404) "云端表未建" else "同步失败"
            syncNote = "本机进度不受影响（${e.code}）"
        } catch (e: Exception) {
            syncStatus = "离线 · 仅本机进度"; syncNote = "联网后会自动同步"
        } finally { syncBusy = false }
    }

    private var dirtyJob: kotlinx.coroutines.Job? = null
    fun markDirty() {
        if (supabaseKey.isEmpty()) return
        dirtyJob?.cancel()
        dirtyJob = scope.launch { delay(3000); cloudPush() }
    }
    fun syncNow() { scope.launch { cloudPull() } }
}
fun parseQuestions(text: String, want: Set<Int>? = null): List<Question> {
    val arr = JSONArray(text)
    val out = ArrayList<Question>(minOf(arr.length(), want?.size ?: arr.length()))
    for (i in 0 until arr.length()) {
        val o = arr.optJSONObject(i) ?: continue
        if (want != null && o.optInt("id") !in want) continue
        val optsArr = o.optJSONArray("o") ?: continue
        val opts = (0 until optsArr.length()).map { optsArr.optString(it) }
        val q = Question(o.optInt("id"), o.optString("s"), opts, o.optInt("a", -1),
            o.optString("w"), o.optString("d"), o.optString("mod"))
        if (q.o.size >= 2 && q.a in q.o.indices && q.s.isNotEmpty()) out.add(q)
    }
    return out
}

fun parseEssays(text: String): List<EssayEntry> {
    val entries = JSONObject(text).optJSONArray("entries") ?: return emptyList()
    return (0 until entries.length()).mapNotNull { i ->
        val o = entries.optJSONObject(i) ?: return@mapNotNull null
        EssayEntry(o.optString("id"), o.optString("title"), o.optString("type"),
            o.optString("cat").ifEmpty { "其他" }, o.optInt("mins"), o.optInt("max"))
    }
}

// 富文本：去 HTML 标签、解实体、<img> 渲染图片（公式小图/图形大图），图片缓存本地
sealed class Seg { data class Txt(val t: String) : Seg(); data class Img(val url: String, val w: Int, val formula: Boolean) : Seg() }

private val IMG_RE = Regex("""<img[^>]*src="([^"]+)"[^>]*>""", RegexOption.IGNORE_CASE)
private val IMG_W_RE = Regex("""width="(\d+)""")
private val U_RE = Regex("""<u>[^<]*</u>""")
private val P_RE = Regex("""</p>\s*<p[^>]*>""")
private val BR_RE = Regex("""<br\s*/?>""")
private val TAG_RE = Regex("""<[^>]+>""")
private val ENTITIES = listOf("&nbsp;" to " ", "&gt;" to ">", "&lt;" to "<", "&amp;" to "&",
    "&quot;" to "\"", "&#39;" to "'")

fun parseRich(html: String): List<Seg> {
    val out = mutableListOf<Seg>()
    val re = IMG_RE
    var last = 0
    for (m in re.findAll(html)) {
        if (m.range.first > last) {
            val t = cleanHtml(html.substring(last, m.range.first))
            if (t.isNotEmpty()) out.add(Seg.Txt(t))
        }
        val wm = IMG_W_RE.find(m.value)
        val url = m.groupValues[1]
        val formula = url.contains("formula-") || m.value.contains("flag=\"tex\"")
        out.add(Seg.Img(url, wm?.groupValues?.get(1)?.toIntOrNull() ?: 0, formula))
        last = m.range.last + 1
    }
    if (last < html.length) {
        val t = cleanHtml(html.substring(last))
        if (t.isNotEmpty()) out.add(Seg.Txt(t))
    }
    if (out.isEmpty()) out.add(Seg.Txt(cleanHtml(html)))
    return out
}

fun cleanHtml(raw: String): String {
    var t = raw
    t = t.replace(U_RE, "＿＿＿＿")
    t = t.replace(P_RE, "\n")
    t = t.replace(BR_RE, "\n")
    t = t.replace(TAG_RE, "")
    for ((e, v) in ENTITIES) t = t.replace(e, v)
    return t.split("\n").map { it.trim() }.filter { it.isNotEmpty() }.joinToString("\n")
}

@Composable
fun RichText(html: String, fontSize: Int = 16) {
    val segs = remember(html) { parseRich(html) }
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        segs.forEach { seg ->
            when (seg) {
                is Seg.Txt -> Text(seg.t, fontSize = fontSize.sp, lineHeight = (fontSize + 7).sp)
                is Seg.Img -> NetImage(seg.url, seg.w, seg.formula)
            }
        }
    }
}

@Composable
fun NetImage(url: String, widthPx: Int, formula: Boolean = false) {
    val ctx = LocalContext.current
    var bmp by remember(url) { mutableStateOf<Bitmap?>(null) }
    var failed by remember(url) { mutableStateOf(false) }
    var attempt by remember(url) { mutableIntStateOf(0) }
    LaunchedEffect(url, attempt) {
        failed = false
        withContext(Dispatchers.IO) {
            val cache = File(File(ctx.filesDir, "kaogong-native/cache").apply { mkdirs() },
                "img-" + url.hashCode().toString() + ".bin")
            var decoded: Bitmap? = null
            // 先读缓存；缓存坏了删掉重下；下载失败自动重试一次
            for (tryNo in 0..1) {
                try {
                    val bytes = if (cache.exists() && cache.length() > 100) cache.readBytes() else {
                        val conn = URL(url).openConnection() as HttpURLConnection
                        conn.connectTimeout = 15000; conn.readTimeout = 30000
                        try {
                            if (conn.responseCode != 200) throw Exception("http ${conn.responseCode}")
                            conn.inputStream.readBytes().also { cache.writeBytes(it) }
                        } finally { conn.disconnect() }
                    }
                    decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
                    if (decoded != null) break
                    cache.delete() // 解不出图=缓存损坏，删掉走重试下载
                } catch (e: Exception) {
                    if (tryNo == 0) delay(600)
                }
            }
            withContext(Dispatchers.Main) {
                if (decoded != null) bmp = decoded else failed = true
            }
        }
    }
    val b = bmp
    when {
        b != null -> {
            // 关键修复：只 fillMaxWidth 不给宽高比时，Compose 高度按原图素折算 dp，
            // ContentScale.Fit 会把图缩进矮框里，图形推理图显得很小（iOS scaledToFit 无此问题）。
            // 公式图按行高 24dp；图形/资料大图按声明宽度放大到接近全宽，并锁定宽高比。
            val ratio = (b.width.toFloat() / b.height.coerceAtLeast(1)).coerceIn(0.2f, 8f)
            var zoom by remember(url) { mutableStateOf(false) }
            BoxWithConstraints(Modifier.fillMaxWidth()) {
                val desired = when {
                    formula -> (24f * ratio).dp
                    widthPx >= 240 || widthPx == 0 -> maxWidth
                    widthPx >= 141 -> (widthPx * 1.5f).dp
                    widthPx >= 61 -> (widthPx * 2.2f).dp
                    else -> maxOf((widthPx * 3f).dp, 96.dp)
                }
                val targetW = minOf(desired, maxWidth)
                // 高图（如选项单图）限高 360dp，避免一图占满屏；宽度随之按比例收
                val cappedW = minOf(targetW, (360f * ratio).dp)
                Image(b.asImageBitmap(), contentDescription = if (formula) null else "题目图片，点开可放大",
                    modifier = Modifier.width(cappedW).aspectRatio(ratio)
                        .clip(RoundedCornerShape(if (formula) 4.dp else 8.dp))
                        .background(Color.White)
                        .then(if (formula) Modifier else Modifier.clickable { zoom = true }),
                    contentScale = ContentScale.Fit)
            }
            if (zoom) {
                Dialog(onDismissRequest = { zoom = false }) {
                    var scale by remember { mutableFloatStateOf(1f) }
                    var offX by remember { mutableFloatStateOf(0f) }
                    var offY by remember { mutableFloatStateOf(0f) }
                    val state = rememberTransformableState { zoomChange, panChange, _ ->
                        scale = (scale * zoomChange).coerceIn(1f, 5f)
                        offX += panChange.x; offY += panChange.y
                    }
                    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                        .background(Color.White).padding(8.dp)) {
                        Image(b.asImageBitmap(), contentDescription = "题目图片放大",
                            modifier = Modifier.fillMaxWidth().aspectRatio(ratio)
                                .graphicsLayer(scaleX = scale, scaleY = scale,
                                    translationX = offX, translationY = offY)
                                .transformable(state),
                            contentScale = ContentScale.Fit)
                        Text("双指捏合放大 · 点空白处关闭", fontSize = 12.sp, color = Color.Gray,
                            modifier = Modifier.align(Alignment.CenterHorizontally)
                                .clickable { zoom = false }.padding(8.dp))
                    }
                }
            }
        }
        failed -> Row(verticalAlignment = Alignment.CenterVertically) {
            Text("[图片加载失败]", fontSize = 12.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
            Text("重试", fontSize = 13.sp, color = Teal, fontWeight = FontWeight.Bold,
                modifier = Modifier.clickable { attempt += 1 }.padding(horizontal = 8.dp, vertical = 4.dp))
        }
        else -> Box(Modifier.fillMaxWidth().height(40.dp), contentAlignment = Alignment.Center) {
            CircularProgressIndicator(Modifier.size(20.dp), color = Teal)
        }
    }
}

class NativeActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        applyUiVersion(getSharedPreferences("kaogong", Context.MODE_PRIVATE).getInt("uiVersion", 0))
        setContent {
            val dark = isSystemInDarkTheme()
            MaterialTheme(
                colorScheme = if (dark) darkColorScheme(primary = Teal) else lightColorScheme(primary = Teal)
            ) {
                Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
                    RootView()
                }
            }
        }
    }
}

sealed class Screen {
    data class Quiz(val catKey: String, val title: String, val count: Int = 10) : Screen()
    object Cats : Screen()
    object Tools : Screen()
    object Daily : Screen()
    object Custom : Screen()
    object Weak : Screen()
    object Recite : Screen()
    object Resources : Screen()
    object BiliPath : Screen()
    object ShenlunTutorial : Screen()
    data class ResourceDetail(val title: String, val body: String, val srcName: String, val srcUrl: String) : Screen()
    object Materials : Screen()
    object Ciyu : Screen()
    object Siyilu : Screen()
    data class Instant(val title: String, val questions: List<Question>, val removeWrong: Boolean) : Screen()
    data class EssayList(val cat: String, val entries: List<EssayEntry>) : Screen()
    data class EssayDetail(val entry: EssayEntry) : Screen()
    object WrongCats : Screen()
    data class WrongList(val cat: String) : Screen()
    data class WrongDetail(val item: WrongItem) : Screen()
    object Lessons : Screen()
    data class LessonDetail(val lesson: Lesson) : Screen()
    data class LessonQuiz(val lesson: Lesson) : Screen()
    object FavList : Screen()
    data class FavDetail(val item: FavItem) : Screen()
    object Shizheng : Screen()
    data class SzMonthDetail(val month: SzMonth) : Screen()
    data class SzQuiz(val questions: List<Question>, val redo: Boolean) : Screen()
    object MockList : Screen()
    data class MockExam(val mock: MockInfo?, val resume: Boolean) : Screen()
    object MockReview : Screen()
}

@Composable
fun RootView() {
    val ctx = LocalContext.current
    val store = remember { Store(ctx) }
    var tab by rememberSaveable { mutableIntStateOf(0) }
    var stack by remember { mutableStateOf<List<Screen>>(emptyList()) }
    var lastBackAt by remember { mutableLongStateOf(0L) }
    val current = stack.lastOrNull()
    fun pop() { stack = stack.dropLast(1) }
    fun push(sc: Screen) { if (stack.lastOrNull() != sc) stack = stack + sc }

    // 启动时拉一次云端进度（无 key/离线静默降级为本机进度）
    LaunchedEffect(Unit) {
        store.prefetch()
        delay(2000) // 先让首屏与分类索引跑完，云同步不抢启动带宽
        store.cloudPull()
    }
    // 返回层级：子页逐级退 → 非首页页签先回首页 → 首页双击返回才退出（防误触）
    BackHandler(enabled = stack.isNotEmpty()) { pop() }
    BackHandler(enabled = stack.isEmpty() && tab != 0) { tab = 0 }
    BackHandler(enabled = stack.isEmpty() && tab == 0) {
        val now = System.currentTimeMillis()
        if (now - lastBackAt < 2000) (ctx as? android.app.Activity)?.finish()
        else {
            lastBackAt = now
            Toast.makeText(ctx, "再按一次返回退出", Toast.LENGTH_SHORT).show()
        }
    }

    Scaffold(
        bottomBar = {
            if (current == null) {
                NavigationBar {
                    listOf("首页", "计划", "刷题", "申论", "我的").forEachIndexed { i, label ->
                        NavigationBarItem(
                            selected = tab == i,
                            onClick = { tab = i },
                            icon = { Text(listOf("家", "历", "题", "论", "我")[i], fontSize = 16.sp) },
                            label = { Text(label) }
                        )
                    }
                }
            }
        }
    ) { padding ->
        Box(Modifier.padding(padding)) {
            when (current) {
                is Screen.Quiz -> QuizView(current.catKey, current.title, current.count, store) { pop() }
                is Screen.Tools -> ToolsView(store, { push(it) }) { pop() }
                is Screen.Daily -> QuizView("__daily__", "每日一练", 10, store,
                    onFinish = { sc, t -> store.dailyDay = todayStr(); store.dailyScore = sc.toString() + "/" + t; store.checkinToday() }) { pop() }
                is Screen.Custom -> CustomQuizView(store, { k, t, n -> push(Screen.Quiz(k, t, n)) }) { pop() }
                is Screen.Weak -> WeakView(store, { k, t -> push(Screen.Quiz(k, t)) }) { pop() }
                is Screen.Recite -> ReciteView(store) { pop() }
                is Screen.BiliPath -> BiliPathView(store,
                    { k, t -> push(Screen.Quiz(k, t)) }) { pop() }
                is Screen.ShenlunTutorial -> ShenlunTutorialView { pop() }
                is Screen.Resources -> ResourcesView(store,
                    { push(Screen.ResourceDetail(it.title, it.body, it.srcName, it.srcUrl)) }) { pop() }
                is Screen.ResourceDetail -> ResourceDetailView(current.title, current.body,
                    current.srcName, current.srcUrl) { pop() }
                is Screen.Materials -> MaterialsView(store) { pop() }
                is Screen.Ciyu -> CiyuView(store) { pop() }
                is Screen.Siyilu -> SiyiluView(store) { pop() }
                is Screen.Instant -> InstantQuizView(current.title, current.questions, store,
                    moduleOf = { it.mod.ifEmpty { current.title } }, src = current.title,
                    recordMain = !current.removeWrong,
                    onAnswer = { _, q, ok ->
                        if (current.removeWrong && ok) {
                            store.wrong.firstOrNull { it.qid == q.id }?.let { store.removeWrong(it) }
                        }
                    }) { pop() }
                is Screen.Cats -> CategoryPageView(store, { k, t, n -> push(Screen.Quiz(k, t, n)) }) { pop() }
                is Screen.EssayList -> EssayListView(current.cat, current.entries,
                    { push(Screen.EssayDetail(it)) }) { pop() }
                is Screen.EssayDetail -> EssayDetailView(current.entry, store) { pop() }
                is Screen.WrongCats -> WrongCategoryView(store,
                    { push(Screen.WrongList(it)) }) { pop() }
                is Screen.WrongList -> WrongListView(current.cat, store,
                    { push(Screen.WrongDetail(it)) }) { pop() }
                is Screen.WrongDetail -> WrongDetailView(current.item, store, { pop() },
                    { k, t -> push(Screen.Quiz(k, t)) })
                is Screen.Lessons -> LessonListView(store,
                    { push(Screen.LessonDetail(it)) }) { pop() }
                is Screen.LessonDetail -> LessonDetailView(current.lesson, store,
                    { push(Screen.LessonQuiz(current.lesson)) },
                    { k, t, n -> push(Screen.Quiz(k, t, n)) }) { pop() }
                is Screen.LessonQuiz -> LessonQuizView(current.lesson, store) { pop() }
                is Screen.FavList -> FavListView(store,
                    { push(Screen.FavDetail(it)) }) { pop() }
                is Screen.FavDetail -> FavDetailView(current.item, store) { pop() }
                is Screen.Shizheng -> ShizhengView(store,
                    { push(Screen.SzMonthDetail(it)) },
                    { qs, redo -> push(Screen.SzQuiz(qs, redo)) }) { pop() }
                is Screen.SzMonthDetail -> SzMonthView(current.month) { pop() }
                is Screen.SzQuiz -> SzQuizView(current.questions, current.redo, store) { pop() }
                is Screen.MockList -> MockListView(store,
                    { push(Screen.MockExam(it, false)) },
                    { push(Screen.MockExam(null, true)) },
                    { push(Screen.MockReview) }) { pop() }
                is Screen.MockExam -> MockExamView(current.mock, current.resume, store,
                    { pop() }, { stack = stack.dropLast(1) + Screen.MockReview }) // 复盘返回回列表,不重开考试
                is Screen.MockReview -> MockReviewView(store) { pop() }
                else -> when (tab) {
                    0 -> HomeView(store, { push(Screen.Cats) },
                        { push(Screen.Lessons) }, { push(Screen.MockList) },
                        { push(Screen.Shizheng) }, { push(Screen.BiliPath) },
                        { push(Screen.ShenlunTutorial) })
                    1 -> PlanView(store, { push(Screen.BiliPath) }, { push(Screen.ShenlunTutorial) })
                    2 -> PracticeView(store, { k, t, n -> push(Screen.Quiz(k, t, n)) },
                        { push(Screen.Lessons) }, { push(Screen.MockList) },
                        { push(Screen.Shizheng) }, { push(Screen.Tools) })
                    3 -> EssayView(store) { cat, entries -> push(Screen.EssayList(cat, entries)) }
                    else -> MineView(store, { push(Screen.WrongCats) },
                        { push(Screen.FavList) })
                }
            }
        }
    }
}

@Composable
fun TopBar(title: String, onBack: (() -> Unit)? = null) {
    Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically) {
        if (onBack != null) {
            Text("‹ 返回", color = Teal, fontSize = 16.sp,
                modifier = Modifier.clickable { onBack() }.padding(8.dp))
        }
        Text(title, fontSize = 20.sp, fontWeight = FontWeight.Bold,
            modifier = Modifier.padding(start = if (onBack == null) 8.dp else 4.dp))
    }
}


// 计划落地(2026-12-17):100天逐日任务,数据同网页PLAN
data class PlanTask(val day:Int,val idx:Int,val type:String,val ref:String,val minutes:Int,val count:Int,val note:String){ val id get()="$day-$idx" }
val PLAN_TASK_RAW = """
1|0|lesson|L1|50|0|言语理解 · 逻辑填空 · 实词与成语；先教后练，掌握了才能进下一课，一次只讲一个概念
1|1|practice|言语理解|45|25|对应 L1，课后即练
1|2|review|成语|25|0|高频成语过一遍
2|0|lesson|L2|50|0|言语理解 · 片段阅读 · 主旨与意图；先教后练，掌握了才能进下一课，一次只讲一个概念
2|1|practice|言语理解|45|25|对应 L2，课后即练
2|2|review|错题本|25|0|复盘 L1 错题
3|0|lesson|L3|45|0|言语理解 · 语句排序与衔接；先教后练，掌握了才能进下一课，一次只讲一个概念
3|1|practice|言语理解|45|25|对应 L3，课后即练
3|2|review|语句衔接易错点|30|0|排序题的衔接标志过一遍
4|0|lesson|L4|50|0|判断推理 · 图形推理 · 构成、数量、位置与样式；弱项：一次只讲一个规律，做题先说规律再选
4|1|practice|图形推理|45|25|对应 L4，图形推理为主
4|2|review|图形推理基础口诀|25|0|构成、数量、位置、样式四类规律口诀
5|0|lesson|L5|50|0|判断推理 · 定义判断与类比推理；先教后练，掌握了才能进下一课，一次只讲一个概念
5|1|practice|判断推理|45|25|对应 L5，课后即练
5|2|review|定义判断易混点|25|0|定义判断关键词圈画法
6|0|lesson|L6|50|0|判断推理 · 逻辑判断 · 加强削弱与翻译推理；先教后练，掌握了才能进下一课，一次只讲一个概念
6|1|practice|判断推理|45|25|对应 L6，课后即练
6|2|review|错题本|25|0|复盘 L4–L5 错题
7|0|lesson|L7|50|0|数量关系 · 方程、比例与经济利润；先教后练，掌握了才能进下一课，一次只讲一个概念
7|1|practice|数量关系|40|20|对应 L7；每题带单位标签，验算总数
7|2|review|图形推理错题|30|0|L4 图形推理错题换新题重测（L4 后第 3 天）；不要一次答对就判过关
8|0|lesson|L8|50|0|数量关系 · 行程、工程与排列组合；先教后练，掌握了才能进下一课，一次只讲一个概念
8|1|practice|数量关系|40|20|对应 L8；每题带单位标签，验算总数
8|2|review|数量公式|30|0|行程、工程、排列组合公式过一遍
9|0|lesson|L9|50|0|资料分析 · 增长率与增长量；先教后练，掌握了才能进下一课，一次只讲一个概念
9|1|practice|资料分析|45|25|对应 L9，课后即练
9|2|review|增长率公式口诀|25|0|增长率与增长量公式口诀
10|0|rest|机动/休息|0|0|补漏/休息，欠的课今天补
11|0|lesson|L10|50|0|资料分析 · 比重、平均数与倍数；先教后练，掌握了才能进下一课，一次只讲一个概念
11|1|practice|资料分析|40|20|对应 L10，课后即练
11|2|review|数量错题|30|0|L7 方程比例错题换新题重测（L7 后第 4 天）；换新数字重做，带单位标签、验算总数
12|0|lesson|L11|45|0|常识判断 · 法律常识 · 宪法与民法；先教后练，掌握了才能进下一课，一次只讲一个概念
12|1|practice|常识判断|45|25|对应 L11，课后即练
12|2|review|数量错题|30|0|L8 行程工程排列组合错题换新题重测（L8 后第 4 天）；换新数字重做，带单位标签、验算总数
13|0|lesson|L12|45|0|常识判断 · 科技人文与河南；先教后练，掌握了才能进下一课，一次只讲一个概念
13|1|practice|常识判断|45|25|对应 L12，课后即练
13|2|review|科技人文易错点|30|0|科技人文高频易错点过一遍
14|0|lesson|L13|45|0|申论 · 归纳概括；先教后练，掌握了才能进下一课，一次只讲一个概念
14|1|practice|申论|45|2|归纳概括小题 2 道，对照参考要点自评
14|2|review|申论答题框架|30|0|归纳概括的答题框架与分条写法
15|0|lesson|L14|45|0|申论 · 对策与公文；先教后练，掌握了才能进下一课，一次只讲一个概念
15|1|practice|申论|45|2|对策与公文小题 2 道，对照参考要点自评
15|2|review|对策与公文格式|30|0|常见公文格式与对策写法
16|0|lesson|L15|45|0|言语理解 · 细节判断与标题选择；先教后练，掌握了才能进下一课，一次只讲一个概念
16|1|practice|言语理解|45|25|对应 L15，课后即练
16|2|review|细节判断易错点|30|0|细节判断的设错方式过一遍
17|0|review|错题本|60|0|前两周全部错题逐题过，做对一次不算过关，换新题再测一次
17|1|practice|图形推理|60|10|其中图形推理换新题 10 道，延迟重测
18|0|lesson|L16|50|0|判断推理 · 真假推理与朴素逻辑；先教后练，掌握了才能进下一课，一次只讲一个概念
18|1|practice|判断推理|45|25|对应 L16，课后即练
18|2|review|真假推理口诀|25|0|真假推理与朴素逻辑口诀
19|0|lesson|L17|50|0|数量关系 · 几何与概率；只抓高频常考题型，偏难怪题放弃
19|1|practice|数量关系|40|20|对应 L17；每题带单位标签，验算总数
19|2|review|几何与概率公式|30|0|几何与概率高频公式过一遍
20|0|lesson|L18|45|0|数量关系 · 浓度、年龄与周期问题；先教后练，掌握了才能进下一课，一次只讲一个概念
20|1|practice|数量关系|45|20|对应 L18；每题带单位标签，验算总数
20|2|review|浓度年龄周期易错点|30|0|三类题的易错点过一遍
21|0|lesson|L19|50|0|资料分析 · 综合分析与速算技巧；先教后练，掌握了才能进下一课，一次只讲一个概念
21|1|practice|资料分析|45|25|对应 L19，课后即练
21|2|review|速算技巧|25|0|资料分析速算技巧过一遍
22|0|lesson|L20|45|0|常识判断 · 政治理论、经济与地理；先教后练，掌握了才能进下一课，一次只讲一个概念
22|1|practice|常识判断|45|25|对应 L20，课后即练
22|2|review|数量错题|30|0|L17 几何与概率错题换新题重测（L17 后第 3 天）；换新数字重做，带单位标签、验算总数
23|0|lesson|L21|45|0|申论 · 综合分析；先教后练，掌握了才能进下一课，一次只讲一个概念
23|1|practice|申论|45|2|综合分析小题 2 道，对照参考要点自评
23|2|review|数量错题|30|0|L18 浓度年龄周期错题换新题重测（L18 后第 3 天）；换新数字重做，带单位标签、验算总数
24|0|rest|机动/休息|0|0|补漏/休息，欠的课今天补
25|0|lesson|L22|50|0|申论 · 文章写作；先教后练，掌握了才能进下一课，一次只讲一个概念
25|1|practice|申论|45|1|大作文提纲练习 1 篇，只写提纲加开头结尾
25|2|review|申论写作框架|25|0|大作文结构与分论点写法
26|0|review|错题本|60|0|全模块错题逐题过，薄弱模块标出来进 P2 专项
26|1|practice|资料分析|30|20|资料分析保持手感
26|2|review|公式|30|0|数量与资料分析高频公式过一遍
27|0|drill|D4|60|0|资料分析强化训练，做错的进错题本
27|1|practice|资料分析|30|20|资料分析保持手感
27|2|review|错题本|30|0|复盘本周错题
28|0|review|错题本|60|0|P1 全部错题复盘，写出 P1 薄弱点清单
28|1|practice|言语理解|30|20|言语理解保持手感
28|2|review|成语|30|0|高频成语与公式过一遍
29|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
29|1|review|错题本|45|0|P1 错题复盘
29|2|practice|言语理解|45|20|言语理解保持手感
30|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
30|1|drill|D4|60|0|资料分析强化训练
30|2|review|错题本|30|0|复盘本周错题
31|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
31|1|review|错题本|60|0|本周错题逐题过
31|2|review|本周薄弱点|30|0|写出本周最薄弱的一个模块，下周重点补
32|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
32|1|drill|D2|60|0|判断推理强化，图形推理构成与数量规律
32|2|review|图形错题|30|0|图形错题换新题重测
33|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
33|1|practice|图形推理|60|30|图形推理位置与样式规律，做题先说规律再选
33|2|review|图形错题|30|0|图形错题换新题重测
34|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
34|1|drill|D2|60|0|判断推理强化，图形推理数量规律
34|2|review|错题本|30|0|复盘本周错题
35|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
35|1|practice|图形推理|60|30|图形推理综合题，做题先说规律再选
35|2|review|图形错题|30|0|图形错题换新题重测
36|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
36|1|practice|图形推理|60|30|图形推理换新题综合测
36|2|review|错题本|30|0|图形专项错题总复盘
37|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
37|1|essay|essay-1|60|1|申论写作，对应写作任务 ES1 申论写作 · 归纳概括；限时写完后对照参考要点与范文思路自评打分
37|2|practice|图形推理|30|30|图形推理保持手感
38|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
38|1|review|错题本|60|0|本周错题逐题过
38|2|review|本周薄弱点|30|0|图形推理薄弱规律标出来，下周继续带练
39|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
39|1|drill|D3|60|0|数量关系强化，工程问题；每题带单位标签，验算总数
39|2|review|数量错题|30|0|数量错题换新题重测
40|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
40|1|practice|数量关系|60|30|行程问题；每题带单位标签，验算总数
40|2|review|数量公式|30|0|行程问题公式过一遍
41|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
41|1|drill|D3|60|0|数量关系强化，排列组合；每题带单位标签，验算总数
41|2|review|数量错题|30|0|数量错题换新题重测
42|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
42|1|practice|数量关系|60|30|概率问题，换新数字重做；每题带单位标签，验算总数
42|2|review|数量公式|30|0|概率公式过一遍
43|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
43|1|practice|数量关系|60|30|工程、行程、排列组合、概率轮换综合；偏难怪题放弃
43|2|review|数量错题|30|0|数量错题换新题重测
44|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
44|1|essay|essay-2|60|1|申论写作，对应写作任务 ES2 申论写作 · 贯彻执行（倡议书）；限时写完后对照参考要点与范文思路自评打分
44|2|practice|数量关系|30|30|数量高频考点保持手感，偏难怪题放弃
45|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
45|1|review|错题本|60|0|本周错题逐题过
45|2|review|本周薄弱点|30|0|数量关系薄弱考点标出来，下周继续带练
46|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
46|1|drill|D1|60|0|言语理解强化，逻辑填空为主
46|2|review|错题本|30|0|复盘本周错题
47|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
47|1|practice|言语理解|60|30|片段阅读与细节判断
47|2|review|成语|30|0|高频成语过一遍
48|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
48|1|drill|D2|60|0|判断推理强化，逻辑判断与定义判断
48|2|review|错题本|30|0|复盘本周错题
49|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
49|1|practice|图形推理|60|30|图形推理综合题，做题先说规律再选
49|2|review|图形错题|30|0|图形错题换新题重测
50|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
50|1|practice|言语理解|60|30|言语理解轮换综合
50|2|review|错题本|30|0|复盘本周错题
51|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
51|1|essay|essay-3|60|1|申论写作，对应写作任务 ES3 申论写作 · 综合分析；限时写完后对照参考要点与范文思路自评打分
51|2|practice|言语理解|30|30|言语理解保持手感
52|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
52|1|review|错题本|60|0|本周错题逐题过
52|2|review|本周薄弱点|30|0|言语与判断薄弱点标出来，下周继续带练
53|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
53|1|practice|常识判断|45|20|法律常识
53|2|review|时政|15|0|15 分钟碎片：当日时政要点
53|3|review|错题本|30|0|复盘本周错题
54|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
54|1|practice|常识判断|45|20|科技人文
54|2|review|时政|15|0|15 分钟碎片：当日时政要点
54|3|review|错题本|30|0|复盘本周错题
55|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
55|1|drill|D5|60|0|常识判断强化训练
55|2|review|时政|15|0|15 分钟碎片：当日时政要点
55|3|review|错题本|15|0|复盘本周错题
56|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
56|1|practice|常识判断|45|20|政治理论、经济、地理与河南
56|2|review|时政|15|0|15 分钟碎片：当日时政要点
56|3|review|错题本|30|0|复盘本周错题
57|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
57|1|drill|D7|60|0|常识判断强化训练（二）
57|2|review|时政|15|0|15 分钟碎片：当日时政要点
57|3|review|错题本|15|0|复盘本周错题
58|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
58|1|essay|essay-4|60|1|申论写作，对应写作任务 ES4 申论写作 · 大作文；限时写完后对照参考要点与范文思路自评打分
58|2|practice|常识判断|30|20|常识判断保持手感
59|0|rest|机动/休息|0|0|补漏/休息，欠的课今天补；顺带翻一遍错题本，不做新题
60|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
60|1|practice|言语理解|60|30|言语理解轮换综合
60|2|review|错题本|30|0|复盘本周错题
61|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
61|1|practice|图形推理|60|30|图形推理综合题，做题先说规律再选
61|2|review|图形错题|30|0|图形错题换新题重测
62|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
62|1|essay|essay-5|60|1|申论写作，对应写作任务 ES1 申论写作 · 归纳概括；限时写完后对照参考要点与范文思路自评打分
62|2|review|错题本|30|0|复盘本周错题
63|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
63|1|practice|数量关系|60|30|工程、行程、排列组合、概率高频考点；偏难怪题放弃
63|2|review|数量公式|30|0|数量高频公式过一遍
64|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
64|1|practice|常识判断|45|20|常识判断保持手感
64|2|review|时政|15|0|15 分钟碎片：当日时政要点
64|3|review|错题本|30|0|复盘本周错题，明天模考只带状态不带新负担
65|0|mock|mock-1|120|120|严格限时 120 分钟，模拟真实考场节奏；120 题 120 分钟
66|0|review|模考错题|60|0|mock-1 错题逐题过，归类到对应模块进错题本
66|1|practice|判断推理|60|30|错题重做与轮换模块刷题
67|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
67|1|practice|判断推理|60|30|定义判断与类比推理
67|2|review|错题本|30|0|复盘本周错题
68|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
68|1|practice|言语理解|60|30|逻辑填空与成语
68|2|review|成语|30|0|高频成语过一遍
69|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
69|1|essay|essay-6|60|1|申论写作，对应写作任务 ES2 申论写作 · 贯彻执行（倡议书）；限时写完后对照参考要点与范文思路自评打分
69|2|review|错题本|30|0|复盘本周错题
70|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
70|1|practice|数量关系|60|30|数量高频考点，换新数字重做；每题带单位标签，验算总数
70|2|review|数量错题|30|0|数量错题换新题重测
71|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
71|1|practice|常识判断|45|20|常识判断保持手感
71|2|review|时政|15|0|15 分钟碎片：当日时政要点
71|3|review|错题本|30|0|复盘本周错题，明天模考只带状态不带新负担
72|0|mock|mock-2|120|120|严格限时 120 分钟，模拟真实考场节奏；120 题 120 分钟
73|0|review|模考错题|60|0|mock-2 错题逐题过，归类到对应模块进错题本
73|1|practice|言语理解|60|30|错题重做与轮换模块刷题
74|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
74|1|practice|言语理解|60|30|片段阅读与细节判断
74|2|review|错题本|30|0|复盘本周错题
75|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
75|1|practice|图形推理|60|30|图形推理综合题，做题先说规律再选
75|2|review|图形错题|30|0|图形错题换新题重测
76|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
76|1|essay|essay-7|60|1|申论写作，对应写作任务 ES3 申论写作 · 综合分析；限时写完后对照参考要点与范文思路自评打分
76|2|review|错题本|30|0|复盘本周错题
77|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
77|1|practice|数量关系|60|30|工程与行程综合；每题带单位标签，验算总数
77|2|review|数量公式|30|0|数量高频公式过一遍
78|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
78|1|practice|常识判断|45|20|常识判断保持手感
78|2|review|时政|15|0|15 分钟碎片：当日时政要点
78|3|review|错题本|30|0|复盘本周错题，明天模考只带状态不带新负担
79|0|mock|mock-3|120|120|严格限时 120 分钟，模拟真实考场节奏；120 题 120 分钟
80|0|review|模考错题|60|0|mock-3 错题逐题过，归类到对应模块进错题本
80|1|practice|判断推理|60|30|错题重做与轮换模块刷题
81|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
81|1|practice|判断推理|60|30|逻辑判断：加强削弱与翻译推理
81|2|review|错题本|30|0|复盘本周错题
82|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
82|1|practice|言语理解|60|30|语句排序与细节判断
82|2|review|成语|30|0|高频成语过一遍
83|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
83|1|essay|essay-8|60|1|申论写作，对应写作任务 ES4 申论写作 · 大作文；限时写完后对照参考要点与范文思路自评打分
83|2|review|错题本|30|0|复盘本周错题
84|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
84|1|practice|数量关系|60|30|数量高频考点，换新数字重做；每题带单位标签，验算总数
84|2|review|数量错题|30|0|数量错题换新题重测
85|0|practice|资料分析|30|20|每天必做，20 道约 30 分钟
85|1|practice|常识判断|30|20|常识判断保持手感
85|2|review|时政|15|0|15 分钟碎片：当日时政要点
85|3|review|错题本|45|0|复盘本周错题，明天模考只带状态不带新负担
86|0|mock|mock-4|120|120|严格限时 120 分钟，模拟真实考场节奏；120 题 120 分钟
87|0|review|模考错题|60|0|mock-4 错题逐题过，归类到对应模块进错题本；写出 P3 薄弱点清单进 P4
87|1|practice|言语理解|60|30|错题重做与轮换模块刷题
88|0|review|错题本|45|0|错题本逐题过
88|1|practice|言语理解|45|20|考前保持手感，只做会做的题型
88|2|review|成语|30|0|高频成语过一遍
89|0|review|错题本|45|0|错题本逐题过
89|1|practice|判断推理|45|20|考前保持手感，只做会做的题型
89|2|review|图形高频规律|30|0|图形推理高频规律口诀过一遍
90|0|review|错题本|45|0|错题本逐题过
90|1|practice|资料分析|45|20|考前保持手感，只做会做的题型
90|2|review|资料分析公式|30|0|资料分析高频公式过一遍
91|0|review|错题本|45|0|错题本逐题过
91|1|practice|数量关系|45|20|考前保持手感，只做会做的题型
91|2|review|数量高频公式|30|0|工程、行程、排列组合、概率高频公式过一遍；偏难怪题放弃
92|0|review|错题本|45|0|错题本逐题过
92|1|practice|常识判断|45|20|常识判断保持手感
92|2|review|时政|30|0|时政冲刺：近一年时政要点过一遍
93|0|mock|mock-5|120|120|严格限时 120 分钟，模拟真实考场节奏；120 题 120 分钟
94|0|rest|机动/休息|0|0|补漏/休息，欠的课今天补；只翻错题本，不做新题
95|0|review|模考错题|60|0|mock-5 错题逐题过，归类到对应模块进错题本
95|1|practice|言语理解|30|20|言语理解保持手感
95|2|review|时政|30|0|时政冲刺：近一年时政要点过一遍
96|0|review|错题本|45|0|错题本逐题过
96|1|practice|判断推理|45|20|考前保持手感，只做会做的题型
96|2|review|成语|30|0|高频成语过一遍
97|0|mock|mock-6|120|120|严格限时 120 分钟，模拟真实考场节奏；120 题 120 分钟
98|0|review|模考错题|60|0|mock-6 错题逐题过，只看错因与对应公式，不再开新题
98|1|practice|资料分析|30|20|资料分析保持手感
98|2|review|时政|30|0|时政冲刺：近一年时政要点过一遍
99|0|review|错题本|30|0|只翻错题本，不做新题
99|1|review|时政与高频成语|30|0|时政要点与高频成语过一遍，早睡
100|0|rest|参加考试|0|0|预估日期，以官方公告为准；带好证件文具
""".trimIndent()
val PLAN_TASKS: List<PlanTask> = PLAN_TASK_RAW.lines().mapNotNull { line ->
    val f=line.split("|",limit=7); if(f.size!=7) null else PlanTask(f[0].toInt(),f[1].toInt(),f[2],f[3],f[4].toInt(),f[5].toInt(),f[6])
}
fun planTasks(day:Int)=PLAN_TASKS.filter{it.day==day}
fun planTaskLabel(t:PlanTask)=mapOf("lesson" to "学课","practice" to "刷题","drill" to "强化","mock" to "模考","essay" to "申论","review" to "复盘","rest" to "机动")[t.type] ?: t.type
fun planAcceptance(t:PlanTask):String = when(t.type){
    "lesson" -> if(t.ref in setOf("L6","L8","L10","L14","L15","L16","L17","L18","L19","L21","L22")) "验收：随堂测 ≥8/10 过关" else "验收：随堂测 ≥7/10 过关"
    "practice" -> if(t.ref=="申论") "验收：对照要点命中 ≥70%，漏点写进复盘" else "验收：正确率 ≥70%，错题进错题本"
    "essay" -> "验收：要点命中 ≥70%，再用批改看一遍"
    "mock" -> "验收：限时做完 + 错题逐题复盘"
    "drill" -> "验收：正确率 ≥70%，错题换新题重测"
    "review" -> "验收：能默写框架/口诀，错题重做对才算过"
    else -> "验收：休息调整，不硬赶进度"
}

@Composable
fun PlanTaskRow(t: PlanTask, store: Store) {
    var done by remember(store.planDoneVersion) { mutableStateOf(store.isPlanDone(t.id)) }
    Row(Modifier.fillMaxWidth().padding(vertical=4.dp), verticalAlignment=Alignment.Top) {
        Text(if(done) "✓" else "○", color=Teal, fontSize=20.sp, modifier=Modifier.clickable{ done=store.togglePlanDone(t.id) }.padding(end=10.dp))
        Column(Modifier.weight(1f)) {
            Text("${planTaskLabel(t)} · ${t.ref}" + (if(t.count>0) " · ${t.count}道" else "") + " · ${t.minutes}分钟", fontWeight=FontWeight.SemiBold, fontSize=14.sp)
            if(t.note.isNotEmpty()) Text(t.note, fontSize=12.sp, color=MaterialTheme.colorScheme.onSurfaceVariant)
            Text(planAcceptance(t), fontSize=12.sp, color=Teal)
        }
    }
}

@Composable
fun HomeView(store: Store, openCats: () -> Unit, openLessons: () -> Unit,
             openMock: () -> Unit, openShizheng: () -> Unit,
             openBili: () -> Unit = {}, openShenlun: () -> Unit = {}) {
    val day = remember { dayNumber() }
    val left = remember { daysToExam() }
    val todayPlan = remember(day) { PLAN.firstOrNull { it.first == day } }
    Column(Modifier.fillMaxSize()) {
        TopBar("考公100天冲刺")
        Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)) {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("Day $day / 100", fontSize = 34.sp, fontWeight = FontWeight.Bold)
                Text("距预计考试还有 $left 天 · 每天 2 小时",
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
                todayPlan?.let {
                    Text("今日：${it.second}", fontWeight = FontWeight.SemiBold, color = Teal)
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                StatCard("已做", "${store.doneCount} 题", Modifier.weight(1f))
                StatCard("正确率",
                    if (store.doneCount == 0) "—" else "${store.rightCount * 100 / store.doneCount}%",
                    Modifier.weight(1f))
                StatCard("错题", "${store.wrong.size} 道", Modifier.weight(1f))
            }
            Button(onClick = { store.checkinToday() }, enabled = !store.checkedToday,
                modifier = Modifier.fillMaxWidth().height(52.dp),
                shape = RoundedCornerShape(12.dp),
                colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                Text(if (store.checkedToday) "今日已打卡 ✓" else "今日打卡", fontSize = 16.sp)
            }
            Text("今日三件事", fontWeight = FontWeight.Bold, fontSize = 17.sp)
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                .background(MaterialTheme.colorScheme.surfaceVariant).padding(16.dp)) {
                planTasks(day).forEach { PlanTaskRow(it, store) }
            }
            Text("视频与申论", fontWeight = FontWeight.Bold, fontSize = 17.sp)
            EntryRow("视", "B站精选视频学习路径", "24 条外链，按阶段看完练题") { openBili() }
            EntryRow("申", "申论弱项教程", "8 节：诊断/概括/分析/对策/公文/作文") { openShenlun() }
            Text("学习入口", fontWeight = FontWeight.Bold, fontSize = 17.sp)
            EntryRow("课", "22 课讲解 + 随堂测",
                "已过关 ${store.lessonPassed.size}/22 课 · 先教再考") { openLessons() }
            EntryRow("考", "模拟考试", "6 套完整卷 · 120 题 120 分钟" +
                (store.mockHistory.lastOrNull()?.let { " · 最近 ${it.score} 分" } ?: "")) { openMock() }
            EntryRow("政", "每月时政", "2026 年条目 + 刷题 · 云端更新") { openShizheng() }
            Text("行测刷题", fontWeight = FontWeight.Bold, fontSize = 17.sp)
            EntryRow("类", "行测分类刷题", "政治理论 / 常识 / 言语 / 数量 / 判断 / 资料 · 大类下小类") { openCats() }
            Text("题库 39,276 道 · 申论 3,562 道 · 同步状态：${store.syncStatus} · 数据首次按需下载后离线可用",
                fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
fun EntryRow(icon: String, title: String, sub: String, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
        .background(MaterialTheme.colorScheme.surfaceVariant)
        .clickable { onClick() }.padding(16.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Text(icon, color = Teal, fontWeight = FontWeight.Bold, fontSize = 18.sp,
            modifier = Modifier.width(32.dp))
        Column(Modifier.weight(1f)) {
            Text(title, fontSize = 16.sp)
            Text(sub, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        Text("›", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 20.sp)
    }
}

@Composable
fun StatCard(title: String, value: String, modifier: Modifier = Modifier) {
    Column(modifier.clip(RoundedCornerShape(12.dp))
        .background(MaterialTheme.colorScheme.surfaceVariant)
        .padding(vertical = 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, fontSize = 19.sp, fontWeight = FontWeight.Bold)
        Text(title, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
fun ModuleRow(m: ModuleInfo, store: Store, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
        .background(MaterialTheme.colorScheme.surfaceVariant)
        .clickable { onClick() }.padding(16.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Text(m.icon, color = Teal, fontWeight = FontWeight.Bold, fontSize = 18.sp,
            modifier = Modifier.width(32.dp))
        Column(Modifier.weight(1f)) {
            Text(m.name, fontSize = 16.sp)
            Text("${m.count} 道" + if (m.chunks.any { store.cached(it) }) " · 已下载可离线" else "",
                fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        Text("›", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 20.sp)
    }
}

@Composable
fun PlanView(store: Store, openBili: () -> Unit = {}, openShenlun: () -> Unit = {}) {
    val today = remember { dayNumber() }
    var openDay by rememberSaveable { mutableIntStateOf(today) }
    Column(Modifier.fillMaxSize()) {
        TopBar("100天计划")
        LazyColumn(Modifier.padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            item {
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(Teal.copy(alpha = 0.12f)).padding(16.dp)) {
                    Text("今天 · Day $today 三件事", fontWeight = FontWeight.Bold, fontSize = 16.sp)
                    planTasks(today).forEach { PlanTaskRow(it, store) }
                    Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                        Text("B站精选视频 ›", color = Teal, modifier = Modifier.clickable { openBili() }.padding(vertical = 6.dp))
                        Text("申论弱项教程 ›", color = Teal, modifier = Modifier.clickable { openShenlun() }.padding(vertical = 6.dp))
                    }
                }
            }
            items(PLAN) { (day, title) ->
                val isToday = day == today
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp))
                    .background(if (isToday) Teal.copy(alpha = 0.12f)
                                else MaterialTheme.colorScheme.surfaceVariant)
                    .padding(12.dp)) {
                    Row(Modifier.fillMaxWidth().clickable { openDay = if (openDay == day) 0 else day },
                        verticalAlignment = Alignment.CenterVertically) {
                        Text("Day $day", fontSize = 12.sp, fontWeight = FontWeight.Bold,
                            color = if (isToday) Color.White else Teal,
                            modifier = Modifier.clip(RoundedCornerShape(8.dp))
                                .background(if (isToday) Teal else Teal.copy(alpha = 0.12f))
                                .padding(horizontal = 8.dp, vertical = 4.dp))
                        Spacer(Modifier.width(10.dp))
                        Text(title, fontSize = 14.sp, modifier = Modifier.weight(1f))
                        Text(if (openDay == day) "收起" else "任务/验收", fontSize = 12.sp, color = Teal)
                    }
                    if (openDay == day) {
                        Spacer(Modifier.height(8.dp))
                        planTasks(day).forEach { PlanTaskRow(it, store) }
                    }
                }
            }
            item { Spacer(Modifier.height(16.dp)) }
        }
    }
}

@Composable
fun PracticeView(store: Store, openQuiz: (String, String, Int) -> Unit, openLessons: () -> Unit,
                 openMock: () -> Unit, openShizheng: () -> Unit, openTools: () -> Unit = {}) {
    Column(Modifier.fillMaxSize()) {
        TopBar("刷题")
        Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            EntryRow("具", "学习工具", "每日一练 / 组卷 / 背题 / 资料库 / 成语") { openTools() }
            Text("行测分类", fontWeight = FontWeight.Bold, fontSize = 17.sp,
                modifier = Modifier.padding(top = 6.dp))
            CategoryListView(store, openQuiz)
            Text("点大类 → 小类选练法：入门 5 题 / 标准 10 题 / 冲刺 20 题，答错自动进错题本", fontSize = 12.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
fun CategoryPageView(store: Store, openQuiz: (String, String, Int) -> Unit, onBack: () -> Unit) {
    Column(Modifier.fillMaxSize()) {
        TopBar("行测分类", onBack)
        Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            CategoryListView(store, openQuiz)
        }
    }
}

// 粉笔式三层：大类 → 小类 → 练法（入门5/标准10/冲刺20）。
// 默认全收起、一次只展开一个大类、一个小类，界面不乱；
// 展开态用 rememberSaveable，刷完一组返回时还停在原来的位置
@Composable
fun CategoryListView(store: Store, openQuiz: (String, String, Int) -> Unit) {
    var openId by rememberSaveable { mutableStateOf("") }
    var openSub by rememberSaveable { mutableStateOf("") }
    // 已做数一次算好，避免每次重组逐行扫 doneByMod
    val doneByCat = remember(store.doneVersion) {
        FENBI_CATS.associate { it.name to store.doneOfCat(it.name) }
    }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        FENBI_CATS.forEach { cat ->
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
                .background(MaterialTheme.colorScheme.surfaceVariant)) {
                Row(Modifier.fillMaxWidth()
                    .clickable {
                        val next = if (openId == cat.id) "" else cat.id
                        if (next != openId) openSub = ""
                        openId = next
                    }
                    .padding(horizontal = 14.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Text(cat.icon, color = Color.White, fontWeight = FontWeight.Bold,
                        fontSize = 15.sp, modifier = Modifier.size(32.dp)
                            .clip(RoundedCornerShape(9.dp)).background(Teal)
                            .padding(top = 6.dp),
                        textAlign = androidx.compose.ui.text.style.TextAlign.Center)
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text(cat.name, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                        Text("${doneByCat[cat.name] ?: 0}/${cat.count} 道${store.accText(doneByCat[cat.name] ?: 0, store.rightOfCat(cat.name))}", fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    if ((doneByCat[cat.name] ?: 0) > 0) LinearProgressIndicator(
                        progress = { (doneByCat[cat.name] ?: 0).toFloat() / cat.count.coerceAtLeast(1) },
                        modifier = Modifier.width(90.dp), color = Teal)
                    Text(if (openId == cat.id) "⌃" else "⌄",
                        color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 18.sp)
                }
                if (openId == cat.id) {
                    // 「全部」不走练法层，保持直接 10 题
                    SubCatRow("全部", doneByCat[cat.name] ?: 0, cat.count, true, store.rightOfCat(cat.name), store) {
                        openQuiz(cat.name, cat.name, 10)
                    }
                    cat.subs.forEach { sub ->
                        val key = cat.name + "/" + sub.name
                        val done = store.doneOf(key)
                        val right = store.rightOf(key)
                        val expanded = openSub == key
                        SubCatRow(sub.name, done, sub.count, false, right, store, expanded) {
                            openSub = if (expanded) "" else key
                        }
                        if (expanded) {
                            // 第三层·练法：按本小类已做/正确率给一句建议并高亮推荐档
                            val acc = if (done > 0) right * 100 / done else -1
                            val recCount = when {
                                done == 0 -> 5
                                acc < 60 -> 5
                                acc >= 80 -> 20
                                else -> 10
                            }
                            val advice = when {
                                done == 0 -> "还没做过这一类，建议先入门 5 题摸清手感。"
                                acc < 60 -> "正确率 $acc%（低于 60%），建议回看对应课程，再做入门 5 题。"
                                acc >= 80 -> "正确率 $acc%，状态不错，建议冲刺 20 题拉强度。"
                                else -> "正确率 $acc%，建议标准 10 题稳步巩固。"
                            }
                            Column(Modifier.fillMaxWidth()
                                .padding(start = 58.dp, end = 14.dp, top = 2.dp, bottom = 12.dp),
                                verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                Text(advice, fontSize = 12.sp, color = Teal)
                                Row(Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    PracticeModeButton("入门·5题", recCount == 5) {
                                        openQuiz(key, "${sub.name} · 入门5题", 5)
                                    }
                                    PracticeModeButton("标准·10题", recCount == 10) {
                                        openQuiz(key, "${sub.name} · 标准10题", 10)
                                    }
                                    PracticeModeButton("冲刺·20题", recCount == 20) {
                                        openQuiz(key, "${sub.name} · 冲刺20题", 20)
                                    }
                                }
                            }
                        }
                    }
                    Spacer(Modifier.height(6.dp))
                }
            }
        }
    }
}

@Composable
fun RowScope.PracticeModeButton(label: String, recommended: Boolean, onClick: () -> Unit) {
    if (recommended) {
        Button(onClick = onClick, modifier = Modifier.weight(1f).height(42.dp),
            shape = RoundedCornerShape(10.dp),
            colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
            Text(label, fontSize = 13.sp)
        }
    } else {
        OutlinedButton(onClick = onClick, modifier = Modifier.weight(1f).height(42.dp),
            shape = RoundedCornerShape(10.dp)) {
            Text(label, fontSize = 13.sp)
        }
    }
}

@Composable
fun SubCatRow(name: String, done: Int, count: Int, bold: Boolean, right: Int = 0, store: Store? = null,
              expanded: Boolean = false, onClick: () -> Unit) {
    Column(Modifier.fillMaxWidth().clickable { onClick() }
        .padding(start = 58.dp, end = 14.dp, top = 10.dp, bottom = 10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(name, fontSize = 15.sp, modifier = Modifier.weight(1f),
                fontWeight = if (bold) FontWeight.Bold else FontWeight.Normal)
            Text("$done/$count${store?.accText(done, right) ?: ""}", fontSize = 12.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
            Text(if (expanded) "  ⌃" else "  ›",
                color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 16.sp)
        }
        if (done > 0) LinearProgressIndicator(progress = { done.toFloat() / count.coerceAtLeast(1) },
            modifier = Modifier.fillMaxWidth().padding(top = 4.dp), color = Teal)
    }
}

@Composable
fun QuizView(catKey: String, title: String, count: Int = 10, store: Store,
             onFinish: (Int, Int) -> Unit = { _, _ -> }, onBack: () -> Unit) {
    var questions by remember { mutableStateOf<List<Question>>(emptyList()) }
    var idx by remember { mutableIntStateOf(0) }
    var picked by remember { mutableStateOf<Int?>(null) }
    var score by remember { mutableIntStateOf(0) }
    var loading by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }
    var finished by remember { mutableStateOf(false) }
    var startAt by remember { mutableLongStateOf(System.currentTimeMillis()) }
    var times by remember { mutableStateOf<List<Int>>(emptyList()) }
    var reportedFinish by remember { mutableStateOf(false) }
    var showExitConfirm by remember { mutableStateOf(false) }
    var showExplain by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val scrollState = rememberScrollState()
    fun requestBack() {
        if (!loading && !finished && questions.isNotEmpty() && (idx > 0 || picked != null))
            showExitConfirm = true
        else onBack()
    }
    BackHandler { requestBack() }
    LaunchedEffect(idx) { scrollState.scrollTo(0) }

    fun load() {
        loading = true; error = null; finished = false; idx = 0; score = 0; picked = null
        times = emptyList(); reportedFinish = false; startAt = System.currentTimeMillis()
        scope.launch {
            try {
                val index = store.fenbiIndex()
                val byChunk = mutableMapOf<String, MutableSet<Int>>()
                for ((key, chunks) in index) {
                    if (catKey == "__daily__" || key == catKey || key.startsWith(catKey + "/")) {
                        for ((chunk, ids) in chunks) {
                            byChunk.getOrPut(chunk) { mutableSetOf() }.addAll(ids)
                        }
                    }
                }
                if (byChunk.isEmpty()) throw Exception("分类索引为空，请重试")
                // 抽题顺序：已缓存分片优先（免下载、离线即刷，组内随机保多样性）；
                // 未缓存的按该分类题密度排序（密度高的一片就够一组，少下载），
                // 前三片内随机，避免永远下同一片
                val cachedChunks = byChunk.keys.filter { store.cached(it) }.shuffled()
                val freshSorted = byChunk.keys.filter { it !in cachedChunks }
                    .sortedByDescending { byChunk[it]?.size ?: 0 }
                val freshChunks = freshSorted.take(3).shuffled() + freshSorted.drop(3)
                val pool = mutableListOf<Question>()
                var tried = 0
                for (chunk in cachedChunks + freshChunks) {
                    if (pool.size >= count || tried >= maxOf(4, count / 5)) break
                    tried += 1
                    pool += store.chunkQuestions(chunk, byChunk[chunk] ?: emptySet(),
                        limit = count * 4)
                }
                val picked10 = pool.shuffled().take(count)
                if (picked10.isEmpty()) throw Exception("该分类暂无可用题目，请重试")
                questions = picked10; loading = false
                store.preload(byChunk.keys.filter { !store.cached(it) }.take(2)) // 预加载下一组分片
            } catch (e: Exception) {
                error = e.message ?: "加载失败"; loading = false
            }
        }
    }
    LaunchedEffect(catKey) { if (questions.isEmpty()) load() }

    Column(Modifier.fillMaxSize()) {
        TopBar(title) { requestBack() }
        if (showExitConfirm) {
            AlertDialog(
                onDismissRequest = { showExitConfirm = false },
                title = { Text("退出本组？") },
                text = { Text("已答 ${idx + if (picked != null) 1 else 0}/${questions.size} 题，退出后本组进度不保留（已答题的记录与错题已保存）。") },
                confirmButton = {
                    TextButton(onClick = { showExitConfirm = false; onBack() }) {
                        Text("退出", color = Teal)
                    }
                },
                dismissButton = {
                    TextButton(onClick = { showExitConfirm = false }) { Text("继续答题") }
                })
        }
        Column(Modifier.verticalScroll(scrollState).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)) {
            when {
                loading -> Column(Modifier.fillMaxWidth().padding(top = 80.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    CircularProgressIndicator(color = Teal)
                    Text("正在抽题…首次需联网下载，之后离线",
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                error != null -> {
                    Text("加载失败：$error", color = MaterialTheme.colorScheme.error)
                    Button(onClick = { load() },
                        colors = ButtonDefaults.buttonColors(containerColor = Teal)) { Text("重试") }
                }
                finished -> Column(Modifier.fillMaxWidth().padding(top = 60.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(16.dp)) {
                    Text("本组完成", fontSize = 24.sp, fontWeight = FontWeight.Bold)
                    Text("$score / ${questions.size}", fontSize = 36.sp,
                        fontWeight = FontWeight.Bold, color = Teal)
                    Text("练后小报告：正确率 ${if (questions.isEmpty()) 0 else score * 100 / questions.size}% · " +
                        "总用时 ${times.sum()} 秒 · 平均 ${if (times.isEmpty()) 0 else times.sum() / times.size} 秒/题 · " +
                        "错题 ${questions.size - score} 道已进错题本",
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Button(onClick = { load() }, Modifier.fillMaxWidth().height(52.dp),
                        shape = RoundedCornerShape(12.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                        Text("再来一组", fontSize = 16.sp)
                    }
                }
                idx < questions.size -> {
                    val q = questions[idx]
                    Row(Modifier.fillMaxWidth()) {
                        Text("${if (catKey == "__daily__") "每日一练" else catKey} · ${idx + 1}/${questions.size}", fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.weight(1f))
                        Text("已对 $score", fontSize = 12.sp, color = Teal)
                        Text(if (store.autoNext) " 答对自动下一题·开" else " 答对自动下一题·关", fontSize = 11.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.clickable { store.updateAutoNext(!store.autoNext) }.padding(4.dp))
                    }
                    LinearProgressIndicator(
                        progress = { (idx + if (picked == null) 0 else 1).toFloat() / questions.size },
                        modifier = Modifier.fillMaxWidth(), color = Teal)
                    if (q.d.isNotEmpty()) {
                        Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                            .background(MaterialTheme.colorScheme.surfaceVariant).padding(16.dp),
                            verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text("材料", fontWeight = FontWeight.Bold, color = Teal)
                            RichText(q.d, 15)
                        }
                    }
                    RichText(q.s)
                    q.o.forEachIndexed { i, opt ->
                        val p = picked
                        val bg = when {
                            p == null -> MaterialTheme.colorScheme.surfaceVariant
                            i == q.a -> Color(0xFF2E7D32).copy(alpha = 0.20f)
                            i == p -> Color(0xFFC62828).copy(alpha = 0.20f)
                            else -> MaterialTheme.colorScheme.surfaceVariant
                        }
                        Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                            .background(bg)
                            .clickable(enabled = p == null) {
                                picked = i
                                val ok = i == q.a
                                if (ok) score += 1
                                times = times + maxOf(1, ((System.currentTimeMillis() - startAt) / 1000).toInt())
                                val modName = if (catKey == "__daily__") "每日一练" else catKey
                                store.record(modName, q, ok, i, modName + "练习")
                                if (ok && store.autoNext) { val at = idx; scope.launch { delay(700)
                                    if (idx == at && picked != null && store.autoNext) { picked = null; showExplain = false; startAt = System.currentTimeMillis()
                                        if (idx + 1 >= questions.size) { finished = true
                                            if (!reportedFinish) { reportedFinish = true; onFinish(score, questions.size) } }
                                        else idx += 1 } } }
                            }.padding(16.dp)) {
                            Text("ABCDEFGH"[i.coerceIn(0, 7)].toString(),
                                fontWeight = FontWeight.Bold, modifier = Modifier.width(28.dp))
                            Box(Modifier.weight(1f)) { RichText(opt) }
                            if (p != null) {
                                if (i == q.a) Text("✓", color = Color(0xFF2E7D32),
                                    fontWeight = FontWeight.Bold, fontSize = 18.sp)
                                else if (i == p) Text("✕", color = Color(0xFFC62828),
                                    fontWeight = FontWeight.Bold, fontSize = 18.sp)
                            }
                        }
                    }
                    if (picked == null) {
                        Text("题目有误，标记并跳过", fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.clickable {
                                store.markBad(q.id)
                                if (idx + 1 >= questions.size) {
                                    finished = true
                                    if (!reportedFinish) { reportedFinish = true; onFinish(score, questions.size) }
                                } else { idx += 1; startAt = System.currentTimeMillis() }
                            }.padding(6.dp))
                    }
                    if (picked != null) {
                        if (q.w.isNotEmpty()) {
                            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                                .background(MaterialTheme.colorScheme.surfaceVariant).padding(16.dp),
                                verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                Text(if (showExplain) "解析 ⌃" else "解析（点开看）⌄", fontWeight = FontWeight.Bold, color = Teal,
                                    modifier = Modifier.clickable { showExplain = !showExplain }.padding(4.dp))
                                if (showExplain) RichText(q.w, 15)
                            }
                        }
                        FavNoteBar(store, if (catKey == "__daily__") "每日一练" else catKey, q, title + "练习")
                        Button(onClick = {
                            picked = null; showExplain = false
                            startAt = System.currentTimeMillis()
                            if (idx + 1 >= questions.size) {
                                finished = true
                                if (!reportedFinish) { reportedFinish = true; onFinish(score, questions.size) }
                            } else idx += 1
                        }, Modifier.fillMaxWidth().height(52.dp),
                            shape = RoundedCornerShape(12.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                            Text(if (idx + 1 >= questions.size) "看结果" else "下一题", fontSize = 16.sp)
                        }
                    }
                }
            }
            Spacer(Modifier.height(24.dp))
        }
    }
}


// ---- 学习工具（补齐网页版）----
data class ResourceEntry(val title: String, val sub: String, val body: String,
                         val srcName: String, val srcUrl: String)

@Composable
fun TargetExportRow(store: Store) {
    val ctx = LocalContext.current
    var xz by remember { mutableIntStateOf(store.targetXz) }
    var sl by remember { mutableIntStateOf(store.targetSl) }
    var hint by remember { mutableStateOf("") }
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
        .background(MaterialTheme.colorScheme.surfaceVariant).padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("目标分与数据", fontWeight = FontWeight.Bold)
        var uiV by remember { mutableIntStateOf(
            ctx.getSharedPreferences("kaogong", Context.MODE_PRIVATE).getInt("uiVersion", 0)) }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            listOf("A 清爽青", "B 粉笔蓝", "C 专注墨").forEachIndexed { i, label ->
                Text(label, fontSize = 13.sp,
                    color = if (uiV == i) Color.White else Teal,
                    modifier = Modifier.clip(RoundedCornerShape(8.dp))
                        .background(if (uiV == i) Teal else Teal.copy(alpha = 0.12f))
                        .clickable { uiV = i; applyUiVersion(i)
                            ctx.getSharedPreferences("kaogong", Context.MODE_PRIVATE)
                                .edit().putInt("uiVersion", i).apply() }
                        .padding(horizontal = 10.dp, vertical = 6.dp))
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("行测目标 $xz", modifier = Modifier.weight(1f))
            Text("－", modifier = Modifier.clickable {
                xz = (xz - 1).coerceAtLeast(0); store.targetXz = xz }.padding(8.dp))
            Text("＋", modifier = Modifier.clickable {
                xz = (xz + 1).coerceAtMost(100); store.targetXz = xz }.padding(8.dp))
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("申论目标 $sl", modifier = Modifier.weight(1f))
            Text("－", modifier = Modifier.clickable {
                sl = (sl - 1).coerceAtLeast(0); store.targetSl = sl }.padding(8.dp))
            Text("＋", modifier = Modifier.clickable {
                sl = (sl + 1).coerceAtMost(100); store.targetSl = sl }.padding(8.dp))
        }
        Text("导出进度摘要（复制）", color = Teal, modifier = Modifier.clickable {
            val text = "考公100进度 已做${store.doneCount}题 正确${store.rightCount} " +
                "错题${store.wrong.size} 收藏${store.favs.size} 打卡${store.checkins.size}天 " +
                "过关${store.lessonPassed.size}/22 模考${store.mockHistory.size}次 目标行测$xz/申论$sl"
            val cm = ctx.getSystemService(Context.CLIPBOARD_SERVICE)
                as android.content.ClipboardManager
            cm.setPrimaryClip(android.content.ClipData.newPlainText("kaogong", text))
            hint = "已复制，可粘贴保存或分享。"
        }.padding(vertical = 4.dp))
        if (hint.isNotEmpty()) Text(hint, fontSize = 12.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
fun ToolsView(store: Store, push: (Screen) -> Unit, onBack: () -> Unit) {
    val scope = rememberCoroutineScope()
    var offlineHint by remember { mutableStateOf("") }
    Column(Modifier.fillMaxSize()) {
        TopBar("学习工具", onBack)
        Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text("练", fontWeight = FontWeight.Bold, fontSize = 17.sp)
            EntryRow("日", "每日一练",
                if (store.dailyDay == todayStr()) "今日已做 ${store.dailyScore}"
                else "10 道混合题，做完算打卡") { push(Screen.Daily) }
            EntryRow("卷", "自定义组卷", "自选大类与题量成卷") { push(Screen.Custom) }
            EntryRow("弱", "弱项诊断与练习", "按错题数排序，点大类直接练") { push(Screen.Weak) }
            EntryRow("复", "遗忘复习 · 错题重练",
                "${store.wrong.size} 道，答对移出错题本") {
                push(Screen.Instant("遗忘复习 · 错题重练",
                    store.wrong.take(20).map {
                        Question(it.qid, it.stem, it.options, it.answer, it.explain, it.material, it.module)
                    }, true))
            }
            EntryRow("背", "背题模式", "错题+收藏，先想再看答案，不计成绩") { push(Screen.Recite) }
            EntryRow("藏", "收藏重练", "${store.favs.size} 道") {
                push(Screen.Instant("收藏重练",
                    store.favs.take(20).map {
                        Question(it.qid, it.stem, it.options, it.answer, it.explain, it.material, it.module)
                    }, false))
            }
            Text("资料", fontWeight = FontWeight.Bold, fontSize = 17.sp)
            EntryRow("视", "B站精选视频学习路径", "24 条外链，按阶段看完练题") { push(Screen.BiliPath) }
            EntryRow("申", "申论弱项教程", "8 节：诊断/概括/分析/对策/公文/作文") { push(Screen.ShenlunTutorial) }
            EntryRow("库", "资料库", "40 条方法资料") { push(Screen.Resources) }
            EntryRow("素", "申论素材库", "40 条金句素材，按主题筛") { push(Screen.Materials) }
            EntryRow("词", "成语词语手册", "高频成语实词，释义例句辨析") { push(Screen.Ciyu) }
            EntryRow("思", "解题思路库", "200 条精华思路与易错点") { push(Screen.Siyilu) }
            Text("离线", fontWeight = FontWeight.Bold, fontSize = 17.sp)
            EntryRow("下", "下载离线索引", "分类/资料/素材/成语，题库分片刷到哪下到哪") {
                scope.launch {
                    var ok = 0
                    for (f in listOf("fenbi-categories.json", "ziliaoku.json", "bilibili-path.json",
                                     "essay-materials.json", "ciyu.json")) {
                        try { store.fetchData(f); ok += 1 } catch (e: Exception) { }
                    }
                    offlineHint = "已缓存 $ok/5 个索引，之后离线可用。"
                }
            }
            if (offlineHint.isNotEmpty()) Text(offlineHint, fontSize = 12.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
fun CustomQuizView(store: Store, openQuiz: (String, String, Int) -> Unit, onBack: () -> Unit) {
    var cat by remember { mutableStateOf("政治理论") }
    var n by remember { mutableIntStateOf(20) }
    Column(Modifier.fillMaxSize()) {
        TopBar("自定义组卷", onBack)
        Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text("选大类", fontWeight = FontWeight.Bold, fontSize = 17.sp)
            FENBI_CATS.forEach { c ->
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant)
                    .clickable { cat = c.name }.padding(14.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Text(c.name, modifier = Modifier.weight(1f))
                    if (cat == c.name) Text("✓", color = Teal, fontWeight = FontWeight.Bold)
                }
            }
            Text("题量", fontWeight = FontWeight.Bold, fontSize = 17.sp)
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                listOf(10, 20, 30).forEach { v ->
                    Text("$v 题", color = if (n == v) Color.White else Teal,
                        modifier = Modifier.clip(RoundedCornerShape(16.dp))
                            .background(if (n == v) Teal
                                        else MaterialTheme.colorScheme.surfaceVariant)
                            .clickable { n = v }.padding(horizontal = 16.dp, vertical = 8.dp))
                }
            }
            Button(onClick = { openQuiz(cat, "自定义组卷 · $cat", n) },
                Modifier.fillMaxWidth().height(52.dp), shape = RoundedCornerShape(12.dp),
                colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                Text("开始组卷（$cat · $n 题）", fontSize = 16.sp)
            }
        }
    }
}

@Composable
fun WeakView(store: Store, openQuiz: (String, String) -> Unit, onBack: () -> Unit) {
    val rows = FENBI_CATS.map { c ->
        val wrong = store.wrong.count { it.module == c.name || it.module.startsWith(c.name + "/") }
        Triple(c.name, store.doneOfCat(c.name), wrong)
    }.sortedByDescending { it.third }
    Column(Modifier.fillMaxSize()) {
        TopBar("弱项诊断", onBack)
        Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text("按错题数排序，点大类直接练", fontSize = 13.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
            rows.forEach { (name, done, wrong) ->
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant)
                    .clickable { openQuiz(name, "弱项练习 · $name") }.padding(14.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(name, fontSize = 16.sp)
                        Text("已做 $done 题", fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Text("错题 $wrong", color = if (wrong > 0) Color(0xFFC62828)
                        else MaterialTheme.colorScheme.onSurfaceVariant)
                    Text("  ›", fontSize = 18.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            if (store.wrong.isEmpty()) Text("暂无错题数据，先去分类刷题，弱项会自动排出来。",
                fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
fun ReciteView(store: Store, onBack: () -> Unit) {
    val pool = remember {
        store.wrong.map { Question(it.qid, it.stem, it.options, it.answer, it.explain, it.material, it.module) } +
        store.favs.map { Question(it.qid, it.stem, it.options, it.answer, it.explain, it.material, it.module) }
    }
    var idx by remember { mutableIntStateOf(0) }
    var revealed by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize()) {
        TopBar("背题模式", onBack)
        Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)) {
            if (pool.isEmpty()) {
                Text("暂无错题或收藏，先刷题积累再来背。",
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(top = 60.dp))
            } else {
                val q = pool[idx.coerceAtMost(pool.size - 1)]
                Text("${idx.coerceAtMost(pool.size - 1) + 1}/${pool.size} · ${q.mod}",
                    fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                if (q.d.isNotEmpty()) RichText(q.d, 15)
                RichText(q.s)
                q.o.forEachIndexed { i, opt ->
                    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                        .background(if (revealed && i == q.a)
                            Color(0xFF2E7D32).copy(alpha = 0.20f)
                            else MaterialTheme.colorScheme.surfaceVariant)
                        .padding(14.dp)) {
                        Text("ABCDEFGH"[i.coerceIn(0, 7)].toString(),
                            fontWeight = FontWeight.Bold, modifier = Modifier.width(28.dp))
                        Box(Modifier.weight(1f)) { RichText(opt) }
                        if (revealed && i == q.a) Text("✓", color = Color(0xFF2E7D32),
                            fontWeight = FontWeight.Bold, fontSize = 18.sp)
                    }
                }
                if (revealed && q.w.isNotEmpty()) {
                    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                        .background(MaterialTheme.colorScheme.surfaceVariant).padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text("解析", fontWeight = FontWeight.Bold, color = Teal)
                        RichText(q.w, 15)
                    }
                }
                Button(onClick = {
                    if (revealed) { revealed = false; idx = (idx + 1) % pool.size }
                    else revealed = true
                }, Modifier.fillMaxWidth().height(52.dp), shape = RoundedCornerShape(12.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                    Text(if (revealed) "下一题" else "看答案", fontSize = 16.sp)
                }
                Text("背题不计成绩、不进错题本，先想再看答案。", fontSize = 12.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

// B站精选视频学习路径(2026-12-17):24条外链,数据同 data/bilibili-path.json,内置保离线
data class BiliVideo(val n: Int, val bv: String, val title: String, val up: String, val url: String, val cat: String, val summary: String)
data class BiliStage(val name: String, val goal: String, val items: List<BiliVideo>)
val BILI_STAGES = listOf(
    BiliStage("第1阶段 · 零基础总览", "先摸清行测+申论全貌，再分模块学", listOf(
        BiliVideo(1, "BV1Jm6eYgEdf", "（允许白嫖）一套可能是B站最系统的公务员考试教程| 零基础考公基础学习网课 | 行测+申论合集精讲 | 国考、省考通用 | 考公知识点、技巧讲解", "白衣染i霜华", "https://www.bilibili.com/video/BV1Jm6eYgEdf/", "言语理解与表达", "126集全模块系统课，言语部分包括中心理解高频考点、曲线救国法、选项区分，以及逻辑填空高频考点与词语专项，播放量15.1万。通用方法：中心理解题先抓关联词与主题词、区分文段结构；逻辑填空先分析语境逻辑关系再辨析词语。易错点是把选项当文段主旨、凭第一印象选成语。适合零基础按顺序打基础，单看言语部分即可，不必一次刷完全部126集。"),
    )),
    BiliStage("第2阶段 · 判断推理", "图推→逻辑→类比→定义→立体，欧阳疯打底再刷题", listOf(
        BiliVideo(2, "BV1KYLS6ZECn", "2小时搞定图形推理（位置类+样式类+属性类+数量类）", "公考欧阳疯", "https://www.bilibili.com/video/BV1KYLS6ZECn/", "判断推理", "合集《7小时带你学完判断推理》第1集，1个半小时讲完图形推理四大高频考点：位置类、样式类、属性类、数量类，UP主不卖课不引流、纯公益分享，8.3万播放。通用方法：先定性（曲直、对称、开闭）再定量（点线面角素），位置类想平移旋转翻转。易错点是见图就数数、不先判断考法，难题恋战拖时间。适合图推零基础先立框架，再配合刷题巩固。"),
        BiliVideo(3, "BV1soLU6pEcR", "2小时搞定逻辑判断（翻译推理、真假推理、组合排列、相似结构）", "公考欧阳疯", "https://www.bilibili.com/video/BV1soLU6pEcR/", "判断推理", "同一合集第4集，1个多小时讲逻辑判断四大模块：翻译推理、真假推理、组合排列、相似结构，11.5万播放。通用方法：翻译推理先画符号再推导，真假推理找矛盾与反对关系，组合排列用排除法与代入法，相似结构抓论证结构对应。易错点是翻译符号画错、排列题硬推不代入。适合逻辑判断想系统过一遍的考生。"),
        BiliVideo(4, "BV13rLU6eESj", "2小时搞定逻辑推理（加强论证、削弱论证、解释说明、归纳推理）", "公考欧阳疯", "https://www.bilibili.com/video/BV13rLU6eESj/", "判断推理", "同一合集第5集，1个半小时讲加强论证、削弱论证、解释说明、归纳推理四种论证题，3.8万播放。通用方法：先找论点论据、辨明论证结构，再看选项是搭桥还是拆桥；削弱题优先找因果倒置与另有他因，归纳题只选“可能”不选“必然”。易错点是没读清论点就看选项、把无关项当削弱。适合论证题正确率不稳时系统过一遍。"),
        BiliVideo(5, "BV1JTLS61EVj", "1小时搞定类比推理", "公考欧阳疯", "https://www.bilibili.com/video/BV1JTLS61EVj/", "判断推理", "同一合集第3集，56分钟讲完类比推理四大题型：外延关系、内涵关系、语义关系、语法关系，4.5万播放。通用方法：先判词项间的关系类型（种属、并列、对应），再用造句法验证选项，语义题抓感情色彩与程度轻重。易错点是只看表面词义、忽视二级辨析。适合类比推理想快速成体系的考生，1小时看完就能上手刷题。"),
        BiliVideo(6, "BV1QPLD6iEwF", "1 小时搞定定义判断", "公考欧阳疯", "https://www.bilibili.com/video/BV1QPLD6iEwF/", "判断推理", "判断推理最后一块拼图，仅 34 分钟、性价比最高。"),
        BiliVideo(7, "BV15jLS6zE6f", "图形推理：折叠、拼合、截面、视图", "公考欧阳疯", "https://www.bilibili.com/video/BV15jLS6zE6f/", "判断推理", "补上必看图推课之外的立体题短板：折叠、视图、截面、拼合一次讲全。"),
        BiliVideo(8, "BV12ujR6kEUH", "以练代背，夯实基础(一)", "超格刘义恒", "https://www.bilibili.com/video/BV12ujR6kEUH/", "判断推理", "刘义恒图推刷题合集第1集（共14集、256.2万播放），54分钟练10道题，边练边背思维导图，专攻考试最高频考点，66.2万播放。通用方法：每道题先想考法再动手，练完对照导图复盘规律，定性定量位置立体四类轮换练。易错点是只看答案不复盘、刷题不归纳。适合跟完图推理论课后，用每天10题把框架练成条件反射。"),
        BiliVideo(9, "BV1JLqzBKEMW", "26省考海海刷判断推理〔图推刷题1〕", "相小兮", "https://www.bilibili.com/video/BV1JLqzBKEMW/", "判断推理", "本期是26省考图推刷题合集，给出四组共40道题的答案，并附一套图推方法框架：定性看曲直、对称、开闭，定量数点线面角素，位置想平移旋转翻转，立体看展开图与截面；汉字题先按汉字本身想笔画偏旁，再按图形想线条与封闭区域。易错点是单题恋战拖垮整体时间，作者建议先用几分钟拿下简单题，难题留到涂卡时再看。该视频发布不久，播放量尚低。"),
    )),
    BiliStage("第3阶段 · 言语理解", "系统课打底，复盘课学错题怎么复盘", listOf(
        BiliVideo(10, "BV1dqhi6rEJB", "（已完结）（适用于：公务员考试 行测/申论 学科 国考 省考 事业单位 选调生 三支一扶 多省联考）上岸村加油杯", "上岸村张弓言语", "https://www.bilibili.com/video/BV1dqhi6rEJB/", "言语理解与表达", "本合集把2025、2026两年的选词填空真题按首字母分成13节、每节上下两讲系统串讲，是UP主十余年教学精华的免费公益课。逻辑填空的通用方法是先看语境找逻辑对应（转折、递进、并列、解释说明），再辨词语（含义侧重、程度轻重、感情色彩、固定搭配），最后结合文段整体验证。易错点是只凭语感选词、忽视前后呼应的提示词。建议按顺序跟练，把高频实词成语的辨析积累成自己的词表。"),
        BiliVideo(11, "BV1MEME6pE37", "言语复盘完整教学：错题复盘方法", "上岸村张弓言语", "https://www.bilibili.com/video/BV1MEME6pE37/", "言语理解与表达", "专讲言语错题复盘方法，帮突破正确率瓶颈，7 分钟短课，时间性价比高。"),
    )),
    BiliStage("第4阶段 · 数量与资料", "数量抓工程等高频，资料先速算再深度复盘", listOf(
        BiliVideo(12, "BV13kTYzEELa", "数量关系——工程混合", "公考夏老师", "https://www.bilibili.com/video/BV13kTYzEELa/", "数量关系", "1分多钟的口诀短视频，讲工程问题中合作时间的判断口诀：甲乙合作用时介于两甲和两乙之间。通用方法：工程问题先设工作总量为1或取效率的最小公倍数赋值，再用“工作量÷效率和=合作时间”求解；合作时间一定比单独最快的人更短、比单独最慢的人更快。易错点是把合作时间误算成两人时间相加或直接取平均。适合当作工程问题的速记口诀，配合题库练几道合作题巩固。"),
        BiliVideo(13, "BV1i66pBREja", "7分钟全对？数量复盘这样才对！第9季模考，全是母题！！！", "灰兔", "https://www.bilibili.com/video/BV1i66pBREja", "数量关系", "以粉笔模考大赛第九季数量关系全题为素材复盘，播放量4.6万，定位是15年数量名师的秒杀讲解：拒绝硬算，强调用数字特性、倍数整除、代入排除等方法40秒左右解一题。通用要点：先看选项找整除与倍数特征，能代入验证就不列方程；工程、行程、排列组合等母题要先认题型再套方法。易错点是每题都列方程死算、不会用选项反推。适合有基础后跟练提速。"),
        BiliVideo(14, "BV1pXnwz7EXX", "资料分析——5种速算方法", "公考夏老师", "https://www.bilibili.com/video/BV1pXnwz7EXX", "资料分析", "UP主的资料速算短视频，简介只有“资料速算学会这5种方法就够了”，同系列还覆盖截位直除、百化分、错位加减、差分法、增长量速算等。通用方法：先看选项差距定精度，差距大可截位估算，差距小再精算；百分数先化成常用分数（如1/7约等于14.3%）；比大小用差分法或直除首位。易错点是不看选项直接硬算、基期与现期公式混用。适合资料入门后当作速算工具箱逐个练熟。"),
        BiliVideo(15, "BV1yCpM6sEnE", "花生资料分析2小时深度复盘", "阳兮", "https://www.bilibili.com/video/BV1yCpM6sEnE", "资料分析", "2小时复盘花生十三资料分析全部考点，播放量4.7万，简介明确说不只讲知识点，也讲学习的侧重点与方法选择；合集另有提速篇，包括识别题型、找数、速算技巧大全、分析优化与误差分析。通用方法：先读题干定考点再去材料找数，基期量用现期除以（1+增长率），增长量用现期乘增长率再除以（1+增长率），比重与平均数注意两期比较的方向。易错点是找错统计口径、把同比当环比。适合学过一遍资料后来系统梳理。"),
    )),
    BiliStage("第5阶段 · 常识与政治", "半月谈系统过，李梦娇口诀磨耳朵", listOf(
        BiliVideo(16, "BV1AT4y1B7xb", "半月谈讲常识", "半月谈公考", "https://www.bilibili.com/video/BV1AT4y1B7xb/", "常识判断", "半月谈官方账号的常识课，10集：政治常识5集、历史常识2集、地理常识2集、文学常识1集，每集约50分钟，88.7万播放。通用方法：按专题系统学，政治先抓理论考点，历史地理文学按高频考点串讲，学完一集做一组常识题。注意政治常识部分是2022年录制，时政考点以最新为准。适合常识想系统补基础的考生，每天一集慢慢过。"),
        BiliVideo(17, "BV1DY41167T9", "常识速记口诀88条-中共党史", "公考李梦娇", "https://www.bilibili.com/video/BV1DY41167T9/", "常识判断", "《常识速记口诀88条》的党史部分，84.4万播放。通用方法：党史按时间线成串记，会议、决议、转折点用口诀定位年代，再串政策与人物；先记大事件顺序，再补细节。易错点是年代混淆、会议与决议张冠李戴。适合党史零散记不住时跟着口诀过一遍，再配合题库里的常识题巩固。"),
        BiliVideo(18, "BV1Q58BzHE5y", "考公考编必看 | 李梦娇常识速记口诀88条", "公考李梦娇", "https://www.bilibili.com/video/BV1Q58BzHE5y/", "常识判断", "李梦娇《常识速记口诀88条》的地理部分（口诀85-88），127.6万播放，视频会随88条持续更新。通用方法：地理按中国地理、世界地理、自然地理成串记，山脉、河流、气候用口诀带背，边唱边记比干背快。易错点是孤立背知识点、经纬度与气候带张冠李戴。适合常识地理薄弱时集中背一遍，睡前磨耳朵效果更好。"),
        BiliVideo(19, "BV1SWtA6hEFp", "文学科技常识六", "公考李梦娇", "https://www.bilibili.com/video/BV1SWtA6hEFp/", "常识判断", "文学常识快问快答，针对日常耳熟能详却极易踩坑的文学知识点做自测。UP主有15年公考从业经验，主编《常识速记口诀88条》《常识9大绝技》。通用方法：常识重在平时积累，文学部分按朝代、作家、作品、体裁成串记忆，科技部分抓高频概念与生活应用；做题先排除明显错误项。易错点是把相似作家作品张冠李戴、凭印象作答。建议搭配她的口诀课成体系背诵。"),
        BiliVideo(20, "BV1P7411z7DH", "历史朝代口诀歌", "公考李梦娇", "https://www.bilibili.com/video/BV1P7411z7DH/", "常识判断", "一首歌唱完中国历史朝代顺序，63.1万播放，UP主说“上万小伙伴反映考场上直接秒杀真题”。通用方法：先会唱朝代顺序，再往每个朝代里填代表人物、事件与制度；朝代歌解决“先后顺序”，细节靠题库补。易错点是只会唱不会用、朝代与事件对不上号。适合历史朝代顺序总记混时背下来，一劳永逸。"),
        BiliVideo(21, "BV1rBm8YLEAT", "挑战国考常识问答：3 分钟快问快答", "公考李梦娇", "https://www.bilibili.com/video/BV1rBm8YLEAT/", "常识判断", "3 分钟快问快答自测，98 万播放验证过的考前查漏，碎片时间就能测出常识盲区。"),
    )),
    BiliStage("第6阶段 · 申论", "先一口气学完框架，再大作文带写", listOf(
        BiliVideo(22, "BV1f8bH6AEjf", "2027凌霄申论 - 一口气学完系列课（超快！超干！超短！）", "凌霄申论", "https://www.bilibili.com/video/BV1f8bH6AEjf", "", "17集系列课，按题型分讲底层心法、问题类、对策类、问题对策类、意义类、经验启示类、原因类、综合分析类，以及公文概括、宣传、方案、短评，另有直播批改。通用方法：小题先按问题、原因、对策、意义等要素拆分材料要点，再按题干要求组织答案；大作文先立意后列提纲。易错点是抄材料不加工、要点遗漏。注意UP主深耕广东申论，河南考生学小题方法通用，大作文注意结合本省考情。"),
        BiliVideo(23, "BV1g9pX64E7A", "申论大作文彻底学明白", "凌霄申论", "https://www.bilibili.com/video/BV1g9pX64E7A/", "", "补 17 集系列课缺的大作文专集：找准主题当下立意、中心论点、分论点、标题 + 开头 + 结尾、论证，全流程。"),
        BiliVideo(24, "BV1JbmyYUEpn", "2024年国考（行政执法）大作文带写", "公考学姐李悟gift", "https://www.bilibili.com/video/BV1JbmyYUEpn", "", "带写2024年国考行政执法卷大作文，题干与材料5全文附在简介中，围绕执法工作的“力、理、利”立意，1000至1200字。通用方法：大作文先从材料提炼核心立意，确立总论点与分论点，分论点之间讲清逻辑关系，每段做到论点、论据、分析齐全。易错点是偏离“力理利”这个题眼、空喊口号没有执法实例支撑。适合申论有基础后跟写一篇，再对照修改。"),
    )),
)
@Composable
fun BiliPathView(store: Store, openQuiz: (String, String) -> Unit, onBack: () -> Unit) {
    val ctx = LocalContext.current
    var watched by remember { mutableStateOf(store.biliWatched) }
    Column(Modifier.fillMaxSize()) {
        TopBar("B站视频学习路径", onBack)
        LazyColumn(Modifier.padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            item {
                Text("按顺序看：先看视频学方法，再回 App 练对应题。只做外链跳转，去 B 站看原视频，不下载、不内嵌播放。已看 ${watched.size}/24",
                    fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            BILI_STAGES.forEach { stage ->
                item {
                    Column(Modifier.padding(top = 10.dp)) {
                        Text(stage.name, fontWeight = FontWeight.Bold, fontSize = 17.sp)
                        Text(stage.goal, fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
                items(stage.items) { v ->
                    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                        .background(MaterialTheme.colorScheme.surfaceVariant).padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text("${v.n}. ${v.title}", fontSize = 15.sp, fontWeight = FontWeight.Bold)
                        Text("UP主：${v.up}", fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Text(v.summary, fontSize = 12.sp, maxLines = 3,
                            overflow = TextOverflow.Ellipsis,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Row(horizontalArrangement = Arrangement.spacedBy(16.dp),
                            verticalAlignment = Alignment.CenterVertically) {
                            Text("去B站看 ↗", fontSize = 13.sp, fontWeight = FontWeight.Bold,
                                color = Teal, modifier = Modifier.clickable {
                                    try {
                                        ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(v.url)))
                                    } catch (e: Exception) {
                                        Toast.makeText(ctx, "打不开链接", Toast.LENGTH_SHORT).show()
                                    }
                                })
                            if (v.cat.isNotEmpty()) Text("看完练10题", fontSize = 13.sp,
                                fontWeight = FontWeight.Bold, color = Teal,
                                modifier = Modifier.clickable {
                                    openQuiz(v.cat, "看完练 · ${v.cat}")
                                })
                            Spacer(Modifier.weight(1f))
                            Text(if (watched.contains(v.bv)) "✓ 已看" else "标已看",
                                fontSize = 13.sp,
                                color = if (watched.contains(v.bv)) Color(0xFF2E7D32)
                                    else MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.clickable {
                                    watched = if (watched.contains(v.bv)) watched - v.bv
                                        else watched + v.bv
                                    store.biliWatched = watched
                                })
                        }
                    }
                }
            }
            item { Spacer(Modifier.height(16.dp)) }
        }
    }
}

// 申论弱项教程(2026-12-17):8节,数据同 data/shenlun-tutorial.json,内置保离线
data class ShenlunSection(val title: String, val body: String)
val SHENLUN_TUTORIAL = listOf(
    ShenlunSection("1 先诊断：申论弱到底弱在哪", "先别盲目刷整卷。拿最近2套题逐题对参考答案，给每道小题标丢分原因，只标四类：①要点漏了（材料里有、你没写）；②要点找到了但没归类，写成流水账；③抄材料原话太多，没有提炼成规范词；④格式/字数/审题错（问原因答对策、问对策答意义、超字数、公文缺落款）。哪类最多就先补哪类：漏要点补勾画，流水账补归类，抄原话补提炼，审题错补审题。一般零基础最常见是①+②，先解决这两项，小题能明显涨分。大作文单独看：立意偏没偏、分论点是不是从材料里来的、论证有没有材料例子。"),
    ShenlunSection("2 审题勾画：动笔前3分钟", "每题先圈四件事：题型（概括/分析/对策/公文/作文）、对象（概括谁的问题）、范围（根据材料几）、字数。勾画时只勾三类词：问题词（不足、缺乏、导致）、对策词（应、要、通过、建立）、成效词（实现了、提升了）。勾完先在草稿上把要点按主体或层面分组：政府/企业/群众/社会，或思想/制度/监管/技术。分组完再写，答案天然有条理。弱项提醒：不要边读边写，读完整则材料再下笔；不要把例子细节全抄，例子只用来证明观点，提炼成一句即可。"),
    ShenlunSection("3 归纳概括：要点全、分类清", "骨架：总起一句（指出核心问题/做法）+ 分条（每条：小标题+具体要点）。步骤：①按勾画把同类要点合并；②每条先写提炼词，如“监管缺位”“宣传不足”“机制不健全”，再跟材料依据；③条数宁多勿少，同义合并、异义分开。易错：只写问题不写表现、把原因和问题混在一起、一条里塞三四个不相关要点。练法：在App申论24类里专练“概括问题/概括举措/概括成效”，限时15分钟一道，写完对照范文数要点个数，漏的要点抄进错题笔记，下次同类题先想那一类。"),
    ShenlunSection("4 综合分析与词句理解：先表态再展开", "词句理解骨架：解释词句本义→结合材料说深层含义→指出问题/意义→简单对策收尾。看法评价骨架：明确表态（合理/片面/需辩证）→理由分条（材料依据）→对策或结论。原因分析骨架：直接原因+深层原因（制度、观念、利益、监管）。弱项表现：只解释字面意思不联系材料、表态含糊“有好有坏”却不说清、分析全是抄材料没有自己的逻辑连接词。连接词用“究其原因/一方面…另一方面…/因此”，把要点串成逻辑链。练法：专练“词句理解/看法评价/原因分析”，每道先写提纲再写正文。"),
    ShenlunSection("5 对策建议：问题与对策一一对应", "骨架：每条“主体+手段+内容+目的”，如“政府应完善监管机制，明确责任分工，以堵塞漏洞”。步骤：①先列问题清单；②每个问题配一条对策；③对策要具体到谁做、怎么做，不能只写“加强重视、提高意识”。材料里已有的成功做法可以直接借鉴改写。易错：对策空泛喊口号、对策与问题对不上、只写政府不写企业群众。万能角度只作检查清单：思想宣传、制度法规、监管执法、人才资金、技术平台、群众参与——逐项对照有没有漏。练法：专练“对策建议/提出对策”，写完自查每条能不能落地执行。"),
    ShenlunSection("6 公文贯彻：格式对了先拿稳分", "先分清文种：通知、倡议书、公开信、汇报、简报、讲话稿、宣传稿。通用骨架：标题+称谓/主送+开头（背景目的）+主体（分条写做法/情况）+结尾（号召/请求/总结）+落款日期（汇报、倡议、公开信类需要，简报讲话稿看题干）。语言按对象切换：对群众通俗有感染力，对上级正式简洁。弱项表现：格式缺项、把公文写成议论文、主体没有分条。练法：在24类里按文种各练1道，先默写格式模板再填内容；格式模板背熟，考场不慌。"),
    ShenlunSection("7 大作文：立意准、分论点从材料来", "步骤：①读题干和全部材料，找核心主题词，立意一句话写清；②分论点从材料里提炼3个，角度不重叠（是什么/为什么/怎么办，或思想/制度/行动）；③每段：分论点句+材料例子+分析升华，例子用材料里的，不编造数据人名；④开头亮观点，结尾回扣主题加展望。弱项表现：立意偏离材料、分论点与材料无关、通篇口号没有论证、字数不够。字数不够先扩论证：每个分论点补“问题表现+原因+做法”三层。练法：每周1篇限时60分钟，写完用App里DeepSeek批改看立意和结构，再对照范文改分论点。"),
    ShenlunSection("8 限时训练与复盘：弱项这样补一周", "节奏：每天1道小题限时（概括15分钟/分析20分钟/对策20分钟/公文25分钟），每周1篇大作文60分钟。复盘三步：①对照范文数要点，漏点标红；②把范文的提炼词和分条方式抄进笔记；③隔3天把同题重写一遍，看漏点补上没。只看不写等于没练，申论是写出来的。考前两周：整卷限时150分钟模拟，练时间分配——小题不恋战，大作文至少留60分钟。素材积累只记能用的：每类主题记2个材料案例+2句规范表述，配合App申论素材库40条轮着看。"),
)
@Composable
fun ShenlunTutorialView(onBack: () -> Unit) {
    var openTitle by remember { mutableStateOf("") }
    Column(Modifier.fillMaxSize()) {
        TopBar("申论弱项教程", onBack)
        LazyColumn(Modifier.padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            item {
                Text("先诊断丢分类型，再按题型补。配合 B 站申论视频看方法，回申论页签按 24 类分类练对应题型。",
                    fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            items(SHENLUN_TUTORIAL) { sec ->
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant)
                    .clickable { openTitle = if (openTitle == sec.title) "" else sec.title }
                    .padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(sec.title, fontSize = 15.sp, fontWeight = FontWeight.Bold,
                            modifier = Modifier.weight(1f))
                        Text(if (openTitle == sec.title) "▾" else "▸",
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    if (openTitle == sec.title) Text(sec.body, fontSize = 14.sp)
                }
            }
            item { Spacer(Modifier.height(16.dp)) }
        }
    }
}

@Composable
fun ResourcesView(store: Store, openDetail: (ResourceEntry) -> Unit, onBack: () -> Unit) {
    var entries by remember { mutableStateOf<List<ResourceEntry>>(emptyList()) }
    var failed by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    fun load() {
        scope.launch {
            try {
                val arr = JSONObject(store.fetchData("ziliaoku.json")).getJSONArray("entries")
                entries = (0 until arr.length()).map { i ->
                    val o = arr.getJSONObject(i)
                    val src = o.optJSONArray("sources")?.optJSONObject(0)
                    ResourceEntry(o.optString("title"),
                        o.optString("sub").ifEmpty { o.optString("module") },
                        o.optString("body"), src?.optString("name") ?: "",
                        src?.optString("url") ?: "")
                }
            } catch (e: Exception) { failed = true }
        }
    }
    LaunchedEffect(Unit) { if (entries.isEmpty()) load() }
    Column(Modifier.fillMaxSize()) {
        TopBar("资料库", onBack)
        LazyColumn(Modifier.padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (entries.isEmpty()) item {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(if (failed) "加载失败，首次需联网" else "加载资料库…",
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    if (failed) Button(onClick = { failed = false; load() },
                        colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                        Text("重试")
                    }
                }
            }
            items(entries) { e ->
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant)
                    .clickable { openDetail(e) }.padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(e.title, fontSize = 16.sp)
                    Text(e.sub, fontSize = 12.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            item { Spacer(Modifier.height(16.dp)) }
        }
    }
}

@Composable
fun ResourceDetailView(title: String, body: String, srcName: String, srcUrl: String,
                       onBack: () -> Unit) {
    Column(Modifier.fillMaxSize()) {
        TopBar("资料", onBack)
        Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(title, fontSize = 19.sp, fontWeight = FontWeight.Bold)
            RichText(body, 15)
            if (srcUrl.isNotEmpty()) {
                val ctx = LocalContext.current
                Text(srcName.ifEmpty { srcUrl } + "\n" + srcUrl + " ↗",
                    fontSize = 12.sp, color = Teal,
                    modifier = Modifier.clickable {
                        try { ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(srcUrl))) }
                        catch (e: Exception) { }
                    })
            }
        }
    }
}

@Composable
fun MaterialsView(store: Store, onBack: () -> Unit) {
    var items by remember { mutableStateOf<List<JSONObject>>(emptyList()) }
    var failed by remember { mutableStateOf(false) }
    var theme by remember { mutableStateOf("全部") }
    val scope = rememberCoroutineScope()
    fun load() {
        scope.launch {
            try {
                val arr = JSONObject(store.fetchData("essay-materials.json")).getJSONArray("items")
                items = (0 until arr.length()).map { arr.getJSONObject(it) }
            } catch (e: Exception) { failed = true }
        }
    }
    LaunchedEffect(Unit) { if (items.isEmpty()) load() }
    val themes = listOf("全部") + items.map { it.optString("theme") }.distinct().sorted()
    val shown = if (theme == "全部") items else items.filter { it.optString("theme") == theme }
    Column(Modifier.fillMaxSize()) {
        TopBar("申论素材库", onBack)
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(16.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            themes.forEach { t ->
                Text(t, color = if (theme == t) Color.White else Teal,
                    modifier = Modifier.clip(RoundedCornerShape(16.dp))
                        .background(if (theme == t) Teal
                                    else MaterialTheme.colorScheme.surfaceVariant)
                        .clickable { theme = t }
                        .padding(horizontal = 12.dp, vertical = 6.dp))
            }
        }
        LazyColumn(Modifier.padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (items.isEmpty()) item {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(if (failed) "加载失败，首次需联网" else "加载素材库…",
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    if (failed) Button(onClick = { failed = false; load() },
                        colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                        Text("重试")
                    }
                }
            }
            items(shown) { m ->
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant).padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(m.optString("text"), fontSize = 15.sp)
                    Text(m.optString("theme") + " · " + m.optString("type") + " · " +
                        m.optString("source"), fontSize = 12.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            item { Spacer(Modifier.height(16.dp)) }
        }
    }
}

@Composable
fun CiyuView(store: Store, onBack: () -> Unit) {
    var words by remember { mutableStateOf<List<JSONObject>>(emptyList()) }
    var failed by remember { mutableStateOf(false) }
    var query by remember { mutableStateOf("") }
    var openId by remember { mutableStateOf("") }
    val scope = rememberCoroutineScope()
    fun load() {
        scope.launch {
            try {
                val arr = JSONObject(store.fetchData("ciyu.json")).getJSONArray("words")
                words = (0 until arr.length()).map { arr.getJSONObject(it) }
            } catch (e: Exception) { failed = true }
        }
    }
    LaunchedEffect(Unit) { if (words.isEmpty()) load() }
    val shown = words.filter {
        query.isEmpty() || it.optString("t").contains(query) ||
            it.optString("def").contains(query) || it.optString("theme").contains(query)
    }.take(120)
    Column(Modifier.fillMaxSize()) {
        TopBar("成语词语手册", onBack)
        OutlinedTextField(query, { query = it },
            label = { Text("搜成语 / 释义 / 主题") },
            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp), singleLine = true)
        LazyColumn(Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (words.isEmpty()) item {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(if (failed) "加载失败，首次需联网" else "加载成语手册…",
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    if (failed) Button(onClick = { failed = false; load() },
                        colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                        Text("重试")
                    }
                }
            } else item {
                Text("共 ${words.size} 条，显示 ${shown.size} 条，点开看释义例句",
                    fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            items(shown) { w ->
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant)
                    .clickable {
                        openId = if (openId == w.optString("t")) "" else w.optString("t")
                    }.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(w.optString("t"), fontWeight = FontWeight.Bold, fontSize = 16.sp)
                        Spacer(Modifier.width(8.dp))
                        Text(w.optString("py"), fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.weight(1f))
                        Text(w.optString("theme") + " ★" + w.optInt("freq"),
                            fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    if (openId == w.optString("t")) {
                        Text(w.optString("def"), fontSize = 14.sp)
                        if (w.optString("ex").isNotEmpty())
                            Text("例：" + w.optString("ex"), fontSize = 14.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant)
                        if (w.optString("diff").isNotEmpty())
                            Text("辨析：" + w.optString("diff"), fontSize = 12.sp, color = Teal)
                    }
                }
            }
            item { Spacer(Modifier.height(16.dp)) }
        }
    }
}


@Composable
fun SiyiluView(store: Store, onBack: () -> Unit) {
    var entries by remember { mutableStateOf<List<JSONObject>>(emptyList()) }
    var failed by remember { mutableStateOf(false) }
    var query by remember { mutableStateOf("") }
    val scope = rememberCoroutineScope()
    fun load() {
        scope.launch {
            try {
                val obj = JSONObject(store.fetchData("siyilu.json")).getJSONObject("entries")
                entries = obj.keys().asSequence().map { obj.getJSONObject(it) }
                    .sortedBy { it.optString("key") }.toList()
            } catch (e: Exception) { failed = true }
        }
    }
    LaunchedEffect(Unit) { if (entries.isEmpty()) load() }
    val shown = entries.filter {
        query.isEmpty() || it.optString("key").contains(query) ||
            it.optString("method").contains(query) || it.optString("subcat").contains(query)
    }.take(80)
    Column(Modifier.fillMaxSize()) {
        TopBar("解题思路库", onBack)
        OutlinedTextField(query, { query = it }, label = { Text("搜题型 / 方法") },
            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp), singleLine = true)
        LazyColumn(Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (entries.isEmpty()) item {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(if (failed) "加载失败，首次需联网" else "加载思路库…",
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    if (failed) Button(onClick = { failed = false; load() },
                        colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                        Text("重试")
                    }
                }
            } else item {
                Text("共 ${entries.size} 条精华思路，显示 ${shown.size} 条", fontSize = 12.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            items(shown) { e ->
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant).padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(e.optString("key"), fontSize = 14.sp, maxLines = 3,
                        overflow = TextOverflow.Ellipsis)
                    if (e.optString("method").isNotEmpty())
                        Text("思路：" + e.optString("method"), fontSize = 12.sp, color = Teal)
                    if (e.optString("trap").isNotEmpty())
                        Text("易错：" + e.optString("trap"), fontSize = 12.sp,
                            color = Color(0xFFEF6C00))
                    Text(e.optString("subcat") + " " + e.optString("lesson"), fontSize = 11.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            item { Spacer(Modifier.height(16.dp)) }
        }
    }
}

@Composable
fun EssayView(store: Store, openList: (String, List<EssayEntry>) -> Unit) {
    var entries by remember { mutableStateOf<List<EssayEntry>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var failed by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    fun load() {
        loading = true; failed = false
        scope.launch {
            try {
                val list = withContext(Dispatchers.Default) {
                    parseEssays(store.fetchData("essays-index.json"))
                }
                if (list.isEmpty()) throw Exception("empty")
                entries = list
            } catch (e: Exception) { failed = true }
            loading = false
        }
    }
    LaunchedEffect(Unit) { if (entries.isEmpty()) load() }

    val cats = remember(entries) {
        entries.groupingBy { it.cat }.eachCount().entries
            .sortedByDescending { it.value }.map { it.key to it.value }
    }

    Column(Modifier.fillMaxSize()) {
        TopBar("申论")
        when {
            loading -> Column(Modifier.fillMaxWidth().padding(top = 80.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp)) {
                CircularProgressIndicator(color = Teal)
                Text("加载申论索引…", color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            failed -> Column(Modifier.fillMaxWidth().padding(top = 80.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text("申论索引加载失败，首次需联网",
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
                Button(onClick = { load() },
                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) { Text("重试") }
            }
            else -> LazyColumn(Modifier.padding(horizontal = 16.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)) {
                item {
                    Text("共 ${entries.size} 道 · ${cats.size} 类", fontSize = 13.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(vertical = 6.dp))
                }
                items(cats) { (cat, count) ->
                    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                        .background(MaterialTheme.colorScheme.surfaceVariant)
                        .clickable { openList(cat, entries.filter { it.cat == cat }) }
                        .padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(cat, fontSize = 16.sp, modifier = Modifier.weight(1f))
                        Text("$count", color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Text("  ›", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 18.sp)
                    }
                }
                item { Spacer(Modifier.height(16.dp)) }
            }
        }
    }
}

@Composable
fun EssayListView(cat: String, entries: List<EssayEntry>, openEntry: (EssayEntry) -> Unit, onBack: () -> Unit) {
    var query by remember { mutableStateOf("") }
    val shown = if (query.isEmpty()) entries else entries.filter { it.title.contains(query) }
    Column(Modifier.fillMaxSize()) {
        TopBar(cat, onBack)
        OutlinedTextField(query, { query = it }, Modifier.fillMaxWidth().padding(horizontal = 16.dp),
            placeholder = { Text("搜索题目") }, singleLine = true)
        Spacer(Modifier.height(12.dp))
        LazyColumn(Modifier.padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(shown) { e ->
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant)
                    .clickable { openEntry(e) }.padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(e.title, fontSize = 15.sp)
                    Text("${e.type} · ${e.mins} 分钟 · ${e.max} 分 · 点开看全文写作",
                        fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            item { Spacer(Modifier.height(16.dp)) }
        }
    }
}

@Composable
fun MineView(store: Store, openWrongCats: () -> Unit, openFavs: () -> Unit) {
    var showSettings by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize()) {
        TopBar("我的")
        LazyColumn(Modifier.padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            item {
                Text("已做 ${store.doneCount} · 正确率 " +
                    (if (store.doneCount == 0) "—" else "${store.rightCount * 100 / store.doneCount}%") +
                    " · 打卡 ${store.checkins.size} 天 · 过关 ${store.lessonPassed.size}/22 · 模考 ${store.mockHistory.size} 次",
                    fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(vertical = 4.dp))
            }
            item {
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant)
                    .clickable { openWrongCats() }.padding(14.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Text("错题本", modifier = Modifier.weight(1f), fontWeight = FontWeight.Bold)
                    Text("${store.wrong.size} 道", fontWeight = FontWeight.SemiBold)
                    Text("  ›", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 18.sp)
                }
            }
            item {
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant)
                    .clickable { openFavs() }.padding(14.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Text("收藏夹", modifier = Modifier.weight(1f))
                    Text("${store.favs.size} 道", fontWeight = FontWeight.SemiBold)
                    Text("  ›", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 18.sp)
                }
            }
            item { TargetExportRow(store) }
            item {
                Column(Modifier.padding(top = 14.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(if (showSettings) "设置（云同步 / AI 批改 / 关于）▾" else "设置（云同步 / AI 批改 / 关于）▸",
                        fontWeight = FontWeight.Bold,
                        modifier = Modifier.clickable { showSettings = !showSettings }.padding(vertical = 6.dp))
                    if (showSettings) {
                    Text("安卓原生版：22课讲解+随堂测/刷题/收藏笔记/时政/模考/申论全文写作+AI批改/错题本/Supabase同步，与网页版共用进度。",
                        fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Spacer(Modifier.height(8.dp))
                    SettingsSection(store)
                    }
                    Spacer(Modifier.height(24.dp))
                }
            }
        }
    }
}

@Composable
fun InfoRow(label: String, value: String) {
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
        .background(MaterialTheme.colorScheme.surfaceVariant).padding(14.dp)) {
        Text(label, modifier = Modifier.weight(1f))
        Text(value, fontWeight = FontWeight.SemiBold)
    }
}

// 错题本三级：1级「我的」入口 -> 2级分类 -> 3级错题列表 -> 题目详情
@Composable
fun WrongCategoryView(store: Store, openCat: (String) -> Unit, onBack: () -> Unit) {
    val cats = listOf("全部错题" to store.wrong.size) +
        store.wrong.groupBy { it.module }.entries.sortedBy { it.key }
            .map { it.key to it.value.size }
    Column(Modifier.fillMaxSize()) {
        TopBar("错题本", onBack)
        LazyColumn(Modifier.padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (store.wrong.isEmpty()) {
                item { Text("暂无错题，刷题答错自动进这里",
                    color = MaterialTheme.colorScheme.onSurfaceVariant) }
            }
            items(cats) { (cat, n) ->
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant)
                    .clickable { openCat(cat) }.padding(14.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Text(cat, modifier = Modifier.weight(1f))
                    Text("$n 道", fontWeight = FontWeight.SemiBold)
                    Text("  ›", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 18.sp)
                }
            }
            item { Spacer(Modifier.height(16.dp)) }
        }
    }
}

@Composable
fun WrongListView(cat: String, store: Store, openWrong: (WrongItem) -> Unit, onBack: () -> Unit) {
    val shown = if (cat == "全部错题") store.wrong else store.wrong.filter { it.module == cat }
    Column(Modifier.fillMaxSize()) {
        TopBar(cat, onBack)
        LazyColumn(Modifier.padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (shown.isEmpty()) {
                item { Text("这一类暂无错题",
                    color = MaterialTheme.colorScheme.onSurfaceVariant) }
            }
            items(shown) { w ->
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant)
                    .clickable { openWrong(w) }.padding(14.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(cleanHtml(w.stem), fontSize = 15.sp, maxLines = 2,
                            overflow = TextOverflow.Ellipsis)
                        Text("${w.module} · 错 ${w.wrongCount} 次", fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Text("删除", color = MaterialTheme.colorScheme.error, fontSize = 13.sp,
                        modifier = Modifier.clickable { store.removeWrong(w) }.padding(8.dp))
                }
            }
            item { Spacer(Modifier.height(16.dp)) }
        }
    }
}

@Composable
fun WrongDetailView(item: WrongItem, store: Store, onBack: () -> Unit,
                    openQuiz: (String, String) -> Unit = { _, _ -> }) {
    Column(Modifier.fillMaxSize()) {
        TopBar("错题", onBack)
        Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)) {
            if (item.material.isNotEmpty()) {
                Text("材料", fontWeight = FontWeight.Bold, color = Teal)
                RichText(item.material, 15)
            }
            RichText(item.stem)
            item.options.forEachIndexed { i, opt ->
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(if (i == item.answer) Color(0xFF2E7D32).copy(alpha = 0.20f)
                                else MaterialTheme.colorScheme.surfaceVariant)
                    .padding(16.dp)) {
                    Text("ABCDEFGH"[i.coerceIn(0, 7)].toString(), fontWeight = FontWeight.Bold,
                        modifier = Modifier.width(28.dp))
                    Box(Modifier.weight(1f)) { RichText(opt) }
                    if (i == item.answer) Text("✓", color = Color(0xFF2E7D32),
                        fontWeight = FontWeight.Bold, fontSize = 18.sp)
                }
            }
            if (item.explain.isNotEmpty()) {
                Text("解析", fontWeight = FontWeight.Bold, color = Teal)
                RichText(item.explain, 15)
            }
            FavNoteBar(store, item.module,
                Question(item.qid, item.stem, item.options, item.answer,
                    item.explain, item.material, item.module), item.src)
            val head = item.module.substringBefore("/")
            val similarCat = FENBI_CATS.firstOrNull {
                it.name == head || it.name.startsWith(head) || head.startsWith(it.name)
            }?.name
            if (similarCat != null) {
                Button(onClick = { openQuiz(similarCat, "相似题 · $similarCat") },
                    Modifier.fillMaxWidth().height(52.dp), shape = RoundedCornerShape(12.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                    Text("练相似题（$similarCat）", fontSize = 16.sp)
                }
            }
            Spacer(Modifier.height(24.dp))
        }
    }
}

// ================= 22 课讲解 + 随堂测 =================
val ADV_LESSONS = setOf("L6", "L8", "L10", "L14", "L15", "L16", "L17", "L18", "L19", "L21", "L22")
fun lessonPassLine(lesson: Lesson, total: Int): Int =
    kotlin.math.ceil(total * if (lesson.id in ADV_LESSONS) 0.8 else 0.7).toInt()

// 0基础学习顺序：基础打底 -> 进阶提速 -> 申论专项（层内按课号）
fun lessonSequence(): List<Lesson> =
    LESSONS.filter { it.mod != "申论" && it.id !in ADV_LESSONS } +
    LESSONS.filter { it.mod != "申论" && it.id in ADV_LESSONS } +
    LESSONS.filter { it.mod == "申论" }
fun nextUnpassedLesson(passed: Set<String>): Lesson? =
    lessonSequence().firstOrNull { it.id !in passed }
fun prevLessonInSequence(lesson: Lesson): Lesson? {
    val seq = lessonSequence()
    val i = seq.indexOfFirst { it.id == lesson.id }
    return if (i > 0) seq[i - 1] else null
}
val ZERO_STEPS = listOf("读懂概念（不懂的词先圈出来）", "记住方法步骤（能自己复述）",
    "例题先自己选，再看解析", "看易错点（想想自己会不会错）",
    "随堂测过关（没过关就回看再测）")

fun parseLessons(): List<Lesson> {
    fun qOf(o: JSONObject?, mod: String): Question? {
        if (o == null) return null
        val optsArr = o.optJSONArray("o") ?: return null
        val opts = (0 until optsArr.length()).map { optsArr.optString(it) }
        return Question(0, o.optString("s"), opts, o.optInt("a", -1), o.optString("w"), "", mod)
    }
    fun strList(o: JSONObject, k: String): List<String> {
        val a = o.optJSONArray(k) ?: return emptyList()
        return (0 until a.length()).map { a.optString(it) }
    }
    val arr = JSONArray(LESSONS_JSON)
    return (0 until arr.length()).mapNotNull { i ->
        val o = arr.optJSONObject(i) ?: return@mapNotNull null
        val mod = o.optString("mod")
        val quizArr = o.optJSONArray("quiz") ?: JSONArray()
        Lesson(o.optString("id"), mod, o.optString("title"), o.optInt("mins"),
            strList(o, "intro"), strList(o, "method"),
            qOf(o.optJSONObject("ex"), mod), qOf(o.optJSONObject("ex2"), mod),
            strList(o, "traps"), o.optString("sum"),
            (0 until quizArr.length()).mapNotNull { qOf(quizArr.optJSONObject(it), mod) },
            o.optString("data"))
    }
}
val LESSONS: List<Lesson> by lazy { parseLessons() }

// 收藏 + 笔记条（刷题/随堂测/错题详情共用）
@Composable
fun FavNoteBar(store: Store, module: String, q: Question, src: String) {
    var showNote by remember(qKeyOf(q)) { mutableStateOf(false) }
    val fav = store.favOf(q)
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(if (fav != null) "★ 已收藏" else "☆ 收藏",
            color = if (fav != null) Teal else MaterialTheme.colorScheme.onSurfaceVariant,
            fontSize = 14.sp,
            modifier = Modifier.clickable { store.toggleFav(module, q, src) }.padding(8.dp))
        Text(if (fav?.note?.isNotEmpty() == true) "笔记（已记）" else "记笔记",
            color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 14.sp,
            modifier = Modifier.clickable { showNote = true }.padding(8.dp))
    }
    if (fav?.note?.isNotEmpty() == true) {
        Text("我的笔记：${fav.note}", fontSize = 14.sp,
            modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp))
                .background(MaterialTheme.colorScheme.surfaceVariant).padding(12.dp))
    }
    if (showNote) {
        var text by remember(qKeyOf(q)) { mutableStateOf(fav?.note ?: "") }
        AlertDialog(
            onDismissRequest = { showNote = false },
            title = { Text("记笔记") },
            text = {
                OutlinedTextField(text, { text = it }, Modifier.fillMaxWidth().height(140.dp),
                    placeholder = { Text("把这道题的要点、易错处或自己的理解记下来…") })
            },
            confirmButton = {
                TextButton(onClick = {
                    store.saveNote(module, q, src, text.trim()); showNote = false
                }) { Text("保存", color = Teal) }
            },
            dismissButton = {
                TextButton(onClick = { showNote = false }) { Text("取消") }
            })
    }
}

// 通用即时判分答题（模块刷题之外的随堂测/时政共用）：一屏一题，选完给解析
@Composable
fun InstantQuizView(
    title: String,
    questions: List<Question>,
    store: Store,
    moduleOf: (Question) -> String,
    src: String,
    recordMain: Boolean = true,
    finishTitle: (Int, Int) -> String = { s, t -> "本组完成 · $s / $t" },
    onFinish: (Int, Int) -> Unit = { _, _ -> },
    onAnswer: (Int, Question, Boolean) -> Unit = { _, _, _ -> },
    onBack: () -> Unit
) {
    // 答题状态按题组 key 保存:store 记录触发重组不重置进度,换一组自动清零;
    // 安卓自有返回栈,点答案无任何 pop 路径(与 iOS 导航弹回不同源)
    val groupKey = title + questions.map { it.s }.hashCode()
    var idx by rememberSaveable(groupKey) { mutableIntStateOf(0) }
    var picked by remember(groupKey) { mutableStateOf<Int?>(null) }
    var score by rememberSaveable(groupKey) { mutableIntStateOf(0) }
    var finished by rememberSaveable(groupKey) { mutableStateOf(false) }
    val scrollState = rememberScrollState()
    LaunchedEffect(idx) { scrollState.scrollTo(0) }
    Column(Modifier.fillMaxSize()) {
        TopBar(title, onBack)
        Column(Modifier.verticalScroll(scrollState).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)) {
            when {
                questions.isEmpty() -> Text("没有题目", color = MaterialTheme.colorScheme.onSurfaceVariant)
                finished -> Column(Modifier.fillMaxWidth().padding(top = 60.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(16.dp)) {
                    Text(finishTitle(score, questions.size), fontSize = 22.sp,
                        fontWeight = FontWeight.Bold)
                    Text("$score / ${questions.size}", fontSize = 36.sp,
                        fontWeight = FontWeight.Bold, color = Teal)
                    Button(onClick = onBack, Modifier.fillMaxWidth().height(52.dp),
                        shape = RoundedCornerShape(12.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                        Text("返回", fontSize = 16.sp)
                    }
                }
                idx < questions.size -> {
                    val q = questions[idx]
                    Row(Modifier.fillMaxWidth()) {
                        Text("${idx + 1}/${questions.size}", fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.weight(1f))
                        Text("已对 $score", fontSize = 12.sp, color = Teal)
                    }
                    LinearProgressIndicator(
                        progress = { (idx + if (picked == null) 0 else 1).toFloat() / questions.size },
                        modifier = Modifier.fillMaxWidth(), color = Teal)
                    if (q.d.isNotEmpty()) {
                        Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                            .background(MaterialTheme.colorScheme.surfaceVariant).padding(16.dp),
                            verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text("材料", fontWeight = FontWeight.Bold, color = Teal)
                            RichText(q.d, 15)
                        }
                    }
                    RichText(q.s)
                    q.o.forEachIndexed { i, opt ->
                        val p = picked
                        val bg = when {
                            p == null -> MaterialTheme.colorScheme.surfaceVariant
                            i == q.a -> Color(0xFF2E7D32).copy(alpha = 0.20f)
                            i == p -> Color(0xFFC62828).copy(alpha = 0.20f)
                            else -> MaterialTheme.colorScheme.surfaceVariant
                        }
                        Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                            .background(bg)
                            .clickable(enabled = p == null) {
                                picked = i
                                val ok = i == q.a
                                if (ok) score += 1
                                if (recordMain) store.record(moduleOf(q), q, ok, i, src)
                                onAnswer(idx, q, ok)
                            }.padding(16.dp)) {
                            Text("ABCDEFGH"[i.coerceIn(0, 7)].toString(),
                                fontWeight = FontWeight.Bold, modifier = Modifier.width(28.dp))
                            Box(Modifier.weight(1f)) { RichText(opt) }
                            if (p != null) {
                                if (i == q.a) Text("✓", color = Color(0xFF2E7D32),
                                    fontWeight = FontWeight.Bold, fontSize = 18.sp)
                                else if (i == p) Text("✕", color = Color(0xFFC62828),
                                    fontWeight = FontWeight.Bold, fontSize = 18.sp)
                            }
                        }
                    }
                    if (picked != null) {
                        if (q.w.isNotEmpty()) {
                            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                                .background(MaterialTheme.colorScheme.surfaceVariant).padding(16.dp),
                                verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                Text("解析", fontWeight = FontWeight.Bold, color = Teal)
                                RichText(q.w, 15)
                            }
                        }
                        if (recordMain) FavNoteBar(store, moduleOf(q), q, src)
                        Button(onClick = {
                            picked = null
                            if (idx + 1 >= questions.size) {
                                finished = true; onFinish(score, questions.size)
                            } else idx += 1
                        }, Modifier.fillMaxWidth().height(52.dp),
                            shape = RoundedCornerShape(12.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                            Text(if (idx + 1 >= questions.size) "看结果" else "下一题", fontSize = 16.sp)
                        }
                    }
                }
            }
            Spacer(Modifier.height(24.dp))
        }
    }
}

@Composable
fun LessonListView(store: Store, openLesson: (Lesson) -> Unit, onBack: () -> Unit) {
    // 三层：基础打底（非进阶非申论）→ 进阶提速（ADV 非申论）→ 申论弱项专项
    val groups = listOf(
        Triple("第一层 · 基础打底",
            "目标：先懂方法、会做基础题 · 过关线 ≥7/10",
            LESSONS.filter { it.mod != "申论" && it.id !in ADV_LESSONS }),
        Triple("第二层 · 进阶提速",
            "目标：提速与难题突破 · 过关线 ≥8/10",
            LESSONS.filter { it.mod != "申论" && it.id in ADV_LESSONS }),
        Triple("第三层 · 申论弱项专项",
            "目标：补申论弱项、按题型突破 · 过关线按随堂测题量折算（基础 70% / 进阶 80%，如 5 题 ≥4）",
            LESSONS.filter { it.mod == "申论" })
    )
    val passedCount = LESSONS.count { it.id in store.lessonPassed }
    val nextLesson = nextUnpassedLesson(store.lessonPassed)
    Column(Modifier.fillMaxSize()) {
        TopBar("22 课讲解", onBack)
        LazyColumn(Modifier.padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            item {
                Column(Modifier.padding(vertical = 6.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text("总进度：已过关 $passedCount/22 课", fontWeight = FontWeight.Bold,
                        fontSize = 16.sp, color = Teal)
                    if (passedCount > 0) LinearProgressIndicator(
                        progress = { passedCount.toFloat() / 22f },
                        modifier = Modifier.fillMaxWidth(), color = Teal)
                    Text("先教再考：按三层顺序学，学完一课做随堂测，过关再进下一课（申论课 L13 为 5 题，≥4 过关）",
                        fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            if (LESSONS.isEmpty()) {
                item { Text("课程数据加载失败，请更新到最新版。", color = MaterialTheme.colorScheme.error) }
            }
            item {
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(Teal.copy(alpha = 0.10f)).padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("0基础路线", fontWeight = FontWeight.Bold, fontSize = 15.sp, color = Teal)
                    Text("一天一课就够：先懂方法 → 例题自己做 → 随堂测过关，没过关不进下一课；错题第二天在错题本重练一遍。",
                        fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    if (nextLesson != null) {
                        Text("▶ 继续学习：${nextLesson.id} ${nextLesson.title}（约${nextLesson.mins}分钟）",
                            fontWeight = FontWeight.Bold, fontSize = 14.sp, color = Teal,
                            modifier = Modifier.clickable { openLesson(nextLesson) }.padding(vertical = 4.dp))
                    } else if (LESSONS.isNotEmpty()) {
                        Text("22课全部过关 🎉 接下来刷题巩固 + 每周一套模考，别停手。",
                            fontWeight = FontWeight.Bold, fontSize = 14.sp, color = Teal)
                    }
                }
            }
            groups.forEach { (groupTitle, groupDesc, groupLessons) ->
                if (groupLessons.isNotEmpty()) {
                    item(key = groupTitle) {
                        Column(Modifier.padding(top = 10.dp, bottom = 2.dp),
                            verticalArrangement = Arrangement.spacedBy(3.dp)) {
                            Text("$groupTitle（${groupLessons.count { it.id in store.lessonPassed }}/${groupLessons.size} 已过关）",
                                fontWeight = FontWeight.Bold, fontSize = 16.sp, color = Teal)
                            Text(groupDesc, fontSize = 12.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                    items(groupLessons, key = { it.id }) { l ->
                        val passed = l.id in store.lessonPassed
                        val best = store.lessonBest[l.id]
                        Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                            .background(MaterialTheme.colorScheme.surfaceVariant)
                            .clickable { openLesson(l) }.padding(14.dp),
                            verticalAlignment = Alignment.CenterVertically) {
                            Text(l.id, fontWeight = FontWeight.Bold, color = Teal,
                                modifier = Modifier.width(40.dp))
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                Text(l.title, fontSize = 15.sp)
                                Text("${l.mod} · ${l.mins} 分钟 · " +
                                    (if (l.id in ADV_LESSONS) "进阶" else "基础") +
                                    (if (best != null) " · 最高 ${best.first}/${best.second}" else "") +
                                    (if (nextLesson?.id == l.id) " · 下一课" else ""),
                                    fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                            Text(if (passed) "已过关 ✓" else "›",
                                color = if (passed) Teal else MaterialTheme.colorScheme.onSurfaceVariant,
                                fontSize = if (passed) 13.sp else 20.sp)
                        }
                    }
                }
            }
            item { Spacer(Modifier.height(16.dp)) }
        }
    }
}

@Composable
fun LessonExample(q: Question, label: String) {
    // 0基础例题：先自己选再看解析（picked=-2未选，-1直接看解析）
    var picked by rememberSaveable(q.s) { mutableIntStateOf(-2) }
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
        .background(MaterialTheme.colorScheme.surfaceVariant).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(label, fontWeight = FontWeight.Bold, color = Teal)
        RichText(q.s, 15)
        if (picked == -2) Text("先自己选一个，再看解析 👇",
            fontSize = 12.sp, fontWeight = FontWeight.Bold, color = Teal)
        q.o.forEachIndexed { i, opt ->
            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(8.dp))
                .background(when {
                    picked != -2 && i == q.a -> Color(0xFF2E7D32).copy(alpha = 0.15f)
                    picked == i -> MaterialTheme.colorScheme.error.copy(alpha = 0.12f)
                    else -> Color.Transparent
                })
                .clickable { if (picked == -2) picked = i }.padding(8.dp)) {
                Text("ABCDEFGH"[i.coerceIn(0, 7)].toString(), fontWeight = FontWeight.Bold,
                    color = when {
                        picked != -2 && i == q.a -> Color(0xFF2E7D32)
                        picked == i -> MaterialTheme.colorScheme.error
                        else -> MaterialTheme.colorScheme.onSurface
                    },
                    modifier = Modifier.width(26.dp))
                Box(Modifier.weight(1f)) { RichText(opt, 15) }
                if (picked != -2 && i == q.a) Text("✓", color = Color(0xFF2E7D32), fontWeight = FontWeight.Bold)
                else if (picked == i) Text("✗", color = MaterialTheme.colorScheme.error, fontWeight = FontWeight.Bold)
            }
        }
        if (picked != -2) {
            Text(when {
                picked < 0 -> "答案：${"ABCDEFGH"[q.a.coerceIn(0, 7)]}"
                picked == q.a -> "选对了 ✓ 方法对上了"
                else -> "选错了 ✗ 看解析错在哪一步"
            }, fontWeight = FontWeight.Bold,
                color = if (picked == q.a) Color(0xFF2E7D32) else Teal)
            if (q.w.isNotEmpty()) RichText(q.w, 14)
            Text("再想一次（重做例题）", color = Teal, fontWeight = FontWeight.Bold,
                modifier = Modifier.clickable { picked = -2 }.padding(vertical = 4.dp))
        } else {
            Text("实在不会，直接看解析", color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.clickable { picked = -1 }.padding(vertical = 4.dp))
        }
    }
}

@Composable
fun LessonDetailView(lesson: Lesson, store: Store, startQuiz: () -> Unit,
                     openQuiz: (String, String, Int) -> Unit, onBack: () -> Unit) {
    val total = if (lesson.mod == "申论") {
        val idx = LESSONS.indexOfFirst { it.id == lesson.id }
        minOf(10, LESSONS.take(idx + 1).filter { it.mod == "申论" }.sumOf { it.quiz.size })
    } else 10
    val pass = lessonPassLine(lesson, total)
    // 学完直达刷题：课 → 对口小类（申论课不跳行测，见下方提示）
    val drill: Pair<String, String>? = when (lesson.id) {
        "L1" -> "言语理解与表达/逻辑填空" to "逻辑填空"
        "L2" -> "言语理解与表达/片段阅读" to "片段阅读"
        "L3" -> "言语理解与表达/语句表达" to "语句表达"
        "L4" -> "判断推理/图形推理" to "图形推理"
        "L5" -> "判断推理/定义判断" to "定义判断"
        "L6" -> "判断推理/逻辑判断" to "逻辑判断"
        "L7" -> "数量关系/方程与经济利润" to "方程与经济利润"
        "L8" -> "数量关系/行程与工程" to "行程与工程"
        "L9" -> "资料分析/增长" to "增长"
        "L10" -> "资料分析/比重与平均数" to "比重与平均数"
        "L11" -> "常识判断/法律常识" to "法律常识"
        "L12" -> "常识判断/科技常识" to "科技常识"
        "L15" -> "言语理解与表达/细节判断" to "细节判断"
        "L16" -> "判断推理/真假推理" to "真假推理"
        "L17" -> "数量关系/几何" to "几何"
        "L18" -> "数量关系/浓度与年龄" to "浓度与年龄"
        "L19" -> "资料分析/综合分析" to "综合分析"
        "L20" -> "政治理论" to "政治理论"
        else -> null
    }
    Column(Modifier.fillMaxSize()) {
        TopBar("${lesson.id} · ${lesson.title}", onBack)
        Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Text("${lesson.mod} · 约 ${lesson.mins} 分钟 · ${if (lesson.id in ADV_LESSONS) "进阶课" else "基础课"}" +
                (store.lessonBest[lesson.id]?.let { " · 最高 ${it.first}/${it.second}" } ?: "") +
                (if (lesson.id in store.lessonPassed) " · 已过关 ✓" else ""),
                fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                .background(Teal.copy(alpha = 0.10f)).padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text("① 先懂方法  ② 看例题  ③ 随堂测过关",
                    fontWeight = FontWeight.Bold, fontSize = 15.sp, color = Teal)
                Text("按顺序学：先看讲解与方法步骤，再做例题精讲，最后随堂测过关，再直达刷题巩固。",
                    fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                .background(MaterialTheme.colorScheme.surfaceVariant).padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("这节课学完能做到", fontWeight = FontWeight.Bold, fontSize = 15.sp, color = Teal)
                Text("用本课方法做对口题，随堂测拿到 $pass/$total 分过关。0基础不用一次学完：" +
                    "讲解约${maxOf(10, lesson.mins - 25)}分钟 → 例题自己做约10分钟 → 随堂测约15分钟，中间可以休息。",
                    fontSize = 13.sp, lineHeight = 20.sp)
                val prev = prevLessonInSequence(lesson)
                if (prev != null && prev.id !in store.lessonPassed) {
                    Text("⚠️ 建议先过关上一课 ${prev.id}「${prev.title}」，地基没打好这课会越学越糊涂（也可以先看，不强拦）。",
                        fontSize = 13.sp, lineHeight = 20.sp, color = MaterialTheme.colorScheme.error)
                }
            }
            var stepsDone by rememberSaveable(lesson.id) { mutableStateOf("") }
            val doneSet = stepsDone.split(",").mapNotNull { it.toIntOrNull() }.toSet()
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                .background(MaterialTheme.colorScheme.surfaceVariant).padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text("五步清单 · 照着走（已完成 ${doneSet.size}/${ZERO_STEPS.size}）",
                    fontWeight = FontWeight.Bold, fontSize = 15.sp, color = Teal)
                ZERO_STEPS.forEachIndexed { i, t ->
                    Row(Modifier.fillMaxWidth().clickable {
                        stepsDone = (if (i in doneSet) doneSet - i else doneSet + i)
                            .sorted().joinToString(",")
                    }.padding(vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically) {
                        Text(if (i in doneSet) "☑" else "☐",
                            color = if (i in doneSet) Teal else MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.width(28.dp))
                        Text(t, fontSize = 14.sp,
                            color = if (i in doneSet) MaterialTheme.colorScheme.onSurfaceVariant
                                    else MaterialTheme.colorScheme.onSurface)
                    }
                }
                Text("点一行打勾。五步全勾再进下一课，掌握比赶进度重要。",
                    fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Text("先讲清", fontWeight = FontWeight.Bold, fontSize = 17.sp, color = Teal)
            if (lesson.intro.isEmpty() && lesson.method.isEmpty()) {
                Text("本课讲解数据缺失，请更新到最新版。", color = MaterialTheme.colorScheme.error)
            }
            lesson.intro.forEach { Text(it, fontSize = 16.sp, lineHeight = 25.sp) }
            if (lesson.data.isNotEmpty()) {
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant).padding(16.dp)) {
                    RichText(lesson.data, 15)
                }
            }
            Text("方法步骤", fontWeight = FontWeight.Bold, fontSize = 17.sp, color = Teal)
            lesson.method.forEachIndexed { i, m ->
                Row {
                    Text("${i + 1}.", fontWeight = FontWeight.Bold, color = Teal,
                        modifier = Modifier.width(28.dp))
                    Text(m, fontSize = 16.sp, lineHeight = 25.sp, modifier = Modifier.weight(1f))
                }
            }
            lesson.ex?.let { LessonExample(it, "例题精讲") }
            lesson.ex2?.let { LessonExample(it, "例题精讲二") }
            Text("易错点", fontWeight = FontWeight.Bold, fontSize = 17.sp, color = Teal)
            lesson.traps.forEach { Text("· $it", fontSize = 15.sp, lineHeight = 24.sp) }
            if (lesson.sum.isNotEmpty()) {
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(Teal.copy(alpha = 0.10f)).padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("一句话记住 · 本课小结", fontWeight = FontWeight.Bold, color = Teal)
                    Text(lesson.sum, fontSize = 15.sp, lineHeight = 24.sp)
                }
            }
            val bestRec = store.lessonBest[lesson.id]
            if (bestRec != null && lesson.id !in store.lessonPassed) {
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(MaterialTheme.colorScheme.error.copy(alpha = 0.08f)).padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text("没过关怎么办", fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.error)
                    Text("还差 ${maxOf(0, pass - bestRec.first)} 分，别硬进下一课：①回看上面易错点 " +
                        "②例题重新自己做一遍 ③开始随堂测换一组再测。测到过关为止，这课才算学会。",
                        fontSize = 13.sp, lineHeight = 20.sp)
                }
            } else if (lesson.id in store.lessonPassed) {
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(Teal.copy(alpha = 0.10f)).padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text("已过关 · 下一步", fontWeight = FontWeight.Bold, color = Teal)
                    Text("先直达刷题巩固10道，明天把错题本里本课的错题重练一遍，再进下一课。" +
                        "隔几天回来重测一次，还能过关才算真掌握。",
                        fontSize = 13.sp, lineHeight = 20.sp)
                }
            }
            Button(onClick = startQuiz, Modifier.fillMaxWidth().height(52.dp),
                shape = RoundedCornerShape(12.dp),
                colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                Text("开始随堂测（$total 道 · ≥$pass 分过关）", fontSize = 16.sp)
            }
            if (drill != null) {
                val (drillKey, drillName) = drill
                OutlinedButton(
                    onClick = { openQuiz(drillKey, "学完直达 · $drillName", 10) },
                    modifier = Modifier.fillMaxWidth().height(52.dp),
                    shape = RoundedCornerShape(12.dp)) {
                    Text("学完直达刷题 · $drillName（10 题）", fontSize = 16.sp, color = Teal)
                }
            } else if (lesson.mod == "申论") {
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(Teal.copy(alpha = 0.10f)).padding(14.dp)) {
                    Text("申论课不跳行测：学完返回后点底部「申论」页签，按题型选真题练习。",
                        fontSize = 13.sp, color = Teal)
                }
            }
            Spacer(Modifier.height(24.dp))
        }
    }
}

// 随堂测抽题：非申论课按 lesson-questions.json 对口映射抽 10（多取 30 候选，
// 只加载涉及的分片）；申论课用本课及之前申论课的累计内置题（L13 只有 5 道）
suspend fun drawLessonQuiz(store: Store, lesson: Lesson): List<Question> {
    if (lesson.mod == "申论") {
        val idx = LESSONS.indexOfFirst { it.id == lesson.id }
        val pool = LESSONS.take(idx + 1).filter { it.mod == "申论" }.flatMap { it.quiz }
        return pool.shuffled().take(10)
    }
    val mapText = store.fetchData("lesson-questions.json")
    val map = withContext(Dispatchers.Default) {
        JSONObject(mapText).optJSONObject(lesson.id)
    } ?: throw Exception("本课对口题索引缺失，请联网重试")
    val pairs = mutableListOf<Pair<String, Int>>()
    map.keys().forEach { file ->
        val ids = map.optJSONArray(file) ?: return@forEach
        for (i in 0 until ids.length()) pairs.add(file to ids.optInt(i))
    }
    val take = pairs.shuffled().take(30)
    val byFile = take.groupBy({ it.first }, { it.second })
    val found = mutableMapOf<Int, Question>()
    for ((file, ids) in byFile) {
        // 走分片 LRU 缓存（与分类刷题共用），不再每课整片重解析
        store.chunkQuestions(file, ids.toSet()).forEach { q ->
            found[q.id] = q.copy(mod = lesson.mod)
        }
    }
    val matched = take.mapNotNull { found[it.second] }.distinctBy { it.id }
    if (matched.size >= 10) return matched.take(10)
    // 对口题不足时用本课内置题补位（与网页版 fallback 一致）
    val extra = lesson.quiz.shuffled()
    return (matched + extra).distinctBy { it.s }.take(10)
}

@Composable
fun LessonQuizView(lesson: Lesson, store: Store, onBack: () -> Unit) {
    var questions by remember { mutableStateOf<List<Question>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    fun load() {
        loading = true; error = null
        scope.launch {
            try {
                val qs = drawLessonQuiz(store, lesson)
                if (qs.isEmpty()) throw Exception("抽题失败，请联网后重试")
                questions = qs
            } catch (e: Exception) { error = e.message ?: "抽题失败" }
            loading = false
        }
    }
    LaunchedEffect(lesson.id) { if (questions.isEmpty()) load() }
    when {
        loading -> Column(Modifier.fillMaxSize()) {
            TopBar("${lesson.title} · 随堂测", onBack)
            Column(Modifier.fillMaxWidth().padding(top = 80.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp)) {
                CircularProgressIndicator(color = Teal)
                Text("正在抽对口题…首次需联网下载分片，之后离线",
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        error != null -> Column(Modifier.fillMaxSize()) {
            TopBar("${lesson.title} · 随堂测", onBack)
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text("抽题失败：$error", color = MaterialTheme.colorScheme.error)
                Button(onClick = { load() },
                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) { Text("重试") }
            }
        }
        else -> InstantQuizView(
            title = "${lesson.title} · 随堂测",
            questions = questions,
            store = store,
            moduleOf = { lesson.mod },
            src = lesson.title + " · 随堂测",
            finishTitle = { s, t ->
                if (s >= lessonPassLine(lesson, t)) "过关！这一课掌握了"
                else "还差一点，未过关（需 ≥${lessonPassLine(lesson, t)} 分）"
            },
            onFinish = { s, t -> store.recordLesson(lesson, s, t, lessonPassLine(lesson, t)) },
            onBack = onBack
        )
    }
}

// ================= 收藏夹 =================
@Composable
fun FavListView(store: Store, openFav: (FavItem) -> Unit, onBack: () -> Unit) {
    Column(Modifier.fillMaxSize()) {
        TopBar("收藏夹（${store.favs.size}）", onBack)
        if (store.favs.isEmpty()) {
            Text("收藏夹是空的。做题时点「☆ 收藏」就能把好题留下来，点「记笔记」可以把想法记在题上。",
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(16.dp))
        }
        LazyColumn(Modifier.padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(store.favs) { f ->
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant)
                    .clickable { openFav(f) }.padding(14.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(cleanHtml(f.stem), fontSize = 15.sp, maxLines = 2,
                            overflow = TextOverflow.Ellipsis)
                        Text("${f.module}" + (if (f.note.isNotEmpty()) " · 有笔记" else "") +
                            (if (f.day.isNotEmpty()) " · ${f.day}" else ""),
                            fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        if (f.note.isNotEmpty()) Text("笔记：${f.note}", fontSize = 13.sp,
                            color = Teal, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    }
                    Text("删除", color = MaterialTheme.colorScheme.error, fontSize = 13.sp,
                        modifier = Modifier.clickable { store.removeFav(f.key) }.padding(8.dp))
                }
            }
            item { Spacer(Modifier.height(16.dp)) }
        }
    }
}

@Composable
fun FavDetailView(item: FavItem, store: Store, onBack: () -> Unit) {
    val current = store.favs.firstOrNull { it.key == item.key } ?: item
    var noteText by remember(item.key) { mutableStateOf(current.note) }
    Column(Modifier.fillMaxSize()) {
        TopBar("收藏题目", onBack)
        Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)) {
            if (current.material.isNotEmpty()) {
                Text("材料", fontWeight = FontWeight.Bold, color = Teal)
                RichText(current.material, 15)
            }
            RichText(current.stem)
            current.options.forEachIndexed { i, opt ->
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(if (i == current.answer) Color(0xFF2E7D32).copy(alpha = 0.20f)
                                else MaterialTheme.colorScheme.surfaceVariant)
                    .padding(16.dp)) {
                    Text("ABCDEFGH"[i.coerceIn(0, 7)].toString(), fontWeight = FontWeight.Bold,
                        modifier = Modifier.width(28.dp))
                    Box(Modifier.weight(1f)) { RichText(opt) }
                    if (i == current.answer) Text("✓", color = Color(0xFF2E7D32),
                        fontWeight = FontWeight.Bold, fontSize = 18.sp)
                }
            }
            if (current.explain.isNotEmpty()) {
                Text("解析", fontWeight = FontWeight.Bold, color = Teal)
                RichText(current.explain, 15)
            }
            Text("我的笔记", fontWeight = FontWeight.Bold, color = Teal)
            OutlinedTextField(noteText, { noteText = it },
                Modifier.fillMaxWidth().height(120.dp),
                placeholder = { Text("把要点、易错处或自己的理解记下来…") })
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Button(onClick = { store.updateFavNote(item.key, noteText.trim()) },
                    Modifier.weight(1f).height(48.dp), shape = RoundedCornerShape(12.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                    Text("保存笔记")
                }
                OutlinedButton(onClick = { store.removeFav(item.key); onBack() },
                    Modifier.weight(1f).height(48.dp), shape = RoundedCornerShape(12.dp)) {
                    Text("取消收藏", color = MaterialTheme.colorScheme.error)
                }
            }
            Spacer(Modifier.height(24.dp))
        }
    }
}

// ================= 每月时政 =================
data class SzItem(val d: String, val t: String, val star: Boolean, val s: String,
                  val p: String, val src: String, val url: String, val c: String)
data class SzMonth(val key: String, val label: String, val items: List<SzItem>)
data class SzData(val months: List<SzMonth>, val questions: List<Question>, val source: String)

fun parseSz(text: String, source: String): SzData {
    val root = JSONObject(text)
    val monthsArr = root.optJSONArray("months") ?: JSONArray()
    val months = (0 until monthsArr.length()).mapNotNull { i ->
        val m = monthsArr.optJSONObject(i) ?: return@mapNotNull null
        val itemsArr = m.optJSONArray("items") ?: JSONArray()
        SzMonth(m.optString("key"), m.optString("label"),
            (0 until itemsArr.length()).mapNotNull { j ->
                val o = itemsArr.optJSONObject(j) ?: return@mapNotNull null
                SzItem(o.optString("d"), o.optString("t"), o.optBoolean("star"),
                    o.optString("s"), o.optString("p"), o.optString("src"),
                    o.optString("url"), o.optString("c"))
            })
    }
    val qArr = root.optJSONArray("questions") ?: JSONArray()
    val questions = (0 until qArr.length()).mapNotNull { i ->
        val o = qArr.optJSONObject(i) ?: return@mapNotNull null
        val optsArr = o.optJSONArray("opts") ?: return@mapNotNull null
        Question(i, o.optString("q"),
            (0 until optsArr.length()).map { optsArr.optString(it) },
            o.optInt("a", -1), o.optString("e"), "", "时政")
    }.filter { it.o.size >= 2 && it.a in it.o.indices }
    return SzData(months, questions, source)
}

// 与网页版 szMergeCloud 一致：云端行按 id 覆盖快照，新行追加；题目按下标覆盖/追加，跳号丢弃
fun mergeSzCloud(snap: SzData, itemRows: JSONArray, qRows: JSONArray): SzData {
    val monthKeys = listOf("JAN","FEB","MAR","APR","MAY","JUN","JUL","AUG","SEP","OCT","NOV","DEC")
    val months = (0 until 12).map { m ->
        val mo = snap.months.getOrNull(m) ?: SzMonth(monthKeys[m], "${m + 1} 月", emptyList())
        val items = mo.items.mapIndexed { j, it ->
            ("2026-%02d-%03d".format(m + 1, j)) to it
        }.toMutableList()
        mo to items
    }
    for (i in 0 until itemRows.length()) {
        val r = itemRows.optJSONObject(i) ?: continue
        val mi = r.optInt("month") - 1
        val id = r.optString("id")
        if (mi !in 0..11 || id.isEmpty()) continue
        val item = SzItem(r.optString("d"), r.optString("t"), r.optBoolean("star"),
            r.optString("s"), r.optString("p"), r.optString("src"),
            r.optString("url"), r.optString("c"))
        val list = months[mi].second
        val found = list.indexOfFirst { it.first == id }
        if (found >= 0) list[found] = id to item else list.add(id to item)
    }
    val mergedMonths = months.map { (mo, items) ->
        SzMonth(mo.key, mo.label, items.sortedBy { it.first }.map { it.second })
    }
    val qs = snap.questions.toMutableList()
    val rows = (0 until qRows.length()).mapNotNull { qRows.optJSONObject(it) }
        .sortedBy { it.optInt("id") }
    for (q in rows) {
        val optsArr = q.optJSONArray("opts") ?: continue
        val qq = Question(q.optInt("id"), q.optString("q"),
            (0 until optsArr.length()).map { optsArr.optString(it) },
            q.optInt("a", -1), q.optString("e"), "", "时政")
        when {
            qq.id in qs.indices -> qs[qq.id] = qq
            qq.id == qs.size -> qs.add(qq)
            // 云端 id 跳号直接丢弃，绝不让下标错位
        }
    }
    return SzData(mergedMonths, qs, "云端最新")
}

fun szToJson(d: SzData): String {
    val months = JSONArray()
    d.months.forEach { m ->
        val items = JSONArray()
        m.items.forEach { it ->
            items.put(JSONObject().put("d", it.d).put("t", it.t).put("star", it.star)
                .put("s", it.s).put("p", it.p).put("src", it.src).put("url", it.url)
                .apply { if (it.c.isNotEmpty()) put("c", it.c) })
        }
        months.put(JSONObject().put("key", m.key).put("label", m.label).put("items", items))
    }
    val qs = JSONArray()
    d.questions.forEach { q ->
        qs.put(JSONObject().put("q", q.s).put("opts", JSONArray(q.o))
            .put("a", q.a).put("e", q.w))
    }
    return JSONObject().put("months", months).put("questions", qs).toString()
}

// 快照保底 + Supabase 云端（shizheng_items/questions）；无 key/离线用缓存或快照
suspend fun loadShizheng(store: Store): SzData {
    val snapText = store.fetchData("shizheng.json")
    val snap = withContext(Dispatchers.Default) { parseSz(snapText, "内置快照") }
    if (store.supabaseKey.isEmpty()) return snap
    return try {
        val headers = mapOf("apikey" to store.supabaseKey,
            "Authorization" to "Bearer ${store.supabaseKey}", "Accept" to "application/json")
        val merged = withContext(Dispatchers.IO) {
            val items = JSONArray(store.httpGet(
                "$SUPABASE_URL/rest/v1/shizheng_items?select=*&order=month.asc,idx.asc", headers, 6000))
            val qs = JSONArray(store.httpGet(
                "$SUPABASE_URL/rest/v1/shizheng_questions?select=*&order=id.asc", headers, 6000))
            mergeSzCloud(snap, items, qs)
        }
        // 合并版缓存本地，离线也能看最新
        try { File(store.cacheDir, "shizheng-cloud.json").writeText(szToJson(merged)) }
        catch (e: Exception) { }
        merged
    } catch (e: Exception) {
        val cache = File(store.cacheDir, "shizheng-cloud.json")
        if (cache.exists() && cache.length() > 100) {
            try { return parseSz(cache.readText(), "本机缓存") } catch (e2: Exception) { }
        }
        snap
    }
}

@Composable
fun ShizhengView(store: Store, openMonth: (SzMonth) -> Unit,
                 startQuiz: (List<Question>, Boolean) -> Unit, onBack: () -> Unit) {
    var data by remember { mutableStateOf<SzData?>(null) }
    var error by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    fun load() {
        error = null
        scope.launch {
            try { data = loadShizheng(store) }
            catch (e: Exception) { error = e.message ?: "加载失败" }
        }
    }
    LaunchedEffect(Unit) { if (data == null) load() }
    Column(Modifier.fillMaxSize()) {
        TopBar("每月时政", onBack)
        val d = data
        when {
            error != null -> Column(Modifier.padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text("时政数据加载失败（首次需联网）：$error",
                    color = MaterialTheme.colorScheme.error)
                Button(onClick = { load() },
                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) { Text("重试") }
            }
            d == null -> Column(Modifier.fillMaxWidth().padding(top = 80.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp)) {
                CircularProgressIndicator(color = Teal)
                Text("加载时政…", color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            else -> LazyColumn(Modifier.padding(horizontal = 16.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)) {
                item {
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp),
                        modifier = Modifier.padding(vertical = 6.dp)) {
                        Text("2026 年时政 · ${d.months.sumOf { it.items.size }} 条 · 刷题 ${d.questions.size} 道",
                            fontWeight = FontWeight.Bold, fontSize = 16.sp)
                        Text("数据来源：${d.source}" +
                            if (store.supabaseKey.isEmpty() && d.source != "云端最新")
                                "（未配置云端 key，显示的可能不是最新；去「我的」粘贴 key 即可自动更新）" else "",
                            fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            StatCard("累计组数", "${store.szHistory.size}", Modifier.weight(1f))
                            StatCard("最近成绩",
                                store.szHistory.lastOrNull()?.let { "${it.second}/${it.third}" } ?: "—",
                                Modifier.weight(1f))
                            StatCard("时政错题", "${store.szWrongs.size} 道", Modifier.weight(1f))
                        }
                        Button(onClick = {
                            startQuiz(d.questions.shuffled().take(10), false)
                        }, Modifier.fillMaxWidth().height(52.dp), shape = RoundedCornerShape(12.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                            Text("开始刷题（10 道）", fontSize = 16.sp)
                        }
                        if (store.szWrongs.isNotEmpty()) {
                            OutlinedButton(onClick = {
                                startQuiz(d.questions.filter { it.id in store.szWrongs }, true)
                            }, Modifier.fillMaxWidth().height(48.dp), shape = RoundedCornerShape(12.dp)) {
                                Text("错题重做（${store.szWrongs.size} 道）", color = Teal)
                            }
                            Text("清空时政错题", fontSize = 13.sp,
                                color = MaterialTheme.colorScheme.error,
                                modifier = Modifier.clickable { store.clearSzWrongs() }.padding(4.dp))
                        }
                    }
                }
                items(d.months.filter { it.items.isNotEmpty() }.reversed()) { m ->
                    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                        .background(MaterialTheme.colorScheme.surfaceVariant)
                        .clickable { openMonth(m) }.padding(16.dp),
                        verticalAlignment = Alignment.CenterVertically) {
                        Text("2026 年 ${m.label}", fontSize = 16.sp, modifier = Modifier.weight(1f))
                        Text("${m.items.size} 条", color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Text("  ›", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 18.sp)
                    }
                }
                item { Spacer(Modifier.height(16.dp)) }
            }
        }
    }
}

@Composable
fun SzMonthView(month: SzMonth, onBack: () -> Unit) {
    Column(Modifier.fillMaxSize()) {
        TopBar("2026 年 ${month.label}时政", onBack)
        LazyColumn(Modifier.padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)) {
            items(month.items) { it ->
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant).padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("${month.label} ${it.d} 日", fontSize = 12.sp, color = Teal,
                            fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                        if (it.star) Text("★ 本月最重要", fontSize = 12.sp,
                            color = Color(0xFFB7791F), fontWeight = FontWeight.Bold)
                    }
                    Text(it.t, fontSize = 16.sp, fontWeight = FontWeight.SemiBold, lineHeight = 23.sp)
                    if (it.s.isNotEmpty()) Text(it.s, fontSize = 14.sp, lineHeight = 22.sp)
                    if (it.p.isNotEmpty()) Text("考点：${it.p}", fontSize = 13.sp,
                        color = Teal, lineHeight = 20.sp)
                    if (it.c.isNotEmpty()) Text("⚠ ${it.c}", fontSize = 12.sp,
                        color = Color(0xFFB7791F))
                    if (it.src.isNotEmpty()) Text("来源：${it.src}", fontSize = 12.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            item { Spacer(Modifier.height(16.dp)) }
        }
    }
}

@Composable
fun SzQuizView(questions: List<Question>, redo: Boolean, store: Store, onBack: () -> Unit) {
    val wrongIds = remember { mutableStateListOf<Int>() }
    InstantQuizView(
        title = if (redo) "时政错题重做" else "时政刷题",
        questions = questions,
        store = store,
        moduleOf = { "时政" },
        src = "每月时政",
        recordMain = false,
        onAnswer = { _, q, ok -> if (!ok) wrongIds.add(q.id) },
        onFinish = { s, t -> store.recordSz(s, t, wrongIds.toList(), redo) },
        onBack = onBack
    )
}

// ================= 模考 =================
data class MockInfo(val id: String, val file: String, val date: String, val title: String)
val MOCKS = listOf(
    MockInfo("mock-01", "mock-01.json", "2027-02-06", "完整模拟考 1"),
    MockInfo("mock-02", "mock-02.json", "2027-02-13", "完整模拟考 2"),
    MockInfo("mock-03", "mock-03.json", "2027-02-20", "完整模拟考 3"),
    MockInfo("mock-04", "mock-04.json", "2027-02-27", "完整模拟考 4"),
    MockInfo("mock-05", "mock-05.json", "2027-03-06", "完整模拟考 5"),
    MockInfo("mock-06", "mock-06.json", "2027-03-10", "完整模拟考 6")
)

fun fmtClock(sec: Int): String {
    val s = maxOf(0, sec)
    return "%02d:%02d".format(s / 60, s % 60)
}

@Composable
fun MockListView(store: Store, startMock: (MockInfo) -> Unit, resumeMock: () -> Unit,
                 openReview: () -> Unit, onBack: () -> Unit) {
    Column(Modifier.fillMaxSize()) {
        TopBar("模拟考试", onBack)
        LazyColumn(Modifier.padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            item {
                Text("行测 120 题 · 120 分钟 · 60 分过关（常识 20 / 言语 35 / 数量 15 / 判断 20 / 图形 10 / 资料 20）。暂停会遮题停表；进度自动保存，杀进程后可续考。",
                    fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(vertical = 6.dp))
            }
            if (store.mockProgressJson != null) {
                item {
                    val p = try { JSONObject(store.mockProgressJson!!) } catch (e: Exception) { null }
                    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                        .background(Teal.copy(alpha = 0.12f)).padding(16.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Text("有未交卷的模考：${p?.optString("title") ?: ""}",
                            fontWeight = FontWeight.Bold)
                        Text("已答 ${p?.optJSONArray("picked")?.let { a ->
                            (0 until a.length()).count { a.optInt(it) >= 0 } } ?: 0} 题 · " +
                            "剩余 ${fmtClock(p?.optInt("seconds") ?: 0)}",
                            fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            Button(onClick = resumeMock, Modifier.weight(1f).height(48.dp),
                                shape = RoundedCornerShape(12.dp),
                                colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                                Text("继续考试")
                            }
                            OutlinedButton(onClick = { store.saveMockProgress(null) },
                                Modifier.weight(1f).height(48.dp), shape = RoundedCornerShape(12.dp)) {
                                Text("放弃这次", color = MaterialTheme.colorScheme.error)
                            }
                        }
                    }
                }
            }
            items(MOCKS) { m ->
                val best = store.mockHistory.filter { it.id == m.id }.maxOfOrNull { it.score }
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant)
                    .clickable { startMock(m) }.padding(16.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                        Text("${m.title} · ${m.date}", fontSize = 16.sp)
                        Text("120 题 · 120 分钟" +
                            (if (store.cached(m.file)) " · 已下载可离线" else " · 首次需联网下载") +
                            (best?.let { " · 最高 $it 分" } ?: ""),
                            fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Text("›", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 20.sp)
                }
            }
            if (store.mockHistory.isNotEmpty()) {
                item {
                    Text("成绩趋势", fontWeight = FontWeight.Bold, fontSize = 16.sp,
                        modifier = Modifier.padding(top = 14.dp, bottom = 4.dp))
                }
                items(store.mockHistory.reversed()) { h ->
                    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                        .background(MaterialTheme.colorScheme.surfaceVariant).padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Row {
                            Text("${h.title} · ${h.day}", fontSize = 14.sp,
                                modifier = Modifier.weight(1f))
                            Text("${h.score} / ${h.total}", fontWeight = FontWeight.Bold,
                                color = if (h.score >= h.total / 2) Teal
                                        else MaterialTheme.colorScheme.error)
                        }
                        LinearProgressIndicator(
                            progress = { if (h.total == 0) 0f else h.score.toFloat() / h.total },
                            modifier = Modifier.fillMaxWidth(), color = Teal)
                        if (h.perMod.isNotEmpty()) {
                            Text(h.perMod.entries.joinToString(" · ") {
                                "${it.key} ${it.value.first}/${it.value.second}"
                            }, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                }
            }
            if (store.fullReviewJson != null) {
                item {
                    Button(onClick = openReview, Modifier.fillMaxWidth().height(52.dp)
                        .padding(top = 8.dp), shape = RoundedCornerShape(12.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                        Text("复盘最近一次模考（逐题解析）", fontSize = 15.sp)
                    }
                }
            }
            item { Spacer(Modifier.height(16.dp)) }
        }
    }
}

fun mockProgressToJson(id: String, title: String, items: List<Question>, idx: Int,
                       picked: List<Int>, seconds: Int, marked: List<Boolean>): String {
    val arr = JSONArray()
    items.forEach { q ->
        arr.put(JSONObject().put("s", q.s).put("o", JSONArray(q.o)).put("a", q.a)
            .put("w", q.w).put("mod", q.mod)
            .apply { if (q.d.isNotEmpty()) put("d", q.d) })
    }
    return JSONObject().put("id", id).put("title", title).put("idx", idx)
        .put("picked", JSONArray(picked)).put("seconds", seconds)
        .put("items", arr).put("marked", JSONArray(marked)).toString()
}

@Composable
fun MockExamView(mock: MockInfo?, resume: Boolean, store: Store, onBack: () -> Unit,
                 openReview: () -> Unit) {
    var items by remember { mutableStateOf<List<Question>>(emptyList()) }
    var title by remember { mutableStateOf(mock?.title ?: "模拟考试") }
    var mockId by remember { mutableStateOf(mock?.id ?: "") }
    var idx by remember { mutableIntStateOf(0) }
    val picked = remember { mutableStateListOf<Int>() }
    val marked = remember { mutableStateListOf<Boolean>() }
    var remaining by remember { mutableIntStateOf(120 * 60) }
    var deadline by remember { mutableLongStateOf(0L) }
    var paused by remember { mutableStateOf(false) }
    var loading by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }
    var submitted by remember { mutableStateOf(false) }
    var finalScore by remember { mutableIntStateOf(0) }
    var showCard by remember { mutableStateOf(false) }
    var confirmSubmit by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    fun saveProgress() {
        if (items.isEmpty() || submitted) return
        val answered = picked.count { it >= 0 }
        if (answered == 0 && marked.none { it } && idx == 0) return
        val sec = if (paused) remaining
            else maxOf(0, kotlin.math.ceil((deadline - System.currentTimeMillis()) / 1000.0).toInt())
        store.saveMockProgress(mockProgressToJson(mockId, title, items, idx,
            picked.toList(), sec, marked.toList()))
    }
    fun submit() {
        if (submitted || items.isEmpty()) return
        submitted = true; showCard = false; confirmSubmit = false
        var score = 0
        val perMod = mutableMapOf<String, Pair<Int, Int>>()
        items.forEachIndexed { i, q ->
            val ok = picked.getOrNull(i) == q.a
            if (ok) score += 1 else store.recordWrong(q.mod.ifEmpty { "综合" }, q,
                picked.getOrNull(i) ?: -1, title)
            val cur = perMod[q.mod.ifEmpty { "综合" }] ?: (0 to 0)
            perMod[q.mod.ifEmpty { "综合" }] = (cur.first + if (ok) 1 else 0) to (cur.second + 1)
        }
        finalScore = score
        store.addMockHistory(MockHist(webDay(), mockId, title, score, items.size, perMod))
        // 全卷复盘存档（与网页版 fullExamReview 同结构）
        val arr = JSONArray()
        items.forEach { q ->
            arr.put(JSONObject().put("s", q.s).put("o", JSONArray(q.o)).put("a", q.a)
                .put("w", q.w).put("mod", q.mod)
                .apply { if (q.d.isNotEmpty()) put("d", q.d) })
        }
        store.saveFullReview(JSONObject().put("id", mockId.uppercase()).put("title", title)
            .put("picked", JSONArray(picked.toList())).put("items", arr)
            .put("score", score).put("total", items.size).put("day", webDay()).toString())
        store.saveMockProgress(null)
    }

    LaunchedEffect(Unit) {
        try {
            if (resume && store.mockProgressJson != null) {
                val p = JSONObject(store.mockProgressJson!!)
                mockId = p.optString("id"); title = p.optString("title")
                val arr = p.optJSONArray("items") ?: JSONArray()
                items = (0 until arr.length()).mapNotNull { i ->
                    val o = arr.optJSONObject(i) ?: return@mapNotNull null
                    val optsArr = o.optJSONArray("o") ?: return@mapNotNull null
                    Question(0, o.optString("s"),
                        (0 until optsArr.length()).map { optsArr.optString(it) },
                        o.optInt("a", -1), o.optString("w"), o.optString("d"), o.optString("mod"))
                }
                idx = p.optInt("idx").coerceIn(0, maxOf(0, items.size - 1))
                val pk = p.optJSONArray("picked") ?: JSONArray()
                picked.clear(); repeat(items.size) { picked.add(pk.optInt(it, -1)) }
                val mk = p.optJSONArray("marked") ?: JSONArray()
                marked.clear(); repeat(items.size) { marked.add(mk.optBoolean(it)) }
                remaining = p.optInt("seconds", 120 * 60)
                if (remaining <= 0) {
                    store.saveMockProgress(null)
                    error = "上次模考剩余时间已用完，进度已清除，请重新开始"
                    loading = false; return@LaunchedEffect
                }
            } else if (mock != null) {
                val root = JSONObject(store.fetchData(mock.file))
                title = root.optString("title").ifEmpty { mock.title }
                mockId = root.optString("id").ifEmpty { mock.id }
                val arr = root.optJSONArray("items") ?: JSONArray()
                items = (0 until arr.length()).mapNotNull { i ->
                    val o = arr.optJSONObject(i) ?: return@mapNotNull null
                    val optsArr = o.optJSONArray("o") ?: return@mapNotNull null
                    Question(0, o.optString("s"),
                        (0 until optsArr.length()).map { optsArr.optString(it) },
                        o.optInt("a", -1), o.optString("w"), o.optString("d"), o.optString("mod"))
                }.filter { it.o.size >= 2 && it.a in it.o.indices }
                picked.clear(); repeat(items.size) { picked.add(-1) }
                marked.clear(); repeat(items.size) { marked.add(false) }
                remaining = 120 * 60
            }
            if (items.isEmpty()) throw Exception("试卷为空，请重试")
            deadline = System.currentTimeMillis() + remaining * 1000L
            loading = false
        } catch (e: Exception) {
            error = e.message ?: "试卷加载失败"; loading = false
        }
    }
    // 截止时刻计时：剩余 = deadline - now，息屏/切后台回来也准；到时自动交卷
    LaunchedEffect(loading, paused, submitted) {
        if (loading || paused || submitted || items.isEmpty()) return@LaunchedEffect
        var tick = 0
        while (true) {
            remaining = maxOf(0,
                kotlin.math.ceil((deadline - System.currentTimeMillis()) / 1000.0).toInt())
            if (remaining <= 0) { submit(); break }
            tick += 1
            if (tick % 20 == 0) saveProgress() // 每 10 秒自动保存，防杀进程
            delay(500)
        }
    }
    DisposableEffect(Unit) { onDispose { saveProgress() } }

    Column(Modifier.fillMaxSize()) {
        TopBar(title, onBack)
        when {
            loading -> Column(Modifier.fillMaxWidth().padding(top = 80.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp)) {
                CircularProgressIndicator(color = Teal)
                Text("加载试卷…首次需联网下载，之后离线",
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            error != null -> Column(Modifier.padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(error!!, color = MaterialTheme.colorScheme.error)
                Button(onClick = onBack,
                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) { Text("返回") }
            }
            submitted -> Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp),
                horizontalAlignment = Alignment.CenterHorizontally) {
                Spacer(Modifier.height(40.dp))
                Text(if (finalScore >= items.size / 2) "达到过关线" else "还需巩固",
                    fontSize = 24.sp, fontWeight = FontWeight.Bold)
                Text("$finalScore / ${items.size}", fontSize = 40.sp,
                    fontWeight = FontWeight.Bold, color = Teal)
                Text("错题已进错题本；先看分模块成绩，再逐题复盘解析。",
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
                store.mockHistory.lastOrNull()?.perMod?.forEach { (mod, st) ->
                    Row(Modifier.fillMaxWidth()) {
                        Text(mod, modifier = Modifier.weight(1f))
                        Text("${st.first} / ${st.second}", fontWeight = FontWeight.SemiBold)
                    }
                }
                Button(onClick = openReview, Modifier.fillMaxWidth().height(52.dp),
                    shape = RoundedCornerShape(12.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                    Text("逐题复盘解析", fontSize = 16.sp)
                }
                OutlinedButton(onClick = onBack, Modifier.fillMaxWidth().height(48.dp),
                    shape = RoundedCornerShape(12.dp)) { Text("回模考列表", color = Teal) }
            }
            paused -> Column(Modifier.fillMaxWidth().padding(16.dp).padding(top = 60.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(16.dp)) {
                Text("考试已暂停", fontSize = 24.sp, fontWeight = FontWeight.Bold)
                Text("题目已遮住，倒计时停了。剩余 ${fmtClock(remaining)}，点继续回到第 ${idx + 1} 题接着答。",
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
                Button(onClick = {
                    deadline = System.currentTimeMillis() + remaining * 1000L
                    paused = false
                }, Modifier.fillMaxWidth().height(52.dp), shape = RoundedCornerShape(12.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                    Text("▶ 继续考试", fontSize = 16.sp)
                }
            }
            idx < items.size -> {
                val q = items[idx]
                val unanswered = picked.count { it < 0 }
                Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Text("${q.mod} · ${idx + 1}/${items.size}", fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.weight(1f))
                        Text(fmtClock(remaining), fontSize = 18.sp, fontWeight = FontWeight.Bold,
                            color = if (remaining <= 300) Color(0xFFC62828) else Teal)
                        Text("⏸ 暂停", fontSize = 13.sp, color = Teal,
                            modifier = Modifier.clickable {
                                remaining = maxOf(0, kotlin.math.ceil(
                                    (deadline - System.currentTimeMillis()) / 1000.0).toInt())
                                paused = true; saveProgress()
                            }.padding(horizontal = 8.dp, vertical = 6.dp))
                    }
                    if (remaining <= 300) {
                        Text("还剩 5 分钟，注意答题节奏", fontSize = 13.sp,
                            color = Color(0xFFC62828), fontWeight = FontWeight.Bold)
                    }
                    LinearProgressIndicator(
                        progress = { (idx + 1).toFloat() / items.size },
                        modifier = Modifier.fillMaxWidth(), color = Teal)
                    if (q.d.isNotEmpty()) {
                        Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                            .background(MaterialTheme.colorScheme.surfaceVariant).padding(16.dp),
                            verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text("材料", fontWeight = FontWeight.Bold, color = Teal)
                            RichText(q.d, 15)
                        }
                    }
                    RichText(q.s)
                    q.o.forEachIndexed { i, opt ->
                        val sel = picked.getOrNull(idx) == i
                        Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                            .background(if (sel) Teal.copy(alpha = 0.18f)
                                        else MaterialTheme.colorScheme.surfaceVariant)
                            .clickable {
                                picked[idx] = i; saveProgress()
                            }.padding(16.dp)) {
                            Text("ABCDEFGH"[i.coerceIn(0, 7)].toString(),
                                fontWeight = FontWeight.Bold,
                                color = if (sel) Teal else MaterialTheme.colorScheme.onSurface,
                                modifier = Modifier.width(28.dp))
                            Box(Modifier.weight(1f)) { RichText(opt) }
                            if (sel) Text("●", color = Teal, fontWeight = FontWeight.Bold)
                        }
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedButton(onClick = {
                            if (idx > 0) { idx -= 1; saveProgress() }
                        }, enabled = idx > 0, shape = RoundedCornerShape(10.dp)) {
                            Text("上一题", color = Teal)
                        }
                        OutlinedButton(onClick = {
                            marked[idx] = !marked[idx]; saveProgress()
                        }, shape = RoundedCornerShape(10.dp)) {
                            Text(if (marked.getOrNull(idx) == true) "★ 已标记" else "☆ 标记",
                                color = Teal)
                        }
                        OutlinedButton(onClick = { showCard = true },
                            shape = RoundedCornerShape(10.dp)) {
                            Text("答题卡（未答 $unanswered）", color = Teal)
                        }
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedButton(onClick = {
                            val next = (idx + 1 until items.size)
                                .firstOrNull { picked[it] < 0 }
                                ?: (0 until idx).firstOrNull { picked[it] < 0 }
                            if (next != null) { idx = next; saveProgress() }
                        }, enabled = unanswered > 0, shape = RoundedCornerShape(10.dp)) {
                            Text("跳到未答", color = Teal)
                        }
                        if (idx < items.size - 1) {
                            Button(onClick = { idx += 1; saveProgress() },
                                Modifier.weight(1f).height(48.dp), shape = RoundedCornerShape(10.dp),
                                colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                                Text("下一题")
                            }
                        }
                        Button(onClick = {
                            if (unanswered > 0) confirmSubmit = true else submit()
                        }, Modifier.weight(1f).height(48.dp), shape = RoundedCornerShape(10.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                            Text("交卷")
                        }
                    }
                    Spacer(Modifier.height(24.dp))
                }
            }
        }
    }
    if (showCard) {
        AlertDialog(
            onDismissRequest = { showCard = false },
            title = { Text("答题卡 · 未答 ${picked.count { it < 0 }} 题") },
            text = {
                LazyVerticalGrid(columns = GridCells.Fixed(6),
                    modifier = Modifier.height(360.dp),
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    gridItems(items.indices.toList()) { i ->
                        val done = picked.getOrNull(i)?.let { it >= 0 } == true
                        Box(Modifier.clip(RoundedCornerShape(8.dp))
                            .background(when {
                                i == idx -> Teal
                                marked.getOrNull(i) == true -> Color(0xFFB7791F).copy(alpha = 0.35f)
                                done -> Teal.copy(alpha = 0.18f)
                                else -> MaterialTheme.colorScheme.surfaceVariant
                            })
                            .clickable { idx = i; showCard = false; saveProgress() }
                            .padding(vertical = 10.dp),
                            contentAlignment = Alignment.Center) {
                            Text("${i + 1}", fontSize = 13.sp,
                                color = if (i == idx) Color.White
                                        else MaterialTheme.colorScheme.onSurface)
                        }
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = { showCard = false }) { Text("关闭", color = Teal) }
            })
    }
    if (confirmSubmit) {
        val un = picked.indices.filter { picked[it] < 0 }
        AlertDialog(
            onDismissRequest = { confirmSubmit = false },
            title = { Text("确认交卷？") },
            text = {
                Text("还有 ${un.size} 道题没答（第 ${un.take(12).joinToString("、") { (it + 1).toString() }}" +
                    (if (un.size > 12) " 等" else "") + " 题）。交卷后未答题按错题计，可在结果页回看解析。")
            },
            confirmButton = {
                TextButton(onClick = { submit() }) { Text("仍交卷", color = Teal) }
            },
            dismissButton = {
                TextButton(onClick = { confirmSubmit = false }) { Text("继续答题") }
            })
    }
}

@Composable
fun MockReviewView(store: Store, onBack: () -> Unit) {
    val review = remember(store.fullReviewJson) {
        try { store.fullReviewJson?.let { JSONObject(it) } } catch (e: Exception) { null }
    }
    var onlyWrong by remember { mutableStateOf(true) }
    var expanded by remember { mutableIntStateOf(-1) }
    Column(Modifier.fillMaxSize()) {
        TopBar("模考复盘", onBack)
        if (review == null) {
            Text("还没有模考记录，交卷后这里能逐题看解析。",
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(16.dp))
            return@Column
        }
        val itemsArr = review.optJSONArray("items") ?: JSONArray()
        val pickedArr = review.optJSONArray("picked") ?: JSONArray()
        val rows = (0 until itemsArr.length()).mapNotNull { i ->
            val o = itemsArr.optJSONObject(i) ?: return@mapNotNull null
            val optsArr = o.optJSONArray("o") ?: return@mapNotNull null
            val q = Question(0, o.optString("s"),
                (0 until optsArr.length()).map { optsArr.optString(it) },
                o.optInt("a", -1), o.optString("w"), o.optString("d"), o.optString("mod"))
            Triple(i, q, pickedArr.optInt(i, -1))
        }
        val shown = if (onlyWrong) rows.filter { it.third != it.second.a } else rows
        Row(Modifier.padding(horizontal = 16.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically) {
            Text("${review.optString("title")} · ${review.optInt("score")}/${review.optInt("total")}",
                fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.weight(1f))
            Text(if (onlyWrong) "只看错题（${shown.size}）" else "全部（${shown.size}）",
                color = Teal, fontSize = 14.sp, fontWeight = FontWeight.Bold,
                modifier = Modifier.clickable { onlyWrong = !onlyWrong }.padding(8.dp))
        }
        LazyColumn(Modifier.padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(shown) { (i, q, my) ->
                val ok = my == q.a
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant)
                    .clickable { expanded = if (expanded == i) -1 else i }.padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Row {
                        Text("第 ${i + 1} 题 · ${q.mod}", fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.weight(1f))
                        Text(if (ok) "✓ 答对" else if (my < 0) "未作答" else "✕ 答错",
                            fontSize = 12.sp, fontWeight = FontWeight.Bold,
                            color = if (ok) Color(0xFF2E7D32) else Color(0xFFC62828))
                    }
                    Text(cleanHtml(q.s), fontSize = 15.sp,
                        maxLines = if (expanded == i) Int.MAX_VALUE else 2,
                        overflow = TextOverflow.Ellipsis)
                    Text("你的答案：${if (my >= 0) "ABCDEFGH"[my.coerceIn(0, 7)].toString() else "未作答"}" +
                        " · 正确答案：${"ABCDEFGH"[q.a.coerceIn(0, 7)]}",
                        fontSize = 13.sp, color = Teal)
                    if (expanded == i) {
                        if (q.d.isNotEmpty()) RichText(q.d, 14)
                        q.o.forEachIndexed { oi, opt ->
                            Row {
                                Text("ABCDEFGH"[oi.coerceIn(0, 7)].toString(),
                                    fontWeight = FontWeight.Bold,
                                    color = when {
                                        oi == q.a -> Color(0xFF2E7D32)
                                        oi == my -> Color(0xFFC62828)
                                        else -> MaterialTheme.colorScheme.onSurface
                                    }, modifier = Modifier.width(26.dp))
                                Box(Modifier.weight(1f)) { RichText(opt, 14) }
                            }
                        }
                        if (q.w.isNotEmpty()) {
                            Text("解析", fontWeight = FontWeight.Bold, color = Teal)
                            RichText(q.w, 14)
                        }
                        FavNoteBar(store, q.mod.ifEmpty { "综合" }, q, review.optString("title"))
                    }
                }
            }
            item { Spacer(Modifier.height(16.dp)) }
        }
    }
}

// ================= 申论全文 + 写作 + DeepSeek 批改 =================
data class Rubric(val name: String, val max: Int, val desc: String)
data class EssayFull(val id: String, val title: String, val type: String, val mins: Int,
val materials: String, val prompt: String, val points: List<String>,
val model: String, val rubric: List<Rubric>)

// id 前缀 -> 批次文件（实测 36 个文件每文件单一前缀；GK 分布在两个文件）
val ESSAY_FILE_BY_PREFIX = mapOf(
"HN" to listOf("essays-henan.json"),
"GK" to listOf("essays-guokao.json", "essays-batch2-guokao-2009-2022.json"),
"AH" to listOf("essays-batch2-anhui-2008-2026.json"),
"BJ" to listOf("essays-batch2-beijing-2008-2026.json"),
"CQ" to listOf("essays-batch2-chongqing-2014-2026.json"),
"FJ" to listOf("essays-batch2-fujian-2012-2026.json"),
"GS" to listOf("essays-batch2-gansu-2012-2024.json"),
"GJ" to listOf("essays-batch2-gongan-2016-2024.json"),
"GD" to listOf("essays-batch2-guangdong-2008-2026.json"),
"GX" to listOf("essays-batch2-guangxi-2013-2025.json"),
"GZ" to listOf("essays-batch2-guangzhou-2012-2018.json"),
"GZH" to listOf("essays-batch2-guizhou-2014-2026.json"),
"HAI" to listOf("essays-batch2-hainan-2014-2026.json"),
"HEB" to listOf("essays-batch2-hebei-2008-2026.json"),
"HLJ" to listOf("essays-batch2-heilongjiang-2014-2025.json"),
"HUB" to listOf("essays-batch2-hubei-2012-2025.json"),
"HUN" to listOf("essays-batch2-hunan-2012-2026.json"),
"JS" to listOf("essays-batch2-jiangsu-2008-2026.json"),
"JX" to listOf("essays-batch2-jiangxi-2012-2026.json"),
"JL" to listOf("essays-batch2-jilin-2010-2025.json"),
"LN" to listOf("essays-batch2-liaoning-2013-2026.json"),
"NM" to listOf("essays-batch2-neimenggu-2012-2024.json"),
"NX" to listOf("essays-batch2-ningxia-2013-2024.json"),
"QH" to listOf("essays-batch2-qinghai-2014-2025.json"),
"SAX" to listOf("essays-batch2-shaanxi-2012-2025.json"),
"SD" to listOf("essays-batch2-shandong-2009-2026.json"),
"SH" to listOf("essays-batch2-shanghai-2008-2026.json"),
"SX" to listOf("essays-batch2-shanxi-2015-2026.json"),
"SZ" to listOf("essays-batch2-shenzhen-2014-2025.json"),
"SC" to listOf("essays-batch2-sichuan-2012-2026.json"),
"TJ" to listOf("essays-batch2-tianjin-2012-2026.json"),
"XJ" to listOf("essays-batch2-xinjiang-2015-2025.json"),
"XB" to listOf("essays-batch2-xinjiang-bingtuan-2015-2025.json"),
"XZ" to listOf("essays-batch2-xizang-2019.json"),
"YN" to listOf("essays-batch2-yunnan-2013-2025.json"),
"ZJ" to listOf("essays-batch2-zhejiang-2008-2026.json")
)

// 按需下载所在批次文件（缓存后离线），不全量拉 36 个文件
suspend fun loadEssayFull(store: Store, entry: EssayEntry): EssayFull {
val prefix = entry.id.substringBefore("-")
val files = ESSAY_FILE_BY_PREFIX[prefix]?: listOf("essays-original.json")
for (file in files) {
val root = JSONObject(store.fetchData(file))
val mats = root.optJSONObject("mats")?: JSONObject()
val entries = root.optJSONArray("entries")?: JSONArray()
for (i in 0 until entries.length()) {
val e = entries.optJSONObject(i)?: continue
if (e.optString("id")!= entry.id) continue
val pointsArr = e.optJSONArray("points")?: JSONArray()
val rubricArr = e.optJSONArray("rubric")?: JSONArray()
return EssayFull(
e.optString("id"), e.optString("title"), e.optString("type"),
e.optInt("mins"),
e.optString("materials").ifEmpty { mats.optString(e.optString("mat"))},
e.optString("prompt"),
(0 until pointsArr.length()).map { pointsArr.optString(it)},
e.optString("model"),
(0 until rubricArr.length()).mapNotNull { j ->
val r = rubricArr.optJSONObject(j)?: return@mapNotNull null
Rubric(r.optString("name"), r.optInt("max"), r.optString("desc"))
})
}
}
throw Exception("这道题的全文还没加载到，请联网后重新点一次")
}

// 范文全文：essay-fulltexts-1/2 按需下载缓存（先查已缓存的，再逐个下）
suspend fun loadEssayModelText(store: Store, id: String): String? {
for (file in listOf("essay-fulltexts-1.json", "essay-fulltexts-2.json")) {
if (!store.cached(file)) continue
val items = JSONObject(store.fetchData(file)).optJSONObject("items")?: continue
items.optJSONObject(id)?.let { return modelTextOf(it)}
}
for (file in listOf("essay-fulltexts-1.json", "essay-fulltexts-2.json")) {
if (store.cached(file)) continue
try {
val items = JSONObject(store.fetchData(file)).optJSONObject("items")?: continue
items.optJSONObject(id)?.let { return modelTextOf(it)}
} catch (e: Exception) { /* 单个文件失败不阻断写作 */}
}
return null
}
fun modelTextOf(o: JSONObject): String {
val full = o.optString("full")
if (full.isNotEmpty()) return full
val q1 = o.optString("q1"); val q2 = o.optString("q2")
return listOf(q1, q2).filter { it.isNotEmpty()}.joinToString("\n\n")
}
fun essayWordCount(text: String): Int =
text.count { it in '\u4e00'..'\u9fa5' || it.isLetterOrDigit() && it.code < 128}

@Composable
fun EssayDetailView(entry: EssayEntry, store: Store, onBack: () -> Unit) {
var full by remember { mutableStateOf<EssayFull?>(null)}
var modelText by remember { mutableStateOf<String?>(null)}
var error by remember { mutableStateOf<String?>(null)}
var draft by remember(entry.id) { mutableStateOf(store.essayDrafts[entry.id]?: "")}
var draftEdited by remember(entry.id) { mutableStateOf(false) }
var showPoints by remember { mutableStateOf(false)}
var showModel by remember { mutableStateOf(false)}
var grading by remember { mutableStateOf(false)}
var gradeHint by remember { mutableStateOf<String?>(null)}
val scope = rememberCoroutineScope()

fun load() {
error = null
scope.launch {
try {
full = loadEssayFull(store, entry)
modelText = loadEssayModelText(store, entry.id)
} catch (e: Exception) { error = e.message?: "全文加载失败"}
}
}
LaunchedEffect(entry.id) { if (full == null) load()}
// 草稿自动保存（停顿 800ms 落盘）
LaunchedEffect(store.essayDrafts[entry.id]) {
val cloudDraft = store.essayDrafts[entry.id] ?: ""
if (!draftEdited && cloudDraft != draft) draft = cloudDraft // 云端草稿拉回后刷新,别被空文本覆盖
}
LaunchedEffect(draft) {
delay(800)
if (draftEdited) store.saveEssayDraft(entry.id, draft)
}
DisposableEffect(entry.id) { onDispose { if (draftEdited) store.saveEssayDraft(entry.id, draft) } }

Column(Modifier.fillMaxSize()) {
TopBar(entry.type.ifEmpty { "申论写作"}, onBack)
val f = full
when {
error!= null -> Column(Modifier.padding(16.dp),
verticalArrangement = Arrangement.spacedBy(12.dp)) {
Text(error!!, color = MaterialTheme.colorScheme.error)
Button(onClick = { load()},
colors = ButtonDefaults.buttonColors(containerColor = Teal)) { Text("重试")}
}
f == null -> Column(Modifier.fillMaxWidth().padding(top = 80.dp),
horizontalAlignment = Alignment.CenterHorizontally,
verticalArrangement = Arrangement.spacedBy(12.dp)) {
CircularProgressIndicator(color = Teal)
Text("加载全文…首次需联网下载本卷，之后离线",
color = MaterialTheme.colorScheme.onSurfaceVariant)
}
else -> Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp),
verticalArrangement = Arrangement.spacedBy(14.dp)) {
Text(f.title, fontSize = 18.sp, fontWeight = FontWeight.Bold, lineHeight = 26.sp)
Text("${f.type} · 建议 ${f.mins} 分钟 · 满分 ${f.rubric.sumOf { it.max}} 分",
fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
if (f.materials.isNotEmpty()) {
Text("给定材料", fontWeight = FontWeight.Bold, color = Teal, fontSize = 16.sp)
Text(f.materials, fontSize = 15.sp, lineHeight = 24.sp)
}
Text("作答要求", fontWeight = FontWeight.Bold, color = Teal, fontSize = 16.sp)
Text(f.prompt, fontSize = 15.sp, lineHeight = 24.sp)
Row(verticalAlignment = Alignment.CenterVertically) {
Text("我的作答", fontWeight = FontWeight.Bold, color = Teal,
fontSize = 16.sp, modifier = Modifier.weight(1f))
Text("${essayWordCount(draft)} 字（汉字+数字）· 草稿自动保存",
fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
}
OutlinedTextField(draft, { draft = it; draftEdited = true },
Modifier.fillMaxWidth().height(260.dp),
placeholder = { Text("在这里写作…")})
Button(onClick = {
if (draft.trim().length < 10) {
gradeHint = "先写一点答案再批改（至少 10 个字）"
return@Button
}
if (store.deepseekKey.isEmpty()) {
gradeHint = "还没填 DeepSeek Key：去「我的」→「AI 批改」里粘贴你的 Key"
return@Button
}
grading = true; gradeHint = "正在批改，请稍等（约 10–30 秒）…"
store.saveEssayDraft(entry.id, draft)
scope.launch {
try {
val grade = aiGradeEssay(store, f, draft)
store.saveAiGrade(entry.id, grade)
gradeHint = "批改完成，结果已保存"
} catch (e: Store.HttpError) {
gradeHint = when (e.code) {
401 -> "Key 无效或已过期：去「我的」→「AI 批改」重新粘贴 Key"
402 -> "DeepSeek 余额不足：去开放平台充值后再试"
429 -> "请求太频繁，稍等一分钟再试"
else -> "DeepSeek 返回错误（${e.code}），请稍后重试"
}
} catch (e: Exception) {
gradeHint = "网络不通或请求失败：请检查网络后重试"
}
grading = false
}
}, enabled =!grading, modifier = Modifier.fillMaxWidth().height(52.dp),
shape = RoundedCornerShape(12.dp),
colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
Text(if (grading) "批改中…" else "AI 批改（DeepSeek）", fontSize = 16.sp)
}
gradeHint?.let {
Text(it, fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
}
store.aiGrades[entry.id]?.let { g -> AiGradeBox(g)}
Text(if (showPoints) "收起参考要点与评分标准" else "看参考要点与评分标准（写完再看）",
color = Teal, fontWeight = FontWeight.Bold,
modifier = Modifier.clickable { showPoints =!showPoints}.padding(vertical = 4.dp))
if (showPoints) {
f.points.forEachIndexed { i, p ->
Text("${i + 1}. $p", fontSize = 14.sp, lineHeight = 22.sp)
}
f.rubric.forEach { r ->
Row(Modifier.fillMaxWidth()) {
Column(Modifier.weight(1f)) {
Text(r.name, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
if (r.desc.isNotEmpty()) Text(r.desc, fontSize = 12.sp,
color = MaterialTheme.colorScheme.onSurfaceVariant)
}
Text("${r.max} 分", fontWeight = FontWeight.Bold, color = Teal)
}
}
}
if (f.model.isNotEmpty() || modelText!= null) {
Text(if (showModel) "收起范文思路与全文" else "看范文思路与全文（写完再看）",
color = Teal, fontWeight = FontWeight.Bold,
modifier = Modifier.clickable { showModel =!showModel}.padding(vertical = 4.dp))
if (showModel) {
if (f.model.isNotEmpty()) Text(f.model, fontSize = 14.sp, lineHeight = 22.sp)
modelText?.let { mt ->
Text("范文全文", fontWeight = FontWeight.Bold, color = Teal)
Text(mt, fontSize = 14.sp, lineHeight = 22.sp)
Text("全文约 ${essayWordCount(mt)} 字（汉字+数字，不含标点）。范文仅供参考结构与表达，不可照搬。",
fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
}
}
}
Spacer(Modifier.height(24.dp))
}
}
}
}

@Composable
fun AiGradeBox(gradeJson: String) {
val g = remember(gradeJson) {
try { JSONObject(gradeJson)} catch (e: Exception) { null}
}?: return
Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
.background(Teal.copy(alpha = 0.08f)).padding(16.dp),
verticalArrangement = Arrangement.spacedBy(8.dp)) {
Text("AI 批改 · ${g.optString("providerName")} · ${g.optString("day")}",
fontWeight = FontWeight.Bold, color = Teal)
val scores = g.optJSONArray("scores")
if (scores!= null && scores.length() > 0) {
Text("总分 ${g.optDouble("total")} / ${g.optInt("max")} 分",
fontSize = 17.sp, fontWeight = FontWeight.Bold)
for (i in 0 until scores.length()) {
val s = scores.optJSONObject(i)?: continue
Row(Modifier.fillMaxWidth()) {
Text(s.optString("name"), modifier = Modifier.weight(1f), fontSize = 14.sp)
Text("${s.optDouble("score")} / ${s.optInt("max")} 分",
fontWeight = FontWeight.Bold)
}
if (s.optString("comment").isNotEmpty()) {
Text(s.optString("comment"), fontSize = 13.sp,
color = MaterialTheme.colorScheme.onSurfaceVariant)
}
}
if (g.optString("feedback").isNotEmpty()) {
Text("丢分原因", fontWeight = FontWeight.Bold)
Text(g.optString("feedback"), fontSize = 14.sp, lineHeight = 22.sp)
}
if (g.optString("rewrite").isNotEmpty()) {
Text("改写建议", fontWeight = FontWeight.Bold)
Text(g.optString("rewrite"), fontSize = 14.sp, lineHeight = 22.sp)
}
} else if (g.optString("raw").isNotEmpty()) {
Text("AI 没按标准格式返回，以下是原文（分数请自己对照打分表）：",
fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
Text(g.optString("raw"), fontSize = 14.sp, lineHeight = 22.sp)
}
}
}

// 与网页版 aiGradeEssay 同 prompt / 同模型 / 同解析；结果存 aiGrades 兼容结构
suspend fun aiGradeEssay(store: Store, es: EssayFull, answer: String): String {
val rubricText = es.rubric.joinToString("\n") { "${it.name}（${it.max} 分）：${it.desc}"}
val pointsText = es.points.mapIndexed { i, p -> "${i + 1}. $p"}.joinToString("\n")
val body = JSONObject()
.put("model", "deepseek-v4-flash").put("temperature", 0.3).put("max_tokens", 1600)
.put("messages", JSONArray()
.put(JSONObject().put("role", "system").put("content",
"你是一位公务员考试申论阅卷老师。按给定的参考要点和评分标准批改考生作答。只输出 JSON，不要任何解释，不要 markdown 代码块。JSON 结构：{\"scores\":[{\"name\":\"评分项名称\",\"score\":数字,\"max\":数字,\"comment\":\"一句话点评\"}],\"total\":数字,\"feedback\":\"总体点评：主要丢分原因\",\"rewrite\":\"改写建议：给一段可直接用的改进表述或开头\"}。scores 里的 name 必须和评分标准里的名称一字不差，score 不超过 max。"))
.put(JSONObject().put("role", "user").put("content",
"${es.title}（${es.type}）\n\n${es.materials}\n\n${es.prompt}\n\n$pointsText\n\n$rubricText\n\n$answer")))
.toString()
val resp = withContext(Dispatchers.IO) {
store.httpPostJson("https://api.deepseek.com/v1/chat/completions",
mapOf("Authorization" to "Bearer ${store.deepseekKey}"), body, 60000)
}
val content = JSONObject(resp).optJSONArray("choices")
?.optJSONObject(0)?.optJSONObject("message")?.optString("content")?: ""
// 解析（与网页版 parseAiGrade 一致：按 rubric 名称对齐，分数钳制到 max）
val grade = JSONObject()
var parsed: JSONObject? = null
try {
val d = JSONObject(content.replace("```json", "").replace("```", "").trim())
if (d.optJSONArray("scores")!= null) parsed = d
} catch (e: Exception) {}
if (parsed!= null) {
val arr = parsed.optJSONArray("scores")!!
val scores = JSONArray(); var total = 0.0
es.rubric.forEach { r ->
var found: JSONObject? = null
for (j in 0 until arr.length()) {
val s = arr.optJSONObject(j)
if (s!= null && s.optString("name") == r.name) { found = s; break}
}
val sc = (found?.optDouble("score")?: 0.0).coerceIn(0.0, r.max.toDouble())
total += sc
scores.put(JSONObject().put("name", r.name).put("score", sc).put("max", r.max)
.put("comment", found?.optString("comment")?: ""))
}
grade.put("scores", scores).put("total", total)
.put("max", es.rubric.sumOf { it.max})
.put("feedback", parsed.optString("feedback"))
.put("rewrite", parsed.optString("rewrite"))
} else {
grade.put("scores", JSONObject.NULL).put("total", 0)
.put("max", es.rubric.sumOf { it.max})
.put("feedback", "").put("rewrite", "").put("raw", content)
}
grade.put("day", webDay()).put("provider", "deepseek")
.put("providerName", "DeepSeek V4 · deepseek-v4-flash")
return grade.toString()
}

// 「我的」页设置区：DeepSeek key / Supabase key / 同步状态
@Composable
fun SettingsSection(store: Store) {
var dsInput by remember { mutableStateOf(store.deepseekKey)}
var sbInput by remember { mutableStateOf("")}
var dsHint by remember { mutableStateOf<String?>(null)}
var sbHint by remember { mutableStateOf<String?>(null)}
Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
Text("AI 批改（DeepSeek）", fontWeight = FontWeight.Bold)
Text(if (store.deepseekKey.isEmpty()) "未填写。没有 Key 时 AI 批改不可用。"
else "已保存 Key（只存在这台设备上，不进进度同步）。",
fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
OutlinedTextField(dsInput, { dsInput = it}, Modifier.fillMaxWidth(),
placeholder = { Text("粘贴 DeepSeek API Key（sk- 开头）")}, singleLine = true)
Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
Button(onClick = {
val v = dsInput.trim()
when {
v.isEmpty() -> dsHint = "Key 是空的，没保存。"
!v.startsWith("sk-") -> dsHint = "这个 Key 看起来不对：DeepSeek Key 以 sk- 开头"
else -> { store.saveDeepseekKey(v); dsHint = "已保存"}
}
}, shape = RoundedCornerShape(10.dp),
colors = ButtonDefaults.buttonColors(containerColor = Teal)) { Text("保存 Key")}
if (store.deepseekKey.isNotEmpty()) {
OutlinedButton(onClick = {
store.saveDeepseekKey(""); dsInput = ""; dsHint = "已清除"
}, shape = RoundedCornerShape(10.dp)) {
Text("清除", color = MaterialTheme.colorScheme.error)
}
}
}
dsHint?.let { Text(it, fontSize = 12.sp, color = Teal)}
Text("进度云同步（Supabase）", fontWeight = FontWeight.Bold,
modifier = Modifier.padding(top = 8.dp))
Text("状态：${store.syncStatus}" +
(if (store.syncNote.isNotEmpty()) " · ${store.syncNote}" else ""),
fontSize = 13.sp, color = Teal)
Text("与网页版共用 kaogong_progress（id=main），换设备自动拉取较新进度。anon key 只存在这台设备上。",
fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
OutlinedTextField(sbInput, { sbInput = it}, Modifier.fillMaxWidth(),
placeholder = { Text(if (store.supabaseKey.isEmpty()) "粘贴 Supabase anon key（eyJ 开头）" else "已内置 anon key，粘贴可更换")}, singleLine = true)
Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
Button(onClick = {
val v = sbInput.trim()
when {
v.isEmpty() -> sbHint = "anon key 是空的，没保存。"
!v.startsWith("eyJ") -> sbHint = "这个 key 看起来不对：Supabase anon key 以 eyJ 开头"
else -> { store.saveSupabaseKey(v); sbHint = "已保存，正在同步…"; store.syncNow()}
}
}, shape = RoundedCornerShape(10.dp),
colors = ButtonDefaults.buttonColors(containerColor = Teal)) { Text("保存并同步")}
OutlinedButton(onClick = { store.syncNow()}, shape = RoundedCornerShape(10.dp)) {
Text("立即同步", color = Teal)
}
}
sbHint?.let { Text(it, fontSize = 12.sp, color = Teal)}
}
}
