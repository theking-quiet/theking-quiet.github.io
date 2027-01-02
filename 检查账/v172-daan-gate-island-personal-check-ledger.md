# v172-daan-gate-island-personal 检查账

**分支**: feat/v172-daan-gate-island-personal（基于 main 609719a，APK #425）
**日期**: 2026-01-02
**范围**: daan（wookat/daan，MIT）题库教学整合 + 底栏浮岛焕新 + 我的页二级页化

## 一、内容清单

### 数据（只进隔离候选池，不进计分池）
| 文件 | 说明 |
|---|---|
| kaogong-100/data/daan-candidate-pool-v1.json | 候选池 14 题，pool_policy=candidate-only，pool:false candidate:true |
| kaogong-100/data/daan-methods-v1.json | 方法库 21 篇（花生十三体系教学 md 转写，139KB 级） |
| D:/考公/daan隔离清单-v1.txt | 隔离清单（0 条不合格，清单文件存在，计数与 counts 一致） |

### 脚本
| 文件 | 说明 |
|---|---|
| daan_import_gate.py | 门禁主脚本：G1 去重（语料 38946 分片+21221 题包全量题干）、G2 完整性、G3 答案双盲一致（7 正则独立提取）、G4 图公式齐全 |
| daan_methods_build.py | 21 份教学 md → 方法库 JSON（changshi 优先匹配修正） |
| check_daan_all.py | 机检总账：--data-only 19 断言 / --full 35 断言 |

### 双端代码
| 文件 | 变更 |
|---|---|
| android .../NativeActivity.kt | Screen.Quiz noStats 参数与计分守卫；Screen.MinePage(page) 路由三处（serialize/parse/compose）；MineSectionView/MineCandidateView/MineMethodsView；Store.daanCandidateQuestions()/daanMethodsDocs()（filesDir 缓存+httpGet）；候选入口 push(Screen.Quiz("__candidate__",...,noStats=true))；岛栏 Brush.horizontalGradient(#3ECF7E→#1FA55C) 绿渐变白字变宽 |
| ios .../NativeApp.swift | QuizView noStats；flushPending `if !noStats` 守卫；load() 候选分支；Question(id: 88000000+seq) Int 映射；daanCacheURL/daanFetchText/daanCandidateQuestions/daanMethodsDocs；我的页四卡 NavigationLink 直跳 + 设置大块(含 fileImporter)迁移至 MineSettingsDetailView；新增 MineCandidateDetailView/MineMethodsDetailView/MethodDocView/MineSettingsDetailView/MineAboutDetailView |
| ios .../KgBookshelfLayout.swift | KgFloatingIslandTabBar 焕新：白胶囊(.regularMaterial) 52 高、选中绿渐变白字横排 frac 0.296、未选灰图标灰字竖排 frac 0.176，五项图标全可见，暗色随 material |

## 二、机检结果（35 项 --full，连续 5 轮）

| 轮次 | 结果 | 日志 |
|---|---|---|
| 1-5 | **35/35 PASS ×5** | _work/v172_daan_round_1..5.log |

断言分组：池元信息/qid 形状与无碰撞/逐题复验 G1-G4/隔离清单计数/门禁确定性（重跑哈希一致）/MIT 归属/方法库 21 篇与模块归位/计分池 git 零改动/红线词/双端精确括号配平（忽略字符串、字符字面量、注释、三引号）/noStats 守卫/候选入口/池与方法文件引用/qid 映射（kt 字符串 id、iOS 88000000+seq）/方法 UI/候选 UI/我的页二级页（Screen.MinePage+五 DetailView）/浮岛绿渐变（kt Brush.horizontalGradient+3ECF7E；iOS kTabBarGreenTop+0.296/0.176+height:52）/归属 wookat/daan。

## 三、门禁过程要点

- daan 公开仓仅 14 题示例种子（questions_bank_demo.jsonl），14/14 过四项门禁、0 隔离；16.5 万题全量在私有仓 daan-data，未获取、未接入。
- 去重语料 = 分片 38946 + 题包 21221 全量题干 norm 后比对，零碰撞。
- 答案双盲：answer 字段 vs 解析正则独立提取，均存在且相等才过。
- 门禁重跑字节一致（确定性验证）。

## 四、修复记录

1. **iOS 配平误报澄清**：原字符计数把字符串内 `{` 计入，官方 v172 基线深度误判为 1。改用忽略字符串/注释/三引号的精确状态机后，官方基线 depth=0；真实问题唯一定位为 MineView 结构体缺一个收尾 `}`（删除四卡展开内容时多删了闭合 List 的括号，修饰符链挂错层、struct 无括号可闭）。修复：Section2 闭合行后补回 `}.listStyle(.insetGrouped)` List 闭合行，修饰链回归 List，7255/7256/7257 依次闭 NavigationStack/body/struct。
2. **check_daan_all.py 两处自指 bug**（blob 表达式、红线词扫到脚本自身）已在 data-only 阶段修复。
3. **kt 候选分支锚点缩进**：16 空格（非 20），grep 确认后修正。
4. **balance 断言补充字符字面量**：Kotlin `'{'} 单引号字符干扰计数，补 in_chr 分支后 35/35。

## 五、边界与红线

- 未编译、未真机：无 Android SDK/Xcode 环境，全部静态机检（精确括号配平 + token 断言 + 数据断言）。
- 计分池零改动：`git status --porcelain kaogong-100/data` 无已跟踪文件修改（仅新增 daan-*.json 两个候选/方法文件）。
- 候选题不计入统计：双端 noStats 守卫（kt `if (!noStats)` 包住 store.record/tagErr；sw `if !noStats` 包住 applyPendingAnswers）。
- 归属：pool JSON attribution + 双端「答岸 wookat/daan (MIT)」入口标注。
- 红线词（倒计时/Timer(/startTiming）不出现于候选池与门禁脚本。
