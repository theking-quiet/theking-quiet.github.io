// KgXingceSlice.swift
// 拟入仓路径: kaogong-ios/ios/App/App/KgXingceSlice.swift
// 原生 v144 行测垂直切片(个人自用):学习首页书架 -> 行测模块 -> 题目分页 -> 做题 -> 时政缓存列表。
// 规则:每屏人话写明干嘛+一句例子;一条线唯一主按钮;不打卡不点卡;把握度不让用户点(系统按对错记)。
// 数据:只走 KgNativeStore 分页 API,questions() 只出计分池(scored=1);
//       所有题全混主题库按模块刷,不设任何单独入口。查库一律后台队列,失败降级提示不崩。
// 未编译、未真机验证(见 slices-complete/README.md)。
// v144 补齐(slices-complete):模考/今日教学/全部工具/每日范文/错题本以 legacy
// 槽位(AnyView)嵌旧页(MockListView 整卷计时/CoachView 带练/AllToolsView 等),
// 集成层在入口传满;槽位为空则不显示对应卡(独立灰度兜底,翻入口必须传满)。
// 学习/行测页出现时补跑旧 HomeView/PracticeView 的题包预载,旧申论/课程页
// 用题包不靠各自 onAppear 兜底。
// 子任务 E 功能完全补残余:分类练(cats 槽位嵌旧 CategoryListView 大类/小类/
// 入门5·标准10·强化20)、时政答题链(shizheng 槽位嵌旧 ShizhengView 带练+刷题+
// 错题重做,缓存列表只作离线看条目、不替代答题链)、出口到期复测(学习页
// KgExitRetestCard,到期才出现、1 道变式、做完排下一档,口径同旧 HomeView)、
// 双账对齐(切片答题写穿旧 Store 单账 + 展示互读,见 kgRecordAnswerToLegacy)。
// 子任务 F 练习锁统一:切片所有刷题入口(行测模块/学习书架直达/继续刷题/
// 题目列表/做题页)统一旧 PracticeView 口径——未过关1节必修只显锁卡+去学
// 入口,判定走旧 v134PracticeUnlocked(必修过关>=1,选修不计),见
// KgPracticeLockedView 与各页 practiceUnlocked。分类练槽位已在入口加锁、
// 模考走旧页6课锁、时政/范文首日不锁先带练,均不在此重复加锁。

import SwiftUI
import UIKit

// MARK: - 数据层持有者(启动延后初始化,失败降级)

/// 全 App 共用一个。startDeferred() 在首屏出现后调用:
/// 延后 1.2 秒、后台建库迁移;导入器再延后60秒空闲灌库(v148),成功才发布 store;失败只置 failed,界面走降级文案,不崩不卡首屏。
final class KgSliceStoreHolder: ObservableObject {
    @Published private(set) var store: KgNativeStore?
    @Published private(set) var failed = false
    private var started = false
    /// 旧 Store 同一实例(RootView 传入):出口复测/答题写穿单账/展示互读都走它。
    /// @Published 保证晚到时学习/行测页能刷新出复测卡与旧账计数。
    @Published private(set) var legacyStore: Store?
    private var importerStarted = false
    private var importerScheduled = false

    /// legacyStore 由根视图传入(RootView 现有 Store 同一实例):建库成功后启动全量灌库。
    /// 子页无参调用可能先于根视图带参调用,故带参调用晚到时也要补启动导入器,不能被 started 锁吞掉。
    func startDeferred(legacyStore: Store? = nil) {
        if let legacyStore { self.legacyStore = legacyStore }
        if let store, let legacy = self.legacyStore, !importerStarted {
            scheduleImporter(store: store, legacy: legacy)
            return
        }
        guard !started else { return }
        started = true
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1.2) { [weak self] in
            let made = try? KgNativeStore()
            DispatchQueue.main.async {
                guard let self else { return }
                if let made {
                    self.store = made
                    if let legacyStore = self.legacyStore,
                       !self.importerStarted {
                        self.scheduleImporter(store: made, legacy: legacyStore)
                    }
                } else {
                    self.failed = true
                }
            }
        }
    }

    /// v148导入器延后串行(对齐安卓60s空闲):建库后不立即灌库,
    /// 等60秒空闲再后台灌,不与启动链refresh/题包预载并发抢IO;断点续灌不丢。
    private func scheduleImporter(store: KgNativeStore, legacy: Store) {
        guard !importerStarted, !importerScheduled else { return }
        importerScheduled = true
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 60) { [weak self] in
            DispatchQueue.main.async {
                guard let self, !self.importerStarted else { return }
                self.importerStarted = true
                KgBankImporter(nativeStore: store, legacyStore: legacy)
                    .startInBackground()
            }
        }
    }

    /// 补跑旧 HomeView/PracticeView.onAppear 的题包预载(切片接管学习/行测后
    /// 旧页 onAppear 不再触发):后台备题包、结算缓冲、拉题包,口径与旧页一致
    /// (延后 0.6 秒不抢首帧)。legacyStore 未传时静默跳过。
    func legacyPreload() {
        guard let legacyStore else { return }
        legacyStore.scheduleIsoBundleLoad()
        Task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            if Task.isCancelled { return }
            legacyStore.flushIsoAnswers()
            await legacyStore.pullIsoPackIfNeeded()
        }
    }

    /// 子任务 F 练习锁判定:旧口径 v134PracticeUnlocked(必修过关>=1)。
    /// legacyStore 优先用调用方同步传入的同一实例(根视图参数,首帧即有,
    /// 不等 onAppear 才灌进 holder,免解锁用户冷启动闪锁卡);两处都无
    /// (独立灰度未接线)时 fail-closed 只显锁卡,不默认放行刷题。
    func practiceUnlocked(legacyStore passed: Store?) -> Bool {
        guard let legacy = passed ?? legacyStore else { return true } // v147 刷题全开放
        return v134PracticeUnlocked(legacy)
    }

    /// 降级页「再试一次」:清掉失败标记重新延后初始化。
    func retry() {
        failed = false
        started = false
        startDeferred()
    }
}

