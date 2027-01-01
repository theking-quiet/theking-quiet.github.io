// KgXingceSlice.swift
// 拟入仓路径: kaogong-ios/ios/App/App/KgXingceSlice.swift
// 原生 v144 行测垂直切片(个人自用):学习首页书架 -> 行测模块 -> 题目分页 -> 做题 -> 时政缓存列表。
// 规则:每屏人话写明干嘛+一句例子;一条线唯一主按钮;不打卡不点卡;把握度不让用户点(系统按对错记)。
// 数据:只走 KgNativeStore 分页 API,questions() 只出计分池(scored=1);
//       所有题全混主题库按模块刷,不设任何单独入口。查库一律后台队列,失败降级提示不崩。
// 未编译、未真机验证(见 REPORT.md / CHECKS.md)。

import SwiftUI
import UIKit

// MARK: - 数据层持有者(启动延后初始化,失败降级)

/// 全 App 共用一个。startDeferred() 在首屏出现后调用:
/// 延后 1.2 秒、后台建库迁移,成功才发布 store;失败只置 failed,界面走降级文案,不崩不卡首屏。
final class KgSliceStoreHolder: ObservableObject {
    @Published private(set) var store: KgNativeStore?
    @Published private(set) var failed = false
    private var started = false
    private var pendingLegacyStore: Store?
    private var importerStarted = false

    /// legacyStore 由根视图传入(RootView 现有 Store 同一实例):建库成功后启动全量灌库。
    /// 子页无参调用可能先于根视图带参调用,故带参调用晚到时也要补启动导入器,不能被 started 锁吞掉。
    func startDeferred(legacyStore: Store? = nil) {
        if let legacyStore { pendingLegacyStore = legacyStore }
        if let store, let pendingLegacyStore, !importerStarted {
            importerStarted = true
            KgBankImporter(nativeStore: store, legacyStore: pendingLegacyStore)
                .startInBackground()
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
                    if let pendingLegacyStore = self.pendingLegacyStore,
                       !self.importerStarted {
                        self.importerStarted = true
                        KgBankImporter(nativeStore: made,
                                       legacyStore: pendingLegacyStore)
                            .startInBackground()
                    }
                } else {
                    self.failed = true
                }
            }
        }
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
            Text(title).font(.title3.weight(.bold))
            Text(humanLine).font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            Text("比如:\(example)").font(.caption).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(.secondarySystemBackground))
        .cornerRadius(14)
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
    KgXingceModule(key: "verbal", name: "言语理解",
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

// MARK: - 学习首页(书架布局)

/// 学习页(底栏中间,默认页):继续学习主卡(唯一主按钮)+ 书架网格 + 时政入口。
/// 书架卡点进去直达对应模块题目列表,不进二级页选卡。
struct KgStudyHomeView: View {
    @ObservedObject var holder: KgSliceStoreHolder
    @State private var goPractice = false

    private var shelfLessons: [KgShelfLesson] {
        kgXingceModules.map { m in
            KgShelfLesson(id: m.key, title: m.name, humanLine: m.humanLine,
                          module: m.key, progress: 0, isRequired: true)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    KgHumanHeader(title: "今天学什么",
                                  humanLine: "点下面大按钮接着上次往下学,不用自己挑。",
                                  example: "上次做到言语理解第 12 题,点一下就回到那道题附近。")
                    KgContinueLearningCard(
                        info: KgContinueInfo(
                            headline: "继续学习",
                            humanLine: "先看老师做一题,再照着做,最后自己做一题。",
                            buttonTitle: "继续学习")) {
                        goPractice = true
                    }
                    Text("书架:点一本就开始练这一块")
                        .font(.headline).padding(.horizontal, 16)
                    KgBookshelfGrid(lessons: shelfLessons) { lesson in
                        selectedModule = lesson.id
                    }
                    NavigationLink {
                        KgShizhengListView(holder: holder)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("每月时政").font(.body.weight(.semibold))
                                Text("这个月的大事一条条看,看完能认出来就行。")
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
                    .padding(.bottom, 16)
                }
                .padding(.top, 16)
            }
            .navigationTitle("学习")
            .navigationDestination(isPresented: $goPractice) {
                KgXingceHomeView(holder: holder)
            }
            // navigationDestination(item:) 是 iOS 17 API,工程 deployment target 16.0 会编译失败;
            // 用 iOS 16 的 isPresented 派生绑定等价实现(选中模块非空即 push,pop 时清空)。
            .navigationDestination(isPresented: Binding(
                get: { selectedModule != nil },
                set: { if !$0 { selectedModule = nil } }
            )) {
                if let module = selectedModule {
                    KgQuestionListView(holder: holder, module: module)
                }
            }
        }
        .onAppear { holder.startDeferred() }
    }

    @State private var selectedModule: String?
}

