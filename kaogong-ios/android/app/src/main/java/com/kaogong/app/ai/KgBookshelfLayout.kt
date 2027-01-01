// 河南考公 App 个人自用 · 原生重构 P0（安卓 Compose 布局组件）
// 拟入仓路径：kaogong-ios/android/app/src/main/java/com/kaogong/app/ai/KgBookshelfLayout.kt
// 布局灵感借文库类阅读 App 的通用排法（书架网格封面卡 / 阅读页大行距 / 继续阅读卡），
// 代码为本项目原创实现，未复制任何第三方（尤其 GPL 项目）源码、资源或文案。
// 全部组件参数传入、无内部业务状态：数据由 NativeActivity 侧组装，点按回调出去。
// 底栏五大项：行测 / 申论 / 学习（中间、默认）/ 课程 / 我的；不设任何单独的地区专项入口，
// 题库全混主题库按模块刷，地区只是题目字段、不是入口。
package com.kaogong.app.ai

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

// ---------------------------------------------------------------------------
// 参数模型（调用方组装，组件不查库、不读全局状态）
// ---------------------------------------------------------------------------

/** 书架/课程网格一格。progress01 为 null 表示不显示进度条（未开始或不适用）。 */
data class KgShelfItem(
    val id: String,
    val title: String,
    /** 封面区大字（模块名或序号），文库式封面占位，不用图片也能看清是哪一类。 */
    val coverLabel: String,
    val subtitle: String = "",
    /** 人话一行：这节/这本干嘛，先给人话再给术语。 */
    val humanLine: String = "",
    val badge: String? = null,
    val progress01: Float? = null,
    /** 封面底色，null 用主题 surfaceVariant；调用方按模块传色。 */
    val coverColor: Color? = null,
)

/** 继续学习卡状态：一条线下一步干嘛写在 humanLine，主按钮只有一个。 */
data class KgContinueState(
    val title: String,
    val humanLine: String,
    val progress01: Float,
    val primaryLabel: String = "继续学习",
)

/** 底栏规格一项。key 为稳定标识，label 为展示文案。 */
data class KgTabSpec(val key: String, val label: String)

/** 底栏五大项定版顺序：行测 / 申论 / 学习（中间）/ 课程 / 我的。 */
val KG_BOTTOM_TABS: List<KgTabSpec> = listOf(
    KgTabSpec("xingce", "行测"),
    KgTabSpec("shenlun", "申论"),
    KgTabSpec("study", "学习"),
    KgTabSpec("courses", "课程"),
    KgTabSpec("mine", "我的"),
)

/** 默认选中「学习」（中间项，下标 2）。 */
const val KG_DEFAULT_TAB_INDEX: Int = 2

// ---------------------------------------------------------------------------
// 书架 / 课程网格（文库式封面卡）
// ---------------------------------------------------------------------------

/**
 * 书架课程网格：自适应列宽（默认每格最小 156dp，手机竖屏约 2 列、横屏/平板自动加列），
 * 封面区 + 标题两行 + 人话一行 + 可选进度条。整格可点，点按只回调 id。
 */
@Composable
fun KgBookshelfGrid(
    items: List<KgShelfItem>,
    onOpen: (String) -> Unit,
    modifier: Modifier = Modifier,
    minCellWidth: Dp = 156.dp,
    contentPadding: PaddingValues = PaddingValues(16.dp),
    header: (@Composable () -> Unit)? = null,
) {
    LazyVerticalGrid(
        columns = GridCells.Adaptive(minSize = minCellWidth),
        modifier = modifier.fillMaxSize(),
        contentPadding = contentPadding,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        if (header != null) {
            item(key = "__kg_shelf_header__", span = { androidx.compose.foundation.lazy.grid.GridItemSpan(maxLineSpan) }) {
                header()
            }
        }
        items(items = items, key = { it.id }) { item ->
            KgShelfCard(item = item, onClick = { onOpen(item.id) })
        }
    }
}