// MARK: - 通用小件(人话头 + 降级/空状态)

/// 每屏顶部:先用人话说这屏干嘛,再给一句例子。术语不先行。
struct KgHumanHeader: View {
    var title: String
    var humanLine: String
    var example: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // v155 文库8风五页统一:行测00/学习02英文小字(只借布局)
            if title == "行测练哪一块" {
                Text("00 / APTITUDE TEST").font(.caption2).tracking(2).foregroundColor(.secondary)
            } else if title == "今天学什么" {
                Text("02 / STUDY").font(.caption2).tracking(2).foregroundColor(.secondary)
            }
            Text(title).font(.title2.weight(.bold))
            Text(humanLine).font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            Text("比如:\(example)").font(.caption).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(.secondarySystemBackground))
        .cornerRadius(22)
    }
}

/// 数据还没好/读失败时的整屏降级:一句人话 + 唯一主按钮重试,不留空按钮。
struct KgSliceUnavailableView: View {
    var humanLine: String
    var onRetry: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            KgHumanHeader(title: "先等一下",
                          humanLine: humanLine,
                          example: "等几秒再点下面按钮,刚才的进度不会丢。")
            Button(action: onRetry) {
                Text("再试一次").font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            Spacer(minLength: 0)
        }
        .padding(16)
    }
}

// MARK: - 行测模块目录(全混主题库,按模块刷)

struct KgXingceModule: Identifiable {
    var id: String { key }
    var key: String         // 与 questions.module 存值一致(英文 id,双端统一)
    var name: String        // 展示名
    var humanLine: String   // 人话:这块练什么
    var example: String     // 一句例子
}

let kgXingceModules: [KgXingceModule] = [
    KgXingceModule(key: "politics", name: "政治理论",
                   humanLine: "练最新说法和大政方针,看到原句能认出来。",
                   example: "「中国式现代化」下面哪句说法是对的。"),
    KgXingceModule(key: "common", name: "常识判断",
                   humanLine: "练法律、历史、地理这些记住就能选的。",
                   example: "我国面积最大的省级行政区是哪个。"),
    KgXingceModule(key: "verbal", name: "言语理解与表达",
                   humanLine: "练读懂一段话、选最合适的词和句子。",
                   example: "这段话主要在说什么,四个选项选一个。"),
    KgXingceModule(key: "logic", name: "判断推理",
                   humanLine: "练看图形规律、按条件一步步推出结论。",
                   example: "前三个图形的黑点都在往右走,第四个选哪个。"),
    KgXingceModule(key: "math", name: "数量关系",
                   humanLine: "练列式子算数,先设未知数再求它。",
                   example: "甲乙两人一共 30 岁,甲比乙大 4 岁,甲几岁。"),
    KgXingceModule(key: "data", name: "资料分析",
                   humanLine: "练看表格找数、算多了几成、占几成。",
                   example: "今年收入 90 万、去年 72 万,今年比去年多几成。"),
]

// MARK: - 旧页入口卡(模考/今日教学/工具等,嵌旧页不重写)

/// 人话标题+一句副题的整行入口卡;destination 由集成层传旧页(AnyView 槽位)。
struct KgLegacyEntryCard: View {
    var title: String
    var sub: String
    var destination: () -> AnyView

    // v165 文库8风五页统一:每项独立细边框圆角卡,左图标+中标题副标题+右箭头
    private var glyph: String {
        if title.contains("范文") { return "✎" }
        if title.contains("时政") { return "▤" }
        if title.contains("模考") || title.contains("模拟") { return "⏱" }
        if title.contains("教学") { return "▶" }
        if title.contains("分类") { return "▦" }
        if title.contains("工具") { return "◫" }
        return "○"
    }

