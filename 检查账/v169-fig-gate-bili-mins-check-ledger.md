# v169 检查账（题包图占位 1196 隔离清单 · 只出清单不删；B站时长字段 / 对应课 / 看后5题；机检 + 逻辑对照，未编译未真机）

基线：GitHub 主仓 `origin/main` v168（commit `b2e72c1` APK #419 / `2b1e42a` 升版）。分支：`feat/v169-fig-gate-bili-mins`（基于 `origin/main` 新建，**不直推 main**），待 Muse 审合并。
两项范围：
1. **题包图占位 1196 隔离清单（只出清单不删题）**：`kaogong-100/data/iso-bundle-1..5.json` 解密还原后计分池（`pool=true` 且解析非空）内「题干/解析仅有 `[图]` 占位、无真图」共 1196 道（v167 只读复核 `fig_placeholder` 全量 1377、计分池 1196）。方案是**清单隔离**：双端内嵌 `ISO_FIG_GATED`（qid 清单，1196 条），抽题 / 模考混入 / 分类计数时按清单不取这些题；**题包一道不删、不动答案与解析、不改数据文件**，后续补上真图后从清单移除该 qid 即恢复。另出独立清单文件 `D:/考公/题库隔离清单-图占位1196.txt`（按模块分组，判断 541 / 资料 366 / 数量 266 / 言语 15 / 常识 5 / 政治 3）。
2. **B站：时长字段 / 对应课 / 看后 5 题**（对应 `B站与学习工具改进-v165.txt` 第 1/4/2 条 + 第 3 条阈值）：
   - `BiliVideo` 新增 `mins`（分钟，0=未标）、`lessonId`（对应 66 课）、`subKey`（fenbi 小类键）；24 条双端逐条同值。
   - 时长：卡片显示「约 X 分钟」/「时长未标」；顶部筛选「全部 / 15分钟内 / 30分钟内 / 60分钟内」（未标时长的只在「全部」出现）。有据可查的 11 条落值（2→90、3→70、4→90、5→56、6→34、8→54、11→7、12→2、15→120、16→50、21→3），其余 13 条保持 0 不编时长。
   - 对应课：卡片显示「对应课 Lx · 课名 · 看后练 小类 5 题」，「去带练 Lx」直达该课带练。
   - 看后 5 题：原「看完练10题（大类混抽）」改为「看后练5题」——按视频对应小类（如 图形推理 / 逻辑判断 / 逻辑填空 / 资料分析·综合分析 等 21 条；申论 3 条不设客观题）抽 5 题；**5 题对 3 题才算看懂**：≥3 自动标「已看」，<3 提示回看对应片段再练；成绩只存本机（安卓 `bili-quiz` / iOS `native.biliQuiz`），手动「标已看」保留。

红线：不改题库/题包数据（`kaogong-100/` 零改动）、不改同步、不加倒计时/计时器、版本号仍 `v168`；不改网页端与 `data/bilibili-path.json`。

## 改动文件
1. `kaogong-ios/android/app/src/main/java/com/kaogong/app/ai/NativeActivity.kt`
   - **隔离清单**：`ISO_FIG_GATED_RAW`（1196 个 qid，按模块定序、模块内升序）+ `ISO_FIG_GATED: Set<String>`（lazy split）+ `isIsoFigGated(qid)`。过滤器接入三处：`Store.isoPoolQuestions`（`.filter { it.pool && it.qid !in ISO_FIG_GATED && (mod == null || it.module == mod) }`，分类练/带练/每日一练槽位/模考混入共用）、`isoPoolCountByModule`、`writeIsoSidecar`（计数一致）。`isoQuestionByQid` 不改（旧错题仍可回查，不制造死链）。
   - **B站**：`BiliVideo` 加 `mins / lessonId / subKey` 并给 24 条赋值；`Store.biliQuiz: Map<String,Int>`（prefs `bili-quiz`，`"bv:score,..."`）+ `recordBiliQuiz(bv, score)`（`score >= 3` 时并入 `biliWatched`）；`BiliPathView(store, openQuiz(4 参), openLesson, onBack)` 重写：顶部时长筛选 chips、卡片「约 X 分钟 / 时长未标」、「对应课 Lx · 课名」、「看后练5题」按钮（`openQuiz(subKey, "看后练5题 · <小类>", 5, bv)`）、「去带练 Lx」、「标已看」、上次练题成绩行（≥3「看懂了 ✓」/<3「还没看懂，回看对应片段再练一次」）。
   - **路由**：`Screen.Quiz` 加 `biliBv: String = ""`（`encodeScreen`/`decodeScreen` 第 6 段，旧存档缺省空串）；导航 `onFinish` 首支 `current.biliBv.isNotEmpty() -> store.recordBiliQuiz(current.biliBv, sc)`；`BiliPath` → `push(Screen.Quiz(k, t, n, "", bv))` / `push(Screen.Coach(l))`。
   - **完成页**：`QuizView` 加 `biliMode: Boolean = false`，完成页按 5 题对 3 题显示「看懂了 ✓ 已自动标『已看』」或「5 题对 3 题才算看懂，建议回看视频对应片段再练一遍」。
