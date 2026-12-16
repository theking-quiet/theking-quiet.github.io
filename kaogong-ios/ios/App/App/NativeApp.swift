import SwiftUI

// 考公100 原生版 第一阶段:首页/计划/刷题核心闭环/错题本/申论索引
// 数据:题库分片从用户自己的 GitHub Pages 按需下载,缓存本地,之后离线可用。
// 进度:本地 JSON(与网页版 Supabase 同步兼容层在后续阶段接入)。

let kTeal = Color(red: 0.051, green: 0.580, blue: 0.533) // #0D9488
let kDataBase = "https://theking-quiet.github.io/kaogong-100/data/"

struct Question: Codable, Identifiable {
    let id: Int
    let s: String
    let o: [String]
    let a: Int
    let w: String?
}

struct ModuleInfo: Identifiable {
    let id: String
    let name: String
    let count: Int
    let chunks: [String]
    let icon: String
}

let kModules: [ModuleInfo] = [
    .init(id: "verbal", name: "言语理解", count: 11466, chunks: ["verbal-01.json","verbal-02.json","verbal-03.json","verbal-04.json","verbal-05.json"], icon: "text.book.closed"),
    .init(id: "logic", name: "判断推理", count: 14895, chunks: ["logic-01.json","logic-02.json","logic-03.json","logic-04.json","logic-05.json","logic-06.json"], icon: "puzzlepiece"),
    .init(id: "math", name: "数量关系", count: 4041, chunks: ["math-01.json","math-02.json"], icon: "function"),
    .init(id: "data", name: "资料分析", count: 3673, chunks: ["data-01.json","data-02.json"], icon: "chart.bar"),
    .init(id: "common", name: "常识判断", count: 3322, chunks: ["common-01.json","common-02.json"], icon: "globe.asia.australia"),
    .init(id: "graphic", name: "图形推理", count: 1879, chunks: ["graphic-01.json"], icon: "square.grid.3x3"),
]

struct WrongItem: Codable, Identifiable {
    var id: Int { qid }
    let qid: Int
    let module: String
    let stem: String
    let options: [String]
    let answer: Int
    let explain: String
    var wrongCount: Int
    var lastWrong: Date
}

final class Store: ObservableObject {
    @Published var wrong: [WrongItem] = []
    @Published var doneCount: Int = 0
    @Published var rightCount: Int = 0
    @Published var checkins: [String] = []