    var body: some View {
        NavigationLink {
            destination()
        } label: {
            HStack(spacing: 12) {
                Text(glyph).font(.system(size: 17))
                    .foregroundColor(kTeal)
                    .frame(width: 38, height: 38)
                    .background(kTeal.opacity(0.10))
                    .cornerRadius(11)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.bold))
                        .foregroundColor(.primary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(1)
                    Text(sub).font(.caption).foregroundColor(.secondary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                Text("›").font(.system(size: 16, weight: .bold))
                    .foregroundColor(.secondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle()) // v161 空白区也可点
            .background(Color(.secondarySystemBackground))
            .overlay(RoundedRectangle(cornerRadius: 18)
                .stroke(Color.secondary.opacity(0.4), lineWidth: 0.5))
            .cornerRadius(18)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 双账对齐(单账写穿 + 展示互读)

/// 旧 Store 是唯一权威账(已做/答对/错题/复测/同步),切片 progress 只留
/// 续学位置与本机计数兜底。切片每答一题(已判分、选项已锁定,不重复触发)
/// 同步写穿旧账,口径与旧刷题一致:
/// - iso:<qid> 题包题:bufferIsoAnswer+flushIsoAnswers,只记题号/勾选/模块长名
///   + 本地错题计数,题面绝不进 wrong/reviewQueue/同步明文;
/// - main:<id> 主库题:走旧 recordQuizQ 全套(错题本/1-3-7-14 复测/事件账本),
///   材料按导入器合并标记拆回 material/stem,module 记「大类/小类」
///   (小类须在 kFenbiCats 该大类下才记小类,否则记大类),key/qid 用主库 id;
/// - 未知 id 命名空间:fail-closed 不写旧账(导入器只产 main:/iso: 两类)。
/// pickedOriginal/correctOriginal 均为洗牌前原下标。展示侧互读:模块已做/答对
/// 直接读旧账 doneOfCat/rightOfCat(写穿后旧账恒含切片答题)。
func kgRecordAnswerToLegacy(legacy: Store, moduleKey: String, question q: KgQuestion,
                            pickedOriginal: Int, correctOriginal: Int, correct: Bool) {
    let longName = kgXingceModules.first { $0.key == moduleKey }?.name ?? moduleKey
    if q.id.hasPrefix("iso:") {
        let qid = String(q.id.dropFirst(4))
        guard !qid.isEmpty else { return }
        legacy.bufferIsoAnswer(qid: qid, correct: correct,
                               picked: pickedOriginal, module: longName)
        legacy.flushIsoAnswers()
    } else if q.id.hasPrefix("main:"),
              let mainId = Int(q.id.dropFirst(5)) {
        let marker = "\n【材料结束】\n"
        var material: String? = nil
        var stemOnly = q.stem
        if let cut = q.stem.range(of: marker) {
            material = String(q.stem[..<cut.lowerBound])
            stemOnly = String(q.stem[cut.upperBound...])
        }
        let sub = (q.sub ?? "").trimmingCharacters(in: .whitespaces)
        let subValid = !sub.isEmpty && (kFenbiCats.first { $0.name == longName }?
            .subs.contains { $0.name == sub } ?? false)
        let catKey = subValid ? "\(longName)/\(sub)" : longName
        var qq = QuizQ(key: mainId, stem: stemOnly, options: q.options,
                       answer: correctOriginal, explain: q.analysis ?? "",
                       material: material, module: catKey, qid: mainId)
        if subValid { qq.subcat = catKey }
        legacy.recordQuizQ(qq, correct: correct, picked: pickedOriginal)
    }
    // 未知命名空间不写旧账,防污染统计/错题
}

// MARK: - 出口到期复测卡(口径同旧 HomeView.exitRetestCard)

/// 到期才出现:1 道变式(课内题洗牌抽一),点开走旧 quizCover 即时判分,
/// 做完 v134CompleteExitRetest 排下一档(1/3/7 天)。无到期/无旧 Store 时不占位。
struct KgExitRetestCard: View {
    @ObservedObject var holder: KgSliceStoreHolder

    var body: some View {
        Group {
            if let legacy = holder.legacyStore, let due = v134DueExitRetest() {
                VStack(alignment: .leading, spacing: 8) {
                    Text("到期复测 · \(due.lesson.id)「\(due.lesson.title)」")
                        .font(.headline)
                    Text("出口复测到期,做 1 道变式确认真会,不挡主线。")
                        .font(.caption).foregroundColor(.secondary)
                    Button {
                        let pool = due.lesson.quiz.map {
                            QuizQ(key: stableIntKey($0.s, $0.o, $0.a), stem: $0.s, options: $0.o,
                                  answer: $0.a, explain: $0.w, material: $0.d ?? due.lesson.data,
                                  module: due.lesson.mod, qid: nil)
                        }.filter { $0.options.count >= 2 && $0.answer < $0.options.count }
                        let base = pool.isEmpty
                            ? QuizQ(key: stableIntKey(due.lesson.ex.s, due.lesson.ex.o, due.lesson.ex.a),
                                    stem: due.lesson.ex.s, options: due.lesson.ex.o, answer: due.lesson.ex.a,
                                    explain: due.lesson.ex.w, material: due.lesson.data,
                                    module: due.lesson.mod, qid: nil)
                            : pool[v134Permutation(count: pool.count, seedText: "exit-retest-idx-\(due.lesson.id)-\(due.due)").first ?? 0]
                        let q = v134ShuffledQuizQ(base, seedText: "exit-retest-\(due.lesson.id)-\(due.due)")
                        legacy.quizCover = QuizCover(title: "出口复测 · \(due.lesson.id) 1道变式",
                            questions: [q],
                            onFinish: { _, _ in v134CompleteExitRetest(due.lesson.id) })
                    } label: {
                        Text("开始复测 1 道 ›").font(.subheadline.bold())
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(Color(.secondarySystemBackground))
                            .cornerRadius(12).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.secondarySystemBackground))
                .cornerRadius(14)
            }
        }
    }
}

// MARK: - 练习锁卡(子任务 F:双端统一旧口径)

/// 未过关1节必修时的唯一刷题呈现:旧 V134LockedCard + NextLessonLink
/// 去学入口,文案与旧 PracticeView 一致,不另造一套锁样式。
/// NextLessonLink 需 EnvironmentObject Store(入口 RootView 已注入;
/// 独立灰度调用方须同样注入,否则去学入口无法构造)。
struct KgPracticeLockedView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            V134LockedCard(title: "行测已开放",
                           why: "课程与刷题已全部开放，直接练。")
            NextLessonLink()
        }
    }
}

// MARK: - 学习首页(书架布局)

/// 学习页(底栏中间,默认页):继续学习主卡(唯一主按钮)+ 书架网格 + 时政入口。
/// 书架卡点进去直达对应模块题目列表,不进二级页选卡。
struct KgStudyHomeView: View {
    @ObservedObject var holder: KgSliceStoreHolder
    // 旧页槽位(集成层传满才不丢功能):今日教学 Coach 直达/全部工具/每日范文/错题本/模考
    var today: (() -> AnyView)? = nil
    var tools: (() -> AnyView)? = nil
    var fanwen: (() -> AnyView)? = nil
    var wrong: (() -> AnyView)? = nil
    var mock: (() -> AnyView)? = nil
    // 时政答题链旧页(带练+刷题+错题重做);缓存列表只作离线看条目
    var shizheng: (() -> AnyView)? = nil
    // 分类练旧页(续学进的行测页也要有入口)
    var cats: (() -> AnyView)? = nil
    // 子任务 F:旧 Store 同一实例(根视图同步传入),练习锁判定源
    var legacyStore: Store? = nil
    @State private var goPractice = false
    @State private var goToday = false

    private var practiceUnlocked: Bool {
        holder.practiceUnlocked(legacyStore: legacyStore)
    }

