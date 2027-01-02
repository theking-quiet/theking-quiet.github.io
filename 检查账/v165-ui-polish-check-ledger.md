# v165 五页功能布局与整体 UI 优化检查账（机检，未真机）

基线：GitHub 主仓 v165（commit 2e0b3e6）。分支：`ui/five-pages-polish`（不直推 main），待 Muse 审合并。

## 改动文件（4 个核心源码文件，纯视觉/布局，零功能、同步、题库、教学、计分逻辑变更）
1. `kaogong-ios/android/app/src/main/java/com/kaogong/app/ai/NativeActivity.kt`
   - `HomeToolCard`、`EntryRow` 统一为「每项独立细边框圆角 18 卡 + 左 38dp 淡色圆角图标 + 中 16sp 标题/12sp 副标题 + 右 ›」，与「我的」页 `MineListCard` 同规格。
   - 学习页 `HomeView`：三行双列挤卡改单列独立卡，垂直间距统一 10dp，padding 10dp，点击回调不变。
   - 课程页 `RepeatView`：去掉与顶栏重复的 17sp「必修 48 课」标题（英文小字 03 / COURSES 与顶栏保留一次）；必修/选修模块与课程条目统一左 38dp 图标框、右箭头、圆角 18、间距 10；放行进度与锁提示文案不变。
   - 行测页 `PracticeView` / `CategoryListView`：间距 10dp、圆角 18、细边框 0.5dp、左图标框 38/11。
   - 申论页 `EssayView`：带练首屏卡与主入口行圆角 12/16→18、粗边框 1dp→细边框 0.5dp、间距 10dp；带练按钮与教学文案不变。
   - 悬浮底栏：留白 22/8、圆角 24、标签 10sp 保持不变；补 0.5dp 细边框，投影 6→3dp、面色透明度 0.86→0.80，更轻巧通透。
2. `kaogong-ios/ios/App/App/NativeApp.swift`
   - 五页主列表（`HomeView`、`RepeatView`、`PracticeView`、`CourseSectionsView`）纵向间距统一 `spacing: 10`，与「我的」页一致；标题英文小字（00/01/02/03/04）与导航大标题均只出现一次。
3. `kaogong-ios/ios/App/App/KgXingceSlice.swift`
   - `KgLegacyEntryCard` 升级为独立细边框圆角 18 卡 + 左 38 淡色圆角图标 + 中标题副标题 + 右 ›，保留 `.contentShape(Rectangle())` 空白区可点。
   - 行测页补英文小字 `00 / APTITUDE TEST`；模块卡由左侧 6pt 色脊改左 38 淡色图标框 + 右 ›，教学人话、例子与已做数展示完整保留。
   - 学习页去掉重复的「书架:点一本就开始练这一块」headline 标题，间距统一 `spacing: 10`。
4. `kaogong-ios/ios/App/App/KgBookshelfLayout.swift`
   - `KgFiveTabShell` 的 TabView 补 `.toolbarBackground(.ultraThinMaterial, for: .tabBar)` 与 `.visible`，与 `RootView` 同款悬浮毛玻璃底栏；底栏顺序、tag、默认页不改。

## 未改动的红线
版本号仍 v165；同步默认关、同步码与密钥逻辑、题库计分池、教学链与带练步骤、答题判分与记账口径、内容门禁、崩溃兜底均未触碰。git diff 无账户卡/赞助入口新增。

## 验证与边界
- `check_v165_ui.py` 5 轮 × 15/15 PASS（版本号、双端卡片规格、单列/间距、英文小字、教学示例保留、底栏毛玻璃、红线 diff 守卫）。
- 双端 4 个核心文件括号/字符串增量平衡为 0。
- 本地无 Android SDK / Xcode，未编译、未真机；是否流畅、精致度与不卡不闪退待云 CI 与真机复核，不宣称已真机修好。
