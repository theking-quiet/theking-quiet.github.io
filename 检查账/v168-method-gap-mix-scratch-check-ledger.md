# v168 四项功能检查账（补全方法句 / 目标差距卡 / 每日一练配比 / 草稿纸半屏；机检 + 逻辑对照，未编译未真机）

基线：GitHub 主仓 `origin/main` v168（commit `2b1e42a` 升版 + `b2e72c1` APK #419）。分支：`feat/v168-method-gap-mix-scratch`（基于 `origin/main` 新建，**不直推 main**），待 Muse 审合并。
四项范围（均出自 `教学审查与改进建议-v165.md` 第 6/1/3 条与 `B站与学习工具改进-v165.txt` 第 1 条）：
1. **补全方法句（挖空点选）**：带练“记一句话”把 `lesson.sum` 挖 2 个方法关键词，4 个词块（2 正确 + 2 干扰）点选补全，补对才放行下一步；纯点选零键盘。
2. **目标差距卡（样本不足明说）**：我的页展示目标分与最近有效模考（百分制折算）/ 刷题正确率的差距；模考不足 30 题、累计不足 30 题、申论缺百分制样本一律明说“样本不足”，不硬估、不倒推。
3. **每日一练配比建议**：每日一练按「复测 3（到期原题）+ 弱项 3（按正确率升序的弱项模块）+ 新题 2（已做最少模块）+ 保持 2（正确率最高模块）」出题，到期不足时弱项补到 6，样本不足的模块按混合题补；顶部显示“今日配比建议：…”。每日一练不插题包槽位。
4. **草稿纸半屏**：答题页（分类练习与即时练）顶栏「草稿」打开手写画布（安卓底对齐 58% 半屏 + 遮罩吃点击；iOS `.sheet` fraction 0.52），点「收起」不清、同组题内保留，只有「清空」才清；无计时器。
红线：**不要倒计时**（无任何倒计时/考试日倒数/计时器）；不改同步、不改题库/计分池/题包数据、不改判分口径；版本号保持 v168。

## 改动文件
1. `kaogong-ios/android/app/src/main/java/com/kaogong/app/ai/NativeActivity.kt`
   - 新增 import：`detectDragGestures`、`detectTapGestures`、`pointerInput`。
   - **补全方法句**：`CLOZE_TERMS`（196 词，与 iOS 逐项同序）、`CLOZE_DISTRACT`（7 个干扰词，66 条方法句实测 0 泄漏）；`MethodCloze`、`buildMethodCloze(lessonId, sum)`（按出现位置取前两个不重叠关键词、同位置长词优先、`lessonId` 字符和作种子排词块：偶 `[p0,d1,p1,d2]` / 奇 `[d1,p0,d2,p1]`）；`@Composable MethodClozeBlock(lessonId, sum, done, onDone)`（2×2 词块按钮，错选提示“这个词不在本课方法句里…”，补全显示整句；`showMethodCloze == null` 退回纯文本）。
   - **带练门禁**：`CoachView` step 2 改用 `MethodClozeBlock`（不再只给读）；`canNext` 要求 `clozeDone`；未满足提示“先点词把方法句补全（两个空都填对），才能继续。”。
   - **目标差距卡**：`@Composable TargetGapCard(store)`，接入「我的」页 `TargetExportRow` 前：模考 `total>=30` 才折算百分制对比目标，已做 `>=30` 只报正确率，否则明说“样本不足：已做 x/30 题、有效模考 0 次…”；申论固定明说缺百分制样本不估算；弱项模块（模考内模块 `>=5` 题或累计 `>=10` 题）列出；文案无倒计时。
   - **每日一练配比**：`chunkCatOf(chunk)` 把分片前缀映射到 `FENBI_CATS` 长名；`QuizView(catKey=="__daily__")` 加载分支改为按配比抽题（复测取 `store.reviewDue` 前 3 原题；弱项按模块正确率升序取 ≤2 模块、模块累计≥10 题；到期不足弱项补到 6；新题 2、保持 2、混合补足；抽取过滤 `BADQ83/BADQ129/isIsolatedQ/excludeKey`、题干去重、`s>=4 && w>=4`）；生成 `dailyMixNote`（“今日配比建议：…（样本不足的模块按混合题补，不硬凑弱项；题包题照常在分类练习/模考出现）”）并在答题页 `AppProgress` 下显示；`loadFresh` 重置 `dailyMixNote`。
   - **草稿纸半屏**：`@Composable ScratchPadHalfSheet(show, strokes, current, onStrokes, onCurrent, onClear, onClose)`：`if (!show) return`；全屏 30% 黑遮罩 + `detectTapGestures { }` 吃点击；底部 58% 半屏圆角卡片，标题“草稿纸 · 半屏”+「清空」（红）/「收起」（Teal）；画布 `detectDragGestures` 收笔画、`Canvas` 单 `Path` 画线 `Stroke(width = 2.6f)`；空态提示“用手指在这里写、列式、打草稿；点「收起」不清，同组题内一直保留。”。`QuizView` 与 `InstantQuizView` 各加 `showScratch/scratchStrokes/scratchCur` 状态、顶栏「草稿」入口、根布局包 `Box` 并挂载半屏层。