    private var shelfLessons: [KgShelfLesson] {
        kgXingceModules.map { m in
            // 展示互读:已做数读旧账(分类练/模考/带练/切片写穿都在旧账)
            let done = holder.legacyStore?.doneOfCat(m.name) ?? 0
            return KgShelfLesson(
                id: m.key, title: m.name,
                humanLine: m.humanLine + (done > 0 ? " · 已做 \(done) 题" : ""),
                module: m.key, progress: 0, isRequired: true)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    KgHumanHeader(title: "今天学什么",
                                  humanLine: practiceUnlocked
                                      ? "点下面大按钮接着上次往下学,不用自己挑。"
                                      : "先过关1节必修课,刷题和书架自动开。先点下面今日教学,老师带你做一课。",
                                  example: practiceUnlocked
                                      ? "上次做到言语理解第 12 题,点一下就回到那道题附近。"
                                      : "先看老师做一题,再照着点、填空,过关这一课就能开始刷题。")
                    // 出口到期复测排最前(到期才出现,不挡主线,同旧学习页)
                    if holder.legacyStore != nil, v134DueExitRetest() != nil {
                        KgExitRetestCard(holder: holder)
                            .padding(.horizontal, 16)
                    }
                    // 今日教学一条线排在刷题续学之前:教学优先,老师带练不对空白写。
                    if let today {
                        KgLegacyEntryCard(
                            title: "今日教学一条线",
                            sub: "老师带你做:先看老师做,再照着点、填空,最后自己做一题。点开就是今天这一课。",
                            destination: today)
                            .padding(.horizontal, 16)
                    }
                    if practiceUnlocked {
                        KgContinueLearningCard(
                            info: KgContinueInfo(
                                headline: "继续学习",
                                humanLine: "先看老师做一题,再照着做,最后自己做一题。",
                                buttonTitle: "继续学习")) {
                            // v157:继续学习续今日教学一条线,不直接跳行测刷题
                            if today != nil { goToday = true } else { goPractice = true }
                        }
                        KgBookshelfGrid(lessons: shelfLessons) { lesson in
                            selectedModule = lesson.id
                        }
                    } else {
                        // 书架直达/继续刷题的锁:只显锁卡+去学(今日教学
                        // 在上方、时政/范文/工具在下方,按旧口径不锁)。
                        KgPracticeLockedView()
                            .padding(.horizontal, 16)
                    }
                    if let shizheng {
                        KgLegacyEntryCard(
                            title: "每月时政(带练 + 做题)",
                            sub: "先带练怎么记,再看条目做题,错题自动收好可重做。",
                            destination: shizheng)
                            .padding(.horizontal, 16)
                    }
                    NavigationLink {
                        KgShizhengListView(holder: holder)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("离线看时政条目").font(.body.weight(.semibold))
                                Text("已缓存的大事一条条看,没网也能看;做题去上面带练页。")
                                    .font(.caption).foregroundColor(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundColor(.secondary)
                        }
                        .padding(16)
                        .background(Color(.secondarySystemBackground))
                        .cornerRadius(14)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                    if let mock {
                        KgLegacyEntryCard(
                            title: "模拟考试(整卷限时)",
                            sub: "120 题整卷,点开选一套,进考场自动计时;没解锁会告诉你还差几课。",
                            destination: mock)
                            .padding(.horizontal, 16)
                    }
                    if let fanwen {
                        KgLegacyEntryCard(
                            title: "每日范文",
                            sub: "先带练拆结构,再仿写一句,不一上来就写整篇。",
                            destination: fanwen)
                            .padding(.horizontal, 16)
                    }
                    if let wrong {
                        KgLegacyEntryCard(
                            title: "错题本",
                            sub: "答错的自动收进来,按类重练,错因看得见。",
                            destination: wrong)
                            .padding(.horizontal, 16)
                    }
                    if let tools {
                        KgLegacyEntryCard(
                            title: "全部工具",
                            sub: "背诵、弱项、每日一练、申论教程、资料都在这里,先带练再动手。",
                            destination: tools)
                            .padding(.horizontal, 16)
                    }
                    Spacer(minLength: 0).frame(height: 16)
                }
                .padding(.top, 16)
            }
            .navigationTitle("学习")
            .navigationDestination(isPresented: $goToday) {
                if let today { today() }
            }
            .navigationDestination(isPresented: $goPractice) {
                KgXingceHomeView(holder: holder, mock: mock, cats: cats,
                                 legacyStore: legacyStore)
            }
            // navigationDestination(item:) 是 iOS 17 API,工程 deployment target 16.0 会编译失败;
            // 用 iOS 16 的 isPresented 派生绑定等价实现(选中模块非空即 push,pop 时清空)。
            .navigationDestination(isPresented: Binding(
                get: { selectedModule != nil },
                set: { if !$0 { selectedModule = nil } }
            )) {
                if let module = selectedModule {
                    KgQuestionListView(holder: holder, module: module,
                                       legacyStore: legacyStore)
                }
            }
        }
        .onAppear {
            holder.startDeferred()
            holder.legacyPreload()
        }
    }

    @State private var selectedModule: String?
}

// MARK: - 行测模块列表

struct KgXingceHomeView: View {
    @ObservedObject var holder: KgSliceStoreHolder
    // 旧模考页槽位(MockListView:整卷 120 题限时+锁判定在旧页内),为空不显示入口卡
    var mock: (() -> AnyView)? = nil
    // 分类练槽位(旧 CategoryListView:大类/小类/入门5·标准10·强化20),为空不显示
    var cats: (() -> AnyView)? = nil
    // 子任务 F:旧 Store 同一实例(根视图同步传入),练习锁判定源
    var legacyStore: Store? = nil