    private var dir: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("kaogong-native", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    var cacheDir: URL {
        let d = dir.appendingPathComponent("cache", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    init() { load() }
    func load() {
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: dir.appendingPathComponent("wrong.json")),
           let v = try? dec.decode([WrongItem].self, from: data) { wrong = v }
        let ud = UserDefaults.standard
        doneCount = ud.integer(forKey: "native.done")
        rightCount = ud.integer(forKey: "native.right")
        checkins = ud.stringArray(forKey: "native.checkins") ?? []
    }
    func saveWrong() {
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(wrong) {
            try? data.write(to: dir.appendingPathComponent("wrong.json"))
        }
    }
    func record(module: String, q: Question, correct: Bool) {
        doneCount += 1
        if correct { rightCount += 1 } else {
            if let i = wrong.firstIndex(where: { $0.qid == q.id }) {
                wrong[i].wrongCount += 1; wrong[i].lastWrong = Date()
            } else {
                wrong.insert(WrongItem(qid: q.id, module: module, stem: q.s, options: q.o,
                                       answer: q.a, explain: q.w ?? "", wrongCount: 1, lastWrong: Date()), at: 0)
            }
            saveWrong()
        }
        let ud = UserDefaults.standard
        ud.set(doneCount, forKey: "native.done"); ud.set(rightCount, forKey: "native.right")
    }
    func removeWrong(_ item: WrongItem) {
        wrong.removeAll { $0.qid == item.qid }; saveWrong()
    }
    func checkinToday() {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        let t = f.string(from: Date())
        if !checkins.contains(t) {
            checkins.append(t)
            UserDefaults.standard.set(checkins, forKey: "native.checkins")
        }
    }
    var checkedToday: Bool {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        return checkins.contains(f.string(from: Date()))
    }
    // 数据分片:本地缓存优先,没有则从自己的 Pages 下载后缓存
    func fetchData(_ file: String) async throws -> Data {
        let local = cacheDir.appendingPathComponent(file)
        if let d = try? Data(contentsOf: local), d.count > 100 { return d }
        let url = URL(string: kDataBase + file)!
        let (data, _) = try await URLSession.shared.data(from: url)
        try? data.write(to: local)
        return data
    }
    func cached(_ file: String) -> Bool {
        FileManager.default.fileExists(atPath: cacheDir.appendingPathComponent(file).path)
    }
}

func dayNumber() -> Int {
    let cal = Calendar.current
    let start = cal.date(from: DateComponents(year: 2026, month: 12, day: 4))!
    let d = cal.dateComponents([.day], from: cal.startOfDay(for: start), to: cal.startOfDay(for: Date())).day ?? 0
    return min(max(d + 1, 1), 100)
}
func daysToExam() -> Int {
    let cal = Calendar.current
    let exam = cal.date(from: DateComponents(year: 2027, month: 3, day: 13))!
    return max(cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: exam).day ?? 0, 0)
}

let kPlanTitles: [(Int, String)] = [
    (1,"言语开篇：逻辑填空 · 实词与成语"),(2,"片段阅读：主旨与意图"),(3,"语句排序与衔接"),
    (4,"图形推理开篇：构成、数量、位置与样式"),(5,"定义判断与类比推理"),(6,"逻辑判断：加强削弱与翻译推理"),
    (7,"方程、比例与经济利润"),(8,"行程、工程与排列组合"),(9,"资料分析开篇：增长率与增长量"),
    (10,"机动日：补漏与休息"),(11,"比重、平均数与倍数"),(12,"法律常识：宪法与民法"),
    (13,"科技人文与河南"),(14,"申论：归纳概括"),(15,"申论：对策与公文"),
    (16,"细节判断与标题选择"),(17,"阶段复习：错题本与薄弱点"),(18,"真假推理与朴素逻辑"),
    (19,"几何与概率"),(20,"浓度、年龄与周期问题"),(21,"综合分析与速算技巧"),
    (22,"政治理论、经济与地理"),(23,"申论：综合分析"),(24,"机动日：补漏与休息"),
    (25,"申论：文章写作（22 课收官）"),(26,"阶段复习：全模块错题本"),(27,"强化：资料分析专项"),
    (28,"P1 收官：错题复盘与阶段小结"),
]

struct RootView: View {
    @StateObject var store = Store()
    var body: some View {
        TabView {
            HomeView().tabItem { Label("首页", systemImage: "house") }
            PlanView().tabItem { Label("计划", systemImage: "calendar") }
            PracticeView().tabItem { Label("刷题", systemImage: "pencil.and.list.clipboard") }
            EssayView().tabItem { Label("申论", systemImage: "doc.text") }
            MineView().tabItem { Label("我的", systemImage: "person") }
        }
        .environmentObject(store)
        .accentColor(kTeal)
    }
}

struct HomeView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Day \(dayNumber()) / 100").font(.largeTitle).bold()
                        Text("距预计考试还有 \(daysToExam()) 天 · 每天 2 小时")
                            .foregroundColor(.secondary)
                        if let t = kPlanTitles.first(where: { $0.0 == dayNumber() }) {
                            Text("今日：\(t.1)").font(.headline).foregroundColor(kTeal)
                        }
                    }
                    HStack(spacing: 12) {
                        statCard("已做", "\(store.doneCount) 题")
                        statCard("正确率", store.doneCount == 0 ? "—" : "\(store.rightCount * 100 / max(store.doneCount,1))%")
                        statCard("错题", "\(store.wrong.count) 道")
                    }
                    Button(action: { store.checkinToday() }) {
                        Text(store.checkedToday ? "今日已打卡 ✓" : "今日打卡")
                            .frame(maxWidth: .infinity).padding()
                            .background(store.checkedToday ? Color.gray.opacity(0.3) : kTeal)
                            .foregroundColor(.white).cornerRadius(12)
                    }.disabled(store.checkedToday)
                    Text("模块刷题").font(.headline)
                    ForEach(kModules) { m in
                        NavigationLink(destination: QuizView(module: m)) {
                            HStack {
                                Image(systemName: m.icon).foregroundColor(kTeal).frame(width: 28)
                                VStack(alignment: .leading) {
                                    Text(m.name).foregroundColor(.primary)
                                    Text("\(m.count) 道").font(.caption).foregroundColor(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundColor(.secondary)
                            }.padding().background(Color(.secondarySystemBackground)).cornerRadius(12)
                        }
                    }
                    Text("题库 39,276 道 · 申论 3,566 道 · 数据存本机，首次刷题按模块下载分片后离线可用")
                        .font(.caption).foregroundColor(.secondary)
                }.padding()
            }
            .navigationTitle("考公100天冲刺")
        }
    }
    func statCard(_ t: String, _ v: String) -> some View {
        VStack(spacing: 4) {
            Text(v).font(.title3).bold()
            Text(t).font(.caption).foregroundColor(.secondary)
        }.frame(maxWidth: .infinity).padding(.vertical, 12)
         .background(Color(.secondarySystemBackground)).cornerRadius(12)
    }
}

