import SwiftUI
import UIKit
import Combine
import Security

// 考公学习·反复学 原生版:首页/反复学(轮次+今日任务+红标弱项)/22课讲解+随堂测/刷题/模考/时政/申论全文写作+AI批改/收藏笔记/错题本
// 教学法:轮回经验树法——22课一轮反复学,错题写一句话经验挂知识点,1/3/7天空白复测,轮末只攻红标再开新轮
// 数据:题库分片从用户自己的 GitHub Pages 按需下载,缓存本地,之后离线可用。
// 进度:本地 JSON + Supabase 云同步(与网页版同一张表 kaogong_progress,合并保留未知字段)。

// 三版界面（我的→目标分与数据里切换，重启/重进页面生效）：
// A 清爽青 #0D9488（iOS27 液态玻璃感、默认） B 粉笔蓝 #2563EB（对标粉笔） C 专注墨 #B45309（暖橙、护眼专注）
var kTeal: Color {
    switch UserDefaults.standard.integer(forKey: "uiVersion") {
    case 1: return Color(red: 0.145, green: 0.388, blue: 0.922)
    case 2: return Color(red: 0.706, green: 0.325, blue: 0.035)
    default: return Color(red: 0.051, green: 0.580, blue: 0.533)
    }
}
struct UiVersionPicker: View {
    @AppStorage("uiVersion") var v = 0
    var body: some View {
        Picker("界面版本", selection: $v) {
            Text("A 清爽青").tag(0); Text("B 粉笔蓝").tag(1); Text("C 专注墨").tag(2)
        }.pickerStyle(.segmented)
    }
}
let kDataBase = "https://theking-quiet.github.io/kaogong-100/data/"

struct Question: Codable, Identifiable {
    let id: Int
    let s: String
    let o: [String]
    let a: Int
    let w: String?
    let d: String?   // 资料分析材料
    let real: Bool?  // 真题标记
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

// 粉笔式行测分类：大类下小类（题数与 data/fenbi-categories.json 一致，索引按需下载）
struct FenbiSub: Identifiable { var id: String { name }; let name: String; let count: Int }
struct FenbiCat: Identifiable { let id: String; let name: String; let icon: String; let count: Int; let subs: [FenbiSub] }
let kFenbiCats: [FenbiCat] = [
    .init(id: "politics", name: "政治理论", icon: "flag", count: 852, subs: [.init(name: "马克思主义", count: 102), .init(name: "新思想", count: 365), .init(name: "时事政治", count: 169), .init(name: "毛中特", count: 47), .init(name: "其他政治", count: 169)]),
    .init(id: "common", name: "常识判断", icon: "globe.asia.australia", count: 2470, subs: [.init(name: "法律常识", count: 750), .init(name: "科技常识", count: 360), .init(name: "人文常识", count: 582), .init(name: "地理国情", count: 114), .init(name: "经济常识", count: 150), .init(name: "河南", count: 40), .init(name: "其他", count: 474)]),
    .init(id: "verbal", name: "言语理解与表达", icon: "text.book.closed", count: 11466, subs: [.init(name: "逻辑填空", count: 4325), .init(name: "片段阅读", count: 4976), .init(name: "语句表达", count: 1462), .init(name: "细节判断", count: 343), .init(name: "其他", count: 360)]),
    .init(id: "math", name: "数量关系", icon: "function", count: 4041, subs: [.init(name: "方程与经济利润", count: 632), .init(name: "行程与工程", count: 301), .init(name: "排列组合与概率", count: 226), .init(name: "几何", count: 481), .init(name: "数列", count: 354), .init(name: "浓度与年龄", count: 201), .init(name: "最值与统筹", count: 50), .init(name: "其他", count: 1796)]),
    .init(id: "logic", name: "判断推理", icon: "puzzlepiece", count: 16774, subs: [.init(name: "图形推理", count: 1893), .init(name: "定义判断", count: 3978), .init(name: "类比推理", count: 1519), .init(name: "逻辑判断", count: 2251), .init(name: "分析推理", count: 813), .init(name: "真假推理", count: 79), .init(name: "其他", count: 6241)]),
    .init(id: "data", name: "资料分析", icon: "chart.bar", count: 3673, subs: [.init(name: "增长", count: 1267), .init(name: "比重与平均数", count: 1820), .init(name: "倍数", count: 135), .init(name: "综合分析", count: 451)]),
]
struct FenbiIndex: Codable { let index: [String: [String: [Int]]] }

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
    var errTag: String? = nil   // v38 统一错因 ERR_*
    var kpId: String? = nil     // v38 统一知识点 kp-*
    var exp: String? = nil      // 轮回经验树:一句话经验(旧数据无此字段,解码为 nil)
}
// v38 教学闭环：错因编码 / 复测队列 / 知识点掌握（与网页版同名同义）
let kErrDef: [(String, String)] = [("ERR_CONCEPT","概念不清"),("ERR_READ","审题漏条件"),
    ("ERR_STEP","步骤漏一步"),("ERR_CALC","计算错"),("ERR_TRAP","选项陷阱")]
func errName(_ code: String?) -> String { kErrDef.first { $0.0 == code }?.1 ?? (code ?? "") }
func kpIdForLesson(_ id: String) -> String { "kp-" + id.lowercased() }
func kpIdForModule(_ mod: String) -> String { "kp-mod-" + mod }
func timeLimitSecs(_ mod: String) -> Int {
    ["言语理解":50,"判断推理":60,"数量关系":90,"资料分析":90,"常识判断":30,"图形推理":60][mod] ?? 60
}
struct ReviewItem: Codable, Identifiable {
    var id: String { key }
    var key: String; var qid: Int; var module: String; var stem: String
    var options: [String]; var answer: Int; var explain: String; var material: String?
    var step: Int; var next: String; var errTag: String? = nil; var kpId: String? = nil
}
struct KpStat: Codable { var attempts: Int = 0; var correct: Int = 0; var lastDay: String = ""; var title: String = "" }
struct EssayDue: Codable, Identifiable { var id: String; var title: String; var step: Int; var due: String }
func addDaysString(_ n: Int) -> String {
    let d = Calendar.current.date(byAdding: .day, value: n, to: Date()) ?? Date()
    let c = Calendar.current.dateComponents([.year,.month,.day], from: d)
    return "\(c.year!)-\(c.month!)-\(c.day!)"
}

// MARK: - 通用题目模型（刷题/随堂测/模考/错题/收藏共用）
struct BankQ: Codable {
    let id: Int?
    let s: String
    let o: [String]
    let a: Int
    let w: String?
    let d: String?
    let mod: String?
    let real: Bool?
}

struct QuizQ: Codable, Identifiable {
    var id: Int { key }
    let key: Int
    var stem: String
    var options: [String]
    var answer: Int
    var explain: String
    var material: String?
    var module: String
    var qid: Int?
    var kpId: String? = nil
    init(key: Int, stem: String, options: [String], answer: Int, explain: String, material: String?, module: String, qid: Int?) {
        self.key = key; self.stem = stem; self.options = options; self.answer = answer
        self.explain = explain; self.material = material; self.module = module; self.qid = qid
    }
    init(question q: Question, module: String) {
        self.init(key: q.id, stem: q.s, options: q.o, answer: q.a, explain: q.w ?? "",
                  material: q.d, module: module, qid: q.id)
    }
    init(bank q: BankQ, module: String) {
        let k = (q.id != nil && q.id! > 0) ? q.id! : stableIntKey(q.s, q.o, q.a)
        self.init(key: k, stem: q.s, options: q.o, answer: q.a, explain: q.w ?? "",
                  material: q.d, module: q.mod ?? module, qid: q.id)
    }
    init(wrong w: WrongItem) {
        self.init(key: w.qid, stem: w.stem, options: w.options, answer: w.answer,
                  explain: w.explain, material: w.material, module: w.module, qid: w.qid > 0 ? w.qid : nil)
    }
    init(fav f: FavItem) {
        self.init(key: f.key, stem: f.stem, options: f.options, answer: f.answer,
                  explain: f.explain, material: f.material, module: f.module, qid: f.qid)
    }
}

// 与网页版 qKey 相同的指纹（djb2 + base36），云同步错题/收藏按它合并
func qKeyString(_ stem: String, _ options: [String], _ answer: Int) -> String {
    let str = stem + "\u{1}" + options.joined(separator: "\u{1}") + "\u{1}" + String(answer)
    var h: Int32 = 5381
    for u in str.utf16 { h = (h << 5) &+ h &+ Int32(u) } // 与 JS charCodeAt 一致（UTF-16 码元）
    return "q" + String(UInt32(bitPattern: h), radix: 36)
}
func stableIntKey(_ stem: String, _ options: [String], _ answer: Int) -> Int {
    let str = stem + "\u{1}" + options.joined(separator: "\u{1}") + "\u{1}" + String(answer)
    var h: Int32 = 5381
    for u in str.utf16 { h = (h << 5) &+ h &+ Int32(u) } // 与 JS charCodeAt 一致（UTF-16 码元）
    let v = Int(UInt32(bitPattern: h) & 0x3fffffff)
    return -(v + 1) // 负数，避免和题库正 id 撞
}
func todayString() -> String {
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
    return f.string(from: Date())
}
// 网页版 todayKey 格式：2026-12-4（月日不补零），云端 checkins/log 用这个格式
func webDayString(_ yyyyMMdd: String) -> String {
    let p = yyyyMMdd.split(separator: "-")
    guard p.count == 3, let m = Int(p[1]), let d = Int(p[2]) else { return yyyyMMdd }
    return "\(p[0])-\(m)-\(d)"
}
func nativeDayString(_ webDay: String) -> String {
    let p = webDay.split(separator: "-")
    guard p.count == 3, let m = Int(p[1]), let d = Int(p[2]) else { return webDay }
    return String(format: "%@-%02d-%02d", String(p[0]), m, d)
}

struct FavItem: Codable, Identifiable {
    var id: Int { key }
    let key: Int
    var stem: String
    var options: [String]
    var answer: Int
    var explain: String
    var material: String?
    var module: String
    var qid: Int?
    var note: String
    var day: String
    var updatedAt: Double? = nil // 收藏/笔记最后修改 ms,云合并按它取新(清空笔记不被旧笔记覆盖)
}
struct LessonResult: Codable {
    var best: Int; var last: Int; var total: Int; var passed: Bool; var attempts: Int; var lastDay: String
    // 反复学轮次(旧数据无这些字段,解码为 nil;nil 时按第1轮兼容:passed 即本轮过关)
    var round: Int? = nil        // 最近一次过关所属轮次
    var roundPassed: Bool? = nil // 本轮是否已过关(开新轮时清 false,历史 passed/best 不动)
    var passCount: Int? = nil    // 累计过关轮数=掌握度(每轮首次过关 +1)
}
// 红标弱项(轮回经验树):level 2=红标 1=黄标;kind: lesson/kp/wrong/err/exp
struct WeakSpot: Identifiable {
    let id: String; let level: Int; let title: String; let reason: String
    let kind: String; let ref: String
}
struct ModScore: Codable { var s: Int; var t: Int }
struct MockHistoryItem: Codable {
    var day: String; var id: String; var title: String; var score: Int; var total: Int
    var perMod: [String: ModScore]
}
struct MockProgress: Codable {
    var id: String; var title: String; var items: [BankQ]; var picked: [Int]; var idx: Int
    var deadline: Double?   // 截止时刻 epoch 秒（运行中）；暂停时为 nil
    var remaining: Int      // 暂停时冻住的剩余秒数
    var paused: Bool
    var marked: [Bool]
}
struct SZHistoryItem: Codable { var ts: Double; var score: Int; var total: Int; var mode: String }
struct GradeScore: Codable { var name: String; var score: Double; var max: Double; var comment: String }
struct EssayGrade: Codable {
    var scores: [GradeScore]?; var total: Double; var max: Double
    var feedback: String; var rewrite: String; var raw: String?
    var day: String; var providerName: String
}
struct LogEntry: Codable { var name: String; var score: Int; var total: Int; var day: String }

struct NativeState: Codable {
    var wrong: [WrongItem]? = nil
    var done: Int? = nil
    var right: Int? = nil
    var checkins: [String]? = nil
    var fav: [FavItem]? = nil
    var favDeleted: [String: Double]? = nil // 取消收藏墓碑 qKey->ms,防云同步复活
    var wrongDeleted: [String: Double]? = nil
    var lessonProg: [String: LessonResult]? = nil
    var mockHistory: [MockHistoryItem]? = nil
    var mockProgress: MockProgress? = nil
    var essayDrafts: [String: String]? = nil
    var essayDraftUpdated: [String: Double]? = nil
    var essayGrades: [String: EssayGrade]? = nil
    var szHistory: [SZHistoryItem]? = nil
    var szWrong: [String: Int]? = nil
    var doneByMod: [String: Int]? = nil
    var rightByMod: [String: Int]? = nil
    var log: [LogEntry]? = nil
    var syncEnabled: Bool? = nil
    var errTags: [String: Int]? = nil
    var reviewQueue: [ReviewItem]? = nil
    var kpStats: [String: KpStat]? = nil
    var essayDue: [EssayDue]? = nil
    var lessonRound: Int? = nil // 反复学当前轮次(旧数据 nil=第1轮)
}

// DeepSeek Key 存 Keychain（只在本机，不进进度同步、不进代码）
enum KeychainStore {
    static let service = "com.kaogong.app.native"
    static func save(_ value: String, account: String) {
        let data = Data(value.utf8)
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: account]
        SecItemDelete(query as CFDictionary)
        if value.isEmpty { return }
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }
    static func load(account: String) -> String {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: account,
                                    kSecReturnData as String: true,
                                    kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data, let s = String(data: data, encoding: .utf8) else { return "" }
        return s
    }
}

// Supabase：与网页版同一项目同一张表 kaogong_progress（id=main）
// anon key 构建注入占位（与网页版 SYNC_CFG.key 同理）：本地源码是占位符时视为未配置，
// 用户也可在「我的」里粘贴，粘贴的优先、只存本机。
let kSupabaseURL = "https://gnvvqutyssoornkscpiu.supabase.co"
let kSupabaseAnonKeyInjected = "__SUPABASE_ANON_KEY__"

// 答题页根层呈现:挂在详情页上的 fullScreenCover 会随详情页被 List 导航弹回而一起关闭
// (随堂测一点答案就退出,已实测两轮),改由 RootView 统一呈现,父页弹回也关不掉答题页
struct QuizCover: Identifiable {
    let id = UUID()
    let title: String
    let questions: [QuizQ]
    var passLine: Int? = nil
    var onAnswer: ((QuizQ, Bool) -> Void)? = nil
    var onFinish: ((Int, Int) -> Void)? = nil
}
final class Store: ObservableObject {
    @Published var quizCover: QuizCover? = nil
    @Published var wrong: [WrongItem] = []
    @Published var doneCount: Int = 0
    @Published var rightCount: Int = 0
    @Published var checkins: [String] = []
    @Published var fav: [FavItem] = []
    var favDeleted: [String: Double] = [:]
    var wrongDeleted: [String: Double] = [:]
    @Published var lessonProg: [String: LessonResult] = [:]
    @Published var lessonRound: Int = 1 // 反复学当前轮次,从1起
    @Published var mockHistory: [MockHistoryItem] = []
    @Published var mockProgress: MockProgress? = nil
    // 草稿不发布:写作中每0.8秒自动保存,发布变化会让祖先页重建/导航弹回;
    // 界面只在进入详情时读一次草稿,本地@State draft才是编辑源
    var essayDrafts: [String: String] = [:]
    @Published var essayGrades: [String: EssayGrade] = [:]
    @Published var szHistory: [SZHistoryItem] = []
    @Published var szWrong: [String: Int] = [:]
    @Published var errTags: [String: Int] = [:]
    @Published var reviewQueue: [ReviewItem] = []
    @Published var kpStats: [String: KpStat] = [:]
    @Published var essayDue: [EssayDue] = []
    @Published var syncEnabled: Bool = true
    @Published var syncStatus: String = "未同步"
    @Published var deepseekSaved: Bool = false

    var essayDraftUpdated: [String: Double] = [:]
    @Published var doneByMod: [String: Int] = [:]
    @Published var rightByMod: [String: Int] = [:]
    @Published var autoNext: Bool = UserDefaults.standard.object(forKey: "native.autoNext") as? Bool ?? true
    func setAutoNext(_ v: Bool) { autoNext = v; UserDefaults.standard.set(v, forKey: "native.autoNext") }
    func preload(_ files: [String]) { for f in files.prefix(2) { Task { _ = try? await fetchData(f) } } }
    var log: [LogEntry] = []
    var syncBusy = false
    var syncPending = false
    var applyingCloud = false
    private var syncTask: Task<Void, Never>? = nil

    // 目录只解析/创建一次:saveAll 与每次下载都走这里,别反复 createDirectory
    lazy var dir: URL = {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("kaogong-native", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()
    lazy var cacheDir: URL = {
        let d = dir.appendingPathComponent("cache", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()
    // 已下载分片/索引的内存缓存:同组再来一组、切分类回来不再读盘解码前先命中
    private var memCache: [String: Data] = [:]
    private var memCacheBytes = 0
    private let memCacheLock = NSLock()  // fetchData 可能并发(模考/时政),缓存读写加锁
    init() { load() }
    func load() {
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: dir.appendingPathComponent("state.json")),
           let st = try? dec.decode(NativeState.self, from: data) {
            wrong = st.wrong ?? []; doneCount = st.done ?? 0; rightCount = st.right ?? 0
            checkins = st.checkins ?? []; fav = st.fav ?? []; favDeleted = st.favDeleted ?? [:]; wrongDeleted = st.wrongDeleted ?? [:]; lessonProg = st.lessonProg ?? [:]
            mockHistory = st.mockHistory ?? []; mockProgress = st.mockProgress
            essayDrafts = st.essayDrafts ?? [:]; essayDraftUpdated = st.essayDraftUpdated ?? [:]
            essayGrades = st.essayGrades ?? [:]; szHistory = st.szHistory ?? []
            szWrong = st.szWrong ?? [:]; doneByMod = st.doneByMod ?? [:]; rightByMod = st.rightByMod ?? [:]; log = st.log ?? []
            syncEnabled = st.syncEnabled ?? true
            errTags = st.errTags ?? [:]; reviewQueue = st.reviewQueue ?? []
            kpStats = st.kpStats ?? [:]; essayDue = st.essayDue ?? []
            lessonRound = max(1, st.lessonRound ?? 1)
        } else {
            // 早期旧数据迁移：wrong.json + UserDefaults 计数
            if let data = try? Data(contentsOf: dir.appendingPathComponent("wrong.json")),
               let v = try? dec.decode([WrongItem].self, from: data) { wrong = v }
            let ud = UserDefaults.standard
            doneCount = ud.integer(forKey: "native.done")
            rightCount = ud.integer(forKey: "native.right")
            checkins = ud.stringArray(forKey: "native.checkins") ?? []
        }
        // 磁盘上的模考进度比state.json新(答题中只写磁盘),优先恢复
        if let data = try? Data(contentsOf: dir.appendingPathComponent("mock-progress.json")),
           let mp = try? JSONDecoder().decode(MockProgress.self, from: data) {
            mockProgress = mp
        }
        deepseekSaved = !deepseekKey.isEmpty
        if syncKey.isEmpty { syncStatus = "未配置（去「我的」粘贴 anon key）" }
    }
    func saveAll() {
        let st = NativeState(wrong: wrong, done: doneCount, right: rightCount, checkins: checkins,
                             fav: fav, favDeleted: favDeleted, wrongDeleted: wrongDeleted, lessonProg: lessonProg, mockHistory: mockHistory,
                             mockProgress: mockProgress, essayDrafts: essayDrafts,
                             essayDraftUpdated: essayDraftUpdated, essayGrades: essayGrades,
                             szHistory: szHistory, szWrong: szWrong, doneByMod: doneByMod, rightByMod: rightByMod,
                             log: Array(log.prefix(200)), syncEnabled: syncEnabled,
                             errTags: errTags, reviewQueue: reviewQueue, kpStats: kpStats, essayDue: essayDue,
                             lessonRound: lessonRound)
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(st) {
            try? data.write(to: dir.appendingPathComponent("state.json"), options: .atomic)
        }
        let ud = UserDefaults.standard
        ud.set(doneCount, forKey: "native.done"); ud.set(rightCount, forKey: "native.right")
        ud.set(checkins, forKey: "native.checkins")
        scheduleSync()
    }
    func saveWrong() { saveAll() }
    func doneOf(_ key: String) -> Int { doneByMod[key] ?? 0 }
    func doneOfCat(_ name: String) -> Int {
        doneByMod.reduce(0) { $0 + ($1.key == name || $1.key.hasPrefix(name + "/") ? $1.value : 0) }
    }
    func rightOfCat(_ name: String) -> Int {
        rightByMod.reduce(0) { $0 + ($1.key == name || $1.key.hasPrefix(name + "/") ? $1.value : 0) }
    }
    func accText(done: Int, right: Int) -> String { done > 0 ? " · 正确率 \(min(100, max(0, right * 100 / done)))%" : "" }
    func scheduleSync() {
        guard syncEnabled, !syncKey.isEmpty, !applyingCloud else { return }
        syncTask?.cancel()
        syncTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if Task.isCancelled { return }
            if let strongSelf = self { await strongSelf.syncNow() }
        }
    }

    // MARK: 答题记录
    func record(module: String, q: Question, correct: Bool, secs: Int? = nil) {
        recordQuizQ(QuizQ(question: q, module: module), correct: correct, secs: secs)
    }
    func recordQuizQ(_ q: QuizQ, correct: Bool, countStats: Bool = true, secs: Int? = nil) {
        if countStats {
            doneCount += 1
            doneByMod[q.module, default: 0] += 1
            if correct { rightCount += 1; rightByMod[q.module, default: 0] += 1 }
            let kp = q.kpId ?? kpIdForModule(q.module)
            var st = kpStats[kp] ?? KpStat(title: q.module)
            st.attempts += 1; if correct { st.correct += 1 }; st.lastDay = todayString()
            kpStats[kp] = st
        }
        let key = qKeyString(q.stem, q.options, q.answer)
        if !correct {
            addWrong(q)
            // 复测又错:间隔重置回第1关,明天空白重做
            if let ri = reviewQueue.firstIndex(where: { $0.key == key }) {
                reviewQueue[ri].step = 0; reviewQueue[ri].next = addDaysString(1)
            }
        } else {
            // 错题改对 / 答对超时(假会) → 移出错题本并进 1/3/7 复测
            let prevErr = wrong.first { $0.qid == q.key }?.errTag
            let wasWrong = wrong.contains { $0.qid == q.key }
            let fake = secs != nil && secs! > timeLimitSecs(q.module)
            if wasWrong { wrong.removeAll { $0.qid == q.key } }
            if let ri = reviewQueue.firstIndex(where: { $0.key == key }) {
                if fake {
                    // 假会标黄:不进阶,缩短间隔明天再测
                    reviewQueue[ri].step = 0; reviewQueue[ri].next = addDaysString(1)
                } else {
                    // 1/3/7 三关:答对且不超时才进阶,过完第7天关移出=掌握
                    let ns = reviewQueue[ri].step + 1
                    if ns >= 3 { reviewQueue.remove(at: ri) }
                    else { reviewQueue[ri].step = ns; reviewQueue[ri].next = addDaysString(ns == 1 ? 3 : 7) }
                }
            } else if wasWrong || fake { scheduleReview(q, errTag: prevErr) }
        }
        saveAll()
    }
    func scheduleReview(_ q: QuizQ, errTag: String? = nil) {
        let key = qKeyString(q.stem, q.options, q.answer)
        if reviewQueue.contains(where: { $0.key == key }) { return }
        reviewQueue.append(ReviewItem(key: key, qid: q.key, module: q.module, stem: q.stem,
            options: q.options, answer: q.answer, explain: q.explain, material: q.material,
            step: 0, next: addDaysString(1),
            errTag: errTag ?? wrong.first { $0.qid == q.key }?.errTag, kpId: q.kpId ?? kpIdForModule(q.module)))
    }
    func setWrongExp(qid: Int, text: String) {
        if let i = wrong.firstIndex(where: { $0.qid == qid }) {
            wrong[i].exp = text.trimmingCharacters(in: .whitespacesAndNewlines)
            saveAll()
        }
    }
    var reviewDue: [ReviewItem] { reviewQueue.filter { $0.next <= todayString() } }
    func tagErr(qid: Int, code: String) {
        if let i = wrong.firstIndex(where: { $0.qid == qid }) {
            if let prev = wrong[i].errTag, errTags[prev] != nil { errTags[prev]! -= 1 }
            wrong[i].errTag = code
        }
        errTags[code, default: 0] += 1
        saveAll()
    }
    var topErr: (String, Int)? { errTags.max { $0.value < $1.value }.map { ($0.key, $0.value) } }
    func addWrong(_ q: QuizQ) {
        wrongDeleted.removeValue(forKey: qKeyString(q.stem, q.options, q.answer))
        if let i = wrong.firstIndex(where: { $0.qid == q.key }) {
            wrong[i].wrongCount += 1; wrong[i].lastWrong = Date()
        } else {
            wrong.insert(WrongItem(qid: q.key, module: q.module, stem: q.stem, options: q.options,
                                   answer: q.answer, explain: q.explain, material: q.material,
                                   wrongCount: 1, lastWrong: Date(), errTag: nil,
                                   kpId: q.kpId ?? kpIdForModule(q.module)), at: 0)
        }
    }
    func removeWrong(_ item: WrongItem) {
        wrongDeleted[qKeyString(item.stem, item.options, item.answer)] = Date().timeIntervalSince1970 * 1000
        wrong.removeAll { $0.qid == item.qid }; saveAll()
    }
    func checkinToday() {
        let t = todayString()
        if !checkins.contains(t) { checkins.append(t); saveAll() }
    }
    var checkedToday: Bool { checkins.contains(todayString()) }

    // MARK: 收藏 + 笔记
    func isFav(_ key: Int) -> Bool { fav.contains { $0.key == key } }
    func favItem(_ key: Int) -> FavItem? { fav.first { $0.key == key } }
    @discardableResult
    func toggleFav(_ q: QuizQ) -> Bool {
        let k = qKeyString(q.stem, q.options, q.answer)
        if isFav(q.key) {
            favDeleted[k] = Date().timeIntervalSince1970 * 1000
            fav.removeAll { $0.key == q.key }; saveAll(); return false
        }
        favDeleted.removeValue(forKey: k)
        fav.insert(FavItem(key: q.key, stem: q.stem, options: q.options, answer: q.answer,
                           explain: q.explain, material: q.material, module: q.module, qid: q.qid,
                           note: "", day: todayString(), updatedAt: Date().timeIntervalSince1970 * 1000), at: 0)
        saveAll(); return true
    }
    func setNote(_ q: QuizQ, note: String) {
        favDeleted.removeValue(forKey: qKeyString(q.stem, q.options, q.answer))
        if let i = fav.firstIndex(where: { $0.key == q.key }) {
            fav[i].note = note; fav[i].updatedAt = Date().timeIntervalSince1970 * 1000
        } else {
            fav.insert(FavItem(key: q.key, stem: q.stem, options: q.options, answer: q.answer,
                               explain: q.explain, material: q.material, module: q.module, qid: q.qid,
                               note: note, day: todayString(), updatedAt: Date().timeIntervalSince1970 * 1000), at: 0)
        }
        saveAll()
    }
    func removeFav(_ item: FavItem) {
        favDeleted[qKeyString(item.stem, item.options, item.answer)] = Date().timeIntervalSince1970 * 1000
        fav.removeAll { $0.key == item.key }; saveAll()
    }

    // MARK: 课程 / 模考 / 时政 / 申论记录
    func recordLesson(id: String, title: String, score: Int, total: Int, passLine: Int) {
        let old = lessonProg[id]
        let wasRoundPassed = isRoundPassed(id)
        let nowPass = score >= passLine
        // 掌握度:每轮首次过关才 +1;旧数据 passed 且无 passCount 按已掌握1轮兼容
        let basePass = old?.passCount ?? ((old?.passed == true) ? 1 : 0)
        lessonProg[id] = LessonResult(best: max(old?.best ?? 0, score), last: score, total: total,
                                      passed: (old?.passed ?? false) || nowPass,
                                      attempts: (old?.attempts ?? 0) + 1, lastDay: todayString(),
                                      round: nowPass ? lessonRound : old?.round,
                                      roundPassed: wasRoundPassed || nowPass,
                                      passCount: basePass + ((nowPass && !wasRoundPassed) ? 1 : 0))
        log.insert(LogEntry(name: title + " · 随堂测", score: score, total: total, day: webDayString(todayString())), at: 0)
        saveAll()
    }
    // MARK: 反复学轮次(兼容旧进度:第1轮时历史 passed 即本轮过关,不丢已学进度)
    func isRoundPassed(_ id: String) -> Bool {
        guard let r = lessonProg[id] else { return false }
        return r.roundPassed ?? (lessonRound <= 1 && r.passed)
    }
    func passRounds(_ id: String) -> Int {
        guard let r = lessonProg[id] else { return 0 }
        return r.passCount ?? (r.passed ? 1 : 0)
    }
    var roundPassedCount: Int { kLessons.filter { isRoundPassed($0.id) }.count }
    var historyPassedCount: Int { kLessons.filter { lessonProg[$0.id]?.passed == true }.count }
    var roundAllPassed: Bool { !kLessons.isEmpty && roundPassedCount >= kLessons.count }
    var nextRoundLesson: Lesson? { lessonSequence().first { !isRoundPassed($0.id) } }
    // 学完一键新轮:只清本轮过关标记,历史成绩/错题/复测/经验全部保留
    func startNewRound() {
        guard roundAllPassed else { return }
        lessonRound += 1
        for lid in Array(lessonProg.keys) { lessonProg[lid]?.roundPassed = false }
        saveAll()
    }
    // MARK: 红标弱项(轮回经验树:轮末只攻红标+错题,再开新轮)
    func weakSpots() -> [WeakSpot] {
        var out: [WeakSpot] = []
        for l in kLessons {
            guard let r = lessonProg[l.id], r.attempts > 0 else { continue }
            if !r.passed {
                out.append(WeakSpot(id: "lesson-\(l.id)", level: 2, title: "\(l.id) \(l.title)",
                    reason: "测过\(r.attempts)次最高\(r.best)/\(r.total),未过关线\(lessonPassLine(l))",
                    kind: "lesson", ref: l.id))
            } else if isRoundPassed(l.id) && r.last <= lessonPassLine(l) {
                out.append(WeakSpot(id: "lesson-\(l.id)", level: 1, title: "\(l.id) \(l.title)",
                    reason: "本轮擦线过关(\(r.last)/\(r.total)),复测盯紧",
                    kind: "lesson", ref: l.id))
            }
        }
        var kpTitles: Set<String> = []
        for (kp, st) in kpStats where st.attempts >= 5 {
            let acc = st.correct * 100 / st.attempts
            guard acc < 75 else { continue }
            var title = st.title.isEmpty ? kp : st.title
            if kp.hasPrefix("kp-l"), let l = kLessons.first(where: { kpIdForLesson($0.id) == kp }) {
                title = "\(l.id) \(l.title)"
            }
            if out.contains(where: { $0.title == title }) { continue }
            kpTitles.insert(title)
            out.append(WeakSpot(id: "kp-\(kp)", level: acc < 60 ? 2 : 1, title: title,
                reason: "知识点正确率\(acc)%(\(st.correct)/\(st.attempts))",
                kind: "kp", ref: kp))
        }
        let byMod = Dictionary(grouping: wrong, by: { $0.module })
        for (mod, items) in byMod where items.count >= 3 && !kpTitles.contains(mod) {
            out.append(WeakSpot(id: "wrong-\(mod)", level: 2, title: mod,
                reason: "错题本积压\(items.count)道", kind: "wrong", ref: mod))
        }
        if let top = topErr, top.1 >= 3 {
            out.append(WeakSpot(id: "err-\(top.0)", level: top.1 >= 5 ? 2 : 1,
                title: "错因·\(errName(top.0))", reason: "重复错\(top.1)次,经验树修剪这一枝",
                kind: "err", ref: top.0))
        }
        let noExp = wrong.filter { ($0.exp ?? "").isEmpty }.count
        if noExp >= 3 {
            out.append(WeakSpot(id: "exp-none", level: 1, title: "一句话经验未写",
                reason: "\(noExp)道错题还没写经验,写了才挂得上经验树",
                kind: "exp", ref: ""))
        }
        return out.sorted { ($0.level, $0.title) > ($1.level, $1.title) }
    }
    var redSpotCount: Int { weakSpots().filter { $0.level == 2 }.count }
    func recordMock(_ item: MockHistoryItem) {
        mockHistory.append(item)
        if mockHistory.count > 50 { mockHistory = Array(mockHistory.suffix(50)) }
        mockProgress = nil
        log.insert(LogEntry(name: item.title, score: item.score, total: item.total, day: webDayString(todayString())), at: 0)
        saveAll()
    }
    func saveMockProgress(_ p: MockProgress?) { mockProgress = p; saveMockProgressDisk(p); saveAll() }
    // 模考答题中只写磁盘文件、不动@Published mockProgress:
    // 每选一题就发布变化会让祖先List重建、导航弹回上一级
    func saveMockProgressDisk(_ p: MockProgress?) {
        let f = dir.appendingPathComponent("mock-progress.json")
        if let p = p, let data = try? JSONEncoder().encode(p) {
            try? data.write(to: f, options: .atomic)
        } else if p == nil {
            try? FileManager.default.removeItem(at: f)
        }
    }
    func recordShizheng(score: Int, total: Int, mode: String, wrongIds: [Int]) {
        szHistory.append(SZHistoryItem(ts: Date().timeIntervalSince1970 * 1000, score: score, total: total, mode: mode))
        if szHistory.count > 50 { szHistory = Array(szHistory.suffix(50)) }
        for id in Set(wrongIds) { szWrong[String(id), default: 0] += 1 }
        if mode == "redo" {
            let stillWrong = Set(wrongIds.map { String($0) })
            szWrong = szWrong.filter { stillWrong.contains($0.key) }
        }
        saveAll()
    }
    func saveEssayDraft(id: String, text: String) {
        // 打开题目不写字就退出:本地无草稿+空文本不能生成新时间戳去覆盖云端草稿
        if text.isEmpty && essayDrafts[id] == nil { return }
        if essayDrafts[id] == text { return }
        essayDrafts[id] = text
        essayDraftUpdated[id] = Date().timeIntervalSince1970
        saveAll()
    }
    func saveEssayGrade(id: String, grade: EssayGrade) { essayGrades[id] = grade; saveAll() }

    // MARK: Key（本机）
    var syncKey: String {
        let saved = (UserDefaults.standard.string(forKey: "native.supabaseKey") ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !saved.isEmpty { return saved }
        let cfg = kSupabaseAnonKeyInjected.trimmingCharacters(in: .whitespacesAndNewlines)
        if cfg.hasPrefix("__SUPABASE") { return "" }
        return cfg
    }
    func setSyncKey(_ k: String) {
        UserDefaults.standard.set(k.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "native.supabaseKey")
        syncStatus = syncKey.isEmpty ? "未配置（去「我的」粘贴 anon key）" : "未同步"
        objectWillChange.send()
    }
    var deepseekKey: String { KeychainStore.load(account: "deepseek") }
    func setDeepseekKey(_ k: String) {
        KeychainStore.save(k.trimmingCharacters(in: .whitespacesAndNewlines), account: "deepseek")
        deepseekSaved = !deepseekKey.isEmpty
    }

    // MARK: 数据下载（本地缓存优先；fresh=true 先联网、失败退缓存，如时政快照）
    func fetchData(_ file: String, fresh: Bool = false) async throws -> Data {
        if !fresh { memCacheLock.lock(); let hit = memCache[file]; memCacheLock.unlock()
                    if let hit { return hit } }
        let local = cacheDir.appendingPathComponent(file)
        if !fresh, let d = try? Data(contentsOf: local), d.count > 100, Self.looksJSON(d) {
            remember(file, d); return d
        }
        do {
            let url = URL(string: kDataBase + file)!
            var req = URLRequest(url: url); req.timeoutInterval = 30
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200, Self.looksJSON(data) else {
                throw NSError(domain: "kaogong", code: 1,
                              userInfo: [NSLocalizedDescriptionKey: "数据下载失败，请检查网络后重试"])
            }
            try? data.write(to: local, options: .atomic)
            remember(file, data)
            return data
        } catch {
            if fresh, let d = try? Data(contentsOf: local), d.count > 100, Self.looksJSON(d) {
                remember(file, d); return d
            }
            throw error
        }
    }
    private func remember(_ file: String, _ data: Data) {
        memCacheLock.lock(); defer { memCacheLock.unlock() }
        if let old = memCache[file] { memCacheBytes -= old.count }
        memCache[file] = data; memCacheBytes += data.count
        if memCacheBytes > 32 * 1024 * 1024 { memCache = [file: data]; memCacheBytes = data.count }
    }
    static func looksJSON(_ d: Data) -> Bool {
        guard let first = d.first(where: { $0 != 0x20 && $0 != 0x0A && $0 != 0x0D && $0 != 0x09 }) else { return false }
        return first == 0x5B || first == 0x7B
    }
    func cached(_ file: String) -> Bool {
        FileManager.default.fileExists(atPath: cacheDir.appendingPathComponent(file).path)
    }
}

// 反复学:不再按日期排计划,今日任务按轮次进度+复测到期+红标弱项生成(见 TodayTasksView)

// 题干/选项/解析富文本:去 HTML 标签、解实体、<img> 渲染图片(公式小图/图形大图)
struct RichText: View {
    var font: Font = .body
    struct Seg: Identifiable { let id: Int; let text: String?; let img: String?; let imgW: CGFloat }
    // 解析结果在 init 算一次存下:SwiftUI 重绘频繁,不能每次重编译正则重解析
    let segs: [Seg]
    private static let imgRe = try! NSRegularExpression(pattern: "<img[^>]*src=\\\"([^\\\"]+)\\\"[^>]*>", options: .caseInsensitive)
    private static let widthRe = try! NSRegularExpression(pattern: "width=\\\"(\\d+)")
    init(html: String, font: Font = .body) {
        self.font = font
        var out: [Seg] = []
        let ns = html as NSString
        let re = Self.imgRe
        var last = 0
        for m in re.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            if m.range.location > last {
                let t = Self.clean(ns.substring(with: NSRange(location: last, length: m.range.location - last)))
                if !t.isEmpty { out.append(Seg(id: out.count, text: t, img: nil, imgW: 0)) }
            }
            let tag = ns.substring(with: m.range)
            var w: CGFloat = 0
            if let wm = Self.widthRe.firstMatch(in: tag, range: NSRange(location: 0, length: (tag as NSString).length)) {
                w = CGFloat(Int((tag as NSString).substring(with: wm.range(at: 1))) ?? 0)
            }
            out.append(Seg(id: out.count, text: nil, img: ns.substring(with: m.range(at: 1)), imgW: w))
            last = m.range.location + m.range.length
        }
        if last < ns.length {
            let t = Self.clean(ns.substring(from: last))
            if !t.isEmpty { out.append(Seg(id: out.count, text: t, img: nil, imgW: 0)) }
        }
        if out.isEmpty { out.append(Seg(id: 0, text: Self.clean(html), img: nil, imgW: 0)) }
        segs = out
    }
    static func clean(_ raw: String) -> String {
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
                } else if let u = seg.img {
                    CachedImageView(urlString: u, width: seg.imgW)
                }
            }
        }
    }
}


// MARK: - 反复学:今日任务(按进度生成) / 轮次首屏 / 红标弱项
struct TodayTaskItem: Identifiable {
    let id: String; let label: String; let title: String; let detail: String
    let minutes: Int; let kind: String; let ref: String; var destTitle: String = ""
}
struct StartNewRoundButton: View {
    @EnvironmentObject var store: Store
    @State private var confirm = false
    var body: some View {
        Button(action: { confirm = true }) {
            Text("🎉 本轮学完,一键开启第\(store.lessonRound + 1)轮")
                .frame(maxWidth: .infinity).padding()
                .background(kTeal).foregroundColor(.white).cornerRadius(12)
        }
        .confirmationDialog("开启第\(store.lessonRound + 1)轮?", isPresented: $confirm, titleVisibility: .visible) {
            Button("开启新一轮") { store.startNewRound() }
            Button("先攻红标,再等等", role: .cancel) {}
        } message: {
            Text("22课本轮过关标记清零重新学;历史最高分、错题本、复测队列、一句话经验全部保留。")
        }
    }
}
// 首屏轮次掌握卡:第几轮/本轮过关/还剩/复测/错题/红标,一眼看清
// CI#137:拆子View+显式String,避免整卡一个表达式类型检查超时
struct RoundHeaderCard: View {
    @EnvironmentObject var store: Store
    private var totalLessons: Int { max(kLessons.count, 22) }
    private var passedText: String {
        let passed: Int = store.roundPassedCount
        return "本轮过关 \(passed)/\(totalLessons) 课"
    }
    private var statsText: String {
        let remain: Int = max(kLessons.count - store.roundPassedCount, 0)
        let due: Int = store.reviewDue.count
        let wrongN: Int = store.wrong.count
        let doneRounds: Int = store.lessonRound - 1
        let history: Int = store.historyPassedCount
        return "还剩 \(remain) 课 · 到期复测 \(due) 道 · 错题 \(wrongN) 道 · 已完成 \(doneRounds) 轮 · 历史过关 \(history)/\(totalLessons)"
    }
    private var allPassedText: String {
        if store.redSpotCount > 0 {
            return "本轮22课学完。轮回经验树:先攻下面红标弱项+错题,再开新轮。"
        }
        return "本轮22课学完,无红标。可以开新一轮了。"
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            headerRow
            ProgressView(value: Double(store.roundPassedCount), total: Double(max(kLessons.count, 1)))
                .accentColor(kTeal)
            Text(statsText).font(.caption).foregroundColor(.secondary)
            footer
        }.padding().frame(maxWidth: .infinity, alignment: .leading)
         .background(Color(.secondarySystemBackground)).cornerRadius(12)
    }
    private var headerRow: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("第\(store.lessonRound)轮").font(.largeTitle).bold()
            Text(passedText).font(.headline).foregroundColor(kTeal)
            Spacer()
            if store.redSpotCount > 0 { redBadge }
        }
    }
    private var redBadge: some View {
        Text("🔴 红标 \(store.redSpotCount)")
            .font(.caption.bold()).foregroundColor(.white)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(Color.red).cornerRadius(99)
    }
    @ViewBuilder private var footer: some View {
        if store.roundAllPassed {
            Text(allPassedText).font(.subheadline.bold()).foregroundColor(.green)
            StartNewRoundButton()
        } else if let nx = store.nextRoundLesson {
            Text("下一课:\(nx.id) \(nx.title)(约\(nx.mins)分钟)")
                .font(.subheadline).foregroundColor(kTeal)
        } else if kLessons.isEmpty {
            Text("课程数据加载失败,请重装最新版。").font(.subheadline).foregroundColor(.red)
        }
    }
}
// 红标弱项卡(首屏+反复学页共用);空状态明确报清零,不留空白猜测
struct WeakSpotCard: View {
    @EnvironmentObject var store: Store
    var limit: Int = 5
    private var emptyText: String {
        if store.doneCount == 0 {
            return "还没做题,暂无红标。先学一课或刷一组题摸底,弱项会自动标红。"
        }
        return "✓ 无红标弱项,保持复测不断线。"
    }
    var body: some View {
        let spots: [WeakSpot] = store.weakSpots()
        VStack(alignment: .leading, spacing: 8) {
            Text("红标弱项 · 经验树").font(.headline)
            if spots.isEmpty {
                Text(emptyText).font(.subheadline).foregroundColor(.secondary)
            } else {
                ForEach(Array(spots.prefix(limit))) { sp in
                    WeakSpotRowView(sp: sp)
                }
                if spots.count > limit {
                    Text("还有 \(spots.count - limit) 项,在「反复学」页看全。")
                        .font(.caption).foregroundColor(.secondary)
                }
            }
        }.padding().frame(maxWidth: .infinity, alignment: .leading)
         .background(Color(.secondarySystemBackground)).cornerRadius(12)
    }
}
// CI#137:行内容独立成View,两种目的地用 AnyView 切断分支类型推断(原 let row 复用+双NavigationLink)
struct WeakSpotRowView: View {
    @EnvironmentObject var store: Store
    let sp: WeakSpot
    var body: some View {
        if sp.kind == "lesson", let l = kLessons.first(where: { $0.id == sp.ref }) {
            AnyView(NavigationLink(destination: LessonDetailView(lesson: l).environmentObject(store)) { rowContent })
        } else {
            AnyView(NavigationLink(destination: WrongCategoryView().environmentObject(store)) { rowContent })
        }
    }
    private var rowContent: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(sp.level == 2 ? "🔴" : "🟡")
            VStack(alignment: .leading, spacing: 2) {
                Text(sp.title).font(.subheadline.bold()).foregroundColor(.primary)
                Text(sp.reason).font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
        }.padding(.vertical, 2)
    }
}
// 今日任务:按轮次进度/复测到期/错题/申论二稿/模考间隔生成,不是固定日历表
// CI#137:tasks 拆单项构造函数,body 拆 header/list/footer,行拆 TodayTaskRowView
struct TodayTasksView: View {
    @EnvironmentObject var store: Store
    @AppStorage("native.todayDone") var todayDoneRaw = ""
    var doneIds: Set<String> {
        let prefix: String = todayString() + ":"
        var out: Set<String> = []
        for part in todayDoneRaw.split(separator: ",") {
            let item: String = String(part)
            if item.hasPrefix(prefix) { out.insert(String(item.dropFirst(prefix.count))) }
        }
        return out
    }
    func toggle(_ id: String) {
        var set: Set<String> = doneIds
        if set.contains(id) { set.remove(id) } else { set.insert(id) }
        // 只留今天的打勾,旧日期自动清掉
        let today: String = todayString()
        todayDoneRaw = set.sorted().map { today + ":" + $0 }.joined(separator: ",")
    }
    private func reviewTask() -> TodayTaskItem? {
        let due: Int = store.reviewDue.count
        guard due > 0 else { return nil }
        let mins: Int = min(30, max(5, due * 2))
        return TodayTaskItem(id: "review", label: "复测", title: "到期复测 \(due) 道",
            detail: "1/3/7天空白重做,不看答案;对且不超时才进阶,假会标黄明天再测",
            minutes: mins, kind: "review", ref: "")
    }
    private func roundEndTasks() -> [TodayTaskItem] {
        var t: [TodayTaskItem] = []
        if store.redSpotCount > 0 {
            t.append(TodayTaskItem(id: "weak", label: "攻红标",
                title: "轮末只攻红标 \(store.redSpotCount) 项 + 错题",
                detail: "攻完红标再开新一轮,轮次比掌握度不比速度",
                minutes: 30, kind: "weak", ref: ""))
        }
        t.append(TodayTaskItem(id: "newround", label: "新一轮",
            title: "开启第\(store.lessonRound + 1)轮",
            detail: "22课重新过关一遍,历史成绩与错题保留",
            minutes: 0, kind: "newround", ref: ""))
        return t
    }
    private func lessonTasks(_ nx: Lesson) -> [TodayTaskItem] {
        var t: [TodayTaskItem] = []
        let rounds: Int = store.passRounds(nx.id)
        let again: Bool = rounds > 0
        let passLine: Int = lessonPassLine(nx)
        let quizTotal: Int = lessonQuizTotal(nx)
        var detail: String = "微诊断→带做→随堂测过关(\(passLine)/\(quizTotal))"
        if again { detail += ";已掌握\(rounds)轮,本轮再过关一次" }
        t.append(TodayTaskItem(id: "lesson-\(nx.id)",
            label: again ? "轮回重学" : "学课",
            title: "\(nx.id) \(nx.title)", detail: detail,
            minutes: nx.mins, kind: "lesson", ref: nx.id))
        if let target = lessonPracticeTargetFor(nx.id) {
            let catKey: String = target.0
            let catTitle: String = target.1
            t.append(TodayTaskItem(id: "practice-\(nx.id)", label: "对口刷题",
                title: "\(catTitle) 10题", detail: "课后即练,错题自动进错题本并排复测",
                minutes: 20, kind: "practice", ref: catKey, destTitle: catTitle))
        }
        return t
    }
    private func wrongTask() -> TodayTaskItem? {
        guard !store.wrong.isEmpty else { return nil }
        let n: Int = min(store.wrong.count, 5)
        return TodayTaskItem(id: "wrong", label: "错题", title: "错题重做 \(n) 道",
            detail: "每道写一句经验(错因+一句话),挂到知识点经验树",
            minutes: 15, kind: "wrong", ref: "")
    }
    private func essayTask() -> TodayTaskItem? {
        let today: String = todayString()
        let essayDueN: Int = store.essayDue.filter { $0.due <= today }.count
        if essayDueN > 0 {
            return TodayTaskItem(id: "essay", label: "申论",
                title: "申论二稿到期 \(essayDueN) 篇",
                detail: "去底部「申论」页签改二稿,对照要点命中率",
                minutes: 30, kind: "essay", ref: "")
        }
        let nextMod: String = store.nextRoundLesson?.mod ?? ""
        if nextMod != "申论" && !store.roundAllPassed {
            return TodayTaskItem(id: "essay", label: "申论",
                title: "申论框架 1 节 + 小题 1 道",
                detail: "先看弱项教程一节,再去「申论」页签练对应题型",
                minutes: 30, kind: "essay", ref: "")
        }
        return nil
    }
    private func mockTask(existingCount: Int) -> TodayTaskItem? {
        let lastMockDay: String = store.mockHistory.last?.day ?? ""
        let weekAgo: String = addDaysString(-7)
        guard existingCount < 5 && (store.mockHistory.isEmpty || lastMockDay < weekAgo) else { return nil }
        let title: String = store.mockHistory.isEmpty ? "摸底模考 1 套(不计时先定位弱项)" : "本周模考 1 套"
        return TodayTaskItem(id: "mock", label: "模考", title: title,
            detail: "模考只练节奏:超时标记跳过,复盘时间≥做题时间一半",
            minutes: 90, kind: "mock", ref: "")
    }
    var tasks: [TodayTaskItem] {
        var t: [TodayTaskItem] = []
        if let r = reviewTask() { t.append(r) }
        if store.roundAllPassed {
            t.append(contentsOf: roundEndTasks())
        } else if let nx = store.nextRoundLesson {
            t.append(contentsOf: lessonTasks(nx))
        }
        if let w = wrongTask() { t.append(w) }
        if let e = essayTask() { t.append(e) }
        if let m = mockTask(existingCount: t.count) { t.append(m) }
        return Array(t.prefix(5))
    }
    private var emptyText: String {
        if kLessons.isEmpty {
            return "课程数据未加载,今日任务生成不了,请重装最新版。"
        }
        return "✓ 今天没有待办:复测清零、错题清零。刷一组题保持手感即可。"
    }
    private func allDone(_ list: [TodayTaskItem]) -> Bool {
        if store.roundAllPassed { return false }
        let done: Set<String> = doneIds
        return list.allSatisfy { $0.kind == "newround" || done.contains($0.id) }
    }
    var body: some View {
        let list: [TodayTaskItem] = tasks
        VStack(alignment: .leading, spacing: 10) {
            header(list)
            taskList(list)
            footer
        }.padding().frame(maxWidth: .infinity, alignment: .leading)
         .background(Color(.secondarySystemBackground)).cornerRadius(12)
    }
    private func header(_ list: [TodayTaskItem]) -> some View {
        let totalMins: Int = list.reduce(0) { $0 + $1.minutes }
        return HStack {
            Text("今日任务").font(.headline)
            Spacer()
            Text("按进度生成 · 约\(totalMins)分钟")
                .font(.caption).foregroundColor(.secondary)
        }
    }
    @ViewBuilder private func taskList(_ list: [TodayTaskItem]) -> some View {
        if list.isEmpty {
            Text(emptyText).font(.subheadline).foregroundColor(.secondary)
        } else {
            ForEach(list) { task in
                TodayTaskRowView(task: task, isDone: doneIds.contains(task.id),
                                 onToggle: { toggle(task.id) })
            }
            if allDone(list) {
                Text("✓ 今日任务已全部打勾,明天复测见。")
                    .font(.subheadline.bold()).foregroundColor(.green)
            }
        }
    }
    @ViewBuilder private var footer: some View {
        if let top = store.topErr, top.1 > 0 {
            Text("最常错因「\(errName(top.0))」\(top.1) 次,今天先盯这类。")
                .font(.caption).foregroundColor(.secondary)
        }
        Text("忙日保底 3 分钟:只做到期复测,没到期就重做 3 道错题,不断线。")
            .font(.caption).foregroundColor(.secondary)
    }
}
// CI#137:单行独立View;6种目的地用 AnyView 切断 switch 分支类型推断
struct TodayTaskRowView: View {
    @EnvironmentObject var store: Store
    let task: TodayTaskItem
    let isDone: Bool
    let onToggle: () -> Void
    private var labelText: String {
        var text: String = "\(task.label) · \(task.title)"
        if task.minutes > 0 { text += " · \(task.minutes)分钟" }
        return text
    }
    private var label: some View {
        Text(labelText).font(.subheadline.bold()).foregroundColor(kTeal)
    }
    private func reviewQuestions() -> [QuizQ] {
        var out: [QuizQ] = []
        for r in store.reviewDue {
            var q = QuizQ(key: r.qid, stem: r.stem, options: r.options, answer: r.answer,
                          explain: r.explain, material: r.material, module: r.module, qid: r.qid)
            q.kpId = r.kpId
            out.append(q)
        }
        return out
    }
    var body: some View {
        if task.kind == "newround" {
            StartNewRoundButton()
        } else {
            HStack(alignment: .top, spacing: 10) {
                checkButton
                VStack(alignment: .leading, spacing: 3) {
                    titleLink
                    Text(task.detail).font(.caption).foregroundColor(.secondary)
                }
                Spacer()
            }.padding(.vertical, 2)
        }
    }
    private var checkButton: some View {
        Button(action: onToggle) {
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                .foregroundColor(isDone ? kTeal : .secondary).font(.title3)
        }.buttonStyle(.plain)
    }
    private var titleLink: some View {
        switch task.kind {
        case "review":
            return AnyView(Button(action: {
                store.quizCover = QuizCover(title: "到期复测 · 1/3/7天",
                                            questions: reviewQuestions())
            }) { label }.buttonStyle(.plain))
        case "lesson":
            if let l = kLessons.first(where: { $0.id == task.ref }) {
                return AnyView(NavigationLink(destination: LessonDetailView(lesson: l).environmentObject(store)) { label })
            }
            return AnyView(label)
        case "practice":
            return AnyView(NavigationLink(destination: QuizView(catKey: task.ref, title: task.destTitle, count: 10).environmentObject(store)) { label })
        case "essay":
            return AnyView(NavigationLink(destination: ShenlunTutorialView()) { label })
        case "mock":
            return AnyView(NavigationLink(destination: MockListView().environmentObject(store)) { label })
        default: // wrong / weak
            return AnyView(NavigationLink(destination: WrongCategoryView().environmentObject(store)) { label })
        }
    }
}

// v38 错因选择行（答题中只缓冲本地选择，落盘时再写 store，防导航弹回）
struct ErrTagRow: View {
    @Binding var selected: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("这题错在哪？").font(.subheadline).bold()
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], alignment: .leading, spacing: 8) {
                ForEach(kErrDef, id: \.0) { code, name in
                    Button(name) { selected = code }
                        .font(.caption).padding(.horizontal, 10).padding(.vertical, 8)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(selected == code ? kTeal : Color(.secondarySystemBackground))
                        .foregroundColor(selected == code ? .white : .primary)
                        .cornerRadius(99)
                }
            }
        }
    }
}
struct LoopStepsBar: View {
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 6)], alignment: .leading, spacing: 6) {
            ForEach(["微诊断","认知导入","例题带做","易错点","随堂测","错因复盘","1/3/7复测"], id: \.self) { s in
                Text(s).font(.caption2).padding(.horizontal, 8).padding(.vertical, 5)
                    .frame(maxWidth: .infinity)
                    .background(kTeal.opacity(0.12)).foregroundColor(kTeal).cornerRadius(99)
            }
        }
    }
}
struct RootView: View {
    @StateObject var store = Store()
    var body: some View {
        TabView {
            HomeView().tabItem { Label("首页", systemImage: "house") }
            NavigationStack { RepeatView() }.tabItem { Label("反复学", systemImage: "arrow.triangle.2.circlepath") }
            PracticeView().tabItem { Label("刷题", systemImage: "pencil.and.list.clipboard") }
            EssayView().tabItem { Label("申论", systemImage: "doc.text") }
            MineView().tabItem { Label("我的", systemImage: "person") }
        }
        .environmentObject(store)
        .accentColor(kTeal)
        .fullScreenCover(item: $store.quizCover) { c in
            NavigationStack {
                InstantQuizView(title: c.title, questions: c.questions, passLine: c.passLine,
                                onAnswer: c.onAnswer, onFinish: c.onFinish)
                    .environmentObject(store)
            }
        }
        .task { await store.syncNow() }
    }
}

struct HomeView: View {
    @EnvironmentObject var store: Store
    // CI#137:首屏拆 statsRow/checkinButton/各分区,body 只做拼装
    private var accuracyText: String {
        if store.doneCount == 0 { return "—" }
        let pct: Int = store.rightCount * 100 / max(store.doneCount, 1)
        return "\(pct)%"
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    RoundHeaderCard()
                    statsRow
                    checkinButton
                    TodayTasksView()
                    WeakSpotCard(limit: 5)
                    videoSection
                    courseSection
                    practiceSection
                }.padding().frame(maxWidth: 860).frame(maxWidth: .infinity)
            }
            .navigationTitle("考公学习·反复学")
        }
    }
    private var statsRow: some View {
        HStack(spacing: 12) {
            statCard("已做", "\(store.doneCount) 题")
            statCard("正确率", accuracyText)
            statCard("错题", "\(store.wrong.count) 道")
        }
    }
    private var checkinButton: some View {
        Button(action: { store.checkinToday() }) {
            Text(store.checkedToday ? "今日已打卡 ✓" : "今日打卡")
                .frame(maxWidth: .infinity).padding()
                .background(store.checkedToday ? Color.gray.opacity(0.3) : kTeal)
                .foregroundColor(.white).cornerRadius(12)
        }.disabled(store.checkedToday)
    }
    private var videoSection: some View {
        Group {
            Text("视频与申论").font(.headline)
            homeLink("B站精选视频学习路径（24条）", "play.rectangle", BiliPathView().environmentObject(store))
            homeLink("申论弱项教程（8节）", "pencil.and.list.clipboard", ShenlunTutorialView())
        }
    }
    private var courseSection: some View {
        Group {
            Text("课程与考试").font(.headline)
            homeLink("22课讲解 + 随堂测", "book", LessonListView().environmentObject(store))
            homeLink("模拟考试（120题）", "timer", MockListView().environmentObject(store))
            homeLink("每月时政", "newspaper", ShizhengView().environmentObject(store))
        }
    }
    private var practiceSection: some View {
        Group {
            Text("行测刷题").font(.headline)
            homeLink("行测分类刷题", "list.bullet.indent", CategoryPageView().environmentObject(store))
            Text("题库 39,276 道 · 申论 3,562 道 · 首次下载分片后离线可用")
                .font(.caption).foregroundColor(.secondary)
        }
    }
    func homeLink<D: View>(_ title: String, _ icon: String, _ dest: D) -> some View {
        NavigationLink(destination: dest) {
            HStack {
                Image(systemName: icon).foregroundColor(kTeal).frame(width: 28)
                Text(title).foregroundColor(.primary)
                Spacer()
                Image(systemName: "chevron.right").foregroundColor(.secondary)
            }.padding().background(Color(.secondarySystemBackground)).cornerRadius(12)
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

struct RepeatView: View {
    // 不自带导航容器:tab根由RootView包NavigationStack,避免嵌套导航导致推入页闪退回上一级
    @EnvironmentObject var store: Store
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                RoundHeaderCard()
                TodayTasksView()
                WeakSpotCard(limit: 8)
                reviewCard
                lessonsCard
                essayMockCard
            }.padding().frame(maxWidth: 860).frame(maxWidth: .infinity)
        }.navigationTitle("反复学 · 第\(store.lessonRound)轮")
    }
    // CI#137:reviewCard 拆状态行/复测按钮/错题链接,文案先算成显式String
    private var reviewEmptyText: String {
        if store.reviewQueue.isEmpty {
            return "✓ 复测队列为空:错题改对或假会后会自动排进 1/3/7 天复测。"
        }
        let nextDay: String = store.reviewQueue.map { $0.next }.min() ?? ""
        return "✓ 今天没有到期复测,下一批 \(nextDay) 到期(共\(store.reviewQueue.count)道)。"
    }
    private var wrongLinkText: String {
        let noExp: Int = store.wrong.filter { ($0.exp ?? "").isEmpty }.count
        return "错题本 \(store.wrong.count) 道 · 未写一句话经验 \(noExp) 道 ›"
    }
    private func dueQuestions() -> [QuizQ] {
        var out: [QuizQ] = []
        for r in store.reviewDue {
            var q = QuizQ(key: r.qid, stem: r.stem, options: r.options, answer: r.answer,
                          explain: r.explain, material: r.material, module: r.module, qid: r.qid)
            q.kpId = r.kpId
            out.append(q)
        }
        return out
    }
    var reviewCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("复测与错题闭环").font(.headline)
            reviewStatus
            wrongStatus
        }.padding().frame(maxWidth: .infinity, alignment: .leading)
         .background(Color(.secondarySystemBackground)).cornerRadius(12)
    }
    @ViewBuilder private var reviewStatus: some View {
        if store.reviewDue.isEmpty {
            Text(reviewEmptyText).font(.subheadline).foregroundColor(.secondary)
        } else {
            Text("到期复测 \(store.reviewDue.count) 道 · 队列共 \(store.reviewQueue.count) 道")
                .font(.subheadline)
            Button("开始到期复测(\(store.reviewDue.count) 道)") {
                store.quizCover = QuizCover(title: "到期复测 · 1/3/7天",
                                            questions: dueQuestions())
            }.font(.subheadline.bold()).foregroundColor(kTeal)
        }
    }
    @ViewBuilder private var wrongStatus: some View {
        if store.wrong.isEmpty {
            Text("✓ 错题本已清零。").font(.subheadline).foregroundColor(.secondary)
        } else {
            NavigationLink(destination: WrongCategoryView().environmentObject(store)) {
                Text(wrongLinkText).font(.subheadline.bold()).foregroundColor(kTeal)
            }
        }
    }
    var lessonsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("22课本轮进度 · 掌握轮数").font(.headline)
            if kLessons.isEmpty {
                Text("课程数据加载失败,请重装最新版。").foregroundColor(.red)
            } else {
                ForEach(lessonSequence()) { l in
                    LessonRoundRowView(lesson: l, stateText: lessonStateText(l))
                }
            }
        }.padding().frame(maxWidth: .infinity, alignment: .leading)
         .background(Color(.secondarySystemBackground)).cornerRadius(12)
    }
    func lessonStateText(_ l: Lesson) -> String {
        guard let r = store.lessonProg[l.id], r.attempts > 0 else { return "未学 · \(l.mod)" }
        if store.isRoundPassed(l.id) { return "本轮已过关 · 最高\(r.best)/\(r.total) · 测过\(r.attempts)次" }
        if r.passed { return "历史已过关,本轮待轮回 · 最高\(r.best)/\(r.total)" }
        return "未过关 · 最高\(r.best)/\(r.total) · 过关线\(lessonPassLine(l))"
    }
    // CI#137:essayDueN 原为 ViewBuilder 内 let,移出为显式计算属性
    private var essayLineText: String {
        let today: String = todayString()
        let essayDueN: Int = store.essayDue.filter { $0.due <= today }.count
        if essayDueN > 0 {
            return "申论二稿到期 \(essayDueN) 篇,去底部「申论」页签改。"
        }
        return "申论无到期二稿,按今日任务练小题即可。"
    }
    var essayMockCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("申论与模考").font(.headline)
            Text(essayLineText).font(.subheadline).foregroundColor(.secondary)
            NavigationLink(destination: ShenlunTutorialView()) {
                Text("申论弱项教程(8节) ›").font(.subheadline.bold()).foregroundColor(kTeal)
            }
            lastMockLine
            NavigationLink(destination: MockListView().environmentObject(store)) {
                Text("模拟考试 ›").font(.subheadline.bold()).foregroundColor(kTeal)
            }
            Text("模考只练节奏:超时标记跳过,复盘时间≥做题时间一半。")
                .font(.caption).foregroundColor(.secondary)
        }.padding().frame(maxWidth: .infinity, alignment: .leading)
         .background(Color(.secondarySystemBackground)).cornerRadius(12)
    }
    @ViewBuilder private var lastMockLine: some View {
        if let last = store.mockHistory.last {
            Text("上次模考:\(last.title) \(last.score)/\(last.total)(\(last.day))")
                .font(.subheadline).foregroundColor(.secondary)
        } else {
            Text("还没模考过:先摸底一套定位弱项,不计时也行。")
                .font(.subheadline).foregroundColor(.secondary)
        }
    }
}
// CI#137:22课单行独立View
struct LessonRoundRowView: View {
    @EnvironmentObject var store: Store
    let lesson: Lesson
    let stateText: String
    var body: some View {
        NavigationLink(destination: LessonDetailView(lesson: lesson).environmentObject(store)) {
            rowContent
        }
    }
    private var rowContent: some View {
        HStack(spacing: 8) {
            Text(store.isRoundPassed(lesson.id) ? "✓" : "○")
                .foregroundColor(store.isRoundPassed(lesson.id) ? .green : .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(lesson.id) \(lesson.title)").font(.subheadline).foregroundColor(.primary)
                Text(stateText).font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            if store.passRounds(lesson.id) > 0 {
                Text("掌握\(store.passRounds(lesson.id))轮")
                    .font(.caption2.bold()).foregroundColor(kTeal)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(kTeal.opacity(0.12)).cornerRadius(6)
            }
        }
    }
}

struct PracticeView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                        practiceLink("22课讲解", "book", LessonListView().environmentObject(store))
                        practiceLink("模拟考试", "timer", MockListView().environmentObject(store))
                        practiceLink("每月时政", "newspaper", ShizhengView().environmentObject(store))
                        practiceLink("学习工具", "wrench.and.screwdriver", ToolsView().environmentObject(store))
                    }
                    Text("行测分类").font(.headline).padding(.top, 6)
                    CategoryListView()
                    Text("点大类展开小类，再选入门5题 / 标准10题 / 强化20题，答错自动进错题本")
                        .font(.caption).foregroundColor(.secondary)
                }.padding()
            }.navigationTitle("刷题")
        }
    }
    func practiceLink<D: View>(_ title: String, _ icon: String, _ dest: D) -> some View {
        NavigationLink(destination: dest) {
            HStack(spacing: 8) {
                Image(systemName: icon).foregroundColor(kTeal)
                Text(title).font(.subheadline).foregroundColor(.primary).lineLimit(1)
                Spacer()
            }.padding(.vertical, 14).padding(.horizontal, 12)
             .background(Color(.secondarySystemBackground)).cornerRadius(12)
        }
    }
}

struct CategoryPageView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) { CategoryListView() }.padding()
        }.navigationTitle("行测分类")
    }
}

// 粉笔式大类/小类：一次只展开一个大类，界面不乱
struct CategoryListView: View {
    @EnvironmentObject var store: Store
    @State var openId: String = ""  // 默认全收起,一屏看全大类;点开才展开小类
    @State var openSubId: String = ""  // 第三层练法:一次只展开一个小类(含「全部」),点小类不直接进题
    var body: some View {
        VStack(spacing: 10) {
            ForEach(kFenbiCats) { cat in
                VStack(spacing: 0) {
                    Button(action: { withAnimation { openSubId = ""; openId = openId == cat.id ? "" : cat.id } }) {
                        HStack(spacing: 12) {
                            Image(systemName: cat.icon).foregroundColor(.white)
                                .frame(width: 36, height: 36)
                                .background(kTeal).cornerRadius(10)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(cat.name).font(.headline).foregroundColor(.primary)
                                Text("\(store.doneOfCat(cat.name))/\(cat.count) 道\(store.accText(done: store.doneOfCat(cat.name), right: store.rightOfCat(cat.name)))")
                                    .font(.caption).foregroundColor(.secondary)
                                ProgressView(value: Double(store.doneOfCat(cat.name)), total: Double(max(cat.count, 1)))
                                    .accentColor(kTeal)
                            }
                            Spacer()
                            Image(systemName: openId == cat.id ? "chevron.up" : "chevron.down")
                                .foregroundColor(.secondary)
                        }.padding(14)
                    }
                    if openId == cat.id {
                        let allKey = cat.name + "/__all__"
                        Divider().padding(.leading, 62)
                        Button(action: { withAnimation { openSubId = openSubId == allKey ? "" : allKey } }) {
                            subRow("全部", done: store.doneOfCat(cat.name), count: cat.count, bold: true,
                                   right: store.rightOfCat(cat.name), expanded: openSubId == allKey)
                        }.buttonStyle(.plain)
                        if openSubId == allKey {
                            tierRow(catKey: cat.name, title: cat.name,
                                    done: store.doneOfCat(cat.name), right: store.rightOfCat(cat.name))
                        }
                        ForEach(cat.subs) { sub in
                            let key = cat.name + "/" + sub.name
                            Divider().padding(.leading, 62)
                            Button(action: { withAnimation { openSubId = openSubId == key ? "" : key } }) {
                                subRow(sub.name, done: store.doneOf(key), count: sub.count, bold: false,
                                       right: store.rightByMod[key] ?? 0, expanded: openSubId == key)
                            }.buttonStyle(.plain)
                            if openSubId == key {
                                tierRow(catKey: key, title: sub.name,
                                        done: store.doneOf(key), right: store.rightByMod[key] ?? 0)
                            }
                        }
                    }
                }
                .background(Color(.secondarySystemBackground)).cornerRadius(14)
            }
        }
    }
    // 第三层:练法三档 + 一句建议(按该小类 done/right)
    func tierRow(catKey: String, title: String, done: Int, right: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tierAdvice(done: done, right: right))
                .font(.caption).foregroundColor(.secondary)
            HStack(spacing: 8) {
                tierLink(catKey: catKey, title: title, label: "入门", count: 5)
                tierLink(catKey: catKey, title: title, label: "标准", count: 10)
                tierLink(catKey: catKey, title: title, label: "强化", count: 20)
            }
        }.padding(.leading, 62).padding(.trailing, 14).padding(.bottom, 12)
    }
    func tierLink(catKey: String, title: String, label: String, count: Int) -> some View {
        NavigationLink(destination: QuizView(catKey: catKey, title: "\(title) · \(label)\(count)题", count: count).environmentObject(store)) {
            VStack(spacing: 2) {
                Text(label).font(.subheadline.bold())
                Text("\(count)题").font(.caption)
            }.frame(maxWidth: .infinity).padding(.vertical, 10)
             .background(kTeal.opacity(0.12)).foregroundColor(kTeal).cornerRadius(10)
        }
    }
    func tierAdvice(done: Int, right: Int) -> String {
        if done == 0 { return "还没做过这一类：建议先从入门5题摸底。" }
        let acc = min(100, right * 100 / max(done, 1))
        if acc < 60 { return "目前正确率 \(acc)%：建议先回看对应课程，再做入门5题巩固。" }
        if acc < 80 { return "目前正确率 \(acc)%：建议用标准10题稳住，再强化。" }
        return "目前正确率 \(acc)%：状态不错，可直接强化20题。"
    }
    func subRow(_ name: String, done: Int, count: Int, bold: Bool, right: Int = 0, expanded: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(name).foregroundColor(.primary)
                    .font(bold ? .subheadline.bold() : .subheadline)
                Spacer()
                Text("\(done)/\(count)\(store.accText(done: done, right: right))").font(.caption).foregroundColor(.secondary)
                Image(systemName: expanded ? "chevron.down" : "chevron.right").font(.caption).foregroundColor(.secondary)
            }
            if done > 0 { ProgressView(value: Double(done), total: Double(max(count, 1))).accentColor(kTeal) }
        }.padding(.leading, 62).padding(.trailing, 14).padding(.vertical, 10)
    }
}

struct QuizView: View {
    let catKey: String
    let title: String
    var count: Int = 10
    var onFinish: ((Int, Int) -> Void)? = nil
    @State var startAt = Date()
    @State var times: [Int] = []
    @State var reportedFinish = false
    @EnvironmentObject var store: Store
    @State var questions: [Question] = []
    @State var idx = 0
    @State var picked: Int? = nil
    @State var score = 0
    @State var loading = true
    @State var error: String? = nil
    @State var finished = false
    // 答题中不写store(@Published变化会让祖先页重建、导航弹回上一级,
    // 与InstantQuizView同因):先缓冲,离开本页/再来一组时一次性落盘
    @State var pending: [(Question, Bool, Int)] = [] // 含每题秒数,落盘判假会
    @State var pendingErr: [Int: String] = [:]
    @State var pickedErr: String? = nil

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
                        Text("练后小报告：正确率 \(questions.isEmpty ? 0 : score * 100 / questions.count)% · 总用时 \(times.reduce(0, +)) 秒 · 平均 \(times.isEmpty ? 0 : times.reduce(0, +) / times.count) 秒/题 · 错题 \(questions.count - score) 道已进错题本")
                            .font(.subheadline).foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                        Button("再来一组") { Task { await load() } }
                            .padding().frame(maxWidth: .infinity)
                            .background(kTeal).foregroundColor(.white).cornerRadius(12)
                    }.padding(.top, 60)
                } else if questions.isEmpty {
                    Text("这一组没有题，先去刷题或收藏几道再来。").foregroundColor(.secondary)
                        .frame(maxWidth: .infinity).padding(.top, 60)
                } else if idx < questions.count {
                    let q = questions[idx]
                    HStack {
                        Text("第 \(idx + 1)/\(questions.count) 题")
                            .font(.caption).foregroundColor(.secondary)
                        Spacer()
                        Text("已对 \(score)").font(.caption).foregroundColor(kTeal)
                        Button(store.autoNext ? "答对自动下一题·开" : "答对自动下一题·关") { store.setAutoNext(!store.autoNext) }
                            .font(.caption2).foregroundColor(.secondary)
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
                    if picked != nil { FavNoteBar(q: QuizQ(question: q, module: catKey == "__daily__" ? "每日一练" : catKey)) }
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
                    if picked == nil {
                        Button("题目有误，标记并跳过") { reportBad(q) }
                            .font(.caption).foregroundColor(.secondary)
                    }
                    if picked != nil {
                        if let w = q.w, !w.isEmpty {
                            DisclosureGroup("解析（点开看）") {
                                RichText(html: w, font: .subheadline).padding(.top, 6)
                            }.font(.subheadline).padding().background(Color(.secondarySystemBackground)).cornerRadius(12)
                        }
                        if picked != q.a {
                            ErrTagRow(selected: $pickedErr)
                        } else if let t = times.last, t > timeLimitSecs(catKey) {
                            Text("⚠️ 答对但超时（\(t)秒），算「假会」：已排进 1/3/7 天复测。")
                                .font(.subheadline).foregroundColor(.orange)
                                .padding().background(Color.orange.opacity(0.12)).cornerRadius(12)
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
        .navigationTitle(title)
        .task { if questions.isEmpty { await load() } }
        .onDisappear { flushPending() }
    }
    func flushPending() {
        if pending.isEmpty && !finished { return }
        for (q, ok, secs) in pending {
            store.record(module: catKey == "__daily__" ? "每日一练" : catKey, q: q, correct: ok, secs: secs)
            if !ok, let code = pendingErr[q.id] { store.tagErr(qid: q.id, code: code) }
        }
        pending = []; pendingErr = [:]
        if finished && !reportedFinish { reportedFinish = true; onFinish?(score, questions.count) }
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
        times.append(max(1, Int(Date().timeIntervalSince(startAt))))
        pending.append((q, ok, times.last ?? 0))
        pickedErr = nil
        if ok && store.autoNext {
            let at = idx
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { if idx == at && picked != nil { next() } }
        }
    }
    func reportBad(_ q: Question) {
        var bad = UserDefaults.standard.array(forKey: "native.badQuestions") as? [Int] ?? []
        if !bad.contains(q.id) { bad.append(q.id) }
        UserDefaults.standard.set(bad, forKey: "native.badQuestions")
        next()
    }
    func next() {
        if let code = pickedErr, idx < questions.count { pendingErr[questions[idx].id] = code }
        pickedErr = nil
        picked = nil
        startAt = Date()
        if idx + 1 >= questions.count {
            finished = true // 落盘+onFinish延到离开本页(flushPending),完成页不被store变化弹走
        } else { idx += 1 }
    }
    func load() async {
        flushPending()
        loading = true; error = nil; finished = false; idx = 0; score = 0; picked = nil; times = []; reportedFinish = false; startAt = Date()
        do {
            let data = try await store.fetchData("fenbi-categories.json")
            let fenbi = try JSONDecoder().decode(FenbiIndex.self, from: data)
            var byChunk: [String: Set<Int>] = [:]
            for (key, chunks) in fenbi.index where catKey == "__daily__" || key == catKey || key.hasPrefix(catKey + "/") {
                for (chunk, ids) in chunks { byChunk[chunk, default: []].formUnion(ids) }
            }
            guard !byChunk.isEmpty else {
                throw NSError(domain: "kaogong", code: 3, userInfo: [NSLocalizedDescriptionKey: "分类索引为空，请重试"])
            }
            var pool: [Question] = []
            var tried = Set<String>()
            while pool.count < count && tried.count < min(byChunk.count, max(4, count / 5)) {
                // 按小类题量加权抽分片，避免小分片反复命中
                let entries = byChunk.filter { !tried.contains($0.key) }
                let totalW = entries.values.reduce(0) { $0 + $1.count }
                var r = Int.random(in: 0..<max(totalW, 1))
                var chunk = entries.keys.first!
                for (c, ids) in entries { if r < ids.count { chunk = c; break }; r -= ids.count }
                tried.insert(chunk)
                let chunkData = try await store.fetchData(chunk)
                let all = try JSONDecoder().decode([Question].self, from: chunkData)
                let want = byChunk[chunk] ?? []
                pool += all.filter { want.contains($0.id) && $0.o.count >= 2 && $0.a >= 0 && $0.a < $0.o.count && !$0.s.isEmpty }
            }
            questions = Array(pool.shuffled().prefix(count))
            store.preload(Array(byChunk.keys.filter { !tried.contains($0) && !store.cached($0) }.prefix(2))) // 预加载下一组分片
            if questions.isEmpty { throw NSError(domain: "kaogong", code: 2, userInfo: [NSLocalizedDescriptionKey: "该分类暂无可用题目，请重试"]) }
            loading = false
        } catch {
            self.error = error.localizedDescription; loading = false
        }
    }
}

// MARK: - 学习工具（补齐网页版：每日一练/自定义组卷/弱项/遗忘复习/背题/资料库/申论素材/成语/收藏重练）
struct TargetExportView: View {
    @EnvironmentObject var store: Store
    @AppStorage("native.targetXz") var targetXz = 65
    @AppStorage("native.targetSl") var targetSl = 60
    @State var hint = ""
    var body: some View {
        Stepper("行测目标分：\(targetXz)", value: $targetXz, in: 0...100)
        Stepper("申论目标分：\(targetSl)", value: $targetSl, in: 0...100)
        Button("导出进度摘要（复制）") {
            let text = "考公学习·反复学 第\(store.lessonRound)轮 本轮过关\(store.roundPassedCount)/22 历史过关\(store.historyPassedCount)/22 红标\(store.redSpotCount) 已做\(store.doneCount)题 正确\(store.rightCount) 错题\(store.wrong.count) 待复测\(store.reviewQueue.count) 收藏\(store.fav.count) 打卡\(store.checkins.count)天 模考\(store.mockHistory.count)次 目标行测\(targetXz)/申论\(targetSl)"
            UIPasteboard.general.string = text
            hint = "已复制，可粘贴保存或分享。"
        }.foregroundColor(kTeal)
        if !hint.isEmpty { Text(hint).font(.caption).foregroundColor(.secondary) }
    }
}

struct ToolsView: View {
    @EnvironmentObject var store: Store
    @AppStorage("native.dailyDay") var dailyDay = ""
    @AppStorage("native.dailyScore") var dailyScore = ""
    @State var offlineHint = ""
    // 进入时快照题目:isActive常驻链接,答题改store不再重建destination跳题/空白
    var body: some View {
        List {
            Section(header: Text("练")) {
                NavigationLink(destination: DailyView().environmentObject(store)) {
                    Label(dailyDay == todayString() ? "每日一练（今日已做 \(dailyScore)）" : "每日一练（10 道混合）", systemImage: "sun.max")
                }
                NavigationLink(destination: CustomQuizView().environmentObject(store)) {
                    Label("自定义组卷", systemImage: "slider.horizontal.3")
                }
                NavigationLink(destination: WeakView().environmentObject(store)) {
                    Label("弱项诊断与练习", systemImage: "chart.line.downtrend.xyaxis")
                }
                Button(action: {
                    let qs = store.wrong.shuffled().prefix(20).map { QuizQ(wrong: $0) }
                    store.quizCover = QuizCover(title: "遗忘复习 · 错题重练", questions: qs,
                        onAnswer: { q, ok in
                            store.recordQuizQ(q, correct: ok)
                            if ok, let w = store.wrong.first(where: { $0.qid == q.key }) {
                                store.removeWrong(w)
                            }
                        })
                }) {
                    Label("遗忘复习 · 错题重练（\(store.wrong.count) 道，答对移出）", systemImage: "arrow.counterclockwise")
                }
                NavigationLink(destination: ReciteView().environmentObject(store)) {
                    Label("背题模式（错题+收藏）", systemImage: "eye")
                }
                Button(action: {
                    store.quizCover = QuizCover(title: "收藏重练",
                        questions: store.fav.shuffled().prefix(20).map { QuizQ(fav: $0) })
                }) {
                    Label("收藏重练（\(store.fav.count) 道）", systemImage: "star")
                }
            }
            Section(header: Text("资料")) {
                NavigationLink(destination: BiliPathView().environmentObject(store)) {
                    Label("B站精选视频学习路径（24 条）", systemImage: "play.rectangle")
                }
                NavigationLink(destination: ShenlunTutorialView()) {
                    Label("申论弱项教程（8 节）", systemImage: "pencil.and.list.clipboard")
                }
                NavigationLink(destination: StudyPackView(title: "公共基础知识速记", intro: "五模块50张速记卡+自编小测30题+21天打卡。事业单位/三支一扶/社区工作者公基，也作公务员常识补充。原创整理，只借分类结构。", sections: kGongjiPack)) {
                    Label("公共基础知识速记（五模块）", systemImage: "list.bullet.rectangle")
                }
                NavigationLink(destination: StudyPackView(title: "事业单位面试结构化", intro: "四类题型框架+8道自编例题逐字稿+7天计划+考场清单。记答题顺序，不背句子。原创整理，只借题型结构。", sections: kInterviewPack)) {
                    Label("事业单位面试结构化模板", systemImage: "person.2.wave.2")
                }
                NavigationLink(destination: ResourcesView().environmentObject(store)) {
                    Label("资料库（40 条）", systemImage: "books.vertical")
                }
                NavigationLink(destination: MaterialsView().environmentObject(store)) {
                    Label("申论素材库（40 条）", systemImage: "quote.bubble")
                }
                NavigationLink(destination: CiyuView().environmentObject(store)) {
                    Label("成语词语手册", systemImage: "text.book.closed")
                }
                NavigationLink(destination: SiyiluView().environmentObject(store)) {
                    Label("解题思路库（200 条）", systemImage: "lightbulb")
                }
            }
            Section(header: Text("离线")) {
                Button("下载离线索引（分类/资料/素材/成语）") {
                    Task {
                        var ok = 0
                        for f in ["fenbi-categories.json", "ziliaoku.json", "essay-materials.json", "ciyu.json"] {
                            if (try? await store.fetchData(f)) != nil { ok += 1 }
                        }
                        offlineHint = "已缓存 \(ok)/4 个索引，题库分片刷到哪下到哪，之后离线可用。"
                    }
                }.foregroundColor(kTeal)
                if !offlineHint.isEmpty { Text(offlineHint).font(.caption).foregroundColor(.secondary) }
            }
        }.navigationTitle("学习工具")
    }
}

struct DailyView: View {
    @EnvironmentObject var store: Store
    @AppStorage("native.dailyDay") var dailyDay = ""
    @AppStorage("native.dailyScore") var dailyScore = ""
    var body: some View {
        QuizView(catKey: "__daily__", title: "每日一练", count: 10, onFinish: { score, total in
            dailyDay = todayString(); dailyScore = "\(score)/\(total)"
            store.checkinToday()
        }).environmentObject(store)
    }
}

struct CustomQuizView: View {
    @EnvironmentObject var store: Store
    @State var cat = "政治理论"
    @State var n = 20
    var body: some View {
        Form {
            Section(header: Text("选大类")) {
                ForEach(kFenbiCats) { c in
                    Button(action: { cat = c.name }) {
                        HStack {
                            Text(c.name).foregroundColor(.primary)
                            Spacer()
                            if cat == c.name { Image(systemName: "checkmark").foregroundColor(kTeal) }
                        }
                    }
                }
            }
            Section(header: Text("题量")) {
                Picker("题量", selection: $n) {
                    Text("10 题").tag(10); Text("20 题").tag(20); Text("30 题").tag(30)
                }.pickerStyle(.segmented)
            }
            Section {
                NavigationLink(destination: QuizView(catKey: cat, title: "自定义组卷 · \(cat)", count: n).environmentObject(store)) {
                    Text("开始组卷（\(cat) · \(n) 题）").foregroundColor(kTeal).bold()
                }
            }
        }.navigationTitle("自定义组卷")
    }
}

struct WeakView: View {
    @EnvironmentObject var store: Store
    var rows: [(String, Int, Int)] {
        kFenbiCats.map { c in
            let wrong = store.wrong.filter { $0.module == c.name || $0.module.hasPrefix(c.name + "/") }.count
            return (c.name, store.doneOfCat(c.name), wrong)
        }.sorted { $0.2 > $1.2 }
    }
    var body: some View {
        List {
            Section(header: Text("按错题数排序，点大类直接练")) {
                ForEach(rows, id: \.0) { r in
                    NavigationLink(destination: QuizView(catKey: r.0, title: "弱项练习 · \(r.0)").environmentObject(store)) {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(r.0)
                                Text("已做 \(r.1) 题").font(.caption).foregroundColor(.secondary)
                            }
                            Spacer()
                            Text("错题 \(r.2)").foregroundColor(r.2 > 0 ? .red : .secondary)
                        }
                    }
                }
            }
            if store.wrong.isEmpty {
                Text("暂无错题数据，先去分类刷题，弱项会自动排出来。")
                    .font(.caption).foregroundColor(.secondary)
            }
        }.navigationTitle("弱项诊断")
    }
}

struct ReciteView: View {
    @EnvironmentObject var store: Store
    @State var idx = 0
    @State var revealed = false
    var pool: [QuizQ] {
        store.wrong.map { QuizQ(wrong: $0) } + store.fav.map { QuizQ(fav: $0) }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if pool.isEmpty {
                    Text("暂无错题或收藏，先刷题积累再来背。").foregroundColor(.secondary)
                        .padding(.top, 60)
                } else {
                    let q = pool[min(idx, pool.count - 1)]
                    Text("\(min(idx, pool.count - 1) + 1)/\(pool.count) · \(q.module)")
                        .font(.caption).foregroundColor(.secondary)
                    if let mat = q.material, !mat.isEmpty { RichText(html: mat, font: .subheadline) }
                    RichText(html: q.stem)
                    ForEach(Array(q.options.enumerated()), id: \.offset) { i, opt in
                        HStack(alignment: .top) {
                            Text(["A","B","C","D","E","F","G","H"][min(i, 7)]).bold()
                            RichText(html: opt)
                            Spacer()
                            if revealed && i == q.answer {
                                Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                            }
                        }.padding()
                         .background(revealed && i == q.answer ? Color.green.opacity(0.18) : Color(.secondarySystemBackground))
                         .cornerRadius(12)
                    }
                    if revealed && !q.explain.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("解析").font(.headline).foregroundColor(kTeal)
                            RichText(html: q.explain, font: .subheadline)
                        }.padding().background(Color(.secondarySystemBackground)).cornerRadius(12)
                    }
                    Button(revealed ? "下一题" : "看答案") {
                        if revealed { revealed = false; idx = (idx + 1) % pool.count }
                        else { revealed = true }
                    }.frame(maxWidth: .infinity).padding()
                     .background(kTeal).foregroundColor(.white).cornerRadius(12)
                    Text("背题不计成绩、不进错题本，先想再看答案。")
                        .font(.caption).foregroundColor(.secondary)
                }
            }.padding()
        }.navigationTitle("背题模式")
    }
}

// B站精选视频学习路径(2026-12-17):24条外链,数据同 data/bilibili-path.json,内置保离线
struct BiliVideo: Identifiable { let n: Int; let bv: String; let title: String; let up: String; let url: String; let cat: String; let summary: String; var id: String { bv } }
struct BiliGroup: Identifiable { let name: String; let goal: String; let items: [BiliVideo]; var id: String { name } }
let kBiliGroups: [BiliGroup] = [
    .init(name: "模块1 · 零基础总览", goal: "先摸清行测+申论全貌，再分模块学", items: [
        .init(n: 1, bv: "BV1Jm6eYgEdf", title: "（允许白嫖）一套可能是B站最系统的公务员考试教程| 零基础考公基础学习网课 | 行测+申论合集精讲 | 国考、省考通用 | 考公知识点、技巧讲解", up: "白衣染i霜华", url: "https://www.bilibili.com/video/BV1Jm6eYgEdf/", cat: "言语理解与表达", summary: "126集全模块系统课，言语部分包括中心理解高频考点、曲线救国法、选项区分，以及逻辑填空高频考点与词语专项，播放量15.1万。通用方法：中心理解题先抓关联词与主题词、区分文段结构；逻辑填空先分析语境逻辑关系再辨析词语。易错点是把选项当文段主旨、凭第一印象选成语。适合零基础按顺序打基础，单看言语部分即可，不必一次刷完全部126集。"),
    ]),
    .init(name: "模块2 · 判断推理", goal: "图推→逻辑→类比→定义→立体，欧阳疯打底再刷题", items: [
        .init(n: 2, bv: "BV1KYLS6ZECn", title: "2小时搞定图形推理（位置类+样式类+属性类+数量类）", up: "公考欧阳疯", url: "https://www.bilibili.com/video/BV1KYLS6ZECn/", cat: "判断推理", summary: "合集《7小时带你学完判断推理》第1集，1个半小时讲完图形推理四大高频考点：位置类、样式类、属性类、数量类，UP主不卖课不引流、纯公益分享，8.3万播放。通用方法：先定性（曲直、对称、开闭）再定量（点线面角素），位置类想平移旋转翻转。易错点是见图就数数、不先判断考法，难题恋战拖时间。适合图推零基础先立框架，再配合刷题巩固。"),
        .init(n: 3, bv: "BV1soLU6pEcR", title: "2小时搞定逻辑判断（翻译推理、真假推理、组合排列、相似结构）", up: "公考欧阳疯", url: "https://www.bilibili.com/video/BV1soLU6pEcR/", cat: "判断推理", summary: "同一合集第4集，1个多小时讲逻辑判断四大模块：翻译推理、真假推理、组合排列、相似结构，11.5万播放。通用方法：翻译推理先画符号再推导，真假推理找矛盾与反对关系，组合排列用排除法与代入法，相似结构抓论证结构对应。易错点是翻译符号画错、排列题硬推不代入。适合逻辑判断想系统过一遍的考生。"),
        .init(n: 4, bv: "BV13rLU6eESj", title: "2小时搞定逻辑推理（加强论证、削弱论证、解释说明、归纳推理）", up: "公考欧阳疯", url: "https://www.bilibili.com/video/BV13rLU6eESj/", cat: "判断推理", summary: "同一合集第5集，1个半小时讲加强论证、削弱论证、解释说明、归纳推理四种论证题，3.8万播放。通用方法：先找论点论据、辨明论证结构，再看选项是搭桥还是拆桥；削弱题优先找因果倒置与另有他因，归纳题只选“可能”不选“必然”。易错点是没读清论点就看选项、把无关项当削弱。适合论证题正确率不稳时系统过一遍。"),
        .init(n: 5, bv: "BV1JTLS61EVj", title: "1小时搞定类比推理", up: "公考欧阳疯", url: "https://www.bilibili.com/video/BV1JTLS61EVj/", cat: "判断推理", summary: "同一合集第3集，56分钟讲完类比推理四大题型：外延关系、内涵关系、语义关系、语法关系，4.5万播放。通用方法：先判词项间的关系类型（种属、并列、对应），再用造句法验证选项，语义题抓感情色彩与程度轻重。易错点是只看表面词义、忽视二级辨析。适合类比推理想快速成体系的考生，1小时看完就能上手刷题。"),
        .init(n: 6, bv: "BV1QPLD6iEwF", title: "1 小时搞定定义判断", up: "公考欧阳疯", url: "https://www.bilibili.com/video/BV1QPLD6iEwF/", cat: "判断推理", summary: "判断推理最后一块拼图，仅 34 分钟、性价比最高。"),
        .init(n: 7, bv: "BV15jLS6zE6f", title: "图形推理：折叠、拼合、截面、视图", up: "公考欧阳疯", url: "https://www.bilibili.com/video/BV15jLS6zE6f/", cat: "判断推理", summary: "补上必看图推课之外的立体题短板：折叠、视图、截面、拼合一次讲全。"),
        .init(n: 8, bv: "BV12ujR6kEUH", title: "以练代背，夯实基础(一)", up: "超格刘义恒", url: "https://www.bilibili.com/video/BV12ujR6kEUH/", cat: "判断推理", summary: "刘义恒图推刷题合集第1集（共14集、256.2万播放），54分钟练10道题，边练边背思维导图，专攻考试最高频考点，66.2万播放。通用方法：每道题先想考法再动手，练完对照导图复盘规律，定性定量位置立体四类轮换练。易错点是只看答案不复盘、刷题不归纳。适合跟完图推理论课后，用每天10题把框架练成条件反射。"),
        .init(n: 9, bv: "BV1JLqzBKEMW", title: "26省考海海刷判断推理〔图推刷题1〕", up: "相小兮", url: "https://www.bilibili.com/video/BV1JLqzBKEMW/", cat: "判断推理", summary: "本期是26省考图推刷题合集，给出四组共40道题的答案，并附一套图推方法框架：定性看曲直、对称、开闭，定量数点线面角素，位置想平移旋转翻转，立体看展开图与截面；汉字题先按汉字本身想笔画偏旁，再按图形想线条与封闭区域。易错点是单题恋战拖垮整体时间，作者建议先用几分钟拿下简单题，难题留到涂卡时再看。该视频发布不久，播放量尚低。"),
    ]),
    .init(name: "模块3 · 言语理解", goal: "系统课打底，复盘课学错题怎么复盘", items: [
        .init(n: 10, bv: "BV1dqhi6rEJB", title: "（已完结）（适用于：公务员考试 行测/申论 学科 国考 省考 事业单位 选调生 三支一扶 多省联考）上岸村加油杯", up: "上岸村张弓言语", url: "https://www.bilibili.com/video/BV1dqhi6rEJB/", cat: "言语理解与表达", summary: "本合集把2025、2026两年的选词填空真题按首字母分成13节、每节上下两讲系统串讲，是UP主十余年教学精华的免费公益课。逻辑填空的通用方法是先看语境找逻辑对应（转折、递进、并列、解释说明），再辨词语（含义侧重、程度轻重、感情色彩、固定搭配），最后结合文段整体验证。易错点是只凭语感选词、忽视前后呼应的提示词。建议按顺序跟练，把高频实词成语的辨析积累成自己的词表。"),
        .init(n: 11, bv: "BV1MEME6pE37", title: "言语复盘完整教学：错题复盘方法", up: "上岸村张弓言语", url: "https://www.bilibili.com/video/BV1MEME6pE37/", cat: "言语理解与表达", summary: "专讲言语错题复盘方法，帮突破正确率瓶颈，7 分钟短课，时间性价比高。"),
    ]),
    .init(name: "模块4 · 数量与资料", goal: "数量抓工程等高频，资料先速算再深度复盘", items: [
        .init(n: 12, bv: "BV13kTYzEELa", title: "数量关系——工程混合", up: "公考夏老师", url: "https://www.bilibili.com/video/BV13kTYzEELa/", cat: "数量关系", summary: "1分多钟的口诀短视频，讲工程问题中合作时间的判断口诀：甲乙合作用时介于两甲和两乙之间。通用方法：工程问题先设工作总量为1或取效率的最小公倍数赋值，再用“工作量÷效率和=合作时间”求解；合作时间一定比单独最快的人更短、比单独最慢的人更快。易错点是把合作时间误算成两人时间相加或直接取平均。适合当作工程问题的速记口诀，配合题库练几道合作题巩固。"),
        .init(n: 13, bv: "BV1i66pBREja", title: "7分钟全对？数量复盘这样才对！第9季模考，全是母题！！！", up: "灰兔", url: "https://www.bilibili.com/video/BV1i66pBREja", cat: "数量关系", summary: "以粉笔模考大赛第九季数量关系全题为素材复盘，播放量4.6万，定位是15年数量名师的秒杀讲解：拒绝硬算，强调用数字特性、倍数整除、代入排除等方法40秒左右解一题。通用要点：先看选项找整除与倍数特征，能代入验证就不列方程；工程、行程、排列组合等母题要先认题型再套方法。易错点是每题都列方程死算、不会用选项反推。适合有基础后跟练提速。"),
        .init(n: 14, bv: "BV1pXnwz7EXX", title: "资料分析——5种速算方法", up: "公考夏老师", url: "https://www.bilibili.com/video/BV1pXnwz7EXX", cat: "资料分析", summary: "UP主的资料速算短视频，简介只有“资料速算学会这5种方法就够了”，同系列还覆盖截位直除、百化分、错位加减、差分法、增长量速算等。通用方法：先看选项差距定精度，差距大可截位估算，差距小再精算；百分数先化成常用分数（如1/7约等于14.3%）；比大小用差分法或直除首位。易错点是不看选项直接硬算、基期与现期公式混用。适合资料入门后当作速算工具箱逐个练熟。"),
        .init(n: 15, bv: "BV1yCpM6sEnE", title: "花生资料分析2小时深度复盘", up: "阳兮", url: "https://www.bilibili.com/video/BV1yCpM6sEnE", cat: "资料分析", summary: "2小时复盘花生十三资料分析全部考点，播放量4.7万，简介明确说不只讲知识点，也讲学习的侧重点与方法选择；合集另有提速篇，包括识别题型、找数、速算技巧大全、分析优化与误差分析。通用方法：先读题干定考点再去材料找数，基期量用现期除以（1+增长率），增长量用现期乘增长率再除以（1+增长率），比重与平均数注意两期比较的方向。易错点是找错统计口径、把同比当环比。适合学过一遍资料后来系统梳理。"),
    ]),
    .init(name: "模块5 · 常识与政治", goal: "半月谈系统过，李梦娇口诀磨耳朵", items: [
        .init(n: 16, bv: "BV1AT4y1B7xb", title: "半月谈讲常识", up: "半月谈公考", url: "https://www.bilibili.com/video/BV1AT4y1B7xb/", cat: "常识判断", summary: "半月谈官方账号的常识课，10集：政治常识5集、历史常识2集、地理常识2集、文学常识1集，每集约50分钟，88.7万播放。通用方法：按专题系统学，政治先抓理论考点，历史地理文学按高频考点串讲，学完一集做一组常识题。注意政治常识部分是2022年录制，时政考点以最新为准。适合常识想系统补基础的考生，每天一集慢慢过。"),
        .init(n: 17, bv: "BV1DY41167T9", title: "常识速记口诀88条-中共党史", up: "公考李梦娇", url: "https://www.bilibili.com/video/BV1DY41167T9/", cat: "常识判断", summary: "《常识速记口诀88条》的党史部分，84.4万播放。通用方法：党史按时间线成串记，会议、决议、转折点用口诀定位年代，再串政策与人物；先记大事件顺序，再补细节。易错点是年代混淆、会议与决议张冠李戴。适合党史零散记不住时跟着口诀过一遍，再配合题库里的常识题巩固。"),
        .init(n: 18, bv: "BV1Q58BzHE5y", title: "考公考编必看 | 李梦娇常识速记口诀88条", up: "公考李梦娇", url: "https://www.bilibili.com/video/BV1Q58BzHE5y/", cat: "常识判断", summary: "李梦娇《常识速记口诀88条》的地理部分（口诀85-88），127.6万播放，视频会随88条持续更新。通用方法：地理按中国地理、世界地理、自然地理成串记，山脉、河流、气候用口诀带背，边唱边记比干背快。易错点是孤立背知识点、经纬度与气候带张冠李戴。适合常识地理薄弱时集中背一遍，睡前磨耳朵效果更好。"),
        .init(n: 19, bv: "BV1SWtA6hEFp", title: "文学科技常识六", up: "公考李梦娇", url: "https://www.bilibili.com/video/BV1SWtA6hEFp/", cat: "常识判断", summary: "文学常识快问快答，针对日常耳熟能详却极易踩坑的文学知识点做自测。UP主有15年公考从业经验，主编《常识速记口诀88条》《常识9大绝技》。通用方法：常识重在平时积累，文学部分按朝代、作家、作品、体裁成串记忆，科技部分抓高频概念与生活应用；做题先排除明显错误项。易错点是把相似作家作品张冠李戴、凭印象作答。建议搭配她的口诀课成体系背诵。"),
        .init(n: 20, bv: "BV1P7411z7DH", title: "历史朝代口诀歌", up: "公考李梦娇", url: "https://www.bilibili.com/video/BV1P7411z7DH/", cat: "常识判断", summary: "一首歌唱完中国历史朝代顺序，63.1万播放，UP主说“上万小伙伴反映考场上直接秒杀真题”。通用方法：先会唱朝代顺序，再往每个朝代里填代表人物、事件与制度；朝代歌解决“先后顺序”，细节靠题库补。易错点是只会唱不会用、朝代与事件对不上号。适合历史朝代顺序总记混时背下来，一劳永逸。"),
        .init(n: 21, bv: "BV1rBm8YLEAT", title: "挑战国考常识问答：3 分钟快问快答", up: "公考李梦娇", url: "https://www.bilibili.com/video/BV1rBm8YLEAT/", cat: "常识判断", summary: "3 分钟快问快答自测，98 万播放验证过的考前查漏，碎片时间就能测出常识盲区。"),
    ]),
    .init(name: "模块6 · 申论", goal: "先一口气学完框架，再大作文带写", items: [
        .init(n: 22, bv: "BV1f8bH6AEjf", title: "2027凌霄申论 - 一口气学完系列课（超快！超干！超短！）", up: "凌霄申论", url: "https://www.bilibili.com/video/BV1f8bH6AEjf", cat: "", summary: "17集系列课，按题型分讲底层心法、问题类、对策类、问题对策类、意义类、经验启示类、原因类、综合分析类，以及公文概括、宣传、方案、短评，另有直播批改。通用方法：小题先按问题、原因、对策、意义等要素拆分材料要点，再按题干要求组织答案；大作文先立意后列提纲。易错点是抄材料不加工、要点遗漏。注意UP主深耕广东申论，河南考生学小题方法通用，大作文注意结合本省考情。"),
        .init(n: 23, bv: "BV1g9pX64E7A", title: "申论大作文彻底学明白", up: "凌霄申论", url: "https://www.bilibili.com/video/BV1g9pX64E7A/", cat: "", summary: "补 17 集系列课缺的大作文专集：找准主题当下立意、中心论点、分论点、标题 + 开头 + 结尾、论证，全流程。"),
        .init(n: 24, bv: "BV1JbmyYUEpn", title: "2024年国考（行政执法）大作文带写", up: "公考学姐李悟gift", url: "https://www.bilibili.com/video/BV1JbmyYUEpn", cat: "", summary: "带写2024年国考行政执法卷大作文，题干与材料5全文附在简介中，围绕执法工作的“力、理、利”立意，1000至1200字。通用方法：大作文先从材料提炼核心立意，确立总论点与分论点，分论点之间讲清逻辑关系，每段做到论点、论据、分析齐全。易错点是偏离“力理利”这个题眼、空喊口号没有执法实例支撑。适合申论有基础后跟写一篇，再对照修改。"),
    ]),
]
struct BiliPathView: View {
    @EnvironmentObject var store: Store
    @AppStorage("native.biliWatched") var watchedRaw = ""
    var watched: Set<String> { Set(watchedRaw.split(separator: ",").map(String.init)) }
    func toggle(_ bv: String) {
        var w = watched
        if w.contains(bv) { w.remove(bv) } else { w.insert(bv) }
        watchedRaw = w.sorted().joined(separator: ",")
    }
    var body: some View {
        List {
            Section {
                Text("按顺序看：先看视频学方法，再回 App 练对应题。只做外链跳转，去 B 站看原视频，不下载、不内嵌播放。已看 \(watched.count)/24")
                    .font(.caption).foregroundColor(.secondary)
            }
            ForEach(kBiliGroups) { stage in
                Section(header: VStack(alignment: .leading, spacing: 2) {
                    Text(stage.name)
                    Text(stage.goal).font(.caption2).foregroundColor(.secondary)
                }) {
                    ForEach(stage.items) { v in
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(v.n). \(v.title)").font(.subheadline).bold()
                            Text("UP主：\(v.up)").font(.caption).foregroundColor(.secondary)
                            Text(v.summary).font(.caption).foregroundColor(.secondary).lineLimit(3)
                            HStack(spacing: 14) {
                                if let url = URL(string: v.url) {
                                    Link("去B站看 ↗", destination: url).font(.system(size: 12, weight: .bold)).foregroundColor(kTeal)
                                }
                                if !v.cat.isEmpty {
                                    NavigationLink(destination: QuizView(catKey: v.cat, title: "看完练 · \(v.cat)").environmentObject(store)) {
                                        Text("看完练10题").font(.caption).bold().foregroundColor(kTeal)
                                    }
                                }
                                Spacer()
                                Button(watched.contains(v.bv) ? "✓ 已看" : "标已看") { toggle(v.bv) }
                                    .font(.caption).foregroundColor(watched.contains(v.bv) ? .green : .secondary)
                            }
                        }.padding(.vertical, 4)
                    }
                }
            }
        }.navigationTitle("B站视频学习路径")
    }
}

// 申论弱项教程(2026-12-17):8节,数据同 data/shenlun-tutorial.json,内置保离线
struct ShenlunSection: Identifiable { let title: String; let body: String; var id: String { title } }
let kShenlunTutorial: [ShenlunSection] = [
    .init(title: "1 先诊断：申论弱到底弱在哪", body: "先别盲目刷整卷。拿最近2套题逐题对参考答案，给每道小题标丢分原因，只标四类：①要点漏了（材料里有、你没写）；②要点找到了但没归类，写成流水账；③抄材料原话太多，没有提炼成规范词；④格式/字数/审题错（问原因答对策、问对策答意义、超字数、公文缺落款）。哪类最多就先补哪类：漏要点补勾画，流水账补归类，抄原话补提炼，审题错补审题。一般零基础最常见是①+②，先解决这两项，小题能明显涨分。大作文单独看：立意偏没偏、分论点是不是从材料里来的、论证有没有材料例子。"),
    .init(title: "2 审题勾画：动笔前3分钟", body: "每题先圈四件事：题型（概括/分析/对策/公文/作文）、对象（概括谁的问题）、范围（根据材料几）、字数。勾画时只勾三类词：问题词（不足、缺乏、导致）、对策词（应、要、通过、建立）、成效词（实现了、提升了）。勾完先在草稿上把要点按主体或层面分组：政府/企业/群众/社会，或思想/制度/监管/技术。分组完再写，答案天然有条理。弱项提醒：不要边读边写，读完整则材料再下笔；不要把例子细节全抄，例子只用来证明观点，提炼成一句即可。"),
    .init(title: "3 归纳概括：要点全、分类清", body: "骨架：总起一句（指出核心问题/做法）+ 分条（每条：小标题+具体要点）。步骤：①按勾画把同类要点合并；②每条先写提炼词，如“监管缺位”“宣传不足”“机制不健全”，再跟材料依据；③条数宁多勿少，同义合并、异义分开。易错：只写问题不写表现、把原因和问题混在一起、一条里塞三四个不相关要点。练法：在App申论24类里专练“概括问题/概括举措/概括成效”，限时15分钟一道，写完对照范文数要点个数，漏的要点抄进错题笔记，下次同类题先想那一类。"),
    .init(title: "4 综合分析与词句理解：先表态再展开", body: "词句理解骨架：解释词句本义→结合材料说深层含义→指出问题/意义→简单对策收尾。看法评价骨架：明确表态（合理/片面/需辩证）→理由分条（材料依据）→对策或结论。原因分析骨架：直接原因+深层原因（制度、观念、利益、监管）。弱项表现：只解释字面意思不联系材料、表态含糊“有好有坏”却不说清、分析全是抄材料没有自己的逻辑连接词。连接词用“究其原因/一方面…另一方面…/因此”，把要点串成逻辑链。练法：专练“词句理解/看法评价/原因分析”，每道先写提纲再写正文。"),
    .init(title: "5 对策建议：问题与对策一一对应", body: "骨架：每条“主体+手段+内容+目的”，如“政府应完善监管机制，明确责任分工，以堵塞漏洞”。步骤：①先列问题清单；②每个问题配一条对策；③对策要具体到谁做、怎么做，不能只写“加强重视、提高意识”。材料里已有的成功做法可以直接借鉴改写。易错：对策空泛喊口号、对策与问题对不上、只写政府不写企业群众。万能角度只作检查清单：思想宣传、制度法规、监管执法、人才资金、技术平台、群众参与——逐项对照有没有漏。练法：专练“对策建议/提出对策”，写完自查每条能不能落地执行。"),
    .init(title: "6 公文贯彻：格式对了先拿稳分", body: "先分清文种：通知、倡议书、公开信、汇报、简报、讲话稿、宣传稿。通用骨架：标题+称谓/主送+开头（背景目的）+主体（分条写做法/情况）+结尾（号召/请求/总结）+落款日期（汇报、倡议、公开信类需要，简报讲话稿看题干）。语言按对象切换：对群众通俗有感染力，对上级正式简洁。弱项表现：格式缺项、把公文写成议论文、主体没有分条。练法：在24类里按文种各练1道，先默写格式模板再填内容；格式模板背熟，考场不慌。"),
    .init(title: "7 大作文：立意准、分论点从材料来", body: "步骤：①读题干和全部材料，找核心主题词，立意一句话写清；②分论点从材料里提炼3个，角度不重叠（是什么/为什么/怎么办，或思想/制度/行动）；③每段：分论点句+材料例子+分析升华，例子用材料里的，不编造数据人名；④开头亮观点，结尾回扣主题加展望。弱项表现：立意偏离材料、分论点与材料无关、通篇口号没有论证、字数不够。字数不够先扩论证：每个分论点补“问题表现+原因+做法”三层。练法：每周1篇限时60分钟，写完用App里DeepSeek批改看立意和结构，再对照范文改分论点。"),
    .init(title: "8 限时训练与复盘：弱项这样补一周", body: "节奏：每天1道小题限时（概括15分钟/分析20分钟/对策20分钟/公文25分钟），每周1篇大作文60分钟。复盘三步：①对照范文数要点，漏点标红；②把范文的提炼词和分条方式抄进笔记；③隔3天把同题重写一遍，看漏点补上没。只看不写等于没练，申论是写出来的。考前两周：整卷限时150分钟模拟，练时间分配——小题不恋战，大作文至少留60分钟。素材积累只记能用的：每类主题记2个材料案例+2句规范表述，配合App申论素材库40条轮着看。"),
]
struct ShenlunTutorialView: View {
    @State var openTitle = ""
    var body: some View {
        List {
            Section {
                Text("先诊断丢分类型，再按题型补。配合 B 站申论视频看方法，回申论页签按 24 类分类练对应题型。")
                    .font(.caption).foregroundColor(.secondary)
            }
            ForEach(kShenlunTutorial) { sec in
                Section {
                    Button(action: { openTitle = openTitle == sec.title ? "" : sec.title }) {
                        HStack {
                            Text(sec.title).font(.subheadline).bold().foregroundColor(.primary)
                            Spacer()
                            Image(systemName: openTitle == sec.title ? "chevron.down" : "chevron.right")
                                .foregroundColor(.secondary)
                        }
                    }
                    if openTitle == sec.title {
                        Text(sec.body).font(.subheadline)
                    }
                }
            }
        }.navigationTitle("申论弱项教程")
    }
}


// 云盘原创结构(2026-12-19):公基五模块+事业单位面试,只借分类结构,内容原创,不抄机构原题
let kGongjiPack: [ShenlunSection] = [
    .init(title: "政治理论", body: "政治理论 马克思主义哲学\n物质决定意识，意识对物质有能动反作用；实践是检验真理的唯一标准。\n政治理论 唯物辩证法\n联系、发展、矛盾三大观点；对立统一是根本规律；量变积累到一定程度引起质变。\n政治理论 认识论\n认识从实践中来、到实践中去，经历感性认识到理性认识的飞跃。\n政治理论 毛泽东思想\n活的灵魂：实事求是、群众路线、独立自主；农村包围城市、武装夺取政权道路。\n政治理论 邓小平理论\n社会主义本质是解放和发展生产力；改革开放是决定当代中国命运的关键一招。\n政治理论 三个代表/科学发展观\n代表先进生产力、先进文化、人民根本利益；科学发展观核心是以人为本。\n政治理论 新时代思想\n坚持党的全面领导；以人民为中心；新发展理念：创新、协调、绿色、开放、共享。\n政治理论 中国式现代化\n人口规模巨大、全体人民共同富裕、物质文明和精神文明相协调、人与自然和谐共生、走和平发展道路。\n政治理论 全过程人民民主\n民主选举、协商、决策、管理、监督五个环节贯通。\n政治理论 依法治国\n坚持党的领导、人民当家作主、依法治国有机统一。"),
    .init(title: "法律基础", body: "法律基础 宪法地位\n宪法是国家根本法，具有最高法律效力；全国人大是最高国家权力机关。\n法律基础 公民基本权利\n选举权和被选举权年满18周岁；言论、出版、集会、结社、游行、示威自由。\n法律基础 行政法\n行政处罚种类：警告、罚款、没收违法所得、责令停产停业、暂扣或吊销许可证、行政拘留。\n法律基础 行政复议与诉讼\n对行政行为不服可申请行政复议或提起行政诉讼；复议一般向上一级行政机关提出。\n法律基础 民法典总则\n自然人从出生时起到死亡时止具有民事权利能力；18周岁以上为完全民事行为能力人。\n法律基础 合同\n合同成立一般经历要约与承诺；违约责任包括继续履行、采取补救措施、赔偿损失。\n法律基础 物权\n不动产物权变动以登记为生效要件；动产物权变动以交付为生效要件。\n法律基础 刑法原则\n罪刑法定、适用刑法平等、罪责刑相适应三大基本原则。\n法律基础 犯罪构成\n主体、主观方面、客体、客观方面四要件；正当防卫、紧急避险不负刑事责任。\n法律基础 刑罚种类\n主刑：管制、拘役、有期徒刑、无期徒刑、死刑；附加刑：罚金、剥夺政治权利、没收财产。"),
    .init(title: "经济常识", body: "经济常识 市场经济\n市场在资源配置中起决定性作用，更好发挥政府作用。\n经济常识 供求关系\n价格由价值决定、受供求影响；供大于求价格下降，供不应求价格上升。\n经济常识 GDP与GNP\nGDP按国土原则统计，GNP按国民原则统计。\n经济常识 通货膨胀\n货币供应过多导致物价总水平持续上涨；治理靠紧缩性货币与财政政策。\n经济常识 财政政策\n扩张性：增支减税刺激需求；紧缩性：减支增税抑制过热。\n经济常识 货币政策\n三大工具：存款准备金率、再贴现率、公开市场业务。\n经济常识 恩格尔系数\n食品支出占消费总支出比重，系数越低生活水平越高。\n经济常识 基尼系数\n衡量收入分配差距，0到1之间，数值越大差距越大。\n经济常识 CPI\n居民消费价格指数，反映物价变动，是观察通胀的重要指标。\n经济常识 汇率\n本币升值利于进口、不利于出口；贬值则相反。"),
    .init(title: "文史常识", body: "文史常识 诸子百家\n儒家孔子孟子、道家老子庄子、法家韩非、墨家墨子、兵家孙子。\n文史常识 四大发明\n造纸术、印刷术、火药、指南针。\n文史常识 科举制度\n隋朝创立，唐朝完善，明清八股取士，1905年废除。\n文史常识 近代大事\n1840鸦片战争、1894甲午战争、1911辛亥革命、1919五四运动、1921中共成立、1949新中国成立。\n文史常识 唐宋八大家\n韩愈、柳宗元、欧阳修、苏洵、苏轼、苏辙、王安石、曾巩。\n文史常识 四大名著\n《三国演义》罗贯中、《水浒传》施耐庵、《西游记》吴承恩、《红楼梦》曹雪芹。\n文史常识 二十四节气\n立春雨水惊蛰春分，清明谷雨立夏小满，芒种夏至小暑大暑，立秋处暑白露秋分，寒露霜降立冬小雪，大雪冬至小寒大寒。\n文史常识 古代官制\n三省六部：中书、门下、尚书省；吏户礼兵刑工六部。\n文史常识 书法绘画\n王羲之《兰亭序》、颜真卿、柳公权；顾恺之《洛神赋图》、张择端《清明上河图》。\n文史常识 传统节日\n春节、元宵、清明、端午、七夕、中秋、重阳；端午纪念屈原，中秋赏月团圆。"),
    .init(title: "科技地理", body: "科技地理 中国航天\n东方红一号1970年发射；神舟五号杨利伟首飞；嫦娥探月、天问探火、北斗导航全球组网。\n科技地理 新能源\n太阳能、风能、水能、核能、地热能；碳达峰碳中和目标。\n科技地理 生物常识\n细胞是生物体结构功能基本单位；DNA是主要遗传物质；光合作用释放氧气。\n科技地理 物理常识\n光速约30万千米/秒；声音不能在真空传播；杠杆省力费距离。\n科技地理 中国地理之最\n最大岛台湾岛、最大湖青海湖、最高峰珠穆朗玛峰、最长河长江、最大沙漠塔克拉玛干。\n科技地理 四大高原盆地\n青藏、内蒙古、黄土、云贵高原；塔里木、准噶尔、柴达木、四川盆地。\n科技地理 气候类型\n热带季风、亚热带季风、温带季风、温带大陆性、高原山地气候。\n科技地理 河流湖泊\n长江黄河自西向东；鄱阳湖最大淡水湖；京杭大运河世界最长人工运河。\n科技地理 世界地理\n七大洲四大洋；最大洲亚洲、最大洋太平洋；赤道穿过南美洲、非洲、东南亚。\n科技地理 环保常识\n垃圾分类：可回收物、有害垃圾、厨余垃圾、其他垃圾；湿地被称为地球之肾。"),
    .init(title: "自编小测30题（点开看答案）", body: "1. [政治] 实践是检验真理的唯一标准，这体现了？ 答案：认识来源于实践\n2. [政治] 新发展理念不包括？ 答案：高速（应为创新协调绿色开放共享）\n3. [法律] 全国人大是？ 答案：最高国家权力机关\n4. [法律] 完全民事行为能力人的年龄起点是？ 答案：18周岁\n5. [法律] 不动产物权变动的生效要件是？ 答案：登记\n6. [法律] 刑法三大基本原则不包括？ 答案：疑罪从无（属刑诉原则）\n7. [经济] 市场在资源配置中起什么作用？ 答案：决定性作用\n8. [经济] 衡量收入差距的指标是？ 答案：基尼系数\n9. [经济] 紧缩性货币政策会？ 答案：提高存款准备金率\n10. [经济] 恩格尔系数越低说明？ 答案：生活水平越高\n11. [文史] 科举制度创立于？ 答案：隋朝\n12. [文史] 《清明上河图》作者是？ 答案：张择端\n13. [文史] 五四运动发生于？ 答案：1919年\n14. [文史] 唐宋八大家中父子三人是？ 答案：苏洵苏轼苏辙\n15. [地理] 中国最大淡水湖是？ 答案：鄱阳湖\n16. [地理] 世界最长人工运河是？ 答案：京杭大运河\n17. [科技] 北斗导航系统属于？ 答案：卫星导航系统\n18. [地理] 湿地被称为？ 答案：地球之肾\n19. [法律] 行政处罚中限制人身自由的是？ 答案：行政拘留\n20. [法律] 合同成立的两个阶段是？ 答案：要约与承诺\n21. [经济] CPI反映的是？ 答案：居民消费价格变动\n22. [经济] 本币升值对出口的影响是？ 答案：不利于出口\n23. [文史] 四大发明不包括？ 答案：地动仪\n24. [文史] 二十四节气中昼夜等长的是？ 答案：春分秋分\n25. [科技] 声音不能在什么中传播？ 答案：真空\n26. [科技] DNA中文名是？ 答案：脱氧核糖核酸\n27. [政治] 中国式现代化的特征不包括？ 答案：对外扩张\n28. [政治] 全过程人民民主的环节不包括？ 答案：民主审判\n29. [法律] 正当防卫的法律后果是？ 答案：不负刑事责任\n30. [法律] 附加刑不包括？ 答案：拘役（属主刑）"),
    .init(title: "21天打卡表", body: "阶段 天数 任务\n第一轮通读 第1-5天 每天一个模块，速记卡读两遍并复述\n小测检验 第6-7天 30题限时做，错题标注模块\n第二轮强化 第8-14天 每天一个模块+错题重做，法律经济多花一天\n查漏补缺 第15-20天 只看薄弱模块和错题，每天默写10个知识点\n考前收尾 第21天 通读全部速记卡标题，调整作息\n记忆小技巧\n法律记数字：18岁、登记生效、主刑五种，数字题最爱考。\n经济记方向：升值贬值、扩张紧缩，先判断方向再选。\n文史记配对：作者配作品、事件配年份，成对记不易混。\n地理记之最：最大最高最长，之最题是送分题。\n说明：本资料为原创学习整理，例题均为自编，知识点用自己的话归纳，仅供个人备考学习参考，不替代官方公告与教材。考试信息以报考地官方发布为准。"),
]
let kInterviewPack: [ShenlunSection] = [
    .init(title: "一、综合分析（谈看法）", body: "表态 分析 对策 升华\n表态 ：一句话给判断，不骑墙。「这件事值得肯定，但要防走偏」也是判断。\n分析 ：从主体拆——群众、单位、社会；或从原因拆——思想、制度、执行。选一个角度拆到底，别每个角度都沾一点。\n对策 ：对应分析里的原因，一条原因配一条对策，措施要说清谁做、怎么做。\n升华 ：落回岗位——「如果我入职，遇到这类事我会……」一句即可，不喊口号。\n常见坑：只骂不建、只夸不防；对策写「加强宣传」就停——要补宣传给谁、用什么方式。"),
    .init(title: "二、组织管理（办活动/搞调研）", body: "目的 准备 实施 总结\n目的 ：先说清这件事要解决什么问题，后面所有安排都为它服务。\n准备 ：人、财、物、时间、方案报批，五样过一遍，挑重点说。\n实施 ：分阶段推进，关键节点说清分工和应急预案（下雨怎么办、人不够怎么办）。\n总结 ：效果怎么评估、材料怎么归档、经验怎么复用。\n常见坑：流水账报菜名。考官想听的是你考虑到了别人没考虑到的细节，比如通知要留回执、调研样本要分层。"),
    .init(title: "三、应急应变（出事了怎么办）", body: "稳住 处置 善后 反思\n稳住 ：先控制局面——安抚情绪、隔离风险、第一时间报告领导。顺序不能乱：安全第一，报告同步。\n处置 ：查清事实再处理，分清轻重缓急，能当场解决的当场解决，不能的给明确时限。\n善后 ：受影响的人怎么补偿、信息怎么公开、舆情怎么回应。\n反思 ：流程哪里有漏洞，怎么补，形成长效机制。\n常见坑：一上来就道歉认错不查事实；或只处理事不处理人。记住：先人后事、先急后缓。"),
    .init(title: "四、人际关系（和同事领导群众相处）", body: "定位 反思 沟通 推进\n定位 ：先摆正自己的位置——新人多学、老同志多担、面对群众是服务者。\n反思 ：先从自己身上找原因，不急着怪别人，这在考场上是加分项。\n沟通 ：找合适时机、合适方式私下谈，对事不对人，带着方案去谈而不是带着情绪。\n推进 ：谈完落到工作上，用结果证明，不纠缠对错。\n常见坑：告状式答题、忍气吞声式答题。正确姿态：尊重、主动、就事论事、工作为重。"),
    .init(title: "综合分析1", body: "题目： 现在很多单位把工作群当成办公主阵地，下班后消息不断。有人说这是敬业，有人说这是形式主义。你怎么看？\n各位考官，我的看法是：工作群本身是工具，用好了提效，用滥了就变成负担，关键看单位怎么管。\n先说积极的一面。工作群确实解决了信息传递慢的问题，紧急事项一键通知、文件共享、留痕可查，对基层单位来说是实实在在的便利。\n但下班后消息不断，问题出在三个地方。第一，边界不清，什么事该发群里、什么事该走正式流程，没有规矩，久而久之事事都往群里扔。第二，考核跑偏，有的单位把回复速度当态度，逼得大家半夜盯着手机，回复了也不代表落实了。第三，形式大于内容，收到、好的刷屏一片，真正要解决的问题反而被淹没。\n要治理，我认为三件事可以做。一是定规矩，明确非紧急事项不在休息时间发布，紧急事项也要注明时限。二是改考核，看工作结果不看回复速度，让大家把精力放在落实上。三是减负，能合并通知的合并，能用正式文件的用文件，群只做辅助。\n如果我入职，我会先适应单位的沟通习惯，同时在自己负责的工作里做到通知清楚、时限明确，不给同事添无效负担。回答完毕。"),
    .init(title: "综合分析2", body: "题目： 有地方推行「无证明城市」，群众办事不用再开各种证明。对此你怎么看？\n各位考官，我认为这是政务服务从「群众跑腿」转向「数据跑腿」的实在进步，值得肯定，也需要把后续做扎实。\n过去群众办事最头疼的就是证明：证明我是我、证明我没结婚，来回跑几个部门，材料还互相打架。无证明改革把核查责任从群众身上转到部门之间，通过数据共享、告知承诺来替代纸质证明，省的是群众的时间，考的是部门的协同能力。\n当然，推进中也有要注意的地方。一是数据要准，共享数据如果过期错误，群众反而更麻烦，所以要有纠错渠道。二是不能一刀切，涉及重大利益的事项，该核实的还要核实，承诺制也要配事后核查和失信惩戒。三是照顾不会用智能手机的老年人，保留线下帮办窗口。\n说到底，改革的成色看群众的实际感受。如果我将来在窗口岗位，我会做到能内部核查的不让群众跑，必须群众提供的，一次说清清单，让群众只跑一趟。回答完毕。"),
    .init(title: "组织管理1", body: "题目： 单位要组织一次面向社区老年人的防诈骗宣传活动，领导交给你负责，你怎么组织？\n各位考官，这次活动的目的是让社区老年人听得懂、记得住、用得上防诈骗知识，我会按准备、实施、总结三个阶段来组织。\n准备阶段，先摸清底数：和社区对接，了解老年人数量、活动场地、常用方言；内容上不贪多，聚焦冒充子女借钱、保健品推销、虚假中奖三类高发骗局，请派出所民警结合本地真实案例讲；形式上准备大字版宣传单和情景短剧，避免照本宣科；时间选在上午老年人活动集中的时段，提前通过社区广播和楼栋长通知，留好联系电话确认到场人数。\n实施阶段，流程控制在一小时内：先短剧开场吸引注意，再由民警拆解骗局套路，中间穿插有奖问答检验理解，最后发放防诈骗联系卡，上面印子女电话填写栏和报警电话。现场安排工作人员一对一帮老人把手机里的陌生来电拦截功能打开，这是最实用的环节。同时做好拍照记录和签到。\n总结阶段，统计参与人数，随机回访几位老人看知识记住没有，把活动照片和总结报领导，并建议把宣传做成季度常态，针对新骗局及时更新内容。回答完毕。"),
    .init(title: "组织管理2", body: "题目： 领导让你调研本单位年轻干部的思想动态，你打算怎么开展？\n各位考官，这项调研的目的是摸清年轻干部的真实想法，为后续培养管理提供依据。难点在于让人说真话，所以我会在方式上多下功夫。\n前期准备：先明确调研维度，包括工作满意度、职业规划、培训需求、生活困难四个方面，设计匿名问卷，题目以选择题为主、开放题为辅，避免问得太敏感；同时选取不同科室、不同入职年限的代表准备座谈。\n实施阶段分两条线：问卷通过内部系统发放，强调匿名和用途，回收率目标定在九成以上；座谈分两场，一场新入职的、一场工作三五年的，分开谈更容易放开，座谈时我只引导不评判，做好记录但不记名。\n分析阶段，把问卷数据和座谈意见交叉验证，提炼共性问题，比如晋升通道、加班、培训机会，按轻重排序，提出可落地的建议，区分单位能解决的和需要上级支持的。最后形成报告报领导，并注意全程保密，不让调研变成变相考核。回答完毕。"),
    .init(title: "应急应变1", body: "题目： 你在办事大厅值班，一位群众因为材料不全办不了业务，情绪激动，大声吵闹，引来围观。你怎么办？\n各位考官，我会先稳住局面，再解决问题，最后反思改进。\n第一，稳住现场。我会先请这位群众到旁边的休息区坐下，递杯水，用平和的语气请他慢慢说，同时示意同事继续办理其他群众的业务，避免围观扩大。如果情绪实在激动，我会请大厅负责人过来协助，但不会和群众争辩对错。\n第二，查清问题。等他情绪平复，我仔细核对他缺什么材料、为什么缺。是我们一次性告知没说清，还是他理解有误？如果能通过内部核查或容缺受理解决的，当场办；确实缺关键材料的，我把缺什么、去哪开、怎么开写成纸条给他，并留下我的联系电话，承诺他补齐后优先办理，不用重新排队。\n第三，善后反思。事后我会把情况报告领导，并建议把高频业务的材料清单做成大字版上墙、二维码扫码看，从源头减少这类矛盾。群众发火往往是因为跑了冤枉路，把服务做在前面，冲突自然就少。回答完毕。"),
    .init(title: "应急应变2", body: "题目： 你负责的会议还有半小时开始，主讲人突然来电说路上堵车，要迟到一小时。你怎么办？\n各位考官，我会先确认情况、同步报告、调整议程，把影响降到最低。\n第一，快速确认。问清主讲人堵车位置和预计到达时间，判断是改期还是调整顺序，同时第一时间向领导报告，提出我的建议方案，请领导定夺。\n第二，调整安排。如果会议还有其他议程，把后面的议程提前，先开起来；如果只有主讲内容，考虑能否改为线上连线先讲，或者播放主讲人提前准备的课件视频，互动环节等他到场再进行。同时通知参会人员新的安排，说明原因并致歉，在等待区准备茶水和会议材料，让大家先预习。\n第三，善后总结。会议结束后向参会人员再次致歉说明，整理会议纪要及时发放。这件事也提醒我，今后组织重要会议要提前一天和主讲人确认行程，预留机动时间，并准备备用方案。回答完毕。"),
    .init(title: "人际关系1", body: "题目： 你刚入职，科室一位老同志总把杂活推给你，还当众说你学历高应该多干点。你怎么办？\n各位考官，遇到这种情况，我会先摆正心态，再妥善沟通，最后用工作说话。\n第一，正确看待。新人入职多干点杂活，本来就是熟悉业务、融入集体的过程，整理材料、跑腿送文这些事，看似琐碎，其实能让我快速了解科室运转。老同志经验丰富，他的话可能没有恶意，我不会往心里去，更不会当众顶撞。\n第二，主动沟通。找一个合适的时机，我会私下和他聊聊，感谢他这段时间的指点，同时坦诚说明我手头正在跟进的几项工作，问他哪些更优先，请他帮我排个序。这样既尊重了他，也让他了解我的工作量。\n第三，持续提升。我会把经手的每件小事都做扎实，主动学习业务知识，尽快能独立承担工作。当我的能力被大家认可，杂活自然会变成正经任务。职场上，计较一时得失不如积累长期口碑。回答完毕。"),
    .init(title: "人际关系2", body: "题目： 你和同事合作一个项目，他的方案被领导采纳，你的方案被否定了，你心里不服气。怎么办？\n各位考官，方案被否定心里不舒服是人之常情，但我会把情绪和工作分开，重点放在学习和推进上。\n第一，理性看待。领导采纳哪个方案，考虑的是整体效果，不是针对个人。我的方案被否，说明在某些方面确实不如同事的，我会认真对比两个方案，找出差距：是数据支撑不足，还是可行性考虑不周。\n第二，主动请教。找机会和同事交流，请他讲讲方案的思路，真诚地肯定他的长处。这既能学到东西，也能维护合作关系，毕竟项目还要一起做完。\n第三，全力推进。方案定了就不再纠结，我会把自己负责的部分做到最好，在执行中如果发现可以优化的地方，通过正常渠道提建议。团队协作里，个人面子要让位于工作成效，这次学到的经验，下次做方案就能用上。回答完毕。"),
    .init(title: "7天练习计划", body: "天数 任务 验收标准\n第1天 通读四类框架，每类默写答题顺序 合上资料能说出四类顺序\n第2天 综合分析2道：先自答录音，再对逐字稿 每道3分钟内说完不断片\n第3天 组织管理2道，重点练细节（通知回执、应急预案） 每道至少说出2个细节\n第4天 应急应变2道，练顺序：稳住→处置→善后 顺序不乱，先人后事\n第5天 人际关系2道，练姿态：反思在先、不告状 不出现抱怨式表达\n第6天 混合抽题4道，计时模拟，家人朋友当考官 思考1分钟、答题3分钟\n第7天 复盘录音，整理自己的口头禅和高频句 形成个人答题习惯清单"),
    .init(title: "考场清单", body: "进门：敲门、问好、落座自然，不慌张整理东西。\n听题：抓关键词——问的是看法、做法还是怎么办，别答偏。\n思考：用框架在草稿纸上列3-4个要点，不要写整句。\n答题：先给结论再展开；语速放慢，停顿比嗯啊好。\n眼神：轮流看考官，不要只盯主考官或桌面。\n结尾：「回答完毕」干脆收尾，不拖泥带水补充。\n离场：致谢、轻关门。考完不回头打听成绩。"),
    .init(title: "答题自查表（每次练习后打分）", body: "维度 自查问题 分值\n审题 答的是题目问的吗？有没有跑题 20\n结构 顺序清楚吗？考官能跟上吗 20\n内容 措施具体吗？有没有细节和例子 30\n表达 流畅吗？口头禅多吗？语速合适吗 20\n姿态 眼神、坐姿、礼貌到位吗 10\n说明：本资料为原创学习整理，例题均为自编，知识点用自己的话归纳，仅供个人备考学习参考，不替代官方公告与教材。考试信息以报考地官方发布为准。"),
]

struct StudyPackView: View {
    let title: String; let intro: String; let sections: [ShenlunSection]
    @State var openTitle = ""
    var body: some View {
        List {
            Section { Text(intro).font(.caption).foregroundColor(.secondary) }
            ForEach(sections) { sec in
                Section {
                    Button(action: { openTitle = openTitle == sec.title ? "" : sec.title }) {
                        HStack { Text(sec.title).font(.subheadline).bold().foregroundColor(.primary); Spacer()
                            Image(systemName: openTitle == sec.title ? "chevron.down" : "chevron.right").foregroundColor(.secondary) }
                    }
                    if openTitle == sec.title { Text(sec.body).font(.subheadline) }
                }
            }
        }.navigationTitle(title)
    }
}

struct ResourceEntry: Codable, Identifiable {
    let id: String; let title: String; let module: String?; let sub: String?; let body: String?
    let sources: [Source]?
    struct Source: Codable { let name: String?; let url: String? }
}
struct ResourceFile: Codable { let entries: [ResourceEntry] }
struct ResourcesView: View {
    @EnvironmentObject var store: Store
    @State var entries: [ResourceEntry] = []
    @State var failed = false
    var body: some View {
        List {
            if entries.isEmpty {
                Text(failed ? "加载失败，首次需联网" : "加载资料库…").foregroundColor(.secondary)
                if failed { Button("重试") { Task { await load() } } }
            }
            ForEach(entries) { e in
                NavigationLink(destination: ResourceDetailView(entry: e)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.title)
                        Text(e.sub ?? e.module ?? "").font(.caption).foregroundColor(.secondary)
                    }
                }
            }
        }.navigationTitle("资料库")
        .task { if entries.isEmpty { await load() } }
    }
    func load() async {
        failed = false
        do {
            let d = try await store.fetchData("ziliaoku.json")
            entries = try JSONDecoder().decode(ResourceFile.self, from: d).entries
        } catch { failed = true }
    }
}
struct ResourceDetailView: View {
    let entry: ResourceEntry
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(entry.title).font(.title3).bold()
                if let b = entry.body { RichText(html: b, font: .subheadline) }
                ForEach(Array((entry.sources ?? []).enumerated()), id: \.offset) { _, src in
                    if let u = src.url, let url = URL(string: u) {
                        Link(src.name ?? u, destination: url).font(.caption)
                    }
                }
            }.padding()
        }.navigationTitle("资料")
    }
}

struct MaterialItem: Codable, Identifiable {
    let id: String; let theme: String?; let type: String?; let text: String; let source: String?
}
struct MaterialFile: Codable { let items: [MaterialItem] }
struct MaterialsView: View {
    @EnvironmentObject var store: Store
    @State var items: [MaterialItem] = []
    @State var failed = false
    @State var theme = "全部"
    var themes: [String] { ["全部"] + Array(Set(items.compactMap { $0.theme })).sorted() }
    var shown: [MaterialItem] { theme == "全部" ? items : items.filter { $0.theme == theme } }
    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(themes, id: \.self) { t in
                        Button(t) { theme = t }
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(theme == t ? kTeal : Color(.secondarySystemBackground))
                            .foregroundColor(theme == t ? .white : .primary)
                            .cornerRadius(16)
                    }
                }.padding()
            }
            List(shown) { m in
                VStack(alignment: .leading, spacing: 4) {
                    Text(m.text)
                    Text("\(m.theme ?? "") · \(m.type ?? "") · \(m.source ?? "")")
                        .font(.caption).foregroundColor(.secondary)
                }.padding(.vertical, 4)
            }
            if items.isEmpty {
                Text(failed ? "加载失败，首次需联网" : "加载素材库…").foregroundColor(.secondary)
                if failed { Button("重试") { Task { await load() } } }
            }
        }.navigationTitle("申论素材库")
        .task { if items.isEmpty { await load() } }
    }
    func load() async {
        failed = false
        do {
            let d = try await store.fetchData("essay-materials.json")
            items = try JSONDecoder().decode(MaterialFile.self, from: d).items
        } catch { failed = true }
    }
}

struct CiyuWord: Codable, Identifiable {
    var id: String { t }
    let t: String; let py: String?; let type: String?; let freq: Int?; let theme: String?
    let def: String?; let ex: String?; let diff: String?
}
struct CiyuFile: Codable { let words: [CiyuWord] }
struct CiyuView: View {
    @EnvironmentObject var store: Store
    @State var words: [CiyuWord] = []
    @State var failed = false
    @State var query = ""
    @State var openId = ""
    var shown: [CiyuWord] {
        let base = query.isEmpty ? words : words.filter {
            $0.t.contains(query) || ($0.def ?? "").contains(query) || ($0.theme ?? "").contains(query)
        }
        return Array(base.prefix(120))
    }
    var body: some View {
        VStack(spacing: 0) {
            TextField("搜成语 / 释义 / 主题", text: $query)
                .textFieldStyle(.roundedBorder).padding()
            List {
                if words.isEmpty {
                    Text(failed ? "加载失败，首次需联网" : "加载成语手册…").foregroundColor(.secondary)
                    if failed { Button("重试") { Task { await load() } } }
                } else {
                    Text("共 \(words.count) 条，显示 \(shown.count) 条，点开看释义例句")
                        .font(.caption).foregroundColor(.secondary)
                }
                ForEach(shown) { w in
                    VStack(alignment: .leading, spacing: 4) {
                        Button(action: { openId = openId == w.t ? "" : w.t }) {
                            HStack {
                                Text(w.t).bold().foregroundColor(.primary)
                                Text(w.py ?? "").font(.caption).foregroundColor(.secondary)
                                Spacer()
                                Text("\(w.theme ?? "") ★\(w.freq ?? 0)").font(.caption).foregroundColor(.secondary)
                            }
                        }
                        if openId == w.t {
                            if let d = w.def { Text(d).font(.subheadline) }
                            if let e = w.ex { Text("例：\(e)").font(.subheadline).foregroundColor(.secondary) }
                            if let df = w.diff, !df.isEmpty {
                                Text("辨析：\(df)").font(.caption).foregroundColor(kTeal)
                            }
                        }
                    }.padding(.vertical, 2)
                }
            }
        }.navigationTitle("成语词语手册")
        .task { if words.isEmpty { await load() } }
    }
    func load() async {
        failed = false
        do {
            let d = try await store.fetchData("ciyu.json")
            words = try JSONDecoder().decode(CiyuFile.self, from: d).words
        } catch { failed = true }
    }
}


struct SiyiluEntry: Codable, Identifiable {
    var id: String { key }
    let key: String; let method: String?; let trap: String?; let subcat: String?; let lesson: String?
}
struct SiyiluFile: Codable { let entries: [String: SiyiluEntry] }
struct SiyiluView: View {
    @EnvironmentObject var store: Store
    @State var entries: [SiyiluEntry] = []
    @State var failed = false
    @State var query = ""
    var shown: [SiyiluEntry] {
        let base = query.isEmpty ? entries : entries.filter {
            $0.key.contains(query) || ($0.method ?? "").contains(query) || ($0.subcat ?? "").contains(query)
        }
        return Array(base.prefix(80))
    }
    var body: some View {
        VStack(spacing: 0) {
            TextField("搜题型 / 方法", text: $query).textFieldStyle(.roundedBorder).padding()
            List {
                if entries.isEmpty {
                    Text(failed ? "加载失败，首次需联网" : "加载思路库…").foregroundColor(.secondary)
                    if failed { Button("重试") { Task { await load() } } }
                } else {
                    Text("共 \(entries.count) 条精华思路，显示 \(shown.count) 条")
                        .font(.caption).foregroundColor(.secondary)
                }
                ForEach(shown) { e in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(e.key).font(.subheadline).lineLimit(3)
                        if let m = e.method { Text("思路：\(m)").font(.caption).foregroundColor(kTeal) }
                        if let t = e.trap { Text("易错：\(t)").font(.caption).foregroundColor(.orange) }
                        Text("\(e.subcat ?? "") \(e.lesson ?? "")").font(.caption2).foregroundColor(.secondary)
                    }.padding(.vertical, 2)
                }
            }
        }.navigationTitle("解题思路库")
        .task { if entries.isEmpty { await load() } }
    }
    func load() async {
        failed = false
        do {
            let d = try await store.fetchData("siyilu.json")
            entries = try JSONDecoder().decode(SiyiluFile.self, from: d).entries.values
                .sorted { $0.key < $1.key }
        } catch { failed = true }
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
        NavigationStack {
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
            NavigationLink(destination: EssayDetailView(entry: e)) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(e.title).font(.subheadline)
                    Text("\(e.type ?? "") · \(e.mins ?? 0) 分钟 · \(e.max ?? 0) 分")
                        .font(.caption).foregroundColor(.secondary)
                }
            }
        }.navigationTitle(cat)
        .searchable(text: $query, prompt: "搜索题目")
    }
}

struct MineView: View {
    @EnvironmentObject var store: Store
    @State private var sbKeyInput = ""
    @State private var dsKeyInput = ""
    @State private var keyHint = ""
    @State private var showSettings = false
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("第\(store.lessonRound)轮 · 本轮过关 \(store.roundPassedCount)/22 · 历史过关 \(store.historyPassedCount)/22 · 红标 \(store.redSpotCount) · 已做 \(store.doneCount) · 正确率 \(store.doneCount == 0 ? "—" : "\(store.rightCount * 100 / max(store.doneCount,1))%") · 打卡 \(store.checkins.count) 天")
                        .font(.caption).foregroundColor(.secondary)
                }
                Section {
                    NavigationLink(destination: WrongCategoryView().environmentObject(store)) {
                        HStack { Label("错题本", systemImage: "xmark.circle"); Spacer()
                            Text("\(store.wrong.count) 道").foregroundColor(.secondary) }
                    }
                }
                Section(header: Text("我的收藏与模考")) {
                    NavigationLink(destination: FavListView().environmentObject(store)) {
                        HStack { Label("收藏与笔记", systemImage: "star"); Spacer()
                            Text("\(store.fav.count)").foregroundColor(.secondary) }
                    }
                    NavigationLink(destination: MockListView().environmentObject(store)) {
                        HStack { Label("模拟考试与成绩趋势", systemImage: "timer"); Spacer()
                            Text(store.mockHistory.last.map { "\($0.score)/\($0.total)" } ?? "未考")
                                .foregroundColor(.secondary) }
                    }
                    NavigationLink(destination: LessonListView().environmentObject(store)) {
                        Label("22课讲解 + 随堂测", systemImage: "book")
                    }
                    NavigationLink(destination: ShizhengView().environmentObject(store)) {
                        Label("每月时政", systemImage: "newspaper")
                    }
                }
                Section(header: Text("经验树 · 知识点掌握与错因(红标优先修剪)")) {
                    if store.kpStats.isEmpty && store.errTags.isEmpty {
                        Text("刷一组题后，这里按知识点显示掌握度与错因。").foregroundColor(.secondary)
                    }
                    ForEach(store.kpStats.sorted { $0.key < $1.key }, id: \.key) { kp, st in
                        HStack {
                            Text(st.attempts >= 5 && st.correct * 100 / max(st.attempts, 1) < 60 ? "🔴"
                                 : st.attempts >= 5 && st.correct * 100 / max(st.attempts, 1) < 75 ? "🟡" : "🟢")
                                .font(.caption)
                            Text(st.title.isEmpty ? kp : st.title).font(.subheadline)
                            Spacer()
                            Text("\(st.attempts > 0 ? st.correct * 100 / st.attempts : 0)% · \(st.correct)/\(st.attempts)")
                                .font(.caption).foregroundColor(.secondary)
                        }
                    }
                    ForEach(kErrDef.filter { (store.errTags[$0.0] ?? 0) > 0 }, id: \.0) { code, name in
                        HStack { Text(name); Spacer()
                            Text("\(store.errTags[code] ?? 0) 次").foregroundColor(.secondary) }
                    }
                    HStack { Text("待复测（1/3/7天）"); Spacer()
                        Text("\(store.reviewQueue.count) 道 · 今天到期 \(store.reviewDue.count)")
                            .foregroundColor(.secondary) }
                }
                Section(header: Text("目标分与数据")) {
                    UiVersionPicker()
                    TargetExportView()
                }
                Section {
                    DisclosureGroup("设置（云同步 / AI 批改 / 关于）", isExpanded: $showSettings) {
                    Text("进度云同步（Supabase）").font(.subheadline).bold()
                    Toggle("云同步", isOn: Binding(
                        get: { store.syncEnabled },
                        set: { store.syncEnabled = $0; store.saveAll()
                               if $0 { Task { await store.syncNow() } }
                               else { store.syncStatus = "同步已关闭（仅本机）" } }))
                    HStack { Text("状态"); Spacer()
                        Text(store.syncStatus).foregroundColor(.secondary).font(.subheadline) }
                    SecureField(store.syncKey.isEmpty ? "粘贴 Supabase anon key" : "已保存 anon key（粘贴可更换）",
                                text: $sbKeyInput)
                        .autocapitalization(.none).disableAutocorrection(true)
                    HStack(spacing: 16) {
                        Button("保存 key（本机）") {
                            store.setSyncKey(sbKeyInput); sbKeyInput = ""
                            keyHint = store.syncKey.isEmpty ? "key 为空，未保存。" : "anon key 已存本机。"
                        }
                        Button("立即同步") { Task { await store.syncNow() } }
                    }.foregroundColor(kTeal)
                    Text("AI 批改（DeepSeek）").font(.subheadline).bold()
                    HStack { Text("状态"); Spacer()
                        Text(store.deepseekSaved ? "已保存 Key（本机）" : "未填写").foregroundColor(.secondary) }
                    SecureField("粘贴 DeepSeek API Key（sk-…）", text: $dsKeyInput)
                        .autocapitalization(.none).disableAutocorrection(true)
                    HStack(spacing: 16) {
                        Button("保存 Key（本机）") {
                            store.setDeepseekKey(dsKeyInput); dsKeyInput = ""
                            keyHint = store.deepseekSaved ? "DeepSeek Key 已存本机 Keychain。" : "Key 为空，未保存。"
                        }
                        if store.deepseekSaved {
                            Button("清除 Key", role: .destructive) {
                                store.setDeepseekKey(""); keyHint = "DeepSeek Key 已清除。"
                            }
                        }
                    }.foregroundColor(kTeal)
                    if !keyHint.isEmpty {
                        Text(keyHint).font(.caption).foregroundColor(.secondary)
                    }
                    Text("关于").font(.subheadline).bold()
                    Text("原生版：22课讲解+随堂测、模块刷题、模考、时政、申论全文写作+AI批改、收藏笔记、错题本、云同步。数据首次按需下载缓存，之后离线可用。")
                        .font(.caption).foregroundColor(.secondary)
                    }
                }
            }.navigationTitle("我的")
        }
    }
}

// 错题本三级：1级「我的」入口 -> 2级分类 -> 3级错题列表 -> 题目详情
struct WrongCategoryView: View {
    @EnvironmentObject var store: Store
    var cats: [(String, Int)] {
        let grouped = Dictionary(grouping: store.wrong, by: { $0.module })
        return [("全部错题", store.wrong.count)] +
            grouped.keys.sorted().map { ($0, grouped[$0]?.count ?? 0) }
    }
    var body: some View {
        List {
            if store.wrong.isEmpty {
                Text("暂无错题，刷题答错自动进这里").foregroundColor(.secondary)
            }
            ForEach(cats, id: \.0) { cat in
                NavigationLink(destination: WrongListView(cat: cat.0).environmentObject(store)) {
                    HStack { Text(cat.0); Spacer()
                        Text("\(cat.1) 道").foregroundColor(.secondary) }
                }
            }
        }.navigationTitle("错题本")
    }
}

struct WrongListView: View {
    @EnvironmentObject var store: Store
    let cat: String
    var shown: [WrongItem] {
        cat == "全部错题" ? store.wrong : store.wrong.filter { $0.module == cat }
    }
    var body: some View {
        List {
            if shown.isEmpty {
                Text("这一类暂无错题").foregroundColor(.secondary)
            }
            ForEach(shown) { w in
                NavigationLink(destination: WrongDetailView(item: w)) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(w.stem.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)).font(.subheadline).lineLimit(2)
                        Text("\(w.module) · 错 \(w.wrongCount) 次")
                            .font(.caption).foregroundColor(.secondary)
                    }
                }
            }.onDelete { idxs in
                for i in idxs { store.removeWrong(shown[i]) }
            }
        }.navigationTitle(cat)
    }
}

struct WrongDetailView: View {
    let item: WrongItem
    @EnvironmentObject var store: Store
    @State private var expText = ""
    @State private var expLoaded = false
    var similarCat: String? {
        let head = item.module.split(separator: "/").first.map(String.init) ?? item.module
        return kFenbiCats.first { $0.name == head || $0.name.hasPrefix(head) || head.hasPrefix($0.name) }?.name
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let mat = item.material, !mat.isEmpty {
                    Text("材料").font(.headline).foregroundColor(kTeal)
                    RichText(html: mat, font: .subheadline)
                }
                RichText(html: item.stem)
                FavNoteBar(q: QuizQ(wrong: item))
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
                ErrTagRow(selected: Binding(
                    get: { store.wrong.first { $0.qid == item.qid }?.errTag },
                    set: { if let c = $0 { store.tagErr(qid: item.qid, code: c) } }))
                if let kp = item.kpId {
                    Text("知识点 \(kp) · 错 \(item.wrongCount) 次").font(.caption).foregroundColor(.secondary)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("一句话经验(挂到经验树)").font(.subheadline).bold()
                    TextField("下次遇到这类题,先……", text: $expText)
                        .textFieldStyle(.roundedBorder)
                    Button("保存经验") { store.setWrongExp(qid: item.qid, text: expText) }
                        .font(.subheadline.bold()).foregroundColor(kTeal)
                    if let e = store.wrong.first(where: { $0.qid == item.qid })?.exp, !e.isEmpty {
                        Text("已挂经验:\(e)").font(.caption).foregroundColor(.secondary)
                    }
                }.padding().background(Color(.secondarySystemBackground)).cornerRadius(12)
                .onAppear {
                    if !expLoaded {
                        expText = store.wrong.first(where: { $0.qid == item.qid })?.exp ?? item.exp ?? ""
                        expLoaded = true
                    }
                }
                if let cat = similarCat {
                    NavigationLink(destination: QuizView(catKey: cat, title: "相似题 · \(cat)").environmentObject(store)) {
                        Text("练相似题（\(cat)）")
                            .frame(maxWidth: .infinity).padding()
                            .background(kTeal).foregroundColor(.white).cornerRadius(12)
                    }
                }
            }.padding()
        }.navigationTitle("错题")
    }
}


// MARK: - 图片缓存（内存 + 磁盘，失败可重试；公式小图/图形大图离线也能看）
final class ImageCache {
    static let shared = ImageCache()
    private let mem = NSCache<NSString, UIImage>()
    private var dir: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("kaogong-native/images", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    private func fileURL(_ url: String) -> URL {
        var h: UInt64 = 5381
        for b in url.utf8 { h = (h << 5) &+ h &+ UInt64(b) }
        let ext = (url as NSString).pathExtension
        return dir.appendingPathComponent(String(h, radix: 16) + (ext.isEmpty ? ".img" : "." + ext))
    }
    func load(_ urlString: String) async throws -> UIImage {
        if let img = mem.object(forKey: urlString as NSString) { return img }
        let file = fileURL(urlString)
        if let data = try? Data(contentsOf: file), let img = UIImage(data: data) {
            mem.setObject(img, forKey: urlString as NSString); return img
        }
        guard let url = URL(string: urlString) else { throw NSError(domain: "img", code: 0) }
        var req = URLRequest(url: url); req.timeoutInterval = 20
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, http.statusCode == 200,
              let img = UIImage(data: data) else { throw NSError(domain: "img", code: 1) }
        try? data.write(to: file, options: .atomic)
        mem.setObject(img, forKey: urlString as NSString)
        return img
    }
}

struct CachedImageView: View {
    let urlString: String
    let width: CGFloat
    @State private var image: UIImage? = nil
    @State private var failed = false
    @State private var attempt = 0
    var body: some View {
        Group {
            if let img = image {
                if width > 0 && width <= 140 {
                    Image(uiImage: img).resizable().scaledToFit().frame(height: 24)
                        .background(Color.white).cornerRadius(4)
                } else {
                    Image(uiImage: img).resizable().scaledToFit().frame(maxWidth: .infinity)
                        .background(Color.white).cornerRadius(8)
                }
            } else if failed {
                Button(action: { failed = false; attempt += 1 }) {
                    Label("图片加载失败，点这里重试", systemImage: "arrow.clockwise")
                        .font(.caption).foregroundColor(kTeal)
                }
            } else {
                ProgressView().frame(height: 40)
            }
        }
        .task(id: urlString + "#" + String(attempt)) {
            image = nil; failed = false // 切题换图:先清上一题图片,防图推错图
            do { image = try await ImageCache.shared.load(urlString); failed = false }
            catch { if !Task.isCancelled { failed = true } }
        }
    }
}

// MARK: - 收藏 / 笔记条（刷题、随堂测、错题、模考复盘共用）
struct FavNoteBar: View {
    let q: QuizQ
    @EnvironmentObject var store: Store
    @State private var showNote = false
    var body: some View {
        HStack(spacing: 16) {
            Button(action: { store.toggleFav(q) }) {
                Label(store.isFav(q.key) ? "已收藏" : "收藏",
                      systemImage: store.isFav(q.key) ? "star.fill" : "star")
                    .font(.subheadline).foregroundColor(kTeal)
            }
            Button(action: { showNote = true }) {
                Label((store.favItem(q.key)?.note.isEmpty == false) ? "笔记（已记）" : "记笔记",
                      systemImage: "square.and.pencil")
                    .font(.subheadline).foregroundColor(kTeal)
            }
            Spacer()
        }
        .sheet(isPresented: $showNote) {
            NoteEditorView(q: q).environmentObject(store)
        }
    }
}

struct NoteEditorView: View {
    let q: QuizQ
    @EnvironmentObject var store: Store
    @Environment(\.presentationMode) var presentationMode
    @State private var text: String = ""
    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                RichText(html: q.stem, font: .subheadline)
                TextEditor(text: $text)
                    .frame(minHeight: 160)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(.separator)))
                Text("笔记只存本机（同步时随收藏一起合并），在「我的 → 收藏与笔记」里查看。")
                    .font(.caption).foregroundColor(.secondary)
                Spacer()
            }
            .padding()
            .navigationTitle("我的笔记")
            .navigationBarItems(
                leading: Button("取消") { presentationMode.wrappedValue.dismiss() },
                trailing: Button("保存") {
                    store.setNote(q, note: text.trimmingCharacters(in: .whitespacesAndNewlines))
                    presentationMode.wrappedValue.dismiss()
                })
            .onAppear { text = store.favItem(q.key)?.note ?? "" }
        }
    }
}

// MARK: - 即时判分答题（随堂测 / 时政刷题共用）
struct InstantQuizView: View {
    let title: String
    let questions: [QuizQ]
    var passLine: Int? = nil
    var onAnswer: ((QuizQ, Bool) -> Void)? = nil
    var onFinish: ((Int, Int) -> Void)? = nil
    @EnvironmentObject var store: Store
    @Environment(\.presentationMode) var presentationMode
    @State private var idx = 0
    @State private var picked: Int? = nil
    @State private var score = 0
    @State private var finished = false
    @State private var reported = false
    // 答题中不写 store:改 @Published 会触发祖先 List 重建并弹回详情页,
    // 先缓冲,交卷/关闭时一次性落盘
    @State private var pending: [(QuizQ, Bool, Int)] = [] // 含每题秒数,落盘判假会
    @State private var pendingErr: [Int: String] = [:]
    @State private var pickedErr: String? = nil
    @State private var startAt = Date()
    @State private var lastSecs = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if finished {
                    VStack(spacing: 14) {
                        Text("本组完成").font(.title).bold()
                        Text("\(score) / \(questions.count)").font(.largeTitle).bold().foregroundColor(kTeal)
                        if let p = passLine {
                            Text(score >= p ? "过关！（过关线 \(p) 分）" : "未过关（过关线 \(p) 分），回看讲解和错题解析再测。")
                                .foregroundColor(score >= p ? .green : .orange)
                                .multilineTextAlignment(.center)
                        }
                        Text("错题已自动进错题本（「我的」里）。").font(.caption).foregroundColor(.secondary)
                    }.frame(maxWidth: .infinity).padding(.top, 60)
                } else if idx < questions.count {
                    let q = questions[idx]
                    HStack {
                        Text("\(idx + 1)/\(questions.count)").font(.caption).foregroundColor(.secondary)
                        Spacer()
                        Text("已对 \(score)").font(.caption).foregroundColor(kTeal)
                    }
                    ProgressView(value: Double(idx + (picked == nil ? 0 : 1)), total: Double(max(questions.count, 1)))
                        .accentColor(kTeal)
                    if let mat = q.material, !mat.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("材料").font(.headline).foregroundColor(kTeal)
                            RichText(html: mat, font: .subheadline)
                        }.padding().background(Color(.secondarySystemBackground)).cornerRadius(12)
                    }
                    RichText(html: q.stem)
                    FavNoteBar(q: q)
                    ForEach(Array(q.options.enumerated()), id: \.offset) { i, opt in
                        Button(action: { pick(i) }) {
                            HStack(alignment: .top) {
                                Text(["A","B","C","D","E","F","G","H"][min(i, 7)]).bold()
                                RichText(html: opt)
                                Spacer()
                                if let p = picked {
                                    if i == q.answer { Image(systemName: "checkmark.circle.fill").foregroundColor(.green) }
                                    else if i == p { Image(systemName: "xmark.circle.fill").foregroundColor(.red) }
                                }
                            }.padding().frame(maxWidth: .infinity, minHeight: 54, alignment: .leading).background(bg(i, q)).cornerRadius(14).foregroundColor(.primary)
                        }.disabled(picked != nil)
                    }
                    if picked != nil {
                        if !q.explain.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(picked == q.answer ? "答对了 · 解析" : "答错了 · 解析")
                                    .font(.headline).foregroundColor(picked == q.answer ? .green : .red)
                                RichText(html: q.explain, font: .subheadline)
                            }.padding().background(Color(.secondarySystemBackground)).cornerRadius(12)
                        }
                        if picked != q.answer {
                            ErrTagRow(selected: $pickedErr)
                        } else if lastSecs > timeLimitSecs(q.module) {
                            Text("⚠️ 答对但超时（\(lastSecs)秒），算「假会」：已排进 1/3/7 天复测。")
                                .font(.subheadline).foregroundColor(.orange)
                                .padding().background(Color.orange.opacity(0.12)).cornerRadius(12)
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
        .navigationTitle(title)
        .navigationBarItems(leading: Button("关闭") { presentationMode.wrappedValue.dismiss() }) // 落盘在onDisappear,先dismiss防store变化干扰cover
        .onDisappear { flush() }
    }
    func bg(_ i: Int, _ q: QuizQ) -> Color {
        guard let p = picked else { return Color(.secondarySystemBackground) }
        if i == q.answer { return Color.green.opacity(0.18) }
        if i == p { return Color.red.opacity(0.18) }
        return Color(.secondarySystemBackground)
    }
    func pick(_ i: Int) {
        guard picked == nil, idx < questions.count else { return }
        picked = i
        let q = questions[idx]
        let ok = i == q.answer
        UINotificationFeedbackGenerator().notificationOccurred(ok ? .success : .error)
        if ok { score += 1 }
        lastSecs = max(1, Int(Date().timeIntervalSince(startAt)))
        pending.append((q, ok, lastSecs))
        pickedErr = nil
    }
    func flush() {
        // 幂等:pending清空即防重复;笔记sheet等引起的onDisappear后还能继续答、再落盘
        for (q, ok, secs) in pending {
            if let onAnswer = onAnswer { onAnswer(q, ok) }
            else { store.recordQuizQ(q, correct: ok, secs: secs) }
            if !ok, let code = pendingErr[q.key] { store.tagErr(qid: q.key, code: code) }
        }
        pending = []; pendingErr = [:]
        if finished && !reported { reported = true; onFinish?(score, questions.count) }
    }
    func next() {
        if let code = pickedErr, idx < questions.count { pendingErr[questions[idx].key] = code }
        pickedErr = nil
        picked = nil
        startAt = Date()
        if idx + 1 >= questions.count {
            finished = true // 落盘+onFinish延到关闭/离开(flush),完成页不被store变化弹走
        } else { idx += 1 }
    }
}

// MARK: - 22 课讲解 + 随堂测
struct LessonExample: Codable {
    let s: String; let o: [String]; let a: Int; let w: String
    enum CodingKeys: String, CodingKey { case s, o, a, w }
    init(s: String, o: [String], a: Int, w: String) { self.s = s; self.o = o; self.a = a; self.w = w }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        s = (try? c.decode(String.self, forKey: .s)) ?? ""
        o = (try? c.decode([String].self, forKey: .o)) ?? []
        a = (try? c.decode(Int.self, forKey: .a)) ?? 0
        w = (try? c.decode(String.self, forKey: .w)) ?? ""
    }
}
struct LessonBuiltinQ: Codable {
    let s: String; let o: [String]; let a: Int; let w: String; let f: String?; let d: String?
    enum CodingKeys: String, CodingKey { case s, o, a, w, f, d }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        s = (try? c.decode(String.self, forKey: .s)) ?? ""
        o = (try? c.decode([String].self, forKey: .o)) ?? []
        a = (try? c.decode(Int.self, forKey: .a)) ?? 0
        w = (try? c.decode(String.self, forKey: .w)) ?? ""
        f = try? c.decode(String.self, forKey: .f)
        d = try? c.decode(String.self, forKey: .d)
    }
}
struct Lesson: Codable, Identifiable {
    let id: String; let mod: String; let title: String; let mins: Int; let real: Bool?
    let intro: [String]; let method: [String]
    let ex: LessonExample; let ex2: LessonExample?
    let traps: [String]; let sum: String?; let data: String?
    let quiz: [LessonBuiltinQ]
    enum CodingKeys: String, CodingKey {
        case id, mod, title, mins, real, intro, method, ex, ex2, traps, sum, data, quiz
    }
    // 容错解码:任一字段缺失/类型不符只降级该字段,绝不让整表22课变空白
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? ""
        mod = (try? c.decode(String.self, forKey: .mod)) ?? ""
        title = (try? c.decode(String.self, forKey: .title)) ?? "课程"
        mins = (try? c.decode(Int.self, forKey: .mins)) ?? 0
        real = try? c.decode(Bool.self, forKey: .real)
        intro = (try? c.decode([String].self, forKey: .intro)) ?? []
        method = (try? c.decode([String].self, forKey: .method)) ?? []
        ex = (try? c.decode(LessonExample.self, forKey: .ex))
            ?? LessonExample(s: "", o: [], a: 0, w: "")
        ex2 = try? c.decode(LessonExample.self, forKey: .ex2)
        traps = (try? c.decode([String].self, forKey: .traps)) ?? []
        sum = try? c.decode(String.self, forKey: .sum)
        data = try? c.decode(String.self, forKey: .data)
        quiz = (try? c.decode([LessonBuiltinQ].self, forKey: .quiz)) ?? []
    }
}
let kAdvLessons: Set<String> = ["L6","L8","L10","L14","L15","L16","L17","L18","L19","L21","L22"]
let kLessons: [Lesson] = {
    guard let data = Data(base64Encoded: kLessonsB64.joined()),
          let v = try? JSONDecoder().decode([Lesson].self, from: data) else { return [] }
    return v
}()
func lessonQuizTotal(_ l: Lesson) -> Int {
    if l.mod == "申论" {
        var n = 0
        for x in kLessons { if x.mod == "申论" { n += x.quiz.count }; if x.id == l.id { break } }
        return min(10, n)
    }
    return 10
}
func lessonPassLine(_ l: Lesson) -> Int { lessonPassLine(l, total: lessonQuizTotal(l)) }
func lessonPassLine(_ l: Lesson, total: Int) -> Int {
    // 按实际抽到题数折算:离线兜底只有5题时过关线不能仍按10题算
    let rate = kAdvLessons.contains(l.id) ? 0.8 : 0.7
    return Int(ceil(Double(max(total, 1)) * rate))
}
// 0基础学习顺序:基础打底 -> 进阶提速 -> 申论专项(层内按课号),
// 继续学习/上一课提醒都按这个顺序,不让新手自己猜先学哪课
func lessonSequence() -> [Lesson] {
    kLessons.filter { $0.mod != "申论" && !kAdvLessons.contains($0.id) }
        + kLessons.filter { $0.mod != "申论" && kAdvLessons.contains($0.id) }
        + kLessons.filter { $0.mod == "申论" }
}
func nextUnpassedLesson(passed: Set<String>) -> Lesson? {
    lessonSequence().first { !passed.contains($0.id) }
}
// 学完直达刷题:课 -> 粉笔小类(catKey, 标题);申论课返回 nil,不跳行测
func lessonPracticeTargetFor(_ id: String) -> (String, String)? {
    switch id {
    case "L1": return ("言语理解与表达/逻辑填空", "逻辑填空")
    case "L2": return ("言语理解与表达/片段阅读", "片段阅读")
    case "L3": return ("言语理解与表达/语句表达", "语句表达")
    case "L4": return ("判断推理/图形推理", "图形推理")
    case "L5": return ("判断推理/定义判断", "定义判断")
    case "L6": return ("判断推理/逻辑判断", "逻辑判断")
    case "L7": return ("数量关系/方程与经济利润", "方程与经济利润")
    case "L8": return ("数量关系/行程与工程", "行程与工程")
    case "L9": return ("资料分析/增长", "增长")
    case "L10": return ("资料分析/比重与平均数", "比重与平均数")
    case "L11": return ("常识判断/法律常识", "法律常识")
    case "L12": return ("常识判断/科技常识", "科技常识")
    case "L15": return ("言语理解与表达/细节判断", "细节判断")
    case "L16": return ("判断推理/真假推理", "真假推理")
    case "L17": return ("数量关系/几何", "几何")
    case "L18": return ("数量关系/浓度与年龄", "浓度与年龄")
    case "L19": return ("资料分析/综合分析", "综合分析")
    case "L20": return ("政治理论", "政治理论 · 全部")
    default: return nil
    }
}
func prevLessonInSequence(_ l: Lesson) -> Lesson? {
    let seq = lessonSequence()
    guard let i = seq.firstIndex(where: { $0.id == l.id }), i > 0 else { return nil }
    return seq[i - 1]
}
// 每课五步清单:0基础照着一步步走,不用一次学完
let kZeroSteps = ["读懂概念(不懂的词先圈出来)", "记住方法步骤(能自己复述)",
                  "例题先自己选,再看解析", "看易错点(想想自己会不会错)",
                  "随堂测过关(没过关就回看再测)"]

struct LessonListView: View {
    @EnvironmentObject var store: Store
    // 教学三层:基础打底(非进阶非申论) / 进阶提速(进阶非申论) / 申论弱项专项(mod==申论)
    var basicLessons: [(offset: Int, element: Lesson)] {
        Array(kLessons.enumerated()).filter { $0.element.mod != "申论" && !kAdvLessons.contains($0.element.id) }
    }
    var advLessons: [(offset: Int, element: Lesson)] {
        Array(kLessons.enumerated()).filter { $0.element.mod != "申论" && kAdvLessons.contains($0.element.id) }
    }
    var shenlunLessons: [(offset: Int, element: Lesson)] {
        Array(kLessons.enumerated()).filter { $0.element.mod == "申论" }
    }
    var passedCount: Int { store.roundPassedCount }
    var nextLesson: Lesson? { store.nextRoundLesson }
    var body: some View {
        List {
            if kLessons.isEmpty {
                Text("课程数据加载失败，请重装最新版或联系我修复。")
                    .foregroundColor(.red)
            }
            Section(header: Text("第\(store.lessonRound)轮总进度 · 先教后测 · 反复学")) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("本轮已过关 \(passedCount)/\(kLessons.count) 课").font(.headline)
                        Spacer()
                        Text(kLessons.isEmpty ? "—" : "\(passedCount * 100 / max(kLessons.count, 1))%")
                            .font(.headline).foregroundColor(kTeal)
                    }
                    ProgressView(value: Double(passedCount), total: Double(max(kLessons.count, 1)))
                        .accentColor(kTeal)
                    Text("三层走：基础打底 → 进阶提速 → 申论弱项专项；22课学完开新一轮,每轮重新过关,掌握轮数比进度。历史过关 \(store.historyPassedCount)/\(kLessons.count)。")
                        .font(.caption).foregroundColor(.secondary)
                }.padding(.vertical, 4)
            }
            Section(header: Text("0基础路线 · 继续学习")) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("一天一课就够：先懂方法 → 例题自己做 → 随堂测过关，没过关不进下一课；错题写一句话经验,1/3/7天空白复测。")
                        .font(.caption).foregroundColor(.secondary)
                    if let nx = nextLesson {
                        NavigationLink(destination: LessonDetailView(lesson: nx)) {
                            Text("▶ 继续学习：\(nx.id) \(nx.title)（约\(nx.mins)分钟）")
                                .font(.subheadline.bold()).foregroundColor(kTeal)
                        }
                    } else if !kLessons.isEmpty {
                        Text(store.redSpotCount > 0
                             ? "本轮22课全部过关 🎉 先攻红标弱项 \(store.redSpotCount) 项+错题,再开新轮。"
                             : "本轮22课全部过关 🎉 无红标,可以开新一轮了。")
                            .font(.subheadline.bold()).foregroundColor(.green)
                        StartNewRoundButton()
                    }
                }.padding(.vertical, 4)
            }
            Section(header: lessonHeader("第一层 · 基础打底",
                                         "目标：先懂方法、会做基础题 · 过关线 ≥7/10", basicLessons)) {
                ForEach(basicLessons, id: \.offset) { i, l in lessonRow(i, l) }
            }
            Section(header: lessonHeader("第二层 · 进阶提速",
                                         "目标：提速与难题突破 · 过关线 ≥8/10", advLessons)) {
                ForEach(advLessons, id: \.offset) { i, l in lessonRow(i, l) }
            }
            Section(header: lessonHeader("第三层 · 申论弱项专项",
                                         "目标：补申论弱项、按题型练 · 过关线按题数折算（基础7成/进阶8成）", shenlunLessons)) {
                ForEach(shenlunLessons, id: \.offset) { i, l in lessonRow(i, l) }
            }
        }.navigationTitle("22课讲解")
    }
    func lessonHeader(_ title: String, _ subtitle: String,
                      _ items: [(offset: Int, element: Lesson)]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline.bold()).foregroundColor(.primary)
            Text("\(subtitle) · 本层本轮过关 \(items.filter { store.isRoundPassed($0.element.id) }.count)/\(items.count)")
                .font(.caption).foregroundColor(.secondary)
        }
    }
    func lessonRow(_ i: Int, _ l: Lesson) -> some View {
        NavigationLink(destination: LessonDetailView(lesson: l)) {
            HStack(spacing: 12) {
                Text("\(i + 1)").font(.caption).bold().foregroundColor(.white)
                    .frame(width: 26, height: 26)
                    .background(store.isRoundPassed(l.id) ? Color.green : kTeal)
                    .cornerRadius(13)
                VStack(alignment: .leading, spacing: 3) {
                    Text(l.title).font(.subheadline)
                    Text("\(l.mod) · \(l.mins) 分钟\(kAdvLessons.contains(l.id) ? " · 进阶" : " · 基础")")
                        .font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                if nextLesson?.id == l.id {
                    Text("下一课").font(.caption2.bold()).foregroundColor(.white)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color.orange).cornerRadius(6)
                }
                if let r = store.lessonProg[l.id], r.attempts > 0 {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(store.isRoundPassed(l.id) ? "本轮已过关 \(r.best)/\(r.total)"
                             : r.passed ? "待轮回 \(r.best)/\(r.total)" : "最高 \(r.best)/\(r.total)")
                            .font(.caption)
                            .foregroundColor(store.isRoundPassed(l.id) ? .green : .orange)
                        if store.passRounds(l.id) > 0 {
                            Text("掌握\(store.passRounds(l.id))轮").font(.caption2).foregroundColor(kTeal)
                        }
                    }
                }
            }
        }
    }
}

struct LessonDetailView: View {
    let lesson: Lesson
    @EnvironmentObject var store: Store
    @State private var exPicked: Int? = nil
    @State private var diag1Picked: Int? = nil
    @State private var diag2Picked: Int? = nil
    @State private var ex2Picked: Int? = nil
    @State private var stepsDone: Set<Int> = []
    @State private var quizQuestions: [QuizQ]? = nil
    @State private var loadingQuiz = false
    @State private var quizError: String? = nil

    var lessonPracticeTarget: (String, String)? { lessonPracticeTargetFor(lesson.id) }
    var shenlunTypeText: String {
        switch lesson.id {
        case "L13": return "归纳概括题"
        case "L14": return "对策与公文题"
        case "L21": return "综合分析题"
        case "L22": return "文章写作题"
        default: return "对应题型"
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(lesson.title).font(.title2).bold()
                    Text("\(lesson.mod) · 建议 \(lesson.mins) 分钟 · 随堂测 \(lessonQuizTotal(lesson)) 道 · \(lessonPassLine(lesson)) 分过关")
                        .font(.caption).foregroundColor(.secondary)
                    if let r = store.lessonProg[lesson.id], r.attempts > 0 {
                        Text("第\(store.lessonRound)轮\(store.isRoundPassed(lesson.id) ? "本轮已过关" : r.passed ? "待轮回重学" : "未过关") · 已掌握\(store.passRounds(lesson.id))轮 · 上次 \(r.last)/\(r.total) · 最高 \(r.best)/\(r.total) · 测过 \(r.attempts) 次")
                            .font(.caption).foregroundColor(store.isRoundPassed(lesson.id) ? .green : .orange)
                    } else {
                        Text("第\(store.lessonRound)轮 · 本课还没学,先微诊断摸底。")
                            .font(.caption).foregroundColor(.secondary)
                    }
                }
                LoopStepsBar()
                Text("知识点 \(kpIdForLesson(lesson.id)) · 本课错题 \(store.wrong.filter { $0.kpId == kpIdForLesson(lesson.id) }.count) 道 · 待复测 \(store.reviewQueue.filter { $0.kpId == kpIdForLesson(lesson.id) }.count) 道")
                    .font(.caption).foregroundColor(.secondary)
                section("这节课学完能做到") {
                    Text("用本课方法做对口题，随堂测拿到 \(lessonPassLine(lesson))/\(lessonQuizTotal(lesson)) 分过关。0基础不用一次学完：讲解约\(max(10, lesson.mins - 25))分钟 → 例题自己做约10分钟 → 随堂测约15分钟，中间可以休息。")
                        .font(.subheadline)
                    if let prev = prevLessonInSequence(lesson),
                       !store.isRoundPassed(prev.id) {
                        Text("⚠️ 建议先过关上一课 \(prev.id)「\(prev.title)」（本轮），地基没打好这课会越学越糊涂（也可以先看，不强拦）。")
                            .font(.subheadline).foregroundColor(.orange)
                    }
                }
                section("五步清单 · 照着走（已完成 \(stepsDone.count)/\(kZeroSteps.count)）") {
                    ForEach(Array(kZeroSteps.enumerated()), id: \.offset) { i, t in
                        Button(action: {
                            if stepsDone.contains(i) { stepsDone.remove(i) } else { stepsDone.insert(i) }
                        }) {
                            HStack(spacing: 8) {
                                Text(stepsDone.contains(i) ? "☑" : "☐")
                                    .foregroundColor(stepsDone.contains(i) ? .green : .secondary)
                                Text(t).font(.subheadline)
                                    .foregroundColor(stepsDone.contains(i) ? .secondary : .primary)
                                Spacer()
                            }
                        }.buttonStyle(.plain)
                    }
                    Text("点一行打勾。五步全勾再进下一课，掌握比赶进度重要。")
                        .font(.caption).foregroundColor(.secondary)
                }
                section("微诊断 · 先测后学") {
                    Text("先做 2 道（不会没关系，错了正好知道补哪）。").font(.caption).foregroundColor(.secondary)
                    ForEach(Array(lesson.quiz.prefix(2).enumerated()), id: \.offset) { di, dq in
                        exampleView(LessonExample(s: dq.s, o: dq.o, a: dq.a, w: dq.w),
                                    picked: di == 0 ? $diag1Picked : $diag2Picked)
                    }
                }
                section("认知导入 · 概念与方法") {
                    if lesson.intro.isEmpty && lesson.method.isEmpty {
                        Text("本课讲解数据缺失，请更新到最新版。").foregroundColor(.red)
                    }
                    ForEach(Array(lesson.intro.enumerated()), id: \.offset) { _, p in
                        RichText(html: p)
                    }
                    ForEach(Array(lesson.method.enumerated()), id: \.offset) { i, p in
                        HStack(alignment: .top, spacing: 8) {
                            Text("\(i + 1).").bold().foregroundColor(kTeal)
                            RichText(html: p)
                        }
                    }
                }
                section("例题带做 · 先选再看解析") {
                    exampleView(lesson.ex, picked: $exPicked)
                    if let ex2 = lesson.ex2 { exampleView(ex2, picked: $ex2Picked) }
                }
                section("易错点") {
                    ForEach(Array(lesson.traps.enumerated()), id: \.offset) { _, p in
                        HStack(alignment: .top, spacing: 8) {
                            Text("•").bold().foregroundColor(.orange)
                            RichText(html: p)
                        }
                    }
                }
                if let sum = lesson.sum, !sum.isEmpty {
                    section("一句话记住 · 本课小结") { RichText(html: sum) }
                }
                if let r = store.lessonProg[lesson.id], !r.passed {
                    section("没过关怎么办") {
                        Text("还差 \(max(0, lessonPassLine(lesson) - r.best)) 分，别硬进下一课：①回看上面易错点 ②例题重新自己做一遍 ③点下面换一组题再测。测到过关为止，这课才算学会。")
                            .font(.subheadline)
                    }
                } else if store.isRoundPassed(lesson.id) {
                    section("本轮已过关 · 下一步") {
                        Text("先直达刷题巩固10道，错题写一句话经验并等1/3/7天复测，再进下一课。下一轮回来还要再过关一次,掌握轮数+1才算真掌握。")
                            .font(.subheadline)
                    }
                } else if store.lessonProg[lesson.id]?.passed == true {
                    section("轮回重学 · 本轮待过关") {
                        Text("上一轮过关过(已掌握\(store.passRounds(lesson.id))轮),本轮重新学一遍再测:先微诊断看还记得多少,忘了的方法回看讲解,随堂测过关才算本轮完成。")
                            .font(.subheadline)
                    }
                }
                if let e = quizError {
                    Text("抽题失败：\(e)").foregroundColor(.red).font(.subheadline)
                }
                if let qs = quizQuestions {
                    Button(action: {
                        store.quizCover = QuizCover(
                            title: lesson.title + " · 随堂测",
                            questions: qs.map { var q = $0; q.kpId = kpIdForLesson(lesson.id); return q },
                            passLine: lessonPassLine(lesson, total: qs.count),
                            onFinish: { score, total in
                                store.recordLesson(id: lesson.id, title: lesson.title,
                                                   score: score, total: total,
                                                   passLine: lessonPassLine(lesson, total: total))
                            })
                    }) {
                        Text("进入随堂测（\(qs.count) 道）")
                            .frame(maxWidth: .infinity).padding()
                            .background(kTeal).foregroundColor(.white).cornerRadius(12)
                    }
                    Button("换一组题") { Task { await loadQuiz() } }
                        .frame(maxWidth: .infinity)
                } else {
                    Button(action: { Task { await loadQuiz() } }) {
                        Text(loadingQuiz ? "正在抽题…" : "开始随堂测（\(lessonQuizTotal(lesson)) 道）")
                            .frame(maxWidth: .infinity).padding()
                            .background(kTeal).foregroundColor(.white).cornerRadius(12)
                    }.disabled(loadingQuiz)
                }
                if let target = lessonPracticeTarget {
                    NavigationLink(destination: QuizView(catKey: target.0, title: target.1, count: 10).environmentObject(store)) {
                        Text("学完直达刷题：\(target.1) · 10题")
                            .frame(maxWidth: .infinity).padding()
                            .background(kTeal.opacity(0.12)).foregroundColor(kTeal).cornerRadius(12)
                    }
                } else if lesson.mod == "申论" {
                    Text("申论课不跳行测：去底部「申论」页签，按题型练本课的\(shenlunTypeText)，再对照要点复盘。")
                        .font(.subheadline).foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading).padding()
                        .background(Color(.secondarySystemBackground)).cornerRadius(12)
                }
                Text(lesson.mod == "申论"
                     ? "申论课用本课累计内置题（与网页版一致，L13 为 5 道）。"
                     : "随堂测从本课对口题池抽 10 道（真题优先），首次需联网下载分片，之后离线。")
                    .font(.caption).foregroundColor(.secondary)
            }.padding()
        }
        .navigationTitle("第\(lesson.id.dropFirst())课")
    }
    func stepHint(_ t: String) -> some View {
        Text(t).font(.caption.bold()).foregroundColor(kTeal)
            .frame(maxWidth: .infinity).padding(.vertical, 8)
            .background(kTeal.opacity(0.12)).cornerRadius(10)
    }
    func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline).foregroundColor(kTeal)
            content()
        }.padding().frame(maxWidth: .infinity, alignment: .leading)
         .background(Color(.secondarySystemBackground)).cornerRadius(12)
    }
    func exampleView(_ ex: LessonExample, picked: Binding<Int?>) -> some View {
        // 0基础例题:先自己选再看解析,选错立刻知道错在哪,不许只看不做
        VStack(alignment: .leading, spacing: 8) {
            if let data = lesson.data, !data.isEmpty { RichText(html: data, font: .subheadline) }
            RichText(html: ex.s)
            if picked.wrappedValue == nil {
                Text("先自己选一个，再看解析 👇").font(.caption.bold()).foregroundColor(kTeal)
            }
            ForEach(Array(ex.o.enumerated()), id: \.offset) { i, opt in
                Button(action: { if picked.wrappedValue == nil { picked.wrappedValue = i } }) {
                    HStack(alignment: .top, spacing: 8) {
                        Text(["A","B","C","D","E","F"][min(i, 5)] + ".").bold()
                            .foregroundColor(picked.wrappedValue != nil && i == ex.a ? .green
                                             : (picked.wrappedValue == i ? .red : .primary))
                        RichText(html: opt)
                        Spacer()
                        if picked.wrappedValue != nil && i == ex.a {
                            Text("✓").bold().foregroundColor(.green)
                        } else if picked.wrappedValue == i {
                            Text("✗").bold().foregroundColor(.red)
                        }
                    }
                    .padding(8)
                    .background(picked.wrappedValue != nil && i == ex.a ? Color.green.opacity(0.12)
                                : (picked.wrappedValue == i ? Color.red.opacity(0.10) : Color.clear))
                    .cornerRadius(8)
                }.buttonStyle(.plain)
            }
            if let pk = picked.wrappedValue {
                Text(pk < 0 ? "答案：\(["A","B","C","D","E","F"][min(ex.a, 5)])"
                     : (pk == ex.a ? "选对了 ✓ 方法对上了" : "选错了 ✗ 看解析错在哪一步"))
                    .bold().foregroundColor(pk == ex.a ? .green : .orange)
                RichText(html: ex.w, font: .subheadline)
                Button("再想一次（重做例题）") { picked.wrappedValue = nil }.foregroundColor(kTeal)
            } else {
                Button("实在不会，直接看解析") { picked.wrappedValue = -1 }.foregroundColor(.secondary)
            }
        }
    }
    func loadQuiz() async {
        loadingQuiz = true; quizError = nil
        do {
            quizQuestions = try await drawLessonQuestions(lesson, store: store)
            if quizQuestions?.isEmpty == true { throw NSError(domain: "kaogong", code: 3,
                userInfo: [NSLocalizedDescriptionKey: "没抽到题，请联网后重试"]) }
        } catch { quizError = error.localizedDescription }
        loadingQuiz = false
    }
}

// 随堂测抽题：申论课累计内置题；其余按 lesson-questions.json 对口池抽（真题优先），不足时模块随机补
func drawLessonQuestions(_ lesson: Lesson, store: Store) async throws -> [QuizQ] {
    if lesson.mod == "申论" {
        var all: [QuizQ] = []
        for l in kLessons {
            if l.mod == "申论" {
                for q in l.quiz {
                    all.append(QuizQ(key: stableIntKey(q.s, q.o, q.a), stem: q.s, options: q.o,
                                     answer: q.a, explain: q.w, material: q.d ?? l.data,
                                     module: "申论", qid: nil))
                }
            }
            if l.id == lesson.id { break }
        }
        return Array(all.shuffled().prefix(10))
    }
    let modId: String
    if lesson.id == "L4" { modId = "graphic" }
    else {
        modId = ["言语理解": "verbal", "判断推理": "logic", "数量关系": "math",
                 "资料分析": "data", "常识判断": "common"][lesson.mod] ?? "verbal"
    }
    var matched: [BankQ] = []
    if let data = try? await store.fetchData("lesson-questions.json"),
       let idx = try? JSONDecoder().decode([String: [String: [Int]]].self, from: data),
       let files = idx[lesson.id] {
        var pairs: [(String, Int)] = []
        for (file, ids) in files { for id in ids { pairs.append((file, id)) } }
        let take = Array(pairs.shuffled().prefix(30))
        var byFile: [String: Set<Int>] = [:]
        for (f, id) in take { byFile[f, default: []].insert(id) }
        for (file, want) in byFile {
            if let d = try? await store.fetchData(file),
               let arr = try? JSONDecoder().decode([BankQ].self, from: d) {
                for q in arr where q.id != nil && want.contains(q.id!) { matched.append(q) }
            }
        }
    }
    matched = matched.filter { $0.o.count >= 2 && $0.a >= 0 && $0.a < $0.o.count && !$0.s.isEmpty }
    matched.sort { ($0.real == true ? 1 : 0) > ($1.real == true ? 1 : 0) }
    var out = Array(matched.prefix(10)).map { QuizQ(bank: $0, module: lesson.mod) }
    if out.count < 10 {
        // 对口题不足：模块分片随机补（与网页版 markFallback 一致，解析注明）
        if let module = kModules.first(where: { $0.id == modId }),
           let chunk = module.chunks.randomElement(),
           let d = try? await store.fetchData(chunk),
           let arr = try? JSONDecoder().decode([BankQ].self, from: d) {
            let have = Set(out.map { $0.key })
            let extra = arr.filter { $0.o.count >= 2 && $0.a >= 0 && $0.a < $0.o.count && !$0.s.isEmpty
                && !have.contains($0.id ?? -1) }.shuffled()
            for q in extra.prefix(10 - out.count) {
                var qq = QuizQ(bank: q, module: lesson.mod)
                qq.explain += "\n（本题为模块随机抽题，本课对口题不足。）"
                out.append(qq)
            }
        }
    }
    if out.isEmpty {
        // 完全抽不到（离线且无缓存）：退回本课内置题，不让用户卡死
        out = lesson.quiz.map {
            QuizQ(key: stableIntKey($0.s, $0.o, $0.a), stem: $0.s, options: $0.o, answer: $0.a,
                  explain: $0.w, material: $0.d ?? lesson.data, module: lesson.mod, qid: nil)
        }
    }
    return out
}


// MARK: - 时政（快照 + Supabase 云端实时，合并规则与网页版 szMergeCloud 一致）
struct SZItem: Codable { var d: String; var t: String; var star: Bool; var s: String; var p: String; var src: String; var url: String; var c: String? }
struct SZMonth: Codable { var key: String; var label: String; var items: [SZItem] }
struct SZQuestion: Codable { var q: String; var opts: [String]; var a: Int; var e: String }
struct SZData: Codable { var months: [SZMonth]; var questions: [SZQuestion] }
struct SZItemRow: Codable {
    let id: String; let month: Int; let idx: Int?
    let d: String?; let t: String?; let star: Bool?; let s: String?; let p: String?
    let src: String?; let url: String?; let c: String?
    enum CodingKeys: String, CodingKey { case id, month, idx, d, t, star, s, p, src, url, c }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        month = (try? c.decode(Int.self, forKey: .month)) ?? Int((try? c.decode(String.self, forKey: .month)) ?? "") ?? 0
        idx = try? c.decode(Int.self, forKey: .idx)
        d = (try? c.decode(String.self, forKey: .d)) ?? (try? c.decode(Int.self, forKey: .d)).map { String(format: "%02d", $0) }
        t = try? c.decode(String.self, forKey: .t)
        if let b = try? c.decode(Bool.self, forKey: .star) { star = b }
        else if let n = try? c.decode(Int.self, forKey: .star) { star = n != 0 }
        else { star = nil }
        s = try? c.decode(String.self, forKey: .s)
        p = try? c.decode(String.self, forKey: .p)
        src = try? c.decode(String.self, forKey: .src)
        url = try? c.decode(String.self, forKey: .url)
        self.c = try? c.decode(String.self, forKey: .c)
    }
}
struct SZQuestionRow: Codable { let id: Int; let q: String; let opts: [String]; let a: Int; let e: String? }

func mergeShizhengCloud(_ snap: SZData, items: [SZItemRow], questions: [SZQuestionRow]) -> SZData {
    var months: [SZMonth] = []
    var idsByMonth: [[String]] = []
    for m in 0..<12 {
        let mo = m < snap.months.count ? snap.months[m] : SZMonth(key: "", label: "\(m + 1) 月", items: [])
        months.append(mo)
        idsByMonth.append(mo.items.indices.map { String(format: "2026-%02d-%03d", m + 1, $0) })
    }
    for r in items {
        let mi = r.month - 1
        guard mi >= 0, mi < 12 else { continue }
        let item = SZItem(d: r.d ?? "", t: r.t ?? "", star: r.star ?? false, s: r.s ?? "",
                          p: r.p ?? "", src: r.src ?? "", url: r.url ?? "", c: r.c)
        if let found = idsByMonth[mi].firstIndex(of: r.id) {
            months[mi].items[found] = item
        } else {
            months[mi].items.append(item); idsByMonth[mi].append(r.id)
        }
    }
    for m in 0..<12 {
        let order = idsByMonth[m].indices.sorted { idsByMonth[m][$0] < idsByMonth[m][$1] }
        months[m].items = order.map { months[m].items[$0] }
    }
    var qs = snap.questions
    for q in questions.sorted(by: { $0.id < $1.id }) {
        let qq = SZQuestion(q: q.q, opts: q.opts, a: q.a, e: q.e ?? "")
        if q.id >= 0 && q.id < qs.count { qs[q.id] = qq }
        else if q.id == qs.count { qs.append(qq) }
        // 云端 id 跳号直接丢弃，不让下标错位（同网页版）
    }
    return SZData(months: months, questions: qs)
}

struct ShizhengView: View {
    @EnvironmentObject var store: Store
    @State private var data: SZData? = nil
    @State private var source = ""
    @State private var loading = true
    @State private var failed = false
    @State private var quiz: [QuizQ]? = nil
    @State private var quizMode = "random"

    var totalItems: Int { data?.months.reduce(0) { $0 + $1.items.count } ?? 0 }
    var body: some View {
        Group {
            if loading {
                VStack(spacing: 12) { ProgressView(); Text("加载时政…").foregroundColor(.secondary) }
            } else if failed || data == nil {
                VStack(spacing: 12) {
                    Text("时政数据没加载到，首次打开需要联网").foregroundColor(.secondary)
                    Button("重试") { Task { await load() } }
                }
            } else if let d = data {
                List {
                    Section(header: Text("2026 年时政 · \(totalItems) 条 · 刷题 \(d.questions.count) 道")) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(source).font(.caption).foregroundColor(.secondary)
                            if store.syncKey.isEmpty {
                                Text("未配置云端同步 key，显示的可能不是最新；去「我的」粘贴 key 后自动拉云端最新。")
                                    .font(.caption).foregroundColor(.orange)
                            }
                            HStack(spacing: 12) {
                                Button("开始刷题（10 道）") { startQuiz(redo: false) }
                                    .padding(.horizontal, 14).padding(.vertical, 8)
                                    .background(kTeal).foregroundColor(.white).cornerRadius(10)
                                if !store.szWrong.isEmpty {
                                    Button("错题重做（\(store.szWrong.count)）") { startQuiz(redo: true) }
                                        .padding(.horizontal, 14).padding(.vertical, 8)
                                        .background(kTeal.opacity(0.15)).foregroundColor(kTeal).cornerRadius(10)
                                }
                            }
                            if let last = store.szHistory.last {
                                Text("累计 \(store.szHistory.count) 组 · 最近一组 \(last.score)/\(last.total) · 错题 \(store.szWrong.count) 道")
                                    .font(.caption).foregroundColor(.secondary)
                            }
                            if let qs = quiz {
                                Button(action: {
                                    store.quizCover = QuizCover(
                                        title: quizMode == "redo" ? "时政错题重做" : "时政刷题",
                                        questions: qs,
                                        onAnswer: { q, ok in if !ok, let id = q.qid { szPendingWrong.append(id) } },
                                        onFinish: { score, total in finishQuiz(score: score, total: total, qs: qs) })
                                }) {
                                    Text("进入刷题（\(qs.count) 道）").foregroundColor(kTeal).bold()
                                }
                            }
                        }.padding(.vertical, 4)
                    }
                    ForEach(Array(d.months.enumerated()), id: \.offset) { _, mo in
                        if !mo.items.isEmpty {
                            Section(header: Text("2026 年 \(mo.label) · \(mo.items.count) 条")) {
                                ForEach(Array(mo.items.enumerated()), id: \.offset) { _, it in
                                    NavigationLink(destination: SZItemView(month: mo.label, item: it)) {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text("\(it.d) 日 · \(it.t)\(it.star ? " ★" : "")").font(.subheadline)
                                            Text(it.s).font(.caption).foregroundColor(.secondary).lineLimit(2)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    if !store.szWrong.isEmpty {
                        Section(header: Text("时政错题本（\(store.szWrong.count) 道）")) {
                            ForEach(store.szWrong.keys.sorted { (Int($0) ?? 0) < (Int($1) ?? 0) }, id: \.self) { k in
                                if let id = Int(k), id < d.questions.count {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(d.questions[id].q).font(.subheadline)
                                        Text("正确答案：\(d.questions[id].opts.indices.contains(d.questions[id].a) ? d.questions[id].opts[d.questions[id].a] : "") · 错 \(store.szWrong[k] ?? 0) 次")
                                            .font(.caption).foregroundColor(.secondary)
                                        Text(d.questions[id].e).font(.caption).foregroundColor(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("每月时政")
        .task { if data == nil { await load() } }
    }
    func startQuiz(redo: Bool) {
        guard let d = data else { return }
        szPendingWrong = []
        let ids: [Int]
        if redo {
            ids = store.szWrong.keys.compactMap { Int($0) }.filter { $0 < d.questions.count }.shuffled()
            quizMode = "redo"
        } else {
            ids = Array(d.questions.indices.shuffled().prefix(10))
            quizMode = "random"
        }
        quiz = ids.map { id in
            let q = d.questions[id]
            let order = Array(q.opts.indices).shuffled()
            return QuizQ(key: stableIntKey(q.q, q.opts, q.a), stem: q.q,
                         options: order.map { q.opts[$0] }, answer: order.firstIndex(of: q.a) ?? 0,
                         explain: q.e, material: nil, module: "时政", qid: id)
        }
    }
    func finishQuiz(score: Int, total: Int, qs: [QuizQ]) {
        // InstantQuizView 只回调总分；错题 id 由答题过程记录在 szPendingWrong
        store.recordShizheng(score: score, total: total, mode: quizMode, wrongIds: szPendingWrong)
        szPendingWrong = []
        // 不清 quiz:结果页还在显示,清掉会让导航目标变空并弹回上一页;
        // 返回后点「开始刷题」会重新抽一组覆盖
    }
    func load() async {
        loading = true; failed = false
        do {
            let snapData = try await store.fetchData("shizheng.json", fresh: true)
            let snap = try JSONDecoder().decode(SZData.self, from: snapData)
            var merged = snap
            source = "内置快照（联网后重新进入会自动拉云端最新）"
            // 云端缓存先兜底
            let cacheFile = store.cacheDir.appendingPathComponent("shizheng-cloud-cache.json")
            if let cd = try? Data(contentsOf: cacheFile),
               let cached = try? JSONDecoder().decode(SZData.self, from: cd) {
                merged = cached; source = "本机缓存（上次拉取，离线也能看）"
            }
            if !store.syncKey.isEmpty {
                if let cloud = await fetchShizhengCloud(snap: snap) {
                    merged = cloud
                    source = "云端最新（打开自动拉取）"
                    if let enc = try? JSONEncoder().encode(cloud) {
                        try? enc.write(to: cacheFile, options: .atomic)
                    }
                }
            }
            data = merged
        } catch { failed = true }
        loading = false
    }
    func fetchShizhengCloud(snap: SZData) async -> SZData? {
        let key = store.syncKey
        guard !key.isEmpty else { return nil }
        func get(_ path: String) async throws -> Data {
            var req = URLRequest(url: URL(string: kSupabaseURL + path)!)
            req.timeoutInterval = 6
            req.setValue(key, forHTTPHeaderField: "apikey")
            req.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            let (d, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
                throw NSError(domain: "sz", code: (resp as? HTTPURLResponse)?.statusCode ?? 0)
            }
            return d
        }
        do {
            async let itemsData = get("/rest/v1/shizheng_items?select=*&order=month.asc,idx.asc")
            async let qsData = get("/rest/v1/shizheng_questions?select=*&order=id.asc")
            let items = try JSONDecoder().decode([SZItemRow].self, from: try await itemsData)
            let qs = try JSONDecoder().decode([SZQuestionRow].self, from: try await qsData)
            return mergeShizhengCloud(snap, items: items, questions: qs)
        } catch { return nil }
    }
}
// 时政答题过程中的错题 id（InstantQuizView onAnswer 收集，交卷时落盘）
var szPendingWrong: [Int] = []

struct SZItemView: View {
    let month: String
    let item: SZItem
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("\(month) \(item.d) 日\(item.star ? " · ★ 本月最重要" : "")")
                    .font(.caption).foregroundColor(kTeal)
                Text(item.t).font(.title3).bold()
                Text(item.s)
                VStack(alignment: .leading, spacing: 6) {
                    Text("考点").font(.headline).foregroundColor(kTeal)
                    Text(item.p).font(.subheadline)
                }.padding().background(Color(.secondarySystemBackground)).cornerRadius(12)
                if let c = item.c, !c.isEmpty {
                    Text("⚠ \(c)").font(.caption).foregroundColor(.orange)
                }
                if let url = URL(string: item.url), !item.url.isEmpty {
                    Link("来源：\(item.src) ↗", destination: url).font(.caption)
                } else {
                    Text("来源：\(item.src)（未取得确切全文链接）").font(.caption).foregroundColor(.secondary)
                }
            }.padding()
        }.navigationTitle("时政条目")
    }
}

// MARK: - 模考（120 题 120 分钟：截止时刻计时 / 暂停遮题 / 答题卡 / 防杀恢复 / 自动交卷）
struct MockPaper: Codable { let id: String; let date: String; let title: String; let items: [BankQ] }
let kMocks: [(String, String)] = [
    ("mock-01", "模考 1 · 2 月 6 日"), ("mock-02", "模考 2 · 2 月 13 日"),
    ("mock-03", "模考 3 · 2 月 20 日"), ("mock-04", "模考 4 · 2 月 27 日"),
    ("mock-05", "模考 5 · 3 月 6 日"), ("mock-06", "模考 6 · 3 月 10 日"),
]

struct MockListView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        List {
            if let p = store.mockProgress {
                Section(header: Text("未交卷的模考")) {
                    NavigationLink(destination: MockExamView(progress: p).environmentObject(store)) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("继续上次：\(p.title)").bold().foregroundColor(kTeal)
                            Text("第 \(p.idx + 1)/\(p.items.count) 题 · 已答 \(p.picked.filter { $0 >= 0 }.count) 道\(p.paused ? " · 已暂停" : "")")
                                .font(.caption).foregroundColor(.secondary)
                        }
                    }
                    Button("放弃进度，重新开始", role: .destructive) { store.saveMockProgress(nil) }
                }
            }
            Section(header: Text("完整模拟考 · 行测 120 题 120 分钟"),
                    footer: Text("常识 20 / 言语 35 / 数量 15 / 判断 30（图形 10）/ 资料 20。暂停会遮题停表；中途杀掉 App 也能恢复，超时自动交卷。")) {
                ForEach(kMocks, id: \.0) { mk in
                    NavigationLink(destination: MockStartView(mockId: mk.0, label: mk.1).environmentObject(store)) {
                        HStack {
                            Text(mk.1)
                            Spacer()
                            if let best = store.mockHistory.filter({ $0.id == mk.0.uppercased() }).map({ $0.score }).max() {
                                Text("已考 · 最高 \(best)/120").font(.caption).foregroundColor(.secondary)
                            } else {
                                Text("未考").font(.caption).foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }
            if !store.mockHistory.isEmpty {
                Section(header: Text("成绩趋势（最近 \(min(store.mockHistory.count, 10)) 次）")) {
                    MockTrendView(history: Array(store.mockHistory.suffix(10)))
                    ForEach(Array(store.mockHistory.suffix(10).reversed().enumerated()), id: \.offset) { _, h in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(h.title).font(.subheadline)
                                Text(h.day).font(.caption).foregroundColor(.secondary)
                            }
                            Spacer()
                            Text("\(h.score)/\(h.total)").bold().foregroundColor(kTeal)
                        }
                    }
                }
            }
        }.navigationTitle("模拟考试")
    }
}

struct MockTrendView: View {
    let history: [MockHistoryItem]
    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(Array(history.enumerated()), id: \.offset) { _, h in
                VStack(spacing: 4) {
                    Text("\(h.score)").font(.caption2).foregroundColor(.secondary)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(kTeal)
                        .frame(width: 22, height: max(6, CGFloat(h.score) / CGFloat(max(h.total, 1)) * 90))
                }
            }
        }.frame(maxWidth: .infinity).padding(.vertical, 8)
    }
}

struct MockStartView: View {
    let mockId: String
    let label: String
    @EnvironmentObject var store: Store
    @State private var paper: MockPaper? = nil
    @State private var error: String? = nil
    var body: some View {
        Group {
            if let p = paper {
                MockExamView(progress: MockProgress(
                    id: mockId.uppercased(), title: "完整模拟考 · 行测（\(label)）",
                    items: p.items, picked: Array(repeating: -1, count: p.items.count), idx: 0,
                    deadline: Date().timeIntervalSince1970 + 120 * 60, remaining: 120 * 60,
                    paused: false, marked: Array(repeating: false, count: p.items.count)))
                    .environmentObject(store)
            } else if let e = error {
                VStack(spacing: 12) {
                    Text("试卷加载失败：\(e)").foregroundColor(.red)
                    Button("重试") { Task { await load() } }
                }.padding()
            } else {
                VStack(spacing: 12) { ProgressView(); Text("加载试卷…首次需联网，之后离线").foregroundColor(.secondary) }
            }
        }
        .navigationTitle(label)
        .task { if paper == nil { await load() } }
    }
    func load() async {
        do {
            let d = try await store.fetchData(mockId + ".json")
            paper = try JSONDecoder().decode(MockPaper.self, from: d)
        } catch { self.error = error.localizedDescription }
    }
}

struct MockExamView: View {
    @EnvironmentObject var store: Store
    @Environment(\.scenePhase) var scenePhase
    @State private var prog: MockProgress
    @State private var now = Date()
    @State private var finished = false
    @State private var recorded = false
    @State private var showCard = false
    @State private var confirmSubmit = false
    @State private var onlyWrong = false
    @State private var pendingWrong: [QuizQ] = []
    @State private var pendingHistory: MockHistoryItem? = nil
    @State private var pendingClearOnly = false
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    init(progress: MockProgress) {
        var p = progress
        if p.picked.count < p.items.count {
            p.picked += Array(repeating: -1, count: p.items.count - p.picked.count)
        }
        if p.marked.count < p.items.count {
            p.marked += Array(repeating: false, count: p.items.count - p.marked.count)
        }
        p.idx = min(max(p.idx, 0), max(p.items.count - 1, 0))
        _prog = State(initialValue: p)
    }

    var remaining: Int {
        if prog.paused { return prog.remaining }
        if let dl = prog.deadline { return max(0, Int(ceil(dl - now.timeIntervalSince1970))) }
        return prog.remaining
    }
    var score: Int {
        zip(prog.items, prog.picked).filter { $0.1 == $0.0.a }.count
    }
    var unanswered: [Int] { prog.picked.indices.filter { prog.picked[$0] < 0 } }
    func fmtClock(_ s: Int) -> String { String(format: "%02d:%02d", s / 60, s % 60) }

    var body: some View {
        Group {
            if finished { resultView }
            else if prog.paused { pausedView }
            else { examView }
        }
        .navigationTitle(prog.title)
        .onReceive(timer) { t in
            now = t
            if !finished && !prog.paused && remaining <= 0
                && prog.picked.contains(where: { $0 >= 0 }) { submit(auto: true) }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .background && !finished { autosave() }
        }
        .onAppear {
            now = Date()
            if !prog.paused && remaining <= 0 && prog.picked.contains(where: { $0 >= 0 }) {
                submit(auto: true) // 离开期间已超时：回来自动交卷
            } else if !finished {
                autosave()
            }
        }
        .onDisappear { applyPendingRecord() }
        .sheet(isPresented: $showCard) { answerCard }
        .alert(isPresented: $confirmSubmit) {
            Alert(title: Text("确认交卷？"),
                  message: Text(unanswered.isEmpty ? "全部已答，交卷后看成绩和解析。"
                               : "还有 \(unanswered.count) 道没答（第 \(unanswered.prefix(12).map { String($0 + 1) }.joined(separator: "、"))\(unanswered.count > 12 ? " 等" : "") 题），未答按错题计。"),
                  primaryButton: .default(Text("交卷")) { submit(auto: false) },
                  secondaryButton: .cancel(Text("继续答题")))
        }
    }

    var examView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("第 \(prog.idx + 1)/\(prog.items.count) 题 · 已答 \(prog.picked.filter { $0 >= 0 }.count)")
                        .font(.caption).foregroundColor(.secondary)
                    Spacer()
                    Text(fmtClock(remaining))
                        .font(.headline).monospacedDigit()
                        .foregroundColor(remaining <= 300 ? .red : kTeal)
                    Button("⏸ 暂停") { pause() }.font(.subheadline)
                }
                ProgressView(value: Double(prog.idx + 1), total: Double(max(prog.items.count, 1))).accentColor(kTeal)
                if prog.idx < prog.items.count {
                    let q = prog.items[prog.idx]
                    Text(q.mod ?? "综合").font(.caption).bold().foregroundColor(kTeal)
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
                                Text(["A","B","C","D","E","F"][min(i, 5)]).bold()
                                RichText(html: opt)
                                Spacer()
                                if prog.picked[prog.idx] == i {
                                    Image(systemName: "checkmark.circle.fill").foregroundColor(kTeal)
                                }
                            }.padding()
                             .background(prog.picked[prog.idx] == i ? kTeal.opacity(0.18) : Color(.secondarySystemBackground))
                             .cornerRadius(12).foregroundColor(.primary)
                        }
                    }
                    HStack(spacing: 12) {
                        Button(action: toggleMark) {
                            Label(prog.marked[prog.idx] ? "已标记" : "标记",
                                  systemImage: prog.marked[prog.idx] ? "flag.fill" : "flag")
                                .font(.subheadline).foregroundColor(.orange)
                        }
                        Spacer()
                        Button("答题卡") { showCard = true }.font(.subheadline)
                        Button("跳到未答") { jumpUnanswered() }.font(.subheadline)
                            .disabled(unanswered.isEmpty)
                    }
                    HStack(spacing: 12) {
                        Button("上一题") { move(-1) }.disabled(prog.idx == 0)
                            .frame(maxWidth: .infinity).padding()
                            .background(Color(.secondarySystemBackground)).cornerRadius(12)
                        if prog.idx + 1 < prog.items.count {
                            Button("下一题") { move(1) }
                                .frame(maxWidth: .infinity).padding()
                                .background(kTeal).foregroundColor(.white).cornerRadius(12)
                        }
                        Button("交卷") { confirmSubmit = true }
                            .frame(maxWidth: .infinity).padding()
                            .background(Color.orange).foregroundColor(.white).cornerRadius(12)
                    }
                }
            }.padding()
        }
    }

    var pausedView: some View {
        VStack(spacing: 16) {
            Text("考试已暂停").font(.title).bold()
            Text("题目已遮住，倒计时停了（剩余 \(fmtClock(prog.remaining))）。\n点继续回到第 \(prog.idx + 1) 题接着答。")
                .multilineTextAlignment(.center).foregroundColor(.secondary)
            Button("▶ 继续考试") { resume() }
                .padding().frame(maxWidth: 240)
                .background(kTeal).foregroundColor(.white).cornerRadius(12)
        }.frame(maxWidth: .infinity, maxHeight: .infinity).padding()
    }

    var answerCard: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("已答 \(prog.picked.filter { $0 >= 0 }.count)/\(prog.items.count) · 未答 \(unanswered.count) · 标记 \(prog.marked.filter { $0 }.count)")
                        .font(.subheadline).foregroundColor(.secondary)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                        ForEach(Array(prog.items.indices), id: \.self) { i in
                            Button(action: { prog.idx = i; autosave(); showCard = false }) {
                                Text("\(i + 1)")
                                    .font(.subheadline).bold()
                                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                                    .background(cardColor(i)).foregroundColor(cardText(i)).cornerRadius(8)
                            }
                        }
                    }
                    Text("青色=已答，灰色=未答，橙框=已标记。点题号跳过去。")
                        .font(.caption).foregroundColor(.secondary)
                }.padding()
            }
            .navigationTitle("答题卡")
            .navigationBarItems(trailing: Button("关闭") { showCard = false })
        }
    }
    func cardColor(_ i: Int) -> Color {
        if i == prog.idx { return kTeal }
        return prog.picked[i] >= 0 ? kTeal.opacity(0.35) : Color(.secondarySystemBackground)
    }
    func cardText(_ i: Int) -> Color { i == prog.idx ? .white : .primary }

    var resultView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(spacing: 8) {
                    Text("模考成绩").font(.title).bold()
                    Text("\(score) / \(prog.items.count)").font(.largeTitle).bold().foregroundColor(kTeal)
                    Text(perModText).font(.subheadline).foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                    Toggle("只看错题（含未答）", isOn: $onlyWrong)
                }.frame(maxWidth: .infinity)
                ForEach(Array(prog.items.enumerated()), id: \.offset) { i, q in
                    if !onlyWrong || prog.picked[i] != q.a {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("第 \(i + 1) 题 · \(q.mod ?? "综合")").font(.caption).foregroundColor(.secondary)
                                Spacer()
                                Text(prog.picked[i] == q.a ? "✓ 对" : (prog.picked[i] < 0 ? "未答" : "✗ 错"))
                                    .font(.caption).bold()
                                    .foregroundColor(prog.picked[i] == q.a ? .green : .red)
                            }
                            if let mat = q.d, !mat.isEmpty { RichText(html: mat, font: .subheadline) }
                            RichText(html: q.s)
                            FavNoteBar(q: QuizQ(bank: q, module: q.mod ?? "综合"))
                            ForEach(Array(q.o.enumerated()), id: \.offset) { oi, opt in
                                HStack(alignment: .top) {
                                    Text(["A","B","C","D","E","F"][min(oi, 5)]).bold()
                                    RichText(html: opt)
                                    Spacer()
                                    if oi == q.a { Image(systemName: "checkmark.circle.fill").foregroundColor(.green) }
                                    else if oi == prog.picked[i] { Image(systemName: "xmark.circle.fill").foregroundColor(.red) }
                                }.padding(10)
                                 .background(oi == q.a ? Color.green.opacity(0.15)
                                             : (oi == prog.picked[i] ? Color.red.opacity(0.15)
                                                : Color(.secondarySystemBackground)))
                                 .cornerRadius(10)
                            }
                            if let w = q.w, !w.isEmpty {
                                Text("解析").font(.headline).foregroundColor(kTeal)
                                RichText(html: w, font: .subheadline)
                            }
                        }.padding().background(Color(.secondarySystemBackground)).cornerRadius(12)
                    }
                }
            }.padding()
        }
    }
    var perModText: String {
        var m: [String: ModScore] = [:]
        for (q, p) in zip(prog.items, prog.picked) {
            let k = q.mod ?? "综合"
            m[k, default: ModScore(s: 0, t: 0)].t += 1
            if p == q.a { m[k, default: ModScore(s: 0, t: 0)].s += 1 }
        }
        return m.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value.s)/\($0.value.t)" }.joined(separator: " · ")
    }
    func pick(_ i: Int) {
        prog.picked[prog.idx] = i
        autosave()
    }
    func move(_ d: Int) {
        prog.idx = min(max(prog.idx + d, 0), prog.items.count - 1)
        autosave()
    }
    func toggleMark() { prog.marked[prog.idx].toggle(); autosave() }
    func jumpUnanswered() {
        if let next = unanswered.first(where: { $0 > prog.idx }) ?? unanswered.first {
            prog.idx = next; autosave()
        }
    }
    func pause() {
        prog.remaining = remaining
        prog.paused = true
        prog.deadline = nil
        autosave()
    }
    func resume() {
        prog.paused = false
        prog.deadline = Date().timeIntervalSince1970 + Double(prog.remaining)
        now = Date()
        autosave()
    }
    func autosave() {
        if !finished { store.saveMockProgressDisk(prog) }
    }
    func applyPendingRecord() {
        // 交卷落盘延到离开成绩页:在成绩页写store(@Published)会把导航弹回列表
        if pendingClearOnly { pendingClearOnly = false; store.saveMockProgress(nil); return }
        guard let h = pendingHistory else { return }
        pendingHistory = nil
        for q in pendingWrong { store.addWrong(q) }
        pendingWrong = []
        store.recordMock(h)
        store.saveMockProgressDisk(nil)
    }
    func submit(auto: Bool) {
        guard !finished else { return }
        finished = true
        if recorded { return }
        recorded = true
        if auto && !prog.picked.contains(where: { $0 >= 0 }) {
            pendingClearOnly = true; return // 过期且一题没答:只清进度,不记0分不灌错题
        }
        var perMod: [String: ModScore] = [:]
        for (q, p) in zip(prog.items, prog.picked) {
            let k = q.mod ?? "综合"
            perMod[k, default: ModScore(s: 0, t: 0)].t += 1
            if p == q.a { perMod[k, default: ModScore(s: 0, t: 0)].s += 1 }
            else if !auto || p >= 0 { pendingWrong.append(QuizQ(bank: q, module: k)) }
        }
        pendingHistory = MockHistoryItem(day: todayString(), id: prog.id, title: prog.title,
                                         score: score, total: prog.items.count, perMod: perMod)
        UINotificationFeedbackGenerator().notificationOccurred(auto ? .warning : .success)
    }
}


// MARK: - 申论全文 + 写作 + DeepSeek 批改
struct EssayRubric: Codable { let name: String; let max: Double; let desc: String}
struct EssayDetail: Codable {
    let id: String; let title: String; let type: String; let mins: Int
    let prompt: String; let points: [String]; let model: String
    let rubric: [EssayRubric]; let mat: String?; let materials: String?
}
struct EssayFile: Codable { let mats: [String: String]?; let entries: [EssayDetail]}
struct EssayFullItem: Codable { let full: String?; let q1: String?; let q2: String?}
struct EssayFullFile: Codable { let version: String?; let items: [String: EssayFullItem]}

// 申论 id 前缀 -> 数据文件（实测：38 个文件与索引 3562 条一一对应；GK 分两个文件）
func essayFiles(for id: String) -> [String] {
    if id.hasPrefix("ES") { return ["essays-original.json"]}
    let prefix = String(id.split(separator: "-").first ?? "")
    switch prefix {
    case "HN": return ["essays-henan.json"]
    case "GK": return ["essays-guokao.json", "essays-batch2-guokao-2009-2022.json"]
    case "AH": return ["essays-batch2-anhui-2008-2026.json"]
    case "BJ": return ["essays-batch2-beijing-2008-2026.json"]
    case "CQ": return ["essays-batch2-chongqing-2014-2026.json"]
    case "FJ": return ["essays-batch2-fujian-2012-2026.json"]
    case "GS": return ["essays-batch2-gansu-2012-2024.json"]
    case "GJ": return ["essays-batch2-gongan-2016-2024.json"]
    case "GD": return ["essays-batch2-guangdong-2008-2026.json"]
    case "GX": return ["essays-batch2-guangxi-2013-2025.json"]
    case "GZ": return ["essays-batch2-guangzhou-2012-2018.json"]
    case "GZH": return ["essays-batch2-guizhou-2014-2026.json"]
    case "HAI": return ["essays-batch2-hainan-2014-2026.json"]
    case "HEB": return ["essays-batch2-hebei-2008-2026.json"]
    case "HLJ": return ["essays-batch2-heilongjiang-2014-2025.json"]
    case "HUB": return ["essays-batch2-hubei-2012-2025.json"]
    case "HUN": return ["essays-batch2-hunan-2012-2026.json"]
    case "JS": return ["essays-batch2-jiangsu-2008-2026.json"]
    case "JX": return ["essays-batch2-jiangxi-2012-2026.json"]
    case "JL": return ["essays-batch2-jilin-2010-2025.json"]
    case "LN": return ["essays-batch2-liaoning-2013-2026.json"]
    case "NM": return ["essays-batch2-neimenggu-2012-2024.json"]
    case "NX": return ["essays-batch2-ningxia-2013-2024.json"]
    case "QH": return ["essays-batch2-qinghai-2014-2025.json"]
    case "SAX": return ["essays-batch2-shaanxi-2012-2025.json"]
    case "SD": return ["essays-batch2-shandong-2009-2026.json"]
    case "SH": return ["essays-batch2-shanghai-2008-2026.json"]
    case "SX": return ["essays-batch2-shanxi-2015-2026.json"]
    case "SZ": return ["essays-batch2-shenzhen-2014-2025.json"]
    case "SC": return ["essays-batch2-sichuan-2012-2026.json"]
    case "TJ": return ["essays-batch2-tianjin-2012-2026.json"]
    case "XJ": return ["essays-batch2-xinjiang-2015-2025.json"]
    case "XB": return ["essays-batch2-xinjiang-bingtuan-2015-2025.json"]
    case "XZ": return ["essays-batch2-xizang-2019.json"]
    case "YN": return ["essays-batch2-yunnan-2013-2025.json"]
    case "ZJ": return ["essays-batch2-zhejiang-2008-2026.json"]
    default: return []
    }
}

struct EssayDetailView: View {
    let entry: EssayEntry
    @EnvironmentObject var store: Store
    @State private var detail: EssayDetail? = nil
    @State private var materials = ""
    @State private var full: EssayFullItem? = nil
    @State private var loading = true
    @State private var loadError: String? = nil
    @State private var draft = ""
    @State private var showRef = false
    @State private var grading = false
    @State private var gradeHint = ""
    @State private var keyInput = ""
    @State private var draftSaveTask: Task<Void, Never>? = nil

    var wordCount: Int { draft.count}
    var body: some View {
        ScrollView {
            VStack(alignment:.leading, spacing: 16) {
                VStack(alignment:.leading, spacing: 6) {
                    Text(entry.title).font(.title3).bold()
                    Text("\(entry.type ?? "") · 建议 \(entry.mins ?? 0) 分钟 · 满分 \(entry.max ?? 0) 分")
                        .font(.caption).foregroundColor(.secondary)
                }
                if loading {
                    HStack(spacing: 10) { ProgressView(); Text("加载全文…首次需联网，之后离线").foregroundColor(.secondary)}
                } else if let e = loadError {
                    Text("全文加载失败：\(e)").foregroundColor(.red)
                    Button("重试") { Task { await load()}}
                } else if let d = detail {
                    if !materials.isEmpty {
                        section("给定材料") { Text(materials).font(.subheadline)}
                    }
                    section("作答要求") { Text(d.prompt)}
                    section("我的作答") {
                        TextEditor(text: $draft)
                            .frame(minHeight: 200)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(.separator)))
                            .onChange(of: draft) { v in
                            draftSaveTask?.cancel()
                            draftSaveTask = Task {
                                try? await Task.sleep(nanoseconds: 800_000_000)
                                if !Task.isCancelled { store.saveEssayDraft(id: entry.id, text: v) }
                            }
                        }
                        Text("\(wordCount) 字 · 草稿自动保存本机").font(.caption).foregroundColor(.secondary)
                    }
                    // AI 批改
                    section("AI 批改（DeepSeek）") {
                        if !store.deepseekSaved {
                            Text("还没填 DeepSeek Key。Key 只存在这台设备的 Keychain 里，不进代码、不进进度同步。")
                                .font(.subheadline).foregroundColor(.secondary)
                            SecureField("粘贴 DeepSeek API Key（sk-…）", text: $keyInput)
                                .textFieldStyle(.roundedBorder)
                                .autocapitalization(.none).disableAutocorrection(true)
                            Button("保存 Key（本机）") {
                                store.setDeepseekKey(keyInput); keyInput = ""
                                gradeHint = store.deepseekSaved ? "Key 已保存到本机 Keychain。" : "Key 为空，未保存。"
                            }.foregroundColor(kTeal)
                        }
                        Button(action: { Task { await grade()}}) {
                            Text(grading ? "批改中…（约 10–30 秒）" : "AI 批改")
                                .frame(maxWidth:.infinity).padding()
                                .background(grading ? Color.gray : kTeal).foregroundColor(.white).cornerRadius(12)
                        }.disabled(grading)
                        if !gradeHint.isEmpty {
                            Text(gradeHint).font(.caption).foregroundColor(.secondary)
                        }
                        if let g = store.essayGrades[entry.id] {
                            gradeView(g)
                        }
                    }
                    Button(showRef ? "收起参考要点与范文" : "看参考要点与范文思路") { showRef.toggle()}
                        .foregroundColor(kTeal)
                    if showRef {
                        section("参考要点（对照查漏）") {
                            ForEach(Array(d.points.enumerated()), id: \.offset) { i, p in
                                HStack(alignment:.top, spacing: 8) {
                                    Text("\(i + 1).").bold().foregroundColor(kTeal)
                                    Text(p).font(.subheadline)
                                }
                            }
                        }
                        section("范文思路") { Text(d.model).font(.subheadline)}
                        if let f = full {
                            section("范文全文") {
                                Text("范文仅供参考结构与表达，不可照搬。").font(.caption).foregroundColor(.secondary)
                                if let t = f.full { Text(t).font(.subheadline)}
                                if let t = f.q1 { Text("第一题").bold(); Text(t).font(.subheadline)}
                                if let t = f.q2 { Text("第二题").bold(); Text(t).font(.subheadline)}
                            }
                        }
                        section("评分标准") {
                            ForEach(Array(d.rubric.enumerated()), id: \.offset) { _, r in
                                VStack(alignment:.leading, spacing: 2) {
                                    Text("\(r.name)（\(fmtNum(r.max)) 分）").bold().font(.subheadline)
                                    Text(r.desc).font(.caption).foregroundColor(.secondary)
                                }
                            }
                        }
                    }
                }
            }.padding()
        }
            .navigationTitle("申论写作")
            .task { if detail == nil { await load()}}
            .onAppear { draft = store.essayDrafts[entry.id] ?? "" }
            .onDisappear { store.saveEssayDraft(id: entry.id, text: draft) }
    }
    func fmtNum(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
    }
    func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment:.leading, spacing: 10) {
            Text(title).font(.headline).foregroundColor(kTeal)
            content()
        }.padding().frame(maxWidth:.infinity, alignment:.leading)
            .background(Color(.secondarySystemBackground)).cornerRadius(12)
    }
    func gradeView(_ g: EssayGrade) -> some View {
        VStack(alignment:.leading, spacing: 8) {
            Text("AI 批改 · \(g.providerName) · \(g.day)").font(.caption).foregroundColor(.secondary)
            if let scores = g.scores {
                Text("总分 \(fmtNum(g.total)) / \(fmtNum(g.max)) 分").font(.headline)
                ForEach(Array(scores.enumerated()), id: \.offset) { _, s in
                    HStack {
                        VStack(alignment:.leading, spacing: 2) {
                            Text(s.name).font(.subheadline)
                            if !s.comment.isEmpty {
                                Text(s.comment).font(.caption).foregroundColor(.secondary)
                            }
                        }
                        Spacer()
                        Text("\(fmtNum(s.score))/\(fmtNum(s.max))").bold()
                    }
                }
                if !g.feedback.isEmpty {
                    Text("丢分原因").bold().font(.subheadline)
                    Text(g.feedback).font(.subheadline)
                }
                if !g.rewrite.isEmpty {
                    Text("改写建议").bold().font(.subheadline)
                    Text(g.rewrite).font(.subheadline)
                }
            } else if let raw = g.raw {
                Text("AI 没按标准格式返回，以下是原文（分数请自己对照打分表）：").font(.caption).foregroundColor(.secondary)
                Text(raw).font(.subheadline)
            }
        }
    }
    func load() async {
        loading = true; loadError = nil
        do {
            var found: EssayDetail? = nil
            var mats: [String: String] = [:]
            for file in essayFiles(for: entry.id) {
                let d = try await store.fetchData(file)
                let ef = try JSONDecoder().decode(EssayFile.self, from: d)
                if let e = ef.entries.first(where: { $0.id == entry.id}) {
                    found = e; mats = ef.mats ?? [:]; break
                }
            }
            guard let e = found else {
                throw NSError(domain: "kaogong", code: 4,
                userInfo: [NSLocalizedDescriptionKey: "这道题全文没找到，请联网后重试"])
            }
            detail = e
            materials = e.materials ?? (e.mat != nil ? (mats[e.mat!] ?? "") : "")
            // 范文全文按需下载缓存（两个文件，命中即停）
            for file in ["essay-fulltexts-1.json", "essay-fulltexts-2.json"] {
                if let d = try? await store.fetchData(file),
                let ff = try? JSONDecoder().decode(EssayFullFile.self, from: d),
                let item = ff.items[entry.id] {
                    full = item; break
                }
            }
        } catch { loadError = error.localizedDescription}
        loading = false
    }
    func grade() async {
        guard let d = detail else { return}
        let answer = draft.trimmingCharacters(in:.whitespacesAndNewlines)
        if answer.count < 10 { gradeHint = "先写一点答案再批改（至少 10 个字）。"; return}
        let key = store.deepseekKey
        if key.isEmpty { gradeHint = "还没填 DeepSeek Key：在上方粘贴保存，或去「我的」填。"; return}
        store.saveEssayDraft(id: entry.id, text: draft)
        grading = true; gradeHint = ""
        do {
            let g = try await deepseekGrade(detail: d, materials: materials, answer: answer, key: key)
            store.saveEssayGrade(id: entry.id, grade: g)
            gradeHint = g.scores != nil ? "批改完成，结果已保存。" : "批改完成，但 AI 返回格式不标准，已显示原文。"
        } catch {
            gradeHint = (error as NSError).localizedDescription
        }
        grading = false
    }
}

// 与网页版 aiGradeEssay 相同的 prompt 与解析（parseAiGrade 钳分）
func deepseekGrade(detail d: EssayDetail, materials: String, answer: String, key: String) async throws -> EssayGrade {
    let rubricText = d.rubric.map { "\($0.name)（\(Int($0.max)) 分）：\($0.desc)"}.joined(separator: "\n")
    let pointsText = d.points.enumerated().map { "\($0.offset + 1). \($0.element)"}.joined(separator: "\n")
    let system = "你是一位公务员考试申论阅卷老师。按给定的参考要点和评分标准批改考生作答。只输出 JSON，不要任何解释，不要 markdown 代码块。JSON 结构：{\"scores\":[{\"name\":\"评分项名称\",\"score\":数字,\"max\":数字,\"comment\":\"一句话点评\"}],\"total\":数字,\"feedback\":\"总体点评：主要丢分原因\",\"rewrite\":\"改写建议：给一段可直接用的改进表述或开头\"}。scores 里的 name 必须和评分标准里的名称一字不差，score 不超过 max。"
    let user = "\(d.title)（\(d.type)）\n\n\(materials)\n\n\(d.prompt)\n\n\(pointsText)\n\n\(rubricText)\n\n\(answer)"
    let body: [String: Any] = [
    "model": "deepseek-v4-flash", "temperature": 0.3, "max_tokens": 1600,
    "messages": [["role": "system", "content": system], ["role": "user", "content": user]],
    ]
    var req = URLRequest(url: URL(string: "https://api.deepseek.com/v1/chat/completions")!)
    req.httpMethod = "POST"
    req.timeoutInterval = 60
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    req.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
    req.httpBody = try JSONSerialization.data(withJSONObject: body)
    let data: Data
    let resp: URLResponse
    do {
        (data, resp) = try await URLSession.shared.data(for: req)
    } catch {
        throw NSError(domain: "ai", code: 0, userInfo: [NSLocalizedDescriptionKey:
        (error as NSError).code == NSURLErrorTimedOut ? "批改超时（60 秒），请重试。" : "网络不通或请求失败：请检查网络后重试。"])
    }
    let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
    if status != 200 {
        let msg: String
        switch status {
        case 401: msg = "Key 无效或已过期：重新粘贴 DeepSeek 的 Key。"
        case 402: msg = "DeepSeek 余额不足：去开放平台充值后再试。"
        case 429: msg = "请求太频繁，稍等一分钟再试。"
        default: msg = "DeepSeek 返回错误（\(status)），请稍后重试。"
        }
        throw NSError(domain: "ai", code: status, userInfo: [NSLocalizedDescriptionKey: msg])
    }
    struct Resp: Codable {
        struct Choice: Codable { struct Msg: Codable { let content: String?}; let message: Msg?}
        let choices: [Choice]?
    }
    let content = (try? JSONDecoder().decode(Resp.self, from: data))?.choices?.first?.message?.content ?? ""
    return parseAiGrade(content, detail: d)
}

func parseAiGrade(_ content: String, detail d: EssayDetail) -> EssayGrade {
    let maxTotal = d.rubric.reduce(0) { $0 + $1.max}
    let txt = content.replacingOccurrences(of: "```json", with: "")
        .replacingOccurrences(of: "```", with: "")
        .trimmingCharacters(in:.whitespacesAndNewlines)
    struct Raw: Codable {
        struct S: Codable { let name: String?; let score: Double?; let max: Double?; let comment: String?}
        let scores: [S]?; let total: Double?; let feedback: String?; let rewrite: String?
    }
    if let data = txt.data(using:.utf8),
    let raw = try? JSONDecoder().decode(Raw.self, from: data),
    let rawScores = raw.scores {
        var scores: [GradeScore] = []
        var total = 0.0
        for r in d.rubric {
            let found = rawScores.first { $0.name == r.name}
            var sc = found?.score ?? 0
            sc = min(max(sc, 0), r.max)
            scores.append(GradeScore(name: r.name, score: sc, max: r.max, comment: found?.comment ?? ""))
            total += sc
        }
        return EssayGrade(scores: scores, total: total, max: maxTotal,
        feedback: raw.feedback ?? "", rewrite: raw.rewrite ?? "", raw: nil,
        day: webDayString(todayString()), providerName: "DeepSeek V4 · deepseek-v4-flash")
    }
    return EssayGrade(scores: nil, total: 0, max: maxTotal, feedback: "", rewrite: "",
    raw: content, day: webDayString(todayString()),
    providerName: "DeepSeek V4 · deepseek-v4-flash")
}

// MARK: - 收藏与笔记列表（我的页）
struct FavListView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        List {
            if store.fav.isEmpty {
                Text("收藏夹是空的。做题时点「收藏」或「记笔记」就能把题留下来。")
                    .foregroundColor(.secondary)
            }
            ForEach(store.fav) { f in
                NavigationLink(destination: FavDetailView(item: f).environmentObject(store)) {
                    VStack(alignment:.leading, spacing: 4) {
                        Text(f.stem.replacingOccurrences(of: "<[^>]+>", with: "", options:.regularExpression))
                            .font(.subheadline).lineLimit(2)
                        Text("\(f.module) · \(f.day)\(f.note.isEmpty ? "" : " · 笔记：\(f.note)")")
                            .font(.caption).foregroundColor(.secondary).lineLimit(2)
                    }
                }
            }.onDelete { idxs in
                for i in idxs { store.removeFav(store.fav[i])}
            }
        }.navigationTitle("收藏与笔记（\(store.fav.count)）")
    }
}

struct FavDetailView: View {
    let item: FavItem
    @EnvironmentObject var store: Store
    var q: QuizQ { QuizQ(fav: store.favItem(item.key) ?? item)}
    var body: some View {
        ScrollView {
            VStack(alignment:.leading, spacing: 14) {
                if let mat = q.material,!mat.isEmpty {
                    Text("材料").font(.headline).foregroundColor(kTeal)
                    RichText(html: mat, font:.subheadline)
                }
                RichText(html: q.stem)
                FavNoteBar(q: q)
                if let note = store.favItem(item.key)?.note,!note.isEmpty {
                    VStack(alignment:.leading, spacing: 6) {
                        Text("我的笔记").font(.headline).foregroundColor(kTeal)
                        Text(note).font(.subheadline)
                    }.padding().background(Color(.secondarySystemBackground)).cornerRadius(12)
                }
                ForEach(Array(q.options.enumerated()), id: \.offset) { i, opt in
                    HStack(alignment:.top) {
                        Text(["A","B","C","D","E","F"][min(i, 5)]).bold()
                        RichText(html: opt)
                        Spacer()
                        if i == q.answer { Image(systemName: "checkmark.circle.fill").foregroundColor(.green)}
                    }.padding()
                        .background(i == q.answer ? Color.green.opacity(0.18) : Color(.secondarySystemBackground))
                        .cornerRadius(12)
                }
                if !q.explain.isEmpty {
                    Text("解析").font(.headline).foregroundColor(kTeal)
                    RichText(html: q.explain, font:.subheadline)
                }
                Button("取消收藏", role:.destructive) { store.removeFav(item)}
            }.padding()
        }.navigationTitle("收藏")
    }
}


// MARK: - Supabase 进度同步（与网页版同一张表 kaogong_progress id=main，state 结构兼容）
// 策略：拉取云端 state -> 与本机合并（并集/取优，保留云端未知字段原样）-> 推送合并结果。
// 无 key / 离线 / 表未建：只改状态文案，绝不崩、不丢本机进度。
enum JSONValue: Codable {
    case null, bool(Bool), number(Double), string(String), array([JSONValue]), object([String: JSONValue])
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        else if let v = try? c.decode([String: JSONValue].self) { self = .object(v) }
        else { self = .null }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .string(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        }
    }
    var obj: [String: JSONValue] { if case .object(let v) = self { return v }; return [:] }
    var arr: [JSONValue] { if case .array(let v) = self { return v }; return [] }
    var str: String? { if case .string(let v) = self { return v }; return nil }
    var num: Double? { if case .number(let v) = self { return v }; return nil }
    var boolean: Bool? { if case .bool(let v) = self { return v }; return nil }
    static func from<T: Encodable>(_ v: T) -> JSONValue {
        guard let d = try? JSONEncoder().encode(v),
              let j = try? JSONDecoder().decode(JSONValue.self, from: d) else { return .null }
        return j
    }
}

extension Store {
    @MainActor
    func syncNow() async {
        guard syncEnabled else { syncStatus = "同步已关闭（仅本机）"; return }
        let key = syncKey
        guard !key.isEmpty else { syncStatus = "未配置（去「我的」粘贴 anon key）"; return }
        guard !syncBusy else { syncPending = true; return } // 忙时排队,别丢这批进度
        syncBusy = true
        syncStatus = "同步中…"
        defer {
            syncBusy = false
            if syncPending { syncPending = false; Task { await self.syncNow() } }
        }
        do {
            // 1) 拉取云端
            var cloud: [String: JSONValue] = [:]
            var req = URLRequest(url: URL(string: kSupabaseURL + "/rest/v1/kaogong_progress?id=eq.main&select=state,updated_at")!)
            req.timeoutInterval = 15
            req.setValue(key, forHTTPHeaderField: "apikey")
            req.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            let (data, resp) = try await URLSession.shared.data(for: req)
            let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if status == 404 { syncStatus = "云端表 kaogong_progress 还没建"; return }
            guard status == 200 else { syncStatus = "同步失败（\(status)），本机进度不受影响"; return }
            struct Row: Codable { let state: JSONValue?; let updated_at: String? }
            if let rows = try? JSONDecoder().decode([Row].self, from: data),
               let first = rows.first, let st = first.state {
                cloud = st.obj
            }
            // 2) 云端 -> 本机合并（网页版进度进来），再本机 -> 云端合并（保留未知字段）
            applyingCloud = true
            applyCloudToLocal(cloud)
            saveAll() // 先落盘云端合并结果，推送失败也不丢
            applyingCloud = false
            let merged = mergedCloudState(base: cloud)
            // 3) 推送合并结果
            let now = ISO8601DateFormatter().string(from: Date())
            let payload: [String: JSONValue] = ["id": .string("main"), "state": .object(merged),
                                                "updated_at": .string(now)]
            var post = URLRequest(url: URL(string: kSupabaseURL + "/rest/v1/kaogong_progress?on_conflict=id")!)
            post.httpMethod = "POST"
            post.timeoutInterval = 15
            post.setValue(key, forHTTPHeaderField: "apikey")
            post.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
            post.setValue("application/json", forHTTPHeaderField: "Content-Type")
            post.setValue("resolution=merge-duplicates,return=minimal", forHTTPHeaderField: "Prefer")
            post.httpBody = try JSONEncoder().encode(payload)
            let (_, presp) = try await URLSession.shared.data(for: post)
            let pstatus = (presp as? HTTPURLResponse)?.statusCode ?? 0
            if pstatus == 404 { syncStatus = "云端表 kaogong_progress 还没建"; return }
            guard (200..<300).contains(pstatus) else {
                syncStatus = "同步失败（\(pstatus)），本机进度不受影响"; return
            }
            let f = DateFormatter(); f.locale = Locale(identifier: "zh_CN"); f.dateFormat = "M月d日 HH:mm"
            syncStatus = "已同步 · " + f.string(from: Date())
            applyingCloud = true; saveAll(); applyingCloud = false // 落盘合并结果，不再触发下一轮同步
        } catch {
            syncStatus = "离线或同步失败，仅本机进度（联网后自动重试）"
        }
    }

    // 云端 state -> 本机（并集/取优，不删本机已有）
    func applyCloudToLocal(_ cloud: [String: JSONValue]) {
        for (k, v) in cloud["favDeleted"]?.obj ?? [:] {
            if let ts = v.num { favDeleted[k] = max(favDeleted[k] ?? 0, ts) }
        }
        for (k, v) in cloud["wrongDeleted"]?.obj ?? [:] {
            if let ts = v.num { wrongDeleted[k] = max(wrongDeleted[k] ?? 0, ts) }
        }
        fav.removeAll { (favDeleted[qKeyString($0.stem, $0.options, $0.answer)] ?? 0) >= ($0.updatedAt ?? 0) && favDeleted[qKeyString($0.stem, $0.options, $0.answer)] != nil }
        wrong.removeAll { wrongDeleted[qKeyString($0.stem, $0.options, $0.answer)] != nil }
        if let passed = cloud["passed"]?.obj {
            for (lid, v) in passed where v.boolean == true {
                if var r = lessonProg[lid] { r.passed = true; lessonProg[lid] = r }
                else if let l = kLessons.first(where: { $0.id == lid }) {
                    lessonProg[lid] = LessonResult(best: lessonPassLine(l), last: lessonPassLine(l),
                                                   total: lessonQuizTotal(l), passed: true,
                                                   attempts: 1, lastDay: todayString())
                }
            }
        }
        if let results = cloud["results"]?.obj {
            for (rid, v) in results {
                let o = v.obj
                guard let score = o["score"]?.num, let total = o["total"]?.num else { continue }
                if kLessons.contains(where: { $0.id == rid }) {
                    let l = kLessons.first { $0.id == rid }!
                    var r = lessonProg[rid] ?? LessonResult(best: 0, last: 0, total: Int(total),
                                                            passed: false, attempts: 0, lastDay: todayString())
                    r.best = max(r.best, Int(score)); r.total = Int(total)
                    if Int(score) >= lessonPassLine(l) { r.passed = true }
                    lessonProg[rid] = r
                }
            }
        }
        // 反复学轮次:取大轮次;旧云端无此字段=第1轮,不冲掉本机新轮进度
        if let cr = cloud["lessonRound"]?.num, Int(cr) > lessonRound {
            lessonRound = Int(cr)
            for lid in Array(lessonProg.keys) { lessonProg[lid]?.roundPassed = false }
        }
        for (lid, v) in cloud["lessonRoundPassed"]?.obj ?? [:] {
            guard let rn = v.num, Int(rn) == lessonRound else { continue }
            if var r = lessonProg[lid] {
                r.roundPassed = true; r.passed = true; r.round = lessonRound; lessonProg[lid] = r
            }
        }
        for (lid, v) in cloud["lessonPassCount"]?.obj ?? [:] {
            guard let n = v.num, var r = lessonProg[lid] else { continue }
            r.passCount = max(r.passCount ?? (r.passed ? 1 : 0), Int(n)); lessonProg[lid] = r
        }
        for w in cloud["wrong"]?.arr ?? [] {
            let o = w.obj
            guard let s = o["s"]?.str, let a = o["a"]?.num else { continue }
            let opts = (o["o"]?.arr ?? []).compactMap { $0.str }
            let qid = o["qid"]?.num.map { Int($0) } ?? stableIntKey(s, opts, Int(a))
            if wrongDeleted[o["key"]?.str ?? qKeyString(s, opts, Int(a))] != nil { continue }
            if let i = wrong.firstIndex(where: { $0.qid == qid }) {
                wrong[i].wrongCount = max(wrong[i].wrongCount, Int(o["wrongCount"]?.num ?? 1))
                if (wrong[i].exp ?? "").isEmpty, let e = o["exp"]?.str, !e.isEmpty { wrong[i].exp = e }
            } else {
                wrong.append(WrongItem(qid: qid, module: o["mod"]?.str ?? "综合", stem: s, options: opts,
                                       answer: Int(a), explain: o["w"]?.str ?? "",
                                       material: o["d"]?.str,
                                       wrongCount: Int(o["wrongCount"]?.num ?? 1), lastWrong: Date(),
                                       exp: o["exp"]?.str))
            }
        }
        for f in cloud["fav"]?.arr ?? [] {
            let o = f.obj
            guard let s = o["s"]?.str, let a = o["a"]?.num else { continue }
            let opts = (o["o"]?.arr ?? []).compactMap { $0.str }
            let qid = o["qid"]?.num.map { Int($0) }
            let key = qid ?? stableIntKey(s, opts, Int(a))
            let cloudTs = o["updatedAt"]?.num ?? 0
            if let del = favDeleted[o["key"]?.str ?? qKeyString(s, opts, Int(a))], del >= cloudTs { continue }
            if let i = fav.firstIndex(where: { $0.key == key }) {
                if cloudTs > (fav[i].updatedAt ?? 0) {
                    fav[i].note = o["note"]?.str ?? ""; fav[i].updatedAt = cloudTs
                } else if (fav[i].updatedAt ?? 0) == 0 && fav[i].note.isEmpty {
                    fav[i].note = o["note"]?.str ?? ""
                }
            } else {
                fav.append(FavItem(key: key, stem: s, options: opts, answer: Int(a),
                                   explain: o["w"]?.str ?? "", material: o["d"]?.str,
                                   module: o["mod"]?.str ?? "综合", qid: qid,
                                   note: o["note"]?.str ?? "",
                                   day: nativeDayString(o["day"]?.str ?? todayString()), updatedAt: cloudTs))
            }
        }
        if let checkinsObj = cloud["checkins"]?.obj {
            for (day, v) in checkinsObj where v.boolean == true {
                let nd = nativeDayString(day)
                if !checkins.contains(nd) { checkins.append(nd) }
            }
            checkins.sort()
        }
        if let essays = cloud["essays"]?.obj {
            for (eid, v) in essays {
                let o = v.obj
                if let text = o["text"]?.str, !text.isEmpty {
                    let cloudUpdated = o["nativeUpdated"]?.num ?? 0
                    let localUpdated = essayDraftUpdated[eid] ?? 0
                    if essayDrafts[eid] == nil || cloudUpdated > localUpdated {
                        essayDrafts[eid] = text
                        if cloudUpdated > 0 { essayDraftUpdated[eid] = cloudUpdated }
                    }
                }
            }
        }
        if let grades = cloud["aiGrades"]?.obj {
            for (eid, v) in grades where essayGrades[eid] == nil {
                if let d = try? JSONEncoder().encode(v),
                   let g = try? JSONDecoder().decode(EssayGrade.self, from: d) {
                    essayGrades[eid] = g
                }
            }
        }
        for h in cloud["mockHistory"]?.arr ?? [] {
            let o = h.obj
            guard let id = o["id"]?.str, let score = o["score"]?.num else { continue }
            let day = nativeDayString(o["day"]?.str ?? "")
            let exists = mockHistory.contains { $0.id == id && $0.score == Int(score) && $0.day == day }
            if !exists {
                var perMod: [String: ModScore] = [:]
                for (k, v) in o["perMod"]?.obj ?? [:] {
                    perMod[k] = ModScore(s: Int(v.obj["s"]?.num ?? 0), t: Int(v.obj["t"]?.num ?? 0))
                }
                mockHistory.append(MockHistoryItem(day: day, id: id, title: o["title"]?.str ?? id,
                                                   score: Int(score), total: Int(o["total"]?.num ?? 120),
                                                   perMod: perMod))
            }
        }
        if let dbm = cloud["doneByMod"]?.obj {
            for (k, v) in dbm { doneByMod[k] = max(doneByMod[k] ?? 0, Int(v.num ?? 0)) }
        }
        if let rbm = cloud["rightByMod"]?.obj {
            for (k, v) in rbm { rightByMod[k] = max(rightByMod[k] ?? 0, Int(v.num ?? 0)) }
        }
    }

    // 本机 -> 云端 state（在云端原对象上合并，未知字段原样保留）
    func mergedCloudState(base: [String: JSONValue]) -> [String: JSONValue] {
        var s = base
        // passed / results（课程）
        var passed = s["passed"]?.obj ?? [:]
        var results = s["results"]?.obj ?? [:]
        for (lid, r) in lessonProg {
            if r.passed { passed[lid] = .bool(true) }
            let l = kLessons.first { $0.id == lid }
            let oldScore = results[lid]?.obj["score"]?.num ?? -1
            if Double(r.best) >= oldScore {
                results[lid] = .object(["score": .number(Double(r.best)),
                                        "total": .number(Double(r.total)),
                                        "mod": .string(l?.mod ?? ""),
                                        "name": .string((l?.title ?? lid) + " · 随堂测")])
            }
        }
        // results（模考最高分）
        for h in mockHistory {
            let oldScore = results[h.id]?.obj["score"]?.num ?? -1
            if Double(h.score) >= oldScore {
                results[h.id] = .object(["score": .number(Double(h.score)),
                                         "total": .number(Double(h.total)),
                                         "mod": .string("行测"), "name": .string(h.title)])
            }
        }
        s["passed"] = .object(passed)
        s["results"] = .object(results)
        // 反复学轮次:本机轮次不落后云端才写,防旧设备把新轮进度冲回去
        let cloudRound = Int(s["lessonRound"]?.num ?? 1)
        if lessonRound >= cloudRound {
            s["lessonRound"] = .number(Double(lessonRound))
            var rp: [String: JSONValue] = [:]
            for l in kLessons where isRoundPassed(l.id) { rp[l.id] = .number(Double(lessonRound)) }
            s["lessonRoundPassed"] = .object(rp)
        }
        var pc = s["lessonPassCount"]?.obj ?? [:]
        for (lid, r) in lessonProg {
            let n = Double(r.passCount ?? (r.passed ? 1 : 0))
            if n > (pc[lid]?.num ?? 0) { pc[lid] = .number(n) }
        }
        s["lessonPassCount"] = .object(pc)
        // wrong 并集（按网页 qKey）
        var wrongByKey: [String: JSONValue] = [:]
        for w in s["wrong"]?.arr ?? [] {
            if let k = w.obj["key"]?.str, wrongDeleted[k] == nil { wrongByKey[k] = w }
        }
        s["wrongDeleted"] = .object(wrongDeleted.mapValues { .number($0) })
        for w in wrong {
            let k = qKeyString(w.stem, w.options, w.answer)
            let oldCount = wrongByKey[k]?.obj["wrongCount"]?.num ?? 0
            var o = wrongByKey[k]?.obj ?? [:]
            o["key"] = .string(k); o["s"] = .string(w.stem)
            o["o"] = .array(w.options.map { .string($0) })
            o["a"] = .number(Double(w.answer)); o["w"] = .string(w.explain)
            o["d"] = w.material.map { .string($0) } ?? .null
            o["f"] = o["f"] ?? .null
            o["mod"] = .string(w.module)
            o["src"] = o["src"] ?? .string("原生版")
            o["wrongCount"] = .number(max(oldCount, Double(w.wrongCount)))
            o["lastPicked"] = o["lastPicked"] ?? .number(-1)
            o["lastDay"] = .string(webDayString(todayString()))
            if let e = w.exp, !e.isEmpty { o["exp"] = .string(e) }
            o["qid"] = w.qid > 0 ? .number(Double(w.qid)) : (o["qid"] ?? .null)
            wrongByKey[k] = .object(o)
        }
        s["wrong"] = .array(Array(wrongByKey.values))
        // fav 并集（笔记取非空）
        var favByKey: [String: JSONValue] = [:]
        for f in s["fav"]?.arr ?? [] {
            if let k = f.obj["key"]?.str {
                if let del = favDeleted[k], del >= (f.obj["updatedAt"]?.num ?? 0) { continue }
                favByKey[k] = f
            }
        }
        s["favDeleted"] = .object(favDeleted.mapValues { .number($0) })
        for f in fav {
            let k = qKeyString(f.stem, f.options, f.answer)
            var o = favByKey[k]?.obj ?? [:]
            o["key"] = .string(k); o["s"] = .string(f.stem)
            o["o"] = .array(f.options.map { .string($0) })
            o["a"] = .number(Double(f.answer)); o["w"] = .string(f.explain)
            o["d"] = f.material.map { .string($0) } ?? .null
            o["f"] = o["f"] ?? .null
            o["mod"] = .string(f.module)
            o["src"] = o["src"] ?? .string("原生版")
            if (f.updatedAt ?? 0) >= (o["updatedAt"]?.num ?? 0) {
                o["note"] = .string(f.note); o["updatedAt"] = .number(f.updatedAt ?? 0)
            }
            o["day"] = .string(webDayString(f.day))
            o["qid"] = f.qid.map { .number(Double($0)) } ?? (o["qid"] ?? .null)
            favByKey[k] = .object(o)
        }
        s["fav"] = .array(Array(favByKey.values))
        // checkins 并集（网页格式）
        var checkinsObj = s["checkins"]?.obj ?? [:]
        for d in checkins { checkinsObj[webDayString(d)] = .bool(true) }
        s["checkins"] = .object(checkinsObj)
        if checkedToday { s["checkedIn"] = .bool(true) }
        s["day"] = .string(webDayString(todayString()))
        // essays 草稿（保留云端自评字段，只更新文本）
        var essays = s["essays"]?.obj ?? [:]
        for (eid, text) in essayDrafts {
            var o = essays[eid]?.obj ?? [:]
            let cloudUpdated = o["nativeUpdated"]?.num ?? 0
            let localUpdated = essayDraftUpdated[eid] ?? 0
            if o["text"]?.str == nil || localUpdated >= cloudUpdated {
                o["text"] = .string(text)
                if localUpdated > 0 { o["nativeUpdated"] = .number(localUpdated) }
            }
            essays[eid] = .object(o)
        }
        s["essays"] = .object(essays)
        // aiGrades 并集（本机优先覆盖同题）
        var grades = s["aiGrades"]?.obj ?? [:]
        for (eid, g) in essayGrades { grades[eid] = JSONValue.from(g) }
        s["aiGrades"] = .object(grades)
        // mockHistory 并集
        var histKeys = Set<String>()
        var hist: [JSONValue] = []
        for h in s["mockHistory"]?.arr ?? [] {
            let o = h.obj
            let k = "\(o["id"]?.str ?? "")|\(o["day"]?.str ?? "")|\(o["score"]?.num ?? -1)"
            if histKeys.insert(k).inserted { hist.append(h) }
        }
        for h in mockHistory {
            let k = "\(h.id)|\(webDayString(h.day))|\(Double(h.score))"
            if histKeys.insert(k).inserted {
                var perMod: [String: JSONValue] = [:]
                for (mk, mv) in h.perMod {
                    perMod[mk] = .object(["s": .number(Double(mv.s)), "t": .number(Double(mv.t))])
                }
                hist.append(.object(["day": .string(webDayString(h.day)), "id": .string(h.id),
                                     "title": .string(h.title), "score": .number(Double(h.score)),
                                     "total": .number(Double(h.total)), "perMod": .object(perMod)]))
            }
        }
        s["mockHistory"] = .array(Array(hist.suffix(50)))
        // mockProgress：本机有未交卷才覆盖，云端有而本机没有时保留云端
        if let p = mockProgress {
            let items: [JSONValue] = p.items.map { q in
                var o: [String: JSONValue] = ["s": .string(q.s), "o": .array(q.o.map { .string($0) }),
                                              "a": .number(Double(q.a)), "w": .string(q.w ?? ""),
                                              "mod": .string(q.mod ?? "综合")]
                o["d"] = q.d.map { .string($0) } ?? .null
                return .object(o)
            }
            s["mockProgress"] = .object([
                "id": .string(p.id), "title": .string(p.title), "idx": .number(Double(p.idx)),
                "picked": .array(p.picked.map { .number(Double($0)) }),
                "seconds": .number(Double(p.paused ? p.remaining
                    : max(0, Int((p.deadline ?? 0) - Date().timeIntervalSince1970)))),
                "items": .array(items),
                "marked": .array(p.marked.map { .bool($0) }),
            ])
        }
        // doneByMod 取大；log 并集（按 name+score+day 去重，保留最近 200）
        var dbm = s["doneByMod"]?.obj ?? [:]
        for (k, v) in doneByMod { dbm[k] = .number(max(dbm[k]?.num ?? 0, Double(v))) }
        s["doneByMod"] = .object(dbm)
        var rbm = s["rightByMod"]?.obj ?? [:]
        for (k, v) in rightByMod { rbm[k] = .number(max(rbm[k]?.num ?? 0, Double(v))) }
        s["rightByMod"] = .object(rbm)
        var logKeys = Set<String>()
        var mergedLog: [JSONValue] = []
        for e in log {
            let k = "\(e.name)|\(e.score)|\(e.day)"
            if logKeys.insert(k).inserted {
                mergedLog.append(.object(["name": .string(e.name), "score": .number(Double(e.score)),
                                          "total": .number(Double(e.total)), "day": .string(e.day)]))
            }
        }
        for e in s["log"]?.arr ?? [] {
            let o = e.obj
            let k = "\(o["name"]?.str ?? "")|\(Int(o["score"]?.num ?? -1))|\(o["day"]?.str ?? "")"
            if logKeys.insert(k).inserted { mergedLog.append(e) }
        }
        s["log"] = .array(Array(mergedLog.prefix(200)))
        // flags：学过/测过只增不减
        var flags = s["flags"]?.obj ?? [:]
        if !lessonProg.isEmpty { flags["learned"] = .bool(true) }
        if doneCount > 0 || !mockHistory.isEmpty { flags["quizzed"] = .bool(true) }
        s["flags"] = .object(flags)
        return s
    }
}

// 22课讲解数据:由网页版 index.html 的 LESSONS 数组原样提取(JSON+Base64嵌入,离线可用)
let kLessonsB64: [String] = [
    "W3siaWQiOiJMMSIsIm1vZCI6IuiogOivreeQhuinoyIsInRpdGxlIjoi6YC76L6R5aGr56m6IMK3IOWunuivjeS4juaIkOivrSIsIm1pbnMiOjUwLCJyZWFsIjp0cnVlLCJpbnRybyI6WyLlhYjor7Tov5nnsbvpopjplb/ku4DkuYjmoLfvvJrkuIDmrrXor53ph4zmjJbmjonkuIDliLDkuInkuKror43vvIznu5nkvaDlm5vkuKrpgInpobnvvIjmr4/kuKrpgInpobnmmK/kuIDnu4Tor43vvInvvIzorqnkvaDpgInloavov5vljrvmnIDpgJrpobrjgIHmnIDotLTliIfnmoTkuIDnu4TjgILlroPmmK/oqIDor63nkIbop6Pph4zpopjph4/mnIDlpKfnmoTkuIDnsbvpopjvvIzmsrPljZfnnIHogIPnmoToqIDor63pg6jliIbov5HkuIDljYrmmK/lroPvvIzmiYDku6Xov5nkuIDor77mmK/mlbTkuKroqIDor63mqKHlnZfnmoTlnLDln7rjgIIiLCLkuLrku4DkuYjlvojlpJrkurrop4nlvpfpmr7vvJ/lm6DkuLrlroPogIPnmoTkuI3mmK/orqTor4blpJrlsJHor43vvIzogIzmmK/nu4blvq7lt67liKvvvJrkuKTkuKror43mhI/mgJ3lt67kuI3lpJrvvIzkvYbovbvph43kuI3lkIzjgIHmkK3phY3nmoTlr7nosaHkuI3lkIzjgIHmhJ/mg4XoibLlvankuI3lkIzjgILogIPor5XlsLHmmK/lnKjov5nlh6Dmr6vnsbPnmoTlt67liKvph4zliIbpq5jkuIvjgIIiLCLpm7bln7rnoYDlhYjlu7rnq4vkuInkuKrmpoLlv7XjgILnrKzkuIDvvIzor63looPvvJrnqbrliY3nqbrlkI7nmoTlj6XlrZDkvJrnu5nlh7rmj5DnpLrvvIzloavku4DkuYjor43kuI3mmK/lh63mhJ/op4nvvIzogIzmmK/ooqvkuIrkuIvmlofpmZDlrprnmoTjgILnrKzkuozvvIzmkK3phY3vvJrmnInkupvor43lj6rog73ot5/nibnlrprnmoTlr7nosaHov57nlKjvvIzmr5TlpoLjgIzlj5HmiazjgI3mjqXnsr7npZ7jgIHkvKDnu5/vvIzjgIzlj5HmjKXjgI3mjqXkvZznlKjjgIHkvJjlir/vvIzmjqXplJnkuoblsLHmmK/plJnjgILnrKzkuInvvIzoibLlvanvvJropJLkuYnjgIHotKzkuYnjgIHkuK3mgKfopoHlkozmlofmrrXnmoTmgIHluqbkuIDoh7TvvIzlpLjkurrnmoTlnLDmlrnkuI3og73loavotKzkuYnor43jgIIiLCLlgZrov5nnsbvpopjnmoTpobrluo/msLjov5zmmK/vvJrlhYjor7vmlofmrrXmib7mj5DnpLrvvIzlho3pgJDnqbrmjpLpmaTjgILkuI3opoHkuIDkuIrmnaXlsLHnm6/nnYDpgInpobnnjJzvvIzpgInpobnmmK/nlKjmnaXmjpLpmaTnmoTvvIzkuI3mmK/nlKjmnaXpgInnmoTjgIIiXSwibWV0aG9kIjpbIumAmuivu+WFqOauteWGjeS4i+aJi++8muWFiOaKiuaVtOauteivneivu+WujO+8jOW8hOa4heWug+WcqOiusuS7gOS5iOOAgeaAgeW6puaYr+ikkuaYr+i0rO+8jOWGjeWbnuWktOeci+epuuOAguWPquivu+epuuaJgOWcqOeahOWNiuWPpe+8jOaYr+S4ouWIhuesrOS4gOWQjeeahOWOn+WboOOAgiIsIuaJvuaPkOekuuivje+8muepuueahOWJjeWQjuW4uOacieino+mHiuOAgeWvueW6lOaIlui9rOaKmOKAlOKAlOOAjOWPjeWkjeaJk+ejqOWIsOWIhuavq+S4jeW3ruOAjeaPkOekuuiupOecn++8jOOAjOS9huaYr+OAgeWNtOOAjeaPkOekuuWJjeWQjuaEj+aAneebuOWPje+8jOOAjOeUmuiHs+OAgeabtOOAjeaPkOekuueoi+W6pumAkui/m+OAguaPkOekuuaJvuWIsOS6hu+8jOepuueahOaEj+aAneWwseWumuS9j+S6huS4gOWkp+WNiuOAgiIsIuWkmuepuumimOWFiOWBmuacgOacieaKiuaPoeeahOepuu+8muWTquS4quepuueahOaPkOekuuacgOaYjuaYvuOAgeWTquS4quivjeS9oOacgOeGn++8jOWFiOS7juWug+WFpeaJi++8jOeUqOWug+aOkumZpOaOieS4gOWIsOS4pOS4qumAiemhue+8jOWGjeeci+WJqeS4i+eahOepuu+8jOmavuW6pueri+WIu+WHj+WNiuOAgiIsIui+qOi/keS5ieivjeavlOS4ieagt++8muavlOi9u+mHje+8iOOAjOegtOWdj+OAjeavlOOAjOaNn+Wdj+OAjemHje+8ieOAgeavlOiMg+WbtO+8iOOAjOeIseaItOOAjeWPqueUqOS6juS6uu+8jOOAjOeIseaKpOOAjeS6uuOAgeeJqemDveWPr+S7pe+8ieOAgeavlOaQremFje+8iOOAjOaUuei/m+OAjeaOpeaWueazleOAgeW3peS9nO+8jOOAjOaUueWWhOOAjeaOpeeUn+a0u+OAgeWFs+ezu+OAgeeOr+Wig++8ieOAgiIsIuaIkOivreWFiOafpeS4pOS7tuS6i++8muaEn+aDheiJsuW9qeWvueS4jeWvue+8iOikkui0rOWIq+WPje+8ieOAgeS9v+eUqOWvueixoeWvueS4jeWvue+8iOOAjOmdkuaiheeruemprOOAjeWPquiDveW9ouWuueeUt+Wls+Wwj+aXtuWAmeeahOaDheiwiu+8jOeUqOWcqOWQjOS6i+i6",
    "q+S4iuWwseaYr+mUme+8ieOAgiIsIumAieWujOS7o+WFpemAmuivu+S4gOmBje+8muivu+i1t+adpemhuuOAgemAu+i+kemAmuOAgeiJsuW9qeS4gOiHtO+8jOaJjeeul+Wumueov++8m+S7u+S9leS4gOWkhOWIq+aJremDveimgeWbnuWktOaNouOAgiJdLCJleCI6eyJzIjoi5L6L6aKY77ya6L+Z5L2N6ICB5bel5Yyg5YGa5LqL5LiA5ZCRX19fX++8jOWTquaAleaYr+acgOS4jei1t+ecvOeahOmbtuS7tu+8jOS5n+imgeWPjeWkjeaJk+ejqOWIsOWIhuavq+S4jeW3ruOAgiIsIm8iOlsi5LiA5Lid5LiN6IufIiwi57KX5p6d5aSn5Y+2Iiwi5pW36KGN5LqG5LqLIiwi5b6X6L+H5LiU6L+HIl0sImEiOjAsInciOiLlkI7mlofjgIzlj43lpI3miZPno6jliLDliIbmr6vkuI3lt67jgI3lsLHmmK/mj5DnpLrvvJrlvaLlrrnlgZrkuovorqTnnJ/jgIHkuIDngrnkuI3pqazomY7vvIzmraPmmK/jgIzkuIDkuJ3kuI3oi5/jgI3jgILlhbbkvZnkuInpobnpg73mmK/pqazomY7mlbfooY3vvIzkuI7or63looPnm7jlj43jgIIifSwiZXgyIjp7InMiOiLkvovpopjkuozvvJrku5blgZrkuovmgLvmmK9fX19f77yM5LuO5LiN5ouW5rOl5bim5rC077yM5Lqk5Luj55qE5Lu75Yqh5b2T5aSp5bCx6IO95Yqe5a6M44CCIiwibyI6WyLpm7fljonpo47ooYwiLCLmi5bmi5bmi4nmi4kiLCLnirnosavkuI3lhrMiLCLmhaLmhaLlkJ7lkJ4iXSwiYSI6MCwidyI6IuesrOS4gOatpeaJvuaPkOekuu+8muepuuWQjueahOOAjOS7juS4jeaLluazpeW4puawtOOAgeS6pOS7o+eahOS7u+WKoeW9k+WkqeWwseiDveWKnuWujOOAjeaKiuaEj+aAneWumuatu+S6huKAlOKAlOihjOWKqOi/hemAn+OAgeWKnuS6i+aenOaWreOAguesrOS6jOatpemAkOmhueaOkumZpO+8muaLluaLluaLieaLieOAgeaFouaFouWQnuWQnumDveaYr+ejqOi5re+8jOeKueixq+S4jeWGs+aYr+aLv+S4jeWumuS4u+aEj++8jOmDveS4juaPkOekuuebuOWPjeOAguWPquacieOAjOmbt+WOiemjjuihjOOAjeW9ouWuueihjOWKqOi/hemAn+OAgeaenOaWreacieWKm++8jOS4juaPkOekuuWujOWFqOWvueW6lOOAguesrOS4ieatpeS7o+WFpemAmuivu++8muivreS5iemhuuOAgeiJsuW9qeato++8jOWumumAiSBB44CCIn0sInRyYXBzIjpbIuS4pOS4quepuueahOmimO+8jOWFiOWBmuacieaKiuaPoeeahOmCo+S4quepuu+8jOeUqOWug+aOkumZpOmAiemhue+8jOWGjeWbnuWktOeci+WPpuS4gOS4quepuuOAgiIsIumBh+WIsOmDveiupOivhueahOaIkOivreWIq+aApeedgOmAie+8jOWFiOaDs+Wug+OAjOS4jeiDveeUqOWcqOWTquOAje+8muaQremFjeWvueixoemUme+8jOavlOivjeS5ieS4jeaHguabtOW4uOingeOAgiIsIuacm+aWh+eUn+S5ieaYr+aIkOivreesrOS4gOWkp+Wdke+8muOAjOW3ruW8uuS6uuaEj+OAjeaYr+Wkp+iHtOS7pOS6uua7oeaEj++8iOikkuS5ie+8ie+8jOS4jeaYr+S4jea7oeaEj++8m+OAjOaWh+S4jeWKoOeCueOAjeaYr+WGmeW+l+W/q+iAjOWlve+8jOS4jeaYr+a2guaUueOAguaLv+S4jeWHhuaXtu+8jOWbnuaDs+Wug+acgOW4uOingeeahOeUqOS+i+OAgiIsIueoi+W6puivjeimgeWvueS9je+8muaWh+auteivtOOAjOeVpeacieaUueWWhOOAjeWwseS4jeiDveWhq+OAjOeEleeEtuS4gOaWsOOAje+8jOivtOOAjOW9u+W6leWksei0peOAjeWwseS4jeiDveWhq+OAjOeojeacieaMq+aKmOOAje+8jOi9u+mHjeWvueS4jeS4iuWQjOagt+aOkumZpOOAgiJdLCJzdW0iOiLpgLvovpHloavnqbrkuI3pnaDog4zor43mtbfvvIzpnaDkuInku7bkuovvvJror7vlhajmrrXjgIHmib7mj5DnpLrjgIHmr5Tlt67liKvjgILlhYjnlKjor63looPlrprkvY/nqbrnmoTlpKfmhI/vvIzlho3lnKjov5HkuYnor43kuYvpl7Tmr5Tovbvph43jgIHmr5TojIPlm7TjgIHmr5TmkK3phY3vvIzmnIDlkI7ku6PlhaXpgJror7vnoa7orqTjgIIiLCJxdWl6IjpbeyJzIjoi5LiW5LqL55qE5Y+Y5YyW5aaCX19fX++8jOekvuS8mueahOWPkeWxlei2iuadpei2iuW/q++8jOaVheS5oeeahOmdouiyjF9fX1/vvIzkvYbmm7TmlrDkuK3kuZ/mnInml6Dms5XlvKXooaXnmoTpgZfmhr7jgIIiLCJvIjpbIuayp+a1t+ahkeeUsCDlj5jljJblpJrnq68iLCLnmb3kupHoi43ni5cg5pel5paw5pyI5byCIiwi5pel5Ye65pel6JC9IOWmgumalOS4ieeniyIsIuS6keiwsuazouivoSDlpKnnv7vlnLDopoYiXSwiYSI6MSwidyI6IuOAjOeZveS6keiLjeeLl+OAjeavlOWWu+S4luS6i+WPmOW5u+aXoOW4uO+8jOato+WQiOOAjOS4luS6",
    "i+eahOWPmOWMluOAje+8m+ekvuS8muWPkeWxleW/q++8jOaVheS5oemdouiyjOOAjOaXpeaWsOaciOW8guOAjeOAguOAjOayp+a1t+ahkeeUsOOAjeS+p+mHjeWPmOWMluW3qOWkp+S4lOWOhuaXtuS5hei/nO+8jOOAjOWPmOWMluWkmuerr+OAjeWkmuW9ouWuueiKseagt+Wkmu+8m+OAjOWmgumalOS4ieeni+OAjeaYr+aAneW/teS5i+aDhe+8m+OAjOS6keiwsuazouivoeOAjeW9ouWuueWxgOWKv+ivoeiwsu+8jOWdh+S4jeWQiOOAgiJ9LHsicyI6Iua1t+ixmue+pOW+iOW/q+WcsOWJjeWJjeWQjuWQjl9fX1/vvIzlpb3lg4/lnKjmjpLpmJ/kvLznmoRfX19f6Zif5LyN77yM54S25ZCO77yM6ZqP552A5LiA5Liq5LiN6K+m55qE5L+h5Y+377yM5a6D5Lus5YWo6YO96L2s5bC+5ZCR5aSn5rW3X19fX+OAgua1t+ixmuacieWkp+eahOWktOiEkeWSjOWkmueaseeahOWkp+iEkeearuWxgu+8jOS4juS6uuiEkeW5tuaXoOS4pOagt+OAguS4gOiIrOiupOS4uu+8jOa1t+ixmuWktOiEkeeahOS4u+imgeS9nOeUqOWcqOS6juWItumAoOmfs+iur+OAguWcqOa1t+W6leinhuWKm+WPl+mZkO+8jOWjsOmfs+aYr+W+iOWlveeahF9fX1/mlrnlvI/vvIzogIzmtbfosZrlhbfmnInkuI3lkIznmoTkvKDlo7Dms5XjgIIiLCJvIjpbIua4uOWKqCDosIPmlbQg5oy66L+bIOS8oOmAkiIsIua4uOeOqSDosIPliqgg6L+b5Y+RIOS8oOi+viIsIua4uOWKqCDosIPmlbQg6L+b5Y+RIOS8oOi+viIsIua4uOeOqSDosIPliqgg5oy66L+bIOS8oOmAkiJdLCJhIjoyLCJ3Ijoi5rW36LGa5Zyo5rC05Lit5piv44CM5ri45Yqo44CN5LiN5piv44CM5ri4546p44CN77yb6Zif5LyN55So44CM6LCD5pW044CN77yM44CM6LCD5Yqo44CN5aSa55So5LqO5Lq65ZGY44CB5YW15Yqb55qE6LCD6YWN77yb44CM6L+b5Y+R44CN5piv5Ye65Y+R5YmN6L+b77yM44CM5oy66L+b44CN5aSa5oyH5Yab6Zif5ZCR57q15rex5o6o6L+b77yb5aOw6Z+z55qE5L2c55So5piv5oqK5L+h5oGv44CM5Lyg6L6+44CN57uZ5ZCM5Ly077yM5by66LCD55So5aOw6Z+z5Lqk5rWB77yM6YCJ44CM5Lyg6L6+44CN44CCIn0seyJzIjoi6K+a54S277yM5oiR5Lus55qE5rCR5peP57uP5Y6G5LqG6Zq+5Lul6K6h5pWw55qEX19fX++8jOWPr+aYr+S4reWNjuawkeaXj+mhveW8uuS4jeWxiOeahOeyvuawlOelnuWSjOiHquS/oeWKm+S7juadpemDveayoeaciV9fX1/ov4fvvIzlroPnirnlpoLkuIDluqflt43ls6jlo67kuL3msLjkuI3lgJLnmoTkuIfph4zplb/ln47vvIzlsbnnq4vlnKjkuK3ljY7lhL/lpbPnmoTlv4Pph4zvvIzlubZfX19f5LiN57ud77yM57q154S25Y6G57uP5Y2D5bm055qE6aOO6Zuo5rKn5qGR44CCIiwibyI6WyLlhoXlpJbkuqTlm7Ag54aE54GtIOaoquS6mCIsIui1sOaKleaXoOi3ryDmtojnga0g6IC456uLIiwi5bGx56m35rC05bC9IOe7neeBrSDkvLjlsZUiLCLlhoXlv6flpJbmgqMg5rOv54GtIOe7teW7tiJdLCJhIjozLCJ3Ijoi5rCR5peP57uP5Y6G55qE5Zuw6Zq+5bGA6Z2i55So44CM5YaF5b+n5aSW5oKj44CN77yb57K+56We5bGC6Z2i55qE5raI5Lqh55So44CM5rOv54Gt44CN77yb44CM57u15bu25LiN57ud44CN5piv5Zu65a6a5pCt6YWN77yM5b2i5a656L+e57ut5LiN5pat44CC44CM54aE54Gt44CN5aSa5oyH54Gr54Sw77yM44CM5qiq5LqY44CN5oyH5qiq5ZCR5bu25bGV77yM5LiO44CM5LiN57ud44CN5LiN5pCt44CCIn0seyJzIjoi6L+Z5rex5bGF5aSq5Y2O5bGx5Lit55qE5LqR5rmW77yM5Y2D55m+5bm05p2l5Luw5pyb552A6IuN57+g5Y+k5pyo77yMX19fX+edgOerueael+mjjuivre+8jOW7tuaMueedgOa2k+a2k+a6qua1ge+8jOiejeWkqeWcsOaXpeaciOS6juaAgOS4reOAguingeivgeedgOWxseays+ayp+ahke+8jF9fX1/nnYDov5nmlrnlj6TogIHnmoTlnJ/lnLDjgILkuo7kuIfniannlJ/plb/nmoToioLlpY/kuK3vvIzmhJ/nn6XnnYDlpKflnLDnmoTlhrfmmpbvvIzomZrmgIDoi6XosLflnLDpu5jpu5hfX19f552A5Y6G5Y+y5bKB5pyI44CCIiwibyI6WyLogYblkKwg5a6I5pybIOayiea9nCIsIuWAvuWQrCDlrojmiqQg5rKJ5r2cIiwi6IGG5ZCsIOWuiOacmyDmsonmt4AiLCLlgL7lkKwg5a6I5oqkIOayiea3gCJdLCJhIjoyLCJ3Ijoi44CM6IGG5ZCs44CN5piv5Lmm6Z2i5YyW55qE55So5b+D5ZCs77yM5LiO44CM56u55p6X6aOO6K+t44CN55qE5paH5a2m6K+t5aKD5pu05ZCI77yM44CM5YC+5ZCs44CN5aSa55So5LqO5ZCs5Y+W5oSP6KeB77yb44CM5a6I5pyb44CN6L+Z",
    "5pa55Zyf5Zyw5ZCr5rex5oOF5a6I5YCZ5LmL5oSP77yb5bKB5pyI5Zyo5rmW5Lit44CM5rKJ5reA44CN77yM5oyH5pe25YWJ56ev5reA5LiL5p2l77yM44CM5rKJ5r2c44CN5aSa5oyH5Lq65r2c5b+D6ZK756CU77yM5Li76K+t5LiN5ZCI44CCIn0seyJzIjoi5rGC5pyo5LmL6ZW/6ICF77yM5b+FX19fX+WFtuagueacrO+8m+assua1geS5i+i/nOiAhe+8jOW/hV9fX1/lhbbms4nmupDvvJvmgJ3lm73kuYvlronogIXvvIzlv4VfX19f5YW25b635LmJ44CCIiwibyI6WyLnp68g5rWaIOWbuiIsIuWbuiDnp68g5rWaIiwi5Zu6IOa1miDnp68iLCLmtZog56evIOWbuiJdLCJhIjoyLCJ3Ijoi5Ye66Ieq6a2P5b6B44CK6LCP5aSq5a6X5Y2B5oCd55aP44CL5Y6f5paH77ya5Zu65YW25qC55pys44CB5rWa5YW25rOJ5rqQ44CB56ev5YW25b635LmJ44CC44CM5rWa44CN5piv55aP6YCa44CB5Yqg5rex5rC05rqQ77yb5b635LmJ6Z2g56ev57Sv77yM55So44CM56ev44CN44CCIn1dfSx7ImlkIjoiTDIiLCJtb2QiOiLoqIDor63nkIbop6MiLCJ0aXRsZSI6IueJh+autemYheivuyDCtyDkuLvml6jkuI7mhI/lm74iLCJtaW5zIjo1MCwicmVhbCI6dHJ1ZSwiaW50cm8iOlsi6L+Z57G76aKY57uZ5L2g5LiA5bCP5q616K+d77yI6YCa5bi45LiA5Lik55m+5a2X77yJ77yM6Zeu5L2g6L+Z5q616K+d5Li76KaB6K+05piO5LqG5LuA5LmI44CB5L2c6ICF55qE5oSP5Zu+5piv5LuA5LmI44CC5a6D6ICD55qE5piv5oqT6YeN54K555qE6IO95Yqb77ya5LiA5q616K+d6YeM5pyJ6IOM5pmv44CB5pyJ5L6L5a2Q44CB5pyJ5pWw5o2u77yM5L2G5L2c6ICF55yf5q2j5oOz6K+055qE5b6A5b6A5Y+q5pyJ5LiA5Y+l44CCIiwi5YWI5YiG5riF5Lik5Liq6Zeu5rOV44CC44CM5Li76KaB6K+05piOIC8g5Li76KaB6KeC54K5IC8g5Li75peo44CN6Zeu55qE5piv5paH5q615pys6Lqr6K+05LqG5LuA5LmI77yM562U5qGI5b+F6aG76IO95Zyo5Y6f5paH6YeM5om+5Yiw5L6d5o2u77yb44CM5oSP5Zyo6K+05piOIC8g5oSP5Zu+44CN6Zeu55qE5piv5L2c6ICF5oOz5YCf6L+Z5q616K+d6L6+5Yiw5LuA5LmI55uu55qE77yM5Y+v5Lul5Zyo5Li75peo5Z+656GA5LiK5b6A5YmN5o6o5LiA5q2l77yM5q+U5aaC5paH5q615Zyo6K6y5LiA5Liq6Zeu6aKY77yM5oSP5Zu+5b6A5b6A5piv5ZG85ZCB6Kej5Yaz6L+Z5Liq6Zeu6aKY44CCIiwi5paH5q6155qE57uT5p6E5bCx6YKj5LmI5Yeg56eN77ya5YWI5o+Q5Ye66Zeu6aKY5YaN5YiG5p6Q5oiW6Kej5Yaz77yb5YWI57uZ546w6LGh5YaN5LiL57uT6K6677yb55So6L2s5oqY5oqK6YeN54K55pS+5Zyo5ZCO5Y2K5q6177yb55So5L6L5a2Q6K666K+B5YmN6Z2i55qE6KeC54K544CC6K+755qE5pe25YCZ6aG65omL5Yik5pat5a6D5piv5ZOq5LiA56eN44CB6YeN54K56JC95Zyo5ZOq77yM5b+D6YeM5bCx5pyJ5pWw5LqG44CCIiwi6Zu25Z+656GA6K6w5L2P5LiA5Y+l6K+d77ya5L6L5a2Q44CB5pWw5o2u44CB6IOM5pmv6YO95piv6YWN6KeS77yM6KeC54K55Y+l5omN5piv5Li76KeS44CC6YCJ6aG55aaC5p6c5Y+q5aSN6L+w6YWN6KeS77yM5aSa5Y2K5LiN5piv562U5qGI44CCIl0sIm1ldGhvZCI6WyLlhYjor7vmlofmrrXliIbnu5PmnoTvvJrovrnor7vovrnnlZnmhI/ovazmipjor43vvIjkvYbjgIHnhLbogIzjgIHljbTvvInjgIHmgLvnu5Por43vvIjlm6DmraTjgIHlj6/op4HjgIHmgLvkuYvvvInjgIHlm6Dmnpzor43vvIjlm6DkuLrjgIHmiYDku6XvvInvvIzph43ngrnlj6XlpJrljYrol4/lnKjlroPku6zlkI7pnaLjgIIiLCLlnIjlh7rkuLvpopjor43vvJrmlbTmrrXlj43lpI3lh7rnjrDmiJbpppblsL7lkbzlupTnmoTpgqPkuKrmoLjlv4PmpoLlv7XlsLHmmK/kuLvpopjor43vvIzmr5TlpoLmlbTmrrXpg73lnKjorrLjgIzlvq7mm7TmlrDjgI3vvIznrZTmoYjpgInpobnph4zmsqHmnInov5nkuKror43lsLHopoHorabmg5XjgIIiLCLliKTmlq3mlofmrrXnsbvlnovvvJrorrLpgZPnkIbnmoTmib7op4Lngrnlj6XvvIzorrLpl67popjnmoTnnIvkvZzogIXmgIHluqbvvIzku4vnu43or7TmmI7nsbvnmoTnnIvlroPlm7Tnu5Xlk6rkuKrlr7nosaHlsZXlvIDjgIIiLCLpgInpobnpgJDpobnov4fnrZvvvJrlj6rorrLkvovlrZDmiJbmn5DkuKrnu4boioLnmoTvvIzmjpLpmaTvvJvmiorjgIzlj6/og73jgI3or7TmiJDjgIzlv4XnhLbjgI3jgIHmiorpg6jliIbor7TmiJDlhajpg6jnmoTvvIzmjpLpmaTvvJvlkozmlofmrrXmgIHluqbnm7jl",
    "j43nmoTvvIzmjpLpmaTjgIIiLCLmhI/lm77popjlpJrotbDljYrmraXvvJrkuLvml6jmmK/mj5Dlh7rpl67popjvvIzmhI/lm77pgInlkbzlkIHop6PlhrPvvJvkuLvml6jmmK/ku4vnu43lgZrms5XvvIzmhI/lm77pgInmjqjlub/lgZrms5XjgILkvYblj6rog73otbDljYrmraXvvIzljp/mloflrozlhajmsqHmj5DnmoTnu5Porrrlho3mraPnoa7kuZ/kuI3pgInjgIIiLCLkuKTkuKrpgInpobnnuqDnu5Pml7bvvIzmr5TosIHmm7TlhajpnaLvvJrog73lkIzml7bnvankvY/kuLvpopjor43lkozkvZzogIXokL3ngrnnmoTpgqPkuKrvvIzmiY3mmK/mnIDkvbPnrZTmoYjjgIIiXSwiZXgiOnsicyI6IuS+i+mimO+8mui/keW5tOadpe+8jOS4jeWwkeWfjuW4guWcqOiAgeWfjuWMuuaUuemAoOS4reS/neeVmeS6humqkealvOOAgeiAgeW3t+WSjOW4gumbhu+8jOWPquWBmuS/rue8ruS4juWKn+iDveabtOaWsOOAguS6i+WunuivgeaYju+8jOi/meS6m+eVmeS9j+OAjOeDn+eBq+awlOOAjeeahOihl+WMuu+8jOa4uOWuoumHj+WSjOWxheawkea7oeaEj+W6pumDvemrmOS6juaOqOWAkumHjeW7uueahOaWsOihl+WMuuOAgui/meauteaWh+Wtl+S4u+imgeivtOaYju+8miIsIm8iOlsi6ICB5Z+O5Yy65pS56YCg5bqU5o6o5YCS6YeN5bu6Iiwi5L+d55WZ54Of54Gr5rCU55qE5pS56YCg5pu05Y+X6K6k5Y+vIiwi5ri45a6i5pu05Zac5qyi6ICB6KGX5Yy6Iiwi5Z+O5biC5pS56YCg6KaB5Lul5bGF5rCR5ruh5oSP5bqm5Li65ZSv5LiA5qCH5YeGIl0sImEiOjEsInciOiLmlofmrrXnlKjlr7nmr5Tor7TmmI7vvJrkv53nlZnng5/ngavmsJTnmoTooZfljLrmlYjmnpzmm7Tlpb3vvIzkuLvml6jokL3lnKjjgIzkv53nlZnng5/ngavmsJTnmoTmlLnpgKDmm7Tlj5forqTlj6/jgI3jgIJBIOS4juaWh+aEj+ebuOWPje+8m0Mg5Y+q6K+05ri45a6i5LiA6Z2i77ybRCDnmoTjgIzllK/kuIDmoIflh4bjgI3ljp/mlofmsqHor7TvvIzlvJXnlLPov4flpLTjgIIifSwiZXgyIjp7InMiOiLkvovpopjkuozvvJrln47luILmm7TmlrDkuK3vvIzkuI7lhbblpKfmi4blpKflu7rvvIzkuI3lpoLlnKjkv53nlZnljp/mnInmoLzlsYDnmoTln7rnoYDkuIrlgZrlvq7mm7TmlrDvvJrkv67nvK7ogIHlu7rnrZHjgIHooaXpvZDlhazlhbHorr7mlr3jgIHlvJXlhaXmlrDkuJrmgIHjgILov5nmoLfml6LnlZnkvY/kuobln47luILorrDlv4bvvIzlj4jmlLnlloTkuoblsYXmsJHnlJ/mtLvjgILov5nmrrXmloflrZfkuLvopoHor7TmmI7vvJoiLCJvIjpbIuWkp+aLhuWkp+W7uuaYr+WfjuW4guabtOaWsOeahOS4u+imgeaWueW8jyIsIuW+ruabtOaWsOWFvOmhvuWfjuW4guiusOW/huS4juWxheawkeeUn+a0uyIsIuWfjuW4guabtOaWsOWwseaYr+S/rue8ruiAgeW7uuetkSIsIuaUueWWhOWxheawkeeUn+a0u+WPquiDvemdoOW8leWFpeaWsOS4muaAgSJdLCJhIjoxLCJ3Ijoi56ys5LiA5q2l5om+6YeN54K55Y+l77ya44CM5LiO5YW25aSn5ouG5aSn5bu677yM5LiN5aaC4oCm4oCm44CN5piv5a+55q+U6KGo5oCB77yM6YeN54K55Zyo44CM5LiN5aaC44CN5ZCO6Z2i55qE5b6u5pu05paw44CC56ys5LqM5q2l5a6a5Li76aKY6K+N77ya5pW05q615Zu057uV44CM5b6u5pu05paw44CN5bGV5byA44CC56ys5LiJ5q2l6YCQ6aG5562b77yaQSDkuI7mlofmhI/nm7jlj43vvJtDIOWPquaKk+S9j+W+ruabtOaWsOeahOS4gOS4quWKqOS9nO+8jOS7peWBj+amguWFqO+8m0Qg55qE44CM5Y+q6IO944CN5Y6f5paH5rKh6K+044CC5Y+q5pyJIEIg5ZCM5pe2572p5L2P5Li76aKY6K+N5ZKM6JC954K577yI55WZ5L2P6K6w5b+G44CB5pS55ZaE55Sf5rS777yJ77yM6YCJIELjgIIifSwidHJhcHMiOlsi55yL5Yiw44CM5Li76KaB6K+05piOIC8g5Li76KaB6KeC54K544CN5YWI5ZyI5Li76aKY6K+N77yM5YaN6YCQ6aG55qC45a+56YCJ6aG56YeM5pyJ5rKh5pyJ6L+Z5Liq6K+N44CCIiwi5oSP5Zu+6aKY6YeM5pyA44CM5q2j56Gu5b6X56m65rOb44CN55qE6YCJ6aG55b6A5b6A5piv6Zm36Zix77yM6KaB6YCJ5ZKM5paH5q616Zeu6aKY5pyA6LS05ZCI55qE6YKj5LiA5Liq44CCIiwi44CM5q2j56Gu55qE5bqf6K+d44CN6Zm36Zix77ya6YCJ6aG56K+05b6X5pS+5LmL5Zub5rW36ICM55qG5YeG77yI5q+U5aaC44CM6KaB6YeN6KeG5Yib5paw44CN77yJ77yM5Y205rKh5omj5L2P5paH5q6155qE5YW35L2T5a+56LGh77yM5b6A5b6A5LiN5piv5pyA5L2z562U5qGI44CCIl0sInN1bSI6IueJh+autemYheivu+WF",
    "iOaKk+e7k+aehOWGjeaKk+S4u+mimOivje+8jOingueCueWPpemHjeS6juS+i+WtkOWSjOaVsOaNruOAguS4u+aXqOmimOeahOetlOahiOimgeacieWOn+aWh+S+neaNru+8jOaEj+WbvumimOWPquWcqOS4u+aXqOS4iuWQiOeQhuW8leeUs+WNiuatpe+8jOW8leeUs+i/h+WktOWSjOWPquaKk+e7huiKgumDveaYr+mUmeOAgiIsInF1aXoiOlt7InMiOiLmnInkuKrmlZnmjojmiorlrabnlJ/liIbmiJDlh6Dnu4TvvIzlj5Hnu5nmr4/nu4TkuIDkupvmi7zlm77noo7niYfvvIzlubbkuJTorqHml7bvvIznnIvnnIvlk6rkuIDnu4Tog73lpJ/mnIDlhYjlrozmiJDjgILlhbblrp7vvIzmr4/niYfmi7zlm77og4zpnaLpg73mjInpobrluo/moIfms6jkuobmlbDlrZflj6rpnIDopoHmjInnhafov5nkupvmlbDlrZfnmoTpobrluo/mi7zmjqXvvIzlvojlv6vlsLHog73mi7zlh7rmlbTkuKrnlLvpnaLvvIzkuI3ov4flvojlsJHmnInlk6rnu4Tms6jmhI/liLDov5nkuIDngrnvvIzmnInnmoTmi7zkuoblvojplb/ml7bpl7TmiY3lj5HnjrDog4zpnaLmnInmlbDlrZfmoIforrDvvIzmnInnmoTljovmoLnlsLHmsqHnnIvliLDjgIIg6L+Z5q615paH5a2X5oSP5Zyo6K+05piO77yaIiwibyI6WyLnu4boh7TnmoTop4Llr5/mm7TmnInliKnkuo7miJDlip8iLCLms6jmhI/mraPlj43kuKTpnaLmiY3og73lhajpnaLkuobop6PkuovniakiLCLmnLrkvJrlj6rnu5nmnInlh4blpIfnmoTkuroiLCLno6jliIDkuI3or6/noI3mn7Tlt6UiXSwiYSI6MCwidyI6IuaLvOW+l+W/q+aFoueahOW3ruWIq++8jOWcqOS6juacieayoeacieazqOaEj+WIsOaLvOWbvuiDjOmdoueahOaVsOWtl+agh+iusOKAlOKAlOS5n+WwseaYr+inguWvn+aYr+WQpue7huiHtOOAgkIg55qE44CM5q2j5Y+N5Lik6Z2i44CN5piv5a2X6Z2i5byV55Sz77ybQ+OAgUQg6K6y55qE6YO95piv5LqL5YWI5YeG5aSH77yM5paH5q615rKh5pyJ5L2T546w44CC77yI55yf6aKY5p2l5rqQ77yaMjAxMSDlubQgNDI0IOiBlOiAg++8iSJ9LHsicyI6Iue7huWwj+eahOeBq+WxseeBsOS4reWQq+acieS6jOawp+WMluehhe+8jOi/meenjeWMluWQiOeJqeeahOeGlOeCueaYrzExMDDmkYTmsI/luqbjgILogIznm67liY3lpKfpg6jliIbpo57mnLrnmoTmtqHova7lj5HliqjmnLrlt6XkvZzmuKnluqbkuLoxNDAw5pGE5rCP5bqm77yM5LiA5pem54Gr5bGx54Gw6KKr5ZC45YWl5byV5pOO55qE5YaF6YOo77yM5LqM5rCn5YyW56GF5rq25YyW5ZCO5bCx5Lya5ZC46ZmE5Zyo5rah6L2u5Y+254mH5ZKM5rah6L2u5a+85ZCR5Y+254mH5LiK77yM5a+86Ie054G+6Zq+5oCn5ZCO5p6c44CCMTk4MuW5tO+8jOS4pOaetumjnuacuuabvue7j+S7juWNsOW6puWwvOilv+S6muilv+eIquWTh+ecgeWKoOmahui0oeeBq+WxseWWt+WPkeeahOeBq+WxseeBsOS4reepv+i/h++8jOS4pOaetumjnuacuueahOWFq+S4quW8leaTjuWFqOmDqOWBnOi9rO+8jOWcqOS7jjExMDAw57Gz6auY56m65ruR57+U6IezNDAw57Gz6auY5bqm5ZCO5omN6YeN5paw5ZCv5Yqo5b6X5Lul57Sn5oCl6L+r6ZmN44CCIOi/meauteaWh+Wtl+S4u+imgeS7i+e7je+8miIsIm8iOlsi54Gr5bGx54Gw5a+56aOe5py66aOe6KGM5pyJ5Lil6YeN5b2x5ZONIiwi5LqM5rCn5YyW56GF5piv54Gr5bGx54Gw55qE5Li76KaB5oiQ5YiGIiwi6ZmN5rip6IO95L2/6aOe5py65pyJ5pWI6YG/5YWN54Gr5bGx54Gw55qE5Y2x5a6zIiwi5Y6G5Y+y5LiK54Gr5bGx5Za35Y+R5pu+6Zmp5Lqb5a+86Ie06aOe6KGM5LqL5pWFIl0sImEiOjAsInciOiLmlofmrrXlhYjorrLngavlsbHngbDooqvlkLjlhaXlvJXmk47kvJrpgKDmiJDngb7pmr7mgKflkI7mnpzvvIzlho3kuL4gMTk4MiDlubTkuKTmnrbpo57mnLrpmankupvlnaDmr4HnmoTkvovlrZDvvIzpg73mmK/lnKjku4vnu43ngavlsbHngbDlr7npo57ooYzlronlhajnmoTkuKXph43lvbHlk43jgIJCIOWPquaKk+S9j+aIkOWIhue7huiKgu+8m0Mg5paH5q615pyq5o+Q77ybRCDlj6rmmK/kvovlrZDmnKzouqvvvIzkuI3og73mpoLmi6zkuLvml6jjgILvvIjnnJ/popjmnaXmupDvvJoyMDExIOW5tCA0MjQg6IGU6ICD77yJIn0seyJzIjoi5LuO576K55qu57q444CB56u5566A5Yiw57q45byg44CB5rS75a2X5Y2w5Yi35pyv55qE5Y+R5piO77yM5LuO6I6r5bCU5pav55S156CB44CB5LqM6L+b5Yi25Luj56CB5Yiw5b2x5YOP55qE5pWw5a2X5YyW77yM5paH5YyW5Lqn5ZOB55qE6L295L2T77yM6LaK5p2l6LaK6L2755uI77yM57K+56We5Lqn",
    "5ZOB55qE5Lyg5pKt5Lmf6LaK5p2l6LaK6L+F5o2344CC54m55Yir5piv5LqS6IGU572R55qE5Y+R5piO5ZKM5bqU55So5q2j5aW95omT56C05LqG5paH5YyW55qE5YaF5a655Lyg5pKt55qE5pe256m655WM6ZmQ77yM6K6p5paH5a2X44CB6KeG6aKR44CB6Z+z5LmQ5Lmf5Y+v5Lul5Zyo556s6Ze05Lyg5Yiw5Zyw55CD5LiK55qE5Lu75L2V5LiA5Liq6KeS6JC944CC5ZCM5pe277yM5YCf5Yqp56eR5oqA5Yib5paw55qE56eN56eN5paw5bel5YW377yM5Lq65Lus5Y+v5Lul5Lul5pu05b+r5o2355qE6YCf5bqm77yM5Yi25L2c57K+5b2p57q35ZGI55qE5Yqo5ryr5ri45oiP44CB5pWw5a2X5b2x6KeG44CB5omL5py65oql57q444CB572R57uc5Ye654mI44CB5pyJ5aOw6K+754mp562J562J77yM5bm255Sx5q2k5Yib6YCg5Ye65LiA5Liq5Liq5YWo5paw55qE5paH5YyW5Lqn5Lia44CCIOi/meauteaWh+Wtl+S4u+imgeivtOaYjuS6hu+8miIsIm8iOlsi5paH5YyW55qE6L+b5q2l5YyF5ZCr56eR5oqA55qE5Y+R5bGV5ZKM5Yib5pawIiwi56eR5oqA5Yib5paw5L2/5paH5YyW5Yib5paw55qE5r2c5Yqb5Y+Y5b6X5peg56m3Iiwi56eR5oqA5Yib5paw5aSn5aSn5o6o6L+b5LqG5paH5YyW5Yib5paw55qE6L+b56iLIiwi56eR5oqA5Yib5paw5Li65paH5YyW5Yib5paw5o+Q5L6b5LqG5bel5YW35ZKM6L295L2TIl0sImEiOjMsInciOiLmlofmrrXku47kuKTmlrnpnaLlsZXlvIDvvJrovb3kvZPotormnaXotorovbvnm4jvvIzkvKDmkq3otormnaXotorov4XmjbfvvJvlgJ/liqnmlrDlt6Xlhbflj4jliJvpgKDlh7rlhajmlrDnmoTmlofljJbkuqfkuJrjgILkuLvml6jmraPmmK/np5HmioDliJvmlrDkuLrmlofljJbliJvmlrDmj5Dkvpvkuoblt6Xlhbflkozovb3kvZPjgIJDIOivtOeahOaYr+acieS6huW3peWFt+S5i+WQjueahOaViOaenO+8jOS4jeaYr+aWh+auteeahOedgOecvOeCue+8m0HjgIFCIOayoeacieaKk+S9j+i/meWxguWvueW6lOOAgu+8iOecn+mimOadpea6kO+8mjIwMTEg5bm0IDQyNCDogZTogIPvvIkifSx7InMiOiLml6nlnKgxOTkw5bm056ys5LiA6L6G55S15Yqo5rG96L2m5bCx5bey57uP5LiK6Lev44CC5bC9566h6L+R5Lqb5bm05LiA5Lqb55+l5ZCN5rG96L2m5Y6C5ZWG5YWI5ZCO5o6o5Ye65LqG5ZCE6Ieq55qE57qv55S15Yqo5qaC5b+16L2m77yM5L2G6L+Z5bm25pyq5ouJ6L+R55S15Yqo5rG96L2m5LiO546w5a6e55Sf5rS75LmL6Ze055qE6Led56a744CC56m25YW25Y6f5Zug77yM55S15Yqo5rG96L2m55qE56CU5Y+R5bm26Z2e5Y+q5piv5bCG5Lyg57uf5Y+R5Yqo5py65pu05o2i5Li655S15Yqo5py66L+Z6Iis566A5Y2V77yM6ICM5piv5LiA5Liq5bqe5aSn55qE56CU56m26K++6aKY77yM5LuF6L2m55So55S15rGg5bCx5a2Y5Zyo55S15rGg5a656YeP44CB5a2Y5YKo6IO95Yqb44CB56iz5a6a5oCn562J6K+45aSa6Zeu6aKY44CC5q2k5aSW77yM55So55S15Yqo5py65Luj5pu/5Lyg57uf5Y+R5Yqo5py65ZCO77yM6L2m6Lqr6K6+6K6h44CB5Lyg57uf57O757uf44CB55S15Zmo57O757uf6YO95Lya5Y+R55Sf6aKg6KaG5oCn55qE5Y+Y5YyW44CC6Kej5Yaz6L+Z5LiA57O75YiX6Zeu6aKY77yM6ZyA6KaB5rG96L2m5Y6C5a625YW35aSH6ZuE5Y6a55qE56CU5Y+R6IO95Yqb44CCIOi/meauteaWh+Wtl+aEj+WcqOivtOaYju+8miIsIm8iOlsi55S15Yqo5rG96L2m56CU5Y+R55qE55O26aKI5piv6JOE55S15rGg55qE6Zeu6aKYIiwi55S15Yqo5rG96L2m5bm/5rOb5bqU55So5LqO5a6e6ZmF55Sf5rS75bCa6ZyA5pe25pelIiwi55S15Yqo5rG96L2m5bey5oiQ5Li65rG96L2m5bel5Lia56CU56m25Y+R5bGV55qE5paw5pa55ZCRIiwi55S15Yqo5rG96L2m55qE56CU5Y+R6L+b56iL5Y+W5Yaz5LqO5Y6C5a6255qE56CU5Y+R5a6e5YqbIl0sImEiOjEsInciOiLpppblj6XlhYjnq4vop4LngrnvvJrnlLXliqjmsb3ovablh7rnjrDomb3ml6nvvIzljbTkuIDnm7TmsqHotbDov5vnjrDlrp7nlJ/mtLvvvJvlkI7pnaLliJfkuL7nlLXmsaDjgIHovabouqvjgIHns7vnu5/nrYnkuIDov57kuLLpmr7popjvvIzpg73mmK/lnKjop6Pph4rkuLrku4DkuYjjgIzlsJrpnIDml7bml6XjgI3jgIJBIOaKiueUteaxoOivtOaIkOWUr+S4gOeTtumiiO+8jOS7peWBj+amguWFqO+8m0Qg5Y+q5piv5pyr5Y+l55qE5bGA6YOo5L+h5oGv44CC77yI55yf6aKY5p2l5rqQ77yaMjAxMSDlubQgNDI0IOiBlOiAg++8iSJ9LHsicyI6IuWOhuWPsuivgeaYjuav",
    "j+S4gOi9rue7j+a1juWNseacuumDveS8tOmaj+edgOS4gOWcuua3seWIu+eahOaKgOacr+mdqeWRve+8jOeEtuWQjumAkOa4kOi1sOWHuuS9juiwt++8jOW5tuW8gOWni+WkjeiLj+OAguS4jeW+l+S4jeaJv+iupO+8jOmHkeiejeWNseacuuiuqeKAnOS4reWbveWItumAoOKAnemBremBh+epuuWJjeWNseacuu+8jOi/memAoOaIkOeahOebtOaOpee7k+aenOaYr+WQhOWcsOWMuumDveWcqOaKk+S6p+S4muWNh+e6p+OAguS9huWQjOaXtuaWsOeahOmXrumimOWHuueOsOS6hu+8jOWcqOKAnOaKk+Wkp+aUvuWwj+KAneeahOaDr+aAp+aAnee7tOS4i++8jOS4jeWwkeS6uuiupOS4uuS6p+S4muWNh+e6p+aYr+Wkp+S8geS4mueahOS6i++8jOS4juS4reWwj+S8geS4muayoeacieWkmuWkp+W5suezu+OAguaYvueEtui/meaYr+S4gOenjeivr+ivu+OAguS6p+S4muWNh+e6p+eahOaguOW/g+WKqOWKm+aYr+enkeaKgOWIm+aWsO+8jOiAjOS4reWwj+S8geS4muaYr+enkeaKgOWIm+aWsOacgOS4uua0u+i3g+eahOWKm+mHj+OAgiDov5nmrrXmloflrZfkuLvopoHor7TmmI7kuobvvJoiLCJvIjpbIuS6p+S4muWNh+e6p+i/h+eoi+S4re+8jOS4reWbveS8geS4mumdouS4tOeahOaWsOmXrumimCIsIuS6p+S4muWNh+e6p+i/h+eoi+S4re+8jOemu+S4jeW8gOS4reWwj+S8geS4mueahOWPguS4jiIsIuaKgOacr+WPmOmdqeaYr+S8geS4muW6pui/h+mHkeiejeWNseacuueahOacgOWlveaJi+autSIsIuS6p+S4muWNh+e6p+aYr+S9v+KAnOS4reWbveWItumAoOKAnea4oei/h+mHkeiejeWNseacuueahOWFs+mUriJdLCJhIjoxLCJ3Ijoi6L2s5oqY6K+N44CM5L2G44CN5LmL5ZCO5piv6YeN54K577ya5pyJ5Lq66K+v5Lul5Li65Lqn5Lia5Y2H57qn5LiO5Lit5bCP5LyB5Lia5peg5YWz77yM5pyr5Y+l57qg5q2j4oCU4oCU5Lit5bCP5LyB5Lia5piv56eR5oqA5Yib5paw5pyA5rS76LeD55qE5Yqb6YeP77yM5Lqn5Lia5Y2H57qn56a75LiN5byA5Lit5bCP5LyB5Lia5Y+C5LiO44CCQSDmsqHngrnlh7rkuK3lsI/kvIHkuJrvvJtD44CBRCDov5jlgZznlZnlnKjlpoLkvZXmuKHov4fljbHmnLrkuIrjgILvvIjnnJ/popjmnaXmupDvvJoyMDExIOW5tCA0MjQg6IGU6ICD77yJIn1dfSx7ImlkIjoiTDMiLCJtb2QiOiLoqIDor63nkIbop6MiLCJ0aXRsZSI6IuivreWPpeaOkuW6j+S4juihlOaOpSIsIm1pbnMiOjQ1LCJyZWFsIjp0cnVlLCJpbnRybyI6WyLor63lj6XmjpLluo/popjnu5nkvaDkupTliLDlha3kuKrmiZPkubHnmoTlj6XlrZDvvIzorqnkvaDmjpLlh7rpgJrpobrnmoTpobrluo/vvJvor63lj6XooZTmjqXpopjmmK/kuIDmrrXor53nmoTlvIDlpLTjgIHkuK3pl7TmiJbnu5PlsL7mjJbkuobkuKrnqbrvvIzpgInmnIDlkIjpgILnmoTlj6XlrZDloavov5vljrvjgILkuKTnsbvpopjogIPnmoTmmK/lkIzkuIDku7bkuovvvJrlj6XlrZDlkozlj6XlrZDkuYvpl7TpnaDku4DkuYjov57mjqXjgIIiLCLlj6XlrZDkuYvpl7TnmoTov57mjqXku7bmnInlm5vnp43vvJrku6Por43vvIjov5njgIHlroPjgIHku5bku6zjgIHov5nnp43vvIzlv4Xpobvog73mib7liLDmjIfku6Plr7nosaHvvInjgIHlhbPogZTor43vvIjlm6DkuLrlkozmiYDku6XjgIHomb3nhLblkozkvYbmmK/opoHmiJDlr7nlh7rnjrDvvInjgIHor53popjvvIjorrLlkIzkuIDku7bkuovnmoTlj6XlrZDmjKjlnKjkuIDotbfvvInjgIHpobrluo/vvIjml7bpl7TlhYjlkI7jgIHnqbrpl7TmlrnkvY3jgIHnlLHmgLvliLDliIbmiJbnlLHliIbliLDmgLvvvInjgIIiLCLpm7bln7rnoYDmnIDlrrnmmJPniq/nmoTplJnmmK/lh63or63mhJ/kuIDlj6XkuIDlj6Xnoazmi7zvvIzmi7zliLDmnIDlkI7lm5vkuKrpgInpobnpg73op4nlvpfpgJrpobrjgILmraPnoa7lgZrms5XmmK/lhYjnlKjov57mjqXku7bmiorog73noa7lrprnmoTlsI/nu4TlkIjmjYbmrbvvvIzlho3mi7/pgInpobnljrvlpZfvvIzlpJrmlbDpopjmjpLkuKTmraXlsLHlj6rliankuIDkuKrpgInpobnjgIIiLCLooZTmjqXpopjlhYjnnIvmqKrnur/nmoTkvY3nva7vvJrmqKrnur/lnKjmrrXpppbvvIzlpJrljYropoHmgLvpooblhajmrrXvvJvlnKjkuK3pl7TvvIzopoHmib/kuIrlkK/kuIvvvJvlnKjmrrXlsL7vvIzlpJrljYrmmK/mgLvnu5PmiJbnu5PorrrjgIIiXSwibWV0aG9kIjpbIuWFiOWumummluWPpe+8muS7i+e7jeiDjOaZr+OAgeW8leWHuuivnemimOOAgeS4i+WumuS5ieeahOWPpeWtkOmAguWQiOW8gOWktO+8m+S7peS7o+ivjeOA",
    "geWFs+iBlOivjeWQjuWNiuaIqu+8iOS9huaYr+OAgeWboOatpOOAgeS6juaYr++8ieW8gOWktOeahOWPpeWtkOS4jeiDveW9k+mmluWPpe+8jOWFiOeUqOi/meS4gOeCueaOkuaOieS4gOaJuemAiemhueOAgiIsIuaJvuaNhue7kee7hOWQiO+8mueci+WIsOS7o+ivjeWwseW+gOWJjeaJvuWug+aMh+S7o+iwge+8jOS4pOWPpeW/hemhu+ebuOmCu++8m+eci+WIsOOAjOi/meenjeOAgei/meS4gOOAjeabtOimgei0tOe0p+WJjeWPpeOAguaKiuehruWumueahOebuOmCu+e7hOWQiOW9k+aIkOS4gOS4quaVtOS9k+OAgiIsIueci+ivnemimOi1sOWQke+8muWQjOS4gOivnemimOeahOWPpeWtkOiBmuWcqOS4gOi1t++8jOivnemimOi9rOaNouWkhOW+gOW+gOaciei/h+a4oeivje+8m+WPmeS6i+aMieaXtumXtOWFiOWQju+8jOaPj+WGmeaMieepuumXtOaWueS9je+8jOiuruiuuuaMieaPkOWHuumXrumimOOAgeWIhuaekOmXrumimOOAgeino+WGs+mXrumimOeahOmhuuW6j+OAgiIsIueUqOmAiemhuemqjOivge+8muaKiuaNhue7kee7hOWQiOS7o+WFpeWbm+S4qumAiemhue+8jOiDveWuuee6s+WFqOmDqOe7hOWQiOeahOmAmuW4uOWPquWJqeS4gOS4qu+8m+acgOWQjumAmuivu+S4gOmBjeWFqOW6j++8jOajgOafpeaMh+S7o+WSjOmAu+i+keaYr+WQpumDvemhuuOAgiIsIuihlOaOpemimOS4ieatpei1sO+8muWFiOWIpOaWreaoque6v+S9jee9rueahOWKn+iDve+8jOWGjeeci+aoque6v+WJjeWQjuWQhOiusuS7gOS5iO+8jOacgOWQjumAieiDveaKiuS4pOi+ueaOpeS4iueahOWPpeWtkO+8jOWhq+WFpeWQjumAmuivu+ehruiupOOAgiJdLCJleCI6eyJzIjoi5L6L6aKY77ya5bCG5LiL5YiX5Y+l5a2Q6YeN5paw5o6S5bqP77ya4pGg56eN5a2Q6ZqP5LmL5pWj5biD5Yiw5Zub6Z2i5YWr5pa5IOKRoeaIkOeGn+eahOiSsuWFrOiLseaSkei1t+S4gOaKiuaKiuWwj+S8niDikaLpo47kuIDlkLnvvIznu5Lmr5vluKbnnYDnp43lrZDpo5jlkJHnqbrkuK0g4pGj5Zyo5paw55qE5Zyf5Zyw5LiK55Sf5qC55Y+R6Iq9IiwibyI6WyLikaHikaLikaDikaMiLCLikaLikaHikaDikaMiLCLikaHikaDikaLikaMiLCLikaDikaHikaLikaMiXSwiYSI6MCwidyI6IuWFiOacieaIkOeGn+eahOiSsuWFrOiLse+8iOKRoe+8ie+8jOmjjuWQuemjmOi1t++8iOKRou+8ie+8jOenjeWtkOaVo+W4g++8iOKRoO+8ie+8jOacgOWQjueUn+agueWPkeiKve+8iOKRo++8ie+8jOaMieS6i+S7tuWPkeeUn+eahOWFiOWQjuaOkuWIl+WNs+WPr+OAgiJ9LCJleDIiOnsicyI6IuS+i+mimOS6jO+8muWwhuS4i+WIl+WPpeWtkOmHjeaWsOaOkuW6j++8muKRoOWug+mdoOeahOS4jeaYr+ibruWKm++8jOiAjOaYr+mVv+S5heeahOWdmuaMgSDikaHkuIDmu7TmsLTokL3lnKjnn7PlpLTkuIrvvIznnIvkvLzmn5TlvLHml6Dlipsg4pGi5pel5aSN5LiA5pel77yM5bm05aSN5LiA5bm077yM5rC05ru05LuO5LiN5YGc5q2HIOKRo+S5heiAjOS5heS5i++8jOWdmuehrOeahOefs+WktOern+iiq+a7tOepvyIsIm8iOlsi4pGh4pGi4pGj4pGgIiwi4pGi4pGh4pGj4pGgIiwi4pGh4pGj4pGi4pGgIiwi4pGg4pGh4pGi4pGjIl0sImEiOjAsInciOiLnrKzkuIDmraXlrprpppblj6XvvJrikaDku6Xku6Por43jgIzlroPjgI3lvIDlpLTvvIzliY3pnaLlv4XpobvlhYjlh7rnjrDlroPmjIfku6PnmoTlr7nosaHvvIzkuI3og73lgZrpppblj6XvvIzmjpLpmaQgRO+8m+KRouaYr+aXtumXtOefreivre+8jOe8uuWwkeS4u+ivreS6pOS7o++8jOS5n+S4jemAguWQiOW8gOevh++8jOaOkumZpCBC44CC56ys5LqM5q2l5om+5o2G57uR77ya4pGh5byV5Ye65rC05ru077yM4pGi57Sn5om/4pGh6K6y5rC05ru05LiN5YGc5q2H77yM4pGj5piv5Z2a5oyB55qE57uT5p6c77yM4pGh4pGi4pGj5p6E5oiQ5a6M5pW06ZO+5p2h44CC56ys5LiJ5q2l5a6a5bC+5Y+l77ya4pGg5piv5a+55YWo5q6155qE5oC757uT77yM44CM5a6D44CN5q2j5aW95Zue5oyH5rC05ru077yM5pS+5Zyo5pyA5ZCO44CC6aG65bqP5Li64pGh4pGi4pGj4pGg77yM6YCJIEHjgIIifSwidHJhcHMiOlsi6YCJ6aG55LmL6Ze05YWI5q+U6L6D6aaW5Y+l77yM6IO95o6S5o6J5LiA5Y2K77yb5YaN5q+U6L6D5beu5byC5pyA5aSn55qE55u46YK757uE5ZCI77yM5Yir6YCQ5Y+l56Gs5ou844CCIiwi5Ye6546w44CM6L+Z56eN44CB6L+Z5LiA44CB5a6D5Lus44CN5YWI5b6A5YmN5om+5a6D5oyH5Luj6LCB77yM5oyH5Luj5a+56LGh5b+F6aG757Sn6LS05Zyo5a6D",
    "5YmN6Z2i44CCIiwi6aaW5Y+l6Zm36Zix77ya5Lul44CM5Lmf44CB5Y+I44CB6L+Y44CN5byA5aS055qE5Y+l5a2Q5YmN6Z2i5b+F5pyJ5ZCM57G75YaF5a6577yM5LiN6IO95YGa6aaW5Y+l77yb5Lul5pe25Luj6IOM5pmv44CB5bm05Lu95byA5aS055qE5Y+l5a2Q5b6A5b6A5piv6aaW5Y+l5YCZ6YCJ44CCIl0sInN1bSI6IuaOkuW6j+ihlOaOpeS4jeaLvOivreaEn+aLvOi/nuaOpeS7tu+8muWFiOWumummluWPpe+8jOWGjeaNhue7keS7o+ivjeWSjOWFs+iBlOivje+8jOacgOWQjuaLv+e7hOWQiOWll+mAiemhueOAgemAmuivu+mqjOivgeOAguihlOaOpemimOWFiOeci+aoque6v+S9jee9ruWumuWKn+iDve+8jOWGjemAieiDveaOpemAmuS4iuS4i+eahOWPpeWtkOOAgiIsInF1aXoiOlt7InMiOiLikaDml6Dorrrku47kuovku4DkuYjogYzkuJrvvIzlpITkuo7ku4DkuYjlspfkvY0g4pGh5oCd57u06IO95Yqb5Zyo5Lq655qE5oiQ5Yqf6L+H56iL5Lit6LW3552A5Li+6Laz6L276YeN55qE5L2c55SoIOKRouiRl+WQjeenkeWtpuWutumcjemHkeivtOi/h++8muacieS4gOS4quiBquaYjueahOWkp+iEke+8jOS9oOS8muavlOWIq+S6uuabtOaOpei/keaIkOWKnyDikaPmsqHmnInmgJ3nu7TmtLvliqjnmoTlj4LkuI7vvIzkurrnsbvnmoTku7vkvZXlj5HmmI7liJvpgKDpg73mmK/moLnmnKzkuI3lj6/og73lrozmiJDnmoQg4pGk6YO95piv5b+r6YCf6LWw5ZCR5oiQ5Yqf55qE5pyJ5Yip6LWE5pysIOKRpeaLpeaciei+g+mrmOeahOaZuuWVhuOAgea0u+i3g+eahOaAnee7tCDkuIrov7Dlj6XlrZDmjInor63luo/mjpLliJfnu4TlkIjvvIzmnIDov57otK/nmoTkuIDpobnmmK/vvJoiLCJvIjpbIuKRoeKRoOKRpeKRpOKRo+KRoiIsIuKRoeKRpeKRoOKRpOKRouKRoyIsIuKRouKRoeKRo+KRoOKRpeKRpCIsIuKRouKRo+KRpeKRoOKRpOKRoSJdLCJhIjoyLCJ3Ijoi4pGi5byV55So6ZyN6YeR55qE6K+d77yM6YCC5ZCI5YGa6aaW5Y+l77yb4pGh4pGj6YO957Sn5omj44CM5oCd57u044CN6K+d6aKY77yM5bqU5b2T55u46YK777yb4pGg4pGl4pGk5p6E5oiQ5a6M5pW06ZO+5p2h77ya5peg6K665LuA5LmI6IGM5Lia5bKX5L2N77yM5oul5pyJ6L6D6auY55qE5pm65ZWG44CB5rS76LeD55qE5oCd57u077yM6YO95piv5b+r6YCf6LWw5ZCR5oiQ5Yqf55qE5pyJ5Yip6LWE5pys44CC6aG65bqP4pGi4pGh4pGj4pGg4pGl4pGk5pyA6L+e6LSv44CC77yI55yf6aKY5p2l5rqQ77yaMjAxMSDlubQgNDI0IOiBlOiAg++8iSJ9LHsicyI6IuKRoOavj+W5tOa4heaYjuiKguacn+mXtO+8jOaWsOiMtuWIneWHuu+8jOacgOmAguWQiOWPguaWlyDikaHmlpfojLbvvIzljbPmr5TotZvojLbnmoTkvJjliqPvvIzlj4jlkI3mlpfojJfjgIHojJfmiJjvvIzlp4vkuo7llJDvvIznm5vkuo7lrovvvIzmmK/lj6Tku6PmnInpkrHmnInpl7LkurrnmoTpm4Xnjqkg4pGi5paX6Iy255qE5Zy65omA77yM5aSa6YCJ5Zyo5pyJ6KeE5qih55qE6Iy25Y+25bqX77yM5YmN5ZCO5LqM6L+b77yM5YmN5pyf5omp5aSn5Li65bqX6Z2i77yM5ZCO5aSp54ut5bCP77yM5YW85pyJ5Y6o5oi/5L6/5LqO54Wu6Iy2IOKRo+WcqOWPpOS7o++8jOaWl+iMtuWPr+iwk+mjjumdoeS4gOaXtu+8jOWmguWQjOilv+ePreeJmeaWl+eJm+S4gOiIrOaDueS6uuect+eIse+8jOS9huS4jeWQjOeahOaYr++8jOaWl+iMtuimgeaWh+mbheeahOWkmu+8jOWFtuaWh+WMluWGhea2teS5n+WNgei2s+S4sOWvjCDikaTmnInkupvkurrlrrbvvIzmnInmr5TovoPpm4XmtIHnmoTlhoXlrqTmiJboirHmnKjmibbnlo/nmoTluq3pmaLvvIzmiJbkuLTmsLTvvIzmiJbmuIXlub3vvIzpg73mmK/mlpfojLbnmoTlpb3lnLrmiYAg4pGl5a6L5Luj5piv5LiA5Liq5p6B6K6y56m26Iy26YGT55qE5pe25Luj77yM5a6L5b695a6X44CB6LW15L225pKw44CK5aSn6KeC6Iy26K6644CL77yM6JSh6KWE5pKw44CK6Iy25b2V44CL77yM6buE5YSS5pKw44CK5ZOB6Iy26KaB5b2V44CL77yM5Y+v6KeB5a6L5Luj5paX6Iy25LmL6aOO5p6B55ubIOS4iui/sOWPpeWtkOaMieivreW6j+aOkuWIl+e7hOWQiO+8jOacgOi/nui0r+eahOS4gOmhueaYr++8miIsIm8iOlsi4pGl4pGi4pGk4pGh4pGg4pGjIiwi4pGj4pGh4pGl4pGg4pGi4pGkIiwi4pGh4pGg4pGi4pGk4pGj4pGlIiwi4pGg4pGh4pGl4pGi4pGk4pGjIl0sImEiOjEsInciOiLikaPlhYjmgLvor7TmlpfojLblnKjlj6Tku6Ppo47pnaHkuIDml7bvvIzlvJXlh7ror53popjvvJvikaHntKfmjqXn",
    "nYDop6Pph4rmlpfojLbmmK/ku4DkuYjvvJvikaXorrLlrovku6PmlpfojLbkuYvnm5vvvJvikaDmuIXmmI7ml7boioLmnIDpgILlkIjmlpfojLbvvJvikaLikaTorrLmlpfojLbnmoTlnLrmiYDjgILlhYjmgLvor7TjgIHlho3ph4rkuYnjgIHlkI7lsZXlvIDvvIzmmK/or7TmmI7mlofnmoTluLjop4Tpobrluo/jgILvvIjnnJ/popjmnaXmupDvvJoyMDExIOW5tCA0MjQg6IGU6ICD77yJIn0seyJzIjoi4pGg5LiK5rW35rW357qz55m+5bed44CB5YW85a655bm26JOE55qE54m55b6B5Lmf5byA5aeL5Yid6Zyy56uv5YCqIOKRoeWOhuWPsuS4iueahOS4iua1t++8jOWkhOS6juS8oOe7n+axn+WNl+aWh+WMlueahOi+uee8mOWcsOS9jSDikaLmnaXoh6rlkITlnLDnmoTllYbluK7vvIzlpoLmtZnmsZ/nmoTlroHms6LluK7jgIHnu43lhbTluK7vvIzmuZbljZfnmoTmtJ7luq3llYbluK7vvIzlub/kuJzmva7lt57luK7vvIznpo/lu7rms4nmvLPluK7nrYnmtLvot4PlnKjkuIrmtbcg4pGj5LuO57uP5rWO5Zyw55CG6KeS5bqm6ICM6KiA77yM5LiK5rW36Led56a757Sg56ew4oCc6bG857Gz5LmL5Lmh4oCd55qE6IuP5p2t5bCa5pyJ55u45b2T6Led56a777yM5Zyo5Lul5Yac6ICV5paH5piO5Li65Li75L2T55qE5Lyg57uf56S+5Lya5Lit6Ieq54S25LiN5Y2g56qB5Ye65L2N572uIOKRpOWcqOi/meagt+eahOWOhuWPsuadoeS7tuS4i++8jOS9nOS4uuaUv+ayu+OAgee7j+a1juOAgeaWh+WMluS4iemHjei+uemZsueahOS4iua1t++8jOWwmuaXoOazleWcqOS7peiLj+adreS4uuS7o+ihqOeahOaxn+WNl+S4u+a1geaWh+WMluaWuemdouacieS7gOS5iOW7uuagkSDikaXomb3nhLblnKjmlofljJbkuIrlpITkuo7ovrnnvJjlnLDkvY3vvIzkvYbnlLHkuo7kvJjotornmoTlnLDnkIbmnaHku7bvvIzkuIrmtbflnKjmmI7muIXml7bmnJ/lt7Lnu4/miJDkuLrmsZ/ljZfph43opoHnmoTllYbkuJrluILplYfkuYvkuIAg5bCG5Lul5LiKNuS4quWPpeWtkOmHjeaWsOaOkuWIl++8jOivreW6j+ato+ehrueahOaYr++8miIsIm8iOlsi4pGj4pGh4pGk4pGl4pGg4pGiIiwi4pGg4pGk4pGj4pGi4pGh4pGlIiwi4pGl4pGi4pGh4pGj4pGk4pGgIiwi4pGh4pGj4pGk4pGl4pGi4pGgIl0sImEiOjMsInciOiLikaHjgIzljoblj7LkuIrnmoTkuIrmtbflpITkuo7ovrnnvJjlnLDkvY3jgI3mmK/mgLvotbfvvJvikaPku47nu4/mtY7lnLDnkIbkuIrop6Pph4rkuLrkvZXovrnnvJjvvJvikaTmib/mjqXov5nnp43ljoblj7LmnaHku7bvvJvikaXnlKjjgIzomb3nhLbjgI3ovazmipjvvIzorrLkuIrmtbflt7LmiJDph43opoHllYbkuJrluILplYfvvJvikaLlkITot6/llYbluK7mtLvot4PmmK/llYbkuJrnuYHojaPnmoTkvovor4HvvJvikaDmtbfnurPnmb7lt53nmoTnibnlvoHliJ3pnLLnq6/lgKrmlLblsL7jgILikaDkuK3mnInjgIzkuZ/jgI3vvIzkuI3og73lgZrpppblj6XjgILvvIjnnJ/popjmnaXmupDvvJoyMDEzIOW5tCA0MTMg6IGU6ICD77yJIn0seyJzIjoi4pGg56ys5LiA5pys6Ziy5rC05bmz6KOF5Lmm6L+Y5bCG5oul5pyJ5by65aSn55qE6Ziy5Lyq5Yqf6IO9IOKRoea+s+Wkp+WIqeS6mueahOmTtuihjOeOsOWcqOW3sue7j+S9v+eUqOivpemhueaKgOacr+adpeW7tumVv+e6uOW4geeahOS9v+eUqOWvv+WRve+8jOWQjOaXtuWHj+WwkeS8qumAoOeahOmjjumZqSDikaLoi7Hlm73lh7rniYjllYbku4rml6XpgI/pnLLvvIzkuJbnlYzkuIrnrKzkuIDmnKzpmLLmsLTlubPoo4XkuabmnInmnJvmmI7lubTlpI/lpKnkuIrmnrbplIDllK4g4pGj5Lmm55qE5aSW6Z2i6L+Y5pyJ5LiA5bGC6Ziy5pKV5q+B55qE5Z2a6Z+n55qE6IGa5ZCI54mp5raC5bGC77yM5pW05pys5Lmm55qE5p625LiK5a+/5ZG95Y+v5Lul55Sx5q2k5aKe5Yqg5Lik5YCNIOKRpOaNruS6huino++8jOmYsuawtOW5s+ijheS5puWwhumHh+eUqOWFiOi/m+eahOmYsuawtOaKgOacr++8jOWklumdouWMheijuemAj+aYjueahOicoeWwge+8jOi/meagt+WNs+S+v+S5pua9rua5v+S6hu+8jOWtl+i/ueS5n+S4jeS8muaooeeziu+8jOS5pumhteS5n+S4jeS8muaNn+avgSDikaXov5nlsIbmmK/mraTmioDmnK/pppbmrKHlupTnlKjkuo7mma7pgJrlubPoo4XkuabvvIznm67liY3lj6rmnInkuJPkuJrnmoTmvZzmsLTnlKjkuablj6/ku6XlgZrliLDlrozlhajpmLLmsLQg5bCG5Lul5LiKNuS4quWPpeWtkOmHjeaWsOaOkuW6j++8jOivreW6j+ato+ehrueahOaYr++8miIsIm8iOlsi4pGi4pGk4pGj4pGl4pGg4pGhIiwi",
    "4pGi4pGg4pGh4pGk4pGj4pGlIiwi4pGk4pGg4pGh4pGj4pGl4pGiIiwi4pGk4pGj4pGl4pGh4pGg4pGiIl0sImEiOjAsInciOiLikaLmmK/mlrDpl7vnlLHlpLTvvIjlh7rniYjllYbpgI/pnLLmlrDkuabmnInmnJvkuIrmnrbvvInvvIzlgZrpppblj6XvvJvikaTku4vnu43pmLLmsLTljp/nkIbvvJvikaPlho3orrLpmLLmkpXmtoLlsYLkuI7lr7/lkb3vvJvikaXkuqTku6PmraTmioDmnK/mraTliY3lj6rnlKjkuo7mvZzmsLTkuabvvJvikaDooaXlhYXpmLLkvKrov5nkuIDpmYTliqDlip/og73vvJvikaHmvrPmtLLnurjluIHlt7LlnKjnlKjmraTmioDmnK/mlLblsL7jgILikaTnmoTjgIzmja7kuobop6PjgI3mmK/lsZXlvIDor7TmmI7vvIzkuI3og73lvIDnr4fjgILvvIjnnJ/popjmnaXmupDvvJoyMDEzIOW5tCA0MTMg6IGU6ICD77yJIn0seyJzIjoi4pGgMTjkuJbnuqrvvIzojLbpgJDmuJDmiJDkuLrlhajmsJHppa7lk4HvvIzkvKbmlablt6XkurrlpKfnuqboirHotLnlrrbluq3mgLvmlLblhaXnmoQ1Jeadpei0reS5sOiMtuWPtiDikaHliLAxODAw5bm077yM5YWs5Y+45q+P5bm05Zyo6Iy25LiK5oqV6LWENDAw5LiH6Iux6ZWRIOKRouS4reiLseaXqeacn+i0uOaYk+WfuuacrOS4iuaYr+WlouS+iOWTgeS4juS4reiNieiNryDikaPkuJzljbDluqblhazlj7jkuI3lho3ov5vlj6PpgqPkupvlj6rmnInlr4zkurrmiY3mtojotLnlvpfotbfnmoTkuK3lm73llYblk4HvvIzovazogIzplIDllK7ov5nnp43kurrkurrpg73otJ/mi4XlvpfotbfnmoTllYblk4Eg4pGk5LiO5Lit5Zu955qE6LS45piT5oiQ5Li66Iux5Zu95pS/5bqc55qE5Li76KaB56iO5pS25p2l5rqQ77yM5LuW5Lus5ZCR6L+b5Y+j55qE6Iy25b6B5pS2MTAwJeeahOi0p+eojiDikaXojLbkvr/mmK/lkI7ogIXkuYvkuIDvvIzlroPmiZPliqjkuoboi7Hlm73kurrnmoTlkbPop4kg5bCG5Lul5LiKNuS4quWPpeWtkOmHjeaWsOaOkuWIl++8jOivreW6j+ato+ehrueahOaYr++8miIsIm8iOlsi4pGg4pGj4pGi4pGl4pGk4pGhIiwi4pGg4pGi4pGl4pGh4pGj4pGkIiwi4pGi4pGl4pGg4pGj4pGh4pGkIiwi4pGi4pGl4pGk4pGg4pGh4pGjIl0sImEiOjIsInciOiLikaLkuK3oi7Hml6nmnJ/otLjmmJPmmK/lpaLkvojlk4HkuI7kuK3ojYnoja/vvIzmgLvotbfvvJvikaXojLbkvr/mmK/lkI7ogIXkuYvkuIDvvIzmiZPliqjkuoboi7Hlm73kurrnmoTlkbPop4nvvJvikaDojLbpgJDmuJDmiJDkuLrlhajmsJHppa7lk4HvvJvikaPkuJzljbDluqblhazlj7jovazogIzplIDllK7ov5nnp43kurrkurrotJ/mi4XlvpfotbfnmoTllYblk4HvvJvikaHlhazlj7jmr4/lubTlnKjojLbkuIrmipXotYQgNDAwIOS4h+iLsemVke+8m+KRpOWQkeiMtuW+geeojuaIkOS4uuaUv+W6nOS4u+imgeeojuaUtuadpea6kOOAguaMieaXtumXtOWSjOmAu+i+keaOqOi/m++8jOmAiSBD44CC77yI55yf6aKY5p2l5rqQ77yaMjAxNCDlubQgNDEyIOiBlOiAg++8iSJ9XX0seyJpZCI6Ikw0IiwibW9kIjoi5Yik5pat5o6o55CGIiwidGl0bGUiOiLlm77lvaLmjqjnkIYgwrcg5p6E5oiQ44CB5pWw6YeP44CB5L2N572u5LiO5qC35byPIiwibWlucyI6NTAsInJlYWwiOmZhbHNlLCJpbnRybyI6WyLlm77lvaLmjqjnkIbnu5nkvaDkuIDnu4Tlm77lvaLvvIjmiJbkuIDkuKrlm77lvaLphY3lm5vkuKrpgInpobnvvInvvIzorqnkvaDmib7lh7rlroPku6zlhbHlkIznmoTop4TlvovvvIzmiJbmjInop4TlvovpgInlh7rkuIvkuIDkuKrjgILlroPkuI3ogIPnvo7mnK/vvIzogIPnmoTmmK/op4Llr5/nmoTmnaHnkIbmgKfvvJrlkIzmoLfnmoTlm77lvaLvvIzmnInkurrnnIvkupTliIbpkp/msqHlpLTnu6rvvIzmnInkurrljYHnp5Lpkp/mipPkvY/op4TlvovvvIzlt67liKvlnKjnnIvnmoTpobrluo/jgIIiLCLlhYjorqTor4blm5vkuKrmnIDln7rmnKznmoTmpoLlv7XjgILlsIHpl63ljLrln5/vvJrooqvnur/mnaHlm7TotbfmnaXnmoTnqbrnmb3lnZfvvIzkuIDkuKrlnIbmmK8gMSDkuKrvvIzjgIzml6XjgI3lrZfmmK8gMiDkuKrjgILnrJTnlLvmlbDvvJrkuIDnrJTnlLvmiJDnmoTlm77vvIzmjIfnrJTlsJbkuI3nprvlvIDnurjjgIHnur/mnaHkuI3ph43lpI3lsLHog73nlLvlrozjgILlr7nnp7DvvJrovbTlr7nnp7DmmK/msr/kuIDmnaHnur/lr7nmipjog73ph43lkIjvvIzkuK3lv4Plr7nnp7DmmK/nu5XkuK3lv4Pml4vovawgMTgwIOW6puiDvemHjeWQiOOAguabsuebtO+8muWbvuW9oueUseabsue6v+OAgeebtOe6v+i/mOaY",
    "r+S4pOiAhea3t+WQiOaehOaIkOOAgiIsIuinhOW+i+eahOaOkuafpemhuuW6j+S5n+acieiusueptu+8muS4gOe7hOWbvuW9ouWFiOeci+Wug+S7rOmVv+W+l+WDj+S4jeWDj+KAlOKAlOWDj++8jOWPr+iDveaYr+WQjOS4gOWFg+e0oOWcqOWKqO+8iOS9jee9ruexu++8ie+8m+S4jeWDj++8jOWwseaVsOaVsOmHj++8iOeslOeUu+OAgeWwgemXreWMuuWfn+OAgeS6pOeCue+8ie+8m+WGjeS4jeWDj++8jOeci+aehOaIkO+8iOabsuebtOOAgeWvueensOOAgeW8gOmXre+8ieOAguaMiei/meS4qumhuuW6j+aOkuafpe+8jOS4jeWuueaYk+a8j+OAgiIsIui/meS4gOivvueahOWbvuW9ouaYr+aMieecn+mimOmimOWei+eUu+eahOeugOWMluWbvu+8jOebrueahOaYr+aKiuaVsOazlee7g+eGn++8m+ecn+ato+eahOiAg+ivleWbvuW9ouabtOWkjeadgu+8jOS9huaVsOazleWujOWFqOS4gOagt+OAgiJdLCJtZXRob2QiOlsi56ys5LiA55y855yL5p6E5oiQ77ya5YWI5YiG5puy55u077yI5YWo5puy44CB5YWo55u044CB5puy55u05re35ZCI77yJ77yM5YaN5YiG5byA6Zet77yI5YWo5bCB6Zet44CB5Y2K5byA44CB5YWo5byA5pS+77yJ77yM5YaN55yL5a+556ew77yI6L205a+556ew44CB5Lit5b+D5a+556ew44CB6YO95pyJ44CB6YO95rKh5pyJ77yJ77yM5LiJ5qC36YeM5bi45pyJ5LiA5qC35bCx5piv6KeE5b6L44CCIiwi56ys5LqM5q2l5pWw5pWw6YeP77ya5bCB6Zet5Yy65Z+f5pWw44CB57q/5p2h5pWw44CB5Lqk54K55pWw44CB56uv54K55pWw44CB56yU55S75pWw77yM5oyJ5Zu+5b2i6aG65bqP5pWw5oiQ5LiA5YiX77yM55yL5piv55u4562J44CB6YCS5aKe44CB6YCS5YeP6L+Y5piv5ZGo5pyf5b6q546v44CCIiwi5pWw56yU55S75YWI5pWw5aWH54K577ya5LuO5LiA5Liq54K55Ye65Y+R55qE57q/5p2h5pWw5piv5aWH5pWw77yM6L+Z5Liq54K55bCx5piv5aWH54K544CC5aWH54K55pivIDAg5Liq5oiWIDIg5Liq55qE5Zu+6IO95LiA56yU55S777yMNCDkuKrlpYfngrnopoHkuKTnrJTvvIzku6XmraTnsbvmjqjjgIIiLCLkvY3nva7nsbvnm6/kvY/lsI/lhYPntKDvvJrmiormnIDmmL7nnLznmoTlsI/lm77lvaLljZXni6zmi47lh7rmnaXvvIznnIvlroPmr4/kuIDmraXlvoDlk6rotbDvvIjlubPnp7vvvInjgIHotbDlh6DmoLzjgIHovazlh6DluqbvvIjml4vovazvvInjgIHmnInmsqHmnInnv7vpnaLvvIjnv7vovazvvInvvIzlho3pqozor4Hlhbbku5blhYPntKDmmK/lkKbmnI3ku47lkIzkuIDop4TlvovjgIIiLCLlh6DkuKrop4Tlvovpg73lg4/ml7bvvIzlhYjpqozor4HmnIDkuKXmoLznmoTpgqPkuKrvvJrog73lkIzml7bop6Pph4rlhajpg6jlm77lvaLnmoTmiY3mmK/nnJ/op4TlvovvvIzlj6rop6Pph4rliY3kuInkuKrnmoTkuIDlrprmmK/lt6flkIjjgIIiXSwiZXgiOnsicyI6IuS+i+mimO+8muS4i+WIl+WbvuW9ouS4re+8jOWwgemXreWMuuWfn+aVsOmHj+S4uiAyIOeahOaYr+WTquS4qu+8n++8iEEg5LiA5Liq5ZyG77ybQiDkuIDkuKrkuInop5LlvaLvvJtDIOS4gOS4quato+aWueW9oumHjOeUu+S4gOadoeWvueinkue6v++8m0Qg5LiA5Liq44CM55Sw44CN5a2X5qC877yJIiwibyI6WyLlnIYiLCLkuInop5LlvaIiLCLluKblr7nop5Lnur/nmoTmraPmlrnlvaIiLCLnlLDlrZfmoLwiXSwiYSI6MiwidyI6IuaVsOWwgemXreWMuuWfn+WwseaYr+aVsOiiq+e6v+adoeWbtOi1t+adpeeahOOAjOagvOWtkOOAje+8muWchuWSjOS4ieinkuW9ouWQhCAxIOS4qu+8m+Wvueinkue6v+aKiuato+aWueW9oumalOaIkCAyIOS4quS4ieinkuW9ouWMuuWfn++8m+eUsOWtl+agvOaciSA0IOS4quWwj+aWueagvO+8jOaYryA0IOS4quOAguaJgOS7peetlOahiOaYr+W4puWvueinkue6v+eahOato+aWueW9ouOAguiusOS9j++8muWGhemDqOiiq+e6v+adoemalOWHuueahOavj+S4gOWdl+mDveWNleeLrOeul+S4gOWdl+OAgiJ9LCJleDIiOnsicyI6IuS+i+mimOS6jO+8muS4i+WIl+WbvuW9ouS4re+8jOWlh+eCueS4quaVsOaBsOWlveS4uiAyIOeahOaYr+WTquS4qu+8n++8iOWlh+eCueaMh+S7jui/meS4queCueWHuuWPkeeahOe6v+adoeaVsOaYr+Wlh+aVsOeahOeCue+8iSIsIm8iOlsi5LiJ6KeS5b2iIiwi44CM5pel44CN5a2X5b2iIiwi44CM55Sw44CN5a2X5b2iIiwi5LqU6KeS5pifIl0sImEiOjEsInciOiLpgJDkuKrmn6XlpYfngrnvvJrkuInop5LlvaLnmoTkuInkuKrpobbngrnlkITov54gMiDmnaHovrnvvIzpg73mmK/lgbbngrnvvIzl",
    "pYfngrkgMCDkuKrvvJvkupTop5LmmJ/nmoTkupTkuKrpobbngrnlkITov54gMiDmnaHnur/vvIzkuZ/mmK8gMCDkuKrlpYfngrnvvJvjgIznlLDjgI3lrZfkuK3pl7TmqKrnq5bkuKTmnaHnur/kuI7ovrnmoYbkuqTlh7ogNCDkuKrkuInnur/kuqTngrnvvIzlpYfngrkgNCDkuKrvvJvjgIzml6XjgI3lrZflj6rmnInkuK3pl7TmqKrnur/kuI7lt6blj7PovrnmoYbnmoQgMiDkuKrkuqTngrnlkITov54gMyDmnaHnur/vvIzlpYfngrnmgbDlpb0gMiDkuKrvvIzpgIkgQuOAgumhuuW4puiusOS9j+WIpOaNru+8muWlh+eCuSAwIOS4quaIliAyIOS4queahOWbvuiDveS4gOeslOeUu++8jOaJgOS7peS4ieinkuW9ouOAgeS6lOinkuaYn+OAgeaXpeWtl+mDveiDveS4gOeslOeUu++8jOeUsOWtl+imgeS4pOeslOOAgiJ9LCJ0cmFwcyI6WyLmlbDlsIHpl63ljLrln5/ml7bvvIznm7jkuqTlm77lvaLnmoTph43lj6Dpg6jliIbljZXni6znrpfkuIDlnZfvvJvmlbDnrJTnlLvlhYjmlbDlpYfngrnvvJrlpYfngrkgMCDkuKrmiJYgMiDkuKrmiY3og73kuIDnrJTnlLvjgIIiLCLkvY3nva7op4TlvovpopjlhYjnm6/kvY/mnIDmmL7nnLznmoTpgqPkuKrlsI/lhYPntKDotbDkuIDpgY3vvIzlho3pqozor4Hlhbbku5blhYPntKDmmK/lkKbmnI3ku47lkIzkuIDop4TlvovjgIIiLCLlr7nnp7DpopjlhYjliIbmuIXpl67nmoTmmK/ovbTlr7nnp7Dov5jmmK/kuK3lv4Plr7nnp7DvvJrlubPooYzlm5vovrnlvaLlj6rmnInkuK3lv4Plr7nnp7DjgIHnrYnohbDmoq/lvaLlj6rmnInovbTlr7nnp7DvvIzov5nkuKTkuKrmmK/mnIDluLjooqvmt7fmt4bnmoTkuIDlr7njgIIiXSwic3VtIjoi5Zu+5b2i5o6o55CG5oyJ5Zu65a6a6aG65bqP5o6S5p+l77ya5YWI55yL5p6E5oiQ77yI5puy55u044CB5byA6Zet44CB5a+556ew77yJ77yM5YaN5pWw5pWw6YeP77yI5bCB6Zet5Yy65Z+f44CB56yU55S744CB5Lqk54K577yJ77yM5pyA5ZCO55yL5L2N572u5Y+Y5YyW44CC5pWw56yU55S75YWI5pWw5aWH54K577yM6L+Z5piv5pyA55yB5pe255qE5YWl5Y+j44CCIiwicXVpeiI6W3sicyI6IuS4i+WIl+Wbm+S4quWbvuW9ouS4re+8jOWwgemXreWMuuWfn+aVsOmHj+S4juWFtuS7luS4iemhueS4jeWQjOeahOaYr++8miIsImYiOlsiPHN2ZyB2aWV3Qm94PVwiMCAwIDEwMCAxMDBcIj48cG9seWdvbiBwb2ludHM9XCI1MCwxNiA4Niw4NCAxNCw4NFwiIGZpbGw9XCJub25lXCIgc3Ryb2tlPVwiY3VycmVudENvbG9yXCIgc3Ryb2tlLXdpZHRoPVwiM1wiLz48L3N2Zz4iLCI8c3ZnIHZpZXdCb3g9XCIwIDAgMTAwIDEwMFwiPjxjaXJjbGUgY3g9XCI1MFwiIGN5PVwiNTBcIiByPVwiMzRcIiBmaWxsPVwibm9uZVwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PC9zdmc+IiwiPHN2ZyB2aWV3Qm94PVwiMCAwIDEwMCAxMDBcIj48cmVjdCB4PVwiMThcIiB5PVwiMThcIiB3aWR0aD1cIjY0XCIgaGVpZ2h0PVwiNjRcIiBmaWxsPVwibm9uZVwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PC9zdmc+IiwiPHN2ZyB2aWV3Qm94PVwiMCAwIDEwMCAxMDBcIj48cmVjdCB4PVwiMThcIiB5PVwiMThcIiB3aWR0aD1cIjY0XCIgaGVpZ2h0PVwiNjRcIiBmaWxsPVwibm9uZVwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PGxpbmUgeDE9XCIxOFwiIHkxPVwiNTBcIiB4Mj1cIjgyXCIgeTI9XCI1MFwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PC9zdmc+Il0sIm8iOlsiQSDkuInop5LlvaIiLCJCIOWchuW9oiIsIkMg5q2j5pa55b2iIiwiRCDluKbmqKrnur/nmoTmraPmlrnlvaLvvIjml6XlrZflvaLvvIkiXSwiYSI6MywidyI6IuS4ieinkuW9ouOAgeWchuW9ouOAgeato+aWueW9oumDveWPquaciSAxIOS4quWwgemXreWMuuWfn++8m+aXpeWtl+W9ouiiq+S4remXtOaoque6v+WIhuaIkOS4iuS4i+S4pOWdl++8jOaciSAyIOS4quWwgemXreWMuuWfn++8jOS4juWFtuS7luS4iemhueS4jeWQjOOAgiJ9LHsicyI6IuS4i+WIl+Wbm+S4quWbvuW9ouS4re+8jOWPr+S7peS4gOeslOeUu+aIkOeahOaYr++8miIsImYiOlsiPHN2ZyB2aWV3Qm94PVwiMCAwIDEwMCAxMDBcIj48cmVjdCB4PVwiMThcIiB5PVwiMThcIiB3aWR0aD1cIjY0XCIgaGVpZ2h0PVwiNjRcIiBmaWxsPVwibm9uZVwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PGxpbmUg",
    "eDE9XCI1MFwiIHkxPVwiMThcIiB4Mj1cIjUwXCIgeTI9XCI4MlwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PGxpbmUgeDE9XCIxOFwiIHkxPVwiNTBcIiB4Mj1cIjgyXCIgeTI9XCI1MFwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PC9zdmc+IiwiPHN2ZyB2aWV3Qm94PVwiMCAwIDEwMCAxMDBcIj48cG9seWdvbiBwb2ludHM9XCI1MCwxMiA1OC44LDM3LjkgODYuMSwzOC4zIDY0LjMsNTQuNiA3Mi4zLDgwLjcgNTAsNjUgMjcuNyw4MC43IDM1LjcsNTQuNiAxMy45LDM4LjMgNDEuMiwzNy45XCIgZmlsbD1cIm5vbmVcIiBzdHJva2U9XCJjdXJyZW50Q29sb3JcIiBzdHJva2Utd2lkdGg9XCIzXCIvPjwvc3ZnPiIsIjxzdmcgdmlld0JveD1cIjAgMCAxMDAgMTAwXCI+PGxpbmUgeDE9XCIzNVwiIHkxPVwiMTZcIiB4Mj1cIjM1XCIgeTI9XCI4NFwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PGxpbmUgeDE9XCI2NVwiIHkxPVwiMTZcIiB4Mj1cIjY1XCIgeTI9XCI4NFwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PGxpbmUgeDE9XCIxNlwiIHkxPVwiMzVcIiB4Mj1cIjg0XCIgeTI9XCIzNVwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PGxpbmUgeDE9XCIxNlwiIHkxPVwiNjVcIiB4Mj1cIjg0XCIgeTI9XCI2NVwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PC9zdmc+IiwiPHN2ZyB2aWV3Qm94PVwiMCAwIDEwMCAxMDBcIj48cmVjdCB4PVwiMjZcIiB5PVwiMTRcIiB3aWR0aD1cIjQ4XCIgaGVpZ2h0PVwiNzJcIiBmaWxsPVwibm9uZVwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PGxpbmUgeDE9XCIyNlwiIHkxPVwiMzhcIiB4Mj1cIjc0XCIgeTI9XCIzOFwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PGxpbmUgeDE9XCIyNlwiIHkxPVwiNjJcIiB4Mj1cIjc0XCIgeTI9XCI2MlwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PC9zdmc+Il0sIm8iOlsiQSDnlLDlrZfmoLwiLCJCIOS6lOinkuaYnyIsIkMg5LqV5a2X5qC8IiwiRCDnm67lrZfmoLwiXSwiYSI6MSwidyI6IuS4gOeslOeUu+eci+Wlh+eCueS4quaVsO+8mjAg5Liq5oiWIDIg5Liq5aWH54K55Y+v5LiA56yU55S744CC5LqU6KeS5pif5rKh5pyJ5aWH54K577yM5Y+v5Lul5LiA56yU55S777yb55Sw5a2X5qC85ZKM55uu5a2X5qC85ZCE5pyJIDQg5Liq5aWH54K577yM6ZyA6KaB5Lik56yU77yb5LqV5a2X5qC856uv54K55pu05aSa77yM5pu05LiN5Y+v6IO944CCIn0seyJzIjoi5LiL5YiX5Zu+5b2i5Lit77yM5pei5piv6L205a+556ew5Zu+5b2i5Y+I5piv5Lit5b+D5a+556ew5Zu+5b2i55qE5piv77yaIiwiZiI6WyI8c3ZnIHZpZXdCb3g9XCIwIDAgMTAwIDEwMFwiPjxwb2x5Z29uIHBvaW50cz1cIjUwLDE0IDg4LDg0IDEyLDg0XCIgZmlsbD1cIm5vbmVcIiBzdHJva2U9XCJjdXJyZW50Q29sb3JcIiBzdHJva2Utd2lkdGg9XCIzXCIvPjwvc3ZnPiIsIjxzdmcgdmlld0JveD1cIjAgMCAxMDAgMTAwXCI+PGNpcmNsZSBjeD1cIjUwXCIgY3k9XCI1MFwiIHI9XCIzNFwiIGZpbGw9XCJub25lXCIgc3Ryb2tlPVwiY3VycmVudENvbG9yXCIgc3Ryb2tlLXdpZHRoPVwiM1wiLz48L3N2Zz4iLCI8c3ZnIHZpZXdCb3g9XCIwIDAgMTAwIDEwMFwiPjxwb2x5Z29uIHBvaW50cz1cIjMyLDI0IDY4LDI0IDg2LDc4IDE0LDc4XCIgZmlsbD1cIm5vbmVcIiBzdHJva2U9XCJjdXJyZW50Q29sb3JcIiBzdHJva2Utd2lkdGg9XCIzXCIvPjwvc3ZnPiIsIjxzdmcgdmlld0JveD1cIjAgMCAxMDAgMTAwXCI+PHBvbHlnb24gcG9pbnRzPVwiMzAsMjQgODIsMjQgNzAsNzggMTgsNzhcIiBmaWxsPVwibm9uZVwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PC9zdmc+Il0sIm8iOlsiQSDnrYnovrnkuInop5LlvaIiLCJCIOWchiIsIkMg562J6IWw5qKv5b2iIiwiRCDlubPooYzlm5vovrnlvaIiXSwiYSI6MSwidyI6IuWchuacieaXoOaVsOadoeWvueensOi9tO+8jOe7leWchuW/g+aXi+i9rCAxODDCsCDkuZ/og73ph43lkIjvvIzkuKTnp43lr7nnp7Dpg73mnInjgILnrYnovrnkuInop5LlvaLlkoznrYnohbDmoq/lvaLlj6rmnInovbTlr7nnp7DvvJvlubPooYzlm5vo",
    "vrnlvaLlj6rmnInkuK3lv4Plr7nnp7DjgIIifSx7InMiOiLop4Llr5/liY3kuInkuKrlm77lvaLvvJrlsI/lnIbkvp3mrKHkvY3kuo7lpKfkuInop5LlvaLnmoTkuIrpobbngrnjgIHlj7PkuIvpobbngrnjgIHlt6bkuIvpobbngrnvvIjmsr/pobrml7bpkojmlrnlkJHpgJDkuKrpobbngrnnp7vliqjvvInjgILmjInmraTop4TlvovvvIznrKzlm5vkuKrlm77lvaLkuK3lsI/lnIblupTkvY3kuo7vvJoiLCJmIjpbIjxzdmcgdmlld0JveD1cIjAgMCAxMDAgMTAwXCI+PHBvbHlnb24gcG9pbnRzPVwiNTAsMTQgODgsODQgMTIsODRcIiBmaWxsPVwibm9uZVwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PGNpcmNsZSBjeD1cIjUwXCIgY3k9XCIxNFwiIHI9XCI3XCIgZmlsbD1cImN1cnJlbnRDb2xvclwiLz48L3N2Zz4iLCI8c3ZnIHZpZXdCb3g9XCIwIDAgMTAwIDEwMFwiPjxwb2x5Z29uIHBvaW50cz1cIjUwLDE0IDg4LDg0IDEyLDg0XCIgZmlsbD1cIm5vbmVcIiBzdHJva2U9XCJjdXJyZW50Q29sb3JcIiBzdHJva2Utd2lkdGg9XCIzXCIvPjxjaXJjbGUgY3g9XCI4OFwiIGN5PVwiODRcIiByPVwiN1wiIGZpbGw9XCJjdXJyZW50Q29sb3JcIi8+PC9zdmc+IiwiPHN2ZyB2aWV3Qm94PVwiMCAwIDEwMCAxMDBcIj48cG9seWdvbiBwb2ludHM9XCI1MCwxNCA4OCw4NCAxMiw4NFwiIGZpbGw9XCJub25lXCIgc3Ryb2tlPVwiY3VycmVudENvbG9yXCIgc3Ryb2tlLXdpZHRoPVwiM1wiLz48Y2lyY2xlIGN4PVwiMTJcIiBjeT1cIjg0XCIgcj1cIjdcIiBmaWxsPVwiY3VycmVudENvbG9yXCIvPjwvc3ZnPiJdLCJvIjpbIuS4iumhtueCuSIsIuWPs+S4i+mhtueCuSIsIuW3puS4i+mhtueCuSIsIuS4ieinkuW9ouS4reW/gyJdLCJhIjowLCJ3Ijoi5bCP5ZyG5rK/6aG65pe26ZKI5pa55ZCR6YCQ5Liq6aG254K556e75Yqo77ya5LiKIOKGkiDlj7PkuIsg4oaSIOW3puS4iyDihpIg5Zue5Yiw5LiK6aG254K577yM5LiJ5Liq6aG254K55LiA5Liq5b6q546v77yM56ys5Zub5q2l5Zue5Yiw6LW354K544CCIn0seyJzIjoi5LiL5YiX5Zub5Liq5Zu+5b2i5Lit77yM5p6E5oiQ5YWD57Sg5LiO5YW25LuW5LiJ6aG55LiN5ZCM55qE5piv77yaIiwiZiI6WyI8c3ZnIHZpZXdCb3g9XCIwIDAgMTAwIDEwMFwiPjxjaXJjbGUgY3g9XCI1MFwiIGN5PVwiNTBcIiByPVwiMzJcIiBmaWxsPVwibm9uZVwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PGNpcmNsZSBjeD1cIjUwXCIgY3k9XCI1MFwiIHI9XCIxN1wiIGZpbGw9XCJub25lXCIgc3Ryb2tlPVwiY3VycmVudENvbG9yXCIgc3Ryb2tlLXdpZHRoPVwiM1wiLz48L3N2Zz4iLCI8c3ZnIHZpZXdCb3g9XCIwIDAgMTAwIDEwMFwiPjxwYXRoIGQ9XCJNNjIsMTQgQTM4LDM4IDAgMSwwIDYyLDg2IEEyOSwzNiAwIDEsMSA2MiwxNCBaXCIgZmlsbD1cIm5vbmVcIiBzdHJva2U9XCJjdXJyZW50Q29sb3JcIiBzdHJva2Utd2lkdGg9XCIzXCIvPjwvc3ZnPiIsIjxzdmcgdmlld0JveD1cIjAgMCAxMDAgMTAwXCI+PHBhdGggZD1cIk01MCw1MCBMNTAsMTggQTMyLDMyIDAgMCwxIDgyLDUwIFpcIiBmaWxsPVwibm9uZVwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PC9zdmc+IiwiPHN2ZyB2aWV3Qm94PVwiMCAwIDEwMCAxMDBcIj48ZWxsaXBzZSBjeD1cIjUwXCIgY3k9XCI1MFwiIHJ4PVwiMzZcIiByeT1cIjI0XCIgZmlsbD1cIm5vbmVcIiBzdHJva2U9XCJjdXJyZW50Q29sb3JcIiBzdHJva2Utd2lkdGg9XCIzXCIvPjwvc3ZnPiJdLCJvIjpbIkEg5ZyG546vIiwiQiDmnIjniZkiLCJDIOaJh+W9oiIsIkQg5qSt5ZyGIl0sImEiOjIsInciOiLlnIbnjq/jgIHmnIjniZnjgIHmpK3lnIblhajpg6jnlLHmm7Lnur/mnoTmiJDvvJvmiYflvaLnlLHkuKTmnaHnm7Tnur/vvIjljYrlvoTvvInlkozkuIDmrrXlvKfmnoTmiJDvvIzlkKvmnInnm7Tnur/lhYPntKDvvIzkuI7lhbbku5bkuInpobnkuI3lkIzjgIIifV19LHsiaWQiOiJMNSIsIm1vZCI6IuWIpOaWreaOqOeQhiIsInRpdGxlIjoi5a6a5LmJ5Yik5pat5LiO57G75q+U5o6o55CGIiwibWlucyI6NTAsInJlYWwiOnRydWUsImludHJvIjpbIuWumuS5ieWIpOaWree7meS9oOS4gOS4quamguW/teeahOWumuS5ie+8jOiuqeS9oOWIpOaWreWTquS4qumAiemhueWxnuS6ju+8iOaIluS4jeWxnuS6ju+8iei/meS4quamguW/teOAguWug+S4jeiAg+S9oOeahOefpeivhumdou+8jOiAg+eahOaYr+aKoOWt",
    "l+ecvO+8muWumuS5iemHjOeahOavj+S4quadoeS7tumDveaYr+S4gOaKiuetm+WtkO+8jOmAiemhuei/h+S4gOmBjeetm+WtkOWwseefpemBk+WvueS4jeWvueOAgiIsIuexu+avlOaOqOeQhue7meS9oOS4pOS4qu+8iOaIluS4ieS4qu+8ieivje+8jOiuqeS9oOaJvuWFs+ezu+acgOWDj+eahOS4gOe7hOivjeOAguWug+iAg+eahOaYr+WFs+ezu+eahOaKveixoeiDveWKm++8muWFiOivtOa4hemimOW5suS4pOS4quivjeaYr+S7gOS5iOWFs+ezu++8jOWGjeaJvuS4gOe7hOWQjOWFs+ezu+eahOOAgiIsIumbtuWfuuehgOWFiOWIhua4heWHoOenjeacgOW4uOingeeahOWFs+ezu++8muenjeWxnu+8iOiLueaenOaYr+awtOaenOeahOS4gOenje+8ieOAgeW5tuWIl++8iOiLueaenOWSjOmmmeiVieWQjOS4uuawtOaenO+8ieOAgeWboOaenO+8iOS4i+mbqOWvvOiHtOWcsOa5v++8ieOAgeWKn+iDve+8iOeslOeUqOadpeWGmeWtl++8ieOAgeWOn+adkOaWme+8iOacqOWktOWBmuaIkOahjOWtkO+8ieOAgemFjeWll++8iOieuuS4nemFjeieuuavje+8ieOAgeiBjOS4muS4juWvueixoe+8iOWMu+eUn+ayu+eXheS6uu+8ieOAgiIsIuS4pOexu+mimOacieS4quWFseWQjOeCue+8mumDveS4jeiDveWHreaEn+inieOAguWumuS5iemimOmAkOadoeWvueimgeS7tu+8jOexu+avlOmimOWFiOmAoOWPpeWGjeWll+eUqO+8jOa1geeoi+WvueS6hu+8jOmAn+W6puiHqueEtuW/q+OAgiJdLCJtZXRob2QiOlsi5a6a5LmJ6aKY5YWI5ouG6KaB5Lu277ya5oqK5a6a5LmJ5ouG5oiQ5Li75L2T77yI6LCB77yJ44CB5a6i5L2T77yI5a+56LCB77yJ44CB6KGM5Li677yI5YGa5LuA5LmI77yJ44CB5p2h5Lu277yI5Zyo5LuA5LmI5oOF5Ya15LiL77yJ44CB57uT5p6c77yI6L6+5Yiw5LuA5LmI5pWI5p6c77yJ5Yeg5Liq5qe95L2N77yM5b+D6YeM5YiX5riF5qWa44CCIiwi6YCJ6aG56YCQ5qe95a+554Wn77ya5pyJ5LiA5Liq5qe95a+55LiN5LiK5bCx5o6S6Zmk77yb5a6a5LmJ6YeM5rKh5o+Q55qE6KaB57Sg77yM6YCJ6aG56YeM5Yet56m65aSa5Ye65p2l77yM5Lmf6KaB5a2Y55aR44CC6Zeu44CM5LiN5bGe5LqO44CN55qE77yM5om+6YKj5Liq5ZSv5LiA5a+55LiN5LiK55qE44CCIiwi5rOo5oSP5a6a5LmJ6YeM55qE6ZmQ5a6a6K+N77ya44CM5b+F6aG744CB5bqU5b2T44CB5Li65LqG44CB6YCa6L+H4oCm4oCm5omL5q6144CN6YO95piv56Gs5p2h5Lu277yM6YCJ6aG557y65LqG5Lu75L2V5LiA5Liq6YO95LiN566X56ym5ZCI44CCIiwi57G75q+U6aKY5YWI6YCg5Y+l77ya55So5LiA5Y+l5a6M5pW055qE6K+d6K+05riF6aKY5bmy5YWz57O777yM5q+U5aaC44CMQSDmmK/nlKjmnaXlgZogQiDnmoTlt6XlhbfjgI3jgIxBIOaYryBCIOeahOS4gOenjeOAje+8jOWPpeWtkOi2iuWFt+S9k+i2iuWlveOAgiIsIuaLv+WQjOS4gOWPpeivneWll+mAiemhue+8muWll+W+l+mAmumhuuS4lOivjeW6j+OAgeaWueWQkemDveS4gOiHtOeahOeVmeS4i++8m+WFs+ezu+WvueS9huaWueWQkeWPjeS6hu+8iOWOn+aWmeWSjOaIkOWTgeWvueiwg++8ieeahOaOkumZpOOAgiIsIuS4pOe7hOmDveWDj+aXtuavlOeyvue7hueoi+W6pu+8muWGjeihpeS4gOWPpeabtOe7hueahOaPj+i/sO+8iOavlOWmgumDveaYr+eUteWZqO+8jOi/mOaYr+WQjuiAheiDveabv+S7o+WJjeiAhe+8ie+8jOeUqOabtOe7hueahOmCo+WxguWFs+ezu+WIhuiDnOi0n+OAgiJdLCJleCI6eyJzIjoi5L6L6aKY77ya44CM5LuO5LyX6KGM5Li644CN5oyH5Liq5L2T5Zyo576k5L2T5Y6L5Yqb5LiL77yM5pS+5byD6Ieq5bex55qE5oSP6KeB6ICM5LiO5aSa5pWw5Lq65L+d5oyB5LiA6Ie055qE6KGM5Li644CC5LiL5YiX5bGe5LqO5LuO5LyX6KGM5Li655qE5piv77yaIiwibyI6WyLlsI/lvKDnoJTnqbblkI7orqTkuLrmlrnmoYjlj6/ooYzvvIzmipXkuobotZ7miJDnpagiLCLlsI/mnY7lv4Pph4zlj43lr7nvvIzkvYbnnIvlpKflrrbpg73kuL7miYvvvIzkuZ/ot5/nnYDkuL7kuobmiYsiLCLnj63plb/lj7flj6zlpKflrrbmjZDmrL7vvIzlhajnj63np6/mnoHlk43lupQiLCLlsI/njovlkKzku47ljLvnlJ/lu7rorq7vvIzmlLnlj5jkuobmsrvnlpfmlrnmoYgiXSwiYSI6MSwidyI6IuimgeS7tuaYr+OAjOacieiHquW3seeahOaEj+ingSArIOWboOe+pOS9k+WOi+WKm+iAjOaUvuW8g+OAjeOAgkIg5Lit5bCP5p2O5b+D6YeM5Y+N5a+55Y206ZqP5aSn5rWB77yM5a6M5YWo56ym5ZCI44CCQSDmmK/ni6znq4vliKTmlq3vvJtD",
    "IOacquS9k+eOsOS4quS6uuaEj+ingeiiq+WOi++8m0Qg5piv5ZCs5LuO5LiT5Lia5bu66K6u77yM5LiN5piv576k5L2T5Y6L5Yqb44CCIn0sImV4MiI6eyJzIjoi5L6L6aKY5LqM77ya56yU77ya5YaZ5a2XIOS4ju+8iCDvvInlnKjpgLvovpHlhbPns7vkuIrmnIDkuLrnm7jkvLwiLCJvIjpbIuWJquWIgO+8muijgeWJqiIsIuS5puacrO+8mumYheivuyIsIuaxvei9pu+8muWFrOi3ryIsIuecvOmVnO+8muecvOedmyJdLCJhIjowLCJ3Ijoi56ys5LiA5q2l6YCg5Y+l77ya56yU5piv55So5p2l5YaZ5a2X55qE5bel5YW377yM5YWz57O75piv44CM5bel5YW35Y+K5YW25Yqf6IO944CN44CC56ys5LqM5q2l6YCQ5aWX6YCJ6aG577ya5Ymq5YiA5piv55So5p2l6KOB5Ymq55qE5bel5YW377yM5Yqf6IO95a+55bqU77yM5oiQ56uL77yb5Lmm5pys5piv6ZiF6K+755qE5a+56LGh77yM6K+N5bqP5piv5Y+N55qE77yI6ZiF6K+755qE5a+56LGh5LiN5piv5bel5YW355qE5Yqf6IO977yJ77yM5LiN5oiQ56uL77yb5rG96L2m5ZKM5YWs6Lev5piv5bel5YW35LiO5Zy65omA77yb55y86ZWc5oi05Zyo55y8552b5LiK77yM5piv5bel5YW35LiO6YOo5L2N44CC5Y+q5pyJIEEg5LiO6aKY5bmy5ZCM5Li65bel5YW34oCU5Yqf6IO95YWz57O777yM6YCJIEHjgIIifSwidHJhcHMiOlsi5a6a5LmJ6aKY5pyA54ix5Zyo44CM5Li75L2T44CN5LiK5oyW5Z2R77ya5a6a5LmJ6K+05Liq5Lq677yM6YCJ6aG55YaZ57uE57uH77yM6KaB5Lu25LiN56ym5bCx5o6S6Zmk77yM5Yir6KKr5LqL5L6L55qE5pWF5LqL5oCn5bim6LeR44CCIiwi57G75q+U6aKY5rOo5oSP5YWz57O75pa55ZCR77yaQSDmmK8gQiDnmoTljp/mlpnlkowgQSDnlKggQiDliLbmiJDvvIzpobrluo/lj43kuoblsLHmmK/plJnnmoTjgIIiLCLlrprkuYnpopjph4znmoTml7bpl7TlkozlnLDngrnkuZ/lj6/og73mmK/opoHku7bvvJrlrprkuYnor7TjgIzlnKjlhazlhbHlnLrmiYDjgI3vvIzpgInpobnlj5HnlJ/lnKjlrrbph4zvvIzopoHku7bkuI3nrKbnhafmoLfmjpLpmaTjgIIiXSwic3VtIjoi5a6a5LmJ5Yik5pat5ouG6KaB5Lu244CB6YCQ5qe95a+554Wn77yM5pyJ5LiA5Liq5a+55LiN5LiK5bCx5o6S6Zmk77yb57G75q+U5o6o55CG5YWI6YCg5Y+l6K+05riF5YWz57O777yM5YaN55So5ZCM5LiA5Y+l6K+d5aWX6YCJ6aG577yM5rOo5oSP6K+N5bqP5ZKM5pa55ZCR44CC5Lik57G76aKY6YO95LiN5Yet5oSf6KeJ77yM5Yet5rWB56iL44CCIiwicXVpeiI6W3sicyI6IuS6pOaYk+aIkOacrO+8jOaYr+aMh+WcqOWNj+WVhuOAgeiwiOWIpOWSjOWxpeihjOWNj+iuruetieS6pOaYk+aAp+a0u+WKqOS4re+8jOS4uui+vuaIkOWQiOS9nOaJgOmcgOimgeaUr+S7mOeahOWQhOenjei1hOa6kOeahOaAu+WSjOOAguWPquimgeWtmOWcqOS6pOaYk+a0u+WKqOWwseWtmOWcqOS6pOaYk+aIkOacrO+8jOWug+W3sue7j+aIkOS4uuS6uuexu+ekvuS8muS4reS4jeWPr+WIhuWJsueahOe7hOaIkOmDqOWIhuOAgiDkuIvliJfpgInpobnkuI3lsZ7kuo7kuqTmmJPmiJDmnKznmoTmmK/vvJoiLCJvIjpbIuafkOWFrOWPuOS4uuS6huaQnOe0ouS6pOaYk+S/oeaBr+a2iOiAl+S6huS4pOWkqeaXtumXtCIsIuafkOW3peWOguS4uuS6huW8gOaLk+eUn+S6p+iKsei0ueS6lOWNgeS4h+WFg+i0reS5sOS4k+WIqSIsIuiAgeeOi+WcqOi0reaIv+S4reS4uuWlkee6puWQkeS4reS7i+aUr+S7mOS6huS6lOWNg+WFgyIsIuafkOS8geS4muWboOi/neWPjeWQiOWQjOiAjOaUr+S7mOS6lOeZvuS4h+WFg+eahOi/nee6pumHkSJdLCJhIjoxLCJ3Ijoi5a6a5LmJ6KaB54K577ya5Li66L6+5oiQ5Lqk5piT5rS75Yqo5omA5pSv5LuY55qE6LWE5rqQ5oC75ZKM44CCQSDmkJzpm4bkuqTmmJPkv6Hmga/jgIFDIOS7mOS4reS7i+i0ueOAgUQg5LuY6L+d57qm6YeR77yM6YO95Y+R55Sf5Zyo5Lqk5piT6L+H56iL5Lit77ybQiDnmoTkupTljYHkuIflhYPmmK/kuLrlvIDmi5PnlJ/kuqfoirHnmoTvvIzkuI3mmK/kuLrovr7miJDkuqTmmJPvvIzkuI3lsZ7kuo7kuqTmmJPmiJDmnKzjgILmnKzpopjpgInkuI3lsZ7kuo7nmoTkuIDpobnjgILvvIjnnJ/popjmnaXmupDvvJoyMDE1IOW5tCA0MjUg6IGU6ICD77yJIn0seyJzIjoi5YWs5Yqh5ZGY5piv5oyH5L6d5rOV5bGl6KGM5YWs6IGM77yM57qz5YWl5Zu95a626KGM5pS/57yW5Yi244CB55Sx5Zu95a626LSi5pS/6LSf5ouF5bel6LWE56aP5Yip55qE5bel5L2c5Lq65ZGY44CCIOS4i+WIl+WxnuS6juWFrOWK",
    "oeWRmOeahOS4gOmhueaYr++8miIsIm8iOlsi5byg5YWI55Sf5piv5LiA5ZCN5aSn5a2m5pWZ5biI77yM5Zyo6auY5qCh5bel5L2c5bey5pW05pW05LiJ5Y2B5bm0Iiwi5bCP546L5piv5Yy65Y+45rOV5bGA5Li05pe26IGY55So55qE5Y+45py6Iiwi5p2O5aSn5aeQ6Ieq5LuO5LiL5bKX5Lul5ZCO5bCx5Zyo5Lq65LqL5Y6F5YGa5L+d5rSB5ZGYIiwi6ZmI5YWI55Sf57uP6L+H56ue6IGY5oiQ5Li65Lqk6YCa5Y6F55qE5Ymv5Y6F6ZW/Il0sImEiOjMsInciOiLlrprkuYnkuInopoHku7bvvJrkvp3ms5XlsaXooYzlhazogYzjgIHnurPlhaXlm73lrrbooYzmlL/nvJbliLbjgIHnlLHlm73lrrbotKLmlL/otJ/mi4Xlt6XotYTnpo/liKnjgILlpKflrabmlZnluIjmmK/kuovkuJrljZXkvY3kurrlkZjvvIzkuLTml7bogZjnlKjnmoTlj7jmnLrlkozkv53mtIHlkZjpg73msqHmnInooYzmlL/nvJbliLbvvIzlj6rmnInnq57ogZjkuIrlspfnmoTkuqTpgJrljoXlia/ljoXplb/kuInpobnlhajlkIjjgILvvIjnnJ/popjmnaXmupDvvJoyMDA4IOW5tOaxn+iLj+ecgeiAg++8iSJ9LHsicyI6IuavlOW+t++8jOaYr+aMh+WwhuiHqueEtueJqeeahOafkOS6m+eJueW+geavlOmZhOS6juS6uuS7rOeahOafkOenjemBk+W+t+aDheaTje+8jOS9v+iHqueEtueJqeeahOiHqueEtuWxnuaAp+S6uuagvOWMlu+8jOS6uueahOmBk+W+t+WTgeaAp+WuouinguWMlu+8jOWFtuWunui0qOaYr+iupOS4uuiHqueEtue+jue+juWcqOWug+aJgOavlOmZhOeahOmBk+W+t+S8pueQhuWTgeagvOOAgiDmoLnmja7ku6XkuIrlrprkuYnvvIzkuIvliJfmsqHmnInljIXlkKvigJzmr5TlvrfigJ3oh6rnhLblrqHnvo7op4LnmoTmmK/vvJoiLCJvIjpbIuS6uuS7rOaAu+aYr+aKiumjjuWEv+avlOS9nOWPueaBr++8jOmCo+S5iOeni+WkqeS4gOWumuaYr+acgOWkmuaEgeWWhOaEn+OAgeWwj+aAp+aBvOS6uueahOWnkeWomO+8jOWlueS4jeWPr+eQouejqO+8jOmavuS7peiuqOWlvSIsIueUu+WutumDkeadv+ahpeS7peKAnOWSrOWumumdkuWxseS4jeaUvuadvu+8jOeri+agueWOn+WcqOegtOWyqeS4reOAguWNg+ejqOS4h+WHu+i/mOWdmuWKsu+8jOS7u+WwlOS4nOWNl+ilv+WMl+mjjuKAnei1nue+juWyqeerueeahOWdmumfp+mhveW8uu+8jOmakOWWu+iHquW3seiXkOinhuS/l+ingeeahOWImuWKsumjjumqqCIsIuS9nOiAheWcqOafkOWwj+ivtOS4reensOi1nueUn+aAp+a3oeaziuOAgeWuieWIhuWuiOW3seeahOWwkeWmh+KAnOWum+WmguWGrOaihe+8jOmjjuefpee0oOmfte+8jOmcnOaZk+WvkuWnv+KAnSIsIuefpeiAhei+vuS6juS6i+eQhuiAjOWRqOa1geaXoOa7nu+8jOacieS8vOS6juawtO+8jOaVheefpeiAheS5kOawtO+8m+S7geiAheWuieS6juS5ieeQhuiAjOWOmumHjeS4jei/ge+8jOacieS8vOS6juWxse+8jOaVheS7geiAheS5kOWxsSJdLCJhIjowLCJ3Ijoi5q+U5b6355qE5YWz6ZSu5piv5oqK6Ieq54S254mp55qE54m55b6B5q+U6ZmE5LqO44CM6YGT5b635oOF5pON44CN44CCQiDlsqnnq7nmr5TliJrlirLpo47pqqjjgIFDIOWGrOaiheavlOa3oeaziuWuieWIhuOAgUQg5bGx5rC05q+U5LuB5LiO5pm655qE5ZOB5qC877yM6YO95piv6YGT5b635ZOB5oCn77ybQSDmiornp4vlpKnmr5TkvZzlpJrmhIHlloTmhJ/nmoTlp5HlqJjvvIzmmK/mgKfmoLzmg4Xnu6rvvIzkuI3mmK/pgZPlvrfmg4Xmk43vvIzmlYXmsqHmnInljIXlkKvmr5TlvrfjgILvvIjnnJ/popjmnaXmupDvvJoyMDE4IOW5tCA0MjEg6IGU6ICD77yJIn0seyJzIjoi6aOO5omH77ya56m66LCD5LiO77yIIO+8ieWcqOWGheWcqOmAu+i+keWFs+ezu+S4iuacgOS4uuebuOS8vCIsIm8iOlsi5r2c6ImH77ya6Iiq5q+NIiwi6Zuo6KGj77ya6Zuo5LyeIiwi5a6j57q477ya55S16ISRIiwi6Jyh54Ob77ya55S154GvIl0sImEiOjMsInciOiLpo47miYflkoznqbrosIPpg73mmK/pmY3muKnnlLXlmajvvIznqbrosIPmmK/po47miYfnmoTljYfnuqfmm7/ku6PvvJvonKHng5vlkoznlLXnga/pg73mmK/nhafmmI7lt6XlhbfvvIznlLXnga/mm7/ku6PkuobonKHng5vvvIzlhbPns7vkuIDoh7TjgILpm6jooaPjgIHpm6jkvJ7mmK/lubbliJfkvb/nlKjnmoTpmLLpm6jnlKjlhbfvvIzosIjkuI3kuIrmm7/ku6PvvJvmvZzoiYfkuI7oiKrmr43lip/og73kuI3lkIzvvJvlrqPnurjmmK/mnZDmlpnjgIHnlLXohJHmmK/mlbTmnLrvvIznsbvliKvkuI3lr7nnrYnjgILvvIjnnJ/popjmnaXmupDvvJoyMDE0IOW5tOW5v+W3",
    "nuW4guiAg++8iSJ9LHsicyI6IuieuuS4ne+8muieuuavjeS4ju+8iCDvvInlnKjlhoXlnKjpgLvovpHlhbPns7vkuIrmnIDkuLrnm7jkvLwiLCJvIjpbIumXqOadv++8mumXqOahhiIsIuWkqeWPsO+8muWcsOadvyIsIuaXtumSiO+8mum9v+i9riIsIuawtOazpe+8muaymea1hiJdLCJhIjowLCJ3Ijoi6J665Lid5ZKM6J665q+N5piv6YWN5aWX5L2/55So44CB5LqS55u45ZKs5ZCI55qE5LiA5a+56Zu25Lu277yb6Zeo5p2/6KOF6L+b6Zeo5qGG77yM5ZCM5qC35piv6YWN5aWX5oiQ5a+555qE5YWz57O744CC5pe26ZKI5LiO6b2/6L2u5piv5Lyg5Yqo5YWz57O777yM5rC05rOl5LiO56CC5rWG5piv5re35ZCI5p2Q5paZ77yM5aSp5Y+w5LiO5Zyw5p2/5piv5LiK5LiL5pa55L2N5YWz57O777yM6YO95LiN5piv6YWN5aWX5ZKs5ZCI44CC77yI55yf6aKY5p2l5rqQ77yaMjAxNCDlubTlub/lt57luILogIPvvIkifV19LHsiaWQiOiJMNiIsIm1vZCI6IuWIpOaWreaOqOeQhiIsInRpdGxlIjoi6YC76L6R5Yik5patIMK3IOWKoOW8uuWJiuW8seS4jue/u+ivkeaOqOeQhiIsIm1pbnMiOjUwLCJyZWFsIjp0cnVlLCJpbnRybyI6WyLpgLvovpHliKTmlq3mmK/liKTmlq3mjqjnkIbph4zmnIDorrLop4TliJnnmoTkuIDlnZfvvIzliIbkuKTlpKfnsbvjgILnrKzkuIDnsbvmmK/orrror4HpopjvvJrnu5nkuIDmrrXorrror4HvvIzpl67ku4DkuYjog73liqDlvLrlroPjgIHku4DkuYjog73liYrlvLHlroPjgILnrKzkuoznsbvmmK/nv7vor5HmjqjnkIbvvJrnu5nlh6DmnaHop4TliJnlkozkuIDkuKrkuovlrp7vvIzpl67og73mjqjlh7rku4DkuYjjgILkuKTnsbvpg73kuI3pnIDopoHnlJ/mtLvluLjor4bvvIzlj6rpnIDopoHmjInop4TliJnotbDjgIIiLCLlhYjorqTor4borrror4HnmoTnu5PmnoTvvJrorrrngrnmmK/kvZzogIXmg7PorqnkvaDnm7jkv6HnmoTnu5PorrrvvIzorrrmja7mmK/ku5bmi7/mnaXor4HmmI7nu5PorrrnmoTnkIbnlLHjgILorrror4HmnIDluLjop4HnmoTmr5vnl4XmmK/orrrmja7lkozorrrngrnkuYvpl7TnvLrkuIDnjq/vvIzmiJbogIXmiorjgIznm7jlhbPjgI3lvZPmiJDkuobjgIzlm6DmnpzjgI3igJTigJTliqDlvLrlsLHmmK/ooaXkuIrov5nkuIDnjq/vvIzliYrlvLHlsLHmmK/miorov5nkuIDnjq/mi4bmjonjgIIiLCLnv7vor5HmjqjnkIblhYjmioror53lj5jmiJDnrq3lpLTvvJrjgIzlpoLmnpwgQe+8jOmCo+S5iCBC44CN5YaZ5oiQIEHihpJC77yM5oSP5oCd5pivIEEg5oiQ56uL5pe2IEIg5b+F5oiQ56uL77yb5a6D55qE562J5Lu36K+05rOV5piv6YCG5ZCm5ZG96aKY77yaQiDkuI3miJDnq4vvvIzliJkgQSDkuI3miJDnq4vjgILjgIzlj6rmnIkgQ++8jOaJjSBE44CN5pivIETihpJD77yM5Zug5Li6IEMg5piv5b+F6KaB5p2h5Lu277yM5pS+5Zyo566t5aS05ZCO6Z2i44CCIiwi566t5aS05Y+q6IO96aG6552A5o6o77yaQeKGkkLvvIzlt7Lnn6UgQSDog73mjqjlh7ogQu+8jOW3suefpeS4jeaYryBCIOiDveaOqOWHuuS4jeaYryBB77yb5bey55+lIEIg5LiN6IO95o6o5Ye6IEHvvIzlt7Lnn6XkuI3mmK8gQSDkuZ/kuI3og73mjqjlh7rkuI3mmK8gQuOAgui/meS4pOadoee6oue6v+iusOeJou+8jOe/u+ivkeaOqOeQhuWwseeos+S6huS4gOWNiuOAgiJdLCJtZXRob2QiOlsi6K666K+B6aKY5YWI5a6a5L2N77ya55So5LiA5Y+l6K+d5qCH5Ye66K6654K577yI6YCa5bi45Zyo6aaW5Y+l5oiW5bC+5Y+l77yM5bim44CM5Zug5q2k44CB6K6k5Li644CB6K+05piO44CN562J6K+N77yJ77yM5YaN5qCH5Ye66K665o2u77yM55yL55yL5Lik6ICF6K+055qE5piv5LiN5piv5ZCM5LiA5Lu25LqL44CCIiwi5om+57y65Y+j77ya6K665o2u6K+055qE5pivIEEg5qaC5b+177yM6K6654K56K+055qE5pivIEIg5qaC5b+177yM57y65Y+j5bCx5ZyoIEEg5LiOIEIg5LmL6Ze044CC5Yqg5by65om+5pCt5qGl77yI5oqK5Lik6ICF6L+e6LW35p2l77yJ77yM5YmK5byx5om+5ouG5qGl77yI5oyH5Ye65Lik6ICF5rKh5YWz57O777yJ44CCIiwi5YmK5byx6L+Y5pyJ5Lik5oqK5YiA77ya5LuW5Zug4oCU4oCU546w6LGh5YW25a6e5piv5Yir55qE5Y6f5Zug6YCg5oiQ55qE77yb5Zug5p6c5YCS572u4oCU4oCU5LiN5pivIEEg5a+86Ie0IELvvIzogIzmmK8gQiDlr7zoh7QgQeOAgueci+WIsOWunumqjOWvueavlOexu+iuuuivge+8jOWFiOaDs+i/meS4pOaKiuWIgOOAgiIsIuavlOWKm+W6pu+8muebtOaOpemSiOWvuee8uuWPo+eahOmAiemhueWK",
    "m+W6puacgOWkp++8m+WPquS4vuS4gOS4pOS4quS4quS+i+eahOOAgeiwiOaEn+WPl+eahOOAgeivnemimOayvui+ueS9huayoeeisOe8uuWPo+eahO+8jOWKm+W6pumDveW8seOAguOAjOacgOiDveWKoOW8uiAvIOacgOiDveWJiuW8seOAjemAieWKm+W6puacgOWkp+eahOmCo+S4quOAgiIsIue/u+ivkemimOWFiOWFqOmDqOivkeaIkOeureWktOWGjeaOqOeQhu+8muaKiuavj+adoeinhOWImeWGmeaIkCBB4oaSQiDnmoTlvaLlvI/vvIzkuovlrp7ku6PlhaXlkI7lj6rog73pobrmjqjmiJbpgIblkKbmjqjvvIzogq/lkI7jgIHlkKbliY3kuIDlvovkuI3mjqjjgIIiLCLmjqjlh7rpopjpgJDpobnku6PlhaXpqozor4HvvJrpgInpobnph4znmoTmr4/kuKrnu5Porrrpg73opoHog73ku47nrq3lpLTpk77kuIrotbDpgJrvvIzotbDkuI3pgJrmiJbpnIDopoHpop3lpJblgYforr7nmoTpg73kuI3og73pgInjgIIiXSwiZXgiOnsicyI6IuS+i+mimO+8muafkOWFrOWPuOinhOWumu+8muWmguaenOWRmOW3peW5tOW6puiAg+aguOS8mOengO+8jOWwseiDveiOt+W+l+WHuuWbveWfueiureacuuS8muOAguWwj+W8oOayoeacieiOt+W+l+WHuuWbveWfueiureacuuS8muOAgueUseatpOWPr+S7peaOqOWHuu+8miIsIm8iOlsi5bCP5byg5bm05bqm6ICD5qC45LyY56eAIiwi5bCP5byg5bm05bqm6ICD5qC45LiN5piv5LyY56eAIiwi5bCP5byg6ICD5qC45LiN5LyY56eA77yM5omA5Lul5rKh5py65LyaIiwi5peg5rOV5Yik5pat5bCP5byg55qE6ICD5qC457uT5p6cIl0sImEiOjEsInciOiLop4TliJnmmK/jgIzkvJjnp4DihpLmnInmnLrkvJrjgI3jgILlsI/lvKDmsqHmnLrkvJrvvIzmmK/lr7nnrq3lpLTlkI7ku7bnmoTlkKblrprvvIzlj6/ku6XpgIblkKbmjqjlh7rliY3ku7bkuI3miJDnq4vvvJrlsI/lvKDogIPmoLjkuI3mmK/kvJjnp4DjgIJDIOaKiuWboOaenOivtOWPjeS6hu+8m0HjgIFEIOS4jeWQiOmAu+i+keOAgiJ9LCJleDIiOnsicyI6IuS+i+mimOS6jO+8mueglOeptuS6uuWRmOWPkeeOsO+8jOavj+WkqeWWneS4pOadr+WSluWVoeeahOS6uu+8jOaCo+afkOenjeeWvueXheeahOavlOS+i+S9juS6juS4jeWWneWSluWVoeeahOS6uuOAguWboOatpO+8jOWWneWSluWVoeacieWKqeS6jumihOmYsuivpeeWvueXheOAguS7peS4i+WTqumhueWmguaenOS4uuecn++8jOacgOiDveWKoOW8uuS4iui/sOiuuuivge+8nyIsIm8iOlsi5ZKW5ZWh55qE5Lu35qC86L+R5bm05p2l6YCQ5bm05LiK5raoIiwi5Zad5ZKW5ZWh55qE5Lq65pS25YWl5pmu6YGN6L6D6auYIiwi5Lik57uE5Lq65Zyo5bm06b6E44CB5L2c5oGv44CB6aWu6aOf562J5YW25LuW5pa56Z2i5Z+65pys55u45ZCMIiwi5b6I5aSa5Lq65Zac5qyi5ZKW5ZWh55qE5ZGz6YGTIl0sImEiOjIsInciOiLnrKzkuIDmraXmib7orrrngrnorrrmja7vvJrorrrmja7mmK/llp3lkpbllaHnmoTkurrmgqPnl4Xmr5TkvovkvY7vvIjnm7jlhbPlhbPns7vvvInvvIzorrrngrnmmK/llp3lkpbllaHog73pooTpmLLor6Xnl4XvvIjlm6DmnpzlhbPns7vvvInvvIznvLrlj6PlsLHmmK/nm7jlhbPkuI3nrYnkuo7lm6DmnpzjgILnrKzkuozmraXpgJDpobnnnIvvvJpBIOiwiOS7t+agvOOAgUQg6LCI5Y+j5ZGz77yM6YO95LiO5Zug5p6c5peg5YWz77ybQiDor7Tllp3lkpbllaHnmoTkurrmlLblhaXmm7Tpq5jvvIzlj43ogIzmmpfnpLrlt67lvILlj6/og73mnaXoh6rmlLblhaXvvIzmmK/liYrlvLHmlrnlkJHjgIJDIOivtOS4pOe7hOS6uuWFtuS7luadoeS7tuWfuuacrOebuOWQjO+8jOaOkumZpOS6huWFtuS7luWboOe0oOeahOW5suaJsO+8jOebuOWFs+WFs+ezu+WwseabtOWPr+iDveecn+aYr+WboOaenO+8jOWKoOW8uuacgOacieWKm++8jOmAiSBD44CCIn0sInRyYXBzIjpbIueci+WIsOOAjOacgOiDveWKoOW8uiAvIOacgOiDveWJiuW8seOAje+8jOWFiOaOkuaOieaXoOWFs+mhue+8iOiwiOS7t+agvOOAgeiwiOaEn+WPl+OAgeiwiOS4quS+i+aEn+WPl+eahOW+gOW+gOaXoOWFs++8ie+8jOWGjeWcqOWJqeS4i+eahOmHjOavlOWKm+W6puOAgiIsIuOAjOacieS6m+OAjeOAjOWkp+WkmuaVsOOAjei/meexu+mHj+ivjeWIq+WBt+aNouaIkOOAjOaJgOacieOAje+8m+aOqOWHuumimOmHjOWkmuS4gOWtl+OAgeWwkeS4gOWtl+mDveaYr+WdkeOAgiIsIuWKoOW8uumimOmHjOOAjOS4vuS+i+aUr+aMgeOAjeWKm+W6puacgOW8se+8muS4gOS4quS+i+WtkOWPquiDveivtOaYjuWPr+iDve+8jOS4jeiDveivtOaYjuinhOW+",
    "i++8m+acieaQreahpemhueaXtuawuOi/nOS8mOWFiOaQreahpeOAgiJdLCJzdW0iOiLorrror4HpopjlhYjliIborrrngrnorrrmja7lho3mib7nvLrlj6PvvIzliqDlvLrmkK3moaXjgIHliYrlvLHmi4bmoaXmiJbkuL7ku5blm6DvvJvnv7vor5HmjqjnkIbmioror53or5HmiJDnrq3lpLTvvIzlj6rpobrmjqjlkozpgIblkKbmjqjjgILkuKTnsbvpopjpg73lhYjlrprkvY3jgIHlho3liqjmiYvvvIzkuI3pnaDor63mhJ/jgIIiLCJxdWl6IjpbeyJzIjoi56eR5a2m5a625LiA55u05Zyo5a+554+g5bOw6aG26YOo56ev6Zuq55qE5Y6a5bqm6L+b6KGM5rWL6YeP56CU56m277yM6L+H5Y6755Sx5LqO5rKh5pyJ5o6i5Zyw6Zu36L6+77yM5rWL6YeP56CU56m257uT5p6c5YW35pyJ5LiN56Gu5a6a5oCn77yM5LiA6Iis6K6k5Li654+g5bOw6aG26YOo56ev6Zuq5rex5bqm5ZyoMC45MuWIsDMuNeexs+S5i+mXtOOAguacgOi/ke+8jOS4reWbveeglOeptuS6uuWRmOWcqOePoOWzsOWMl+Wdoe+8jOWIqeeUqOaOouWcsOmbt+i+vuayv+edgOa1t+aLlDcwMDDnsbPku6XkuIrnmoTlsbHohIrorr7nva7kuoYyNuS4qua1i+mHj+eCue+8jOmAmui/h+mHh+mbhuWkp+mHj+aVsOaNruW+l+WHuue7k+iuuu+8jOePoOWzsOmhtumDqOenr+mbquavlOS7peWJjeiupOS4uueahOimgea3seW+l+Wkmu+8jOW5s+Wdh+i+vjkuNeexs+OAgiDku6XkuIvlk6rpobnlpoLmnpzkuLrnnJ/vvIzmnIDog73mlK/mjIHkuIrov7Dnu5Porro/IiwibyI6WyLmjqLlnLDpm7fovr7nmoTmtYvph4/nu5Pmnpzor4HmmI7kuobnj6Dls7DlsbHohIrnmoTlnLDlvaLnm7jlr7nlubPlnaYiLCLpm4bkuK3kuo7nj6Dls7DlsbHohIrnmoQyNuS4qua1i+mHj+eCueaYvuekuu+8jOWQhOeCueenr+mbqua3seW6puWdh+S4ujkuNeexsyIsIuaOouWcsOmbt+i+vuWvueePoOWzsOWMl+Wdoea1t+aLlDcwMDDnsbPku6XkuIrlsbHohIrlj43lpI3mtYvph4/nmoTnu5Pmnpzlj6/pnaAiLCLpm6rlkozlsqnnn7PooajpnaLlt67lvILlvojlpKfvvIzmjqLlnLDpm7fovr7lj6/lh4bnoa7noa7lrprov5nkuKTnp43nianotKjnmoTovrnnlYwiXSwiYSI6MywidyI6Iue7k+iuuueahOWPr+S/oeW6puWPluWGs+S6jumbt+i+vua1i+WOmuaYr+WQpumdoOW+l+S9j+OAgkQg6K+05piO5o6i5Zyw6Zu36L6+6IO95YeG56Gu56Gu5a6a6Zuq5LiO5bKp55+z55qE6L6555WM77yM5rWL6YeP5Y6f55CG5Y+v6Z2g77yM55u05o6l5pSv5oyB57uT6K6644CCQiDor7QgMjYg5Liq5rWL54K55rex5bqm5Z2H5Li6IDkuNSDnsbPvvIzkuI7jgIzlubPlnYcgOS41IOexs+OAjeeahOihqOi/sOefm+ebvu+8jOS4lOa1i+eahOaYr+WxseiEiuiAjOmdnuWzsOmhtu+8m0HjgIFDIOS4juenr+mbquWOmuW6puaXoOWFs+OAgui/meaYryAyMDI0IOW5tOays+WNl+eahOecn+mimOOAgu+8iOecn+mimOadpea6kO+8mjIwMjQg5bm05rKz5Y2X55yB6ICD77yJIn0seyJzIjoi56CU56m25Y+R546w77yM5a+55bGF5L2P5Zyw6ZmE6L+R5pyJ6Iez5bCRMzAl55qE5Zyf5Zyw5piv5YWs5Zut5ZKM57u/5Zyw55qE5oiQ5bm05Lq66ICM6KiA77yM5LuW5Lus5oSf5Yiw5a2k54us55qE5Yeg546H5q+U5bGF5L2P5Zyw6ZmE6L+R57u/5Zyw6Z2i56ev5LiN6LazMTAl55qE5oiQ5bm05Lq66KaB5L2OMjYl44CC5a+55LqO54us5bGF6ICF6ICM6KiA77yM5YWz6IGU5oCn55Sa6Iez5pu05aSn4oCU4oCU5Zyo57u/5Zyw6Z2i56ev6L6+5Yiw5oiW6LaF6L+HMzAl55qE5Zyw5Yy677yM5LuW5Lus5oSf5Yiw5a2k54us55qE5Y+v6IO95oCn6ZmN5L2O5LqG5LiA5Y2K44CCIOS7peS4i+WTqumhueWmguaenOS4uuecn++8jOacgOiDveaUr+aMgeS4iui/sOingueCuT8iLCJvIjpbIui2iuadpei2iuWkmueahOivgeaNruihqOaYju+8jOWtpOeLrOaEn+S4jue9ueaCo+aKkemDgeeXh+eahOmjjumZqeWinuWKoOacieWFsyIsIuWfjuW4gumHjeaWsOmAoOael+WPr+iDveacieWKqeS6jumZjeS9juS4u+inguiusOW/huWHj+mAgOeUmuiHs+aCo+mYv+WwlOiMqOa1t+m7mOeXh+eahOmjjumZqSIsIuS7peWJjeayoeacieWumuacn+aOpeinpuiHqueEtueahOS6uuS7peWuieWFqOOAgeenr+aegeWSjOWPr+aMgee7reeahOaWueW8j+Wumuacn+S4juiHqueEtuaOpeinpu+8jOWwseacieW4jOacm+e8k+ino+WtpOeLrOaEnyIsIue7v+WcsOmdouenr+Wkp+Wwj+S4juekvuS6pOS6kuWKqOmikeeOh+ato+ebuOWFs++8jOe7j+W4uOS4juS7luS6uuWcqOe7v+WcsOeOr+Wig+S4reS6",
    "pOa1geacieWKqeS6juaUueWWhOaDhee7quWSjOa2iOmZpOWtpOeLrOaEnyJdLCJhIjozLCJ3Ijoi6K665o2u5Y+q57uZ5Ye65LqG57u/5Zyw5aSa44CB5a2k54us5oSf5L2O55qE55u45YWz5pWw5o2u44CCRCDooaXkuIrkuobkuK3pl7TmnLrliLbvvJrnu7/lnLDlpJrluKbmnaXmm7TlpJrnpL7kuqTkupLliqjvvIzkuqTmtYHmlLnlloTmg4Xnu6rjgIHmtojpmaTlraTni6zmhJ/vvIzmiornm7jlhbPlhbPns7vop6Pph4rmiJDkuoblm6Dmnpzpk77mnaHvvIzliqDlvLrmnIDmnInlipvjgIJB44CBQiDosIjnmoTmmK/mipHpg4HjgIHorrDlv4bnrYnliKvnmoTor53popjvvJtDIOivreawlOW8se+8iOacieW4jOacm++8ie+8jOS5n+ayoeacieaJo+S9j+e7v+WcsOi/meS4quWPmOmHj+OAgu+8iOecn+mimOadpea6kO+8mjIwMjIg5bm05rKz5YyX55yB6ICD77yJIn0seyJzIjoi5p+Q5biC5Li65LqG5a6e5pa95paH5YyW5by65biC5oiY55Wl77yM5ZyoMjAwOOW5tOOAgTIwMTDlubTlhYjlkI7lu7rmiJDkuobkuKTkuKrlm77kuabppobvvIwyMDA45bm05bqV5YWx5Yqe55CG5biC5rCR5YCf5Lmm6K+BN+S4h+S9meS4qu+8jOWIsDIwMTDlubTlupXlhbHlip7nkIbluILmsJHlgJ/kuabor4ExM+S9meS4h+S4quOAgjIwMTHlubTvvIzor6XluILlj4jlnKjmlrDljLrlu7rnq4vkuobnrKzkuInkuKrlm77kuabppobvvIzkuo4yMDEy5bm05Yid6JC95oiQ5byA5pS+77yM5oiq5q2iMjAxMuW5tOW6le+8jOWFqOW4guWFseiuoeWKnueQhuW4guawkeWAn+S5puivgTIw5L2Z5LiH5Liq77yM5biC5pS/5bqc55Sx5q2k6K6k5Li677yM6K+l6aG55Li+5o6q5piv5pyJ5a6e5pWI55qE77yM5Zug5Li65Zyo55+t55+t55qENOW5tOmXtO+8jOWFiemhvuWbvuS5pummhueahOW4guawkeWinuWKoOS6hui/keS4pOWAjeOAgiDku6XkuIvlk6rpobnlpoLmnpzkuLrnnJ/vvIzmnIDog73liYrlvLHkuIrov7Dnu5PorrrvvJ8iLCJvIjpbIuWbvuS5pummhuimgeS4jeaWrei0ree9ruaWsOS5pu+8jOe7tOaKpOaIkOacrOS5n+W+iOmrmO+8jOi/meS8muW9seWTjeivpeW4guWFtuS7luaWh+WMluiuvuaWveW7uuiuviIsIuivpeW4guacieS4pOaJgOmrmOetieWtpuagoe+8jOiuuOWkmuWcqOagoeeUn+S5n+WKnueQhuS6hui/mTPkuKrlm77kuabppobnmoTlgJ/kuabor4EiLCLlvojlpJrlip7nkIbkuobnrKzkuIDkuKrlm77kuabppoblgJ/kuabor4HnmoTluILmsJHlj4jlip7nkIbkuoblj6blpJbkuKTkuKrlm77kuabppobnmoTlgJ/kuabor4EiLCLor6XluILmlrDljLrlu7rorr7lj5HlsZXov4XpgJ/vvIw05bm06Ze05b6I5aSa5aSW5p2l5Lq65Y+j5aSn6YeP5raM5YWl5paw5Yy6Il0sImEiOjIsInciOiLmlL/lupznlKjlgJ/kuabor4HmlbDph4/ov5HkuY7nv7vlgI3mnaXorrror4HjgIzlhYnpob7lm77kuabppobnmoTluILmsJHlop7liqDkuobjgI3jgIJDIOaMh+WHuuW+iOWkmuW4guawkeS4gOS4quS6uuWKnuS6huS4ieS4quWbvuS5pummhueahOWAn+S5puivgeKAlOKAlOivgeeahOaVsOmHj+a2qOS6hu+8jOS6uuacquW/hea2qO+8jOiuuuaNruiiq+ebtOaOpeaLhuepv++8jOWJiuW8seacgOW8uuOAgkIg6K+05piO5a2m55Sf5Lmf5Y+X55uK77yM5Y+N6ICM55Wl5bim5pSv5oyB77ybRCDlj6ror7TlpJbmnaXkurrlj6PmtozlhaXvvIzmsqHmnInor7TmmI7kuI7lip7or4HnmoTlhbPns7vjgILvvIjnnJ/popjmnaXmupDvvJoyMDE2IOW5tCA0MjMg6IGU6ICD77yJIn0seyJzIjoi5ri46Zq85Lya5o6g6aOf6buR6IW55ruo6bmC77yM6buR6IW55ruo6bmC6IO95oyB57ut6aOe6KGM5pWw5bCP5pe244CCMjDkuJbnuqo3MOW5tOS7o++8jOeUseS6juadgOiZq+WJgueahOS9v+eUqOa4uOmavOeahOaVsOmHj+WHj+Wwke+8jOm7keiFuea7qOm5guaMgee7remjnuihjOeahOaXtumXtOWPmOWwke+8jOS8keaGqeaXtumXtOabtOWkmu+8m+WIsOS6hjkw5bm05Luj77yM5p2A6Jmr5YmC5Zug55uR566h6ICM5YeP5bCR77yM5ri46Zq85Y+I5Zue5p2l5LqG77yM6buR6IW55ruo6bmC55qE6aOe6KGM6KGM5Li65oGi5aSN5aaC5YmN44CC5Zug5q2k77yM5pyJ5Yqo54mp5a2m5a626K6k5Li65piv5a+55aSp5pWM55qE5oGQ5oOn5pS55Y+Y5LqG6buR6IW55ruo6bmC55qE6aOe6KGM6KGM5Li644CCIOS7peS4i+WTqumhueWmguaenOS4uuecn++8jOacgOiDveWPjemps+WKqOeJqeWtpuWutueahOingueCue+8nyIsIm8iOlsi5ri46Zq855qE5pWw6YeP5Y+Y5YyW6Lef5p2A6Jmr5YmC55qE5L2/",
    "55So5rKh5pyJ5YWz57O7Iiwi5rul55So5p2A6Jmr5YmC5Lya5Lil6YeN5b2x5ZON6buR6IW55ruo6bmC55qE6aOf54mp6ZO+Iiwi5ri46Zq85bm25LiN5piv6buR6IW55ruo6bmC5ZSv5LiA55qE5aSp5pWMIiwi5p2A6Jmr5YmC5Lya5a+56buR6IW55ruo6bmC55qE6Lqr5L2T5py66IO96YCg5oiQ5Lyk5a6zIl0sImEiOjMsInciOiLliqjnianlrablrrbmiormu6jpuazpo57ooYzooYzkuLrnmoTlj5jljJblvZLlm6Dkuo7lr7nlpKnmlYznmoTmgZDmg6fjgIJEIOe7meWHuuS6huS7luWboO+8muadgOiZq+WJguacrOi6q+WwseS8muS8pOWus+a7qOm5rOeahOi6q+S9k+acuuiDveKAlOKAlOa4uOmavOeahOWinuWHj+aBsOWlveS4juadgOiZq+WJguWQjOatpe+8jOmjnuihjOWPmOWMluWujOWFqOWPr+iDveaYr+adgOiZq+WJguebtOaOpemAoOaIkOeahO+8jOWboOaenOmTvuiiq+WIh+aWreOAgkEg5ZCm6K6k55qE5piv5ri46Zq85pWw6YeP5LiO5p2A6Jmr5YmC55qE5YWz57O777yM5rKh5pyJ56Kw6aOe6KGM6KGM5Li655qE5Y6f5Zug44CC77yI55yf6aKY5p2l5rqQ77yaMjAyMyDlubTlsbHkuJznnIHogIPvvIkifSx7InMiOiLpl67mgJ3mmK/kuIDlrrbmiY3liJvnq4vkuKTlubTlt6blj7PnmoTmloflhbfnlKjlk4Hnsbvlhazlj7jvvIzkuqflk4Hnp43nsbvpopHlpJrvvIzmnInkupvpq5jnq6/kuqflk4Hku7fmoLzkuI3oj7LjgILpl67mgJ3nlJ/kuqfnmoTmiYDmnInlrabnlJ/mloflhbfpg73mmK/orr7orqHlpYflt6fvvIzlhYXmu6HkuobpnZLmmKXoibLlvanjgILmiYDmnInlhYXmu6HpnZLmmKXoibLlvannmoTmloflhbfpg73lvpfliLDkuoblub/lpKfkuK3lsI/lrabnlJ/nmoTllpzniLHjgILpl67mgJ3lrabnlJ/mloflhbfplIDph4/lop7plb/po57pgJ/vvIzlhazlj7jlm6DmraTkuZ/liqDlvLrkuoblr7nov5nmlrnpnaLkuqflk4HnmoTnoJTlj5HkuI7nlJ/kuqfjgIIg5Lul5LiL5ZCE6aG56YO96IO95LuO6aKY5bmy55qE6K666L+w5Lit5o6o5Ye677yM6Zmk5LqG77yaIiwibyI6WyLpl67mgJ3nlJ/kuqfnmoTmiYDmnInlrabnlJ/mloflhbfpg73lvpfliLDkuobkuK3lsI/lrabnlJ/nmoTllpzniLEiLCLmiYDmnInkuI3ooqvkuK3lsI/lrabnlJ/llpzniLHnmoTlrabnlJ/mloflhbfpg73nvLrkuY/pnZLmmKXoibLlvakiLCLpl67mgJ3nlJ/kuqfnmoTku7fmoLzkuI3oj7LnmoTkuqflk4HnmoTplIDph4/nmoTlop7plb/pgJ/luqbkuI3pq5giLCLpl67mgJ3nlJ/kuqfnmoTkuIDkupvorr7orqHlpYflt6fnmoTkuqflk4HnmoTnoJTlj5HlvpfliLDkuobliqDlvLoiXSwiYSI6MiwidyI6IumAkOmhueaOqO+8mumXruaAneWtpueUn+aWh+WFt+mDveiuvuiuoeWlh+W3p+S4lOWFhea7oemdkuaYpeiJsuW9qe+8jOiAjOWFhea7oemdkuaYpeiJsuW9qeeahOmDveWPl+S4reWwj+WtpueUn+WWnOeIse+8jEEg6IO95o6o5Ye677yb5LiN5Y+X5Zac54ix55qE5b+F57y65LmP6Z2S5pil6Imy5b2p77yI5ZCm5ZCO5ZCm5YmN77yJ77yMQiDog73mjqjlh7rvvJvplIDph4/lop7plb/jgIHlhazlj7jliqDlvLrov5nmlrnpnaLnoJTlj5HvvIzorr7orqHlpYflt6fnmoTkuqflk4HljIXlkKvlnKjlhoXvvIxEIOiDveaOqOWHuuOAguWPquaciSBD77ya6aKY5bmy5Y+q6K+05pyJ5Lqb6auY56uv5Lqn5ZOB5Lu35qC85LiN6I+y77yM5o6o5LiN5Ye65Lu35qC85LiN6I+y55qE5Lqn5ZOB6ZSA6YeP5aKe6YCf6auY5L2O44CC5pys6aKY6YCJ5LiN6IO95o6o5Ye655qE5LiA6aG544CC77yI55yf6aKY5p2l5rqQ77yaMjAyMSDlubTljJfkuqzluILogIPvvIkifV19LHsiaWQiOiJMNyIsIm1vZCI6IuaVsOmHj+WFs+ezuyIsInRpdGxlIjoi5pa556iL44CB5q+U5L6L5LiO57uP5rWO5Yip5ramIiwibWlucyI6NTAsInJlYWwiOnRydWUsImludHJvIjpbIuaVsOmHj+WFs+ezu+aYr+W+iOWkmuS6uuaDs+aUvuW8g+eahOS4gOWdl++8jOWFtuWunuWug+eahOWJjeWNiumDqOWIhuWwseaYr+WIneS4reeahOW6lOeUqOmimO+8muS8muWIl+aWueeoi+OAgeS8mueul+avlOS+i++8jOWwseiDveaLv+S4i+ebuOW9k+S4gOmDqOWIhuOAgui/meS4gOivvuWFiOaJk+WcsOWfuu+8muiuvuacquefpeaVsOOAgeaJvuetiemHj+WFs+ezu+OAgeeul+WIqea2puWSjOavlOS+i++8jOmDveaYr+WQjumdouaJgOaciemimOWei+eahOmAmueUqOW3peWFt+OAgiIsIuWFiOaKiuS4ieS4quWIqea2puamguW/teivtOa4heOAguaIkOacrOaYr+i/m+S7t++8jOWUruS7t+aYr+WNluWHuuWOu+ea",
    "hOS7t++8jOWIqea2piA9IOWUruS7tyDiiJIg5oiQ5pys44CC5Yip5ram546HID0g5Yip5ramIMO3IOaIkOacrO+8jOazqOaEj+WIhuavjeaYr+aIkOacrO+8jOS4jeaYr+WUruS7t+KAlOKAlOi/meaYr+WFqOivvuacgOWkp+eahOWdke+8jOWFiOiusOS9j+Wug+OAguaJk+aKmOaYr+aMieWumuS7t+aJk++8muaJk+WFq+aKmOWwseaYr+aMieWumuS7t+eahCA4MCUg5Ye65ZSu44CCIiwi5q+U5L6L6Zeu6aKY5YWI55CG6Kej44CM5Lu95pWw44CN77ya55S35aWz5q+UIDPiiLYy77yM5bCx5piv5oqK5YWo5L2T55yL5oiQIDUg5Lu977yM55S355qE5Y2gIDMg5Lu944CC55+l6YGT5oC76YeP6IO95rGC5q+P5Lu977yM55+l6YGT5LiA5Lu96IO95rGC5ZCE6YOo5YiG44CC5b6I5aSa6aKY5LiN5YiX5pa556iL77yM55So5Lu95pWw5Y+j566X5pu05b+r44CCIiwi5pa556iL55qE5pys6LSo5piv5oqK5Lit5paH57+76K+R5oiQ5pWw5a2m77ya6aKY55uu6YeM5Ye6546w44CM5YWx44CB5q+U4oCm4oCm5aSa44CB5piv4oCm4oCm55qE5Yeg5YCN44CN77yM5bCx5piv5Zyo5ZGK6K+J5L2g562J6YeP5YWz57O75Zyo5ZOq6YeM44CCIl0sIm1ldGhvZCI6WyLlhYjlrqHpopjlrprmiYDmsYLvvJrpopjnm67pl67ku4DkuYjvvIzlsLHorr7ku4DkuYjkuLogeO+8m+mXruS4pOS4qumHj+aXtuiuvui+g+Wwj+eahOaIluiuvuS4remXtOmHj++8jOWFs+ezu+abtOWuueaYk+WGmeOAgiIsIumAkOWPpee/u+ivkeetiemHj+WFs+ezu++8muS4gOWPpeS4reaWh+S4gOS4quW8j+WtkO+8jOOAjEEg5q+UIEIg5aSaIDXjgI3lhpkgQSA9IEIgKyA177yM44CMQSDmmK8gQiDnmoQgMyDlgI3jgI3lhpkgQSA9IDNC77yM5YaZ5a6M5YaN5qOA5p+l5pyJ5rKh5pyJ5ryP5p2h5Lu244CCIiwi5Yip5ram6aKY5aWX5LiJ5Lu25aWX77ya5YWI5rGC5Yip5ram77yI5ZSu5Lu3IOKIkiDmiJDmnKzvvInvvIzlho3msYLliKnmtqbnjofvvIjliKnmtqYgw7cg5oiQ5pys77yJ77yb5omT5oqY5YWI5oqK5oqY5ZCO5Lu3566X5Ye65p2l77yM5oqY5ZCO5Lu3ID0g5a6a5Lu3IMOXIOaKmOaJo+OAgiIsIuavlOS+i+mimOWFiOe7n+S4gOS7veaVsO+8muS4pOS4quavlOacieWFrOWFsemHj+aXtu+8jOWFiOaKiuWFrOWFsemHj+eahOS7veaVsOmFjeaIkOebuOWQjO+8jOWGjeWQiOW5tu+8m+aAu+mHjyDDtyDmgLvku73mlbAgPSDmr4/ku73nmoTlgLzvvIzmmK/moLjlv4PkuIDmraXjgIIiLCLop6Plh7rnrZTmoYjlhYjpqoznrpfvvJrmioogeCDku6Plm57ljp/popjvvIznnIvnnIvmr4/lj6Xor53mmK/lkKbpg73miJDnq4vvvJvmlbDph4/popjnmoTpgInpobnlvoDlvoDlsLHmmK/kuLrnrpfplJnnmoTkurrlh4blpIfnmoTvvIzpqoznrpfog73mjKHmjonkuIDljYrnspflv4PjgIIiLCLnrpfkuI3liqjml7bnlKjku6PlhaXms5XvvJrmiorpgInpobnpgJDkuKrku6Plm57popjlubLpqozor4HvvIznrKblkIjlhajpg6jmnaHku7bnmoTlsLHmmK/nrZTmoYjvvIzmlrnnqIvpopjlsKTlhbblpb3nlKjjgIIiXSwiZXgiOnsicyI6IuS+i+mimO+8muS4gOS7tuiho+acjeaIkOacrCA1MCDlhYPvvIzllK7ku7cgODAg5YWD77yM5YW25Yip5ram546H5piv5aSa5bCR77yfIiwibyI6WyIzMCUiLCIzNy41JSIsIjYwJSIsIjYyLjUlIl0sImEiOjIsInciOiLliKnmtqYgPSA4MCDiiJIgNTAgPSAzMCDlhYPvvJvliKnmtqbnjocgPSDliKnmtqYgw7cg5oiQ5pysID0gMzAgw7cgNTAgPSA2MCXjgILms6jmhI/liKnmtqbnjofnmoTliIbmr43mmK/miJDmnKzkuI3mmK/llK7ku7fvvIzov5nmmK/mnIDluLjop4HnmoTlnZHjgIIifSwiZXgyIjp7InMiOiLkvovpopjkuozvvJrmn5DllYblk4Hov5vku7cgODAg5YWD77yM5oyJ5a6a5Lu35omT5YWr5oqY5Ye65ZSu77yM5LuN5Y+v6I635YipIDIwIOWFg+OAguWImeivpeWVhuWTgeeahOWumuS7t+aYr+WkmuWwkeWFg++8nyIsIm8iOlsiMTAwIOWFgyIsIjEyMCDlhYMiLCIxMjUg5YWDIiwiMTMwIOWFgyJdLCJhIjoyLCJ3Ijoi56ys5LiA5q2l6K6+5pyq55+l5pWw77ya6K6+5a6a5Lu35Li6IHgg5YWD44CC56ys5LqM5q2l57+76K+R5p2h5Lu277ya5omT5YWr5oqY55qE5ZSu5Lu35pivIDAuOHjvvIzojrfliKkgMjAg5YWD5bCx5piv5ZSu5Lu35q+U5oiQ5pys5aSaIDIw77yM5Y2zIDAuOHgg4oiSIDgwID0gMjDjgILnrKzkuInmraXop6PmlrnnqIvvvJowLjh4ID0gMTAw77yMeCA9IDEyNeOAguesrOWbm+atpemqjOeul++8mjEyNSDlhYPmiZPlhavmipjmmK8gMTAwIOWFg++8jOav",
    "lOaIkOacrCA4MCDlhYPlpJogMjAg5YWD77yM5LiO6aKY5oSP5ZC75ZCI77yM6YCJIEPjgILms6jmhI/liKvmioogMjAg5YWD5b2T5oiQ5Yip5ram546H5Y67566X77yM6aKY55uu57uZ55qE5piv5Yip5ram55qE57ud5a+56YeR6aKd44CCIn0sInRyYXBzIjpbIui/nue7rea2qOi3jOS4jeiDveebtOaOpeWKoOWHj++8mua2qCAxMCUg5YaN5raoIDEwJSDmmK8gw5cxLjHDlzEuMSA9IDEuMjHvvIzkuI3mmK8gMS4yMOOAgiIsIua1k+W6pumimOWKoOebkOWKoOawtOaXtu+8jOWIhuavjeeahOaAu+mHj+S5n+WcqOWPmO+8jOWIq+WPquaUueWIhuWtkOOAgiIsIuWIqea2pueOh+WSjOaKmOaJo+eahOWIhuavjeWIq+S4su+8muWIqea2pueOh+mZpOS7peaIkOacrO+8jOaKmOaJo+S5mOeahOaYr+WumuS7t++8jOS4pOS4qumDveS4jeaYr+WUruS7t+OAgiJdLCJzdW0iOiLlupTnlKjpopjlsLHmmK/nv7vor5HpopjvvJrorr7mnKrnn6XmlbDjgIHpgJDlj6Xor5HmiJDmlrnnqIvjgIHop6Plrozku6Plm57pqoznrpfjgILliKnmtqbpopjlrojkvY/liKnmtqbnjofnmoTliIbmr43mmK/miJDmnKzvvIzmr5TkvovpopjlrojkvY/ku73mlbDms5XvvIzov5nkuKTlnZflnLDln7rmiZPniaLvvIzlkI7pnaLnmoTooYznqIvjgIHlt6XnqIvpg73mmK/lkIzkuIDlpZfot6/jgIIiLCJxdWl6IjpbeyJzIjoi5bCP6buO5Y675rC05p6c5bqX5Lmw54mb5rK55p6c44CB54Gr6b6Z5p6c77yM5ZCR6ICB5p2/6Zeu5LqG5Lu35qC85ZCO77yM6ICB5p2/55qE562U5aSN5piv4oCcMuS4queJm+ayueaenOOAgTPkuKrmlrDpspzngavpvpnmnpzkuIDlhbEzMuWFg++8m+eJueS7t+eBq+m+meaenDEw5YWDM+S4quOAguKAneWwj+m7juacgOWQjuS5sOS6hjXkuKrniZvmsrnmnpzlkow45Liq5paw6bKc54Gr6b6Z5p6c77yM6Iqx5LqGODLlhYPvvIzkvYbmmK/lm57lrrblj5HnjrDmnIky5Liq54mb5rK55p6c5Z2P5LqG77yM5aW56LW25Zue5rC05p6c5bqX6KaB5rGC6ICB5p2/6YCA5o2i77yM6ICB5p2/562U5bqU5LqG44CC6YKj5LmI77yM5bCP6buO5Y+v5Lul5o2i77yIwqAgwqAg77yJ44CCIiwibyI6WyIz5Liq5paw6bKc54Gr6b6Z5p6c44CBMeS4queJm+ayueaenCIsIjPkuKrnibnku7fngavpvpnmnpzjgIEx5Liq54mb5rK55p6cIiwiMuS4quaWsOmynOeBq+m+meaenOOAgTPkuKrnibnku7fngavpvpnmnpwiLCI25Liq5paw6bKc54Gr6b6Z5p6cIl0sImEiOjEsInciOiLorr7niZvmsrnmnpzmr4/kuKogeCDlhYPjgIHmlrDpspzngavpvpnmnpzmr4/kuKogeSDlhYPvvJoyeCszeT0zMu+8jDV4Kzh5PTgy77yM6Kej5b6XIHg9MTDvvIx5PTTjgIIyIOS4quWdj+eJm+ayueaenOWAvCAyMCDlhYPjgIJBIOmcgCAzw5c0KzEwPTIyIOWFg++8jOi2heS6hu+8m0Ig5pivIDMg5Liq54m55Lu354Gr6b6Z5p6c77yIMTAg5YWD77yJ5YqgIDEg5Liq54mb5rK55p6c77yIMTAg5YWD77yJ77yM5q2j5aW9IDIwIOWFg++8m0Mg5pivIDgrMTA9MTgg5YWD77ybRCDmmK8gMjQg5YWD44CC77yI55yf6aKY5p2l5rqQ77yaMjAxNiDlubTlub/lt57luILogIPvvIkifSx7InMiOiLljrvotoXluILotK3kubDllYblk4HvvIzlpoLmnpzotK3kubA55Lu255Sy5ZWG5ZOB77yMNeS7tuS5meWVhuWTgeWSjDHku7bkuJnllYblk4HkuIDlhbHpnIDopoE3MuWFg+OAguWmguaenOi0reS5sDEz5Lu255Sy5ZWG5ZOB77yMN+S7tuS5meWVhuWTgeWSjDHku7bkuJnllYblk4HkuIDlhbHpnIDopoE4NuWFg+OAguiLpeeUsuOAgeS5meOAgeS4meS4ieenjeWVhuWTgeWQhOS5sDLku7bvvIzlhbHpnIDopoHlpJrlsJHpkrHvvJoiLCJvIjpbIjg4IiwiNjYiLCI1OCIsIjQ0Il0sImEiOjAsInciOiLorr7kuInnp43llYblk4HljZXku7fkuLogeOOAgXnjgIF677yaOXgrNXkrej03Mu+8jDEzeCs3eSt6PTg244CC5Lik5byP55u45YeP5b6XIDR4KzJ5PTE077yM5Y2zIDJ4K3k9N+OAguWQhOS5sCAyIOS7tuWFsemcgCAyKHgreSt6Ke+8m+eUseesrOS4gOW8jyB6PTcy4oiSOXjiiJI1ee+8jOS7o+WFpeaVtOeQhuW+lyAxNDTiiJI4KDJ4K3kpPTE0NOKIkjU2PTg4IOWFg+OAguS4jeW/heaKiuS4ieS4quWNleS7t+mAkOS4quino+WHuuadpeOAgu+8iOecn+mimOadpea6kO+8mjIwMTAg5bm05rmW5YyX55yB6ICD77yJIn0seyJzIjoi5p+Q6LaF5biC6ZSA5ZSu4oCc5Y+M5bGC6ZSF4oCd5ZKM4oCc5LiJ5bGC6ZSF4oCd5Lik56eN6JK46ZSF5YWo5aWX77yM5YW25Lit4oCc5Y+M5bGC6ZSF4oCd6ZyA6KaBMuWxgumUhei6q+WSjDHkuKrplIXn",
    "m5bvvIzigJzkuInlsYLplIXigJ3pnIDopoEz5bGC6ZSF6Lqr5ZKMMeS4qumUheeblu+8jOW5tuS4lOavj+WNluS4gOS4quKAnOWPjOWxgumUheKAneiOt+WIqTIw5YWD77yM5q+P5Y2W5LiA5Liq4oCc5LiJ5bGC6ZSF4oCd6I635YipMzDlhYPjgILnjrDmnIk35bGC6ZSF6Lqr5ZKMNOS4qumUheebluadpee7hOWQiOKAnOWPjOWxgumUheKAneWSjOKAnOS4ieWxgumUheKAneS4pOenjeiSuOmUheWll+ijhe+8jOmCo+S5iOacgOWkp+iOt+WIqeS4uu+8miIsIm8iOlsiNTDlhYMiLCI2MOWFgyIsIjcw5YWDIiwiODDlhYMiXSwiYSI6MiwidyI6Iuavj+WxgumUhei6q+aXoOiuuue7hOWPjOWxgumUhei/mOaYr+S4ieWxgumUhe+8jOmDveWvueW6lCAxMCDlhYPliKnmtqbvvIzmiYDku6XlhbPplK7mmK/mioogNyDlsYLplIXouqvlhajpg6jnlKjmjonvvJoyIOS4quWPjOWxgumUhe+8iOeUqCA0IOWxgu+8ieWKoCAxIOS4quS4ieWxgumUhe+8iOeUqCAzIOWxgu+8ie+8jOWFseeUqCAzIOS4qumUheeblu+8jOS4jei2hei/hyA0IOS4quOAguWIqea2piAyMMOXMiszMD03MCDlhYPvvIzkuLrmnIDlpKfjgILvvIjnnJ/popjmnaXmupDvvJoyMDE1IOW5tCA0MjUg6IGU6ICD77yJIn0seyJzIjoi5p+Q5Lit5a2m6LCD5p+l5a2m55Sf5a+556+u55CD44CB6Laz55CD44CB5LmS5LmT55CD5LiJ6aG56L+Q5Yqo55qE5Y+C5LiO5oOF5Ya144CC6ZqP5py65oq95Y+W5LqGMTUw5ZCN5a2m55Sf77yM5YW25Lit5pyJODbkurrllpzmrKLmiZPnr67nkIPvvIw1M+S6uuWWnOasoui4oui2s+eQg++8jDc25Lq65Zac5qyi5omT5LmS5LmT55CD77ybMjXkurrkuInpobnov5Dliqjpg73llpzmrKLvvIwyMOS6uuS4iemhuei/kOWKqOmDveS4jeWWnOasouOAgumXrui/mTE1MOWQjeWtpueUn+S4re+8jOS7heWWnOasouWFtuS4reS4pOmhuei/kOWKqOeahOacieWkmuWwkeS6uu+8nyIsIm8iOlsiNjAiLCI1NSIsIjQwIiwiMzUiXSwiYSI6MywidyI6IuiuvuS7heWWnOasouS4pOmhueeahOaciSB4IOS6uuOAgueUqOS4iembhuWQiOWuueaWpeWFrOW8j++8mjg2KzUzKzc24oiSeOKIkjLDlzI1PTE1MOKIkjIw77yM6Kej5b6XIHg9MzXjgILms6jmhI/kuInpobnpg73llpzmrKLnmoTkurrlnKjkuInkuKrmgLvmlbDph4zooqvph43lpI3mlbDkuoYgMyDmrKHvvIzlhazlvI/kuK3opoHlh4/ljrsgMiDlgI3jgILvvIjnnJ/popjmnaXmupDvvJoyMDI2IOW5tOWbm+W3neecgeiAg++8iSJ9LHsicyI6Iuaxvei9puS7jueUsuWcsOWIsOS5meWcsOeUqOS6hjTlsI/ml7bvvIzku47kuZnlnLDov5Tlm57nlLLlnLDnlKjkuoYz5bCP5pe277yM6L+U5Zue5pe255qE6YCf5bqm5q+U5Y675pe25b+r55m+5YiG5LmL5Yeg77yaIiwibyI6WyIyMCUiLCIxOC4yNiUiLCIzMy4zJSIsIjM2LjQlIl0sImEiOjIsInciOiLot6/nqIvkuI3lj5jvvIzotYvlgLzot6/nqIvkuLogMTLvvIg0IOWSjCAzIOeahOWFrOWAjeaVsO+8ie+8muWOu+aXtumAn+W6piAxMsO3ND0z77yM6L+U5Zue6YCf5bqmIDEyw7czPTTvvIzov5Tlm57mr5Tljrvml7blv6sgKDTiiJIzKcO3M+KJiDMzLjMl44CC5q+U6L6D5b+r5oWi6KaB55yL6YCf5bqm5beu5Y2g5Y675pe26YCf5bqm55qE5q+U5L6L77yM5LiN6IO955u05o6l5ou/5pe26Ze05YGa5beu44CC77yI55yf6aKY5p2l5rqQ77yaMjAxOSDlubTlpKnmtKXpgInosIPvvIkifV19LHsiaWQiOiJMOCIsIm1vZCI6IuaVsOmHj+WFs+ezuyIsInRpdGxlIjoi6KGM56iL44CB5bel56iL5LiO5o6S5YiX57uE5ZCIIiwibWlucyI6NTAsInJlYWwiOnRydWUsImludHJvIjpbIui/meS4gOivvuaYr+S4ieS4qumrmOmikemimOWei+eahOWQiOmbhu+8jOWug+S7rOWQhOacieS4gOS4quaguOW/g+WFrOW8j++8jOiupOWHuumimOWei+OAgeWll+WvueWFrOW8j++8jOWwseino+WGs+S6huS4gOWkp+WNiuOAguihjOeoi++8mui3r+eoiyA9IOmAn+W6piDDlyDml7bpl7TjgILlt6XnqIvvvJrlt6XkvZzmgLvph48gPSDmlYjnjocgw5cg5pe26Ze044CC5o6S5YiX57uE5ZCI77ya5YWI5Yik5pat6KaB5LiN6KaB6K6y6aG65bqP44CCIiwi6KGM56iL6aKY55qE6Zq+54K55LiN5Zyo5YWs5byP77yM5Zyo44CM55u45a+56L+Q5Yqo44CN77ya5Lik5Lq655u45ZCR6ICM6KGM77yM6Z2g6L+R55qE6YCf5bqm5piv5Lik5Lq66YCf5bqm5LmL5ZKM77yb5LiA5YmN5LiA5ZCO6L+96LW277yM5ouJ6L+R55qE6YCf5bqm5piv6YCf5bqm5LmL5beu44CC5oqK5Lik5Liq5Lq65ZCI5oiQ5LiA5Liq55u45a+56YCf5bqm77yM",
    "6aKY55uu5bCx5Y+Y5Zue5pyA5Z+65pys55qE5YWs5byP44CCIiwi5bel56iL6aKY5pyJ5Liq5LiH6IO95oqA5ben77ya6aKY55uu5Y+q57uZ5a6M5oiQ5pe26Ze044CB5LiN57uZ5oC76YeP5pe277yM6Ieq5bex57uZ5oC76YeP6LWL5YC877yM5LiA6Iis5Y+W5Yeg5Liq5pe26Ze055qE5pyA5bCP5YWs5YCN5pWw77yM5pWI546H56uL5Yi75Y+Y5oiQ5pW05pWw77yM6K6h566X6YeP6aqk6ZmN44CCIiwi5o6S5YiX57uE5ZCI5YWI6Zeu5LiA5Y+l6K+d77ya5o2i5Liq6aG65bqP566X5LiN566X5LiA56eN5paw5oOF5Ya177yf5o6S6Zif44CB57yW5Y+36KaB6K6y6aG65bqP77yM55So5o6S5YiX77yb6YCJ5Lq644CB6YCJ54mp5LiN6K6y6aG65bqP77yM55So57uE5ZCI44CC6Zeu5riF6L+Z5LiA5Y+l77yM5YaN6YCJ5YWs5byP44CCIl0sIm1ldGhvZCI6WyLooYznqIvpopjlhYjnlLvnur/mrrXlm77vvJrmiorlh7rlj5HngrnjgIHmlrnlkJHjgIHnm7jpgYfmiJbov73lj4rngrnmoIflh7rmnaXvvIznm7jlkJHnlKjpgJ/luqblkozjgIHlkIzlkJHov73lj4rnlKjpgJ/luqblt67vvIzliJflvI/kuIDmrKHliLDkvY3jgIIiLCLlvoDov5Tpl67popjliIblvIDnrpfvvJrljrvnqIvjgIHov5TnqIvnmoTpgJ/luqblkozml7bpl7TliIbliKvliJfvvIzmnIDlkI7lho3lkIjorqHvvJvlubPlnYfpgJ/luqbnlKjmgLvot6/nqIsgw7cg5oC75pe26Ze077yM57ud5LiN55u05o6l5bmz5Z2H5Lik5Liq6YCf5bqm44CCIiwi5bel56iL6aKY5YWI6LWL5YC85oC76YeP77ya5Y+W5Y2V54us5a6M5oiQ5aSp5pWw55qE5pyA5bCP5YWs5YCN5pWw5L2c5oC76YeP77yM5ZCE5Lq65pWI546HID0g5oC76YePIMO3IOWQhOiHquWkqeaVsO+8jOWQiOS9nOaXtumXtCA9IOaAu+mHjyDDtyDmlYjnjoflkozjgIIiLCLlt6XnqIvkuK3pgJTmnInkurrpgIDlh7rmiJbliqDlhaXml7bvvIzliIbmrrXorqHnrpfvvJrmr4/kuIDmrrXmjInlvZPml7blnKjlnLrnmoTkurrnrpfmlYjnjofvvIzmrrXkuI7mrrXnm7jliqDlh5Hmu6HmgLvph4/jgIIiLCLmjpLliJfnu4TlkIjlhYjlrprpobrluo/vvJrmnInluo/nlKjmjpLliJcgQShuLG0p77yM5peg5bqP55So57uE5ZCIIEMobixtKe+8m+aDheWGteWkjeadguaXtu+8jOWIhuatpeeUqOS5mOazleOAgeWIhuexu+eUqOWKoOazleOAgiIsIuaciemZkOWItuadoeS7tuWFiOWuieaOkuWPl+mZkOWFg+e0oO+8muavlOWmguafkOS6uuW/hemhu+ermeS4pOerr+OAgeS4pOeJqeW/hemhu+ebuOmCu++8iOaNhue7keazle+8ieOAgeS4pOeJqeS4jeiDveebuOmCu++8iOaPkuepuuazle+8ie+8jOWFiOWkhOeQhueJueauiueahO+8jOWJqeS4i+eahOWGjeiHqueUseaOkuOAgiJdLCJleCI6eyJzIjoi5L6L6aKY77ya5LiA6aG55bel56iL77yM55Sy5Y2V54us5YGaIDYg5aSp5a6M5oiQ77yM5LmZ5Y2V54us5YGaIDMg5aSp5a6M5oiQ77yM5Lik5Lq65ZCI5L2c6ZyA6KaB5Yeg5aSp77yfIiwibyI6WyIyIOWkqSIsIjIuNSDlpKkiLCI0IOWkqSIsIjQuNSDlpKkiXSwiYSI6MCwidyI6IuaKiuaAu+mHj+iuvuS4uiA277ya55Sy5pWI546HIDHvvIzkuZnmlYjnjocgMu+8jOWQiOS9nOavj+WkqeWBmiAz77yM6ZyA6KaBIDYgw7cgMyA9IDIg5aSp44CC5rOo5oSP5ZCI5L2c5pe26Ze05LiN5piv5Lik5Lq65pe26Ze055qE5bmz5Z2H5pWw44CCIn0sImV4MiI6eyJzIjoi5L6L6aKY5LqM77ya55Sy44CB5LmZ5Lik5Zyw55u46LedIDI0MCDljYPnsbPvvIzlrqLovabmr4/lsI/ml7booYwgNjAg5Y2D57Gz77yM6LSn6L2m5q+P5bCP5pe26KGMIDQwIOWNg+exs++8jOS4pOi9puWQjOaXtuS7juS4pOWcsOebuOWQkeiAjOihjO+8jOWHoOWwj+aXtuWQjuebuOmBh++8nyIsIm8iOlsiMiDlsI/ml7YiLCIyLjQg5bCP5pe2IiwiMyDlsI/ml7YiLCI0IOWwj+aXtiJdLCJhIjoxLCJ3Ijoi56ys5LiA5q2l6K6k6aKY5Z6L77ya5Lik6L2m55u45ZCR6ICM6KGM5rGC55u46YGH5pe26Ze077yM55So55u45a+56YCf5bqm44CC56ys5LqM5q2l566X6YCf5bqm5ZKM77yaNjAgKyA0MCA9IDEwMCDljYPnsbMv5pe277yM55u45b2T5LqO5LiA6L6G6L2m5LulIDEwMCDljYPnsbMv5pe26LeR5a6MIDI0MCDljYPnsbPjgILnrKzkuInmraXlpZflhazlvI/vvJrml7bpl7QgPSDot6/nqIsgw7cg6YCf5bqm5ZKMID0gMjQwIMO3IDEwMCA9IDIuNCDlsI/ml7bvvIzpgIkgQuOAguazqOaEj+S4jeimgeWIhuWIq+eul+S4pOi9puWQhOi3keWkmuS5heWGjeW5s+Wdh++8jOebuOmBh+mXrumimOeahOmS",
    "peWMmeawuOi/nOaYr+mAn+W6puWSjOOAgiJ9LCJ0cmFwcyI6WyLlubPlnYfpgJ/luqbkuI3mmK/pgJ/luqbnmoTlubPlnYfmlbDvvJrlvoDov5TlubPlnYfpgJ/luqYgPSDmgLvot6/nqIsgw7cg5oC75pe26Ze044CCIiwi5qSN5qCR6Zeu6aKY5YiG5riF5Lik56uv56eN5LiN56eN77ya5Lik56uv6YO956eN77yM5qO15pWwID0g5q615pWwICsgMeOAgiIsIueOr+W9oui3kemBk+WIq+a8j+eul++8muS4pOS6uuWQjOWQkeiAjOihjO+8jOi/veS4iuS4gOasoeetieS6juWkmui3keS4gOaVtOWciO+8m+ebuOWQkeiAjOihjO+8jOebuOmBh+S4gOasoeetieS6juWQiOi3keS4gOaVtOWciOOAgiJdLCJzdW0iOiLooYznqIvmipPnm7jlr7npgJ/luqbvvIjnm7jpgYfnlKjlkozjgIHov73lj4rnlKjlt67vvInvvIzlt6XnqIvlhYjotYvlgLzmgLvph4/msYLmlYjnjofvvIzmjpLliJfnu4TlkIjlhYjpl67pobrluo/jgILkuInkuKrpopjlnovlkITmnInkuIDmiorpkqXljJnvvIzorqTlh7rpopjlnovmr5Tnoaznrpfph43opoHjgIIiLCJxdWl6IjpbeyJzIjoi5LiK5Y2IN+eCue+8jEHjgIFC5biC5bmy6YOo5ZCM5pe25LmY6L2m5YmN5b6A55yB5Z+O5Y+C6KeC5a2m5Lmg77yM5rG96L2m5pe26YCf5Z2H5Li65q+P5bCP5pe2ODDlhazph4zjgILkvYbnlLHkuo7nqoHlj5HnirblhrXvvIxC5biC5bmy6YOo5Zyo6Lev5LiK5YGc55WZ5LqGMuS4quWwj+aXtuOAguacgOe7iO+8jEHluILlubLpg6jkuo7lvZPlpKnkuIrljYg554K55Yiw6L6+55yB5Z+O77ybQuW4guW5sumDqOS6juW9k+WkqeS4i+WNiDPngrnliLDovr7jgILliJnlpoLmnpzku45B5biC5Ye65Y+R77yM6YCU57uP55yB5Z+O5Yiw6L6+QuW4gu+8jOaAu+i3r+eoi+S4uu+8iMKgIMKgIO+8ieWFrOmHjOOAgiIsIm8iOlsiNzIwIiwiNjQwIiwiMzIwIiwiMjgwIl0sImEiOjEsInciOiJBIOW4guW5sumDqCA3IOeCueWHuuWPkeOAgTkg54K55Yiw6L6+77yMMiDlsI/ml7bDlzgwPTE2MCDljYPnsbPvvJtCIOW4guW5sumDqCA3IOeCueWHuuWPkeOAgTE1IOeCueWIsOi+vu+8jOS4remAlOWBnOeVmSAyIOWwj+aXtu+8jOWunumZheihjOmptiA2IOWwj+aXtsOXODA9NDgwIOWNg+exs+OAgue7j+ecgeWfjuS7jiBBIOW4guWIsCBCIOW4guWFsSAxNjArNDgwPTY0MCDljYPnsbPjgILvvIjnnJ/popjmnaXmupDvvJoyMDIxIOW5tOW5v+S4nOecgeiAg++8iSJ9LHsicyI6IuafkOWNleS9jeiBjOW3pemjn+WggumcgOimgeijheS/ru+8jOWPr+S7peS9v+eUqOeUsuOAgeS5meOAgeS4meS4ieS4quijheS/rumYn++8jOeUsumYn+WNleeLrOW3peS9nOmcgDEw5aSp5a6M5oiQ77yM5LmZ6Zif5Y2V54us5bel5L2c6ZyAMTXlpKnlrozmiJDvvIzkuJnpmJ/ljZXni6zlt6XkvZzpnIAzMOWkqeWujOaIkOOAgueUsumYn+ijheS/ruS4gOWkqemcgOimgTEyMDDlhYPvvIzkuZnpmJ/oo4Xkv67kuIDlpKnpnIDopoExMDAw5YWD77yM5LiZ6Zif6KOF5L+u5LiA5aSp6ZyA6KaBODAw5YWD44CC6Iul6K+l5Y2V5L2N6KaB5rGC5ZyoOeWkqeWGheWujOaIkOijheS/ru+8jOWImeivpeWNleS9jeiHs+WwkemcgOimgeS7mOWkmuWwkeWFg+ijheS/rui0ue+8n++8iOS4jei2s+S4gOWkqeaMieS4gOWkqeeul++8ie+8iMKgIMKgIO+8iSIsIm8iOlsiMTIwMDAiLCIxMjYwMCIsIjE1MDAwIiwiMTg2MDAiXSwiYSI6MSwidyI6IuW3peS9nOaAu+mHj+i1i+S4uiAzMO+8mueUsuaViOeOhyAz44CB5LmZIDLjgIHkuJkgMeOAguavj+WujOaIkOS4gOS4quWNleS9jeW3peS9nOmHj++8jOeUsuiKsSA0MDAg5YWD44CB5LmZIDUwMCDlhYPjgIHkuJkgODAwIOWFg++8jOeUsuacgOWIkueul+OAguiuqeeUsuW5sua7oSA5IOWkqeWujOaIkCAyN++8jOi/mOWJqSAz77yM5Zyo5YW25LitIDEg5aSp6K+35LmZ77yIMu+8ieWSjOS4me+8iDHvvInlkIjkvZzooaXpvZDjgILmgLvotLnnlKggMTIwMMOXOSsxMDAwKzgwMD0xMjYwMCDlhYPjgILvvIjnnJ/popjmnaXmupDvvJoyMDIwIOW5tOWxseS4nOmAieiwg++8iSJ9LHsicyI6IjcxMjkzNDg1NuaYr+S4gOS4quWMheWQqzHoh7M55q+P5Liq5pWw5a2X5oGw5aW95LiA5qyh55qE5Lmd5L2N5pWw77yM5a6D5YW35pyJ5Lul5LiL54m55b6B77ya5pWw5a2XMeiHszblnKjlhbbkuK3mmK/ku47lsI/liLDlpKfmjpLliJfnmoTvvIzkvYbmmK/mlbDlrZcx6IezN+S4jeaYr+S7juWwj+WIsOWkp+aOkuWIl+eahOOAguWImeespuWQiOi/meenjeeJueW+geeahOS5neS9jeaVsOWFseacieWkmuWwkeS4qu+8nyIsIm8iOlsiMTIi",
    "LCIzMzYiLCI0MzIiLCI1MDQiXSwiYSI6MiwidyI6IuaVsOWtlyAxIOiHsyA2IOeahOebuOWvuemhuuW6j+WbuuWumu+8jOWPquaciSAxIOenjeaOkuazleOAguaKiiA3IOaPkuWFpSA2IOS4quaVsOWtl+W9ouaIkOeahCA3IOS4quepuuS9je+8muiLpeaPkuWcqCA2IOeahOWQjumdou+8jDEg6IezIDcg5bCx5oiQ5Li66YCS5aKe77yM5LiN5ZCI6KaB5rGC77yM5omA5Lul5pyJIDYg56eN77yb5YaN5o+S5YWlIDgg5pyJIDgg5Liq56m65L2N77yM5o+S5YWlIDkg5pyJIDkg5Liq56m65L2N44CC5YWxIDHDlzbDlzjDlzk9NDMyIOS4quOAgu+8iOecn+mimOadpea6kO+8mjIwMjMg5bm05YaF6JKZ5Y+k55yB6ICD77yJIn0seyJzIjoi5Zyo5LiA5qyh5oq95aWW5rS75Yqo5Lit77yM6KaB5oqKMTjkuKrlpZblk4HliIbmiJDmlbDph4/kuI3nrYnnmoQ05Lu95ZCE6Ieq5pS+6L+b5LiN5ZCM55qE5oq95aWW566x44CC5YiZ5LiA5Liq5oq95aWW566x5pyA5aSa5Y+v5Lul5pS+77yI77yJ5Liq5aWW5ZOB44CCIiwibyI6WyI2IiwiOCIsIjEyIiwiMTUiXSwiYSI6MiwidyI6IuimgeiuqeS4gOS4quaKveWllueuseaUvuW+l+acgOWkmu+8jOWFtuS9mSAzIOS4quWwseimgeWwvemHj+WwkeOAgeS4lOaVsOmHj+S6kuS4jeebuOetie+8jOacgOWwkeWIhuWIq+aYryAx44CBMuOAgTMg5Liq44CC6L+Z5Liq566x5a2Q5pyA5aSa5pS+IDE44oiSMeKIkjLiiJIzPTEyIOS4quOAguaKiuWFtuS9memHj+WOi+WIsOaegeerr++8jOaYr+i/meexu+acgOWAvOmimOeahOagh+WHhuaJk+azleOAgu+8iOecn+mimOadpea6kO+8mjIwMTUg5bm05bm/5Lic55yB6ICD77yJIn0seyJzIjoi5p+Q5Lq66KaB5LuOQeW4gue7j0LluILliLBD5biC77yM5LuOQeW4guWIsELluILnmoTliJfovabku47ml6nkuIo454K56LW35q+PMzDliIbpkp/kuIDnj63vvIzlhajnqIvooYzpqbbkuIDlsI/ml7bvvJvku45C5biC5YiwQ+W4gueahOWIl+i9puS7juaXqeS4ijnngrnotbfmr480MOWIhumSn+S4gOePre+8jOWFqOeoi+ihjOmptjHlsI/ml7YzMOWIhumSn++8m+WcqELluILngavovabnq5nmjaLkuZjpnIDnlKjml7YxNeWIhumSn+OAguWmguaenOaDs+WcqOWHuuWPkeW9k+WkqeS4reWNiDEy54K55YmN5Yiw6L6+Q+W4gu+8jOmXruS7luacieWHoOenjeS4jeWQjOeahOS5mOi9puaWueW8j++8miIsIm8iOlsiMyIsIjIiLCI1IiwiNCJdLCJhIjozLCJ3Ijoi5LuOIEIg5biC5Ye65Y+R44CB6IO95ZyoIDEyIOeCueWJjeWIsOi+viBDIOW4gu+8iOi9pueoiyAxLjUg5bCP5pe277yJ55qE5Y+q5pyJIDk6NDAg5ZKMIDEwOjIwIOS4pOePreOAguS5mCA4OjAwIOeahOi9piA5OjAwIOWIsCBCIOW4gu+8jOaNouS5mOWQjiA5OjE1IOWwsee7qu+8jOS4pOePremDveiDvei1tuS4iu+8jDIg56eN77yb5LmYIDg6MzAg55qE6L2mIDk6MzAg5Yiw77yMOTo0NSDlsLHnu6rvvIzlj6rog73otbYgMTA6MjDvvIwxIOenje+8m+S5mCA5OjAwIOeahOi9piAxMDowMCDliLDvvIwxMDoxNSDlsLHnu6rvvIzkuZ/og73otbYgMTA6MjDvvIwxIOenjeOAguWFsSA0IOenjeOAgu+8iOecn+mimOadpea6kO+8mjIwMTQg5bm05bGx5Lic55yB6ICD77yJIn1dfSx7ImlkIjoiTDkiLCJtb2QiOiLotYTmlpnliIbmnpAiLCJ0aXRsZSI6IuWinumVv+eOh+S4juWinumVv+mHjyIsIm1pbnMiOjUwLCJyZWFsIjpmYWxzZSwiZGF0YSI6IuOAkOadkOaWmeOAkTIwMjMg5bm05p+Q55yB5Zyw5Yy655Sf5Lqn5oC75YC877yIR0RQ77yJNDYwMDAg5Lq/5YWD77yM5ZCM5q+U5aKe6ZW/IDYuMCXjgILlhbbkuK3vvJrnrKzkuIDkuqfkuJogMzAwMCDkur/lhYPvvIzlop7plb8gNC4wJe+8m+esrOS6jOS6p+S4miAxOTAwMCDkur/lhYPvvIzlop7plb8gNi41Je+8m+esrOS4ieS6p+S4miAyNDAwMCDkur/lhYPvvIzlop7plb8gNS44JeOAgiIsImludHJvIjpbIui1hOaWmeWIhuaekOaYr+ihjOa1i+mHjOacgOiDvemdoOe7g+S5oOaPkOWIhueahOS4gOWdl++8muWFrOW8j+S4jeWkmu+8jOmavuWcqOivu+aVsOW/q+OAgeeul+W+l+W3p+OAgui/meS4gOivvuWFiOaJk+acgOaguOW/g+eahOWcsOWfuuKAlOKAlOeOsOacn+OAgeWfuuacn+OAgeWinumVv+mHj+OAgeWinumVv+eOh+Wbm+S4qumHj+eahOS6kuebuOaNoueul++8jOWQjumdouaJgOaciei1hOaWmemimOmDveW7uueri+WcqOi/meWbm+S4qumHj+S4iuOAgiIsIueUqOS4gOS4queUn+a0u+S+i+WtkOivtOa4heWbm+S4qumHj++8muWOu+W5tOW3pei1hCA4MDAwIOWFg++8iOWfuuacn+mHj++8jOWw",
    "seaYr+avlOi+g+eahOi1t+eCue+8ie+8jOS7iuW5tCA4ODAwIOWFg++8iOeOsOacn+mHj++8ie+8jOWkmuS6hiA4MDAg5YWD77yI5aKe6ZW/6YeP77yJ77yM5rao5bmFIDgwMCDDtyA4MDAwID0gMTAl77yI5aKe6ZW/546H77yJ44CC5Lu75L2V6LWE5paZ6aKY77yM5YWI5oqK5p2Q5paZ6YeM55qE5pWw5a+55Y+35YWl5bqn5oiQ6L+Z5Zub5Liq6YeP77yM5YaN5Yaz5a6a55So5ZOq5Liq5YWs5byP44CCIiwi6ICD6K+V6YeM5pyA5bi46KeB55qE5LiJ56eN6Zeu5rOV77ya57uZ546w5pyf5ZKM5aKe6ZW/546H77yM5rGC5Z+65pyf77yI5b6A5Zue5o6o5LiA5bm077yJ77yb57uZ546w5pyf5ZKM5aKe6ZW/546H77yM5rGC5aKe6ZW/6YeP77yI5aSa5Ye65p2l55qE6YKj6YOo5YiG77yJ77yb57uZ5Lik5Liq546w5pyf5ZKM5ZCE6Ieq5aKe6YCf77yM5q+U6L6D5aKe6ZW/6YeP5aSn5bCP44CC6L+Z5LiA6K++5bCx5piv5oqK6L+Z5LiJ56eN6Zeu5rOV57uD54af44CCIiwi5YWI5o+Q6YaS5LiA5Liq6LSv56m/5YWo5qih5Z2X55qE57qq5b6L77ya5aKe6ZW/546H55qE5YiG5q+N5rC46L+c5piv5Z+65pyf44CC5Yeh5piv5ou/546w5pyf55u05o6l5LmY5aKe6ZW/546H55qE77yM6YO95piv5Zyo57uZ6ZSZ6K+v6YCJ6aG56YCB5YiG44CCIl0sIm1ldGhvZCI6WyLlhYjlr7nlj7flhaXluqfvvJror7vliLDmr4/kuKrmlbDmja7vvIzlhYjliKTmlq3lroPmmK/njrDmnJ/ov5jmmK/ln7rmnJ/jgIHmmK/ph4/ov5jmmK/njofvvIzlv4Pph4zmoIfmuIXmpZrvvIzlho3liqjnrJTorqHnrpfjgIIiLCLmsYLln7rmnJ/nlKjpmaTms5XvvJrln7rmnJ8gPSDnjrDmnJ8gw7fvvIgxICsg5aKe6ZW/546H77yJ77yb5LiL6ZmN5pe25pivIMO377yIMSDiiJIg5LiL6ZmN546H77yJ44CC5pa55ZCR6K6w54mi77ya5b6A6L+H5Y675o6o55So6Zmk77yM5b6A5bCG5p2l5o6o55So5LmY44CCIiwi5rGC5aKe6ZW/6YeP55So5YWs5byP77ya5aKe6ZW/6YePID0g546w5pyfIMOXIHIgw7fvvIgxICsgcu+8ieOAgnIg5piv5bi46KeB5YiG5pWw5pe25YWI5o2i566X77yIMTAlID0gMS8xMO+8jOWinumVv+mHj+WwseaYr+eOsOacn+eahCAxLzEx77yJ77yM6IO95Y+j566X57ud5LiN5YiX56uW5byP44CCIiwi5q+U6L6D5aKe6ZW/6YeP55yL5Lik5aS077ya5aKe6ZW/6YeP57qm562J5LqO546w5pyfIMOXIOWinumVv+eOh++8jOeOsOacn+Wkp+S4lOWinumAn+S4jeS9jueahO+8jOWinumVv+mHj+mAmuW4uOabtOWkp++8m+S4pOiAheS4gOS4quWkp+S4gOS4quWwj++8jOWGjeWKqOaJi+S8sOeul+OAgiIsIuS8sOeul+WFiOeci+mAiemhue+8mumAiemhuemmluS9jeS4jeWQjO+8jOebtOaOpeS8sOWIsOmmluS9je+8m+mmluS9jeebuOWQjOWGjeWkmueul+S4gOS9jeOAgui1hOaWmeWIhuaekOaLvOeahOaYr+mAn+W6pu+8jOS4jeaYr+eyvuW6puOAgiJdLCJleCI6eyJzIjoi5L6L6aKY77ya5p+Q5biCIDIwMjMg5bm06LSi5pS/5pS25YWlIDg1MCDkur/lhYPvvIzlkIzmr5Tlop7plb8gNi4yNSXjgILor6XluIIgMjAyMiDlubTotKLmlL/mlLblhaXnuqbkuLrlpJrlsJHkur/lhYPvvJ8iLCJvIjpbIjc4MCDkur/lhYMiLCI4MDAg5Lq/5YWDIiwiODIwIOS6v+WFgyIsIjkwMCDkur/lhYMiXSwiYSI6MSwidyI6IuWfuuacnyA9IOeOsOacnyDDtyAoMSArIHIpID0gODUwIMO3IDEuMDYyNSA9IDgwMCDkur/lhYPjgII2LjI1JSDmgbDlpb3mmK8gMS8xNu+8jDg1MCDDtyAoMTcvMTYpID0gODUwIMOXIDE2LzE3ID0gODAw77yM6IO95Y+j566X5bCx5Yir56Gs6Zmk44CCIn0sImV4MiI6eyJzIjoi5L6L6aKY5LqM77ya5p+Q5LyB5LiaIDIwMjMg5bm05Yip5ramIDU1MCDkuIflhYPvvIzlkIzmr5Tlop7plb8gMTAl44CC6K+l5LyB5LiaIDIwMjIg5bm05Yip5ram5piv5aSa5bCR5LiH5YWD77yfIiwibyI6WyI0OTUg5LiH5YWDIiwiNTAwIOS4h+WFgyIsIjUwNSDkuIflhYMiLCI2MDUg5LiH5YWDIl0sImEiOjEsInciOiLnrKzkuIDmraXlr7nlj7flhaXluqfvvJo1NTAg5LiH5piv546w5pyf6YeP77yMMTAlIOaYr+WinumVv+eOh++8jOaxgueahOaYr+Wfuuacn+mHj+OAguesrOS6jOatpeWll+WFrOW8j++8muWfuuacnyA9IOeOsOacnyDDt++8iDEgKyBy77yJPSA1NTAgw7cgMS4xID0gNTAwIOS4h+WFg+OAguesrOS4ieatpeW3p+eul++8muWinumVvyAxMCUg55u45b2T5LqO546w5pyf5piv5Z+65pyf55qEIDExLzEw77yM5Z+65pyf5bCx5piv546w5pyf55qEIDEwLzEx77yMNTUwIMOXIDEwLzExID0gNTAw",
    "77yM6IO957qm5YiG5bCx5Yir56Gs6Zmk44CC6YCJ6aG56YeMIDYwNSDmmK/lj43nnYDkuZggMS4xIOeahOe7k+aenO+8jOaYr+e7meW8hOWPjeaWueWQkeeahOS6uuWHhuWkh+eahOOAgumAiSBC44CCIn0sInRyYXBzIjpbIuaxguWinumVv+mHj+aXtuWIq+aLv+eOsOacn+ebtOaOpeS5mOWinumVv+eOh+KAlOKAlOmCo+aYr+aLv+eOsOacn+W9k+Wfuuacn++8jOaYr+i1hOaWmeWIhuaekOesrOS4gOWkp+WdkeOAgiIsIumAiemhueW3rui3neWkp+aXtueUqOS8sOeul++8muWFiOeci+mmluS9jeaVsOWtl+WSjOmHj+e6p++8jOWIq+S4gOS4iuadpeWwseeyvueul+OAgiIsIuOAjOWinumVv+S6huWHoOWAjeOAjeWSjOOAjOaYr+WHoOWAjeOAjeW3ruS4gOS4qiAx77ya5aKe6ZW/IDIg5YCN562J5LqO5Y+Y5oiQ5Y6f5p2l55qEIDMg5YCN77yM6K+76aKY5pe25YWI5oqK6L+Z5Y+l6K+d57+76K+R5oiQ5YCN5pWw5YaN566X44CCIl0sInN1bSI6Iui1hOaWmeWIhuaekOWFiOWIhua4heeOsOacn+OAgeWfuuacn+OAgeWinumVv+mHj+OAgeWinumVv+eOh++8muW+gOi/h+WOu+aOqOeUqOmZpOazle+8jOaxguWinumVv+mHj+eUqOeOsOacnyDDlyByIMO377yIMSArIHLvvInvvIzlop7plb/njofnmoTliIbmr43msLjov5zmmK/ln7rmnJ/jgILlm5vkuKrph4/lr7nlj7flhaXluqfvvIzlhazlvI/oh6rnhLblsLHpgInlr7nkuobjgIIiLCJxdWl6IjpbeyJzIjoiMjAyMiDlubTor6XnnIEgR0RQIOe6puS4uuWkmuWwkeS4h+S6v+WFg++8nyIsIm8iOlsiNC4wNSDkuIfkur/lhYMiLCI0LjI1IOS4h+S6v+WFgyIsIjQuMzQg5LiH5Lq/5YWDIiwiNC41MiDkuIfkur/lhYMiXSwiYSI6MiwidyI6IuWfuuacnyA9IDQ2MDAwIMO3IDEuMDYg4omIIDQzMzk2IOS6v+WFgyDiiYggNC4zNCDkuIfkur/lhYPjgIIifSx7InMiOiIyMDIzIOW5tOesrOS6jOS6p+S4muavlCAyMDIyIOW5tOWinuWKoOe6puWkmuWwkeS6v+WFg++8nyIsIm8iOlsiMTA1MCDkur/lhYMiLCIxMTYwIOS6v+WFgyIsIjEyMzUg5Lq/5YWDIiwiMTM0MCDkur/lhYMiXSwiYSI6MSwidyI6IuWinumVv+mHjyA9IOeOsOacnyDDlyByIMO3ICgxICsgcikgPSAxOTAwMCDDlyA2LjUlIMO3IDEuMDY1IOKJiCAxMTYwIOS6v+WFg+OAgjEyMzUg5pivIDE5MDAwIMOXIDYuNSUg55qE57uT5p6c77yM6ZSZ5Zyo5ou/546w5pyf5b2T5Z+65pyf44CCIn0seyJzIjoiMjAyMyDlubTkuInkuKrkuqfkuJrkuK3vvIzlop7plb/ph4/mnIDlpKfnmoTmmK/vvJoiLCJvIjpbIuesrOS4gOS6p+S4miIsIuesrOS6jOS6p+S4miIsIuesrOS4ieS6p+S4miIsIuaXoOazleavlOi+gyJdLCJhIjoyLCJ3Ijoi5Lyw566X5aKe6ZW/6YePIOKJiCDnjrDmnJ8gw5cgcsO3KDErcinvvJrnrKzkuIDkuqfkuJrnuqYgMTE1IOS6v+WFg++8jOesrOS6jOS6p+S4mue6piAxMTYwIOS6v+WFg++8jOesrOS4ieS6p+S4mue6piAyNDAwMCDDlyA1LjglIMO3IDEuMDU4IOKJiCAxMzE2IOS6v+WFg+OAguesrOS4ieS6p+S4mueOsOacn+acgOWkp+OAgeWinumAn+S5n+S4jeS9ju+8jOWinumVv+mHj+acgOWkp+OAguWPqueci+WinumAn+S8muivr+mAieesrOS6jOS6p+S4muOAgiJ9LHsicyI6IuiLpSAyMDI0IOW5tOesrOS4ieS6p+S4muS/neaMgSA1LjglIOeahOWinumAn++8jDIwMjQg5bm056ys5LiJ5Lqn5Lia5Lqn5YC857qm5Li65aSa5bCR5Lq/5YWD77yfIiwibyI6WyIyNDYwMCDkur/lhYMiLCIyNTAwMCDkur/lhYMiLCIyNTIwMCDkur/lhYMiLCIyNTM5MiDkur/lhYMiXSwiYSI6MywidyI6IuS4i+S4gOacnyA9IOeOsOacnyDDlyAoMSArIHIpID0gMjQwMDAgw5cgMS4wNTggPSAyNTM5MiDkur/lhYPjgIIifSx7InMiOiIyMDIyIOW5tOesrOS6jOS6p+S4muWNoOivpeecgSBHRFAg55qE5q+U6YeN57qm5Li677yaIiwibyI6WyIzOS41JSIsIjQxLjElIiwiNDEuMyUiLCI0My4wJSJdLCJhIjoxLCJ3Ijoi5Z+65pyf56ys5LqM5Lqn5LiaID0gMTkwMDAgw7cgMS4wNjUg4omIIDE3ODQwIOS6v+WFg++8m+WfuuacnyBHRFAg4omIIDQzMzk2IOS6v+WFg++8m+avlOmHjSDiiYggMTc4NDAgw7cgNDMzOTYg4omIIDQxLjEl44CCNDEuMyUg5pivIDIwMjMg5bm055qE546w5pyf5q+U6YeN77yIMTkwMDAgw7cgNDYwMDDvvInvvIzmmK/mnKzpopjmnIDlpKfnmoTlnZHjgIIifV19LHsiaWQiOiJMMTAiLCJtb2QiOiLotYTmlpnliIbmnpAiLCJ0aXRsZSI6IuavlOmHjeOAgeW5s+Wdh+aVsOS4juWAjeaVsCIsIm1pbnMiOjUwLCJyZWFsIjpmYWxzZSwiZGF0YSI6IuOAkOad",
    "kOaWmeOAkeafkOW4giAyMDIzIOW5tOi/m+WHuuWPo+aAu+minSA4MDAwIOS6v+WFg++8jOWFtuS4reWHuuWPoyA0NjAwIOS6v+WFg++8jOWQjOavlOWinumVvyA4Je+8m+i/m+WPoyAzNDAwIOS6v+WFg++8jOWQjOavlOWinumVvyAyJeOAgiIsImludHJvIjpbIui/meS4gOivvuaYr+S4ieS4quS6suaImuamguW/te+8muavlOmHjeaYr+mDqOWIhuWNoOaVtOS9k+eahOavlOS+i++8jOW5s+Wdh+aVsOaYr+aAu+mHj+W5s+aRiuWIsOavj+S7ve+8jOWAjeaVsOaYr+S4pOS4qumHj+ebuOmZpOeahOWVhuOAguWug+S7rOeahOWFseWQjOeCueaYr+mDveemu+S4jeW8gOmZpOazle+8jOWMuuWIq+WPquWcqOiwgemZpOS7peiwgeOAgiIsIuWFiOivtOavlOmHje+8muWHuuWPo+mineWNoOi/m+WHuuWPo+aAu+mineeahOavlOmHje+8jOWwseaYr+WHuuWPo+minSDDtyDov5vlh7rlj6PmgLvpop3jgILliKTmlq3mr5Tph43mr5TljrvlubTljYfov5jmmK/pmY3vvIzmnInkuKrkuI3nlKjnrpfnmoTnqo3pl6jvvJrlj6rnnIvlop7pgJ/igJTigJTpg6jliIbnmoTlop7pgJ/mr5TmlbTkvZPlv6vvvIzmr5Tph43lsLHljYfvvJvmr5TmlbTkvZPmhaLvvIzmr5Tph43lsLHpmY3jgIIiLCLlubPlnYfmlbDopoHliIbmuIXliIblrZDliIbmr43vvJrkurrlnYfmlLblhaUgPSDmgLvmlLblhaUgw7cg5Lq65pWw77yM5Lqp5LqnID0g5oC75Lqn6YePIMO3IOS6qeaVsOOAgumimOebrumXruW5s+Wdh+aVsOeahOWinumAn+aXtu+8jOWQjOagt+eci+WIhuWtkOWSjOWIhuavjeiwgea2qOW+l+W/q+OAgiIsIuWAjeaVsOacgOWuueaYk+agveWcqOivreiogOS4iu+8muOAjEEg5pivIEIg55qEIDMg5YCN44CN5pivIEEgPSAzQu+8m+OAjEEg5q+UIEIg5aSaIDIg5YCN44CN5Lmf5pivIEEgPSAzQuOAguWkmuWHoOWAjeimgeWKoCAx77yM5piv5Yeg5YCN55u05o6l6Zmk77yM6K+76aKY5pe25YWI5oqK6L+Z5Y+l6K+d57+76K+R5a+544CCIl0sIm1ldGhvZCI6WyLmr5Tph43popjlhYjorqTpg6jliIblkozmlbTkvZPvvJrosIHljaDosIHnmoTmr5Tph43vvIzosIHlsLHmmK/liIblrZDjgIHosIHlsLHmmK/liIbmr43vvIzorqTlj43kuobmlbTpopjnmobplJnjgIIiLCLliKTmlq3mr5Tph43ljYfpmY3lj6rnnIvlop7pgJ/vvJrpg6jliIblop7pgJ/lpKfkuo7mlbTkvZPlop7pgJ/liJnljYfjgIHlsI/kuo7liJnpmY3vvIzkuI3nlKjmiormr5Tph43nrpflh7rmnaXvvIzog73nnIHkuIDljYrml7bpl7TjgIIiLCLmsYLln7rmnJ/mr5Tph43kuKTmraXotbDvvJrpg6jliIblkozmlbTkvZPlhYjlkIToh6rov5jljp/miJDln7rmnJ/vvIjlkITpmaTku6Xoh6rlt7HnmoQgMSArIOWinumAn++8ie+8jOWGjeebuOmZpO+8jOWPqui/mOWOn+S4gOS4quaYr+W4uOingemUmeazleOAgiIsIueZvuWIhueCueWNleeLrOiusOi0pu+8muavlOmHjeS7jiA0MCUg5YiwIDQyJe+8jOaYr+S4iuWNhyAyIOS4queZvuWIhueCue+8m+mXruS4iuWNh+S6hueZvuWIhuS5i+WHoO+8jOaJjeaYryAyIMO3IDQwID0gNSXvvIzkuKTnp43pl67ms5XnrZTmoYjlrozlhajkuI3lkIzjgIIiLCLlubPlnYfmlbDpopjlhYjov5jljp/mgLvph4/vvJrlt7Lnn6XlubPlnYfmlbDlkozku73mlbDvvIzlhYjkuZjlh7rmgLvph4/vvIzlho3lop7lh4/jgIHlho3lubPmkYrvvIzmr5TpgJDkuKrlh5HmlbDnqLPlvpflpJrjgIIiLCLlgI3mlbDpopjlhYjnv7vor5HvvJrmiorjgIzmmK/lh6DlgI3jgIHlpJrlh6DlgI3jgIHnv7vlh6DnlarjgI3nu5/kuIDnv7vor5HmiJAgQSDDtyBCIOetieS6juWHoO+8jOWGjeWvueeFp+mAiemhueOAgue/u+S4gOeVquaYr+WPmOaIkCAyIOWAje+8jOe/u+S4pOeVquaYryA0IOWAjeOAgiJdLCJleCI6eyJzIjoi5L6L6aKY77ya5p+Q5qCh5LuK5bm05oub55SfIDEyMDAg5Lq677yM5YW25Lit5aWz55SfIDU0MCDkurrjgILlpbPnlJ/ljaDmi5vnlJ/mgLvmlbDnmoTmr5Tph43mmK/lpJrlsJHvvJ8iLCJvIjpbIjQwJSIsIjQ1JSIsIjUwJSIsIjU1JSJdLCJhIjoxLCJ3Ijoi5q+U6YeNID0gNTQwIMO3IDEyMDAgPSA0NSXjgILotYTmlpnliIbmnpDnmoTmr5Tph43popjlhYjmiorpg6jliIblkozmlbTkvZPorqTlh4bvvIzlho3lgZrpmaTms5XjgIIifSwiZXgyIjp7InMiOiLkvovpopjkuozvvJrmn5Dovabpl7TliY0gNSDlpKnlubPlnYfmr4/lpKnnlJ/kuqcgODAg5Lu26Zu25Lu277yM56ysIDYg5aSp55Sf5Lqn5LqGIDExMCDku7bjgILov5kgNiDlpKnlubPlnYfmr4/lpKnnlJ/kuqflpJrlsJHku7bvvJ8i",
    "LCJvIjpbIjgwIOS7tiIsIjgzIOS7tiIsIjg1IOS7tiIsIjkwIOS7tiJdLCJhIjoyLCJ3Ijoi56ys5LiA5q2l6L+Y5Y6f5oC76YeP77ya5YmNIDUg5aSp5oC76YePID0gODAgw5cgNSA9IDQwMCDku7bjgILnrKzkuozmraXlkIjlubblho3lubPmkYrvvJrvvIg0MDAgKyAxMTDvvInDtyA2ID0gNTEwIMO3IDYgPSA4NSDku7bvvIzpgIkgQ+OAguazqOaEj+S4jeiDveaKiiA4MCDlkowgMTEwIOebtOaOpeW5s+Wdh+aIkCA5NeKAlOKAlOWJjSA1IOWkqeeahOW5s+Wdh+aVsOiDjOWQjuaYryA1IOWkqeeahOWIhumHj++8jOadg+mHjeS4jeS4gOagt+OAguWHoeaYr+WQiOW5tuW5s+Wdh+aVsO+8jOWFiOi/mOWOn+WQhOiHquaAu+mHj+WGjeebuOWKoOOAgiJ9LCJ0cmFwcyI6WyLmr5Tph43lj5jljJbnmoTnmb7liIbngrnlkoznmb7liIbmlbDmmK/kuKTlm57kuovvvJrku44gNDAlIOWIsCA0MiUg5piv5LiK5Y2HIDIg5Liq55m+5YiG54K577yM5LiN5piv5LiK5Y2HIDIl44CCIiwi5rGC5Z+65pyf5q+U6YeN5pe277yM6YOo5YiG5ZKM5pW05L2T6YO96KaB5YWI6Zmk5Lul5ZCE6Ieq55qEICgxICsg5aKe6YCfKe+8jOS4jeiDveWPqui/mOWOn+S4gOmDqOWIhuOAgiIsIuW5s+Wdh+aVsOeahOWIhuavjeWIq+iupOmUme+8muS6uuWdh+eci+S6uuaVsOOAgeS6qeS6p+eci+S6qeaVsOOAgei9puWdh+eci+i9pui+huaVsO+8jOadkOaWmemHjOe7meeahOaAu+aVsOS4jeS4gOWumuaYr+WIhuavjeOAgiJdLCJzdW0iOiLmr5Tph43jgIHlubPlnYfmlbDjgIHlgI3mlbDpg73mmK/pmaTms5XvvIzlhbPplK7mmK/orqTlh4bosIHpmaTku6XosIHjgILmr5Tph43ljYfpmY3nnIvlop7pgJ/vvIzln7rmnJ/mr5Tph43kuKTovrnpg73ov5jljp/vvIzlubPlnYfmlbDlhYjov5jljp/mgLvph4/vvIzlgI3mlbDlhYjmiorjgIzlpJrlh6DlgI3jgI3nv7vor5HmiJDjgIzmmK/lh6DlgI3jgI3jgIIiLCJxdWl6IjpbeyJzIjoiMjAyMyDlubTor6XluILlh7rlj6Ppop3ljaDov5vlh7rlj6PmgLvpop3nmoTmr5Tph43kuLrvvJoiLCJvIjpbIjQyLjUlIiwiNTUlIiwiNTcuNSUiLCI2MCUiXSwiYSI6MiwidyI6IuavlOmHjSA9IDQ2MDAgw7cgODAwMCA9IDU3LjUl44CCNDIuNSUg5piv6L+b5Y+j55qE5q+U6YeN44CCIn0seyJzIjoi5LiOIDIwMjIg5bm055u45q+U77yMMjAyMyDlubTor6XluILlh7rlj6Ppop3ljaDov5vlh7rlj6PmgLvpop3nmoTmr5Tph43mmK/ljYfov5jmmK/pmY3vvJ8iLCJvIjpbIuS4iuWNhyIsIuS4i+mZjSIsIuS4jeWPmCIsIuaXoOazleWIpOaWrSJdLCJhIjowLCJ3Ijoi5pW05L2T5aKe6YCf5piv5Ye65Y+jIDglIOS4jui/m+WPoyAyJSDnmoTliqDmnYPvvIzlv4XnhLblnKggMiUg5LiOIDglIOS5i+mXtO+8jOWwj+S6juWHuuWPo+eahCA4JeOAgumDqOWIhuWinumAn+Wkp+S6juaVtOS9k+WinumAn++8jOavlOmHjeS4iuWNh+OAgiJ9LHsicyI6IjIwMjIg5bm06K+l5biC5Ye65Y+j6aKd57qm5Li65aSa5bCR5Lq/5YWD77yfIiwibyI6WyI0MDUwIOS6v+WFgyIsIjQyNTkg5Lq/5YWDIiwiNDQ1MCDkur/lhYMiLCI0NjAwIOS6v+WFgyJdLCJhIjoxLCJ3Ijoi5Z+65pyfID0gNDYwMCDDtyAxLjA4IOKJiCA0MjU5IOS6v+WFg+OAgiJ9LHsicyI6IjIwMjMg5bm06K+l5biC5Ye65Y+j6aKd57qm5piv6L+b5Y+j6aKd55qE5aSa5bCR5YCN77yfIiwibyI6WyIxLjM1IOWAjSIsIjEuNTMg5YCNIiwiMC43NCDlgI0iLCIyLjM1IOWAjSJdLCJhIjowLCJ3IjoiNDYwMCDDtyAzNDAwIOKJiCAxLjM1IOWAjeOAgumXruOAjOWkmuWHoOWAjeOAjeaXtuaJjemcgOimgeWGjeWHjyAx77yM5pys6aKY6Zeu44CM5piv5Yeg5YCN44CN77yM55u05o6l55u46Zmk44CCIn0seyJzIjoi5p+Q54+tIDUg5ZCN5ZCM5a2m55qE5bmz5Z2H5YiG5pivIDgyIOWIhu+8jOWFtuS4rSA0IOWQjeWQjOWtpueahOWIhuaVsOWIhuWIq+aYryA3OOOAgTg144CBOTDjgIE3OSDliIbjgILnrKwgNSDlkI3lkIzlrabnmoTliIbmlbDmmK/vvJoiLCJvIjpbIjcyIOWIhiIsIjc0IOWIhiIsIjc2IOWIhiIsIjc4IOWIhiJdLCJhIjozLCJ3Ijoi5oC75YiGID0gODIgw5cgNSA9IDQxMCDliIbvvJvlt7Lnn6Xlm5vkurrlkIjorqEgNzggKyA4NSArIDkwICsgNzkgPSAzMzIg5YiG77yb56ysIDUg5ZCNID0gNDEwIOKIkiAzMzIgPSA3OCDliIbjgILlubPlnYfmlbDpopjlhYjov5jljp/mgLvph4/jgIIifV19LHsiaWQiOiJMMTEiLCJtb2QiOiLluLjor4bliKTmlq0iLCJ0aXRsZSI6IuazleW+i+W4uOivhiDCtyDlrqrms5XkuI7m",
    "sJHms5UiLCJtaW5zIjo0NSwicmVhbCI6dHJ1ZSwiaW50cm8iOlsi5bi46K+G5Yik5pat55qE54m554K55piv6IyD5Zu05bm/44CB5rKh5rOV5YWo6IOM77yM5aSH6ICD562W55Wl5piv5oqT6auY6aKR77ya5q+P5bm05Y+N5aSN6ICD55qE5bCx6YKj5LmI5Yeg5Y2B5Liq54K577yM5rOV5b6L6YOo5YiG5bCk5YW25piv5a6q5rOV5ZKM5rCR5rOV55qE5Yeg5Liq5qC45b+D5qaC5b+177yM5Yeg5LmO6YCi6ICD5b+F5Ye644CC6L+Z5LiA6K++5YWI5oqK5pyA56iz55qE5YiG5pWw5ou/5L2P44CCIiwi5YWI5oqK5rOV5b6L55qE5aSn5qGG5p625pCt6LW35p2l77ya5a6q5rOV5piv5qC55pys5rOV77yM6KeE5a6a5Zu95a625Yi25bqm5ZKM5YWs5rCR5Z+65pys5p2D5Yip77yM5rOV5b6L5pWI5Yqb5pyA6auY44CC5rCR5rOV566h55qE5piv5bmz562J5Li75L2T5LmL6Ze055qE5LqL4oCU4oCU5Lmw5Y2W44CB5YCf6ZKx44CB5L615p2D44CB5ama5ae75a625bqt77yM5qC45b+D5piv5L+d5oqk5Liq5Lq65p2D5Yip44CC5YiR5rOV566h54qv572q5ZKM5YiR572a77yM6KGM5pS/5rOV566h5pS/5bqc5ZKM6ICB55m+5aeT5LmL6Ze055qE5YWz57O744CC5YGa6aKY5pe25YWI5Yik5pat6L+Z6YGT6aKY5Zyo5ZOq5Liq6YOo6Zeo5rOV6YeM77yM562U5qGI6IyD5Zu056uL5Yi757yp5bCP44CCIiwi5rCR5rOV6YeM5pyA54ix6ICD55qE5piv5rCR5LqL6KGM5Li66IO95Yqb77ya5LiA5Liq5Lq66IO95LiN6IO954us56uL5YGa5rOV5b6L5LiK55qE5Yaz5a6a44CC5LiN5ruhIDgg5ZGo5bKB55qE5a2p5a2Q5piv5peg5rCR5LqL6KGM5Li66IO95Yqb5Lq677yM5YGa55qE5LqL6KaB55Sx54i25q+N5Luj55CG77ybOCDliLAgMTgg5bKB5piv6ZmQ5Yi25rCR5LqL6KGM5Li66IO95Yqb5Lq677yM5bCP5LqL5Y+v5Lul6Ieq5bex5YGa77yM5aSn5LqL6KaB54i25q+N5ZCM5oSP5oiW6L+96K6k77ybMTgg5bKB5oiQ5bm077yI5oiWIDE2IOWygeS7peS4iumdoOiHquW3seWKs+WKqOaUtuWFpeeUn+a0u+eahO+8ieaYr+WujOWFqOawkeS6i+ihjOS4uuiDveWKm+S6uu+8jOiHquW3sei0n+i0o+OAgiIsIui/meS4gOivvueahOaWueazleS4jemdoOiDjOazleadoe+8jOmdoOaKk+mZkOWumuivjeWSjOS4u+S9k++8mumimOebrumHjOWHuueOsOOAjOagueacrOOAgeacgOmrmOOAgeesrOS4gOOAjei/meexu+ivje+8jOW+gOW+gOWwseaYr+iAg+eCueacrOi6q+OAgiJdLCJtZXRob2QiOlsi5YWI5a6a6YOo6Zeo5rOV77ya6aKY5bmy6K6y5Zu95a625Yi25bqm44CB6YCJ5Li+44CB5p2D5Yip5LmJ5Yqh55qE5b2S5a6q5rOV77yb6K6y5ZCI5ZCM44CB5L615p2D44CB5bm06b6E5pWI5Yqb55qE5b2S5rCR5rOV77yb6K6y5aSE572a56eN57G755qE77yM5YWI5YiG5YiR572a6L+Y5piv6KGM5pS/5aSE572a44CCIiwi5oqT6ZmQ5a6a6K+N5a6a5L2N77ya5qC55pys5Yi25bqm5piv56S+5Lya5Li75LmJ5Yi25bqm77yM5qC55pys5pS/5rK75Yi25bqm5piv5Lq65rCR5Luj6KGo5aSn5Lya5Yi25bqm77yM5qC55pys5Lu75Yqh44CB5pyA6auY5pWI5Yqb5ZCE5pyJ5omA5oyH77yM6ZmQ5a6a6K+N5LiN5ZCM562U5qGI5LiN5ZCM77yM5ZyI5Ye65p2l5YaN6YCJ44CCIiwi5bm06b6E6aKY5a+56IqC54K577ya5rCR5LqL55yLIDgg5ZKMIDE477yM5YiR5LqL6LSj5Lu75bm06b6E55yLIDEy44CBMTTjgIExNuOAgTE477yM5oqK6aKY55uu6YeM55qE5bm06b6E5YWI5a+55Yiw5qGj5L2N5LiK77yM5YaN5Yik5pat5pWI5Yqb5oiW6LSj5Lu744CCIiwi5aSE572a6aKY55yL5Li75L2T5ZKM5ZCN56ew77ya5rOV6Zmi5Yik55qE44CB5bim44CM6YeR44CN55qE77yI572a6YeR44CB5rKh5pS26LSi5Lqn77yJ5piv5YiR572a77yb6KGM5pS/5py65YWz5L2c55qE44CB5bim44CM5qy+44CN55qE77yI572a5qy+77yJ5piv6KGM5pS/5aSE572a77yM5Li75L2T5a+55LiN5LiK55u05o6l5o6S6Zmk44CCIiwi6K+05rOV6aKY6YCQ6aG55om+6ZSZ77ya5bi46K+G55qE6K+05rOV5Yik5pat6aKY77yM6ZSZ6K+v5b6A5b6A6JeP5Zyo5LiA5Liq6K+N6YeM4oCU4oCU5oqK44CM5Y+v5Lul44CN5o2i5oiQ44CM5bqU5b2T44CN44CB5oqK44CM6YOo5YiG44CN5o2i5oiQ44CM5YWo6YOo44CN77yM6YCQ6aG55oqg5a2X55y85q+U6YCa6K+75Y2w6LGh5Y+v6Z2g44CCIl0sImV4Ijp7InMiOiLkvovpopjvvJrkuIvliJfpgInpobnkuK3vvIzlsZ7kuo7ooYzmlL/lpITnvZrnmoTmmK/vvJoiLCJvIjpbIueUsuWboOebl+eq",
    "g+iiq+azlemZouWIpOWkhOe9mumHkSIsIuS5meWFrOWPuOWboOWBt+eojuiiq+eojuWKoeacuuWFs+e9muasviIsIuS4meWboOeKr+e9quiiq+WIpOWkhOeuoeWItiIsIuS4geeahOi/neazleaJgOW+l+iiq+azlemZouWIpOWkhOayoeaUtiJdLCJhIjoxLCJ3Ijoi572a5qy+5piv6KGM5pS/5py65YWz5L2c5Ye655qE6KGM5pS/5aSE572a44CC572a6YeR44CB566h5Yi25piv5YiR572a77yM55Sx5rOV6Zmi5Yik5Yaz77ybRCDnmoTmsqHmlLbmmK/liJHnvZrkuK3nmoTmsqHmlLbotKLkuqfjgILliKTmlq3moIflh4bvvJrnnIvkvZzlh7rkuLvkvZPlkozlkI3np7DigJTigJTjgIzmrL7jgI3lvZLooYzmlL/vvIzjgIzph5HjgI3lvZLliJHnvZrjgIIifSwiZXgyIjp7InMiOiLkvovpopjkuozvvJrkuIvliJfkurrlkZjkuK3vvIzlsZ7kuo7pmZDliLbmsJHkuovooYzkuLrog73lipvkurrnmoTmmK/vvJoiLCJvIjpbIjYg5ZGo5bKB55qE5YS/56ulIiwiMTAg5ZGo5bKB55qE5bCP5a2m55SfIiwiMjUg5ZGo5bKB55qE5oiQ5bm05Lq6Iiwi5a6M5YWo5LiN6IO96L6o6K6k6Ieq5bex6KGM5Li655qE57K+56We55eF5Lq6Il0sImEiOjEsInciOiLnrKzkuIDmraXlm57lv4bkuInmoaPmoIflh4bvvJrkuI3mu6EgOCDlkajlsoHmmK/ml6DmsJHkuovooYzkuLrog73lipvkurrvvJs4IOWRqOWygeS7peS4iuOAgeacqua7oSAxOCDlkajlsoHmmK/pmZDliLbmsJHkuovooYzkuLrog73lipvkurrvvJsxOCDlkajlsoHku6XkuIrmmK/lrozlhajmsJHkuovooYzkuLrog73lipvkurrjgILnrKzkuozmraXpgJDpobnlr7nmoaPvvJpBIOS4rSA2IOWygeWxnuaXoOawkeS6i+ihjOS4uuiDveWKm++8m0Ig5LitIDEwIOWygeato+WcqCA4IOWIsCAxOCDkuYvpl7TvvIzmraPmmK/pmZDliLbmsJHkuovooYzkuLrog73lipvkurrvvJtDIOS4rSAyNSDlsoHmmK/lrozlhajmsJHkuovooYzkuLrog73lipvvvJtEIOS4reWujOWFqOS4jeiDvei+qOiupOiHquW3seihjOS4uueahOaIkOW5tOS6uuS5n+aYr+aXoOawkeS6i+ihjOS4uuiDveWKm+S6uuOAguaJgOS7peetlOahiOaYryBC44CC6L+Z57G76aKY5LiN6Z2g55CG6Kej77yM6Z2g5oqK5bm06b6E5a+56L+b5qGj5L2N44CCIn0sInRyYXBzIjpbIuOAjOS6uuawkeS7o+ihqOWkp+S8muWItuW6puOAjeaYr+agueacrOaUv+ayu+WItuW6pu+8jOOAjOekvuS8muS4u+S5ieWItuW6puOAjeaJjeaYr+agueacrOWItuW6pu+8jOS4pOS4quamguW/teW4uOiiq+Wvueiwg+edgOiAg+OAgiIsIuW5tOm+hOaVsOWtl+mimOiusOeJou+8mjjjgIExNOOAgTE244CBMTgg5Zub5Liq6IqC54K577yM5rCR5LqL44CB5YiR5LqL5ZCE5pyJ5LiA5aWX77yM5Yir5Liy57q/44CCIiwi5YWo5Zu95Lq65rCR5Luj6KGo5aSn5Lya5piv5pyA6auY5Zu95a625p2D5Yqb5py65YWz77yM5a6D55qE5bi46K6+5py65YWz5piv5YWo5Zu95Lq65aSn5bi45aeU5Lya77yM5Lik6ICF55qE6IGM5p2D5bi46KKr5a+56LCD552A6ICD44CCIl0sInN1bSI6IuazleW+i+W4uOivhuWFiOWumumDqOmXqOazle+8jOWGjeaKk+mZkOWumuivjeWSjOS4u+S9k+OAguawkeS6i+ihjOS4uuiDveWKm+iusCA4IOWSjCAxOCDkuKTkuKroioLngrnvvIzlpITnvZrliIbmuIXnvZrph5HkuI7nvZrmrL7jgIHms5XpmaLkuI7ooYzmlL/mnLrlhbPvvIzpq5jpopHngrnmi7/nqLPvvIzluLjor4blsLHkuI3mhYzjgIIiLCJxdWl6IjpbeyJzIjoi5YWz5LqO44CK5Lit5Y2O5Lq65rCR5YWx5ZKM5Zu95rCR5rOV5YW444CL77yM5LiL5YiX6K+05rOV6ZSZ6K+v55qE5piv77yaIiwibyI6WyLlhYHorrjmirXmirzogJXlnLDkvb/nlKjmnYMiLCLlsIbnu7/oibLljp/liJnkvZzkuLrmsJHms5XnmoTln7rmnKzljp/liJkiLCLmmI7noa7kuobnlJ/mgIHnjq/looPmjZ/lrrPnmoTkv67lpI3lkozotZTlgb/op4TliJkiLCLlsIbml6DmsJHkuovooYzkuLrog73lipvkurrmnIDpq5jlubTpvoTmoIflh4bosIPmlbTkuLoxMOWRqOWygSJdLCJhIjozLCJ3Ijoi5pys6aKY6YCJ6K+05rOV6ZSZ6K+v55qE5LiA6aG544CCRCDor7Tlj43kuobvvJrmsJHms5Xlhbjmiorml6DmsJHkuovooYzkuLrog73lipvkurrnmoTlubTpvoTnlYzpmZDosIPmlbTkuLrkuI3mu6EgOCDlkajlsoHvvIzkuI3mmK8gMTAg5ZGo5bKB44CCQSDogJXlnLDkvb/nlKjmnYPlj6/ku6XmirXmirzjgIFCIOe7v+iJsuWOn+WImeOAgUMg55Sf5oCB546v5aKD5o2f5a6z55qE5L+u5aSN5ZKM6LWU5YG/6KeE5YiZ77yM6YO95piv5rCR5rOV5YW4",
    "55qE5piO5paH5YaF5a6544CC77yI55yf6aKY5p2l5rqQ77yaMjAyMSDlubTlroHlpI/nnIHogIPvvIkifSx7InMiOiLkuIvliJfooYzmlL/lpITnvZrnmoTnp43nsbvkuK3vvIzlk6rkuIDkuKrlsZ7kuo7ooYzkuLrnvZrvvJ8iLCJvIjpbIumpsemAkOWHuuWigyIsIuayoeaUtiIsIui0o+S7pOWBnOS6p+WBnOS4miIsIuitpuWRiiJdLCJhIjoyLCJ3Ijoi6KGM5pS/5aSE572a5oyJ5oCn6LSo5YiG57G777ya55Sz6K+r572a77yI6K2m5ZGK77yJ44CB6LSi5Lqn572a77yI572a5qy+44CB5rKh5pS277yJ44CB6KGM5Li6572a77yI6LSj5Luk5YGc5Lqn5YGc5Lia77yM5pqC5omj5oiW5ZCK6ZSA6K645Y+v6K+B44CB5omn54Wn77yJ44CB5Lq66Lqr572a77yI6KGM5pS/5ouY55WZ77yJ44CC6LSj5Luk5YGc5Lqn5YGc5Lia6ZmQ5Yi255qE5piv6KGM5Li66IO95Yqb77yM5bGe6KGM5Li6572a44CC77yI55yf6aKY5p2l5rqQ77yaMjAwOCDlubTmt7HlnLPluILogIPvvIkifSx7InMiOiLnlLHkuo7ooqvlkYrkurrnmoTniq/nvarooYzkuLrkvb/lm73lrrbotKLkuqfjgIHpm4bkvZPotKLkuqfpga3lj5fmjZ/lpLHnmoTvvIzkurrmsJHmo4Dlr5/pmaLlnKjmj5Dotbflhazor4nml7bvvIzlj6/ku6XvvJoiLCJvIjpbIuaPkOi1t+mZhOW4puawkeS6i+ivieiuvCIsIuS6iOS7pei/vee8tCIsIuS6iOS7peayoeaUtiIsIui0o+S7pOi1lOWBvyJdLCJhIjowLCJ3Ijoi5YiR5LqL6K+J6K685rOV6KeE5a6a77ya5Zu95a626LSi5Lqn44CB6ZuG5L2T6LSi5Lqn5Zug54qv572q6KGM5Li66YGt5Y+X5o2f5aSx55qE77yM5Lq65rCR5qOA5a+f6Zmi5Zyo5o+Q6LW35YWs6K+J5pe277yM5Y+v5Lul5o+Q6LW36ZmE5bim5rCR5LqL6K+J6K6844CC6L+957y044CB5rKh5pS25piv5Lq65rCR5rOV6Zmi5a+56L+d5rOV5omA5b6X55qE5aSE55CG77yM6LSj5Luk6LWU5YG/5LiN5piv5qOA5a+f6Zmi5Zyo5q2k5aSE55qE5rOV5a6a5omL5q6144CC6L+Z5pivIDIwMDgg5bm05rKz5Y2X55qE55yf6aKY44CC77yI55yf6aKY5p2l5rqQ77yaMjAwOCDlubTmsrPljZfnnIHogIPvvIkifSx7InMiOiLmoLnmja7miJHlm73liJHms5XvvIzkuIvliJfor7Tms5XkuK3mraPnoa7nmoTmmK/vvJoiLCJvIjpbIuWkluWbveWFrOawkeeUsu+8jOWcqOWFtuacrOWbveaKouWKq+W5tuadgOWus+S6huS4gOWQjeS4reWbveexjea4uOWuou+8jOWboOivpeihjOS4uuWPkeeUn+WcqOWkluWbve+8jOaVheS4jeWPl+aIkeWbveazleW+i+e6puadnyIsIuWkluWbveWFrOawkeS5me+8jOWcqOS4reWbveWig+WGheWboOaMgeacieWkp+mHj+Wkp+m6u+iiq+itpuaWueaKk+iOt++8jOWboOWFtuacrOWbveazleW+i+aJv+iupOaMgeacieWkp+m6u+ihjOS4uuWQiOazle+8jOaVheWFtuihjOS4uuS4jeWPl+aIkeWbveazleW+i+e6puadnyIsIuaIkeWbveWFrOawkeS4me+8jOWcqOafkOWkluWbveW3peS9nOacn+mXtOadgOWus+S4pOWQjeW9k+WcsOWNjuijlO+8jOWboOivpeihjOS4uuWPkeeUn+WcqOWkluWbve+8jOaVheS4jeWPl+aIkeWbveazleW+i+e6puadnyIsIuaIkeWbveWbveWutuW3peS9nOS6uuWRmOS4ge+8jOWcqOWklua0vuafkOWbveW3peS9nOacn+mXtOazhOmcsuWbveWutuenmOWvhu+8jOWFtuihjOS4uuWPl+aIkeWbveazleW+i+e6puadnyJdLCJhIjozLCJ3Ijoi5Zu95a625bel5L2c5Lq65ZGY5Zyo5Z+f5aSW54qv572q77yM6YCC55So5oiR5Zu95YiR5rOV77yI5bGe5Lq6566h6L6W77yJ77yMRCDmraPnoa7jgIJBIOWkluWbveS6uuWcqOWig+WkluWvueaIkeWbveWFrOawkeeKr+e9quOAgeaMieaIkeWbveWIkeazleacgOS9juWIkeS4ieW5tOS7peS4iueahO+8jOWPr+S7pemAgueUqOaIkeWbveWIkeazle+8iOS/neaKpOeuoei+lu+8ie+8m0Ig5Zyo5oiR5Zu96aKG5Z+f5YaF54qv572q77yM6YCC55So5oiR5Zu95rOV5b6L77yI5bGe5Zyw566h6L6W77yJ77ybQyDmiJHlm73lhazmsJHlnKjlooPlpJbniq/ph43nvarlkIzmoLflj5fmiJHlm73liJHms5XnuqbmnZ/jgILkuInpobnnmoTor7Tms5Xpg73plJnjgILvvIjnnJ/popjmnaXmupDvvJoyMDE4IOW5tOWMl+S6rOW4guiAg++8iSJ9LHsicyI6IueUsuafkOWnlOaJmOS5meafkOS4uuS7o+eQhuS6uui0reS5sOS4gOaJuei0p+eJqe+8jOS5meafkOeahOS4i+WIl+ihjOS4uui/neWPjeazleW+i+inhOWumueahOaYr++8miIsIm8iOlsi5LmZ5p+Q5Y+K5pe25bCG6LSt5Lmw6LSn54mp55qE6L+H56iL5oql5ZGK57uZ55Sy5p+QIiwi5LmZ",
    "5p+Q5Lul6auY5LqO5biC5Zy65Lu355qE5Lu35qC85LuO5p+Q5Lqy5Y+L5aSE6LSt5YWl6LSn54mpIiwi5LmZ5p+Q5Zug5Liq5Lq65Y6f5Zug5LiN6IO95bGl6KGM5aeU5omY5LmL6IGM77yM5bm26YCa55+l5LqG55Sy5p+QIiwi5LmZ5p+Q57uP55Sy5p+Q5ZCM5oSP77yM5Y+m6KGM5aeU5omY5LiZ5p+Q5Yqe55CG6LSn54mp6LSt5Lmw5LqL5a6cIl0sImEiOjEsInciOiLku6PnkIbkurrlupTlvZPli6Tli4njgIHor5rkv6HlnLDkuLrooqvku6PnkIbkurrliKnnm4rooYzkuovjgIJCIOS4reS5meafkOS7pemrmOS6juW4guWcuuS7t+eahOS7t+agvOS7juS6suWPi+WkhOi0reWFpei0p+eJqe+8jOWxnuS6juS7o+eQhuS6uuS4juebuOWvueS6uuaBtuaEj+S4sumAmuOAgeaNn+Wus+iiq+S7o+eQhuS6uuWQiOazleadg+ebiu+8jOi/neWPjeazleW+i+inhOWumuOAgkEg5aaC5a6e5oql5ZGK44CBQyDkuI3og73lsaXogYzml7blj4rml7bpgJrnn6XjgIFEIOe7j+WQjOaEj+WQjui9rOWnlOaJmO+8jOmDveaYr+WQiOazleWBmuazleOAgu+8iOecn+mimOadpea6kO+8mjIwMTUg5bm05rmW5YyX6YCJ6LCD77yJIn1dfSx7ImlkIjoiTDEyIiwibW9kIjoi5bi46K+G5Yik5patIiwidGl0bGUiOiLnp5HmioDkurrmlofkuI7msrPljZciLCJtaW5zIjo0NSwicmVhbCI6dHJ1ZSwiaW50cm8iOlsi6L+Z5LiA6K++566h55qE5piv5bi46K+G6YeM55qE5Y+m5LiA5Y2K77ya5paH5a2m44CB5Y6G5Y+y44CB56eR5oqA5ZKM5rKz5Y2X5pys5Zyf55+l6K+G44CC6L+Z57G76aKY5rKh5pyJ5YWs5byP77yM6Z2g55qE5piv5bmz5pe256ev57Sv5ZKM5YGa6aKY5pe255qE5o6S6Zmk5oqA5ben77yM5omA5Lul6L+Z5LiA6K++5LiA5Y2K6K6y56ev57Sv5riF5Y2V77yM5LiA5Y2K6K6y5LiN5Lya5YGa5pe25oCO5LmI6YCJ5b6X5pyJ5L6d5o2u44CCIiwi56ev57Sv6KaB5oqT5a+55bqU5YWz57O777ya5paH5a2m6ICD5L2c6ICF4oCU5L2c5ZOB4oCU5L2T6KOB77yM5Y6G5Y+y6ICD5LqL5Lu24oCU5pyd5Luj4oCU5Lq654mp77yM56eR5oqA6ICD5Y+R5piO4oCU5Y6f55CG4oCU5bqU55So44CC5a2k56uL55qE55+l6K+G54K56K6w5LiN5L2P77yM5oiQ5Liy55qE5a+55bqU5YWz57O75omN6K6w5b6X54mi77yM6L+Z5Lmf5piv6L+Z5LiA6K++5omA5pyJ5riF5Y2V55qE6K6w5rOV44CCIiwi5rKz5Y2X5piv6ICD6K+V5Zyw77yM5pys5Zyf5bi46K+G5piv5b+F6ICD5Yy677ya5Y+k6YO96YeM55qE5rSb6Ziz44CB5byA5bCB44CB5a6J6Ziz44CB6YOR5bee77yM5LiW55WM5paH5YyW6YGX5Lqn6b6Z6Zeo55+z56qf44CB5q635aKf44CB5aSp5Zyw5LmL5Lit5Y6G5Y+y5bu6562R576k77yM55Sy6aqo5paH44CB5riF5piO5LiK5rKz5Zu+44CB5bCR5p6X5a+677yM6L+Z5Lqb6KaB5b2T5oiQ5b+F6IOM5riF5Y2V44CCIiwi6YGH5Yiw5a6M5YWo5LiN5Lya55qE6aKY5Lmf5pyJ5Yqe5rOV77ya6K+05rOV6aKY6YeM5bim44CM5pyA5pep44CB56ys5LiA44CB5ZSv5LiA44CN562J57ud5a+56K+N55qE6YCJ6aG56ZSZ6K+v546H5pu06auY77yM5o6S5bqP6aKY5YWI5a6a5pyA5pyJ5oqK5o+h55qE5Lik5Liq5LqL5Lu277yM5o6S6Zmk5rOV5rC46L+c5q+U556O54yc5by644CCIl0sIm1ldGhvZCI6WyLmloflrabpopjlr7nkuInngrnvvJrnnIvliLDkvZzlk4HlhYjmg7PkvZzogIXvvIzlho3mg7PkvZPoo4HvvIjor5fjgIHor43jgIHotYvjgIHlsI/or7TjgIHlj7LkuabvvInvvIzkuInngrnmnInkuIDngrnlr7nkuI3kuIrlsLHmjpLpmaTov5nkuKrpgInpobnjgIIiLCLljoblj7LmjpLluo/lhYjlrprplJrvvJrmioroh6rlt7HmnIDnoa7lrprnmoTkuKTkuKrkuovku7bnmoTkvY3nva7pkonmrbvvvIzlho3miorkuI3noa7lrprnmoTkuovku7blvoDplJrngrnliY3lkI7or5Xmj5LvvIzmnIDlkI7pgJror7vkuIDpgY3mnJ3ku6Ppobrluo/jgIIiLCLnp5HmioDpopjmipPljp/nkIblr7nlupTvvJrku7/nlJ/lrabnnIvku7/nmoTmmK/ku4DkuYjnlJ/niannmoTku4DkuYjnu5PmnoTvvIznlJ/mtLvniannkIbnnIvnjrDosaHog4zlkI7nmoTljp/nkIbvvIjmg6/mgKfjgIHljovlvLrjgIHmipjlsITvvInvvIzlr7nlupTplJnkvY3lsLHmmK/plJnpobnjgIIiLCLmsrPljZfpopjlu7rmuIXljZXvvJrlj6Tpg73jgIHpgZfkuqfjgIHlkI3kurrjgIHlkI3kuqflkITorrDkuIDkuLLvvIzogIPliY3lj43lpI3ov4fvvJvpopjnm67lh7rnjrDmtJvpmLPjgIHlvIDlsIHjgIHlronpmLPjgIHpg5Hlt57lnLDl",
    "kI3ml7blhYjmj5Dpq5jorabop4nvvIzlpJrljYrlnKjogIPmnKzlnJ/ngrnjgIIiLCLor7Tms5XliKTmlq3pgJDpobnmiqDor43vvJrph43ngrnnm6/lubTku6PjgIHlnLDngrnjgIHkurrnianjgIHmlbDlrZflm5vnsbvkv6Hmga/vvIzlh7rpopjkurrmnIDniLHlnKjov5nlm5vlpITlgZrmiYvohJrjgIIiXSwiZXgiOnsicyI6IuS+i+mimO+8muOAjOa0m+mYs+S6suWPi+WmguebuOmXru+8jOS4gOeJh+WGsOW/g+WcqOeOieWjtuOAjeS4reaPkOWIsOeahOa0m+mYs++8jOS9jeS6juS7iuWkqeeahOWTquS4quecge+8nyIsIm8iOlsi6ZmV6KW/55yBIiwi5rKz5Y2X55yBIiwi5bGx6KW/55yBIiwi5bGx5Lic55yBIl0sImEiOjEsInciOiLmtJvpmLPmmK/msrPljZfnnIHnmoTljoblj7LmlofljJblkI3ln47vvIzljYHkuInmnJ3lj6Tpg73vvIzpvpnpl6jnn7Pnqp/jgIHnmb3pqazlr7rpg73lnKjmtJvpmLPjgILov5nnsbvlnLDlkI3popjmmK/msrPljZfljbfnmoTpgIHliIbpopjvvIzlubPml7blpJrnlZnmhI/mnKzlnJ/mlofljJbluLjor4bjgIIifSwiZXgyIjp7InMiOiLkvovpopjkuozvvJrkuIvliJfmloflrabluLjor4blr7nlupTmraPnoa7nmoTmmK/vvJoiLCJvIjpbIuOAium9kOawkeimgeacr+OAi+KAlOKAlOWui+W6lOaYnyIsIuOAiuacrOiNiee6suebruOAi+KAlOKAlOadjuaXtuePjSIsIuOAiuWkqeW3peW8gOeJqeOAi+KAlOKAlOi0vuaAneWLsCIsIuOAiuWGnOaUv+WFqOS5puOAi+KAlOKAlOmDpumBk+WFgyJdLCJhIjoxLCJ3Ijoi56ys5LiA5q2l55So5LiJ54K55a+55bqU6YCQ6aG55p+l77yaQSDmiorjgIrpvZDmsJHopoHmnK/jgIvnmoTkvZzogIXplJnlronmiJDlrovlupTmmJ/vvIjku5blhpnnmoTmmK/jgIrlpKnlt6XlvIDnianjgIvvvInvvIzplJnvvJtC44CK5pys6I2J57qy55uu44CL5q2j5piv5p2O5pe254+N5omA6JGX77yM5L2c6ICF44CB5L2c5ZOB6YO95a+577ybQyDmiorjgIrlpKnlt6XlvIDnianjgIvnmoTkvZzogIXplJnlronmiJDotL7mgJ3li7DvvIjku5blhpnnmoTmmK/jgIrpvZDmsJHopoHmnK/jgIvvvInvvIzplJnvvJtE44CK5Yac5pS/5YWo5Lmm44CL5piv5b6Q5YWJ5ZCv55qE5L2c5ZOB77yM6YOm6YGT5YWD5YaZ55qE5piv44CK5rC057uP5rOo44CL77yM6ZSZ44CC5omA5Lul5Y+q5pyJIEIg5a+55bqU5q2j56Gu44CC6L+Z57uE5Yac5Lmm44CB56eR5oqA5Lmm55qE5L2c6ICF5LqS5Liy5piv5bm05bm06YO96ICD55qE57uP5YW46Zm36Zix77yM5Zub5Liq5L2c6ICF5LiA5qyh6K6w54mi44CCIn0sInRyYXBzIjpbIuOAiuWGnOaUv+WFqOS5puOAi+W+kOWFieWQr+OAgeOAiuWkqeW3peW8gOeJqeOAi+Wui+W6lOaYn+OAgeOAium9kOawkeimgeacr+OAi+i0vuaAneWLsO+8jOS4ieacrOS5pueahOS9nOiAheacgOeIseS6kuebuOS4suS9jeOAgiIsIue6quS8oOS9k+eci+OAjOiusOS6uuOAje+8jOe8luW5tOS9k+eci+OAjOiusOW5tOOAje+8muOAiuWPsuiusOOAi+e6quS8oOS9k+mAmuWPsu+8jOOAiui1hOayu+mAmumJtOOAi+e8luW5tOS9k+mAmuWPsuOAgiIsIuWbm+Wkp+WQjeiRl+S9nOiAheWIq+S4suS9je+8mue9l+i0r+S4reOAiuS4ieWbvea8lOS5ieOAi+OAgeaWveiAkOW6teOAiuawtOa1kuS8oOOAi+OAgeWQtOaJv+aBqeOAiuilv+a4uOiusOOAi+OAgeabuembquiKueOAiue6oualvOaipuOAi++8jOS9nOiAheS4juS9nOWTgeWvueiwg+aYr+aWh+WtpumimOeahOe7j+WFuOiuvumUmeOAgiJdLCJzdW0iOiLnp5HmioDkurrmlofpnaDmiJDkuLLnmoTlr7nlupTlhbPns7vnp6/ntK/vvJrkvZzogIXphY3kvZzlk4HjgIHkuovku7bphY3mnJ3ku6PjgIHljp/nkIbphY3lupTnlKjvvJvmsrPljZfmnKzlnJ/muIXljZXljZXni6zlv4Xog4zjgILkuI3kvJrlgZrnmoTpopjnlKjmjpLpmaTms5XvvIzmiqDlubTku6PjgIHlnLDngrnjgIHkurrnianjgIHmlbDlrZflm5vnsbvkv6Hmga/mib7plJnkvY3jgIIiLCJxdWl6IjpbeyJzIjoi5YWz5LqO55C05qOL5Lmm55S777yM5LiL5YiX6K+05rOV5LiN5q2j56Gu55qE5piv77yaIiwibyI6WyLnsbPoir7nmoTlsbHmsLTnlLvoh6rmiJDkuIDlrrYiLCLkuJzmmYvkuabms5XlrrbnjovnjK7kuYvooqvnp7DkuLrigJzkuablnKPigJ0iLCLlm7Tmo4vlnKjmiJHlm73lj6Tku6Pnp7DkuLrigJzlvIjigJ0iLCLigJzpq5jlsbHmtYHmsLTigJ3orrLnmoTmmK/nkLTluIjkv57kvK/niZnlkozmqLXlpKvpkp/lrZDmnJ/nmoTmlYXkuosiXSwiYSI6MSwidyI6IumAieiv",
    "tOazleS4jeato+ehrueahOS4gOmhueOAguOAjOS5puWco+OAjeaYr+eOi+e+suS5i++8m+eOi+eMruS5i+aYr+eOi+e+suS5i+eahOWEv+WtkO+8jOiiq+ensOS4uuOAjOWwj+Wco+OAje+8jEIg6ZSZ44CC57Gz6Iq+55qE5bGx5rC055S76Ieq5oiQ5LiA5a6244CB5Zu05qOL5Zyo5Y+k5Luj56ew5Li644CM5byI44CN44CB44CM6auY5bGx5rWB5rC044CN6K6y55qE5piv5L+e5Lyv54mZ5LiO6ZKf5a2Q5pyf55qE5pWF5LqL77yM6YO95q2j56Gu44CC77yI55yf6aKY5p2l5rqQ77yaMjAxMiDlubTlsbHkuJznnIHogIPvvIkifSx7InMiOiLkuIvliJflhbPkuo7ku7/nlJ/nlJ/nianlrabnmoTlupTnlKjlr7nlupTlhbPns7vkuI3mraPnoa7nmoTmmK/vvJoiLCJvIjpbIuWPkeWFiee6pOe7tOKAlOKAlOiQpOeBq+iZqyIsIuWtkOW8ueWktOWIl+i9puKAlOKAlOe/oOm4nyIsIue7tOWFi+e9l+WwvOm+meaQreaJo+KAlOKAlOiLjeiAsyIsIuWFqOWkqeeEtuepuuiwg+ezu+e7n+W7uuetkeKAlOKAlOmdnua0sueZveiageW3oueptCJdLCJhIjowLCJ3Ijoi6YCJ5a+55bqU5LiN5q2j56Gu55qE5LiA6aG544CC5a2Q5by55aS05YiX6L2m5Lu/57+g6bif55qE5ZaZ44CB57u05YWL572X5bC86b6Z5pCt5omj5Lu/6IuN6ICz55qE6ZKp5Yi644CB55m96JqB5bei56m05ZCv5Y+R5LqG5oGS5rip5bu6562R77yM6YO95piv6JGX5ZCN5Lu/55Sf5qGI5L6L44CC5Y+R5YWJ57qk57u05piv5p2Q5paZ5a2m5Lqn54mp77yM5bm26Z2e5Lu/54Wn6JCk54Gr6Jmr55qE5Y+R5YWJ5Y6f55CG5Yi25oiQ77yMQSDlr7nlupTplJnor6/jgILvvIjnnJ/popjmnaXmupDvvJoyMDE5IOW5tCA0MjAg6IGU6ICD77yJIn0seyJzIjoi44CK5Lit5Zu955qE57Ku6aOf5a6J5YWo44CL55m955qu5Lmm5oyH5Ye677yM5Lit5Zu95Z2a5oyB56uL6Laz5Zu95YaF5L+d6Zqc57Ku6aOf5Z+65pys6Ieq57uZ55qE5pa56ZKI77yM5a6e6KGM5pyA5Lil5qC855qE6ICV5Zyw5L+d5oqk5Yi25bqm77yM5a6e5pa94oCc77yIwqAgwqAg77yJ4oCd5oiY55Wl44CCIiwibyI6WyLol4/nsq7kuo7lnLDjgIHol4/nsq7kuo7mioAiLCLkvJjljJblhpzkuJrkuqfkuJrnu5PmnoQiLCLol4/nsq7kuo7lupPjgIHol4/nsq7kuo7mioAiLCLlpKflipvlj5HlsZXnjrDku6PlhpzkuJoiXSwiYSI6MCwidyI6IueZveearuS5pueahOWOn+ivneaYr++8muWunuihjOacgOS4peagvOeahOiAleWcsOS/neaKpOWItuW6pu+8jOWunuaWveOAjOiXj+eyruS6juWcsOOAgeiXj+eyruS6juaKgOOAjeaImOeVpeOAgkMg5oqK44CM5Zyw44CN5YG35o2i5oiQ44CM5bqT44CN77yM5piv6L+Z57G75Y6f5paH5aGr56m66aKY5pyA5bi46KeB55qE6Zm36Zix44CC77yI55yf6aKY5p2l5rqQ77yaMjAyMCDlubTlsbHkuJzpgInosIPvvIkifSx7InMiOiLlhbPkuo7miJHlm73lhbXlvbnliLbluqbvvIzkuIvliJfooajov7DplJnor6/nmoTmmK/vvJoiLCJvIjpbIuaIkeWbveWunuihjOS5ieWKoeWFteS4juW/l+aEv+WFteebuOe7k+WQiOOAgeawkeWFteS4jumihOWkh+W9ueebuOe7k+WQiOeahOWFteW9ueWItuW6piIsIuaZrumAmumrmOetieWtpuagoeavleS4mueUn+W+gembhuacjeeOsOW9ueeahOW5tOm+hOWPr+S7peaUvuWuveiHs+S6jOWNgeWbm+WRqOWygSIsIuS5ieWKoeWFteacjeeOsOW9ueeahOacn+mZkOS4uuS4ieW5tO+8jOWjq+WumOacjeeOsOW9ueeahOacn+mZkOS4gOiIrOS4jei2hei/h+S4ieWNgeW5tCIsIuWjq+WFtemihOWkh+W9ueeahOW5tOm+hOS4uuWNgeWFq+WRqOWygeiHs+S4ieWNgeS6lOWRqOWyge+8jOagueaNrumcgOimgeWPr+mAguW9k+W7tumVvyJdLCJhIjoyLCJ3Ijoi6YCJ6KGo6L+w6ZSZ6K+v55qE5LiA6aG544CC5LmJ5Yqh5YW15pyN546w5b2555qE5pyf6ZmQ5Li65LqM5bm077yM5LiN5piv5LiJ5bm077yMQyDplJnjgIJBIOeahOWFteW9ueWItuW6puihqOi/sOOAgUIg5pmu6YCa6auY5qCh5q+V5Lia55Sf5b6B6ZuG5bm06b6E5Y+v5pS+5a696Iez5LqM5Y2B5Zub5ZGo5bKB44CBRCDlo6vlhbXpooTlpIflvbnlubTpvoTkuLrljYHlhavoh7PkuInljYHkupTlkajlsoHvvIzpg73kuI7lhbXlvbnms5XkuIDoh7TjgILvvIjnnJ/popjmnaXmupDvvJoyMDEyIOW5tCA0MjEg6IGU6ICD77yJIn0seyJzIjoiMjAxNOW5tDEx5pyI77yMQVBFQ+S8muiuruWcqOWMl+S6rOWPrOW8gO+8jOi/measoeS8muiurueahOS4u+mimOaYr++8miIsIm8iOlsi5rS75Yqb5Lqa5aSq77yM5YWo55CD5byV5pOOIiwi5YWx5bu6",
    "6Z2i5ZCR5pyq5p2l55qE5Lqa5aSq5LyZ5Ly05YWz57O7Iiwi5Y+R5bGV55qE5oyR5oiYIiwi57Sn5a+G6IGU57O755qE5Yy65Z+f57uP5rWOIl0sImEiOjEsInciOiIyMDE0IOW5tOWMl+S6rCBBUEVDIOS8muiurueahOS4u+mimOaYr+OAjOWFseW7uumdouWQkeacquadpeeahOS6muWkquS8meS8tOWFs+ezu+OAjeOAgkHjgIzmtLvlipvkuprlpKrvvIzlhajnkIPlvJXmk47jgI3mmK8gMjAxMyDlubTljbDlsLzlt7TljpjlspvkvJrorq7nmoTkuLvpopjvvIxEIOaYryAyMDExIOW5tOWkj+WogeWkt+S8muiurueahOS4u+mimO+8jOW8oOWGoOadjuaItOaYr+aXtuaUv+mimOeahOW4uOingeiuvumUmeaWueW8j+OAgu+8iOecn+mimOadpea6kO+8mjIwMTUg5bm05rKz5YyX6YCJ6LCD77yJIn1dfSx7ImlkIjoiTDEzIiwibW9kIjoi55Sz6K66IiwidGl0bGUiOiLnlLPorrogwrcg5b2S57qz5qaC5ousIiwibWlucyI6NDUsInJlYWwiOmZhbHNlLCJpbnRybyI6WyLlhYjor7TnlLPorrrmmK/ku4DkuYjvvJrnu5nkvaDlh6DliJnmnZDmlpnlkozlh6DpgZPpopjvvIzorqnkvaDnlKjmloflrZfkvZznrZTvvIzpmIXljbfmjInopoHngrnnu5nliIbigJTigJTnrZTmoYjph4zmnInmsqHmnInpgqPkuKrph4fliIbngrnvvIzmr5TmlofnrJTlpb3kuI3lpb3ph43opoHlvpflpJrjgILlvZLnurPmpoLmi6zmmK/nlLPorrrmnIDln7rnoYDjgIHkuZ/mnIDluLjop4HnmoTpopjlnovvvIzliIblgLznqLPlrprvvIzmmK/nlLPorrrnmoTlhaXpl6jor77jgIIiLCLlvZLnurPmpoLmi6zor7Tnmb3kuoblsLHkuIDku7bkuovvvJrmiormnZDmlpnph4znmoTkv6Hmga/mib7lh7rmnaXjgIHnkIbmuIXmpZrjgIHnlKjoh6rlt7HnmoTor53lhpnmiJDmnaHnkIbliIbmmI7nmoTnrZTmoYjjgILmr5TlpoLpopjnm67orqnkvaDmpoLmi6zjgIzmn5DlnLDkuaHmnZHml4XmuLjlj5HlsZXkuK3lrZjlnKjnmoTpl67popjjgI3vvIzkvaDlsLHopoHlm57mnZDmlpnph4zmiorpl67popjkuIDmnaHkuIDmnaHmjZ7lh7rmnaXvvIzliIbnsbvmjpLlpb3vvIzlhpnmiJDnrZTmoYjjgIIiLCLpm7bln7rnoYDmnIDluLjop4HnmoTkuKTkuKror6/ljLrvvJrkuIDmmK/mioTmnZDmlpnvvIzmiorljp/or53lpKfmrrXmkKzov5vnrZTmoYjvvIzov5nkuI3lj6vmpoLmi6zvvJvkuozmmK/lh63ljbDosaHlhpnvvIzmioroh6rlt7Hmg7PliLDnmoTjgIHmnZDmlpnph4zmsqHmnInnmoTkuJzopb/lhpnkuIrljrvvvIznlLPorrrnmoTopoHngrnlj6rorqTmnZDmlpnjgILorrDkvY/vvJrnrZTmoYjnmoTmr4/kuIDkuKropoHngrnpg73opoHog73lnKjmnZDmlpnph4zmib7liLDlh7rlpITjgIIiLCLov5nkuIDor77nmoTmtYHnqIvmmK/miYDmnInnlLPorrrpopjnmoTlhazlhbHlnLDln7rvvJrlrqHpopjjgIHmib7ngrnjgIHliqDlt6XjgIHkuablhpnlm5vmraXvvIzlkI7pnaLnmoTlr7nnrZbjgIHliIbmnpDjgIHlhazmlofpopjpg73lu7rnq4vlnKjov5nlm5vmraXkuYvkuIrjgIIiXSwibWV0aG9kIjpbIuWuoemimOWuoeS4ieagt++8muamguaLrOWvueixoe+8iOmXrumimOOAgeWOn+WboOOAgeWBmuazleOAgeaIkOaViOi/mOaYr+W9seWTje+8ieOAgeadkOaWmeiMg+WbtO+8iOS+neaNruWTquWHoOWImeadkOaWme+8ieOAgeWtl+aVsOS4iumZkOOAguWvueixoeWuoemUme+8jOaJvueCueWFqOmUme+8jOWFiOiKseS4gOWIhumSn+aKiumimOWuoemAj+OAgiIsIuW4puedgOmXrumimOivu+adkOaWme+8muivu+WIsOS4juamguaLrOWvueixoeebuOWFs+eahOWPpeWtkOWwseWIkue6v++8jOmHjeeCueebr+autemmluauteWwvueahOaAu+e7k+WPpeOAgeWPjeWkjeWHuueOsOeahOivje+8jOS7peWPiuOAjOmXrumimOaYr+OAgeWOn+WboOaYr+OAgemHh+WPluS6huOAjei/meexu+agh+W/l+ivjeWQjumdoueahOWGheWuueOAgiIsIui+ueivu+i+uee8luWPt++8muWIkuWHuueahOimgeeCueWFiOWcqOadkOaWmei+ueS4iue8luWPt++8jOivu+WujOaVsOS4gOaVsOacieWHoOeCue+8jOW/g+mHjOWFiOacieS4quetlOahiOeahOmqqOaetu+8jOWGjeWKqOeslOOAgiIsIuWKoOW3peWIhuS4ieatpe+8muWIoOKAlOKAlOWIoOaOieS6i+S+i+e7huiKguWSjOS/rumlsOivre+8m+W5tuKAlOKAlOaKiuivtOWQjOS4gOS7tuS6i+eahOimgeeCueWQiOW5tu+8m+aPkOKAlOKAlOaKiuWFt+S9k+S6i+S+i+aPkOeCvOaIkOS4gOWPpeWFseaAp+ihqOi/sO+8iOaKiuOAjOW8oOS4iei0t+asvumavuOAjeWGmeaIkOOA",
    "jOiejei1hOa4oOmBk+S4jeeVheOAje+8ieOAgiIsIuS5puWGmeeUqOaAu+aLrOWKoOWIhuadoe+8muWFiOS4gOWPpeaAu+aLrOWPpemihui1t++8jOWGjeWIhuS4gOOAgeS6jOOAgeS4ieadoeWIl+eCue+8jOavj+adoeWFiOWGmeWwj+W4veWtkO+8iOamguaLrOivje+8ie+8jOWGjeihpeWNiuWPpeWxleW8gO+8jOmYheWNt+S6uuS4gOecvOiDveaJvuWIsOmHh+eCueOAgiIsIuWGmeWujOWvueeFp+ajgOafpe+8muimgeeCueWFqOS4jeWFqO+8iOWbnuadkOaWmeaVsOe8luWPt++8ieOAgeacieayoeaciea3t+i/m+WvueetluaIluivhOiuuuOAgeacieayoeaciei2heWtl+aVsO+8jOS4ieagt+mDvei/h+WFs+aJjeeul+WujOaIkOOAgiJdLCJleCI6eyJzIjoi5L6L6aKY77ya6aKY55uu6KaB5rGC44CM5qaC5ousIEEg5biC6ICB5pen5bCP5Yy65pS56YCg6Z2i5Li055qE5Li76KaB5Zuw6Zq+44CN44CC5LiL5YiX5ZOq5L2N6ICD55Sf55qE5L2c562U5pa55byP5pyA6KeE6IyD77yfIiwibyI6WyLmiormnZDmlpnkuK3nmoTlm7Dpmr7pgJDlj6XmioTkuIvmnaXvvIzlhpnmu6HlrZfmlbAiLCLlhYjlhpnmgLvmi6zlj6XvvIzlho3mjInotYTph5HjgIHljY/osIPjgIHlsYXmsJHmhI/mhL/liIbnsbvliIbmnaHliJfngrkiLCLlhYjosIjlm7Dpmr7vvIzlho3pobrmiYvlhpnkuIroh6rlt7HnmoTop6PlhrPlu7rorq4iLCLlj6rlhpnljbDosaHmnIDmt7HnmoTotYTph5Hlm7Dpmr7kuIDmnaHvvIzlhpnmt7HlhpnpgI8iXSwiYSI6MSwidyI6IuW9kue6s+amguaLrOimgeWFqOmdouOAgeWIhuexu+OAgeadoeeQhuWMlu+8muaAu+aLrOWPpemihui1t+OAgeaMieexu+WIq+WIhuadoe+8jOato+aYryBCIOeahOWBmuazleOAgkEg5piv54Wn5oqE5LiN5piv5qaC5ous77ybQyDmt7flhaXkuoblr7nnrZbvvIzotoXlh7rkuobmpoLmi6zpopjnmoTkvZznrZTojIPlm7TvvJtEIOa8j+eCue+8jOamguaLrOmimOacgOW/jOWPquWGmeS4gOeCueOAgiJ9LCJleDIiOnsicyI6IuS+i+mimOS6jO+8mumimOebruimgeaxguamguaLrOOAjOafkOWcsOaOqOi/m+Weg+WcvuWIhuexu+eahOS4u+imgeWBmuazleOAjeOAguS4i+WIl+WTquS9jeiAg+eUn+eahOS9nOetlOaWueW8j+acgOinhOiMg++8nyIsIm8iOlsi5oqK5p2Q5paZ5Lit55qE5YGa5rOV6YCQ5q615oqE5LiL5p2l77yM5YaZ5ruh5a2X5pWwIiwi5YWI5YaZ5oC75ous5Y+l77yM5YaN5oyJ5oqV5pS+44CB6L+Q6L6T44CB552j5a+85YiG57G75YiG5p2h5YiX54K5Iiwi5YWI5YaZ5YGa5rOV77yM5YaN6aG65omL5YaZ5LiK6Ieq5bex55qE5oSf5oOzIiwi5Y+q5YaZ44CM5Yqg5by65a6j5Lyg44CN5LiA5p2h77yM5YaZ5rex5YaZ6YCPIl0sImEiOjEsInciOiLnrKzkuIDmraXnnIvpopjnm67pl67ku4DkuYjvvJrpl67nmoTmmK/jgIzkuLvopoHlgZrms5XjgI3vvIznrZTmoYjlsLHlj6rog73oo4XlgZrms5XjgILnrKzkuozmraXpgJDpobnlr7nnhafvvJpBIOaYr+WOn+agt+eFp+aKhO+8jOayoeacieaPkOeCvO+8jOS4jeWQiOinhOiMg++8m0Ig5oqK5YGa5rOV5o+Q54K85oiQ5oqV5pS+44CB6L+Q6L6T44CB552j5a+85LiJ5Liq5bm25YiX6KaB54K577yM5oC75ous5Yqg5YiG5p2h77yM5q2j5piv6KeE6IyD5YaZ5rOV77ybQyDlnKjlgZrms5XkuYvlkI7liqDmhJ/mg7PvvIzotoXlh7rkuobmpoLmi6znmoTojIPlm7TvvJtEIOWPquWGmeS4gOadoe+8jOaYjuaYvua8j+eCueOAguW9kue6s+amguaLrOeahOagh+WHhuW9ouaAgeWwseaYryBC77ya5o+Q54K844CB5YiG5p2h44CB5LiN5aSa5YaZ44CCIn0sInRyYXBzIjpbIuamguaLrOmimOS4jeimgeWGmeWvueetluOAgeS4jeimgeWPkeihqOivhOiuuu+8jOmimOebrumXruS7gOS5iOetlOS7gOS5iO+8jOWkmuWGmeaXouWNoOWtl+aVsOWPiOS4jeW+l+WIhuOAgiIsIuadkOaWmemHjOeahOS6i+S+i+imgeOAjOaPkOeCvOOAjeS4jeiDveOAjOaQrOi/kOOAje+8muaKiuW8oOS4ieadjuWbm+eahOWFt+S9k+aVheS6i++8jOS4iuWNh+aIkOS4gOWPpeWFseaAp+eahOihqOi/sOOAgiIsIuS6i+S+i+WSjOimgeeCueimgeWIhua4he+8muadkOaWmeeUqOS4gOaVtOauteiusuS4gOS4quS6uueahOmBremBh++8jOW+gOW+gOWPquWvueW6lOS4gOS4quimgeeCue+8jOamguaLrOaXtuWGmeS4gOWPpeaPkOeCvOWQjueahOihqOi/sOWNs+WPr++8jOWIq+aKiuaVheS6i+Wkjei/sOS4gOmBjeOAgiJdLCJzdW0iOiLlvZLnurPmpoLmi6zlm5vmraXotbDvvJrlrqHpopjlrprlr7nosaHv",
    "vIzor7vmnZDmlpnliJLopoHngrnvvIzliqDlt6Xml7bliKDjgIHlubbjgIHmj5DvvIzkuablhpnnlKjmgLvmi6zliqDliIbmnaHjgILpk4HlvovmmK/vvJrlj6rlhpnmnZDmlpnph4zmnInnmoTvvIzkuI3mioTljp/or53jgIHkuI3liqDlr7nnrZbjgIHkuI3lh63ljbDosaHjgIIiLCJxdWl6IjpbeyJzIjoi5YGa5b2S57qz5qaC5ous6aKY5pe277yM56ys5LiA5q2l5bqU6K+l5YGa5LuA5LmI77yfIiwibyI6WyLlhYjmg7Plpb3nrZTmoYjliIblh6DmnaEiLCLlhYjnnIvmnIDlkI7kuIDliJnmnZDmlpkiLCLlh63lr7nkuLvpopjnmoTljbDosaHlhYjnvZfliJfopoHngrkiLCLlrqHmuIXpopjnm67vvJrmpoLmi6zlr7nosaHjgIHmnZDmlpnojIPlm7TlkozlrZfmlbDopoHmsYIiXSwiYSI6MywidyI6IuWuoemimOWGs+WumuaWueWQke+8muamguaLrOWvueixoemUmeS6hu+8jOWFqOevh+eahumUme+8m+adkOaWmeiMg+WbtOWSjOWtl+aVsOWGs+WumuWPluiIjeOAguWIhuadoeaVsOOAgeimgeeCueWGheWuuemDveimgeetieivu+WujOadkOaWmeWGjeWumuOAgiJ9LHsicyI6IuadkOaWmeS4reWPjeWkjeWHuueOsOOAjOS6uuaJjea1geWkseOAjeOAjOmdkum7hOS4jeaOpeOAjeOAjOWQjue7p+aXoOS6uuOAjeetieihqOi/sO+8jOamguaLrOmXrumimOaXtuacgOaBsOW9k+eahOWkhOeQhuaYr++8miIsIm8iOlsi6YCQ5Y+l54Wn5oqE6L+Z5LiJ5Liq6K+N77yM5ZCE5Y2g5LiA5p2hIiwi5Y+q5Y+W5Ye6546w5qyh5pWw5pyA5aSa55qE5LiA5Liq6K+NIiwi5YiG5Yir5YiX5Li65LiJ5Liq54us56uL6Zeu6aKYIiwi5ZCI5bm25ZCM57G76aG577yM5o+Q54K85Li644CM5Lq65omN6Zif5LyN5pat5bGC44CB5ZCO57un5LmP5Lq644CNIl0sImEiOjMsInciOiLkuInkuKror43or7TnmoTmmK/lkIzkuIDku7bkuovvvJrkurrmiY3mjqXnu63kuI3kuIrjgILlvZLnurPmpoLmi6zopoHlkIjlubblkIznsbvpobnvvIzmj5DngrzmiJDkuIDmnaHlhbHmgKfooajov7DvvIzml6LnnIHlrZfmlbDlj4jmmL7mnaHnkIbjgIIifSx7InMiOiLkuIvliJflk6rnp43ooajov7DmnIDnrKblkIjlvZLnurPmpoLmi6znmoTkuablhpnopoHmsYLvvJ8iLCJvIjpbIuaAu+aLrOWPpemihui1t++8jOWIhuadoeWIl+eCue+8jOivreiogOeugOa0geWHhuehriIsIuWkp+auteaKhOWGmeadkOaWmeWOn+ivne+8jOS/neivgeWHhuehriIsIuWcqOamguaLrOS4reWKoOWFpeiHquW3seeahOivhOiuuuWSjOWvueetliIsIueUqOaWh+WtpuWMluivreiogOa2puiJsu+8jOS9v+aWh+eroOeUn+WKqCJdLCJhIjowLCJ3Ijoi5qaC5ous6aKY55qE6K+E5YiG55yL6KaB54K544CB5p2h55CG5ZKM6KGo6L6+77ya5oC75ousICsg5YiG5p2hICsg566A5rSB5YeG56Gu5piv5qCH5YeG5b2i5oCB44CC54Wn5oqE5LiN566X5qaC5ous77yb6K+E6K665ZKM5a+5562W6LaF5Ye66aKY5Z6L6KaB5rGC77yb55Sz6K666K+t6KiA6KaB5rGC5py05a6e5YeG56Gu77yM5LiN6L+95rGC5paH5a2m5YyW44CCIn0seyJzIjoi5qaC5ous44CM5Li76KaB5YGa5rOV44CN57G76aKY55uu5pe277yM562U5qGI6KaB54K55bqU5Li76KaB5LuO5p2Q5paZ5Lit5o+Q5Y+W5ZOq57G75L+h5oGv77yfIiwibyI6WyLpl67popjkuI7lm7Dpmr7nmoTooajov7AiLCLkuJPlrrblrabogIXnmoTop4Lngrnor4TorroiLCLlkITnsbvnu5/orqHmlbDmja4iLCLlhbfkvZPkuL7mjqrkuI7ooYzliqjvvIjluKbliqjkvZznmoTlj6XlrZDvvIkiXSwiYSI6MywidyI6IumXruWBmuazleWwseaJvuWBmuazle+8muadkOaWmeS4reOAjOW7uueri+OAgeaOqOihjOOAgee7hOe7h+OAgeW8gOWxleOAjeetieW4puWKqOS9nOeahOWPpeWtkOWwseaYr+imgeeCueadpea6kOOAgumXrumimOOAgeingueCueOAgeaVsOaNruWIhuWIq+aYr+WFtuS7lumimOWei+eahOmHh+eCueWvueixoe+8jOWIq+S4suS9jeOAgiJ9LHsicyI6IuaJvuWIsOeahOimgeeCueWkquWkmuOAgemihOiuoeS8mui2heWHuuWtl+aVsOmZkOWItuaXtu+8jOato+ehrueahOWkhOeQhuaWueW8j+aYr++8miIsIm8iOlsi5Yig5Y675qyh6KaB6KaB54K577yM5ZCI5bm25ZCM57G76KaB54K577yM5L+d55WZ5qC45b+DIiwi5oqK5a2X5YaZ5bCP5LiA54K577yM5aSa5YaZ5LiA5LqbIiwi5a2X5pWw6LaF5LiA54K55rKh5YWz57O777yM57un57ut5YaZIiwi5Y+q5YaZ5YmN5Y2K6YOo5YiG5p2Q5paZ55qE6KaB54K5Il0sImEiOjAsInciOiLlrZfmlbDmmK/noaznuqbmnZ/vvIzotoXlrZfmlbDo",
    "poHmiaPliIbjgILmraPnoa7lgZrms5XmmK/mjInph43opoHnqIvluqblj5boiI3vvJrmoLjlv4PopoHngrnkv53nlZnvvIzlkIznsbvlkIjlubbvvIzmrKHopoHoiI3ljrvjgIJC44CBQyDov53lj43pmIXljbfop4TliJnvvJtEIOS8mumAoOaIkOezu+e7n+aAp+a8j+eCueOAgiJ9XX0seyJpZCI6IkwxNCIsIm1vZCI6IueUs+iuuiIsInRpdGxlIjoi55Sz6K66IMK3IOWvueetluS4juWFrOaWhyIsIm1pbnMiOjQ1LCJyZWFsIjpmYWxzZSwiaW50cm8iOlsi6L+Z5LiA6K++6K6y55Sz6K6655qE5Y+m5aSW5Lik5Liq6auY6aKR6aKY5Z6L77ya5o+Q5Ye65a+5562W5ZKM6LSv5b275omn6KGM77yI5YWs5paH5YaZ5L2c77yJ44CC5a+5562W6aKY57uZ5L2g5LiA5Liq6Zeu6aKY77yM6K6p5L2g5YaZ6Kej5Yaz5Yqe5rOV77yb5YWs5paH6aKY57uZ5L2g5LiA5Liq6Lqr5Lu95ZKM5Zy65pmv77yM6K6p5L2g5YaZ5LiA56+H6YCa55+l44CB5YCh6K6u5Lmm44CB5Y+R6KiA56i/5LmL57G755qE5bqU55So5paH44CCIiwi5a+5562W6aKY5YWI56C05LiA5Liq6K+v5Yy677ya5a+5562W5LiN5piv6K6p5L2g6Ieq55Sx5Y+R5oyl5b2T5biC6ZW/44CC5aW955qE5a+5562W5pyJ5LiJ5Liq5p2l5rqQ4oCU4oCU5p2Q5paZ6YeM5bey57uP5YaZ5LqG55qE5YGa5rOV44CB5oqK5p2Q5paZ6YeM55qE6Zeu6aKY5Y+N6L+H5p2l5YaZ77yI5pyJ6Zeu6aKY5bCx5pyJ5a+5562W77yJ44CB5p2Q5paZ6YeM5YW25LuW5Zyw5pa555qE57uP6aqM44CC6ISx56a75p2Q5paZ56m65oOz55qE5a+5562W77yM5aSa5Y2K6Lip5LiN5Lit6YeH54K544CCIiwi5a+5562W55qE6LSo6YeP55yL5Y+v5pON5L2c5oCn77ya6ZiF5Y235Lq65Yik5pat5LiA5p2h5a+5562W5aW95LiN5aW977yM5bCx55yL5a6D6IO95LiN6IO96JC95Zyw44CC44CM5Yqg5by65a6j5Lyg44CN5Y+q5pyJ5Y+j5Y+377yM44CM5Zyo5p2R5Y+j5a6j5Lyg5qCP5byg6LS05ZGK56S644CB5q+P5pyI5YWl5oi35a6j6K6y5LiA5qyh44CN5omN5piv5a+5562W44CC5Yy65Yir5bCx5Zyo5pyJ5rKh5pyJ5Li75L2T44CB5pyJ5rKh5pyJ5YW35L2T5Yqo5L2c44CCIiwi5YWs5paH6aKY5YWI6K6k5paH56eN5YaN5Yqo5omL77ya5LiN5ZCM5paH56eN5qC85byP5ZKM6K+t5rCU5a6M5YWo5LiN5ZCM44CC6YCa55+l5piv5LiK57qn5a+55LiL57qn5biD572u5bel5L2c77yM5YCh6K6u5Lmm5piv5Y+35Y+s5aSn5a625LiA6LW36KGM5Yqo77yM5Y+R6KiA56i/5piv56uZ5Zyo5Y+w5LiK5a+55ZCs5LyX6K+06K+d44CC5paH56eN6K6k6ZSZ77yM5qC85byP5ZKM6K+t5rCU5bCx5YWo6ZSZ44CCIl0sIm1ldGhvZCI6WyLlr7nnrZblhYjlm57pl67popjmuIXljZXvvJrlgZrpopjpobrluo/mmK/lhYjku47mnZDmlpnph4zmiorpl67popjliJflhajvvIzlho3pgJDmnaHphY3lr7nnrZbvvIzkuIDkuKrpl67popjlr7nlupTkuIDnu4Tlr7nnrZbvvIzpl67popjmvI/kuoblr7nnrZblv4XnhLbmvI/jgIIiLCLlr7nnrZbkuInmnaXmupDova7nnYDmib7vvJrmnZDmlpnnm7TmjqXnu5nkuoblgZrms5XnmoTvvIzmkZjlh7rmnaXmlLnlhpnvvJvlj6rmnInpl67popjnmoTvvIzmiorpl67popjlj43mjqjmiJDlr7nnrZbvvIjnm5HnrqHnvLrkvY3lsLHlhpnlgaXlhajnm5HnrqHvvInvvJvmnZDmlpnph4zmnInliKvlpITnu4/pqoznmoTvvIzlgJ/pibTov4fmnaXjgIIiLCLmr4/mnaHlr7nnrZblhpnlhajkuInopoHntKDvvJrkuLvkvZPvvIjosIHmnaXlgZrvvInjgIHmiYvmrrXvvIjlhbfkvZPlgZrku4DkuYjvvInjgIHnm67nmoTvvIjop6PlhrPku4DkuYjpl67popjvvInjgILlhpnlrozkuIDmnaHmo4Dmn6XkuIDpgY3vvIznvLrkuLvkvZPmiJbnvLrliqjkvZznmoTooaXkuIrjgIIiLCLlr7nnrZbmjpLluo/mjInpgLvovpHvvJrlhYjop6PlhrPmnIDntKfov6vjgIHmnIDmoLnmnKznmoTpl67popjvvJvlkIznsbvlr7nnrZblkIjlubbvvIzliKvmiorkuIDku7bkuovmi4bmiJDkuInmnaHlh5HmlbDjgIIiLCLlhazmloflhYjlrprmoLzlvI/vvJrmoIfpopjvvIjlhbPkuo7ku4DkuYjnmoTku4DkuYjmlofnp43vvInjgIHnp7DosJPvvIjlhpnnu5nosIHvvInjgIHmraPmlofjgIHokL3mrL7vvIjlj5HmlofogIXjgIHml6XmnJ/vvInmjInmlofnp43lj5boiI3igJTigJTlj5HoqIDnqL/lkozlgKHorq7kuabph43np7DosJPkuI7mraPmlofvvIzkuIDoiKzkuI3lpZflj5HmlofmnLrlhbPnmoTlrozmlbTmoLzlvI/jgIIiLCLmraPmlofmjInmlofnp43nu4Tn",
    "u4fvvJrpgJrnn6XmjInnvJjnlLHjgIHkuovpobnjgIHopoHmsYLlhpnvvJvlgKHorq7kuabmjInog4zmma/jgIHlgKHorq7lhoXlrrnjgIHlj7flj6zlhpnvvJvlj5HoqIDnqL/mjInpl67lgJnlvJXlhaXjgIHnu4/pqozlgZrms5XjgIHooajmgIHmlLblsL7lhpnjgILlhpnlrozpu5jor7vkuIDpgY3vvIzor63msJTopoHlg4/pgqPkuKrouqvku73or7TnmoTor53jgIIiXSwiZXgiOnsicyI6IuS+i+mimO+8mumSiOWvueOAjOekvuWMuueLrOWxheiAgeS6uuWwsemkkOmavuOAjeeahOmXrumimO+8jOS4i+WIl+WvueetluacgOWPr+aTjeS9nOeahOaYr++8miIsIm8iOlsi5YWo56S+5Lya6YO96KaB5YWz5b+D54us5bGF6ICB5Lq6Iiwi5L6d5omY56S+5Yy66aOf5aCC5byA6K6+6ICB5bm06aSQ5qGM77yM5a+56KGM5Yqo5LiN5L6/55qE6ICB5Lq65o+Q5L6b6YCB6aSQ5LiK6Zeo5pyN5Yqh77yM5bm257uZ5LqI6YCC5b2T6KGl6LS0Iiwi5aSn5Yqb5byY5oms5bCK6ICB5pWs6ICB55qE5Lyg57uf576O5b63Iiwi6K6p6ICB5Lq66Ieq5bex5oOz5Yqe5rOV6Kej5Yaz5ZCD6aWt6Zeu6aKYIl0sImEiOjEsInciOiJCIOacieaYjuehruS4u+S9k++8iOekvuWMuumjn+Wggu+8ieOAgeWFt+S9k+aJi+aute+8iOiAgeW5tOmkkOahjCArIOmAgemkkCArIOihpei0tO+8ie+8jOiDveiQveWcsOaJp+ihjOOAgkHjgIFDIOmDveaYr+WPo+WPt+W8j+ihqOaAge+8jOayoeacieWFt+S9k+WBmuazle+8m0Qg5piO5pi+5LiN5ZCI6aKY5oSP44CCIn0sImV4MiI6eyJzIjoi5L6L6aKY5LqM77ya6KaB5YaZ5LiA5Lu944CK5YWz5LqO5Y+s5byA56S+5Yy6546v5aKD5pW05rK75bel5L2c5Lya6K6u55qE6YCa55+l44CL77yM5q2j5paH5pyA5oGw5b2T55qE57uT5p6E5piv77yaIiwibyI6WyLlhYjmipLmg4XvvIzlho3lj5nkuovvvIzmnIDlkI7orq7orroiLCLnvJjnlLHvvIjkuLrku4DkuYjlvIDkvJrvvIkrIOS6i+mhue+8iOaXtumXtOOAgeWcsOeCueOAgeWPguS8muS6uuWRmOOAgeiurumimO+8iSsg6KaB5rGC77yI5YeG5aSH5LiO6JC95a6e77yJIiwi5Y+q5YaZ5Lya6K6u5pe26Ze05ZKM5Zyw54K5Iiwi6YCa56+H6ZiQ6L+w546v5aKD5pW05rK755qE6YeN6KaB5oSP5LmJIl0sImEiOjEsInciOiLnrKzkuIDmraXorqTmlofnp43vvJrov5nmmK/pgJrnn6XvvIzmraPmlofnu5PmnoTmnInpgJrooYzop4TojIPjgILnrKzkuozmraXpgJDpobnlr7nnhafvvJrpgJrnn6XmraPmlofkuIDoiKzljIXmi6znvJjnlLHvvIjkuLrku4DkuYjlj5HpgJrnn6XvvInjgIHkuovpobnvvIjml7bpl7TjgIHlnLDngrnjgIHlj4LkvJrkurrlkZjjgIHkvJrorq7orq7popjvvInjgIHopoHmsYLvvIjlpoLkvZXokL3lrp7jgIHlh4blpIfku4DkuYjvvInvvIxCIOato+aYr+i/meS4que7k+aehOOAgkEg55qE5oqS5oOF5Y+Z5LqL5piv5pWj5paH5YaZ5rOV77ybQyDlj6rlianml7bpl7TlkozlnLDngrnvvIznvLrkuoborq7popjlkozopoHmsYLvvIzlt6XkvZzml6Dms5XokL3lrp7vvJtEIOmAmuevh+iusuaEj+S5ie+8jOayoeacieWPr+aJp+ihjOeahOS/oeaBr+OAguaJgOS7pemAiSBC44CCIn0sInRyYXBzIjpbIuWvueetlumHjOWHuueOsOOAjOaPkOmrmOiupOivhuOAgeWKoOW8uumihuWvvOOAgeWKoOWkp+WKm+W6puOAjei/meexu+S4h+iDveWPpe+8jOWNleeLrOaIkOadoeWfuuacrOS4jeW+l+WIhu+8jOW/hemhu+iQveWIsOWFt+S9k+WKqOS9nOS4iuOAgiIsIuWPkeiogOeov+OAgeWAoeiuruS5puS4gOiIrOS4jeWGmeWPkeaWh+acuuWFs+mCo+Wll+WujOaVtOagvOW8j++8m+i0r+W9u+aJp+ihjOmimOWFiOWIpOaWreaWh+enje+8jOWGjeWGs+WumuagvOW8j+imgee0oOOAgiIsIuWvueetluS4jeiDvei2iuS9je+8mumimOebruiuqeS9oOS7peadkeW5sumDqOOAgeekvuWMuuW3peS9nOS6uuWRmOeahOi6q+S7veaPkOWvueetlu+8jOWwseS4jeiDveWGmeOAjOWujOWWhOWbveWutueri+azleOAjei/meexu+i2heWHuuiBjOadg+eahOadoeebru+8jOi6q+S7veWGs+WumuWvueetlueahOi+ueeVjOOAgiJdLCJzdW0iOiLlr7nnrZbpopjlhYjliJfpl67popjlho3phY3lr7nnrZbvvIzmr4/mnaHlhpnlhajkuLvkvZPjgIHmiYvmrrXjgIHnm67nmoTvvIzmnaXmupDkuI3lh7rmnZDmlpnvvJvlhazmlofpopjlhYjorqTmlofnp43lho3lrprmoLzlvI/lkozmraPmlofnu5PmnoTvvIzor63msJTopoHlr7nouqvku73jgILnqbrllorlj6Plj7flkozmoLzlvI/plJnkvY3mmK/ov5nkuKTnsbvpopjm",
    "nIDlpKfnmoTkuKLliIbngrnjgIIiLCJxdWl6IjpbeyJzIjoi6ZKI5a+544CM5Yac5p2R55Sf5rS75Z6D5Zy+6ZqP5oSP5YC+5YCS44CN55qE6Zeu6aKY77yM5LiL5YiX5a+5562W5pyA5Y+v5pON5L2c55qE5piv77yaIiwibyI6WyLkuI3mlq3mj5Dpq5jlhpzmsJHnmoTnjq/kv53ntKDotKgiLCLmjInmnZHluoTop4TmqKHphY3lu7rlnoPlnL7mlLbpm4bngrnvvIzlrp7ooYzjgIzmiLfliIbnsbvjgIHmnZHmlLbpm4bjgIHplYfovazov5DjgI3vvIzlubblsIblnoPlnL7msrvnkIbnurPlhaXmnZHop4TmsJHnuqYiLCLov5vkuIDmraXliqDlpKflrqPkvKDmlZnogrLlipvluqYiLCLorqnlnoPlnL7oh6rnhLbpmY3op6PjgIHoh6rnlJ/oh6rnga0iXSwiYSI6MSwidyI6IkIg57uZ5Ye65LqG6K6+5pa96YWN572u44CB6L+Q6KGM5py65Yi25ZKM5Yi25bqm57qm5p2f77yM5YW35L2T5Y+v5omn6KGM44CCQeOAgUMg5YGc55WZ5Zyo5a6j5Lyg5Y+j5Y+35bGC6Z2i77ybRCDkuI3mmK/lr7nnrZbjgIIifSx7InMiOiLlgKHorq7kuabnmoTnu5PlsL7pg6jliIbpgJrluLjlupTor6Xlhpnku4DkuYjvvJ8iLCJvIjpbIuWFt+S9k+eahOihjOaUv+WRveS7pOWSjOWkhOe9muaOquaWvSIsIuaKiue9suWQjeWSjOaXpeacn+WGmeWcqOagh+mimOS4iuaWuSIsIuWPkeWHuuWPt+WPrOS4juWRvOWQge+8jOm8k+WKqOWkp+WutuihjOWKqOi1t+adpSIsIue9l+WIl+WAoeiuruWNleS9jeeahOWOhuWPsuayv+mdqSJdLCJhIjoyLCJ3Ijoi5YCh6K6u5Lmm55qE55uu55qE5piv5Yqo5ZGY5YCh6K6u5a+56LGh5YWx5ZCM6KGM5Yqo77yM57uT5bC+5Lul5Y+35Y+s44CB5ZG85ZCB5pS25p2f5piv5paH56eN54m554K544CC5ZG95Luk5aSE572a5piv6KGM5pS/5paH5Lmm55qE6K+t5rCU77yM5LiO5YCh6K6u5Lmm5LiN56ym44CCIn0seyJzIjoi5Zyo57uP6aqM5Lqk5rWB5Lya5LiK5Y+R6KiA77yM5Y+R6KiA56i/5byA5aS05pyA5oGw5b2T55qE5YaZ5rOV5piv77yaIiwibyI6WyLnm7TmjqXnvZfliJfmnKzljZXkvY3nmoTlkITpobnmlbDmja4iLCLnp7DosJPpl67lgJnjgIHoh6rmiJHku4vnu43vvIzlubbngrnmmI7lj5HoqIDkuLvpopgiLCLlhYjorrLkuIDkuKrkuI7kuLvpopjml6DlhbPnmoTnrJHor53mtLvot4PmsJTmsJsiLCLku6XjgIzmoLnmja7kuIrnuqfmlofku7bnsr7npZ7jgI3lvIDlpLTluIPnva7ku7vliqEiXSwiYSI6MSwidyI6IuWPkeiogOeov+mdouWQkeeOsOWcuuWQrOS8l++8jOW8gOWktOimgeacieensOiwk+WSjOmXruWAme+8jOS6pOS7o+i6q+S7veS4juS4u+mimO+8jOiHqueEtuW8leWFpeato+aWh+OAgkEg55Sf56Gs77yMQyDot5HpopjvvIxEIOaYr+mihuWvvOiusuivneW4g+e9ruW3peS9nOeahOWPo+WQu++8jOS4jeWQiOWPkeiogOWcuuaZr+OAgiJ9LHsicyI6IuadkOaWmeS4reW3suacieaYjuehruWItuW6pu+8jOS9huaJp+ihjOS4jeWIsOS9jeOAgeiQveWunuaJk+aKmOaJo+OAguaPkOWvueetluaXtuacgOaBsOW9k+eahOWGmeazleaYr++8miIsIm8iOlsi5Y+m6LW354KJ54G277yM5o+Q5Ye65LiA5aWX5YWo5paw55qE5Yi25bqmIiwi5Zu057uV5omn6KGM546v6IqC5YaZ77ya57uG5YyW6LSj5Lu75YiG5bel44CB5by65YyW55uR552j5qOA5p+l5LiO6ICD5qC46Zeu6LSjIiwi5b+955Wl6L+Z5LiA6Zeu6aKY77yM5Y+q5YaZ5YW25LuW6Zeu6aKYIiwi5Zyo5a+5562W5Lit5Y+q6YeN5aSN6Zeu6aKY77yM5LiN5YaZ5YGa5rOVIl0sImEiOjEsInciOiLpl67popjlh7rlnKjmiafooYzvvIzlr7nnrZblsLHopoHlr7nlh4bmiafooYzvvJrliIblt6XjgIHnm5HnnaPjgIHogIPmoLjpg73mmK/miafooYznjq/oioLnmoTmipPmiYvjgILlj6bnq4vmlrDliLbluqbnrZTpnZ7miYDpl67vvJtD44CBRCDnrYnkuo7mlL7lvIPov5nkuKrph4fngrnjgIIifSx7InMiOiLkuIDku73pgJrnn6XnmoTmraPmlofkuIDoiKzljIXmi6zlk6rkuInpg6jliIbvvJ8iLCJvIjpbIue8mOeUseOAgeS6i+mhueOAgeimgeaxgiIsIuaKkuaDheOAgeWPmeS6i+OAgeiuruiuuiIsIuagh+mimOOAgeebruW9leOAgemZhOWImSIsIuiDjOaZr+OAgee7k+iuuuOAgemZhOS7tiJdLCJhIjowLCJ3Ijoi6YCa55+l5q2j5paH55qE6YCa6KGM57uT5p6E5piv77ya5YWI5YaZ5Y+R5Ye66YCa55+l55qE57yY55Sx77yI5Li65LuA5LmI5Y+R77yJ77yM5YaN5YaZ6YCa55+l5LqL6aG577yI5YW35L2T5Yqe5LuA5LmI77yJ77yM5pyA5ZCO5YaZ5omn6KGM6KaB5rGC77yI5oCO5LmI6JC95a6e44CB",
    "5pe26ZmQ562J77yJ44CCIn1dfSx7ImlkIjoiTDE1IiwibW9kIjoi6KiA6K+t55CG6KejIiwidGl0bGUiOiLnu4boioLliKTmlq3kuI7moIfpopjpgInmi6kiLCJtaW5zIjo0NSwicmVhbCI6ZmFsc2UsImludHJvIjpbIui/meS4gOivvuaYr+eJh+autemYheivu+eahOWPpuWkluS4pOS4quW4uOingemimOWei+OAgue7huiKguWIpOaWremimOe7meS9oOS4gOauteivneWSjOWbm+S4quivtOazle+8jOiuqeS9oOWIpOaWreWTquS4quivtOazleS4juWOn+aWh+ebuOespu+8iOaIluS4jeebuOespu+8ie+8m+agh+mimOmAieaLqemimOiuqeS9oOe7meaWh+autemAieS4gOS4quacgOWQiOmAgueahOagh+mimOOAguS4pOexu+mimOmDveS4jemavu+8jOS9humDveeJueWIq+iDveaMluWdke+8jOaYr+iogOivremHjOmUmeivr+eOh+WBj+mrmOeahOmDqOWIhuOAgiIsIue7huiKgumimOeahOacrOi0qOaYr+aguOWvue+8muavj+S4qumAiemhuemDveaYr+S4gOWPpeWPr+S7peWbnuWOn+aWh+mqjOivgeeahOivne+8jOWvueW+l+S4iuWwseaYr+WvueeahO+8jOWvueS4jeS4iuWwseaYr+iiq+aUueWKqOi/h+eahOOAguaUueWKqOeahOaJi+azleWwseWbm+enje+8muWBt+aNouamguW/teOAgeaJqeWkp+aIlue8qeWwj+iMg+WbtOOAgeaUueWPmOaXtuaAgeOAgeWHreepuue8lumAoO+8jOi/meS4gOivvueahOaWueazleWwseaYr+S4k+mXqOWvueS7mOi/meWbm+enjeaJi+azleOAgiIsIuagh+mimOmimOeahOacrOi0qOaYr+amguaLrOWKoOaPkOeCvO+8muagh+mimOaXouimgee9qeS9j+aWh+auteiusueahOWvueixoe+8jOWPiOimgeW4puS4iuS9nOiAheeahOiQveeCue+8iOaYr+S7i+e7jeOAgeaYr+WRvOWQgeOAgei/mOaYr+itpuekuu+8ieOAguWPquamguaLrOeOsOixoeeahOagh+mimOW+gOW+gOW3ruS4gOWPo+awlOOAgiIsIuS4pOexu+mimOacieS4quWFseWQjOeahOe6quW+i++8muS4gOWIh+S7peWOn+aWh+S4uuWHhuOAgumAiemhueivtOW+l+WGjeWQiOaDheeQhu+8jOWOn+aWh+ayoeacie+8jOWwseaYr+mUmeeahO+8m+WOn+aWh+ivtOW+l+WGjeS4jei1t+ecvO+8jOS5n+aYr+WvueeahOOAgiJdLCJtZXRob2QiOlsi57uG6IqC6aKY6YCQ6aG55a6a5L2N77ya5LiN6KaB6YCa6K+75LiA6YGN5Yet5Y2w6LGh6YCJ77yM5oqK5Zub5Liq6YCJ6aG56YCQ5Liq5ou/5Zue5Y6f5paH5om+5a+55bqU5Y+l77yM5om+5Yiw5Y6f5Y+l5YaN6YCQ6K+N5q+U5a+544CCIiwi5q+U5a+555uv5Zub5aSE77ya5Li75L2T5o2i5rKh5o2i44CB6IyD5Zu05Y+Y5rKh5Y+Y77yI6YOo5YiG5Y+Y5YWo6YOo44CB5Y+v6IO95Y+Y5b+F54S277yJ44CB5pe25oCB5Y+Y5rKh5Y+Y77yI5bCG6KaB5Y+Y5bey57uP77yJ44CB5pyJ5rKh5pyJ5Y6f5paH5qC55pys5rKh5o+Q55qE5YaF5a6544CCIiwi5bim57ud5a+56K+N55qE6YCJ6aG55YWI5a2Y55aR77ya44CM5YWo6YOo44CB5omA5pyJ44CB5b275bqV44CB5ZSv5LiA44CB5a6M5YWo44CN5Ye6546w5pe277yM5LyY5YWI5Zue5Y6f5paH5qC45a+577yM5Y2B5pyJ5YWr5Lmd5piv6IyD5Zu06KKr5omp5aSn5LqG44CCIiwi6Zeu5rOV5YWI55yL5riF77ya6Zeu44CM6K+05rOV5q2j56Gu55qE5piv44CN6YCJ5a+555qE77yM6Zeu44CM6K+05rOV6ZSZ6K+v55qE5piv44CN6YCJ6ZSZ55qE77yM5Zyo6aKY5bmy5LiK5oqK44CM6ZSZ6K+v44CN5Lik5Liq5a2X5ZyI5Ye65p2l77yM6Ziy5q2i5oOv5oCn6YCJ5Y+N44CCIiwi5qCH6aKY6aKY5Lik5q2l562b77ya5YWI55yL5Li76aKY5a+56LGh5a+55LiN5a+577yI5paH5q616K6y5LuA5LmI77yM5qCH6aKY5b+F6aG75Ye6546w5LuA5LmI77yJ77yM5YaN55yL6JC954K55YeG5LiN5YeG77yI5L2c6ICF5piv5LuL57uN57uP6aqM6L+Y5piv5Y+R5Ye65ZG85ZCB77yJ77yM5Lik5YWz6YO96L+H55qE5omN5piv5pyA5L2z5qCH6aKY44CCIiwi5qCH6aKY57qg57uT5pe26YCJ5pu05YW35L2T55qE77ya5aSq5a695rOb55qE5qCH6aKY77yI5q+U5aaC44CM6LCI5Y+R5bGV44CN77yJ572p5LiN5L2P5paH5q6177yM5aSq56qE55qE5Y+q5oqT5L2P5LiA5Liq5LqL5L6L77yM6YO95LiN5aaC5a+56LGh5Yqg6JC954K56b2Q5YWo55qE6YKj5Liq44CCIl0sImV4Ijp7InMiOiLkvovpopjvvJrmn5DluILlnKjogIHml6flsI/ljLrmlLnpgKDkuK3lkIzmraXphY3lu7rnpL7ljLrpo5/loILvvIzogIHkurrmraXooYzljYHliIbpkp/lsLHog73lkIPkuIrng63kuY7ppa3vvIzku7fmoLzov5jmnInooaXo",
    "tLTjgILov5DokKXkuIDlubTmnaXvvIzpo5/loILml6XlnYfmjqXlvoUgMzAwIOWkmuS6uuasoe+8jOWRqOi+ueWwj+mkkOmmhueahOeUn+aEj+WPjeiAjOS5n+WlveS6hui1t+adpeKAlOKAlOS4jeWwkeW5tOi9u+S6uuS4i+ePreWQjumhuui3r+WwseadpeWQg+mlreOAgui/meauteaWh+Wtl+acgOmAguWQiOeahOagh+mimOaYr++8miIsIm8iOlsi6ICB5pen5bCP5Yy65pS56YCg5YWo6Z2i5o+Q6YCfIiwi56S+5Yy66aOf5aCC5pqW6IOD5pu05pqW5b+DIiwi5bCP6aSQ6aaG55Sf5oSP6LaK5p2l6LaK5aW9Iiwi6ICB5bm05Lq65ZCD6aWt6Zeu6aKY5b275bqV6Kej5YazIl0sImEiOjEsInciOiLmlofmrrXkuLvpopjmmK/npL7ljLrpo5/loILvvIzokL3ngrnmmK/lroPnu5nogIHkurrlkozlkajovrnluKbmnaXnmoTlpb3lpITvvIzjgIzmmpbog4Pmm7Tmmpblv4PjgI3kuKTlpLTpg73nvankvY/kuobjgIJBIOayoeeCueWHuumjn+Wggu+8m0Mg5Y+q5oqT5pyr5bC+55qE57uG6IqC77ybRCDnmoTjgIzlvbvlupXop6PlhrPjgI3ljp/mlofmsqHor7TvvIzov4flpLTkuobjgIIifSwiZXgyIjp7InMiOiLkvovpopjkuozvvJrmn5Dljr/lvJXov5vkvJjotKjnqLvnp43lkI7vvIzmsLTnqLvkuqnkuqfmj5Dpq5jkuobkuKTmiJDjgILkvYbnlLHkuo7phY3lpZfng5jlubLorr7mlr3kuI3otrPvvIzkuLDmlLblraPku43mnInkuI3lsJHnqLvosLflm6Dmmb7mmZLkuI3lj4rogIzpnInlj5jjgILmoLnmja7ov5nmrrXmloflrZfvvIzkuIvliJfor7Tms5XmraPnoa7nmoTmmK/vvJoiLCJvIjpbIuivpeWOv+awtOeou+S6qeS6p+aPkOmrmOS6huS4ieaIkCIsIueou+iwt+mcieWPmOaYr+WboOS4uueou+enjei0qOmHj+W3riIsIueDmOW5suiuvuaWveS4jei2s+aYr+S4sOaUtuWQjueahOmavumimOS5i+S4gCIsIuivpeWOv+eahOawtOeou+WFqOmDqOmcieWPmCJdLCJhIjoyLCJ3Ijoi56ys5LiA5q2l5piO56Gu5pa55rOV77ya57uG6IqC6aKY6YCQ6aG55Zue5Y6f5paH5a6a5L2N5q+U5a+544CCQSDor7Tkuqnkuqfmj5Dpq5jkuInmiJDvvIzljp/mlofmmK/kuKTmiJDvvIzmlbDlrZfooqvmlLnvvIzplJnjgIJCIOivtOmcieWPmOaYr+WboOS4uueou+enjei0qOmHj+W3ru+8jOWOn+aWh+ivtOW8lei/m+eahOaYr+S8mOi0qOeou+enje+8jOmcieWPmOWOn+WboOaYr+aZvuaZkuS4jeWPiuOAgeeDmOW5suiuvuaWveS4jei2s++8jOW8oOWGoOadjuaItO+8jOmUmeOAgkMg6K+054OY5bmy6K6+5pa95LiN6Laz5piv5Liw5pS25ZCO55qE6Zq+6aKY5LmL5LiA77yM5LiO5Y6f5paH44CM6YWN5aWX54OY5bmy6K6+5pa95LiN6Laz77yM5LuN5pyJ56i76LC36ZyJ5Y+Y44CN5a6M5YWo5a+55bqU77yM5a+544CCRCDor7TmsLTnqLvlhajpg6jpnInlj5jvvIzljp/mlofmmK/jgIzkuI3lsJHjgI3vvIzojIPlm7TooqvmianlpKfvvIzplJnjgILmiYDku6XpgIkgQ+OAgiJ9LCJ0cmFwcyI6WyLnu4boioLpopjph4zluKbjgIzlhajpg6jjgIHmiYDmnInjgIHlvbvlupXjgIHllK/kuIDjgI3nmoTpgInpobnlhYjmiZPkuKrpl67lj7fvvIzljp/mloflvoDlvoDlj6ror7Tkuobpg6jliIbmiJblj6/og73jgIIiLCLpl67jgIzor7Tms5XplJnor6/nmoTmmK/jgI3ml7bliKvmjInmg6/mgKfpgInlr7nnmoTvvJrlhYjmiorlm5vkuKrpgInpobnpgJDkuKrliKTnnJ/lgYfvvIzlho3pgInpgqPkuKrlgYfnmoTjgIIiLCLnu4boioLpopjph4zjgIznuqbjgIHlt6blj7PjgIHlpKflpJrjgIHpg6jliIbjgI3ov5nnsbvmqKHns4ror43ooqvmgoTmgoTliKDmjonvvIzpgInpobnlsLHku47lr7nlj5jplJnvvJrljp/mlofor7TjgIzlpKflpJrjgI3vvIzpgInpobnor7TjgIzpg73jgI3vvIzkuIDlrZfkuYvlt67mgKfotKjlhajlj5jjgIIiXSwic3VtIjoi57uG6IqC6aKY6YCQ6aG55Zue5Y6f5paH5qC45a+577yM5LiT6Ziy5YG35o2i5qaC5b+144CB5YG35o2i6IyD5Zu044CB5YG35o2i5pe25oCB44CB5peg5Lit55Sf5pyJ5Zub56eN5omL5rOV77yM57ud5a+56K+N6YCJ6aG55YWI5a2Y55aR77yb5qCH6aKY6aKY6KaB5ZCM5pe2572p5L2P5Li76aKY5a+56LGh5ZKM5L2c6ICF6JC954K544CC5Lik57G76aKY6YO95Y+q6K6k5Y6f5paH77yM5LiN6K6k5oOF55CG44CCIiwicXVpeiI6W3sicyI6Iui/keW5tOadpe+8jOWkmuWcsOWcqOiAgeaXp+Wwj+WMuuaUuemAoOS4reWQjOatpeW7uuiuvuWPo+iii+WFrOWbreOAgui/meS6m+WFrOWbremdouenr+iZveWwj++8jOWNtOWkp+WkmumAieWdgOWcqOWx",
    "heawkeatpeihjCA1IOWIhumSn+WPr+i+vueahOS9jee9ru+8jOW5tumFjeacieWBpei6q+WZqOadkOWSjOS8kemXsuW6p+akheOAguiwg+afpeaYvuekuu+8jOWPo+iii+WFrOWbreW7uuaIkOWQju+8jOWRqOi+ueWxheawkeaXpeWdh+aIt+Wklua0u+WKqOaXtumXtOaYjuaYvuWinuWKoOOAguagueaNrui/meauteaWh+Wtl++8jOS4i+WIl+ivtOazleato+ehrueahOaYr++8miIsIm8iOlsi5Y+j6KKL5YWs5Zut55qE6Z2i56ev6YO95b6I5aSnIiwi5Y+j6KKL5YWs5Zut5aSa5bu65Zyo5bGF5rCR5q2l6KGM5Y+v6L6+55qE5L2N572uIiwi5Y+j6KKL5YWs5Zut5bu65oiQ5ZCO5bGF5rCR5oi35aSW5rS75Yqo5pe26Ze05YeP5bCRIiwi5Y+j6KKL5YWs5Zut5Y+q6YWN5aSH5LqG5YGl6Lqr5Zmo5p2QIl0sImEiOjEsInciOiJCIOS4juWOn+aWh+OAjOWkp+WkmumAieWdgOWcqOWxheawkeatpeihjCA1IOWIhumSn+WPr+i+vueahOS9jee9ruOAjeWujOWFqOWvueW6lOOAgkEg5LiO44CM6Z2i56ev6Jm95bCP44CN55u45Y+N77ybQyDkuI7jgIzmmI7mmL7lop7liqDjgI3nm7jlj43vvJtEIOa8j+S6huWOn+aWh+W5tuWIl+eahOS8kemXsuW6p+akhe+8jOOAjOWPquOAjeWtl+aKiuiMg+WbtOivtOeqhOS6huOAgiJ9LHsicyI6IuS4uuWHj+WwkeW/q+mAkuWMheijhea1qui0ue+8jOWkmuWutueUteWVhuS8geS4muW8gOWni+S9v+eUqOWPr+W+queOr+W/q+mAkueuse+8mueuseWtkOeUseiAkOeUqOadkOaWmeWItuaIkO+8jOa2iOi0ueiAheetvuaUtuWQjueUseW/q+mAkuWRmOWbnuaUtu+8jOa4hea0l+a2iOavkuWQjuWGjeasoeaKleWFpeS9v+eUqOOAguivleeCueS4gOW5tO+8jOWNleS4queuseWtkOW5s+Wdh+W+queOr+S9v+eUqCA4IOasoe+8jOivleeCueWMuuWfn+eahOe6uOeuseeUqOmHj+aYjuaYvuS4i+mZjeOAgui/meauteaWh+Wtl+acgOmAguWQiOeahOagh+mimOaYr++8miIsIm8iOlsi5Y+v5b6q546v5b+r6YCS566x5Yqp5Yqb5YyF6KOF5YeP6YePIiwi5b+r6YCS6KGM5Lia6KeE5qih5oyB57ut5omp5aSnIiwi5raI6LS56ICF5LiN5YaN5L2/55So57q4566xIiwi5b+r6YCS5Zue5pS256uZ54K56YGN5biD5YWo5Zu9Il0sImEiOjAsInciOiLmlofmrrXorrLnmoTmmK/lj6/lvqrnjq/lv6vpgJLnrrHnmoTlgZrms5Xlkozlh4/ph4/mlYjmnpzvvIxBIOaKiuS4u+mimOWvueixoeWSjOiQveeCuemDvee9qeS9j+S6huOAgkLjgIFEIOWOn+aWh+mDveayoeacieaPkO+8m0Mg55qE44CM5LiN5YaN5L2/55So44CN5LiO44CM57q4566x55So6YeP5piO5pi+5LiL6ZmN44CN5LiN5piv5LiA5Zue5LqL77yM6L+H5aS05LqG44CCIn0seyJzIjoi6Ieq5LuK5bm05pqR5pyf6LW377yM55yB5Y2a54mp6aaG5q+P5ZGo5LqU44CB5ZGo5YWt5bu25pe25byA5pS+6IezIDIxIOaXtu+8jOW5tuWinuiuvuWknOmXtOiusuino+WcuuasoeOAguW7tuaXtuacn+mXtO+8jOaWh+WIm+WVhuW6l+WQjOatpeiQpeS4mu+8jOS9huW6k+aIv+WMuuWfn+S4jeWvueWkluW8gOaUvuOAguagueaNrui/meauteaWh+Wtl++8jOS4i+WIl+ivtOazlemUmeivr+eahOaYr++8miIsIm8iOlsi5ZGo5LqU5Y+v5Lul5Y+C6KeC6IezIDIxIOaXtiIsIuW7tuaXtuacn+mXtOWinuiuvuS6huWknOmXtOiusuinoyIsIuaWh+WIm+WVhuW6l+WcqOW7tuaXtuacn+mXtOiQpeS4miIsIuW6k+aIv+WMuuWfn+WcqOWknOmXtOWvueWkluW8gOaUviJdLCJhIjozLCJ3Ijoi5pys6aKY6YCJ6K+05rOV6ZSZ6K+v55qE5LiA6aG544CC5Y6f5paH5piO56Gu6K+05bqT5oi/5Yy65Z+f5LiN5a+55aSW5byA5pS+77yMRCDkuI7ljp/mlofmraPlpb3nm7jlj43jgIJB44CBQuOAgUMg6YO96IO95Zyo5Y6f5paH6YeM5om+5Yiw5a+55bqU6KGo6L+w44CCIn0seyJzIjoi5YCf5Yqp5Y2r5pif6YGl5oSf5oqA5pyv77yM5Yac5Lia6YOo6Zeo5Y+v5Lul5a6a5pyf6I635Y+W5aSn6IyD5Zu055qE5L2c54mp6ZW/5Yq/5b2x5YOP77yM5Y+K5pe25Y+R546w55eF6Jmr5a6z5ZKM5pex5oOF44CC6L+Z6aG55oqA5pyv5bCx5YOP57uZ5Yac55Sw6KOF5LiK5LqG44CM5Y2D6YeM55y844CN77yM5Z2Q5Zyo5Yqe5YWs5a6k6YeM5bCx6IO95o6M5o+h5Y2D6YeM5LmL5aSW55qE5bqE56i85oOF5Ya144CC5paH5q615Lit44CM5Y2D6YeM55y844CN5oyH55qE5piv77yaIiwibyI6WyLkuIDnp43op4Llr5/lhpznlLDnmoTmnJvov5zplZwiLCLog73ov5zot53nprvnm5HmtYvlhpznlLDmg4XlhrXnmoTpgaXmhJ/mioDmnK8iLCLotJ/otKPl",
    "lrfmtJLkvZzkuJrnmoTml6DkurrmnLoiLCLmj5DliY3pooTmiqXlpKnmsJTnmoTmsJTosaHns7vnu58iXSwiYSI6MSwidyI6IuOAjOWNg+mHjOecvOOAjeaYr+avlOWWu+ivtOazle+8jOaMh+S7o+eahOWwseaYr+WJjeaWh+eahOWNq+aYn+mBpeaEn+aKgOacr++8mui/nOi3neemu+OAgeWkp+iMg+WbtOWcsOebkea1i+S9nOeJqemVv+WKv+OAgkEg5piv5a2X6Z2i6K+v6K+777ybQ+OAgUQg5Y6f5paH6YO95rKh5pyJ5Ye6546w44CCIn0seyJzIjoi5p+Q56S+5Yy6IDYwIOWygeS7peS4iuiAgeS6uuWNoOWxheawkeaAu+aVsOeahOS4pOaIkO+8jOWFtuS4reWPguWKoOi/h+aZuuiDveaJi+acuuWfueiureeahOiAgeS6uuWNoOiAgeS6uuaAu+aVsOeahOS4gOWNiuOAguagueaNrui/meauteaWh+Wtl++8jOWPr+S7peaOqOWHuu+8miIsIm8iOlsi5Y+C5Yqg5Z+56K6t55qE6ICB5Lq657qm5Y2g5bGF5rCR5oC75pWw55qE5LiA5oiQIiwi5Y+C5Yqg5Z+56K6t55qE6ICB5Lq657qm5Y2g5bGF5rCR5oC75pWw55qE5Lik5oiQIiwi5YWo56S+5Yy65LiA5Y2K5bGF5rCR5Y+C5Yqg5LqG5Z+56K6tIiwi5rKh5pyJ5Y+C5Yqg5Z+56K6t55qE6ICB5Lq65LiN5Lya55So5pm66IO95omL5py6Il0sImEiOjAsInciOiLkuKTmiJAgw5cg5LiA5Y2KID0g5LiA5oiQ77yMQSDmraPnoa7jgIJCIOaKiuWfuuaVsOW8hOmUmeS6hu+8iOS4pOaIkOaYr+iAgeS6uuWNoOWxheawkeeahOavlOS+i++8ie+8m0Mg55qE5LiA5Y2K5piv5Y2g6ICB5Lq65oC75pWw55qE5LiA5Y2K77yM5LiN5piv5Y2g5bGF5rCR55qE5LiA5Y2K77ybRCDljp/mlofmsqHor7TvvIzlsZ7kuo7ml6DkuK3nlJ/mnInjgIIifV19LHsiaWQiOiJMMTYiLCJtb2QiOiLliKTmlq3mjqjnkIYiLCJ0aXRsZSI6Iuecn+WBh+aOqOeQhuS4juactOe0oOmAu+i+kSIsIm1pbnMiOjUwLCJyZWFsIjpmYWxzZSwiaW50cm8iOlsi6L+Z5LiA6K++5piv6YC76L6R5Yik5pat6YeM5pyA5YOP5ri45oiP55qE5LiA57G744CC55yf5YGH5o6o55CG77ya5Yeg5Liq5Lq66K+06K+d77yM5bey55+l5YW25Lit5Y+q5pyJ5LiA5Y+l77yI5oiW5Yeg5Y+l77yJ5piv55yf6K+d77yM6K6p5L2g5o6o5Ye65LqL5a6e44CC5py057Sg6YC76L6R77ya57uZ5L2g5LiA5aCG5p2h5Lu277yM6K6p5L2g5oqK5Lq654mp44CB54mp5ZOB44CB5ZCN5qyh5LiA5LiA5a+55bqU6LW35p2l44CC5Lik57G76aKY6YO95LiN6ZyA6KaB5YWs5byP77yM6ZyA6KaB55qE5piv56qB56C05Y+j44CCIiwi5YWI55CG6Kej5LiA5Liq5qC45b+D5qaC5b+177ya55+b55u+5YWz57O744CC44CM5Yag5Yab5piv5LmZ44CN5ZKM44CM5Yag5Yab5LiN5piv5LmZ44CN5bCx5piv5LiA5a+555+b55u+4oCU4oCU5Lik6ICF5b+F5pyJ5LiA55yf5LiA5YGH77yM5LiN5aSa5LiN5bCR44CC55yf5YGH6aKY55qE5p2h5Lu277yI5Y+q5pyJ5LiA55yf44CB5Y+q5pyJ5LiA5YGH77yJ5Yeg5LmO5oC75piv5YWI55So5Zyo55+b55u+5a+56Lqr5LiK77yM6L+Z5piv5Lmd5oiQ55yf5YGH6aKY55qE56qB56C05Y+j44CCIiwi5py057Sg6YC76L6R55qE5qC45b+D5qaC5b+15piv44CM56Gu5a6a5L+h5oGv44CN77ya5p2h5Lu26YeM6IO955u05o6l6ZKJ5q275LiA5Liq5L2N572u44CB5oiW5o6S6Zmk5LiA5aSn5Y2K5Y+v6IO95oCn55qE6YKj5Y+l6K+d44CC5q+U5aaC44CM5LiB5piv5pyA5ZCO5LiA5ZCN44CN55u05o6l5Y2g5o6J56ys5Zub5ZCN77yM5Ymp5LiL55qE6YCJ5oup56uL5Yi75Y+Y5bCR44CC5LuO5pyA56Gu5a6a55qE5p2h5Lu25YWl5omL77yM5piv6L+Z57G76aKY55qE6YCa55So5omT5rOV44CCIiwi5Lik57G76aKY6L+Y5pyJ5Liq5YWx5ZCM55qE5pS25bC+5Yqo5L2c77ya5o6o5Ye657uT6K665ZCO5LiA5a6a5Luj5Zue5Y676aqM566X5LiA6YGN77yM55yf6K+d5Lq65pWw5a+55LiN5a+544CB5q+P5Liq5p2h5Lu25ruh5LiN5ruh6Laz77yM6aqM566X6YCa6L+H5omN566X5YGa5a6M44CCIl0sIm1ldGhvZCI6WyLnnJ/lgYfpopjlhYjmib7nn5vnm77lr7nvvJrmiormr4/kuKrkurrnmoTor53liJflh7rmnaXvvIzkuKTkuKTmr5Tlr7nvvIzmib7jgIzmmK8gQeOAjeS4juOAjOS4jeaYryBB44CN6L+Z56eN5q2j6Z2i5a+55pKe55qE5LiA5a+577yM5a6D5Lus5b+F5pyJ5LiA55yf5LiA5YGH44CCIiwi55So5oC75pWw5a6a5YW25L2Z77ya5Y+q5pyJ5LiA55yf5pe277yM55+b55u+5a+55Y2g5o6J6YKj5Liq55yf6K+d5ZCN6aKd77yM5a+55aSW55qE5Lq66K+055qE5YWo5piv5YGH",
    "6K+d77yb5Y+q5pyJ5LiA5YGH5pe25ZCM55CG77yM5a+55aSW55qE5Lq66K+055qE5YWo5piv55yf6K+d44CC5LuO6L+Z5Lqb5bey5a6a55yf5YGH55qE6K+d6YeM5om+56qB56C05Y+j44CCIiwi6aG6552A5YGH6K+d5Y+N5o6o77ya5p+Q5Y+l6K+d5piv5YGH6K+d77yM5a6D55qE5Y+N6Z2i5bCx5piv5LqL5a6e44CC5q+U5aaC44CM5Yag5Yab5LiN5piv5LiZ44CN5Li65YGH77yM5LqL5a6e5bCx5piv5Yag5Yab5piv5LiZ44CC5oqK5o6o5Ye65p2l55qE5LqL5a6e6YCQ5p2h5YaZ5LiL5p2l44CCIiwi5Luj5Zue6aqM566X55yf6K+d5pWw77ya5oqK57uT6K665Luj5Zue5q+P5Liq5Lq655qE6K+d77yM5pWw5LiA5pWw55yf6K+d5Liq5pWw5LiO6aKY5bmy5p2h5Lu25piv5ZCm5LiA6Ie077yM5a+55LiN5LiK5bCx6K+05piO5YmN6Z2i5o6o6ZSZ5LqG77yM6YeN5p2l44CCIiwi5py057Sg6YC76L6R5YWI5oqi56Gu5a6a5L+h5oGv77ya5Ye6546w5qyh5pWw5pyA5aSa55qE5YWD57Sg44CB5bim44CM5pyA44CB56ys5LiA44CB5pyA5ZCO44CB5ZSv5LiA44CN55qE6K+d44CB55u05o6l54K55ZCN5L2N572u55qE6K+d77yM5YWI5aSE55CG77yM5oqK6IO95a6a55qE5YWI5a6a5LiL5p2l44CCIiwi5YiX6KGo5qC86YCQ5qC85o6S6Zmk77ya5Lq654mp5LiA6KGM44CB5bGe5oCn5LiA5YiX77yM56Gu5a6a55qE5omT5Yu+44CB5o6S6Zmk55qE5omT5Y+J77yM6KGo5qC85aGr5Yiw5pyA5ZCO77yM562U5qGI6Ieq5bex5Lya5rWu5Ye65p2l77yb5o6o5LiN5Yqo5pe25YGH6K6+5LiA5Liq5qC85a2Q5b6A5LiL6LWw77yM55+b55u+5LqG5bCx5o2i44CCIl0sImV4Ijp7InMiOiLkvovpopjvvJrnlLLjgIHkuZnjgIHkuJnkuInkurrkuK3lj6rmnInkuIDkurror7TnnJ/or53jgILnlLLor7TvvJrjgIzlhqDlhpvmmK/kuZnjgILjgI3kuZnor7TvvJrjgIzlhqDlhpvkuI3mmK/miJHjgILjgI3kuJnor7TvvJrjgIzlhqDlhpvkuI3mmK/kuZnjgILjgI3lhqDlhpvlj6rmnInkuIDkurrjgILpgqPkuYjor7TnnJ/or53nmoTmmK/osIHvvJ8iLCJvIjpbIueUsiIsIuS5mSIsIuS4mSIsIuaXoOazleWIpOaWrSJdLCJhIjowLCJ3Ijoi55Sy6K+044CM5piv5LmZ44CN44CB5LiZ6K+044CM5LiN5piv5LmZ44CN77yM5piv5LiA5a+555+b55u+5YWz57O777yM5b+F5pyJ5LiA55yf5LiA5YGH44CC6aKY5bmy6K+05Y+q5pyJ5LiA5Lq66K+055yf6K+d77yM6YKj5LmI5LmZ6K+055qE5b+F5piv5YGH6K+d44CC5LmZ6K+044CM5Yag5Yab5LiN5piv5oiR44CN5Li65YGH77yM6K+05piO5Yag5Yab5bCx5piv5LmZ44CC5Luj5Zue6aqM6K+B77ya55Sy55qE6K+d5Li655yf77yM5LmZ44CB5LiZ55qE6K+d5Li65YGH77yM5q2j5aW95Y+q5pyJ55Sy5LiA5Lq66K+055yf6K+d44CC6K6w5L2P77ya5om+55+b55u+5Y+q5piv56ys5LiA5q2l77yM57uT6K665LiA5a6a6KaB5Luj5Zue5Y675pWw5LiA6YGN55yf6K+d5Lq65pWw44CCIn0sImV4MiI6eyJzIjoi5L6L6aKY5LqM77ya55Sy44CB5LmZ44CB5LiZ44CB5LiB5Zub5Lq654yc5rWL5q+U6LWb5Yag5Yab44CC55Sy6K+077ya44CM5Yag5Yab5piv5LmZ44CC44CN5LmZ6K+077ya44CM5Yag5Yab5LiN5piv5oiR44CC44CN5LiZ6K+077ya44CM5Yag5Yab5LiN5piv5LmZ44CC44CN5LiB6K+077ya44CM5Yag5Yab5piv55Sy44CC44CN5bey55+l5Zub5Lq65Lit5Y+q5pyJ5LiA5Lq66K+05YGH6K+d77yM5Yag5Yab5piv77yaIiwibyI6WyLnlLIiLCLkuZkiLCLkuJkiLCLkuIEiXSwiYSI6MCwidyI6IuesrOS4gOatpeaJvuefm+ebvuWvue+8mueUsuivtOOAjOWGoOWGm+aYr+S5meOAjeOAgeS4meivtOOAjOWGoOWGm+S4jeaYr+S5meOAje+8jOato+mdouWvueaSnu+8jOW/heacieS4gOecn+S4gOWBh+OAguesrOS6jOatpeeUqOaAu+aVsOWumuS9je+8mumimOW5suivtOWPquacieS4gOS6uuivtOWBh+ivne+8jOi/meS4quWBh+ivneWQjemineW/heWcqOeUsuOAgeS4meS5i+S4re+8jOaJgOS7peS5meOAgeS4geivtOeahOmDveaYr+ecn+ivneOAguesrOS4ieatpemhuuecn+ivneaOqO+8muS4geivtOOAjOWGoOWGm+aYr+eUsuOAjeS4uuecn++8jOe7k+iuuuebtOaOpeWHuuadpeKAlOKAlOWGoOWGm+aYr+eUsu+8m+S5meeahOivneOAjOWGoOWGm+S4jeaYr+aIkeOAjeS5n+S4uuecn++8jOiHqua0veOAguesrOWbm+atpeS7o+WbnumqjOeul++8mueUsueahOivneS4uuWBh++8jOS5meOAgeS4meOAgeS4geS4uuecn++8jOaBsOWlveS4gOWBh++8",
    "jOS4jumimOW5suS4gOiHtOOAguaJgOS7peWGoOWGm+aYr+eUsu+8jOmAiSBB44CCIn0sInRyYXBzIjpbIuOAjOWPquacieS4gOecn+OAjeWSjOOAjOWPquacieS4gOWBh+OAjeeqgeegtOWPo+ebuOWQjOOAgeaOqOazleebuOWPje+8muWPquacieS4gOWBh+aXtu+8jOefm+ebvuWvueS5i+WklueahOmDveaYr+ecn+ivneOAgiIsIuactOe0oOmAu+i+kemimOmHjOOAjOS4jeaYr+acgOWkp+S5n+S4jeaYr+acgOWwj+OAjei/meexu+ivneaYr+WcqOe7meS4remXtOS9jee9rueVmeagh+iusO+8jOeci+WIsOWwseimgeeUqOS4iuOAgiIsIuOAjOacieS6m+aYr+OAjeWSjOOAjOacieS6m+S4jeaYr+OAjeS4jeaYr+efm+ebvuWFs+ezu++8jOS4pOiAheWPr+S7peWQjOecn++8m+OAjOaJgOacieaYr+OAjeWSjOOAjOaJgOacieS4jeaYr+OAjeS5n+S4jeaYr+efm+ebvu+8jOaYr+WPjeWvueWFs+ezu++8jOWPr+S7peWQjOWBh+OAguiupOmUmeWFs+ezu+exu+Wei++8jOaVtOmimOW0qeebmOOAgiJdLCJzdW0iOiLnnJ/lgYfmjqjnkIblhYjmib7nn5vnm77lr7nvvIznlKjnnJ/or53vvIjlgYfor53vvInmgLvmlbDplIHlrprlhbbkvZnkurrnmoTnnJ/lgYfvvIzlho3lj43mjqjkuovlrp7jgIHku6Plm57pqoznrpfvvJvmnLTntKDpgLvovpHlhYjmiqLnoa7lrprkv6Hmga/vvIzliJfooajmoLzpgJDmoLzmjpLpmaTjgILkuKTnsbvpopjnmoTnu5Porrrpg73opoHpqoznrpfov4fmiY3nrpfmlbDjgIIiLCJxdWl6IjpbeyJzIjoi55Sy44CB5LmZ44CB5LiZ44CB5LiB5Zub5Lq654yc5rWL5q+U6LWb5Yag5Yab44CC55Sy6K+077ya44CM5Yag5Yab5piv5LmZ44CC44CN5LmZ6K+077ya44CM5Yag5Yab5LiN5piv5oiR44CC44CN5LiZ6K+077ya44CM5Yag5Yab5piv55Sy44CC44CN5LiB6K+077ya44CM5Yag5Yab5LiN5piv5LiZ44CC44CN5bey55+l5Y+q5pyJ5LiA5Lq66K+055yf6K+d77yM5Yag5Yab5piv77yaIiwibyI6WyLnlLIiLCLkuZkiLCLkuJkiLCLkuIEiXSwiYSI6MiwidyI6IueUsu+8iOaYr+S5me+8ieS4juS5me+8iOS4jeaYr+S5me+8ieaYr+efm+ebvuWFs+ezu++8jOS4gOecn+S4gOWBh++8jOecn+ivneWcqOS4pOS6uuS5i+S4re+8jOaJgOS7peS4meOAgeS4geivtOeahOmDveaYr+WBh+ivneOAguS4geivtOOAjOS4jeaYr+S4meOAjeS4uuWBh++8jOaOqOWHuuWGoOWGm+aYr+S4me+8m+mqjOivge+8muS5meeahOivneS4uuecn++8jOeUsuOAgeS4meOAgeS4geS4uuWBh++8jOato+WlveS4gOS6uuivtOecn+ivneOAgiJ9LHsicyI6Iue6ouOAgeeZveOAgea3t+S4ieS4quebkuWtkOWIhuWIq+ijheedgOe6oueQg+OAgeeZveeQg+WSjOe6oueZvea3t+WQiOeQg++8iOavj+ebkuS4gOenje+8ie+8jOebkuS4iui0tOacieOAjOe6ouOAjeOAjOeZveOAjeOAjOa3t+WQiOOAjeS4ieW8oOagh+etvu+8jOS9huS4ieW8oOagh+etvuWFqOmDqOi0tOmUmeS6huOAguagueaNrui/meS4gOadoeS7tu+8jOWPr+S7peehruWumueahOaYr++8miIsIm8iOlsi6LS044CM5re35ZCI44CN5qCH562+55qE55uS5a2Q6KOF55qE5LiA5a6a5piv5re35ZCI55CDIiwi6LS044CM5re35ZCI44CN5qCH562+55qE55uS5a2Q6KOF55qE5LiA5a6a5LiN5piv5re35ZCI55CDIiwi6LS044CM57qi44CN5qCH562+55qE55uS5a2Q6KOF55qE5LiA5a6a5piv57qi55CDIiwi5LiJ55uS5YaF5a655a6M5YWo5peg5rOV5Yik5patIl0sImEiOjEsInciOiLmoIfnrb7lhajpg6jotLTplJnvvIzmhI/lkbPnnYDmr4/nm5LlhoXlrrnpg73kuI7moIfnrb7kuI3nrKbvvJrotLTjgIzmt7flkIjjgI3moIfnrb7nmoTnm5LlrZDoo4XnmoTogq/lrprkuI3mmK/mt7flkIjnkIPvvIzlj6rog73mmK/nuq/nuqLmiJbnuq/nmb3jgIJB44CBQyDkuI7jgIzlhajpg6jotLTplJnjgI3nm7TmjqXlhrLnqoHvvJtEIOivtOW+l+i/h+WktO+8jOS7jui/meebkuaRuOS4gOS4queQg+WwseiDveaKiuS4ieebkuWFqOmDqOWumuS4i+adpeOAgiJ9LHsicyI6IueUsuOAgeS5meOAgeS4meOAgeS4geWbm+S6uuWPguWKoOi3keatpeavlOi1m++8jOayoeacieW5tuWIl+WQjeasoeOAguW3suefpe+8mueUsuS4jeWcqOesrOS4gOWQje+8jOS5n+S4jeWcqOacgOWQjuS4gOWQje+8m+S5meeahOWQjeasoeWcqOS4meWJjemdou+8m+S4geaYr+acgOWQjuS4gOWQjeOAgueUseatpOS4gOWumuWPr+S7peaOqOWHuu+8miIsIm8iOlsi55Sy5piv56ys5LqM5ZCNIiwi5LmZ5piv56ys5LiA5ZCNIiwi5LiZ5piv56ys5LqM5ZCNIiwi",
    "55Sy5piv56ys5LiJ5ZCNIl0sImEiOjEsInciOiLkuIHnrKzlm5vvvIzliankuIvkuIDjgIHkuozjgIHkuInlkI3nu5nnlLLjgIHkuZnjgIHkuJnjgILkuZnlnKjkuJnliY3pnaLvvIzkuJTnlLLkuI3og73mmK/nrKzkuIDlkI3vvJroi6XkuZnmmK/nrKzkuozlkI3vvIzkuJnlj6rog73nrKzkuInlkI3vvIznlLLlsLHooqvmjKTliLDnrKzkuIDlkI3vvIzkuI7mnaHku7blhrLnqoHvvJvmiYDku6XkuZnlj6rog73mmK/nrKzkuIDlkI3jgILnlLLlj6/og73mmK/nrKzkuozlkI3kuZ/lj6/og73mmK/nrKzkuInlkI3vvIxB44CBRCDkuI3kuIDlrprvvJvkuJnlj6/og73mmK/nrKzkuozmiJbnrKzkuInvvIxDIOS4jeS4gOWumuOAgiJ9LHsicyI6IuaOqOmAieePremVv++8jOeUsuOAgeS5meOAgeS4meOAgeS4geWbm+S6uuWQhOivtOS4gOWPpeOAgueUsu+8muOAjOePremVv+aYr+S5meOAguOAjeS5me+8muOAjOePremVv+S4jeaYr+S4geOAguOAjeS4me+8muOAjOePremVv+aYr+S4meOAguOAjeS4ge+8muOAjOePremVv+S4jeaYr+S4meOAguOAjeW3suefpeWPquacieS4gOS6uuivtOWvueS6hu+8jOePremVv+aYr++8miIsIm8iOlsi55SyIiwi5LmZIiwi5LiZIiwi5LiBIl0sImEiOjMsInciOiLkuJnvvIjmmK/kuJnvvInkuI7kuIHvvIjkuI3mmK/kuJnvvInmmK/nn5vnm77lhbPns7vvvIzkuIDnnJ/kuIDlgYfvvJvlj6rmnInkuIDkurror7Tlr7nvvIznnJ/or53lnKjkuJnjgIHkuIHkuYvkuK3vvIznlLLjgIHkuZnor7TnmoTpg73mmK/lgYfor53jgILkuZnor7TjgIzkuI3mmK/kuIHjgI3kuLrlgYfvvIzmjqjlh7rnj63plb/mmK/kuIHvvJvpqozor4HvvJrkuIHnmoTor53kuLrnnJ/vvIzlhbbkvZnkuInkurrlnYfkuLrlgYfvvIzmraPlpb3kuIDkurror7Tlr7njgIIifSx7InMiOiLlsI/lvKDjgIHlsI/mnY7jgIHlsI/njovkuInkurrliIbliKvlhbvnjKvjgIHni5fjgIHlhZTkuK3nmoTkuIDnp43vvIzmr4/kurrkuIDnp43jgILlt7Lnn6XvvJrikaDlsI/lvKDlr7nnjKvov4fmlY/vvIzkuI3lhbvnjKvvvJvikaHlsI/mnY7kuI3lhbvni5fvvJvikaLlsI/njovkuI3lhbvnjKvvvJvikaPlsI/njovmgJXni5fvvIzkuI3lhbvni5fjgILnlLHmraTlj6/ku6Xmjqjlh7rvvJoiLCJvIjpbIuWwj+W8oOWFu+eMqyIsIuWwj+W8oOWFu+eLlyIsIuWwj+adjuWFu+eLlyIsIuWwj+eOi+WFu+eMqyJdLCJhIjoxLCJ3Ijoi55Sx4pGi77yM5bCP546L5LiN5YW754yr77yb55Sx4pGj77yM5bCP546L5LiN5YW754uX77yM5omA5Lul5bCP546L5Y+q6IO95YW75YWU44CC5Ymp5LiL54yr5ZKM54uX57uZ5bCP5byg44CB5bCP5p2O77ya55Sx4pGg5bCP5byg5LiN5YW754yr77yM5omA5Lul5bCP5byg5YW754uX77yM5bCP5p2O5YW754yr77yI5LiO4pGh5LiN55+b55u+77yJ44CCIn1dfSx7ImlkIjoiTDE3IiwibW9kIjoi5pWw6YeP5YWz57O7IiwidGl0bGUiOiLlh6DkvZXkuI7mpoLnjociLCJtaW5zIjo1MCwicmVhbCI6ZmFsc2UsImludHJvIjpbIui/meS4gOivvuaYr+aVsOmHj+WFs+ezu+mHjOeahOWfuuehgOiuoeeul+WMuu+8muW5s+mdouWHoOS9leOAgeeri+S9k+WHoOS9leWSjOamgueOh+OAguWlvea2iOaBr+aYr+Wug+S7rOeUqOeahOmDveaYr+S4reWwj+WtpuWFrOW8j++8jOWdj+a2iOaBr+aYr+iAg+ivleS4k+aMkeWuueaYk+iusOa3t+eahOWcsOaWueaMluWdke+8mumdouenr+W/mOS6humZpOS7pSAy44CB55u05b6E5b2T5Y2K5b6E44CB6KGo6Z2i56ev5ZKM5L2T56ev5re355So77yM6L+Z5LiA6K++5bCx5piv6YCQ5Liq5oqK5Z2R5aGr5LiK44CCIiwi5YWI5oqK5Yeg5L2V55qE5Lik5Liq5Z+65pys6YeP5YiG5riF77ya5ZGo6ZW/5piv57uV5Zu+5b2i5LiA5ZyI55qE6ZW/5bqm77yM6Z2i56ev5piv5Zu+5b2i5Y2g5aSa5aSn55qE5Zyw5pa544CC6Zeu44CM5Zu05qCP5aSa6ZW/44CB6LeR6YGT5LiA5ZyI44CN5piv5ZGo6ZW/77yM6Zeu44CM6ZO656CW5aSa5bCR5Z2X44CB5Y2g5Zyw5aSa5aSn44CN5piv6Z2i56ev44CC56uL5L2T5Zu+5b2i5YaN5Yqg5Lik5Liq77ya6KGo6Z2i56ev5piv5aSW6Z2i5omA5pyJ6Z2i55qE5oC75ZKM77yI5Yi35ryG44CB5YyF6KOF77yJ77yM5L2T56ev5piv6IO96KOF5aSa5bCR77yI5rC0566x44CB5LuT5bqT77yJ44CCIiwi5qaC546H5YWI55CG6Kej5oiQ5LiA5Liq5YiG5pWw77ya5qaC546HID0g56ym5ZCI5p2h5Lu255qE5oOF5Ya15pWwIMO3IOWFqOmDqOaDheWGteaVsO+8jOWJjeaPkOaYr+avj+enjeaDheWGteWHuueO",
    "sOeahOWPr+iDveaAp+ebuOetieOAguaOt+mqsOWtkOOAgeaRuOeQg+OAgeaKm+ehrOW4gemDveaYr+i/meS4quaooeWei++8jOaVsOa4healmuWIhuWtkOWIhuavjeWwseaYr+WFqOmDqOW3peS9nOOAgiIsIui/meS4gOivvueahOWFrOW8j+S4jeWkmu+8jOS9huavj+S4qumDveimgeiusOWHhueUqOWvueOAguW7uuiuruaKiuWFrOW8j+aKhOWcqOiNieeov+e6uOacgOS4iuaWue+8jOWBmumimOaXtuWvueeFp+edgOeUqO+8jOe7g+eGn+S6huWGjeaSpOaOieOAgiJdLCJtZXRob2QiOlsi5YWI6K6k6YeP5YaN5aWX5YWs5byP77ya6K+76aKY5YWI5Yik5pat6Zeu55qE5piv5ZGo6ZW/44CB6Z2i56ev44CB6KGo6Z2i56ev6L+Y5piv5L2T56ev77yM5oqK5a+55bqU55qE5YWs5byP5YaZ5LiL5p2l5YaN5Luj5pWw5a2X77yM6aG65bqP5Y+N5LqG5pyA5a655piT5ou/6ZSZ5YWs5byP44CCIiwi5bmz6Z2i5YWs5byP6buY5YaZ5riF5Y2V77ya6ZW/5pa55b2i6Z2i56ev6ZW/w5flrr3jgIHlkajplb8gMsOX77yI6ZW/K+Wuve+8ie+8m+S4ieinkuW9oumdouenr+W6lcOX6auYw7cy77yb5ZyG5ZGo6ZW/IDLPgHLjgIHpnaLnp68gz4BywrLvvJvmoq/lvaLpnaLnp6/vvIjkuIrlupUr5LiL5bqV77yJw5fpq5jDtzLjgILku6PlhaXliY3lhYjnoa7orqTnu5nnmoTmmK/ljYrlvoTov5jmmK/nm7TlvoTjgIIiLCLnq4vkvZPlhazlvI/liIbkuKTlpZfvvJrkvZPnp6/igJTigJTmraPmlrnkvZPmo7Hplb/Cs+OAgemVv+aWueS9k+mVv8OX5a69w5fpq5jjgIHlnIbmn7Egz4BywrJo77yb6KGo6Z2i56ev4oCU4oCU5q2j5pa55L2TIDbDl+ajsemVv8Ky77yM6ZW/5pa55L2T5oqK5LiJ57uE55u45a+56Z2i566X5YWo44CCIiwi55u45Ly85Zu+5b2i55So5q+U5L6L77ya6L656ZW/5q+U5pivIGvvvIzlkajplb/mr5TmmK8ga++8jOmdouenr+avlOaYryBrwrLvvIzkvZPnp6/mr5TmmK8ga8Kz44CC6Zeu5ZOq5LiA57G75bCx55So5ZOq5LiA5qGj77yM5Yir5oqK6Z2i56ev5Lmf5oyJ6L656ZW/5q+U566X44CCIiwi5qaC546H5YWI5YiX5oC75pWw77ya5oqK5omA5pyJ562J5Y+v6IO95oOF5Ya15pWw5riF5qWa5L2c5YiG5q+N77yM5YaN5pWw56ym5ZCI5p2h5Lu255qE5oOF5Ya15L2c5YiG5a2Q77yb5oOF5Ya15LiN5aSa5pe255u05o6l5YiX5Li+77yM5YiX5Li+5pyA5LiN5a655piT5ryP44CCIiwi44CM6Iez5bCR5LiA5Liq44CN6LWw5a+556uL6Z2i77ya5YWI566X5LiA5Liq6YO95LiN5Y+R55Sf55qE5qaC546H77yM5YaN55SoIDEg5YeP5a6D44CC55u05o6l5pWw44CM6Iez5bCR44CN6KaB5YiG5LiA5Liq44CB5Lik5Liq44CB5aSa5Liq6K6o6K6677yM5Y+I5oWi5Y+I5a655piT5ryP44CCIl0sImV4Ijp7InMiOiLkvovpopjvvJrkuIDkuKrnm7Top5LkuInop5LlvaLnmoTkuKTmnaHnm7Top5LovrnliIbliKvmmK8gNiDlkowgOO+8jOWug+eahOmdouenr+aYr+WkmuWwke+8nyIsIm8iOlsiNDgiLCIyNCIsIjIwIiwiMTQiXSwiYSI6MSwidyI6IuebtOinkui+ueWwseaYr+W6leWSjOmrmO+8mumdouenryA9IDYgw5cgOCDDtyAyID0gMjTjgII0OCDmmK/lv5jkuobpmaTku6UgMiDnmoTnu5PmnpzvvIzov5nmmK/kuInop5LlvaLpnaLnp6/mnIDluLjop4HnmoTlnZHjgIIifSwiZXgyIjp7InMiOiLkvovpopjkuozvvJrmipvkuIDmnprlnYfljIDnmoTnoazluIHkuKTmrKHvvIzkuKTmrKHpg73mmK/mraPpnaLnmoTmpoLnjofmmK/vvJoiLCJvIjpbIjEvMiIsIjEvNCIsIjEvMyIsIjMvNCJdLCJhIjoxLCJ3Ijoi56ys5LiA5q2l5YiX5YWo6YOo5oOF5Ya177ya5oqb5Lik5qyh56Gs5biB77yM562J5Y+v6IO955qE57uT5p6c5pyJ5q2j5q2j44CB5q2j5Y+N44CB5Y+N5q2j44CB5Y+N5Y+N77yM5YWxIDQg56eN77yI5rOo5oSP5q2j5Y+N5ZKM5Y+N5q2j5piv5Lik56eN5LiN5ZCM5oOF5Ya177yJ44CC56ys5LqM5q2l5pWw56ym5ZCI5p2h5Lu255qE77ya5Lik5qyh6YO95piv5q2j6Z2i5Y+q5pyJ5q2j5q2jIDEg56eN44CC56ys5LiJ5q2l5aWX5YWs5byP77ya5qaC546HID0gMSDDtyA0ID0gMS8077yM6YCJIELjgILliJfkuL7ms5XmmK/mpoLnjofpopjnmoTln7rmnKzlip/vvIzmg4XlhrXkuI3lpJrml7blhajliJflh7rmnaXvvIzliIblrZDliIbmr43pg73kuI3kvJrplJnjgIIifSwidHJhcHMiOlsi5ZyG55qE6aKY55uu55yL5riF57uZ55qE5piv5Y2K5b6E6L+Y5piv55u05b6E77ya55u05b6E6KaB5YWI6Zmk5LulIDIg5omN5piv5Y2K5b6E77yM5Luj6ZSZ5YWs5byP57uT5p6c5beu",
    "IDQg5YCN44CCIiwi55u45Ly85Zu+5b2i55qE5ZGo6ZW/5q+U562J5LqO6L656ZW/5q+U77yM6Z2i56ev5q+U562J5LqO6L656ZW/5q+U55qE5bmz5pa577yM5Lik5Liq5Yir5re344CCIiwi5Y2V5L2N5o2i566X5YWI6KGM77ya6aKY55uu6YeM57Gz5ZKM5Y6Y57Gz5re3552A57uZ5pe277yM5YWI57uf5LiA5Y2V5L2N5YaN566X77yb6Z2i56ev5Y2V5L2N5piv5bmz5pa544CB5L2T56ev5piv56uL5pa577yM5o2i566X5YCN5pWw5Yir55So6ZSZ44CCIl0sInN1bSI6IuWHoOS9lemimOWFiOiupOmHj++8iOWRqOmVv+OAgemdouenr+OAgeihqOmdouenr+OAgeS9k+enr++8ieWGjeWll+WFrOW8j++8jOebr+e0p+WNiuW+hOebtOW+hOWSjCDDtzLvvJvnm7jkvLzlm77lvaLlkajplb/mr5TjgIHpnaLnp6/mr5TjgIHkvZPnp6/mr5TliIbliKvmmK/ovrnplb/mr5TnmoTkuIDmrKHjgIHkuozmrKHjgIHkuInmrKHmlrnvvJvmpoLnjoflsLHmmK/nrKblkIjmlbDpmaTku6XmgLvmlbDvvIzoh7PlsJHnsbvpl67popjotbDlr7nnq4vpnaLjgIIiLCJxdWl6IjpbeyJzIjoi5LiA5Liq5ZyG55qE5Y2K5b6E5pivIDPvvIzlroPnmoTpnaLnp6/nuqbkuLrvvIjPgCDlj5YgMy4xNO+8ie+8miIsIm8iOlsiMTguODQiLCIyOC4yNiIsIjM3LjY4IiwiNTYuNTIiXSwiYSI6MSwidyI6IumdouenryA9IM+AcsKyID0gMy4xNCDDlyA5ID0gMjguMjbjgIIxOC44NCDmmK/lkajplb8gMs+AciDnmoTnu5PmnpzvvIzpl67pnaLnp6/liKvmi7/plJnlhazlvI/jgIIifSx7InMiOiLkuIDkuKrkuInop5LlvaLnmoTlupXmmK8gMTDvvIzpq5jmmK8gNu+8jOWug+eahOmdouenr+aYr++8miIsIm8iOlsiNjAiLCI0NSIsIjMwIiwiMTYiXSwiYSI6MiwidyI6IumdouenryA9IOW6lSDDlyDpq5ggw7cgMiA9IDEwIMOXIDYgw7cgMiA9IDMw44CCIn0seyJzIjoi6KKL5a2Q6YeM5pyJIDMg5Liq57qi55CD5ZKMIDIg5Liq55m955CD77yM55CD55qE5aSn5bCP44CB6LSo5Zyw5a6M5YWo55u45ZCM44CC6ZqP5py65pG45Ye6IDEg5Liq77yM5pG45Yiw55m955CD55qE5qaC546H5piv77yaIiwibyI6WyIwLjQiLCIwLjIiLCIwLjYiLCIwLjMiXSwiYSI6MCwidyI6IuaAu+WFsSA1IOS4queQg++8jOeZveeQgyAyIOS4qu+8jOamgueOhyA9IDIgw7cgNSA9IDAuNOOAgiJ9LHsicyI6IuS4gOS4quato+aWueS9k+eahOajsemVv+aYryAy77yM5a6D55qE6KGo6Z2i56ev5piv77yaIiwibyI6WyI4IiwiMjQiLCIxMiIsIjQ4Il0sImEiOjEsInciOiLmr4/kuKrpnaLnmoTpnaLnp6/mmK8gMiDDlyAyID0gNO+8jOato+aWueS9k+aciSA2IOS4qumdou+8jOihqOmdouenryA9IDYgw5cgNCA9IDI044CCOCDmmK/kvZPnp6/vvIgywrPvvInvvIzliKvmt7fjgIIifSx7InMiOiLkuKTkuKrnm7jkvLzkuInop5LlvaLnmoTlr7nlupTovrnkuYvmr5TmmK8gMuKItjPvvIzlsI/kuInop5LlvaLnmoTlkajplb/mmK8gMTLvvIzlpKfkuInop5LlvaLnmoTlkajplb/mmK/vvJoiLCJvIjpbIjE2IiwiMTgiLCIxNSIsIjI0Il0sImEiOjEsInciOiLnm7jkvLzlm77lvaLnmoTlkajplb/mr5TnrYnkuo7lr7nlupTovrnkuYvmr5TvvJrlpKflkajplb8gPSAxMiDDlyAzIMO3IDIgPSAxOOOAguiLpemXrumdouenr+avlO+8jOaJjemcgOimgeaKiui+uemVv+avlOW5s+aWueOAgiJ9XX0seyJpZCI6IkwxOCIsIm1vZCI6IuaVsOmHj+WFs+ezuyIsInRpdGxlIjoi5rWT5bqm44CB5bm06b6E5LiO5ZGo5pyf6Zeu6aKYIiwibWlucyI6NDUsInJlYWwiOmZhbHNlLCJpbnRybyI6WyLov5nkuIDor77mmK/kuInkuKrnlJ/mtLvlkbPlvojmtZPnmoTlsI/popjlnovvvJrmtZPluqbjgIHlubTpvoTjgIHlkajmnJ/jgILlroPku6zlkITmnInkuIDkuKrkuI3lj5jnmoTph4/vvIzmipPkvY/pgqPkuKrkuI3lj5jnmoTph4/vvIzpopjnm67lsLHop6PlvIDkuobvvJrmtZPluqbpopjph4zmurbotKjluLjluLjkuI3lj5jvvIzlubTpvoTpopjph4zlubTpvoTlt67msLjov5zkuI3lj5jvvIzlkajmnJ/popjph4zlvqrnjq/nmoTlnIjmlbDkuI3lj5jjgIIiLCLlhYjor7TmtZPluqbvvJrmtZPluqYgPSDmurbotKggw7cg5rq25ray77yM5q+U5aaC55uQ5rC06YeM55uQ5Y2g55m+5YiG5LmL5aSa5bCR44CC5Yqg5rC044CB6JK45Y+R5pS55Y+Y55qE5piv5rq25ray5oC76YeP77yM55uQ5LiA5YWL5rKh5Yqo77yb5Yqg55uQ5pS55Y+Y55qE5piv5rq26LSo44CC5q+P5qyh5pON5L2c5YWI6Zeu5LiA5Y+l77ya5Y+Y55qE5piv5YiG5a2Q44CB5YiG5q+N77yM6L+Y",
    "5piv5Lik5Liq6YO95Y+Y77yfIiwi5bm06b6E6aKY55qE6ZKl5YyZ5piv5bm06b6E5beu77ya54i454i45q+U5YS/5a2Q5aSnIDMwIOWyge+8jOWNgeW5tOWQjui/mOaYr+WkpyAzMCDlsoHvvIzkuKTkurrnmoTlubTpvoTmmK/lkIzlop7lkIzlh4/nmoTjgILogIzlgI3mlbDlhbPns7vkvJrpmo/ml7bpl7Tlj5jlsI/vvJrku4rlubTniLjniLjmmK/lhL/lrZDnmoQgNCDlgI3vvIzljYHlubTlkI7lj6/og73lj6rliakgMiDlgI3lpJrjgILliJfmlrnnqIvml7bmiorkuKTkurrnmoTlubTpvoTlkIzml7bliqDkuIogeO+8jOWwseWvueS6huOAgiIsIuWRqOacn+mXrumimOWwseaYr+aJvuW+queOr+iKgu+8muS4gOaOkuW9qeeBr+e6oum7hOiTnee6oum7hOiTneWcsOS6ru+8jOWRqOacn+aYryAz77yb5pif5pyf5LulIDcg5Li65ZGo5pyf44CC5oC75pWw6Zmk5Lul5ZGo5pyf77yM5ZWG5Yaz5a6a5pW05ZyI5pWw77yM5L2Z5pWw5Yaz5a6a5YGc5Zyo5ZOq5LiA5L2N44CCIl0sIm1ldGhvZCI6WyLmtZPluqbpopjlhYjmoIfkuInph4/vvJrmiormurbotKjjgIHmurbmtrLjgIHmtZPluqbkuInkuKrmlbDmoIflh7rmnaXvvIzmr4/mk43kvZzkuIDmraXlsLHmm7TmlrDkuIDmrKHvvIzlhYjmg7PmuIXov5nkuIDmraXliqjnmoTmmK/lk6rkuKrph4/jgIIiLCLliqDmsLTokrjlj5HlrojmurbotKjvvJrmurbotKjkuI3lj5jml7bvvIzmlrDmtZPluqYgPSDljp/murbotKggw7cg5paw5rq25ray6YeP77yb5Yqg55uQ5pe25rq26LSo5ZKM5rq25ray5ZCM5pe25aKe5Yqg77yM5Yir5Y+q5Yqg5YiG5a2Q44CCIiwi5re35ZCI6aKY5YiG5Yir5rGC5ZKM77ya5oC75rq26LSo55u45Yqg44CB5oC75rq25ray55u45Yqg77yM5YaN55u46Zmk5b6X5re35ZCI5rWT5bqm77yb5Lik56eN5rWT5bqm5LiA5aSn5LiA5bCP77yM5re35ZCI5rWT5bqm5b+F5Zyo5Lik6ICF5LmL6Ze077yM5Y+v55So5p2l5o6S6Zmk6YCJ6aG544CCIiwi5bm06b6E6aKY6K6+IHgg5ZCM5Yqg77ya6K6+IHgg5bm05ZCO77yI5oiW5YmN77yJ77yM5oqK5q+P5Liq5Lq655qE5bm06b6E6YO95YaZ5oiQ546w5LuK5bm06b6E5Yqg77yI5YeP77yJeO+8jOWGjeaMieWAjeaVsOaIluWSjOeahOWFs+ezu+WIl+aWueeoi+OAgiIsIuW5tOm+hOW3ruW9k+agoemqjOmSpeWMme+8muino+WHuuetlOahiOWQju+8jOeUqOW5tOm+hOW3ruS4jeWPmOmqjOeul+S4gOmBje+8m+S5n+WPr+S7peeUqOW5tOm+hOW3ruebtOaOpeWIl+W8j++8jOWAjeaVsOW3ruS4juW5tOm+hOW3rueahOWvueW6lOWFs+ezu+W+gOW+gOiDveWPo+eul+OAgiIsIuWRqOacn+mimOWFiOWumuWRqOacn+WGjeWPluS9me+8muaAu+aVsCDDtyDlkajmnJ8gPSDllYbigKbigKbkvZnmlbDvvIzkvZnlh6DlsLHku47lkajmnJ/otbfngrnlvoDlkI7mlbDlh6DkvY3vvJvkvZkgMCDokL3lnKjlkajmnJ/mnIDlkI7kuIDkvY3vvIzkuI3mmK/ku47lpLTlho3mnaXjgIIiXSwiZXgiOnsicyI6IuS+i+mimO+8mjEwMCDlhYvmtZPluqbkuLogMjAlIOeahOebkOawtOS4re+8jOWQq+ebkOWkmuWwkeWFi++8nyIsIm8iOlsiMTAg5YWLIiwiMjAg5YWLIiwiMjUg5YWLIiwiODAg5YWLIl0sImEiOjEsInciOiLmurbotKggPSDmurbmtrIgw5cg5rWT5bqmID0gMTAwIMOXIDIwJSA9IDIwIOWFi+OAgjgwIOWFi+aYr+awtOeahOmHj++8jOWIq+aKiua6tuWJguW9k+a6tui0qOOAgiJ9LCJleDIiOnsicyI6IuS+i+mimOS6jO+8muS7iuW5tOWmiOWmiCAzNiDlsoHvvIzlpbPlhL8gNiDlsoHjgILlh6DlubTlkI7lpojlpojnmoTlubTpvoTmraPlpb3mmK/lpbPlhL/nmoQgMyDlgI3vvJ8iLCJvIjpbIjYg5bm0IiwiOSDlubQiLCIxMiDlubQiLCIxNSDlubQiXSwiYSI6MSwidyI6IuesrOS4gOatpeiuvuacquefpeaVsO+8muiuviB4IOW5tOWQjuWmiOWmiOeahOW5tOm+hOaYr+Wls+WEv+eahCAzIOWAjeOAguesrOS6jOatpeS4pOS6uumDveWKoCB477ya5aaI5aaIIDM2ICsgeO+8jOWls+WEvyA2ICsgeO+8jOWIl+aWueeoiyAzNiArIHggPSAzw5fvvIg2ICsgeO+8ieOAguesrOS4ieatpeino+aWueeoi++8mjM2ICsgeCA9IDE4ICsgM3jvvIwxOCA9IDJ477yMeCA9IDnjgILnrKzlm5vmraXpqoznrpfvvJo5IOW5tOWQjuWmiOWmiCA0NSDlsoHjgIHlpbPlhL8gMTUg5bKB77yMNDUg5q2j5aW95pivIDE1IOeahCAzIOWAje+8m+W5tOm+hOW3ruS7jeaYryAzMCDlsoHvvIzmsqHmnInlj5jjgILpgIkgQuOAgiJ9LCJ0cmFwcyI6WyLokrjlj5HmsLTliIblkI7mtZPluqblj5jlpKfvvIzk",
    "vYbliKvlv5jkuobliIbmr43kuZ/lj5jlsI/kuobvvJrlj6rmlLnliIblrZDkuI3mlLnliIbmr43mmK/mtZPluqbpopjnmoTnrKzkuIDlpKflnZHjgIIiLCLmmJ/mnJ/lkajmnJ/popjmlbDnmoTmmK/jgIznu4/ov4fnmoTlpKnmlbDjgI3vvJrku4rlpKnmmK/nrKwgMCDlpKnvvIxOIOWkqeWQjuWwseW+gOWQjuaOqCBOIOWkqe+8jOS4jeimgeWkmueul+S4gOWkqeOAgiIsIua1k+W6pumimOmHjOOAjOeogOmHiuOAjeWSjOOAjOiSuOWPkeOAjeaWueWQkeebuOWPje+8muWKoOawtOa1k+W6puWPmOWwj++8jOiSuOWPkeawtOa1k+W6puWPmOWkp+OAguWFiOWIpOaWreaWueWQkeWGjeiuoeeul++8jOiDveaPkOWJjeaOkuaOieS4gOWNiumAiemhueOAgiJdLCJzdW0iOiLkuInkuKrpopjlnovlkITlrojkuIDkuKrkuI3lj5jnmoTph4/vvJrmtZPluqblrojmurbotKjjgIHlubTpvoTlrojlubTpvoTlt67jgIHlkajmnJ/lrojlvqrnjq/oioLjgILmk43kvZzliY3lhYjliKTmlq3lj5jnmoTmmK/lk6rkuKrph4/vvIzop6PlroznlKjkuI3lj5jnmoTph4/pqoznrpfvvIznrZTmoYjlsLHnqLPkuobjgIIiLCJxdWl6IjpbeyJzIjoiMjAwIOWFi+a1k+W6puS4uiAxMCUg55qE57OW5rC05Lit77yM5ZCr57OW5aSa5bCR5YWL77yfIiwibyI6WyIxMCDlhYsiLCIyMCDlhYsiLCIzMCDlhYsiLCIxODAg5YWLIl0sImEiOjEsInciOiLlkKvns5YgPSAyMDAgw5cgMTAlID0gMjAg5YWL44CCMTgwIOWFi+aYr+awtOeahOmHj+OAgiJ9LHsicyI6IjEwMCDlhYvmtZPluqbkuLogMjAlIOeahOebkOawtO+8jOiSuOWPkeaOiSAyMCDlhYvmsLTlkI7vvIjnm5DkuI3okrjlj5HvvInvvIzmtZPluqblj5jkuLrvvJoiLCJvIjpbIjIwJSIsIjIyJSIsIjI1JSIsIjMwJSJdLCJhIjoyLCJ3Ijoi55uQ5LuN5pivIDIwIOWFi++8jOa6tua2suWPmOaIkCAxMDAg4oiSIDIwID0gODAg5YWL77yM5rWT5bqmID0gMjAgw7cgODAgPSAyNSXjgILokrjlj5Hlj6rlh4/lsJHliIbmr43vvIzmtZPluqbkuIrljYfjgIIifSx7InMiOiLniLbkurLku4rlubQgNDAg5bKB77yM5YS/5a2Q5LuK5bm0IDEwIOWygeOAguWHoOW5tOWQjueItuS6sueahOW5tOm+hOato+WlveaYr+WEv+WtkOeahCAyIOWAje+8nyIsIm8iOlsiMTAg5bm0IiwiMTUg5bm0IiwiMjAg5bm0IiwiMjUg5bm0Il0sImEiOjIsInciOiLorr4geCDlubTlkI7vvJo0MCArIHggPSAyIMOX77yIMTAgKyB477yJ77yM6Kej5b6XIHggPSAyMOOAgumqjOeul++8mjIwIOW5tOWQjueItuS6siA2MCDlsoHjgIHlhL/lrZAgMzAg5bKB77yM5q2j5aW9IDIg5YCN44CC5bm06b6E5beuIDMwIOWygeS4jeWPmO+8jOaYr+i/meexu+mimOeahOagoemqjOmSpeWMmeOAgiJ9LHsicyI6IuafkOS4gOWkqeaYr+aYn+acn+S4gO+8jOmCo+S5iCAxMDAg5aSp5ZCO5piv5pif5pyf5Yeg77yfIiwibyI6WyLmmJ/mnJ/kuowiLCLmmJ/mnJ/kuIkiLCLmmJ/mnJ/lm5siLCLmmJ/mnJ/kupQiXSwiYSI6MSwidyI6IjEwMCDDtyA3ID0gMTQg5ZGo5L2ZIDIg5aSp77yM5LuO5pif5pyf5LiA5b6A5ZCO5o6oIDIg5aSp5piv5pif5pyf5LiJ44CC5ZGo5pyf6aKY5Y+q55yL5L2Z5pWw44CCIn0seyJzIjoi5oqKIDEwMCDlhYvmtZPluqYgMTAlIOeahOebkOawtOS4jiAxMDAg5YWL5rWT5bqmIDIwJSDnmoTnm5DmsLTmt7flkIjvvIzmt7flkIjlkI7nmoTmtZPluqbmmK/vvJoiLCJvIjpbIjEyJSIsIjE1JSIsIjE4JSIsIjMwJSJdLCJhIjoxLCJ3Ijoi5oC75rq26LSoID0gMTAwIMOXIDEwJSArIDEwMCDDlyAyMCUgPSAzMCDlhYvvvIzmgLvmurbmtrIgMjAwIOWFi++8jOa1k+W6piA9IDMwIMO3IDIwMCA9IDE1JeOAguetiemHj+a3t+WQiOaXtua1k+W6puaBsOWlveaYr+S4pOiAheeahOW5s+Wdh+aVsO+8m+S4jeetiemHj+aXtuS4jeiDveebtOaOpeW5s+Wdh+OAgiJ9XX0seyJpZCI6IkwxOSIsIm1vZCI6Iui1hOaWmeWIhuaekCIsInRpdGxlIjoi57u85ZCI5YiG5p6Q5LiO6YCf566X5oqA5benIiwibWlucyI6NTAsInJlYWwiOmZhbHNlLCJkYXRhIjoi44CQ5p2Q5paZ44CR5p+Q5biCIDIwMjMg5bm056S+5Lya5raI6LS55ZOB6Zu25ZSu5oC76aKdIDEyMDAwIOS6v+WFg++8jOWQjOavlOWinumVvyA2JeOAguWFtuS4re+8mumkkOmlruaUtuWFpSAxODAwIOS6v+WFg++8jOWinumVvyA5Je+8m+WVhuWTgembtuWUriAxMDIwMCDkur/lhYPvvIzlop7plb8gNS41JeOAgue9keS4iumbtuWUruminSAzMDAwIOS6v+WFg++8jOWinumVvyAxMiXjgIIiLCJpbnRybyI6WyLov5nkuIDor77mmK/otYTm",
    "lpnliIbmnpDnmoTmlLblsL7or77vvIzorrLkuKTku7bkuovvvJrnu7zlkIjliIbmnpDpopjmgI7kuYjlgZrvvIzorqHnrpfmgI7kuYjmj5DpgJ/jgILnu7zlkIjliIbmnpDpopjmmK/otYTmlpnliIbmnpDnmoTljovovbTlvaLmgIHvvJrkuIDpgZPpopjlm5vkuKrpgInpobnvvIzmr4/kuKrpgInpobnpg73mmK/kuIDlj6XpnIDopoHlm57mnZDmlpnpqoznrpfnmoTliKTmlq3vvIzlr7nkuIDlj6XplJnkuInlj6XvvIzogIPnmoTmmK/lhajpnaLlkoznu4blv4PjgIIiLCLlhYjor7Tmj5DpgJ/nmoTlupXlsYLpgLvovpHvvJrotYTmlpnliIbmnpDnmoTpgInpobnlpKflpJrkuI3pnIDopoHnsr7noa7lgLzjgILlm5vkuKrpgInpobnnmoTlt67ot53lvoDlvoDlnKjpppbkvY3miJbnrKzkuozkvY3vvIzkvaDlj6rpnIDopoHnrpfliLDog73ljLrliIbpgInpobnnmoTnsr7luqblsLHlgZzjgILmiormr4/pgZPpopjpg73nrpfliLDlsI/mlbDngrnlkI7kuKTkvY3vvIzmmK/otYTmlpnliIbmnpDlgZrkuI3lroznmoTlpLTlj7fljp/lm6DjgIIiLCLpgJ/nrpflt6XlhbfnrrHph4zmnIDluLjnlKjnmoTkuInku7bvvJrmiKrkvY3ms5XvvIjmiorlpKfmlbDmiKrmiJDliY3kuKTkvY3mnInmlYjmlbDlrZflho3pmaTvvInjgIHliIbmlbDovazljJbvvIjluLjop4Hnmb7liIbmlbDmjaLmiJDliIbmlbDvvIzkuZjpmaTkupLmjaLvvInjgIHmlL7nvKnliKTmlq3vvIjmiorpmaTmlbDnlaXmlL7lpKfmiJbnvKnlsI/vvIzlhYjlrprnrZTmoYjnmoTlpKfoh7TojIPlm7TvvInjgILov5nkuIDor77nmoTkvovpopjlkoznu4PkuaDkvJrlj43lpI3nlKjliLDlroPku6zjgIIiLCLnu7zlkIjpopjnmoTnuqrlvovlj6rmnInkuIDmnaHvvJrpgJDpobnpqoznrpfvvIzkuI3lh63ljbDosaHjgILlm5vkuKrpgInpobnlubPlnYfmr4/kuKrpg73opoHlm57mnZDmlpnnrpfkuIDmrKHvvIzlhYjnrpflpb3nrpfnmoTjgIHog73kuIDnnLzmjpLpmaTnmoTvvIzmiorml7bpl7TnlZnnu5nnuqDnu5PnmoTpgqPkuIDpobnjgIIiXSwibWV0aG9kIjpbIue7vOWQiOmimOWFiOaYk+WQjumavu+8muWbm+S4qumAiemhueWFiOaJq+S4gOmBje+8jOiDveeUqOWinumAn+WIpOaWreOAgeavlOmHjeWNh+mZjeetieaKgOW3p+enkuaOkueahOWFiOWkhOeQhu+8jOmcgOimgeeyvueul+eahOaUvuacgOWQjuOAgiIsIumAkOmhueWbnuadkOaWmemqjOeul++8muavj+S4qumAiemhuemDveaJvuWIsOWug+eahOaVsOaNruWHuuWkhOWGjeeul++8jOeul+WujOWcqOmAiemhueaXgeaJk+WLvuaIluaJk+WPie+8jOacgOWQjuaMiemXruazlemAieWUr+S4gOaJk+WLvu+8iOaIluWUr+S4gOaJk+WPie+8ieeahOOAgiIsIuaIquS9jeazleeci+mAiemhueW3rui3ne+8mumAiemhuemmluS9jeS4jeWQjO+8jOiiq+mZpOaVsOWSjOmZpOaVsOWQhOeVmeS4pOS9je+8m+mmluS9jeebuOWQjOOAgeesrOS6jOS9jeS4jeWQjO+8jOeVmeS4ieS9jeOAgueVmeWHoOS9jeeUsemAiemhueWGs+Wumu+8jOS4jeeUseS5oOaDr+WGs+WumuOAgiIsIueZvuWIhuaVsOWFiOaNouWIhuaVsO+8mjEyLjUlID0gMS8444CBMTYuNyUg57qm562J5LqOIDEvNuOAgTMzLjMlIOe6puetieS6jiAxLzPjgIE2Ni43JSDnuqbnrYnkuo4gMi8z77yM5o2i5a6M5LmL5ZCO6Zmk5rOV5Y+Y5LmY5rOV77yM5Y+j566X5bCx6IO95Ye657uT5p6c44CCIiwi5LmY5rOV55So5pS+57yp5Lyw6IyD5Zu077ya5LmY77yIMSArIDYl77yJ5bCx5piv5LmYIDEuMDbvvIzlhYjlrprpppbkvY3vvJvpnIDopoHmr5TovoPlpKflsI/ml7bvvIzmiorkuKTovrnlkIzkuZjlkIzpmaTlh5HmiJDlpb3nrpfnmoTlvaLlvI/lho3mr5TjgIIiLCLml7bpl7TliIbphY3lrprnuqrlvovvvJrkuIDpgZPnu7zlkIjpopjmnIDlpJroirHkuKTliIbpkp/vvIzljaHlnKjmn5DkuIDpobnnmoTnsr7nrpfkuIrml7blhYjot7Pov4fvvIzlm57lpLTlho3ooaXvvIzotYTmlpnliIbmnpDmnIDlv4zljZXpopjmgYvmiJjjgIIiXSwiZXgiOnsicyI6IuS+i+mimO+8muafkOWVhuWTgSAyMDIzIOW5tOmUgOWUruminSA5MDAg5LiH5YWD77yM5ZCM5q+U5aKe6ZW/IDEyLjUl44CCMjAyMiDlubTplIDllK7pop3mmK/lpJrlsJHkuIflhYPvvJ8iLCJvIjpbIjc4MCDkuIflhYMiLCI4MDAg5LiH5YWDIiwiODIwIOS4h+WFgyIsIjg1MCDkuIflhYMiXSwiYSI6MSwidyI6IjEyLjUlID0gMS8477yM5Z+65pyfID0gOTAwIMO377yIMSArIDEvOO+8iT0gOTAwIMOXIDgvOSA9IDgwMCDkuIflhYPjgILmiorluLjo",
    "p4Hnmb7liIbmlbDmjaLmiJDliIbmlbDvvIzpmaTms5XlsLHlj5jkuZjms5XkuobjgIIifSwiZXgyIjp7InMiOiLkvovpopjkuozvvJrmn5DllYblk4Hku4rlubTplIDllK7pop3mr5TljrvlubTlop7plb8gMjAl77yM5LuK5bm06ZSA5ZSu6aKd5Li6IDYwMCDkuIflhYPjgILljrvlubTplIDllK7pop3mmK/lpJrlsJHkuIflhYPvvJ8iLCJvIjpbIjQ4MCDkuIflhYMiLCI1MDAg5LiH5YWDIiwiNTIwIOS4h+WFgyIsIjcyMCDkuIflhYMiXSwiYSI6MSwidyI6IuesrOS4gOatpee/u+ivkemXruazle+8muaxguWOu+W5tOeahOaVsO+8jOWwseaYr+axguWfuuacn+OAguesrOS6jOatpeaNouWIhuaVsO+8muWinumVvyAyMCUg5bCx5piv5aKe6ZW/IDEvNe+8jOeOsOacn+aYr+Wfuuacn+eahCA2LzXvvIzln7rmnJ8gPSDnjrDmnJ8gw5cgNS8244CC56ys5LiJ5q2l5Y+j566X77yaNjAwIMOXIDUvNiA9IDUwMCDkuIflhYPvvIzpgIkgQuOAgumAiemhuemHjCA0ODAg5piv55u05o6l5ou/IDYwMCDkuZggODAlIOeahOe7k+aenOKAlOKAlOmCo+aYr+aKiueOsOacn+W9k+Wfuuacn+aJk+WFq+aKmO+8jOWPiOi4qeS6huWIhuavjeeahOWdkeOAgueZvuWIhuaVsOiDveaNouWIhuaVsOaXtu+8jOWfuuacn+mXrumimOWwseaYr+S4gOmBk+S5mOazlemimOOAgiJ9LCJ0cmFwcyI6WyLnu7zlkIjpopjph4zmnIDluLjop4HnmoTplJnpobnmmK/jgIzln7rmnJ/mr5Tph43jgI3lkozjgIznjrDmnJ/mr5Tph43jgI3mt7fnnYDnu5nvvJrnrpfkuYvliY3lhYjnoa7orqTpl67nmoTmmK/lk6rkuIDlubTjgIIiLCLpgInpobnlh7rnjrDjgIznuqbmmK/lh6DlgI3jgI3ml7bnrpfliLDkuIDkvY3lsI/mlbDlsLHlpJ/kuobvvIzliKvmiorml7bpl7TogJflnKjnsr7nrpfkuIrjgIIiLCLnu7zlkIjpopjnmoTplJnpobnmnIDniLHnjqnml7bpl7Tnqb/otorvvJrmi7/ku4rlubTnmoTmlbDnrpfljrvlubTnmoTmr5Tph43jgIHmi7/ljrvlubTnmoTlop7pgJ/lpZfku4rlubTnmoTph4/jgILpqoznrpfliY3lhYjnoa7orqTmr4/kuKrmlbDmmK/lk6rkuIDlubTnmoTjgIIiXSwic3VtIjoi57u85ZCI6aKY6YCQ6aG56aqM566X44CB5YWI5piT5ZCO6Zq+77yM5Y2V6aKY5LiN5oGL5oiY77yb6YCf566X6Z2g5oiq5L2N5ZKM5YiG5pWw6L2s5YyW77yM566X5Yiw6IO95Yy65YiG6YCJ6aG55bCx5YGc44CC6LWE5paZ5YiG5p6Q5ou855qE5LiN5piv566X5b6X5aSa57K+77yM6ICM5piv566X5b6X5aSf55So44CB5aSf5b+r44CCIiwicXVpeiI6W3sicyI6IjIwMjIg5bm06K+l5biC56S+5Lya5raI6LS55ZOB6Zu25ZSu5oC76aKd57qm5Li65aSa5bCR5Lq/5YWD77yfIiwibyI6WyIxMDY1MCDkur/lhYMiLCIxMTA2MCDkur/lhYMiLCIxMTMyMSDkur/lhYMiLCIxMTUwMCDkur/lhYMiXSwiYSI6MiwidyI6IuWfuuacnyA9IDEyMDAwIMO3IDEuMDYg4omIIDExMzIxIOS6v+WFg+OAgiJ9LHsicyI6IjIwMjMg5bm06K+l5biC6aSQ6aWu5pS25YWl55qE5aKe6ZW/6YeP57qm5Li65aSa5bCR5Lq/5YWD77yfIiwibyI6WyIxMzAg5Lq/5YWDIiwiMTQ5IOS6v+WFgyIsIjE2MiDkur/lhYMiLCIxODAg5Lq/5YWDIl0sImEiOjEsInciOiLlop7plb/ph48gPSAxODAwIMOXIDklIMO3IDEuMDkg4omIIDE0OSDkur/lhYPjgIIxNjIg5Lq/5YWD5piv5ou/546w5pyf55u05o6l5LmYIDklIOeahOe7k+aenO+8jOWPiOi4qeS6huaKiueOsOacn+W9k+Wfuuacn+eahOWdkeOAgiJ9LHsicyI6IjIwMjIg5bm06K+l5biC572R5LiK6Zu25ZSu6aKd57qm5Li65aSa5bCR5Lq/5YWD77yfIiwibyI6WyIyNTAwIOS6v+WFgyIsIjI2MDAg5Lq/5YWDIiwiMjY3OSDkur/lhYMiLCIyODAwIOS6v+WFgyJdLCJhIjoyLCJ3Ijoi5Z+65pyfID0gMzAwMCDDtyAxLjEyIOKJiCAyNjc5IOS6v+WFg+OAgiJ9LHsicyI6IuagueaNruadkOaWme+8jOS4i+WIl+ivtOazleato+ehrueahOaYr++8miIsIm8iOlsi5ZWG5ZOB6Zu25ZSu6aKd57qm5piv6aSQ6aWu5pS25YWl55qEIDQg5YCNIiwi6aSQ6aWu5pS25YWl5Y2g6Zu25ZSu5oC76aKd55qEIDE1JSIsIue9keS4iumbtuWUrumineWNoOmbtuWUruaAu+mineeahOS4ieaIkCIsIuWVhuWTgembtuWUrueahOWinumAn+mrmOS6jumkkOmlruaUtuWFpSJdLCJhIjoxLCJ3Ijoi6YCQ6aG56aqM566X77ya6aSQ6aWu5Y2g5q+UID0gMTgwMCDDtyAxMjAwMCA9IDE1Je+8jEIg5q2j56Gu44CC5ZWG5ZOB6Zu25ZSu5piv6aSQ6aWu55qEIDEwMjAwIMO3IDE4MDAg4omIIDUuNyDlgI3vvIzkuI3mmK8gNCDlgI3v",
    "vJvnvZHkuIrpm7bllK7ljaDmr5QgMzAwMCDDtyAxMjAwMCA9IDI1Je+8jOS4jeaYr+S4ieaIkO+8m+WVhuWTgembtuWUruWinumAnyA1LjUlIOS9juS6jumkkOmlrueahCA5JeOAgiJ9LHsicyI6IuiLpSAyMDI0IOW5tOe9keS4iumbtuWUrumineS/neaMgSAxMiUg55qE5aKe6YCf77yMMjAyNCDlubTnvZHkuIrpm7bllK7pop3nuqbkuLrlpJrlsJHkur/lhYPvvJ8iLCJvIjpbIjMyMDAg5Lq/5YWDIiwiMzMwMCDkur/lhYMiLCIzMzYwIOS6v+WFgyIsIjM1MDAg5Lq/5YWDIl0sImEiOjIsInciOiIzMDAwIMOXIDEuMTIgPSAzMzYwIOS6v+WFg+OAgiJ9XX0seyJpZCI6IkwyMCIsIm1vZCI6IuW4uOivhuWIpOaWrSIsInRpdGxlIjoi5pS/5rK755CG6K6644CB57uP5rWO5LiO5Zyw55CGIiwibWlucyI6NDUsInJlYWwiOmZhbHNlLCJpbnRybyI6WyLov5nkuIDor77mmK/luLjor4bnmoTlj6bkuIDlnZfoh6rnlZnlnLDvvJrmlL/msrvnkIborrrjgIHnu4/mtY7luLjor4blkozlnLDnkIbjgILkuInkuKrmlrnlkJHlkITmnInlkITnmoTogIPms5XvvJrmlL/msrvnkIborrrogIPlr7nlupTvvIjlk6rkuKrmpoLlv7XphY3lk6rkuKrooajov7DvvInvvIznu4/mtY7ogIPliIbnsbvvvIjov5nkuKrlt6XlhbflvZLotKLmlL/ov5jmmK/otKfluIHvvInvvIzlnLDnkIbogIPnqbrpl7TorrDlv4bvvIjlk6rmnaHnur/jgIHlk6rluqflsbHjgIHlnKjlk6rkuKrkvY3nva7vvInjgIIiLCLmlL/msrvnkIborrrlhYjnq4vkuIDkuKrmoYbmnrbvvJrnpL7kvJrkuLvkuYnmoLjlv4Pku7flgLzop4IgMjQg5Liq5a2X5YiG5LiJ5bGC4oCU4oCU5Zu95a625bGC6Z2i5a+M5by644CB5rCR5Li744CB5paH5piO44CB5ZKM6LCQ77yM56S+5Lya5bGC6Z2i6Ieq55Sx44CB5bmz562J44CB5YWs5q2j44CB5rOV5rK777yM5Liq5Lq65bGC6Z2i54ix5Zu944CB5pWs5Lia44CB6K+a5L+h44CB5Y+L5ZaE44CC6ICD6K+V5bCx5piv5oqK6K+N5omT5Lmx6K6p5L2g5b2S5bGC77yM5qGG5p6256uL5L2P5LqG5bCx5piv6YCB5YiG6aKY44CCIiwi57uP5rWO5bi46K+G5oqT5LiA5Liq5YiG55WM77ya5pS/5bqc6Iqx6ZKx5pS256iO55qE5LqL5b2S6LSi5pS/5pS/562W77yI56iO5pS244CB5pSv5Ye644CB5Zu95YC644CB6KGl6LS077yJ77yM5Lit5aSu6ZO26KGM566h6ZKx5aSa6ZKx5bCR55qE5LqL5b2S6LSn5biB5pS/562W77yI5Yip546H44CB5a2Y5qy+5YeG5aSH6YeR546H44CB5YWs5byA5biC5Zy65pON5L2c77yJ44CC5Yik5pat5LiA6YGT6aKY77yM5YWI55yL5YGa5LqL55qE5Li75L2T5piv6LCB44CCIiwi5Zyw55CG55qE6aqo5p625piv5Yeg5p2h57q/5ZKM5Yeg57qn6Zi25qKv77ya56em5bKt4oCU5reu5rKz5piv5pyA6YeN6KaB55qE5LiA5p2h57u85ZCI5Zyw55CG5YiG55WM57q/77yb5Zyw5Yq/5LiJ57qn6Zi25qKv5pyJ5Lik5p2h5YiG55WM57q/44CC5oqK6aqo5p626K6w54mi77yM6Zu25pWj55qE5rCU5YCZ44CB5Zyw5b2i44CB5rKz5rWB55+l6K+G6YO96IO95oyC5LiK5Y6744CCIl0sIm1ldGhvZCI6WyLmlL/msrvnkIborrrnlKjlvZLlsYLms5XvvJrnnIvliLDmoLjlv4Pku7flgLzop4LnmoTor43vvIzlhYjliKTmlq3lroPmj4/ov7DnmoTmmK/lm73lrrbjgIHnpL7kvJrov5jmmK/kuKrkurrvvIzlr7nlupTliLDpgqPkuIDlsYLnmoTlm5vkuKror43ph4zmib7vvIzlsYLlr7nkuobnrZTmoYjlsLHlr7nkuobjgIIiLCLml7bmlL/mpoLlv7XmipPljp/mlofooajov7DvvJrph43opoHkvJrorq7lkozmlofku7bph4znmoTmj5Dms5XorrLnqbbljp/or43ljp/lj6XvvIzpgInpobnph4zmjaLkuIDkuKrov5HkuYnor43lvoDlvoDlsLHplJnvvIzlpI3kuaDml7bmjInljp/mloforrDvvIzlgZrpopjml7bmjInljp/mloflr7njgIIiLCLml7bmlL/mr4/lkajot5/kuIDmrKHvvJrlj6rot5/mnYPlqIHmnaXmupDvvIzmr4/mnaHlpKfkuovorrDlm5vkuKropoHntKDigJTigJTml7bpl7TjgIHkuLvkvZPjgIHlgZrkuobku4DkuYjjgIHlhbPplK7or43vvIjljp/or43ljp/lj6XvvInvvJvkuI3nlKjlpKnlpKnliLfvvIzmr4/lkajlm7rlrprkuIDmrKHpm4bkuK3orrDvvIzogIPliY3kuIDkuKrmnIjmiorov5HkuIDlubTnmoTmuIXljZXku47lpLTov4fkuIDpgY3vvIzmlrDnmoTmj5Dms5XkvJjlhYjorrDjgIIiLCLnu4/mtY7popjlhYjorqTkuLvkvZPvvJrotKLmlL/pg6jjgIHmlL/lupzpooTnrpfjgIHnqI7mlLbmlK/lh7rmmK/otKLmlL/mlL/nrZbvvJvkuK3lpK7pk7booYzjgIHl",
    "iKnnjofjgIHlh4blpIfph5HnjofmmK/otKfluIHmlL/nrZbjgILkuLvkvZPorqTmuIXvvIzliIbnsbvkuI3kvJrplJnjgIIiLCLpgJrog4DpgJrnvKnliIbmuIXmlrnlkJHvvJrpgJrotKfohqjog4DmmK/pkrHkuI3lgLzpkrHjgIHnianku7fmtqjvvIzmsrvnkIbopoHmlLbntKfpk7bmoLnvvJvpgJrotKfntKfnvKnnm7jlj43jgILpopjnm67nu5nnjrDosaHvvIzlhYjliKTmlq3mmK/lk6rnp43nirbmgIHvvIzlho3pgInmlL/nrZbmlrnlkJHjgIIiLCLlnLDnkIbpopjlhYjnlLvpqqjmnrbvvJrpmLbmoq/liIbnlYzjgIHnp6blsq3mt67msrPjgIHlraPpo47liIbnlYzkuInmnaHnur/nmoTkvY3nva7lnKjohJHlrZDph4zmiJDlm77vvIzpopjnm67pl67liLDlk6rluqflsbHjgIHlk6rmnaHmsrPvvIzlhYjlrprkvY3lroPlnKjpqqjmnrbnmoTlk6rkuIDkvqfjgIIiLCLmsJTlgJnpopjmipPnu4TlkIjvvJrmsJTmuKnluKblkozlubLmub/ljLrmmK/kuKTkuKrnu7TluqbvvIzpgInpobnluLjmiorkuKTkuKrnu7TluqbnmoTor43kuqTlj4nmi7zplJnvvIzpgJDkuKrnu7TluqbmoLjlr7nlho3kuIvnu5PorrrjgIIiXSwiZXgiOnsicyI6IuS+i+mimO+8muS4i+WIl+aOquaWveS4re+8jOWxnuS6jui0p+W4geaUv+etluW3peWFt+eahOaYr++8miIsIm8iOlsi5o+Q6auY5Liq5Lq65omA5b6X56iO6LW35b6B54K5Iiwi5LiL6LCD5a2Y5qy+5YeG5aSH6YeR546HIiwi5aKe5Y+R5Zu95YC65omp5aSn5pS/5bqc5pSv5Ye6Iiwi5o+Q6auY57Ku6aOf5pyA5L2O5pS26LSt5Lu3Il0sImEiOjEsInciOiLlrZjmrL7lh4blpIfph5HnjofnlLHkuK3lpK7pk7booYzosIPmlbTvvIzlsZ7kuo7otKfluIHmlL/nrZbjgILkuKrnqI7jgIHlm73lgLrmmK/otKLmlL/mlL/nrZbvvJvnsq7po5/mlLbotK3ku7fmmK/ku7fmoLzmlK/mjIHmlL/nrZbvvIzkuI3lvZLov5nkuKTnsbvlhbjlnovlt6XlhbfjgIIifSwiZXgyIjp7InMiOiLkvovpopjkuozvvJrkuIvliJfmjqrmlr3kuK3vvIzlsZ7kuo7otKLmlL/mlL/nrZbnmoTmmK/vvJoiLCJvIjpbIuS4reWkrumTtuihjOS4i+iwg+WtmOi0t+asvuWIqeeOhyIsIuaUv+W6nOWinuWKoOWfuuehgOiuvuaWveW7uuiuvuaUr+WHuiIsIuS4reWkrumTtuihjOW8gOWxleWFrOW8gOW4guWcuuaTjeS9nCIsIuS4iuiwg+mHkeiejeacuuaehOWtmOasvuWHhuWkh+mHkeeOhyJdLCJhIjoxLCJ3Ijoi56ys5LiA5q2l6K6k5Li75L2T77ya5Zub5Liq6YCJ6aG55YWI55yL5piv6LCB5Zyo5YGa5LqL44CCQSDlpK7ooYzkuIvosIPliKnnjofjgIFDIOWkruihjOWFrOW8gOW4guWcuuaTjeS9nOOAgUQg5LiK6LCD5a2Y5qy+5YeG5aSH6YeR546H77yM5YGa5LqL55qE6YO95piv5Lit5aSu6ZO26KGM5oiW6ZO26KGM5L2T57O777yM5b2S6LSn5biB5pS/562W44CCQiDlop7liqDln7rnoYDorr7mlr3lu7rorr7mlK/lh7rvvIzmmK/mlL/lupzlnKjoirHpkrHvvIzlsZ7kuo7otKLmlL/mlL/nrZbjgILmiYDku6XpgIkgQuOAgue7j+a1juWIhuexu+mimOWFiOiupOS4u+S9k+WGjeeci+aJi+aute+8jOmhuuW6j+WIq+WPjeOAgiJ9LCJ0cmFwcyI6WyLlraPpo47ljLrkuI7pnZ7lraPpo47ljLrnmoTliIbnlYznur/mmK/lpKflhbTlronlsq3igJTpmLTlsbHigJTotLrlhbDlsbHkuIDnur/vvIzkuI3mmK/np6blsq3igJTmt67msrPvvIzkuKTmnaHnur/mnIDniLHkupLnm7jlhpLlhYXjgIIiLCLmoLjlv4Pku7flgLzop4LliKvkuLLlsYLvvJrjgIzoh6rnlLHjgIHlubPnrYnjgIHlhazmraPjgIHms5XmsrvjgI3mmK/npL7kvJrlsYLpnaLvvIzjgIzniLHlm73jgIHmlazkuJrjgIHor5rkv6HjgIHlj4vlloTjgI3miY3mmK/kuKrkurrlsYLpnaLjgIIiLCLmiJHlm73mnIDlpKfnmoTmt6HmsLTmuZbmmK/phLHpmLPmuZbvvIzmnIDlpKfnmoTmuZbms4rvvIjlkrjmsLTmuZbvvInmmK/pnZLmtbfmuZbvvIzkuKTkuKrjgIzmnIDlpKfjgI3pl67ms5XkuI3lkIzjgIHnrZTmoYjkuI3lkIzvvIzmnIDniLHmiJDlr7nlh7rnjrDjgIIiXSwic3VtIjoi5pS/5rK755CG6K666Z2g5b2S5bGC5ZKM5Y6f5paH77yM57uP5rWO6Z2g6K6k5Li75L2T5YiG6LSi5pS/5LiO6LSn5biB77yM5Zyw55CG6Z2g5LiJ5p2h5YiG55WM57q/5pCt6aqo5p6244CC5LiJ5Liq5pa55ZCR6YO95LiN6Z2g5Li05Zy65Y+R5oyl77yM6Z2g5bmz5pe25oqK5qGG5p626K6w5oiQ5Zu+44CCIiwicXVpeiI6W3sicyI6IuS4i+WIl+WxseiEieS4re+8jOWxnuS6juaIkeWbveWcsOWKv+esrOS4gOe6p+mYtuai",
    "r+S4juesrOS6jOe6p+mYtuair+WIhueVjOe6v+eahOaYr++8miIsIm8iOlsi5aSn5YW05a6J5bKtIiwi5aSq6KGM5bGxIiwi5piG5LuR5bGxIiwi6Zuq5bOw5bGxIl0sImEiOjIsInciOiLnrKzkuIDjgIHkuoznuqfpmLbmoq/nmoTliIbnlYznur/mmK/mmIbku5HlsbHigJTnpYHov57lsbHigJTmqKrmlq3lsbHohInkuIDnur/jgILlpKflhbTlronlsq3jgIHlpKrooYzlsbHjgIHpm6rls7DlsbHpg73mmK/nrKzkuozjgIHkuInnuqfpmLbmoq/nmoTliIbnlYznur/jgIIifSx7InMiOiLkuIvliJflkITpobnkuK3vvIzlsZ7kuo7kuK3lpK7pk7booYzotKfluIHmlL/nrZblt6XlhbfnmoTmmK/vvJoiLCJvIjpbIuiwg+aVtOazleWumuWtmOasvuWHhuWkh+mHkeeOhyIsIuWPkeihjOWbveWAuuetuembhuW7uuiuvui1hOmHkSIsIuiwg+aVtOS4quS6uuaJgOW+l+eojueojueOhyIsIuWinuWKoOWvueWGnOS4mueahOi0ouaUv+ihpei0tCJdLCJhIjowLCJ3Ijoi5a2Y5qy+5YeG5aSH6YeR546H5piv5aSu6KGM5LiJ5aSn5Lyg57uf6LSn5biB5pS/562W5bel5YW35LmL5LiA77yI5Y+m5Lik6aG55piv5YaN6LS0546w5ZKM5YWs5byA5biC5Zy65pON5L2c77yJ44CC5Zu95YC644CB5Liq56iO44CB6LSi5pS/6KGl6LS06YO95bGe5LqO6LSi5pS/5pS/562W44CCIn0seyJzIjoi5YWz5LqO56em5bKt4oCU5reu5rKz57q/77yM5LiL5YiX6K+05rOV5q2j56Gu55qE5piv77yaIiwibyI6WyLmmK/kuprng63luKbkuI7mmpbmuKnluKbnmoTliIbnlYznur8iLCLmmK/lraPpo47ljLrkuI7pnZ7lraPpo47ljLrnmoTliIbnlYznur8iLCLmmK/lhoXmtYHljLrkuI7lpJbmtYHljLrnmoTliIbnlYznur8iLCLmmK/ljYrlubLml7HljLrkuI7lubLml7HljLrnmoTliIbnlYznur8iXSwiYSI6MCwidyI6IuenpuWyreKAlOa3ruays+e6v+aYryAxIOaciCAw4oSDIOetiea4qee6v+WSjCA4MDAg5q+r57Gz5bm0562J6ZmN5rC06YeP57q/57uP6L+H55qE5Zyw5pa577yM5aSn6Ie05Lmf5piv5Lqa54Ot5bim5LiO5pqW5rip5bim44CB5rm/5ram5Yy65LiO5Y2K5rm/5ram5Yy655qE5YiG55WM44CC5a2j6aOO5LiO6Z2e5a2j6aOO55qE5YiG55WM5Zyo5aSn5YW05a6J5bKt4oCU6Zi05bGx4oCU6LS65YWw5bGx5LiA57q/44CCIn0seyJzIjoi56S+5Lya5Li75LmJ5qC45b+D5Lu35YC86KeC5Lit77yM5bGe5LqO5Liq5Lq65bGC6Z2i55qE5Lu35YC85YeG5YiZ5piv77yaIiwibyI6WyLlr4zlvLrjgIHmsJHkuLvjgIHmlofmmI7jgIHlkozosJAiLCLoh6rnlLHjgIHlubPnrYnjgIHlhazmraPjgIHms5XmsrsiLCLnuYHojaPjgIHmmIznm5vjgIHlvIDmlL7jgIHljIXlrrkiLCLniLHlm73jgIHmlazkuJrjgIHor5rkv6HjgIHlj4vlloQiXSwiYSI6MywidyI6IuS4ieS4quWxgumdouWIq+S4suS9je+8muWbveWutuWxgumdouaYr+WvjOW8uuOAgeawkeS4u+OAgeaWh+aYjuOAgeWSjOiwkO+8m+ekvuS8muWxgumdouaYr+iHqueUseOAgeW5s+etieOAgeWFrOato+OAgeazleayu++8m+S4quS6uuWxgumdouaYr+eIseWbveOAgeaVrOS4muOAgeivmuS/oeOAgeWPi+WWhOOAgiJ9LHsicyI6IuaIkeWbvemdouenr+acgOWkp+eahOecgee6p+ihjOaUv+WMuuaYr++8miIsIm8iOlsi5YaF6JKZ5Y+k6Ieq5rK75Yy6Iiwi5paw55aG57u05ZC+5bCU6Ieq5rK75Yy6Iiwi6KW/6JeP6Ieq5rK75Yy6Iiwi6Z2S5rW355yBIl0sImEiOjEsInciOiLmlrDnlobnu7TlkL7lsJToh6rmsrvljLrpnaLnp6/nuqYgMTY2IOS4h+W5s+aWueWFrOmHjO+8jOaYr+aIkeWbvemdouenr+acgOWkp+eahOecgee6p+ihjOaUv+WMuu+8jOe6puWNoOWFqOWbvemZhuWcsOaAu+mdouenr+eahOWFreWIhuS5i+S4gOOAgiJ9XX0seyJpZCI6IkwyMSIsIm1vZCI6IueUs+iuuiIsInRpdGxlIjoi55Sz6K66IMK3IOe7vOWQiOWIhuaekCIsIm1pbnMiOjQ1LCJyZWFsIjpmYWxzZSwiaW50cm8iOlsi57u85ZCI5YiG5p6Q5piv55Sz6K666YeM5pyA6IO95ouJ5byA5beu6Led55qE6aKY5Z6L77ya5a6D5LiN5YOP5qaC5ous6aKY6YKj5qC354Wn552A5p2Q5paZ5o2e54K55bCx6KGM77yM6ICM5piv6KaB5rGC5L2g5YWI55CG6Kej44CB5YaN5YiG5p6Q44CB5pyA5ZCO6KGo5oCB44CC5bi46KeB6Zeu5rOV5pyJ5LiJ56eN77ya6LCI5a+55LiA5Y+l6K+d55qE55CG6Kej44CB6K+E6K665LiA5Liq6KeC54K55oiW546w6LGh44CB5YiG5p6Q5LiA5Liq6Zeu6aKY55qE5Y6f5Zug5oiW5b2x5ZON44CCIiwi5YWI5oqK6L+Z57G76aKY55qE6aqo5p62",
    "56uL5L2P77ya5oC74oCU5YiG4oCU5oC744CC5byA5aS05piv44CM5oC744CN77ya6Kej6YeK5qaC5b+15oiW6KGo5piO5oCB5bqm77yb5Lit6Ze05piv44CM5YiG44CN77ya5LuO5p2Q5paZ6YeM5o+Q54K85Yeg5Liq6KeS5bqm5bGV5byA5YiG5p6Q77yb57uT5bC+5YaN44CM5oC744CN77ya57uZ5Ye657uT6K665oiW5a+5562W44CC5LiJ5q6157y65LiA5q6177yM5YiG5pWw5bCx57y65LiA5Z2X44CCIiwi6Zu25Z+656GA5pyA5a655piT6Lip55qE5Z2R5piv5oqK57u85ZCI5YiG5p6Q5YaZ5oiQ5qaC5ous6aKY77ya5oqK5p2Q5paZ6YeM55qE5LqL5L6L572X5YiX5LiA6YGN77yM5rKh5pyJ6Ieq5bex55qE5YiG5p6Q5ZKM5Yik5pat44CC6ZiF5Y2355yL55qE5piv5YiG5p6Q6KaB54K54oCU4oCU546w54q25piv5LuA5LmI44CB5Li65LuA5LmI44CB5pyJ5LuA5LmI5b2x5ZON44CB6K+l5oCO5LmI5Yqe77yM6L+Z5Lqb5YiG5p6Q57u05bqm5omN5piv6YeH5YiG54K544CCIiwi6L+Y5pyJ5LiA5Liq5YWz6ZSu6K6k6K+G77ya5YiG5p6Q55qE57Sg5p2Q5LuN54S25YWo6YOo5p2l6Ieq5p2Q5paZ44CC5omA6LCT5YiG5p6Q77yM5piv5oqK5p2Q5paZ6YeM55qE5L+h5oGv5oyJ6KeS5bqm6YeN5paw57uE57uH77yM5bm254K55piO5a6D5Lus5LmL6Ze055qE5YWz57O777yM6ICM5LiN5piv5byV5YWl6Ieq5bex55qE57uP5Y6G5ZKM5paw6Ze744CCIl0sIm1ldGhvZCI6WyLlhYjliKTpopjlnovlho3lrprnu5PmnoTvvJrnkIbop6Plj6XlrZDpopjotbDph4rkuYnjgIHliIbmnpDjgIHnu5PorrrvvJvor4Torrrop4LngrnpopjotbDooajmgIHjgIHovqnor4HliIbmnpDjgIHliKTmlq3vvJvlkK/npLrnsbvpopjnm67otbDmj5DngrzlgZrms5XjgIHlvZLnurPlhbHmgKfjgILpopjlnovliKTplJnvvIznu5PmnoTlhajplJnjgIIiLCLlvIDlpLTlhYjph4rkuYnmiJbooajmgIHvvJrmiorpopjlubLph4zlhbPplK7or43nmoTlkKvkuYnpgJDkuKrop6Pph4rmuIXvvIzmiJbnrKzkuIDlj6XlsLHkuq7mmI7mgIHluqbvvIzorqnpmIXljbfkurrnq4vliLvnn6XpgZPkvaDnkIbop6Pkuobpopjnm67jgIIiLCLkuK3pl7TmjInop5LluqblsZXlvIDvvJrku47mnZDmlpnph4zmjInnjrDnirbjgIHpl67popjjgIHljp/lm6DjgIHlvbHlk43jgIHlgZrms5XnrYnnu7Tluqbmj5DngrzopoHngrnvvIzkuIDkuKrnu7TluqbkuIDmnaHvvIzmr4/mnaHlhYjlhpnop4Lngrnlj6Xlho3ooaXmnZDmlpnkvp3mja7jgIIiLCLliIbmnpDopoHmnInlhbPns7vmhI/or4bvvJrkuI3lj6rnvZfliJfopoHngrnvvIzov5jopoHngrnlh7ropoHngrnkuYvpl7TnmoTlhbPns7vigJTigJTov5nmmK/ljp/lm6DjgIHpgqPmmK/nu5PmnpzvvJvov5nmmK/miJDnu6njgIHpgqPmmK/nn63mnb/jgILlhbPns7vngrnmmI7kuobvvIzmiY3lj6vliIbmnpDjgIIiLCLnu5PlsL7okL3liLDnu5PorrrmiJblr7nnrZbvvJrnlKjkuIDkuKTlj6XmiorliIbmnpDmlLbmnZ/vvIznu5nlh7rliKTmlq3miJbpkojlr7nmgKflu7rorq7vvIzlr7nnrZbngrnliLDkuLrmraLvvIzkuI3lsZXlvIDmiJDlr7nnrZbpopjjgIIiLCLlhpnlrozlm57lpLTmn6XkuInmrrXvvJrmnInmsqHmnInph4rkuYnmiJbooajmgIHjgIHmnInmsqHmnInkuKTkuKrku6XkuIrliIbmnpDop5LluqbjgIHmnInmsqHmnInnu5PorrrmlLblsL7vvIzkuInmrrXpvZDlhajmiY3kuqTljbfjgIIiXSwiZXgiOnsicyI6IuS+i+mimO+8mumimOebruimgeaxguiwiOWvueOAjOWfuuWxguayu+eQhuaXouimgeacieWKm+W6pu+8jOS5n+imgeaciea4qeW6puOAjeeahOeQhuino+OAguS4i+WIl+S9nOetlOaAnei3r+acgOaBsOW9k+eahOaYr++8miIsIm8iOlsi5Y+q6Kej6YeK44CM5Yqb5bqm44CN5piv5LuA5LmI5oSP5oCd77yM5YaZ5ruh5a2X5pWwIiwi5YWI6Kej6YeK5Yqb5bqm5LiO5rip5bqm55qE5ZCr5LmJ77yM5YaN57uT5ZCI5p2Q5paZ5YiG5p6Q5Lik6ICF5YWz57O777yM5pyA5ZCO5o+Q5Ye65YW86aG+5Lik6ICF55qE57uT6K66Iiwi5oqK5p2Q5paZ5Lit55qE5LqL5L6L5YWo6YOo5oqE5LiA6YGN77yM5LiN5YGa5YiG5p6QIiwi5Y+q6LCI6Ieq5bex55qE5oSf5oOz77yM5LiN5byV55So5p2Q5paZIl0sImEiOjEsInciOiLnkIbop6Plj6XlrZDpopjnmoTmoIflh4bnu5PmnoTlsLHmmK8gQu+8mumHiuS5ieaJk+WktO+8jOWIhuaekOWxheS4re+8jOe7k+iuuuaUtuWwvu+8jOS4lOWIhuaekOW/hemhu+aJjuagueadkOaWmeOAgkEg5Y+q562U5LiA",
    "5Y2K77ybQyDmmK/mioTmnZDmlpnkuI3mmK/liIbmnpDvvJtEIOiEseemu+adkOaWmeepuuWPkeiuruiuuuOAgiJ9LCJleDIiOnsicyI6IuS+i+mimOS6jO+8muacieS6uuivtO+8muOAjOefreinhumikeiuqemYheivu+WPmOW+l+eijueJh+WMlu+8jOaYr+eZvuWus+iAjOaXoOS4gOWIqeOAguOAjeiwiOWvuei/meWPpeivneeahOeci+azle+8jOS4i+WIl+S9nOetlOaAnei3r+acgOaBsOW9k+eahOaYr++8miIsIm8iOlsi5a6M5YWo5ZCM5oSP77yM5YiX5Li+56KO54mH5YyW6ZiF6K+755qE56eN56eN5Y2x5a6zIiwi5a6M5YWo5Y+N5a+577yM5YiX5Li+55+t6KeG6aKR55qE56eN56eN5aW95aSEIiwi5YWI6IKv5a6a5YW25o+Q6YaS56KO54mH5YyW6aOO6Zmp55qE5ZCI55CG5oCn77yM5YaN5oyH5Ye655+t6KeG6aKR5Lmf5pyJ5Lyg5pKt55+l6K+G44CB6ZmN5L2O6Zeo5qeb55qE5Lu35YC877yM5pyA5ZCO57uZ5Ye66L6p6K+B57uT6K66Iiwi5Y+q6Kej6YeK5LuA5LmI5piv56KO54mH5YyW6ZiF6K+777yM5LiN5YGa6K+E5Lu3Il0sImEiOjIsInciOiLnrKzkuIDmraXliKTpopjlnovvvJrov5nmmK/or4Torrrop4LngrnpopjvvIzlpITnkIbljp/liJnmmK/ovqnor4HjgILnrKzkuozmraXpgJDpobnlr7nnhafvvJpBIOWFqOebmOi1nuWQjOOAgUIg5YWo55uY5Y+N5a+577yM6YO95Y+q56uZ5LqG5LiA6L6577ybRCDlj6rlgZrmpoLlv7Xop6Pph4rvvIzmsqHmnInliIbmnpDlkozliKTmlq3vvJtDIOWFiOiCr+WumuingueCueaPkOmGkueijueJh+WMlumjjumZqeeahOWQiOeQhuaAp++8jOWGjeaMh+WHuuefreinhumikeWcqOefpeivhuS8oOaSreS4iueahOS7t+WAvO+8jOacgOWQjue7meWHuui+qeivgee7k+iuuuKAlOKAlOWQiOeQhuOAgeeJh+mdouOAgeWIpOaWreS4ieautem9kOWFqO+8jOato+aYr+ivhOiuuumimOeahOagh+WHhue7k+aehOOAguaJgOS7pemAiSBD44CCIn0sInRyYXBzIjpbIue7vOWQiOWIhuaekOmimOacgOW/jOWPquihqOaAgeS4jeWIhuaekO+8mumYheWNt+aMieWIhuaekOimgeeCuee7meWIhu+8jOWFieacieS4gOWPpeingueCueaLv+S4jeWIsOWIhuOAgiIsIuWIhuaekOinkuW6puWIq+WPquebr+edgOmXrumimO+8muaIkOe7qeOAgeWOn+WboOOAgeW9seWTjeOAgeWBmuazlemDveWPr+S7peaYr+WIhuaekOe7tOW6pu+8jOadkOaWmemHjOacieS7gOS5iOWwseeUqOS7gOS5iOOAgiIsIuivhOiuuumimOWPquermeS4gOi+ueaYr+Wkp+W/jO+8muWTquaAleingueCueaYjuaYvueJh+mdou+8jOS5n+imgeWFiOaMh+WHuuWug+aciemBk+eQhueahOmCo+S4gOmdou+8jOWGjeiwiOeJh+mdouS5i+WkhO+8jOacgOWQjue7meWIpOaWreOAguWFqOebmOWQpuWumuWSjOWFqOebmOi1nuWQjOmDveWPquW+l+S4gOWNiuWIhuOAgiJdLCJzdW0iOiLnu7zlkIjliIbmnpDnlKjmgLvigJTliIbigJTmgLvvvJrlvIDlpLTph4rkuYnmiJbooajmgIHvvIzkuK3pl7TmjInnjrDnirbjgIHljp/lm6DjgIHlvbHlk43jgIHlgZrms5XlpJrop5LluqblsZXlvIDlubbngrnmmI7lhbPns7vvvIznu5PlsL7okL3liLDnu5PorrrmiJblr7nnrZbjgILntKDmnZDkuI3lh7rmnZDmlpnvvIzmgIHluqblv4Xpobvovqnor4HvvIzmnIDlv4zlj6rooajmgIHkuI3liIbmnpDjgIIiLCJxdWl6IjpbeyJzIjoi57u85ZCI5YiG5p6Q6aKY5pyA5oGw5b2T55qE5L2c562U57uT5p6E5piv77yaIiwibyI6WyLpgJrnr4fnvZfliJfmnZDmlpnkuovkvovvvIzkuI3liqDmpoLmi6wiLCLlhYjooajmgIHmiJbph4rkuYnvvIzlho3lpJrop5LluqbliIbmnpDvvIzmnIDlkI7nu5nlh7rnu5PorrrmiJblr7nnrZYiLCLlj6rlhpnlr7nnrZbvvIzkuI3lgZrku7vkvZXliIbmnpAiLCLlhYjlhpnlr7nnrZbvvIzmnIDlkI7lho3op6Pph4rmpoLlv7UiXSwiYSI6MSwidyI6IuOAjOaAu+KAlOWIhuKAlOaAu+OAjeaYr+e7vOWQiOWIhuaekOeahOagh+WHhuW9ouaAge+8muW8gOWktOS6ruaYjuaAgeW6puaIluino+mHiuamguW/te+8jOS4remXtOWxleW8gOWIhuaekO+8jOe7k+WwvuaUtuadn+WIsOe7k+iuuuaIluWvueetluOAgkHjgIFD44CBRCDpg73nvLrkuobliIbmnpDpopjnmoTmoLjlv4Pnjq/oioLjgIIifSx7InMiOiLlgZrjgIznkIbop6PliJLnur/lj6XlrZDjgI3nsbvpopjnm67ml7bvvIznrKzkuIDmraXlupTor6XlgZrku4DkuYjvvJ8iLCJvIjpbIuWFiOaKiuadkOaWmemAmuivu+S4iemBjeWGjeivtCIsIuWFiOaDs+Wlvee7k+WwvueahOWvueetliIsIuino+mHiuWPpeWt",
    "kOS4reWFs+mUruivjeeahOWQq+S5ie+8jOeCueaYjuWPpeWtkOeahOaVtOS9k+aEj+aAnSIsIuWFiOe7n+iuoeadkOaWmemHjOWHuueOsOS6huWHoOasoei/meS4quivjSJdLCJhIjoyLCJ3Ijoi6YeK5LmJ5piv55CG6Kej6aKY55qE56ys5LiA6YeH54K577ya5YWz6ZSu6K+N6Kej6YeK5YeG5LqG77yM5ZCO6Z2i55qE5YiG5p6Q5omN5pyJ5qC544CC5YWI5YaZ5a+5562W44CB5YWI5pWw6K+N6aKR6YO96aKg5YCS5LqG6aG65bqP44CCIn0seyJzIjoi6K+E6K666aKY57uZ5Ye65LiA5Liq5piO5pi+54mH6Z2i55qE6KeC54K577yM5pyA5oGw5b2T55qE5aSE55CG5pa55byP5piv77yaIiwibyI6WyLlhajnm5jotZ7lkIzvvIzpobrnnYDop4LngrnlvoDkuIvlhpkiLCLlhajnm5jlkKblrprvvIzmiorop4LngrnmibnpqbPliLDlupUiLCLmjaLkuIDkuKroh6rlt7Hnhp/mgonnmoTop4LngrnmnaXlhpkiLCLovqnor4HliIbmnpDvvJrmjIflh7rlhbblkIjnkIbkuYvlpITkuI7niYfpnaLkuYvlpITvvIzlho3nu5nlh7rliKTmlq0iXSwiYSI6MywidyI6IuivhOiuuumimOiAg+eahOWwseaYr+i+qeivgeaAnee7tO+8mueJh+mdoueahOingueCueW+gOW+gOacieS4gOWNiumBk+eQhu+8jOWFqOebmOi1nuWQjOaIluWFqOebmOWQpuWumumDveWPquetlOS6huS4gOWNiuOAgkQg55qE5aSE55CG5omN5piv5a6M5pW055qE6K+E6K6657uT5p6E44CCIn0seyJzIjoi57u85ZCI5YiG5p6Q6aKY55qE5YiG5p6Q6KaB54K55Li76KaB5LuO5ZOq6YeM5p2l77yfIiwibyI6WyLku47mnZDmlpnkuK3mj5DngrzvvJrnjrDnirbjgIHpl67popjjgIHljp/lm6DjgIHlvbHlk43jgIHlgZrms5XnrYnlpJrop5Lluqbkv6Hmga8iLCLku47oh6rlt7HnmoTlt6XkvZznlJ/mtLvnu4/pqozkuK3mgLvnu5MiLCLku47popjnm67ku6XlpJbnmoTmlrDpl7vph4zooaXlhYUiLCLlj6rpnIDopoHku47nrKzkuIDliJnmnZDmlpnph4zmib4iXSwiYSI6MCwidyI6IueUs+iuuuaJgOaciemimOWei+eahOimgeeCuemDveadpeiHque7meWumuadkOaWme+8jOe7vOWQiOWIhuaekOS5n+S4jeS+i+Wklu+8muaKiuadkOaWmemHjOeahOeOsOeKtuOAgeWOn+WboOOAgeW9seWTjeOAgeWBmuazleWIhuinkuW6puaPkOeCvOWHuuadpe+8jOWwseaYr+WIhuaekOmDqOWIhueahOS4u+S9k+OAgue7j+mqjOWSjOadkOaWmeWkluS/oeaBr+mDveS4jeaYr+mHh+eCueadpea6kOOAgiJ9LHsicyI6Iue7vOWQiOWIhuaekOmimOeahOe7k+WwvumDqOWIhumAmuW4uOW6lOivpeWGmeS7gOS5iO+8nyIsIm8iOlsi6YeN5aSN5LiA6YGN5byA5aS055qE6KGo5oCBIiwi5YaN6KGl5YWF5Lik5Liq5p2Q5paZ5aSW55qE5L6L5a2QIiwi57uZ5Ye657uT6K665oiW5pyJ6ZKI5a+55oCn55qE5a+5562W77yM5oqK5YiG5p6Q5pS25p2f6LW35p2lIiwi5YaZ5LiA5Y+l5Y+j5Y+357uT5p2fIl0sImEiOjIsInciOiLnu5PlsL7opoHjgIzokL3jgI3kuIvmnaXvvJrmiJbkuIvnu5PorrrvvIzmiJbmj5Dlr7nnrZbvvIzorqnmlbTnr4fliIbmnpDmnInkuKrnnYDokL3jgILph43lpI3ooajmgIHjgIHooaXkvovlrZDjgIHllorlj6Plj7fpg73otbfkuI3liLDmlLbmnZ/kvZznlKjjgIIifV19LHsiaWQiOiJMMjIiLCJtb2QiOiLnlLPorroiLCJ0aXRsZSI6IueUs+iuuiDCtyDmlofnq6DlhpnkvZwiLCJtaW5zIjo1MCwicmVhbCI6ZmFsc2UsImludHJvIjpbIuWkp+S9nOaWh+aYr+eUs+iuuueahOWIhuWAvOWkp+WktO+8jOS4gOiIrOWNoCAzNSDliLAgNDAg5YiG77yM5Lmf5piv5pyA6K6p6Zu25Z+656GA6ICD55Sf5Y+R5oC155qE5LiA6aKY44CC5YW25a6e5a6D5pyJ5b6I56iz5a6a55qE56ug5rOV77ya6ZiF5Y235YWI55yL56uL5oSP5a+55LiN5a+577yM5YaN55yL57uT5p6E5YWo5LiN5YWo77yM5pyA5ZCO5omN55yL5paH6YeH44CC5oqK56uL5oSP5ZKM57uT5p6E57uD56iz77yM5paH6YeH5pmu6YCa5Lmf6IO95ou/5Yiw5Lit5LiK5YiG5pWw44CCIiwi5YWI6K+05riF56uL5oSP5piv5LuA5LmI77ya5bCx5piv5L2g6L+Z56+H5paH56ug55qE5Lit5b+D6K6654K577yM5LiA5Y+l6K+d6IO96K+05riF55qE6YKj56eN77yM5q+U5aaC44CM5Lul5a6e5bmy5o6o6L+b5Lmh5p2R5oyv5YW044CN44CC56uL5oSP5LuO5Lik5Liq5Zyw5pa55p2l77ya6aKY5bmy55qE6ZmQ5a6a77yI6aKY55uu57uZ5LqG5Li76aKY6K+N44CB57uZ5LqG6KeS5bqm77yJ5ZKM5p2Q5paZ55qE5Li76aKY77yI5p2Q5paZ5Y+N5aSN6K6y55qE6YKj5Lu25LqL77yJ44CC",
    "6ISx56a76L+Z5Lik5qC36Ieq5bex5Y+m6LW36K+d6aKY77yM5piv5L2c5paH5pyA5aSn55qE5LqL5pWF44CCIiwi57uT5p6E5LiK55So5pyA56iz55qE5oC75YiG5oC777ya5byA5aS05Lqu6KeC54K577yM5Lit6Ze05LiJ5Liq5YiG6K6654K55pKR5L2P5YWo5paH77yM57uT5bC+5pS25Zue5p2l44CC5YiG6K6654K55piv5Lit5b+D6K6654K555qE5LiJ5Liq5YiG6Lqr77ya5o2i5LiJ5Liq6KeS5bqm5oqK5ZCM5LiA5Y+l6K+d6K+06YCP77yM5q+U5aaC5LuO5oCd5oOz44CB6KGM5Yqo44CB5L+d6Zqc5LiJ5Liq5bGC6Z2i77yM5oiW5LuO5Liq5Lq644CB5LyB5Lia44CB5pS/5bqc5LiJ5Liq5Li75L2T44CCIiwi6L+Z5LiA6K++5LiN5pWZ5Y2O5Li96L6e6Je777yM5pWZ55qE5piv5LiN5Ye65LqL5pWF55qE5YaZ5rOV77ya5a6h6aKY5LiN6LeR5YGP44CB5o+Q57qy5YWI5YiX5aW944CB5q+P5q615pyJ6KeC54K55Y+l44CB5LqL5L6L5qaC5ous552A55So44CC5oqK6L+Z5Zub5qC35YGa5a+577yM5L2c5paH5bCx56iz5LqG44CCIl0sIm1ldGhvZCI6WyLlrqHpopjlrqHkuInpgY3vvJrnrKzkuIDpgY3nnIvkuLvpopjvvIjlhpnku4DkuYjvvInvvIznrKzkuozpgY3nnIvpmZDlrprvvIjop5LluqbjgIHmlofkvZPjgIHouqvku73mnInmsqHmnInopoHmsYLvvInvvIznrKzkuInpgY3nnIvlrZfmlbDvvIjkuIDoiKwgMTAwMCDlrZflt6blj7PvvIzlt67lpKrlpJropoHmiaPliIbvvInjgILpopjlubLph4zliJLnur/nu5nnmoTlj6XlrZDvvIzlvoDlvoDlsLHmmK/nq4vmhI/nmoTpkqXljJnjgIIiLCLlm57mnZDmlpnlrprorrrngrnvvJrmiormnZDmlpnph4zlj43lpI3lh7rnjrDnmoTkuLvpopjor43mib7lh7rmnaXvvIznu5PlkIjpopjlubLpmZDlrprvvIzlhpnmiJDkuIDlj6XlrozmlbTnmoTkuK3lv4PorrrngrnvvIzoh6rlt7Hpu5jlv7XkuIDpgY3vvJrov5nlj6Xor53og73kuI3og73nu5/pooblhajmlofvvJ8iLCLliJfmj5DnurLlho3liqjnrJTvvJrnlKjkupTliIbpkp/miorkuInkuKrliIborrrngrnlkozmr4/mrrXopoHnlKjnmoTkuovkvovliJflnKjojYnnqL/kuIrjgILliIborrrngrnkuYvpl7TopoHlubbliJfkuI3ph43lpI3jgIHlkIjotbfmnaXog73mkpHotbfmgLvorrrngrnvvIzov5nmmK/kvZzmlofmnIDlgLzpkrHnmoTkupTliIbpkp/jgIIiLCLlvIDlpLTkuInkupTlj6XmiJDmrrXvvJrnlLHmnZDmlpnph4znmoTnjrDosaHmiJbpl67popjliIflhaXvvIznroDnn63liIbmnpDvvIzkuIDkuKTlj6XlhoXkuq7mmI7kuK3lv4PorrrngrnjgILlvIDlpLTkuI3nu5Xov5zjgIHkuI3loIblkI3oqIDjgIHkuI3ov5/ov5/kuI3ngrnpopjjgIIiLCLkuLvkvZPmrrXlm5vmraXotbDvvJrop4Lngrnlj6XvvIjliIborrrngrnvvInlvIDlpLTvvIzmjqXnnYDmkYbkuovkvovmiJborrLpgZPnkIbvvIznhLblkI7liIbmnpDkuovkvovlkozop4LngrnnmoTlhbPns7vvvIzmnIDlkI7nlKjkuIDlj6Xor53lm57miaPliIborrrngrnjgILmr4/mrrXpg73mjInov5nkuKroioLlpY/lhpnvvIznu5PmnoToh6rnhLbmlbTpvZDjgIIiLCLnu5PlsL7mlLbmnZ/ljYfljY7vvJrlm57miaPkuK3lv4PorrrngrnvvIzlkbzlupTlvIDlpLTvvIzlj6/ku6XlsZXmnJvmiJblj5Hlh7rlj7flj6zvvIzkvYbkuI3mj5DmlrDop4LngrnjgIHkuI3liqDmlrDkuovkvovjgILlhpnlrozmlbDkuIDpgY3lrZfmlbDvvIzmo4Dmn6XmnInmsqHmnInmvI/lhpnnmoTmrrXokL3jgIIiXSwiZXgiOnsicyI6IuS+i+mimO+8muS7peOAjOWunuW5suOAjeS4uuS4u+mimOWGmeaWh+eroO+8jOS4i+WIl+agh+mimOacgOaBsOW9k+eahOaYr++8miIsIm8iOlsi5YWz5LqO5a6e5bmy55qE5LiA5Lqb5oOz5rOVIiwi5Lul5a6e5bmy56yD6KGMIOS5puWGmeaXtuS7o+etlOWNtyIsIuWunuW5suW+iOmHjeimgSIsIuaIkeeahOS4gOWkqSJdLCJhIjoxLCJ3Ijoi5aW95qCH6aKY6KaB6KeC54K56bKc5piO44CB5pyJ5paH6YeH5Y+I5omj6aKY77yaQiDnlKjlr7nku5flj6XlvI/miorjgIzlrp7lubLjgI3lkozku7flgLzokL3ngrnpg73ngrnlh7rmnaXkuobjgIJBIOWDj+maj+eslOaPkOe6su+8jEMg5piv5Y+j5Y+35rKh5bGV5byA77yMRCDlrozlhajot5HpopjjgIIifSwiZXgyIjp7InMiOiLkvovpopjkuozvvJrkuK3lv4PorrrngrnmmK/jgIzku6XlpYvmlpfngrnkuq7pnZLmmKXjgI3vvIzkuIvliJfliIborrrngrnooajov7DmnIDop4TojIPnmoTmmK/vvJoiLCJvIjpbIuWli+aWl+W+iOmH",
    "jeimgSIsIumdkuaYpemcgOimgeWli+aWl++8jOWli+aWl+eahOmdkuaYpeacgOe+juS4vSIsIuS7peeQhuaDs+mihuiIqu+8jOaKiuWli+aWl+WGmei/m+mdkuaYpeeahOWdkOagh++8m+S7peacrOmihueri+i6q++8jOiuqeWli+aWl+aLpeaciei/h+ehrOeahOW6leawlO+8m+S7peaLheW9k+S9nOetlO+8jOeUqOWli+aWl+ivoOmHiumdkuaYpeeahOS7t+WAvCIsIuWli+aWl+OAgeWli+aWl+OAgeWGjeWli+aWlyJdLCJhIjoyLCJ3Ijoi56ys5LiA5q2l55yL5qCH5YeG77ya5YiG6K6654K56KaB5oiQ5Y+l44CB5pyJ6KeS5bqm5beu5byC44CB6IO95bGV5byA6K666K+B44CC56ys5LqM5q2l6YCQ6aG55a+554Wn77yaQSDlj6rmnInlh6DkuKror43vvIzkuI3mmK/lj6XlrZDvvIzkuZ/msqHmnInlsZXlvIDnmoTnqbrpl7TvvJtCIOaYr+S4gOWPpeWPo+WPt+W8j+eahOihqOaAge+8jOS7jeWBnOeVmeWcqOS4reW/g+iuuueCueWxgumdou+8jOayoeacieWIhuWHuuinkuW6pu+8m0Mg55So5LiJ5Liq5a+55LuX5Y+l5YiG5Yir5LuO55CG5oOz44CB5pys6aKG44CB5ouF5b2T5LiJ5Liq6KeS5bqm5bGV5byA77yM5LqS5LiN6YeN5aSN5Y+I6YO95omj5L2P5aWL5paX5LiO6Z2S5pil77yM5piv6KeE6IyD55qE5YiG6K6654K577ybRCDmmK/lj6Plj7flj6DliqDvvIzmsqHmnInkv6Hmga/ph4/jgILmiYDku6XpgIkgQ+OAgiJ9LCJ0cmFwcyI6WyLliIborrrngrnkuYvpl7TkuI3og73kupLnm7jph43lpI3vvIzkuZ/kuI3og73lkozkuK3lv4PorrrngrnohLHoioLvvJrkuInkuKrliIborrrngrnmi4blvIDopoHmmK/kuInkuKrop5LluqbvvIzlkIjotbfmnaXopoHmraPlpb3mkpHotbfmgLvorrrngrnjgIIiLCLlvIDlpLTliKvnu5Xov5zvvJrkuInkupTlj6XkuYvlhoXkuq7mmI7op4LngrnvvIzpmIXljbfogIHluIjlhYjnnIvnq4vmhI/vvIzov5/ov5/kuI3ngrnpopjmnIDlkIPkuo/jgIIiLCLmoIfpopjlhYjooYzvvJrmoIfpopjlsLHmmK/orrrngrnnmoTpl6jpnaLvvIzopoHop4LngrnpspzmmI7jgIHmiaPkvY/kuLvpopjjgILlj6rlhpnjgIzorrrlrp7lubLjgI3ov5nnp43ljYrlj6Xor53moIfpopjvvIznrYnkuo7msqHmiorop4Lngrnkuq7lh7rmnaXjgIIiXSwic3VtIjoi5aSn5L2c5paH5YWI5a6h6aKY44CB5YaN5a6a6K6654K544CB5YaN5YiX5o+Q57qy77yM57uT5p6E55So5oC75YiG5oC777yM5Li75L2T5q615oyJ6KeC54K55Y+l5Yqg5LqL5L6L5Yqg5YiG5p6Q5Yqg5Zue5omj5YaZ44CC6ZiF5Y235YWI55yL56uL5oSP5ZKM57uT5p6E77yM5oqK6L+Z5Lik5qC35YGa56iz77yM5q+U5aCG6L6e6Je76YeN6KaB5b6X5aSa44CCIiwicXVpeiI6W3sicyI6IuWGmeeUs+iuuuWkp+S9nOaWh+aXtu+8jOesrOS4gOatpeW6lOivpeWBmuS7gOS5iO+8nyIsIm8iOlsi5YWI5YiX5o+Q57qy5YaN5oWi5oWi5oOz56uL5oSPIiwi5a6h5riF6aKY5bmy6KaB5rGC77yM57uT5ZCI5p2Q5paZ5Li76aKY56Gu5a6a5Lit5b+D6K6654K5Iiwi5YWI5oqK5byA5aS056ys5LiA5q615YaZ5ryC5LquIiwi5YWI5pWw5aW95a2X5pWw5qC85a2Q5YaN5YiG6YWN5q616JC9Il0sImEiOjEsInciOiLnq4vmhI/lhrPlrprlhajmlofmiJDotKXvvJrlhYjlrqHpopjlubLvvIjlhpnku4DkuYjkuLvpopjjgIHku4DkuYjmlofkvZPjgIHop5LluqbmnInmsqHmnInpmZDlrprvvInvvIzlho3lm57mnZDmlpnmib7kuLvpopjor43vvIzlrprkuIvkuK3lv4PorrrngrnvvIzmj5DnurLlkozmrrXokL3pg73mmK/kuLrorrrngrnmnI3liqHnmoTjgIIifSx7InMiOiLkuIvliJfliIborrrngrnnmoTorr7nva7vvIzmnIDlkIjnkIbnmoTkuIDnu4TmmK/vvIjkuK3lv4PorrrngrnvvJrku6XliJvmlrDpqbHliqjkuaHmnZHkuqfkuJrmjK/lhbTvvInvvJoiLCJvIjpbIuWIm+aWsOW+iOmHjeimge+8m+WIm+aWsOmdnuW4uOWFs+mUru+8m+WIm+aWsOS4jeWPr+aIlue8uiIsIuS5oeadkeS6p+S4mumcgOimgeWIm+aWsO+8m+WGnOawkemcgOimgeWinuaUtu+8m+WGnOadkemcgOimgeS6uuaJjSIsIuS7peaKgOacr+WIm+aWsOaPkOWNh+S6p+S4muaViOebiu+8m+S7peaooeW8j+WIm+aWsOaLk+WuvemUgOWUrua4oOmBk++8m+S7peWItuW6puWIm+aWsOa/gOWPkeS4u+S9k+a0u+WKmyIsIuWIm+aWsOaYr+esrOS4gOWKqOWKm++8m+WIm+aWsOaYr+S4lueVjOa9rua1ge+8m+WIm+aWsOaXoOWkhOS4jeWcqCJdLCJhIjoyLCJ3IjoiQyDnmoTkuInkuKrliIborrrngrnku47mioDmnK/jgIHmqKHlvI/jgIHl",
    "iLbluqbkuInkuKrop5LluqblsZXlvIDvvIzkupLkuI3ph43lpI3vvIzlj4jpg73miaPkvY/jgIzliJvmlrDpqbHliqjkuqfkuJrmjK/lhbTjgI3jgIJBIOaYr+WQjOS5ieWPjeWkje+8m0Ig5ZCO5Lik5Liq5YiG6K6654K56ISx56a75LqG44CM5Yib5paw44CN6L+Z5Liq6aKY55y877ybRCDlhajmmK/nqbrms5vlj6Plj7fvvIzmsqHmnInokL3liLDkuaHmnZHkuqfkuJrkuIrjgIIifSx7InMiOiLlpKfkvZzmlofnmoTlvIDlpLTvvIzmnIDmgbDlvZPnmoTlhpnms5XmmK/vvJoiLCJvIjpbIueUseadkOaWmeS4reeahOeOsOixoeaIlumXrumimOWIh+WFpe+8jOeugOefreWIhuaekOWQjuS6ruaYjuS4reW/g+iuuueCuSIsIuWFiOiusuS4gOS4quS4juS4u+mimOaXoOWFs+eahOWOhuWPsuaVheS6iyIsIuaKiuS4ieS4quWIhuiuuueCueWFiOWujOaVtOe9l+WIl+S4gOmBjSIsIuS7juebmOWPpOW8gOWkqei+n+WcsOWGmei1t++8jOaFouaFouW8leWIsOS4u+mimCJdLCJhIjowLCJ3Ijoi5byA5aS06LS15Zyo5b+r77ya5byV546w6LGh44CB54K56Zeu6aKY44CB5Lqu6KeC54K577yM5LiJ5LqU5Y+l5a6M5oiQ44CCQuOAgUQg57uV5b6X5aSq6L+c77ybQyDmiorkuLvkvZPmrrXnmoTlhoXlrrnmj5DliY3lgJLlh7rmnaXvvIzlvIDlpLTlkozmraPmlofpg73kvJrmmL7lvpfph43lpI3jgIIifSx7InMiOiLkuIvliJfkvb/nlKjmnZDmlpnkuovkvovnmoTmlrnlvI/vvIzplJnor6/nmoTmmK/vvJoiLCJvIjpbIuaKiuS6i+S+i+amguaLrOaIkOS4pOS4ieWPpeivne+8jOWGjeWKoOS7peWIhuaekOivhOiuuiIsIuS4gOS4quWIhuiuuueCuemFjeS4gOS4quacgOi0tOWIh+eahOS6i+S+iyIsIuaKiuadkOaWmeS4reeahOS6i+S+i+Wkp+auteeFp+aKhOS4i+adpeWFheWtl+aVsCIsIuS6i+S+i+S5i+WQjueUqOS4gOWPpeivneWbnuaJo+WIhuiuuueCuSJdLCJhIjoyLCJ3Ijoi5pys6aKY6YCJ6ZSZ6K+v55qE5LiA6aG544CC5aSn5q6154Wn5oqE5p2Q5paZ5pei5LiN566X6K666K+B77yM5Lmf5Lya6KKr5oyJ5oqE6KKt5aSE55CG5YiG44CC5q2j56Gu5YGa5rOV5piv5qaC5ous5LqL5L6L44CB5YiG5p6Q5LqL5L6L44CB5Zue5omj6KeC54K577yM6K6p5LqL5L6L5Li66K6654K55pyN5Yqh44CCIn0seyJzIjoi5aSn5L2c5paH55qE57uT5bC+77yM5pyA5oGw5b2T55qE5YaZ5rOV5piv77yaIiwibyI6WyLmj5Dlh7rkuIDkuKrmraPmlofmsqHorrror4Hov4fnmoTmlrDop4LngrkiLCLlm57miaPkuLvpopjvvIzmgLvnu5PlhajmlofvvIzpgILlvZPljYfljY7mlLbmnZ8iLCLlho3ooaXlhYXkuIDkuKrmlrDkuovkvovmiorlrZfmlbDlhpnmu6EiLCLnlKjjgIzku6XkuIrlsLHmmK/miJHnmoTnnIvms5XjgI3ojYnojYnnu5PmnZ8iXSwiYSI6MSwidyI6Iue7k+WwvueahOS7u+WKoeaYr+aUtu+8muWbnuaJo+S4reW/g+iuuueCueOAgeWRvOW6lOW8gOWktOOAgemAguW6puWNh+WNjuOAgkEg5byV5YWl5paw6KeC54K55Lya6K6p57uT5p6E5pWj5o6J77ybQyDnmoTmlrDkuovkvovlupTor6XmlL7lnKjmraPmlofvvJtEIOi/h+S6jumaj+aEj++8jOi1t+S4jeWIsOaUtuadn+S9nOeUqOOAgiJ9XX1d",
]