2. `kaogong-ios/ios/App/App/NativeApp.swift`
   - **补全方法句**：`kClozeTerms`（196 词同序）、`kClozeDistract`、`MethodClozeQ`、`buildMethodCloze(_:_:)`（`NSString` UTF-16 偏移、同位置长词优先、`unicodeScalars` 和作种子）；`struct MethodClozeCard`（`onAppear` 若已 `done` 且未填满则直接填满；`.disabled(usedChip)`）；`CoachSession` 加 `clozeDone: Bool?`；`stepTeach` 接入挖空卡，`nextButton` 放行条件同安卓。
   - **目标差距卡**：`struct TargetGapCardView(targetXz:targetSl:)`，接入 `TargetExportView.body` 首行；阈值/文案与安卓一致（`mockHistory.last(where: { $0.total >= 30 })`、模块 `t >= 5`、累计 `>= 10`）。
   - **每日一练配比**：`chunkCatOf(_:)` 同映射；`QuizView.load()` 在 `catKey == "__daily__"` 走配比分支（`pickMods` 异步取缓存分片、同过滤、同配比、`dailyMixNote` 文案一致），答题页 `SafeProgressBar` 下显示说明。
   - **草稿纸半屏**：`struct ScratchPadHalfView`（`DragGesture(minimumDistance: 0)` 累积笔画、`Canvas` 单 `Path`、`.color(Color.primary)`、线宽 2.5），以 `.sheet` + `.presentationDetents([.fraction(0.52)])` 挂在 `QuizView` 与 `InstantQuizView`；两页顶栏新增「草稿」按钮；状态在答题页内，收起保留、清空才清。
3. `check_v168_all.py`（新增，只读，可复跑）
   - 40 项机检：改动边界与红线（`diff_scope`、`red_no_data`、`red_no_countdown`、`red_no_sync_touch`、`red_version_kept`）；双端括号配平（剥注释与字符串，安卓跳过字符串插值外的 `$` 模板风险已处理，iOS 多行串与插值已剥）；两端词典逐项同序 196/196、干扰项 7/7；66 课挖空覆盖率 66/66 且格式正确；L1 期望挖空“语境/轻重”；双端函数/门禁/提示/会话字段；挖空区无输入框；差距卡接入与阈值一致、样本不足与申论文案、Python `gap_eval` 规则模拟（不足→不估算；42 题→只报正确率 66%；模考 58/120→折算 48 差 22；101/120→达标 -14）；配比说明一致与可见、分片映射一致、`daily_plan` 三种情形模拟（充足 3+3+2+2=10 无重复；无到期→弱项补到 6；无样本→10 题全混合）、每日一练不插题包槽位；草稿层结构/入口/收起不清/遮罩吃点击/无计时器；v167 函数未回归；差距卡文案无倒数词。
   - 用法：`python check_v168_all.py --round N`。
4. `检查账/v168-method-gap-mix-scratch-check-ledger.md`（本文件）

## 5 轮检查结果（本机 Python 3.13，只读，未编译未真机）
| 轮次 | 结果 | 退出码 | 日志 |
|---|---|---|---|
| 第 1 轮 | 40/40 PASS | 0 | `_work/v168_round_1.log` |
| 第 2 轮 | 40/40 PASS | 0 | `_work/v168_round_2.log` |
| 第 3 轮 | 40/40 PASS | 0 | `_work/v168_round_3.log` |
| 第 4 轮 | 40/40 PASS | 0 | `_work/v168_round_4.log` |
| 第 5 轮 | 40/40 PASS | 0 | `_work/v168_round_5.log` |

机检关键证据：
- 红线：相对 `origin/main` 改动仅 2 个源码文件（+619 / -5 行）+ 本检查账 + 检查脚本；新增行倒计时关键词命中 0；未触碰 `kaogong-100/data`、`assets/iso` 与同步调用；版本号仍 `v168`。
- 挖空覆盖：66 课方法句全部可挖出 2 个不重叠关键词并生成 4 词块；7 个干扰词在 66 条方法句中 0 出现；L1「语境」「轻重」与预期一致；双端 196 词逐项同序。
- 差距卡规则：样本不足不估算；42 题只报正确率 66%；模考 58/120 折算 48（差 22）；101/120 达标记 -14；申论固定“样本不足不估算”。
- 配比：数据充足 → 复测 3 + 弱项 3 + 新题 2 + 保持 2 = 10 无重复；无到期 → 弱项补到 6 + 新 2 + 保持 2 = 10；无任何样本 → 10 题全混合补，不硬凑弱项。
- 草稿层：安卓 58% 底对齐 + 遮罩 `detectTapGestures { }`；iOS `.sheet` + `.presentationDetents([.fraction(0.52)])`；两端 `QuizView` / `InstantQuizView` 共 4 处入口；关闭仅 `showScratch = false`，只有「清空」清笔画；无 `Timer`。
- v167 回归：`fun t130NextDays(`、`fun explainPickedNote(`、`fun PickedExplainNote(`、`func t130NextDays(`、`func explainPickedNote(` 均在；`check_v167_all.py` 跑 24/25，唯一 FAIL 是其 `diff_scope` 不认识新增的 `check_v168_all.py`（功能项 24 项全 PASS），属预期。

## 边界与说明
- 本地无 Android SDK / Xcode，**未编译、未真机、未跑 UI 测试**；以上为静态检查 + Python 行为对照，不宣称真机运行通过，待云 CI 与真机、Muse 复核。
- 挖空取词依赖 `CLOZE_TERMS` 词典与方法句本身；若后续改方法句措辞导致某课一个关键词都匹配不到，该课自动退回纯文本展示，不阻断带练（`buildMethodCloze == null` 时门禁放行）。
- 差距卡只用本地已有的目标分、模考记录、做题计数，不新拉接口、不改存储结构；「有效模考」口径为 `total >= 30` 的最近一次。
- 每日一练配比只改抽题池组合与提示文案，不改存储、不改判分；题包题仍照常在分类练习/模考出现。
- 草稿仅存在答题页内存（同组题内保留），不入库、不上传、不写文件。
- 未新增倒计时/计时器；未改同步、题库加载/计分池、教学与带练主流程（仅 step 2 由纯文本读改为挖空点选）。