struct PlanView: View {
    var body: some View {
        NavigationView {
            List(kPlanTitles, id: \.0) { item in
                HStack {
                    Text("Day \(item.0)").font(.caption).bold()
                        .foregroundColor(item.0 == dayNumber() ? .white : kTeal)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(item.0 == dayNumber() ? kTeal : kTeal.opacity(0.12))
                        .cornerRadius(8)
                    Text(item.1).font(.subheadline)
                    if item.0 == dayNumber() { Spacer(); Text("今天").font(.caption).foregroundColor(kTeal) }
                }
            }.navigationTitle("100天计划")
        }
    }
}

struct PracticeView: View {
    var body: some View {
        NavigationView {
            List(kModules) { m in
                NavigationLink(destination: QuizView(module: m)) {
                    HStack {
                        Image(systemName: m.icon).foregroundColor(kTeal)
                        VStack(alignment: .leading) {
                            Text(m.name)
                            Text("\(m.count) 道 · 每组 10 题").font(.caption).foregroundColor(.secondary)
                        }
                    }
                }
            }.navigationTitle("刷题")
        }
    }
}

struct QuizView: View {
    let module: ModuleInfo
    @EnvironmentObject var store: Store
    @State var questions: [Question] = []
    @State var idx = 0
    @State var picked: Int? = nil
    @State var score = 0
    @State var loading = true
    @State var error: String? = nil
    @State var finished = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if loading {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("加载题库分片…首次需联网下载，之后离线").foregroundColor(.secondary)
                    }.frame(maxWidth: .infinity).padding(.top, 80)
                } else if let e = error {
                    Text("加载失败：\(e)").foregroundColor(.red)
                    Button("重试") { Task { await load() } }
                } else if finished {
                    VStack(spacing: 16) {
                        Text("本组完成").font(.title).bold()
                        Text("\(score) / \(questions.count)").font(.largeTitle).bold().foregroundColor(kTeal)
                        Button("再来一组") { Task { await load() } }
                            .padding().frame(maxWidth: .infinity)
                            .background(kTeal).foregroundColor(.white).cornerRadius(12)
                    }.padding(.top, 60)
                } else if idx < questions.count {
                    let q = questions[idx]
                    Text("\(module.name) · \(idx + 1)/\(questions.count)")
                        .font(.caption).foregroundColor(.secondary)
                    Text(q.s).font(.body).fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(q.o.enumerated()), id: \.offset) { i, opt in
                        Button(action: { pick(i) }) {
                            HStack(alignment: .top) {
                                Text(["A","B","C","D","E"][min(i,4)]).bold()
                                Text(opt).multilineTextAlignment(.leading)
                                Spacer()
                                if let p = picked {
                                    if i == q.a { Image(systemName: "checkmark.circle.fill").foregroundColor(.green) }
                                    else if i == p { Image(systemName: "xmark.circle.fill").foregroundColor(.red) }
                                }
                            }.padding()
                             .background(bg(i, q))
                             .cornerRadius(12)
                             .foregroundColor(.primary)
                        }.disabled(picked != nil)
                    }
                    if picked != nil {
                        if let w = q.w, !w.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("解析").font(.headline).foregroundColor(kTeal)
                                Text(w).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                            }.padding().background(Color(.secondarySystemBackground)).cornerRadius(12)
                        }
                        Button(action: next) {
                            Text(idx + 1 >= questions.count ? "看结果" : "下一题")
                                .frame(maxWidth: .infinity).padding()
                                .background(kTeal).foregroundColor(.white).cornerRadius(12)
                        }
                    }
                }
            }.padding()
        }
        .navigationTitle(module.name)
        .task { if questions.isEmpty { await load() } }
    }
    func bg(_ i: Int, _ q: Question) -> Color {
        guard let p = picked else { return Color(.secondarySystemBackground) }
        if i == q.a { return Color.green.opacity(0.18) }
        if i == p { return Color.red.opacity(0.18) }
        return Color(.secondarySystemBackground)
    }
    func pick(_ i: Int) {
        guard picked == nil, idx < questions.count else { return }
        picked = i
        let q = questions[idx]
        let ok = i == q.a
        if ok { score += 1 }
        store.record(module: module.name, q: q, correct: ok)
    }
    func next() {
        picked = nil
        if idx + 1 >= questions.count { finished = true } else { idx += 1 }
    }
    func load() async {
        loading = true; error = nil; finished = false; idx = 0; score = 0; picked = nil
        do {
            let chunk = module.chunks.randomElement()!
            let data = try await store.fetchData(chunk)
            let all = try JSONDecoder().decode([Question].self, from: data)
            let valid = all.filter { $0.o.count >= 2 && $0.a >= 0 && $0.a < $0.o.count && !$0.s.isEmpty }
            questions = Array(valid.shuffled().prefix(10))
            loading = false
        } catch {
            self.error = error.localizedDescription; loading = false
        }
    }
}

