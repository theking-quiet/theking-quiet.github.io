// v148:申论自查不算过关/解疑逐项/四台单机行隔离/导入器空闲判断/范文错题直达;v147:通宵多轮验证版;冷启动闪退根治(FTS onOpen只读/串行启动/题包sidecar快路径/同步默认关/云同步IO/崩溃日志)+课程刷题解锁+苹果风UI;v143:按键/二级页卡顿根治(保存异步合并落盘+序列化移IO+导航骨架先出+按压水波纹/震动即时反馈+列表Lazy化+图片内存缓存降采样)/时政原文App内WebView看不跳浏览器/每日范文拆结构补全6步带练(看拆→照点→填空→拼装→半仿→整仿);v142及以前见各处注释
package com.kaogong.app.ai

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Bundle
import android.os.Looper
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.widget.Toast
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import android.webkit.WebSettings
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.border
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Dp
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.LineBreak
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.foundation.text.KeyboardOptions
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
import java.io.FileOutputStream
import java.io.OutputStreamWriter
import java.security.KeyStore
import java.security.MessageDigest
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

// 考公学习·反复学 安卓原生版：首页/反复（轮回经验树）/66课讲解+随堂测/6模块刷题/收藏笔记/
// 时政/模考/申论全文+写作+DeepSeek批改/错题本/Supabase同步（兼容网页版 kaogong_progress）。
// 数据：题库分片从用户自己的 GitHub Pages 按需下载，缓存本地，之后离线可用。
// 进度：本地存储 + Supabase 同步（state 结构与网页版 snapshotState/applyState 一致，
// 未知字段原样保留不丢弃）；DeepSeek/Supabase key 只存本机，不进同步。

// 界面减色（第二批三端同步）：只用蓝白灰，红/绿只表示答错/答对与红标弱项；
// 不再用橙/黄/青绿/多色标签。三版仅蓝的深浅与灰蓝之别，与 iOS 同步。
// 主题版本是唯一状态源：Teal 与 colorScheme 都由它派生，点击后整棵树重组。
// 旧三色 A/B 只差一档蓝（1D4ED8 vs 2563EB）肉眼几乎无别、深色模式 primary 又写死，
// 老板点了像没反应；现拉开三档（深蓝/亮蓝/灰蓝，仍蓝白灰）且深浅模式都跟随。
var uiVersionState by mutableIntStateOf(0)
val UI_VERSION_COLORS = listOf(Color(0xFF1D4ED8), Color(0xFF0284C7), Color(0xFF475569))
val UI_VERSION_LABELS = listOf("A 深蓝", "B 亮蓝", "C 灰蓝")
var Teal by mutableStateOf(UI_VERSION_COLORS[0])
fun applyUiVersion(v: Int) {
    val vv = v.coerceIn(0, 2)
    uiVersionState = vv
    Teal = UI_VERSION_COLORS[vv]
}
// % 严格断行：LineBreak.Strictness.Strict（无 LineBreak.Strict 预设）+ 数字与 % 间
// 插入 word-joiner(U+2060) 双保险，题干/选项/解析/材料经 RichText 全覆盖。
val StrictLineBreak = LineBreak(
    strategy = LineBreak.Strategy.HighQuality,
    strictness = LineBreak.Strictness.Strict,
    wordBreak = LineBreak.WordBreak.Default
)
fun noBreakPercent(t: String): String =
    t.replace(Regex("(?<=[0-9０-９.．])%"), "\u2060%")
     .replace(Regex("(?<=[0-9０-９.．])％"), "\u2060％")
// 2026-12-21 安卓 UI 优化（四方评审）：完整蓝白灰配色，禁止 Material 默认紫基线漏出。
// 此前只设 primary，其余 surfaceVariant/secondary/底栏容器全是默认淡紫，是紫卡根因。
fun appLightColors() = lightColorScheme(
    primary = Teal, onPrimary = Color.White,
    primaryContainer = Teal.copy(alpha = 0.14f), onPrimaryContainer = Teal,
    secondary = Color(0xFF475569), onSecondary = Color.White,
    secondaryContainer = Color(0xFFE2E8F0), onSecondaryContainer = Color(0xFF334155),
    tertiary = Color(0xFF475569), onTertiary = Color.White,
    tertiaryContainer = Color(0xFFE2E8F0), onTertiaryContainer = Color(0xFF334155),
    background = Color(0xFFF2F2F7), onBackground = Color(0xFF1C1C1E),
    surface = Color.White, onSurface = Color(0xFF1C1C1E),
    surfaceVariant = Color(0xFFE5E5EA), onSurfaceVariant = Color(0xFF8E8E93),
    surfaceTint = Color.Transparent,
    surfaceBright = Color.White, surfaceDim = Color(0xFFE5E5EA),
    surfaceContainerLowest = Color.White, surfaceContainerLow = Color(0xFFF8FAFC),
    surfaceContainer = Color(0xFFF1F5F9), surfaceContainerHigh = Color(0xFFE5E5EA),
    surfaceContainerHighest = Color(0xFFE2E8F0),
    outline = Color(0xFFD1D1D6), outlineVariant = Color(0xFFE2E8F0),
    error = Color(0xFFC62828), onError = Color.White,
    errorContainer = Color(0xFFFEE2E2), onErrorContainer = Color(0xFF7F1D1D),
    inverseSurface = Color(0xFF1C1C1E), inverseOnSurface = Color(0xFFF8FAFC),
    inversePrimary = Color(0xFF93C5FD), scrim = Color(0xFF0F172A)
)
fun appDarkColors() = darkColorScheme(
    primary = when (uiVersionState) { 1 -> Color(0xFF38BDF8); 2 -> Color(0xFF94A3B8); else -> Color(0xFF60A5FA) },
    onPrimary = Color(0xFF0B1220),
    primaryContainer = Teal.copy(alpha = 0.32f), onPrimaryContainer = Color(0xFFDBEAFE),
    secondary = Color(0xFF94A3B8), onSecondary = Color(0xFF0B1220),
    secondaryContainer = Color(0xFF1E293B), onSecondaryContainer = Color(0xFFE2E8F0),
    tertiary = Color(0xFF94A3B8), onTertiary = Color(0xFF0B1220),
    tertiaryContainer = Color(0xFF1E293B), onTertiaryContainer = Color(0xFFE2E8F0),
    background = Color(0xFF0B0E13), onBackground = Color(0xFFE5E7EB),
    surface = Color(0xFF11161D), onSurface = Color(0xFFE5E7EB),
    surfaceVariant = Color(0xFF1A212B), onSurfaceVariant = Color(0xFF94A3B8),
    surfaceTint = Color.Transparent,
    surfaceBright = Color(0xFF1A212B), surfaceDim = Color(0xFF0B0E13),
    surfaceContainerLowest = Color(0xFF0B0E13), surfaceContainerLow = Color(0xFF11161D),
    surfaceContainer = Color(0xFF151C25), surfaceContainerHigh = Color(0xFF1A212B),
    surfaceContainerHighest = Color(0xFF232D3A),
    outline = Color(0xFF334155), outlineVariant = Color(0xFF243041),
    error = Color(0xFFF87171), onError = Color(0xFF450A0A),
    errorContainer = Color(0xFF7F1D1D), onErrorContainer = Color(0xFFFEE2E2),
    inverseSurface = Color(0xFFE5E7EB), inverseOnSurface = Color(0xFF1C1C1E),
    inversePrimary = Teal, scrim = Color.Black
)
// 字号层级对齐 iOS 精致感：标题 20/17/15，正文 14/13，辅助 12，行高约 1.45 倍
val AppTypography = Typography(
    headlineSmall = TextStyle(fontSize = 20.sp, lineHeight = 27.sp, fontWeight = FontWeight.Bold, lineBreak = StrictLineBreak),
    titleLarge = TextStyle(fontSize = 19.sp, lineHeight = 26.sp, fontWeight = FontWeight.Bold, lineBreak = StrictLineBreak),
    titleMedium = TextStyle(fontSize = 17.sp, lineHeight = 24.sp, fontWeight = FontWeight.Bold, lineBreak = StrictLineBreak),
    titleSmall = TextStyle(fontSize = 15.sp, lineHeight = 22.sp, fontWeight = FontWeight.SemiBold, lineBreak = StrictLineBreak),
    bodyLarge = TextStyle(fontSize = 15.sp, lineHeight = 23.sp, lineBreak = StrictLineBreak),
    bodyMedium = TextStyle(fontSize = 14.sp, lineHeight = 21.sp, lineBreak = StrictLineBreak),
    bodySmall = TextStyle(fontSize = 13.sp, lineHeight = 19.sp, lineBreak = StrictLineBreak),
    labelLarge = TextStyle(fontSize = 14.sp, lineHeight = 20.sp, fontWeight = FontWeight.SemiBold, lineBreak = StrictLineBreak),
    labelMedium = TextStyle(fontSize = 12.sp, lineHeight = 17.sp, lineBreak = StrictLineBreak),
    labelSmall = TextStyle(fontSize = 11.sp, lineHeight = 14.sp, lineBreak = StrictLineBreak)
)
// 卡片统一：白/深面 + 1dp 细边框 + 16dp 圆角（iOS 式细分隔、克制层次）
@Composable
fun Modifier.cardSurface(radius: Dp = 20.dp): Modifier = this
    // v147 苹果风:大圆角+柔和投影+细分隔线(原 1dp 硬边框)
    .shadow(2.dp, RoundedCornerShape(radius), clip = false)
    .clip(RoundedCornerShape(radius))
    .background(MaterialTheme.colorScheme.surface)
    .border(0.5.dp, MaterialTheme.colorScheme.outlineVariant, RoundedCornerShape(radius))
// v124 状态徽标:说人话的小标签(需要加强/待复测/在学/已过关/未学)
@Composable
fun StatusBadge(text: String, danger: Boolean = false) {
    Text(text, fontSize = 12.sp, fontWeight = FontWeight.Bold, maxLines = 1,
        color = if (danger) MaterialTheme.colorScheme.error else Teal,
        modifier = Modifier.clip(RoundedCornerShape(99.dp))
            .background(if (danger) MaterialTheme.colorScheme.error.copy(alpha = 0.12f)
                        else Teal.copy(alpha = 0.12f))
            .padding(horizontal = 9.dp, vertical = 5.dp))
}
// v124 工具网格卡:整卡可点等高,标题/说明/底部入口三段对齐
@Composable
fun ToolCard(title: String, sub: String, foot: String,
             modifier: Modifier = Modifier, onClick: () -> Unit) {
    Column(modifier.fillMaxHeight().cardSurface()
        .clickable(role = Role.Button) { onClick() }.padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(title, color = Teal, fontWeight = FontWeight.Bold, fontSize = 15.sp, maxLines = 1)
        Text(sub, fontWeight = FontWeight.SemiBold, fontSize = 14.sp, lineHeight = 20.sp,
            maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.height(40.dp))
        Spacer(Modifier.weight(1f))
        Text(foot, fontSize = 12.sp, maxLines = 1, color = Teal)
    }
}
// v124 首页数据格:整格可点进已有明细页
@Composable
fun HomeStatCell(value: String, label: String, modifier: Modifier = Modifier,
                 onClick: () -> Unit) {
    Column(modifier.clip(RoundedCornerShape(12.dp))
        .background(MaterialTheme.colorScheme.surfaceVariant)
        .border(1.dp, MaterialTheme.colorScheme.outlineVariant, RoundedCornerShape(12.dp))
        .clickable(role = Role.Button) { onClick() }
        .padding(vertical = 11.dp),
        horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, fontSize = 19.sp, fontWeight = FontWeight.Bold, maxLines = 1)
        Text(label, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}
// 进度条统一：0% 不显示 Material3 默认的蓝色端点圆点（trackStopIndicator），
// 轨道用灰蓝；>0 才显蓝。所有 LinearProgressIndicator 逐步换到这里。
@Composable
fun AppProgress(progress: Float, modifier: Modifier = Modifier) {
    val p = progress.coerceIn(0f, 1f)
    LinearProgressIndicator(
        progress = { p },
        modifier = modifier.height(6.dp).clip(RoundedCornerShape(99.dp)),
        color = if (p <= 0f) MaterialTheme.colorScheme.outlineVariant else Teal,
        trackColor = MaterialTheme.colorScheme.surfaceVariant,
        gapSize = 0.dp,
        drawStopIndicator = {}
    )
}
// 答对绿只作语义色，深色模式提亮保证对比度
@Composable
fun correctColor(): Color =
    if (isSystemInDarkTheme()) Color(0xFF66BB6A) else Color(0xFF2E7D32)
// 间隔复习说明：当前是 1/3/7/14 固定档位到期复测，不冒充自适应间隔模型
const val APP_VERSION = "v148" // v143 三端一致;版本号只在「我的→设置/关于」内显示,首页/我的概览不露
const val REVIEW_NOTE = "间隔复习：错题与收藏按 1/3/7/14 天到期复测，四档全过才移出队列；复测答错回退一档不清零。例：今天错的题，明天先复测一次。"
// v137 计数口径(全端统一,集中常量):展示总数51423=主库38946+题包计分题12477;计分池48251。
// 题包v11分布政治1342/常识1419/言语4526/数量523/判断4013/资料654,按小类占比摊入小类,大类=小类和(数量4537)。
const val BANK_MAIN_TOTAL = 38946
const val BANK_POOL_TOTAL = 12477
const val BANK_TOTAL = 51423
const val BANK_SCORED_TOTAL = 48251
// v134 课程压缩:66课=必修48+选修18。课数据不在本文件(LESSONS_JSON外部定义,只读引用),
// 本文件只用选修ID集合实现压缩,不改课数据。数量必修6=L7/L8/L38/L39/L40/L41;
// 常识必修仅L56,其余常识(L11/L12/L20/L53/L54/L55/L57/L58/L59/L60)走每周周卡次级入口。
val ELECTIVE_LESSONS = setOf("L11", "L12", "L17", "L18", "L20",
    "L42", "L43", "L44", "L45", "L46", "L47",
    "L53", "L54", "L55", "L57", "L58", "L59", "L60")
val COMMONS_WEEKLY_LESSONS = listOf("L11", "L12", "L20", "L53", "L54",
    "L55", "L57", "L58", "L59", "L60")
fun isElectiveLesson(id: String): Boolean = id in ELECTIVE_LESSONS
const val ISO_PACK_VERSION = 11 // v137 题包v11(总13515/计分12477),与计数常量同源
const val ISO_PACK_TOTAL = 13515
// 题包计分题按分类大类分布(分类页按小类占比摊入,大类=小类和,不单独列)
val ISO_POOL_BY_CAT = mapOf("政治理论" to 1342, "常识判断" to 1419, "言语理解与表达" to 4526,
    "数量关系" to 523, "判断推理" to 4013, "资料分析" to 654)
// 题包计分题按刷题模块分布(常识含政治+常识;图形无题包题,不重复计判断)
val ISO_POOL_BY_MODULE = mapOf("verbal" to 4526, "logic" to 4013, "math" to 523,
    "data" to 654, "common" to 2761, "graphic" to 0)
// 复测阶梯统一 1/3/7/14：step 0..3 对应四档，step3 答对才退出；旧队列 step0..2 语义不变直接兼容
val REVIEW_INTERVALS = listOf(1, 3, 7, 14)
// 选项字母统一按索引生成 ABCDEFGH，一对一带练/刷题/模考不硬编码 ABCD
fun optLetter(i: Int): String = "ABCDEFGH"[i.coerceIn(0, 7)].toString()
// v135 术语人话:课名加人话副标题(先说干嘛,术语后置),三端同口径
fun lessonPlainTitle(lesson: Lesson): String {
    val t = lesson.title
    return when {
        t.contains("归纳概括") -> "从材料里找要点，一条一条写"
        t.contains("对策") || t.contains("公文") -> "写怎么办 / 按格式写"
        t.contains("速算") -> "资料题综合算、算得快"
        t.contains("综合分析") && lesson.mod.contains("申论") -> "先表态，再讲理由"
        t.contains("综合分析") -> "几道小题综合着算"
        t.contains("文章") || t.contains("立意") || t.contains("论证") -> "写大作文：先定中心，再摆理由"
        t.contains("申论") -> "从材料里找能得分的句子"
        t.contains("增长率") -> "今年比去年多了几成"
        t.contains("增长量") || t.contains("基期") -> "今年比去年多多少 / 去年是多少"
        t.contains("比重") -> "这一块占全部多少"
        t.contains("平均数") || t.contains("倍数") -> "平均多少 / 是几倍"
        t.contains("逻辑填空") || t.contains("实词") || t.contains("成语") -> "选最合适的词填空"
        t.contains("主旨") || t.contains("意图") || t.contains("片段") -> "找一段话主要说什么"
        t.contains("排序") || t.contains("衔接") -> "把句子排顺、接上"
        t.contains("细节") || t.contains("标题") -> "对细节 / 给一段话起标题"
        t.contains("图形") -> "看图形有什么规律"
        t.contains("定义") -> "按定义对号入座"
        t.contains("类比") -> "找两个词是什么关系"
        t.contains("加强") || t.contains("削弱") || t.contains("翻译") ||
            t.contains("真假") || t.contains("逻辑") -> "看理由站不站得住"
        t.contains("方程") || t.contains("比例") -> "列个式子算出来"
        t.contains("经济") || t.contains("利润") -> "算赚了多少钱"
        t.contains("行程") -> "算路程、速度、时间"
        t.contains("工程") -> "算几个人几天干完活"
        t.contains("排列组合") || t.contains("概率") -> "算有几种排法 / 机会多大"
        t.contains("几何") -> "算图形边长面积"
        t.contains("浓度") -> "算水里掺了多少"
        t.contains("年龄") || t.contains("周期") || t.contains("数列") ||
            t.contains("最值") -> "找数字规律算下去"
        lesson.mod.contains("常识") || lesson.mod.contains("政治") -> "常识记要点，不用推导"
        else -> "先看老师做，再照着做"
    }
}
// 术语首现人话同位语:只在讲解文本展示时加,不改课数据
fun humanizeTerms(text: String): String = text
    .replaceFirst("采分点", "采分点（能得分的要点）")
    .replaceFirst("总括词", "总括词（带头的一句话）")
    .replaceFirst("现期", "现期（今年的数）")
    .replaceFirst("基期", "基期（去年的数）")
    .replaceFirst("比重", "比重（占多少）")
// 选项>4 的紧凑标签：8 选项 46 道维持暂缓、不计分
@Composable
fun EightOptTag(optCount: Int) {
    if (optCount > 4) Text("8选项题 · 非4选项格式 · 这题不计分", fontSize = 11.sp,
        fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.error,
        modifier = Modifier.clip(RoundedCornerShape(99.dp))
            .background(MaterialTheme.colorScheme.error.copy(alpha = 0.10f))
            .padding(horizontal = 10.dp, vertical = 5.dp))
}
val FILTER_NOTE = "筛选：申论按年份/地区/关键词搜索（如「2025 河南」），行测按大类选。行测共 $BANK_TOTAL 道（计分 $BANK_SCORED_TOTAL 道），含题包计分题 $BANK_POOL_TOTAL 道，已混入各模块；申论3562条＋内置原创4道＝3566道；难度无数据不提供。"
const val DATA_BASE = "https://theking-quiet.github.io/kaogong-100/data/"
const val SUPABASE_URL = "https://gnvvqutyssoornkscpiu.supabase.co"
// anon/publishable key 由 CI 构建时从 GitHub 机密 SUPABASE_ANON_KEY 注入替换占位（与网页版/iOS 同款）；
// 本地未注入时视为未配置。绝不放 service/secret key。
const val SUPABASE_ANON_KEY_INJECTED = "__SUPABASE_ANON_KEY__"

data class Question(val id: Int, val s: String, val o: List<String>, val a: Int, val w: String, val d: String, val mod: String = "",
                    val seenAnswer: Boolean = false, val fallback: Boolean = false,
                    val subcat: String = "", val kpId: String = "",
                    // 题包题:isoQid 非空即题包题,id 为稳定负哈希,
                    // 题面只存本机题包,绝不进 WrongItem/reviewQueue/收藏的明文同步
                    val isoQid: String = "", val henan: Boolean = false,
                    // v134 洗牌身份:origKey=洗牌前 qKey(错题/复测/收藏键不随选项序变),
                    // optOrder=显示序对应的原选项下标(题包题只存下标恢复洗牌序,不落题面)
                    val origKey: String = "", val optOrder: List<Int> = emptyList())
// 题包 qid -> 稳定负 id:与主库正 id 不撞,同 qid 跨会话/跨版本不变
fun isoStableId(qid: String): Int {
    var h = -375076303 // FNV-1a 32 位偏移基(有符号表示)
    for (c in qid) { h = h xor c.code; h *= 16777619 }
    return -((h and 0x3FFFFFFF) + 1)
}
// 题包 module 短名 -> doneByMod/分类长名(与 FENBI_CATS 同名,计数才对得上)
fun isoLongModule(module: String): String = when (module.trim()) {
    "言语", "言语理解" -> "言语理解与表达"
    "判断", "图形", "图形推理" -> "判断推理"
    "数量" -> "数量关系"
    "资料" -> "资料分析"
    "常识" -> "常识判断"
    "政治" -> "政治理论"
    else -> module.trim()
}
// catKey(大类或 大类/小类 或 __daily__) -> 题包 module 短名;每日一练不限模块
fun isoModuleForCat(catKey: String): String? {
    if (catKey == "__daily__") return null
    // 图形推理小类不注入判断题包题(题包无图形题),避免图形课/小类抽到逻辑题
    if (catKey.contains("图形推理")) return ""
    return when (catKey.substringBefore("/")) {
        "言语理解与表达", "言语理解", "言语" -> "言语"
        "判断推理", "图形推理", "判断" -> "判断"
        "数量关系", "数量" -> "数量"
        "资料分析", "资料" -> "资料"
        "常识判断", "常识" -> "常识"
        "政治理论", "政治" -> "政治"
        else -> ""
    }
}

// v86 同步网页v83-v85:争议图推33暂缓+v83暂缓9+仲裁修正表
val DISPUTED_GRAPHIC = setOf(10297148,13504266,16593051,1796428,1797352,19889498,2024142,2047762,2051112,2172864,2188180,2188184,2188862,2247186,2261563,2295535,2307699,2376453,2376548,2376763,2376811,2387995,2605835,2730660,3523361,3523381,4630369,4651897,4651997,4818229,5484014,5509864,5697866)
val BADQ83 = setOf(2057028,2031294,17058550,2056996,91025618,91026301,2261654,2188354,91026449) // v139 v83坏题9道
val DELETED_Q330 = setOf(1957,1959,1965,1987,2133,2149,2159,2181,2241,2251,2325,2339,2401,2407,2419,3237,3327,3329,3339,3375,3389,3425,5669,5703,5707,5717,5801,5819,5827,5897,5973,5983,5997,6101,6159,6281,6285,6291,6295,6311,6315,6319,6323,6427,6429,6431,6445,6469,6481,6509,6533,6595,6611,6661,6665,6681,6723,6743,7375,7423,7741,7781,8545,9363,9407,9875,10725,11541,12079,12093,12185,12203,12215,12243,12273,12327,13081,16459,16473,16545,16611,16621,16625,16637,16651,16673,16701,16845,16881,18909,18917,18921,18925,18971,19005,19019,19033,19061,19073,19115,19121,19143,19173,19191,19203,19259,19267,19277,19291,19807,20173,20191,27093,37331,42973,43033,43035,43041,43051,43143,43357,43361,43367,43369,43371,43375,44015,44119,44129,44419,44421,44735,44961,44963,44965,44969,44971,44973,44975,45291,45761,45765,45769,45771,45773,45933,46121,46229,46231,46233,46245,46253,46255,46257,46261,46265,46279,46285,46289,46291,46293,48293,48295,49055,49057,49059,49113,49131,49283,50205,50209,50475,161391,163819,163821,163823,163825,163827,163829,163831,163835,163841,163847,163855,163857,163859,163863,163865,163871,219275,219293,250097,410683,410703,410719,410729,410735,411487,411597,411845,464687,464705,464715,495867,495869,566017,567229,584561,584567,584627,592995,820095,826875,827245,827367,827593,827681,1129597,1129625,1325763,1325765,1325767,1325769,1325771,1363755,1363791,1365513,1365545,1365555,1365581,1365611,1503393,1543071,1679236,1679244,1685834,1685842,1686928,1686932,1686938,1687260,1750362,1750364,1750368,1750372,1750376,1750386,1750388,1750390,1750394,1750396,1750402,1750404,1750406,1752032,1789560,1796534,2005602,2006224,2031234,2031242,2031292,2031386,2031408,2033122,2033126,2033128,2034162,2034164,2034166,2034168,2036676,2036692,2036720,2054594,2054686,2054700,2054702,2055144,2055146,2055856,2055858,2057172,2057180,2057186,2057190,2057194,2066214,2070408,2070412,2070414,2070418,2070422,2070424,2070428,2264472,2270794,2270795,2270796,2295342,2367894,2377328,2452910,2453088,2453103,2453242,2731034,2731481,2742339,2742377,4651924,4651957,4651999,4678623,4790308,4807505,4809522,5676456,5703521,11445956,16540249,16540264,18983269,91017241,91018927,91022040,91022285,91025153,91025752,91026491) // v125 材料缺失330题删除名单
val BADQ129 = setOf(365,3095,3287,4323,4439,4445,5699,6215,6245,6309,6789,8629,8939,8957,10459,10465,10573,10585,10633,10667,11563,11629,11769,11831,11839,11939,16227,16731,17025,17035,17047,17073,17129,19183,19705,19893,21685,21823,21835,21845,21853,21865,24215,24223,24245,27233,44413,47733,163837,410525,413881,464665,495873,566747,566785,584521,584545,584551,584615,592975,592979,748731,754379,826805,826819,827481,1365481,1365501,1365507,1511035,1541867,1679612,1679616,1685826,1685874,1686912,1702026,1702264,1723408,1746648,1752518,1752524,1752528,1752530,1752532,1752534,1752760,1752768,1752788,1752792,1752826,1752828,1752858,1752864,1758814,1758830,1758834,1758836,1758840,1789558,1805160,1805162,1805180,2010548,2010550,2012556,2021756,2028472,2028520,2030930,2030936,2030946,2030956,2030968,2030972,2030978,2030982,2030996,2031014,2031018,2031022,2031026,2031246,2031250,2031294,2032234,2032236,2036696,2042030,2042060,2050408,2050632,2050650,2050732,2051278,2052052,2052056,2052058,2056996,2057028,2133790,2136560,2136732,2136946,2136950,2136952,2136954,2136956,2136962,2136964,2136972,2137010,2137012,2137270,2137348,2137352,2137366,2137368,2166006,2172315,2172329,2172332,2172564,2172566,2185060,2187400,2187521,2187988,2188354,2188515,2188517,2188597,2188600,2188628,2188629,2188646,2188647,2188648,2188649,2188650,2188652,2255620,2256317,2256318,2256319,2256335,2261512,2261520,2261521,2261528,2261532,2261639,2261640,2261641,2261642,2261643,2261654,2261926,2261938,2261948,2261960,2262523,2262542,2262544,2262715,2264133,2264143,2264397,2270517,2271239,2274537,2274567,2274575,2274592,2274594,2274597,2274598,2274599,2274600,2274603,2274604,2295294,2295420,2295669,2295673,2295675,2367895,2367913,2368000,2376650,2376654,2376656,2376702,2376821,2377329,2377330,2385103,2388290,2393965,2395199,2440014,2443915,2443916,2443917,2443918,2443919,2443920,2443921,2443922,2443923,2443924,2443925,2443926,2443927,2443928,2443929,2443930,2443931,2443932,2443933,2443934,2448584,2450969,2452611,2452665,2452743,2452745,2452746,2453014,2453030,2453031,2453059,2453063,2453073,2453083,2453085,2453212,2453225,2453226,2453227,2453236,2453249,2453250,2578995,2578998,2578999,2579000,2579713,2616126,2616130,2633369,2668133,2668136,2669092,2719434,2719435,2719437,2719439,2719440,2719442,2725411,2742046,2742232,2742236,2742238,2742241,2742324,2742335,2742337,2742343,2742346,2742347,2742350,2742351,2742353,2742354,2742367,2742370,3523558,4639342,4639343,4639347,4639348,4651769,4651781,4651782,4651943,4651949,4652026,4652232,4652235,4652236,4652238,4652243,4652244,4652252,4652255,4652259,4652262,4674870,4674872,4674876,4674890,4674893,4674900,4678611,4695897,4695953,4695957,4695962,4704606,4714269,5104240,5423688,5423693,5423697,5423699,5423768,5423783,5423786,5423789,5423793,5423794,5423796,5445891,5445892,5445893,5445904,5445905,5445907,5483951,5483954,5483959,5483960,5483964,5483965,5483971,5483974,5483975,5509677,5658539,5658542,5658557,5658569,5658571,5665319,5676245,5692084,5692086,5692089,5701827,5833578,5833581,5833584,5893748,5893750,5893757,10297266,10297413,11226544,11226555,11226557,11226558,11445954,11445961,11446040,11446048,12100983,12100984,12536525,12881915,13319307,13504593,13628205,13628207,15833761,15833764,17058550,17467592,17900776,17900777,17900787,18643900,19181433,19283987,19283990,19283991,19283992,19452388,19452409,19526245,19526392,19526406,19526408,19526411,19526413,91025618,91026301,91026449) // v138 坏题隔离439(同网页BADQ/iOS kBadQ129):此前安卓缺此表,426道坏题进计分池
// v129内嵌暂缓名单2580题(与quality-index v7一致,离线兜底):不进过关计分复测,自由刷题标注
val GATED_SET = setOf(275,757,945,973,1133,1169,1193,1221,1261,1341,1719,1903,2167,2175,2635,2769,2817,2965,2967,2971,2987,3111,3123,3217,3465,3613,3783,3839,3869,4483,4497,4503,5003,5021,5029,5067,5119,5159,5165,5231,5263,5333,5337,5477,5571,5715,5735,5763,5789,5799,5825,5877,5895,6023,6063,6071,6079,6119,6231,6387,6831,6983,7571,8081,8185,8349,8369,8435,9001,9071,9243,9629,9691,9885,10059,10061,10089,10203,10283,10305,10307,10507,10535,10609,10705,10831,11035,11123,11129,11133,11367,11455,11563,11981,12029,12051,12231,12465,12495,12629,12763,12779,12837,12921,12989,13113,13345,13459,13929,14229,14339,14351,14361,14729,14863,14897,14971,15295,15297,15323,15621,15723,15725,15737,15801,15899,16047,16059,16145,16161,16187,16197,16219,16481,16483,16527,16595,16827,17061,17123,17353,17399,17429,17487,17741,17767,17863,17903,17919,18097,18785,18807,19165,19489,19515,19773,19893,19931,20067,20701,20979,21203,21219,21379,21537,21561,21563,21567,21593,21789,22005,22009,22063,22117,22219,22229,22267,22421,22547,22627,22665,23299,23389,23571,23593,23829,24005,24015,24951,25427,25445,27401,28121,28125,28127,30221,36947,43117,43121,43131,43133,43137,43141,43151,43239,43245,43317,43321,43381,43409,43445,43457,43467,43477,43711,43817,43819,43821,43855,43857,43859,43861,43863,43905,43979,44097,44125,44133,44135,44403,44415,44471,44487,44489,44773,44781,44783,44811,44919,44977,45097,45101,45109,45127,45181,45529,45691,45787,45909,45941,45949,46053,46313,46321,46365,47731,47797,47909,47925,47927,48117,48119,48121,48197,48215,48347,48369,48371,48935,48955,48969,49053,49135,49301,49501,49521,49543,49547,49555,49567,49569,49587,49605,49637,49789,49849,49881,49907,50259,50275,50279,50289,50433,50451,50459,50463,50671,50713,50739,50823,51627,51629,51677,51687,51689,51871,51995,52011,52013,52055,52137,52139,52265,52275,53025,53095,53097,53103,53105,53203,161375,161395,161421,161497,161499,161501,161503,161523,163325,163449,163455,163461,163599,163611,163861,200563,200571,202637,202651,202675,206017,218579,218635,218671,218853,219061,219177,219211,220531,220551,220569,220717,248535,248609,253399,253629,410815,410819,410837,410997,411003,411077,411257,411265,411299,411305,411475,411575,411617,411857,412127,413941,413957,413969,451091,453833,453835,455075,455083,455111,455113,455121,455203,455281,455295,455317,455387,455453,455723,455807,455819,455935,456097,457599,457601,457605,457609,457617,457639,457959,464349,465137,465151,465165,466635,495865,495875,495889,495903,540995,541081,541221,561549,563229,563371,563375,563379,563383,566577,566845,567071,567157,567191,584209,584407,584445,584969,592999,593005,593021,636659,638617,748779,748781,754329,754349,754373,764111,764223,764257,769155,770389,820089,820105,820109,820231,826201,826717,826787,826813,826889,826897,827255,827263,827329,827671,827673,1002711,1002743,1002851,1003207,1003541,1003619,1003701,1004279,1004321,1004367,1004411,1005753,1129325,1130247,1130815,1324145,1325007,1325225,1325231,1325479,1325485,1363783,1367051,1367267,1367299,1368229,1369353,1370643,1378887,1379687,1385611,1385883,1388279,1392529,1392531,1503575,1503599,1503617,1541947,1541949,1587119,1587135,1587249,1587285,1587365,1679170,1679230,1679266,1679292,1679566,1679580,1679594,1679630,1685868,1686994,1688554,1688568,1688572,1688574,1688578,1688580,1688920,1688952,1689062,1702260,1702416,1703788,1723384,1723452,1723462,1723476,1723554,1746780,1746792,1746796,1746802,1746810,1746812,1746816,1746818,1746820,1746822,1750298,1750424,1751342,1751782,1751822,1752488,1752592,1752606,1752610,1752612,1752616,1752622,1752634,1752640,1752654,1752662,1752672,1756324,1758114,1758934,1758936,1758946,1772362,1772364,1772366,1772372,1772376,1772380,1787114,1789628,1789630,1789632,1789634,1789638,1789640,1789642,1789644,1791538,1791834,1791862,1791864,1791868,1791872,1791876,1791880,1796162,1796202,1796210,1796216,1796220,1796252,1796288,1796338,1796340,1796342,1796428,1796524,1796538,1796584,1796628,1796650,1796654,1797228,1797352,1797434,1797582,1797586,1797596,1797850,1797912,1797914,1797916,1797918,1797920,1805104,1992354,2001600,2006078,2006294,2006590,2006600,2006612,2015322,2015330,2015336,2015342,2015392,2015436,2015506,2021752,2021802,2021822,2021870,2021892,2021904,2021916,2021920,2021922,2021926,2021928,2021948,2021956,2022276,2022282,2022302,2024142,2024182,2024184,2024188,2024190,2024192,2024196,2024198,2028280,2028282,2028284,2028286,2028288,2028294,2028296,2028300,2028302,2028314,2028332,2028348,2028352,2028356,2028358,2028364,2028370,2028440,2028468,2028496,2028512,2030100,2030108,2030130,2030132,2030136,2030142,2030148,2030154,2030160,2031160,2031162,2031166,2031168,2031174,2031176,2031178,2031184,2031186,2031188,2031192,2031198,2031200,2031258,2031266,2031294,2031296,2031326,2031498,2031508,2031606,2031610,2031616,2032186,2032194,2032196,2032206,2032236,2032972,2032980,2032998,2033054,2033156,2033170,2033326,2033334,2033342,2033354,2033360,2033368,2033372,2033378,2033380,2033382,2033392,2033408,2033494,2033504,2033516,2033526,2033788,2033794,2033800,2033806,2033808,2034076,2034084,2034134,2035172,2035176,2035196,2035206,2035218,2035228,2036704,2036796,2037926,2038814,2042018,2042094,2042098,2042106,2042160,2042288,2042348,2042698,2042722,2042786,2042798,2042808,2042810,2042816,2042828,2042846,2042848,2042852,2043616,2043702,2043706,2043708,2043710,2045696,2045712,2045718,2045756,2045760,2045764,2045774,2047016,2047024,2047030,2047654,2047658,2047662,2047686,2047704,2047720,2047738,2047740,2047742,2047754,2047762,2047806,2047824,2047830,2047856,2049292,2049296,2049298,2049300,2049328,2049332,2049334,2049348,2049356,2049366,2049374,2049382,2049508,2049524,2049536,2049540,2049546,2049570,2049574,2049576,2049580,2049584,2049598,2049612,2049614,2049620,2049714,2049716,2049734,2049736,2049816,2049830,2049848,2049856,2049864,2049872,2049936,2050010,2050172,2050272,2050552,2050644,2050654,2050666,2050708,2050712,2050812,2050906,2050944,2050966,2050980,2050982,2050986,2050988,2050996,2050998,2051066,2051084,2051088,2051092,2051112,2051124,2051130,2051138,2051140,2051184,2051204,2051374,2051378,2051380,2051382,2051434,2051514,2051540,2051572,2051590,2051620,2051668,2051674,2051728,2052070,2052072,2052074,2052076,2052078,2052082,2052084,2052088,2052160,2052184,2052210,2052218,2054008,2054034,2054048,2054058,2054104,2054148,2054182,2054186,2054188,2054190,2054192,2054198,2054200,2054222,2055438,2055498,2055662,2055772,2056846,2056862,2056874,2056882,2056908,2056910,2056924,2056950,2056994,2056996,2057028,2057072,2057174,2060434,2060436,2060620,2060622,2060646,2060672,2060682,2062702,2062764,2062834,2062836,2062844,2062846,2062852,2062854,2062856,2066140,2066176,2066190,2066192,2066264,2066938,2066946,2067060,2067082,2067084,2067090,2068080,2068120,2097096,2097170,2097178,2097262,2097266,2097268,2097270,2097278,2133474,2133500,2133502,2133506,2133510,2133628,2133630,2136482,2136486,2136488,2136492,2136494,2136614,2136628,2136632,2136660,2136666,2136668,2136854,2136874,2136882,2136888,2136894,2136896,2136914,2136920,2136966,2136994,2137006,2137018,2137220,2137394,2139380,2139518,2139544,2139548,2139560,2139582,2144553,2144590,2144592,2144593,2144595,2144597,2144598,2144599,2144600,2144603,2144604,2144606,2144607,2144614,2144615,2144665,2144696,2144739,2144748,2145031,2145032,2145034,2145061,2166029,2166032,2166149,2166151,2166166,2166192,2166201,2166202,2166221,2166222,2166228,2172071,2172074,2172077,2172101,2172123,2172136,2172144,2172145,2172164,2172166,2172182,2172271,2172275,2172277,2172283,2172285,2172292,2172297,2172298,2172304,2172326,2172334,2172456,2172458,2172560,2172701,2172702,2172703,2172705,2172707,2172736,2172797,2172864,2172872,2172876,2172879,2172880,2172881,2172882,2172883,2184619,2184622,2184626,2184631,2184658,2184725,2185083,2185099,2185109,2185113,2185118,2185129,2185132,2185135,2185136,2185142,2185150,2187400,2187514,2187523,2187528,2187530,2187617,2187629,2187645,2187747,2187784,2187792,2187795,2187797,2187798,2187804,2187805,2187809,2187824,2187827,2187833,2187835,2187843,2187853,2187857,2187862,2187867,2187882,2187891,2187892,2188017,2188043,2188118,2188152,2188156,2188159,2188160,2188164,2188166,2188167,2188168,2188169,2188170,2188180,2188184,2188208,2188209,2188210,2188214,2188248,2188293,2188311,2188335,2188336,2188341,2188346,2188378,2188381,2188386,2188404,2188503,2188508,2188533,2188565,2188577,2188582,2188718,2188727,2188732,2188770,2188862,2188887,2188888,2189136,2195843,2195849,2195856,2247156,2247184,2247186,2247198,2247263,2247266,2247269,2247271,2247276,2247279,2247282,2247293,2247297,2247329,2247343,2253320,2255618,2255658,2255794,2255818,2255826,2255828,2255838,2255860,2255869,2255880,2255884,2255906,2255940,2255965,2256392,2256398,2256410,2256417,2256431,2256433,2256437,2259179,2261533,2261563,2261601,2261603,2261606,2261723,2261734,2261821,2261884,2261885,2261886,2261887,2261889,2261907,2261923,2261943,2261945,2261954,2261955,2261959,2261975,2261977,2262029,2262519,2262520,2262591,2262593,2262594,2262598,2262599,2262717,2262728,2262797,2262817,2262822,2262880,2263118,2263119,2263120,2263124,2263129,2263131,2264127,2264129,2264158,2264164,2264165,2264320,2264329,2264400,2264414,2264417,2264421,2264425,2264434,2264435,2264436,2264438,2264467,2270495,2270503,2270526,2270556,2270557,2270558,2270560,2270565,2270606,2270613,2270668,2270672,2270728,2270747,2270753,2270843,2270861,2270898,2270918,2270929,2270937,2270939,2270947,2270984,2271013,2271356,2271389,2271409,2271411,2271414,2272297,2274478,2274483,2274486,2274494,2274497,2274498,2274520,2274523,2274526,2274528,2274533,2274535,2274536,2274538,2274561,2280930,2280931,2280937,2280943,2280947,2280972,2280981,2280996,2281002,2295354,2295367,2295480,2295516,2295523,2295535,2295550,2295581,2295661,2307697,2307699,2307702,2307718,2307724,2307728,2307729,2307730,2307734,2307749,2307774,2366004,2366015,2366019,2366022,2366024,2367772,2367775,2367780,2367782,2367783,2367785,2367786,2367793,2367797,2367832,2367853,2367891,2367897,2367902,2367904,2367914,2367946,2367959,2367971,2367973,2367975,2367976,2367994,2367998,2368026,2368028,2374674,2374696,2374705,2374732,2374798,2374813,2374819,2374823,2374830,2376453,2376538,2376539,2376546,2376548,2376552,2376574,2376579,2376602,2376605,2376614,2376651,2376662,2376666,2376672,2376732,2376750,2376755,2376756,2376758,2376763,2376766,2376769,2376773,2376779,2376811,2376836,2376889,2376890,2376891,2376892,2376921,2376981,2376985,2376990,2376997,2377004,2377010,2377017,2377034,2377046,2377056,2377059,2377060,2377063,2377065,2377067,2377070,2377071,2377075,2377076,2377080,2377081,2377082,2377187,2377188,2377189,2377193,2377200,2377284,2377286,2377287,2377288,2377291,2377297,2377299,2377300,2377302,2377303,2377322,2377370,2377375,2377376,2377379,2377380,2377382,2377386,2377387,2377405,2377411,2377416,2377418,2377425,2379900,2385096,2385097,2385100,2385102,2385112,2385115,2385145,2385172,2385174,2387370,2387618,2387619,2387621,2387622,2387623,2387624,2387627,2387785,2387786,2387814,2387995,2388015,2388023,2388026,2388032,2388036,2388039,2388066,2388067,2388068,2388069,2388070,2388237,2388286,2388288,2389784,2392025,2392846,2392849,2392857,2392862,2392883,2392884,2392939,2393700,2393701,2393703,2393704,2393991,2393997,2393999,2394000,2394002,2394032,2395202,2395208,2395210,2395239,2402408,2402471,2402474,2402490,2402494,2402497,2402500,2402501,2423267,2423335,2423338,2423341,2423342,2423343,2423344,2423345,2423346,2423364,2423366,2423372,2423390,2434251,2434282,2434290,2434291,2434297,2434305,2434307,2434308,2434311,2434316,2434317,2439922,2439996,2440214,2440282,2440285,2440725,2440877,2443005,2443012,2443016,2443023,2443030,2443048,2443054,2443066,2443073,2443079,2443083,2443086,2443089,2444065,2444066,2444068,2444070,2444074,2444075,2444076,2444688,2444694,2444698,2444704,2444708,2444743,2444759,2444763,2444768,2444771,2445040,2445052,2445107,2445110,2445115,2445117,2445123,2448394,2448403,2448412,2448422,2448424,2448425,2448434,2448448,2448460,2448499,2448500,2448501,2448504,2448540,2448550,2448566,2448577,2448578,2448579,2450922,2450932,2450945,2450956,2450958,2450961,2450981,2451114,2452559,2452566,2452576,2452582,2452593,2452595,2452599,2452601,2452609,2452613,2452616,2452644,2452651,2452709,2452760,2452775,2452781,2452784,2452803,2452875,2452880,2452887,2452966,2452979,2453072,2453127,2453146,2453155,2453191,2453202,2453203,2453204,2453206,2453238,2453240,2456370,2456378,2456402,2456407,2456411,2456417,2461720,2571717,2571720,2571801,2577953,2578095,2578512,2578513,2578516,2578522,2578619,2578678,2578799,2578807,2578811,2578813,2578814,2578815,2578817,2578829,2578839,2578841,2578842,2578893,2578898,2578979,2579736,2579779,2579782,2579790,2579798,2579802,2579811,2604246,2604254,2604285,2604299,2604301,2605835,2605854,2606261,2616030,2616077,2616084,2616098,2616099,2616142,2616157,2631489,2631968,2633379,2640964,2641029,2661083,2661084,2661090,2662198,2662206,2662208,2662248,2662250,2662873,2669061,2669087,2669872,2669898,2670123,2670127,2670133,2670137,2671900,2672002,2672108,2672406,2672518,2676488,2676668,2676669,2678571,2680236,2687647,2696535,2696550,2696552,2696566,2696567,2719296,2719366,2719376,2719383,2719387,2719392,2719397,2719413,2719431,2719441,2719455,2719457,2719458,2719459,2719463,2719465,2725269,2725302,2725326,2725327,2725466,2725470,2725553,2730465,2730467,2730468,2730471,2730660,2730718,2730934,2730938,2730940,2730985,2730990,2730991,2730993,2730994,2731605,2732692,2732708,2732740,2741656,2741672,2741676,2741678,2741682,2741683,2741707,2741710,2741712,2741727,2741961,2741965,2742015,2742033,2742038,2742042,2742056,2742063,2742143,2742156,2742204,2742205,2742212,2742214,2742215,2742217,2742286,2742287,2742290,2742293,2742294,2742312,2742317,2742319,2742330,2742331,2742338,2742348,2748399,2748400,2748402,2748405,2748406,2750743,2776065,2776073,2776076,2776079,2776088,2776091,2776102,3018768,3018816,3018817,3018825,3018837,3018845,3018847,3018853,3019168,3522359,3522363,3522430,3522437,3522632,3522645,3522676,3522680,3522681,3522688,3522689,3522690,3522692,3523361,3523381,3523455,3523488,3523510,3523608,3523611,3523613,3523614,3523616,3698041,4004823,4004826,4004828,4004834,4004839,4004938,4004950,4553200,4554078,4554101,4554109,4628164,4628165,4628170,4630369,4637133,4637185,4637371,4639314,4651477,4651486,4651487,4651488,4651491,4651493,4651520,4651522,4651659,4651661,4651694,4651735,4651780,4651877,4651881,4651883,4651885,4651897,4651902,4651912,4651953,4651997,4651998,4652014,4652169,4652192,4652204,4652218,4652239,4652242,4652253,4652256,4652261,4652275,4658479,4658498,4658501,4658508,4658517,4658523,4658585,4662436,4662441,4663214,4668765,4668881,4673124,4673145,4673149,4673164,4673201,4673208,4673211,4673214,4673221,4673229,4678615,4678673,4678688,4678705,4695874,4695877,4695883,4695889,4695968,4708182,4708194,4708229,4713994,4714002,4714012,4714015,4714016,4714068,4737645,4737723,4737815,4737823,4737857,4743036,4767997,4769893,4770017,4791859,4792807,4801479,4807466,4807472,4807495,4807508,4807511,4808272,4808281,4808342,4808469,4817728,4817765,4817782,4817789,4818019,4818051,4818229,4924299,4924302,4924304,4925424,4928000,4992772,5101658,5101671,5101993,5102132,5102133,5102147,5102150,5102153,5102157,5102170,5102172,5102175,5102238,5102353,5102370,5102405,5102412,5102435,5102464,5102596,5104420,5104943,5112026,5298396,5298582,5396924,5408651,5423865,5423873,5430273,5430275,5430327,5430352,5430370,5445733,5445742,5445753,5445850,5445864,5445878,5445903,5445914,5445942,5483952,5483962,5484014,5494777,5509457,5509472,5509495,5509531,5509533,5509547,5509608,5509650,5509651,5509664,5509769,5509772,5509780,5509781,5509864,5509894,5509918,5509993,5509994,5509998,5509999,5510003,5510098,5510106,5510151,5510165,5510278,5510330,5510332,5510334,5510339,5514932,5514954,5514964,5514966,5519061,5521188,5521195,5521199,5521201,5521207,5521211,5521214,5521216,5521221,5521229,5602620,5660597,5665991,5697866,5699210,5699374,5702232,5746645,5767050,5767058,5833648,5833651,5893597,5893606,5893669,5893707,5893721,5893724,5893743,5893772,5893776,5893793,5893809,5894887,5894968,5894969,5908606,5908614,5908627,5908635,5911195,5911208,5911260,5911287,5911307,5911367,5911374,5919126,10204439,10204440,10204449,10204453,10204493,10204500,10204541,10204580,10204582,10204589,10204607,10204609,10297066,10297069,10297088,10297109,10297148,10297321,10297332,10297333,10297339,10297361,10297396,10297423,10297450,10297464,10718166,10718170,10718185,10718188,10886507,10886509,11226405,11226433,11226443,11226447,11226980,11367764,11446002,11446044,11454019,11552972,11646581,11789767,12019705,12019769,12100979,12101003,12101017,12536395,12536402,12536403,12536404,12536411,12536415,12536560,12561810,12624804,12864563,12881906,12881909,12881977,12881980,12881990,12881993,12882021,12882027,12882030,13192062,13192072,13192182,13192188,13192193,13192196,13192203,13255448,13255454,13255455,13255481,13255486,13319302,13319341,13319355,13319363,13432323,13432341,13432354,13432356,13432357,13504266,13504272,13504277,13504292,13504295,13504356,13504439,13504442,13504443,13504452,13504462,13504519,13504527,13504605,13504631,13504635,13504649,13504652,13504657,13504659,13504662,13504687,13628198,13628200,13812059,14096263,14096264,14096273,14096274,14096297,14096298,14096535,14096600,14355349,14403681,14403682,14403687,14993564,14993579,14993582,14993607,14993616,15121354,15121362,15121370,15121390,15419180,15419188,15419189,15419191,15419198,15419200,15512693,15512712,15512778,15512783,15512785,15833679,15833684,15833690,15833691,15833698,15833745,15833756,15833797,15833798,15833800,15833887,16069803,16069871,16069965,16069969,16070038,16070144,16070147,16070232,16070258,16070299,16283219,16437523,16437524,16437525,16437527,16437528,16437529,16437531,16540245,16592960,16592975,16592980,16592982,16592986,16592992,16593051,16593067,16593077,16593083,16593089,16593090,16593166,17014857,17056532,17058756,17097811,17097815,17467526,17621508,17621522,17621529,17621544,17621546,17764865,17769882,17900764,17900774,17900939,18385431,18508046,18543085,18643678,18643713,18643715,18643716,18643737,18643739,18643746,18643747,18643750,18643764,18643855,18643857,18643869,18643898,18643921,18643948,18643959,18643963,18649985,18697349,19181368,19181372,19181375,19181430,19283738,19283744,19283745,19283747,19283749,19283761,19283765,19283807,19283904,19283916,19283942,19283959,19283960,19283963,19283969,19283983,19283986,19283988,19452367,19452408,19452437,19452624,19452629,19452633,19452639,19452643,19452645,19526212,19526216,19526224,19526225,19526268,19526318,19526366,19526368,19526369,19526405,19526446,19526451,19591517,19591556,19591660,19784023,19889498,19889517,91003566,91006068,91006148,91007100,91011869,91011908,91012225,91012457,91012514,91013392,91013733,91013953,91013972,91014232,91015046,91016012,91016521,91016665,91017070,91019512,91019519,91019972,91020763,91021274,91021842,91021859,91022290,91023170,91023253,91023338,91023748,91023758,91023760,91023761,91023762,91023763,91023764,91023765,91023766,91023767,91023878,91023945,91024029,91024090,91024094,91024099,91024100,91024103,91024125,91024165,91024418,91024421,91024422,91024423,91024425,91024426,91024427,91024428,91024429,91024430,91024774,91024824,91024825,91024827,91024828,91024829,91024831,91024833,91024844,91024939,91024947,91024958,91024960,91025127,91025255,91025435,91025519,91025550,91025618,91025637,91025764,91025776,91025804,91025906,91025959,91025988,91026231,91026244,91026301,91026316,91026370,91026373,91026553,91026559,91026667,91026892,91026962,99000001,99000004,99000023,99000025,99000026,99000028,99000037,99000038,5539,12997,22183,38097,163543,826055,1369333,1752650,1758930,1791870,1796652,2031196,2033154,2049628,2166031,2172853,2184618,2184620,2184654,2185119,2187533,2188587,2189134,2255834,2262600,2264157,2366018,2367972,2385140,2387651,2393951,2394017,2443067,2448397,2452588,2453141,2578526,2578715,2604302,2616173,2662223,2683641,2725485,2730929,2742047,2742206,2742308,2776161,3018822,3522683,3523424,3523610,4004877,4004885,4004893,4004903,4673143,4673154,4743044,4756556,5423703,5509804,5510312,5699190,10297359,10297397,15833707,91025950,663,2127,2355,2413,3225,3251,3315,3365,3371,3447,5513,5679,5681,5693,5869,5885,5915,6047,6133,6179,6191,6475,6489,6505,6551,6557,6561,6569,6591,6607,6651,6697,6705,6715,6777,6829,7761,7773,9041,9269,9309,12349,12357,16863,16889,16903,20181,27043,27073,28495,28497,42971,43359,43471,43483,44115,44117,44271,44275,45121,45125,45183,45929,45931,45939,45947,45953,45955,46243,46247,46259,46273,46295,49127,49129,163877,250099,250105,411445,411483,411581,411609,411811,411825,411835,456365,457981,495871,565973,565981,565993,566001,826887,1685836,1685840,1702268,1750384,1750392,2031340,2031418,2031438,2031510,2031512,2036716,2056838,2137418,2137446,2295349,2295353,2295356,2295361,2295368,2295372,2295387,2295403,2388287,2395232,2395233,2395234,2440715,2440873,2452986,2452987,2453000,2731516,2731518,2731530,2731573,2731575,2731602,2731621,4651977,4651985,4651996,4652018,5423830,5483957,5666003,5666012,5676443,5676448,5676484,5692301,5692302,5692303,5692305,5692312,11226619,12118309,12118333,13192068,13192180,15512776,19452386,91024353,91024436,91024437,91024843,91024866,91024867,91024880,91025178)
// 启动用内嵌2580兜底,quality-index拉取校验通过后整体替换(见Store.refreshQualityIndex)
var gatedSetState by mutableStateOf<Set<Int>>(GATED_SET)
var qualityMetaState by mutableStateOf<JSONObject?>(null)
fun isGatedQ(id: Int) = id in gatedSetState
fun isDisputedQ(id: Int) = id in DISPUTED_GRAPHIC || id in gatedSetState
fun isIsolatedQ(id: Int) = id in DISPUTED_GRAPHIC || id in BADQ83 || id in BADQ129 || id in gatedSetState // v138 计分闭合:隔离3172=核对2742+坏题430(BADQ439中9道重叠)
val FIXQ: Map<Int, Pair<Int, String>> = mapOf(
    2047030 to (0 to "肖邦是浪漫主义钢琴音乐代表人物，不是古典主义交响乐代表人物，A项说法错误。本题为选非题，故正确答案为A。海顿被誉为“交响乐之父”，交响乐由大型管弦乐队演奏，锣来自中国，均无误。"),
    11226405 to (1 to "本题考查法律常识。 A项错误，根据《中华人民共和国行政许可法》第五十条第二款规定：“行政机关应当根据被许可人的申请，在该行政许可有效期届满前作出是否准予延续的决定；逾期未作决定的，视为准予延续。”对于被许可人的延续申请，行政机关的决定只有是否准予，暂停许可”不属于行政许可延续的法定处理方式。 B项正确，D项错误，根据《食品经营许可和备案管理办法》第三十四条第三款规定：“申请变更或者延续食品经营许可时，申请人声明经营条件未发生变化、经营项目减项或者未发生变化的，市场监督管理部门可以不进行现场核查，对申请材料齐全、符合法定形式的，当场作出准予变更或者延续食品经营许可决定。”可见，延续申请的审查范围仅限经营条件、经营项目与行政许可直接相关的条件，噪声污染、用电安全隐患并非本案中与食品安全直接相关的条件，行政机关无需将相邻关系因素作为延续申请的考量因素。 C项错误，根据《食品经营许可和备案管理办法》第三十三条规定：“食品经营者申请延续食品经营许可的，应当提交食品经营许可延续申请书，以及与延续食品经营许可事项有关的其他材料。食品经营者取得纸质食品经营许可证正本、副本的，应当同时提交。”行政许可延续与初次许可的法律性质、审查强度、材料要求存在法定差异，二者不能等同。延续申请无需按照初次许可申请要件重新审核。 故正确答案为B。"),
    2006590 to (0 to "题干核心是：知道的承认知道、不知道的承认不知道，这才是智慧。A项“承认自己有所知、有所不知”与之对应。B项只说承认不知，片面；D项只说承认所知，片面；C项讲“不知却说知道是愚笨”，题干未直接给出愚笨的判定（形式逻辑角度C有争议，语义角度倾向A）。故正确答案为A。"),
    2054104 to (2 to "应用科学学研究经济效益、组织管理、心理现象、行为规范、语言符号等。科学伦理学研究科学活动的行为规范，属于应用科学学，C项符合。科学哲学、科学思想史研究科学的性质与发展规律，属理论科学学；科学方法论研究科学的方法，题干把“方法”划入理论科学学。故正确答案为C。"),
    2052210 to (1 to "排序第一级是拼音字母顺序，同音字拼音相同，必然前后相连排在一起，B项为真。A项笔画排序只在同音同调内比较；C项题干未提同笔顺；D项同音同调同笔画数的字起笔笔形可以相同。故正确答案为B。"),
    2056996 to (1 to "题干给出：高血压患者心率大于84次/分时冠心病风险翻倍、大于79次/分时死亡风险增加。由此可推出正常范围内心率较快的高血压患者继发其他疾病风险更高，B项符合。A项血糖血脂无中生有；C项把84次当作才需管理的门槛，79次以上风险已增加，表述不严谨（有争议）；D项无比较依据。故正确答案为B。"),
    2055772 to (0 to "本题考查科技常识，主要考查相对论的相关知识。 A项：正确，爱因斯坦在建立广义相对论时，提出了四个实验，并得到验证，分别是引力红移、光线偏折、水星近日点的进动、雷达回波实验。因此是经过实验验证的理论体系。 B项：错误，狭义相对论两个基本假设之一是在不同惯性参考系中，一切物理定律都是相同的。所以，物理定理和参考系的选择与相对论的基本假设无关。 C项：错误，牛顿运动定律只能处理宏观物体的低速运动问题，对高速移动和微观粒子的运动不适用。所以，微观粒子的高速运动不遵循牛顿运动定律，而遵守相对论规律。 D项：错误，根据相对论的基本理论可知，物体运动时的质量总大于静止时的质量。 故正确答案为A。"),
    2037926 to (3 to "数列无明显规律但起伏较大，优先考虑幂次数列。观察数列各项，并没有发现明显的幂次数，但都在幂次数附近，因此为幂次修正数列，可将原数列各项写成： ； ； ； ， 发现幂次数列的底数和指数都是自然数列，修正项为-1。则数列下一项应为。 故正确答案为D。"),
    49587 to (0 to "文段首句指出近年中国的投资环境发生了根本性变化，外资企业需要在更高成本上与内资企业竞争。之后通过转折指出，“要素和能源资源成本上升”、“优惠政策取消”同时也将带来“经济发展水平和人民生活水平的提高、市场规模的扩大”和“提升国民待遇，挤出低效率企业，给市场公平竞争的机会”。故文段意在说明中国的投资环境在朝良性方向发展，对应A项。 B项，文段中没有论述“生产成本增加”与“外资注重效率”的关系，无中生有，排除； C项，取消外资优惠政策为投资环境变化的一部分，表述片面，排除； D项，文段论述的重点是中国的投资环境，选项偏离文段重点，排除。 故正确答案为A。"),
    2054034 to (1 to "第一空：重金属藏在土壤中不易被发现，用“隐蔽”；“分散/持久/严重”都不能对应“藏”。第二空：污染暴露慢、容易被人们“忽视”，与前文“需要更长时间才会暴露”呼应。故正确答案为B。"),
    2054048 to (1 to "文段说“山洞安全感”演化成“狭窄空间安全感”，两者都是狭窄封闭空间带来的安全感受，B项相符。A项“首先满足”无依据；C项扩大到所有动物；D项把具体演化泛化为“许多行为都源自古人类”，过度推论。故正确答案为B。"),
    2057028 to (1 to "横线与后文“极为细致且有一定深度”相反，指观察不深入、粗略。“走马观花”比喻粗略地观察事物，最贴合“观察生活”的语境；“浅尝辄止”侧重尝试一下就停下，与长期观察的语境不如B贴合（此题B/D有争议，倾向B）。“一蹴而就”指一步成功、“天马行空”指不受拘束，均不合。故正确答案为B。"),
    2055662 to (3 to "④先点明魏晋“工尺牍”与“善书”关系密切，⑥“这种情况”承接④并引史籍为证；①转入魏晋书家辈出，③承接①说许多书家擅长尺牍，②说尺牍因书法而受重视，⑤落到收藏价值。故顺序为④⑥①③②⑤，正确答案为D。（与A项①③④②⑤⑥有争议，倾向D）"),
    2006294 to (3 to "本题问“不能削弱”。A项指出智慧生命稀少且人类对其行为理解有误，动摇推论前提，能削弱；B项目前未发现其他智慧生命，直接削弱“可探测到”，能削弱；C项强调地球条件特殊才演化出高等智慧，说明智慧生命出现条件苛刻，能削弱；D项只是说没有先进地外文明访问地球，没访问不等于不存在、更不等于不可探测，不能削弱。故正确答案为D。（2026-12-23三源仲裁改键：原解析结论+DeepSeek盲解+人工核一致，原答案C更正为D）"),
    2038814 to (1 to "水上交通工具与陆上交通工具按运行环境划分，二者并列；人力交通工具按动力划分，与前两者都交叉（有人力水上工具，也有人力陆上工具）。A项湖北、湖南是并列省份，洞庭湖与二者是地理位置关系，不交叉；B项小说与戏剧是并列文体，中国文学作品与二者都交叉（有中国小说，也有中国戏剧），符合；C项哺乳动物与鸟都包含于恒温动物，是包含不是交叉；D项议会制国家与两党制国家本身交叉，不是并列。故正确答案为B。（2026-12-23原解析串题，已换原创解析，答案不变）"),
    2047024 to (0 to "本题为选非题。A项“天子呼来不上船，自称臣是酒中仙”出自杜甫《饮中八仙歌》，写的是李白，不是张旭，对应不正确，当选；B项“举世皆浊我独清，众人皆醉我独醒”出自屈原《渔父》，对应正确；C项“醉里挑灯看剑，梦回吹角连营”出自辛弃疾《破阵子》，对应正确；D项“对酒当歌，人生几何”出自曹操《短歌行》，对应正确。故正确答案为A。（2026-12-23原解析串题，已换原创解析，答案不变）")
)

data class ModuleInfo(val id: String, val name: String, val count: Int, val chunks: List<String>, val icon: String)
data class WrongItem(val qid: Int, val module: String, val stem: String, val options: List<String>,
                     val answer: Int, val explain: String, val material: String, var wrongCount: Int,
                     val key: String = "", val src: String = "", val lastPicked: Int = -1,
                     val errTag: String = "", val kpId: String = "", val exp: String = "",
                     val seenAnswer: Boolean = false, val subcat: String = "", val updatedAt: Long = 0) // v130 近24h错题
// v38 教学闭环：错因编码 / 复测队列 / 知识点掌握（与网页版/iOS同名同义）
val ERR_DEF = listOf("ERR_CONCEPT" to "概念不清", "ERR_READ" to "审题漏条件",
    "ERR_STEP" to "步骤漏一步", "ERR_CALC" to "计算错", "ERR_TRAP" to "选项陷阱",
    "ERR_TIME" to "时间不够", "ERR_GUESS" to "答太快·疑似")
fun errName(code: String): String = ERR_DEF.firstOrNull { it.first == code }?.second ?: code
fun kpIdForLesson(id: String): String = "kp-" + id.lowercase()
fun kpIdForModule(mod: String): String = "kp-mod-$mod"
fun timeLimitSecs(mod: String): Int {
    val head = mod.substringBefore("/")
    return when {
        head.startsWith("言语") -> 50
        head.startsWith("判断") || head.startsWith("图形") || mod.contains("图形推理") -> 60
        head.startsWith("数量") || head.startsWith("资料") -> 90
        head.startsWith("常识") || head.startsWith("政治") -> 30
        else -> 60
    }
}
fun addDaysStr(n: Int): String {
    val c = Calendar.getInstance(); c.add(Calendar.DAY_OF_MONTH, n); return webDay(c.time)
}
data class ReviewItem(val key: String, val qid: Int, val module: String, val stem: String,
                      val options: List<String>, val answer: Int, val explain: String,
                      val material: String, val step: Int, val next: String,
                      val errTag: String = "", val kpId: String = "", val exp: String = "",
                      val seenAnswer: Boolean = false, val subcat: String = "")
data class FavItem(val key: String, val qid: Int, val module: String, val stem: String,
                   val options: List<String>, val answer: Int, val explain: String,
                   val material: String, val src: String, val note: String, val day: String, val updatedAt: Long = 0)
data class Lesson(val id: String, val mod: String, val title: String, val mins: Int,
                  val intro: List<String>, val method: List<String>, val ex: Question?,
                  val ex2: Question?, val traps: List<String>, val sum: String,
                  val quiz: List<Question>, val data: String)
data class MockHist(val day: String, val id: String, val title: String, val score: Int,
                    val total: Int, val perMod: Map<String, Pair<Int, Int>>,
                    val guessN: Int = 0, val unknownN: Int = 0, val unansweredN: Int = 0,
                    val timeoutN: Int = 0, val itemsJson: String = "")

// 与网页版 qKey 一致：题干+选项+答案的 djb2 指纹（base36），跨端同一道题同一 key
fun qKeyOf(s: String, o: List<String>, a: Int): String {
    val str = s + "\u0001" + o.joinToString("\u0001") + "\u0001" + a
    var h = 5381
    for (c in str) h = ((h shl 5) + h + c.code)
    return "q" + (h.toLong() and 0xFFFFFFFFL).toString(36)
}
fun qKeyOf(q: Question): String = q.origKey.ifEmpty { qKeyOf(q.s, q.o, q.a) }
// 网页版 todayKey 格式：2026-12-4（月日不补零），同步字段 day/checkins 用它
fun webDay(d: Date = Date()): String {
    val c = Calendar.getInstance().apply { time = d }
    return "${c.get(Calendar.YEAR)}-${c.get(Calendar.MONTH) + 1}-${c.get(Calendar.DAY_OF_MONTH)}"
}
data class EssayEntry(val id: String, val title: String, val type: String, val cat: String, val mins: Int, val max: Int)

// v60 每日范文:真题28+官方12逐日交替,北京时间确定性选卡,三端同算法
data class DailyCard(val cardId: String, val essayId: String, val kind: String, val title: String,
    val source: String, val prompt: String, val materialAnchor: String, val thesis: String,
    val subPoints: List<String>, val scoringPoints: List<String>, val normWords: List<String>,
    val modelIdea: String, val task: String, val checklist: List<String>,
    val rubric: List<Triple<String, Int, String>>, val note: String, val short: String = "", val url: String = "")
// 旧缓存兜底:老版本 daily-essays-v1.json 缓存可能没有 url 字段,官方卡按 cardId 补原文链接
// (抄自 data/daily-essays-v1.json OF-01..12;新数据有 url 时以数据为准)
val OFFICIAL_URL_FALLBACK = mapOf(
    "OF-01" to "http://www.gzdis.gov.cn/ttxw/202511/t20251115_88947896.html",
    "OF-02" to "https://www.qstheory.cn/20250914/9669bf3b613745d7a38270f7e3028ebe/c.html",
    "OF-03" to "https://www.suiyangqu.gov.cn/xzjdxxgk/bgmz/fdzdgknr16/xwfb15/content_219463",
    "OF-04" to "http://henan.people.cn/n2/2025/1020/c351638-41384680.html",
    "OF-05" to "https://xfb.cq.gov.cn/zwxx_219/tt/202509/t20250918_15021463.html",
    "OF-06" to "http://www.china.org.cn/2026-03/19/content_118384399.shtml",
    "OF-07" to "http://www.china.org.cn/2026-03/19/content_118384399.shtml",
    "OF-08" to "https://fgw.jiyuan.gov.cn/yz_ztzl/t996509.html",
    "OF-09" to "https://fgw.jiyuan.gov.cn/yz_ztzl/t996509.html",
    "OF-10" to "https://jsjxy.hist.edu.cn/info/10482/88428.htm",
    "OF-11" to "http://www.gzdis.gov.cn/ttxw/202511/t20251115_88947896.html",
    "OF-12" to "http://henan.people.cn/n2/2025/1020/c351638-41384680.html"
)
fun parseDailyCards(text: String): List<DailyCard> {
    val arr = JSONObject(text).optJSONArray("cards") ?: return emptyList()
    fun strs(o: JSONObject, k: String): List<String> {
        val a = o.optJSONArray(k) ?: return emptyList()
        return (0 until a.length()).map { a.optString(it) }
    }
    return (0 until arr.length()).mapNotNull { i ->
        val o = arr.optJSONObject(i) ?: return@mapNotNull null
        val rub = o.optJSONArray("selfRubric")
        DailyCard(o.optString("cardId"), o.optString("essayId"), o.optString("kind", "true"),
            o.optString("title"), o.optString("source"), o.optString("prompt"),
            o.optString("materialAnchor"), o.optString("thesis"), strs(o, "subPoints"),
            strs(o, "scoringPoints"), strs(o, "normWords"), o.optString("modelIdea"),
            o.optString("task"), strs(o, "checklist"),
            if (rub == null) emptyList() else (0 until rub.length()).map { j ->
                val r = rub.optJSONObject(j) ?: JSONObject()
                Triple(r.optString("name"), r.optInt("max"), r.optString("desc")) },
            o.optString("note"), o.optString("short"),
            o.optString("url").ifEmpty { OFFICIAL_URL_FALLBACK[o.optString("cardId")] ?: "" })
    }
}
fun beijingDay(offset: Int = 0): Pair<Int, String> {
    val c = Calendar.getInstance(java.util.TimeZone.getTimeZone("Asia/Shanghai"))
    c.add(Calendar.DAY_OF_YEAR, offset)
    val y = c.get(Calendar.YEAR); val m = c.get(Calendar.MONTH) + 1; val d = c.get(Calendar.DAY_OF_MONTH)
    val yy = if (m <= 2) y - 1 else y
    val era = (if (yy >= 0) yy else yy - 399) / 400
    val yoe = yy - era * 400
    val mp = (m + 9) % 12
    val doy = (153 * mp + 2) / 5 + d - 1
    val doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
    val days = era * 146097 + doe - 719468
    return days to "%04d-%02d-%02d".format(y, m, d)
}
fun dailyEssayPick(cards: List<DailyCard>, days: Int): DailyCard? {
    val trues = cards.filter { it.kind != "official" }
    val offs = cards.filter { it.kind == "official" }
    if (days % 2 == 0 || offs.isEmpty()) {
        if (trues.isEmpty()) return null
        return trues[((days / 2) * 11 + 5) % trues.size]
    }
    return offs[(((days - 1) / 2) * 5 + 1) % offs.size]
}

val MODULES = listOf(
    ModuleInfo("verbal", "言语理解", 11196, listOf("verbal-01.json","verbal-02.json","verbal-03.json","verbal-04.json","verbal-05.json"), "言"),
    ModuleInfo("logic", "判断推理", 14862, listOf("logic-01.json","logic-02.json","logic-03.json","logic-04.json","logic-05.json","logic-06.json"), "判"),
    ModuleInfo("math", "数量关系", 4014, listOf("math-01.json","math-02.json"), "数"),
    ModuleInfo("data", "资料分析", 3673, listOf("data-01.json","data-02.json","data-03.json"), "资"),
    ModuleInfo("common", "常识判断", 3322, listOf("common-01.json","common-02.json"), "常"),
    ModuleInfo("graphic", "图形推理", 1879, listOf("graphic-01.json"), "图")
)

// 行测分类：大类下小类（主库实数,子类和=大类,合计38946;题包题按占比摊入小类）
data class FenbiSub(val name: String, val count: Int)
data class FenbiCat(val id: String, val name: String, val icon: String, val count: Int, val subs: List<FenbiSub>)
val FENBI_CATS = listOf(
    FenbiCat("politics", "政治理论", "政", 852, listOf(FenbiSub("马克思主义", 102), FenbiSub("新思想", 365), FenbiSub("时事政治", 169), FenbiSub("毛中特", 47), FenbiSub("其他政治", 169))),
    FenbiCat("common", "常识判断", "常", 2470, listOf(FenbiSub("法律常识", 750), FenbiSub("科技常识", 360), FenbiSub("人文常识", 582), FenbiSub("地理国情", 154), FenbiSub("经济常识", 150), FenbiSub("其他", 474))),
    FenbiCat("verbal", "言语理解与表达", "言", 11196, listOf(FenbiSub("逻辑填空", 4295), FenbiSub("片段阅读", 4841), FenbiSub("语句表达", 1458), FenbiSub("细节判断", 272), FenbiSub("其他", 330))),
    FenbiCat("math", "数量关系", "数", 4014, listOf(FenbiSub("方程与经济利润", 628), FenbiSub("行程与工程", 300), FenbiSub("排列组合与概率", 226), FenbiSub("几何", 478), FenbiSub("数列", 354), FenbiSub("浓度与年龄", 199), FenbiSub("最值与统筹", 50), FenbiSub("其他", 1779))),
    FenbiCat("logic", "判断推理", "判", 16741, listOf(FenbiSub("图形推理", 1890), FenbiSub("定义判断", 3975), FenbiSub("类比推理", 1519), FenbiSub("逻辑判断", 2251), FenbiSub("分析推理", 812), FenbiSub("真假推理", 79), FenbiSub("其他", 6215))),
    FenbiCat("data", "资料分析", "资", 3673, listOf(FenbiSub("增长", 1267), FenbiSub("比重与平均数", 1820), FenbiSub("倍数", 135), FenbiSub("综合分析", 451))),
)

// v134 题包题摊入小类:按小类主库占比最大余数法分配,保证小类和=大类(含题包),总数不变
fun fenbiSubCounts(cat: FenbiCat, pool: Int): List<Int> {
    if (pool <= 0 || cat.count <= 0) return cat.subs.map { it.count }
    val raw = cat.subs.map { pool.toDouble() * it.count / cat.count }
    val base = raw.map { it.toInt() }.toMutableList()
    var rest = pool - base.sum()
    val order = raw.indices.sortedByDescending { raw[it] - base[it] }
    var i = 0
    while (rest > 0 && order.isNotEmpty()) { base[order[i % order.size]] += 1; rest--; i++ }
    return cat.subs.mapIndexed { j, s -> s.count + base[j] }
}
// v143 JSONObject浅拷贝(顶层新对象触发重组,嵌套共享)
fun shallowJsonCopy(o: JSONObject): JSONObject = try {
    JSONObject(o, o.keys().asSequence().toList().toTypedArray())
} catch (e: Exception) { o }
fun todayStr(): String {
    val c = Calendar.getInstance()
    return "%04d-%02d-%02d".format(c.get(Calendar.YEAR), c.get(Calendar.MONTH) + 1, c.get(Calendar.DAY_OF_MONTH))
}
class Store(ctx: Context) {
    private val appCtx = ctx.applicationContext
    private val prefs = ctx.getSharedPreferences("kaogong-native", Context.MODE_PRIVATE)
    fun syncCode(): String { var c=prefs.getString("syncCode","")?:""; if(c.isEmpty()){val preset="__KG_SYNC_CODE__"; c=if(preset.startsWith("__")) "KG-"+java.util.UUID.randomUUID().toString().take(6).uppercase() else preset; prefs.edit().putString("syncCode",c).apply()}; return c } // 私人包构建时注入预置同步码(CI Secret),公开源码只有占位符
    // v148四台隔离:非共行行id追加本机持久化writerId,两台安卓各一行不互通;
    // 共行才kaogong-shared-互通。旧平台行不迁移不合并(防把另一台进度带进来),
    // 换行后首次同步是本机新行。isoRowId(题包行)不动。
    fun syncShared(): Boolean = prefs.getBoolean("sync-shared", false) // 默认每台分开,显式勾选共行才互通
    fun syncRowId(): String = if (syncShared()) "kaogong-shared-" + syncCode()
        else "kaogong-android-" + writerId() + "-" + syncCode()
    fun setSyncCode(code: String, shared: Boolean): Boolean {
        val v = code.trim().uppercase()
        if (!v.matches(Regex("[A-Z0-9-]{4,32}"))) return false
        prefs.edit().putString("syncCode", v).putBoolean("sync-shared", shared)
            .remove("sync-last-at").putString("sync-last-hash", "").apply()
        lastSyncAt = null; lastHash = ""; localRevision = 0
        // v148:保存同步设置不再无条件syncNow(自动关时保存不拉云端);
        // 自动同步开着才同步,手动走「立即同步」。题包拉取与进度无关照常。
        if (syncAutoEnabled) syncNow()
        pullIsoPack(force = true); return true
    }
    fun refreshBankCache(): Int {
        var n = 0
        try { cacheDir.listFiles()?.forEach { if (it.isFile) { it.delete(); n++ } } } catch (e: Exception) { }
        memCache.clear(); memCacheAt.clear(); fenbiCache = null
        synchronized(chunkCache) { chunkCache.clear() }
        prefetch(force = true); return n
    }
    private val dir = File(ctx.filesDir, "kaogong-native").apply { mkdirs() }
    val cacheDir = File(dir, "cache").apply { mkdirs() }
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    // v143 按键卡顿根因之一:旧版点选项在主线程同步全量序列化+写盘+拷.bak,
    // 一次作答连写 v91-state/kp-stats/wrong/review/err-tags 多个整文件,水波纹都跑不动。
    // 现改为:序列化与落盘全移IO后台,同文件150ms内合并只写最新一份;
    // readFileOrNull 先读待写队列(读己之写),onPause 时 flushWrites 兜底落盘。
    private val pendingWrites = java.util.concurrent.ConcurrentHashMap<String, () -> String>()
    private val writeMutex = Mutex()
    private val govLock = Any() // v91账本序列化与作答改账互斥,防后台toString撞主线程put
    // v143 JSONObject浅拷贝:新顶层对象触发Compose重组,嵌套引用共享,不整份toString+parse
    private fun shallowCopy(o: JSONObject): JSONObject = try {
        JSONObject(o, o.keys().asSequence().toList().toTypedArray())
    } catch (e: Exception) { o }
    private suspend fun drainWrites() {
        writeMutex.withLock {
            while (true) {
                val batch = pendingWrites.entries.toList()
                if (batch.isEmpty()) break
                for ((name, build) in batch) {
                    if (pendingWrites[name] === build) pendingWrites.remove(name)
                    try { writeFileNow(name, build()) }
                    catch (e: Exception) {
                        writeError = "本地保存失败（$name）：${e.message ?: "存储异常"}，请勿清理数据后重试"
                    }
                }
            }
        }
    }
    private fun queueWrite(name: String, build: () -> String) {
        pendingWrites[name] = build
        scope.launch(Dispatchers.IO) { delay(150); drainWrites() }
    }
    fun flushWrites() { scope.launch(Dispatchers.IO) { drainWrites() } }
    // 性能：小索引内存缓存 + 分类索引只解析一次 + 题库分片 LRU（最多3个分片）
    private val memCache = java.util.concurrent.ConcurrentHashMap<String, String>()
    private val memCacheAt = java.util.concurrent.ConcurrentHashMap<String, Long>()
    private val staleRefreshAt = java.util.concurrent.ConcurrentHashMap<String, Long>() // v141 过期缓存后台刷新节流
    private val cacheMetaLock = Any()
    @Volatile private var fenbiCache: Map<String, Map<String, List<Int>>>? = null
    private val fenbiMutex = Mutex()
    private val chunkCache = object : LinkedHashMap<String, List<Question>>(8, 0.75f, true) {
        override fun removeEldestEntry(e: MutableMap.MutableEntry<String, List<Question>>) = size > 3
    }

    var doneCount by mutableIntStateOf(prefs.getInt("done", 0))
    var rightCount by mutableIntStateOf(prefs.getInt("right", 0))
    var checkins by mutableStateOf(prefs.getStringSet("checkins", emptySet())?.toSet() ?: emptySet())
    var wrong by mutableStateOf(loadWrong())
    var errTags by mutableStateOf(loadIntMap("err-tags.json"))
    var reviewQueue by mutableStateOf(loadReview())
    var kpStats by mutableStateOf(loadKpStats())
    var favs by mutableStateOf(loadFavs())
    var favDeleted: MutableMap<String, Long> = loadDeleted("fav-deleted.json")
    var wrongDeleted: MutableMap<String, Long> = loadDeleted("wrong-deleted.json")
    var reviewDeleted: MutableMap<String, Long> = loadDeleted("review-deleted.json")
    // P0墓碑因果:重新加入标记(与墓碑并存比序,不再删墓碑,否则云端旧墓碑合并回来反杀)
    var favRejoined: MutableMap<String, Long> = loadDeleted("fav-rejoined.json")
    var wrongRejoined: MutableMap<String, Long> = loadDeleted("wrong-rejoined.json")
    var reviewRejoined: MutableMap<String, Long> = loadDeleted("review-rejoined.json")
    private var tombMeta: JSONObject = try {
        JSONObject(readFileOrNull("tomb-meta.json") ?: "{}")
    } catch (e: Exception) { JSONObject() }
    // v91治理/v92二稿状态机本地态(同步字段同名):账本/kp聚合/诊断/冲突/coach去重/二稿记录
    // v140: v91-state.json 只读文件解析一次(旧版每个字段各读各解析一遍,共8遍,全在主线程)
    private val govRootCache: JSONObject by lazy { loadGovRoot() }
    var attemptEvents by mutableStateOf(loadGovArray("attemptEvents"))
    var kpState by mutableStateOf(loadGovObj("kpState"))
    var coachIngested by mutableStateOf(loadGovObj("coachIngested"))
    var qualityAudit by mutableStateOf(loadGovObj("qualityAudit"))
    var mockDiag by mutableStateOf(loadGovObjOrNull("mockDiag"))
    var syncConflicts by mutableStateOf(loadGovArray("syncConflicts"))
    var essayDraftRecs by mutableStateOf(loadEssayDraftRecs())
    // 申论二稿召回(与网页/iOS essayDue 同键同义):[{id,title,step,due,weakTags,draftState,updatedAt}]
    // step 统一推进:一稿批改 step0 due+1;二稿批改未达70% step+1 due按1/3/7/14;二稿批改>=70%销项
    var essayDue by mutableStateOf(loadEssayDue())
    var localRevision: Int = prefs.getInt("sync-revision", 0)
    // 课程：lessonPassed=历史已过关集合（兼容旧进度/云同步 passed，不清零）；
    // lessonBest=id->历史最高分。反复学另记本轮：lessonRound=当前轮次，
    // roundPassed=本轮已过关，roundBest=本轮随堂测最高分（算本轮掌握度）。
    var lessonPassed by mutableStateOf(loadStringSet("lessonPassed"))
    var lessonBest by mutableStateOf(loadBest())
    var lessonRound by mutableIntStateOf(prefs.getInt("lesson-round", 1).coerceAtLeast(1))
    var roundPassed by mutableStateOf(loadRoundPassed())
    var roundBest by mutableStateOf(loadRoundBest())
    val roundPassedCount: Int get() = (1..66).count { "L$it" in roundPassed }
    val roundComplete: Boolean get() = (1..66).count { val id = "L$it"; id !in ELECTIVE_LESSONS && id in roundPassed } >= 48 // v134 必修48全过关算一轮完成,选修不挡
    // 本轮掌握度：必修48课本轮随堂测最高分占比的平均（没测过的课按 0），0-100
    val roundMastery: Int get() {
        var sum = 0.0
        for (i in 1..66) {
            if ("L$i" in ELECTIVE_LESSONS) continue // v134 只算必修48
            val b = roundBest["L$i"]
            if (b != null && b.second > 0) sum += (b.first.toDouble() / b.second).coerceIn(0.0, 1.0)
        }
        return (sum / 48.0 * 100).toInt()
    }
    // 旧进度迁移：首次升级把历史已过关算作第 1 轮本轮进度、历史最高分算本轮最高分；
    // 之后以 lesson-round-passed 是否存在为准，开新轮清空不会被旧进度回填。
    private fun loadRoundPassed(): Set<String> {
        if (prefs.contains("lesson-round-passed"))
            return loadStringSet("lesson-round-passed").filter { it.matches(LESSON_ID_RE) }.toSet()
        val migrated = lessonPassed.filter { it.matches(LESSON_ID_RE) }.toSet()
        prefs.edit().putStringSet("lesson-round-passed", migrated)
            .putInt("lesson-round", 1).apply()
        return migrated
    }
    private fun loadRoundBest(): Map<String, Pair<Int, Int>> {
        if (!prefs.contains("lesson-round-best")) {
            // 与 loadRoundPassed 同批迁移：历史最高分作为第 1 轮本轮最高分
            prefs.edit().putString("lesson-round-best",
                prefs.getString("lessonBest", "{}") ?: "{}").apply()
        }
        return try {
            val o = JSONObject(prefs.getString("lesson-round-best", "{}") ?: "{}")
            o.keys().asSequence().associateWith { k ->
                val v = o.optJSONObject(k); (v?.optInt("score") ?: 0) to (v?.optInt("total") ?: 0)
            }
        } catch (e: Exception) { emptyMap() }
    }
    private fun saveRound() {
        val o = JSONObject()
        roundBest.forEach { (k, v) -> o.put(k, JSONObject().put("score", v.first).put("total", v.second)) }
        prefs.edit().putInt("lesson-round", lessonRound)
            .putStringSet("lesson-round-passed", roundPassed)
            .putString("lesson-round-best", o.toString()).apply()
    }
    // 学完一键新轮：只清本轮进度，历史过关/最高分/错题/复测/模考/申论全部保留
    fun startNewRound(): Boolean {
        if (!roundComplete) return false
        lessonRound += 1
        roundPassed = emptySet()
        roundBest = emptyMap()
        saveRound(); markDirty()
        return true
    }
    // 申论草稿/批改：id->文本 / id->批改JSON字符串
    var essayDrafts by mutableStateOf(loadStringMap("essay-drafts.json"))
    var aiGrades by mutableStateOf(loadStringMap("ai-grades.json"))
    var essayWeak by mutableStateOf(loadStringMap("essay-weak.json"))
    // GPT教学五项状态独立存 teach5.json：{v,updatedAt,socratic:{课id:{...}},
    // variant:{错题key:{...}},dailyVerify:{日期:{...}},essayFollow:{申论id:{...}}}
    // 旧版无此文件=空对象；未知字段/分区原样保留，云同步按分区条目 updatedAt 合并。
    var teach5 by mutableStateOf(loadTeach5())
    private fun loadTeach5(): JSONObject = try {
        JSONObject(readFileOrNull("teach5.json") ?: "{}")
    } catch (e: Exception) { JSONObject() }
    private fun loadGovRoot(): JSONObject = try {
        JSONObject(readFileOrNull("v91-state.json") ?: "{}")
    } catch (e: Exception) { JSONObject() }
    private fun loadGovArray(k: String): JSONArray = govRootCache.optJSONArray(k) ?: JSONArray()
    private fun loadGovObj(k: String): JSONObject = govRootCache.optJSONObject(k) ?: JSONObject()
    private fun loadGovObjOrNull(k: String): JSONObject? = govRootCache.optJSONObject(k)
    // Schema迁移:二稿记录旧名essayDrafts(对象值)/新名essayDraftRecs双读,本机草稿文本仍essays
    private fun loadEssayDraftRecs(): JSONObject {
        val root = govRootCache
        root.optJSONObject("essayDraftRecs")?.let { if (it.length() > 0) return it }
        val legacy = root.optJSONObject("essayDrafts")
        if (legacy != null) {
            val out = JSONObject()
            legacy.keys().forEach { k ->
                legacy.optJSONObject(k)?.let { out.put(k, it) }
            }
            if (out.length() > 0) return out
        }
        return root.optJSONObject("essayDraftRecs") ?: JSONObject()
    }
    private fun loadEssayDue(): JSONArray =
        govRootCache.optJSONArray("essayDue") ?: JSONArray()
    fun saveGov() {
        // v143 捕获引用后IO序列化;attemptEvents可达2000条,旧版每次作答主线程整份toString
        val ae = attemptEvents; val ks = kpState; val ci = coachIngested
        val qa = qualityAudit; val sc = syncConflicts; val ed = essayDraftRecs
        val due = essayDue; val md = mockDiag
        queueWrite("v91-state.json") {
            synchronized(govLock) {
                val o = JSONObject().put("attemptEvents", ae).put("kpState", ks)
                    .put("coachIngested", ci).put("qualityAudit", qa)
                    .put("syncConflicts", sc).put("essayDraftRecs", ed)
                    .put("essayDrafts", ed).put("essayDue", due).put("schemaVersion", 6)
                    .put("fsrsMode", "shadow")
                if (md != null) o.put("mockDiag", md)
                o.toString()
            }
        }
    }
    // v91事件账本+掌握去污染:蒙对/不会/看过答案/提示/回退/超时/暂缓不计掌握;FSRS影子只记录
    fun recordAttemptEvent(q: Question, kp: String, correct: Boolean, picked: Int,
                           confidence: String = "", seenAnswer: Boolean = false,
                           hint: Boolean = false, fallback: Boolean = false,
                           secs: Int = -1, stage: String = "quiz", errTag: String = "",
                           confReason: String = "", hintLevel: Int = 0): Boolean =
        synchronized(govLock) { // v143 与saveGov后台序列化互斥
            recordAttemptEventLocked(q, kp, correct, picked, confidence, seenAnswer,
                hint, fallback, secs, stage, errTag, confReason, hintLevel)
        }
    private fun recordAttemptEventLocked(q: Question, kp: String, correct: Boolean, picked: Int,
                           confidence: String = "", seenAnswer: Boolean = false,
                           hint: Boolean = false, fallback: Boolean = false,
                           secs: Int = -1, stage: String = "quiz", errTag: String = "",
                           confReason: String = "", hintLevel: Int = 0): Boolean {
        val gated = isIsolatedQ(q.id)
        val unseen = (0 until attemptEvents.length()).none {
            val e = attemptEvents.optJSONObject(it)
            e != null && ((q.id != 0 && e.optInt("qid") == q.id) || e.optString("qkey") == qKeyOf(q))
        }
        val timeout = correct && secs > 0 && secs > timeLimitSecs(q.mod)
        val eligible = correct && confidence != "guess" && confidence != "unknown" &&
            confidence != "蒙的" && confidence != "不会" && !seenAnswer && !q.seenAnswer &&
            !hint && !fallback && !q.fallback && !timeout && !gated
        val ev = JSONObject().put("id", "ev" + System.currentTimeMillis().toString(36) +
            java.util.UUID.randomUUID().toString().take(6)).put("ts", System.currentTimeMillis())
            .put("day", webDay()).put("qid", if (q.id == 0) JSONObject.NULL else q.id)
            .put("qkey", qKeyOf(q)).put("kpId", kp).put("stage", stage).put("picked", picked)
            .put("correct", correct).put("confidence", confidence.ifEmpty { JSONObject.NULL })
            .put("hint", hint).put("seenAnswer", seenAnswer || q.seenAnswer)
            .put("unseen", unseen).put("fallback", fallback || q.fallback)
            .put("timeout", timeout).put("gated", gated).put("mastery", eligible)
            .put("secs", if (secs < 0) JSONObject.NULL else secs)
            .put("errTag", errTag.ifEmpty { JSONObject.NULL }).put("legacy", false)
            .put("confReason", confReason.ifEmpty { JSONObject.NULL })
            .put("hintLevel", hintLevel)
        val arr = JSONArray(); val from = maxOf(0, attemptEvents.length() - 1999)
        for (i in from until attemptEvents.length()) arr.put(attemptEvents.opt(i))
        arr.put(ev); attemptEvents = arr
        val ks = kpState.optJSONObject(kp) ?: JSONObject().put("kpId", kp)
            .put("indAttempts", 0).put("indCorrect", 0).put("streak", 0)
            .put("errDist", JSONObject()).put("mastery", 0)
        if (unseen && !gated) {
            ks.put("indAttempts", ks.optInt("indAttempts") + 1)
            if (eligible) ks.put("indCorrect", ks.optInt("indCorrect") + 1)
        }
        ks.put("streak", if (eligible) ks.optInt("streak") + 1 else 0)
        ks.put("lastStudy", webDay()); ks.put("updatedAt", System.currentTimeMillis())
        val ia = ks.optInt("indAttempts")
        ks.put("mastery", if (ia > 0) Math.round(ks.optInt("indCorrect") * 100.0 / ia).toInt() else 0)
        if (errTag.isNotEmpty()) {
            val ed = ks.optJSONObject("errDist") ?: JSONObject()
            ed.put(errTag, ed.optInt(errTag) + 1); ks.put("errDist", ed)
        }
        // FSRS影子字段:只记录s/d/reps/lapses,不改1/3/7/14到期日
        val fs = ks.optJSONObject("fsrs") ?: JSONObject().put("s", 1).put("d", 5)
            .put("reps", 0).put("lapses", 0).put("state", "shadow")
        fs.put("reps", fs.optInt("reps") + 1)
        if (!eligible) fs.put("lapses", fs.optInt("lapses") + 1)
        fs.put("last", webDay()); fs.put("due", JSONObject.NULL); fs.put("state", "shadow")
        ks.put("fsrs", fs); kpState.put(kp, ks)
        kpState = shallowCopy(kpState) // v143 浅拷贝触发重组,不再整份序列化+解析
        saveGov()
        return eligible
    }
    // v91 coach回写去重:causes/notes增量摄入;安卓errTags已由pickErr直记,只登记计数防重复
    fun coachWriteback() {
        val coach = teach5.optJSONObject("coach") ?: return
        var changed = false
        coach.keys().forEach { lid ->
            val r = coach.optJSONObject(lid) ?: return@forEach
            val ing = coachIngested.optJSONObject(lid) ?: JSONObject()
            val causes = r.optJSONArray("causes"); val notes = r.optJSONArray("notes")
            val errObj = r.optJSONObject("errTags")
            val codeMap = mapOf("概念不清" to "ERR_CONCEPT", "审题漏条件" to "ERR_READ",
                "步骤漏一步" to "ERR_STEP", "计算错" to "ERR_CALC", "选项陷阱" to "ERR_TRAP",
                "时间不够" to "ERR_TIME", "蒙的/没思路" to "ERR_GUESS")
            if (causes != null) {
                var i = ing.optInt("causes")
                while (i < causes.length()) {
                    val code = codeMap[causes.optJSONObject(i)?.optString("cause") ?: ""]
                    if (code != null) {
                        errTags = errTags + (code to ((errTags[code] ?: 0) + 1)); changed = true
                    }
                    i++
                }
                ing.put("causes", causes.length())
            }
            if (notes != null) ing.put("notes", notes.length())
            if (errObj != null) ing.put("errTags", errObj.length())
            coachIngested.put(lid, ing)
        }
        if (changed) writeFile("err-tags.json", JSONObject(errTags as Map<*, *>).toString())
        coachIngested = try { JSONObject(coachIngested.toString()) } catch (e: Exception) { coachIngested }
        saveGov()
    }
    private fun mergeTeach5(a: JSONObject?, b: JSONObject?): JSONObject {
        val out = try { JSONObject((a ?: JSONObject()).toString()) } catch (e: Exception) { JSONObject() }
        val bb = b ?: return out
        bb.keys().forEach { sec ->
            val bSec = bb.optJSONObject(sec)
            if (bSec == null) { if (!out.has(sec)) out.put(sec, bb.opt(sec)); return@forEach }
            val oSec = out.optJSONObject(sec) ?: JSONObject().also { out.put(sec, it) }
            bSec.keys().forEach { k ->
                val bv = bSec.optJSONObject(k); val ov = oSec.optJSONObject(k)
                if (bv == null) { if (!oSec.has(k)) oSec.put(k, bSec.opt(k)) }
                else if (ov == null || bv.optLong("updatedAt") >= ov.optLong("updatedAt"))
                    oSec.put(k, try { JSONObject(bv.toString()) } catch (e: Exception) { bv })
            }
        }
        out.put("v", 1)
        out.put("updatedAt", maxOf(a?.optLong("updatedAt") ?: 0L, bb.optLong("updatedAt")))
        return out
    }
    fun saveTeach5() {
        teach5.put("v", 1); teach5.put("updatedAt", System.currentTimeMillis())
        val snapshot = teach5
        queueWrite("teach5.json") { synchronized(govLock) { snapshot.toString() } }
        teach5 = shallowCopy(teach5)
        markDirty()
    }
    fun teach5Obj(section: String, key: String): JSONObject? =
        teach5.optJSONObject(section)?.optJSONObject(key)
    fun putTeach5(section: String, key: String, obj: JSONObject): JSONObject {
        val sec = teach5.optJSONObject(section) ?: JSONObject().also { teach5.put(section, it) }
        obj.put("updatedAt", System.currentTimeMillis())
        sec.put(key, obj); saveTeach5(); return obj
    }
    // 变式/每日验收交卷回写：attempts 累计，done=已交卷，pass=达线（不覆盖苏格拉底等其他分区）
    fun recordTeach5Result(section: String, key: String, score: Int, total: Int, passLine: Int) {
        val o = teach5Obj(section, key)?.let {
            try { JSONObject(it.toString()) } catch (e: Exception) { JSONObject() }
        } ?: JSONObject()
        o.put("attempts", o.optInt("attempts") + 1)
        o.put("lastScore", score); o.put("lastTotal", total)
        o.put("lastDay", todayStr()); o.put("done", true)
        o.put("pass", total > 0 && score >= passLine)
        putTeach5(section, key, o)
    }
    // v60 每日范文:{YYYY-MM-DD:{cardId,seen,imitated,chars,checks,rubric,text,updatedAt}}
    var dailyEssay by mutableStateOf(loadDailyEssay())
    var dailyEssayOpen by mutableStateOf(false)
    private fun loadDailyEssay(): JSONObject = try {
        JSONObject(readFileOrNull("daily-essay.json") ?: "{}")
    } catch (e: Exception) { JSONObject() }
    fun saveDailyEssay() {
        val snapshot = dailyEssay
        queueWrite("daily-essay.json") { synchronized(govLock) { snapshot.toString() } }
        dailyEssay = shallowCopy(dailyEssay)
        markDirty()
    }
    var essayDraftAt: MutableMap<String, Long> = loadDeleted("essay-draft-at.json")
    var writeError by mutableStateOf("")
    var mockHistory by mutableStateOf(loadMockHistory())
    var mockProgressJson by mutableStateOf(readFileOrNull("mock-progress.json"))
    var fullReviewJson by mutableStateOf(readFileOrNull("full-review.json"))
    // 时政刷题：history=[{day,score,total,mode}]，wrongs=[题目下标]
    var szHistory by mutableStateOf(loadSzHistory())
    var szWrongs by mutableStateOf(loadIntList("sz-wrongs"))
    // key 只存本机（不进同步 state）
    var deepseekKey by mutableStateOf(loadDeepseekKey())
    var supabaseKey by mutableStateOf((prefs.getString("supabase-anon-key", "") ?: "").ifEmpty {
        SUPABASE_ANON_KEY_INJECTED.trim().takeUnless { it.startsWith("__SUPABASE") } ?: ""
    })
    var syncStatus by mutableStateOf(if (supabaseKey.isEmpty()) "未配置" else "未同步")
    var syncNote by mutableStateOf("")
    // v147 用户定:一端一进度,自动同步默认关、启动不自动跑;手动「立即同步」
    // 照常可用,想自动同步在设置里打开(打开后才恢复启动拉取+变更防抖推送)。
    var syncAutoEnabled by mutableStateOf(prefs.getBoolean("sync-auto", false))
    fun updateSyncAutoEnabled(on: Boolean) {
        syncAutoEnabled = on
        prefs.edit().putBoolean("sync-auto", on).apply()
        syncNote = if (on) "自动同步已打开" else "自动同步已关闭，仅本机进度（手动同步仍可用）"
        if (on) syncNow()
    }
    // 题包本机状态(设置页小字):题数/版本/人话状态;明文只存本机,云端只存密文
    // v147:启动只读 sidecar 计数(小文件),绝不在 Store 初始化整包解析;
    // sidecar 缺失时计数先为 0,串行启动队列后台刷新时解析一次并补写 sidecar。
    private val isoInit = readIsoSidecarSummary(appCtx)
    // v140: 题包摘要按文件(长度+修改时间)缓存,同文件不再整包解析数题
    private var isoSummaryKey: Pair<Long, Long>? =
        File(appCtx.filesDir, "kg-isolation-pack.json").let {
            if (it.exists()) it.length() to it.lastModified() else 0L to 0L }
    private var isoSummaryCache: Pair<Int, Int>? = isoInit
    var isoCount by mutableIntStateOf(isoInit.first)
    var isoVersion by mutableIntStateOf(isoInit.second)
    var isoStatus by mutableStateOf(if (isoInit.first > 0)
        "已导入 ${isoInit.first} 题（v${isoInit.second}）· 题面只存本机，云端只存密文"
        else "题包正在自动加载…")
    private val isoBusy = java.util.concurrent.atomic.AtomicBoolean(false)
    @Volatile private var lastIsoPullAt: Long = 0L // v140 题包拉取节流,回首页不反复全量检查
    private val prefetchStarted = java.util.concurrent.atomic.AtomicBoolean(false)
    private var isoBundleCheckedForVersion = -1 // v126:已比过随包bundle的本机版本,同版不重复读文件
    var doneVersion by mutableIntStateOf(0)
    private val syncBusy = java.util.concurrent.atomic.AtomicBoolean(false)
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
    fun accText(done: Int, right: Int): String = if (done > 0) " · 已做正确率 ${(right * 100 / done).coerceIn(0, 100)}%" else " · 已做正确率 —"
    // v124 计数同口径:已做计数器只存本机不进同步,错题却跨端并集合并,
    // 旧口径会出现错题>已做。展示统一派生:错题按题号去重(含题包/一条线
    // 本地错题),已做取三者最大值,正确率分母用同一派生值,为0显示「—」。
    // 497道质检暂缓题不进错题/事件账本计分,天然不计入。
    // v137 样板15屏已删:旧样板错题不再计入展示,免无入口死计数(数据保留不动)
    // v140: 计数按列表引用缓存(列表只替换不原地改),重组不再全量去重/扫账本
    private var wrongUniqueCacheFor: List<WrongItem>? = null
    private var wrongUniqueCacheVal: Int = 0
    private var attemptUniqueCacheFor: JSONArray? = null
    private var attemptUniqueCacheVal: Int = 0
    val wrongUniqueCount: Int get() {
        val w = wrong
        if (wrongUniqueCacheFor !== w) {
            wrongUniqueCacheVal = w.map { if (it.qid != 0) "q" + it.qid
                    else it.key.ifEmpty { qKeyOf(it.stem, it.options, it.answer) } }
                .distinct().size
            wrongUniqueCacheFor = w
        }
        return wrongUniqueCacheVal + isoWrongTotal(appCtx)
    }
    val pendingReviewCount: Int get() =
        reviewQueue.size + isoWrongTotal(appCtx)
    val attemptUniqueCount: Int get() {
        val ev = attemptEvents
        if (attemptUniqueCacheFor === ev) return attemptUniqueCacheVal
        val seen = mutableSetOf<String>()
        for (i in 0 until ev.length()) {
            val e = ev.optJSONObject(i) ?: continue
            if (e.optBoolean("gated")) continue
            val qid = e.optInt("qid")
            if (qid != 0) seen.add("q" + qid)
            else e.optString("qkey").takeIf { it.isNotEmpty() }?.let { seen.add(it) }
        }
        attemptUniqueCacheFor = ev; attemptUniqueCacheVal = seen.size
        return seen.size
    }
    val doneDisplay: Int get() = maxOf(doneCount, wrongUniqueCount, attemptUniqueCount)
    fun accuracyText(): String {
        val d = doneDisplay
        return if (d == 0) "—" else "${rightCount.coerceIn(0, d) * 100 / d}%"
    }
    // v124 题包题入统一统计:每答一题计已做/答对(判后锁定防重复),
    // 错题/待复测沿用本地题号计数;只存题号+勾选于本机,题面不进同步。
    // doneByMod/rightByMod 按题 module 记(题包题各归其模块),不再全记「题包题」一类;
    // module 为空兜底「综合」(与网页 q.module||'综合' 同口径)
    fun recordIsoAnswer(qid: String, correct: Boolean, picked: Int, module: String = "") {
        doneCount += 1
        if (correct) rightCount += 1
        val mod = isoLongModule(module).ifBlank { "综合" } // v128 doneByMod 记长名,与分类计数同口径
        doneByModJson.put(mod, doneByModJson.optInt(mod) + 1)
        if (correct) rightByModJson.put(mod, rightByModJson.optInt(mod) + 1)
        doneVersion += 1
        val p = appCtx.getSharedPreferences("kaogong-sample", Context.MODE_PRIVATE)
        val o = try { JSONObject(p.getString("v124.isoPicked", "{}") ?: "{}") }
                catch (e: Exception) { JSONObject() }
        o.put(qid, picked)
        p.edit().putString("v124.isoPicked", o.toString()).apply()
        prefs.edit().putInt("done", doneCount).putInt("right", rightCount)
            .putString("sync-donebymod", doneByModJson.toString())
            .putString("rightbymod", rightByModJson.toString()).apply()
        markDirty()
    }
    // 题包本机读取:解析 filesDir 明文包(只存本机),供刷题/教学/模考按模块混入与错题复测取题面
    // v6包约4MB,按文件长度+修改时间缓存解析结果,分类页重组不反复解析
    private var isoPackCacheKey: Pair<Long, Long>? = null
    private var isoPackCache: IsoPack? = null
    private val isoPackLock = Any() // v140 防多线程重复整包解析
    private var isoPoolCountCacheKey: Pair<Long, Long>? = null
    private var isoPoolCountCache: Map<String, Int>? = null
    // v147:题包解析完成代次,主线程只读缓存的页面靠它在后台解析完后重组刷新
    var isoPackReadyTick by mutableIntStateOf(0)
    private val isoPreloadBusy = java.util.concurrent.atomic.AtomicBoolean(false)
    fun isoPack(): IsoPack? {
        // v147 根治:主线程只读缓存,缓存冷时绝不在主线程读文件+整包解析
        // (旧版分类页/错题页组合时同步解析整包,是卡死/闪退路径之一);
        // 改为后台 IO 解析,解析完 isoPackReadyTick+1 触发页面重组。
        val f = isoPackFile()
        val key = f.length() to f.lastModified()
        synchronized(isoPackLock) {
            if (isoPackCacheKey == key && isoPackCache != null) return isoPackCache
        }
        if (Looper.myLooper() == Looper.getMainLooper()) {
            if (isoPreloadBusy.compareAndSet(false, true)) {
                scope.launch(Dispatchers.IO) {
                    try { isoPack() } finally { isoPreloadBusy.set(false) }
                }
            }
            return null
        }
        return synchronized(isoPackLock) {
            try {
                if (isoPackCacheKey == key && isoPackCache != null) isoPackCache
                else parseIsoPack(f.readText(Charsets.UTF_8)).also {
                    isoPackCacheKey = key; isoPackCache = it
                    if (it != null) {
                        writeIsoSidecar(it)
                        scope.launch { isoPackReadyTick += 1 }
                    }
                }
            } catch (e: Exception) { null }
        }
    }
    // 后台预解析(页面 IO 加载时调用);启动队列不再预解析整包,降内存峰值
    suspend fun preloadIsoPack() { withContext(Dispatchers.IO) { isoPack() } }
    /** v147 内存压力时清大缓存(题包解析结果/分片/索引),sidecar 计数保留。 */
    fun trimMemoryCaches() {
        synchronized(isoPackLock) {
            isoPackCache = null; isoPackCacheKey = null
            isoPoolCountCache = null; isoPoolCountCacheKey = null
        }
        memCache.clear(); memCacheAt.clear(); fenbiCache = null
        synchronized(chunkCache) { chunkCache.clear() }
    }
    fun isoQuestionByQid(qid: String): Question? =
        isoPack()?.questions?.firstOrNull { it.qid == qid }?.toQuestion()
    // 旧版错题键 "idx-<下标>" 迁移:答题记/清错题时一并处理旧键
    fun isoLegacyQid(qid: String): String? =
        isoPack()?.questions?.firstOrNull { it.qid == qid }?.legacyQid
    // 按 catKey 映射模块抽 pool=true 题包计分题(全混主题库,不单独组卷/单独列);
    // 刷题/教学/模考共用此入口按模块混入;excludeStems 防与主库题同题面重复
    fun isoPoolQuestions(catKey: String, want: Int, excludeStems: Set<String>): List<Question> {
        if (want <= 0) return emptyList()
        val mod = isoModuleForCat(catKey)
        if (mod == "") return emptyList()
        // v140: 惰性序列,只转换实际抽中的题,不再把整模块上千题全转一遍
        return (isoPack()?.questions ?: emptyList())
            .filter { it.pool && (mod == null || it.module == mod) }
            .shuffled().asSequence().map { it.toQuestion() }
            .filter { it.s !in excludeStems }
            .distinctBy { it.isoQid }.take(want).toList()
    }
    // 模考混入题包计分题:按试卷各模块题量约一成替换同模块槽位(图形模块无题包
    // 图形题不混),总题量/模块结构不变,不单独列;题包未加载则原卷照常考。
    fun isoMixedMock(base: List<Question>): List<Question> {
        if (base.isEmpty()) return base
        val out = base.toMutableList()
        val usedStems = base.map { it.s }.toMutableSet()
        val usedQids = mutableSetOf<String>()
        for ((mod, idxs) in base.indices.groupBy { base[it].mod }) {
            if (mod.contains("图形")) continue
            val want = maxOf(1, idxs.size / 10)
            val isoQs = isoPoolQuestions(mod, want * 3, usedStems)
                .filter { usedQids.add(it.isoQid) }.take(want)
            isoQs.forEachIndexed { i, iq ->
                val pos = idxs[((i + 1) * idxs.size / (isoQs.size + 1))
                    .coerceIn(0, idxs.lastIndex)]
                val origQ = out[pos]
                out[pos] = iq.copy(mod = origQ.mod,
                    subcat = origQ.subcat.ifEmpty { iq.subcat }, kpId = origQ.kpId)
                usedStems.add(iq.s)
            }
        }
        return out
    }
    // 各分类 pool 题数(长名键),分类页题量 = 主库 + pool
    fun isoPoolCountByModule(): Map<String, Int> {
        // v147:只读缓存/sidecar 计数,绝不为数题在主线程整包解析
        synchronized(isoPackLock) {
            val key = isoPackCacheKey; val cached = isoPoolCountCache
            if (cached != null && key != null && isoPoolCountCacheKey == key) return cached
            val pack = isoPackCache
            if (pack != null) {
                return pack.questions.filter { it.pool }
                    .groupingBy { isoLongModule(it.module) }.eachCount()
                    .also { isoPoolCountCacheKey = key; isoPoolCountCache = it }
            }
        }
        return readIsoSidecarPoolCounts(appCtx)
    }
// 计数口径见文件头集中常量(51423/48251),题包题按模块混入
    // 已加载则以实际包为准(旧包显示实际数,不冒充v6)。
    fun isoPoolCountsForDisplay(): Map<String, Int> {
        val loaded = isoPoolCountByModule()
        return if (loaded.values.sum() > 0) loaded else ISO_POOL_BY_CAT
    }
    fun isoPoolLoaded(): Boolean = isoPoolCountByModule().values.sum() > 0
    fun preload(files: List<String>) { files.take(2).forEach { f ->
        CoroutineScope(Dispatchers.IO + SupervisorJob()).launch { try { fetchData(f) } catch (e: Exception) { } } } }

    private fun readFileOrNull(name: String): String? {
        pendingWrites[name]?.let { b -> try { return b() } catch (e: Exception) { } } // v143 待写队列优先,防异步落盘读到旧文件
        fun readValid(f: File): String? {
            if (!f.exists() || f.length() <= 2) return null
            val t = try { f.readText() } catch (e: Exception) { return null }
            val tr = t.trim()
            // JSON 损坏时回退 .bak,避免整表清零
            if (tr.startsWith("{") || tr.startsWith("[")) {
                try { if (tr.startsWith("{")) JSONObject(tr) else JSONArray(tr) }
                catch (e: Exception) { return null }
            }
            return t
        }
        return readValid(File(dir, name)) ?: readValid(File(dir, name + ".bak"))
    }
    private fun writeFile(name: String, text: String) { queueWrite(name) { text } }
    private fun writeFileNow(name: String, text: String) {
        // 原子写+上一版备份:先写临时文件再改名,杀进程/断电不截断原JSON;失败可见
        try {
            val tmp = File(dir, name + ".tmp"); tmp.writeText(text)
            val dst = File(dir, name)
            if (dst.exists() && dst.length() > 2) {
                try { dst.copyTo(File(dir, name + ".bak"), overwrite = true) } catch (e: Exception) { }
            }
            if (!tmp.renameTo(dst)) { dst.writeText(text); tmp.delete() }
            if (writeError.isNotEmpty()) writeError = ""
        } catch (e: Exception) {
            writeError = "本地保存失败（$name）：${e.message ?: "存储异常"}，请勿清理数据后重试"
        }
    }
    // 逐题会话持久化(Quiz/Instant/LessonQuiz):进程回收后恢复 idx/score/picked,防重复计分
    private fun sessionFile(key: String) =
        "quiz-session-" + key.replace(Regex("[^A-Za-z0-9_-]"), "_").take(80) + ".json"
    fun saveQuizSession(key: String, json: String) { writeFile(sessionFile(key), json) }
    // v143 会话JSON在IO后台拼:点选项/下一题主线程不再序列化整组题面
    fun saveQuizSessionBuilt(key: String, build: () -> String) {
        queueWrite(sessionFile(key), build)
    }
    fun loadQuizSession(key: String): String? = readFileOrNull(sessionFile(key))
    fun clearQuizSession(key: String) {
        pendingWrites.remove(sessionFile(key)) // v143 先撤待写,防删后被后台队列复活
        try { File(dir, sessionFile(key)).delete(); File(dir, sessionFile(key) + ".bak").delete() }
        catch (e: Exception) { }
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
        queueWrite(file) { JSONObject(m).toString() } // v143 序列化移IO
    }
    private fun loadIntList(k: String): List<Int> = try {
        val a = JSONArray(prefs.getString(k, "[]") ?: "[]")
        (0 until a.length()).map { a.optInt(it) }
    } catch (e: Exception) { emptyList() }

    private fun loadIntMap(file: String): Map<String, Int> {
        val raw = readFileOrNull(file) ?: return emptyMap()
        return try { val o = JSONObject(raw); o.keys().asSequence().associateWith { o.optInt(it) } }
        catch (e: Exception) { emptyMap() }
    }
    private fun loadReview(): List<ReviewItem> {
        val raw = readFileOrNull("review-queue.json") ?: return emptyList()
        return try {
            val arr = JSONArray(raw)
            (0 until arr.length()).mapNotNull { i ->
                val o = arr.optJSONObject(i) ?: return@mapNotNull null
                val optsArr = o.optJSONArray("o") ?: return@mapNotNull null
                ReviewItem(o.optString("key"), o.optInt("qid"), o.optString("mod"),
                    o.optString("s"), (0 until optsArr.length()).map { optsArr.optString(it) },
                    o.optInt("a"), o.optString("w"), o.optString("d"),
                    o.optInt("step"), o.optString("next"), o.optString("errTag"), o.optString("kpId"),
                    o.optString("exp"), o.optBoolean("seenAnswer"), o.optString("subcat"))
            }
        } catch (e: Exception) { emptyList() }
    }
    private fun saveReview() {
        val snapshot = reviewQueue // v143 捕获快照,全量序列化移IO后台
        queueWrite("review-queue.json") {
        val arr = JSONArray()
        snapshot.forEach { r -> arr.put(JSONObject().apply {
            put("key", r.key); put("qid", r.qid); put("mod", r.module); put("s", r.stem)
            put("o", JSONArray(r.options)); put("a", r.answer); put("w", r.explain)
            put("d", r.material); put("step", r.step); put("next", r.next)
            put("errTag", r.errTag); put("kpId", r.kpId); put("exp", r.exp)
            put("seenAnswer", r.seenAnswer); put("subcat", r.subcat.ifEmpty { JSONObject.NULL })
            put("fsrs", JSONObject().put("s", 1).put("d", 5).put("last", webDay())
                .put("due", JSONObject.NULL).put("reps", r.step).put("lapses", 0)
                .put("state", "shadow")) }) }
        arr.toString() }
    }
    private fun loadKpStats(): Map<String, Pair<Int, Int>> {
        val raw = readFileOrNull("kp-stats.json") ?: return emptyMap()
        return try {
            val o = JSONObject(raw)
            o.keys().asSequence().associateWith { k ->
                val v = o.optJSONObject(k); (v?.optInt("attempts") ?: 0) to (v?.optInt("correct") ?: 0) }
        } catch (e: Exception) { emptyMap() }
    }
    private fun saveKpStats() {
        val snapshot = kpStats
        queueWrite("kp-stats.json") {
            val o = JSONObject()
            snapshot.forEach { (k, v) -> o.put(k, JSONObject().put("attempts", v.first).put("correct", v.second)) }
            o.toString()
        }
    }
    private var reviewDueCacheFor: List<ReviewItem>? = null
    private var reviewDueCacheDay: String = ""
    private var reviewDueCacheVal: List<ReviewItem> = emptyList()
    val reviewDue: List<ReviewItem> get() {
        val q = reviewQueue; val day = webDay()
        if (reviewDueCacheFor !== q || reviewDueCacheDay != day) {
            reviewDueCacheVal = q.filter { it.next <= day }
            reviewDueCacheFor = q; reviewDueCacheDay = day
        }
        return reviewDueCacheVal
    }
    fun scheduleReview(module: String, q: Question, kpId: String = "",
                       errTag: String = "", exp: String = "") {
        if (q.isoQid.isNotEmpty()) return // v128 题包题不进 reviewQueue 明文同步
        if (isIsolatedQ(q.id)) return
        val key = qKeyOf(q)
        stampRejoin("review", key)
        val kp = kpId.ifEmpty { kpIdForModule(module) }
        val w = wrong.firstOrNull { it.key == key }
        val tag = errTag.ifEmpty { w?.errTag ?: "" }
        val xp = exp.ifEmpty { w?.exp ?: "" }
        // 已有 key 再错/超时:重置回 1 天档(step=0),并更新 kpId/errTag/exp,不沿用旧进度
        reviewQueue = if (reviewQueue.any { it.key == key }) {
            reviewQueue.map { if (it.key == key) it.copy(step = 0, next = addDaysStr(1),
                errTag = tag.ifEmpty { it.errTag }, kpId = kp,
                exp = xp.ifEmpty { it.exp }, seenAnswer = it.seenAnswer || q.seenAnswer,
                subcat = q.subcat.ifEmpty { it.subcat }) else it }
        } else {
            reviewQueue + ReviewItem(key, q.id, module, q.s, q.o, q.a, q.w, q.d,
                0, addDaysStr(1), tag, kp, xp, q.seenAnswer, q.subcat)
        }
        saveReview()
    }
    // 到期复测判分（1/3/7/14 天空白重做）：答对推进一档，14 天档（step3）答对
    // 才移出队列算掌握；答错回退一档不清零（step-1，下限 0），按回退档间隔重排。
    // 旧队列 step0..2 直接兼容：step2 答对进 14 天档，不再提前退出。
    // fromStep：回退原题时 record() 已把同 key 重置 step0，调用方传答题前档位保回退语义。
    fun removeReview(key: String) {
        stampTomb("review", key)
        reviewQueue = reviewQueue.filter { it.key != key }; saveReview(); markDirty()
    }
    fun completeReview(key: String, correct: Boolean, fallback: Boolean = false,
                       seenAnswer: Boolean = false, fromStep: Int = -1) {
        val item = reviewQueue.firstOrNull { it.key == key } ?: return
        // v90回退原题/看过答案:答对不算掌握不推进档位,只顺延明天等未见新题
        if (correct && (fallback || seenAnswer || item.seenAnswer)) {
            reviewQueue = reviewQueue.map { if (it.key == key)
                it.copy(next = addDaysStr(1), seenAnswer = true) else it }
            saveReview(); markDirty(); return
        }
        val curStep = (if (fromStep >= 0) fromStep else item.step).coerceIn(0, 3)
        reviewQueue = if (!correct) {
            val backStep = maxOf(0, curStep - 1) // 失败回退一档不清零
            reviewQueue.map { if (it.key == key)
                it.copy(step = backStep, next = addDaysStr(t130NextDays(backStep))) else it }
        } else if (curStep >= 3) {
            stampTomb("review", key)
            reviewQueue.filter { it.key != key }
        } else {
            val nextStep = curStep + 1
            reviewQueue.map { if (it.key == key)
                it.copy(step = nextStep, next = addDaysStr(t130NextDays(nextStep))) else it } // v130 单调度取早
        }
        saveReview(); markDirty()
    }
    fun tagErr(key: String, code: String) {
        val prev = wrong.firstOrNull { it.key == key }?.errTag ?: ""
        val m = errTags.toMutableMap()
        if (prev.isNotEmpty() && (m[prev] ?: 0) > 0) m[prev] = (m[prev] ?: 1) - 1
        m[code] = (m[code] ?: 0) + 1
        errTags = m
        writeFile("err-tags.json", JSONObject(m as Map<*, *>).toString())
        wrong = wrong.map { if (it.key == key) it.copy(errTag = code) else it }
        saveWrong()
        // 错因是在 record 之后才选的,必须回流已排的复测项
        if (reviewQueue.any { it.key == key }) {
            reviewQueue = reviewQueue.map { if (it.key == key) it.copy(errTag = code) else it }
            saveReview()
        }
        markDirty()
    }
    // 一句话经验:独立存 WrongItem.exp,不依附收藏笔记,删收藏不丢
    fun saveExp(key: String, exp: String) {
        wrong = wrong.map { if (it.key == key) it.copy(exp = exp.trim()) else it }
        saveWrong()
        // 经验是在排复测之后才写的,必须回流已排的复测项(此前 ReviewItem 无 exp 字段会丢)
        if (reviewQueue.any { it.key == key }) {
            reviewQueue = reviewQueue.map { if (it.key == key) it.copy(exp = exp.trim()) else it }
            saveReview()
        }
        markDirty()
    }
    val topErr: Pair<String, Int>? get() = errTags.maxByOrNull { it.value }?.toPair()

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
                    o.optString("src"), o.optInt("lastPicked", -1),
                    o.optString("errTag"), o.optString("kpId"), o.optString("exp"),
                    o.optBoolean("seenAnswer"), o.optString("subcat"))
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
        put("errTag", w.errTag.ifEmpty { JSONObject.NULL }); put("kpId", w.kpId.ifEmpty { JSONObject.NULL })
        put("exp", w.exp.ifEmpty { JSONObject.NULL })
        put("seenAnswer", w.seenAnswer); put("subcat", w.subcat.ifEmpty { JSONObject.NULL })
    }
    private fun saveWrong() {
        val snapshot = wrong
        queueWrite("wrong.json") {
            val arr = JSONArray(); snapshot.forEach { arr.put(wrongToJson(it)) }
            arr.toString()
        }
    }
    fun recordWrong(module: String, q: Question, picked: Int, src: String, kpId: String = "",
                    errTag: String = "") {
        if (q.isoQid.isNotEmpty()) return // v128 题包题不进 WrongItem 明文同步
        if (isIsolatedQ(q.id)) return
        val key = qKeyOf(q); stampRejoin("wrong", key)
        val kp = kpId.ifEmpty { kpIdForModule(module) }
        val existing = wrong.firstOrNull { it.key == key }
        wrong = if (existing != null) {
            wrong.map { if (it.key == key) it.copy(wrongCount = it.wrongCount + 1,
                lastPicked = picked, src = src, kpId = kp,
                errTag = errTag.ifEmpty { it.errTag }, seenAnswer = it.seenAnswer || q.seenAnswer,
                subcat = q.subcat.ifEmpty { it.subcat }) else it }
        } else {
            listOf(WrongItem(q.id, module, q.s, q.o, q.a, q.w, q.d, 1, key, src, picked, errTag, kp, "", q.seenAnswer, q.subcat, System.currentTimeMillis())) + wrong
        }
        saveWrong()
        // 首错即进 1/3/7/14 复测(此前只有答对旧错题/超时才排);已有则重置 1 天档
        scheduleReview(module, q, kp, errTag)
    }
    fun record(module: String, q: Question, correct: Boolean, picked: Int = -1, src: String = "",
               secs: Int = -1, kpId: String = "", confidence: String = "",
               seenAnswer: Boolean = false, hint: Boolean = false,
               fallback: Boolean = false, stage: String = "quiz",
               confReason: String = "", hintLevel: Int = 0) {
        // v128 记录分流:题包题只记题号/勾选/模块长名,答错进本地 iso 错题计数,
        // 答对清 iso 错题;绝不进 WrongItem/reviewQueue/attemptEvents 明文同步
        if (q.isoQid.isNotEmpty()) {
            recordIsoAnswer(q.isoQid, correct, picked, q.mod.ifEmpty { module })
            val legacy = isoLegacyQid(q.isoQid)
            if (correct) clearIsoWrong(appCtx, q.isoQid, legacy)
            else recordIsoWrong(appCtx, q.isoQid, legacy)
            return
        }
        val kp0 = kpId.ifEmpty { q.kpId }.ifEmpty { kpIdForModule(module) }
        val guessLike = confidence == "guess" || confidence == "unknown" ||
            confidence == "蒙的" || confidence == "不会"
        recordAttemptEvent(q.copy(mod = q.mod.ifEmpty { module }), kp0, correct, picked,
            confidence, seenAnswer, hint, fallback, secs, stage,
            if (guessLike) "ERR_GUESS" else "", confReason, hintLevel)
        if (isIsolatedQ(q.id)) return // v86/v91 争议/不计分题不计统计/错题/复测
        doneCount += 1
        val kp = kp0
        val cur = kpStats[kp] ?: (0 to 0)
        kpStats = kpStats + (kp to ((cur.first + 1) to (cur.second + if (correct) 1 else 0)))
        saveKpStats()
        if (correct) {
            rightCount += 1
            val key = qKeyOf(q)
            val wasItem = wrong.firstOrNull { it.key == key }
            val wasWrong = wasItem != null
            val polluted = guessLike || seenAnswer || q.seenAnswer || hint ||
                fallback || q.fallback || (secs > 0 && secs > timeLimitSecs(module))
            if (wasWrong && !polluted) {
                wrong = wrong.filter { it.key != key }; saveWrong()
                stampTomb("wrong", key)
            }
            // 蒙对/不会猜对/看过答案/提示/超时:排复测,不算掌握
            if ((wasWrong || polluted) && !fallback && !q.fallback)
                scheduleReview(module, q, kp,
                    if (guessLike) "ERR_GUESS" else wasItem?.errTag ?: "", wasItem?.exp ?: "")
            if (guessLike) tagErr(key, "ERR_GUESS")
        } else {
            recordWrong(module, q, picked, src, kp, if (guessLike) "ERR_GUESS" else "")
            if (guessLike) tagErr(qKeyOf(q), "ERR_GUESS")
        }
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
    // 坏题暂缓：标记过的题库题不再进一对一带练抽题池
    fun isBad(qid: Int): Boolean =
        qid != 0 && (prefs.getStringSet("bad-questions", emptySet())?.contains(qid.toString()) == true)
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
        stampTomb("wrong", key)
        wrong = wrong.filter { (it.key.ifEmpty { qKeyOf(it.stem, it.options, it.answer) }) != key }
        saveWrong(); markDirty()
    }

    fun markSeenAnswer(q: Question) {
        if (q.isoQid.isNotEmpty()) return // 题包题不碰 wrong/reviewQueue
        val key = qKeyOf(q)
        if (wrong.any { it.key == key && !it.seenAnswer }) {
            wrong = wrong.map { if (it.key == key) it.copy(seenAnswer = true) else it }; saveWrong()
        }
        if (reviewQueue.any { it.key == key && !it.seenAnswer }) {
            reviewQueue = reviewQueue.map { if (it.key == key) it.copy(seenAnswer = true) else it }
            saveReview()
        }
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
    // P0墓碑因果序列:同设备比seq(免疫时钟回拨),跨设备比baseRev后以时间兜底、同刻删除胜。
    // 墓碑/重加的Long时间戳字段保持旧格式兼容网页/iOS,因果元数据另存tombMeta同步字段。
    fun writerId(): String {
        var w = prefs.getString("writer-id", "") ?: ""
        if (w.isEmpty()) {
            w = "android-" + java.util.UUID.randomUUID().toString().take(8)
            prefs.edit().putString("writer-id", w).apply()
        }
        return w
    }
    private fun nextCausalSeq(): Long {
        val n = prefs.getLong("causal-seq", 0L) + 1
        prefs.edit().putLong("causal-seq", n).apply()
        return n
    }
    private fun tombMapOf(kind: String): MutableMap<String, Long> = when (kind) {
        "fav" -> favDeleted; "wrong" -> wrongDeleted; else -> reviewDeleted
    }
    private fun rejoinMapOf(kind: String): MutableMap<String, Long> = when (kind) {
        "fav" -> favRejoined; "wrong" -> wrongRejoined; else -> reviewRejoined
    }
    private fun metaBucket(kind: String, side: String): JSONObject {
        val k = kind + side
        return tombMeta.optJSONObject(k) ?: JSONObject().also { tombMeta.put(k, it) }
    }
    private fun stampMeta(kind: String, side: String, key: String, ts: Long) {
        metaBucket(kind, side).put(key, JSONObject()
            .put("seq", nextCausalSeq()).put("baseRev", localRevision)
            .put("writer", writerId()).put("ts", ts))
    }
    fun stampTomb(kind: String, key: String) {
        val now = System.currentTimeMillis()
        tombMapOf(kind)[key] = now; stampMeta(kind, "Tomb", key, now); saveDeleted()
    }
    fun stampRejoin(kind: String, key: String) {
        val now = System.currentTimeMillis()
        val prev = rejoinMapOf(kind)[key]
        val tomb = tombMapOf(kind)[key]
        rejoinMapOf(kind)[key] = now
        // 1小时内重复重加且已胜墓碑:只更新内存,免每次答错写7个文件
        if (prev != null && now - prev < 3600000L && (tomb == null || prev > tomb)) return
        stampMeta(kind, "Rejoin", key, now); saveDeleted()
    }
    fun tombWinsWith(tombTs: Long?, reTs: Long?, tm: JSONObject?, rm: JSONObject?,
                     itemTs: Long): Boolean {
        if (tombTs == null) return false
        if (tm != null && rm != null && tm.optString("writer").isNotEmpty() &&
            tm.optString("writer") == rm.optString("writer"))
            return rm.optLong("seq") < tm.optLong("seq")
        if (tm != null && rm != null && rm.optInt("baseRev") > tm.optInt("baseRev") &&
            reTs != null && reTs > tombTs) return false
        if (reTs != null) return reTs <= tombTs
        if (itemTs > 0) return itemTs <= tombTs
        return true
    }
    fun tombWins(kind: String, key: String, itemTs: Long = 0L): Boolean = tombWinsWith(
        tombMapOf(kind)[key], rejoinMapOf(kind)[key],
        tombMeta.optJSONObject(kind + "Tomb")?.optJSONObject(key),
        tombMeta.optJSONObject(kind + "Rejoin")?.optJSONObject(key), itemTs)
    private fun gcTombstones() {
        // GC:180天窗口(超长离线设备可能复活已删项,取舍已注明);单类上限3000防无限涨
        val cutoff = System.currentTimeMillis() - 180L * 24 * 3600 * 1000
        for (kind in listOf("fav", "wrong", "review")) {
            val tomb = tombMapOf(kind); val re = rejoinMapOf(kind)
            val drop = tomb.entries.filter { (k, v) ->
                v < cutoff && (re[k] ?: 0L) < cutoff
            }.map { it.key }
            drop.forEach { k ->
                tomb.remove(k); re.remove(k)
                tombMeta.optJSONObject(kind + "Tomb")?.remove(k)
                tombMeta.optJSONObject(kind + "Rejoin")?.remove(k)
            }
            if (tomb.size > 3000) {
                tomb.entries.sortedBy { it.value }.take(tomb.size - 3000).forEach { (k, _) ->
                    tomb.remove(k)
                    tombMeta.optJSONObject(kind + "Tomb")?.remove(k)
                }
            }
            val dropRe = re.entries.filter { (k, v) -> v < cutoff && k !in tomb }
                .map { it.key }
            dropRe.forEach { k ->
                re.remove(k); tombMeta.optJSONObject(kind + "Rejoin")?.remove(k)
            }
        }
    }
    private fun saveDeleted() {
        gcTombstones()
        writeFile("fav-deleted.json", JSONObject(favDeleted as Map<*, *>).toString())
        writeFile("wrong-deleted.json", JSONObject(wrongDeleted as Map<*, *>).toString())
        writeFile("review-deleted.json", JSONObject(reviewDeleted as Map<*, *>).toString())
        writeFile("fav-rejoined.json", JSONObject(favRejoined as Map<*, *>).toString())
        writeFile("wrong-rejoined.json", JSONObject(wrongRejoined as Map<*, *>).toString())
        writeFile("review-rejoined.json", JSONObject(reviewRejoined as Map<*, *>).toString())
        writeFile("tomb-meta.json", tombMeta.toString())
    }
    private fun favToJson(f: FavItem): JSONObject = JSONObject().apply {
        put("key", f.key); put("s", f.stem); put("o", JSONArray(f.options)); put("a", f.answer)
        put("w", f.explain); put("f", JSONObject.NULL)
        put("d", if (f.material.isEmpty()) JSONObject.NULL else f.material)
        put("mod", f.module); put("src", f.src); put("note", f.note); put("day", f.day); put("updatedAt", f.updatedAt)
        put("qid", if (f.qid == 0) JSONObject.NULL else f.qid)
    }
    private fun saveFavs() {
        val snapshot = favs
        queueWrite("fav.json") {
            val arr = JSONArray(); snapshot.forEach { arr.put(favToJson(it)) }
            arr.toString()
        }
    }
    fun isFav(q: Question): Boolean = favs.any { it.key == qKeyOf(q) }
    fun favOf(q: Question): FavItem? = favs.firstOrNull { it.key == qKeyOf(q) }
    fun toggleFav(module: String, q: Question, src: String) {
        if (q.isoQid.isNotEmpty()) return // 收藏会同步题面,题包题不收藏
        val key = qKeyOf(q)
        if (favs.any { it.key == key }) {
            stampTomb("fav", key)
            favs = favs.filter { it.key != key }
        } else {
            stampRejoin("fav", key)
            favs = listOf(FavItem(key, q.id, module, q.s, q.o, q.a, q.w, q.d, src, "", webDay(), System.currentTimeMillis())) + favs
        }
        saveFavs(); markDirty()
    }
    fun saveNote(module: String, q: Question, src: String, note: String) {
        if (q.isoQid.isNotEmpty()) return // 笔记依附收藏同步题面,题包题不记
        val key = qKeyOf(q); stampRejoin("fav", key)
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
        stampTomb("fav", key)
        favs = favs.filter { it.key != key }; saveFavs(); markDirty()
    }

    // v148:带练完成判定(随堂测过关计数前置):coach done(含申论自查放行/未掌握放行)
    // 或已过关才算带过;没带练直接随堂测只记成绩不计过关。
    fun coachDoneFor(lessonId: String): Boolean {
        if (lessonId in roundPassed || lessonId in lessonPassed) return true
        val o = teach5Obj("coach", lessonId) ?: return false
        return o.optBoolean("done") || o.optBoolean("released") ||
            o.optBoolean("exitSelfChecked") || o.optBoolean("exitUnmastered")
    }
    // ---- 课程成绩 ----
    fun recordLesson(lesson: Lesson, score: Int, total: Int, passLine: Int) {
        // v148:未带练随堂测不过关计数(成绩照记,roundPassed/lessonPassed不加)
        val countPass = coachDoneFor(lesson.id)
        val best = lessonBest[lesson.id]
        if (best == null || score > best.first) {
            lessonBest = lessonBest + (lesson.id to (score to total))
            val o = JSONObject()
            lessonBest.forEach { (k, v) -> o.put(k, JSONObject().put("score", v.first).put("total", v.second)) }
            prefs.edit().putString("lessonBest", o.toString()).apply()
        }
        if (countPass && score >= passLine && lesson.id !in lessonPassed) {
            lessonPassed = lessonPassed + lesson.id
            prefs.edit().putStringSet("lessonPassed", lessonPassed).apply()
        }
        // 本轮进度：最高分与过关都记进当前轮（历史记录上面已保留）
        val rb = roundBest[lesson.id]
        if (rb == null || score > rb.first) roundBest = roundBest + (lesson.id to (score to total))
        if (countPass && score >= passLine && lesson.id !in roundPassed) roundPassed = roundPassed + lesson.id
        saveRound()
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

    // ---- 申论草稿 / 智能批改 ----
    fun saveEssayDraft(id: String, text: String) {
        if (text.isEmpty() && id !in essayDrafts) return // 空草稿不覆盖云端
        if (essayDrafts[id] == text) return
        essayDrafts = essayDrafts + (id to text)
        essayDraftAt[id] = System.currentTimeMillis()
        writeFile("essay-draft-at.json", JSONObject(essayDraftAt as Map<*, *>).toString())
        saveStringMap("essay-drafts.json", essayDrafts); markDirty()
    }
    // essayDue 写入:按 id 替换一条,重组 JSONArray 触发界面刷新
    private fun putEssayDue(entry: JSONObject) {
        val id = entry.optString("id")
        val arr = JSONArray()
        for (i in 0 until essayDue.length()) {
            val o = essayDue.optJSONObject(i) ?: continue
            if (o.optString("id") != id) arr.put(o)
        }
        entry.put("updatedAt", System.currentTimeMillis())
        arr.put(entry); essayDue = arr
    }
    private fun removeEssayDue(id: String) {
        val arr = JSONArray()
        for (i in 0 until essayDue.length()) {
            val o = essayDue.optJSONObject(i) ?: continue
            if (o.optString("id") != id) arr.put(o)
        }
        essayDue = arr
    }
    fun essayDueEntry(id: String): JSONObject? {
        for (i in 0 until essayDue.length()) {
            val o = essayDue.optJSONObject(i)
            if (o != null && o.optString("id") == id) return o
        }
        return null
    }
    // 统一 step 推进(1/3/7/14):state=二稿状态机当前态,ratio=本次批改得分率(-1=未知)
    private fun scheduleEssayDue(id: String, title: String, state: String,
                                 ratio: Double, weakTags: List<String>) {
        val cur = essayDueEntry(id)
        val curStep = (cur?.optInt("step") ?: 0).coerceIn(0, 3)
        if (state == "graded" && ratio >= 0.7) { removeEssayDue(id); return }
        val intervals = REVIEW_INTERVALS
        val step: Int; val due: String
        when {
            state == "graded" -> {
                step = if (cur == null) 1 else minOf(curStep + 1, 3)
                due = addDaysStr(intervals[step])
            }
            cur != null && cur.optString("due").isNotEmpty() -> {
                step = curStep; due = cur.optString("due")
            }
            else -> { step = 0; due = addDaysStr(1) }
        }
        putEssayDue(JSONObject().put("id", id)
            .put("title", title.ifEmpty { cur?.optString("title") ?: "" })
            .put("step", step).put("due", due)
            .put("weakTags", JSONArray(weakTags))
            .put("draftState", state))
    }
    fun saveEssayDraft2(id: String, text: String) {
        val rec = essayDraftRecs.optJSONObject(id) ?: JSONObject()
            .put("draft1", essayDrafts[id] ?: "").put("state", "todo")
        rec.put("draft2", text)
        rec.put("state", if (text.isBlank()) "todo" else "written")
        rec.put("updatedAt", System.currentTimeMillis())
        essayDraftRecs.put(id, rec)
        essayDraftRecs = try { JSONObject(essayDraftRecs.toString()) } catch (e: Exception) { essayDraftRecs }
        // 二稿已写待批改:召回条目 draftState 同步,到期日不晚于今天(进今日召回)
        if (text.isNotBlank()) {
            val cur = essayDueEntry(id)
            putEssayDue(JSONObject().put("id", id)
                .put("title", cur?.optString("title") ?: "")
                .put("step", (cur?.optInt("step") ?: 0).coerceIn(0, 3))
                .put("due", if (cur != null && cur.optString("due").isNotEmpty() &&
                    essayDayKey(cur.optString("due")) < essayDayKey(webDay())) cur.optString("due") else webDay())
                .put("weakTags", cur?.optJSONArray("weakTags") ?: JSONArray())
                .put("draftState", "written"))
        }
        saveGov(); markDirty()
    }
    // 手动存一稿快照(解绑AI批改):无draft1才存,不覆盖已有快照;
    // state与AI路径一致(todo待写二稿),并按1/3/7/14排二稿召回(已有排期保留到期日)。
    // 返回true=本次新存一稿;false=已有快照未覆盖(或作答为空)。
    fun saveEssayDraft1(id: String, title: String, text: String): Boolean {
        if (text.trim().length < 10) return false
        val rec = essayDraftRecs.optJSONObject(id) ?: JSONObject()
        val created = rec.optString("draft1").isEmpty()
        if (created) {
            rec.put("draft1", text)
            if (!rec.has("grade1")) rec.put("grade1", JSONObject.NULL)
            if (!rec.has("draft2")) rec.put("draft2", "")
            if (!rec.has("grade2")) rec.put("grade2", JSONObject.NULL)
            if (rec.optString("state").isEmpty() || rec.optString("state") == "graded")
                rec.put("state", "todo")
            rec.put("updatedAt", System.currentTimeMillis())
            essayDraftRecs.put(id, rec)
            essayDraftRecs = try { JSONObject(essayDraftRecs.toString()) }
                catch (e: Exception) { essayDraftRecs }
        }
        val state = essayDraftRecs.optJSONObject(id)?.optString("state")
            ?.ifEmpty { "todo" } ?: "todo"
        if (state != "graded") {
            val weak = essayDueEntry(id)?.optJSONArray("weakTags")?.let { a ->
                (0 until a.length()).map { a.optString(it) }
            } ?: emptyList()
            scheduleEssayDue(id, title, state, -1.0, weak)
        }
        saveGov(); markDirty()
        return created
    }
    // v138 不完整批改不落盘:不覆盖旧批改、不推进二稿/召回/弱项;返回false由页面临时展示抢救部分
    fun saveAiGrade(id: String, gradeJson: String, answer: String = "", title: String = ""): Boolean {
        val incomplete = try {
            val gg = JSONObject(gradeJson)
            val pc = gg.optJSONArray("pointsCheck")
            gg.optBoolean("incomplete") || gg.isNull("scores") ||
                gg.optInt("missingScore") > 0 || gg.isNull("total") ||
                pc == null || pc.length() == 0 ||
                (0 until pc.length()).any { pc.optJSONObject(it)?.optString("status") !in listOf("hit", "partial", "miss") }
        } catch (e: Exception) { true }
        if (incomplete) return false
        var stored = gradeJson
        var sameAnswer = false
        var gradeRatio = -1.0
        var weakTagList = listOf<String>()
        try {
            val g = JSONObject(gradeJson)
            g.put("updatedAt", System.currentTimeMillis())
            // v139 幂等/上一版:同稿重试不重复推进弱项召回,旧分可回看
            val oldG = aiGrades[id]?.let { try { JSONObject(it) } catch (e: Exception) { null } }
            if (oldG != null && !oldG.isNull("total"))
                g.put("prevGrade", JSONObject().put("total", oldG.optDouble("total"))
                    .put("max", oldG.optInt("max")).put("day", oldG.optString("day")))
            sameAnswer = oldG != null && g.optString("answerHash").isNotEmpty() &&
                oldG.optString("answerHash") == g.optString("answerHash")
            val _rec0 = essayDraftRecs.optJSONObject(id)
            if (_rec0 != null && _rec0.optString("state") == "graded" &&
                _rec0.optString("draft1").isNotEmpty() &&
                answer.trim() == _rec0.optString("draft1").trim()) sameAnswer = true // 重批一稿不推进弱项/召回
            stored = g.toString()
            // 批改回流最小版:最弱评分项(<60%)记弱项+3天后重写提醒
            val scores = g.optJSONArray("scores")
            var weakName = ""; var weakRatio = 1.0; var weakText = ""
            if (scores != null) for (i in 0 until scores.length()) {
                val sc = scores.optJSONObject(i) ?: continue
                val mx = sc.optDouble("max"); if (mx <= 0 || sc.isNull("score")) continue
                val ratio = sc.optDouble("score") / mx
                if (ratio < weakRatio) { weakRatio = ratio; weakName = sc.optString("name")
                    weakText = "${sc.optDouble("score")}/${sc.optInt("max")}" }
            }
            val mxTotal = g.optInt("max")
            if (mxTotal > 0 && !g.isNull("total")) gradeRatio = g.optDouble("total") / mxTotal
            if (scores != null) weakTagList = (0 until scores.length())
                .mapNotNull { scores.optJSONObject(it) }
                .filter { !it.isNull("score") && it.optInt("max") > 0 &&
                    it.optDouble("score") / it.optInt("max") < 0.7 }
                .map { it.optString("name") }.filter { it.isNotEmpty() }
            essayWeak = if (sameAnswer) essayWeak
            else if (weakName.isNotEmpty() && weakRatio < 0.7) // v91申论弱项阈值统一70%
                essayWeak + (id to "弱项「$weakName」$weakText · ${addDaysStr(3)} 前重写同类题复测")
            else essayWeak - id
            saveStringMap("essay-weak.json", essayWeak)
        } catch (e: Exception) { }
        aiGrades = aiGrades + (id to stored)
        saveStringMap("ai-grades.json", aiGrades)
        // v92二稿状态机:首次批改存一稿todo;written且作答不同=graded;graded后再批=新一轮todo
        if (answer.isNotBlank()) {
            val rec = essayDraftRecs.optJSONObject(id)
            val gsum = try { val gg = JSONObject(stored)
                JSONObject().apply {
                    if (gg.isNull("total")) put("total", JSONObject.NULL)
                    else put("total", gg.optDouble("total"))
                }.put("max", gg.optInt("max"))
                    .put("day", gg.optString("day"))
                    .put("pointsCheck", gg.optJSONArray("pointsCheck") ?: JSONArray())
            } catch (e: Exception) { JSONObject() }
            val regradeDraft1 = rec != null && rec.optString("state") == "graded" &&
                rec.optString("draft1").isNotEmpty() &&
                answer.trim() == rec.optString("draft1").trim()
            if (rec != null && rec.optString("state") == "graded" &&
                rec.optString("draft2").isNotEmpty() &&
                answer.trim() == rec.optString("draft2").trim()) {
                rec.put("grade2", gsum) // v139 graded同答重试只更新grade2,不抹二稿
                rec.put("updatedAt", System.currentTimeMillis()); essayDraftRecs.put(id, rec)
            } else if (regradeDraft1) {
                rec!!.put("grade1", gsum) // v139改二轮 graded后重批一稿:只更新一稿成绩,二稿/grade2/state保留
                rec.put("updatedAt", System.currentTimeMillis()); essayDraftRecs.put(id, rec)
            } else if (rec != null && rec.optString("draft1").isNotEmpty() &&
                rec.optString("state") == "written" &&
                answer.trim() != rec.optString("draft1").trim()) {
                rec.put("draft2", answer); rec.put("grade2", gsum); rec.put("state", "graded")
                rec.put("updatedAt", System.currentTimeMillis()); essayDraftRecs.put(id, rec)
            } else if (rec == null || rec.optString("draft1").isEmpty() ||
                rec.optString("state") == "graded") {
                val nr = JSONObject().put("draft1", answer).put("grade1", gsum)
                    .put("draft2", "").put("grade2", JSONObject.NULL).put("state", "todo")
                    .put("updatedAt", System.currentTimeMillis())
                if (rec != null && rec.optString("state") == "graded" &&
                    rec.optString("draft2").isNotEmpty())
                    nr.put("historyDraft2", rec.optString("draft2")) // 旧二稿存档不抹
                essayDraftRecs.put(id, nr)
            } else {
                rec.put("grade1", gsum); rec.put("updatedAt", System.currentTimeMillis())
                essayDraftRecs.put(id, rec)
            }
            essayDraftRecs = try { JSONObject(essayDraftRecs.toString()) } catch (e: Exception) { essayDraftRecs }
            val draftState = essayDraftRecs.optJSONObject(id)?.optString("state")
                ?.ifEmpty { "todo" } ?: "todo"
            if (!sameAnswer && !regradeDraft1) scheduleEssayDue(id, title, draftState, gradeRatio, weakTagList)
            saveGov()
        } else {
            if (!sameAnswer) scheduleEssayDue(id, title, "todo", gradeRatio, weakTagList)
            saveGov()
        }
        markDirty()
        return true
    }
    // P0 Key加密:Android Keystore AES-256-GCM,密文Base64(iv+ciphertext)存prefs,
    // 不引入EncryptedSharedPreferences依赖。旧明文deepseek-key首次读时迁移后删除;
    // 加密/解密失败不回退明文落盘(宁可让用户重填,不静默降级)。
    private fun keystoreKey(): javax.crypto.SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (ks.getEntry("kaogong-deepseek-key", null) as? KeyStore.SecretKeyEntry)
            ?.let { return it.secretKey }
        val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        gen.init(KeyGenParameterSpec.Builder("kaogong-deepseek-key",
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256).build())
        return gen.generateKey()
    }
    private fun encryptSecret(plain: String): String? = try {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, keystoreKey())
        val iv = cipher.iv
        val ct = cipher.doFinal(plain.toByteArray(Charsets.UTF_8))
        Base64.encodeToString(iv + ct, Base64.NO_WRAP)
    } catch (e: Exception) { null }
    private fun decryptSecret(b64: String): String? = try {
        val raw = Base64.decode(b64, Base64.NO_WRAP)
        if (raw.size <= 12) null else {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, keystoreKey(),
                GCMParameterSpec(128, raw.copyOfRange(0, 12)))
            String(cipher.doFinal(raw.copyOfRange(12, raw.size)), Charsets.UTF_8)
        }
    } catch (e: Exception) { null }
    private fun loadDeepseekKey(): String {
        val enc = prefs.getString("deepseek-key-enc", "") ?: ""
        if (enc.isNotEmpty()) {
            decryptSecret(enc)?.let { return it }
            // 密文解不开(Keystore失效等):清掉坏密文,走下面明文迁移/重填,不崩
            prefs.edit().remove("deepseek-key-enc").apply()
        }
        val plain = prefs.getString("deepseek-key", "") ?: ""
        if (plain.isNotEmpty()) {
            val migrated = encryptSecret(plain)
            if (migrated != null) {
                prefs.edit().putString("deepseek-key-enc", migrated)
                    .remove("deepseek-key").apply()
            }
            // 加密失败时保留明文仅本次内存使用,下次启动重试迁移,不删用户key
            return plain
        }
        return ""
    }
    fun saveDeepseekKey(k: String) {
        deepseekKey = k.trim()
        if (deepseekKey.isEmpty()) {
            prefs.edit().remove("deepseek-key-enc").remove("deepseek-key").apply()
            return
        }
        val enc = encryptSecret(deepseekKey)
        if (enc != null) {
            prefs.edit().putString("deepseek-key-enc", enc)
                .remove("deepseek-key").apply()
        } else {
            // 加密不可用:不写明文,仅本次会话内存可用,重启需重填(界面仍显示已保存,
            // 属已知降级,见报告;正常设备Keystore可用不会走到这)
            prefs.edit().remove("deepseek-key").apply()
        }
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
                    o.optInt("score"), o.optInt("total"), map, o.optInt("guessN"),
                    o.optInt("unknownN"), o.optInt("unansweredN"), o.optInt("timeoutN"),
                    o.optJSONArray("items")?.toString() ?: "")
            }
        } catch (e: Exception) { emptyList() }
    }
    private fun mockHistToJson(h: MockHist): JSONObject {
        val pm = JSONObject()
        h.perMod.forEach { (k, v) -> pm.put(k, JSONObject().put("s", v.first).put("t", v.second)) }
        val o = JSONObject().put("day", h.day).put("id", h.id).put("title", h.title)
            .put("score", h.score).put("total", h.total).put("perMod", pm)
            .put("guessN", h.guessN).put("unknownN", h.unknownN)
            .put("unansweredN", h.unansweredN).put("timeoutN", h.timeoutN)
        if (h.itemsJson.isNotEmpty()) try { o.put("items", JSONArray(h.itemsJson)) } catch (e: Exception) { }
        return o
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
        if (json == null) {
            // 显式清除标记:与"本机从未有进度"区分,防null盖云端/清掉的进度被云端复活
            if (mockProgressJson != null)
                prefs.edit().putLong("mock-progress-cleared-at",
                    System.currentTimeMillis()).apply()
            mockProgressJson = null
            pendingWrites.remove("mock-progress.json") // v143 同上防复活
            try { File(dir, "mock-progress.json").delete() } catch (e: Exception) { }
        } else {
            val enriched = try {
                JSONObject(json).put("updatedAt", System.currentTimeMillis()).toString()
            } catch (e: Exception) { json }
            mockProgressJson = enriched
            writeFile("mock-progress.json", enriched)
        }
        markDirty()
    }
    fun mockSubmittedPrefs(): String = prefs.getString("mock-submitted-key", "") ?: ""
    fun mockSubmittedScore(): Int = prefs.getInt("mock-submitted-score", 0)
    fun markMockSubmitted(key: String, score: Int = -1) {
        val e = prefs.edit().putString("mock-submitted-key", key)
        if (score >= 0) e.putInt("mock-submitted-score", score)
        e.commit() // 交卷计分前同步落盘,防杀进程重复计分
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
        markDirty()
    }
    fun clearSzWrongs() {
        szWrongs = emptyList()
        prefs.edit().putString("sz-wrongs", "[]").apply(); markDirty()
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

    // 分类目录只解析一次，之后刷题直接查内存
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
    fun prefetch(force: Boolean = false) {
        scope.launch(Dispatchers.IO) { prefetchNow(force) }
    }
    // v147 串行启动队列专用:等预取真正做完再跑下一步,不三路并发抢内存/IO
    suspend fun prefetchNow(force: Boolean = false) {
        if (!force && !prefetchStarted.compareAndSet(false, true)) return // v140 防重复预取
        if (force) prefetchStarted.set(true)
        withContext(Dispatchers.IO) {
            // 刷题最先用分类索引：不等待、先下先解析，用户点进刷题时多半已就绪
            try { fenbiIndex() } catch (e: Exception) { }
            try { refreshQualityIndex() } catch (e: Exception) { }
            delay(1000)
            for (f in listOf("manifest.json", "essays-index.json", "shizheng.json", "essay-materials.json")) {
                try { fetchData(f) } catch (e: Exception) { }
            }
        }
    }

    fun cached(file: String): Boolean = File(cacheDir, file).let { it.exists() && it.length() > 100 }

    // P0缓存版本化:cache-meta.json记{file:{at,len,hash,ver}};TTL过期后台重拉,
    // 失败退回旧缓存(离线优先);完整JSON校验(全量解析+首尾配对)替代只验首字符;
    // 落盘tmp+fsync+rename原子替换,截断文件不再穿透。
    private fun cacheTtlMs(file: String): Long = when (file) {
        "quality-index.json", "manifest.json", "fenbi-categories.json",
        "essays-index.json" -> 6L * 3600 * 1000
        "shizheng.json", "daily-essays-v1.json" -> 24L * 3600 * 1000
        else -> 7L * 24 * 3600 * 1000
    }
    private fun cacheMeta(): JSONObject = try {
        JSONObject(File(cacheDir, "cache-meta.json").takeIf { it.exists() }
            ?.readText() ?: "{}")
    } catch (e: Exception) { JSONObject() }
    private fun cacheFresh(file: String, local: File): Boolean {
        val at = cacheMeta().optJSONObject(file)?.optLong("at") ?: 0L
        val base = if (at > 0) at else local.lastModified()
        return base > 0 && System.currentTimeMillis() - base < cacheTtlMs(file)
    }
    private fun atomicWriteCache(local: File, text: String) {
        val tmp = File(cacheDir, local.name + ".tmp")
        FileOutputStream(tmp).use { out ->
            out.write(text.toByteArray(Charsets.UTF_8)); out.fd.sync()
        }
        if (!tmp.renameTo(local)) {
            // rename跨文件系统等极端情况兜底:仍先写tmp再覆盖,失败保留旧文件
            tmp.copyTo(local, overwrite = true); tmp.delete()
        }
        synchronized(cacheMetaLock) {
            val meta = cacheMeta()
            var h = 5381
            for (c in text) h = ((h shl 5) + h + c.code)
            meta.put(local.name, JSONObject()
                .put("at", System.currentTimeMillis()).put("len", text.length)
                .put("hash", "h" + (h.toLong() and 0xFFFFFFFFL).toString(36))
                .put("ver", 1))
            val mtmp = File(cacheDir, "cache-meta.json.tmp")
            try {
                mtmp.writeText(meta.toString())
                if (!mtmp.renameTo(File(cacheDir, "cache-meta.json"))) {
                    mtmp.copyTo(File(cacheDir, "cache-meta.json"), overwrite = true)
                    mtmp.delete()
                }
            } catch (e: Exception) { }
        }
    }
    private fun validJsonFull(text: String): Boolean {
        val tr = text.trim()
        if (tr.length < 2) return false
        val first = tr.first(); val last = tr.last()
        if (!((first == '{' && last == '}') || (first == '[' && last == ']')))
            return false
        return try {
            if (first == '{') JSONObject(tr) else JSONArray(tr)
            true
        } catch (e: Exception) { false }
    }
    // 拉quality-index,C/D/争议=暂缓;校验不过保留内嵌2580兜底
    suspend fun refreshQualityIndex() {
        val text = fetchData("quality-index.json")
        val root = JSONObject(text)
        val items = root.optJSONObject("items") ?: return
        val bankTotal = root.optInt("bank_total")
        if (bankTotal <= 0 || items.length() == 0) return
        val gated = mutableSetOf<Int>()
        items.keys().forEach { k ->
            val v = items.optJSONObject(k) ?: return@forEach
            val id = k.toIntOrNull() ?: return@forEach
            if (v.optString("level") == "C" || v.optString("level") == "D" ||
                v.optBoolean("disputed")) gated.add(id)
        }
        // v139 动态门禁三端统一:整体替换+缩水>5%/bank_total不符拒绝
        if (bankTotal != 38946 || gated.size < (GATED_SET.size * 0.95).toInt() || gated.size > 5000) return
        gatedSetState = gated
        qualityMetaState = JSONObject()
            .put("bank_total", bankTotal).put("essay_total", root.optInt("essay_total"))
            .put("disputed", root.optInt("disputed"))
            .put("generated", root.optString("generated"))
            .put("version", root.optInt("version"))
            .put("levels", root.optJSONObject("levels") ?: JSONObject())
    }

    suspend fun fetchData(file: String, forceFresh: Boolean = false): String {
        if (!forceFresh) {
            val mem = memCache[file]
            val memAt = memCacheAt[file] ?: 0L
            if (mem != null && System.currentTimeMillis() - memAt < cacheTtlMs(file))
                return mem
        }
        return withContext(Dispatchers.IO) {
            val local = File(cacheDir, file)
            var stale: String? = null
            if (local.exists() && local.length() > 100) {
                val text = try { local.readText() } catch (e: Exception) { "" }
                val metaLen = cacheMeta().optJSONObject(file)?.optInt("len") ?: 0
                if (validJsonFull(text) && (metaLen == 0 || metaLen == text.length)) {
                    stale = text
                    // v141 申论索引/范文过期也先用旧缓存秒开,后台节流刷新;旧版等网络重试(最长约60秒)整页转圈像卡死
                    if (!forceFresh && !cacheFresh(file, local) &&
                        file in setOf("essays-index.json", "daily-essays-v1.json")) {
                        val now = System.currentTimeMillis()
                        if (now - (staleRefreshAt[file] ?: 0L) > 10 * 60 * 1000L) {
                            staleRefreshAt[file] = now
                            scope.launch { try { fetchData(file, forceFresh = true) } catch (e: Exception) { } }
                        }
                        return@withContext text
                    }
                    if (!forceFresh && cacheFresh(file, local)) {
                        if (text.length < 700000) {
                            memCache[file] = text
                            memCacheAt[file] = cacheMeta().optJSONObject(file)
                                ?.optLong("at") ?: local.lastModified()
                        }
                        return@withContext text
                    }
                }
            }
            var lastErr: Exception? = null
            repeat(2) { attempt ->
                try {
                    val text = httpGet(DATA_BASE + file, emptyMap(), 30000)
                    if (!validJsonFull(text))
                        throw Exception("数据下载不完整，请检查网络后重试")
                    atomicWriteCache(local, text)
                    if (text.length < 700000) {
                        memCache[file] = text
                        memCacheAt[file] = System.currentTimeMillis()
                    }
                    return@withContext text
                } catch (e: Exception) {
                    lastErr = e
                    if (attempt == 0) delay(800)
                }
            }
            // 刷新失败退回旧缓存(哪怕已过TTL),离线不崩
            stale?.let { return@withContext it }
            throw lastErr ?: Exception("数据下载失败，请检查网络后重试")
        }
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
    fun httpPostJson(url: String, headers: Map<String, String>, body: String, timeoutMs: Int): String =
        httpSendJson("POST", url, headers, body, timeoutMs)
    fun httpPatchJson(url: String, headers: Map<String, String>, body: String, timeoutMs: Int): String =
        httpSendJson("PATCH", url, headers, body, timeoutMs)
    private fun httpSendJson(method: String, url: String, headers: Map<String, String>,
                             body: String, timeoutMs: Int): String {
        val conn = URL(url).openConnection() as HttpURLConnection
        conn.requestMethod = method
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
        Exception("网络请求失败（$code），请检查网络后重试")

    // ---- Supabase 同步：兼容网页版 kaogong_progress id=main 的 state 结构 ----
    // P0 Schema契约 v6:字段合并规则见snapshot/apply;essayDraftRecs新名+essayDrafts旧名双写双读,
    // tombMeta/*Rejoined为墓碑因果字段,未知字段cloudBase透传,旧版state迁移不丢字段。
    private fun migrateState(state: JSONObject): JSONObject {
        if (state.optInt("schemaVersion") < 6) {
            if (state.optJSONObject("essayDraftRecs") == null) {
                val legacy = state.optJSONObject("essayDrafts")
                if (legacy != null) {
                    val out = JSONObject()
                    legacy.keys().forEach { k ->
                        legacy.optJSONObject(k)?.let { out.put(k, it) }
                    }
                    if (out.length() > 0) state.put("essayDraftRecs", out)
                }
            }
            state.optJSONObject("mockDiag")?.let { d ->
                if (!d.has("revision")) d.put("revision", 0)
                if (!d.has("updatedAt")) d.put("updatedAt", 0L)
            }
            if (state.optJSONObject("tombMeta") == null)
                state.put("tombMeta", JSONObject())
        }
        return state
    }
    private fun mergedLongMap(cloud: JSONObject?,
                              local: Map<String, Long>): MutableMap<String, Long> {
        val out = mutableMapOf<String, Long>()
        cloud?.let { o -> o.keys().forEach { out[it] = o.optLong(it) } }
        local.forEach { (k, v) -> out[k] = maxOf(out[k] ?: 0L, v) }
        return out
    }
    private fun mergedTombMeta(): JSONObject {
        val out = try {
            JSONObject(cloudBase.optJSONObject("tombMeta")?.toString() ?: "{}")
        } catch (e: Exception) { JSONObject() }
        tombMeta.keys().forEach { bucket ->
            val localBucket = tombMeta.optJSONObject(bucket) ?: return@forEach
            val outBucket = out.optJSONObject(bucket)
                ?: JSONObject().also { out.put(bucket, it) }
            localBucket.keys().forEach { k ->
                val lv = localBucket.optJSONObject(k) ?: return@forEach
                val cv = outBucket.optJSONObject(k)
                if (cv == null || lv.optLong("ts") >= cv.optLong("ts"))
                    outBucket.put(k, lv)
            }
        }
        return out
    }
    private fun diagNewer(a: JSONObject, b: JSONObject): Boolean {
        if (a.optInt("revision") != b.optInt("revision"))
            return a.optInt("revision") > b.optInt("revision")
        if (a.optLong("updatedAt") != b.optLong("updatedAt"))
            return a.optLong("updatedAt") > b.optLong("updatedAt")
        return a.optString("day") > b.optString("day")
    }
    private fun snapshotState(): JSONObject {
        val s = try { JSONObject(cloudBase.toString()) } catch (e: Exception) { JSONObject() }
        val passed = JSONObject(); lessonPassed.forEach { passed.put(it, true) }
        // 合并云端已有 passed（本端没学过的课不抹掉）
        cloudBase.optJSONObject("passed")?.let { cp ->
            cp.keys().forEach { k -> if (cp.optBoolean(k)) passed.put(k, true) }
        }
        s.put("passed", passed)
        // 反复学轮次：云端轮次更高时不覆盖（防旧设备把新轮次打回去）
        val cloudRepeat = cloudBase.optJSONObject("repeat")
        if (cloudRepeat == null || cloudRepeat.optInt("round", 1) <= lessonRound) {
            val rp = JSONObject(); roundPassed.forEach { rp.put(it, true) }
            val rbObj = JSONObject()
            roundBest.forEach { (k, v) -> rbObj.put(k, JSONObject().put("score", v.first).put("total", v.second)) }
            s.put("repeat", JSONObject().put("round", lessonRound).put("passed", rp).put("best", rbObj))
        }
        val results = try { JSONObject(cloudBase.optJSONObject("results")?.toString() ?: "{}") }
            catch (e: Exception) { JSONObject() }
        resultsJson.keys().forEach { k -> results.put(k, resultsJson.opt(k)) }
        s.put("results", results)
        // P0 log按事件并集(name|day|score|total去重),不再谁长用谁;按day倒序上限200
        val logMap = linkedMapOf<String, JSONObject>()
        cloudBase.optJSONArray("log")?.let { arr ->
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                logMap[o.optString("name") + "|" + o.optString("day") + "|" +
                    o.optInt("score") + "|" + o.optInt("total")] = o
            }
        }
        for (i in 0 until logJson.length()) {
            val o = logJson.optJSONObject(i) ?: continue
            logMap[o.optString("name") + "|" + o.optString("day") + "|" +
                o.optInt("score") + "|" + o.optInt("total")] = o
        }
        fun logDayKey(o: JSONObject): Int {
            val parts = o.optString("day").split("-")
            return if (parts.size == 3)
                (parts[0].toIntOrNull() ?: 0) * 10000 +
                    (parts[1].toIntOrNull() ?: 0) * 100 + (parts[2].toIntOrNull() ?: 0)
            else 0
        }
        val logArr = JSONArray()
        logMap.values.sortedByDescending { logDayKey(it) }.take(200)
            .forEach { logArr.put(it) }
        s.put("log", logArr)
        // 收藏/错题/墓碑按key与云端合并,不整表覆盖(防跨设备删除复活/新增被抹)
        val mergedFavDel = mergedLongMap(cloudBase.optJSONObject("favDeleted"), favDeleted)
        val mergedWrongDel = mergedLongMap(cloudBase.optJSONObject("wrongDeleted"), wrongDeleted)
        val mergedFavRe = mergedLongMap(cloudBase.optJSONObject("favRejoined"), favRejoined)
        val mergedWrongRe = mergedLongMap(cloudBase.optJSONObject("wrongRejoined"), wrongRejoined)
        val mergedMeta = mergedTombMeta()
        fun metaAt(kind: String, side: String, k: String): JSONObject? =
            mergedMeta.optJSONObject(kind + side)?.optJSONObject(k)
        val wrongByKey = linkedMapOf<String, JSONObject>()
        cloudBase.optJSONArray("wrong")?.let { arr -> for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            val k = o.optString("key")
            if (k.isNotEmpty() && !tombWinsWith(mergedWrongDel[k], mergedWrongRe[k],
                    metaAt("wrong", "Tomb", k), metaAt("wrong", "Rejoin", k),
                    o.optLong("updatedAt"))) wrongByKey[k] = o } }
        wrong.forEach { val o = wrongToJson(it); val k = o.optString("key")
            if (!tombWinsWith(mergedWrongDel[k], mergedWrongRe[k],
                    metaAt("wrong", "Tomb", k), metaAt("wrong", "Rejoin", k),
                    o.optLong("updatedAt"))) wrongByKey[k] = o }
        val wrongArr = JSONArray(); wrongByKey.values.forEach { wrongArr.put(it) }
        s.put("wrong", wrongArr)
        val favByKey = linkedMapOf<String, JSONObject>()
        cloudBase.optJSONArray("fav")?.let { arr -> for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            val k = o.optString("key")
            if (k.isNotEmpty() && !tombWinsWith(mergedFavDel[k], mergedFavRe[k],
                    metaAt("fav", "Tomb", k), metaAt("fav", "Rejoin", k),
                    o.optLong("updatedAt"))) favByKey[k] = o } }
        favs.forEach { val o = favToJson(it); val k = o.optString("key")
            val cur = favByKey[k]
            if (!tombWinsWith(mergedFavDel[k], mergedFavRe[k],
                    metaAt("fav", "Tomb", k), metaAt("fav", "Rejoin", k),
                    o.optLong("updatedAt")) &&
                (cur == null || o.optLong("updatedAt") >= cur.optLong("updatedAt"))) favByKey[k] = o }
        val favArr = JSONArray(); favByKey.values.forEach { favArr.put(it) }
        s.put("fav", favArr)
        s.put("favDeleted", JSONObject(mergedFavDel as Map<*, *>))
        s.put("wrongDeleted", JSONObject(mergedWrongDel as Map<*, *>))
        s.put("favRejoined", JSONObject(mergedFavRe as Map<*, *>))
        s.put("wrongRejoined", JSONObject(mergedWrongRe as Map<*, *>))
        val mergedReviewDel = mergedLongMap(cloudBase.optJSONObject("reviewDeleted"), reviewDeleted)
        val mergedReviewRe = mergedLongMap(cloudBase.optJSONObject("reviewRejoined"), reviewRejoined)
        s.put("reviewDeleted", JSONObject(mergedReviewDel as Map<*, *>))
        s.put("reviewRejoined", JSONObject(mergedReviewRe as Map<*, *>))
        s.put("tombMeta", mergedMeta)
        val essays = try { JSONObject(cloudBase.optJSONObject("essays")?.toString() ?: "{}") }
            catch (e: Exception) { JSONObject() }
        essayDrafts.forEach { (id, text) ->
            val prev = essays.optJSONObject(id) ?: JSONObject()
            val localAt = essayDraftAt[id] ?: 0L
            // 本机草稿比云端旧时不覆盖云端新草稿(防旧覆新);无时间戳的旧数据保持原行为
            if (localAt > 0 && prev.optLong("updatedAt") > localAt) return@forEach
            prev.put("text", text); prev.put("day", webDay())
            if (localAt > 0) prev.put("updatedAt", localAt)
            if (!prev.has("scores")) prev.put("scores", JSONObject.NULL)
            if (!prev.has("total")) prev.put("total", 0)
            if (!prev.has("max")) prev.put("max", 0)
            essays.put(id, prev)
        }
        s.put("essays", essays)
        val grades = try { JSONObject(cloudBase.optJSONObject("aiGrades")?.toString() ?: "{}") }
            catch (e: Exception) { JSONObject() }
        aiGrades.forEach { (id, g) ->
            try {
                val local = JSONObject(g)
                val cloud = grades.optJSONObject(id)
                // P0 aiGrades比updatedAt:本机旧批改不盖云端新批改
                if (cloud == null ||
                    local.optLong("updatedAt") >= cloud.optLong("updatedAt"))
                    grades.put(id, local)
            } catch (e: Exception) { }
        }
        s.put("aiGrades", grades)
        // 复测/错因/知识点/申论弱项/时政:此前不在快照里,换设备即丢;按key合并防旧覆新
        val reviewByKey = linkedMapOf<String, JSONObject>()
        cloudBase.optJSONArray("reviewQueue")?.let { arr -> for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            val k = o.optString("key")
            if (k.isNotEmpty() && !tombWinsWith(mergedReviewDel[k], mergedReviewRe[k],
                    metaAt("review", "Tomb", k), metaAt("review", "Rejoin", k),
                    o.optLong("updatedAt"))) reviewByKey[k] = o } }
        reviewQueue.forEach { r ->
            if (tombWinsWith(mergedReviewDel[r.key], mergedReviewRe[r.key],
                    metaAt("review", "Tomb", r.key), metaAt("review", "Rejoin", r.key),
                    0L)) return@forEach
            val o = JSONObject().apply {
                put("key", r.key); put("qid", r.qid); put("mod", r.module); put("s", r.stem)
                put("o", JSONArray(r.options)); put("a", r.answer); put("w", r.explain)
                put("d", r.material); put("step", r.step); put("next", r.next)
                put("errTag", r.errTag); put("kpId", r.kpId); put("exp", r.exp)
                put("seenAnswer", r.seenAnswer); put("subcat", r.subcat.ifEmpty { JSONObject.NULL })
                put("fsrs", JSONObject().put("s", 1).put("d", 5).put("last", webDay())
                    .put("due", JSONObject.NULL).put("reps", r.step).put("lapses", 0)
                    .put("state", "shadow")) }
            val cur = reviewByKey[r.key]
            // 本机 step 更高或 next 更晚视为更新;同档取本机(errTag/exp 可能刚回流);
            // 云端档位更高时保留云端,但把本机 exp/errTag 补进云端空缺,不丢一句话经验
            if (cur == null || r.step >= cur.optInt("step")) {
                if (cur != null && o.optString("exp").isEmpty()) o.put("exp", cur.optString("exp"))
                if (cur != null && o.optString("errTag").isEmpty()) o.put("errTag", cur.optString("errTag"))
                reviewByKey[r.key] = o
            } else {
                if (cur.optString("exp").isEmpty() && r.exp.isNotEmpty()) cur.put("exp", r.exp)
                if (cur.optString("errTag").isEmpty() && r.errTag.isNotEmpty()) cur.put("errTag", r.errTag)
            }
        }
        val reviewArr = JSONArray(); reviewByKey.values.forEach { reviewArr.put(it) }
        s.put("reviewQueue", reviewArr)
        val errObj = try { JSONObject(cloudBase.optJSONObject("errTags")?.toString() ?: "{}") }
            catch (e: Exception) { JSONObject() }
        errTags.forEach { (k, v) -> errObj.put(k, maxOf(errObj.optInt(k), v)) }
        s.put("errTags", errObj)
        val kpObj = try { JSONObject(cloudBase.optJSONObject("kpStats")?.toString() ?: "{}") }
            catch (e: Exception) { JSONObject() }
        kpStats.forEach { (k, v) ->
            val cur = kpObj.optJSONObject(k)
            if (cur == null || v.first >= cur.optInt("attempts"))
                kpObj.put(k, JSONObject().put("attempts", v.first).put("correct", v.second))
        }
        s.put("kpStats", kpObj)
        val weakObj = try { JSONObject(cloudBase.optJSONObject("essayWeak")?.toString() ?: "{}") }
            catch (e: Exception) { JSONObject() }
        essayWeak.forEach { (k, v) -> weakObj.put(k, v) }
        s.put("essayWeak", weakObj)
        val szArr = JSONArray()
        szHistory.forEach { szArr.put(JSONObject().put("day", it.first)
            .put("score", it.second).put("total", it.third)) }
        val cloudSz = cloudBase.optJSONArray("szHistory")
        s.put("szHistory", if (cloudSz != null && cloudSz.length() > szArr.length()) cloudSz else szArr)
        s.put("szWrongs", JSONArray(szWrongs))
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
        // v90 mockHistory并集(day|id|score|total去重,上限50)
        val mhMap = linkedMapOf<String, JSONObject>()
        cloudBase.optJSONArray("mockHistory")?.let { arr -> for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            mhMap[o.optString("day") + "|" + o.optString("id") + "|" + o.optInt("score") + "|" + o.optInt("total")] = o } }
        mockHistory.forEach { val o = mockHistToJson(it)
            mhMap[o.optString("day") + "|" + o.optString("id") + "|" + o.optInt("score") + "|" + o.optInt("total")] = o }
        val mh = JSONArray(); mhMap.values.toList().takeLast(50).forEach { mh.put(it) }
        s.put("mockHistory", mh)
        // P0 mockProgress:null不盖云端(除非显式清除标记更新);双有比updatedAt
        val localMp: JSONObject? = mockProgressJson?.let {
            try { JSONObject(it) } catch (e: Exception) { null }
        }
        val cloudMp = cloudBase.optJSONObject("mockProgress")
        val clearedAt = prefs.getLong("mock-progress-cleared-at", 0L)
        when {
            localMp != null && cloudMp != null &&
                cloudMp.optLong("updatedAt") > localMp.optLong("updatedAt") ->
                s.put("mockProgress", cloudMp)
            localMp != null -> s.put("mockProgress", localMp)
            cloudMp != null && clearedAt > 0 &&
                clearedAt >= cloudMp.optLong("updatedAt") ->
                s.put("mockProgress", JSONObject.NULL)
            cloudMp != null -> s.put("mockProgress", cloudMp)
            else -> s.put("mockProgress", JSONObject.NULL)
        }
        fullReviewJson?.let {
            try { s.put("fullExamReview", JSONObject(it)) } catch (e: Exception) { }
        }
        // v60 每日范文按日期合并,冲突取较新,seen/imitated 取大
        val deObj = try { JSONObject(cloudBase.optJSONObject("dailyEssay")?.toString() ?: "{}") }
            catch (e: Exception) { JSONObject() }
        dailyEssay.keys().forEach { k ->
            val local = dailyEssay.optJSONObject(k) ?: return@forEach
            val cloud = deObj.optJSONObject(k)
            if (cloud == null || local.optLong("updatedAt") >= cloud.optLong("updatedAt")) {
                val merged = try { JSONObject(local.toString()) } catch (e: Exception) { local }
                if (cloud != null) {
                    merged.put("seen", maxOf(local.optLong("seen"), cloud.optLong("seen")))
                    merged.put("imitated", maxOf(local.optLong("imitated"), cloud.optLong("imitated")))
                }
                deObj.put(k, merged)
            }
        }
        s.put("dailyEssay", deObj)
        val checkinObj = try { JSONObject(cloudBase.optJSONObject("checkins")?.toString() ?: "{}") }
            catch (e: Exception) { JSONObject() }
        checkins.forEach { d ->
            val parts = d.split("-")
            val web = if (parts.size == 3)
                "${parts[0]}-${parts[1].toIntOrNull() ?: 1}-${parts[2].toIntOrNull() ?: 1}" else d
            checkinObj.put(web, true)
        }
        s.put("checkins", checkinObj)
        s.put("teach5", mergeTeach5(cloudBase.optJSONObject("teach5"), teach5))
        // v90/v91/v92:未知字段已由cloudBase透传;以下已知字段显式合并
        s.put("schema", 3); s.put("schemaVersion", maxOf(6, cloudBase.optInt("schemaVersion")))
        s.put("revision", maxOf(localRevision, cloudBase.optInt("revision")))
        s.put("writerId", writerId())
        // P0 mockDiag比revision(次updatedAt/day),本机旧诊断不盖云端新诊断;null不盖
        val localDiag: JSONObject? = mockDiag
        val cloudDiag = cloudBase.optJSONObject("mockDiag")
        when {
            localDiag != null && cloudDiag != null ->
                s.put("mockDiag", if (diagNewer(cloudDiag, localDiag)) cloudDiag else localDiag)
            localDiag != null -> s.put("mockDiag", localDiag)
            cloudDiag != null -> s.put("mockDiag", cloudDiag)
            else -> s.put("mockDiag", JSONObject.NULL)
        }
        val coachData = teach5.optJSONObject("coach")
        if (coachData != null && coachData.length() > 0) {
            val raw = coachData.toString(); var hh = 5381
            for (c in raw) hh = ((hh shl 5) + hh + c.code)
            val hash = "h" + (hh.toLong() and 0xFFFFFFFFL).toString(36)
            val prev = cloudBase.optJSONObject("coachBackup")
            s.put("coachBackup", if (prev != null && prev.optString("hash") == hash) prev
                else JSONObject().put("ts", teach5.optLong("updatedAt")).put("hash", hash)
                    .put("data", JSONObject().put("lessons", coachData)))
        } else if (!s.has("coachBackup")) s.put("coachBackup", JSONObject.NULL)
        val confMap = linkedMapOf<String, JSONObject>()
        cloudBase.optJSONArray("syncConflicts")?.let { arr -> for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue; confMap[o.optLong("ts").toString()] = o } }
        for (i in 0 until syncConflicts.length()) {
            val o = syncConflicts.optJSONObject(i) ?: continue; confMap[o.optLong("ts").toString()] = o }
        val confArr = JSONArray(); confMap.values.toList().takeLast(20).forEach { confArr.put(it) }
        s.put("syncConflicts", confArr)
        val evMap = linkedMapOf<String, JSONObject>()
        cloudBase.optJSONArray("attemptEvents")?.let { arr -> for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue; if (o.optString("id").isNotEmpty()) evMap[o.optString("id")] = o } }
        for (i in 0 until attemptEvents.length()) {
            val o = attemptEvents.optJSONObject(i) ?: continue; if (o.optString("id").isNotEmpty()) evMap[o.optString("id")] = o }
        val evArr = JSONArray()
        evMap.values.sortedBy { it.optLong("ts") }.takeLast(2000).forEach { evArr.put(it) }
        s.put("attemptEvents", evArr)
        val kpMerged = try { JSONObject(cloudBase.optJSONObject("kpState")?.toString() ?: "{}") }
            catch (e: Exception) { JSONObject() }
        kpState.keys().forEach { k ->
            val local = kpState.optJSONObject(k); val cloud = kpMerged.optJSONObject(k)
            if (local != null && (cloud == null || local.optLong("updatedAt") >= cloud.optLong("updatedAt")))
                kpMerged.put(k, local)
        }
        s.put("kpState", kpMerged)
        val qaMerged = try { JSONObject(cloudBase.optJSONObject("qualityAudit")?.toString() ?: "{}") }
            catch (e: Exception) { JSONObject() }
        qualityAudit.keys().forEach { k ->
            val local = qualityAudit.optJSONObject(k); val cloud = qaMerged.optJSONObject(k)
            if (local != null && (cloud == null || local.optLong("ts") >= cloud.optLong("ts")))
                qaMerged.put(k, local)
        }
        s.put("qualityAudit", qaMerged)
        val ciMerged = try { JSONObject(cloudBase.optJSONObject("coachIngested")?.toString() ?: "{}") }
            catch (e: Exception) { JSONObject() }
        coachIngested.keys().forEach { k ->
            val local = coachIngested.optJSONObject(k) ?: return@forEach
            val cloud = ciMerged.optJSONObject(k)
            if (cloud == null) ciMerged.put(k, local) else {
                listOf("causes", "notes", "errTags").forEach { f ->
                    cloud.put(f, maxOf(cloud.optInt(f), local.optInt(f))) }
                ciMerged.put(k, cloud)
            }
        }
        s.put("coachIngested", ciMerged)
        s.put("fsrsMode", "shadow")
        // v92二稿记录:新名essayDraftRecs+旧名essayDrafts双写双读(对象值);草稿文本仍在essays
        val edMerged = try { JSONObject(cloudBase.optJSONObject("essayDraftRecs")?.toString() ?: "{}") }
            catch (e: Exception) { JSONObject() }
        cloudBase.optJSONObject("essayDrafts")?.let { legacy ->
            legacy.keys().forEach { k ->
                val cv = legacy.optJSONObject(k) ?: return@forEach
                val cur = edMerged.optJSONObject(k)
                if (cur == null || cv.optLong("updatedAt") > cur.optLong("updatedAt"))
                    edMerged.put(k, cv)
            }
        }
        essayDraftRecs.keys().forEach { k ->
            val local = essayDraftRecs.optJSONObject(k); val cloud = edMerged.optJSONObject(k)
            if (local != null && (cloud == null || local.optLong("updatedAt") >= cloud.optLong("updatedAt")))
                edMerged.put(k, local)
        }
        s.put("essayDraftRecs", edMerged)
        s.put("essayDrafts", try { JSONObject(edMerged.toString()) }
            catch (e: Exception) { edMerged })
        // essayDue 合并:按 id 取 step 高者,同 step 取 updatedAt 新者(销项靠 graded 记录不回流旧条目:
        // 本机已销项而云端仍有旧条目时,以 essayDraftRecs graded 态拦截,不复活)
        val dueById = linkedMapOf<String, JSONObject>()
        cloudBase.optJSONArray("essayDue")?.let { arr ->
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                if (o.optString("id").isNotEmpty()) dueById[o.optString("id")] = o
            }
        }
        for (i in 0 until essayDue.length()) {
            val o = essayDue.optJSONObject(i) ?: continue
            val id = o.optString("id"); if (id.isEmpty()) continue
            val cur = dueById[id]
            if (cur == null || o.optInt("step") > cur.optInt("step") ||
                (o.optInt("step") == cur.optInt("step") &&
                    o.optLong("updatedAt") >= cur.optLong("updatedAt")))
                dueById[id] = o
        }
        val dueArr = JSONArray()
        dueById.values.forEach { o ->
            val rec = edMerged.optJSONObject(o.optString("id"))
            val graded = rec?.optString("state") == "graded"
            val g2 = rec?.optJSONObject("grade2")
            val ratio2 = if (g2 != null && g2.optInt("max") > 0)
                g2.optDouble("total") / g2.optInt("max") else -1.0
            if (!(graded && ratio2 >= 0.7)) dueArr.put(o)
        }
        s.put("essayDue", dueArr)
        s.put("checkedIn", checkedToday)
        s.put("day", webDay())
        return s
    }
    private fun stateHash(state: JSONObject = snapshotState()): String {
        val copy = try { JSONObject(state.toString()) } catch (e: Exception) { state }
        copy.remove("revision"); copy.remove("day"); copy.remove("mockProgress")
        val str = copy.toString()
        var h = 5381
        for (c in str) h = ((h shl 5) + h + c.code)
        return "h" + (h.toLong() and 0xFFFFFFFFL).toString(36) + ":" + str.length
    }
    private fun localEmpty(): Boolean =
        lessonPassed.isEmpty() && wrong.isEmpty() && favs.isEmpty() &&
            essayDrafts.isEmpty() && doneCount == 0 && mockHistory.isEmpty()

    private fun applyCloudState(rawState: JSONObject) {
        val state = migrateState(rawState)
        state.optJSONObject("favDeleted")?.let { o ->
            o.keys().forEach { k -> favDeleted[k] = maxOf(favDeleted[k] ?: 0, o.optLong(k)) } }
        state.optJSONObject("wrongDeleted")?.let { o ->
            o.keys().forEach { k -> wrongDeleted[k] = maxOf(wrongDeleted[k] ?: 0, o.optLong(k)) } }
        state.optJSONObject("reviewDeleted")?.let { o ->
            o.keys().forEach { k -> reviewDeleted[k] = maxOf(reviewDeleted[k] ?: 0, o.optLong(k)) } }
        state.optJSONObject("favRejoined")?.let { o ->
            o.keys().forEach { k -> favRejoined[k] = maxOf(favRejoined[k] ?: 0, o.optLong(k)) } }
        state.optJSONObject("wrongRejoined")?.let { o ->
            o.keys().forEach { k -> wrongRejoined[k] = maxOf(wrongRejoined[k] ?: 0, o.optLong(k)) } }
        state.optJSONObject("reviewRejoined")?.let { o ->
            o.keys().forEach { k -> reviewRejoined[k] = maxOf(reviewRejoined[k] ?: 0, o.optLong(k)) } }
        state.optJSONObject("tombMeta")?.let { cloudMeta ->
            cloudMeta.keys().forEach { bucket ->
                val cb = cloudMeta.optJSONObject(bucket) ?: return@forEach
                val lb = metaBucket(bucket.removeSuffix("Tomb").removeSuffix("Rejoin"),
                    if (bucket.endsWith("Tomb")) "Tomb" else "Rejoin")
                cb.keys().forEach { k ->
                    val cv = cb.optJSONObject(k) ?: return@forEach
                    val lv = lb.optJSONObject(k)
                    if (lv == null || cv.optLong("ts") > lv.optLong("ts")) lb.put(k, cv)
                }
            }
        }
        saveDeleted()
        favs = favs.filter { !tombWins("fav", it.key, it.updatedAt) }
        wrong = wrong.filter { !tombWins("wrong", it.key) }
        reviewQueue = reviewQueue.filter { !tombWins("review", it.key) }
        // v90/v91/v92合并:revision/mockDiag/冲突/账本/kpState/审核/coach去重/二稿
        localRevision = maxOf(localRevision, state.optInt("revision"))
        prefs.edit().putInt("sync-revision", localRevision).apply()
        state.optJSONObject("mockDiag")?.let { cloud ->
            val localDiag: JSONObject? = mockDiag
            if (localDiag == null || diagNewer(cloud, localDiag) ||
                (!diagNewer(localDiag, cloud) &&
                    cloud.optString("day") >= localDiag.optString("day")))
                mockDiag = cloud
        }
        state.optJSONArray("syncConflicts")?.let { arr ->
            if (arr.length() > syncConflicts.length()) {
                val out = JSONArray(); val from = maxOf(0, arr.length() - 20)
                for (i in from until arr.length()) out.put(arr.opt(i))
                syncConflicts = out
            }
        }
        state.optJSONArray("attemptEvents")?.let { arr ->
            val map = linkedMapOf<String, JSONObject>()
            for (i in 0 until attemptEvents.length()) {
                val o = attemptEvents.optJSONObject(i) ?: continue
                if (o.optString("id").isNotEmpty()) map[o.optString("id")] = o }
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                if (o.optString("id").isNotEmpty() && o.optString("id") !in map) map[o.optString("id")] = o }
            val out = JSONArray()
            map.values.sortedBy { it.optLong("ts") }.takeLast(2000).forEach { out.put(it) }
            attemptEvents = out
        }
        state.optJSONObject("kpState")?.let { cloud ->
            cloud.keys().forEach { k ->
                val cv = cloud.optJSONObject(k); val lv = kpState.optJSONObject(k)
                if (cv != null && (lv == null || cv.optLong("updatedAt") >= lv.optLong("updatedAt")))
                    kpState.put(k, cv)
            }
            kpState = try { JSONObject(kpState.toString()) } catch (e: Exception) { kpState }
        }
        state.optJSONObject("qualityAudit")?.let { cloud ->
            cloud.keys().forEach { k ->
                val cv = cloud.optJSONObject(k); val lv = qualityAudit.optJSONObject(k)
                if (cv != null && (lv == null || cv.optLong("ts") >= lv.optLong("ts")))
                    qualityAudit.put(k, cv)
            }
            qualityAudit = try { JSONObject(qualityAudit.toString()) } catch (e: Exception) { qualityAudit }
        }
        state.optJSONObject("coachIngested")?.let { cloud ->
            cloud.keys().forEach { k ->
                val cv = cloud.optJSONObject(k) ?: return@forEach
                val lv = coachIngested.optJSONObject(k)
                if (lv == null) coachIngested.put(k, cv) else {
                    listOf("causes", "notes", "errTags").forEach { f ->
                        lv.put(f, maxOf(lv.optInt(f), cv.optInt(f))) }
                    coachIngested.put(k, lv)
                }
            }
            coachIngested = try { JSONObject(coachIngested.toString()) } catch (e: Exception) { coachIngested }
        }
        // 二稿双读:新名essayDraftRecs优先,旧名essayDrafts(对象值)兼容
        val essayRecsCloud = state.optJSONObject("essayDraftRecs")
            ?: state.optJSONObject("essayDrafts")
        essayRecsCloud?.let { cloud ->
            cloud.keys().forEach { k ->
                val cv = cloud.optJSONObject(k) ?: return@forEach // 旧字符串草稿不覆盖二稿记录
                val lv = essayDraftRecs.optJSONObject(k)
                if (lv == null || cv.optLong("updatedAt") >= lv.optLong("updatedAt"))
                    essayDraftRecs.put(k, cv)
            }
            essayDraftRecs = try { JSONObject(essayDraftRecs.toString()) } catch (e: Exception) { essayDraftRecs }
        }
        // essayDue 云合并:step 高者胜,同 step updatedAt 新者胜;graded>=70% 不复活
        state.optJSONArray("essayDue")?.let { arr ->
            for (i in 0 until arr.length()) {
                val cv = arr.optJSONObject(i) ?: continue
                val id = cv.optString("id"); if (id.isEmpty()) continue
                val rec = essayDraftRecs.optJSONObject(id)
                val g2 = rec?.optJSONObject("grade2")
                val ratio2 = if (g2 != null && g2.optInt("max") > 0)
                    g2.optDouble("total") / g2.optInt("max") else -1.0
                if (rec?.optString("state") == "graded" && ratio2 >= 0.7) continue
                val lv = essayDueEntry(id)
                if (lv == null || cv.optInt("step") > lv.optInt("step") ||
                    (cv.optInt("step") == lv.optInt("step") &&
                        cv.optLong("updatedAt") >= lv.optLong("updatedAt")))
                    putEssayDue(try { JSONObject(cv.toString()) } catch (e: Exception) { cv })
            }
        }
        // coachBackup恢复:本机一对一带练为空才恢复,防覆盖本机新进度
        state.optJSONObject("coachBackup")?.optJSONObject("data")?.optJSONObject("lessons")?.let { lessons ->
            val coach = teach5.optJSONObject("coach")
            if (coach == null || coach.length() == 0) {
                teach5.put("coach", lessons); writeFile("teach5.json", teach5.toString())
                teach5 = try { JSONObject(teach5.toString()) } catch (e: Exception) { teach5 }
            }
        }
        saveGov()
        cloudBase = state
        writeFile("cloud-base.json", state.toString())
        // v60 每日范文云合并:冲突取较新,seen/imitated 取大
        state.optJSONObject("dailyEssay")?.let { cloudDe ->
            val merged = try { JSONObject(dailyEssay.toString()) } catch (e: Exception) { JSONObject() }
            cloudDe.keys().forEach { k ->
                val cloud = cloudDe.optJSONObject(k) ?: return@forEach
                val local = merged.optJSONObject(k)
                if (local == null || cloud.optLong("updatedAt") >= local.optLong("updatedAt")) {
                    val m = try { JSONObject(cloud.toString()) } catch (e: Exception) { cloud }
                    if (local != null) {
                        m.put("seen", maxOf(local.optLong("seen"), cloud.optLong("seen")))
                        m.put("imitated", maxOf(local.optLong("imitated"), cloud.optLong("imitated")))
                    }
                    merged.put(k, m)
                }
            }
            dailyEssay = merged
            writeFile("daily-essay.json", merged.toString())
        }
        // GPT教学五项:按分区条目 updatedAt 合并,旧云端无 teach5 则保留本机
        state.optJSONObject("teach5")?.let { cloudT5 ->
            teach5 = mergeTeach5(teach5, cloudT5)
            writeFile("teach5.json", teach5.toString())
        }
        // 反复学轮次同步：云端轮次更高则整轮采用；同轮取并集；更低忽略
        state.optJSONObject("repeat")?.let { r ->
            val cloudRound = r.optInt("round", 1).coerceAtLeast(1)
            val cloudPassed = r.optJSONObject("passed")?.let { p ->
                p.keys().asSequence().filter { p.optBoolean(it) }.toSet() } ?: emptySet()
            val cloudBest = r.optJSONObject("best")?.let { b ->
                b.keys().asSequence().associateWith { k ->
                    val v = b.optJSONObject(k); (v?.optInt("score") ?: 0) to (v?.optInt("total") ?: 0) }
            } ?: emptyMap()
            when {
                cloudRound > lessonRound -> {
                    lessonRound = cloudRound; roundPassed = cloudPassed; roundBest = cloudBest
                    saveRound()
                }
                cloudRound == lessonRound -> {
                    roundPassed = roundPassed + cloudPassed
                    cloudBest.forEach { (k, v) ->
                        val cur = roundBest[k]
                        if (cur == null || v.first > cur.first) roundBest = roundBest + (k to v)
                    }
                    saveRound()
                }
            }
        }
        state.optJSONObject("passed")?.let { p ->
            val add = p.keys().asSequence().filter { p.optBoolean(it) }.toSet()
            if (add.isNotEmpty()) {
                lessonPassed = lessonPassed + add
                prefs.edit().putStringSet("lessonPassed", lessonPassed).apply()
                // 旧版云进度（只有 passed、没 repeat）算第 1 轮；已开新轮后不再回填本轮
                if (lessonRound == 1) {
                    roundPassed = roundPassed + add.filter {
                        it.matches(Regex("L([1-9]|[1-5][0-9]|6[0-6])")) }
                    saveRound()
                }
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
        state.optJSONArray("log")?.let { cloudLog ->
            // P0 log事件并集(与snapshot同键),不再谁长用谁
            val map = linkedMapOf<String, JSONObject>()
            for (i in 0 until logJson.length()) {
                val o = logJson.optJSONObject(i) ?: continue
                map[o.optString("name") + "|" + o.optString("day") + "|" +
                    o.optInt("score") + "|" + o.optInt("total")] = o
            }
            for (i in 0 until cloudLog.length()) {
                val o = cloudLog.optJSONObject(i) ?: continue
                map[o.optString("name") + "|" + o.optString("day") + "|" +
                    o.optInt("score") + "|" + o.optInt("total")] = o
            }
            fun dayKey(o: JSONObject): Int {
                val parts = o.optString("day").split("-")
                return if (parts.size == 3)
                    (parts[0].toIntOrNull() ?: 0) * 10000 +
                        (parts[1].toIntOrNull() ?: 0) * 100 +
                        (parts[2].toIntOrNull() ?: 0)
                else 0
            }
            val out = JSONArray()
            map.values.sortedByDescending { dayKey(it) }.take(200)
                .forEach { out.put(it) }
            logJson = out
            prefs.edit().putString("sync-log", out.toString()).apply()
        }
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
                        key, o.optString("src"), o.optInt("lastPicked", -1),
                        o.optString("errTag"), o.optString("kpId"), o.optString("exp"),
                        o.optBoolean("seenAnswer"), o.optString("subcat"))
                    if (tombWins("wrong", key)) continue
                    val cur = byKey[key]
                    if (cur == null) byKey[key] = item
                    else if (item.wrongCount > cur.wrongCount) byKey[key] = item.copy(
                        errTag = item.errTag.ifEmpty { cur.errTag },
                        kpId = item.kpId.ifEmpty { cur.kpId },
                        exp = item.exp.ifEmpty { cur.exp })
                    else if (cur.errTag.isEmpty() || cur.kpId.isEmpty() || cur.exp.isEmpty())
                        byKey[key] = cur.copy(errTag = cur.errTag.ifEmpty { item.errTag },
                            kpId = cur.kpId.ifEmpty { item.kpId },
                            exp = cur.exp.ifEmpty { item.exp })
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
                    if (tombWins("fav", key, item.updatedAt)) continue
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
                val obj = e.optJSONObject(id)
                val text = obj?.optString("text") ?: ""
                val cloudAt = obj?.optLong("updatedAt") ?: 0L
                val localAt = essayDraftAt[id] ?: 0L
                // 有时间戳按时间戳(短的新稿也能赢);旧数据无戳才按长度兜底
                val take = if (cloudAt > 0 || localAt > 0) cloudAt > localAt
                    else text.length > (essayDrafts[id]?.length ?: 0)
                if (take && text.isNotEmpty()) {
                    essayDrafts = essayDrafts + (id to text); changed = true
                    if (cloudAt > 0) essayDraftAt[id] = cloudAt
                }
            }
            if (changed) {
                saveStringMap("essay-drafts.json", essayDrafts)
                writeFile("essay-draft-at.json", JSONObject(essayDraftAt as Map<*, *>).toString())
            }
        }
        state.optJSONObject("aiGrades")?.let { g ->
            var changed = false
            g.keys().forEach { id ->
                val cloud = g.optJSONObject(id) ?: return@forEach
                val localAt = try { JSONObject(aiGrades[id] ?: "{}").optLong("updatedAt") }
                    catch (e: Exception) { 0L }
                if (id !in aiGrades || cloud.optLong("updatedAt") > localAt) {
                    aiGrades = aiGrades + (id to cloud.toString()); changed = true
                }
            }
            if (changed) saveStringMap("ai-grades.json", aiGrades)
        }
        // 复测/错因/知识点/弱项/时政合并(云端新字段,旧云端没有则跳过)
        state.optJSONArray("reviewQueue")?.let { arr ->
            val byKey = reviewQueue.associateBy { it.key }.toMutableMap()
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                val optsArr = o.optJSONArray("o") ?: continue
                val item = ReviewItem(o.optString("key"), o.optInt("qid"), o.optString("mod"),
                    o.optString("s"), (0 until optsArr.length()).map { optsArr.optString(it) },
                    o.optInt("a"), o.optString("w"), o.optString("d"),
                    o.optInt("step"), o.optString("next"), o.optString("errTag"), o.optString("kpId"),
                    o.optString("exp"), o.optBoolean("seenAnswer"), o.optString("subcat"))
                if (item.key.isEmpty() || tombWins("review", item.key)) continue
                val cur = byKey[item.key]
                if (cur == null) byKey[item.key] = item
                else if (item.step > cur.step) byKey[item.key] = item.copy(
                    errTag = item.errTag.ifEmpty { cur.errTag },
                    kpId = item.kpId.ifEmpty { cur.kpId },
                    exp = item.exp.ifEmpty { cur.exp })
                else if (cur.exp.isEmpty() || cur.errTag.isEmpty())
                    byKey[item.key] = cur.copy(errTag = cur.errTag.ifEmpty { item.errTag },
                        exp = cur.exp.ifEmpty { item.exp })
            }
            reviewQueue = byKey.values.toList(); saveReview()
        }
        state.optJSONObject("errTags")?.let { o ->
            val m = errTags.toMutableMap()
            o.keys().forEach { k -> m[k] = maxOf(m[k] ?: 0, o.optInt(k)) }
            errTags = m; writeFile("err-tags.json", JSONObject(m as Map<*, *>).toString())
        }
        state.optJSONObject("kpStats")?.let { o ->
            val m = kpStats.toMutableMap()
            o.keys().forEach { k ->
                val v = o.optJSONObject(k) ?: return@forEach
                val cur = m[k]
                if (cur == null || v.optInt("attempts") > cur.first)
                    m[k] = v.optInt("attempts") to v.optInt("correct")
            }
            kpStats = m; saveKpStats()
        }
        state.optJSONObject("essayWeak")?.let { o ->
            val m = essayWeak.toMutableMap()
            o.keys().forEach { k -> if (k !in m) m[k] = o.optString(k) }
            essayWeak = m; saveStringMap("essay-weak.json", essayWeak)
        }
        state.optJSONArray("szHistory")?.let { arr ->
            if (arr.length() > szHistory.size) {
                val list = (0 until arr.length()).mapNotNull { i ->
                    val o = arr.optJSONObject(i) ?: return@mapNotNull null
                    Triple(o.optString("day"), o.optInt("score"), o.optInt("total")) }
                szHistory = list
                prefs.edit().putString("sz-history", arr.toString()).apply()
            }
        }
        state.optJSONArray("szWrongs")?.let { arr ->
            if (arr.length() > 0) {
                szWrongs = (szWrongs + (0 until arr.length()).map { arr.optInt(it) }).distinct()
                prefs.edit().putString("sz-wrongs", JSONArray(szWrongs).toString()).apply()
            }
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
            val map = linkedMapOf<String, JSONObject>()
            mockHistory.forEach { val o = mockHistToJson(it)
                map[o.optString("day") + "|" + o.optString("id") + "|" + o.optInt("score") + "|" + o.optInt("total")] = o }
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                map[o.optString("day") + "|" + o.optString("id") + "|" + o.optInt("score") + "|" + o.optInt("total")] = o }
            val out = JSONArray(); map.values.toList().takeLast(50).forEach { out.put(it) }
            writeFile("mock-history.json", out.toString())
            mockHistory = loadMockHistory()
        }
        state.optJSONObject("mockProgress")?.let { cloudMp ->
            val localMp: JSONObject? = mockProgressJson?.let {
                try { JSONObject(it) } catch (e: Exception) { null }
            }
            val clearedAt = prefs.getLong("mock-progress-cleared-at", 0L)
            val clearedWins = localMp == null && clearedAt > 0 &&
                clearedAt >= cloudMp.optLong("updatedAt")
            if (!clearedWins && (localMp == null ||
                    cloudMp.optLong("updatedAt") > localMp.optLong("updatedAt"))) {
                // 直接落盘不走saveMockProgress,避免刷新updatedAt冒充新进度
                mockProgressJson = cloudMp.toString()
                writeFile("mock-progress.json", cloudMp.toString())
            }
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

    // P0同步前快照:保留3份(sync-backup-1最新),同步出问题可人工回滚本机state
    private fun backupSyncSnapshot(reason: String) {
        try {
            for (i in 3 downTo 2) {
                val src = File(dir, "sync-backup-${i - 1}.json")
                val dst = File(dir, "sync-backup-$i.json")
                if (src.exists()) {
                    if (dst.exists()) dst.delete()
                    src.renameTo(dst)
                }
            }
            writeFile("sync-backup-1.json", JSONObject()
                .put("at", System.currentTimeMillis()).put("reason", reason)
                .put("writerId", writerId()).put("revision", localRevision)
                .put("state", snapshotState()).toString())
        } catch (e: Exception) { }
    }
    private class SyncAbort(message: String) : Exception(message)
    // 严格GET云端行:任何失败(网络/HTTP/解析/state非对象)抛错熔断,绝不当空云端整行覆盖。
    // 返回null仅表示GET成功且确无此行。
    private suspend fun fetchCloudRow(): JSONObject? = withContext(Dispatchers.IO) {
        // v140: 网络+大JSON解析都在IO,不占主线程;合并仍回主线程串行(JSONObject非线程安全)
        val text = httpGet("$SUPABASE_URL/rest/v1/kaogong_progress?id=eq.${syncRowId()}&select=state,updated_at",
            sbHeaders(), 20000)
        val rows = try { JSONArray(text) } catch (e: Exception) {
            throw SyncAbort("云端响应解析失败，已熔断不覆盖")
        }
        if (rows.length() == 0) null
        else {
            val row = rows.optJSONObject(0) ?: throw SyncAbort("云端行异常，已熔断不覆盖")
            if (row.optJSONObject("state") == null)
                throw SyncAbort("云端state异常，已熔断不覆盖")
            row
        }
    }

    // v147:云同步整体移 IO 线程(旧版 snapshotState/stateHash/applyCloudState
    // 全量序列化在主线程,是卡顿/闪退路径);syncMutex 串行化 pull/push,
    // 内部互调走 Body 版不重复加锁。自动同步默认关,手动同步才跑。
    private val syncMutex = Mutex()
    suspend fun cloudPull() {
        syncMutex.withLock { withContext(Dispatchers.IO) { cloudPullBody() } }
    }
    private suspend fun cloudPullBody() {
        if (supabaseKey.isEmpty()) { syncStatus = "未配置"; syncNote = "在「我的」里云同步已内置（一般不用填） 后自动同步"; return }
        if (!syncBusy.compareAndSet(false, true)) { markDirty(); return }
        syncStatus = "同步中…"
        var needPush = false
        try {
            val row = fetchCloudRow()
            if (row == null) {
                needPush = true
            } else {
                val cloudAt = row.optString("updated_at")
                val cloudState = row.optJSONObject("state")
                    ?: throw SyncAbort("云端state异常，已熔断不覆盖")
                val localClean = (lastHash.isNotEmpty() && stateHash() == lastHash) ||
                    (lastSyncAt == null && localEmpty())
                val prevAt: String? = lastSyncAt
                when {
                    !localClean -> {
                        val conf = JSONArray()
                        val from = maxOf(0, syncConflicts.length() - 19)
                        for (i in from until syncConflicts.length())
                            conf.put(syncConflicts.opt(i))
                        conf.put(JSONObject().put("ts", System.currentTimeMillis())
                            .put("day", webDay()).put("writerId", writerId())
                            .put("cloudAt", cloudAt)
                            .put("revision", cloudState.optInt("revision")))
                        syncConflicts = conf; saveGov()
                        backupSyncSnapshot("pre-pull-merge")
                        applyCloudState(cloudState)
                        needPush = true
                    }
                    cloudAt.isNotEmpty() && prevAt != null && cloudAt <= prevAt -> {
                        syncStatus = "已同步"; syncNote = "云端与本机一致"
                    }
                    else -> {
                        backupSyncSnapshot("pre-pull")
                        applyCloudState(cloudState)
                        lastSyncAt = cloudAt; lastHash = stateHash()
                        prefs.edit().putString("sync-last-at", lastSyncAt)
                            .putString("sync-last-hash", lastHash).apply()
                        syncStatus = "已同步"; syncNote = "已拉取云端进度"
                    }
                }
            }
        } catch (e: SyncAbort) {
            syncStatus = "同步失败"; syncNote = e.message ?: "已熔断不覆盖"
        } catch (e: HttpError) {
            syncStatus = if (e.code == 404) "云端表未建" else "同步失败"
            syncNote = "本机进度不受影响，未覆盖云端，联网后点「立即同步」重试（${e.code}）"
        } catch (e: Exception) {
            syncStatus = "离线 · 仅本机进度"; syncNote = "联网后会自动同步，未覆盖云端"
        } finally { syncBusy.set(false) }
        if (needPush) cloudPushBody(force = true)
    }

    // P0 CAS推送:GET合并后以updated_at为条件PATCH,0行=并发冲突,重GET合并重试上限3次;
    // GET失败全程熔断不整行覆盖;无行时普通INSERT(并发插入409则重试走CAS)。
    suspend fun cloudPush(force: Boolean = false) {
        syncMutex.withLock { withContext(Dispatchers.IO) { cloudPushBody(force) } }
    }
    private suspend fun cloudPushBody(force: Boolean = false) {
        if (supabaseKey.isEmpty()) { syncStatus = "未配置"; return }
        if (!syncBusy.compareAndSet(false, true)) { markDirty(); return }
        val h = stateHash()
        if (!force && h == lastHash && lastSyncAt != null) {
            syncStatus = "已同步"; syncBusy.set(false); return }
        syncStatus = "同步中…"
        try {
            backupSyncSnapshot("pre-push")
            var attempt = 0
            while (attempt < 3) {
                attempt++
                val row = fetchCloudRow()
                val now = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US)
                    .apply { timeZone = java.util.TimeZone.getTimeZone("UTC") }
                    .format(Date())
                if (row == null) {
                    val sent = snapshotState()
                    sent.put("revision",
                        maxOf(localRevision, sent.optInt("revision")) + 1)
                    val sentHash = stateHash(sent)
                    val body = JSONObject().put("id", syncRowId())
                        .put("state", sent).put("updated_at", now).toString()
                    try {
                        withContext(Dispatchers.IO) {
                            httpPostJson("$SUPABASE_URL/rest/v1/kaogong_progress",
                                sbHeaders() + ("Prefer" to "return=minimal"),
                                body, 30000)
                        }
                    } catch (e: HttpError) {
                        if (e.code == 409 && attempt < 3) continue
                        throw e
                    }
                    finishPush(sent, sentHash, now)
                    return
                }
                val cloudAt = row.optString("updated_at")
                val cloudState = row.optJSONObject("state")
                    ?: throw SyncAbort("云端state异常，已熔断不覆盖")
                val cloudRev = cloudState.optInt("revision")
                applyCloudState(cloudState)
                val sent = snapshotState()
                sent.put("revision", maxOf(localRevision, cloudRev) + 1)
                val sentHash = stateHash(sent)
                val body = JSONObject().put("state", sent)
                    .put("updated_at", now).toString()
                // CAS双条件:updated_at+state.revision(任一被并发改动即0行重试);
                // 旧state无revision时只用updated_at,两者皆无才退化为id(见报告)
                val casParts = mutableListOf<String>()
                if (cloudAt.isNotEmpty())
                    casParts.add("updated_at=eq." +
                        java.net.URLEncoder.encode(cloudAt, "UTF-8"))
                if (cloudState.has("revision"))
                    casParts.add("state->>revision=eq.$cloudRev")
                val casFilter = casParts.joinToString("&")
                val resp = withContext(Dispatchers.IO) {
                    httpPatchJson(
                        "$SUPABASE_URL/rest/v1/kaogong_progress?id=eq.${syncRowId()}" +
                            (if (casFilter.isEmpty()) "" else "&$casFilter"),
                        sbHeaders() + ("Prefer" to "return=representation"),
                        body, 30000)
                }
                val updated = try { JSONArray(resp) } catch (e: Exception) {
                    throw SyncAbort("CAS响应解析失败，已熔断")
                }
                if (updated.length() == 1) {
                    finishPush(sent, sentHash, now)
                    return
                }
                // 0行:GET后云端已被另一端改动,循环重GET合并再推
                if (attempt >= 3) {
                    syncStatus = "同步冲突"
                    syncNote = "云端被其他设备更新，已重试3次未覆盖，稍后点「立即同步」"
                    return
                }
            }
        } catch (e: SyncAbort) {
            syncStatus = "同步失败"; syncNote = e.message ?: "已熔断不覆盖"
        } catch (e: HttpError) {
            syncStatus = if (e.code == 404) "云端表未建" else "同步失败"
            syncNote = "本机进度不受影响，未整行覆盖云端（${e.code}）"
        } catch (e: Exception) {
            syncStatus = "离线 · 仅本机进度"; syncNote = "联网后会自动同步，未覆盖云端"
        } finally { syncBusy.set(false) }
    }
    private fun finishPush(sent: JSONObject, sentHash: String, now: String) {
        localRevision = sent.optInt("revision")
        prefs.edit().putInt("sync-revision", localRevision).apply()
        cloudBase = sent
        writeFile("cloud-base.json", cloudBase.toString())
        lastSyncAt = now; lastHash = sentHash
        prefs.edit().putString("sync-last-at", lastSyncAt)
            .putString("sync-last-hash", lastHash).apply()
        syncStatus = "已同步"; syncNote = "云端与本机一致"
        if (stateHash() != sentHash) {
            // 推送期间又有新修改:释放锁后走防抖再推(此时syncBusy仍true,先置false)
            syncBusy.set(false); markDirty()
        }
    }

    // ---- 题包:一次导入、其他端自动同步 ----
    // 明文只存本机 filesDir/kg-isolation-pack.json;云端 kaogong_progress 只存
    // AES-GCM 密文行 kg-iso-<SHA256("kg-iso-v1:"+同步码)hex前32>,不进 snapshotState,
    // 不进 store.wrong/reviewQueue(那两处会把题干明文同步上云)。不改共行逻辑:
    // 只借现有 syncCode() 作口令与行 id 种子,同步码不入日志、不上云。
    fun isoPackFile(): File = File(appCtx.filesDir, "kg-isolation-pack.json")
    // v147 sidecar 计数:题数/版本/各模块计分题数+文件长度/修改时间校验,
    // 启动与分类页只读这个小文件,不再整包解析数题。解析/导入成功时刷新。
    fun writeIsoSidecar(pack: IsoPack) {
        try {
            val f = isoPackFile()
            val pool = JSONObject()
            pack.questions.filter { it.pool }
                .groupingBy { isoLongModule(it.module) }.eachCount()
                .forEach { (k, v) -> pool.put(k, v) }
            val o = JSONObject().put("version", pack.version)
                .put("count", pack.questions.size)
                .put("len", f.length()).put("mtime", f.lastModified())
                .put("pool", pool)
            val dst = File(appCtx.filesDir, "kg-isolation-pack.meta.json")
            val tmp = File(appCtx.filesDir, "kg-isolation-pack.meta.json.tmp")
            tmp.writeText(o.toString(), Charsets.UTF_8)
            if (!tmp.renameTo(dst)) { tmp.copyTo(dst, overwrite = true); tmp.delete() }
        } catch (e: Exception) { }
    }
    private fun isoRowId(): String {
        val digest = MessageDigest.getInstance("SHA-256")
            .digest(("kg-iso-v1:" + syncCode()).toByteArray(Charsets.UTF_8))
        return "kg-iso-" + digest.joinToString("") {
            "%02x".format(it.toInt() and 0xff) }.take(32)
    }
    private fun isoKey(): SecretKeySpec {
        // PBKDF2-HmacSHA256(password=同步码UTF8, salt="kg-iso-salt-v1",
        // iterations=150000, 256bit)手写一遍:SecretKeyFactory 的同名算法
        // Android 8(API26)才有,minSdk23 老机型会缺;手写与协议逐字节一致。
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(syncCode().toByteArray(Charsets.UTF_8), "HmacSHA256"))
        mac.update("kg-iso-salt-v1".toByteArray(Charsets.UTF_8))
        var u = mac.doFinal(byteArrayOf(0, 0, 0, 1)) // 块号1:32字节正好一整块
        val dk = u.copyOf()
        repeat(150000 - 1) {
            u = mac.doFinal(u)
            for (i in dk.indices) dk[i] = (dk[i].toInt() xor u[i].toInt()).toByte()
        }
        return SecretKeySpec(dk, "AES")
    }
    private fun isoEncryptState(packText: String, version: Int): JSONObject {
        val iv = ByteArray(12).also { SecureRandom().nextBytes(it) }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, isoKey(), GCMParameterSpec(128, iv))
        // doFinal 输出 = 密文 + 16 字节 GCM tag 附在尾部
        val data = cipher.doFinal(packText.toByteArray(Charsets.UTF_8))
        return JSONObject().put("kind", "kg-iso-cipher").put("version", version)
            .put("iv", Base64.encodeToString(iv, Base64.NO_WRAP))
            .put("data", Base64.encodeToString(data, Base64.NO_WRAP))
    }
    private fun isoDecryptState(state: JSONObject): String? = try {
        val iv = Base64.decode(state.optString("iv"), Base64.NO_WRAP)
        val data = Base64.decode(state.optString("data"), Base64.NO_WRAP)
        if (iv.size != 12 || data.size <= 16) null else {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, isoKey(), GCMParameterSpec(128, iv))
            String(cipher.doFinal(data), Charsets.UTF_8)
        }
    } catch (e: Exception) { null }
    // v121 题包随 App 分发(零操作):assets/iso-bundle.json 压缩+AES-GCM 混淆加密,
    // 打开自动解密存本机,不用导入不用设同步码。混淆密钥为代码内派生常量(非用户同步码),
    // 懂技术者可提取,个人自用已告知接受。v120 导入/云同步保留作更新兜底,云端更高 version 优先。
    private fun loadIsoBundleIfNeeded() {
        // v126:不再「本机有包就跳过」——随包 bundle version 比本机新才解密覆盖,
        // 同版/旧版不覆盖(手动导入或云端更新的包不被随包旧版盖掉)
        refreshIsoLocal()
        if (isoCount > 0 && isoBundleCheckedForVersion == isoVersion) return
        try {
            val text = appCtx.assets.open("iso-bundle.json").bufferedReader(Charsets.UTF_8).use { it.readText() }
            var b = JSONObject(text)
            // v137 分片:iso-bundle.json 是小 manifest(kind=kg-iso-bundle-shards),按 shards
            // 顺序读 iso-bundle-1..4.json 的 chunk 文本拼接,还原原整包 JSON 后走原解密逻辑;
            // 旧整包(kind=kg-iso-bundle)仍兼容。先比 manifest version,同版/旧版不读分片。
            if (b.optString("kind") == "kg-iso-bundle-shards") {
                if (isoCount > 0 && b.optInt("version", 1) <= isoVersion) {
                    isoBundleCheckedForVersion = isoVersion; return
                }
                val names = b.optJSONArray("shards") ?: return
                if (names.length() == 0) return
                val sb = StringBuilder()
                for (i in 0 until names.length()) {
                    val name = names.optString(i)
                    if (!name.matches(Regex("iso-bundle-\\d+\\.json"))) return
                    val shardText = appCtx.assets.open(name).bufferedReader(Charsets.UTF_8).use { it.readText() }
                    val shard = JSONObject(shardText)
                    if (shard.optInt("index", i + 1) != i + 1) return
                    val chunk = shard.optString("chunk")
                    if (chunk.isEmpty()) return
                    sb.append(chunk)
                }
                b = JSONObject(sb.toString())
            }
            if (b.optString("kind") != "kg-iso-bundle") return
            if (isoCount > 0 && b.optInt("version", 1) <= isoVersion) {
                isoBundleCheckedForVersion = isoVersion; return
            }
            val pp = listOf("kg", "iso", "bundle", "v121", "henan", "sim", "personal").joinToString("-")
            val key = SecretKeySpec(MessageDigest.getInstance("SHA-256")
                .digest(pp.toByteArray(Charsets.UTF_8)), "AES")
            val iv = Base64.decode(b.optString("iv"), Base64.NO_WRAP)
            val data = Base64.decode(b.optString("data"), Base64.NO_WRAP)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, iv))
            val deflated = cipher.doFinal(data)
            val inflater = java.util.zip.Inflater(true)
            inflater.setInput(deflated)
            val out = java.io.ByteArrayOutputStream()
            val buf = ByteArray(64 * 1024)
            while (!inflater.finished()) {
                val n = inflater.inflate(buf)
                if (n == 0) break
                out.write(buf, 0, n)
            }
            inflater.end()
            val plain = String(out.toByteArray(), Charsets.UTF_8)
            val pack = parseIsoPack(plain) ?: return
            if (isoCount > 0 && pack.version <= isoVersion) return // 内层 pack 不比本机新不覆盖
            if (writeIsoPackFile(plain)) {
                setIsoSummaryFromPack(pack)
                isoStatus = "题包已就绪：${pack.questions.size} 题（v${pack.version}），计分题已按模块混入刷题、教学与模考"
            }
        } catch (e: Exception) { /* 随包加载失败静默,导入/云同步兜底仍在 */ }
    }
    private fun refreshIsoLocal() {
        val f = isoPackFile()
        val key = if (f.exists()) f.length() to f.lastModified() else 0L to 0L
        val cached = isoSummaryCache
        // v147:sidecar 命中(长度+修改时间一致)直接用计数,不读整包;
        // 未命中才解析一次(后台线程)并补写 sidecar,之后启动全走快路径。
        val side = readIsoSidecarSummary(appCtx)
        val s = when {
            cached != null && isoSummaryKey == key && cached.first > 0 -> cached
            side.first > 0 -> side.also { isoSummaryKey = key; isoSummaryCache = it }
            else -> {
                // 只解析一次:isoPack 解析+缓存+写 sidecar,摘要从同一份结果取
                val pack = if (f.exists()) isoPack() else null
                val sum = if (pack == null) 0 to 0
                    else pack.questions.size to pack.version
                isoSummaryKey = key; isoSummaryCache = sum
                sum
            }
        }
        isoCount = s.first; isoVersion = s.second
    }
    // v140: 已解析出pack时直接记摘要,不再为数题把整包重解析一遍
    private fun setIsoSummaryFromPack(pack: IsoPack) {
        val f = isoPackFile()
        isoSummaryKey = if (f.exists()) f.length() to f.lastModified() else null
        isoSummaryCache = pack.questions.size to pack.version
        isoCount = pack.questions.size; isoVersion = pack.version
        writeIsoSidecar(pack) // v147 计数落 sidecar,下次启动快路径
        synchronized(isoPackLock) {
            isoPackCache = pack
            isoPackCacheKey = if (f.exists()) f.length() to f.lastModified() else null
            isoPoolCountCache = null; isoPoolCountCacheKey = null
        }
        isoPackReadyTick += 1
    }
    private fun writeIsoPackFile(text: String): Boolean = try {
        isoPackCacheKey = null; isoPackCache = null
        isoPoolCountCacheKey = null; isoPoolCountCache = null
        val f = isoPackFile(); val tmp = File(f.parentFile, f.name + ".tmp")
        tmp.writeText(text, Charsets.UTF_8)
        if (!tmp.renameTo(f)) { tmp.copyTo(f, overwrite = true); tmp.delete() }
        true
    } catch (e: Exception) { false }
    private fun patchIsoRow(rowId: String, state: JSONObject, now: String) {
        val resp = httpPatchJson(
            "$SUPABASE_URL/rest/v1/kaogong_progress?id=eq.$rowId",
            sbHeaders() + ("Prefer" to "return=representation"),
            JSONObject().put("state", state).put("updated_at", now).toString(), 30000)
        val updated = try { JSONArray(resp).length() } catch (e: Exception) { 0 }
        if (updated == 0) throw Exception("题包同步未更新，请稍后重试")
    }
    // 上传密文行:GET 存在则 PATCH,不存在则 POST;失败静默返回 false,界面人话提示一次
    private suspend fun uploadIsoPack(packText: String, version: Int): Boolean {
        if (supabaseKey.isEmpty()) return false
        return try {
            withContext(Dispatchers.IO) {
                val rowId = isoRowId()
                val state = isoEncryptState(packText, version)
                val now = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US)
                    .apply { timeZone = java.util.TimeZone.getTimeZone("UTC") }
                    .format(Date())
                val existing = JSONArray(httpGet(
                    "$SUPABASE_URL/rest/v1/kaogong_progress?id=eq.$rowId&select=id",
                    sbHeaders(), 20000))
                if (existing.length() > 0) {
                    patchIsoRow(rowId, state, now)
                } else {
                    try {
                        httpPostJson("$SUPABASE_URL/rest/v1/kaogong_progress",
                            sbHeaders() + ("Prefer" to "return=minimal"),
                            JSONObject().put("id", rowId).put("state", state)
                                .put("updated_at", now).toString(), 30000)
                    } catch (e: HttpError) {
                        if (e.code != 409) throw e
                        patchIsoRow(rowId, state, now) // 并发下另一端刚建行,改 PATCH 同一行
                    }
                }
                true
            }
        } catch (e: Exception) { false }
    }
    fun importIsoFromUri(uri: Uri) {
        if (isoBusy.get()) isoStatus = "题包正在同步，稍等一下会自动导入"
        scope.launch {
            while (!isoBusy.compareAndSet(false, true)) delay(300)
            try {
                val raw = withContext(Dispatchers.IO) {
                    appCtx.contentResolver.openInputStream(uri)?.use { input ->
                        val buf = java.io.ByteArrayOutputStream()
                        val chunk = ByteArray(64 * 1024)
                        while (true) {
                            val n = input.read(chunk); if (n < 0) break
                            buf.write(chunk, 0, n)
                            if (buf.size() > 10 * 1024 * 1024) throw Exception("文件太大")
                        }
                        String(buf.toByteArray(), Charsets.UTF_8)
                    } ?: throw Exception("文件打不开")
                }
                val text = raw.trimStart('\uFEFF')
                val pack = withContext(Dispatchers.Default) { parseIsoPack(text) }
                if (pack == null) {
                    isoStatus = "这个文件不是题包，没有导入，本机原包保留"
                    return@launch
                }
                val saved = withContext(Dispatchers.IO) { writeIsoPackFile(text) }
                if (!saved) {
                    isoStatus = "导入失败：本机存不下题包，原包保留"; return@launch
                }
                setIsoSummaryFromPack(pack)
                prefs.edit().putBoolean("iso-pending-upload", true).apply()
                val skipNote = if (pack.rawCount > pack.questions.size)
                    "（跳过 ${pack.rawCount - pack.questions.size} 道格式不对的题）" else ""
                isoStatus = "已导入 ${pack.questions.size} 题$skipNote，正在加密同步到云端…"
                val ok = uploadIsoPack(text, pack.version)
                if (ok) prefs.edit().putBoolean("iso-pending-upload", false).apply()
                isoStatus = if (ok)
                    "已导入 ${pack.questions.size} 题（v${pack.version}）$skipNote，已加密同步，其他端打开自动拉取"
                else
                    "已导入 ${pack.questions.size} 题$skipNote（本机可用）；加密同步没成功，联网后回「学习」页会自动重试。联网后回「学习」页会自动重试"
            } catch (e: Exception) {
                isoStatus = "导入失败：文件读不了或太大了，没有导入，本机原包保留"
            } finally { isoBusy.set(false) }
        }
    }
    // 启动/首页出现自动拉取:云端版本更高或本机无包才解密落本机;
    // 无行/解不开/离线都静默保留本地,只给人话状态。本机有包而云端无行或本机更新
    // 且上次没传成时补传密文(自愈),不让旧云端盖掉刚导入的包。
    fun pullIsoPack(force: Boolean = false) {
        scope.launch { pullIsoPackNow(force) }
    }
    // v147 串行启动队列专用 suspend 版;快路径:本机题包已是最新版且无待上传时
    // 直接返回——不读整包、不查云、不解密(旧版每启动整包解析多次+解密多份副本)。
    // 自动同步关时只做随包 bundle 本机加载,不查云;force(手动/换同步码)才查云。
    suspend fun pullIsoPackNow(force: Boolean = false) {
        val nowMs = System.currentTimeMillis()
        if (!force && nowMs - lastIsoPullAt < 30000L) return
        if (!isoBusy.compareAndSet(false, true)) return
        lastIsoPullAt = nowMs
        try {
            withContext(Dispatchers.IO) { loadIsoBundleIfNeeded() }
            val pendingUpload = prefs.getBoolean("iso-pending-upload", false)
            if (!force && isoCount > 0 && isoVersion >= ISO_PACK_VERSION && !pendingUpload) {
                isoStatus = "题包已就绪：$isoCount 题（v$isoVersion），计分题已按模块混入刷题、教学与模考"
                return
            }
            if (!force && !syncAutoEnabled) {
                if (isoCount == 0)
                    isoStatus = "题包加载没成功，可去「我的→设置→高级」手动导入"
                else isoStatus = "题包已就绪：$isoCount 题（v$isoVersion）· 自动同步已关闭，题包只存本机"
                return
            }
            run {
                if (supabaseKey.isEmpty()) {
                    if (isoCount == 0)
                        isoStatus = "题包加载没成功，可去「我的→设置→高级」手动导入"
                    return
                }
                val rowState = withContext(Dispatchers.IO) {
                    val rows = JSONArray(httpGet(
                        "$SUPABASE_URL/rest/v1/kaogong_progress?id=eq.${isoRowId()}&select=state,updated_at",
                        sbHeaders(), 20000))
                    if (rows.length() == 0) null
                    else rows.optJSONObject(0)?.optJSONObject("state")
                }
                withContext(Dispatchers.IO) { refreshIsoLocal() }
                // v147:本机版本/题数走 sidecar,不为比版本整包解析;
                // 只有真要补传时才读本机整包文本(一份,不再多份副本常驻)。
                val pending = prefs.getBoolean("iso-pending-upload", false)
                suspend fun readLocalText(): String? = withContext(Dispatchers.IO) {
                    try {
                        isoPackFile().takeIf { it.exists() }?.readText(Charsets.UTF_8)
                    } catch (e: Exception) { null }
                }
                if (rowState == null || rowState.optString("kind") != "kg-iso-cipher") {
                    val localText = if (isoCount > 0) readLocalText() else null
                    if (isoCount > 0 && localText != null) {
                        val ok = uploadIsoPack(localText, isoVersion)
                        if (ok) prefs.edit().putBoolean("iso-pending-upload", false).apply()
                        isoStatus = if (ok)
                            "题包已加密同步（$isoCount 题），其他端打开自动拉取"
                        else
                            "本机已有 $isoCount 题；加密同步没成功，联网后回「学习」页会自动重试"
                    } else {
                        isoStatus = "云端还没有题包：题包随包自动加载，联网后回「学习」页再试"
                    }
                    return
                }
                val cloudVersion = rowState.optInt("version", 0)
                when {
                    isoCount == 0 || cloudVersion > isoVersion -> {
                        val plain = withContext(Dispatchers.IO) { isoDecryptState(rowState) }
                        val pack = withContext(Dispatchers.Default) {
                            plain?.let { parseIsoPack(it) } }
                        if (plain == null || pack == null || pack.version != cloudVersion) {
                            isoStatus = (if (isoCount > 0)
                                "本机已有 $isoCount 题，云端那份解不开，已保留本机。"
                                else "云端题包解不开。") +
                                "联网后回「学习」页会自动重试"
                        } else {
                            val saved = withContext(Dispatchers.IO) { writeIsoPackFile(plain) }
                            if (saved) {
                                prefs.edit().putBoolean("iso-pending-upload", false).apply()
                                setIsoSummaryFromPack(pack)
                                isoStatus = "已自动同步题包：${pack.questions.size} 题（v${pack.version}），计分题已按模块混入刷题、教学与模考"
                            } else {
                                isoStatus = "题包拉到了但本机存不下，下次回「学习」页再试"
                            }
                        }
                    }
                    isoCount > 0 && (pending || isoVersion > cloudVersion) -> {
                        val localText = readLocalText()
                        val ok = if (localText != null)
                            uploadIsoPack(localText, isoVersion) else false
                        if (ok) prefs.edit().putBoolean("iso-pending-upload", false).apply()
                        isoStatus = if (ok)
                            "题包已加密同步（$isoCount 题 v$isoVersion），其他端打开自动拉取"
                        else
                            "本机已有 $isoCount 题；加密同步没成功，联网后回「学习」页会自动重试"
                    }
                    else -> {
                        isoStatus = "题包已就绪：$isoCount 题（v$isoVersion），计分题已按模块混入刷题、教学与模考" +
                            if (isoVersion < ISO_PACK_VERSION) "；有新版题包 v$ISO_PACK_VERSION，联网后自动更新" else ""
                    }
                }
            }
        } catch (e: Exception) {
            try { withContext(Dispatchers.IO) { refreshIsoLocal() } }
            catch (e2: Exception) { }
            isoStatus = if (isoCount > 0)
                "本机已有 $isoCount 题（离线也能练）"
            else
                "还没拉到题包：题包随包自动加载，联网后回「学习」页再试"
        } finally {
            isoBusy.set(false)
            // v147:不再启动预解析整包(内存峰值);页面需要时 IO 加载+缓存
        }
    }

    private var dirtyJob: kotlinx.coroutines.Job? = null
    fun markDirty() {
        if (!syncAutoEnabled) return // v147 自动同步默认关:变更只存本机,不自动推送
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
        val fx = FIXQ[o.optInt("id")]
        val q = Question(o.optInt("id"), o.optString("s"), opts, fx?.first ?: o.optInt("a", -1),
            fx?.second ?: o.optString("w"), o.optString("d"), o.optString("mod"))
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

private val BLANK_NBSP_RE = Regex("""(?:&nbsp;|\u00a0)(?:\s*(?:&nbsp;|\u00a0))+""")
private val BLANK_BRACKET_RE = Regex("""\[\s*\]|【\s*】""")
private val BLANK_BOOK_RE = Regex("""《\s*》""")
private val BLANK_QUOTE_RE = Regex("""“\s*”""")
private val BLANK_HINT_RE = Regex("填入|依次填|画横线|划线部分|横线处|空白处")
private val BLANK_CJK_RE = Regex("""([\u4e00-\u9fff]) (?=[\u4e00-\u9fff，。；：、？！”])""")
private val BLANK_PUNCT_RE = Regex("""([，。；：、]) (?=[\u4e00-\u9fff])""")
fun cleanHtml(raw: String): String {
    var t = raw
    // v125 填空空位横线恢复兜底(与网页/iOS同规则);v143 正则预编译,不再每次调用新建
    t = t.replace(BLANK_NBSP_RE, "＿＿＿＿")
    t = t.replace(BLANK_BRACKET_RE, "＿＿＿＿")
    t = t.replace(BLANK_BOOK_RE, "《＿＿＿＿》")
    t = t.replace(BLANK_QUOTE_RE, "“＿＿＿＿”")
    if (BLANK_HINT_RE.containsMatchIn(t)) {
        t = t.replace(BLANK_CJK_RE, "$1＿＿＿＿")
        t = t.replace(BLANK_PUNCT_RE, "$1＿＿＿＿")
    }
    t = t.replace(U_RE, "＿＿＿＿")
    t = t.replace(P_RE, "\n")
    t = t.replace(BR_RE, "\n")
    t = t.replace(TAG_RE, "")
    for ((e, v) in ENTITIES) t = t.replace(e, v)
    return t.split("\n").map { it.trim() }.filter { it.isNotEmpty() }.joinToString("\n")
}

@Composable
fun RichText(html: String, fontSize: Int = 16, imgMaxHeightDp: Int = 240) { // v137 图片档位:普通240/图表材料300/选项120,同网页
    val segs = remember(html) { parseRich(html) }
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        segs.forEach { seg ->
            when (seg) {
                // 题干/选项/解析/材料统一：严格断行 + % 不落行首，行高约 1.55 倍好读
                is Seg.Txt -> Text(noBreakPercent(seg.t),
                    style = TextStyle(fontSize = fontSize.sp,
                        lineHeight = (fontSize * 1.55f).sp, lineBreak = StrictLineBreak))
                is Seg.Img -> NetImage(seg.url, seg.w, seg.formula, imgMaxHeightDp)
            }
        }
    }
}

// v143 题图内存缓存:同图切页/滚动回来不重读盘重解码;上限约24MB
private val netImageCache = android.util.LruCache<String, Bitmap>(24 * 1024 * 1024).apply {
    // sizeOf 以字节计
}
private fun netImageCacheGet(url: String): Bitmap? = synchronized(netImageCache) { netImageCache.get(url) }
private fun netImageCachePut(url: String, b: Bitmap) {
    synchronized(netImageCache) {
        // LruCache 默认按条数计,手动按字节淘汰:超限清最旧一半
        netImageCache.put(url, b)
        var bytes = netImageCache.snapshot().values.sumOf { it.byteCount }
        val it = netImageCache.snapshot().entries.iterator()
        while (bytes > 24 * 1024 * 1024 && it.hasNext()) {
            val e = it.next(); if (e.key == url) continue
            bytes -= e.value.byteCount; netImageCache.remove(e.key)
        }
    }
}
@Composable
fun NetImage(url: String, widthPx: Int, formula: Boolean = false, maxHeightDp: Int = 240) {
    val ctx = LocalContext.current
    var bmp by remember(url) { mutableStateOf(netImageCacheGet(url)) }
    var failed by remember(url) { mutableStateOf(false) }
    var attempt by remember(url) { mutableIntStateOf(0) }
    LaunchedEffect(url, attempt) {
        if (bmp != null && attempt == 0) return@LaunchedEffect // v143 命中内存缓存秒显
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
                            if (conn.responseCode != 200) throw Exception("网络请求失败（${conn.responseCode}），请检查网络后重试")
                            conn.inputStream.readBytes().also { bytes ->
                                val tmp = File(cache.parentFile, cache.name + ".tmp")
                                tmp.writeBytes(bytes)
                                if (!tmp.renameTo(cache)) {
                                    tmp.copyTo(cache, overwrite = true); tmp.delete()
                                }
                            }
                        } finally { conn.disconnect() }
                    }
                    // v143 降采样:先读尺寸,长边超1600按2的幂缩小解码,防大图全尺寸占内存卡帧
                    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                    BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
                    var sample = 1
                    while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= 1600) sample *= 2
                    decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size,
                        BitmapFactory.Options().apply { inSampleSize = sample })
                    if (decoded != null) break
                    cache.delete() // 解不出图=缓存损坏，删掉走重试下载
                } catch (e: Exception) {
                    if (tryNo == 0) delay(600)
                }
            }
            if (decoded != null) netImageCachePut(url, decoded)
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
                // v137 图片分档(同网页):普通高<=240宽<=92%/560,图表材料高<=300宽<=96%/640,选项高<=120宽<=92%/320;公式图24行内
                val widthFrac = if (maxHeightDp >= 300) 0.96f else 0.92f
                val widthCap = when { maxHeightDp >= 300 -> 640.dp; maxHeightDp <= 120 -> 320.dp; else -> 560.dp }
                val targetW = minOf(desired, if (formula) maxWidth else minOf(maxWidth * widthFrac, widthCap))
                val cappedW = minOf(targetW, ((if (formula) 360f else maxHeightDp.toFloat()) * ratio).dp)
                Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                    Image(b.asImageBitmap(), contentDescription = if (formula) null else "题目图片，点开可放大",
                        modifier = Modifier.width(cappedW).aspectRatio(ratio)
                            .clip(RoundedCornerShape(if (formula) 4.dp else 8.dp))
                            .background(Color.White)
                            .then(if (formula) Modifier else Modifier.clickable { zoom = true }),
                        contentScale = ContentScale.Fit)
                    if (!formula) Text("点图放大看清", fontSize = 11.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.clickable { zoom = true }
                            .padding(horizontal = 12.dp, vertical = 4.dp))
                }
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
                    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                        .background(Color.White).padding(8.dp)) {
                        Image(b.asImageBitmap(), contentDescription = "题目图片放大",
                            modifier = Modifier.fillMaxWidth().heightIn(max = 640.dp).aspectRatio(ratio)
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
            Text("[图片加载失败（离线或网络问题），联网后重试]", fontSize = 12.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
            Text("重试", fontSize = 13.sp, color = Teal, fontWeight = FontWeight.Bold,
                modifier = Modifier.clickable { attempt += 1 }.padding(horizontal = 8.dp, vertical = 4.dp))
        }
        else -> Box(Modifier.fillMaxWidth().height(120.dp), contentAlignment = Alignment.Center) {
            Column(horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(6.dp)) {
                CircularProgressIndicator(Modifier.size(20.dp), color = Teal)
                Text("图片加载中…", fontSize = 12.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

// v143 当前Store引用:onPause时把异步待写队列立即落盘,防杀进程丢最后一笔
@Volatile private var activeStore: Store? = null
// v147 崩溃日志落盘:未捕获异常写 filesDir/crash-log.txt(保留最近约64KB),
/// 再交回系统默认处理。下次闪退可从设置/文件里看原因,不再无据猜测。
private var crashLogInstalled = false
fun NativeActivity.installCrashLog() {
    if (crashLogInstalled) return
    crashLogInstalled = true
    val prev = Thread.getDefaultUncaughtExceptionHandler()
    val dir = filesDir
    Thread.setDefaultUncaughtExceptionHandler { thread, e ->
        try {
            val f = File(dir, "crash-log.txt")
            val text = buildString {
                append("\n=== ").append(java.util.Date().toString())
                append(" ").append(APP_VERSION)
                append(" thread=").append(thread.name).append(" ===\n")
                append(e.stackTraceToString()).append("\n")
            }
            val old = if (f.exists()) f.readText() else ""
            val merged = (old + text).takeLast(64 * 1024)
            f.writeText(merged)
        } catch (_: Throwable) { }
        prev?.uncaughtException(thread, e)
    }
}

class NativeActivity : ComponentActivity() {
    override fun onPause() {
        super.onPause()
        activeStore?.flushWrites()
    }
    // v147 内存压力:清题包/分片/索引大缓存,下次用时 IO 重载,不等系统杀进程
    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        if (level >= android.content.ComponentCallbacks2.TRIM_MEMORY_RUNNING_LOW) activeStore?.trimMemoryCaches()
    }
    override fun onLowMemory() {
        super.onLowMemory()
        activeStore?.trimMemoryCaches()
    }
    override fun onCreate(savedInstanceState: Bundle?) {
        // v140: installSplashScreen 须在 super.onCreate 前调用(官方要求),
        // 旧版在super后装,冷启动/退出重进易黑屏几秒才出首帧。
        installSplashScreen()
        installCrashLog()
        super.onCreate(savedInstanceState)
        applyUiVersion(getSharedPreferences("kaogong", Context.MODE_PRIVATE).getInt("uiVersion", 0))
        // 全屏沉浸：启动图只在冷启动出现，之后切 postSplashScreenTheme 纯色底，
        // 状态栏/导航栏透明与 App 背景融为一体，不再露青绿启动图色带。
        enableEdgeToEdge()
        setContent {
            val dark = isSystemInDarkTheme()
            MaterialTheme(
                colorScheme = if (dark) appDarkColors() else appLightColors(),
                typography = AppTypography,
                shapes = Shapes(
                    extraSmall = RoundedCornerShape(10.dp),
                    small = RoundedCornerShape(12.dp),
                    medium = RoundedCornerShape(16.dp),
                    large = RoundedCornerShape(20.dp),
                    extraLarge = RoundedCornerShape(24.dp)
                )
            ) {
                Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
                    RootView()
                }
            }
        }
    }
}

sealed class Screen {
    data class Quiz(val catKey: String, val title: String, val count: Int = 10,
                    val excludeKey: String = "") : Screen()
    object Cats : Screen()
    object Tools : Screen()
    object Daily : Screen()
    object Custom : Screen()
    object Weak : Screen()
    object Recite : Screen()
    object Resources : Screen()
    object BiliPath : Screen()
    object ShenlunTutorial : Screen()
    object GongjiPack : Screen()
    object InterviewPack : Screen()
    data class ResourceDetail(val title: String, val body: String, val srcName: String, val srcUrl: String) : Screen()
    object Materials : Screen()
    object Ciyu : Screen()
    object Siyilu : Screen()
    object NormWords : Screen()
    data class Instant(val title: String, val questions: List<Question>, val removeWrong: Boolean,
                       val review: Boolean = false) : Screen()
    data class EssayList(val cat: String, val entries: List<EssayEntry>) : Screen()
    data class EssayDetail(val entry: EssayEntry) : Screen()
    object WrongCats : Screen()
    data class WrongList(val cat: String) : Screen()
    data class WrongDetail(val item: WrongItem) : Screen()
    object Lessons : Screen()
    data class LessonDetail(val lesson: Lesson) : Screen()
    data class LessonQuiz(val lesson: Lesson) : Screen()
    data class Coach(val lesson: Lesson, val segment: String? = null) : Screen() // D1:segment=essay/liulei直达申论段
    object CoachPick : Screen()
    data class Sample(val kind: String) : Screen()
    object FavList : Screen()
    data class FavDetail(val item: FavItem) : Screen()
    object Shizheng : Screen()
    data class SzMonthDetail(val month: SzMonth) : Screen()
    data class SzQuiz(val questions: List<Question>, val redo: Boolean) : Screen()
    object MockList : Screen()
    data class MockExam(val mock: MockInfo?, val resume: Boolean) : Screen()
    object MockReview : Screen()
    object Review : Screen()
    object Stats : Screen() // v138 学习数据(全部工具·学习组)
    data class WebPage(val title: String, val url: String) : Screen() // v143 原文App内看,不跳外部浏览器
}

// 导航栈可恢复:简单页/Quiz/课程/申论详情/错题收藏详情(按key回查)/模考 存路由字符串;
// Instant/SzQuiz/EssayList/ResourceDetail 含整组题/长文,超 Bundle 风险,恢复时丢弃该层
// (答题进度由 quiz-session 文件恢复,重进同入口续答)。
fun encodeScreen(sc: Screen): String? {
    val sep = "\u0001"
    return when (sc) {
        is Screen.Quiz -> listOf("Quiz", sc.catKey, sc.title, sc.count.toString(), sc.excludeKey).joinToString(sep)
        is Screen.Cats -> "Cats"; is Screen.Tools -> "Tools"; is Screen.Daily -> "Daily"
        is Screen.Custom -> "Custom"; is Screen.Weak -> "Weak"; is Screen.Recite -> "Recite"
        is Screen.Resources -> "Resources"; is Screen.BiliPath -> "BiliPath"
        is Screen.ShenlunTutorial -> "ShenlunTutorial"; is Screen.GongjiPack -> "GongjiPack"
        is Screen.InterviewPack -> "InterviewPack"; is Screen.Materials -> "Materials"
        is Screen.Ciyu -> "Ciyu"; is Screen.Siyilu -> "Siyilu"; is Screen.NormWords -> "NormWords"
        is Screen.WrongCats -> "WrongCats"
        is Screen.WrongList -> listOf("WrongList", sc.cat).joinToString(sep)
        is Screen.WrongDetail -> listOf("WrongDetail", sc.item.key).joinToString(sep)
        is Screen.Lessons -> "Lessons"
        is Screen.LessonDetail -> listOf("LessonDetail", sc.lesson.id).joinToString(sep)
        is Screen.LessonQuiz -> listOf("LessonQuiz", sc.lesson.id).joinToString(sep)
        is Screen.Coach -> listOf("Coach", sc.lesson.id, sc.segment ?: "").joinToString(sep)
        is Screen.CoachPick -> "CoachPick"
        is Screen.Sample -> listOf("Sample", sc.kind).joinToString(sep)
        is Screen.FavList -> "FavList"
        is Screen.FavDetail -> listOf("FavDetail", sc.item.key).joinToString(sep)
        is Screen.Shizheng -> "Shizheng"
        is Screen.EssayDetail -> listOf("EssayDetail", sc.entry.id, sc.entry.title,
            sc.entry.type, sc.entry.cat, sc.entry.mins.toString(),
            sc.entry.max.toString()).joinToString(sep)
        is Screen.MockList -> "MockList"
        is Screen.MockExam -> listOf("MockExam", sc.mock?.id ?: "",
            if (sc.resume) "1" else "0").joinToString(sep)
        is Screen.MockReview -> "MockReview"
        is Screen.Review -> "Review"; is Screen.Stats -> "Stats"
        is Screen.WebPage -> listOf("WebPage", sc.title, sc.url).joinToString(sep)
        else -> null
    }
}
fun decodeScreen(route: String, store: Store): Screen? {
    val a = route.split("\u0001")
    return when (a[0]) {
        "Quiz" -> Screen.Quiz(a.getOrElse(1) { "" }, a.getOrElse(2) { "刷题" },
            a.getOrNull(3)?.toIntOrNull() ?: 10, a.getOrElse(4) { "" })
        "Cats" -> Screen.Cats; "Tools" -> Screen.Tools; "Daily" -> Screen.Daily
        "Custom" -> Screen.Custom; "Weak" -> Screen.Weak; "Recite" -> Screen.Recite
        "Resources" -> Screen.Resources; "BiliPath" -> Screen.BiliPath
        "ShenlunTutorial" -> Screen.ShenlunTutorial; "GongjiPack" -> Screen.GongjiPack
        "InterviewPack" -> Screen.InterviewPack; "Materials" -> Screen.Materials
        "Ciyu" -> Screen.Ciyu; "Siyilu" -> Screen.Siyilu; "NormWords" -> Screen.NormWords; "WrongCats" -> Screen.WrongCats
        "WrongList" -> Screen.WrongList(a.getOrElse(1) { "全部错题" })
        "WrongDetail" -> store.wrong.firstOrNull { it.key == a.getOrNull(1) }
            ?.let { Screen.WrongDetail(it) }
        "Lessons" -> Screen.Lessons
        "LessonDetail" -> LESSONS.firstOrNull { it.id == a.getOrNull(1) }
            ?.let { Screen.LessonDetail(it) }
        "LessonQuiz" -> LESSONS.firstOrNull { it.id == a.getOrNull(1) }
            ?.let { Screen.LessonQuiz(it) }
        "Coach" -> LESSONS.firstOrNull { it.id == a.getOrNull(1) }
            ?.let { Screen.Coach(it, a.getOrNull(2)?.ifEmpty { null }) }
        "CoachPick" -> Screen.CoachPick
        "Sample" -> a.getOrElse(1) { "" }.takeIf { it in setOf("fanwen", "shizheng", "bili") }?.let { Screen.Sample(it) } // v137 旧 today 续学丢弃,只留工具带练
        "FavList" -> Screen.FavList
        "FavDetail" -> store.favs.firstOrNull { it.key == a.getOrNull(1) }
            ?.let { Screen.FavDetail(it) }
        "Shizheng" -> Screen.Shizheng
        "EssayDetail" -> if (a.size >= 7) Screen.EssayDetail(EssayEntry(a[1], a[2], a[3], a[4],
            a[5].toIntOrNull() ?: 0, a[6].toIntOrNull() ?: 0)) else null
        "MockList" -> Screen.MockList
        "MockExam" -> Screen.MockExam(MOCKS.firstOrNull { it.id == a.getOrNull(1) },
            a.getOrNull(2) == "1")
        "MockReview" -> Screen.MockReview
        "Review" -> Screen.Review; "Stats" -> Screen.Stats
        "WebPage" -> a.getOrNull(2)?.takeIf { it.startsWith("http") }
            ?.let { Screen.WebPage(a.getOrElse(1) { "原文" }, it) }
        else -> null
    }
}

// 底栏图标：自绘矢量（24dp 描边），v141 顺序行测(铅笔)/申论(文档)/学习(屋)/课程(循环)/我的(人像)。
// 不再用文字符号，避免小米字体渲染不齐、申论汉堡菜单、我的像靶心。
@Composable
fun TabIcon(index: Int, color: Color) {
    Canvas(Modifier.size(24.dp)) {
        val w = size.width; val h = size.height; val sw = w * 0.085f
        fun line(x1: Float, y1: Float, x2: Float, y2: Float) =
            drawLine(color, Offset(w * x1, h * y1), Offset(w * x2, h * y2), strokeWidth = sw)
        when (listOf(2, 3, 0, 1, 4).getOrElse(index) { 4 }) { // v141 新序映射旧字形:行测=铅笔2 申论=文档3 学习=屋0 课程=循环1
            0 -> { // 学习：屋顶+墙体+门
                val path = Path().apply {
                    moveTo(w * 0.14f, h * 0.46f); lineTo(w * 0.5f, h * 0.14f); lineTo(w * 0.86f, h * 0.46f)
                    moveTo(w * 0.24f, h * 0.38f); lineTo(w * 0.24f, h * 0.86f); lineTo(w * 0.76f, h * 0.86f); lineTo(w * 0.76f, h * 0.38f)
                }
                drawPath(path, color, style = Stroke(sw))
                line(0.43f, 0.86f, 0.43f, 0.62f); line(0.57f, 0.86f, 0.57f, 0.62f); line(0.43f, 0.62f, 0.57f, 0.62f)
            }
            1 -> { // 课程：双向循环箭头
                drawArc(color, startAngle = -40f, sweepAngle = 250f, useCenter = false,
                    topLeft = Offset(w * 0.18f, h * 0.18f),
                    size = androidx.compose.ui.geometry.Size(w * 0.64f, h * 0.64f), style = Stroke(sw))
                line(0.82f, 0.16f, 0.82f, 0.36f); line(0.82f, 0.16f, 0.62f, 0.16f)
                line(0.18f, 0.84f, 0.18f, 0.64f); line(0.18f, 0.84f, 0.38f, 0.84f)
            }
            2 -> { // 练习：铅笔
                val path = Path().apply {
                    moveTo(w * 0.18f, h * 0.82f); lineTo(w * 0.24f, h * 0.60f)
                    lineTo(w * 0.66f, h * 0.18f); lineTo(w * 0.82f, h * 0.34f)
                    lineTo(w * 0.40f, h * 0.76f); close()
                }
                drawPath(path, color, style = Stroke(sw))
                line(0.58f, 0.26f, 0.74f, 0.42f)
            }
            3 -> { // 申论：文档+文字行
                val path = Path().apply {
                    moveTo(w * 0.28f, h * 0.12f); lineTo(w * 0.60f, h * 0.12f)
                    lineTo(w * 0.76f, h * 0.28f); lineTo(w * 0.76f, h * 0.88f)
                    lineTo(w * 0.28f, h * 0.88f); close()
                    moveTo(w * 0.60f, h * 0.12f); lineTo(w * 0.60f, h * 0.28f); lineTo(w * 0.76f, h * 0.28f)
                }
                drawPath(path, color, style = Stroke(sw))
                line(0.38f, 0.46f, 0.66f, 0.46f); line(0.38f, 0.60f, 0.66f, 0.60f); line(0.38f, 0.74f, 0.56f, 0.74f)
            }
            else -> { // 我的：人像
                drawCircle(color, radius = w * 0.17f, center = Offset(w * 0.5f, h * 0.32f), style = Stroke(sw))
                drawArc(color, startAngle = 200f, sweepAngle = 140f, useCenter = false,
                    topLeft = Offset(w * 0.20f, h * 0.52f),
                    size = androidx.compose.ui.geometry.Size(w * 0.60f, h * 0.56f), style = Stroke(sw))
            }
        }
    }
}

// v143 二级页骨架:点按先出骨架+底栏选中态,重页面延后一帧再组合,
// 旧版点击同帧同步组合整页(列表/聚合/图片),按键像卡死没反应。
@Composable
fun NavSkeleton(title: String) {
    Column(Modifier.fillMaxSize()) {
        TopBar(title)
        Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text("正在打开…", fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Teal)
            listOf(0.92f, 0.78f, 0.86f, 0.64f).forEach { frac ->
                Box(Modifier.fillMaxWidth(frac).height(54.dp)
                    .clip(RoundedCornerShape(14.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant))
            }
            Text("骨架先出来，内容马上好，不用重复点。", fontSize = 12.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}
fun navTitle(current: Screen?, tab: Int): String = when (current) {
    is Screen.Quiz -> current.title
    is Screen.Shizheng -> "每月时政"
    is Screen.SzMonthDetail -> "时政详情"
    is Screen.Sample -> "工具带练"
    is Screen.WebPage -> current.title
    is Screen.Coach, is Screen.LessonDetail, is Screen.LessonQuiz -> "课程带练"
    is Screen.EssayDetail -> "申论真题"
    is Screen.MockExam -> "模拟考试"
    is Screen.MockList -> "模拟考试"
    is Screen.Tools -> "全部工具"
    is Screen.WrongCats, is Screen.WrongList, is Screen.WrongDetail -> "错题本"
    null -> listOf("行测", "申论", "学习", "课程", "我的").getOrElse(tab) { "学习" }
    else -> "正在打开"
}

// v143 App内看原文:WebView内嵌,链接在App内跳转,只有兜底按钮才去外部浏览器。
// 官方站部分为http,若系统拦截明文会显失败提示+兜底按钮,不白屏。
@Composable
fun InAppWebView(url: String, modifier: Modifier = Modifier) {
    var progress by remember(url) { mutableIntStateOf(0) }
    var loadError by remember(url) { mutableStateOf("") }
    val holder = remember { arrayOfNulls<WebView>(1) }
    DisposableEffect(Unit) {
        onDispose { holder[0]?.let { it.stopLoading(); it.destroy() }; holder[0] = null }
    }
    Column(modifier) {
        if (progress in 1..99) LinearProgressIndicator(
            progress = { progress / 100f }, modifier = Modifier.fillMaxWidth().height(3.dp),
            color = Teal, trackColor = MaterialTheme.colorScheme.surfaceVariant,
            gapSize = 0.dp, drawStopIndicator = {})
        if (loadError.isNotEmpty()) {
            Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically) {
                Text(loadError, fontSize = 12.sp, color = MaterialTheme.colorScheme.error,
                    modifier = Modifier.weight(1f))
                Text("重试", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = Teal,
                    modifier = Modifier.clickable(role = Role.Button) {
                        loadError = ""; holder[0]?.reload()
                    }.padding(horizontal = 10.dp, vertical = 8.dp))
            }
        }
        AndroidView(
            modifier = Modifier.fillMaxWidth().weight(1f),
            factory = { ctx ->
                WebView(ctx).apply {
                    holder[0] = this
                    settings.javaScriptEnabled = true
                    settings.domStorageEnabled = true
                    settings.loadWithOverviewMode = true
                    settings.useWideViewPort = true
                    settings.builtInZoomControls = true
                    settings.displayZoomControls = false
                    settings.mixedContentMode = WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE
                    webViewClient = object : WebViewClient() {
                        override fun shouldOverrideUrlLoading(
                            view: WebView?, request: WebResourceRequest?): Boolean {
                            val u = request?.url?.toString() ?: return true
                            // http/https留在App内;其他scheme(唤起外部App)拦截不跳
                            return !(u.startsWith("https://") || u.startsWith("http://"))
                        }
                        override fun onReceivedError(view: WebView?,
                            request: WebResourceRequest?, error: WebResourceError?) {
                            if (request?.isForMainFrame == true)
                                loadError = "原文在App内没打开（网络或官方站限制），可重试或用下方浏览器兜底。"
                        }
                    }
                    webChromeClient = object : WebChromeClient() {
                        override fun onProgressChanged(view: WebView?, newProgress: Int) {
                            progress = newProgress
                        }
                    }
                    loadUrl(url)
                }
            },
            update = { view ->
                holder[0] = view
                if (view.url != url && view.tag != url) { view.tag = url; view.loadUrl(url) }
            }
        )
    }
}
@Composable
fun WebPageView(title: String, url: String, onBack: () -> Unit) {
    val ctx = LocalContext.current
    Column(Modifier.fillMaxSize()) {
        TopBar(title.ifEmpty { "原文" }, onBack)
        Text("正在App内看原文，点页面里的链接也不会跳出去。", fontSize = 12.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 6.dp))
        InAppWebView(url, Modifier.weight(1f).fillMaxWidth().padding(horizontal = 8.dp))
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Button(onClick = onBack, Modifier.weight(1f).heightIn(min = 50.dp),
                shape = RoundedCornerShape(14.dp),
                colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                Text("看完返回", fontWeight = FontWeight.Bold, fontSize = 15.sp)
            }
            OutlinedButton(onClick = {
                try { ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) }
                catch (e: Exception) { Toast.makeText(ctx, "打不开链接", Toast.LENGTH_SHORT).show() }
            }, Modifier.weight(1f).heightIn(min = 50.dp), shape = RoundedCornerShape(14.dp)) {
                Text("浏览器打开（兜底）", color = Teal, fontSize = 14.sp)
            }
        }
    }
}

@Composable
fun RootView() {
    val ctx = LocalContext.current
    // v140: 首屏先出,Store(读十余个JSON文件/题包摘要)与66课大JSON解析移IO后台,
    // 旧版在主线程remember里同步做完才画第一帧,是黑屏/卡死主因。只初始化一次。
    var store by remember { mutableStateOf<Store?>(null) }
    LaunchedEffect(Unit) {
        if (store == null) store = withContext(Dispatchers.IO) {
            LESSON_SEQUENCE.size // 66课解析在后台,首页主卡只读缓存
            Store(ctx.applicationContext)
        }
    }
    val readyStore = store
    SideEffect { if (readyStore != null) activeStore = readyStore }
    if (readyStore == null) {
        Column(Modifier.fillMaxSize().padding(horizontal = 24.dp),
            verticalArrangement = Arrangement.Center,
            horizontalAlignment = Alignment.CenterHorizontally) {
            Text("考公学习", fontSize = 22.sp, fontWeight = FontWeight.Bold, color = Teal)
            Spacer(Modifier.height(16.dp))
            CircularProgressIndicator(color = Teal)
            Spacer(Modifier.height(12.dp))
            Text("正在打开学习进度…", fontSize = 14.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        return
    }
    RootContent(readyStore)
}

@Composable
fun RootContent(store: Store) {
    val ctx = LocalContext.current
    // v141 底栏:0行测 1申论 2学习(中间,默认进入) 3课程 4我的;新key丢弃旧版页签存档防串位
    var tab by rememberSaveable(key = "tab_v141") { mutableIntStateOf(2) }
    // v144 原生切片开关（默认翻开 true）：只换行测(tab0)/学习(tab2) 两页内容，
    // 申论/课程/我的与全部子页仍走旧 Screen 栈（带练/模考计时/同步/批改不丢）。
    // 回滚：「我的」页开关关掉立即回旧五页（双向），或改默认值 false 出包。
    // 不要按旧 entry patch 在 RootView 尾部整页替换 RootContent——那会丢旧栈。
    var sliceOn by remember {
        mutableStateOf(
            ctx.getSharedPreferences("kaogong", Context.MODE_PRIVATE)
                .getBoolean("kgNativeSlice", true)
        )
    }
    // v147:Room 建库移 IO 后台(旧版 remember 主线程建 Room),建好前先走旧页
    var kgStore by remember(sliceOn) { mutableStateOf<KgNativeStore?>(null) }
    LaunchedEffect(sliceOn) {
        kgStore = if (sliceOn) withContext(Dispatchers.IO) {
            KgNativeStore.open(ctx.applicationContext)
        } else null
    }
    // 影子灌库与入口开关解耦：无条件后台启动，sliceOn 只控制 tab0/tab2 的 UI
    // 分流、不控制灌库——开关关着走旧五页时也先把新库灌好，将来翻开不用等
    // 首次灌库（上方 kgStore 仍只在 sliceOn 时建，那是 UI 用的，不影响灌库：
    // 导入器走 KgDatabase 单例，与 kgStore 同一实例）。复用 RootView 已异步
    // 建好的 readyStore（即本 store 参数），不在此同步建 Store，防黑屏回归；
    // v147:导入器改由下方串行启动队列最后空闲跑(runOnce 静态锁去重+
    // meta 断点续灌),不再与启动链并发。未真机验。
    val stackSaver = remember(store) {
        listSaver<List<Screen>, String>(
            save = { list -> list.mapNotNull { encodeScreen(it) } },
            restore = { routes -> routes.mapNotNull { decodeScreen(it, store) } }
        )
    }
    var stack by rememberSaveable(stateSaver = stackSaver) {
        mutableStateOf<List<Screen>>(emptyList())
    }
    var lastBackAt by remember { mutableLongStateOf(0L) }
    val current = stack.lastOrNull()
    val haptic = LocalHapticFeedback.current
    fun pop() { stack = stack.dropLast(1) }
    fun push(sc: Screen) {
        if (stack.lastOrNull() != sc) {
            haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove) // v143 点按即时触感,不等页面组合完
            stack = stack + sc
        }
    }
    // v143 导航骨架门:目标页先出骨架一帧,重组合延后,按键不再像卡死
    val navToken = remember(current, tab) { Any() }
    var shownNav by remember { mutableStateOf<Any?>(null) }
    LaunchedEffect(navToken) { delay(16); shownNav = navToken }

    // v147 串行启动队列(根治三路并发):预取→题包→(自动同步开才)云同步→
    // 空闲后导入器最后跑。旧版 prefetch+pullIsoPack+cloudPull+导入器并发
    // 抢内存/IO,是冷启动闪退主因之一。自动同步默认关:启动不拉云端进度。
    LaunchedEffect(store) {
        delay(350) // 先让首屏画完再跑后台活,不抢第一帧
        try { store.prefetchNow() } catch (e: Exception) { }
        try { store.pullIsoPackNow() } catch (e: Exception) { }
        if (store.syncAutoEnabled) {
            try { store.cloudPull() } catch (e: Exception) { }
        }
        delay(60_000) // 空闲后再灌库,不与首屏/答题抢资源;断点续灌不丢
        // v148空闲判断:模考/答题/带练中不跑,每30秒再看,最多顺延10次后仍忙就放弃本次
        // (下次启动再跑,断点续灌不丢),不在考试中途抢IO灌库。
        var idleWaits = 0
        while (idleWaits < 10) {
            val top = stack.lastOrNull()
            val busy = top is Screen.MockExam || top is Screen.Quiz ||
                top is Screen.LessonQuiz || top is Screen.Coach ||
                top is Screen.Instant || top is Screen.SzQuiz || top is Screen.Review
            if (!busy) break
            idleWaits++; delay(30_000)
        }
        if (idleWaits < 10) try {
            withContext(Dispatchers.IO) {
                KgBankImporter(ctx.applicationContext, store, KgFtsMode.OFF).runOnce()
            }
        } catch (e: Exception) { }
    }
    // 返回层级：子页逐级退 → 非学习页签先回中间「学习」页 → 学习页双击返回才退出（防误触）
    BackHandler(enabled = stack.isNotEmpty()) { pop() }
    BackHandler(enabled = stack.isEmpty() && tab != 2) { tab = 2 }
    BackHandler(enabled = stack.isEmpty() && tab == 2) {
        val now = System.currentTimeMillis()
        if (now - lastBackAt < 2000) (ctx as? android.app.Activity)?.finish()
        else {
            lastBackAt = now
            Toast.makeText(ctx, "再按一次返回退出", Toast.LENGTH_SHORT).show()
        }
    }

    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        // 安全区：内容避开状态栏/导航栏/刘海，底栏由 NavigationBar 自带导航区内边距
        contentWindowInsets = WindowInsets.systemBars,
        bottomBar = {
            if (current == null) {
                Column {
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant, thickness = 1.dp)
                    NavigationBar(
                        // v147 苹果风毛玻璃底栏:半透明面+细分隔线(Compose 无真模糊,
                        // 用高透明度面色近似,不破坏点击与安全区)
                        containerColor = MaterialTheme.colorScheme.surface.copy(alpha = 0.86f),
                        tonalElevation = 0.dp
                    ) {
                        listOf("行测", "申论", "学习", "课程", "我的").forEachIndexed { i, label ->
                            NavigationBarItem(
                                selected = tab == i,
                                onClick = {
                                    if (tab != i) haptic.performHapticFeedback(
                                        HapticFeedbackType.TextHandleMove)
                                    tab = i
                                },
                                icon = { TabIcon(i, if (tab == i) Teal else MaterialTheme.colorScheme.onSurfaceVariant) },
                                label = { Text(label, fontSize = 11.sp, fontWeight = if (i == 2) FontWeight.Bold else FontWeight.Normal, color = if (tab == i) Teal else MaterialTheme.colorScheme.onSurfaceVariant) },
                                colors = NavigationBarItemDefaults.colors(
                                    indicatorColor = Color.Transparent,
                                    selectedIconColor = Teal, selectedTextColor = Teal,
                                    unselectedIconColor = MaterialTheme.colorScheme.onSurfaceVariant,
                                    unselectedTextColor = MaterialTheme.colorScheme.onSurfaceVariant
                                )
                            )
                        }
                    }
                }
            }
        }
    ) { padding ->
        Box(Modifier.padding(padding).imePadding()) {
            if (store.writeError.isNotEmpty()) {
                Text(store.writeError, color = Color.White, fontSize = 13.sp,
                    modifier = Modifier.align(Alignment.TopCenter).fillMaxWidth()
                        .background(MaterialTheme.colorScheme.error).padding(10.dp))
            }
            // v140: 三锁判定remember缓存,重组不再反复扫课表/正则
            val mockOk = remember(store.roundPassed, store.lessonPassed,
                store.mockHistory, store.mockProgressJson) { mockUnlocked(store) }
            val essayOk = remember(store.roundPassed, store.lessonPassed, store.teach5,
                store.essayDrafts, store.aiGrades, store.essayDraftRecs) {
                essayUnlocked(ctx, store) }
            val practiceOk = remember(store.roundPassed, store.lessonPassed) {
                practiceUnlocked(ctx, store) }
            // v134 绕锁守卫:恢复栈/深链进练习/申论/模考类页面同样过三锁,不只靠入口隐藏
            val guardLock: Triple<String, String, () -> Unit>? = when {
                current is Screen.MockExam ||
                    current is Screen.MockReview ->
                    if (mockOk) null else Triple("模拟考试还没开",
                        "整卷最后练：必修过关 6 课后这里自动开（选修不算）。先一课一课学会。",
                        { stack = emptyList(); tab = 3 })
                current is Screen.EssayList || current is Screen.EssayDetail ->
                    if (essayOk) null else Triple("申论真题还没开",
                        "先过关 1 节申论课（老师带你找动作句、删字、拼装），这里自动开，不用一上来空白写。",
                        { stack = emptyList(); tab = 2; coachTodayLesson(store)?.first?.let { push(Screen.Coach(it)) } })
                // v138 范文/时政/全部工具页首日不锁(先带练);每日/弱项/自定义/闪卡等练习工具仍过练习锁
                current is Screen.Quiz || current is Screen.Daily ||
                    current is Screen.Custom || current is Screen.Weak ||
                    current is Screen.Cats || current is Screen.Instant ||
                    current is Screen.Review || current is Screen.Recite ->
                    if (practiceOk) null else Triple("练习已开放",
                        "课程与刷题已全部开放，直接练。",
                        { stack = emptyList(); tab = 2; coachTodayLesson(store)?.first?.let { push(Screen.Coach(it)) } })
                else -> null
            }
            if (shownNav !== navToken) {
                NavSkeleton(navTitle(current, tab))
            } else if (guardLock != null) {
                Column(Modifier.fillMaxSize().padding(horizontal = 16.dp, vertical = 12.dp)) {
                    LockedCard(guardLock.first, guardLock.second, "去学当前一步", guardLock.third)
                }
            } else when (current) {
                is Screen.Quiz -> QuizView(current.catKey, current.title, current.count, store,
                    onFinish = { sc, t -> when {
                        current.title == "每日独立验收" ->
                            store.recordTeach5Result("dailyVerify", todayStr(), sc, t, 4)
                        current.title.startsWith("变式验收") && current.excludeKey.isNotEmpty() ->
                            store.recordTeach5Result("variant", current.excludeKey, sc, t, 4)
                        else -> Unit
                    } }, excludeKey = current.excludeKey) { pop() }
                is Screen.Tools -> ToolsView(store, { push(it) }, { pop() },
                    openEssay = { stack = emptyList(); tab = 1 })
                is Screen.Stats -> StatsView(store) { pop() }
                is Screen.Daily -> QuizView("__daily__", "每日一练", 10, store,
                    onFinish = { sc, t -> store.dailyDay = todayStr(); store.dailyScore = sc.toString() + "/" + t; store.checkinToday() }) { pop() }
                is Screen.Custom -> CustomQuizView(store, { k, t, n -> push(Screen.Quiz(k, t, n)) }) { pop() }
                is Screen.Weak -> WeakView(store, { k, t -> push(Screen.Quiz(k, t)) }) { pop() }
                is Screen.Recite -> ReciteView(store) { pop() }
                is Screen.BiliPath -> BiliPathView(store,
                    { k, t -> push(Screen.Quiz(k, t)) }) { pop() }
                is Screen.ShenlunTutorial -> ShenlunTutorialView { pop() }
                is Screen.GongjiPack -> StudyPackView("公共基础知识速记", "五模块50张速记卡+自编小测30题。原创整理，只借分类结构。", GONGJI_PACK) { pop() }
                is Screen.InterviewPack -> StudyPackView("事业单位面试结构化", "四类题型框架+8道自编例题逐字稿+7天计划+考场清单。原创整理，只借题型结构。", INTERVIEW_PACK) { pop() }
                is Screen.Resources -> ResourcesView(store,
                    { push(Screen.ResourceDetail(it.title, it.body, it.srcName, it.srcUrl)) }) { pop() }
                is Screen.ResourceDetail -> ResourceDetailView(current.title, current.body,
                    current.srcName, current.srcUrl) { pop() }
                is Screen.Materials -> MaterialsView(store) { pop() }
                is Screen.Ciyu -> CiyuView(store) { pop() }
                is Screen.Siyilu -> SiyiluView(store) { pop() }
                is Screen.NormWords -> NormWordsView { pop() }
                is Screen.Instant -> InstantQuizView(current.title, current.questions, store,
                    moduleOf = { it.mod.ifEmpty { current.title } }, src = current.title,
                    recordMain = !current.removeWrong,
                    afterAnswerNote = { i ->
                        if (!current.review) null else {
                            val q0 = current.questions.getOrNull(i)
                            val r = q0?.let { store.reviewQueue.firstOrNull { it.key == qKeyOf(q0) } }
                            if (r == null) null else
                                (if (r.errTag.isNotEmpty()) "上次系统猜测的错因：${errName(r.errTag)}"
                                 else "上次没猜错因") +
                                (if (r.exp.isNotEmpty()) " · 上次经验：${r.exp}" else "") +
                                "（答前没预告，答后对照）"
                        }
                    },
                    onAnswer = { _, q, ok ->
                        if (current.review) store.completeReview(qKeyOf(q), ok, q.fallback, q.seenAnswer)
                        if (current.removeWrong && !ok)
                            store.scheduleReview(q.mod.ifEmpty { current.title }, q,
                                store.wrong.firstOrNull { it.key == qKeyOf(q) }?.kpId ?: "")
                        if (current.removeWrong && ok) {
                            store.wrong.firstOrNull {
                                it.key == qKeyOf(q) || (q.id != 0 && it.qid == q.id)
                            }?.let { store.removeWrong(it) }
                        }
                    }) { pop() }
                is Screen.Cats -> CategoryPageView(store, { k, t, n -> push(Screen.Quiz(k, t, n)) }) { pop() }
                is Screen.EssayList -> EssayListView(current.cat, current.entries,
                    { push(Screen.EssayDetail(it)) }, { pop() }, store)
                is Screen.EssayDetail -> EssayDetailView(current.entry, store, { pop() },
                    { push(Screen.Coach(it)) })
                is Screen.WrongCats -> WrongCategoryView(store,
                    { push(Screen.WrongList(it)) }) { pop() }
                is Screen.WrongList -> WrongListView(current.cat, store,
                    { push(Screen.WrongDetail(it)) }) { pop() }
                is Screen.WrongDetail -> WrongDetailView(current.item, store, { pop() },
                    { k, t, n, ex -> push(Screen.Quiz(k, t, n, ex)) },
                    { push(Screen.Coach(it)) })
                is Screen.Lessons -> LessonListView(store,
                    { push(Screen.Coach(it)) }) { pop() }
                is Screen.LessonDetail -> LessonDetailView(current.lesson, store,
                    { push(Screen.LessonQuiz(current.lesson)) },
                    { k, t, n -> push(Screen.Quiz(k, t, n)) },
                    openCoach = { push(Screen.Coach(it)) }) { pop() }
                is Screen.LessonQuiz -> LessonQuizView(current.lesson, store) { pop() }
                is Screen.Coach -> CoachView(current.lesson, store, current.segment,
                    openCoachPick = { push(Screen.CoachPick) },
                    openNextCoach = { stack = stack.dropLast(1) + Screen.Coach(it) },
                    openEssay = { stack = emptyList(); tab = 1 },
                    openLessonQuiz = { push(Screen.LessonQuiz(it)) },
                    openDetail = { push(Screen.LessonDetail(it)) }) { pop() }
                is Screen.CoachPick -> CoachPickView(store,
                    { push(Screen.Coach(it)) }) { pop() }
                is Screen.Sample -> SampleLessonView(current.kind, { pop() },
                    openEssay = { stack = emptyList(); tab = 1 },
                    openShizheng = { stack = stack.dropLast(1) + Screen.Shizheng })
                is Screen.FavList -> FavListView(store,
                    { push(Screen.FavDetail(it)) }) { pop() }
                is Screen.FavDetail -> FavDetailView(current.item, store) { pop() }
                is Screen.Shizheng -> ShizhengView(store,
                    { push(Screen.SzMonthDetail(it)) },
                    { qs, redo -> push(Screen.SzQuiz(qs, redo)) },
                    openSample = { push(Screen.Sample("shizheng")) }) { pop() }
                is Screen.SzMonthDetail -> SzMonthView(current.month,
                    openWeb = { t, u -> push(Screen.WebPage(t, u)) }) { pop() }
                is Screen.WebPage -> WebPageView(current.title, current.url) { pop() }
                is Screen.SzQuiz -> SzQuizView(current.questions, current.redo, store) { pop() }
                is Screen.MockList -> MockListView(store,
                    { push(Screen.MockExam(it, false)) },
                    { push(Screen.MockExam(null, true)) },
                    { push(Screen.MockReview) }, { pop() },
                    locked = !mockOk,
                    onGoLesson = { stack = emptyList(); tab = 2; coachTodayLesson(store)?.first?.let { push(Screen.Coach(it)) } },
                    openEssay = { stack = emptyList(); tab = 1 })
                is Screen.MockExam -> MockExamView(current.mock, current.resume, store,
                    { pop() }, { stack = stack.dropLast(1) + Screen.MockReview },
                    { push(Screen.Coach(it)) }, { k, t, n -> push(Screen.Quiz(k, t, n)) }) // 复盘返回回列表,不重开考试
                is Screen.MockReview -> MockReviewView(store, { pop() },
                    { push(Screen.Coach(it)) }, { k, t, n -> push(Screen.Quiz(k, t, n)) })
                is Screen.Review -> ReviewQuizView(store) { pop() }
                // v144 切片：tab0/2 共用同一调用点渲染 KgSliceTabContent（内部 route
                // 状态切页不重置）。子任务 F：练习锁收进切片 KgSliceCore 统一判定
                // （行测模块/学习书架/题目/做题同口径，legacyStore=store 为判定源），
                // 入口层不再另判 tab0，避免双锁口径漂移；分类练仍走旧栈守卫。
                // 其余页签与子页全走旧逻辑。
                else -> if (sliceOn && kgStore != null && (tab == 0 || tab == 2)) {
                    KgSliceTabContent(
                        store = kgStore!!,
                        tab = tab,
                        onGoTab = { tab = it },
                        onOpenMock = { push(Screen.MockList) },
                        onOpenTodayTeaching = {
                            val today = coachTodayLesson(store)?.first
                            if (today != null) push(Screen.Coach(today))
                            else push(Screen.Lessons)
                        },
                        onOpenTools = { push(Screen.Tools) },
                        // 子任务 E:旧 Store 同一实例(出口复测卡/单账写穿/展示互读);
                        // 分类练/时政答题链进旧 Screen 栈(练习锁由旧守卫判定,
                        // 时政页不锁先带练,与旧学习页口径一致)
                        legacyStore = store,
                        onOpenCats = { push(Screen.Cats) },
                        onOpenShizhengLegacy = { push(Screen.Shizheng) },
                        onOpenFanwen = { push(Screen.Sample("fanwen")) },
                        onOpenWrong = { push(Screen.WrongCats) },
                        onExitToLegacy = {
                            ctx.getSharedPreferences("kaogong", Context.MODE_PRIVATE)
                                .edit().putBoolean("kgNativeSlice", false).apply()
                            sliceOn = false
                        },
                    )
                } else when (tab) {
                    2 -> HomeView(store,
                        openCats = { push(Screen.Cats) },
                        openLessons = { push(Screen.Lessons) },
                        openLesson = { push(Screen.Coach(it)) },
                        openMock = { push(Screen.MockList) },
                        openShizheng = { push(Screen.Shizheng) },
                        openBili = { push(Screen.BiliPath) },
                        openShenlun = { push(Screen.ShenlunTutorial) },
                        openQuiz = { k, t, n -> push(Screen.Quiz(k, t, n)) },
                        openWrongRedo = { push(Screen.Instant("错题重练",
                            store.wrong.take(5).map { w -> Question(w.qid, w.stem, w.options,
                                w.answer, w.explain, w.material, w.module,
                                origKey = w.key) }, true)) },
                        openReview = { push(Screen.Review) },
                        openEssay = { tab = 1 },
                        openCoach = { push(Screen.Coach(it)) },
                        openCoachPick = { push(Screen.CoachPick) },
                        openWrongCats = { push(Screen.WrongCats) },
                        openFanwen = { push(Screen.Sample("fanwen")) },
                        openMine = { tab = 4 },
                        openAllCourses = { tab = 3 },
                        openScreen = { push(it) })
                    3 -> RepeatView(store,
                        openLessons = { push(Screen.Lessons) },
                        openLesson = { push(Screen.Coach(it)) },
                        openMock = { push(Screen.MockList) },
                        openBili = { push(Screen.BiliPath) },
                        openShenlun = { push(Screen.ShenlunTutorial) },
                        openQuiz = { k, t, n -> push(Screen.Quiz(k, t, n)) },
                        openWrongRedo = { push(Screen.Instant("错题重练",
                            store.wrong.take(5).map { w -> Question(w.qid, w.stem, w.options,
                                w.answer, w.explain, w.material, w.module,
                                origKey = w.key) }, true)) },
                        openReview = { push(Screen.Review) },
                        openEssay = { tab = 1 },
                        openWrongCats = { push(Screen.WrongCats) })
                    0 -> PracticeView(store, { k, t, n -> push(Screen.Quiz(k, t, n)) },
                        { push(Screen.Lessons) }, { push(Screen.MockList) },
                        { push(Screen.Shizheng) }, { push(Screen.Tools) },
                        { push(Screen.Cats) },
                        locked = !practiceOk,
                        mockLocked = !mockOk,
                        onGoLesson = { tab = 2; coachTodayLesson(store)?.first?.let { push(Screen.Coach(it)) } })
                    1 -> EssayView(store, { cat, entries -> push(Screen.EssayList(cat, entries)) }, { push(Screen.EssayDetail(it)) }, { l, seg -> push(Screen.Coach(l, seg)) },
                        locked = !essayOk,
                        onGoLesson = { tab = 2; coachTodayLesson(store)?.first?.let { push(Screen.Coach(it)) } })
                    else -> MineView(store, { push(Screen.WrongCats) },
                        { push(Screen.FavList) }, { push(Screen.Coach(it)) },
                        sliceOn = sliceOn,
                        onSliceToggle = { on ->
                            ctx.getSharedPreferences("kaogong", Context.MODE_PRIVATE)
                                .edit().putBoolean("kgNativeSlice", on).apply()
                            sliceOn = on
                        })
                }
            }
        }
    }
}

@Composable
fun TopBar(title: String, onBack: (() -> Unit)? = null) {
    // v147 苹果风:一级页大标题(28sp 粗体、无分隔线),二级页小标题+返回
    Column(Modifier.fillMaxWidth().background(MaterialTheme.colorScheme.background)) {
        if (onBack == null) {
            Text(title, fontSize = 28.sp, lineHeight = 34.sp, fontWeight = FontWeight.Bold,
                maxLines = 1, overflow = TextOverflow.Ellipsis,
                color = MaterialTheme.colorScheme.onSurface,
                modifier = Modifier.fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 8.dp))
        } else {
            Row(Modifier.fillMaxWidth().heightIn(min = 48.dp)
                    .padding(horizontal = 16.dp, vertical = 2.dp),
                verticalAlignment = Alignment.CenterVertically) {
                Text("‹ 返回", color = Teal, fontSize = 15.sp,
                    modifier = Modifier.clip(RoundedCornerShape(8.dp))
                        .clickable { onBack() }.padding(horizontal = 4.dp, vertical = 8.dp))
                Text(title, fontSize = 17.sp, lineHeight = 23.sp, fontWeight = FontWeight.Bold,
                    maxLines = 1, overflow = TextOverflow.Ellipsis,
                    color = MaterialTheme.colorScheme.onSurface,
                    modifier = Modifier.weight(1f).padding(start = 6.dp))
            }
            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant, thickness = 0.5.dp)
        }
    }
}


// ================= 学习进度(原经验树精简) =================
// 66 微课一轮反复学：示范先行 → 照着做 → 一句话方法 → 错题标错因挂经验树 →
// 1/3/7/14 天空白复测 → 轮末只攻红标弱项+错题 → 一键开新轮比掌握度。
// 今日任务按当前进度生成，不按日期排计划；没学完不赶、学完了开新轮。
data class RedFlag(val title: String, val detail: String, val lesson: Lesson?, val severity: Int)

// 经验树掌握度 L0-L4：L0未学 L1理解(苏格拉底卡完成/有作答) L2练习(测过未过关或正确率<70%)
// L3独立(本轮过关+样本≥5且正确率≥70%) L4稳固(过关+样本≥20且≥80%+无本课错题/待复测)
val MASTERY_LABELS = listOf("未学", "理解", "练习", "独立", "稳固")
fun masteryLevel(store: Store, lesson: Lesson): Int {
    val kp = store.kpStats[kpIdForLesson(lesson.id)]
    val attempts = kp?.first ?: 0
    val acc = if (attempts > 0) (kp!!.second * 100 / attempts) else 0
    val passed = lesson.id in store.roundPassed
    val socDone = store.teach5Obj("socratic", lesson.id)?.optBoolean("done") == true
    val wrongKp = store.wrong.count { it.kpId == kpIdForLesson(lesson.id) }
    val pending = store.reviewQueue.count { it.kpId == kpIdForLesson(lesson.id) }
    return when {
        passed && attempts >= 20 && acc >= 80 && wrongKp == 0 && pending == 0 -> 4
        passed && attempts >= 5 && acc >= 70 -> 3
        store.roundBest[lesson.id] != null || attempts >= 3 -> 2
        socDone || attempts > 0 -> 1
        else -> 0
    }
}
fun masteryText(store: Store, lesson: Lesson): String =
    "掌握：" + MASTERY_LABELS[masteryLevel(store, lesson)]

// 红标弱项：随堂测本轮未过关 / 本课错题≥2 / 知识点正确率<60%（样本够才算）
fun redFlags(store: Store): List<RedFlag> {
    val out = mutableListOf<RedFlag>()
    for (l in LESSONS) {
        val reasons = mutableListOf<String>()
        var sev = 0
        val rb = store.roundBest[l.id]
        val line = if (l.id in ADV_LESSONS) 0.8 else 0.7
        if (rb != null && rb.second > 0 && rb.first.toDouble() / rb.second < line) {
            reasons += "${rb.first}/${rb.second}"
            sev += 30 + ((line - rb.first.toDouble() / rb.second) * 100).toInt()
        }
        val wrongKp = store.wrong.count { it.kpId == kpIdForLesson(l.id) }
        if (wrongKp >= 2) { reasons += "错题 $wrongKp"; sev += wrongKp * 10 }
        val kp = store.kpStats[kpIdForLesson(l.id)]
        if (kp != null && kp.first >= 5) {
            val acc = kp.second * 100 / kp.first
            if (acc < 60) { reasons += "$acc%"; sev += 60 - acc }
        }
        if (reasons.isNotEmpty())
            out += RedFlag("${l.id} ${l.title}", reasons.joinToString(" · "), l, sev)
    }
    for (m in MODULES) {
        val reasons = mutableListOf<String>()
        var sev = 0
        val wrongMod = store.wrong.count { it.module == m.name }
        if (wrongMod >= 5) { reasons += "错题 $wrongMod"; sev += wrongMod * 4 }
        val kp = store.kpStats[kpIdForModule(m.name)]
        if (kp != null && kp.first >= 10) {
            val acc = kp.second * 100 / kp.first
            if (acc < 60) { reasons += "$acc%"; sev += 60 - acc }
        }
        if (reasons.isNotEmpty()) out += RedFlag(m.name, reasons.joinToString(" · "), LESSONS.firstOrNull { it.mod == m.name }, sev)
    }
    return out.sortedByDescending { it.severity }
}

fun quizKeyForModule(mod: String): String = when (mod) {
    "言语理解" -> "言语理解与表达"
    else -> mod
}

@Composable
fun TodayRow(icon: String, title: String, detail: String,
             action: String? = null, onAction: (() -> Unit)? = null) {
    // icon 传完整词（微课/复测/错题/练习/申论/模考），不再单字「课/测」看不懂
    Row(Modifier.fillMaxWidth().padding(vertical = 5.dp), verticalAlignment = Alignment.Top) {
        Text(icon, color = Teal, fontWeight = FontWeight.Bold, fontSize = 12.sp,
            textAlign = androidx.compose.ui.text.style.TextAlign.Center,
            modifier = Modifier.width(44.dp).clip(RoundedCornerShape(8.dp))
                .background(MaterialTheme.colorScheme.primaryContainer)
                .padding(horizontal = 4.dp, vertical = 5.dp))
        Column(Modifier.weight(1f).padding(start = 10.dp),
            verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, fontWeight = FontWeight.SemiBold, fontSize = 15.sp, lineHeight = 21.sp)
            Text(detail, fontSize = 12.sp, lineHeight = 17.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        if (action != null && onAction != null) {
            Text(action, color = Teal, fontWeight = FontWeight.Bold, fontSize = 14.sp,
                modifier = Modifier.clip(RoundedCornerShape(8.dp))
                    .background(Teal.copy(alpha = 0.12f))
                    .clickable(role = Role.Button) { onAction() }
                    .padding(horizontal = 14.dp, vertical = 10.dp))
        }
    }
}

// v115 把握度/错因改系统判断:用户不再自报。字段语义不变(confidence/errTag 照旧落盘同步),
// 只改赋值来源:答对用时>=4s=确定(sure),答对<4s=蒙的(guess,疑似掌握排复测),答错=不确定(unsure)。
fun sysConfidenceCode(ok: Boolean, secs: Int): String = when {
    !ok -> "unsure"
    secs in 0..3 -> "guess"
    else -> "sure"
}
fun sysConfidenceCn(ok: Boolean, secs: Int): String = when (sysConfidenceCode(ok, secs)) {
    "guess" -> "蒙的"; "unsure" -> "不确定"; else -> "确定"
}
// 错因系统默认:超时=时间不够,答太快答错=审题漏条件,其余=步骤漏一步(现有枚举中最接近"方法执行",不新造枚举)
fun sysErrTag(module: String, secs: Int): String = when {
    secs > timeLimitSecs(module) -> "ERR_TIME"
    secs in 1..3 -> "ERR_READ"
    else -> "ERR_STEP"
}
@Composable
fun SysErrNote(code: String) {
    val act = ERR_ACTIONS[code]
    Text("系统猜测的错因（可能不准）：${errName(code)}" + (if (act != null) " · ${act.second}（${act.first}）" else ""),
        fontSize = 13.sp, lineHeight = 19.sp, color = Teal,
        modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
            .background(Teal.copy(alpha = 0.10f)).padding(12.dp))
}

// v92错因→训练动作(行测七错因) + 申论失分四类
val ERR_ACTIONS = mapOf(
 "ERR_CONCEPT" to ("去补这课/同类题" to "概念没懂先补课再做同类题"),
 "ERR_READ" to ("审题练同类题" to "先圈限定词再做同类题"),
 "ERR_STEP" to ("步骤练同类题" to "按步骤链慢做同类题"),
 "ERR_CALC" to ("限时计算练" to "同类题限时练速度"),
 "ERR_TRAP" to ("防陷阱同类题" to "逐项排除练同类题"),
 "ERR_TIME" to ("限时练" to "去练习页限时做一组"),
 "ERR_GUESS" to ("补课+复测" to "答太快先补课确认，排复测"))
@Composable
fun ErrActionRow(code: String, kpId: String = "", onCoach: () -> Unit = {},
                 onSimilar: () -> Unit = {}) {
    val a = ERR_ACTIONS[code] ?: return
    val toCoach = (code == "ERR_CONCEPT" || code == "ERR_STEP" || code == "ERR_GUESS") &&
        kpId.startsWith("kp-l")
    Row(verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("下一步训练：${a.second}。", fontSize = 13.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.weight(1f))
        Text(a.first + " ›", color = Teal, fontWeight = FontWeight.Bold, fontSize = 13.sp,
            modifier = Modifier.clip(RoundedCornerShape(99.dp))
                .background(Teal.copy(alpha = 0.12f))
                .clickable(role = Role.Button) { if (toCoach) onCoach() else onSimilar() }
                .padding(horizontal = 12.dp, vertical = 8.dp))
    }
}
fun essayLossCat(name: String): Pair<String,String> = when {
    Regex("审题|题意|任务").containsMatchIn(name) -> "审题" to "审题四步带练"
    Regex("要点|内容|材料").containsMatchIn(name) -> "要点" to "材料加工找点带练"
    Regex("结构|逻辑|条理").containsMatchIn(name) -> "结构" to "回申论页重写结构"
    else -> "语言" to "对照规范词改二稿"
}
// v92二稿diff:句级LCS,红删绿增
fun splitSentences(t: String): List<String> {
    var a = t.replace("\r", "").split(Regex("(?<=[。！？；\\n])"))
        .map { it.trim() }.filter { it.isNotEmpty() }
    if (a.size < 2 && t.length > 40) a = t.chunked(24)
    return a.take(200)
}
// 二稿/diff 回显审题四步：对照 diff 看哪一步补上了、哪一步还漏(不用勾选)
@Composable
fun ShentiFourStepRecap() {
    val labels = listOf("点要交什么", "圈对象字数", "一段段找点", "点交成什么样")
    val shown = labels.mapIndexed { i, t -> "${i + 1} $t" }.joinToString(" → ")
    Text("审题四步回显：$shown。对照下面增删看二稿哪一步补上了、哪一步还漏。",
        fontSize = 13.sp, lineHeight = 19.sp, color = Teal,
        modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
            .background(Teal.copy(alpha = 0.10f)).padding(12.dp))
}
@Composable
fun DraftDiffText(draft1: String, draft2: String) {
    val text = remember(draft1, draft2) {
        val A = splitSentences(draft1); val B = splitSentences(draft2)
        val n = A.size; val m = B.size
        val dp = Array(n + 1) { IntArray(m + 1) }
        for (i in n - 1 downTo 0) for (j in m - 1 downTo 0)
            dp[i][j] = if (A[i] == B[j]) dp[i + 1][j + 1] + 1
                else maxOf(dp[i + 1][j], dp[i][j + 1])
        buildAnnotatedString {
            var x = 0; var y = 0
            while (x < n && y < m) {
                when {
                    A[x] == B[y] -> { append(A[x] + " "); x++; y++ }
                    dp[x + 1][y] >= dp[x][y + 1] -> {
                        withStyle(SpanStyle(background = Color(0x2EDC3C3C),
                            textDecoration = TextDecoration.LineThrough)) { append(A[x] + " ") }
                        x++
                    }
                    else -> {
                        withStyle(SpanStyle(background = Color(0x3840B45A),
                            fontWeight = FontWeight.SemiBold)) { append(B[y] + " ") }
                        y++
                    }
                }
            }
            while (x < n) {
                withStyle(SpanStyle(background = Color(0x2EDC3C3C),
                    textDecoration = TextDecoration.LineThrough)) { append(A[x] + " ") }; x++
            }
            while (y < m) {
                withStyle(SpanStyle(background = Color(0x3840B45A),
                    fontWeight = FontWeight.SemiBold)) { append(B[y] + " ") }; y++
            }
        }
    }
    Text(text, fontSize = 14.sp, lineHeight = 26.sp)
}
@Composable
fun PointsChangeList(grade1: JSONObject?, grade2: JSONObject?) {
    val p1 = grade1?.optJSONArray("pointsCheck"); val p2 = grade2?.optJSONArray("pointsCheck")
    if (p1 == null || p2 == null) return
    Text("采分点变化（一稿→二稿）", fontWeight = FontWeight.Bold, color = Teal)
    for (i in 0 until p2.length()) {
        val pc = p2.optJSONObject(i) ?: continue
        val beforeObj = p1.optJSONObject(i)
        val before = beforeObj?.optString("status")?.ifEmpty { null }
            ?: if (beforeObj?.optBoolean("hit") == true) "hit" else "miss"
        val now = pc.optString("status").ifEmpty { if (pc.optBoolean("hit")) "hit" else "miss" }
        val tag = when {
            now == "hit" && before != "hit" -> "＋新增命中"
            now != "hit" && before == "hit" -> "－退步"
            now == "hit" -> "✓保持命中"
            else -> "✗仍漏"
        }
        Text("$tag ${pc.optString("point")}", fontSize = 13.sp, lineHeight = 20.sp,
            color = if (tag.startsWith("＋") || tag.startsWith("✓")) correctColor()
                else MaterialTheme.colorScheme.error)
    }
}
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun LoopStepsBar() {
    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp)) {
        listOf("看我做","照着做","记一句话","易错点","随堂测","错因复盘","1/3/7/14复测").forEach { s ->
            Text(s, fontSize = 12.sp, color = Teal,
                modifier = Modifier.clip(RoundedCornerShape(99.dp))
                    .background(Teal.copy(alpha = 0.12f))
                    .padding(horizontal = 10.dp, vertical = 6.dp))
        }
    }
}
@Composable
fun HomeToolCard(title: String, sub: String, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Column(modifier.cardSurface(14.dp).clickable(role = Role.Button) { onClick() }
        .padding(horizontal = 14.dp, vertical = 12.dp).heightIn(min = 64.dp),
        verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Text(title, fontWeight = FontWeight.Bold, fontSize = 16.sp, color = Teal, maxLines = 1,
            overflow = TextOverflow.Ellipsis)
        Text(sub, fontSize = 12.sp, lineHeight = 16.sp, maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
fun HomeView(store: Store, openCats: () -> Unit, openLessons: () -> Unit,
             openLesson: (Lesson) -> Unit, openMock: () -> Unit, openShizheng: () -> Unit,
             openBili: () -> Unit = {}, openShenlun: () -> Unit = {},
             openQuiz: (String, String, Int) -> Unit = { _, _, _ -> },
             openWrongRedo: () -> Unit = {}, openReview: () -> Unit = {},
             openEssay: () -> Unit = {},
             openCoach: (Lesson) -> Unit = {}, openCoachPick: () -> Unit = {},
             openWrongCats: () -> Unit = {}, openMine: () -> Unit = {},
             openFanwen: () -> Unit = {},
             openAllCourses: () -> Unit = {},
             openScreen: (Screen) -> Unit = {}) {
    // v141 首页(学习页):主卡+范文/时政+错题/弱项+背诵/周卡/每日一练+全部工具;计时卡已删,计时只在模拟考试自动进行
    // v140: 首页数据remember缓存(只随相关状态变),重组不重算;题包拉取走节流
    LaunchedEffect(Unit) { store.pullIsoPack() }
    val exitDue = remember(store.teach5) { exitReviewDueLessons(store) }
    val wrongCount = remember(store.wrong, store.doneVersion) { store.wrongUniqueCount }
    val reviewDueCount = remember(store.reviewQueue) { store.reviewDue.size }
    val weekly = remember { commonsWeeklyLesson() }
    Column(Modifier.fillMaxSize()) {
        TopBar("考公学习")
        Column(Modifier.weight(1f).fillMaxWidth()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 16.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)) {
            // v138 一条线唯一主按钮(到期复测优先,否则必修下一课/未掌握重学/毕业考)
            if (exitDue.isNotEmpty()) ExitReviewDueCard(store)
            else CoachHeroCard(store, openCoach, openCoachPick, openReview, openEssay, openMock)
            // v140: 同行等宽等高(IntrinsicSize.Max+fillMaxHeight),布局匀称无空卡
            Row(Modifier.fillMaxWidth().height(IntrinsicSize.Max),
                horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                HomeToolCard("每日范文", "拆结构6步带练，再仿写整句",
                    Modifier.weight(1f).fillMaxHeight()) { openFanwen() }
                HomeToolCard("每月时政", "先总结带练，再做题",
                    Modifier.weight(1f).fillMaxHeight()) { openShizheng() }
            }
            Row(Modifier.fillMaxWidth().height(IntrinsicSize.Max),
                horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                HomeToolCard("错题本", if (wrongCount > 0) "$wrongCount 道 · 到期复测 $reviewDueCount" else "答错自动收进来",
                    Modifier.weight(1f).fillMaxHeight()) { openWrongCats() }
                HomeToolCard("弱项练习", "按错题数排，先补最弱的",
                    Modifier.weight(1f).fillMaxHeight()) { openScreen(Screen.Weak) }
            }
            Row(Modifier.fillMaxWidth().height(IntrinsicSize.Max),
                horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                HomeToolCard("背诵手册", "词语速记",
                    Modifier.weight(1f).fillMaxHeight()) { openScreen(Screen.Ciyu) }
                HomeToolCard("常识周卡", weekly?.title ?: "去课程页选一门常识",
                    Modifier.weight(1f).fillMaxHeight()) {
                    // v141 无周卡时也直达课程页,不留点了没反应的空按钮
                    val w = weekly; if (w != null) openCoach(w) else openAllCourses()
                }
                HomeToolCard("每日一练", "10 题混合",
                    Modifier.weight(1f).fillMaxHeight()) { openScreen(Screen.Daily) }
            }
            EntryRow("全", "全部工具", "学习 / 行测 / 申论 / 资料") { openScreen(Screen.Tools) }
            Spacer(Modifier.height(4.dp))
        }
    }
}

// v134 出口复测到期次级卡:1道变式点选(真洗牌),答完按1/3/7天推进,不挡主线
@Composable
fun ExitReviewDueCard(store: Store) {
    val due = remember(store.teach5) { exitReviewDueLessons(store) }
    val lesson = due.firstOrNull() ?: return
    // v135 延迟复测换题面:优先题包同模块未露面题;抽不到才用课内回看题并明示不算独立
    // v140: 抽题移IO后台(旧版主线程整包解析+洗牌),抽好前只显占位不换题面
    val dueKey = store.teach5Obj("exitReview", lesson.id)?.optString("due")
    val seenStems = remember(lesson.id) {
        (lesson.quiz + listOfNotNull(lesson.ex, lesson.ex2)).map { it.s }.toSet() }
    var freshQ by remember(lesson.id, dueKey) { mutableStateOf<Question?>(null) }
    var freshLoaded by remember(lesson.id, dueKey) { mutableStateOf(false) }
    LaunchedEffect(lesson.id, dueKey) {
        freshQ = withContext(Dispatchers.IO) {
            store.isoPoolQuestions(lesson.mod, 20, seenStems)
                .firstOrNull { it.o.size >= 2 && it.a in it.o.indices }
        }
        freshLoaded = true
    }
    if (!freshLoaded) {
        Column(Modifier.fillMaxWidth().cardSurface().padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text("到期复测 · ${lesson.id} ${lesson.title}",
                fontWeight = FontWeight.Bold, fontSize = 15.sp, color = Teal)
            Text("正在抽一道没见过的变式题…", fontSize = 13.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        return
    }
    val baseQ = freshQ ?: (lesson.quiz + listOfNotNull(lesson.ex, lesson.ex2))
        .firstOrNull { it.o.size >= 2 && it.a in it.o.indices } ?: return
    val q = remember(lesson.id, baseQ.s, store.teach5Obj("exitReview", lesson.id)?.optString("due")) {
        coachVariant(baseQ, lesson.id.hashCode().toLong() * 131 +
            (store.teach5Obj("exitReview", lesson.id)?.optInt("step") ?: 0))
    }
    var picked by remember(lesson.id, q.s) { mutableStateOf<Int?>(null) }
    var finished by remember(lesson.id) { mutableStateOf(false) }
    if (finished) return
    Column(Modifier.fillMaxWidth().cardSurface().padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("到期复测 · ${lesson.id} ${lesson.title}（" +
            if (freshQ != null) "1 道没见过的变式，不挡主线）"
            else "回看题，刚学过的不算独立；联网抽到新题才算掌握）",
            fontWeight = FontWeight.Bold, fontSize = 15.sp, color = Teal)
        RichText(q.s, 15)
        q.o.forEachIndexed { i, opt ->
            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                .background(when {
                    picked != null && i == q.a -> correctColor().copy(alpha = 0.18f)
                    picked == i -> MaterialTheme.colorScheme.error.copy(alpha = 0.15f)
                    else -> MaterialTheme.colorScheme.surfaceVariant
                })
                .clickable(enabled = picked == null, role = Role.Button) {
                    picked = i
                    store.record(lesson.mod, q, i == q.a, i, "出口复测·${lesson.title}",
                        kpId = kpIdForLesson(lesson.id), stage = "review")
                }.padding(horizontal = 12.dp, vertical = 10.dp)
                .heightIn(min = 48.dp),
                verticalAlignment = Alignment.Top) {
                Text(optLetter(i), fontWeight = FontWeight.Bold, color = Teal,
                    modifier = Modifier.width(28.dp))
                Box(Modifier.weight(1f)) { RichText(opt, 15, imgMaxHeightDp = 120) }
                if (picked != null && i == q.a)
                    Text("✓", fontWeight = FontWeight.Bold, color = correctColor())
            }
        }
        if (picked != null) {
            Text(if (picked == q.a) "答对了 ✓ 这课还记着。" else "答错了 ✗ 明天再复测一次，先看解析。",
                fontWeight = FontWeight.Bold,
                color = if (picked == q.a) correctColor()
                    else MaterialTheme.colorScheme.error)
            if (q.w.isNotEmpty()) RichText(stripExplainLetters(q.w), 14)
            OutlinedButton(onClick = {
                advanceExitReview(store, lesson.id, picked == q.a, fresh = freshQ != null)
                finished = true
            }, Modifier.fillMaxWidth().heightIn(min = 48.dp),
                shape = RoundedCornerShape(12.dp)) {
                Text("完成这次复测", color = Teal, fontWeight = FontWeight.Bold)
            }
        }
    }
}

@Composable
fun EntryRow(icon: String, title: String, sub: String, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().cardSurface()
        .clickable(role = Role.Button) { onClick() }
        .padding(horizontal = 14.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Text(icon, color = Teal, fontWeight = FontWeight.Bold, fontSize = 15.sp, textAlign = androidx.compose.ui.text.style.TextAlign.Center,
            modifier = Modifier.size(36.dp).clip(RoundedCornerShape(10.dp))
                .background(MaterialTheme.colorScheme.primaryContainer).padding(top = 8.dp))
        Column(Modifier.weight(1f).padding(start = 12.dp)) {
            Text(title, fontSize = 15.sp, lineHeight = 21.sp, fontWeight = FontWeight.Medium,
                maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(sub, fontSize = 12.sp, lineHeight = 17.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
        Text("›", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 20.sp)
    }
}

@Composable
fun StatCard(title: String, value: String, modifier: Modifier = Modifier) {
    Column(modifier.cardSurface()
        .padding(vertical = 11.dp),
        horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, fontSize = 19.sp, fontWeight = FontWeight.Bold)
        Text(title, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
fun ModuleRow(m: ModuleInfo, store: Store, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().cardSurface()
        .clickable { onClick() }.padding(14.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Text(m.icon, color = Teal, fontWeight = FontWeight.Bold, fontSize = 15.sp, textAlign = androidx.compose.ui.text.style.TextAlign.Center,
            modifier = Modifier.size(36.dp).clip(RoundedCornerShape(10.dp))
                .background(MaterialTheme.colorScheme.primaryContainer).padding(top = 8.dp))
        Column(Modifier.weight(1f).padding(start = 12.dp)) {
            Text(m.name, fontSize = 15.sp, fontWeight = FontWeight.Medium)
            // 模块题量=主库实数+题包计分题;图形不重复计判断题包题,常识含政治题包题
            val poolN = if (store.isoPoolLoaded()) when (m.id) {
                "common" -> (store.isoPoolCountByModule()["常识判断"] ?: 0) +
                    (store.isoPoolCountByModule()["政治理论"] ?: 0)
                "graphic" -> 0
                else -> store.isoPoolCountByModule()[isoLongModule(m.name)] ?: 0
            } else ISO_POOL_BY_MODULE[m.id] ?: 0
            Text("${m.count + poolN} 道" +
                (if (poolN > 0) "（含题包题 $poolN）" else "") +
                if (m.chunks.any { store.cached(it) }) " · 已下载可离线" else "",
                fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        Text("›", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 20.sp)
    }
}

// 学习进度(原经验树精简):只读已有过关/复测/红标,不存新数据不造新评分
// 节点状态优先级:红标 > 待复测 > 在学 > 已过关 > 未学;课程全开放不锁定
fun lessonProgressStatus(store: Store, lesson: Lesson, flagIds: Set<String>): Pair<String, String> {
    val kpId = kpIdForLesson(lesson.id)
    val pending = store.reviewQueue.count { it.kpId == kpId }
    val passed = lesson.id in store.roundPassed
    val ever = lesson.id in store.lessonPassed
    val coach = coachObj(store, lesson.id)
    val learning = store.roundBest[lesson.id] != null ||
        (store.kpStats[kpId]?.first ?: 0) > 0 ||
        (coach != null && !coach.optBoolean("done") &&
            (coach.optInt("step") > 0 || (coach.optJSONObject("answered")?.length() ?: 0) > 0))
    val main = when {
        lesson.id in flagIds -> "需要加强"
        pending > 0 -> "待复测 $pending"
        learning && !passed -> "在学"
        passed -> "已过关 ✓"
        else -> "未学"
    }
    val subParts = mutableListOf(masteryText(store, lesson))
    if (passed && main != "已过关 ✓") subParts += "已过关"
    if (!passed && ever) subParts += "历史已过关"
    store.roundBest[lesson.id]?.let { subParts += "本轮最高 ${it.first}/${it.second}" }
    val sub = subParts.joinToString(" · ")
    return main to sub
}

@Composable
fun RepeatView(store: Store, openLessons: () -> Unit, openLesson: (Lesson) -> Unit,
               openMock: () -> Unit, openBili: () -> Unit = {}, openShenlun: () -> Unit = {},
               openQuiz: (String, String, Int) -> Unit = { _, _, _ -> },
               openWrongRedo: () -> Unit = {}, openReview: () -> Unit = {},
               openEssay: () -> Unit = {}, openWrongCats: () -> Unit = {}) {
    // v137精简:课程页只留目录,模块默认收起点开看课
    // v141 红标/分组remember缓存,重组不重扫66课与错题
    val flags = remember(store.roundPassed, store.roundBest, store.wrong,
        store.reviewQueue, store.kpStats) { redFlags(store) }
    val flagLessonIds = remember(flags) { flags.mapNotNull { it.lesson?.id }.toSet() }
    val ctx = LocalContext.current
    var lockMsg by remember { mutableStateOf("") }
    val groups = remember { mandatorySequence().groupBy { it.mod } }
    val electives = remember { electiveSequence() }
    var expandedMods by remember { mutableStateOf<Set<String>>(emptySet()) }
    var electivesOpen by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize()) {
        TopBar("课程（必修48 · 选修18）")
        LazyColumn(Modifier.weight(1f).padding(horizontal = 16.dp),
            contentPadding = PaddingValues(top = 12.dp, bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)) {
            item {
                Text("必修学完放行 ${mandatoryGatePassedCount(store)}/48 课",
                    fontSize = 14.sp, fontWeight = FontWeight.SemiBold,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            item {
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text("必修 48 课", fontWeight = FontWeight.Bold, fontSize = 17.sp)
                    if (lockMsg.isNotEmpty()) Text(lockMsg, fontSize = 13.sp,
                        lineHeight = 19.sp, fontWeight = FontWeight.SemiBold, color = Teal,
                        modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                            .background(Teal.copy(alpha = 0.10f)).padding(12.dp))
                }
            }
            if (LESSONS.isEmpty()) {
                item {
                    Text("课程数据加载失败，请更新到最新版。",
                        color = MaterialTheme.colorScheme.error, fontSize = 13.sp,
                        modifier = Modifier.fillMaxWidth().cardSurface().padding(14.dp))
                }
            }
            for ((mod, lessons) in groups) {
                val modPassed = lessons.count { it.id in store.roundPassed }
                val modFlags = lessons.count { it.id in flagLessonIds }
                val modPending = lessons.sumOf { l ->
                    store.reviewQueue.count { it.kpId == kpIdForLesson(l.id) } }
                item {
                    Row(Modifier.fillMaxWidth().cardSurface(12.dp)
                        .clickable(role = Role.Button) {
                            expandedMods = if (mod in expandedMods) expandedMods - mod else expandedMods + mod
                        }
                        .padding(horizontal = 14.dp, vertical = 12.dp),
                        verticalAlignment = Alignment.CenterVertically) {
                        Text(mod, fontWeight = FontWeight.Bold, fontSize = 16.sp, color = Teal,
                            modifier = Modifier.weight(1f))
                        Text("已过关 $modPassed/${lessons.size} · ${lessons.size} 课" +
                            (if (modFlags > 0) " · 需要加强 $modFlags" else "") +
                            (if (modPending > 0) " · 待复测 $modPending" else "") +
                            if (mod in expandedMods) " ▾" else " ▸",
                            fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
                if (mod in expandedMods) items(lessons, key = { it.id }) { l ->
                    val (main, sub) = lessonProgressStatus(store, l, flagLessonIds)
                    val unlockedL = lessonUnlocked(store, l, ctx)
                    Row(Modifier.fillMaxWidth().cardSurface(12.dp)
                        .clickable(role = Role.Button) {
                            if (unlockedL) { lockMsg = ""; openLesson(l) }
                            else lockMsg = lessonLockMessage(store, l)
                        }
                        .padding(horizontal = 14.dp, vertical = 12.dp),
                        verticalAlignment = Alignment.CenterVertically) {
                        Text(l.id, fontWeight = FontWeight.Bold, color = Teal,
                            modifier = Modifier.width(40.dp))
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(l.title, fontSize = 15.sp, maxLines = 1,
                                overflow = TextOverflow.Ellipsis)
                            Text("${l.mod} · ${l.mins} 分钟 · $sub", fontSize = 12.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                        StatusBadge(main, danger = unlockedL && main == "需要加强")
                        Text(if (unlockedL) " ›" else "", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 18.sp)
                    }
                }
            }
            item {
                Row(Modifier.fillMaxWidth().cardSurface(12.dp)
                    .clickable(role = Role.Button) { electivesOpen = !electivesOpen }
                    .padding(horizontal = 14.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Text("选修 18 课", fontWeight = FontWeight.Bold, fontSize = 17.sp,
                        modifier = Modifier.weight(1f))
                    Text(if (electivesOpen) "▾" else "▸",
                        color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 16.sp)
                }
            }
            if (electivesOpen) items(electives, key = { "ele-" + it.id }) { l ->
                val (main, sub) = lessonProgressStatus(store, l, flagLessonIds)
                val unlockedL = lessonUnlocked(store, l, ctx)
                Row(Modifier.fillMaxWidth().cardSurface(12.dp)
                    .clickable(role = Role.Button) {
                        if (unlockedL) { lockMsg = ""; openLesson(l) }
                        else lockMsg = lessonLockMessage(store, l)
                    }
                    .padding(horizontal = 14.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Text(l.id, fontWeight = FontWeight.Bold, color = Teal,
                        modifier = Modifier.width(40.dp))
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(l.title, fontSize = 15.sp, maxLines = 1,
                            overflow = TextOverflow.Ellipsis)
                        Text("${l.mod} · 选修 · ${l.mins} 分钟 · $sub", fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    StatusBadge("选修 · $main",
                        danger = unlockedL && main == "需要加强")
                    Text(if (unlockedL) " ›" else "", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 18.sp)
                }
            }
            item { Spacer(Modifier.height(4.dp)) }
        }
    }
}

@Composable
fun PracticeView(store: Store, openQuiz: (String, String, Int) -> Unit, openLessons: () -> Unit,
                 openMock: () -> Unit, openShizheng: () -> Unit, openTools: () -> Unit = {},
                 openCats: () -> Unit = {}, locked: Boolean = false,
                 mockLocked: Boolean = false, onGoLesson: () -> Unit = {}) {
    // v141 行测页:整卷模考置顶(点开自动计时)+模块分类直接展开,不再只有两行空页
    Column(Modifier.fillMaxSize()) {
        TopBar("行测")
        Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState())
            .padding(horizontal = 16.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (locked) {
                LockedCard("行测还没开",
                    "先教会再刷题：过关 1 节必修课，这里自动开。模拟考试也在行测里，不单独列。",
                    "去学当前必修课", onGoLesson)
            } else {
                if (mockLocked) EntryRow("锁", "模拟考试（还没开）",
                    "过关 6 课后再整卷练，先一课一课学") { openLessons() }
                else EntryRow("考", "模拟考试", "120 题 · 120 分钟 · 点开自动计时，退出/交卷停表") { openMock() }
                CategoryListView(store, openQuiz)
            }
            Spacer(Modifier.height(4.dp))
        }
    }
}

@Composable
fun CategoryPageView(store: Store, openQuiz: (String, String, Int) -> Unit, onBack: () -> Unit) {
    Column(Modifier.fillMaxSize()) {
        TopBar("行测分类", onBack)
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            CategoryListView(store, openQuiz)
        }
    }
}

// 粉笔式三层：大类 → 小类 → 练法（入门5/标准10/强化20）。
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
    val rightByCat = remember(store.doneVersion) { // v141 重组不再逐类扫账本
        FENBI_CATS.associate { it.name to store.rightOfCat(it.name) }
    }
    // v134 题量:大类 = 主库实数 + 题包计分题;小类按占比摊入,大类=小类和
    val poolByCat = remember(store.isoCount, store.isoVersion) {
        store.isoPoolCountsForDisplay()
    }
    val poolLoaded = remember(store.isoCount, store.isoVersion) { store.isoPoolLoaded() }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("行测共 $BANK_TOTAL 道（主库 $BANK_MAIN_TOTAL + 题包计分题 $BANK_POOL_TOTAL），计分池 $BANK_SCORED_TOTAL 道。" +
            if (poolLoaded) "题包计分题已按模块混入刷题、教学与模考，不再单独列。"
            else "题包还在加载，题包题先按应有 $BANK_POOL_TOTAL 道计，加载好自动对齐。",
            fontSize = 12.sp, lineHeight = 17.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.fillMaxWidth().cardSurface(12.dp).padding(12.dp))
        FENBI_CATS.forEach { cat ->
            Column(Modifier.fillMaxWidth().cardSurface(14.dp)) {
                Row(Modifier.fillMaxWidth()
                    .clickable {
                        val next = if (openId == cat.id) "" else cat.id
                        if (next != openId) openSub = ""
                        openId = next
                    }
                    .padding(horizontal = 14.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Text(cat.icon, color = Teal, fontWeight = FontWeight.Bold,
                        fontSize = 15.sp, modifier = Modifier.size(36.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .background(MaterialTheme.colorScheme.primaryContainer)
                            .padding(top = 8.dp),
                        textAlign = androidx.compose.ui.text.style.TextAlign.Center)
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text(cat.name, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                        Text("题量 ${cat.count + (poolByCat[cat.name] ?: 0)}" +
                            (if ((poolByCat[cat.name] ?: 0) > 0) "（含题包题 ${poolByCat[cat.name]}）" else "") +
                            " · 已做 ${doneByCat[cat.name] ?: 0}${store.accText(doneByCat[cat.name] ?: 0, rightByCat[cat.name] ?: 0)}", fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    AppProgress((doneByCat[cat.name] ?: 0).toFloat() /
                        (cat.count + (poolByCat[cat.name] ?: 0)).coerceAtLeast(1),
                        Modifier.width(72.dp))
                    Text(if (openId == cat.id) "⌃" else "⌄",
                        color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 18.sp)
                }
                if (openId == cat.id) {
                    // 「全部」不走练法层，保持直接 10 题
                    SubCatRow("全部", doneByCat[cat.name] ?: 0,
                        cat.count + (poolByCat[cat.name] ?: 0), true, rightByCat[cat.name] ?: 0, store) {
                        openQuiz(cat.name, cat.name, 10)
                    }
                    val subCounts = remember(cat.id, poolByCat[cat.name]) {
                        fenbiSubCounts(cat, poolByCat[cat.name] ?: 0) }
                    cat.subs.forEachIndexed { subIdx, sub ->
                        val key = cat.name + "/" + sub.name
                        val done = store.doneOf(key)
                        val right = store.rightOf(key)
                        val expanded = openSub == key
                        SubCatRow(sub.name, done, subCounts[subIdx], false, right, store, expanded) {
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
                                acc >= 80 -> "正确率 $acc%，状态不错，建议强化 20 题拉强度。"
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
                                    PracticeModeButton("强化·20题", recCount == 20) {
                                        openQuiz(key, "${sub.name} · 强化20题", 20)
                                    }
                                }
                            }
                        }
                    }
                    // 题包计分题已按占比摊入各小类计数并按模块混入刷题,不单独列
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
            Text("题量 $count · 已做 $done${store?.accText(done, right) ?: ""}", fontSize = 12.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
            Text(if (expanded) "  ⌃" else "  ›",
                color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 16.sp)
        }
        if (done > 0) AppProgress(done.toFloat() / count.coerceAtLeast(1),
            Modifier.fillMaxWidth().padding(top = 4.dp))
    }
}

// 逐题会话 JSON:题目+idx+score+picks(每题已选,-1未答)+times;恢复后 picked 非空禁用重选,防重复计分
fun questionToJson(q: Question): JSONObject =
    // 题包题会话只存 qid(+模块/洗牌下标),恢复时回本机题包取题面,不落题面明文
    if (q.isoQid.isNotEmpty()) JSONObject().put("isoQid", q.isoQid)
        .put("henan", q.henan).put("mod", q.mod)
        .put("ord", JSONArray(q.optOrder)).put("origKey", q.origKey)
    else JSONObject().put("id", q.id).put("s", q.s)
        .put("o", JSONArray(q.o)).put("a", q.a).put("w", q.w).put("d", q.d).put("mod", q.mod)
        .put("ord", JSONArray(q.optOrder)).put("origKey", q.origKey)
fun questionFromJson(o: JSONObject): Question {
    val opts = o.optJSONArray("o") ?: JSONArray()
    return Question(o.optInt("id"), o.optString("s"),
        (0 until opts.length()).map { opts.optString(it) },
        o.optInt("a", -1), o.optString("w"), o.optString("d"), o.optString("mod"),
        origKey = o.optString("origKey"), optOrder = optOrderFromJson(o))
}
fun quizSessionKey(catKey: String, title: String, count: Int, excludeKey: String = ""): String =
    "quiz-" + catKey + "-" + title + "-" + count +
        (if (catKey == "__daily__") "-" + todayStr() else "") +
        (if (excludeKey.isNotEmpty()) "-x" + excludeKey else "")
fun quizSessionJson(questions: List<Question>, idx: Int, score: Int,
                    picks: List<Int>, times: List<Int>): String {
    val arr = JSONArray(); questions.forEach { arr.put(questionToJson(it)) }
    return JSONObject().put("questions", arr).put("idx", idx).put("score", score)
        .put("picks", JSONArray(picks)).put("times", JSONArray(times)).toString()
}
data class RestoredSession(val questions: List<Question>, val idx: Int, val score: Int,
                           val picks: List<Int>, val times: List<Int>)
fun parseQuizSession(json: String?, store: Store? = null): RestoredSession? {
    if (json.isNullOrEmpty()) return null
    return try {
        val o = JSONObject(json)
        val qa = o.optJSONArray("questions") ?: return null
        // 题包题只存了 qid:回本机题包取题面;取不到(包已换/未加载)整组会话作废,
        // 不错位恢复 picks/score。旧会话全题面照常恢复。
        val raw = (0 until qa.length()).map { i ->
            val q = qa.optJSONObject(i) ?: return null
            val isoQid = q.optString("isoQid")
            if (isoQid.isNotEmpty()) store?.isoQuestionByQid(isoQid)
                ?.let { applyOptOrder(it, optOrderFromJson(q)) } ?: return null
            else questionFromJson(q)
        }
        val qs = raw.filter { it.o.size >= 2 && it.a in it.o.indices }
        if (qs.isEmpty() || qs.size != raw.size) return null
        val pa = o.optJSONArray("picks") ?: JSONArray()
        val ta = o.optJSONArray("times") ?: JSONArray()
        RestoredSession(qs, o.optInt("idx").coerceIn(0, qs.size - 1), o.optInt("score"),
            (0 until qs.size).map { pa.optInt(it, -1) },
            (0 until ta.length()).map { ta.optInt(it) })
    } catch (e: Exception) { null }
}

@Composable
fun QuizView(catKey: String, title: String, count: Int = 10, store: Store,
             onFinish: (Int, Int) -> Unit = { _, _ -> }, excludeKey: String = "",
             onBack: () -> Unit) {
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
    val picks = remember { mutableStateListOf<Int>() }
    val sessionKey = quizSessionKey(catKey, title, count, excludeKey)
    // 独立验收/变式验收：答题中无提示、无解析、不自动下一题，交卷后到错题本复盘
    val isVerify = title == "每日独立验收" || title.startsWith("变式验收")
    fun saveSession() {
        if (questions.isNotEmpty() && !finished) {
            val qsSnap = questions; val idxSnap = idx; val scoreSnap = score
            val picksSnap = picks.toList(); val timesSnap = times
            store.saveQuizSessionBuilt(sessionKey) {
                quizSessionJson(qsSnap, idxSnap, scoreSnap, picksSnap, timesSnap)
            }
        }
    }
    val scope = rememberCoroutineScope()
    val scrollState = rememberScrollState()
    fun requestBack() {
        if (!loading && !finished && questions.isNotEmpty() && (idx > 0 || picked != null))
            showExitConfirm = true
        else onBack()
    }
    BackHandler { requestBack() }
    LaunchedEffect(idx) { scrollState.scrollTo(0) }

    fun loadFresh() {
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
                if (byChunk.isEmpty()) throw Exception("分类题目没下载好，请联网后重试")
                // 抽题顺序：已缓存分片优先（免下载、离线即刷，组内随机保多样性）；
                // 未缓存的按该分类题密度排序（密度高的一片就够一组，少下载），
                // 前三片内随机，避免永远下同一片
                val cachedChunks = byChunk.keys.filter { store.cached(it) }.shuffled()
                val freshSorted = byChunk.keys.filter { it !in cachedChunks }
                    .sortedByDescending { byChunk[it]?.size ?: 0 }
                val freshChunks = freshSorted.take(3).shuffled() + freshSorted.drop(3)
                val dailyVerify = isVerify && catKey == "__daily__"
                val chunkOrder = if (dailyVerify) {
                    val byMod = (cachedChunks + freshChunks)
                        .groupBy { it.substringBefore("-") }.values.map { it.shuffled() }.shuffled()
                    val out = mutableListOf<String>(); var ci = 0
                    while (byMod.any { it.size > ci }) {
                        byMod.forEach { if (ci < it.size) out.add(it[ci]) }; ci += 1
                    }
                    out
                } else cachedChunks + freshChunks
                val pool = mutableListOf<Question>()
                var tried = 0
                for (chunk in chunkOrder) {
                    if (pool.size >= (if (dailyVerify) count * 6 else count) ||
                        tried >= (if (dailyVerify) 6 else maxOf(4, count / 5))) break
                    tried += 1
                    pool += store.chunkQuestions(chunk, byChunk[chunk] ?: emptySet(),
                        limit = count * 4)
                }
                val scoredEntry = catKey == "__daily__" || title.contains("自定义") || title.contains("弱项") || title.contains("相似") || title.contains("验收") || title.contains("诊断")
                val cand = pool.filter { (excludeKey.isEmpty() || qKeyOf(it) != excludeKey) && it.id !in BADQ83 && it.id !in BADQ129 && !(scoredEntry && isIsolatedQ(it.id)) }
                // v128 模块槽位注入题包 pool 题:10 题 2 道(5 题 1 道,20 题 2 道封顶),
                // 按 catKey 映射模块抽,均匀插进组内槽位;pool 不足用主库题补满
                val isoWant = minOf(2, count / 5)
                val mainWant = count - isoWant
                val mainPicked = if (dailyVerify) {
                    val groups = cand.groupBy { it.mod }.values.map { it.shuffled() }.shuffled()
                    if (groups.size > 1) {
                        val out = mutableListOf<Question>(); var gi = 0
                        while (out.size < mainWant && groups.any { it.size > gi }) {
                            groups.forEach { if (gi < it.size && out.size < mainWant) out.add(it[gi]) }
                            gi += 1
                        }
                        out
                    } else cand.shuffled().take(mainWant)
                } else cand.shuffled().take(mainWant)
                val isoQs = withContext(Dispatchers.IO) { // v147 题包 IO 抽题
                    store.isoPoolQuestions(catKey, isoWant,
                        mainPicked.map { it.s }.toSet())
                }
                val picked10 = run {
                    val out = mainPicked.toMutableList()
                    isoQs.forEachIndexed { i, iq ->
                        val slot = ((i + 1) * count / (isoQs.size + 1))
                            .coerceIn(0, out.size)
                        out.add(slot, iq)
                    }
                    if (out.size < count) {
                        val used = out.map { it.s }.toSet()
                        out += cand.shuffled().filter { it.s !in used }
                            .take(count - out.size)
                    }
                    out.take(count)
                }
                if (picked10.isEmpty()) throw Exception("该分类暂无可用题目，请重试")
                // v134 练习真洗牌(含题包题):新组新种子,会话存洗牌序续答不变
                val shuffleSeed = System.nanoTime()
                questions = picked10.mapIndexed { i, q ->
                    coachVariant(q, shuffleSeed + i * 1000003L) }
                loading = false
                picks.clear(); repeat(picked10.size) { picks.add(-1) }; saveSession()
                store.preload(byChunk.keys.filter { !store.cached(it) }.take(2)) // 预加载下一组分片
            } catch (e: Exception) {
                error = e.message ?: "加载失败"; loading = false
            }
        }
    }
    fun load(forceNew: Boolean = false) {
        if (!forceNew) {
            // v147:会话恢复移 IO(题包题要回本机题包取题面,主线程只读缓存会丢恢复)
            loading = true
            scope.launch {
                val restored = withContext(Dispatchers.IO) {
                    parseQuizSession(store.loadQuizSession(sessionKey), store)
                }
                if (restored != null) {
                    questions = restored.questions; idx = restored.idx; score = restored.score
                    picks.clear(); picks.addAll(restored.picks)
                    picked = restored.picks.getOrNull(restored.idx)?.takeIf { it >= 0 }
                    times = restored.times; finished = false; reportedFinish = false
                    loading = false; error = null; startAt = System.currentTimeMillis()
                } else loadFresh()
            }
            return
        } else store.clearQuizSession(sessionKey)
        loadFresh()
    }
    LaunchedEffect(catKey) { if (questions.isEmpty()) load() }

    Column(Modifier.fillMaxSize()) {
        TopBar(title) { requestBack() }
        if (showExitConfirm) {
            AlertDialog(
                onDismissRequest = { showExitConfirm = false },
                title = { Text("退出本组？") },
                text = { Text("已答 ${idx + if (picked != null) 1 else 0}/${questions.size} 题，退出后重进同一组可续答（已答题的记录与错题已保存，不会重复计分）。") },
                confirmButton = {
                    TextButton(onClick = { showExitConfirm = false; onBack() }) {
                        Text("退出", color = Teal)
                    }
                },
                dismissButton = {
                    TextButton(onClick = { showExitConfirm = false }) { Text("继续答题") }
                })
        }
        Column(Modifier.weight(1f).verticalScroll(scrollState).padding(horizontal = 16.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            when {
                loading -> Column(Modifier.fillMaxWidth().padding(top = 24.dp),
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
                finished -> Column(Modifier.fillMaxWidth().padding(top = 24.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text("本组完成", fontSize = 24.sp, fontWeight = FontWeight.Bold)
                    Text("$score / ${questions.size}", fontSize = 36.sp,
                        fontWeight = FontWeight.Bold, color = Teal)
                    if (isVerify) Text(
                        if (score >= 4) "验收达线 ✓（4/5）" else "验收未达线（需 4/5）：去错题本看系统猜测的错因（可能不准）+点选拼经验，再做变式",
                        fontSize = 15.sp, fontWeight = FontWeight.Bold,
                        color = if (score >= 4) correctColor() else MaterialTheme.colorScheme.error)
                    Text("练后小报告：正确率 ${if (questions.isEmpty()) 0 else score * 100 / questions.size}% · " +
                        "总用时 ${times.sum()} 秒 · 平均 ${if (times.isEmpty()) 0 else times.sum() / times.size} 秒/题 · " +
                        "错题 ${questions.size - score} 道已进错题本",
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Button(onClick = { load(forceNew = true) }, Modifier.fillMaxWidth().heightIn(min = 52.dp),
                        shape = RoundedCornerShape(16.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                        Text("再来一组", fontSize = 16.sp)
                    }
                }
                idx < questions.size -> {
                    val q = questions[idx]
                    val reveal = picked != null // v115 答后直接给解析+系统错因,不再自报门禁
                    Row(Modifier.fillMaxWidth()) {
                        Text("${if (catKey == "__daily__") "每日一练" else catKey} · ${idx + 1}/${questions.size}", fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.weight(1f))
                        Text("已对 $score", fontSize = 12.sp, color = Teal)
                        if (isVerify) {
                            Text(" 无提示验收", fontSize = 11.sp, color = Teal,
                                fontWeight = FontWeight.Bold, modifier = Modifier.padding(4.dp))
                        } else {
                            Text(if (store.autoNext) " 答对自动下一题·开" else " 答对自动下一题·关", fontSize = 11.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.clickable(role = Role.Button) { store.updateAutoNext(!store.autoNext) }.padding(horizontal = 6.dp, vertical = 10.dp))
                        }
                        Text(" 暂停续学", fontSize = 12.sp, color = Teal, fontWeight = FontWeight.Bold,
                            modifier = Modifier.clickable(role = Role.Button) { saveSession(); onBack() }.padding(horizontal = 6.dp, vertical = 10.dp))
                    }
                    AppProgress((idx + if (picked == null) 0 else 1).toFloat() /
                        questions.size.coerceAtLeast(1), Modifier.fillMaxWidth())
                    if (q.d.isNotEmpty()) {
                        Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                            .background(MaterialTheme.colorScheme.surfaceVariant).padding(horizontal = 14.dp, vertical = 12.dp),
                            verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text("材料", fontWeight = FontWeight.Bold, color = Teal)
                            RichText(q.d, 15, imgMaxHeightDp = 300)
                        }
                    }
                    if (isGatedQ(q.id)) Text("⚠️ 这题答案有争议，只供刷题参考，不计过关和模考分。例：练手可以，别拿它判断水平。", fontSize = 12.sp, color = MaterialTheme.colorScheme.error)
                    else if (isDisputedQ(q.id)) Text("⚠️ 争议题：解析与答案不一致，待人工看图定版。本题只供刷题参考，不计过关/掌握。", fontSize = 12.sp, color = MaterialTheme.colorScheme.error)
                    if (q.fallback) Text("⚠️ 复测回退原题${if (q.seenAnswer) "（看过答案）" else ""}：这档不算第一次就选对，答对只顺延明天。", fontSize = 12.sp, color = MaterialTheme.colorScheme.error)
                    else if (title.contains("到期复测")) Text("独立复测新题：同知识点未见题，无提示作答。",
                        fontSize = 12.sp, color = Teal)
                    EightOptTag(q.o.size)
                    if (q.isoQid.isNotEmpty()) Text(
                        "题包题 · 第三方参考",
                        fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Teal)
                    T130Bar("选一个最像的答案，点一下就行", "先排掉明显不对的，再在剩下两项里选", title)
                    Column(Modifier.fillMaxWidth().cardSurface().padding(14.dp)) { RichText(q.s) }
                    q.o.forEachIndexed { i, opt ->
                        val p = picked
                        val bg = when {
                            p == null -> MaterialTheme.colorScheme.surfaceVariant
                            reveal && i == q.a -> correctColor().copy(alpha = 0.20f)
                            i == p -> MaterialTheme.colorScheme.error.copy(alpha = 0.20f)
                            else -> MaterialTheme.colorScheme.surfaceVariant
                        }
                        Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
                            .background(bg)
                            .border(1.dp, MaterialTheme.colorScheme.outlineVariant, RoundedCornerShape(14.dp))
                            .clickable(enabled = p == null, role = Role.Button) { // 主刷题选项按压水波纹即时反馈(v143:旧版indication=null点了像没反应);v134 无选招前置,直接点选项
                                if (picked != null) return@clickable
                                picked = i
                                val ok = i == q.a
                                if (ok && !isIsolatedQ(q.id)) score += 1
                                if (idx in picks.indices) picks[idx] = i
                                times = times + maxOf(1, ((System.currentTimeMillis() - startAt) / 1000).toInt())
                                val modName = if (isVerify && q.mod.isNotEmpty()) q.mod
                                    else if (catKey == "__daily__") "每日一练" else catKey
                                store.record(modName, q, ok, i, modName + "练习", secs = times.last(),
                                    confidence = sysConfidenceCode(ok, times.last()))
                                if (!ok && q.isoQid.isEmpty() && !isIsolatedQ(q.id))
                                    store.tagErr(qKeyOf(q), sysErrTag(modName, times.last()))
                                saveSession()
                                if (ok && store.autoNext && !isVerify) { val at = idx; scope.launch { delay(700)
                                    if (idx == at && picked != null && store.autoNext) { picked = null; showExplain = false; startAt = System.currentTimeMillis()
                                        if (idx + 1 >= questions.size) { finished = true
                                            if (!reportedFinish) { reportedFinish = true; onFinish(score, questions.size) }
                                            store.clearQuizSession(sessionKey) }
                                        else { idx += 1; saveSession() } } } }
                            }.padding(16.dp)) {
                            Text(optLetter(i),
                                fontWeight = FontWeight.Bold, modifier = Modifier.width(28.dp))
                            Box(Modifier.weight(1f)) { RichText(opt, imgMaxHeightDp = 120) }
                            if (p != null) {
                                if (reveal && i == q.a) Text("✓", color = correctColor(),
                                    fontWeight = FontWeight.Bold, fontSize = 18.sp)
                                else if (i == p && p != q.a) Text("✕", color = MaterialTheme.colorScheme.error,
                                    fontWeight = FontWeight.Bold, fontSize = 18.sp)
                            }
                        }
                    }
                    if (picked == null) {
                        Text("题目有误，标记并跳过", fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.clickable {
                                if (q.isoQid.isEmpty()) store.markBad(q.id)
                                if (idx + 1 >= questions.size) {
                                    finished = true
                                    if (!reportedFinish) { reportedFinish = true; onFinish(score, questions.size) }
                                    store.clearQuizSession(sessionKey)
                                } else { idx += 1; startAt = System.currentTimeMillis(); saveSession() }
                            }.padding(6.dp))
                    }
                    if (picked != null) {
                        if (isVerify) {
                            Text("验收中不看解析：错题已自动进错题本并排 1/3/7/14 复测，交卷后去错题本看系统猜测的错因（可能不准）+点选拼经验。",
                                fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                                    .background(MaterialTheme.colorScheme.surfaceVariant).padding(14.dp))
                        } else if (picked != q.a) {
                            Text("选错了 ✗ 看解析错在哪一步", fontWeight = FontWeight.Bold,
                                color = MaterialTheme.colorScheme.error)
                            SysErrNote(sysErrTag(if (catKey == "__daily__") "每日一练" else catKey, times.lastOrNull() ?: 0))
                        } else if ((times.lastOrNull() ?: 0) > timeLimitSecs(catKey)) {
                            Text("⚠️ 答对但超时（${times.last()}秒），答对但太慢，还不算真会：已排进 1/3/7/14 天复测。",
                                color = MaterialTheme.colorScheme.error, fontSize = 14.sp,
                                modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                                    .background(MaterialTheme.colorScheme.error.copy(alpha = 0.10f))
                                    .padding(14.dp))
                        }
                        if (!isVerify && q.w.isNotEmpty() && reveal) {
                            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                                .background(MaterialTheme.colorScheme.surfaceVariant).padding(horizontal = 14.dp, vertical = 12.dp),
                                verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                Text(if (showExplain) "解析 ⌃" else "解析（点开看）⌄", fontWeight = FontWeight.Bold, color = Teal,
                                    modifier = Modifier.clickable(role = Role.Button) { showExplain = !showExplain }.padding(horizontal = 6.dp, vertical = 10.dp))
                                if (showExplain) RichText(stripExplainLetters(q.w), 15)
                            }
                        }
                        if (!isVerify && q.isoQid.isEmpty()) FavNoteBar(store, if (catKey == "__daily__") "每日一练" else catKey, q, title + "练习")
                        Button(onClick = {
                            picked = null; showExplain = false
                            startAt = System.currentTimeMillis()
                            if (idx + 1 >= questions.size) {
                                finished = true
                                if (!reportedFinish) { reportedFinish = true; onFinish(score, questions.size) }
                                store.clearQuizSession(sessionKey)
                            } else { idx += 1; saveSession() }
                        }, Modifier.fillMaxWidth().heightIn(min = 52.dp),
                            shape = RoundedCornerShape(16.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                            Text(if (idx + 1 >= questions.size) "看结果" else "下一题", fontSize = 16.sp)
                        }
                    }
                }
            }
            Spacer(Modifier.height(12.dp))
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
    // 主题选中态直接读全局 uiVersionState（唯一状态源），不另存本地副本，
    // 避免本地 uiV 与全局 Teal 脱节点了像没反应；点击即 applyUiVersion + 落盘。
    Column(Modifier.fillMaxWidth().cardSurface()
        .padding(horizontal = 14.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("目标分与数据", fontWeight = FontWeight.Bold, fontSize = 16.sp)
        Text("主题颜色（点选立即生效，下次打开保持）", fontSize = 13.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant)
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            UI_VERSION_LABELS.forEachIndexed { i, label ->
                val selected = uiVersionState == i
                Row(Modifier.weight(1f).heightIn(min = 48.dp)
                    .clip(RoundedCornerShape(10.dp))
                    .background(if (selected) UI_VERSION_COLORS[i]
                                else MaterialTheme.colorScheme.surfaceVariant)
                    .border(if (selected) 2.dp else 1.dp,
                        if (selected) UI_VERSION_COLORS[i]
                        else MaterialTheme.colorScheme.outlineVariant,
                        RoundedCornerShape(10.dp))
                    .semantics { this.selected = selected }
                    .clickable(role = Role.RadioButton) {
                        applyUiVersion(i)
                        val ok = ctx.getSharedPreferences("kaogong", Context.MODE_PRIVATE)
                            .edit().putInt("uiVersion", i).commit()
                        hint = if (ok) "已切换为「$label」，已保存"
                               else "已切换为「$label」，保存失败请重试"
                    }
                    .padding(horizontal = 10.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.Center) {
                    Box(Modifier.size(14.dp).clip(RoundedCornerShape(99.dp))
                        .background(if (selected) Color.White else UI_VERSION_COLORS[i])
                        .border(1.dp, MaterialTheme.colorScheme.outlineVariant,
                            RoundedCornerShape(99.dp)))
                    Text((if (selected) " ✓ " else " ") + label, fontSize = 14.sp,
                        fontWeight = FontWeight.Bold,
                        color = if (selected) Color.White
                                else MaterialTheme.colorScheme.onSurface)
                }
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("行测目标 $xz", modifier = Modifier.weight(1f))
            Text("－", fontSize = 18.sp, color = Teal,
                modifier = Modifier.clip(RoundedCornerShape(8.dp))
                    .background(Teal.copy(alpha = 0.12f))
                    .clickable(role = Role.Button) {
                        xz = (xz - 1).coerceAtLeast(0); store.targetXz = xz }
                    .padding(horizontal = 16.dp, vertical = 10.dp))
            Spacer(Modifier.width(8.dp))
            Text("＋", fontSize = 18.sp, color = Teal,
                modifier = Modifier.clip(RoundedCornerShape(8.dp))
                    .background(Teal.copy(alpha = 0.12f))
                    .clickable(role = Role.Button) {
                        xz = (xz + 1).coerceAtMost(100); store.targetXz = xz }
                    .padding(horizontal = 16.dp, vertical = 10.dp))
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("申论目标 $sl", modifier = Modifier.weight(1f))
            Text("－", fontSize = 18.sp, color = Teal,
                modifier = Modifier.clip(RoundedCornerShape(8.dp))
                    .background(Teal.copy(alpha = 0.12f))
                    .clickable(role = Role.Button) {
                        sl = (sl - 1).coerceAtLeast(0); store.targetSl = sl }
                    .padding(horizontal = 16.dp, vertical = 10.dp))
            Spacer(Modifier.width(8.dp))
            Text("＋", fontSize = 18.sp, color = Teal,
                modifier = Modifier.clip(RoundedCornerShape(8.dp))
                    .background(Teal.copy(alpha = 0.12f))
                    .clickable(role = Role.Button) {
                        sl = (sl + 1).coerceAtMost(100); store.targetSl = sl }
                    .padding(horizontal = 16.dp, vertical = 10.dp))
        }
        Text("导出进度摘要（复制）", color = Teal, fontWeight = FontWeight.Bold,
            modifier = Modifier.clip(RoundedCornerShape(8.dp))
                .clickable(role = Role.Button) {
                    val text = "考公学习 第${store.lessonRound}轮 必修${mandatoryGatePassedCount(store)}/48课 学会进度${store.roundMastery}% 已做${store.doneDisplay}题 正确率${store.accuracyText()} " +
                        "错题${store.wrongUniqueCount} 收藏${store.favs.size} " +
                        "历史过关${passedCountForUnlock(store)}课 模考${store.mockHistory.size}次 目标行测$xz/申论$sl"
                    val cm = ctx.getSystemService(Context.CLIPBOARD_SERVICE)
                        as android.content.ClipboardManager
                    cm.setPrimaryClip(android.content.ClipData.newPlainText("kaogong", text))
                    hint = "已复制，可粘贴保存或分享。"
                }.padding(horizontal = 4.dp, vertical = 10.dp))
        if (hint.isNotEmpty()) Text(hint, fontSize = 12.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
fun ToolsView(store: Store, push: (Screen) -> Unit, onBack: () -> Unit,
              locked: Boolean = false, onGoLesson: () -> Unit = {},
              openEssay: () -> Unit = {}) {
    // v138 全部工具四组(功能全保留、入口合并):学习/练习/申论/资料;练习类仍过练习锁(守卫层)
    Column(Modifier.fillMaxSize()) {
        TopBar("全部工具", onBack)
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text("学习", fontWeight = FontWeight.Bold, fontSize = 16.sp, color = Teal)
            EntryRow("背", "背诵手册", "词语速记，先看例子再记") { push(Screen.Ciyu) }
            val weekly = remember { commonsWeeklyLesson() }
            EntryRow("周", "常识周卡", weekly?.let { "本周：${it.title}" }
                ?: "本周没排周卡，去课程目录选一门常识") {
                // v143 无周卡也直达课程目录,不留点了没反应的空按钮
                val w = weekly; if (w != null) push(Screen.Coach(w)) else push(Screen.Lessons)
            }
            EntryRow("政", "每月时政", "先带练怎么记，再看条目做题，原文App内看") {
                push(Screen.Shizheng)
            }
            EntryRow("闪", "闪卡小抄", "错题/收藏翻卡，先想再看答案") { push(Screen.Recite) }
            EntryRow("数", "学习数据", "已做/正确率/错题/模考") { push(Screen.Stats) }
            Text("练习", fontWeight = FontWeight.Bold, fontSize = 16.sp, color = Teal,
                modifier = Modifier.padding(top = 6.dp))
            EntryRow("日", "每日一练", "10 题混合检验") { push(Screen.Daily) }
            EntryRow("弱", "弱项练习", "按错题数排，先补最弱的") { push(Screen.Weak) }
            EntryRow("选", "自定义练习", "选模块、选题量") { push(Screen.Custom) }
            Text("申论", fontWeight = FontWeight.Bold, fontSize = 16.sp, color = Teal,
                modifier = Modifier.padding(top = 6.dp))
            EntryRow("范", "每日范文", "拆结构6步带练：看拆→照点→填空→拼装→半仿→整仿") {
                push(Screen.Sample("fanwen"))
            }
            EntryRow("素", "申论素材", "按主题找可用素材") { push(Screen.Materials) }
            EntryRow("词", "规范词", "材料原词换规范表达") { push(Screen.NormWords) }
            EntryRow("教", "申论教程", "先诊断丢分，再按题型补") { push(Screen.ShenlunTutorial) }
            EntryRow("批", "申论批改", "去申论页写题批改、二稿闭环") { openEssay() }
            Text("资料", fontWeight = FontWeight.Bold, fontSize = 16.sp, color = Teal,
                modifier = Modifier.padding(top = 6.dp))
            EntryRow("站", "B站精选", "先看总结，再决定看哪节") { push(Screen.BiliPath) }
            EntryRow("库", "资料库", "方法与要点速查") { push(Screen.Resources) }
            EntryRow("录", "思议录", "题型思路速查") { push(Screen.Siyilu) }
            EntryRow("藏", "收藏与笔记", if (store.favs.size > 0) "${store.favs.size} 条" else "做题时点收藏留下来") { push(Screen.FavList) }
            Spacer(Modifier.height(8.dp))
        }
    }
}

@Composable
fun StatsView(store: Store, onBack: () -> Unit) {
    Column(Modifier.fillMaxSize()) {
        TopBar("学习数据", onBack)
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Column(Modifier.fillMaxWidth().cardSurface().padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(Modifier.fillMaxWidth()) {
                    MineStat("${store.doneDisplay} 题", "累计已做", Modifier.weight(1f))
                    MineStat(store.accuracyText(), "正确率", Modifier.weight(1f))
                    MineStat("${store.wrongUniqueCount} 道", "错题本", Modifier.weight(1f))
                }
                Row(Modifier.fillMaxWidth()) {
                    MineStat("${mandatoryGatePassedCount(store)}/48 课", "必修学完放行", Modifier.weight(1f))
                    MineStat("${store.pendingReviewCount} 道", "待复测", Modifier.weight(1f))
                    MineStat("${store.mockHistory.size} 次", "模考", Modifier.weight(1f))
                }
                Text("已做含刷题、模考和题包题；错题按题去重。题包题按模块混在各处，不单独列。",
                    fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

@Composable
fun CustomQuizView(store: Store, openQuiz: (String, String, Int) -> Unit, onBack: () -> Unit) {
    var cat by remember { mutableStateOf("政治理论") }
    var n by remember { mutableIntStateOf(20) }
    Column(Modifier.fillMaxSize()) {
        TopBar("按大类选题量练", onBack)
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text("选一个大类，再选题量", fontWeight = FontWeight.Bold, fontSize = 17.sp)
            Text(FILTER_NOTE, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Text("选大类（模块）", fontWeight = FontWeight.Bold, fontSize = 17.sp)
            FENBI_CATS.forEach { c ->
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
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
            Button(onClick = { openQuiz(cat, "按大类选题量练 · $cat", n) },
                Modifier.fillMaxWidth().heightIn(min = 52.dp), shape = RoundedCornerShape(16.dp),
                colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                Text("开始练（$cat · $n 题）", fontSize = 16.sp)
            }
        }
    }
}

@Composable
fun WeakView(store: Store, openQuiz: (String, String) -> Unit, onBack: () -> Unit) {
    val rows = remember(store.wrong, store.doneVersion) { // v143 重组不逐类扫错题
        FENBI_CATS.map { c ->
            val wrong = store.wrong.count { it.module == c.name || it.module.startsWith(c.name + "/") }
            Triple(c.name, store.doneOfCat(c.name), wrong)
        }.sortedByDescending { it.third }
    }
    Column(Modifier.fillMaxSize()) {
        TopBar("弱项诊断", onBack)
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text("按错题数排序，点大类直接练", fontSize = 13.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
            rows.forEach { (name, done, wrong) ->
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant)
                    .clickable { openQuiz(name, "弱项练习 · $name") }.padding(14.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(name, fontSize = 16.sp)
                        Text("已做 $done 题", fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Text("错题 $wrong", color = if (wrong > 0) MaterialTheme.colorScheme.error
                        else MaterialTheme.colorScheme.onSurfaceVariant)
                    Text("  ›", fontSize = 18.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            if (store.wrong.isEmpty()) {
                Text("暂无错题数据，点上面任一大类练一组，弱项会自动排出来。",
                    fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

@Composable
fun ReciteView(store: Store, onBack: () -> Unit) {
    val pool = remember {
        store.wrong.filter { !isIsolatedQ(it.qid) }.map { Question(it.qid, it.stem, it.options, it.answer, it.explain, it.material, it.module, origKey = it.key) } +
        store.favs.filter { !isIsolatedQ(it.qid) }.map { Question(it.qid, it.stem, it.options, it.answer, it.explain, it.material, it.module, origKey = it.key) }
    }
    var idx by remember { mutableIntStateOf(0) }
    var revealed by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize()) {
        TopBar("闪卡小抄 · 背题模式", onBack)
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)) {
            if (pool.isEmpty()) {
                Text("闪卡小抄暂无卡片：先刷题积累错题/收藏，再来翻卡。",
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(top = 24.dp))
                Text("返回上一页去刷题积累 ›", color = Teal, fontWeight = FontWeight.Bold,
                    fontSize = 14.sp,
                    modifier = Modifier.clickable(role = Role.Button) { onBack() }
                        .padding(vertical = 6.dp))
            } else {
                val q = pool[idx.coerceAtMost(pool.size - 1)]
                Text("${idx.coerceAtMost(pool.size - 1) + 1}/${pool.size} · ${q.mod}",
                    fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                if (q.d.isNotEmpty()) RichText(q.d, 15, imgMaxHeightDp = 300)
                EightOptTag(q.o.size)
                RichText(q.s)
                q.o.forEachIndexed { i, opt ->
                    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                        .background(if (revealed && i == q.a)
                            correctColor().copy(alpha = 0.20f)
                            else MaterialTheme.colorScheme.surfaceVariant)
                        .padding(14.dp)) {
                        Text(optLetter(i),
                            fontWeight = FontWeight.Bold, modifier = Modifier.width(28.dp))
                        Box(Modifier.weight(1f)) { RichText(opt, imgMaxHeightDp = 120) }
                        if (revealed && i == q.a) Text("✓", color = correctColor(),
                            fontWeight = FontWeight.Bold, fontSize = 18.sp)
                    }
                }
                if (revealed && q.w.isNotEmpty()) {
                    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                        .background(MaterialTheme.colorScheme.surfaceVariant).padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text("解析", fontWeight = FontWeight.Bold, color = Teal)
                        RichText(stripExplainLetters(q.w), 15)
                    }
                }
                Button(onClick = {
                    if (revealed) { revealed = false; idx = (idx + 1) % pool.size }
                    else revealed = true
                }, Modifier.fillMaxWidth().heightIn(min = 52.dp), shape = RoundedCornerShape(16.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                    Text(if (revealed) "下一题" else "看答案", fontSize = 16.sp)
                }
                Text("闪卡小抄：先想答案再翻卡看解析，不计成绩、不进错题本；到期复测仍按 1/3/7/14 天走。", fontSize = 12.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

// B站精选视频学习路径(2026-12-17):24条外链,数据同 data/bilibili-path.json,内置保离线
data class BiliVideo(val n: Int, val bv: String, val title: String, val up: String, val url: String, val cat: String, val summary: String) {
    val shortTitle: String get() = mapOf(1 to "零基础系统课·行测+申论", 2 to "图形推理四类", 3 to "逻辑判断四类", 4 to "论证推理", 5 to "类比推理", 6 to "定义判断", 7 to "立体图形推理", 8 to "图推刷题·以练代背", 9 to "省考图推刷题", 10 to "言语选词真题串讲", 11 to "言语错题复盘", 12 to "工程问题口诀", 13 to "数量复盘秒杀法", 14 to "资料速算5法", 15 to "花生资料深度复盘", 16 to "半月谈常识课", 17 to "党史口诀88条", 18 to "地理口诀88条", 19 to "文学科技常识", 20 to "历史朝代口诀歌", 21 to "常识快问快答", 22 to "申论一口气学完", 23 to "申论大作文", 24 to "国考大作文带写")[n] ?: title
}
data class BiliStage(val name: String, val goal: String, val items: List<BiliVideo>)
val BILI_STAGES = listOf(
    BiliStage("第1组 · 零基础总览", "先摸清行测+申论全貌，再分模块学", listOf(
        BiliVideo(1, "BV1Jm6eYgEdf", "（允许白嫖）一套可能是B站最系统的公务员考试教程| 零基础考公基础学习网课 | 行测+申论合集精讲 | 国考、省考通用 | 考公知识点、技巧讲解", "白衣染i霜华", "https://www.bilibili.com/video/BV1Jm6eYgEdf/", "言语理解与表达", "126集全模块系统课，言语部分包括中心理解高频考点、曲线救国法、选项区分，以及逻辑填空高频考点与词语专项，播放量15.1万。通用方法：中心理解题先抓关联词与主题词、区分文段结构；逻辑填空先分析语境逻辑关系再辨析词语。易错点是把选项当文段主旨、凭第一印象选成语。适合零基础按顺序打基础，单看言语部分即可，不必一次刷完全部126集。"),
    )),
    BiliStage("第2组 · 判断推理", "图推→逻辑→类比→定义→立体，欧阳疯打底再刷题", listOf(
        BiliVideo(2, "BV1KYLS6ZECn", "2小时搞定图形推理（位置类+样式类+属性类+数量类）", "公考欧阳疯", "https://www.bilibili.com/video/BV1KYLS6ZECn/", "判断推理", "合集《7小时带你学完判断推理》第1集，1个半小时讲完图形推理四大高频考点：位置类、样式类、属性类、数量类，UP主不卖课不引流、纯公益分享，8.3万播放。通用方法：先定性（曲直、对称、开闭）再定量（点线面角素），位置类想平移旋转翻转。易错点是见图就数数、不先判断考法，难题恋战拖时间。适合图推零基础先立框架，再配合刷题巩固。"),
        BiliVideo(3, "BV1soLU6pEcR", "2小时搞定逻辑判断（翻译推理、真假推理、组合排列、相似结构）", "公考欧阳疯", "https://www.bilibili.com/video/BV1soLU6pEcR/", "判断推理", "同一合集第4集，1个多小时讲逻辑判断四大模块：翻译推理、真假推理、组合排列、相似结构，11.5万播放。通用方法：翻译推理先画符号再推导，真假推理找矛盾与反对关系，组合排列用排除法与代入法，相似结构抓论证结构对应。易错点是翻译符号画错、排列题硬推不代入。适合逻辑判断想系统过一遍的考生。"),
        BiliVideo(4, "BV13rLU6eESj", "2小时搞定逻辑推理（加强论证、削弱论证、解释说明、归纳推理）", "公考欧阳疯", "https://www.bilibili.com/video/BV13rLU6eESj/", "判断推理", "同一合集第5集，1个半小时讲加强论证、削弱论证、解释说明、归纳推理四种论证题，3.8万播放。通用方法：先找论点论据、辨明论证结构，再看选项是搭桥还是拆桥；削弱题优先找因果倒置与另有他因，归纳题只选“可能”不选“必然”。易错点是没读清论点就看选项、把无关项当削弱。适合论证题正确率不稳时系统过一遍。"),
        BiliVideo(5, "BV1JTLS61EVj", "1小时搞定类比推理", "公考欧阳疯", "https://www.bilibili.com/video/BV1JTLS61EVj/", "判断推理", "同一合集第3集，56分钟讲完类比推理四大题型：外延关系、内涵关系、语义关系、语法关系，4.5万播放。通用方法：先判词项间的关系类型（种属、并列、对应），再用造句法验证选项，语义题抓感情色彩与程度轻重。易错点是只看表面词义、忽视二级辨析。适合类比推理想快速成体系的考生，1小时看完就能上手刷题。"),
        BiliVideo(6, "BV1QPLD6iEwF", "1 小时搞定定义判断", "公考欧阳疯", "https://www.bilibili.com/video/BV1QPLD6iEwF/", "判断推理", "判断推理最后一块拼图，仅 34 分钟、性价比最高。"),
        BiliVideo(7, "BV15jLS6zE6f", "图形推理：折叠、拼合、截面、视图", "公考欧阳疯", "https://www.bilibili.com/video/BV15jLS6zE6f/", "判断推理", "补上必看图推课之外的立体题短板：折叠、视图、截面、拼合一次讲全。"),
        BiliVideo(8, "BV12ujR6kEUH", "以练代背，夯实基础(一)", "超格刘义恒", "https://www.bilibili.com/video/BV12ujR6kEUH/", "判断推理", "刘义恒图推刷题合集第1集（共14集、256.2万播放），54分钟练10道题，边练边背思维导图，专攻考试最高频考点，66.2万播放。通用方法：每道题先想考法再动手，练完对照导图复盘规律，定性定量位置立体四类轮换练。易错点是只看答案不复盘、刷题不归纳。适合跟完图推理论课后，用每天10题把框架练成条件反射。"),
        BiliVideo(9, "BV1JLqzBKEMW", "26省考海海刷判断推理〔图推刷题1〕", "相小兮", "https://www.bilibili.com/video/BV1JLqzBKEMW/", "判断推理", "本期是26省考图推刷题合集，给出四组共40道题的答案，并附一套图推方法框架：定性看曲直、对称、开闭，定量数点线面角素，位置想平移旋转翻转，立体看展开图与截面；汉字题先按汉字本身想笔画偏旁，再按图形想线条与封闭区域。易错点是单题恋战拖垮整体时间，作者建议先用几分钟拿下简单题，难题留到涂卡时再看。该视频发布不久，播放量尚低。"),
    )),
    BiliStage("第3组 · 言语理解", "系统课打底，复盘课学错题怎么复盘", listOf(
        BiliVideo(10, "BV1dqhi6rEJB", "（已完结）（适用于：公务员考试 行测/申论 学科 国考 省考 事业单位 选调生 三支一扶 多省联考）上岸村加油杯", "上岸村张弓言语", "https://www.bilibili.com/video/BV1dqhi6rEJB/", "言语理解与表达", "本合集把2025、2026两年的选词填空真题按首字母分成13节、每节上下两讲系统串讲，是UP主十余年教学精华的免费公益课。逻辑填空的通用方法是先看语境找逻辑对应（转折、递进、并列、解释说明），再辨词语（含义侧重、程度轻重、感情色彩、固定搭配），最后结合文段整体验证。易错点是只凭语感选词、忽视前后呼应的提示词。建议按顺序跟练，把高频实词成语的辨析积累成自己的词表。"),
        BiliVideo(11, "BV1MEME6pE37", "言语复盘完整教学：错题复盘方法", "上岸村张弓言语", "https://www.bilibili.com/video/BV1MEME6pE37/", "言语理解与表达", "专讲言语错题复盘方法，帮突破正确率瓶颈，7 分钟短课，时间性价比高。"),
    )),
    BiliStage("第4组 · 数量与资料", "数量抓工程等高频，资料先速算再深度复盘", listOf(
        BiliVideo(12, "BV13kTYzEELa", "数量关系——工程混合", "公考夏老师", "https://www.bilibili.com/video/BV13kTYzEELa/", "数量关系", "1分多钟的口诀短视频，讲工程问题中合作时间的判断口诀：甲乙合作用时介于两甲和两乙之间。通用方法：工程问题先设工作总量为1或取效率的最小公倍数赋值，再用“工作量÷效率和=合作时间”求解；合作时间一定比单独最快的人更短、比单独最慢的人更快。易错点是把合作时间误算成两人时间相加或直接取平均。适合当作工程问题的速记口诀，配合题库练几道合作题巩固。"),
        BiliVideo(13, "BV1i66pBREja", "7分钟全对？数量复盘这样才对！第9季模考，全是母题！！！", "灰兔", "https://www.bilibili.com/video/BV1i66pBREja", "数量关系", "以粉笔模考大赛第九季数量关系全题为素材复盘，播放量4.6万，定位是15年数量名师的秒杀讲解：拒绝硬算，强调用数字特性、倍数整除、代入排除等方法40秒左右解一题。通用要点：先看选项找整除与倍数特征，能代入验证就不列方程；工程、行程、排列组合等母题要先认题型再套方法。易错点是每题都列方程死算、不会用选项反推。适合有基础后跟练提速。"),
        BiliVideo(14, "BV1pXnwz7EXX", "资料分析——5种速算方法", "公考夏老师", "https://www.bilibili.com/video/BV1pXnwz7EXX", "资料分析", "UP主的资料速算短视频，简介只有“资料速算学会这5种方法就够了”，同系列还覆盖截位直除、百化分、错位加减、差分法、增长量速算等。通用方法：先看选项差距定精度，差距大可截位估算，差距小再精算；百分数先化成常用分数（如1/7约等于14.3%）；比大小用差分法或直除首位。易错点是不看选项直接硬算、基期与现期公式混用。适合资料入门后当作速算工具箱逐个练熟。"),
        BiliVideo(15, "BV1yCpM6sEnE", "花生资料分析2小时深度复盘", "阳兮", "https://www.bilibili.com/video/BV1yCpM6sEnE", "资料分析", "2小时复盘花生十三资料分析全部考点，播放量4.7万，简介明确说不只讲知识点，也讲学习的侧重点与方法选择；合集另有提速篇，包括识别题型、找数、速算技巧大全、分析优化与误差分析。通用方法：先读题干定考点再去材料找数，基期量用现期除以（1+增长率），增长量用现期乘增长率再除以（1+增长率），比重与平均数注意两期比较的方向。易错点是找错统计口径、把同比当环比。适合学过一遍资料后来系统梳理。"),
    )),
    BiliStage("第5组 · 常识与政治", "半月谈系统过，李梦娇口诀磨耳朵", listOf(
        BiliVideo(16, "BV1AT4y1B7xb", "半月谈讲常识", "半月谈公考", "https://www.bilibili.com/video/BV1AT4y1B7xb/", "常识判断", "半月谈官方账号的常识课，10集：政治常识5集、历史常识2集、地理常识2集、文学常识1集，每集约50分钟，88.7万播放。通用方法：按专题系统学，政治先抓理论考点，历史地理文学按高频考点串讲，学完一集做一组常识题。注意政治常识部分是2022年录制，时政考点以最新为准。适合常识想系统补基础的考生，每天一集慢慢过。"),
        BiliVideo(17, "BV1DY41167T9", "常识速记口诀88条-中共党史", "公考李梦娇", "https://www.bilibili.com/video/BV1DY41167T9/", "常识判断", "《常识速记口诀88条》的党史部分，84.4万播放。通用方法：党史按时间线成串记，会议、决议、转折点用口诀定位年代，再串政策与人物；先记大事件顺序，再补细节。易错点是年代混淆、会议与决议张冠李戴。适合党史零散记不住时跟着口诀过一遍，再配合题库里的常识题巩固。"),
        BiliVideo(18, "BV1Q58BzHE5y", "考公考编必看 | 李梦娇常识速记口诀88条", "公考李梦娇", "https://www.bilibili.com/video/BV1Q58BzHE5y/", "常识判断", "李梦娇《常识速记口诀88条》的地理部分（口诀85-88），127.6万播放，视频会随88条持续更新。通用方法：地理按中国地理、世界地理、自然地理成串记，山脉、河流、气候用口诀带背，边唱边记比干背快。易错点是孤立背知识点、经纬度与气候带张冠李戴。适合常识地理薄弱时集中背一遍，睡前磨耳朵效果更好。"),
        BiliVideo(19, "BV1SWtA6hEFp", "文学科技常识六", "公考李梦娇", "https://www.bilibili.com/video/BV1SWtA6hEFp/", "常识判断", "文学常识快问快答，针对日常耳熟能详却极易踩坑的文学知识点做自测。UP主有15年公考从业经验，主编《常识速记口诀88条》《常识9大绝技》。通用方法：常识重在平时积累，文学部分按朝代、作家、作品、体裁成串记忆，科技部分抓高频概念与生活应用；做题先排除明显错误项。易错点是把相似作家作品张冠李戴、凭印象作答。建议搭配她的口诀课成体系背诵。"),
        BiliVideo(20, "BV1P7411z7DH", "历史朝代口诀歌", "公考李梦娇", "https://www.bilibili.com/video/BV1P7411z7DH/", "常识判断", "一首歌唱完中国历史朝代顺序，63.1万播放，UP主说“上万小伙伴反映考场上直接秒杀真题”。通用方法：先会唱朝代顺序，再往每个朝代里填代表人物、事件与制度；朝代歌解决“先后顺序”，细节靠题库补。易错点是只会唱不会用、朝代与事件对不上号。适合历史朝代顺序总记混时背下来，一劳永逸。"),
        BiliVideo(21, "BV1rBm8YLEAT", "挑战国考常识问答：3 分钟快问快答", "公考李梦娇", "https://www.bilibili.com/video/BV1rBm8YLEAT/", "常识判断", "3 分钟快问快答自测，98 万播放验证过的考前查漏，碎片时间就能测出常识盲区。"),
    )),
    BiliStage("第6组 · 申论", "先一口气学完框架，再大作文带写", listOf(
        BiliVideo(22, "BV1f8bH6AEjf", "2027凌霄申论 - 一口气学完系列课（超快！超干！超短！）", "凌霄申论", "https://www.bilibili.com/video/BV1f8bH6AEjf", "", "17集系列课，按题型分讲底层心法、问题类、对策类、问题对策类、意义类、经验启示类、原因类、综合分析类，以及公文概括、宣传、方案、短评，另有直播批改。通用方法：小题先按问题、原因、对策、意义等要素拆分材料要点，再按题干要求组织答案；大作文先立意后列提纲。易错点是抄材料不加工、要点遗漏。注意UP主深耕广东申论，河南考生学小题方法通用，大作文注意结合本省考情。"),
        BiliVideo(23, "BV1g9pX64E7A", "申论大作文彻底学明白", "凌霄申论", "https://www.bilibili.com/video/BV1g9pX64E7A/", "", "补 17 集系列课缺的大作文专集：找准主题当下立意、中心论点、分论点、标题 + 开头 + 结尾、论证，全流程。"),
        BiliVideo(24, "BV1JbmyYUEpn", "2024年国考（行政执法）大作文带写", "公考学姐李悟gift", "https://www.bilibili.com/video/BV1JbmyYUEpn", "", "带写2024年国考行政执法卷大作文，题干与材料5全文附在简介中，围绕执法工作的“力、理、利”立意，1000至1200字。通用方法：大作文先从材料提炼核心立意，确立总论点与分论点，分论点之间讲清逻辑关系，每段做到论点、论据、分析齐全。易错点是偏离“力理利”这个题眼、空喊口号没有执法实例支撑。适合申论有基础后跟写一篇，再对照修改。"),
    )),
)
@Composable
fun BiliPathView(store: Store, openQuiz: (String, String) -> Unit, onBack: () -> Unit) {
    val ctx = LocalContext.current
    var watched by remember { mutableStateOf(store.biliWatched) }
    var expanded by remember { mutableStateOf(setOf<String>()) }
    Column(Modifier.fillMaxSize()) {
        TopBar("B站视频学习路径", onBack)
        LazyColumn(Modifier.weight(1f).padding(horizontal = 16.dp),
            contentPadding = PaddingValues(top = 10.dp, bottom = 12.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp)) {
            item {
                Text("点卡展开总结；只有「去B站看」跳转。已看 ${watched.size}/24",
                    fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            BILI_STAGES.forEach { stage ->
                item {
                    Column(Modifier.padding(top = 8.dp)) {
                        Text(stage.name, fontWeight = FontWeight.Bold, fontSize = 16.sp)
                        Text(stage.goal, fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
                items(stage.items) { v ->
                    Column(Modifier.fillMaxWidth().cardSurface()
                        // 点卡片只展开/收起总结，绝不跳转；只有「去B站看」跳转
                        .clickable(role = Role.Button) {
                            expanded = if (expanded.contains(v.bv)) expanded - v.bv
                                       else expanded + v.bv
                        }.padding(horizontal = 14.dp, vertical = 12.dp),
                        verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text("${v.n}. ${v.shortTitle}", fontSize = 15.sp, fontWeight = FontWeight.Bold, maxLines = 2, overflow = TextOverflow.Ellipsis)
                        Text("作者：${v.up}" + if (watched.contains(v.bv)) " · ✓ 已看" else "",
                            fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        if (expanded.contains(v.bv)) {
                            Text(noBreakPercent("总结：" + v.summary),
                                style = TextStyle(fontSize = 13.sp, lineHeight = 20.sp,
                                    lineBreak = StrictLineBreak),
                                color = MaterialTheme.colorScheme.onSurfaceVariant)
                            Text("原标题：${v.title}", fontSize = 12.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        Text(if (expanded.contains(v.bv)) "收起总结 ⌃" else "展开总结 ⌄",
                            fontSize = 13.sp, fontWeight = FontWeight.Bold, color = Teal,
                            modifier = Modifier.padding(vertical = 2.dp))
                        if (expanded.contains(v.bv)) Row(horizontalArrangement = Arrangement.spacedBy(8.dp),
                            verticalAlignment = Alignment.CenterVertically) {
                            Text("去B站看 ↗", fontSize = 13.sp, fontWeight = FontWeight.Bold,
                                color = Color.White,
                                modifier = Modifier.clip(RoundedCornerShape(999.dp))
                                    .background(Teal).clickable {
                                        try {
                                            ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(v.url)))
                                        } catch (e: Exception) {
                                            Toast.makeText(ctx, "打不开链接", Toast.LENGTH_SHORT).show()
                                        }
                                    }.padding(horizontal = 12.dp, vertical = 12.dp))
                            if (v.cat.isNotEmpty()) Text("看完练10题", fontSize = 13.sp,
                                fontWeight = FontWeight.Bold, color = Teal,
                                modifier = Modifier.clip(RoundedCornerShape(999.dp))
                                    .background(Teal.copy(alpha = 0.14f))
                                    .clickable { openQuiz(v.cat, "看完练 · ${v.cat}") }
                                    .padding(horizontal = 12.dp, vertical = 12.dp))
                            Spacer(Modifier.weight(1f))
                            Text(if (watched.contains(v.bv)) "✓ 已看" else "标已看",
                                fontSize = 13.sp, fontWeight = FontWeight.Bold,
                                color = if (watched.contains(v.bv)) Teal
                                    else MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.clip(RoundedCornerShape(999.dp))
                                    .background(MaterialTheme.colorScheme.surfaceVariant)
                                    .clickable(role = Role.Button) {
                                        watched = if (watched.contains(v.bv)) watched - v.bv
                                            else watched + v.bv
                                        store.biliWatched = watched
                                    }.padding(horizontal = 12.dp, vertical = 12.dp))
                        }
                    }
                }
            }
            item { Spacer(Modifier.height(8.dp)) }
        }
    }
}

// 申论规范词短卡（第二批）：四类短卡，原创整理，借 StudyPackView 展开看
val NORM_WORDS = listOf(
    ShenlunSection("概括提炼（原话→规范词）", "老百姓办事要跑好几趟 → 办事流程繁琐、群众跑腿多\n没人管、互相推 → 职责不清、推诿扯皮\n东西卖不出去 → 产销对接不畅、销路受阻\n钱不够用 → 资金保障不足\n大家不愿意参加 → 群众参与度低、积极性不高\n网上骂声一片 → 舆情发酵、社会反响强烈"),
    ShenlunSection("对策动词（主体+动词+内容）", "完善……机制 / 健全……制度\n强化……监管 / 加大……投入\n畅通……渠道 / 拓宽……路径\n压实……责任 / 明确……分工\n推广……经验 / 打造……品牌\n整治……乱象 / 规范……秩序"),
    ShenlunSection("分析连接（逻辑词）", "表层看……深层看……\n一方面……另一方面……\n既要……也要……\n归根结底 / 究其原因\n由此可见 / 这说明\n长远来看 / 从根本上"),
    ShenlunSection("公文套语（按文种）", "通知：为……现将有关事项通知如下\n倡议：为此，我们倡议……\n汇报：现将……情况汇报如下\n讲话：借此机会，我讲三点意见\n结尾：特此通知 / 以上汇报，请审阅"),
)
// 申论弱项教程(2026-12-17):8节,数据同 data/shenlun-tutorial.json,内置保离线
data class ShenlunSection(val title: String, val body: String)
val SHENLUN_TUTORIAL = listOf(
    ShenlunSection("0 申论微练（每天5-8分钟）", "三句话：问题→原因→怎么办\n圈词1分钟→提炼词2分钟→写3句5分钟\n批改看漏点/抄原话/规范词，改一处交二稿"),
    ShenlunSection("1 先诊断", "拿最近2套题对答案\n每题只标一类：漏要点 / 没归类 / 抄原话 / 格式字数错\n先补丢分最多的一类"),
    ShenlunSection("2 审题勾画 · 3分钟", "圈：题型、对象、范围、字数\n只勾：问题词、对策词、成效词\n草稿先分组，再动笔"),
    ShenlunSection("3 归纳概括", "总起一句 + 分条写\n每条：提炼词 + 材料依据\n宁多勿少，同义合并"),
    ShenlunSection("4 综合分析", "先表态，再分条给理由\n词句：本义 → 深层含义 → 问题/意义 → 对策\n原因：直接 + 深层"),
    ShenlunSection("5 对策建议", "问题与对策一一对应\n每条：主体 + 手段 + 内容 + 目的\n不写空话「加强重视」"),
    ShenlunSection("6 公文贯彻", "先分文种：通知/倡议/汇报/讲话稿\n照这个顺序写：标题+称谓+开头+主体分条+结尾+落款。例：通知先写标题，再写称谓，正文分条，最后落款\n语言按对象切换"),
    ShenlunSection("7 大作文", "立意一句话写清\n3个分论点从材料提炼，不重叠\n每段：分论点+材料例子+分析；不编数据"),
    ShenlunSection("8 限时训练", "每天1小题：概括15′/分析20′/对策20′/公文25′\n每周1大作文60′\n复盘：数漏点→抄提炼词→隔3天重写"),
)
@Composable
fun ShenlunTutorialView(onBack: () -> Unit) {
    var openTitle by remember { mutableStateOf("") }
    Column(Modifier.fillMaxSize()) {
        TopBar("申论弱项教程", onBack)
        LazyColumn(Modifier.weight(1f).padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            item {
                Text("先诊断丢分类型，再按题型补。配合 B 站申论视频看方法，回申论页签按 24 类分类练对应题型。",
                    fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            items(SHENLUN_TUTORIAL) { sec ->
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant)
                    .clickable { openTitle = if (openTitle == sec.title) "" else sec.title }
                    .padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(sec.title, fontSize = 15.sp, fontWeight = FontWeight.Bold,
                            modifier = Modifier.weight(1f))
                        Text(if (openTitle == sec.title) "▾" else "▸",
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    if (openTitle == sec.title) sec.body.split("\n").forEach { line ->
                        Text(line, fontSize = 13.sp, lineHeight = 19.sp,
                            modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp))
                                .background(MaterialTheme.colorScheme.surface).padding(8.dp))
                    }
                }
            }
            item { Spacer(Modifier.height(8.dp)) }
        }
    }
}


// 云盘原创结构(2026-12-19):公基五模块+事业单位面试,只借分类结构,内容原创,不抄机构原题
val GONGJI_PACK = listOf(
    ShenlunSection("政治理论", "政治理论 马克思主义哲学\n物质决定意识，意识对物质有能动反作用；实践是检验真理的唯一标准。\n政治理论 唯物辩证法\n联系、发展、矛盾三大观点；对立统一是根本规律；量变积累到一定程度引起质变。\n政治理论 认识论\n认识从实践中来、到实践中去，经历感性认识到理性认识的飞跃。\n政治理论 毛泽东思想\n活的灵魂：实事求是、群众路线、独立自主；农村包围城市、武装夺取政权道路。\n政治理论 邓小平理论\n社会主义本质是解放和发展生产力；改革开放是决定当代中国命运的关键一招。\n政治理论 三个代表/科学发展观\n代表先进生产力、先进文化、人民根本利益；科学发展观核心是以人为本。\n政治理论 新时代思想\n坚持党的全面领导；以人民为中心；新发展理念：创新、协调、绿色、开放、共享。\n政治理论 中国式现代化\n人口规模巨大、全体人民共同富裕、物质文明和精神文明相协调、人与自然和谐共生、走和平发展道路。\n政治理论 全过程人民民主\n民主选举、协商、决策、管理、监督五个环节贯通。\n政治理论 依法治国\n坚持党的领导、人民当家作主、依法治国有机统一。"),
    ShenlunSection("法律基础", "法律基础 宪法地位\n宪法是国家根本法，具有最高法律效力；全国人大是最高国家权力机关。\n法律基础 公民基本权利\n选举权和被选举权年满18周岁；言论、出版、集会、结社、游行、示威自由。\n法律基础 行政法\n行政处罚种类：警告、罚款、没收违法所得、责令停产停业、暂扣或吊销许可证、行政拘留。\n法律基础 行政复议与诉讼\n对行政行为不服可申请行政复议或提起行政诉讼；复议一般向上一级行政机关提出。\n法律基础 民法典总则\n自然人从出生时起到死亡时止具有民事权利能力；18周岁以上为完全民事行为能力人。\n法律基础 合同\n合同成立一般经历要约与承诺；违约责任包括继续履行、采取补救措施、赔偿损失。\n法律基础 物权\n不动产物权变动以登记为生效要件；动产物权变动以交付为生效要件。\n法律基础 刑法原则\n罪刑法定、适用刑法平等、罪责刑相适应三大基本原则。\n法律基础 犯罪构成\n主体、主观方面、客体、客观方面四要件；正当防卫、紧急避险不负刑事责任。\n法律基础 刑罚种类\n主刑：管制、拘役、有期徒刑、无期徒刑、死刑；附加刑：罚金、剥夺政治权利、没收财产。"),
    ShenlunSection("经济常识", "经济常识 市场经济\n市场在资源配置中起决定性作用，更好发挥政府作用。\n经济常识 供求关系\n价格由价值决定、受供求影响；供大于求价格下降，供不应求价格上升。\n经济常识 GDP与GNP\nGDP按国土原则统计，GNP按国民原则统计。\n经济常识 通货膨胀\n货币供应过多导致物价总水平持续上涨；治理靠紧缩性货币与财政政策。\n经济常识 财政政策\n扩张性：增支减税刺激需求；紧缩性：减支增税抑制过热。\n经济常识 货币政策\n三大工具：存款准备金率、再贴现率、公开市场业务。\n经济常识 恩格尔系数\n食品支出占消费总支出比重，系数越低生活水平越高。\n经济常识 基尼系数\n衡量收入分配差距，0到1之间，数值越大差距越大。\n经济常识 CPI\n居民消费价格指数，反映物价变动，是观察通胀的重要指标。\n经济常识 汇率\n本币升值利于进口、不利于出口；贬值则相反。"),
    ShenlunSection("文史常识", "文史常识 诸子百家\n儒家孔子孟子、道家老子庄子、法家韩非、墨家墨子、兵家孙子。\n文史常识 四大发明\n造纸术、印刷术、火药、指南针。\n文史常识 科举制度\n隋朝创立，唐朝完善，明清八股取士，1905年废除。\n文史常识 近代大事\n1840鸦片战争、1894甲午战争、1911辛亥革命、1919五四运动、1921中共成立、1949新中国成立。\n文史常识 唐宋八大家\n韩愈、柳宗元、欧阳修、苏洵、苏轼、苏辙、王安石、曾巩。\n文史常识 四大名著\n《三国演义》罗贯中、《水浒传》施耐庵、《西游记》吴承恩、《红楼梦》曹雪芹。\n文史常识 二十四节气\n立春雨水惊蛰春分，清明谷雨立夏小满，芒种夏至小暑大暑，立秋处暑白露秋分，寒露霜降立冬小雪，大雪冬至小寒大寒。\n文史常识 古代官制\n三省六部：中书、门下、尚书省；吏户礼兵刑工六部。\n文史常识 书法绘画\n王羲之《兰亭序》、颜真卿、柳公权；顾恺之《洛神赋图》、张择端《清明上河图》。\n文史常识 传统节日\n春节、元宵、清明、端午、七夕、中秋、重阳；端午纪念屈原，中秋赏月团圆。"),
    ShenlunSection("科技地理", "科技地理 中国航天\n东方红一号1970年发射；神舟五号杨利伟首飞；嫦娥探月、天问探火、北斗导航全球组网。\n科技地理 新能源\n太阳能、风能、水能、核能、地热能；碳达峰碳中和目标。\n科技地理 生物常识\n细胞是生物体结构功能基本单位；DNA是主要遗传物质；光合作用释放氧气。\n科技地理 物理常识\n光速约30万千米/秒；声音不能在真空传播；杠杆省力费距离。\n科技地理 中国地理之最\n最大岛台湾岛、最大湖青海湖、最高峰珠穆朗玛峰、最长河长江、最大沙漠塔克拉玛干。\n科技地理 四大高原盆地\n青藏、内蒙古、黄土、云贵高原；塔里木、准噶尔、柴达木、四川盆地。\n科技地理 气候类型\n热带季风、亚热带季风、温带季风、温带大陆性、高原山地气候。\n科技地理 河流湖泊\n长江黄河自西向东；鄱阳湖最大淡水湖；京杭大运河世界最长人工运河。\n科技地理 世界地理\n七大洲四大洋；最大洲亚洲、最大洋太平洋；赤道穿过南美洲、非洲、东南亚。\n科技地理 环保常识\n垃圾分类：可回收物、有害垃圾、厨余垃圾、其他垃圾；湿地被称为地球之肾。"),
    ShenlunSection("自编小测30题（点开看答案）", "1. [政治] 实践是检验真理的唯一标准，这体现了？ 答案：认识来源于实践\n2. [政治] 新发展理念不包括？ 答案：高速（应为创新协调绿色开放共享）\n3. [法律] 全国人大是？ 答案：最高国家权力机关\n4. [法律] 完全民事行为能力人的年龄起点是？ 答案：18周岁\n5. [法律] 不动产物权变动的生效要件是？ 答案：登记\n6. [法律] 刑法三大基本原则不包括？ 答案：疑罪从无（属刑诉原则）\n7. [经济] 市场在资源配置中起什么作用？ 答案：决定性作用\n8. [经济] 衡量收入差距的指标是？ 答案：基尼系数\n9. [经济] 紧缩性货币政策会？ 答案：提高存款准备金率\n10. [经济] 恩格尔系数越低说明？ 答案：生活水平越高\n11. [文史] 科举制度创立于？ 答案：隋朝\n12. [文史] 《清明上河图》作者是？ 答案：张择端\n13. [文史] 五四运动发生于？ 答案：1919年\n14. [文史] 唐宋八大家中父子三人是？ 答案：苏洵苏轼苏辙\n15. [地理] 中国最大淡水湖是？ 答案：鄱阳湖\n16. [地理] 世界最长人工运河是？ 答案：京杭大运河\n17. [科技] 北斗导航系统属于？ 答案：卫星导航系统\n18. [地理] 湿地被称为？ 答案：地球之肾\n19. [法律] 行政处罚中限制人身自由的是？ 答案：行政拘留\n20. [法律] 合同成立的两个阶段是？ 答案：要约与承诺\n21. [经济] CPI反映的是？ 答案：居民消费价格变动\n22. [经济] 本币升值对出口的影响是？ 答案：不利于出口\n23. [文史] 四大发明不包括？ 答案：地动仪\n24. [文史] 二十四节气中昼夜等长的是？ 答案：春分秋分\n25. [科技] 声音不能在什么中传播？ 答案：真空\n26. [科技] DNA中文名是？ 答案：脱氧核糖核酸\n27. [政治] 中国式现代化的特征不包括？ 答案：对外扩张\n28. [政治] 全过程人民民主的环节不包括？ 答案：民主审判\n29. [法律] 正当防卫的法律后果是？ 答案：不负刑事责任\n30. [法律] 附加刑不包括？ 答案：拘役（属主刑）"),
    ShenlunSection("21天安排表", "阶段 天数 任务\n第一轮通读 第1-5天 每天一个模块，速记卡读两遍并复述\n小测检验 第6-7天 30题限时做，错题标注模块\n第二轮强化 第8-14天 每天一个模块+错题重做，法律经济多花一天\n查漏补缺 第15-20天 只看薄弱模块和错题，每天默写10个知识点\n考前收尾 第21天 通读全部速记卡标题，调整作息\n记忆小技巧\n法律记数字：18岁、登记生效、主刑五种，数字题最爱考。\n经济记方向：升值贬值、扩张紧缩，先判断方向再选。\n文史记配对：作者配作品、事件配年份，成对记不易混。\n地理记之最：最大最高最长，之最题是送分题。\n说明：本资料为原创学习整理，例题均为自编，知识点用自己的话归纳，仅供个人备考学习参考，不替代官方公告与教材。考试信息以报考地官方发布为准。"),
)
val INTERVIEW_PACK = listOf(
    ShenlunSection("一、综合分析（谈看法）", "表态 分析 对策 升华\n表态 ：一句话给判断，不骑墙。「这件事值得肯定，但要防走偏」也是判断。\n分析 ：从主体拆——群众、单位、社会；或从原因拆——思想、制度、执行。选一个角度拆到底，别每个角度都沾一点。\n对策 ：对应分析里的原因，一条原因配一条对策，措施要说清谁做、怎么做。\n升华 ：落回岗位——「如果我入职，遇到这类事我会……」一句即可，不喊口号。\n常见坑：只骂不建、只夸不防；对策写「加强宣传」就停——要补宣传给谁、用什么方式。"),
    ShenlunSection("二、组织管理（办活动/搞调研）", "目的 准备 实施 总结\n目的 ：先说清这件事要解决什么问题，后面所有安排都为它服务。\n准备 ：人、财、物、时间、方案报批，五样过一遍，挑重点说。\n实施 ：分阶段推进，关键节点说清分工和应急预案（下雨怎么办、人不够怎么办）。\n总结 ：效果怎么评估、材料怎么归档、经验怎么复用。\n常见坑：流水账报菜名。考官想听的是你考虑到了别人没考虑到的细节，比如通知要留回执、调研样本要分层。"),
    ShenlunSection("三、应急应变（出事了怎么办）", "稳住 处置 善后 反思\n稳住 ：先控制局面——安抚情绪、隔离风险、第一时间报告领导。顺序不能乱：安全第一，报告同步。\n处置 ：查清事实再处理，分清轻重缓急，能当场解决的当场解决，不能的给明确时限。\n善后 ：受影响的人怎么补偿、信息怎么公开、舆情怎么回应。\n反思 ：流程哪里有漏洞，怎么补，形成长效机制。\n常见坑：一上来就道歉认错不查事实；或只处理事不处理人。记住：先人后事、先急后缓。"),
    ShenlunSection("四、人际关系（和同事领导群众相处）", "定位 反思 沟通 推进\n定位 ：先摆正自己的位置——新人多学、老同志多担、面对群众是服务者。\n反思 ：先从自己身上找原因，不急着怪别人，这在考场上是加分项。\n沟通 ：找合适时机、合适方式私下谈，对事不对人，带着方案去谈而不是带着情绪。\n推进 ：谈完落到工作上，用结果证明，不纠缠对错。\n常见坑：告状式答题、忍气吞声式答题。正确姿态：尊重、主动、就事论事、工作为重。"),
    ShenlunSection("综合分析1", "题目： 现在很多单位把工作群当成办公主阵地，下班后消息不断。有人说这是敬业，有人说这是形式主义。你怎么看？\n各位考官，我的看法是：工作群本身是工具，用好了提效，用滥了就变成负担，关键看单位怎么管。\n先说积极的一面。工作群确实解决了信息传递慢的问题，紧急事项一键通知、文件共享、留痕可查，对基层单位来说是实实在在的便利。\n但下班后消息不断，问题出在三个地方。第一，边界不清，什么事该发群里、什么事该走正式流程，没有规矩，久而久之事事都往群里扔。第二，考核跑偏，有的单位把回复速度当态度，逼得大家半夜盯着手机，回复了也不代表落实了。第三，形式大于内容，收到、好的刷屏一片，真正要解决的问题反而被淹没。\n要治理，我认为三件事可以做。一是定规矩，明确非紧急事项不在休息时间发布，紧急事项也要注明时限。二是改考核，看工作结果不看回复速度，让大家把精力放在落实上。三是减负，能合并通知的合并，能用正式文件的用文件，群只做辅助。\n如果我入职，我会先适应单位的沟通习惯，同时在自己负责的工作里做到通知清楚、时限明确，不给同事添无效负担。回答完毕。"),
    ShenlunSection("综合分析2", "题目： 有地方推行「无证明城市」，群众办事不用再开各种证明。对此你怎么看？\n各位考官，我认为这是政务服务从「群众跑腿」转向「数据跑腿」的实在进步，值得肯定，也需要把后续做扎实。\n过去群众办事最头疼的就是证明：证明我是我、证明我没结婚，来回跑几个部门，材料还互相打架。无证明改革把核查责任从群众身上转到部门之间，通过数据共享、告知承诺来替代纸质证明，省的是群众的时间，考的是部门的协同能力。\n当然，推进中也有要注意的地方。一是数据要准，共享数据如果过期错误，群众反而更麻烦，所以要有纠错渠道。二是不能一刀切，涉及重大利益的事项，该核实的还要核实，承诺制也要配事后核查和失信惩戒。三是照顾不会用智能手机的老年人，保留线下帮办窗口。\n说到底，改革的成色看群众的实际感受。如果我将来在窗口岗位，我会做到能内部核查的不让群众跑，必须群众提供的，一次说清清单，让群众只跑一趟。回答完毕。"),
    ShenlunSection("组织管理1", "题目： 单位要组织一次面向社区老年人的防诈骗宣传活动，领导交给你负责，你怎么组织？\n各位考官，这次活动的目的是让社区老年人听得懂、记得住、用得上防诈骗知识，我会按准备、实施、总结三个阶段来组织。\n准备阶段，先摸清底数：和社区对接，了解老年人数量、活动场地、常用方言；内容上不贪多，聚焦冒充子女借钱、保健品推销、虚假中奖三类高发骗局，请派出所民警结合本地真实案例讲；形式上准备大字版宣传单和情景短剧，避免照本宣科；时间选在上午老年人活动集中的时段，提前通过社区广播和楼栋长通知，留好联系电话确认到场人数。\n实施阶段，流程控制在一小时内：先短剧开场吸引注意，再由民警拆解骗局套路，中间穿插有奖问答检验理解，最后发放防诈骗联系卡，上面印子女电话填写栏和报警电话。现场安排工作人员一对一帮老人把手机里的陌生来电拦截功能打开，这是最实用的环节。同时做好拍照记录和签到。\n总结阶段，统计参与人数，随机回访几位老人看知识记住没有，把活动照片和总结报领导，并建议把宣传做成季度常态，针对新骗局及时更新内容。回答完毕。"),
    ShenlunSection("组织管理2", "题目： 领导让你调研本单位年轻干部的思想动态，你打算怎么开展？\n各位考官，这项调研的目的是摸清年轻干部的真实想法，为后续培养管理提供依据。难点在于让人说真话，所以我会在方式上多下功夫。\n前期准备：先明确调研维度，包括工作满意度、职业规划、培训需求、生活困难四个方面，设计匿名问卷，题目以选择题为主、开放题为辅，避免问得太敏感；同时选取不同科室、不同入职年限的代表准备座谈。\n实施阶段分两条线：问卷通过内部系统发放，强调匿名和用途，回收率目标定在九成以上；座谈分两场，一场新入职的、一场工作三五年的，分开谈更容易放开，座谈时我只引导不评判，做好记录但不记名。\n分析阶段，把问卷数据和座谈意见交叉验证，提炼共性问题，比如晋升通道、加班、培训机会，按轻重排序，提出可落地的建议，区分单位能解决的和需要上级支持的。最后形成报告报领导，并注意全程保密，不让调研变成变相考核。回答完毕。"),
    ShenlunSection("应急应变1", "题目： 你在办事大厅值班，一位群众因为材料不全办不了业务，情绪激动，大声吵闹，引来围观。你怎么办？\n各位考官，我会先稳住局面，再解决问题，最后反思改进。\n第一，稳住现场。我会先请这位群众到旁边的休息区坐下，递杯水，用平和的语气请他慢慢说，同时示意同事继续办理其他群众的业务，避免围观扩大。如果情绪实在激动，我会请大厅负责人过来协助，但不会和群众争辩对错。\n第二，查清问题。等他情绪平复，我仔细核对他缺什么材料、为什么缺。是我们一次性告知没说清，还是他理解有误？如果能通过内部核查或容缺受理解决的，当场办；确实缺关键材料的，我把缺什么、去哪开、怎么开写成纸条给他，并留下我的联系电话，承诺他补齐后优先办理，不用重新排队。\n第三，善后反思。事后我会把情况报告领导，并建议把高频业务的材料清单做成大字版上墙、二维码扫码看，从源头减少这类矛盾。群众发火往往是因为跑了冤枉路，把服务做在前面，冲突自然就少。回答完毕。"),
    ShenlunSection("应急应变2", "题目： 你负责的会议还有半小时开始，主讲人突然来电说路上堵车，要迟到一小时。你怎么办？\n各位考官，我会先确认情况、同步报告、调整议程，把影响降到最低。\n第一，快速确认。问清主讲人堵车位置和预计到达时间，判断是改期还是调整顺序，同时第一时间向领导报告，提出我的建议方案，请领导定夺。\n第二，调整安排。如果会议还有其他议程，把后面的议程提前，先开起来；如果只有主讲内容，考虑能否改为线上连线先讲，或者播放主讲人提前准备的课件视频，互动环节等他到场再进行。同时通知参会人员新的安排，说明原因并致歉，在等待区准备茶水和会议材料，让大家先预习。\n第三，善后总结。会议结束后向参会人员再次致歉说明，整理会议纪要及时发放。这件事也提醒我，今后组织重要会议要提前一天和主讲人确认行程，预留机动时间，并准备备用方案。回答完毕。"),
    ShenlunSection("人际关系1", "题目： 你刚入职，科室一位老同志总把杂活推给你，还当众说你学历高应该多干点。你怎么办？\n各位考官，遇到这种情况，我会先摆正心态，再妥善沟通，最后用工作说话。\n第一，正确看待。新人入职多干点杂活，本来就是熟悉业务、融入集体的过程，整理材料、跑腿送文这些事，看似琐碎，其实能让我快速了解科室运转。老同志经验丰富，他的话可能没有恶意，我不会往心里去，更不会当众顶撞。\n第二，主动沟通。找一个合适的时机，我会私下和他聊聊，感谢他这段时间的指点，同时坦诚说明我手头正在跟进的几项工作，问他哪些更优先，请他帮我排个序。这样既尊重了他，也让他了解我的工作量。\n第三，持续提升。我会把经手的每件小事都做扎实，主动学习业务知识，尽快能独立承担工作。当我的能力被大家认可，杂活自然会变成正经任务。职场上，计较一时得失不如积累长期口碑。回答完毕。"),
    ShenlunSection("人际关系2", "题目： 你和同事合作一个项目，他的方案被领导采纳，你的方案被否定了，你心里不服气。怎么办？\n各位考官，方案被否定心里不舒服是人之常情，但我会把情绪和工作分开，重点放在学习和推进上。\n第一，理性看待。领导采纳哪个方案，考虑的是整体效果，不是针对个人。我的方案被否，说明在某些方面确实不如同事的，我会认真对比两个方案，找出差距：是数据支撑不足，还是可行性考虑不周。\n第二，主动请教。找机会和同事交流，请他讲讲方案的思路，真诚地肯定他的长处。这既能学到东西，也能维护合作关系，毕竟项目还要一起做完。\n第三，全力推进。方案定了就不再纠结，我会把自己负责的部分做到最好，在执行中如果发现可以优化的地方，通过正常渠道提建议。团队协作里，个人面子要让位于工作成效，这次学到的经验，下次做方案就能用上。回答完毕。"),
    ShenlunSection("7天练习计划", "天数 任务 验收标准\n第1天 通读四类框架，每类默写答题顺序 合上资料能说出四类顺序\n第2天 综合分析2道：先自答录音，再对逐字稿 每道3分钟内说完不断片\n第3天 组织管理2道，重点练细节（通知回执、应急预案） 每道至少说出2个细节\n第4天 应急应变2道，练顺序：稳住→处置→善后 顺序不乱，先人后事\n第5天 人际关系2道，练姿态：反思在先、不告状 不出现抱怨式表达\n第6天 混合抽题4道，计时模拟，家人朋友当考官 思考1分钟、答题3分钟\n第7天 复盘录音，整理自己的口头禅和高频句 形成个人答题习惯清单"),
    ShenlunSection("考场清单", "进门：敲门、问好、落座自然，不慌张整理东西。\n听题：抓关键词——问的是看法、做法还是怎么办，别答偏。\n思考：用框架在草稿纸上列3-4个要点，不要写整句。\n答题：先给结论再展开；语速放慢，停顿比嗯啊好。\n眼神：轮流看考官，不要只盯主考官或桌面。\n结尾：「回答完毕」干脆收尾，不拖泥带水补充。\n离场：致谢、轻关门。考完不回头打听成绩。"),
    ShenlunSection("答题自查表（每次练习后打分）", "维度 自查问题 分值\n审题 答的是题目问的吗？有没有跑题 20\n结构 顺序清楚吗？考官能跟上吗 20\n内容 措施具体吗？有没有细节和例子 30\n表达 流畅吗？口头禅多吗？语速合适吗 20\n姿态 眼神、坐姿、礼貌到位吗 10\n说明：本资料为原创学习整理，例题均为自编，知识点用自己的话归纳，仅供个人备考学习参考，不替代官方公告与教材。考试信息以报考地官方发布为准。"),
)

@Composable
fun StudyPackView(title: String, intro: String, sections: List<ShenlunSection>, onBack: () -> Unit) {
    var openTitle by remember { mutableStateOf("") }
    Column(Modifier.fillMaxSize()) {
        TopBar(title, onBack)
        LazyColumn(Modifier.weight(1f).padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            item { Text(intro, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant) }
            items(sections) { sec ->
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant)
                    .clickable { openTitle = if (openTitle == sec.title) "" else sec.title }
                    .padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(sec.title, fontSize = 15.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                        Text(if (openTitle == sec.title) "▾" else "▸", color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    if (openTitle == sec.title) sec.body.split("\n").forEach { line ->
                        Text(line, fontSize = 13.sp, lineHeight = 19.sp,
                            modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp))
                                .background(MaterialTheme.colorScheme.surface).padding(8.dp))
                    }
                }
            }
            item { Spacer(Modifier.height(8.dp)) }
        }
    }
}

val NORM_CARDS: List<Pair<String, List<Triple<String,String,String>>>> = listOf(
    "概括提炼" to listOf(
        Triple("老百姓办事要跑好几趟", "办事流程繁琐、群众跑腿多", "政务服务办事流程繁琐、群众跑腿多，亟待推进一网通办。"),
        Triple("没人管、互相推", "职责不清、推诿扯皮", "基层治理职责不清、推诿扯皮，导致小事拖大、难事拖炸。"),
        Triple("东西卖不出去", "产销对接不畅、销路受阻", "农产品产销对接不畅、销路受阻，丰产不丰收问题突出。"),
        Triple("钱不够用", "资金保障不足", "基层公共服务资金保障不足，难以满足群众日益增长的需求。"),
        Triple("大家不愿意参加", "群众参与度低、积极性不高", "社区活动群众参与度低、积极性不高，治理合力尚未形成。"),
        Triple("网上骂声一片", "舆情发酵、社会反响强烈", "事件经网络传播后舆情发酵、社会反响强烈，须及时回应关切。"),
    ),
    "对策动词" to listOf(
        Triple("把制度建起来", "完善……机制 / 健全……制度", "完善基层治理机制，健全矛盾纠纷多元化解制度。"),
        Triple("管严一点", "强化……监管 / 加大……投入", "强化食品安全监管，加大基层执法力量投入。"),
        Triple("路子打开", "畅通……渠道 / 拓宽……路径", "畅通群众诉求表达渠道，拓宽农民增收致富路径。"),
        Triple("谁负责说清", "压实……责任 / 明确……分工", "压实属地管理责任，明确部门职责分工。"),
        Triple("好经验推广", "推广……经验 / 打造……品牌", "推广试点成功经验，打造具有本地特色的治理品牌。"),
        Triple("乱象治一治", "整治……乱象 / 规范……秩序", "整治市场乱象，规范行业经营秩序。"),
    ),
    "分析连接" to listOf(
        Triple("表面是…其实是…", "表层看……深层看……", "表层看是办事难，深层看是体制机制不顺。"),
        Triple("一头…另一头…", "一方面……另一方面……", "一方面要稳增长，另一方面要防风险。"),
        Triple("两个都要", "既要……也要……", "既要金山银山，也要绿水青山。"),
        Triple("说到底", "归根结底 / 究其原因", "归根结底，是发展不平衡不充分的问题。"),
        Triple("这说明", "由此可见 / 这说明", "由此可见，群众满意是检验工作的根本标准。"),
        Triple("往远看", "长远来看 / 从根本上", "长远来看，必须靠改革创新激发内生动力。"),
    ),
    "公文套语" to listOf(
        Triple("通知开头", "为……现将有关事项通知如下", "为做好防汛工作，现将有关事项通知如下。"),
        Triple("倡议开头", "为此，我们倡议……", "为此，我们倡议广大市民绿色出行、低碳生活。"),
        Triple("汇报开头", "现将……情况汇报如下", "现将我市基层治理工作情况汇报如下。"),
        Triple("讲话开头", "借此机会，我讲三点意见", "借此机会，我讲三点意见，与大家共勉。"),
        Triple("通知结尾", "特此通知", "以上事项，请遵照执行，特此通知。"),
        Triple("汇报结尾", "以上汇报，请审阅", "以上汇报，请审阅，不当之处请批评指正。"),
    ),
)
@Composable
fun NormWordsView(onBack: () -> Unit) {
    var cat by remember { mutableStateOf(0) }
    Column(Modifier.fillMaxSize()) {
        TopBar("申论规范词短卡", onBack)
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            NORM_CARDS.forEachIndexed { i, c ->
                Text(c.first, fontSize = 13.sp, fontWeight = FontWeight.Bold,
                    color = if (cat == i) Color.White else Teal,
                    modifier = Modifier.clip(RoundedCornerShape(999.dp))
                        .background(if (cat == i) Teal else Teal.copy(alpha = 0.14f))
                        .clickable { cat = i }.padding(horizontal = 14.dp, vertical = 8.dp))
            }
        }
        LazyColumn(Modifier.weight(1f).padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(NORM_CARDS[cat].second) { r ->
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant).padding(12.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text("${r.first} → ${r.second}", fontSize = 15.sp, fontWeight = FontWeight.Bold)
                    Text("完整句：${r.third}", fontSize = 13.sp, lineHeight = 19.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            item { Spacer(Modifier.height(8.dp)) }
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
        LazyColumn(Modifier.weight(1f).padding(horizontal = 16.dp),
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
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant)
                    .clickable { openDetail(e) }.padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(e.title, fontSize = 16.sp)
                    Text(e.sub, fontSize = 12.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    // 一句话看点：从正文去标签取前一句，卡片上先看值不值得点开
                    Text("看点：" + e.body.replace(Regex("<[^>]+>"), " ")
                        .split(Regex("\\s+")).filter { it.isNotEmpty() }
                        .joinToString(" ").take(60).ifEmpty { e.sub },
                        fontSize = 12.sp, color = Teal, maxLines = 2,
                        overflow = TextOverflow.Ellipsis)
                }
            }
            item { Spacer(Modifier.height(8.dp)) }
        }
    }
}

@Composable
fun ResourceDetailView(title: String, body: String, srcName: String, srcUrl: String,
                       onBack: () -> Unit) {
    Column(Modifier.fillMaxSize()) {
        TopBar("资料", onBack)
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(title, fontSize = 19.sp, fontWeight = FontWeight.Bold)
            RichText(body, 15)
            if (srcUrl.isNotEmpty()) {
                val ctx = LocalContext.current
                var webOpen by remember(srcUrl) { mutableStateOf(false) }
                Text("来源：" + srcName.ifEmpty { srcUrl }, fontSize = 12.sp, color = Teal)
                Button(onClick = { webOpen = !webOpen },
                    Modifier.fillMaxWidth().heightIn(min = 50.dp),
                    shape = RoundedCornerShape(14.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                    Text(if (webOpen) "收起来源原文" else "在App内看来源原文",
                        fontWeight = FontWeight.Bold, fontSize = 15.sp)
                }
                if (webOpen) {
                    InAppWebView(srcUrl, Modifier.fillMaxWidth().height(480.dp))
                    Text("打不开时用浏览器兜底 ↗", fontSize = 12.sp, color = Teal,
                        modifier = Modifier.clickable(role = Role.Button) {
                            try { ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(srcUrl))) }
                            catch (e: Exception) { }
                        }.padding(vertical = 6.dp))
                }
            }
        }
    }
}

@Composable
fun MaterialsView(store: Store, onBack: () -> Unit) {
    var items by remember { mutableStateOf<List<JSONObject>>(emptyList()) }
    var failed by remember { mutableStateOf(false) }
    var theme by remember { mutableStateOf("全部") }
    var mtype by remember { mutableStateOf("全部类型") }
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
    val themes = listOf("全部") + items.map { it.optString("theme") }.filter { it.isNotEmpty() }.distinct().sorted()
    val types = listOf("全部类型") + items.map { it.optString("type") }.filter { it.isNotEmpty() }.distinct().sorted()
    val shown = items.filter {
        (theme == "全部" || it.optString("theme") == theme) &&
        (mtype == "全部类型" || it.optString("type") == mtype)
    }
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
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            types.forEach { t ->
                Text(t, color = if (mtype == t) Color.White else Teal,
                    modifier = Modifier.clip(RoundedCornerShape(16.dp))
                        .background(if (mtype == t) Teal
                                    else MaterialTheme.colorScheme.surfaceVariant)
                        .clickable { mtype = t }
                        .padding(horizontal = 12.dp, vertical = 6.dp))
            }
        }
        Text("素材短卡：一张只记一句，按主题 + 类型分类筛选，写作时按题型挑。共 ${shown.size} 张",
            fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp))
        LazyColumn(Modifier.weight(1f).padding(horizontal = 16.dp),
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
            if (items.isNotEmpty() && shown.isEmpty()) item {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("这个筛选下没有素材卡，换个主题/类型试试。", fontSize = 13.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Text("看全部素材 ›", color = Teal, fontWeight = FontWeight.Bold,
                        fontSize = 14.sp,
                        modifier = Modifier.clickable(role = Role.Button) {
                            theme = "全部"; mtype = "全部类型"
                        }.padding(vertical = 6.dp))
                }
            }
            items(shown) { m ->
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant).padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(m.optString("text"), fontSize = 14.sp, lineHeight = 20.sp)
                    Text(m.optString("theme") + " · " + m.optString("type") + " · " +
                        m.optString("source"), fontSize = 11.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Text("适用：" + when (m.optString("type")) {
                        "案例" -> "对策/分析题举例，写清主体做法成效"
                        "名言" -> "大作文开头结尾点题，后接河南案例"
                        else -> "大作文开头/分论点，点题后接材料分析"
                    }, fontSize = 11.sp, color = Teal)
                }
            }
            item { Spacer(Modifier.height(8.dp)) }
        }
    }
}

@Composable
fun CiyuView(store: Store, onBack: () -> Unit) {
    var words by remember { mutableStateOf<List<JSONObject>>(emptyList()) }
    var failed by remember { mutableStateOf(false) }
    var query by remember { mutableStateOf("") }
    var openId by remember { mutableStateOf("") }
    var theme by remember { mutableStateOf("全部主题") }
    var ciyuLimit by remember { mutableStateOf(20) }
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
    val themes = listOf("全部主题") + words.map { it.optString("theme") }
        .filter { it.isNotEmpty() }.distinct().sorted()
    val shown = words.filter {
        (theme == "全部主题" || it.optString("theme") == theme) &&
        (query.isEmpty() || it.optString("t").contains(query) ||
            it.optString("def").contains(query) || it.optString("theme").contains(query))
    }.take(ciyuLimit)
    Column(Modifier.fillMaxSize()) {
        TopBar("成语词语手册", onBack)
        OutlinedTextField(query, { query = it },
            label = { Text("搜成语 / 释义 / 主题") },
            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp), singleLine = true)
        Row(Modifier.horizontalScroll(rememberScrollState())
            .padding(horizontal = 16.dp, vertical = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            themes.forEach { t ->
                Text(t, fontSize = 13.sp, fontWeight = FontWeight.Bold,
                    color = if (theme == t) Color.White else Teal,
                    modifier = Modifier.clip(RoundedCornerShape(999.dp))
                        .background(if (theme == t) Teal else Teal.copy(alpha = 0.14f))
                        .clickable { theme = t }.padding(horizontal = 12.dp, vertical = 12.dp))
            }
        }
        LazyColumn(Modifier.weight(1f).padding(horizontal = 16.dp, vertical = 8.dp),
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
            if (words.isNotEmpty() && shown.isEmpty()) item {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("没有符合的成语，换个关键词试试。", fontSize = 13.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Text("清空搜索看全部 ›", color = Teal, fontWeight = FontWeight.Bold,
                        fontSize = 14.sp,
                        modifier = Modifier.clickable(role = Role.Button) {
                            query = ""; theme = "全部主题"
                        }.padding(vertical = 6.dp))
                }
            }
            items(shown) { w ->
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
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
                    Text(w.optString("def"), fontSize = 13.sp, lineHeight = 19.sp,
                        maxLines = if (openId == w.optString("t")) Int.MAX_VALUE else 2,
                        overflow = TextOverflow.Ellipsis,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Text(if (openId == w.optString("t")) "收起" else "点开例句 · 易错 · 辨析",
                        fontSize = 12.sp, fontWeight = FontWeight.Bold, color = Teal)
                    if (openId == w.optString("t")) {
                        if (w.optString("ex").isNotEmpty())
                            Text("例：" + w.optString("ex"), fontSize = 13.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant)
                        if (w.optString("col").isNotEmpty())
                            Text("搭配：" + w.optString("col"), fontSize = 12.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant)
                        if (w.optString("pit").isNotEmpty())
                            Text("易错：" + w.optString("pit"), fontSize = 12.sp,
                                color = MaterialTheme.colorScheme.error)
                        if (w.optString("diff").isNotEmpty())
                            Text("辨析：" + w.optString("diff"), fontSize = 12.sp, color = Teal)
                    }
                }
            }
            if (shown.size >= ciyuLimit) item {
                Text("加载更多（每页20条）", fontSize = 14.sp, fontWeight = FontWeight.Bold,
                    color = Teal, modifier = Modifier.clickable { ciyuLimit += 20 }
                        .padding(vertical = 12.dp))
            }
            item { Spacer(Modifier.height(8.dp)) }
        }
    }
}


@Composable
fun SiyiluView(store: Store, onBack: () -> Unit) {
    var entries by remember { mutableStateOf<List<JSONObject>>(emptyList()) }
    var failed by remember { mutableStateOf(false) }
    var query by remember { mutableStateOf("") }
    var subcat by remember { mutableStateOf("全部题型") }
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
    val subcats = listOf("全部题型") + entries.map { it.optString("subcat") }
        .filter { it.isNotEmpty() }.distinct().sorted()
    val shown = entries.filter {
        (subcat == "全部题型" || it.optString("subcat") == subcat) &&
        (query.isEmpty() || it.optString("key").contains(query) ||
            it.optString("method").contains(query) || it.optString("subcat").contains(query))
    }.take(80)
    Column(Modifier.fillMaxSize()) {
        TopBar("解题思路库", onBack)
        OutlinedTextField(query, { query = it }, label = { Text("搜题型 / 方法") },
            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp), singleLine = true)
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            subcats.forEach { t ->
                Text(t, color = if (subcat == t) Color.White else Teal,
                    modifier = Modifier.clip(RoundedCornerShape(16.dp))
                        .background(if (subcat == t) Teal
                                    else MaterialTheme.colorScheme.surfaceVariant)
                        .clickable { subcat = t }
                        .padding(horizontal = 12.dp, vertical = 6.dp))
            }
        }
        LazyColumn(Modifier.weight(1f).padding(horizontal = 16.dp, vertical = 8.dp),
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
                Text("思路短卡：按题型分类，一张只记一种方法+一个易错点。共 ${entries.size} 条，显示 ${shown.size} 条", fontSize = 12.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            if (entries.isNotEmpty() && shown.isEmpty()) item {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("没有符合的思路卡，换个关键词/题型试试。", fontSize = 13.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Text("清空筛选看全部 ›", color = Teal, fontWeight = FontWeight.Bold,
                        fontSize = 14.sp,
                        modifier = Modifier.clickable(role = Role.Button) {
                            query = ""; subcat = "全部题型"
                        }.padding(vertical = 6.dp))
                }
            }
            items(shown) { e ->
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant).padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(e.optString("key"), fontSize = 14.sp, maxLines = 3,
                        overflow = TextOverflow.Ellipsis)
                    if (e.optString("method").isNotEmpty())
                        Text("思路：" + e.optString("method"), fontSize = 12.sp, color = Teal)
                    if (e.optString("trap").isNotEmpty())
                        Text("易错：" + e.optString("trap"), fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.error)
                    Text(e.optString("subcat") + " " + e.optString("lesson"), fontSize = 11.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            item { Spacer(Modifier.height(8.dp)) }
        }
    }
}


@Composable
fun DailyEssayHomeCard(store: Store, modifier: Modifier = Modifier, onOpen: () -> Unit) {
    var card by remember { mutableStateOf<DailyCard?>(null) }
    var dayKey by remember { mutableStateOf("") }
    var loadFailed by remember { mutableStateOf(false) }
    var attempt by remember { mutableIntStateOf(0) }
    LaunchedEffect(attempt) {
        try {
            val cards = withContext(Dispatchers.Default) { parseDailyCards(store.fetchData("daily-essays-v1.json")) }
            val (days, key) = beijingDay(); dayKey = key
            card = dailyEssayPick(cards, days)
            loadFailed = card == null
        } catch (e: Exception) { loadFailed = true }
    }
    val c = card
    if (c == null) {
        // v137 离线失败整卡可点重试,不再死显「加载中…」(同 iOS/网页)
        Column(modifier.cardSurface()
            .clickable(role = Role.Button) { if (loadFailed) attempt += 1 else onOpen() }
            .padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text("每日范文", color = Teal, fontWeight = FontWeight.Bold, fontSize = 15.sp, maxLines = 1)
            Text(if (loadFailed) "范文数据待联网缓存" else "加载中…",
                fontWeight = FontWeight.SemiBold, fontSize = 14.sp, lineHeight = 20.sp, modifier = Modifier.height(40.dp))
            Text(if (loadFailed) "联网打开一次后离线也能看" else "",
                fontSize = 12.sp, lineHeight = 16.sp, modifier = Modifier.height(32.dp))
            Spacer(Modifier.weight(1f))
            Text(if (loadFailed) "点这里重试 ›" else "先看例子再点选仿写 ›",
                fontSize = 12.sp, maxLines = 1, color = Teal)
        }
        return
    }
    val status = "" // v133 不打卡:不显示已看/已仿写状态
    Column(modifier.cardSurface()
        .clickable(role = Role.Button) { onOpen() }.padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text("每日范文", color = Teal, fontWeight = FontWeight.Bold, fontSize = 15.sp, maxLines = 1)
        Text(c.short.ifEmpty { c.title }, fontWeight = FontWeight.SemiBold, fontSize = 14.sp,
            lineHeight = 20.sp, maxLines = 2, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.height(40.dp))
        Text(c.thesis, fontSize = 12.sp, lineHeight = 16.sp, maxLines = 2,
            overflow = TextOverflow.Ellipsis, modifier = Modifier.height(32.dp),
            color = MaterialTheme.colorScheme.onSurfaceVariant)
        Spacer(Modifier.weight(1f))
        Text(status.trim().removePrefix("·").trim().let { if (it.isEmpty()) "先看例子再点选仿写 ›" else "$it · 先看例子再仿写 ›" },
            fontSize = 12.sp, maxLines = 1, color = Teal)
    }
}

// 官方文本无全文转载:点开在App内看官方原文(v143不再跳外部浏览器;旧缓存无url走兜底表)
@Composable
fun DailyOriginalCard(card: DailyCard) {
    val ctx = LocalContext.current
    val url = card.url.ifEmpty { OFFICIAL_URL_FALLBACK[card.cardId] ?: "" }
    var open by remember(card.cardId) { mutableStateOf(false) }
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
        .background(Teal.copy(alpha = 0.10f))
        .padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text("范文全文 · 官方原文", fontWeight = FontWeight.Bold, color = Teal, fontSize = 15.sp)
        Text("版权原因只做拆解＋短摘录，不整篇转载。", fontSize = 12.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant)
        if (url.isEmpty()) {
            Text("原文链接缺失，先看下方拆解", fontSize = 13.sp,
                fontWeight = FontWeight.Bold, color = Teal)
        } else {
            Button(onClick = { open = !open }, Modifier.fillMaxWidth().heightIn(min = 50.dp),
                shape = RoundedCornerShape(14.dp),
                colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                Text(if (open) "收起原文" else "在App内看官方原文全文",
                    fontWeight = FontWeight.Bold, fontSize = 15.sp)
            }
            if (open) {
                InAppWebView(url, Modifier.fillMaxWidth().height(440.dp))
                Text("打不开时用浏览器兜底 ↗", fontSize = 12.sp, color = Teal,
                    modifier = Modifier.clickable(role = Role.Button) {
                        try { ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) }
                        catch (e: Exception) {
                            Toast.makeText(ctx, "打不开原文链接", Toast.LENGTH_SHORT).show()
                        }
                    }.padding(vertical = 6.dp))
            }
        }
    }
}
@Composable
fun DailyFullText(store: Store, essayId: String, onOpenEntry: (() -> Unit)? = null) {
    var mt by remember(essayId) { mutableStateOf<String?>(null) }
    var tried by remember(essayId) { mutableStateOf(false) }
    var attempt by remember(essayId) { mutableIntStateOf(0) }
    LaunchedEffect(essayId, attempt) {
        tried = false
        try { mt = withContext(Dispatchers.Default) { loadEssayModelText(store, essayId) } } catch (e: Exception) { }
        tried = true
    }
    if (mt != null) {
        Text("范文全文", fontWeight = FontWeight.Bold, color = Teal)
        Text(mt!!, fontSize = 14.sp, lineHeight = 22.sp)
    } else if (tried) {
        // 全文未缓存时的兜底入口:整行可点进原题,不再另设按钮
        Text(if (onOpenEntry != null) "范文全文未缓存，点这里进原题看全文 ›"
             else "范文数据待联网缓存，点这里重试 ›",
            fontSize = 13.sp, fontWeight = FontWeight.Bold, color = Teal,
            modifier = Modifier.fillMaxWidth()
                .clickable(role = Role.Button) {
                    if (onOpenEntry != null) onOpenEntry() else attempt += 1 }
                .padding(vertical = 8.dp))
    }
}
// v143 每日范文拆结构带练一步:人话指令+例子在上,点选判对错逐项讲,主按钮推进。
// options=Triple(文本,是否正解,点这项的讲解);正解位置按seed洗牌不固定。
@Composable
fun FanwenPickStep(instruction: String, options: List<Triple<String, Boolean, String>>,
                   seed: Long, nextLabel: String, onNext: () -> Unit) {
    val opts = remember(seed, options) {
        shuffledIndices(seed, options.size).map { options[it] }
    }
    var picked by remember(seed) { mutableIntStateOf(-1) }
    var msg by remember(seed) { mutableStateOf("") }
    val pickedRight = picked in opts.indices && opts[picked].second
    Text(instruction, fontSize = 14.sp, lineHeight = 21.sp, fontWeight = FontWeight.SemiBold)
    opts.forEachIndexed { i, (opt, isRight, why) ->
        val bg = when {
            picked == i && isRight -> Teal.copy(alpha = 0.20f)
            picked == i -> MaterialTheme.colorScheme.error.copy(alpha = 0.15f)
            else -> MaterialTheme.colorScheme.surfaceVariant
        }
        Text("${optLetter(i)}. $opt", fontSize = 15.sp, lineHeight = 22.sp,
            modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
                .background(bg).heightIn(min = 56.dp)
                .clickable(role = Role.Button) { picked = i; msg = why }
                .padding(14.dp))
    }
    if (msg.isNotEmpty()) Text(msg, fontSize = 13.sp, lineHeight = 19.sp,
        color = if (pickedRight) Teal else MaterialTheme.colorScheme.error)
    Button(onClick = onNext, enabled = pickedRight,
        modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp),
        shape = RoundedCornerShape(14.dp),
        colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
        Text(if (pickedRight) nextLabel else "先点对上面那一项",
            fontWeight = FontWeight.Bold, fontSize = 15.sp)
    }
}

// v143 每日范文完整带练:看拆→照点→填空→拼装→半仿→整仿,每步有内容有主按钮,
// 不空白写;旧版只有拆解文字+点选一句,3步就没了。整仿点对才回调保存。
@Composable
fun FanwenCoachSteps(card: DailyCard, dayKey: String, savedText: String,
                     onFinish: (String) -> Unit) {
    var step by remember(card.cardId, dayKey) { mutableIntStateOf(0) }
    var finished by remember(card.cardId, dayKey) { mutableStateOf(false) }
    val thesis = card.thesis.ifBlank { "完善公共服务" }
    val subs = card.subPoints.filter { it.isNotBlank() }.ifEmpty { listOf(thesis) }
    val firstSub = subs[0]
    val secondSub = subs.getOrElse(1) { firstSub }
    val effectOpt = thesis + "，群众很满意，日子更方便了。"
    val sloganOpt = "要努力提升水平，让群众满意。"
    val seedBase = dayKey.hashCode().toLong() * 31 + card.cardId.hashCode()
    val stepNames = listOf("看拆", "照点", "填空", "拼装", "半仿", "整仿")
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("拆结构带练（不用自己写，跟着点）", fontWeight = FontWeight.Bold,
            color = Teal, fontSize = 15.sp, modifier = Modifier.padding(top = 6.dp))
        if (step < 6) {
            Text("第 ${step + 1}/6 步 · ${stepNames[step]}" +
                if (savedText == firstSub && !finished) "（上次已仿写过，可再练一遍）" else "",
                fontSize = 13.sp, fontWeight = FontWeight.Bold, color = Teal)
            AppProgress(step / 6f, Modifier.fillMaxWidth())
        }
        when (step) {
            0 -> {
                Text("先看老师怎么拆这篇，只看不动手：", fontSize = 14.sp,
                    lineHeight = 21.sp, fontWeight = FontWeight.SemiBold)
                Text("① 中心句（定方向）：$thesis", fontSize = 14.sp, lineHeight = 21.sp)
                subs.forEachIndexed { i, sub ->
                    Text("② 做法条${i + 1}（具体干什么）：$sub",
                        fontSize = 14.sp, lineHeight = 21.sp)
                }
                card.scoringPoints.firstOrNull()?.let {
                    Text("③ 得分句（采分点）：$it", fontSize = 14.sp, lineHeight = 21.sp)
                }
                if (card.modelIdea.isNotBlank())
                    Text("老师思路：${card.modelIdea}", fontSize = 13.sp, lineHeight = 19.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                Text("记住顺序：先定方向，再列做法，最后对得分句。效果句（满意、方便）和口号（努力提升）都不算做法。",
                    fontSize = 13.sp, lineHeight = 19.sp)
                Button(onClick = { step = 1 },
                    Modifier.fillMaxWidth().heightIn(min = 52.dp),
                    shape = RoundedCornerShape(14.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                    Text("看懂了，照着点 ›", fontWeight = FontWeight.Bold, fontSize = 15.sp)
                }
            }
            1 -> FanwenPickStep(
                "照着点：哪一句是定方向的中心句？例：中心句管方向，做法条管具体干什么。",
                listOf(
                    Triple(thesis, true, "对，这句定方向，后面做法条都围着它展开。"),
                    Triple(effectOpt, false, "这句写的是效果（满意、方便），不是定方向。找管方向那句。"),
                    Triple(firstSub, false, "这句是做法条，讲具体干什么，不是定方向的中心句。")),
                seedBase + 1, "下一步：填空 ›") { step = 2 }
            2 -> FanwenPickStep(
                "填空：中心句是「$thesis」。第一条做法挖空了：___。选能填进去的做法。",
                listOf(
                    Triple(firstSub, true, "填对了：有总括说法又有材料细节，只写做法。"),
                    Triple(sloganOpt, false, "「努力提升」是口号，没有具体做法，填进去不得分。"),
                    Triple(effectOpt, false, "这句是效果不是做法。做法要写清干什么、干在什么上。")),
                seedBase + 2, "下一步：拼装 ›") { step = 3 }
            3 -> FanwenPickStep(
                "拼装：把中心句和做法条拼成一段，哪一版顺序对？先方向、后做法，不混效果句。",
                listOf(
                    Triple(if (subs.size >= 2) "$thesis。$firstSub；$secondSub。"
                        else "$thesis。$firstSub。",
                        true, "拼对了：中心句在前，做法条跟在后面，一条接一条。"),
                    Triple("$firstSub。$thesis。",
                        false, "顺序反了：先定方向（中心句），再列做法。"),
                    Triple("$thesis。$effectOpt",
                        false, "后面混进了效果句。拼装只拼中心句+做法条，效果不写。")),
                seedBase + 3, "下一步：半仿 ›") { step = 4 }
            4 -> {
                val head = firstSub.substringBefore("：").substringBefore(":")
                    .substringBefore("，").take(12).ifBlank { "完善服务" }
                FanwenPickStep(
                    "半仿：老师给半句「$head：___」，你选后半句补完整。要有材料细节，只写做法。",
                    listOf(
                        Triple(firstSub, true, "补对了：总括说法+材料细节，半句变整句。"),
                        Triple("$head：群众很满意", false,
                            "后半句写的是效果（满意），不是做法。找带具体做法那项。"),
                        Triple(sloganOpt, false, "这是口号，补不进半句。找和半句对得上的做法。")),
                    seedBase + 4, "下一步：整仿 ›") { step = 5 }
            }
            5 -> FanwenPickStep(
                "整仿：${card.task.ifBlank { "点选一整句仿写" }}要有分论点说法和材料细节，只写做法，不写效果、不喊口号。",
                listOf(
                    Triple(firstSub, true, "整仿成立：有分论点说法和材料细节，只写做法。"),
                    Triple(effectOpt, false, "这句写效果（满意、方便），不是整仿。找只写做法那句。"),
                    Triple(sloganOpt, false, "这句是口号，没有材料细节。找只写做法那句。")),
                seedBase + 5, "完成带练 ✓") {
                if (!finished) { finished = true; onFinish(firstSub) }
                step = 6
            }
            else -> {
                Text("✓ 6步走完：看拆→照点→填空→拼装→半仿→整仿。仿写句已保存。",
                    fontSize = 14.sp, lineHeight = 21.sp, fontWeight = FontWeight.Bold,
                    color = Teal)
                val checks = card.checklist.filter { it.isNotBlank() }.take(3)
                    .ifEmpty { listOf("中心句定方向了", "做法条有材料细节", "没写效果和口号") }
                Text("交卷前自查：" + checks.joinToString("；"),
                    fontSize = 13.sp, lineHeight = 19.sp)
                OutlinedButton(onClick = { step = 0 },
                    Modifier.fillMaxWidth().heightIn(min = 50.dp),
                    shape = RoundedCornerShape(14.dp)) {
                    Text("再练一遍", fontWeight = FontWeight.Bold, fontSize = 15.sp, color = Teal)
                }
            }
        }
    }
}

// 每日范文详情:收起时整卡唯一点击展开;展开后先全文→再拆解→6步带练在文末(无空白书写)。
// 官方卡全文区为整卡点开原文(DailyOriginalCard)。
@Composable
fun DailyEssayFullCard(store: Store, entries: List<EssayEntry>, openEntry: (EssayEntry) -> Unit) {
    var cards by remember { mutableStateOf<List<DailyCard>>(emptyList()) }
    var expanded by remember { mutableStateOf(store.dailyEssayOpen) }
    var text by remember { mutableStateOf("") }
    var checks by remember { mutableStateOf<List<Boolean>>(emptyList()) }
    var rubricText by remember { mutableStateOf<List<String>>(emptyList()) }
    var note by remember { mutableStateOf("") }
    val (days, dayKey) = remember { beijingDay() }
    var loadFailed by remember { mutableStateOf(false) }
    var attempt by remember { mutableIntStateOf(0) }
    LaunchedEffect(attempt) {
        try {
            cards = withContext(Dispatchers.Default) { parseDailyCards(store.fetchData("daily-essays-v1.json")) }
            loadFailed = cards.isEmpty()
            val st = store.dailyEssay.optJSONObject(dayKey)
            if (st != null) {
                text = st.optString("text")
                val ca = st.optJSONArray("checks")
                checks = if (ca == null) emptyList() else (0 until ca.length()).map { ca.optBoolean(it) }
                val ra = st.optJSONArray("rubric")
                rubricText = if (ra == null) emptyList() else (0 until ra.length()).map {
                    if (ra.isNull(it)) "" else ra.optDouble(it).toString().removeSuffix(".0") }
            }
            if (store.dailyEssayOpen) expanded = true
        } catch (e: Exception) { loadFailed = true }
    }
    val card = dailyEssayPick(cards, days)
    if (card == null) {
        // v137 离线失败整卡可点重试,不再整卡消失
        Column(Modifier.fillMaxWidth().cardSurface()
            .clickable(role = Role.Button) { if (loadFailed) attempt += 1 }
            .padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text("每日范文", fontWeight = FontWeight.Bold, fontSize = 16.sp)
            Text(if (loadFailed) "范文数据待联网缓存，联网打开一次后离线也能看。点这里重试 ›"
                 else "范文加载中…",
                fontSize = 13.sp, lineHeight = 19.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        return
    }
    val st = store.dailyEssay.optJSONObject(dayKey)
    fun collect(): JSONObject {
        val o = JSONObject()
        o.put("cardId", card.cardId)
        o.put("seen", st?.optLong("seen") ?: 0)
        o.put("imitated", st?.optLong("imitated") ?: 0)
        o.put("text", text)
        o.put("chars", text.count { !it.isWhitespace() })
        o.put("checks", JSONArray(checks))
        val ra = JSONArray(); rubricText.forEach { v ->
            val d = v.toDoubleOrNull(); if (d == null) ra.put(JSONObject.NULL) else ra.put(d) }
        o.put("rubric", ra)
        o.put("updatedAt", System.currentTimeMillis())
        return o
    }
    fun save(o: JSONObject) {
        val all = try { JSONObject(store.dailyEssay.toString()) } catch (e: Exception) { JSONObject() }
        all.put(dayKey, o); store.dailyEssay = all; store.saveDailyEssay()
    }
    Column(Modifier.fillMaxWidth().cardSurface()
        // 收起态整卡唯一点击;展开态不整卡点(防误触输入框/勾选),只点标题行收起
        .then(if (!expanded) Modifier.clickable(role = Role.Button) { expanded = true }
              else Modifier)
        .padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(Modifier.fillMaxWidth()
            .then(if (expanded) Modifier.clickable(role = Role.Button) { expanded = false }
                  else Modifier)
            .padding(vertical = 2.dp), verticalAlignment = Alignment.CenterVertically) {
            Text("每日范文 · $dayKey", fontWeight = FontWeight.Bold, fontSize = 16.sp,
                modifier = Modifier.weight(1f))
            Text(if (expanded) "收起 ⌃" else "点开看全文 ›", fontSize = 13.sp,
                fontWeight = FontWeight.Bold, color = Teal)
        }
        Text(card.title, fontWeight = FontWeight.SemiBold, fontSize = 15.sp)
        Text(card.source,
            fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        if (!expanded) {
            Text("中心句（立意）：" + card.thesis, fontSize = 13.sp, maxLines = 2,
                overflow = TextOverflow.Ellipsis)
        }
        if (expanded) {
            // ① 先全文(真题内嵌全文;官方整卡点开原文)
            if (card.kind == "official") DailyOriginalCard(card)
            else if (card.essayId.isNotEmpty()) {
                val entry = entries.firstOrNull { it.id == card.essayId }
                DailyFullText(store, card.essayId,
                    if (entry != null) ({ openEntry(entry) }) else null)
            }
            // ② 再拆解
            Text("拆解", fontWeight = FontWeight.Bold, color = Teal, fontSize = 15.sp,
                modifier = Modifier.padding(top = 6.dp))
            Text("题目：" + card.prompt, fontSize = 13.sp, lineHeight = 19.sp)
            Text("中心句（立意）：" + card.thesis, fontSize = 13.sp, lineHeight = 19.sp)
            card.subPoints.forEach { Text("做法条（分论点）：$it", fontSize = 13.sp, lineHeight = 19.sp) }
            card.scoringPoints.forEach { Text("得分句（采分点）：$it", fontSize = 13.sp, lineHeight = 19.sp) }
            Text("范文思路：" + card.modelIdea, fontSize = 13.sp, lineHeight = 19.sp)
            Text("规范词：" + card.normWords.joinToString(" · ") + " · 锚定" + card.materialAnchor,
                fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            // ③ v143 拆结构6步带练在文末:看拆→照点→填空→拼装→半仿→整仿
            FanwenCoachSteps(card, dayKey, text) { rightSentence ->
                text = rightSentence
                val o = collect()
                o.put("text", rightSentence)
                o.put("chars", rightSentence.count { !it.isWhitespace() })
                if (o.optLong("seen") == 0L) o.put("seen", System.currentTimeMillis())
                if (o.optLong("imitated") == 0L)
                    o.put("imitated", System.currentTimeMillis())
                save(o)
            }
            Text(card.note, fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        var histOpen by remember { mutableStateOf(false) }
        Text(if (histOpen) "最近7天回看 ⌃" else "最近7天回看 ⌄", fontSize = 13.sp,
            fontWeight = FontWeight.Bold, color = Teal,
            modifier = Modifier.clickable { histOpen = !histOpen }.padding(vertical = 10.dp))
        var histSel by remember { mutableStateOf(0) }
        if (histOpen) for (i in 1..7) {
            val (hd, hk) = beijingDay(-i)
            val hc = dailyEssayPick(cards, hd) ?: continue
            val hs = store.dailyEssay.optJSONObject(hk)
            Text("$hk · ${hc.title} ›",
                fontSize = 13.sp, color = Teal,
                modifier = Modifier.fillMaxWidth().clickable(role = Role.Button) {
                    histSel = if (histSel == i) 0 else i }.padding(vertical = 8.dp))
            if (histSel == i) Column(verticalArrangement = Arrangement.spacedBy(4.dp),
                modifier = Modifier.padding(start = 8.dp, bottom = 8.dp)) {
                Text(hc.title + "（" + hc.source + "）", fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                // 回看同样先全文后拆解;官方整卡点开原文
                if (hc.kind == "official") DailyOriginalCard(hc)
                else if (hc.essayId.isNotEmpty()) {
                    val hEntry = entries.firstOrNull { it.id == hc.essayId }
                    DailyFullText(store, hc.essayId,
                        if (hEntry != null) ({ openEntry(hEntry) }) else null)
                }
                Text("立意：" + hc.thesis, fontSize = 12.sp, lineHeight = 18.sp)
                hc.subPoints.forEach { Text("分论点：$it", fontSize = 12.sp, lineHeight = 18.sp) }
                hc.scoringPoints.forEach { Text("采分点：$it", fontSize = 12.sp, lineHeight = 18.sp) }
                Text("规范词：" + hc.normWords.joinToString(" · "), fontSize = 12.sp)
                Text(hc.note, fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

// v141 申论索引进程内缓存:切页回来不重解析3562条、不闪整页转圈
private var essayEntriesCache: List<EssayEntry>? = null
private data class EssayHeadData(val dueList: List<JSONObject>,
                                 val diag: EssayDiag, val led: EssayLedger)

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun EssayView(store: Store, openList: (String, List<EssayEntry>) -> Unit, openEntry: (EssayEntry) -> Unit = {}, openCoach: (Lesson, String?) -> Unit = { _, _ -> }, locked: Boolean = false, onGoLesson: () -> Unit = {}) {
    var entries by remember { mutableStateOf(essayEntriesCache ?: emptyList()) }
    var loading by remember { mutableStateOf(entries.isEmpty()) }
    var failed by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    fun load(force: Boolean = false) {
        if (entries.isNotEmpty() && !force) { loading = false; return }
        loading = true; failed = false
        scope.launch {
            try {
                // v141 拉取走IO、解析走Default,主线程只接结果;过期缓存先用旧的(fetchData内)
                val list = withContext(Dispatchers.Default) {
                    parseEssays(store.fetchData("essays-index.json", forceFresh = force))
                }
                if (list.isEmpty()) throw Exception("内容为空，请重试")
                entries = list; essayEntriesCache = list
            } catch (e: Exception) { if (entries.isEmpty()) failed = true }
            loading = false
        }
    }
    LaunchedEffect(Unit) { load() }

    var essayQuery by remember { mutableStateOf("") }
    // v141 分类计数/按id查题/筛选命中一次算好remember,重组与打字不全量扫3562条
    val catCounts = remember(entries) { entries.groupingBy { it.cat }.eachCount() }
    val entryById = remember(entries) { entries.associateBy { it.id } }
    val searchHits = remember(essayQuery, entries) {
        if (essayQuery.isBlank()) -1 else {
            val toks = essayQuery.split(Regex("\\s+")).filter { it.isNotEmpty() }
            entries.count { e -> toks.all { (e.title + e.type + e.cat).contains(it) } }
        }
    }
    // v141 首帧先出带练骨架,二稿/诊断/账本聚合延后一帧且只算一次(旧版首屏重组反复全量算)
    var headReady by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { delay(32); headReady = true }
    val head = remember(headReady, store.essayDue, store.aiGrades,
        store.teach5, store.essayWeak) {
        if (!headReady) null else EssayHeadData(
            essayDueEntries(store), essayDiagnosis(store), essayLedger(store))
    }
    val dueTodayCount = remember(head) {
        head?.dueList?.count { essayDayKey(it.optString("due")) <= essayDayKey(webDay()) } ?: 0
    }

    // v137 申论带练始终可见;真题库锁定(过关1节申论课开),不再整页锁死
    // v141 索引未到也先出带练骨架,真题区单独占位,不整页转圈卡死
    Column(Modifier.fillMaxSize()) {
        TopBar("申论")
        LazyColumn(Modifier.weight(1f).padding(horizontal = 16.dp),
                contentPadding = PaddingValues(top = 10.dp, bottom = 12.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)) {
                item {
                    // 申论一对一带练轻量首屏:今日带练/能力诊断/二稿召回三入口,题库范文退辅助
                    val l13 = remember { LESSONS.firstOrNull { it.id == "L13" } }
                    val dueList = head?.dueList ?: emptyList()
                    val diag = head?.diag
                    val led = head?.led
                    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                        .background(Teal.copy(alpha = 0.10f))
                        .border(1.dp, Teal.copy(alpha = 0.35f), RoundedCornerShape(16.dp))
                        .padding(horizontal = 14.dp, vertical = 12.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text("✍️ 申论一对一带练", fontWeight = FontWeight.Bold,
                            fontSize = 16.sp, color = Teal)
                        Text("先看老师怎么做，再照着点、拼句子，最后才自己写。不用一上来空白写。",
                            fontSize = 13.sp, lineHeight = 19.sp)
                        if (l13 != null) Button(onClick = { openCoach(l13, "essay") },
                            modifier = Modifier.fillMaxWidth().heightIn(min = 50.dp),
                            shape = RoundedCornerShape(14.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                            Text("开始带练：先看老师做，再拼句子", fontSize = 15.sp,
                                fontWeight = FontWeight.Bold)
                        }
                        Text(if (diag == null) "正在整理你的二稿和漏点…" else "现在卡在哪：${diag.text}", fontSize = 13.sp, lineHeight = 19.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                        if (head == null) {
                            Text("二稿召回整理中…", fontSize = 13.sp, lineHeight = 19.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant)
                        } else if (dueList.isEmpty()) {
                            Text("还没有要重写的稿子。先做上面的带练，拼好句子再写第一篇。",
                                fontSize = 13.sp, lineHeight = 19.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant)
                        } else {
                            Text(if (dueTodayCount == 0)
                                "二稿召回：暂无到期，下一篇 ${dueList.first().optString("due")} 到期（点行进该题）"
                                else "二稿召回（到期 $dueTodayCount · 全部 ${dueList.size}，点行直达该题写二稿）",
                                fontWeight = FontWeight.Bold, fontSize = 14.sp, color = Teal)
                            dueList.take(5).forEach { d ->
                                val eid = d.optString("id")
                                // D1:索引里找不到该题也按id构造入口(全文按id加载),行恒可点
                                val entry = entryById[eid]
                                    ?: if (eid.isNotEmpty()) EssayEntry(eid,
                                        d.optString("title"), "", "", 0, 0) else null
                                val weak = d.optJSONArray("weakTags")?.let { a ->
                                    (0 until a.length()).map { a.optString(it) }
                                } ?: emptyList()
                                val stateCn = when (d.optString("draftState")) {
                                    "written" -> "二稿已写待批改"
                                    "graded" -> "二稿已批改待复测"
                                    else -> "待写二稿"
                                }
                                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                                    .background(MaterialTheme.colorScheme.surface)
                                    .border(1.dp, MaterialTheme.colorScheme.outlineVariant, RoundedCornerShape(12.dp))
                                    .then(if (entry != null) Modifier.clickable(
                                        role = Role.Button) { openEntry(entry) } else Modifier)
                                    .padding(horizontal = 12.dp, vertical = 10.dp),
                                    verticalAlignment = Alignment.CenterVertically) {
                                    Column(Modifier.weight(1f),
                                        verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                        Text(d.optString("title").ifEmpty { entry?.title ?: eid },
                                            fontSize = 14.sp, fontWeight = FontWeight.SemiBold,
                                            maxLines = 1, overflow = TextOverflow.Ellipsis)
                                        Text("${d.optString("due")} 到期 · 第 ${d.optInt("step") + 1} 档 · $stateCn" +
                                            if (weak.isNotEmpty()) " · 弱项 ${weak.joinToString("、")}" else "",
                                            fontSize = 12.sp,
                                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                                            maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    }
                                    Text(when {
                                        entry == null -> "题未加载"
                                        essayDayKey(d.optString("due")) <=
                                            essayDayKey(webDay()) -> "写二稿 ›"
                                        else -> "查看 ›"
                                    },
                                        color = Teal, fontWeight = FontWeight.Bold, fontSize = 13.sp)
                                }
                            }
                        }
                        if (led != null && store.aiGrades.isNotEmpty()) {
                            Text("证据账本：命中 ${led.hit} · 部分 ${led.partial} · 漏 ${led.miss}" +
                                if (led.unknown > 0) " · 未核对 ${led.unknown}（异常，不算漏）" else "",
                                fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                            led.recentMiss.forEach { (eid, point, fix) ->
                                val entry = entryById[eid]
                                Text("✗ $point" + if (fix.isNotEmpty()) "｜补：$fix" else "",
                                    fontSize = 12.sp, lineHeight = 18.sp,
                                    color = MaterialTheme.colorScheme.error,
                                    modifier = Modifier.fillMaxWidth()
                                        .then(if (entry != null) Modifier.clickable(
                                            role = Role.Button) { openEntry(entry) } else Modifier)
                                        .padding(vertical = 2.dp))
                            }
                        }
                        Text("🎯申论目标60：每天约50分钟（审题找点15·书写20·查漏重写15），小题踩点优先。估算不保证。",
                            fontSize = 12.sp, lineHeight = 18.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
                if (locked) {
                    item {
                        LockedCard("申论真题还没开",
                            "先过关 1 节申论课（老师带你找动作句、删字、拼装），真题自动开，不用一上来空白写。上面的带练现在就能学。",
                            "去学当前必修课", onGoLesson)
                    }
                } else if (entries.isEmpty()) {
                    // v141 真题区骨架:带练已可点,这里单独加载/失败重试,不挡整页
                    item {
                        Column(Modifier.fillMaxWidth().cardSurface().padding(16.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            if (failed) {
                                Text("申论真题加载失败，首次需联网；上面的带练不受影响",
                                    fontSize = 13.sp, lineHeight = 19.sp,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant)
                                Button(onClick = { load(force = true) },
                                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) { Text("重试加载真题") }
                            } else {
                                CircularProgressIndicator(color = Teal)
                                Text("正在加载申论真题…先做上面的带练",
                                    fontSize = 13.sp,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                        }
                    }
                } else {
                item {
                    OutlinedTextField(essayQuery, { essayQuery = it }, Modifier.fillMaxWidth(),
                        placeholder = { Text("筛选：年份 / 地区 / 关键词，如 2025 河南") }, singleLine = true)
                    if (searchHits >= 0) {
                        Text("筛选结果 $searchHits 道（点类目进列表看）", fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.padding(vertical = 6.dp))
                    }
                }
                item { DailyEssayFullCard(store, entries, openEntry) }
                item {
                    Text("辅助区 · 真题分类（共 ${entries.size} 道）", fontWeight = FontWeight.Bold, fontSize = 16.sp,
                        modifier = Modifier.padding(top = 2.dp))
                }
                listOf(Triple("归纳概括","圈词分条",listOf("概括举措","概括综合","概括成效","概括问题","概括原因")),
Triple("综合分析","表态理由对策",listOf("词句理解","分析综合","原因分析","启示分析","看法评价","变化分析","关系分析")),
Triple("对策建议","问题对策对应",listOf("对策建议","提出对策")),
Triple("贯彻执行","文种写法（标题/称谓/正文/落款）",listOf("发言讲话","贯彻其他","宣传简报","汇报报告","书信类","方案计划","通知公告")),
Triple("文章写作","立意分论点",listOf("大作文","短评评论","评论短文"))).forEach { g ->
                    item {
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp),
                            modifier = Modifier.fillMaxWidth().cardSurface().padding(14.dp)) {
                            Text("${g.first} · ${g.second}", fontWeight = FontWeight.Bold, fontSize = 15.sp)
                            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp),
                                verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                g.third.forEach { cat ->
                                    val count = catCounts[cat] ?: 0
                                    if (count > 0) Text("$cat $count",
                                        fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Teal,
                                        modifier = Modifier.clip(RoundedCornerShape(99.dp))
                                            .background(Teal.copy(alpha = 0.10f))
                                            .clickable(role = Role.Button) {
                                                openList(cat, entries.filter { it.cat == cat }) }
                                            .padding(horizontal = 12.dp, vertical = 9.dp))
                                }
                            }
                        }
                    }
                }
                }
                item { Spacer(Modifier.height(8.dp)) }
        }
    }
}

@Composable
fun EssayListView(cat: String, entries: List<EssayEntry>, openEntry: (EssayEntry) -> Unit, onBack: () -> Unit, store: Store? = null) {
    var query by remember { mutableStateOf("") }
    // 多维筛选：空格分词，年份/地区/关键词都要命中标题/题型/分类
    val tokens = query.split(Regex("\\s+")).filter { it.isNotEmpty() }
    val shown = if (tokens.isEmpty()) entries else entries.filter { e ->
        val hay = e.title + " " + e.type + " " + e.cat
        tokens.all { hay.contains(it) }
    }
    Column(Modifier.fillMaxSize()) {
        TopBar(cat, onBack)
        OutlinedTextField(query, { query = it }, Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(top = 10.dp),
            placeholder = { Text("年份 / 地区 / 关键词，如 2025 河南") }, singleLine = true)
        Spacer(Modifier.height(12.dp))
        LazyColumn(Modifier.weight(1f).padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (shown.isEmpty()) item {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp),
                    modifier = Modifier.padding(vertical = 12.dp)) {
                    Text("没有符合筛选的题，换个年份/地区关键词试试",
                        fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Text("清空筛选看全部 ›", color = Teal, fontWeight = FontWeight.Bold,
                        fontSize = 14.sp,
                        modifier = Modifier.clickable(role = Role.Button) { query = "" }
                            .padding(vertical = 6.dp))
                }
            }
            item {
                Text("${shown.size} 道", fontSize = 12.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            items(shown) { e ->
                Column(Modifier.fillMaxWidth()
                    .clickable(role = Role.Button) { openEntry(e) }
                    .padding(horizontal = 4.dp, vertical = 7.dp),
                    verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(noBreakPercent(e.title), fontSize = 15.sp, lineHeight = 20.sp,
                        maxLines = 2, overflow = TextOverflow.Ellipsis)
                    Text("${e.type} · ${e.mins} 分钟 · ${e.max} 分",
                        fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    val dueE = store?.essayDueEntry(e.id)
                    val recE = store?.essayDraftRecs?.optJSONObject(e.id)
                    if (dueE != null || recE != null) {
                        Text(when {
                            dueE != null && essayDayKey(dueE.optString("due")) <= essayDayKey(webDay()) ->
                                "二稿到期 ${dueE.optString("due")} · 点进写二稿"
                            dueE != null -> "二稿 ${dueE.optString("due")} 到期"
                            recE?.optString("state") == "graded" -> "二稿已批改 ✓"
                            recE?.optString("state") == "written" -> "二稿已写待批改"
                            else -> "待写二稿"
                        }, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = Teal)
                    }
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant,
                        modifier = Modifier.padding(top = 5.dp))
                }
            }
            item { Spacer(Modifier.height(8.dp)) }
        }
    }
}

@Composable
fun MineView(store: Store, openWrongCats: () -> Unit, openFavs: () -> Unit, openLesson: (Lesson) -> Unit = {},
             sliceOn: Boolean = true, onSliceToggle: (Boolean) -> Unit = {}) {
    var showSettings by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize()) {
        TopBar("我的")
        LazyColumn(Modifier.weight(1f).padding(horizontal = 16.dp),
            contentPadding = PaddingValues(top = 10.dp, bottom = 12.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)) {
            item {
                Column(Modifier.fillMaxWidth().cardSurface().padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("学习概览", fontWeight = FontWeight.Bold, color = Teal)
                    Row(Modifier.fillMaxWidth()) {
                        MineStat("${store.doneDisplay} 题", "累计已做", Modifier.weight(1f))
                        MineStat(store.accuracyText(), "正确率", Modifier.weight(1f))
                        MineStat("${store.pendingReviewCount} 道", "待复测", Modifier.weight(1f))
                    }
                    Row(Modifier.fillMaxWidth()) {
                        MineStat("${store.wrongUniqueCount} 道", "错题本", Modifier.weight(1f))
                        MineStat("${store.reviewDue.size} 道", "今天到期", Modifier.weight(1f))
                        MineStat("${store.favs.size} 条", "收藏", Modifier.weight(1f))
                    }
                    Text(if (store.reviewDue.isEmpty()) "今天没有到期复测，继续当前微课一课即可。"
                         else "先清到期复测，再继续当前微课。",
                        fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            item {
                // v138 我的宫格:错题/收藏/数据/同步状态一屏看全,不堆说明
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        HomeToolCard("错题本", "${store.wrongUniqueCount} 道 · 待复测 ${store.pendingReviewCount}",
                            Modifier.weight(1f)) { openWrongCats() }
                        HomeToolCard("收藏与笔记", "${store.favs.size} 条",
                            Modifier.weight(1f)) { openFavs() }
                    }
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        val gatePassed = remember(store.roundPassed) {
                            mandatoryGatePassedCount(store) }
                        val todayLesson = remember(store.roundPassed, store.teach5) {
                            coachTodayLesson(store)?.first }
                        HomeToolCard("必修进度",
                            if (todayLesson != null) "已过关 $gatePassed/48 课 · 点开学下一课"
                            else "已过关 $gatePassed/48 课 · 必修学完去课程复练",
                            Modifier.weight(1f)) {
                            // v143 学完也有去处,不留空按钮:回看最后一课带练复练
                            val l = todayLesson ?: LESSONS.lastOrNull()
                            if (l != null) openLesson(l)
                        }
                        HomeToolCard("同步", store.syncStatus.ifEmpty { "未同步" },
                            Modifier.weight(1f)) { showSettings = true }
                    }
                }
            }
            item { TargetExportRow(store) }
            item {
                // v144 切片开关（双向）：关=行测/学习回旧页，其余页不变；立即生效不用重装。
                Row(Modifier.fillMaxWidth().cardSurface().padding(horizontal = 14.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text("新版界面（行测/学习切片）", fontWeight = FontWeight.Bold)
                        Text("申论、课程、我的和模考带练还是原来的页；关掉只把行测和学习换回旧页。",
                            fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Switch(checked = sliceOn, onCheckedChange = onSliceToggle)
                }
            }
            item {
                Column(Modifier.fillMaxWidth().cardSurface().padding(horizontal = 14.dp, vertical = 6.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(if (showSettings) "设置 / 关于 ▾" else "设置 / 关于 ▸",
                        fontWeight = FontWeight.Bold,
                        modifier = Modifier.clickable { showSettings = !showSettings }.padding(vertical = 10.dp))
                    if (showSettings) {
                    SettingsSection(store)
                    }
                    Spacer(Modifier.height(12.dp))
                }
            }
        }
    }
}

@Composable
fun MineStat(v: String, label: String, modifier: Modifier = Modifier) {
    Column(modifier) {
        Text(v, fontWeight = FontWeight.Bold, color = Teal, fontSize = 16.sp)
        Text(label, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}
@Composable
fun InfoRow(label: String, value: String) {
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
        .background(MaterialTheme.colorScheme.surfaceVariant).padding(14.dp)) {
        Text(label, modifier = Modifier.weight(1f))
        Text(value, fontWeight = FontWeight.SemiBold)
    }
}

// 错题本三级：1级「我的」入口 -> 2级分类 -> 3级错题列表 -> 题目详情
@Composable
fun WrongCategoryView(store: Store, openCat: (String) -> Unit, onBack: () -> Unit) {
    val ctx = LocalContext.current
    val isoWrongN = remember(store.wrong) { isoWrongTotal(ctx) } // v143 不每重组读prefs解析
    val cats = remember(store.wrong) {
        listOf("全部错题" to store.wrong.size) +
            store.wrong.groupBy { it.module }.entries.sortedBy { it.key }
                .map { it.key to it.value.size }
    }
    Column(Modifier.fillMaxSize()) {
        TopBar("错题本", onBack)
        LazyColumn(Modifier.weight(1f).padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (store.wrong.isEmpty() && isoWrongN == 0) {
                item {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp),
                        modifier = Modifier.padding(vertical = 12.dp)) {
                        Text("暂无错题，刷题答错自动进这里。",
                            fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Text("返回上一页去刷题练一组 ›", color = Teal,
                            fontWeight = FontWeight.Bold, fontSize = 14.sp,
                            modifier = Modifier.clip(RoundedCornerShape(99.dp))
                                .background(Teal.copy(alpha = 0.12f))
                                .clickable(role = Role.Button) { onBack() }
                                .padding(horizontal = 14.dp, vertical = 10.dp))
                    }
                }
            }
            if (store.wrong.isNotEmpty()) item {
                // v127 母题复盘+错题回看:系统自动挑高频模块,零录入;错因影子不展示
                val topCat = store.wrong.groupBy { it.module }
                    .entries.maxByOrNull { it.value.size }
                val topItem = store.wrong.maxByOrNull { it.wrongCount }
                Column(Modifier.fillMaxWidth().cardSurface().padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("本周母题复盘 · ${topCat?.key ?: ""}（${topCat?.value?.size ?: 0} 道）",
                        fontWeight = FontWeight.Bold, fontSize = 16.sp, color = Teal)
                    Text("思路3步：①圈问法与信号词 ②定位依据再选 ③排除与依据对不上的选项。先清到期复测（每次≤7道）再学新的。",
                        fontSize = 14.sp, lineHeight = 21.sp)
                    if (topItem != null) Text("错题回看：错 ${topItem.wrongCount} 次 · 我的选项 " +
                        (topItem.options.getOrNull(topItem.lastPicked) ?: "未记录") +
                        " · 正确项 " + (topItem.options.getOrNull(topItem.answer) ?: "点开看解析") +
                        " · 系统已排1/3/7/14复测",
                        fontSize = 14.sp, lineHeight = 21.sp)
                    Button(onClick = { openCat(topCat?.key ?: "全部错题") },
                        Modifier.fillMaxWidth().heightIn(min = 52.dp),
                        shape = RoundedCornerShape(14.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                        Text("做同类变式 ›", fontWeight = FontWeight.Bold, fontSize = 16.sp)
                    }
                }
            }
            // v128 题包题错题段:只存题号计数于本机,题面回题包取,不进明文同步
            if (isoWrongN > 0) item {
                Row(Modifier.fillMaxWidth().cardSurface(12.dp)
                    .clickable(role = Role.Button) { openCat("题包题错题") }
                    .padding(horizontal = 14.dp, vertical = 14.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text("题包题错题")
                        Text("答对复测后自动移出 · 题面只存本机", fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Text("$isoWrongN 道", fontWeight = FontWeight.SemiBold)
                    Text("  ›", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 18.sp)
                }
            }
            items(cats.filter { it.second > 0 }) { (cat, n) ->
                Row(Modifier.fillMaxWidth().cardSurface(12.dp)
                    .clickable(role = Role.Button) { openCat(cat) }
                    .padding(horizontal = 14.dp, vertical = 14.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Text(cat, modifier = Modifier.weight(1f))
                    Text("$n 道", fontWeight = FontWeight.SemiBold)
                    Text("  ›", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 18.sp)
                }
            }
            item { Spacer(Modifier.height(8.dp)) }
        }
    }
}

@Composable
fun WrongListView(cat: String, store: Store, openWrong: (WrongItem) -> Unit, onBack: () -> Unit) {
    val ctx = LocalContext.current
    var isoTick by remember { mutableIntStateOf(0) }
    // v128 题包题错题:按本地 qid 计数回题包取题面展示,删除只清本地计数
    // v147:题面 IO 加载(主线程只读缓存),加载完状态刷新
    var isoShown by remember(cat) {
        mutableStateOf<List<Pair<IsoQuestion, Int>>>(emptyList())
    }
    LaunchedEffect(cat, isoTick) {
        if (cat == "题包题错题") {
            isoShown = withContext(Dispatchers.IO) {
                val counts = isoWrongCounts(ctx)
                (store.isoPack()?.questions ?: emptyList())
                    .filter { it.qid in counts || it.legacyQid in counts }
                    .map { it to ((counts[it.qid] ?: 0) + (counts[it.legacyQid] ?: 0)).coerceAtLeast(1) }
            }
        }
    }
    val shown = if (cat == "全部错题") store.wrong else store.wrong.filter { it.module == cat }
    Column(Modifier.fillMaxSize()) {
        TopBar(cat, onBack)
        LazyColumn(Modifier.weight(1f).padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (shown.isEmpty() && isoShown.isEmpty()) {
                item {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp),
                        modifier = Modifier.padding(vertical = 12.dp)) {
                        Text(if (cat == "题包题错题" && isoWrongCounts(ctx).isNotEmpty())
                                "题包题错题还在，题包没加载好所以题面暂时看不了。联网回「学习」页等题包加载好再来。"
                             else "这一类暂无错题，继续保持。",
                            fontSize = 13.sp, lineHeight = 19.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Text("返回错题分类 ›", color = Teal, fontWeight = FontWeight.Bold,
                            fontSize = 14.sp,
                            modifier = Modifier.clip(RoundedCornerShape(99.dp))
                                .background(Teal.copy(alpha = 0.12f))
                                .clickable(role = Role.Button) { onBack() }
                                .padding(horizontal = 14.dp, vertical = 10.dp))
                    }
                }
            }
            items(isoShown) { (iq, n) ->
                Row(Modifier.fillMaxWidth().cardSurface(12.dp)
                    .padding(horizontal = 14.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                        Text(noBreakPercent(cleanIsoText(iq.stem)), fontSize = 15.sp,
                            lineHeight = 21.sp, maxLines = 2,
                            overflow = TextOverflow.Ellipsis)
                        Text("${isoLongModule(iq.module)} · 题包题 · 错 $n 次 · 去复测答对移出",
                            fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Text("删除", color = MaterialTheme.colorScheme.error, fontSize = 13.sp,
                        modifier = Modifier.clickable {
                            clearIsoWrong(ctx, iq.qid, iq.legacyQid); isoTick += 1
                        }.padding(8.dp))
                }
            }
            items(shown) { w ->
                Row(Modifier.fillMaxWidth().cardSurface(12.dp)
                    .clickable(role = Role.Button) { openWrong(w) }
                    .padding(horizontal = 14.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                        Text(noBreakPercent(cleanHtml(w.stem)), fontSize = 15.sp,
                            lineHeight = 21.sp, maxLines = 2,
                            overflow = TextOverflow.Ellipsis)
                        Text("${w.module} · 错 ${w.wrongCount} 次" +
                            (if (w.errTag.isNotEmpty()) " · ${errName(w.errTag)}" else " · 错因还没猜") +
                            (if (w.exp.isNotEmpty()) " · 有经验" else ""), fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Text("删除", color = MaterialTheme.colorScheme.error, fontSize = 13.sp,
                        modifier = Modifier.clickable { store.removeWrong(w) }.padding(8.dp))
                }
            }
            item { Spacer(Modifier.height(8.dp)) }
        }
    }
}

@Composable
fun WrongDetailView(item: WrongItem, store: Store, onBack: () -> Unit,
                    openQuiz: (String, String, Int, String) -> Unit = { _, _, _, _ -> },
                    openCoach: (Lesson) -> Unit = {}) {
    Column(Modifier.fillMaxSize()) {
        TopBar("错题", onBack)
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)) {
            if (item.material.isNotEmpty()) {
                Text("材料", fontWeight = FontWeight.Bold, color = Teal)
                RichText(item.material, 15, imgMaxHeightDp = 300)
            }
            EightOptTag(item.options.size)
            RichText(item.stem)
            item.options.forEachIndexed { i, opt ->
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                    .background(if (i == item.answer) correctColor().copy(alpha = 0.20f)
                                else MaterialTheme.colorScheme.surfaceVariant)
                    .padding(16.dp)) {
                    Text(optLetter(i), fontWeight = FontWeight.Bold,
                        modifier = Modifier.width(28.dp))
                    Box(Modifier.weight(1f)) { RichText(opt, imgMaxHeightDp = 120) }
                    if (i == item.answer) Text("✓", color = correctColor(),
                        fontWeight = FontWeight.Bold, fontSize = 18.sp)
                }
            }
            var curErr by remember(item.key) {
                mutableStateOf(store.wrong.firstOrNull { it.key == item.key }?.errTag?.ifEmpty { null })
            }
            // v115 错因系统判定:旧错题无错因时系统默认赋值,不再让用户自报
            LaunchedEffect(item.key) {
                if (curErr == null) {
                    val code = sysErrTag(item.module, -1)
                    curErr = code; store.tagErr(item.key, code)
                }
            }
            if (item.explain.isNotEmpty()) {
                Text("解析", fontWeight = FontWeight.Bold, color = Teal)
                RichText(stripExplainLetters(item.explain), 15)
            }
            curErr?.let { code -> SysErrNote(code) }
            if (item.kpId.isNotEmpty()) {
                Text("对应课：" + (LESSONS.firstOrNull {
                    kpIdForLesson(it.id) == item.kpId }?.let { "${it.id} ${it.title}" }
                    ?: item.module) + " · 错 ${item.wrongCount} 次", fontSize = 12.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            var expText by remember(item.key) {
                mutableStateOf(store.wrong.firstOrNull { it.key == item.key }?.exp ?: item.exp)
            }
            // v134 点选拼经验:信号+动作各点一个拼成一句,不空白写、不挡变式
            var expSignal by remember(item.key) { mutableStateOf("") }
            var expAction by remember(item.key) { mutableStateOf("") }
            Text("点选拼一句话经验（不用空白写）", fontWeight = FontWeight.Bold, fontSize = 14.sp)
            Text("先点信号：下次看到什么要警惕？例：看到「不能推出」先圈问法。",
                fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            val expSignals = listOf("看到问法/限定词", "看到材料原词对不上", "看到选项很像", "看到数字/时间")
            val expActions = listOf("先圈问法再逐个排除", "回材料找原句依据", "逐项对条件再选", "先定位再列式估算")
            // 选项真洗牌:按错题key种子稳定,正解概念不存在固定位
            shuffledIndices(item.key.hashCode().toLong(), expSignals.size).forEach { si ->
                val s = expSignals[si]
                Text((if (expSignal == s) "✓ " else "") + s, fontSize = 14.sp,
                    fontWeight = FontWeight.Bold,
                    color = if (expSignal == s) MaterialTheme.colorScheme.onPrimary else Teal,
                    modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                        .background(if (expSignal == s) Teal else Teal.copy(alpha = 0.10f))
                        .clickable(role = Role.Button) { expSignal = s }
                        .padding(horizontal = 12.dp, vertical = 10.dp))
            }
            Text("再点动作：下次先干什么？", fontSize = 13.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
            shuffledIndices(item.key.hashCode().toLong() + 7, expActions.size).forEach { ai ->
                val a = expActions[ai]
                Text((if (expAction == a) "✓ " else "") + a, fontSize = 14.sp,
                    fontWeight = FontWeight.Bold,
                    color = if (expAction == a) MaterialTheme.colorScheme.onPrimary else Teal,
                    modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                        .background(if (expAction == a) Teal else Teal.copy(alpha = 0.10f))
                        .clickable(role = Role.Button) { expAction = a }
                        .padding(horizontal = 12.dp, vertical = 10.dp))
            }
            if (expSignal.isNotEmpty() && expAction.isNotEmpty()) {
                val assembledExp = "下次$expSignal，$expAction，别凭感觉猜。"
                Text("拼好的经验：$assembledExp", fontSize = 14.sp, lineHeight = 20.sp,
                    fontWeight = FontWeight.SemiBold, color = Teal)
                Button(onClick = {
                    expText = assembledExp; store.saveExp(item.key, assembledExp)
                }, colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                    Text("保存这句经验")
                }
            } else if (expText.isNotBlank()) {
                Text("已保存经验：$expText", fontSize = 13.sp, lineHeight = 19.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            FavNoteBar(store, item.module,
                Question(item.qid, item.stem, item.options, item.answer,
                    item.explain, item.material, item.module, origKey = item.key), item.src)
            // 错因+变式：系统错因+点选拼经验，再做5道同类变式(排除原题,无提示验收,4/5达线)
            val head = item.module.substringBefore("/")
            val similarCat = if (head == "图形推理") "判断推理"
            else FENBI_CATS.firstOrNull {
                it.name == head || it.name.startsWith(head) || head.startsWith(it.name)
            }?.name
            val reviewItem = store.reviewQueue.firstOrNull { it.key == item.key }
            val variantRec = store.teach5Obj("variant", item.key)
            var variantMsg by remember(item.key) { mutableStateOf<String?>(null) }
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                .background(Teal.copy(alpha = 0.08f)).padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("系统猜测的错因（可能不准）+ 变式验收", fontWeight = FontWeight.Bold, color = Teal, fontSize = 15.sp)
                if (curErr != null) ErrActionRow(curErr!!, item.kpId,
                    onCoach = {
                        val lid = item.kpId.removePrefix("kp-l").uppercase()
                        LESSONS.firstOrNull { it.id == lid }?.let { openCoach(it) }
                    },
                    onSimilar = {
                        if (similarCat != null) openQuiz(similarCat, "练同类题 · $similarCat", 10, item.key)
                    })
                Text("系统猜测的错因（可能不准）：${curErr?.let { errName(it) } ?: "还没猜"} · " +
                    "经验：${if (expText.isNotBlank()) "已拼好" else "未拼（上面点选拼一句，也可直接做变式）"}",
                    fontSize = 13.sp, lineHeight = 19.sp)
                if (reviewItem != null) {
                    Text("复测：第 ${reviewItem.step + 1} 档 · ${reviewItem.next} 到期" +
                        (if (reviewItem.exp.isNotEmpty()) " · 经验已带入复测" else " · 经验未带入（保存经验后自动带入）"),
                        fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                if (variantRec?.optBoolean("done") == true) {
                    Text("上次变式：${variantRec.optInt("lastScore")}/${variantRec.optInt("lastTotal")}" +
                        (if (variantRec.optBoolean("pass")) " · 已达线 ✓" else " · 未达4/5，再练一组") +
                        "（共 ${variantRec.optInt("attempts")} 次）",
                        fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Teal)
                }
                variantMsg?.let { Text(it, fontSize = 13.sp, color = MaterialTheme.colorScheme.error) }
                if (similarCat != null) {
                    val vTitle = "变式验收 · $similarCat"
                    val vPaused = parseQuizSession(store.loadQuizSession(
                        quizSessionKey(similarCat, vTitle, 5, item.key)), store) != null
                    Button(onClick = {
                        when {
                            curErr == null -> variantMsg = "错因还没猜出来，稍等一下再点。"
                            else -> {
                                // v134 经验不挡变式:拼好了就存,没拼也直接做变式
                                variantMsg = null
                                if (expText.isNotBlank()) store.saveExp(item.key, expText)
                                openQuiz(similarCat, vTitle, 5, item.key)
                            }
                        }
                    }, Modifier.fillMaxWidth().heightIn(min = 52.dp), shape = RoundedCornerShape(16.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                        Text(if (vPaused) "续做变式验收（5 题）" else "做变式验收 5 题（排除原题）",
                            fontSize = 16.sp)
                    }
                    Text("无提示、无解析，4/5 达线；可暂停，回来续答。变式还错说明错因没真改掉。",
                        fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                } else {
                    Text("这类题暂无对口分类，先点选拼好经验，等 1/3/7/14 复测。",
                        fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            Spacer(Modifier.height(12.dp))
        }
    }
}

// ================= 微课讲解(回看) + 随堂测 =================
val ADV_LESSONS = setOf("L6", "L8", "L10", "L14", "L15", "L16", "L17", "L18", "L19", "L21", "L22")
fun lessonPassLine(lesson: Lesson, total: Int): Int =
    kotlin.math.ceil(total * if (lesson.id in ADV_LESSONS) 0.8 else 0.7).toInt()

// 微课按编号自然序 L1..L66;v134 主线只走必修48,选修18不挡主线与解锁
fun lessonNum(id: String): Int = id.removePrefix("L").toIntOrNull() ?: Int.MAX_VALUE
// v140: 课表排序/分组只算一次缓存,重组与判定不再反复排序过滤
val LESSON_SEQUENCE: List<Lesson> by lazy { LESSONS.sortedBy { lessonNum(it.id) } }
val MANDATORY_SEQUENCE: List<Lesson> by lazy {
    LESSON_SEQUENCE.filter { !isElectiveLesson(it.id) } }
val ELECTIVE_SEQUENCE: List<Lesson> by lazy {
    LESSON_SEQUENCE.filter { isElectiveLesson(it.id) } }
val LESSON_ID_RE = Regex("L([1-9]|[1-5][0-9]|6[0-6])")
fun lessonSequence(): List<Lesson> = LESSON_SEQUENCE
fun mandatorySequence(): List<Lesson> = MANDATORY_SEQUENCE
fun electiveSequence(): List<Lesson> = ELECTIVE_SEQUENCE
fun nextUnpassedLesson(passed: Set<String>): Lesson? =
    mandatorySequence().firstOrNull { it.id !in passed }
fun prevLessonInSequence(lesson: Lesson): Lesson? {
    val seq = mandatorySequence()
    val i = seq.indexOfFirst { it.id == lesson.id }
    return if (i > 0) seq[i - 1] else null
}
val ZERO_STEPS = listOf("只看老师做一遍", "照着老师的方法点一题",
    "记住一句话方法", "换一道自己点", "自己做完再看结果")
// v147 课程/练习全开放;申论/模考/毕业考锁保留(阈值只数必修,选修不计):
// 练习=必修过关>=1;申论真题=申论课过关或已有草稿/批改(独立锁);
// 模考=必修过关>=6或已有模考记录/进度。刷题数不再绕教学(v137已做20/200绕锁已删)。
// 毕业考只认必修48全过,模考/整卷记录不能绕(与网页/iOS同规格)
fun passedLessonIds(store: Store): Set<String> =
    (store.roundPassed + store.lessonPassed)
        .filter { it.matches(LESSON_ID_RE) }.toSet()
// v135 阈值只数必修:选修过关不算练习/模考解锁(选修任意学、不挡也不凑数)
fun passedCountForUnlock(store: Store): Int =
    passedLessonIds(store).count { !isElectiveLesson(it) }
fun lessonGatePassed(store: Store, lesson: Lesson): Boolean =
    // v148:申论自查放行(released)不算过关,只认roundPassed/lessonPassed
    // (申论课过关走带练后随堂测达线计数,自查完成不再冒充)。
    lesson.id.matches(LESSON_ID_RE) &&
        (lesson.id in store.roundPassed || lesson.id in store.lessonPassed)
// v148:申论/未掌握放行(主线可往下走,不进过关计数)
fun lessonReleased(store: Store, lesson: Lesson): Boolean =
    coachObj(store, lesson.id)?.let { o ->
        o.optBoolean("released") || o.optBoolean("exitSelfChecked") ||
            o.optBoolean("exitUnmastered")
    } == true
fun mandatoryGatePassedCount(store: Store): Int =
    mandatorySequence().count { lessonGatePassed(store, it) }
// v147 用户定:课程与课程内刷题全部开放,不再设练习锁(申论/模考/毕业考锁保留)
fun practiceUnlocked(ctx: Context, store: Store): Boolean = true
fun essayUnlocked(ctx: Context, store: Store): Boolean =
        LESSONS.any { it.mod == "申论" && (lessonGatePassed(store, it) || lessonReleased(store, it)) } ||
        store.essayDrafts.values.any { it.isNotBlank() } ||
        store.aiGrades.isNotEmpty() || store.essayDraftRecs.length() > 0
fun mockUnlocked(store: Store): Boolean =
    passedCountForUnlock(store) >= 6 || store.mockHistory.isNotEmpty() ||
        store.mockProgressJson != null
// v137 整卷毕业考只认必修48全过关,删 mock 记录绕过(同网页/iOS)
fun graduationUnlocked(store: Store): Boolean =
    mandatoryGatePassedCount(store) >= 48
fun lessonDoneForUnlock(store: Store, lesson: Lesson): Boolean =
    lessonGatePassed(store, lesson) ||
        coachObj(store, lesson.id)?.optBoolean("done") == true
fun lessonInProgress(store: Store, lesson: Lesson): Boolean {
    val o = coachObj(store, lesson.id)
    return o != null && (o.optInt("step") > 0 || o.has("demoPick") ||
        (o.optJSONObject("answered")?.length() ?: 0) > 0)
}
fun lessonUnlocked(store: Store, lesson: Lesson, ctx: Context? = null): Boolean =
    true // v145/v147 用户定:全部课程直接可进可学,不上锁
fun lessonLockMessage(store: Store, lesson: Lesson): String =
    "课程已全部开放，直接点进去学。" // v147 锁已取消,此文案仅兜底不再展示
// 常识每周周卡:按周轮换一门常识选修,次级入口约5分钟,无打卡
fun commonsWeeklyLesson(): Lesson? {
    val pool = COMMONS_WEEKLY_LESSONS.mapNotNull { id ->
        LESSONS.firstOrNull { it.id == id } }
    if (pool.isEmpty()) return null
    val week = (System.currentTimeMillis() / (7L * 86400000L)).toInt()
    return pool[((week % pool.size) + pool.size) % pool.size]
}
// v134 出口复测状态:teach5.exitReview[课id]={step:0/1/2对应1/3/7天,due:日期,lastOk}
fun exitReviewDueLessons(store: Store): List<Lesson> {
    val sec = store.teach5.optJSONObject("exitReview") ?: return emptyList()
    return sec.keys().asSequence().mapNotNull { id ->
        val o = sec.optJSONObject(id) ?: return@mapNotNull null
        if (o.optBoolean("done")) return@mapNotNull null
        val due = o.optString("due")
        fun dayNum(s: String): Int {
            val a = s.split("-").mapNotNull { it.toIntOrNull() }
            return if (a.size == 3) a[0] * 10000 + a[1] * 100 + a[2] else Int.MAX_VALUE
        }
        if (due.isEmpty() || dayNum(due) > dayNum(webDay())) return@mapNotNull null
        LESSONS.firstOrNull { it.id == id }
    }.toList()
}
fun scheduleExitReview(store: Store, lessonId: String) {
    val cur = store.teach5Obj("exitReview", lessonId)
    if (cur != null && !cur.optBoolean("done")) return // 已在复测队列不重置档位
    val o = JSONObject().put("step", 0).put("due", addDaysStr(1)).put("done", false)
    store.putTeach5("exitReview", lessonId, o)
}
// v135 mastery 与 exit_passed 分字段:延迟复测(1/3/7)全过才 mastered
fun setLessonMastery(store: Store, lessonId: String, mastery: String) {
    val o = store.teach5Obj("coach", lessonId)?.let {
        try { JSONObject(it.toString()) } catch (e: Exception) { JSONObject() }
    } ?: return
    o.put("mastery", mastery)
    if (!o.has("exit_passed")) o.put("exit_passed", o.optBoolean("exitPass"))
    store.putTeach5("coach", lessonId, o)
}
fun advanceExitReview(store: Store, lessonId: String, ok: Boolean, fresh: Boolean = true) {
    val cur = store.teach5Obj("exitReview", lessonId)
    val step = cur?.optInt("step") ?: 0
    val o = when {
        !ok -> JSONObject().put("step", 0).put("due", addDaysStr(1)).put("done", false)
        // 回看题答对不算独立:不升档、不算掌握,明天抽新题再测
        !fresh -> JSONObject().put("step", step).put("due", addDaysStr(1)).put("done", false)
        step >= 2 -> JSONObject().put("step", 3).put("due", "").put("done", true)
        else -> JSONObject().put("step", step + 1)
            .put("due", addDaysStr(if (step == 0) 3 else 7)).put("done", false)
    }
    o.put("lastOk", ok)
    store.putTeach5("exitReview", lessonId, o)
    when {
        o.optBoolean("done") -> setLessonMastery(store, lessonId, "mastered")
        !ok -> setLessonMastery(store, lessonId,
            if (store.teach5Obj("coach", lessonId)?.optBoolean("exit_passed") == true)
                "pending" else "unmastered")
        else -> setLessonMastery(store, lessonId, "pending")
    }
}
@Composable
fun LockedCard(title: String, desc: String, buttonText: String, onClick: () -> Unit) {
    Column(Modifier.fillMaxWidth().cardSurface().padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("🔒 $title", fontWeight = FontWeight.Bold, fontSize = 17.sp, color = Teal)
        Text(desc, fontSize = 14.sp, lineHeight = 21.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant)
        Button(onClick = onClick, Modifier.fillMaxWidth().heightIn(min = 52.dp),
            shape = RoundedCornerShape(14.dp),
            colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
            Text(buttonText, fontWeight = FontWeight.Bold, fontSize = 16.sp)
        }
    }
}

fun parseLessons(): List<Lesson> {
    fun qOf(o: JSONObject?, mod: String, d: String = ""): Question? {
        if (o == null) return null
        val optsArr = o.optJSONArray("o") ?: return null
        val opts = (0 until optsArr.length()).map { optsArr.optString(it) }
        return Question(0, o.optString("s"), opts, o.optInt("a", -1), o.optString("w"),
            o.optString("d").ifEmpty { d }, mod)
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
            (0 until quizArr.length()).mapNotNull {
                qOf(quizArr.optJSONObject(it), mod, o.optString("data"))
            },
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
    kpId: String = "",
    sessionKey: String = "",
    // 复测答后回显（如上次错因/经验）：只在答后且自选错因后显示，答前不预告
    afterAnswerNote: (Int) -> String? = { null },
    onBack: () -> Unit
) {
    val groupKey = title + questions.map { it.s }.hashCode()
    val sessKey = sessionKey.ifEmpty { "instant-" + groupKey }
    // v134 即时测/随堂测/复测/时政真洗牌(含题包题):同会话种子稳定,续答顺序不变
    val qs = remember(sessKey, groupKey) {
        questions.mapIndexed { i, q ->
            coachVariant(q, sessKey.hashCode().toLong() * 31 + i * 1000003L) }
    }
    // 会话文件恢复(非rememberSaveable):idx/score/picks 一起恢复,已答题禁用重选防重复计分;
    // 完成时清会话,同组重进不会停在完成页。题目不一致的旧会话丢弃。
    val isoTick = store.isoPackReadyTick // v147 题包后台解析完再恢复会话
    val restored = remember(sessKey, isoTick) {
        parseQuizSession(store.loadQuizSession(sessKey), store)?.takeIf { r ->
            r.questions.size == qs.size &&
                r.questions.indices.all { qKeyOf(r.questions[it]) == qKeyOf(qs[it]) }
        }
    }
    var idx by remember(sessKey, restored?.idx) { mutableIntStateOf(restored?.idx ?: 0) }
    var picked by remember(sessKey, restored?.idx) {
        mutableStateOf(restored?.picks?.getOrNull(restored.idx)?.takeIf { it >= 0 })
    }
    var score by remember(sessKey, restored?.score) { mutableIntStateOf(restored?.score ?: 0) }
    var finished by remember(sessKey) { mutableStateOf(false) }
    var startAt by remember(sessKey) { mutableLongStateOf(System.currentTimeMillis()) }
    var lastSecs by remember(sessKey) { mutableIntStateOf(0) }
    var hintTier by remember(sessKey) { mutableStateOf(mapOf<Int, Int>()) }
    val picks = remember(sessKey, restored?.picks) {
        mutableStateListOf<Int>().apply {
            if (restored != null) addAll(restored.picks)
            else repeat(qs.size) { add(-1) }
        }
    }
    fun saveSession() {
        if (qs.isNotEmpty() && !finished) {
            val idxSnap = idx; val scoreSnap = score; val picksSnap = picks.toList()
            store.saveQuizSessionBuilt(sessKey) {
                quizSessionJson(qs, idxSnap, scoreSnap, picksSnap, emptyList())
            }
        }
    }
    val scrollState = rememberScrollState()
    LaunchedEffect(idx) { scrollState.scrollTo(0) }
    Column(Modifier.fillMaxSize()) {
        TopBar(title, onBack)
        Column(Modifier.weight(1f).verticalScroll(scrollState).padding(horizontal = 16.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            when {
                qs.isEmpty() -> Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text("这里暂时没有题目。先去刷题积累错题/收藏，答错会自动进来。",
                        fontSize = 15.sp, lineHeight = 23.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Button(onClick = onBack, Modifier.fillMaxWidth().heightIn(min = 52.dp),
                        shape = RoundedCornerShape(16.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                        Text("返回去刷题", fontSize = 16.sp)
                    }
                }
                finished -> Column(Modifier.fillMaxWidth().padding(top = 24.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text(finishTitle(score, qs.size), fontSize = 22.sp,
                        fontWeight = FontWeight.Bold)
                    Text("$score / ${qs.size}", fontSize = 36.sp,
                        fontWeight = FontWeight.Bold, color = Teal)
                    Button(onClick = onBack, Modifier.fillMaxWidth().heightIn(min = 52.dp),
                        shape = RoundedCornerShape(16.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                        Text("返回", fontSize = 16.sp)
                    }
                }
                idx < qs.size -> {
                    val q = qs[idx]
                    val reveal = picked != null // v115 答后直接给解析+系统错因
                    Row(Modifier.fillMaxWidth()) {
                        Text("${idx + 1}/${qs.size}", fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.weight(1f))
                        Text("已对 $score", fontSize = 12.sp, color = Teal)
                        Text(" 暂停续学", fontSize = 12.sp, color = Teal, fontWeight = FontWeight.Bold,
                            modifier = Modifier.clickable(role = Role.Button) { saveSession(); onBack() }.padding(horizontal = 6.dp, vertical = 10.dp))
                    }
                    AppProgress((idx + if (picked == null) 0 else 1).toFloat() /
                        qs.size.coerceAtLeast(1), Modifier.fillMaxWidth())
                    if (q.d.isNotEmpty()) {
                        Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                            .background(MaterialTheme.colorScheme.surfaceVariant).padding(horizontal = 14.dp, vertical = 12.dp),
                            verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text("材料", fontWeight = FontWeight.Bold, color = Teal)
                            RichText(q.d, 15, imgMaxHeightDp = 300)
                        }
                    }
                    EightOptTag(q.o.size)
                    if (q.isoQid.isNotEmpty()) Text(
                        "题包题 · 第三方参考",
                        fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Teal)
                    Column(Modifier.fillMaxWidth().cardSurface().padding(14.dp)) { RichText(q.s) }
                    q.o.forEachIndexed { i, opt ->
                        val p = picked
                        val bg = when {
                            p == null -> MaterialTheme.colorScheme.surfaceVariant
                            reveal && i == q.a -> correctColor().copy(alpha = 0.20f)
                            i == p -> MaterialTheme.colorScheme.error.copy(alpha = 0.20f)
                            else -> MaterialTheme.colorScheme.surfaceVariant
                        }
                        Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
                            .background(bg)
                            .border(1.dp, MaterialTheme.colorScheme.outlineVariant, RoundedCornerShape(14.dp))
                            .clickable(enabled = p == null, role = Role.Button) { // v112 主刷题选项按压水波纹即时反馈(v143:旧版indication=null点了像没反应)
                                if (picked != null) return@clickable
                                picked = i
                                val ok = i == q.a
                                if (ok && !isIsolatedQ(q.id)) score += 1
                                if (idx in picks.indices) picks[idx] = i
                                lastSecs = maxOf(1,
                                    ((System.currentTimeMillis() - startAt) / 1000).toInt())
                                if (recordMain) {
                                    store.record(moduleOf(q), q, ok, i, src,
                                        secs = lastSecs, kpId = kpId.ifEmpty { q.kpId },
                                        confidence = if ((hintTier[idx] ?: 0) >= 2) "guess" else sysConfidenceCode(ok, lastSecs), // v130 用满提示不算独立
                                        seenAnswer = q.seenAnswer, fallback = q.fallback,
                                        stage = if (title.contains("复测")) "review" else "quiz")
                                    if (!ok && q.isoQid.isEmpty() && !isIsolatedQ(q.id))
                                        store.tagErr(qKeyOf(q), sysErrTag(moduleOf(q), lastSecs))
                                }
                                store.markSeenAnswer(q)
                                onAnswer(idx, q, ok)
                                saveSession()
                            }.padding(16.dp)) {
                            Text(optLetter(i),
                                fontWeight = FontWeight.Bold, modifier = Modifier.width(28.dp))
                            Box(Modifier.weight(1f)) { RichText(opt, imgMaxHeightDp = 120) }
                            if (p != null) {
                                if (reveal && i == q.a) Text("✓", color = correctColor(),
                                    fontWeight = FontWeight.Bold, fontSize = 18.sp)
                                else if (i == p && p != q.a) Text("✕", color = MaterialTheme.colorScheme.error,
                                    fontWeight = FontWeight.Bold, fontSize = 18.sp)
                            }
                        }
                    }
                    if (picked == null) {
                        val tier = hintTier[idx] ?: 0
                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            (0 until minOf(tier, 3)).forEach { i ->
                                Text("提示${i + 1}：${t130Hints(moduleOf(q))[i]}", fontSize = 13.sp)
                            }
                            if (tier < 3) Text("卡住了，给个提示（第${tier + 1}档/共3档）",
                                color = Teal, fontWeight = FontWeight.Bold,
                                modifier = Modifier.clickable { hintTier = hintTier + (idx to tier + 1) }
                                    .padding(vertical = 6.dp))
                            else Text("三档提示用完了。先选一个最像的，答后看解析。",
                                fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                    if (picked != null) {
                        if (picked != q.a && recordMain) {
                            Text("选错了 ✗ 看解析错在哪一步", fontWeight = FontWeight.Bold,
                                color = MaterialTheme.colorScheme.error)
                            SysErrNote(sysErrTag(moduleOf(q), lastSecs))
                        }
                        // 复测上次错因：答前不预告，答后才对照显示
                        if (reveal) afterAnswerNote(idx)?.let { note ->
                            Text(note, fontSize = 13.sp, lineHeight = 19.sp, color = Teal,
                                modifier = Modifier.fillMaxWidth()
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(Teal.copy(alpha = 0.10f)).padding(12.dp))
                        }
                        if (picked == q.a && lastSecs > timeLimitSecs(moduleOf(q))) {
                            Text("⚠ 答对但超时（${lastSecs}秒），答对但太慢，还不算真会：已排进 1/3/7/14 天复测，不算错题。",
                                color = MaterialTheme.colorScheme.error, fontSize = 14.sp,
                                modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                                    .background(MaterialTheme.colorScheme.error.copy(alpha = 0.10f))
                                    .padding(14.dp))
                        }
                        if (q.w.isNotEmpty() && reveal) {
                            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                                .background(MaterialTheme.colorScheme.surfaceVariant).padding(horizontal = 14.dp, vertical = 12.dp),
                                verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                Text("解析", fontWeight = FontWeight.Bold, color = Teal)
                                RichText(stripExplainLetters(q.w), 15)
                            }
                        }
                        if (recordMain && q.isoQid.isEmpty()) FavNoteBar(store, moduleOf(q), q, src)
                        Button(onClick = {
                            if (picked == null || finished) return@Button
                            picked = null; lastSecs = 0
                            startAt = System.currentTimeMillis()
                            if (idx + 1 >= qs.size) {
                                finished = true; onFinish(score, qs.size)
                                store.clearQuizSession(sessKey)
                            } else { idx += 1; saveSession() }
                        }, Modifier.fillMaxWidth().heightIn(min = 52.dp),
                            shape = RoundedCornerShape(16.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                            Text(if (idx + 1 >= qs.size) "看结果" else "下一题", fontSize = 16.sp)
                        }
                    }
                }
            }
            Spacer(Modifier.height(12.dp))
        }
    }
}

@Composable
fun LessonListView(store: Store, openLesson: (Lesson) -> Unit, onBack: () -> Unit) {
    val passedCount = mandatoryGatePassedCount(store)
    val nextLesson = nextUnpassedLesson(store.roundPassed)
    val ctx = LocalContext.current
    var lockMsg by remember { mutableStateOf("") }
    Column(Modifier.fillMaxSize()) {
        TopBar("微课（必修48 · 选修18）", onBack)
        LazyColumn(Modifier.weight(1f).padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            item {
                Column(Modifier.fillMaxWidth().cardSurface().padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("第 ${store.lessonRound} 轮 · 必修 $passedCount/48 · 学会进度 ${store.roundMastery}%（选修任意学）",
                        fontWeight = FontWeight.Bold, fontSize = 16.sp, color = Teal)
                    AppProgress(passedCount.toFloat() / 48f, Modifier.fillMaxWidth())
                    Text("课程已全部开放：必修选修任意点、任意学，建议按顺序学更顺。点课直接进一对一带练。",
                        fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    if (nextLesson != null) {
                        Button(onClick = { openLesson(nextLesson) },
                            Modifier.fillMaxWidth().heightIn(min = 48.dp),
                            shape = RoundedCornerShape(12.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                            Text("继续：${nextLesson.id} ${nextLesson.title}（约${nextLesson.mins}分钟）",
                                fontWeight = FontWeight.Bold, fontSize = 14.sp)
                        }
                    } else if (LESSONS.isNotEmpty()) {
                        Text("必修 48 课全部过关，先攻需要加强的课和错题，再开新一轮。选修任意学。",
                            fontWeight = FontWeight.Bold, fontSize = 14.sp, color = Teal)
                    }
                    if (store.roundComplete) {
                        Button(onClick = { store.startNewRound() },
                            modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp),
                            shape = RoundedCornerShape(16.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                            Text("一键开新一轮（第 ${store.lessonRound + 1} 轮）", fontSize = 16.sp)
                        }
                    }
                }
            }
            if (LESSONS.isEmpty()) {
                item { Text("课程数据加载失败，请更新到最新版。", color = MaterialTheme.colorScheme.error) }
            }
            if (lockMsg.isNotEmpty()) {
                item {
                    Text(lockMsg, fontSize = 13.sp, lineHeight = 19.sp,
                        fontWeight = FontWeight.SemiBold, color = Teal,
                        modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                            .background(Teal.copy(alpha = 0.10f)).padding(12.dp))
                }
            }
            item { Text("必修 48 课", fontWeight = FontWeight.Bold, fontSize = 16.sp, color = Teal) }
            items(mandatorySequence(), key = { it.id }) { l ->
                val passed = l.id in store.roundPassed
                val everPassed = l.id in store.lessonPassed
                val best = store.roundBest[l.id]
                val unlockedL = lessonUnlocked(store, l, ctx)
                Row(Modifier.fillMaxWidth().cardSurface(12.dp)
                    .clickable(role = Role.Button) {
                        if (unlockedL) { lockMsg = ""; openLesson(l) }
                        else lockMsg = lessonLockMessage(store, l)
                    }
                    .padding(horizontal = 14.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Text(l.id, fontWeight = FontWeight.Bold, color = Teal,
                        modifier = Modifier.width(40.dp))
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(l.title, fontSize = 15.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text("${l.mod} · ${l.mins} 分钟 · " +
                            (if (l.id in ADV_LESSONS) "进阶" else "基础") +
                            (if (best != null) " · 最高 ${best.first}/${best.second}" else "") +
                            (if (!passed && everPassed) " · 历史已过关" else "") +
                            (if (nextLesson?.id == l.id) " · 下一课" else ""),
                            fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    Text(when {
                        passed -> "已过关 ✓"
                        !unlockedL -> "›"
                        everPassed -> "重学 ›"
                        else -> "›"
                    },
                        color = if (passed) Teal else MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = if (passed || everPassed) 13.sp else 20.sp)
                }
            }
            item { Text("选修 18 课（任意学）", fontWeight = FontWeight.Bold, fontSize = 16.sp, color = Teal) }
            items(electiveSequence(), key = { "ele-" + it.id }) { l ->
                val passed = l.id in store.roundPassed
                val unlockedL = lessonUnlocked(store, l, ctx)
                Row(Modifier.fillMaxWidth().cardSurface(12.dp)
                    .clickable(role = Role.Button) {
                        if (unlockedL) { lockMsg = ""; openLesson(l) }
                        else lockMsg = lessonLockMessage(store, l)
                    }
                    .padding(horizontal = 14.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Text(l.id, fontWeight = FontWeight.Bold, color = Teal,
                        modifier = Modifier.width(40.dp))
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(l.title, fontSize = 15.sp, maxLines = 1,
                            overflow = TextOverflow.Ellipsis)
                        Text("${l.mod} · 选修 · ${l.mins} 分钟", fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    Text(when {
                        passed -> "选修 · 已过关 ✓"
                        !unlockedL -> "选修 ›"
                        else -> "选修 ›"
                    }, color = if (passed) Teal
                        else MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 13.sp)
                }
            }
        }
    }
}

@Composable
fun LessonExample(q0: Question, label: String, demoOnly: Boolean = false) {
    // v134 示范先行+真洗牌:只看老师做直接展开;照着做先选再看,选项位置不固定
    val q = remember(q0.s, label) {
        coachVariant(q0, (q0.s + label).hashCode().toLong()) }
    var picked by rememberSaveable(q.s, demoOnly) { mutableIntStateOf(if (demoOnly) -1 else -2) }
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
        .background(MaterialTheme.colorScheme.surfaceVariant).padding(horizontal = 14.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(label, fontWeight = FontWeight.Bold, color = Teal)
        EightOptTag(q.o.size)
        RichText(q.s, 15)
        if (demoOnly) Text("只看老师做：答案和为什么都写出来了，看完再照着做下一题。",
            fontSize = 12.sp, fontWeight = FontWeight.Bold, color = Teal)
        else if (picked == -2) Text("照刚才的做法，自己选一个，再看解析 👇",
            fontSize = 12.sp, fontWeight = FontWeight.Bold, color = Teal)
        q.o.forEachIndexed { i, opt ->
            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(8.dp))
                .background(when {
                    picked != -2 && i == q.a -> correctColor().copy(alpha = 0.15f)
                    picked == i -> MaterialTheme.colorScheme.error.copy(alpha = 0.12f)
                    else -> Color.Transparent
                })
                .clickable(enabled = !demoOnly) { if (picked == -2) picked = i }.padding(8.dp)) {
                Text(optLetter(i), fontWeight = FontWeight.Bold,
                    color = when {
                        picked != -2 && i == q.a -> correctColor()
                        picked == i -> MaterialTheme.colorScheme.error
                        else -> MaterialTheme.colorScheme.onSurface
                    },
                    modifier = Modifier.width(26.dp))
                Box(Modifier.weight(1f)) { RichText(opt, 15, imgMaxHeightDp = 120) }
                if (picked != -2 && i == q.a) Text("✓", color = correctColor(), fontWeight = FontWeight.Bold)
                else if (picked == i) Text("✗", color = MaterialTheme.colorScheme.error, fontWeight = FontWeight.Bold)
            }
        }
        if (picked != -2) {
            Text(when {
                picked < 0 -> "答案就是上面标对的那一项"
                picked == q.a -> "选对了 ✓ 方法对上了"
                else -> "选错了 ✗ 看解析错在哪一步"
            }, fontWeight = FontWeight.Bold,
                color = if (picked == q.a) correctColor() else Teal)
            if (q.w.isNotEmpty()) RichText(stripExplainLetters(q.w), 14)
            if (!demoOnly) Text("再想一次（重做例题）", color = Teal, fontWeight = FontWeight.Bold,
                modifier = Modifier.clickable { picked = -2 }.padding(vertical = 10.dp))
        } else {
            Text("实在不会，直接看解析", color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.clickable { picked = -1 }.padding(vertical = 10.dp))
        }
    }
}

// 教学动作条/三档提示/随机/单调度(v134 无选招前置)
@Composable
fun T130Bar(action: String, example: String, term: String) {
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
        .background(Teal.copy(alpha = 0.10f)).padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text("这步要干嘛：$action", fontWeight = FontWeight.Bold, fontSize = 15.sp)
        Text("比如：$example", fontSize = 13.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant)
        Text(term, fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}
fun t130Hints(module: String): List<String> = when (module) {
    "资料分析" -> listOf("先定时间、指标，再定位材料找数", "第一步：写公式，只代需要的数", "方向：先看选项差距定精度，能估不精算")
    "数量关系" -> listOf("先写等量关系，统一单位", "第一步：设未知数或代入选项试", "方向：选项差距大可估算，差距小再精算")
    "判断推理" -> listOf("先标条件和结论，圈限定词", "第一步：逐项代入条件，冲突先排", "方向：翻译先写箭头，加强削弱先找论点")
    "言语理解" -> listOf("先圈问法，再回原文找照应词", "第一步：选项与原文逐词对", "方向：搭配看对象、主旨看首尾句")
    else -> listOf("先圈题干限定与问法", "第一步：逐项对照排除", "方向：先排明显不对的，再比剩下两项")
}
fun t130NextDays(step: Int, lapses: Int = 0, reps: Int = 0): Int {
    val base = listOf(1, 3, 7, 14)[step.coerceIn(0, 3)]
    val est = when {
        lapses > 0 -> maxOf(1, Math.round(base * 0.7).toInt())
        reps >= 3 -> Math.round(base * 1.2).toInt()
        else -> base
    }
    return minOf(base, est)
}
fun t130QOk(q: Question): Boolean =
    q.s.length >= 4 && q.o.size >= 4 && q.a in q.o.indices && q.w.length >= 4

@Composable
fun LessonDetailView(lesson: Lesson, store: Store, startQuiz: () -> Unit,
                     openQuiz: (String, String, Int) -> Unit,
                     openCoach: (Lesson) -> Unit = {}, onBack: () -> Unit) {
    val ctx = LocalContext.current
    if (!lessonUnlocked(store, lesson, ctx)) {
        Column(Modifier.fillMaxSize()) {
            TopBar("${lesson.id} · ${lesson.title}", onBack)
            Column(Modifier.weight(1f).fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp)) {
                LockedCard("这课还没开", lessonLockMessage(store, lesson),
                    "返回目录学下一课", onBack)
            }
        }
        return
    }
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
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text("这课干嘛：${lessonPlainTitle(lesson)} · ${lesson.mod} · 约 ${lesson.mins} 分钟 · ${masteryText(store, lesson)}" +
                (store.roundBest[lesson.id]?.let { " · 本轮最高 ${it.first}/${it.second}" } ?: "") +
                (when {
                    lesson.id in store.roundPassed -> " · 本轮已过关 ✓"
                    lesson.id in store.lessonPassed -> " · 历史已过关，本轮重学"
                    else -> ""
                }),
                fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            // v134 详情降回看:主路径是一对一带练,长文折叠在下面回看
            Button(onClick = { openCoach(lesson) },
                Modifier.fillMaxWidth().heightIn(min = 52.dp),
                shape = RoundedCornerShape(16.dp),
                colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                Text("进一对一带练学这课" + if (isElectiveLesson(lesson.id)) "（选修）" else "",
                    fontSize = 16.sp, fontWeight = FontWeight.Bold)
            }
            var showReview by remember(lesson.id) { mutableStateOf(false) }
            OutlinedButton(onClick = { showReview = !showReview },
                Modifier.fillMaxWidth().heightIn(min = 48.dp),
                shape = RoundedCornerShape(14.dp)) {
                Text(if (showReview) "收起回看讲解" else "回看讲解（示范/方法/易错点）",
                    color = Teal, fontWeight = FontWeight.Bold, fontSize = 15.sp)
            }
            if (showReview) {
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                .background(Teal.copy(alpha = 0.10f)).padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp)) {
                LoopStepsBar()
                Text("本课知识点 · 本课错题 " +
                    "${store.wrong.count { it.kpId == kpIdForLesson(lesson.id) }} 道 · 待复测 " +
                    "${store.reviewQueue.count { it.kpId == kpIdForLesson(lesson.id) }} 道",
                    fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                .background(MaterialTheme.colorScheme.surfaceVariant).padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("这节课学完能做到", fontWeight = FontWeight.Bold, fontSize = 15.sp, color = Teal)
                Text("随堂测拿到 $pass/$total 分过关。这一课这样学：先只看老师做一题，再照着做一题，最后记一句话。例：每步只做一件事，不用先猜、不用打勾。",
                    fontSize = 13.sp, lineHeight = 20.sp)
            }
            // v133 示范先行:只看老师做 -> 照着做 -> 一句话方法 -> 概念最后给名字
            var exSeed by remember(lesson.id) { mutableIntStateOf(0) }
            val exPool = listOfNotNull(lesson.ex, lesson.ex2) + lesson.quiz
            val demoQ = remember(lesson.id, exSeed) {
                exPool.filter { t130QOk(it) }.shuffled().firstOrNull() ?: lesson.ex }
            val mimicQ = remember(lesson.id, exSeed, demoQ?.s) {
                exPool.filter { t130QOk(it) && it.s != demoQ?.s }.shuffled().firstOrNull()
                    ?: lesson.ex2 ?: lesson.quiz.firstOrNull { it.s != demoQ?.s } }
            T130Bar("只看老师做一题，不用选", "先看题干问什么，再看老师选哪项、为什么", "看完再照着做")
            demoQ?.let { LessonExample(it, "示范题 · 只看老师做", demoOnly = true) }
            Text("换一道示范题（随机）", color = Teal, fontWeight = FontWeight.Bold,
                modifier = Modifier.clickable { exSeed++ }.padding(vertical = 10.dp))
            T130Bar("照刚才的做法，自己点一题", "选错没关系，解析会说错在哪一步", "这题随机换，不固定")
            mimicQ?.let { LessonExample(it, "照着做 · 自己选") }
            Text("记一句话", fontWeight = FontWeight.Bold, fontSize = 17.sp, color = Teal)
            if (lesson.sum.isNotEmpty()) Text(lesson.sum, fontSize = 16.sp, lineHeight = 25.sp,
                fontWeight = FontWeight.SemiBold)
            lesson.method.take(3).forEachIndexed { i, m ->
                Row {
                    Text("${i + 1}.", fontWeight = FontWeight.Bold, color = Teal,
                        modifier = Modifier.width(28.dp))
                    Text(humanizeTerms(m), fontSize = 16.sp, lineHeight = 25.sp, modifier = Modifier.weight(1f))
                }
            }
            Text("最后给名字 · 概念", fontWeight = FontWeight.Bold, fontSize = 17.sp, color = Teal)
            if (lesson.intro.isEmpty() && lesson.method.isEmpty()) {
                Text("本课讲解数据缺失，请更新到最新版。", color = MaterialTheme.colorScheme.error)
            }
            lesson.intro.forEach { Text(humanizeTerms(it), fontSize = 16.sp, lineHeight = 25.sp) }
            if (lesson.data.isNotEmpty()) {
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant).padding(horizontal = 14.dp, vertical = 12.dp)) {
                    RichText(lesson.data, 15, imgMaxHeightDp = 300)
                }
            }
            Text("易错点", fontWeight = FontWeight.Bold, fontSize = 17.sp, color = Teal)
            lesson.traps.forEach { Text("· $it", fontSize = 15.sp, lineHeight = 24.sp) }
            if (lesson.sum.isNotEmpty()) {
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                    .background(Teal.copy(alpha = 0.10f)).padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("一句话记住 · 本课小结", fontWeight = FontWeight.Bold, color = Teal)
                    Text(lesson.sum, fontSize = 15.sp, lineHeight = 24.sp)
                }
            }
            val bestRec = store.roundBest[lesson.id]
            if (bestRec != null && lesson.id !in store.roundPassed) {
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                    .background(MaterialTheme.colorScheme.error.copy(alpha = 0.08f)).padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text("没过关怎么办", fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.error)
                    Text("还差 ${maxOf(0, pass - bestRec.first)} 分，别硬进下一课：①回看上面易错点 " +
                        "②例题重新自己做一遍 ③开始随堂测换一组再测。测到过关为止，这课才算学会。",
                        fontSize = 13.sp, lineHeight = 20.sp)
                }
            } else if (lesson.id in store.roundPassed) {
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                    .background(Teal.copy(alpha = 0.10f)).padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text("本轮已过关 · 下一步", fontWeight = FontWeight.Bold, color = Teal)
                    Text("先直达刷题巩固10道，错题标错因，1/3/7/14 天空白复测。" +
                        "下一轮重测还能过关，才算真掌握。",
                        fontSize = 13.sp, lineHeight = 20.sp)
                }
            } else if (lesson.id in store.lessonPassed) {
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                    .background(Teal.copy(alpha = 0.10f)).padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text("历史已过关 · 本轮重学", fontWeight = FontWeight.Bold, color = Teal)
                    Text("上一轮过关不算本轮掌握：快速过讲解和易错点，直接随堂测检验，" +
                        "没过关就标红重点攻。",
                        fontSize = 13.sp, lineHeight = 20.sp)
                }
            }
            } // 回看折叠结束
            Button(onClick = startQuiz, Modifier.fillMaxWidth().heightIn(min = 52.dp),
                shape = RoundedCornerShape(16.dp),
                colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                Text("开始随堂测（$total 道 · ≥$pass 分过关）", fontSize = 16.sp)
            }
            // v147 直达刷题不再要求过关:学完没学完都能刷对口题巩固
            if (drill != null) {
                val (drillKey, drillName) = drill
                OutlinedButton(
                    onClick = { openQuiz(drillKey, "学完直达 · $drillName", 10) },
                    modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp),
                    shape = RoundedCornerShape(16.dp)) {
                    Text("学完直达刷题 · $drillName（10 题）", fontSize = 16.sp, color = Teal)
                }
            } else if (lesson.mod == "申论") {
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                    .background(Teal.copy(alpha = 0.10f)).padding(14.dp)) {
                    Text("申论课不跳行测：学完返回后点底部「申论」页签，按题型选真题练习。",
                        fontSize = 13.sp, color = Teal)
                }
            }
            Spacer(Modifier.height(12.dp))
        }
    }
}

// 对口小类映射:66课全覆盖,靠此映射抽对口题。
// 图形课(L4/L31-L33)只抽图形推理小类,绝不抽逻辑题;申论课不用此映射。
fun lessonFenbiKeys(lesson: Lesson): List<String> = when (lesson.id) {
    "L1", "L23", "L24" -> listOf("言语理解与表达/逻辑填空")
    "L2", "L25", "L26", "L30" -> listOf("言语理解与表达/片段阅读")
    "L3", "L27", "L28" -> listOf("言语理解与表达/语句表达")
    "L15", "L29" -> listOf("言语理解与表达/细节判断")
    "L4", "L31", "L32", "L33" -> listOf("判断推理/图形推理")
    "L34" -> listOf("判断推理/定义判断")
    "L5" -> listOf("判断推理/定义判断", "判断推理/类比推理")
    "L35" -> listOf("判断推理/类比推理")
    "L6", "L36" -> listOf("判断推理/逻辑判断")
    "L16", "L37" -> listOf("判断推理/真假推理", "判断推理/逻辑判断", "判断推理/分析推理")
    "L7", "L38", "L39" -> listOf("数量关系/方程与经济利润")
    "L8", "L40", "L41" -> listOf("数量关系/行程与工程")
    "L42", "L43" -> listOf("数量关系/排列组合与概率")
    "L17", "L44" -> listOf("数量关系/几何", "数量关系/排列组合与概率")
    "L18", "L46" -> listOf("数量关系/浓度与年龄")
    "L45" -> listOf("数量关系/数列")
    "L47" -> listOf("数量关系/最值与统筹")
    "L9", "L48", "L49" -> listOf("资料分析/增长")
    "L10", "L50", "L51" -> listOf("资料分析/比重与平均数", "资料分析/倍数")
    "L19", "L52" -> listOf("资料分析/综合分析")
    "L11", "L53", "L54", "L55" -> listOf("常识判断/法律常识")
    "L58" -> listOf("常识判断/科技常识")
    "L12" -> listOf("常识判断/科技常识", "常识判断/人文常识", "常识判断/地理国情")
    "L59" -> listOf("常识判断/人文常识")
    "L56" -> listOf("政治理论/马克思主义", "政治理论/新思想",
        "政治理论/时事政治", "政治理论/毛中特", "政治理论/其他政治")
    "L20" -> listOf("政治理论/新思想", "常识判断/经济常识", "常识判断/地理国情")
    "L57" -> listOf("常识判断/经济常识")
    "L60" -> listOf("常识判断/地理国情", "常识判断/人文常识")
    else -> emptyList()
}
fun isGraphicLesson(lesson: Lesson): Boolean =
    lesson.id in setOf("L4", "L31", "L32", "L33")

// 随堂测抽题：非申论课先按对口目录抽,缺课/失败按上表小类抽(图形课不抽逻辑),
// 再不足用课内题补;申论课用本课及之前申论课的累计内置题（L13 只有 5 道）
suspend fun drawModuleRandom(store: Store, lesson: Lesson, want: Int,
                             excludeIds: Set<Int> = emptySet()): List<Question> {
    if (want <= 0) return emptyList()
    val keys = lessonFenbiKeys(lesson)
    val head = when (lesson.mod) {
        "言语理解" -> "言语理解与表达"
        else -> lesson.mod
    }
    return try {
        val index = store.fenbiIndex()
        val pairs = mutableListOf<Pair<String, Int>>()
        for ((key, chunks) in index) {
            // 有对口小类只抽小类;无映射才退大类。图形课 keys 非空,不会退到判断大类抽逻辑
            val hit = if (keys.isNotEmpty()) key in keys
                      else key == head || key.startsWith(head + "/")
            if (hit) {
                for ((chunk, ids) in chunks)
                    ids.filter { it !in excludeIds }.forEach { pairs.add(chunk to it) }
            }
        }
        val take = pairs.shuffled().take(want * 4)
        val found = mutableListOf<Question>()
        for ((file, ids) in take.groupBy({ it.first }, { it.second })) {
            try {
                found += store.chunkQuestions(file, ids.toSet())
                    .filter { !isIsolatedQ(it.id) }
            } catch (e: Exception) { }
            if (found.size >= want * 2) break
        }
        found.distinctBy { it.id }.shuffled().take(want)
            .map { it.copy(mod = lesson.mod) }
    } catch (e: Exception) { emptyList() }
}


// v138 真同型子型(同步网页A P0-2):每课=子型桶{小类,子型规则},与网页 KG_LESSON_BUCKETS 同表;
// 真同型只认「小类对+题干问法尾句/选项形态对子型」,不看解析。近型/模块补位如实标注,不冒充同型。
val KG_LESSON_BUCKETS: Map<String, List<Pair<String, String>>> = mapOf(
    "L1" to listOf("verbal/逻辑填空" to "shici", "verbal/逻辑填空" to "chengyu"),
    "L2" to listOf("verbal/片段阅读" to "zhuzhi", "verbal/片段阅读" to "yitu"),
    "L3" to listOf("verbal/语句表达" to "paixu", "verbal/语句表达" to "xianjie"),
    "L4" to listOf("graphic/数量规律" to "any", "graphic/位置规律" to "any", "graphic/样式规律" to "any", "graphic/构成规律" to "any"),
    "L5" to listOf("logic/定义判断" to "any", "logic/类比推理" to "any"),
    "L6" to listOf("logic/逻辑判断" to "jiaqiang", "logic/逻辑判断" to "fanyi"),
    "L7" to listOf("math/方程与经济利润" to "fangcheng", "math/方程与经济利润" to "jingji"),
    "L8" to listOf("math/行程与工程" to "xingcheng", "math/行程与工程" to "gongcheng", "math/排列组合与概率" to "pailie"),
    "L9" to listOf("data/增长" to "zengzhanglv", "data/增长" to "zengzhangliang"),
    "L10" to listOf("data/比重与平均数" to "bizhong", "data/比重与平均数" to "pingjun", "data/倍数" to "any"),
    "L11" to listOf("common/法律常识" to "xianfa", "common/法律常识" to "minfa"),
    "L12" to listOf("common/科技常识" to "any", "common/人文常识" to "any", "common/地理国情" to "any", "common/河南" to "any"),
    "L15" to listOf("verbal/细节判断" to "any", "verbal/片段阅读" to "biaoti"),
    "L16" to listOf("logic/真假推理" to "any", "logic/分析推理" to "any"),
    "L17" to listOf("math/几何" to "any", "math/排列组合与概率" to "gailv"),
    "L18" to listOf("math/浓度与年龄" to "any"),
    "L19" to listOf("data/综合分析" to "any"),
    "L20" to listOf("common/政治理论" to "any", "common/经济常识" to "any", "common/地理国情" to "any"),
    "L23" to listOf("verbal/逻辑填空" to "shici"),
    "L24" to listOf("verbal/逻辑填空" to "chengyu"),
    "L25" to listOf("verbal/片段阅读" to "zhuzhi"),
    "L26" to listOf("verbal/片段阅读" to "yitu"),
    "L27" to listOf("verbal/语句表达" to "paixu"),
    "L28" to listOf("verbal/语句表达" to "xianjie"),
    "L29" to listOf("verbal/细节判断" to "any"),
    "L30" to listOf("verbal/片段阅读" to "biaoti"),
    "L31" to listOf("graphic/数量规律" to "any"),
    "L32" to listOf("graphic/位置规律" to "any"),
    "L33" to listOf("graphic/样式规律" to "any", "graphic/构成规律" to "any"),
    "L34" to listOf("logic/定义判断" to "any"),
    "L35" to listOf("logic/类比推理" to "any"),
    "L36" to listOf("logic/逻辑判断" to "jiaqiang"),
    "L37" to listOf("logic/逻辑判断" to "fanyi", "logic/真假推理" to "any"),
    "L38" to listOf("math/方程与经济利润" to "fangcheng"),
    "L39" to listOf("math/方程与经济利润" to "jingji"),
    "L40" to listOf("math/行程与工程" to "xingcheng"),
    "L41" to listOf("math/行程与工程" to "gongcheng"),
    "L42" to listOf("math/排列组合与概率" to "pailie"),
    "L43" to listOf("math/排列组合与概率" to "gailv"),
    "L44" to listOf("math/几何" to "any"),
    "L45" to listOf("math/数列" to "any"),
    "L46" to listOf("math/浓度与年龄" to "any"),
    "L47" to listOf("math/最值与统筹" to "any"),
    "L48" to listOf("data/增长" to "zengzhanglv"),
    "L49" to listOf("data/增长" to "zengzhangliang"),
    "L50" to listOf("data/比重与平均数" to "bizhong"),
    "L51" to listOf("data/比重与平均数" to "pingjun", "data/倍数" to "any"),
    "L52" to listOf("data/综合分析" to "any"),
    "L53" to listOf("common/法律常识" to "xianfa"),
    "L54" to listOf("common/法律常识" to "minfa"),
    "L55" to listOf("common/法律常识" to "xingfa"),
    "L56" to listOf("common/政治理论" to "any"),
    "L57" to listOf("common/经济常识" to "any"),
    "L58" to listOf("common/科技常识" to "any"),
    "L59" to listOf("common/人文常识" to "any"),
    "L60" to listOf("common/地理国情" to "any", "common/河南" to "any")
)
fun kgCleanTxt(s: String): String =
    s.replace(Regex("<[^>]+>"), " ").replace(Regex("\\s+"), " ").trim()
fun kgSubtypeHit(rule: String, stem0: String, options: List<String>): Boolean {
    if (rule == "any") return true
    val stem = kgCleanTxt(stem0)
    val tail = stem.takeLast(90)
    val opts = options.map { kgCleanTxt(it) }
    val so = stem + " " + opts.joinToString(" ")
    val tailOpts = tail + " " + opts.joinToString(" ")
    fun re(pat: String, t: String) = Regex(pat).containsMatchIn(t)
    return when (rule) {
        "shici", "chengyu" -> {
            val toks = opts.flatMap { it.split(Regex("[\\s、，,；;/]+")) }.filter { it.isNotEmpty() }
            if (toks.isEmpty()) false else {
                val idiom = toks.count { it.length == 4 }.toDouble() / toks.size
                val word = toks.count { it.length <= 3 }.toDouble() / toks.size
                if (rule == "chengyu") idiom >= 0.5 && idiom >= word else word >= 0.5 && word > idiom
            }
        }
        "zhuzhi" -> re("主旨|主要讲|主要说明|主要观点|重在说明|重在阐述|中心思想|主要内容|概括[^。]{0,6}(主要|中心)|这段文字主要|文段主要", tail) &&
            !re("意在|意图|标题|说法", tail)
        "yitu" -> re("意在|意图|推出|接下来|启示|告诉我们|作者[^。]{0,8}(想|认为|态度|观点)", tail) &&
            !re("标题|说法.{0,6}(正确|不正确|符合)", tail)
        "biaoti" -> re("标题|题目是|指的是|词句|词语[^。]{0,6}(意思|含义)|含义是|理解[^。]{0,6}(正确|是)", tail)
        "paixu" -> re("排序|顺序|重新排列|语序|排列[^。]{0,6}(正确|顺序)", tail)
        "xianjie" -> re("填入|横线|空白|衔接|承接|下文|开头|结尾|填上", tail) && !re("排序|顺序|重新排列", tail)
        "jiaqiang" -> re("加强|削弱|支持|质疑|反驳|前提|假设|最能[^。]{0,6}(解释|说明|证明)", tail)
        "fanyi" -> !re("加强|削弱|支持|质疑|反驳", tail) &&
            (re("可以推出|由此[^。]{0,6}推出|必然|结论是|真话|假话|说谎", tail) ||
                (re("如果|只有|除非|只要", stem) && re("推出|结论|必然|正确的是", tail)))
        "jingji" -> re("利润|售价|成本|折扣|定价|进价|原价|打折|盈利|亏损|标价", so)
        "fangcheng" -> !re("利润|售价|成本|折扣|定价|进价|原价|打折|盈利|亏损|标价", so)
        "xingcheng" -> re("速度|相遇|追及|路程|行驶|千米|出发|到达|往返|顺流|逆流", so)
        "gongcheng" -> re("工程|效率|工作量|合作|单独[^。]{0,6}完成|完成[^。]{0,6}任务", so) &&
            !re("速度|相遇|追及|路程|行驶|千米", so)
        "pailie" -> !so.contains("概率")
        "gailv" -> so.contains("概率")
        "zengzhanglv" -> re("增长率|增速|增幅|同比增长|环比增长|增长[^。]{0,4}百分点|增长速度", tail)
        "zengzhangliang" -> !re("增长率|增速|增幅", tail) &&
            re("增长量|增量|增加量|基期|比[^。]{0,10}增加|去年[^。]{0,8}(是|为|达到)|上年", tail)
        "bizhong" -> re("比重|占比|所占|占[^。]{0,12}(%|％|比重|比例)", tail)
        "pingjun" -> tail.contains("平均")
        "xianfa" -> re("宪法|全国人民代表大会|国家主席|公民[^。]{0,6}权利|选举|人民代表大会|国家机构", tailOpts)
        "minfa" -> re("民法|合同|侵权|婚姻|继承|物权|民事|离婚|收养|担保|债权", tailOpts) &&
            !re("行政机关|行政处罚|行政许可|治安管理", tail)
        "xingfa" -> re("刑法|犯罪|刑罚|行政处罚|行政许可|治安管理|行政诉讼|行政复议|公务员|行政机关", tailOpts)
        else -> false
    }
}

suspend fun drawLessonQuiz(store: Store, lesson: Lesson, want: Int = 10): List<Question> {
    if (lesson.mod == "申论") {
        val idx = LESSONS.indexOfFirst { it.id == lesson.id }
        val pool = LESSONS.take(idx + 1).filter { it.mod == "申论" }.flatMap { it.quiz }
        return pool.shuffled().distinctBy { it.s }.take(10)
    }
    // v138 子型桶真同型配额轮转(同步网页A):双子型各占一半,不再模块随机/题包混入冒充同型
    val same = mutableListOf<Question>()
    val near = mutableListOf<Question>()
    val buckets = KG_LESSON_BUCKETS[lesson.id]
    if (buckets != null) {
        try {
            val index = JSONObject(store.fetchData("subcategories.json")).getJSONObject("index")
            val perBucket = buckets.map { mutableListOf<Question>() }
            val seenIds = mutableSetOf<Int>()
            val needByFile = mutableMapOf<String, MutableSet<Int>>()
            val pairBucket = mutableMapOf<Int, Int>()
            for ((bi, b) in buckets.withIndex()) {
                val poolObj = index.optJSONObject(b.first) ?: continue
                val pairs = mutableListOf<Pair<String, Int>>()
                for (file in poolObj.keys()) {
                    val ids = poolObj.optJSONArray(file) ?: continue
                    for (i in 0 until ids.length()) pairs.add(file to ids.optInt(i))
                }
                for (pr in pairs.shuffled().take(240)) {
                    if (!seenIds.add(pr.second)) continue
                    needByFile.getOrPut(pr.first) { mutableSetOf() }.add(pr.second)
                    pairBucket[pr.second] = bi
                }
            }
            val byId = mutableMapOf<Int, Question>()
            for ((file, ids) in needByFile) {
                try {
                    store.chunkQuestions(file, ids).forEach { byId[it.id] = it }
                } catch (e: Exception) { }
            }
            for ((id, bi) in pairBucket) {
                val q = byId[id] ?: continue
                if (q.o.size < 2 || q.a !in q.o.indices || q.s.isEmpty() || isIsolatedQ(id)) continue
                if (kgSubtypeHit(buckets[bi].second, q.s, q.o)) perBucket[bi].add(q.copy(mod = lesson.mod))
                else near.add(q.copy(mod = lesson.mod))
            }
            val idxs = IntArray(buckets.size)
            var progressed = true
            while (same.size < want && progressed) {
                progressed = false
                for (bi in buckets.indices) {
                    if (same.size >= want) break
                    if (idxs[bi] < perBucket[bi].size) {
                        same.add(perBucket[bi][idxs[bi]]); idxs[bi]++; progressed = true
                    }
                }
            }
        } catch (e: Exception) { }
    }
    val out = same.toMutableList()
    if (out.size < want) {
        for (q in near.shuffled()) {
            if (out.size >= want) break
            out.add(q.copy(w = q.w + "\n（这道是同小类近型题，不是本课子型，真同型暂时不够，先练这道，不冒充同型。）"))
        }
    }
    if (out.size < want) {
        // 真同型+近型仍不足:同小类/模块随机补,解析注明不冒充同型(删旧版题包混入稀释)
        val extra = drawModuleRandom(store, lesson, want - out.size, out.map { it.id }.toSet())
        for (q in extra) {
            if (out.size >= want) break
            out.add(q.copy(w = q.w + "\n（这道是同模块随机抽的，本课同类题暂时不够，先练这道，不冒充同型。）"))
        }
    }
    if (out.size >= want) return out.distinctBy { it.s }.take(want)
    // 离线/抽不到:课内 quiz+ex+ex2 补满,不空白、不冒充题库题
    val inLesson = (lesson.quiz + listOfNotNull(lesson.ex, lesson.ex2)).shuffled()
    return (out + inLesson).distinctBy { it.s }.take(want)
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
            // v147:先 IO 恢复未完成随堂测会话(同组题+进度),不换题不重复计分
            val restored = withContext(Dispatchers.IO) {
                parseQuizSession(store.loadQuizSession("lesson-" + lesson.id), store)
            }
            if (restored != null) { questions = restored.questions; loading = false; return@launch }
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
            Column(Modifier.fillMaxWidth().padding(top = 24.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp)) {
                CircularProgressIndicator(color = Teal)
                Text("正在抽对口题…首次需联网下载题目，之后离线也能练；离线抽不到会先用课内题",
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
                if (s >= lessonPassLine(lesson, t) && store.coachDoneFor(lesson.id)) "过关！这一课掌握了"
                else if (s >= lessonPassLine(lesson, t)) "分数达线，但还没带练这一课，先去一对一带练，带完再测才记过关"
                else "还差一点，未过关（需 ≥${lessonPassLine(lesson, t)} 分）"
            },
            onFinish = { s, t -> store.recordLesson(lesson, s, t, lessonPassLine(lesson, t)) },
            kpId = kpIdForLesson(lesson.id),
            sessionKey = "lesson-" + lesson.id,
            onBack = onBack
        )
    }
}

// ================= 一对一带练（GPT 一对一带练模式）：一次一问 8 步闭环 =================
// 字段映射不编造：intro=诊断背景 / sum+method首条=讲解一句 / ex=示范 / ex2=模仿 /
// quiz[0]=诊断(不计分) quiz[1]=变式 quiz[2]=独立首题 quiz[3]=二次改 / traps=纠错 /
// 独立另抽题库 2 道（drawLessonQuiz 对口抽题，坏题暂缓）；申论独立段改初写+逐采分
// 自查+二次重写（查漏不判分）。进度存 teach5.coach[课id]（本地文件+云同步现成机制）：
// {step,sub,score,answered:{槽位:所选},errTags:{槽位:错因码},hint,drawn:[题],drawnSrc,
//  essayFirst,essayRewrite,exitAns,exitBasis,exitPass,done,pass,total,recorded,retryDay}，返回再进续上。
// 方法短卡(原创改写,不抄原题原话):每屏先说具体动作+例子
fun sampleCardText(id: String): String? = when (id) {
    "L4","L31","L32","L33" -> "方法卡·图形先拆元素。例：先圈出每个小图形，再数个数：先拆元素，再数关系。①圈独立小元素，嵌套也拆；②数种类个数，看位置朝向；③选项逐个对元素，缺一就排。易栽：整图数笔画漏小元素。"
    "L9","L10","L19","L48","L49","L50","L51","L52" -> "方法卡·资料先看结构。例：先扫标题和段首，再回去找数：先看结构后找数。①扫标题段首尾分块；②圈时间指标分同比环比；③定位再列式，按选项差距定精度。易栽：逐字硬算混绝对相对。"
    "L13","L21","L61","L62","L63" -> "方法卡·申论连成链。例：谁做了什么、结果怎样，一条一条写：主体—做法—结果连成链。①定任务对象；②划主体动词按事前事中事后排；③主体+动作+效果，逐采分查漏后二次重写。易栽：堆现象套话无流程。"
    "L1","L23","L24" -> "方法卡·填空先锁搭配。例：「发扬」接精神，「发挥」接作用：先锁搭配对象，再比轻重照应。①圈搭配与关联词定倾向；②排不搭再比轻重色彩；③代入读，卡顿即断裂。易栽：凭语感选高级词。"
    else -> null
}
val COACH_STEP_NAMES = listOf("看我做", "照着做", "记一句话", "换一道做", "热身一题", "自己做", "改错题", "看结果") // v133 示范先行,热身后置,术语在示范后

fun coachObj(store: Store, lessonId: String): JSONObject? = store.teach5Obj("coach", lessonId)

// v138 未掌握放行课(出口未过/带练未过线且未过关):主线走完后主卡直达重学,不推锁死的毕业考
fun firstUnmasteredRequired(store: Store): Lesson? =
    mandatorySequence().firstOrNull { l ->
        !lessonGatePassed(store, l) && coachObj(store, l.id)?.let { o ->
            o.optBoolean("exitUnmastered") || (o.optBoolean("done") && !o.optBoolean("pass"))
        } == true
    }
fun unmasteredRequiredCount(store: Store): Int =
    mandatorySequence().count { l ->
        !lessonGatePassed(store, l) && coachObj(store, l.id)?.let { o ->
            o.optBoolean("exitUnmastered") || (o.optBoolean("done") && !o.optBoolean("pass"))
        } == true
    }

// 今日课优先级：复测到期 > 续学 > 未掌握重学 > 必修新课;全过关返回null(主卡推毕业考)
fun coachTodayLesson(store: Store): Pair<Lesson, String>? {
    if (LESSONS.isEmpty()) return null
    val due = store.reviewDue
    if (due.isNotEmpty()) {
        for (r in due) {
            val l = LESSONS.firstOrNull { kpIdForLesson(it.id) == r.kpId } ?: continue
            val o = coachObj(store, l.id)
            if (o?.optBoolean("done") == true && o.optBoolean("pass")) continue
            return l to "复测到期 ${due.size} 道 · 先带这一课清掉卡点"
        }
    }
    val dueNote = if (due.isNotEmpty()) "复测到期 ${due.size} 道先清 · " else ""
    val started = lessonSequence().mapNotNull { l -> coachObj(store, l.id)?.let { l to it } }
    val paused = started.filter { (_, o) ->
        !o.optBoolean("done") &&
            (o.optInt("step") > 0 || (o.optJSONObject("answered")?.length() ?: 0) > 0)
    }.maxByOrNull { it.second.optLong("updatedAt") }
    if (paused != null) {
        val st = paused.second.optInt("step").coerceIn(0, 7)
        return paused.first to (dueNote + "续学 · 停在第 ${st + 1} 步「${COACH_STEP_NAMES[st]}」，接着带")
    }
    // v138 与网页一致:未掌握先重学,主卡变重学,不推锁死的毕业考
    firstUnmasteredRequired(store)?.let { l ->
        val o = coachObj(store, l.id)
        return l to (dueNote + "重学未掌握 · 上次 ${o?.optInt("score") ?: 0}/${o?.optInt("total", 5) ?: 5}，重学过关才开毕业考")
    }
    val next = mandatorySequence().firstOrNull {
        !lessonGatePassed(store, it) && !lessonReleased(store, it) &&
            coachObj(store, it.id)?.optBoolean("done") != true
    }
    if (next != null) return next to (dueNote + "必修新课 · 一次一问带你过")
    return null // 必修48全过关
}

// v134 真洗牌:全题型 Fisher-Yates(含题包题),答案随内容走,解析去字母;
// 顺序依赖选项(以上/以下都对等)锁定不洗。种子由调用方给:续学同种子稳定,新组换种子。
fun shuffledIndices(seed: Long, size: Int): List<Int> {
    val idx = (0 until size).toMutableList()
    var st = seed + 146959L
    var i = idx.size - 1
    while (i > 0) {
        st = st * 6364136223846793005L + 1442695040888963407L
        val j = ((st ushr 33) % (i + 1)).toInt()
        val tmp = idx[i]; idx[i] = idx[j]; idx[j] = tmp; i--
    }
    return idx
}
// v138 解疑ID绑定(同步网页A):洗牌前把解析里的「A项/选A」改写成「选项原文」项,逐项归属不丢;
// 选项过长/含图才退回「这一项」。旧版一律抹成这一项,逐项理由张冠李戴。
fun kgExplainBindLetters(w: String, options: List<String>): String {
    var out = w
    val letters = listOf("A", "B", "C", "D", "E", "F", "G", "H")
    for ((i, o) in options.withIndex()) {
        if (i >= letters.size) break
        var c = o.replace(Regex("<[^>]+>"), " ").replace(Regex("\\s+"), " ").trim()
        c = c.replace(Regex("^[A-H][\\s、.．:：)）]\\s*"), "")
        if (c.isEmpty() || c.length > 28 || o.contains("<img")) continue
        val l = letters[i]
        out = out.replace(l + "选项", "「" + c + "」项")
        out = out.replace(l + "项", "「" + c + "」项")
        out = out.replace("正确答案是" + l, "正确答案是「" + c + "」")
        out = out.replace("正确答案为" + l, "正确答案为「" + c + "」")
        out = out.replace("答案是" + l, "答案是「" + c + "」")
        out = out.replace("答案为" + l, "答案为「" + c + "」")
        out = out.replace("故选" + l, "故选「" + c + "」")
        out = out.replace("应选" + l, "应选「" + c + "」")
        out = out.replace("选" + l, "选「" + c + "」")
    }
    return stripExplainLetters(out)
}
// 解析去字母:洗牌后原字母指向已变,统一改人话指代,答案内容零改动
fun stripExplainLetters(w: String): String {
    var s = w
    s = s.replace(Regex("正确答案\\s*(为|是)?\\s*[A-H]"), "正确答案就是上面标对的那一项")
    s = s.replace(Regex("故答案\\s*(为|是)?\\s*[A-H]"), "故答案就是上面标对的那一项")
    s = s.replace(Regex("答案\\s*(为|是)\\s*[A-H]"), "答案就是上面标对的那一项")
    s = s.replace(Regex("(故|应|当)?选\\s*[A-H]\\s*项?"), "选上面标对的这一项")
    s = s.replace(Regex("对应\\s*[A-H]\\s*项?"), "对应上面标对的这一项")
    s = s.replace(Regex("[A-H]\\s*项"), "这一项")
    return s
}
fun coachVariant(q: Question, seed: Long): Question {
    val w = kgExplainBindLetters(q.w, q.o)
    val lock = q.o.any {
        it.contains("以上都") || it.contains("以下都") || it.contains("上述都") ||
            it.contains("以上皆") || it.contains("以下皆") || it.contains("都不对") ||
            it.contains("都正确")
    }
    val origKey = q.origKey.ifEmpty { qKeyOf(q.s, q.o, q.a) }
    if (lock || q.o.size < 2 || q.a !in q.o.indices) {
        return q.copy(w = w, origKey = origKey)
    }
    var st = seed
    for (c in q.s.take(40)) st = (st xor c.code.toLong()) * 1099511628211L
    val idx = shuffledIndices(st, q.o.size)
    val order = if (q.optOrder.size == q.o.size) idx.map { q.optOrder[it] } else idx
    return q.copy(o = idx.map { q.o[it] }, a = idx.indexOf(q.a), w = w,
        origKey = origKey, optOrder = order)
}
// 按存下的 optOrder 恢复洗牌序(题包题只存下标,回本机题包取题面后套用)
fun applyOptOrder(q: Question, order: List<Int>): Question {
    if (order.size != q.o.size || order.toSet() != q.o.indices.toSet()) {
        return q.copy(w = kgExplainBindLetters(q.w, q.o),
            origKey = q.origKey.ifEmpty { qKeyOf(q.s, q.o, q.a) })
    }
    return q.copy(o = order.map { q.o[it] }, a = order.indexOf(q.a),
        w = kgExplainBindLetters(q.w, q.o),
        origKey = q.origKey.ifEmpty { qKeyOf(q.s, q.o, q.a) }, optOrder = order)
}
fun optOrderFromJson(o: JSONObject): List<Int> {
    val a = o.optJSONArray("ord") ?: return emptyList()
    return (0 until a.length()).map { a.optInt(it) }
}

// 带练状态进同步:题包题只存 isoQid(+模块),题面绝不落明文,恢复回本机题包取
fun coachQToJson(q: Question): JSONObject =
    if (q.isoQid.isNotEmpty()) JSONObject().put("isoQid", q.isoQid)
        .put("henan", q.henan).put("mod", q.mod)
        .put("ord", JSONArray(q.optOrder)).put("origKey", q.origKey)
    else JSONObject()
        .put("id", q.id).put("s", q.s).put("o", JSONArray(q.o)).put("a", q.a)
        .put("w", q.w).put("d", q.d).put("mod", q.mod)
        .put("ord", JSONArray(q.optOrder)).put("origKey", q.origKey)

fun coachQFromJson(o: JSONObject, store: Store? = null): Question? {
    val isoQid = o.optString("isoQid")
    if (isoQid.isNotEmpty()) return store?.isoQuestionByQid(isoQid)
        ?.let { iq -> applyOptOrder(
            iq.copy(mod = o.optString("mod").ifEmpty { iq.mod }), optOrderFromJson(o)) }
    val optsArr = o.optJSONArray("o") ?: return null
    val opts = (0 until optsArr.length()).map { optsArr.optString(it) }
    return Question(o.optInt("id"), o.optString("s"), opts, o.optInt("a", -1),
        o.optString("w"), o.optString("d"), o.optString("mod"),
        origKey = o.optString("origKey"), optOrder = optOrderFromJson(o))
}

// 坏题暂缓：题面/选项/答案不全、或已被标记坏题的，不进一对一带练
fun brokenFormula(text: String): Boolean {
    if (text.contains("<img")) return false
    return listOf("（1-）", "(1-)", "×；", "×，", "的后，", "的后。", "卖出，则", "为：，", "=；", "=，")
        .any { text.contains(it) }
}
fun coachValidQ(store: Store, q: Question): Boolean =
    q.s.isNotBlank() && q.o.size >= 2 && q.a in q.o.indices &&
        q.o.any { it.isNotBlank() } && !store.isBad(q.id) && !isIsolatedQ(q.id) &&
        !brokenFormula(q.s) && !brokenFormula(q.w) && q.o.none { brokenFormula(it) }

@Composable
fun ShentiOpts(opts: List<String>, onPick: (Int) -> Unit) {
    // v134 真洗牌:显示序洗牌,回调仍是原下标判分不变
    shuffledIndices(opts.hashCode().toLong(), opts.size).forEachIndexed { pos, i ->
        val t = opts[i]
        Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
            .background(MaterialTheme.colorScheme.surfaceVariant)
            .clickable(role = Role.Button) { onPick(i) }
            .padding(horizontal = 14.dp, vertical = 12.dp)
            .heightIn(min = 56.dp),
            verticalAlignment = Alignment.Top) {
            Text(optLetter(pos), fontWeight = FontWeight.Bold,
                color = Teal, modifier = Modifier.width(28.dp))
            Text(t, fontSize = 15.sp, lineHeight = 22.sp,
                modifier = Modifier.weight(1f))
        }
    }
}

// v82 同步网页v81:动手练+申论审题四步数据(原创数字/短句,不标真题出处)
data class CoachDrill(val title: String, val q: String, val o: List<String>, val a: Int, val why: String, val wrong: String)
fun coachDrill(id: String, seed: Long): CoachDrill? = when (id) {
    "L9","L10","L19","L48","L49","L50","L51","L52" -> listOf(
        CoachDrill("资料·差距先行", "先别算。四个选项是 12.4% / 18.9% / 25.6% / 31.2%，差距这么大，你第一步怎么做？", listOf("精算到小数点后两位","先用下限/上限估算排除，界限够了就收手","随便蒙中间的","把四个选项都验算一遍"), 1, "差距大不精算：各部分至少增多少，合计下限已越过某选项就排掉。差距先看再动笔，界限够了就收手。", "见选项就精算，是资料慢的主因。先判差距档位。"),
        CoachDrill("资料·截位定精度", "选项是 23.1% / 23.8% / 24.5% / 25.0%，首位相同、第二位也接近。截位直除该怎么定精度？", listOf("分母截两位、商到第一位就停","分母截三位、商到第三位再分家","不算了，选最接近整数的","分子分母都截一位"), 1, "选项第几位分家，就商到第几位停下。这组第二位才分开且接近，要多商一位防落邻项。", "收手太早会落进相邻选项；精度由选项差距定。"),
        CoachDrill("资料·百分点", "比重从 80% 升到 88%，提高了多少？", listOf("提高 8%","提高 8 个百分点","提高 10 个百分点","无法判断"), 1, "两个百分数相减叫百分点：88-80=8 个百分点。问相对提高百分之几才除基期（8÷80=10%）。同比比去年同期、环比比相邻上期，先认基期。", "把百分点说成百分数，是资料概念坑第一名。"),
        CoachDrill("资料·百化分判偏向", "百化分：增长率 16.9% 近似成 1/6（≈16.7%）算增长量。近似值偏大还是偏小？", listOf("r被改小，增长量估计偏小，贴近选项要往上修正","r被改大，估计偏大","近似不影响方向","只看现期大小"), 0, "16.9%→16.7% 是把 r 改小，增量估计偏小。百化分先判偏向，贴近选项再修正。", "只记对应表不判方向，近似值贴选项时最容易误选邻项。")
    )[(seed % 4).toInt().let { if (it < 0) -it else it }]
    "L6","L36" -> listOf(
        CoachDrill("判断·作用位置", "加强削弱先标什么，再看选项？", listOf("先看哪个选项语气最强","先标论点、论据和两者之间的桥，再看选项打在哪一处","先数选项字数","先找绝对化词语就排"), 1, "选项分三处打：直接否定论点、拆桥、削弱论据本身。先标点据与桥，再看选项打哪儿。", "凭语气强弱选，会把无关或重复论据当加强。"),
        CoachDrill("判断·力度", "论点：新方法让成绩提高了。哪项削弱最有力？", listOf("个别同学不喜欢新方法","这次试卷比上次简单得多，分数普遍上涨","新方法推广成本较高","有同学用旧方法也考得不错"), 1, "试卷变简单直接拆掉「方法→成绩」的桥，力度通常强于他因个例。层级是常规序，要服从具体论证，别机械套。", "语气重不等于力度大。先标论点与桥，选项打在桥上才最疼。")
    )[(seed % 2).toInt().let { if (it < 0) -it else it }]
    "L5","L34" -> CoachDrill("判断·定义对表", "定义判断正确顺序是？", listOf("先通读长定义凭印象选","先抓定义要点（主体/对象/条件/中心语），再逐项对选项、比差异","先看哪个选项最长","先排除带数字的选项"), 1, "先拆定义要点再对表：主体偷换、条件缺失、中心语偏移、问法反转逐项查。", "只比选项差异不回定义，容易反序误判。")
    "L1","L23","L24" -> CoachDrill("言语·二选一决胜", "逻辑填空只剩两个近义词，你先做什么？", listOf("选更熟悉、更高级的那个","回文找照应词和搭配对象，再比两词适用对象与轻重","看哪个在选项里出现次数多","凭语感读一遍顺口就选"), 1, "剩二莫凭感觉选，回文找照应定盘：先点照应成分，再比搭配对象、词义侧重，最后代入复读。", "意思近但对象不合，是二选一最常见的栽法。")
    "L3","L27" -> CoachDrill("言语·排序捆绑", "语句排序第一步怎么做？", listOf("通读一遍凭语感排","比选项定首尾候选，再找指代/关联/关键词复现的捆绑对","先找最长的句子放中间","俗语谚语一定是首句"), 1, "先定头尾比选项，再把指代关联绑成串，最后时间/因果/总分复核整串。", "指代词必须有先行词，关联词必须成对相邻，拆散捆绑必错。")
    "L8","L41" -> CoachDrill("数量·工程三格", "工程题给了小时又给了分钟，第一步？（只限工程题）", listOf("直接列式算","先统一时间单位，再填总量/效率/时间三格列式","先猜整数答案","把提前完工时间当工作时间"), 1, "先统单位再列式，总量除时得效率；多主体效率相加。提前量不是工作时间。", "单位不统一、效率与总量比例倒置，是工程题两大坑。")
    "L13","L14","L21","L22","L61","L62","L63","L64","L65","L66" -> listOf(
        CoachDrill("申论·总括词", "一段材料先列三条做法，最后一句「由此，社区服务更贴心了」。总括词先去哪找？", listOf("只看第一句","先看尾句总述，再回看前文三条是否真支撑它","挑出现次数最多的词就行","自己想一个大词概括"), 1, "分总结构总括先看尾，但位置只是线索：尾句要能罩住前文做法才算总括词，罩不住就组合材料原词。", "总括词不在哪一句，而在哪一层逻辑。首尾句都要验证是否真展开、真支撑。"),
        CoachDrill("申论·变化类", "题干问「概括改革以来的新变化」。你主要写哪部分？", listOf("改革前和改革后各一半","重点写改革之后的新状态，前后对比只在能衬托变化时带一句","只写改革的原因","只写下一步对策"), 1, "问「前后的变化」才前后都写；问「以来/之后的新变化」重点写之后。判错问法，找点全偏。", "变化类先圈时间词：前后、以来、之后、新变化，问什么写什么。")
    )[(seed % 2).toInt().let { if (it < 0) -it else it }]
    else -> null
}
val SHENTI_TYPES = listOf("问题/不足/表现","原因/成因","对策/建议/措施","做法/经验/成效","解释/分析/评价","公文/文章")
val SHENTI_EXPECT = mapOf("L13" to listOf(0,3),"L61" to listOf(0,3),"L14" to listOf(2,5),"L63" to listOf(2),"L64" to listOf(5,2),"L21" to listOf(4),"L62" to listOf(4),"L22" to listOf(5),"L65" to listOf(5),"L66" to listOf(5))
val SHENTI_FIND = listOf("问题句：不足/困难/滞后/缺失/矛盾","原因句：因为/由于/根源/导致","对策句：应/要/建议/采取/建立","做法成效句：采取了…/实现/提升/改善","观点句：认为/说明/表明/评价","立意句：核心观点/分论点/对策落点")
val SHENTI_CMD = listOf("找负面词，一句一问题短语化；不写原因对策。","找因为/由于/根源，原因与问题分栏；不把表现当原因。","找应/要/建议，写谁+做什么；材料没对策就问题反推。","找主体+动作+效果连成链；不堆现象套话。","先表态/释义，再找依据，最后结论；不只抄材料。","先定立意分论点，材料只作论据；公文先看身份格式。")
val SHENTI_OUTPUT = listOf("分条短语：每条前置词+材料原词，不写原因对策","分栏写：问题一栏、原因一栏，不混写","逐条对策：谁+做什么+效果，不空喊口号","做法成效链：主体+动作+效果分条","先表态/释义，再依据，最后结论","先身份格式/立意分论点，材料作论据")
val SHENTI_LIMITS = listOf("对象/主体：谁的事","材料范围：根据哪则","身份/读者：我是谁写给谁","文体/格式","字数/条数/分条")
// v87-v88申论:要素标签/动词句/任务单/查漏8项+材料加工五步3练(原创,同步网页JIAGONG)
val ESSAY_ELEMENT_TAGS = listOf("问题","原因","影响","做法","内容","变化")
val ESSAY_CHECK8 = listOf("任务单对上了：题型没答偏、限定没丢。例：只写做法，就别写问题和对策","要素没错配：只写题干要的部分，成效没误入做法","核心采分点没漏：对照任务单逐部分数过","每点有材料依据：无材料不支持的自行发挥","无同义重复：同类已合并","总括词+具体内容成句，小标题后面有具体做法。例：「完善设施服务。设候车亭」","字数合规：先保要的要素类型全，再删次要点","表达规范、条理清楚")
val JIAGONG_CAUSES = listOf("找不到" to "回材料逐段定位：先找题干要素对应的原句，段首段尾先看。","找错了" to "结合主语语境重判：谁做了什么=做法，结果变化=成效，负面现状=问题。","不会概括" to "先摘材料原词，再压缩：口语案例换规范词，总括词从材料上位词里提。","漏点" to "对照任务单逐部分数采分点，缺哪部分回哪段找。","重复" to "同义合并：意思相同的只留一条，删掉换说法重复的。","答非所问" to "回任务单：只写题干要的部分，多写的整段删。")
data class JiagongProduce(val ask: String, val need: List<List<String>>, val labels: List<String>, val forbid: List<String>, val model: String)
// v139 申论18套材料单源移植:由网页JIAGONG生成,勿手改(改网页后重新生成)
data class JiagongSet(val type: Int, val sub: String, val want: String, val title: String, val mat: String, val demo: String, val q: String, val o: List<String>, val a: Int, val why: String, val wrong: String, val p1: JiagongProduce, val p2: JiagongProduce)
val JIAGONG = listOf(
 JiagongSet(3, "", "做法", "老年助餐", "某社区60岁以上老人占三成，不少独居老人做饭难。社区把闲置房改成助餐点，引入餐饮企业运营，每餐补贴3元；志愿者为行动不便的老人送餐上门。半年后，日均就餐老人从20人增至150人，满意度达95%。", "示范加工一条：定位「把闲置房改成助餐点，引入餐饮企业运营」→提取意思：改造闲置房、企业来运营→转化概括：盘活闲置资源，引入社会力量运营→成句：盘活资源引入运营。改造闲置房为助餐点，引入餐饮企业运营。", "材料里哪句是「成效」，不是做法？", listOf("独居老人做饭难", "每餐补贴3元", "日均就餐老人从20人增至150人", "志愿者送餐上门"), 2, "成效是结果变化（人数增、满意度高）；补贴、送餐是主体做的动作，是做法；做饭难是问题。结合主语语境判，不只看动词。", "做法=谁做了什么，成效=做完变成什么样。人数从20增至150是结果。", JiagongProduce("拼装：把「每餐补贴3元」和「志愿者为行动不便老人送餐上门」拼成一条（管方向的话＋具体做法）。", listOf(listOf("补贴", "补助", "降低"), listOf("送餐", "上门")), listOf("补贴/降成本", "送餐上门"), listOf(), "降低成本、便利特殊老人。每餐补贴3元，志愿者为行动不便老人送餐上门。"), JiagongProduce("拼装合并：闲置房改助餐点、餐饮企业运营——只写做法，不要把成效（150人/满意度）写进来。", listOf(listOf("闲置"), listOf("企业", "社会力量", "运营")), listOf("闲置资源", "企业/社会力量运营"), listOf("150", "满意度", "95%"), "盘活资源引入运营。改造闲置房为助餐点，引入餐饮企业运营。")),
 JiagongSet(3, "", "做法", "垃圾分类", "某小区垃圾混投严重，桶边常堆满厨余垃圾，居民投诉多。物业撤掉楼道垃圾桶，在小区门口设分类投放站，安排督导员早晚值守指导；对正确分类的住户每月发积分换日用品。三个月后，分类准确率从35%升到82%，桶边堆积基本消失。", "示范加工一条：定位「撤掉楼道垃圾桶，设分类投放站」→提取：撤桶、集中设站→转化：优化投放布局→成句：优化投放布局。撤除楼道垃圾桶，集中设置分类投放站。", "材料里哪句是「问题」，不是原因也不是做法？", listOf("垃圾混投严重，桶边堆满厨余垃圾", "分类准确率从35%升到82%", "安排督导员早晚值守指导", "正确分类住户发积分换日用品"), 0, "问题是负面现状；准确率上升是成效；督导值守、积分激励是主体动作，是做法。", "先分清：负面现状=问题，结果变化=成效，谁做了什么=做法。", JiagongProduce("拼装：把「督导员早晚值守指导」和「正确分类发积分换日用品」拼成一条（管方向的话＋具体做法）。", listOf(listOf("督导", "值守", "指导"), listOf("积分", "激励", "奖励")), listOf("督导指导", "积分激励"), listOf(), "加强引导激励。安排督导员值守指导，对正确分类住户给予积分奖励。"), JiagongProduce("拼装合并：撤楼道桶、门口设分类站——只写做法，不要把成效（82%/堆积消失）写进来。", listOf(listOf("撤", "取消"), listOf("投放站", "分类站", "集中")), listOf("撤桶", "集中设站"), listOf("82%", "准确率", "消失"), "优化投放布局。撤除楼道垃圾桶，集中设置分类投放站。")),
 JiagongSet(3, "", "做法", "县域公交", "某县乡镇居民进城办事，班车一天只有两趟，错过就要等半天。县交通局加密班次到每30分钟一趟，开通手机查车小程序显示实时位置，并在乡镇集市口增设停靠站。运行两个月，客流量增长四成，群众投诉量下降六成。", "示范加工一条：定位「加密班次到每30分钟一趟」→提取：增加班次密度→转化：加密班次缩短候车→成句：加密班次。班车加密至每30分钟一趟，缩短候车时间。", "材料里哪句是「成效」？", listOf("班车一天只有两趟", "开通手机查车小程序", "客流量增长四成，投诉下降六成", "集市口增设停靠站"), 2, "客流增、投诉降是结果变化，是成效；加密班次、开小程序、增设站是做法；班车少是问题。", "成效看结果数字变化，做法看主体动作，别混。", JiagongProduce("拼装：把「手机查车显示实时位置」和「集市口增设停靠站」拼成一条（管方向的话＋具体做法）。", listOf(listOf("查车", "实时", "小程序", "信息化"), listOf("停靠站", "站点", "增设")), listOf("信息化查车", "增设站点"), listOf(), "便利乘车。开通手机实时查车，在乡镇集市口增设停靠站。"), JiagongProduce("拼装合并：班次加密到30分钟一趟——只写做法，不要把成效（客流/投诉）写进来。", listOf(listOf("加密", "增加班次", "班次"), listOf("30分钟", "半小时", "候车")), listOf("加密班次", "间隔/候车"), listOf("客流", "投诉", "四成", "六成"), "加密班次。班车加密至每30分钟一趟，缩短候车时间。")),
 JiagongSet(0, "", "问题和原因", "老旧小区停车", "某老旧小区建成于上世纪九十年代，规划车位仅120个，现有车辆超过600辆，居民下班后绕圈找位，消防通道常被占用，投诉不断。车位不足主要因为建设时规划标准低、预留空间少；加之周边单位夜间不对外开放，错时共享一直推不动。社区计划新建立体停车场，并协调单位开放夜间车位。", "示范加工一条：定位「规划车位仅120个，现有车辆超过600辆」→提取意思：车位数量远跟不上车辆→转化概括：车位供需矛盾突出→成句：车位供需矛盾突出。规划车位120个，现有车辆超600辆。", "材料里哪句是「原因」，不是问题也不是对策？", listOf("消防通道常被占用，投诉不断", "建设时规划标准低、预留空间少", "社区计划新建立体停车场", "居民下班后绕圈找位"), 1, "因为后面是成因：规划标准低、预留空间少。通道占用、绕圈找位是问题表现；计划新建是还没做的对策，本题问问题和原因时不写对策。", "问题=负面现状，原因=因为/主要因为后面，对策=计划/应/要做的事。", JiagongProduce("拼装：把「车位120个、车辆超600辆」和「消防通道常被占用」拼成一条问题（管方向的话＋具体表现）。只写问题，不写对策。", listOf(listOf("车位", "供需"), listOf("消防通道", "占用")), listOf("车位供需矛盾", "消防通道被占用"), listOf("立体停车场", "错时共享"), "车位供需矛盾突出。规划车位120个、车辆超600辆，消防通道常被占用。"), JiagongProduce("拼装合并：规划标准低、预留空间少，周边单位夜间不开放——只写原因，不要把对策（新建停车场）写进来。", listOf(listOf("规划标准", "预留"), listOf("夜间", "不开放", "共享")), listOf("规划预留不足", "周边车位未共享"), listOf("立体停车场", "新建"), "规划预留不足且共享未通。建设时规划标准低、预留空间少，周边单位夜间车位未开放共享。")),
 JiagongSet(2, "", "对策", "农村养老助餐", "某镇60岁以上老人占四成，独居老人做饭难、吃饭凑合，子女在外不放心。镇里提出：应依托村级活动室建助餐点，引入餐饮企业运营；要为行动不便老人提供送餐上门；建议把助餐补贴与低保、特困供养衔接，困难老人每餐补贴5元。试运行后日均就餐老人达200人。", "示范加工一条：定位「应依托村级活动室建助餐点，引入餐饮企业运营」→提取意思：用活动室建点、企业运营→转化概括：盘活阵地引入运营→成句：盘活阵地引入运营。依托村级活动室建助餐点，引入餐饮企业运营。", "材料里哪句是「对策」，不是问题也不是成效？", listOf("独居老人做饭难、吃饭凑合", "要为行动不便老人提供送餐上门", "日均就餐老人达200人", "子女在外不放心"), 1, "要+提供送餐是将来要做的建议，是对策；做饭难是问题，200人是试运行后的成效。问对策时只写应/要/建议后面的动作。", "对策看应/要/建议+动作；问题是负面现状，成效是结果数字。", JiagongProduce("拼装：把「依托活动室建助餐点」和「引入餐饮企业运营」拼成一条对策（管方向的话＋具体做法）。", listOf(listOf("活动室", "助餐点"), listOf("企业", "运营")), listOf("依托阵地建点", "引入企业运营"), listOf("200人", "日均"), "盘活阵地引入运营。依托村级活动室建助餐点，引入餐饮企业运营。"), JiagongProduce("拼装合并：送餐上门、困难老人每餐补贴5元——只写对策，不要把成效（200人）写进来。", listOf(listOf("送餐", "上门"), listOf("补贴", "5元")), listOf("送餐上门", "补贴困难老人"), listOf("200人", "日均"), "便利特殊老人并精准补贴。为行动不便老人送餐上门，困难老人每餐补贴5元。")),
 JiagongSet(4, "", "观点和理由", "数字治理", "有人认为，政务服务上网就是把窗口搬到手机上，群众办事自然就方便了。实际上，某市推行一网通办后，80%的事项实现网上办，但老年人不会操作、材料重复提交等问题依然存在；该市随后保留线下帮办窗口，推行材料一次提交、多部门共享，群众跑动次数才真正下降。这说明，数字化只是手段，流程再造和兜底服务跟上，便利才能落到每个人身上。", "示范加工一条：定位「数字化只是手段，流程再造和兜底服务跟上，便利才能落到每个人身上」→提取意思：光上网不够，要改流程、留兜底→转化概括：技术须与流程和兜底配套→成句：数字化只是手段，须以流程再造和兜底服务保障便利落地。", "材料里哪句是作者的「观点」，不是现象也不是做法？", listOf("80%的事项实现网上办", "老年人不会操作、材料重复提交", "数字化只是手段，便利要靠流程再造和兜底服务", "保留线下帮办窗口"), 2, "观点是作者的判断：数字化只是手段。网上办比例是现象，老年人不会操作是问题，保留窗口是做法。综合分析先表态释义，再用材料依据支撑。", "观点看这说明/实际上后面的判断句；数字和做法都是支撑观点的依据。", JiagongProduce("拼装：把观点「数字化只是手段」和理由「老年人不会操作、材料重复提交」拼成一条（先表态，后依据）。", listOf(listOf("数字化", "手段"), listOf("老年人", "重复提交")), listOf("表态：数字化只是手段", "依据：操作与重复提交问题"), listOf(), "数字化只是手段。事项上网后，老年人不会操作、材料重复提交等问题依然存在。"), JiagongProduce("拼装合并：流程再造（一次提交多部门共享）+兜底服务（保留帮办窗口）——写清结论，不要只抄做法。", listOf(listOf("流程", "共享", "一次提交"), listOf("兜底", "帮办")), listOf("流程再造", "兜底服务"), listOf(), "便利落地靠流程再造与兜底服务。材料一次提交多部门共享，并保留线下帮办窗口兜底。")),
 JiagongSet(5, "article", "立意和分论点", "基层治理文章", "某社区把居民议事会开到楼栋里，小事当场议、难事社区吹哨部门报到，停车、漏水等烦心事平均三天办结；另一社区只靠网格员单打独斗，问题积压、投诉居高不下。基层治理的成效，不在于建了多少平台，而在于群众的事有没有人管、管得好不好。把群众组织起来、把部门力量沉下去，治理才有根。", "示范加工一条：定位「把群众组织起来、把部门力量沉下去，治理才有根」→提取意思：靠群众参与+力量下沉→转化概括：共建共治是基层治理的根→成句：基层治理要有根，须组织群众参与、推动力量下沉。", "哪句最适合做文章的「分论点」，不是事例也不是套话？", listOf("停车、漏水等烦心事平均三天办结", "组织群众参与，让居民自己的事自己议", "要努力提升基层治理水平", "网格员单打独斗，投诉居高不下"), 1, "分论点是能统领一段的观点句：组织群众参与。三天办结是论据事例，提升水平是空套话，单打独斗是反面事例。", "分论点=观点句+能展开；事例只能作论据，套话不能作分论点。", JiagongProduce("拼装：分论点「组织群众参与」+论据「议事会开到楼栋、小事当场议」拼成一条（观点在前，例子在后）。", listOf(listOf("组织", "群众", "参与"), listOf("议事会", "楼栋")), listOf("分论点：组织群众参与", "论据：楼栋议事会"), listOf(), "组织群众参与，让居民自己的事自己议。社区把议事会开到楼栋里，小事当场议。"), JiagongProduce("拼装合并：力量下沉（社区吹哨部门报到）+成效落点（烦心事三天办结）——观点带论据，不要只堆事例。", listOf(listOf("下沉", "吹哨", "报到"), listOf("三天", "办结")), listOf("力量下沉", "办结成效"), listOf(), "推动力量下沉，难事有人管。社区吹哨、部门报到，停车漏水等烦心事平均三天办结。")),
 JiagongSet(5, "gongwen", "格式和要点", "社区工作简报", "假如你是社区工作人员，依据材料写一份工作简报，只写主要做法和成效，不超过300字。材料：社区新建两处立体停车场，推行错时共享，协调周边单位夜间开放车位300个；三个月后，夜间停车投诉下降六成，消防通道占用基本消除。", "示范加工一条：定位「新建两处立体停车场，推行错时共享」→提取意思：增建车位+共享存量→转化概括：增建与共享并举→成句：增建与共享并举。新建两处立体停车场，推行错时共享，协调单位夜间开放车位300个。", "写这份简报，动笔前先定什么？", listOf("把背景、问题、原因都写全", "身份是社区工作人员，只写做法和成效，300字内", "格式越复杂越好", "先写自己的感想"), 1, "公文先定任务单：我是谁、写哪几部分、依据哪则材料、字数多少。只写做法和成效是硬限定，多写背景挤占采分点。", "公文不是自由发挥：身份、部分、材料范围、字数四件事先定。", JiagongProduce("拼装：做法条「新建停车场+错时共享开放300个车位」拼成一条（管方向的话＋具体做法）。", listOf(listOf("停车场", "新建"), listOf("共享", "300")), listOf("增建停车场", "错时共享开放车位"), listOf(), "增建与共享并举。新建两处立体停车场，推行错时共享，协调单位夜间开放车位300个。"), JiagongProduce("拼装合并：成效条「投诉下降六成+消防通道占用基本消除」——只写成效，不要混进做法。", listOf(listOf("投诉", "下降"), listOf("消防通道", "消除")), listOf("投诉下降", "通道占用消除"), listOf(), "成效明显。夜间停车投诉下降六成，消防通道占用基本消除。")),
 JiagongSet(4, "", "观点和理由", "乡村振兴", "有人说，乡村振兴就是把村庄建得像城市一样，楼房越高越好。实际上，某村保留田园风貌，发展生态采摘和民宿，村民收入翻番；另一村大拆大建、债台高筑，产业没跟上，年轻人照样外流。这说明，乡村振兴不是复制城市，而是立足乡土资源，把产业做起来、把人留下来。", "示范加工一条：定位「乡村振兴不是复制城市，而是立足乡土资源」→提取意思：不照搬城市，靠本地资源→转化概括：因地制宜发展乡村→成句：乡村振兴不是复制城市，须立足乡土资源因地制宜。", "材料里哪句是作者的「观点」？", listOf("村民收入翻番", "大拆大建、债台高筑", "乡村振兴不是复制城市，而是立足乡土资源", "发展生态采摘和民宿"), 2, "观点是这说明后面的判断；收入翻番是成效，大拆大建是反面现象，采摘民宿是做法。", "观点看判断句，事例和数字都是依据。", JiagongProduce("拼装：观点「不是复制城市」+依据「大拆大建债台高筑、年轻人外流」拼成一条。", listOf(listOf("复制城市", "立足"), listOf("大拆大建", "外流")), listOf("表态：不复制城市", "依据：大拆大建的教训"), listOf(), "乡村振兴不是复制城市。大拆大建债台高筑、产业没跟上，年轻人照样外流。"), JiagongProduce("拼装合并：立足乡土资源（生态采摘民宿）+把人留下来（收入翻番）——结论带依据。", listOf(listOf("乡土", "采摘", "民宿"), listOf("收入", "留")), listOf("立足乡土资源", "产业留人"), listOf(), "立足乡土资源做产业。发展生态采摘和民宿，村民收入翻番、人留了下来。")),
 JiagongSet(5, "article", "立意和分论点", "青年奋斗文章", "航天团队平均年龄33岁，嫦娥探月、北斗组网都有青年挑大梁；乡村教师扎根山区十年，把一批批孩子送出大山；也有人躺平啃老、得过且过。青春的价值不在年纪，而在把个人奋斗融入国家需要。肯吃苦、肯钻研，普通岗位也能干出不普通的成绩。", "示范加工一条：定位「青春的价值不在年纪，而在把个人奋斗融入国家需要」→提取意思：奋斗对接国家需要才有价值→转化概括：个人奋斗融入国家需要→成句：青春有价值，在于把个人奋斗融入国家需要。", "哪句最适合做文章的「分论点」？", listOf("航天团队平均年龄33岁", "肯吃苦肯钻研，普通岗位也能干出不普通的成绩", "要努力奋斗、积极向上", "有人躺平啃老"), 1, "分论点是能统领一段的观点；平均年龄是论据，积极向上是套话，躺平是反面事例。", "分论点=观点句，事例作论据。", JiagongProduce("拼装：分论点「把个人奋斗融入国家需要」+论据「青年挑大梁探月组网」拼成一条。", listOf(listOf("奋斗", "国家需要"), listOf("探月", "北斗", "挑大梁")), listOf("分论点：奋斗融入国家需要", "论据：青年航天"), listOf(), "把个人奋斗融入国家需要。航天团队青年挑大梁，嫦娥探月、北斗组网都有他们的身影。"), JiagongProduce("拼装合并：肯吃苦钻研（乡村教师扎根十年）+普通岗位干出成绩——观点带论据。", listOf(listOf("吃苦", "钻研", "扎根"), listOf("普通岗位", "成绩")), listOf("肯吃苦钻研", "普通岗位出成绩"), listOf(), "肯吃苦、肯钻研，普通岗位也能干出不普通的成绩。乡村教师扎根山区十年，把孩子送出大山。")),
 JiagongSet(5, "gongwen", "格式和要点", "防汛通知", "假如你是县防汛办工作人员，依据材料拟写一份防汛通知，只写工作要求。材料：近期强降雨，河道水位上涨；各乡镇要加强堤坝巡查，发现险情立即上报；学校、敬老院要做好转移安置准备；严禁在河道内游泳、垂钓。", "示范加工一条：定位「各乡镇要加强堤坝巡查，发现险情立即上报」→提取意思：巡查+上报→转化概括：加强巡查及时上报→成句：加强巡查。 各乡镇加强堤坝巡查，发现险情立即上报。", "拟写这份通知，动笔前先定什么？", listOf("把降雨原因写详细", "身份是防汛办，只写工作要求，格式用通知", "先写自己的感想", "把材料全部抄下来"), 1, "公文先定身份、文体、只写哪部分。通知只写工作要求，原因感想不写。", "先定任务单再写，格式服从文体。", JiagongProduce("拼装：要求条「加强堤坝巡查+险情立即上报」拼成一条。", listOf(listOf("巡查", "堤坝"), listOf("险情", "上报")), listOf("加强巡查", "险情上报"), listOf(), "加强巡查及时上报。各乡镇加强堤坝巡查，发现险情立即上报。"), JiagongProduce("拼装合并：转移安置准备（学校敬老院）+严禁河道游泳垂钓——只写要求。", listOf(listOf("转移", "安置"), listOf("严禁", "游泳", "垂钓")), listOf("转移安置", "严禁下河"), listOf(), "做好转移安置、严禁下河。学校敬老院做好转移准备，严禁在河道内游泳垂钓。")),
 JiagongSet(2, "", "对策", "老旧小区加装电梯", "某老旧小区六层楼无电梯，老人上下楼困难。低层住户担心采光和噪音反对，高层住户出资意愿强。社区多次开协调会，按楼层分摊费用，低层少出、政府补贴一部分，选了噪音小的连廊式方案，电梯装了起来，老人出门方便了。", "示范加工一条：定位「多次开协调会，按楼层分摊费用，低层少出」→提取意思：协商+分摊→转化概括：协商分摊费用→成句：协商分摊。 多次开协调会，按楼层分摊、低层少出，化解出资分歧。", "材料里哪句是「对策」？", listOf("老人上下楼困难", "低层住户担心采光反对", "按楼层分摊费用，低层少出，政府补贴一部分", "老人出门方便了"), 2, "对策是怎么办：分摊+补贴。上下楼困难是问题，反对是阻力，方便了是成效。", "对策看做法动词，问题成效都不是对策。", JiagongProduce("拼装：对策「协商分摊」+原词「协调会、按楼层分摊、低层少出」拼成一条。", listOf(listOf("协商", "协调会"), listOf("分摊", "低层少出")), listOf("开协调会协商", "按楼层分摊"), listOf(), "协商分摊化解分歧。多次开协调会，按楼层分摊费用、低层少出。"), JiagongProduce("拼装合并：政府补贴一部分+选噪音小的连廊式方案——只写对策，不要写成效。", listOf(listOf("补贴"), listOf("连廊", "噪音")), listOf("政府补贴", "连廊式方案"), listOf("方便了"), "补贴与方案兼顾。政府补贴一部分，选噪音小的连廊式方案，照顾低层采光。")),
 JiagongSet(3, "", "做法", "乡村道路养护", "某乡多条村道坑洼，雨天积水，村民出行不便。乡里把道路养护纳入村规民约，每村设一名养护员每月巡查；对破损路段实行小修包干、限时修复，修复情况在村务公开栏公示。一年后，村道完好率明显提升，村民投诉大幅减少。", "示范加工一条：定位「每村设一名养护员每月巡查」→提取意思：专人定期巡查→转化概括：专人巡查养护→成句：专人巡查养护。每村设一名养护员，每月巡查村道。", "材料里哪句是「成效」，不是做法？", listOf("村道坑洼，雨天积水", "每村设一名养护员每月巡查", "村道完好率明显提升，投诉大幅减少", "修复情况在公开栏公示"), 2, "完好率提升、投诉减少是结果变化，是成效；设养护员、公示是主体做的动作，是做法；坑洼积水是问题。", "做法=谁做了什么，成效=做完变成什么样。", JiagongProduce("拼装：把「纳入村规民约」和「每村设养护员每月巡查」拼成一条（管方向的话＋具体做法）。", listOf(listOf("村规民约", "制度"), listOf("养护员", "巡查")), listOf("纳入村规民约", "专人巡查"), listOf(), "建章立制、专人巡查。将道路养护纳入村规民约，每村设一名养护员每月巡查。"), JiagongProduce("拼装合并：小修包干限时修复+公开栏公示——只写做法，不要把成效写进来。", listOf(listOf("包干", "限时修复", "小修"), listOf("公示", "公开栏")), listOf("小修包干限时修复", "公示监督"), listOf("完好率", "投诉大幅减少"), "包干修复、公示监督。对破损路段实行小修包干、限时修复，修复情况在村务公开栏公示。")),
 JiagongSet(0, "", "问题和原因", "基层窗口排队", "某镇便民服务中心窗口少、业务杂，群众办事常要排长队，有时跑两三趟还办不完。究其原因，一是工作人员对多项业务不熟练，办理速度慢；二是线上预约渠道宣传不到位，多数群众仍扎堆到现场；三是部门之间数据不共享，材料要重复提交。", "示范加工一条：定位「窗口少、业务杂，群众办事常要排长队」→提取意思：窗口不足导致排队→转化概括：窗口供给不足→成句：窗口供给不足。窗口少、业务杂，群众办事常排长队、多次跑。", "材料里哪句是「原因」，不是问题？", listOf("群众办事常要排长队", "跑两三趟还办不完", "部门之间数据不共享，材料重复提交", "窗口少、业务杂"), 2, "数据不共享是造成重复提交、跑多趟的成因；排长队、跑多趟是问题表现。", "问题是负面现状，原因是为什么会这样。", JiagongProduce("拼装：把「排长队」和「跑两三趟办不完」拼成一条问题（管方向的话＋具体表现）。只写问题。", listOf(listOf("排队", "排长队"), listOf("多趟", "两三趟", "办不完")), listOf("排队等候", "多次跑办不完"), listOf(), "办事等候久、跑动多。群众办事常排长队，有时跑两三趟还办不完。"), JiagongProduce("拼装合并：业务不熟练办理慢+线上预约宣传不到位——只写原因。", listOf(listOf("不熟练", "办理慢", "速度慢"), listOf("预约", "宣传不到位")), listOf("人员业务不熟", "线上预约推广不足"), listOf(), "人员与渠道双短板。工作人员对多项业务不熟练、办理速度慢，线上预约渠道宣传不到位，群众仍扎堆现场。")),
 JiagongSet(2, "", "对策", "社区托育", "某社区双职工家庭多，3岁以下婴幼儿照护难，家长反映托育机构少、收费高。社区提出：应盘活社区闲置用房改建托育点，引入专业机构运营；对低收入家庭发放托育补贴，并培训社区育婴员就近就业，缓解照护压力。", "示范加工一条：定位「应盘活社区闲置用房改建托育点，引入专业机构运营」→提取意思：用闲置房建点、专业运营→转化概括：盘活资源专业运营→成句：盘活资源引入运营。盘活社区闲置用房改建托育点，引入专业机构运营。", "材料里哪句是「对策」，不是问题？", listOf("3岁以下婴幼儿照护难", "托育机构少、收费高", "对低收入家庭发放托育补贴", "双职工家庭多"), 2, "发放补贴是怎么办，是对策；照护难、机构少收费高是问题。", "对策看应/要/建议后面的动作。", JiagongProduce("拼装：对策「盘活闲置用房建托育点」+「引入专业机构运营」拼成一条。", listOf(listOf("闲置", "托育点"), listOf("专业机构", "运营")), listOf("盘活闲置用房建点", "引入专业机构运营"), listOf(), "盘活资源引入运营。盘活社区闲置用房改建托育点，引入专业机构运营。"), JiagongProduce("拼装合并：低收入家庭托育补贴+培训育婴员就近就业——只写对策。", listOf(listOf("补贴", "低收入"), listOf("育婴员", "培训")), listOf("补贴低收入家庭", "培训育婴员"), listOf(), "补贴与培训并举。对低收入家庭发放托育补贴，培训社区育婴员就近就业。")),
 JiagongSet(4, "", "观点和理由", "算法推荐", "有人认为，算法推荐越精准，获取信息就越方便。实际上，长期只看算法推送的同类内容，视野会越来越窄，还容易被情绪化标题牵着走。平台应优化推荐规则、增加多元内容供给，用户也要主动检索、交叉验证，技术便利才能真正服务于人的判断。", "示范加工一条：定位「技术便利才能真正服务于人的判断」→提取意思：便利不能替代判断→转化概括：便利服从判断→成句：算法便利不能替代人的判断。平台优化规则、用户主动验证，便利才服务于判断。", "材料里哪句是作者的「观点」，不是现象？", listOf("长期只看同类内容，视野越来越窄", "容易被情绪化标题牵着走", "技术便利才能真正服务于人的判断", "算法推荐越精准越方便"), 2, "观点是作者的判断：便利要服务于人的判断；视野变窄、被标题牵着走是现象依据。", "观点句带判断，现象句只描述发生了什么。", JiagongProduce("拼装：把观点「便利不能替代判断」和理由「视野变窄、被情绪化标题牵着走」拼成一条（先表态，后依据）。", listOf(listOf("便利", "判断"), listOf("视野", "标题")), listOf("表态：便利不替代判断", "依据：视野变窄"), listOf(), "算法便利不能替代人的判断。长期只看同类推送，视野越来越窄，还容易被情绪化标题牵着走。"), JiagongProduce("拼装合并：平台优化推荐规则+用户主动检索交叉验证——写清结论。", listOf(listOf("推荐规则", "多元"), listOf("主动检索", "交叉验证")), listOf("平台优化规则", "用户主动验证"), listOf(), "平台与用户共同纠偏。平台优化推荐规则、增加多元供给，用户主动检索、交叉验证。")),
 JiagongSet(5, "gongwen", "格式和要点", "志愿者招募启事", "假如你是社区工作人员，依据材料写一份志愿者招募启事，只写招募条件和报名方式。材料：社区拟招募助老志愿者20名，要求身体健康、每周能服务2小时；报名可到社区服务站登记，或拨打服务站电话报名，报名截止到本月底。", "示范加工一条：定位「要求身体健康、每周能服务2小时」→提取意思：健康+时间条件→转化概括：招募条件明确→成句：招募条件。身体健康，每周能服务2小时。", "写这份启事，动笔前先定什么？", listOf("把社区历史写详细", "身份是社区工作人员，只写招募条件和报名方式", "先写自己的感想", "把材料全部抄下来"), 1, "公文先定身份和只写哪几部分：条件+报名方式，多写不加分。", "只写哪几部分是硬限定。", JiagongProduce("拼装：条件条「招募20名+身体健康每周2小时」拼成一条。", listOf(listOf("20名", "招募"), listOf("健康", "2小时")), listOf("招募人数", "健康与时间条件"), listOf(), "招募条件。拟招募助老志愿者20名，要求身体健康、每周能服务2小时。"), JiagongProduce("拼装合并：服务站登记或电话报名+截止本月底——只写报名方式。", listOf(listOf("登记", "电话"), listOf("截止", "本月底")), listOf("报名渠道", "报名截止"), listOf(), "报名方式。可到社区服务站登记或拨打服务站电话报名，截止到本月底。")),
 JiagongSet(5, "article", "立意和分论点", "工匠精神文章", "某车间老师傅三十年只做一件事，把零件精度做到头发丝的十分之一；年轻技工跟着他学，不只学手艺，更学把小事做透的耐心。企业也为技能人才开辟晋升通道，让肯钻研的人有奔头。把平凡岗位做到极致，靠的是专注、坚持和制度托举。", "示范加工一条：定位「把平凡岗位做到极致，靠的是专注、坚持和制度托举」→提取意思：极致来自专注坚持+制度→转化概括：专注坚持成匠心→成句：工匠精神贵在专注坚持。把平凡岗位做到极致，靠专注、坚持和制度托举。", "哪句最适合做文章的「分论点」，不是事例也不是套话？", listOf("老师傅三十年只做一件事", "专注坚持，把平凡岗位做到极致", "要大力弘扬工匠精神", "零件精度做到头发丝的十分之一"), 1, "分论点是观点句：专注坚持做到极致；三十年、精度是事例，口号是套话。", "分论点要能领起一段论证，事例只作论据。", JiagongProduce("拼装：分论点「专注坚持做到极致」+论据「老师傅三十年磨精度」拼成一条（观点在前，例子在后）。", listOf(listOf("专注", "坚持", "极致"), listOf("三十年", "精度", "老师傅")), listOf("分论点：专注坚持", "论据：老师傅磨精度"), listOf(), "专注坚持，把平凡岗位做到极致。老师傅三十年只做一件事，把零件精度做到头发丝的十分之一。"), JiagongProduce("拼装合并：制度托举（晋升通道）+肯钻研有奔头——观点带论据。", listOf(listOf("晋升", "通道", "制度"), listOf("钻研", "奔头")), listOf("制度托举", "钻研有奔头"), listOf(), "制度托举让匠心有奔头。企业为技能人才开辟晋升通道，让肯钻研的人有奔头。")),
)
val KG_SYN: Map<String, List<String>> = mapOf(
    "补贴/降成本" to listOf("少收", "少付", "减负", "补助", "便宜", "降价", "帮着出", "出钱帮"),
    "送餐上门" to listOf("送饭", "送到家", "把饭送", "送餐到", "上门送", "送到老人家"),
    "闲置资源" to listOf("空房子", "空着的屋子", "空房", "没人用的", "闲置房", "空置"),
    "企业/社会力量运营" to listOf("公司来管", "公司经营", "外面公司", "请人来管", "社会力量", "企业来", "公司来经营"),
    "督导指导" to listOf("有人教", "在旁边教", "指导", "盯着分", "教大家分", "值守"),
    "积分激励" to listOf("攒分", "换东西", "奖励", "给积分", "换日用品", "激励"),
    "撤桶" to listOf("拿走", "撤掉", "撤除", "去掉楼道", "楼道里的桶全"),
    "集中设站" to listOf("统一放", "集中放", "分类箱", "投放站", "分类站", "门口统一"),
    "信息化查车" to listOf("看车到哪", "手机上能看", "查车", "实时位置", "小程序"),
    "增设站点" to listOf("添了上车", "新增站点", "多设站", "增设", "添了站", "上车的地方"),
    "加密班次" to listOf("发得更密", "车次变多", "班次变密", "多发车", "加密", "一班接一班"),
    "间隔/候车" to listOf("半个钟头", "半小时", "等车不用", "候车", "间隔", "三十分钟"),
    "车位供需矛盾" to listOf("停车的地方太少", "车位太少", "没地方停", "停不下", "车多位少", "供需"),
    "消防通道被占用" to listOf("救火的路", "消防通道", "被堵住", "通道被占", "堵住通道"),
    "规划预留不足" to listOf("没留够", "预留不够", "规划标准低", "当初没留", "留的地方少"),
    "周边车位未共享" to listOf("不让居民停", "不对外开放", "未开放", "不开放", "没共享", "空着的位置也不让"),
    "依托阵地建点" to listOf("活动屋子", "活动室", "办食堂", "建助餐点", "用村里的"),
    "引入企业运营" to listOf("公司来经营", "企业运营", "请做饭的公司", "公司经营", "引入企业"),
    "补贴困难老人" to listOf("少付", "补助", "困难的每顿", "补贴", "帮困难老人"),
    "表态：数字化只是手段" to listOf("不等于就方便", "只是手段", "搬到网上不等于", "光上网不够", "数字化只是"),
    "依据：操作与重复提交问题" to listOf("不会用手机", "交好几遍", "重复提交", "不会操作", "材料交"),
    "流程再造" to listOf("流程改顺", "改顺流程", "一次提交", "各部门都能看", "共享", "流程再造"),
    "兜底服务" to listOf("留人帮忙", "线下也要留", "帮办", "兜底", "帮忙办"),
    "分论点：组织群众参与" to listOf("大家一起商量", "居民先议", "群众参与", "组织群众", "一起议"),
    "论据：楼栋议事会" to listOf("楼里就能开会", "议事会", "楼栋", "当场定", "开到楼"),
    "力量下沉" to listOf("下来帮忙", "力量下沉", "部门就到", "沉下去", "喊一声部门"),
    "办结成效" to listOf("几天就能解决", "三天办结", "办结", "很快解决", "难事有人管"),
    "增建停车场" to listOf("新修", "多层停车", "立体停车场", "新建停车", "修了两处"),
    "错时共享开放车位" to listOf("借用", "空着的位置", "错时共享", "开放车位", "三百个", "300个"),
    "投诉下降" to listOf("抱怨少了", "投诉少了", "投诉下降", "抱怨少", "少了一大半"),
    "通道占用消除" to listOf("不再被堵", "占用消除", "通道畅通", "基本消除", "不堵了"),
    "表态：不复制城市" to listOf("不能照着城里", "不是复制城市", "不照搬城市", "别学城市", "不复制"),
    "依据：大拆大建的教训" to listOf("拆了重建", "欠一屁股债", "债台高筑", "大拆大建", "往外跑", "外流"),
    "立足乡土资源" to listOf("山水田园", "乡土", "采摘", "民宿", "本地资源", "靠村里自己"),
    "产业留人" to listOf("挣得多了", "收入翻番", "愿意留下来", "留下来", "人留"),
    "分论点：奋斗融入国家需要" to listOf("国家最需要", "融入国家", "奋斗", "国家需要", "使在国家"),
    "论据：青年航天" to listOf("探月", "卫星组网", "挑大梁", "打头阵", "北斗"),
    "肯吃苦钻研" to listOf("能吃苦", "肯下功夫", "钻研", "扎根", "吃苦"),
    "普通岗位出成绩" to listOf("平凡的活儿", "普通岗位", "大成绩", "不普通的成绩", "做出成绩"),
    "加强巡查" to listOf("盯紧河堤", "多转几圈", "巡查", "巡逻", "查堤坝"),
    "险情上报" to listOf("马上报告", "立即上报", "危险马上", "险情", "报告"),
    "转移安置" to listOf("挪到安全", "转移", "安置", "提前准备把人", "疏散"),
    "严禁下河" to listOf("不许游泳", "严禁", "禁止下河", "不许下河", "游泳钓鱼"),
    "开协调会协商" to listOf("坐下来商量", "协商", "协调会", "商量", "开会商量"),
    "按楼层分摊" to listOf("住得高的多出", "低的少出", "分摊", "按楼层", "多出一点"),
    "政府补贴" to listOf("公家再帮", "政府出", "补贴", "公家出钱", "帮着出一部分"),
    "连廊式方案" to listOf("带走廊", "连廊", "声音小", "噪音小", "不挡光"),
    "纳入村规民约" to listOf("村里的规矩", "村规民约", "写进村规", "规矩里", "制度"),
    "专人巡查" to listOf("安排一个人", "养护员", "每月去看", "巡查", "专人看"),
    "小修包干限时修复" to listOf("包给人", "限期修好", "包干", "限时修复", "坏了就修"),
    "公示监督" to listOf("公告墙", "公示", "贴在", "公开栏", "给大家看"),
    "排队等候" to listOf("等很久", "排长队", "排队", "等候久", "挤到现场"),
    "多次跑办不完" to listOf("来回跑", "跑好几回", "办不完", "多趟", "没办成"),
    "人员业务不熟" to listOf("不熟悉", "业务不熟", "办得慢", "不熟练", "速度慢"),
    "线上预约推广不足" to listOf("约号", "宣传开", "预约", "宣传不到位", "网上先约"),
    "盘活闲置用房建点" to listOf("空着的屋子", "闲置", "改成带娃", "托育点", "空房改"),
    "引入专业机构运营" to listOf("懂行的人来管", "专业机构", "请人来管", "机构运营", "专业的人"),
    "补贴低收入家庭" to listOf("收入低的给", "补助", "低收入", "补贴", "给点补助"),
    "培训育婴员" to listOf("学带娃", "育婴员", "培训", "教社区里的人", "就近上岗"),
    "表态：便利不替代判断" to listOf("不能替人自己想", "不能替代", "不替代判断", "替不了判断", "便利不能"),
    "依据：视野变窄" to listOf("眼界会变窄", "视野变窄", "带偏", "标题", "一类东西"),
    "平台优化规则" to listOf("改推送的规矩", "推荐规则", "优化规则", "多给不一样", "多元"),
    "用户主动验证" to listOf("自己查", "多方对一对", "主动检索", "交叉验证", "自己核对"),
    "招募人数" to listOf("二十位", "20名", "招募", "二十名", "招二十"),
    "健康与时间条件" to listOf("身子骨要好", "身体健康", "两个钟头", "2小时", "每星期能来"),
    "报名渠道" to listOf("填表", "打电话", "登记", "电话报名", "服务站填"),
    "报名截止" to listOf("月底截止", "截止", "本月底", "这个月月底", "报名到"),
    "分论点：专注坚持" to listOf("一门心思", "专注", "坚持", "做到最好", "做到极致"),
    "论据：老师傅磨精度" to listOf("几十年", "三十年", "磨一个零件", "老师傅", "精度"),
    "制度托举" to listOf("上升的路", "晋升通道", "制度托举", "留上升", "通道"),
    "钻研有奔头" to listOf("有盼头", "有奔头", "肯下功夫", "钻研", "盼头"),
)
// v139 申论出口判分(与网页kgJudgeExitWrite同规则同阈值):同义扩表+残留成句+极性+重复+套话+cover6
val KG_GENERIC = listOf("是好的","也是好的","很重要","是抓手","是方向","是问题","也是问题","是原因","也是原因","是观点","也是依据","是依据","统筹","推进","落实","加强","认真","大家感受都要照顾好","事情要","方方面面","各个环节","越努力越好","要努力","提升水平","效果很好","大家都很满意","日子越过越好","以人民为中心","久久为功","问题导向","落地见效","获得感","幸福感","安全感","高质量发展","新发展理念","守正创新","担当作为","真抓实干","凝心聚力","砥砺前行","不忘初心","牢记使命")
val KG_CLICHE = listOf("以人民为中心","久久为功","问题导向","落地见效","获得感","幸福感","安全感","高质量发展","新发展理念","守正创新","担当作为","真抓实干","凝心聚力","砥砺前行","不忘初心","牢记使命","努力提升","越努力越好","大家都很满意","日子越过越好","水平不断提高","迈上新台阶","谱写新篇章","开创新局面")
val KG_VERBS = listOf("把","被","给","让","使","通过","采取","建立","完善","推进","推行","实行","开展","提供","发放","培训","巡查","公示","补贴","运营","经营","解决","缓解","提升","减少","增加","降低","改善","导致","造成","因为","由于","靠","做到","安排","给予","优化","撤除","设置","值守","指导","奖励","新建","协调","开放","共享","验证","检索","纳入","盘活","引入","组织","推动","坚持","专注","招募","登记","报名","改造","送餐","分摊","协商","选择","保留","发展","留住","扎根","修复","预约","宣传","提交","办理","照护","改建","就业","推荐","供给","判断","晋升","钻研","服务","参与","缺少","不足","困难","存在","面临","出现","发生","需要","应当","应该","建议","要求","增长","下降","消失","方便","增至","覆盖","加密","缩短","开通","增设","便利","化解","照顾","议事","吹哨","报到","办结","下沉","奋斗","融入","吃苦","上报","转移","安置","严禁","消除","占用","改成","拿走","教","攒","换","看","添","等","堵","留","商量","出","盯","转","报告","挪","写","包","贴","跑","约","带","查","磨","做","选","定","改","建","设","开","办","管","治","收","付","送","停","借","修","学","想","议","喊","到","挣","盖","欠")
data class KgExitResult(val ok: Boolean, val msg: String, val copyOnly: Boolean = false,
                        val forbid: List<String> = emptyList())
fun kgGroups(jg: JiagongSet): Pair<List<List<String>>, List<String>> {
    val groups = mutableListOf<List<String>>(); val labels = mutableListOf<String>()
    for (pr in listOf(jg.p1, jg.p2)) {
        for ((gi, g) in pr.need.withIndex()) {
            val words = g.toMutableList()
            for (w in KG_SYN[pr.labels[gi]] ?: emptyList()) if (w !in words) words.add(w)
            groups.add(words); labels.add(pr.labels[gi])
        }
    }
    return groups to labels
}
fun kgCover6(txt: String, mat: String): Double {
    fun strip(x: String) = x.filter { it !in " \u3000，。；：、？！「」《》,.!?;:\"'()（）【】" }
    val nt = strip(txt); val nm = strip(mat)
    if (nt.length < 12) return 0.0
    var covered = 0; var i = 0
    while (i < nt.length) {
        var found = 0
        var len = minOf(12, nt.length - i)
        while (len >= 6) {
            if (nm.contains(nt.substring(i, i + len))) { found = len; break }
            len--
        }
        if (found > 0) { covered += found; i += found } else i++
    }
    return covered.toDouble() / nt.length
}
data class KgExitPoint(val label: String, val mat: String, val syn: List<String>)
fun kgExitPoints(jg: JiagongSet): List<KgExitPoint> {
    val (groups, labels) = kgGroups(jg)
    val sents = jg.mat.split(Regex("[。；]")).map { it.trim() }.filter { it.isNotEmpty() }
    return labels.mapIndexed { i, label ->
        var need: List<String> = emptyList()
        for (pr in listOf(jg.p1, jg.p2)) for ((gi, lb) in pr.labels.withIndex())
            if (lb == label) need = pr.need[gi]
        val mat = sents.firstOrNull { s -> need.any { s.contains(it) } }
            ?: sents.firstOrNull { s -> groups[i].any { s.contains(it) } }
            ?: sents.firstOrNull() ?: ""
        KgExitPoint(label, mat, (KG_SYN[label] ?: emptyList()).take(2))
    }
}
// v139改二轮 出口降格(与网页同口径):三闸只拦明显堆词/重复/抄材料/套话/太短;采分点由学生逐点自查,完成只算自查未验证
fun kgJudgeExitWrite(txt0: String, jg: JiagongSet): KgExitResult {
    val txt = txt0.trim()
    val (groups, labels) = kgGroups(jg)
    val clauses = txt.split(Regex("[。；;\n]")).map { it.trim() }.filter { it.length >= 2 }
    val seen = mutableSetOf<String>(); var dup = ""
    for (c in clauses) {
        val n = c.filter { it !in " \u3000，。；：、？！" }
        if (n.length >= 8 && n in seen && dup.isEmpty()) dup = c
        seen.add(n)
    }
    val exempt = listOf("不开放","不会","不熟练","不到位","不便","不足","不复制","不能替代","不替代","不等于","不照搬","不挡光","不堵","不许","不是复制","不能照着","没留够","没共享","没办成","没宣传","不熟悉","不让居民停","不再被堵")
    val reversed = mutableListOf<String>()
    for ((gi, words) in groups.withIndex()) {
        var rev = false
        for (w in words) {
            var idx = txt.indexOf(w)
            while (idx >= 0) {
                val segStart = maxOf(txt.lastIndexOf('。', idx - 1), txt.lastIndexOf('；', idx - 1),
                    txt.lastIndexOf('，', idx - 1), txt.lastIndexOf('\n', idx - 1))
                var win = txt.substring(maxOf(segStart + 1, idx - 8), idx)
                for (e in exempt) win = win.replace(e, "")
                if (listOf("不要","不再","取消","停止","关掉","禁止","别再","不用").any { win.contains(it) }) rev = true
                idx = txt.indexOf(w, idx + 1)
            }
        }
        if (rev) reversed.add(labels[gi])
    }
    fun fail(problem: String, copyOnly: Boolean = false) = KgExitResult(false, problem, copyOnly)
    if (txt.length < 12) return fail("太短了：现在${txt.length}字，至少写成一整句（谁做了什么/是什么情况），简短但完整就行，不用凑字数。")
    if (dup.isNotEmpty()) return fail("「$dup」这句重复了，意思相同的话只留一句，删掉重复的那句，空出来的地方补别的点。")
    if (kgCover6(txt, jg.mat) > 0.92)
        return fail("和材料原文重合太多，像整段照抄。保留给分原词，句式自己组织：划原句、删一删、再拼成自己的话。这次不算失败次数，改完再交。", true)
    val segments = txt.split(Regex("[，。；;\n]"))
    val cram = segments.any { seg ->
        groups.count { g -> g.any { seg.contains(it) } } >= 4 && KG_VERBS.none { seg.contains(it) } }
    val dunhao = clauses.any { c -> c.count { it == '、' } >= 5 }
    if (cram || dunhao) return fail("给分词堆在一起串词了，不成句。分条写：一个点一句完整的话，写清谁做了什么。")
    val clicheN = KG_CLICHE.count { txt.contains(it) }
    if (clicheN >= 3) {
        var detail = 0
        if (txt.any { it.isDigit() }) detail++
        if (listOf("社区","物业","政府","企业","志愿者","乡镇","部门","平台","用户","学校","村","县","老人","居民","群众","住户","村民","青年","老师傅","窗口","单位").any { txt.contains(it) }) detail++
        var stripped = txt
        for (w in listOf("推进","落实","加强","提升")) stripped = stripped.replace(w, "")
        if (KG_VERBS.any { stripped.contains(it) }) detail++
        if (detail < 2) return fail("套话太多、具体内容太少。把口号换成材料里的具体事：谁做了什么、数字是多少。")
    }
    var dupHint = ""
    outer@ for (a in clauses.indices) for (b in clauses.indices) {
        if (b <= a) continue
        val shared = groups.count { g -> g.any { clauses[a].contains(it) } && g.any { clauses[b].contains(it) } }
        if (shared >= 2) { dupHint = "有两句在说同一件事（换说法重复），意思相同只留一句。"; break@outer }
    }
    val forb = (jg.p1.forbid + jg.p2.forbid).filter { txt.contains(it) }
    val warns = mutableListOf<String>()
    if (reversed.isNotEmpty()) warns.add("注意：「${reversed.joinToString("、")}」你写成了不要/取消，和材料原意反了——自查时对照原句，改回来再点「写了」。")
    if (forb.isNotEmpty()) warns.add("写串提示：把不该写的「${forb.joinToString("、")}」删掉，只写${jg.want}。")
    if (dupHint.isNotEmpty()) warns.add(dupHint)
    var msg = "没明显堆词、重复或抄材料。下一步逐个采分点对照自查：系统不凭词表判你写没写（换同义说法也算写了），你对照材料原句自己点「写了/没写」。自查完成只算出口自查，未验证会写，复测和智能批改才查真水平。"
    if (warns.isNotEmpty()) msg += "\n" + warns.joinToString("\n")
    return KgExitResult(true, msg, forbid = forb)
}
fun jiagongSet(seed: Long, lessonId: String = "", alt: Boolean = false): JiagongSet {
    // v139 与网页jiagongSet同选题:按课题型选池,alt=出口换新材料(与课内不同套)
    val primary = (SHENTI_EXPECT[lessonId] ?: listOf(3)).first()
    var pool = JIAGONG.filter { it.type == primary || (primary == 0 && it.type == 3) }
    if (primary == 5) {
        val subW = if (lessonId == "L64") "gongwen" else "article"
        val sp = pool.filter { it.sub == subW }
        if (sp.isNotEmpty()) pool = sp
    }
    if (pool.isEmpty()) pool = JIAGONG
    val ln = lessonId.drop(1).toIntOrNull() ?: 0
    val baseIdx = (kotlin.math.abs(seed + ln * 3L) % pool.size).toInt()
    if (!alt) return pool[baseIdx]
    var altIdx = ((baseIdx + 1 + kotlin.math.abs(seed) % maxOf(1, pool.size - 1)) % pool.size).toInt()
    if (pool.size > 1 && altIdx == baseIdx) altIdx = (baseIdx + 1) % pool.size
    return pool[altIdx]
}
fun judgeProduce(txt: String, p: JiagongProduce, mat: String = ""): Pair<Boolean, String> {
    // v139 加工练判分与网页同口径:同义扩表+否定极性,删密度闸
    val t = txt.trim()
    if (t.length < 12) return false to "太短：写成管方向的话+具体内容，至少12字。"
    if (t.length > 80) return false to "太长：压缩到80字内，删口语和重复。"
    val forb = p.forbid.filter { t.contains(it) }
    if (forb.isNotEmpty())
        return false to "写串了：把不该写的「" + forb.joinToString("、") + "」删掉，只写本题要的部分。"
    val miss = mutableListOf<String>()
    for ((i, group) in p.need.withIndex()) {
        val words = group.toMutableList()
        for (w in KG_SYN[p.labels[i]] ?: emptyList()) if (w !in words) words.add(w)
        val hit = words.any { w ->
            val idx = t.indexOf(w)
            if (idx < 0) false else {
                var win = t.substring(maxOf(0, idx - 8), idx)
                for (e in listOf("不开放","不会","不熟练","不到位","不便","不足","不许"))
                    win = win.replace(e, "")
                listOf("不要","不再","取消","停止","别").none { win.contains(it) }
            }
        }
        if (!hit) miss.add(p.labels[i])
    }
    if (miss.isNotEmpty())
        return false to "还缺给分小点：" + miss.joinToString("、") +
            "。把材料原词填进你那句，或换个说法写清这件事，不用整句照抄。"
    return true to "给分小点齐了。"
}

// ===== 申论P0:二稿召回/诊断/证据账本聚合(只读现有状态,不新造评分) =====
fun essayDayKey(d: String): Int {
    val a = d.split("-")
    return if (a.size == 3) (a[0].toIntOrNull() ?: 0) * 10000 +
        (a[1].toIntOrNull() ?: 0) * 100 + (a[2].toIntOrNull() ?: 0) else Int.MAX_VALUE
}
fun essayDueEntries(store: Store): List<JSONObject> =
    (0 until store.essayDue.length()).mapNotNull { store.essayDue.optJSONObject(it) }
        .filter { it.optString("id").isNotEmpty() }
        .sortedBy { essayDayKey(it.optString("due")) }
fun essayDueToday(store: Store): List<JSONObject> =
    essayDueEntries(store).filter { essayDayKey(it.optString("due")) <= essayDayKey(webDay()) }
// 证据账本:遍历 aiGrades.pointsCheck 按 status 汇总,unknown 单列不算 miss
data class EssayLedger(val hit: Int, val partial: Int, val miss: Int, val unknown: Int,
                       val recentMiss: List<Triple<String, String, String>>)
fun essayLedger(store: Store): EssayLedger {
    var hit = 0; var partial = 0; var miss = 0; var unknown = 0
    val misses = mutableListOf<Triple<String, String, String>>()
    store.aiGrades.entries.sortedByDescending { it.key }.forEach { (id, gj) ->
        val pcs = try { JSONObject(gj).optJSONArray("pointsCheck") } catch (e: Exception) { null }
            ?: return@forEach
        for (i in 0 until pcs.length()) {
            val pc = pcs.optJSONObject(i) ?: continue
            when (pc.optString("status")) {
                "hit" -> hit++
                "partial" -> { partial++
                    misses += Triple(id, pc.optString("point"), pc.optString("fix")) }
                "miss" -> { miss++
                    misses += Triple(id, pc.optString("point"), pc.optString("fix")) }
                else -> unknown++
            }
        }
    }
    return EssayLedger(hit, partial, miss, unknown, misses.take(3))
}
// D1:六类辨析已有记录(teach5.liulei同构字段,网页/iOS写入后同步可见;
// 本机一对一带练liuleiPick只记选对,作兜底计数)。返回展示文案,无记录为空串。
fun essayLiuleiRecordText(store: Store): String {
    val li = store.teach5.optJSONObject("liulei")
    val total = li?.optInt("total") ?: 0
    if (total > 0) return "已记录 $total 句 · 对 ${li?.optInt("correct") ?: 0}"
    var ok = 0
    val coach = store.teach5.optJSONObject("coach")
    coach?.keys()?.forEach { lid ->
        val lp = coach.optJSONObject(lid)?.optJSONObject("liuleiPick") ?: return@forEach
        lp.keys().forEach { k ->
            val idx = k.toIntOrNull() ?: -1
            if (idx in LIULEI.indices && lp.optInt(k) == LIULEI[idx].type) ok++
        }
    }
    return if (ok > 0) "一对一带练已选对 $ok 句" else ""
}
// 能力诊断一句+一个对症动作(D1):kind=liulei直达六类步/essay直达审题步/due直达题目(arg=id)
// 优先级与网页一致:六类错因 > 到期二稿 > 漏点/审题弱项 > 无数据 > 保持
data class EssayDiag(val text: String, val action: String, val kind: String,
                     val arg: String = "")
fun essayDiagnosis(store: Store): EssayDiag {
    val li = store.teach5.optJSONObject("liulei")
    val byType = li?.optJSONObject("byType")
    var worstType = ""; var worstN = 0
    byType?.keys()?.forEach { k ->
        val b = byType.optJSONObject(k) ?: return@forEach
        val wrongN = b.optInt("n") - b.optInt("ok")
        if (wrongN > worstN) { worstN = wrongN; worstType = k }
    }
    if (worstN >= 2) {
        val name = worstType.toIntOrNull()?.let {
            LIULEI_TYPES.getOrNull(it) } ?: worstType
        return EssayDiag("六类辨析里「$name」错了 $worstN 次，先把这一类分清再写。",
            "去六类辨析短训「$name」", "liulei")
    }
    val due = essayDueToday(store)
    if (due.isNotEmpty()) return EssayDiag(
        "二稿到期 ${due.size} 篇，先重写到期题再学新题。", "写到期二稿", "due",
        due.first().optString("id"))
    val led = essayLedger(store)
    if (led.miss + led.partial > 0)
        return EssayDiag("批改账本漏/半漏 ${led.miss + led.partial} 个采分点，先回材料找点。",
            "去审题找点带练", "essay")
    if (store.essayWeak.isNotEmpty()) {
        val shentiWeak = store.essayWeak.values.any { w ->
            listOf("审题", "要点", "材料", "内容").any { w.contains(it) } }
        return EssayDiag("有 ${store.essayWeak.size} 篇弱项未清，按弱项重写同类题。",
            if (shentiWeak) "审题+加工带练" else "去 L13 带练", "essay")
    }
    if (store.aiGrades.isEmpty() && (li?.optInt("total") ?: 0) == 0)
        return EssayDiag("还没批改记录：先审题带练，再写一题批改看漏点。",
            "开始一对一带练", "essay")
    return EssayDiag("暂无到期二稿和漏点，保持每日一题+查漏重写。",
        "开始一对一带练", "essay")
}
// 写时即时纠偏:要素写错栏当场轻提示(只提示不拦截)
fun essayElementHint(text: String, ty: Int): String {
    if (text.trim().length < 20) return ""
    val hasDuice = listOf("建议", "应当", "应该", "建立", "加强", "完善").any { text.contains(it) }
    val hasChengxiao = listOf("满意度", "提升至", "增长", "下降", "成效显著").any { text.contains(it) }
    return when {
        ty == 0 && hasDuice -> "⚠ 题干问问题，文里混入对策词：问题只写负面表现，对策另栏或删。"
        ty == 1 && hasDuice -> "⚠ 题干问原因，文里混入对策词：原因写因为/由于，对策别混交。"
        ty == 3 && !hasChengxiao && text.length > 80 ->
            "⚠ 做法成效题：做法后补结果变化（人数/比例/满意度），只堆动作丢成效点。"
        else -> ""
    }
}
// 六类信息辨析短训(原创短句):问题/原因/对策/成效/影响/做法,易混对即时纠偏
// 与任务单标签对应:成效=结果变化(归影响/结果),对策=建议类做法;依题干只练问的那类
val LIULEI_TYPES = listOf("问题", "原因", "对策", "成效", "影响", "做法")
data class LiuleiItem(val mat: String, val type: Int, val why: String, val confuse: String)
val LIULEI = listOf(
    LiuleiItem("老旧小区停车位不足，居民常把车停在消防通道上。", 0,
        "负面现状=问题。", "别把后果/原因当问题本身。"),
    LiuleiItem("停车难主要因为小区建成早、规划车位少，私家车又逐年增多。", 1,
        "因为/由于引出=原因。", "问题是表现，原因是为什么。"),
    LiuleiItem("建议利用小区边角地增建停车位，并推行错时共享停车。", 2,
        "建议/推行=对策，还没做。", "对策是打算做，做法是已经做了。"),
    LiuleiItem("增建车位后，消防通道违停从每周十余起降到基本为零。", 3,
        "做完之后数字变化=成效。", "成效看结果，做法看动作。"),
    LiuleiItem("停车秩序改善后，居民对物业的信任明显增强，邻里纠纷也少了。", 4,
        "带来的连带变化=影响。", "影响比成效更宽，看波及面。"),
    LiuleiItem("物业把边角地改成停车位，并安排保安早晚巡查劝导。", 5,
        "主体+动作=做法，已经做了。", "谁做了什么=做法，结果另算成效。"),
    LiuleiItem("农村老人看病要跑几十公里，慢性病常拖着不治。", 0,
        "负面现状=问题。", "先找不足/困难/缺失。"),
    LiuleiItem("基层医生待遇低、晋升难，留不住人，是卫生院缺人的主因。", 1,
        "主因=原因。", "缺人是问题，待遇低是原因。"),
    LiuleiItem("应提高基层医生待遇，并把职称晋升向基层倾斜。", 2,
        "应=对策建议。", "带应/要/建议先判对策。"),
    LiuleiItem("巡回医疗车下乡后，老人复诊率从四成升到八成。", 3,
        "复诊率上升=成效。", "数字前后变=成效信号。"),
    LiuleiItem("就医方便了，在外打工的子女也更安心回乡创业。", 4,
        "连带效应=影响。", "影响常在成效之后一层。"),
    LiuleiItem("县医院每月派专家到乡镇卫生院坐诊带教。", 5,
        "主体+动作=做法。", "派专家是动作，效果要另找句。")
)

// 六类信息辨析短训块(D1抽取复用):2题,选类别,错当场纠偏;判定/记录口径不变
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun LiuleiDrill(st: JSONObject, vSeed: Long, onMsg: (String) -> Unit,
                save: ((JSONObject) -> Unit) -> Unit) {
    // 六类信息辨析短训:2题,选类别+材料依据,错当场纠偏
    Text("六类辨析 · 问题/原因/对策/成效/影响/做法（选对2题）",
        fontWeight = FontWeight.Bold, fontSize = 15.sp, color = Teal)
    Text("判法：负面现状=问题，因为=原因，应/建议=对策，做完数字变=成效，连带变化=影响，谁做了什么=做法。只练题干问的那类，别凑齐六类。",
        fontSize = 13.sp, lineHeight = 19.sp,
        color = MaterialTheme.colorScheme.onSurfaceVariant)
    val liuleiBase = (((vSeed % 6) + 6) % 6).toInt()
    listOf(liuleiBase, (liuleiBase + 3) % LIULEI.size).forEach { li ->
        val item = LIULEI[li]
        val picked = st.optJSONObject("liuleiPick")
            ?.let { if (it.has(li.toString())) it.optInt(li.toString()) else null }
        Text("材料句：「${item.mat}」这句是哪一类？",
            fontSize = 14.sp, lineHeight = 20.sp, fontWeight = FontWeight.SemiBold)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            shuffledIndices(vSeed + li * 31L, LIULEI_TYPES.size).forEach { ti ->
                val tn = LIULEI_TYPES[ti]
                val sel = picked == ti
                val right = picked != null && ti == item.type
                Text(tn, fontSize = 14.sp, fontWeight = FontWeight.Bold,
                    color = when {
                        right -> MaterialTheme.colorScheme.onPrimary
                        sel -> MaterialTheme.colorScheme.error
                        else -> Teal
                    },
                    modifier = Modifier.clip(RoundedCornerShape(99.dp))
                        .background(when {
                            right -> Teal
                            sel -> MaterialTheme.colorScheme.error.copy(alpha = 0.14f)
                            else -> Teal.copy(alpha = 0.10f)
                        })
                        .clickable(role = Role.Button) {
                            if (ti == item.type) {
                                onMsg("✅ ${LIULEI_TYPES[ti]}：${item.why}")
                                save { o ->
                                    val m = o.optJSONObject("liuleiPick")
                                        ?: JSONObject().also { o.put("liuleiPick", it) }
                                    m.put(li.toString(), ti)
                                }
                            } else onMsg("不对，这是「${LIULEI_TYPES[item.type]}」：${item.why}${item.confuse}再选一次。")
                        }.padding(horizontal = 14.dp, vertical = 9.dp))
            }
        }
        if (picked == item.type)
            Text("✓ ${item.why}", fontSize = 13.sp, color = Teal)
    }
}

// 今日学习主卡:v137样板15屏已删,唯一主按钮直接进当前必修课(同网页/iOS)
@Composable
fun CoachHeroCard(store: Store, openCoach: (Lesson) -> Unit,
                  openCoachPick: () -> Unit, openReview: () -> Unit,
                  openEssay: () -> Unit = {}, openMock: () -> Unit = {}) {
    // v140: 今日课/过关数/未掌握remember缓存,只随进度状态变,重组不重扫
    val today = remember(store.teach5, store.roundPassed, store.lessonPassed,
        store.reviewQueue) { coachTodayLesson(store) }
    val passedCount = remember(store.teach5, store.roundPassed, store.lessonPassed) {
        mandatoryGatePassedCount(store) }
    val unm = remember(store.teach5, store.roundPassed, store.lessonPassed) {
        firstUnmasteredRequired(store) }
    val unmCount = remember(store.teach5, store.roundPassed, store.lessonPassed) {
        unmasteredRequiredCount(store) }
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
        .background(Teal.copy(alpha = 0.10f))
        .border(1.dp, Teal.copy(alpha = 0.35f), RoundedCornerShape(16.dp))
        .padding(horizontal = 14.dp, vertical = 14.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("今日学习", fontWeight = FontWeight.Bold, fontSize = 18.sp,
                color = Teal, modifier = Modifier.weight(1f))
            StatusBadge("必修学完放行 $passedCount/48")
        }
        if (today == null) {
            Text("必修 48 课已全部过关：行测整卷 + 申论整套限时做，选修任意学。",
                fontSize = 13.sp, lineHeight = 19.sp)
            Button(onClick = openMock,
                modifier = Modifier.fillMaxWidth().heightIn(min = 54.dp),
                shape = RoundedCornerShape(14.dp),
                colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                Text("去整卷毕业考", fontSize = 16.sp, fontWeight = FontWeight.Bold)
            }
        } else {
            val (lesson, reason) = today
            // v140: 课程全名只作卡内小字,主按钮短文案不突兀
            Text((if (reason.contains("重学未掌握")) "重学未掌握必修 ${lesson.id}「${lesson.title}」"
                  else "必修 ${lesson.id}「${lesson.title}」"),
                fontSize = 13.sp, lineHeight = 19.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
            Text("${lessonPlainTitle(lesson)} · 约 ${lesson.mins} 分钟 · $reason · 先看老师做，再照着做，最后自己做",
                fontSize = 13.sp, lineHeight = 19.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
            AppProgress(passedCount.toFloat() / 48f, Modifier.fillMaxWidth())
            Button(onClick = { openCoach(lesson) },
                modifier = Modifier.fillMaxWidth().heightIn(min = 54.dp),
                shape = RoundedCornerShape(14.dp),
                colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                Text("继续学习 · ${lesson.id}",
                    fontSize = 16.sp, fontWeight = FontWeight.Bold)
            }
            // 未掌握重学路常驻:主线没走完也能随时回补,不等毕业考锁死才找
            if (unm != null && unm.id != lesson.id) {
                Text("未掌握 $unmCount 课待重学 · 先重学 ${unm.id}「${unm.title}」›",
                    fontSize = 13.sp, fontWeight = FontWeight.Bold, color = Teal,
                    modifier = Modifier.clip(RoundedCornerShape(8.dp))
                        .clickable(role = Role.Button) { openCoach(unm) }
                        .padding(horizontal = 4.dp, vertical = 8.dp))
            }
        }
    }
}

// v134 选课目录：必修48按模块分组，选修18任意学；v147 全部开放不锁定
@Composable
fun CoachPickView(store: Store, openCoach: (Lesson) -> Unit, onBack: () -> Unit) {
    val groups = remember { mandatorySequence().groupBy { it.mod } }
    val ctx = LocalContext.current
    var lockMsg by remember { mutableStateOf("") }
    Column(Modifier.fillMaxSize()) {
        TopBar("选课 · 必修48 · 选修18", onBack)
        LazyColumn(Modifier.weight(1f).padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            item {
                Text("课程已全部开放：必修选修任意点、任意学，建议按顺序带练。进度自动存。",
                    fontSize = 13.sp, lineHeight = 19.sp, maxLines = 1, overflow = TextOverflow.Ellipsis,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(vertical = 6.dp))
            }
            if (lockMsg.isNotEmpty()) {
                item {
                    Text(lockMsg, fontSize = 13.sp, lineHeight = 19.sp,
                        fontWeight = FontWeight.SemiBold, color = Teal,
                        modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                            .background(Teal.copy(alpha = 0.10f)).padding(12.dp))
                }
            }
            for ((mod, lessons) in groups) {
                item {
                    Text("$mod · 必修（${lessons.size} 课）", fontWeight = FontWeight.Bold,
                        fontSize = 16.sp, color = Teal,
                        modifier = Modifier.padding(top = 8.dp))
                }
                items(lessons, key = { it.id }) { l ->
                    val o = coachObj(store, l.id)
                    val status = when {
                        l.id in store.roundPassed -> "已过关 ✓"
                        o?.optBoolean("done") == true && !o.optBoolean("pass") && l.mod != "申论" -> "待再带"
                        o != null && !o.optBoolean("done") &&
                            (o.optInt("step") > 0 || (o.optJSONObject("answered")?.length() ?: 0) > 0) ->
                            "一对一带练进行中 · 第 ${o.optInt("step").coerceIn(0, 7) + 1} 步"
                        o?.optBoolean("done") == true -> "一对一带练已完成"
                        else -> masteryText(store, l)
                    }
                    val unlockedL = lessonUnlocked(store, l, ctx)
                    Row(Modifier.fillMaxWidth().cardSurface()
                        .clickable(role = Role.Button) {
                            if (unlockedL) { lockMsg = ""; openCoach(l) }
                            else lockMsg = lessonLockMessage(store, l)
                        }
                        .padding(horizontal = 14.dp, vertical = 11.dp),
                        verticalAlignment = Alignment.CenterVertically) {
                        Text(l.id, fontWeight = FontWeight.Bold, color = Teal,
                            modifier = Modifier.width(40.dp))
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(l.title, fontSize = 15.sp, maxLines = 1,
                                overflow = TextOverflow.Ellipsis)
                            Text("${l.mins} 分钟 · " + status, fontSize = 12.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                        Text("›", color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 16.sp)
                    }
                }
            }
            item {
                Text("选修 18 课（任意学，不挡主线）", fontWeight = FontWeight.Bold,
                    fontSize = 16.sp, color = Teal, modifier = Modifier.padding(top = 8.dp))
            }
            items(electiveSequence(), key = { "ele-" + it.id }) { l ->
                val unlockedL = lessonUnlocked(store, l, ctx)
                Row(Modifier.fillMaxWidth().cardSurface()
                    .clickable(role = Role.Button) {
                        if (unlockedL) { lockMsg = ""; openCoach(l) }
                        else lockMsg = lessonLockMessage(store, l)
                    }
                    .padding(horizontal = 14.dp, vertical = 11.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Text(l.id, fontWeight = FontWeight.Bold, color = Teal,
                        modifier = Modifier.width(40.dp))
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(l.title, fontSize = 15.sp, maxLines = 1,
                            overflow = TextOverflow.Ellipsis)
                        Text("${l.mod} · 选修 · ${l.mins} 分钟" +
                            "",
                            fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    Text("选修 ›",
                        color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 14.sp)
                }
            }
            item { Spacer(Modifier.height(8.dp)) }
        }
    }
}


// 零基础样板15屏线性+工具带练:申论9屏→资料6屏自动衔接,一屏一事,全点选无空白写,术语最后。
// 答对一句为什么并自动推进(反馈带到下一屏顶部);答错只标红所选+针对提示,不亮正解,原地重选。
// E3选满2句才判;v117水波纹即时反馈+重复提交幂等(无全局锁)+会话级进度落盘续学。
// 系统记首答/用时/重试,结束给系统判断;不出现把握度自报,无"下一步"按钮。
// v119 一条线错题本+待复测:本地计数存储(步->答错次数),错题数与待复测数同源一致,
// 答错2次两边都是2不只+1;下一轮首答对该步才清(同轮改对仍留待复测)。工具带练不写这里(会话分开)。
fun sampleWrongCounts(ctx: Context): Map<Int, Int> =
    (ctx.getSharedPreferences("kaogong-sample", Context.MODE_PRIVATE)
        .getString("v132.wrongCounts", "") ?: "").split(",")
        .mapNotNull { part -> part.split(":").let {
            if (it.size == 2) it[0].toIntOrNull()?.let { k -> it[1].toIntOrNull()?.let { v -> k to v } } else null } }
        .toMap()
// v123 计数口径统一:错题/待复测按步数计(同一步错多次仍1步),与题包题按题数计一致
fun sampleWrongTotal(ctx: Context): Int = sampleWrongCounts(ctx).size
fun saveSampleWrongCounts(ctx: Context, m: Map<Int, Int>) {
    ctx.getSharedPreferences("kaogong-sample", Context.MODE_PRIVATE).edit()
        .putString("v132.wrongCounts", m.entries.joinToString(",") { "${it.key}:${it.value}" }).apply()
}
fun recordSampleWrong(ctx: Context, step: Int) {
    val m = sampleWrongCounts(ctx).toMutableMap(); m[step] = (m[step] ?: 0) + 1
    saveSampleWrongCounts(ctx, m)
}
fun clearSampleWrong(ctx: Context, step: Int) {
    val m = sampleWrongCounts(ctx).toMutableMap()
    if (m.remove(step) != null) saveSampleWrongCounts(ctx, m)
}
// ---- 题包:解析/本地错题计数 ----
// 答错照 v119 一条线同一机制:本地计数(qid->答错次数),错题数与待复测数同源一致,
// 答错几次两边都是几次;下次进来首答对才清,同轮改对不清。单独键存放,不写
// store.wrong/reviewQueue:那两处进 snapshotState 明文同步上云,会泄题包题面。
// 计数只存 qid 与次数,不含题面。
data class IsoQuestion(val qid: String, val stem: String, val options: List<String>,
                       val answer: Int, val explanation: String, val module: String,
                       val year: String, val kadian: String, val idx: Int = -1,
                       // pool=true 才入模块刷题池;henan 字段仅作来源标记,不单独列
                       val pool: Boolean = false, val henan: Boolean = false) {
    // v126:旧版题包题 qid 为 null,错题键存的是 "idx-<下标>";新包 qid 统一后靠它迁移旧错题
    val legacyQid: String get() = "idx-$idx"
    // 转刷题 Question:负哈希 id + isoQid 标记,mod 记长名供 doneByMod 对齐分类
    fun toQuestion(): Question = Question(
        isoStableId(qid), cleanIsoText(stem), options.map { cleanIsoText(it) }, answer,
        cleanIsoText(explanation).ifEmpty { "本题原包未附解析，看考点与正确答案复盘。" } +
            if (kadian.isNotEmpty()) "\n考点：${cleanIsoText(kadian)}" else "",
        "", isoLongModule(module).ifEmpty { "综合" },
        subcat = module, isoQid = qid, henan = henan)
}
data class IsoPack(val version: Int, val questions: List<IsoQuestion>, val rawCount: Int)
fun parseIsoPack(text: String): IsoPack? {
    val root = try {
        JSONObject(text.trimStart('\uFEFF').trim())
    } catch (e: Exception) { return null }
    if (root.optString("kind") != "kg-isolation-pack") return null
    val version = root.optInt("version", 0)
    if (version < 1) return null
    val arr = root.optJSONArray("questions") ?: return null
    val annotations = root.optJSONObject("annotations")
    val out = mutableListOf<IsoQuestion>()
    for (i in 0 until arr.length()) {
        val q = arr.optJSONObject(i) ?: continue
        val stem = q.optString("stem").trim()
        val optsArr = q.optJSONArray("options") ?: continue
        val opts = (0 until optsArr.length()).map { optsArr.optString(it) }
        val answer = q.optInt("answer", -1)
        if (stem.isEmpty() || opts.size !in 2..8 || answer !in opts.indices) continue
        val qidRaw = if (q.has("qid") && !q.isNull("qid")) q.opt("qid").toString().trim() else ""
        val qid = qidRaw.ifEmpty { "idx-$i" } // v126:有 qid 用 qid 作错题/复测键,缺失兜底旧下标键
        val kadian = when (val ann = annotations?.opt(qid)) {
            is JSONObject -> ann.optString("kadian")
            is String -> ann
            else -> ""
        }
        out.add(IsoQuestion(qid, stem, opts, answer,
            q.optString("explanation").ifEmpty { q.optString("explain") },
            q.optString("module"),
            if (q.has("year") && !q.isNull("year")) q.opt("year").toString() else "",
            kadian, i,
            // pool/henan 字段兼容——henan 缺失时按 hn- 前缀判来源标记
            pool = q.optBoolean("pool", false),
            henan = q.optBoolean("henan", qid.startsWith("hn-"))))
    }
    if (out.isEmpty()) return null
    return IsoPack(version, out, arr.length())
}
// v147 sidecar 读取:校验题包文件长度+修改时间,一致才信计数;不一致返回 0
// 触发后台解析一次补写。绝不在此整包解析。
fun readIsoSidecar(ctx: Context): JSONObject? = try {
    val pack = File(ctx.filesDir, "kg-isolation-pack.json")
    val meta = File(ctx.filesDir, "kg-isolation-pack.meta.json")
    if (!pack.exists() || !meta.exists()) null
    else {
        val o = JSONObject(meta.readText(Charsets.UTF_8))
        if (o.optLong("len") == pack.length() &&
            o.optLong("mtime") == pack.lastModified() &&
            o.optInt("count") > 0 && o.optInt("version") > 0) o else null
    }
} catch (e: Exception) { null }
fun readIsoSidecarSummary(ctx: Context): Pair<Int, Int> {
    val o = readIsoSidecar(ctx) ?: return 0 to 0
    return o.optInt("count") to o.optInt("version")
}
fun readIsoSidecarPoolCounts(ctx: Context): Map<String, Int> {
    val pool = readIsoSidecar(ctx)?.optJSONObject("pool") ?: return emptyMap()
    val out = mutableMapOf<String, Int>()
    pool.keys().forEach { k -> out[k] = pool.optInt(k) }
    return out
}
fun isoLocalSummary(file: File): Pair<Int, Int> {
    val pack = try {
        if (file.exists()) parseIsoPack(file.readText(Charsets.UTF_8)) else null
    } catch (e: Exception) { null }
    return if (pack == null) 0 to 0 else pack.questions.size to pack.version
}
// v140: 原文不变不重解析(旧版每次读计数都读prefs+解析JSON,首页重组反复触发)
private var isoWrongRawCache: String? = null
private var isoWrongMapCache: Map<String, Int> = emptyMap()
fun isoWrongCounts(ctx: Context): Map<String, Int> {
    val raw = ctx.getSharedPreferences("kaogong-sample", Context.MODE_PRIVATE)
        .getString("v119.isoWrongCounts", "") ?: ""
    if (raw == isoWrongRawCache) return isoWrongMapCache
    val parsed = if (raw.isEmpty()) emptyMap() else try {
        val o = JSONObject(raw)
        o.keys().asSequence().associateWith { o.optInt(it) }.filterValues { it > 0 }
    } catch (e: Exception) { emptyMap() }
    isoWrongRawCache = raw; isoWrongMapCache = parsed
    return parsed
}
fun saveIsoWrongCounts(ctx: Context, m: Map<String, Int>) {
    val o = JSONObject(); m.forEach { (k, v) -> if (v > 0) o.put(k, v) }
    val raw = o.toString()
    isoWrongRawCache = raw; isoWrongMapCache = m.filterValues { it > 0 }
    ctx.getSharedPreferences("kaogong-sample", Context.MODE_PRIVATE).edit()
        .putString("v119.isoWrongCounts", raw).apply()
}
// v123 计数口径统一:错题/待复测按题数计(同题错多次仍1题);只存题号+次数于本机,不进云同步快照
fun isoWrongTotal(ctx: Context): Int = isoWrongCounts(ctx).size
fun recordIsoWrong(ctx: Context, qid: String, legacyQid: String? = null) {
    val m = isoWrongCounts(ctx).toMutableMap()
    // v126:旧下标键的错次并入 qid 键,不重复计题、旧错题不丢
    if (legacyQid != null && legacyQid != qid) m.remove(legacyQid)?.let { m[qid] = (m[qid] ?: 0) + it }
    m[qid] = (m[qid] ?: 0) + 1
    saveIsoWrongCounts(ctx, m)
}
fun clearIsoWrong(ctx: Context, qid: String, legacyQid: String? = null) {
    val m = isoWrongCounts(ctx).toMutableMap()
    var changed = m.remove(qid) != null
    if (legacyQid != null && legacyQid != qid && m.remove(legacyQid) != null) changed = true
    if (changed) saveIsoWrongCounts(ctx, m)
}
// v124 手动导入兜底只留「我的→设置」高级区;题包计分题按模块混入刷题/教学/模考
@Composable
fun IsoImportRow(store: Store) {
    val picker = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) store.importIsoFromUri(uri)
    }
    Column(Modifier.fillMaxWidth().cardSurface().padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("高级：题包", fontWeight = FontWeight.Bold, color = Teal)
        Text(store.isoStatus, fontSize = 12.sp, lineHeight = 17.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant)
        OutlinedButton(onClick = {
            picker.launch(arrayOf("application/json", "text/plain",
                "application/octet-stream"))
        }, Modifier.fillMaxWidth().heightIn(min = 48.dp),
            shape = RoundedCornerShape(12.dp)) {
            Text("手动导入题包", fontWeight = FontWeight.Bold, color = Teal)
        }
    }
}
// v123 题包解析清洗:Markdown 图片源码 ![..](url) 与裸图片链接统一为[图]占位,不露源码
fun cleanIsoText(t: String): String = t
    .replace(Regex("!\\[[^\\]]*\\]\\([^)]*\\)"), "[图]")
    .replace(Regex("<img[^>]*>", RegexOption.IGNORE_CASE), "[图]")
    .replace(Regex("https?://\\S+\\.(?:png|jpe?g|gif|webp)(?:\\?\\S*)?", RegexOption.IGNORE_CASE), "[图]")
// 错第2次的更具体提示(15屏逐屏,不抛术语)
val SAMPLE_STRONG_HINTS = listOf(
    "更具体：盯住老师画哪句、删哪几个字，先不用自己做，点「看老师做一遍」。",
    "更具体：建仓库是事，收入变多不是事。这题只找村里动手干的事。",
    "更具体：读的时候遇到建、修、设、办停一下，那是动作词；钱变多不是动作。",
    "更具体：点划黄的这一整句，不要只点一个词，也不要点钱变多那句。",
    "更具体：先看例子——删掉后意思不变才删，答案只留动作+对象。动作和对象不能删。",
    "更具体：问自己——这是村里动手干的，还是钱变多了？钱变多的不写。",
    "更具体：三小步再走一遍：找动作句→删字→排除钱变多。只留动作+对象。",
    "更具体：三步是划出来→删一删→排除钱变多，答案只留动作+对象。",
    "更具体：「修建仓库」是动手干的事，能写；钱变多才不能写。错了回第6屏再讲，不锁进度。",
    "更具体：先别算、别看选项，只圈题目问的「增加多少」。",
    "更具体：老师示范只做一步：找今年的数、去年的数，写成今年数−去年数，先不算。",
    "更具体：今年□−去年□，今年的数写前面，去年的数写后面，填完马上对。",
    "更具体：换了数据也一样：只找今年、去年，写出没算的式子，今年的数在前。",
    "更具体：先写式子今年数−去年数，式子对了再算得数。错了回对应屏再讲。",
    "更具体：以后见「增加多少」或「增长量」，都是今年比去年多多少。")
// v119 申论方格答题卡镜像:逻辑文本与视觉格子分离,格子只做显示层;
// 每行25格,数字/英文两个占一格,换行另起一行;至少显示100格(4行)全程可见,超出自动加行。
// v123 方格占格计数(与 AnswerGrid 同口径):判卷限字与前端拦截共用
fun answerGridOccupied(text: String): Int {
    var n = 0; var ascii = 0
    for (ch in text) {
        when {
            ch == '\n' -> { if (ascii > 0) { n += 1; ascii = 0 }
                val r = n % 25; n += if (r == 0) 25 else 25 - r }
            ch.isWhitespace() -> if (ascii > 0) { n += 1; ascii = 0 }
            ch.code < 128 && ch.isLetterOrDigit() -> { ascii += 1
                if (ascii == 2) { n += 1; ascii = 0 } }
            else -> { if (ascii > 0) { n += 1; ascii = 0 }; n += 1 }
        }
    }
    if (ascii > 0) n += 1
    return n
}
@Composable
fun AnswerGrid(text: String, limitCells: Int? = null) {
    val cells = remember(text) {
        val out = mutableListOf<String>(); var ascii = ""
        fun flush() { if (ascii.isNotEmpty()) { out.add(ascii); ascii = "" } }
        for (ch in text) {
            when {
                ch == '\n' -> { flush(); val r = out.size % 25
                    repeat(if (r == 0) 25 else 25 - r) { out.add("") } }
                ch.isWhitespace() -> flush()
                ch.code < 128 && ch.isLetterOrDigit() -> { ascii += ch; if (ascii.length == 2) flush() }
                else -> { flush(); out.add(ch.toString()) }
            }
        }
        flush(); out
    }
    val occupied = answerGridOccupied(text) // 与限字判卷同口径(含换行留空占格)
    val chars = text.count { !it.isWhitespace() }
    val total = maxOf(100, ((cells.size + 24) / 25) * 25)
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text("方格答题卡（每行25格）· 输入${chars}字 · 已占${occupied}格" +
            if (limitCells != null) " / 上限${limitCells}格" else "",
            fontSize = 12.sp, fontWeight = FontWeight.Bold,
            color = if (limitCells != null && occupied > limitCells)
                MaterialTheme.colorScheme.error else Teal)
        if (limitCells != null && occupied > limitCells)
            Text("⚠ 已超${limitCells}格（超出${occupied - limitCells}格）：删减后再提交，超限不判卷。",
                fontSize = 13.sp, fontWeight = FontWeight.Bold,
                color = MaterialTheme.colorScheme.error)
        for (row in 0 until total / 25) {
            Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                for (col in 0 until 25) {
                    val i = row * 25 + col
                    val c = cells.getOrElse(i) { "" }
                    Box(Modifier.weight(1f).height(20.dp)
                        .background(if (c.isNotEmpty()) Teal.copy(alpha = 0.10f)
                                    else MaterialTheme.colorScheme.surfaceVariant)
                        .border(0.5.dp, MaterialTheme.colorScheme.outlineVariant),
                        contentAlignment = Alignment.Center) {
                        Text(c, fontSize = 11.sp, maxLines = 1)
                    }
                }
            }
        }
    }
}
data class TodayScreen(val title: String, val card: String, val q: String,
                       val opts: List<String>, val ans: Int, val why: String, val wrongHint: String,
                       val wrongHints: List<String> = emptyList(),
                       val correctSet: Set<Int> = emptySet()) // v133 多选正解集(删字屏),随洗牌走
// v133 样板选项洗牌:按 kind+屏号种子确定性洗牌(续学/重组位置不变),
// 正解/逐选项错因/多选集都随内容走,不再固定第一项;单选项屏不洗。
fun sampleShuffledScreens(screens: List<TodayScreen>, kind: String): List<TodayScreen> =
    screens.mapIndexed { idx, sc ->
        if (sc.opts.size < 2) sc else {
            var seed = (kind.hashCode().toLong() * 31 + idx * 997L + 133L) and 0x7fffffffL
            val order = sc.opts.indices.toMutableList()
            for (i in order.size - 1 downTo 1) {
                seed = (seed * 1103515245L + 12345L) and 0x7fffffffL
                val j = (seed % (i + 1)).toInt()
                val t = order[i]; order[i] = order[j]; order[j] = t
            }
            sc.copy(
                opts = order.map { sc.opts[it] },
                ans = if (sc.ans in sc.opts.indices) order.indexOf(sc.ans) else sc.ans,
                wrongHints = if (sc.wrongHints.size == sc.opts.size)
                    order.map { sc.wrongHints[it] } else sc.wrongHints,
                correctSet = sc.correctSet.map { order.indexOf(it) }.toSet())
        }
    }
@Composable
fun SampleLessonView(kind: String, onBack: () -> Unit,
                     openEssay: () -> Unit = {}, openShizheng: () -> Unit = {}) {
    // v137 样板15屏入口已删:kind 只剩 fanwen/shizheng/bili 工具带练;旧 today 深链只给说明不渲染15屏
    if (kind == "today") {
        Column(Modifier.fillMaxSize()) {
            TopBar("直接学当前课", onBack)
            Column(Modifier.weight(1f).fillMaxWidth().padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text("不用先走样板：回「学习」直接学当前必修课，老师带你看怎么做、照着做、再自己做。",
                    fontSize = 15.sp, lineHeight = 23.sp)
                Button(onClick = onBack, Modifier.fillMaxWidth().heightIn(min = 52.dp),
                    shape = RoundedCornerShape(14.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                    Text("返回", fontWeight = FontWeight.Bold, fontSize = 16.sp)
                }
            }
        }
        return
    }
    val isTool = kind != "today"
    val toolScreens = when (kind) {
        // v143 范文拆结构补全6步:看拆→照点→填空→拼装→半仿→整仿(旧版3步就没了)
        "fanwen" -> listOf(
            TodayScreen("范文1/6 · 看拆",
                "先看老师拆，不用写。范文段：完善公共服务，要在设施上补短板。设候车亭、开通预约乘车；降票价、延运营时间，让群众出行更方便。\n老师拆：①中心句「完善公共服务，要在设施上补短板」定方向；②做法条「设候车亭、开通预约乘车」「降票价、延运营时间」讲具体干什么；③「让群众出行更方便」是效果，不算做法。最后给名字：定方向那句叫总论点，具体做法那几条叫分论点。",
                "看懂了点下面", listOf("看懂了：先定方向，再列做法，效果不算做法"), 0,
                "记住拆法：中心句定方向，做法条列具体，效果句靠边。下一屏照着点。", ""),
            TodayScreen("范文2/6 · 照点",
                "照着老师刚才的拆法点。段落：完善公共服务，要在设施上补短板。设候车亭、开通预约乘车，让群众出行更方便。",
                "哪句是定方向的中心句？",
                listOf("完善公共服务，要在设施上补短板",
                    "设候车亭、开通预约乘车",
                    "让群众出行更方便"), 0,
                "点对了：中心句定方向，后面是材料原词细节。",
                "定方向那句管方向；做法条讲具体干什么，效果句讲变好了，都不是中心句。",
                listOf("", "这是做法条，讲具体干什么，不是定方向的中心句。",
                    "这是效果句（更方便），不是定方向的中心句。")),
            TodayScreen("范文3/6 · 填空",
                "只挖1空：中心句：优化公共服务。第一条做法：___。填进去的要带总括词和材料细节。",
                "选填法",
                listOf("完善设施：设候车亭、开通预约乘车",
                    "要努力提升服务水平",
                    "群众很满意，出行更方便了"), 0,
                "填对了：有总括词「完善设施」，又有材料细节「设候车亭、开通预约乘车」。",
                "口号和效果都填不进去，找带总括词和具体做法的那句。",
                listOf("", "「努力提升」是口号，没有具体做法。",
                    "「满意、方便」是效果，不是做法。")),
            TodayScreen("范文4/6 · 拼装",
                "拼装：把中心句和两条做法拼成一段。顺序记住：先方向，后做法，一条接一条，不混效果句。",
                "哪一版拼装顺序对？",
                listOf("完善公共服务，要在设施上补短板。设候车亭、开通预约乘车；降票价、延运营时间。",
                    "设候车亭、开通预约乘车。完善公共服务，要在设施上补短板。",
                    "完善公共服务，要在设施上补短板。让群众出行更方便，群众很满意。"), 0,
                "拼对了：中心句在前，两条做法跟在后面。",
                "先方向后做法；效果句不混进拼装。",
                listOf("", "顺序反了：先定方向（中心句），再列做法。",
                    "后面混进了效果句。拼装只拼中心句+做法条。")),
            TodayScreen("范文5/6 · 半仿",
                "半仿：换个场景，老师给半句。材料：村里修通了水泥路，装了路灯，夜里出行安全了。半句：「完善乡村道路：___」。选后半句补完整，只写做法。",
                "把半句补完整",
                listOf("完善乡村道路：修通水泥路、安装路灯",
                    "完善乡村道路：夜里出行安全了",
                    "要努力提升乡村面貌"), 0,
                "补对了：总括词「完善乡村道路」+材料细节「修通水泥路、安装路灯」。",
                "后半句要写做法，不写效果、不喊口号。",
                listOf("", "「安全了」是效果，不是做法。",
                    "「努力提升」是口号，补不进半句。")),
            TodayScreen("范文6/6 · 整仿",
                "整仿：换主题自己点一整句。材料：社区建了养老食堂，开通送餐上门，老人吃饭方便了。点选一句仿写：要有总括词、材料原词，只写做法不写效果。交卷前自查：方向定了吗？做法有细节吗？混效果口号了吗？",
                "点选整句仿写（总括词+具体做法）",
                listOf("完善社区养老服务：建养老食堂、开通送餐上门",
                    "完善社区养老服务：老人吃饭方便了，很满意",
                    "要努力提升养老水平，让老人满意"), 0,
                "整仿成立：总括词「完善社区养老服务」+材料原词「建养老食堂、开通送餐上门」，只写做法。6步走完，去申论页看今日范文全文拆解。",
                "找带总括词和具体做法的那句；方便、满意是效果，努力提升是口号。",
                listOf("", "这句写效果（方便、满意），不是整仿。",
                    "这句是口号，没有材料细节。")))
        "shizheng" -> listOf(
            TodayScreen("时政1/2 · 本月主题", "结论1：记「主题+可引用做法」不背原文。结论2：每条看出处与日期。结论3：做法对上材料原词才用得进申论。带练做法（练归类用，不是新闻条目）：开通城乡公交线路12条，票价降至2元，设候车亭并开通预约乘车。",
                "这条最适合用在哪类题？", listOf("公共服务/民生保障类", "科技创新类"), 0,
                "主题是公共服务，做法是开通线路、降票价、设候车亭。", "先定主题：公交出行是公共服务。"),
            TodayScreen("时政2/2 · 记忆卡",
                "记忆卡：①主题先行 ②出处必看 ③原词落点。64条不展开背，后台抽题练；去每月时政页按此记本月条目。",
                "一条时政最该记什么？",
                listOf("整段原文背下来", "主题 + 做法 + 能用在哪类题"), 1,
                "记住做法和适用题型，考场才用得上。", "背原文用不上；考场要的是能引用的做法。"))
        else -> listOf(
            TodayScreen("看课1/2 · 先看老师算", "先看老师算：今年90万元，比去年多25%。去年数 = 今年数 ÷ 1.25。先只看这一步，原课链接带练后才出现。",
                "去年收入是多少万元？", listOf("72", "67.5", "112.5"), 0,
                "90÷1.25=72。最后给名字：去年那个数叫基期，今年的数叫现期。", "求去年数用除，别减25%。"),
            TodayScreen("看课2/2 · 换个数自己算",
                "换个数：去年80万元，今年比去年多15%。今年数 = 去年数 × 1.15。算对了方法才过关。",
                "今年是多少万元？",
                listOf("92", "68", "95"), 0,
                "80×1.15=92。完成页有原课链接，链接不替代总结带练。", "求今年数往前乘。"))
    }
    // 零基础样板15屏线性:申论9屏+资料6屏,每屏人话指令、全点选、无空白书写
    val todayScreens = listOf(
        TodayScreen("申论1/9 · 只看老师做",
            "今天不用写。盯住老师画哪句、删哪几个字。\n老师做：材料句「村里投资建设了集散中心，农户收入增加了。」老师画出整句「村里投资建设了集散中心」，删掉「村里、投资、了」，剩下「建设集散中心」。「农户收入增加了」不画——那是钱变多了，不是村里动手干的事。",
            "点下面按钮，看老师做一遍", listOf("看老师做一遍"), 0,
            "看清了：画整句、删多余字、留下动作+对象。下一屏说清这题问什么。", ""),
        TodayScreen("申论2/9 · 题目说人话",
            "这题问村里干了哪些事。例：建仓库是事，收入变多不是事。\n说人话就是：只找村里动手干的事，钱变多、日子变好这类不写。",
            "点「知道了」", listOf("知道了"), 0,
            "记住分界：动手干的事写，钱变多不写。", ""),
        TodayScreen("申论3/9 · 带任务读",
            "读的时候，遇到建、修、设、办这类动作词停一下。\n短材料：村里投资建设了集散中心，统一收购农户果蔬；又修建了冷库，农户收入增加了。\n读时心里标：建设、修建是动作；收入增加是钱变多。",
            "读完短材料，点「读完了」", listOf("读完了"), 0,
            "读完了。下一屏照着老师划黄的整句点。", ""),
        TodayScreen("申论4/9 · 照着点",
            "点老师划黄的这一整句，不要只点一个词。\n🟨 村里投资建设了集散中心\n另一句：农户收入增加了。",
            "点老师划黄的整句",
            listOf("村里投资建设了集散中心", "建设", "农户收入增加了"), 0,
            "对，点的是整句。下一屏学删字，先看例子再动手。",
            "再看黄色标记：要点一整句，不是一个词，也不是钱变多那句。",
            listOf("", "「建设」只是一个词，要点划黄的这一整句。", "「农户收入增加了」是钱变多，不是村里动手干的事，点划黄的整句。")),
        TodayScreen("申论5/9 · 删字（先例子）",
            "先看例子：「村里投资建设了集散中心」删掉「村里、投资、了」，剩「建设集散中心」，意思没变。删掉后意思不变才删，答案只留动作+对象（就是干了什么、干在什么上）。\n现在轮到你：这句「村里出资修建了冷库」里，点出要删的3个词，选完点提交。提交前能改选，不会标红。",
            "点出要删的词（选完点提交）",
            listOf("村里", "出资", "修建", "了", "冷库"), -1,
            "删对了：删掉「村里、出资、了」，剩「修建冷库」，意思没变，只留动作+对象。", "",
            correctSet = setOf(0, 1, 3)),
        TodayScreen("申论6/9 · 动作还是钱变多",
            "哪个是村里动手干的？钱变多的不写进答案。",
            "点村里动手干的那句",
            listOf("建了仓库", "收入增加"), 0,
            "「建了仓库」是动手干的，写进答案；「收入增加」是钱变多，不写。",
            "「收入增加」是钱变多了，不是动手干的事。再点动手干的那句。"),
        TodayScreen("申论7/9 · 第二条跟做",
            "还按三小步：找动作句 → 删字 → 排除钱变多。\n第二条材料：「村里修建了冷库，果蔬损耗减少了。」\n老师划出「村里修建了冷库」，删掉「村里、了」，剩「修建冷库」；「果蔬损耗减少了」不写。老师划得对不对？",
            "点「对 / 不对」",
            listOf("对", "不对"), 0,
            "对：只留「修建冷库」这个动作+对象，损耗减少不写。",
            "再看：修建冷库是动手干的，损耗减少是变少了、不是动手干的。老师只留动作+对象。"),
        TodayScreen("申论8/9 · 完整答案+三步",
            "完整答案：建设集散中心；修建冷库。\n答案就三步：划出来（第4屏）→ 删一删（第5屏）→ 排除钱变多（第6屏）。",
            "点「看懂了」", listOf("看懂了"), 0,
            "三步记住：划出来、删一删、排除钱变多。最后一屏换一句判断。", ""),
        TodayScreen("申论9/9 · 热身判断",
            "「修建仓库」能写进答案吗？下一课我们把答案挖空让你填（今天这条线先接着资料6屏）。选错会再讲一遍，不锁进度。",
            "点你的判断",
            listOf("能写，它是动手干的事", "不能写，它是钱变多"), 0,
            "判断对了：「修建仓库」是动手干的事，能写。申论9屏完成，接着资料6屏。",
            "再讲一遍：修建仓库是动手干的，钱变多才不写。回第6屏再看一遍。"),
        TodayScreen("资料1/6 · 先圈问法",
            "先别算、别看选项。圈出题目问的「增加多少」。\n题：某村今年收入120万元，去年收入100万元，今年比去年增加多少万元？",
            "点题目问的那几个字",
            listOf("增加多少", "今年收入120万元", "去年收入100万元"), 0,
            "圈对了：这题问「增加多少」。下一屏老师示范找今年、去年的数。",
            "先只盯题目问什么：点「增加多少」，先不看数、不算。",
            listOf("", "那是今年的数，不是题目问的。先圈「增加多少」。",
                "那是去年的数，不是题目问的。先圈「增加多少」。")),
        TodayScreen("资料2/6 · 老师示范",
            "找今年的数、去年的数，写成：今年数 − 去年数。\n老师做：今年120万元，去年100万元，写成 120 − 100。先只写式子，先不算得数。",
            "只看，点「看懂了」", listOf("看懂了"), 0,
            "看懂了：今年数写前面，去年数写后面，先写式子再算。下一屏你来填。", ""),
        TodayScreen("资料3/6 · 半成品填空+对照",
            "把两个数填进去：今年□ − 去年□。填完马上对：今年、去年找对没。\n材料：今年120万元，去年100万元。",
            "今年□ − 去年□，点正确的填法",
            listOf("今年120 − 去年100", "今年100 − 去年120", "今年120 − 去年120"), 0,
            "对照对了：今年120、去年100都没找错。式子是120−100，先不算得数。",
            "对照材料再填：今年的数写前面，去年的数写后面。",
            listOf("", "填反了：今年的数是120，要写在前面；去年的数是100，写后面。",
                "去年那个空填错了：去年是100，不是120。今年120找对了。")),
        TodayScreen("资料4/6 · 换数据先写式子",
            "换一组数，只找今年、去年并写出没算的式子，先不算得数。\n新材料：今年收入90万元，去年收入72万元，今年比去年增加多少万元？",
            "点没算的式子",
            listOf("90 − 72", "72 − 90", "90 + 72"), 0,
            "式子对了：今年90写前面，去年72写后面。先不算，下一屏独立做完整题。",
            "今年的数写前面，去年数写后面，中间是减号。",
            listOf("", "填反了：今年是90，要写在前面；去年是72，写后面。",
                "问增加多少用减法：今年数−去年数，不是相加。")),
        TodayScreen("资料5/6 · 独立1题",
            "自己找今年、去年，写式子；式子对了再算出得数选答案。\n题：今年收入150万元，去年收入120万元，今年比去年增加多少万元？",
            "先点式子（先不算）",
            listOf("150 − 120", "120 − 150", "150 + 120"), 0,
            "式子对了：今年150−去年120。现在算得数。",
            "先找今年、去年：今年的数写前面，中间减号。",
            listOf("", "今年、去年填反了：今年是150，要写在前面。回第3屏再对一遍。",
                "式子方向错了：问增加多少是今年数−去年数，不是相加。回第2屏看老师示范。")),
        TodayScreen("资料6/6 · 最后给名字",
            "你刚才做的叫「增长量」。以后见「增加多少」或「增长量」，都是今年比去年多多少。\n记住顺序：先找今年、去年 → 写今年数−去年数 → 再算得数。",
            "点「记住了」", listOf("记住了"), 0,
            "记住了：增加多少/增长量，就是今年比去年多多少。15屏全部完成。", "")
    )
    val screens = sampleShuffledScreens(if (isTool) toolScreens else todayScreens, kind)
    // v117 进度持久化:退出/杀进程重进续上次屏,完成才清(SharedPreferences按kind分开)
    val ctx = LocalContext.current
    val prefs = remember { ctx.getSharedPreferences("kaogong-sample", Context.MODE_PRIVATE) }
    val pk = when (kind) { // v143 范文扩6步换新键,旧3步进度不串位;其余沿用保续学
        "today" -> "v132.$kind."
        "fanwen" -> "v143.$kind."
        else -> "v117.$kind."
    }
    fun savedInts(name: String): List<Int> =
        (prefs.getString(pk + name, "") ?: "").split(",").mapNotNull { it.toIntOrNull() }
    var screen by remember { mutableIntStateOf(prefs.getInt(pk + "screen", 0).coerceIn(0, screens.size)) }
    var feedback by remember { mutableStateOf(prefs.getString(pk + "feedback", "") ?: "") }
    var wrongPicks by remember { mutableStateOf<List<Int>>(emptyList()) } // 答错标红不恢复,attempt照常恢复
    // v117 GPT审查:无固定全局输入锁,点选水波纹立即反馈;只锁重复提交(同屏同选项300ms幂等)
    var lastSubmitAt by remember { mutableLongStateOf(0L) }
    var lastSubmitKey by remember { mutableStateOf("") }
    var completedScreens by remember { mutableStateOf(savedInts("completed")) }
    var hint by remember { mutableStateOf(prefs.getString(pk + "hint", "") ?: "") }
    var screenRetries by remember { mutableIntStateOf(prefs.getInt(pk + "retries", 0)) }
    var firstOk by remember { mutableIntStateOf(prefs.getInt(pk + "firstOk", 0)) }
    var fastOk by remember { mutableIntStateOf(prefs.getInt(pk + "fastOk", 0)) }
    var indFirstOk by remember { mutableIntStateOf(prefs.getInt(pk + "indFirstOk", 0)) }
    var assisted by remember { mutableStateOf(prefs.getBoolean(pk + "assisted", false)) }
    var startAt by remember { mutableLongStateOf(System.currentTimeMillis()) }
    var q8Reason by remember { mutableStateOf(prefs.getBoolean(pk + "q8Reason", false)) }
    var e3Picked by remember { mutableStateOf(savedInts("e3Picked")) }
    var e3Wrong by remember { mutableStateOf(savedInts("e3Wrong")) }
    var e3Submitted by remember { mutableStateOf(prefs.getBoolean(pk + "e3Submitted", false)) } // v135 删词提交制:提交后才标红
    var e6Text by remember { mutableStateOf(prefs.getString(pk + "e6Text", "") ?: "") }
    var e6Tries by remember { mutableIntStateOf(prefs.getInt(pk + "e6Tries", 0)) }
    var e6Msg by remember { mutableStateOf("") }
    var wrongAttempts by remember { mutableIntStateOf(prefs.getInt(pk + "wrongAttempts", 0)) } // v119 本步答错次数
    var wrongThisRun by remember { mutableStateOf(savedInts("wrongRun")) } // 本轮错过的步(同轮改对不清待复测)
    var formulaShown by remember { mutableStateOf(false) } // v127 卡壳自动公式卡(答错/停留90秒,每屏最多1次可收起)
    var remedy by remember { mutableStateOf(false) } // v127 补救环:回30秒微课→变式1题→原位续走
    var remedyDone by remember { mutableStateOf(false) }
    fun persist() {
        val e = prefs.edit()
        if (screen >= screens.size) {
            e.putBoolean(pk + "done", true) // v123 完成标识(首页/选课页可见),重练清掉
            listOf("screen","feedback","wrong","hint","retries","firstOk","fastOk","indFirstOk",
                "assisted","q8Reason","e3Picked","e3Wrong","e3Submitted","e6Text","e6Tries","wrongAttempts","wrongRun",
                "completed","screenId","updatedAt","contentVersion","schemaVersion","date","hintCount")
                .forEach { e.remove(pk + it) }
        } else {
            e.remove(pk + "done")
            e.putInt(pk + "screen", screen).putString(pk + "feedback", feedback)
                .putString(pk + "wrong", wrongPicks.joinToString(","))
                .putString(pk + "hint", hint).putInt(pk + "retries", screenRetries)
                .putInt(pk + "firstOk", firstOk).putInt(pk + "fastOk", fastOk)
                .putInt(pk + "indFirstOk", indFirstOk).putBoolean(pk + "assisted", assisted)
                .putBoolean(pk + "q8Reason", q8Reason)
                .putString(pk + "e3Picked", e3Picked.joinToString(","))
                .putBoolean(pk + "e3Submitted", e3Submitted)
                .putString(pk + "e3Wrong", e3Wrong.joinToString(","))
                .putString(pk + "e6Text", e6Text).putInt(pk + "e6Tries", e6Tries)
                // 会话级状态:当前屏ID/已完成屏/尝试结果(上)/申论草稿/更新时间/内容版本
                .putString(pk + "completed", completedScreens.joinToString(","))
                .putString(pk + "screenId", "$kind-$screen")
                .putLong(pk + "updatedAt", System.currentTimeMillis())
                .putString(pk + "contentVersion", APP_VERSION) // v134 内容版本与APP_VERSION统一
                .putInt(pk + "schemaVersion", 1)
                .putString(pk + "date", java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.US).format(java.util.Date()))
                .putInt(pk + "hintCount", screenRetries)
                .putInt(pk + "wrongAttempts", wrongAttempts)
                .putString(pk + "wrongRun", wrongThisRun.joinToString(","))
        }
        e.apply()
    }
    fun isDuplicateSubmit(key: String): Boolean {
        val now = System.currentTimeMillis()
        if (key == lastSubmitKey && now - lastSubmitAt < 300) return true
        lastSubmitKey = key; lastSubmitAt = now; return false
    }
    // v119 答错记账:一条线入错题本+待复测(计数同源);工具带练只记本步次数(分开,不动主任务)
    fun noteWrong() {
        wrongAttempts += 1
        if (!isTool) {
            if (screen !in wrongThisRun) wrongThisRun = wrongThisRun + screen
            recordSampleWrong(ctx, screen)
        }
    }
    fun strongHint(base: String): String {
        if (wrongAttempts < 2) return base
        val extra = if (!isTool && screen < SAMPLE_STRONG_HINTS.size) SAMPLE_STRONG_HINTS[screen]
            else "更具体：回卡片找判断依据那一句，逐项对选项，排除和依据对不上的。"
        return extra + "（已错${wrongAttempts}次，可点下方跳过，不亮答案）"
    }
    fun advance(why: String) {
        if (!isTool && screen !in wrongThisRun) clearSampleWrong(ctx, screen) // 新一轮首答对清待复测
        wrongAttempts = 0
        if (screen !in completedScreens) completedScreens = completedScreens + screen
        val secs = ((System.currentTimeMillis() - startAt) / 1000).toInt()
        if (screenRetries == 0) {
            firstOk += 1
            if (secs < 4) fastOk += 1
            if (screen == 8 || screen == 12 || screen == 13) indFirstOk += 1 // v132 独立屏:申9热身/资4换数据/资5独立
        }
        feedback = "✓ $why"
        screen += 1; wrongPicks = emptyList(); hint = ""; screenRetries = 0; formulaShown = false; remedy = false; remedyDone = false
        q8Reason = false; e3Picked = emptyList(); e3Wrong = emptyList(); e3Submitted = false
        startAt = System.currentTimeMillis()
        persist()
    }
    // 须在 advance 之后声明:Kotlin 局部函数不能前向引用(否则 Unresolved reference)
    fun skipStep() {
        // 跳过不亮正解:一条线错题/待复测已在答错时记账,这里只推进
        assisted = true
        advance("这步先跳过，已记入错题本待复测，下一轮再攻。")
    }
    fun wrong(i: Int, h: String) {
        if (i !in wrongPicks) { wrongPicks = wrongPicks + i; screenRetries += 1 }
        // v127 错因影子标签只内部记录不展示;资料步答错自动展开公式卡
        prefs.edit().putString("v127.shadow.$kind.$screen",
            if (!isTool && screen >= 9) "今年去年/式子" else "动作/钱变多").apply()
        if (!isTool && screen in 9..13) formulaShown = true // v132 资料屏答错展开今年−去年再看一遍
        noteWrong()
        hint = strongHint(h)
        persist()
    }
    val sampleScroll = rememberScrollState()
    LaunchedEffect(screen) { sampleScroll.scrollTo(0); formulaShown = false; remedy = false; remedyDone = false;
        kotlinx.coroutines.delay(90000); if (!isTool && screen in 9..13) formulaShown = true } // v132 资料屏停留≥90秒自动展开今年−去年
    DisposableEffect(Unit) { onDispose { persist() } } // 退出/后台 flush
    Column(Modifier.fillMaxSize()) {
        TopBar("工具带练", onBack)
        Column(Modifier.weight(1f).fillMaxWidth()
            .align(Alignment.CenterHorizontally)
            .verticalScroll(sampleScroll)
            .padding(horizontal = 16.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (feedback.isNotEmpty()) Text(feedback, fontSize = 14.sp, lineHeight = 21.sp,
                color = correctColor(),
                modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(correctColor().copy(alpha = 0.12f)).padding(12.dp))
            if (screen >= screens.size) {
                val judge = when {
                    isTool -> if (screenRetries == 0 && firstOk == screens.size) "已带练掌握" else "带练完成，复测确认"
                    assisted -> "辅助完成"
                    indFirstOk >= 2 && minOf(firstOk, screens.size) >= 12 && fastOk <= 2 -> "已能自己做对"
                    else -> "疑似掌握待复测"
                }
                Text("✓ 已完成 ${screens.size}/${screens.size} 步 · 系统判断：$judge", fontWeight = FontWeight.Bold, fontSize = 20.sp, color = Teal)
                Text("首答对 ${minOf(firstOk, screens.size)}/${screens.size} 屏" +
                    (if (fastOk > 0) "，其中 $fastOk 步答太快，系统按疑似掌握排复测确认" else "") +
                    (if (!isTool && sampleWrongTotal(ctx) > 0)
                        "。零基础样板错题 ${sampleWrongTotal(ctx)} · 待复测 ${sampleWrongTotal(ctx)}（下一轮首答对才清）" else "") +
                    "。下一步安排：按 1/3/7/14 天复测同型题，四档全过才算稳。",
                    fontSize = 14.sp, lineHeight = 21.sp)
                if (kind == "fanwen") Button(onClick = openEssay,
                    Modifier.fillMaxWidth().heightIn(min = 52.dp),
                    shape = RoundedCornerShape(14.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                    Text("去申论页看今日范文全文拆解", fontWeight = FontWeight.Bold, fontSize = 16.sp)
                }
                if (kind == "shizheng") Button(onClick = openShizheng,
                    Modifier.fillMaxWidth().heightIn(min = 52.dp),
                    shape = RoundedCornerShape(14.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                    Text("去每月时政看条目做题", fontWeight = FontWeight.Bold, fontSize = 16.sp)
                }
                OutlinedButton(onClick = {
                    screen = 0; feedback = ""; wrongPicks = emptyList(); hint = ""
                    screenRetries = 0; firstOk = 0; fastOk = 0; indFirstOk = 0
                    assisted = false; q8Reason = false; e3Picked = emptyList()
                    e3Wrong = emptyList(); e3Submitted = false; e6Text = ""; e6Tries = 0; e6Msg = ""
                    completedScreens = emptyList(); wrongAttempts = 0; wrongThisRun = emptyList()
                    startAt = System.currentTimeMillis()
                    persist()
                }, Modifier.fillMaxWidth().heightIn(min = 48.dp), shape = RoundedCornerShape(14.dp)) {
                    Text("重新开始一遍", fontWeight = FontWeight.Bold, fontSize = 15.sp, color = Teal)
                }
                if (kind == "bili") {
                    val biliCtx = LocalContext.current
                    OutlinedButton(onClick = {
                        biliCtx.startActivity(Intent(Intent.ACTION_VIEW,
                            Uri.parse("https://www.bilibili.com/video/BV1Jm6eYgEdf/")))
                    }, Modifier.fillMaxWidth().heightIn(min = 52.dp),
                        shape = RoundedCornerShape(14.dp)) {
                        Text("去B站看原课（链接不替代总结带练）",
                            fontWeight = FontWeight.Bold, fontSize = 15.sp, color = Teal)
                    }
                }
                Button(onClick = onBack, Modifier.fillMaxWidth().heightIn(min = 52.dp),
                    shape = RoundedCornerShape(14.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                    Text("完成", fontWeight = FontWeight.Bold, fontSize = 16.sp)
                }
            } else {
                val sc = screens[screen]
                val nextTitle = screens.getOrNull(screen + 1)?.title ?: "系统判断"
                // v132 进度:总屏数15=申论9+资料6,进度条按已完成计
                Text("进度：第${screen + 1}/${screens.size}屏 · 已完成${completedScreens.size}/${screens.size}屏" +
                    (if (!isTool) "（申论${minOf(screen, 9)}/9 · 资料${maxOf(0, screen - 9)}/6）" else "") +
                    " · 现在做：${sc.title} · 做完自动到：$nextTitle", fontSize = 13.sp,
                    fontWeight = FontWeight.Bold, color = Teal)
                AppProgress(completedScreens.size.toFloat() / screens.size, Modifier.fillMaxWidth())
                Text(sc.card, fontSize = 16.sp, lineHeight = 24.sp,
                    modifier = Modifier.fillMaxWidth().cardSurface().padding(14.dp))
                if (!isTool && screen == 13 && q8Reason) {
                    // v132 资料5第二段:式子判对后同屏算得数选答案
                    Text("式子对了：150 − 120。现在算得数，点答案。",
                        fontWeight = FontWeight.Bold, fontSize = 17.sp)
                    listOf("270万元", "20万元", "30万元").forEachIndexed { i, o ->
                        val bg = if (i in wrongPicks) MaterialTheme.colorScheme.error.copy(alpha = 0.15f)
                            else MaterialTheme.colorScheme.surfaceVariant
                        Text("${optLetter(i)}. $o", fontSize = 16.sp, lineHeight = 23.sp,
                            modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
                                .background(bg)
                                .heightIn(min = 56.dp).clickable(role = Role.Button) {
                                    if (isDuplicateSubmit("pick-$i")) return@clickable
                                    if (o == "30万元") advance("独立做对了：式子150−120，得数30万元。今年比去年多30万元。")
                                    else wrong(i, if (o == "270万元")
                                        "270是相加的得数。式子150−120是对的，只重算减法：150减120等于多少？"
                                        else "式子150−120是对的，只重算得数：150减120，十位上5减2。")
                                }.padding(14.dp))
                    }
                } else if (!isTool && screen == 4) {
                    // v135 删词提交制(三端统一):计数单一数据源=已选/应选(correctSet大小);
                    // 提交前可改选不标红、封顶;提交后才判,错的标红可点掉换,防重复提交
                    val needDel = sc.correctSet.size
                    Text(sc.q, fontWeight = FontWeight.Bold, fontSize = 17.sp)
                    if (needDel == 0 || sc.correctSet.any { it !in sc.opts.indices }) {
                        // 坏题跳过不计分,绝不自动改答案
                        Text("这道删词题数据不对，先跳过，不计分。", fontSize = 14.sp,
                            color = MaterialTheme.colorScheme.error)
                        Button(onClick = { assisted = true; advance("这题先跳过，不计分。") },
                            Modifier.fillMaxWidth().heightIn(min = 52.dp),
                            shape = RoundedCornerShape(14.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                            Text("跳过这题", fontWeight = FontWeight.Bold, fontSize = 16.sp)
                        }
                    } else {
                    Text("已选 ${e3Picked.size}/$needDel 个要删的词" +
                        if (e3Picked.size < needDel) "，再选 ${needDel - e3Picked.size} 个" else "，选满了点提交",
                        fontSize = 13.sp, fontWeight = FontWeight.Bold, color = Teal)
                    sc.opts.forEachIndexed { i, o ->
                        val bg = when {
                            e3Submitted && i in e3Wrong ->
                                MaterialTheme.colorScheme.error.copy(alpha = 0.15f)
                            i in e3Picked -> Teal.copy(alpha = 0.20f)
                            else -> MaterialTheme.colorScheme.surfaceVariant
                        }
                        Text("${optLetter(i)}. $o" + if (i in e3Picked) "  ✓已选" else "",
                            fontSize = 16.sp, lineHeight = 23.sp,
                            modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
                                .background(bg)
                                .semantics { selected = i in e3Picked }
                                .heightIn(min = 56.dp).clickable(role = Role.Button) {
                                    if (isDuplicateSubmit("del-$i")) return@clickable
                                    when {
                                        i in e3Picked -> {
                                            e3Picked = e3Picked - i
                                            e3Wrong = e3Wrong - i; e3Submitted = false; hint = ""
                                        }
                                        e3Picked.size >= needDel ->
                                            hint = "已经选满 $needDel 个了。先点掉一个，再换这个。"
                                        else -> {
                                            e3Picked = e3Picked + i
                                            e3Submitted = false; hint = ""
                                        }
                                    }
                                    persist()
                                }.padding(14.dp))
                    }
                    Button(onClick = {
                        if (e3Submitted || e3Picked.size != needDel) return@Button
                        if (isDuplicateSubmit("del-submit")) return@Button
                        if (e3Picked.toSet() == sc.correctSet) {
                            e3Submitted = true; advance(sc.why)
                        } else {
                            e3Submitted = true
                            e3Wrong = e3Picked.filter { it !in sc.correctSet }
                            if (screenRetries == 0) { screenRetries += 1; noteWrong() }
                            val wrongWords = e3Wrong.mapNotNull { sc.opts.getOrNull(it) }
                            hint = strongHint("选错了：${wrongWords.joinToString("、")} 不能删" +
                                "（「修建」是动作、「冷库」是对象，删了就不知道干了什么、干在什么上）。" +
                                "点掉标红的，再换一个，重新提交。")
                            persist()
                        }
                    }, enabled = e3Picked.size == needDel && !e3Submitted,
                        modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp),
                        shape = RoundedCornerShape(14.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = Teal,
                            disabledContainerColor = MaterialTheme.colorScheme.surfaceVariant,
                            disabledContentColor = MaterialTheme.colorScheme.onSurfaceVariant)) {
                        Text(if (e3Picked.size == needDel) "提交，看看对不对"
                            else "选满 $needDel 个才能提交（已选 ${e3Picked.size}/$needDel）",
                            fontWeight = FontWeight.Bold, fontSize = 16.sp)
                    }
                    }
                } else {
                    // v132 其余屏全点选(含范文3点选仿写),无空白书写
                    Text(sc.q, fontWeight = FontWeight.Bold, fontSize = 17.sp, lineHeight = 25.sp)
                    sc.opts.forEachIndexed { i, o ->
                        val bg = if (i in wrongPicks) MaterialTheme.colorScheme.error.copy(alpha = 0.15f)
                            else MaterialTheme.colorScheme.surfaceVariant
                        Text("${optLetter(i)}. $o", fontSize = 16.sp, lineHeight = 23.sp,
                            modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
                                .background(bg)
                                .heightIn(min = 56.dp).clickable(role = Role.Button) {
                                    if (isDuplicateSubmit("pick-$i")) return@clickable
                                    if (i == sc.ans) {
                                        if (!isTool && screen == 13) {
                                            // 资料5第一段:只判式子,对了再算得数
                                            wrongPicks = emptyList(); hint = ""; q8Reason = true
                                            feedback = "✓ ${sc.why}"
                                            persist()
                                        } else advance(sc.why)
                                    } else if (!isTool && screen == 8) {
                                        // 申9热身错:回第6屏再讲一遍,不锁进度
                                        noteWrong(); assisted = true
                                        completedScreens = completedScreens.filter { it < 5 }
                                        screen = 5; wrongPicks = emptyList(); hint = ""
                                        screenRetries = 1; startAt = System.currentTimeMillis()
                                        feedback = "再讲一遍（第6屏）：哪个是村里动手干的？钱变多的不写。看完这屏再往下走，不锁进度。"
                                        persist()
                                    } else if (!isTool && screen == 13) {
                                        // 资料5式子错:定位今年/去年,回第2或第3屏对应步
                                        noteWrong(); assisted = true
                                        val backTo = if (o == "120 − 150") 11 else 10
                                        completedScreens = completedScreens.filter { it < backTo }
                                        screen = backTo; wrongPicks = emptyList(); hint = ""
                                        q8Reason = false; screenRetries = 1
                                        startAt = System.currentTimeMillis()
                                        feedback = "再讲一遍：" +
                                            (sc.wrongHints.getOrNull(i)?.takeIf { it.isNotEmpty() } ?: sc.wrongHint)
                                        persist()
                                    } else wrong(i,
                                        sc.wrongHints.getOrNull(i)?.takeIf { it.isNotEmpty() } ?: sc.wrongHint)
                                }.padding(14.dp))
                    }
                }
                if (formulaShown && !isTool && screen in 9..13) Column(
                    Modifier.fillMaxWidth().cardSurface().padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("再看一遍：今年数 − 去年数。先找今年、去年，写出式子，再算得数。",
                        fontSize = 15.sp, lineHeight = 22.sp, fontWeight = FontWeight.Bold, color = Teal)
                    OutlinedButton(onClick = { formulaShown = false },
                        Modifier.fillMaxWidth().heightIn(min = 48.dp)) { Text("收起", color = Teal) }
                }
                if (remedy) Column(Modifier.fillMaxWidth().cardSurface().padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("回30秒微课：" + (if (!isTool && screen >= 9)
                        "今年数−去年数：今年的数写前面，先写式子再算得数。例：今年120、去年100，写120−100。"
                        else "动手干的写，钱变多的不写。例：建仓库写，收入增加不写。"),
                        fontSize = 15.sp, lineHeight = 22.sp, fontWeight = FontWeight.Bold, color = Teal)
                    Text(if (!isTool && screen >= 9) "变式：今年80万元，去年60万元，式子点哪个？"
                        else "变式：「设候车亭」是动手干的，还是钱变多？",
                        fontSize = 16.sp, fontWeight = FontWeight.Bold)
                    (if (screen % 2 == 0)
                        listOf(if (!isTool && screen >= 9) "60 − 80" else "钱变多",
                            if (!isTool && screen >= 9) "80 − 60" else "动手干的")
                     else listOf(if (!isTool && screen >= 9) "80 − 60" else "动手干的",
                            if (!isTool && screen >= 9) "60 − 80" else "钱变多")
                    ).forEachIndexed { i, o ->
                        Text("${optLetter(i)}. $o", fontSize = 16.sp,
                            modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
                                .background(MaterialTheme.colorScheme.surfaceVariant)
                                .heightIn(min = 56.dp).clickable(role = Role.Button) {
                                    if (o == "80 − 60" || o == "动手干的") { remedy = false; remedyDone = true
                                        hint = "变式对，回到原题再选。"
                                    } else hint = "变式还没对，正解不亮。回微课那句规则再选。"
                                }.padding(14.dp))
                    }
                } else if (wrongAttempts >= 2 && !remedyDone) Button(
                    onClick = { remedy = true },
                    Modifier.fillMaxWidth().heightIn(min = 52.dp),
                    shape = RoundedCornerShape(14.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                    Text("回30秒微课", fontWeight = FontWeight.Bold, fontSize = 16.sp)
                }
                if (wrongAttempts >= 2) OutlinedButton(onClick = { skipStep() },
                    Modifier.fillMaxWidth().heightIn(min = 48.dp), shape = RoundedCornerShape(14.dp)) {
                    Text(if (isTool) "跳过这步（不亮答案）" else "跳过这步（已记入错题本，待复测 · 不亮答案）",
                        fontWeight = FontWeight.Bold, fontSize = 15.sp, color = Teal)
                }
                if (hint.isNotEmpty()) Text(hint, fontSize = 14.sp, lineHeight = 21.sp,
                    color = MaterialTheme.colorScheme.error)
            }
            Spacer(Modifier.height(12.dp))
        }
    }
}

// 解析分段(同步网页v72 paras):按句切,约两句一段,不再一堵墙
fun coachParas(text: String): List<String> {
    val imgs = mutableListOf<String>()
    val protected = Regex("<img[^>]*>", RegexOption.IGNORE_CASE).replace(text) { m ->
        imgs.add(m.value); "\u0001${imgs.size - 1}\u0001"
    }
    val plain = protected.replace(Regex("<[^>]+>"), " ").trim()
    if (plain.isEmpty()) return emptyList()
    val parts = mutableListOf<String>(); val buf = StringBuilder()
    for (ch in plain) {
        buf.append(ch)
        if (ch in "。！？；") { parts.add(buf.toString()); buf.clear() }
    }
    if (buf.isNotBlank()) parts.add(buf.toString())
    val out = mutableListOf<String>(); val cur = StringBuilder()
    for (x in parts) {
        cur.append(x)
        if (cur.length >= 56) { out.add(cur.toString().trim()); cur.clear() }
    }
    if (cur.isNotBlank()) out.add(cur.toString().trim())
    return (if (out.isEmpty()) listOf(text) else out).map { para ->
        var r = para
        imgs.forEachIndexed { i, tag -> r = r.replace("\u0001$i\u0001", tag) }
        r
    }
}

// v112 步号去重+阶段合并:method自带【第X步 阶段】外层不加序号,同阶段合并一组;提示嵌入降为【阶段】
fun stageClean(t: String): String = t.replace(Regex("【第\\d+步\\s*([^】]+)】"), "【$1】")
fun methodGroups(method: List<String>): List<Pair<String, List<String>>> {
val groups = mutableListOf<Triple<String, String, MutableList<String>>>()
method.forEachIndexed { i, m ->
val mm = Regex("^【(第\\d+步\\s*[^】]+|[^】]+)】\\s*(.*)$").find(m)
val title: String; val body: String; val key: String
if (mm != null) { title = mm.groupValues[1].trim(); body = mm.groupValues[2]; key = "s:$title" }
else { val lead = m.substringBefore("："); title = if (lead.isNotEmpty() && lead.length <= 10) lead else "打法"; body = m; key = "p:${i / 2}" }
val last = groups.lastOrNull()
if (last != null && last.first == key) last.third.add(body)
else groups.add(Triple(key, title, mutableListOf(body)))
}
return groups.map { it.second to it.third.toList() }
}
// v136 解疑生成层(三端同规格):错在哪步→逐项错因→正确步骤带数→同型再练。
// 去重复对策:错因只记录,不叠通用对策句;删跨模块话术:步骤词按本课模块/标题取。
// 选项一律内容指代「…」,不写字母、不写等式式字母标注。
fun kgOptContent(o: String): String {
    var s = o.replace(Regex("<[^>]+>"), " ").replace(Regex("\\s+"), " ").trim()
    s = s.replace(Regex("^[A-H][\\s、.．:：)）]\\s*"), "")
    return if (s.length > 60) s.take(60) + "…" else s.ifEmpty { "这一项" }
}
fun kgStripLetters(s: String): String {
    var out = s
    val rules = listOf(
        Regex("[A-H]\\s*=\\s*[A-H]") to "这两项",
        Regex("(选|答案是|答案为|故选|应选|正确答案是|正确答案为)\\s*[A-H](?![A-Za-z])") to "$1这一项",
        Regex("(^|[，。；：、\\s（(])[A-H]\\s*(项|选项)(?=[，。；：、\\s）)]|$)") to "$1这一项",
        Regex("[A-H]\\s*(项|选项)(错误|正确|不对|对|错)") to "这一项$2",
        Regex("(^|[。；\\n])[A-H](?=[、，：])") to "$1这一项")
    for ((pat, tpl) in rules) out = pat.replace(out, tpl)
    return out
}
// v138 难度标尺(同步网页A P0-3):多特征估分替代纯长度——长度封顶+选项相似度+
// 数字个数/数值接近度+否定限定+问法类型+图数+解析步数;阈值与网页同(95/175)。
fun kgDiffScore(q: Question): Int {
    val stem = kgCleanTxt(q.s)
    val mat = kgCleanTxt(q.d)
    val opts = q.o.map { kgCleanTxt(it) }
    val joined = opts.joinToString("")
    var score = minOf(stem.length, 400) * 0.35 + minOf(mat.length, 800) * 0.12 +
        minOf(joined.length, 240) * 0.25
    fun grams(x: String): Set<String> =
        if (x.length >= 2) (0 until x.length - 1).map { x.substring(it, it + 2) }.toSet() else emptySet()
    if (opts.size >= 2) {
        var sim = 0.0; var pairs = 0
        for (i in opts.indices) for (j in opts.indices) if (j > i) {
            val ga = grams(opts[i]); val gb = grams(opts[j])
            val union = (ga union gb).size
            sim += if (union > 0) (ga intersect gb).size.toDouble() / union else 0.0
            pairs++
        }
        if (pairs > 0) score += sim / pairs * 70
    }
    val numText = stem + " " + joined
    val nums = Regex("\\d+(?:\\.\\d+)?").findAll(numText).count()
    score += minOf(nums, 12) * 7
    score += minOf(numText.count { it == '%' || it == '％' }, 4) * 6
    val limits = listOf("不正确", "不属于", "不符合", "不能", "必须", "只有", "除非", "至少", "至多", "所有", "任何")
        .count { stem.contains(it) }
    score += minOf(limits, 4) * 12
    val tail = stem.takeLast(60)
    if (Regex("能够从|综合分析|下列说法|推出的是").containsMatchIn(tail)) score += 26
    else if (Regex("排序|标题|意在|意图").containsMatchIn(tail)) score += 10
    val imgs = (q.s + q.o.joinToString("")).split("<img").size - 1
    score += minOf(imgs, 4) * 18
    val w = kgCleanTxt(q.w)
    score += minOf(w.count { it == '。' || it == '；' }, 10) * 6
    score += minOf(w.count { it in "=＝÷×" }, 8) * 4
    val onums = opts.mapNotNull { o ->
        Regex("-?\\d+(?:\\.\\d+)?").find(o)?.value?.toDoubleOrNull()
    }
    if (onums.size >= 3) {
        val mx = onums.maxOf { kotlin.math.abs(it) }
        val mn = onums.minOf { kotlin.math.abs(it) }
        if (mx > 0) score += maxOf(0.0, 1 - (mx - mn) / mx) * 34
    }
    return kotlin.math.round(score).toInt()
}
fun kgDiffLevel(q: Question): Int {
    val sc = kgDiffScore(q)
    return if (sc < 95) 0 else if (sc < 175) 1 else 2
}
fun kgDiffLabel(q: Question): String = listOf("易", "中", "难")[kgDiffLevel(q)] + "(估)"
fun kgModuleSteps(mod: String, title: String): List<String> = when {
    title.contains("图形") -> listOf("先分清看什么：构成、数量还是位置", "逐个点数：个数、位置、朝向写成一列", "拿每个选项对这列数，缺一个、对不上一个就排")
    mod.contains("言语") || title.contains("逻辑填空") -> listOf("先看空前空后：搭配对象和照应词", "比词义轻重、色彩和适用对象", "代回原句读一遍，卡顿的那项排掉")
    mod.contains("资料") || title.contains("资料") -> listOf("先定时间与指标：今年/去年、同比/环比", "把题干的数代入式子，先估方向和差距", "按选项差距定精度，不硬算到底")
    mod.contains("数量") || title.contains("数量") -> listOf("先列等量关系，统一单位", "把题干的数代入，一步一步算", "回代验算：得数和题干条件对不对")
    mod.contains("申论") -> listOf("先判题干要交什么，圈限定", "回材料划对应句，只抄要的那类", "删字加工成句，逐条查漏")
    mod.contains("常识") -> listOf("先找题干限定的时间、主体、范围", "逐项对事实，绝对化表述先警惕", "剩两项时比哪个与限定完全对上")
    else -> listOf("先标条件与结论，圈限定", "逐项代入条件验证", "剩两项时找决定性的那条条件")
}
fun coachExplainLines(q: Question, picked: Int?, mod: String, title: String,
                      method: List<String>): List<String> {
    // v148解疑逐项:遍历全部选项,有解析句用解析句;无则明说解析没讲+给排除动作,
    // 不编错因。模板三步降到末尾一行,不再三行占屏。
    val steps = kgModuleSteps(mod, title)
    val plain = kgStripLetters(q.w.replace(Regex("<[^>]+>"), " "))
    val sents = plain.split(Regex("(?<=[。！？；])")).map { it.trim() }
        .filter { it.length >= 4 && "真题来源" !in it && "同型再练" !in it
            && !Regex("[:：=＝]\\s*[，。；]").containsMatchIn(it)
            && !Regex("为\\s*[，。；]").containsMatchIn(it) }
    fun strictReason(i: Int): String? {
        val core = kgOptContent(q.o[i]).filter { it !in "，。；：、？！「」（）() " }
        if (core.length < 3) return null
        return sents.firstOrNull { sent ->
            sent.filter { it !in "，。；：、？！「」（）() " }.contains(core) }
    }
    val out = mutableListOf<String>()
    if (picked != null && picked in q.o.indices && picked != q.a) {
        out.add("你选「${kgOptContent(q.o[picked])}」，正确项是「${kgOptContent(q.o.getOrNull(q.a) ?: "这一项")}」。下面逐项对：")
    } else if (picked != null && picked == q.a) {
        out.add("这题对了。下面逐项对一遍，为什么只剩你选的这一项：")
    } else {
        out.add("老师选「${kgOptContent(q.o.getOrNull(q.a) ?: "这一项")}」。下面逐项对：")
    }
    q.o.indices.forEach { i ->
        val content = kgOptContent(q.o[i])
        val mine = if (i == picked) "（你选的）" else ""
        val reason = strictReason(i)
        when {
            i == q.a -> out.add("✓「$content」$mine：" +
                (reason ?: sents.firstOrNull() ?: "解析没单独讲这一项；排除动作：拿它逐条对题干限定，都对得上才留。"))
            reason != null -> out.add("✗「$content」$mine：$reason")
            else -> {
                val optNum = Regex("\\d+(?:\\.\\d+)?").find(content)?.value
                val ansNum = q.o.getOrNull(q.a)?.let {
                    Regex("\\d+(?:\\.\\d+)?").find(kgOptContent(it))?.value }
                if (optNum != null && ansNum != null && optNum != ansNum)
                    out.add("✗「$content」$mine：解析没讲这一项；它的数是 $optNum，正确项是 $ansNum，两数对不上。排除动作：回题干找决定这个数的条件，别只挑接近的数。")
                else
                    out.add("✗「$content」$mine：解析没讲这一项，不编错因。排除动作：拿它对题干的问法和限定词，找一处对不上的就划掉。")
            }
        }
    }
    sents.firstOrNull { s -> (s.any { it.isDigit() } || "=" in s)
        && "故选" !in s && "正确答案" !in s && out.none { it.contains(s) } }
        ?.let { out.add("带数看：$it") }
    out.add("三步记住：" + steps.take(3).joinToString(" → "))
    return out
}

// 错1次强提示:用本课方法/易错点拼,不含正解选项原文、不复述解析,不泄题
fun coachStrongHint(lesson: Lesson, q: Question): String {
    val answerText = q.o.getOrNull(q.a)?.trim() ?: ""
    val candidates = (lesson.method + lesson.traps)
        .map { stageClean(it).trim() }
        .filter { it.isNotEmpty() && it.length <= 110 }
        .filter { answerText.length < 3 || !it.contains(answerText) }
        .filter { !Regex("选\\s*[A-H]").containsMatchIn(it) }
    val core = candidates.firstOrNull()
        ?: "先圈题干问法和限定词，逐个选项问：和哪条限定对不上？对不上的先划掉"
    return "你刚选的和题干某条限定对不上。照这句再走一遍：$core。" +
        "例：问「不能推出」就先找和材料对不上的那项，别凭眼熟选。"
}

// 一对一带练题目卡：一次一题，先教会再刷题。照着做/换一道做可点三级提示;
// 自己做答前无提示,错1次自动强提示再选,错2次才亮正解。
// v115 把握度/错因改系统判断(见 sysConfidenceCode/sysErrTag):答后直接展开正解/解析+系统错因。
@Composable
fun CoachQuestion(q: Question, picked: Int?, scored: Boolean,
                  sourceLabel: String?, hintText: String?,
                  allowHint: Boolean = false, hintLevel: Int = 0,
                  onHintLevel: (Int) -> Unit = {},
                  onPick: (Int) -> Unit,
                  errSelected: String?,
                  onBad: (() -> Unit)? = null,
                  wrongTries: Int = 0, firstPick: Int? = null,
                  strongHint: String? = null,
                  lessonMod: String = "", lessonTitle: String = "",
                  lessonMethod: List<String> = emptyList()) {
    val ok = picked != null && picked == q.a
    val reveal = picked != null
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (sourceLabel != null) {
            Text(sourceLabel, fontSize = 12.sp, color = Teal, fontWeight = FontWeight.Bold)
        }
        EightOptTag(q.o.size)
        if (q.d.isNotEmpty()) {
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                .background(MaterialTheme.colorScheme.surfaceVariant)
                .padding(horizontal = 14.dp, vertical = 12.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("材料", fontWeight = FontWeight.Bold, color = Teal)
                RichText(q.d, 15, imgMaxHeightDp = 300)
            }
        }
        RichText(q.s, 16)
        // 三级提示在选项前：方向→方法→步骤，不给答案；用提示答对≠独立掌握
        if (allowHint && wrongTries == 0) { // 错后改自动强提示,不再手动点提示
 val hints = listOf(
"提示 1/3 · 方向：先问自己——题干到底要什么？圈限定词/信号词，再看选项。",
"提示 2/3 · 方法：" + stageClean(hintText?.takeIf { it.isNotBlank()}
?: "回到本课那句核心方法，按方法找对应条件，别凭眼熟选。"),
                "提示 3/3 · 步骤：逐项排除——每项只问一句「和题干条件对得上吗」，对不上的先划掉，剩下的再比差别。")
            hints.take(hintLevel.coerceIn(0, 3)).forEach { h ->
                Text(h, fontSize = 14.sp, lineHeight = 21.sp, color = Teal,
                    modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                        .background(Teal.copy(alpha = 0.10f)).padding(12.dp))
            }
            if (hintLevel < 3) {
                Text(if (hintLevel == 0) "卡住了？给个提示（1/3 · 方向）"
                     else "再给一级提示（${hintLevel + 1}/3 · ${if (hintLevel == 1) "方法" else "步骤"}）",
                    color = Teal, fontWeight = FontWeight.Bold, fontSize = 14.sp,
                    modifier = Modifier.clip(RoundedCornerShape(99.dp))
                        .background(Teal.copy(alpha = 0.12f))
                        .clickable(enabled = picked == null, role = Role.Button) { onHintLevel(hintLevel + 1) }
                        .padding(horizontal = 14.dp, vertical = 10.dp))
            } else {
                Text("提示已到第 3 级，自己选一个；提示后答对不算第一次就选对，会排复测。",
                    fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            if (hintLevel > 0) Text("已用提示（第 $hintLevel 级）：答对标注「提示后答对」，不算第一次就选对。",
                fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        q.o.forEachIndexed { i, opt ->
            val bg = when {
                reveal && i == q.a -> correctColor().copy(alpha = 0.20f)
                i == picked || (picked == null && i == firstPick) ->
                    MaterialTheme.colorScheme.error.copy(alpha = 0.20f)
                else -> MaterialTheme.colorScheme.surfaceVariant
            }
            val bd = when {
                reveal && i == q.a -> correctColor()
                picked == i || (picked == null && i == firstPick) ->
                    MaterialTheme.colorScheme.error
                else -> MaterialTheme.colorScheme.outlineVariant
            }
            Row(Modifier.fillMaxWidth().heightIn(min = 56.dp)
                .clip(RoundedCornerShape(14.dp)).background(bg)
                .border(1.5.dp, bd, RoundedCornerShape(14.dp))
                .clickable(enabled = picked == null && i != firstPick, role = Role.Button) {
                    onPick(i)
                }
                .padding(horizontal = 14.dp, vertical = 12.dp),
                verticalAlignment = Alignment.Top,
                horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Box(Modifier.size(30.dp).clip(CircleShape)
                    .background(if (reveal && i == q.a) correctColor()
                                else MaterialTheme.colorScheme.surfaceVariant),
                    contentAlignment = Alignment.Center) {
                    Text(optLetter(i),
                        fontWeight = FontWeight.Bold, fontSize = 14.sp,
                        color = if (reveal && i == q.a)
                            MaterialTheme.colorScheme.onPrimary
                            else MaterialTheme.colorScheme.onSurface)
                }
                Box(Modifier.weight(1f)) { RichText(opt, 15, imgMaxHeightDp = 120) }
                if (reveal && i == q.a)
                    Text("✓", color = correctColor(), fontWeight = FontWeight.Bold, fontSize = 18.sp)
                else if ((picked == i && !ok) || (picked == null && i == firstPick))
                    Text("✕", color = MaterialTheme.colorScheme.error,
                        fontWeight = FontWeight.Bold, fontSize = 18.sp)
            }
        }
        if (picked == null && wrongTries >= 1) {
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                .background(MaterialTheme.colorScheme.error.copy(alpha = 0.10f))
                .padding(horizontal = 14.dp, vertical = 12.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("选错了，先不告诉你答案。再选一次（首答已计分，这次对了不加分）",
                    fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.error,
                    fontSize = 15.sp, lineHeight = 22.sp)
                Text(strongHint ?: "先圈题干问法和限定词，逐个选项问：和哪条限定对不上？对不上的先划掉。例：问「不能推出」就先找和材料对不上的那项。",
                    fontSize = 14.sp, lineHeight = 21.sp)
            }
        }
        if (picked == null && wrongTries == 0 && onBad != null) {
            Text("题目有误，标记坏题并换一题", fontSize = 12.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.clickable { onBad() }.padding(horizontal = 8.dp, vertical = 10.dp))
        }
        if (picked != null) {
            Text((if (scored) "" else "不计分 · ") +
                if (ok && wrongTries >= 1) "二次答对 ✓ 首答不计分，看解析把第一步补上"
                else if (ok && hintLevel > 0) "提示后答对，不算第一次就选对，已排复测"
                else if (ok) "选对了 ✓ 方法对上了"
                else if (wrongTries >= 1) "两次都错 ✗ 看解析错在哪一步"
                else "选错了 ✗ 看解析错在哪一步",
                fontWeight = FontWeight.Bold,
                color = if (ok) correctColor() else MaterialTheme.colorScheme.error)
            run {
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant)
                    .padding(horizontal = 14.dp, vertical = 12.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("分步讲解", fontWeight = FontWeight.Bold, color = Teal, fontSize = 14.sp)
                    coachExplainLines(q, picked, lessonMod.ifEmpty { q.mod }, lessonTitle, lessonMethod)
                        .forEach { line ->
                            Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                                .background(MaterialTheme.colorScheme.surface).padding(12.dp)) {
                                RichText(line, 14)
                            }
                        }
                }
                // v136 错因只记录,对策只在解疑结构出现一次,不再叠系统对策行
            }
        }
    }
}

// 示范题：题干+选项+解析直接展示，教练带看
@Composable
fun CoachDemo(q: Question, demoPick: Int? = null, method: List<String> = emptyList(), lessonMod: String = "", lessonTitle: String = "", onDemoPick: (Int) -> Unit = {}) {
    // v133 只看老师做:不预测、不猜,答案与做法直接展开;看完点「看懂了」再照着做。
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("只看老师做 · 示范同难度（${kgDiffLabel(q)}，和后面自己做的题一个档），不用选。先看题干问什么，再看老师选哪项、为什么。",
            fontWeight = FontWeight.Bold, color = Teal, fontSize = 15.sp, lineHeight = 22.sp)
        if (q.d.isNotEmpty()) {
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                .background(MaterialTheme.colorScheme.surfaceVariant)
                .padding(horizontal = 14.dp, vertical = 12.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("材料", fontWeight = FontWeight.Bold, color = Teal)
                RichText(q.d, 15, imgMaxHeightDp = 300)
            }
        }
        EightOptTag(q.o.size)
        RichText(q.s, 16)
        q.o.forEachIndexed { i, opt ->
            Row(Modifier.fillMaxWidth().heightIn(min = 56.dp)
                .clip(RoundedCornerShape(14.dp))
                .background(if (i == q.a) correctColor().copy(alpha = 0.20f)
                            else MaterialTheme.colorScheme.surfaceVariant)
                .border(1.5.dp,
                    if (i == q.a) correctColor() else MaterialTheme.colorScheme.outlineVariant,
                    RoundedCornerShape(14.dp))
                .padding(horizontal = 14.dp, vertical = 12.dp),
                verticalAlignment = Alignment.Top,
                horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Box(Modifier.size(30.dp).clip(CircleShape)
                    .background(if (i == q.a) correctColor()
                                else MaterialTheme.colorScheme.surfaceVariant),
                    contentAlignment = Alignment.Center) {
                    Text(optLetter(i), fontWeight = FontWeight.Bold, fontSize = 14.sp,
                        color = if (i == q.a) MaterialTheme.colorScheme.onPrimary
                            else MaterialTheme.colorScheme.onSurface)
                }
                Box(Modifier.weight(1f)) { RichText(opt, 15, imgMaxHeightDp = 120) }
                if (i == q.a) Text("✓ 老师选这项", color = correctColor(),
                    fontWeight = FontWeight.Bold, fontSize = 14.sp)
            }
        }
        Text("老师这样做（只看第一组做法，名字都在例子后面）：",
            fontWeight = FontWeight.Bold, color = Teal, fontSize = 15.sp)
        methodGroups(method).take(1).forEach { (title, items) ->
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                .background(MaterialTheme.colorScheme.surface).padding(12.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("【$title】", fontWeight = FontWeight.Bold, color = Teal)
                items.forEach { RichText(it, 14) }
            }
        }
        Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
            .background(MaterialTheme.colorScheme.surfaceVariant)
            .padding(horizontal = 14.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text("老师这样选的理由（逐项看）", fontWeight = FontWeight.Bold, color = Teal)
            coachExplainLines(q, null, lessonMod.ifEmpty { q.mod }, lessonTitle, method).forEach { line ->
                Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(MaterialTheme.colorScheme.surface).padding(12.dp)) { RichText(line, 14) }
            }
        }
        if (demoPick == null) Button(onClick = { onDemoPick(q.a) },
            Modifier.fillMaxWidth().heightIn(min = 52.dp),
            shape = RoundedCornerShape(14.dp),
            colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
            Text("看懂了，照着做一题", fontWeight = FontWeight.Bold, fontSize = 16.sp)
        }
    }
}

// 带练链常驻任务单:题型/限定/找点/输出写作时同屏可见,不跳流程
@Composable
fun EssayTaskBar(ty: Int, lims: List<String>, output: Int, compact: Boolean = false) {
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
        .background(Teal.copy(alpha = 0.10f))
        .border(1.dp, Teal.copy(alpha = 0.30f), RoundedCornerShape(14.dp))
        .padding(horizontal = 14.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Text("📌 任务单（常驻，照这个写别答偏）：题型「${SHENTI_TYPES[ty.coerceIn(0, 5)]}」" +
            if (lims.isNotEmpty()) " · 限定：${lims.joinToString("、")}" else "",
            fontSize = 14.sp, lineHeight = 20.sp, fontWeight = FontWeight.Bold, color = Teal)
        if (!compact) {
            Text("找点：${SHENTI_CMD[ty.coerceIn(0, 5)]} 定输出：${SHENTI_OUTPUT[output.coerceIn(0, 5)]}",
                fontSize = 13.sp, lineHeight = 19.sp)
            Text("要素只写题干要的那类（${ESSAY_ELEMENT_TAGS.joinToString("/")}）；先摘材料原词保分，再写小标题，小标题后面必须写具体做法。例：「完善设施服务。设候车亭、开通预约乘车。」字数先保要素全。",
                fontSize = 13.sp, lineHeight = 19.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
fun AssemblePick(options: List<Pair<String, Boolean>>, done: Boolean,
                 onDone: (String) -> Unit) {
    // v135 拼装预选半成品:先预选 need-1 句对的(可点掉换),留1句自己选;
    // 提交制判定防蒙对——提交前只标已选不标红,提交错给人话原因可改选重交
    val need = options.count { it.second }
    var picked by remember(options) {
        mutableStateOf(options.filter { it.second }.take((need - 1).coerceAtLeast(0))
            .map { it.first })
    }
    var wrongPicked by remember(options) { mutableStateOf<List<String>>(emptyList()) }
    var submitted by remember(options) { mutableStateOf(false) }
    var msg by remember(options) { mutableStateOf("") }
    // 拼装真洗牌:正解位置不固定,同组选项顺序稳定
    val opts = shuffledIndices(options.hashCode().toLong(), options.size)
        .map { options[it] }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text((if (need > 1) "已帮你预选半成品（带 ✓已选的），可以点掉换；再自己选满 $need 句，点提交。"
            else "选 1 句，点提交看看对不对。") +
            "已选 ${picked.size}/$need 句。",
            fontSize = 13.sp, lineHeight = 19.sp, fontWeight = FontWeight.SemiBold, color = Teal)
        if (picked.isNotEmpty()) Text("已拼：" + picked.joinToString(" "),
            fontSize = 14.sp, lineHeight = 21.sp, fontWeight = FontWeight.SemiBold, color = Teal,
            modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                .background(Teal.copy(alpha = 0.10f)).padding(12.dp))
        opts.forEachIndexed { i, (opt, isRight) ->
            val chosen = opt in picked
            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
                .background(when {
                    submitted && opt in wrongPicked ->
                        MaterialTheme.colorScheme.error.copy(alpha = 0.15f)
                    chosen -> Teal.copy(alpha = 0.20f)
                    done && isRight -> Teal.copy(alpha = 0.12f)
                    else -> MaterialTheme.colorScheme.surfaceVariant
                })
                .semantics { selected = chosen }
                .clickable(enabled = !done, role = Role.Button) {
                    when {
                        chosen -> {
                            picked = picked - opt
                            wrongPicked = wrongPicked - opt
                            submitted = false; msg = ""
                        }
                        picked.size >= need ->
                            msg = "已经选满 $need 句了。先点掉一句，再换这句。"
                        else -> { picked = picked + opt; submitted = false; msg = "" }
                    }
                }.padding(horizontal = 14.dp, vertical = 12.dp).heightIn(min = 56.dp),
                verticalAlignment = Alignment.Top) {
                Text(optLetter(i), fontWeight = FontWeight.Bold, color = Teal,
                    modifier = Modifier.width(28.dp))
                Text(opt + if (chosen) "  ✓已选" else "", fontSize = 15.sp,
                    lineHeight = 22.sp, modifier = Modifier.weight(1f))
                if (chosen || (done && isRight)) Text("✓", fontWeight = FontWeight.Bold, color = Teal)
            }
        }
        if (msg.isNotEmpty()) Text(msg, fontSize = 13.sp, lineHeight = 19.sp,
            color = MaterialTheme.colorScheme.error)
        if (!done) Button(onClick = {
            if (submitted || picked.size != need) return@Button
            val rightSet = options.filter { it.second }.map { it.first }.toSet()
            if (picked.toSet() == rightSet) {
                submitted = true; msg = ""
                // 按材料原序拼,顺序不靠点选先后
                onDone(options.filter { it.first in picked.toSet() }
                    .joinToString("\n") { it.first })
            } else {
                submitted = true
                wrongPicked = picked.filter { it !in rightSet }
                msg = when {
                    wrongPicked.any { it.contains("满意") || it.contains("方便") ||
                        it.contains("减少") || it.contains("增长") } ->
                        "有一句写的是效果/变化（钱变多、日子变好），不是做法。点掉标红的，找「谁做了什么」那句，再提交。"
                    else -> "有一句是口号，没有材料里的具体做法。点掉标红的，找带材料原词那句，再提交。"
                }
            }
        }, enabled = need > 0 && picked.size == need && !submitted,
            modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp),
            shape = RoundedCornerShape(14.dp),
            colors = ButtonDefaults.buttonColors(containerColor = Teal,
                disabledContainerColor = MaterialTheme.colorScheme.surfaceVariant,
                disabledContentColor = MaterialTheme.colorScheme.onSurfaceVariant)) {
            Text(if (picked.size == need) "提交拼好的，看看对不对"
                else "选满 $need 句才能提交（已选 ${picked.size}/$need）",
                fontWeight = FontWeight.Bold, fontSize = 15.sp)
        }
        if (done) Text("✓ 已拼好，下面是拼好的半成品，可以再改。", fontSize = 13.sp,
            fontWeight = FontWeight.Bold, color = Teal)
    }
}

// v134 出口闸门一题:无提示变式(真洗牌)+白话依据二选一(位置洗牌)
@Composable
fun ExitGateCard(q: Question, slot: Int, total: Int, picked: Int?,
                 basisOk: Boolean?, basisOrder: List<Int>,
                 onPick: (Int) -> Unit, onBasis: (Boolean) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("出口题 ${slot + 1}/$total · 没提示，自己点（对2道+依据对2道才放行）。答对还要说清依据，凭感觉猜不算过。",
            fontWeight = FontWeight.Bold, fontSize = 15.sp, color = Teal)
        CoachQuestion(q, picked, scored = false,
            sourceLabel = "变式题 · 选项已洗牌", hintText = null,
            onPick = onPick, errSelected = null)
        if (picked != null) {
            Text("你选这一项的依据是？点一个：", fontWeight = FontWeight.SemiBold, fontSize = 15.sp)
            val basisOpts = listOf("题干/材料里有依据", "凭感觉猜的")
            basisOrder.forEach { bi ->
                val isRightBasis = bi == 0
                val chosen = basisOk != null && ((basisOk && isRightBasis) || (!basisOk && !isRightBasis))
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
                    .background(when {
                        basisOk == true && isRightBasis -> correctColor().copy(alpha = 0.18f)
                        chosen && basisOk == false -> MaterialTheme.colorScheme.error.copy(alpha = 0.15f)
                        else -> MaterialTheme.colorScheme.surfaceVariant
                    })
                    .clickable(enabled = basisOk == null, role = Role.Button) {
                        onBasis(isRightBasis)
                    }.padding(horizontal = 14.dp, vertical = 12.dp)
                    .heightIn(min = 52.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Text(basisOpts[bi], fontSize = 15.sp, fontWeight = FontWeight.Bold,
                        modifier = Modifier.weight(1f))
                    if (basisOk == true && isRightBasis)
                        Text("✓", fontWeight = FontWeight.Bold, color = correctColor())
                }
            }
            if (basisOk != null) Text(
                if (basisOk) "依据对了 ✓ 能在题干/材料里找到依据，才算真会。"
                else "凭感觉猜不算过：回题干/材料找依据那句，再选。",
                fontSize = 13.sp, lineHeight = 19.sp,
                color = if (basisOk) Teal else MaterialTheme.colorScheme.error)
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun CoachView(lesson: Lesson, store: Store, segment: String? = null,
              openCoachPick: () -> Unit,
              openNextCoach: (Lesson) -> Unit, openEssay: () -> Unit,
              openLessonQuiz: (Lesson) -> Unit,
              openDetail: (Lesson) -> Unit = {}, onBack: () -> Unit) {
    val isEssay = lesson.mod == "申论"
    val checklist = ESSAY_CHECK8 // v88查漏8项(要素错配/字数合规在内)
    // D1:segment直达申论段(step5含审题四步+六类);存档已beyond(step>=5)保留,
    // 不标记前置步过关、不改过关/复测门槛,上一步仍可回通用前段。
    val segTarget = if (isEssay && (segment == "essay" || segment == "liulei")) 5 else null
    val stState = remember(lesson.id, segment) {
        val o = coachObj(store, lesson.id)?.let {
            try { JSONObject(it.toString()) } catch (e: Exception) { JSONObject() }
        } ?: JSONObject()
        if (segTarget == null && !o.has("v133order")) {
            if (o.optInt("step") in 1..6) { o.put("step", 0); o.put("sub", 0) }
            o.put("v133order", true)
        }
        if (segTarget != null && o.optInt("step") < segTarget) o.put("step", segTarget)
        mutableStateOf(o)
    }
    val st by stState
 // v112 每轮随机种子并落盘:示范从同课题池轮换不固定,续学锁定不换题;旧进行中会话沿用旧日种子防题面突变
val vSeed = remember(lesson.id) {
val o0 = coachObj(store, lesson.id)
when {
o0 != null && o0.has("vSeed") -> o0.optLong("vSeed")
o0 != null && (o0.optInt("step") > 0 || o0.has("demoPick") ||
(o0.optJSONObject("answered")?.length() ?: 0) > 0) ->
lesson.id.hashCode().toLong() * 31 + System.currentTimeMillis() / 86400000L
else -> (1..999999).random().toLong()
}
}
    var coachWarn by remember(lesson.id) { mutableStateOf("") } // v82 动手练/审题点错纠偏
    // v82 角色轮换(同步网页v77):诊断/示范/模仿/变式按种子错位,独立首题不轮换
    val frontPool = remember(lesson.id) {
        (listOfNotNull(lesson.ex, lesson.ex2) + lesson.quiz)
            .filter { coachValidQ(store, it) }
            .distinctBy { it.s.replace(Regex("[\\s，。；：、？！（）()]"), "") }
    }
    // v136 难度阶梯:目标=课内题难度中位;示范(1)/照着做(2)/举一反三(3)挑最接近目标的同型题,
    // 热身(0)挑最易的;种子只作同档轮换。教多难练多难,不拿简单示范糊弄独立题。
    // v143 示范/照做/变式/热身四题一次算好缓存:旧版每重组多次排序+洗牌+改解析
    val frontQs = remember(lesson.id, vSeed, frontPool) {
        if (frontPool.isEmpty()) emptyList()
        else {
            val levels = frontPool.map { kgDiffLevel(it) }.sorted()
            val target = levels[levels.size / 2]
            val ranked = frontPool.withIndex().sortedWith(
                compareBy({ kotlin.math.abs(kgDiffLevel(it.value) - target) },
                          { ((vSeed + it.index) % 7).toInt() })).map { it.value }
            listOf(
                frontPool.minByOrNull { kgDiffLevel(it) } ?: ranked[0],
                ranked[0],
                ranked.getOrElse(1) { ranked[0] },
                ranked.getOrElse(2) { ranked.last() }
            ).map { coachVariant(it, vSeed) }
        }
    }
    fun frontQ(n: Int): Question? = frontQs.getOrNull(n)
    fun save(mut: (JSONObject) -> Unit) {
        // v143 浅拷贝触发重组:旧版每次保存整份toString+parse(含抽题题面)
        val o = shallowJsonCopy(stState.value)
        mut(o); stState.value = o
        store.putTeach5("coach", lesson.id, o)
    }
LaunchedEffect(lesson.id) {
if (coachObj(store, lesson.id)?.has("vSeed") != true) save { o -> o.put("vSeed", vSeed) }
}
    // D1:直达定位落盘(仅step前移;score/answered/过关标记不动)
    LaunchedEffect(lesson.id, segment) {
        if (segTarget != null &&
            (coachObj(store, lesson.id)?.optInt("step") ?: 0) < segTarget)
            save { o -> o.put("step", segTarget) }
    }
    var drawTick by remember(lesson.id) { mutableIntStateOf(0) }
    var drawing by remember(lesson.id) { mutableStateOf(false) }
    var drawNote by remember(lesson.id) { mutableStateOf<String?>(null) }
    var essayFirst by remember(lesson.id) { mutableStateOf(st.optString("essayFirst")) }
    var exitWriteText by remember(lesson.id) { mutableStateOf(st.optString("exitWriteText")) }
    var exitWriteMsg by remember(lesson.id) { mutableStateOf(st.optString("exitWriteMsg")) }
    var exitCheckPending by remember(lesson.id) { mutableStateOf(st.optBoolean("exitCheckPending")) }
    var exitCheckSel by remember(lesson.id) { mutableStateOf(st.optString("exitCheckSel")) } // 逗号分隔 0未点1写了2没写
    var essayRewrite by remember(lesson.id) { mutableStateOf(st.optString("essayRewrite")) }
    var jgP1 by remember(lesson.id) { mutableStateOf(st.optString("jgP1")) }
    var jgP2 by remember(lesson.id) { mutableStateOf(st.optString("jgP2")) }
    var jgMsg by remember(lesson.id) { mutableStateOf("") }
    // 申论草稿防抖落盘 + 离开时兜底保存，暂停回来接着写
    LaunchedEffect(essayFirst, essayRewrite) {
        if (!isEssay) return@LaunchedEffect
        delay(800)
        save { o ->
            o.put("essayFirst", essayFirst); o.put("essayRewrite", essayRewrite)
        }
    }
    val latestEssay by rememberUpdatedState(essayFirst to essayRewrite)
    DisposableEffect(lesson.id) {
        onDispose {
            if (isEssay) {
                val (f, r) = latestEssay
                save { o -> o.put("essayFirst", f); o.put("essayRewrite", r) }
            }
        }
    }
    // 自己做题预抽（含备用题，坏题可换）；抽不到不卡死:indQs 用课内未露面题+
    // 同模块课内题兜底凑满3道(离线首开也能过关),并明说来源,不冒充题库题
    LaunchedEffect(lesson.id, drawTick) {
        if ((stState.value.optJSONArray("drawn")?.length() ?: 0) > 0) return@LaunchedEffect
        drawing = true
        try {
            val used = (0..3).mapNotNull { frontQ(it)?.s }.toSet()
            // v138 真同型储备24道按难度贴示范分排序(教多难练多难):独立+出口都从这里取
            val demoScore = frontQ(1)?.let { kgDiffScore(it) } ?: 120
            val pool = drawLessonQuiz(store, lesson, 24)
                .filter { coachValidQ(store, it) && it.s !in used }
                .distinctBy { it.s }
                .sortedBy { kotlin.math.abs(kgDiffScore(it) - demoScore) }
                .take(10)
            // drawLessonQuiz 离线会退课内题:全是课内题时按兜底标注,不冒充题库题
            val inLessonStems = (listOfNotNull(lesson.ex, lesson.ex2) + lesson.quiz)
                .map { it.s }.toSet()
            val bankPool = pool.filter { it.s !in inLessonStems }
            if (bankPool.isEmpty()) throw Exception("题库题没抽到")
            save { o ->
                o.put("drawn", JSONArray(bankPool.map { coachQToJson(it) }))
                o.put("drawnSrc", "bank")
            }
            drawNote = if (bankPool.size < 2)
                "题库只抽到 ${bankPool.size} 道对口题，自己做其余题用课内/同模块题补齐，照常计分过关。"
            else null
        } catch (e: Exception) {
            drawNote = "现在抽不到题库题（多半是离线或首次没下载）：自己做先用本课没露面的题" +
                "和同模块课内题补齐 3 道，照常计分、能过关；联网后重新带一遍会抽题库题。"
            save { o -> o.put("drawnSrc", "fallback") }
        }
        drawing = false
    }

    val step = st.optInt("step").coerceIn(0, 7)
    val sub = st.optInt("sub").coerceIn(0, 2)
    val score = st.optInt("score")
    val drawnArr = st.optJSONArray("drawn")
    // v143 抽题解析remember:旧版每重组把10道题JSON重解析+逐题校验
    val isoTick = store.isoPackReadyTick // v147 后台解析完重组,冻结题面补齐
    val drawn = remember(drawnArr, isoTick) {
        if (drawnArr == null) emptyList()
        else (0 until drawnArr.length()).mapNotNull {
            drawnArr.optJSONObject(it)?.let { o -> coachQFromJson(o, store) }
        }.filter { coachValidQ(store, it) }
    }
    val drawnSrc = st.optString("drawnSrc")
    fun answered(slot: String): Int? {
        val a = st.optJSONObject("answered")
        return if (a != null && a.has(slot)) a.optInt(slot) else null
    }
    fun errOf(slot: String): String? = st.optJSONObject("errTags")?.optString(slot)?.ifEmpty { null }
    fun confOf(slot: String): String? = st.optJSONObject("confidence")?.optString(slot)?.ifEmpty { null }
    // 三级提示级别按槽位存 hintLevels；旧 hint 布尔（模仿题）兼容为第 1 级
    fun hintLevelOf(slot: String): Int = maxOf(
        st.optJSONObject("hintLevels")?.optInt(slot) ?: 0,
        if (slot == "mimic" && st.optBoolean("hint")) 1 else 0).coerceIn(0, 3)
    fun setHintLevel(slot: String, level: Int) = save { o ->
        val m = o.optJSONObject("hintLevels") ?: JSONObject().also { o.put("hintLevels", it) }
        m.put(slot, level.coerceIn(0, 3))
        if (slot == "mimic") o.put("hint", true) // 旧字段兼容其他端/旧版
    }
    // v115 本步题目出现时刻:系统按用时判把握度(答对>=4s确定,<4s疑似,答错不确定)
    var coachQStartAt by remember(lesson.id, step, sub) {
        mutableLongStateOf(System.currentTimeMillis())
    }
    fun firstAnswered(slot: String): Int? {
        val a = st.optJSONObject("firstAnswered")
        if (a != null && a.has(slot)) return a.optInt(slot)
        return answered(slot) // 旧会话无首答记录:已答即首答
    }
    fun wrongTriesOf(slot: String): Int =
        st.optJSONObject("wrongTries")?.optInt(slot) ?: 0
    // v129 答错机制(计分题照着做/换一道做/自己做):错1次不亮正解,给强提示再选;
    // 错2次才亮正解+解析。首答计分不变,二次答对不计分、不计自己做对数。
    // 热身一题不给再选,改错题照旧一次亮解析。
    fun pick(slot: String, q: Question, i: Int, scored: Boolean) {
        if (answered(slot) != null) return
        val ok = i == q.a
        val hintLv = hintLevelOf(slot)
        val secs = ((System.currentTimeMillis() - coachQStartAt) / 1000).toInt()
        val isFirst = firstAnswered(slot) == null
        val retryable = scored && slot != "diag"
        if (retryable && !ok && isFirst) {
            // 首答错:只记首答/错因/错题账,不落 answered,不亮正解,等再选
            val errCode = sysErrTag(lesson.mod, secs)
            save { o ->
                val fa = o.optJSONObject("firstAnswered")
                    ?: JSONObject().also { o.put("firstAnswered", it) }
                fa.put(slot, i)
                val wt = o.optJSONObject("wrongTries")
                    ?: JSONObject().also { o.put("wrongTries", it) }
                wt.put(slot, 1)
                val cm = o.optJSONObject("confidence")
                    ?: JSONObject().also { o.put("confidence", it) }
                cm.put(slot, sysConfidenceCn(false, secs))
                val m = o.optJSONObject("errTags")
                    ?: JSONObject().also { o.put("errTags", it) }
                m.put(slot, errCode)
                val am = o.optJSONObject("errActions")
                    ?: JSONObject().also { o.put("errActions", it) }
                ERR_ACTIONS[errCode]?.let { am.put(slot, it.first) }
            }
            android.os.Handler(android.os.Looper.getMainLooper()).post {
                store.record(lesson.mod, q, false, i, "一对一带练·${lesson.title}",
                    secs = secs, kpId = kpIdForLesson(lesson.id),
                    confidence = sysConfidenceCode(false, secs),
                    hint = hintLv > 0, stage = "coach", hintLevel = hintLv)
                if (q.isoQid.isEmpty() && !isIsolatedQ(q.id)) store.tagErr(qKeyOf(q), errCode)
            }
            return
        }
        val confCn = if (!isFirst && ok) "二次答对" else sysConfidenceCn(ok, secs)
        val errCode = if (ok || !isFirst) null else sysErrTag(lesson.mod, secs)
        save { o ->
            val fa = o.optJSONObject("firstAnswered")
                ?: JSONObject().also { o.put("firstAnswered", it) }
            if (!fa.has(slot)) fa.put(slot, i)
            val a = o.optJSONObject("answered") ?: JSONObject().also { o.put("answered", it) }
            a.put(slot, i)
            val cm = o.optJSONObject("confidence") ?: JSONObject().also { o.put("confidence", it) }
            if (isFirst) cm.put(slot, confCn)
            if (slot == "diag") o.put("diagSelf", when {
                ok && secs >= 4 -> "会"; ok -> "半会"; else -> "不会"
            })
            if (errCode != null) {
                val m = o.optJSONObject("errTags") ?: JSONObject().also { o.put("errTags", it) }
                m.put(slot, errCode)
                val am = o.optJSONObject("errActions") ?: JSONObject().also { o.put("errActions", it) }
                ERR_ACTIONS[errCode]?.let { am.put(slot, it.first) }
            }
            // 首答对才计分;用了提示/答太快疑似不计(照旧),二次答对不计
            if (scored && ok && isFirst && confCn != "蒙的" && hintLv == 0)
                o.put("score", o.optInt("score") + 1)
        }
        // 只记首答账:二次作答不重复计已做/错题
        if (isFirst && (scored || slot == "fix")) {
            val confCode = sysConfidenceCode(ok, secs)
            android.os.Handler(android.os.Looper.getMainLooper()).post {
                store.record(lesson.mod, q, ok, i, "一对一带练·${lesson.title}",
                    secs = secs, kpId = kpIdForLesson(lesson.id), confidence = confCode,
                    hint = hintLv > 0, stage = "coach", hintLevel = hintLv)
                if (errCode != null && slot != "diag" && q.isoQid.isEmpty() &&
                    !isIsolatedQ(q.id))
                    store.tagErr(qKeyOf(q), errCode)
            }
        }
    }
    fun replaceBad(bad: Question) {
        store.markBad(bad.id)
        val seenStems = ((0..3).mapNotNull { frontQ(it)?.s } +
            (st.optJSONArray("indFrozen")?.let { arr ->
                (0 until arr.length()).mapNotNull {
                    arr.optJSONObject(it)?.optJSONObject("q")?.optString("s") }
            } ?: emptyList())).toSet()
        val spare = drawn.firstOrNull { it.s != bad.s && it.s !in seenStems }
            ?: lessonSequence().filter { o -> o.id != lesson.id && o.mod == lesson.mod &&
                isGraphicLesson(o) == isGraphicLesson(lesson) }
                .flatMap { o -> o.quiz + listOfNotNull(o.ex, o.ex2) }
                .firstOrNull { it.s != bad.s && it.s !in seenStems && coachValidQ(store, it) }
        save { o ->
            val next = drawn.filter { it.s != bad.s }
            o.put("drawn", JSONArray(next.map { coachQToJson(it) }))
            val frozen = o.optJSONArray("indFrozen")
            if (frozen != null && spare != null) {
                for (idx in 0 until frozen.length()) {
                    val item = frozen.optJSONObject(idx) ?: continue
                    if (item.optJSONObject("q")?.optString("s") == bad.s) {
                        item.put("q", coachQToJson(coachVariant(spare, vSeed)))
                        item.put("label", "换题 · ${lesson.title} · 自己做")
                    }
                }
                o.put("indFrozen", frozen)
            }
        }
    }
    // 自己做恒3题(v129与iOS同构+离线兜底):课内未露面题 -> 题库对口题 ->
    // 本课ex/ex2未露面题 -> 同模块其他课课内题(图形课只用图形课)。
    // 全程与前4题/彼此去重;抽题失败/离线首开也凑满3道,过关可达,不再恒假。
    fun normStem(t: String) = t.replace(Regex("[\\s，。；：、？！（）()【】]"), "")
    val indCandidate: List<Pair<Question, String>> = if (isEssay) emptyList()
    else mutableListOf<Pair<Question, String>>().apply {
        val seen = (0..3).mapNotNull { frontQ(it)?.s }.map { normStem(it) }.toMutableSet()
        fun tryAdd(q: Question, label: String) {
            if (size >= 3 || !coachValidQ(store, q)) return
            val n = normStem(q.s)
            if (n in seen) return
            seen.add(n); add(coachVariant(q, vSeed) to label)
        }
        lesson.quiz.firstOrNull { coachValidQ(store, it) && normStem(it.s) !in seen }
            ?.let { tryAdd(it, "课内题 · ${lesson.title} · 自己做") }
        drawn.forEach { q0 ->
            tryAdd(q0, if (drawnSrc == "bank") "题库题 · ${lesson.title} · 自己做"
                       else "课内题 · ${lesson.title} · 自己做")
        }
        frontPool.forEach { tryAdd(it, "课内题 · ${lesson.title} · 自己做") }
        if (size < 3) {
            val others = lessonSequence().filter { o ->
                o.id != lesson.id && o.mod == lesson.mod &&
                    isGraphicLesson(o) == isGraphicLesson(lesson)
            }
            if (others.isNotEmpty()) {
                val start = (((vSeed % others.size) + others.size) % others.size).toInt()
                val rotated = others.drop(start) + others.take(start)
                for (o in rotated) {
                    if (size >= 3) break
                    (o.quiz + listOfNotNull(o.ex, o.ex2)).forEach { q ->
                        tryAdd(q, "同模块课内题 · ${o.title} · 自己做（抽不到题库题时补齐）")
                    }
                }
            }
        }
    }
    // 自己做题组进第6步即冻结落盘:抽题后到/重组都不换题,已答槽位不串题
    val indFrozenArr = st.optJSONArray("indFrozen")
    val indQs: List<Pair<Question, String>> = if (indFrozenArr != null && indFrozenArr.length() > 0)
        (0 until indFrozenArr.length()).mapNotNull { i ->
            val o = indFrozenArr.optJSONObject(i) ?: return@mapNotNull null
            val q = o.optJSONObject("q")?.let { coachQFromJson(it, store) } ?: return@mapNotNull null
            q to o.optString("label", "自己做")
        } else indCandidate
    LaunchedEffect(step, drawing) {
        if (!isEssay && step == 5 && stState.value.optJSONArray("indFrozen") == null &&
            indCandidate.isNotEmpty()) {
            save { o ->
                o.put("indFrozen", JSONArray(indCandidate.map { (q, label) ->
                    JSONObject().put("q", coachQToJson(q)).put("label", label)
                }))
            }
        }
    }
    // v134 出口闸门:独立步后3道无提示变式(真洗牌)+依据二选一;
    // 对>=2且依据>=2过关,不过回示范降档一轮,仍不过标未掌握放行
    val exitRound = st.optInt("exitRound")
    val exitCandidate: List<Question> = run {
        val seen = ((0..3).mapNotNull { frontQ(it)?.s } + indQs.map { it.first.s })
            .map { normStem(it) }.toMutableSet()
        // v138 出口优先drawn真同型储备(重试轮次在储备内后移),储备不够才退课内变式,不冒充同型
        val pool = (drawn.drop(exitRound * 3) + drawn.take(exitRound * 3) + frontPool + lessonSequence()
            .filter { o -> o.id != lesson.id && o.mod == lesson.mod &&
                isGraphicLesson(o) == isGraphicLesson(lesson) }
            .flatMap { o -> o.quiz + listOfNotNull(o.ex, o.ex2) })
            .filter { coachValidQ(store, it) }
        val rotated = pool
        val out = mutableListOf<Question>()
        for (q in rotated) {
            if (out.size >= 3) break
            val n = normStem(q.s)
            if (n in seen) continue
            seen.add(n)
            out.add(coachVariant(q, vSeed + 999 + exitRound * 1000L + out.size * 1000003L))
        }
        if (out.size < 3) {
            for (q in rotated) {
                if (out.size >= 3) break
                if (out.any { normStem(it.s) == normStem(q.s) }) continue
                out.add(coachVariant(q, vSeed + 555 + exitRound * 1000L + out.size * 1000003L))
            }
        }
        out
    }
    val exitFrozenArr = st.optJSONArray("exitFrozen")
    val exitQs: List<Question> = if (exitFrozenArr != null && exitFrozenArr.length() > 0)
        (0 until exitFrozenArr.length()).mapNotNull { i ->
            exitFrozenArr.optJSONObject(i)?.let { coachQFromJson(it, store) }
        }.filter { coachValidQ(store, it) }
    else exitCandidate
    LaunchedEffect(step, sub, exitRound) {
        val inExitPhase = step == 5 && (isEssay || sub >= indQs.size)
        if (inExitPhase && stState.value.optJSONArray("exitFrozen") == null &&
            exitCandidate.isNotEmpty()) {
            save { o -> o.put("exitFrozen",
                JSONArray(exitCandidate.map { coachQToJson(it) })) }
        }
    }
    fun exitAns(slot: Int): Int? {
        val a = st.optJSONObject("exitAns")
        return if (a != null && a.has(slot.toString())) a.optInt(slot.toString()) else null
    }
    fun exitBasisOk(slot: Int): Boolean? {
        val a = st.optJSONObject("exitBasis")
        return if (a != null && a.has(slot.toString())) a.optBoolean(slot.toString()) else null
    }
    val exitIdx = st.optInt("exitIdx").coerceIn(0, maxOf(0, exitQs.size))
    val exitDoneCount = exitQs.indices.count { exitAns(it) != null && exitBasisOk(it) != null }
    val exitAllDone = exitQs.isEmpty() || exitDoneCount >= exitQs.size
    // v135 出口统一:复用已露面题明示且不算独立;只数未露面题,对>=2且依据>=2才放行
    val exitSeenStems = ((0..3).mapNotNull { frontQ(it)?.s } + indQs.map { it.first.s })
        .map { normStem(it) }.toSet()
    val exitFreshIdx = exitQs.indices.filter { normStem(exitQs[it].s) !in exitSeenStems }
    val exitReusedCount = exitQs.size - exitFreshIdx.size
    val exitFreshCorrect = exitFreshIdx.count { exitAns(it) == exitQs[it].a }
    val exitFreshBasis = exitFreshIdx.count { exitBasisOk(it) == true }
    val exitPassNow = exitQs.isNotEmpty() && exitFreshIdx.size >= 2 &&
        exitFreshCorrect >= 2 && exitFreshBasis >= 2
    // exit_passed(放行)与 mastery(掌握)分开:放行≠掌握,1/3/7延迟复测全过才 mastered
    val exitResolved = st.optBoolean("exit_passed") || st.optBoolean("exitPass") ||
        st.optBoolean("exitSelfChecked") || st.optBoolean("released") ||
        st.optBoolean("exitUnmastered") || exitQs.isEmpty()
    fun pickExit(slot: Int, q: Question, i: Int) {
        if (exitAns(slot) != null) return
        save { o ->
            val a = o.optJSONObject("exitAns") ?: JSONObject().also { o.put("exitAns", it) }
            a.put(slot.toString(), i)
        }
        android.os.Handler(android.os.Looper.getMainLooper()).post {
            store.record(lesson.mod, q, i == q.a, i, "出口闸门·${lesson.title}",
                kpId = kpIdForLesson(lesson.id), stage = "coach")
        }
    }
    fun resolveExit() {
        when {
            exitPassNow -> save { o ->
                o.put("exitPass", true); o.put("exit_passed", true)
                o.put("exitUnmastered", false); o.put("mastery", "pending")
                o.put("exitReused", exitReusedCount)
                if (!isEssay) { o.put("step", 6); o.put("sub", 0) }
            }
            exitRound == 0 -> save { o ->
                // 不过回示范降档:重看示范一轮,再做一组新变式
                o.put("exitRound", 1); o.put("step", 0); o.put("sub", 0)
                o.put("exitIdx", 0); o.remove("exitAns"); o.remove("exitBasis")
                o.remove("exitFrozen")
                o.put("exitNote", "出口闸门没过：回示范再看一遍老师怎么做，降档重带一轮，再做一组新变式。")
            }
            else -> save { o ->
                o.put("exitPass", false); o.put("exit_passed", false)
                o.put("exitUnmastered", true); o.put("mastery", "unmastered")
                o.put("exitReused", exitReusedCount)
                if (!isEssay) { o.put("step", 6); o.put("sub", 0) }
            }
        }
    }
    // 改错题:优先没露过面的题(本课/题库备用/同模块),不拿刚做过的题充数
    val fixQ: Question? = run {
        val seen = ((0..3).mapNotNull { frontQ(it)?.s } + indQs.map { it.first.s })
            .map { normStem(it) }.toSet()
        val pool = (frontPool + drawn + lessonSequence()
            .filter { o -> o.id != lesson.id && o.mod == lesson.mod &&
                isGraphicLesson(o) == isGraphicLesson(lesson) }
            .flatMap { o -> o.quiz + listOfNotNull(o.ex, o.ex2) })
        pool.firstOrNull { coachValidQ(store, it) && normStem(it.s) !in seen }
            ?.let { coachVariant(it, vSeed) }
            ?: lesson.quiz.firstOrNull()
    }
    val scoredTotal = (if (frontQ(2)?.let { coachValidQ(store, it) } == true) 1 else 0) +
        (if (frontQ(3)?.let { coachValidQ(store, it) } == true) 1 else 0) +
        if (isEssay) 0 else indQs.size
    // 过关线与随堂测同口径(基础七成/进阶八成):正常5题需4对;降级4题需3对,不再全对才过
    val passLine = if (scoredTotal > 0) lessonPassLine(lesson, scoredTotal) else 0
    val seq = mandatorySequence()
    val nextLesson = if (isElectiveLesson(lesson.id))
        mandatorySequence().firstOrNull { !lessonGatePassed(store, it) }
    else seq.getOrNull(seq.indexOfFirst { it.id == lesson.id } + 1)
    // 过关:自己做至少答2道且首答对>=2,总分达过关线;自己做恒3道,离线也能过
    val indAnswered = (0..2).count { answered("ind$it") != null }
    val indScore = (0..2).count { sub ->
        val a = firstAnswered("ind$sub"); val q = indQs.getOrNull(sub)?.first
        a != null && q != null && a == q.a && confOf("ind$sub") != "蒙的" &&
            confOf("ind$sub") != "不会"
    }
    fun coachPass(): Boolean {
        if (isEssay) {
            val lp = st.optJSONObject("liuleiPick")
            val liuleiOk = if (lp == null) 0 else lp.keys().asSequence().count { k ->
                val idx = k.toIntOrNull() ?: -1
                idx in LIULEI.indices && lp.optInt(k) == LIULEI[idx].type
            }
            return essayFirst.trim().length >= 20 &&
                essayRewrite.trim().length >= 20 && essayRewrite.trim() != essayFirst.trim() &&
                !essayRewrite.contains("___") &&
                st.optBoolean("jgQDone") && st.optBoolean("jgP1Ok") && st.optBoolean("jgP2Ok") &&
                liuleiOk >= 2
        }
        if (indAnswered < 2) return false
        return scoredTotal >= 3 && score >= passLine && indScore >= minOf(2, indAnswered)
    }
    // v148:申论带练永不finalPass(自查只放行released,过关走随堂测计数);
    // 行测仍coachPass+出口过关。
    fun finalPass(): Boolean = !isEssay && coachPass() &&
        (st.optBoolean("exit_passed") || st.optBoolean("exitPass"))
    fun essayReleased(): Boolean = isEssay && coachPass() &&
        (st.optBoolean("exitSelfChecked") || st.optBoolean("exitUnmastered"))
    fun finish() {
        val pass = finalPass()
        val released = essayReleased() // v148申论自查/未掌握只记released不记pass
        store.coachWriteback()
        val wasRecorded = st.optBoolean("recorded")
        save { o ->
            o.put("step", 7); o.put("done", true); o.put("pass", pass)
            o.put("released", released || o.optBoolean("released"))
            if (isEssay) { o.put("exitPass", false); o.put("exit_passed", false) }
            else if (!o.has("exit_passed")) o.put("exit_passed", o.optBoolean("exitPass"))
            if (isEssay) o.put("mastery", "unmastered") // v148自查不算掌握,旧pending也纠正
            else if (!o.has("mastery") || o.optString("mastery").isEmpty())
                o.put("mastery", if (o.optBoolean("exit_passed")) "pending" else "unmastered")
            o.put("total", scoredTotal)
            o.put("retryDay", if (pass || released) "" else addDaysStr(1))
            if (isEssay) {
                o.put("essayFirst", essayFirst); o.put("essayRewrite", essayRewrite)
            }
        }
        scheduleExitReview(store, lesson.id) // v135 1/3/7天延迟复测排期:全过才升掌握,放行≠掌握
        // 行测过关才记课程过关（5 计分题 ≥4）；申论写作不判分，不冒充过关
        if (!isEssay && pass && !wasRecorded) {
            store.recordLesson(lesson, score, scoredTotal.coerceAtLeast(1), passLine)
            save { o -> o.put("recorded", true) }
        }
    }
    fun reset() {
        essayFirst = ""; essayRewrite = ""
        drawNote = null
        val o = JSONObject()
        stState.value = o
        store.putTeach5("coach", lesson.id, o)
        drawTick += 1
    }
    val coachLines = listOf(
        "看我做：我做一遍给你看，你只看三件事——题干问什么、老师选哪项、为什么。例：先看问法那句，再看每个选项，不用自己选。",
        "照着做：照刚才老师的做法，你自己点一个选项，这道计分。选错会先给提示让你再选一次，不直接亮答案。例：先圈问法，再逐个排除对不上的选项。",
        "记一句话：只记下面这一句，名字都在例子后面。例：先把这句在心里默念一遍，再点下一步。",
        "换一道做：换一道新题，做法还是刚才那一句，你再点一次，这道计分。例：题目变了，第一步先干什么不变。",
        "热身一题：这道不计分，照刚才的做法点一个。例：拿不准也先点一个，别空着，点完看解析。",
        if (isEssay) "自己拼：先点题干要你交什么，再点选对的句子拼成一段，拼好才改。例：先点做法句，别点效果句和口号。只查漏、不判分。"
        else "自己做 ${indQs.size} 道，再过出口闸门 3 道变式：答前没提示，你自己点选项，还要选依据。例：先圈问法，再排除，最后选剩下的那个。",
        "改错题：先看下面易错点，想想自己刚才栽没栽；再做一道没见过的题。例：上次错在漏看问法，这次先圈问法再选。",
        "看结果：过了就进下一课；没过明天同类题再带一遍。例：点下面按钮就能继续，不用自己找入口。"
    )

    LaunchedEffect(step, isEssay) {
        if (isEssay && step == 5 && stState.value.optString("jCause").isEmpty())
            save { o -> o.put("jCause", "漏点") }
    }
    Column(Modifier.fillMaxSize()) {
        TopBar("一对一带练 · ${lesson.id} ${lesson.title}", onBack)
        Column(Modifier.weight(1f).fillMaxWidth()
            .align(Alignment.CenterHorizontally)
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 16.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            // v135 步数统一:总步数按实际展开算(自己做+出口逐题计),不再标8步走十几步
            val coachTotalSteps = if (isEssay) 8 + exitQs.size
                else 5 + indQs.size + exitQs.size + 2
            val coachNowStep = when {
                step < 5 -> step + 1
                step == 5 && isEssay -> 6 + minOf(exitIdx, exitQs.size)
                step == 5 && sub < indQs.size -> 5 + sub + 1
                step == 5 -> 5 + indQs.size + minOf(exitIdx, exitQs.size) + 1
                step == 6 -> coachTotalSteps - 1
                else -> coachTotalSteps
            }.coerceIn(1, coachTotalSteps)
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("第 $coachNowStep/$coachTotalSteps 步 · ${COACH_STEP_NAMES[step]}" +
                    (if (step == 5 && !isEssay && sub < indQs.size)
                        "（自己做 ${sub + 1}/${indQs.size}）"
                     else if (step == 5 && !isEssay && exitQs.isNotEmpty())
                        "（出口 ${minOf(exitIdx + 1, exitQs.size)}/${exitQs.size}）" else "") +
                    (if (isEssay) " · 写作不判分" else " · 计分 $score/$scoredTotal"),
                    fontSize = 13.sp, fontWeight = FontWeight.Bold, color = Teal,
                    modifier = Modifier.weight(1f))
                Text("选课", color = Teal, fontWeight = FontWeight.Bold, fontSize = 13.sp,
                    modifier = Modifier.clip(RoundedCornerShape(8.dp))
                        .clickable(role = Role.Button) { openCoachPick() }
                        .padding(horizontal = 8.dp, vertical = 6.dp))
                Text("回看讲解", color = Teal, fontWeight = FontWeight.Bold, fontSize = 13.sp,
                    modifier = Modifier.clip(RoundedCornerShape(8.dp))
                        .clickable(role = Role.Button) { openDetail(lesson) }
                        .padding(horizontal = 8.dp, vertical = 6.dp))
                Text("暂停续学", color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 13.sp,
                    modifier = Modifier.clip(RoundedCornerShape(8.dp))
                        .clickable(role = Role.Button) { onBack() }
                        .padding(horizontal = 8.dp, vertical = 6.dp))
            }
            AppProgress(coachNowStep.toFloat() / coachTotalSteps.coerceAtLeast(1), Modifier.fillMaxWidth())
            if (step == 0 && store.reviewDue.isNotEmpty()) {
                Text("⏰ 到期复测 ${store.reviewDue.size} 道 · 回「学习」页一对一带练卡先清",
                    fontSize = 13.sp, fontWeight = FontWeight.Bold, color = Teal,
                    modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(99.dp))
                        .background(Teal.copy(alpha = 0.10f))
                        .padding(horizontal = 14.dp, vertical = 9.dp))
            }
            Text("🧑‍🏫 ${coachLines[step]}", fontSize = 15.sp, lineHeight = 22.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                    .background(Teal.copy(alpha = 0.10f)).padding(14.dp))
            if (st.optString("exitNote").isNotEmpty() && step == 0) {
                Text(st.optString("exitNote"), fontSize = 14.sp, lineHeight = 20.sp,
                    fontWeight = FontWeight.SemiBold, color = MaterialTheme.colorScheme.error,
                    modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                        .background(MaterialTheme.colorScheme.error.copy(alpha = 0.08f))
                        .padding(12.dp))
            }
            if (drawNote != null && step >= 5) {
                Text(drawNote!!, fontSize = 13.sp, lineHeight = 19.sp,
                    color = MaterialTheme.colorScheme.error)
            }

            when (step) {
                0 -> {
                    val q = frontQ(1)
                    if (q != null && coachValidQ(store, q)) CoachDemo(q, demoPick = if (st.has("demoPick")) st.optInt("demoPick") else null, method = lesson.method, lessonMod = lesson.mod, lessonTitle = lesson.title, onDemoPick = { save { o -> o.put("demoPick", it) } })
                    else Text("这课没有示范题，直接照着做。", fontSize = 14.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                1 -> {
                    val q = frontQ(2)
                    if (q != null && coachValidQ(store, q)) {
                        CoachQuestion(q, answered("mimic"), scored = true,
                            sourceLabel = "照着做 · 同难度（${kgDiffLabel(q)}）· 计分，照刚才的方法点", lessonMod = lesson.mod, lessonTitle = lesson.title, lessonMethod = lesson.method,
                            hintText = lesson.method.getOrNull(1) ?: lesson.method.firstOrNull(),
                            allowHint = true, hintLevel = hintLevelOf("mimic"),
                            onHintLevel = { setHintLevel("mimic", it) },
                            onPick = { i -> pick("mimic", q, i, scored = true) },
                            errSelected = errOf("mimic"),
                            wrongTries = wrongTriesOf("mimic"),
                            firstPick = firstAnswered("mimic"),
                            strongHint = coachStrongHint(lesson, q))
                    } else {
                        Text("这课没有照着做的题，直接换一道做。", fontSize = 14.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
                2 -> {
                    if (lesson.sum.isNotEmpty()) {
                        Text(lesson.sum, fontSize = 17.sp, lineHeight = 26.sp,
                            fontWeight = FontWeight.Bold)
                    }
                    sampleCardText(lesson.id)?.let {
                        Text(it, fontSize = 15.sp, lineHeight = 23.sp)
                    }
 val groups = methodGroups(lesson.method)
if (groups.isNotEmpty()) {
Text("只记这一组做法（共 ${lesson.method.size} 条，这里只留最要紧的一组）",
fontSize = 13.sp, fontWeight = FontWeight.Bold, color = Teal)
groups.take(1)
.forEach { (title, items) ->
Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
.background(MaterialTheme.colorScheme.surface).padding(12.dp),
verticalArrangement = Arrangement.spacedBy(6.dp)) {
Text("【$title】", fontWeight = FontWeight.Bold, color = Teal, fontSize = 15.sp)
items.forEach { Text(it, fontSize = 15.sp, lineHeight = 23.sp)}
}
}
}
                    if (lesson.sum.isEmpty() && lesson.method.isEmpty()) {
                        Text("本课讲解数据缺失，请更新到最新版。", fontSize = 14.sp,
                            color = MaterialTheme.colorScheme.error)
                    }
                    // v82 动手练:点错纠偏,点对才走(同步网页v81)
                    coachDrill(lesson.id, vSeed)?.let { dr ->
                        Text("动手练 · ${dr.title}（点错纠偏，点对才走）", fontWeight = FontWeight.Bold,
                            fontSize = 15.sp, color = Teal)
                        Text(dr.q, fontSize = 15.sp, lineHeight = 23.sp)
                        val drillOrder = shuffledIndices(vSeed + lesson.id.hashCode(), dr.o.size)
                        val drillOpts = drillOrder.map { dr.o[it] }
                        val drillAns = drillOrder.indexOf(dr.a)
                        drillOpts.forEachIndexed { i, opt ->
                            val done = st.optBoolean("drillDone")
                            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
                                .background(if (done && i == drillAns) Teal.copy(alpha = 0.12f)
                                    else MaterialTheme.colorScheme.surfaceVariant)
                                .clickable(role = Role.Button) {
                                    if (i == drillAns) {
                                        coachWarn = ""
                                        save { o -> o.put("drillDone", true) }
                                    } else coachWarn = "不对：" + dr.wrong + " 再点一次。"
                                }.padding(horizontal = 14.dp, vertical = 12.dp)
                                .heightIn(min = 56.dp),
                                verticalAlignment = Alignment.Top) {
                                Text(optLetter(i), fontWeight = FontWeight.Bold,
                                    color = Teal, modifier = Modifier.width(28.dp))
                                Text(opt, fontSize = 15.sp, lineHeight = 22.sp,
                                    modifier = Modifier.weight(1f))
                                if (done && i == drillAns) Text("✓", fontWeight = FontWeight.Bold, color = Teal)
                            }
                        }
                        if (coachWarn.isNotEmpty() && !st.optBoolean("drillDone")) {
                            Text(coachWarn, fontSize = 14.sp, lineHeight = 21.sp,
                                color = MaterialTheme.colorScheme.error)
                        }
                        if (st.optBoolean("drillDone")) {
                            Text("✅ 动手练对了：${dr.why}", fontSize = 14.sp, lineHeight = 21.sp, color = Teal)
                        }
                    }
                }
                3 -> {
                    val q = frontQ(3)
                    if (q != null && coachValidQ(store, q)) {
                        CoachQuestion(q, answered("variant"), scored = true,
                            sourceLabel = "举一反三 · 同型同难度（${kgDiffLabel(q)}）· 计分，方法不变", lessonMod = lesson.mod, lessonTitle = lesson.title, lessonMethod = lesson.method,
                            hintText = lesson.method.firstOrNull(),
                            allowHint = true, hintLevel = hintLevelOf("variant"),
                            onHintLevel = { setHintLevel("variant", it) },
                            onPick = { i -> pick("variant", q, i, scored = true) },
                            errSelected = errOf("variant"),
                            wrongTries = wrongTriesOf("variant"),
                            firstPick = firstAnswered("variant"),
                            strongHint = coachStrongHint(lesson, q))
                    } else {
                        Text("这课没有换一道做的题，直接自己做。", fontSize = 14.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
                4 -> {
                    val q = frontQ(0)
                    if (q != null && coachValidQ(store, q)) {
                        CoachQuestion(q, answered("diag"), scored = false,
                            sourceLabel = "热身一题 · 不计分，照刚才的做法点", hintText = null, lessonMod = lesson.mod, lessonTitle = lesson.title, lessonMethod = lesson.method,
                            onPick = { i -> pick("diag", q, i, scored = false) },
                            errSelected = errOf("diag"))
                    } else {
                        Text("这课没有热身题，直接自己做。", fontSize = 14.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
                5 -> {
                    if (isEssay) {
                      val shentiPhase = if (st.has("shentiPhase")) st.optInt("shentiPhase")
                          else if (essayFirst.isNotBlank()) 4 else 0 // 旧进度不打回重审
                      if (segment == "liulei" && shentiPhase < 5) {
                        Text("六类辨析短训（直达）：先练这 2 句分清要素，下面审题四步照常走，不跳过关门槛。",
                            fontSize = 13.sp, lineHeight = 19.sp, fontWeight = FontWeight.Bold,
                            color = Teal)
                        LiuleiDrill(st, vSeed, { jgMsg = it }) { mut -> save(mut) }
                        if (jgMsg.isNotEmpty()) Text(jgMsg, fontSize = 13.sp,
                            lineHeight = 19.sp,
                            color = if (jgMsg.startsWith("✅")) Teal
                                else MaterialTheme.colorScheme.error)
                      }
                      if (shentiPhase < 5) {
                        // v82 申论审题四步交互(同步网页v81):一次一问,选错拦截
                        when (shentiPhase) {
                            0 -> {
                                Text("第一步先点：别读材料，只看题干最后一句，点它要你交什么。例：题干问「有什么问题」就点问题；问「怎么办」就点对策。",
                                    fontSize = 15.sp, lineHeight = 23.sp, fontWeight = FontWeight.SemiBold)
                                ShentiOpts(SHENTI_TYPES) { i ->
                                    val exp = SHENTI_EXPECT[lesson.id] ?: (0..5).toList()
                                    if (i in exp) {
                                        coachWarn = ""
                                        save { o -> o.put("shentiType", i); o.put("shentiPhase", 1) }
                                    } else coachWarn = "这课先按「${exp.joinToString(" / ") { SHENTI_TYPES[it] }}」练：说因为不是办法，说要才是对策；问问题只找负面。再选一次。"
                                }
                                OutlinedButton(onClick = {
                                    coachWarn = "看题干动词：概括问题=问题类；为什么/成因=原因类；建议/怎么办=对策类；做法经验=成效类；谈理解评价=分析类；写一篇/公文=文章公文类。"
                                }, shape = RoundedCornerShape(14.dp)) {
                                    Text("拿不准，给我提示", color = Teal)
                                }
                            }
                            1 -> {
                                Text("第二步点要圈住的词：至少点 3 个，对象和材料范围不能丢。例：「根据材料2，概括该县做法，不超过200字」就圈材料2、该县做法、200字。",
                                    fontSize = 15.sp, lineHeight = 23.sp, fontWeight = FontWeight.SemiBold)
                                val lims = st.optJSONArray("shentiLimits")?.let { arr ->
                                    (0 until arr.length()).map { arr.optString(it) }
                                } ?: emptyList()
                                SHENTI_LIMITS.forEach { v ->
                                    val sel = v in lims
                                    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
                                        .background(if (sel) Teal.copy(alpha = 0.12f)
                                            else MaterialTheme.colorScheme.surfaceVariant)
                                        .clickable(role = Role.Button) {
                                            val next = if (sel) lims - v else lims + v
                                            coachWarn = ""
                                            save { o -> o.put("shentiLimits", JSONArray(next)) }
                                        }.padding(horizontal = 14.dp, vertical = 12.dp)
                                        .heightIn(min = 52.dp),
                                        verticalAlignment = Alignment.Top) {
                                        Text(if (sel) "☑" else "☐", fontWeight = FontWeight.Bold,
                                            color = if (sel) Teal else MaterialTheme.colorScheme.onSurfaceVariant,
                                            modifier = Modifier.width(28.dp))
                                        Text(v, fontSize = 15.sp, lineHeight = 22.sp,
                                            modifier = Modifier.weight(1f))
                                    }
                                }
                                val limOk = lims.size >= 3 && SHENTI_LIMITS[0] in lims && SHENTI_LIMITS[1] in lims
                                Button(onClick = {
                                    coachWarn = ""
                                    save { o -> o.put("shentiPhase", 2) }
                                }, enabled = limOk,
                                    modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp),
                                    shape = RoundedCornerShape(14.dp),
                                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                                    Text(if (limOk) "圈好了，去分段找点" else "至少圈3个，对象+范围不能丢",
                                        fontSize = 15.sp, fontWeight = FontWeight.Bold)
                                }
                            }
                            2 -> {
                                Text("第三步点先找哪类句子：题干要什么就先找什么，不用六类找齐。例：要写做法，就先找「谁做了什么」的句子；人数变多那种是结果，先放一边。",
                                    fontSize = 15.sp, lineHeight = 23.sp, fontWeight = FontWeight.SemiBold)
                                ShentiOpts(SHENTI_FIND) { i ->
                                    val ty = if (st.has("shentiType")) st.optInt("shentiType") else -1
                                    if (ty >= 0 && i != ty) {
                                        coachWarn = "找点要对题型：你判的是「${SHENTI_TYPES[ty]}」，先找对应句，别把原因当对策、表现当原因。再选。"
                                    } else {
                                        coachWarn = ""
                                        save { o -> o.put("shentiFind", i); o.put("shentiPhase", 3) }
                                    }
                                }
                            }
                            3 -> {
                                Text("第四步点最后交成什么样：只写题干要的部分，多写不加分。例：要做法就一条一条写「谁+做什么」，像「加密班次。班车每30分钟一趟」这样。",
                                    fontSize = 15.sp, lineHeight = 23.sp, fontWeight = FontWeight.SemiBold)
                                ShentiOpts(SHENTI_OUTPUT) { i ->
                                    val ty = if (st.has("shentiType")) st.optInt("shentiType") else -1
                                    if (ty >= 0 && i != ty) {
                                        coachWarn = "输出要对题型：你判的是「${SHENTI_TYPES[ty]}」，交「${SHENTI_OUTPUT[ty]}」。问题/原因/对策别混交。再选。"
                                    } else {
                                        coachWarn = ""
                                        save { o -> o.put("shentiOutput", i); o.put("shentiPhase", 4) }
                                    }
                                }
                            }
                            else -> {
                                Text("最后点对这句话：合上材料，一句话说清要交什么。例：「只写该县的做法，分条写，200字内。」选对就开始写。",
                                    fontSize = 15.sp, lineHeight = 23.sp, fontWeight = FontWeight.SemiBold)
                                ShentiOpts(listOf("要什么、不要什么、写成什么样", "材料讲了什么就写什么", "先想金句和事例再说")) { i ->
                                    if (i != 0) {
                                        coachWarn = "复述要答清三件事：要什么、不要什么、写成什么样。再选。"
                                    } else {
                                        coachWarn = ""
                                        save { o -> o.put("shentiPhase", 5) }
                                    }
                                }
                            }
                        }
                        if (coachWarn.isNotEmpty()) {
                            Text(coachWarn, fontSize = 14.sp, lineHeight = 21.sp,
                                color = MaterialTheme.colorScheme.error)
                        }
                      } else {
                        val essayTy = if (st.has("shentiType"))
                            st.optInt("shentiType").coerceIn(0, 5) else 0
                        val essayLims = st.optJSONArray("shentiLimits")?.let { arr ->
                            (0 until arr.length()).map { arr.optString(it) }
                        } ?: emptyList()
                        if (segment == "liulei") {
                            Text("六类辨析短训（直达）：先练这 2 句，后面加工/初写照常。",
                                fontSize = 13.sp, lineHeight = 19.sp,
                                fontWeight = FontWeight.Bold, color = Teal)
                            LiuleiDrill(st, vSeed, { jgMsg = it }) { mut -> save(mut) }
                            if (jgMsg.isNotEmpty()) Text(jgMsg, fontSize = 13.sp,
                                lineHeight = 19.sp,
                                color = if (jgMsg.startsWith("✅")) Teal
                                    else MaterialTheme.colorScheme.error)
                        }
                        if (st.has("shentiType")) EssayTaskBar(essayTy, essayLims,
                            st.optInt("shentiOutput", essayTy))
                        // v88材料加工五步示范+3加工练(定位判要素/提取转化/合并成句)
                        val jg = jiagongSet(vSeed, lesson.id, false) // v139 18套按课题型选材
                        Text("材料加工五步 · 示范（${jg.title}，原创练手）", fontWeight = FontWeight.Bold,
                            fontSize = 15.sp, color = Teal)
                        Text("五步：①定位原文 ②提取意思 ③转化规范概括 ④合并同类 ⑤总括词+具体内容成句。\n材料：${jg.mat}\n${jg.demo}\n下面亲手加工，系统判采分点齐不齐；陌生材料能独立这样写，才算掌握。",
                            fontSize = 14.sp, lineHeight = 21.sp)
                        Text("加工练1 · 定位判要素：${jg.q}", fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
                        val jgOrder = shuffledIndices(vSeed + 4242, jg.o.size)
                        jgOrder.forEachIndexed { pos, i ->
                            val opt = jg.o[i]
                            val done = st.optBoolean("jgQDone")
                            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                                .background(if (done && i == jg.a) Teal.copy(alpha = 0.12f)
                                    else MaterialTheme.colorScheme.surfaceVariant)
                                .clickable(role = Role.Button) {
                                    if (i == jg.a) { jgMsg = "✅ " + jg.why
                                        save { o -> o.put("jgQDone", true) } }
                                    else jgMsg = "不对：" + jg.wrong + " 再点一次。"
                                }.padding(horizontal = 12.dp, vertical = 10.dp),
                                verticalAlignment = Alignment.Top) {
                                Text(optLetter(pos), fontWeight = FontWeight.Bold,
                                    color = Teal, modifier = Modifier.width(28.dp))
                                Text(opt, fontSize = 14.sp, lineHeight = 20.sp, modifier = Modifier.weight(1f))
                                if (done && i == jg.a) Text("✓", fontWeight = FontWeight.Bold, color = Teal)
                            }
                        }
                        if (segment != "liulei")
                            LiuleiDrill(st, vSeed, { jgMsg = it }) { mut -> save(mut) }
                        Text("加工练2 · 点选拼一句（不用空白写）", fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
                        Text("点一句：前面一句带头的话，后面是材料里的具体做法。例：" + jg.p1.model,
                            fontSize = 13.sp, lineHeight = 19.sp)
                        AssemblePick(listOf(
                            jg.p1.model to true,
                            "群众很满意，出行更方便了。" to false,
                            "要努力提升服务水平，让群众满意。" to false),
                            done = st.optBoolean("jgP1Ok")) { assembled ->
                            jgP1 = assembled
                            val (ok, msg) = judgeProduce(assembled, jg.p1, jg.mat); jgMsg = msg
                            save { o -> o.put("jgP1", assembled); o.put("jgP1Ok", ok) }
                        }
                        Text("加工练3 · 再点选拼一句（只写做法）", fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
                        Text("点一句只写做法的，别把效果写进来。例：" + jg.p2.model,
                            fontSize = 13.sp, lineHeight = 19.sp)
                        AssemblePick(listOf(
                            jg.p2.model to true,
                            "客流量增长了，群众投诉减少了。" to false,
                            "要努力提升服务水平，让群众满意。" to false),
                            done = st.optBoolean("jgP2Ok")) { assembled ->
                            jgP2 = assembled
                            val (ok, msg) = judgeProduce(assembled, jg.p2, jg.mat); jgMsg = msg
                            save { o -> o.put("jgP2", assembled); o.put("jgP2Ok", ok) }
                        }
                        if (jgMsg.isNotEmpty()) Text(jgMsg, fontSize = 13.sp, lineHeight = 19.sp,
                            color = if (jgMsg.startsWith("✅") || jgMsg.startsWith("采分点齐")) Teal
                                else MaterialTheme.colorScheme.error)
                        lesson.ex?.let {
                            Text("参照题面：${cleanHtml(it.s)}", fontSize = 14.sp,
                                lineHeight = 21.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        if (st.has("shentiType")) EssayTaskBar(essayTy, essayLims,
                            st.optInt("shentiOutput", essayTy), compact = true)
                        Text("照这个样子写：材料原句 → 一句要点 → 写成一段", fontWeight = FontWeight.Bold,
                            fontSize = 14.sp, color = Teal)
                        Text("①材料原句：${jg.mat.take(60)}…\n②照这样写一句：${jg.p1.model}\n③成段时：先写一句总括，再一条一条写细节，每条都带材料里的原词。",
                            fontSize = 13.sp, lineHeight = 20.sp,
                            modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                                .background(MaterialTheme.colorScheme.surfaceVariant)
                                .padding(horizontal = 12.dp, vertical = 10.dp))
                        Text("先拼第一版（${essayFirst.length} 字）", fontWeight = FontWeight.Bold,
                            fontSize = 15.sp, color = Teal)
                        if (essayFirst.isBlank()) {
                            Text("已预选一句做法句（半成品，可点掉换），再自己选一句、点提交，拼好才出现可改的半成品，不用空白写。",
                                fontSize = 13.sp, lineHeight = 19.sp)
                            AssemblePick(listOf(
                                jg.p1.model to true,
                                jg.p2.model to true,
                                (jg.mat.split("。").firstOrNull { it.length in 8..40 }?.plus("。")
                                    ?: "群众很满意，出行更方便了。") to false,
                                jiagongSet(vSeed, lesson.id, true).p1.model to false),
                                done = false) { assembled -> essayFirst = assembled }
                        } else OutlinedTextField(essayFirst, { essayFirst = it },
                            Modifier.fillMaxWidth().height(150.dp),
                            placeholder = { Text("拼好的半成品在这里改：每条前面一句带头的话，后面写材料做法。") })
                        essayElementHint(essayFirst, essayTy).takeIf { it.isNotEmpty() }?.let {
                            Text(it, fontSize = 13.sp, lineHeight = 19.sp,
                                color = MaterialTheme.colorScheme.error)
                        }
                        // v135 查漏默认已写:每项默认算已写、旁显材料依据,只标系统查出的例外,
                        // 不用逐项点已写/未写;提交前系统再核对例外
                        Text("查漏：默认都已写，只看标出来的例外",
                            fontWeight = FontWeight.Bold, fontSize = 15.sp, color = Teal)
                        val checkBasis = listOf(
                            "材料依据：任务单题型「${SHENTI_TYPES[essayTy.coerceIn(0, 5)]}」",
                            "材料依据：只写题干要的那类（${ESSAY_ELEMENT_TAGS.joinToString("/")}）",
                            "材料依据：「${jg.mat.take(36)}…」",
                            "材料依据：「${jg.mat.take(36)}…」原词",
                            "材料依据：同类合并成一条",
                            "材料依据：例「完善设施服务。设候车亭、开通预约乘车」",
                            "材料依据：字数以题干为准，先保要素全",
                            "材料依据：一条一条写，每条带材料原词")
                        val checkExceptions = mutableMapOf<Int, String>()
                        if (essayFirst.trim().length < 20)
                            checkExceptions[2] = "第一版还太短（${essayFirst.trim().length} 字），要点可能没写全"
                        if (essayFirst.isNotBlank() && !essayFirst.contains("。") &&
                            !essayFirst.contains("；"))
                            checkExceptions[5] = "还没分句：每条后面加句号"
                        if (essayFirst.contains("___") || essayRewrite.contains("___"))
                            checkExceptions[3] = "还有 ___ 空没填，填上材料原词"
                        if (essayRewrite.isNotBlank() &&
                            essayRewrite.trim() == essayFirst.trim())
                            checkExceptions[4] = "重写和第一版一字不改，把漏的补进去"
                        Text("默认已写 ${checklist.size - checkExceptions.size}/${checklist.size} 项" +
                            if (checkExceptions.isEmpty()) "，没有例外，不用逐项点，接着往下。"
                            else "，只标 ${checkExceptions.size} 项例外，补完例外就行。",
                            fontSize = 13.sp, lineHeight = 19.sp, color = Teal)
                        checklist.forEachIndexed { i, item ->
                            val ex = checkExceptions[i]
                            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                                .background(if (ex == null) MaterialTheme.colorScheme.surfaceVariant
                                    else MaterialTheme.colorScheme.error.copy(alpha = 0.10f))
                                .padding(horizontal = 12.dp, vertical = 10.dp),
                                verticalAlignment = Alignment.Top) {
                                Text(if (ex == null) "✓已写" else "⚠例外",
                                    color = if (ex == null) Teal
                                        else MaterialTheme.colorScheme.error,
                                    fontWeight = FontWeight.Bold, fontSize = 13.sp,
                                    modifier = Modifier.width(56.dp))
                                Column(Modifier.weight(1f),
                                    verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                    Text(item, fontSize = 14.sp, lineHeight = 20.sp)
                                    Text(checkBasis.getOrElse(i) { "" } +
                                        if (ex != null) "\n例外：$ex" else "",
                                        fontSize = 12.sp, lineHeight = 17.sp,
                                        color = if (ex == null)
                                            MaterialTheme.colorScheme.onSurfaceVariant
                                        else MaterialTheme.colorScheme.error)
                                }
                            }
                        }
                        if (essayFirst.isNotBlank()) {
                            Text("对照初写：${essayFirst}", fontSize = 13.sp, lineHeight = 19.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        Text("系统猜测的错因（可能不准）：漏点（对照查漏清单补采分点，二次重写补齐）。",
                            fontSize = 13.sp, lineHeight = 19.sp, color = Teal)
                        if (st.has("shentiType")) EssayTaskBar(essayTy, essayLims,
                            st.optInt("shentiOutput", essayTy), compact = true)
                        Text("补漏重写（${essayRewrite.length} 字，不能和第一版一字不改）",
                            fontWeight = FontWeight.Bold, fontSize = 15.sp, color = Teal)
                        if (essayRewrite.isBlank()) {
                            Text("不用空白重写：点下面生成半成品，第一版已放进去，再把漏的补到空里。",
                                fontSize = 13.sp, lineHeight = 19.sp)
                            Button(onClick = {
                                essayRewrite = essayFirst.trim() + "\n补一条：___：___。"
                            }, enabled = essayFirst.isNotBlank(),
                                modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp),
                                shape = RoundedCornerShape(14.dp),
                                colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                                Text("生成补漏半成品", fontWeight = FontWeight.Bold, fontSize = 15.sp)
                            }
                        } else OutlinedTextField(essayRewrite, { essayRewrite = it },
                            Modifier.fillMaxWidth().height(150.dp),
                            placeholder = { Text("把 ___ 换成漏的那条：前面一句带头的话，后面写材料做法。") })
                        essayElementHint(essayRewrite, essayTy).takeIf { it.isNotEmpty() }?.let {
                            Text(it, fontSize = 13.sp, lineHeight = 19.sp,
                                color = MaterialTheme.colorScheme.error)
                        }
                        Text("提交前系统检查：初写/重写/空填完由系统判断 · " +
                            "初写 ${essayFirst.length} 字 → 重写 ${essayRewrite.length} 字 · " +
                            if (essayRewrite.trim() == essayFirst.trim() && essayFirst.isNotBlank())
                                "重写与初写相同，先改再交" else "限定/要素/字数对任务单再核一遍",
                            fontSize = 13.sp, lineHeight = 19.sp, color = Teal)
                        // v88好句对照 + v92一稿二稿diff
                        val jg2 = jiagongSet(vSeed, lesson.id, false)
                        Text("好句对照：你的重写 vs 加工示范句", fontWeight = FontWeight.Bold,
                            fontSize = 15.sp, color = Teal)
                        Text("示范：${jg2.p1.model}\n对照看：总括词有没有、采分点齐不齐、有没有自行发挥。",
                            fontSize = 13.sp, lineHeight = 20.sp)
                        if (essayFirst.isNotBlank() && essayRewrite.isNotBlank()) {
                            Text("一稿→二稿对照（红删绿增）", fontWeight = FontWeight.Bold, color = Teal)
                            ShentiFourStepRecap()
                            DraftDiffText(essayFirst, essayRewrite)
                        }
                        Text("写完去申论页用智能批改逐采分查漏：只查漏、不判分，漏了哪点补哪点。",
                            fontSize = 13.sp, lineHeight = 19.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                        OutlinedButton(onClick = openEssay,
                            modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
                            shape = RoundedCornerShape(14.dp)) {
                            Text("去申论页 智能批改逐采分查漏", color = Teal, fontSize = 15.sp)
                        }
                        // v139 申论出口:换新材料自己写一段,判分与网页同规则,不再3道选择题
                        if (essayFirst.trim().length >= 20 &&
                            essayRewrite.trim().length >= 20 && !exitResolved) {
                            val jgAlt = jiagongSet(vSeed, lesson.id, true)
                            Text("出口检验 · 换新材料自己写", fontWeight = FontWeight.Bold,
                                fontSize = 15.sp, color = Teal)
                            Text("新材料 · ${jgAlt.title}：${jgAlt.mat}", fontSize = 14.sp,
                                lineHeight = 21.sp)
                            Text("只写${jgAlt.want}，简短完整就行。写完逐个采分点对照自查，系统不凭词表判写没写；自查完成只算出口自查，未验证会写。",
                                fontSize = 13.sp, lineHeight = 19.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant)
                            OutlinedTextField(exitWriteText, { exitWriteText = it },
                                Modifier.fillMaxWidth().height(130.dp),
                                placeholder = { Text("自己写：管方向的话＋材料原词，分条写…") })
                            if (exitWriteMsg.isNotEmpty()) Text(exitWriteMsg, fontSize = 13.sp,
                                lineHeight = 19.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant)
                            Button(onClick = {
                                val r = kgJudgeExitWrite(exitWriteText, jgAlt)
                                when {
                                    r.ok -> { exitWriteMsg = r.msg
                                        exitCheckPending = true; exitCheckSel = ""
                                        save { o -> o.put("exitWriteText", exitWriteText)
                                            o.put("exitWriteMsg", r.msg)
                                            o.put("exitCheckPending", true); o.put("exitCheckSel", "") } }
                                    r.copyOnly -> { exitWriteMsg = r.msg
                                        save { o -> o.put("exitWriteText", exitWriteText)
                                            o.put("exitWriteMsg", r.msg) } } // 照抄不计失败
                                    else -> {
                                        val fails = st.optInt("exitWriteFails") + 1
                                        if (fails >= 3) { exitWriteMsg = r.msg
                                            save { o -> o.put("exitWriteText", exitWriteText)
                                                o.put("exitWriteMsg", r.msg)
                                                o.put("exitWriteFails", fails)
                                                o.put("exitPass", false); o.put("exit_passed", false)
                                                o.put("exitUnmastered", true)
                                                o.put("mastery", "unmastered") } }
                                        else { exitWriteMsg = if (fails == 2)
                                                r.msg + "\n已试2次，给你示范句对照改：「" + jgAlt.p1.model +
                                                    "」照这个句式把材料原词填进去。" else r.msg
                                            save { o -> o.put("exitWriteText", exitWriteText)
                                                o.put("exitWriteMsg", exitWriteMsg)
                                                o.put("exitWriteFails", fails) } }
                                    }
                                }
                            }, enabled = exitWriteText.length >= 10,
                                modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp),
                                shape = RoundedCornerShape(14.dp),
                                colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                                Text("写好了，去逐点自查", fontWeight = FontWeight.Bold, fontSize = 15.sp)
                            }
                            if (exitCheckPending) {
                                // v139改二轮 逐点自查:材料原句+同义示例,学生点写了/没写
                                val jgAlt2 = jiagongSet(vSeed, lesson.id, true)
                                val points = kgExitPoints(jgAlt2)
                                val sel = exitCheckSel.split(",").map { it.toIntOrNull() ?: 0 }
                                    .let { it + List(maxOf(0, points.size - it.size)) { 0 } }
                                Text("逐个采分点对照自查", fontWeight = FontWeight.Bold, fontSize = 15.sp, color = Teal)
                                points.forEachIndexed { i, p ->
                                    Text("采分点：${p.label}\n材料原句：「${p.mat}」" +
                                        if (p.syn.isNotEmpty()) "\n同义说法示例：${p.syn.joinToString(" / ")}（换这类说法写了也算）" else "",
                                        fontSize = 13.sp, lineHeight = 19.sp)
                                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                        OutlinedButton(onClick = {
                                            val ns = sel.toMutableList(); ns[i] = 1
                                            exitCheckSel = ns.joinToString(",")
                                            save { o -> o.put("exitCheckSel", exitCheckSel) }
                                        }) { Text(if (sel[i] == 1) "✓ 写了" else "写了") }
                                        OutlinedButton(onClick = {
                                            val ns = sel.toMutableList(); ns[i] = 2
                                            exitCheckSel = ns.joinToString(",")
                                            save { o -> o.put("exitCheckSel", exitCheckSel) }
                                        }) { Text(if (sel[i] == 2) "✗ 没写" else "没写") }
                                    }
                                }
                                Button(onClick = {
                                    val miss = points.filterIndexed { i, _ -> sel[i] == 2 }
                                    if (miss.isEmpty()) {
                                        exitCheckPending = false
                                        exitWriteMsg = "出口自查完成（未验证会写，不算过关、不算掌握）。复测和智能批改才查真水平。"
                                        // v148:自查只置exitSelfChecked+released,不置exitPass(不算过关)
                                        save { o -> o.put("exitCheckPending", false)
                                            o.put("exitSelfChecked", true); o.put("exitUnverified", true)
                                            o.put("released", true)
                                            o.put("exitWriteMsg", exitWriteMsg)
                                            o.put("exitPass", false); o.put("exit_passed", false)
                                            o.put("exitUnmastered", false); o.put("mastery", "unmastered") }
                                    } else {
                                        val fails = st.optInt("exitSelfFails") + 1
                                        if (fails >= 2) {
                                            exitCheckPending = false
                                            save { o -> o.put("exitCheckPending", false)
                                                o.put("exitSelfFails", fails)
                                                o.put("exitPass", false); o.put("exit_passed", false)
                                                o.put("exitUnmastered", true); o.put("mastery", "unmastered") }
                                        } else {
                                            exitCheckPending = false; exitCheckSel = ""
                                            exitWriteMsg = "你自查没写：" + miss.joinToString("；") {
                                                "${it.label}（材料原句：「${it.mat}」）" } +
                                                "。回去把这几点补进稿子，再交一次自查。"
                                            save { o -> o.put("exitCheckPending", false)
                                                o.put("exitCheckSel", ""); o.put("exitSelfFails", fails)
                                                o.put("exitWriteMsg", exitWriteMsg) }
                                        }
                                    }
                                }, enabled = sel.take(points.size).none { it == 0 },
                                    modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp),
                                    shape = RoundedCornerShape(14.dp),
                                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                                    Text("自查完了，继续", fontWeight = FontWeight.Bold, fontSize = 15.sp)
                                }
                            }
                        } else if (exitResolved) {
                            Text(if (st.optBoolean("exit_passed") || st.optBoolean("exitPass"))
                                    "出口自查完成（未验证会写，不算过关），1/3/7 天复测换新材料再写。"
                                else "出口自写未掌握，已放行，明天复测。",
                                fontSize = 14.sp, fontWeight = FontWeight.Bold, color = Teal)
                            if (exitWriteMsg.isNotEmpty()) Text(exitWriteMsg, fontSize = 13.sp,
                                lineHeight = 19.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                      }
                    } else if (sub < indQs.size) {
                        val (q, label) = indQs[sub]
                        Text("自己做 ${sub + 1}/${indQs.size} · 没提示，自己点",
                            fontSize = 13.sp, fontWeight = FontWeight.Bold, color = Teal)
                        CoachQuestion(q, answered("ind$sub"), scored = true,
                            sourceLabel = label + " · 难度${kgDiffLabel(q)}（不高于示范一级）", hintText = null,
                            lessonMod = lesson.mod, lessonTitle = lesson.title, lessonMethod = lesson.method,
                            onPick = { i -> pick("ind$sub", q, i, scored = true) },
                            errSelected = errOf("ind$sub"),
                            onBad = if (q.id != 0) ({ replaceBad(q) }) else null,
                            wrongTries = wrongTriesOf("ind$sub"),
                            firstPick = firstAnswered("ind$sub"),
                            strongHint = coachStrongHint(lesson, q))
                        if (drawing) {
                            Text("题库题还在抽，这道先做不耽误；抽不到会用课内/同模块题补齐。",
                                fontSize = 12.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    } else if (indQs.isEmpty()) {
                        Text("自己做的题还没备好，点下面重新抽；抽不到也会用课内题补齐。",
                            fontSize = 14.sp, lineHeight = 21.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                        OutlinedButton(onClick = {
                            save { o -> o.remove("drawn"); o.remove("drawnSrc")
                                o.remove("indFrozen") }
                            drawTick += 1
                        }, shape = RoundedCornerShape(14.dp)) {
                            Text("重新抽题", color = Teal)
                        }
                    } else {
                        // v134 出口闸门:独立步后3道变式+依据,不过回示范/未掌握放行
                        if (exitQs.isEmpty()) {
                            Text("出口变式题没备好：先不算放行，明天复测补上；下面按钮先去改错题。",
                                fontSize = 14.sp, lineHeight = 21.sp, color = Teal)
                        } else if (!exitAllDone) {
                            val slot = exitIdx.coerceIn(0, exitQs.size - 1)
                            ExitGateCard(exitQs[slot], slot, exitQs.size,
                                exitAns(slot), exitBasisOk(slot),
                                shuffledIndices(vSeed + slot * 31L + exitRound * 7L, 2),
                                onPick = { i -> pickExit(slot, exitQs[slot], i) },
                                onBasis = { ok -> save { o ->
                                    val a = o.optJSONObject("exitBasis")
                                        ?: JSONObject().also { o.put("exitBasis", it) }
                                    a.put(slot.toString(), ok)
                                } })
                            if (exitAns(slot) != null && exitBasisOk(slot) != null &&
                                slot < exitQs.size - 1) {
                                Button(onClick = { save { o -> o.put("exitIdx", slot + 1) } },
                                    Modifier.fillMaxWidth().heightIn(min = 52.dp),
                                    shape = RoundedCornerShape(14.dp),
                                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                                    Text("下一道出口变式", fontWeight = FontWeight.Bold, fontSize = 15.sp)
                                }
                            }
                        } else {
                            Text("出口结果（只数没见过的题）：对 $exitFreshCorrect/${exitFreshIdx.size} · 依据对 $exitFreshBasis/${exitFreshIdx.size}" +
                                (if (exitReusedCount > 0) "。其中 $exitReusedCount 道是回看题（刚见过），不算独立。" else "。") +
                                when {
                                    exitPassNow -> "过关 ✓ 去改错题。"
                                    exitRound == 0 -> "没过（没见过的题要对至少2道、依据至少2道）：回示范降档重带一轮。"
                                    else -> "仍没过：标未掌握先放行，明天复测变式，不锁死。"
                                },
                                fontSize = 15.sp, lineHeight = 22.sp, fontWeight = FontWeight.SemiBold,
                                color = if (exitPassNow) Teal
                                    else MaterialTheme.colorScheme.error)
                            Button(onClick = { resolveExit() },
                                Modifier.fillMaxWidth().heightIn(min = 52.dp),
                                shape = RoundedCornerShape(14.dp),
                                colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                                Text(when {
                                    exitPassNow -> "出口过关，去改错题"
                                    exitRound == 0 -> "回示范降档重带"
                                    else -> "标未掌握，先放行"
                                }, fontWeight = FontWeight.Bold, fontSize = 15.sp)
                            }
                        }
                    }
                }
                6 -> {
                    if (lesson.traps.isNotEmpty()) {
                        Text("本课易错点", fontWeight = FontWeight.Bold, fontSize = 16.sp,
                            color = MaterialTheme.colorScheme.error)
                        lesson.traps.forEach {
                            Text("· $it", fontSize = 15.sp, lineHeight = 23.sp)
                        }
                    }
                    val q = fixQ
                    if (q != null && coachValidQ(store, q)) {
                        CoachQuestion(q, answered("fix"), scored = false,
                            lessonMod = lesson.mod, lessonTitle = lesson.title, lessonMethod = lesson.method,
                            sourceLabel = "改错题 1 道 · 不计入 $scoredTotal 道计分题",
                            hintText = null,
                            onPick = { i -> pick("fix", q, i, scored = false) },
                            errSelected = errOf("fix"),
                            onBad = if (q.id != 0 && lesson.quiz.getOrNull(3) == null)
                                ({ replaceBad(q) }) else null)
                    } else {
                        Text("这课没有改错题，直接看结果。", fontSize = 14.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
                else -> {
                    val pass = st.optBoolean("pass")
                    if (isEssay) {
                        // v148结果页申论不显示选择题计数,只说放行/未验证
                        Text(if (st.optBoolean("released") || st.optBoolean("exitSelfChecked"))
                                "本课已放行（自查完成，未验证会写，不算过关）"
                             else "本课训练完成（写作不判分，不算过关）",
                            fontWeight = FontWeight.Bold, fontSize = 18.sp, color = Teal)
                        Text("初写 ${essayFirst.length} 字 → 二次重写 ${essayRewrite.length} 字 · " +
                            "系统查漏已判断（不用勾选）",
                            fontSize = 14.sp, lineHeight = 21.sp)
                        Text(if (st.optBoolean("released") || st.optBoolean("exitSelfChecked"))
                                 "去申论页 AI 逐采分查漏，再用随堂测确认过关；随堂测达线才记过关。"
                             else if (st.optBoolean("exitUnmastered"))
                                 "出口闸门未掌握，先放行：明天复测变式，申论页逐采分查漏补齐。"
                             else "重写或出口闸门未完成：补齐再结课，或明天同型再带。",
                            fontSize = 14.sp, lineHeight = 21.sp)
                        OutlinedButton(onClick = openEssay,
                            modifier = Modifier.fillMaxWidth().heightIn(min = 50.dp),
                            shape = RoundedCornerShape(14.dp)) {
                            Text("去申论页 智能批改逐采分查漏（查漏不判分）", color = Teal, fontSize = 15.sp)
                        }
                        OutlinedButton(onClick = { openLessonQuiz(lesson) },
                            modifier = Modifier.fillMaxWidth().heightIn(min = 50.dp),
                            shape = RoundedCornerShape(14.dp)) {
                            Text("去随堂测过关", color = Teal, fontSize = 15.sp)
                        }
                    } else {
                        Text("$score / $scoredTotal", fontWeight = FontWeight.Bold,
                            fontSize = 32.sp, color = Teal)
                        Text(if (pass) "过关 ✓ 这一课带过了，进下一课。"
                             else "未过关（需 ≥$passLine）：明天 ${st.optString("retryDay").ifEmpty { addDaysStr(1) }} 同型再带这一课，先看下面错因。",
                            fontWeight = FontWeight.Bold, fontSize = 16.sp, lineHeight = 23.sp,
                            color = if (pass) correctColor()
                                else MaterialTheme.colorScheme.error)
                    }
                    val errObj = st.optJSONObject("errTags")
                    val errNames = if (errObj == null) emptyList()
                        else errObj.keys().asSequence()
                            .map { errName(errObj.optString(it)) }
                            .filter { it.isNotEmpty() }.distinct().toList()
                    if (errNames.isNotEmpty()) {
                        Text("本课系统猜测的错因（可能不准）：${errNames.joinToString("、")}",
                            fontSize = 14.sp, lineHeight = 21.sp)
                    }
                    errObj?.keys()?.asSequence()?.map { k -> errObj?.optString(k) ?: "" }
                        ?.filter { it.isNotEmpty() }?.distinct()?.forEach { code ->
                            ErrActionRow(code, kpIdForLesson(lesson.id),
                                onCoach = { reset() },
                                onSimilar = { openLessonQuiz(lesson) })
                        }
                    if (st.optBoolean("hint") || (st.optJSONObject("hintLevels")?.length() ?: 0) > 0) {
                        Text("计分练习用了提示：提示后答对不算第一次就选对，已排复测；下次同型题先自己做，提示留到最后。",
                            fontSize = 13.sp, lineHeight = 19.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Text("出口复测：1 天 ${addDaysStr(1)} · 3 天 ${addDaysStr(3)} · " +
                        "7 天 ${addDaysStr(7)}，「学习」页到期卡做 1 道变式。" +
                        "答错的题另进错题本 1/3/7/14 复测队列，四档全过才移出。",
                        fontSize = 13.sp, lineHeight = 20.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    if (isEssay) Text("出口：换新材料自写+逐采分点自查" +
                        (if (st.optBoolean("exitSelfChecked")) "已完成（未验证会写，不算过关、不算掌握）"
                         else if (st.optBoolean("exitUnmastered")) "未掌握已放行，明天复测"
                         else "未完成") +
                        "。复测排期 1/3/7 天，换新材料再写。",
                        fontSize = 13.sp, lineHeight = 20.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    else Text("出口：没见过的题对 $exitFreshCorrect/${exitFreshIdx.size} · 依据对 $exitFreshBasis/${exitFreshIdx.size}" +
                        (if (exitReusedCount > 0) " · 回看题 $exitReusedCount 道不算独立" else "") +
                        when {
                            st.optString("mastery") == "mastered" -> " · 已掌握 ✓（延迟复测全过）"
                            st.optBoolean("exit_passed") || st.optBoolean("exitPass") ->
                                " · 已放行，还不算掌握，1/3/7 天复测全过才算掌握"
                            st.optBoolean("exitUnmastered") -> " · 未掌握已放行，明天复测"
                            exitQs.isEmpty() -> " · 变式没备好，明天复测补"
                            else -> ""
                        } + "。复测排期 1/3/7 天，「学习」页到期卡做 1 道变式。",
                        fontSize = 13.sp, lineHeight = 20.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    if (nextLesson != null && (pass || st.optBoolean("released") || st.optBoolean("exitSelfChecked") || st.optBoolean("exitUnmastered"))) {
                        Button(onClick = { openNextCoach(nextLesson) },
                            modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp),
                            shape = RoundedCornerShape(14.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                            Text("下一课一对一带练 · ${nextLesson.id} ${nextLesson.title}",
                                fontSize = 15.sp, maxLines = 1,
                                overflow = TextOverflow.Ellipsis)
                        }
                    }
                    OutlinedButton(onClick = { reset() },
                        modifier = Modifier.fillMaxWidth().heightIn(min = 50.dp),
                        shape = RoundedCornerShape(14.dp)) {
                        Text(if (pass) "重新带一遍" else "现在就重带一遍", color = Teal, fontSize = 15.sp)
                    }
                    OutlinedButton(onClick = onBack,
                        modifier = Modifier.fillMaxWidth().heightIn(min = 50.dp),
                        shape = RoundedCornerShape(14.dp)) {
                        Text("回「学习」页", color = Teal, fontSize = 15.sp)
                    }
                }
            }

            if (step < 7) {
                // v115 错因系统判定,不再自报门禁拦下一步
                val canNext = when (step) {
                    0 -> frontQ(1) == null || st.has("demoPick")
                    1 -> frontQ(2) == null || answered("mimic") != null
                    2 -> coachDrill(lesson.id, vSeed) == null || st.optBoolean("drillDone")
                    3 -> frontQ(3) == null || answered("variant") != null
                    4 -> frontQ(0) == null || answered("diag") != null
                    5 -> if (isEssay) (if (st.has("shentiPhase")) st.optInt("shentiPhase") else 4) >= 4 &&
                        st.optBoolean("jgQDone") && st.optBoolean("jgP1Ok") &&
                        st.optBoolean("jgP2Ok") &&
                        (st.optJSONObject("liuleiPick")?.let { lp ->
                            lp.keys().asSequence().count { k ->
                                val idx = k.toIntOrNull() ?: -1
                                idx in LIULEI.indices && lp.optInt(k) == LIULEI[idx].type
                            }
                        } ?: 0) >= 2 &&
                        essayFirst.trim().length >= 20 &&
                        essayRewrite.trim().length >= 20 &&
                        !essayRewrite.contains("___") &&
                        essayRewrite.trim() != essayFirst.trim() && exitResolved
                         else if (sub < indQs.size) answered("ind$sub") != null
                         else exitResolved
                    6 -> fixQ == null || answered("fix") != null
                    else -> true
                }
                val nextLabel = when {
                    step == 5 && !isEssay && sub < indQs.size - 1 -> "下一道自己做"
                    step == 5 && !isEssay && sub < indQs.size -> "自己做完，去出口闸门"
                    step == 5 && !isEssay -> "出口闸门做完才能继续"
                    step == 6 -> "看结果"
                    else -> "下一步 · ${COACH_STEP_NAMES[step + 1]}"
                }
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    if (step > 0) {
                        OutlinedButton(onClick = {
                            save { o -> o.put("step", step - 1) }
                        }, modifier = Modifier.heightIn(min = 52.dp),
                            shape = RoundedCornerShape(14.dp)) {
                            Text("上一步", color = Teal, fontSize = 15.sp)
                        }
                    }
                    Button(onClick = {
                        when {
                            step == 5 && !isEssay && sub < indQs.size - 1 ->
                                save { o -> o.put("sub", sub + 1) }
                            step == 6 -> finish()
                            else -> save { o ->
                                o.put("step", step + 1)
                                if (step + 1 != 5) o.put("sub", 0)
                            }
                        }
                    }, enabled = canNext,
                        modifier = Modifier.weight(1f).heightIn(min = 52.dp),
                        shape = RoundedCornerShape(14.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = Teal,
                            disabledContainerColor = MaterialTheme.colorScheme.surfaceVariant,
                            disabledContentColor = MaterialTheme.colorScheme.onSurfaceVariant)) {
                        Text(nextLabel, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                    }
                }
                if (!canNext) {
                    Text(when {
                        step in listOf(1, 3, 4) || (step == 5 && !isEssay) ->
                            "先选一个答案；选错会给提示再选一次，两次都错才看解析。"
                        step == 6 -> "先选一个答案，答后看解析，再看结果。"
                        step == 5 && isEssay -> "加工练拼对、六类辨析选对2题、第一版拼好、补漏空填完、出口闸门做完，才能去改错题。"
                        step == 5 -> "出口闸门：3道变式+依据做完，按结果按钮继续。"
                        else -> "先选一个答案，再往下带。"
                    }, fontSize = 12.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            Spacer(Modifier.height(12.dp))
        }
    }
}

// ================= 收藏夹 =================
@Composable
fun FavListView(store: Store, openFav: (FavItem) -> Unit, onBack: () -> Unit) {
    Column(Modifier.fillMaxSize()) {
        TopBar("收藏夹（${store.favs.size}）", onBack)
        if (store.favs.isEmpty()) {
            Column(Modifier.padding(horizontal = 16.dp, vertical = 12.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("收藏夹是空的。做题时点「☆ 收藏」就能把好题留下来。",
                    color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 14.sp)
                Text("返回上一页去刷题收藏 ›", color = Teal, fontWeight = FontWeight.Bold,
                    fontSize = 14.sp,
                    modifier = Modifier.clickable(role = Role.Button) { onBack() }
                        .padding(vertical = 6.dp))
            }
        }
        LazyColumn(Modifier.weight(1f).padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(store.favs) { f ->
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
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
            item { Spacer(Modifier.height(8.dp)) }
        }
    }
}

@Composable
fun FavDetailView(item: FavItem, store: Store, onBack: () -> Unit) {
    val current = store.favs.firstOrNull { it.key == item.key } ?: item
    var noteText by remember(item.key) { mutableStateOf(current.note) }
    Column(Modifier.fillMaxSize()) {
        TopBar("收藏题目", onBack)
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)) {
            if (current.material.isNotEmpty()) {
                Text("材料", fontWeight = FontWeight.Bold, color = Teal)
                RichText(current.material, 15, imgMaxHeightDp = 300)
            }
            EightOptTag(current.options.size)
            RichText(current.stem)
            current.options.forEachIndexed { i, opt ->
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                    .background(if (i == current.answer) correctColor().copy(alpha = 0.20f)
                                else MaterialTheme.colorScheme.surfaceVariant)
                    .padding(16.dp)) {
                    Text(optLetter(i), fontWeight = FontWeight.Bold,
                        modifier = Modifier.width(28.dp))
                    Box(Modifier.weight(1f)) { RichText(opt, imgMaxHeightDp = 120) }
                    if (i == current.answer) Text("✓", color = correctColor(),
                        fontWeight = FontWeight.Bold, fontSize = 18.sp)
                }
            }
            if (current.explain.isNotEmpty()) {
                Text("解析", fontWeight = FontWeight.Bold, color = Teal)
                RichText(stripExplainLetters(current.explain), 15)
            }
            Text("我的笔记", fontWeight = FontWeight.Bold, color = Teal)
            OutlinedTextField(noteText, { noteText = it },
                Modifier.fillMaxWidth().height(120.dp),
                placeholder = { Text("把要点、易错处或自己的理解记下来…") })
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Button(onClick = { store.updateFavNote(item.key, noteText.trim()) },
                    Modifier.weight(1f).height(48.dp), shape = RoundedCornerShape(16.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                    Text("保存笔记")
                }
                OutlinedButton(onClick = { store.removeFav(item.key); onBack() },
                    Modifier.weight(1f).height(48.dp), shape = RoundedCornerShape(16.dp)) {
                    Text("取消收藏", color = MaterialTheme.colorScheme.error)
                }
            }
            Spacer(Modifier.height(12.dp))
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
// v143 进程内缓存10分钟:切页回来秒开,不再每次进时政页重拉重解析整份数据
private var szDataCache: SzData? = null
private var szDataCacheAt = 0L
suspend fun loadShizheng(store: Store): SzData {
    val cached = szDataCache
    if (cached != null && System.currentTimeMillis() - szDataCacheAt < 10 * 60 * 1000L)
        return cached
    val fresh = loadShizhengFresh(store)
    szDataCache = fresh; szDataCacheAt = System.currentTimeMillis()
    return fresh
}
private suspend fun loadShizhengFresh(store: Store): SzData {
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
        // 合并版缓存本地，离线也能看最新(v143 序列化+落盘移IO,不堵主线程)
        try {
            withContext(Dispatchers.IO) {
                File(store.cacheDir, "shizheng-cloud.json").writeText(szToJson(merged))
            }
        } catch (e: Exception) { }
        merged
    } catch (e: Exception) {
        val cache = File(store.cacheDir, "shizheng-cloud.json")
        if (cache.exists() && cache.length() > 100) {
            try {
                return withContext(Dispatchers.IO) { parseSz(cache.readText(), "本机缓存") }
            } catch (e2: Exception) { }
        }
        snap
    }
}

@Composable
fun ShizhengView(store: Store, openMonth: (SzMonth) -> Unit,
                 startQuiz: (List<Question>, Boolean) -> Unit,
                 openSample: () -> Unit = {}, onBack: () -> Unit) {
    // v143 先用进程缓存秒开骨架/内容,后台再拉;旧版每次进页整页转圈等网络+解析
    var data by remember { mutableStateOf(szDataCache) }
    var error by remember { mutableStateOf<String?>(null) }
    var selMonth by remember { mutableStateOf<Int?>(null) }
    var szQuery by remember { mutableStateOf("") }
    var starOnly by remember { mutableStateOf(false) }
    var szLimit by remember { mutableStateOf(20) }
    var confirmClear by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    fun load() {
        error = null
        scope.launch {
            try { data = loadShizheng(store) }
            catch (e: Exception) { if (data == null) error = e.message ?: "加载失败" }
        }
    }
    LaunchedEffect(Unit) { load() }
    Column(Modifier.fillMaxSize()) {
        TopBar("每月时政", onBack)
        val d = data
        when {
            error != null && d == null -> Column(Modifier.padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text("时政数据加载失败（首次需联网）：$error",
                    color = MaterialTheme.colorScheme.error)
                Button(onClick = { load() }, Modifier.fillMaxWidth().heightIn(min = 52.dp),
                    shape = RoundedCornerShape(16.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                    Text("重试", fontSize = 16.sp)
                }
            }
            d == null -> Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text("正在打开时政…先看骨架，马上好。", fontSize = 14.sp,
                    fontWeight = FontWeight.SemiBold, color = Teal)
                listOf(0.92f, 0.8f, 0.86f).forEach { frac ->
                    Box(Modifier.fillMaxWidth(frac).height(64.dp)
                        .clip(RoundedCornerShape(14.dp))
                        .background(MaterialTheme.colorScheme.surfaceVariant))
                }
            }
            else -> {
                val curIdx = selMonth
                    ?: d.months.indexOfLast { it.items.isNotEmpty() }.coerceAtLeast(0)
                val cur = d.months.getOrNull(curIdx)
                // v143 筛选结果remember:打字/重组不全量扫全部月份
                val shown: List<Pair<String, SzItem>> = remember(d, curIdx, szQuery, starOnly) {
                    val base = if (szQuery.isBlank()) {
                        cur?.items?.map { cur.label to it } ?: emptyList()
                    } else {
                        val q = szQuery.trim()
                        d.months.flatMap { m -> m.items.filter {
                            (it.t + it.s + it.p).contains(q)
                        }.map { m.label to it } }
                    }
                    if (starOnly) base.filter { it.second.star } else base
                }
                LazyColumn(Modifier.weight(1f).padding(horizontal = 16.dp),
                    contentPadding = PaddingValues(top = 10.dp, bottom = 12.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    item {
                        Column(verticalArrangement = Arrangement.spacedBy(10.dp),
                            modifier = Modifier.fillMaxWidth().cardSurface().padding(14.dp)) {
                            Text("用法：每条记主题 + 做法 + 能用在哪类题，不背整段原文。点条目进详情，原文在App内看，不跳浏览器。",
                                fontSize = 13.sp, lineHeight = 19.sp, color = Teal,
                                fontWeight = FontWeight.SemiBold)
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
                            OutlinedButton(onClick = openSample,
                                Modifier.fillMaxWidth().heightIn(min = 50.dp),
                                shape = RoundedCornerShape(16.dp)) {
                                Text("先看带练：时政怎么记（2步）", color = Teal,
                                    fontWeight = FontWeight.Bold)
                            }
                            Button(onClick = {
                                startQuiz(d.questions.shuffled().take(10), false)
                            }, Modifier.fillMaxWidth().heightIn(min = 52.dp),
                                shape = RoundedCornerShape(16.dp),
                                colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                                Text("开始刷题（10 道）", fontSize = 16.sp)
                            }
                            if (store.szWrongs.isNotEmpty()) {
                                OutlinedButton(onClick = {
                                    startQuiz(d.questions.filter { it.id in store.szWrongs }, true)
                                }, Modifier.fillMaxWidth().height(48.dp),
                                    shape = RoundedCornerShape(16.dp)) {
                                    Text("错题重做（${store.szWrongs.size} 道）", color = Teal)
                                }
                                // v143 清空加二次确认,防误触清掉错题
                                if (!confirmClear) {
                                    Text("清空时政错题", fontSize = 13.sp,
                                        color = MaterialTheme.colorScheme.error,
                                        modifier = Modifier.clickable(role = Role.Button) {
                                            confirmClear = true
                                        }.padding(horizontal = 4.dp, vertical = 8.dp))
                                } else {
                                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp),
                                        verticalAlignment = Alignment.CenterVertically) {
                                        Text("真清空 ${store.szWrongs.size} 道？", fontSize = 13.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = MaterialTheme.colorScheme.error)
                                        Text("清空", fontSize = 13.sp, fontWeight = FontWeight.Bold,
                                            color = Color.White,
                                            modifier = Modifier.clip(RoundedCornerShape(999.dp))
                                                .background(MaterialTheme.colorScheme.error)
                                                .clickable(role = Role.Button) {
                                                    store.clearSzWrongs(); confirmClear = false
                                                }.padding(horizontal = 14.dp, vertical = 9.dp))
                                        Text("不清空", fontSize = 13.sp, fontWeight = FontWeight.Bold,
                                            color = Teal,
                                            modifier = Modifier.clickable(role = Role.Button) {
                                                confirmClear = false
                                            }.padding(horizontal = 10.dp, vertical = 9.dp))
                                    }
                                }
                            }
                        }
                    }
                    item {
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Row(Modifier.horizontalScroll(rememberScrollState()),
                                horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                d.months.forEachIndexed { idx, m ->
                                    if (m.items.isNotEmpty()) {
                                        val sel = idx == curIdx && szQuery.isEmpty()
                                        Text("${m.label} ${m.items.size}", fontSize = 13.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (sel) Color.White else Teal,
                                            modifier = Modifier.clip(RoundedCornerShape(999.dp))
                                                .background(if (sel) Teal else Teal.copy(alpha = 0.14f))
                                                .clickable(role = Role.Button) {
                                                    selMonth = idx; szQuery = ""; szLimit = 20
                                                }
                                                .padding(horizontal = 12.dp, vertical = 12.dp))
                                    }
                                }
                            }
                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp),
                                verticalAlignment = Alignment.CenterVertically) {
                                OutlinedTextField(value = szQuery,
                                    onValueChange = { szQuery = it; szLimit = 20 },
                                    placeholder = { Text("搜索时政关键词") }, singleLine = true,
                                    modifier = Modifier.weight(1f))
                                Text(if (starOnly) "★ 只看星标" else "只看星标", fontSize = 13.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = if (starOnly) Color.White else Teal,
                                    modifier = Modifier.clip(RoundedCornerShape(999.dp))
                                        .background(if (starOnly) Teal else Teal.copy(alpha = 0.14f))
                                        .clickable(role = Role.Button) {
                                            starOnly = !starOnly; szLimit = 20
                                        }
                                        .padding(horizontal = 12.dp, vertical = 12.dp))
                            }
                            Text(if (szQuery.isBlank())
                                "2026 年 ${cur?.label ?: ""} · ${shown.size} 条（点条目看详情和原文）"
                                else "搜索结果 · ${shown.size} 条",
                                fontWeight = FontWeight.Bold, fontSize = 15.sp)
                            if (shown.isEmpty()) Column(
                                verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                Text("没有符合的条目，换个关键词试试。", fontSize = 13.sp,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant)
                                Text("清空搜索看全部 ›", color = Teal,
                                    fontWeight = FontWeight.Bold, fontSize = 14.sp,
                                    modifier = Modifier.clickable(role = Role.Button) {
                                        szQuery = ""; starOnly = false; szLimit = 20
                                    }.padding(vertical = 8.dp))
                            }
                        }
                    }
                    // v143 条目逐个Lazy item:旧版20张卡塞一个item全量组合,进页/滚动都卡
                    items(shown.take(szLimit),
                        key = { (label, it) -> label + "|" + it.d + "|" + it.t }) { (label, it) ->
                        Column(Modifier.fillMaxWidth().cardSurface(12.dp)
                            .clickable(role = Role.Button) {
                                openMonth(SzMonth("", label, listOf(it)))
                            }
                            .padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(3.dp)) {
                            Text("$label ${it.d} 日 · ${it.t}" + if (it.star) " ★" else "",
                                fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                            if (it.s.isNotEmpty()) Text(it.s, fontSize = 13.sp, maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                                color = MaterialTheme.colorScheme.onSurfaceVariant)
                            Text(if (it.url.isNotEmpty()) "点开看详情 · 原文在App内看 ›"
                                else "点开看详情 ›",
                                fontSize = 12.sp, fontWeight = FontWeight.Bold, color = Teal)
                        }
                    }
                    if (shown.size > szLimit) item {
                        Button(onClick = { szLimit += 20 },
                            Modifier.fillMaxWidth().heightIn(min = 50.dp),
                            shape = RoundedCornerShape(14.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                            Text("加载更多（已显示 $szLimit/${shown.size}）", fontSize = 15.sp)
                        }
                    }
                    item { Spacer(Modifier.height(8.dp)) }
                }
            }
        }
    }
}

@Composable
fun SzMonthView(month: SzMonth, openWeb: (String, String) -> Unit = { _, _ -> },
                onBack: () -> Unit) {
    Column(Modifier.fillMaxSize()) {
        TopBar("2026 年 ${month.label}时政", onBack)
        LazyColumn(Modifier.weight(1f).padding(horizontal = 16.dp),
            contentPadding = PaddingValues(top = 10.dp, bottom = 12.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)) {
            item {
                Text("记法：主题 + 做法 + 能用在哪类题。原文点下面按钮在App内看，不跳浏览器。",
                    fontSize = 13.sp, lineHeight = 19.sp, fontWeight = FontWeight.SemiBold,
                    color = Teal, modifier = Modifier.fillMaxWidth().cardSurface(12.dp)
                        .padding(12.dp))
            }
            items(month.items, key = { it.d + "|" + it.t }) { it ->
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant).padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("${month.label} ${it.d} 日", fontSize = 12.sp, color = Teal,
                            fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                        if (it.star) Text("★ 本月最重要", fontSize = 12.sp,
                            color = Teal, fontWeight = FontWeight.Bold)
                    }
                    Text(it.t, fontSize = 16.sp, fontWeight = FontWeight.SemiBold,
                        lineHeight = 23.sp)
                    if (it.s.isNotEmpty()) Text(it.s, fontSize = 14.sp, lineHeight = 22.sp)
                    if (it.p.isNotEmpty()) Text("考点：${it.p}", fontSize = 13.sp,
                        color = Teal, lineHeight = 20.sp)
                    if (it.c.isNotEmpty()) Text("⚠ ${it.c}", fontSize = 12.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    if (it.src.isNotEmpty()) Text("来源：${it.src}", fontSize = 12.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    // v143 原文App内看:旧版详情页不露链接/点链接跳外部浏览器
                    if (it.url.isNotEmpty()) {
                        Button(onClick = { openWeb(it.t.ifEmpty { "时政原文" }, it.url) },
                            Modifier.fillMaxWidth().heightIn(min = 50.dp),
                            shape = RoundedCornerShape(14.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                            Text("在App内看原文", fontWeight = FontWeight.Bold, fontSize = 15.sp)
                        }
                    } else {
                        Text("这条没有原文链接，看上面摘要和考点就够了。", fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }
            item { Spacer(Modifier.height(8.dp)) }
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
    MockInfo("mock-01", "mock-01.json", "", "完整模拟考 1"),
    MockInfo("mock-02", "mock-02.json", "", "完整模拟考 2"),
    MockInfo("mock-03", "mock-03.json", "", "完整模拟考 3"),
    MockInfo("mock-04", "mock-04.json", "", "完整模拟考 4"),
    MockInfo("mock-05", "mock-05.json", "", "完整模拟考 5"),
    MockInfo("mock-06", "mock-06.json", "", "完整模拟考 6")
)

fun fmtClock(sec: Int): String {
    val s = maxOf(0, sec)
    return "%02d:%02d".format(s / 60, s % 60)
}


// v90模考诊断卡:弱项显5+查看全部,去补这课/练同类题,未归类不硬推
@Composable
fun MockDiagCard(store: Store, openCoach: (Lesson) -> Unit = {},
                 openQuiz: (String, String, Int) -> Unit = { _, _, _ -> }) {
    val d = store.mockDiag ?: return
    var showAll by remember(d.optString("day"), d.optString("mockId")) { mutableStateOf(false) }
    val weak = d.optJSONArray("weakKp") ?: JSONArray()
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
        .background(MaterialTheme.colorScheme.surfaceVariant).padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("模考诊断 → 补弱", fontWeight = FontWeight.Bold, fontSize = 16.sp, color = Teal)
        Text("答太快疑似 ${d.optInt("guessN")} · 未答 ${d.optInt("unansweredN")} · 答对超时 ${d.optInt("timeoutN")} · 未归类 ${d.optInt("unclassifiedN")}（未归类不硬推课）",
            fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        if (weak.length() == 0) Text("本次没有可信知识点弱项，先看逐题解析。", fontSize = 13.sp)
        val show = if (showAll) weak.length() else minOf(5, weak.length())
        for (i in 0 until show) {
            val w = weak.optJSONObject(i) ?: continue
            val kp = w.optString("kpId"); val subcat = w.optString("subcat")
            val label = when {
                kp.startsWith("kp-l") -> {
                    val lid = kp.removePrefix("kp-l").uppercase()
                    LESSONS.firstOrNull { it.id == lid }?.let { "$lid · ${it.title}" } ?: lid
                }
                kp.startsWith("kp-sub-") -> kp.removePrefix("kp-sub-")
                subcat.isNotEmpty() -> subcat
                else -> kp
            }
            Row(verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Column(Modifier.weight(1f)) {
                    Text(label, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                    Text("问题 ${w.optInt("n")}（错${w.optInt("wrong")}/答太快${w.optInt("guess")}/超时${w.optInt("timeout")}）",
                        fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                if (kp.startsWith("kp-l")) {
                    Text("去补这课", color = Teal, fontWeight = FontWeight.Bold, fontSize = 13.sp,
                        modifier = Modifier.clip(RoundedCornerShape(99.dp))
                            .background(Teal.copy(alpha = 0.12f))
                            .clickable(role = Role.Button) {
                                val lid = kp.removePrefix("kp-l").uppercase()
                                LESSONS.firstOrNull { it.id == lid }?.let { openCoach(it) }
                            }.padding(horizontal = 12.dp, vertical = 8.dp))
                } else {
                    val cat = label.substringBefore("/")
                    Text("练同类题", color = Teal, fontWeight = FontWeight.Bold, fontSize = 13.sp,
                        modifier = Modifier.clip(RoundedCornerShape(99.dp))
                            .background(Teal.copy(alpha = 0.12f))
                            .clickable(role = Role.Button) {
                                openQuiz(if (label.contains("/")) label else cat,
                                    "练同类题 · $label", 10)
                            }.padding(horizontal = 12.dp, vertical = 8.dp))
                }
            }
        }
        if (weak.length() > 5 && !showAll) {
            Text("查看全部弱项（${weak.length()}）", color = Teal, fontWeight = FontWeight.Bold,
                fontSize = 13.sp, modifier = Modifier.clickable { showAll = true }.padding(horizontal = 8.dp, vertical = 10.dp))
        }
        if (d.optInt("unclassifiedN") > 0) Text(
            "未归类 ${d.optInt("unclassifiedN")} 题暂无法映射知识点（还没分到小类），不硬推课，先看逐题解析。",
            fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Text("补完课后，错题与答太快疑似题已排 1/3/7/14 复测，优先用同知识点未见新题验证。",
            fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}
// v90复测:同子类未见新题优先,池不足/无子类回退原题标注,抽题日志存mockDiag.reviewLog
@Composable
fun ReviewQuizView(store: Store, onBack: () -> Unit) {
    var questions by remember { mutableStateOf<List<Question>?>(null) }
    var keys by remember { mutableStateOf<List<String>>(emptyList()) }
    // 答题前档位+上次错因/经验（答前不显示，答后对照；失败按此档回退一档不清零）
    var dueMeta by remember { mutableStateOf<List<Triple<Int, String, String>>>(emptyList()) }
    val ctx = LocalContext.current
    LaunchedEffect(Unit) {
        val due = store.reviewDue.take(7) // v127 复测硬保底:先清≤7题到期复测再新学
        // v128 并入题包题错题:到期复测不足 7 道时用 iso 错题补满,
        // 题面回本机题包取,答对清 iso 错题/答错继续记(走 record 分流,不进 reviewQueue)
        val isoWrongQs = if (due.size < 7) {
            withContext(Dispatchers.IO) { // v147 题包 IO 加载,不在主线程解析
                val counts = isoWrongCounts(ctx)
                (store.isoPack()?.questions ?: emptyList())
                    .filter { it.qid in counts || it.legacyQid in counts }.shuffled()
                    .take(7 - due.size).map { it.toQuestion() }
            }
        } else emptyList()
        if (due.isEmpty() && isoWrongQs.isEmpty()) { questions = emptyList(); return@LaunchedEffect }
        val seen = mutableSetOf<Int>()
        for (i in 0 until store.attemptEvents.length())
            store.attemptEvents.optJSONObject(i)?.optInt("qid")?.takeIf { it != 0 }?.let { seen.add(it) }
        store.wrong.forEach { if (it.qid != 0) seen.add(it.qid) }
        store.reviewQueue.forEach { if (it.qid != 0) seen.add(it.qid) }
        store.mockDiag?.optJSONArray("items")?.let { arr ->
            for (i in 0 until arr.length())
                arr.optJSONObject(i)?.optInt("qid")?.takeIf { it != 0 }?.let { seen.add(it) }
        }
        val index = try { store.fenbiIndex() } catch (e: Exception) { emptyMap() }
        val log = JSONArray(); val out = mutableListOf<Question>(); val ks = mutableListOf<String>()
        for (en in due) {
            val fallback = Question(en.qid, en.stem, en.options, en.answer, en.explain,
                en.material, en.module, seenAnswer = en.seenAnswer, fallback = true,
                subcat = en.subcat, kpId = en.kpId)
            val subcat = en.subcat.ifEmpty {
                if (en.kpId.startsWith("kp-sub-")) en.kpId.removePrefix("kp-sub-") else ""
            }
            var chosen: Question? = null; var how = "fallback-no-subcat"
            if (subcat.isNotEmpty() && !subcat.contains("其他") && index.containsKey(subcat)) {
                val pairs = mutableListOf<Pair<String,Int>>()
                index[subcat]?.forEach { (file, ids) ->
                    ids.filter { it !in seen && !isIsolatedQ(it) }.forEach { pairs.add(file to it) }
                }
                if (pairs.isEmpty()) how = "fallback-pool-empty"
                else {
                    val take = pairs.shuffled().take(5)
                    val byFile = take.groupBy { it.first }
                    for ((file, ps) in byFile) {
                        try {
                            val cand = store.chunkQuestions(file, ps.map { it.second }.toSet())
                                .filter { it.id !in seen && !isIsolatedQ(it.id) }
                            if (cand.isNotEmpty()) {
                                chosen = cand.first().copy(mod = en.module, subcat = subcat,
                                    kpId = en.kpId)
                                how = "unseen"; break
                            }
                        } catch (e: Exception) { }
                    }
                    if (chosen == null) how = "fallback-load-empty"
                }
            }
            val q = chosen ?: fallback
            out.add(q); ks.add(en.key)
            log.put(JSONObject().put("key", en.key).put("how", how)
                .put("qid", if (q.id == 0) JSONObject.NULL else q.id))
        }
        val diag = try { JSONObject((store.mockDiag ?: JSONObject()).toString()) }
            catch (e: Exception) { JSONObject() }
        diag.put("reviewLog", log); diag.put("reviewDay", webDay())
        store.mockDiag = diag; store.saveGov(); store.markDirty()
        keys = ks + isoWrongQs.map { "iso:" + it.isoQid }
        questions = out + isoWrongQs
        dueMeta = due.map { Triple(it.step, it.errTag, it.exp) } +
            isoWrongQs.map { Triple(0, "", "") }
    }
    val qs = questions
    if (qs == null) {
        Column(Modifier.fillMaxSize()) {
            TopBar("到期复测", onBack)
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                CircularProgressIndicator(color = Teal)
                Text("正在抽同子类未见新题…", color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    } else if (qs.isEmpty()) {
        Column(Modifier.fillMaxSize()) {
            TopBar("到期复测", onBack)
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text("今天没有到期复测，题包题也没有待复测错题。答错会自动进错题本并按 1/3/7/14 天排复测，到期再来这里空白重做。",
                    fontSize = 15.sp, lineHeight = 23.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
                OutlinedButton(onClick = onBack,
                    Modifier.fillMaxWidth().heightIn(min = 48.dp)) {
                    Text("返回", fontWeight = FontWeight.Bold, color = Teal)
                }
            }
        }
    } else {
        InstantQuizView("到期复测 · 未见新题优先", qs, store,
            moduleOf = { it.mod.ifEmpty { "综合" } }, src = "到期复测",
            recordMain = true,
            afterAnswerNote = { i ->
                val m = dueMeta.getOrNull(i)
                if (m == null) null else {
                    val err = if (m.second.isNotEmpty()) "上次系统猜测的错因：${errName(m.second)}"
                        else "上次没猜错因"
                    val exp = if (m.third.isNotEmpty()) " · 上次经验：${m.third}" else ""
                    "$err$exp（答前没预告，答后对照：这次还栽同一步吗）"
                }
            },
            onAnswer = { i, q, ok ->
                // iso 错题已由 record 分流记/清,这里只推进主库复测档位
                if (q.isoQid.isEmpty()) keys.getOrNull(i)?.let {
                    store.completeReview(it, ok, q.fallback, q.seenAnswer,
                        fromStep = dueMeta.getOrNull(i)?.first ?: -1)
                }
            }) { onBack() }
    }
}
@Composable
fun MockListView(store: Store, startMock: (MockInfo) -> Unit, resumeMock: () -> Unit,
                 openReview: () -> Unit, onBack: () -> Unit,
                 locked: Boolean = false, onGoLesson: () -> Unit = {},
                 openEssay: () -> Unit = {}) {
    if (locked) {
        Column(Modifier.fillMaxSize()) {
            TopBar("模拟考试", onBack)
            Column(Modifier.weight(1f).fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp)) {
                LockedCard("模拟考试还没开",
                    "整卷最后练：先一课一课学会，必修过关 6 课后这里自动开（选修不算）。整卷毕业考只认必修 48 全过，还差 ${(48 - mandatoryGatePassedCount(store)).coerceAtLeast(0)} 课，模考记录不能绕。",
                    "去学下一课", onGoLesson)
            }
        }
        return
    }
    Column(Modifier.fillMaxSize()) {
        TopBar("模拟考试", onBack)
        LazyColumn(Modifier.weight(1f).padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            item {
                Text("行测 120 题 · 120 分钟 · 60 分过关（常识 20 / 言语 35 / 数量 15 / 判断 20 / 图形 10 / 资料 20）。点开试卷自动计时，退出/交卷停表；暂停会遮题停表；进度自动保存，杀进程后可续考。",
                    fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(vertical = 6.dp))
            }
            item {
                // v137 整卷毕业考只认必修48全过关,模考/整卷记录不能绕
                val gradOpen = graduationUnlocked(store)
                val gradLeft = (48 - mandatoryGatePassedCount(store)).coerceAtLeast(0)
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                    .background(Teal.copy(alpha = 0.10f))
                    .border(1.dp, Teal.copy(alpha = 0.35f), RoundedCornerShape(16.dp))
                    .padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("整卷毕业考", fontWeight = FontWeight.Bold, fontSize = 17.sp, color = Teal)
                    if (gradOpen) {
                        Text("必修 48 课已全部过关：行测 1 套限时 + 申论 1 套限时，检验能不能稳住。",
                            fontSize = 13.sp, lineHeight = 19.sp)
                        Button(onClick = { MOCKS.firstOrNull()?.let { startMock(it) } },
                            Modifier.fillMaxWidth().heightIn(min = 52.dp),
                            shape = RoundedCornerShape(14.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                            Text("毕业考 · 行测 1 套限时（120 题 · 120 分钟）",
                                fontWeight = FontWeight.Bold, fontSize = 15.sp)
                        }
                        OutlinedButton(onClick = openEssay,
                            Modifier.fillMaxWidth().heightIn(min = 52.dp),
                            shape = RoundedCornerShape(14.dp)) {
                            Text("毕业考 · 申论 1 套限时（去申论页选真题按时写）",
                                color = Teal, fontWeight = FontWeight.Bold, fontSize = 15.sp)
                        }
                    } else {
                        Text("🔒 还差 $gradLeft 课必修过关才开毕业考（已过关 ${mandatoryGatePassedCount(store)}/48）。" +
                            "先一课一课学会，选修不算、也不挡。下面的模拟考试过关 6 课就能练节奏。",
                            fontSize = 13.sp, lineHeight = 20.sp)
                        Button(onClick = onGoLesson,
                            Modifier.fillMaxWidth().heightIn(min = 52.dp),
                            shape = RoundedCornerShape(14.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                            Text(coachTodayLesson(store)?.let {
                                if (it.second.contains("重学未掌握")) "去重学未掌握课：${it.first.id} ${it.first.title}"
                                else "去学下一课：${it.first.id} ${it.first.title}"
                            } ?: "回首页继续学",
                                fontWeight = FontWeight.Bold, fontSize = 15.sp)
                        }
                    }
                }
            }
            if (store.mockProgressJson != null) {
                item {
                    val p = try { JSONObject(store.mockProgressJson!!) } catch (e: Exception) { null }
                    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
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
                                shape = RoundedCornerShape(16.dp),
                                colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                                Text("继续考试")
                            }
                            OutlinedButton(onClick = { store.saveMockProgress(null) },
                                Modifier.weight(1f).height(48.dp), shape = RoundedCornerShape(16.dp)) {
                                Text("放弃这次", color = MaterialTheme.colorScheme.error)
                            }
                        }
                    }
                }
            }
            items(MOCKS) { m ->
                val best = store.mockHistory.filter { it.id == m.id }.maxOfOrNull { it.score }
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant)
                    .clickable { startMock(m) }.padding(16.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                        Text(m.title, fontSize = 16.sp)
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
                    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                        .background(MaterialTheme.colorScheme.surfaceVariant).padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Row {
                            Text("${h.title} · ${h.day}", fontSize = 14.sp,
                                modifier = Modifier.weight(1f))
                            Text("${h.score} / ${h.total}", fontWeight = FontWeight.Bold,
                                color = if (h.score >= h.total / 2) Teal
                                        else MaterialTheme.colorScheme.error)
                        }
                        AppProgress(if (h.total == 0) 0f else h.score.toFloat() / h.total,
                            Modifier.fillMaxWidth())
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
                    Button(onClick = openReview, Modifier.fillMaxWidth().heightIn(min = 52.dp)
                        .padding(top = 8.dp), shape = RoundedCornerShape(16.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                        Text("复盘最近一次模考（逐题解析）", fontSize = 15.sp)
                    }
                }
            }
            item { Spacer(Modifier.height(8.dp)) }
        }
    }
}

// 模考进度/复盘进同步:题包题只存 isoQid(+模块/答案位),题面绝不落明文,
// 续考/复盘时回本机题包取题面;主库题照旧存全题面。
fun mockItemToJson(q: Question): JSONObject =
    if (q.isoQid.isNotEmpty()) JSONObject().put("isoQid", q.isoQid)
        .put("henan", q.henan).put("a", q.a).put("mod", q.mod)
        .put("subcat", q.subcat).put("kpId", q.kpId)
        .put("ord", JSONArray(q.optOrder)).put("origKey", q.origKey)
    else JSONObject().put("id", q.id).put("qid", q.id).put("s", q.s)
        .put("o", JSONArray(q.o)).put("a", q.a)
        .put("w", q.w).put("mod", q.mod).put("subcat", q.subcat).put("kpId", q.kpId)
        .put("seenAnswer", q.seenAnswer)
        .put("ord", JSONArray(q.optOrder)).put("origKey", q.origKey)
        .apply { if (q.d.isNotEmpty()) put("d", q.d) }

fun mockProgressToJson(id: String, title: String, items: List<Question>, idx: Int,
                       picked: List<Int>, seconds: Int, marked: List<Boolean>,
                       confidence: List<String> = emptyList(),
                       qSecs: List<Int> = emptyList()): String {
    val arr = JSONArray()
    items.forEach { q -> arr.put(mockItemToJson(q)) }
    return JSONObject().put("id", id).put("title", title).put("idx", idx)
        .put("picked", JSONArray(picked)).put("seconds", seconds)
        .put("items", arr).put("marked", JSONArray(marked))
        .put("confidence", JSONArray(confidence)).put("qSecs", JSONArray(qSecs)).toString()
}

@Composable
// v143 模考计时隔离:remaining只在这两个小组件里读,每秒跳字不重组整页题面/选项
fun MockTimerText(remaining: () -> Int) {
    val r = remaining()
    Text("剩余 " + fmtClock(r), fontSize = 18.sp, fontWeight = FontWeight.Bold,
        color = if (r <= 300) MaterialTheme.colorScheme.error else Teal)
}
@Composable
fun MockTimeWarn(remaining: () -> Int) {
    if (remaining() <= 300) {
        Text("还剩 5 分钟，注意答题节奏", fontSize = 13.sp,
            color = MaterialTheme.colorScheme.error, fontWeight = FontWeight.Bold)
    }
}
@Composable
fun MockExamView(mock: MockInfo?, resume: Boolean, store: Store, onBack: () -> Unit,
                 openReview: () -> Unit, openCoach: (Lesson) -> Unit = {},
                 openQuiz: (String, String, Int) -> Unit = { _, _, _ -> }) {
    var items by remember { mutableStateOf<List<Question>>(emptyList()) }
    var title by remember { mutableStateOf(mock?.title ?: "模拟考试") }
    var mockId by remember { mutableStateOf(mock?.id ?: "") }
    var idx by remember { mutableIntStateOf(0) }
    val picked = remember { mutableStateListOf<Int>() }
    val marked = remember { mutableStateListOf<Boolean>() }
    val confidence = remember { mutableStateListOf<String>() }
    val qSecs = remember { mutableStateListOf<Int>() }
    var qStartAt by remember { mutableLongStateOf(System.currentTimeMillis()) }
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
    fun stampQ() {
        if (idx in qSecs.indices && !paused && !submitted) {
            qSecs[idx] = qSecs[idx] + maxOf(0,
                ((System.currentTimeMillis() - qStartAt) / 1000).toInt())
        }
        qStartAt = System.currentTimeMillis()
    }

    var lastSaveAt by remember { mutableLongStateOf(0L) }
    // v141 存档节流:点选项不再每次主线程序列化整卷120题;暂停/退出强制存,计时器每10秒兜底存
    fun saveProgress(force: Boolean = false) {
        if (items.isEmpty() || submitted) return
        val nowMs = System.currentTimeMillis()
        if (!force && nowMs - lastSaveAt < 1000L) return
        lastSaveAt = nowMs
        val answered = picked.count { it >= 0 }
        if (answered == 0 && marked.none { it } && idx == 0) return
        val sec = if (paused) remaining
            else maxOf(0, kotlin.math.ceil((deadline - System.currentTimeMillis()) / 1000.0).toInt())
        store.saveMockProgress(mockProgressToJson(mockId, title, items, idx,
            picked.toList(), sec, marked.toList(), confidence.toList(), qSecs.toList()))
    }
    fun submit() {
        if (submitted || items.isEmpty()) return
        // 防进程回收后重复交卷计分:同一卷+同一作答指纹只计一次
        val submitKey = mockId + ":" + picked.joinToString(",").hashCode()
        val prefs = store.mockSubmittedPrefs()
        if (prefs == submitKey) {
            submitted = true; showCard = false; confirmSubmit = false
            finalScore = store.mockSubmittedScore()
            store.saveMockProgress(null)
            return
        }
        store.markMockSubmitted(submitKey)
        // v124 模考结算在防重复守卫内逐题 store.record 计入已做/答对/错题/复测,
        // 同一卷同一作答指纹只结算一次;未答单独计不入错题也不计已做。
        stampQ()
        submitted = true; showCard = false; confirmSubmit = false
        var score = 0; var guessN = 0; var unknownN = 0; var unansweredN = 0; var timeoutN = 0
        var unclassifiedN = 0
        val perMod = mutableMapOf<String, Pair<Int, Int>>()
        val diagItems = JSONArray()
        val weak = linkedMapOf<String, JSONObject>()
        items.forEachIndexed { i, q ->
            val pk = picked.getOrNull(i) ?: -1
            val un = pk < 0
            val ok = pk == q.a
            val secs = qSecs.getOrNull(i) ?: 0
            // v115 把握度系统判断:答对>=4s确定,<4s疑似(guess),答错不确定;未答留空
            val conf = if (un) "" else sysConfidenceCode(ok, secs)
            if (i in confidence.indices) confidence[i] = conf
            val timeout = ok && secs > timeLimitSecs(q.mod)
            if (conf == "guess") guessN++
            if (conf == "unknown") unknownN++
            if (un) unansweredN++
            if (ok && timeout) timeoutN++
            val kp = when {
                q.kpId.startsWith("kp-l") || q.kpId.startsWith("kp-sub-") -> q.kpId
                q.subcat.isNotEmpty() && !q.subcat.contains("其他") -> "kp-sub-" + q.subcat
                else -> "kp-general"
            }
            diagItems.put(JSONObject().put("key", qKeyOf(q))
                .put("qid", if (q.id == 0) JSONObject.NULL else q.id)
                .put("kpId", kp).put("subcat", q.subcat.ifEmpty { JSONObject.NULL })
                .put("ok", ok).put("unanswered", un)
                .put("confidence", conf.ifEmpty { JSONObject.NULL })
                .put("marked", marked.getOrNull(i) == true).put("secs", secs)
                .put("timeout", timeout))
            if (!isIsolatedQ(q.id)) {
                if (ok) score += 1
                val cur = perMod[q.mod.ifEmpty { "综合" }] ?: (0 to 0)
                perMod[q.mod.ifEmpty { "综合" }] =
                    (cur.first + if (ok) 1 else 0) to (cur.second + 1)
                // 未答单独计不入错题;答太快疑似排复测(record内);答错系统错因回流
                if (un) {
                    // 题包题未答不记事件账本(题面指纹不进同步),未答单独计照旧
                    if (q.isoQid.isEmpty())
                        store.recordAttemptEvent(q, kp, false, -1, conf, secs = secs, stage = "exam")
                } else {
                    store.record(q.mod.ifEmpty { "综合" }, q, ok, pk, title,
                        secs = secs, kpId = kp, confidence = conf, stage = "exam")
                    if (!ok && q.isoQid.isEmpty())
                        store.tagErr(qKeyOf(q), sysErrTag(q.mod, secs))
                }
                val bad = !ok || conf == "guess" || conf == "unknown" || timeout
                if (bad) {
                    if (kp == "kp-general" || kp.startsWith("kp-mod-")) unclassifiedN++
                    else {
                        val w = weak[kp] ?: JSONObject().put("kpId", kp).put("n", 0)
                            .put("wrong", 0).put("guess", 0).put("unknown", 0)
                            .put("timeout", 0).put("subcat", q.subcat)
                        w.put("n", w.optInt("n") + 1)
                        if (!ok && !un) w.put("wrong", w.optInt("wrong") + 1)
                        if (conf == "guess") w.put("guess", w.optInt("guess") + 1)
                        if (conf == "unknown") w.put("unknown", w.optInt("unknown") + 1)
                        if (timeout) w.put("timeout", w.optInt("timeout") + 1)
                        weak[kp] = w
                    }
                }
            }
        }
        val weakArr = JSONArray()
        weak.values.sortedByDescending { it.optInt("n") }.forEach { weakArr.put(it) }
        val diag = JSONObject().put("day", webDay()).put("mockId", mockId)
            .put("revision", (store.mockDiag?.optInt("revision") ?: 0) + 1)
            .put("updatedAt", System.currentTimeMillis())
            .put("writerId", store.writerId())
            .put("weakKp", weakArr).put("guessN", guessN).put("unknownN", unknownN)
            .put("timeoutN", timeoutN).put("unansweredN", unansweredN)
            .put("unclassifiedN", unclassifiedN).put("items", diagItems)
        store.mockDiag = diag; store.saveGov()
        finalScore = score
        store.markMockSubmitted(submitKey, score)
        store.addMockHistory(MockHist(webDay(), mockId, title, score, items.size, perMod,
            guessN, unknownN, unansweredN, timeoutN, diagItems.toString()))
        val arr = JSONArray()
        items.forEach { q -> arr.put(mockItemToJson(q)) }
        store.saveFullReview(JSONObject().put("id", mockId.uppercase()).put("title", title)
            .put("picked", JSONArray(picked.toList())).put("items", arr)
            .put("confidence", JSONArray(confidence.toList()))
            .put("qSecs", JSONArray(qSecs.toList())).put("mockDiag", diag)
            .put("score", score).put("total", items.size).put("day", webDay()).toString())
        store.saveMockProgress(null)
    }

    LaunchedEffect(Unit) {
        try {
            if (resume && store.mockProgressJson != null) {
                val p = JSONObject(store.mockProgressJson!!)
                mockId = p.optString("id"); title = p.optString("title")
                val arr = p.optJSONArray("items") ?: JSONArray()
                items = withContext(Dispatchers.IO) { (0 until arr.length()).map { i ->
                    val o = arr.optJSONObject(i)
                        ?: throw Exception("模考进度损坏，请重新开始")
                    val isoQid = o.optString("isoQid")
                    if (isoQid.isNotEmpty()) {
                        // 题包题进度只存了 qid:回本机题包取题面,取不到不串位续考
                        val iq = store.isoQuestionByQid(isoQid)
                            ?: throw Exception("题包还没加载好，联网回「学习」页稍等再续考")
                        applyOptOrder(iq.copy(
                            mod = o.optString("mod").ifEmpty { iq.mod },
                            subcat = o.optString("subcat").ifEmpty { iq.subcat },
                            kpId = o.optString("kpId")), optOrderFromJson(o))
                    } else {
                        val optsArr = o.optJSONArray("o")
                            ?: throw Exception("模考进度损坏，请重新开始")
                        Question(o.optInt("qid", o.optInt("id")), o.optString("s"),
                            (0 until optsArr.length()).map { optsArr.optString(it) },
                            o.optInt("a", -1), o.optString("w"), o.optString("d"), o.optString("mod"),
                            seenAnswer = o.optBoolean("seenAnswer"),
                            subcat = o.optString("subcat"), kpId = o.optString("kpId"),
                            origKey = o.optString("origKey"), optOrder = optOrderFromJson(o))
                    }
                } }
                idx = p.optInt("idx").coerceIn(0, maxOf(0, items.size - 1))
                val pk = p.optJSONArray("picked") ?: JSONArray()
                picked.clear(); repeat(items.size) { picked.add(pk.optInt(it, -1)) }
                val mk = p.optJSONArray("marked") ?: JSONArray()
                marked.clear(); repeat(items.size) { marked.add(mk.optBoolean(it)) }
                val cf = p.optJSONArray("confidence") ?: JSONArray()
                confidence.clear(); repeat(items.size) { confidence.add(cf.optString(it)) }
                val qs = p.optJSONArray("qSecs") ?: JSONArray()
                qSecs.clear(); repeat(items.size) { qSecs.add(qs.optInt(it)) }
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
                val baseItems = (0 until arr.length()).mapNotNull { i ->
                    val o = arr.optJSONObject(i) ?: return@mapNotNull null
                    val optsArr = o.optJSONArray("o") ?: return@mapNotNull null
                    Question(o.optInt("qid", o.optInt("id")), o.optString("s"),
                        (0 until optsArr.length()).map { optsArr.optString(it) },
                        o.optInt("a", -1), o.optString("w"), o.optString("d"), o.optString("mod"),
                        seenAnswer = o.optBoolean("seenAnswer"),
                        subcat = o.optString("subcat"), kpId = o.optString("kpId"))
                }.filter { it.o.size >= 2 && it.a in it.o.indices }
                // 题包计分题按模块混入整卷(约一成同模块替换),不单独列、不改总题量
                // v134 模考真洗牌(含题包题):新卷新种子,进度存洗牌下标续考不变
                val mockSeed = System.nanoTime()
                items = withContext(Dispatchers.IO) { // v147 题包混入 IO
                    store.isoMixedMock(baseItems).mapIndexed { i, q ->
                        coachVariant(q, mockSeed + i * 1000003L) }
                }
                picked.clear(); repeat(items.size) { picked.add(-1) }
                marked.clear(); repeat(items.size) { marked.add(false) }
                confidence.clear(); repeat(items.size) { confidence.add("") }
                qSecs.clear(); repeat(items.size) { qSecs.add(0) }
                remaining = 120 * 60
            }
            if (items.isEmpty()) throw Exception("试卷为空，请重试")
            deadline = System.currentTimeMillis() + remaining * 1000L
            qStartAt = System.currentTimeMillis()
            loading = false
        } catch (e: Exception) {
            error = e.message ?: "试卷加载失败"; loading = false
        }
    }
    // v141 自动计时:试卷加载好即起表(deadline),交卷/暂停/退出即停;截止时刻计时息屏回来也准,到时自动交卷
    LaunchedEffect(loading, paused, submitted) {
        if (loading || paused || submitted || items.isEmpty()) return@LaunchedEffect
        var tick = 0
        while (true) {
            val newRemaining = maxOf(0,
                kotlin.math.ceil((deadline - System.currentTimeMillis()) / 1000.0).toInt())
            if (newRemaining != remaining) remaining = newRemaining // 秒不变不触发重组
            if (remaining <= 0) { submit(); break }
            tick += 1
            if (tick % 20 == 0) saveProgress() // 每 10 秒自动保存，防杀进程
            delay(500)
        }
    }
    DisposableEffect(Unit) { onDispose { saveProgress(force = true) } } // v141 退出停表并强制存档

    Column(Modifier.fillMaxSize()) {
        TopBar(title, onBack)
        when {
            loading -> Column(Modifier.fillMaxWidth().padding(top = 24.dp),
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
            submitted -> Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 10.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
                horizontalAlignment = Alignment.CenterHorizontally) {
                Spacer(Modifier.height(16.dp))
                Text(if (finalScore >= items.size / 2) "达到过关线" else "还需巩固",
                    fontSize = 24.sp, fontWeight = FontWeight.Bold)
                Text("$finalScore / ${items.size}", fontSize = 40.sp,
                    fontWeight = FontWeight.Bold, color = Teal)
                Text("错题已进错题本，未答单独计不入错题，答太快的题已排复测确认；先看诊断，再逐题复盘。",
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
                store.mockHistory.lastOrNull()?.perMod?.forEach { (mod, st) ->
                    Row(Modifier.fillMaxWidth()) {
                        Text(mod, modifier = Modifier.weight(1f))
                        Text("${st.first} / ${st.second}", fontWeight = FontWeight.SemiBold)
                    }
                }
                MockDiagCard(store, openCoach, openQuiz)
                Button(onClick = openReview, Modifier.fillMaxWidth().heightIn(min = 52.dp),
                    shape = RoundedCornerShape(16.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                    Text("逐题复盘解析", fontSize = 16.sp)
                }
                OutlinedButton(onClick = onBack, Modifier.fillMaxWidth().height(48.dp),
                    shape = RoundedCornerShape(16.dp)) { Text("回模考列表", color = Teal) }
            }
            paused -> Column(Modifier.fillMaxWidth().padding(16.dp).padding(top = 24.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text("考试已暂停", fontSize = 24.sp, fontWeight = FontWeight.Bold)
                Text("题目已遮住，倒计时停了。剩余 ${fmtClock(remaining)}，点继续回到第 ${idx + 1} 题接着答。",
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
                Button(onClick = {
                    deadline = System.currentTimeMillis() + remaining * 1000L
                    qStartAt = System.currentTimeMillis()
                    paused = false
                }, Modifier.fillMaxWidth().heightIn(min = 52.dp), shape = RoundedCornerShape(16.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                    Text("▶ 继续考试", fontSize = 16.sp)
                }
            }
            idx < items.size -> {
                val q = items[idx]
                val unanswered = picked.count { it < 0 }
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 10.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Text("${q.mod} · ${idx + 1}/${items.size}", fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.weight(1f))
                        MockTimerText { remaining }
                        Text("⏸ 暂停", fontSize = 13.sp, color = Teal,
                            modifier = Modifier.clickable {
                                remaining = maxOf(0, kotlin.math.ceil(
                                    (deadline - System.currentTimeMillis()) / 1000.0).toInt())
                                stampQ(); paused = true; saveProgress(force = true)
                            }.padding(horizontal = 8.dp, vertical = 6.dp))
                    }
                    MockTimeWarn { remaining }
                    AppProgress((idx + 1).toFloat() / items.size.coerceAtLeast(1),
                        Modifier.fillMaxWidth())
                    if (q.d.isNotEmpty()) {
                        Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                            .background(MaterialTheme.colorScheme.surfaceVariant).padding(horizontal = 14.dp, vertical = 12.dp),
                            verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text("材料", fontWeight = FontWeight.Bold, color = Teal)
                            RichText(q.d, 15, imgMaxHeightDp = 300)
                        }
                    }
                    if (isGatedQ(q.id)) Text("⚠️ 这题答案有争议，只供参考，不计模考分。",
                        fontSize = 12.sp, color = MaterialTheme.colorScheme.error)
                    RichText(q.s)
                    EightOptTag(q.o.size)
                    q.o.forEachIndexed { i, opt ->
                        val sel = picked.getOrNull(idx) == i
                        Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                            .background(if (sel) Teal.copy(alpha = 0.18f)
                                        else MaterialTheme.colorScheme.surfaceVariant)
                            .clickable(role = Role.Button) { // v112 模考选项按压水波纹即时反馈(v143:旧版indication=null点了像没反应)
                                picked[idx] = i; saveProgress()
                            }.padding(16.dp)) {
                            Text(optLetter(i),
                                fontWeight = FontWeight.Bold,
                                color = if (sel) Teal else MaterialTheme.colorScheme.onSurface,
                                modifier = Modifier.width(28.dp))
                            Box(Modifier.weight(1f)) { RichText(opt, imgMaxHeightDp = 120) }
                            if (sel) Text("●", color = Teal, fontWeight = FontWeight.Bold)
                        }
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedButton(onClick = {
                            if (idx > 0) { stampQ(); idx -= 1; saveProgress() }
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
                            if (next != null) { stampQ(); idx = next; saveProgress() }
                        }, enabled = unanswered > 0, shape = RoundedCornerShape(10.dp)) {
                            Text("跳到未答", color = Teal)
                        }
                        if (idx < items.size - 1) {
                            Button(onClick = { stampQ(); idx += 1; saveProgress() },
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
                    Spacer(Modifier.height(12.dp))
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
                                marked.getOrNull(i) == true -> Teal.copy(alpha = 0.35f)
                                done -> Teal.copy(alpha = 0.18f)
                                else -> MaterialTheme.colorScheme.surfaceVariant
                            })
                            .clickable { stampQ(); idx = i; showCard = false; saveProgress() }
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
                    (if (un.size > 12) " 等" else "") + " 题）。交卷后未答单独计、不入错题，可在结果页回看解析。")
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
fun MockReviewView(store: Store, onBack: () -> Unit, openCoach: (Lesson) -> Unit = {},
                   openQuiz: (String, String, Int) -> Unit = { _, _, _ -> }) {
    val review = remember(store.fullReviewJson) {
        try { store.fullReviewJson?.let { JSONObject(it) } } catch (e: Exception) { null }
    }
    var onlyWrong by remember { mutableStateOf(true) }
    var expanded by remember { mutableIntStateOf(-1) }
    Column(Modifier.fillMaxSize()) {
        TopBar("模考复盘", onBack)
        if (review == null) {
            Column(Modifier.padding(horizontal = 16.dp, vertical = 12.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("还没有模考记录，交卷后这里能逐题看解析。",
                    color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 14.sp)
                Text("返回模考列表开始一卷 ›", color = Teal, fontWeight = FontWeight.Bold,
                    fontSize = 14.sp,
                    modifier = Modifier.clickable(role = Role.Button) { onBack() }
                        .padding(vertical = 6.dp))
            }
            return@Column
        }
        val isoTick = store.isoPackReadyTick // v147 题包后台解析完复盘题面补齐
        val itemsArr = review.optJSONArray("items") ?: JSONArray()
        val pickedArr = review.optJSONArray("picked") ?: JSONArray()
        val rows = (0 until itemsArr.length()).mapNotNull { i ->
            val o = itemsArr.optJSONObject(i) ?: return@mapNotNull null
            val isoQid = o.optString("isoQid")
            val q = if (isoQid.isNotEmpty()) {
                // 题包题复盘只存了 qid:回本机题包取题面;包未加载先占位不串位
                store.isoQuestionByQid(isoQid)
                    ?.let { iq -> applyOptOrder(
                        iq.copy(mod = o.optString("mod").ifEmpty { iq.mod }),
                        optOrderFromJson(o)) }
                    ?: Question(0, "题包题（题面只存本机题包，题包加载好后回来看解析）",
                        List(8) { "—" }, o.optInt("a", 0).coerceIn(0, 7),
                        "", "", o.optString("mod"),
                        isoQid = isoQid, henan = o.optBoolean("henan"))
            } else {
                val optsArr = o.optJSONArray("o") ?: return@mapNotNull null
                Question(0, o.optString("s"),
                    (0 until optsArr.length()).map { optsArr.optString(it) },
                    o.optInt("a", -1), o.optString("w"), o.optString("d"), o.optString("mod"))
            }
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
        LazyColumn(Modifier.weight(1f).padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            item { MockDiagCard(store, openCoach, openQuiz) }
            items(shown) { (i, q, my) ->
                val ok = my == q.a
                Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant)
                    .clickable { expanded = if (expanded == i) -1 else i }.padding(14.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Row {
                        Text("第 ${i + 1} 题 · ${q.mod}", fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.weight(1f))
                        Text(if (ok) "✓ 答对" else if (my < 0) "未作答" else "✕ 答错",
                            fontSize = 12.sp, fontWeight = FontWeight.Bold,
                            color = if (ok) correctColor() else MaterialTheme.colorScheme.error)
                    }
                    Text(noBreakPercent(cleanHtml(q.s)), style = TextStyle(fontSize = 15.sp, lineHeight = 23.sp, lineBreak = StrictLineBreak),
                        maxLines = if (expanded == i) Int.MAX_VALUE else 2,
                        overflow = TextOverflow.Ellipsis)
                    Text(if (my < 0) "未作答 · 正确答案是上面标绿的那一项"
                        else if (ok) "你选对了 ✓" else "你选错了 ✗ 正确答案是上面标绿的那一项",
                        fontSize = 13.sp, color = Teal)
                    if (expanded == i) {
                        if (q.d.isNotEmpty()) RichText(q.d, 14, imgMaxHeightDp = 300)
                        q.o.forEachIndexed { oi, opt ->
                            Row {
                                Text(optLetter(oi),
                                    fontWeight = FontWeight.Bold,
                                    color = when {
                                        oi == q.a -> correctColor()
                                        oi == my -> MaterialTheme.colorScheme.error
                                        else -> MaterialTheme.colorScheme.onSurface
                                    }, modifier = Modifier.width(26.dp))
                                Box(Modifier.weight(1f)) { RichText(opt, 14, imgMaxHeightDp = 120) }
                            }
                        }
                        if (q.w.isNotEmpty()) {
                            Text("解析", fontWeight = FontWeight.Bold, color = Teal)
                            RichText(stripExplainLetters(q.w), 14)
                        }
                        if (q.isoQid.isEmpty()) FavNoteBar(store, q.mod.ifEmpty { "综合" }, q, review.optString("title"))
                    }
                }
            }
            item { Spacer(Modifier.height(8.dp)) }
        }
    }
}

// ================= 申论全文 + 写作 + DeepSeek 批改 =================
data class Rubric(val name: String, val max: Int, val desc: String)

// 申论材料按题给:只展示题干关联材料,识别不出标注待核不乱给
fun filterEssayMaterials(prompt: String, mats: String): String {
    val m = Regex("^关联材料：([^\n]+)").find(prompt) ?: return mats
    val refs = Regex("材料\\s*(\\d+)").findAll(m.groupValues[1]).map { it.groupValues[1].toInt() }.toList()
    if (refs.isEmpty()) return "【材料范围待核】题干未标明用哪几则材料，已隐藏整套材料，避免给错。"
    val parts = mats.split(Regex("(?=材料\\s*\\d+\\s*[\n：:])"))
    val picked = parts.filter { p -> Regex("^材料\\s*(\\d+)").find(p)?.groupValues?.get(1)?.toIntOrNull() in refs }
    if (picked.isEmpty()) return "【材料范围待核】本题需材料" + refs.joinToString("、") + "，但材料文本未按则拆分，已隐藏整套材料，避免给错。"
    return "本题只给：材料" + refs.joinToString("、材料") + "\n\n" + picked.joinToString("\n\n") { it.trim() }
}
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

// v134 申论拼装候选来自本题材料:按题型挑对的句子+同材料干扰句,
// 不用参考要点作正确句(写前不泄露采分点);拼好预填半成品。
// scaffoldLevel 逐步撤候选:0=3对句+3干扰,1=2+2,>=2=2对句+1干扰(自己补更多)
fun essayAssembleOptions(f: EssayFull, scaffoldLevel: Int): List<Pair<String, Boolean>> {
    val mats = filterEssayMaterials(f.prompt, f.materials)
    val sentences = splitSentences(mats)
        .map { it.replace(Regex("^材料\\s*\\d+\\s*[：:]?"), "").trim() }
        .filter { it.length in 12..110 && !it.startsWith("本题只给") &&
            !it.startsWith("【材料范围待核】") }
        .distinct()
    val ask = f.type + f.prompt
    val targetSignals = when {
        ask.contains("问题") || ask.contains("不足") ->
            listOf("不足", "缺乏", "困难", "不到位", "薄弱", "缺少", "滞后", "不完善", "问题")
        ask.contains("原因") || ask.contains("成因") ->
            listOf("因为", "由于", "源于", "导致", "主因", "根源")
        ask.contains("影响") || ask.contains("意义") ->
            listOf("促进", "提升", "改善", "增强", "带动", "有利于", "推动")
        else -> listOf("建立", "完善", "加强", "推进", "开展", "实施", "出台", "增设",
            "开通", "组织", "培训", "补贴", "整改", "落实", "健全", "优化", "推行", "设立")
    }
    val otherSignals = listOf("满意", "增长", "下降", "提升至", "成效", "投诉", "方便",
        "不足", "缺乏", "困难", "因为", "由于")
    fun score(s: String, signals: List<String>) = signals.count { s.contains(it) }
    val need = if (scaffoldLevel >= 1) 2 else 3
    val distractWant = when { scaffoldLevel >= 2 -> 1; scaffoldLevel == 1 -> 2; else -> 3 }
    val ranked = sentences.withIndex()
        .filter { score(it.value, targetSignals) > 0 }
        .sortedWith(compareByDescending<IndexedValue<String>> {
            score(it.value, targetSignals) }.thenBy { it.index })
    var correct = ranked.take(need).sortedBy { it.index }.map { it.value }
    if (correct.isEmpty()) {
        // 材料里挑不出对口句时退材料前两句(仍是本题材料,不用参考要点)
        correct = sentences.take(2)
    }
    val distract = sentences.filter { it !in correct }
        .sortedByDescending { score(it, otherSignals) }
        .take(distractWant).toMutableList()
    if (distract.size < distractWant) {
        distract += listOf("要努力提升服务水平，让群众满意。",
            "群众很满意，出行更方便了。").filter { it !in distract }
            .take(distractWant - distract.size)
    }
    if (correct.isEmpty()) {
        // 材料为空兜底:通用例子句明说练手,不冒充本题材料
        return listOf(
            "完善设施服务：设候车亭、开通预约乘车。" to true,
            "优化线路票价：开通城乡线路，票价降下来。" to true,
            "群众很满意，出行更方便了。" to false)
    }
    return correct.map { it to true } + distract.map { it to false }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun EssayScaffoldCard(f: EssayFull, scaffoldLevel: Int, onAssemble: (String) -> Unit) {
    val options = remember(f.id, scaffoldLevel) { essayAssembleOptions(f, scaffoldLevel) }
    var assembled by remember(f.id) { mutableStateOf("") }
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
        .background(Teal.copy(alpha = 0.08f)).padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("先拼句子，不用空白写", fontWeight = FontWeight.Bold, fontSize = 16.sp, color = Teal)
        Text("示范一句（例子，不是本题答案）：完善设施服务。设候车亭、开通预约乘车。\n" +
            "下面句子都来自本题材料：已预选半成品（可点掉换），再自己选满、点提交。效果句（钱变多）、问题句和口号别选，提交错会说明。" +
            if (scaffoldLevel >= 2) "你已拼过几次，这次候选变少，自己补的更多。" else "",
            fontSize = 13.sp, lineHeight = 19.sp)
        AssemblePick(options, done = assembled.isNotEmpty()) { assembled = it }
        if (assembled.isNotEmpty()) Button(onClick = {
            val numbered = assembled.lines().filter { it.isNotBlank() }
                .mapIndexed { i, line -> "${i + 1}. $line" }.joinToString("\n") +
                "\n${assembled.lines().count { it.isNotBlank() } + 1}. ___：___。"
            onAssemble(numbered)
        }, Modifier.fillMaxWidth().heightIn(min = 52.dp),
            shape = RoundedCornerShape(14.dp),
            colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
            Text("把拼好的放进作答框，再改", fontWeight = FontWeight.Bold, fontSize = 15.sp)
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun EssayDetailView(entry: EssayEntry, store: Store, onBack: () -> Unit,
                    openCoach: (Lesson) -> Unit = {}) {
var full by remember { mutableStateOf<EssayFull?>(null)}
var modelText by remember { mutableStateOf<String?>(null)}
var error by remember { mutableStateOf<String?>(null)}
var draft by rememberSaveable(entry.id) { mutableStateOf(store.essayDrafts[entry.id]?: "")}
var draftEdited by remember(entry.id) { mutableStateOf(false) }
var showPoints by remember { mutableStateOf(false)}
var showModel by remember { mutableStateOf(false)}
var grading by remember { mutableStateOf(false)}
var gradeSkipWarned by remember(entry.id) { mutableStateOf(false) }
var scaffoldDone by rememberSaveable(entry.id) {
    mutableStateOf((store.essayDrafts[entry.id] ?: "").isNotBlank()) }
var gradeHint by remember { mutableStateOf<String?>(null)}
var transientGrade by remember(entry.id) { mutableStateOf<String?>(null) } // v138 不完整批改只临时看,不落盘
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
delay(300)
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
f == null -> Column(Modifier.fillMaxWidth().padding(top = 24.dp),
horizontalAlignment = Alignment.CenterHorizontally,
verticalArrangement = Arrangement.spacedBy(12.dp)) {
CircularProgressIndicator(color = Teal)
Text("加载全文…首次需联网下载本卷，之后离线",
color = MaterialTheme.colorScheme.onSurfaceVariant)
}
else -> Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 10.dp),
verticalArrangement = Arrangement.spacedBy(10.dp)) {
Text(f.title, fontSize = 18.sp, fontWeight = FontWeight.Bold, lineHeight = 26.sp)
Text("${f.type} · 建议 ${f.mins} 分钟 · 满分 ${f.rubric.sumOf { it.max}} 分",
fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
if (f.materials.isNotEmpty()) {
Text("给定材料（按题给）", fontWeight = FontWeight.Bold, color = Teal, fontSize = 16.sp)
Text(noBreakPercent(filterEssayMaterials(f.prompt, f.materials)), style = TextStyle(fontSize = 15.sp, lineHeight = 24.sp, lineBreak = StrictLineBreak))
}
Text("作答要求", fontWeight = FontWeight.Bold, color = Teal, fontSize = 16.sp)
Text(noBreakPercent(f.prompt), style = TextStyle(fontSize = 15.sp, lineHeight = 24.sp, lineBreak = StrictLineBreak))
store.essayDueEntry(entry.id)?.let { d ->
if (essayDayKey(d.optString("due")) <= essayDayKey(webDay())) {
Text("二稿到期（${d.optString("due")} · 第 ${d.optInt("step") + 1} 档）：一稿先收起，用半成品重写，写完保存看对照，逐点看新增/仍缺。",
fontSize = 14.sp, lineHeight = 21.sp, fontWeight = FontWeight.Bold,
color = MaterialTheme.colorScheme.error,
modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
.background(MaterialTheme.colorScheme.error.copy(alpha = 0.08f)).padding(12.dp))
}
}
Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
.background(Teal.copy(alpha = 0.10f))
.border(1.dp, Teal.copy(alpha = 0.30f), RoundedCornerShape(14.dp))
.padding(horizontal = 14.dp, vertical = 10.dp),
verticalArrangement = Arrangement.spacedBy(3.dp)) {
val wordLimit = Regex("(\\d+)\\s*字").find(f.prompt)?.groupValues?.getOrNull(1)
Text("📌 限定要点（常驻）：${f.type} · 建议 ${f.mins} 分钟" +
if (wordLimit != null) " · 字数约 $wordLimit 字（以题干为准）" else " · 字数以题干为准",
fontSize = 14.sp, fontWeight = FontWeight.Bold, color = Teal)
Text("评分项：${f.rubric.joinToString("、") { it.name }}。只写题干要的要素，每点回材料原词；问题/原因/对策分栏，别混交。",
fontSize = 13.sp, lineHeight = 19.sp)
}
Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
.background(MaterialTheme.colorScheme.surfaceVariant)
.padding(horizontal = 14.dp, vertical = 10.dp),
verticalArrangement = Arrangement.spacedBy(6.dp)) {
Text("写之前四步（照着做，不用勾选）", fontSize = 14.sp,
fontWeight = FontWeight.Bold, color = Teal)
Text("①点要交什么 → ②圈对象字数 → ③一段段找点 → ④点交成什么样。系统按拼装流程带你走，不用自己打勾。",
fontSize = 13.sp, lineHeight = 19.sp)
Text("做法：找原句 → 删多余字 → 拼成一句（前面带头的话 + 材料做法）",
fontSize = 12.sp, lineHeight = 18.sp,
color = MaterialTheme.colorScheme.onSurfaceVariant)
}
if (!scaffoldDone && draft.isBlank()) {
val scaffoldLevel = store.teach5Obj("essayScaffold", "global")?.optInt("count") ?: 0
EssayScaffoldCard(f, scaffoldLevel) {
draft = it; draftEdited = true; scaffoldDone = true
val o = store.teach5Obj("essayScaffold", "global")?.let {
try { JSONObject(it.toString()) } catch (e: Exception) { JSONObject() }
} ?: JSONObject()
o.put("count", (o.optInt("count") + 1))
store.putTeach5("essayScaffold", "global", o)
}
}
Row(verticalAlignment = Alignment.CenterVertically) {
Text("我的作答", fontWeight = FontWeight.Bold, color = Teal,
fontSize = 16.sp, modifier = Modifier.weight(1f))
Text("${essayWordCount(draft)} 字（汉字+数字）· 草稿自动保存",
fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
}
val kb = LocalSoftwareKeyboardController.current
val focusMgr = LocalFocusManager.current
Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
    Text("完成 · 收键盘", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = Teal,
        modifier = Modifier.clip(RoundedCornerShape(999.dp)).background(Teal.copy(alpha = 0.14f))
            .clickable { kb?.hide(); focusMgr.clearFocus() }
            .padding(horizontal = 14.dp, vertical = 10.dp))
}
if (!scaffoldDone && draft.isBlank()) {
Text("拼好上面的句子，这里才出现作答框（半成品，不用空白写）。",
fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
} else {
OutlinedTextField(draft, { draft = it; draftEdited = true },
Modifier.fillMaxWidth().height(220.dp),
placeholder = { Text("半成品在这里改：每条前面一句带头的话，后面写材料做法。")})
AnswerGrid(draft)
}
Text("段首空 2 格、标题居中另占行，字数上限以题干要求为准。",
fontSize = 12.sp, color = Teal)
Text("提交前查漏（默认已写，只看例外）：已写 ${essayWordCount(draft)} 字 · 要素没错配（只写题干要的）· 每点有材料依据（回材料原词核对）· 无同义重复" +
if (draft.contains("___")) " · ⚠例外：还有 ___ 空没填" else " · 没有例外",
fontSize = 12.sp, lineHeight = 18.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
EssayFollowCard(entry, f, store, draft)
Button(onClick = {
if (draft.trim().length < 10 || draft.contains("___")) {
gradeHint = "先把半成品的空填完再批改。"
return@Button
}
if (store.deepseekKey.isEmpty()) {
gradeHint = "没有智能批改密钥也能查漏：点下面「保存一稿」，再展开参考要点逐条数漏了哪点，补上再保存。不用去填密钥。"
return@Button
}
// 先追问查漏(≤2轮)再批改；赶时间可二次点击跳过，不硬拦
if (store.teach5Obj("essayFollow", entry.id)?.optString("phase") != "done" && !gradeSkipWarned) {
gradeSkipWarned = true
gradeHint = "先完成上面追问查漏（≤2轮）再批改；赶时间再点一次可跳过追问。"
return@Button
}
grading = true; gradeHint = "正在批改，请稍等（约 10–30 秒）…"
store.saveEssayDraft(entry.id, draft)
scope.launch {
try {
val grade = aiGradeEssay(store, f, draft, essayFollowSummary(store, entry.id))
if (store.saveAiGrade(entry.id, grade, draft, f.title)) {
transientGrade = null
gradeHint = "批改完成，结果已保存"
} else {
transientGrade = grade
gradeHint = "这次批改不完整，没覆盖上次批改、也没推进二稿。下面是能看懂的部分（未保存），再点一次智能批改通常就完整了。状态与分数分开，没分不等于0分；连着不完整就先用本地查漏改二稿，稍后再批。"
}
} catch (e: Store.HttpError) {
gradeHint = when (e.code) {
401 -> "密钥无效或已过期：去「我的」→「智能批改」重新粘贴"
402 -> "智能批改余额不足：充值后再试"
429 -> "请求太频繁，稍等一分钟再试"
else -> "智能批改返回错误（${e.code}），请稍后重试"
}
} catch (e: Exception) {
gradeHint = "网络不通或请求失败：请检查网络后重试"
}
grading = false
}
}, enabled =!grading, modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp),
shape = RoundedCornerShape(14.dp),
// 申论页只留这一个 智能批改按钮；Key 只在「我的」→设置里填，本页不放 Key 输入
colors = ButtonDefaults.buttonColors(containerColor = Teal,
disabledContainerColor = MaterialTheme.colorScheme.surfaceVariant,
disabledContentColor = MaterialTheme.colorScheme.onSurfaceVariant)) {
Text(if (grading) "批改中…请稍等" else "申论智能批改", fontSize = 16.sp)
}
gradeHint?.let {
Text(it, fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
}
// 保存一稿快照+排召回,不依赖AI批改,不自评打分
OutlinedButton(onClick = {
if (draft.isBlank() || draft.contains("___")) gradeHint = "先把半成品拼好、空填完再保存一稿。"
else {
store.saveEssayDraft(entry.id, draft)
val created = store.saveEssayDraft1(entry.id, entry.title, draft)
gradeHint = if (created)
"已保存一稿：快照已存，二稿按 1/3/7/14 天召回；也可现在点二稿卡写二稿看对照。"
else "已保存一稿：一稿已有快照，未覆盖；召回排期已确认。"
}
}, modifier = Modifier.fillMaxWidth().heightIn(min = 44.dp),
shape = RoundedCornerShape(12.dp)) {
Text("保存一稿 · 排二稿召回", color = Teal, fontWeight = FontWeight.Bold)
}
transientGrade?.let { g ->
Text("这次批改不完整（未保存，不覆盖上次）", fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.error)
AiGradeBox(g, openCoach, answer = draft)
}
store.aiGrades[entry.id]?.let { g -> AiGradeBox(g, openCoach,
    answer = draft.ifBlank { store.essayDraftRecs.optJSONObject(entry.id)?.optString("draft1") ?: "" },
    onDraft2 = {
    draft = "一、___：___。\n二、___：___。"; draftEdited = true; scaffoldDone = true
    gradeHint = "一稿已收起。把半成品的空填上重写二稿，写完点二稿卡「保存二稿看对照」。"
})}
EssayDraftCard(entry, store, draft,
    onWriteDraft2 = {
        draft = "一、___：___。\n二、___：___。"; draftEdited = true; scaffoldDone = true
        gradeHint = "一稿已收起。把半成品的空填上重写二稿，写完点「保存二稿看对照」。"
    },
    onSaveDraft2 = {
        if (draft.isBlank() || draft.contains("___")) gradeHint = "二稿半成品的空还没填完，先填再保存。"
        else { store.saveEssayDraft2(entry.id, draft); gradeHint = "二稿已保存，看下面对照；再点 智能批改批改二稿。" }
    },
    onSaveDraft1 = {
        if (draft.isBlank() || draft.contains("___")) gradeHint = "当前稿半成品还没拼好，先拼再存一稿。"
        else {
            store.saveEssayDraft(entry.id, draft)
            store.saveEssayDraft1(entry.id, entry.title, draft)
            gradeHint = "已保存当前稿为一稿并排二稿召回；点「写二稿」用半成品重写，看对照。"
        }
    })
store.essayWeak[entry.id]?.let { w ->
Text("📌 $w", fontSize = 14.sp, color = MaterialTheme.colorScheme.error,
modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
.background(MaterialTheme.colorScheme.error.copy(alpha = 0.08f)).padding(12.dp))
}
val pointsUnlocked = scaffoldDone && draft.isNotBlank()
if (!pointsUnlocked) {
Text("参考要点写完再看：先拼句子写第一版，要点现在不露，免得照抄拼装。",
fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
} else {
Text(if (showPoints) "收起参考要点与评分标准" else "看参考要点与评分标准（写完再看）",
color = Teal, fontWeight = FontWeight.Bold,
modifier = Modifier.clickable { showPoints =!showPoints}.padding(vertical = 10.dp))
}
if (showPoints && scaffoldDone && draft.isNotBlank()) {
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
if ((f.model.isNotEmpty() || modelText!= null) && scaffoldDone && draft.isNotBlank()) {
Text(if (showModel) "收起范文思路与全文" else "看范文思路与全文（写完再看）",
color = Teal, fontWeight = FontWeight.Bold,
modifier = Modifier.clickable { showModel =!showModel}.padding(vertical = 10.dp))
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
Spacer(Modifier.height(12.dp))
}
}
}
}

fun essayFollowSummary(store: Store, essayId: String): String {
    val o = store.teach5Obj("essayFollow", essayId) ?: return ""
    val hist = o.optJSONArray("history")
    val parts = mutableListOf<String>()
    if (hist != null) for (i in 0 until hist.length()) parts += hist.optString(i)
    if (o.optString("verdict").isNotEmpty()) parts += "追问结论：" + o.optString("verdict")
    val miss = o.optJSONArray("stillMissing")
    if (miss != null && miss.length() > 0)
        parts += "仍漏：" + (0 until miss.length()).joinToString("；") { miss.optString(it) }
    return parts.filter { it.isNotEmpty() }.joinToString("\n")
}

@Composable
fun EssayFollowCard(entry: EssayEntry, f: EssayFull, store: Store, draft: String) {
    val saved = remember(entry.id) { store.teach5Obj("essayFollow", entry.id) }
    fun savedList(k: String): List<String> {
        val a = saved?.optJSONArray(k) ?: return emptyList()
        return (0 until a.length()).map { a.optString(it) }
    }
    var round by remember(entry.id) { mutableIntStateOf((saved?.optInt("round") ?: 1).coerceIn(1, 2)) }
    var phase by remember(entry.id) {
        val ph = saved?.optString("phase")?.ifEmpty { "ask" } ?: "ask"
        mutableStateOf(if (ph == "answer" && savedList("questions").isEmpty()) "ask" else ph) }
    var questions by remember(entry.id) { mutableStateOf(savedList("questions")) }
    var answers by remember(entry.id) { mutableStateOf(savedList("answers")) }
    var history by remember(entry.id) { mutableStateOf(savedList("history")) }
    var answer by remember(entry.id) { mutableStateOf(saved?.optString("draft") ?: "") }
    var verdict by remember(entry.id) { mutableStateOf(saved?.optString("verdict") ?: "") }
    var stillMissing by remember(entry.id) { mutableStateOf(savedList("stillMissing")) }
    var paused by remember(entry.id) { mutableStateOf(saved?.optBoolean("paused") == true) }
    var busy by remember(entry.id) { mutableStateOf(false) }
    var hint by remember(entry.id) { mutableStateOf<String?>(null) }
    var dirty by remember(entry.id) { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    fun persist() {
        store.putTeach5("essayFollow", entry.id, JSONObject()
            .put("round", round).put("phase", phase)
            .put("questions", JSONArray(questions)).put("answers", JSONArray(answers))
            .put("history", JSONArray(history)).put("draft", answer)
            .put("verdict", verdict).put("stillMissing", JSONArray(stillMissing))
            .put("paused", paused))
        dirty = false
    }
    val latestPersist by rememberUpdatedState { if (dirty) persist() }
    DisposableEffect(entry.id) { onDispose { latestPersist() } }
    fun failHint(e: Exception): String = when {
        e is Store.HttpError && e.code == 401 -> "密钥无效或已过期：去「我的」→「智能批改」重新粘贴"
        e is Store.HttpError && e.code == 402 -> "智能批改余额不足：充值后再试"
        e is Store.HttpError && e.code == 429 -> "请求太频繁，稍等一分钟再试"
        e is Store.HttpError -> "DeepSeek 返回错误（${e.code}），请稍后重试"
        else -> e.message ?: "网络不通或请求失败：请检查网络后重试"
    }
    fun strList(o: JSONObject, k: String): List<String> {
        val a = o.optJSONArray(k) ?: return emptyList()
        return (0 until a.length()).map { a.optString(it) }.filter { it.isNotBlank() }
    }

    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
        .background(Teal.copy(alpha = 0.08f)).padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("先追问查漏，再批改（≤2轮 · 只查漏不代写）",
            fontWeight = FontWeight.Bold, color = Teal, fontSize = 15.sp)
        when (phase) {
            "done" -> {
                Text("追问完成 ✓ ${verdict}", fontSize = 14.sp, lineHeight = 21.sp)
                if (stillMissing.isNotEmpty()) {
                    Text("仍漏（下次重写先补）：${stillMissing.joinToString("；")}",
                        fontSize = 13.sp, lineHeight = 19.sp,
                        color = MaterialTheme.colorScheme.error)
                }
                Text("现在点下面「智能批改」，批改会核对这些漏点补上没有。",
                    fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Text("重新追问（仍≤2轮）", color = Teal, fontWeight = FontWeight.Bold,
                    fontSize = 13.sp, modifier = Modifier.clickable {
                        round = 1; phase = "ask"; questions = emptyList(); answers = emptyList()
                        history = emptyList(); answer = ""; verdict = ""; stillMissing = emptyList()
                        paused = false; hint = null; persist()
                    }.padding(6.dp))
            }
            "answer" -> {
                Text("第 $round/2 轮追问" + if (paused) " · 已暂停，草稿已保存" else "",
                    fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                questions.forEachIndexed { i, q ->
                    Text("${i + 1}. $q", fontSize = 14.sp, fontWeight = FontWeight.SemiBold,
                        lineHeight = 21.sp)
                }
                if (paused) {
                    Button(onClick = { paused = false; hint = null; persist() },
                        Modifier.fillMaxWidth().heightIn(min = 48.dp),
                        shape = RoundedCornerShape(14.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                        Text("继续补漏", fontSize = 15.sp)
                    }
                } else {
                    OutlinedTextField(answer, { answer = it; dirty = true; hint = null },
                        Modifier.fillMaxWidth().height(110.dp),
                        placeholder = { Text("写补漏回答；也可直接改上面作答，这里写明补了什么、材料依据在哪…") })
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Button(onClick = {
                            if (answer.isBlank()) {
                                hint = "先写补漏回答，或写明已改到上面作答的哪一段。"
                                return@Button
                            }
                            if (store.deepseekKey.isEmpty()) {
                                hint = "还没填 DeepSeek Key：去「我的」→「智能批改」里粘贴你的 Key"
                                return@Button
                            }
                            busy = true; hint = "正在查漏，请稍等…"
                            val curRound = round; val curQs = questions; val curAns = answer
                            scope.launch {
                                try {
                                    val r = aiEssayFollowUp(store, f, draft, curRound, curQs, curAns, "check")
                                    val miss = strList(r, "stillMissing")
                                    val nextQs = strList(r, "questions")
                                    answers = answers + curAns
                                    history = history + ("第${curRound}轮追问：" +
                                        curQs.joinToString("；") + "｜补漏：" + curAns)
                                    verdict = r.optString("verdict")
                                    stillMissing = miss; answer = ""; paused = false
                                    if (miss.isEmpty() || curRound >= 2) {
                                        phase = "done"; hint = null
                                    } else {
                                        round = 2; phase = "answer"
                                        questions = nextQs.ifEmpty {
                                            miss.map { "补上「$it」：材料依据/原词是什么？写进哪一段？" } }
                                        hint = "还有漏点，进入第 2 轮追问（最后一轮）。"
                                    }
                                    persist()
                                } catch (e: Exception) { hint = failHint(e) }
                                busy = false
                            }
                        }, enabled = !busy, modifier = Modifier.weight(1f).heightIn(min = 50.dp),
                            shape = RoundedCornerShape(14.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = Teal,
                                disabledContainerColor = MaterialTheme.colorScheme.surfaceVariant,
                                disabledContentColor = MaterialTheme.colorScheme.onSurfaceVariant)) {
                            Text(if (busy) "查漏中…" else "提交本轮查漏", fontSize = 15.sp)
                        }
                        OutlinedButton(onClick = {
                            paused = true; hint = "已暂停，补漏草稿已保存，回来续答。"; persist()
                        }, enabled = !busy, modifier = Modifier.heightIn(min = 50.dp),
                            shape = RoundedCornerShape(14.dp)) {
                            Text("暂停续学", color = Teal, fontSize = 15.sp)
                        }
                    }
                }
            }
            else -> {
                Text("写完先别急着批改：智能批改只追问你漏掉的要点、材料依据和逻辑连接，" +
                    "你补上后再批改。最多 2 轮，不打分、不代写、不给范文。",
                    fontSize = 13.sp, lineHeight = 19.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
                Button(onClick = {
                    if (draft.trim().length < 10) {
                        hint = "先写一点答案再追问（至少 10 个字）"; return@Button
                    }
                    if (store.deepseekKey.isEmpty()) {
                        hint = "还没填 DeepSeek Key：去「我的」→「智能批改」里粘贴你的 Key"
                        return@Button
                    }
                    busy = true; hint = "正在生成追问，请稍等…"
                    scope.launch {
                        try {
                            val r = aiEssayFollowUp(store, f, draft, 1, emptyList(), "", "ask")
                            val qs2 = strList(r, "questions")
                            if (qs2.isEmpty()) throw Exception("追问生成失败，请重试")
                            round = 1; phase = "answer"; questions = qs2.take(3)
                            answers = emptyList(); history = emptyList(); answer = ""
                            verdict = r.optString("verdict")
                            stillMissing = strList(r, "stillMissing"); paused = false; hint = null
                            persist()
                        } catch (e: Exception) { hint = failHint(e) }
                        busy = false
                    }
                }, enabled = !busy, modifier = Modifier.fillMaxWidth().heightIn(min = 50.dp),
                    shape = RoundedCornerShape(14.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Teal,
                        disabledContainerColor = MaterialTheme.colorScheme.surfaceVariant,
                        disabledContentColor = MaterialTheme.colorScheme.onSurfaceVariant)) {
                    Text(if (busy) "生成中…" else "生成第 1 轮追问", fontSize = 15.sp)
                }
            }
        }
        hint?.let { Text(it, fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant) }
    }
}

// 申论追问接口：mode=ask 生成追问 / mode=check 核对补漏。只查漏，不打分不代写。
suspend fun aiEssayFollowUp(store: Store, es: EssayFull, draft: String, round: Int,
                            questions: List<String>, answer: String, mode: String): JSONObject {
    val pointsText = es.points.mapIndexed { i, p -> "${i + 1}. $p" }.joinToString("\n")
    val rubricText = es.rubric.joinToString("\n") { "${it.name}（${it.max} 分）：${it.desc}" }
    val task = if (mode == "ask")
        "任务：对照参考要点，只找考生作答最关键的漏点（最多3个），每个漏点提一个追问，" +
            "引导考生回材料找原词/依据、补逻辑连接。不要直接报出要点答案，不要代写，不要打分。" +
            "stillMissing 列漏点短语，verdict 一句话说明主要漏在哪。"
    else
        "任务：判断补漏回答是否补上了本轮追问的漏点。stillMissing 只列仍漏的短语；" +
            "若仍漏且当前是第1轮，questions 给最多2个更具体的追问；当前是第2轮则 questions 为空数组。" +
            "verdict 一句话只说补上了什么、仍漏什么。不要打分，不要代写，不要给范文。"
    val body = JSONObject()
        .put("model", "deepseek-v4-flash").put("temperature", 0.3).put("max_tokens", 900)
        .put("messages", JSONArray()
            .put(JSONObject().put("role", "system").put("content",
                "你是一位公务员考试申论老师，只做追问查漏：不打分、不代写、不给整篇范文或完整改写。" +
                    "只输出 JSON，不要解释，不要 markdown 代码块。" +
                    "JSON 结构：{\"questions\":[\"追问\"],\"stillMissing\":[\"漏点短语\"],\"verdict\":\"一句话结论\"}"))
            .put(JSONObject().put("role", "user").put("content",
                "${es.title}（${es.type}）第${round}轮\n\n材料：\n${es.materials.take(6000)}\n\n" +
                    "作答要求：\n${es.prompt.take(2000)}\n\n参考要点：\n$pointsText\n\n评分标准：\n$rubricText\n\n" +
                    "考生作答：\n${draft.take(4000)}" +
                    (if (questions.isNotEmpty()) "\n\n本轮追问：\n" +
                        questions.mapIndexed { i, q -> "${i + 1}. $q" }.joinToString("\n") else "") +
                    (if (answer.isNotEmpty()) "\n\n补漏回答：\n${answer.take(2000)}" else "") +
                    "\n\n$task")))
        .toString()
    val resp = withContext(Dispatchers.IO) {
        store.httpPostJson("https://api.deepseek.com/v1/chat/completions",
            mapOf("Authorization" to "Bearer ${store.deepseekKey}"), body, 60000)
    }
    val choice0 = JSONObject(resp).optJSONArray("choices")?.optJSONObject(0)
    val content = choice0?.optJSONObject("message")?.optString("content") ?: ""
    val finishLength = choice0?.optString("finish_reason") == "length" // v139 截断硬判据
    return try {
        val d = JSONObject(repairGradeJson(content))
        if (d.optJSONArray("questions") == null && d.optJSONArray("stillMissing") == null)
            throw Exception("返回格式异常，请重试")
        d
    } catch (e: Exception) {
        if (mode == "check") throw Exception("智能批改查漏返回异常，请重试")
        val lines = content.lines().map { it.trim() }.filter { it.isNotEmpty() }.take(3)
        if (lines.isEmpty()) throw Exception("追问生成失败，请重试")
        JSONObject().put("questions", JSONArray(lines))
            .put("stillMissing", JSONArray()).put("verdict", "")
    }
}

@Composable
fun AiGradeBox(gradeJson: String, openCoach: (Lesson) -> Unit = {},
               answer: String = "", onDraft2: () -> Unit = {}) {
    val g = remember(gradeJson) {
        try { JSONObject(gradeJson) } catch (e: Exception) { null }
    } ?: return
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
        .background(Teal.copy(alpha = 0.08f)).padding(horizontal = 14.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("申论智能批改 · ${g.optString("day")}",
            fontWeight = FontWeight.Bold, color = Teal)
        Text("能力边界：智能批改只查漏不判分，估分仅供参考、非官方评分；逐采分点结论须能在作答原文定位，定位不到标低置信/未命中。",
            fontSize = 12.sp, lineHeight = 18.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant)
        run {
            val pcs0 = g.optJSONArray("pointsCheck")
            if (pcs0 != null && pcs0.length() > 0) {
                var h = 0; var pa = 0; var mi = 0; var un = 0
                for (i in 0 until pcs0.length()) {
                    when (pcs0.optJSONObject(i)?.optString("status")) {
                        "hit" -> h++; "partial" -> pa++; "miss" -> mi++; else -> un++
                    }
                }
                Text("机器可核层：采分点命中 $h · 部分 $pa · 漏 $mi" +
                    if (un > 0) " · 未核对 $un（异常，不算漏）" else "",
                    fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
            }
        }
        if (g.optBoolean("incomplete")) Text(
            "这次批改返回不完整，已整理能看懂的部分；分数不完整时不硬给分，再点一次批改通常就完整了。先看漏点：下面标 ✗/◐ 的就是漏的，下一句先补那条。",
            fontSize = 13.sp, lineHeight = 19.sp, color = MaterialTheme.colorScheme.error)
        val scores = g.optJSONArray("scores")
        if (scores != null && scores.length() > 0) {
            // v138 total缺失/分项缺失不显示0分区间
            if (!g.isNull("total") && g.optInt("missingScore") == 0) {
                val band130 = maxOf(1, Math.round(g.optInt("max") * 0.08).toInt())
                Text("训练评分（区间）：约 ${maxOf(0, Math.round(g.optDouble("total")).toInt() - band130)}–${minOf(g.optInt("max"), Math.round(g.optDouble("total")).toInt() + band130)} / ${g.optInt("max")} 分。这是训练参考，不是阅卷分；依据见下方逐条材料引用。",
                    fontSize = 17.sp, fontWeight = FontWeight.Bold)
            } else {
                Text("这次批改不完整：${if (g.optInt("missingScore") > 0) "缺 ${g.optInt("missingScore")} 项评分" else "没拿到总分"}，不按 0 分算。再点一次智能批改。",
                    fontSize = 15.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.error)
            }
            for (i in 0 until scores.length()) {
                val sc = scores.optJSONObject(i) ?: continue
                Row(Modifier.fillMaxWidth()) {
                    Text(sc.optString("name"), modifier = Modifier.weight(1f), fontSize = 14.sp)
                    Text(if (sc.isNull("score")) "异常：AI未给分"
                        else "${sc.optDouble("score")} / ${sc.optInt("max")} 分",
                        fontWeight = FontWeight.Bold,
                        color = if (sc.isNull("score")) MaterialTheme.colorScheme.error
                            else MaterialTheme.colorScheme.onSurface)
                }
                if (sc.optString("comment").isNotEmpty()) {
                    Text(sc.optString("comment"), fontSize = 13.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            // v92失分→训练动作:弱项<70%四类可点直达
            val weak = (0 until scores.length()).mapNotNull { scores.optJSONObject(it) }
                .filter { !it.isNull("score") && it.optInt("max") > 0 &&
                    it.optDouble("score") / it.optInt("max") < 0.7 }
                .sortedBy { it.optDouble("score") / it.optInt("max") }.take(3)
            if (weak.isNotEmpty()) {
                Text("失分→训练动作", fontWeight = FontWeight.Bold, color = Teal)
                weak.forEach { sc ->
                    val (cat, label) = essayLossCat(sc.optString("name"))
                    Row(verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text("${sc.optString("name")}（${cat}类失分）", fontSize = 13.sp,
                            modifier = Modifier.weight(1f))
                        Text("$label ›", color = Teal, fontWeight = FontWeight.Bold, fontSize = 13.sp,
                            modifier = Modifier.clip(RoundedCornerShape(99.dp))
                                .background(Teal.copy(alpha = 0.12f))
                                .clickable(role = Role.Button) {
                                    if (cat == "审题" || cat == "要点")
                                        LESSONS.firstOrNull { it.id == "L13" }?.let { openCoach(it) }
                                    else onDraft2()
                                }.padding(horizontal = 12.dp, vertical = 8.dp))
                    }
                }
            }
            if (g.optString("feedback").isNotEmpty()) {
                Text("丢分原因", fontWeight = FontWeight.Bold)
                Text(g.optString("feedback"), fontSize = 14.sp, lineHeight = 22.sp)
            }
            if (g.optString("rewrite").isNotEmpty()) {
                Text("修改方向（只评不代写）", fontWeight = FontWeight.Bold)
                Text(g.optString("rewrite"), fontSize = 14.sp, lineHeight = 22.sp)
            }
            val issues = g.optJSONObject("validation")?.optJSONArray("issues")
            if (issues != null && issues.length() > 0) {
                Text("这次批改有几处没核对上（不影响看丢分原因）：" + (0 until issues.length()).map { humanGradeIssue(issues.optString(it)) }.distinct().joinToString("；"),
                    fontSize = 13.sp, lineHeight = 20.sp, color = MaterialTheme.colorScheme.error)
            }
            val pcs = g.optJSONArray("pointsCheck")
            if (pcs != null && pcs.length() > 0) {
                Text("逐项采分点", fontWeight = FontWeight.Bold, color = Teal)
                for (i in 0 until pcs.length()) {
                    val pc = pcs.optJSONObject(i) ?: continue
                    val icon = when (pc.optString("status")) {
                        "hit" -> "✓ "; "partial" -> "◐部分 "; "miss" -> "✗ "; else -> "?未核对 "
                    }
                    val evRaw = pc.optString("evidence").trim()
                    val evTag = when {
                        pc.optString("status") == "miss" -> "｜未命中"
                        pc.optString("status") == "unknown" -> "｜未核对·低置信"
                        evRaw.isEmpty() || evRaw == "未写" -> "｜无原文证据·低置信"
                        answer.isNotEmpty() && answer.contains(evRaw) -> "｜✓原文定位"
                        answer.isNotEmpty() -> "｜原文未定位·低置信"
                        else -> ""
                    }
                    Text(icon + pc.optString("point") + evTag +
                        (if (pc.optString("materialEvidence").isNotEmpty())
                            "｜材料：${pc.optString("materialEvidence")}" else "") +
                        (if (pc.optString("evidence").isNotEmpty())
                            "｜作答：${pc.optString("evidence")}" else "") +
                        (if (pc.optString("status") != "hit" && pc.optString("fix").isNotEmpty())
                            "｜补：${pc.optString("fix")}" else ""),
                        fontSize = 13.sp, lineHeight = 20.sp)
                }
            }
            if (g.optString("technique").isNotEmpty()) {
                Text("本题技巧", fontWeight = FontWeight.Bold)
                Text(g.optString("technique"), fontSize = 14.sp, lineHeight = 22.sp)
            }
            val missing = g.optJSONArray("missing")
            if (missing != null && missing.length() > 0) {
                Text("查漏（对照材料原词）", fontWeight = FontWeight.Bold)
                Text((0 until missing.length()).joinToString("；") { missing.optString(it) },
                    fontSize = 14.sp, lineHeight = 22.sp)
            }
        } else if (g.optString("raw").isNotEmpty() || g.optString("feedback").isNotEmpty() ||
            g.optDouble("total") > 0) {
            val rawOld = g.optString("raw")
            val fb = g.optString("feedback").ifEmpty { salvageGradeText(rawOld, "feedback") }
            val rw = g.optString("rewrite").ifEmpty { salvageGradeText(rawOld, "rewrite") }
            val tt = if (!g.isNull("total") && g.optDouble("total") > 0) g.optDouble("total")
                else salvageGradeTotal(rawOld) ?: 0.0 // 抢不到分不显示0分
            Text("这次批改返回不完整，已把能看懂的部分整理出来，分数不完整时不硬给分；再点一次「智能批改」通常就完整了。",
                fontSize = 13.sp, lineHeight = 20.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
            if (tt > 0) Text("一稿估分：$tt / ${g.optInt("max")} 分（训练参考）",
                fontWeight = FontWeight.Bold, color = Teal)
            if (fb.isNotEmpty()) { Text("丢分原因", fontWeight = FontWeight.Bold); Text(fb, fontSize = 14.sp, lineHeight = 22.sp) }
            if (rw.isNotEmpty()) { Text("修改方向（只评不代写）", fontWeight = FontWeight.Bold); Text(rw, fontSize = 14.sp, lineHeight = 22.sp) }
            val issues = g.optJSONObject("validation")?.optJSONArray("issues")
            if (issues != null && issues.length() > 0)
                Text("这次批改有几处没核对上（不影响看丢分原因）：" + (0 until issues.length()).map { humanGradeIssue(issues.optString(it)) }.distinct().joinToString("；"),
                    fontSize = 13.sp, color = MaterialTheme.colorScheme.error)
        }
    }
}

// v92二稿闭环卡:待写/已写待批改/已批改 + diff + 采分点增删
@Composable
fun EssayDraftCard(entry: EssayEntry, store: Store, draft: String,
                   onWriteDraft2: () -> Unit, onSaveDraft2: () -> Unit,
                   onSaveDraft1: () -> Unit = {}) {
    val rec = store.essayDraftRecs.optJSONObject(entry.id)
    val state = rec?.optString("state")?.ifEmpty { "todo" } ?: "todo"
    val stateCn = when (state) {
        "written" -> "二稿已写·待批改"; "graded" -> "二稿已批改"; else -> "待写二稿"
    }
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp))
        .background(MaterialTheme.colorScheme.surfaceVariant).padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("申论二稿闭环 · $stateCn", fontWeight = FontWeight.Bold, color = Teal)
        if (rec == null || rec.optString("draft1").isEmpty()) {
            Text("还没有一稿快照。智能批改/保存一稿后会自动存一稿；也可以现在手动存，之后写二稿看增删对照，不依赖 智能批改。",
                fontSize = 13.sp, lineHeight = 19.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
            Button(onClick = onSaveDraft1, enabled = draft.isNotBlank(),
                shape = RoundedCornerShape(12.dp),
                colors = ButtonDefaults.buttonColors(containerColor = Teal,
                    disabledContainerColor = MaterialTheme.colorScheme.surfaceVariant,
                    disabledContentColor = MaterialTheme.colorScheme.onSurfaceVariant)) {
                Text("保存当前稿为一稿")
            }
            if (draft.isBlank()) Text("先在作答框写一点，再存一稿。", fontSize = 12.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
            return@Column
        }
        val g1 = rec.optJSONObject("grade1"); val g2 = rec.optJSONObject("grade2")
        Text("一稿已保存（${rec.optString("draft1").length}字）" +
            (if (g1 != null && !g1.isNull("total")) " · 一稿估分 ${g1.optDouble("total")}/${g1.optInt("max")}" else if (g1 != null) " · 一稿估分不完整" else "") +
            (if (rec.optString("draft2").isNotEmpty()) " · 二稿 ${rec.optString("draft2").length}字" else "") +
            (if (g2 != null && !g2.isNull("total")) " · 二稿估分 ${g2.optDouble("total")}/${g2.optInt("max")}" else if (g2 != null) " · 二稿估分不完整" else ""),
            fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Button(onClick = onWriteDraft2, shape = RoundedCornerShape(12.dp),
                colors = ButtonDefaults.buttonColors(containerColor = Teal)) {
                Text("写二稿（半成品重写）")
            }
            OutlinedButton(onClick = onSaveDraft2, shape = RoundedCornerShape(12.dp)) {
                Text("保存二稿看对照", color = Teal)
            }
        }
        if (state == "written") Text("二稿已保存，点上面「智能批改」批改二稿，采分点增删批改后判定。",
            fontSize = 13.sp, color = Teal)
        if (rec.optString("draft2").isNotEmpty()) {
            Text("一稿→二稿对照（红删绿增）", fontWeight = FontWeight.Bold, color = Teal)
            ShentiFourStepRecap()
            DraftDiffText(rec.optString("draft1"), rec.optString("draft2"))
            PointsChangeList(g1, g2)
            run {
                val p1a = g1?.optJSONArray("pointsCheck")
                val p2a = g2?.optJSONArray("pointsCheck")
                if (p1a != null && p2a != null && p2a.length() > 0) {
                    var added = 0; var still = 0
                    for (i in 0 until p2a.length()) {
                        val now = p2a.optJSONObject(i)?.optString("status")
                        val before = p1a.optJSONObject(i)?.optString("status")
                        if (now == "hit" && before != "hit") added++
                        if (now != "hit") still++
                    }
                    Text("逐点变化汇总：新增命中 $added · 仍缺/部分 $still",
                        fontSize = 13.sp, fontWeight = FontWeight.Bold, color = Teal)
                }
            }
            if (state == "graded") {
                val dueE = store.essayDueEntry(entry.id)
                Text(if (dueE == null)
                    "二稿已达70%销项。错因关闭须陌生题验证：去同类真题独立写一题，能找齐点才算会。"
                    else "二稿未达70%，已排 ${dueE.optString("due")} 再召回（第 ${dueE.optInt("step") + 1} 档）；先补仍缺采分点，再用陌生同类题验证。",
                    fontSize = 13.sp, lineHeight = 20.sp, color = Teal)
            }
            if (state == "written") Text("采分点增删要批改二稿后才判定，不凭字面猜。",
                fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}


// v134 批改容错:截断JSON修复+字段抢救,绝不把原始JSON/技术报错甩给用户
fun repairGradeJson(content: String): String {
    var s = content.replace("```json", "").replace("```", "").trim()
    val i = s.indexOf('{'); if (i > 0) s = s.substring(i)
    fun closeCand(x: String): String {
        val stack = mutableListOf<Char>(); var inStr = false; var esc = false
        val out = StringBuilder()
        for (c in x) {
            if (inStr) {
                when {
                    esc -> { out.append(c); esc = false }
                    c == '\\' -> { out.append(c); esc = true }
                    c == '"' -> { out.append(c); inStr = false }
                    c == '\n' -> out.append("\\n")
                    c == '\r' -> out.append("\\r")
                    c == '\t' -> out.append("\\t")
                    else -> out.append(c)
                }
            } else {
                out.append(c)
                when (c) {
                    '"' -> inStr = true
                    '{', '[' -> stack.add(c)
                    '}', ']' -> if (stack.isNotEmpty()) stack.removeAt(stack.size - 1)
                }
            }
        }
        var r = out.toString()
        if (inStr) r = r.replace(Regex("\\\\(u[0-9a-fA-F]{0,3})?$"), "") + "\""
        r = r.replace(Regex("[\\s,:]+$"), "")
        for (j in stack.size - 1 downTo 0) r += if (stack[j] == '{') "}" else "]"
        return r
    }
    var n = 0
    while (n < 60 && s.length > 2) {
        val cand = closeCand(s)
        try { JSONObject(cand); return cand } catch (e: Exception) {}
        val cut = s.lastIndexOf(',')
        if (cut < 0) break
        s = s.substring(0, cut); n++
    }
    return s
}
fun salvageGradeTotal(content: String): Double? =
    Regex("\"total\"\\s*:\\s*(-?\\d+(?:\\.\\d+)?)").find(content)?.groupValues?.get(1)?.toDoubleOrNull()
fun salvageGradeText(content: String, key: String): String {
    val m = Regex("\"" + key + "\"\\s*:\\s*\"((?:\\\\.|[^\"\\\\])*)").find(content) ?: return ""
    val raw = m.groupValues[1].replace(Regex("\\\\(u[0-9a-fA-F]{0,3})?$"), "")
    return try { JSONObject("{\"v\":\"" + raw + "\"}").optString("v") } catch (e: Exception) { raw }
}
fun humanGradeIssue(x: String): String =
    if (x.contains("JSON") || x.contains("解析失败") || x.contains("scores字段") ||
        x.contains("pointsCheck")) "批改返回不完整，已自动整理能看懂的部分" else x

// v92批改提示词规范:只评不改写/强制JSON/逐点材料依据;严格校验score=null标异常不默认零
fun kgAnswerHash(t: String): String {
    var h = 5381L
    for (ch in t) h = ((h shl 5) + h) + ch.code
    return "h" + (h and 0xffffffffL).toString(36) + "-" + t.length
}
suspend fun aiGradeEssay(store: Store, es: EssayFull, answer: String,
                         followText: String = ""): String {
    val rubricText = es.rubric.joinToString("\n") { "${it.name}（${it.max} 分）：${it.desc}" }
    val pointsText = es.points.mapIndexed { i, p -> "${i + 1}. $p" }.joinToString("\n")
    val body = JSONObject()
        .put("model", "deepseek-v4-flash").put("temperature", 0.1).put("max_tokens", 3200)
        .put("messages", JSONArray()
            .put(JSONObject().put("role", "system").put("content",
                "你是一位公务员考试申论阅卷老师。只评不代写：不给整段改写范文，rewrite只给一句修改方向。按参考要点和评分标准批改，逐采分点给材料依据。只输出合法JSON，不要解释，不要markdown。结构：{\"scores\":[{\"name\":\"与评分标准一字不差\",\"score\":数字,\"max\":数字,\"comment\":\"一句话\"}],\"total\":数字,\"feedback\":\"主要丢分原因\",\"rewrite\":\"一句修改方向\",\"pointsCheck\":[{\"point\":\"参考要点原文\",\"status\":\"hit或partial或miss\",\"materialEvidence\":\"材料原词/原句依据\",\"evidence\":\"考生原句或未写\",\"fix\":\"补法一句\"}],\"technique\":\"一句技巧\",\"missing\":[\"漏点标材料原词最多4条\"],\"followUps\":[\"追问最多2个\"]}。硬约束：scores每项必须齐全、score不超过max、total等于分项和；pointsCheck必须与参考要点条数一致逐条给status/materialEvidence/evidence，合理异述算hit不要求措辞相同；evidence必须逐字摘自考生作答原文、找不到写未写，materialEvidence逐字摘材料原词；空答或完全跑题给低分并在feedback说明。followUps只查漏不判分。长度硬限防截断：comment每条≤30字，feedback≤120字，rewrite≤40字，technique≤40字，evidence/materialEvidence各≤25字，fix≤25字，missing每条≤20字；宁可短，不可截断，JSON必须完整闭合。" +
                    if (followText.isNotEmpty()) "若有追问补漏记录，核对漏点是否已补进作答。" else ""))
            .put(JSONObject().put("role", "user").put("content",
                "【题目】${es.title}（${es.type}）\n【给定材料】\n${es.materials}\n【作答要求】\n${es.prompt}\n【参考要点】\n$pointsText\n【评分标准】\n$rubricText" +
                    (if (followText.isNotEmpty()) "\n【追问补漏记录】\n$followText" else "") +
                    "\n【考生作答】\n$answer")))
        .toString()
    val resp = withContext(Dispatchers.IO) {
        store.httpPostJson("https://api.deepseek.com/v1/chat/completions",
            mapOf("Authorization" to "Bearer ${store.deepseekKey}"), body, 60000)
    }
    val choice0 = JSONObject(resp).optJSONArray("choices")?.optJSONObject(0)
    val content = choice0?.optJSONObject("message")?.optString("content") ?: ""
    val finishLength = choice0?.optString("finish_reason") == "length" // v139 截断硬判据
    val grade = JSONObject()
    val issues = mutableListOf<String>()
    var parsed: JSONObject? = null
    // v135 主路径接 repairGradeJson:截断/围栏/前置废话先修复再解析,不丢分项不硬给0分
    val repaired = repairGradeJson(content)
    val gradeTruncated = repaired != content.replace("```json", "").replace("```", "").trim()
    if (gradeTruncated) issues.add("批改返回不完整，已自动整理能看懂的部分")
    try {
        val d = JSONObject(repaired)
        if (d.optJSONArray("scores") != null) parsed = d
        else if (!gradeTruncated) issues.add("批改返回不完整，已自动整理能看懂的部分")
    } catch (e: Exception) {
        if (!gradeTruncated) issues.add("批改返回不完整，已自动整理能看懂的部分")
    }
    if (parsed != null) {
        val arr = parsed.optJSONArray("scores")!!
        val scores = JSONArray(); var total = 0.0; var missingScore = 0
        es.rubric.forEach { r ->
            var found: JSONObject? = null
            for (j in 0 until arr.length()) {
                val sc = arr.optJSONObject(j)
                if (sc != null && sc.optString("name") == r.name) { found = sc; break }
            }
            if (found == null) for (j in 0 until arr.length()) {
                val sc = arr.optJSONObject(j); val dn = sc?.optString("name") ?: ""
                if (sc != null && dn.isNotEmpty() && (dn.contains(r.name) || r.name.contains(dn))) {
                    found = sc; break
                }
            }
            var scoreVal: Double? = null
            if (found == null) { issues.add("评分项「${r.name}」缺失，未默认零分"); missingScore++ }
            else if (found.isNull("score") || found.optDouble("score").isNaN()) {
                issues.add("评分项「${r.name}」分数非数字，未默认零分"); missingScore++
            } else {
                var v = found.optDouble("score")
                if (v < 0 || v > r.max) {
                    issues.add("评分项「${r.name}」分数越界（$v/${r.max}），已截断")
                    v = v.coerceIn(0.0, r.max.toDouble())
                }
                scoreVal = v; total += v
            }
            val sv: Double? = scoreVal
            scores.put(JSONObject().apply {
                put("name", r.name)
                if (sv != null) put("score", sv) else put("score", JSONObject.NULL)
                put("max", r.max)
                put("comment", found?.optString("comment") ?: "")
            })
        }
        val maxTotal0 = es.rubric.sumOf { it.max }
        if (!parsed.isNull("total") && !parsed.optDouble("total").isNaN() && missingScore > 0 &&
            parsed.optDouble("total") >= total && parsed.optDouble("total") <= maxTotal0) {
            total = parsed.optDouble("total")
            issues.add("批改返回不完整，总分按批改给出的总分计")
        } else if (!parsed.isNull("total") && !parsed.optDouble("total").isNaN() &&
            kotlin.math.abs(parsed.optDouble("total") - total) > 0.51 && missingScore == 0)
            issues.add("AI总分与分项和不一致，已按分项和计")
        val maxTotal = es.rubric.sumOf { it.max }
        if (total < 0 || total > maxTotal) issues.add("总分越界")
        val rawPc = parsed.optJSONArray("pointsCheck")
        if (rawPc == null || rawPc.length() == 0) issues.add("采分点未逐条核对")
        val pointsCheck = JSONArray()
        es.points.forEachIndexed { pi, point ->
            var pc: JSONObject? = null
            if (rawPc != null) for (k in 0 until rawPc.length()) {
                val cand = rawPc.optJSONObject(k); val pn = cand?.optString("point") ?: ""
                if (cand != null && (pn == point ||
                    (pn.isNotEmpty() && (pn.contains(point.take(8)) || point.contains(pn.take(8)))))) {
                    pc = cand; break
                }
            }
            if (pc == null && rawPc != null) pc = rawPc.optJSONObject(pi)
            if (pc == null) {
                issues.add("采分点「${point.take(16)}」未核对")
                pointsCheck.put(JSONObject().put("point", point).put("status", "unknown")
                    .put("hit", JSONObject.NULL).put("evidence", "AI未逐条核对（异常）")
                    .put("materialEvidence", "").put("fix", "对照材料原词自查"))
            } else {
                val status = when {
                    pc.optString("status") in listOf("hit", "partial", "miss") -> pc.optString("status")
                    pc.has("hit") && !pc.isNull("hit") -> if (pc.optBoolean("hit")) "hit" else "miss"
                    else -> "unknown"
                }
                if (status == "unknown") issues.add("采分点「${point.take(16)}」状态缺失")
                val ev = pc.optString("evidence")
                if (ev.isEmpty()) issues.add("采分点「${point.take(16)}」证据缺失")
                pointsCheck.put(JSONObject().put("point", point).put("status", status)
                    .put("hit", when (status) { "hit" -> true; "unknown" -> JSONObject.NULL; else -> false })
                    .put("evidence", ev.ifEmpty { "证据缺失（异常）" })
                    .put("materialEvidence", pc.optString("materialEvidence"))
                    .put("fix", pc.optString("fix")))
            }
        }
        grade.put("incomplete", gradeTruncated || finishLength || missingScore > 0 ||
            rawPc == null || rawPc.length() != es.points.size ||
            (0 until pointsCheck.length()).any {
                pointsCheck.optJSONObject(it)?.optString("status") !in listOf("hit", "partial", "miss") })
        // v139 硬完整性:截断/采分点条数不符/status非法=不完整,不落盘不覆盖
        grade.put("answerHash", kgAnswerHash(answer))
        grade.put("requestId", java.util.UUID.randomUUID().toString())
        grade.put("scores", scores).put("total", total).put("max", maxTotal)
            .put("missingScore", missingScore)
            .put("validation", JSONObject().put("ok", issues.isEmpty())
                .put("issues", JSONArray(issues)))
            .put("feedback", parsed.optString("feedback"))
            .put("rewrite", parsed.optString("rewrite"))
            .put("pointsCheck", pointsCheck)
            .put("technique", parsed.optString("technique"))
            .put("missing", parsed.optJSONArray("missing") ?: JSONArray())
            .put("followUps", parsed.optJSONArray("followUps") ?: JSONArray())
    } else {
        // 抢救不到总分就标 incomplete 且 total=null,绝不显示0分冒充批改结果
        val svTotal = salvageGradeTotal(repaired) ?: salvageGradeTotal(content)
        val maxT = es.rubric.sumOf { it.max }
        val svFeedback = salvageGradeText(repaired, "feedback")
            .ifEmpty { salvageGradeText(content, "feedback") }
        val svRewrite = salvageGradeText(repaired, "rewrite")
            .ifEmpty { salvageGradeText(content, "rewrite") }
        grade.put("scores", JSONObject.NULL).put("incomplete", true)
        if (svTotal != null && svTotal >= 0 && svTotal <= maxT) grade.put("total", svTotal)
        else grade.put("total", JSONObject.NULL)
        grade.put("max", maxT)
            .put("validation", JSONObject().put("ok", false)
                .put("issues", JSONArray(issues.map { humanGradeIssue(it) }.distinct())))
            .put("feedback", svFeedback.ifEmpty {
                "这次批改没返回完整，先别看分数。漏点定位：回材料逐段找题干要的那类句子，下一句先补漏的那条，再点一次批改。" })
            .put("rewrite", svRewrite.ifEmpty { "下一句怎么改：先补漏点那条，写成「带头的话。材料做法。」" })
            .put("pointsCheck", JSONArray())
            .put("missing", JSONArray())
    }
    grade.put("day", webDay()).put("ts", System.currentTimeMillis())
        .put("provider", "deepseek")
        .put("providerName", "DeepSeek V4 · deepseek-v4-flash")
    return grade.toString()
}

// 「我的」页设置区：DeepSeek key / Supabase key / 同步状态
@Composable
fun SettingsSection(store: Store) {
var dsInput by remember { mutableStateOf("") } // 密钥不明文回填,要换才重新粘贴
var sbInput by remember { mutableStateOf("")}
var dsHint by remember { mutableStateOf<String?>(null)}
var sbHint by remember { mutableStateOf<String?>(null)}
var syncInput by remember { mutableStateOf("") } // v129 同步码不明文回填/不显示,要改才填新码
var syncSharedInput by remember { mutableStateOf(store.syncShared())}
var syncHint by remember { mutableStateOf<String?>(null)}
Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
Text("这里一般不用动：同步和密钥都已设好，不显示明文。要换才填新的。",
fontSize = 13.sp, lineHeight = 19.sp, fontWeight = FontWeight.SemiBold, color = Teal)
Text("申论智能批改", fontWeight = FontWeight.Bold)
Text(if (store.deepseekKey.isEmpty()) "未填写。没有密钥时智能批改不可用。"
else "已保存密钥（只存在这台设备上，不进进度同步）。",
fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
OutlinedTextField(dsInput, { dsInput = it}, Modifier.fillMaxWidth(),
placeholder = { Text(if (store.deepseekKey.isEmpty()) "粘贴智能批改密钥（sk- 开头）" else "已保存（不显示），要换才粘贴新密钥")}, singleLine = true,
visualTransformation = PasswordVisualTransformation(),
keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password))
Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
Button(onClick = {
val v = dsInput.trim()
when {
v.isEmpty() -> dsHint = "密钥是空的，没保存。"
!v.startsWith("sk-") -> dsHint = "这个密钥看起来不对：应以 sk- 开头"
else -> { store.saveDeepseekKey(v); dsInput = ""; dsHint = "已保存，输入框已清空"}
}
}, shape = RoundedCornerShape(10.dp),
colors = ButtonDefaults.buttonColors(containerColor = Teal)) { Text("保存密钥")}
if (store.deepseekKey.isNotEmpty()) {
OutlinedButton(onClick = {
store.saveDeepseekKey(""); dsInput = ""; dsHint = "已清除"
}, shape = RoundedCornerShape(10.dp)) {
Text("清除", color = MaterialTheme.colorScheme.error)
}
}
}
dsHint?.let { Text(it, fontSize = 12.sp, color = Teal)}
Text("进度云同步", fontWeight = FontWeight.Bold,
modifier = Modifier.padding(top = 8.dp))
Text("状态：${store.syncStatus}" +
(if (store.syncNote.isNotEmpty()) " · ${store.syncNote}" else ""),
fontSize = 13.sp, color = Teal)
Text("本机同步：已设置同步码（不显示）。默认每台手机各存一份、互不干扰（同平台两台也不互通）；勾选共行才互通。保存设置不会自动拉云端，自动同步开着或点「立即同步」才同步；换行后首次同步是本机新行，旧行不迁移。", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = Teal)
OutlinedTextField(syncInput, { syncInput = it }, Modifier.fillMaxWidth(),
placeholder = { Text("已设置（不显示）；要改才填新同步码，4-32位字母数字或连字符") }, singleLine = true,
visualTransformation = PasswordVisualTransformation(),
keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password))
Row(verticalAlignment = Alignment.CenterVertically) {
Checkbox(checked = syncSharedInput, onCheckedChange = { syncSharedInput = it })
Text("共行互通", fontSize = 14.sp)
}
Row(verticalAlignment = Alignment.CenterVertically) {
Checkbox(checked = store.syncAutoEnabled,
    onCheckedChange = { store.updateSyncAutoEnabled(it) })
Text("自动同步（默认关：一端一进度，启动不自动跑；关着也能点「立即同步」）",
    fontSize = 14.sp)
}
Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
Button(onClick = {
// 输入框为空=不改同步码,只保存共行勾选(内部沿用现有码,不显示明文,不改同步逻辑)
val codeToSave = syncInput.ifBlank { store.syncCode() }
syncHint = if (store.setSyncCode(codeToSave, syncSharedInput)) {
    syncInput = ""; if (store.syncAutoEnabled) "已保存，正在同步…" else "已保存（自动同步关着，没拉云端；要同步点「立即同步」）"
} else "同步码格式不对：4-32位字母数字或连字符"
}, shape = RoundedCornerShape(10.dp),
colors = ButtonDefaults.buttonColors(containerColor = Teal)) { Text("保存同步设置")}
OutlinedButton(onClick = {
val n = store.refreshBankCache()
syncHint = "题库缓存已刷新（清 $n 个缓存文件），题目重新下载中。"
}, shape = RoundedCornerShape(10.dp)) {
Text("刷新题库缓存", color = Teal)
}
}
syncHint?.let { Text(it, fontSize = 12.sp, color = Teal)}
Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
.background(MaterialTheme.colorScheme.surfaceVariant).padding(14.dp),
verticalArrangement = Arrangement.spacedBy(6.dp)) {
Text("题库说明（只读）", fontWeight = FontWeight.Bold, color = Teal)
val qm = qualityMetaState
val qLevels = qm?.optJSONObject("levels")
Text("行测共 $BANK_TOTAL 道（主库 ${qm?.optInt("bank_total")?.takeIf { it > 0 } ?: BANK_MAIN_TOTAL} + 题包计分题 $BANK_POOL_TOTAL），计分池 $BANK_SCORED_TOTAL 道；申论 ${qm?.optInt("essay_total")?.takeIf { it > 0 }?.plus(4) ?: 3566} 道。答案有争议的题不进过关计分复测。" +
(if (qm != null) "（审核数据 ${qm.optString("generated")}）" else "（离线先用内置数据，联网后自动更新）"),
fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
Text("主库审核：通过 ${qLevels?.optInt("A") ?: 36424} · 待看 ${qLevels?.optInt("B") ?: 56} · 核对隔离 ${qLevels?.optInt("C") ?: 2466} · 答案有争议 ${qm?.optInt("disputed")?.takeIf { qm != null } ?: 193}", fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
Text("不计分题 ${gatedSetState.size + (BADQ83 + BADQ129 - gatedSetState).size} 道（核对隔离 ${gatedSetState.size} + 坏题隔离 ${(BADQ83 + BADQ129 - gatedSetState).size}，按当前名单实数算）不进过关/计分/复测，坏题自由刷题也不可见。已记录作答 ${store.attemptEvents.length()} 条 · 申论弱项按 70% 判断。",
fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
Text("数据版本 6 · 修订号 ${store.localRevision} · 应用 $APP_VERSION" +
if (store.syncConflicts.length() > 0) " · 同步冲突已合并 ${store.syncConflicts.length()} 次" else "",
fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
}
IsoImportRow(store)
Text("题库说明：行测 $BANK_TOTAL 道（计分 $BANK_SCORED_TOTAL 道），题包计分题已按模块混入刷题、教学与模考；申论 3562 条＋内置原创 4 道＝3566 道。同步码和密钥只存在这台设备上，不显示明文。",
fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
OutlinedTextField(sbInput, { sbInput = it}, Modifier.fillMaxWidth(),
placeholder = { Text(if (store.supabaseKey.isEmpty()) "云同步已内置（一般不用填）" else "已内置云同步密钥，粘贴可更换")}, singleLine = true,
visualTransformation = PasswordVisualTransformation(),
keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password))
Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
Button(onClick = {
val v = sbInput.trim()
when {
v.isEmpty() -> sbHint = "不用填，云同步已内置。"
!v.startsWith("eyJ") -> sbHint = "不用填，云同步已内置"
else -> { store.saveSupabaseKey(v); sbInput = ""; sbHint = "已保存，输入框已清空，正在同步…"; store.syncNow()}
}
}, shape = RoundedCornerShape(10.dp),
colors = ButtonDefaults.buttonColors(containerColor = Teal)) { Text("保存并同步")}
OutlinedButton(onClick = { sbHint = "正在同步…"; store.syncNow() },
enabled = store.syncStatus != "同步中…", shape = RoundedCornerShape(10.dp)) {
Text(if (store.syncStatus == "同步中…") "同步中…" else "立即同步", color = Teal)
}
}
sbHint?.let { Text(it, fontSize = 12.sp, color = Teal)}
Text(store.syncStatus + if (store.syncNote.isNotEmpty()) " · " + store.syncNote else "", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
}
}