2. `kaogong-ios/ios/App/App/NativeApp.swift`
   - **隔离清单**：`kIsoFigGatedRaw`（同序 1196 条）+ `kIsoFigGated: Set<String>` + `isIsoFigGated(_:)`；`Store.isoPoolQuestions(moduleLong:)` 过滤条件加 `!kIsoFigGated.contains($0.qid)`（刷题槽位与模考混入共用该函数）。
   - **B站**：`struct BiliVideo` 加 `mins / lessonId / subKey` 并给 24 条赋值；`BiliPathView` 重写：`@AppStorage("native.biliQuiz")` 存成绩（`"bv:score,..."`）、`recordQuiz`（≥3 写 `watchedRaw`）、`timeLimit` 筛选 + `shownItems(_:)`、卡片同上（对应课行、看后练成绩行、去B站看 / 看后练5题 / 去带练 / 标已看）、`NavigationLink` → `QuizView(catKey: subKey, title: "看后练5题 · <小类>", count: 5, onFinish: { s, _ in recordQuiz(v.bv, s) }, biliMode: true)`、`CoachView(lesson: l)`。
   - **完成页**：`QuizView` 加 `biliMode: Bool = false`，完成页显示同样 5 题对 3 题提示。
3. `check_v169_all.py`（新增，只读，可复跑，42 项）
   - 红线/边界（`diff_scope`、`red_no_data`、`red_no_countdown`、`red_no_sync_touch`、`red_version_kept`）、双端括号配平。
   - 隔离清单：两端各 1196 条且去重同数、顺序哈希一致、双端逐项同序、集合哈希= v167 复核（且本机有明细 JSON 时逐 qid 全等）、qid 格式、分模块计数（541/366/266/15/5/3）、首尾锚点；隔离接入点（安卓 3 处 / iOS 1 处）；只加清单不删题（无 filterNot/delete/removeAll，`isoQuestionByQid` 仍可回查）；注释写明口径；网页/数据零改动。
   - B站：两端字段与 24 条数据逐条一致、9 个有据时长逐条落值、11 有值 / 13 未标、lessonId 全命中 66 课、21 条 subKey 全命中 fenbi 索引且均为「大类/小类」、申论 3 条无客观题、时长筛选模拟（全部 24 / ≤15→11,12,21 / ≤30→11,12,21 / ≤60→5,6,8,11,12,16,21）、两端显示/筛选/对应课/看后5题/阈值文案、路由与完成回调接线、手动标已看保留、B站页无 Timer、原 6 组结构与去B站看保留。
   - 回归：v167 `t130NextDays` / `explainPickedNote` / `PickedExplainNote` 仍在。
   - 用法：`python check_v169_all.py --round N`。
4. `检查账/v169-fig-gate-bili-mins-check-ledger.md`（本文件）

## 5 轮检查结果（本机 Python 3.13，只读，未编译未真机）
| 轮次 | 结果 | 退出码 | 日志 |
|---|---|---|---|
| 第 1 轮 | 42/42 PASS | 0 | `_work/v169_round_1.log` |
| 第 2 轮 | 42/42 PASS | 0 | `_work/v169_round_2.log` |
| 第 3 轮 | 42/42 PASS | 0 | `_work/v169_round_3.log` |
| 第 4 轮 | 42/42 PASS | 0 | `_work/v169_round_4.log` |
| 第 5 轮 | 42/42 PASS | 0 | `_work/v169_round_5.log` |

机检关键证据：
- 红线：相对 `origin/main` 只改 2 个源码文件 + 本检查账 + 检查脚本；`kaogong-100/`（含 `data/bilibili-path.json`、`fenbi-categories.json`、题包 iso 文件）零改动；新增行倒计时/Timer 命中 0；无同步调用；版本号仍 `v168`。
- 隔离清单：两端各 1196 条、集合哈希 `bc72c773…`（与 `题库复核-v167-iso题包-明细.json` 的 `fig_placeholder & pool=true` 逐 qid 相等）、顺序哈希 `aa8f8c6c…`；分模块 判断 541 / 资料 366 / 数量 266 / 言语 15 / 常识 5 / 政治 3；占计分池 20183 的约 5.9%。隔离后这些题不再从 `isoPoolQuestions` 取出（分类练习槽位、带练、模考混入同源），分类计数与 sidecar 同步扣减，题包数据原样保留。
- B站：24 条双端 `(mins, lessonId, subKey)` 完全一致；21 条可练（近似覆盖 言语/判断/数量/资料/常识/政治 各小类），3 条申论不设客观题；筛选口径模拟通过；`5 题对 3 题` 阈值两端同文案且 ≥3 自动并入已看。

## 边界与说明
- 本地无 Android SDK / Xcode，**未编译、未真机、未跑 UI 测试**；以上为静态检查 + Python 行为对照，不宣称真机通过，待云 CI 与真机、Muse 复核。
- 题包图占位隔离只作用于“取题/计数”入口，不改 `IsoPack` 解析、不写题包文件、不删题；旧错题/收藏里已存的题条仍可回查（`isoQuestionByQid` 未加门），不影响历史记录。
- `mins` 只在摘要/标题写明时长时落值（11 条），其余 13 条为 0（「时长未标」），不估算；时长筛选不含未标条。
- 「对应课」为人工映射到 66 课（L1..L66 内），不新增课程、不改课程数据；「看后练5题」复用现有 `QuizView` 按 fenbi 小类抽题（5 题 1 道题包槽位照常，已排除图占位清单题），不改判分口径。
- 手动「标已看」保留；自动标已看只在看后 5 题对 ≥3 时追加，不覆盖用户手动取消。
- 未新增倒计时/计时器；未改同步、题库加载/计分池、教学主流程；未改版本号。
