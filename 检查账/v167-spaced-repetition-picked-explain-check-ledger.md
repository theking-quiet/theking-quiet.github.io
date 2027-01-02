# v167 P0 三项修复检查账（机检 + 逻辑对照，未编译未真机）

基线：GitHub 主仓 `origin/main` v166（commit `83574f7`）。分支：`fix/spaced-repetition-v166`（基于主仓 v166 新建，**不直推 main**），待 Muse 审合并。
三项范围：① 间隔重复死代码 + 到期生成/完成对账；② 解析逐项讲错项，对应实际选择不串题；③ 选项位置/长度偏差校验脚本。
红线：无倒计时、不改同步、不改题库/计分池/题包数据、不改教学链与判分口径；版本号仍在 v166（是否随合并 bump 由合并方决定）。

## 改动文件
1. `kaogong-ios/android/app/src/main/java/com/kaogong/app/ai/NativeActivity.kt`
   - **间隔重复**
     - `t130NextDays(step, lapses, reps)` 重写：旧版 `minOf(base, est)` 把 `reps>=3` 的 1.2 倍压回 base，分支永远走不到；现改为 `lapses>0` → `base*0.7` 取早（下限 1）、`reps>=3` → `base*1.2` 放长、其余保底 1/3/7/14。
     - `completeReview()`：失败回退 `t130NextDays(backStep, lapses = 1)`；成功推进 `t130NextDays(nextStep, reps = nextStep)`（step3 时 14→17，四档全过才移出）。
     - `record()` 答对分支重写为到期对账：队列已有该题且非复测会话时，普通刷题答对也推进原档（此前只有排入、没有完成推进，复测永远到期）；蒙对/看过答案/提示/超时/回退原题只顺延 1 天并记 `seenAnswer`；复测会话交给 `onAnswer` 的 `completeReview` 统一推进，避免双推进。
     - `recordWrong(..., schedule)`：复测会话抽到的同类新题答错只进错题本，不再多排一条复测（原队列项由 `completeReview` 回退），对齐 iOS。
     - `InstantQuizView` 选项点击：把 `record`/`markSeenAnswer`/`saveSession` 放后台线程执行完，再 `Handler(Looper.getMainLooper()).post { onAnswer(...) }` 回主线程通知；修复原先 `onAnswer` 与后台 `record` 竞争导致“推进被重置/覆盖”的竞态。新增 `import android.os.Handler`。
   - **解析逐项讲错项**
     - 新增 `optExplainLabel()`：剥 HTML/标签/前导 `A.`，>20 字保留「头 15…尾 6」（旧版只取前 20 字，头相同的长选项标签相同会串句；更早版本 >28 字直接跳过）。
     - `kgExplainBindLetters()`：洗牌前把解析里的 `A项/选A/正确答案是A/故选A…` 用占位符 `\u0001NN\u0002` 绑定成 `「选项短标签」`，全部替换完再落地，防止替换文本被二次改写；长选项也绑定；调用 `stripExplainLetters` 去残余字母。
     - 新增 `explainPickedNote(q, picked)`：只认绑定后的完整标签 `「…」`，按句（。；！？）挑出解析里直接说“你选的那一项”的原句，排除含“正确答案”的句子，截断 120 字；越界/纯图选项/无绑定返回空串，不猜前缀、不按字母猜。
     - 新增 `@Composable PickedExplainNote(q, picked)`：答错后显示“你选了「X」，不是正确答案；正确项是「Y」” + 解析对你选的这一项的原句（Teal 8% 底）。
     - 接入点：`QuizView` 答错块、`InstantQuizView` 答错块（`recordMain` 为真时）。
2. `kaogong-ios/ios/App/App/NativeApp.swift`
   - **间隔重复**
     - `t130NextDays(step:lapses:reps:)` 与安卓同规则，去掉 `min(base, est)` 压回。
     - `recordQuizQ`：`reviewKey` 分支失败回退 `max(0, step-1)`，传 `lapses: 1, reps: 0`（与安卓一致，不累计 lapses，避免曾错一次以后永远 0.7）；成功推进传 `lapses: 0, reps: ns`（两处：reviewKey 新题推进原档、原题普通推进）；`fsrs` 影子字段仍累计记录。
   - **解析逐项讲错项**
     - 新增 `explainOptLabel()` 同规则（`prefix(15) + "…" + suffix(6)`），重写 `kgExplainBindLetters()` 占位符 `\u{0001}%02d\u{0002}` + 长选项绑定 + `v134ExplainNoLetter`。
     - 新增 `explainPickedNote()`：按完整 `「标签」` 匹配句子，排除“正确答案”，截断 120 字。
     - 接入点：`InstantQuizView` 答错解析块、`QuizView` 解析折叠区（用 `kgExplainBindLetters(w, q.o)` 绑定原选项）、模考/课程回看页解析块（`prog.picked[i]` 实际选择）。