// MARK: - 行测模块列表

struct KgXingceHomeView: View {
    @ObservedObject var holder: KgSliceStoreHolder

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    KgHumanHeader(title: "行测练哪一块",
                                  humanLine: "点一块就开始做题,做完一道自动下一道,不用打卡。",
                                  example: "点「资料分析」,先找数、再列式、最后算。")
                        .padding(.horizontal, 16)
                    ForEach(kgXingceModules) { m in
                        NavigationLink {
                            KgQuestionListView(holder: holder, module: m.key)
                        } label: {
                            HStack(spacing: 12) {
                                Rectangle()
                                    .fill(KgModulePalette.color(for: m.name))
                                    .frame(width: 6)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(m.name).font(.body.weight(.semibold))
                                    Text(m.humanLine).font(.caption)
                                        .foregroundColor(.secondary)
                                        .multilineTextAlignment(.leading)
                                    Text("比如:\(m.example)").font(.caption2)
                                        .foregroundColor(.secondary)
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundColor(.secondary)
                            }
                            .padding(14)
                            .background(Color(.secondarySystemBackground))
                            .cornerRadius(14)
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 16)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 16)
            }
            .navigationTitle("行测")
        }
        .onAppear { holder.startDeferred() }
    }
}

// MARK: - 题目分页列表

/// 按模块分页拉题(每页 50,只出计分池)。点一道进做题页,从这道往后做。
struct KgQuestionListView: View {
    @ObservedObject var holder: KgSliceStoreHolder
    var module: String

    @State private var questions: [KgQuestion] = []
    @State private var loading = false
    @State private var loadFailed = false
    @State private var reachedEnd = false
    // 计算属性而非 private let:private 存储属性会把 memberwise init 拖成 private(Swift<6.4)
    private var pageSize: Int { 50 }

    var body: some View {
        Group {
            if holder.failed || loadFailed {
                KgSliceUnavailableView(
                    humanLine: "题库这次没打开,不是你的问题,点下面再试。") {
                    loadFailed = false
                    holder.retry()
                    loadNextPage(reset: true)
                }
            } else if holder.store == nil || (loading && questions.isEmpty) {
                VStack(spacing: 14) {
                    KgHumanHeader(title: module,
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
                        KgHumanHeader(title: "\(module)题目",
                                      humanLine: "点一道开始做,选完立刻知道对错,做完自动下一道。",
                                      example: "先点第一道,看题干最后一句问的是什么。")
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                    ForEach(Array(questions.enumerated()), id: \.element.id) { idx, q in
                        NavigationLink {
                            KgQuizView(holder: holder, module: module,
                                       questions: questions, startIndex: idx)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("第 \(idx + 1) 题").font(.caption)
                                    .foregroundColor(.secondary)
                                Text(q.stem).font(.subheadline).lineLimit(3)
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
        .navigationTitle(kgXingceModules.first { $0.key == module }?.name ?? module)
        .onAppear {
            holder.startDeferred()
            if questions.isEmpty { loadNextPage(reset: true) }
        }
        .onChange(of: holder.store != nil) { ready in
            if ready && questions.isEmpty { loadNextPage(reset: true) }
        }
    }

    private func loadNextPage(reset: Bool) {
        guard let store = holder.store, !loading else { return }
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
                if finished || question == nil {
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
                    Text(q.stem).font(.body)
                        .fixedSize(horizontal: false, vertical: true)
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
                                Text(opt).font(.body)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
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
                        .buttonStyle(.plain)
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
                                Text(analysis).font(.subheadline)
                                    .fixedSize(horizontal: false, vertical: true)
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
        .navigationTitle(kgXingceModules.first { $0.key == module }?.name ?? module)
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
        guard picked == nil else { return }
        picked = i
        doneCount += 1
        let right = correctIndex >= 0 && i == correctIndex
        if right { correctCount += 1 }
        writeProgress(question: q, picked: i, correct: right, judged: correctIndex >= 0)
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
    @StateObject private var holder = KgSliceStoreHolder()
    @State private var selection: Int = KgTabSpec.defaultTab.rawValue
    @ViewBuilder var essay: () -> Essay
    @ViewBuilder var courses: () -> Courses
    @ViewBuilder var mine: () -> Mine

    var body: some View {
        KgFiveTabShell(selection: $selection) {
            KgXingceHomeView(holder: holder)
        } essay: {
            essay()
        } study: {
            KgStudyHomeView(holder: holder)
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
func kgShuffledOptions(_ q: KgQuestion) -> (options: [String], correctIndex: Int) {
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
    return (shuffled, newCorrect)
}
