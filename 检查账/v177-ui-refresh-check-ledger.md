# v177 UI 焕新检查账（feat/v177-ui-refresh）

日期：2027-01-03　基线：origin/main v176（c447d3b）　分支：feat/v177-ui-refresh

## 一、全代码审查问题清单（改前排查结论）

### A. 布局/底栏
| # | 问题 | 定位 | 处置 |
|---|------|------|------|
| A1 | 底栏是 v172 自绘「浮岛胶囊」（白胶囊悬浮+阴影+绿色渐变选中），非原生样式 | NativeActivity.kt bottomBar 块；iOS KgFloatingIslandTabBar | **删浮岛**，Android 换 `KgBottomBar`（标准 NavigationBar，五项 alwaysShowLabel 全显）；iOS 恢复系统 TabBar 常显 |
| A2 | 课程页签图标是「双向循环箭头」（全 App 唯一双箭头图形） | Android TabIcon glyph 1；iOS arrow.triangle.2.circlepath | **去双箭头**：Android 自绘「翻开的书」；iOS SF Symbol 换 `book` |
| A3 | iOS 旧五页路径把系统 TabBar 隐藏（.toolbar(.hidden) ×5 页）再挂浮岛 | NativeApp.swift 4255-4262 | 移除隐藏修饰，系统底栏接管 |

### B. 主题
| # | 问题 | 定位 | 处置 |
|---|------|------|------|
| B1 | 主题跟随系统深色（isSystemInDarkTheme→appDarkColors），非用户要的浅色白卡 | NativeActivity setContent；iOS 无强制浅色 | **全局强制浅色**：Android `colorScheme = appLightColors()`（appDarkColors 删除）；iOS 根视图 `.preferredColorScheme(.light)` |
| B2 | 主题三档是深蓝/亮蓝/灰蓝（#1D4ED8/#0284C7/#475569），与「青绿」要求不符 | Android UI_VERSION_COLORS；iOS ThemeStore.accent | 双端统一青绿三档：深青 #0F766E / 青绿 #0D9488 / 亮青 #14B8A6，标签 A 深青/B 青绿/C 亮青 |
| B3 | 浅色盘 background #F2F2F7 偏蓝灰、outline 蓝灰 | appLightColors | 白卡(surface=白)+浅灰青底(#F4F7F6)+青灰描边，红/绿仅答错答对 |

### C. 死代码/重复（全为静态机检证实零调用/零触达）
| # | 项 | 证据 | 处置 |
|---|----|----|----|
| C1 | Android `KgXingceSliceRoot` 独立灰度五页壳 | 全仓零引用（仅注释提及） | 删除 |
| C2 | 切片 legacy 三槽（legacyEssay/legacyCourses/legacyMine）+ 三个占位兜底页 KgShenlunPlaceholderScreen/KgCoursesScreen/KgMineScreen | 唯一入口 KgSliceTabContent 硬编码传 null，且入口条件限定 tab∈{0,2}，tab1/3/4 分支永不触达 | 删除（申论/课程/我的始终走旧页全套，功能不丢） |
| C3 | 切片 `showBottomBar`/Scaffold 分支 | 唯一调用点固定 false | 删除（底栏统一由 NativeActivity 提供，无双底栏） |
| C4 | `KgSliceRoute.LessonDetail` 死路由+详情分支 | 仅被已删的 KgCoursesScreen 触发 | 删除 |
| C5 | `lessonsPage`/`lessonSteps` 查询方法 | 唯一消费方是 C2 死页面 | 删除（DAO 与 Room schema 不动，零迁移风险） |
| C6 | `appDarkColors()` + isSystemInDarkTheme | B1 后成死代码 | 删除 + 6 个失效 import |
| C7 | iOS `KgFloatingIslandTabBar`/`KgTabBarVisibility`/`kTabBarGreenTop/Bottom` | A1 后零引用 | 删除 |
| C8 | Android 浮岛块（reduceMotion/animateFloatAsState/spring/tween/Brush/SolidColor/Settings.Global） | A1 后零引用 | 删除 + 失效 import |

### D. 串页/功能核查（均无问题，保持原状）
- 返回层级：Android 三段 BackHandler（子页逐级退→非学习页签回学习→双击退出）未动；切片 BackHandler(route !is Root) 未动。
- 切片接线：KgSliceTabContent 调用点参数完整（legacyStore/onOpenCats/onOpenShizhengLegacy/onOpenFanwen/onOpenWrong/onOpenMock/onOpenTodayTeaching/onOpenTools），双账写穿与练习锁判定未动。
- iOS 切片 KgSliceRootView 槽位接满（mock/today/tools/fanwen/wrong/cats/shizheng/essay/courses/mine），未动。
- 二级页 hideTabBar 机制保留（iOS 只去无效计数，toolbar(.hidden) 生效）。

## 二、改动清单（5 文件，+98/−509）
1. `NativeActivity.kt`：强制浅色+青绿三档+浅色盘；浮岛→KgBottomBar(五项全显)；课程图标换翻开的书；appDarkColors/浮岛/失效import 删除；APP_VERSION=v177
2. `KgXingceSlice.kt`：删 C1-C4 死代码（−10.7KB），切片收敛为只服务 tab0/2
3. `KgNativeStore.kt`：删 C5 两个查询方法
4. `NativeApp.swift`：ThemeStore 青绿三档；RootView 强制浅色；旧五页系统 TabBar 常显；hideTabBar 简化；kAppVersion=v177
5. `KgBookshelfLayout.swift`：删浮岛/可见性类/绿渐变常量；课程图标 book；KgFiveTabShell 恢复系统底栏

## 三、五轮机检（check_v177_all.py，5 轮全 PASS）
- R1 括号平衡：双端 11 文件状态机计数（支持三引号字符串）全 0。
- R2 死符号清零：18 个死符号（C1-C8 全部）双端代码行零命中。
- R3 主题：Android 强制浅色+青绿色值/标签；iOS preferredColorScheme(.light)+RGB 三档一致（换算：#0F766E=(0.059,0.463,0.431)/#0D9488=(0.051,0.580,0.533)/#14B8A6=(0.078,0.722,0.647)）；版本号双端 v177。
- R4 底栏：浮岛符号清零；KgBottomBar 已接线 selectedIndex=tab；alwaysShowLabel=true；五项 label 全；双端课程图标=书；旧 drawArc 双箭头(startAngle=-40f)清零。
- R5 功能保全：五页旧页函数、二级页（MineSectionView/LessonDetailView/MockExamView/MockListView/ToolsView/TargetGapCard/SettingsSection）、切片调用点参数、教学数据（LESSONS/kLessons）、返回层级三段守卫、练习锁守卫全部在位。

## 四、边界（如实）
- 未本地编译、未真机验证（同历代节奏）：Android 由 CI 编译 APK，iOS 侧为静态机检；quadraticBezierTo 在 compose-bom 2024.12.01 存在（1.7 起标记 deprecated，仅警告可编译）。
- 「双箭头蓝圈」全仓检索：唯一双箭头图形即课程页签循环箭头图标，已替换为书本；未发现蓝色圆形箭头控件（Android 全文件 CircleShape 仅 3 处均为选项字母圈）。
- 五页/二级页为自动换肤（主题派生 Teal 与 colorScheme），未逐页重排版；若例图有逐页布局要求需再发例图对版。
- 教学题库同步链路零改动（本轮仅 UI 层与死代码）。