3. `check_v167_option_bias.py`（新增，只读）
   - 计分池口径：主库分片题号不在隔离名单（`GATED_SET|BADQ83|BADQ129|DISPUTED_GRAPHIC`）内；排除锁定项（以上/以下都、都不对、都正确等）；含图题保留位置统计、只退出长度统计。
   - 统计：A/B/C/D 位置占比（全量+分模块）、卡方（df=3，闭式 p 值）、正确项唯一最长/最短比例、正确项与干扰项平均字数、名次分布、分文件分解；写临时目录 JSON，不写题库目录、不污染仓库。
   - 用法：`python check_v167_option_bias.py [--strict] [--baseline old.json]`。
4. `check_v167_all.py`（新增，只读，可复跑）
   - 25 项机检：改动边界/红线（无倒计时、无题库与同步目录触碰）、双端括号配平（剥注释与字符串）、t130 死分支与 `completeReview`/`recordQuizQ` 传参、`InstantQuizView` 主线程 post 顺序、解析函数与调用点、`t130` 与复测阶梯 Python 逻辑对照、解析匹配不串题/长选项同头/纯图/短选项/正确项句排除测试、偏差脚本可运行与确定性。
5. `检查账/v167-spaced-repetition-picked-explain-check-ledger.md`（本文件）

## 5 轮检查结果（本机 Python 3.13，只读，未编译未真机）
| 轮次 | 结果 | 退出码 | 日志 |
|---|---|---|---|
| 第 1 轮 | 25/25 PASS | 0 | `_work/v167_round_1.log` |
| 第 2 轮 | 25/25 PASS | 0 | `_work/v167_round_2.log` |
| 第 3 轮 | 25/25 PASS | 0 | `_work/v167_round_3.log` |
| 第 4 轮 | 25/25 PASS | 0 | `_work/v167_round_4.log` |
| 第 5 轮 | 25/25 PASS | 0 | `_work/v167_round_5.log` |

机检关键证据：
- 红线：新增行 182 行，倒计时关键词命中 0；改动仅 2 个源码文件 + 2 个检查脚本 + 本检查账，`kaogong-100/` 题库与资源目录零改动。
- 逻辑对照：`t130NextDays` 默认 `[1,3,7,14]`、失败 `[1,2,5,10]`、第 3 档成功 `[1,4,8,17]`；成功阶梯 `3 → 7 → 17 → 移出`；step2 失败退至 step1 再 2 天。
- 解析匹配：A/B/C/D 各只命中自己那一项的原句；头 15 字相同的长选项靠尾 6 字标签区分；纯图选项返回空；正确项句（含“正确答案”）不混入；越界安全。
- 选项偏差（主库计分池，n=35762，不含锁定项 12 / 含图退出长度 955）：A 22.9%(8196) / B 25.8%(9232) / C 26.0%(9296) / D 25.3%(9038)，chi2=86.7，p=1.12e-18；正确项唯一最长 11.5%（4008/34807），唯一最短 7.5%（2620/34807）；两轮重跑结果完全一致。脚本仅提示偏差，不改题。

## 只读复核报告（未改题库、未删题、未推送）
- 主库（v166 复核）：`D:/考公/题库复核-v166.txt`、`D:/考公/题库复核-v166-明细.json`；计分池 35774，answer_conflict 0。
- 题包 iso-bundle 1–5（本轮新增）：`D:/考公/题库复核-v167-iso题包.txt`、`D:/考公/题库复核-v167-iso题包-明细.json`。
  - 5 个分片按 App 逻辑拼接 → AES-GCM 解密 → raw inflate 还原到临时目录（`_work/iso_pack_plain.json`，不进仓库/不进 data 目录）；version 13，共 21221 题，计分池（pool=true 且解析非空）20183 题；pool=false 的 1038 道全部带 gate 质量门标记。
  - 计分池内重点：`[图]` 文本占位无真图 1196 道（全量 1377，判断/资料/数量为主）、解析未对应选项 31 道（全量；计分池 5）、OCR `(cid:xxxx)` 乱码 12 道（全量 19）、选项仅字母占位 1 道（全量 16）、页码残留 8、题干提图表无图 1、疑似多答案措辞 1（实为“锁定答案为A、B项两项”的缩小范围表述）、争议措辞 39、选项长度悬殊 178；answer_conflict 0；无空解析/短解析。
  - 偏差：计分池位置 A 20.1% / B 26.7% / C 28.3% / D 25.0%，chi2=304.8；数量模块 B 37.1% / D 16.2%（chi2=125.1）；正确项唯一最长 13.8%。题包 5 分片与主库跨集重复同题不同正确项 0 组。

## 边界与说明
- 本地无 Android SDK / Xcode，**未编译、未真机、未跑 UI 测试**；上述为静态检查 + Python 行为对照，不宣称已真机运行通过，待云 CI/真机与 Muse 复核。
- 解析“逐项讲错项”只在绑定后的解析里做整句匹配；解析里未点名该选项（或纯图选项）时只显示“你选了 X，正确项是 Y”，不编造理由。
- 偏差脚本只输出统计与告警，不改题、不改答案、不改计分池；题包明文仅落 `_work/` 临时目录，未写入 `kaogong-100/data`。
- 未新增倒计时/计时 UI；未改同步、题库加载/计分池、教学与带练流程；未改版本号。