struct EssayEntry: Codable, Identifiable {
    let id: String
    let title: String
    let type: String?
    let cat: String?
    let mins: Int?
    let max: Int?
}
struct EssayIndex: Codable { let entries: [EssayEntry] }

struct EssayView: View {
    @EnvironmentObject var store: Store
    @State var entries: [EssayEntry] = []
    @State var loading = true
    @State var search = ""
    var cats: [(String, Int)] {
        var m: [String: Int] = [:]
        for e in entries { m[e.cat ?? "其他", default: 0] += 1 }
        return m.sorted { $0.value > $1.value }.map { ($0.key, $0.value) }
    }
    var body: some View {
        NavigationView {
            Group {
                if loading {
                    VStack(spacing: 12) { ProgressView(); Text("加载申论索引…").foregroundColor(.secondary) }
                } else {
                    List {
                        Section(header: Text("共 \(entries.count) 道 · 24 类")) {
                            ForEach(cats, id: \.0) { c in
                                NavigationLink(destination: EssayListView(cat: c.0, entries: entries.filter { ($0.cat ?? "其他") == c.0 })) {
                                    HStack { Text(c.0); Spacer(); Text("\(c.1)").foregroundColor(.secondary) }
                                }
                            }
                        }
                    }
                }
            }.navigationTitle("申论")
            .task { await load() }
        }
    }
    func load() async {
        guard entries.isEmpty else { loading = false; return }
        if let data = try? await store.fetchData("essays-index.json"),
           let idx = try? JSONDecoder().decode(EssayIndex.self, from: data) {
            entries = idx.entries
        }
        loading = false
    }
}

struct EssayListView: View {
    let cat: String
    let entries: [EssayEntry]
    var body: some View {
        List(entries.prefix(200)) { e in
            VStack(alignment: .leading, spacing: 4) {
                Text(e.title).font(.subheadline)
                Text("\(e.type ?? "") · \(e.mins ?? 0) 分钟 · \(e.max ?? 0) 分")
                    .font(.caption).foregroundColor(.secondary)
            }
        }.navigationTitle(cat)
    }
}

struct MineView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        NavigationView {
            List {
                Section(header: Text("学习数据（存本机）")) {
                    HStack { Text("已做题"); Spacer(); Text("\(store.doneCount)") }
                    HStack { Text("正确率"); Spacer()
                        Text(store.doneCount == 0 ? "—" : "\(store.rightCount * 100 / max(store.doneCount,1))%") }
                    HStack { Text("打卡天数"); Spacer(); Text("\(store.checkins.count)") }
                }
                Section(header: Text("错题本（\(store.wrong.count)）")) {
                    if store.wrong.isEmpty {
                        Text("暂无错题，刷题答错自动进这里").foregroundColor(.secondary)
                    }
                    ForEach(store.wrong) { w in
                        NavigationLink(destination: WrongDetailView(item: w)) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(w.stem).font(.subheadline).lineLimit(2)
                                Text("\(w.module) · 错 \(w.wrongCount) 次")
                                    .font(.caption).foregroundColor(.secondary)
                            }
                        }
                    }.onDelete { idxs in
                        for i in idxs { store.removeWrong(store.wrong[i]) }
                    }
                }
                Section(header: Text("关于")) {
                    Text("原生版第一阶段：首页/计划/刷题/错题本/申论索引。模考、时政、AI批改、云同步在后续阶段接入，网页版功能不受影响。")
                        .font(.caption).foregroundColor(.secondary)
                    Text("踏梅输入法九键随包内置，设置→通用→键盘添加。")
                        .font(.caption).foregroundColor(.secondary)
                }
            }.navigationTitle("我的")
        }
    }
}

struct WrongDetailView: View {
    let item: WrongItem
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(item.stem)
                ForEach(Array(item.options.enumerated()), id: \.offset) { i, opt in
                    HStack(alignment: .top) {
                        Text(["A","B","C","D","E"][min(i,4)]).bold()
                        Text(opt)
                        Spacer()
                        if i == item.answer { Image(systemName: "checkmark.circle.fill").foregroundColor(.green) }
                    }.padding()
                     .background(i == item.answer ? Color.green.opacity(0.18) : Color(.secondarySystemBackground))
                     .cornerRadius(12)
                }
                if !item.explain.isEmpty {
                    Text("解析").font(.headline).foregroundColor(kTeal)
                    Text(item.explain).font(.subheadline)
                }
            }.padding()
        }.navigationTitle("错题")
    }
}
