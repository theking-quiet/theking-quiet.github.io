package com.kaogong.app.ai

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

// 考公100 安卓原生版 第一阶段（对齐 iOS 原生）：首页/计划/刷题闭环/错题本/申论索引
// 数据：题库分片从用户自己的 GitHub Pages 按需下载，缓存本地，之后离线可用。
// 进度：本地存储；Supabase 同步兼容层后续阶段。网页版保留为完整版。

val Teal = Color(0xFF0D9488)
const val DATA_BASE = "https://theking-quiet.github.io/kaogong-100/data/"

data class Question(val id: Int, val s: String, val o: List<String>, val a: Int, val w: String, val d: String)
data class ModuleInfo(val id: String, val name: String, val count: Int, val chunks: List<String>, val icon: String)
data class WrongItem(val qid: Int, val module: String, val stem: String, val options: List<String>,
                     val answer: Int, val explain: String, val material: String, var wrongCount: Int)
data class EssayEntry(val id: String, val title: String, val type: String, val cat: String, val mins: Int, val max: Int)

val MODULES = listOf(
    ModuleInfo("verbal", "言语理解", 11466, listOf("verbal-01.json","verbal-02.json","verbal-03.json","verbal-04.json","verbal-05.json"), "言"),
    ModuleInfo("logic", "判断推理", 14895, listOf("logic-01.json","logic-02.json","logic-03.json","logic-04.json","logic-05.json","logic-06.json"), "判"),
    ModuleInfo("math", "数量关系", 4041, listOf("math-01.json","math-02.json"), "数"),
    ModuleInfo("data", "资料分析", 3673, listOf("data-01.json","data-02.json","data-03.json"), "资"),
    ModuleInfo("common", "常识判断", 3322, listOf("common-01.json","common-02.json"), "常"),
    ModuleInfo("graphic", "图形推理", 1879, listOf("graphic-01.json"), "图")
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

    var doneCount by mutableIntStateOf(prefs.getInt("done", 0))
    var rightCount by mutableIntStateOf(prefs.getInt("right", 0))
    var checkins by mutableStateOf(prefs.getStringSet("checkins", emptySet())?.toSet() ?: emptySet())
    var wrong by mutableStateOf(loadWrong())

    private fun loadWrong(): List<WrongItem> {
        val f = File(dir, "wrong.json")
        if (!f.exists()) return emptyList()
        return try {
            val arr = JSONArray(f.readText())
            (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                val opts = o.getJSONArray("options")
                WrongItem(o.getInt("qid"), o.optString("module"), o.optString("stem"),
                    (0 until opts.length()).map { opts.getString(it) },
                    o.optInt("answer"), o.optString("explain"), o.optString("material"),
                    o.optInt("wrongCount", 1))
            }
        } catch (e: Exception) { emptyList() }
    }

    private fun saveWrong() {
        val arr = JSONArray()
        wrong.forEach { w ->
            arr.put(JSONObject().apply {
                put("qid", w.qid); put("module", w.module); put("stem", w.stem)
                put("options", JSONArray(w.options)); put("answer", w.answer)
                put("explain", w.explain); put("material", w.material); put("wrongCount", w.wrongCount)
            })
        }
        File(dir, "wrong.json").writeText(arr.toString())
    }

    fun record(module: String, q: Question, correct: Boolean) {
        doneCount += 1
        if (correct) rightCount += 1 else {
            val existing = wrong.firstOrNull { it.qid == q.id }
            wrong = if (existing != null) {
                wrong.map { if (it.qid == q.id) it.copy(wrongCount = it.wrongCount + 1) else it }
            } else {
                listOf(WrongItem(q.id, module, q.s, q.o, q.a, q.w, q.d, 1)) + wrong
            }
            saveWrong()
        }
        prefs.edit().putInt("done", doneCount).putInt("right", rightCount).apply()
    }

    fun removeWrong(item: WrongItem) {
        wrong = wrong.filter { it.qid != item.qid }; saveWrong()
    }

    private fun today(): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
    val checkedToday: Boolean get() = checkins.contains(today())
    fun checkinToday() {
        if (!checkedToday) {
            checkins = checkins + today()
            prefs.edit().putStringSet("checkins", checkins).apply()
        }
    }

    fun cached(file: String): Boolean = File(cacheDir, file).let { it.exists() && it.length() > 100 }

    suspend fun fetchData(file: String): String = withContext(Dispatchers.IO) {
        val local = File(cacheDir, file)
        if (local.exists() && local.length() > 100) {
            val text = local.readText()
            if (looksJson(text)) return@withContext text
        }
        val conn = URL(DATA_BASE + file).openConnection() as HttpURLConnection
        conn.connectTimeout = 15000; conn.readTimeout = 30000
        conn.setRequestProperty("User-Agent", "KaogongNative/1.0")
        try {
            if (conn.responseCode != 200) throw Exception("数据下载失败（${conn.responseCode}），请检查网络后重试")
            val text = conn.inputStream.bufferedReader().readText()
            if (!looksJson(text)) throw Exception("数据下载失败，请检查网络后重试")
            local.writeText(text)
            text
        } finally { conn.disconnect() }
    }

    private fun looksJson(t: String): Boolean {
        val c = t.firstOrNull { !it.isWhitespace() } ?: return false
        return c == '[' || c == '{'
    }
}