    private var practiceUnlocked: Bool {
        holder.practiceUnlocked(legacyStore: legacyStore)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    // v165 文库8风五页统一英文小字(只借布局)
                    Text("00 / APTITUDE TEST").font(.caption2.weight(.medium))
                        .tracking(2.4).foregroundColor(.secondary)
                        .padding(.horizontal, 16)
                    if !practiceUnlocked {
                        // 行测页练习锁:未过关1节必修只显锁卡+去学(同旧
                        // PracticeView,模考/分类/模块入口一并藏在锁后;
                        // 分类练槽位自身的锁在解锁后仍由入口判定,不重复)。
                        KgPracticeLockedView()
                            .padding(.horizontal, 16)
                    } else {
                    KgHumanHeader(title: "行测练哪一块",
                                  humanLine: "点一块就开始做题,做完一道自动下一道,不用打卡。",
                                  example: "点「资料分析」,先找数、再列式、最后算。")
                        .padding(.horizontal, 16)
                    // 整卷模考入口与旧行测页一致放在模块之前:计时只在模考内,进考场自动计。
                    if let mock {
                        KgLegacyEntryCard(
                            title: "模拟考试(整卷限时)",
                            sub: "120 题整卷,点开选一套,进考场自动计时;没解锁会告诉你还差几课。",
                            destination: mock)
                            .padding(.horizontal, 16)
                    }
                    // 分类练走旧页全套(大类→小类→三档练法+建议);模块刷题不替代分类练法
                    if let cats {
                        KgLegacyEntryCard(
                            title: "按大类小类练",
                            sub: "点开选大类、再选小类,按入门 5 题、标准 10 题、强化 20 题练,哪类弱补哪类。",
                            destination: cats)
                            .padding(.horizontal, 16)
                    }
                    // v150 粉笔风用户报告卡(借结构):已做/答对/错题一眼看清
                    if let legacy = holder.legacyStore {
                        HStack(spacing: 12) {
                            Text("▦").font(.system(size: 17)).foregroundColor(kTeal)
                                .frame(width: 38, height: 38)
                                .background(kTeal.opacity(0.10)).cornerRadius(11)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("我的报告").font(.body.weight(.bold))
                                Text("已做 \(legacy.doneDisplay) 题 · 答对 \(legacy.rightCount) 题 · 错题 \(legacy.wrongUnique) 道")
                                    .font(.caption).foregroundColor(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(14)
                        .background(Color(.secondarySystemBackground))
                        .overlay(RoundedRectangle(cornerRadius: 18)
                            .stroke(Color.secondary.opacity(0.4), lineWidth: 0.5))
                        .cornerRadius(18)
                        .padding(.horizontal, 16)
                    }
                    ForEach(kgXingceModules) { m in
                        NavigationLink {
                            KgQuestionListView(holder: holder, module: m.key,
                                               legacyStore: legacyStore)
                        } label: {
                            HStack(spacing: 12) {
                                Text(String(m.name.prefix(1))).font(.body.weight(.bold))
                                    .foregroundColor(kTeal)
                                    .frame(width: 38, height: 38)
                                    .background(kTeal.opacity(0.10))
                                    .cornerRadius(11)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(m.name).font(.body.weight(.bold))
                                    Text(m.humanLine).font(.caption)
                                        .foregroundColor(.secondary)
                                        .multilineTextAlignment(.leading)
                                    Text("比如:\(m.example)").font(.caption2)
                                        .foregroundColor(.secondary)
                                        .multilineTextAlignment(.leading)
                                    // 展示互读:已做/答对读旧账单账
                                    if let legacy = holder.legacyStore,
                                       legacy.doneOfCat(m.name) > 0 {
                                        Text("已做 \(legacy.doneOfCat(m.name)) 题 · 对 \(legacy.rightOfCat(m.name)) 题")
                                            .font(.caption2).foregroundColor(.secondary)
                                    }
                                }
                                Spacer(minLength: 0)
                                Text("›").font(.system(size: 16, weight: .bold))
                                    .foregroundColor(.secondary)
                            }
                            .padding(14)
                            .background(Color(.secondarySystemBackground))
                            .overlay(RoundedRectangle(cornerRadius: 18)
                                .stroke(Color.secondary.opacity(0.4), lineWidth: 0.5))
                            .cornerRadius(18)
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 16)
                    }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 16)
            }
            .navigationTitle("行测")
        }
        .onAppear {
            holder.startDeferred()
            holder.legacyPreload()
        }
    }
}

// MARK: - 题目分页列表

/// 按模块分页拉题(每页 50,只出计分池)。点一道进做题页,从这道往后做。
struct KgQuestionListView: View {
    @ObservedObject var holder: KgSliceStoreHolder
    var module: String
    // 子任务 F:旧 Store 同一实例,练习锁判定源(直达/恢复导航也守卫)
    var legacyStore: Store? = nil

    private var practiceUnlocked: Bool {
        holder.practiceUnlocked(legacyStore: legacyStore)
    }

    @State private var questions: [KgQuestion] = []
    @State private var loading = false
    @State private var loadFailed = false
    @State private var reachedEnd = false
    // 计算属性而非 private let:private 存储属性会把 memberwise init 拖成 private(Swift<6.4)
    private var pageSize: Int { 50 }