@Composable
fun KgShelfCard(
    item: KgShelfItem,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val coverBg = item.coverColor ?: MaterialTheme.colorScheme.surfaceVariant
    Card(
        modifier = modifier
            .fillMaxWidth()
            .semantics { contentDescription = item.title }
            .clickable(role = Role.Button, onClick = onClick),
        shape = RoundedCornerShape(14.dp),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
        elevation = CardDefaults.cardElevation(defaultElevation = 1.dp),
    ) {
        Column {
            // 封面区：文库式色块封面 + 大字标签 + 右上角徽标（如「必修」「已过关」）
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(92.dp)
                    .background(coverBg),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = item.coverLabel,
                    fontSize = 20.sp,
                    fontWeight = FontWeight.Bold,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(horizontal = 12.dp),
                )
                if (!item.badge.isNullOrBlank()) {
                    Surface(
                        shape = RoundedCornerShape(999.dp),
                        color = MaterialTheme.colorScheme.primary,
                        modifier = Modifier
                            .align(Alignment.TopEnd)
                            .padding(8.dp),
                    ) {
                        Text(
                            text = item.badge,
                            fontSize = 11.sp,
                            color = MaterialTheme.colorScheme.onPrimary,
                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 2.dp),
                        )
                    }
                }
            }
            Column(modifier = Modifier.padding(12.dp)) {
                Text(
                    text = item.title,
                    fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
                if (item.subtitle.isNotBlank()) {
                    Spacer(Modifier.height(2.dp))
                    Text(
                        text = item.subtitle,
                        fontSize = 12.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                if (item.humanLine.isNotBlank()) {
                    Spacer(Modifier.height(4.dp))
                    Text(
                        text = item.humanLine,
                        fontSize = 12.sp,
                        lineHeight = 17.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                val progress = item.progress01
                if (progress != null) {
                    Spacer(Modifier.height(8.dp))
                    LinearProgressIndicator(
                        progress = { progress.coerceIn(0f, 1f) },
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(4.dp)
                            .clip(RoundedCornerShape(999.dp)),
                    )
                }
            }
        }
    }
}

// ---------------------------------------------------------------------------
// 继续学习卡（一条线主卡：下一步干嘛 + 唯一主按钮）
// ---------------------------------------------------------------------------

@Composable
fun KgContinueLearningCard(
    state: KgContinueState,
    onContinue: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Card(
        modifier = modifier.fillMaxWidth(),
        shape = RoundedCornerShape(16.dp),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.primaryContainer),
        elevation = CardDefaults.cardElevation(defaultElevation = 0.dp),
    ) {
        Column(modifier = Modifier.padding(16.dp)) {
            Text(
                text = state.title,
                fontSize = 18.sp,
                fontWeight = FontWeight.Bold,
                color = MaterialTheme.colorScheme.onPrimaryContainer,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            Spacer(Modifier.height(4.dp))
            Text(
                text = state.humanLine,
                fontSize = 14.sp,
                lineHeight = 20.sp,
                color = MaterialTheme.colorScheme.onPrimaryContainer,
            )
            Spacer(Modifier.height(12.dp))
            LinearProgressIndicator(
                progress = { state.progress01.coerceIn(0f, 1f) },
                modifier = Modifier
                    .fillMaxWidth()
                    .height(6.dp)
                    .clip(RoundedCornerShape(999.dp)),
            )
            Spacer(Modifier.height(12.dp))
            Button(
                onClick = onContinue,
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(12.dp),
            ) {
                Text(text = state.primaryLabel, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
            }
        }
    }
}

// ---------------------------------------------------------------------------
// 阅读排版（范文/时政正文：大行距、段距、首行缩进可选、可选中复制）
// ---------------------------------------------------------------------------

/** 阅读排版规格常量，调用方可整体放大字号（fontScale）适配眼神/屏幕。 */
object KgReadingSpec {
    const val TITLE_SP = 22
    const val BODY_SP = 17
    const val BODY_LINE_HEIGHT_SP = 28
    const val HUMAN_LINE_SP = 14
    val PAGE_PADDING: Dp = 20.dp
    val PARAGRAPH_SPACING: Dp = 14.dp
}

/**
 * 阅读页：标题 + 人话导读卡 + 正文段落。
 * paragraphs 由调用方切好段；indentFirstLine=true 时每段加两个全角空格缩进（中文阅读习惯）。
 * 长文用 LazyColumn 逐段组合，避免整页一次性排版卡顿。
 */
@Composable
fun KgReadingPage(
    title: String,
    humanLine: String,
    paragraphs: List<String>,
    modifier: Modifier = Modifier,
    fontScale: Float = 1f,
    indentFirstLine: Boolean = true,
    footer: (@Composable () -> Unit)? = null,
) {
    val scale = fontScale.coerceIn(0.85f, 1.4f)
    LazyColumn(
        modifier = modifier.fillMaxSize(),
        contentPadding = PaddingValues(
            horizontal = KgReadingSpec.PAGE_PADDING,
            vertical = 16.dp,
        ),
        verticalArrangement = Arrangement.spacedBy(KgReadingSpec.PARAGRAPH_SPACING),
    ) {
        item(key = "__kg_reading_title__") {
            Column {
                Text(
                    text = title,
                    fontSize = (KgReadingSpec.TITLE_SP * scale).sp,
                    lineHeight = (KgReadingSpec.TITLE_SP * scale * 1.35f).sp,
                    fontWeight = FontWeight.Bold,
                )
                if (humanLine.isNotBlank()) {
                    Spacer(Modifier.height(10.dp))
                    Surface(
                        shape = RoundedCornerShape(12.dp),
                        color = MaterialTheme.colorScheme.surfaceVariant,
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Text(
                            text = humanLine,
                            fontSize = (KgReadingSpec.HUMAN_LINE_SP * scale).sp,
                            lineHeight = (KgReadingSpec.HUMAN_LINE_SP * scale * 1.5f).sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.padding(12.dp),
                        )
                    }
                }
            }
        }
        itemsIndexed(items = paragraphs, key = { index, _ -> index }) { _, raw0 ->
            val raw = raw0
            val text = if (indentFirstLine && raw.isNotBlank()) "　　$raw" else raw
            SelectionContainer {
                Text(
                    text = text,
                    fontSize = (KgReadingSpec.BODY_SP * scale).sp,
                    lineHeight = (KgReadingSpec.BODY_LINE_HEIGHT_SP * scale).sp,
                )
            }
        }
        if (footer != null) {
            item(key = "__kg_reading_footer__") { footer() }
        }
    }
}

// ---------------------------------------------------------------------------
// 底栏五大项
// ---------------------------------------------------------------------------

/**
 * 底栏：行测 / 申论 / 学习（中间默认）/ 课程 / 我的，标签常显不折叠。
 * 图标由调用方通过 icon 槽传入（复用 NativeActivity 现有自绘矢量图标），
 * 不传则用标签首字圆形占位；本组件不内置任何第三方图标资源。
 * selectedIndex 必须在 tabs 范围内，越界按默认项处理防崩。
 */
@Composable
fun KgBottomBar(
    selectedIndex: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    tabs: List<KgTabSpec> = KG_BOTTOM_TABS,
    icon: (@Composable (index: Int, selected: Boolean) -> Unit)? = null,
) {
    val safeSelected = if (selectedIndex in tabs.indices) selectedIndex else KG_DEFAULT_TAB_INDEX
    NavigationBar(modifier = modifier) {
        tabs.forEachIndexed { index, tab ->
            val selected = index == safeSelected
            NavigationBarItem(
                selected = selected,
                onClick = { onSelect(index) },
                icon = {
                    if (icon != null) {
                        icon(index, selected)
                    } else {
                        Box(
                            modifier = Modifier
                                .size(26.dp)
                                .clip(CircleShape)
                                .background(
                                    if (selected) MaterialTheme.colorScheme.primaryContainer
                                    else MaterialTheme.colorScheme.surfaceVariant,
                                ),
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(
                                text = tab.label.take(1),
                                fontSize = 13.sp,
                                fontWeight = if (selected) FontWeight.Bold else FontWeight.Normal,
                                color = if (selected) {
                                    MaterialTheme.colorScheme.onPrimaryContainer
                                } else {
                                    MaterialTheme.colorScheme.onSurfaceVariant
                                },
                            )
                        }
                    }
                },
                label = { Text(text = tab.label, fontSize = 12.sp) },
                alwaysShowLabel = true,
            )
        }
    }
}