fun parseQuestions(text: String): List<Question> {
    val arr = JSONArray(text)
    val out = ArrayList<Question>(arr.length())
    for (i in 0 until arr.length()) {
        val o = arr.optJSONObject(i) ?: continue
        val optsArr = o.optJSONArray("o") ?: continue
        val opts = (0 until optsArr.length()).map { optsArr.optString(it) }
        val q = Question(o.optInt("id"), o.optString("s"), opts, o.optInt("a", -1),
            o.optString("w"), o.optString("d"))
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
sealed class Seg { data class Txt(val t: String) : Seg(); data class Img(val url: String, val w: Int) : Seg() }

fun parseRich(html: String): List<Seg> {
    val out = mutableListOf<Seg>()
    val re = Regex("""<img[^>]*src="([^"]+)"[^>]*>""", RegexOption.IGNORE_CASE)
    var last = 0
    for (m in re.findAll(html)) {
        if (m.range.first > last) {
            val t = cleanHtml(html.substring(last, m.range.first))
            if (t.isNotEmpty()) out.add(Seg.Txt(t))
        }
        val wm = Regex("""width="(\d+)""").find(m.value)
        out.add(Seg.Img(m.groupValues[1], wm?.groupValues?.get(1)?.toIntOrNull() ?: 0))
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
    t = t.replace(Regex("""<u>[^<]*</u>"""), "＿＿＿＿")
    t = t.replace(Regex("""</p>\s*<p[^>]*>"""), "\n")
    t = t.replace(Regex("""<br\s*/?>"""), "\n")
    t = t.replace(Regex("""<[^>]+>"""), "")
    for ((e, v) in listOf("&nbsp;" to " ", "&gt;" to ">", "&lt;" to "<", "&amp;" to "&",
        "&quot;" to "\"", "&#39;" to "'")) t = t.replace(e, v)
    return t.split("\n").map { it.trim() }.filter { it.isNotEmpty() }.joinToString("\n")
}

@Composable
fun RichText(html: String, fontSize: Int = 16) {
    val segs = remember(html) { parseRich(html) }
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        segs.forEach { seg ->
            when (seg) {
                is Seg.Txt -> Text(seg.t, fontSize = fontSize.sp, lineHeight = (fontSize + 7).sp)
                is Seg.Img -> NetImage(seg.url, seg.w)
            }
        }
    }
}

@Composable
fun NetImage(url: String, widthPx: Int) {
    val ctx = LocalContext.current
    var bmp by remember(url) { mutableStateOf<Bitmap?>(null) }
    var failed by remember(url) { mutableStateOf(false) }
    LaunchedEffect(url) {
        withContext(Dispatchers.IO) {
            try {
                val cache = File(File(ctx.filesDir, "kaogong-native/cache").apply { mkdirs() },
                    "img-" + url.hashCode().toString() + ".bin")
                val bytes = if (cache.exists() && cache.length() > 100) cache.readBytes() else {
                    val conn = URL(url).openConnection() as HttpURLConnection
                    conn.connectTimeout = 15000; conn.readTimeout = 30000
                    try {
                        if (conn.responseCode != 200) throw Exception("http ${conn.responseCode}")
                        conn.inputStream.readBytes().also { cache.writeBytes(it) }
                    } finally { conn.disconnect() }
                }
                val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
                withContext(Dispatchers.Main) { if (decoded != null) bmp = decoded else failed = true }
            } catch (e: Exception) {
                withContext(Dispatchers.Main) { failed = true }
            }
        }
    }
    val b = bmp
    when {
        b != null -> {
            val small = widthPx in 1..140
            Image(b.asImageBitmap(), contentDescription = null,
                modifier = Modifier.clip(RoundedCornerShape(if (small) 4.dp else 8.dp))
                    .background(Color.White)
                    .then(if (small) Modifier.height(24.dp) else Modifier.fillMaxWidth()),
                contentScale = ContentScale.Fit)
        }
        failed -> Text("[图片加载失败，联网后重进本题]", fontSize = 12.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant)
        else -> Box(Modifier.fillMaxWidth().height(40.dp), contentAlignment = Alignment.Center) {
            CircularProgressIndicator(Modifier.size(20.dp), color = Teal)
        }
    }
}

class NativeActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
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
    data class Tab(val index: Int) : Screen()
    data class Quiz(val module: ModuleInfo) : Screen()
    data class EssayList(val cat: String, val entries: List<EssayEntry>) : Screen()
    data class WrongDetail(val item: WrongItem) : Screen()
}

@Composable
fun RootView() {
    val ctx = LocalContext.current
    val store = remember { Store(ctx) }
    var tab by remember { mutableIntStateOf(0) }
    var stack by remember { mutableStateOf<List<Screen>>(emptyList()) }
    val current = stack.lastOrNull()

    BackHandler(enabled = stack.isNotEmpty()) { stack = stack.dropLast(1) }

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
                is Screen.Quiz -> QuizView(current.module, store) { stack = stack.dropLast(1) }
                is Screen.EssayList -> EssayListView(current.cat, current.entries) { stack = stack.dropLast(1) }
                is Screen.WrongDetail -> WrongDetailView(current.item) { stack = stack.dropLast(1) }
                else -> when (tab) {
                    0 -> HomeView(store) { stack = stack + Screen.Quiz(it) }
                    1 -> PlanView()
                    2 -> PracticeView(store) { stack = stack + Screen.Quiz(it) }
                    3 -> EssayView(store) { cat, entries -> stack = stack + Screen.EssayList(cat, entries) }
                    else -> MineView(store) { stack = stack + Screen.WrongDetail(it) }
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

@Composable
fun HomeView(store: Store, openQuiz: (ModuleInfo) -> Unit) {
    Column(Modifier.fillMaxSize()) {
        TopBar("考公100天冲刺")
        Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)) {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("Day ${dayNumber()} / 100", fontSize = 34.sp, fontWeight = FontWeight.Bold)
                Text("距预计考试还有 ${daysToExam()} 天 · 每天 2 小时",
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
                PLAN.firstOrNull { it.first == dayNumber() }?.let {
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
            Text("模块刷题", fontWeight = FontWeight.Bold, fontSize = 17.sp)
            MODULES.forEach { m -> ModuleRow(m, store) { openQuiz(m) } }
            Text("题库 39,276 道 · 申论 3,500+ 道 · 数据存本机，首次刷题按模块下载分片后离线可用",
                fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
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
fun PlanView() {
    Column(Modifier.fillMaxSize()) {
        TopBar("100天计划")
        LazyColumn(Modifier.padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(PLAN) { (day, title) ->
                val isToday = day == dayNumber()
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp))
                    .background(if (isToday) Teal.copy(alpha = 0.12f)
                                else MaterialTheme.colorScheme.surfaceVariant)
                    .padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("Day $day", fontSize = 12.sp, fontWeight = FontWeight.Bold,
                        color = if (isToday) Color.White else Teal,
                        modifier = Modifier.clip(RoundedCornerShape(8.dp))
                            .background(if (isToday) Teal else Teal.copy(alpha = 0.12f))
                            .padding(horizontal = 8.dp, vertical = 4.dp))
                    Spacer(Modifier.width(10.dp))
                    Text(title, fontSize = 14.sp, modifier = Modifier.weight(1f))
                    if (isToday) Text("今天", fontSize = 12.sp, color = Teal)
                }
            }
            item { Spacer(Modifier.height(16.dp)) }
        }
    }
}

@Composable
fun PracticeView(store: Store, openQuiz: (ModuleInfo) -> Unit) {
    Column(Modifier.fillMaxSize()) {
        TopBar("刷题")
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            MODULES.forEach { m -> ModuleRow(m, store) { openQuiz(m) } }
            Text("每组随机 10 题，答错自动进错题本", fontSize = 12.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
fun QuizView(module: ModuleInfo, store: Store, onBack: () -> Unit) {
    var questions by remember { mutableStateOf<List<Question>>(emptyList()) }
    var idx by remember { mutableIntStateOf(0) }
    var picked by remember { mutableStateOf<Int?>(null) }
    var score by remember { mutableIntStateOf(0) }
    var loading by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }
    var finished by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    fun load() {
        loading = true; error = null; finished = false; idx = 0; score = 0; picked = null
        scope.launch {
            try {
                val chunk = module.chunks.random()
                val all = parseQuestions(store.fetchData(chunk))
                val picked10 = all.shuffled().take(10)
                if (picked10.isEmpty()) throw Exception("题库分片为空，请重试")
                questions = picked10; loading = false
            } catch (e: Exception) {
                error = e.message ?: "加载失败"; loading = false
            }
        }
    }
    LaunchedEffect(module.id) { if (questions.isEmpty()) load() }

    Column(Modifier.fillMaxSize()) {
        TopBar(module.name, onBack)
        Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)) {
            when {
                loading -> Column(Modifier.fillMaxWidth().padding(top = 80.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    CircularProgressIndicator(color = Teal)
                    Text("加载题库分片…首次需联网下载，之后离线",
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
                    Button(onClick = { load() }, Modifier.fillMaxWidth().height(52.dp),
                        shape = RoundedCornerShape(12.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                        Text("再来一组", fontSize = 16.sp)
                    }
                }
                idx < questions.size -> {
                    val q = questions[idx]
                    Row(Modifier.fillMaxWidth()) {
                        Text("${module.name} · ${idx + 1}/${questions.size}", fontSize = 12.sp,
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
                                store.record(module.name, q, ok)
                            }.padding(16.dp)) {
                            Text("ABCDEFGH"[i.coerceAtMost(7)].toString(),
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
                        Button(onClick = {
                            picked = null
                            if (idx + 1 >= questions.size) finished = true else idx += 1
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
fun EssayView(store: Store, openList: (String, List<EssayEntry>) -> Unit) {
    var entries by remember { mutableStateOf<List<EssayEntry>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var failed by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    fun load() {
        loading = true; failed = false
        scope.launch {
            try {
                val list = parseEssays(store.fetchData("essays-index.json"))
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
fun EssayListView(cat: String, entries: List<EssayEntry>, onBack: () -> Unit) {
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
                    .background(MaterialTheme.colorScheme.surfaceVariant).padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(e.title, fontSize = 15.sp)
                    Text("${e.type} · ${e.mins} 分钟 · ${e.max} 分", fontSize = 12.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            item { Spacer(Modifier.height(16.dp)) }
        }
    }
}

@Composable
fun MineView(store: Store, openWrong: (WrongItem) -> Unit) {
    Column(Modifier.fillMaxSize()) {
        TopBar("我的")
        LazyColumn(Modifier.padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            item {
                Text("学习数据（存本机）", fontWeight = FontWeight.Bold,
                    modifier = Modifier.padding(vertical = 6.dp))
            }
            item { InfoRow("已做题", "${store.doneCount}") }
            item { InfoRow("正确率",
                if (store.doneCount == 0) "—" else "${store.rightCount * 100 / store.doneCount}%") }
            item { InfoRow("打卡天数", "${store.checkins.size}") }
            item {
                Text("错题本（${store.wrong.size}）", fontWeight = FontWeight.Bold,
                    modifier = Modifier.padding(top = 14.dp, bottom = 6.dp))
            }
            if (store.wrong.isEmpty()) {
                item {
                    Text("暂无错题，刷题答错自动进这里",
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            items(store.wrong) { w ->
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
            item {
                Column(Modifier.padding(top = 14.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("关于", fontWeight = FontWeight.Bold)
                    Text("安卓原生版第一阶段：首页/计划/刷题/错题本/申论索引。模考、时政、AI批改、云同步在后续阶段接入，网页版功能不受影响。",
                        fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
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

@Composable
fun WrongDetailView(item: WrongItem, onBack: () -> Unit) {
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
                    Text("ABCDEFGH"[i.coerceAtMost(7)].toString(), fontWeight = FontWeight.Bold,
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
            Spacer(Modifier.height(24.dp))
        }
    }
}