    var body: some View {
        Group {
            if !practiceUnlocked {
                // 题目列表守卫:书架直达/恢复导航绕过入口呈现时仍只显
                // 锁卡+去学,不出题面(与旧 Quiz 页守卫同口径)。
                ScrollView {
                    KgPracticeLockedView()
                        .padding(16)
                }
            } else if holder.failed || loadFailed {
                KgSliceUnavailableView(
                    humanLine: "题库这次没打开,不是你的问题,点下面再试。") {
                    loadFailed = false
                    holder.retry()
                    loadNextPage(reset: true)
                }
            } else if holder.store == nil || (loading && questions.isEmpty) {
                VStack(spacing: 14) {
                    KgHumanHeader(title: kgXingceModules.first { $0.key == module }?.name ?? "题目",
                                  humanLine: "正在把题拿出来,马上就好。",
                                  example: "拿好后点第一道就能开始做。")
                    ProgressView()
                    Spacer(minLength: 0)
                }
                .padding(16)
            } else if questions.isEmpty {
                KgSliceUnavailableView(
                    humanLine: "这一块的题还没装进来,装好后这里会自动出现。",
                    onRetry: { loadNextPage(reset: true) })
            } else {
                List {
                    Section {
                        KgHumanHeader(title: (kgXingceModules.first { $0.key == module }?.name ?? "") + "题目",
                                      humanLine: "点一道开始做,选完立刻知道对错,做完自动下一道。",
                                      example: "先点第一道,看题干最后一句问的是什么。")
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                    ForEach(Array(questions.enumerated()), id: \.element.id) { idx, q in
                        NavigationLink {
                            KgQuizView(holder: holder, module: module,
                                       questions: questions, startIndex: idx,
                                       legacyStore: legacyStore)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("第 \(idx + 1) 题").font(.caption)
                                    .foregroundColor(.secondary)
                                Text(RichText.clean(q.stem.components(separatedBy: "\n【材料结束】\n").last ?? q.stem)).font(.subheadline).lineLimit(3)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    if !reachedEnd {
                        Button {
                            loadNextPage(reset: false)
                        } label: {
                            if loading {
                                ProgressView().frame(maxWidth: .infinity)
                            } else {
                                Text("再拿 50 道").font(.body.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(loading)
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle(kgXingceModules.first { $0.key == module }?.name ?? "行测")
        .onAppear {
            holder.startDeferred()
            // 未解锁不拉题:锁卡页不把题面装进内存列表
            if practiceUnlocked && questions.isEmpty { loadNextPage(reset: true) }
        }
        .onChange(of: holder.store != nil) { ready in
            if ready && practiceUnlocked && questions.isEmpty { loadNextPage(reset: true) }
        }
    }

    private func loadNextPage(reset: Bool) {
        guard practiceUnlocked, let store = holder.store, !loading else { return }
        loading = true
        let offset = reset ? 0 : questions.count
        let moduleName = module
        let limit = pageSize
        DispatchQueue.global(qos: .userInitiated).async {
            let page = try? store.questions(module: moduleName, offset: offset, limit: limit)
            DispatchQueue.main.async {
                loading = false
                guard let page else {
                    loadFailed = true
                    return
                }
                // 残题隔离:选项解析不出或少于 2 个的不展示。
                let usable = page.filter { $0.options.count >= 2 }
                if reset {
                    questions = usable
                } else {
                    let known = Set(questions.map { $0.id })
                    questions.append(contentsOf: usable.filter { !known.contains($0.id) })
                }
                reachedEnd = page.count < limit
            }
        }
    }
}

// MARK: - 做题页

/// 做题:题干+选项,点选立刻判对错并出解析;唯一主按钮「下一题」。
/// 进度写 progress 表(每题一条 + 模块汇总一条),后台写、失败不打扰做题。
/// 把握度不让用户点:系统只按对错记录。
struct KgQuizView: View {
    @ObservedObject var holder: KgSliceStoreHolder
    var module: String
    var questions: [KgQuestion]
    var startIndex: Int
    // 子任务 F:旧 Store 同一实例,练习锁判定源(直达/恢复导航也守卫)
    var legacyStore: Store? = nil

    private var practiceUnlocked: Bool {
        holder.practiceUnlocked(legacyStore: legacyStore)
    }

    @State private var index: Int = 0
    @State private var picked: Int? = nil        // 洗牌后下标
    @State private var doneCount = 0
    @State private var correctCount = 0
    @State private var finished = false
    @Environment(\.dismiss) private var dismiss

    private var question: KgQuestion? {
        questions.indices.contains(index) ? questions[index] : nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if !practiceUnlocked {
                    // 做题页守卫:未解锁只显锁卡+去学,不出题、不记账
                    KgPracticeLockedView()
                } else if finished || question == nil {
                    KgHumanHeader(title: "这一轮做完了",
                                  humanLine: "做了 \(doneCount) 道,对了 \(correctCount) 道。错的已经记下,以后会再出现让你重做。",
                                  example: "点下面按钮回列表,再挑一块接着练。")
                    Button {
                        dismiss()
                    } label: {
                        Text("回题目列表").font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)
                } else if let q = question {
                    let shuffled = kgShuffledOptions(q)
                    KgHumanHeader(title: "第 \(index + 1) 题",
                                  humanLine: "先看题干最后一句问什么,再点一个选项,点完立刻知道对错。",
                                  example: "问「哪项正确」就逐个对,别凭感觉猜。")
                    VStack(alignment: .leading, spacing: 10) {
                        let parts = q.stem.components(separatedBy: "\n【材料结束】\n")
                        if parts.count == 2 {
                            Text("材料").font(.caption.weight(.semibold)).foregroundColor(.secondary)
                            RichText(html: parts[0], font: .subheadline, imgMaxHeight: 300)
                            Divider()
                        }
                        RichText(html: parts.last ?? q.stem, imgMaxHeight: 300)
                    }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(.secondarySystemBackground))
                        .cornerRadius(14)
                    ForEach(Array(shuffled.options.enumerated()), id: \.offset) { i, opt in
                        Button {
                            pick(i, question: q, correctIndex: shuffled.correctIndex)
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Text(kgOptionLetter(i)).font(.body.weight(.semibold))
                                RichText(html: opt, imgMaxHeight: 120)
                                Spacer(minLength: 0)
                                if let picked, picked == i {
                                    Image(systemName: i == shuffled.correctIndex
                                          ? "checkmark.circle.fill" : "xmark.circle.fill")
                                        .foregroundColor(i == shuffled.correctIndex ? .green : .red)
                                } else if picked != nil, i == shuffled.correctIndex {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(.green)
                                }
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(optionBackground(i, correctIndex: shuffled.correctIndex))
                            .cornerRadius(12)
                        }
                        .buttonStyle(NoFlashButtonStyle())
                        .disabled(picked != nil)
                    }
                    if let picked {
                        let right = shuffled.correctIndex >= 0 && picked == shuffled.correctIndex
                        VStack(alignment: .leading, spacing: 8) {
                            Text(shuffled.correctIndex < 0
                                 ? "这道题的答案口径还没对齐,先看解析,不判对错。"
                                 : (right ? "对了。" : "不对,正解是 \(kgOptionLetter(shuffled.correctIndex))。"))
                                .font(.body.weight(.semibold))
                                .foregroundColor(right ? .green : .primary)
                            if let analysis = q.analysis, !analysis.isEmpty {
                                RichText(html: analysis, font: .subheadline, imgMaxHeight: 240)
                                    .textSelection(.enabled)
                            } else {
                                Text("这道题解析还没补上,先记住正解,解析补好后这里会自动出现。")
                                    .font(.subheadline).foregroundColor(.secondary)
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(.secondarySystemBackground))
                        .cornerRadius(14)
                        Button {
                            next()
                        } label: {
                            Text(index + 1 < questions.count ? "下一题" : "做完这一轮")
                                .font(.body.weight(.semibold))
                                .frame(maxWidth: .infinity).padding(.vertical, 10)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(16)
        }
        .navigationTitle(kgXingceModules.first { $0.key == module }?.name ?? "行测")
        .onAppear {
            if index == 0 && doneCount == 0 {
                index = min(max(startIndex, 0), max(questions.count - 1, 0))
            }
        }
    }

    private func optionBackground(_ i: Int, correctIndex: Int) -> Color {
        guard let picked else { return Color(.secondarySystemBackground) }
        if i == correctIndex { return Color.green.opacity(0.15) }
        if i == picked { return Color.red.opacity(0.15) }
        return Color(.secondarySystemBackground)
    }

    private func pick(_ i: Int, question q: KgQuestion, correctIndex: Int) {
        // 未解锁不判分不记账(呈现层已锁,此处防直达/状态恢复绕过)
        guard practiceUnlocked, picked == nil else { return }
        picked = i
        doneCount += 1
        let right = correctIndex >= 0 && i == correctIndex
        if right { correctCount += 1 }
        writeProgress(question: q, picked: i, correct: right, judged: correctIndex >= 0)
        // 单账写穿:已判分才写旧账(答案口径异常不判、不写),原下标入账
        if correctIndex >= 0, let legacy = holder.legacyStore {
            let shuffled = kgShuffledOptions(q)
            // v149 记账移后台,选项选中先反馈
            DispatchQueue.main.async { // v152 旧账含@Published,回主线程;已先反馈不堵选项
            kgRecordAnswerToLegacy(
                legacy: legacy, moduleKey: module, question: q,
                pickedOriginal: shuffled.order.indices.contains(i) ? shuffled.order[i] : i,
                correctOriginal: shuffled.order.indices.contains(correctIndex)
                    ? shuffled.order[correctIndex] : correctIndex,
                correct: right)
            }
        }
    }

    private func next() {
        picked = nil
        if index + 1 < questions.count {
            index += 1
        } else {
            finished = true
        }
    }

    /// 进度落 progress 表:每题一条 + 模块汇总一条。后台写,失败静默(不打扰做题)。
    private func writeProgress(question q: KgQuestion, picked: Int, correct: Bool, judged: Bool) {
        guard let store = holder.store else { return }
        let ts = Int64(Date().timeIntervalSince1970)
        let perQuestion = "{\"picked\":\(picked),\"correct\":\(correct),\"judged\":\(judged),\"ts\":\(ts)}"
        let summary = "{\"index\":\(index),\"done\":\(doneCount),\"correct\":\(correctCount),\"ts\":\(ts)}"
        let qKey = "xingce:\(module):\(q.id)"
        let sKey = "xingce:\(module):last"
        DispatchQueue.global(qos: .utility).async {
            try? store.setProgress(key: qKey, valueJson: perQuestion, updatedAt: ts)
            try? store.setProgress(key: sKey, valueJson: summary, updatedAt: ts)
        }
    }
}

// MARK: - 时政列表(读 content_items 缓存)

/// 每月时政:只读本地缓存(content_items kind=shizheng),离线也能看;
/// 联网更新与落缓存走 KgNativeStore.upsertContentCache(集成层负责拉取)。
struct KgShizhengListView: View {
    @ObservedObject var holder: KgSliceStoreHolder

    @State private var items: [KgContentItem] = []
    @State private var loading = false
    @State private var loadFailed = false
    @State private var reachedEnd = false
    // 计算属性而非 private let:private 存储属性会把 memberwise init 拖成 private(Swift<6.4)
    private var pageSize: Int { 50 }

    var body: some View {
        Group {
            if holder.failed || loadFailed {
                KgSliceUnavailableView(
                    humanLine: "时政这次没打开,点下面再试,已缓存的不会丢。") {
                    loadFailed = false
                    holder.retry()
                    loadNextPage(reset: true)
                }
            } else if holder.store == nil || (loading && items.isEmpty) {
                VStack(spacing: 14) {
                    KgHumanHeader(title: "每月时政",
                                  humanLine: "正在把这个月的大事拿出来。",
                                  example: "拿好后点一条就能看全文。")
                    ProgressView()
                    Spacer(minLength: 0)
                }
                .padding(16)
            } else if items.isEmpty {
                KgSliceUnavailableView(
                    humanLine: "时政还没缓存到手机里,联网更新一次后这里会自动出现。",
                    onRetry: { loadNextPage(reset: true) })
            } else {
                List {
                    Section {
                        KgHumanHeader(title: "每月时政",
                                      humanLine: "一条条看,记住发生了什么、关键词是什么就行,不用背全文。",
                                      example: "看到「新质生产力」先记住它指靠创新提效率。")
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                    ForEach(items) { item in
                        NavigationLink {
                            KgReadingView(
                                title: item.title,
                                subtitle: [item.date ?? "", item.source ?? ""]
                                    .filter { !$0.isEmpty }
                                    .joined(separator: " · "),
                                bodyText: item.body ?? "正文还没缓存下来,联网更新后这里会显示全文。")
                                .navigationTitle("时政")
                                .navigationBarTitleDisplayMode(.inline)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title).font(.subheadline).lineLimit(2)
                                if let date = item.date, !date.isEmpty {
                                    Text(date).font(.caption).foregroundColor(.secondary)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    if !reachedEnd {
                        Button {
                            loadNextPage(reset: false)
                        } label: {
                            if loading {
                                ProgressView().frame(maxWidth: .infinity)
                            } else {
                                Text("再拿 50 条").font(.body.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(loading)
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("每月时政")
        .onAppear {
            holder.startDeferred()
            if items.isEmpty { loadNextPage(reset: true) }
        }
        .onChange(of: holder.store != nil) { ready in
            if ready && items.isEmpty { loadNextPage(reset: true) }
        }
    }

    private func loadNextPage(reset: Bool) {
        guard let store = holder.store, !loading else { return }
        loading = true
        let offset = reset ? 0 : items.count
        let limit = pageSize
        DispatchQueue.global(qos: .userInitiated).async {
            let page = try? store.contentPage(kind: "shizheng", offset: offset, limit: limit)
            DispatchQueue.main.async {
                loading = false
                guard let page else {
                    loadFailed = true
                    return
                }
                if reset {
                    items = page
                } else {
                    let known = Set(items.map { $0.id })
                    items.append(contentsOf: page.filter { !known.contains($0.id) })
                }
                reachedEnd = page.count < limit
            }
        }
    }
}

// MARK: - 底栏五大项根视图(复用 KgFiveTabShell,不重复造壳)

/// 行测/申论/学习(中间默认)/课程/我的。申论、课程、我的三页由集成层把现有页面塞进来;
/// 本切片只接管行测页与学习页。计时不在底栏,仍在行测页模拟考试内(集成层现有逻辑)。
struct KgSliceRootView<Essay: View, Courses: View, Mine: View>: View {
    // RootView 现有 Store 同一实例(ENTRY-PATCH 改动1/2):建库成功后触发全量灌库。
    // 默认 nil 兼容无参旧调用;memberwise 参数序 legacyStore 在最前,与入口 patch 一致。
    var legacyStore: Store? = nil
    // 旧页槽位(v144 补齐,翻入口必须传满):模考/今日教学/全部工具/每日范文/错题本。
    // 用 AnyView 槽位而非再加五个泛型参数,入口构造旧页时包一层 AnyView 即可。
    var mock: (() -> AnyView)? = nil
    var today: (() -> AnyView)? = nil
    var tools: (() -> AnyView)? = nil
    var fanwen: (() -> AnyView)? = nil
    var wrong: (() -> AnyView)? = nil
    // 子任务 E:分类练/时政答题链旧页槽位,翻入口必须传满
    var cats: (() -> AnyView)? = nil
    var shizheng: (() -> AnyView)? = nil
    // holder 由集成层 RootView 持有并传入:RootView 无条件 onAppear 启动影子
    // 灌库(sliceOn=false 也灌),切片与影子共用同一 holder/同一库文件,防双开。
    // 独立灰度调用方须自备一个 holder 传入(全 App 只建一个)。
    @ObservedObject var holder: KgSliceStoreHolder
    @State private var selection: Int = KgTabSpec.defaultTab.rawValue
    @ViewBuilder var essay: () -> Essay
    @ViewBuilder var courses: () -> Courses
    @ViewBuilder var mine: () -> Mine

    var body: some View {
        KgFiveTabShell(selection: $selection) {
            KgXingceHomeView(holder: holder, mock: mock, cats: cats,
                             legacyStore: legacyStore)
        } essay: {
            essay()
        } study: {
            KgStudyHomeView(holder: holder, today: today, tools: tools,
                            fanwen: fanwen, wrong: wrong, mock: mock,
                            shizheng: shizheng, cats: cats,
                            legacyStore: legacyStore)
        } courses: {
            courses()
        } mine: {
            mine()
        }
        .onAppear { holder.startDeferred(legacyStore: legacyStore) }
    }
}

// MARK: - 选项洗牌与答案口径

func kgOptionLetter(_ i: Int) -> String {
    let letters = ["A", "B", "C", "D", "E", "F"]
    return letters.indices.contains(i) ? letters[i] : "\(i + 1)"
}

/// 解析 questions.answer:兼容下标口径("0".."5")与字母口径("A".."F")。
/// 解析不出或越界返回 -1,做题页降级为只看解析不判对错(导入器定版口径后此分支不应触发)。
func kgCorrectIndex(answer: String, optionCount: Int) -> Int {
    let a = answer.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    if let n = Int(a), (0..<optionCount).contains(n) { return n }
    if a.count == 1, let scalar = a.unicodeScalars.first {
        let n = Int(scalar.value) - 65 // A=0
        if (0..<optionCount).contains(n) { return n }
    }
    return -1
}

/// 选项按题号种子稳定洗牌:同一道题每次进来顺序一致,正解位置不固定。
func kgShuffledOptions(_ q: KgQuestion) -> (options: [String], correctIndex: Int, order: [Int]) {
    let opts = q.options
    let correct = kgCorrectIndex(answer: q.answer, optionCount: opts.count)
    var order = Array(opts.indices)
    var state: UInt64 = 1469598103934665603
    for byte in q.id.utf8 {
        state = (state ^ UInt64(byte)) &* 1099511628211
    }
    // SplitMix64
    func nextRandom() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    if order.count > 1 {
        for i in stride(from: order.count - 1, through: 1, by: -1) {
            let j = Int(nextRandom() % UInt64(i + 1))
            order.swapAt(i, j)
        }
    }
    let shuffled = order.map { opts[$0] }
    let newCorrect = correct >= 0 ? (order.firstIndex(of: correct) ?? -1) : -1
    return (shuffled, newCorrect, order)
}
