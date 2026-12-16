import SwiftUI
import UIKit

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
    let d: String?   // 资料分析材料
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
    .init(id: "data", name: "资料分析", count: 3673, chunks: ["data-01.json","data-02.json","data-03.json"], icon: "chart.bar"),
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
    var material: String? = nil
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
            try? data.write(to: dir.appendingPathComponent("wrong.json"), options: .atomic)
        }
    }
    func record(module: String, q: Question, correct: Bool) {
        doneCount += 1
        if correct { rightCount += 1 } else {
            if let i = wrong.firstIndex(where: { $0.qid == q.id }) {
                wrong[i].wrongCount += 1; wrong[i].lastWrong = Date()
            } else {
                wrong.insert(WrongItem(qid: q.id, module: module, stem: q.s, options: q.o,
                                       answer: q.a, explain: q.w ?? "", material: q.d, wrongCount: 1, lastWrong: Date()), at: 0)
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
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        let t = f.string(from: Date())
        if !checkins.contains(t) {
            checkins.append(t)
            UserDefaults.standard.set(checkins, forKey: "native.checkins")
        }
    }
    var checkedToday: Bool {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        return checkins.contains(f.string(from: Date()))
    }
    // 数据分片:本地缓存优先,没有则从自己的 Pages 下载后缓存
    func fetchData(_ file: String) async throws -> Data {
        let local = cacheDir.appendingPathComponent(file)
        if let d = try? Data(contentsOf: local), d.count > 100, Self.looksJSON(d) { return d }
        let url = URL(string: kDataBase + file)!
        var req = URLRequest(url: url); req.timeoutInterval = 30
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, http.statusCode == 200, Self.looksJSON(data) else {
            throw NSError(domain: "kaogong", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "数据下载失败，请检查网络后重试"])
        }
        try? data.write(to: local, options: .atomic)
        return data
    }
    static func looksJSON(_ d: Data) -> Bool {
        guard let first = d.first(where: { $0 != 0x20 && $0 != 0x0A && $0 != 0x0D && $0 != 0x09 }) else { return false }
        return first == 0x5B || first == 0x7B   // [ 或 {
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
    (1,"言语开篇：逻辑填空 · 实词与成语"),
    (2,"片段阅读：主旨与意图"),
    (3,"语句排序与衔接"),
    (4,"图形推理开篇：构成、数量、位置与样式（弱项，重点）"),
    (5,"定义判断与类比推理"),
    (6,"逻辑判断：加强削弱与翻译推理"),
    (7,"方程、比例与经济利润＋图形错题延迟重测"),
    (8,"行程、工程与排列组合（数量高频）"),
    (9,"资料分析开篇：增长率与增长量"),
    (10,"机动日：补漏与休息"),
    (11,"比重、平均数与倍数＋数量错题延迟重测"),
    (12,"法律常识：宪法与民法＋数量错题延迟重测"),
    (13,"科技人文与河南"),
    (14,"申论：归纳概括"),
    (15,"申论：对策与公文"),
    (16,"细节判断与标题选择"),
    (17,"阶段复习：错题本与前两周薄弱点"),
    (18,"真假推理与朴素逻辑"),
    (19,"几何与概率（数量高频，只抓常考题型）"),
    (20,"浓度、年龄与周期问题"),
    (21,"综合分析与速算技巧"),
    (22,"政治理论、经济与地理＋数量错题延迟重测"),
    (23,"申论：综合分析＋数量错题延迟重测"),
    (24,"机动日：补漏与休息"),
    (25,"申论：文章写作（22 课收官）"),
    (26,"阶段复习：全模块错题本"),
    (27,"强化：资料分析专项（D4）"),
    (28,"P1 收官：错题复盘与阶段小结"),
    (29,"P2 开篇：资料分析打底＋P1 错题复盘"),
    (30,"资料分析强化（D4）"),
    (31,"周复习：错题本＋本周薄弱点"),
    (32,"图形推理专项（1）：构成与数量"),
    (33,"图形推理专项（2）：位置与样式"),
    (34,"图形推理专项（3）：数量规律"),
    (35,"图形推理专项（4）：综合图形"),
    (36,"图形推理专项（5）：图形错题总复盘"),
    (37,"申论写作第 1 篇：归纳概括＋图形专项收尾"),
    (38,"周复习：错题本＋图形薄弱点"),
    (39,"数量高频专项（1）：工程问题"),
    (40,"数量高频专项（2）：行程问题"),
    (41,"数量高频专项（3）：排列组合"),
    (42,"数量高频专项（4）：概率"),
    (43,"数量高频专项（5）：四类考点轮换综合"),
    (44,"申论写作第 2 篇：贯彻执行（倡议书）"),
    (45,"周复习：错题本＋数量薄弱点"),
    (46,"言语＋判断综合（1）：逻辑填空强化"),
    (47,"言语＋判断综合（2）：片段阅读"),
    (48,"言语＋判断综合（3）：判断推理强化"),
    (49,"言语＋判断综合（4）：图形推理再测"),
    (50,"言语＋判断综合（5）：言语判断轮换"),
    (51,"申论写作第 3 篇：综合分析"),
    (52,"周复习：错题本＋言语判断薄弱点"),
    (53,"常识＋时政（1）：法律常识"),
    (54,"常识＋时政（2）：科技人文"),
    (55,"常识＋时政（3）：常识强化（D5）"),
    (56,"常识＋时政（4）：政治理论与河南"),
    (57,"常识＋时政（5）：常识强化（二）"),
    (58,"申论写作第 4 篇：大作文"),
    (59,"机动日：P2 阶段末尾补漏与休息"),
    (60,"P3 开篇：资料分析＋言语轮换"),
    (61,"判断轮换：图形推理换新题重测"),
    (62,"申论写作第 5 篇：归纳概括"),
    (63,"数量轮换：高频考点"),
    (64,"模考前夜：常识＋时政＋错题"),
    (65,"第 1 套行测限时模考（120 题 120 分钟）"),
    (66,"复盘模考 1：错题逐题过"),
    (67,"判断轮换：定义判断与类比"),
    (68,"言语轮换：逻辑填空"),
    (69,"申论写作第 6 篇：贯彻执行（倡议书）"),
    (70,"数量轮换：错题换新题重测"),
    (71,"模考前夜：常识＋时政＋错题"),
    (72,"第 2 套行测限时模考（120 题 120 分钟）"),
    (73,"复盘模考 2：错题逐题过"),
    (74,"言语轮换：片段阅读"),
    (75,"判断轮换：图形推理换新题重测"),
    (76,"申论写作第 7 篇：综合分析"),
    (77,"数量轮换：工程行程综合"),
    (78,"模考前夜：常识＋时政＋错题"),
    (79,"第 3 套行测限时模考（120 题 120 分钟）"),
    (80,"复盘模考 3：错题逐题过"),
    (81,"判断轮换：逻辑判断"),
    (82,"言语轮换：语句排序与细节判断"),
    (83,"申论写作第 8 篇：大作文"),
    (84,"数量轮换：错题换新题重测"),
    (85,"模考前夜：资料＋常识＋时政＋错题"),
    (86,"第 4 套行测限时模考（120 题 120 分钟）"),
    (87,"复盘模考 4：错题逐题过＋P3 小结"),
    (88,"考前冲刺：错题本＋言语"),
    (89,"考前冲刺：错题本＋判断"),
    (90,"考前冲刺：错题本＋资料分析"),
    (91,"考前冲刺：错题本＋数量高频公式"),
    (92,"模考前夜：错题本＋常识时政"),
    (93,"第 5 套行测限时模考（120 题 120 分钟）"),
    (94,"机动日：考前补漏与休息"),
    (95,"复盘模考 5：错题逐题过"),
    (96,"考前冲刺：错题本＋判断"),
    (97,"第 6 套行测限时模考（最后一套，120 题 120 分钟）"),
    (98,"复盘模考 6：最后一套错题逐题过"),
    (99,"考前一天：轻量复习，早睡"),
    (100,"考试日（预估，以官方公告为准）"),
]


// 题干/选项/解析富文本:去 HTML 标签、解实体、<img> 渲染图片(公式小图/图形大图)
struct RichText: View {
    let html: String
    var font: Font = .body
    struct Seg: Identifiable { let id = UUID(); let text: String?; let img: String?; let imgW: CGFloat }
    var segs: [Seg] {
        var out: [Seg] = []
        let ns = html as NSString
        let re = try! NSRegularExpression(pattern: "<img[^>]*src=\\\"([^\\\"]+)\\\"[^>]*>", options: .caseInsensitive)
        var last = 0
        for m in re.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            if m.range.location > last {
                let t = clean(ns.substring(with: NSRange(location: last, length: m.range.location - last)))
                if !t.isEmpty { out.append(Seg(text: t, img: nil, imgW: 0)) }
            }
            let tag = ns.substring(with: m.range)
            var w: CGFloat = 0
            if let wm = try! NSRegularExpression(pattern: "width=\\\"(\\d+)").firstMatch(in: tag, range: NSRange(location: 0, length: (tag as NSString).length)) {
                w = CGFloat(Int((tag as NSString).substring(with: wm.range(at: 1))) ?? 0)
            }
            out.append(Seg(text: nil, img: ns.substring(with: m.range(at: 1)), imgW: w))
            last = m.range.location + m.range.length
        }
        if last < ns.length {
            let t = clean(ns.substring(from: last))
            if !t.isEmpty { out.append(Seg(text: t, img: nil, imgW: 0)) }
        }
        if out.isEmpty { out.append(Seg(text: clean(html), img: nil, imgW: 0)) }
        return out
    }
    func clean(_ raw: String) -> String {
        var t = raw
        t = t.replacingOccurrences(of: "<u>[^<]*</u>", with: "＿＿＿＿", options: .regularExpression)
        t = t.replacingOccurrences(of: "</p>\\s*<p[^>]*>", with: "\n", options: .regularExpression)
        t = t.replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: .regularExpression)
        t = t.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        for (e, v) in [("&nbsp;", " "), ("&gt;", ">"), ("&lt;", "<"), ("&amp;", "&"), ("&quot;", "\""), ("&#39;", "'")] {
            t = t.replacingOccurrences(of: e, with: v)
        }
        let lines = t.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return lines.joined(separator: "\n")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(segs) { seg in
                if let t = seg.text {
                    Text(t).font(font).fixedSize(horizontal: false, vertical: true)
                } else if let u = seg.img, let url = URL(string: u) {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let img):
                            if seg.imgW > 0 && seg.imgW <= 140 {
                                img.resizable().scaledToFit().frame(height: 24)
                                    .background(Color.white).cornerRadius(4)
                            } else {
                                img.resizable().scaledToFit().frame(maxWidth: .infinity)
                                    .background(Color.white).cornerRadius(8)
                            }
                        case .failure:
                            Text("[图片加载失败，联网后重进本题]").font(.caption).foregroundColor(.secondary)
                        default:
                            ProgressView().frame(height: 40)
                        }
                    }
                }
            }
        }
    }
}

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
                    Text("题库 39,276 道 · 申论 3,500+ 道 · 数据存本机，首次刷题按模块下载分片后离线可用")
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
    @EnvironmentObject var store: Store
    var body: some View {
        NavigationView {
            List(kModules) { m in
                NavigationLink(destination: QuizView(module: m)) {
                    HStack {
                        Image(systemName: m.icon).foregroundColor(kTeal)
                        VStack(alignment: .leading) {
                            Text(m.name)
                            Text("\(m.count) 道 · 每组 10 题\(m.chunks.contains(where: { store.cached($0) }) ? " · 已下载可离线" : "")").font(.caption).foregroundColor(.secondary)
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
                    HStack {
                        Text("\(module.name) · \(idx + 1)/\(questions.count)")
                            .font(.caption).foregroundColor(.secondary)
                        Spacer()
                        Text("已对 \(score)").font(.caption).foregroundColor(kTeal)
                    }
                    ProgressView(value: Double(idx + (picked == nil ? 0 : 1)), total: Double(max(questions.count, 1)))
                        .accentColor(kTeal)
                    if let mat = q.d, !mat.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("材料").font(.headline).foregroundColor(kTeal)
                            RichText(html: mat, font: .subheadline)
                        }.padding().background(Color(.secondarySystemBackground)).cornerRadius(12)
                    }
                    RichText(html: q.s)
                    ForEach(Array(q.o.enumerated()), id: \.offset) { i, opt in
                        Button(action: { pick(i) }) {
                            HStack(alignment: .top) {
                                Text(["A","B","C","D","E","F","G","H"][min(i,7)]).bold()
                                RichText(html: opt)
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
                                RichText(html: w, font: .subheadline)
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
        UINotificationFeedbackGenerator().notificationOccurred(ok ? .success : .error)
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
            if questions.isEmpty { throw NSError(domain: "kaogong", code: 2, userInfo: [NSLocalizedDescriptionKey: "题库分片为空，请重试"]) }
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
    @State var loadFailed = false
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
                } else if loadFailed {
                    VStack(spacing: 12) {
                        Text("申论索引加载失败，首次需联网").foregroundColor(.secondary)
                        Button("重试") { Task { await load(force: true) } }
                    }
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
    func load(force: Bool = false) async {
        guard entries.isEmpty || force else { loading = false; return }
        loading = true; loadFailed = false
        if let data = try? await store.fetchData("essays-index.json"),
           let idx = try? JSONDecoder().decode(EssayIndex.self, from: data), !idx.entries.isEmpty {
            entries = idx.entries
        } else { loadFailed = true }
        loading = false
    }
}

struct EssayListView: View {
    let cat: String
    let entries: [EssayEntry]
    @State var query = ""
    var shown: [EssayEntry] {
        query.isEmpty ? entries : entries.filter { $0.title.contains(query) }
    }
    var body: some View {
        List(shown) { e in
            VStack(alignment: .leading, spacing: 4) {
                Text(e.title).font(.subheadline)
                Text("\(e.type ?? "") · \(e.mins ?? 0) 分钟 · \(e.max ?? 0) 分")
                    .font(.caption).foregroundColor(.secondary)
            }
        }.navigationTitle(cat)
        .searchable(text: $query, prompt: "搜索题目")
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
                                Text(w.stem.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)).font(.subheadline).lineLimit(2)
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
                if let mat = item.material, !mat.isEmpty {
                    Text("材料").font(.headline).foregroundColor(kTeal)
                    RichText(html: mat, font: .subheadline)
                }
                RichText(html: item.stem)
                ForEach(Array(item.options.enumerated()), id: \.offset) { i, opt in
                    HStack(alignment: .top) {
                        Text(["A","B","C","D","E","F","G","H"][min(i,7)]).bold()
                        RichText(html: opt)
                        Spacer()
                        if i == item.answer { Image(systemName: "checkmark.circle.fill").foregroundColor(.green) }
                    }.padding()
                     .background(i == item.answer ? Color.green.opacity(0.18) : Color(.secondarySystemBackground))
                     .cornerRadius(12)
                }
                if !item.explain.isEmpty {
                    Text("解析").font(.headline).foregroundColor(kTeal)
                    RichText(html: item.explain, font: .subheadline)
                }
            }.padding()
        }.navigationTitle("错题")
    }
}
