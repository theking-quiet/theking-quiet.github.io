// v59 rebuild trigger
import SwiftUI
import UIKit
import Combine
import Security
import SafariServices

// 考公学习·反复学 原生版:首页/反复学(轮次+今日任务+红标弱项)/66微课讲解+随堂测/刷题/模考/时政/申论全文写作+AI批改/收藏笔记/错题本
// 教学法:轮回经验树法——66微课一轮反复学,错题写一句话经验挂知识点,1/3/7天空白复测,轮末只攻红标再开新轮
// 数据:题库分片从用户自己的 GitHub Pages 按需下载,缓存本地,之后离线可用。
// 进度:本地 JSON + Supabase 云同步(与网页版同一张表 kaogong_progress,合并保留未知字段)。

// 界面减色（第二批三端同步）：只用蓝白灰，红/绿只表示答错/答对与红标弱项；
// 不再用橙/青绿/多色标签。三版仅蓝的深浅与灰蓝之别（我的→目标分与数据里切换）。
// 主题必须可观察:旧版 kTeal 直读 UserDefaults,点选后没有任何 View 被通知重绘,
// 看起来就是「按钮没反应」。ThemeStore 发布变化,所有用到 kTeal 的 View 都注入
// @EnvironmentObject theme 订阅,点选即全 App 变色;didSet 落盘 uiVersion 持久化。
// 官方原文应用内打开(录屏验收2026-12-24:裸跳Safari+http不安全提示吓人)
struct SafariSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }
    func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}
struct IdentifiableURL: Identifiable { let url: URL; var id: String { url.absoluteString } }
func hideKeyboard() { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
extension View {
    func keyboardDone() -> some View { self.scrollDismissesKeyboard(.interactively).toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("完成") { hideKeyboard() } } } }
    // 二级页留白收紧(2026-12-24审计):List 组间距收到10;部署目标 iOS16,listSectionSpacing 是 iOS17+ 必须守卫
    @ViewBuilder func tightList() -> some View {
        if #available(iOS 17.0, *) { self.listSectionSpacing(10) } else { self }
    }
    // 详情类二级页隐藏底栏(安卓已自动隐藏为标杆);列表类不加,保留页签切换
    func hideTabBar() -> some View { self.toolbar(.hidden, for: .tabBar) }
    // 卡内边距标尺:横14纵12(替代处处 .padding()=16)
    func tightCardPadding() -> some View { self.padding(.horizontal, 14).padding(.vertical, 12) }
}
// 紧凑空状态:一句原因+一个下一步按钮,上距24不占半屏(替代 padding(.top,60/80) 硬撑)
struct CompactEmptyView: View {
    let text: String
    var actionTitle: String = ""
    var action: (() -> Void)? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text).font(.subheadline).foregroundColor(.secondary)
            if !actionTitle.isEmpty, let action = action {
                Button(actionTitle, action: action).font(.subheadline.bold()).foregroundColor(kTeal)
            }
        }.padding(.top, 24).frame(maxWidth: .infinity, alignment: .leading)
    }
}
// 状态徽标(进度节点/二稿/证据账本共用)
struct StatusBadge: View {
    let text: String
    var color: Color = kTeal
    var body: some View {
        Text(text).font(.caption2.bold()).foregroundColor(color)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(color.opacity(0.12)).cornerRadius(6)
    }
}

final class ThemeStore: ObservableObject {
    static let shared = ThemeStore()
    @Published var version: Int {
        didSet { UserDefaults.standard.set(version, forKey: "uiVersion") }
    }
    private init() { version = UserDefaults.standard.integer(forKey: "uiVersion") }
    var accent: Color { Self.accent(for: version) }
    static func accent(for v: Int) -> Color {
        switch v {
        case 1: return Color(red: 0.016, green: 0.510, blue: 0.780) // 天蓝 #0284c7(与品牌蓝拉开差距,切换看得见)
        case 2: return Color(red: 0.278, green: 0.333, blue: 0.412) // 灰蓝 #475569
        default: return Color(red: 0.118, green: 0.251, blue: 0.686) // 品牌蓝 #1e40af
        }
    }
    static func name(for v: Int) -> String {
        switch v {
        case 1: return "B 天蓝"
        case 2: return "C 灰蓝"
        default: return "A 品牌蓝"
        }
    }
}
var kTeal: Color { ThemeStore.shared.accent }
// % 号严格不断行:在数字与 %/% 与数字之间插 WORD JOINER(U+2060),
// CoreText 断行器不会在此处断开;题干/选项/解析/材料经 RichText.clean 全覆盖。
func noBreakPercent(_ text: String) -> String {
    let chars = Array(text)
    var out = ""
    out.reserveCapacity(chars.count + 4)
    for i in chars.indices {
        let c = chars[i]
        if (c == "%" || c == "％") && i > 0 && chars[i - 1].isNumber { out += "\u{2060}" }
        out.append(c)
        if (c == "%" || c == "％") && i + 1 < chars.count && chars[i + 1].isNumber { out += "\u{2060}" }
    }
    return out
}
// 0% 不误导:原生 ProgressView 在 0 时仍画一个蓝色圆点,像已经开始。
// value<=0 只画灰色轨道(空),>0 才画填充;百分比文字由调用处另行标注。
struct SafeProgressBar: View {
    @EnvironmentObject var theme: ThemeStore
    let value: Double
    let total: Double
    var body: some View {
        if value <= 0 {
            Capsule().fill(Color(.systemGray5)).frame(height: 6)
                .accessibilityLabel("尚未开始")
        } else {
            ProgressView(value: min(value, max(total, 1)), total: max(total, 1))
                .tint(kTeal)
        }
    }
}
// 间隔复习说明：借 FSRS 的到期复测思路，当前是 1/3/7 固定档位，不冒充完整 FSRS 参数模型
let kFsrsNote = "间隔复习（FSRS 思路）：错题与收藏按 1/3/7 天到期复测，答对且不超时才拉长间隔，再错回到 1 天。当前是固定档位，不是完整 FSRS 参数模型。"
let kFilterNote = "多维筛选：申论列表可按年份 / 地区 / 关键词多词搜索（如「2025 河南」），行测先按模块树选题。河南标注59道，覆盖有限已标注；申论索引3562条＋内置原创4道＝3566道。题库暂无难度标注，难度筛选无数据、暂不提供。"
struct UiVersionPicker: View {
    @EnvironmentObject var theme: ThemeStore
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("界面颜色").font(.subheadline)
            HStack(spacing: 10) {
                ForEach(0..<3, id: \.self) { v in
                    Button { theme.version = v } label: {
                        VStack(spacing: 6) {
                            Circle().fill(ThemeStore.accent(for: v))
                                .frame(width: 26, height: 26)
                                .overlay {
                                    if theme.version == v {
                                        Image(systemName: "checkmark")
                                            .font(.caption.bold()).foregroundColor(.white)
                                    }
                                }
                            Text(ThemeStore.name(for: v)).font(.caption.bold())
                                .foregroundColor(.primary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .padding(.vertical, 8)
                        .background(theme.version == v
                            ? ThemeStore.accent(for: v).opacity(0.14)
                            : Color(.secondarySystemBackground))
                        .cornerRadius(12)
                        .overlay(RoundedRectangle(cornerRadius: 12)
                            .stroke(theme.version == v ? ThemeStore.accent(for: v) : Color(.separator),
                                    lineWidth: theme.version == v ? 2 : 1))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(ThemeStore.name(for: v))
                    .accessibilityAddTraits(theme.version == v ? [.isSelected] : [])
                }
            }
            Text("当前：\(ThemeStore.name(for: theme.version)) · 点选立即生效并保存，下次打开保持。")
                .font(.caption).foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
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


// v86 同步网页v83-v85:争议图推33隔离(不进过关/掌握,自由刷题保留标注)+v83争议/双答案/公式图缺9隔离+仲裁修正表
let kDisputedGraphic: Set<Int> = [10297148,13504266,16593051,1796428,1797352,19889498,2024142,2047762,2051112,2172864,2188180,2188184,2188862,2247186,2261563,2295535,2307699,2376453,2376548,2376763,2376811,2387995,2605835,2730660,3523361,3523381,4630369,4651897,4651997,4818229,5484014,5509864,5697866]
let kBadQ83: Set<Int> = [2057028,2031294,17058550,2056996,91025618,91026301,2261654,2188354,91026449]
func isDisputedQ(_ id: Int?) -> Bool { id.map { kDisputedGraphic.contains($0) } ?? false }
// v91治理门禁218道(网页1882行GATED_SET原样内嵌):C/D/争议不进过关/计分/复测,自由刷题保留标注
let kGatedQ: Set<Int> = [
    10507, 10609, 16047, 19165, 21203, 21219, 23593, 43711, 44811, 46365, 49501, 50823,
    51871, 161375, 161395, 455317, 455453, 455935, 563371, 563375, 563379, 563383, 636659, 826889,
    1002851, 1325769, 1368229, 1378887, 1388279, 1392529, 1392531, 1703788, 1723452, 1723462, 1796428, 1796628,
    1797228, 2001600, 2006590, 2006600, 2024142, 2028294, 2028512, 2030100, 2031294, 2033326, 2033494, 2033526,
    2035196, 2035228, 2045696, 2047016, 2047686, 2047762, 2047856, 2049508, 2049574, 2049816, 2051112, 2051514,
    2054058, 2054188, 2054190, 2054192, 2054198, 2054200, 2055662, 2056846, 2056862, 2056996, 2057028, 2057174,
    2062702, 2067090, 2137220, 2139582, 2144665, 2184725, 2185083, 2187400, 2187747, 2187882, 2188017, 2188166,
    2188180, 2188184, 2188248, 2188862, 2247184, 2247198, 2247343, 2253320, 2255838, 2256410, 2262519, 2262520,
    2270558, 2270747, 2271013, 2271356, 2271389, 2295535, 2307718, 2366004, 2376548, 2376779, 2376985, 2377200,
    2377370, 2377376, 2377379, 2377425, 2385145, 2387370, 2387995, 2388023, 2389784, 2393704, 2393991, 2423390,
    2443005, 2452803, 2453240, 2456407, 2461720, 2571720, 2578095, 2605854, 2616030, 2616142, 2616157, 2640964,
    2672108, 2725553, 2730718, 2732692, 2750743, 3522681, 3523381, 4004823, 4004839, 4554078, 4658479, 4673201,
    4673229, 4767997, 4792807, 4801479, 4925424, 5102133, 5102238, 5102353, 5102464, 5102596, 5112026, 5423865,
    5484014, 5509547, 5509608, 5510003, 5660597, 5699374, 5702232, 5893597, 5908627, 5908635, 5911287, 11367764,
    11446002, 11789767, 12561810, 12882021, 15833756, 16593166, 18649985, 19526318, 91006148, 91007100, 91013392, 91013733,
    91013953, 91016012, 91016521, 91023758, 91023760, 91023761, 91023762, 91023763, 91023764, 91023765, 91023766, 91023767,
    91024094, 91024099, 91024100, 91024103, 91024165, 91024421, 91024422, 91024423, 91024425, 91024426, 91024427, 91024428,
    91024429, 91024430, 91024824, 91024825, 91024827, 91024828, 91024829, 91024831, 91024833, 91025519, 91025618, 91025776,
    91025959, 91026962
]
// P0 治理名单配置化:内嵌218为兜底;启动/设置刷新拉 quality-index.json 成功后动态替换
// (Store.refreshQualityIndex),失败/离线保持内嵌或上次缓存,绝不因拉取失败放行隔离题。
struct QualityAudit: Codable, Equatable {
    var a: Int; var b: Int; var c: Int; var d: Int; var disputed: Int
    var version: Int; var generated: String; var source: String // 内嵌兜底/本地缓存/云端quality-index
    var gatedCount: Int
    static let embedded = QualityAudit(a: 39166, b: 50, c: 60, d: 0, disputed: 158,
                                       version: 1, generated: "2026-12-23",
                                       source: "内嵌兜底", gatedCount: 218)
    var summary: String {
        "A \(a) · B \(b) · C \(c) · D \(d) · 争议 \(disputed) · 隔离 \(gatedCount)（\(source) v\(version) \(generated)）"
    }
}
final class QualityGate {
    static let shared = QualityGate()
    private let lock = NSLock()
    private var gated: Set<Int> = kGatedQ
    private var audit = QualityAudit.embedded
    func contains(_ id: Int) -> Bool { lock.lock(); defer { lock.unlock() }; return gated.contains(id) }
    func snapshot() -> (Set<Int>, QualityAudit) { lock.lock(); defer { lock.unlock() }; return (gated, audit) }
    func install(gated: Set<Int>, audit: QualityAudit) {
        lock.lock(); self.gated = gated; self.audit = audit; lock.unlock()
    }
}
func isGatedQ(_ id: Int?) -> Bool { id.map { QualityGate.shared.contains($0) } ?? false }
func isIsolatedQ(_ id: Int?) -> Bool { id.map { kDisputedGraphic.contains($0) || kBadQ83.contains($0) || QualityGate.shared.contains($0) } ?? false }
let kFixQ: [Int: (Int, String)] = [
    2047030: (0, "肖邦是浪漫主义钢琴音乐代表人物，不是古典主义交响乐代表人物，A项说法错误。本题为选非题，故正确答案为A。海顿被誉为“交响乐之父”，交响乐由大型管弦乐队演奏，锣来自中国，均无误。"),
    11226405: (1, "本题考查法律常识。 A项错误，根据《中华人民共和国行政许可法》第五十条第二款规定：“行政机关应当根据被许可人的申请，在该行政许可有效期届满前作出是否准予延续的决定；逾期未作决定的，视为准予延续。”对于被许可人的延续申请，行政机关的决定只有是否准予，暂停许可”不属于行政许可延续的法定处理方式。 B项正确，D项错误，根据《食品经营许可和备案管理办法》第三十四条第三款规定：“申请变更或者延续食品经营许可时，申请人声明经营条件未发生变化、经营项目减项或者未发生变化的，市场监督管理部门可以不进行现场核查，对申请材料齐全、符合法定形式的，当场作出准予变更或者延续食品经营许可决定。”可见，延续申请的审查范围仅限经营条件、经营项目与行政许可直接相关的条件，噪声污染、用电安全隐患并非本案中与食品安全直接相关的条件，行政机关无需将相邻关系因素作为延续申请的考量因素。 C项错误，根据《食品经营许可和备案管理办法》第三十三条规定：“食品经营者申请延续食品经营许可的，应当提交食品经营许可延续申请书，以及与延续食品经营许可事项有关的其他材料。食品经营者取得纸质食品经营许可证正本、副本的，应当同时提交。”行政许可延续与初次许可的法律性质、审查强度、材料要求存在法定差异，二者不能等同。延续申请无需按照初次许可申请要件重新审核。 故正确答案为B。"),
    2006590: (0, "题干核心是：知道的承认知道、不知道的承认不知道，这才是智慧。A项“承认自己有所知、有所不知”与之对应。B项只说承认不知，片面；D项只说承认所知，片面；C项讲“不知却说知道是愚笨”，题干未直接给出愚笨的判定（形式逻辑角度C有争议，语义角度倾向A）。故正确答案为A。"),
    2054104: (2, "应用科学学研究经济效益、组织管理、心理现象、行为规范、语言符号等。科学伦理学研究科学活动的行为规范，属于应用科学学，C项符合。科学哲学、科学思想史研究科学的性质与发展规律，属理论科学学；科学方法论研究科学的方法，题干把“方法”划入理论科学学。故正确答案为C。"),
    2052210: (1, "排序第一级是拼音字母顺序，同音字拼音相同，必然前后相连排在一起，B项为真。A项笔画排序只在同音同调内比较；C项题干未提同笔顺；D项同音同调同笔画数的字起笔笔形可以相同。故正确答案为B。"),
    2056996: (1, "题干给出：高血压患者心率大于84次/分时冠心病风险翻倍、大于79次/分时死亡风险增加。由此可推出正常范围内心率较快的高血压患者继发其他疾病风险更高，B项符合。A项血糖血脂无中生有；C项把84次当作才需管理的门槛，79次以上风险已增加，表述不严谨（有争议）；D项无比较依据。故正确答案为B。"),
    2055772: (0, "本题考查科技常识，主要考查相对论的相关知识。 A项：正确，爱因斯坦在建立广义相对论时，提出了四个实验，并得到验证，分别是引力红移、光线偏折、水星近日点的进动、雷达回波实验。因此是经过实验验证的理论体系。 B项：错误，狭义相对论两个基本假设之一是在不同惯性参考系中，一切物理定律都是相同的。所以，物理定理和参考系的选择与相对论的基本假设无关。 C项：错误，牛顿运动定律只能处理宏观物体的低速运动问题，对高速移动和微观粒子的运动不适用。所以，微观粒子的高速运动不遵循牛顿运动定律，而遵守相对论规律。 D项：错误，根据相对论的基本理论可知，物体运动时的质量总大于静止时的质量。 故正确答案为A。"),
    2037926: (3, "数列无明显规律但起伏较大，优先考虑幂次数列。观察数列各项，并没有发现明显的幂次数，但都在幂次数附近，因此为幂次修正数列，可将原数列各项写成： ； ； ； ， 发现幂次数列的底数和指数都是自然数列，修正项为-1。则数列下一项应为。 故正确答案为D。"),
    49587: (0, "文段首句指出近年中国的投资环境发生了根本性变化，外资企业需要在更高成本上与内资企业竞争。之后通过转折指出，“要素和能源资源成本上升”、“优惠政策取消”同时也将带来“经济发展水平和人民生活水平的提高、市场规模的扩大”和“提升国民待遇，挤出低效率企业，给市场公平竞争的机会”。故文段意在说明中国的投资环境在朝良性方向发展，对应A项。 B项，文段中没有论述“生产成本增加”与“外资注重效率”的关系，无中生有，排除； C项，取消外资优惠政策为投资环境变化的一部分，表述片面，排除； D项，文段论述的重点是中国的投资环境，选项偏离文段重点，排除。 故正确答案为A。"),
    2054034: (1, "第一空：重金属藏在土壤中不易被发现，用“隐蔽”；“分散/持久/严重”都不能对应“藏”。第二空：污染暴露慢、容易被人们“忽视”，与前文“需要更长时间才会暴露”呼应。故正确答案为B。"),
    2054048: (1, "文段说“山洞安全感”演化成“狭窄空间安全感”，两者都是狭窄封闭空间带来的安全感受，B项相符。A项“首先满足”无依据；C项扩大到所有动物；D项把具体演化泛化为“许多行为都源自古人类”，过度推论。故正确答案为B。"),
    2057028: (1, "横线与后文“极为细致且有一定深度”相反，指观察不深入、粗略。“走马观花”比喻粗略地观察事物，最贴合“观察生活”的语境；“浅尝辄止”侧重尝试一下就停下，与长期观察的语境不如B贴合（此题B/D有争议，倾向B）。“一蹴而就”指一步成功、“天马行空”指不受拘束，均不合。故正确答案为B。"),
    2055662: (3, "④先点明魏晋“工尺牍”与“善书”关系密切，⑥“这种情况”承接④并引史籍为证；①转入魏晋书家辈出，③承接①说许多书家擅长尺牍，②说尺牍因书法而受重视，⑤落到收藏价值。故顺序为④⑥①③②⑤，正确答案为D。（与A项①③④②⑤⑥有争议，倾向D）"),
    2006294: (3, "本题问“不能削弱”。A项指出智慧生命稀少且人类对其行为理解有误，动摇推论前提，能削弱；B项目前未发现其他智慧生命，直接削弱“可探测到”，能削弱；C项强调地球条件特殊才演化出高等智慧，说明智慧生命出现条件苛刻，能削弱；D项只是说没有先进地外文明访问地球，没访问不等于不存在、更不等于不可探测，不能削弱。故正确答案为D。（2026-12-23三源仲裁改键：原解析结论+DeepSeek盲解+人工核一致，原答案C更正为D）"),
    2038814: (1, "水上交通工具与陆上交通工具按运行环境划分，二者并列；人力交通工具按动力划分，与前两者都交叉（有人力水上工具，也有人力陆上工具）。A项湖北、湖南是并列省份，洞庭湖与二者是地理位置关系，不交叉；B项小说与戏剧是并列文体，中国文学作品与二者都交叉（有中国小说，也有中国戏剧），符合；C项哺乳动物与鸟都包含于恒温动物，是包含不是交叉；D项议会制国家与两党制国家本身交叉，不是并列。故正确答案为B。（2026-12-23原解析串题，已换原创解析，答案不变）"),
    2047024: (0, "本题为选非题。A项“天子呼来不上船，自称臣是酒中仙”出自杜甫《饮中八仙歌》，写的是李白，不是张旭，对应不正确，当选；B项“举世皆浊我独清，众人皆醉我独醒”出自屈原《渔父》，对应正确；C项“醉里挑灯看剑，梦回吹角连营”出自辛弃疾《破阵子》，对应正确；D项“对酒当歌，人生几何”出自曹操《短歌行》，对应正确。故正确答案为A。（2026-12-23原解析串题，已换原创解析，答案不变）")
]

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
    var seenAnswer: Bool? = nil // v90 看过解析标记(旧数据 nil)
    var subcat: String? = nil   // v90 粉笔子类键 大类/小类(旧数据 nil)
}
// v38 教学闭环：错因编码 / 复测队列 / 知识点掌握（与网页版同名同义）
let kErrDef: [(String, String)] = [("ERR_CONCEPT","概念不清"),("ERR_READ","审题漏条件"),
    ("ERR_STEP","步骤漏一步"),("ERR_CALC","计算错"),("ERR_TRAP","选项陷阱"),
    ("ERR_TIME","时间不够"),("ERR_GUESS","蒙的/没思路")] // 7类错因,与网页版一致
func errName(_ code: String?) -> String { kErrDef.first { $0.0 == code }?.1 ?? (code ?? "") }
func errAdvice(_ code: String?) -> String {
    switch code {
    case "ERR_CONCEPT": return "对策:回炉对应微课,先能复述概念再做变式题。"
    case "ERR_READ": return "对策:圈题干限定词(不/最/除),选前回看一遍条件。"
    case "ERR_STEP": return "对策:把方法步骤写成清单,每步打勾再下一步。"
    case "ERR_CALC": return "对策:先估算量级再精算,算完反代检查。"
    case "ERR_TRAP": return "对策:逐项排除并说出每个错项错在哪,不凭眼熟选。"
    case "ERR_TIME": return "对策:先跳难题保简单题,练速算与限时,超时先标记回头。"
    case "ERR_GUESS": return "对策:回炉本课方法,先能说清第一步再做同型题,不靠蒙。"
    default: return ""
    }
}
// v92 错因→训练动作映射(行测七错因;申论失分四类见 EssayDetailView)
let kErrActions: [String: (String, String)] = [
    "ERR_CONCEPT": ("去补这课/同类题", "概念没懂先补课再做同类题"),
    "ERR_READ": ("审题练同类题", "先圈限定词再做同类题"),
    "ERR_STEP": ("步骤练同类题", "按步骤链慢做同类题"),
    "ERR_CALC": ("限时计算练", "同类题限时练速度"),
    "ERR_TRAP": ("防陷阱同类题", "逐项排除练同类题"),
    "ERR_TIME": ("限时练", "去练习页限时做一组"),
    "ERR_GUESS": ("补课+复测", "没思路先补课，蒙对排复测"),
]
func kpIdForLesson(_ id: String) -> String { "kp-" + id.lowercased() }
func kpIdForModule(_ mod: String) -> String { "kp-mod-" + mod }
func timeLimitSecs(_ mod: String) -> Int {
    // catKey/module 可能是"大类/小类"(如 言语理解与表达/逻辑填空),先取大类再查表,
    // 否则整串查不到全落默认60:数量/资料假会误判、常识漏判
    let head = mod.split(separator: "/").first.map(String.init) ?? mod
    return ["言语理解":50,"言语理解与表达":50,"判断推理":60,"数量关系":90,"资料分析":90,
            "常识判断":30,"政治理论":30,"图形推理":60][head] ?? 60
}
// v91 FSRS影子状态:只记录不改到期日(到期仍1/3/7固定档)
struct FsrsShadow: Codable { var s: Double = 1; var d: Double = 5; var last: String = ""; var due: String? = nil; var reps: Int = 0; var lapses: Int = 0; var state: String = "shadow" }
struct ReviewItem: Codable, Identifiable {
    var id: String { key }
    var key: String; var qid: Int; var module: String; var stem: String
    var options: [String]; var answer: Int; var explain: String; var material: String?
    var step: Int; var next: String; var errTag: String? = nil; var kpId: String? = nil
    var exp: String? = nil      // v45 一句话经验随复测保留,改对移出错题本不丢(旧数据 nil)
    var updatedAt: Double? = nil // v45 云合并取新/墓碑比较 ms(旧数据 nil=0)
    var seenAnswer: Bool? = nil // v90 看过解析(旧数据 nil)
    var subcat: String? = nil   // v90 粉笔子类键,复测抽同子类未见新题用
    var fsrs: FsrsShadow? = nil // v91 FSRS影子(旧数据 nil)
}
struct KpStat: Codable { var attempts: Int = 0; var correct: Int = 0; var lastDay: String = ""; var title: String = "" }
// 二稿召回队列(云键 essayDue,与网页同名同义):step 阶梯 0批改后+1天写二稿 1二稿批改后+3天陌生复测 2陌生过后+7天 3再过+14天后销项
struct EssayDue: Codable, Identifiable {
    var id: String; var title: String; var step: Int; var due: String
    var weak: String? = nil            // v45 旧弱项字符串(兼容旧数据/旧端)
    var weakTags: [String]? = nil      // 与网页对齐的结构化弱项
    var draftState: String? = nil      // 与网页对齐:todo/written/graded/stranger
}
func addDaysString(_ n: Int) -> String {
    let d = Calendar.current.date(byAdding: .day, value: n, to: Date()) ?? Date()
    let c = Calendar.current.dateComponents([.year,.month,.day], from: d)
    return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0) // 与 todayString 同格式,字符串比较才成立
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
    var seenAnswer: Bool? = nil // v90 答前看过解析
    var fallback: Bool? = nil   // v90 复测回退原题:答对不推进不算独立掌握
    var subcat: String? = nil   // v90 粉笔子类键
    var reviewKey: String? = nil // v90 复测原队列key(未见新题推进原档用)
    init(key: Int, stem: String, options: [String], answer: Int, explain: String, material: String?, module: String, qid: Int?) {
        self.key = key; self.stem = stem; self.options = options; self.answer = answer
        self.explain = explain; self.material = material; self.module = module; self.qid = qid
    }
    init(question q: Question, module: String) {
        let fx = kFixQ[q.id]
        self.init(key: q.id, stem: q.s, options: q.o, answer: fx?.0 ?? q.a, explain: fx?.1 ?? q.w ?? "",
                  material: q.d, module: module, qid: q.id)
    }
    init(bank q: BankQ, module: String) {
        let k = (q.id != nil && q.id! > 0) ? q.id! : stableIntKey(q.s, q.o, q.a)
        let fx = q.id.flatMap { kFixQ[$0] }
        self.init(key: k, stem: q.s, options: q.o, answer: fx?.0 ?? q.a, explain: fx?.1 ?? q.w ?? "",
                  material: q.d, module: q.mod ?? module, qid: q.id)
    }
    init(wrong w: WrongItem) {
        self.init(key: w.qid, stem: w.stem, options: w.options, answer: w.answer,
                  explain: w.explain, material: w.material, module: w.module, qid: w.qid > 0 ? w.qid : nil)
        self.kpId = w.kpId // v45:错题重练不丢知识点归属
        self.seenAnswer = w.seenAnswer; self.subcat = w.subcat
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
    var guessN: Int? = nil; var unknownN: Int? = nil // v90 把握度计数(旧数据 nil)
    var unansweredN: Int? = nil; var timeoutN: Int? = nil
}
struct MockProgress: Codable {
    var id: String; var title: String; var items: [BankQ]; var picked: [Int]; var idx: Int
    var deadline: Double?   // 截止时刻 epoch 秒（运行中）；暂停时为 nil
    var remaining: Int      // 暂停时冻住的剩余秒数
    var paused: Bool
    var marked: [Bool]
    var confidence: [String]? = nil // v90 把握度 sure/unsure/guess/unknown,空串未标(旧进度 nil)
    var qTimes: [Int]? = nil        // v90 逐题秒数(旧进度 nil)
}
// v90 模考诊断:弱项聚合(去补这课/练同类题直达)+未归类计数
struct MockDiagWeak: Codable, Identifiable {
    var id: String { kpId }
    var kpId: String; var n: Int; var wrong: Int; var guess: Int; var unknown: Int; var timeout: Int
    var subcat: String? = nil
}
struct MockDiagItem: Codable {
    var key: String; var qid: Int? = nil; var kpId: String? = nil; var subcat: String? = nil
    var ok: Bool; var unanswered: Bool; var confidence: String? = nil; var marked: Bool = false
    var secs: Int? = nil; var timeout: Bool = false
}
struct MockDiag: Codable {
    var day: String; var mockId: String? = nil
    var weakKp: [MockDiagWeak] = []
    var guessN: Int = 0; var unknownN: Int = 0; var timeoutN: Int = 0
    var unansweredN: Int = 0; var unclassifiedN: Int = 0
    var items: [MockDiagItem] = []
    var reviewLog: [String]? = nil // v90 复测抽题日志(未见/回退原因)
    var reviewDay: String? = nil
}
// v91 事件账本:上限2000,去污染mastery判定随行
struct AttemptEvent: Codable, Identifiable {
    var id: String; var ts: Double; var day: String
    var qid: Int? = nil; var kpId: String? = nil; var stage: String = "quiz"
    var picked: Int? = nil; var correct: Bool = false
    var confidence: String? = nil; var hint: Bool = false
    var seenAnswer: Bool = false; var unseen: Bool = false
    var fallback: Bool = false; var timeout: Bool = false
    var gated: Bool = false; var mastery: Bool = false
    var secs: Int? = nil; var errTag: String? = nil; var legacy: Bool = false
}
// v91 kpState聚合(独立题口径)
struct KpState: Codable {
    var kpId: String; var indAttempts: Int = 0; var indCorrect: Int = 0
    var streak: Int = 0; var errDist: [String: Int] = [:]
    var lastStudy: String = ""; var nextReview: String = ""
    var mastery: Int = 0; var updatedAt: Double = 0
}
struct ExpTreeItem: Codable { var text: String; var errTag: String? = nil; var qkey: String = ""; var count: Int = 1; var day: String = "" }
struct ExpTreeNode: Codable { var title: String = ""; var items: [ExpTreeItem] = [] }
struct CoachIngested: Codable { var causes: Int = 0; var notes: Int = 0 }
struct SyncConflict: Codable { var ts: Double; var cloudRevision: Int = 0; var localRevision: Int = 0; var note: String = "" }
// v92 申论采分点逐条核对 + 二稿状态机
struct PointCheck: Codable {
    var point: String; var status: String = "unknown"; var hit: Bool? = nil
    var evidence: String = ""; var materialEvidence: String = ""; var fix: String = ""
}
struct EssayGradeSummary: Codable {
    var total: Double = 0; var max: Double = 0; var day: String = ""
    var pointsCheck: [PointCheck]? = nil
}
struct EssayDraftRec: Codable {
    var draft1: String = ""; var grade1: EssayGradeSummary? = nil
    var draft2: String = ""; var grade2: EssayGradeSummary? = nil
    var state: String = "todo" // todo待写二稿/written二稿已写待批改/graded二稿已批改
    var updatedAt: Double = 0
    var strangerId: String? = nil    // 陌生复测题 id(同题型未写过的真题,二稿批改后分配)
    var strangerState: String? = nil // pending待做/passed已过/failed未过(错因未关闭)
}
struct SZHistoryItem: Codable { var ts: Double; var score: Int; var total: Int; var mode: String }
struct GradeScore: Codable { var name: String; var score: Double?; var max: Double; var comment: String } // v92 score=null标异常不默认零
struct EssayGrade: Codable {
    var scores: [GradeScore]?; var total: Double; var max: Double
    var feedback: String; var rewrite: String; var raw: String?
    var day: String; var providerName: String
    var updatedAt: Double? = nil // v45 云合并取新 ms,旧数据 nil=0
    var pointsCheck: [PointCheck]? = nil // v92 逐采分点状态(旧数据 nil)
    var validationIssues: [String]? = nil // v92 批改校验异常
    var missingScore: Int? = nil
    var technique: String? = nil; var missing: [String]? = nil; var followUps: [String]? = nil
    var weakTags: [String]? = nil
}
struct LogEntry: Codable { var name: String; var score: Int; var total: Int; var day: String }
// GPT教学五项状态:全部可选字段,旧 state.json 无 teach5 解码为 nil,不丢旧进度
struct Teach5Socratic: Codable { var step: Int? = nil; var hint: Int? = nil; var done: Bool? = nil; var answer: String? = nil; var updatedAt: Double? = nil }
struct Teach5Daily: Codable { var day: String? = nil; var score: Int? = nil; var total: Int? = nil; var done: Bool? = nil; var updatedAt: Double? = nil }
struct Teach5Resume: Codable { var kind: String? = nil; var ref: String? = nil; var title: String? = nil; var questions: [QuizQ]? = nil; var idx: Int? = nil; var score: Int? = nil; var day: String? = nil; var updatedAt: Double? = nil }
struct Teach5Essay: Codable { var round: Int? = nil; var question: String? = nil; var answer: String? = nil; var done: Bool? = nil; var updatedAt: Double? = nil }
// 六类辨析短训记录:首选计次(纠偏后改对不重复计),weak 记混淆对「选错类→应选类」次数,供诊断给动作
struct Teach5Liulei: Codable {
    var attempts: Int = 0; var correct: Int = 0
    var weak: [String: Int]? = nil; var lastDay: String? = nil; var updatedAt: Double? = nil
}
struct Teach5State: Codable {
    var socratic: [String: Teach5Socratic]? = nil // lessonId -> 苏格拉底卡进度(暂停续学)
    var variant: [String: String]? = nil          // 错题 qid -> "日期 · 得分/题数"
    var daily: Teach5Daily? = nil                 // 每日独立验收5题结果
    var resume: Teach5Resume? = nil               // 暂停续学:未做完的验收/变式/随堂测原题+进度
    var essay: [String: Teach5Essay]? = nil       // 申论追问查漏(≤2轮)
    var liulei: Teach5Liulei? = nil               // 六类信息辨析短训(问题/原因/对策/成效/影响/做法)
    // D1 写作页审题四步勾选:essayId -> [判题型,圈限定,分段找点,定输出];可选新字段,
    // 旧数据 nil 不丢进度;随 teach5 整行透传(旧端未知字段忽略,不改同步/CAS 语义)
    var shentiChecks: [String: [Bool]]? = nil
    var updatedAt: Double? = nil
}

// P0 Schema 契约:schemaVersion 单调递增、只升不降;每版迁移见 Store.migrateLoadedState。
// v5: v90-v92 基线(revision/attemptEvents/kpState/essayDraftRecs/syncConflicts/未知字段透传)
// v6: P0 数据安全——本机草稿 canonical 名 localEssayDrafts(旧 essayDrafts 只读兼容+过渡镜像)、
//     墓碑因果序列 tombstoneSeq/rejoinSeq(Lamport seq 为主、时间辅助)、writerId 设备唯一。
// 云端二稿 canonical 键 essayDraftRecs;旧键 essayDrafts 读取兼容、过渡期镜像写(网页v92仍读旧键)。
let kSchemaVersion = 6
let kTombstoneGCDays: Double = 90 // 墓碑 GC 窗口:超过且已被云端确认(lastSyncRevision>seq)才回收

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
    var essayDrafts: [String: String]? = nil // 旧名(本机草稿):只读兼容+过渡镜像写,canonical 见 localEssayDrafts
    var essayDraftUpdated: [String: Double]? = nil // 旧名,同上
    var localEssayDrafts: [String: String]? = nil // P0 v6 本机申论草稿(与云端二稿 essayDraftRecs 区分)
    var localEssayDraftUpdated: [String: Double]? = nil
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
    var reviewDeleted: [String: Double]? = nil // v45 复测掌握移出墓碑 key->ms,防云同步复活
    var flushedSessionIds: [String]? = nil // v45 已落盘会话答题 id,防杀进程恢复重复计分
    var dailyEssay: [String: DailyEssayState]? = nil // v60 每日范文已看/仿写
    var teach5: Teach5State? = nil // GPT教学五项,旧数据 nil
    var attemptEvents: [AttemptEvent]? = nil // v91 事件账本
    var kpState: [String: KpState]? = nil
    var mockDiag: MockDiag? = nil // v90 模考诊断
    var expTree: [String: ExpTreeNode]? = nil // v91 coach笔记回写经验树
    var coachIngested: [String: CoachIngested]? = nil
    var coachBackup: JSONValue? = nil
    var syncConflicts: [SyncConflict]? = nil
    var revision: Int? = nil; var schemaVersion: Int? = nil
    var unknownFields: [String: JSONValue]? = nil // v90 未知字段透传
    var essayDraftRecs: [String: EssayDraftRec]? = nil // v92 二稿状态机(canonical 键)
    var tombstoneSeq: [String: Double]? = nil // P0 墓碑因果序列 "wrong|qkey"->Lamport seq
    var rejoinSeq: [String: Double]? = nil // P0 删除后重新加入 seq(>墓碑seq 则旧墓碑失效,不被吞)
    var tombstoneClock: Double? = nil // P0 Lamport 时钟(与 revision 取大推进)
    var writerId: String? = nil // P0 设备唯一写入者 id(冲突可见/排查,不含个人信息)
}
// v45 逐题会话缓冲:答题中只写独立文件(不碰@Published,不触发导航弹回),
// 正常离开时 flush;杀进程则下次启动恢复 flush,已 flush 的靠 flushedSessionIds 跳过
struct PendingAnswer: Codable {
    var id: String; var q: QuizQ; var correct: Bool; var secs: Int
    var errTag: String? = nil
    var kind: String // record=直接recordQuizQ / sz=时政错题收集 / custom=自定义onAnswer(仅当场可回放)
    var confidence: String? = nil; var seenAnswer: Bool? = nil // v90/v91 去污染标记
    var fallback: Bool? = nil; var hint: Bool? = nil; var stage: String? = nil
    var picked: Int? = nil
}
struct MockPendingRecord: Codable {
    var id: String; var history: MockHistoryItem; var wrong: [QuizQ]
    var reviewQs: [QuizQ]? = nil        // v90 蒙对/不会猜对排复测(旧文件 nil)
    var wrongErrTags: [String: String]? = nil // qid/key -> ERR_GUESS等
    var diag: MockDiag? = nil
    var events: [AttemptEvent]? = nil
}
struct EssayDraftDisk: Codable { var text: String; var ts: Double }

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

// Supabase：与网页版同一项目同一张表 kaogong_progress（行 id=kaogong-ios-/kaogong-shared-+同步码）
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
    var sessionKind: String? = nil // v45 会话缓冲回放方式,见 PendingAnswer.kind
    var resumeKind: String? = nil  // teach5 暂停续学:dailycheck/variant/lesson
    var resumeRef: String? = nil
    var startIdx: Int = 0
    var startScore: Int = 0
    var hideExplain: Bool = false  // 每日独立验收:无提示,交卷前不看对错/解析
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
    var localEssayDrafts: [String: String] = [:]
    @Published var essayGrades: [String: EssayGrade] = [:]
    @Published var szHistory: [SZHistoryItem] = []
    @Published var szWrong: [String: Int] = [:]
    @Published var errTags: [String: Int] = [:]
    @Published var reviewQueue: [ReviewItem] = []
    @Published var kpStats: [String: KpStat] = [:]
    @Published var essayDue: [EssayDue] = []
    @Published var dailyEssay: [String: DailyEssayState] = [:] // v60 每日范文
    @Published var teach5: Teach5State = Teach5State() // GPT教学五项
    @Published var attemptEvents: [AttemptEvent] = [] // v91 事件账本(上限2000)
    @Published var kpState: [String: KpState] = [:]
    @Published var mockDiag: MockDiag? = nil // v90 模考诊断
    @Published var expTree: [String: ExpTreeNode] = [:]
    @Published var essayDraftRecs: [String: EssayDraftRec] = [:] // v92 二稿状态机
    var coachIngested: [String: CoachIngested] = [:]
    var coachBackup: JSONValue? = nil
    var syncConflicts: [SyncConflict] = []
    var revision: Int = 0; var schemaVersion: Int = kSchemaVersion
    var tombstoneSeq: [String: Double] = [:] // P0 "wrong|qkey"/"fav|qkey"/"review|key" -> 删除 seq
    var rejoinSeq: [String: Double] = [:] // P0 同键 -> 重新加入 seq
    var tombstoneClock: Double = 0 // P0 Lamport 时钟
    var writerId: String = "" // P0 设备唯一写入者 id(load 时生成/恢复)
    @Published var qualityAudit: QualityAudit = .embedded // P0 审核卡动态数字(内嵌兜底起步)
    var unknownFields: [String: JSONValue] = [:] // v90 未知字段透传
    var subcatById: [Int: String] = [:] // 粉笔子类索引内存缓存(qid->大类/小类)
    var reviewDrawing = false
    @Published var syncEnabled: Bool = true
    @Published var syncStatus: String = "未同步"
    @Published var deepseekSaved: Bool = false

    var localEssayDraftUpdated: [String: Double] = [:]
    @Published var doneByMod: [String: Int] = [:]
    @Published var rightByMod: [String: Int] = [:]
    @Published var autoNext: Bool = UserDefaults.standard.object(forKey: "native.autoNext") as? Bool ?? true
    func setAutoNext(_ v: Bool) { autoNext = v; UserDefaults.standard.set(v, forKey: "native.autoNext") }
    func preload(_ files: [String]) { for f in files.prefix(2) { Task { _ = try? await fetchData(f) } } }
    var log: [LogEntry] = []
    var reviewDeleted: [String: Double] = [:]
    var flushedSessionIds: [String] = []
    var saveError: String? = nil // v45 saveAll失败可见提示(「我的」设置区显示;非@Published防答题导航弹回)
    var dirtyGen = 0 // v45 本机变更代次:同步期间又有变更则同步完再跑一轮,防旧覆新/丢脏
    var latestMockProgress: MockProgress? = nil // 磁盘模考进度最新值(非@Published),云合并用它而非可能过期的mockProgress
    var hasLatestMockProgress = false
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
    private var cacheMeta: [String: [Double]]? = nil // P0 file->[fetchedAt秒, 字节数],TTL/完整性校验用
    private var refreshingFiles: Set<String> = [] // P0 后台刷新去重(memCacheLock 保护)
    private var memCacheBytes = 0
    private let memCacheLock = NSLock()  // fetchData 可能并发(模考/时政),缓存读写加锁
    init() { load() }
    func load() {
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        let stateFile = dir.appendingPathComponent("state.json")
        var stateData = try? Data(contentsOf: stateFile)
        if let d = stateData, (try? dec.decode(NativeState.self, from: d)) == nil {
            // v45 state.json 损坏:先备份 .corrupt-<时间戳> 再走旧迁移,绝不让后续 saveAll 直接覆盖掉原件
            let bak = dir.appendingPathComponent("state.json.corrupt-\(Int(Date().timeIntervalSince1970))")
            try? d.write(to: bak, options: .atomic)
            saveError = "本机进度文件损坏，已备份为 \(bak.lastPathComponent)，并按旧数据迁移恢复。"
            stateData = nil
        }
        if let data = stateData,
           let st = try? dec.decode(NativeState.self, from: data) {
            wrong = st.wrong ?? []; doneCount = st.done ?? 0; rightCount = st.right ?? 0
            checkins = st.checkins ?? []; fav = st.fav ?? []; favDeleted = st.favDeleted ?? [:]; wrongDeleted = st.wrongDeleted ?? [:]; lessonProg = st.lessonProg ?? [:]
            mockHistory = st.mockHistory ?? []; mockProgress = st.mockProgress
            localEssayDrafts = st.localEssayDrafts ?? st.essayDrafts ?? [:] // P0 canonical 优先,旧名兼容
            localEssayDraftUpdated = st.localEssayDraftUpdated ?? st.essayDraftUpdated ?? [:]
            essayGrades = st.essayGrades ?? [:]; szHistory = st.szHistory ?? []
            szWrong = st.szWrong ?? [:]; doneByMod = st.doneByMod ?? [:]; rightByMod = st.rightByMod ?? [:]; log = st.log ?? []
            syncEnabled = st.syncEnabled ?? true
            errTags = st.errTags ?? [:]; reviewQueue = st.reviewQueue ?? []
            kpStats = st.kpStats ?? [:]; essayDue = st.essayDue ?? []
            reviewDeleted = st.reviewDeleted ?? [:]; flushedSessionIds = st.flushedSessionIds ?? []
            dailyEssay = st.dailyEssay ?? [:]
            teach5 = st.teach5 ?? Teach5State()
            attemptEvents = st.attemptEvents ?? []; kpState = st.kpState ?? [:]
            mockDiag = st.mockDiag; expTree = st.expTree ?? [:]
            essayDraftRecs = st.essayDraftRecs ?? [:]
            coachIngested = st.coachIngested ?? [:]; coachBackup = st.coachBackup
            syncConflicts = st.syncConflicts ?? []
            revision = st.revision ?? 0
            schemaVersion = max(kSchemaVersion, st.schemaVersion ?? kSchemaVersion) // 单调:只升不降
            tombstoneSeq = st.tombstoneSeq ?? [:]; rejoinSeq = st.rejoinSeq ?? [:]
            tombstoneClock = st.tombstoneClock ?? 0; writerId = st.writerId ?? ""
            migrateLoadedState(from: st.schemaVersion ?? 5)
            unknownFields = st.unknownFields ?? [:]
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
        // 旧版 addDaysString 未补零的日期归一,字符串比较到期才准
        for i in reviewQueue.indices { reviewQueue[i].next = nativeDayString(reviewQueue[i].next) }
        for i in essayDue.indices { essayDue[i].due = nativeDayString(essayDue[i].due) }
        // 磁盘上的模考进度比state.json新(答题中只写磁盘),优先恢复
        if let data = try? Data(contentsOf: dir.appendingPathComponent("mock-progress.json")),
           let mp = try? JSONDecoder().decode(MockProgress.self, from: data) {
            mockProgress = mp; latestMockProgress = mp; hasLatestMockProgress = true
        }
        // v45 申论草稿独立磁盘文件比 state.json 新(打字即写),优先恢复
        if let data = try? Data(contentsOf: dir.appendingPathComponent("essay-drafts.json")),
           let drafts = try? JSONDecoder().decode([String: EssayDraftDisk].self, from: data) {
            for (id, d) in drafts where d.ts > (localEssayDraftUpdated[id] ?? 0) {
                localEssayDrafts[id] = d.text; localEssayDraftUpdated[id] = d.ts
            }
        }
        // v45 杀进程恢复:会话缓冲里未 flush 的逐题答案 + 已交卷未落盘的模考记录
        let pendingAnswers = readSessionAnswers()
        if !pendingAnswers.isEmpty { applyPendingAnswers(pendingAnswers) }
        if let data = try? Data(contentsOf: dir.appendingPathComponent("mock-pending.json")),
           let rec = try? JSONDecoder().decode(MockPendingRecord.self, from: data) {
            applyMockPending(rec)
        }
        _ = coachWriteback() // v91 私教错因/笔记增量回写(去重靠coachIngested)
        if writerId.isEmpty { writerId = "ios-" + String(UUID().uuidString.prefix(8)).lowercased() }
        gcTombstones() // P0 过期墓碑回收(90天+云端已确认)
        loadQualityCache() // P0 治理名单本地缓存(无缓存=内嵌218兜底)
        deepseekSaved = !deepseekKey.isEmpty
        if syncKey.isEmpty { syncStatus = "云同步已内置" }
    }
    // P0 Schema 迁移:from 为落盘时的 schemaVersion;只做增量补齐,绝不丢字段。
    // v5->v6:本机草稿旧名已在 load canonical 优先读取;墓碑 seq 为空时以 revision 为时钟基线
    // (旧墓碑无 seq,合并时走时间辅助比较,新删除/重加入才写 seq,逐步收敛)。
    func migrateLoadedState(from: Int) {
        if from < 6 {
            tombstoneClock = max(tombstoneClock, Double(revision))
        }
        schemaVersion = max(kSchemaVersion, schemaVersion)
    }
    // P0 Lamport seq:与 revision 取大后 +1,保证本机事件因果序不被时钟漂移/回拨影响
    @discardableResult
    func nextTombstoneSeq() -> Double {
        tombstoneClock = max(tombstoneClock, Double(revision)) + 1
        return tombstoneClock
    }
    func markDeleted(kind: String, key: String) {
        let seq = nextTombstoneSeq()
        tombstoneSeq["\(kind)|\(key)"] = seq
        let nowMs = Date().timeIntervalSince1970 * 1000
        switch kind {
        case "wrong": wrongDeleted[key] = nowMs
        case "fav": favDeleted[key] = nowMs
        default: reviewDeleted[key] = nowMs
        }
    }
    func markRejoined(kind: String, key: String) {
        // 删除后重新加入:rejoin seq 必须大于墓碑 seq,云端旧墓碑再合并进来也不吞;
        // 从未删过的不写 seq,防账本无界膨胀。
        let ck = "\(kind)|\(key)"
        let hadTombstone = tombstoneSeq[ck] != nil
            || (kind == "wrong" ? wrongDeleted[key] : kind == "fav" ? favDeleted[key] : reviewDeleted[key]) != nil
        if hadTombstone { rejoinSeq[ck] = nextTombstoneSeq() }
        switch kind {
        case "wrong": wrongDeleted.removeValue(forKey: key)
        case "fav": favDeleted.removeValue(forKey: key)
        default: reviewDeleted.removeValue(forKey: key)
        }
    }
    // 墓碑是否仍生效:seq 为主(有 seq 时时间不否决,防快时钟设备误杀重加入),
    // 无 seq 的旧墓碑退回时间比较(itemMs 为条目更新时刻 ms)。
    func tombstoneActive(kind: String, key: String, deletedMs: Double?, itemMs: Double) -> Bool {
        let ck = "\(kind)|\(key)"
        if let ds = tombstoneSeq[ck] {
            if let rs = rejoinSeq[ck], rs > ds { return false }
            return true
        }
        guard let del = deletedMs else { return false }
        return del >= itemMs
    }
    // P0 墓碑 GC:删除超过 90 天且 seq 已被云端确认(lastSyncRevision>seq)才回收;
    // 未确认/无 seq 的旧墓碑保留(宁可多留,不可复活)。rejoin 与墓碑成对回收。
    func gcTombstones() {
        let acked = Double(UserDefaults.standard.integer(forKey: "native.lastSyncRevision"))
        let cutoff = Date().timeIntervalSince1970 * 1000 - kTombstoneGCDays * 86400 * 1000
        func gc(_ dict: inout [String: Double], kind: String) {
            for (k, delMs) in dict where delMs < cutoff {
                let ck = "\(kind)|\(k)"
                guard let seq = tombstoneSeq[ck], seq < acked else { continue }
                if let rs = rejoinSeq[ck], rs >= acked { continue }
                dict.removeValue(forKey: k)
                tombstoneSeq.removeValue(forKey: ck)
                rejoinSeq.removeValue(forKey: ck)
            }
        }
        gc(&wrongDeleted, kind: "wrong"); gc(&favDeleted, kind: "fav"); gc(&reviewDeleted, kind: "review")
    }
    func saveAll() {
        let st = NativeState(wrong: wrong, done: doneCount, right: rightCount, checkins: checkins,
                             fav: fav, favDeleted: favDeleted, wrongDeleted: wrongDeleted, lessonProg: lessonProg, mockHistory: mockHistory,
                             mockProgress: mockProgress,
                             essayDrafts: localEssayDrafts, essayDraftUpdated: localEssayDraftUpdated, // 过渡镜像(旧版回滚可读)
                             localEssayDrafts: localEssayDrafts,
                             localEssayDraftUpdated: localEssayDraftUpdated, essayGrades: essayGrades,
                             szHistory: szHistory, szWrong: szWrong, doneByMod: doneByMod, rightByMod: rightByMod,
                             log: Array(log.prefix(200)), syncEnabled: syncEnabled,
                             errTags: errTags, reviewQueue: reviewQueue, kpStats: kpStats, essayDue: essayDue,
                             lessonRound: lessonRound, reviewDeleted: reviewDeleted,
                             flushedSessionIds: Array(flushedSessionIds.suffix(500)), dailyEssay: dailyEssay,
                             teach5: teach5,
                             attemptEvents: Array(attemptEvents.suffix(2000)), kpState: kpState,
                             mockDiag: mockDiag, expTree: expTree,
                             coachIngested: coachIngested, coachBackup: coachBackup,
                             syncConflicts: Array(syncConflicts.suffix(20)),
                             revision: revision, schemaVersion: max(kSchemaVersion, schemaVersion),
                             unknownFields: unknownFields, essayDraftRecs: essayDraftRecs,
                             tombstoneSeq: tombstoneSeq, rejoinSeq: rejoinSeq,
                             tombstoneClock: tombstoneClock, writerId: writerId)
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        do {
            let data = try enc.encode(st)
            try data.write(to: dir.appendingPathComponent("state.json"), options: .atomic)
            if saveError != nil { saveError = nil }
            if syncStatus.hasPrefix("⚠️ 本机保存失败") { syncStatus = "未同步" }
        } catch {
            // v45 不再静默:「我的」设置区常显 saveError,并借已有 syncStatus 文案即时可见
            saveError = "本机保存失败（\(error.localizedDescription)），进度可能未落盘，请检查存储空间后重开 App。"
            syncStatus = "⚠️ 本机保存失败，详见「我的」设置区"
        }
        if !applyingCloud { dirtyGen += 1 } // markDirty:所有经 saveAll 的变更路径统一记脏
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
    func accText(done: Int, right: Int) -> String { done > 0 ? " · 已做正确率 \(min(100, max(0, right * 100 / done)))%" : " · 已做正确率 —" }
    func scheduleSync() {
        guard syncEnabled, !syncKey.isEmpty, !applyingCloud else { return }
        syncTask?.cancel()
        syncTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if Task.isCancelled { return }
            if let strongSelf = self { await strongSelf.syncNow() }
        }
    }

    // MARK: v45 逐题会话缓冲(独立文件,与UI/@Published解耦)
    var sessionFile: URL { dir.appendingPathComponent("session-pending.json") }
    func readSessionAnswers() -> [PendingAnswer] {
        guard let data = try? Data(contentsOf: sessionFile),
              let v = try? JSONDecoder().decode([PendingAnswer].self, from: data) else { return [] }
        return v
    }
    func writeSessionAnswers(_ v: [PendingAnswer]) {
        if v.isEmpty { try? FileManager.default.removeItem(at: sessionFile); return }
        if let data = try? JSONEncoder().encode(v) { try? data.write(to: sessionFile, options: .atomic) }
    }
    @discardableResult
    func appendSessionAnswer(q: QuizQ, correct: Bool, secs: Int, kind: String,
                             confidence: String? = nil, seenAnswer: Bool? = nil,
                             fallback: Bool? = nil, hint: Bool? = nil,
                             stage: String? = nil, picked: Int? = nil) -> String {
        let item = PendingAnswer(id: UUID().uuidString, q: q, correct: correct, secs: secs, kind: kind,
                                 confidence: confidence, seenAnswer: seenAnswer,
                                 fallback: fallback, hint: hint, stage: stage, picked: picked)
        var v = readSessionAnswers(); v.append(item); writeSessionAnswers(v)
        dirtyGen += 1 // 只记脏不触发同步:答题中同步会发布 syncStatus,有导航弹回风险
        return item.id
    }
    func updateSessionSeen(id: String) { // v90 答后打开解析:标记看过答案(不改答前事件口径)
        var v = readSessionAnswers()
        if let i = v.firstIndex(where: { $0.id == id }) { v[i].seenAnswer = true; writeSessionAnswers(v) }
    }
    func updateSessionErr(id: String, code: String) {
        var v = readSessionAnswers()
        if let i = v.firstIndex(where: { $0.id == id }) { v[i].errTag = code; writeSessionAnswers(v) }
    }
    // flush:先把 id 记入 flushedSessionIds 再 record,record 的 saveAll 把"计分+已flush"原子落盘;
    // 杀在 saveAll 前则启动重放一次,杀在之后则靠 id 跳过,不重复计分
    func applyPendingAnswers(_ items: [PendingAnswer], custom: ((PendingAnswer) -> Void)? = nil) {
        for item in items where !flushedSessionIds.contains(item.id) {
            flushedSessionIds.append(item.id)
            if flushedSessionIds.count > 500 { flushedSessionIds = Array(flushedSessionIds.suffix(500)) }
            if item.kind == "record" {
                recordQuizQ(item.q, correct: item.correct, secs: item.secs, errTag: item.errTag,
                            confidence: item.confidence, seenAfter: item.seenAnswer ?? false,
                            fallback: item.fallback, hint: item.hint ?? false,
                            stage: item.stage ?? "quiz", picked: item.picked)
            } else if let custom = custom {
                custom(item); saveAll() // 自定义 onAnswer 当场回放,并落盘 flushed 标记
            } else if item.kind == "sz" {
                if !item.correct, let qid = item.q.qid { szWrong[String(qid), default: 0] += 1 }
                saveAll()
            } else {
                saveAll() // custom 闭包杀进程后无法回放:只清标记,不臆造计分
            }
        }
        let done = Set(items.map { $0.id })
        writeSessionAnswers(readSessionAnswers().filter { !done.contains($0.id) })
    }
    func writeMockPending(_ rec: MockPendingRecord) {
        if let data = try? JSONEncoder().encode(rec) {
            try? data.write(to: dir.appendingPathComponent("mock-pending.json"), options: .atomic)
        }
        dirtyGen += 1
    }
    func applyMockPending(_ rec: MockPendingRecord) {
        if !flushedSessionIds.contains(rec.id) {
            flushedSessionIds.append(rec.id)
            // v90 未答不入错题(pendingWrong已排除未答/隔离);蒙错自动ERR_GUESS;蒙对/不会猜对排复测
            for q in rec.wrong {
                addWrong(q)
                let code = rec.wrongErrTags?[String(q.qid ?? q.key)] ?? rec.wrongErrTags?[String(q.key)]
                if let code = code, let wi = wrong.firstIndex(where: { $0.qid == q.key }) {
                    if wrong[wi].errTag != code { errTags[code, default: 0] += 1 }
                    wrong[wi].errTag = code
                }
                if let wi = wrong.firstIndex(where: { $0.qid == q.key }) {
                    wrong[wi].seenAnswer = true; wrong[wi].subcat = q.subcat ?? wrong[wi].subcat
                }
                scheduleReview(q, errTag: code)
            }
            for q in rec.reviewQs ?? [] { scheduleReview(q, errTag: "ERR_GUESS") }
            if let d = rec.diag { mockDiag = d }
            for e in rec.events ?? [] where !attemptEvents.contains(where: { $0.id == e.id }) {
                attemptEvents.append(e); updateKpState(event: e)
            }
            if attemptEvents.count > 2000 { attemptEvents = Array(attemptEvents.suffix(2000)) }
            recordMock(rec.history) // saveAll 原子落盘:成绩+错题+flushed标记
        }
        saveMockProgressDisk(nil)
        try? FileManager.default.removeItem(at: dir.appendingPathComponent("mock-pending.json"))
    }
    func writeEssayDraftDisk(id: String, text: String) {
        // 打字即写独立文件(非@Published):杀进程最多丢当前按键,不等0.8秒防抖的 saveAll
        var drafts: [String: EssayDraftDisk] = [:]
        if let data = try? Data(contentsOf: dir.appendingPathComponent("essay-drafts.json")),
           let v = try? JSONDecoder().decode([String: EssayDraftDisk].self, from: data) { drafts = v }
        drafts[id] = EssayDraftDisk(text: text, ts: Date().timeIntervalSince1970)
        if let data = try? JSONEncoder().encode(drafts) {
            try? data.write(to: dir.appendingPathComponent("essay-drafts.json"), options: .atomic)
        }
        dirtyGen += 1
    }

    // MARK: 答题记录
    func record(module: String, q: Question, correct: Bool, secs: Int? = nil) {
        recordQuizQ(QuizQ(question: q, module: module), correct: correct, secs: secs)
    }
    // v91 事件账本+去污染:蒙对/不会/看过答案/提示/回退/超时/隔离不计mastery
    func confCode(_ c: String?) -> String? {
        switch c {
        case "确定", "sure": return "sure"
        case "不确定", "unsure": return "unsure"
        case "蒙的", "guess": return "guess"
        case "不会", "unknown": return "unknown"
        default: return c
        }
    }
    func updateKpState(event e: AttemptEvent) {
        let kp = e.kpId ?? "kp-general"
        var ks = kpState[kp] ?? KpState(kpId: kp)
        if e.unseen && !e.gated { ks.indAttempts += 1; if e.mastery { ks.indCorrect += 1 } }
        ks.streak = e.mastery ? ks.streak + 1 : 0
        ks.lastStudy = todayString(); ks.updatedAt = Date().timeIntervalSince1970 * 1000
        ks.mastery = ks.indAttempts > 0 ? ks.indCorrect * 100 / ks.indAttempts : 0
        if let code = e.errTag { ks.errDist[code, default: 0] += 1 }
        kpState[kp] = ks
    }
    @discardableResult
    func appendAttemptEvent(q: QuizQ, correct: Bool, secs: Int?, errTag: String?,
                            confidence: String?, seenAnswer: Bool, fallback: Bool,
                            hint: Bool, stage: String, picked: Int?) -> AttemptEvent {
        let gated = isIsolatedQ(q.qid ?? q.key)
        let timeout = correct && secs != nil && secs! > timeLimitSecs(q.module)
        let conf = confCode(confidence)
        let qid = q.qid ?? q.key
        let unseen = !attemptEvents.contains { $0.qid == qid }
            && !wrong.contains { $0.qid == q.key }
            && !reviewQueue.contains { $0.qid == q.key }
        let eligible = correct && conf != "guess" && conf != "unknown"
            && !seenAnswer && !hint && !fallback && !timeout && !gated
        let kp = q.kpId ?? q.subcat.map { kpForSubcat($0) } ?? kpIdForModule(q.module)
        let e = AttemptEvent(id: "ev" + String(Int(Date().timeIntervalSince1970 * 1000), radix: 36)
                                + String(UUID().uuidString.prefix(6)).lowercased(),
                             ts: Date().timeIntervalSince1970 * 1000, day: todayString(),
                             qid: qid, kpId: kp, stage: stage, picked: picked,
                             correct: correct, confidence: conf, hint: hint,
                             seenAnswer: seenAnswer, unseen: unseen, fallback: fallback,
                             timeout: timeout, gated: gated, mastery: eligible,
                             secs: secs, errTag: errTag, legacy: false)
        attemptEvents.append(e)
        if attemptEvents.count > 2000 { attemptEvents = Array(attemptEvents.suffix(2000)) }
        updateKpState(event: e)
        return e
    }
    func lessonForSubcat(_ subcat: String) -> Lesson? {
        kLessons.first { lessonPracticeTargetFor($0.id)?.0 == subcat }
    }
    func kpForSubcat(_ subcat: String) -> String {
        if let l = lessonForSubcat(subcat) { return kpIdForLesson(l.id) }
        return "kp-sub-" + subcat
    }
    func recordQuizQ(_ q: QuizQ, correct: Bool, countStats: Bool = true, secs: Int? = nil, errTag: String? = nil,
                     confidence: String? = nil, seenAnswer: Bool? = nil, seenAfter: Bool = false,
                     fallback: Bool? = nil, hint: Bool = false, stage: String = "quiz", picked: Int? = nil) {
        let gated = isIsolatedQ(q.qid ?? q.key)
        let seenPre = seenAnswer ?? q.seenAnswer ?? false
        let fb = fallback ?? q.fallback ?? false
        let conf = confCode(confidence)
        let guessy = conf == "guess" || conf == "unknown"
        _ = appendAttemptEvent(q: q, correct: correct, secs: secs, errTag: errTag,
                               confidence: conf, seenAnswer: seenPre, fallback: fb,
                               hint: hint, stage: stage, picked: picked)
        if gated { saveAll(); return } // v91 隔离题只记账本,不计统计/错题/复测/掌握
        if countStats {
            doneCount += 1
            doneByMod[q.module, default: 0] += 1
            if correct { rightCount += 1; rightByMod[q.module, default: 0] += 1 }
            let kp = q.kpId ?? q.subcat.map { kpForSubcat($0) } ?? kpIdForModule(q.module)
            var st = kpStats[kp] ?? KpStat(title: q.module)
            st.attempts += 1; if correct { st.correct += 1 }; st.lastDay = todayString()
            kpStats[kp] = st
        }
        let key = qKeyString(q.stem, q.options, q.answer)
        let fake = secs != nil && secs! > timeLimitSecs(q.module)
        // v90 复测:未见新题推进原档;回退原题/蒙对/不会/看过答案/提示/超时答对不推进,顺延明天
        if let rkey = q.reviewKey, let ri = reviewQueue.firstIndex(where: { $0.key == rkey }) {
            if !correct {
                addWrong(q)
                if let wi = wrong.firstIndex(where: { $0.qid == q.key }) {
                    wrong[wi].seenAnswer = seenPre || seenAfter; wrong[wi].subcat = q.subcat ?? wrong[wi].subcat
                    if let code = errTag ?? (conf == "guess" ? "ERR_GUESS" : nil) {
                        if wrong[wi].errTag != code { errTags[code, default: 0] += 1 }
                        wrong[wi].errTag = code
                    }
                }
                reviewQueue[ri].step = 0; reviewQueue[ri].next = addDaysString(1)
            } else if fb || guessy || seenPre || hint || fake {
                reviewQueue[ri].next = addDaysString(1) // 不算独立掌握,不推进
            } else {
                let ns = reviewQueue[ri].step + 1
                if ns >= 3 {
                    reviewQueue.remove(at: ri)
                    markDeleted(kind: "review", key: rkey)
                    saveAll(); return
                }
                reviewQueue[ri].step = ns
                reviewQueue[ri].next = addDaysString(ns == 1 ? 3 : 7)
            }
            if reviewQueue.indices.contains(ri) {
                reviewQueue[ri].updatedAt = Date().timeIntervalSince1970 * 1000
                var fs = reviewQueue[ri].fsrs ?? FsrsShadow()
                fs.reps += 1; if !correct { fs.lapses += 1 }
                fs.last = todayString(); fs.due = reviewQueue[ri].next; fs.state = "shadow"
                reviewQueue[ri].fsrs = fs
                if seenPre || seenAfter { reviewQueue[ri].seenAnswer = true }
            }
            saveAll(); return
        }
        if !correct {
            addWrong(q)
            if let wi = wrong.firstIndex(where: { $0.qid == q.key }) {
                wrong[wi].seenAnswer = seenPre || seenAfter
                wrong[wi].subcat = q.subcat ?? wrong[wi].subcat
            }
            let code = errTag ?? (conf == "guess" ? "ERR_GUESS" : nil) // v90 蒙错自动ERR_GUESS
            if let code = code {
                if let wi = wrong.firstIndex(where: { $0.qid == q.key }) {
                    if let prev = wrong[wi].errTag, prev != code, let n = errTags[prev] { errTags[prev] = max(0, n - 1) }
                    if wrong[wi].errTag != code { errTags[code, default: 0] += 1 }
                    wrong[wi].errTag = code
                }
            }
            if let ri = reviewQueue.firstIndex(where: { $0.key == key }) {
                reviewQueue[ri].step = 0; reviewQueue[ri].next = addDaysString(1)
                if let c2 = code ?? wrong.first(where: { $0.qid == q.key })?.errTag { reviewQueue[ri].errTag = c2 }
                reviewQueue[ri].kpId = q.kpId ?? reviewQueue[ri].kpId ?? kpIdForModule(q.module)
                if let e = wrong.first(where: { $0.qid == q.key })?.exp, !e.isEmpty { reviewQueue[ri].exp = e }
                reviewQueue[ri].seenAnswer = seenPre || seenAfter
                reviewQueue[ri].subcat = q.subcat ?? reviewQueue[ri].subcat
                var fs = reviewQueue[ri].fsrs ?? FsrsShadow()
                fs.reps += 1; fs.lapses += 1; fs.last = todayString(); fs.due = reviewQueue[ri].next; fs.state = "shadow"
                reviewQueue[ri].fsrs = fs
                reviewQueue[ri].updatedAt = Date().timeIntervalSince1970 * 1000
            } else {
                scheduleReview(q, errTag: code)
            }
        } else {
            let prevErr = wrong.first { $0.qid == q.key }?.errTag
            let prevExp = wrong.first { $0.qid == q.key }?.exp
            let wasWrong = wrong.contains { $0.qid == q.key }
            if wasWrong { wrong.removeAll { $0.qid == q.key } }
            if let ri = reviewQueue.firstIndex(where: { $0.key == key }) {
                if let e = prevExp, !e.isEmpty { reviewQueue[ri].exp = e }
                if fake || guessy || seenPre || hint || fb {
                    reviewQueue[ri].step = fake ? 0 : reviewQueue[ri].step
                    reviewQueue[ri].next = addDaysString(1)
                    reviewQueue[ri].updatedAt = Date().timeIntervalSince1970 * 1000
                } else {
                    let ns = reviewQueue[ri].step + 1
                    if ns >= 3 {
                        reviewQueue.remove(at: ri)
                        markDeleted(kind: "review", key: key)
                    } else {
                        reviewQueue[ri].step = ns; reviewQueue[ri].next = addDaysString(ns == 1 ? 3 : 7)
                        reviewQueue[ri].updatedAt = Date().timeIntervalSince1970 * 1000
                    }
                }
                if reviewQueue.indices.contains(ri) {
                    var fs = reviewQueue[ri].fsrs ?? FsrsShadow()
                    fs.reps += 1; fs.last = todayString(); fs.due = reviewQueue[ri].next; fs.state = "shadow"
                    reviewQueue[ri].fsrs = fs
                }
            } else if wasWrong || fake || guessy { // v90 蒙对/不会猜对排复测
                scheduleReview(q, errTag: guessy ? "ERR_GUESS" : prevErr, exp: prevExp)
            }
        }
        saveAll()
    }
    func scheduleReview(_ q: QuizQ, errTag: String? = nil, exp: String? = nil) {
        let key = q.reviewKey ?? qKeyString(q.stem, q.options, q.answer)
        markRejoined(kind: "review", key: key)
        if let ri = reviewQueue.firstIndex(where: { $0.key == key }) {
            if let code = errTag { reviewQueue[ri].errTag = code }
            if let kp = q.kpId { reviewQueue[ri].kpId = kp }
            if let e = exp ?? wrong.first(where: { $0.qid == q.key })?.exp, !e.isEmpty { reviewQueue[ri].exp = e }
            if q.seenAnswer == true { reviewQueue[ri].seenAnswer = true }
            if let sc = q.subcat { reviewQueue[ri].subcat = sc }
            return
        }
        reviewQueue.append(ReviewItem(key: key, qid: q.key, module: q.module, stem: q.stem,
            options: q.options, answer: q.answer, explain: q.explain, material: q.material,
            step: 0, next: addDaysString(1),
            errTag: errTag ?? wrong.first { $0.qid == q.key }?.errTag,
            kpId: q.kpId ?? wrong.first { $0.qid == q.key }?.kpId ?? kpIdForModule(q.module),
            exp: exp ?? wrong.first { $0.qid == q.key }?.exp,
            updatedAt: Date().timeIntervalSince1970 * 1000,
            seenAnswer: q.seenAnswer, subcat: q.subcat,
            fsrs: FsrsShadow(s: 1, d: 5, last: todayString(), due: addDaysString(1),
                             reps: 0, lapses: 0, state: "shadow")))
    }
    func markSeenAnswer(qid: Int) { // v90 看过解析标记(错题/复测)
        var changed = false
        if let i = wrong.firstIndex(where: { $0.qid == qid }), wrong[i].seenAnswer != true {
            wrong[i].seenAnswer = true; changed = true
        }
        if let i = reviewQueue.firstIndex(where: { $0.qid == qid }), reviewQueue[i].seenAnswer != true {
            reviewQueue[i].seenAnswer = true; changed = true
        }
        if changed { saveAll() }
    }
    // v90 子类索引 + 复测优先同子类未见新题(排除已做/错题/复测/诊断见过),池不足回退原题标注
    func loadSubcatMap() async -> [Int: String] {
        if !subcatById.isEmpty { return subcatById }
        guard let data = try? await fetchData("fenbi-categories.json"),
              let fenbi = try? JSONDecoder().decode(FenbiIndex.self, from: data) else { return [:] }
        var map: [Int: String] = [:]
        for (key, chunks) in fenbi.index {
            for (_, ids) in chunks { for id in ids { map[id] = key } }
        }
        subcatById = map
        return map
    }
    func drawReviewQuestions() async -> [QuizQ] {
        let due = reviewDue
        func fallbackQ(_ r: ReviewItem) -> QuizQ {
            var q = QuizQ(key: r.qid, stem: r.stem, options: r.options, answer: r.answer,
                          explain: r.explain, material: r.material, module: r.module, qid: r.qid)
            q.kpId = r.kpId; q.seenAnswer = r.seenAnswer; q.subcat = r.subcat
            q.fallback = true; q.reviewKey = r.key
            return q
        }
        if reviewDrawing { return due.map(fallbackQ) }
        reviewDrawing = true
        defer { reviewDrawing = false }
        var seen = Set<Int>()
        for e in attemptEvents { if let id = e.qid { seen.insert(id) } }
        for w in wrong { seen.insert(w.qid) }
        for r in reviewQueue { seen.insert(r.qid) }
        for it in mockDiag?.items ?? [] { if let id = it.qid { seen.insert(id) } }
        let map = await loadSubcatMap()
        var fenbi: FenbiIndex? = nil
        if let data = try? await fetchData("fenbi-categories.json") {
            fenbi = try? JSONDecoder().decode(FenbiIndex.self, from: data)
        }
        var out: [QuizQ] = []; var log: [String] = []
        for r in due {
            let subcat = r.subcat ?? map[r.qid]
            var placed: QuizQ? = nil
            if let subcat = subcat, !subcat.contains("其他"),
               let chunks = fenbi?.index[subcat] {
                var pairs: [(String, Int)] = []
                for (file, ids) in chunks {
                    for id in ids where !seen.contains(id) && !isIsolatedQ(id) { pairs.append((file, id)) }
                }
                for (file, cid) in pairs.shuffled().prefix(5) {
                    guard let d = try? await fetchData(file),
                          let all = try? JSONDecoder().decode([Question].self, from: d),
                          let cand = all.first(where: { $0.id == cid }),
                          cand.o.count >= 2, cand.a >= 0, cand.a < cand.o.count, !cand.s.isEmpty
                    else { continue }
                    var q = QuizQ(question: cand, module: r.module)
                    q.kpId = r.kpId ?? kpForSubcat(subcat); q.subcat = subcat
                    q.reviewKey = r.key; q.fallback = false; q.seenAnswer = false
                    placed = q; seen.insert(cid); break
                }
                log.append(r.key + ":" + (placed == nil ? "fallback-pool-empty" : "unseen"))
            } else {
                log.append(r.key + ":fallback-no-subcat")
            }
            out.append(placed ?? fallbackQ(r))
        }
        if mockDiag == nil { mockDiag = MockDiag(day: todayString()) }
        mockDiag?.reviewLog = log; mockDiag?.reviewDay = todayString()
        saveAll()
        return out
    }
    // v91 coach回写:错因->ERR_*,笔记->经验树,coachIngested增量去重
    func coachErrCode(_ cause: String) -> String? {
        let map = ["概念不清": "ERR_CONCEPT", "审题漏条件": "ERR_READ", "步骤漏一步": "ERR_STEP",
                   "计算错": "ERR_CALC", "选项陷阱": "ERR_TRAP", "时间不够": "ERR_TIME",
                   "蒙的/没思路": "ERR_GUESS",
                   "申论-找不到": "ERR_READ", "申论-找错了": "ERR_READ", "申论-不会概括": "ERR_CONCEPT",
                   "申论-漏点": "ERR_READ", "申论-重复": "ERR_STEP", "申论-答非所问": "ERR_READ"]
        if cause.hasPrefix("ERR_") { return cause }
        return map[cause]
    }
    func ingestCoachCausesNotes(lessonId: String, causes: [(String, String)], notes: [(String, String, String)]) -> Bool {
        var ing = coachIngested[lessonId] ?? CoachIngested()
        var changed = false
        if ing.causes < causes.count {
            for i in ing.causes..<causes.count {
                if let code = coachErrCode(causes[i].0) { errTags[code, default: 0] += 1; changed = true }
            }
            ing.causes = causes.count
        }
        if ing.notes < notes.count {
            let kp = kpIdForLesson(lessonId)
            var node = expTree[kp] ?? ExpTreeNode(title: lessonId, items: [])
            for i in ing.notes..<notes.count {
                let text = String(notes[i].0.prefix(80))
                if !text.isEmpty {
                    node.items.insert(ExpTreeItem(text: text, errTag: coachErrCode(notes[i].1),
                                                  qkey: "coach:" + lessonId, count: 1,
                                                  day: notes[i].2.isEmpty ? todayString() : notes[i].2), at: 0)
                    changed = true
                }
            }
            node.items = Array(node.items.prefix(5))
            expTree[kp] = node
            ing.notes = notes.count
        }
        coachIngested[lessonId] = ing
        return changed
    }
    @discardableResult
    func coachWriteback() -> Bool {
        guard let sess = CoachStore.load() else { return false }
        let causes = (sess.causes ?? []).map { ($0.cause, $0.day ?? "") }
        let notes = (sess.notes ?? []).map { ($0.note, $0.cause ?? "", $0.day ?? "") }
        return ingestCoachCausesNotes(lessonId: sess.lessonId, causes: causes, notes: notes)
    }
    func coachBackupCapture() -> JSONValue? {
        guard let sess = CoachStore.load() else { return coachBackup }
        let causes: [JSONValue] = (sess.causes ?? []).map {
            .object(["cause": .string($0.cause), "day": .string($0.day ?? todayString())])
        }
        let notes: [JSONValue] = (sess.notes ?? []).map {
            .object(["note": .string($0.note), "cause": .string($0.cause ?? ""),
                     "day": .string($0.day ?? todayString())])
        }
        let lesson: JSONValue = .object([
            "causes": .array(causes), "notes": .array(notes),
            "step": .number(Double(sess.step)), "done": .bool(sess.finished),
        ])
        let data: JSONValue = .object([
            "lessons": .object([sess.lessonId: lesson]),
            "retests": .object(CoachStore.retests().mapValues { .string($0) }),
            "session": JSONValue.from(sess),
        ])
        var h: Int32 = 5381
        if let d = try? JSONEncoder().encode(data) {
            for b in d { h = (h << 5) &+ h &+ Int32(b) }
        }
        let hash = "h" + String(UInt32(bitPattern: h), radix: 36)
        if coachBackup?.obj["hash"]?.str == hash { return coachBackup }
        return .object(["ts": .number(Date().timeIntervalSince1970 * 1000),
                        "hash": .string(hash), "data": data])
    }
    func clearBankCache() -> Int { // v91 题库缓存刷新入口
        memCacheLock.lock(); memCache = [:]; memCacheBytes = 0; cacheMeta = [:]; memCacheLock.unlock()
        subcatById = [:]
        QualityGate.shared.install(gated: kGatedQ, audit: .embedded) // P0 清缓存回内嵌兜底,刷新时再拉
        qualityAudit = .embedded
        UserDefaults.standard.removeObject(forKey: "native.qualityFetchedAt")
        UserDefaults.standard.removeObject(forKey: "native.bankManifestStamp")
        let files = (try? FileManager.default.contentsOfDirectory(at: cacheDir,
                        includingPropertiesForKeys: nil)) ?? []
        var n = 0
        for f in files { if (try? FileManager.default.removeItem(at: f)) != nil { n += 1 } }
        return n
    }
    func setWrongExp(qid: Int, text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let i = wrong.firstIndex(where: { $0.qid == qid }) { wrong[i].exp = t }
        if let ri = reviewQueue.firstIndex(where: { $0.qid == qid }) { reviewQueue[ri].exp = t }
        saveAll()
    }
    var reviewDue: [ReviewItem] { reviewQueue.filter { nativeDayString($0.next) <= todayString() } }
    func tagErr(qid: Int, code: String) {
        if let i = wrong.firstIndex(where: { $0.qid == qid }) {
            if let prev = wrong[i].errTag, prev != code, let n = errTags[prev] { errTags[prev] = max(0, n - 1) }
            if wrong[i].errTag != code { errTags[code, default: 0] += 1 }
            wrong[i].errTag = code
        } else {
            errTags[code, default: 0] += 1
        }
        // v45 错因回流复测队列(此前只改错题本,复测项 errTag 停留在入队时)
        if let ri = reviewQueue.firstIndex(where: { $0.qid == qid }) {
            reviewQueue[ri].errTag = code
            reviewQueue[ri].updatedAt = Date().timeIntervalSince1970 * 1000
        }
        saveAll()
    }
    var topErr: (String, Int)? { errTags.max { $0.value < $1.value }.map { ($0.key, $0.value) } }
    func addWrong(_ q: QuizQ) {
        let key = qKeyString(q.stem, q.options, q.answer)
        markRejoined(kind: "wrong", key: key)
        if let i = wrong.firstIndex(where: { $0.qid == q.key }) {
            wrong[i].wrongCount += 1; wrong[i].lastWrong = Date()
            if let kp = q.kpId { wrong[i].kpId = kp }
            if (wrong[i].exp ?? "").isEmpty, let e = reviewQueue.first(where: { $0.key == key })?.exp { wrong[i].exp = e }
        } else {
            // v45 改对移出后又错:一句话经验/错因从复测队列带回来,不清零
            let ri = reviewQueue.first { $0.key == key }
            wrong.insert(WrongItem(qid: q.key, module: q.module, stem: q.stem, options: q.options,
                                   answer: q.answer, explain: q.explain, material: q.material,
                                   wrongCount: 1, lastWrong: Date(), errTag: ri?.errTag,
                                   kpId: q.kpId ?? ri?.kpId ?? kpIdForModule(q.module),
                                   exp: ri?.exp), at: 0)
        }
    }
    func removeWrong(_ item: WrongItem) {
        markDeleted(kind: "wrong", key: qKeyString(item.stem, item.options, item.answer))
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
            markDeleted(kind: "fav", key: k)
            fav.removeAll { $0.key == q.key }; saveAll(); return false
        }
        markRejoined(kind: "fav", key: k)
        fav.insert(FavItem(key: q.key, stem: q.stem, options: q.options, answer: q.answer,
                           explain: q.explain, material: q.material, module: q.module, qid: q.qid,
                           note: "", day: todayString(), updatedAt: Date().timeIntervalSince1970 * 1000), at: 0)
        saveAll(); return true
    }
    func setNote(_ q: QuizQ, note: String) {
        markRejoined(kind: "fav", key: qKeyString(q.stem, q.options, q.answer))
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
        markDeleted(kind: "fav", key: qKeyString(item.stem, item.options, item.answer))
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
    // 私教结课记录:5计分题>=4过关,更新轮次过关状态;与随堂测10题不同量尺,
    // 已有随堂测成绩时不覆盖best/last/total(防出现最高8/5),只更新过关/次数
    func recordCoachLesson(id: String, title: String, score: Int, total: Int, passLine: Int, passed: Bool? = nil) {
        let old = lessonProg[id]
        let wasRoundPassed = isRoundPassed(id)
        let nowPass = passed ?? (score >= passLine) // v91 finalPass统一判定
        let basePass = old?.passCount ?? ((old?.passed == true) ? 1 : 0)
        var best = max(old?.best ?? 0, score); var last = score; var tot = total
        if let o = old, o.total != total { best = o.best; last = o.last; tot = o.total }
        lessonProg[id] = LessonResult(best: best, last: last, total: tot,
                                      passed: (old?.passed ?? false) || nowPass,
                                      attempts: (old?.attempts ?? 0) + 1, lastDay: todayString(),
                                      round: nowPass ? lessonRound : old?.round,
                                      roundPassed: wasRoundPassed || nowPass,
                                      passCount: basePass + ((nowPass && !wasRoundPassed) ? 1 : 0))
        log.insert(LogEntry(name: title + " · 私教", score: score, total: total, day: webDayString(todayString())), at: 0)
        saveAll()
    }
    // MARK: GPT教学五项(teach5):苏格拉底/变式/每日验收/申论追问/L0-L4/暂停续学
    func touchTeach5() { teach5.updatedAt = Date().timeIntervalSince1970 * 1000 }
    func setSocratic(lessonId: String, step: Int, hint: Int, done: Bool, answer: String) {
        var m = teach5.socratic ?? [:]
        m[lessonId] = Teach5Socratic(step: step, hint: hint, done: done, answer: answer,
                                     updatedAt: Date().timeIntervalSince1970 * 1000)
        teach5.socratic = m; touchTeach5(); saveAll()
    }
    func recordVariant(qid: Int, score: Int, total: Int) {
        var m = teach5.variant ?? [:]
        m[String(qid)] = "\(todayString()) · \(score)/\(total)"
        teach5.variant = m
        if teach5.resume?.kind == "variant" { teach5.resume = nil }
        touchTeach5(); saveAll()
    }
    func recordDailyCheck(score: Int, total: Int) {
        teach5.daily = Teach5Daily(day: todayString(), score: score, total: total, done: true,
                                   updatedAt: Date().timeIntervalSince1970 * 1000)
        if teach5.resume?.kind == "dailycheck" { teach5.resume = nil }
        touchTeach5(); saveAll()
    }
    var dailyCheckDoneToday: Bool { teach5.daily?.day == todayString() && teach5.daily?.done == true }
    func saveTeach5Resume(kind: String, ref: String, title: String, questions: [QuizQ], idx: Int, score: Int) {
        teach5.resume = Teach5Resume(kind: kind, ref: ref, title: title, questions: questions,
                                     idx: idx, score: score, day: todayString(),
                                     updatedAt: Date().timeIntervalSince1970 * 1000)
        touchTeach5(); saveAll()
    }
    func clearTeach5Resume(kind: String) {
        guard teach5.resume?.kind == kind else { return }
        teach5.resume = nil; touchTeach5(); saveAll()
    }
    func setEssayFollow(id: String, round: Int, question: String, answer: String, done: Bool) {
        var m = teach5.essay ?? [:]
        m[id] = Teach5Essay(round: min(max(round, 0), 2), question: question, answer: answer,
                            done: done, updatedAt: Date().timeIntervalSince1970 * 1000)
        teach5.essay = m; touchTeach5(); saveAll()
    }
    func resetEssayFollow(id: String) {
        var m = teach5.essay ?? [:]; m.removeValue(forKey: id)
        teach5.essay = m; touchTeach5(); saveAll()
    }
    // D1 审题四步勾选(写作页同屏条):只存勾选状态,不判对错、不影响批改/过关
    func toggleShentiCheck(id: String, idx: Int) {
        guard idx >= 0 && idx < 4 else { return }
        var m = teach5.shentiChecks ?? [:]
        var arr = m[id] ?? []
        while arr.count <= idx { arr.append(false) }
        arr[idx] = !arr[idx]
        m[id] = arr; teach5.shentiChecks = m; touchTeach5(); saveAll()
    }
    // 经验树掌握度 L0未学 L1学过 L2过关 L3变式稳 L4掌握(由过关轮数+知识点正确率+错题/复测清零推导,不另存)
    func masteryLevel(lesson l: Lesson) -> Int {
        let kp = kpIdForLesson(l.id)
        let st = kpStats[kp]; let att = st?.attempts ?? 0
        let acc = att > 0 ? (st!.correct * 100 / att) : 0
        let rounds = passRounds(l.id)
        let tried = (lessonProg[l.id]?.attempts ?? 0) > 0 || att > 0 || teach5.socratic?[l.id]?.done == true
        if !tried { return 0 }
        let clear = !wrong.contains { $0.kpId == kp } && !reviewQueue.contains { $0.kpId == kp }
        if rounds >= 2 && att >= 10 && acc >= 85 && clear { return 4 }
        if rounds >= 2 || (rounds >= 1 && att >= 10 && acc >= 75) { return 3 }
        if rounds >= 1 || (att >= 5 && acc >= 70) { return 2 }
        return 1
    }
    func masteryLevelKp(_ kp: String) -> Int {
        if let l = kLessons.first(where: { kpIdForLesson($0.id) == kp }) { return masteryLevel(lesson: l) }
        guard let st = kpStats[kp], st.attempts > 0 else { return 0 }
        let acc = st.correct * 100 / st.attempts
        if st.attempts >= 10 && acc >= 85 && !wrong.contains(where: { $0.kpId == kp }) { return 4 }
        if st.attempts >= 10 && acc >= 75 { return 3 }
        if st.attempts >= 5 && acc >= 70 { return 2 }
        return 1
    }
    func masteryName(_ lv: Int) -> String {
        ["L0 未学", "L1 学过", "L2 过关", "L3 变式稳", "L4 掌握"][min(max(lv, 0), 4)]
    }
    func masteryCounts() -> [Int] {
        var c = [0, 0, 0, 0, 0]
        for l in kLessons { c[masteryLevel(lesson: l)] += 1 }
        return c
    }
    // 每日独立验收抽题:粉笔索引随机混合5题(与当日课程/错题无关,无提示独立作答)
    func drawDailyCheckQuestions() async throws -> [QuizQ] {
        let data = try await fetchData("fenbi-categories.json")
        let fenbi = try JSONDecoder().decode(FenbiIndex.self, from: data)
        var entries: [(String, String, Set<Int>)] = [] // catKey, chunk, ids
        for (key, chunks) in fenbi.index {
            for (chunk, ids) in chunks { entries.append((key, chunk, Set(ids))) }
        }
        var pool: [QuizQ] = []
        var seen = Set<Int>()
        for e in entries.shuffled() {
            if pool.count >= 5 { break }
            guard let d = try? await fetchData(e.1),
                  let all = try? JSONDecoder().decode([Question].self, from: d) else { continue }
            let cand = all.filter { e.2.contains($0.id) && $0.o.count >= 2 && $0.a >= 0
                && $0.a < $0.o.count && !$0.s.isEmpty && !seen.contains($0.id) && !isIsolatedQ($0.id) }.shuffled()
            for q in cand.prefix(2) {
                seen.insert(q.id)
                pool.append(QuizQ(question: q, module: e.0))
                if pool.count >= 5 { break }
            }
        }
        if pool.count < 5 {
            throw NSError(domain: "kaogong", code: 6,
                          userInfo: [NSLocalizedDescriptionKey: "验收题没抽够5道,请联网后重试"])
        }
        return Array(pool.prefix(5))
    }
    // 云合并 teach5:逐键取新(苏格拉底/申论按 updatedAt,变式/每日/续学取较新),不整包覆盖
    func mergeTeach5(_ cloud: Teach5State) {
        var soc = teach5.socratic ?? [:]
        for (k, v) in cloud.socratic ?? [:] where (v.updatedAt ?? 0) > (soc[k]?.updatedAt ?? 0) { soc[k] = v }
        teach5.socratic = soc
        var va = teach5.variant ?? [:]
        for (k, v) in cloud.variant ?? [:] where v > (va[k] ?? "") { va[k] = v }
        teach5.variant = va
        var es = teach5.essay ?? [:]
        for (k, v) in cloud.essay ?? [:] where (v.updatedAt ?? 0) > (es[k]?.updatedAt ?? 0) { es[k] = v }
        teach5.essay = es
        if (cloud.liulei?.updatedAt ?? 0) > (teach5.liulei?.updatedAt ?? 0) { teach5.liulei = cloud.liulei }
        if (cloud.daily?.updatedAt ?? 0) > (teach5.daily?.updatedAt ?? 0) { teach5.daily = cloud.daily }
        if (cloud.resume?.updatedAt ?? 0) > (teach5.resume?.updatedAt ?? 0) { teach5.resume = cloud.resume }
        teach5.updatedAt = max(teach5.updatedAt ?? 0, cloud.updatedAt ?? 0)
    }
    // MARK: 红标弱项(轮回经验树:轮末只攻红标+错题,再开新轮)
    func weakSpots() -> [WeakSpot] {
        var out: [WeakSpot] = []
        for l in kLessons {
            guard let r = lessonProg[l.id], r.attempts > 0 else { continue }
            if !r.passed {
                out.append(WeakSpot(id: "lesson-\(l.id)", level: 2, title: "\(l.id) \(l.title)",
                    reason: "\(r.best)/\(r.total)",
                    kind: "lesson", ref: l.id))
            } else if isRoundPassed(l.id) && r.last <= lessonPassLine(l) {
                out.append(WeakSpot(id: "lesson-\(l.id)", level: 1, title: "\(l.id) \(l.title)",
                    reason: "\(r.last)/\(r.total)",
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
                reason: "\(acc)%",
                kind: "kp", ref: kp))
        }
        let byMod = Dictionary(grouping: wrong, by: { $0.module })
        for (mod, items) in byMod where items.count >= 3 && !kpTitles.contains(mod) {
            out.append(WeakSpot(id: "wrong-\(mod)", level: 2, title: mod,
                reason: "\(items.count)道", kind: "wrong", ref: mod))
        }
        if let top = topErr, top.1 >= 3 {
            out.append(WeakSpot(id: "err-\(top.0)", level: top.1 >= 5 ? 2 : 1,
                title: "错因·\(errName(top.0))", reason: "\(top.1)次",
                kind: "err", ref: top.0))
        }
        for d in essayDue where nativeDayString(d.due) <= todayString() {
            out.append(WeakSpot(id: "essay-\(d.id)", level: 1, title: "申论二稿·\(d.title)",
                reason: (d.weak.map { "批改弱项:\($0),到期重写" } ?? "批改后到期重写"),
                kind: "essay", ref: d.id))
        }
        let noExp = wrong.filter { ($0.exp ?? "").isEmpty }.count
        if noExp >= 3 {
            out.append(WeakSpot(id: "exp-none", level: 1, title: "经验未写",
                reason: "\(noExp)道",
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
        // 只写磁盘+记脏,不触发同步(答题中同步发布 syncStatus 有导航弹回风险);
        // 下一次 saveAll/启动同步时 mergedCloudState 用 latestMockProgress 推送
        latestMockProgress = p; hasLatestMockProgress = true; dirtyGen += 1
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
        if text.isEmpty && localEssayDrafts[id] == nil { return }
        if localEssayDrafts[id] == text { return }
        localEssayDrafts[id] = text
        localEssayDraftUpdated[id] = Date().timeIntervalSince1970
        writeEssayDraftDisk(id: id, text: text)
        saveAll()
    }
    // 批改回流:弱项标签 + 二稿召回阶梯(essayDue step 真推进,不再恒0) + 知识点统计。
    // 阶梯:一稿批改 step0 +1天写二稿 → 二稿批改 step1 +3天陌生复测 → 陌生过 step2 +7天 → 再过 step3 +14天 → 销项。
    // 错因关闭不看同题重写:必须陌生题同能力验证(见 evaluateStranger),同题改对只进陌生复测档。
    func saveEssayGrade(id: String, grade: EssayGrade, title: String = "", type: String = "", answer: String = "") {
        var g = grade; g.updatedAt = Date().timeIntervalSince1970 * 1000
        // v91/v92 申论弱项阈值统一70%,score=null不计弱项也不默认零
        let weak = (g.scores ?? []).filter { $0.max > 0 && ($0.score ?? 1e9) / $0.max < 0.7 }
            .sorted { (($0.score ?? 0) / $0.max) < (($1.score ?? 0) / $1.max) }
        g.weakTags = Array(weak.prefix(2)).map { $0.name }
        essayGrades[id] = g
        let weakDims = g.weakTags ?? []
        let ratio = g.max > 0 ? g.total / g.max : 0
        let missN = (g.pointsCheck ?? []).filter { $0.status == "miss" }.count
        let oldStep = essayDue.first { $0.id == id }?.step ?? 0
        var isDraft2Grade = false
        // v92 二稿状态机:首次批改存一稿待写;已保存二稿再批改=二稿已批改
        if !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let sum = EssayGradeSummary(total: g.total, max: g.max, day: g.day, pointsCheck: g.pointsCheck)
            var rec = essayDraftRecs[id]
            if var r = rec, !r.draft1.isEmpty, r.state == "written",
               answer.trimmingCharacters(in: .whitespacesAndNewlines)
                   != r.draft1.trimmingCharacters(in: .whitespacesAndNewlines) {
                r.draft2 = answer; r.grade2 = sum; r.state = "graded"
                r.strangerState = "pending" // 二稿过后进陌生复测,错因未关闭
                r.updatedAt = Date().timeIntervalSince1970 * 1000; rec = r
                isDraft2Grade = true
            } else if rec == nil || (rec?.draft1 ?? "").isEmpty || rec?.state == "graded" {
                // 已 graded 后又批改新作答=新一轮一稿:旧二稿/陌生记录清掉重走阶梯,不冒充已关闭
                rec = EssayDraftRec(draft1: answer, grade1: sum, draft2: "", grade2: nil,
                                    state: "todo", updatedAt: Date().timeIntervalSince1970 * 1000)
            } else if var r = rec {
                r.grade1 = sum; r.updatedAt = Date().timeIntervalSince1970 * 1000; rec = r
            }
            if let rec = rec { essayDraftRecs[id] = rec }
        }
        essayDue.removeAll { $0.id == id }
        if isDraft2Grade {
            // 二稿批改后不销项:step1 +3天陌生复测(得分率低也先陌生验证,同题再改不算关闭)
            essayDue.append(EssayDue(id: id, title: title.isEmpty ? id : title, step: 1,
                                     due: addDaysString(3),
                                     weak: weakDims.isEmpty ? nil : weakDims.joined(separator: "、"),
                                     weakTags: weakDims, draftState: "stranger"))
        } else {
            // 一稿批改:step0 +1天写二稿(与网页对齐,不再按得分率跳档)
            _ = oldStep
            essayDue.append(EssayDue(id: id, title: title.isEmpty ? id : title, step: 0,
                                     due: addDaysString(1),
                                     weak: weakDims.isEmpty ? nil : weakDims.joined(separator: "、"),
                                     weakTags: weakDims, draftState: "todo"))
        }
        // 本题若是某道题的陌生复测题:用这次批改判定原题错因是否关闭
        evaluateStranger(gradedId: id, ratio: ratio, missN: missN)
        let kp = "kp-essay-" + (type.isEmpty ? "申论" : type)
        var st = kpStats[kp] ?? KpStat(title: "申论·" + (type.isEmpty ? "综合" : type))
        st.attempts += 1; if ratio >= 0.7 { st.correct += 1 }; st.lastDay = todayString() // 70%统一阈值
        kpStats[kp] = st
        saveAll()
    }
    // 陌生复测判定:陌生题得分率>=70%且漏点<=1 才算错因关闭,原题阶梯推进(+7/+14/销项);
    // 未过则原题明天召回重写二稿再验,不自动关闭。只改内存,由 saveEssayGrade 末尾 saveAll 落盘。
    func evaluateStranger(gradedId: String, ratio: Double, missN: Int) {
        for oid in Array(essayDraftRecs.keys) where oid != gradedId {
            guard var rec = essayDraftRecs[oid], rec.strangerId == gradedId,
                  rec.strangerState == "pending" else { continue }
            let passed = ratio >= 0.7 && missN <= 1
            rec.strangerState = passed ? "passed" : "failed"
            rec.updatedAt = Date().timeIntervalSince1970 * 1000
            essayDraftRecs[oid] = rec
            let cur = essayDue.first { $0.id == oid }
            essayDue.removeAll { $0.id == oid }
            if passed {
                let nextStep = min((cur?.step ?? 1) + 1, 3)
                if nextStep >= 3 && (cur?.step ?? 1) >= 3 {
                    // 已走完 +14 天档且陌生再过:销项关闭
                    continue
                }
                let gap = nextStep == 2 ? 7 : 14
                essayDue.append(EssayDue(id: oid, title: cur?.title ?? oid, step: nextStep,
                                         due: addDaysString(gap), weak: cur?.weak,
                                         weakTags: cur?.weakTags, draftState: "stranger"))
                // 下一档换一题陌生题再验(清掉已用陌生题,详情页重新分配)
                if var r2 = essayDraftRecs[oid] {
                    r2.strangerId = nil; r2.strangerState = "pending"
                    essayDraftRecs[oid] = r2
                }
            } else {
                essayDue.append(EssayDue(id: oid, title: cur?.title ?? oid, step: 0,
                                         due: addDaysString(1), weak: cur?.weak,
                                         weakTags: cur?.weakTags, draftState: "todo"))
            }
        }
    }
    // 分配/重置陌生复测题(详情页按同题型未写过确定性选一题后调用;只写一次防反复换题)
    func setEssayStranger(id: String, strangerId: String) {
        guard var rec = essayDraftRecs[id], rec.state == "graded" else { return }
        if rec.strangerId == strangerId && rec.strangerState == "pending" { return }
        rec.strangerId = strangerId; rec.strangerState = "pending"
        rec.updatedAt = Date().timeIntervalSince1970 * 1000
        essayDraftRecs[id] = rec; saveAll()
    }
    func resetEssayStranger(id: String) { // 陌生未过换一题再验
        guard var rec = essayDraftRecs[id] else { return }
        rec.strangerId = nil; rec.strangerState = "pending"
        rec.updatedAt = Date().timeIntervalSince1970 * 1000
        essayDraftRecs[id] = rec; saveAll()
    }

    func saveEssayDraft2(id: String, text: String) { // v92 保存二稿看diff
        guard var rec = essayDraftRecs[id] else { return }
        let changed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            != rec.draft2.trimmingCharacters(in: .whitespacesAndNewlines)
        rec.draft2 = text
        if rec.state == "graded" && changed {
            // 已批改二稿改了内容=新二稿待批改,旧 grade2/陌生判定作废,不冒充已过
            rec.state = "written"; rec.grade2 = nil
            rec.strangerId = nil; rec.strangerState = nil
        } else if rec.state != "graded" { rec.state = "written" }
        rec.updatedAt = Date().timeIntervalSince1970 * 1000
        essayDraftRecs[id] = rec
        // 二稿已写待批改:召回提前到今天,首屏/申论页能直接点回批改
        if rec.state == "written", let i = essayDue.firstIndex(where: { $0.id == id }) {
            essayDue[i].draftState = "written"
            if essayDue[i].due > todayString() { essayDue[i].due = todayString() }
        }
        localEssayDrafts[id] = text; localEssayDraftUpdated[id] = Date().timeIntervalSince1970
        writeEssayDraftDisk(id: id, text: text)
        saveAll()
    }
    // D1 自评/手动存一稿:无一稿时把当前作答存为一稿快照,state 与 AI 批改一稿路径一致(todo 待写二稿),
    // 不伪造 grade1;已有队列不覆盖排期,无队列时按一稿路径排 +1 天召回(essayDue 字段语义不变)。
    // iOS 无真题自评保存路径,写作页二稿空态卡「保存当前稿为一稿」承接;自评路径将来复用此法。
    @discardableResult
    func saveEssayDraft1Snapshot(id: String, title: String = "", text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.count >= 10 else { return false }
        if let rec = essayDraftRecs[id],
           !rec.draft1.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return false }
        var rec = essayDraftRecs[id] ?? EssayDraftRec()
        rec.draft1 = text
        // 已有二稿内容时只补一稿不回退状态;其余与 AI 一稿一致进 todo
        if rec.draft2.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            rec.state = "todo"
        }
        rec.updatedAt = Date().timeIntervalSince1970 * 1000
        essayDraftRecs[id] = rec
        if !essayDue.contains(where: { $0.id == id }) {
            essayDue.append(EssayDue(id: id, title: title.isEmpty ? id : title, step: 0,
                                     due: addDaysString(1), weak: nil, weakTags: [],
                                     draftState: "todo"))
        }
        saveAll()
        return true
    }
    // MARK: 申论 P0 只读聚合(私教首屏/诊断/证据账本共用,不新增状态)
    var essayDueSorted: [EssayDue] {
        essayDue.sorted { ($0.due, $0.title) < ($1.due, $1.title) }
    }
    var essayDueToday: [EssayDue] { // 到期召回(含逾期),按到期日排
        essayDueSorted.filter { nativeDayString($0.due) <= todayString() }
    }
    // 能力诊断:从最近批改/辨析/二稿归一个错因,只给一个可练动作(不做数据看板)
    // D1 kind 编码:essay:<id> 直达题目 / coach:<课id>:<segment> 直达私教段(essay 审题/liulei 六类) / essayList 题单
    func essayDiagnosis() -> (cause: String, action: String, kind: String) {
        if let due = essayDueToday.first {
            let st = essayDraftRecs[due.id]?.state ?? due.draftState ?? "todo"
            if st == "written" {
                return ("二稿已写还没批改:先批改看逐点变化,再谈新题。",
                        "去批改二稿:\(due.title)", "essay:\(due.id)")
            }
            if st == "graded" || due.draftState == "stranger" {
                return ("二稿已批改,错因还没经陌生题验证:同题改对不算关闭。",
                        "去做陌生复测:\(due.title)", "essay:\(due.id)")
            }
            return ("有到期二稿没写:批改查漏后不重写,漏点下次还会漏。",
                    "去写二稿:\(due.title)", "essay:\(due.id)")
        }
        if let ll = teach5.liulei, ll.attempts >= 4 {
            let acc = ll.correct * 100 / max(ll.attempts, 1)
            if acc < 70 {
                let topPair = (ll.weak ?? [:]).max { $0.value < $1.value }?.key ?? ""
                let pairText = topPair.isEmpty ? "" : "最常混:\(topPair.replacingOccurrences(of: "->", with: "误作"))。"
                return ("六类要素分辨不稳(辨析正确率约\(acc)%):\(pairText)问题/原因/对策分不清,找点就串栏。",
                        "去 L13 六类辨析短训", "coach:L13:liulei")
            }
        }
        // 最近批改弱项频次(只看 weakTags,不看伪精确总分)
        var freq: [String: Int] = [:]
        for g in essayGrades.values { for t in g.weakTags ?? [] { freq[t, default: 0] += 1 } }
        if let top = freq.max(by: { $0.value < $1.value }), top.value > 0 {
            let k = top.key
            if k.contains("审题") || k.contains("题意") || k.contains("任务") {
                return ("最近批改最常栽在「\(k)」:先判题型圈限定,再找点。",
                        "去 L13 审题四步带练", "coach:L13:essay")
            }
            if k.contains("要点") || k.contains("内容") || k.contains("材料") {
                return ("最近批改最常栽在「\(k)」:材料原句到要点句的加工没走完。",
                        "去 L13 材料加工带练", "coach:L13:essay")
            }
            return ("最近批改最常栽在「\(k)」:写完对照逐采分点改二稿,别急着换新题。",
                    "去申论真题改二稿", "essayList")
        }
        if essayGrades.isEmpty {
            return ("还没批改记录:先带练一遍审题找点,再写一道小题批改定位。",
                    "去 L13 审题四步带练", "coach:L13:essay")
        }
        return ("暂无到期二稿、弱项不集中:保持小题踩点,写完必改二稿。",
                "去申论真题练一道小题", "essayList")
    }
    // 六类辨析首选计次(纠偏改对不重复计,由 CoachView 的 liuleiCounted 保证只调一次/题)
    func recordLiulei(picked: String, answer: String) {
        var ll = teach5.liulei ?? Teach5Liulei()
        ll.attempts += 1
        if picked == answer { ll.correct += 1 }
        else {
            var w = ll.weak ?? [:]
            w[picked + "->" + answer, default: 0] += 1
            ll.weak = w
            errTags["ERR_READ", default: 0] += 1 // 与现有错因共用口径:要素找错了
        }
        ll.lastDay = todayString(); ll.updatedAt = Date().timeIntervalSince1970 * 1000
        teach5.liulei = ll; touchTeach5(); saveAll()
    }
    // MARK: 学习进度(原经验树精简):节点状态只读已有数据,优先级 红标>待复测>在学>已过关>未学
    func lessonProgressStatus(_ l: Lesson) -> (label: String, sub: String, priority: Int) {
        let kp = kpIdForLesson(l.id)
        let passed = isRoundPassed(l.id)
        let sub = passed ? "已过关" : ""
        let prog = lessonProg[l.id]
        let kpAccLow: Bool = {
            guard let st = kpStats[kp], st.attempts >= 5 else { return false }
            return st.correct * 100 / st.attempts < 60
        }()
        let wrongHere = wrong.filter { $0.kpId == kp }.count
        if (prog != nil && prog!.attempts > 0 && !prog!.passed) || kpAccLow || wrongHere >= 3 {
            return ("红标", sub, 0)
        }
        let reviewHere = reviewQueue.contains { $0.kpId == kp && nativeDayString($0.next) <= todayString() }
        let coachRetestDue = (CoachStore.retests()[l.id] ?? "9999") <= todayString()
        if reviewHere || coachRetestDue { return ("待复测", sub, 1) }
        let coachHere: Bool = {
            guard let s = CoachStore.load() else { return false }
            return !s.finished && s.lessonId == l.id
        }()
        if (prog?.attempts ?? 0) > 0 || coachHere || teach5.socratic?[l.id]?.done == true {
            return ("在学", sub, 2)
        }
        if passed { return ("已过关", "", 3) }
        if prog?.passed == true { return ("历史过关", "", 3) }
        return ("未学", "", 4)
    }
    // 建议下一课:红标未清优先→待复测到期→顺序第一个未过关;无待办返回 nil(提示复测/模考自检)
    func suggestedLesson() -> (lesson: Lesson, reason: String)? {
        let seq = lessonSequence()
        if let l = seq.first(where: { lessonProgressStatus($0).priority == 0 }) {
            return (l, "红标未清")
        }
        if let l = seq.first(where: { lessonProgressStatus($0).priority == 1 }) {
            return (l, "待复测到期")
        }
        if let l = seq.first(where: { lessonProgressStatus($0).priority == 2 }) {
            return (l, "继续在学")
        }
        if let l = nextRoundLesson { return (l, "顺序下一课") }
        return nil
    }
    // MARK: Key（本机）
    // P0:粘贴的 anon key 存 Keychain(与 DeepSeek key 同级),不再明文进 UserDefaults;
    // 旧版明文一次性迁移进 Keychain 后立即清除。
    var syncKey: String {
        let saved = KeychainStore.load(account: "supabase-anon")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !saved.isEmpty { return saved }
        let legacy = (UserDefaults.standard.string(forKey: "native.supabaseKey") ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !legacy.isEmpty {
            KeychainStore.save(legacy, account: "supabase-anon")
            UserDefaults.standard.removeObject(forKey: "native.supabaseKey")
            return legacy
        }
        let cfg = kSupabaseAnonKeyInjected.trimmingCharacters(in: .whitespacesAndNewlines)
        if cfg.hasPrefix("__SUPABASE") { return "" }
        return cfg
    }
    func setSyncKey(_ k: String) {
        KeychainStore.save(k.trimmingCharacters(in: .whitespacesAndNewlines), account: "supabase-anon")
        UserDefaults.standard.removeObject(forKey: "native.supabaseKey") // 清旧明文残留
        syncStatus = syncKey.isEmpty ? "云同步已内置" : "未同步"
        objectWillChange.send()
    }
    var deepseekKey: String { KeychainStore.load(account: "deepseek") }
    func setDeepseekKey(_ k: String) {
        KeychainStore.save(k.trimmingCharacters(in: .whitespacesAndNewlines), account: "deepseek")
        deepseekSaved = !deepseekKey.isEmpty
    }

    // MARK: 数据下载（P0 缓存版本化:完整 JSON 校验+原子写+TTL 后台刷新;fresh 先联网失败退缓存）
    // TTL:索引/manifest/quality/每日范文 24h,题库分片等 7 天;过期先用旧缓存、后台刷新,不阻塞刷题。
    func cacheTTL(_ file: String) -> Double {
        if file.contains("index") || file.contains("manifest") || file.contains("quality")
            || file.contains("daily-essays") || file.contains("fenbi") { return 86400 }
        return 7 * 86400
    }
    private func loadCacheMeta() -> [String: [Double]] {
        memCacheLock.lock(); defer { memCacheLock.unlock() }
        if let m = cacheMeta { return m }
        let f = cacheDir.appendingPathComponent("cache-meta.json")
        let m = (try? Data(contentsOf: f)).flatMap {
            try? JSONDecoder().decode([String: [Double]].self, from: $0)
        } ?? [:]
        cacheMeta = m
        return m
    }
    private func recordCacheMeta(_ file: String, bytes: Int) {
        var m = loadCacheMeta()
        m[file] = [Date().timeIntervalSince1970, Double(bytes)]
        memCacheLock.lock(); cacheMeta = m; memCacheLock.unlock()
        if let d = try? JSONEncoder().encode(m) {
            try? d.write(to: cacheDir.appendingPathComponent("cache-meta.json"), options: .atomic)
        }
    }
    private func cacheStale(_ file: String) -> Bool {
        guard let meta = loadCacheMeta()[file], let fetchedAt = meta.first else { return true }
        return Date().timeIntervalSince1970 - fetchedAt > cacheTTL(file)
    }
    // 磁盘缓存读取:meta 字节数对得上=写入时已完整校验过,免重复解析大分片;
    // 无 meta 的旧缓存做一次完整 JSON 解析校验,截断/损坏视为无缓存(联网重下)。
    private func readValidCache(_ file: String) -> Data? {
        let local = cacheDir.appendingPathComponent(file)
        guard let d = try? Data(contentsOf: local), !d.isEmpty else { return nil }
        if let meta = loadCacheMeta()[file], meta.count > 1, Int(meta[1]) == d.count {
            return d
        }
        guard Self.validJSON(d) else { return nil }
        recordCacheMeta(file, bytes: d.count)
        return d
    }
    // 原子写:先写临时文件再 replace,下载中断/杀进程不留半截缓存
    private func writeCacheAtomically(_ file: String, _ data: Data) {
        let local = cacheDir.appendingPathComponent(file)
        let tmp = cacheDir.appendingPathComponent(file + ".tmp-" + UUID().uuidString)
        do {
            try data.write(to: tmp, options: .atomic)
            if FileManager.default.fileExists(atPath: local.path) {
                _ = try FileManager.default.replaceItemAt(local, withItemAt: tmp)
            } else {
                try FileManager.default.moveItem(at: tmp, to: local)
            }
            recordCacheMeta(file, bytes: data.count)
        } catch {
            try? FileManager.default.removeItem(at: tmp)
            try? data.write(to: local, options: .atomic)
            recordCacheMeta(file, bytes: data.count)
        }
    }
    func downloadData(_ file: String) async throws -> Data {
        guard let url = URL(string: kDataBase + file) else {
            throw NSError(domain: "kaogong", code: 5,
                          userInfo: [NSLocalizedDescriptionKey: "数据地址无效，请重试"])
        }
        var req = URLRequest(url: url); req.timeoutInterval = 30
        req.cachePolicy = .reloadIgnoringLocalCacheData // 版本化靠本机 TTL,不吃 URLCache 旧副本
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, http.statusCode == 200, Self.validJSON(data) else {
            throw NSError(domain: "kaogong", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "数据下载失败，请检查网络后重试"])
        }
        return data
    }
    private func refreshCacheInBackground(_ file: String) {
        memCacheLock.lock()
        if refreshingFiles.contains(file) { memCacheLock.unlock(); return }
        refreshingFiles.insert(file); memCacheLock.unlock()
        Task { [weak self] in
            defer {
                if let strongSelf = self {
                    strongSelf.memCacheLock.lock(); strongSelf.refreshingFiles.remove(file); strongSelf.memCacheLock.unlock()
                }
            }
            guard let strongSelf = self, let data = try? await strongSelf.downloadData(file) else { return }
            strongSelf.writeCacheAtomically(file, data)
            strongSelf.remember(file, data)
        }
    }
    func fetchData(_ file: String, fresh: Bool = false) async throws -> Data {
        if !fresh { memCacheLock.lock(); let hit = memCache[file]; memCacheLock.unlock()
                    if let hit { return hit } }
        let cachedData = readValidCache(file)
        if !fresh, let d = cachedData {
            remember(file, d)
            if cacheStale(file) { refreshCacheInBackground(file) }
            return d
        }
        do {
            let data = try await downloadData(file)
            writeCacheAtomically(file, data)
            remember(file, data)
            return data
        } catch {
            if let d = cachedData { remember(file, d); return d } // 联网失败退旧缓存,不丢离线可用性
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
    // P0 完整 JSON 校验:截断/拼接损坏一律不过(旧 looksJSON 只看首字符,截断分片能穿透)
    static func validJSON(_ d: Data) -> Bool {
        guard looksJSON(d) else { return false }
        return (try? JSONSerialization.jsonObject(with: d)) != nil
    }
    // MARK: P0 治理名单配置化(quality-index.json)+ 题库 manifest 版本化
    func loadQualityCache() {
        struct GateCache: Codable { var gated: [Int]; var audit: QualityAudit }
        let f = cacheDir.appendingPathComponent("quality-gate-cache.json")
        guard let d = try? Data(contentsOf: f),
              let cache = try? JSONDecoder().decode(GateCache.self, from: d),
              !cache.gated.isEmpty else { return } // 无缓存保持内嵌218兜底
        var audit = cache.audit; audit.source = "本地缓存"; audit.gatedCount = cache.gated.count
        QualityGate.shared.install(gated: Set(cache.gated), audit: audit)
        qualityAudit = audit
    }
    @MainActor
    func refreshQualityIndex(force: Bool = false) async {
        let last = UserDefaults.standard.double(forKey: "native.qualityFetchedAt")
        if !force, last > 0, Date().timeIntervalSince1970 - last < 86400 { return }
        guard let data = try? await downloadData("quality-index.json"),
              let root = try? JSONDecoder().decode(JSONValue.self, from: data) else { return }
        let o = root.obj
        let levels = o["levels"]?.obj ?? [:]
        var gated = Set<Int>()
        for (idStr, v) in o["items"]?.obj ?? [:] {
            let level = v.obj["level"]?.str ?? ""
            if level == "C" || level == "D" || v.obj["disputed"]?.boolean == true {
                if let id = Int(idStr) { gated.insert(id) }
            }
        }
        let a = Int(levels["A"]?.num ?? 0)
        // 合理性门禁:空名单/数字异常不安装,保持内嵌或上次缓存(防坏数据放行隔离题)
        guard a > 0, !gated.isEmpty, gated.count < 5000 else { return }
        let audit = QualityAudit(a: a, b: Int(levels["B"]?.num ?? 0),
                                 c: Int(levels["C"]?.num ?? 0), d: Int(levels["D"]?.num ?? 0),
                                 disputed: Int(o["disputed"]?.num ?? 0),
                                 version: Int(o["version"]?.num ?? 1),
                                 generated: o["generated"]?.str ?? "",
                                 source: "云端quality-index", gatedCount: gated.count)
        QualityGate.shared.install(gated: gated, audit: audit)
        qualityAudit = audit
        struct GateCache: Codable { var gated: [Int]; var audit: QualityAudit }
        if let d = try? JSONEncoder().encode(GateCache(gated: Array(gated).sorted(), audit: audit)) {
            try? d.write(to: cacheDir.appendingPathComponent("quality-gate-cache.json"), options: .atomic)
        }
        writeCacheAtomically("quality-index.json", data)
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "native.qualityFetchedAt")
    }
    var bankManifestInfo: String {
        UserDefaults.standard.string(forKey: "native.bankManifestStamp") ?? "未校验"
    }
    @MainActor
    func refreshBankManifest(force: Bool = false) async {
        let last = UserDefaults.standard.double(forKey: "native.bankManifestFetchedAt")
        if !force, last > 0, Date().timeIntervalSince1970 - last < 86400 { return }
        guard let data = try? await downloadData("manifest.json"),
              let root = try? JSONDecoder().decode(JSONValue.self, from: data) else { return }
        let o = root.obj
        var h: Int32 = 5381
        for b in data { h = (h << 5) &+ h &+ Int32(b) }
        let stamp = "\(Int(o["total"]?.num ?? 0))题·v" + String(UInt32(bitPattern: h), radix: 36)
        let old = UserDefaults.standard.string(forKey: "native.bankManifestStamp")
        writeCacheAtomically("manifest.json", data)
        UserDefaults.standard.set(stamp, forKey: "native.bankManifestStamp")
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "native.bankManifestFetchedAt")
        if let old, old != stamp {
            // 题库版本变了:已缓存分片后台刷新(先用旧的,不阻塞;新分片下次用时下载)
            for (_, mod) in o["modules"]?.obj ?? [:] {
                for chunk in mod.obj["chunks"]?.arr ?? [] {
                    if let f = chunk.obj["file"]?.str, cached(f) { refreshCacheInBackground(f) }
                }
            }
        }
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
        return noBreakPercent(lines.joined(separator: "\n"))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(segs) { seg in
                if let t = seg.text {
                    Text(t).font(font).lineSpacing(5).fixedSize(horizontal: false, vertical: true)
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
    @EnvironmentObject var theme: ThemeStore
    @EnvironmentObject var store: Store
    @State private var confirm = false
    var body: some View {
        Button(action: { confirm = true }) {
            Text("🎉 本轮学完,一键开启第\(store.lessonRound + 1)轮")
                .frame(maxWidth: .infinity).padding()
                .background(kTeal).foregroundColor(.white).cornerRadius(16)
        }
        .confirmationDialog("开启第\(store.lessonRound + 1)轮?", isPresented: $confirm, titleVisibility: .visible) {
            Button("开启新一轮") { store.startNewRound() }
            Button("先攻红标,再等等", role: .cancel) {}
        } message: {
            Text("66微课本轮过关标记清零重新学;历史最高分、错题本、复测队列、一句话经验全部保留。")
        }
    }
}
// 学习进度(原经验树精简重做,2026-12-24):只留总进度+建议下一课+模块课状态+点节点进课;
// 砍轮回装饰/经验值/收藏历史模考诊断重复入口(各回原入口),状态只读已有过关/复测/红标数据,不造新状态。
// 错题入口顶部独立整行与节点物理分离;全部节点可点(无未解锁拦截,顺序只高亮建议)。
struct LearningProgressCard: View {
    @EnvironmentObject var store: Store
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("学习进度").font(.headline)
                Spacer()
                StatusBadge(text: "已过关 \(store.roundPassedCount)/\(kLessons.count)",
                            color: kTeal)
                if store.reviewDue.count > 0 {
                    StatusBadge(text: "待复测 \(store.reviewDue.count)", color: .orange)
                }
                if store.redSpotCount > 0 {
                    StatusBadge(text: "红标 \(store.redSpotCount)", color: .red)
                }
            }
            SafeProgressBar(value: Double(store.roundPassedCount),
                            total: Double(max(kLessons.count, 1)))
            if let sug = store.suggestedLesson() {
                NavigationLink(destination: LessonDetailView(lesson: sug.lesson).environmentObject(store)) {
                    HStack(spacing: 8) {
                        Text("建议下一课").font(.caption.bold()).foregroundColor(kTeal)
                        Text("\(sug.lesson.id) \(sug.lesson.title)")
                            .font(.subheadline.bold()).foregroundColor(.primary).lineLimit(1)
                        StatusBadge(text: sug.reason, color: sug.reason == "红标未清" ? .red : kTeal)
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
            } else {
                Text("66课已全部过关:去复测队列清到期题,或模考自检节奏。")
                    .font(.subheadline).foregroundColor(.secondary)
            }
            NavigationLink(destination: LearningProgressView().environmentObject(store)) {
                Text("看全部模块进度 ›").font(.caption.bold()).foregroundColor(kTeal)
            }
        }.tightCardPadding().frame(maxWidth: .infinity, alignment: .leading)
         .background(Color(.secondarySystemBackground)).cornerRadius(16)
    }
}
// 兼容旧调用名(首页/反复学):内容已是精简进度卡,不再是经验树堆积卡
struct RoundHeaderCard: View {
    var body: some View { LearningProgressCard() }
}
struct LearningProgressView: View {
    @EnvironmentObject var store: Store
    private let mods = ["言语理解", "判断推理", "数量关系", "资料分析", "常识判断", "申论"]
    private var redWrongCount: Int { store.wrong.filter { $0.wrongCount >= 2 }.count }
    private var suggestedId: String? { store.suggestedLesson()?.lesson.id }
    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        StatusBadge(text: "已过关 \(store.roundPassedCount)/\(kLessons.count) 课", color: kTeal)
                        StatusBadge(text: "待复测 \(store.reviewDue.count)", color: .orange)
                        StatusBadge(text: "红标 \(store.redSpotCount)", color: .red)
                        Spacer()
                    }
                    SafeProgressBar(value: Double(store.roundPassedCount),
                                    total: Double(max(kLessons.count, 1)))
                    if let sug = store.suggestedLesson() {
                        NavigationLink(destination: LessonDetailView(lesson: sug.lesson).environmentObject(store)) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 8) {
                                    Text("建议下一课").font(.caption.bold()).foregroundColor(kTeal)
                                    StatusBadge(text: sug.reason,
                                                color: sug.reason == "红标未清" ? .red : kTeal)
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
                                }
                                Text("\(sug.lesson.id) \(sug.lesson.title) · 约\(sug.lesson.mins)分钟")
                                    .font(.subheadline.bold()).foregroundColor(.primary)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    } else {
                        Text("无待办课:清到期复测,或去模考自检。")
                            .font(.subheadline).foregroundColor(.secondary)
                    }
                }.padding(.vertical, 2)
            }
            // 错题入口顶部独立整行(本页唯一错题入口,与课节点分离;点进错题本红标筛选)
            Section {
                NavigationLink(destination: WrongListView(cat: "全部错题", redOnly: true).environmentObject(store)) {
                    HStack(spacing: 8) {
                        Image(systemName: "xmark.circle").foregroundColor(.red)
                        Text("错题本").font(.subheadline.bold()).foregroundColor(.primary)
                        Text("红标错题 \(redWrongCount) / 待复测 \(store.reviewDue.count) / 共 \(store.wrong.count) 道")
                            .font(.caption).foregroundColor(.secondary)
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            ForEach(mods, id: \.self) { mod in
                let lessons = lessonSequence().filter { $0.mod == mod }
                if !lessons.isEmpty {
                    Section(header: Text(moduleHeader(mod, lessons))) {
                        ForEach(lessons) { l in lessonNodeRow(l) }
                    }
                }
            }
            // 一句话经验按课归档(原经验树笔记不丢;点进该课详情看过滤后的经验与错题)
            if !store.expTree.isEmpty {
                Section(header: Text("一句话经验 · 按课")) {
                    ForEach(store.expTree.sorted { $0.key < $1.key }, id: \.key) { kp, node in
                        expNoteRow(kp: kp, node: node)
                    }
                }
            }
        }
        .tightList()
        .navigationTitle("学习进度")
        .navigationBarTitleDisplayMode(.inline)
        .hideTabBar()
    }
    private func moduleHeader(_ mod: String, _ lessons: [Lesson]) -> String {
        let passed = lessons.filter { store.isRoundPassed($0.id) }.count
        let red = lessons.filter { store.lessonProgressStatus($0).priority == 0 }.count
        let review = lessons.filter { store.lessonProgressStatus($0).priority == 1 }.count
        var t = "\(mod) · 已过关 \(passed)/\(lessons.count)"
        if red > 0 { t += " · 红标 \(red)" }
        if review > 0 { t += " · 待复测 \(review)" }
        return t
    }
    private func lessonNodeRow(_ l: Lesson) -> some View {
        let st = store.lessonProgressStatus(l)
        let isSuggested = suggestedId == l.id
        return NavigationLink(destination: LessonDetailView(lesson: l).environmentObject(store)) {
            HStack(spacing: 8) {
                Text("\(lessonNumber(l.id))").font(.caption).bold().foregroundColor(.white)
                    .frame(width: 26, height: 26)
                    .background(st.priority == 0 ? Color.red
                                : (store.isRoundPassed(l.id) ? Color.green : kTeal))
                    .cornerRadius(13)
                VStack(alignment: .leading, spacing: 2) {
                    Text(l.title).font(.subheadline).foregroundColor(.primary).lineLimit(1)
                    Text(nodeSub(l)).font(.caption).foregroundColor(.secondary).lineLimit(1)
                }
                Spacer()
                if isSuggested { StatusBadge(text: "建议", color: kTeal) }
                StatusBadge(text: st.label,
                            color: st.priority == 0 ? .red
                                : (st.priority == 1 ? .orange
                                   : (st.label == "已过关" ? .green : .secondary)))
                if !st.sub.isEmpty { StatusBadge(text: st.sub, color: .green) }
            }.padding(.vertical, 2).contentShape(Rectangle())
        }
    }
    private func nodeSub(_ l: Lesson) -> String {
        var parts = ["\(l.id) · 约\(l.mins)分钟"]
        if let r = store.lessonProg[l.id], r.attempts > 0 {
            parts.append("最高 \(r.best)/\(r.total) · 测过\(r.attempts)次")
        }
        let kp = kpIdForLesson(l.id)
        let wrongHere = store.wrong.filter { $0.kpId == kp }.count
        if wrongHere > 0 { parts.append("本课错题 \(wrongHere)") }
        let reviewHere = store.reviewQueue.filter { $0.kpId == kp }.count
        if reviewHere > 0 { parts.append("复测队列 \(reviewHere)") }
        return parts.joined(separator: " · ")
    }
    @ViewBuilder private func expNoteRow(kp: String, node: ExpTreeNode) -> some View {
        let lesson = kLessons.first { kpIdForLesson($0.id) == kp }
        let title = lesson.map { "\($0.id) \($0.title)" }
            ?? (node.title.isEmpty ? kp : node.title)
        let sp = WeakSpot(id: "kp-\(kp)", level: 1, title: title,
                          reason: "一句话经验 \(node.items.count) 条", kind: "kp", ref: kp)
        NavigationLink(destination: ExpTreeDetailView(sp: sp).environmentObject(store)) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.bold()).foregroundColor(.primary).lineLimit(1)
                ForEach(Array(node.items.prefix(2).enumerated()), id: \.offset) { _, item in
                    Text("• " + item.text).font(.caption).foregroundColor(.secondary).lineLimit(1)
                }
            }.padding(.vertical, 2).contentShape(Rectangle())
        }
    }
}
// 节点详情(补内容版):该知识点错题/待复测/过滤后经验/回炉动作,不再是5行空页;
// 经验按 kp 过滤(修旧版取全部错题经验串显示)。
struct ExpTreeDetailView: View {
    @EnvironmentObject var store: Store
    let sp: WeakSpot
    private var lesson: Lesson? {
        switch sp.kind {
        case "lesson": return kLessons.first { $0.id == sp.ref }
        case "kp": return kLessons.first { kpIdForLesson($0.id) == sp.ref }
        case "wrong": return kLessons.first { $0.mod == sp.ref }
        default: return nil
        }
    }
    private var kp: String? {
        if sp.kind == "kp" { return sp.ref }
        if let l = lesson { return kpIdForLesson(l.id) }
        return nil
    }
    private var wrongHere: [WrongItem] {
        switch sp.kind {
        case "wrong": return store.wrong.filter { $0.module == sp.ref }
        case "err": return store.wrong.filter { $0.errTag == sp.ref }
        case "exp": return store.wrong.filter { ($0.exp ?? "").isEmpty }
        default:
            guard let kp = kp else { return [] }
            return store.wrong.filter { $0.kpId == kp }
        }
    }
    private var reviewHere: [ReviewItem] {
        guard let kp = kp else { return [] }
        return store.reviewQueue.filter { $0.kpId == kp }
            .sorted { $0.next < $1.next }
    }
    private var expsHere: [String] {
        var out: [String] = []
        if let kp = kp {
            out.append(contentsOf: (store.expTree[kp]?.items ?? []).map { $0.text })
        }
        // 只取本知识点错题的经验,不串显其他知识点
        for w in wrongHere {
            if let e = w.exp, !e.isEmpty, !out.contains(e) { out.append(e) }
        }
        return out
    }
    var body: some View {
        List {
            Section(header: Text(sp.title)) {
                Text(sp.reason).foregroundColor(.secondary)
                if let l = lesson {
                    let st = store.lessonProgressStatus(l)
                    HStack(spacing: 8) {
                        StatusBadge(text: st.label,
                                    color: st.priority == 0 ? .red : kTeal)
                        Text("掌握度 \(store.masteryName(store.masteryLevel(lesson: l))) · 本课错题 \(wrongHere.count) 道 · 待复测 \(reviewHere.count) 道")
                            .font(.caption).foregroundColor(.secondary)
                    }
                } else if sp.kind == "essay" {
                    Text("申论二稿节点:点下方直达该题改二稿,不进通用详情绕路。")
                        .font(.caption).foregroundColor(.secondary)
                }
            }
            if sp.kind == "essay" {
                Section {
                    NavigationLink(destination: EssayDetailView(
                        entry: EssayEntry(id: sp.ref, title: sp.title, type: nil,
                                          cat: nil, mins: nil, max: nil))) {
                        Text("去改这篇二稿 ›").font(.subheadline.bold()).foregroundColor(kTeal)
                    }
                }
            }
            Section(header: Text("本知识点错题（\(wrongHere.count)）")) {
                if wrongHere.isEmpty {
                    Text("暂无错题。").font(.subheadline).foregroundColor(.secondary)
                }
                ForEach(Array(wrongHere.prefix(20))) { w in
                    NavigationLink(destination: WrongDetailView(item: w).environmentObject(store)) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(noBreakPercent(w.stem.replacingOccurrences(
                                of: "<[^>]+>", with: "", options: .regularExpression)))
                                .font(.subheadline).lineLimit(2)
                            Text("\(w.module) · 错\(w.wrongCount)次\(w.errTag.map { " · 错因:\(errName($0))" } ?? "")\((w.exp ?? "").isEmpty ? " · 经验未写" : "")")
                                .font(.caption).foregroundColor(.secondary)
                        }.padding(.vertical, 2)
                    }
                }
                if wrongHere.count > 20 {
                    Text("还有 \(wrongHere.count - 20) 道,在错题本里看全。")
                        .font(.caption).foregroundColor(.secondary)
                }
            }
            if !reviewHere.isEmpty {
                Section(header: Text("待复测（\(reviewHere.count)）")) {
                    ForEach(Array(reviewHere.prefix(10))) { r in
                        HStack(spacing: 8) {
                            Text(nativeDayString(r.next) <= todayString() ? "已到期" : r.next)
                                .font(.caption.bold())
                                .foregroundColor(nativeDayString(r.next) <= todayString() ? .red : .secondary)
                            Text(noBreakPercent(r.stem.replacingOccurrences(
                                of: "<[^>]+>", with: "", options: .regularExpression)))
                                .font(.subheadline).lineLimit(1)
                        }
                    }
                }
            }
            Section(header: Text("一句话经验")) {
                if expsHere.isEmpty {
                    Text("还没写经验。做错题后写一句:看到什么信号,先做哪一步。")
                        .font(.subheadline).foregroundColor(.secondary)
                }
                ForEach(Array(expsHere.prefix(10).enumerated()), id: \.offset) { _, e in
                    Text(e).font(.subheadline)
                }
            }
            Section {
                if let l = lesson {
                    NavigationLink(destination: LessonDetailView(lesson: l).environmentObject(store)) {
                        Text("回炉微课:\(l.id) \(l.title) ›")
                            .font(.subheadline.bold()).foregroundColor(kTeal)
                    }
                    if let target = lessonPracticeTargetFor(l.id) {
                        NavigationLink(destination: QuizView(catKey: target.0,
                                                             title: target.1, count: 10)
                            .environmentObject(store)) {
                            Text("对口刷 10 道:\(target.1) ›")
                                .font(.subheadline.bold()).foregroundColor(kTeal)
                        }
                    }
                } else {
                    NavigationLink(destination: LearningProgressView().environmentObject(store)) {
                        Text("回学习进度选课 ›").font(.subheadline.bold()).foregroundColor(kTeal)
                    }
                }
                NavigationLink(destination: WrongListView(cat: "全部错题", redOnly: true)
                    .environmentObject(store)) {
                    HStack {
                        Text("错题本").font(.subheadline.bold()).foregroundColor(.primary)
                        Spacer()
                        Text("红标错题 \(store.wrong.filter { $0.wrongCount >= 2 }.count) 道 ›")
                            .font(.caption).foregroundColor(.secondary)
                    }
                }
            }
        }
        .tightList()
        .navigationTitle("学习进度 · 节点")
        .navigationBarTitleDisplayMode(.inline)
        .hideTabBar()
        .toolbarBackground(.visible, for: .navigationBar)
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
        return TodayTaskItem(id: "review", label: "间隔复测", title: "到期复测 \(due) 道",
            detail: "1/3/7天空白重做,不看答案",
            minutes: mins, kind: "review", ref: "")
    }
    private func roundEndTasks() -> [TodayTaskItem] {
        var t: [TodayTaskItem] = []
        if store.redSpotCount > 0 {
            t.append(TodayTaskItem(id: "weak", label: "攻克红标",
                title: "轮末只攻红标 \(store.redSpotCount) 项 + 错题",
                detail: "攻完红标再开新一轮,轮次比掌握度不比速度",
                minutes: 30, kind: "weak", ref: ""))
        }
        t.append(TodayTaskItem(id: "newround", label: "新一轮",
            title: "开启第\(store.lessonRound + 1)轮",
            detail: "66微课重新过关一遍,历史成绩与错题保留",
            minutes: 0, kind: "newround", ref: ""))
        return t
    }
    private func lessonTasks(_ nx: Lesson) -> [TodayTaskItem] {
        var t: [TodayTaskItem] = []
        let rounds: Int = store.passRounds(nx.id)
        let again: Bool = rounds > 0
        let passLine: Int = lessonPassLine(nx)
        let quizTotal: Int = lessonQuizTotal(nx)
        var detail: String = "先学后测,过关线 \(passLine)/\(quizTotal)"
        if again { detail += ";已掌握\(rounds)轮,本轮再过关一次" }
        t.append(TodayTaskItem(id: "lesson-\(nx.id)",
            label: again ? "轮回重学" : "学习课程",
            title: "\(nx.id) \(nx.title)", detail: detail,
            minutes: nx.mins, kind: "lesson", ref: nx.id))
        if let target = lessonPracticeTargetFor(nx.id) {
            let catKey: String = target.0
            let catTitle: String = target.1
            t.append(TodayTaskItem(id: "practice-\(nx.id)", label: "对口刷题",
                title: "\(catTitle) 10题", detail: "课后即练10题",
                minutes: 20, kind: "practice", ref: catKey, destTitle: catTitle))
        }
        return t
    }
    private func wrongTask() -> TodayTaskItem? {
        guard !store.wrong.isEmpty else { return nil }
        let n: Int = min(store.wrong.count, 5)
        return TodayTaskItem(id: "wrong", label: "错题重做", title: "错题重做 \(n) 道",
            detail: "每道写一句经验",
            minutes: 15, kind: "wrong", ref: "")
    }
    private func essayTask() -> TodayTaskItem? {
        let today: String = todayString()
        let essayDueN: Int = store.essayDue.filter { $0.due <= today }.count
        if essayDueN > 0, let first = store.essayDueToday.first {
            return TodayTaskItem(id: "essay", label: "申论二稿召回",
                title: "二稿到期 \(essayDueN) 篇:\(first.title)",
                detail: "点开直达该题改二稿/陌生复测",
                minutes: 30, kind: "essay", ref: first.id, destTitle: first.title)
        }
        let nextMod: String = store.nextRoundLesson?.mod ?? ""
        if nextMod != "申论" && !store.roundAllPassed {
            return TodayTaskItem(id: "essay", label: "申论练习",
                title: "申论框架 1 节 + 小题 1 道",
                detail: "教程1节 + 小题1道",
                minutes: 30, kind: "essay", ref: "")
        }
        return nil
    }
    private func mockTask(existingCount: Int) -> TodayTaskItem? {
        let lastMockDay: String = store.mockHistory.last?.day ?? ""
        let weekAgo: String = addDaysString(-7)
        guard existingCount < 5 && (store.mockHistory.isEmpty || lastMockDay < weekAgo) else { return nil }
        let title: String = store.mockHistory.isEmpty ? "摸底模考 1 套(不计时先定位弱项)" : "本周模考 1 套"
        return TodayTaskItem(id: "mock", label: "模拟考试", title: title,
            detail: "只练节奏,超时先跳过",
            minutes: 90, kind: "mock", ref: "")
    }
    private func dailyCheckTask() -> TodayTaskItem? {
        if store.dailyCheckDoneToday { return nil }
        let r = store.teach5.resume
        let cont = r?.kind == "dailycheck" && (r?.questions?.isEmpty == false)
        return TodayTaskItem(id: "dailycheck", label: "独立验收",
            title: cont ? "继续每日独立验收（\(r?.idx ?? 0)/\(r?.questions?.count ?? 5)）" : "每日独立验收 5 题",
            detail: "无提示独立作答,交卷才看解析 · 4/5过关 · 可暂停续学",
            minutes: 10, kind: "dailycheck", ref: "")
    }
    var tasks: [TodayTaskItem] {
        var t: [TodayTaskItem] = []
        if let r = reviewTask() { t.append(r) }
        if let d = dailyCheckTask() { t.append(d) }
        if store.roundAllPassed {
            t.append(contentsOf: roundEndTasks())
        } else if let nx = store.nextRoundLesson {
            t.append(contentsOf: lessonTasks(nx))
        }
        if let w = wrongTask() { t.append(w) }
        if let e = essayTask() { t.append(e) }
        if let m = mockTask(existingCount: t.count) { t.append(m) }
        // 每天2小时预算：贪心保留高优先级，总时长≤120，超出的模考/申论顺延明天
        var kept: [TodayTaskItem] = []; var used = 0
        for task in t {
            if used + task.minutes <= 120 { kept.append(task); used += task.minutes }
        }
        return Array(kept.prefix(5))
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
    func openResume(_ r: Teach5Resume, _ qs: [QuizQ]) {
        let kind = r.kind ?? ""
        store.quizCover = QuizCover(title: r.title ?? "继续练习", questions: qs,
            passLine: kind == "dailycheck" ? 4 : nil,
            onFinish: { score, total in
                if kind == "dailycheck" { store.recordDailyCheck(score: score, total: total) }
                else if kind == "variant" { store.recordVariant(qid: Int(r.ref ?? "") ?? 0, score: score, total: total) }
                else if kind == "lesson", let l = kLessons.first(where: { $0.id == r.ref }) {
                    store.recordLesson(id: l.id, title: l.title, score: score, total: total,
                                       passLine: lessonPassLine(l, total: total))
                }
            },
            resumeKind: kind.isEmpty ? nil : kind, resumeRef: r.ref,
            startIdx: r.idx ?? 0, startScore: r.score ?? 0,
            hideExplain: kind == "dailycheck")
    }
    var body: some View {
        let list: [TodayTaskItem] = tasks
        VStack(alignment: .leading, spacing: 10) {
            header(list)
            taskList(list)
            footer
        }.padding().frame(maxWidth: .infinity, alignment: .leading)
         .background(Color(.secondarySystemBackground)).cornerRadius(16)
    }
    private func header(_ list: [TodayTaskItem]) -> some View {
        let totalMins: Int = list.reduce(0) { $0 + $1.minutes }
        return HStack {
            Text("今日任务").font(.headline)
            Spacer()
            Text("按进度生成 · 约\(totalMins)/120分钟")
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
        if store.dailyCheckDoneToday, let d = store.teach5.daily {
            Text("✓ 今日独立验收 \(d.score ?? 0)/\(d.total ?? 5)\((d.score ?? 0) >= 4 ? " · 过关" : " · 未过关,错题已进复测")")
                .font(.caption.bold()).foregroundColor((d.score ?? 0) >= 4 ? .green : kTeal)
        }
        if let r = store.teach5.resume, r.kind != "dailycheck",
           let qs = r.questions, !qs.isEmpty {
            Button(action: { openResume(r, qs) }) {
                Text("▶ 继续暂停的「\(r.title ?? "练习")」（\(r.idx ?? 0)/\(qs.count)）")
                    .font(.subheadline.bold()).foregroundColor(kTeal)
            }.buttonStyle(.plain)
        }
        if let top = store.topErr, top.1 > 0 {
            Text("最常错因「\(errName(top.0))」\(top.1) 次,今天先盯这类。")
                .font(.caption).foregroundColor(.secondary)
        }
        Text("忙日保底：到期复测，或重做3道错题。")
            .font(.caption).foregroundColor(.secondary)
    }
}
// CI#137:单行独立View;6种目的地用 AnyView 切断 switch 分支类型推断
struct TodayTaskRowView: View {
    @EnvironmentObject var theme: ThemeStore
    @EnvironmentObject var store: Store
    let task: TodayTaskItem
    let isDone: Bool
    let onToggle: () -> Void
    @State private var loadingDaily = false
    @State private var dailyHint = ""
    private var labelText: String {
        var text: String = "\(task.label) · \(task.title)"
        if task.minutes > 0 { text += " · \(task.minutes)分钟" }
        return text
    }
    private var label: some View {
        Text(labelText).font(.subheadline.bold()).foregroundColor(.primary)
    }
    func startDailyCheck() async {
        if let r = store.teach5.resume, r.kind == "dailycheck",
           let qs = r.questions, !qs.isEmpty {
            store.quizCover = QuizCover(title: "每日独立验收 · 5题", questions: qs, passLine: 4,
                onFinish: { score, total in store.recordDailyCheck(score: score, total: total) },
                resumeKind: "dailycheck", resumeRef: todayString(),
                startIdx: r.idx ?? 0, startScore: r.score ?? 0, hideExplain: true)
            return
        }
        loadingDaily = true; dailyHint = ""
        do {
            let qs = try await store.drawDailyCheckQuestions()
            store.quizCover = QuizCover(title: "每日独立验收 · 5题", questions: qs, passLine: 4,
                onFinish: { score, total in store.recordDailyCheck(score: score, total: total) },
                resumeKind: "dailycheck", resumeRef: todayString(), hideExplain: true)
        } catch { dailyHint = error.localizedDescription }
        loadingDaily = false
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
                    if !dailyHint.isEmpty {
                        Text(dailyHint).font(.caption).foregroundColor(.red)
                    }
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
        case "dailycheck":
            return AnyView(Button(action: { Task { await startDailyCheck() } }) {
                Text(loadingDaily ? "正在抽验收题…" : labelText)
                    .font(.subheadline.bold()).foregroundColor(.primary)
            }.buttonStyle(.plain).disabled(loadingDaily))
        case "review":
            return AnyView(Button(action: {
                Task { // v90 复测优先同子类未见新题,池不足回退原题标注
                    let qs = await store.drawReviewQuestions()
                    store.quizCover = QuizCover(title: "到期复测 · 1/3/7天", questions: qs)
                }
            }) { label }.buttonStyle(.plain))
        case "lesson":
            if let l = kLessons.first(where: { $0.id == task.ref }) {
                return AnyView(NavigationLink(destination: LessonDetailView(lesson: l).environmentObject(store)) { label })
            }
            return AnyView(label)
        case "practice":
            return AnyView(NavigationLink(destination: QuizView(catKey: task.ref, title: task.destTitle, count: 10).environmentObject(store)) { label })
        case "essay":
            if !task.ref.isEmpty {
                return AnyView(NavigationLink(destination: EssayDetailView(entry:
                    EssayEntry(id: task.ref, title: task.destTitle, type: nil,
                               cat: nil, mins: nil, max: nil))) { label })
            }
            if let l13 = kLessons.first(where: { $0.id == "L13" }) {
                return AnyView(NavigationLink(destination: CoachView(lesson: l13)
                    .environmentObject(store)) { label })
            }
            return AnyView(label)
        case "mock":
            return AnyView(NavigationLink(destination: MockListView().environmentObject(store)) { label })
        default: // wrong / weak
            return AnyView(NavigationLink(destination: WrongCategoryView().environmentObject(store)) { label })
        }
    }
}

// v38 错因选择行（答题中只缓冲本地选择，落盘时再写 store，防导航弹回）
struct ErrTagRow: View {
    @EnvironmentObject var theme: ThemeStore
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
    @EnvironmentObject var theme: ThemeStore
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 6)], alignment: .leading, spacing: 6) {
            ForEach(["微诊断摸底","认知导入","例题带做","易错点","随堂测试","错因复盘","1/3/7天复测"], id: \.self) { s in
                Text(s).font(.caption2).padding(.horizontal, 8).padding(.vertical, 5)
                    .frame(maxWidth: .infinity)
                    .background(kTeal.opacity(0.12)).foregroundColor(kTeal).cornerRadius(99)
            }
        }
    }
}
struct RootView: View {
    @StateObject var store = Store()
    @ObservedObject var theme = ThemeStore.shared
    var body: some View {
        TabView {
            HomeView().tabItem { Label("首页", systemImage: "house") }
            NavigationStack { RepeatView() }.tabItem { Label("反复学", systemImage: "arrow.triangle.2.circlepath") }
            PracticeView().tabItem { Label("刷题", systemImage: "pencil.and.list.clipboard") }
            EssayView().tabItem { Label("申论", systemImage: "doc.text") }
            MineView().tabItem { Label("我的", systemImage: "person") }
        }
        .environmentObject(store)
        .environmentObject(theme)
        .tint(kTeal)
        .fullScreenCover(item: $store.quizCover) { c in
            NavigationStack {
                InstantQuizView(title: c.title, questions: c.questions, passLine: c.passLine,
                                onAnswer: c.onAnswer, onFinish: c.onFinish, sessionKind: c.sessionKind,
                                resumeKind: c.resumeKind, resumeRef: c.resumeRef,
                                startIdx: c.startIdx, startScore: c.startScore,
                                hideExplain: c.hideExplain)
                    .environmentObject(store)
                    .environmentObject(theme)
            }
        }
        .task { // P0 启动刷新治理名单/题库版本(失败用内嵌/缓存兜底),与进度同步并行
            async let quality: Void = store.refreshQualityIndex()
            async let manifest: Void = store.refreshBankManifest()
            await store.syncNow()
            _ = await (quality, manifest)
        }
    }
}

struct HomeView: View {
    @EnvironmentObject var theme: ThemeStore
    @EnvironmentObject var store: Store
    @AppStorage("native.biliWatched") var biliWatchedRaw = ""
    @State private var biliExpanded = false
    private var nextBili: BiliVideo? {
        let watched = Set(biliWatchedRaw.split(separator: ",").map(String.init))
        let all = kBiliGroups.flatMap { $0.items }
        return all.first { !watched.contains($0.bv) } ?? all.first
    }
    // CI#137:首屏拆 statsRow/checkinButton/各分区,body 只做拼装
    private var accuracyText: String {
        if store.doneCount == 0 { return "—" }
        let pct: Int = store.rightCount * 100 / max(store.doneCount, 1)
        return "\(pct)%"
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    coachHero
                    RoundHeaderCard()
                    statsRow
                    checkinButton
                    Text("每天2小时：范文10′ → 微课60′ → 新题30′ → 复测15′ → 经验5′")
                        .font(.caption).foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                        .background(Color(.secondarySystemBackground)).cornerRadius(16)
                    HStack(alignment: .top, spacing: 10) {
                        DailyEssayHomeCard().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .background(Color(.secondarySystemBackground)).cornerRadius(16)
                        NavigationLink(destination: ShizhengView().environmentObject(store)) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("每月时政").font(.subheadline).bold().foregroundColor(kTeal)
                                Text("2026 年条目 + 刷题").font(.subheadline).foregroundColor(.primary).lineLimit(2)
                                    .frame(height: 40, alignment: .topLeading)
                                Text("按月分组 · 先看条目再刷题").font(.caption).foregroundColor(.secondary).lineLimit(2)
                                    .frame(height: 32, alignment: .topLeading)
                                Text(store.szWrong.isEmpty ? "点开看时政 ›" : "错题 \(store.szWrong.count) ›")
                                    .font(.caption).foregroundColor(kTeal).lineLimit(1)
                            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        }.padding(12).background(Color(.secondarySystemBackground)).cornerRadius(16)
                    }
                    biliCard
                }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 16)
                 .frame(maxWidth: 860).frame(maxWidth: .infinity)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("考公学习·反复学")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
    // 时政横幅：蓝底横幅 + 角标（有时政错题显示红色错题数，否则显示刷题入口角标）
    private var shizhengBanner: some View {
        NavigationLink(destination: ShizhengView().environmentObject(store)) {
            HStack(spacing: 12) {
                Image(systemName: "newspaper").foregroundColor(.white).font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text("每月时政").font(.headline).foregroundColor(.white)
                    Text("2026年条目+刷题 · 先看条目再刷题").font(.caption).foregroundColor(.white).lineLimit(1).minimumScaleFactor(0.85)
                }
                Spacer()
                Text(store.szWrong.isEmpty ? "去刷题" : "错题 \(store.szWrong.count)")
                    .font(.caption.bold()).foregroundColor(.white)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(store.szWrong.isEmpty ? Color.white.opacity(0.25) : Color.red)
                    .cornerRadius(99)
                Image(systemName: "chevron.right").foregroundColor(.white.opacity(0.85))
            }.padding().background(kTeal).cornerRadius(16)
        }
    }
    // B站外露卡：首页直接露出下一条未看视频，先读方法总结，再去 B 站看原视频
    @ViewBuilder private var biliCard: some View {
        if let v = nextBili {
            VStack(alignment: .leading, spacing: 6) {
                Button { withAnimation { biliExpanded.toggle() } } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("B站精选").font(.headline).foregroundColor(.primary)
                            Spacer()
                            Text("已看 \(biliWatchedRaw.split(separator: ",").filter { !$0.isEmpty }.count)/24")
                                .font(.caption).foregroundColor(.secondary)
                            Image(systemName: biliExpanded ? "chevron.up" : "chevron.down")
                                .font(.caption).foregroundColor(.secondary)
                        }
                        Text("\(v.n). \(v.shortTitle)").font(.subheadline.bold())
                            .foregroundColor(.primary).lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Text("UP主：\(v.up) · 点卡片\(biliExpanded ? "收起" : "展开")总结，不跳转")
                            .font(.caption).foregroundColor(.secondary)
                        if biliExpanded {
                            Text(noBreakPercent(v.summary)).font(.caption).foregroundColor(.secondary)
                                .lineSpacing(3).multilineTextAlignment(.leading)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
                HStack(spacing: 16) {
                    if let url = URL(string: v.url) {
                        Link("去B站看 ↗", destination: url)
                            .font(.caption.bold()).foregroundColor(kTeal)
                    }
                    NavigationLink(destination: BiliPathView().environmentObject(store)) {
                        Text("看全部 24 条 ›").font(.caption.bold()).foregroundColor(kTeal)
                    }
                }
            }.padding().frame(maxWidth: .infinity, alignment: .leading)
             .background(Color(.secondarySystemBackground)).cornerRadius(16)
        }
    }
    private var statsRow: some View {
        HStack(spacing: 10) {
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
                .foregroundColor(.white).cornerRadius(16)
        }.disabled(store.checkedToday)
    }
    func statCard(_ t: String, _ v: String) -> some View {
        VStack(spacing: 4) {
            Text(v).font(.title3).bold()
            Text(t).font(.caption).foregroundColor(.secondary)
        }.frame(maxWidth: .infinity).padding(.vertical, 10)
         .background(Color(.secondarySystemBackground)).cornerRadius(14)
    }
    // 私教hero:第一屏唯一主按钮,目标按复测到期>续学>新课(见coachHeroTarget);
    // 刷题/范文/时政等原入口保留在下方二级,不动
    private var coachHero: some View {
        let t = coachHeroTarget(store)
        return VStack(alignment: .leading, spacing: 10) {
            Text("🧑‍🏫 私人教练在等你").font(.headline).foregroundColor(.white)
            Text(t.title).font(.title3.bold()).foregroundColor(.white)
                .fixedSize(horizontal: false, vertical: true)
            Text(t.sub).font(.caption).foregroundColor(.white.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
            NavigationLink(destination: coachDestination(t.lesson)) {
                Text("开始今天的训练").font(.headline)
                    .frame(maxWidth: .infinity).padding()
                    .background(Color.white).foregroundColor(kTeal).cornerRadius(14)
            }
            NavigationLink(destination: CoachPickerView().environmentObject(store)) {
                Text("66课选课 · 任意挑一课私教带练 ›")
                    .font(.caption.bold()).foregroundColor(.white)
            }
            Text("🎯65分拆解：资料80–85%第一优先·判断70–75%·言语72–75%·数量只保基础·常识55–60%。每天120分：行测70（资料25判断15言语15错题10数量/常识隔日5）+申论50（审题找点15书写20查漏重写15）。估算不保证，以模考为准。")
                .font(.caption).foregroundColor(.white.opacity(0.92)).fixedSize(horizontal: false, vertical: true)
        }.padding().frame(maxWidth: .infinity, alignment: .leading)
         .background(kTeal).cornerRadius(16)
    }
    @ViewBuilder func coachDestination(_ l: Lesson?) -> some View {
        if let l = l {
            CoachView(lesson: l).environmentObject(store)
        } else {
            CoachPickerView().environmentObject(store)
        }
    }
}

struct RepeatView: View {
    @EnvironmentObject var theme: ThemeStore
    // 不自带导航容器:tab根由RootView包NavigationStack,避免嵌套导航导致推入页闪退回上一级
    @EnvironmentObject var store: Store
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                TodayTasksView()
                LearningProgressCard()
                reviewCard
                essayMockCard
            }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 16)
             .frame(maxWidth: 860).frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("反复学")
        .navigationBarTitleDisplayMode(.inline)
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
        return "错题 \(store.wrong.count) 道 · 未写经验 \(noExp) 道（入口在「我的」）"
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
         .background(Color(.secondarySystemBackground)).cornerRadius(16)
    }
    @ViewBuilder private var reviewStatus: some View {
        if store.reviewDue.isEmpty {
            Text(reviewEmptyText).font(.subheadline).foregroundColor(.secondary)
        } else {
            Text("到期复测 \(store.reviewDue.count) 道 · 队列共 \(store.reviewQueue.count) 道")
                .font(.subheadline)
            Button("开始到期复测(\(store.reviewDue.count) 道)") {
                Task {
                    let qs = await store.drawReviewQuestions()
                    store.quizCover = QuizCover(title: "到期复测 · 1/3/7天", questions: qs)
                }
            }.font(.subheadline.bold()).foregroundColor(kTeal)
        }
    }
    @ViewBuilder private var wrongStatus: some View {
        if store.wrong.isEmpty {
            Text("✓ 错题本已清零。").font(.subheadline).foregroundColor(.secondary)
        } else {
            Text(wrongLinkText).font(.subheadline).foregroundColor(.secondary)
        }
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
            return "申论二稿到期 \(essayDueN) 篇,点开直达改二稿。"
        }
        return "申论无到期二稿,按今日任务练小题即可。"
    }
    var essayMockCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("申论与模考").font(.headline)
            if let due = store.essayDueToday.first {
                NavigationLink(destination: EssayDetailView(entry:
                    EssayEntry(id: due.id, title: due.title, type: nil,
                               cat: nil, mins: nil, max: nil))) {
                    Text("申论二稿到期 \(store.essayDueToday.count) 篇,点开直达改二稿:\(due.title) ›")
                        .font(.subheadline.bold()).foregroundColor(kTeal)
                        .multilineTextAlignment(.leading)
                }.buttonStyle(.plain)
            } else {
                Text(essayLineText).font(.subheadline).foregroundColor(.secondary)
            }
            lastMockLine
        }.tightCardPadding().frame(maxWidth: .infinity, alignment: .leading)
         .background(Color(.secondarySystemBackground)).cornerRadius(16)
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
// CI#137:微课单行独立View
struct LessonRoundRowView: View {
    @EnvironmentObject var theme: ThemeStore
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
    @EnvironmentObject var theme: ThemeStore
    @EnvironmentObject var store: Store
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                        practiceLink("学习工具", "wrench.and.screwdriver", ToolsView().environmentObject(store))
                    }
                    Text("行测分类").font(.headline).padding(.top, 6)
                    CategoryListView()
                    Text("模块树：每行显示题量 / 已做 / 已做正确率。点大类展开小类，再选入门5题 / 标准10题 / 强化20题，答错自动进错题本。\n\(kFilterNote)")
                        .font(.caption).foregroundColor(.secondary)
                }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("刷题")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
    func practiceLink<D: View>(_ title: String, _ icon: String, _ dest: D) -> some View {
        NavigationLink(destination: dest) {
            HStack(spacing: 8) {
                Image(systemName: icon).foregroundColor(kTeal)
                Text(title).font(.subheadline).foregroundColor(.primary).lineLimit(1)
                Spacer()
            }.padding(.vertical, 14).padding(.horizontal, 12)
             .background(Color(.secondarySystemBackground)).cornerRadius(16)
        }
    }
}

struct CategoryPageView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) { CategoryListView() }
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 16)
        }.navigationTitle("行测分类")
    }
}

// 粉笔式大类/小类：一次只展开一个大类，界面不乱
struct CategoryListView: View {
    @EnvironmentObject var theme: ThemeStore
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
                                Text("题量 \(cat.count) · 已做 \(store.doneOfCat(cat.name))\(store.accText(done: store.doneOfCat(cat.name), right: store.rightOfCat(cat.name)))")
                                    .font(.caption).foregroundColor(.secondary)
                                SafeProgressBar(value: Double(store.doneOfCat(cat.name)), total: Double(max(cat.count, 1)))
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
                            subRow("全部题目", done: store.doneOfCat(cat.name), count: cat.count, bold: true,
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
                tierLink(catKey: catKey, title: title, label: "入门练习", count: 5)
                tierLink(catKey: catKey, title: title, label: "标准练习", count: 10)
                tierLink(catKey: catKey, title: title, label: "强化练习", count: 20)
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
                Text("题量 \(count) · 已做 \(done)\(store.accText(done: done, right: right))").font(.caption).foregroundColor(.secondary)
                Image(systemName: expanded ? "chevron.down" : "chevron.right").font(.caption).foregroundColor(.secondary)
            }
            SafeProgressBar(value: Double(done), total: Double(max(count, 1)))
        }.padding(.leading, 62).padding(.trailing, 14).padding(.vertical, 10)
    }
}

struct QuizView: View {
    @EnvironmentObject var theme: ThemeStore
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
    @State var pending: [(String, Question, Bool, Int)] = [] // 会话id+含每题秒数,逐题写会话文件防杀进程
    @State var pendingErr: [Int: String] = [:]
    @State var pickedErr: String? = nil
    @State var explainOpen = false
    @State var seenIds: Set<Int> = [] // v90 打开解析标记

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if loading {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("加载题库分片…首次需联网下载，之后离线").foregroundColor(.secondary)
                    }.frame(maxWidth: .infinity).padding(.top, 24)
                } else if let e = error {
                    Text("加载失败：\(e)").foregroundColor(.red)
                    Button("重试") { Task { await load() } }
                } else if finished {
                    VStack(spacing: 12) {
                        Text("本组完成").font(.title).bold()
                        Text("\(score) / \(questions.count)").font(.largeTitle).bold().foregroundColor(kTeal)
                        Text("练后小报告：正确率 \(questions.isEmpty ? 0 : score * 100 / questions.count)\u{2060}% · 总用时 \(times.reduce(0, +)) 秒 · 平均 \(times.isEmpty ? 0 : times.reduce(0, +) / times.count) 秒/题 · 错题 \(questions.count - score) 道已进错题本")
                            .font(.subheadline).foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                        Button("再来一组") { Task { await load() } }
                            .padding().frame(maxWidth: .infinity)
                            .background(kTeal).foregroundColor(.white).cornerRadius(16)
                    }.padding(.top, 24)
                } else if questions.isEmpty {
                    Text("这一组没有题，先去刷题或收藏几道再来。").foregroundColor(.secondary)
                        .frame(maxWidth: .infinity).padding(.top, 24)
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
                    SafeProgressBar(value: Double(idx + (picked == nil ? 0 : 1)), total: Double(max(questions.count, 1)))
                    if let mat = q.d, !mat.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("材料").font(.headline).foregroundColor(kTeal)
                            RichText(html: mat, font: .subheadline)
                        }.padding().background(Color(.secondarySystemBackground)).cornerRadius(16)
                    }
                    if isGatedQ(q.id) { Text("题库治理隔离题（C/D/争议）：只供刷题参考，不计过关/掌握/模考分。").font(.caption.bold()).foregroundColor(.orange) }
                    else if isDisputedQ(q.id) { Text("⚠️ 争议题：解析与答案不一致，待人工看图定版。本题只供刷题参考，不计过关/掌握。").font(.caption).foregroundColor(.orange) }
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
                             .cornerRadius(16)
                             .foregroundColor(.primary)
                        }.disabled(picked != nil)
                    }
                    if picked == nil {
                        Button("题目有误，标记并跳过") { reportBad(q) }
                            .font(.caption).foregroundColor(.secondary)
                    }
                    if picked != nil {
                        if let w = q.w, !w.isEmpty {
                            DisclosureGroup("解析（点开看）", isExpanded: $explainOpen) {
                                RichText(html: w, font: .subheadline).padding(.top, 6)
                            }.font(.subheadline).padding().background(Color(.secondarySystemBackground)).cornerRadius(16)
                        }
                        if picked != q.a {
                            ErrTagRow(selected: $pickedErr)
                        } else if let t = times.last, t > timeLimitSecs(catKey) {
                            Text("⚠️ 答对但超时（\(t)秒），算「假会」：已排进 1/3/7 天复测。")
                                .font(.subheadline).foregroundColor(kTeal)
                                .padding().background(kTeal.opacity(0.12)).cornerRadius(16)
                        }
                        Button(action: next) {
                            Text(idx + 1 >= questions.count ? "看结果" : "下一题")
                                .frame(maxWidth: .infinity).padding()
                                .background(kTeal).foregroundColor(.white).cornerRadius(16)
                        }
                    }
                }
            }.padding()
        }
        .hideTabBar()
        .navigationTitle(title)
        .task { if questions.isEmpty { await load() } }
        .onChange(of: pickedErr) { code in
            if let code = code, idx < questions.count,
               let item = pending.last(where: { $0.1.id == questions[idx].id }) {
                store.updateSessionErr(id: item.0, code: code)
            }
        }
        .onChange(of: explainOpen) { open in // v90 看过解析标记
            if open, idx < questions.count,
               let item = pending.last(where: { $0.1.id == questions[idx].id }) {
                seenIds.insert(questions[idx].id)
                store.updateSessionSeen(id: item.0)
            }
        }
        .onDisappear { flushPending() }
    }
    func flushPending() {
        if pending.isEmpty && !finished { return }
        let mod = catKey == "__daily__" ? "每日一练" : catKey
        store.applyPendingAnswers(pending.map {
            var qq = QuizQ(question: $0.1, module: mod)
            qq.subcat = catKey.contains("/") ? catKey : nil
            return PendingAnswer(id: $0.0, q: qq,
                          correct: $0.2, secs: $0.3, errTag: pendingErr[$0.1.id], kind: "record",
                          seenAnswer: seenIds.contains($0.1.id), stage: "quiz")
        })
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
        if ok && !isIsolatedQ(q.id) { score += 1 } // v91 隔离题不计分
        times.append(max(1, Int(Date().timeIntervalSince(startAt))))
        let secs = times.last ?? 0
        var qq = QuizQ(question: q, module: catKey == "__daily__" ? "每日一练" : catKey)
        qq.subcat = catKey.contains("/") ? catKey : nil
        let sid = store.appendSessionAnswer(
            q: qq, correct: ok, secs: secs, kind: "record",
            stage: "quiz", picked: i) // 只写文件,不碰@Published
        pending.append((sid, q, ok, secs))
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
        if let code = pickedErr, idx < questions.count {
            pendingErr[questions[idx].id] = code
            if let item = pending.last(where: { $0.1.id == questions[idx].id }) {
                store.updateSessionErr(id: item.0, code: code)
            }
        }
        pickedErr = nil
        picked = nil
        explainOpen = false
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
                let scoredEntry = catKey == "__daily__" || title.contains("自定义") || title.contains("弱项") || title.contains("相似") || title.contains("验收") || title.contains("诊断")
                pool += all.filter { want.contains($0.id) && $0.o.count >= 2 && $0.a >= 0 && $0.a < $0.o.count && !$0.s.isEmpty && !kBadQ83.contains($0.id) && !(scoredEntry && isIsolatedQ($0.id)) }
                    .map { q in kFixQ[q.id].map { Question(id: q.id, s: q.s, o: q.o, a: $0.0, w: $0.1, d: q.d, real: q.real) } ?? q }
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
    @EnvironmentObject var theme: ThemeStore
    @EnvironmentObject var store: Store
    @AppStorage("native.targetXz") var targetXz = 65
    @AppStorage("native.targetSl") var targetSl = 60
    @State var hint = ""
    var body: some View {
        Stepper("行测目标分：\(targetXz)", value: $targetXz, in: 0...100)
        Stepper("申论目标分：\(targetSl)", value: $targetSl, in: 0...100)
        Button("导出进度摘要（复制）") {
            let text = "考公学习·反复学 第\(store.lessonRound)轮 本轮过关\(store.roundPassedCount)/\(kLessons.count) 历史过关\(store.historyPassedCount)/\(kLessons.count) 红标\(store.redSpotCount) 已做\(store.doneCount)题 正确\(store.rightCount) 错题\(store.wrong.count) 待复测\(store.reviewQueue.count) 收藏\(store.fav.count) 打卡\(store.checkins.count)天 模考\(store.mockHistory.count)次 目标行测\(targetXz)/申论\(targetSl)"
            UIPasteboard.general.string = text
            hint = "已复制，可粘贴保存或分享。"
        }.foregroundColor(kTeal)
        if !hint.isEmpty { Text(hint).font(.caption).foregroundColor(.secondary) }
    }
}

struct ToolsView: View {
    @EnvironmentObject var theme: ThemeStore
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
                    let qs = store.wrong.filter { !isIsolatedQ($0.qid) }.shuffled().prefix(20).map { QuizQ(wrong: $0) }
                    store.quizCover = QuizCover(title: "遗忘复习 · 错题重练", questions: qs,
                        onAnswer: { q, ok in
                            store.recordQuizQ(q, correct: ok)
                            if ok, let w = store.wrong.first(where: { $0.qid == q.key }) {
                                store.removeWrong(w)
                            }
                        }, sessionKind: "record") // 与直接record等价,杀进程可回放
                }) {
                    Label("间隔复习 · 错题重练（FSRS思路 1/3/7，\(store.wrong.count) 道，答对移出）", systemImage: "arrow.counterclockwise")
                }
                NavigationLink(destination: ReciteView().environmentObject(store)) {
                    Label("闪卡小抄 · 背题模式（错题+收藏，先想后翻）", systemImage: "eye")
                }
                Button(action: {
                    store.quizCover = QuizCover(title: "收藏重练",
                        questions: store.fav.filter { !isIsolatedQ($0.qid) }.shuffled().prefix(20).map { QuizQ(fav: $0) })
                }) {
                    Label("收藏重练（\(store.fav.count) 道 · 同按 1/3/7 到期复测）", systemImage: "star")
                }
            }
            Section { Text(kFsrsNote).font(.caption).foregroundColor(.secondary) }
            Section(header: Text("资料")) {
                NavigationLink(destination: StudyPackView(title: "公共基础知识速记", intro: "五模块50张速记卡+自编小测30题+21天打卡。事业单位/三支一扶/社区工作者公基，也作公务员常识补充。原创整理，只借分类结构。", sections: kGongjiPack)) {
                    Label("公共基础知识速记（五模块）", systemImage: "list.bullet.rectangle")
                }
                NavigationLink(destination: StudyPackView(title: "事业单位面试结构化", intro: "四类题型框架+8道自编例题逐字稿+7天计划+考场清单。记答题顺序，不背句子。原创整理，只借题型结构。", sections: kInterviewPack)) {
                    Label("事业单位面试结构化模板", systemImage: "person.2.wave.2")
                }
                NavigationLink(destination: ResourcesView().environmentObject(store)) {
                    Label("资料库（40 条 · 卡片一句话看点）", systemImage: "books.vertical")
                }
                NavigationLink(destination: MaterialsView().environmentObject(store)) {
                    Label("申论素材短卡（40 条 · 按主题/类型分类）", systemImage: "quote.bubble")
                }
                NavigationLink(destination: CiyuView().environmentObject(store)) {
                    Label("成语词语手册", systemImage: "text.book.closed")
                }
                NavigationLink(destination: SiyiluView().environmentObject(store)) {
                    Label("解题思路短卡（200 条 · 按题型分类）", systemImage: "lightbulb")
                }
                NavigationLink(destination: NormWordsView()) {
                    Label("申论规范词短卡（四类）", systemImage: "textformat")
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
        }.tightList()
        .navigationTitle("学习工具")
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
    @EnvironmentObject var theme: ThemeStore
    @EnvironmentObject var store: Store
    @State var cat = "政治理论"
    @State var n = 20
    var body: some View {
        Form {
            Section(header: Text("多维筛选")) {
                Text(kFilterNote).font(.caption).foregroundColor(.secondary)
            }
            Section(header: Text("选大类（模块）")) {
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
        }.tightList()
        .navigationTitle("自定义组卷")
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
                CompactEmptyView(text: "暂无错题数据,先去分类刷题,弱项会自动排出来。")
            }
        }.tightList()
        .navigationTitle("弱项诊断")
    }
}

struct ReciteView: View {
    @EnvironmentObject var theme: ThemeStore
    @EnvironmentObject var store: Store
    @State var idx = 0
    @State var revealed = false
    var pool: [QuizQ] {
        store.wrong.filter { !isIsolatedQ($0.qid) }.map { QuizQ(wrong: $0) } + store.fav.filter { !isIsolatedQ($0.qid) }.map { QuizQ(fav: $0) }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if pool.isEmpty {
                    Text("闪卡小抄暂无卡片：先刷题积累错题/收藏，再来翻卡。").foregroundColor(.secondary)
                        .padding(.top, 24)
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
                         .cornerRadius(16)
                    }
                    if revealed && !q.explain.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("解析").font(.headline).foregroundColor(kTeal)
                            RichText(html: q.explain, font: .subheadline)
                        }.padding().background(Color(.secondarySystemBackground)).cornerRadius(16)
                    }
                    Button(revealed ? "下一题" : "看答案") {
                        if revealed { revealed = false; idx = (idx + 1) % pool.count }
                        else { revealed = true }
                    }.frame(maxWidth: .infinity).padding()
                     .background(kTeal).foregroundColor(.white).cornerRadius(16)
                    Text("闪卡小抄：先想答案再翻卡看解析，不计成绩、不进错题本；到期复测仍按 1/3/7 天走。")
                        .font(.caption).foregroundColor(.secondary)
                }
            }.padding()
        }.hideTabBar()
        .navigationTitle("背题模式")
    }
}

// B站精选视频学习路径(2026-12-17):24条外链,数据同 data/bilibili-path.json,内置保离线
struct BiliVideo: Identifiable { let n: Int; let bv: String; let title: String; let up: String; let url: String; let cat: String; let summary: String; var id: String { bv }
    var shortTitle: String { [1: "零基础系统课·行测+申论", 2: "图形推理四类", 3: "逻辑判断四类", 4: "论证推理", 5: "类比推理", 6: "定义判断", 7: "立体图形推理", 8: "图推刷题·以练代背", 9: "省考图推刷题", 10: "言语选词真题串讲", 11: "言语错题复盘", 12: "工程问题口诀", 13: "数量复盘秒杀法", 14: "资料速算5法", 15: "花生资料深度复盘", 16: "半月谈常识课", 17: "党史口诀88条", 18: "地理口诀88条", 19: "文学科技常识", 20: "历史朝代口诀歌", 21: "常识快问快答", 22: "申论一口气学完", 23: "申论大作文", 24: "国考大作文带写"][n] ?? title } }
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
    @EnvironmentObject var theme: ThemeStore
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @AppStorage("native.biliWatched") var watchedRaw = ""
    @State private var expanded: Set<String> = []
    var watched: Set<String> { Set(watchedRaw.split(separator: ",").map(String.init)) }
    func toggle(_ bv: String) {
        var w = watched
        if w.contains(bv) { w.remove(bv) } else { w.insert(bv) }
        watchedRaw = w.sorted().joined(separator: ",")
    }
    var body: some View {
        List {
            Section {
                Text("点卡片展开总结 · 已看 \(watched.count)/24")
                    .font(.caption).foregroundColor(.secondary)
            }
            ForEach(kBiliGroups) { stage in
                Section(header: VStack(alignment: .leading, spacing: 2) {
                    Text(stage.name)
                    Text(stage.goal).font(.caption2).foregroundColor(.secondary)
                }) {
                    ForEach(stage.items) { v in
                        VStack(alignment: .leading, spacing: 5) {
                            Button {
                                withAnimation {
                                    if expanded.contains(v.bv) { expanded.remove(v.bv) }
                                    else { expanded.insert(v.bv) }
                                }
                            } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack(alignment: .top, spacing: 8) {
                                        Text("\(v.n). \(v.shortTitle)").font(.subheadline).bold()
                                            .foregroundColor(.primary).lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                        Spacer()
                                        Image(systemName: expanded.contains(v.bv) ? "chevron.up" : "chevron.down")
                                            .font(.caption).foregroundColor(.secondary)
                                    }
                                    Text("UP主：\(v.up)\(watched.contains(v.bv) ? " · ✓ 已看" : "")")
                                        .font(.caption).foregroundColor(.secondary)
                                    if expanded.contains(v.bv) {
                                        Text(noBreakPercent("总结：" + v.summary)).font(.caption)
                                            .foregroundColor(.secondary).lineSpacing(3)
                                            .multilineTextAlignment(.leading)
                                        Text("原标题：\(v.title)").font(.caption).foregroundColor(.secondary)
                                            .multilineTextAlignment(.leading)
                                    }
                                    Text(expanded.contains(v.bv) ? "收起总结" : "展开总结")
                                        .font(.caption).bold().foregroundColor(kTeal)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            HStack(spacing: 8) {
                                if let url = URL(string: v.url) {
                                    Link("去B站看 ↗", destination: url)
                                        .font(.caption).bold().foregroundColor(.white)
                                        .padding(.horizontal, 12).padding(.vertical, 12)
                                        .background(kTeal).cornerRadius(999)
                                }
                                if !v.cat.isEmpty {
                                    NavigationLink(destination: QuizView(catKey: v.cat, title: "看完练 · \(v.cat)").environmentObject(store)) {
                                        Text("看完练10题").font(.caption).bold().foregroundColor(kTeal)
                                            .padding(.horizontal, 12).padding(.vertical, 12)
                                            .background(kTeal.opacity(0.14)).cornerRadius(999)
                                    }.buttonStyle(.plain)
                                }
                                Spacer()
                                Button(watched.contains(v.bv) ? "✓ 已看" : "标已看") { toggle(v.bv) }
                                    .font(.caption).bold()
                                    .foregroundColor(watched.contains(v.bv) ? .green : .secondary)
                                    .padding(.horizontal, 12).padding(.vertical, 12)
                                    .background(Color(.secondarySystemBackground)).cornerRadius(999)
                                    .buttonStyle(.plain)
                            }
                        }.padding(.vertical, 2)
                        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    }
                }
            }
        }
        .listStyle(.plain)
        .tightList()
        .navigationTitle("B站视频学习路径")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar { ToolbarItem(placement: .navigationBarLeading) {
            Button { dismiss() } label: { Label("返回", systemImage: "chevron.left") }
        } }
    }
}

// 申论规范词短卡（第二批）：四类短卡，原创整理，借 StudyPackView 展开看
let kNormWords: [ShenlunSection] = [
    .init(title: "概括提炼（原话→规范词）", body: "老百姓办事要跑好几趟 → 办事流程繁琐、群众跑腿多\n没人管、互相推 → 职责不清、推诿扯皮\n东西卖不出去 → 产销对接不畅、销路受阻\n钱不够用 → 资金保障不足\n大家不愿意参加 → 群众参与度低、积极性不高\n网上骂声一片 → 舆情发酵、社会反响强烈"),
    .init(title: "对策动词（主体+动词+内容）", body: "完善……机制 / 健全……制度\n强化……监管 / 加大……投入\n畅通……渠道 / 拓宽……路径\n压实……责任 / 明确……分工\n推广……经验 / 打造……品牌\n整治……乱象 / 规范……秩序"),
    .init(title: "分析连接（逻辑词）", body: "表层看……深层看……\n一方面……另一方面……\n既要……也要……\n归根结底 / 究其原因\n由此可见 / 这说明\n长远来看 / 从根本上"),
    .init(title: "公文套语（按文种）", body: "通知：为……现将有关事项通知如下\n倡议：为此，我们倡议……\n汇报：现将……情况汇报如下\n讲话：借此机会，我讲三点意见\n结尾：特此通知 / 以上汇报，请审阅"),
]
let kNormCards: [(String, [(String,String,String)])] = [
    ("概括提炼", [
        ("老百姓办事要跑好几趟", "办事流程繁琐、群众跑腿多", "政务服务办事流程繁琐、群众跑腿多，亟待推进一网通办。"),
        ("没人管、互相推", "职责不清、推诿扯皮", "基层治理职责不清、推诿扯皮，导致小事拖大、难事拖炸。"),
        ("东西卖不出去", "产销对接不畅、销路受阻", "农产品产销对接不畅、销路受阻，丰产不丰收问题突出。"),
        ("钱不够用", "资金保障不足", "基层公共服务资金保障不足，难以满足群众日益增长的需求。"),
        ("大家不愿意参加", "群众参与度低、积极性不高", "社区活动群众参与度低、积极性不高，治理合力尚未形成。"),
        ("网上骂声一片", "舆情发酵、社会反响强烈", "事件经网络传播后舆情发酵、社会反响强烈，须及时回应关切。"),
    ]),
    ("对策动词", [
        ("把制度建起来", "完善……机制 / 健全……制度", "完善基层治理机制，健全矛盾纠纷多元化解制度。"),
        ("管严一点", "强化……监管 / 加大……投入", "强化食品安全监管，加大基层执法力量投入。"),
        ("路子打开", "畅通……渠道 / 拓宽……路径", "畅通群众诉求表达渠道，拓宽农民增收致富路径。"),
        ("谁负责说清", "压实……责任 / 明确……分工", "压实属地管理责任，明确部门职责分工。"),
        ("好经验推广", "推广……经验 / 打造……品牌", "推广试点成功经验，打造具有本地特色的治理品牌。"),
        ("乱象治一治", "整治……乱象 / 规范……秩序", "整治市场乱象，规范行业经营秩序。"),
    ]),
    ("分析连接", [
        ("表面是…其实是…", "表层看……深层看……", "表层看是办事难，深层看是体制机制不顺。"),
        ("一头…另一头…", "一方面……另一方面……", "一方面要稳增长，另一方面要防风险。"),
        ("两个都要", "既要……也要……", "既要金山银山，也要绿水青山。"),
        ("说到底", "归根结底 / 究其原因", "归根结底，是发展不平衡不充分的问题。"),
        ("这说明", "由此可见 / 这说明", "由此可见，群众满意是检验工作的根本标准。"),
        ("往远看", "长远来看 / 从根本上", "长远来看，必须靠改革创新激发内生动力。"),
    ]),
    ("公文套语", [
        ("通知开头", "为……现将有关事项通知如下", "为做好防汛工作，现将有关事项通知如下。"),
        ("倡议开头", "为此，我们倡议……", "为此，我们倡议广大市民绿色出行、低碳生活。"),
        ("汇报开头", "现将……情况汇报如下", "现将我市基层治理工作情况汇报如下。"),
        ("讲话开头", "借此机会，我讲三点意见", "借此机会，我讲三点意见，与大家共勉。"),
        ("通知结尾", "特此通知", "以上事项，请遵照执行，特此通知。"),
        ("汇报结尾", "以上汇报，请审阅", "以上汇报，请审阅，不当之处请批评指正。"),
    ]),
]
struct NormWordsView: View {
    @EnvironmentObject var theme: ThemeStore
    @Environment(\.dismiss) var dismiss
    @State var cat = 0
    var body: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(kNormCards.enumerated()), id: \.offset) { i, c in
                        Button(c.0) { cat = i }
                            .font(.caption).bold()
                            .foregroundColor(cat == i ? .white : kTeal)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(cat == i ? kTeal : kTeal.opacity(0.14))
                            .cornerRadius(999).buttonStyle(.plain)
                    }
                }.padding(.horizontal)
            }
            List {
                ForEach(Array(kNormCards[cat].1.enumerated()), id: \.offset) { _, r in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(r.0) → \(r.1)").font(.subheadline).bold()
                        Text("完整句：\(r.2)").font(.caption).foregroundColor(.secondary)
                    }.padding(.vertical, 3)
                }
                Section { Color.clear.frame(height: 16).listRowBackground(Color.clear) }
            }
        }
        .tightList()
        .navigationTitle("申论规范词短卡")
        .navigationBarBackButtonHidden(true)
        .toolbar { ToolbarItem(placement: .navigationBarLeading) {
            Button { dismiss() } label: { Label("返回", systemImage: "chevron.left") }
        } }
    }
}
// 申论弱项教程(2026-12-17):8节,数据同 data/shenlun-tutorial.json,内置保离线
struct ShenlunSection: Identifiable { let title: String; let body: String; var id: String { title } }
let kShenlunTutorial: [ShenlunSection] = [
    .init(title: "0 申论微练（每天5-8分钟）", body: "三句话公式：问题是什么→原因是什么→怎么办\n微练三阶：圈词1分钟→提炼词2分钟→写3句5分钟\n批改只看一屏：漏点/抄原话/规范词，改一处再交二稿"),
    .init(title: "1 先诊断", body: "拿最近2套题对答案\n每题只标一类：漏要点 / 没归类 / 抄原话 / 格式字数错\n先补丢分最多的一类"),
    .init(title: "2 审题勾画 · 3分钟", body: "圈：题型、对象、范围、字数\n只勾：问题词、对策词、成效词\n草稿先分组，再动笔"),
    .init(title: "3 归纳概括", body: "总起一句 + 分条写\n每条：提炼词 + 材料依据\n宁多勿少，同义合并"),
    .init(title: "4 综合分析", body: "先表态，再分条给理由\n词句：本义 → 深层含义 → 问题/意义 → 对策\n原因：直接 + 深层"),
    .init(title: "5 对策建议", body: "问题与对策一一对应\n每条：主体 + 手段 + 内容 + 目的\n不写空话「加强重视」"),
    .init(title: "6 公文贯彻", body: "先分文种：通知/倡议/汇报/讲话稿\n骨架：标题+称谓+开头+主体分条+结尾+落款\n语言按对象切换"),
    .init(title: "7 大作文", body: "立意一句话写清\n3个分论点从材料提炼，不重叠\n每段：分论点+材料例子+分析；不编数据"),
    .init(title: "8 限时训练", body: "每天1小题：概括15′/分析20′/对策20′/公文25′\n每周1大作文60′\n复盘：数漏点→抄提炼词→隔3天重写"),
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
                        Text(noBreakPercent(sec.body)).font(.subheadline).lineSpacing(4)
                    }
                }
            }
        }.tightList()
        .navigationTitle("申论弱项教程")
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
                    if openTitle == sec.title {
                        ForEach(Array(sec.body.split(separator: "\n").enumerated()), id: \.offset) { _, line in
                            Text(String(line)).font(.caption)
                                .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color(.secondarySystemBackground)).cornerRadius(10)
                        }
                    }
                }
            }
        }.tightList()
        .navigationTitle(title)
    }
}

struct ResourceEntry: Codable, Identifiable {
    let id: String; let title: String; let module: String?; let sub: String?; let body: String?
    let sources: [Source]?
    struct Source: Codable { let name: String?; let url: String? }
}
struct ResourceFile: Codable { let entries: [ResourceEntry] }
struct ResourcesView: View {
    @EnvironmentObject var theme: ThemeStore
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
                        Text("看点：\(oneLiner(e))").font(.caption).foregroundColor(kTeal).lineLimit(2)
                    }
                }
            }
        }.tightList()
        .navigationTitle("资料库")
        .task { if entries.isEmpty { await load() } }
    }
    // 一句话看点：从正文去标签取前一句，卡片上先看值不值得点开
    func oneLiner(_ e: ResourceEntry) -> String {
        let raw = (e.body ?? "").replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        let flat = raw.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        if flat.isEmpty { return e.sub ?? e.module ?? "点开看全文" }
        return String(flat.prefix(60)) + (flat.count > 60 ? "…" : "")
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
        }.hideTabBar()
        .navigationTitle("资料")
    }
}

struct MaterialItem: Codable, Identifiable {
    let id: String; let theme: String?; let type: String?; let text: String; let source: String?
}
struct MaterialFile: Codable { let items: [MaterialItem] }
struct MaterialsView: View {
    @EnvironmentObject var themeStore: ThemeStore
    @EnvironmentObject var store: Store
    @State var items: [MaterialItem] = []
    @State var failed = false
    @State var theme = "全部"
    @State var mtype = "全部类型"
    var themes: [String] { ["全部"] + Array(Set(items.compactMap { $0.theme })).sorted() }
    var types: [String] { ["全部类型"] + Array(Set(items.compactMap { $0.type })).sorted() }
    var shown: [MaterialItem] {
        items.filter { (theme == "全部" || $0.theme == theme) && (mtype == "全部类型" || $0.type == mtype) }
    }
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
                }.padding(.horizontal).padding(.top)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(types, id: \.self) { t in
                        Button(t) { mtype = t }
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(mtype == t ? kTeal : Color(.secondarySystemBackground))
                            .foregroundColor(mtype == t ? .white : .primary)
                            .cornerRadius(16)
                    }
                }.padding(.horizontal).padding(.bottom, 8)
            }
            Text("素材短卡：一张只记一句，按主题 + 类型分类筛选，写作时按题型挑。共 \(shown.count) 张")
                .font(.caption).foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal)
            List {
                ForEach(shown) { m in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(noBreakPercent(m.text)).font(.subheadline).lineSpacing(4)
                        Text("\(m.theme ?? "") · \(m.type ?? "") · \(m.source ?? "")")
                            .font(.caption2).foregroundColor(.secondary)
                        Text("适用：\(m.type == "案例" ? "对策/分析题举例，写清主体做法成效" : m.type == "名言" ? "大作文开头结尾点题，后接河南案例" : "大作文开头/分论点，点题后接材料分析")")
                            .font(.caption2).foregroundColor(kTeal)
                    }.padding(.vertical, 3)
                }
                Color.clear.frame(height: 8).listRowBackground(Color.clear)
            }
            if items.isEmpty {
                Text(failed ? "加载失败，首次需联网" : "加载素材库…").foregroundColor(.secondary)
                if failed { Button("重试") { Task { await load() } } }
            }
        }.tightList()
        .navigationTitle("申论素材库")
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
    let def: String?; let ex: String?; let diff: String?; let pit: String?; let col: String?
}
struct CiyuFile: Codable { let words: [CiyuWord] }
struct CiyuView: View {
    @EnvironmentObject var themeStore: ThemeStore
    @EnvironmentObject var store: Store
    @State var words: [CiyuWord] = []
    @State var failed = false
    @State var query = ""
    @State var openId = ""
    @State var theme = "全部主题"
    @State var ciyuLimit = 20
    var themes: [String] { ["全部主题"] + Array(Set(words.compactMap { $0.theme })).sorted() }
    var shown: [CiyuWord] {
        let base = words.filter {
            (theme == "全部主题" || $0.theme == theme) &&
            (query.isEmpty || $0.t.contains(query) || ($0.def ?? "").contains(query) || ($0.theme ?? "").contains(query))
        }
        return Array(base.prefix(ciyuLimit))
    }
    var body: some View {
        VStack(spacing: 0) {
            TextField("搜成语 / 释义 / 主题", text: $query)
                .textFieldStyle(.roundedBorder).padding(.horizontal).padding(.top, 10)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(themes, id: \.self) { t in
                        Button(t) { theme = t }
                            .font(.caption).bold()
                            .foregroundColor(theme == t ? .white : kTeal)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(theme == t ? kTeal : kTeal.opacity(0.14))
                            .cornerRadius(999).buttonStyle(.plain)
                    }
                }.padding(.horizontal).padding(.vertical, 8)
            }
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
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(w.t).bold().foregroundColor(.primary)
                                    Text(w.py ?? "").font(.caption).foregroundColor(.secondary)
                                    Spacer()
                                    Text("\(w.theme ?? "") ★\(w.freq ?? 0)").font(.caption).foregroundColor(kTeal)
                                }
                                if let d = w.def {
                                    Text(d).font(.caption).foregroundColor(.secondary)
                                        .lineLimit(openId == w.t ? nil : 2)
                                        .multilineTextAlignment(.leading)
                                }
                                Text(openId == w.t ? "收起" : "点开例句 · 易错 · 辨析")
                                    .font(.caption2).bold().foregroundColor(kTeal)
                            }
                        }.buttonStyle(.plain)
                        if openId == w.t {
                            if let e = w.ex { Text("例：\(e)").font(.caption).foregroundColor(.secondary) }
                            if let c = w.col, !c.isEmpty { Text("搭配：\(c)").font(.caption).foregroundColor(.secondary) }
                            if let pit = w.pit, !pit.isEmpty { Text("易错：\(pit)").font(.caption).foregroundColor(.red) }
                            if let df = w.diff, !df.isEmpty {
                                Text("辨析：\(df)").font(.caption).foregroundColor(kTeal)
                            }
                        }
                    }.padding(.vertical, 2)
                }
                if shown.count >= ciyuLimit {
                    Button("加载更多（每页20条）") { ciyuLimit += 20 }.foregroundColor(kTeal).bold()
                }
                Color.clear.frame(height: 8).listRowBackground(Color.clear)
            }
        }.tightList()
        .navigationTitle("成语词语手册")
        .keyboardDone()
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
    @EnvironmentObject var theme: ThemeStore
    @EnvironmentObject var store: Store
    @State var entries: [SiyiluEntry] = []
    @State var failed = false
    @State var query = ""
    @State var subcat = "全部题型"
    var subcats: [String] { ["全部题型"] + Array(Set(entries.compactMap { $0.subcat })).filter { !$0.isEmpty }.sorted() }
    var shown: [SiyiluEntry] {
        let base = entries.filter {
            (subcat == "全部题型" || $0.subcat == subcat) &&
            (query.isEmpty || $0.key.contains(query) || ($0.method ?? "").contains(query) || ($0.subcat ?? "").contains(query))
        }
        return Array(base.prefix(80))
    }
    var body: some View {
        VStack(spacing: 0) {
            TextField("搜题型 / 方法", text: $query).textFieldStyle(.roundedBorder).padding()
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(subcats, id: \.self) { t in
                        Button(t) { subcat = t }
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(subcat == t ? kTeal : Color(.secondarySystemBackground))
                            .foregroundColor(subcat == t ? .white : .primary)
                            .cornerRadius(16)
                    }
                }.padding(.horizontal).padding(.bottom, 8)
            }
            List {
                if entries.isEmpty {
                    Text(failed ? "加载失败，首次需联网" : "加载思路库…").foregroundColor(.secondary)
                    if failed { Button("重试") { Task { await load() } } }
                } else {
                    Text("思路短卡：按题型分类，一张只记一种方法+一个易错点。共 \(entries.count) 条，显示 \(shown.count) 条")
                        .font(.caption).foregroundColor(.secondary)
                }
                ForEach(shown) { e in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(e.key).font(.subheadline).lineLimit(3)
                        if let m = e.method { Text("思路：\(m)").font(.caption).foregroundColor(kTeal) }
                        if let t = e.trap { Text("易错：\(t)").font(.caption).foregroundColor(.red) }
                        Text("\(e.subcat ?? "") \(e.lesson ?? "")").font(.caption2).foregroundColor(.secondary)
                    }.padding(.vertical, 2)
                }
            }
        }.tightList()
        .navigationTitle("解题思路库")
        .keyboardDone()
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

// v60 每日范文:真题28+官方12逐日交替,北京时间确定性选卡,三端同算法
struct DailyRubric: Codable { let name: String; let max: Double; let desc: String }
struct DailyCard: Codable, Identifiable {
    var id: String { cardId }
    let cardId: String; let essayId: String; let kind: String?
    let title: String; let short: String; let source: String; let prompt: String
    let materialAnchor: String; let thesis: String; let subPoints: [String]
    let scoringPoints: [String]; let normWords: [String]; let modelIdea: String
    let task: String; let checklist: [String]; let selfRubric: [DailyRubric]
    let hasFull: Bool; let note: String; let url: String?
}
struct DailyEssayFile: Codable { let version: String; let cards: [DailyCard] }
// 旧缓存 daily-essays 可能无 url 字段,官方卡原文链接内嵌兜底(抄 data/daily-essays-v1.json)
let kOfficialEssayURLFallback: [String: String] = [
    "OF-01": "http://www.gzdis.gov.cn/ttxw/202511/t20251115_88947896.html",
    "OF-02": "https://www.qstheory.cn/20250914/9669bf3b613745d7a38270f7e3028ebe/c.html",
    "OF-03": "https://www.suiyangqu.gov.cn/xzjdxxgk/bgmz/fdzdgknr16/xwfb15/content_219463",
    "OF-04": "http://henan.people.cn/n2/2025/1020/c351638-41384680.html",
    "OF-05": "https://xfb.cq.gov.cn/zwxx_219/tt/202509/t20250918_15021463.html",
    "OF-06": "http://www.china.org.cn/2026-03/19/content_118384399.shtml",
    "OF-07": "http://www.china.org.cn/2026-03/19/content_118384399.shtml",
    "OF-08": "https://fgw.jiyuan.gov.cn/yz_ztzl/t996509.html",
    "OF-09": "https://fgw.jiyuan.gov.cn/yz_ztzl/t996509.html",
    "OF-10": "https://jsjxy.hist.edu.cn/info/10482/88428.htm",
    "OF-11": "http://www.gzdis.gov.cn/ttxw/202511/t20251115_88947896.html",
    "OF-12": "http://henan.people.cn/n2/2025/1020/c351638-41384680.html",
]
struct DailyEssayState: Codable {
    var cardId: String = ""; var seen: Double = 0; var imitated: Double = 0
    var chars: Int = 0; var checks: [Bool] = []; var rubric: [Double?] = []
    var text: String = ""; var updatedAt: Double = 0
}
func beijingDay(offset: Int = 0) -> (days: Int, key: String) {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
    let d = Date().addingTimeInterval(Double(offset) * 86400)
    let c = cal.dateComponents([.year, .month, .day], from: d)
    let y = c.year ?? 1970, m = c.month ?? 1, dd = c.day ?? 1
    // civil-from-days inverse (Howard Hinnant), 与网页 Date.UTC 天数一致
    let yy = m <= 2 ? y - 1 : y
    let era = (yy >= 0 ? yy : yy - 399) / 400
    let yoe = yy - era * 400
    let mp = (m + 9) % 12
    let doy = (153 * mp + 2) / 5 + dd - 1
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
    let days = era * 146097 + doe - 719468
    return (days, String(format: "%04d-%02d-%02d", y, m, dd))
}
func dailyEssayPick(_ cards: [DailyCard], days: Int) -> DailyCard? {
    let trues = cards.filter { $0.kind != "official" }
    let offs = cards.filter { $0.kind == "official" }
    if days % 2 == 0 || offs.isEmpty {
        guard !trues.isEmpty else { return nil }
        return trues[((days / 2) * 11 + 5) % trues.count]
    }
    return offs[(((days - 1) / 2) * 5 + 1) % offs.count]
}

struct EssayView: View {
    @EnvironmentObject var store: Store
    @State var entries: [EssayEntry] = []
    @State var loading = true
    @State var loadFailed = false
    @State var search = ""
    var cats: [(String, Int)] {
        var m: [String: Int] = [:]
        for e in entries { m[e.cat ?? "其他", default: 0] += 1}
        return m.sorted { $0.value > $1.value}.map { ($0.key, $0.value)}
    }
    // 今日带练:顺序第一个未过关申论课,没有则 L13 归纳概括(审题四步+加工+六类辨析都在带练链里)
    private var todayLesson: Lesson? {
        lessonSequence().first { $0.mod == "申论" && !store.isRoundPassed($0.id)}
        ?? kLessons.first { $0.id == "L13"}
    }
    private var liuleiRecordText: String {
        if let ll = store.teach5.liulei, ll.attempts > 0 {
            return "已练 \(ll.attempts) 次 · 对 \(ll.correct) 次"
        }
        return "问题/原因/对策/成效/影响/做法,先分清再找点"
    }
    private func entryFor(_ due: EssayDue) -> EssayEntry {
        entries.first { $0.id == due.id}
        ?? EssayEntry(id: due.id, title: due.title, type: nil, cat: nil, mins: nil, max: nil)
    }
    private func recallLabel(_ due: EssayDue) -> String {
        let st = store.essayDraftRecs[due.id]?.state ?? due.draftState ?? "todo"
        if st == "written" { return "二稿待批改"}
        if st == "graded" || due.draftState == "stranger" { return "陌生复测"}
        return "写二稿"
    }
    var body: some View {
        NavigationStack {
            List {
                // ① 私教轻量首屏:今日带练 / 能力诊断(一个动作) / 二稿召回;题库范文退辅助区
                Section(header: Text("申论私教 · 今日")) {
                    if let l = todayLesson {
                        // D1 今日带练直达审题四步(segment=essay),选课仍按未过关顺序
                        NavigationLink(destination: CoachView(lesson: l, segment: "essay").environmentObject(store)) {
                            VStack(alignment:.leading, spacing: 4) {
                                Text("▶ 今日带练:\(l.id) \(l.title)")
                                .font(.subheadline.bold()).foregroundColor(kTeal)
                                Text("审题四步 → 六类辨析 → 材料加工 → 初写 → 查漏 → 二次重写,限定与要点写作时常驻。")
                                .font(.caption).foregroundColor(.secondary)
                            }.padding(.vertical, 2).contentShape(Rectangle())
                        }
                    }
                    diagnosisRow
                    if let l = todayLesson {
                        // D1 六类辨析首屏直达(segment=liulei),紧凑一行带已有记录数
                        NavigationLink(destination: CoachView(lesson: l, segment: "liulei").environmentObject(store)) {
                            HStack(spacing: 8) {
                                Text("六类辨析短训").font(.subheadline.bold()).foregroundColor(kTeal)
                                Text(liuleiRecordText).font(.caption).foregroundColor(.secondary).lineLimit(1)
                                Spacer()
                            }.padding(.vertical, 2).contentShape(Rectangle())
                        }
                    }
                }
                Section(header: Text("二稿召回")) {
                    if store.essayDueToday.isEmpty {
                        // D1 空态可点:未到期点进下一篇;无队列去写第一篇(题单第一题)
                        if let next = store.essayDueSorted.first {
                            NavigationLink(destination: EssayDetailView(entry: entryFor(next))) {
                                VStack(alignment:.leading, spacing: 3) {
                                    Text("今天无到期二稿。下一篇 \(next.due) 到期 ›")
                                    .font(.subheadline).foregroundColor(.secondary)
                                    Text(next.title).font(.caption).foregroundColor(kTeal).lineLimit(1)
                                }.padding(.vertical, 2).contentShape(Rectangle())
                            }
                        } else if let first = entries.first {
                            NavigationLink(destination: EssayDetailView(entry: first)) {
                                VStack(alignment:.leading, spacing: 3) {
                                    Text("暂无二稿队列:写一篇并批改/存一稿后,明天自动召回改二稿。")
                                    .font(.subheadline).foregroundColor(.secondary)
                                    Text("去写第一篇 ›").font(.subheadline.bold()).foregroundColor(kTeal)
                                }.padding(.vertical, 2).contentShape(Rectangle())
                            }
                        } else {
                            NavigationLink(destination: EssayListView(cat: "概括问题", entries: entries)) {
                                VStack(alignment:.leading, spacing: 3) {
                                    Text("暂无二稿队列:写一篇并批改/存一稿后,明天自动召回改二稿。")
                                    .font(.subheadline).foregroundColor(.secondary)
                                    Text("去写第一篇 ›").font(.subheadline.bold()).foregroundColor(kTeal)
                                }.padding(.vertical, 2).contentShape(Rectangle())
                            }
                        }
                    }
                    ForEach(store.essayDueToday) { due in
                        NavigationLink(destination: EssayDetailView(entry: entryFor(due))) {
                            VStack(alignment:.leading, spacing: 3) {
                                HStack(spacing: 8) {
                                    StatusBadge(text: recallLabel(due),
                                    color: recallLabel(due) == "陌生复测" ? .orange : .red)
                                    Text(due.title).font(.subheadline.bold())
                                    .foregroundColor(.primary).lineLimit(1)
                                }
                                Text("到期 \(due.due) · 第\(due.step + 1)档\((due.weakTags ?? []).isEmpty ? "" : " · 弱项:" + (due.weakTags ?? []).joined(separator: "、"))")
                                .font(.caption).foregroundColor(.secondary).lineLimit(1)
                            }.padding(.vertical, 2).contentShape(Rectangle())
                        }
                    }
                }
                evidenceLedgerSection
                // 辅助区:每日范文 / 教程 / 搜索 / 真题分类(退到首屏之后,不抢主路径)
                Section(header: Text("辅助 · 每日范文与教程")) {
                    DailyEssayHomeCard()
                    NavigationLink(destination: ShenlunTutorialView()) {
                        Label("申论弱项教程（8节）", systemImage: "pencil.and.list.clipboard")
                    }
                }
                Section(header: Text("辅助 · 真题库（共 \(entries.count) 道）")) {
                if loading {
                    HStack(spacing: 10) { ProgressView(); Text("加载申论索引…").foregroundColor(.secondary)}
                } else if loadFailed {
                    VStack(alignment:.leading, spacing: 8) {
                        Text("申论索引加载失败，首次需联网").foregroundColor(.secondary)
                        Button("重试") { Task { await load(force: true)}}
                        .font(.subheadline.bold()).foregroundColor(kTeal)
                    }
                } else {
                    TextField("筛选：年份 / 地区 / 关键词，如 2025 河南", text: $search)
                    .textFieldStyle(.roundedBorder)
                    .padding(.vertical, 2)
                    if !search.isEmpty {
                        let toks = search.split(whereSeparator: { $0.isWhitespace}).map(String.init)
                        let hits = entries.filter { e in toks.allSatisfy { (e.title + (e.type ?? "") + (e.cat ?? "")).contains($0)}}
                        Text("筛选结果 \(hits.count) 道").font(.caption).foregroundColor(.secondary)
                        ForEach(Array(hits.prefix(30))) { e in
                            NavigationLink(destination: EssayDetailView(entry: e)) {
                                essayRowText(e)
                            }
                        }
                    }
                    ForEach([("归纳概括","圈词分条，前置词拼字",["概括举措","概括综合","概括成效","概括问题","概括原因"]),
                    ("综合分析","表态理由对策，词句拆本义",["词句理解","分析综合","原因分析","启示分析","看法评价","变化分析","关系分析"]),
                    ("对策建议","问题对策一一对应",["对策建议","提出对策"]),
                    ("贯彻执行","文种骨架，对象语气",["发言讲话","贯彻其他","宣传简报","汇报报告","书信类","方案计划","通知公告"]),
                    ("文章写作","立意分论点，材料论证",["大作文","短评评论","评论短文"])], id: \.0) { g in
                        DisclosureGroup("\(g.0) · \(g.1)") {
                        ForEach(g.2, id: \.self) { cat in
                            let n = entries.filter { ($0.cat ?? "") == cat}.count
                            if n > 0 {
                                NavigationLink(destination: EssayListView(cat: cat, entries: entries.filter { ($0.cat ?? "其他") == cat})) {
                                    HStack { Text(cat); Spacer(); Text("\(n)道").foregroundColor(.secondary)}
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .tightList()
        .navigationTitle("申论")
        .keyboardDone()
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.visible, for:.navigationBar)
        .task { await load()}
    }
}
// 能力诊断:一句错因 + 一个动作按钮(不做看板/雷达图)
@ViewBuilder private var diagnosisRow: some View {
    let d = store.essayDiagnosis()
    VStack(alignment:.leading, spacing: 6) {
        Text("能力诊断").font(.caption.bold()).foregroundColor(kTeal)
        Text(d.cause).font(.subheadline)
        diagnosisAction(d)
        Text("批改边界:AI 只查漏、逐采分点核对,不判官方分、不代写;引用逐字校验,找不到标低置信。")
        .font(.caption).foregroundColor(.secondary)
    }.padding(.vertical, 2)
}
@ViewBuilder private func diagnosisAction(_ d: (cause: String, action: String, kind: String)) -> some View {
    if d.kind.hasPrefix("essay:") {
        let eid = String(d.kind.dropFirst("essay:".count))
        let due = store.essayDue.first { $0.id == eid}
        NavigationLink(destination: EssayDetailView(entry: due.map { entryFor($0)}
        ?? EssayEntry(id: eid, title: eid, type: nil, cat: nil, mins: nil, max: nil))) {
            Text(d.action + " ›").font(.subheadline.bold()).foregroundColor(kTeal)
        }
    } else if d.kind.hasPrefix("coach:") {
        // D1 coach:<课id>:<segment>,segment 缺省时旧行为(从头/续学)
        let parts = d.kind.split(separator: ":").map(String.init)
        let lid = parts.count > 1 ? parts[1] : ""
        let segment = parts.count > 2 ? parts[2] : nil
        if let l = kLessons.first(where: { $0.id == lid}) {
            NavigationLink(destination: CoachView(lesson: l, segment: segment).environmentObject(store)) {
                Text(d.action + " ›").font(.subheadline.bold()).foregroundColor(kTeal)
            }
        }
    } else {
        NavigationLink(destination: EssayListView(
        cat: "概括问题",
        entries: entries.filter { ($0.cat ?? "") == "概括问题"}.isEmpty
        ? entries: entries.filter { ($0.cat ?? "") == "概括问题"})) {
            Text(d.action + " ›").font(.subheadline.bold()).foregroundColor(kTeal)
        }
    }
}
// 证据账本跨题汇总:逐采分点状态计数 + 最近漏点(点回原题);unknown 单列异常不算漏,
// hit/partial 但引用在作答中逐字找不到的计低置信,不冒充确定命中。
@ViewBuilder private var evidenceLedgerSection: some View {
    let ledger = essayEvidenceLedger(store)
    Section(header: Text("证据账本 · 逐采分点")) {
        if ledger.total == 0 {
            Text("还没有批改记录。批改后这里按采分点汇总命中/漏点,每条结论可回原题看引用。")
            .font(.subheadline).foregroundColor(.secondary)
        } else {
            HStack(spacing: 8) {
                StatusBadge(text: "命中 \(ledger.hit)", color:.green)
                StatusBadge(text: "部分 \(ledger.partial)", color:.orange)
                StatusBadge(text: "漏点 \(ledger.miss)", color:.red)
                if ledger.unknown > 0 { StatusBadge(text: "未核对 \(ledger.unknown)", color:.secondary)}
                    if ledger.lowConfidence > 0 {
                        StatusBadge(text: "低置信 \(ledger.lowConfidence)", color:.orange)
                    }
                    Spacer()
                }.padding(.vertical, 2)
                ForEach(Array(ledger.recentMiss.prefix(5).enumerated()), id: \.offset) { _, m in
                    NavigationLink(destination: EssayDetailView(entry:
                    entries.first { $0.id == m.essayId}
                    ?? EssayEntry(id: m.essayId, title: m.title, type: nil,
                    cat: nil, mins: nil, max: nil))) {
                        VStack(alignment:.leading, spacing: 2) {
                            Text("漏点:\(m.point)").font(.subheadline).lineLimit(2)
                            Text("\(m.title)\(m.fix.isEmpty ? "" : " · 补法:" + m.fix)")
                            .font(.caption).foregroundColor(.secondary).lineLimit(2)
                        }.padding(.vertical, 2).contentShape(Rectangle())
                    }
                }
            }
        }
    }
    private func essayRowText(_ e: EssayEntry) -> some View {
        VStack(alignment:.leading, spacing: 3) {
            Text(e.title).font(.subheadline).lineLimit(2)
            HStack(spacing: 6) {
                Text("\(e.type ?? "") · \(e.mins ?? 0) 分钟 · \(e.max ?? 0) 分")
                .font(.caption).foregroundColor(.secondary)
                if let due = store.essayDue.first(where: { $0.id == e.id}) {
                    StatusBadge(text: "\(recallLabel(due)) · \(due.due)",
                    color: nativeDayString(due.due) <= todayString() ? .red : .orange)
                } else if let rec = store.essayDraftRecs[e.id] {
                    StatusBadge(text: rec.state == "graded" ? "二稿已批改"
                    : (rec.state == "written" ? "二稿待批改" : "待写二稿"),
                    color:.secondary)
                }
            }
        }.padding(.vertical, 2)
    }
    func load(force: Bool = false) async {
        guard entries.isEmpty || force else { loading = false; return}
        loading = true; loadFailed = false
        if let data = try? await store.fetchData("essays-index.json"),
        let idx = try? JSONDecoder().decode(EssayIndex.self, from: data),!idx.entries.isEmpty {
            entries = idx.entries
        } else { loadFailed = true}
        loading = false
    }
}

// 证据账本聚合(纯只读):引用逐字校验在作答原文里找,找不到降为低置信,不渲染确定结论
struct EssayLedgerMiss { let essayId: String; let title: String; let point: String; let fix: String}
struct EssayLedger {
    var hit = 0; var partial = 0; var miss = 0; var unknown = 0; var lowConfidence = 0
    var recentMiss: [EssayLedgerMiss] = []
    var total: Int { hit + partial + miss + unknown}
}
func normalizedEvidence(_ s: String) -> String {
    let drop = CharacterSet.whitespacesAndNewlines
    .union(CharacterSet(charactersIn: "，。；：、,.!?;:\"'“”‘’()（）《》-—…·"))
    return s.unicodeScalars.filter {!drop.contains($0)}.map(String.init).joined()
}
func evidenceVerified(_ evidence: String, in text: String) -> Bool {
    let e = normalizedEvidence(evidence)
    guard e.count >= 4,!text.isEmpty else { return false}
    if evidence.contains("未写") || evidence.contains("未逐条") { return false}
    return normalizedEvidence(text).contains(e)
}
func essayEvidenceLedger(_ store: Store) -> EssayLedger {
    var out = EssayLedger()
    let sorted = store.essayGrades.sorted { ($0.value.updatedAt ?? 0) > ($1.value.updatedAt ?? 0)}
    for (eid, g) in sorted {
        let rec = store.essayDraftRecs[eid]
        let answer = (rec?.state == "graded" ? rec?.draft2 : rec?.draft1)
        ?? store.localEssayDrafts[eid] ?? ""
        for pc in g.pointsCheck ?? [] {
            switch pc.status {
                case "hit":
                if evidenceVerified(pc.evidence, in: answer) { out.hit += 1}
                else { out.lowConfidence += 1; out.partial += 1}
                case "partial":
                out.partial += 1
                if !evidenceVerified(pc.evidence, in: answer) { out.lowConfidence += 1}
                case "miss":
                out.miss += 1
                if out.recentMiss.count < 8 {
                    out.recentMiss.append(EssayLedgerMiss(
                    essayId: eid,
                    title: store.essayDue.first { $0.id == eid}?.title ?? eid,
                    point: pc.point, fix: pc.fix))
                }
                default:
                out.unknown += 1
            }
        }
    }
    return out
}

struct DailyEssayHomeCard: View {
    @EnvironmentObject var store: Store
    @State var card: DailyCard? = nil
    @State var dayKey = ""
    var body: some View {
        Group {
            if let card = card {
                // 整卡唯一点击:卡内无任何内链/按钮,整块区域都是这一个 NavigationLink
                NavigationLink(destination: DailyEssayDetailView(card: card, dayKey: dayKey).environmentObject(store)) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("每日范文").font(.subheadline).bold().foregroundColor(kTeal).lineLimit(1)
                        Text(card.short.isEmpty ? card.title : card.short).font(.subheadline)
                            .foregroundColor(.primary).lineLimit(2)
                            .frame(height: 40, alignment: .topLeading)
                        Text(card.thesis).font(.caption).foregroundColor(.secondary).lineLimit(2)
                            .frame(height: 32, alignment: .topLeading)
                        Text(statusText.isEmpty ? "点开看范文 ›" : "\(statusText) · 点开看范文 ›")
                            .font(.caption).foregroundColor(kTeal).lineLimit(1)
                    }.padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
            } else {
                Text("每日范文加载中…").font(.caption).foregroundColor(.secondary).padding(12)
            }
        }.task { await load() }
    }
    var statusText: String {
        let st = store.dailyEssay[dayKey]
        if (st?.imitated ?? 0) > 0 { return "✓已仿写" }
        if (st?.seen ?? 0) > 0 { return "✓已看" }
        return ""
    }
    func load() async {
        guard card == nil else { return }
        let today = beijingDay()
        dayKey = today.key
        if let data = try? await store.fetchData("daily-essays-v1.json"),
           let file = try? JSONDecoder().decode(DailyEssayFile.self, from: data) {
            card = dailyEssayPick(file.cards, days: today.days)
        }
    }
}

struct DailyEssayDetailView: View {
    @EnvironmentObject var store: Store
    let card: DailyCard
    let dayKey: String
    @State var text = ""
    @State var checks: [Bool] = []
    @State var rubricText: [String] = []
    @State var note = ""
    @State var history: [(String, DailyCard)] = []
    @State var entry: EssayEntry? = nil
    @State var fullText: String? = nil
    @State var safariURL: IdentifiableURL? = nil
    var state: DailyEssayState { store.dailyEssay[dayKey] ?? DailyEssayState(cardId: card.cardId) }
    // 旧缓存无 url 时用内嵌兜底表
    var officialURL: URL? {
        if let u = card.url, !u.isEmpty, let url = URL(string: u) { return url }
        if let u = kOfficialEssayURLFallback[card.cardId] { return URL(string: u) }
        return nil
    }
    var body: some View {
        List {
            Section(header: Text("每日范文 · \(dayKey)")) {
                Text(card.title).font(.headline)
                Text(card.source).font(.caption).foregroundColor(.secondary)
                if state.imitated > 0 { Text("✓ 已仿写").foregroundColor(.green) }
                else if state.seen > 0 { Text("✓ 已看").foregroundColor(.secondary) }
            }
            // 先全文,后拆解
            Section(header: Text("范文全文")) {
                if card.kind == "official" {
                    if let url = officialURL {
                        // 官方原文应用内打开(SFSafari sheet,不裸跳系统Safari;http官方站实测https不通,保留原址并明示)
                        Button { safariURL = IdentifiableURL(url: url) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(card.short.isEmpty ? card.title : card.short)
                                    .font(.subheadline).bold().foregroundColor(.primary)
                                Text(card.source).font(.caption).foregroundColor(.secondary)
                                Text("官方原文 · 点整卡在应用内打开（官方站原文）↗").font(.caption).bold().foregroundColor(kTeal)
                            }.padding(.vertical, 4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    } else {
                        Text("官方文本 · 原文链接缺失,只做拆解＋短摘录").font(.caption).foregroundColor(.secondary)
                    }
                } else if let ft = fullText {
                    Text(ft).font(.subheadline).lineSpacing(4)
                } else if let entry = entry {
                    NavigationLink(destination: EssayDetailView(entry: entry)) {
                        Text("看范文全文（进原题）›").bold().foregroundColor(kTeal)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                } else {
                    Text("范文全文加载中…").font(.caption).foregroundColor(.secondary)
                }
            }
            Section(header: Text("拆解（AI辅助，非官方范文）")) {
                Text("题目：\(card.prompt)")
                Text("立意：\(card.thesis)")
                ForEach(card.subPoints, id: \.self) { Text("分论点：\($0)") }
                ForEach(card.scoringPoints, id: \.self) { Text("采分点：\($0)").font(.subheadline) }
                Text("范文思路：\(card.modelIdea)")
                Text("3个规范词：\(card.normWords.joined(separator: " · "))")
                Text(card.note).font(.caption).foregroundColor(.secondary)
            }
            Section(header: Text("最近7天回看")) {
                ForEach(history, id: \.0) { h in
                    NavigationLink(destination: DailyEssayDetailView(card: h.1, dayKey: h.0).environmentObject(store)) {
                        HStack {
                            Text(h.0).font(.caption).foregroundColor(.secondary)
                            Text(h.1.title).font(.subheadline).lineLimit(1)
                            Spacer()
                            Text(statusOf(h.0)).font(.caption).foregroundColor(.secondary)
                        }
                    }
                }
            }
            // 仿写放文末(全文→拆解→回看→仿写)
            Section(header: Text("10分钟仿写（≥80字或勾满要素清单）")) {
                Text(card.task).font(.subheadline)
                TextEditor(text: $text).frame(minHeight: 120)
                Text("\(text.filter { !$0.isWhitespace }.count) 字（下限 80 字）").font(.caption).foregroundColor(.secondary)
                ForEach(Array(card.checklist.enumerated()), id: \.offset) { i, item in
                    Toggle(item, isOn: Binding(get: { i < checks.count && checks[i] },
                        set: { v in while checks.count <= i { checks.append(false) }; checks[i] = v }))
                }
                ForEach(Array(card.selfRubric.enumerated()), id: \.offset) { i, r in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(r.name); Text(r.desc).font(.caption).foregroundColor(.secondary)
                        }
                        Spacer()
                        TextField("自评", text: Binding(get: { i < rubricText.count ? rubricText[i] : "" },
                            set: { v in while rubricText.count <= i { rubricText.append("") }; rubricText[i] = v }))
                            .keyboardType(.decimalPad).frame(width: 56).multilineTextAlignment(.trailing)
                        Text("/ \(Int(r.max)) 分").font(.caption).foregroundColor(.secondary)
                    }
                }
                if !note.isEmpty { Text(note).font(.caption).foregroundColor(.orange) }
                HStack {
                    Button("标记已看") { mark(seenOnly: true) }
                    Spacer()
                    Button("标记已仿写") { mark(seenOnly: false) }.bold()
                }
            }
        }.tightList()
        .hideTabBar()
        .navigationTitle("每日范文")
        .keyboardDone()
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $safariURL) { item in SafariSheet(url: item.url).ignoresSafeArea() }
        .task { await setup() }
    }
    func statusOf(_ key: String) -> String {
        let st = store.dailyEssay[key]
        if (st?.imitated ?? 0) > 0 { return "已仿写" }
        if (st?.seen ?? 0) > 0 { return "已看" }
        return "未看"
    }
    func setup() async {
        let st = state
        text = st.text; checks = st.checks
        rubricText = st.rubric.map { $0.map { String($0) } ?? "" }
        if let data = try? await store.fetchData("daily-essays-v1.json"),
           let file = try? JSONDecoder().decode(DailyEssayFile.self, from: data) {
            history = (1...7).compactMap { i in
                let d = beijingDay(offset: -i)
                return dailyEssayPick(file.cards, days: d.days).map { (d.key, $0) }
            }
        }
        if !card.essayId.isEmpty,
           let data = try? await store.fetchData("essays-index.json"),
           let idx = try? JSONDecoder().decode(EssayIndex.self, from: data) {
            entry = idx.entries.first { $0.id == card.essayId }
        }
        if !card.essayId.isEmpty {
            for file in ["essay-fulltexts-1.json", "essay-fulltexts-2.json"] {
                if let d = try? await store.fetchData(file),
                   let ff = try? JSONDecoder().decode(EssayFullFile.self, from: d),
                   let item = ff.items[card.essayId] {
                    fullText = item.full ?? [item.q1, item.q2].compactMap { $0 }.joined(separator: "\n\n")
                    break
                }
            }
        }
    }
    func mark(seenOnly: Bool) {
        var st = state
        st.cardId = card.cardId
        st.text = text
        st.chars = text.filter { !$0.isWhitespace }.count
        st.checks = checks
        st.rubric = rubricText.map { Double($0) }
        st.updatedAt = Date().timeIntervalSince1970 * 1000
        if seenOnly {
            if st.seen == 0 { st.seen = st.updatedAt }
            note = "已标记已看。"
        } else {
            let allChecked = checks.count >= 6 && checks.allSatisfy { $0 }
            if st.chars < 80 && !allChecked {
                note = "打卡≠学会：先仿写≥80字（当前\(st.chars)字），或勾满6项要素清单，才能标记已仿写。"
                store.dailyEssay[dayKey] = st; store.saveAll(); return
            }
            st.imitated = st.updatedAt
            if st.seen == 0 { st.seen = st.updatedAt }
            note = "已标记已仿写。"
        }
        store.dailyEssay[dayKey] = st
        store.saveAll()
    }
}

struct EssayListView: View {
    @EnvironmentObject var store: Store
    let cat: String
    let entries: [EssayEntry]
    @State var query = ""
    @State var limit = 50
    var shown: [EssayEntry] {
        // 多维筛选：空格分词，年份/地区/关键词都要命中标题/题型/分类
        let tokens = query.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        if tokens.isEmpty { return entries }
        return entries.filter { e in
            let hay = e.title + " " + (e.type ?? "") + " " + (e.cat ?? "")
            return tokens.allSatisfy { hay.contains($0) }
        }
    }
    var body: some View {
        List {
            if shown.isEmpty {
                CompactEmptyView(text: "没有符合筛选的题,换个年份/地区/关键词试试。")
            }
            ForEach(Array(shown.prefix(limit))) { e in
                NavigationLink(destination: EssayDetailView(entry: e)) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(e.title).font(.subheadline).lineLimit(2)
                        HStack(spacing: 6) {
                            Text("\(e.type ?? "") · \(e.mins ?? 0) 分钟 · \(e.max ?? 0) 分")
                                .font(.caption).foregroundColor(.secondary)
                            if let due = store.essayDue.first(where: { $0.id == e.id }) {
                                StatusBadge(text: "二稿召回 \(due.due)",
                                            color: nativeDayString(due.due) <= todayString() ? .red : .orange)
                            } else if store.essayDraftRecs[e.id]?.state == "graded" {
                                StatusBadge(text: "二稿已批改", color: .secondary)
                            }
                        }
                    }.padding(.vertical, 2)
                }
            }
            if shown.count > limit {
                Button("显示更多（已显示 \(limit)/\(shown.count)）") { limit += 50 }
                    .foregroundColor(kTeal)
            }
        }.tightList()
        .navigationTitle(cat)
        .navigationBarTitleDisplayMode(.inline)
        .hideTabBar()
        .searchable(text: $query, prompt: "年份 / 地区 / 关键词，如 2025 河南")
    }
}

struct MineView: View {
    @EnvironmentObject var theme: ThemeStore
    @EnvironmentObject var store: Store
    @State private var sbKeyInput = ""
    @State private var dsKeyInput = ""
    @State private var keyHint = ""
    @State private var showSettings = false
    @State private var syncCodeInput = ""
    @State private var syncSharedInput = false
    @State private var cacheHint = ""
    private func mineStat(_ v: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(v).font(.headline).foregroundColor(kTeal)
            Text(label).font(.caption).foregroundColor(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
         .padding(.vertical, 6)
    }
    var body: some View {
        NavigationStack {
            List {
                Section(header: Text("学习概览")) {
                    HStack(spacing: 10) {
                        mineStat("\(store.roundPassedCount)/\(kLessons.count) 课", "已过关 · 红标 \(store.redSpotCount)")
                        mineStat("\(store.reviewDue.count) 道", "今天到期复测")
                        mineStat("\(store.wrong.count) 道", "错题本")
                    }
                    HStack(spacing: 10) {
                        mineStat("\(store.doneCount) 题", "累计已做")
                        mineStat("\(store.checkins.count) 天", "累计打卡")
                        mineStat("\(store.fav.count) 条", "收藏与笔记")
                    }
                    Text(store.reviewDue.isEmpty ? "今天没有到期复测，继续当前微课一课即可。" : "先清到期复测，再继续当前微课。")
                        .font(.caption).foregroundColor(.secondary)
                }
                Section {
                    NavigationLink(destination: WrongCategoryView().environmentObject(store)) {
                        HStack { Label("错题本", systemImage: "xmark.circle"); Spacer()
                            Text("\(store.wrong.count) 道").foregroundColor(.secondary) }
                    }
                    NavigationLink(destination: FavListView().environmentObject(store)) {
                        HStack { Label("收藏与笔记", systemImage: "star"); Spacer()
                            Text("\(store.fav.count)").foregroundColor(.secondary) }
                    }
                    NavigationLink(destination: MockListView().environmentObject(store)) {
                        HStack { Label("模拟考试与成绩趋势", systemImage: "timer"); Spacer()
                            Text(store.mockHistory.last.map { "\($0.score)/\($0.total)" } ?? "未考")
                                .foregroundColor(.secondary) }
                    }
                }
                Section {
                    NavigationLink(destination: LearningProgressView().environmentObject(store)) {
                        HStack { Label("学习进度", systemImage: "chart.bar"); Spacer()
                            Text("已过关 \(store.roundPassedCount)/\(kLessons.count) 课 · 红标 \(store.redSpotCount)")
                                .foregroundColor(.secondary) }
                    }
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
                    HStack { Text("本机同步码"); Spacer()
                        Text(store.syncCode).foregroundColor(kTeal).font(.subheadline).bold() }
                    HStack { Text("云端行"); Spacer()
                        Text(store.syncRowId).foregroundColor(.secondary).font(.caption) }
                    TextField("改同步码（4-32位大写字母/数字/连字符）", text: $syncCodeInput)
                        .autocapitalization(.allCharacters).disableAutocorrection(true)
                    Toggle("共行互通（与网页/其他设备同码共享）", isOn: $syncSharedInput)
                    Button("保存同步码") {
                        let code = syncCodeInput.isEmpty ? store.syncCode : syncCodeInput
                        keyHint = store.setSyncCode(code, shared: syncSharedInput)
                            ? "同步码已保存，正在同步…" : "同步码格式不对：4-32位大写字母/数字/连字符。"
                        if !syncCodeInput.isEmpty { syncCodeInput = "" }
                    }.foregroundColor(kTeal)
                    Text("默认不勾共行：1个App1条云端记录（kaogong-ios-同步码），每台隔离；勾选共行才走 kaogong-shared-同步码 与网页互通。题库说明：行测39276道，河南标注59道（覆盖有限、已标注不冒充全覆盖）；申论索引3562条＋内置原创4道＝3566道。")
                        .font(.caption).foregroundColor(.secondary)
                    Text("题库审核（只读）").font(.subheadline).bold()
                    Text("\(store.qualityAudit.summary) · 题库版本 \(store.bankManifestInfo) · 事件账本 \(store.attemptEvents.count) 条 · FSRS 影子模式（只记录不改到期日） · schema v\(store.schemaVersion) · revision \(store.revision) · 冲突记录 \(store.syncConflicts.count)")
                        .font(.caption).foregroundColor(.secondary)
                    Button("刷新题库缓存") {
                        let n = store.clearBankCache()
                        cacheHint = "已清 \(n) 个缓存文件，正在重新拉取治理名单/题库版本（进度不受影响）。"
                        Task { // P0 设置刷新时更新 GATED 名单与 manifest 版本
                            await store.refreshQualityIndex(force: true)
                            await store.refreshBankManifest(force: true)
                            cacheHint = "已清 \(n) 个缓存文件，治理名单：\(store.qualityAudit.summary)。"
                        }
                    }.foregroundColor(kTeal)
                    Text(store.snapshotInfo).font(.caption).foregroundColor(.secondary)
                    Button("恢复最新同步前快照") {
                        cacheHint = store.restoreLatestSnapshot()
                            ? "已恢复最新同步前快照（恢复前状态已另存，可回滚）。"
                            : "暂无可用快照，或正在同步中。"
                    }.foregroundColor(kTeal)
                    if let lastConflict = store.syncConflicts.last {
                        Text("最近同步冲突/中止：\(lastConflict.note)")
                            .font(.caption).foregroundColor(.orange)
                    }
                    if !cacheHint.isEmpty {
                        Text(cacheHint).font(.caption).foregroundColor(.secondary)
                    }
                    if let e = store.saveError {
                        Text(e).foregroundColor(.red).font(.caption)
                    }
                    SecureField(store.syncKey.isEmpty ? "云同步已内置（一般不用填）" : "云同步已内置",
                                text: $sbKeyInput)
                        .autocapitalization(.none).disableAutocorrection(true)
                    HStack(spacing: 16) {
                        Button("保存 key（本机）") {
                            store.setSyncKey(sbKeyInput); sbKeyInput = ""
                            keyHint = store.syncKey.isEmpty ? "key 为空，未保存。" : "云同步已就绪。"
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
                    Text("原生版：66微课讲解+随堂测、模块刷题、模考、时政、申论全文写作+AI批改、收藏笔记、错题本、云同步。数据首次按需下载缓存，之后离线可用。")
                        .font(.caption).foregroundColor(.secondary)
                    }
                }
            }.tightList()
        .navigationTitle("我的")
        .keyboardDone()
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { syncSharedInput = store.syncShared }
            .toolbarBackground(.visible, for: .navigationBar)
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
            Section { Text(kFsrsNote).font(.caption).foregroundColor(.secondary) }
            if store.wrong.isEmpty {
                CompactEmptyView(text: "暂无错题。刷题答错自动进这里,先去分类刷一组。")
            }
            ForEach(cats, id: \.0) { cat in
                NavigationLink(destination: WrongListView(cat: cat.0).environmentObject(store)) {
                    HStack { Text(cat.0); Spacer()
                        Text("\(cat.1) 道").foregroundColor(.secondary) }
                }
            }
        }.tightList()
        .navigationTitle("错题本")
    }
}

struct WrongListView: View {
    @EnvironmentObject var store: Store
    let cat: String
    var redOnly: Bool = false // 学习进度错题入口:默认红标筛选(错>=2次)
    var shown: [WrongItem] {
        let base = cat == "全部错题" ? store.wrong : store.wrong.filter { $0.module == cat }
        return redOnly ? base.filter { $0.wrongCount >= 2 } : base
    }
    var body: some View {
        List {
            if shown.isEmpty {
                CompactEmptyView(text: redOnly
                    ? "暂无红标错题(错2次以上):去错题本看全部,或刷一组题保持手感。"
                    : "这一类暂无错题。")
                if redOnly {
                    NavigationLink(destination: WrongCategoryView().environmentObject(store)) {
                        Text("看全部错题 ›").font(.subheadline.bold()).foregroundColor(kTeal)
                    }
                }
            }
            ForEach(shown) { w in
                NavigationLink(destination: WrongDetailView(item: w)) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(noBreakPercent(w.stem.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression))).font(.subheadline).lineLimit(2)
                        Text("\(w.module) · 错 \(w.wrongCount) 次\(w.errTag.map { " · 错因:\(errName($0))" } ?? "")")
                            .font(.caption).foregroundColor(.secondary)
                    }
                }
            }.onDelete { idxs in
                for i in idxs { store.removeWrong(shown[i]) }
            }
        }.tightList()
        .navigationTitle(redOnly ? "错题本 · 红标" : cat)
        .navigationBarTitleDisplayMode(.inline)
        .hideTabBar()
    }
}

struct WrongDetailView: View {
    @EnvironmentObject var theme: ThemeStore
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
            VStack(alignment: .leading, spacing: 10) {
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
                     .cornerRadius(16)
                }
                if !item.explain.isEmpty {
                    Text("解析").font(.headline).foregroundColor(kTeal)
                    RichText(html: item.explain, font: .subheadline)
                }
                ErrTagRow(selected: Binding(
                    get: { store.wrong.first { $0.qid == item.qid }?.errTag },
                    set: { if let c = $0 { store.tagErr(qid: item.qid, code: c) } }))
                if let code = store.wrong.first(where: { $0.qid == item.qid })?.errTag {
                    Text(errAdvice(code)).font(.subheadline).foregroundColor(kTeal)
                        .frame(maxWidth: .infinity, alignment: .leading).padding()
                        .background(kTeal.opacity(0.12)).cornerRadius(16)
                    // v92 错因->训练动作映射,可点直达
                    if let act = kErrActions[code] {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("下一步训练：" + act.0).font(.subheadline.bold())
                            Text(act.1).font(.caption).foregroundColor(.secondary)
                            errActionLink(code)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding()
                         .background(Color(.secondarySystemBackground)).cornerRadius(16)
                    }
                }
                VariantButton(item: item)
                if let v = store.teach5.variant?[String(item.qid)] {
                    Text("上次变式:\(v)").font(.caption).foregroundColor(.secondary)
                }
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
                }.padding().background(Color(.secondarySystemBackground)).cornerRadius(16)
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
                            .background(kTeal).foregroundColor(.white).cornerRadius(16)
                    }
                }
            }.padding()
        }.hideTabBar()
        .navigationTitle("错题")
        .keyboardDone()
        .onAppear { store.markSeenAnswer(qid: item.qid) } // v90 看过解析标记
    }
    @ViewBuilder func errActionLink(_ code: String) -> some View {
        let lesson = item.kpId.flatMap { kp in kLessons.first { kpIdForLesson($0.id) == kp } }
        if ["ERR_CONCEPT", "ERR_STEP", "ERR_GUESS"].contains(code), let lesson = lesson {
            NavigationLink(destination: CoachView(lesson: lesson).environmentObject(store)) {
                Text("去补这课：\(lesson.id) \(lesson.title) ›")
                    .font(.subheadline.bold()).foregroundColor(kTeal)
            }
        } else if code == "ERR_TIME" {
            NavigationLink(destination: QuizView(catKey: "__daily__", title: "限时练 · 每日一练", count: 10).environmentObject(store)) {
                Text("限时练一组 ›").font(.subheadline.bold()).foregroundColor(kTeal)
            }
        } else if let cat = item.subcat ?? similarCat {
            NavigationLink(destination: QuizView(catKey: cat, title: "同类题 · \(cat)", count: 10).environmentObject(store)) {
                Text("练同类题 ›").font(.subheadline.bold()).foregroundColor(kTeal)
            }
        } else {
            Text("暂无法映射到同类题，先看解析补经验。")
                .font(.caption).foregroundColor(.secondary)
        }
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
    @EnvironmentObject var theme: ThemeStore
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
    @EnvironmentObject var theme: ThemeStore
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
                    .frame(minHeight: 120)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(.separator)))
                Text("笔记只存本机（同步时随收藏一起合并），在「我的 → 收藏与笔记」里查看。")
                    .font(.caption).foregroundColor(.secondary)
                Spacer()
            }
            .padding()
            .navigationTitle("我的笔记")
        .keyboardDone()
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
    @EnvironmentObject var theme: ThemeStore
    let title: String
    let questions: [QuizQ]
    var passLine: Int? = nil
    var onAnswer: ((QuizQ, Bool) -> Void)? = nil
    var onFinish: ((Int, Int) -> Void)? = nil
    var sessionKind: String? = nil // v45 会话缓冲回放方式
    var resumeKind: String? = nil  // teach5 暂停续学
    var resumeRef: String? = nil
    var hideExplain: Bool = false  // 独立验收无提示
    init(title: String, questions: [QuizQ], passLine: Int? = nil,
         onAnswer: ((QuizQ, Bool) -> Void)? = nil, onFinish: ((Int, Int) -> Void)? = nil,
         sessionKind: String? = nil, resumeKind: String? = nil, resumeRef: String? = nil,
         startIdx: Int = 0, startScore: Int = 0, hideExplain: Bool = false) {
        self.title = title; self.questions = questions; self.passLine = passLine
        self.onAnswer = onAnswer; self.onFinish = onFinish; self.sessionKind = sessionKind
        self.resumeKind = resumeKind; self.resumeRef = resumeRef; self.hideExplain = hideExplain
        _idx = State(initialValue: min(max(startIdx, 0), max(questions.count - 1, 0)))
        _score = State(initialValue: max(startScore, 0))
    }
    @EnvironmentObject var store: Store
    @Environment(\.presentationMode) var presentationMode
    @State private var idx = 0
    @State private var picked: Int? = nil
    @State private var score = 0
    @State private var finished = false
    @State private var reported = false
    // 答题中不写 store:改 @Published 会触发祖先 List 重建并弹回详情页,
    // 先缓冲,交卷/关闭时一次性落盘
    @State private var pending: [(String, QuizQ, Bool, Int)] = [] // 会话id+含每题秒数,逐题写会话文件防杀进程
    @State private var pendingErr: [Int: String] = [:]
    @State private var pickedErr: String? = nil
    @State private var startAt = Date()
    @State private var lastSecs = 0
    @State private var savedResumeIdx = -1

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if finished {
                    VStack(spacing: 14) {
                        Text("本组完成").font(.title).bold()
                        Text("\(score) / \(questions.count)").font(.largeTitle).bold().foregroundColor(kTeal)
                        if let p = passLine {
                            Text(score >= p ? "过关！（过关线 \(p) 分）" : "未过关（过关线 \(p) 分），回看讲解和错题解析再测。")
                                .foregroundColor(score >= p ? .green : .red)
                                .multilineTextAlignment(.center)
                        }
                        Text("错题已自动进错题本（「我的」里）。").font(.caption).foregroundColor(.secondary)
                    }.frame(maxWidth: .infinity).padding(.top, 24)
                } else if idx < questions.count {
                    let q = questions[idx]
                    HStack {
                        Text("\(idx + 1)/\(questions.count)").font(.caption).foregroundColor(.secondary)
                        Spacer()
                        Text(hideExplain ? "独立作答 · 交卷看结果" : "已对 \(score)")
                            .font(.caption).foregroundColor(kTeal)
                    }
                    SafeProgressBar(value: Double(idx + (picked == nil ? 0 : 1)), total: Double(max(questions.count, 1)))
                    if let mat = q.material, !mat.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("材料").font(.headline).foregroundColor(kTeal)
                            RichText(html: mat, font: .subheadline)
                        }.padding().background(Color(.secondarySystemBackground)).cornerRadius(16)
                    }
                    if isGatedQ(q.qid ?? q.key) {
                        Text("题库治理隔离题（C/D/争议）：只供刷题参考，不计过关/掌握/模考分。")
                            .font(.caption.bold()).foregroundColor(.orange)
                    } else if q.fallback == true {
                        Text("复测回退原题（看过答案）：本档不算独立掌握，答对只顺延明天。")
                            .font(.caption.bold()).foregroundColor(.orange)
                    } else if q.reviewKey != nil {
                        Text("独立复测新题：同知识点未见题，无提示作答。")
                            .font(.caption.bold()).foregroundColor(kTeal)
                    }
                    RichText(html: q.stem)
                    FavNoteBar(q: q)
                    ForEach(Array(q.options.enumerated()), id: \.offset) { i, opt in
                        Button(action: { pick(i) }) {
                            HStack(alignment: .top) {
                                Text(["A","B","C","D","E","F","G","H"][min(i, 7)]).bold()
                                RichText(html: opt)
                                Spacer()
                                if let p = picked, !hideExplain {
                                    if i == q.answer { Image(systemName: "checkmark.circle.fill").foregroundColor(.green) }
                                    else if i == p { Image(systemName: "xmark.circle.fill").foregroundColor(.red) }
                                }
                            }.padding().frame(maxWidth: .infinity, minHeight: 54, alignment: .leading).background(bg(i, q)).cornerRadius(14).foregroundColor(.primary)
                        }.disabled(picked != nil)
                    }
                    if picked != nil {
                        if hideExplain {
                            Text("已选,交卷后统一看对错与解析。")
                                .font(.caption).foregroundColor(.secondary)
                        } else if !q.explain.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(picked == q.answer ? "答对了 · 解析" : "答错了 · 解析")
                                    .font(.headline).foregroundColor(picked == q.answer ? .green : .red)
                                RichText(html: q.explain, font: .subheadline)
                            }.padding().background(Color(.secondarySystemBackground)).cornerRadius(16)
                        }
                        if !hideExplain && picked != q.answer {
                            ErrTagRow(selected: $pickedErr)
                        } else if !hideExplain && lastSecs > timeLimitSecs(q.module) {
                            Text("⚠️ 答对但超时（\(lastSecs)秒），算「假会」：已排进 1/3/7 天复测。")
                                .font(.subheadline).foregroundColor(kTeal)
                                .padding().background(kTeal.opacity(0.12)).cornerRadius(16)
                        }
                        Button(action: next) {
                            Text(idx + 1 >= questions.count ? "看结果" : "下一题")
                                .frame(maxWidth: .infinity).padding()
                                .background(kTeal).foregroundColor(.white).cornerRadius(16)
                        }
                    }
                }
            }.padding()
        }
        .navigationTitle(title)
        .navigationBarItems(leading: Button(resumeKind == nil ? "关闭" : "暂停续学") { presentationMode.wrappedValue.dismiss() }) // 落盘在onDisappear,先dismiss防store变化干扰cover
        .onChange(of: pickedErr) { code in
            if let code = code, idx < questions.count,
               let item = pending.last(where: { $0.1.key == questions[idx].key }) {
                store.updateSessionErr(id: item.0, code: code)
            }
        }
        .onDisappear { flush() }
    }
    func bg(_ i: Int, _ q: QuizQ) -> Color {
        guard let p = picked else { return Color(.secondarySystemBackground) }
        if hideExplain { return i == p ? kTeal.opacity(0.18) : Color(.secondarySystemBackground) }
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
        if ok && !isIsolatedQ(q.qid ?? q.key) { score += 1 } // v91 隔离题不计分
        lastSecs = max(1, Int(Date().timeIntervalSince(startAt)))
        let kind = sessionKind ?? (onAnswer == nil ? "record" : "custom")
        let sid = store.appendSessionAnswer(q: q, correct: ok, secs: lastSecs, kind: kind,
                                            seenAnswer: !hideExplain, fallback: q.fallback,
                                            stage: q.reviewKey != nil ? "review" : "instant",
                                            picked: i)
        pending.append((sid, q, ok, lastSecs))
        pickedErr = nil
    }
    func flush() {
        // 幂等:flushedSessionIds防重复;笔记sheet等引起的onDisappear后还能继续答、再落盘
        let kind = sessionKind ?? (onAnswer == nil ? "record" : "custom")
        let items = pending.map {
            PendingAnswer(id: $0.0, q: $0.1, correct: $0.2, secs: $0.3,
                          errTag: pendingErr[$0.1.key], kind: kind,
                          seenAnswer: !hideExplain, fallback: $0.1.fallback,
                          stage: $0.1.reviewKey != nil ? "review" : "instant")
        }
        if kind == "record" {
            store.applyPendingAnswers(items) // errTag 与计分同事务落盘,不再单独 tagErr
        } else {
            store.applyPendingAnswers(items) { item in
                onAnswer?(item.q, item.correct)
                if !item.correct, let code = item.errTag { store.tagErr(qid: item.q.key, code: code) }
            }
        }
        pending = []; pendingErr = [:]
        if let rk = resumeKind {
            if finished {
                store.clearTeach5Resume(kind: rk)
            } else {
                let rIdx = picked == nil ? idx : idx + 1
                if rIdx > 0 && rIdx < questions.count && rIdx != savedResumeIdx {
                    savedResumeIdx = rIdx
                    store.saveTeach5Resume(kind: rk, ref: resumeRef ?? "", title: title,
                                           questions: questions, idx: rIdx, score: score)
                }
            }
        }
        if finished && !reported { reported = true; onFinish?(score, questions.count) }
    }
    func next() {
        if let code = pickedErr, idx < questions.count {
            pendingErr[questions[idx].key] = code
            if let item = pending.last(where: { $0.1.key == questions[idx].key }) {
                store.updateSessionErr(id: item.0, code: code)
            }
        }
        pickedErr = nil
        picked = nil
        startAt = Date()
        if idx + 1 >= questions.count {
            finished = true // 落盘+onFinish延到关闭/离开(flush),完成页不被store变化弹走
        } else { idx += 1 }
    }
}

// MARK: - 66 微课讲解 + 随堂测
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
    // 容错解码:任一字段缺失/类型不符只降级该字段,绝不让整表微课变空白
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
// 自然序:L1...L66 按课号数字排(旧三层分组会让编号跳号乱序),
// 继续学习/上一课/列表编号都按这个顺序;基础/进阶/申论只作行内标签
func lessonNumber(_ id: String) -> Int { Int(id.drop(while: { !$0.isNumber })) ?? 999 }
func lessonSequence() -> [Lesson] {
    kLessons.sorted { lessonNumber($0.id) < lessonNumber($1.id) }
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
    // 旧「66微课」入口并入学习进度页:总进度+模块节点全可点,不再维护第二套列表
    var body: some View { LearningProgressView() }
}

// 诊断·先想一想:原苏格拉底好问题改点选(不用打字),并入微诊断;进度落 teach5.socratic 兼容旧数据
struct DiagThinkCard: View {
    @EnvironmentObject var store: Store
    let lesson: Lesson
    @State private var stage = 0
    @State private var hint = 0
    @State private var done = false
    @State private var loaded = false
    @State private var msg = ""
    private func m(_ i: Int) -> String { lesson.method.indices.contains(i) ? lesson.method[i] : (lesson.method.first ?? "回看上面方法步骤。") }
    private func short(_ t: String) -> String { let c = t.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression); return c.count > 60 ? String(c.prefix(60)) + "…" : c }
    private var q: (String, [(String, Bool)]) {
        if stage == 0 { return ("先别看讲解。做「\(lesson.title)」这类题，第一步先做什么？",
            [(short(m(0)), true), (short(lesson.traps.first ?? "看到眼熟的选项就选"), false), ("先看选项，哪个顺眼、哪个最长就选哪个", false)]) }
        return ("再想一问：这课的规则/顺序，哪个说法对？",
            [(short(m(1)), true), (short(lesson.traps.count > 1 ? lesson.traps[1] : (lesson.traps.first ?? "凭感觉")), false), ("凭感觉越快越好，不用按步骤来", false)])
    }
    private var opts: [(String, Bool)] { let r = (lesson.id.unicodeScalars.reduce(0) { $0 + Int($1.value) } + stage) % 3; let o = q.1; return Array(o[r...] + o[..<r]) }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(done ? "✓ 两问想完了，带着顺序往下做微诊断" : "先想一想 · 诊断点选（\(stage + 1)/2 问，不用打字）")
                .font(.subheadline.bold()).foregroundColor(kTeal)
            if done {
                Button("再想一遍") { stage = 0; hint = 0; done = false; msg = ""; persist() }.foregroundColor(kTeal)
            } else {
                Text(q.0).font(.subheadline.bold())
                ForEach(Array(opts.enumerated()), id: \.offset) { i, o in
                    Button(action: { pick(o.1) }) {
                        HStack { Text(["A", "B", "C"][i] + ".").bold(); Text(o.0).multilineTextAlignment(.leading); Spacer() }
                            .padding(10).background(kTeal.opacity(0.08)).cornerRadius(10)
                    }.buttonStyle(.plain)
                }
                if hint > 0 { Text(hint == 1 ? "提示：先回到题干找信号词/条件，别急着看选项。" : "提示：\(short(m(0)))").font(.caption).foregroundColor(.secondary) }
                if !msg.isEmpty { Text(msg).font(.caption).foregroundColor(.red) }
                HStack(spacing: 14) {
                    if hint < 2 { Button("给个提示") { hint += 1; persist() }.foregroundColor(kTeal) }
                    Button("保底：直接做微诊断") { done = true; persist() }.foregroundColor(.secondary)
                }
            }
        }.onAppear {
            if !loaded { loaded = true
                if let p = store.teach5.socratic?[lesson.id] { stage = min(max(p.step ?? 0, 0), 1); hint = min(max(p.hint ?? 0, 0), 2); done = p.done ?? false } }
        }
    }
    func pick(_ ok: Bool) {
        if ok { stage += 1; hint = 0; msg = stage >= 2 ? "" : "对了，再想最后一问。"; if stage >= 2 { done = true } }
        else { hint = min(2, hint + 1); msg = "还不对，已给提示，再点选一次。" }
        persist()
    }
    func persist() { store.setSocratic(lessonId: lesson.id, step: stage, hint: hint, done: done, answer: "") }
}
// 错题变式入口:同知识点对口题3道(排除原题),可暂停续学,结果落 teach5.variant
struct VariantButton: View {
    @EnvironmentObject var store: Store
    let item: WrongItem
    @State private var loading = false
    @State private var hint = ""
    private var lesson: Lesson? {
        if let kp = item.kpId, let l = kLessons.first(where: { kpIdForLesson($0.id) == kp }) { return l }
        let head = item.module.split(separator: "/").first.map(String.init) ?? item.module
        return kLessons.first { $0.mod == head }
    }
    private var resume: Teach5Resume? {
        let r = store.teach5.resume
        return (r?.kind == "variant" && r?.ref == String(item.qid)
                && r?.questions?.isEmpty == false) ? r : nil
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(action: { Task { await start() } }) {
                Text(loading ? "正在抽变式题…"
                     : resume != nil ? "▶ 继续变式训练（\(resume?.idx ?? 0)/\(resume?.questions?.count ?? 3)）"
                     : "变式训练 · 同知识点换题 3 道（2/3过关）")
                    .frame(maxWidth: .infinity).padding()
                    .background(kTeal).foregroundColor(.white).cornerRadius(16)
            }.disabled(loading)
            if !hint.isEmpty { Text(hint).font(.caption).foregroundColor(.red) }
        }
    }
    func start() async {
        if let r = resume, let qs = r.questions {
            store.quizCover = QuizCover(title: r.title ?? "变式训练", questions: qs, passLine: 2,
                onFinish: { score, total in store.recordVariant(qid: item.qid, score: score, total: total) },
                resumeKind: "variant", resumeRef: String(item.qid),
                startIdx: r.idx ?? 0, startScore: r.score ?? 0)
            return
        }
        guard let l = lesson else { hint = "这道题没绑到微课,先用下面「练相似题」。"; return }
        loading = true; hint = ""
        do {
            let drawn = try await drawLessonQuestions(l, store: store)
            let qs = Array(drawn.filter { $0.key != item.qid }.prefix(3))
                .map { var q = $0; q.kpId = kpIdForLesson(l.id); return q }
            if qs.isEmpty { throw NSError(domain: "kaogong", code: 7,
                userInfo: [NSLocalizedDescriptionKey: "变式题没抽到,请联网后重试,或用下面相似题"]) }
            store.quizCover = QuizCover(title: "变式训练 · \(l.title)", questions: qs,
                passLine: min(2, qs.count),
                onFinish: { score, total in store.recordVariant(qid: item.qid, score: score, total: total) },
                resumeKind: "variant", resumeRef: String(item.qid))
        } catch { hint = error.localizedDescription }
        loading = false
    }
}

struct LessonDetailView: View {
    @EnvironmentObject var theme: ThemeStore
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
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(lesson.title).font(.title2).bold()
                    Text("\(lesson.mod) · 单课\(min(40, max(25, lesson.mins)))分钟 · 随堂测 \(lessonQuizTotal(lesson)) 道 · \(lessonPassLine(lesson)) 分过关 · 掌握度 \(store.masteryName(store.masteryLevel(lesson: lesson)))")
                        .font(.caption).foregroundColor(.secondary)
                    if let r = store.lessonProg[lesson.id], r.attempts > 0 {
                        Text("第\(store.lessonRound)轮\(store.isRoundPassed(lesson.id) ? "本轮已过关" : r.passed ? "待轮回重学" : "未过关") · 已掌握\(store.passRounds(lesson.id))轮 · 上次 \(r.last)/\(r.total) · 最高 \(r.best)/\(r.total) · 测过 \(r.attempts) 次")
                            .font(.caption).foregroundColor(store.isRoundPassed(lesson.id) ? .green : .secondary)
                    } else {
                        Text("第\(store.lessonRound)轮 · 本课还没学,先微诊断摸底。")
                            .font(.caption).foregroundColor(.secondary)
                    }
                }
                LoopStepsBar()
                Text("知识点 \(kpIdForLesson(lesson.id)) · 本课错题 \(store.wrong.filter { $0.kpId == kpIdForLesson(lesson.id) }.count) 道 · 待复测 \(store.reviewQueue.filter { $0.kpId == kpIdForLesson(lesson.id) }.count) 道")
                    .font(.caption).foregroundColor(.secondary)
                section("这节课学完能做到") {
                    Text("单课25-40分钟：讲解10分钟→例题带做10分钟→出口检测随堂测\(lessonPassLine(lesson))/\(lessonQuizTotal(lesson))过关。出口检测四关：理解（能复述方法）→独立（不看解析做对）→变式（换数换问法）→同类错（错因清零）；未过不标掌握。答题前解析遮住，答对超时算假会进复测；错题必选错因并绑定1/3/7复测（FSRS思路）。")
                        .font(.subheadline)
                    if let prev = prevLessonInSequence(lesson),
                       !store.isRoundPassed(prev.id) {
                        Text("⚠️ 建议先过关上一课 \(prev.id)「\(prev.title)」（本轮），地基没打好这课会越学越糊涂（也可以先看，不强拦）。")
                            .font(.subheadline).foregroundColor(kTeal)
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
                    DiagThinkCard(lesson: lesson)
                    Text("再做 2 道（不会没关系，错了正好知道补哪）。").font(.caption).foregroundColor(.secondary)
                    ForEach(Array(lesson.quiz.prefix(2).enumerated()), id: \.offset) { di, dq in
                        exampleView(LessonExample(s: dq.s, o: dq.o, a: dq.a, w: dq.w),
                                    picked: di == 0 ? $diag1Picked : $diag2Picked)
                    }
                }
                section("认知导入 · 概念与方法") {
                    if lesson.intro.isEmpty && lesson.method.isEmpty {
                        Text("本课讲解数据缺失，请更新到最新版。").foregroundColor(.red)
                    }
                    DisclosureGroup("展开讲解（先看方法步骤）") {
                        ForEach(Array(lesson.intro.enumerated()), id: \.offset) { _, p in
                            RichText(html: p)
                        }
                    }.font(.subheadline)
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
                            Text("•").bold().foregroundColor(kTeal)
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
                if let r = store.teach5.resume, r.kind == "lesson", r.ref == lesson.id,
                   let qs = r.questions, !qs.isEmpty {
                    Button(action: {
                        store.quizCover = QuizCover(title: r.title ?? (lesson.title + " · 随堂测"),
                            questions: qs, passLine: lessonPassLine(lesson, total: qs.count),
                            onFinish: { score, total in
                                store.recordLesson(id: lesson.id, title: lesson.title,
                                                   score: score, total: total,
                                                   passLine: lessonPassLine(lesson, total: total))
                            },
                            resumeKind: "lesson", resumeRef: lesson.id,
                            startIdx: r.idx ?? 0, startScore: r.score ?? 0)
                    }) {
                        Text("▶ 继续暂停的随堂测（\(r.idx ?? 0)/\(qs.count)）")
                            .frame(maxWidth: .infinity).padding()
                            .background(kTeal).foregroundColor(.white).cornerRadius(16)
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
                            },
                            resumeKind: "lesson", resumeRef: lesson.id)
                    }) {
                        Text("进入随堂测（\(qs.count) 道）")
                            .frame(maxWidth: .infinity).padding()
                            .background(kTeal).foregroundColor(.white).cornerRadius(16)
                    }
                    Button("换一组题") { Task { await loadQuiz() } }
                        .frame(maxWidth: .infinity)
                } else {
                    Button(action: { Task { await loadQuiz() } }) {
                        Text(loadingQuiz ? "正在抽题…" : "开始随堂测（\(lessonQuizTotal(lesson)) 道）")
                            .frame(maxWidth: .infinity).padding()
                            .background(kTeal).foregroundColor(.white).cornerRadius(16)
                    }.disabled(loadingQuiz)
                }
                if let target = lessonPracticeTarget {
                    NavigationLink(destination: QuizView(catKey: target.0, title: target.1, count: 10).environmentObject(store)) {
                        Text("学完直达刷题：\(target.1) · 10题")
                            .frame(maxWidth: .infinity).padding()
                            .background(kTeal.opacity(0.12)).foregroundColor(kTeal).cornerRadius(16)
                    }
                } else if lesson.mod == "申论" {
                    Text("申论课不跳行测：去底部「申论」页签，按题型练本课的\(shenlunTypeText)，再对照要点复盘。")
                        .font(.subheadline).foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading).padding()
                        .background(Color(.secondarySystemBackground)).cornerRadius(16)
                }
                Text(lesson.mod == "申论"
                     ? "申论课用本课累计内置题（与网页版一致，L13 为 5 道）。"
                     : "随堂测从本课对口题池抽 10 道（真题优先），首次需联网下载分片，之后离线。")
                    .font(.caption).foregroundColor(.secondary)
            }.padding()
        }
        .background(Color(.systemGroupedBackground))
        .scrollDismissesKeyboard(.interactively)
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("完成") { hideKeyboard() } } }
        .hideTabBar()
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
         .background(Color(.secondarySystemBackground)).cornerRadius(16)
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
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(picked.wrappedValue != nil && i == ex.a ? Color.green.opacity(0.12)
                                : (picked.wrappedValue == i ? Color.red.opacity(0.10) : Color.clear))
                    .cornerRadius(8)
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            if let pk = picked.wrappedValue {
                Text(pk < 0 ? "答案：\(["A","B","C","D","E","F"][min(ex.a, 5)])"
                     : (pk == ex.a ? "选对了 ✓ 方法对上了" : "选错了 ✗ 看解析错在哪一步"))
                    .bold().foregroundColor(pk == ex.a ? .green : .red)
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
    matched = matched.filter { $0.o.count >= 2 && $0.a >= 0 && $0.a < $0.o.count && !$0.s.isEmpty && !isIsolatedQ($0.id) }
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
                && !have.contains($0.id ?? -1) && !isIsolatedQ($0.id) }.shuffled()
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



// MARK: - 私教教练（GPT私教模式：8步一次一问，字段映射 intro/method/ex/ex2/quiz/traps/sum，不编造）
// 流程:①诊断quiz[0]不计分 ②讲解sum+method首条 ③示范ex ④模仿ex2计分带提示
// ⑤变式quiz[1]计分 ⑥独立3题(quiz[2]+题库抽2,无提示逐题批改;申论课改初写+逐采分自查+二次重写)
// ⑦纠错traps+二次改1题 ⑧结课5计分题>=4过关,复测1/3/7/14排期。进度存UserDefaults,暂停续学。
struct CoachCause: Codable { var cause: String; var day: String? = nil }
struct CoachNote: Codable { var note: String; var cause: String? = nil; var day: String? = nil }
struct CoachSession: Codable {
    var lessonId: String
    var step: Int = 0                 // 0诊断 1讲解 2示范 3模仿 4变式 5独立 6纠错 7结课
    var answers: [String: Int] = [:]  // diag/mimic/variant/ind0/ind1/ind2/redo -> 所选下标
    var errTags: [String: String] = [:] // 计分题key -> 7类错因code
    var bankQs: [QuizQ] = []          // 独立段题库抽的2道(抽到即落盘,续学不换题)
    var indIdx: Int = 0               // 独立段当前第几题0-2
    var hintUsed: Bool = false        // 模仿步用了提示(不扣分,结课如实标注)
    var essayPhase: Int = 0           // 申论独立段:0初写 1逐采分自查 2二次重写 3完成
    var essayDraft: String = ""
    var essayRewrite: String = ""
    var essayChecks: [String: Bool] = [:] // 自查项下标 -> true做到/false漏了
    var diagSelf: String? = nil       // v76 诊断自评 会/半会/不会,决定讲解深度
    var confidence: [String: String]? = nil // v76 计分题把握度,蒙对不计掌握
    var demoPick: Int? = nil          // v76 示范先预测再揭晓
    var variantSeed: Int? = nil       // v77 防背答案:本轮选项洗牌种子,续学锁定,重开换新
    var drillDone: Bool? = nil        // v82 动手练点对才走(同步网页v81)
    var shentiPhase: Int? = nil       // v82 申论审题四步 0判题型1圈限定2分段找点3定输出4完成
    var shentiType: Int? = nil
    var shentiLimits: [String]? = nil
    var shentiFind: Int? = nil
    var shentiOutput: Int? = nil
    var causes: [CoachCause]? = nil // v91 错因回写源(旧数据 nil)
    var notes: [CoachNote]? = nil   // v91 一句话经验回写经验树
    var jiagongPhase: Int? = nil    // v88 材料加工:0示范1判要素2短写1 3短写2 4完成
    var jiagongPick: Int? = nil
    var jiagongText1: String? = nil; var jiagongText2: String? = nil
    var jiagongMsg: String? = nil
    var jcause: String? = nil       // v88 错因自查主因
    var liuleiIdx: Int? = nil       // 六类辨析短训:当前题下标(依题干裁剪后的题池)
    var liuleiPick: Int? = nil      // 当前题所选类别下标
    var liuleiCounted: [Int]? = nil // 已计次题下标(首选计次,改对不重复计)
    var liuleiDone: Bool? = nil     // 本轮短训完成(旧进度 nil 且已进初写时视为完成,不打回)
    var finished: Bool = false
    var day: String = todayString()
    var updatedAt: Double = 0
}
enum CoachStore {
    static let sessionKey = "native.coach.session.v1"
    static let retestKey = "native.coach.retest.v1" // lessonId -> 私教复测日期yyyy-MM-dd
    static func load() -> CoachSession? {
        guard let d = UserDefaults.standard.data(forKey: sessionKey) else { return nil }
        return try? JSONDecoder().decode(CoachSession.self, from: d)
    }
    static func save(_ s: CoachSession) {
        if let d = try? JSONEncoder().encode(s) { UserDefaults.standard.set(d, forKey: sessionKey) }
    }
    static func retests() -> [String: String] {
        UserDefaults.standard.dictionary(forKey: retestKey) as? [String: String] ?? [:]
    }
    static func setRetest(_ id: String, _ day: String) {
        var m = retests(); m[id] = day
        UserDefaults.standard.set(m, forKey: retestKey)
    }
    static func dueRetestLessonId() -> String? {
        let today = todayString()
        return retests().filter { $0.value <= today }.sorted { $0.value < $1.value }.first?.key
    }
}
// 坏题隔离:题干空/选项<2/答案越界的题不进私教计分
func coachValid(_ q: QuizQ) -> Bool {
    !q.stem.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        && q.options.count >= 2 && q.answer >= 0 && q.answer < q.options.count
        && !isIsolatedQ(q.qid ?? q.key)
}
// 首页私教hero目标:复测到期 > 续学 > 新课
struct CoachHeroTarget { let lesson: Lesson?; let title: String; let sub: String }
func coachHeroTarget(_ store: Store) -> CoachHeroTarget {
    let stored = CoachStore.load()
    var resume: Lesson? = nil
    if let s = stored, !s.finished { resume = kLessons.first { $0.id == s.lessonId } }
    let retestId = CoachStore.dueRetestLessonId()
    var reviewLesson: Lesson? = nil
    if let rid = retestId { reviewLesson = kLessons.first { $0.id == rid } }
    if reviewLesson == nil {
        for r in store.reviewDue {
            if let l = kLessons.first(where: { kpIdForLesson($0.id) == (r.kpId ?? "") }) {
                reviewLesson = l; break
            }
        }
    }
    let next = store.nextRoundLesson
    if !store.reviewDue.isEmpty || retestId != nil {
        let l = resume ?? reviewLesson ?? next
        let title = store.reviewDue.isEmpty ? "私教复测到期" : "先清到期复测 \(store.reviewDue.count) 道"
        var sub = "复测优先，清完再上新课"
        if let l = l { sub = "然后私教带练 \(l.id) \(l.title)" }
        return CoachHeroTarget(lesson: l, title: title, sub: sub)
    }
    if let resume = resume, let s = stored {
        return CoachHeroTarget(lesson: resume,
            title: "续学 \(resume.id) \(resume.title)",
            sub: "上次停在第 \(min(s.step + 1, 8))/8 步，接着来，不重头学")
    }
    if let next = next {
        return CoachHeroTarget(lesson: next,
            title: "今日课 \(next.id) \(next.title)",
            sub: "\(next.mod) · 约 \(next.mins) 分钟 · 诊断→讲解→示范→模仿→变式→独立→纠错→结课")
    }
    return CoachHeroTarget(lesson: nil, title: "本轮 66 课已全部过关",
                           sub: "挑一课私教复练，或去反复学攻红标、开新一轮")
}

// 66课选课:按模块分组,任意课都能开私教(不强拦顺序)
struct CoachPickerView: View {
    @EnvironmentObject var theme: ThemeStore
    @EnvironmentObject var store: Store
    private let mods = ["言语理解", "判断推理", "数量关系", "资料分析", "常识判断", "申论"]
    var body: some View {
        List {
            Section {
                Text("私教 8 步：诊断（不计分）→讲解→动手练→示范→模仿（带提示）→变式→独立（申论先审题四步再初写）→纠错→结课。5 道计分题对 4 道过关，错题进错题本并排 1/3/7/14 天复测。中途退出回来接着学。🎯65分：资料80–85%第一优先，每天行测70+申论50，估算不保证。")
                    .font(.caption).foregroundColor(.secondary)
            }
            if let s = CoachStore.load(), !s.finished,
               let l = kLessons.first(where: { $0.id == s.lessonId }) {
                Section(header: Text("暂停续学")) {
                    NavigationLink(destination: CoachView(lesson: l).environmentObject(store)) {
                        Text("▶ 继续 \(l.id) \(l.title)（第 \(min(s.step + 1, 8))/8 步）")
                            .font(.subheadline.bold()).foregroundColor(kTeal)
                    }
                }
            }
            ForEach(mods, id: \.self) { mod in
                Section(header: Text("\(mod) · \(kLessons.filter { $0.mod == mod }.count) 课")) {
                    ForEach(lessonSequence().filter { $0.mod == mod }) { l in
                        NavigationLink(destination: CoachView(lesson: l).environmentObject(store)) {
                            coachRow(l)
                        }
                    }
                }
            }
        }
        .tightList()
        .navigationTitle("私教选课 · 66课")
        .navigationBarTitleDisplayMode(.inline)
    }
    func coachRow(_ l: Lesson) -> some View {
        HStack(spacing: 12) {
            Text("\(lessonNumber(l.id))").font(.caption).bold().foregroundColor(.white)
                .frame(width: 26, height: 26)
                .background(store.isRoundPassed(l.id) ? Color.green : kTeal)
                .cornerRadius(13)
            VStack(alignment: .leading, spacing: 3) {
                Text(l.title).font(.subheadline)
                Text(rowSub(l)).font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            if store.isRoundPassed(l.id) {
                Text("本轮已过关").font(.caption2.bold()).foregroundColor(.green)
            }
        }
    }
    func rowSub(_ l: Lesson) -> String {
        var s = "\(l.id) · 约 \(l.mins) 分钟"
        if let d = CoachStore.retests()[l.id] {
            s += d <= todayString() ? " · 私教复测已到期" : " · 私教复测 \(d)"
        }
        if let p = store.lessonProg[l.id], p.attempts > 0 {
            s += " · 测过 \(p.attempts) 次"
        }
        return s
    }
}

// v82.3 同步网页v81:动手练+申论审题四步数据(iOS runner排队取消后重触发)(原创数字/短句,不标真题出处)
struct CoachDrill { let title: String; let q: String; let o: [String]; let a: Int; let why: String; let wrong: String }
func coachDrill(_ id: String, _ seed: Int) -> CoachDrill? {
    switch id {
    case "L9","L10","L19","L48","L49","L50","L51","L52":
        let items = [
            CoachDrill(title: "资料·差距先行", q: "先别算。四个选项是 12.4% / 18.9% / 25.6% / 31.2%，差距这么大，你第一步怎么做？", o: ["精算到小数点后两位","先用下限/上限估算排除，界限够了就收手","随便蒙中间的","把四个选项都验算一遍"], a: 1, why: "差距大不精算：各部分至少增多少，合计下限已越过某选项就排掉。差距先看再动笔，界限够了就收手。", wrong: "见选项就精算，是资料慢的主因。先判差距档位。"),
            CoachDrill(title: "资料·截位定精度", q: "选项是 23.1% / 23.8% / 24.5% / 25.0%，首位相同、第二位也接近。截位直除该怎么定精度？", o: ["分母截两位、商到第一位就停","分母截三位、商到第三位再分家","不算了，选最接近整数的","分子分母都截一位"], a: 1, why: "选项第几位分家，就商到第几位停下。这组第二位才分开且接近，要多商一位防落邻项。", wrong: "收手太早会落进相邻选项；精度由选项差距定。"),
            CoachDrill(title: "资料·百分点", q: "比重从 80% 升到 88%，提高了多少？", o: ["提高 8%", "提高 8 个百分点", "提高 10 个百分点", "无法判断"], a: 1, why: "两个百分数相减叫百分点：88-80=8 个百分点。问相对提高百分之几才除基期（8÷80=10%）。同比比去年同期、环比比相邻上期，先认基期。", wrong: "把百分点说成百分数，是资料概念坑第一名。"),
            CoachDrill(title: "资料·百化分判偏向", q: "百化分：增长率 16.9% 近似成 1/6（≈16.7%）算增长量。近似值偏大还是偏小？", o: ["r被改小，增长量估计偏小，贴近选项要往上修正","r被改大，估计偏大","近似不影响方向","只看现期大小"], a: 0, why: "16.9%→16.7% 是把 r 改小，增量估计偏小。百化分先判偏向，贴近选项再修正。", wrong: "只记对应表不判方向，近似值贴选项时最容易误选邻项。")]
        return items[abs(seed) % items.count]
    case "L6","L36":
        let items = [
            CoachDrill(title: "判断·作用位置", q: "加强削弱先标什么，再看选项？", o: ["先看哪个选项语气最强","先标论点、论据和两者之间的桥，再看选项打在哪一处","先数选项字数","先找绝对化词语就排"], a: 1, why: "选项分三处打：直接否定论点、拆桥、削弱论据本身。先标点据与桥，再看选项打哪儿。", wrong: "凭语气强弱选，会把无关或重复论据当加强。"),
            CoachDrill(title: "判断·力度", q: "论点：新方法让成绩提高了。哪项削弱最有力？", o: ["个别同学不喜欢新方法","这次试卷比上次简单得多，分数普遍上涨","新方法推广成本较高","有同学用旧方法也考得不错"], a: 1, why: "试卷变简单直接拆掉「方法→成绩」的桥，力度通常强于他因个例。层级是常规序，要服从具体论证，别机械套。", wrong: "语气重不等于力度大。先标论点与桥，选项打在桥上才最疼。")]
        return items[abs(seed) % items.count]
    case "L5","L34":
        return CoachDrill(title: "判断·定义对表", q: "定义判断正确顺序是？", o: ["先通读长定义凭印象选","先抓定义要点（主体/对象/条件/中心语），再逐项对选项、比差异","先看哪个选项最长","先排除带数字的选项"], a: 1, why: "先拆定义要点再对表：主体偷换、条件缺失、中心语偏移、问法反转逐项查。", wrong: "只比选项差异不回定义，容易反序误判。")
    case "L1","L23","L24":
        return CoachDrill(title: "言语·二选一决胜", q: "逻辑填空只剩两个近义词，你先做什么？", o: ["选更熟悉、更高级的那个","回文找照应词和搭配对象，再比两词适用对象与轻重","看哪个在选项里出现次数多","凭语感读一遍顺口就选"], a: 1, why: "剩二莫凭感觉选，回文找照应定盘：先点照应成分，再比搭配对象、词义侧重，最后代入复读。", wrong: "意思近但对象不合，是二选一最常见的栽法。")
    case "L3","L27":
        return CoachDrill(title: "言语·排序捆绑", q: "语句排序第一步怎么做？", o: ["通读一遍凭语感排","比选项定首尾候选，再找指代/关联/关键词复现的捆绑对","先找最长的句子放中间","俗语谚语一定是首句"], a: 1, why: "先定头尾比选项，再把指代关联绑成串，最后时间/因果/总分复核整串。", wrong: "指代词必须有先行词，关联词必须成对相邻，拆散捆绑必错。")
    case "L8","L41":
        return CoachDrill(title: "数量·工程三格", q: "工程题给了小时又给了分钟，第一步？（只限工程题）", o: ["直接列式算","先统一时间单位，再填总量/效率/时间三格列式","先猜整数答案","把提前完工时间当工作时间"], a: 1, why: "先统单位再列式，总量除时得效率；多主体效率相加。提前量不是工作时间。", wrong: "单位不统一、效率与总量比例倒置，是工程题两大坑。")
    case "L13","L14","L21","L22","L61","L62","L63","L64","L65","L66":
        let items = [
            CoachDrill(title: "申论·总括词", q: "一段材料先列三条做法，最后一句「由此，社区服务更贴心了」。总括词先去哪找？", o: ["只看第一句","先看尾句总述，再回看前文三条是否真支撑它","挑出现次数最多的词就行","自己想一个大词概括"], a: 1, why: "分总结构总括先看尾，但位置只是线索：尾句要能罩住前文做法才算总括词，罩不住就组合材料原词。", wrong: "总括词不在哪一句，而在哪一层逻辑。首尾句都要验证是否真展开、真支撑。"),
            CoachDrill(title: "申论·变化类", q: "题干问「概括改革以来的新变化」。你主要写哪部分？", o: ["改革前和改革后各一半","重点写改革之后的新状态，前后对比只在能衬托变化时带一句","只写改革的原因","只写下一步对策"], a: 1, why: "问「前后的变化」才前后都写；问「以来/之后的新变化」重点写之后。判错问法，找点全偏。", wrong: "变化类先圈时间词：前后、以来、之后、新变化，问什么写什么。"),
            CoachDrill(title: "申论·动词句找做法", q: "材料里哪句是「做法」，不是问题也不是原因？", o: ["老旧小区停车位长期不足，居民投诉多", "车位不足主要因为建设时规划标准低", "社区新建了两处立体停车场，并推行错时共享", "停车难让居民出行幸福感下降"], a: 2, why: "动词句不等于对策：要结合主语、语境和题干——社区（主体）新建、推行（动作）才是做法；负面现状是问题，因为是原因，幸福感下降是影响。六类要素（问题/原因/影响/做法/内容/变化）只是分类工具，题干要哪类写哪类，不用找齐六类。", wrong: "分不清问题/原因/对策，先看句式与主语：负面现状=问题，因为/由于=原因，谁做了什么=做法。"),
            CoachDrill(title: "申论·定任务单", q: "题干：假如你是社区工作人员，依据资料2写一份工作简报，只写主要做法和成效，不超过300字。动笔前任务单该定什么？", o: ["把资料1到4都写进去，越全越好", "身份是社区工作人员，只写做法+成效两部分，只用资料2，300字内先保两部分都全", "先写背景和问题，再自由发挥对策", "格式越完整越好，字数超一点没关系"], a: 1, why: "任务单四件事：我是谁（身份口吻）、写哪几部分（每部分是什么要素）、依据哪则材料、字数怎么分。只写题干要的部分，多写不加分还挤字数。", wrong: "只写哪几部分是硬限定，多写背景问题不但不加分，还挤占采分点字数。")]
        return items[abs(seed) % items.count]
    default: return nil
    }
}
let kShentiTypes = ["问题/不足/表现","原因/成因","对策/建议/措施","做法/经验/成效","解释/分析/评价","公文/文章"]
let kShentiExpect: [String: [Int]] = ["L13":[0,3],"L61":[0,3],"L14":[2,5],"L63":[2],"L64":[5,2],"L21":[4],"L62":[4],"L22":[5],"L65":[5],"L66":[5]]
let kShentiFind = ["问题句：不足/困难/滞后/缺失/矛盾","原因句：因为/由于/根源/导致","对策句：应/要/建议/采取/建立","做法成效句：采取了…/实现/提升/改善","观点句：认为/说明/表明/评价","立意句：核心观点/分论点/对策落点"]
let kShentiCmd = ["找负面词，一句一问题短语化；不写原因对策。","找因为/由于/根源，原因与问题分栏；不把表现当原因。","找应/要/建议，写谁+做什么；材料没对策就问题反推。","找主体+动作+效果连成链；不堆现象套话。","先表态/释义，再找依据，最后结论；不只抄材料。","先定立意分论点，材料只作论据；公文先看身份格式。"]
let kShentiOutput = ["分条短语：每条前置词+材料原词，不写原因对策","分栏写：问题一栏、原因一栏，不混写","逐条对策：谁+做什么+效果，不空喊口号","做法成效链：主体+动作+效果分条","先表态/释义，再依据，最后结论","先身份格式/立意分论点，材料作论据"]
let kShentiLimits = ["对象/主体：谁的事","材料范围：根据哪则","身份/读者：我是谁写给谁","文体/格式","字数/条数/分条"]
// v88 材料加工五步:定位原文→提取意思→转化概括→合并同类→总括句+内容;3套原创材料按种子轮换(同步网页8696行附近)
struct JiagongProduce { let ask: String; let need: [[String]]; let labels: [String]; let forbid: [String]; let model: String }
struct JiagongSet {
    let title: String; let mat: String; let demo: String
    let q1: CoachDrill; let p1: JiagongProduce; let p2: JiagongProduce
}
let kJiagong: [JiagongSet] = [
    JiagongSet(title: "老年助餐",
        mat: "某社区60岁以上老人占三成，不少独居老人做饭难。社区把闲置房改成助餐点，引入餐饮企业运营，每餐补贴3元；志愿者为行动不便的老人送餐上门。半年后，日均就餐老人从20人增至150人，满意度达95%。",
        demo: "示范加工一条：定位「把闲置房改成助餐点，引入餐饮企业运营」→提取意思：改造闲置房、企业来运营→转化概括：盘活闲置资源，引入社会力量运营→成句：盘活资源引入运营。改造闲置房为助餐点，引入餐饮企业运营。",
        q1: CoachDrill(title: "加工练1·判要素", q: "材料里哪句是「成效」，不是做法？", o: ["独居老人做饭难", "每餐补贴3元", "日均就餐老人从20人增至150人", "志愿者送餐上门"], a: 2, why: "成效是结果变化（人数增、满意度高）；补贴、送餐是主体做的动作，是做法；做饭难是问题。结合主语语境判，不只看动词。", wrong: "做法=谁做了什么，成效=做完变成什么样。人数从20增至150是结果。"),
        p1: JiagongProduce(ask: "亲手加工：把「每餐补贴3元」和「志愿者为行动不便老人送餐上门」写成一条采分点（总括词+具体内容，12-60字）。", need: [["补贴", "补助", "降低"], ["送餐", "上门"]], labels: ["补贴/降成本", "送餐上门"], forbid: [], model: "降低成本、便利特殊老人。每餐补贴3元，志愿者为行动不便老人送餐上门。"),
        p2: JiagongProduce(ask: "合并成句：闲置房改助餐点、餐饮企业运营——只写做法采分点，不要把成效（150人/满意度）写进来（12-60字）。", need: [["闲置"], ["企业", "社会力量", "运营"]], labels: ["闲置资源", "企业/社会力量运营"], forbid: ["150", "满意度", "95%"], model: "盘活资源引入运营。改造闲置房为助餐点，引入餐饮企业运营。")),
    JiagongSet(title: "垃圾分类",
        mat: "某小区垃圾混投严重，桶边常堆满厨余垃圾，居民投诉多。物业撤掉楼道垃圾桶，在小区门口设分类投放站，安排督导员早晚值守指导；对正确分类的住户每月发积分换日用品。三个月后，分类准确率从35%升到82%，桶边堆积基本消失。",
        demo: "示范加工一条：定位「撤掉楼道垃圾桶，设分类投放站」→提取：撤桶、集中设站→转化：优化投放布局→成句：优化投放布局。撤除楼道垃圾桶，集中设置分类投放站。",
        q1: CoachDrill(title: "加工练1·判要素", q: "材料里哪句是「问题」，不是原因也不是做法？", o: ["垃圾混投严重，桶边堆满厨余垃圾", "分类准确率从35%升到82%", "安排督导员早晚值守指导", "正确分类住户发积分换日用品"], a: 0, why: "问题是负面现状；准确率上升是成效；督导值守、积分激励是主体动作，是做法。", wrong: "先分清：负面现状=问题，结果变化=成效，谁做了什么=做法。"),
        p1: JiagongProduce(ask: "亲手加工：把「督导员早晚值守指导」和「正确分类发积分换日用品」写成一条采分点（总括词+具体内容，12-60字）。", need: [["督导", "值守", "指导"], ["积分", "激励", "奖励"]], labels: ["督导指导", "积分激励"], forbid: [], model: "加强引导激励。安排督导员值守指导，对正确分类住户给予积分奖励。"),
        p2: JiagongProduce(ask: "合并成句：撤楼道桶、门口设分类站——只写做法，不要把成效（82%/堆积消失）写进来（12-60字）。", need: [["撤", "取消"], ["投放站", "分类站", "集中"]], labels: ["撤桶", "集中设站"], forbid: ["82%", "准确率", "消失"], model: "优化投放布局。撤除楼道垃圾桶，集中设置分类投放站。")),
    JiagongSet(title: "县域公交",
        mat: "某县乡镇居民进城办事，班车一天只有两趟，错过就要等半天。县交通局加密班次到每30分钟一趟，开通手机查车小程序显示实时位置，并在乡镇集市口增设停靠站。运行两个月，客流量增长四成，群众投诉量下降六成。",
        demo: "示范加工一条：定位「加密班次到每30分钟一趟」→提取：增加班次密度→转化：加密班次缩短候车→成句：加密班次。班车加密至每30分钟一趟，缩短候车时间。",
        q1: CoachDrill(title: "加工练1·判要素", q: "材料里哪句是「成效」？", o: ["班车一天只有两趟", "开通手机查车小程序", "客流量增长四成，投诉下降六成", "集市口增设停靠站"], a: 2, why: "客流增、投诉降是结果变化，是成效；加密班次、开小程序、增设站是做法；班车少是问题。", wrong: "成效看结果数字变化，做法看主体动作，别混。"),
        p1: JiagongProduce(ask: "亲手加工：把「手机查车显示实时位置」和「集市口增设停靠站」写成一条采分点（总括词+具体内容，12-60字）。", need: [["查车", "实时", "小程序", "信息化"], ["停靠站", "站点", "增设"]], labels: ["信息化查车", "增设站点"], forbid: [], model: "便利乘车。开通手机实时查车，在乡镇集市口增设停靠站。"),
        p2: JiagongProduce(ask: "合并成句：班次加密到30分钟一趟——只写做法，不要把成效（客流/投诉）写进来（12-60字）。", need: [["加密", "增加班次", "班次"], ["30分钟", "半小时", "候车"]], labels: ["加密班次", "间隔/候车"], forbid: ["客流", "投诉", "四成", "六成"], model: "加密班次。班车加密至每30分钟一趟，缩短候车时间。")),
]
let kJiagongCauses: [(String, String)] = [
    ("找不到", "回材料逐段定位：先找题干要素对应的原句，段首段尾先看。"),
    ("找错了", "结合主语语境重判：谁做了什么=做法，结果变化=成效，负面现状=问题。"),
    ("不会概括", "先摘材料原词，再压缩：口语案例换规范词，总括词从材料上位词里提。"),
    ("漏点", "对照任务单逐部分数采分点，缺哪部分回哪段找。"),
    ("重复", "同义合并：意思相同的只留一条，删掉换说法重复的。"),
    ("答非所问", "回任务单：只写题干要的部分，多写的整段删。"),
]
func jiagongSet(_ seed: Int) -> JiagongSet { kJiagong[abs(seed) % kJiagong.count] }
func judgeProduce(_ txt0: String, _ prod: JiagongProduce) -> (Bool, String) {
    let txt = txt0.trimmingCharacters(in: .whitespacesAndNewlines)
    if txt.count < 12 { return (false, "太短：写成总括词+具体内容，至少12字。") }
    if txt.count > 80 { return (false, "太长：压缩到80字内，删口语和重复。") }
    let forb = prod.forbid.filter { txt.contains($0) }
    if !forb.isEmpty { return (false, "要素错配：把成效「" + forb.joined(separator: "、") + "」写进做法了，删掉只写做法。") }
    var miss: [String] = []
    for (i, group) in prod.need.enumerated() where !group.contains(where: { txt.contains($0) }) {
        miss.append(prod.labels[i])
    }
    if !miss.isEmpty { return (false, "还缺采分点：" + miss.joined(separator: "、") + "。回材料定位原句，提取意思再转化，别照抄整句。") }
    return (true, "采分点齐了。")
}

// 六类信息辨析短训:问题/原因/对策/成效/影响/做法。判据:负面现状=问题,因为/由于=原因,
// 应/建议+将来动作=对策,已实施的主体动作=做法,结果数字变化=成效,更广后果=影响。
// 每题带题干问法(ask):只练与本课题型相关的类别,选类别并指材料依据,选错当场纠偏。
struct LiuleiItem { let ask: String; let sentence: String; let answer: String; let why: String }
let kLiuleiTypes = ["问题", "原因", "对策", "成效", "影响", "做法"]
let kLiulei: [LiuleiItem] = [
    LiuleiItem(ask: "题干问:概括老旧小区改造面临的问题", sentence: "不少楼栋外墙渗水,楼道堆满杂物,消防通道被占用。",
               answer: "问题", why: "渗水、堆杂物、通道被占都是负面现状,是问题;没说为什么,也没说怎么办。"),
    LiuleiItem(ask: "题干问:概括老旧小区改造面临的问题", sentence: "改造推进慢,主要因为产权关系复杂、居民意见难统一。",
               answer: "原因", why: "因为后面是成因。问问题时把原因写进问题栏,就是串栏;原因要单独一栏。"),
    LiuleiItem(ask: "题干问:分析停车难的成因", sentence: "建设时配建标准低,车位数量远跟不上私家车增长。",
               answer: "原因", why: "标准低、跟不上是停车难的来源,是原因;停车难本身才是问题表现。"),
    LiuleiItem(ask: "题干问:分析停车难的成因", sentence: "晚归居民绕小区三圈找不到车位,投诉量居高不下。",
               answer: "问题", why: "找不到车位、投诉多是负面表现,是问题,不是成因。表现当原因是最常见串栏。"),
    LiuleiItem(ask: "题干问:提出缓解停车难的对策", sentence: "应推行错时共享,盘活周边单位夜间闲置车位。",
               answer: "对策", why: "应+将来动作是建议,是对策;材料里还没做,不能写成已实施的做法。"),
    LiuleiItem(ask: "题干问:概括社区治理的主要做法", sentence: "社区新建两处立体停车场,并推行错时共享停车。",
               answer: "做法", why: "主体(社区)+已实施动作(新建、推行)是做法;没给结果数字,不是成效。"),
    LiuleiItem(ask: "题干问:概括社区治理的主要做法", sentence: "改造后停车位增加四成,居民投诉量下降六成。",
               answer: "成效", why: "增加四成、下降六成是做完的结果变化,是成效;问做法时别把成效混进来。"),
    LiuleiItem(ask: "题干问:概括助餐服务的成效", sentence: "日均就餐老人从20人增至150人,满意度达95%。",
               answer: "成效", why: "人数和满意度变化是结果,是成效;补贴送餐才是做法。"),
    LiuleiItem(ask: "题干问:概括助餐服务的成效", sentence: "志愿者为行动不便的老人送餐上门,每餐补贴3元。",
               answer: "做法", why: "送餐、补贴是主体做的动作,是做法;问成效要找结果变化。"),
    LiuleiItem(ask: "题干问:谈谈数字鸿沟带来的影响", sentence: "不会用智能手机的老人办事更难,容易被公共服务边缘化。",
               answer: "影响", why: "办事更难、被边缘化是更广的后果,是影响;它不是成因,也不是对策。"),
    LiuleiItem(ask: "题干问:谈谈数字鸿沟带来的影响", sentence: "部分老人不熟悉智能设备,线上预约操作困难。",
               answer: "问题", why: "不熟悉、操作困难是负面现状,是问题;影响要写它带来的后果。"),
    LiuleiItem(ask: "题干问:为适老化改造提出建议", sentence: "政务大厅保留人工窗口,并安排专人指导老人使用自助机。",
               answer: "做法", why: "保留、安排是已经在做的动作,是做法;写建议时可借鉴,但要改成应/要的对策表述。"),
]
// 依本课题型裁剪:只练题干会问到的类别(与 kShentiTypes 下标对应)
func liuleiPool(lessonId: String, seed: Int) -> [LiuleiItem] {
    let expect = kShentiExpect[lessonId] ?? [0, 3]
    var allowed: Set<String> = []
    for t in expect {
        switch t {
        case 0: allowed.formUnion(["问题", "原因", "影响"])
        case 1: allowed.formUnion(["原因", "问题", "影响"])
        case 2: allowed.formUnion(["对策", "问题", "做法"])
        case 3: allowed.formUnion(["做法", "成效", "问题"])
        case 4: allowed.formUnion(["影响", "原因", "问题"])
        default: allowed.formUnion(["做法", "成效", "对策"])
        }
    }
    let pool = kLiulei.filter { allowed.contains($0.answer) }
    guard pool.count > 4 else { return pool }
    let off = abs(seed) % pool.count
    return Array((Array(pool[off...]) + Array(pool[..<off])).prefix(4))
}

struct CoachView: View {
    @EnvironmentObject var theme: ThemeStore
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let lesson: Lesson
    // D1 直达段:nil 旧入口(课程目录等)行为不变;"essay" 定位审题四步;"liulei" 定位六类辨析
    let segment: String?
    @State private var session: CoachSession
    @State private var segmentLiuleiActive = false // liulei 直达时越过未完审题展示(不标记审题过关,不落盘)
    @State private var loaded = false
    @State private var loadingBank = false
    @State private var bankError = ""
    @State private var reviewSkipped = false
    @State private var overwriteOK = false
    @State private var confirmRestart = false
    @State private var coachWarn = "" // v82 动手练/审题点错纠偏(不落盘)
    @State private var coachNoteText = ""
    @State private var taskBarOpen = true // 限定/要点常驻任务单(可折叠)
    init(lesson: Lesson, segment: String? = nil) {
        self.lesson = lesson
        self.segment = segment
        _session = State(initialValue: CoachSession(lessonId: lesson.id))
    }
    private var isShenlun: Bool { lesson.mod == "申论" }
    private var stepNames: [String] {
        ["诊断", "讲解", "示范", "模仿", "变式", isShenlun ? "独立写作" : "独立", "纠错", "结课"]
    }
    // 字段映射:quiz[0]诊断 quiz[1]变式 quiz[2]独立首题/申论写作题面
    // v77 防背答案:选项洗牌(顺序依赖选项锁定),答案随内容走,解析选X字样清洗;不改数不造题
    private func shuffledQ(_ q0: QuizQ) -> QuizQ {
        var q = q0
        let lock = q.options.contains { $0.contains("以上") || $0.contains("以下") || $0.contains("上述") }
        if !lock && q.options.count >= 2 {
            var seed = UInt64(abs(session.variantSeed ?? 1)) &+ 146959
            for u in q.stem.unicodeScalars.prefix(40) { seed = (seed ^ UInt64(u.value)) &* 1099511628211 }
            var idx = Array(q.options.indices)
            var i = idx.count - 1
            while i > 0 {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                let j = Int((seed >> 33) % UInt64(i + 1))
                idx.swapAt(i, j); i -= 1
            }
            q.options = idx.map { q0.options[$0] }
            q.answer = idx.firstIndex(of: q0.answer) ?? q0.answer
        }
        for L in ["A", "B", "C", "D"] {
            q.explain = q.explain.replacingOccurrences(of: "选" + L, with: "选这一项")
            q.explain = q.explain.replacingOccurrences(of: "选 " + L, with: "选这一项")
        }
        return q
    }
    private func builtinQ(_ b: LessonBuiltinQ) -> QuizQ {
        var q = QuizQ(key: stableIntKey(b.s, b.o, b.a), stem: b.s, options: b.o, answer: b.a,
                      explain: b.w, material: b.d ?? lesson.data, module: lesson.mod, qid: nil)
        q.kpId = kpIdForLesson(lesson.id)
        return shuffledQ(q)
    }
    private func exampleQ(_ e: LessonExample) -> QuizQ {
        var q = QuizQ(key: stableIntKey(e.s, e.o, e.a), stem: e.s, options: e.o, answer: e.a,
                      explain: e.w, material: lesson.data, module: lesson.mod, qid: nil)
        q.kpId = kpIdForLesson(lesson.id)
        return shuffledQ(q)
    }
    // v82 角色轮换(同步网页v77):诊断/示范/模仿/变式题池按本轮种子错位,背位置没用;独立首题不轮换(申论写作题面)
    private var frontPool: [QuizQ] {
        var pool: [QuizQ] = [exampleQ(lesson.ex)]
        if let ex2 = lesson.ex2 { pool.append(exampleQ(ex2)) }
        if lesson.quiz.indices.contains(0) { pool.append(builtinQ(lesson.quiz[0])) }
        if lesson.quiz.indices.contains(1) { pool.append(builtinQ(lesson.quiz[1])) }
        if pool.count < 4 && lesson.quiz.indices.contains(3) { pool.append(builtinQ(lesson.quiz[3])) }
        var seen = Set<String>(); return pool.filter { seen.insert($0.stem).inserted }
    }
    private func frontQ(_ n: Int) -> QuizQ? {
        let pool = frontPool; if pool.isEmpty { return nil }
        let off = abs(session.variantSeed ?? 1) % pool.count
        return pool[(off + n) % pool.count]
    }
    private var demoQ: QuizQ { frontQ(1) ?? exampleQ(lesson.ex) }
    private var diagQ: QuizQ? { frontQ(0) }
    private var variantQ: QuizQ? { frontQ(3) }
    private var ind0Q: QuizQ? { lesson.quiz.indices.contains(2) ? builtinQ(lesson.quiz[2]) : nil }
    private var mimicQ: QuizQ { frontQ(2) ?? exampleQ(lesson.ex) }
    private func question(forKey key: String) -> QuizQ? {
        switch key {
        case "diag": return diagQ
        case "mimic": return mimicQ
        case "variant": return variantQ
        case "ind0": return ind0Q
        case "ind1": return session.bankQs.indices.contains(0) ? session.bankQs[0] : nil
        case "ind2": return session.bankQs.indices.contains(1) ? session.bankQs[1] : nil
        default: return nil
        }
    }
    private var scoredKeys: [String] {
        isShenlun ? ["mimic", "variant"] : ["mimic", "variant", "ind0", "ind1", "ind2"]
    }
    private func isCorrect(_ key: String) -> Bool {
        guard let q = question(forKey: key), let picked = session.answers[key] else { return false }
        if !coachValid(q) { return false } // 坏题隔离:不进计分(见validScoredKeys),不冒充答对
        return picked == q.answer
    }
    // 计分只算有效题:坏题/缺题剔除分母,过关线随有效题数(>=5题需4对,不足全对)
    private var validScoredKeys: [String] {
        scoredKeys.filter { k in
            guard let q = question(forKey: k) else { return false }
            return coachValid(q)
        }
    }
    private var validTotal: Int { validScoredKeys.count + (isShenlun ? 3 : 0) }
    private var passLine: Int { validTotal >= 5 ? 4 : validTotal }
    private var score: Int {
        var s = validScoredKeys.filter { k in
            isCorrect(k) && session.confidence?[k] != "蒙的" && session.confidence?[k] != "不会"
                && !(k == "mimic" && session.hintUsed)
        }.count
        if isShenlun {
            if session.essayPhase >= 1 { s += 1 } // 初写完成
            if session.essayPhase >= 2 { s += 1 } // 逐采分自查完成(漏项如实标,不扣诚实分)
            if session.essayPhase >= 3 { s += 1 } // 二次重写完成
        }
        return s
    }
    // v91 coachPass:无独立题不放行;正式课至少2道有效独立题;申论以写作段计
    private var indepKeys: [String] { ["ind0", "ind1", "ind2"].filter { validScoredKeys.contains($0) } }
    private var indepAnswered: Int {
        isShenlun ? min(session.essayPhase, 3)
                  : indepKeys.filter { session.answers[$0] != nil }.count
    }
    private var indepScore: Int {
        if isShenlun { return min(session.essayPhase, 3) }
        return indepKeys.filter {
            isCorrect($0) && session.confidence?[$0] != "蒙的"
                && session.confidence?[$0] != "不会"
        }.count
    }
    private var coachPass: Bool {
        if answeredScored <= 0 { return false }
        if !isShenlun && indepAnswered < 2 { return false }
        let need = answeredScored >= 5 ? 4 : Int((Double(answeredScored) * 0.8).rounded(.up))
        return score >= need && indepScore >= min(2, indepAnswered)
    }
    private var finalPass: Bool { coachPass && answeredScored > 0 }
    private var answeredScored: Int {
        var n = validScoredKeys.filter { session.answers[$0] != nil }.count
        if isShenlun { n += min(session.essayPhase, 3) }
        return n
    }
    private var conflictSession: CoachSession? {
        guard let s = CoachStore.load(), !s.finished, s.lessonId != lesson.id else { return nil }
        return s
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                header
                if let c = conflictSession, !overwriteOK, session.answers.isEmpty, session.step == 0 {
                    conflictCard(c)
                } else {
                    if session.step == 0 && !store.reviewDue.isEmpty && !reviewSkipped { reviewStrip }
                    stepContent
                }
            }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 16)
             .frame(maxWidth: 860).frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .scrollDismissesKeyboard(.interactively)
        .hideTabBar()
        .toolbarBackground(.visible, for: .navigationBar)
        .navigationTitle("私教 · \(lesson.id)")
        .keyboardDone()
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { loadOnce() }
        .confirmationDialog("重开本课？当前私教进度清零", isPresented: $confirmRestart,
                            titleVisibility: .visible) {
            Button("重开本课", role: .destructive) { restart() }
            Button("取消", role: .cancel) {}
        }
    }
    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("🧑‍🏫 \(lesson.id) \(lesson.title)").font(.headline)
                    Text("第 \(min(session.step + 1, 8))/8 步 · \(stepNames[min(session.step, 7)]) · 计分题已对 \(score)/\(answeredScored)（共 \(validTotal) 题，\(passLine) 题过关）")
                        .font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                NavigationLink(destination: CoachPickerView().environmentObject(store)) {
                    Text("换一课").font(.caption.bold()).foregroundColor(kTeal)
                }
                Button("重开") { confirmRestart = true }
                    .font(.caption.bold()).foregroundColor(.secondary)
            }
            SafeProgressBar(value: Double(session.step), total: 7)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 6)], alignment: .leading, spacing: 6) {
                ForEach(Array(stepNames.enumerated()), id: \.offset) { i, name in
                    Text("\(i + 1)\(name)").font(.caption2.bold())
                        .padding(.horizontal, 6).padding(.vertical, 5)
                        .frame(maxWidth: .infinity)
                        .background(i == session.step ? kTeal : kTeal.opacity(0.12))
                        .foregroundColor(i == session.step ? .white : kTeal)
                        .cornerRadius(99)
                }
            }
        }.padding().frame(maxWidth: .infinity, alignment: .leading)
         .background(Color(.secondarySystemBackground)).cornerRadius(16)
    }
    private func conflictCard(_ c: CoachSession) -> some View {
        let other = kLessons.first { $0.id == c.lessonId }
        return VStack(alignment: .leading, spacing: 10) {
            Text("你有一节没上完的私教课").font(.headline)
            Text("\(c.lessonId) \(other?.title ?? "") 停在第 \(min(c.step + 1, 8))/8 步。开始本课会覆盖那节的进度；想接着上就返回，从首页「开始今天的训练」进。")
                .font(.subheadline).foregroundColor(.secondary)
            Button("覆盖旧进度，开始本课") { overwriteOK = true; applySegment(); persist() }
                .frame(maxWidth: .infinity).padding()
                .background(kTeal).foregroundColor(.white).cornerRadius(16)
            Button("返回") { dismiss() }.frame(maxWidth: .infinity).foregroundColor(.secondary)
        }.padding().frame(maxWidth: .infinity, alignment: .leading)
         .background(Color(.secondarySystemBackground)).cornerRadius(16)
    }
    // v73:复测提醒只在第一步一行小条,后续步不重复占屏(同步网页v72)
    private var reviewStrip: some View {
        HStack(spacing: 10) {
            Text("⏰ 到期复测 \(store.reviewDue.count) 道").font(.caption.bold())
            Spacer()
            Button("开始复测") {
                Task {
                    let qs = await store.drawReviewQuestions()
                    store.quizCover = QuizCover(title: "到期复测 · 1/3/7天", questions: qs)
                }
            }.font(.caption.bold()).foregroundColor(kTeal)
            Button("稍后") { reviewSkipped = true }
                .font(.caption).foregroundColor(.secondary)
        }.padding(.horizontal, 14).padding(.vertical, 9)
         .frame(maxWidth: .infinity)
         .background(kTeal.opacity(0.10)).cornerRadius(99)
    }
    private func coachReviewQuestions() -> [QuizQ] {
        store.reviewDue.map { r in
            var q = QuizQ(key: r.qid, stem: r.stem, options: r.options, answer: r.answer,
                          explain: r.explain, material: r.material, module: r.module, qid: r.qid)
            q.kpId = r.kpId
            return q
        }
    }
    // AnyView切断8分支类型推断(同TodayTaskRowView.titleLink写法,防云编类型检查超时)
    private var stepContent: some View {
        switch session.step {
        case 0: return AnyView(stepDiag)
        case 1: return AnyView(stepTeach)
        case 2: return AnyView(stepDemo)
        case 3: return AnyView(stepMimic)
        case 4: return AnyView(stepVariant)
        case 5: return isShenlun ? AnyView(stepEssay) : AnyView(stepIndependent)
        case 6: return AnyView(stepFix)
        default: return AnyView(stepFinish)
        }
    }
    // MARK: 8步
    private var stepDiag: some View {
        VStack(alignment: .leading, spacing: 12) {
            coachLine("先摸个底：这题不计分，选错正好知道今天补哪。凭感觉选，别查。")
            if let q = diagQ, coachValid(q) {
                questionCard(key: "diag", q: q, scored: false, tag: "诊断 · 不计分")
            } else {
                Text("本课诊断题数据异常，已隔离，直接进讲解。").font(.subheadline).foregroundColor(.secondary)
            }
            if session.answers["diag"] != nil {
                Text("你自己感觉这课现在是？点一个，我按这个带：").font(.subheadline.bold())
                HStack(spacing: 10) {
                    ForEach(["会", "半会", "不会"], id: \.self) { v in
                        Button(v) { session.diagSelf = v; persist() }
                            .font(.subheadline.bold()).padding(.horizontal, 16).padding(.vertical, 10)
                            .background(session.diagSelf == v ? kTeal : Color(.secondarySystemBackground))
                            .foregroundColor(session.diagSelf == v ? .white : .primary)
                            .cornerRadius(99)
                    }
                }
            }
            nextButton("开始讲解", enabled: (session.answers["diag"] != nil && session.diagSelf != nil) || diagQ == nil || !coachValid(diagQ!)) {
                goStep(1)
            }
        }
    }
// v74 B站抖音静音采样原创改写卡(未看满18点;不抄原题原话)
private func sampleCardText(_ id: String) -> String? {
    switch id {
    case "L4","L31","L32","L33": return "采样改写卡·图推拆元素：先拆元素，再数关系。①圈独立小元素，嵌套也拆；②数种类个数，看位置朝向；③选项逐个对元素，缺一就排。易栽：整图数笔画漏小元素。"
    case "L9","L10","L19","L48","L49","L50","L51","L52": return "采样改写卡·资料结构阅读：先看结构后找数。①扫标题段首尾分块；②圈时间指标分同比环比；③定位再列式，按选项差距定精度。易栽：逐字硬算混绝对相对。"
    case "L13","L21","L61","L62","L63": return "采样改写卡·申论机制：主体—做法—结果连成链。①定任务对象；②划主体动词按事前事中事后排；③主体+动作+效果，逐采分查漏后二次重写。易栽：堆现象套话无流程。"
    case "L1","L23","L24": return "采样改写卡·逻辑填空搭配：先锁搭配对象，再比轻重照应。①圈搭配与关联词定倾向；②排不搭再比轻重色彩；③代入读，卡顿即断裂。易栽：凭语感选高级词。"
    default: return nil
    }
}
    private var stepTeach: some View {
        VStack(alignment: .leading, spacing: 12) {
            coachLine(session.diagSelf == "不会" ? "诊断暴露了起点：我把方法拆成三步慢慢带。" : session.diagSelf == "会" ? "诊断不错：讲解快过，重点看示范怎么走。" : "一句话记住这课，再看方法三步。今天所有题都走这条路。")
            card {
                if let sum = lesson.sum, !sum.isEmpty {
                    Text("本课小结").font(.caption.bold()).foregroundColor(kTeal)
                    RichText(html: sum)
                }
                if let sc = sampleCardText(lesson.id) {
                    Text("采样改写卡（静音采样，未看满）").font(.caption.bold()).foregroundColor(kTeal)
                    Text(sc).font(.subheadline)
                }
                if !lesson.method.isEmpty {
                    Text("打法步骤").font(.caption.bold()).foregroundColor(kTeal)
                    ForEach(Array(lesson.method.prefix(session.diagSelf == "会" ? 1 : 3).enumerated()), id: \.offset) { i, p in
                        HStack(alignment: .top, spacing: 8) {
                            Text("\(i + 1).").bold().foregroundColor(kTeal)
                            RichText(html: p)
                        }.padding(.vertical, 2)
                    }
                }
                let shownSteps = session.diagSelf == "会" ? 1 : 3
                if lesson.method.count > shownSteps {
                    DisclosureGroup("展开其余 \(lesson.method.count - shownSteps) 步（共 \(lesson.method.count) 步）") {
                        ForEach(Array(lesson.method.enumerated().dropFirst(shownSteps)), id: \.offset) { i, p in
                            HStack(alignment: .top, spacing: 8) {
                                Text("\(i + 1).").bold().foregroundColor(kTeal)
                                RichText(html: p)
                            }.padding(.vertical, 2)
                        }
                    }.font(.subheadline)
                }
                if !lesson.intro.isEmpty {
                    DisclosureGroup("本课导入（这类题长什么样）") {
                        ForEach(Array(lesson.intro.enumerated()), id: \.offset) { _, p in
                            RichText(html: p).padding(.vertical, 2)
                        }
                    }.font(.subheadline)
                }
            }
            if let dr = coachDrill(lesson.id, session.variantSeed ?? 1) {
                card {
                    Text("动手练 · \(dr.title)（点错纠偏，点对才走）").font(.caption.bold()).foregroundColor(kTeal)
                    Text(dr.q).font(.subheadline)
                    let rot = abs(session.variantSeed ?? 1) % dr.o.count // 选项轮换防背字母
                    let drillOpts = dr.o.indices.map { dr.o[($0 + rot) % dr.o.count] }
                    let drillAns = (dr.a - rot + dr.o.count) % dr.o.count
                    ForEach(Array(drillOpts.enumerated()), id: \.offset) { i, opt in
                        Button(action: {
                            if i == drillAns { session.drillDone = true; coachWarn = "" }
                            else { coachWarn = "不对：" + dr.wrong + " 再点一次。" }
                            persist()
                        }) {
                            HStack(alignment: .top, spacing: 12) {
                                Text(letter(i)).font(.subheadline.bold())
                                    .frame(width: 30, height: 30)
                                    .background(session.drillDone == true && i == drillAns ? Color.green : Color(.tertiarySystemBackground))
                                    .foregroundColor(session.drillDone == true && i == drillAns ? .white : .primary)
                                    .clipShape(Circle())
                                Text(opt).font(.subheadline).multilineTextAlignment(.leading)
                                Spacer()
                            }.padding(.horizontal, 14).padding(.vertical, 12)
                             .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                             .background(Color(.systemBackground))
                             .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(.separator), lineWidth: 1.5))
                             .cornerRadius(14)
                             .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                    if !coachWarn.isEmpty { Text(coachWarn).font(.subheadline).foregroundColor(.red) }
                    if session.drillDone == true { Text("✅ 动手练对了：\(dr.why)").font(.subheadline).foregroundColor(kTeal) }
                }
            }
            nextButton("懂了，看我示范", enabled: coachDrill(lesson.id, session.variantSeed ?? 1) == nil || session.drillDone == true) { goStep(2) }
        }
    }
    private var stepDemo: some View {
        VStack(alignment: .leading, spacing: 12) {
            coachLine(session.demoPick == nil ? "先别看答案：点任意选项整行预测选哪个，选完锁定，我再示范。" : "已锁定你的预测，对照我怎么排除，再照着做。")
            card {
                Text("示范题 · 不计分").font(.caption.bold()).foregroundColor(kTeal)
                if let data = lesson.data, !data.isEmpty { RichText(html: data, font: .subheadline) }
                RichText(html: demoQ.stem)
                ForEach(Array(demoQ.options.enumerated()), id: \.offset) { i, opt in
                    Button(action: { if session.demoPick == nil { session.demoPick = i; persist() } }) {
                    HStack(alignment: .top, spacing: 12) {
                        Text(letter(i)).font(.subheadline.bold())
                            .frame(width: 30, height: 30)
                            .background(session.demoPick != nil && i == demoQ.answer ? Color.green
                                        : (session.demoPick == i ? Color.red : Color(.tertiarySystemBackground)))
                            .foregroundColor(session.demoPick != nil && (i == demoQ.answer || session.demoPick == i) ? .white : .primary)
                            .clipShape(Circle())
                        RichText(html: opt)
                        Spacer()
                        if session.demoPick != nil && i == demoQ.answer { Text("✓").bold().foregroundColor(.green) }
                        else if session.demoPick == i { Text("✗ 你选的").bold().foregroundColor(.red) }
                    }.padding(.horizontal, 14).padding(.vertical, 12)
                     .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                     .background(session.demoPick != nil && i == demoQ.answer ? Color.green.opacity(0.12)
                                 : (session.demoPick == i ? Color.red.opacity(0.10) : Color(.systemBackground)))
                     .overlay(RoundedRectangle(cornerRadius: 14)
                        .stroke(session.demoPick != nil && i == demoQ.answer ? Color.green
                                : (session.demoPick == i ? Color.red : Color(.separator)), lineWidth: 1.5))
                     .cornerRadius(14)
                     .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                if session.demoPick != nil {
                    Text(session.demoPick == demoQ.answer ? "预测对了，看我怎么走到这一步：" : "预测错了，正好对照我怎么排除：")
                        .font(.subheadline.bold()).foregroundColor(kTeal)
                    Text("解析").font(.caption.bold()).foregroundColor(kTeal)
                    explainParas(demoQ.explain)
                }
            }
            nextButton("轮到我模仿", enabled: session.demoPick != nil) { goStep(3) }
        }
    }
    private var stepMimic: some View {
        VStack(alignment: .leading, spacing: 12) {
            coachLine("照刚才的路子做这题。计分题 1/5，可以点提示，但提示后答对不计掌握。")
            if session.hintUsed {
                card {
                    Text("提示").font(.caption.bold()).foregroundColor(kTeal)
                    RichText(html: hintText, font: .subheadline)
                }
            } else {
                Button("给个提示") { session.hintUsed = true; persist() }
                    .font(.subheadline.bold()).foregroundColor(kTeal)
            }
            questionCard(key: "mimic", q: mimicQ, scored: true, tag: "模仿 · 计分 1/5")
            nextButton("下一题：变式", enabled: session.answers["mimic"] != nil || !coachValid(mimicQ)) { goStep(4) }
        }
    }
    private var hintText: String {
        if lesson.method.indices.contains(1) { return lesson.method[1] }
        return lesson.sum ?? lesson.method.first ?? "回看讲解里的方法第一步。"
    }
    private var stepVariant: some View {
        VStack(alignment: .leading, spacing: 12) {
            coachLine("换个样子再来：方法不变，题面变了。计分题 2/5，这次没提示。")
            if let q = variantQ {
                questionCard(key: "variant", q: q, scored: true, tag: "变式 · 计分 2/5")
            } else {
                Text("本课变式题数据异常，已隔离。").font(.subheadline).foregroundColor(.secondary)
            }
            nextButton(isShenlun ? "下一段：独立写作" : "下一段：独立 3 题",
                       enabled: session.answers["variant"] != nil || variantQ == nil || !coachValid(variantQ!)) {
                goStep(5)
            }
        }
    }
    private var stepIndependent: some View {
        VStack(alignment: .leading, spacing: 12) {
            coachLine("独立做 3 题：无提示，逐题当场批改。计分题 3-5/5。")
            if loadingBank {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("正在从题库抽本课对口题…").font(.subheadline).foregroundColor(.secondary)
                }.padding()
            } else if session.bankQs.count < 2 {
                card {
                    Text(bankError.isEmpty ? "独立题还没抽好。" : bankError)
                        .font(.subheadline).foregroundColor(.red)
                    Button("重新抽题") { Task { await drawBank() } }
                        .font(.subheadline.bold()).foregroundColor(kTeal)
                }
            } else {
                let idx = min(session.indIdx, 2)
                let key = ["ind0", "ind1", "ind2"][idx]
                if let q = question(forKey: key) {
                    let src = (idx == 0 || q.qid == nil) ? "本课内置" : "题库39,276" // 离线兜底内置题如实标注,不冒充题库抽题
                    questionCard(key: key, q: q, scored: true,
                                 tag: "\(src)·知识点:\(lesson.title)·用途:独立·难度:估")
                    Text("独立 \(idx + 1)/3 · 计分 \(idx + 3)/5")
                        .font(.caption).foregroundColor(.secondary)
                    nextButton(idx < 2 ? "下一题" : "独立做完，去纠错",
                               enabled: session.answers[key] != nil || !coachValid(q)) {
                        if idx < 2 { session.indIdx = idx + 1; persist() } else { goStep(6) }
                    }
                }
            }
        }
    }
    // 申论独立段:初写 -> 逐采分自查(方法=采分点,traps=避坑项) -> 二次重写
    private var essayCheckItems: [String] { // v88 查漏8项(含要素错配/字数合规)
        ["审题卡对上了：题型没答偏、限定没丢",
         "要素没错配：成效没误入做法、背景没混入、问题原因对策没串",
         "核心采分点没漏：任务单每部分都写了",
         "每点有材料依据：摘了材料原词，没自编对策",
         "无同义重复：意思相同的只留一条",
         "总括词+具体内容成句，前置词下有动词",
         "字数合规：没超字数，各部分分配合理",
         "表达规范、条理清楚：分条分段，身份口吻对"]
    }
    private var jiagongPhaseEff: Int {
        if let ph = session.jiagongPhase { return ph }
        return (session.essayPhase > 0 || !session.essayDraft.isEmpty) ? 4 : 0 // 旧进度不打回
    }
    private var jiagong: JiagongSet { jiagongSet(session.variantSeed ?? 1) }
    private var shentiPhaseEff: Int {
        if let ph = session.shentiPhase { return ph }
        return (session.essayPhase > 0 || !session.essayDraft.isEmpty) ? 4 : 0 // 旧进度不打回重审
    }
    private func shentiOption(_ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).font(.subheadline).multilineTextAlignment(.leading)
                .padding(.horizontal, 14).padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .background(Color(.systemBackground))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(.separator), lineWidth: 1.5))
                .cornerRadius(14)
        }.buttonStyle(.plain)
    }
    private var stepShenti: some View {
        VStack(alignment: .leading, spacing: 12) {
            if shentiPhaseEff == 0 {
                coachLine("审题第一步 · 判题型：先别读材料。只看题干最后一句，它到底要你交什么？点一个最像的。口诀：问问题找负面，问原因找因为，问对策找要/应。")
                ForEach(Array(kShentiTypes.enumerated()), id: \.offset) { i, t in
                    shentiOption("\(letter(i))  \(t)") {
                        let exp = kShentiExpect[lesson.id] ?? Array(0...5)
                        if exp.contains(i) { session.shentiType = i; session.shentiPhase = 1; coachWarn = "" }
                        else { coachWarn = "这课先按「\(exp.map { kShentiTypes[$0] }.joined(separator: " / "))」练：说因为不是办法，说要才是对策；问问题只找负面。再选一次。" }
                        persist()
                    }
                }
                Button("拿不准，给我提示") { coachWarn = "看题干动词：概括问题=问题类；为什么/成因=原因类；建议/怎么办=对策类；做法经验=成效类；谈理解评价=分析类；写一篇/公文=文章公文类。" }
                    .font(.subheadline.bold()).foregroundColor(kTeal)
            } else if shentiPhaseEff == 1 {
                coachLine("审题第二步 · 圈限定：题干里必须圈住的限定，点你要圈的（至少3个，对象和材料范围不能丢）。")
                ForEach(kShentiLimits, id: \.self) { v in
                    let sel = (session.shentiLimits ?? []).contains(v)
                    Button(action: {
                        var arr = session.shentiLimits ?? []
                        if let ix = arr.firstIndex(of: v) { arr.remove(at: ix) } else { arr.append(v) }
                        session.shentiLimits = arr; coachWarn = ""; persist()
                    }) {
                        HStack { Text(sel ? "☑" : "☐").bold().foregroundColor(sel ? kTeal : .secondary)
                            Text(v).font(.subheadline); Spacer() }
                        .padding(.horizontal, 14).padding(.vertical, 12)
                        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                        .background(sel ? kTeal.opacity(0.12) : Color(.systemBackground))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(sel ? kTeal : Color(.separator), lineWidth: 1.5))
                        .cornerRadius(14)
                    }.buttonStyle(.plain)
                }
                let lims = session.shentiLimits ?? []
                nextButton(lims.count >= 3 && lims.contains(kShentiLimits[0]) && lims.contains(kShentiLimits[1]) ? "圈好了，去分段找点" : "至少圈3个，对象+范围不能丢",
                           enabled: lims.count >= 3 && lims.contains(kShentiLimits[0]) && lims.contains(kShentiLimits[1])) {
                    session.shentiPhase = 2; persist()
                }
            } else if shentiPhaseEff == 2 {
                coachLine("审题第三步 · 分段找点：六类要素（问题/原因/影响/做法/内容/变化）是分类工具不是模板，题干要哪类找哪类，不用找齐六类。动词句不等于对策，结合主语、语境和题干判断：谁做了什么才是做法。带着任务读材料，先看段首段尾，案例只提炼，背景不写。按你刚判的题型，你先找哪类句？")
                ForEach(Array(kShentiFind.enumerated()), id: \.offset) { i, t in
                    shentiOption("\(letter(i))  \(t)") {
                        if let ty = session.shentiType, i != ty {
                            coachWarn = "找点要对题型：你判的是「\(kShentiTypes[ty])」，先找对应句，别把原因当对策、表现当原因。再选。"
                        } else { session.shentiFind = i; session.shentiPhase = 3; coachWarn = "" }
                        persist()
                    }
                }
            } else if shentiPhaseEff == 3 {
                coachLine("审题第四步 · 定任务单：动笔前定四件事——写哪几部分、每部分是什么要素（问题/原因/做法/成效…）、我是谁写给谁（身份口吻）、字数怎么分给各部分。几问就分几部分，每部分分条写。按你判的题型，最后交哪种？")
                ForEach(Array(kShentiOutput.enumerated()), id: \.offset) { i, t in
                    shentiOption("\(letter(i))  \(t)") {
                        if let ty = session.shentiType, i != ty {
                            coachWarn = "输出要对题型：你判的是「\(kShentiTypes[ty])」，交「\(kShentiOutput[ty])」。问题/原因/对策别混交。再选。"
                        } else { session.shentiOutput = i; session.shentiPhase = 4; coachWarn = "" }
                        persist()
                    }
                }
            } else {
                coachLine("审题收尾 · 复述任务单：合上材料，用一句话复述——写哪几部分、每部分什么要素、什么身份、字数怎么分。选对才进材料加工。")
                ForEach(Array(["要什么、不要什么、写成什么样","材料讲了什么就写什么","先想金句和事例再说"].enumerated()), id: \.offset) { i, t in
                    shentiOption("\(letter(i))  \(t)") {
                        if i != 0 { coachWarn = "复述要答清三件事：要什么、不要什么、写成什么样。再选。" }
                        else { session.shentiPhase = 5; coachWarn = "" }
                        persist()
                    }
                }
            }
            if !coachWarn.isEmpty { Text(coachWarn).font(.subheadline).foregroundColor(.red) }
        }
    }
    // v88 材料加工五步示范+3个加工练(判要素+两次短写产出,关键词判定)
    private var stepJiagong: some View {
        VStack(alignment: .leading, spacing: 12) {
            coachLine("材料加工五步：定位原文→提取意思→转化概括→合并同类→总括句+内容。先看示范，再亲手加工三练，短写过关才进初写。")
            card {
                Text("材料 · " + jiagong.title).font(.caption.bold()).foregroundColor(kTeal)
                Text(jiagong.mat).font(.subheadline)
            }
            if jiagongPhaseEff == 0 {
                card {
                    Text("示范加工").font(.caption.bold()).foregroundColor(kTeal)
                    Text(jiagong.demo).font(.subheadline)
                    Text("记住：先定位原句，提取意思，转化成规范词，同类合并，最后总括词+具体内容成句。六类要素只是分类工具，题干要哪类写哪类。")
                        .font(.caption).foregroundColor(.secondary)
                }
                nextButton("开始加工练1：判要素", enabled: true) {
                    session.jiagongPhase = 1; persist()
                }
            } else if jiagongPhaseEff == 1 {
                card {
                    Text(jiagong.q1.title).font(.caption.bold()).foregroundColor(kTeal)
                    Text(jiagong.q1.q).font(.subheadline.bold())
                    ForEach(Array(jiagong.q1.o.enumerated()), id: \.offset) { i, opt in
                        shentiOption("\(letter(i))  \(opt)") {
                            session.jiagongPick = i
                            if i == jiagong.q1.a {
                                session.jiagongPhase = 2; coachWarn = ""
                            } else {
                                coachWarn = jiagong.q1.wrong + " 再选一次。"
                                var arr = session.causes ?? []
                                arr.append(CoachCause(cause: "申论-找错了", day: todayString()))
                                session.causes = arr
                            }
                            persist()
                        }
                    }
                    if session.jiagongPick == jiagong.q1.a {
                        Text(jiagong.q1.why).font(.caption).foregroundColor(kTeal)
                    }
                }
            } else {
                let prod = jiagongPhaseEff == 2 ? jiagong.p1 : jiagong.p2
                card {
                    Text(jiagongPhaseEff == 2 ? "加工练2·提取转化短写" : "加工练3·合并成句短写")
                        .font(.caption.bold()).foregroundColor(kTeal)
                    Text(prod.ask).font(.subheadline)
                    essayEditor(text: jiagongBinding, placeholder: "在这里写采分点…")
                    if let msg = session.jiagongMsg, !msg.isEmpty {
                        Text(msg).font(.subheadline)
                            .foregroundColor(msg.hasPrefix("采分点齐了") ? .green : .red)
                    }
                }
                nextButton("判定这条采分点", enabled: true) {
                    let txt = (jiagongPhaseEff == 2 ? session.jiagongText1 : session.jiagongText2) ?? ""
                    let (ok, msg) = judgeProduce(txt, prod)
                    session.jiagongMsg = msg
                    if ok {
                        session.jiagongPhase = jiagongPhaseEff + 1
                        session.jiagongMsg = nil; coachWarn = ""
                    } else {
                        var arr = session.causes ?? []
                        let cause = msg.contains("要素错配") ? "申论-找错了"
                            : (msg.contains("缺采分点") ? "申论-漏点" : "申论-不会概括")
                        arr.append(CoachCause(cause: cause, day: todayString()))
                        session.causes = arr
                    }
                    persist()
                }
            }
            if !coachWarn.isEmpty { Text(coachWarn).font(.subheadline).foregroundColor(.red) }
        }
    }
    private var jiagongBinding: Binding<String> {
        Binding(get: { (jiagongPhaseEff == 2 ? session.jiagongText1 : session.jiagongText2) ?? "" },
                set: { v in
                    if jiagongPhaseEff == 2 { session.jiagongText1 = v } else { session.jiagongText2 = v }
                    persist()
                })
    }
    private var liuleiDoneEff: Bool {
        if session.liuleiDone == true { return true }
        // 旧进度已进加工/初写不打回补短训
        return jiagongPhaseEff > 0 || session.essayPhase > 0
            || !session.essayDraft.isEmpty
    }
    private var liuleiItems: [LiuleiItem] {
        liuleiPool(lessonId: lesson.id, seed: session.variantSeed ?? 1)
    }
    // 限定/要点常驻任务单:审题后全程可见(题型/限定/找点/定输出/已标要点),可折叠不挡写作
    private var essayTaskBar: some View {
        DisclosureGroup(isExpanded: $taskBarOpen) {
            VStack(alignment: .leading, spacing: 4) {
                if let ty0 = session.shentiType {
                    let ty = min(max(ty0, 0), 5)
                    Text("题型:\(kShentiTypes[ty]) · 限定:\((session.shentiLimits ?? []).isEmpty ? "未圈" : (session.shentiLimits ?? []).joined(separator: "、"))")
                        .font(.caption)
                    Text("找点:\(kShentiCmd[ty])")
                        .font(.caption).foregroundColor(.secondary)
                    Text("定输出:\(kShentiOutput[min(max(session.shentiOutput ?? ty, 0), 5)])")
                        .font(.caption).foregroundColor(.secondary)
                } else {
                    Text("先判题型、圈限定,任务单会常驻在这里,写作时照着写别答偏。")
                        .font(.caption).foregroundColor(.secondary)
                }
                let marked = [session.jiagongText1, session.jiagongText2]
                    .compactMap { $0 }.filter { !$0.isEmpty }
                if !marked.isEmpty {
                    Text("已标要点:\(marked.joined(separator: " / "))")
                        .font(.caption).foregroundColor(kTeal)
                }
                if session.essayPhase >= 1 {
                    let missed = session.essayChecks.values.filter { !$0 }.count
                    Text("自查漏项 \(missed) 项\(session.jcause.map { " · 主错因:\($0)" } ?? "")")
                        .font(.caption).foregroundColor(.secondary)
                }
            }.padding(.top, 4)
        } label: {
            Text("📌 任务单 · 限定与要点常驻").font(.caption.bold()).foregroundColor(kTeal)
        }
        .tightCardPadding()
        .background(kTeal.opacity(0.08)).cornerRadius(14)
    }
    // 六类辨析短训:选类别+指依据,首选计次,选错当场纠偏(写错栏提示),改对才下一题
    private var stepLiulei: some View {
        let items = liuleiItems
        let idx = min(session.liuleiIdx ?? 0, max(items.count - 1, 0))
        return VStack(alignment: .leading, spacing: 12) {
            coachLine("六类辨析短训(\(idx + 1)/\(items.count)):问题/原因/对策/成效/影响/做法依题干裁剪,只练这课会问的。先看问法,再判这句是哪一类,指得出材料依据才算分清。")
            if items.indices.contains(idx) {
                let item = items[idx]
                card {
                    Text(item.ask).font(.caption.bold()).foregroundColor(kTeal)
                    Text("「\(item.sentence)」").font(.subheadline.bold())
                    Text("这句属于哪一类?").font(.caption).foregroundColor(.secondary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)],
                              alignment: .leading, spacing: 8) {
                        ForEach(kLiuleiTypes, id: \.self) { t in
                            let picked = session.liuleiPick.flatMap {
                                kLiuleiTypes.indices.contains($0) ? kLiuleiTypes[$0] : nil
                            }
                            Button(t) { pickLiulei(idx: idx, item: item, picked: t) }
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(picked == t
                                            ? (t == item.answer ? Color.green : Color.red)
                                            : Color(.systemBackground))
                                .foregroundColor(picked == t ? .white : .primary)
                                .overlay(RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color(.separator), lineWidth: 1))
                                .cornerRadius(12)
                        }
                    }
                    if let pickIdx = session.liuleiPick,
                       kLiuleiTypes.indices.contains(pickIdx) {
                        let picked = kLiuleiTypes[pickIdx]
                        if picked == item.answer {
                            Text("✓ 分清了。\(item.why)").font(.caption).foregroundColor(.green)
                        } else {
                            Text("✗ 你选了「\(picked)」,这句是「\(item.answer)」:\(item.why) 写进\(picked)栏就串栏了,重选一次。")
                                .font(.caption).foregroundColor(.red)
                        }
                    }
                }
                nextButton(idx + 1 < items.count ? "下一题"
                           : (segmentLiuleiActive && shentiPhaseEff < 5 ? "辨析完成,去审题四步" : "辨析完成,去材料加工"),
                           enabled: session.liuleiPick.map {
                               kLiuleiTypes.indices.contains($0)
                                   ? kLiuleiTypes[$0] == item.answer : false
                           } ?? false) {
                    if idx + 1 < items.count {
                        session.liuleiIdx = idx + 1; session.liuleiPick = nil
                    } else {
                        session.liuleiDone = true; session.liuleiPick = nil
                    }
                    coachWarn = ""; persist()
                }
            } else {
                nextButton(segmentLiuleiActive && shentiPhaseEff < 5 ? "去审题四步" : "去材料加工", enabled: true) {
                    session.liuleiDone = true; persist()
                }
            }
        }
    }
    private func pickLiulei(idx: Int, item: LiuleiItem, picked: String) {
        session.liuleiPick = kLiuleiTypes.firstIndex(of: picked)
        var counted = session.liuleiCounted ?? []
        if !counted.contains(idx) {
            counted.append(idx); session.liuleiCounted = counted
            store.recordLiulei(picked: picked, answer: item.answer)
            if picked != item.answer {
                var arr = session.causes ?? []
                arr.append(CoachCause(cause: "申论-找错了", day: todayString()))
                session.causes = arr
            }
        }
        persist()
    }
    // 写时即时纠偏:要素写错栏当场提示(不事后才批改)
    private func writeTimeHints(_ text: String) -> [String] {
        guard let ty = session.shentiType, !text.isEmpty else { return [] }
        var hints: [String] = []
        if ty != 1 && (text.contains("因为") || text.contains("由于") || text.contains("根源在于")) {
            hints.append("写时纠偏:出现原因句(因为/由于),本课问的不是原因,原因另栏或删,别串进答案。")
        }
        if (ty == 0 || ty == 3)
            && (text.contains("建议") || text.contains("应当") || text.contains("应该加强")) {
            hints.append("写时纠偏:出现对策句(建议/应当),本课问\(ty == 0 ? "问题" : "做法成效"),对策写进来不加分还挤字数。")
        }
        if ty == 2 && text.contains("成效显著") {
            hints.append("写时纠偏:问对策就写谁做什么,别用成效套话代替具体措施。")
        }
        return hints
    }
    private var stepEssay: some View {
        VStack(alignment: .leading, spacing: 10) {
            essayTaskBar
            // D1 liulei 直达:先练六类,完成(liuleiDoneEff)后回审题链,不标记审题过关
            if segmentLiuleiActive && !liuleiDoneEff {
                stepLiulei
            } else if shentiPhaseEff < 5 {
                stepShenti
            } else if !liuleiDoneEff {
                stepLiulei
            } else if jiagongPhaseEff < 4 {
                stepJiagong
            } else {
            coachLine("申论审题第一步（写前四问）：①判题型——问题找负面/原因找因为/对策找要应；②圈限定——对象、材料范围、身份文体字数；③分段找点——一段一标签，先段首段尾；④定输出——几问分几部分、分条交，先摘材料原词保分再安前置词，帽下必须有动词。审题卡对上再初写，查漏标漏/多/错位。申论独立段不判分：先初写，再逐采分自查查漏，最后二次重写。计分 3-5/5 按完成计，质量去申论页 AI 逐采分批改（只查漏、不判分）。")
            if session.essayPhase == 0 {
                card {
                    Text("初写 · 计分 3/5").font(.caption.bold()).foregroundColor(kTeal)
                    if let ty0 = session.shentiType {
                        let ty = min(max(ty0, 0), 5)
                        Text("审题卡（照这个写，别答偏）：题型「\(kShentiTypes[ty])」· 限定：\((session.shentiLimits ?? []).joined(separator: "、"))。找点：\(kShentiCmd[ty]) 定输出：\(kShentiOutput[min(max(session.shentiOutput ?? ty, 0), 5)])。先摘材料原词保分，再安前置词，帽下必须有动词。")
                            .font(.subheadline).foregroundColor(kTeal)
                    }
                    if let q = ind0Q {
                        if let m = q.material, !m.isEmpty { RichText(html: m, font: .subheadline) }
                        RichText(html: q.stem)
                    }
                    Text("不看选项，用自己的话分条写要点。这就是考场上的采分点。")
                        .font(.caption).foregroundColor(.secondary)
                    // 材料原句→要点句→成段 三格最小支架(只给走法,不代写)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("三格支架:①材料原句先定位摘原词 → ②要点句:总括词+主体动词+具体内容 → ③成段:同类合并分条,每条帽下有动词。")
                            .font(.caption).foregroundColor(kTeal)
                        Text("示范句:\(jiagong.p1.model)")
                            .font(.caption).foregroundColor(.secondary)
                    }
                    essayEditor(text: draftBinding, placeholder: "在这里初写…")
                    ForEach(writeTimeHints(session.essayDraft), id: \.self) { h in
                        Text(h).font(.caption).foregroundColor(.orange)
                    }
                    Text("提交前检查:限定没丢 · 要素没串栏 · 每部分都写了 · 分条成句 · 字数合规。")
                        .font(.caption).foregroundColor(.secondary)
                    Text("\(session.essayDraft.trimmingCharacters(in: .whitespacesAndNewlines).count) 字（至少 20 字）")
                        .font(.caption).foregroundColor(.secondary)
                }
                nextButton("初写完成，逐采分自查",
                           enabled: session.essayDraft.trimmingCharacters(in: .whitespacesAndNewlines).count >= 20) {
                    session.essayPhase = 1; persist()
                }
            } else if session.essayPhase == 1 {
                card {
                    Text("逐采分自查 · 计分 4/5").font(.caption.bold()).foregroundColor(kTeal)
                    Text("逐项表态：初写里做到了点「做到」，没做到点「漏了」。如实标，漏项就是二次重写要补的。")
                        .font(.caption).foregroundColor(.secondary)
                    ForEach(Array(essayCheckItems.enumerated()), id: \.offset) { i, item in
                        VStack(alignment: .leading, spacing: 6) {
                            RichText(html: item, font: .subheadline)
                            HStack(spacing: 10) {
                                checkChip(i, true, "做到 ✓")
                                checkChip(i, false, "漏了 ✗")
                            }
                        }.padding(.vertical, 4)
                    }
                    Text("已表态 \(session.essayChecks.count)/\(essayCheckItems.count) · 漏 \(session.essayChecks.values.filter { !$0 }.count) 项")
                        .font(.caption).foregroundColor(.secondary)
                }
                if session.essayChecks.count >= essayCheckItems.count {
                    card {
                        Text("错因自查：这次最主要栽在哪？选一个，补练方向随之定。")
                            .font(.subheadline.bold())
                        ForEach(kJiagongCauses, id: \.0) { cause, fix in
                            Button(action: {
                                if session.jcause != cause {
                                    session.jcause = cause
                                    var arr = session.causes ?? []
                                    arr.append(CoachCause(cause: "申论-" + cause, day: todayString()))
                                    session.causes = arr
                                }
                                persist()
                            }) {
                                HStack(alignment: .top, spacing: 8) {
                                    Text(session.jcause == cause ? "●" : "○")
                                        .foregroundColor(session.jcause == cause ? kTeal : .secondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(cause).font(.subheadline.bold())
                                        Text(fix).font(.caption).foregroundColor(.secondary)
                                    }
                                    Spacer()
                                }.padding(.vertical, 4)
                            }.buttonStyle(.plain)
                        }
                    }
                }
                nextButton("自查完成，二次重写",
                           enabled: session.essayChecks.count >= essayCheckItems.count
                               && session.jcause != nil) {
                    if session.essayRewrite.isEmpty { session.essayRewrite = session.essayDraft }
                    session.essayPhase = 2; persist()
                }
            } else {
                card {
                    Text("二次重写 · 计分 5/5").font(.caption.bold()).foregroundColor(kTeal)
                    let missed = essayCheckItems.enumerated().filter { session.essayChecks[String($0.offset)] == false }
                    if missed.isEmpty {
                        Text("自查无漏项：重写时把表述再压紧一遍，分条更清楚。")
                            .font(.subheadline).foregroundColor(.secondary)
                    } else {
                        Text("这次必须补上 \(missed.count) 个漏项：").font(.subheadline.bold())
                        ForEach(Array(missed), id: \.offset) { _, item in
                            RichText(html: "• " + item, font: .subheadline)
                        }
                    }
                    DisclosureGroup("对照初写") {
                        Text(session.essayDraft).font(.subheadline).padding(.vertical, 2)
                    }.font(.subheadline)
                    if jiagongPhaseEff >= 4, let mine = session.jiagongText1, !mine.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("好句对照（加工练示范句）").font(.caption.bold()).foregroundColor(kTeal)
                            Text("你写的：" + mine).font(.caption)
                            Text("示范：" + jiagong.p1.model).font(.caption).foregroundColor(kTeal)
                            Text("对照看：总括词有没有、采分点全不全、有没有自行发挥。")
                                .font(.caption).foregroundColor(.secondary)
                        }
                    }
                    essayEditor(text: rewriteBinding, placeholder: "在这里二次重写…")
                    ForEach(writeTimeHints(session.essayRewrite), id: \.self) { h in
                        Text(h).font(.caption).foregroundColor(.orange)
                    }
                    Text("\(session.essayRewrite.trimmingCharacters(in: .whitespacesAndNewlines).count) 字")
                        .font(.caption).foregroundColor(.secondary)
                    Text("写完去底部「申论」页签选同题型真题，粘贴重写稿让 AI 逐采分批改：只查漏、不判分。")
                        .font(.caption).foregroundColor(kTeal)
                }
                nextButton("重写完成，去纠错",
                           enabled: session.essayRewrite.trimmingCharacters(in: .whitespacesAndNewlines).count >= 20
                               && session.essayRewrite.trimmingCharacters(in: .whitespacesAndNewlines)
                                   != session.essayDraft.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    session.essayPhase = 3; goStep(6)
                }
            }
            }
        }
    }
    private var coachNoteBinding: Binding<String> {
        Binding(get: { coachNoteText }, set: { coachNoteText = $0 })
    }
    private var draftBinding: Binding<String> {
        Binding(get: { session.essayDraft },
                set: { session.essayDraft = $0; persist() })
    }
    private var rewriteBinding: Binding<String> {
        Binding(get: { session.essayRewrite },
                set: { session.essayRewrite = $0; persist() })
    }
    private func essayEditor(text: Binding<String>, placeholder: String) -> some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: text).frame(minHeight: 150)
            if text.wrappedValue.isEmpty {
                Text(placeholder).foregroundColor(.secondary).padding(.top, 8).padding(.leading, 5)
            }
        }.padding(6).background(Color(.systemBackground)).cornerRadius(10)
         .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(.separator), lineWidth: 1))
    }
    private func checkChip(_ i: Int, _ value: Bool, _ label: String) -> some View {
        let selected = session.essayChecks[String(i)] == value
        return Button(label) { session.essayChecks[String(i)] = value; persist() }
            .font(.caption.bold()).padding(.horizontal, 12).padding(.vertical, 8)
            .background(selected ? (value ? Color.green : Color.red) : Color(.secondarySystemBackground))
            .foregroundColor(selected ? .white : .primary)
            .cornerRadius(99)
    }
    private var wrongScoredKeys: [String] {
        validScoredKeys.filter { session.answers[$0] != nil && !isCorrect($0) }
    }
    private var stepFix: some View {
        VStack(alignment: .leading, spacing: 12) {
            coachLine(isShenlun ? "最后看易错点，确认重写稿避开了这些坑。"
                                : "看看最容易栽的坑，再把错题二次改对。改对不等于掌握，错题仍进复测。")
            card {
                Text("易错点").font(.caption.bold()).foregroundColor(kTeal)
                ForEach(Array(lesson.traps.enumerated()), id: \.offset) { _, p in
                    HStack(alignment: .top, spacing: 8) {
                        Text("•").bold().foregroundColor(kTeal)
                        RichText(html: p)
                    }
                }
            }
            if isShenlun {
                card {
                    Text("初写 vs 二次重写").font(.caption.bold()).foregroundColor(kTeal)
                    DisclosureGroup("看初写") {
                        Text(session.essayDraft).font(.subheadline).padding(.vertical, 2)
                    }.font(.subheadline)
                    DisclosureGroup("看二次重写") {
                        Text(session.essayRewrite).font(.subheadline).padding(.vertical, 2)
                    }.font(.subheadline)
                    Text("去底部「申论」页签：选同题型真题写作，AI 逐采分批改只查漏、不判分；批改后按弱项改二稿。")
                        .font(.caption).foregroundColor(kTeal)
                }
                nextButton("去结课", enabled: true) { goStep(7) }
            } else if let redoKey = wrongScoredKeys.first, let q = question(forKey: redoKey) {
                card {
                    Text("错题回顾 · 补选错因").font(.caption.bold()).foregroundColor(kTeal)
                    ForEach(wrongScoredKeys, id: \.self) { k in
                        if let wq = question(forKey: k) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("\(keyName(k))：\(session.errTags[k].map { errName($0) } ?? "还没选错因")")
                                    .font(.subheadline.bold())
                                if session.errTags[k] == nil {
                                    ErrTagRow(selected: errBinding(key: k, q: wq))
                                }
                            }.padding(.vertical, 2)
                        }
                    }
                }
                Text("二次改 1 题（不计分）：刚才错的这题，遮住解析重新选。")
                    .font(.subheadline.bold())
                questionCard(key: "redo", q: q, scored: false, tag: "二次改 · 不计分")
                nextButton("去结课", enabled: session.answers["redo"] != nil) { goStep(7) }
            } else {
                card {
                    Text("计分题全对，没有要二次改的题。易错点再扫一遍，别在考场上栽。")
                        .font(.subheadline).foregroundColor(.secondary)
                }
                nextButton("去结课", enabled: true) { goStep(7) }
            }
        }
    }
    private func keyName(_ key: String) -> String {
        ["mimic": "模仿", "variant": "变式", "ind0": "独立1", "ind1": "独立2", "ind2": "独立3"][key] ?? key
    }
    private var stepFinish: some View {
        let passed = finalPass
        return VStack(alignment: .leading, spacing: 12) {
            coachLine(passed ? "过关。今天这课的方法你已经能自己走一遍了。"
                             : "还没过关，不硬进下一课。明天我用同型题再带你一遍。")
            card {
                Text(passed ? "🎉 结课过关 \(score)/\(validTotal)" : "结课 \(score)/\(validTotal) · 未过关（\(passLine)/\(validTotal) 过关）")
                    .font(.title3.bold()).foregroundColor(passed ? .green : .red)
                ForEach(validScoredKeys, id: \.self) { k in
                    HStack(spacing: 8) {
                        Text(isCorrect(k) ? "✓" : "✗").bold()
                            .foregroundColor(isCorrect(k) ? .green : .red)
                        Text(keyName(k)).font(.subheadline)
                        if !isCorrect(k), let code = session.errTags[k] {
                            Text("错因：\(errName(code))").font(.caption).foregroundColor(.secondary)
                        }
                        Spacer()
                    }
                }
                if isShenlun {
                    Text("申论计分：模仿 1 + 变式 1 + 初写 1 + 逐采分自查 1 + 二次重写 1。自查漏 \(session.essayChecks.values.filter { !$0 }.count) 项，去申论页 AI 逐采分批改查漏（不判分）。")
                        .font(.caption).foregroundColor(.secondary)
                }
                if session.hintUsed {
                    Text("模仿步用了提示：该题不计掌握分；独立段无提示做对才算真会。")
                        .font(.caption).foregroundColor(.secondary)
                }
                Divider()
                Text("复测排期 1/3/7/14 天").font(.subheadline.bold())
                Text("错题已进错题本与复测队列：\(addDaysString(1)) 空白重做，答对后依次 \(addDaysString(3))、\(addDaysString(7)) 再测；私教同型复测排在 \(passed ? addDaysString(14) : addDaysString(1))\(passed ? "" : "（未过关，明天同型再带）")，到时首页私教卡会提醒。")
                    .font(.caption).foregroundColor(.secondary)
            }
            card {
                Text("一句话经验（可选，存进经验树）").font(.caption.bold()).foregroundColor(kTeal)
                TextField("这课最容易栽在哪？一句话…", text: coachNoteBinding)
                    .textFieldStyle(.roundedBorder)
                Button("存经验") {
                    let t = coachNoteText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty {
                        var arr = session.notes ?? []
                        arr.append(CoachNote(note: t, cause: session.jcause.map { "申论-" + $0 } ?? "",
                                             day: todayString()))
                        session.notes = arr; coachNoteText = ""
                        persist()
                        _ = store.coachWriteback(); store.saveAll()
                    }
                }.font(.subheadline.bold()).foregroundColor(kTeal)
            }
            Button("完成，返回") { dismiss() }
                .frame(maxWidth: .infinity).padding()
                .background(kTeal).foregroundColor(.white).cornerRadius(16)
                .font(.headline)
            if let nxt = nextLessonInSequence {
                NavigationLink(destination: CoachView(lesson: nxt).environmentObject(store)) {
                    Text(passed ? "下一课私教：\(nxt.id) \(nxt.title) ›" : "先看下一课（不建议跳）›")
                        .font(.subheadline.bold()).foregroundColor(kTeal)
                        .frame(maxWidth: .infinity).padding()
                        .background(kTeal.opacity(0.12)).cornerRadius(16)
                }
            }
            HStack(spacing: 16) {
                Button("再练一遍本课") { restart() }.foregroundColor(kTeal)
                NavigationLink(destination: CoachPickerView().environmentObject(store)) {
                    Text("66课选课 ›").foregroundColor(kTeal)
                }
                Spacer()
            }.font(.subheadline.bold())
        }
    }
    private var nextLessonInSequence: Lesson? {
        let seq = lessonSequence()
        guard let i = seq.firstIndex(where: { $0.id == lesson.id }), i + 1 < seq.count else { return nil }
        return seq[i + 1]
    }
    // MARK: 通用件
    private func letter(_ i: Int) -> String { ["A", "B", "C", "D", "E", "F"][min(max(i, 0), 5)] }
    // 解析分段(同步网页v72 paras):按句切,约两句一段,不再一堵墙
    private func coachParas(_ text: String) -> [String] {
        let plain = text.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        var parts: [String] = []; var buf = ""
        for ch in plain {
            buf.append(ch)
            if "。！？；".contains(ch) { parts.append(buf); buf = "" }
        }
        if !buf.trimmingCharacters(in: .whitespaces).isEmpty { parts.append(buf) }
        var out: [String] = []; var cur = ""
        for x in parts {
            cur += x
            if cur.count >= 56 { out.append(cur.trimmingCharacters(in: .whitespaces)); cur = "" }
        }
        if !cur.trimmingCharacters(in: .whitespaces).isEmpty {
            out.append(cur.trimmingCharacters(in: .whitespaces))
        }
        return out.isEmpty ? [text] : out
    }
    private func explainParas(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(coachParas(text).enumerated()), id: \.offset) { _, p in
                RichText(html: p, font: .subheadline)
            }
        }
    }
    private func coachLine(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("🧑‍🏫").font(.title3)
            Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            Spacer()
        }.tightCardPadding().frame(maxWidth: .infinity, alignment: .leading)
         .background(kTeal.opacity(0.10)).cornerRadius(16)
    }
    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) { content() }
            .tightCardPadding().frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemBackground)).cornerRadius(16)
    }
    private func nextButton(_ title: String, enabled: Bool,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.headline).frame(maxWidth: .infinity).padding()
                .background(enabled ? kTeal : Color.gray.opacity(0.35))
                .foregroundColor(.white).cornerRadius(16)
        }.disabled(!enabled)
    }
    private func errBinding(key: String, q: QuizQ) -> Binding<String?> {
        Binding(get: { session.errTags[key] },
                set: { code in if let code = code { setErr(key: key, q: q, code: code) } })
    }
    private func questionCard(key: String, q: QuizQ, scored: Bool, tag: String) -> some View {
        let picked = session.answers[key]
        return card {
            Text(tag).font(.caption.bold()).foregroundColor(kTeal)
            if !coachValid(q) {
                Text("这道题数据异常，已隔离，不计分。").font(.subheadline).foregroundColor(.red)
            } else {
                if let m = q.material, !m.isEmpty { RichText(html: m, font: .subheadline) }
                RichText(html: q.stem)
                if picked == nil && scored {
                    Text("👆 先点把握度，选项才能点（蒙对不算掌握）").font(.caption.bold()).foregroundColor(kTeal)
                    HStack(spacing: 10) {
                        ForEach(["确定", "不确定", "蒙的", "不会"], id: \.self) { v in
                            Button(v) {
                                var m = session.confidence ?? [:]; m[key] = v
                                session.confidence = m; persist()
                            }
                            .font(.caption.bold()).padding(.horizontal, 14).padding(.vertical, 9)
                            .background(session.confidence?[key] == v ? kTeal : Color(.secondarySystemBackground))
                            .foregroundColor(session.confidence?[key] == v ? .white : .primary)
                            .cornerRadius(99)
                        }
                    }
                } else if picked == nil {
                    Text("先自己选一个，选完当场批改 👇").font(.caption.bold()).foregroundColor(kTeal)
                }
                ForEach(Array(q.options.enumerated()), id: \.offset) { i, opt in
                    Button(action: { pick(key: key, q: q, idx: i, scored: scored) }) {
                        HStack(alignment: .top, spacing: 12) {
                            Text(letter(i)).font(.subheadline.bold())
                                .frame(width: 30, height: 30)
                                .background(picked != nil && i == q.answer ? Color.green
                                            : Color(.tertiarySystemBackground))
                                .foregroundColor(picked != nil && i == q.answer ? .white : .primary)
                                .clipShape(Circle())
                            RichText(html: opt)
                            Spacer()
                            if picked != nil && i == q.answer {
                                Text("✓").bold().foregroundColor(.green)
                            } else if picked == i {
                                Text("✗").bold().foregroundColor(.red)
                            }
                        }.padding(.horizontal, 14).padding(.vertical, 12)
                         .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                         .background(picked != nil && i == q.answer ? Color.green.opacity(0.12)
                                     : (picked == i ? Color.red.opacity(0.10) : Color(.systemBackground)))
                         .overlay(RoundedRectangle(cornerRadius: 14)
                            .stroke(picked != nil && i == q.answer ? Color.green
                                    : (picked == i ? Color.red : Color(.separator)), lineWidth: 1.5))
                         .cornerRadius(14)
                         .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                     .disabled(picked == nil && scored && session.confidence?[key] == nil)
                     .opacity(picked == nil && scored && session.confidence?[key] == nil ? 0.45 : 1)
                }
                if let pk = picked {
                    Text(pk == q.answer ? ((session.confidence?[key] == "蒙的" || session.confidence?[key] == "不会") ? "蒙对了，不算掌握" : "选对了 ✓") : "选错了 ✗ 看解析错在哪一步")
                        .bold().foregroundColor(pk == q.answer ? .green : .red)
                    if !q.explain.isEmpty { explainParas(q.explain) }
                    if scored && (pk != q.answer || session.confidence?[key] == "蒙的" || session.confidence?[key] == "不会") {
                        ErrTagRow(selected: errBinding(key: key, q: q))
                        if let code = session.errTags[key] {
                            Text(errAdvice(code)).font(.caption).foregroundColor(.secondary)
                        }
                    }
                }
            }
        }
    }
    // MARK: 状态流转
    // D1 segment 定位:申论链在 step5 内依次 审题(shentiPhase<5)->六类(!liuleiDoneEff)->加工->写作。
    // 存档位置已到/已过目标段则保留续学;未到则跳 step5(essay 自然落审题,liulei 用临时开关越过未完审题展示)。
    // 不写 answers/不标记前置步过关,不改过关/复测门槛;旧入口 segment=nil 不进此函数逻辑。
    private func applySegment() {
        guard isShenlun, let segment = segment, !session.finished else { return }
        // 位置序:0 通用前段(step<5) 1 审题 2 六类 3 加工/写作 4 纠错/结课(step>5)
        let rank: Int
        if session.step < 5 { rank = 0 }
        else if session.step > 5 { rank = 4 }
        else if shentiPhaseEff < 5 { rank = 1 }
        else if !liuleiDoneEff { rank = 2 }
        else { rank = 3 }
        if segment == "essay" {
            if rank < 1 { session.step = 5; persist() }
        } else if segment == "liulei" {
            if rank < 2 {
                session.step = 5
                segmentLiuleiActive = true
                persist()
            }
        }
    }
    private func loadOnce() {
        if loaded { return }
        loaded = true
        if let s = CoachStore.load(), s.lessonId == lesson.id, !s.finished || s.day == todayString() {
            session = s
        }
        // v82 自查清单前置3项:旧勾选下标后移3,防错位(只迁一次,迁后shentiPhase落盘标记)
        if isShenlun && session.shentiPhase == nil && !session.essayChecks.isEmpty {
            var shifted: [String: Bool] = [:]
            for (k, v) in session.essayChecks { if let i = Int(k) { shifted[String(i + 3)] = v } }
            session.essayChecks = shifted
            session.shentiPhase = session.essayDraft.isEmpty && session.essayPhase == 0 ? 0 : 4
            persist()
        }
        if session.variantSeed == nil {
            var h = 7
            for u in (lesson.id + session.day).unicodeScalars { h = h &* 31 &+ Int(u.value) }
            session.variantSeed = abs(h % 999999) + 1
        }
        // D1 直达定位:有其他课未完进度(conflictCard)时先不跳不落盘,用户确认覆盖后在按钮里定位
        if conflictSession == nil { applySegment() }
        if session.step == 5 && !isShenlun && session.bankQs.count < 2 {
            Task { await drawBank() }
        }
        if session.step >= 7 && !session.finished { finish() }
    }
    private func persist() {
        var s = session
        s.updatedAt = Date().timeIntervalSince1970 * 1000
        CoachStore.save(s)
    }
    private func pick(key: String, q: QuizQ, idx: Int, scored: Bool) {
        guard session.answers[key] == nil, coachValid(q) else { return }
        session.answers[key] = idx
        if scored {
            var qq = q
            qq.kpId = kpIdForLesson(lesson.id)
            store.recordQuizQ(qq, correct: idx == q.answer,
                              confidence: session.confidence?[key],
                              seenAfter: true,
                              hint: key == "mimic" && session.hintUsed,
                              stage: key.hasPrefix("ind") ? "coach-ind" : "coach",
                              picked: idx)
        }
        persist()
    }
    private func setErr(key: String, q: QuizQ, code: String) {
        let prev = session.errTags[key]
        session.errTags[key] = code
        store.tagErr(qid: q.key, code: code)
        if prev != code { // v91 错因回写源(增量去重靠coachIngested)
            var arr = session.causes ?? []
            arr.append(CoachCause(cause: code, day: todayString()))
            session.causes = arr
        }
        persist()
    }
    private func goStep(_ step: Int) {
        session.step = min(max(step, 0), 7)
        if session.step == 5 && !isShenlun && session.bankQs.count < 2 {
            Task { await drawBank() }
        }
        if session.step >= 7 { finish() }
        persist()
    }
    private func finish() {
        guard !session.finished else { return }
        session.finished = true
        session.day = todayString()
        store.recordCoachLesson(id: lesson.id, title: lesson.title,
                                score: score, total: max(validTotal, 1), passLine: passLine,
                                passed: finalPass)
        CoachStore.setRetest(lesson.id, finalPass ? addDaysString(14) : addDaysString(1))
        persist()
        _ = store.coachWriteback() // v91 错因->ERR_*、笔记->经验树
        store.coachBackup = store.coachBackupCapture()
        store.saveAll()
        store.checkinToday()
        persist()
    }
    private func restart() {
        session = CoachSession(lessonId: lesson.id)
        session.variantSeed = Int.random(in: 1...999999) // v77 重开换洗牌种子
        segmentLiuleiActive = false // D1 重开恢复旧步序,不再越过审题
        overwriteOK = true
        persist()
    }
    // 独立段抽题:复用随堂测drawLessonQuestions(对口池真题优先),过滤坏题/已用题干,不足用内置题兜底
    private func drawBank() async {
        guard !isShenlun, session.bankQs.count < 2, !loadingBank else { return }
        loadingBank = true; bankError = ""
        var pool: [QuizQ] = []
        if let drawn = try? await drawLessonQuestions(lesson, store: store) { pool = drawn }
        var usedStems: Set<String> = [lesson.ex.s, mimicQ.stem]
        if let q = diagQ { usedStems.insert(q.stem) }
        if let q = variantQ { usedStems.insert(q.stem) }
        if let q = ind0Q { usedStems.insert(q.stem) }
        var pickedQs: [QuizQ] = []
        for q in pool where pickedQs.count < 2 {
            if coachValid(q) && !usedStems.contains(q.stem)
                && !pickedQs.contains(where: { $0.stem == q.stem }) {
                var qq = q
                qq.kpId = kpIdForLesson(lesson.id)
                pickedQs.append(qq)
            }
        }
        if pickedQs.count < 2 {
            for b in lesson.quiz.dropFirst(3) where pickedQs.count < 2 {
                let q = builtinQ(b)
                if coachValid(q) && !usedStems.contains(q.stem)
                    && !pickedQs.contains(where: { $0.stem == q.stem }) {
                    pickedQs.append(q)
                }
            }
        }
        if pickedQs.count < 2 {
            for l in lessonSequence() where l.mod == lesson.mod && l.id != lesson.id && pickedQs.count < 2 {
                for b in l.quiz where pickedQs.count < 2 {
                    var q = QuizQ(key: stableIntKey(b.s, b.o, b.a), stem: b.s, options: b.o,
                                  answer: b.a, explain: b.w, material: b.d ?? l.data,
                                  module: lesson.mod, qid: nil)
                    q.kpId = kpIdForLesson(lesson.id)
                    if coachValid(q) && !usedStems.contains(q.stem)
                        && !pickedQs.contains(where: { $0.stem == q.stem }) {
                        pickedQs.append(q)
                    }
                }
            }
        }
        if pickedQs.count < 2 {
            bankError = "独立题没抽够 2 道，请联网后点重新抽题。"
        } else {
            session.bankQs = pickedQs
            persist()
        }
        loadingBank = false
    }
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
    @EnvironmentObject var theme: ThemeStore
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    func dismissSZ() { dismiss() }
    @State private var data: SZData? = nil
    @State private var source = ""
    @State private var loading = true
    @State private var failed = false
    @State private var quiz: [QuizQ]? = nil
    @State private var quizMode = "random"
    @State private var selMonth: Int? = nil
    @State private var szQuery = ""
    @State private var starOnly = false
    @State private var szLimit = 20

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
                                    .font(.caption).foregroundColor(kTeal)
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
                                        onFinish: { score, total in finishQuiz(score: score, total: total, qs: qs) },
                                        sessionKind: "sz") // 杀进程恢复时错题 id 进 szWrong
                                }) {
                                    Text("进入刷题（\(qs.count) 道）").foregroundColor(kTeal).bold()
                                }
                            }
                        }.padding(.vertical, 4)
                    }
                    Section {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(Array(d.months.enumerated()), id: \.offset) { idx, mo in
                                    if !mo.items.isEmpty {
                                        Button("\(mo.label) \(mo.items.count)") { selMonth = idx; szQuery = ""; szLimit = 20 }
                                            .font(.caption).bold()
                                            .foregroundColor((selMonth ?? (d.months.lastIndex(where: { !$0.items.isEmpty }) ?? 0)) == idx ? .white : kTeal)
                                            .padding(.horizontal, 12).padding(.vertical, 7)
                                            .background((selMonth ?? (d.months.lastIndex(where: { !$0.items.isEmpty }) ?? 0)) == idx ? kTeal : kTeal.opacity(0.14))
                                            .cornerRadius(999).buttonStyle(.plain)
                                    }
                                }
                            }.padding(.vertical, 2)
                        }
                        HStack(spacing: 8) {
                            TextField("搜索时政关键词", text: $szQuery)
                                .textFieldStyle(.roundedBorder).font(.subheadline)
                            Button(starOnly ? "★ 只看星标" : "只看星标") { starOnly.toggle() }
                                .font(.caption).bold()
                                .foregroundColor(starOnly ? .white : kTeal)
                                .padding(.horizontal, 10).padding(.vertical, 7)
                                .background(starOnly ? kTeal : kTeal.opacity(0.14))
                                .cornerRadius(999).buttonStyle(.plain)
                        }
                    }
                    let curIdx = selMonth ?? (d.months.lastIndex(where: { !$0.items.isEmpty }) ?? 0)
                    let cur = d.months.indices.contains(curIdx) ? d.months[curIdx] : nil
                    let shown: [(String, SZItem)] = {
                        var base: [(String, SZItem)] = []
                        if szQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                            if let cur { base = cur.items.map { (cur.label, $0) } }
                        } else {
                            for mo in d.months { for it in mo.items where (it.t + it.s + it.p).contains(szQuery) { base.append((mo.label, it)) } }
                        }
                        return starOnly ? base.filter { $0.1.star } : base
                    }()
                    Section(header: Text(szQuery.isEmpty ? "2026 年 \(cur?.label ?? "") · \(shown.count) 条" : "搜索结果 · \(shown.count) 条")) {
                        if shown.isEmpty { Text("没有符合的条目").font(.caption).foregroundColor(.secondary) }
                        ForEach(Array(shown.prefix(szLimit).enumerated()), id: \.offset) { _, pair in
                            NavigationLink(destination: SZItemView(month: pair.0, item: pair.1)) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("\(pair.0) \(pair.1.d) 日 · \(pair.1.t)\(pair.1.star ? " ★" : "")").font(.subheadline)
                                    Text(pair.1.s).font(.caption).foregroundColor(.secondary).lineLimit(2)
                                }
                            }
                        }
                    }
                    if shown.count > szLimit {
                        Section { Button("加载更多（已显示 \(szLimit)/\(shown.count)）") { szLimit += 20 }
                            .foregroundColor(kTeal).bold() }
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
        .tightList()
        .navigationTitle("每月时政")
        .keyboardDone()
        .navigationBarBackButtonHidden(true)
        .toolbar { ToolbarItem(placement: .navigationBarLeading) {
            Button { dismissSZ() } label: { Label("返回", systemImage: "chevron.left") }
        } }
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
            guard let url = URL(string: kSupabaseURL + path) else { throw NSError(domain: "sz", code: -1) }
            var req = URLRequest(url: url)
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
    @EnvironmentObject var theme: ThemeStore
    let month: String
    let item: SZItem
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("\(month) \(item.d) 日\(item.star ? " · ★ 本月最重要" : "")")
                    .font(.caption).foregroundColor(kTeal)
                Text(item.t).font(.title3).bold()
                Text(item.s)
                VStack(alignment: .leading, spacing: 6) {
                    Text("考点").font(.headline).foregroundColor(kTeal)
                    Text(item.p).font(.subheadline)
                }.padding().background(Color(.secondarySystemBackground)).cornerRadius(16)
                if let c = item.c, !c.isEmpty {
                    Text("⚠ \(c)").font(.caption).foregroundColor(kTeal)
                }
                if let url = URL(string: item.url), !item.url.isEmpty {
                    Link("来源：\(item.src) ↗", destination: url).font(.caption)
                } else {
                    Text("来源：\(item.src)（未取得确切全文链接）").font(.caption).foregroundColor(.secondary)
                }
            }.padding()
        }.hideTabBar()
        .navigationTitle("时政条目")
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
    @EnvironmentObject var theme: ThemeStore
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
            if store.mockHistory.isEmpty && store.mockProgress == nil {
                Section {
                    CompactEmptyView(text: "还没模考过:先摸底一套定位弱项,不计时也行,成绩趋势会在这里显示。")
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
        }.tightList()
        .navigationTitle("模拟考试")
    }
}

struct MockTrendView: View {
    @EnvironmentObject var theme: ThemeStore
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
        .hideTabBar()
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
    @EnvironmentObject var theme: ThemeStore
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
    @State private var pendingReview: [QuizQ] = []
    @State private var pendingErrTags: [String: String] = [:]
    @State private var pendingDiag: MockDiag? = nil
    @State private var pendingEvents: [AttemptEvent] = []
    @State private var showAllWeak = false
    @State private var subcatMap: [Int: String] = [:]
    @State private var qEnteredAt = Date()
    @State private var pendingHistory: MockHistoryItem? = nil
    @State private var pendingClearOnly = false
    @State private var pendingRecordId = UUID().uuidString
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    init(progress: MockProgress) {
        var p = progress
        if p.picked.count < p.items.count {
            p.picked += Array(repeating: -1, count: p.items.count - p.picked.count)
        }
        if p.marked.count < p.items.count {
            p.marked += Array(repeating: false, count: p.items.count - p.marked.count)
        }
        var conf = p.confidence ?? []
        if conf.count < p.items.count { conf += Array(repeating: "", count: p.items.count - conf.count) }
        p.confidence = conf
        var qt = p.qTimes ?? []
        if qt.count < p.items.count { qt += Array(repeating: 0, count: p.items.count - qt.count) }
        p.qTimes = qt
        p.idx = min(max(p.idx, 0), max(p.items.count - 1, 0))
        _prog = State(initialValue: p)
    }

    var remaining: Int {
        if prog.paused { return prog.remaining }
        if let dl = prog.deadline { return max(0, Int(ceil(dl - now.timeIntervalSince1970))) }
        return prog.remaining
    }
    var score: Int { // v91 隔离题不计模考分
        zip(prog.items, prog.picked).filter { $0.1 == $0.0.a && !isIsolatedQ($0.0.id) }.count
    }
    var unanswered: [Int] { prog.picked.indices.filter { prog.picked[$0] < 0 } }
    func fmtClock(_ s: Int) -> String { String(format: "%02d:%02d", s / 60, s % 60) }

    var body: some View {
        Group {
            if finished { resultView }
            else if prog.paused { pausedView }
            else { examView }
        }
        .hideTabBar()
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
            now = Date(); qEnteredAt = Date()
            Task { subcatMap = await store.loadSubcatMap() }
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
                               : "还有 \(unanswered.count) 道没答（第 \(unanswered.prefix(12).map { String($0 + 1) }.joined(separator: "、"))\(unanswered.count > 12 ? " 等" : "") 题），未答单独计、不入错题本。"),
                  primaryButton: .default(Text("交卷")) { submit(auto: false) },
                  secondaryButton: .cancel(Text("继续答题")))
        }
    }

    var examView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("第 \(prog.idx + 1)/\(prog.items.count) 题 · 已答 \(prog.picked.filter { $0 >= 0 }.count)")
                        .font(.caption).foregroundColor(.secondary)
                    Spacer()
                    Text(fmtClock(remaining))
                        .font(.headline).monospacedDigit()
                        .foregroundColor(remaining <= 300 ? .red : kTeal)
                    Button("⏸ 暂停") { pause() }.font(.subheadline)
                }
                SafeProgressBar(value: Double(prog.idx + 1), total: Double(max(prog.items.count, 1)))
                if prog.idx < prog.items.count {
                    let q = prog.items[prog.idx]
                    Text(q.mod ?? "综合").font(.caption).bold().foregroundColor(kTeal)
                    if let mat = q.d, !mat.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("材料").font(.headline).foregroundColor(kTeal)
                            RichText(html: mat, font: .subheadline)
                        }.padding().background(Color(.secondarySystemBackground)).cornerRadius(16)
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
                             .cornerRadius(16).foregroundColor(.primary)
                        }
                    }
                    // v90 把握度四档(再点取消):蒙对/不会猜对排复测,蒙错自动ERR_GUESS
                    HStack(spacing: 8) {
                        Text("把握").font(.caption.bold()).foregroundColor(kTeal)
                        ForEach([("sure", "确定"), ("unsure", "不确定"), ("guess", "蒙的"), ("unknown", "不会")], id: \.0) { code, label in
                            Button(label) {
                                var conf = prog.confidence ?? Array(repeating: "", count: prog.items.count)
                                conf[prog.idx] = conf[prog.idx] == code ? "" : code
                                prog.confidence = conf; autosave()
                            }.font(.caption.bold()).padding(.horizontal, 12).padding(.vertical, 8)
                             .background((prog.confidence?[prog.idx] ?? "") == code ? kTeal : Color(.secondarySystemBackground))
                             .foregroundColor((prog.confidence?[prog.idx] ?? "") == code ? .white : .primary)
                             .cornerRadius(99)
                        }
                        Spacer()
                    }
                    HStack(spacing: 12) {
                        Button(action: toggleMark) {
                            Label(prog.marked[prog.idx] ? "已标记" : "标记",
                                  systemImage: prog.marked[prog.idx] ? "flag.fill" : "flag")
                                .font(.subheadline).foregroundColor(kTeal)
                        }
                        Spacer()
                        Button("答题卡") { showCard = true }.font(.subheadline)
                        Button("跳到未答") { jumpUnanswered() }.font(.subheadline)
                            .disabled(unanswered.isEmpty)
                    }
                    HStack(spacing: 12) {
                        Button("上一题") { move(-1) }.disabled(prog.idx == 0)
                            .frame(maxWidth: .infinity).padding()
                            .background(Color(.secondarySystemBackground)).cornerRadius(16)
                        if prog.idx + 1 < prog.items.count {
                            Button("下一题") { move(1) }
                                .frame(maxWidth: .infinity).padding()
                                .background(kTeal).foregroundColor(.white).cornerRadius(16)
                        }
                        Button("交卷") { confirmSubmit = true }
                            .frame(maxWidth: .infinity).padding()
                            .background(kTeal).foregroundColor(.white).cornerRadius(16)
                    }
                }
            }.padding()
        }
    }

    var pausedView: some View {
        VStack(spacing: 12) {
            Text("考试已暂停").font(.title).bold()
            Text("题目已遮住，倒计时停了（剩余 \(fmtClock(prog.remaining))）。\n点继续回到第 \(prog.idx + 1) 题接着答。")
                .multilineTextAlignment(.center).foregroundColor(.secondary)
            Button("▶ 继续考试") { resume() }
                .padding().frame(maxWidth: 240)
                .background(kTeal).foregroundColor(.white).cornerRadius(16)
        }.frame(maxWidth: .infinity, maxHeight: .infinity).padding()
    }

    var answerCard: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("已答 \(prog.picked.filter { $0 >= 0 }.count)/\(prog.items.count) · 未答 \(unanswered.count) · 标记 \(prog.marked.filter { $0 }.count)")
                        .font(.subheadline).foregroundColor(.secondary)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                        ForEach(Array(prog.items.indices), id: \.self) { i in
                            Button(action: { accumulateQTime(); prog.idx = i; autosave(); showCard = false }) {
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
            VStack(alignment: .leading, spacing: 12) {
                VStack(spacing: 8) {
                    Text("模考成绩").font(.title).bold()
                    Text("\(score) / \(prog.items.count)").font(.largeTitle).bold().foregroundColor(kTeal)
                    Text(perModText).font(.subheadline).foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                    Toggle("只看错题（含未答）", isOn: $onlyWrong)
                }.frame(maxWidth: .infinity)
                if let d = pendingDiag ?? store.mockDiag { diagCard(d) }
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
                        }.padding().background(Color(.secondarySystemBackground)).cornerRadius(16)
                    }
                }
            }.padding()
        }
    }
    // v90 诊断卡:弱项聚合,去补这课/练同类题直达,显5个+查看全部,未归类不硬凑课
    func diagCard(_ d: MockDiag) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("模考诊断").font(.headline)
            Text("蒙 \(d.guessN) · 不会 \(d.unknownN) · 未答 \(d.unansweredN)（不入错题） · 超时答对 \(d.timeoutN) · 未归类 \(d.unclassifiedN)")
                .font(.caption).foregroundColor(.secondary)
            if d.weakKp.isEmpty {
                Text("没有聚合出弱项：保持节奏，错题进复测。").font(.subheadline).foregroundColor(.secondary)
            }
            ForEach(Array((showAllWeak ? d.weakKp : Array(d.weakKp.prefix(5))).enumerated()), id: \.offset) { _, w in
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(weakTitle(w)).font(.subheadline.bold())
                        Text("相关 \(w.n) · 错 \(w.wrong) · 蒙 \(w.guess) · 不会 \(w.unknown) · 超时 \(w.timeout)")
                            .font(.caption).foregroundColor(.secondary)
                    }
                    Spacer()
                    if let lesson = weakLesson(w) {
                        NavigationLink(destination: CoachView(lesson: lesson).environmentObject(store)) {
                            Text("去补这课 ›").font(.caption.bold()).foregroundColor(kTeal)
                        }
                    } else if let sub = w.subcat, !sub.isEmpty {
                        NavigationLink(destination: QuizView(catKey: sub, title: sub, count: 10).environmentObject(store)) {
                            Text("练同类题 ›").font(.caption.bold()).foregroundColor(kTeal)
                        }
                    }
                }.padding(.vertical, 2)
            }
            if d.weakKp.count > 5 && !showAllWeak {
                Button("查看全部弱项（\(d.weakKp.count)）") { showAllWeak = true }
                    .font(.subheadline.bold()).foregroundColor(kTeal)
            }
            if d.unclassifiedN > 0 {
                Text("\(d.unclassifiedN) 道暂无法映射到具体知识点（子类未归类），不硬凑课程，先看逐题解析。")
                    .font(.caption).foregroundColor(.orange)
            }
        }.padding().frame(maxWidth: .infinity, alignment: .leading)
         .background(Color(.secondarySystemBackground)).cornerRadius(16)
    }
    func weakLesson(_ w: MockDiagWeak) -> Lesson? {
        if w.kpId.hasPrefix("kp-") && !w.kpId.hasPrefix("kp-sub-") {
            return kLessons.first { kpIdForLesson($0.id) == w.kpId }
        }
        if let sub = w.subcat { return store.lessonForSubcat(sub) }
        return nil
    }
    func weakTitle(_ w: MockDiagWeak) -> String {
        if let l = weakLesson(w) { return l.id + " " + l.title }
        return w.subcat ?? w.kpId
    }
    var perModText: String {
        var m: [String: ModScore] = [:]
        for (q, p) in zip(prog.items, prog.picked) {
            let k = q.mod ?? "综合"
            m[k, default: ModScore(s: 0, t: 0)].t += 1
            if p == q.a && !isIsolatedQ(q.id) { m[k, default: ModScore(s: 0, t: 0)].s += 1 }
        }
        return m.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value.s)/\($0.value.t)" }.joined(separator: " · ")
    }
    func pick(_ i: Int) {
        prog.picked[prog.idx] = i
        autosave()
    }
    func accumulateQTime() {
        var qt = prog.qTimes ?? Array(repeating: 0, count: prog.items.count)
        if qt.indices.contains(prog.idx) {
            qt[prog.idx] += max(0, Int(Date().timeIntervalSince(qEnteredAt)))
        }
        prog.qTimes = qt; qEnteredAt = Date()
    }
    func move(_ d: Int) {
        accumulateQTime()
        prog.idx = min(max(prog.idx + d, 0), prog.items.count - 1)
        autosave()
    }
    func toggleMark() { prog.marked[prog.idx].toggle(); autosave() }
    func jumpUnanswered() {
        if let next = unanswered.first(where: { $0 > prog.idx }) ?? unanswered.first {
            accumulateQTime(); prog.idx = next; autosave()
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
        // 交卷落盘延到离开成绩页:在成绩页写store(@Published)会把导航弹回列表;
        // 交卷时已写 mock-pending.json,杀在成绩页则启动恢复 apply,不丢不重
        if pendingClearOnly { pendingClearOnly = false; store.saveMockProgress(nil); return }
        guard let h = pendingHistory else { return }
        pendingHistory = nil
        store.applyMockPending(MockPendingRecord(id: pendingRecordId, history: h, wrong: pendingWrong,
            reviewQs: pendingReview, wrongErrTags: pendingErrTags,
            diag: pendingDiag, events: pendingEvents))
        pendingWrong = []; pendingReview = []; pendingErrTags = [:]
        pendingDiag = nil; pendingEvents = []
    }
    func submit(auto: Bool) {
        guard !finished else { return }
        finished = true
        if recorded { return }
        recorded = true
        if auto && !prog.picked.contains(where: { $0 >= 0 }) {
            pendingClearOnly = true; return // 过期且一题没答:只清进度,不记0分不灌错题
        }
        accumulateQTime()
        var perMod: [String: ModScore] = [:]
        var diag = MockDiag(day: todayString(), mockId: prog.id)
        var weak: [String: MockDiagWeak] = [:]
        let conf = prog.confidence ?? []
        let qTimes = prog.qTimes ?? []
        for (i, q) in prog.items.enumerated() {
            let p = prog.picked[i]
            let k = q.mod ?? "综合"
            let gated = isIsolatedQ(q.id)
            let ok = p == q.a
            let unans = p < 0
            let c = conf.indices.contains(i) && !conf[i].isEmpty ? conf[i] : nil
            let secs = qTimes.indices.contains(i) ? qTimes[i] : nil
            let timeout = ok && secs != nil && secs! > timeLimitSecs(k)
            perMod[k, default: ModScore(s: 0, t: 0)].t += 1
            if ok && !gated { perMod[k, default: ModScore(s: 0, t: 0)].s += 1 }
            if c == "guess" { diag.guessN += 1 }
            if c == "unknown" { diag.unknownN += 1 }
            if unans { diag.unansweredN += 1 }
            if timeout && !gated { diag.timeoutN += 1 }
            let subcat = subcatMap[q.id ?? 0] ?? store.subcatById[q.id ?? 0]
            let unclassified = subcat == nil || (subcat?.contains("其他") ?? false)
            if unclassified && !gated { diag.unclassifiedN += 1 }
            let kp = subcat.map { store.kpForSubcat($0) } ?? kpIdForModule(k)
            diag.items.append(MockDiagItem(key: String(q.id ?? 0), qid: q.id ?? 0, kpId: kp,
                subcat: subcat, ok: ok, unanswered: unans, confidence: c,
                marked: prog.marked.indices.contains(i) ? prog.marked[i] : false,
                secs: secs, timeout: timeout))
            // v91 事件账本(隔离题也记,gated=true不计mastery)
            let unseen = !store.attemptEvents.contains { $0.qid == q.id }
                && !store.wrong.contains { $0.qid == q.id }
                && !store.reviewQueue.contains { $0.qid == q.id }
            let eligible = ok && !unans && c != "guess" && c != "unknown" && !timeout && !gated
            pendingEvents.append(AttemptEvent(
                id: "ev" + String(Int(Date().timeIntervalSince1970 * 1000), radix: 36)
                    + "-" + String(i) + String(UUID().uuidString.prefix(4)).lowercased(),
                ts: Date().timeIntervalSince1970 * 1000, day: todayString(),
                qid: q.id, kpId: kp, stage: "fullexam",
                picked: unans ? nil : p, correct: ok && !unans, confidence: c,
                hint: false, seenAnswer: false, unseen: unseen, fallback: false,
                timeout: timeout, gated: gated, mastery: eligible, secs: secs,
                errTag: (c == "guess" && !ok && !unans) ? "ERR_GUESS" : nil, legacy: false))
            if gated { continue } // 隔离题不进错题/复测/弱项
            let bad = !ok || c == "guess" || c == "unknown" || timeout
            if bad && !unclassified {
                var w = weak[kp] ?? MockDiagWeak(kpId: kp, n: 0, wrong: 0, guess: 0,
                                                 unknown: 0, timeout: 0, subcat: subcat)
                w.n += 1
                if !ok && !unans { w.wrong += 1 }
                if c == "guess" { w.guess += 1 }
                if c == "unknown" { w.unknown += 1 }
                if timeout { w.timeout += 1 }
                weak[kp] = w
            }
            var qq = QuizQ(bank: q, module: k)
            qq.subcat = subcat; qq.kpId = kp; qq.seenAnswer = true
            if unans {
                // v90 未答单独计,不入错题本
            } else if !ok {
                pendingWrong.append(qq)
                if c == "guess" { pendingErrTags[String(q.id ?? 0)] = "ERR_GUESS" }
            } else if c == "guess" || c == "unknown" {
                pendingReview.append(qq) // 蒙对/不会猜对排复测
            }
        }
        diag.weakKp = weak.values.sorted {
            ($0.wrong + $0.guess + $0.unknown) > ($1.wrong + $1.guess + $1.unknown)
        }
        pendingDiag = diag
        pendingHistory = MockHistoryItem(day: todayString(), id: prog.id, title: prog.title,
                                         score: score, total: prog.items.count, perMod: perMod,
                                         guessN: diag.guessN, unknownN: diag.unknownN,
                                         unansweredN: diag.unansweredN, timeoutN: diag.timeoutN)
        if let h = pendingHistory { // 只写文件,不碰@Published
            store.writeMockPending(MockPendingRecord(id: pendingRecordId, history: h, wrong: pendingWrong,
                reviewQs: pendingReview, wrongErrTags: pendingErrTags,
                diag: pendingDiag, events: pendingEvents))
        }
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

// v92 二稿diff:按句切分+LCS,删红加绿;采分点增删对照
func splitSentences(_ text: String) -> [String] {
    var parts: [String] = []; var buf = ""
    for ch in text {
        buf.append(ch)
        if "。！？；\n".contains(ch) {
            let t = buf.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { parts.append(t) }
            buf = ""
        }
    }
    let tail = buf.trimmingCharacters(in: .whitespacesAndNewlines)
    if !tail.isEmpty { parts.append(tail) }
    if parts.count < 2 && text.count > 40 {
        let chars = Array(text)
        return stride(from: 0, to: chars.count, by: 24).map {
            String(chars[$0..<min($0 + 24, chars.count)])
        }
    }
    return Array(parts.prefix(200))
}
func diffChunks(_ a0: String, _ b0: String) -> [(String, Int)] { // 0同 1删 -1加
    let a = splitSentences(a0); let b = splitSentences(b0)
    let n = a.count; let m = b.count
    if n == 0 { return b.map { ($0, -1) } }
    if m == 0 { return a.map { ($0, 1) } }
    var dp = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
    for i in stride(from: n - 1, through: 0, by: -1) {
        for j in stride(from: m - 1, through: 0, by: -1) {
            dp[i][j] = a[i] == b[j] ? dp[i + 1][j + 1] + 1 : max(dp[i + 1][j], dp[i][j + 1])
        }
    }
    var out: [(String, Int)] = []; var i = 0; var j = 0
    while i < n && j < m {
        if a[i] == b[j] { out.append((a[i], 0)); i += 1; j += 1 }
        else if dp[i + 1][j] >= dp[i][j + 1] { out.append((a[i], 1)); i += 1 }
        else { out.append((b[j], -1)); j += 1 }
    }
    while i < n { out.append((a[i], 1)); i += 1 }
    while j < m { out.append((b[j], -1)); j += 1 }
    return out
}
struct EssayDetailView: View {
    @EnvironmentObject var theme: ThemeStore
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
    @State private var draftSaveTask: Task<Void, Never>? = nil
    @State private var followAnswer = ""
    @State private var followBusy = false
    @State private var followHint = ""
    @State private var followLoaded = false
    @State private var draft2Hint = ""
    @State private var strangerEntry: EssayEntry? = nil // 陌生复测题(同题型未批改过)
    @State private var taskBarOpen = true
    @FocusState private var draftFocused: Bool

    var wordCount: Int { draft.count}
    var body: some View {
        ScrollView {
            Color.clear.frame(height: 1).onTapGesture { draftFocused = false }
            VStack(alignment:.leading, spacing: 12) {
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
                        section("给定材料（按题给）") { Text(noBreakPercent(filterEssayMaterials(prompt: detail?.prompt ?? "", mats: materials))).font(.subheadline).lineSpacing(4)}
                    }
                    section("作答要求") { Text(noBreakPercent(d.prompt)).lineSpacing(4)}
                    taskBarView(d)
                    shentiCheckBar
                    section("我的作答") {
                        TextEditor(text: $draft)
                            .focused($draftFocused)
                            .frame(minHeight: 180)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(.separator)))
                            .onChange(of: draft) { v in
                            store.writeEssayDraftDisk(id: entry.id, text: v) // 即时落盘,防杀进程丢草稿
                            draftSaveTask?.cancel()
                            draftSaveTask = Task {
                                try? await Task.sleep(nanoseconds: 800_000_000)
                                if !Task.isCancelled { store.saveEssayDraft(id: entry.id, text: v) }
                            }
                        }
                        Text(wordLimitText(d)).font(.caption)
                            .foregroundColor(wordLimitExceeded(d) ? .red : .secondary)
                        ForEach(detailWriteHints(d), id: \.self) { h in
                            Text(h).font(.caption).foregroundColor(.orange)
                        }
                        Text("提交前检查:限定没丢 · 要素没串栏 · 每部分都写了 · 分条成句 · 字数合规。")
                            .font(.caption).foregroundColor(.secondary)
                        Text("格子估算：按每行 25 格、标点也占 1 格，已写约 \(wordCount) 格 ≈ \((wordCount + 24) / 25) 行；段首空 2 格、标题居中另占行，字数上限以题干要求为准。")
                            .font(.caption).foregroundColor(kTeal)
                    }
                    // D1 二稿卡解绑 AI 批改:无一稿也渲染空态卡,可手动存一稿进 diff/召回
                    if let rec = store.essayDraftRecs[entry.id], !rec.draft1.isEmpty {
                        section("二稿对照") { draftRecView(rec) }
                    } else {
                        section("二稿对照") { draftEmptyView }
                    }
                    section("追问查漏 · 先追问再批改（最多2轮，只查漏不判分）") {
                        followView
                    }
                    // AI 批改
                    section("AI 批改（DeepSeek）") {
                        if !store.deepseekSaved {
                            Text("还没填 DeepSeek Key：去底部「我的」→ 设置（AI 批改）里填一次，这里只留批改按钮。Key 只存本机 Keychain，不进代码、不进进度同步。")
                                .font(.subheadline).foregroundColor(.secondary)
                        }
                        Button(action: { Task { await grade()}}) {
                            Text(grading ? "批改中…（约 10–30 秒）" : "AI 批改")
                                .frame(maxWidth:.infinity).padding()
                                .background(grading ? Color.gray : kTeal).foregroundColor(.white).cornerRadius(16)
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
                                    Text(noBreakPercent(p)).font(.subheadline).lineSpacing(4)
                                }
                            }
                        }
                        section("范文思路") { Text(noBreakPercent(d.model)).font(.subheadline).lineSpacing(4)}
                        if let f = full {
                            section("范文全文") {
                                Text("范文仅供参考结构与表达，不可照搬。").font(.caption).foregroundColor(.secondary)
                                if let t = f.full { Text(noBreakPercent(t)).font(.subheadline).lineSpacing(4)}
                                if let t = f.q1 { Text("第一题").bold(); Text(noBreakPercent(t)).font(.subheadline).lineSpacing(4)}
                                if let t = f.q2 { Text("第二题").bold(); Text(noBreakPercent(t)).font(.subheadline).lineSpacing(4)}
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
            }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 16)
        }
            .navigationTitle("申论写作")
            .navigationBarTitleDisplayMode(.inline)
            .hideTabBar()
            .scrollDismissesKeyboard(.interactively)
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("完成") { hideKeyboard() } } }
        .task { if detail == nil { await load()}}
            .onAppear {
                draft = store.localEssayDrafts[entry.id] ?? ""
                if !followLoaded {
                    followLoaded = true
                    followAnswer = store.teach5.essay?[entry.id]?.answer ?? ""
                }
            }
            .onDisappear { store.saveEssayDraft(id: entry.id, text: draft) }
    }
    @ViewBuilder private var followView: some View {
        let f = store.teach5.essay?[entry.id]
        let round = f?.round ?? 0
        if !store.deepseekSaved {
            Text("追问查漏也走 DeepSeek:先去底部「我的」→ 设置（AI 批改）填 Key。")
                .font(.subheadline).foregroundColor(.secondary)
        }
        if round == 0 {
            Text("写完初稿先别批改:AI 对照参考要点只找漏掉的1个要点,追问你补;最多2轮,不打分、不公布要点原文。补完再点下面 AI 批改。")
                .font(.subheadline).foregroundColor(.secondary)
            Button(action: { Task { await askFollow(round: 1) } }) {
                Text(followBusy ? "正在查漏…" : "开始第1轮追问查漏")
                    .frame(maxWidth:.infinity).padding()
                    .background(followBusy ? Color.gray : kTeal).foregroundColor(.white).cornerRadius(16)
            }.disabled(followBusy)
        } else if let q = f?.question, !q.isEmpty {
            Text("第\(round)/2轮追问").font(.caption.bold()).foregroundColor(kTeal)
            Text(noBreakPercent(q)).font(.subheadline).lineSpacing(4)
            if f?.done == true {
                Text("✓ 追问完成。把补答改进上面作答,再点 AI 批改。")
                    .font(.subheadline.bold()).foregroundColor(.green)
                Button("重新追问") {
                    store.resetEssayFollow(id: entry.id); followAnswer = ""; followHint = ""
                }.foregroundColor(kTeal)
            } else {
                TextEditor(text: $followAnswer)
                    .frame(minHeight: 80)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(.separator)))
                HStack(spacing: 14) {
                    Button("保存暂停") {
                        store.setEssayFollow(id: entry.id, round: round, question: q,
                                             answer: followAnswer, done: false)
                        followHint = "已保存,回来接着答。"
                    }.foregroundColor(.secondary)
                    Spacer()
                    if round < 2 {
                        Button(followBusy ? "正在查漏…" : "提交补答 · 第2轮查漏") {
                            Task { await askFollow(round: 2) }
                        }.font(.subheadline.bold()).foregroundColor(kTeal).disabled(followBusy)
                    } else {
                        Button("补进作答后完成追问") {
                            store.setEssayFollow(id: entry.id, round: 2, question: q,
                                                 answer: followAnswer, done: true)
                        }.font(.subheadline.bold()).foregroundColor(kTeal)
                    }
                }
            }
        }
        if !followHint.isEmpty {
            Text(followHint).font(.caption).foregroundColor(.secondary)
        }
    }
    func askFollow(round: Int) async {
        guard let d = detail else { return }
        let answer = draft.trimmingCharacters(in:.whitespacesAndNewlines)
        if answer.count < 10 { followHint = "先写一点答案再追问查漏（至少 10 个字）。"; return }
        if round == 2 && followAnswer.trimmingCharacters(in:.whitespacesAndNewlines).count < 2 {
            followHint = "先补答第1轮追问,再进第2轮。"; return
        }
        let key = store.deepseekKey
        if key.isEmpty { followHint = "还没填 DeepSeek Key：去底部「我的」→ 设置（AI 批改）里填一次。"; return }
        store.saveEssayDraft(id: entry.id, text: draft)
        followBusy = true; followHint = ""
        do {
            let prevQ = store.teach5.essay?[entry.id]?.question ?? ""
            let q = try await deepseekEssayFollow(detail: d, materials: materials, answer: answer,
                                                  prevQuestion: round == 2 ? prevQ : "",
                                                  prevAnswer: round == 2 ? followAnswer : "",
                                                  round: round, key: key)
            store.setEssayFollow(id: entry.id, round: round, question: q,
                                 answer: followAnswer, done: q.contains("已补齐"))
            if q.contains("已补齐") { followHint = "查漏通过,改完作答再 AI 批改。" }
        } catch {
            followHint = (error as NSError).localizedDescription
        }
        followBusy = false
    }
    func fmtNum(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
    }
    func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment:.leading, spacing: 8) {
            Text(title).font(.headline).foregroundColor(kTeal)
            content()
        }.tightCardPadding().frame(maxWidth:.infinity, alignment:.leading)
            .background(Color(.secondarySystemBackground)).cornerRadius(16)
    }
    // 题目硬约束(只显示题干明示的:题型/字数/材料范围/身份,不编耗时红线)
    func wordLimit(_ d: EssayDetail) -> Int? {
        let patterns = ["不超过\\s*(\\d+)\\s*字", "(\\d+)\\s*字以内", "最多\\s*(\\d+)\\s*字",
                        "限\\s*(\\d+)\\s*字", "(\\d+)\\s*字左右"]
        let ns = d.prompt as NSString
        for pat in patterns {
            guard let re = try? NSRegularExpression(pattern: pat),
                  let m = re.firstMatch(in: d.prompt,
                                        range: NSRange(location: 0, length: ns.length)),
                  m.numberOfRanges > 1,
                  let v = Int(ns.substring(with: m.range(at: 1))) else { continue }
            return v
        }
        return nil
    }
    func wordLimitExceeded(_ d: EssayDetail) -> Bool {
        guard let lim = wordLimit(d) else { return false }
        return wordCount > lim
    }
    func wordLimitText(_ d: EssayDetail) -> String {
        if let lim = wordLimit(d) {
            return "\(wordCount) / \(lim) 字\(wordCount > lim ? " · 已超字数,先删重复和背景" : "") · 草稿自动保存本机"
        }
        return "\(wordCount) 字 · 题干未明示字数上限 · 草稿自动保存本机"
    }
    func detailWriteHints(_ d: EssayDetail) -> [String] {
        var hints: [String] = []
        let t = draft
        if t.isEmpty { return hints }
        if d.prompt.contains("问题") && !d.prompt.contains("原因")
            && (t.contains("因为") || t.contains("由于")) {
            hints.append("写时纠偏:题干问问题,作答里出现原因句(因为/由于),原因另栏或删,别串栏。")
        }
        if (d.prompt.contains("做法") || d.prompt.contains("经验"))
            && (t.contains("建议") || t.contains("应当")) {
            hints.append("写时纠偏:题干问已实施的做法,作答里出现对策句(建议/应当),改成主体+已做动作。")
        }
        if d.prompt.contains("对策") && t.contains("成效显著") {
            hints.append("写时纠偏:问对策就写谁做什么,别用成效套话代替具体措施。")
        }
        return hints
    }
    // 限定/要点常驻:写作时不用翻回题干;已命中要点批改后才显示(写前不泄参考要点)
    @ViewBuilder func taskBarView(_ d: EssayDetail) -> some View {
        DisclosureGroup(isExpanded: $taskBarOpen) {
            VStack(alignment: .leading, spacing: 4) {
                Text("题型:\(d.type) · 建议\(d.mins)分钟\(wordLimit(d).map { " · 不超过\($0)字" } ?? "")")
                    .font(.caption)
                if let r = d.prompt.range(of: "^关联材料：[^\\n]+", options: .regularExpression) {
                    Text(String(d.prompt[r])).font(.caption).foregroundColor(.secondary)
                }
                Text("限定自查:对象是谁 · 依据哪则材料 · 身份/读者 · 文体格式 · 字数条数,逐项对题干圈。")
                    .font(.caption).foregroundColor(.secondary)
                if let g = store.essayGrades[entry.id], let pcs = g.pointsCheck {
                    let hit = pcs.filter { $0.status == "hit" || $0.status == "partial" }
                    Text(hit.isEmpty ? "已标要点:批改未命中要点,看下方证据账本补漏。"
                         : "已命中要点:\(hit.map { $0.point }.joined(separator: " / "))")
                        .font(.caption).foregroundColor(kTeal)
                } else {
                    Text("要点:先分段找点自标(一段一标签),写完批改后这里显示已命中要点。")
                        .font(.caption).foregroundColor(.secondary)
                }
            }.padding(.top, 4)
        } label: {
            Text("📌 任务单 · 限定与要点常驻").font(.caption.bold()).foregroundColor(kTeal)
        }
        .tightCardPadding()
        .background(kTeal.opacity(0.08)).cornerRadius(14)
    }
    // D1 审题四步同屏紧凑条(任务单卡下,常显可勾选)+材料加工五步小字条;勾选存 teach5.shentiChecks[题目id]
    @ViewBuilder private var shentiCheckBar: some View {
        let checks = store.teach5.shentiChecks?[entry.id] ?? []
        VStack(alignment: .leading, spacing: 6) {
            Text("审题四步 · 写前勾一遍").font(.caption.bold()).foregroundColor(kTeal)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)],
                      alignment: .leading, spacing: 6) {
                ForEach(Array(["判题型", "圈限定", "分段找点", "定输出"].enumerated()), id: \.offset) { i, label in
                    let on = i < checks.count && checks[i]
                    Button(action: { store.toggleShentiCheck(id: entry.id, idx: i) }) {
                        Text((on ? "☑ " : "☐ ") + label)
                            .font(.caption.bold())
                            .frame(maxWidth: .infinity, minHeight: 32)
                            .background(on ? kTeal.opacity(0.14) : Color(.systemBackground))
                            .foregroundColor(on ? kTeal : .primary)
                            .overlay(RoundedRectangle(cornerRadius: 10)
                                .stroke(on ? kTeal : Color(.separator), lineWidth: 1))
                            .cornerRadius(10)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
            Text("材料加工五步:定位原文 → 提取意思 → 转化规范概括 → 合并同类 → 总括成句")
                .font(.caption).foregroundColor(.secondary)
        }
        .tightCardPadding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(kTeal.opacity(0.08)).cornerRadius(14)
    }
    // D1 二稿空态卡:无一稿时也可存当前稿为一稿,不必先 AI 批改
    @ViewBuilder private var draftEmptyView: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("还没有一稿快照:写完当前稿存为一稿,明天召回改二稿,这里看一稿→二稿对照。")
                .font(.subheadline).foregroundColor(.secondary)
            Button("保存当前稿为一稿") {
                if store.saveEssayDraft1Snapshot(id: entry.id, title: entry.title, text: draft) {
                    draft2Hint = "一稿已保存:明天申论首屏召回改二稿,也可现在隐藏一稿重写。"
                } else {
                    draft2Hint = "作答不足10字，先写成段再保存一稿。"
                }
            }.font(.subheadline.bold()).foregroundColor(kTeal)
            if !draft2Hint.isEmpty {
                Text(draft2Hint).font(.caption).foregroundColor(.secondary)
            }
        }
    }
    func draftStateText(_ rec: EssayDraftRec) -> String {
        switch rec.state {
        case "written": return "二稿已写 · 待批改"
        case "graded": return "二稿已批改"
        default: return "待写二稿"
        }
    }
    func draftRecView(_ rec: EssayDraftRec) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(draftStateText(rec)).font(.subheadline.bold()).foregroundColor(kTeal)
            Text("一稿 \(rec.draft1.count) 字\(hitSummary(rec.grade1)) · 二稿 \(rec.draft2.count) 字\(hitSummary(rec.grade2))")
                .font(.caption).foregroundColor(.secondary)
            Text("不显示伪精确总分:看下方逐采分点新增/仍缺,错因关闭须陌生题验证。")
                .font(.caption).foregroundColor(.secondary)
            HStack(spacing: 12) {
                Button("写二稿（隐藏一稿重写）") {
                    draft = rec.draft2
                    draft2Hint = "一稿已保存并隐藏：凭记忆重写，写完点「保存二稿看diff」。"
                }.font(.subheadline.bold()).foregroundColor(kTeal)
                Button("保存二稿看diff") {
                    let t = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                    if t.count < 10 { draft2Hint = "二稿至少写10个字再保存。" }
                    else {
                        store.saveEssayDraft2(id: entry.id, text: draft)
                        draft2Hint = "二稿已保存，下面看一稿二稿对照。"
                    }
                }.font(.subheadline.bold()).foregroundColor(kTeal)
                if rec.state == "written" {
                    Button("批改二稿") { Task { await grade() } }
                        .font(.subheadline.bold()).foregroundColor(kTeal)
                }
            }
            if !draft2Hint.isEmpty {
                Text(draft2Hint).font(.caption).foregroundColor(.secondary)
            }
            if !rec.draft2.isEmpty {
                Text("一稿 → 二稿（红删绿加）").font(.caption.bold()).foregroundColor(kTeal)
                diffText(rec.draft1, rec.draft2)
                pointsChangeView(rec)
            }
            strangerView(rec)
        }
    }
    func hitSummary(_ g: EssayGradeSummary?) -> String {
        guard let pcs = g?.pointsCheck, !pcs.isEmpty else { return "" }
        let hit = pcs.filter { $0.status == "hit" }.count
        let partial = pcs.filter { $0.status == "partial" }.count
        let miss = pcs.filter { $0.status == "miss" }.count
        return " · 命中\(hit) 部分\(partial) 漏\(miss)"
    }
    // 陌生复测:二稿批改后同题型未写过真题验证,过关才关闭错因(同题改对不算)
    @ViewBuilder func strangerView(_ rec: EssayDraftRec) -> some View {
        if rec.state == "graded" {
            VStack(alignment: .leading, spacing: 6) {
                Text("陌生复测 · 错因关闭验证").font(.caption.bold()).foregroundColor(kTeal)
                if rec.strangerState == "passed" {
                    Text("✓ 陌生题已过,本档错因关闭;下一档到期再换一题复测。")
                        .font(.subheadline).foregroundColor(.green)
                } else if rec.strangerState == "failed" {
                    Text("✗ 陌生题未过:错因未关闭,明天召回重写二稿,或换一题再验。")
                        .font(.subheadline).foregroundColor(.red)
                    Button("换一题陌生复测") {
                        store.resetEssayStranger(id: entry.id)
                        strangerEntry = nil
                        Task { await loadStranger() }
                    }.font(.subheadline.bold()).foregroundColor(kTeal)
                } else if let due = store.essayDue.first(where: { $0.id == entry.id }),
                          nativeDayString(due.due) > todayString() {
                    Text("下一档陌生复测 \(due.due) 到期,到时申论首屏召回,间隔到了再验才算数。")
                        .font(.subheadline).foregroundColor(.secondary)
                } else if let se = strangerEntry {
                    Text("同题型陌生题:\(se.title)").font(.subheadline).lineLimit(2)
                    Text("独立写完并 AI 批改:得分率达标且漏点少,原题错因才关闭。")
                        .font(.caption).foregroundColor(.secondary)
                    NavigationLink(destination: EssayDetailView(entry: se)) {
                        Text("去做陌生复测 ›").font(.subheadline.bold()).foregroundColor(kTeal)
                    }
                } else {
                    Text("正在选同题型陌生题…(需联网拉索引,之后离线可用)")
                        .font(.caption).foregroundColor(.secondary)
                    Button("重新选陌生题") { Task { await loadStranger() } }
                        .font(.subheadline.bold()).foregroundColor(kTeal)
                }
            }.padding(.vertical, 2)
        }
    }
    func diffText(_ a: String, _ b: String) -> some View {
        var t = Text("")
        for (chunk, kind) in diffChunks(a, b) {
            if kind == 1 {
                t = t + Text(chunk).foregroundColor(.red).strikethrough()
            } else if kind == -1 {
                t = t + Text(chunk).foregroundColor(.green).bold()
            } else {
                t = t + Text(chunk)
            }
        }
        return t.font(.subheadline).lineSpacing(4)
    }
    func pointsChangeView(_ rec: EssayDraftRec) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if rec.state == "written" {
                Text("采分点增删要批改二稿后才判定。").font(.caption).foregroundColor(.secondary)
            } else if let p1 = rec.grade1?.pointsCheck, let p2 = rec.grade2?.pointsCheck {
                Text("采分点变化").font(.caption.bold()).foregroundColor(kTeal)
                ForEach(Array(p2.enumerated()), id: \.offset) { i, pc in
                    let before = p1.indices.contains(i) ? p1[i].status : "unknown"
                    let hitBefore = before == "hit" || before == "partial"
                    let hitNow = pc.status == "hit" || pc.status == "partial"
                    let label = !hitBefore && hitNow ? "新增"
                        : (hitBefore && !hitNow ? "退步"
                           : (hitNow ? "保持" : "仍缺"))
                    let lowConf = hitNow && !evidenceVerified(pc.evidence, in: rec.draft2)
                    HStack(alignment: .top, spacing: 8) {
                        Text(label).font(.caption.bold())
                            .foregroundColor(label == "新增" ? .green
                                             : (label == "退步" || label == "仍缺" ? .red : .secondary))
                        Text(pc.point + (lowConf ? "(低置信:引用未在二稿中逐字找到)" : ""))
                            .font(.caption)
                            .foregroundColor(lowConf ? .orange : .primary)
                    }
                }
            }
        }
    }
    // v92 申论失分四类 -> 训练动作直达
    func essayLossKind(_ name: String) -> String {
        if name.contains("审题") || name.contains("题意") || name.contains("任务") { return "审题" }
        if name.contains("要点") || name.contains("内容") || name.contains("材料") { return "要点" }
        if name.contains("结构") || name.contains("逻辑") || name.contains("条理") { return "结构" }
        return "语言"
    }
    // 分层批改:机器可核层(字数/限定/要素覆盖,本地规则可复核)+深评层(AI逻辑结构判断,只作参考);
    // 逐采分点证据账本:引用在作答/材料中逐字校验,找不到标未命中/低置信;不输出伪精确总分。
    func gradeView(_ g: EssayGrade) -> some View {
        let rec = store.essayDraftRecs[entry.id]
        let answerText = (rec?.state == "graded" ? rec?.draft2 : rec?.draft1)
            ?? store.localEssayDrafts[entry.id] ?? draft
        let matText = detail.map {
            filterEssayMaterials(prompt: $0.prompt, mats: materials)
        } ?? materials
        return VStack(alignment:.leading, spacing: 8) {
            Text("AI 批改 · \(g.providerName) · \(g.day) · 只查漏不判官方分、不代写")
                .font(.caption).foregroundColor(.secondary)
            if let scores = g.scores {
                // 机器可核层
                Text("机器可核层（本地规则）").bold().font(.subheadline).foregroundColor(kTeal)
                machineLayer(g, answerText: answerText)
                // 深评层
                Text("深评层（AI 判断，只作参考）").bold().font(.subheadline).foregroundColor(kTeal)
                Text("不给精确总分:分项为 AI 估分,看逐采分点命中/漏点和引用证据。\((g.missingScore ?? 0) > 0 ? "有 \(g.missingScore ?? 0) 项异常未给分,未默认零。" : "")")
                    .font(.caption).foregroundColor(.secondary)
                ForEach(Array(scores.enumerated()), id: \.offset) { _, sc in
                    HStack {
                        VStack(alignment:.leading, spacing: 2) {
                            Text(sc.name).font(.subheadline)
                            if !sc.comment.isEmpty {
                                Text(sc.comment).font(.caption).foregroundColor(.secondary)
                            }
                        }
                        Spacer()
                        if let v = sc.score {
                            Text("约\(fmtNum(v))/\(fmtNum(sc.max))").bold()
                        } else {
                            Text("异常：AI未给分").bold().foregroundColor(.red)
                        }
                    }
                }
                if let issues = g.validationIssues, !issues.isEmpty {
                    Text("批改校验异常").bold().font(.subheadline).foregroundColor(.red)
                    ForEach(Array(issues.enumerated()), id: \.offset) { _, x in
                        Text("• " + x).font(.caption).foregroundColor(.red)
                    }
                }
                if let pcs = g.pointsCheck, !pcs.isEmpty {
                    Text("证据账本 · 逐采分点（引用逐字校验）").bold().font(.subheadline)
                    ForEach(Array(pcs.enumerated()), id: \.offset) { _, pc in
                        pointLedgerRow(pc, answerText: answerText, matText: matText)
                    }
                }
                if !g.feedback.isEmpty {
                    Text("丢分原因").bold().font(.subheadline)
                    Text(g.feedback).font(.subheadline)
                }
                if let t = g.technique, !t.isEmpty {
                    Text("技巧点评").bold().font(.subheadline)
                    Text(t).font(.subheadline)
                }
                if let miss = g.missing, !miss.isEmpty {
                    Text("漏掉的要点").bold().font(.subheadline)
                    ForEach(Array(miss.enumerated()), id: \.offset) { _, x in
                        Text("• " + x).font(.subheadline)
                    }
                }
                if !g.rewrite.isEmpty {
                    Text("修改方向（只评不代写）").bold().font(.subheadline)
                    Text(g.rewrite).font(.subheadline)
                }
                let weak = scores.filter { $0.max > 0 && ($0.score ?? 1e9) / $0.max < 0.7 }
                    .sorted { (($0.score ?? 0) / $0.max) < (($1.score ?? 0) / $1.max) }
                if !weak.isEmpty {
                    Text("失分训练动作").bold().font(.subheadline)
                    ForEach(Array(weak.prefix(3).enumerated()), id: \.offset) { _, sc in
                        let kind = essayLossKind(sc.name)
                        HStack(spacing: 8) {
                            Text(kind + "弱").font(.caption.bold()).foregroundColor(.red)
                            if (kind == "审题" || kind == "要点"),
                               let l13 = kLessons.first(where: { $0.id == "L13" }) {
                                NavigationLink(destination: CoachView(lesson: l13).environmentObject(store)) {
                                    Text((kind == "审题" ? "L13 审题四步带练 ›" : "L13 材料加工找点带练 ›"))
                                        .font(.caption.bold()).foregroundColor(kTeal)
                                }
                            } else {
                                Button(kind == "结构" ? "回作答框重写结构" : "对照规范词改二稿") {
                                    if let rec = store.essayDraftRecs[entry.id] {
                                        draft = rec.draft2
                                        draft2Hint = kind == "结构"
                                            ? "隐藏一稿重写结构：先分部分再填采分点。"
                                            : "对照规范词改二稿：口语案例换材料原词/规范词。"
                                    }
                                }.font(.caption.bold()).foregroundColor(kTeal)
                            }
                            Spacer()
                        }
                    }
                }
            } else if let pcs = g.pointsCheck, !pcs.isEmpty {
                Text("机器可核层（本地规则）").bold().font(.subheadline).foregroundColor(kTeal)
                machineLayer(g, answerText: answerText)
                Text("证据账本 · 逐采分点（引用逐字校验）").bold().font(.subheadline)
                ForEach(Array(pcs.enumerated()), id: \.offset) { _, pc in
                    pointLedgerRow(pc, answerText: answerText, matText: matText)
                }
            } else if let raw = g.raw {
                if let issues = g.validationIssues, !issues.isEmpty {
                    ForEach(Array(issues.enumerated()), id: \.offset) { _, x in
                        Text("• " + x).font(.caption).foregroundColor(.red)
                    }
                }
                Text("AI 没按标准格式返回，以下是原文（分数请自己对照打分表）：").font(.caption).foregroundColor(.secondary)
                Text(raw).font(.subheadline)
            }
        }
    }
    @ViewBuilder func machineLayer(_ g: EssayGrade, answerText: String) -> some View {
        let chars = answerText.filter { !$0.isWhitespace }.count
        let pcs = g.pointsCheck ?? []
        let hit = pcs.filter { $0.status == "hit" }.count
        let partial = pcs.filter { $0.status == "partial" }.count
        let miss = pcs.filter { $0.status == "miss" }.count
        let unknown = pcs.filter { $0.status == "unknown" }.count
        VStack(alignment: .leading, spacing: 3) {
            if let d = detail, let lim = wordLimit(d) {
                Text(chars > lim
                     ? "✗ 字数:\(chars)/\(lim),已超\(chars - lim)字,先删背景重复。"
                     : "✓ 字数:\(chars)/\(lim),合规。")
                    .font(.caption).foregroundColor(chars > lim ? .red : .green)
            } else {
                Text("· 字数:\(chars),题干未明示上限,自查各部分分配。")
                    .font(.caption).foregroundColor(.secondary)
            }
            if !pcs.isEmpty {
                Text("· 要素覆盖:命中\(hit) 部分\(partial) 漏\(miss)\(unknown > 0 ? " 未核对\(unknown)(异常,不算漏)" : "") / 共\(pcs.count)点。")
                    .font(.caption).foregroundColor(.secondary)
            }
            if let d = detail,
               let r = d.prompt.range(of: "^关联材料：[^\\n]+", options: .regularExpression) {
                Text("· 材料范围:\(String(d.prompt[r])),超出范围的内容不加分。")
                    .font(.caption).foregroundColor(.secondary)
            }
            Text("· 限定/身份/格式机器查不全:对照任务单自查对象、身份口吻、文体。")
                .font(.caption).foregroundColor(.secondary)
        }
    }
    @ViewBuilder func pointLedgerRow(_ pc: PointCheck, answerText: String,
                                     matText: String) -> some View {
        let answerOK = evidenceVerified(pc.evidence, in: answerText)
        let matOK = evidenceVerified(pc.materialEvidence, in: matText)
        let isHit = pc.status == "hit" || pc.status == "partial"
        let lowConf = isHit && !answerOK
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .top, spacing: 6) {
                Text(pc.status == "hit" ? (lowConf ? "?" : "✓")
                     : (pc.status == "partial" ? "△"
                        : (pc.status == "unknown" ? "?" : "✗")))
                    .bold()
                    .foregroundColor(lowConf || pc.status == "unknown" ? .orange
                                     : (pc.status == "hit" ? .green
                                        : (pc.status == "partial" ? .orange : .red)))
                Text(pc.point).font(.subheadline)
                if lowConf {
                    StatusBadge(text: "低置信", color: .orange)
                } else if pc.status == "miss" {
                    StatusBadge(text: "未命中", color: .red)
                } else if pc.status == "unknown" {
                    StatusBadge(text: "未核对", color: .secondary)
                }
            }
            if !pc.materialEvidence.isEmpty {
                Text("材料依据：\(pc.materialEvidence)\(matOK ? "（材料中逐字找到）" : "（材料中未逐字找到,低置信）")")
                    .font(.caption).foregroundColor(matOK ? .secondary : .orange)
            }
            if !pc.evidence.isEmpty {
                Text("你的表述：\(pc.evidence)\(answerOK ? "（作答中逐字找到）" : "（作答中未逐字找到,不作确定命中）")")
                    .font(.caption).foregroundColor(answerOK ? .secondary : .orange)
            } else if pc.status == "miss" {
                Text("你的表述：未写（作答中无对应表述）")
                    .font(.caption).foregroundColor(.secondary)
            }
            if !pc.fix.isEmpty {
                Text("补法：" + pc.fix).font(.caption).foregroundColor(kTeal)
            }
        }.padding(.vertical, 2)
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
        await loadStranger()
    }
    // 陌生复测选题:同分类/题型、未批改过的真题,按本题 id 确定性选一题(换题时顺延下一题)
    func loadStranger() async {
        guard let rec = store.essayDraftRecs[entry.id], rec.state == "graded" else { return }
        guard let data = try? await store.fetchData("essays-index.json"),
              let idx = try? JSONDecoder().decode(EssayIndex.self, from: data) else { return }
        if let sid = rec.strangerId, rec.strangerState == "pending",
           let found = idx.entries.first(where: { $0.id == sid }) {
            strangerEntry = found; return
        }
        let pool = idx.entries.filter {
            $0.id != entry.id && store.essayGrades[$0.id] == nil
                && (($0.cat ?? "") == (entry.cat ?? "") && !(entry.cat ?? "").isEmpty
                    || ($0.type ?? "") == (detail?.type ?? "") && !(detail?.type ?? "").isEmpty)
        }
        guard !pool.isEmpty else { return }
        var h = 0
        for u in entry.id.unicodeScalars { h = (h &* 31) &+ Int(u.value) }
        let pick = pool[abs(h) % pool.count]
        strangerEntry = pick
        store.setEssayStranger(id: entry.id, strangerId: pick.id)
    }
    func grade() async {
        guard let d = detail else { return}
        let answer = draft.trimmingCharacters(in:.whitespacesAndNewlines)
        if answer.count < 10 { gradeHint = "先写一点答案再批改（至少 10 个字）。"; return}
        let key = store.deepseekKey
        if key.isEmpty { gradeHint = "还没填 DeepSeek Key：去底部「我的」→ 设置（AI 批改）里填一次再回来批改。"; return}
        store.saveEssayDraft(id: entry.id, text: draft)
        grading = true; gradeHint = ""
        do {
            let g = try await deepseekGrade(detail: d, materials: materials, answer: answer, key: key)
            store.saveEssayGrade(id: entry.id, grade: g, title: entry.title,
                                 type: entry.type ?? "", answer: answer)
            gradeHint = g.scores != nil ? "批改完成，结果已保存。二稿批改后去陌生复测验证错因关闭。" : "批改完成，但 AI 返回格式不标准，已显示原文。"
            await loadStranger()
        } catch {
            gradeHint = (error as NSError).localizedDescription
        }
        grading = false
    }
}

// 与网页版 aiGradeEssay 相同的 prompt 与解析（parseAiGrade 钳分）

// 申论材料按题给:只展示题干关联材料,识别不出标注待核不乱给
func filterEssayMaterials(prompt: String, mats: String) -> String {
    guard let r = prompt.range(of: "^关联材料：[^\n]+", options: .regularExpression) else { return mats }
    let head = String(prompt[r])
    let refs = head.matches(of: /材料\s*(\d+)/).map { Int($0.1) ?? 0 }
    if refs.isEmpty { return "【材料范围待核】题干未标明用哪几则材料，已隐藏整套材料，避免给错。" }
    let parts = mats.split(separator: "\n", omittingEmptySubsequences: false)
    var picked: [String] = []; var cur: [String] = []; var curN = -1
    func flush() { if refs.contains(curN) { picked.append(cur.joined(separator: "\n")) } }
    for line in parts {
        if let mm = line.firstMatch(of: /^材料\s*(\d+)\s*[:：]?\s*$/) { flush(); curN = Int(mm.1) ?? -1; cur = [String(line)] }
        else { cur.append(String(line)) }
    }
    flush()
    if picked.isEmpty { return "【材料范围待核】本题需材料" + refs.map(String.init).joined(separator: "、") + "，但材料文本未按则拆分，已隐藏整套材料，避免给错。" }
    return "本题只给：材料" + refs.map(String.init).joined(separator: "、材料") + "\n\n" + picked.joined(separator: "\n\n")
}
func deepseekGrade(detail d: EssayDetail, materials: String, answer: String, key: String) async throws -> EssayGrade {
    let rubricText = d.rubric.map { "\($0.name)（\(Int($0.max)) 分）：\($0.desc)"}.joined(separator: "\n")
    let pointsText = d.points.enumerated().map { "\($0.offset + 1). \($0.element)"}.joined(separator: "\n")
    // v92 批改提示词规范:只评不代写/强制JSON/逐采分点材料依据
    let system = "你是一位公务员考试申论阅卷老师。按给定的参考要点和评分标准批改考生作答。只评不代写：不给整段改写范文，rewrite只给一句修改方向。只输出合法JSON，不要任何解释，不要markdown代码块。JSON结构：{\"scores\":[{\"name\":\"评分项名称\",\"score\":数字,\"max\":数字,\"comment\":\"一句话点评\"}],\"total\":数字,\"feedback\":\"总体点评：主要丢分原因\",\"rewrite\":\"一句修改方向\",\"pointsCheck\":[{\"point\":\"参考要点原文\",\"status\":\"hit或partial或miss\",\"materialEvidence\":\"材料原词或原句\",\"evidence\":\"考生原句或未写\",\"fix\":\"一句补法\"}],\"technique\":\"技巧点评\",\"missing\":[\"漏掉的要点\"],\"followUps\":[\"查漏追问\"]}。硬约束：scores每项必须齐全且name与评分标准一字不差，score不超过max，total等于各分项之和；pointsCheck条数与参考要点条数一致，point照抄参考要点原文，每点必须给材料依据materialEvidence且逐字引用材料原词原句,evidence必须逐字引用考生原句,找不到就写未写,禁止改写冒充引用；合理转述算hit，不要求措辞一致；空答或跑题给低分并在feedback说明；followUps只查漏不判分，最多2条。"
    let user = "题目：\(d.title)（\(d.type)）\n\n【给定材料】\n\(materials)\n\n【作答要求】\n\(d.prompt)\n\n【参考要点】\n\(pointsText)\n\n【评分标准】\n\(rubricText)\n\n【考生作答】\n\(answer)"
    let body: [String: Any] = [
    "model": "deepseek-v4-flash", "temperature": 0.1, "max_tokens": 1600,
    "messages": [["role": "system", "content": system], ["role": "user", "content": user]],
    ]
    guard let gradeURL = URL(string: "https://api.deepseek.com/v1/chat/completions") else {
        throw NSError(domain: "ai", code: -1, userInfo: [NSLocalizedDescriptionKey: "批改地址无效"])
    }
    var req = URLRequest(url: gradeURL)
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

// 申论追问查漏:≤2轮,只查漏不判分,不公布参考要点原文,一次只问一个问题
func deepseekEssayFollow(detail d: EssayDetail, materials: String, answer: String,
                         prevQuestion: String, prevAnswer: String,
                         round: Int, key: String) async throws -> String {
    let pointsText = d.points.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
    let system = "你是公务员考试申论陪练,只查漏不判分。对照参考要点(内部对照,禁止公布要点原文、禁止打分、禁止改写全文),找考生作答漏掉的最重要的1个要点,只提1个追问引导他自己补,提示时标材料原词。第1轮:只给追问,2-3句话。第2轮:先看补答,若已补齐以「已补齐:」开头说明补上了什么;若还没补齐,指出最后一个漏点并给材料原词提示,以「最后一漏:」开头。不要 JSON,不要 markdown。"
    var user = "\(d.title)（\(d.type)）\n\n\(materials)\n\n\(d.prompt)\n\n参考要点(内部对照,勿公布):\n\(pointsText)\n\n考生作答:\n\(answer)"
    if round == 2 {
        user += "\n\n第1轮追问:\n\(prevQuestion)\n\n考生补答:\n\(prevAnswer)\n\n这是第2轮(最后一轮)查漏。"
    }
    let body: [String: Any] = [
        "model": "deepseek-v4-flash", "temperature": 0.3, "max_tokens": 500,
        "messages": [["role": "system", "content": system], ["role": "user", "content": user]],
    ]
    guard let url = URL(string: "https://api.deepseek.com/v1/chat/completions") else {
        throw NSError(domain: "ai", code: -1, userInfo: [NSLocalizedDescriptionKey: "查漏地址无效"])
    }
    var req = URLRequest(url: url)
    req.httpMethod = "POST"; req.timeoutInterval = 60
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    req.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
    req.httpBody = try JSONSerialization.data(withJSONObject: body)
    let data: Data; let resp: URLResponse
    do {
        (data, resp) = try await URLSession.shared.data(for: req)
    } catch {
        throw NSError(domain: "ai", code: 0, userInfo: [NSLocalizedDescriptionKey:
            (error as NSError).code == NSURLErrorTimedOut ? "查漏超时（60 秒），请重试。" : "网络不通或请求失败：请检查网络后重试。"])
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
        struct Choice: Codable { struct Msg: Codable { let content: String? }; let message: Msg? }
        let choices: [Choice]?
    }
    let content = ((try? JSONDecoder().decode(Resp.self, from: data))?.choices?.first?.message?.content ?? "")
        .trimmingCharacters(in: .whitespacesAndNewlines)
    if content.isEmpty {
        throw NSError(domain: "ai", code: 8, userInfo: [NSLocalizedDescriptionKey: "AI 没返回追问,请重试。"])
    }
    return content
}

// v92 严格校验:score=null标异常不默认零,分项不超满分,每采分点有状态
func parseAiGrade(_ content: String, detail d: EssayDetail) -> EssayGrade {
    let maxTotal = d.rubric.reduce(0) { $0 + $1.max }
    let txt = content.replacingOccurrences(of: "```json", with: "")
        .replacingOccurrences(of: "```", with: "")
        .trimmingCharacters(in: .whitespacesAndNewlines)
    struct Raw: Codable {
        struct S: Codable { let name: String?; let score: Double?; let max: Double?; let comment: String? }
        struct PC: Codable {
            let point: String?; let status: String?; let hit: Bool?
            let evidence: String?; let materialEvidence: String?; let fix: String?
        }
        let scores: [S]?; let total: Double?; let feedback: String?; let rewrite: String?
        let pointsCheck: [PC]?; let technique: String?
        let missing: [String]?; let followUps: [String]?
    }
    func fuzzy(_ a: String, _ b: String) -> Bool {
        !a.isEmpty && !b.isEmpty && (a.contains(b) || b.contains(a))
    }
    if let data = txt.data(using: .utf8),
       let raw = try? JSONDecoder().decode(Raw.self, from: data),
       let rawScores = raw.scores {
        var issues: [String] = []
        var scores: [GradeScore] = []
        var total = 0.0
        var missingScore = 0
        for r in d.rubric {
            let found = rawScores.first { $0.name == r.name }
                ?? rawScores.first { fuzzy($0.name ?? "", r.name) }
            if found == nil {
                issues.append("评分项「" + r.name + "」缺失，未默认零分")
                scores.append(GradeScore(name: r.name, score: nil, max: r.max, comment: ""))
                missingScore += 1
                continue
            }
            guard let rawScore = found?.score else {
                issues.append("评分项「" + r.name + "」分数非数字，未默认零分")
                scores.append(GradeScore(name: r.name, score: nil, max: r.max,
                                         comment: found?.comment ?? ""))
                missingScore += 1
                continue
            }
            var sc = rawScore
            if sc < 0 || sc > r.max {
                issues.append("评分项「" + r.name + "」分数越界，已钳到0-" + String(Int(r.max)))
                sc = min(max(sc, 0), r.max)
            }
            scores.append(GradeScore(name: r.name, score: sc, max: r.max,
                                     comment: found?.comment ?? ""))
            total += sc
        }
        if let aiTotal = raw.total, missingScore == 0, abs(aiTotal - total) > 0.51 {
            issues.append("AI总分与分项和不一致，已用分项和")
        }
        let rawPC = raw.pointsCheck ?? []
        var pcs: [PointCheck] = []
        for (i, point) in d.points.enumerated() {
            let found = rawPC.first { $0.point == point }
                ?? rawPC.first { fuzzy($0.point ?? "", point) }
                ?? (rawPC.indices.contains(i) ? rawPC[i] : nil)
            guard let f = found else {
                issues.append("采分点未逐条核对：" + String(point.prefix(20)))
                pcs.append(PointCheck(point: point, status: "unknown", hit: nil,
                                      evidence: "AI未逐条核对（异常）",
                                      materialEvidence: "", fix: "对照材料原词自查"))
                continue
            }
            var status = f.status ?? ""
            if !["hit", "partial", "miss"].contains(status) {
                if let h = f.hit { status = h ? "hit" : "miss" }
                else {
                    status = "unknown"
                    issues.append("采分点状态异常：" + String(point.prefix(20)))
                }
            }
            if (f.materialEvidence ?? "").isEmpty {
                issues.append("采分点缺材料依据：" + String(point.prefix(20)))
            }
            pcs.append(PointCheck(point: point, status: status,
                                  hit: status == "hit" ? true
                                       : (status == "miss" ? false : f.hit),
                                  evidence: f.evidence ?? "",
                                  materialEvidence: f.materialEvidence ?? "",
                                  fix: f.fix ?? ""))
        }
        return EssayGrade(scores: scores, total: total, max: maxTotal,
            feedback: raw.feedback ?? "", rewrite: raw.rewrite ?? "", raw: nil,
            day: webDayString(todayString()),
            providerName: "DeepSeek V4 · deepseek-v4-flash",
            pointsCheck: pcs, validationIssues: issues, missingScore: missingScore,
            technique: raw.technique,
            missing: raw.missing.map { Array($0.prefix(4)) },
            followUps: raw.followUps.map { Array($0.prefix(2)) })
    }
    return EssayGrade(scores: nil, total: 0, max: maxTotal, feedback: "", rewrite: "",
        raw: content, day: webDayString(todayString()),
        providerName: "DeepSeek V4 · deepseek-v4-flash",
        validationIssues: ["AI返回不是合法JSON，未默认零分"])
}

// MARK: - 收藏与笔记列表（我的页）
struct FavListView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        List {
            if store.fav.isEmpty {
                CompactEmptyView(text: "收藏夹是空的。做题时点「收藏」或「记笔记」就能把题留下来。")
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
        }.tightList()
        .navigationTitle("收藏与笔记（\(store.fav.count)）")
    }
}

struct FavDetailView: View {
    @EnvironmentObject var theme: ThemeStore
    let item: FavItem
    @EnvironmentObject var store: Store
    var q: QuizQ { QuizQ(fav: store.favItem(item.key) ?? item)}
    var body: some View {
        ScrollView {
            VStack(alignment:.leading, spacing: 10) {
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
                    }.padding().background(Color(.secondarySystemBackground)).cornerRadius(16)
                }
                ForEach(Array(q.options.enumerated()), id: \.offset) { i, opt in
                    HStack(alignment:.top) {
                        Text(["A","B","C","D","E","F"][min(i, 5)]).bold()
                        RichText(html: opt)
                        Spacer()
                        if i == q.answer { Image(systemName: "checkmark.circle.fill").foregroundColor(.green)}
                    }.padding()
                        .background(i == q.answer ? Color.green.opacity(0.18) : Color(.secondarySystemBackground))
                        .cornerRadius(16)
                }
                if !q.explain.isEmpty {
                    Text("解析").font(.headline).foregroundColor(kTeal)
                    RichText(html: q.explain, font:.subheadline)
                }
                Button("取消收藏", role:.destructive) { store.removeFav(item)}
            }.padding()
        }.hideTabBar()
        .navigationTitle("收藏")
    }
}


// MARK: - Supabase 进度同步（与网页版同一张表 kaogong_progress，state 结构兼容）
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

// P0 同步熔断/CAS 结果类型
enum SyncOutcome { case pushed(String?), conflict }
enum SyncFetchError: Error {
    case http(Int) // 非 200:401/403 权限、404 表未建、5xx 服务端
    case parse // 200 但 body 解析失败/state 非对象:绝不当空云端
    case transport // 超时/断网/DNS
    var conflictNote: String {
        switch self {
        case .http(let c) where c == 401 || c == 403: return "拉取云端被拒（权限 \(c)），已中止推送，未覆盖云端"
        case .http(let c) where c == 404: return "云端表 kaogong_progress 不存在（404），已中止推送"
        case .http(let c): return "拉取云端失败（HTTP \(c)），已中止推送，未覆盖云端"
        case .parse: return "云端数据解析失败，已中止推送，未覆盖云端"
        case .transport: return "拉取云端超时/断网，已中止推送，未覆盖云端"
        }
    }
    var statusText: String {
        switch self {
        case .http(let c) where c == 404: return "云端表 kaogong_progress 还没建（未推送）"
        case .http(let c): return "同步已中止（拉取失败 \(c)，未推送，本机进度不受影响）"
        case .parse: return "同步已中止（云端数据异常，未推送，本机进度不受影响）"
        case .transport: return "离线或同步失败，未推送（联网后自动重试）"
        }
    }
}

extension Store {
    var syncCode: String { if let c=UserDefaults.standard.string(forKey:"native.syncCode"),!c.isEmpty {return c}; let preset="__KG_SYNC_CODE__"; let c=preset.hasPrefix("__") ? "KG-"+String(UUID().uuidString.prefix(6)) : preset; UserDefaults.standard.set(c,forKey:"native.syncCode"); return c } // 私人包构建时注入预置同步码(CI Secret),公开源码只有占位符
    var syncShared: Bool { UserDefaults.standard.bool(forKey: "native.syncShared") } // 默认每台隔离,显式勾选共行才互通
    // v90 默认每台隔离(kaogong-ios-),勾选共行才互通(kaogong-shared-);不改默认防数据分裂
    var syncRowId: String { (syncShared ? "kaogong-shared-" : "kaogong-ios-") + syncCode }
    @discardableResult
    func setSyncCode(_ code: String, shared: Bool) -> Bool {
        let c = code.trimmingCharacters(in: .whitespaces).uppercased()
        guard c.range(of: "^[A-Z0-9-]{4,32}$", options: .regularExpression) != nil else { return false }
        UserDefaults.standard.set(c, forKey: "native.syncCode")
        UserDefaults.standard.set(shared, forKey: "native.syncShared")
        UserDefaults.standard.removeObject(forKey: "native.lastSyncRevision")
        UserDefaults.standard.removeObject(forKey: "native.lastSyncGen")
        UserDefaults.standard.removeObject(forKey: "native.lastSyncUpdatedAt")
        syncStatus = "同步码已保存"
        Task { await syncNow() }
        return true
    }
    static var kKnownSyncKeys: Set<String> { [
        "passed", "results", "lessonRound", "lessonRoundPassed", "lessonPassCount",
        "wrong", "wrongDeleted", "fav", "favDeleted", "checkins", "checkedIn", "day",
        "essays", "aiGrades", "mockHistory", "mockProgress", "doneByMod", "rightByMod",
        "log", "flags", "reviewQueue", "reviewDeleted", "errTags", "kpStats",
        "essayDue", "dailyEssay", "teach5", "szWrong", "szHistory",
        "attemptEvents", "kpState", "mockDiag", "expTree", "coachIngested",
        "coachBackup", "essayDrafts", "essayDraftRecs", "syncConflicts",
        "revision", "schemaVersion", "qualityAudit", "fsrsMode",
        "tombstoneSeq", "rejoinSeq", "writerId", // P0 因果序列/写入者
    ] }
    // P0 冲突可见记录:同 note 24 小时内不重复刷屏;落盘但不触发新一轮同步
    func recordSyncConflict(note: String, cloudRevision: Int? = nil) {
        let nowMs = Date().timeIntervalSince1970 * 1000
        if syncConflicts.contains(where: { $0.note == note && nowMs - $0.ts < 86400 * 1000 }) { return }
        syncConflicts.append(SyncConflict(ts: nowMs,
            cloudRevision: cloudRevision ?? revision, localRevision: revision, note: note))
        if syncConflicts.count > 20 { syncConflicts = Array(syncConflicts.suffix(20)) }
        let wasApplying = applyingCloud
        applyingCloud = true; saveAll(); applyingCloud = wasApplying
    }
    // P0 同步前快照:push 前备份本机 state.json,保留最近 3 份,可在「我的」设置恢复
    func snapshotStateBeforeSync() {
        let src = dir.appendingPathComponent("state.json")
        guard let data = try? Data(contentsOf: src), !data.isEmpty else { return }
        let snapDir = dir.appendingPathComponent("snapshots", isDirectory: true)
        try? FileManager.default.createDirectory(at: snapDir, withIntermediateDirectories: true)
        let name = "state-\(Int(Date().timeIntervalSince1970 * 1000))-r\(revision).json"
        try? data.write(to: snapDir.appendingPathComponent(name), options: .atomic)
        let files = snapshotFiles()
        for f in files.dropFirst(3) { try? FileManager.default.removeItem(at: f) }
    }
    func snapshotFiles() -> [URL] {
        let snapDir = dir.appendingPathComponent("snapshots", isDirectory: true)
        return ((try? FileManager.default.contentsOfDirectory(at: snapDir,
                    includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("state-") && $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
    var snapshotInfo: String {
        let files = snapshotFiles()
        guard let first = files.first else { return "暂无同步前快照" }
        return "同步前快照 \(files.count) 份（最新 \(first.lastPathComponent)）"
    }
    @discardableResult
    func restoreLatestSnapshot() -> Bool {
        guard !syncBusy, let latest = snapshotFiles().first,
              let data = try? Data(contentsOf: latest),
              (try? JSONDecoder().decode(NativeState.self, from: data)) != nil else { return false }
        let stateFile = dir.appendingPathComponent("state.json")
        if let cur = try? Data(contentsOf: stateFile) { // 恢复前先留一份现状态,可再回滚
            try? cur.write(to: dir.appendingPathComponent(
                "state.json.pre-restore-\(Int(Date().timeIntervalSince1970))"), options: .atomic)
        }
        do { try data.write(to: stateFile, options: .atomic) } catch { return false }
        load()
        syncStatus = "已恢复同步前快照（\(latest.lastPathComponent)）"
        return true
    }
    // P0 GET 熔断:超时/5xx/权限/解析失败一律抛错中止,调用方绝不 push 整行覆盖;
    // 只有 200+空数组才是真空云端(首次同步),200+state 非对象按解析失败处理。
    func fetchCloudRow(key: String) async throws
        -> (cloud: [String: JSONValue], updatedAt: String?, exists: Bool) {
        guard let getURL = URL(string: kSupabaseURL
            + "/rest/v1/kaogong_progress?id=eq.\(syncRowId)&select=state,updated_at") else {
            throw SyncFetchError.transport
        }
        var req = URLRequest(url: getURL)
        req.timeoutInterval = 15
        req.setValue(key, forHTTPHeaderField: "apikey")
        req.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let data: Data, resp: URLResponse
        do { (data, resp) = try await URLSession.shared.data(for: req) }
        catch { throw SyncFetchError.transport }
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw SyncFetchError.http(status) }
        struct Row: Codable { let state: JSONValue?; let updated_at: String? }
        guard let rows = try? JSONDecoder().decode([Row].self, from: data) else {
            throw SyncFetchError.parse
        }
        guard let first = rows.first else { return ([:], nil, false) } // 真空云端
        guard let st = first.state, case .object = st else { throw SyncFetchError.parse }
        return (st.obj, first.updated_at, true)
    }
    // P0 CAS 推送:行存在走 PATCH + updated_at 条件(服务端条件更新),0 行命中=已被他端改写->冲突重试;
    // 行不存在走 ignore-duplicates 插入,并发已插入同样 0 行->冲突重试。重试合并幂等(并集/取新)。
    func pushCloudRow(key: String, merged: [String: JSONValue],
                      baseUpdatedAt: String?, baseExists: Bool, baseRevision: Int)
        async throws -> SyncOutcome {
        let fmt = ISO8601DateFormatter()
        fmt.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let now = fmt.string(from: Date())
        struct RowRep: Codable { let updated_at: String? }
        func send(_ req: URLRequest) async throws -> (Int, [RowRep]) {
            let data: Data, resp: URLResponse
            do { (data, resp) = try await URLSession.shared.data(for: req) }
            catch { throw SyncFetchError.transport } // 结果未知:下次 GET 合并幂等重试,不盲目重推
            let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(status) else { throw SyncFetchError.http(status) }
            return (status, (try? JSONDecoder().decode([RowRep].self, from: data)) ?? [])
        }
        func makeReq(_ url: URL, method: String, prefer: String,
                     body: [String: JSONValue]) throws -> URLRequest {
            var r = URLRequest(url: url)
            r.httpMethod = method; r.timeoutInterval = 15
            r.setValue(key, forHTTPHeaderField: "apikey")
            r.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.setValue(prefer, forHTTPHeaderField: "Prefer")
            r.httpBody = try JSONEncoder().encode(body)
            return r
        }
        if baseExists, let base = baseUpdatedAt, !base.isEmpty {
            let enc = base.addingPercentEncoding(withAllowedCharacters:
                CharacterSet(charactersIn:
                    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")) ?? base
            guard let url = URL(string: kSupabaseURL
                + "/rest/v1/kaogong_progress?id=eq.\(syncRowId)&updated_at=eq.\(enc)&select=updated_at") else {
                throw SyncFetchError.transport
            }
            let req = try makeReq(url, method: "PATCH", prefer: "return=representation",
                                  body: ["state": .object(merged), "updated_at": .string(now)])
            let (_, rows) = try await send(req)
            return rows.isEmpty ? .conflict : .pushed(rows.first?.updated_at ?? now)
        }
        if baseExists {
            // 旧行 updated_at 为空无法 CAS:upsert 前再 GET 比对 revision/updated_at,变了就冲突重试
            let again = try await fetchCloudRow(key: key)
            if again.exists, (again.updatedAt?.isEmpty == false)
                || Int(again.cloud["revision"]?.num ?? 0) != baseRevision {
                return .conflict
            }
        }
        guard let url = URL(string: kSupabaseURL + "/rest/v1/kaogong_progress?on_conflict=id&select=updated_at") else {
            throw SyncFetchError.transport
        }
        let prefer = baseExists ? "resolution=merge-duplicates,return=representation"
                                : "resolution=ignore-duplicates,return=representation"
        let req = try makeReq(url, method: "POST", prefer: prefer,
                              body: ["id": .string(syncRowId), "state": .object(merged),
                                     "updated_at": .string(now)])
        let (_, rows) = try await send(req)
        if !baseExists && rows.isEmpty { return .conflict } // 并发已插入,重拉合并
        return .pushed(rows.first?.updated_at ?? now)
    }
    @MainActor
    func syncNow() async {
        guard syncEnabled else { syncStatus = "同步已关闭（仅本机）"; return }
        let key = syncKey
        guard !key.isEmpty else { syncStatus = "云同步已内置"; return }
        guard !syncBusy else { syncPending = true; return } // 单飞:忙时排队,别丢这批进度
        syncBusy = true
        let genAtStart = dirtyGen
        syncStatus = "同步中…"
        defer {
            syncBusy = false
            // 同步期间本机又有变更(markDirty 代次变化):再跑一轮,防旧合并结果覆新
            if syncPending || dirtyGen != genAtStart {
                syncPending = false; Task { await self.syncNow() }
            }
        }
        snapshotStateBeforeSync() // P0 push 前本地快照(保留最近3份)
        var attempt = 0
        while attempt < 3 { // P0 CAS 冲突重合并重试上限 3
            attempt += 1
            let fetched: (cloud: [String: JSONValue], updatedAt: String?, exists: Bool)
            do {
                fetched = try await fetchCloudRow(key: key) // GET 失败熔断:不进 push
            } catch let e as SyncFetchError {
                recordSyncConflict(note: e.conflictNote)
                syncStatus = e.statusText
                return
            } catch {
                recordSyncConflict(note: "拉取云端异常，已中止推送，未覆盖云端")
                syncStatus = "同步已中止（未推送，本机进度不受影响）"
                return
            }
            let cloud = fetched.cloud
            applyingCloud = true
            applyCloudToLocal(cloud)
            saveAll() // 先落盘云端合并结果,推送失败也不丢
            applyingCloud = false
            let merged = mergedCloudState(base: cloud)
            do {
                let outcome = try await pushCloudRow(
                    key: key, merged: merged, baseUpdatedAt: fetched.updatedAt,
                    baseExists: fetched.exists,
                    baseRevision: Int(cloud["revision"]?.num ?? 0))
                switch outcome {
                case .pushed(let newUpdatedAt):
                    let f = DateFormatter(); f.locale = Locale(identifier: "zh_CN")
                    f.dateFormat = "M月d日 HH:mm"
                    UserDefaults.standard.set(Int(merged["revision"]?.num ?? 0),
                                              forKey: "native.lastSyncRevision")
                    UserDefaults.standard.set(dirtyGen, forKey: "native.lastSyncGen")
                    if let u = newUpdatedAt {
                        UserDefaults.standard.set(u, forKey: "native.lastSyncUpdatedAt")
                    }
                    gcTombstones() // 已确认的过期墓碑回收
                    syncStatus = "已同步 · " + f.string(from: Date())
                    applyingCloud = true; saveAll(); applyingCloud = false
                    return
                case .conflict:
                    recordSyncConflict(
                        note: "推送时云端已被其他设备更新（第\(attempt)次），已重新拉取合并重试",
                        cloudRevision: Int(cloud["revision"]?.num ?? 0))
                    if attempt >= 3 {
                        syncStatus = "同步冲突：云端持续被其他设备更新，已保留本机进度，稍后自动重试"
                        return
                    }
                    continue
                }
            } catch let e as SyncFetchError {
                recordSyncConflict(note: "推送失败或结果未知，本机进度已保留，下次同步重新拉取合并（幂等）")
                syncStatus = e.statusText
                return
            } catch {
                syncStatus = "离线或同步失败，仅本机进度（联网后自动重试）"
                return
            }
        }
    }

    // 云端 state -> 本机（并集/取优，不删本机已有）
    func applyCloudToLocal(_ cloud: [String: JSONValue]) {
        // v90 未知字段透传 + revision/schemaVersion + 冲突记录
        for (k, v) in cloud where !Store.kKnownSyncKeys.contains(k) { unknownFields[k] = v }
        let cloudRev = Int(cloud["revision"]?.num ?? 0)
        let lastRev = UserDefaults.standard.integer(forKey: "native.lastSyncRevision")
        let lastGen = UserDefaults.standard.integer(forKey: "native.lastSyncGen")
        if cloudRev > lastRev && lastRev > 0 && dirtyGen != lastGen {
            syncConflicts.append(SyncConflict(ts: Date().timeIntervalSince1970 * 1000,
                cloudRevision: cloudRev, localRevision: revision,
                note: "云端与本机都有新进度，已按并集/取新合并"))
            if syncConflicts.count > 20 { syncConflicts = Array(syncConflicts.suffix(20)) }
        }
        revision = max(revision, cloudRev)
        let cloudSchema = Int(cloud["schemaVersion"]?.num ?? Double(kSchemaVersion))
        schemaVersion = max(kSchemaVersion, schemaVersion, cloudSchema) // 单调只升不降
        if cloudSchema > kSchemaVersion {
            recordSyncConflict(note: "云端 schema v\(cloudSchema) 高于本机 v\(kSchemaVersion)，已合并已知字段并透传未知字段，建议更新 App",
                               cloudRevision: cloudRev)
        }
        // P0 墓碑因果序列合并(max)+ Lamport 时钟推进
        for (k, v) in cloud["tombstoneSeq"]?.obj ?? [:] {
            if let seq = v.num { tombstoneSeq[k] = max(tombstoneSeq[k] ?? 0, seq) }
        }
        for (k, v) in cloud["rejoinSeq"]?.obj ?? [:] {
            if let seq = v.num { rejoinSeq[k] = max(rejoinSeq[k] ?? 0, seq) }
        }
        tombstoneClock = max(tombstoneClock, Double(cloudRev),
                             tombstoneSeq.values.max() ?? 0, rejoinSeq.values.max() ?? 0)
        for (k, v) in cloud["favDeleted"]?.obj ?? [:] {
            if let ts = v.num { favDeleted[k] = max(favDeleted[k] ?? 0, ts) }
        }
        for (k, v) in cloud["wrongDeleted"]?.obj ?? [:] {
            if let ts = v.num { wrongDeleted[k] = max(wrongDeleted[k] ?? 0, ts) }
        }
        fav.removeAll { f in
            let k = qKeyString(f.stem, f.options, f.answer)
            return tombstoneActive(kind: "fav", key: k, deletedMs: favDeleted[k],
                                   itemMs: f.updatedAt ?? 0)
        }
        // 错题墓碑 seq 为主:删除后又答错(rejoin seq 更大)不被旧墓碑吞;无 seq 旧墓碑按时间
        wrong.removeAll { w in
            let k = qKeyString(w.stem, w.options, w.answer)
            return tombstoneActive(kind: "wrong", key: k, deletedMs: wrongDeleted[k],
                                   itemMs: w.lastWrong.timeIntervalSince1970 * 1000)
        }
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
            let wKey = o["key"]?.str ?? qKeyString(s, opts, Int(a))
            if tombstoneActive(kind: "wrong", key: wKey, deletedMs: wrongDeleted[wKey],
                               itemMs: o["lastWrongMs"]?.num ?? 0) { continue }
            if wrongDeleted[wKey] != nil,
               (rejoinSeq["wrong|\(wKey)"] ?? 0) <= (tombstoneSeq["wrong|\(wKey)"] ?? 0) {
                markRejoined(kind: "wrong", key: wKey) // 他端删除后又错=重加入,记 seq 防旧墓碑再吞
            }
            if let i = wrong.firstIndex(where: { $0.qid == qid }) {
                wrong[i].wrongCount = max(wrong[i].wrongCount, Int(o["wrongCount"]?.num ?? 1))
                if (wrong[i].exp ?? "").isEmpty, let e = o["exp"]?.str, !e.isEmpty { wrong[i].exp = e }
                if wrong[i].errTag == nil { wrong[i].errTag = o["errTag"]?.str }
                if wrong[i].kpId == nil { wrong[i].kpId = o["kpId"]?.str }
                if o["seenAnswer"]?.boolean == true { wrong[i].seenAnswer = true }
                if wrong[i].subcat == nil { wrong[i].subcat = o["subcat"]?.str }
            } else {
                wrong.append(WrongItem(qid: qid, module: o["mod"]?.str ?? "综合", stem: s, options: opts,
                                       answer: Int(a), explain: o["w"]?.str ?? "",
                                       material: o["d"]?.str,
                                       wrongCount: Int(o["wrongCount"]?.num ?? 1),
                                       lastWrong: (o["lastWrongMs"]?.num).map { Date(timeIntervalSince1970: $0 / 1000) } ?? Date(),
                                       errTag: o["errTag"]?.str, kpId: o["kpId"]?.str,
                                       exp: o["exp"]?.str,
                                       seenAnswer: o["seenAnswer"]?.boolean,
                                       subcat: o["subcat"]?.str))
            }
        }
        for f in cloud["fav"]?.arr ?? [] {
            let o = f.obj
            guard let s = o["s"]?.str, let a = o["a"]?.num else { continue }
            let opts = (o["o"]?.arr ?? []).compactMap { $0.str }
            let qid = o["qid"]?.num.map { Int($0) }
            let key = qid ?? stableIntKey(s, opts, Int(a))
            let cloudTs = o["updatedAt"]?.num ?? 0
            let favKey = o["key"]?.str ?? qKeyString(s, opts, Int(a))
            if tombstoneActive(kind: "fav", key: favKey, deletedMs: favDeleted[favKey],
                               itemMs: cloudTs) { continue }
            if favDeleted[favKey] != nil,
               (rejoinSeq["fav|\(favKey)"] ?? 0) <= (tombstoneSeq["fav|\(favKey)"] ?? 0) {
                markRejoined(kind: "fav", key: favKey)
            }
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
                    let localUpdated = localEssayDraftUpdated[eid] ?? 0
                    if localEssayDrafts[eid] == nil || cloudUpdated > localUpdated {
                        localEssayDrafts[eid] = text
                        if cloudUpdated > 0 { localEssayDraftUpdated[eid] = cloudUpdated }
                    }
                }
            }
        }
        if let grades = cloud["aiGrades"]?.obj {
            for (eid, v) in grades {
                if let d = try? JSONEncoder().encode(v),
                   let g = try? JSONDecoder().decode(EssayGrade.self, from: d),
                   (g.updatedAt ?? 0) > (essayGrades[eid]?.updatedAt ?? -1) {
                    essayGrades[eid] = g // 按 updatedAt 取新,旧批改不覆新批改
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
                                                   perMod: perMod,
                                                   guessN: o["guessN"]?.num.map { Int($0) },
                                                   unknownN: o["unknownN"]?.num.map { Int($0) },
                                                   unansweredN: o["unansweredN"]?.num.map { Int($0) },
                                                   timeoutN: o["timeoutN"]?.num.map { Int($0) }))
            }
        }
        if let dbm = cloud["doneByMod"]?.obj {
            for (k, v) in dbm { doneByMod[k] = max(doneByMod[k] ?? 0, Int(v.num ?? 0)) }
        }
        if let rbm = cloud["rightByMod"]?.obj {
            for (k, v) in rbm { rightByMod[k] = max(rightByMod[k] ?? 0, Int(v.num ?? 0)) }
        }
        // v45:复测队列/错因/知识点/申论二稿/时政 上云合并(此前只存本机,换设备全丢)
        for (k, v) in cloud["reviewDeleted"]?.obj ?? [:] {
            if let ts = v.num { reviewDeleted[k] = max(reviewDeleted[k] ?? 0, ts) }
        }
        if let v = cloud["reviewQueue"], let d = try? JSONEncoder().encode(v),
           let items = try? JSONDecoder().decode([ReviewItem].self, from: d) {
            for item in items {
                if tombstoneActive(kind: "review", key: item.key,
                                   deletedMs: reviewDeleted[item.key],
                                   itemMs: item.updatedAt ?? 0) { continue }
                if reviewDeleted[item.key] != nil,
                   (rejoinSeq["review|\(item.key)"] ?? 0) <= (tombstoneSeq["review|\(item.key)"] ?? 0) {
                    markRejoined(kind: "review", key: item.key)
                }
                if let i = reviewQueue.firstIndex(where: { $0.key == item.key }) {
                    if (item.updatedAt ?? 0) > (reviewQueue[i].updatedAt ?? 0) { reviewQueue[i] = item }
                } else { reviewQueue.append(item) }
            }
            reviewQueue.removeAll { r in
                tombstoneActive(kind: "review", key: r.key, deletedMs: reviewDeleted[r.key],
                                itemMs: r.updatedAt ?? 0)
            }
            for i in reviewQueue.indices { reviewQueue[i].next = nativeDayString(reviewQueue[i].next) }
        }
        for (k, v) in cloud["errTags"]?.obj ?? [:] {
            errTags[k] = max(errTags[k] ?? 0, Int(v.num ?? 0))
        }
        if let v = cloud["kpStats"], let d = try? JSONEncoder().encode(v),
           let stats = try? JSONDecoder().decode([String: KpStat].self, from: d) {
            for (kp, st) in stats {
                var cur = kpStats[kp] ?? KpStat(title: st.title)
                cur.attempts = max(cur.attempts, st.attempts)
                cur.correct = min(cur.attempts, max(cur.correct, st.correct))
                if cur.title.isEmpty { cur.title = st.title }
                cur.lastDay = max(cur.lastDay, st.lastDay)
                kpStats[kp] = cur
            }
        }
        if let v = cloud["essayDue"], let d = try? JSONEncoder().encode(v),
           let dues = try? JSONDecoder().decode([EssayDue].self, from: d) {
            for due in dues {
                if let i = essayDue.firstIndex(where: { $0.id == due.id }) {
                    if nativeDayString(due.due) > nativeDayString(essayDue[i].due) { essayDue[i] = due }
                } else { essayDue.append(due) }
            }
        }
        if let v = cloud["dailyEssay"], let d = try? JSONEncoder().encode(v),
           let states = try? JSONDecoder().decode([String: DailyEssayState].self, from: d) {
            for (k, inS) in states {
                if let cur = dailyEssay[k] {
                    if inS.updatedAt >= cur.updatedAt {
                        var merged = inS
                        merged.seen = max(cur.seen, inS.seen); merged.imitated = max(cur.imitated, inS.imitated)
                        dailyEssay[k] = merged
                    } else {
                        var merged = cur
                        merged.seen = max(cur.seen, inS.seen); merged.imitated = max(cur.imitated, inS.imitated)
                        dailyEssay[k] = merged
                    }
                } else { dailyEssay[k] = inS }
            }
        }
        if let v = cloud["teach5"], let d = try? JSONEncoder().encode(v),
           let t5 = try? JSONDecoder().decode(Teach5State.self, from: d) {
            mergeTeach5(t5)
        }
        for (k, v) in cloud["szWrong"]?.obj ?? [:] {
            szWrong[k] = max(szWrong[k] ?? 0, Int(v.num ?? 0))
        }
        if let v = cloud["szHistory"], let d = try? JSONEncoder().encode(v),
           let hist = try? JSONDecoder().decode([SZHistoryItem].self, from: d) {
            for h in hist where !szHistory.contains(where: { $0.ts == h.ts && $0.mode == h.mode }) {
                szHistory.append(h)
            }
            szHistory.sort { $0.ts < $1.ts }
            if szHistory.count > 50 { szHistory = Array(szHistory.suffix(50)) }
        }
        // v90/v91/v92 新字段合并
        if let v = cloud["attemptEvents"], let d = try? JSONEncoder().encode(v),
           let evs = try? JSONDecoder().decode([AttemptEvent].self, from: d) {
            for e in evs where !attemptEvents.contains(where: { $0.id == e.id }) {
                attemptEvents.append(e)
            }
            attemptEvents.sort { $0.ts < $1.ts }
            if attemptEvents.count > 2000 {
                recordSyncConflict(note: "事件账本超过2000条上限，已截断最旧 \(attemptEvents.count - 2000) 条（kpState 聚合保留）",
                                   cloudRevision: cloudRev)
                attemptEvents = Array(attemptEvents.suffix(2000))
            }
        }
        if let v = cloud["kpState"], let d = try? JSONEncoder().encode(v),
           let states = try? JSONDecoder().decode([String: KpState].self, from: d) {
            for (kp, st) in states where st.updatedAt >= (kpState[kp]?.updatedAt ?? -1) {
                kpState[kp] = st
            }
        }
        if let v = cloud["mockDiag"], let d = try? JSONEncoder().encode(v),
           let diag = try? JSONDecoder().decode(MockDiag.self, from: d) {
            if mockDiag == nil || diag.day >= (mockDiag?.day ?? "") { mockDiag = diag }
        }
        if let v = cloud["expTree"], let d = try? JSONEncoder().encode(v),
           let tree = try? JSONDecoder().decode([String: ExpTreeNode].self, from: d) {
            for (kp, node) in tree {
                var cur = expTree[kp] ?? ExpTreeNode(title: node.title, items: [])
                if cur.title.isEmpty { cur.title = node.title }
                for item in node.items
                where !cur.items.contains(where: { $0.text == item.text && $0.qkey == item.qkey && $0.day == item.day }) {
                    cur.items.append(item)
                }
                cur.items = Array(cur.items.suffix(5))
                expTree[kp] = cur
            }
        }
        if let v = cloud["coachIngested"], let d = try? JSONEncoder().encode(v),
           let ing = try? JSONDecoder().decode([String: CoachIngested].self, from: d) {
            for (lid, x) in ing {
                var cur = coachIngested[lid] ?? CoachIngested()
                cur.causes = max(cur.causes, x.causes); cur.notes = max(cur.notes, x.notes)
                coachIngested[lid] = cur
            }
        }
        for key in ["essayDrafts", "essayDraftRecs"] { // P0 旧名兼容读,canonical 后合并优先
            guard let v = cloud[key], let d = try? JSONEncoder().encode(v),
                  let recs = try? JSONDecoder().decode([String: EssayDraftRec].self, from: d)
            else { continue }
            for (eid, rec) in recs where rec.updatedAt >= (essayDraftRecs[eid]?.updatedAt ?? -1) {
                essayDraftRecs[eid] = rec
            }
        }
        if let v = cloud["syncConflicts"], let d = try? JSONEncoder().encode(v),
           let confs = try? JSONDecoder().decode([SyncConflict].self, from: d) {
            for c in confs where !syncConflicts.contains(where: { $0.ts == c.ts }) {
                syncConflicts.append(c)
            }
            syncConflicts.sort { $0.ts < $1.ts }
            if syncConflicts.count > 20 { syncConflicts = Array(syncConflicts.suffix(20)) }
        }
        if let cb = cloud["coachBackup"],
           (cb.obj["ts"]?.num ?? 0) >= (coachBackup?.obj["ts"]?.num ?? 0) {
            coachBackup = cb
            restoreCoachBackup(cb) // 仅本机无私教数据时恢复会话
        }
    }
    // v90 coachBackup恢复:本机已有私教数据绝不覆盖;无会话才恢复,错因/笔记增量回写
    func restoreCoachBackup(_ cb: JSONValue) {
        let data = cb.obj["data"]?.obj ?? [:]
        if CoachStore.load() == nil, let sessV = data["session"],
           let d = try? JSONEncoder().encode(sessV),
           let sess = try? JSONDecoder().decode(CoachSession.self, from: d) {
            CoachStore.save(sess)
        }
        for (lid, lv) in data["lessons"]?.obj ?? [:] {
            let causes: [(String, String)] = (lv.obj["causes"]?.arr ?? []).map {
                ($0.obj["cause"]?.str ?? "", $0.obj["day"]?.str ?? "")
            }
            let notes: [(String, String, String)] = (lv.obj["notes"]?.arr ?? []).map {
                ($0.obj["note"]?.str ?? "", $0.obj["cause"]?.str ?? "", $0.obj["day"]?.str ?? "")
            }
            _ = ingestCoachCausesNotes(lessonId: lid, causes: causes, notes: notes)
        }
        _ = coachWriteback()
    }

    // 本机 -> 云端 state（在云端原对象上合并，未知字段原样保留）
    func mergedCloudState(base: [String: JSONValue]) -> [String: JSONValue] {
        gcTombstones() // P0 已确认过期墓碑不再随行推送
        var s = base
        for (k, v) in unknownFields where s[k] == nil { s[k] = v } // 未知字段透传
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
            // 墓碑 seq 为主防复活;删除后又答错(rejoin seq 更大)保留
            if let k = w.obj["key"]?.str,
               !tombstoneActive(kind: "wrong", key: k, deletedMs: wrongDeleted[k],
                                itemMs: w.obj["lastWrongMs"]?.num ?? 0) {
                wrongByKey[k] = w
            }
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
            if let t = w.errTag { o["errTag"] = .string(t) }
            if let kp = w.kpId { o["kpId"] = .string(kp) }
            if w.seenAnswer == true { o["seenAnswer"] = .bool(true) }
            if let sc = w.subcat { o["subcat"] = .string(sc) }
            o["lastWrongMs"] = .number(max(o["lastWrongMs"]?.num ?? 0, w.lastWrong.timeIntervalSince1970 * 1000))
            o["qid"] = w.qid > 0 ? .number(Double(w.qid)) : (o["qid"] ?? .null)
            wrongByKey[k] = .object(o)
        }
        s["wrong"] = .array(Array(wrongByKey.values))
        // fav 并集（笔记取非空）
        var favByKey: [String: JSONValue] = [:]
        for f in s["fav"]?.arr ?? [] {
            if let k = f.obj["key"]?.str {
                if tombstoneActive(kind: "fav", key: k, deletedMs: favDeleted[k],
                                   itemMs: f.obj["updatedAt"]?.num ?? 0) { continue }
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
        for (eid, text) in localEssayDrafts {
            var o = essays[eid]?.obj ?? [:]
            let cloudUpdated = o["nativeUpdated"]?.num ?? 0
            let localUpdated = localEssayDraftUpdated[eid] ?? 0
            if o["text"]?.str == nil || localUpdated >= cloudUpdated {
                o["text"] = .string(text)
                if localUpdated > 0 { o["nativeUpdated"] = .number(localUpdated) }
            }
            essays[eid] = .object(o)
        }
        s["essays"] = .object(essays)
        // aiGrades 并集（按 updatedAt 取新,旧设备不覆新批改）
        var grades = s["aiGrades"]?.obj ?? [:]
        for (eid, g) in essayGrades {
            let cloudTs = grades[eid]?.obj["updatedAt"]?.num ?? -1
            if (g.updatedAt ?? 0) >= cloudTs { grades[eid] = JSONValue.from(g) }
        }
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
                var ho: [String: JSONValue] = ["day": .string(webDayString(h.day)), "id": .string(h.id),
                                     "title": .string(h.title), "score": .number(Double(h.score)),
                                     "total": .number(Double(h.total)), "perMod": .object(perMod)]
                if let v = h.guessN { ho["guessN"] = .number(Double(v)) }
                if let v = h.unknownN { ho["unknownN"] = .number(Double(v)) }
                if let v = h.unansweredN { ho["unansweredN"] = .number(Double(v)) }
                if let v = h.timeoutN { ho["timeoutN"] = .number(Double(v)) }
                hist.append(.object(ho))
            }
        }
        s["mockHistory"] = .array(Array(hist.suffix(50)))
        // mockProgress：本机有未交卷才覆盖，云端有而本机没有时保留云端;
        // 用磁盘最新值(latestMockProgress),@Published 版在答题中不更新、可能过期
        if let p = (hasLatestMockProgress ? latestMockProgress : mockProgress) {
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
        // v45 字段上云(applyCloudToLocal 已先并集,此处写合并结果;墓碑随行防复活)
        s["reviewQueue"] = JSONValue.from(reviewQueue.filter {
            !tombstoneActive(kind: "review", key: $0.key, deletedMs: reviewDeleted[$0.key],
                             itemMs: $0.updatedAt ?? 0)
        })
        s["reviewDeleted"] = .object(reviewDeleted.mapValues { .number($0) })
        s["errTags"] = .object(errTags.mapValues { .number(Double($0)) })
        s["kpStats"] = JSONValue.from(kpStats)
        s["essayDue"] = JSONValue.from(essayDue)
        s["dailyEssay"] = JSONValue.from(dailyEssay)
        s["teach5"] = JSONValue.from(teach5)
        s["szWrong"] = .object(szWrong.mapValues { .number(Double($0)) })
        s["szHistory"] = JSONValue.from(szHistory)
        // v90/v91/v92 新字段上云
        var evById: [String: JSONValue] = [:]
        for e in s["attemptEvents"]?.arr ?? [] {
            if let id = e.obj["id"]?.str { evById[id] = e }
        }
        for e in attemptEvents { evById[e.id] = JSONValue.from(e) }
        let evs = evById.values.sorted { ($0.obj["ts"]?.num ?? 0) < ($1.obj["ts"]?.num ?? 0) }
        s["attemptEvents"] = .array(Array(evs.suffix(2000)))
        s["kpState"] = JSONValue.from(kpState)
        if let d = mockDiag { s["mockDiag"] = JSONValue.from(d) }
        s["expTree"] = JSONValue.from(expTree)
        s["coachIngested"] = JSONValue.from(coachIngested)
        if let cb = coachBackupCapture() { coachBackup = cb; s["coachBackup"] = cb }
        s["essayDrafts"] = JSONValue.from(essayDraftRecs) // 过渡镜像:网页v92仍读旧键,三端切完后删
        s["essayDraftRecs"] = JSONValue.from(essayDraftRecs)
        s["syncConflicts"] = JSONValue.from(Array(syncConflicts.suffix(20)))
        s["tombstoneSeq"] = .object(tombstoneSeq.mapValues { .number($0) }) // P0 因果序列随行
        s["rejoinSeq"] = .object(rejoinSeq.mapValues { .number($0) })
        s["writerId"] = .string(writerId)
        let audit = QualityGate.shared.snapshot().1 // P0 动态治理数字,不再写死
        s["qualityAudit"] = .object(["a": .number(Double(audit.a)), "b": .number(Double(audit.b)),
                                     "c": .number(Double(audit.c)), "d": .number(Double(audit.d)),
                                     "disputed": .number(Double(audit.disputed)),
                                     "gated": .number(Double(audit.gatedCount)),
                                     "version": .number(Double(audit.version)),
                                     "generated": .string(audit.generated),
                                     "ts": .number(Date().timeIntervalSince1970 * 1000)])
        s["fsrsMode"] = .string("shadow")
        revision = max(revision, Int(base["revision"]?.num ?? 0), Int(tombstoneClock)) + 1 // revision 盖过墓碑 seq,GC 确认才成立
        schemaVersion = max(kSchemaVersion, schemaVersion,
                            Int(base["schemaVersion"]?.num ?? Double(kSchemaVersion)))
        s["revision"] = .number(Double(revision))
        s["schemaVersion"] = .number(Double(schemaVersion))
        return s
    }
}

// 66微课讲解数据:由网页版 index.html 的 LESSONS 数组原样提取(JSON+Base64嵌入,离线可用)
let kLessonsB64: [String] = [
    "W3siaWQiOiAiTDEiLCAibW9kIjogIuiogOivreeQhuinoyIsICJ0aXRsZSI6ICLpgLvovpHloavnqbogwrcg5a6e6K+N5LiO5oiQ6K+tIiwgIm1pbnMiOiA1MCwgInJlYWwiOiB0cnVlLCAiaW50cm8iOiBbIuWFiOivtOi/meexu+mimOmVv+S7gOS5iOagt++8muS4gOauteivnemHjOaMluaOieS4gOWIsOS4ieS4quivje+8jOe7meS9oOWbm+S4qumAiemhue+8iOavj+S4qumAiemhueaYr+S4gOe7hOivje+8ie+8jOiuqeS9oOmAieWhq+i/m+WOu+acgOmAmumhuuOAgeacgOi0tOWIh+eahOS4gOe7hOOAguWug+aYr+iogOivreeQhuino+mHjOmimOmHj+acgOWkp+eahOS4gOexu+mimO+8jOays+WNl+ecgeiAg+eahOiogOivremDqOWIhui/keS4gOWNiuaYr+Wug++8jOaJgOS7pei/meS4gOivvuaYr+aVtOS4quiogOivreaooeWdl+eahOWcsOWfuuOAgiIsICLkuLrku4DkuYjlvojlpJrkurrop4nlvpfpmr7vvJ/lm6DkuLrlroPogIPnmoTkuI3mmK/orqTor4blpJrlsJHor43vvIzogIzmmK/nu4blvq7lt67liKvvvJrkuKTkuKror43mhI/mgJ3lt67kuI3lpJrvvIzkvYbovbvph43kuI3lkIzjgIHmkK3phY3nmoTlr7nosaHkuI3lkIzjgIHmhJ/mg4XoibLlvankuI3lkIzjgILogIPor5XlsLHmmK/lnKjov5nlh6Dmr6vnsbPnmoTlt67liKvph4zliIbpq5jkuIvjgIIiLCAi6Zu25Z+656GA5YWI5bu656uL5LiJ5Liq5qaC5b+144CC56ys5LiA77yM6K+t5aKD77ya56m65YmN56m65ZCO55qE5Y+l5a2Q5Lya57uZ5Ye65o+Q56S677yM5aGr5LuA5LmI6K+N5LiN5piv5Yet5oSf6KeJ77yM6ICM5piv6KKr5LiK5LiL5paH6ZmQ5a6a55qE44CC56ys5LqM77yM5pCt6YWN77ya5pyJ5Lqb6K+N5Y+q6IO96Lef54m55a6a55qE5a+56LGh6L+e55So77yM5q+U5aaC44CM5Y+R5oms44CN5o6l57K+56We44CB5Lyg57uf77yM44CM5Y+R5oyl44CN5o6l5L2c55So44CB5LyY5Yq/77yM5o6l6ZSZ5LqG5bCx5piv6ZSZ44CC56ys5LiJ77yM6Imy5b2p77ya6KSS5LmJ44CB6LSs5LmJ44CB5Lit5oCn6KaB5ZKM5paH5q6155qE5oCB5bqm5LiA6Ie077yM5aS45Lq655qE5Zyw5pa55LiN6IO95aGr6LSs5LmJ6K+N44CCIiwgIuWBmui/meexu+mimOeahOmhuuW6j+awuOi/nOaYr++8muWFiOivu+aWh+auteaJvuaPkOekuu+8jOWGjemAkOepuuaOkumZpOOAguS4jeimgeS4gOS4iuadpeWwseebr+edgOmAiemhueeMnO+8jOmAiemhueaYr+eUqOadpeaOkumZpOeahO+8jOS4jeaYr+eUqOadpemAieeahOOAgiJdLCAibWV0aG9kIjogWyLpgJror7vlhajmrrXlho3kuIvmiYvvvJrlhYjmiormlbTmrrXor53or7vlrozvvIzlvITmuIXlroPlnKjorrLku4DkuYjjgIHmgIHluqbmmK/opJLmmK/otKzvvIzlho3lm57lpLTnnIvnqbrjgILlj6ror7vnqbrmiYDlnKjnmoTljYrlj6XvvIzmmK/kuKLliIbnrKzkuIDlkI3nmoTljp/lm6DjgIIiLCAi5om+5o+Q56S66K+N77ya56m655qE5YmN5ZCO5bi45pyJ6Kej6YeK44CB5a+55bqU5oiW6L2s5oqY4oCU4oCU44CM5Y+N5aSN5omT56Oo5Yiw5YiG5q+r5LiN5beu44CN5o+Q56S66K6k55yf77yM44CM5L2G5piv44CB5Y2044CN5o+Q56S65YmN5ZCO5oSP5oCd55u45Y+N77yM44CM55Sa6Iez44CB5pu044CN5o+Q56S656iL5bqm6YCS6L+b44CC5o+Q56S65om+5Yiw5LqG77yM56m655qE5oSP5oCd5bCx5a6a5L2P5LqG5LiA5aSn5Y2K44CCIiwgIuWkmuepuumimOWFiOWBmuacgOacieaKiuaPoeeahOepuu+8muWTquS4quepuueahOaPkOekuuacgOaYjuaYvuOAgeWTquS4quivjeS9oOacgOeGn++8jOWFiOS7juWug+WFpeaJi++8jOeUqOWug+aOkumZpOaOieS4gOWIsOS4pOS4qumAiemhue+8jOWGjeeci+WJqeS4i+eahOepuu+8jOmavuW6pueri+WIu+WHj+WNiuOAgiIsICLovqjov5HkuYnor43mr5TkuInmoLfvvJrmr5Tovbvph43vvIjjgIznoLTlnY/jgI3mr5TjgIzmjZ/lnY/jgI3ph43vvInjgIHmr5TojIPlm7TvvIjjgIzniLHmiLTjgI3lj6rnlKjkuo7kurrvvIzjgIzniLHmiqTjgI3kurrjgIHnianpg73lj6/ku6XvvInjgIHmr5TmkK3phY3vvIjjgIzmlLnov5vjgI3mjqXmlrnms5XjgIHlt6XkvZzvvIzjgIzmlLnlloTjgI3mjqXnlJ/mtLvjgIHlhbPns7vjgIHnjq/looPvvInjgIIiLCAi5oiQ6K+t5YWI5p+l5Lik5Lu25LqL77ya5oSf5oOF6Imy5b2p5a+55LiN5a+577yI6KSS6LSs5Yir5Y+N77yJ44CB5L2/55So5a+56LGh5a+55LiN5a+577yI44CM6Z2S5qKF56u56ams44CN5Y+q6IO95b2i5a6555S35aWz5bCP5pe25YCZ55qE5oOF6LCK77yM55So5Zyo5ZCM5LqL6Lqr5LiK5bCx5piv6ZSZ77yJ44CCIiwgIumAieWujOS7o+WFpemAmuivu+S4gOmBje+8muivu+i1t+adpemhuuOAgemAu+i+kemAmuOAgeiJsuW9qeS4gOiHtO+8jOaJjeeul+Wumueov++8m+S7u+S9leS4gOWkhOWIq+aJremDveimgeWbnuWktOaNouOAgiJdLCAiZXgiOiB7InMiOiAi5L6L6aKY77ya6L+Z5L2N6ICB5bel5Yyg5YGa5LqL5LiA5ZCRX19fX++8jOWTquaAleaYr+acgOS4jei1t+ecvOeahOmbtuS7tu+8jOS5n+imgeWPjeWkjeaJk+ejqOWIsOWIhuavq+S4jeW3ruOAgiIsICJvIjogWyLkuIDkuJ3kuI3oi58iLCAi57KX5p6d5aSn5Y+2IiwgIuaVt+ihjeS6huS6iyIsICLlvpfov4fkuJTov4ciXSwgImEiOiAwLCAidyI6ICLlkI7mlofjgIzlj43lpI3miZPno6jliLDliIbmr6vkuI3lt67jgI3lsLHmmK/mj5DnpLrvvJrlvaLlrrnlgZrkuovorqTnnJ/jgIHkuIDngrnkuI3pqazomY7vvIzmraPmmK/jgIzkuIDkuJ3kuI3oi5/jgI3jgILlhbbkvZnkuInpobnpg73mmK/pqazomY7mlbfooY3vvIzkuI7or63looPnm7jlj43jgIIifSwgImV4MiI6IHsicyI6ICLkvovpopjkuozvvJrku5blgZrkuovmgLvmmK9fX19f77yM5LuO5LiN5ouW5rOl5bim5rC077yM5Lqk5Luj55qE5Lu75Yqh5b2T5aSp5bCx6IO95Yqe5a6M44CCIiwgIm8iOiBbIumbt+WOiemjjuihjCIsICLmi5bmi5bmi4nmi4kiLCAi54q56LGr5LiN5YazIiwgIuaFouaFouWQnuWQniJdLCAiYSI6IDAsICJ3IjogIuesrOS4gOatpeaJvuaPkOekuu+8muepuuWQjueahOOAjOS7juS4jeaLluazpeW4puawtOOAgeS6pOS7o+eahOS7u+WKoeW9k+WkqeWwseiDveWKnuWujOOAjeaKiuaEj+aAneWumuatu+S6huKAlOKAlOihjOWKqOi/hemAn+OAgeWKnuS6i+aenOaWreOAguesrOS6jOatpemAkOmhueaOkumZpO+8muaLluaLluaLieaLieOAgeaFouaFouWQnuWQnumDveaYr+ejqOi5re+8jOeKueixq+S4jeWGs+aYr+aLv+S4jeWumuS4u+aEj++8jOmDveS4juaPkOekuuebuOWPjeOAguWPquacieOAjOmbt+WOiemjjuihjOOAjeW9ouWuueihjOWKqOi/hemAn+OAgeaenOaWreacieWKm++8jOS4juaPkOekuuWujOWFqOWvueW6lOOAguesrOS4ieatpeS7o+WFpemAmuivu++8muivreS5iemhuuOAgeiJsuW9qeato++8jOWumumAiSBB44CCIn0sICJ0cmFwcyI6IFsi5Lik5Liq56m655qE6aKY77yM5YWI5YGa5pyJ5oqK5o+h55qE6YKj5Liq56m677yM55So5a6D5o6S6Zmk6YCJ6aG577yM5YaN5Zue5aS055yL5Y+m5LiA5Liq56m644CCIiwgIumBh+WIsOmDveiupOivhueahOaIkOivreWIq+aApeedgOmAie+8jOWFiOaDs+Wug+OAjOS4jeiDveeUqOWcqOWTquOAje+8muaQremFjeWvueixoemUme+8jOavlOivjeS5ieS4jeaHguabtOW4uOingeOAgiIsICLmnJvmlofnlJ/kuYnmmK/miJDor63nrKzkuIDlpKflnZHvvJrjgIzlt67lvLrkurrmhI/jgI3mmK/lpKfoh7Tku6Tkurrmu6HmhI/vvIjopJLkuYnvvInvvIzkuI3mmK/kuI3mu6HmhI/vvJvjgIzmlofkuI3liqDngrnjgI3mmK/lhpnlvpflv6vogIzlpb3vvIzkuI3mmK/mtoLmlLnjgILmi7/kuI3lh4bml7bvvIzlm57mg7PlroPmnIDluLjop4HnmoTnlKjkvovjgIIiLCAi56iL5bqm6K+N6KaB5a+55L2N77ya5paH5q616K+044CM55Wl5pyJ5pS55ZaE44CN5bCx5LiN6IO95aGr44CM54SV54S25LiA5paw44CN77yM6K+044CM5b275bqV5aSx6LSl44CN5bCx5LiN6IO95aGr44CM56iN5pyJ5oyr5oqY44CN77yM6L276YeN5a+55LiN5LiK5ZCM5qC35o6S6Zmk44CCIl0sICJzdW0iOiAi6YC76L6R5aGr56m65LiN6Z2g6IOM6K+N5rW377yM6Z2g5LiJ5Lu25LqL77ya6K+75YWo5q6144CB5om+5o+Q56S644CB5q+U5beu5Yir44CC5YWI55So6K+t5aKD5a6a5L2P56m655qE5aSn5oSP77yM5YaN5Zyo6L+R5LmJ6K+N5LmL6Ze05q+U6L276YeN44CB5q+U6IyD5Zu044CB5q+U5pCt6YWN77yM5pyA5ZCO5Luj5YWl6YCa6K+756Gu6K6k44CCIiwgInF1aXoiOiBbeyJzIjogIuS4luS6i+eahOWPmOWMluWmgl9fX1/vvIznpL7kvJrnmoTlj5HlsZXotormnaXotorlv6vvvIzmlYXkuaHnmoTpnaLosoxfX19f77yM5L2G5pu05paw5Lit5Lmf5pyJ5peg5rOV5byl6KGl55qE6YGX5oa+44CCIiwgIm8iOiBbIuayp+a1t+ahkeeUsCDlj5jljJblpJrnq68iLCAi55m95LqR6IuN54uXIOaXpeaWsOaciOW8giIsICLml6Xlh7rml6XokL0g5aaC6ZqU5LiJ56eLIiwgIuS6keiwsuazouivoSDlpKnnv7vlnLDopoYiXSwgImEiOiAxLCAidyI6ICLjgIznmb3kupHoi43ni5fjgI3mr5TllrvkuJbkuovlj5jlubvml6DluLjvvIzmraPlkIjjgIzkuJbkuovnmoTlj5jljJbjgI3vvJvnpL7kvJrlj5HlsZXlv6vvvIzmlYXkuaHpnaLosozjgIzml6XmlrDmnIjlvILjgI3jgILjgIzmsqfmtbfmoZHnlLDjgI3kvqfph43lj5jljJblt6jlpKfkuJTljobml7bkuYXov5zvvIzjgIzlj5jljJblpJrnq6/jgI3lpJrlvaLlrrnoirHmoLflpJrvvJvjgIzlpoLpmpTkuInnp4vjgI3mmK/mgJ3lv7XkuYvmg4XvvJvjgIzkupHosLLms6Lor6HjgI3lvaLlrrnlsYDlir/or6HosLLvvIzlnYfkuI3lkIjjgIIifSwgeyJzIjogIua1t+ixmue+pOW+iOW/q+WcsOWJjeWJjeWQjuWQjl9fX1/vvIzlpb3lg4/lnKjmjpLpmJ/kvLznmoRfX19f6Zif5LyN77yM54S25ZCO77yM6ZqP552A5LiA5Liq5LiN6K+m55qE5L+h5Y+377yM5a6D5Lus5YWo6YO96L2s5bC+5ZCR5aSn5rW3X19fX+OAgua1t+ixmuacieWkp+eahOWktOiEkeWSjOWkmueaseeahOWkp+iEkeearuWxgu+8jOS4juS6uuiEkeW5tuaXoOS4pOagt+OAguS4gOiIrOiupOS4uu+8jOa1t+ixmuWktOiEkeeahOS4u+imgeS9nOeUqOWcqOS6juWItumAoOmfs+iur+OAguWcqOa1t+W6leinhuWKm+WPl+mZkO+8jOWjsOmfs+aYr+W+iOWlveeahF9fX1/mlrnlvI/vvIzogIzmtbfosZrlhbfmnInkuI3lkIznmoTkvKDlo7Dms5XjgIIiLCAibyI6IFsi5ri45YqoIOiwg+aVtCDmjLrov5sg5Lyg6YCSIiwgIua4uOeOqSDosIPliqgg6L+b5Y+RIOS8oOi+viIsICLmuLjliqgg6LCD5pW0IOi/m+WPkSDkvKDovr4iLCAi5ri4546pIOiwg+WKqCDmjLrov5sg5Lyg6YCSIl0sICJhIjogMiwgInciOiAi5rW36LGa5Zyo5rC05Lit5piv44CM5ri45Yqo44CN5LiN5piv44CM5ri4546p44CN77yb6Zif5LyN55So44CM6LCD5pW044CN77yM44CM6LCD5Yqo44CN5aSa55So5LqO5Lq65ZGY44CB5YW15Yqb55qE6LCD6YWN77yb44CM6L+b5Y+R44CN5piv5Ye65Y+R5YmN6L+b77yM44CM5oy66L+b44CN5aSa5oyH5Yab6Zif5ZCR57q15rex5o6o6L+b77yb5aOw6Z+z55qE5L2c55So5piv5oqK5L+h5oGv44CM5Lyg6L6+44CN57uZ5ZCM5Ly077yM5by66LCD55So5aOw6Z+z5Lqk5rWB77yM6YCJ44CM5Lyg6L6+44CN44CCIn0sIHsicyI6ICLor5rnhLbvvIzmiJHku6znmoTmsJHml4/nu4/ljobkuobpmr7ku6XorqHmlbDnmoRfX19f77yM5Y+v5piv5Lit5Y2O5rCR5peP6aG95by65LiN5bGI55qE57K+5rCU56We5ZKM6Ieq5L+h5Yqb5LuO5p2l6YO95rKh5pyJX19fX+i/h++8jOWug+eKueWmguS4gOW6p+W3jeWzqOWjruS4veawuOS4jeWAkueahOS4h+mHjOmVv+Wfju+8jOWxueeri+WcqOS4reWNjuWEv+Wls+eahOW/g+mHjO+8jOW5tl9fX1/kuI3nu53vvIznurXnhLbljobnu4/ljYPlubTnmoTpo47pm6jmsqfmoZHjgIIiLCAibyI6IFsi5YaF5aSW5Lqk5ZuwIOeGhOeBrSDmqKrkupgiLCAi6LWw5oqV5peg6LevIOa2iOeBrSDogLjnq4siLCAi5bGx56m35rC05bC9IOe7neeB",
    "rSDkvLjlsZUiLCAi5YaF5b+n5aSW5oKjIOazr+eBrSDnu7Xlu7YiXSwgImEiOiAzLCAidyI6ICLmsJHml4/nu4/ljobnmoTlm7Dpmr7lsYDpnaLnlKjjgIzlhoXlv6flpJbmgqPjgI3vvJvnsr7npZ7lsYLpnaLnmoTmtojkuqHnlKjjgIzms6/nga3jgI3vvJvjgIznu7Xlu7bkuI3nu53jgI3mmK/lm7rlrprmkK3phY3vvIzlvaLlrrnov57nu63kuI3mlq3jgILjgIznhoTnga3jgI3lpJrmjIfngavnhLDvvIzjgIzmqKrkupjjgI3mjIfmqKrlkJHlu7blsZXvvIzkuI7jgIzkuI3nu53jgI3kuI3mkK3jgIIifSwgeyJzIjogIui/mea3seWxheWkquWNjuWxseS4reeahOS6kea5lu+8jOWNg+eZvuW5tOadpeS7sOacm+edgOiLjee/oOWPpOacqO+8jF9fX1/nnYDnq7nmnpfpo47or63vvIzlu7bmjLnnnYDmtpPmtpPmuqrmtYHvvIzono3lpKnlnLDml6XmnIjkuo7mgIDkuK3jgILop4Hor4HnnYDlsbHmsrPmsqfmoZHvvIxfX19f552A6L+Z5pa55Y+k6ICB55qE5Zyf5Zyw44CC5LqO5LiH54mp55Sf6ZW/55qE6IqC5aWP5Lit77yM5oSf55+l552A5aSn5Zyw55qE5Ya35pqW77yM6Jma5oCA6Iul6LC35Zyw6buY6buYX19fX+edgOWOhuWPsuWygeaciOOAgiIsICJvIjogWyLogYblkKwg5a6I5pybIOayiea9nCIsICLlgL7lkKwg5a6I5oqkIOayiea9nCIsICLogYblkKwg5a6I5pybIOayiea3gCIsICLlgL7lkKwg5a6I5oqkIOayiea3gCJdLCAiYSI6IDIsICJ3IjogIuOAjOiBhuWQrOOAjeaYr+S5pumdouWMlueahOeUqOW/g+WQrO+8jOS4juOAjOerueael+mjjuivreOAjeeahOaWh+WtpuivreWig+abtOWQiO+8jOOAjOWAvuWQrOOAjeWkmueUqOS6juWQrOWPluaEj+inge+8m+OAjOWuiOacm+OAjei/meaWueWcn+WcsOWQq+a3seaDheWuiOWAmeS5i+aEj++8m+WygeaciOWcqOa5luS4reOAjOayiea3gOOAje+8jOaMh+aXtuWFieenr+a3gOS4i+adpe+8jOOAjOayiea9nOOAjeWkmuaMh+S6uua9nOW/g+mSu+eglO+8jOS4u+ivreS4jeWQiOOAgiJ9LCB7InMiOiAi5rGC5pyo5LmL6ZW/6ICF77yM5b+FX19fX+WFtuagueacrO+8m+assua1geS5i+i/nOiAhe+8jOW/hV9fX1/lhbbms4nmupDvvJvmgJ3lm73kuYvlronogIXvvIzlv4VfX19f5YW25b635LmJ44CCIiwgIm8iOiBbIuenryDmtZog5Zu6IiwgIuWbuiDnp68g5rWaIiwgIuWbuiDmtZog56evIiwgIua1miDnp68g5Zu6Il0sICJhIjogMiwgInciOiAi5Ye66Ieq6a2P5b6B44CK6LCP5aSq5a6X5Y2B5oCd55aP44CL5Y6f5paH77ya5Zu65YW25qC55pys44CB5rWa5YW25rOJ5rqQ44CB56ev5YW25b635LmJ44CC44CM5rWa44CN5piv55aP6YCa44CB5Yqg5rex5rC05rqQ77yb5b635LmJ6Z2g56ev57Sv77yM55So44CM56ev44CN44CCIn1dfSwgeyJpZCI6ICJMMiIsICJtb2QiOiAi6KiA6K+t55CG6KejIiwgInRpdGxlIjogIueJh+autemYheivuyDCtyDkuLvml6jkuI7mhI/lm74iLCAibWlucyI6IDUwLCAicmVhbCI6IHRydWUsICJpbnRybyI6IFsi6L+Z57G76aKY57uZ5L2g5LiA5bCP5q616K+d77yI6YCa5bi45LiA5Lik55m+5a2X77yJ77yM6Zeu5L2g6L+Z5q616K+d5Li76KaB6K+05piO5LqG5LuA5LmI44CB5L2c6ICF55qE5oSP5Zu+5piv5LuA5LmI44CC5a6D6ICD55qE5piv5oqT6YeN54K555qE6IO95Yqb77ya5LiA5q616K+d6YeM5pyJ6IOM5pmv44CB5pyJ5L6L5a2Q44CB5pyJ5pWw5o2u77yM5L2G5L2c6ICF55yf5q2j5oOz6K+055qE5b6A5b6A5Y+q5pyJ5LiA5Y+l44CCIiwgIuWFiOWIhua4heS4pOS4qumXruazleOAguOAjOS4u+imgeivtOaYjiAvIOS4u+imgeingueCuSAvIOS4u+aXqOOAjemXrueahOaYr+aWh+auteacrOi6q+ivtOS6huS7gOS5iO+8jOetlOahiOW/hemhu+iDveWcqOWOn+aWh+mHjOaJvuWIsOS+neaNru+8m+OAjOaEj+WcqOivtOaYjiAvIOaEj+WbvuOAjemXrueahOaYr+S9nOiAheaDs+WAn+i/meauteivnei+vuWIsOS7gOS5iOebrueahO+8jOWPr+S7peWcqOS4u+aXqOWfuuehgOS4iuW+gOWJjeaOqOS4gOatpe+8jOavlOWmguaWh+auteWcqOiusuS4gOS4qumXrumimO+8jOaEj+WbvuW+gOW+gOaYr+WRvOWQgeino+WGs+i/meS4qumXrumimOOAgiIsICLmlofmrrXnmoTnu5PmnoTlsLHpgqPkuYjlh6Dnp43vvJrlhYjmj5Dlh7rpl67popjlho3liIbmnpDmiJbop6PlhrPvvJvlhYjnu5nnjrDosaHlho3kuIvnu5PorrrvvJvnlKjovazmipjmiorph43ngrnmlL7lnKjlkI7ljYrmrrXvvJvnlKjkvovlrZDorrror4HliY3pnaLnmoTop4LngrnjgILor7vnmoTml7blgJnpobrmiYvliKTmlq3lroPmmK/lk6rkuIDnp43jgIHph43ngrnokL3lnKjlk6rvvIzlv4Pph4zlsLHmnInmlbDkuobjgIIiLCAi6Zu25Z+656GA6K6w5L2P5LiA5Y+l6K+d77ya5L6L5a2Q44CB5pWw5o2u44CB6IOM5pmv6YO95piv6YWN6KeS77yM6KeC54K55Y+l5omN5piv5Li76KeS44CC6YCJ6aG55aaC5p6c5Y+q5aSN6L+w6YWN6KeS77yM5aSa5Y2K5LiN5piv562U5qGI44CCIl0sICJtZXRob2QiOiBbIuWFiOivu+aWh+auteWIhue7k+aehO+8mui+ueivu+i+ueeVmeaEj+i9rOaKmOivje+8iOS9huOAgeeEtuiAjOOAgeWNtO+8ieOAgeaAu+e7k+ivje+8iOWboOatpOOAgeWPr+ingeOAgeaAu+S5i++8ieOAgeWboOaenOivje+8iOWboOS4uuOAgeaJgOS7pe+8ie+8jOmHjeeCueWPpeWkmuWNiuiXj+WcqOWug+S7rOWQjumdouOAgiIsICLlnIjlh7rkuLvpopjor43vvJrmlbTmrrXlj43lpI3lh7rnjrDmiJbpppblsL7lkbzlupTnmoTpgqPkuKrmoLjlv4PmpoLlv7XlsLHmmK/kuLvpopjor43vvIzmr5TlpoLmlbTmrrXpg73lnKjorrLjgIzlvq7mm7TmlrDjgI3vvIznrZTmoYjpgInpobnph4zmsqHmnInov5nkuKror43lsLHopoHorabmg5XjgIIiLCAi5Yik5pat5paH5q6157G75Z6L77ya6K6y6YGT55CG55qE5om+6KeC54K55Y+l77yM6K6y6Zeu6aKY55qE55yL5L2c6ICF5oCB5bqm77yM5LuL57uN6K+05piO57G755qE55yL5a6D5Zu057uV5ZOq5Liq5a+56LGh5bGV5byA44CCIiwgIumAiemhuemAkOmhuei/h+etm++8muWPquiusuS+i+WtkOaIluafkOS4que7huiKgueahO+8jOaOkumZpO+8m+aKiuOAjOWPr+iDveOAjeivtOaIkOOAjOW/heeEtuOAjeOAgeaKiumDqOWIhuivtOaIkOWFqOmDqOeahO+8jOaOkumZpO+8m+WSjOaWh+auteaAgeW6puebuOWPjeeahO+8jOaOkumZpOOAgiIsICLmhI/lm77popjlpJrotbDljYrmraXvvJrkuLvml6jmmK/mj5Dlh7rpl67popjvvIzmhI/lm77pgInlkbzlkIHop6PlhrPvvJvkuLvml6jmmK/ku4vnu43lgZrms5XvvIzmhI/lm77pgInmjqjlub/lgZrms5XjgILkvYblj6rog73otbDljYrmraXvvIzljp/mloflrozlhajmsqHmj5DnmoTnu5Porrrlho3mraPnoa7kuZ/kuI3pgInjgIIiLCAi5Lik5Liq6YCJ6aG557qg57uT5pe277yM5q+U6LCB5pu05YWo6Z2i77ya6IO95ZCM5pe2572p5L2P5Li76aKY6K+N5ZKM5L2c6ICF6JC954K555qE6YKj5Liq77yM5omN5piv5pyA5L2z562U5qGI44CCIl0sICJleCI6IHsicyI6ICLkvovpopjvvJrov5HlubTmnaXvvIzkuI3lsJHln47luILlnKjogIHln47ljLrmlLnpgKDkuK3kv53nlZnkuobpqpHmpbzjgIHogIHlt7flkozluILpm4bvvIzlj6rlgZrkv67nvK7kuI7lip/og73mm7TmlrDjgILkuovlrp7or4HmmI7vvIzov5nkupvnlZnkvY/jgIzng5/ngavmsJTjgI3nmoTooZfljLrvvIzmuLjlrqLph4/lkozlsYXmsJHmu6HmhI/luqbpg73pq5jkuo7mjqjlgJLph43lu7rnmoTmlrDooZfljLrjgILov5nmrrXmloflrZfkuLvopoHor7TmmI7vvJoiLCAibyI6IFsi6ICB5Z+O5Yy65pS56YCg5bqU5o6o5YCS6YeN5bu6IiwgIuS/neeVmeeDn+eBq+awlOeahOaUuemAoOabtOWPl+iupOWPryIsICLmuLjlrqLmm7TllpzmrKLogIHooZfljLoiLCAi5Z+O5biC5pS56YCg6KaB5Lul5bGF5rCR5ruh5oSP5bqm5Li65ZSv5LiA5qCH5YeGIl0sICJhIjogMSwgInciOiAi5paH5q6155So5a+55q+U6K+05piO77ya5L+d55WZ54Of54Gr5rCU55qE6KGX5Yy65pWI5p6c5pu05aW977yM5Li75peo6JC95Zyo44CM5L+d55WZ54Of54Gr5rCU55qE5pS56YCg5pu05Y+X6K6k5Y+v44CN44CCQSDkuI7mlofmhI/nm7jlj43vvJtDIOWPquivtOa4uOWuouS4gOmdou+8m0Qg55qE44CM5ZSv5LiA5qCH5YeG44CN5Y6f5paH5rKh6K+077yM5byV55Sz6L+H5aS044CCIn0sICJleDIiOiB7InMiOiAi5L6L6aKY5LqM77ya5Z+O5biC5pu05paw5Lit77yM5LiO5YW25aSn5ouG5aSn5bu677yM5LiN5aaC5Zyo5L+d55WZ5Y6f5pyJ5qC85bGA55qE5Z+656GA5LiK5YGa5b6u5pu05paw77ya5L+u57yu6ICB5bu6562R44CB6KGl6b2Q5YWs5YWx6K6+5pa944CB5byV5YWl5paw5Lia5oCB44CC6L+Z5qC35pei55WZ5L2P5LqG5Z+O5biC6K6w5b+G77yM5Y+I5pS55ZaE5LqG5bGF5rCR55Sf5rS744CC6L+Z5q615paH5a2X5Li76KaB6K+05piO77yaIiwgIm8iOiBbIuWkp+aLhuWkp+W7uuaYr+WfjuW4guabtOaWsOeahOS4u+imgeaWueW8jyIsICLlvq7mm7TmlrDlhbzpob7ln47luILorrDlv4bkuI7lsYXmsJHnlJ/mtLsiLCAi5Z+O5biC5pu05paw5bCx5piv5L+u57yu6ICB5bu6562RIiwgIuaUueWWhOWxheawkeeUn+a0u+WPquiDvemdoOW8leWFpeaWsOS4muaAgSJdLCAiYSI6IDEsICJ3IjogIuesrOS4gOatpeaJvumHjeeCueWPpe+8muOAjOS4juWFtuWkp+aLhuWkp+W7uu+8jOS4jeWmguKApuKApuOAjeaYr+WvueavlOihqOaAge+8jOmHjeeCueWcqOOAjOS4jeWmguOAjeWQjumdoueahOW+ruabtOaWsOOAguesrOS6jOatpeWumuS4u+mimOivje+8muaVtOauteWbtOe7leOAjOW+ruabtOaWsOOAjeWxleW8gOOAguesrOS4ieatpemAkOmhueetm++8mkEg5LiO5paH5oSP55u45Y+N77ybQyDlj6rmipPkvY/lvq7mm7TmlrDnmoTkuIDkuKrliqjkvZzvvIzku6XlgY/mpoLlhajvvJtEIOeahOOAjOWPquiDveOAjeWOn+aWh+ayoeivtOOAguWPquaciSBCIOWQjOaXtue9qeS9j+S4u+mimOivjeWSjOiQveeCue+8iOeVmeS9j+iusOW/huOAgeaUueWWhOeUn+a0u++8ie+8jOmAiSBC44CCIn0sICJ0cmFwcyI6IFsi55yL5Yiw44CM5Li76KaB6K+05piOIC8g5Li76KaB6KeC54K544CN5YWI5ZyI5Li76aKY6K+N77yM5YaN6YCQ6aG55qC45a+56YCJ6aG56YeM5pyJ5rKh5pyJ6L+Z5Liq6K+N44CCIiwgIuaEj+WbvumimOmHjOacgOOAjOato+ehruW+l+epuuazm+OAjeeahOmAiemhueW+gOW+gOaYr+mZt+mYse+8jOimgemAieWSjOaWh+autemXrumimOacgOi0tOWQiOeahOmCo+S4gOS4quOAgiIsICLjgIzmraPnoa7nmoTlup/or53jgI3pmbfpmLHvvJrpgInpobnor7TlvpfmlL7kuYvlm5vmtbfogIznmoblh4bvvIjmr5TlpoLjgIzopoHph43op4bliJvmlrDjgI3vvInvvIzljbTmsqHmiaPkvY/mlofmrrXnmoTlhbfkvZPlr7nosaHvvIzlvoDlvoDkuI3mmK/mnIDkvbPnrZTmoYjjgIIiXSwgInN1bSI6ICLniYfmrrXpmIXor7vlhYjmipPnu5PmnoTlho3mipPkuLvpopjor43vvIzop4Lngrnlj6Xph43kuo7kvovlrZDlkozmlbDmja7jgILkuLvml6jpopjnmoTnrZTmoYjopoHmnInljp/mlofkvp3mja7vvIzmhI/lm77popjlj6rlnKjkuLvml6jkuIrlkIjnkIblvJXnlLPljYrmraXvvIzlvJXnlLPov4flpLTlkozlj6rmipPnu4boioLpg73mmK/plJnjgIIiLCAicXVpeiI6IFt7InMiOiAi5pyJ5Liq5pWZ5o6I5oqK5a2m55Sf5YiG5oiQ5Yeg57uE77yM5Y+R57uZ5q+P57uE5LiA5Lqb5ou85Zu+56KO54mH77yM5bm25LiU6K6h5pe277yM55yL55yL5ZOq5LiA57uE6IO95aSf5pyA5YWI5a6M5oiQ44CC5YW25a6e77yM5q+P54mH5ou85Zu+6IOM6Z2i6YO95oyJ6aG65bqP5qCH5rOo5LqG5pWw5a2X5Y+q6ZyA6KaB5oyJ54Wn6L+Z5Lqb5pWw5a2X55qE6aG65bqP5ou85o6l77yM5b6I5b+r5bCx6IO95ou85Ye65pW05Liq55S76Z2i77yM5LiN6L+H5b6I5bCR5pyJ5ZOq57uE5rOo5oSP5Yiw6L+Z5LiA54K577yM5pyJ55qE5ou85LqG5b6I6ZW/5pe26Ze05omN5Y+R546w6IOM6Z2i5pyJ5pWw5a2X5qCH6K6w77yM5pyJ55qE5Y6L5qC55bCx5rKh55yL5Yiw44CCIOi/meauteaW",
    "h+Wtl+aEj+WcqOivtOaYju+8miIsICJvIjogWyLnu4boh7TnmoTop4Llr5/mm7TmnInliKnkuo7miJDlip8iLCAi5rOo5oSP5q2j5Y+N5Lik6Z2i5omN6IO95YWo6Z2i5LqG6Kej5LqL54mpIiwgIuacuuS8muWPque7meacieWHhuWkh+eahOS6uiIsICLno6jliIDkuI3or6/noI3mn7Tlt6UiXSwgImEiOiAwLCAidyI6ICLmi7zlvpflv6vmhaLnmoTlt67liKvvvIzlnKjkuo7mnInmsqHmnInms6jmhI/liLDmi7zlm77og4zpnaLnmoTmlbDlrZfmoIforrDigJTigJTkuZ/lsLHmmK/op4Llr5/mmK/lkKbnu4boh7TjgIJCIOeahOOAjOato+WPjeS4pOmdouOAjeaYr+Wtl+mdouW8leeUs++8m0PjgIFEIOiusueahOmDveaYr+S6i+WFiOWHhuWkh++8jOaWh+auteayoeacieS9k+eOsOOAgu+8iOecn+mimOadpea6kO+8mjIwMTEg5bm0IDQyNCDogZTogIPvvIkifSwgeyJzIjogIue7huWwj+eahOeBq+WxseeBsOS4reWQq+acieS6jOawp+WMluehhe+8jOi/meenjeWMluWQiOeJqeeahOeGlOeCueaYrzExMDDmkYTmsI/luqbjgILogIznm67liY3lpKfpg6jliIbpo57mnLrnmoTmtqHova7lj5HliqjmnLrlt6XkvZzmuKnluqbkuLoxNDAw5pGE5rCP5bqm77yM5LiA5pem54Gr5bGx54Gw6KKr5ZC45YWl5byV5pOO55qE5YaF6YOo77yM5LqM5rCn5YyW56GF5rq25YyW5ZCO5bCx5Lya5ZC46ZmE5Zyo5rah6L2u5Y+254mH5ZKM5rah6L2u5a+85ZCR5Y+254mH5LiK77yM5a+86Ie054G+6Zq+5oCn5ZCO5p6c44CCMTk4MuW5tO+8jOS4pOaetumjnuacuuabvue7j+S7juWNsOW6puWwvOilv+S6muilv+eIquWTh+ecgeWKoOmahui0oeeBq+WxseWWt+WPkeeahOeBq+WxseeBsOS4reepv+i/h++8jOS4pOaetumjnuacuueahOWFq+S4quW8leaTjuWFqOmDqOWBnOi9rO+8jOWcqOS7jjExMDAw57Gz6auY56m65ruR57+U6IezNDAw57Gz6auY5bqm5ZCO5omN6YeN5paw5ZCv5Yqo5b6X5Lul57Sn5oCl6L+r6ZmN44CCIOi/meauteaWh+Wtl+S4u+imgeS7i+e7je+8miIsICJvIjogWyLngavlsbHngbDlr7npo57mnLrpo57ooYzmnInkuKXph43lvbHlk40iLCAi5LqM5rCn5YyW56GF5piv54Gr5bGx54Gw55qE5Li76KaB5oiQ5YiGIiwgIumZjea4qeiDveS9v+mjnuacuuacieaViOmBv+WFjeeBq+WxseeBsOeahOWNseWusyIsICLljoblj7LkuIrngavlsbHllrflj5Hmm77pmankupvlr7zoh7Tpo57ooYzkuovmlYUiXSwgImEiOiAwLCAidyI6ICLmlofmrrXlhYjorrLngavlsbHngbDooqvlkLjlhaXlvJXmk47kvJrpgKDmiJDngb7pmr7mgKflkI7mnpzvvIzlho3kuL4gMTk4MiDlubTkuKTmnrbpo57mnLrpmankupvlnaDmr4HnmoTkvovlrZDvvIzpg73mmK/lnKjku4vnu43ngavlsbHngbDlr7npo57ooYzlronlhajnmoTkuKXph43lvbHlk43jgIJCIOWPquaKk+S9j+aIkOWIhue7huiKgu+8m0Mg5paH5q615pyq5o+Q77ybRCDlj6rmmK/kvovlrZDmnKzouqvvvIzkuI3og73mpoLmi6zkuLvml6jjgILvvIjnnJ/popjmnaXmupDvvJoyMDExIOW5tCA0MjQg6IGU6ICD77yJIn0sIHsicyI6ICLku47nvornmq7nurjjgIHnq7nnroDliLDnurjlvKDjgIHmtLvlrZfljbDliLfmnK/nmoTlj5HmmI7vvIzku47ojqvlsJTmlq/nlLXnoIHjgIHkuozov5vliLbku6PnoIHliLDlvbHlg4/nmoTmlbDlrZfljJbvvIzmlofljJbkuqflk4HnmoTovb3kvZPvvIzotormnaXotorovbvnm4jvvIznsr7npZ7kuqflk4HnmoTkvKDmkq3kuZ/otormnaXotorov4XmjbfjgILnibnliKvmmK/kupLogZTnvZHnmoTlj5HmmI7lkozlupTnlKjmraPlpb3miZPnoLTkuobmlofljJbnmoTlhoXlrrnkvKDmkq3nmoTml7bnqbrnlYzpmZDvvIzorqnmloflrZfjgIHop4bpopHjgIHpn7PkuZDkuZ/lj6/ku6XlnKjnnqzpl7TkvKDliLDlnLDnkIPkuIrnmoTku7vkvZXkuIDkuKrop5LokL3jgILlkIzml7bvvIzlgJ/liqnnp5HmioDliJvmlrDnmoTnp43np43mlrDlt6XlhbfvvIzkurrku6zlj6/ku6Xku6Xmm7Tlv6vmjbfnmoTpgJ/luqbvvIzliLbkvZznsr7lvannurflkYjnmoTliqjmvKvmuLjmiI/jgIHmlbDlrZflvbHop4bjgIHmiYvmnLrmiqXnurjjgIHnvZHnu5zlh7rniYjjgIHmnInlo7Dor7vniannrYnnrYnvvIzlubbnlLHmraTliJvpgKDlh7rkuIDkuKrkuKrlhajmlrDnmoTmlofljJbkuqfkuJrjgIIg6L+Z5q615paH5a2X5Li76KaB6K+05piO5LqG77yaIiwgIm8iOiBbIuaWh+WMlueahOi/m+atpeWMheWQq+enkeaKgOeahOWPkeWxleWSjOWIm+aWsCIsICLnp5HmioDliJvmlrDkvb/mlofljJbliJvmlrDnmoTmvZzlipvlj5jlvpfml6DnqbciLCAi56eR5oqA5Yib5paw5aSn5aSn5o6o6L+b5LqG5paH5YyW5Yib5paw55qE6L+b56iLIiwgIuenkeaKgOWIm+aWsOS4uuaWh+WMluWIm+aWsOaPkOS+m+S6huW3peWFt+WSjOi9veS9kyJdLCAiYSI6IDMsICJ3IjogIuaWh+auteS7juS4pOaWuemdouWxleW8gO+8mui9veS9k+i2iuadpei2iui9u+ebiO+8jOS8oOaSrei2iuadpei2iui/heaNt++8m+WAn+WKqeaWsOW3peWFt+WPiOWIm+mAoOWHuuWFqOaWsOeahOaWh+WMluS6p+S4muOAguS4u+aXqOato+aYr+enkeaKgOWIm+aWsOS4uuaWh+WMluWIm+aWsOaPkOS+m+S6huW3peWFt+WSjOi9veS9k+OAgkMg6K+055qE5piv5pyJ5LqG5bel5YW35LmL5ZCO55qE5pWI5p6c77yM5LiN5piv5paH5q6155qE552A55y854K577ybQeOAgUIg5rKh5pyJ5oqT5L2P6L+Z5bGC5a+55bqU44CC77yI55yf6aKY5p2l5rqQ77yaMjAxMSDlubQgNDI0IOiBlOiAg++8iSJ9LCB7InMiOiAi5pep5ZyoMTk5MOW5tOesrOS4gOi+hueUteWKqOaxvei9puWwseW3sue7j+S4iui3r+OAguWwveeuoei/keS6m+W5tOS4gOS6m+efpeWQjeaxvei9puWOguWVhuWFiOWQjuaOqOWHuuS6huWQhOiHqueahOe6r+eUteWKqOamguW/tei9pu+8jOS9hui/meW5tuacquaLiei/keeUteWKqOaxvei9puS4jueOsOWunueUn+a0u+S5i+mXtOeahOi3neemu+OAgueptuWFtuWOn+WboO+8jOeUteWKqOaxvei9pueahOeglOWPkeW5tumdnuWPquaYr+WwhuS8oOe7n+WPkeWKqOacuuabtOaNouS4uueUteWKqOacuui/meiIrOeugOWNle+8jOiAjOaYr+S4gOS4quW6nuWkp+eahOeglOeptuivvumimO+8jOS7hei9pueUqOeUteaxoOWwseWtmOWcqOeUteaxoOWuuemHj+OAgeWtmOWCqOiDveWKm+OAgeeos+WumuaAp+etieivuOWkmumXrumimOOAguatpOWklu+8jOeUqOeUteWKqOacuuS7o+abv+S8oOe7n+WPkeWKqOacuuWQju+8jOi9pui6q+iuvuiuoeOAgeS8oOe7n+ezu+e7n+OAgeeUteWZqOezu+e7n+mDveS8muWPkeeUn+mioOimhuaAp+eahOWPmOWMluOAguino+WGs+i/meS4gOezu+WIl+mXrumimO+8jOmcgOimgeaxvei9puWOguWutuWFt+Wkh+mbhOWOmueahOeglOWPkeiDveWKm+OAgiDov5nmrrXmloflrZfmhI/lnKjor7TmmI7vvJoiLCAibyI6IFsi55S15Yqo5rG96L2m56CU5Y+R55qE55O26aKI5piv6JOE55S15rGg55qE6Zeu6aKYIiwgIueUteWKqOaxvei9puW5v+azm+W6lOeUqOS6juWunumZheeUn+a0u+WwmumcgOaXtuaXpSIsICLnlLXliqjmsb3ovablt7LmiJDkuLrmsb3ovablt6XkuJrnoJTnqbblj5HlsZXnmoTmlrDmlrnlkJEiLCAi55S15Yqo5rG96L2m55qE56CU5Y+R6L+b56iL5Y+W5Yaz5LqO5Y6C5a6255qE56CU5Y+R5a6e5YqbIl0sICJhIjogMSwgInciOiAi6aaW5Y+l5YWI56uL6KeC54K577ya55S15Yqo5rG96L2m5Ye6546w6Jm95pep77yM5Y205LiA55u05rKh6LWw6L+b546w5a6e55Sf5rS777yb5ZCO6Z2i5YiX5Li+55S15rGg44CB6L2m6Lqr44CB57O757uf562J5LiA6L+e5Liy6Zq+6aKY77yM6YO95piv5Zyo6Kej6YeK5Li65LuA5LmI44CM5bCa6ZyA5pe25pel44CN44CCQSDmiornlLXmsaDor7TmiJDllK/kuIDnk7bpoojvvIzku6XlgY/mpoLlhajvvJtEIOWPquaYr+acq+WPpeeahOWxgOmDqOS/oeaBr+OAgu+8iOecn+mimOadpea6kO+8mjIwMTEg5bm0IDQyNCDogZTogIPvvIkifSwgeyJzIjogIuWOhuWPsuivgeaYjuavj+S4gOi9rue7j+a1juWNseacuumDveS8tOmaj+edgOS4gOWcuua3seWIu+eahOaKgOacr+mdqeWRve+8jOeEtuWQjumAkOa4kOi1sOWHuuS9juiwt++8jOW5tuW8gOWni+WkjeiLj+OAguS4jeW+l+S4jeaJv+iupO+8jOmHkeiejeWNseacuuiuqeKAnOS4reWbveWItumAoOKAnemBremBh+epuuWJjeWNseacuu+8jOi/memAoOaIkOeahOebtOaOpee7k+aenOaYr+WQhOWcsOWMuumDveWcqOaKk+S6p+S4muWNh+e6p+OAguS9huWQjOaXtuaWsOeahOmXrumimOWHuueOsOS6hu+8jOWcqOKAnOaKk+Wkp+aUvuWwj+KAneeahOaDr+aAp+aAnee7tOS4i++8jOS4jeWwkeS6uuiupOS4uuS6p+S4muWNh+e6p+aYr+Wkp+S8geS4mueahOS6i++8jOS4juS4reWwj+S8geS4muayoeacieWkmuWkp+W5suezu+OAguaYvueEtui/meaYr+S4gOenjeivr+ivu+OAguS6p+S4muWNh+e6p+eahOaguOW/g+WKqOWKm+aYr+enkeaKgOWIm+aWsO+8jOiAjOS4reWwj+S8geS4muaYr+enkeaKgOWIm+aWsOacgOS4uua0u+i3g+eahOWKm+mHj+OAgiDov5nmrrXmloflrZfkuLvopoHor7TmmI7kuobvvJoiLCAibyI6IFsi5Lqn5Lia5Y2H57qn6L+H56iL5Lit77yM5Lit5Zu95LyB5Lia6Z2i5Li055qE5paw6Zeu6aKYIiwgIuS6p+S4muWNh+e6p+i/h+eoi+S4re+8jOemu+S4jeW8gOS4reWwj+S8geS4mueahOWPguS4jiIsICLmioDmnK/lj5jpnanmmK/kvIHkuJrluqbov4fph5Hono3ljbHmnLrnmoTmnIDlpb3miYvmrrUiLCAi5Lqn5Lia5Y2H57qn5piv5L2/4oCc5Lit5Zu95Yi26YCg4oCd5rih6L+H6YeR6J6N5Y2x5py655qE5YWz6ZSuIl0sICJhIjogMSwgInciOiAi6L2s5oqY6K+N44CM5L2G44CN5LmL5ZCO5piv6YeN54K577ya5pyJ5Lq66K+v5Lul5Li65Lqn5Lia5Y2H57qn5LiO5Lit5bCP5LyB5Lia5peg5YWz77yM5pyr5Y+l57qg5q2j4oCU4oCU5Lit5bCP5LyB5Lia5piv56eR5oqA5Yib5paw5pyA5rS76LeD55qE5Yqb6YeP77yM5Lqn5Lia5Y2H57qn56a75LiN5byA5Lit5bCP5LyB5Lia5Y+C5LiO44CCQSDmsqHngrnlh7rkuK3lsI/kvIHkuJrvvJtD44CBRCDov5jlgZznlZnlnKjlpoLkvZXmuKHov4fljbHmnLrkuIrjgILvvIjnnJ/popjmnaXmupDvvJoyMDExIOW5tCA0MjQg6IGU6ICD77yJIn1dfSwgeyJpZCI6ICJMMyIsICJtb2QiOiAi6KiA6K+t55CG6KejIiwgInRpdGxlIjogIuivreWPpeaOkuW6j+S4juihlOaOpSIsICJtaW5zIjogNDUsICJyZWFsIjogdHJ1ZSwgImludHJvIjogWyLor63lj6XmjpLluo/popjnu5nkvaDkupTliLDlha3kuKrmiZPkubHnmoTlj6XlrZDvvIzorqnkvaDmjpLlh7rpgJrpobrnmoTpobrluo/vvJvor63lj6XooZTmjqXpopjmmK/kuIDmrrXor53nmoTlvIDlpLTjgIHkuK3pl7TmiJbnu5PlsL7mjJbkuobkuKrnqbrvvIzpgInmnIDlkIjpgILnmoTlj6XlrZDloavov5vljrvjgILkuKTnsbvpopjogIPnmoTmmK/lkIzkuIDku7bkuovvvJrlj6XlrZDlkozlj6XlrZDkuYvpl7TpnaDku4DkuYjov57mjqXjgIIiLCAi5Y+l5a2Q5LmL6Ze055qE6L+e5o6l5Lu25pyJ5Zub56eN77ya5Luj6K+N77yI6L+Z44CB5a6D44CB5LuW5Lus44CB6L+Z56eN77yM5b+F6aG76IO95om+5Yiw5oyH5Luj5a+56LGh77yJ44CB5YWz6IGU6K+N77yI5Zug5Li65ZKM5omA5Lul44CB6Jm954S25ZKM5L2G5piv6KaB5oiQ5a+55Ye6546w77yJ44CB6K+d6aKY77yI6K6y5ZCM5LiA5Lu25LqL55qE5Y+l5a2Q5oyo5Zyo5LiA6LW377yJ44CB6aG65bqP77yI5pe26Ze05YWI5ZCO44CB56m66Ze05pa55L2N44CB55Sx5oC75Yiw5YiG5oiW55Sx5YiG5Yiw5oC777yJ44CCIiwgIumbtuWfuuehgOacgOWuueaYk+eKr+eahOmUmeaYr+WHreivreaEn+S4gOWPpeS4gOWPpeehrOaLvO+8jOaLvOWIsOacgOWQjuWbm+S4qumAiemhuemDveinieW+l+mAmumhuuOAguato+ehruWBmuazleaYr+WFiOeUqOi/nuaOpeS7tuaKiuiDveehruWumueahOWwj+e7hOWQiOaNhuatu++8jOWGjeaLv+mAiemhueWOu+Wll++8jOWkmuaVsOmimOaOkuS4pOatpeWwseWPquWJqeS4gOS4qumAiemhueOAgiIsICLooZTmjqXpopjlhYjnnIvm",
    "qKrnur/nmoTkvY3nva7vvJrmqKrnur/lnKjmrrXpppbvvIzlpJrljYropoHmgLvpooblhajmrrXvvJvlnKjkuK3pl7TvvIzopoHmib/kuIrlkK/kuIvvvJvlnKjmrrXlsL7vvIzlpJrljYrmmK/mgLvnu5PmiJbnu5PorrrjgIIiXSwgIm1ldGhvZCI6IFsi5YWI5a6a6aaW5Y+l77ya5LuL57uN6IOM5pmv44CB5byV5Ye66K+d6aKY44CB5LiL5a6a5LmJ55qE5Y+l5a2Q6YCC5ZCI5byA5aS077yb5Lul5Luj6K+N44CB5YWz6IGU6K+N5ZCO5Y2K5oiq77yI5L2G5piv44CB5Zug5q2k44CB5LqO5piv77yJ5byA5aS055qE5Y+l5a2Q5LiN6IO95b2T6aaW5Y+l77yM5YWI55So6L+Z5LiA54K55o6S5o6J5LiA5om56YCJ6aG544CCIiwgIuaJvuaNhue7kee7hOWQiO+8mueci+WIsOS7o+ivjeWwseW+gOWJjeaJvuWug+aMh+S7o+iwge+8jOS4pOWPpeW/hemhu+ebuOmCu++8m+eci+WIsOOAjOi/meenjeOAgei/meS4gOOAjeabtOimgei0tOe0p+WJjeWPpeOAguaKiuehruWumueahOebuOmCu+e7hOWQiOW9k+aIkOS4gOS4quaVtOS9k+OAgiIsICLnnIvor53popjotbDlkJHvvJrlkIzkuIDor53popjnmoTlj6XlrZDogZrlnKjkuIDotbfvvIzor53popjovazmjaLlpITlvoDlvoDmnInov4fmuKHor43vvJvlj5nkuovmjInml7bpl7TlhYjlkI7vvIzmj4/lhpnmjInnqbrpl7TmlrnkvY3vvIzorq7orrrmjInmj5Dlh7rpl67popjjgIHliIbmnpDpl67popjjgIHop6PlhrPpl67popjnmoTpobrluo/jgIIiLCAi55So6YCJ6aG56aqM6K+B77ya5oqK5o2G57uR57uE5ZCI5Luj5YWl5Zub5Liq6YCJ6aG577yM6IO95a6557qz5YWo6YOo57uE5ZCI55qE6YCa5bi45Y+q5Ymp5LiA5Liq77yb5pyA5ZCO6YCa6K+75LiA6YGN5YWo5bqP77yM5qOA5p+l5oyH5Luj5ZKM6YC76L6R5piv5ZCm6YO96aG644CCIiwgIuihlOaOpemimOS4ieatpei1sO+8muWFiOWIpOaWreaoque6v+S9jee9rueahOWKn+iDve+8jOWGjeeci+aoque6v+WJjeWQjuWQhOiusuS7gOS5iO+8jOacgOWQjumAieiDveaKiuS4pOi+ueaOpeS4iueahOWPpeWtkO+8jOWhq+WFpeWQjumAmuivu+ehruiupOOAgiJdLCAiZXgiOiB7InMiOiAi5L6L6aKY77ya5bCG5LiL5YiX5Y+l5a2Q6YeN5paw5o6S5bqP77ya4pGg56eN5a2Q6ZqP5LmL5pWj5biD5Yiw5Zub6Z2i5YWr5pa5IOKRoeaIkOeGn+eahOiSsuWFrOiLseaSkei1t+S4gOaKiuaKiuWwj+S8niDikaLpo47kuIDlkLnvvIznu5Lmr5vluKbnnYDnp43lrZDpo5jlkJHnqbrkuK0g4pGj5Zyo5paw55qE5Zyf5Zyw5LiK55Sf5qC55Y+R6Iq9IiwgIm8iOiBbIuKRoeKRouKRoOKRoyIsICLikaLikaHikaDikaMiLCAi4pGh4pGg4pGi4pGjIiwgIuKRoOKRoeKRouKRoyJdLCAiYSI6IDAsICJ3IjogIuWFiOacieaIkOeGn+eahOiSsuWFrOiLse+8iOKRoe+8ie+8jOmjjuWQuemjmOi1t++8iOKRou+8ie+8jOenjeWtkOaVo+W4g++8iOKRoO+8ie+8jOacgOWQjueUn+agueWPkeiKve+8iOKRo++8ie+8jOaMieS6i+S7tuWPkeeUn+eahOWFiOWQjuaOkuWIl+WNs+WPr+OAgiJ9LCAiZXgyIjogeyJzIjogIuS+i+mimOS6jO+8muWwhuS4i+WIl+WPpeWtkOmHjeaWsOaOkuW6j++8muKRoOWug+mdoOeahOS4jeaYr+ibruWKm++8jOiAjOaYr+mVv+S5heeahOWdmuaMgSDikaHkuIDmu7TmsLTokL3lnKjnn7PlpLTkuIrvvIznnIvkvLzmn5TlvLHml6Dlipsg4pGi5pel5aSN5LiA5pel77yM5bm05aSN5LiA5bm077yM5rC05ru05LuO5LiN5YGc5q2HIOKRo+S5heiAjOS5heS5i++8jOWdmuehrOeahOefs+WktOern+iiq+a7tOepvyIsICJvIjogWyLikaHikaLikaPikaAiLCAi4pGi4pGh4pGj4pGgIiwgIuKRoeKRo+KRouKRoCIsICLikaDikaHikaLikaMiXSwgImEiOiAwLCAidyI6ICLnrKzkuIDmraXlrprpppblj6XvvJrikaDku6Xku6Por43jgIzlroPjgI3lvIDlpLTvvIzliY3pnaLlv4XpobvlhYjlh7rnjrDlroPmjIfku6PnmoTlr7nosaHvvIzkuI3og73lgZrpppblj6XvvIzmjpLpmaQgRO+8m+KRouaYr+aXtumXtOefreivre+8jOe8uuWwkeS4u+ivreS6pOS7o++8jOS5n+S4jemAguWQiOW8gOevh++8jOaOkumZpCBC44CC56ys5LqM5q2l5om+5o2G57uR77ya4pGh5byV5Ye65rC05ru077yM4pGi57Sn5om/4pGh6K6y5rC05ru05LiN5YGc5q2H77yM4pGj5piv5Z2a5oyB55qE57uT5p6c77yM4pGh4pGi4pGj5p6E5oiQ5a6M5pW06ZO+5p2h44CC56ys5LiJ5q2l5a6a5bC+5Y+l77ya4pGg5piv5a+55YWo5q6155qE5oC757uT77yM44CM5a6D44CN5q2j5aW95Zue5oyH5rC05ru077yM5pS+5Zyo5pyA5ZCO44CC6aG65bqP5Li64pGh4pGi4pGj4pGg77yM6YCJIEHjgIIifSwgInRyYXBzIjogWyLpgInpobnkuYvpl7TlhYjmr5TovoPpppblj6XvvIzog73mjpLmjonkuIDljYrvvJvlho3mr5TovoPlt67lvILmnIDlpKfnmoTnm7jpgrvnu4TlkIjvvIzliKvpgJDlj6Xnoazmi7zjgIIiLCAi5Ye6546w44CM6L+Z56eN44CB6L+Z5LiA44CB5a6D5Lus44CN5YWI5b6A5YmN5om+5a6D5oyH5Luj6LCB77yM5oyH5Luj5a+56LGh5b+F6aG757Sn6LS05Zyo5a6D5YmN6Z2i44CCIiwgIummluWPpemZt+mYse+8muS7peOAjOS5n+OAgeWPiOOAgei/mOOAjeW8gOWktOeahOWPpeWtkOWJjemdouW/heacieWQjOexu+WGheWuue+8jOS4jeiDveWBmummluWPpe+8m+S7peaXtuS7o+iDjOaZr+OAgeW5tOS7veW8gOWktOeahOWPpeWtkOW+gOW+gOaYr+mmluWPpeWAmemAieOAgiJdLCAic3VtIjogIuaOkuW6j+ihlOaOpeS4jeaLvOivreaEn+aLvOi/nuaOpeS7tu+8muWFiOWumummluWPpe+8jOWGjeaNhue7keS7o+ivjeWSjOWFs+iBlOivje+8jOacgOWQjuaLv+e7hOWQiOWll+mAiemhueOAgemAmuivu+mqjOivgeOAguihlOaOpemimOWFiOeci+aoque6v+S9jee9ruWumuWKn+iDve+8jOWGjemAieiDveaOpemAmuS4iuS4i+eahOWPpeWtkOOAgiIsICJxdWl6IjogW3sicyI6ICLikaDml6Dorrrku47kuovku4DkuYjogYzkuJrvvIzlpITkuo7ku4DkuYjlspfkvY0g4pGh5oCd57u06IO95Yqb5Zyo5Lq655qE5oiQ5Yqf6L+H56iL5Lit6LW3552A5Li+6Laz6L276YeN55qE5L2c55SoIOKRouiRl+WQjeenkeWtpuWutumcjemHkeivtOi/h++8muacieS4gOS4quiBquaYjueahOWkp+iEke+8jOS9oOS8muavlOWIq+S6uuabtOaOpei/keaIkOWKnyDikaPmsqHmnInmgJ3nu7TmtLvliqjnmoTlj4LkuI7vvIzkurrnsbvnmoTku7vkvZXlj5HmmI7liJvpgKDpg73mmK/moLnmnKzkuI3lj6/og73lrozmiJDnmoQg4pGk6YO95piv5b+r6YCf6LWw5ZCR5oiQ5Yqf55qE5pyJ5Yip6LWE5pysIOKRpeaLpeaciei+g+mrmOeahOaZuuWVhuOAgea0u+i3g+eahOaAnee7tCDkuIrov7Dlj6XlrZDmjInor63luo/mjpLliJfnu4TlkIjvvIzmnIDov57otK/nmoTkuIDpobnmmK/vvJoiLCAibyI6IFsi4pGh4pGg4pGl4pGk4pGj4pGiIiwgIuKRoeKRpeKRoOKRpOKRouKRoyIsICLikaLikaHikaPikaDikaXikaQiLCAi4pGi4pGj4pGl4pGg4pGk4pGhIl0sICJhIjogMiwgInciOiAi4pGi5byV55So6ZyN6YeR55qE6K+d77yM6YCC5ZCI5YGa6aaW5Y+l77yb4pGh4pGj6YO957Sn5omj44CM5oCd57u044CN6K+d6aKY77yM5bqU5b2T55u46YK777yb4pGg4pGl4pGk5p6E5oiQ5a6M5pW06ZO+5p2h77ya5peg6K665LuA5LmI6IGM5Lia5bKX5L2N77yM5oul5pyJ6L6D6auY55qE5pm65ZWG44CB5rS76LeD55qE5oCd57u077yM6YO95piv5b+r6YCf6LWw5ZCR5oiQ5Yqf55qE5pyJ5Yip6LWE5pys44CC6aG65bqP4pGi4pGh4pGj4pGg4pGl4pGk5pyA6L+e6LSv44CC77yI55yf6aKY5p2l5rqQ77yaMjAxMSDlubQgNDI0IOiBlOiAg++8iSJ9LCB7InMiOiAi4pGg5q+P5bm05riF5piO6IqC5pyf6Ze077yM5paw6Iy25Yid5Ye677yM5pyA6YCC5ZCI5Y+C5paXIOKRoeaWl+iMtu+8jOWNs+avlOi1m+iMtueahOS8mOWKo++8jOWPiOWQjeaWl+iMl+OAgeiMl+aImO+8jOWni+S6juWUkO+8jOebm+S6juWui++8jOaYr+WPpOS7o+aciemSseaciemXsuS6uueahOmbheeOqSDikaLmlpfojLbnmoTlnLrmiYDvvIzlpJrpgInlnKjmnInop4TmqKHnmoTojLblj7blupfvvIzliY3lkI7kuozov5vvvIzliY3mnJ/mianlpKfkuLrlupfpnaLvvIzlkI7lpKnni63lsI/vvIzlhbzmnInljqjmiL/kvr/kuo7nha7ojLYg4pGj5Zyo5Y+k5Luj77yM5paX6Iy25Y+v6LCT6aOO6Z2h5LiA5pe277yM5aaC5ZCM6KW/54+t54mZ5paX54mb5LiA6Iis5oO55Lq655y354ix77yM5L2G5LiN5ZCM55qE5piv77yM5paX6Iy26KaB5paH6ZuF55qE5aSa77yM5YW25paH5YyW5YaF5ra15Lmf5Y2B6Laz5Liw5a+MIOKRpOacieS6m+S6uuWutu+8jOacieavlOi+g+mbhea0geeahOWGheWupOaIluiKseacqOaJtueWj+eahOW6remZou+8jOaIluS4tOawtO+8jOaIlua4heW5ve+8jOmDveaYr+aWl+iMtueahOWlveWcuuaJgCDikaXlrovku6PmmK/kuIDkuKrmnoHorrLnqbbojLbpgZPnmoTml7bku6PvvIzlrovlvr3lrpfjgIHotbXkvbbmkrDjgIrlpKfop4LojLborrrjgIvvvIzolKHopYTmkrDjgIrojLblvZXjgIvvvIzpu4TlhJLmkrDjgIrlk4HojLbopoHlvZXjgIvvvIzlj6/op4Hlrovku6PmlpfojLbkuYvpo47mnoHnm5sg5LiK6L+w5Y+l5a2Q5oyJ6K+t5bqP5o6S5YiX57uE5ZCI77yM5pyA6L+e6LSv55qE5LiA6aG55piv77yaIiwgIm8iOiBbIuKRpeKRouKRpOKRoeKRoOKRoyIsICLikaPikaHikaXikaDikaLikaQiLCAi4pGh4pGg4pGi4pGk4pGj4pGlIiwgIuKRoOKRoeKRpeKRouKRpOKRoyJdLCAiYSI6IDEsICJ3IjogIuKRo+WFiOaAu+ivtOaWl+iMtuWcqOWPpOS7o+mjjumdoeS4gOaXtu+8jOW8leWHuuivnemimO+8m+KRoee0p+aOpeedgOino+mHiuaWl+iMtuaYr+S7gOS5iO+8m+KRpeiusuWui+S7o+aWl+iMtuS5i+ebm++8m+KRoOa4heaYjuaXtuiKguacgOmAguWQiOaWl+iMtu+8m+KRouKRpOiusuaWl+iMtueahOWcuuaJgOOAguWFiOaAu+ivtOOAgeWGjemHiuS5ieOAgeWQjuWxleW8gO+8jOaYr+ivtOaYjuaWh+eahOW4uOinhOmhuuW6j+OAgu+8iOecn+mimOadpea6kO+8mjIwMTEg5bm0IDQyNCDogZTogIPvvIkifSwgeyJzIjogIuKRoOS4iua1t+a1t+e6s+eZvuW3neOAgeWFvOWuueW5tuiThOeahOeJueW+geS5n+W8gOWni+WInemcsuerr+WAqiDikaHljoblj7LkuIrnmoTkuIrmtbfvvIzlpITkuo7kvKDnu5/msZ/ljZfmlofljJbnmoTovrnnvJjlnLDkvY0g4pGi5p2l6Ieq5ZCE5Zyw55qE5ZWG5biu77yM5aaC5rWZ5rGf55qE5a6B5rOi5biu44CB57uN5YW05biu77yM5rmW5Y2X55qE5rSe5bqt5ZWG5biu77yM5bm/5Lic5r2u5bee5biu77yM56aP5bu65rOJ5ryz5biu562J5rS76LeD5Zyo5LiK5rW3IOKRo+S7jue7j+a1juWcsOeQhuinkuW6puiAjOiogO+8jOS4iua1t+i3neemu+e0oOensOKAnOmxvOexs+S5i+S5oeKAneeahOiLj+adreWwmuacieebuOW9k+i3neemu++8jOWcqOS7peWGnOiAleaWh+aYjuS4uuS4u+S9k+eahOS8oOe7n+ekvuS8muS4reiHqueEtuS4jeWNoOeqgeWHuuS9jee9riDikaTlnKjov5nmoLfnmoTljoblj7LmnaHku7bkuIvvvIzkvZzkuLrmlL/msrvjgIHnu4/mtY7jgIHmlofljJbkuInph43ovrnpmbLnmoTkuIrmtbfvvIzlsJrml6Dms5XlnKjku6Xoi4/mna3kuLrku6PooajnmoTmsZ/ljZfkuLvmtYHmlofljJbmlrnpnaLmnInku4DkuYjlu7rmoJEg4pGl6Jm954S25Zyo5paH5YyW5LiK5aSE5LqO6L6557yY5Zyw5L2N77yM5L2G55Sx5LqO5LyY6LaK55qE5Zyw55CG5p2h5Lu277yM5LiK5rW35Zyo5piO5riF5pe25pyf5bey57uP5oiQ5Li65rGf5Y2X6YeN6KaB55qE5ZWG5Lia5biC6ZWH5LmL5LiAIOWwhuS7peS4ijbkuKrlj6XlrZDph43mlrDmjpLliJfvvIzor63luo/mraPnoa7nmoTmmK/vvJoiLCAibyI6IFsi4pGj4pGh4pGk4pGl4pGg4pGiIiwgIuKRoOKRpOKRo+KRouKRoeKRpSIsICLikaXikaLikaHikaPikaTikaAiLCAi4pGh4pGj4pGk4pGl4pGi4pGgIl0sICJhIjogMywgInciOiAi4pGh44CM5Y6G5Y+y5LiK55qE5LiK5rW35aSE5LqO6L6557yY5Zyw5L2N44CN5piv5oC76LW377yb4pGj5LuO57uP5rWO5Zyw",
    "55CG5LiK6Kej6YeK5Li65L2V6L6557yY77yb4pGk5om/5o6l6L+Z56eN5Y6G5Y+y5p2h5Lu277yb4pGl55So44CM6Jm954S244CN6L2s5oqY77yM6K6y5LiK5rW35bey5oiQ6YeN6KaB5ZWG5Lia5biC6ZWH77yb4pGi5ZCE6Lev5ZWG5biu5rS76LeD5piv5ZWG5Lia57mB6I2j55qE5L6L6K+B77yb4pGg5rW357qz55m+5bed55qE54m55b6B5Yid6Zyy56uv5YCq5pS25bC+44CC4pGg5Lit5pyJ44CM5Lmf44CN77yM5LiN6IO95YGa6aaW5Y+l44CC77yI55yf6aKY5p2l5rqQ77yaMjAxMyDlubQgNDEzIOiBlOiAg++8iSJ9LCB7InMiOiAi4pGg56ys5LiA5pys6Ziy5rC05bmz6KOF5Lmm6L+Y5bCG5oul5pyJ5by65aSn55qE6Ziy5Lyq5Yqf6IO9IOKRoea+s+Wkp+WIqeS6mueahOmTtuihjOeOsOWcqOW3sue7j+S9v+eUqOivpemhueaKgOacr+adpeW7tumVv+e6uOW4geeahOS9v+eUqOWvv+WRve+8jOWQjOaXtuWHj+WwkeS8qumAoOeahOmjjumZqSDikaLoi7Hlm73lh7rniYjllYbku4rml6XpgI/pnLLvvIzkuJbnlYzkuIrnrKzkuIDmnKzpmLLmsLTlubPoo4XkuabmnInmnJvmmI7lubTlpI/lpKnkuIrmnrbplIDllK4g4pGj5Lmm55qE5aSW6Z2i6L+Y5pyJ5LiA5bGC6Ziy5pKV5q+B55qE5Z2a6Z+n55qE6IGa5ZCI54mp5raC5bGC77yM5pW05pys5Lmm55qE5p625LiK5a+/5ZG95Y+v5Lul55Sx5q2k5aKe5Yqg5Lik5YCNIOKRpOaNruS6huino++8jOmYsuawtOW5s+ijheS5puWwhumHh+eUqOWFiOi/m+eahOmYsuawtOaKgOacr++8jOWklumdouWMheijuemAj+aYjueahOicoeWwge+8jOi/meagt+WNs+S+v+S5pua9rua5v+S6hu+8jOWtl+i/ueS5n+S4jeS8muaooeeziu+8jOS5pumhteS5n+S4jeS8muaNn+avgSDikaXov5nlsIbmmK/mraTmioDmnK/pppbmrKHlupTnlKjkuo7mma7pgJrlubPoo4XkuabvvIznm67liY3lj6rmnInkuJPkuJrnmoTmvZzmsLTnlKjkuablj6/ku6XlgZrliLDlrozlhajpmLLmsLQg5bCG5Lul5LiKNuS4quWPpeWtkOmHjeaWsOaOkuW6j++8jOivreW6j+ato+ehrueahOaYr++8miIsICJvIjogWyLikaLikaTikaPikaXikaDikaEiLCAi4pGi4pGg4pGh4pGk4pGj4pGlIiwgIuKRpOKRoOKRoeKRo+KRpeKRoiIsICLikaTikaPikaXikaHikaDikaIiXSwgImEiOiAwLCAidyI6ICLikaLmmK/mlrDpl7vnlLHlpLTvvIjlh7rniYjllYbpgI/pnLLmlrDkuabmnInmnJvkuIrmnrbvvInvvIzlgZrpppblj6XvvJvikaTku4vnu43pmLLmsLTljp/nkIbvvJvikaPlho3orrLpmLLmkpXmtoLlsYLkuI7lr7/lkb3vvJvikaXkuqTku6PmraTmioDmnK/mraTliY3lj6rnlKjkuo7mvZzmsLTkuabvvJvikaDooaXlhYXpmLLkvKrov5nkuIDpmYTliqDlip/og73vvJvikaHmvrPmtLLnurjluIHlt7LlnKjnlKjmraTmioDmnK/mlLblsL7jgILikaTnmoTjgIzmja7kuobop6PjgI3mmK/lsZXlvIDor7TmmI7vvIzkuI3og73lvIDnr4fjgILvvIjnnJ/popjmnaXmupDvvJoyMDEzIOW5tCA0MTMg6IGU6ICD77yJIn0sIHsicyI6ICLikaAxOOS4lue6qu+8jOiMtumAkOa4kOaIkOS4uuWFqOawkemlruWTge+8jOS8puaVpuW3peS6uuWkp+e6puiKsei0ueWutuW6reaAu+aUtuWFpeeahDUl5p2l6LSt5Lmw6Iy25Y+2IOKRoeWIsDE4MDDlubTvvIzlhazlj7jmr4/lubTlnKjojLbkuIrmipXotYQ0MDDkuIfoi7HplZEg4pGi5Lit6Iux5pep5pyf6LS45piT5Z+65pys5LiK5piv5aWi5L6I5ZOB5LiO5Lit6I2J6I2vIOKRo+S4nOWNsOW6puWFrOWPuOS4jeWGjei/m+WPo+mCo+S6m+WPquacieWvjOS6uuaJjea2iOi0ueW+l+i1t+eahOS4reWbveWVhuWTge+8jOi9rOiAjOmUgOWUrui/meenjeS6uuS6uumDvei0n+aLheW+l+i1t+eahOWVhuWTgSDikaTkuI7kuK3lm73nmoTotLjmmJPmiJDkuLroi7Hlm73mlL/lupznmoTkuLvopoHnqI7mlLbmnaXmupDvvIzku5bku6zlkJHov5vlj6PnmoTojLblvoHmlLYxMDAl55qE6LSn56iOIOKRpeiMtuS+v+aYr+WQjuiAheS5i+S4gO+8jOWug+aJk+WKqOS6huiLseWbveS6uueahOWRs+iniSDlsIbku6XkuIo25Liq5Y+l5a2Q6YeN5paw5o6S5YiX77yM6K+t5bqP5q2j56Gu55qE5piv77yaIiwgIm8iOiBbIuKRoOKRo+KRouKRpeKRpOKRoSIsICLikaDikaLikaXikaHikaPikaQiLCAi4pGi4pGl4pGg4pGj4pGh4pGkIiwgIuKRouKRpeKRpOKRoOKRoeKRoyJdLCAiYSI6IDIsICJ3IjogIuKRouS4reiLseaXqeacn+i0uOaYk+aYr+WlouS+iOWTgeS4juS4reiNieiNr++8jOaAu+i1t++8m+KRpeiMtuS+v+aYr+WQjuiAheS5i+S4gO+8jOaJk+WKqOS6huiLseWbveS6uueahOWRs+inie+8m+KRoOiMtumAkOa4kOaIkOS4uuWFqOawkemlruWTge+8m+KRo+S4nOWNsOW6puWFrOWPuOi9rOiAjOmUgOWUrui/meenjeS6uuS6uui0n+aLheW+l+i1t+eahOWVhuWTge+8m+KRoeWFrOWPuOavj+W5tOWcqOiMtuS4iuaKlei1hCA0MDAg5LiH6Iux6ZWR77yb4pGk5ZCR6Iy25b6B56iO5oiQ5Li65pS/5bqc5Li76KaB56iO5pS25p2l5rqQ44CC5oyJ5pe26Ze05ZKM6YC76L6R5o6o6L+b77yM6YCJIEPjgILvvIjnnJ/popjmnaXmupDvvJoyMDE0IOW5tCA0MTIg6IGU6ICD77yJIn1dfSwgeyJpZCI6ICJMNCIsICJtb2QiOiAi5Yik5pat5o6o55CGIiwgInRpdGxlIjogIuWbvuW9ouaOqOeQhiDCtyDmnoTmiJDjgIHmlbDph4/jgIHkvY3nva7kuI7moLflvI8iLCAibWlucyI6IDUwLCAicmVhbCI6IGZhbHNlLCAiaW50cm8iOiBbIuWbvuW9ouaOqOeQhue7meS9oOS4gOe7hOWbvuW9ou+8iOaIluS4gOS4quWbvuW9oumFjeWbm+S4qumAiemhue+8ie+8jOiuqeS9oOaJvuWHuuWug+S7rOWFseWQjOeahOinhOW+i++8jOaIluaMieinhOW+i+mAieWHuuS4i+S4gOS4quOAguWug+S4jeiAg+e+juacr++8jOiAg+eahOaYr+inguWvn+eahOadoeeQhuaAp++8muWQjOagt+eahOWbvuW9ou+8jOacieS6uueci+S6lOWIhumSn+ayoeWktOe7qu+8jOacieS6uuWNgeenkumSn+aKk+S9j+inhOW+i++8jOW3ruWIq+WcqOeci+eahOmhuuW6j+OAgiIsICLlhYjorqTor4blm5vkuKrmnIDln7rmnKznmoTmpoLlv7XjgILlsIHpl63ljLrln5/vvJrooqvnur/mnaHlm7TotbfmnaXnmoTnqbrnmb3lnZfvvIzkuIDkuKrlnIbmmK8gMSDkuKrvvIzjgIzml6XjgI3lrZfmmK8gMiDkuKrjgILnrJTnlLvmlbDvvJrkuIDnrJTnlLvmiJDnmoTlm77vvIzmjIfnrJTlsJbkuI3nprvlvIDnurjjgIHnur/mnaHkuI3ph43lpI3lsLHog73nlLvlrozjgILlr7nnp7DvvJrovbTlr7nnp7DmmK/msr/kuIDmnaHnur/lr7nmipjog73ph43lkIjvvIzkuK3lv4Plr7nnp7DmmK/nu5XkuK3lv4Pml4vovawgMTgwIOW6puiDvemHjeWQiOOAguabsuebtO+8muWbvuW9oueUseabsue6v+OAgeebtOe6v+i/mOaYr+S4pOiAhea3t+WQiOaehOaIkOOAgiIsICLop4TlvovnmoTmjpLmn6Xpobrluo/kuZ/mnInorrLnqbbvvJrkuIDnu4Tlm77lvaLlhYjnnIvlroPku6zplb/lvpflg4/kuI3lg4/igJTigJTlg4/vvIzlj6/og73mmK/lkIzkuIDlhYPntKDlnKjliqjvvIjkvY3nva7nsbvvvInvvJvkuI3lg4/vvIzlsLHmlbDmlbDph4/vvIjnrJTnlLvjgIHlsIHpl63ljLrln5/jgIHkuqTngrnvvInvvJvlho3kuI3lg4/vvIznnIvmnoTmiJDvvIjmm7Lnm7TjgIHlr7nnp7DjgIHlvIDpl63vvInjgILmjInov5nkuKrpobrluo/mjpLmn6XvvIzkuI3lrrnmmJPmvI/jgIIiLCAi6L+Z5LiA6K++55qE5Zu+5b2i5piv5oyJ55yf6aKY6aKY5Z6L55S755qE566A5YyW5Zu+77yM55uu55qE5piv5oqK5pWw5rOV57uD54af77yb55yf5q2j55qE6ICD6K+V5Zu+5b2i5pu05aSN5p2C77yM5L2G5pWw5rOV5a6M5YWo5LiA5qC344CCIl0sICJtZXRob2QiOiBbIuesrOS4gOecvOeci+aehOaIkO+8muWFiOWIhuabsuebtO+8iOWFqOabsuOAgeWFqOebtOOAgeabsuebtOa3t+WQiO+8ie+8jOWGjeWIhuW8gOmXre+8iOWFqOWwgemXreOAgeWNiuW8gOOAgeWFqOW8gOaUvu+8ie+8jOWGjeeci+WvueensO+8iOi9tOWvueensOOAgeS4reW/g+WvueensOOAgemDveacieOAgemDveayoeacie+8ie+8jOS4ieagt+mHjOW4uOacieS4gOagt+WwseaYr+inhOW+i+OAgiIsICLnrKzkuozmraXmlbDmlbDph4/vvJrlsIHpl63ljLrln5/mlbDjgIHnur/mnaHmlbDjgIHkuqTngrnmlbDjgIHnq6/ngrnmlbDjgIHnrJTnlLvmlbDvvIzmjInlm77lvaLpobrluo/mlbDmiJDkuIDliJfvvIznnIvmmK/nm7jnrYnjgIHpgJLlop7jgIHpgJLlh4/ov5jmmK/lkajmnJ/lvqrnjq/jgIIiLCAi5pWw56yU55S75YWI5pWw5aWH54K577ya5LuO5LiA5Liq54K55Ye65Y+R55qE57q/5p2h5pWw5piv5aWH5pWw77yM6L+Z5Liq54K55bCx5piv5aWH54K544CC5aWH54K55pivIDAg5Liq5oiWIDIg5Liq55qE5Zu+6IO95LiA56yU55S777yMNCDkuKrlpYfngrnopoHkuKTnrJTvvIzku6XmraTnsbvmjqjjgIIiLCAi5L2N572u57G755uv5L2P5bCP5YWD57Sg77ya5oqK5pyA5pi+55y855qE5bCP5Zu+5b2i5Y2V54us5ouO5Ye65p2l77yM55yL5a6D5q+P5LiA5q2l5b6A5ZOq6LWw77yI5bmz56e777yJ44CB6LWw5Yeg5qC844CB6L2s5Yeg5bqm77yI5peL6L2s77yJ44CB5pyJ5rKh5pyJ57+76Z2i77yI57+76L2s77yJ77yM5YaN6aqM6K+B5YW25LuW5YWD57Sg5piv5ZCm5pyN5LuO5ZCM5LiA6KeE5b6L44CCIiwgIuWHoOS4quinhOW+i+mDveWDj+aXtu+8jOWFiOmqjOivgeacgOS4peagvOeahOmCo+S4qu+8muiDveWQjOaXtuino+mHiuWFqOmDqOWbvuW9oueahOaJjeaYr+ecn+inhOW+i++8jOWPquino+mHiuWJjeS4ieS4queahOS4gOWumuaYr+W3p+WQiOOAgiJdLCAiZXgiOiB7InMiOiAi5L6L6aKY77ya5LiL5YiX5Zu+5b2i5Lit77yM5bCB6Zet5Yy65Z+f5pWw6YeP5Li6IDIg55qE5piv5ZOq5Liq77yf77yIQSDkuIDkuKrlnIbvvJtCIOS4gOS4quS4ieinkuW9ou+8m0Mg5LiA5Liq5q2j5pa55b2i6YeM55S75LiA5p2h5a+56KeS57q/77ybRCDkuIDkuKrjgIznlLDjgI3lrZfmoLzvvIkiLCAibyI6IFsi5ZyGIiwgIuS4ieinkuW9oiIsICLluKblr7nop5Lnur/nmoTmraPmlrnlvaIiLCAi55Sw5a2X5qC8Il0sICJhIjogMiwgInciOiAi5pWw5bCB6Zet5Yy65Z+f5bCx5piv5pWw6KKr57q/5p2h5Zu06LW35p2l55qE44CM5qC85a2Q44CN77ya5ZyG5ZKM5LiJ6KeS5b2i5ZCEIDEg5Liq77yb5a+56KeS57q/5oqK5q2j5pa55b2i6ZqU5oiQIDIg5Liq5LiJ6KeS5b2i5Yy65Z+f77yb55Sw5a2X5qC85pyJIDQg5Liq5bCP5pa55qC877yM5pivIDQg5Liq44CC5omA5Lul562U5qGI5piv5bim5a+56KeS57q/55qE5q2j5pa55b2i44CC6K6w5L2P77ya5YaF6YOo6KKr57q/5p2h6ZqU5Ye655qE5q+P5LiA5Z2X6YO95Y2V54us566X5LiA5Z2X44CCIn0sICJleDIiOiB7InMiOiAi5L6L6aKY5LqM77ya5LiL5YiX5Zu+5b2i5Lit77yM5aWH54K55Liq5pWw5oGw5aW95Li6IDIg55qE5piv5ZOq5Liq77yf77yI5aWH54K55oyH5LuO6L+Z5Liq54K55Ye65Y+R55qE57q/5p2h5pWw5piv5aWH5pWw55qE54K577yJIiwgIm8iOiBbIuS4ieinkuW9oiIsICLjgIzml6XjgI3lrZflvaIiLCAi44CM55Sw44CN5a2X5b2iIiwgIuS6lOinkuaYnyJdLCAiYSI6IDEsICJ3IjogIumAkOS4quafpeWlh+eCue+8muS4ieinkuW9oueahOS4ieS4qumhtueCueWQhOi/niAyIOadoei+ue+8jOmDveaYr+WBtueCue+8jOWlh+eCuSAwIOS4qu+8m+S6lOinkuaYn+eahOS6lOS4qumhtueCueWQhOi/niAyIOadoee6v++8jOS5n+aYryAwIOS4quWlh+eCue+8m+OAjOeUsOOAjeWtl+S4remXtOaoquerluS4pOadoee6v+S4jui+ueahhuS6pOWHuiA0IOS4quS4iee6v+S6pOeCue+8jOWlh+eCuSA0IOS4qu+8m+OAjOaXpeOAjeWtl+WPquacieS4remXtOaoque6v+S4juW3puWPs+i+ueahhueahCAyIOS4quS6pOeCueWQhOi/niAzIOadoee6v++8jOWlh+eCueaBsOWlvSAyIOS4qu+8jOmAiSBC44CC6aG65bim6K6w5L2P5Yik5o2u77ya5aWH54K5IDAg5Liq5oiWIDIg5Liq55qE5Zu+6IO95LiA56yU55S777yM5omA5Lul5LiJ6KeS5b2i44CB5LqU6KeS5pif44CB5pel5a2X6YO96IO95LiA56yU55S7",
    "77yM55Sw5a2X6KaB5Lik56yU44CCIn0sICJ0cmFwcyI6IFsi5pWw5bCB6Zet5Yy65Z+f5pe277yM55u45Lqk5Zu+5b2i55qE6YeN5Y+g6YOo5YiG5Y2V54us566X5LiA5Z2X77yb5pWw56yU55S75YWI5pWw5aWH54K577ya5aWH54K5IDAg5Liq5oiWIDIg5Liq5omN6IO95LiA56yU55S744CCIiwgIuS9jee9ruinhOW+i+mimOWFiOebr+S9j+acgOaYvuecvOeahOmCo+S4quWwj+WFg+e0oOi1sOS4gOmBje+8jOWGjemqjOivgeWFtuS7luWFg+e0oOaYr+WQpuacjeS7juWQjOS4gOinhOW+i+OAgiIsICLlr7nnp7DpopjlhYjliIbmuIXpl67nmoTmmK/ovbTlr7nnp7Dov5jmmK/kuK3lv4Plr7nnp7DvvJrlubPooYzlm5vovrnlvaLlj6rmnInkuK3lv4Plr7nnp7DjgIHnrYnohbDmoq/lvaLlj6rmnInovbTlr7nnp7DvvIzov5nkuKTkuKrmmK/mnIDluLjooqvmt7fmt4bnmoTkuIDlr7njgIIiXSwgInN1bSI6ICLlm77lvaLmjqjnkIbmjInlm7rlrprpobrluo/mjpLmn6XvvJrlhYjnnIvmnoTmiJDvvIjmm7Lnm7TjgIHlvIDpl63jgIHlr7nnp7DvvInvvIzlho3mlbDmlbDph4/vvIjlsIHpl63ljLrln5/jgIHnrJTnlLvjgIHkuqTngrnvvInvvIzmnIDlkI7nnIvkvY3nva7lj5jljJbjgILmlbDnrJTnlLvlhYjmlbDlpYfngrnvvIzov5nmmK/mnIDnnIHml7bnmoTlhaXlj6PjgIIiLCAicXVpeiI6IFt7InMiOiAi5LiL5YiX5Zub5Liq5Zu+5b2i5Lit77yM5bCB6Zet5Yy65Z+f5pWw6YeP5LiO5YW25LuW5LiJ6aG55LiN5ZCM55qE5piv77yaIiwgImYiOiBbIjxzdmcgdmlld0JveD1cIjAgMCAxMDAgMTAwXCI+PHBvbHlnb24gcG9pbnRzPVwiNTAsMTYgODYsODQgMTQsODRcIiBmaWxsPVwibm9uZVwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PC9zdmc+IiwgIjxzdmcgdmlld0JveD1cIjAgMCAxMDAgMTAwXCI+PGNpcmNsZSBjeD1cIjUwXCIgY3k9XCI1MFwiIHI9XCIzNFwiIGZpbGw9XCJub25lXCIgc3Ryb2tlPVwiY3VycmVudENvbG9yXCIgc3Ryb2tlLXdpZHRoPVwiM1wiLz48L3N2Zz4iLCAiPHN2ZyB2aWV3Qm94PVwiMCAwIDEwMCAxMDBcIj48cmVjdCB4PVwiMThcIiB5PVwiMThcIiB3aWR0aD1cIjY0XCIgaGVpZ2h0PVwiNjRcIiBmaWxsPVwibm9uZVwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PC9zdmc+IiwgIjxzdmcgdmlld0JveD1cIjAgMCAxMDAgMTAwXCI+PHJlY3QgeD1cIjE4XCIgeT1cIjE4XCIgd2lkdGg9XCI2NFwiIGhlaWdodD1cIjY0XCIgZmlsbD1cIm5vbmVcIiBzdHJva2U9XCJjdXJyZW50Q29sb3JcIiBzdHJva2Utd2lkdGg9XCIzXCIvPjxsaW5lIHgxPVwiMThcIiB5MT1cIjUwXCIgeDI9XCI4MlwiIHkyPVwiNTBcIiBzdHJva2U9XCJjdXJyZW50Q29sb3JcIiBzdHJva2Utd2lkdGg9XCIzXCIvPjwvc3ZnPiJdLCAibyI6IFsiQSDkuInop5LlvaIiLCAiQiDlnIblvaIiLCAiQyDmraPmlrnlvaIiLCAiRCDluKbmqKrnur/nmoTmraPmlrnlvaLvvIjml6XlrZflvaLvvIkiXSwgImEiOiAzLCAidyI6ICLkuInop5LlvaLjgIHlnIblvaLjgIHmraPmlrnlvaLpg73lj6rmnIkgMSDkuKrlsIHpl63ljLrln5/vvJvml6XlrZflvaLooqvkuK3pl7TmqKrnur/liIbmiJDkuIrkuIvkuKTlnZfvvIzmnIkgMiDkuKrlsIHpl63ljLrln5/vvIzkuI7lhbbku5bkuInpobnkuI3lkIzjgIIifSwgeyJzIjogIuS4i+WIl+Wbm+S4quWbvuW9ouS4re+8jOWPr+S7peS4gOeslOeUu+aIkOeahOaYr++8miIsICJmIjogWyI8c3ZnIHZpZXdCb3g9XCIwIDAgMTAwIDEwMFwiPjxyZWN0IHg9XCIxOFwiIHk9XCIxOFwiIHdpZHRoPVwiNjRcIiBoZWlnaHQ9XCI2NFwiIGZpbGw9XCJub25lXCIgc3Ryb2tlPVwiY3VycmVudENvbG9yXCIgc3Ryb2tlLXdpZHRoPVwiM1wiLz48bGluZSB4MT1cIjUwXCIgeTE9XCIxOFwiIHgyPVwiNTBcIiB5Mj1cIjgyXCIgc3Ryb2tlPVwiY3VycmVudENvbG9yXCIgc3Ryb2tlLXdpZHRoPVwiM1wiLz48bGluZSB4MT1cIjE4XCIgeTE9XCI1MFwiIHgyPVwiODJcIiB5Mj1cIjUwXCIgc3Ryb2tlPVwiY3VycmVudENvbG9yXCIgc3Ryb2tlLXdpZHRoPVwiM1wiLz48L3N2Zz4iLCAiPHN2ZyB2aWV3Qm94PVwiMCAwIDEwMCAxMDBcIj48cG9seWdvbiBwb2ludHM9XCI1MCwxMiA1OC44LDM3LjkgODYuMSwzOC4zIDY0LjMsNTQuNiA3Mi4zLDgwLjcgNTAsNjUgMjcuNyw4MC43IDM1LjcsNTQuNiAxMy45LDM4LjMgNDEuMiwzNy45XCIgZmlsbD1cIm5vbmVcIiBzdHJva2U9XCJjdXJyZW50Q29sb3JcIiBzdHJva2Utd2lkdGg9XCIzXCIvPjwvc3ZnPiIsICI8c3ZnIHZpZXdCb3g9XCIwIDAgMTAwIDEwMFwiPjxsaW5lIHgxPVwiMzVcIiB5MT1cIjE2XCIgeDI9XCIzNVwiIHkyPVwiODRcIiBzdHJva2U9XCJjdXJyZW50Q29sb3JcIiBzdHJva2Utd2lkdGg9XCIzXCIvPjxsaW5lIHgxPVwiNjVcIiB5MT1cIjE2XCIgeDI9XCI2NVwiIHkyPVwiODRcIiBzdHJva2U9XCJjdXJyZW50Q29sb3JcIiBzdHJva2Utd2lkdGg9XCIzXCIvPjxsaW5lIHgxPVwiMTZcIiB5MT1cIjM1XCIgeDI9XCI4NFwiIHkyPVwiMzVcIiBzdHJva2U9XCJjdXJyZW50Q29sb3JcIiBzdHJva2Utd2lkdGg9XCIzXCIvPjxsaW5lIHgxPVwiMTZcIiB5MT1cIjY1XCIgeDI9XCI4NFwiIHkyPVwiNjVcIiBzdHJva2U9XCJjdXJyZW50Q29sb3JcIiBzdHJva2Utd2lkdGg9XCIzXCIvPjwvc3ZnPiIsICI8c3ZnIHZpZXdCb3g9XCIwIDAgMTAwIDEwMFwiPjxyZWN0IHg9XCIyNlwiIHk9XCIxNFwiIHdpZHRoPVwiNDhcIiBoZWlnaHQ9XCI3MlwiIGZpbGw9XCJub25lXCIgc3Ryb2tlPVwiY3VycmVudENvbG9yXCIgc3Ryb2tlLXdpZHRoPVwiM1wiLz48bGluZSB4MT1cIjI2XCIgeTE9XCIzOFwiIHgyPVwiNzRcIiB5Mj1cIjM4XCIgc3Ryb2tlPVwiY3VycmVudENvbG9yXCIgc3Ryb2tlLXdpZHRoPVwiM1wiLz48bGluZSB4MT1cIjI2XCIgeTE9XCI2MlwiIHgyPVwiNzRcIiB5Mj1cIjYyXCIgc3Ryb2tlPVwiY3VycmVudENvbG9yXCIgc3Ryb2tlLXdpZHRoPVwiM1wiLz48L3N2Zz4iXSwgIm8iOiBbIkEg55Sw5a2X5qC8IiwgIkIg5LqU6KeS5pifIiwgIkMg5LqV5a2X5qC8IiwgIkQg55uu5a2X5qC8Il0sICJhIjogMSwgInciOiAi5LiA56yU55S755yL5aWH54K55Liq5pWw77yaMCDkuKrmiJYgMiDkuKrlpYfngrnlj6/kuIDnrJTnlLvjgILkupTop5LmmJ/msqHmnInlpYfngrnvvIzlj6/ku6XkuIDnrJTnlLvvvJvnlLDlrZfmoLzlkoznm67lrZfmoLzlkITmnIkgNCDkuKrlpYfngrnvvIzpnIDopoHkuKTnrJTvvJvkupXlrZfmoLznq6/ngrnmm7TlpJrvvIzmm7TkuI3lj6/og73jgIIifSwgeyJzIjogIuS4i+WIl+WbvuW9ouS4re+8jOaXouaYr+i9tOWvueensOWbvuW9ouWPiOaYr+S4reW/g+WvueensOWbvuW9oueahOaYr++8miIsICJmIjogWyI8c3ZnIHZpZXdCb3g9XCIwIDAgMTAwIDEwMFwiPjxwb2x5Z29uIHBvaW50cz1cIjUwLDE0IDg4LDg0IDEyLDg0XCIgZmlsbD1cIm5vbmVcIiBzdHJva2U9XCJjdXJyZW50Q29sb3JcIiBzdHJva2Utd2lkdGg9XCIzXCIvPjwvc3ZnPiIsICI8c3ZnIHZpZXdCb3g9XCIwIDAgMTAwIDEwMFwiPjxjaXJjbGUgY3g9XCI1MFwiIGN5PVwiNTBcIiByPVwiMzRcIiBmaWxsPVwibm9uZVwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PC9zdmc+IiwgIjxzdmcgdmlld0JveD1cIjAgMCAxMDAgMTAwXCI+PHBvbHlnb24gcG9pbnRzPVwiMzIsMjQgNjgsMjQgODYsNzggMTQsNzhcIiBmaWxsPVwibm9uZVwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PC9zdmc+IiwgIjxzdmcgdmlld0JveD1cIjAgMCAxMDAgMTAwXCI+PHBvbHlnb24gcG9pbnRzPVwiMzAsMjQgODIsMjQgNzAsNzggMTgsNzhcIiBmaWxsPVwibm9uZVwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PC9zdmc+Il0sICJvIjogWyJBIOetiei+ueS4ieinkuW9oiIsICJCIOWchiIsICJDIOetieiFsOair+W9oiIsICJEIOW5s+ihjOWbm+i+ueW9oiJdLCAiYSI6IDEsICJ3IjogIuWchuacieaXoOaVsOadoeWvueensOi9tO+8jOe7leWchuW/g+aXi+i9rCAxODDCsCDkuZ/og73ph43lkIjvvIzkuKTnp43lr7nnp7Dpg73mnInjgILnrYnovrnkuInop5LlvaLlkoznrYnohbDmoq/lvaLlj6rmnInovbTlr7nnp7DvvJvlubPooYzlm5vovrnlvaLlj6rmnInkuK3lv4Plr7nnp7DjgIIifSwgeyJzIjogIuinguWvn+WJjeS4ieS4quWbvuW9ou+8muWwj+WchuS+neasoeS9jeS6juWkp+S4ieinkuW9oueahOS4iumhtueCueOAgeWPs+S4i+mhtueCueOAgeW3puS4i+mhtueCue+8iOayv+mhuuaXtumSiOaWueWQkemAkOS4qumhtueCueenu+WKqO+8ieOAguaMieatpOinhOW+i++8jOesrOWbm+S4quWbvuW9ouS4reWwj+WchuW6lOS9jeS6ju+8miIsICJmIjogWyI8c3ZnIHZpZXdCb3g9XCIwIDAgMTAwIDEwMFwiPjxwb2x5Z29uIHBvaW50cz1cIjUwLDE0IDg4LDg0IDEyLDg0XCIgZmlsbD1cIm5vbmVcIiBzdHJva2U9XCJjdXJyZW50Q29sb3JcIiBzdHJva2Utd2lkdGg9XCIzXCIvPjxjaXJjbGUgY3g9XCI1MFwiIGN5PVwiMTRcIiByPVwiN1wiIGZpbGw9XCJjdXJyZW50Q29sb3JcIi8+PC9zdmc+IiwgIjxzdmcgdmlld0JveD1cIjAgMCAxMDAgMTAwXCI+PHBvbHlnb24gcG9pbnRzPVwiNTAsMTQgODgsODQgMTIsODRcIiBmaWxsPVwibm9uZVwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PGNpcmNsZSBjeD1cIjg4XCIgY3k9XCI4NFwiIHI9XCI3XCIgZmlsbD1cImN1cnJlbnRDb2xvclwiLz48L3N2Zz4iLCAiPHN2ZyB2aWV3Qm94PVwiMCAwIDEwMCAxMDBcIj48cG9seWdvbiBwb2ludHM9XCI1MCwxNCA4OCw4NCAxMiw4NFwiIGZpbGw9XCJub25lXCIgc3Ryb2tlPVwiY3VycmVudENvbG9yXCIgc3Ryb2tlLXdpZHRoPVwiM1wiLz48Y2lyY2xlIGN4PVwiMTJcIiBjeT1cIjg0XCIgcj1cIjdcIiBmaWxsPVwiY3VycmVudENvbG9yXCIvPjwvc3ZnPiJdLCAibyI6IFsi5LiK6aG254K5IiwgIuWPs+S4i+mhtueCuSIsICLlt6bkuIvpobbngrkiLCAi5LiJ6KeS5b2i5Lit5b+DIl0sICJhIjogMCwgInciOiAi5bCP5ZyG5rK/6aG65pe26ZKI5pa55ZCR6YCQ5Liq6aG254K556e75Yqo77ya5LiKIOKGkiDlj7PkuIsg4oaSIOW3puS4iyDihpIg5Zue5Yiw5LiK6aG254K577yM5LiJ5Liq6aG254K55LiA5Liq5b6q546v77yM56ys5Zub5q2l5Zue5Yiw6LW354K544CCIn0sIHsicyI6ICLkuIvliJflm5vkuKrlm77lvaLkuK3vvIzmnoTmiJDlhYPntKDkuI7lhbbku5bkuInpobnkuI3lkIznmoTmmK/vvJoiLCAiZiI6IFsiPHN2ZyB2aWV3Qm94PVwiMCAwIDEwMCAxMDBcIj48Y2lyY2xlIGN4PVwiNTBcIiBjeT1cIjUwXCIgcj1cIjMyXCIgZmlsbD1cIm5vbmVcIiBzdHJva2U9XCJjdXJyZW50Q29sb3JcIiBzdHJva2Utd2lkdGg9XCIzXCIvPjxjaXJjbGUgY3g9XCI1MFwiIGN5PVwiNTBcIiByPVwiMTdcIiBmaWxsPVwibm9uZVwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PC9zdmc+IiwgIjxzdmcgdmlld0JveD1cIjAgMCAxMDAgMTAwXCI+PHBhdGggZD1cIk02MiwxNCBBMzgsMzggMCAxLDAgNjIsODYgQTI5LDM2IDAgMSwxIDYyLDE0IFpcIiBmaWxsPVwibm9uZVwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PC9zdmc+IiwgIjxzdmcgdmlld0JveD1cIjAgMCAxMDAgMTAwXCI+PHBhdGggZD1cIk01MCw1MCBMNTAsMTggQTMyLDMyIDAgMCwxIDgyLDUwIFpcIiBmaWxsPVwibm9uZVwiIHN0cm9rZT1cImN1cnJlbnRDb2xvclwiIHN0cm9rZS13aWR0aD1cIjNcIi8+PC9zdmc+IiwgIjxzdmcgdmlld0JveD1cIjAgMCAxMDAgMTAwXCI+PGVsbGlwc2UgY3g9XCI1MFwiIGN5PVwiNTBcIiByeD1cIjM2XCIgcnk9XCIyNFwiIGZpbGw9XCJub25lXCIgc3Ryb2tlPVwiY3VycmVudENvbG9yXCIgc3Ryb2tlLXdpZHRoPVwiM1wiLz48L3N2Zz4iXSwgIm8iOiBbIkEg5ZyG546v",
    "IiwgIkIg5pyI54mZIiwgIkMg5omH5b2iIiwgIkQg5qSt5ZyGIl0sICJhIjogMiwgInciOiAi5ZyG546v44CB5pyI54mZ44CB5qSt5ZyG5YWo6YOo55Sx5puy57q/5p6E5oiQ77yb5omH5b2i55Sx5Lik5p2h55u057q/77yI5Y2K5b6E77yJ5ZKM5LiA5q615byn5p6E5oiQ77yM5ZCr5pyJ55u057q/5YWD57Sg77yM5LiO5YW25LuW5LiJ6aG55LiN5ZCM44CCIn1dfSwgeyJpZCI6ICJMNSIsICJtb2QiOiAi5Yik5pat5o6o55CGIiwgInRpdGxlIjogIuWumuS5ieWIpOaWreS4juexu+avlOaOqOeQhiIsICJtaW5zIjogNTAsICJyZWFsIjogdHJ1ZSwgImludHJvIjogWyLlrprkuYnliKTmlq3nu5nkvaDkuIDkuKrmpoLlv7XnmoTlrprkuYnvvIzorqnkvaDliKTmlq3lk6rkuKrpgInpobnlsZ7kuo7vvIjmiJbkuI3lsZ7kuo7vvInov5nkuKrmpoLlv7XjgILlroPkuI3ogIPkvaDnmoTnn6Xor4bpnaLvvIzogIPnmoTmmK/miqDlrZfnnLzvvJrlrprkuYnph4znmoTmr4/kuKrmnaHku7bpg73mmK/kuIDmiornrZvlrZDvvIzpgInpobnov4fkuIDpgY3nrZvlrZDlsLHnn6XpgZPlr7nkuI3lr7njgIIiLCAi57G75q+U5o6o55CG57uZ5L2g5Lik5Liq77yI5oiW5LiJ5Liq77yJ6K+N77yM6K6p5L2g5om+5YWz57O75pyA5YOP55qE5LiA57uE6K+N44CC5a6D6ICD55qE5piv5YWz57O755qE5oq96LGh6IO95Yqb77ya5YWI6K+05riF6aKY5bmy5Lik5Liq6K+N5piv5LuA5LmI5YWz57O777yM5YaN5om+5LiA57uE5ZCM5YWz57O755qE44CCIiwgIumbtuWfuuehgOWFiOWIhua4heWHoOenjeacgOW4uOingeeahOWFs+ezu++8muenjeWxnu+8iOiLueaenOaYr+awtOaenOeahOS4gOenje+8ieOAgeW5tuWIl++8iOiLueaenOWSjOmmmeiVieWQjOS4uuawtOaenO+8ieOAgeWboOaenO+8iOS4i+mbqOWvvOiHtOWcsOa5v++8ieOAgeWKn+iDve+8iOeslOeUqOadpeWGmeWtl++8ieOAgeWOn+adkOaWme+8iOacqOWktOWBmuaIkOahjOWtkO+8ieOAgemFjeWll++8iOieuuS4nemFjeieuuavje+8ieOAgeiBjOS4muS4juWvueixoe+8iOWMu+eUn+ayu+eXheS6uu+8ieOAgiIsICLkuKTnsbvpopjmnInkuKrlhbHlkIzngrnvvJrpg73kuI3og73lh63mhJ/op4njgILlrprkuYnpopjpgJDmnaHlr7nopoHku7bvvIznsbvmr5TpopjlhYjpgKDlj6Xlho3lpZfnlKjvvIzmtYHnqIvlr7nkuobvvIzpgJ/luqboh6rnhLblv6vjgIIiXSwgIm1ldGhvZCI6IFsi5a6a5LmJ6aKY5YWI5ouG6KaB5Lu277ya5oqK5a6a5LmJ5ouG5oiQ5Li75L2T77yI6LCB77yJ44CB5a6i5L2T77yI5a+56LCB77yJ44CB6KGM5Li677yI5YGa5LuA5LmI77yJ44CB5p2h5Lu277yI5Zyo5LuA5LmI5oOF5Ya15LiL77yJ44CB57uT5p6c77yI6L6+5Yiw5LuA5LmI5pWI5p6c77yJ5Yeg5Liq5qe95L2N77yM5b+D6YeM5YiX5riF5qWa44CCIiwgIumAiemhuemAkOanveWvueeFp++8muacieS4gOS4quanveWvueS4jeS4iuWwseaOkumZpO+8m+WumuS5iemHjOayoeaPkOeahOimgee0oO+8jOmAiemhuemHjOWHreepuuWkmuWHuuadpe+8jOS5n+imgeWtmOeWkeOAgumXruOAjOS4jeWxnuS6juOAjeeahO+8jOaJvumCo+S4quWUr+S4gOWvueS4jeS4iueahOOAgiIsICLms6jmhI/lrprkuYnph4znmoTpmZDlrpror43vvJrjgIzlv4XpobvjgIHlupTlvZPjgIHkuLrkuobjgIHpgJrov4figKbigKbmiYvmrrXjgI3pg73mmK/noazmnaHku7bvvIzpgInpobnnvLrkuobku7vkvZXkuIDkuKrpg73kuI3nrpfnrKblkIjjgIIiLCAi57G75q+U6aKY5YWI6YCg5Y+l77ya55So5LiA5Y+l5a6M5pW055qE6K+d6K+05riF6aKY5bmy5YWz57O777yM5q+U5aaC44CMQSDmmK/nlKjmnaXlgZogQiDnmoTlt6XlhbfjgI3jgIxBIOaYryBCIOeahOS4gOenjeOAje+8jOWPpeWtkOi2iuWFt+S9k+i2iuWlveOAgiIsICLmi7/lkIzkuIDlj6Xor53lpZfpgInpobnvvJrlpZflvpfpgJrpobrkuJTor43luo/jgIHmlrnlkJHpg73kuIDoh7TnmoTnlZnkuIvvvJvlhbPns7vlr7nkvYbmlrnlkJHlj43kuobvvIjljp/mlpnlkozmiJDlk4Hlr7nosIPvvInnmoTmjpLpmaTjgIIiLCAi5Lik57uE6YO95YOP5pe25q+U57K+57uG56iL5bqm77ya5YaN6KGl5LiA5Y+l5pu057uG55qE5o+P6L+w77yI5q+U5aaC6YO95piv55S15Zmo77yM6L+Y5piv5ZCO6ICF6IO95pu/5Luj5YmN6ICF77yJ77yM55So5pu057uG55qE6YKj5bGC5YWz57O75YiG6IOc6LSf44CCIl0sICJleCI6IHsicyI6ICLkvovpopjvvJrjgIzku47kvJfooYzkuLrjgI3mjIfkuKrkvZPlnKjnvqTkvZPljovlipvkuIvvvIzmlL7lvIPoh6rlt7HnmoTmhI/op4HogIzkuI7lpJrmlbDkurrkv53mjIHkuIDoh7TnmoTooYzkuLrjgILkuIvliJflsZ7kuo7ku47kvJfooYzkuLrnmoTmmK/vvJoiLCAibyI6IFsi5bCP5byg56CU56m25ZCO6K6k5Li65pa55qGI5Y+v6KGM77yM5oqV5LqG6LWe5oiQ56WoIiwgIuWwj+adjuW/g+mHjOWPjeWvue+8jOS9hueci+Wkp+WutumDveS4vuaJi++8jOS5n+i3n+edgOS4vuS6huaJiyIsICLnj63plb/lj7flj6zlpKflrrbmjZDmrL7vvIzlhajnj63np6/mnoHlk43lupQiLCAi5bCP546L5ZCs5LuO5Yy755Sf5bu66K6u77yM5pS55Y+Y5LqG5rK755aX5pa55qGIIl0sICJhIjogMSwgInciOiAi6KaB5Lu25piv44CM5pyJ6Ieq5bex55qE5oSP6KeBICsg5Zug576k5L2T5Y6L5Yqb6ICM5pS+5byD44CN44CCQiDkuK3lsI/mnY7lv4Pph4zlj43lr7nljbTpmo/lpKfmtYHvvIzlrozlhajnrKblkIjjgIJBIOaYr+eLrOeri+WIpOaWre+8m0Mg5pyq5L2T546w5Liq5Lq65oSP6KeB6KKr5Y6L77ybRCDmmK/lkKzku47kuJPkuJrlu7rorq7vvIzkuI3mmK/nvqTkvZPljovlipvjgIIifSwgImV4MiI6IHsicyI6ICLkvovpopjkuozvvJrnrJTvvJrlhpnlrZcg5LiO77yIIO+8ieWcqOmAu+i+keWFs+ezu+S4iuacgOS4uuebuOS8vCIsICJvIjogWyLliarliIDvvJroo4HliaoiLCAi5Lmm5pys77ya6ZiF6K+7IiwgIuaxvei9pu+8muWFrOi3ryIsICLnnLzplZzvvJrnnLznnZsiXSwgImEiOiAwLCAidyI6ICLnrKzkuIDmraXpgKDlj6XvvJrnrJTmmK/nlKjmnaXlhpnlrZfnmoTlt6XlhbfvvIzlhbPns7vmmK/jgIzlt6Xlhbflj4rlhbblip/og73jgI3jgILnrKzkuozmraXpgJDlpZfpgInpobnvvJrliarliIDmmK/nlKjmnaXoo4HliarnmoTlt6XlhbfvvIzlip/og73lr7nlupTvvIzmiJDnq4vvvJvkuabmnKzmmK/pmIXor7vnmoTlr7nosaHvvIzor43luo/mmK/lj43nmoTvvIjpmIXor7vnmoTlr7nosaHkuI3mmK/lt6XlhbfnmoTlip/og73vvInvvIzkuI3miJDnq4vvvJvmsb3ovablkozlhazot6/mmK/lt6XlhbfkuI7lnLrmiYDvvJvnnLzplZzmiLTlnKjnnLznnZvkuIrvvIzmmK/lt6XlhbfkuI7pg6jkvY3jgILlj6rmnIkgQSDkuI7popjlubLlkIzkuLrlt6XlhbfigJTlip/og73lhbPns7vvvIzpgIkgQeOAgiJ9LCAidHJhcHMiOiBbIuWumuS5iemimOacgOeIseWcqOOAjOS4u+S9k+OAjeS4iuaMluWdke+8muWumuS5ieivtOS4quS6uu+8jOmAiemhueWGmee7hOe7h++8jOimgeS7tuS4jeespuWwseaOkumZpO+8jOWIq+iiq+S6i+S+i+eahOaVheS6i+aAp+W4pui3keOAgiIsICLnsbvmr5Tpopjms6jmhI/lhbPns7vmlrnlkJHvvJpBIOaYryBCIOeahOWOn+aWmeWSjCBBIOeUqCBCIOWItuaIkO+8jOmhuuW6j+WPjeS6huWwseaYr+mUmeeahOOAgiIsICLlrprkuYnpopjph4znmoTml7bpl7TlkozlnLDngrnkuZ/lj6/og73mmK/opoHku7bvvJrlrprkuYnor7TjgIzlnKjlhazlhbHlnLrmiYDjgI3vvIzpgInpobnlj5HnlJ/lnKjlrrbph4zvvIzopoHku7bkuI3nrKbnhafmoLfmjpLpmaTjgIIiXSwgInN1bSI6ICLlrprkuYnliKTmlq3mi4bopoHku7bjgIHpgJDmp73lr7nnhafvvIzmnInkuIDkuKrlr7nkuI3kuIrlsLHmjpLpmaTvvJvnsbvmr5TmjqjnkIblhYjpgKDlj6Xor7TmuIXlhbPns7vvvIzlho3nlKjlkIzkuIDlj6Xor53lpZfpgInpobnvvIzms6jmhI/or43luo/lkozmlrnlkJHjgILkuKTnsbvpopjpg73kuI3lh63mhJ/op4nvvIzlh63mtYHnqIvjgIIiLCAicXVpeiI6IFt7InMiOiAi5Lqk5piT5oiQ5pys77yM5piv5oyH5Zyo5Y2P5ZWG44CB6LCI5Yik5ZKM5bGl6KGM5Y2P6K6u562J5Lqk5piT5oCn5rS75Yqo5Lit77yM5Li66L6+5oiQ5ZCI5L2c5omA6ZyA6KaB5pSv5LuY55qE5ZCE56eN6LWE5rqQ55qE5oC75ZKM44CC5Y+q6KaB5a2Y5Zyo5Lqk5piT5rS75Yqo5bCx5a2Y5Zyo5Lqk5piT5oiQ5pys77yM5a6D5bey57uP5oiQ5Li65Lq657G756S+5Lya5Lit5LiN5Y+v5YiG5Ymy55qE57uE5oiQ6YOo5YiG44CCIOS4i+WIl+mAiemhueS4jeWxnuS6juS6pOaYk+aIkOacrOeahOaYr++8miIsICJvIjogWyLmn5Dlhazlj7jkuLrkuobmkJzntKLkuqTmmJPkv6Hmga/mtojogJfkuobkuKTlpKnml7bpl7QiLCAi5p+Q5bel5Y6C5Li65LqG5byA5ouT55Sf5Lqn6Iqx6LS55LqU5Y2B5LiH5YWD6LSt5Lmw5LiT5YipIiwgIuiAgeeOi+WcqOi0reaIv+S4reS4uuWlkee6puWQkeS4reS7i+aUr+S7mOS6huS6lOWNg+WFgyIsICLmn5DkvIHkuJrlm6Dov53lj43lkIjlkIzogIzmlK/ku5jkupTnmb7kuIflhYPnmoTov53nuqbph5EiXSwgImEiOiAxLCAidyI6ICLlrprkuYnopoHngrnvvJrkuLrovr7miJDkuqTmmJPmtLvliqjmiYDmlK/ku5jnmoTotYTmupDmgLvlkozjgIJBIOaQnOmbhuS6pOaYk+S/oeaBr+OAgUMg5LuY5Lit5LuL6LS544CBRCDku5jov53nuqbph5HvvIzpg73lj5HnlJ/lnKjkuqTmmJPov4fnqIvkuK3vvJtCIOeahOS6lOWNgeS4h+WFg+aYr+S4uuW8gOaLk+eUn+S6p+iKseeahO+8jOS4jeaYr+S4uui+vuaIkOS6pOaYk++8jOS4jeWxnuS6juS6pOaYk+aIkOacrOOAguacrOmimOmAieS4jeWxnuS6jueahOS4gOmhueOAgu+8iOecn+mimOadpea6kO+8mjIwMTUg5bm0IDQyNSDogZTogIPvvIkifSwgeyJzIjogIuWFrOWKoeWRmOaYr+aMh+S+neazleWxpeihjOWFrOiBjO+8jOe6s+WFpeWbveWutuihjOaUv+e8luWItuOAgeeUseWbveWutui0ouaUv+i0n+aLheW3pei1hOemj+WIqeeahOW3peS9nOS6uuWRmOOAgiDkuIvliJflsZ7kuo7lhazliqHlkZjnmoTkuIDpobnmmK/vvJoiLCAibyI6IFsi5byg5YWI55Sf5piv5LiA5ZCN5aSn5a2m5pWZ5biI77yM5Zyo6auY5qCh5bel5L2c5bey5pW05pW05LiJ5Y2B5bm0IiwgIuWwj+eOi+aYr+WMuuWPuOazleWxgOS4tOaXtuiBmOeUqOeahOWPuOacuiIsICLmnY7lpKflp5Doh6rku47kuIvlspfku6XlkI7lsLHlnKjkurrkuovljoXlgZrkv53mtIHlkZgiLCAi6ZmI5YWI55Sf57uP6L+H56ue6IGY5oiQ5Li65Lqk6YCa5Y6F55qE5Ymv5Y6F6ZW/Il0sICJhIjogMywgInciOiAi5a6a5LmJ5LiJ6KaB5Lu277ya5L6d5rOV5bGl6KGM5YWs6IGM44CB57qz5YWl5Zu95a626KGM5pS/57yW5Yi244CB55Sx5Zu95a626LSi5pS/6LSf5ouF5bel6LWE56aP5Yip44CC5aSn5a2m5pWZ5biI5piv5LqL5Lia5Y2V5L2N5Lq65ZGY77yM5Li05pe26IGY55So55qE5Y+45py65ZKM5L+d5rSB5ZGY6YO95rKh5pyJ6KGM5pS/57yW5Yi277yM5Y+q5pyJ56ue6IGY5LiK5bKX55qE5Lqk6YCa5Y6F5Ymv5Y6F6ZW/5LiJ6aG55YWo5ZCI44CC77yI55yf6aKY5p2l5rqQ77yaMjAwOCDlubTmsZ/oi4/nnIHogIPvvIkifSwgeyJzIjogIuavlOW+t++8jOaYr+aMh+WwhuiHqueEtueJqeeahOafkOS6m+eJueW+geavlOmZhOS6juS6uuS7rOeahOafkOenjemBk+W+t+aDheaTje+8jOS9v+iHqueEtueJqeeahOiHqueEtuWxnuaAp+S6uuagvOWMlu+8jOS6uueahOmBk+W+t+WTgeaAp+WuouinguWMlu+8jOWFtuWunui0qOaYr+iupOS4uuiHqueEtue+jue+juWcqOWug+aJgOavlOmZhOeahOmBk+W+t+S8pueQhuWTgeagvOOAgiDmoLnmja7ku6XkuIrlrprkuYnvvIzkuIvliJfmsqHmnInljIXlkKvigJzmr5TlvrfigJ3oh6rnhLblrqHnvo7op4LnmoTmmK/vvJoiLCAibyI6IFsi5Lq65Lus5oC75piv5oqK6aOO5YS/5q+U5L2c5Y+55oGv77yM6YKj5LmI56eL5aSp5LiA5a6a5piv5pyA5aSa5oSB5ZaE5oSf44CB5bCP5oCn5oG85Lq655qE5aeR5aiY77yM5aW55LiN",
    "5Y+v55Ci56Oo77yM6Zq+5Lul6K6o5aW9IiwgIueUu+WutumDkeadv+ahpeS7peKAnOWSrOWumumdkuWxseS4jeaUvuadvu+8jOeri+agueWOn+WcqOegtOWyqeS4reOAguWNg+ejqOS4h+WHu+i/mOWdmuWKsu+8jOS7u+WwlOS4nOWNl+ilv+WMl+mjjuKAnei1nue+juWyqeerueeahOWdmumfp+mhveW8uu+8jOmakOWWu+iHquW3seiXkOinhuS/l+ingeeahOWImuWKsumjjumqqCIsICLkvZzogIXlnKjmn5DlsI/or7TkuK3np7DotZ7nlJ/mgKfmt6Hms4rjgIHlronliIblrojlt7HnmoTlsJHlpofigJzlrpvlpoLlhqzmooXvvIzpo47nn6XntKDpn7XvvIzpnJzmmZPlr5Llp7/igJ0iLCAi55+l6ICF6L6+5LqO5LqL55CG6ICM5ZGo5rWB5peg5rue77yM5pyJ5Ly85LqO5rC077yM5pWF55+l6ICF5LmQ5rC077yb5LuB6ICF5a6J5LqO5LmJ55CG6ICM5Y6a6YeN5LiN6L+B77yM5pyJ5Ly85LqO5bGx77yM5pWF5LuB6ICF5LmQ5bGxIl0sICJhIjogMCwgInciOiAi5q+U5b6355qE5YWz6ZSu5piv5oqK6Ieq54S254mp55qE54m55b6B5q+U6ZmE5LqO44CM6YGT5b635oOF5pON44CN44CCQiDlsqnnq7nmr5TliJrlirLpo47pqqjjgIFDIOWGrOaiheavlOa3oeaziuWuieWIhuOAgUQg5bGx5rC05q+U5LuB5LiO5pm655qE5ZOB5qC877yM6YO95piv6YGT5b635ZOB5oCn77ybQSDmiornp4vlpKnmr5TkvZzlpJrmhIHlloTmhJ/nmoTlp5HlqJjvvIzmmK/mgKfmoLzmg4Xnu6rvvIzkuI3mmK/pgZPlvrfmg4Xmk43vvIzmlYXmsqHmnInljIXlkKvmr5TlvrfjgILvvIjnnJ/popjmnaXmupDvvJoyMDE4IOW5tCA0MjEg6IGU6ICD77yJIn0sIHsicyI6ICLpo47miYfvvJrnqbrosIPkuI7vvIgg77yJ5Zyo5YaF5Zyo6YC76L6R5YWz57O75LiK5pyA5Li655u45Ly8IiwgIm8iOiBbIua9nOiJh++8muiIquavjSIsICLpm6jooaPvvJrpm6jkvJ4iLCAi5a6j57q477ya55S16ISRIiwgIuicoeeDm++8mueUteeBryJdLCAiYSI6IDMsICJ3IjogIumjjuaJh+WSjOepuuiwg+mDveaYr+mZjea4qeeUteWZqO+8jOepuuiwg+aYr+mjjuaJh+eahOWNh+e6p+abv+S7o++8m+icoeeDm+WSjOeUteeBr+mDveaYr+eFp+aYjuW3peWFt++8jOeUteeBr+abv+S7o+S6huicoeeDm++8jOWFs+ezu+S4gOiHtOOAgumbqOiho+OAgembqOS8nuaYr+W5tuWIl+S9v+eUqOeahOmYsumbqOeUqOWFt++8jOiwiOS4jeS4iuabv+S7o++8m+a9nOiJh+S4juiIquavjeWKn+iDveS4jeWQjO+8m+Wuo+e6uOaYr+adkOaWmeOAgeeUteiEkeaYr+aVtOacuu+8jOexu+WIq+S4jeWvueetieOAgu+8iOecn+mimOadpea6kO+8mjIwMTQg5bm05bm/5bee5biC6ICD77yJIn0sIHsicyI6ICLonrrkuJ3vvJronrrmr43kuI7vvIgg77yJ5Zyo5YaF5Zyo6YC76L6R5YWz57O75LiK5pyA5Li655u45Ly8IiwgIm8iOiBbIumXqOadv++8mumXqOahhiIsICLlpKnlj7DvvJrlnLDmnb8iLCAi5pe26ZKI77ya6b2/6L2uIiwgIuawtOazpe+8muaymea1hiJdLCAiYSI6IDAsICJ3IjogIuieuuS4neWSjOieuuavjeaYr+mFjeWll+S9v+eUqOOAgeS6kuebuOWSrOWQiOeahOS4gOWvuembtuS7tu+8m+mXqOadv+ijhei/m+mXqOahhu+8jOWQjOagt+aYr+mFjeWll+aIkOWvueeahOWFs+ezu+OAguaXtumSiOS4jum9v+i9ruaYr+S8oOWKqOWFs+ezu++8jOawtOazpeS4jueggua1huaYr+a3t+WQiOadkOaWme+8jOWkqeWPsOS4juWcsOadv+aYr+S4iuS4i+aWueS9jeWFs+ezu++8jOmDveS4jeaYr+mFjeWll+WSrOWQiOOAgu+8iOecn+mimOadpea6kO+8mjIwMTQg5bm05bm/5bee5biC6ICD77yJIn1dfSwgeyJpZCI6ICJMNiIsICJtb2QiOiAi5Yik5pat5o6o55CGIiwgInRpdGxlIjogIumAu+i+keWIpOaWrSDCtyDliqDlvLrliYrlvLHkuI7nv7vor5HmjqjnkIYiLCAibWlucyI6IDUwLCAicmVhbCI6IHRydWUsICJpbnRybyI6IFsi6YC76L6R5Yik5pat5piv5Yik5pat5o6o55CG6YeM5pyA6K6y6KeE5YiZ55qE5LiA5Z2X77yM5YiG5Lik5aSn57G744CC56ys5LiA57G75piv6K666K+B6aKY77ya57uZ5LiA5q616K666K+B77yM6Zeu5LuA5LmI6IO95Yqg5by65a6D44CB5LuA5LmI6IO95YmK5byx5a6D44CC56ys5LqM57G75piv57+76K+R5o6o55CG77ya57uZ5Yeg5p2h6KeE5YiZ5ZKM5LiA5Liq5LqL5a6e77yM6Zeu6IO95o6o5Ye65LuA5LmI44CC5Lik57G76YO95LiN6ZyA6KaB55Sf5rS75bi46K+G77yM5Y+q6ZyA6KaB5oyJ6KeE5YiZ6LWw44CCIiwgIuWFiOiupOivhuiuuuivgeeahOe7k+aehO+8muiuuueCueaYr+S9nOiAheaDs+iuqeS9oOebuOS/oeeahOe7k+iuuu+8jOiuuuaNruaYr+S7luaLv+adpeivgeaYjue7k+iuuueahOeQhueUseOAguiuuuivgeacgOW4uOingeeahOavm+eXheaYr+iuuuaNruWSjOiuuueCueS5i+mXtOe8uuS4gOeOr++8jOaIluiAheaKiuOAjOebuOWFs+OAjeW9k+aIkOS6huOAjOWboOaenOOAjeKAlOKAlOWKoOW8uuWwseaYr+ihpeS4iui/meS4gOeOr++8jOWJiuW8seWwseaYr+aKiui/meS4gOeOr+aLhuaOieOAgiIsICLnv7vor5HmjqjnkIblhYjmioror53lj5jmiJDnrq3lpLTvvJrjgIzlpoLmnpwgQe+8jOmCo+S5iCBC44CN5YaZ5oiQIEHihpJC77yM5oSP5oCd5pivIEEg5oiQ56uL5pe2IEIg5b+F5oiQ56uL77yb5a6D55qE562J5Lu36K+05rOV5piv6YCG5ZCm5ZG96aKY77yaQiDkuI3miJDnq4vvvIzliJkgQSDkuI3miJDnq4vjgILjgIzlj6rmnIkgQ++8jOaJjSBE44CN5pivIETihpJD77yM5Zug5Li6IEMg5piv5b+F6KaB5p2h5Lu277yM5pS+5Zyo566t5aS05ZCO6Z2i44CCIiwgIueureWktOWPquiDvemhuuedgOaOqO+8mkHihpJC77yM5bey55+lIEEg6IO95o6o5Ye6IELvvIzlt7Lnn6XkuI3mmK8gQiDog73mjqjlh7rkuI3mmK8gQe+8m+W3suefpSBCIOS4jeiDveaOqOWHuiBB77yM5bey55+l5LiN5pivIEEg5Lmf5LiN6IO95o6o5Ye65LiN5pivIELjgILov5nkuKTmnaHnuqLnur/orrDniaLvvIznv7vor5HmjqjnkIblsLHnqLPkuobkuIDljYrjgIIiXSwgIm1ldGhvZCI6IFsi6K666K+B6aKY5YWI5a6a5L2N77ya55So5LiA5Y+l6K+d5qCH5Ye66K6654K577yI6YCa5bi45Zyo6aaW5Y+l5oiW5bC+5Y+l77yM5bim44CM5Zug5q2k44CB6K6k5Li644CB6K+05piO44CN562J6K+N77yJ77yM5YaN5qCH5Ye66K665o2u77yM55yL55yL5Lik6ICF6K+055qE5piv5LiN5piv5ZCM5LiA5Lu25LqL44CCIiwgIuaJvue8uuWPo++8muiuuuaNruivtOeahOaYryBBIOamguW/te+8jOiuuueCueivtOeahOaYryBCIOamguW/te+8jOe8uuWPo+WwseWcqCBBIOS4jiBCIOS5i+mXtOOAguWKoOW8uuaJvuaQreahpe+8iOaKiuS4pOiAhei/nui1t+adpe+8ie+8jOWJiuW8seaJvuaLhuahpe+8iOaMh+WHuuS4pOiAheayoeWFs+ezu++8ieOAgiIsICLliYrlvLHov5jmnInkuKTmiorliIDvvJrku5blm6DigJTigJTnjrDosaHlhbblrp7mmK/liKvnmoTljp/lm6DpgKDmiJDnmoTvvJvlm6DmnpzlgJLnva7igJTigJTkuI3mmK8gQSDlr7zoh7QgQu+8jOiAjOaYryBCIOWvvOiHtCBB44CC55yL5Yiw5a6e6aqM5a+55q+U57G76K666K+B77yM5YWI5oOz6L+Z5Lik5oqK5YiA44CCIiwgIuavlOWKm+W6pu+8muebtOaOpemSiOWvuee8uuWPo+eahOmAiemhueWKm+W6puacgOWkp++8m+WPquS4vuS4gOS4pOS4quS4quS+i+eahOOAgeiwiOaEn+WPl+eahOOAgeivnemimOayvui+ueS9huayoeeisOe8uuWPo+eahO+8jOWKm+W6pumDveW8seOAguOAjOacgOiDveWKoOW8uiAvIOacgOiDveWJiuW8seOAjemAieWKm+W6puacgOWkp+eahOmCo+S4quOAgiIsICLnv7vor5HpopjlhYjlhajpg6jor5HmiJDnrq3lpLTlho3mjqjnkIbvvJrmiormr4/mnaHop4TliJnlhpnmiJAgQeKGkkIg55qE5b2i5byP77yM5LqL5a6e5Luj5YWl5ZCO5Y+q6IO96aG65o6o5oiW6YCG5ZCm5o6o77yM6IKv5ZCO44CB5ZCm5YmN5LiA5b6L5LiN5o6o44CCIiwgIuaOqOWHuumimOmAkOmhueS7o+WFpemqjOivge+8mumAiemhuemHjOeahOavj+S4que7k+iuuumDveimgeiDveS7jueureWktOmTvuS4iui1sOmAmu+8jOi1sOS4jemAmuaIlumcgOimgemineWkluWBh+iuvueahOmDveS4jeiDvemAieOAgiJdLCAiZXgiOiB7InMiOiAi5L6L6aKY77ya5p+Q5YWs5Y+46KeE5a6a77ya5aaC5p6c5ZGY5bel5bm05bqm6ICD5qC45LyY56eA77yM5bCx6IO96I635b6X5Ye65Zu95Z+56K6t5py65Lya44CC5bCP5byg5rKh5pyJ6I635b6X5Ye65Zu95Z+56K6t5py65Lya44CC55Sx5q2k5Y+v5Lul5o6o5Ye677yaIiwgIm8iOiBbIuWwj+W8oOW5tOW6puiAg+aguOS8mOengCIsICLlsI/lvKDlubTluqbogIPmoLjkuI3mmK/kvJjnp4AiLCAi5bCP5byg6ICD5qC45LiN5LyY56eA77yM5omA5Lul5rKh5py65LyaIiwgIuaXoOazleWIpOaWreWwj+W8oOeahOiAg+aguOe7k+aenCJdLCAiYSI6IDEsICJ3IjogIuinhOWImeaYr+OAjOS8mOengOKGkuacieacuuS8muOAjeOAguWwj+W8oOayoeacuuS8mu+8jOaYr+WvueeureWktOWQjuS7tueahOWQpuWumu+8jOWPr+S7pemAhuWQpuaOqOWHuuWJjeS7tuS4jeaIkOeri++8muWwj+W8oOiAg+aguOS4jeaYr+S8mOengOOAgkMg5oqK5Zug5p6c6K+05Y+N5LqG77ybQeOAgUQg5LiN5ZCI6YC76L6R44CCIn0sICJleDIiOiB7InMiOiAi5L6L6aKY5LqM77ya56CU56m25Lq65ZGY5Y+R546w77yM5q+P5aSp5Zad5Lik5p2v5ZKW5ZWh55qE5Lq677yM5oKj5p+Q56eN55a+55eF55qE5q+U5L6L5L2O5LqO5LiN5Zad5ZKW5ZWh55qE5Lq644CC5Zug5q2k77yM5Zad5ZKW5ZWh5pyJ5Yqp5LqO6aKE6Ziy6K+l55a+55eF44CC5Lul5LiL5ZOq6aG55aaC5p6c5Li655yf77yM5pyA6IO95Yqg5by65LiK6L+w6K666K+B77yfIiwgIm8iOiBbIuWSluWVoeeahOS7t+agvOi/keW5tOadpemAkOW5tOS4iua2qCIsICLllp3lkpbllaHnmoTkurrmlLblhaXmma7pgY3ovoPpq5giLCAi5Lik57uE5Lq65Zyo5bm06b6E44CB5L2c5oGv44CB6aWu6aOf562J5YW25LuW5pa56Z2i5Z+65pys55u45ZCMIiwgIuW+iOWkmuS6uuWWnOasouWSluWVoeeahOWRs+mBkyJdLCAiYSI6IDIsICJ3IjogIuesrOS4gOatpeaJvuiuuueCueiuuuaNru+8muiuuuaNruaYr+WWneWSluWVoeeahOS6uuaCo+eXheavlOS+i+S9ju+8iOebuOWFs+WFs+ezu++8ie+8jOiuuueCueaYr+WWneWSluWVoeiDvemihOmYsuivpeeXhe+8iOWboOaenOWFs+ezu++8ie+8jOe8uuWPo+WwseaYr+ebuOWFs+S4jeetieS6juWboOaenOOAguesrOS6jOatpemAkOmhueeci++8mkEg6LCI5Lu35qC844CBRCDosIjlj6PlkbPvvIzpg73kuI7lm6Dmnpzml6DlhbPvvJtCIOivtOWWneWSluWVoeeahOS6uuaUtuWFpeabtOmrmO+8jOWPjeiAjOaal+ekuuW3ruW8guWPr+iDveadpeiHquaUtuWFpe+8jOaYr+WJiuW8seaWueWQkeOAgkMg6K+05Lik57uE5Lq65YW25LuW5p2h5Lu25Z+65pys55u45ZCM77yM5o6S6Zmk5LqG5YW25LuW5Zug57Sg55qE5bmy5omw77yM55u45YWz5YWz57O75bCx5pu05Y+v6IO955yf5piv5Zug5p6c77yM5Yqg5by65pyA5pyJ5Yqb77yM6YCJIEPjgIIifSwgInRyYXBzIjogWyLnnIvliLDjgIzmnIDog73liqDlvLogLyDmnIDog73liYrlvLHjgI3vvIzlhYjmjpLmjonml6DlhbPpobnvvIjosIjku7fmoLzjgIHosIjmhJ/lj5fjgIHosIjkuKrkvovmhJ/lj5fnmoTlvoDlvoDml6DlhbPvvInvvIzlho3lnKjliankuIvnmoTph4zmr5TlipvluqbjgIIiLCAi44CM5pyJ5Lqb44CN44CM5aSn5aSa5pWw44CN6L+Z57G76YeP6K+N5Yir5YG35o2i5oiQ44CM5omA5pyJ44CN77yb5o6o5Ye66aKY6YeM5aSa5LiA5a2X44CB5bCR5LiA5a2X6YO95piv5Z2R44CCIiwgIuWKoOW8uumimOmHjOOAjOS4vuS+i+aUr+aMgeOAjeWKm+W6puacgOW8se+8muS4gOS4quS+i+WtkOWPquiDveivtOaYjuWPr+iDve+8jOS4jeiDveivtOaYjuinhOW+i++8m+acieaQreahpemhueaXtuawuOi/nOS8mOWFiOaQreahpeOAgiJdLCAic3VtIjogIuiuuuivgemimOWFiOWIhuiuuueCueiuuuaNruWGjeaJvue8uuWPo++8jOWKoOW8uuaQreahpeOAgeWJiuW8seaLhuahpeaIluS4vuS7luWboO+8m+e/",
    "u+ivkeaOqOeQhuaKiuivneivkeaIkOeureWktO+8jOWPqumhuuaOqOWSjOmAhuWQpuaOqOOAguS4pOexu+mimOmDveWFiOWumuS9jeOAgeWGjeWKqOaJi++8jOS4jemdoOivreaEn+OAgiIsICJxdWl6IjogW3sicyI6ICLnp5HlrablrrbkuIDnm7TlnKjlr7nnj6Dls7Dpobbpg6jnp6/pm6rnmoTljprluqbov5vooYzmtYvph4/noJTnqbbvvIzov4fljrvnlLHkuo7msqHmnInmjqLlnLDpm7fovr7vvIzmtYvph4/noJTnqbbnu5PmnpzlhbfmnInkuI3noa7lrprmgKfvvIzkuIDoiKzorqTkuLrnj6Dls7Dpobbpg6jnp6/pm6rmt7HluqblnKgwLjky5YiwMy4157Gz5LmL6Ze044CC5pyA6L+R77yM5Lit5Zu956CU56m25Lq65ZGY5Zyo54+g5bOw5YyX5Z2h77yM5Yip55So5o6i5Zyw6Zu36L6+5rK/552A5rW35ouUNzAwMOexs+S7peS4iueahOWxseiEiuiuvue9ruS6hjI25Liq5rWL6YeP54K577yM6YCa6L+H6YeH6ZuG5aSn6YeP5pWw5o2u5b6X5Ye657uT6K6677yM54+g5bOw6aG26YOo56ev6Zuq5q+U5Lul5YmN6K6k5Li655qE6KaB5rex5b6X5aSa77yM5bmz5Z2H6L6+OS4157Gz44CCIOS7peS4i+WTqumhueWmguaenOS4uuecn++8jOacgOiDveaUr+aMgeS4iui/sOe7k+iuuj8iLCAibyI6IFsi5o6i5Zyw6Zu36L6+55qE5rWL6YeP57uT5p6c6K+B5piO5LqG54+g5bOw5bGx6ISK55qE5Zyw5b2i55u45a+55bmz5Z2mIiwgIumbhuS4reS6juePoOWzsOWxseiEiueahDI25Liq5rWL6YeP54K55pi+56S677yM5ZCE54K556ev6Zuq5rex5bqm5Z2H5Li6OS4157GzIiwgIuaOouWcsOmbt+i+vuWvueePoOWzsOWMl+Wdoea1t+aLlDcwMDDnsbPku6XkuIrlsbHohIrlj43lpI3mtYvph4/nmoTnu5Pmnpzlj6/pnaAiLCAi6Zuq5ZKM5bKp55+z6KGo6Z2i5beu5byC5b6I5aSn77yM5o6i5Zyw6Zu36L6+5Y+v5YeG56Gu56Gu5a6a6L+Z5Lik56eN54mp6LSo55qE6L6555WMIl0sICJhIjogMywgInciOiAi57uT6K6655qE5Y+v5L+h5bqm5Y+W5Yaz5LqO6Zu36L6+5rWL5Y6a5piv5ZCm6Z2g5b6X5L2P44CCRCDor7TmmI7mjqLlnLDpm7fovr7og73lh4bnoa7noa7lrprpm6rkuI7lsqnnn7PnmoTovrnnlYzvvIzmtYvph4/ljp/nkIblj6/pnaDvvIznm7TmjqXmlK/mjIHnu5PorrrjgIJCIOivtCAyNiDkuKrmtYvngrnmt7HluqblnYfkuLogOS41IOexs++8jOS4juOAjOW5s+WdhyA5LjUg57Gz44CN55qE6KGo6L+w55+b55u+77yM5LiU5rWL55qE5piv5bGx6ISK6ICM6Z2e5bOw6aG277ybQeOAgUMg5LiO56ev6Zuq5Y6a5bqm5peg5YWz44CC6L+Z5pivIDIwMjQg5bm05rKz5Y2X55qE55yf6aKY44CC77yI55yf6aKY5p2l5rqQ77yaMjAyNCDlubTmsrPljZfnnIHogIPvvIkifSwgeyJzIjogIueglOeptuWPkeeOsO+8jOWvueWxheS9j+WcsOmZhOi/keacieiHs+WwkTMwJeeahOWcn+WcsOaYr+WFrOWbreWSjOe7v+WcsOeahOaIkOW5tOS6uuiAjOiogO+8jOS7luS7rOaEn+WIsOWtpOeLrOeahOWHoOeOh+avlOWxheS9j+WcsOmZhOi/kee7v+WcsOmdouenr+S4jei2szEwJeeahOaIkOW5tOS6uuimgeS9jjI2JeOAguWvueS6jueLrOWxheiAheiAjOiogO+8jOWFs+iBlOaAp+eUmuiHs+abtOWkp+KAlOKAlOWcqOe7v+WcsOmdouenr+i+vuWIsOaIlui2hei/hzMwJeeahOWcsOWMuu+8jOS7luS7rOaEn+WIsOWtpOeLrOeahOWPr+iDveaAp+mZjeS9juS6huS4gOWNiuOAgiDku6XkuIvlk6rpobnlpoLmnpzkuLrnnJ/vvIzmnIDog73mlK/mjIHkuIrov7Dop4Lngrk/IiwgIm8iOiBbIui2iuadpei2iuWkmueahOivgeaNruihqOaYju+8jOWtpOeLrOaEn+S4jue9ueaCo+aKkemDgeeXh+eahOmjjumZqeWinuWKoOacieWFsyIsICLln47luILph43mlrDpgKDmnpflj6/og73mnInliqnkuo7pmY3kvY7kuLvop4LorrDlv4blh4/pgIDnlJroh7PmgqPpmL/lsJTojKjmtbfpu5jnl4fnmoTpo47pmakiLCAi5Lul5YmN5rKh5pyJ5a6a5pyf5o6l6Kem6Ieq54S255qE5Lq65Lul5a6J5YWo44CB56ev5p6B5ZKM5Y+v5oyB57ut55qE5pa55byP5a6a5pyf5LiO6Ieq54S25o6l6Kem77yM5bCx5pyJ5biM5pyb57yT6Kej5a2k54us5oSfIiwgIue7v+WcsOmdouenr+Wkp+Wwj+S4juekvuS6pOS6kuWKqOmikeeOh+ato+ebuOWFs++8jOe7j+W4uOS4juS7luS6uuWcqOe7v+WcsOeOr+Wig+S4reS6pOa1geacieWKqeS6juaUueWWhOaDhee7quWSjOa2iOmZpOWtpOeLrOaEnyJdLCAiYSI6IDMsICJ3IjogIuiuuuaNruWPque7meWHuuS6hue7v+WcsOWkmuOAgeWtpOeLrOaEn+S9jueahOebuOWFs+aVsOaNruOAgkQg6KGl5LiK5LqG5Lit6Ze05py65Yi277ya57u/5Zyw5aSa5bim5p2l5pu05aSa56S+5Lqk5LqS5Yqo77yM5Lqk5rWB5pS55ZaE5oOF57uq44CB5raI6Zmk5a2k54us5oSf77yM5oqK55u45YWz5YWz57O76Kej6YeK5oiQ5LqG5Zug5p6c6ZO+5p2h77yM5Yqg5by65pyA5pyJ5Yqb44CCQeOAgUIg6LCI55qE5piv5oqR6YOB44CB6K6w5b+G562J5Yir55qE6K+d6aKY77ybQyDor63msJTlvLHvvIjmnInluIzmnJvvvInvvIzkuZ/msqHmnInmiaPkvY/nu7/lnLDov5nkuKrlj5jph4/jgILvvIjnnJ/popjmnaXmupDvvJoyMDIyIOW5tOays+WMl+ecgeiAg++8iSJ9LCB7InMiOiAi5p+Q5biC5Li65LqG5a6e5pa95paH5YyW5by65biC5oiY55Wl77yM5ZyoMjAwOOW5tOOAgTIwMTDlubTlhYjlkI7lu7rmiJDkuobkuKTkuKrlm77kuabppobvvIwyMDA45bm05bqV5YWx5Yqe55CG5biC5rCR5YCf5Lmm6K+BN+S4h+S9meS4qu+8jOWIsDIwMTDlubTlupXlhbHlip7nkIbluILmsJHlgJ/kuabor4ExM+S9meS4h+S4quOAgjIwMTHlubTvvIzor6XluILlj4jlnKjmlrDljLrlu7rnq4vkuobnrKzkuInkuKrlm77kuabppobvvIzkuo4yMDEy5bm05Yid6JC95oiQ5byA5pS+77yM5oiq5q2iMjAxMuW5tOW6le+8jOWFqOW4guWFseiuoeWKnueQhuW4guawkeWAn+S5puivgTIw5L2Z5LiH5Liq77yM5biC5pS/5bqc55Sx5q2k6K6k5Li677yM6K+l6aG55Li+5o6q5piv5pyJ5a6e5pWI55qE77yM5Zug5Li65Zyo55+t55+t55qENOW5tOmXtO+8jOWFiemhvuWbvuS5pummhueahOW4guawkeWinuWKoOS6hui/keS4pOWAjeOAgiDku6XkuIvlk6rpobnlpoLmnpzkuLrnnJ/vvIzmnIDog73liYrlvLHkuIrov7Dnu5PorrrvvJ8iLCAibyI6IFsi5Zu+5Lmm6aaG6KaB5LiN5pat6LSt572u5paw5Lmm77yM57u05oqk5oiQ5pys5Lmf5b6I6auY77yM6L+Z5Lya5b2x5ZON6K+l5biC5YW25LuW5paH5YyW6K6+5pa95bu66K6+IiwgIuivpeW4guacieS4pOaJgOmrmOetieWtpuagoe+8jOiuuOWkmuWcqOagoeeUn+S5n+WKnueQhuS6hui/mTPkuKrlm77kuabppobnmoTlgJ/kuabor4EiLCAi5b6I5aSa5Yqe55CG5LqG56ys5LiA5Liq5Zu+5Lmm6aaG5YCf5Lmm6K+B55qE5biC5rCR5Y+I5Yqe55CG5LqG5Y+m5aSW5Lik5Liq5Zu+5Lmm6aaG55qE5YCf5Lmm6K+BIiwgIuivpeW4guaWsOWMuuW7uuiuvuWPkeWxlei/hemAn++8jDTlubTpl7TlvojlpJrlpJbmnaXkurrlj6PlpKfph4/mtozlhaXmlrDljLoiXSwgImEiOiAyLCAidyI6ICLmlL/lupznlKjlgJ/kuabor4HmlbDph4/ov5HkuY7nv7vlgI3mnaXorrror4HjgIzlhYnpob7lm77kuabppobnmoTluILmsJHlop7liqDkuobjgI3jgIJDIOaMh+WHuuW+iOWkmuW4guawkeS4gOS4quS6uuWKnuS6huS4ieS4quWbvuS5pummhueahOWAn+S5puivgeKAlOKAlOivgeeahOaVsOmHj+a2qOS6hu+8jOS6uuacquW/hea2qO+8jOiuuuaNruiiq+ebtOaOpeaLhuepv++8jOWJiuW8seacgOW8uuOAgkIg6K+05piO5a2m55Sf5Lmf5Y+X55uK77yM5Y+N6ICM55Wl5bim5pSv5oyB77ybRCDlj6ror7TlpJbmnaXkurrlj6PmtozlhaXvvIzmsqHmnInor7TmmI7kuI7lip7or4HnmoTlhbPns7vjgILvvIjnnJ/popjmnaXmupDvvJoyMDE2IOW5tCA0MjMg6IGU6ICD77yJIn0sIHsicyI6ICLmuLjpmrzkvJrmjqDpo5/pu5Hohbnmu6jpuYLvvIzpu5Hohbnmu6jpuYLog73mjIHnu63po57ooYzmlbDlsI/ml7bjgIIyMOS4lue6qjcw5bm05Luj77yM55Sx5LqO5p2A6Jmr5YmC55qE5L2/55So5ri46Zq855qE5pWw6YeP5YeP5bCR77yM6buR6IW55ruo6bmC5oyB57ut6aOe6KGM55qE5pe26Ze05Y+Y5bCR77yM5LyR5oap5pe26Ze05pu05aSa77yb5Yiw5LqGOTDlubTku6PvvIzmnYDomavliYLlm6Dnm5HnrqHogIzlh4/lsJHvvIzmuLjpmrzlj4jlm57mnaXkuobvvIzpu5Hohbnmu6jpuYLnmoTpo57ooYzooYzkuLrmgaLlpI3lpoLliY3jgILlm6DmraTvvIzmnInliqjnianlrablrrborqTkuLrmmK/lr7nlpKnmlYznmoTmgZDmg6fmlLnlj5jkuobpu5Hohbnmu6jpuYLnmoTpo57ooYzooYzkuLrjgIIg5Lul5LiL5ZOq6aG55aaC5p6c5Li655yf77yM5pyA6IO95Y+N6amz5Yqo54mp5a2m5a6255qE6KeC54K577yfIiwgIm8iOiBbIua4uOmavOeahOaVsOmHj+WPmOWMlui3n+adgOiZq+WJgueahOS9v+eUqOayoeacieWFs+ezuyIsICLmu6XnlKjmnYDomavliYLkvJrkuKXph43lvbHlk43pu5Hohbnmu6jpuYLnmoTpo5/nianpk74iLCAi5ri46Zq85bm25LiN5piv6buR6IW55ruo6bmC5ZSv5LiA55qE5aSp5pWMIiwgIuadgOiZq+WJguS8muWvuem7keiFuea7qOm5gueahOi6q+S9k+acuuiDvemAoOaIkOS8pOWusyJdLCAiYSI6IDMsICJ3IjogIuWKqOeJqeWtpuWutuaKiua7qOm5rOmjnuihjOihjOS4uueahOWPmOWMluW9kuWboOS6juWvueWkqeaVjOeahOaBkOaDp+OAgkQg57uZ5Ye65LqG5LuW5Zug77ya5p2A6Jmr5YmC5pys6Lqr5bCx5Lya5Lyk5a6z5ruo6bms55qE6Lqr5L2T5py66IO94oCU4oCU5ri46Zq855qE5aKe5YeP5oGw5aW95LiO5p2A6Jmr5YmC5ZCM5q2l77yM6aOe6KGM5Y+Y5YyW5a6M5YWo5Y+v6IO95piv5p2A6Jmr5YmC55u05o6l6YCg5oiQ55qE77yM5Zug5p6c6ZO+6KKr5YiH5pat44CCQSDlkKborqTnmoTmmK/muLjpmrzmlbDph4/kuI7mnYDomavliYLnmoTlhbPns7vvvIzmsqHmnInnorDpo57ooYzooYzkuLrnmoTljp/lm6DjgILvvIjnnJ/popjmnaXmupDvvJoyMDIzIOW5tOWxseS4nOecgeiAg++8iSJ9LCB7InMiOiAi6Zeu5oCd5piv5LiA5a625omN5Yib56uL5Lik5bm05bem5Y+z55qE5paH5YW355So5ZOB57G75YWs5Y+477yM5Lqn5ZOB56eN57G76aKR5aSa77yM5pyJ5Lqb6auY56uv5Lqn5ZOB5Lu35qC85LiN6I+y44CC6Zeu5oCd55Sf5Lqn55qE5omA5pyJ5a2m55Sf5paH5YW36YO95piv6K6+6K6h5aWH5ben77yM5YWF5ruh5LqG6Z2S5pil6Imy5b2p44CC5omA5pyJ5YWF5ruh6Z2S5pil6Imy5b2p55qE5paH5YW36YO95b6X5Yiw5LqG5bm/5aSn5Lit5bCP5a2m55Sf55qE5Zac54ix44CC6Zeu5oCd5a2m55Sf5paH5YW36ZSA6YeP5aKe6ZW/6aOe6YCf77yM5YWs5Y+45Zug5q2k5Lmf5Yqg5by65LqG5a+56L+Z5pa56Z2i5Lqn5ZOB55qE56CU5Y+R5LiO55Sf5Lqn44CCIOS7peS4i+WQhOmhuemDveiDveS7jumimOW5sueahOiuuui/sOS4reaOqOWHuu+8jOmZpOS6hu+8miIsICJvIjogWyLpl67mgJ3nlJ/kuqfnmoTmiYDmnInlrabnlJ/mloflhbfpg73lvpfliLDkuobkuK3lsI/lrabnlJ/nmoTllpzniLEiLCAi5omA5pyJ5LiN6KKr5Lit5bCP5a2m55Sf5Zac54ix55qE5a2m55Sf5paH5YW36YO957y65LmP6Z2S5pil6Imy5b2pIiwgIumXruaAneeUn+S6p+eahOS7t+agvOS4jeiPsueahOS6p+WTgeeahOmUgOmHj+eahOWinumVv+mAn+W6puS4jemrmCIsICLpl67mgJ3nlJ/kuqfnmoTkuIDkupvorr7orqHlpYflt6fnmoTkuqflk4HnmoTnoJTlj5HlvpfliLDkuobliqDlvLoiXSwgImEiOiAyLCAidyI6ICLpgJDpobnmjqjvvJrpl67mgJ3lrabnlJ/mloflhbfpg73orr7orqHlpYflt6fkuJTlhYXmu6HpnZLmmKXoibLlvanvvIzogIzlhYXmu6HpnZLmmKXoibLlvannmoTpg73lj5fkuK3lsI/lrabnlJ/llpzniLHvvIxBIOiDveaOqOWHuu+8m+S4jeWPl+WWnOeIseeahOW/hee8uuS5j+mdkuaYpeiJsuW9qe+8iOWQpuWQjuWQpuWJje+8ie+8jEIg6IO95o6o5Ye677yb6ZSA6YeP5aKe6ZW/44CB5YWs5Y+45Yqg5by66L+Z5pa56Z2i56CU5Y+R77yM6K6+6K6h5aWH5ben55qE5Lqn5ZOB",
    "5YyF5ZCr5Zyo5YaF77yMRCDog73mjqjlh7rjgILlj6rmnIkgQ++8mumimOW5suWPquivtOacieS6m+mrmOerr+S6p+WTgeS7t+agvOS4jeiPsu+8jOaOqOS4jeWHuuS7t+agvOS4jeiPsueahOS6p+WTgemUgOmHj+WinumAn+mrmOS9juOAguacrOmimOmAieS4jeiDveaOqOWHuueahOS4gOmhueOAgu+8iOecn+mimOadpea6kO+8mjIwMjEg5bm05YyX5Lqs5biC6ICD77yJIn1dfSwgeyJpZCI6ICJMNyIsICJtb2QiOiAi5pWw6YeP5YWz57O7IiwgInRpdGxlIjogIuaWueeoi+OAgeavlOS+i+S4jue7j+a1juWIqea2piIsICJtaW5zIjogNTAsICJyZWFsIjogdHJ1ZSwgImludHJvIjogWyLmlbDph4/lhbPns7vmmK/lvojlpJrkurrmg7PmlL7lvIPnmoTkuIDlnZfvvIzlhbblrp7lroPnmoTliY3ljYrpg6jliIblsLHmmK/liJ3kuK3nmoTlupTnlKjpopjvvJrkvJrliJfmlrnnqIvjgIHkvJrnrpfmr5TkvovvvIzlsLHog73mi7/kuIvnm7jlvZPkuIDpg6jliIbjgILov5nkuIDor77lhYjmiZPlnLDln7rvvJrorr7mnKrnn6XmlbDjgIHmib7nrYnph4/lhbPns7vjgIHnrpfliKnmtqblkozmr5TkvovvvIzpg73mmK/lkI7pnaLmiYDmnInpopjlnovnmoTpgJrnlKjlt6XlhbfjgIIiLCAi5YWI5oqK5LiJ5Liq5Yip5ram5qaC5b+16K+05riF44CC5oiQ5pys5piv6L+b5Lu377yM5ZSu5Lu35piv5Y2W5Ye65Y6755qE5Lu377yM5Yip5ramID0g5ZSu5Lu3IOKIkiDmiJDmnKzjgILliKnmtqbnjocgPSDliKnmtqYgw7cg5oiQ5pys77yM5rOo5oSP5YiG5q+N5piv5oiQ5pys77yM5LiN5piv5ZSu5Lu34oCU4oCU6L+Z5piv5YWo6K++5pyA5aSn55qE5Z2R77yM5YWI6K6w5L2P5a6D44CC5omT5oqY5piv5oyJ5a6a5Lu35omT77ya5omT5YWr5oqY5bCx5piv5oyJ5a6a5Lu355qEIDgwJSDlh7rllK7jgIIiLCAi5q+U5L6L6Zeu6aKY5YWI55CG6Kej44CM5Lu95pWw44CN77ya55S35aWz5q+UIDPiiLYy77yM5bCx5piv5oqK5YWo5L2T55yL5oiQIDUg5Lu977yM55S355qE5Y2gIDMg5Lu944CC55+l6YGT5oC76YeP6IO95rGC5q+P5Lu977yM55+l6YGT5LiA5Lu96IO95rGC5ZCE6YOo5YiG44CC5b6I5aSa6aKY5LiN5YiX5pa556iL77yM55So5Lu95pWw5Y+j566X5pu05b+r44CCIiwgIuaWueeoi+eahOacrOi0qOaYr+aKiuS4reaWh+e/u+ivkeaIkOaVsOWtpu+8mumimOebrumHjOWHuueOsOOAjOWFseOAgeavlOKApuKApuWkmuOAgeaYr+KApuKApueahOWHoOWAjeOAje+8jOWwseaYr+WcqOWRiuivieS9oOetiemHj+WFs+ezu+WcqOWTqumHjOOAgiJdLCAibWV0aG9kIjogWyLlhYjlrqHpopjlrprmiYDmsYLvvJrpopjnm67pl67ku4DkuYjvvIzlsLHorr7ku4DkuYjkuLogeO+8m+mXruS4pOS4qumHj+aXtuiuvui+g+Wwj+eahOaIluiuvuS4remXtOmHj++8jOWFs+ezu+abtOWuueaYk+WGmeOAgiIsICLpgJDlj6Xnv7vor5HnrYnph4/lhbPns7vvvJrkuIDlj6XkuK3mlofkuIDkuKrlvI/lrZDvvIzjgIxBIOavlCBCIOWkmiA144CN5YaZIEEgPSBCICsgNe+8jOOAjEEg5pivIEIg55qEIDMg5YCN44CN5YaZIEEgPSAzQu+8jOWGmeWujOWGjeajgOafpeacieayoeaciea8j+adoeS7tuOAgiIsICLliKnmtqbpopjlpZfkuInku7blpZfvvJrlhYjmsYLliKnmtqbvvIjllK7ku7cg4oiSIOaIkOacrO+8ie+8jOWGjeaxguWIqea2pueOh++8iOWIqea2piDDtyDmiJDmnKzvvInvvJvmiZPmipjlhYjmiormipjlkI7ku7fnrpflh7rmnaXvvIzmipjlkI7ku7cgPSDlrprku7cgw5cg5oqY5omj44CCIiwgIuavlOS+i+mimOWFiOe7n+S4gOS7veaVsO+8muS4pOS4quavlOacieWFrOWFsemHj+aXtu+8jOWFiOaKiuWFrOWFsemHj+eahOS7veaVsOmFjeaIkOebuOWQjO+8jOWGjeWQiOW5tu+8m+aAu+mHjyDDtyDmgLvku73mlbAgPSDmr4/ku73nmoTlgLzvvIzmmK/moLjlv4PkuIDmraXjgIIiLCAi6Kej5Ye6562U5qGI5YWI6aqM566X77ya5oqKIHgg5Luj5Zue5Y6f6aKY77yM55yL55yL5q+P5Y+l6K+d5piv5ZCm6YO95oiQ56uL77yb5pWw6YeP6aKY55qE6YCJ6aG55b6A5b6A5bCx5piv5Li6566X6ZSZ55qE5Lq65YeG5aSH55qE77yM6aqM566X6IO95oyh5o6J5LiA5Y2K57KX5b+D44CCIiwgIueul+S4jeWKqOaXtueUqOS7o+WFpeazle+8muaKiumAiemhuemAkOS4quS7o+WbnumimOW5sumqjOivge+8jOespuWQiOWFqOmDqOadoeS7tueahOWwseaYr+etlOahiO+8jOaWueeoi+mimOWwpOWFtuWlveeUqOOAgiJdLCAiZXgiOiB7InMiOiAi5L6L6aKY77ya5LiA5Lu26KGj5pyN5oiQ5pysIDUwIOWFg++8jOWUruS7tyA4MCDlhYPvvIzlhbbliKnmtqbnjofmmK/lpJrlsJHvvJ8iLCAibyI6IFsiMzAlIiwgIjM3LjUlIiwgIjYwJSIsICI2Mi41JSJdLCAiYSI6IDIsICJ3IjogIuWIqea2piA9IDgwIOKIkiA1MCA9IDMwIOWFg++8m+WIqea2pueOhyA9IOWIqea2piDDtyDmiJDmnKwgPSAzMCDDtyA1MCA9IDYwJeOAguazqOaEj+WIqea2pueOh+eahOWIhuavjeaYr+aIkOacrOS4jeaYr+WUruS7t++8jOi/meaYr+acgOW4uOingeeahOWdkeOAgiJ9LCAiZXgyIjogeyJzIjogIuS+i+mimOS6jO+8muafkOWVhuWTgei/m+S7tyA4MCDlhYPvvIzmjInlrprku7fmiZPlhavmipjlh7rllK7vvIzku43lj6/ojrfliKkgMjAg5YWD44CC5YiZ6K+l5ZWG5ZOB55qE5a6a5Lu35piv5aSa5bCR5YWD77yfIiwgIm8iOiBbIjEwMCDlhYMiLCAiMTIwIOWFgyIsICIxMjUg5YWDIiwgIjEzMCDlhYMiXSwgImEiOiAyLCAidyI6ICLnrKzkuIDmraXorr7mnKrnn6XmlbDvvJrorr7lrprku7fkuLogeCDlhYPjgILnrKzkuozmraXnv7vor5HmnaHku7bvvJrmiZPlhavmipjnmoTllK7ku7fmmK8gMC44eO+8jOiOt+WIqSAyMCDlhYPlsLHmmK/llK7ku7fmr5TmiJDmnKzlpJogMjDvvIzljbMgMC44eCDiiJIgODAgPSAyMOOAguesrOS4ieatpeino+aWueeoi++8mjAuOHggPSAxMDDvvIx4ID0gMTI144CC56ys5Zub5q2l6aqM566X77yaMTI1IOWFg+aJk+WFq+aKmOaYryAxMDAg5YWD77yM5q+U5oiQ5pysIDgwIOWFg+WkmiAyMCDlhYPvvIzkuI7popjmhI/lkLvlkIjvvIzpgIkgQ+OAguazqOaEj+WIq+aKiiAyMCDlhYPlvZPmiJDliKnmtqbnjofljrvnrpfvvIzpopjnm67nu5nnmoTmmK/liKnmtqbnmoTnu53lr7nph5Hpop3jgIIifSwgInRyYXBzIjogWyLov57nu63mtqjot4zkuI3og73nm7TmjqXliqDlh4/vvJrmtqggMTAlIOWGjea2qCAxMCUg5pivIMOXMS4xw5cxLjEgPSAxLjIx77yM5LiN5pivIDEuMjDjgIIiLCAi5rWT5bqm6aKY5Yqg55uQ5Yqg5rC05pe277yM5YiG5q+N55qE5oC76YeP5Lmf5Zyo5Y+Y77yM5Yir5Y+q5pS55YiG5a2Q44CCIiwgIuWIqea2pueOh+WSjOaKmOaJo+eahOWIhuavjeWIq+S4su+8muWIqea2pueOh+mZpOS7peaIkOacrO+8jOaKmOaJo+S5mOeahOaYr+WumuS7t++8jOS4pOS4qumDveS4jeaYr+WUruS7t+OAgiJdLCAic3VtIjogIuW6lOeUqOmimOWwseaYr+e/u+ivkemimO+8muiuvuacquefpeaVsOOAgemAkOWPpeivkeaIkOaWueeoi+OAgeino+WujOS7o+WbnumqjOeul+OAguWIqea2pumimOWuiOS9j+WIqea2pueOh+eahOWIhuavjeaYr+aIkOacrO+8jOavlOS+i+mimOWuiOS9j+S7veaVsOazle+8jOi/meS4pOWdl+WcsOWfuuaJk+eJou+8jOWQjumdoueahOihjOeoi+OAgeW3peeoi+mDveaYr+WQjOS4gOWll+i3r+OAgiIsICJxdWl6IjogW3sicyI6ICLlsI/pu47ljrvmsLTmnpzlupfkubDniZvmsrnmnpzjgIHngavpvpnmnpzvvIzlkJHogIHmnb/pl67kuobku7fmoLzlkI7vvIzogIHmnb/nmoTnrZTlpI3mmK/igJwy5Liq54mb5rK55p6c44CBM+S4quaWsOmynOeBq+m+meaenOS4gOWFsTMy5YWD77yb54m55Lu354Gr6b6Z5p6cMTDlhYMz5Liq44CC4oCd5bCP6buO5pyA5ZCO5Lmw5LqGNeS4queJm+ayueaenOWSjDjkuKrmlrDpspzngavpvpnmnpzvvIzoirHkuoY4MuWFg++8jOS9huaYr+WbnuWutuWPkeeOsOaciTLkuKrniZvmsrnmnpzlnY/kuobvvIzlpbnotbblm57msLTmnpzlupfopoHmsYLogIHmnb/pgIDmjaLvvIzogIHmnb/nrZTlupTkuobjgILpgqPkuYjvvIzlsI/pu47lj6/ku6XmjaLvvIjCoCDCoCDvvInjgIIiLCAibyI6IFsiM+S4quaWsOmynOeBq+m+meaenOOAgTHkuKrniZvmsrnmnpwiLCAiM+S4queJueS7t+eBq+m+meaenOOAgTHkuKrniZvmsrnmnpwiLCAiMuS4quaWsOmynOeBq+m+meaenOOAgTPkuKrnibnku7fngavpvpnmnpwiLCAiNuS4quaWsOmynOeBq+m+meaenCJdLCAiYSI6IDEsICJ3IjogIuiuvueJm+ayueaenOavj+S4qiB4IOWFg+OAgeaWsOmynOeBq+m+meaenOavj+S4qiB5IOWFg++8mjJ4KzN5PTMy77yMNXgrOHk9ODLvvIzop6PlvpcgeD0xMO+8jHk9NOOAgjIg5Liq5Z2P54mb5rK55p6c5YC8IDIwIOWFg+OAgkEg6ZyAIDPDlzQrMTA9MjIg5YWD77yM6LaF5LqG77ybQiDmmK8gMyDkuKrnibnku7fngavpvpnmnpzvvIgxMCDlhYPvvInliqAgMSDkuKrniZvmsrnmnpzvvIgxMCDlhYPvvInvvIzmraPlpb0gMjAg5YWD77ybQyDmmK8gOCsxMD0xOCDlhYPvvJtEIOaYryAyNCDlhYPjgILvvIjnnJ/popjmnaXmupDvvJoyMDE2IOW5tOW5v+W3nuW4guiAg++8iSJ9LCB7InMiOiAi5Y676LaF5biC6LSt5Lmw5ZWG5ZOB77yM5aaC5p6c6LSt5LmwOeS7tueUsuWVhuWTge+8jDXku7bkuZnllYblk4Hlkowx5Lu25LiZ5ZWG5ZOB5LiA5YWx6ZyA6KaBNzLlhYPjgILlpoLmnpzotK3kubAxM+S7tueUsuWVhuWTge+8jDfku7bkuZnllYblk4Hlkowx5Lu25LiZ5ZWG5ZOB5LiA5YWx6ZyA6KaBODblhYPjgILoi6XnlLLjgIHkuZnjgIHkuJnkuInnp43llYblk4HlkITkubAy5Lu277yM5YWx6ZyA6KaB5aSa5bCR6ZKx77yaIiwgIm8iOiBbIjg4IiwgIjY2IiwgIjU4IiwgIjQ0Il0sICJhIjogMCwgInciOiAi6K6+5LiJ56eN5ZWG5ZOB5Y2V5Lu35Li6IHjjgIF544CBeu+8mjl4KzV5K3o9NzLvvIwxM3grN3krej04NuOAguS4pOW8j+ebuOWHj+W+lyA0eCsyeT0xNO+8jOWNsyAyeCt5PTfjgILlkITkubAgMiDku7blhbHpnIAgMih4K3kreinvvJvnlLHnrKzkuIDlvI8gej03MuKIkjl44oiSNXnvvIzku6PlhaXmlbTnkIblvpcgMTQ04oiSOCgyeCt5KT0xNDTiiJI1Nj04OCDlhYPjgILkuI3lv4XmiorkuInkuKrljZXku7fpgJDkuKrop6Plh7rmnaXjgILvvIjnnJ/popjmnaXmupDvvJoyMDEwIOW5tOa5luWMl+ecgeiAg++8iSJ9LCB7InMiOiAi5p+Q6LaF5biC6ZSA5ZSu4oCc5Y+M5bGC6ZSF4oCd5ZKM4oCc5LiJ5bGC6ZSF4oCd5Lik56eN6JK46ZSF5YWo5aWX77yM5YW25Lit4oCc5Y+M5bGC6ZSF4oCd6ZyA6KaBMuWxgumUhei6q+WSjDHkuKrplIXnm5bvvIzigJzkuInlsYLplIXigJ3pnIDopoEz5bGC6ZSF6Lqr5ZKMMeS4qumUheeblu+8jOW5tuS4lOavj+WNluS4gOS4quKAnOWPjOWxgumUheKAneiOt+WIqTIw5YWD77yM5q+P5Y2W5LiA5Liq4oCc5LiJ5bGC6ZSF4oCd6I635YipMzDlhYPjgILnjrDmnIk35bGC6ZSF6Lqr5ZKMNOS4qumUheebluadpee7hOWQiOKAnOWPjOWxgumUheKAneWSjOKAnOS4ieWxgumUheKAneS4pOenjeiSuOmUheWll+ijhe+8jOmCo+S5iOacgOWkp+iOt+WIqeS4uu+8miIsICJvIjogWyI1MOWFgyIsICI2MOWFgyIsICI3MOWFgyIsICI4MOWFgyJdLCAiYSI6IDIsICJ3IjogIuavj+WxgumUhei6q+aXoOiuuue7hOWPjOWxgumUhei/mOaYr+S4ieWxgumUhe+8jOmDveWvueW6lCAxMCDlhYPliKnmtqbvvIzmiYDku6XlhbPplK7mmK/mioogNyDlsYLplIXouqvlhajpg6jnlKjmjonvvJoyIOS4quWPjOWxgumUhe+8iOeUqCA0IOWxgu+8ieWKoCAxIOS4quS4ieWxgumUhe+8iOeUqCAzIOWxgu+8ie+8jOWFseeUqCAzIOS4qumUheeblu+8jOS4jei2hei/hyA0IOS4quOAguWIqea2piAyMMOXMiszMD03MCDlhYPvvIzkuLrmnIDlpKfjgILvvIjnnJ/popjmnaXmupDvvJoyMDE1IOW5tCA0MjUg6IGU6ICD77yJIn0sIHsicyI6ICLmn5DkuK3lrabosIPmn6XlrabnlJ/lr7nnr67nkIPjgIHotrPnkIPjgIHkuZLkuZPnkIPkuInpobnov5DliqjnmoTlj4LkuI7mg4XlhrXjgILpmo/mnLrmir3lj5bkuoYxNTDlkI3lrabnlJ/vvIzlhbbkuK3mnIk4NuS6uuWW",
    "nOasouaJk+evrueQg++8jDUz5Lq65Zac5qyi6Lii6Laz55CD77yMNzbkurrllpzmrKLmiZPkuZLkuZPnkIPvvJsyNeS6uuS4iemhuei/kOWKqOmDveWWnOasou+8jDIw5Lq65LiJ6aG56L+Q5Yqo6YO95LiN5Zac5qyi44CC6Zeu6L+ZMTUw5ZCN5a2m55Sf5Lit77yM5LuF5Zac5qyi5YW25Lit5Lik6aG56L+Q5Yqo55qE5pyJ5aSa5bCR5Lq677yfIiwgIm8iOiBbIjYwIiwgIjU1IiwgIjQwIiwgIjM1Il0sICJhIjogMywgInciOiAi6K6+5LuF5Zac5qyi5Lik6aG555qE5pyJIHgg5Lq644CC55So5LiJ6ZuG5ZCI5a655pal5YWs5byP77yaODYrNTMrNzbiiJJ44oiSMsOXMjU9MTUw4oiSMjDvvIzop6PlvpcgeD0zNeOAguazqOaEj+S4iemhuemDveWWnOasoueahOS6uuWcqOS4ieS4quaAu+aVsOmHjOiiq+mHjeWkjeaVsOS6hiAzIOasoe+8jOWFrOW8j+S4reimgeWHj+WOuyAyIOWAjeOAgu+8iOecn+mimOadpea6kO+8mjIwMjYg5bm05Zub5bed55yB6ICD77yJIn0sIHsicyI6ICLmsb3ovabku47nlLLlnLDliLDkuZnlnLDnlKjkuoY05bCP5pe277yM5LuO5LmZ5Zyw6L+U5Zue55Sy5Zyw55So5LqGM+Wwj+aXtu+8jOi/lOWbnuaXtueahOmAn+W6puavlOWOu+aXtuW/q+eZvuWIhuS5i+WHoO+8miIsICJvIjogWyIyMCUiLCAiMTguMjYlIiwgIjMzLjMlIiwgIjM2LjQlIl0sICJhIjogMiwgInciOiAi6Lev56iL5LiN5Y+Y77yM6LWL5YC86Lev56iL5Li6IDEy77yINCDlkowgMyDnmoTlhazlgI3mlbDvvInvvJrljrvml7bpgJ/luqYgMTLDtzQ9M++8jOi/lOWbnumAn+W6piAxMsO3Mz0077yM6L+U5Zue5q+U5Y675pe25b+rICg04oiSMynDtzPiiYgzMy4zJeOAguavlOi+g+W/q+aFouimgeeci+mAn+W6puW3ruWNoOWOu+aXtumAn+W6pueahOavlOS+i++8jOS4jeiDveebtOaOpeaLv+aXtumXtOWBmuW3ruOAgu+8iOecn+mimOadpea6kO+8mjIwMTkg5bm05aSp5rSl6YCJ6LCD77yJIn1dfSwgeyJpZCI6ICJMOCIsICJtb2QiOiAi5pWw6YeP5YWz57O7IiwgInRpdGxlIjogIuihjOeoi+OAgeW3peeoi+S4juaOkuWIl+e7hOWQiCIsICJtaW5zIjogNTAsICJyZWFsIjogdHJ1ZSwgImludHJvIjogWyLov5nkuIDor77mmK/kuInkuKrpq5jpopHpopjlnovnmoTlkIjpm4bvvIzlroPku6zlkITmnInkuIDkuKrmoLjlv4PlhazlvI/vvIzorqTlh7rpopjlnovjgIHlpZflr7nlhazlvI/vvIzlsLHop6PlhrPkuobkuIDlpKfljYrjgILooYznqIvvvJrot6/nqIsgPSDpgJ/luqYgw5cg5pe26Ze044CC5bel56iL77ya5bel5L2c5oC76YePID0g5pWI546HIMOXIOaXtumXtOOAguaOkuWIl+e7hOWQiO+8muWFiOWIpOaWreimgeS4jeimgeiusumhuuW6j+OAgiIsICLooYznqIvpopjnmoTpmr7ngrnkuI3lnKjlhazlvI/vvIzlnKjjgIznm7jlr7nov5DliqjjgI3vvJrkuKTkurrnm7jlkJHogIzooYzvvIzpnaDov5HnmoTpgJ/luqbmmK/kuKTkurrpgJ/luqbkuYvlkozvvJvkuIDliY3kuIDlkI7ov73otbbvvIzmi4nov5HnmoTpgJ/luqbmmK/pgJ/luqbkuYvlt67jgILmiorkuKTkuKrkurrlkIjmiJDkuIDkuKrnm7jlr7npgJ/luqbvvIzpopjnm67lsLHlj5jlm57mnIDln7rmnKznmoTlhazlvI/jgIIiLCAi5bel56iL6aKY5pyJ5Liq5LiH6IO95oqA5ben77ya6aKY55uu5Y+q57uZ5a6M5oiQ5pe26Ze044CB5LiN57uZ5oC76YeP5pe277yM6Ieq5bex57uZ5oC76YeP6LWL5YC877yM5LiA6Iis5Y+W5Yeg5Liq5pe26Ze055qE5pyA5bCP5YWs5YCN5pWw77yM5pWI546H56uL5Yi75Y+Y5oiQ5pW05pWw77yM6K6h566X6YeP6aqk6ZmN44CCIiwgIuaOkuWIl+e7hOWQiOWFiOmXruS4gOWPpeivne+8muaNouS4qumhuuW6j+eul+S4jeeul+S4gOenjeaWsOaDheWGte+8n+aOkumYn+OAgee8luWPt+imgeiusumhuuW6j++8jOeUqOaOkuWIl++8m+mAieS6uuOAgemAieeJqeS4jeiusumhuuW6j++8jOeUqOe7hOWQiOOAgumXrua4hei/meS4gOWPpe+8jOWGjemAieWFrOW8j+OAgiJdLCAibWV0aG9kIjogWyLooYznqIvpopjlhYjnlLvnur/mrrXlm77vvJrmiorlh7rlj5HngrnjgIHmlrnlkJHjgIHnm7jpgYfmiJbov73lj4rngrnmoIflh7rmnaXvvIznm7jlkJHnlKjpgJ/luqblkozjgIHlkIzlkJHov73lj4rnlKjpgJ/luqblt67vvIzliJflvI/kuIDmrKHliLDkvY3jgIIiLCAi5b6A6L+U6Zeu6aKY5YiG5byA566X77ya5Y6756iL44CB6L+U56iL55qE6YCf5bqm5ZKM5pe26Ze05YiG5Yir5YiX77yM5pyA5ZCO5YaN5ZCI6K6h77yb5bmz5Z2H6YCf5bqm55So5oC76Lev56iLIMO3IOaAu+aXtumXtO+8jOe7neS4jeebtOaOpeW5s+Wdh+S4pOS4qumAn+W6puOAgiIsICLlt6XnqIvpopjlhYjotYvlgLzmgLvph4/vvJrlj5bljZXni6zlrozmiJDlpKnmlbDnmoTmnIDlsI/lhazlgI3mlbDkvZzmgLvph4/vvIzlkITkurrmlYjnjocgPSDmgLvph48gw7cg5ZCE6Ieq5aSp5pWw77yM5ZCI5L2c5pe26Ze0ID0g5oC76YePIMO3IOaViOeOh+WSjOOAgiIsICLlt6XnqIvkuK3pgJTmnInkurrpgIDlh7rmiJbliqDlhaXml7bvvIzliIbmrrXorqHnrpfvvJrmr4/kuIDmrrXmjInlvZPml7blnKjlnLrnmoTkurrnrpfmlYjnjofvvIzmrrXkuI7mrrXnm7jliqDlh5Hmu6HmgLvph4/jgIIiLCAi5o6S5YiX57uE5ZCI5YWI5a6a6aG65bqP77ya5pyJ5bqP55So5o6S5YiXIEEobixtKe+8jOaXoOW6j+eUqOe7hOWQiCBDKG4sbSnvvJvmg4XlhrXlpI3mnYLml7bvvIzliIbmraXnlKjkuZjms5XjgIHliIbnsbvnlKjliqDms5XjgIIiLCAi5pyJ6ZmQ5Yi25p2h5Lu25YWI5a6J5o6S5Y+X6ZmQ5YWD57Sg77ya5q+U5aaC5p+Q5Lq65b+F6aG756uZ5Lik56uv44CB5Lik54mp5b+F6aG755u46YK777yI5o2G57uR5rOV77yJ44CB5Lik54mp5LiN6IO955u46YK777yI5o+S56m65rOV77yJ77yM5YWI5aSE55CG54m55q6K55qE77yM5Ymp5LiL55qE5YaN6Ieq55Sx5o6S44CCIl0sICJleCI6IHsicyI6ICLkvovpopjvvJrkuIDpobnlt6XnqIvvvIznlLLljZXni6zlgZogNiDlpKnlrozmiJDvvIzkuZnljZXni6zlgZogMyDlpKnlrozmiJDvvIzkuKTkurrlkIjkvZzpnIDopoHlh6DlpKnvvJ8iLCAibyI6IFsiMiDlpKkiLCAiMi41IOWkqSIsICI0IOWkqSIsICI0LjUg5aSpIl0sICJhIjogMCwgInciOiAi5oqK5oC76YeP6K6+5Li6IDbvvJrnlLLmlYjnjocgMe+8jOS5meaViOeOhyAy77yM5ZCI5L2c5q+P5aSp5YGaIDPvvIzpnIDopoEgNiDDtyAzID0gMiDlpKnjgILms6jmhI/lkIjkvZzml7bpl7TkuI3mmK/kuKTkurrml7bpl7TnmoTlubPlnYfmlbDjgIIifSwgImV4MiI6IHsicyI6ICLkvovpopjkuozvvJrnlLLjgIHkuZnkuKTlnLDnm7jot50gMjQwIOWNg+exs++8jOWuoui9puavj+Wwj+aXtuihjCA2MCDljYPnsbPvvIzotKfovabmr4/lsI/ml7booYwgNDAg5Y2D57Gz77yM5Lik6L2m5ZCM5pe25LuO5Lik5Zyw55u45ZCR6ICM6KGM77yM5Yeg5bCP5pe25ZCO55u46YGH77yfIiwgIm8iOiBbIjIg5bCP5pe2IiwgIjIuNCDlsI/ml7YiLCAiMyDlsI/ml7YiLCAiNCDlsI/ml7YiXSwgImEiOiAxLCAidyI6ICLnrKzkuIDmraXorqTpopjlnovvvJrkuKTovabnm7jlkJHogIzooYzmsYLnm7jpgYfml7bpl7TvvIznlKjnm7jlr7npgJ/luqbjgILnrKzkuozmraXnrpfpgJ/luqblkozvvJo2MCArIDQwID0gMTAwIOWNg+exsy/ml7bvvIznm7jlvZPkuo7kuIDovobovabku6UgMTAwIOWNg+exsy/ml7bot5HlrowgMjQwIOWNg+exs+OAguesrOS4ieatpeWll+WFrOW8j++8muaXtumXtCA9IOi3r+eoiyDDtyDpgJ/luqblkowgPSAyNDAgw7cgMTAwID0gMi40IOWwj+aXtu+8jOmAiSBC44CC5rOo5oSP5LiN6KaB5YiG5Yir566X5Lik6L2m5ZCE6LeR5aSa5LmF5YaN5bmz5Z2H77yM55u46YGH6Zeu6aKY55qE6ZKl5YyZ5rC46L+c5piv6YCf5bqm5ZKM44CCIn0sICJ0cmFwcyI6IFsi5bmz5Z2H6YCf5bqm5LiN5piv6YCf5bqm55qE5bmz5Z2H5pWw77ya5b6A6L+U5bmz5Z2H6YCf5bqmID0g5oC76Lev56iLIMO3IOaAu+aXtumXtOOAgiIsICLmpI3moJHpl67popjliIbmuIXkuKTnq6/np43kuI3np43vvJrkuKTnq6/pg73np43vvIzmo7XmlbAgPSDmrrXmlbAgKyAx44CCIiwgIueOr+W9oui3kemBk+WIq+a8j+eul++8muS4pOS6uuWQjOWQkeiAjOihjO+8jOi/veS4iuS4gOasoeetieS6juWkmui3keS4gOaVtOWciO+8m+ebuOWQkeiAjOihjO+8jOebuOmBh+S4gOasoeetieS6juWQiOi3keS4gOaVtOWciOOAgiJdLCAic3VtIjogIuihjOeoi+aKk+ebuOWvuemAn+W6pu+8iOebuOmBh+eUqOWSjOOAgei/veWPiueUqOW3ru+8ie+8jOW3peeoi+WFiOi1i+WAvOaAu+mHj+axguaViOeOh++8jOaOkuWIl+e7hOWQiOWFiOmXrumhuuW6j+OAguS4ieS4qumimOWei+WQhOacieS4gOaKiumSpeWMme+8jOiupOWHuumimOWei+avlOehrOeul+mHjeimgeOAgiIsICJxdWl6IjogW3sicyI6ICLkuIrljYg354K577yMQeOAgULluILlubLpg6jlkIzml7bkuZjovabliY3lvoDnnIHln47lj4Lop4LlrabkuaDvvIzmsb3ovabml7bpgJ/lnYfkuLrmr4/lsI/ml7Y4MOWFrOmHjOOAguS9hueUseS6jueqgeWPkeeKtuWGte+8jELluILlubLpg6jlnKjot6/kuIrlgZznlZnkuoYy5Liq5bCP5pe244CC5pyA57uI77yMQeW4guW5sumDqOS6juW9k+WkqeS4iuWNiDnngrnliLDovr7nnIHln47vvJtC5biC5bmy6YOo5LqO5b2T5aSp5LiL5Y2IM+eCueWIsOi+vuOAguWImeWmguaenOS7jkHluILlh7rlj5HvvIzpgJTnu4/nnIHln47liLDovr5C5biC77yM5oC76Lev56iL5Li677yIwqAgwqAg77yJ5YWs6YeM44CCIiwgIm8iOiBbIjcyMCIsICI2NDAiLCAiMzIwIiwgIjI4MCJdLCAiYSI6IDEsICJ3IjogIkEg5biC5bmy6YOoIDcg54K55Ye65Y+R44CBOSDngrnliLDovr7vvIwyIOWwj+aXtsOXODA9MTYwIOWNg+exs++8m0Ig5biC5bmy6YOoIDcg54K55Ye65Y+R44CBMTUg54K55Yiw6L6+77yM5Lit6YCU5YGc55WZIDIg5bCP5pe277yM5a6e6ZmF6KGM6am2IDYg5bCP5pe2w5c4MD00ODAg5Y2D57Gz44CC57uP55yB5Z+O5LuOIEEg5biC5YiwIEIg5biC5YWxIDE2MCs0ODA9NjQwIOWNg+exs+OAgu+8iOecn+mimOadpea6kO+8mjIwMjEg5bm05bm/5Lic55yB6ICD77yJIn0sIHsicyI6ICLmn5DljZXkvY3ogYzlt6Xpo5/loILpnIDopoHoo4Xkv67vvIzlj6/ku6Xkvb/nlKjnlLLjgIHkuZnjgIHkuJnkuInkuKroo4Xkv67pmJ/vvIznlLLpmJ/ljZXni6zlt6XkvZzpnIAxMOWkqeWujOaIkO+8jOS5memYn+WNleeLrOW3peS9nOmcgDE15aSp5a6M5oiQ77yM5LiZ6Zif5Y2V54us5bel5L2c6ZyAMzDlpKnlrozmiJDjgILnlLLpmJ/oo4Xkv67kuIDlpKnpnIDopoExMjAw5YWD77yM5LmZ6Zif6KOF5L+u5LiA5aSp6ZyA6KaBMTAwMOWFg++8jOS4memYn+ijheS/ruS4gOWkqemcgOimgTgwMOWFg+OAguiLpeivpeWNleS9jeimgeaxguWcqDnlpKnlhoXlrozmiJDoo4Xkv67vvIzliJnor6XljZXkvY3oh7PlsJHpnIDopoHku5jlpJrlsJHlhYPoo4Xkv67otLnvvJ/vvIjkuI3otrPkuIDlpKnmjInkuIDlpKnnrpfvvInvvIjCoCDCoCDvvIkiLCAibyI6IFsiMTIwMDAiLCAiMTI2MDAiLCAiMTUwMDAiLCAiMTg2MDAiXSwgImEiOiAxLCAidyI6ICLlt6XkvZzmgLvph4/otYvkuLogMzDvvJrnlLLmlYjnjocgM+OAgeS5mSAy44CB5LiZIDHjgILmr4/lrozmiJDkuIDkuKrljZXkvY3lt6XkvZzph4/vvIznlLLoirEgNDAwIOWFg+OAgeS5mSA1MDAg5YWD44CB5LiZIDgwMCDlhYPvvIznlLLmnIDliJLnrpfjgILorqnnlLLlubLmu6EgOSDlpKnlrozmiJAgMjfvvIzov5jliakgM++8jOWcqOWFtuS4rSAxIOWkqeivt+S5me+8iDLvvInlkozkuJnvvIgx77yJ5ZCI5L2c6KGl6b2Q44CC5oC76LS555SoIDEyMDDDlzkrMTAwMCs4MDA9MTI2MDAg5YWD44CC77yI55yf6aKY5p2l5rqQ77yaMjAyMCDlubTlsbHkuJzpgInosIPvvIkifSwgeyJzIjogIjcxMjkzNDg1NuaYr+S4gOS4quWMheWQqzHoh7M55q+P5Liq5pWw5a2X5oGw5aW95LiA5qyh55qE5Lmd5L2N5pWw77yM5a6D5YW35pyJ5Lul5LiL54m55b6B77ya5pWw5a2XMeiHszblnKjlhbbkuK3mmK/ku47lsI/liLDlpKfmjpLliJfnmoTvvIzkvYbm",
    "mK/mlbDlrZcx6IezN+S4jeaYr+S7juWwj+WIsOWkp+aOkuWIl+eahOOAguWImeespuWQiOi/meenjeeJueW+geeahOS5neS9jeaVsOWFseacieWkmuWwkeS4qu+8nyIsICJvIjogWyIxMiIsICIzMzYiLCAiNDMyIiwgIjUwNCJdLCAiYSI6IDIsICJ3IjogIuaVsOWtlyAxIOiHsyA2IOeahOebuOWvuemhuuW6j+WbuuWumu+8jOWPquaciSAxIOenjeaOkuazleOAguaKiiA3IOaPkuWFpSA2IOS4quaVsOWtl+W9ouaIkOeahCA3IOS4quepuuS9je+8muiLpeaPkuWcqCA2IOeahOWQjumdou+8jDEg6IezIDcg5bCx5oiQ5Li66YCS5aKe77yM5LiN5ZCI6KaB5rGC77yM5omA5Lul5pyJIDYg56eN77yb5YaN5o+S5YWlIDgg5pyJIDgg5Liq56m65L2N77yM5o+S5YWlIDkg5pyJIDkg5Liq56m65L2N44CC5YWxIDHDlzbDlzjDlzk9NDMyIOS4quOAgu+8iOecn+mimOadpea6kO+8mjIwMjMg5bm05YaF6JKZ5Y+k55yB6ICD77yJIn0sIHsicyI6ICLlnKjkuIDmrKHmir3lpZbmtLvliqjkuK3vvIzopoHmiooxOOS4quWlluWTgeWIhuaIkOaVsOmHj+S4jeetieeahDTku73lkIToh6rmlL7ov5vkuI3lkIznmoTmir3lpZbnrrHjgILliJnkuIDkuKrmir3lpZbnrrHmnIDlpJrlj6/ku6XmlL7vvIjvvInkuKrlpZblk4HjgIIiLCAibyI6IFsiNiIsICI4IiwgIjEyIiwgIjE1Il0sICJhIjogMiwgInciOiAi6KaB6K6p5LiA5Liq5oq95aWW566x5pS+5b6X5pyA5aSa77yM5YW25L2ZIDMg5Liq5bCx6KaB5bC96YeP5bCR44CB5LiU5pWw6YeP5LqS5LiN55u4562J77yM5pyA5bCR5YiG5Yir5pivIDHjgIEy44CBMyDkuKrjgILov5nkuKrnrrHlrZDmnIDlpJrmlL4gMTjiiJIx4oiSMuKIkjM9MTIg5Liq44CC5oqK5YW25L2Z6YeP5Y6L5Yiw5p6B56uv77yM5piv6L+Z57G75pyA5YC86aKY55qE5qCH5YeG5omT5rOV44CC77yI55yf6aKY5p2l5rqQ77yaMjAxNSDlubTlub/kuJznnIHogIPvvIkifSwgeyJzIjogIuafkOS6uuimgeS7jkHluILnu49C5biC5YiwQ+W4gu+8jOS7jkHluILliLBC5biC55qE5YiX6L2m5LuO5pep5LiKOOeCuei1t+avjzMw5YiG6ZKf5LiA54+t77yM5YWo56iL6KGM6am25LiA5bCP5pe277yb5LuOQuW4guWIsEPluILnmoTliJfovabku47ml6nkuIo554K56LW35q+PNDDliIbpkp/kuIDnj63vvIzlhajnqIvooYzpqbYx5bCP5pe2MzDliIbpkp/vvJvlnKhC5biC54Gr6L2m56uZ5o2i5LmY6ZyA55So5pe2MTXliIbpkp/jgILlpoLmnpzmg7PlnKjlh7rlj5HlvZPlpKnkuK3ljYgxMueCueWJjeWIsOi+vkPluILvvIzpl67ku5bmnInlh6Dnp43kuI3lkIznmoTkuZjovabmlrnlvI/vvJoiLCAibyI6IFsiMyIsICIyIiwgIjUiLCAiNCJdLCAiYSI6IDMsICJ3IjogIuS7jiBCIOW4guWHuuWPkeOAgeiDveWcqCAxMiDngrnliY3liLDovr4gQyDluILvvIjovabnqIsgMS41IOWwj+aXtu+8ieeahOWPquaciSA5OjQwIOWSjCAxMDoyMCDkuKTnj63jgILkuZggODowMCDnmoTovaYgOTowMCDliLAgQiDluILvvIzmjaLkuZjlkI4gOToxNSDlsLHnu6rvvIzkuKTnj63pg73og73otbbkuIrvvIwyIOenje+8m+S5mCA4OjMwIOeahOi9piA5OjMwIOWIsO+8jDk6NDUg5bCx57uq77yM5Y+q6IO96LW2IDEwOjIw77yMMSDnp43vvJvkuZggOTowMCDnmoTovaYgMTA6MDAg5Yiw77yMMTA6MTUg5bCx57uq77yM5Lmf6IO96LW2IDEwOjIw77yMMSDnp43jgILlhbEgNCDnp43jgILvvIjnnJ/popjmnaXmupDvvJoyMDE0IOW5tOWxseS4nOecgeiAg++8iSJ9XX0sIHsiaWQiOiAiTDkiLCAibW9kIjogIui1hOaWmeWIhuaekCIsICJ0aXRsZSI6ICLlop7plb/njofkuI7lop7plb/ph48iLCAibWlucyI6IDUwLCAicmVhbCI6IGZhbHNlLCAiZGF0YSI6ICLjgJDmnZDmlpnjgJEyMDIzIOW5tOafkOecgeWcsOWMuueUn+S6p+aAu+WAvO+8iEdEUO+8iTQ2MDAwIOS6v+WFg++8jOWQjOavlOWinumVvyA2LjAl44CC5YW25Lit77ya56ys5LiA5Lqn5LiaIDMwMDAg5Lq/5YWD77yM5aKe6ZW/IDQuMCXvvJvnrKzkuozkuqfkuJogMTkwMDAg5Lq/5YWD77yM5aKe6ZW/IDYuNSXvvJvnrKzkuInkuqfkuJogMjQwMDAg5Lq/5YWD77yM5aKe6ZW/IDUuOCXjgIIiLCAiaW50cm8iOiBbIui1hOaWmeWIhuaekOaYr+ihjOa1i+mHjOacgOiDvemdoOe7g+S5oOaPkOWIhueahOS4gOWdl++8muWFrOW8j+S4jeWkmu+8jOmavuWcqOivu+aVsOW/q+OAgeeul+W+l+W3p+OAgui/meS4gOivvuWFiOaJk+acgOaguOW/g+eahOWcsOWfuuKAlOKAlOeOsOacn+OAgeWfuuacn+OAgeWinumVv+mHj+OAgeWinumVv+eOh+Wbm+S4qumHj+eahOS6kuebuOaNoueul++8jOWQjumdouaJgOaciei1hOaWmemimOmDveW7uueri+WcqOi/meWbm+S4qumHj+S4iuOAgiIsICLnlKjkuIDkuKrnlJ/mtLvkvovlrZDor7TmuIXlm5vkuKrph4/vvJrljrvlubTlt6XotYQgODAwMCDlhYPvvIjln7rmnJ/ph4/vvIzlsLHmmK/mr5TovoPnmoTotbfngrnvvInvvIzku4rlubQgODgwMCDlhYPvvIjnjrDmnJ/ph4/vvInvvIzlpJrkuoYgODAwIOWFg++8iOWinumVv+mHj++8ie+8jOa2qOW5hSA4MDAgw7cgODAwMCA9IDEwJe+8iOWinumVv+eOh++8ieOAguS7u+S9lei1hOaWmemimO+8jOWFiOaKiuadkOaWmemHjOeahOaVsOWvueWPt+WFpeW6p+aIkOi/meWbm+S4qumHj++8jOWGjeWGs+WumueUqOWTquS4quWFrOW8j+OAgiIsICLogIPor5Xph4zmnIDluLjop4HnmoTkuInnp43pl67ms5XvvJrnu5nnjrDmnJ/lkozlop7plb/njofvvIzmsYLln7rmnJ/vvIjlvoDlm57mjqjkuIDlubTvvInvvJvnu5nnjrDmnJ/lkozlop7plb/njofvvIzmsYLlop7plb/ph4/vvIjlpJrlh7rmnaXnmoTpgqPpg6jliIbvvInvvJvnu5nkuKTkuKrnjrDmnJ/lkozlkIToh6rlop7pgJ/vvIzmr5TovoPlop7plb/ph4/lpKflsI/jgILov5nkuIDor77lsLHmmK/miorov5nkuInnp43pl67ms5Xnu4Pnhp/jgIIiLCAi5YWI5o+Q6YaS5LiA5Liq6LSv56m/5YWo5qih5Z2X55qE57qq5b6L77ya5aKe6ZW/546H55qE5YiG5q+N5rC46L+c5piv5Z+65pyf44CC5Yeh5piv5ou/546w5pyf55u05o6l5LmY5aKe6ZW/546H55qE77yM6YO95piv5Zyo57uZ6ZSZ6K+v6YCJ6aG56YCB5YiG44CCIl0sICJtZXRob2QiOiBbIuWFiOWvueWPt+WFpeW6p++8muivu+WIsOavj+S4quaVsOaNru+8jOWFiOWIpOaWreWug+aYr+eOsOacn+i/mOaYr+Wfuuacn+OAgeaYr+mHj+i/mOaYr+eOh++8jOW/g+mHjOagh+a4healmu+8jOWGjeWKqOeslOiuoeeul+OAgiIsICLmsYLln7rmnJ/nlKjpmaTms5XvvJrln7rmnJ8gPSDnjrDmnJ8gw7fvvIgxICsg5aKe6ZW/546H77yJ77yb5LiL6ZmN5pe25pivIMO377yIMSDiiJIg5LiL6ZmN546H77yJ44CC5pa55ZCR6K6w54mi77ya5b6A6L+H5Y675o6o55So6Zmk77yM5b6A5bCG5p2l5o6o55So5LmY44CCIiwgIuaxguWinumVv+mHj+eUqOWFrOW8j++8muWinumVv+mHjyA9IOeOsOacnyDDlyByIMO377yIMSArIHLvvInjgIJyIOaYr+W4uOingeWIhuaVsOaXtuWFiOaNoueul++8iDEwJSA9IDEvMTDvvIzlop7plb/ph4/lsLHmmK/njrDmnJ/nmoQgMS8xMe+8ie+8jOiDveWPo+eul+e7neS4jeWIl+erluW8j+OAgiIsICLmr5TovoPlop7plb/ph4/nnIvkuKTlpLTvvJrlop7plb/ph4/nuqbnrYnkuo7njrDmnJ8gw5cg5aKe6ZW/546H77yM546w5pyf5aSn5LiU5aKe6YCf5LiN5L2O55qE77yM5aKe6ZW/6YeP6YCa5bi45pu05aSn77yb5Lik6ICF5LiA5Liq5aSn5LiA5Liq5bCP77yM5YaN5Yqo5omL5Lyw566X44CCIiwgIuS8sOeul+WFiOeci+mAiemhue+8mumAiemhuemmluS9jeS4jeWQjO+8jOebtOaOpeS8sOWIsOmmluS9je+8m+mmluS9jeebuOWQjOWGjeWkmueul+S4gOS9jeOAgui1hOaWmeWIhuaekOaLvOeahOaYr+mAn+W6pu+8jOS4jeaYr+eyvuW6puOAgiJdLCAiZXgiOiB7InMiOiAi5L6L6aKY77ya5p+Q5biCIDIwMjMg5bm06LSi5pS/5pS25YWlIDg1MCDkur/lhYPvvIzlkIzmr5Tlop7plb8gNi4yNSXjgILor6XluIIgMjAyMiDlubTotKLmlL/mlLblhaXnuqbkuLrlpJrlsJHkur/lhYPvvJ8iLCAibyI6IFsiNzgwIOS6v+WFgyIsICI4MDAg5Lq/5YWDIiwgIjgyMCDkur/lhYMiLCAiOTAwIOS6v+WFgyJdLCAiYSI6IDEsICJ3IjogIuWfuuacnyA9IOeOsOacnyDDtyAoMSArIHIpID0gODUwIMO3IDEuMDYyNSA9IDgwMCDkur/lhYPjgII2LjI1JSDmgbDlpb3mmK8gMS8xNu+8jDg1MCDDtyAoMTcvMTYpID0gODUwIMOXIDE2LzE3ID0gODAw77yM6IO95Y+j566X5bCx5Yir56Gs6Zmk44CCIn0sICJleDIiOiB7InMiOiAi5L6L6aKY5LqM77ya5p+Q5LyB5LiaIDIwMjMg5bm05Yip5ramIDU1MCDkuIflhYPvvIzlkIzmr5Tlop7plb8gMTAl44CC6K+l5LyB5LiaIDIwMjIg5bm05Yip5ram5piv5aSa5bCR5LiH5YWD77yfIiwgIm8iOiBbIjQ5NSDkuIflhYMiLCAiNTAwIOS4h+WFgyIsICI1MDUg5LiH5YWDIiwgIjYwNSDkuIflhYMiXSwgImEiOiAxLCAidyI6ICLnrKzkuIDmraXlr7nlj7flhaXluqfvvJo1NTAg5LiH5piv546w5pyf6YeP77yMMTAlIOaYr+WinumVv+eOh++8jOaxgueahOaYr+Wfuuacn+mHj+OAguesrOS6jOatpeWll+WFrOW8j++8muWfuuacnyA9IOeOsOacnyDDt++8iDEgKyBy77yJPSA1NTAgw7cgMS4xID0gNTAwIOS4h+WFg+OAguesrOS4ieatpeW3p+eul++8muWinumVvyAxMCUg55u45b2T5LqO546w5pyf5piv5Z+65pyf55qEIDExLzEw77yM5Z+65pyf5bCx5piv546w5pyf55qEIDEwLzEx77yMNTUwIMOXIDEwLzExID0gNTAw77yM6IO957qm5YiG5bCx5Yir56Gs6Zmk44CC6YCJ6aG56YeMIDYwNSDmmK/lj43nnYDkuZggMS4xIOeahOe7k+aenO+8jOaYr+e7meW8hOWPjeaWueWQkeeahOS6uuWHhuWkh+eahOOAgumAiSBC44CCIn0sICJ0cmFwcyI6IFsi5rGC5aKe6ZW/6YeP5pe25Yir5ou/546w5pyf55u05o6l5LmY5aKe6ZW/546H4oCU4oCU6YKj5piv5ou/546w5pyf5b2T5Z+65pyf77yM5piv6LWE5paZ5YiG5p6Q56ys5LiA5aSn5Z2R44CCIiwgIumAiemhueW3rui3neWkp+aXtueUqOS8sOeul++8muWFiOeci+mmluS9jeaVsOWtl+WSjOmHj+e6p++8jOWIq+S4gOS4iuadpeWwseeyvueul+OAgiIsICLjgIzlop7plb/kuoblh6DlgI3jgI3lkozjgIzmmK/lh6DlgI3jgI3lt67kuIDkuKogMe+8muWinumVvyAyIOWAjeetieS6juWPmOaIkOWOn+adpeeahCAzIOWAje+8jOivu+mimOaXtuWFiOaKiui/meWPpeivnee/u+ivkeaIkOWAjeaVsOWGjeeul+OAgiJdLCAic3VtIjogIui1hOaWmeWIhuaekOWFiOWIhua4heeOsOacn+OAgeWfuuacn+OAgeWinumVv+mHj+OAgeWinumVv+eOh++8muW+gOi/h+WOu+aOqOeUqOmZpOazle+8jOaxguWinumVv+mHj+eUqOeOsOacnyDDlyByIMO377yIMSArIHLvvInvvIzlop7plb/njofnmoTliIbmr43msLjov5zmmK/ln7rmnJ/jgILlm5vkuKrph4/lr7nlj7flhaXluqfvvIzlhazlvI/oh6rnhLblsLHpgInlr7nkuobjgIIiLCAicXVpeiI6IFt7InMiOiAiMjAyMiDlubTor6XnnIEgR0RQIOe6puS4uuWkmuWwkeS4h+S6v+WFg++8nyIsICJvIjogWyI0LjA1IOS4h+S6v+WFgyIsICI0LjI1IOS4h+S6v+WFgyIsICI0LjM0IOS4h+S6v+WFgyIsICI0LjUyIOS4h+S6v+WFgyJdLCAiYSI6IDIsICJ3IjogIuWfuuacnyA9IDQ2MDAwIMO3IDEuMDYg4omIIDQzMzk2IOS6v+WFgyDiiYggNC4zNCDkuIfkur/lhYPjgIIifSwgeyJzIjogIjIwMjMg5bm056ys5LqM5Lqn5Lia5q+UIDIwMjIg5bm05aKe5Yqg57qm5aSa5bCR5Lq/5YWD77yfIiwgIm8iOiBbIjEwNTAg5Lq/5YWDIiwgIjExNjAg5Lq/5YWDIiwgIjEyMzUg5Lq/5YWDIiwgIjEzNDAg5Lq/5YWDIl0sICJhIjogMSwgInciOiAi5aKe6ZW/6YePID0g546w5pyfIMOXIHIgw7cgKDEgKyByKSA9IDE5MDAwIMOXIDYuNSUgw7cgMS4wNjUg4omIIDExNjAg5Lq/5YWD44CCMTIzNSDmmK8gMTkwMDAgw5cgNi41JSDnmoTnu5PmnpzvvIzplJnlnKjmi7/njrDmnJ/lvZPln7rmnJ/jgIIifSwgeyJzIjogIjIwMjMg5bm05LiJ5Liq5Lqn5Lia5Lit77yM5aKe6ZW/6YeP5pyA5aSn55qE5piv77yaIiwgIm8iOiBbIuesrOS4gOS6p+S4miIsICLnrKzkuozkuqfkuJoiLCAi56ys",
    "5LiJ5Lqn5LiaIiwgIuaXoOazleavlOi+gyJdLCAiYSI6IDIsICJ3IjogIuS8sOeul+WinumVv+mHjyDiiYgg546w5pyfIMOXIHLDtygxK3Ip77ya56ys5LiA5Lqn5Lia57qmIDExNSDkur/lhYPvvIznrKzkuozkuqfkuJrnuqYgMTE2MCDkur/lhYPvvIznrKzkuInkuqfkuJrnuqYgMjQwMDAgw5cgNS44JSDDtyAxLjA1OCDiiYggMTMxNiDkur/lhYPjgILnrKzkuInkuqfkuJrnjrDmnJ/mnIDlpKfjgIHlop7pgJ/kuZ/kuI3kvY7vvIzlop7plb/ph4/mnIDlpKfjgILlj6rnnIvlop7pgJ/kvJror6/pgInnrKzkuozkuqfkuJrjgIIifSwgeyJzIjogIuiLpSAyMDI0IOW5tOesrOS4ieS6p+S4muS/neaMgSA1LjglIOeahOWinumAn++8jDIwMjQg5bm056ys5LiJ5Lqn5Lia5Lqn5YC857qm5Li65aSa5bCR5Lq/5YWD77yfIiwgIm8iOiBbIjI0NjAwIOS6v+WFgyIsICIyNTAwMCDkur/lhYMiLCAiMjUyMDAg5Lq/5YWDIiwgIjI1MzkyIOS6v+WFgyJdLCAiYSI6IDMsICJ3IjogIuS4i+S4gOacnyA9IOeOsOacnyDDlyAoMSArIHIpID0gMjQwMDAgw5cgMS4wNTggPSAyNTM5MiDkur/lhYPjgIIifSwgeyJzIjogIjIwMjIg5bm056ys5LqM5Lqn5Lia5Y2g6K+l55yBIEdEUCDnmoTmr5Tph43nuqbkuLrvvJoiLCAibyI6IFsiMzkuNSUiLCAiNDEuMSUiLCAiNDEuMyUiLCAiNDMuMCUiXSwgImEiOiAxLCAidyI6ICLln7rmnJ/nrKzkuozkuqfkuJogPSAxOTAwMCDDtyAxLjA2NSDiiYggMTc4NDAg5Lq/5YWD77yb5Z+65pyfIEdEUCDiiYggNDMzOTYg5Lq/5YWD77yb5q+U6YeNIOKJiCAxNzg0MCDDtyA0MzM5NiDiiYggNDEuMSXjgII0MS4zJSDmmK8gMjAyMyDlubTnmoTnjrDmnJ/mr5Tph43vvIgxOTAwMCDDtyA0NjAwMO+8ie+8jOaYr+acrOmimOacgOWkp+eahOWdkeOAgiJ9XX0sIHsiaWQiOiAiTDEwIiwgIm1vZCI6ICLotYTmlpnliIbmnpAiLCAidGl0bGUiOiAi5q+U6YeN44CB5bmz5Z2H5pWw5LiO5YCN5pWwIiwgIm1pbnMiOiA1MCwgInJlYWwiOiBmYWxzZSwgImRhdGEiOiAi44CQ5p2Q5paZ44CR5p+Q5biCIDIwMjMg5bm06L+b5Ye65Y+j5oC76aKdIDgwMDAg5Lq/5YWD77yM5YW25Lit5Ye65Y+jIDQ2MDAg5Lq/5YWD77yM5ZCM5q+U5aKe6ZW/IDgl77yb6L+b5Y+jIDM0MDAg5Lq/5YWD77yM5ZCM5q+U5aKe6ZW/IDIl44CCIiwgImludHJvIjogWyLov5nkuIDor77mmK/kuInkuKrkurLmiJrmpoLlv7XvvJrmr5Tph43mmK/pg6jliIbljaDmlbTkvZPnmoTmr5TkvovvvIzlubPlnYfmlbDmmK/mgLvph4/lubPmkYrliLDmr4/ku73vvIzlgI3mlbDmmK/kuKTkuKrph4/nm7jpmaTnmoTllYbjgILlroPku6znmoTlhbHlkIzngrnmmK/pg73nprvkuI3lvIDpmaTms5XvvIzljLrliKvlj6rlnKjosIHpmaTku6XosIHjgIIiLCAi5YWI6K+05q+U6YeN77ya5Ye65Y+j6aKd5Y2g6L+b5Ye65Y+j5oC76aKd55qE5q+U6YeN77yM5bCx5piv5Ye65Y+j6aKdIMO3IOi/m+WHuuWPo+aAu+mineOAguWIpOaWreavlOmHjeavlOWOu+W5tOWNh+i/mOaYr+mZje+8jOacieS4quS4jeeUqOeul+eahOeqjemXqO+8muWPqueci+WinumAn+KAlOKAlOmDqOWIhueahOWinumAn+avlOaVtOS9k+W/q++8jOavlOmHjeWwseWNh++8m+avlOaVtOS9k+aFou+8jOavlOmHjeWwsemZjeOAgiIsICLlubPlnYfmlbDopoHliIbmuIXliIblrZDliIbmr43vvJrkurrlnYfmlLblhaUgPSDmgLvmlLblhaUgw7cg5Lq65pWw77yM5Lqp5LqnID0g5oC75Lqn6YePIMO3IOS6qeaVsOOAgumimOebrumXruW5s+Wdh+aVsOeahOWinumAn+aXtu+8jOWQjOagt+eci+WIhuWtkOWSjOWIhuavjeiwgea2qOW+l+W/q+OAgiIsICLlgI3mlbDmnIDlrrnmmJPmoL3lnKjor63oqIDkuIrvvJrjgIxBIOaYryBCIOeahCAzIOWAjeOAjeaYryBBID0gM0LvvJvjgIxBIOavlCBCIOWkmiAyIOWAjeOAjeS5n+aYryBBID0gM0LjgILlpJrlh6DlgI3opoHliqAgMe+8jOaYr+WHoOWAjeebtOaOpemZpO+8jOivu+mimOaXtuWFiOaKiui/meWPpeivnee/u+ivkeWvueOAgiJdLCAibWV0aG9kIjogWyLmr5Tph43popjlhYjorqTpg6jliIblkozmlbTkvZPvvJrosIHljaDosIHnmoTmr5Tph43vvIzosIHlsLHmmK/liIblrZDjgIHosIHlsLHmmK/liIbmr43vvIzorqTlj43kuobmlbTpopjnmobplJnjgIIiLCAi5Yik5pat5q+U6YeN5Y2H6ZmN5Y+q55yL5aKe6YCf77ya6YOo5YiG5aKe6YCf5aSn5LqO5pW05L2T5aKe6YCf5YiZ5Y2H44CB5bCP5LqO5YiZ6ZmN77yM5LiN55So5oqK5q+U6YeN566X5Ye65p2l77yM6IO955yB5LiA5Y2K5pe26Ze044CCIiwgIuaxguWfuuacn+avlOmHjeS4pOatpei1sO+8mumDqOWIhuWSjOaVtOS9k+WFiOWQhOiHqui/mOWOn+aIkOWfuuacn++8iOWQhOmZpOS7peiHquW3seeahCAxICsg5aKe6YCf77yJ77yM5YaN55u46Zmk77yM5Y+q6L+Y5Y6f5LiA5Liq5piv5bi46KeB6ZSZ5rOV44CCIiwgIueZvuWIhueCueWNleeLrOiusOi0pu+8muavlOmHjeS7jiA0MCUg5YiwIDQyJe+8jOaYr+S4iuWNhyAyIOS4queZvuWIhueCue+8m+mXruS4iuWNh+S6hueZvuWIhuS5i+WHoO+8jOaJjeaYryAyIMO3IDQwID0gNSXvvIzkuKTnp43pl67ms5XnrZTmoYjlrozlhajkuI3lkIzjgIIiLCAi5bmz5Z2H5pWw6aKY5YWI6L+Y5Y6f5oC76YeP77ya5bey55+l5bmz5Z2H5pWw5ZKM5Lu95pWw77yM5YWI5LmY5Ye65oC76YeP77yM5YaN5aKe5YeP44CB5YaN5bmz5pGK77yM5q+U6YCQ5Liq5YeR5pWw56iz5b6X5aSa44CCIiwgIuWAjeaVsOmimOWFiOe/u+ivke+8muaKiuOAjOaYr+WHoOWAjeOAgeWkmuWHoOWAjeOAgee/u+WHoOeVquOAjee7n+S4gOe/u+ivkeaIkCBBIMO3IEIg562J5LqO5Yeg77yM5YaN5a+554Wn6YCJ6aG544CC57+75LiA55Wq5piv5Y+Y5oiQIDIg5YCN77yM57+75Lik55Wq5pivIDQg5YCN44CCIl0sICJleCI6IHsicyI6ICLkvovpopjvvJrmn5DmoKHku4rlubTmi5vnlJ8gMTIwMCDkurrvvIzlhbbkuK3lpbPnlJ8gNTQwIOS6uuOAguWls+eUn+WNoOaLm+eUn+aAu+aVsOeahOavlOmHjeaYr+WkmuWwke+8nyIsICJvIjogWyI0MCUiLCAiNDUlIiwgIjUwJSIsICI1NSUiXSwgImEiOiAxLCAidyI6ICLmr5Tph40gPSA1NDAgw7cgMTIwMCA9IDQ1JeOAgui1hOaWmeWIhuaekOeahOavlOmHjemimOWFiOaKiumDqOWIhuWSjOaVtOS9k+iupOWHhu+8jOWGjeWBmumZpOazleOAgiJ9LCAiZXgyIjogeyJzIjogIuS+i+mimOS6jO+8muafkOi9pumXtOWJjSA1IOWkqeW5s+Wdh+avj+WkqeeUn+S6pyA4MCDku7bpm7bku7bvvIznrKwgNiDlpKnnlJ/kuqfkuoYgMTEwIOS7tuOAgui/mSA2IOWkqeW5s+Wdh+avj+WkqeeUn+S6p+WkmuWwkeS7tu+8nyIsICJvIjogWyI4MCDku7YiLCAiODMg5Lu2IiwgIjg1IOS7tiIsICI5MCDku7YiXSwgImEiOiAyLCAidyI6ICLnrKzkuIDmraXov5jljp/mgLvph4/vvJrliY0gNSDlpKnmgLvph48gPSA4MCDDlyA1ID0gNDAwIOS7tuOAguesrOS6jOatpeWQiOW5tuWGjeW5s+aRiu+8mu+8iDQwMCArIDExMO+8icO3IDYgPSA1MTAgw7cgNiA9IDg1IOS7tu+8jOmAiSBD44CC5rOo5oSP5LiN6IO95oqKIDgwIOWSjCAxMTAg55u05o6l5bmz5Z2H5oiQIDk14oCU4oCU5YmNIDUg5aSp55qE5bmz5Z2H5pWw6IOM5ZCO5pivIDUg5aSp55qE5YiG6YeP77yM5p2D6YeN5LiN5LiA5qC344CC5Yeh5piv5ZCI5bm25bmz5Z2H5pWw77yM5YWI6L+Y5Y6f5ZCE6Ieq5oC76YeP5YaN55u45Yqg44CCIn0sICJ0cmFwcyI6IFsi5q+U6YeN5Y+Y5YyW55qE55m+5YiG54K55ZKM55m+5YiG5pWw5piv5Lik5Zue5LqL77ya5LuOIDQwJSDliLAgNDIlIOaYr+S4iuWNhyAyIOS4queZvuWIhueCue+8jOS4jeaYr+S4iuWNhyAyJeOAgiIsICLmsYLln7rmnJ/mr5Tph43ml7bvvIzpg6jliIblkozmlbTkvZPpg73opoHlhYjpmaTku6XlkIToh6rnmoQgKDEgKyDlop7pgJ8p77yM5LiN6IO95Y+q6L+Y5Y6f5LiA6YOo5YiG44CCIiwgIuW5s+Wdh+aVsOeahOWIhuavjeWIq+iupOmUme+8muS6uuWdh+eci+S6uuaVsOOAgeS6qeS6p+eci+S6qeaVsOOAgei9puWdh+eci+i9pui+huaVsO+8jOadkOaWmemHjOe7meeahOaAu+aVsOS4jeS4gOWumuaYr+WIhuavjeOAgiJdLCAic3VtIjogIuavlOmHjeOAgeW5s+Wdh+aVsOOAgeWAjeaVsOmDveaYr+mZpOazle+8jOWFs+mUruaYr+iupOWHhuiwgemZpOS7peiwgeOAguavlOmHjeWNh+mZjeeci+WinumAn++8jOWfuuacn+avlOmHjeS4pOi+uemDvei/mOWOn++8jOW5s+Wdh+aVsOWFiOi/mOWOn+aAu+mHj++8jOWAjeaVsOWFiOaKiuOAjOWkmuWHoOWAjeOAjee/u+ivkeaIkOOAjOaYr+WHoOWAjeOAjeOAgiIsICJxdWl6IjogW3sicyI6ICIyMDIzIOW5tOivpeW4guWHuuWPo+mineWNoOi/m+WHuuWPo+aAu+mineeahOavlOmHjeS4uu+8miIsICJvIjogWyI0Mi41JSIsICI1NSUiLCAiNTcuNSUiLCAiNjAlIl0sICJhIjogMiwgInciOiAi5q+U6YeNID0gNDYwMCDDtyA4MDAwID0gNTcuNSXjgII0Mi41JSDmmK/ov5vlj6PnmoTmr5Tph43jgIIifSwgeyJzIjogIuS4jiAyMDIyIOW5tOebuOavlO+8jDIwMjMg5bm06K+l5biC5Ye65Y+j6aKd5Y2g6L+b5Ye65Y+j5oC76aKd55qE5q+U6YeN5piv5Y2H6L+Y5piv6ZmN77yfIiwgIm8iOiBbIuS4iuWNhyIsICLkuIvpmY0iLCAi5LiN5Y+YIiwgIuaXoOazleWIpOaWrSJdLCAiYSI6IDAsICJ3IjogIuaVtOS9k+WinumAn+aYr+WHuuWPoyA4JSDkuI7ov5vlj6MgMiUg55qE5Yqg5p2D77yM5b+F54S25ZyoIDIlIOS4jiA4JSDkuYvpl7TvvIzlsI/kuo7lh7rlj6PnmoQgOCXjgILpg6jliIblop7pgJ/lpKfkuo7mlbTkvZPlop7pgJ/vvIzmr5Tph43kuIrljYfjgIIifSwgeyJzIjogIjIwMjIg5bm06K+l5biC5Ye65Y+j6aKd57qm5Li65aSa5bCR5Lq/5YWD77yfIiwgIm8iOiBbIjQwNTAg5Lq/5YWDIiwgIjQyNTkg5Lq/5YWDIiwgIjQ0NTAg5Lq/5YWDIiwgIjQ2MDAg5Lq/5YWDIl0sICJhIjogMSwgInciOiAi5Z+65pyfID0gNDYwMCDDtyAxLjA4IOKJiCA0MjU5IOS6v+WFg+OAgiJ9LCB7InMiOiAiMjAyMyDlubTor6XluILlh7rlj6Ppop3nuqbmmK/ov5vlj6Ppop3nmoTlpJrlsJHlgI3vvJ8iLCAibyI6IFsiMS4zNSDlgI0iLCAiMS41MyDlgI0iLCAiMC43NCDlgI0iLCAiMi4zNSDlgI0iXSwgImEiOiAwLCAidyI6ICI0NjAwIMO3IDM0MDAg4omIIDEuMzUg5YCN44CC6Zeu44CM5aSa5Yeg5YCN44CN5pe25omN6ZyA6KaB5YaN5YePIDHvvIzmnKzpopjpl67jgIzmmK/lh6DlgI3jgI3vvIznm7TmjqXnm7jpmaTjgIIifSwgeyJzIjogIuafkOePrSA1IOWQjeWQjOWtpueahOW5s+Wdh+WIhuaYryA4MiDliIbvvIzlhbbkuK0gNCDlkI3lkIzlrabnmoTliIbmlbDliIbliKvmmK8gNzjjgIE4NeOAgTkw44CBNzkg5YiG44CC56ysIDUg5ZCN5ZCM5a2m55qE5YiG5pWw5piv77yaIiwgIm8iOiBbIjcyIOWIhiIsICI3NCDliIYiLCAiNzYg5YiGIiwgIjc4IOWIhiJdLCAiYSI6IDMsICJ3IjogIuaAu+WIhiA9IDgyIMOXIDUgPSA0MTAg5YiG77yb5bey55+l5Zub5Lq65ZCI6K6hIDc4ICsgODUgKyA5MCArIDc5ID0gMzMyIOWIhu+8m+esrCA1IOWQjSA9IDQxMCDiiJIgMzMyID0gNzgg5YiG44CC5bmz5Z2H5pWw6aKY5YWI6L+Y5Y6f5oC76YeP44CCIn1dfSwgeyJpZCI6ICJMMTEiLCAibW9kIjogIuW4uOivhuWIpOaWrSIsICJ0aXRsZSI6ICLms5XlvovluLjor4Ygwrcg5a6q5rOV5LiO5rCR5rOVIiwgIm1pbnMiOiA0NSwgInJlYWwiOiB0cnVlLCAiaW50cm8iOiBbIuW4uOivhuWIpOaWreeahOeJueeCueaYr+iMg+WbtOW5v+OAgeayoeazleWFqOiDjO+8jOWkh+iAg+etlueVpeaYr+aKk+mrmOmike+8muavj+W5tOWPjeWkjeiAg+eahOWwsemCo+S5iOWHoOWNgeS4queCue+8jOazleW+i+mDqOWIhuWwpOWFtuaYr+WuquazleWSjOawkeazleeahOWHoOS4quaguOW/g+amguW/te+8jOWHoOS5jumAouiAg+W/heWHuuOAgui/meS4gOivvuWFiOaKiuacgOeos+eahOWIhuaVsOaLv+S9j+OAgiIsICLlhYjmiorms5XlvovnmoTlpKfmoYbmnrbmkK3otbfmnaXvvJrlrqrms5XmmK/moLnmnKzms5XvvIzop4Tlrprlm73lrrbliLbluqblkozlhazmsJHln7rmnKzmnYPliKnvvIzm",
    "s5XlvovmlYjlipvmnIDpq5jjgILmsJHms5XnrqHnmoTmmK/lubPnrYnkuLvkvZPkuYvpl7TnmoTkuovigJTigJTkubDljZbjgIHlgJ/pkrHjgIHkvrXmnYPjgIHlqZrlp7vlrrbluq3vvIzmoLjlv4PmmK/kv53miqTkuKrkurrmnYPliKnjgILliJHms5XnrqHniq/nvarlkozliJHnvZrvvIzooYzmlL/ms5XnrqHmlL/lupzlkozogIHnmb7lp5PkuYvpl7TnmoTlhbPns7vjgILlgZrpopjml7blhYjliKTmlq3ov5npgZPpopjlnKjlk6rkuKrpg6jpl6jms5Xph4zvvIznrZTmoYjojIPlm7Tnq4vliLvnvKnlsI/jgIIiLCAi5rCR5rOV6YeM5pyA54ix6ICD55qE5piv5rCR5LqL6KGM5Li66IO95Yqb77ya5LiA5Liq5Lq66IO95LiN6IO954us56uL5YGa5rOV5b6L5LiK55qE5Yaz5a6a44CC5LiN5ruhIDgg5ZGo5bKB55qE5a2p5a2Q5piv5peg5rCR5LqL6KGM5Li66IO95Yqb5Lq677yM5YGa55qE5LqL6KaB55Sx54i25q+N5Luj55CG77ybOCDliLAgMTgg5bKB5piv6ZmQ5Yi25rCR5LqL6KGM5Li66IO95Yqb5Lq677yM5bCP5LqL5Y+v5Lul6Ieq5bex5YGa77yM5aSn5LqL6KaB54i25q+N5ZCM5oSP5oiW6L+96K6k77ybMTgg5bKB5oiQ5bm077yI5oiWIDE2IOWygeS7peS4iumdoOiHquW3seWKs+WKqOaUtuWFpeeUn+a0u+eahO+8ieaYr+WujOWFqOawkeS6i+ihjOS4uuiDveWKm+S6uu+8jOiHquW3sei0n+i0o+OAgiIsICLov5nkuIDor77nmoTmlrnms5XkuI3pnaDog4zms5XmnaHvvIzpnaDmipPpmZDlrpror43lkozkuLvkvZPvvJrpopjnm67ph4zlh7rnjrDjgIzmoLnmnKzjgIHmnIDpq5jjgIHnrKzkuIDjgI3ov5nnsbvor43vvIzlvoDlvoDlsLHmmK/ogIPngrnmnKzouqvjgIIiXSwgIm1ldGhvZCI6IFsi5YWI5a6a6YOo6Zeo5rOV77ya6aKY5bmy6K6y5Zu95a625Yi25bqm44CB6YCJ5Li+44CB5p2D5Yip5LmJ5Yqh55qE5b2S5a6q5rOV77yb6K6y5ZCI5ZCM44CB5L615p2D44CB5bm06b6E5pWI5Yqb55qE5b2S5rCR5rOV77yb6K6y5aSE572a56eN57G755qE77yM5YWI5YiG5YiR572a6L+Y5piv6KGM5pS/5aSE572a44CCIiwgIuaKk+mZkOWumuivjeWumuS9je+8muagueacrOWItuW6puaYr+ekvuS8muS4u+S5ieWItuW6pu+8jOagueacrOaUv+ayu+WItuW6puaYr+S6uuawkeS7o+ihqOWkp+S8muWItuW6pu+8jOagueacrOS7u+WKoeOAgeacgOmrmOaViOWKm+WQhOacieaJgOaMh++8jOmZkOWumuivjeS4jeWQjOetlOahiOS4jeWQjO+8jOWciOWHuuadpeWGjemAieOAgiIsICLlubTpvoTpopjlr7noioLngrnvvJrmsJHkuovnnIsgOCDlkowgMTjvvIzliJHkuovotKPku7vlubTpvoTnnIsgMTLjgIExNOOAgTE244CBMTjvvIzmiorpopjnm67ph4znmoTlubTpvoTlhYjlr7nliLDmoaPkvY3kuIrvvIzlho3liKTmlq3mlYjlipvmiJbotKPku7vjgIIiLCAi5aSE572a6aKY55yL5Li75L2T5ZKM5ZCN56ew77ya5rOV6Zmi5Yik55qE44CB5bim44CM6YeR44CN55qE77yI572a6YeR44CB5rKh5pS26LSi5Lqn77yJ5piv5YiR572a77yb6KGM5pS/5py65YWz5L2c55qE44CB5bim44CM5qy+44CN55qE77yI572a5qy+77yJ5piv6KGM5pS/5aSE572a77yM5Li75L2T5a+55LiN5LiK55u05o6l5o6S6Zmk44CCIiwgIuivtOazlemimOmAkOmhueaJvumUme+8muW4uOivhueahOivtOazleWIpOaWremimO+8jOmUmeivr+W+gOW+gOiXj+WcqOS4gOS4quivjemHjOKAlOKAlOaKiuOAjOWPr+S7peOAjeaNouaIkOOAjOW6lOW9k+OAjeOAgeaKiuOAjOmDqOWIhuOAjeaNouaIkOOAjOWFqOmDqOOAje+8jOmAkOmhueaKoOWtl+ecvOavlOmAmuivu+WNsOixoeWPr+mdoOOAgiJdLCAiZXgiOiB7InMiOiAi5L6L6aKY77ya5LiL5YiX6YCJ6aG55Lit77yM5bGe5LqO6KGM5pS/5aSE572a55qE5piv77yaIiwgIm8iOiBbIueUsuWboOebl+eqg+iiq+azlemZouWIpOWkhOe9mumHkSIsICLkuZnlhazlj7jlm6DlgbfnqI7ooqvnqI7liqHmnLrlhbPnvZrmrL4iLCAi5LiZ5Zug54qv572q6KKr5Yik5aSE566h5Yi2IiwgIuS4geeahOi/neazleaJgOW+l+iiq+azlemZouWIpOWkhOayoeaUtiJdLCAiYSI6IDEsICJ3IjogIue9muasvuaYr+ihjOaUv+acuuWFs+S9nOWHuueahOihjOaUv+WkhOe9muOAgue9mumHkeOAgeeuoeWItuaYr+WIkee9mu+8jOeUseazlemZouWIpOWGs++8m0Qg55qE5rKh5pS25piv5YiR572a5Lit55qE5rKh5pS26LSi5Lqn44CC5Yik5pat5qCH5YeG77ya55yL5L2c5Ye65Li75L2T5ZKM5ZCN56ew4oCU4oCU44CM5qy+44CN5b2S6KGM5pS/77yM44CM6YeR44CN5b2S5YiR572a44CCIn0sICJleDIiOiB7InMiOiAi5L6L6aKY5LqM77ya5LiL5YiX5Lq65ZGY5Lit77yM5bGe5LqO6ZmQ5Yi25rCR5LqL6KGM5Li66IO95Yqb5Lq655qE5piv77yaIiwgIm8iOiBbIjYg5ZGo5bKB55qE5YS/56ulIiwgIjEwIOWRqOWygeeahOWwj+WtpueUnyIsICIyNSDlkajlsoHnmoTmiJDlubTkuroiLCAi5a6M5YWo5LiN6IO96L6o6K6k6Ieq5bex6KGM5Li655qE57K+56We55eF5Lq6Il0sICJhIjogMSwgInciOiAi56ys5LiA5q2l5Zue5b+G5LiJ5qGj5qCH5YeG77ya5LiN5ruhIDgg5ZGo5bKB5piv5peg5rCR5LqL6KGM5Li66IO95Yqb5Lq677ybOCDlkajlsoHku6XkuIrjgIHmnKrmu6EgMTgg5ZGo5bKB5piv6ZmQ5Yi25rCR5LqL6KGM5Li66IO95Yqb5Lq677ybMTgg5ZGo5bKB5Lul5LiK5piv5a6M5YWo5rCR5LqL6KGM5Li66IO95Yqb5Lq644CC56ys5LqM5q2l6YCQ6aG55a+55qGj77yaQSDkuK0gNiDlsoHlsZ7ml6DmsJHkuovooYzkuLrog73lipvvvJtCIOS4rSAxMCDlsoHmraPlnKggOCDliLAgMTgg5LmL6Ze077yM5q2j5piv6ZmQ5Yi25rCR5LqL6KGM5Li66IO95Yqb5Lq677ybQyDkuK0gMjUg5bKB5piv5a6M5YWo5rCR5LqL6KGM5Li66IO95Yqb77ybRCDkuK3lrozlhajkuI3og73ovqjorqToh6rlt7HooYzkuLrnmoTmiJDlubTkurrkuZ/mmK/ml6DmsJHkuovooYzkuLrog73lipvkurrjgILmiYDku6XnrZTmoYjmmK8gQuOAgui/meexu+mimOS4jemdoOeQhuino++8jOmdoOaKiuW5tOm+hOWvuei/m+aho+S9jeOAgiJ9LCAidHJhcHMiOiBbIuOAjOS6uuawkeS7o+ihqOWkp+S8muWItuW6puOAjeaYr+agueacrOaUv+ayu+WItuW6pu+8jOOAjOekvuS8muS4u+S5ieWItuW6puOAjeaJjeaYr+agueacrOWItuW6pu+8jOS4pOS4quamguW/teW4uOiiq+Wvueiwg+edgOiAg+OAgiIsICLlubTpvoTmlbDlrZfpopjorrDniaLvvJo444CBMTTjgIExNuOAgTE4IOWbm+S4quiKgueCue+8jOawkeS6i+OAgeWIkeS6i+WQhOacieS4gOWll++8jOWIq+S4sue6v+OAgiIsICLlhajlm73kurrmsJHku6PooajlpKfkvJrmmK/mnIDpq5jlm73lrrbmnYPlipvmnLrlhbPvvIzlroPnmoTluLjorr7mnLrlhbPmmK/lhajlm73kurrlpKfluLjlp5TkvJrvvIzkuKTogIXnmoTogYzmnYPluLjooqvlr7nosIPnnYDogIPjgIIiXSwgInN1bSI6ICLms5XlvovluLjor4blhYjlrprpg6jpl6jms5XvvIzlho3mipPpmZDlrpror43lkozkuLvkvZPjgILmsJHkuovooYzkuLrog73lipvorrAgOCDlkowgMTgg5Lik5Liq6IqC54K577yM5aSE572a5YiG5riF572a6YeR5LiO572a5qy+44CB5rOV6Zmi5LiO6KGM5pS/5py65YWz77yM6auY6aKR54K55ou/56iz77yM5bi46K+G5bCx5LiN5oWM44CCIiwgInF1aXoiOiBbeyJzIjogIuWFs+S6juOAiuS4reWNjuS6uuawkeWFseWSjOWbveawkeazleWFuOOAi++8jOS4i+WIl+ivtOazlemUmeivr+eahOaYr++8miIsICJvIjogWyLlhYHorrjmirXmirzogJXlnLDkvb/nlKjmnYMiLCAi5bCG57u/6Imy5Y6f5YiZ5L2c5Li65rCR5rOV55qE5Z+65pys5Y6f5YiZIiwgIuaYjuehruS6hueUn+aAgeeOr+Wig+aNn+Wus+eahOS/ruWkjeWSjOi1lOWBv+inhOWImSIsICLlsIbml6DmsJHkuovooYzkuLrog73lipvkurrmnIDpq5jlubTpvoTmoIflh4bosIPmlbTkuLoxMOWRqOWygSJdLCAiYSI6IDMsICJ3IjogIuacrOmimOmAieivtOazlemUmeivr+eahOS4gOmhueOAgkQg6K+05Y+N5LqG77ya5rCR5rOV5YW45oqK5peg5rCR5LqL6KGM5Li66IO95Yqb5Lq655qE5bm06b6E55WM6ZmQ6LCD5pW05Li65LiN5ruhIDgg5ZGo5bKB77yM5LiN5pivIDEwIOWRqOWygeOAgkEg6ICV5Zyw5L2/55So5p2D5Y+v5Lul5oq15oq844CBQiDnu7/oibLljp/liJnjgIFDIOeUn+aAgeeOr+Wig+aNn+Wus+eahOS/ruWkjeWSjOi1lOWBv+inhOWIme+8jOmDveaYr+awkeazleWFuOeahOaYjuaWh+WGheWuueOAgu+8iOecn+mimOadpea6kO+8mjIwMjEg5bm05a6B5aSP55yB6ICD77yJIn0sIHsicyI6ICLkuIvliJfooYzmlL/lpITnvZrnmoTnp43nsbvkuK3vvIzlk6rkuIDkuKrlsZ7kuo7ooYzkuLrnvZrvvJ8iLCAibyI6IFsi6amx6YCQ5Ye65aKDIiwgIuayoeaUtiIsICLotKPku6TlgZzkuqflgZzkuJoiLCAi6K2m5ZGKIl0sICJhIjogMiwgInciOiAi6KGM5pS/5aSE572a5oyJ5oCn6LSo5YiG57G777ya55Sz6K+r572a77yI6K2m5ZGK77yJ44CB6LSi5Lqn572a77yI572a5qy+44CB5rKh5pS277yJ44CB6KGM5Li6572a77yI6LSj5Luk5YGc5Lqn5YGc5Lia77yM5pqC5omj5oiW5ZCK6ZSA6K645Y+v6K+B44CB5omn54Wn77yJ44CB5Lq66Lqr572a77yI6KGM5pS/5ouY55WZ77yJ44CC6LSj5Luk5YGc5Lqn5YGc5Lia6ZmQ5Yi255qE5piv6KGM5Li66IO95Yqb77yM5bGe6KGM5Li6572a44CC77yI55yf6aKY5p2l5rqQ77yaMjAwOCDlubTmt7HlnLPluILogIPvvIkifSwgeyJzIjogIueUseS6juiiq+WRiuS6uueahOeKr+e9quihjOS4uuS9v+WbveWutui0ouS6p+OAgembhuS9k+i0ouS6p+mBreWPl+aNn+WkseeahO+8jOS6uuawkeajgOWvn+mZouWcqOaPkOi1t+WFrOivieaXtu+8jOWPr+S7pe+8miIsICJvIjogWyLmj5DotbfpmYTluKbmsJHkuovor4norrwiLCAi5LqI5Lul6L+957y0IiwgIuS6iOS7peayoeaUtiIsICLotKPku6TotZTlgb8iXSwgImEiOiAwLCAidyI6ICLliJHkuovor4norrzms5Xop4TlrprvvJrlm73lrrbotKLkuqfjgIHpm4bkvZPotKLkuqflm6Dniq/nvarooYzkuLrpga3lj5fmjZ/lpLHnmoTvvIzkurrmsJHmo4Dlr5/pmaLlnKjmj5Dotbflhazor4nml7bvvIzlj6/ku6Xmj5DotbfpmYTluKbmsJHkuovor4norrzjgILov73nvLTjgIHmsqHmlLbmmK/kurrmsJHms5XpmaLlr7nov53ms5XmiYDlvpfnmoTlpITnkIbvvIzotKPku6TotZTlgb/kuI3mmK/mo4Dlr5/pmaLlnKjmraTlpITnmoTms5XlrprmiYvmrrXjgILov5nmmK8gMjAwOCDlubTmsrPljZfnmoTnnJ/popjjgILvvIjnnJ/popjmnaXmupDvvJoyMDA4IOW5tOays+WNl+ecgeiAg++8iSJ9LCB7InMiOiAi5qC55o2u5oiR5Zu95YiR5rOV77yM5LiL5YiX6K+05rOV5Lit5q2j56Gu55qE5piv77yaIiwgIm8iOiBbIuWkluWbveWFrOawkeeUsu+8jOWcqOWFtuacrOWbveaKouWKq+W5tuadgOWus+S6huS4gOWQjeS4reWbveexjea4uOWuou+8jOWboOivpeihjOS4uuWPkeeUn+WcqOWkluWbve+8jOaVheS4jeWPl+aIkeWbveazleW+i+e6puadnyIsICLlpJblm73lhazmsJHkuZnvvIzlnKjkuK3lm73looPlhoXlm6DmjIHmnInlpKfph4/lpKfpurvooqvorabmlrnmipPojrfvvIzlm6DlhbbmnKzlm73ms5Xlvovmib/orqTmjIHmnInlpKfpurvooYzkuLrlkIjms5XvvIzmlYXlhbbooYzkuLrkuI3lj5fmiJHlm73ms5XlvovnuqbmnZ8iLCAi5oiR5Zu95YWs5rCR5LiZ77yM5Zyo5p+Q5aSW5Zu95bel5L2c5pyf6Ze05p2A5a6z5Lik5ZCN5b2T5Zyw5Y2O6KOU77yM5Zug6K+l6KGM5Li65Y+R55Sf5Zyo5aSW5Zu977yM5pWF5LiN5Y+X5oiR5Zu95rOV5b6L57qm5p2fIiwgIuaIkeWbveWbveWutuW3peS9nOS6uuWRmOS4ge+8jOWcqOWklua0vuafkOWbveW3peS9nOacn+mXtOazhOmcsuWbveWutuenmOWvhu+8jOWFtuihjOS4uuWPl+aIkeWbveazleW+i+e6puadnyJdLCAiYSI6IDMsICJ3IjogIuWbveWutuW3peS9nOS6uuWRmOWcqOWfn+WklueKr+e9qu+8jOmAgueUqOaIkeWbveWIkeazle+8iOWxnuS6uueuoei+lu+8ie+8jEQg5q2j56Gu44CCQSDlpJblm73kurrlnKjlooPlpJblr7nmiJHlm73lhazmsJHniq/nvarjgIHmjInm",
    "iJHlm73liJHms5XmnIDkvY7liJHkuInlubTku6XkuIrnmoTvvIzlj6/ku6XpgILnlKjmiJHlm73liJHms5XvvIjkv53miqTnrqHovpbvvInvvJtCIOWcqOaIkeWbvemihuWfn+WGheeKr+e9qu+8jOmAgueUqOaIkeWbveazleW+i++8iOWxnuWcsOeuoei+lu+8ie+8m0Mg5oiR5Zu95YWs5rCR5Zyo5aKD5aSW54qv6YeN572q5ZCM5qC35Y+X5oiR5Zu95YiR5rOV57qm5p2f44CC5LiJ6aG555qE6K+05rOV6YO96ZSZ44CC77yI55yf6aKY5p2l5rqQ77yaMjAxOCDlubTljJfkuqzluILogIPvvIkifSwgeyJzIjogIueUsuafkOWnlOaJmOS5meafkOS4uuS7o+eQhuS6uui0reS5sOS4gOaJuei0p+eJqe+8jOS5meafkOeahOS4i+WIl+ihjOS4uui/neWPjeazleW+i+inhOWumueahOaYr++8miIsICJvIjogWyLkuZnmn5Dlj4rml7blsIbotK3kubDotKfniannmoTov4fnqIvmiqXlkYrnu5nnlLLmn5AiLCAi5LmZ5p+Q5Lul6auY5LqO5biC5Zy65Lu355qE5Lu35qC85LuO5p+Q5Lqy5Y+L5aSE6LSt5YWl6LSn54mpIiwgIuS5meafkOWboOS4quS6uuWOn+WboOS4jeiDveWxpeihjOWnlOaJmOS5i+iBjO+8jOW5tumAmuefpeS6hueUsuafkCIsICLkuZnmn5Dnu4/nlLLmn5DlkIzmhI/vvIzlj6booYzlp5TmiZjkuJnmn5Dlip7nkIbotKfnianotK3kubDkuovlrpwiXSwgImEiOiAxLCAidyI6ICLku6PnkIbkurrlupTlvZPli6Tli4njgIHor5rkv6HlnLDkuLrooqvku6PnkIbkurrliKnnm4rooYzkuovjgIJCIOS4reS5meafkOS7pemrmOS6juW4guWcuuS7t+eahOS7t+agvOS7juS6suWPi+WkhOi0reWFpei0p+eJqe+8jOWxnuS6juS7o+eQhuS6uuS4juebuOWvueS6uuaBtuaEj+S4sumAmuOAgeaNn+Wus+iiq+S7o+eQhuS6uuWQiOazleadg+ebiu+8jOi/neWPjeazleW+i+inhOWumuOAgkEg5aaC5a6e5oql5ZGK44CBQyDkuI3og73lsaXogYzml7blj4rml7bpgJrnn6XjgIFEIOe7j+WQjOaEj+WQjui9rOWnlOaJmO+8jOmDveaYr+WQiOazleWBmuazleOAgu+8iOecn+mimOadpea6kO+8mjIwMTUg5bm05rmW5YyX6YCJ6LCD77yJIn1dfSwgeyJpZCI6ICJMMTIiLCAibW9kIjogIuW4uOivhuWIpOaWrSIsICJ0aXRsZSI6ICLnp5HmioDkurrmlofkuI7msrPljZciLCAibWlucyI6IDQ1LCAicmVhbCI6IHRydWUsICJpbnRybyI6IFsi6L+Z5LiA6K++566h55qE5piv5bi46K+G6YeM55qE5Y+m5LiA5Y2K77ya5paH5a2m44CB5Y6G5Y+y44CB56eR5oqA5ZKM5rKz5Y2X5pys5Zyf55+l6K+G44CC6L+Z57G76aKY5rKh5pyJ5YWs5byP77yM6Z2g55qE5piv5bmz5pe256ev57Sv5ZKM5YGa6aKY5pe255qE5o6S6Zmk5oqA5ben77yM5omA5Lul6L+Z5LiA6K++5LiA5Y2K6K6y56ev57Sv5riF5Y2V77yM5LiA5Y2K6K6y5LiN5Lya5YGa5pe25oCO5LmI6YCJ5b6X5pyJ5L6d5o2u44CCIiwgIuenr+e0r+imgeaKk+WvueW6lOWFs+ezu++8muaWh+WtpuiAg+S9nOiAheKAlOS9nOWTgeKAlOS9k+ijge+8jOWOhuWPsuiAg+S6i+S7tuKAlOacneS7o+KAlOS6uueJqe+8jOenkeaKgOiAg+WPkeaYjuKAlOWOn+eQhuKAlOW6lOeUqOOAguWtpOeri+eahOefpeivhueCueiusOS4jeS9j++8jOaIkOS4sueahOWvueW6lOWFs+ezu+aJjeiusOW+l+eJou+8jOi/meS5n+aYr+i/meS4gOivvuaJgOaciea4heWNleeahOiusOazleOAgiIsICLmsrPljZfmmK/ogIPor5XlnLDvvIzmnKzlnJ/luLjor4bmmK/lv4XogIPljLrvvJrlj6Tpg73ph4znmoTmtJvpmLPjgIHlvIDlsIHjgIHlronpmLPjgIHpg5Hlt57vvIzkuJbnlYzmlofljJbpgZfkuqfpvpnpl6jnn7Pnqp/jgIHmrrflop/jgIHlpKnlnLDkuYvkuK3ljoblj7Llu7rnrZHnvqTvvIznlLLpqqjmlofjgIHmuIXmmI7kuIrmsrPlm77jgIHlsJHmnpflr7rvvIzov5nkupvopoHlvZPmiJDlv4Xog4zmuIXljZXjgIIiLCAi6YGH5Yiw5a6M5YWo5LiN5Lya55qE6aKY5Lmf5pyJ5Yqe5rOV77ya6K+05rOV6aKY6YeM5bim44CM5pyA5pep44CB56ys5LiA44CB5ZSv5LiA44CN562J57ud5a+56K+N55qE6YCJ6aG56ZSZ6K+v546H5pu06auY77yM5o6S5bqP6aKY5YWI5a6a5pyA5pyJ5oqK5o+h55qE5Lik5Liq5LqL5Lu277yM5o6S6Zmk5rOV5rC46L+c5q+U556O54yc5by644CCIl0sICJtZXRob2QiOiBbIuaWh+WtpumimOWvueS4ieeCue+8mueci+WIsOS9nOWTgeWFiOaDs+S9nOiAhe+8jOWGjeaDs+S9k+ijge+8iOivl+OAgeivjeOAgei1i+OAgeWwj+ivtOOAgeWPsuS5pu+8ie+8jOS4ieeCueacieS4gOeCueWvueS4jeS4iuWwseaOkumZpOi/meS4qumAiemhueOAgiIsICLljoblj7LmjpLluo/lhYjlrprplJrvvJrmioroh6rlt7HmnIDnoa7lrprnmoTkuKTkuKrkuovku7bnmoTkvY3nva7pkonmrbvvvIzlho3miorkuI3noa7lrprnmoTkuovku7blvoDplJrngrnliY3lkI7or5Xmj5LvvIzmnIDlkI7pgJror7vkuIDpgY3mnJ3ku6Ppobrluo/jgIIiLCAi56eR5oqA6aKY5oqT5Y6f55CG5a+55bqU77ya5Lu/55Sf5a2m55yL5Lu/55qE5piv5LuA5LmI55Sf54mp55qE5LuA5LmI57uT5p6E77yM55Sf5rS754mp55CG55yL546w6LGh6IOM5ZCO55qE5Y6f55CG77yI5oOv5oCn44CB5Y6L5by644CB5oqY5bCE77yJ77yM5a+55bqU6ZSZ5L2N5bCx5piv6ZSZ6aG544CCIiwgIuays+WNl+mimOW7uua4heWNle+8muWPpOmDveOAgemBl+S6p+OAgeWQjeS6uuOAgeWQjeS6p+WQhOiusOS4gOS4su+8jOiAg+WJjeWPjeWkjei/h++8m+mimOebruWHuueOsOa0m+mYs+OAgeW8gOWwgeOAgeWuiemYs+OAgemDkeW3nuWcsOWQjeaXtuWFiOaPkOmrmOitpuinie+8jOWkmuWNiuWcqOiAg+acrOWcn+eCueOAgiIsICLor7Tms5XliKTmlq3pgJDpobnmiqDor43vvJrph43ngrnnm6/lubTku6PjgIHlnLDngrnjgIHkurrnianjgIHmlbDlrZflm5vnsbvkv6Hmga/vvIzlh7rpopjkurrmnIDniLHlnKjov5nlm5vlpITlgZrmiYvohJrjgIIiXSwgImV4IjogeyJzIjogIuS+i+mimO+8muOAjOa0m+mYs+S6suWPi+WmguebuOmXru+8jOS4gOeJh+WGsOW/g+WcqOeOieWjtuOAjeS4reaPkOWIsOeahOa0m+mYs++8jOS9jeS6juS7iuWkqeeahOWTquS4quecge+8nyIsICJvIjogWyLpmZXopb/nnIEiLCAi5rKz5Y2X55yBIiwgIuWxseilv+ecgSIsICLlsbHkuJznnIEiXSwgImEiOiAxLCAidyI6ICLmtJvpmLPmmK/msrPljZfnnIHnmoTljoblj7LmlofljJblkI3ln47vvIzljYHkuInmnJ3lj6Tpg73vvIzpvpnpl6jnn7Pnqp/jgIHnmb3pqazlr7rpg73lnKjmtJvpmLPjgILov5nnsbvlnLDlkI3popjmmK/msrPljZfljbfnmoTpgIHliIbpopjvvIzlubPml7blpJrnlZnmhI/mnKzlnJ/mlofljJbluLjor4bjgIIifSwgImV4MiI6IHsicyI6ICLkvovpopjkuozvvJrkuIvliJfmloflrabluLjor4blr7nlupTmraPnoa7nmoTmmK/vvJoiLCAibyI6IFsi44CK6b2Q5rCR6KaB5pyv44CL4oCU4oCU5a6L5bqU5pifIiwgIuOAiuacrOiNiee6suebruOAi+KAlOKAlOadjuaXtuePjSIsICLjgIrlpKnlt6XlvIDnianjgIvigJTigJTotL7mgJ3li7AiLCAi44CK5Yac5pS/5YWo5Lmm44CL4oCU4oCU6YOm6YGT5YWDIl0sICJhIjogMSwgInciOiAi56ys5LiA5q2l55So5LiJ54K55a+55bqU6YCQ6aG55p+l77yaQSDmiorjgIrpvZDmsJHopoHmnK/jgIvnmoTkvZzogIXplJnlronmiJDlrovlupTmmJ/vvIjku5blhpnnmoTmmK/jgIrlpKnlt6XlvIDnianjgIvvvInvvIzplJnvvJtC44CK5pys6I2J57qy55uu44CL5q2j5piv5p2O5pe254+N5omA6JGX77yM5L2c6ICF44CB5L2c5ZOB6YO95a+577ybQyDmiorjgIrlpKnlt6XlvIDnianjgIvnmoTkvZzogIXplJnlronmiJDotL7mgJ3li7DvvIjku5blhpnnmoTmmK/jgIrpvZDmsJHopoHmnK/jgIvvvInvvIzplJnvvJtE44CK5Yac5pS/5YWo5Lmm44CL5piv5b6Q5YWJ5ZCv55qE5L2c5ZOB77yM6YOm6YGT5YWD5YaZ55qE5piv44CK5rC057uP5rOo44CL77yM6ZSZ44CC5omA5Lul5Y+q5pyJIEIg5a+55bqU5q2j56Gu44CC6L+Z57uE5Yac5Lmm44CB56eR5oqA5Lmm55qE5L2c6ICF5LqS5Liy5piv5bm05bm06YO96ICD55qE57uP5YW46Zm36Zix77yM5Zub5Liq5L2c6ICF5LiA5qyh6K6w54mi44CCIn0sICJ0cmFwcyI6IFsi44CK5Yac5pS/5YWo5Lmm44CL5b6Q5YWJ5ZCv44CB44CK5aSp5bel5byA54mp44CL5a6L5bqU5pif44CB44CK6b2Q5rCR6KaB5pyv44CL6LS+5oCd5Yuw77yM5LiJ5pys5Lmm55qE5L2c6ICF5pyA54ix5LqS55u45Liy5L2N44CCIiwgIue6quS8oOS9k+eci+OAjOiusOS6uuOAje+8jOe8luW5tOS9k+eci+OAjOiusOW5tOOAje+8muOAiuWPsuiusOOAi+e6quS8oOS9k+mAmuWPsu+8jOOAiui1hOayu+mAmumJtOOAi+e8luW5tOS9k+mAmuWPsuOAgiIsICLlm5vlpKflkI3okZfkvZzogIXliKvkuLLkvY3vvJrnvZfotK/kuK3jgIrkuInlm73mvJTkuYnjgIvjgIHmlr3ogJDlurXjgIrmsLTmtZLkvKDjgIvjgIHlkLTmib/mganjgIropb/muLjorrDjgIvjgIHmm7npm6roirnjgIrnuqLmpbzmoqbjgIvvvIzkvZzogIXkuI7kvZzlk4Hlr7nosIPmmK/mloflrabpopjnmoTnu4/lhbjorr7plJnjgIIiXSwgInN1bSI6ICLnp5HmioDkurrmlofpnaDmiJDkuLLnmoTlr7nlupTlhbPns7vnp6/ntK/vvJrkvZzogIXphY3kvZzlk4HjgIHkuovku7bphY3mnJ3ku6PjgIHljp/nkIbphY3lupTnlKjvvJvmsrPljZfmnKzlnJ/muIXljZXljZXni6zlv4Xog4zjgILkuI3kvJrlgZrnmoTpopjnlKjmjpLpmaTms5XvvIzmiqDlubTku6PjgIHlnLDngrnjgIHkurrnianjgIHmlbDlrZflm5vnsbvkv6Hmga/mib7plJnkvY3jgIIiLCAicXVpeiI6IFt7InMiOiAi5YWz5LqO55C05qOL5Lmm55S777yM5LiL5YiX6K+05rOV5LiN5q2j56Gu55qE5piv77yaIiwgIm8iOiBbIuexs+iKvueahOWxseawtOeUu+iHquaIkOS4gOWutiIsICLkuJzmmYvkuabms5XlrrbnjovnjK7kuYvooqvnp7DkuLrigJzkuablnKPigJ0iLCAi5Zu05qOL5Zyo5oiR5Zu95Y+k5Luj56ew5Li64oCc5byI4oCdIiwgIuKAnOmrmOWxsea1geawtOKAneiusueahOaYr+eQtOW4iOS/nuS8r+eJmeWSjOaoteWkq+mSn+WtkOacn+eahOaVheS6iyJdLCAiYSI6IDEsICJ3IjogIumAieivtOazleS4jeato+ehrueahOS4gOmhueOAguOAjOS5puWco+OAjeaYr+eOi+e+suS5i++8m+eOi+eMruS5i+aYr+eOi+e+suS5i+eahOWEv+WtkO+8jOiiq+ensOS4uuOAjOWwj+Wco+OAje+8jEIg6ZSZ44CC57Gz6Iq+55qE5bGx5rC055S76Ieq5oiQ5LiA5a6244CB5Zu05qOL5Zyo5Y+k5Luj56ew5Li644CM5byI44CN44CB44CM6auY5bGx5rWB5rC044CN6K6y55qE5piv5L+e5Lyv54mZ5LiO6ZKf5a2Q5pyf55qE5pWF5LqL77yM6YO95q2j56Gu44CC77yI55yf6aKY5p2l5rqQ77yaMjAxMiDlubTlsbHkuJznnIHogIPvvIkifSwgeyJzIjogIuS4i+WIl+WFs+S6juS7v+eUn+eUn+eJqeWtpueahOW6lOeUqOWvueW6lOWFs+ezu+S4jeato+ehrueahOaYr++8miIsICJvIjogWyLlj5HlhYnnuqTnu7TigJTigJTokKTngavomasiLCAi5a2Q5by55aS05YiX6L2m4oCU4oCU57+g6bifIiwgIue7tOWFi+e9l+WwvOm+meaQreaJo+KAlOKAlOiLjeiAsyIsICLlhajlpKnnhLbnqbrosIPns7vnu5/lu7rnrZHigJTigJTpnZ7mtLLnmb3omoHlt6LnqbQiXSwgImEiOiAwLCAidyI6ICLpgInlr7nlupTkuI3mraPnoa7nmoTkuIDpobnjgILlrZDlvLnlpLTliJfovabku7/nv6DpuJ/nmoTllpnjgIHnu7TlhYvnvZflsLzpvpnmkK3miaPku7/oi43ogLPnmoTpkqnliLrjgIHnmb3omoHlt6LnqbTlkK/lj5HkuobmgZLmuKnlu7rnrZHvvIzpg73mmK/okZflkI3ku7/nlJ/moYjkvovjgILlj5HlhYnnuqTnu7TmmK/mnZDmlpnlrabkuqfnianvvIzlubbpnZ7ku7/nhafokKTngavomavnmoTlj5HlhYnljp/nkIbliLbmiJDvvIxBIOWvueW6lOmUmeivr+OAgu+8iOecn+mimOadpea6kO+8mjIwMTkg5bm0IDQyMCDogZTogIPvvIkifSwgeyJzIjogIuOAiuS4reWbveeahOeyrumjn+WuieWFqOOAi+eZveearuS5puaMh+WHuu+8jOS4reWbveWdmuaMgeeri+i2s+WbveWGheS/nemanOeyrumjn+WfuuacrOiHque7meeahOaWuemSiO+8jOWunuih",
    "jOacgOS4peagvOeahOiAleWcsOS/neaKpOWItuW6pu+8jOWunuaWveKAnO+8iMKgIMKgIO+8ieKAneaImOeVpeOAgiIsICJvIjogWyLol4/nsq7kuo7lnLDjgIHol4/nsq7kuo7mioAiLCAi5LyY5YyW5Yac5Lia5Lqn5Lia57uT5p6EIiwgIuiXj+eyruS6juW6k+OAgeiXj+eyruS6juaKgCIsICLlpKflipvlj5HlsZXnjrDku6PlhpzkuJoiXSwgImEiOiAwLCAidyI6ICLnmb3nmq7kuabnmoTljp/or53mmK/vvJrlrp7ooYzmnIDkuKXmoLznmoTogJXlnLDkv53miqTliLbluqbvvIzlrp7mlr3jgIzol4/nsq7kuo7lnLDjgIHol4/nsq7kuo7mioDjgI3miJjnlaXjgIJDIOaKiuOAjOWcsOOAjeWBt+aNouaIkOOAjOW6k+OAje+8jOaYr+i/meexu+WOn+aWh+Whq+epuumimOacgOW4uOingeeahOmZt+mYseOAgu+8iOecn+mimOadpea6kO+8mjIwMjAg5bm05bGx5Lic6YCJ6LCD77yJIn0sIHsicyI6ICLlhbPkuo7miJHlm73lhbXlvbnliLbluqbvvIzkuIvliJfooajov7DplJnor6/nmoTmmK/vvJoiLCAibyI6IFsi5oiR5Zu95a6e6KGM5LmJ5Yqh5YW15LiO5b+X5oS/5YW155u457uT5ZCI44CB5rCR5YW15LiO6aKE5aSH5b2555u457uT5ZCI55qE5YW15b255Yi25bqmIiwgIuaZrumAmumrmOetieWtpuagoeavleS4mueUn+W+gembhuacjeeOsOW9ueeahOW5tOm+hOWPr+S7peaUvuWuveiHs+S6jOWNgeWbm+WRqOWygSIsICLkuYnliqHlhbXmnI3njrDlvbnnmoTmnJ/pmZDkuLrkuInlubTvvIzlo6vlrpjmnI3njrDlvbnnmoTmnJ/pmZDkuIDoiKzkuI3otoXov4fkuInljYHlubQiLCAi5aOr5YW16aKE5aSH5b2555qE5bm06b6E5Li65Y2B5YWr5ZGo5bKB6Iez5LiJ5Y2B5LqU5ZGo5bKB77yM5qC55o2u6ZyA6KaB5Y+v6YCC5b2T5bu26ZW/Il0sICJhIjogMiwgInciOiAi6YCJ6KGo6L+w6ZSZ6K+v55qE5LiA6aG544CC5LmJ5Yqh5YW15pyN546w5b2555qE5pyf6ZmQ5Li65LqM5bm077yM5LiN5piv5LiJ5bm077yMQyDplJnjgIJBIOeahOWFteW9ueWItuW6puihqOi/sOOAgUIg5pmu6YCa6auY5qCh5q+V5Lia55Sf5b6B6ZuG5bm06b6E5Y+v5pS+5a696Iez5LqM5Y2B5Zub5ZGo5bKB44CBRCDlo6vlhbXpooTlpIflvbnlubTpvoTkuLrljYHlhavoh7PkuInljYHkupTlkajlsoHvvIzpg73kuI7lhbXlvbnms5XkuIDoh7TjgILvvIjnnJ/popjmnaXmupDvvJoyMDEyIOW5tCA0MjEg6IGU6ICD77yJIn0sIHsicyI6ICIyMDE05bm0MTHmnIjvvIxBUEVD5Lya6K6u5Zyo5YyX5Lqs5Y+s5byA77yM6L+Z5qyh5Lya6K6u55qE5Li76aKY5piv77yaIiwgIm8iOiBbIua0u+WKm+S6muWkqu+8jOWFqOeQg+W8leaTjiIsICLlhbHlu7rpnaLlkJHmnKrmnaXnmoTkuprlpKrkvJnkvLTlhbPns7siLCAi5Y+R5bGV55qE5oyR5oiYIiwgIue0p+WvhuiBlOezu+eahOWMuuWfn+e7j+a1jiJdLCAiYSI6IDEsICJ3IjogIjIwMTQg5bm05YyX5LqsIEFQRUMg5Lya6K6u55qE5Li76aKY5piv44CM5YWx5bu66Z2i5ZCR5pyq5p2l55qE5Lqa5aSq5LyZ5Ly05YWz57O744CN44CCQeOAjOa0u+WKm+S6muWkqu+8jOWFqOeQg+W8leaTjuOAjeaYryAyMDEzIOW5tOWNsOWwvOW3tOWOmOWym+S8muiurueahOS4u+mimO+8jEQg5pivIDIwMTEg5bm05aSP5aiB5aS35Lya6K6u55qE5Li76aKY77yM5byg5Yag5p2O5oi05piv5pe25pS/6aKY55qE5bi46KeB6K6+6ZSZ5pa55byP44CC77yI55yf6aKY5p2l5rqQ77yaMjAxNSDlubTmsrPljJfpgInosIPvvIkifV19LCB7ImlkIjogIkwxMyIsICJtb2QiOiAi55Sz6K66IiwgInRpdGxlIjogIueUs+iuuiDCtyDlvZLnurPmpoLmi6wiLCAibWlucyI6IDQ1LCAicmVhbCI6IGZhbHNlLCAiaW50cm8iOiBbIuWFiOivtOeUs+iuuuaYr+S7gOS5iO+8mue7meS9oOWHoOWImeadkOaWmeWSjOWHoOmBk+mimO+8jOiuqeS9oOeUqOaWh+Wtl+S9nOetlO+8jOmYheWNt+aMieimgeeCuee7meWIhuKAlOKAlOetlOahiOmHjOacieayoeaciemCo+S4qumHh+WIhueCue+8jOavlOaWh+eslOWlveS4jeWlvemHjeimgeW+l+WkmuOAguW9kue6s+amguaLrOaYr+eUs+iuuuacgOWfuuehgOOAgeS5n+acgOW4uOingeeahOmimOWei++8jOWIhuWAvOeos+Wumu+8jOaYr+eUs+iuuueahOWFpemXqOivvuOAgiIsICLlvZLnurPmpoLmi6zor7Tnmb3kuoblsLHkuIDku7bkuovvvJrmiormnZDmlpnph4znmoTkv6Hmga/mib7lh7rmnaXjgIHnkIbmuIXmpZrjgIHnlKjoh6rlt7HnmoTor53lhpnmiJDmnaHnkIbliIbmmI7nmoTnrZTmoYjjgILmr5TlpoLpopjnm67orqnkvaDmpoLmi6zjgIzmn5DlnLDkuaHmnZHml4XmuLjlj5HlsZXkuK3lrZjlnKjnmoTpl67popjjgI3vvIzkvaDlsLHopoHlm57mnZDmlpnph4zmiorpl67popjkuIDmnaHkuIDmnaHmjZ7lh7rmnaXvvIzliIbnsbvmjpLlpb3vvIzlhpnmiJDnrZTmoYjjgIIiLCAi6Zu25Z+656GA5pyA5bi46KeB55qE5Lik5Liq6K+v5Yy677ya5LiA5piv5oqE5p2Q5paZ77yM5oqK5Y6f6K+d5aSn5q615pCs6L+b562U5qGI77yM6L+Z5LiN5Y+r5qaC5ous77yb5LqM5piv5Yet5Y2w6LGh5YaZ77yM5oqK6Ieq5bex5oOz5Yiw55qE44CB5p2Q5paZ6YeM5rKh5pyJ55qE5Lic6KW/5YaZ5LiK5Y6777yM55Sz6K6655qE6KaB54K55Y+q6K6k5p2Q5paZ44CC6K6w5L2P77ya562U5qGI55qE5q+P5LiA5Liq6KaB54K56YO96KaB6IO95Zyo5p2Q5paZ6YeM5om+5Yiw5Ye65aSE44CCIiwgIui/meS4gOivvueahOa1geeoi+aYr+aJgOacieeUs+iuuumimOeahOWFrOWFseWcsOWfuu+8muWuoemimOOAgeaJvueCueOAgeWKoOW3peOAgeS5puWGmeWbm+atpe+8jOWQjumdoueahOWvueetluOAgeWIhuaekOOAgeWFrOaWh+mimOmDveW7uueri+WcqOi/meWbm+atpeS5i+S4iuOAgiJdLCAibWV0aG9kIjogWyLlrqHpopjlrqHkuInmoLfvvJrmpoLmi6zlr7nosaHvvIjpl67popjjgIHljp/lm6DjgIHlgZrms5XjgIHmiJDmlYjov5jmmK/lvbHlk43vvInjgIHmnZDmlpnojIPlm7TvvIjkvp3mja7lk6rlh6DliJnmnZDmlpnvvInjgIHlrZfmlbDkuIrpmZDjgILlr7nosaHlrqHplJnvvIzmib7ngrnlhajplJnvvIzlhYjoirHkuIDliIbpkp/miorpopjlrqHpgI/jgIIiLCAi5bim552A6Zeu6aKY6K+75p2Q5paZ77ya6K+75Yiw5LiO5qaC5ous5a+56LGh55u45YWz55qE5Y+l5a2Q5bCx5YiS57q/77yM6YeN54K555uv5q616aaW5q615bC+55qE5oC757uT5Y+l44CB5Y+N5aSN5Ye6546w55qE6K+N77yM5Lul5Y+K44CM6Zeu6aKY5piv44CB5Y6f5Zug5piv44CB6YeH5Y+W5LqG44CN6L+Z57G75qCH5b+X6K+N5ZCO6Z2i55qE5YaF5a6544CCIiwgIui+ueivu+i+uee8luWPt++8muWIkuWHuueahOimgeeCueWFiOWcqOadkOaWmei+ueS4iue8luWPt++8jOivu+WujOaVsOS4gOaVsOacieWHoOeCue+8jOW/g+mHjOWFiOacieS4quetlOahiOeahOmqqOaetu+8jOWGjeWKqOeslOOAgiIsICLliqDlt6XliIbkuInmraXvvJrliKDigJTigJTliKDmjonkuovkvovnu4boioLlkozkv67ppbDor63vvJvlubbigJTigJTmioror7TlkIzkuIDku7bkuovnmoTopoHngrnlkIjlubbvvJvmj5DigJTigJTmiorlhbfkvZPkuovkvovmj5DngrzmiJDkuIDlj6XlhbHmgKfooajov7DvvIjmiorjgIzlvKDkuInotLfmrL7pmr7jgI3lhpnmiJDjgIzono3otYTmuKDpgZPkuI3nlYXjgI3vvInjgIIiLCAi5Lmm5YaZ55So5oC75ous5Yqg5YiG5p2h77ya5YWI5LiA5Y+l5oC75ous5Y+l6aKG6LW377yM5YaN5YiG5LiA44CB5LqM44CB5LiJ5p2h5YiX54K577yM5q+P5p2h5YWI5YaZ5bCP5bi95a2Q77yI5qaC5ous6K+N77yJ77yM5YaN6KGl5Y2K5Y+l5bGV5byA77yM6ZiF5Y235Lq65LiA55y86IO95om+5Yiw6YeH54K544CCIiwgIuWGmeWujOWvueeFp+ajgOafpe+8muimgeeCueWFqOS4jeWFqO+8iOWbnuadkOaWmeaVsOe8luWPt++8ieOAgeacieayoeaciea3t+i/m+WvueetluaIluivhOiuuuOAgeacieayoeaciei2heWtl+aVsO+8jOS4ieagt+mDvei/h+WFs+aJjeeul+WujOaIkOOAgiJdLCAiZXgiOiB7InMiOiAi5L6L6aKY77ya6aKY55uu6KaB5rGC44CM5qaC5ousIEEg5biC6ICB5pen5bCP5Yy65pS56YCg6Z2i5Li055qE5Li76KaB5Zuw6Zq+44CN44CC5LiL5YiX5ZOq5L2N6ICD55Sf55qE5L2c562U5pa55byP5pyA6KeE6IyD77yfIiwgIm8iOiBbIuaKiuadkOaWmeS4reeahOWbsOmavumAkOWPpeaKhOS4i+adpe+8jOWGmea7oeWtl+aVsCIsICLlhYjlhpnmgLvmi6zlj6XvvIzlho3mjInotYTph5HjgIHljY/osIPjgIHlsYXmsJHmhI/mhL/liIbnsbvliIbmnaHliJfngrkiLCAi5YWI6LCI5Zuw6Zq+77yM5YaN6aG65omL5YaZ5LiK6Ieq5bex55qE6Kej5Yaz5bu66K6uIiwgIuWPquWGmeWNsOixoeacgOa3seeahOi1hOmHkeWbsOmavuS4gOadoe+8jOWGmea3seWGmemAjyJdLCAiYSI6IDEsICJ3IjogIuW9kue6s+amguaLrOimgeWFqOmdouOAgeWIhuexu+OAgeadoeeQhuWMlu+8muaAu+aLrOWPpemihui1t+OAgeaMieexu+WIq+WIhuadoe+8jOato+aYryBCIOeahOWBmuazleOAgkEg5piv54Wn5oqE5LiN5piv5qaC5ous77ybQyDmt7flhaXkuoblr7nnrZbvvIzotoXlh7rkuobmpoLmi6zpopjnmoTkvZznrZTojIPlm7TvvJtEIOa8j+eCue+8jOamguaLrOmimOacgOW/jOWPquWGmeS4gOeCueOAgiJ9LCAiZXgyIjogeyJzIjogIuS+i+mimOS6jO+8mumimOebruimgeaxguamguaLrOOAjOafkOWcsOaOqOi/m+Weg+WcvuWIhuexu+eahOS4u+imgeWBmuazleOAjeOAguS4i+WIl+WTquS9jeiAg+eUn+eahOS9nOetlOaWueW8j+acgOinhOiMg++8nyIsICJvIjogWyLmiormnZDmlpnkuK3nmoTlgZrms5XpgJDmrrXmioTkuIvmnaXvvIzlhpnmu6HlrZfmlbAiLCAi5YWI5YaZ5oC75ous5Y+l77yM5YaN5oyJ5oqV5pS+44CB6L+Q6L6T44CB552j5a+85YiG57G75YiG5p2h5YiX54K5IiwgIuWFiOWGmeWBmuazle+8jOWGjemhuuaJi+WGmeS4iuiHquW3seeahOaEn+aDsyIsICLlj6rlhpnjgIzliqDlvLrlrqPkvKDjgI3kuIDmnaHvvIzlhpnmt7HlhpnpgI8iXSwgImEiOiAxLCAidyI6ICLnrKzkuIDmraXnnIvpopjnm67pl67ku4DkuYjvvJrpl67nmoTmmK/jgIzkuLvopoHlgZrms5XjgI3vvIznrZTmoYjlsLHlj6rog73oo4XlgZrms5XjgILnrKzkuozmraXpgJDpobnlr7nnhafvvJpBIOaYr+WOn+agt+eFp+aKhO+8jOayoeacieaPkOeCvO+8jOS4jeWQiOinhOiMg++8m0Ig5oqK5YGa5rOV5o+Q54K85oiQ5oqV5pS+44CB6L+Q6L6T44CB552j5a+85LiJ5Liq5bm25YiX6KaB54K577yM5oC75ous5Yqg5YiG5p2h77yM5q2j5piv6KeE6IyD5YaZ5rOV77ybQyDlnKjlgZrms5XkuYvlkI7liqDmhJ/mg7PvvIzotoXlh7rkuobmpoLmi6znmoTojIPlm7TvvJtEIOWPquWGmeS4gOadoe+8jOaYjuaYvua8j+eCueOAguW9kue6s+amguaLrOeahOagh+WHhuW9ouaAgeWwseaYryBC77ya5o+Q54K844CB5YiG5p2h44CB5LiN5aSa5YaZ44CCIn0sICJ0cmFwcyI6IFsi5qaC5ous6aKY5LiN6KaB5YaZ5a+5562W44CB5LiN6KaB5Y+R6KGo6K+E6K6677yM6aKY55uu6Zeu5LuA5LmI562U5LuA5LmI77yM5aSa5YaZ5pei5Y2g5a2X5pWw5Y+I5LiN5b6X5YiG44CCIiwgIuadkOaWmemHjOeahOS6i+S+i+imgeOAjOaPkOeCvOOAjeS4jeiDveOAjOaQrOi/kOOAje+8muaKiuW8oOS4ieadjuWbm+eahOWFt+S9k+aVheS6i++8jOS4iuWNh+aIkOS4gOWPpeWFseaAp+eahOihqOi/sOOAgiIsICLkuovkvovlkozopoHngrnopoHliIbmuIXvvJrmnZDmlpnnlKjkuIDmlbTmrrXorrLkuIDkuKrkurrnmoTpga3pgYfvvIzlvoDlvoDlj6rlr7nlupTkuIDkuKropoHngrnvvIzmpoLmi6zml7blhpnkuIDlj6Xmj5DngrzlkI7nmoTooajov7DljbPlj6/vvIzliKvmiormlYXkuovlpI3ov7DkuIDpgY3jgIIiXSwgInN1bSI6ICLlvZLnurPmpoLmi6zlm5vmraXotbDvvJrlrqHpopjlrprlr7nosaHvvIzor7vmnZDmlpnliJLopoHngrnvvIzliqDlt6Xml7bliKDjgIHlubbjgIHmj5DvvIzkuablhpnnlKjmgLvmi6zliqDliIbmnaHjgILpk4HlvovmmK/vvJrlj6rlhpnmnZDmlpnph4zmnInnmoTvvIzkuI3mioTljp/or53jgIHk",
    "uI3liqDlr7nnrZbjgIHkuI3lh63ljbDosaHjgIIiLCAicXVpeiI6IFt7InMiOiAi5YGa5b2S57qz5qaC5ous6aKY5pe277yM56ys5LiA5q2l5bqU6K+l5YGa5LuA5LmI77yfIiwgIm8iOiBbIuWFiOaDs+WlveetlOahiOWIhuWHoOadoSIsICLlhYjnnIvmnIDlkI7kuIDliJnmnZDmlpkiLCAi5Yet5a+55Li76aKY55qE5Y2w6LGh5YWI572X5YiX6KaB54K5IiwgIuWuoea4hemimOebru+8muamguaLrOWvueixoeOAgeadkOaWmeiMg+WbtOWSjOWtl+aVsOimgeaxgiJdLCAiYSI6IDMsICJ3IjogIuWuoemimOWGs+WumuaWueWQke+8muamguaLrOWvueixoemUmeS6hu+8jOWFqOevh+eahumUme+8m+adkOaWmeiMg+WbtOWSjOWtl+aVsOWGs+WumuWPluiIjeOAguWIhuadoeaVsOOAgeimgeeCueWGheWuuemDveimgeetieivu+WujOadkOaWmeWGjeWumuOAgiJ9LCB7InMiOiAi5p2Q5paZ5Lit5Y+N5aSN5Ye6546w44CM5Lq65omN5rWB5aSx44CN44CM6Z2S6buE5LiN5o6l44CN44CM5ZCO57un5peg5Lq644CN562J6KGo6L+w77yM5qaC5ous6Zeu6aKY5pe25pyA5oGw5b2T55qE5aSE55CG5piv77yaIiwgIm8iOiBbIumAkOWPpeeFp+aKhOi/meS4ieS4quivje+8jOWQhOWNoOS4gOadoSIsICLlj6rlj5blh7rnjrDmrKHmlbDmnIDlpJrnmoTkuIDkuKror40iLCAi5YiG5Yir5YiX5Li65LiJ5Liq54us56uL6Zeu6aKYIiwgIuWQiOW5tuWQjOexu+mhue+8jOaPkOeCvOS4uuOAjOS6uuaJjemYn+S8jeaWreWxguOAgeWQjue7p+S5j+S6uuOAjSJdLCAiYSI6IDMsICJ3IjogIuS4ieS4quivjeivtOeahOaYr+WQjOS4gOS7tuS6i++8muS6uuaJjeaOpee7reS4jeS4iuOAguW9kue6s+amguaLrOimgeWQiOW5tuWQjOexu+mhue+8jOaPkOeCvOaIkOS4gOadoeWFseaAp+ihqOi/sO+8jOaXouecgeWtl+aVsOWPiOaYvuadoeeQhuOAgiJ9LCB7InMiOiAi5LiL5YiX5ZOq56eN6KGo6L+w5pyA56ym5ZCI5b2S57qz5qaC5ous55qE5Lmm5YaZ6KaB5rGC77yfIiwgIm8iOiBbIuaAu+aLrOWPpemihui1t++8jOWIhuadoeWIl+eCue+8jOivreiogOeugOa0geWHhuehriIsICLlpKfmrrXmioTlhpnmnZDmlpnljp/or53vvIzkv53or4Hlh4bnoa4iLCAi5Zyo5qaC5ous5Lit5Yqg5YWl6Ieq5bex55qE6K+E6K665ZKM5a+5562WIiwgIueUqOaWh+WtpuWMluivreiogOa2puiJsu+8jOS9v+aWh+eroOeUn+WKqCJdLCAiYSI6IDAsICJ3IjogIuamguaLrOmimOeahOivhOWIhueci+imgeeCueOAgeadoeeQhuWSjOihqOi+vu+8muaAu+aLrCArIOWIhuadoSArIOeugOa0geWHhuehruaYr+agh+WHhuW9ouaAgeOAgueFp+aKhOS4jeeul+amguaLrO+8m+ivhOiuuuWSjOWvueetlui2heWHuumimOWei+imgeaxgu+8m+eUs+iuuuivreiogOimgeaxguactOWunuWHhuehru+8jOS4jei/veaxguaWh+WtpuWMluOAgiJ9LCB7InMiOiAi5qaC5ous44CM5Li76KaB5YGa5rOV44CN57G76aKY55uu5pe277yM562U5qGI6KaB54K55bqU5Li76KaB5LuO5p2Q5paZ5Lit5o+Q5Y+W5ZOq57G75L+h5oGv77yfIiwgIm8iOiBbIumXrumimOS4juWbsOmavueahOihqOi/sCIsICLkuJPlrrblrabogIXnmoTop4Lngrnor4TorroiLCAi5ZCE57G757uf6K6h5pWw5o2uIiwgIuWFt+S9k+S4vuaOquS4juihjOWKqO+8iOW4puWKqOS9nOeahOWPpeWtkO+8iSJdLCAiYSI6IDMsICJ3IjogIumXruWBmuazleWwseaJvuWBmuazle+8muadkOaWmeS4reOAjOW7uueri+OAgeaOqOihjOOAgee7hOe7h+OAgeW8gOWxleOAjeetieW4puWKqOS9nOeahOWPpeWtkOWwseaYr+imgeeCueadpea6kOOAgumXrumimOOAgeingueCueOAgeaVsOaNruWIhuWIq+aYr+WFtuS7lumimOWei+eahOmHh+eCueWvueixoe+8jOWIq+S4suS9jeOAgiJ9LCB7InMiOiAi5om+5Yiw55qE6KaB54K55aSq5aSa44CB6aKE6K6h5Lya6LaF5Ye65a2X5pWw6ZmQ5Yi25pe277yM5q2j56Gu55qE5aSE55CG5pa55byP5piv77yaIiwgIm8iOiBbIuWIoOWOu+asoeimgeimgeeCue+8jOWQiOW5tuWQjOexu+imgeeCue+8jOS/neeVmeaguOW/gyIsICLmiorlrZflhpnlsI/kuIDngrnvvIzlpJrlhpnkuIDkupsiLCAi5a2X5pWw6LaF5LiA54K55rKh5YWz57O777yM57un57ut5YaZIiwgIuWPquWGmeWJjeWNiumDqOWIhuadkOaWmeeahOimgeeCuSJdLCAiYSI6IDAsICJ3IjogIuWtl+aVsOaYr+ehrOe6puadn++8jOi2heWtl+aVsOimgeaJo+WIhuOAguato+ehruWBmuazleaYr+aMiemHjeimgeeoi+W6puWPluiIje+8muaguOW/g+imgeeCueS/neeVme+8jOWQjOexu+WQiOW5tu+8jOasoeimgeiIjeWOu+OAgkLjgIFDIOi/neWPjemYheWNt+inhOWIme+8m0Qg5Lya6YCg5oiQ57O757uf5oCn5ryP54K544CCIn1dfSwgeyJpZCI6ICJMMTQiLCAibW9kIjogIueUs+iuuiIsICJ0aXRsZSI6ICLnlLPorrogwrcg5a+5562W5LiO5YWs5paHIiwgIm1pbnMiOiA0NSwgInJlYWwiOiBmYWxzZSwgImludHJvIjogWyLov5nkuIDor77orrLnlLPorrrnmoTlj6blpJbkuKTkuKrpq5jpopHpopjlnovvvJrmj5Dlh7rlr7nnrZblkozotK/lvbvmiafooYzvvIjlhazmloflhpnkvZzvvInjgILlr7nnrZbpopjnu5nkvaDkuIDkuKrpl67popjvvIzorqnkvaDlhpnop6PlhrPlip7ms5XvvJvlhazmlofpopjnu5nkvaDkuIDkuKrouqvku73lkozlnLrmma/vvIzorqnkvaDlhpnkuIDnr4fpgJrnn6XjgIHlgKHorq7kuabjgIHlj5HoqIDnqL/kuYvnsbvnmoTlupTnlKjmlofjgIIiLCAi5a+5562W6aKY5YWI56C05LiA5Liq6K+v5Yy677ya5a+5562W5LiN5piv6K6p5L2g6Ieq55Sx5Y+R5oyl5b2T5biC6ZW/44CC5aW955qE5a+5562W5pyJ5LiJ5Liq5p2l5rqQ4oCU4oCU5p2Q5paZ6YeM5bey57uP5YaZ5LqG55qE5YGa5rOV44CB5oqK5p2Q5paZ6YeM55qE6Zeu6aKY5Y+N6L+H5p2l5YaZ77yI5pyJ6Zeu6aKY5bCx5pyJ5a+5562W77yJ44CB5p2Q5paZ6YeM5YW25LuW5Zyw5pa555qE57uP6aqM44CC6ISx56a75p2Q5paZ56m65oOz55qE5a+5562W77yM5aSa5Y2K6Lip5LiN5Lit6YeH54K544CCIiwgIuWvueetlueahOi0qOmHj+eci+WPr+aTjeS9nOaAp++8mumYheWNt+S6uuWIpOaWreS4gOadoeWvueetluWlveS4jeWlve+8jOWwseeci+Wug+iDveS4jeiDveiQveWcsOOAguOAjOWKoOW8uuWuo+S8oOOAjeWPquacieWPo+WPt++8jOOAjOWcqOadkeWPo+Wuo+S8oOagj+W8oOi0tOWRiuekuuOAgeavj+aciOWFpeaIt+Wuo+iusuS4gOasoeOAjeaJjeaYr+WvueetluOAguWMuuWIq+WwseWcqOacieayoeacieS4u+S9k+OAgeacieayoeacieWFt+S9k+WKqOS9nOOAgiIsICLlhazmlofpopjlhYjorqTmlofnp43lho3liqjmiYvvvJrkuI3lkIzmlofnp43moLzlvI/lkozor63msJTlrozlhajkuI3lkIzjgILpgJrnn6XmmK/kuIrnuqflr7nkuIvnuqfluIPnva7lt6XkvZzvvIzlgKHorq7kuabmmK/lj7flj6zlpKflrrbkuIDotbfooYzliqjvvIzlj5HoqIDnqL/mmK/nq5nlnKjlj7DkuIrlr7nlkKzkvJfor7Tor53jgILmlofnp43orqTplJnvvIzmoLzlvI/lkozor63msJTlsLHlhajplJnjgIIiXSwgIm1ldGhvZCI6IFsi5a+5562W5YWI5Zue6Zeu6aKY5riF5Y2V77ya5YGa6aKY6aG65bqP5piv5YWI5LuO5p2Q5paZ6YeM5oqK6Zeu6aKY5YiX5YWo77yM5YaN6YCQ5p2h6YWN5a+5562W77yM5LiA5Liq6Zeu6aKY5a+55bqU5LiA57uE5a+5562W77yM6Zeu6aKY5ryP5LqG5a+5562W5b+F54S25ryP44CCIiwgIuWvueetluS4ieadpea6kOi9ruedgOaJvu+8muadkOaWmeebtOaOpee7meS6huWBmuazleeahO+8jOaRmOWHuuadpeaUueWGme+8m+WPquaciemXrumimOeahO+8jOaKiumXrumimOWPjeaOqOaIkOWvueetlu+8iOebkeeuoee8uuS9jeWwseWGmeWBpeWFqOebkeeuoe+8ie+8m+adkOaWmemHjOacieWIq+WkhOe7j+mqjOeahO+8jOWAn+mJtOi/h+adpeOAgiIsICLmr4/mnaHlr7nnrZblhpnlhajkuInopoHntKDvvJrkuLvkvZPvvIjosIHmnaXlgZrvvInjgIHmiYvmrrXvvIjlhbfkvZPlgZrku4DkuYjvvInjgIHnm67nmoTvvIjop6PlhrPku4DkuYjpl67popjvvInjgILlhpnlrozkuIDmnaHmo4Dmn6XkuIDpgY3vvIznvLrkuLvkvZPmiJbnvLrliqjkvZznmoTooaXkuIrjgIIiLCAi5a+5562W5o6S5bqP5oyJ6YC76L6R77ya5YWI6Kej5Yaz5pyA57Sn6L+r44CB5pyA5qC55pys55qE6Zeu6aKY77yb5ZCM57G75a+5562W5ZCI5bm277yM5Yir5oqK5LiA5Lu25LqL5ouG5oiQ5LiJ5p2h5YeR5pWw44CCIiwgIuWFrOaWh+WFiOWumuagvOW8j++8muagh+mimO+8iOWFs+S6juS7gOS5iOeahOS7gOS5iOaWh+enje+8ieOAgeensOiwk++8iOWGmee7meiwge+8ieOAgeato+aWh+OAgeiQveasvu+8iOWPkeaWh+iAheOAgeaXpeacn++8ieaMieaWh+enjeWPluiIjeKAlOKAlOWPkeiogOeov+WSjOWAoeiuruS5pumHjeensOiwk+S4juato+aWh++8jOS4gOiIrOS4jeWll+WPkeaWh+acuuWFs+eahOWujOaVtOagvOW8j+OAgiIsICLmraPmlofmjInmlofnp43nu4Tnu4fvvJrpgJrnn6XmjInnvJjnlLHjgIHkuovpobnjgIHopoHmsYLlhpnvvJvlgKHorq7kuabmjInog4zmma/jgIHlgKHorq7lhoXlrrnjgIHlj7flj6zlhpnvvJvlj5HoqIDnqL/mjInpl67lgJnlvJXlhaXjgIHnu4/pqozlgZrms5XjgIHooajmgIHmlLblsL7lhpnjgILlhpnlrozpu5jor7vkuIDpgY3vvIzor63msJTopoHlg4/pgqPkuKrouqvku73or7TnmoTor53jgIIiXSwgImV4IjogeyJzIjogIuS+i+mimO+8mumSiOWvueOAjOekvuWMuueLrOWxheiAgeS6uuWwsemkkOmavuOAjeeahOmXrumimO+8jOS4i+WIl+WvueetluacgOWPr+aTjeS9nOeahOaYr++8miIsICJvIjogWyLlhajnpL7kvJrpg73opoHlhbPlv4Pni6zlsYXogIHkuroiLCAi5L6d5omY56S+5Yy66aOf5aCC5byA6K6+6ICB5bm06aSQ5qGM77yM5a+56KGM5Yqo5LiN5L6/55qE6ICB5Lq65o+Q5L6b6YCB6aSQ5LiK6Zeo5pyN5Yqh77yM5bm257uZ5LqI6YCC5b2T6KGl6LS0IiwgIuWkp+WKm+W8mOaJrOWwiuiAgeaVrOiAgeeahOS8oOe7n+e+juW+tyIsICLorqnogIHkurroh6rlt7Hmg7Plip7ms5Xop6PlhrPlkIPppa3pl67popgiXSwgImEiOiAxLCAidyI6ICJCIOacieaYjuehruS4u+S9k++8iOekvuWMuumjn+Wggu+8ieOAgeWFt+S9k+aJi+aute+8iOiAgeW5tOmkkOahjCArIOmAgemkkCArIOihpei0tO+8ie+8jOiDveiQveWcsOaJp+ihjOOAgkHjgIFDIOmDveaYr+WPo+WPt+W8j+ihqOaAge+8jOayoeacieWFt+S9k+WBmuazle+8m0Qg5piO5pi+5LiN5ZCI6aKY5oSP44CCIn0sICJleDIiOiB7InMiOiAi5L6L6aKY5LqM77ya6KaB5YaZ5LiA5Lu944CK5YWz5LqO5Y+s5byA56S+5Yy6546v5aKD5pW05rK75bel5L2c5Lya6K6u55qE6YCa55+l44CL77yM5q2j5paH5pyA5oGw5b2T55qE57uT5p6E5piv77yaIiwgIm8iOiBbIuWFiOaKkuaDhe+8jOWGjeWPmeS6i++8jOacgOWQjuiuruiuuiIsICLnvJjnlLHvvIjkuLrku4DkuYjlvIDkvJrvvIkrIOS6i+mhue+8iOaXtumXtOOAgeWcsOeCueOAgeWPguS8muS6uuWRmOOAgeiurumimO+8iSsg6KaB5rGC77yI5YeG5aSH5LiO6JC95a6e77yJIiwgIuWPquWGmeS8muiuruaXtumXtOWSjOWcsOeCuSIsICLpgJrnr4fpmJDov7Dnjq/looPmlbTmsrvnmoTph43opoHmhI/kuYkiXSwgImEiOiAxLCAidyI6ICLnrKzkuIDmraXorqTmlofnp43vvJrov5nmmK/pgJrnn6XvvIzmraPmlofnu5PmnoTmnInpgJrooYzop4TojIPjgILnrKzkuozmraXpgJDpobnlr7nnhafvvJrpgJrnn6XmraPmlofkuIDoiKzljIXmi6znvJjnlLHvvIjkuLrku4DkuYjlj5HpgJrnn6XvvInjgIHkuovpobnvvIjml7bpl7TjgIHlnLDngrnjgIHlj4LkvJrkurrlkZjjgIHkvJrorq7orq7popjvvInjgIHopoHmsYLvvIjlpoLkvZXokL3lrp7jgIHlh4blpIfku4DkuYjvvInvvIxCIOato+aYr+i/meS4que7k+aehOOAgkEg55qE5oqS5oOF5Y+Z5LqL5piv5pWj5paH5YaZ5rOV77ybQyDlj6rlianml7bpl7TlkozlnLDngrnvvIznvLrkuoborq7popjlkozopoHmsYLvvIzlt6XkvZzml6Dms5XokL3lrp7vvJtEIOmAmuevh+iusuaEj+S5ie+8jOayoeac",
    "ieWPr+aJp+ihjOeahOS/oeaBr+OAguaJgOS7pemAiSBC44CCIn0sICJ0cmFwcyI6IFsi5a+5562W6YeM5Ye6546w44CM5o+Q6auY6K6k6K+G44CB5Yqg5by66aKG5a+844CB5Yqg5aSn5Yqb5bqm44CN6L+Z57G75LiH6IO95Y+l77yM5Y2V54us5oiQ5p2h5Z+65pys5LiN5b6X5YiG77yM5b+F6aG76JC95Yiw5YW35L2T5Yqo5L2c5LiK44CCIiwgIuWPkeiogOeov+OAgeWAoeiuruS5puS4gOiIrOS4jeWGmeWPkeaWh+acuuWFs+mCo+Wll+WujOaVtOagvOW8j++8m+i0r+W9u+aJp+ihjOmimOWFiOWIpOaWreaWh+enje+8jOWGjeWGs+WumuagvOW8j+imgee0oOOAgiIsICLlr7nnrZbkuI3og73otorkvY3vvJrpopjnm67orqnkvaDku6XmnZHlubLpg6jjgIHnpL7ljLrlt6XkvZzkurrlkZjnmoTouqvku73mj5Dlr7nnrZbvvIzlsLHkuI3og73lhpnjgIzlrozlloTlm73lrrbnq4vms5XjgI3ov5nnsbvotoXlh7rogYzmnYPnmoTmnaHnm67vvIzouqvku73lhrPlrprlr7nnrZbnmoTovrnnlYzjgIIiXSwgInN1bSI6ICLlr7nnrZbpopjlhYjliJfpl67popjlho3phY3lr7nnrZbvvIzmr4/mnaHlhpnlhajkuLvkvZPjgIHmiYvmrrXjgIHnm67nmoTvvIzmnaXmupDkuI3lh7rmnZDmlpnvvJvlhazmlofpopjlhYjorqTmlofnp43lho3lrprmoLzlvI/lkozmraPmlofnu5PmnoTvvIzor63msJTopoHlr7nouqvku73jgILnqbrllorlj6Plj7flkozmoLzlvI/plJnkvY3mmK/ov5nkuKTnsbvpopjmnIDlpKfnmoTkuKLliIbngrnjgIIiLCAicXVpeiI6IFt7InMiOiAi6ZKI5a+544CM5Yac5p2R55Sf5rS75Z6D5Zy+6ZqP5oSP5YC+5YCS44CN55qE6Zeu6aKY77yM5LiL5YiX5a+5562W5pyA5Y+v5pON5L2c55qE5piv77yaIiwgIm8iOiBbIuS4jeaWreaPkOmrmOWGnOawkeeahOeOr+S/nee0oOi0qCIsICLmjInmnZHluoTop4TmqKHphY3lu7rlnoPlnL7mlLbpm4bngrnvvIzlrp7ooYzjgIzmiLfliIbnsbvjgIHmnZHmlLbpm4bjgIHplYfovazov5DjgI3vvIzlubblsIblnoPlnL7msrvnkIbnurPlhaXmnZHop4TmsJHnuqYiLCAi6L+b5LiA5q2l5Yqg5aSn5a6j5Lyg5pWZ6IKy5Yqb5bqmIiwgIuiuqeWeg+WcvuiHqueEtumZjeino+OAgeiHqueUn+iHqueBrSJdLCAiYSI6IDEsICJ3IjogIkIg57uZ5Ye65LqG6K6+5pa96YWN572u44CB6L+Q6KGM5py65Yi25ZKM5Yi25bqm57qm5p2f77yM5YW35L2T5Y+v5omn6KGM44CCQeOAgUMg5YGc55WZ5Zyo5a6j5Lyg5Y+j5Y+35bGC6Z2i77ybRCDkuI3mmK/lr7nnrZbjgIIifSwgeyJzIjogIuWAoeiuruS5pueahOe7k+WwvumDqOWIhumAmuW4uOW6lOivpeWGmeS7gOS5iO+8nyIsICJvIjogWyLlhbfkvZPnmoTooYzmlL/lkb3ku6TlkozlpITnvZrmjqrmlr0iLCAi5oqK572y5ZCN5ZKM5pel5pyf5YaZ5Zyo5qCH6aKY5LiK5pa5IiwgIuWPkeWHuuWPt+WPrOS4juWRvOWQge+8jOm8k+WKqOWkp+WutuihjOWKqOi1t+adpSIsICLnvZfliJflgKHorq7ljZXkvY3nmoTljoblj7Lmsr/pnakiXSwgImEiOiAyLCAidyI6ICLlgKHorq7kuabnmoTnm67nmoTmmK/liqjlkZjlgKHorq7lr7nosaHlhbHlkIzooYzliqjvvIznu5PlsL7ku6Xlj7flj6zjgIHlkbzlkIHmlLbmnZ/mmK/mlofnp43nibnngrnjgILlkb3ku6TlpITnvZrmmK/ooYzmlL/mlofkuabnmoTor63msJTvvIzkuI7lgKHorq7kuabkuI3nrKbjgIIifSwgeyJzIjogIuWcqOe7j+mqjOS6pOa1geS8muS4iuWPkeiogO+8jOWPkeiogOeov+W8gOWktOacgOaBsOW9k+eahOWGmeazleaYr++8miIsICJvIjogWyLnm7TmjqXnvZfliJfmnKzljZXkvY3nmoTlkITpobnmlbDmja4iLCAi56ew6LCT6Zeu5YCZ44CB6Ieq5oiR5LuL57uN77yM5bm254K55piO5Y+R6KiA5Li76aKYIiwgIuWFiOiusuS4gOS4quS4juS4u+mimOaXoOWFs+eahOeskeivnea0u+i3g+awlOawmyIsICLku6XjgIzmoLnmja7kuIrnuqfmlofku7bnsr7npZ7jgI3lvIDlpLTluIPnva7ku7vliqEiXSwgImEiOiAxLCAidyI6ICLlj5HoqIDnqL/pnaLlkJHnjrDlnLrlkKzkvJfvvIzlvIDlpLTopoHmnInnp7DosJPlkozpl67lgJnvvIzkuqTku6Pouqvku73kuI7kuLvpopjvvIzoh6rnhLblvJXlhaXmraPmlofjgIJBIOeUn+ehrO+8jEMg6LeR6aKY77yMRCDmmK/pooblr7zorrLor53luIPnva7lt6XkvZznmoTlj6PlkLvvvIzkuI3lkIjlj5HoqIDlnLrmma/jgIIifSwgeyJzIjogIuadkOaWmeS4reW3suacieaYjuehruWItuW6pu+8jOS9huaJp+ihjOS4jeWIsOS9jeOAgeiQveWunuaJk+aKmOaJo+OAguaPkOWvueetluaXtuacgOaBsOW9k+eahOWGmeazleaYr++8miIsICJvIjogWyLlj6botbfngonngbbvvIzmj5Dlh7rkuIDlpZflhajmlrDnmoTliLbluqYiLCAi5Zu057uV5omn6KGM546v6IqC5YaZ77ya57uG5YyW6LSj5Lu75YiG5bel44CB5by65YyW55uR552j5qOA5p+l5LiO6ICD5qC46Zeu6LSjIiwgIuW/veeVpei/meS4gOmXrumimO+8jOWPquWGmeWFtuS7lumXrumimCIsICLlnKjlr7nnrZbkuK3lj6rph43lpI3pl67popjvvIzkuI3lhpnlgZrms5UiXSwgImEiOiAxLCAidyI6ICLpl67popjlh7rlnKjmiafooYzvvIzlr7nnrZblsLHopoHlr7nlh4bmiafooYzvvJrliIblt6XjgIHnm5HnnaPjgIHogIPmoLjpg73mmK/miafooYznjq/oioLnmoTmipPmiYvjgILlj6bnq4vmlrDliLbluqbnrZTpnZ7miYDpl67vvJtD44CBRCDnrYnkuo7mlL7lvIPov5nkuKrph4fngrnjgIIifSwgeyJzIjogIuS4gOS7vemAmuefpeeahOato+aWh+S4gOiIrOWMheaLrOWTquS4iemDqOWIhu+8nyIsICJvIjogWyLnvJjnlLHjgIHkuovpobnjgIHopoHmsYIiLCAi5oqS5oOF44CB5Y+Z5LqL44CB6K6u6K66IiwgIuagh+mimOOAgeebruW9leOAgemZhOWImSIsICLog4zmma/jgIHnu5PorrrjgIHpmYTku7YiXSwgImEiOiAwLCAidyI6ICLpgJrnn6XmraPmlofnmoTpgJrooYznu5PmnoTmmK/vvJrlhYjlhpnlj5Hlh7rpgJrnn6XnmoTnvJjnlLHvvIjkuLrku4DkuYjlj5HvvInvvIzlho3lhpnpgJrnn6XkuovpobnvvIjlhbfkvZPlip7ku4DkuYjvvInvvIzmnIDlkI7lhpnmiafooYzopoHmsYLvvIjmgI7kuYjokL3lrp7jgIHml7bpmZDnrYnvvInjgIIifV19LCB7ImlkIjogIkwxNSIsICJtb2QiOiAi6KiA6K+t55CG6KejIiwgInRpdGxlIjogIue7huiKguWIpOaWreS4juagh+mimOmAieaLqSIsICJtaW5zIjogNDUsICJyZWFsIjogZmFsc2UsICJpbnRybyI6IFsi6L+Z5LiA6K++5piv54mH5q616ZiF6K+755qE5Y+m5aSW5Lik5Liq5bi46KeB6aKY5Z6L44CC57uG6IqC5Yik5pat6aKY57uZ5L2g5LiA5q616K+d5ZKM5Zub5Liq6K+05rOV77yM6K6p5L2g5Yik5pat5ZOq5Liq6K+05rOV5LiO5Y6f5paH55u456ym77yI5oiW5LiN55u456ym77yJ77yb5qCH6aKY6YCJ5oup6aKY6K6p5L2g57uZ5paH5q616YCJ5LiA5Liq5pyA5ZCI6YCC55qE5qCH6aKY44CC5Lik57G76aKY6YO95LiN6Zq+77yM5L2G6YO954m55Yir6IO95oyW5Z2R77yM5piv6KiA6K+t6YeM6ZSZ6K+v546H5YGP6auY55qE6YOo5YiG44CCIiwgIue7huiKgumimOeahOacrOi0qOaYr+aguOWvue+8muavj+S4qumAiemhuemDveaYr+S4gOWPpeWPr+S7peWbnuWOn+aWh+mqjOivgeeahOivne+8jOWvueW+l+S4iuWwseaYr+WvueeahO+8jOWvueS4jeS4iuWwseaYr+iiq+aUueWKqOi/h+eahOOAguaUueWKqOeahOaJi+azleWwseWbm+enje+8muWBt+aNouamguW/teOAgeaJqeWkp+aIlue8qeWwj+iMg+WbtOOAgeaUueWPmOaXtuaAgeOAgeWHreepuue8lumAoO+8jOi/meS4gOivvueahOaWueazleWwseaYr+S4k+mXqOWvueS7mOi/meWbm+enjeaJi+azleOAgiIsICLmoIfpopjpopjnmoTmnKzotKjmmK/mpoLmi6zliqDmj5DngrzvvJrmoIfpopjml6LopoHnvankvY/mlofmrrXorrLnmoTlr7nosaHvvIzlj4jopoHluKbkuIrkvZzogIXnmoTokL3ngrnvvIjmmK/ku4vnu43jgIHmmK/lkbzlkIHjgIHov5jmmK/orabnpLrvvInjgILlj6rmpoLmi6znjrDosaHnmoTmoIfpopjlvoDlvoDlt67kuIDlj6PmsJTjgIIiLCAi5Lik57G76aKY5pyJ5Liq5YWx5ZCM55qE57qq5b6L77ya5LiA5YiH5Lul5Y6f5paH5Li65YeG44CC6YCJ6aG56K+05b6X5YaN5ZCI5oOF55CG77yM5Y6f5paH5rKh5pyJ77yM5bCx5piv6ZSZ55qE77yb5Y6f5paH6K+05b6X5YaN5LiN6LW355y877yM5Lmf5piv5a+555qE44CCIl0sICJtZXRob2QiOiBbIue7huiKgumimOmAkOmhueWumuS9je+8muS4jeimgemAmuivu+S4gOmBjeWHreWNsOixoemAie+8jOaKiuWbm+S4qumAiemhuemAkOS4quaLv+WbnuWOn+aWh+aJvuWvueW6lOWPpe+8jOaJvuWIsOWOn+WPpeWGjemAkOivjeavlOWvueOAgiIsICLmr5Tlr7nnm6/lm5vlpITvvJrkuLvkvZPmjaLmsqHmjaLjgIHojIPlm7Tlj5jmsqHlj5jvvIjpg6jliIblj5jlhajpg6jjgIHlj6/og73lj5jlv4XnhLbvvInjgIHml7bmgIHlj5jmsqHlj5jvvIjlsIbopoHlj5jlt7Lnu4/vvInjgIHmnInmsqHmnInljp/mlofmoLnmnKzmsqHmj5DnmoTlhoXlrrnjgIIiLCAi5bim57ud5a+56K+N55qE6YCJ6aG55YWI5a2Y55aR77ya44CM5YWo6YOo44CB5omA5pyJ44CB5b275bqV44CB5ZSv5LiA44CB5a6M5YWo44CN5Ye6546w5pe277yM5LyY5YWI5Zue5Y6f5paH5qC45a+577yM5Y2B5pyJ5YWr5Lmd5piv6IyD5Zu06KKr5omp5aSn5LqG44CCIiwgIumXruazleWFiOeci+a4he+8mumXruOAjOivtOazleato+ehrueahOaYr+OAjemAieWvueeahO+8jOmXruOAjOivtOazlemUmeivr+eahOaYr+OAjemAiemUmeeahO+8jOWcqOmimOW5suS4iuaKiuOAjOmUmeivr+OAjeS4pOS4quWtl+WciOWHuuadpe+8jOmYsuatouaDr+aAp+mAieWPjeOAgiIsICLmoIfpopjpopjkuKTmraXnrZvvvJrlhYjnnIvkuLvpopjlr7nosaHlr7nkuI3lr7nvvIjmlofmrrXorrLku4DkuYjvvIzmoIfpopjlv4Xpobvlh7rnjrDku4DkuYjvvInvvIzlho3nnIvokL3ngrnlh4bkuI3lh4bvvIjkvZzogIXmmK/ku4vnu43nu4/pqozov5jmmK/lj5Hlh7rlkbzlkIHvvInvvIzkuKTlhbPpg73ov4fnmoTmiY3mmK/mnIDkvbPmoIfpopjjgIIiLCAi5qCH6aKY57qg57uT5pe26YCJ5pu05YW35L2T55qE77ya5aSq5a695rOb55qE5qCH6aKY77yI5q+U5aaC44CM6LCI5Y+R5bGV44CN77yJ572p5LiN5L2P5paH5q6177yM5aSq56qE55qE5Y+q5oqT5L2P5LiA5Liq5LqL5L6L77yM6YO95LiN5aaC5a+56LGh5Yqg6JC954K56b2Q5YWo55qE6YKj5Liq44CCIl0sICJleCI6IHsicyI6ICLkvovpopjvvJrmn5DluILlnKjogIHml6flsI/ljLrmlLnpgKDkuK3lkIzmraXphY3lu7rnpL7ljLrpo5/loILvvIzogIHkurrmraXooYzljYHliIbpkp/lsLHog73lkIPkuIrng63kuY7ppa3vvIzku7fmoLzov5jmnInooaXotLTjgILov5DokKXkuIDlubTmnaXvvIzpo5/loILml6XlnYfmjqXlvoUgMzAwIOWkmuS6uuasoe+8jOWRqOi+ueWwj+mkkOmmhueahOeUn+aEj+WPjeiAjOS5n+WlveS6hui1t+adpeKAlOKAlOS4jeWwkeW5tOi9u+S6uuS4i+ePreWQjumhuui3r+WwseadpeWQg+mlreOAgui/meauteaWh+Wtl+acgOmAguWQiOeahOagh+mimOaYr++8miIsICJvIjogWyLogIHml6flsI/ljLrmlLnpgKDlhajpnaLmj5DpgJ8iLCAi56S+5Yy66aOf5aCC5pqW6IOD5pu05pqW5b+DIiwgIuWwj+mkkOmmhueUn+aEj+i2iuadpei2iuWlvSIsICLogIHlubTkurrlkIPppa3pl67popjlvbvlupXop6PlhrMiXSwgImEiOiAxLCAidyI6ICLmlofmrrXkuLvpopjmmK/npL7ljLrpo5/loILvvIzokL3ngrnmmK/lroPnu5nogIHkurrlkozlkajovrnluKbmnaXnmoTlpb3lpITvvIzjgIzmmpbog4Pmm7Tmmpblv4PjgI3kuKTlpLTpg73nvankvY/kuobjgIJBIOayoeeCueWHuumjn+Wggu+8m0Mg5Y+q5oqT5pyr5bC+55qE57uG6IqC77ybRCDnmoTjgIzlvbvlupXop6PlhrPjgI3ljp/mlofmsqHor7TvvIzov4flpLTkuobjgIIifSwgImV4MiI6IHsicyI6ICLkvovpopjkuozvvJrmn5Dljr/lvJXov5vkvJjotKjnqLvnp43lkI7vvIzmsLTnqLvkuqnkuqfmj5Dpq5jkuobkuKTmiJDjgILkvYbnlLHkuo7phY3lpZfng5jlubLorr7mlr3kuI3otrPvvIzk",
    "uLDmlLblraPku43mnInkuI3lsJHnqLvosLflm6Dmmb7mmZLkuI3lj4rogIzpnInlj5jjgILmoLnmja7ov5nmrrXmloflrZfvvIzkuIvliJfor7Tms5XmraPnoa7nmoTmmK/vvJoiLCAibyI6IFsi6K+l5Y6/5rC056i75Lqp5Lqn5o+Q6auY5LqG5LiJ5oiQIiwgIueou+iwt+mcieWPmOaYr+WboOS4uueou+enjei0qOmHj+W3riIsICLng5jlubLorr7mlr3kuI3otrPmmK/kuLDmlLblkI7nmoTpmr7popjkuYvkuIAiLCAi6K+l5Y6/55qE5rC056i75YWo6YOo6ZyJ5Y+YIl0sICJhIjogMiwgInciOiAi56ys5LiA5q2l5piO56Gu5pa55rOV77ya57uG6IqC6aKY6YCQ6aG55Zue5Y6f5paH5a6a5L2N5q+U5a+544CCQSDor7Tkuqnkuqfmj5Dpq5jkuInmiJDvvIzljp/mlofmmK/kuKTmiJDvvIzmlbDlrZfooqvmlLnvvIzplJnjgIJCIOivtOmcieWPmOaYr+WboOS4uueou+enjei0qOmHj+W3ru+8jOWOn+aWh+ivtOW8lei/m+eahOaYr+S8mOi0qOeou+enje+8jOmcieWPmOWOn+WboOaYr+aZvuaZkuS4jeWPiuOAgeeDmOW5suiuvuaWveS4jei2s++8jOW8oOWGoOadjuaItO+8jOmUmeOAgkMg6K+054OY5bmy6K6+5pa95LiN6Laz5piv5Liw5pS25ZCO55qE6Zq+6aKY5LmL5LiA77yM5LiO5Y6f5paH44CM6YWN5aWX54OY5bmy6K6+5pa95LiN6Laz77yM5LuN5pyJ56i76LC36ZyJ5Y+Y44CN5a6M5YWo5a+55bqU77yM5a+544CCRCDor7TmsLTnqLvlhajpg6jpnInlj5jvvIzljp/mlofmmK/jgIzkuI3lsJHjgI3vvIzojIPlm7TooqvmianlpKfvvIzplJnjgILmiYDku6XpgIkgQ+OAgiJ9LCAidHJhcHMiOiBbIue7huiKgumimOmHjOW4puOAjOWFqOmDqOOAgeaJgOacieOAgeW9u+W6leOAgeWUr+S4gOOAjeeahOmAiemhueWFiOaJk+S4qumXruWPt++8jOWOn+aWh+W+gOW+gOWPquivtOS6humDqOWIhuaIluWPr+iDveOAgiIsICLpl67jgIzor7Tms5XplJnor6/nmoTmmK/jgI3ml7bliKvmjInmg6/mgKfpgInlr7nnmoTvvJrlhYjmiorlm5vkuKrpgInpobnpgJDkuKrliKTnnJ/lgYfvvIzlho3pgInpgqPkuKrlgYfnmoTjgIIiLCAi57uG6IqC6aKY6YeM44CM57qm44CB5bem5Y+z44CB5aSn5aSa44CB6YOo5YiG44CN6L+Z57G75qih57OK6K+N6KKr5oKE5oKE5Yig5o6J77yM6YCJ6aG55bCx5LuO5a+55Y+Y6ZSZ77ya5Y6f5paH6K+044CM5aSn5aSa44CN77yM6YCJ6aG56K+044CM6YO944CN77yM5LiA5a2X5LmL5beu5oCn6LSo5YWo5Y+Y44CCIl0sICJzdW0iOiAi57uG6IqC6aKY6YCQ6aG55Zue5Y6f5paH5qC45a+577yM5LiT6Ziy5YG35o2i5qaC5b+144CB5YG35o2i6IyD5Zu044CB5YG35o2i5pe25oCB44CB5peg5Lit55Sf5pyJ5Zub56eN5omL5rOV77yM57ud5a+56K+N6YCJ6aG55YWI5a2Y55aR77yb5qCH6aKY6aKY6KaB5ZCM5pe2572p5L2P5Li76aKY5a+56LGh5ZKM5L2c6ICF6JC954K544CC5Lik57G76aKY6YO95Y+q6K6k5Y6f5paH77yM5LiN6K6k5oOF55CG44CCIiwgInF1aXoiOiBbeyJzIjogIui/keW5tOadpe+8jOWkmuWcsOWcqOiAgeaXp+Wwj+WMuuaUuemAoOS4reWQjOatpeW7uuiuvuWPo+iii+WFrOWbreOAgui/meS6m+WFrOWbremdouenr+iZveWwj++8jOWNtOWkp+WkmumAieWdgOWcqOWxheawkeatpeihjCA1IOWIhumSn+WPr+i+vueahOS9jee9ru+8jOW5tumFjeacieWBpei6q+WZqOadkOWSjOS8kemXsuW6p+akheOAguiwg+afpeaYvuekuu+8jOWPo+iii+WFrOWbreW7uuaIkOWQju+8jOWRqOi+ueWxheawkeaXpeWdh+aIt+Wklua0u+WKqOaXtumXtOaYjuaYvuWinuWKoOOAguagueaNrui/meauteaWh+Wtl++8jOS4i+WIl+ivtOazleato+ehrueahOaYr++8miIsICJvIjogWyLlj6Pooovlhazlm63nmoTpnaLnp6/pg73lvojlpKciLCAi5Y+j6KKL5YWs5Zut5aSa5bu65Zyo5bGF5rCR5q2l6KGM5Y+v6L6+55qE5L2N572uIiwgIuWPo+iii+WFrOWbreW7uuaIkOWQjuWxheawkeaIt+Wklua0u+WKqOaXtumXtOWHj+WwkSIsICLlj6Pooovlhazlm63lj6rphY3lpIfkuoblgaXouqvlmajmnZAiXSwgImEiOiAxLCAidyI6ICJCIOS4juWOn+aWh+OAjOWkp+WkmumAieWdgOWcqOWxheawkeatpeihjCA1IOWIhumSn+WPr+i+vueahOS9jee9ruOAjeWujOWFqOWvueW6lOOAgkEg5LiO44CM6Z2i56ev6Jm95bCP44CN55u45Y+N77ybQyDkuI7jgIzmmI7mmL7lop7liqDjgI3nm7jlj43vvJtEIOa8j+S6huWOn+aWh+W5tuWIl+eahOS8kemXsuW6p+akhe+8jOOAjOWPquOAjeWtl+aKiuiMg+WbtOivtOeqhOS6huOAgiJ9LCB7InMiOiAi5Li65YeP5bCR5b+r6YCS5YyF6KOF5rWq6LS577yM5aSa5a6255S15ZWG5LyB5Lia5byA5aeL5L2/55So5Y+v5b6q546v5b+r6YCS566x77ya566x5a2Q55Sx6ICQ55So5p2Q5paZ5Yi25oiQ77yM5raI6LS56ICF562+5pS25ZCO55Sx5b+r6YCS5ZGY5Zue5pS277yM5riF5rSX5raI5q+S5ZCO5YaN5qyh5oqV5YWl5L2/55So44CC6K+V54K55LiA5bm077yM5Y2V5Liq566x5a2Q5bmz5Z2H5b6q546v5L2/55SoIDgg5qyh77yM6K+V54K55Yy65Z+f55qE57q4566x55So6YeP5piO5pi+5LiL6ZmN44CC6L+Z5q615paH5a2X5pyA6YCC5ZCI55qE5qCH6aKY5piv77yaIiwgIm8iOiBbIuWPr+W+queOr+W/q+mAkueuseWKqeWKm+WMheijheWHj+mHjyIsICLlv6vpgJLooYzkuJrop4TmqKHmjIHnu63mianlpKciLCAi5raI6LS56ICF5LiN5YaN5L2/55So57q4566xIiwgIuW/q+mAkuWbnuaUtuermeeCuemBjeW4g+WFqOWbvSJdLCAiYSI6IDAsICJ3IjogIuaWh+auteiusueahOaYr+WPr+W+queOr+W/q+mAkueuseeahOWBmuazleWSjOWHj+mHj+aViOaenO+8jEEg5oqK5Li76aKY5a+56LGh5ZKM6JC954K56YO9572p5L2P5LqG44CCQuOAgUQg5Y6f5paH6YO95rKh5pyJ5o+Q77ybQyDnmoTjgIzkuI3lho3kvb/nlKjjgI3kuI7jgIznurjnrrHnlKjph4/mmI7mmL7kuIvpmY3jgI3kuI3mmK/kuIDlm57kuovvvIzov4flpLTkuobjgIIifSwgeyJzIjogIuiHquS7iuW5tOaakeacn+i1t++8jOecgeWNmueJqemmhuavj+WRqOS6lOOAgeWRqOWFreW7tuaXtuW8gOaUvuiHsyAyMSDml7bvvIzlubblop7orr7lpJzpl7TorrLop6PlnLrmrKHjgILlu7bml7bmnJ/pl7TvvIzmlofliJvllYblupflkIzmraXokKXkuJrvvIzkvYblupPmiL/ljLrln5/kuI3lr7nlpJblvIDmlL7jgILmoLnmja7ov5nmrrXmloflrZfvvIzkuIvliJfor7Tms5XplJnor6/nmoTmmK/vvJoiLCAibyI6IFsi5ZGo5LqU5Y+v5Lul5Y+C6KeC6IezIDIxIOaXtiIsICLlu7bml7bmnJ/pl7Tlop7orr7kuoblpJzpl7TorrLop6MiLCAi5paH5Yib5ZWG5bqX5Zyo5bu25pe25pyf6Ze06JCl5LiaIiwgIuW6k+aIv+WMuuWfn+WcqOWknOmXtOWvueWkluW8gOaUviJdLCAiYSI6IDMsICJ3IjogIuacrOmimOmAieivtOazlemUmeivr+eahOS4gOmhueOAguWOn+aWh+aYjuehruivtOW6k+aIv+WMuuWfn+S4jeWvueWkluW8gOaUvu+8jEQg5LiO5Y6f5paH5q2j5aW955u45Y+N44CCQeOAgULjgIFDIOmDveiDveWcqOWOn+aWh+mHjOaJvuWIsOWvueW6lOihqOi/sOOAgiJ9LCB7InMiOiAi5YCf5Yqp5Y2r5pif6YGl5oSf5oqA5pyv77yM5Yac5Lia6YOo6Zeo5Y+v5Lul5a6a5pyf6I635Y+W5aSn6IyD5Zu055qE5L2c54mp6ZW/5Yq/5b2x5YOP77yM5Y+K5pe25Y+R546w55eF6Jmr5a6z5ZKM5pex5oOF44CC6L+Z6aG55oqA5pyv5bCx5YOP57uZ5Yac55Sw6KOF5LiK5LqG44CM5Y2D6YeM55y844CN77yM5Z2Q5Zyo5Yqe5YWs5a6k6YeM5bCx6IO95o6M5o+h5Y2D6YeM5LmL5aSW55qE5bqE56i85oOF5Ya144CC5paH5q615Lit44CM5Y2D6YeM55y844CN5oyH55qE5piv77yaIiwgIm8iOiBbIuS4gOenjeinguWvn+WGnOeUsOeahOacm+i/nOmVnCIsICLog73ov5zot53nprvnm5HmtYvlhpznlLDmg4XlhrXnmoTpgaXmhJ/mioDmnK8iLCAi6LSf6LSj5Za35rSS5L2c5Lia55qE5peg5Lq65py6IiwgIuaPkOWJjemihOaKpeWkqeawlOeahOawlOixoeezu+e7nyJdLCAiYSI6IDEsICJ3IjogIuOAjOWNg+mHjOecvOOAjeaYr+avlOWWu+ivtOazle+8jOaMh+S7o+eahOWwseaYr+WJjeaWh+eahOWNq+aYn+mBpeaEn+aKgOacr++8mui/nOi3neemu+OAgeWkp+iMg+WbtOWcsOebkea1i+S9nOeJqemVv+WKv+OAgkEg5piv5a2X6Z2i6K+v6K+777ybQ+OAgUQg5Y6f5paH6YO95rKh5pyJ5Ye6546w44CCIn0sIHsicyI6ICLmn5DnpL7ljLogNjAg5bKB5Lul5LiK6ICB5Lq65Y2g5bGF5rCR5oC75pWw55qE5Lik5oiQ77yM5YW25Lit5Y+C5Yqg6L+H5pm66IO95omL5py65Z+56K6t55qE6ICB5Lq65Y2g6ICB5Lq65oC75pWw55qE5LiA5Y2K44CC5qC55o2u6L+Z5q615paH5a2X77yM5Y+v5Lul5o6o5Ye677yaIiwgIm8iOiBbIuWPguWKoOWfueiureeahOiAgeS6uue6puWNoOWxheawkeaAu+aVsOeahOS4gOaIkCIsICLlj4LliqDln7norq3nmoTogIHkurrnuqbljaDlsYXmsJHmgLvmlbDnmoTkuKTmiJAiLCAi5YWo56S+5Yy65LiA5Y2K5bGF5rCR5Y+C5Yqg5LqG5Z+56K6tIiwgIuayoeacieWPguWKoOWfueiureeahOiAgeS6uuS4jeS8mueUqOaZuuiDveaJi+acuiJdLCAiYSI6IDAsICJ3IjogIuS4pOaIkCDDlyDkuIDljYogPSDkuIDmiJDvvIxBIOato+ehruOAgkIg5oqK5Z+65pWw5byE6ZSZ5LqG77yI5Lik5oiQ5piv6ICB5Lq65Y2g5bGF5rCR55qE5q+U5L6L77yJ77ybQyDnmoTkuIDljYrmmK/ljaDogIHkurrmgLvmlbDnmoTkuIDljYrvvIzkuI3mmK/ljaDlsYXmsJHnmoTkuIDljYrvvJtEIOWOn+aWh+ayoeivtO+8jOWxnuS6juaXoOS4reeUn+acieOAgiJ9XX0sIHsiaWQiOiAiTDE2IiwgIm1vZCI6ICLliKTmlq3mjqjnkIYiLCAidGl0bGUiOiAi55yf5YGH5o6o55CG5LiO5py057Sg6YC76L6RIiwgIm1pbnMiOiA1MCwgInJlYWwiOiBmYWxzZSwgImludHJvIjogWyLov5nkuIDor77mmK/pgLvovpHliKTmlq3ph4zmnIDlg4/muLjmiI/nmoTkuIDnsbvjgILnnJ/lgYfmjqjnkIbvvJrlh6DkuKrkurror7Tor53vvIzlt7Lnn6XlhbbkuK3lj6rmnInkuIDlj6XvvIjmiJblh6Dlj6XvvInmmK/nnJ/or53vvIzorqnkvaDmjqjlh7rkuovlrp7jgILmnLTntKDpgLvovpHvvJrnu5nkvaDkuIDloIbmnaHku7bvvIzorqnkvaDmiorkurrnianjgIHnianlk4HjgIHlkI3mrKHkuIDkuIDlr7nlupTotbfmnaXjgILkuKTnsbvpopjpg73kuI3pnIDopoHlhazlvI/vvIzpnIDopoHnmoTmmK/nqoHnoLTlj6PjgIIiLCAi5YWI55CG6Kej5LiA5Liq5qC45b+D5qaC5b+177ya55+b55u+5YWz57O744CC44CM5Yag5Yab5piv5LmZ44CN5ZKM44CM5Yag5Yab5LiN5piv5LmZ44CN5bCx5piv5LiA5a+555+b55u+4oCU4oCU5Lik6ICF5b+F5pyJ5LiA55yf5LiA5YGH77yM5LiN5aSa5LiN5bCR44CC55yf5YGH6aKY55qE5p2h5Lu277yI5Y+q5pyJ5LiA55yf44CB5Y+q5pyJ5LiA5YGH77yJ5Yeg5LmO5oC75piv5YWI55So5Zyo55+b55u+5a+56Lqr5LiK77yM6L+Z5piv5Lmd5oiQ55yf5YGH6aKY55qE56qB56C05Y+j44CCIiwgIuactOe0oOmAu+i+keeahOaguOW/g+amguW/teaYr+OAjOehruWumuS/oeaBr+OAje+8muadoeS7tumHjOiDveebtOaOpemSieatu+S4gOS4quS9jee9ruOAgeaIluaOkumZpOS4gOWkp+WNiuWPr+iDveaAp+eahOmCo+WPpeivneOAguavlOWmguOAjOS4geaYr+acgOWQjuS4gOWQjeOAjeebtOaOpeWNoOaOieesrOWbm+WQje+8jOWJqeS4i+eahOmAieaLqeeri+WIu+WPmOWwkeOAguS7juacgOehruWumueahOadoeS7tuWFpeaJi++8jOaYr+i/meexu+mimOeahOmAmueUqOaJk+azleOAgiIsICLkuKTnsbvpopjov5jmnInkuKrlhbHlkIznmoTmlLblsL7liqjkvZzvvJrmjqjlh7rnu5PorrrlkI7kuIDlrprku6Plm57ljrvpqoznrpfkuIDpgY3vvIznnJ/or53kurrmlbDlr7nkuI3lr7njgIHmr4/kuKrmnaHku7bmu6HkuI3mu6HotrPvvIzpqoznrpfpgJrov4fmiY3nrpflgZrlrozjgIIiXSwgIm1ldGhvZCI6IFsi55yf5YGH6aKY5YWI5om+55+b55u+5a+577ya5oqK5q+P5Liq5Lq655qE6K+d5YiX5Ye65p2l77yM5Lik5Lik5q+U5a+577yM5om+44CM5pivIEHjgI3kuI7jgIzkuI3mmK8gQeOAjei/",
    "meenjeato+mdouWvueaSnueahOS4gOWvue+8jOWug+S7rOW/heacieS4gOecn+S4gOWBh+OAgiIsICLnlKjmgLvmlbDlrprlhbbkvZnvvJrlj6rmnInkuIDnnJ/ml7bvvIznn5vnm77lr7nljaDmjonpgqPkuKrnnJ/or53lkI3pop3vvIzlr7nlpJbnmoTkurror7TnmoTlhajmmK/lgYfor53vvJvlj6rmnInkuIDlgYfml7blkIznkIbvvIzlr7nlpJbnmoTkurror7TnmoTlhajmmK/nnJ/or53jgILku47ov5nkupvlt7LlrprnnJ/lgYfnmoTor53ph4zmib7nqoHnoLTlj6PjgIIiLCAi6aG6552A5YGH6K+d5Y+N5o6o77ya5p+Q5Y+l6K+d5piv5YGH6K+d77yM5a6D55qE5Y+N6Z2i5bCx5piv5LqL5a6e44CC5q+U5aaC44CM5Yag5Yab5LiN5piv5LiZ44CN5Li65YGH77yM5LqL5a6e5bCx5piv5Yag5Yab5piv5LiZ44CC5oqK5o6o5Ye65p2l55qE5LqL5a6e6YCQ5p2h5YaZ5LiL5p2l44CCIiwgIuS7o+WbnumqjOeul+ecn+ivneaVsO+8muaKiue7k+iuuuS7o+Wbnuavj+S4quS6uueahOivne+8jOaVsOS4gOaVsOecn+ivneS4quaVsOS4jumimOW5suadoeS7tuaYr+WQpuS4gOiHtO+8jOWvueS4jeS4iuWwseivtOaYjuWJjemdouaOqOmUmeS6hu+8jOmHjeadpeOAgiIsICLmnLTntKDpgLvovpHlhYjmiqLnoa7lrprkv6Hmga/vvJrlh7rnjrDmrKHmlbDmnIDlpJrnmoTlhYPntKDjgIHluKbjgIzmnIDjgIHnrKzkuIDjgIHmnIDlkI7jgIHllK/kuIDjgI3nmoTor53jgIHnm7TmjqXngrnlkI3kvY3nva7nmoTor53vvIzlhYjlpITnkIbvvIzmiorog73lrprnmoTlhYjlrprkuIvmnaXjgIIiLCAi5YiX6KGo5qC86YCQ5qC85o6S6Zmk77ya5Lq654mp5LiA6KGM44CB5bGe5oCn5LiA5YiX77yM56Gu5a6a55qE5omT5Yu+44CB5o6S6Zmk55qE5omT5Y+J77yM6KGo5qC85aGr5Yiw5pyA5ZCO77yM562U5qGI6Ieq5bex5Lya5rWu5Ye65p2l77yb5o6o5LiN5Yqo5pe25YGH6K6+5LiA5Liq5qC85a2Q5b6A5LiL6LWw77yM55+b55u+5LqG5bCx5o2i44CCIl0sICJleCI6IHsicyI6ICLkvovpopjvvJrnlLLjgIHkuZnjgIHkuJnkuInkurrkuK3lj6rmnInkuIDkurror7TnnJ/or53jgILnlLLor7TvvJrjgIzlhqDlhpvmmK/kuZnjgILjgI3kuZnor7TvvJrjgIzlhqDlhpvkuI3mmK/miJHjgILjgI3kuJnor7TvvJrjgIzlhqDlhpvkuI3mmK/kuZnjgILjgI3lhqDlhpvlj6rmnInkuIDkurrjgILpgqPkuYjor7TnnJ/or53nmoTmmK/osIHvvJ8iLCAibyI6IFsi55SyIiwgIuS5mSIsICLkuJkiLCAi5peg5rOV5Yik5patIl0sICJhIjogMCwgInciOiAi55Sy6K+044CM5piv5LmZ44CN44CB5LiZ6K+044CM5LiN5piv5LmZ44CN77yM5piv5LiA5a+555+b55u+5YWz57O777yM5b+F5pyJ5LiA55yf5LiA5YGH44CC6aKY5bmy6K+05Y+q5pyJ5LiA5Lq66K+055yf6K+d77yM6YKj5LmI5LmZ6K+055qE5b+F5piv5YGH6K+d44CC5LmZ6K+044CM5Yag5Yab5LiN5piv5oiR44CN5Li65YGH77yM6K+05piO5Yag5Yab5bCx5piv5LmZ44CC5Luj5Zue6aqM6K+B77ya55Sy55qE6K+d5Li655yf77yM5LmZ44CB5LiZ55qE6K+d5Li65YGH77yM5q2j5aW95Y+q5pyJ55Sy5LiA5Lq66K+055yf6K+d44CC6K6w5L2P77ya5om+55+b55u+5Y+q5piv56ys5LiA5q2l77yM57uT6K665LiA5a6a6KaB5Luj5Zue5Y675pWw5LiA6YGN55yf6K+d5Lq65pWw44CCIn0sICJleDIiOiB7InMiOiAi5L6L6aKY5LqM77ya55Sy44CB5LmZ44CB5LiZ44CB5LiB5Zub5Lq654yc5rWL5q+U6LWb5Yag5Yab44CC55Sy6K+077ya44CM5Yag5Yab5piv5LmZ44CC44CN5LmZ6K+077ya44CM5Yag5Yab5LiN5piv5oiR44CC44CN5LiZ6K+077ya44CM5Yag5Yab5LiN5piv5LmZ44CC44CN5LiB6K+077ya44CM5Yag5Yab5piv55Sy44CC44CN5bey55+l5Zub5Lq65Lit5Y+q5pyJ5LiA5Lq66K+05YGH6K+d77yM5Yag5Yab5piv77yaIiwgIm8iOiBbIueUsiIsICLkuZkiLCAi5LiZIiwgIuS4gSJdLCAiYSI6IDAsICJ3IjogIuesrOS4gOatpeaJvuefm+ebvuWvue+8mueUsuivtOOAjOWGoOWGm+aYr+S5meOAjeOAgeS4meivtOOAjOWGoOWGm+S4jeaYr+S5meOAje+8jOato+mdouWvueaSnu+8jOW/heacieS4gOecn+S4gOWBh+OAguesrOS6jOatpeeUqOaAu+aVsOWumuS9je+8mumimOW5suivtOWPquacieS4gOS6uuivtOWBh+ivne+8jOi/meS4quWBh+ivneWQjemineW/heWcqOeUsuOAgeS4meS5i+S4re+8jOaJgOS7peS5meOAgeS4geivtOeahOmDveaYr+ecn+ivneOAguesrOS4ieatpemhuuecn+ivneaOqO+8muS4geivtOOAjOWGoOWGm+aYr+eUsuOAjeS4uuecn++8jOe7k+iuuuebtOaOpeWHuuadpeKAlOKAlOWGoOWGm+aYr+eUsu+8m+S5meeahOivneOAjOWGoOWGm+S4jeaYr+aIkeOAjeS5n+S4uuecn++8jOiHqua0veOAguesrOWbm+atpeS7o+WbnumqjOeul++8mueUsueahOivneS4uuWBh++8jOS5meOAgeS4meOAgeS4geS4uuecn++8jOaBsOWlveS4gOWBh++8jOS4jumimOW5suS4gOiHtOOAguaJgOS7peWGoOWGm+aYr+eUsu+8jOmAiSBB44CCIn0sICJ0cmFwcyI6IFsi44CM5Y+q5pyJ5LiA55yf44CN5ZKM44CM5Y+q5pyJ5LiA5YGH44CN56qB56C05Y+j55u45ZCM44CB5o6o5rOV55u45Y+N77ya5Y+q5pyJ5LiA5YGH5pe277yM55+b55u+5a+55LmL5aSW55qE6YO95piv55yf6K+d44CCIiwgIuactOe0oOmAu+i+kemimOmHjOOAjOS4jeaYr+acgOWkp+S5n+S4jeaYr+acgOWwj+OAjei/meexu+ivneaYr+WcqOe7meS4remXtOS9jee9rueVmeagh+iusO+8jOeci+WIsOWwseimgeeUqOS4iuOAgiIsICLjgIzmnInkupvmmK/jgI3lkozjgIzmnInkupvkuI3mmK/jgI3kuI3mmK/nn5vnm77lhbPns7vvvIzkuKTogIXlj6/ku6XlkIznnJ/vvJvjgIzmiYDmnInmmK/jgI3lkozjgIzmiYDmnInkuI3mmK/jgI3kuZ/kuI3mmK/nn5vnm77vvIzmmK/lj43lr7nlhbPns7vvvIzlj6/ku6XlkIzlgYfjgILorqTplJnlhbPns7vnsbvlnovvvIzmlbTpopjltKnnm5jjgIIiXSwgInN1bSI6ICLnnJ/lgYfmjqjnkIblhYjmib7nn5vnm77lr7nvvIznlKjnnJ/or53vvIjlgYfor53vvInmgLvmlbDplIHlrprlhbbkvZnkurrnmoTnnJ/lgYfvvIzlho3lj43mjqjkuovlrp7jgIHku6Plm57pqoznrpfvvJvmnLTntKDpgLvovpHlhYjmiqLnoa7lrprkv6Hmga/vvIzliJfooajmoLzpgJDmoLzmjpLpmaTjgILkuKTnsbvpopjnmoTnu5Porrrpg73opoHpqoznrpfov4fmiY3nrpfmlbDjgIIiLCAicXVpeiI6IFt7InMiOiAi55Sy44CB5LmZ44CB5LiZ44CB5LiB5Zub5Lq654yc5rWL5q+U6LWb5Yag5Yab44CC55Sy6K+077ya44CM5Yag5Yab5piv5LmZ44CC44CN5LmZ6K+077ya44CM5Yag5Yab5LiN5piv5oiR44CC44CN5LiZ6K+077ya44CM5Yag5Yab5piv55Sy44CC44CN5LiB6K+077ya44CM5Yag5Yab5LiN5piv5LiZ44CC44CN5bey55+l5Y+q5pyJ5LiA5Lq66K+055yf6K+d77yM5Yag5Yab5piv77yaIiwgIm8iOiBbIueUsiIsICLkuZkiLCAi5LiZIiwgIuS4gSJdLCAiYSI6IDIsICJ3IjogIueUsu+8iOaYr+S5me+8ieS4juS5me+8iOS4jeaYr+S5me+8ieaYr+efm+ebvuWFs+ezu++8jOS4gOecn+S4gOWBh++8jOecn+ivneWcqOS4pOS6uuS5i+S4re+8jOaJgOS7peS4meOAgeS4geivtOeahOmDveaYr+WBh+ivneOAguS4geivtOOAjOS4jeaYr+S4meOAjeS4uuWBh++8jOaOqOWHuuWGoOWGm+aYr+S4me+8m+mqjOivge+8muS5meeahOivneS4uuecn++8jOeUsuOAgeS4meOAgeS4geS4uuWBh++8jOato+WlveS4gOS6uuivtOecn+ivneOAgiJ9LCB7InMiOiAi57qi44CB55m944CB5re35LiJ5Liq55uS5a2Q5YiG5Yir6KOF552A57qi55CD44CB55m955CD5ZKM57qi55m95re35ZCI55CD77yI5q+P55uS5LiA56eN77yJ77yM55uS5LiK6LS05pyJ44CM57qi44CN44CM55m944CN44CM5re35ZCI44CN5LiJ5byg5qCH562+77yM5L2G5LiJ5byg5qCH562+5YWo6YOo6LS06ZSZ5LqG44CC5qC55o2u6L+Z5LiA5p2h5Lu277yM5Y+v5Lul56Gu5a6a55qE5piv77yaIiwgIm8iOiBbIui0tOOAjOa3t+WQiOOAjeagh+etvueahOebkuWtkOijheeahOS4gOWumuaYr+a3t+WQiOeQgyIsICLotLTjgIzmt7flkIjjgI3moIfnrb7nmoTnm5LlrZDoo4XnmoTkuIDlrprkuI3mmK/mt7flkIjnkIMiLCAi6LS044CM57qi44CN5qCH562+55qE55uS5a2Q6KOF55qE5LiA5a6a5piv57qi55CDIiwgIuS4ieebkuWGheWuueWujOWFqOaXoOazleWIpOaWrSJdLCAiYSI6IDEsICJ3IjogIuagh+etvuWFqOmDqOi0tOmUme+8jOaEj+WRs+edgOavj+ebkuWGheWuuemDveS4juagh+etvuS4jeespu+8mui0tOOAjOa3t+WQiOOAjeagh+etvueahOebkuWtkOijheeahOiCr+WumuS4jeaYr+a3t+WQiOeQg++8jOWPquiDveaYr+e6r+e6ouaIlue6r+eZveOAgkHjgIFDIOS4juOAjOWFqOmDqOi0tOmUmeOAjeebtOaOpeWGsueqge+8m0Qg6K+05b6X6L+H5aS077yM5LuO6L+Z55uS5pG45LiA5Liq55CD5bCx6IO95oqK5LiJ55uS5YWo6YOo5a6a5LiL5p2l44CCIn0sIHsicyI6ICLnlLLjgIHkuZnjgIHkuJnjgIHkuIHlm5vkurrlj4LliqDot5HmraXmr5TotZvvvIzmsqHmnInlubbliJflkI3mrKHjgILlt7Lnn6XvvJrnlLLkuI3lnKjnrKzkuIDlkI3vvIzkuZ/kuI3lnKjmnIDlkI7kuIDlkI3vvJvkuZnnmoTlkI3mrKHlnKjkuJnliY3pnaLvvJvkuIHmmK/mnIDlkI7kuIDlkI3jgILnlLHmraTkuIDlrprlj6/ku6Xmjqjlh7rvvJoiLCAibyI6IFsi55Sy5piv56ys5LqM5ZCNIiwgIuS5meaYr+esrOS4gOWQjSIsICLkuJnmmK/nrKzkuozlkI0iLCAi55Sy5piv56ys5LiJ5ZCNIl0sICJhIjogMSwgInciOiAi5LiB56ys5Zub77yM5Ymp5LiL5LiA44CB5LqM44CB5LiJ5ZCN57uZ55Sy44CB5LmZ44CB5LiZ44CC5LmZ5Zyo5LiZ5YmN6Z2i77yM5LiU55Sy5LiN6IO95piv56ys5LiA5ZCN77ya6Iul5LmZ5piv56ys5LqM5ZCN77yM5LiZ5Y+q6IO956ys5LiJ5ZCN77yM55Sy5bCx6KKr5oyk5Yiw56ys5LiA5ZCN77yM5LiO5p2h5Lu25Yay56qB77yb5omA5Lul5LmZ5Y+q6IO95piv56ys5LiA5ZCN44CC55Sy5Y+v6IO95piv56ys5LqM5ZCN5Lmf5Y+v6IO95piv56ys5LiJ5ZCN77yMQeOAgUQg5LiN5LiA5a6a77yb5LiZ5Y+v6IO95piv56ys5LqM5oiW56ys5LiJ77yMQyDkuI3kuIDlrprjgIIifSwgeyJzIjogIuaOqOmAieePremVv++8jOeUsuOAgeS5meOAgeS4meOAgeS4geWbm+S6uuWQhOivtOS4gOWPpeOAgueUsu+8muOAjOePremVv+aYr+S5meOAguOAjeS5me+8muOAjOePremVv+S4jeaYr+S4geOAguOAjeS4me+8muOAjOePremVv+aYr+S4meOAguOAjeS4ge+8muOAjOePremVv+S4jeaYr+S4meOAguOAjeW3suefpeWPquacieS4gOS6uuivtOWvueS6hu+8jOePremVv+aYr++8miIsICJvIjogWyLnlLIiLCAi5LmZIiwgIuS4mSIsICLkuIEiXSwgImEiOiAzLCAidyI6ICLkuJnvvIjmmK/kuJnvvInkuI7kuIHvvIjkuI3mmK/kuJnvvInmmK/nn5vnm77lhbPns7vvvIzkuIDnnJ/kuIDlgYfvvJvlj6rmnInkuIDkurror7Tlr7nvvIznnJ/or53lnKjkuJnjgIHkuIHkuYvkuK3vvIznlLLjgIHkuZnor7TnmoTpg73mmK/lgYfor53jgILkuZnor7TjgIzkuI3mmK/kuIHjgI3kuLrlgYfvvIzmjqjlh7rnj63plb/mmK/kuIHvvJvpqozor4HvvJrkuIHnmoTor53kuLrnnJ/vvIzlhbbkvZnkuInkurrlnYfkuLrlgYfvvIzmraPlpb3kuIDkurror7Tlr7njgIIifSwgeyJzIjogIuWwj+W8oOOAgeWwj+adjuOAgeWwj+eOi+S4ieS6uuWIhuWIq+WFu+eMq+OAgeeLl+OAgeWFlOS4reeahOS4gOenje+8jOavj+S6uuS4gOenjeOAguW3suefpe+8muKRoOWwj+W8oOWvueeMq+i/h+aVj++8jOS4jeWFu+eMq++8m+KRoeWwj+adjuS4jeWFu+eLl++8m+KRouWwj+eOi+S4jeWFu+eMq++8m+KRo+Wwj+eOi+aAleeLl++8jOS4jeWFu+eLl+OAgueUseatpOWPr+S7peaOqOWHuu+8miIsICJvIjogWyLlsI/lvKDlhbvnjKsiLCAi5bCP5byg5YW754uXIiwgIuWwj+adjuWFu+eLlyIsICLlsI/njovlhbvnjKsiXSwgImEiOiAxLCAidyI6ICLnlLHikaLvvIzlsI/njovkuI3lhbvnjKvvvJvnlLHikaPvvIzlsI/njovkuI3lhbvn",
    "i5fvvIzmiYDku6XlsI/njovlj6rog73lhbvlhZTjgILliankuIvnjKvlkozni5fnu5nlsI/lvKDjgIHlsI/mnY7vvJrnlLHikaDlsI/lvKDkuI3lhbvnjKvvvIzmiYDku6XlsI/lvKDlhbvni5fvvIzlsI/mnY7lhbvnjKvvvIjkuI7ikaHkuI3nn5vnm77vvInjgIIifV19LCB7ImlkIjogIkwxNyIsICJtb2QiOiAi5pWw6YeP5YWz57O7IiwgInRpdGxlIjogIuWHoOS9leS4juamgueOhyIsICJtaW5zIjogNTAsICJyZWFsIjogZmFsc2UsICJpbnRybyI6IFsi6L+Z5LiA6K++5piv5pWw6YeP5YWz57O76YeM55qE5Z+656GA6K6h566X5Yy677ya5bmz6Z2i5Yeg5L2V44CB56uL5L2T5Yeg5L2V5ZKM5qaC546H44CC5aW95raI5oGv5piv5a6D5Lus55So55qE6YO95piv5Lit5bCP5a2m5YWs5byP77yM5Z2P5raI5oGv5piv6ICD6K+V5LiT5oyR5a655piT6K6w5re355qE5Zyw5pa55oyW5Z2R77ya6Z2i56ev5b+Y5LqG6Zmk5LulIDLjgIHnm7TlvoTlvZPljYrlvoTjgIHooajpnaLnp6/lkozkvZPnp6/mt7fnlKjvvIzov5nkuIDor77lsLHmmK/pgJDkuKrmiorlnZHloavkuIrjgIIiLCAi5YWI5oqK5Yeg5L2V55qE5Lik5Liq5Z+65pys6YeP5YiG5riF77ya5ZGo6ZW/5piv57uV5Zu+5b2i5LiA5ZyI55qE6ZW/5bqm77yM6Z2i56ev5piv5Zu+5b2i5Y2g5aSa5aSn55qE5Zyw5pa544CC6Zeu44CM5Zu05qCP5aSa6ZW/44CB6LeR6YGT5LiA5ZyI44CN5piv5ZGo6ZW/77yM6Zeu44CM6ZO656CW5aSa5bCR5Z2X44CB5Y2g5Zyw5aSa5aSn44CN5piv6Z2i56ev44CC56uL5L2T5Zu+5b2i5YaN5Yqg5Lik5Liq77ya6KGo6Z2i56ev5piv5aSW6Z2i5omA5pyJ6Z2i55qE5oC75ZKM77yI5Yi35ryG44CB5YyF6KOF77yJ77yM5L2T56ev5piv6IO96KOF5aSa5bCR77yI5rC0566x44CB5LuT5bqT77yJ44CCIiwgIuamgueOh+WFiOeQhuino+aIkOS4gOS4quWIhuaVsO+8muamgueOhyA9IOespuWQiOadoeS7tueahOaDheWGteaVsCDDtyDlhajpg6jmg4XlhrXmlbDvvIzliY3mj5DmmK/mr4/np43mg4XlhrXlh7rnjrDnmoTlj6/og73mgKfnm7jnrYnjgILmjrfpqrDlrZDjgIHmkbjnkIPjgIHmipvnoazluIHpg73mmK/ov5nkuKrmqKHlnovvvIzmlbDmuIXmpZrliIblrZDliIbmr43lsLHmmK/lhajpg6jlt6XkvZzjgIIiLCAi6L+Z5LiA6K++55qE5YWs5byP5LiN5aSa77yM5L2G5q+P5Liq6YO96KaB6K6w5YeG55So5a+544CC5bu66K6u5oqK5YWs5byP5oqE5Zyo6I2J56i/57q45pyA5LiK5pa577yM5YGa6aKY5pe25a+554Wn552A55So77yM57uD54af5LqG5YaN5pKk5o6J44CCIl0sICJtZXRob2QiOiBbIuWFiOiupOmHj+WGjeWll+WFrOW8j++8muivu+mimOWFiOWIpOaWremXrueahOaYr+WRqOmVv+OAgemdouenr+OAgeihqOmdouenr+i/mOaYr+S9k+enr++8jOaKiuWvueW6lOeahOWFrOW8j+WGmeS4i+adpeWGjeS7o+aVsOWtl++8jOmhuuW6j+WPjeS6huacgOWuueaYk+aLv+mUmeWFrOW8j+OAgiIsICLlubPpnaLlhazlvI/pu5jlhpnmuIXljZXvvJrplb/mlrnlvaLpnaLnp6/plb/Dl+WuveOAgeWRqOmVvyAyw5fvvIjplb8r5a6977yJ77yb5LiJ6KeS5b2i6Z2i56ev5bqVw5fpq5jDtzLvvJvlnIblkajplb8gMs+AcuOAgemdouenryDPgHLCsu+8m+air+W9oumdouenr++8iOS4iuW6lSvkuIvlupXvvInDl+mrmMO3MuOAguS7o+WFpeWJjeWFiOehruiupOe7meeahOaYr+WNiuW+hOi/mOaYr+ebtOW+hOOAgiIsICLnq4vkvZPlhazlvI/liIbkuKTlpZfvvJrkvZPnp6/igJTigJTmraPmlrnkvZPmo7Hplb/Cs+OAgemVv+aWueS9k+mVv8OX5a69w5fpq5jjgIHlnIbmn7Egz4BywrJo77yb6KGo6Z2i56ev4oCU4oCU5q2j5pa55L2TIDbDl+ajsemVv8Ky77yM6ZW/5pa55L2T5oqK5LiJ57uE55u45a+56Z2i566X5YWo44CCIiwgIuebuOS8vOWbvuW9oueUqOavlOS+i++8mui+uemVv+avlOaYryBr77yM5ZGo6ZW/5q+U5pivIGvvvIzpnaLnp6/mr5TmmK8ga8Ky77yM5L2T56ev5q+U5pivIGvCs+OAgumXruWTquS4gOexu+WwseeUqOWTquS4gOaho++8jOWIq+aKiumdouenr+S5n+aMiei+uemVv+avlOeul+OAgiIsICLmpoLnjoflhYjliJfmgLvmlbDvvJrmiormiYDmnInnrYnlj6/og73mg4XlhrXmlbDmuIXmpZrkvZzliIbmr43vvIzlho3mlbDnrKblkIjmnaHku7bnmoTmg4XlhrXkvZzliIblrZDvvJvmg4XlhrXkuI3lpJrml7bnm7TmjqXliJfkuL7vvIzliJfkuL7mnIDkuI3lrrnmmJPmvI/jgIIiLCAi44CM6Iez5bCR5LiA5Liq44CN6LWw5a+556uL6Z2i77ya5YWI566X5LiA5Liq6YO95LiN5Y+R55Sf55qE5qaC546H77yM5YaN55SoIDEg5YeP5a6D44CC55u05o6l5pWw44CM6Iez5bCR44CN6KaB5YiG5LiA5Liq44CB5Lik5Liq44CB5aSa5Liq6K6o6K6677yM5Y+I5oWi5Y+I5a655piT5ryP44CCIl0sICJleCI6IHsicyI6ICLkvovpopjvvJrkuIDkuKrnm7Top5LkuInop5LlvaLnmoTkuKTmnaHnm7Top5LovrnliIbliKvmmK8gNiDlkowgOO+8jOWug+eahOmdouenr+aYr+WkmuWwke+8nyIsICJvIjogWyI0OCIsICIyNCIsICIyMCIsICIxNCJdLCAiYSI6IDEsICJ3IjogIuebtOinkui+ueWwseaYr+W6leWSjOmrmO+8mumdouenryA9IDYgw5cgOCDDtyAyID0gMjTjgII0OCDmmK/lv5jkuobpmaTku6UgMiDnmoTnu5PmnpzvvIzov5nmmK/kuInop5LlvaLpnaLnp6/mnIDluLjop4HnmoTlnZHjgIIifSwgImV4MiI6IHsicyI6ICLkvovpopjkuozvvJrmipvkuIDmnprlnYfljIDnmoTnoazluIHkuKTmrKHvvIzkuKTmrKHpg73mmK/mraPpnaLnmoTmpoLnjofmmK/vvJoiLCAibyI6IFsiMS8yIiwgIjEvNCIsICIxLzMiLCAiMy80Il0sICJhIjogMSwgInciOiAi56ys5LiA5q2l5YiX5YWo6YOo5oOF5Ya177ya5oqb5Lik5qyh56Gs5biB77yM562J5Y+v6IO955qE57uT5p6c5pyJ5q2j5q2j44CB5q2j5Y+N44CB5Y+N5q2j44CB5Y+N5Y+N77yM5YWxIDQg56eN77yI5rOo5oSP5q2j5Y+N5ZKM5Y+N5q2j5piv5Lik56eN5LiN5ZCM5oOF5Ya177yJ44CC56ys5LqM5q2l5pWw56ym5ZCI5p2h5Lu255qE77ya5Lik5qyh6YO95piv5q2j6Z2i5Y+q5pyJ5q2j5q2jIDEg56eN44CC56ys5LiJ5q2l5aWX5YWs5byP77ya5qaC546HID0gMSDDtyA0ID0gMS8077yM6YCJIELjgILliJfkuL7ms5XmmK/mpoLnjofpopjnmoTln7rmnKzlip/vvIzmg4XlhrXkuI3lpJrml7blhajliJflh7rmnaXvvIzliIblrZDliIbmr43pg73kuI3kvJrplJnjgIIifSwgInRyYXBzIjogWyLlnIbnmoTpopjnm67nnIvmuIXnu5nnmoTmmK/ljYrlvoTov5jmmK/nm7TlvoTvvJrnm7TlvoTopoHlhYjpmaTku6UgMiDmiY3mmK/ljYrlvoTvvIzku6PplJnlhazlvI/nu5Pmnpzlt64gNCDlgI3jgIIiLCAi55u45Ly85Zu+5b2i55qE5ZGo6ZW/5q+U562J5LqO6L656ZW/5q+U77yM6Z2i56ev5q+U562J5LqO6L656ZW/5q+U55qE5bmz5pa577yM5Lik5Liq5Yir5re344CCIiwgIuWNleS9jeaNoueul+WFiOihjO+8mumimOebrumHjOexs+WSjOWOmOexs+a3t+edgOe7meaXtu+8jOWFiOe7n+S4gOWNleS9jeWGjeeul++8m+mdouenr+WNleS9jeaYr+W5s+aWueOAgeS9k+enr+aYr+eri+aWue+8jOaNoueul+WAjeaVsOWIq+eUqOmUmeOAgiJdLCAic3VtIjogIuWHoOS9lemimOWFiOiupOmHj++8iOWRqOmVv+OAgemdouenr+OAgeihqOmdouenr+OAgeS9k+enr++8ieWGjeWll+WFrOW8j++8jOebr+e0p+WNiuW+hOebtOW+hOWSjCDDtzLvvJvnm7jkvLzlm77lvaLlkajplb/mr5TjgIHpnaLnp6/mr5TjgIHkvZPnp6/mr5TliIbliKvmmK/ovrnplb/mr5TnmoTkuIDmrKHjgIHkuozmrKHjgIHkuInmrKHmlrnvvJvmpoLnjoflsLHmmK/nrKblkIjmlbDpmaTku6XmgLvmlbDvvIzoh7PlsJHnsbvpl67popjotbDlr7nnq4vpnaLjgIIiLCAicXVpeiI6IFt7InMiOiAi5LiA5Liq5ZyG55qE5Y2K5b6E5pivIDPvvIzlroPnmoTpnaLnp6/nuqbkuLrvvIjPgCDlj5YgMy4xNO+8ie+8miIsICJvIjogWyIxOC44NCIsICIyOC4yNiIsICIzNy42OCIsICI1Ni41MiJdLCAiYSI6IDEsICJ3IjogIumdouenryA9IM+AcsKyID0gMy4xNCDDlyA5ID0gMjguMjbjgIIxOC44NCDmmK/lkajplb8gMs+AciDnmoTnu5PmnpzvvIzpl67pnaLnp6/liKvmi7/plJnlhazlvI/jgIIifSwgeyJzIjogIuS4gOS4quS4ieinkuW9oueahOW6leaYryAxMO+8jOmrmOaYryA277yM5a6D55qE6Z2i56ev5piv77yaIiwgIm8iOiBbIjYwIiwgIjQ1IiwgIjMwIiwgIjE2Il0sICJhIjogMiwgInciOiAi6Z2i56evID0g5bqVIMOXIOmrmCDDtyAyID0gMTAgw5cgNiDDtyAyID0gMzDjgIIifSwgeyJzIjogIuiii+WtkOmHjOaciSAzIOS4que6oueQg+WSjCAyIOS4queZveeQg++8jOeQg+eahOWkp+Wwj+OAgei0qOWcsOWujOWFqOebuOWQjOOAgumaj+acuuaRuOWHuiAxIOS4qu+8jOaRuOWIsOeZveeQg+eahOamgueOh+aYr++8miIsICJvIjogWyIwLjQiLCAiMC4yIiwgIjAuNiIsICIwLjMiXSwgImEiOiAwLCAidyI6ICLmgLvlhbEgNSDkuKrnkIPvvIznmb3nkIMgMiDkuKrvvIzmpoLnjocgPSAyIMO3IDUgPSAwLjTjgIIifSwgeyJzIjogIuS4gOS4quato+aWueS9k+eahOajsemVv+aYryAy77yM5a6D55qE6KGo6Z2i56ev5piv77yaIiwgIm8iOiBbIjgiLCAiMjQiLCAiMTIiLCAiNDgiXSwgImEiOiAxLCAidyI6ICLmr4/kuKrpnaLnmoTpnaLnp6/mmK8gMiDDlyAyID0gNO+8jOato+aWueS9k+aciSA2IOS4qumdou+8jOihqOmdouenryA9IDYgw5cgNCA9IDI044CCOCDmmK/kvZPnp6/vvIgywrPvvInvvIzliKvmt7fjgIIifSwgeyJzIjogIuS4pOS4quebuOS8vOS4ieinkuW9oueahOWvueW6lOi+ueS5i+avlOaYryAy4oi2M++8jOWwj+S4ieinkuW9oueahOWRqOmVv+aYryAxMu+8jOWkp+S4ieinkuW9oueahOWRqOmVv+aYr++8miIsICJvIjogWyIxNiIsICIxOCIsICIxNSIsICIyNCJdLCAiYSI6IDEsICJ3IjogIuebuOS8vOWbvuW9oueahOWRqOmVv+avlOetieS6juWvueW6lOi+ueS5i+avlO+8muWkp+WRqOmVvyA9IDEyIMOXIDMgw7cgMiA9IDE444CC6Iul6Zeu6Z2i56ev5q+U77yM5omN6ZyA6KaB5oqK6L656ZW/5q+U5bmz5pa544CCIn1dfSwgeyJpZCI6ICJMMTgiLCAibW9kIjogIuaVsOmHj+WFs+ezuyIsICJ0aXRsZSI6ICLmtZPluqbjgIHlubTpvoTkuI7lkajmnJ/pl67popgiLCAibWlucyI6IDQ1LCAicmVhbCI6IGZhbHNlLCAiaW50cm8iOiBbIui/meS4gOivvuaYr+S4ieS4queUn+a0u+WRs+W+iOa1k+eahOWwj+mimOWei++8mua1k+W6puOAgeW5tOm+hOOAgeWRqOacn+OAguWug+S7rOWQhOacieS4gOS4quS4jeWPmOeahOmHj++8jOaKk+S9j+mCo+S4quS4jeWPmOeahOmHj++8jOmimOebruWwseino+W8gOS6hu+8mua1k+W6pumimOmHjOa6tui0qOW4uOW4uOS4jeWPmO+8jOW5tOm+hOmimOmHjOW5tOm+hOW3ruawuOi/nOS4jeWPmO+8jOWRqOacn+mimOmHjOW+queOr+eahOWciOaVsOS4jeWPmOOAgiIsICLlhYjor7TmtZPluqbvvJrmtZPluqYgPSDmurbotKggw7cg5rq25ray77yM5q+U5aaC55uQ5rC06YeM55uQ5Y2g55m+5YiG5LmL5aSa5bCR44CC5Yqg5rC044CB6JK45Y+R5pS55Y+Y55qE5piv5rq25ray5oC76YeP77yM55uQ5LiA5YWL5rKh5Yqo77yb5Yqg55uQ5pS55Y+Y55qE5piv5rq26LSo44CC5q+P5qyh5pON5L2c5YWI6Zeu5LiA5Y+l77ya5Y+Y55qE5piv5YiG5a2Q44CB5YiG5q+N77yM6L+Y5piv5Lik5Liq6YO95Y+Y77yfIiwgIuW5tOm+hOmimOeahOmSpeWMmeaYr+W5tOm+hOW3ru+8mueIuOeIuOavlOWEv+WtkOWkpyAzMCDlsoHvvIzljYHlubTlkI7ov5jmmK/lpKcgMzAg5bKB77yM5Lik5Lq655qE5bm06b6E5piv5ZCM5aKe5ZCM5YeP55qE44CC6ICM5YCN5pWw5YWz57O75Lya6ZqP5pe26Ze05Y+Y5bCP77ya5LuK5bm054i454i45piv5YS/5a2Q55qEIDQg5YCN77yM5Y2B5bm05ZCO5Y+v6IO95Y+q5YmpIDIg5YCN5aSa44CC5YiX5pa556iL5pe25oqK5Lik5Lq655qE5bm06b6E5ZCM5pe25Yqg5LiKIHjvvIzlsLHlr7nkuobjgIIiLCAi5ZGo5pyf6Zeu6aKY5bCx5piv5om+5b6q546v6IqC77ya5LiA5o6S5b2p54Gv57qi6buE6JOd57qi6buE6JOd5Zyw",
    "5Lqu77yM5ZGo5pyf5pivIDPvvJvmmJ/mnJ/ku6UgNyDkuLrlkajmnJ/jgILmgLvmlbDpmaTku6XlkajmnJ/vvIzllYblhrPlrprmlbTlnIjmlbDvvIzkvZnmlbDlhrPlrprlgZzlnKjlk6rkuIDkvY3jgIIiXSwgIm1ldGhvZCI6IFsi5rWT5bqm6aKY5YWI5qCH5LiJ6YeP77ya5oqK5rq26LSo44CB5rq25ray44CB5rWT5bqm5LiJ5Liq5pWw5qCH5Ye65p2l77yM5q+P5pON5L2c5LiA5q2l5bCx5pu05paw5LiA5qyh77yM5YWI5oOz5riF6L+Z5LiA5q2l5Yqo55qE5piv5ZOq5Liq6YeP44CCIiwgIuWKoOawtOiSuOWPkeWuiOa6tui0qO+8mua6tui0qOS4jeWPmOaXtu+8jOaWsOa1k+W6piA9IOWOn+a6tui0qCDDtyDmlrDmurbmtrLph4/vvJvliqDnm5Dml7bmurbotKjlkozmurbmtrLlkIzml7blop7liqDvvIzliKvlj6rliqDliIblrZDjgIIiLCAi5re35ZCI6aKY5YiG5Yir5rGC5ZKM77ya5oC75rq26LSo55u45Yqg44CB5oC75rq25ray55u45Yqg77yM5YaN55u46Zmk5b6X5re35ZCI5rWT5bqm77yb5Lik56eN5rWT5bqm5LiA5aSn5LiA5bCP77yM5re35ZCI5rWT5bqm5b+F5Zyo5Lik6ICF5LmL6Ze077yM5Y+v55So5p2l5o6S6Zmk6YCJ6aG544CCIiwgIuW5tOm+hOmimOiuviB4IOWQjOWKoO+8muiuviB4IOW5tOWQju+8iOaIluWJje+8ie+8jOaKiuavj+S4quS6uueahOW5tOm+hOmDveWGmeaIkOeOsOS7iuW5tOm+hOWKoO+8iOWHj++8iXjvvIzlho3mjInlgI3mlbDmiJblkoznmoTlhbPns7vliJfmlrnnqIvjgIIiLCAi5bm06b6E5beu5b2T5qCh6aqM6ZKl5YyZ77ya6Kej5Ye6562U5qGI5ZCO77yM55So5bm06b6E5beu5LiN5Y+Y6aqM566X5LiA6YGN77yb5Lmf5Y+v5Lul55So5bm06b6E5beu55u05o6l5YiX5byP77yM5YCN5pWw5beu5LiO5bm06b6E5beu55qE5a+55bqU5YWz57O75b6A5b6A6IO95Y+j566X44CCIiwgIuWRqOacn+mimOWFiOWumuWRqOacn+WGjeWPluS9me+8muaAu+aVsCDDtyDlkajmnJ8gPSDllYbigKbigKbkvZnmlbDvvIzkvZnlh6DlsLHku47lkajmnJ/otbfngrnlvoDlkI7mlbDlh6DkvY3vvJvkvZkgMCDokL3lnKjlkajmnJ/mnIDlkI7kuIDkvY3vvIzkuI3mmK/ku47lpLTlho3mnaXjgIIiXSwgImV4IjogeyJzIjogIuS+i+mimO+8mjEwMCDlhYvmtZPluqbkuLogMjAlIOeahOebkOawtOS4re+8jOWQq+ebkOWkmuWwkeWFi++8nyIsICJvIjogWyIxMCDlhYsiLCAiMjAg5YWLIiwgIjI1IOWFiyIsICI4MCDlhYsiXSwgImEiOiAxLCAidyI6ICLmurbotKggPSDmurbmtrIgw5cg5rWT5bqmID0gMTAwIMOXIDIwJSA9IDIwIOWFi+OAgjgwIOWFi+aYr+awtOeahOmHj++8jOWIq+aKiua6tuWJguW9k+a6tui0qOOAgiJ9LCAiZXgyIjogeyJzIjogIuS+i+mimOS6jO+8muS7iuW5tOWmiOWmiCAzNiDlsoHvvIzlpbPlhL8gNiDlsoHjgILlh6DlubTlkI7lpojlpojnmoTlubTpvoTmraPlpb3mmK/lpbPlhL/nmoQgMyDlgI3vvJ8iLCAibyI6IFsiNiDlubQiLCAiOSDlubQiLCAiMTIg5bm0IiwgIjE1IOW5tCJdLCAiYSI6IDEsICJ3IjogIuesrOS4gOatpeiuvuacquefpeaVsO+8muiuviB4IOW5tOWQjuWmiOWmiOeahOW5tOm+hOaYr+Wls+WEv+eahCAzIOWAjeOAguesrOS6jOatpeS4pOS6uumDveWKoCB477ya5aaI5aaIIDM2ICsgeO+8jOWls+WEvyA2ICsgeO+8jOWIl+aWueeoiyAzNiArIHggPSAzw5fvvIg2ICsgeO+8ieOAguesrOS4ieatpeino+aWueeoi++8mjM2ICsgeCA9IDE4ICsgM3jvvIwxOCA9IDJ477yMeCA9IDnjgILnrKzlm5vmraXpqoznrpfvvJo5IOW5tOWQjuWmiOWmiCA0NSDlsoHjgIHlpbPlhL8gMTUg5bKB77yMNDUg5q2j5aW95pivIDE1IOeahCAzIOWAje+8m+W5tOm+hOW3ruS7jeaYryAzMCDlsoHvvIzmsqHmnInlj5jjgILpgIkgQuOAgiJ9LCAidHJhcHMiOiBbIuiSuOWPkeawtOWIhuWQjua1k+W6puWPmOWkp++8jOS9huWIq+W/mOS6huWIhuavjeS5n+WPmOWwj+S6hu+8muWPquaUueWIhuWtkOS4jeaUueWIhuavjeaYr+a1k+W6pumimOeahOesrOS4gOWkp+WdkeOAgiIsICLmmJ/mnJ/lkajmnJ/popjmlbDnmoTmmK/jgIznu4/ov4fnmoTlpKnmlbDjgI3vvJrku4rlpKnmmK/nrKwgMCDlpKnvvIxOIOWkqeWQjuWwseW+gOWQjuaOqCBOIOWkqe+8jOS4jeimgeWkmueul+S4gOWkqeOAgiIsICLmtZPluqbpopjph4zjgIznqIDph4rjgI3lkozjgIzokrjlj5HjgI3mlrnlkJHnm7jlj43vvJrliqDmsLTmtZPluqblj5jlsI/vvIzokrjlj5HmsLTmtZPluqblj5jlpKfjgILlhYjliKTmlq3mlrnlkJHlho3orqHnrpfvvIzog73mj5DliY3mjpLmjonkuIDljYrpgInpobnjgIIiXSwgInN1bSI6ICLkuInkuKrpopjlnovlkITlrojkuIDkuKrkuI3lj5jnmoTph4/vvJrmtZPluqblrojmurbotKjjgIHlubTpvoTlrojlubTpvoTlt67jgIHlkajmnJ/lrojlvqrnjq/oioLjgILmk43kvZzliY3lhYjliKTmlq3lj5jnmoTmmK/lk6rkuKrph4/vvIzop6PlroznlKjkuI3lj5jnmoTph4/pqoznrpfvvIznrZTmoYjlsLHnqLPkuobjgIIiLCAicXVpeiI6IFt7InMiOiAiMjAwIOWFi+a1k+W6puS4uiAxMCUg55qE57OW5rC05Lit77yM5ZCr57OW5aSa5bCR5YWL77yfIiwgIm8iOiBbIjEwIOWFiyIsICIyMCDlhYsiLCAiMzAg5YWLIiwgIjE4MCDlhYsiXSwgImEiOiAxLCAidyI6ICLlkKvns5YgPSAyMDAgw5cgMTAlID0gMjAg5YWL44CCMTgwIOWFi+aYr+awtOeahOmHj+OAgiJ9LCB7InMiOiAiMTAwIOWFi+a1k+W6puS4uiAyMCUg55qE55uQ5rC077yM6JK45Y+R5o6JIDIwIOWFi+awtOWQju+8iOebkOS4jeiSuOWPke+8ie+8jOa1k+W6puWPmOS4uu+8miIsICJvIjogWyIyMCUiLCAiMjIlIiwgIjI1JSIsICIzMCUiXSwgImEiOiAyLCAidyI6ICLnm5Dku43mmK8gMjAg5YWL77yM5rq25ray5Y+Y5oiQIDEwMCDiiJIgMjAgPSA4MCDlhYvvvIzmtZPluqYgPSAyMCDDtyA4MCA9IDI1JeOAguiSuOWPkeWPquWHj+WwkeWIhuavje+8jOa1k+W6puS4iuWNh+OAgiJ9LCB7InMiOiAi54i25Lqy5LuK5bm0IDQwIOWyge+8jOWEv+WtkOS7iuW5tCAxMCDlsoHjgILlh6DlubTlkI7niLbkurLnmoTlubTpvoTmraPlpb3mmK/lhL/lrZDnmoQgMiDlgI3vvJ8iLCAibyI6IFsiMTAg5bm0IiwgIjE1IOW5tCIsICIyMCDlubQiLCAiMjUg5bm0Il0sICJhIjogMiwgInciOiAi6K6+IHgg5bm05ZCO77yaNDAgKyB4ID0gMiDDl++8iDEwICsgeO+8ie+8jOino+W+lyB4ID0gMjDjgILpqoznrpfvvJoyMCDlubTlkI7niLbkurIgNjAg5bKB44CB5YS/5a2QIDMwIOWyge+8jOato+WlvSAyIOWAjeOAguW5tOm+hOW3riAzMCDlsoHkuI3lj5jvvIzmmK/ov5nnsbvpopjnmoTmoKHpqozpkqXljJnjgIIifSwgeyJzIjogIuafkOS4gOWkqeaYr+aYn+acn+S4gO+8jOmCo+S5iCAxMDAg5aSp5ZCO5piv5pif5pyf5Yeg77yfIiwgIm8iOiBbIuaYn+acn+S6jCIsICLmmJ/mnJ/kuIkiLCAi5pif5pyf5ZubIiwgIuaYn+acn+S6lCJdLCAiYSI6IDEsICJ3IjogIjEwMCDDtyA3ID0gMTQg5ZGo5L2ZIDIg5aSp77yM5LuO5pif5pyf5LiA5b6A5ZCO5o6oIDIg5aSp5piv5pif5pyf5LiJ44CC5ZGo5pyf6aKY5Y+q55yL5L2Z5pWw44CCIn0sIHsicyI6ICLmioogMTAwIOWFi+a1k+W6piAxMCUg55qE55uQ5rC05LiOIDEwMCDlhYvmtZPluqYgMjAlIOeahOebkOawtOa3t+WQiO+8jOa3t+WQiOWQjueahOa1k+W6puaYr++8miIsICJvIjogWyIxMiUiLCAiMTUlIiwgIjE4JSIsICIzMCUiXSwgImEiOiAxLCAidyI6ICLmgLvmurbotKggPSAxMDAgw5cgMTAlICsgMTAwIMOXIDIwJSA9IDMwIOWFi++8jOaAu+a6tua2siAyMDAg5YWL77yM5rWT5bqmID0gMzAgw7cgMjAwID0gMTUl44CC562J6YeP5re35ZCI5pe25rWT5bqm5oGw5aW95piv5Lik6ICF55qE5bmz5Z2H5pWw77yb5LiN562J6YeP5pe25LiN6IO955u05o6l5bmz5Z2H44CCIn1dfSwgeyJpZCI6ICJMMTkiLCAibW9kIjogIui1hOaWmeWIhuaekCIsICJ0aXRsZSI6ICLnu7zlkIjliIbmnpDkuI7pgJ/nrpfmioDlt6ciLCAibWlucyI6IDUwLCAicmVhbCI6IGZhbHNlLCAiZGF0YSI6ICLjgJDmnZDmlpnjgJHmn5DluIIgMjAyMyDlubTnpL7kvJrmtojotLnlk4Hpm7bllK7mgLvpop0gMTIwMDAg5Lq/5YWD77yM5ZCM5q+U5aKe6ZW/IDYl44CC5YW25Lit77ya6aSQ6aWu5pS25YWlIDE4MDAg5Lq/5YWD77yM5aKe6ZW/IDkl77yb5ZWG5ZOB6Zu25ZSuIDEwMjAwIOS6v+WFg++8jOWinumVvyA1LjUl44CC572R5LiK6Zu25ZSu6aKdIDMwMDAg5Lq/5YWD77yM5aKe6ZW/IDEyJeOAgiIsICJpbnRybyI6IFsi6L+Z5LiA6K++5piv6LWE5paZ5YiG5p6Q55qE5pS25bC+6K++77yM6K6y5Lik5Lu25LqL77ya57u85ZCI5YiG5p6Q6aKY5oCO5LmI5YGa77yM6K6h566X5oCO5LmI5o+Q6YCf44CC57u85ZCI5YiG5p6Q6aKY5piv6LWE5paZ5YiG5p6Q55qE5Y6L6L205b2i5oCB77ya5LiA6YGT6aKY5Zub5Liq6YCJ6aG577yM5q+P5Liq6YCJ6aG56YO95piv5LiA5Y+l6ZyA6KaB5Zue5p2Q5paZ6aqM566X55qE5Yik5pat77yM5a+55LiA5Y+l6ZSZ5LiJ5Y+l77yM6ICD55qE5piv5YWo6Z2i5ZKM57uG5b+D44CCIiwgIuWFiOivtOaPkOmAn+eahOW6leWxgumAu+i+ke+8mui1hOaWmeWIhuaekOeahOmAiemhueWkp+WkmuS4jemcgOimgeeyvuehruWAvOOAguWbm+S4qumAiemhueeahOW3rui3neW+gOW+gOWcqOmmluS9jeaIluesrOS6jOS9je+8jOS9oOWPqumcgOimgeeul+WIsOiDveWMuuWIhumAiemhueeahOeyvuW6puWwseWBnOOAguaKiuavj+mBk+mimOmDveeul+WIsOWwj+aVsOeCueWQjuS4pOS9je+8jOaYr+i1hOaWmeWIhuaekOWBmuS4jeWujOeahOWktOWPt+WOn+WboOOAgiIsICLpgJ/nrpflt6XlhbfnrrHph4zmnIDluLjnlKjnmoTkuInku7bvvJrmiKrkvY3ms5XvvIjmiorlpKfmlbDmiKrmiJDliY3kuKTkvY3mnInmlYjmlbDlrZflho3pmaTvvInjgIHliIbmlbDovazljJbvvIjluLjop4Hnmb7liIbmlbDmjaLmiJDliIbmlbDvvIzkuZjpmaTkupLmjaLvvInjgIHmlL7nvKnliKTmlq3vvIjmiorpmaTmlbDnlaXmlL7lpKfmiJbnvKnlsI/vvIzlhYjlrprnrZTmoYjnmoTlpKfoh7TojIPlm7TvvInjgILov5nkuIDor77nmoTkvovpopjlkoznu4PkuaDkvJrlj43lpI3nlKjliLDlroPku6zjgIIiLCAi57u85ZCI6aKY55qE57qq5b6L5Y+q5pyJ5LiA5p2h77ya6YCQ6aG56aqM566X77yM5LiN5Yet5Y2w6LGh44CC5Zub5Liq6YCJ6aG55bmz5Z2H5q+P5Liq6YO96KaB5Zue5p2Q5paZ566X5LiA5qyh77yM5YWI566X5aW9566X55qE44CB6IO95LiA55y85o6S6Zmk55qE77yM5oqK5pe26Ze055WZ57uZ57qg57uT55qE6YKj5LiA6aG544CCIl0sICJtZXRob2QiOiBbIue7vOWQiOmimOWFiOaYk+WQjumavu+8muWbm+S4qumAiemhueWFiOaJq+S4gOmBje+8jOiDveeUqOWinumAn+WIpOaWreOAgeavlOmHjeWNh+mZjeetieaKgOW3p+enkuaOkueahOWFiOWkhOeQhu+8jOmcgOimgeeyvueul+eahOaUvuacgOWQjuOAgiIsICLpgJDpobnlm57mnZDmlpnpqoznrpfvvJrmr4/kuKrpgInpobnpg73mib7liLDlroPnmoTmlbDmja7lh7rlpITlho3nrpfvvIznrpflrozlnKjpgInpobnml4HmiZPli77miJbmiZPlj4nvvIzmnIDlkI7mjInpl67ms5XpgInllK/kuIDmiZPli77vvIjmiJbllK/kuIDmiZPlj4nvvInnmoTjgIIiLCAi5oiq5L2N5rOV55yL6YCJ6aG55beu6Led77ya6YCJ6aG56aaW5L2N5LiN5ZCM77yM6KKr6Zmk5pWw5ZKM6Zmk5pWw5ZCE55WZ5Lik5L2N77yb6aaW5L2N55u45ZCM44CB56ys5LqM5L2N5LiN5ZCM77yM55WZ5LiJ5L2N44CC55WZ5Yeg5L2N55Sx6YCJ6aG55Yaz5a6a77yM5LiN55Sx5Lmg5oOv5Yaz5a6a44CCIiwgIueZvuWIhuaVsOWFiOaNouWIhuaVsO+8mjEyLjUlID0gMS8444CBMTYuNyUg57qm562J5LqOIDEvNuOAgTMzLjMlIOe6puetieS6jiAxLzPjgIE2Ni43JSDnuqbnrYnkuo4gMi8z77yM5o2i5a6M5LmL5ZCO6Zmk5rOV5Y+Y5LmY5rOV77yM5Y+j566X5bCx6IO95Ye657uT5p6c44CCIiwgIuS5mOazleeUqOaUvue8qeS8sOiMg+WbtO+8muS5mO+8iDEgKyA2Je+8ieWwseaYr+S5mCAxLjA277yM5YWI5a6a6aaW5L2N77yb6ZyA6KaB",
    "5q+U6L6D5aSn5bCP5pe277yM5oqK5Lik6L655ZCM5LmY5ZCM6Zmk5YeR5oiQ5aW9566X55qE5b2i5byP5YaN5q+U44CCIiwgIuaXtumXtOWIhumFjeWumue6quW+i++8muS4gOmBk+e7vOWQiOmimOacgOWkmuiKseS4pOWIhumSn++8jOWNoeWcqOafkOS4gOmhueeahOeyvueul+S4iuaXtuWFiOi3s+i/h++8jOWbnuWktOWGjeihpe+8jOi1hOaWmeWIhuaekOacgOW/jOWNlemimOaBi+aImOOAgiJdLCAiZXgiOiB7InMiOiAi5L6L6aKY77ya5p+Q5ZWG5ZOBIDIwMjMg5bm06ZSA5ZSu6aKdIDkwMCDkuIflhYPvvIzlkIzmr5Tlop7plb8gMTIuNSXjgIIyMDIyIOW5tOmUgOWUrumineaYr+WkmuWwkeS4h+WFg++8nyIsICJvIjogWyI3ODAg5LiH5YWDIiwgIjgwMCDkuIflhYMiLCAiODIwIOS4h+WFgyIsICI4NTAg5LiH5YWDIl0sICJhIjogMSwgInciOiAiMTIuNSUgPSAxLzjvvIzln7rmnJ8gPSA5MDAgw7fvvIgxICsgMS8477yJPSA5MDAgw5cgOC85ID0gODAwIOS4h+WFg+OAguaKiuW4uOingeeZvuWIhuaVsOaNouaIkOWIhuaVsO+8jOmZpOazleWwseWPmOS5mOazleS6huOAgiJ9LCAiZXgyIjogeyJzIjogIuS+i+mimOS6jO+8muafkOWVhuWTgeS7iuW5tOmUgOWUrumineavlOWOu+W5tOWinumVvyAyMCXvvIzku4rlubTplIDllK7pop3kuLogNjAwIOS4h+WFg+OAguWOu+W5tOmUgOWUrumineaYr+WkmuWwkeS4h+WFg++8nyIsICJvIjogWyI0ODAg5LiH5YWDIiwgIjUwMCDkuIflhYMiLCAiNTIwIOS4h+WFgyIsICI3MjAg5LiH5YWDIl0sICJhIjogMSwgInciOiAi56ys5LiA5q2l57+76K+R6Zeu5rOV77ya5rGC5Y675bm055qE5pWw77yM5bCx5piv5rGC5Z+65pyf44CC56ys5LqM5q2l5o2i5YiG5pWw77ya5aKe6ZW/IDIwJSDlsLHmmK/lop7plb8gMS8177yM546w5pyf5piv5Z+65pyf55qEIDYvNe+8jOWfuuacnyA9IOeOsOacnyDDlyA1LzbjgILnrKzkuInmraXlj6PnrpfvvJo2MDAgw5cgNS82ID0gNTAwIOS4h+WFg++8jOmAiSBC44CC6YCJ6aG56YeMIDQ4MCDmmK/nm7TmjqXmi78gNjAwIOS5mCA4MCUg55qE57uT5p6c4oCU4oCU6YKj5piv5oqK546w5pyf5b2T5Z+65pyf5omT5YWr5oqY77yM5Y+I6Lip5LqG5YiG5q+N55qE5Z2R44CC55m+5YiG5pWw6IO95o2i5YiG5pWw5pe277yM5Z+65pyf6Zeu6aKY5bCx5piv5LiA6YGT5LmY5rOV6aKY44CCIn0sICJ0cmFwcyI6IFsi57u85ZCI6aKY6YeM5pyA5bi46KeB55qE6ZSZ6aG55piv44CM5Z+65pyf5q+U6YeN44CN5ZKM44CM546w5pyf5q+U6YeN44CN5re3552A57uZ77ya566X5LmL5YmN5YWI56Gu6K6k6Zeu55qE5piv5ZOq5LiA5bm044CCIiwgIumAiemhueWHuueOsOOAjOe6puaYr+WHoOWAjeOAjeaXtueul+WIsOS4gOS9jeWwj+aVsOWwseWkn+S6hu+8jOWIq+aKiuaXtumXtOiAl+WcqOeyvueul+S4iuOAgiIsICLnu7zlkIjpopjnmoTplJnpobnmnIDniLHnjqnml7bpl7Tnqb/otorvvJrmi7/ku4rlubTnmoTmlbDnrpfljrvlubTnmoTmr5Tph43jgIHmi7/ljrvlubTnmoTlop7pgJ/lpZfku4rlubTnmoTph4/jgILpqoznrpfliY3lhYjnoa7orqTmr4/kuKrmlbDmmK/lk6rkuIDlubTnmoTjgIIiXSwgInN1bSI6ICLnu7zlkIjpopjpgJDpobnpqoznrpfjgIHlhYjmmJPlkI7pmr7vvIzljZXpopjkuI3mgYvmiJjvvJvpgJ/nrpfpnaDmiKrkvY3lkozliIbmlbDovazljJbvvIznrpfliLDog73ljLrliIbpgInpobnlsLHlgZzjgILotYTmlpnliIbmnpDmi7znmoTkuI3mmK/nrpflvpflpJrnsr7vvIzogIzmmK/nrpflvpflpJ/nlKjjgIHlpJ/lv6vjgIIiLCAicXVpeiI6IFt7InMiOiAiMjAyMiDlubTor6XluILnpL7kvJrmtojotLnlk4Hpm7bllK7mgLvpop3nuqbkuLrlpJrlsJHkur/lhYPvvJ8iLCAibyI6IFsiMTA2NTAg5Lq/5YWDIiwgIjExMDYwIOS6v+WFgyIsICIxMTMyMSDkur/lhYMiLCAiMTE1MDAg5Lq/5YWDIl0sICJhIjogMiwgInciOiAi5Z+65pyfID0gMTIwMDAgw7cgMS4wNiDiiYggMTEzMjEg5Lq/5YWD44CCIn0sIHsicyI6ICIyMDIzIOW5tOivpeW4gumkkOmlruaUtuWFpeeahOWinumVv+mHj+e6puS4uuWkmuWwkeS6v+WFg++8nyIsICJvIjogWyIxMzAg5Lq/5YWDIiwgIjE0OSDkur/lhYMiLCAiMTYyIOS6v+WFgyIsICIxODAg5Lq/5YWDIl0sICJhIjogMSwgInciOiAi5aKe6ZW/6YePID0gMTgwMCDDlyA5JSDDtyAxLjA5IOKJiCAxNDkg5Lq/5YWD44CCMTYyIOS6v+WFg+aYr+aLv+eOsOacn+ebtOaOpeS5mCA5JSDnmoTnu5PmnpzvvIzlj4jouKnkuobmiornjrDmnJ/lvZPln7rmnJ/nmoTlnZHjgIIifSwgeyJzIjogIjIwMjIg5bm06K+l5biC572R5LiK6Zu25ZSu6aKd57qm5Li65aSa5bCR5Lq/5YWD77yfIiwgIm8iOiBbIjI1MDAg5Lq/5YWDIiwgIjI2MDAg5Lq/5YWDIiwgIjI2Nzkg5Lq/5YWDIiwgIjI4MDAg5Lq/5YWDIl0sICJhIjogMiwgInciOiAi5Z+65pyfID0gMzAwMCDDtyAxLjEyIOKJiCAyNjc5IOS6v+WFg+OAgiJ9LCB7InMiOiAi5qC55o2u5p2Q5paZ77yM5LiL5YiX6K+05rOV5q2j56Gu55qE5piv77yaIiwgIm8iOiBbIuWVhuWTgembtuWUruminee6puaYr+mkkOmlruaUtuWFpeeahCA0IOWAjSIsICLppJDppa7mlLblhaXljaDpm7bllK7mgLvpop3nmoQgMTUlIiwgIue9keS4iumbtuWUrumineWNoOmbtuWUruaAu+mineeahOS4ieaIkCIsICLllYblk4Hpm7bllK7nmoTlop7pgJ/pq5jkuo7ppJDppa7mlLblhaUiXSwgImEiOiAxLCAidyI6ICLpgJDpobnpqoznrpfvvJrppJDppa7ljaDmr5QgPSAxODAwIMO3IDEyMDAwID0gMTUl77yMQiDmraPnoa7jgILllYblk4Hpm7bllK7mmK/ppJDppa7nmoQgMTAyMDAgw7cgMTgwMCDiiYggNS43IOWAje+8jOS4jeaYryA0IOWAje+8m+e9keS4iumbtuWUruWNoOavlCAzMDAwIMO3IDEyMDAwID0gMjUl77yM5LiN5piv5LiJ5oiQ77yb5ZWG5ZOB6Zu25ZSu5aKe6YCfIDUuNSUg5L2O5LqO6aSQ6aWu55qEIDkl44CCIn0sIHsicyI6ICLoi6UgMjAyNCDlubTnvZHkuIrpm7bllK7pop3kv53mjIEgMTIlIOeahOWinumAn++8jDIwMjQg5bm0572R5LiK6Zu25ZSu6aKd57qm5Li65aSa5bCR5Lq/5YWD77yfIiwgIm8iOiBbIjMyMDAg5Lq/5YWDIiwgIjMzMDAg5Lq/5YWDIiwgIjMzNjAg5Lq/5YWDIiwgIjM1MDAg5Lq/5YWDIl0sICJhIjogMiwgInciOiAiMzAwMCDDlyAxLjEyID0gMzM2MCDkur/lhYPjgIIifV19LCB7ImlkIjogIkwyMCIsICJtb2QiOiAi5bi46K+G5Yik5patIiwgInRpdGxlIjogIuaUv+ayu+eQhuiuuuOAgee7j+a1juS4juWcsOeQhiIsICJtaW5zIjogNDUsICJyZWFsIjogZmFsc2UsICJpbnRybyI6IFsi6L+Z5LiA6K++5piv5bi46K+G55qE5Y+m5LiA5Z2X6Ieq55WZ5Zyw77ya5pS/5rK755CG6K6644CB57uP5rWO5bi46K+G5ZKM5Zyw55CG44CC5LiJ5Liq5pa55ZCR5ZCE5pyJ5ZCE55qE6ICD5rOV77ya5pS/5rK755CG6K666ICD5a+55bqU77yI5ZOq5Liq5qaC5b+16YWN5ZOq5Liq6KGo6L+w77yJ77yM57uP5rWO6ICD5YiG57G777yI6L+Z5Liq5bel5YW35b2S6LSi5pS/6L+Y5piv6LSn5biB77yJ77yM5Zyw55CG6ICD56m66Ze06K6w5b+G77yI5ZOq5p2h57q/44CB5ZOq5bqn5bGx44CB5Zyo5ZOq5Liq5L2N572u77yJ44CCIiwgIuaUv+ayu+eQhuiuuuWFiOeri+S4gOS4quahhuaetu+8muekvuS8muS4u+S5ieaguOW/g+S7t+WAvOingiAyNCDkuKrlrZfliIbkuInlsYLigJTigJTlm73lrrblsYLpnaLlr4zlvLrjgIHmsJHkuLvjgIHmlofmmI7jgIHlkozosJDvvIznpL7kvJrlsYLpnaLoh6rnlLHjgIHlubPnrYnjgIHlhazmraPjgIHms5XmsrvvvIzkuKrkurrlsYLpnaLniLHlm73jgIHmlazkuJrjgIHor5rkv6HjgIHlj4vlloTjgILogIPor5XlsLHmmK/mioror43miZPkubHorqnkvaDlvZLlsYLvvIzmoYbmnrbnq4vkvY/kuoblsLHmmK/pgIHliIbpopjjgIIiLCAi57uP5rWO5bi46K+G5oqT5LiA5Liq5YiG55WM77ya5pS/5bqc6Iqx6ZKx5pS256iO55qE5LqL5b2S6LSi5pS/5pS/562W77yI56iO5pS244CB5pSv5Ye644CB5Zu95YC644CB6KGl6LS077yJ77yM5Lit5aSu6ZO26KGM566h6ZKx5aSa6ZKx5bCR55qE5LqL5b2S6LSn5biB5pS/562W77yI5Yip546H44CB5a2Y5qy+5YeG5aSH6YeR546H44CB5YWs5byA5biC5Zy65pON5L2c77yJ44CC5Yik5pat5LiA6YGT6aKY77yM5YWI55yL5YGa5LqL55qE5Li75L2T5piv6LCB44CCIiwgIuWcsOeQhueahOmqqOaetuaYr+WHoOadoee6v+WSjOWHoOe6p+mYtuair++8muenpuWyreKAlOa3ruays+aYr+acgOmHjeimgeeahOS4gOadoee7vOWQiOWcsOeQhuWIhueVjOe6v++8m+WcsOWKv+S4iee6p+mYtuair+acieS4pOadoeWIhueVjOe6v+OAguaKiumqqOaetuiusOeJou+8jOmbtuaVo+eahOawlOWAmeOAgeWcsOW9ouOAgeays+a1geefpeivhumDveiDveaMguS4iuWOu+OAgiJdLCAibWV0aG9kIjogWyLmlL/msrvnkIborrrnlKjlvZLlsYLms5XvvJrnnIvliLDmoLjlv4Pku7flgLzop4LnmoTor43vvIzlhYjliKTmlq3lroPmj4/ov7DnmoTmmK/lm73lrrbjgIHnpL7kvJrov5jmmK/kuKrkurrvvIzlr7nlupTliLDpgqPkuIDlsYLnmoTlm5vkuKror43ph4zmib7vvIzlsYLlr7nkuobnrZTmoYjlsLHlr7nkuobjgIIiLCAi5pe25pS/5qaC5b+15oqT5Y6f5paH6KGo6L+w77ya6YeN6KaB5Lya6K6u5ZKM5paH5Lu26YeM55qE5o+Q5rOV6K6y56m25Y6f6K+N5Y6f5Y+l77yM6YCJ6aG56YeM5o2i5LiA5Liq6L+R5LmJ6K+N5b6A5b6A5bCx6ZSZ77yM5aSN5Lmg5pe25oyJ5Y6f5paH6K6w77yM5YGa6aKY5pe25oyJ5Y6f5paH5a+544CCIiwgIuaXtuaUv+avj+WRqOi3n+S4gOasoe+8muWPqui3n+adg+Wogeadpea6kO+8jOavj+adoeWkp+S6i+iusOWbm+S4quimgee0oOKAlOKAlOaXtumXtOOAgeS4u+S9k+OAgeWBmuS6huS7gOS5iOOAgeWFs+mUruivje+8iOWOn+ivjeWOn+WPpe+8ie+8m+S4jeeUqOWkqeWkqeWIt++8jOavj+WRqOWbuuWumuS4gOasoembhuS4reiusO+8jOiAg+WJjeS4gOS4quaciOaKiui/keS4gOW5tOeahOa4heWNleS7juWktOi/h+S4gOmBje+8jOaWsOeahOaPkOazleS8mOWFiOiusOOAgiIsICLnu4/mtY7popjlhYjorqTkuLvkvZPvvJrotKLmlL/pg6jjgIHmlL/lupzpooTnrpfjgIHnqI7mlLbmlK/lh7rmmK/otKLmlL/mlL/nrZbvvJvkuK3lpK7pk7booYzjgIHliKnnjofjgIHlh4blpIfph5HnjofmmK/otKfluIHmlL/nrZbjgILkuLvkvZPorqTmuIXvvIzliIbnsbvkuI3kvJrplJnjgIIiLCAi6YCa6IOA6YCa57yp5YiG5riF5pa55ZCR77ya6YCa6LSn6Iao6IOA5piv6ZKx5LiN5YC86ZKx44CB54mp5Lu35rao77yM5rK755CG6KaB5pS257Sn6ZO25qC577yb6YCa6LSn57Sn57yp55u45Y+N44CC6aKY55uu57uZ546w6LGh77yM5YWI5Yik5pat5piv5ZOq56eN54q25oCB77yM5YaN6YCJ5pS/562W5pa55ZCR44CCIiwgIuWcsOeQhumimOWFiOeUu+mqqOaetu+8mumYtuair+WIhueVjOOAgeenpuWyrea3ruays+OAgeWto+mjjuWIhueVjOS4ieadoee6v+eahOS9jee9ruWcqOiEkeWtkOmHjOaIkOWbvu+8jOmimOebrumXruWIsOWTquW6p+WxseOAgeWTquadoeays++8jOWFiOWumuS9jeWug+WcqOmqqOaetueahOWTquS4gOS+p+OAgiIsICLmsJTlgJnpopjmipPnu4TlkIjvvJrmsJTmuKnluKblkozlubLmub/ljLrmmK/kuKTkuKrnu7TluqbvvIzpgInpobnluLjmiorkuKTkuKrnu7TluqbnmoTor43kuqTlj4nmi7zplJnvvIzpgJDkuKrnu7TluqbmoLjlr7nlho3kuIvnu5PorrrjgIIiXSwgImV4IjogeyJzIjogIuS+i+mimO+8muS4i+WIl+aOquaWveS4re+8jOWxnuS6jui0p+W4geaUv+etluW3peWFt+eahOaYr++8miIsICJvIjogWyLmj5Dpq5jkuKrkurrmiYDlvpfnqI7otbflvoHngrkiLCAi5LiL6LCD5a2Y5qy+5YeG5aSH6YeR546HIiwgIuWinuWPkeWbveWAuuaJqeWkp+aUv+W6nOaUr+WHuiIsICLmj5Dpq5jnsq7po5/mnIDkvY7mlLbotK3ku7ciXSwgImEiOiAxLCAidyI6ICLlrZjmrL7lh4blpIfph5HnjofnlLHkuK3lpK7pk7booYzosIPmlbTvvIzlsZ7kuo7otKfluIHmlL/nrZbjgILkuKrnqI7jgIHlm73lgLrmmK/otKLmlL/mlL/nrZbvvJvn",
    "sq7po5/mlLbotK3ku7fmmK/ku7fmoLzmlK/mjIHmlL/nrZbvvIzkuI3lvZLov5nkuKTnsbvlhbjlnovlt6XlhbfjgIIifSwgImV4MiI6IHsicyI6ICLkvovpopjkuozvvJrkuIvliJfmjqrmlr3kuK3vvIzlsZ7kuo7otKLmlL/mlL/nrZbnmoTmmK/vvJoiLCAibyI6IFsi5Lit5aSu6ZO26KGM5LiL6LCD5a2Y6LS35qy+5Yip546HIiwgIuaUv+W6nOWinuWKoOWfuuehgOiuvuaWveW7uuiuvuaUr+WHuiIsICLkuK3lpK7pk7booYzlvIDlsZXlhazlvIDluILlnLrmk43kvZwiLCAi5LiK6LCD6YeR6J6N5py65p6E5a2Y5qy+5YeG5aSH6YeR546HIl0sICJhIjogMSwgInciOiAi56ys5LiA5q2l6K6k5Li75L2T77ya5Zub5Liq6YCJ6aG55YWI55yL5piv6LCB5Zyo5YGa5LqL44CCQSDlpK7ooYzkuIvosIPliKnnjofjgIFDIOWkruihjOWFrOW8gOW4guWcuuaTjeS9nOOAgUQg5LiK6LCD5a2Y5qy+5YeG5aSH6YeR546H77yM5YGa5LqL55qE6YO95piv5Lit5aSu6ZO26KGM5oiW6ZO26KGM5L2T57O777yM5b2S6LSn5biB5pS/562W44CCQiDlop7liqDln7rnoYDorr7mlr3lu7rorr7mlK/lh7rvvIzmmK/mlL/lupzlnKjoirHpkrHvvIzlsZ7kuo7otKLmlL/mlL/nrZbjgILmiYDku6XpgIkgQuOAgue7j+a1juWIhuexu+mimOWFiOiupOS4u+S9k+WGjeeci+aJi+aute+8jOmhuuW6j+WIq+WPjeOAgiJ9LCAidHJhcHMiOiBbIuWto+mjjuWMuuS4jumdnuWto+mjjuWMuueahOWIhueVjOe6v+aYr+Wkp+WFtOWuieWyreKAlOmYtOWxseKAlOi0uuWFsOWxseS4gOe6v++8jOS4jeaYr+enpuWyreKAlOa3ruays++8jOS4pOadoee6v+acgOeIseS6kuebuOWGkuWFheOAgiIsICLmoLjlv4Pku7flgLzop4LliKvkuLLlsYLvvJrjgIzoh6rnlLHjgIHlubPnrYnjgIHlhazmraPjgIHms5XmsrvjgI3mmK/npL7kvJrlsYLpnaLvvIzjgIzniLHlm73jgIHmlazkuJrjgIHor5rkv6HjgIHlj4vlloTjgI3miY3mmK/kuKrkurrlsYLpnaLjgIIiLCAi5oiR5Zu95pyA5aSn55qE5reh5rC05rmW5piv6YSx6Ziz5rmW77yM5pyA5aSn55qE5rmW5rOK77yI5ZK45rC05rmW77yJ5piv6Z2S5rW35rmW77yM5Lik5Liq44CM5pyA5aSn44CN6Zeu5rOV5LiN5ZCM44CB562U5qGI5LiN5ZCM77yM5pyA54ix5oiQ5a+55Ye6546w44CCIl0sICJzdW0iOiAi5pS/5rK755CG6K666Z2g5b2S5bGC5ZKM5Y6f5paH77yM57uP5rWO6Z2g6K6k5Li75L2T5YiG6LSi5pS/5LiO6LSn5biB77yM5Zyw55CG6Z2g5LiJ5p2h5YiG55WM57q/5pCt6aqo5p6244CC5LiJ5Liq5pa55ZCR6YO95LiN6Z2g5Li05Zy65Y+R5oyl77yM6Z2g5bmz5pe25oqK5qGG5p626K6w5oiQ5Zu+44CCIiwgInF1aXoiOiBbeyJzIjogIuS4i+WIl+WxseiEieS4re+8jOWxnuS6juaIkeWbveWcsOWKv+esrOS4gOe6p+mYtuair+S4juesrOS6jOe6p+mYtuair+WIhueVjOe6v+eahOaYr++8miIsICJvIjogWyLlpKflhbTlronlsq0iLCAi5aSq6KGM5bGxIiwgIuaYhuS7keWxsSIsICLpm6rls7DlsbEiXSwgImEiOiAyLCAidyI6ICLnrKzkuIDjgIHkuoznuqfpmLbmoq/nmoTliIbnlYznur/mmK/mmIbku5HlsbHigJTnpYHov57lsbHigJTmqKrmlq3lsbHohInkuIDnur/jgILlpKflhbTlronlsq3jgIHlpKrooYzlsbHjgIHpm6rls7DlsbHpg73mmK/nrKzkuozjgIHkuInnuqfpmLbmoq/nmoTliIbnlYznur/jgIIifSwgeyJzIjogIuS4i+WIl+WQhOmhueS4re+8jOWxnuS6juS4reWkrumTtuihjOi0p+W4geaUv+etluW3peWFt+eahOaYr++8miIsICJvIjogWyLosIPmlbTms5XlrprlrZjmrL7lh4blpIfph5HnjociLCAi5Y+R6KGM5Zu95YC656256ZuG5bu66K6+6LWE6YeRIiwgIuiwg+aVtOS4quS6uuaJgOW+l+eojueojueOhyIsICLlop7liqDlr7nlhpzkuJrnmoTotKLmlL/ooaXotLQiXSwgImEiOiAwLCAidyI6ICLlrZjmrL7lh4blpIfph5HnjofmmK/lpK7ooYzkuInlpKfkvKDnu5/otKfluIHmlL/nrZblt6XlhbfkuYvkuIDvvIjlj6bkuKTpobnmmK/lho3otLTnjrDlkozlhazlvIDluILlnLrmk43kvZzvvInjgILlm73lgLrjgIHkuKrnqI7jgIHotKLmlL/ooaXotLTpg73lsZ7kuo7otKLmlL/mlL/nrZbjgIIifSwgeyJzIjogIuWFs+S6juenpuWyreKAlOa3ruays+e6v++8jOS4i+WIl+ivtOazleato+ehrueahOaYr++8miIsICJvIjogWyLmmK/kuprng63luKbkuI7mmpbmuKnluKbnmoTliIbnlYznur8iLCAi5piv5a2j6aOO5Yy65LiO6Z2e5a2j6aOO5Yy655qE5YiG55WM57q/IiwgIuaYr+WGhea1geWMuuS4juWklua1geWMuueahOWIhueVjOe6vyIsICLmmK/ljYrlubLml7HljLrkuI7lubLml7HljLrnmoTliIbnlYznur8iXSwgImEiOiAwLCAidyI6ICLnp6blsq3igJTmt67msrPnur/mmK8gMSDmnIggMOKEgyDnrYnmuKnnur/lkowgODAwIOavq+exs+W5tOetiemZjeawtOmHj+e6v+e7j+i/h+eahOWcsOaWue+8jOWkp+iHtOS5n+aYr+S6mueDreW4puS4juaalua4qeW4puOAgea5v+a2puWMuuS4juWNiua5v+a2puWMuueahOWIhueVjOOAguWto+mjjuS4jumdnuWto+mjjueahOWIhueVjOWcqOWkp+WFtOWuieWyreKAlOmYtOWxseKAlOi0uuWFsOWxseS4gOe6v+OAgiJ9LCB7InMiOiAi56S+5Lya5Li75LmJ5qC45b+D5Lu35YC86KeC5Lit77yM5bGe5LqO5Liq5Lq65bGC6Z2i55qE5Lu35YC85YeG5YiZ5piv77yaIiwgIm8iOiBbIuWvjOW8uuOAgeawkeS4u+OAgeaWh+aYjuOAgeWSjOiwkCIsICLoh6rnlLHjgIHlubPnrYnjgIHlhazmraPjgIHms5XmsrsiLCAi57mB6I2j44CB5piM55ub44CB5byA5pS+44CB5YyF5a65IiwgIueIseWbveOAgeaVrOS4muOAgeivmuS/oeOAgeWPi+WWhCJdLCAiYSI6IDMsICJ3IjogIuS4ieS4quWxgumdouWIq+S4suS9je+8muWbveWutuWxgumdouaYr+WvjOW8uuOAgeawkeS4u+OAgeaWh+aYjuOAgeWSjOiwkO+8m+ekvuS8muWxgumdouaYr+iHqueUseOAgeW5s+etieOAgeWFrOato+OAgeazleayu++8m+S4quS6uuWxgumdouaYr+eIseWbveOAgeaVrOS4muOAgeivmuS/oeOAgeWPi+WWhOOAgiJ9LCB7InMiOiAi5oiR5Zu96Z2i56ev5pyA5aSn55qE55yB57qn6KGM5pS/5Yy65piv77yaIiwgIm8iOiBbIuWGheiSmeWPpOiHquayu+WMuiIsICLmlrDnlobnu7TlkL7lsJToh6rmsrvljLoiLCAi6KW/6JeP6Ieq5rK75Yy6IiwgIumdkua1t+ecgSJdLCAiYSI6IDEsICJ3IjogIuaWsOeWhue7tOWQvuWwlOiHquayu+WMuumdouenr+e6piAxNjYg5LiH5bmz5pa55YWs6YeM77yM5piv5oiR5Zu96Z2i56ev5pyA5aSn55qE55yB57qn6KGM5pS/5Yy677yM57qm5Y2g5YWo5Zu96ZmG5Zyw5oC76Z2i56ev55qE5YWt5YiG5LmL5LiA44CCIn1dfSwgeyJpZCI6ICJMMjEiLCAibW9kIjogIueUs+iuuiIsICJ0aXRsZSI6ICLnlLPorrogwrcg57u85ZCI5YiG5p6QIiwgIm1pbnMiOiA0NSwgInJlYWwiOiBmYWxzZSwgImludHJvIjogWyLnu7zlkIjliIbmnpDmmK/nlLPorrrph4zmnIDog73mi4nlvIDlt67ot53nmoTpopjlnovvvJrlroPkuI3lg4/mpoLmi6zpopjpgqPmoLfnhafnnYDmnZDmlpnmjZ7ngrnlsLHooYzvvIzogIzmmK/opoHmsYLkvaDlhYjnkIbop6PjgIHlho3liIbmnpDjgIHmnIDlkI7ooajmgIHjgILluLjop4Hpl67ms5XmnInkuInnp43vvJrosIjlr7nkuIDlj6Xor53nmoTnkIbop6PjgIHor4TorrrkuIDkuKrop4LngrnmiJbnjrDosaHjgIHliIbmnpDkuIDkuKrpl67popjnmoTljp/lm6DmiJblvbHlk43jgIIiLCAi5YWI5oqK6L+Z57G76aKY55qE6aqo5p6256uL5L2P77ya5oC74oCU5YiG4oCU5oC744CC5byA5aS05piv44CM5oC744CN77ya6Kej6YeK5qaC5b+15oiW6KGo5piO5oCB5bqm77yb5Lit6Ze05piv44CM5YiG44CN77ya5LuO5p2Q5paZ6YeM5o+Q54K85Yeg5Liq6KeS5bqm5bGV5byA5YiG5p6Q77yb57uT5bC+5YaN44CM5oC744CN77ya57uZ5Ye657uT6K665oiW5a+5562W44CC5LiJ5q6157y65LiA5q6177yM5YiG5pWw5bCx57y65LiA5Z2X44CCIiwgIumbtuWfuuehgOacgOWuueaYk+i4qeeahOWdkeaYr+aKiue7vOWQiOWIhuaekOWGmeaIkOamguaLrOmimO+8muaKiuadkOaWmemHjOeahOS6i+S+i+e9l+WIl+S4gOmBje+8jOayoeacieiHquW3seeahOWIhuaekOWSjOWIpOaWreOAgumYheWNt+eci+eahOaYr+WIhuaekOimgeeCueKAlOKAlOeOsOeKtuaYr+S7gOS5iOOAgeS4uuS7gOS5iOOAgeacieS7gOS5iOW9seWTjeOAgeivpeaAjuS5iOWKnu+8jOi/meS6m+WIhuaekOe7tOW6puaJjeaYr+mHh+WIhueCueOAgiIsICLov5jmnInkuIDkuKrlhbPplK7orqTor4bvvJrliIbmnpDnmoTntKDmnZDku43nhLblhajpg6jmnaXoh6rmnZDmlpnjgILmiYDosJPliIbmnpDvvIzmmK/miormnZDmlpnph4znmoTkv6Hmga/mjInop5Lluqbph43mlrDnu4Tnu4fvvIzlubbngrnmmI7lroPku6zkuYvpl7TnmoTlhbPns7vvvIzogIzkuI3mmK/lvJXlhaXoh6rlt7HnmoTnu4/ljoblkozmlrDpl7vjgIIiXSwgIm1ldGhvZCI6IFsi5YWI5Yik6aKY5Z6L5YaN5a6a57uT5p6E77ya55CG6Kej5Y+l5a2Q6aKY6LWw6YeK5LmJ44CB5YiG5p6Q44CB57uT6K6677yb6K+E6K666KeC54K56aKY6LWw6KGo5oCB44CB6L6p6K+B5YiG5p6Q44CB5Yik5pat77yb5ZCv56S657G76aKY55uu6LWw5o+Q54K85YGa5rOV44CB5b2S57qz5YWx5oCn44CC6aKY5Z6L5Yik6ZSZ77yM57uT5p6E5YWo6ZSZ44CCIiwgIuW8gOWktOWFiOmHiuS5ieaIluihqOaAge+8muaKiumimOW5sumHjOWFs+mUruivjeeahOWQq+S5iemAkOS4quino+mHiua4he+8jOaIluesrOS4gOWPpeWwseS6ruaYjuaAgeW6pu+8jOiuqemYheWNt+S6uueri+WIu+efpemBk+S9oOeQhuino+S6humimOebruOAgiIsICLkuK3pl7TmjInop5LluqblsZXlvIDvvJrku47mnZDmlpnph4zmjInnjrDnirbjgIHpl67popjjgIHljp/lm6DjgIHlvbHlk43jgIHlgZrms5XnrYnnu7Tluqbmj5DngrzopoHngrnvvIzkuIDkuKrnu7TluqbkuIDmnaHvvIzmr4/mnaHlhYjlhpnop4Lngrnlj6Xlho3ooaXmnZDmlpnkvp3mja7jgIIiLCAi5YiG5p6Q6KaB5pyJ5YWz57O75oSP6K+G77ya5LiN5Y+q572X5YiX6KaB54K577yM6L+Y6KaB54K55Ye66KaB54K55LmL6Ze055qE5YWz57O74oCU4oCU6L+Z5piv5Y6f5Zug44CB6YKj5piv57uT5p6c77yb6L+Z5piv5oiQ57up44CB6YKj5piv55+t5p2/44CC5YWz57O754K55piO5LqG77yM5omN5Y+r5YiG5p6Q44CCIiwgIue7k+WwvuiQveWIsOe7k+iuuuaIluWvueetlu+8mueUqOS4gOS4pOWPpeaKiuWIhuaekOaUtuadn++8jOe7meWHuuWIpOaWreaIlumSiOWvueaAp+W7uuiuru+8jOWvueetlueCueWIsOS4uuatou+8jOS4jeWxleW8gOaIkOWvueetlumimOOAgiIsICLlhpnlrozlm57lpLTmn6XkuInmrrXvvJrmnInmsqHmnInph4rkuYnmiJbooajmgIHjgIHmnInmsqHmnInkuKTkuKrku6XkuIrliIbmnpDop5LluqbjgIHmnInmsqHmnInnu5PorrrmlLblsL7vvIzkuInmrrXpvZDlhajmiY3kuqTljbfjgIIiXSwgImV4IjogeyJzIjogIuS+i+mimO+8mumimOebruimgeaxguiwiOWvueOAjOWfuuWxguayu+eQhuaXouimgeacieWKm+W6pu+8jOS5n+imgeaciea4qeW6puOAjeeahOeQhuino+OAguS4i+WIl+S9nOetlOaAnei3r+acgOaBsOW9k+eahOaYr++8miIsICJvIjogWyLlj6rop6Pph4rjgIzlipvluqbjgI3mmK/ku4DkuYjmhI/mgJ3vvIzlhpnmu6HlrZfmlbAiLCAi5YWI6Kej6YeK5Yqb5bqm5LiO5rip5bqm55qE5ZCr5LmJ77yM5YaN57uT5ZCI5p2Q5paZ5YiG5p6Q5Lik6ICF5YWz57O777yM5pyA5ZCO5o+Q5Ye65YW86aG+5Lik6ICF55qE57uT6K66IiwgIuaKiuadkOaWmeS4reeahOS6i+S+i+WFqOmDqOaKhOS4gOmBje+8jOS4jeWBmuWIhuaekCIsICLlj6rosIjoh6rlt7HnmoTmhJ/mg7PvvIzkuI3lvJXnlKjmnZDmlpkiXSwgImEiOiAxLCAidyI6ICLnkIbop6Plj6XlrZDpopjnmoTmoIflh4bnu5PmnoTlsLHmmK8gQu+8mumHiuS5ieaJk+WktO+8jOWIhuaekOWxheS4re+8jOe7k+iuuuaUtuWwvu+8jOS4lOWIhuaekOW/hemhu+aJjuagueadkOaWmeOAgkEg5Y+q562U5LiA5Y2K77ybQyDmmK/mioTmnZDmlpnkuI3mmK/liIbm",
    "npDvvJtEIOiEseemu+adkOaWmeepuuWPkeiuruiuuuOAgiJ9LCAiZXgyIjogeyJzIjogIuS+i+mimOS6jO+8muacieS6uuivtO+8muOAjOefreinhumikeiuqemYheivu+WPmOW+l+eijueJh+WMlu+8jOaYr+eZvuWus+iAjOaXoOS4gOWIqeOAguOAjeiwiOWvuei/meWPpeivneeahOeci+azle+8jOS4i+WIl+S9nOetlOaAnei3r+acgOaBsOW9k+eahOaYr++8miIsICJvIjogWyLlrozlhajlkIzmhI/vvIzliJfkuL7noo7niYfljJbpmIXor7vnmoTnp43np43ljbHlrrMiLCAi5a6M5YWo5Y+N5a+577yM5YiX5Li+55+t6KeG6aKR55qE56eN56eN5aW95aSEIiwgIuWFiOiCr+WumuWFtuaPkOmGkueijueJh+WMlumjjumZqeeahOWQiOeQhuaAp++8jOWGjeaMh+WHuuefreinhumikeS5n+acieS8oOaSreefpeivhuOAgemZjeS9jumXqOanm+eahOS7t+WAvO+8jOacgOWQjue7meWHuui+qeivgee7k+iuuiIsICLlj6rop6Pph4rku4DkuYjmmK/noo7niYfljJbpmIXor7vvvIzkuI3lgZror4Tku7ciXSwgImEiOiAyLCAidyI6ICLnrKzkuIDmraXliKTpopjlnovvvJrov5nmmK/or4Torrrop4LngrnpopjvvIzlpITnkIbljp/liJnmmK/ovqnor4HjgILnrKzkuozmraXpgJDpobnlr7nnhafvvJpBIOWFqOebmOi1nuWQjOOAgUIg5YWo55uY5Y+N5a+577yM6YO95Y+q56uZ5LqG5LiA6L6577ybRCDlj6rlgZrmpoLlv7Xop6Pph4rvvIzmsqHmnInliIbmnpDlkozliKTmlq3vvJtDIOWFiOiCr+WumuingueCueaPkOmGkueijueJh+WMlumjjumZqeeahOWQiOeQhuaAp++8jOWGjeaMh+WHuuefreinhumikeWcqOefpeivhuS8oOaSreS4iueahOS7t+WAvO+8jOacgOWQjue7meWHuui+qeivgee7k+iuuuKAlOKAlOWQiOeQhuOAgeeJh+mdouOAgeWIpOaWreS4ieautem9kOWFqO+8jOato+aYr+ivhOiuuumimOeahOagh+WHhue7k+aehOOAguaJgOS7pemAiSBD44CCIn0sICJ0cmFwcyI6IFsi57u85ZCI5YiG5p6Q6aKY5pyA5b+M5Y+q6KGo5oCB5LiN5YiG5p6Q77ya6ZiF5Y235oyJ5YiG5p6Q6KaB54K557uZ5YiG77yM5YWJ5pyJ5LiA5Y+l6KeC54K55ou/5LiN5Yiw5YiG44CCIiwgIuWIhuaekOinkuW6puWIq+WPquebr+edgOmXrumimO+8muaIkOe7qeOAgeWOn+WboOOAgeW9seWTjeOAgeWBmuazlemDveWPr+S7peaYr+WIhuaekOe7tOW6pu+8jOadkOaWmemHjOacieS7gOS5iOWwseeUqOS7gOS5iOOAgiIsICLor4Torrrpopjlj6rnq5nkuIDovrnmmK/lpKflv4zvvJrlk6rmgJXop4LngrnmmI7mmL7niYfpnaLvvIzkuZ/opoHlhYjmjIflh7rlroPmnInpgZPnkIbnmoTpgqPkuIDpnaLvvIzlho3osIjniYfpnaLkuYvlpITvvIzmnIDlkI7nu5nliKTmlq3jgILlhajnm5jlkKblrprlkozlhajnm5jotZ7lkIzpg73lj6rlvpfkuIDljYrliIbjgIIiXSwgInN1bSI6ICLnu7zlkIjliIbmnpDnlKjmgLvigJTliIbigJTmgLvvvJrlvIDlpLTph4rkuYnmiJbooajmgIHvvIzkuK3pl7TmjInnjrDnirbjgIHljp/lm6DjgIHlvbHlk43jgIHlgZrms5XlpJrop5LluqblsZXlvIDlubbngrnmmI7lhbPns7vvvIznu5PlsL7okL3liLDnu5PorrrmiJblr7nnrZbjgILntKDmnZDkuI3lh7rmnZDmlpnvvIzmgIHluqblv4Xpobvovqnor4HvvIzmnIDlv4zlj6rooajmgIHkuI3liIbmnpDjgIIiLCAicXVpeiI6IFt7InMiOiAi57u85ZCI5YiG5p6Q6aKY5pyA5oGw5b2T55qE5L2c562U57uT5p6E5piv77yaIiwgIm8iOiBbIumAmuevh+e9l+WIl+adkOaWmeS6i+S+i++8jOS4jeWKoOamguaLrCIsICLlhYjooajmgIHmiJbph4rkuYnvvIzlho3lpJrop5LluqbliIbmnpDvvIzmnIDlkI7nu5nlh7rnu5PorrrmiJblr7nnrZYiLCAi5Y+q5YaZ5a+5562W77yM5LiN5YGa5Lu75L2V5YiG5p6QIiwgIuWFiOWGmeWvueetlu+8jOacgOWQjuWGjeino+mHiuamguW/tSJdLCAiYSI6IDEsICJ3IjogIuOAjOaAu+KAlOWIhuKAlOaAu+OAjeaYr+e7vOWQiOWIhuaekOeahOagh+WHhuW9ouaAge+8muW8gOWktOS6ruaYjuaAgeW6puaIluino+mHiuamguW/te+8jOS4remXtOWxleW8gOWIhuaekO+8jOe7k+WwvuaUtuadn+WIsOe7k+iuuuaIluWvueetluOAgkHjgIFD44CBRCDpg73nvLrkuobliIbmnpDpopjnmoTmoLjlv4Pnjq/oioLjgIIifSwgeyJzIjogIuWBmuOAjOeQhuino+WIkue6v+WPpeWtkOOAjeexu+mimOebruaXtu+8jOesrOS4gOatpeW6lOivpeWBmuS7gOS5iO+8nyIsICJvIjogWyLlhYjmiormnZDmlpnpgJror7vkuInpgY3lho3or7QiLCAi5YWI5oOz5aW957uT5bC+55qE5a+5562WIiwgIuino+mHiuWPpeWtkOS4reWFs+mUruivjeeahOWQq+S5ie+8jOeCueaYjuWPpeWtkOeahOaVtOS9k+aEj+aAnSIsICLlhYjnu5/orqHmnZDmlpnph4zlh7rnjrDkuoblh6DmrKHov5nkuKror40iXSwgImEiOiAyLCAidyI6ICLph4rkuYnmmK/nkIbop6PpopjnmoTnrKzkuIDph4fngrnvvJrlhbPplK7or43op6Pph4rlh4bkuobvvIzlkI7pnaLnmoTliIbmnpDmiY3mnInmoLnjgILlhYjlhpnlr7nnrZbjgIHlhYjmlbDor43popHpg73poqDlgJLkuobpobrluo/jgIIifSwgeyJzIjogIuivhOiuuumimOe7meWHuuS4gOS4quaYjuaYvueJh+mdoueahOingueCue+8jOacgOaBsOW9k+eahOWkhOeQhuaWueW8j+aYr++8miIsICJvIjogWyLlhajnm5jotZ7lkIzvvIzpobrnnYDop4LngrnlvoDkuIvlhpkiLCAi5YWo55uY5ZCm5a6a77yM5oqK6KeC54K55om56amz5Yiw5bqVIiwgIuaNouS4gOS4quiHquW3seeGn+aCieeahOingueCueadpeWGmSIsICLovqnor4HliIbmnpDvvJrmjIflh7rlhbblkIjnkIbkuYvlpITkuI7niYfpnaLkuYvlpITvvIzlho3nu5nlh7rliKTmlq0iXSwgImEiOiAzLCAidyI6ICLor4TorrrpopjogIPnmoTlsLHmmK/ovqnor4HmgJ3nu7TvvJrniYfpnaLnmoTop4LngrnlvoDlvoDmnInkuIDljYrpgZPnkIbvvIzlhajnm5jotZ7lkIzmiJblhajnm5jlkKblrprpg73lj6rnrZTkuobkuIDljYrjgIJEIOeahOWkhOeQhuaJjeaYr+WujOaVtOeahOivhOiuuue7k+aehOOAgiJ9LCB7InMiOiAi57u85ZCI5YiG5p6Q6aKY55qE5YiG5p6Q6KaB54K55Li76KaB5LuO5ZOq6YeM5p2l77yfIiwgIm8iOiBbIuS7juadkOaWmeS4reaPkOeCvO+8mueOsOeKtuOAgemXrumimOOAgeWOn+WboOOAgeW9seWTjeOAgeWBmuazleetieWkmuinkuW6puS/oeaBryIsICLku47oh6rlt7HnmoTlt6XkvZznlJ/mtLvnu4/pqozkuK3mgLvnu5MiLCAi5LuO6aKY55uu5Lul5aSW55qE5paw6Ze76YeM6KGl5YWFIiwgIuWPqumcgOimgeS7juesrOS4gOWImeadkOaWmemHjOaJviJdLCAiYSI6IDAsICJ3IjogIueUs+iuuuaJgOaciemimOWei+eahOimgeeCuemDveadpeiHque7meWumuadkOaWme+8jOe7vOWQiOWIhuaekOS5n+S4jeS+i+Wklu+8muaKiuadkOaWmemHjOeahOeOsOeKtuOAgeWOn+WboOOAgeW9seWTjeOAgeWBmuazleWIhuinkuW6puaPkOeCvOWHuuadpe+8jOWwseaYr+WIhuaekOmDqOWIhueahOS4u+S9k+OAgue7j+mqjOWSjOadkOaWmeWkluS/oeaBr+mDveS4jeaYr+mHh+eCueadpea6kOOAgiJ9LCB7InMiOiAi57u85ZCI5YiG5p6Q6aKY55qE57uT5bC+6YOo5YiG6YCa5bi45bqU6K+l5YaZ5LuA5LmI77yfIiwgIm8iOiBbIumHjeWkjeS4gOmBjeW8gOWktOeahOihqOaAgSIsICLlho3ooaXlhYXkuKTkuKrmnZDmlpnlpJbnmoTkvovlrZAiLCAi57uZ5Ye657uT6K665oiW5pyJ6ZKI5a+55oCn55qE5a+5562W77yM5oqK5YiG5p6Q5pS25p2f6LW35p2lIiwgIuWGmeS4gOWPpeWPo+WPt+e7k+adnyJdLCAiYSI6IDIsICJ3IjogIue7k+WwvuimgeOAjOiQveOAjeS4i+adpe+8muaIluS4i+e7k+iuuu+8jOaIluaPkOWvueetlu+8jOiuqeaVtOevh+WIhuaekOacieS4quedgOiQveOAgumHjeWkjeihqOaAgeOAgeihpeS+i+WtkOOAgeWWiuWPo+WPt+mDvei1t+S4jeWIsOaUtuadn+S9nOeUqOOAgiJ9XX0sIHsiaWQiOiAiTDIyIiwgIm1vZCI6ICLnlLPorroiLCAidGl0bGUiOiAi55Sz6K66IMK3IOaWh+eroOWGmeS9nCIsICJtaW5zIjogNTAsICJyZWFsIjogZmFsc2UsICJpbnRybyI6IFsi5aSn5L2c5paH5piv55Sz6K6655qE5YiG5YC85aSn5aS077yM5LiA6Iis5Y2gIDM1IOWIsCA0MCDliIbvvIzkuZ/mmK/mnIDorqnpm7bln7rnoYDogIPnlJ/lj5HmgLXnmoTkuIDpopjjgILlhbblrp7lroPmnInlvojnqLPlrprnmoTnq6Dms5XvvJrpmIXljbflhYjnnIvnq4vmhI/lr7nkuI3lr7nvvIzlho3nnIvnu5PmnoTlhajkuI3lhajvvIzmnIDlkI7miY3nnIvmlofph4fjgILmiornq4vmhI/lkoznu5PmnoTnu4PnqLPvvIzmlofph4fmma7pgJrkuZ/og73mi7/liLDkuK3kuIrliIbmlbDjgIIiLCAi5YWI6K+05riF56uL5oSP5piv5LuA5LmI77ya5bCx5piv5L2g6L+Z56+H5paH56ug55qE5Lit5b+D6K6654K577yM5LiA5Y+l6K+d6IO96K+05riF55qE6YKj56eN77yM5q+U5aaC44CM5Lul5a6e5bmy5o6o6L+b5Lmh5p2R5oyv5YW044CN44CC56uL5oSP5LuO5Lik5Liq5Zyw5pa55p2l77ya6aKY5bmy55qE6ZmQ5a6a77yI6aKY55uu57uZ5LqG5Li76aKY6K+N44CB57uZ5LqG6KeS5bqm77yJ5ZKM5p2Q5paZ55qE5Li76aKY77yI5p2Q5paZ5Y+N5aSN6K6y55qE6YKj5Lu25LqL77yJ44CC6ISx56a76L+Z5Lik5qC36Ieq5bex5Y+m6LW36K+d6aKY77yM5piv5L2c5paH5pyA5aSn55qE5LqL5pWF44CCIiwgIue7k+aehOS4iueUqOacgOeos+eahOaAu+WIhuaAu++8muW8gOWktOS6ruingueCue+8jOS4remXtOS4ieS4quWIhuiuuueCueaSkeS9j+WFqOaWh++8jOe7k+WwvuaUtuWbnuadpeOAguWIhuiuuueCueaYr+S4reW/g+iuuueCueeahOS4ieS4quWIhui6q++8muaNouS4ieS4quinkuW6puaKiuWQjOS4gOWPpeivneivtOmAj++8jOavlOWmguS7juaAneaDs+OAgeihjOWKqOOAgeS/nemanOS4ieS4quWxgumdou+8jOaIluS7juS4quS6uuOAgeS8geS4muOAgeaUv+W6nOS4ieS4quS4u+S9k+OAgiIsICLov5nkuIDor77kuI3mlZnljY7kuL3ovp7ol7vvvIzmlZnnmoTmmK/kuI3lh7rkuovmlYXnmoTlhpnms5XvvJrlrqHpopjkuI3ot5HlgY/jgIHmj5DnurLlhYjliJflpb3jgIHmr4/mrrXmnInop4Lngrnlj6XjgIHkuovkvovmpoLmi6znnYDnlKjjgILmiorov5nlm5vmoLflgZrlr7nvvIzkvZzmloflsLHnqLPkuobjgIIiXSwgIm1ldGhvZCI6IFsi5a6h6aKY5a6h5LiJ6YGN77ya56ys5LiA6YGN55yL5Li76aKY77yI5YaZ5LuA5LmI77yJ77yM56ys5LqM6YGN55yL6ZmQ5a6a77yI6KeS5bqm44CB5paH5L2T44CB6Lqr5Lu95pyJ5rKh5pyJ6KaB5rGC77yJ77yM56ys5LiJ6YGN55yL5a2X5pWw77yI5LiA6IisIDEwMDAg5a2X5bem5Y+z77yM5beu5aSq5aSa6KaB5omj5YiG77yJ44CC6aKY5bmy6YeM5YiS57q/57uZ55qE5Y+l5a2Q77yM5b6A5b6A5bCx5piv56uL5oSP55qE6ZKl5YyZ44CCIiwgIuWbnuadkOaWmeWumuiuuueCue+8muaKiuadkOaWmemHjOWPjeWkjeWHuueOsOeahOS4u+mimOivjeaJvuWHuuadpe+8jOe7k+WQiOmimOW5sumZkOWumu+8jOWGmeaIkOS4gOWPpeWujOaVtOeahOS4reW/g+iuuueCue+8jOiHquW3sem7mOW/teS4gOmBje+8mui/meWPpeivneiDveS4jeiDvee7n+mihuWFqOaWh++8nyIsICLliJfmj5DnurLlho3liqjnrJTvvJrnlKjkupTliIbpkp/miorkuInkuKrliIborrrngrnlkozmr4/mrrXopoHnlKjnmoTkuovkvovliJflnKjojYnnqL/kuIrjgILliIborrrngrnkuYvpl7TopoHlubbliJfkuI3ph43lpI3jgIHlkIjotbfmnaXog73mkpHotbfmgLvorrrngrnvvIzov5nmmK/kvZzmlofmnIDlgLzpkrHnmoTkupTliIbpkp/jgIIiLCAi5byA5aS05LiJ5LqU5Y+l5oiQ5q6177ya55Sx5p2Q5paZ6YeM55qE546w6LGh5oiW6Zeu6aKY5YiH5YWl77yM566A55+t5YiG5p6Q77yM5LiA5Lik5Y+l5YaF5Lqu5piO5Lit5b+D6K6654K544CC5byA5aS05LiN57uV6L+c44CB5LiN5aCG5ZCN6KiA44CB5LiN6L+f6L+f5LiN54K56aKY44CCIiwgIuS4u+S9k+auteWbm+atpei1sO+8muingueCueWPpe+8iOWIhuiuuueCue+8ieW8gOWktO+8jOaOpeedgOaRhuS6i+S+i+aIluiusumBk+eQhu+8jOeEtuWQjuWI",
    "huaekOS6i+S+i+WSjOingueCueeahOWFs+ezu++8jOacgOWQjueUqOS4gOWPpeivneWbnuaJo+WIhuiuuueCueOAguavj+autemDveaMiei/meS4quiKguWlj+WGme+8jOe7k+aehOiHqueEtuaVtOm9kOOAgiIsICLnu5PlsL7mlLbmnZ/ljYfljY7vvJrlm57miaPkuK3lv4PorrrngrnvvIzlkbzlupTlvIDlpLTvvIzlj6/ku6XlsZXmnJvmiJblj5Hlh7rlj7flj6zvvIzkvYbkuI3mj5DmlrDop4LngrnjgIHkuI3liqDmlrDkuovkvovjgILlhpnlrozmlbDkuIDpgY3lrZfmlbDvvIzmo4Dmn6XmnInmsqHmnInmvI/lhpnnmoTmrrXokL3jgIIiXSwgImV4IjogeyJzIjogIuS+i+mimO+8muS7peOAjOWunuW5suOAjeS4uuS4u+mimOWGmeaWh+eroO+8jOS4i+WIl+agh+mimOacgOaBsOW9k+eahOaYr++8miIsICJvIjogWyLlhbPkuo7lrp7lubLnmoTkuIDkupvmg7Pms5UiLCAi5Lul5a6e5bmy56yD6KGMIOS5puWGmeaXtuS7o+etlOWNtyIsICLlrp7lubLlvojph43opoEiLCAi5oiR55qE5LiA5aSpIl0sICJhIjogMSwgInciOiAi5aW95qCH6aKY6KaB6KeC54K56bKc5piO44CB5pyJ5paH6YeH5Y+I5omj6aKY77yaQiDnlKjlr7nku5flj6XlvI/miorjgIzlrp7lubLjgI3lkozku7flgLzokL3ngrnpg73ngrnlh7rmnaXkuobjgIJBIOWDj+maj+eslOaPkOe6su+8jEMg5piv5Y+j5Y+35rKh5bGV5byA77yMRCDlrozlhajot5HpopjjgIIifSwgImV4MiI6IHsicyI6ICLkvovpopjkuozvvJrkuK3lv4PorrrngrnmmK/jgIzku6XlpYvmlpfngrnkuq7pnZLmmKXjgI3vvIzkuIvliJfliIborrrngrnooajov7DmnIDop4TojIPnmoTmmK/vvJoiLCAibyI6IFsi5aWL5paX5b6I6YeN6KaBIiwgIumdkuaYpemcgOimgeWli+aWl++8jOWli+aWl+eahOmdkuaYpeacgOe+juS4vSIsICLku6XnkIbmg7PpooboiKrvvIzmiorlpYvmlpflhpnov5vpnZLmmKXnmoTlnZDmoIfvvJvku6XmnKzpoobnq4vouqvvvIzorqnlpYvmlpfmi6XmnInov4fnoaznmoTlupXmsJTvvJvku6Xmi4XlvZPkvZznrZTvvIznlKjlpYvmlpfor6Dph4rpnZLmmKXnmoTku7flgLwiLCAi5aWL5paX44CB5aWL5paX44CB5YaN5aWL5paXIl0sICJhIjogMiwgInciOiAi56ys5LiA5q2l55yL5qCH5YeG77ya5YiG6K6654K56KaB5oiQ5Y+l44CB5pyJ6KeS5bqm5beu5byC44CB6IO95bGV5byA6K666K+B44CC56ys5LqM5q2l6YCQ6aG55a+554Wn77yaQSDlj6rmnInlh6DkuKror43vvIzkuI3mmK/lj6XlrZDvvIzkuZ/msqHmnInlsZXlvIDnmoTnqbrpl7TvvJtCIOaYr+S4gOWPpeWPo+WPt+W8j+eahOihqOaAge+8jOS7jeWBnOeVmeWcqOS4reW/g+iuuueCueWxgumdou+8jOayoeacieWIhuWHuuinkuW6pu+8m0Mg55So5LiJ5Liq5a+55LuX5Y+l5YiG5Yir5LuO55CG5oOz44CB5pys6aKG44CB5ouF5b2T5LiJ5Liq6KeS5bqm5bGV5byA77yM5LqS5LiN6YeN5aSN5Y+I6YO95omj5L2P5aWL5paX5LiO6Z2S5pil77yM5piv6KeE6IyD55qE5YiG6K6654K577ybRCDmmK/lj6Plj7flj6DliqDvvIzmsqHmnInkv6Hmga/ph4/jgILmiYDku6XpgIkgQ+OAgiJ9LCAidHJhcHMiOiBbIuWIhuiuuueCueS5i+mXtOS4jeiDveS6kuebuOmHjeWkje+8jOS5n+S4jeiDveWSjOS4reW/g+iuuueCueiEseiKgu+8muS4ieS4quWIhuiuuueCueaLhuW8gOimgeaYr+S4ieS4quinkuW6pu+8jOWQiOi1t+adpeimgeato+WlveaSkei1t+aAu+iuuueCueOAgiIsICLlvIDlpLTliKvnu5Xov5zvvJrkuInkupTlj6XkuYvlhoXkuq7mmI7op4LngrnvvIzpmIXljbfogIHluIjlhYjnnIvnq4vmhI/vvIzov5/ov5/kuI3ngrnpopjmnIDlkIPkuo/jgIIiLCAi5qCH6aKY5YWI6KGM77ya5qCH6aKY5bCx5piv6K6654K555qE6Zeo6Z2i77yM6KaB6KeC54K56bKc5piO44CB5omj5L2P5Li76aKY44CC5Y+q5YaZ44CM6K665a6e5bmy44CN6L+Z56eN5Y2K5Y+l6K+d5qCH6aKY77yM562J5LqO5rKh5oqK6KeC54K55Lqu5Ye65p2l44CCIl0sICJzdW0iOiAi5aSn5L2c5paH5YWI5a6h6aKY44CB5YaN5a6a6K6654K544CB5YaN5YiX5o+Q57qy77yM57uT5p6E55So5oC75YiG5oC777yM5Li75L2T5q615oyJ6KeC54K55Y+l5Yqg5LqL5L6L5Yqg5YiG5p6Q5Yqg5Zue5omj5YaZ44CC6ZiF5Y235YWI55yL56uL5oSP5ZKM57uT5p6E77yM5oqK6L+Z5Lik5qC35YGa56iz77yM5q+U5aCG6L6e6Je76YeN6KaB5b6X5aSa44CCIiwgInF1aXoiOiBbeyJzIjogIuWGmeeUs+iuuuWkp+S9nOaWh+aXtu+8jOesrOS4gOatpeW6lOivpeWBmuS7gOS5iO+8nyIsICJvIjogWyLlhYjliJfmj5DnurLlho3mhaLmhaLmg7Pnq4vmhI8iLCAi5a6h5riF6aKY5bmy6KaB5rGC77yM57uT5ZCI5p2Q5paZ5Li76aKY56Gu5a6a5Lit5b+D6K6654K5IiwgIuWFiOaKiuW8gOWktOesrOS4gOauteWGmea8guS6riIsICLlhYjmlbDlpb3lrZfmlbDmoLzlrZDlho3liIbphY3mrrXokL0iXSwgImEiOiAxLCAidyI6ICLnq4vmhI/lhrPlrprlhajmlofmiJDotKXvvJrlhYjlrqHpopjlubLvvIjlhpnku4DkuYjkuLvpopjjgIHku4DkuYjmlofkvZPjgIHop5LluqbmnInmsqHmnInpmZDlrprvvInvvIzlho3lm57mnZDmlpnmib7kuLvpopjor43vvIzlrprkuIvkuK3lv4PorrrngrnvvIzmj5DnurLlkozmrrXokL3pg73mmK/kuLrorrrngrnmnI3liqHnmoTjgIIifSwgeyJzIjogIuS4i+WIl+WIhuiuuueCueeahOiuvue9ru+8jOacgOWQiOeQhueahOS4gOe7hOaYr++8iOS4reW/g+iuuueCue+8muS7peWIm+aWsOmpseWKqOS5oeadkeS6p+S4muaMr+WFtO+8ie+8miIsICJvIjogWyLliJvmlrDlvojph43opoHvvJvliJvmlrDpnZ7luLjlhbPplK7vvJvliJvmlrDkuI3lj6/miJbnvLoiLCAi5Lmh5p2R5Lqn5Lia6ZyA6KaB5Yib5paw77yb5Yac5rCR6ZyA6KaB5aKe5pS277yb5Yac5p2R6ZyA6KaB5Lq65omNIiwgIuS7peaKgOacr+WIm+aWsOaPkOWNh+S6p+S4muaViOebiu+8m+S7peaooeW8j+WIm+aWsOaLk+WuvemUgOWUrua4oOmBk++8m+S7peWItuW6puWIm+aWsOa/gOWPkeS4u+S9k+a0u+WKmyIsICLliJvmlrDmmK/nrKzkuIDliqjlipvvvJvliJvmlrDmmK/kuJbnlYzmva7mtYHvvJvliJvmlrDml6DlpITkuI3lnKgiXSwgImEiOiAyLCAidyI6ICJDIOeahOS4ieS4quWIhuiuuueCueS7juaKgOacr+OAgeaooeW8j+OAgeWItuW6puS4ieS4quinkuW6puWxleW8gO+8jOS6kuS4jemHjeWkje+8jOWPiOmDveaJo+S9j+OAjOWIm+aWsOmpseWKqOS6p+S4muaMr+WFtOOAjeOAgkEg5piv5ZCM5LmJ5Y+N5aSN77ybQiDlkI7kuKTkuKrliIborrrngrnohLHnprvkuobjgIzliJvmlrDjgI3ov5nkuKrpopjnnLzvvJtEIOWFqOaYr+epuuazm+WPo+WPt++8jOayoeacieiQveWIsOS5oeadkeS6p+S4muS4iuOAgiJ9LCB7InMiOiAi5aSn5L2c5paH55qE5byA5aS077yM5pyA5oGw5b2T55qE5YaZ5rOV5piv77yaIiwgIm8iOiBbIueUseadkOaWmeS4reeahOeOsOixoeaIlumXrumimOWIh+WFpe+8jOeugOefreWIhuaekOWQjuS6ruaYjuS4reW/g+iuuueCuSIsICLlhYjorrLkuIDkuKrkuI7kuLvpopjml6DlhbPnmoTljoblj7LmlYXkuosiLCAi5oqK5LiJ5Liq5YiG6K6654K55YWI5a6M5pW0572X5YiX5LiA6YGNIiwgIuS7juebmOWPpOW8gOWkqei+n+WcsOWGmei1t++8jOaFouaFouW8leWIsOS4u+mimCJdLCAiYSI6IDAsICJ3IjogIuW8gOWktOi0teWcqOW/q++8muW8leeOsOixoeOAgeeCuemXrumimOOAgeS6ruingueCue+8jOS4ieS6lOWPpeWujOaIkOOAgkLjgIFEIOe7leW+l+Wkqui/nO+8m0Mg5oqK5Li75L2T5q6155qE5YaF5a655o+Q5YmN5YCS5Ye65p2l77yM5byA5aS05ZKM5q2j5paH6YO95Lya5pi+5b6X6YeN5aSN44CCIn0sIHsicyI6ICLkuIvliJfkvb/nlKjmnZDmlpnkuovkvovnmoTmlrnlvI/vvIzplJnor6/nmoTmmK/vvJoiLCAibyI6IFsi5oqK5LqL5L6L5qaC5ous5oiQ5Lik5LiJ5Y+l6K+d77yM5YaN5Yqg5Lul5YiG5p6Q6K+E6K66IiwgIuS4gOS4quWIhuiuuueCuemFjeS4gOS4quacgOi0tOWIh+eahOS6i+S+iyIsICLmiormnZDmlpnkuK3nmoTkuovkvovlpKfmrrXnhafmioTkuIvmnaXlhYXlrZfmlbAiLCAi5LqL5L6L5LmL5ZCO55So5LiA5Y+l6K+d5Zue5omj5YiG6K6654K5Il0sICJhIjogMiwgInciOiAi5pys6aKY6YCJ6ZSZ6K+v55qE5LiA6aG544CC5aSn5q6154Wn5oqE5p2Q5paZ5pei5LiN566X6K666K+B77yM5Lmf5Lya6KKr5oyJ5oqE6KKt5aSE55CG5YiG44CC5q2j56Gu5YGa5rOV5piv5qaC5ous5LqL5L6L44CB5YiG5p6Q5LqL5L6L44CB5Zue5omj6KeC54K577yM6K6p5LqL5L6L5Li66K6654K55pyN5Yqh44CCIn0sIHsicyI6ICLlpKfkvZzmlofnmoTnu5PlsL7vvIzmnIDmgbDlvZPnmoTlhpnms5XmmK/vvJoiLCAibyI6IFsi5o+Q5Ye65LiA5Liq5q2j5paH5rKh6K666K+B6L+H55qE5paw6KeC54K5IiwgIuWbnuaJo+S4u+mimO+8jOaAu+e7k+WFqOaWh++8jOmAguW9k+WNh+WNjuaUtuadnyIsICLlho3ooaXlhYXkuIDkuKrmlrDkuovkvovmiorlrZfmlbDlhpnmu6EiLCAi55So44CM5Lul5LiK5bCx5piv5oiR55qE55yL5rOV44CN6I2J6I2J57uT5p2fIl0sICJhIjogMSwgInciOiAi57uT5bC+55qE5Lu75Yqh5piv5pS277ya5Zue5omj5Lit5b+D6K6654K544CB5ZG85bqU5byA5aS044CB6YCC5bqm5Y2H5Y2O44CCQSDlvJXlhaXmlrDop4LngrnkvJrorqnnu5PmnoTmlaPmjonvvJtDIOeahOaWsOS6i+S+i+W6lOivpeaUvuWcqOato+aWh++8m0Qg6L+H5LqO6ZqP5oSP77yM6LW35LiN5Yiw5pS25p2f5L2c55So44CCIn1dfSwgeyJpZCI6ICJMMjMiLCAibW9kIjogIuiogOivreeQhuinoyIsICJ0aXRsZSI6ICLlrp7or43ovqjmnpDmkK3phY0iLCAibWlucyI6IDI1LCAicmVhbCI6IHRydWUsICJpbnRybyI6IFsi5a6e6K+N6L6o5p6Q6ICD55qE5LiN5piv6K+N5YW46IOM6K+16YeP77yM6ICM5piv6K+t5aKD5LiO5pCt6YWN77ya5ZCM5LiA5Liq5oSP5oCd55qE5Yeg5Liq6K+N77yM5b6A5b6A5Y+q5pyJ5LiA5Liq6IO95ZKM6aKY5bmy5Lit55qE5a6+6K+t44CB5Li76K+t5oiW54q26K+t5L2N572u5Lil5Lid5ZCI57yd44CC5rKz5Y2X55yB6ICD6YC76L6R5aGr56m66YeM77yM5a6e6K+N56m65bi45LiO5oiQ6K+t56m65pCt6YWN5Ye6546w77yM5YWI6Kej5Yaz5pCt6YWN5pyA56Gs55qE5a6e6K+N56m677yM5b6A5b6A6IO955u05o6l5o6S6Zmk5Lik6aG544CCIiwgIuWBmumimOmhuuW6j+aYr+WFiOeci+epuuWJjeepuuWQjueahOaQremFjeWvueixoe+8jOWGjeeci+ivjeS5iei9u+mHjeS4juiMg+WbtOOAguWbuuWumuaQremFjeWmguKAnOS4peiCg+WkhOeQhuOAgeWPkeaJrOS8oOe7n+OAgeenr+e0r+e7j+mqjOKAneimgeW9k+aIkOS4gOS4quaVtOS9k+iusOW/hu+8m+mBh+WIsOi/keS5ieivje+8jOWImeavlOi+g+Wug+S7rOWQhOiHquacgOW4uOaOpeeahOWvueixoe+8jOiAjOS4jeaYr+WHreivreaEn+mAiemhuuecvOeahOOAgiJdLCAibWV0aG9kIjogWyLlhYjplIHlrprmkK3phY3lr7nosaHvvJrnqbrmmK/liqjor43lsLHnnIvlroPmlK/phY3nmoTlrr7or63vvIznqbrmmK/lvaLlrrnor43lsLHnnIvlroPkv67ppbDnmoTlkI3or43vvIzlr7nosaHlrprkuobvvIzlgJnpgInor43nq4vliLvnvKnlsI/jgIIiLCAi5q+U6K+N5LmJ5L6n6YeN77ya6L+R5LmJ6K+N5bi45Zyo5Yqo5L2c5pa55byP44CB56iL5bqm6L276YeN44CB6YCC55So6IyD5Zu05LiK5YiG5bel77yM5aaC4oCc5pS56Imv4oCd5LiT5oyH5ZOB56eN44CB5Zyf5aOk562J5ZOB6LSo5pS55ZaE77yM4oCc5pS56L+b4oCd5aSa5oyH5pa55rOV44CB5bel5L2c44CCIiwgIuavlOaEn+aDheiJsuW9qeS4juivreS9k++8muato+W8j+WFrOaWh+ivreWig+eUqOS5pumdouivje+8jOikkui0rOS4juaWh+auteaAgeW6puW/hemhu+S4gOiHtO+8jOiJsuW9qeWPjeS6huebtOaOpeaOkumZpOOAgiIsICLku6PlhaXpgJror7vpqozmkK3phY3vvJrmiorpgInpobnmlL7lm57ljp/lj6Xov57or7vvvIzmo4Dmn6Xliqjlrr7jgIHlgY/mraPmmK/lkKboh6rnhLbvvIzmnInkuIDlpITliKvmia3lsLHm",
    "t5jmsbDor6Xnu4TjgIIiXSwgImV4IjogeyJzIjogIuWvueafpeWunueahOi/neinhOi/nee6quihjOS4uu+8jOW/hemhu+S+neinhOS+nee6ql9fX1/lpITnkIbvvIznu53kuI3lp5Hmga/ov4HlsLHjgIIiLCAibyI6IFsi5Lil5Y6JIiwgIuS4peiCgyIsICLkuKXls7siLCAi5Lil5qC8Il0sICJhIjogMSwgInciOiAi6YCJQuOAguKAnOS4peiCg+WkhOeQhuKAneaYr+WbuuWumuaQremFje+8jOaMh+iupOecn+OAgemDkemHjeWcsOWkhOe9ru+8jOWuvuivreaYr+KAnOWkhOeQhuKAnei/meS4gOihjOS4uuOAgkTigJzkuKXmoLzigJ3lpJrkv67ppbDopoHmsYLjgIHmoIflh4bjgIHmiafooYzvvIzlpoLkuKXmoLzopoHmsYLvvJtB4oCc5Lil5Y6J4oCd5aSa5L+u6aWw5om56K+E44CB5oOp572a55qE5oCB5bqm77yM5aaC5Lil5Y6J5om56K+E77ybQ+KAnOS4peWzu+KAneW9ouWuueW9ouWKv+OAgeiAg+mqjO+8jOWmguW9ouWKv+S4peWzu+OAguS4ieiAhemDveS4jeiDveS4juKAnOWkhOeQhuKAneaehOaIkOinhOiMg+aQremFjeOAgiJ9LCAiZXgyIjogeyJzIjogIuS7luW9k+Wcul9fX1/mibnor4Tkuobov5nnp43mjqjor7/mia/nmq7nmoTlgZrms5XvvIzopoHmsYLnm7jlhbPpg6jpl6jpmZDmnJ/mlbTmlLnjgIIiLCAibyI6IFsi5Lil6IKDIiwgIuS4peWOiSIsICLkuKXls7siLCAi5Lil5a+GIl0sICJhIjogMSwgInciOiAi6YCJQuOAguKAnOS4peWOieaJueivhOKAneaYr+WbuuWumuaQremFje+8jOW8uuiwg+aJueivhOaAgeW6puS4peWOieOAgeS4jeeVmeaDhemdouOAgkHigJzkuKXogoPigJ3lj6/or7TkuKXogoPmibnor4TvvIzkvYbkvqfph43mgIHluqborqTnnJ/vvIzor63msJTlvLHkuo7popjlubLigJzlvZPlnLrjgIHmjqjor7/mia/nmq7igJ3nmoTmlqXotKPmhI/lkbPvvIzop4TojIPmkK3phY3ku6XkuKXljonkuLrmnIDkvbPvvJtD4oCc5Lil5bO74oCd5b2i5a655b2i5Yq/77ybROKAnOS4peWvhuKAneW9ouWuuee7hOe7h+OAgemAu+i+keWRqOWvhu+8jOWdh+S4jeiDveS/rumlsOaJueivhOOAgiJ9LCAidHJhcHMiOiBbIuWPqueci+ivjeS5ieS4jeeci+Wuvuivre+8muaEj+aAneebuOi/keS4jeetieS6juiDveaQremFje+8jOWFiOmXrui/meS4quivjeW5s+aXtuacgOW4uOWSjOiwgeS4gOi1t+WHuueOsOOAgiIsICLooqvnhp/mgonmhJ/or6/lr7zvvJrotorluLjop4HnmoTor43otoropoHmoLjlr7nlr7nosaHvvIzlpoLigJzmlLnlloTigJ3mjqXnjq/looPjgIHlhbPns7vvvIzigJzmlLnov5vigJ3mjqXmlrnms5XjgIHlt6XkvZzjgIIiLCAi5Y+M56m66aKY5Y+q6aqM5LiA56m677ya5Lik5Liq56m66YO96KaB5Luj5YWl77yM5Lu75LiA56m65pCt6YWN5LiN6YCa77yM5pW057uE5reY5rGw44CCIl0sICJzdW0iOiAi5a6e6K+N6aKY5YWI5oqT5pCt6YWN5a+56LGh77yM5YaN5q+U6L276YeN44CB6IyD5Zu044CB6Imy5b2p77yM5pyA5ZCO5Luj5YWl6YCa6K+777yb5Zu65a6a5pCt6YWN5piv5o+Q6YCf5YWz6ZSu44CCIiwgInF1aXoiOiBbeyJzIjogIuWfuuWxguW5sumDqOimgeWcqOWunui3teS4reS4jeaWrV9fX1/nu4/pqozvvIzmj5Dpq5jop6PlhrPlrp7pmYXpl67popjnmoTog73lipvjgIIiLCAibyI6IFsi56ev57SvIiwgIuiBmumbhiIsICLnp6/ok4QiLCAi56ev5pSSIl0sICJhIjogMCwgInciOiAi6YCJQeOAguKAnOenr+e0r+e7j+mqjOKAneaYr+WbuuWumuaQremFje+8jOaMh+mAkOa4kOiBmumbhue7j+mqjOi/meexu+aKveixoeS6i+eJqeOAgkPigJznp6/ok4TigJ3lpJrmjIfnp6/lrZjpkrHotKLjgIHlipvph4/vvJtE4oCc56ev5pSS4oCd5aSa5oyH5LiA54K554K55pSS6ZKx54mp77ybQuKAnOiBmumbhuKAneaMh+S6uuaIlueJqembhuWQiOWIsOS4gOi1t++8jOmDveS4jeiDveaUr+mFjeaKveixoeeahOKAnOe7j+mqjOKAneOAgiJ9LCB7InMiOiAi5Yac5Lia5LiT5a625aSa5bm06Ie05Yqb5LqOX19fX+Wwj+m6puWTgeenje+8jOS9v+S6qeS6p+eos+atpeaPkOmrmOOAgiIsICJvIjogWyLmlLnoia8iLCAi5pS55q2jIiwgIuaUuei/myIsICLmlLnlloQiXSwgImEiOiAwLCAidyI6ICLpgIlB44CC4oCc5pS56Imv5ZOB56eN4oCd5piv5Yac5Lia5pyv6K+t77yM5oyH6YCa6L+H6YCJ6IKy5pS55ZaE5ZOB56eN5ZOB6LSo44CCROKAnOaUueWWhOKAneaOpeeUn+a0u+OAgeeOr+Wig+OAgeWFs+ezu++8m0LigJzmlLnmraPigJ3mjqXplJnor6/jgIHnvLrngrnvvJtD4oCc5pS56L+b4oCd5o6l5pa55rOV44CB5oqA5pyv44CB5bel5L2c77yM5Z2H5LiN5aaC4oCc5pS56Imv4oCd5LiO4oCc5ZOB56eN4oCd5pCt6YWN5YeG56Gu44CCIn0sIHsicyI6ICLmiJHku6zopoHnu6fnu61fX19f6Imw6Ium5aWL5paX55qE5LyY6Imv5Lyg57uf77yM5oqK5aW95L2c6aOO5bim5Yiw5paw5bKX5L2N5LiK44CCIiwgIm8iOiBbIuWPkeaOmCIsICLlj5HmiawiLCAi5Y+R5oylIiwgIuWPkeWxlSJdLCAiYSI6IDEsICJ3IjogIumAiULjgILigJzlj5HmiazkvKDnu5/jgIHlj5HmiazkvZzpo47igJ3mmK/lm7rlrprmkK3phY3vvIzmjIfkvb/kvJjoia/lk4HotKjlj5HmiazlhYnlpKfjgIJD4oCc5Y+R5oyl4oCd5o6l5L2c55So44CB5LyY5Yq/77ybROKAnOWPkeWxleKAneaOpee7j+a1juOAgeS6i+S4muOAgeWFs+ezu++8m0HigJzlj5HmjpjigJ3mjqXmvZzlipvjgIHkurrmiY3jgIHmlofnianvvIzlnYfkuI3kuI7igJzkvKDnu5/igJ3mkK3phY3jgIIifV19LCB7ImlkIjogIkwyNCIsICJtb2QiOiAi6KiA6K+t55CG6KejIiwgInRpdGxlIjogIuaIkOivreiJsuW9qeWvueixoSIsICJtaW5zIjogMjUsICJyZWFsIjogdHJ1ZSwgImludHJvIjogWyLmiJDor63loavnqbrmnIDluLjop4HnmoTkuKTnsbvpmbfpmLHmmK/mhJ/mg4XoibLlvannlKjlj43lkozkvb/nlKjlr7nosaHplJnkvY3jgILor43kuYnlpKfkvZPlr7nlvpfkuIrov5jkuI3lpJ/vvJropJLkuYnmiJDor63kuI3og73lvaLlrrnooqvmibnor4TnmoTooYzkuLrvvIzlvaLlrrnkurrnmoTmiJDor63kuI3og73lronliLDkuovnianlpLTkuIrvvIzlvaLlrrnlpbPlrZDnmoTkuI3og73nlKjlnKjnlLflrZDouqvkuIrjgIIiLCAi5aSN5Lmg5oiQ6K+t5pe25LiN6KaB5Y+q6K6w6YeK5LmJ77yM6KaB6L+e5ZCM4oCc6Imy5b2p4oCd5ZKM4oCc5a+56LGh4oCd5LiA6LW36K6w77ya6L+Z5Liq5oiQ6K+t5piv6KSS5piv6LSs44CB5bi45b2i5a656LCB44CB5LiN6IO95b2i5a656LCB44CC6ICD5Zy65LiK5YWI55So6L+Z5Lik5oqK562b5a2Q6L+H5ruk77yM5b6A5b6A5Ymp5LiL55qE5bCx5piv562U5qGI44CCIl0sICJtZXRob2QiOiBbIuWFiOWIpOaWh+auteaAgeW6pu+8muS9nOiAheWcqOikkuaJrOi/mOaYr+aJueivhO+8jOepuuWkhOaIkOivreeahOikkui0rOW/hemhu+S4juS5i+S4gOiHtO+8jOiJsuW9qeebuOWPjeebtOaOpeaOkumZpOOAgiIsICLlho3moLjkvb/nlKjlr7nosaHvvJrliIbmuIXkurrjgIHnianjgIHkuovjgIHmma/vvIzku6Xlj4rmgKfliKvjgIHlubTpvoTjgIHouqvku73nrYnpmZDlrprvvIzlpoLigJzosYbolLvlubTljY7igJ3lj6rmjIfljYHkuInlm5vlsoHnmoTlsJHlpbPjgIIiLCAi6K2m5oOV5pyb5paH55Sf5LmJ77ya5aaC4oCc5beu5by65Lq65oSP4oCd5piv5aSn5L2T5Luk5Lq65ruh5oSP77yM4oCc5LiN5YiK5LmL6K664oCd5piv5LiN5Y+v5pu05pS555qE6KiA6K6677yM5oyJ5a2X6Z2i54yc5b+F6ZSZ44CCIiwgIueoi+W6puS4juivreWig+WvueS9je+8muaWh+auteWPquaYr+KAnOeVpeaciei/m+atpeKAneS4jeiDveWhq+KAnOeqgemjnueMm+i/m+KAne+8jOWkuOWkp+aIlue8qeWwj+mDveeul+S4jeWQiOivreWig+OAgiJdLCAiZXgiOiB7InMiOiAi5LuW5Zyo5bmz5Yeh5bKX5L2N5LiK5Yeg5Y2B5bm05aaC5LiA5pel77yMX19fX++8jOaKiuavj+S4gOS7tuWwj+S6i+mDveWBmuWIsOaegeiHtO+8jOi1ouW+l+S6hue+pOS8l+eahOS/oeS7u+OAgiIsICJvIjogWyLotLnlsL3lv4PmnLoiLCAi5aSE5b+D56ev6JmRIiwgIuWFouWFouS4muS4miIsICLmjJbnqbrlv4PmgJ0iXSwgImEiOiAyLCAidyI6ICLpgIlD44CC5paH5q615piv6KSS5oms6K+t5aKD77yM4oCc5YWi5YWi5Lia5Lia4oCd5b2i5a655YGa5LqL6LCo5oWO5Yuk5oGz77yM6Imy5b2p5LiO5a+56LGh6YO95ZCI44CCQuKAnOWkhOW/g+enr+iZkeKAneOAgUTigJzmjJbnqbrlv4PmgJ3igJ3jgIFB4oCc6LS55bC95b+D5py64oCd6YO95ZCr6LSs5LmJ77yM5aSa5b2i5a655Li66L6+5Yiw5p+Q56eN55uu55qE6Ium5b+D6LCL566X77yM5LiO6KSS5oms6K+t5aKD5Yay56qB77yM5YWo6YOo5o6S6Zmk44CCIn0sICJleDIiOiB7InMiOiAi6L+Z5a+55aSr5aa757uT5ama5LiJ5Y2B5bm077yM5pel5bi455u45aSE5LuN5LqS55u45bCK6YeN44CB56S86K6p5pyJ5Yqg77yM5Y+v6LCTX19fX+OAgiIsICJvIjogWyLkuIDop4Hpkp/mg4UiLCAi6Z2S5qKF56u56amsIiwgIuebuOaVrOWmguWuviIsICLokI3msLTnm7jpgKIiXSwgImEiOiAyLCAidyI6ICLpgIlD44CC4oCc55u45pWs5aaC5a6+4oCd5b2i5a655aSr5aa75LqS55u45bCK6YeN44CB5aaC5a+55b6F5a6+5a6i77yM5q2j5ZCI4oCc5LqS55u45bCK6YeN44CB56S86K6p5pyJ5Yqg4oCd44CCQuKAnOmdkuaiheeruemprOKAneaMh+W5vOaXtuS6suWvhueahOeUt+Wls+eOqeS8tO+8jOW8uuiwg+erpeW5tOaDheiwiu+8m0TigJzokI3msLTnm7jpgKLigJ3mjIflgbbnhLbnm7jpgYfvvJtB4oCc5LiA6KeB6ZKf5oOF4oCd5oyH5Yid6KeB5YC+5b+D77yM5Z2H5LiO57uT5ama5LiJ5Y2B5bm055qE6K+t5aKD5LiN56ym44CCIn0sICJ0cmFwcyI6IFsi6Imy5b2p5YWI6KGM77ya6LSs5LmJ5oiQ6K+t5Ye6546w5Zyo6KSS5oms5Y+l5Lit77yM5ZOq5oCV6K+N5LmJ5rK+6L655Lmf5b+F6aG75o6S6Zmk44CCIiwgIuWvueixoemUmeS9je+8muWmguKAnOagqeagqeWmgueUn+KAneW9ouWuueiJuuacr+W9ouixoe+8jOKAnOe7mOWjsOe7mOiJsuKAneW9ouWuueWPmei/sOaPj+WGme+8jOWvueixoeS4jeWQjOS4jeWPr+S6kuaNouOAgiIsICLmnJvmlofnlJ/kuYnvvJrmi7/kuI3lh4bnmoTmiJDor63lm57mg7PlroPnmoTluLjop4HnlKjkvovvvIzkuI3opoHmjInljZXkuKrlrZfmi7zmhI/mgJ3jgIIiXSwgInN1bSI6ICLmiJDor63popjlhYjnrZvoibLlvanjgIHlho3moLjlr7nosaHjgIHlho3pmLLmnJvmlofnlJ/kuYnvvIzkuInlhbPpg73ov4fmiY3pgInjgIIiLCAicXVpeiI6IFt7InMiOiAi5LiL5YiX5Y+l5a2Q5Lit77yM5oiQ6K+t5L2/55So5q2j56Gu55qE5LiA6aG55piv77yaIiwgIm8iOiBbIui/meevh+aWh+eroOaWh+S4jeWKoOeCue+8jOa2guaUueW+l+S4gOWhjOeziua2guOAgiIsICLku5blgZrkuovkuIDkuJ3kuI3oi5/vvIzov57lsI/mlbDngrnlkI7kuInkvY3pg73opoHmoLjlr7njgIIiLCAi6L+Z5L2N6ICB5Lq65bm06YC+5Y+k56iA77yM5q2j5YC86LGG6JS75bm05Y2O44CCIiwgIuS7lueahOaWueahiOW3ruW8uuS6uuaEj++8jOWkp+WutumDveW+iOS4jea7oeaEj+OAgiJdLCAiYSI6IDEsICJ3IjogIumAiULjgILigJzkuIDkuJ3kuI3oi5/igJ3lvaLlrrnlgZrkuovorqTnnJ/nu4boh7TvvIzkuI7moLjlr7nlsI/mlbDngrnnmoTor63looPlkLvlkIjjgIJE4oCc5beu5by65Lq65oSP4oCd5piv5aSn5L2T5Luk5Lq65ruh5oSP77yM5LiO4oCc5b6I5LiN5ruh5oSP4oCd55+b55u+77ybQeKAnOaWh+S4jeWKoOeCueKAneaMh+WGmeaWh+eroOS4gOawlOWRteaIkOOAgeaXoOmcgOa2guaUue+8jOS4juKAnOa2guaUueW+l+S4gOWhjOeziua2guKAneefm+ebvu+8m0PigJzosYbolLvlubTljY7igJ3mjIfljYHkuInlm5vlsoHlsJHlpbPvvIzkuI3og73lvaLlrrnogIHkurrvvIzlr7nosaHplJnkvY3jgIIifSwgeyJzIjogIuWlueato+WAvF9fX1/vvIzlr7nmnKrmnaXlhYXmu6HmhqfmhqzvvIznq4vlv5fogIPkuIrlv4Pku6rnmoTlpKflrabjgIIiLCAibyI6IFsi6LGG6JS75bm05Y2OIiwgIuW5tOWvjOWKm+W8uiIsICLogIHl",
    "vZPnm4rlo64iLCAi6aOO5Y2O5q2j6IyCIl0sICJhIjogMCwgInciOiAi6YCJQeOAgueUseKAnOeri+W/l+iAg+S4iuWkp+WtpuKAneWPr+efpeaYr+WNgeWHoOWygeeahOWwkeWls++8jOKAnOixhuiUu+W5tOWNjuKAneS4k+aMh+WNgeS4ieWbm+WygeeahOWwkeWls++8jOWvueixoeWHhuehruOAgkTigJzpo47ljY7mraPojILigJ3lpJrlvaLlrrnpnZLlubTkurrmnJ3msJTok6zli4PvvIzlubTpvoTlgY/lpKfkuJTkuI3pmZDmgKfliKvvvJtC4oCc5bm05a+M5Yqb5by64oCd5oyH5bm057qq6L2744CB57K+5Yqb5pe677yM5aSa55So5LqO5oiQ5bm05Lq677ybQ+KAnOiAgeW9k+ebiuWjruKAneW9ouWuueiAgeW5tOS6uu+8jOWdh+S4jeWQiOOAgiJ9LCB7InMiOiAi5LuW5Li65LqG6LCL5Y+W56eB5Yip77yMX19fX++8jOS4jeaDnOe8lumAoOadkOaWmeasuumql+e7hOe7h++8jOacgOe7iOWPl+WIsOWkhOWIhuOAgiIsICJvIjogWyLml6Dlvq7kuI3oh7MiLCAi5L2T6LS05YWl5b6uIiwgIuaXoOaJgOS4jeeUqOWFtuaegSIsICLlhbPmgIDlpIfoh7MiXSwgImEiOiAyLCAidyI6ICLpgIlD44CC4oCc5peg5omA5LiN55So5YW25p6B4oCd5piv6LSs5LmJ77yM5oyH5LuA5LmI5p6B56uv5omL5q616YO955So5b6X5Ye65p2l77yM5LiO4oCc6LCL5Y+W56eB5Yip44CB57yW6YCg5p2Q5paZ4oCd55qE6LSs5pal6K+t5aKD5LiA6Ie044CCQeKAnOaXoOW+ruS4jeiHs+KAneOAgULigJzkvZPotLTlhaXlvq7igJ3jgIFE4oCc5YWz5oCA5aSH6Iez4oCd6YO95piv6KSS5LmJ77yM5b2i5a6554Wn6aG+5ZGo5Yiw77yM6Imy5b2p5LiO5paH5q6155u45Y+N44CCIn1dfSwgeyJpZCI6ICJMMjUiLCAibW9kIjogIuiogOivreeQhuinoyIsICJ0aXRsZSI6ICLkuLvml6jpopgiLCAibWlucyI6IDI1LCAicmVhbCI6IHRydWUsICJpbnRybyI6IFsi5Li75peo6aKY6Zeu4oCc6L+Z5q616K+d5Li76KaB6K6y5LqG5LuA5LmI4oCd77yM562U5qGI5b+F6aG76KaG55uW5YWo5q6155qE5qC45b+D5L+h5oGv77yM5pei5LiN6IO95Y+q5oqT5L2P5LiA5Liq5L6L5a2Q77yM5Lmf5LiN6IO95oqK5paH5q615rKh6K+055qE5YaF5a655ouU6auY5oiQ57uT6K6644CC5a6D5piv54mH5q616ZiF6K+755qE5q+N6aKY77yM5oSP5Zu+44CB5qCH6aKY6aKY6YO95bu656uL5Zyo5Li75peo5Yik5pat5LmL5LiK44CCIiwgIuino+mimOeahOWFs+mUruaYr+aJvuS4reW/g+WPpe+8muiuruiuuuaWh+eci+ingueCueWPpe+8jOivtOaYjuaWh+eci+WvueixoeWKoOeJueW+ge+8jOiusOWPmeaWh+eci+S6i+S7tuWKoOaDheaEn+OAguS+i+WtkOOAgeaVsOaNruOAgeW8leeUqOmAmuW4uOaYr+S4uuS4reW/g+acjeWKoeeahOiuuuaNru+8jOS4jeiDveWPjeWuouS4uuS4u+W9k+S4u+aXqOOAgiJdLCAibWV0aG9kIjogWyLlhYjliJLliIbnu5PmnoTvvJrmib7ovazmipjjgIHpgJLov5vjgIHlm6DmnpzjgIHmgLvliIbnrYnmoIflv5fvvIzliKTmlq3lk6rpg6jliIbmmK/kvZzogIXnnJ/mraPmg7PlvLrosIPnmoTjgIIiLCAi5o+Q54K85Lit5b+D5Y+l77ya5oqK5q+P5Y+l5Y6L57yp5oiQ55+t6K+t77yM6YeN5aSN5Ye6546w55qE5qC45b+D6K+N5b6A5b6A5bCx5piv5Li75peo55qE5YWz6ZSu6K+N44CCIiwgIumAiemhueavlOWvueS4ieWOn+WIme+8muimhuebluWFqOauteOAgeihqOi/sOWHhuehruOAgeeoi+W6puS4jeWkuOWkp++8m+WPquiusuWxgOmDqOOAgeWBt+aNouamguW/teOAgeaXoOS4reeUn+acieeahOaOkumZpOOAgiIsICLorabmg5Xorrrmja7lnovpgInpobnvvJrkvovlrZDjgIHmlbDmja7jgIHku5bkurrop4Lngrnlho3lhbfkvZPvvIzkuZ/lj6rmmK/mlK/mkpHmnZDmlpnvvIzkuI3og73lvZPkuLvml6jjgIIiXSwgImV4IjogeyJzIjogIuWfjuW4guabtOaWsOS4jeiDveWPquebr+edgOW7uuetkeWkluinguOAguiAgeaXp+Wwj+WMuuaUuemAoOS4re+8jOeuoee9keiAgeWMluOAgeWBnOi9pumavuOAgeWFu+iAgeiuvuaWvee8uuWkseetiemXrumimOebtOaOpeW9seWTjeWxheawkeeUn+a0u++8m+WPquacieaKiuWfuuehgOiuvuaWveihpem9kOOAgeWFrOWFseacjeWKoei3n+S4iu+8jOWxheawkeeahOiOt+W+l+aEn+aJjeS8muecn+ato+aPkOWNh+OAgui/meauteivneS4u+imgeW8uuiwg+eahOaYr++8miIsICJvIjogWyLogIHml6flsI/ljLrlrZjlnKjlgZzovabpmr7pl67popgiLCAi5Z+O5biC5pu05paw6KaB6KGl6b2Q5Z+656GA6K6+5pa95LiO5YWs5YWx5pyN5YqhIiwgIuWxheawkeiOt+W+l+aEn+WPluWGs+S6juWFu+iAgeiuvuaWvSIsICLln47luILmm7TmlrDlupTph43op4blu7rnrZHlpJbop4Lorr7orqEiXSwgImEiOiAxLCAidyI6ICLpgIlC44CC6aaW5Y+l5ZCm5a6a4oCc5Y+q55uv5aSW6KeC4oCd77yM5ZCO5paH5YiX5Li+6Zeu6aKY5bm26JC95Yiw4oCc6KGl6b2Q5Z+656GA6K6+5pa944CB6Lef5LiK5YWs5YWx5pyN5Yqh4oCd77yMQuWujOaVtOimhuebluS4reW/g+OAgkTkuI7kvZzogIXmgIHluqbnm7jlj43vvJtB5Y+q5piv5YiX5Li+55qE6Zeu6aKY5LmL5LiA77yM5bGe5bGA6YOo5L+h5oGv77ybQ+aKiuiOt+W+l+aEn+WNleS4gOW9kuWboOS6juWFu+iAgeiuvuaWve+8jOS7peWBj+amguWFqOOAgiJ9LCAiZXgyIjogeyJzIjogIuWPpOexjeaVsOWtl+WMluS4jeaYr+eugOWNleWcsOaKiue6uOmhteaLjeaIkOWbvueJh+OAguiLpee8uuS5j+e7n+S4gOeahOiRl+W9leagh+WHhuWSjOajgOe0ouezu+e7n++8jOa1t+mHj+W9seWDj+WPquS8muaIkOS4uumavuS7peWIqeeUqOeahOKAnOaVsOWtl+S7k+W6k+KAne+8m+WPquacieW7uueri+inhOiMg+eahOWFg+aVsOaNruS4juWFqOaWh+ajgOe0ou+8jOWPpOexjei1hOa6kOaJjeiDveecn+ato+iiq+eglOeptuWSjOS8oOaSreOAgui/meauteivneeahOS4u+aXqOaYr++8miIsICJvIjogWyLlj6TnsY3lvbHlg4/mlbDph4/lt7Lnu4/ljYHliIblup7lpKciLCAi5ouN54Wn5piv5Y+k57GN5L+d5oqk55qE5pyA5aW95pa55byPIiwgIuWPpOexjeS8oOaSreS4u+imgemdoOeglOeptuS6uuWRmCIsICLlj6TnsY3mlbDlrZfljJbpnIDopoHop4TojIPokZflvZXkuI7mo4DntKLns7vnu58iXSwgImEiOiAzLCAidyI6ICLpgIlE44CC5paH5q6155So4oCc5LiN5piv4oCm4oCm5Y+q5pyJ4oCm4oCm4oCd5by66LCD6KeE6IyD6JGX5b2V5LiO5qOA57Si55qE5b+F6KaB5oCn77yMROWHhuehruamguaLrOOAgkHlj6rmmK/og4zmma/kv6Hmga/vvJtC5LiO5paH5q614oCc5LiN5piv566A5Y2V5ouN54Wn4oCd55u45oKW77ybQ+aXoOS4reeUn+acie+8jOaWh+auteacquiwiOS8oOaSreS4u+S9k+OAgiJ9LCAidHJhcHMiOiBbIuaKiuS+i+WtkOW9k+S4u+aXqO+8muS+i+WtkOWGjeeUn+WKqOS5n+WPquaYr+iuuuaNru+8jOmAiemhueWPquWkjei/sOS+i+WtkOeahOS4gOW+i+aOkumZpOOAgiIsICLnqIvluqblpLjlpKfvvJrmlofmrrXor7TigJzmnInliqnkuo7igJ3kuI3og73pgInigJzlhrPlrprkuobigJ3vvIzor7TigJzpg6jliIbigJ3kuI3og73pgInigJzlhajpg6jigJ3jgIIiLCAi5YG35o2i5Li75L2T77ya5rOo5oSP6YCJ6aG55Li76K+t5piv5ZCm5LiO5paH5q615LiA6Ie077yM5Li75L2T5o2i5LqG77yM5Li75peo5bCx5Y+Y5LqG44CCIl0sICJzdW0iOiAi5Li75peo6aKY5om+5Lit5b+D5Y+l44CB5oqT5YWz6ZSu6K+N77yM6YCJ6aG56KaB5YWo6KaG55uW44CB5LiN5aS45aSn44CB5LiN5YG35o2i44CCIiwgInF1aXoiOiBbeyJzIjogIuedoeecoOS4jei2s+S8mumZjeS9juazqOaEj+WKm+S4juiusOW/huW3qeWbuuiDveWKm+OAgueglOeptuWPkeeOsO+8jOi/nue7reS4gOWRqOavj+aZmuWPquedoeWFreWwj+aXtueahOS6uu+8jOWPjeW6lOmAn+W6puaYjuaYvuS4i+mZje+8jOS4lOW+gOW+gOS9juS8sOiHquW3seeahOeWsuWKs+eoi+W6puOAguWboOatpO+8jOS/neivgeWFhei2s+edoeecoOaYr+e7tOaMgeiupOefpeWKn+iDveeahOmHjeimgeWfuuehgOOAgui/meauteivneS4u+imgeivtOaYju+8miIsICJvIjogWyLmr4/mmZrnnaHlha3lsI/ml7botrPlpJ/kuoYiLCAi5Lq65Lus5a655piT5L2O5Lyw55ay5Yqz56iL5bqmIiwgIuWFhei2s+edoeecoOWvueiupOefpeWKn+iDveW+iOmHjeimgSIsICLlj43lupTpgJ/luqblj6/ku6Xorq3nu4Pmj5DljYciXSwgImEiOiAyLCAidyI6ICLpgIlD44CC5paH5q615YWI6K6y552h55yg5LiN6Laz55qE5Y2x5a6z77yM5pyA5ZCO5Lul4oCc5Zug5q2k4oCd5b6X5Ye657uT6K6677yMQ+ato+aYr+e7k+iuuuWPpeeahOamguaLrOOAgkLmmK/noJTnqbbkuK3nmoTlsYDpg6jnu4boioLvvJtE5paH5q615pyq5o+Q6K6t57uD77ybQeS4juaWh+aEj+ebuOWPje+8jOWFreWwj+aXtuW3suiiq+ivgeaYjuWvvOiHtOWPjeW6lOS4i+mZjeOAgiJ9LCB7InMiOiAi6Z2e6YGX5L+d5oqk5LiN6IO95Y+q6Z2g5oqK5oqA6Im65b2V5oiQ6KeG6aKR5a2Y6L+b5qGj5qGI44CC5oqA6Im655qE55Sf5ZG95Yqb5Zyo5LqO5Lyg5om/5Lq655qE5rS75oCB5a6e6Le15ZKM5LiO5pel5bi455Sf5rS755qE6L+e5o6l77yb6K6p5bm06L275Lq65oS/5oSP5a2m44CB55So5b6X5LiK77yM5Lyg5om/5omN5LiN5Lya5pat5Luj44CC6L+Z5q616K+d5oSP5Zyo5by66LCD77yaIiwgIm8iOiBbIuW5tOi9u+S6uumDveS4jeaEv+aEj+WtpuS5oOmdnumBlyIsICLpnZ7pgZfmioDoibrlt7Lnu4/lhajpg6jmlq3ku6MiLCAi6KeG6aKR5qGj5qGI5a+56Z2e6YGX5L+d5oqk5q+r5peg5L2c55SoIiwgIumdnumBl+S/neaKpOmHjeWcqOa0u+aAgeS8oOaJv+S4juWunumZheW6lOeUqCJdLCAiYSI6IDMsICJ3IjogIumAiUTjgILmlofmrrXlkKblrprigJzlj6rpnaDlrZjmoaPigJ3vvIzlvLrosIPmtLvmgIHlrp7ot7XkuI7nlJ/mtLvov57mjqXvvIxE5YeG56Gu44CCQ+aKiuKAnOS4jeiDveWPqumdoOKAneWkuOWkp+S4uuKAnOavq+aXoOS9nOeUqOKAne+8m0HjgIFC5Z2H5peg5Lit55Sf5pyJ5LiU56iL5bqm57ud5a+577yM5paH5q615bm25pyq5aaC5q2k5pat6KiA44CCIn0sIHsicyI6ICLov5HlubTmnaXvvIzljr/ln5/mtojotLnluILlnLrmjIHnu63ljYfmuKnjgILlv6vpgJLov5vmnZHjgIHnm7Tmkq3luKbotKforqnkvJjotKjlhpzkuqflk4HotbDlh7rlpKflsbHvvIzkuZ/orqnmnZHmsJHlnKjlrrbpl6jlj6PlsLHog73kubDliLDkuLDlr4znmoTllYblk4HvvJvljr/ln5/mraPmiJDkuLrmi4nliqjlhoXpnIDnmoTmlrDnqbrpl7TjgILov5nmrrXor53kuLvopoHorrLnmoTmmK/vvJoiLCAibyI6IFsi5b+r6YCS6L+b5p2R6Kej5Yaz5LqG5omA5pyJ54mp5rWB6Zeu6aKYIiwgIuebtOaSreW4pui0p+aUueWPmOS6hui0reeJqeS5oOaDryIsICLlhpzkuqflk4HotKjph4/kuI3mlq3mj5Dpq5giLCAi5Y6/5Z+f5raI6LS55biC5Zy65oiQ5Li65YaF6ZyA5paw56m66Ze0Il0sICJhIjogMywgInciOiAi6YCJROOAgummluWPpeeCueaYjuWOv+Wfn+a2iOi0ueWNh+a4qe+8jOacq+WPpeaAu+e7k+WFtuaIkOS4uuWGhemcgOaWsOepuumXtO+8jETopobnm5blhajmrrXjgIJC44CBQ+WPquaYr+S4remXtOeahOWxgOmDqOeOsOixoe+8m0HigJzmiYDmnInnianmtYHpl67popjigJ3nqIvluqblpLjlpKfvvIzmlofmrrXmnKrkvZzmraTmlq3oqIDjgIIifV19LCB7ImlkIjogIkwyNiIsICJtb2QiOiAi6KiA6K+t55CG6KejIiwgInRpdGxlIjogIuaEj+WbvuaOqOaWrSIsICJtaW5zIjogMjUsICJyZWFsIjogdHJ1ZSwgImludHJvIjogWyLmhI/lm77mjqjmlq3popjpl67igJzkvZzogIXmhI/lnKjor7TmmI7ku4DkuYjigJ3vvIzlroPmr5TkuLvml6jpopjlpJrotbDkuIDmraXvvJrkuI3ku4XopoHor7vmh4LmlofmrrXor7Tkuobku4DkuYjvvIzov5jopoHmjqjmlq3kvZzogIXmg7Porqnor7vogIXlvpflh7rku4DkuYjnu5PorrrjgIHph4flj5bku4DkuYjooYzliqjjgILlr7nnrZbnsbvjgIHlkK/npLrnsbvjgIHlkbzlkIHnsbvpgInpobnluLjmmK/nrZTmoYjjgIIiLCAi5L2G5o6o5pat5b+F6aG75pyJ5o2u",
    "77ya5Y+q6IO95rK/552A5paH5q6155qE6YC76L6R5pa55ZCR5bCP5q2l5bu25Ly477yM5LiN6IO96Lez5Yiw5paH5q615LmL5aSW55qE5a6P5aSn57uT6K6644CC5Yeh5piv5paH5q615rKh5pyJ6ZO65Z6r55qE5a+5562W44CB5rKh5pyJ5oyH5ZCR55qE6K+E5Lu377yM6YO95bGe5LqO6L+H5bqm5o6o5pat44CCIl0sICJtZXRob2QiOiBbIuWFiOWumuS4u+aXqOWGjeaOqOaEj+Wbvu+8muS4u+aXqOaYr+KAnOivtOS6huS7gOS5iOKAne+8jOaEj+WbvuaYr+KAnOaDs+iuqeS9oOaAjuS5iOWBmuaIluaAjuS5iOeci+KAne+8jOWcqOS4u+aXqOS4iumhuuWKv+aOqOS4gOatpeOAgiIsICLnnIvmlofmrrXokL3ngrnvvJrnu5PlsL7nmoTlkbzlkIHjgIHlu7rorq7jgIHorabnpLrlvoDlvoDlsLHmmK/mhI/lm77miYDlnKjvvIzpl67popjlnovmlofmrrXmhI/lm77lpJrkuLrlr7nnrZbjgIIiLCAi5o6S6Zmk6L+H5bqm5o6o5pat77ya6YCJ6aG55byV5YWl5paw5Li75L2T44CB5paw6aKG5Z+f44CB5paw57uT6K6677yM5oiW56iL5bqm6L+c6LaF5paH5q6177yM5LiA5b6L5reY5rGw44CCIiwgIuWMuuWIhuingueCueS4juS6i+Wunu+8muS9nOiAheW8leeUqOS7luS6uuingueCueaXtu+8jOazqOaEj+S9nOiAheaYr+i1nuWQjOi/mOaYr+WPjemps++8jOaEj+Wbvui3n+S9nOiAheaAgeW6pui1sOOAgiJdLCAiZXgiOiB7InMiOiAi5LiA5Lqb5Zyw5pa55Li66L+95rGC57u/5YyW546H77yM55uy55uu5byV6L+b5aSW5p2l5qCR56eN77yM57uT5p6c5rC05Zyf5LiN5pyN44CB55eF6Jmr5a6z6aKR5Y+R77yM5ZCO5pyf5YW75oqk5oiQ5pys5bGF6auY5LiN5LiL44CC57u/5YyW5pys5piv5aW95LqL77yM5L2G6L+d6IOM6Ieq54S26KeE5b6L55qE4oCc6YCf5oiQ57u/5YyW4oCd77yM5pyA57uI5Y+q5Lya5b6X5LiN5YG/5aSx44CC5L2c6ICF5oSP5Zyo5o+Q6YaS77yaIiwgIm8iOiBbIue7v+WMlueOh+aMh+agh+W6lOW9k+WPlua2iCIsICLln47luILnu7/ljJblupTpgbXlvqroh6rnhLbop4TlvovjgIHlm6DlnLDliLblrpwiLCAi5aSW5p2l5qCR56eN5LiA5b6L5LiN6IO95byV6L+bIiwgIuWFu+aKpOaIkOacrOaYr+e7v+WMlueahOacgOWkp+mXrumimCJdLCAiYSI6IDEsICJ3IjogIumAiULjgILmlofmrrXmibnor4Tnm7Lnm67lvJXov5vjgIHov53og4zop4TlvovvvIzmhI/lm77mmK/mj5DphpLnu7/ljJbopoHlm6DlnLDliLblrpzjgIHpgbXlvqrop4TlvovvvIxC6aG65Yq/5o6o5Ye644CCQeKAnOWPlua2iOaMh+agh+KAneaWh+auteacquaPkO+8jOWxnui/h+W6puaOqOaWre+8m0PigJzkuIDlvovkuI3og73igJ3nqIvluqbnu53lr7nvvIzmlofmrrXlj43lr7nnmoTmmK/nm7Lnm67lvJXov5vvvJtE5Y+q5oqT5L2P5oiQ5pys5LiA5Liq57uG6IqC77yM5LiN5piv5L2c6ICF6JC954K544CCIn0sICJleDIiOiB7InMiOiAi5p+Q5Y2a54mp6aaG5oqK6aaG6JeP5paH54mp5YGa5oiQ5Y+v6Kem5pG455qE5aSN5Yi25ZOB77yM5bm26YWN5LiK55uy5paH6Kej6K+077yM6KeG6Zqc6KeC5LyX56ys5LiA5qyh6IO94oCc5Lqy5omL4oCd5oSf5Y+X6Z2S6ZOc5Zmo55qE57q56aWw44CC5paH5YyW5pyN5Yqh55qE5rip5bqm77yM5b6A5b6A5bCx6JeP5Zyo6L+Z5Lqb5Li65bCR5pWw5Lq65aSa5oOz5LiA5q2l55qE57uG6IqC6YeM44CC5L2c6ICF5oSP5Zyo6K+05piO77yaIiwgIm8iOiBbIuaWh+eJqeWkjeWItuWTgeWPr+S7peabv+S7o+ecn+WTgeWxleWHuiIsICLmlofljJbmnI3liqHlupTlhbPms6jnibnmrornvqTkvZPnmoTpnIDmsYIiLCAi55uy5paH6Kej6K+05bqU5oiQ5Li65omA5pyJ5bGV6KeI55qE5qCH6YWNIiwgIumdkumTnOWZqOe6uemlsOacgOmAguWQiOinpuaRuOS9k+mqjCJdLCAiYSI6IDEsICJ3IjogIumAiULjgILkuovkvovliqDmnKvlj6Xngrnor4TvvIzmhI/lm77mmK/ogq/lrprkuLrnibnmrornvqTkvZPlpJrmg7PkuIDmraXnmoTmlofljJbmnI3liqHvvIxC5YeG56Gu44CCQeWBt+aNouamguW/te+8jOWkjeWItuWTgeaYr+S4uuinpuaRuOS9k+mqjOiAjOmdnuabv+S7o+WxleWHuu+8m0PigJzmiYDmnInlsZXop4jmoIfphY3igJ3ov4fluqbmjqjmlq3vvJtE5Y+q5piv57uG6IqC77yM5pyq6Kem5Y+K5L2c6ICF6JC954K544CCIn0sICJ0cmFwcyI6IFsi5o6o5b6X5aSq6L+c77ya5paH5q616K6y5LiA5Liq546w6LGh77yM6YCJ6aG55LiK5Y2H5Yiw5Yi25bqm44CB5Zu95a625bGC6Z2i77yM5aSa5Y2K6L+H5bqm44CCIiwgIuWPquWkjei/sOS4jeaOqOaWre+8muaEj+WbvumimOS4ree6r+Wkjei/sOe7huiKgueahOmAiemhueW+gOW+gOS4jeWmguWvueetluOAgeWQr+ekuuexu+mAiemhueOAgiIsICLmgIHluqblj43ovazvvJrkvZzogIXmibnor4TnmoTnjrDosaHvvIzpgInpobnljbTlvZPmiJDlgLzlvpfmjqjlub/nmoTlgZrms5XvvIznm7TmjqXmjpLpmaTjgIIiXSwgInN1bSI6ICLmhI/lm77popjlnKjkuLvml6jln7rnoYDkuIrpobrlir/mjqjkuIDmraXvvIzmnInmja7jgIHpgILluqbjgIHlkIjmgIHluqbjgIIiLCAicXVpeiI6IFt7InMiOiAi6ICB5a2X5Y+36Iul5Y+q5a6I552A6ICB5oub54mM44CB5LiN5pS56L+b5Lqn5ZOB5ZKM5pyN5Yqh77yM5YaN5rex5Y6a55qE5oOF5oCA5Lmf55WZ5LiN5L2P5bm06L275raI6LS56ICF77yb5ZSv5pyJ5Zyo5Lyg5om/5Lit5Yib5paw77yM5omN6IO96K6p5ZOB54mM5Y6G5LmF5byl5paw44CC5L2c6ICF5oSP5Zyo5by66LCD77yaIiwgIm8iOiBbIuW5tOi9u+a2iOi0ueiAheS4jeWWnOasouS8oOe7n+WTgeeJjCIsICLogIHmi5vniYzlupTlvZPlhajpg6jmm7TmjaIiLCAi6ICB5a2X5Y+355qE5oOF5oCA5q+r5peg5Lu35YC8IiwgIuiAgeWtl+WPt+W6lOWcqOS8oOaJv+S4reWIm+aWsOaxguWPmCJdLCAiYSI6IDMsICJ3IjogIumAiUTjgILmlofmrrXku6XigJzllK/mnInlnKjkvKDmib/kuK3liJvmlrDigJ3okL3ngrnvvIzmhI/lm77ljbPlvLrosIPkvKDmib/kuI7liJvmlrDlubbph43vvIxE5YeG56Gu44CCQ+WQpuWumuaDheaAgOS7t+WAvOS4juaWh+aEj+S4jeespu+8jOaWh+auteivtOeahOaYr+aDheaAgOS4jei2s+S7peeVmeS6uu+8m0Hml6DkuK3nlJ/mnInvvJtC4oCc5YWo6YOo5pu05o2i4oCd6L+H5bqm5o6o5pat44CCIn0sIHsicyI6ICLosIPmn6XmmL7npLrvvIzkuI3lsJHpnZLlsJHlubTog73nhp/nu4Pkvb/nlKjnn63op4bpopHova/ku7bvvIzljbTor7TkuI3muIXkuIDmnaHkv6Hmga/nmoTmnaXmupDmmK/lkKblj6/pnaDjgILkvJrmk43kvZzkuI3nrYnkuo7kvJrliKTmlq3vvIzlqpLku4vntKDlhbvmlZnogrLkup/lvoXooaXkuIrigJzovqjliKvnnJ/kvKrigJ3ov5nkuIDor77jgILkvZzogIXmhI/lnKjlkbzlkIHvvJoiLCAibyI6IFsi56aB5q2i6Z2S5bCR5bm05L2/55So55+t6KeG6aKRIiwgIuWKoOW8uumdkuWwkeW5tOeahOWqkuS7i+e0oOWFu+aVmeiCsiIsICLnn63op4bpopHova/ku7blupTnroDljJbmk43kvZwiLCAi5L+h5oGv5p2l5rqQ5peg6ZyA5qC45a6eIl0sICJhIjogMSwgInciOiAi6YCJQuOAguaWh+auteaMh+WHuuS8muaTjeS9nOS4jeS8muWIpOaWreeahOmXrumimO+8jOiQveeCueaYr+ihpeS4iuWqkuS7i+e0oOWFu+aVmeiCsu+8jELkuLrlr7nnrZblnovmhI/lm77jgIJB4oCc56aB5q2i4oCd6L+H5bqm5o6o5pat77ybQ+S4jumXrumimOaXoOWFs++8m0TkuI7mlofmhI/nm7jlj43jgIIifSwgeyJzIjogIua5v+WcsOiiq+iqieS4uuKAnOWcsOeQg+S5i+iCvuKAne+8jOiDveWHgOWMluawtOi0qOOAgeiwg+iThOa0quawtOOAgeW6h+aKpOeUn+eJqeOAgueEtuiAjOS4gOS6m+WcsOaWueWbtOWepua5v+WcsOaQnuW8gOWPke+8jOefreacn+W+l+WIqe+8jOmVv+acn+WNtOWKoOWJp+S6huWGhea2neS4jueUn+aAgemAgOWMluOAguS9nOiAheaEj+WcqOivtOaYju+8miIsICJvIjogWyLmub/lnLDlvIDlj5HnmoTnu4/mtY7mlYjnm4rlvojpq5giLCAi5bqU5L+d5oqk5rm/5Zyw44CB6YG/5YWN55+t6KeG5byA5Y+RIiwgIuWGhea2neWujOWFqOeUseWbtOWepumAoOaIkCIsICLmub/lnLDlj6rog73nlKjkuo7nlJ/mgIHkv53miqQiXSwgImEiOiAxLCAidyI6ICLpgIlC44CC5paH5q615YWI6K6y5rm/5Zyw5Lu35YC877yM5YaN5om56K+E5Zu05Z6m55qE6ZW/5pyf5Y2x5a6z77yM5oSP5Zu+5piv5ZG85ZCB5L+d5oqk44CB5Y+N5a+555+t6KeG5byA5Y+R77yMQuWHhuehruOAgkHkuI7kvZzogIXmgIHluqbnm7jlj43vvJtD4oCc5a6M5YWo4oCd56iL5bqm5aS45aSn77ybROKAnOWPquiDveKAnee7neWvueWMlu+8jOaWh+auteacquaOkumZpOWQiOeQhuWIqeeUqOOAgiJ9XX0sIHsiaWQiOiAiTDI3IiwgIm1vZCI6ICLoqIDor63nkIbop6MiLCAidGl0bGUiOiAi6K+t5Y+l5o6S5bqPIiwgIm1pbnMiOiAyNSwgInJlYWwiOiB0cnVlLCAiaW50cm8iOiBbIuivreWPpeaOkuW6j+mimOe7meWHuuaJk+S5seeahOS6lOWFreWPpeivne+8jOimgeaxguaOkuaIkOmAu+i+kemAmumhuueahOivreauteOAguWug+iAg+eahOaYr+ivreevh+ihlOaOpe+8muivnemimOWmguS9leW8leWFpeOAgeaMh+S7o+aMh+WQkeiwgeOAgeWFs+iBlOivjeWmguS9lemFjeWvueOAgeaXtumXtOS4jumAu+i+kemhuuW6j+WmguS9leaOqOi/m+OAgiIsICLkuI3opoHpgJDlj6Xnoazmi7zjgILlhYjmib7pppblj6XvvIjlvJXlhaXor53popjjgIHml6DmjIfku6Pkvp3otZbvvInvvIzlho3nlKjmjYbnu5Hms5XmiorlhbPns7vnoa7lrprnmoTlj6XlrZDnu5HmiJDnu4TvvIzmnIDlkI7nlKjpgInpobnmjpLpmaTms5Xlrprluo/vvIzpgJ/luqblkozlh4bnoa7njofpg73mm7Tpq5jjgIIiXSwgIm1ldGhvZCI6IFsi5a6a6aaW5Y+l77ya6aaW5Y+l6YCa5bi45byV5YWl6IOM5pmv5oiW6K+d6aKY77yM5LiN5Lul4oCc6L+Z44CB6YKj44CB5Zug5q2k44CB5L2G5piv4oCd562J5L6d6LWW5YmN5paH55qE6K+N5byA5aS044CCIiwgIuaJvuaNhue7ke+8muaMh+S7o+ivjeaJvuWFiOihjOivjeOAgeWFs+iBlOivjeaJvumFjeWvueWPpeOAgemXruetlOWPpeebuOmCu+OAgeaXtumXtOivjeaMieWFiOWQju+8jOWFiOe7keaIkOWwj+e7hOWQiOOAgiIsICLpobrpgLvovpHpk77vvJrmjInmj5Dlh7rpl67popjigJTliIbmnpDljp/lm6DigJTnu5nlh7rlr7nnrZbvvIzmiJbmgLvigJTliIbjgIHnjrDosaHigJTmnKzotKjnmoTpobrluo/mjqjov5vjgIIiLCAi55So6YCJ6aG55o6S6Zmk77ya5q+P5Liq6YCJ6aG55q+U5a+56aaW5Y+l44CB5o2G57uR57uE44CB5bC+5Y+l5piv5ZCm5oiQ56uL77yM6YCQ6aG55reY5rGw44CCIl0sICJleCI6IHsicyI6ICLlsIbkuIvliJflj6XlrZDmjpLluo/vvJrikaDov5nnp43igJzlvq7mm7TmlrDigJ3mipXlhaXlsI/jgIHop4HmlYjlv6vvvIzmt7Hlj5flsYXmsJHmrKLov47jgILikaHogIHml6flsI/ljLrmlLnpgKDkuI3lv4XlpKfmi4blpKflu7rjgILikaLmr5TlpoLliqDoo4XnlLXmoq/jgIHlop7orr7lgZzovabkvY3jgIHkv67nvK7lgaXouqvorr7mlr3jgILikaPpgJrov4flsI/op4TmqKHjgIHmuJDov5vlvI/nmoTmlLnpgKDvvIzlsLHog73mmL7okZfmlLnlloTlsYXkvY/njq/looPjgILikaTlhbblhbPplK7lnKjkuo7pl67pnIDkuo7msJHvvIzmiorpkrHoirHlnKjlsYXmsJHmnIDpnIDopoHnmoTlnLDmlrnjgILmraPnoa7pobrluo/mmK/vvJoiLCAibyI6IFsi4pGj4pGh4pGi4pGk4pGgIiwgIuKRoeKRo+KRoOKRouKRpCIsICLikaHikaPikaLikaDikaQiLCAi4pGh4pGi4pGj4pGg4pGkIl0sICJhIjogMiwgInciOiAi6YCJQ+OAguKRoeaPkOWHuuingueCueS9nOmmluWPpe+8m+KRo+aJv+aOpeivtOaYjua4kOi/m+aUuemAoOeahOaViOaenO+8m+KRouKAnOavlOWmguKAneS4vuS+i+e0p+i3n+KRo++8m+KRoOKAnOi/meenjeW+ruabtOaWsOKAneaMh+S7o+WJjeaWh+aUuemAoOaWueW8j++8m+KRpOKAnOWFtuWFs+mUruKAneaUtuWwvueCueaYjuimgeeCueOAgkTkuK3ikaLkuL7kvovlh7rnjrDlnKjikaPkuYvliY3vvIzkvovlrZDml6DmiYDkvp3pmYTv",
    "vJtB5Lul4pGj5byA5aS05LiU4pGh5L2N572u6ZSZ5Lmx77ybQuS4reKRoOWcqOKRouS5i+WJje+8jOKAnOi/meenjeKAneaMh+S7o+acquaYjuOAgiJ9LCAiZXgyIjogeyJzIjogIuWwhuS4i+WIl+WPpeWtkOaOkuW6j++8muKRoOS5heiAjOS5heS5i++8jOWcn+WjpOadv+e7k+OAgeiCpeWKm+S4i+mZjeOAguKRoeS4uui/veaxguS6p+mHj++8jOS4gOS6m+WGnOaIt+i/h+mHj+aWveeUqOWMluiCpeOAguKRouefreacn+WGheS9nOeJqeehruWunumVv+W+l+W/q+OAguKRo+WboOatpO+8jOaOqOW5v+a1i+Wcn+mFjeaWueaWveiCpeWKv+WcqOW/heihjOOAguKRpOS9huWMluiCpeaui+eVmeS8muegtOWdj+Wcn+WjpOe7k+aehOOAguato+ehrumhuuW6j+aYr++8miIsICJvIjogWyLikaHikaLikaTikaDikaMiLCAi4pGh4pGk4pGi4pGg4pGjIiwgIuKRouKRoeKRpOKRoOKRoyIsICLikaHikaLikaDikaTikaMiXSwgImEiOiAwLCAidyI6ICLpgIlB44CC4pGh5Lqk5Luj6IOM5pmv5L2c6aaW5Y+l77yb4pGi6K6y55+t5pyf5pWI5p6c77yb4pGk4oCc5L2G4oCd6L2s5oqY6K6y5Y2x5a6z77yb4pGg4oCc5LmF6ICM5LmF5LmL4oCd5om/5o6l5Y2x5a6z55qE57uT5p6c77yb4pGj4oCc5Zug5q2k4oCd5b6X5Ye65a+5562W5pS25bC+44CCQui9rOaKmOi/h+aXqe+8jOKRoueahOefreacn+aViOaenOaXoOWkhOWuieaUvu+8m0Pku6XikaLlvIDlpLTnvLrkuY/kuLvor63og4zmma/vvJtE5Lit4pGg5Zyo4pGk5LmL5YmN77yM57uT5p6c5YWI5LqO5Y6f5Zug44CCIn0sICJ0cmFwcyI6IFsi5oyH5Luj5oKs56m677ya5Lul4oCc6L+Z44CB5YW244CB6L+Z56eN4oCd5byA5aS055qE5Y+l5a2Q77yM5YmN6Z2i5b+F6aG75pyJ5a6D5oyH5Luj55qE5YaF5a6544CCIiwgIuWFs+iBlOivjemUmemFje+8muKAnOiZveeEtuKAneimgeaJvuKAnOS9huaYr+KAne+8jOKAnOWboOatpOKAneWJjemdouW/hemhu+acieWOn+WboO+8jOKAnOavlOWmguKAneWJjemdouW/hemhu+acieamguaLrOOAgiIsICLlsL7lj6Xlrprkub7lnaTvvJrmgLvnu5Plj6XjgIHlr7nnrZblj6XpgJrluLjlnKjmnIDlkI7vvIzpgInpobnlsL7lj6XmmI7mmL7mmK/kvovlrZDmiJbnu4boioLnmoTlj6/lhYjmjpLpmaTjgIIiXSwgInN1bSI6ICLmjpLluo/lhYjlrprpppblj6XjgIHlho3nu5Hnu4TlkIjjgIHpobrpgLvovpHpk77vvIzmnIDlkI7nlKjpgInpobnpgJDpobnmjpLpmaTjgIIiLCAicXVpeiI6IFt7InMiOiAi5bCG5LiL5YiX5Y+l5a2Q5o6S5bqP77ya4pGg6K+75Lmm6LS15Zyo5Z2a5oyB77yM6LS15Zyo5oCd6ICD44CC4pGh5pyJ5Lq66K+75Lmm5Y+q5rGC5pWw6YeP77yM5Zur5Zu15ZCe5p6j44CC4pGi6L+Z5qC36K+75a6M5LiA5pys77yM5pS26I635a+l5a+l44CC4pGj5q+P5aSp6K+75LiA54K577yM6L656K+76L655oOz77yM5pel56ev5pyI57Sv6Ieq5pyJ6ZW/6L+b44CC4pGk5Y+v6KeB77yM6K+75Lmm55qE5pa55rOV5q+U6YCf5bqm5pu06YeN6KaB44CC5q2j56Gu6aG65bqP5piv77yaIiwgIm8iOiBbIuKRoOKRoeKRouKRo+KRpCIsICLikaHikaLikaDikaPikaQiLCAi4pGh4pGg4pGi4pGj4pGkIiwgIuKRoOKRo+KRoeKRouKRpCJdLCAiYSI6IDEsICJ3IjogIumAiULjgILikaHmj5Dlh7rlj43pnaLnjrDosaHkvZzpppblj6XvvJvikaLigJzov5nmoLfigJ3mjIfku6Plm6vlm7XlkJ7mnqPnmoTnu5PmnpzvvJvikaDovazlhaXmraPpnaLop4LngrnvvJvikaPlhbfkvZPor7TmmI7lnZrmjIHkuI7mgJ3ogIPnmoTlgZrms5XvvJvikaTigJzlj6/op4HigJ3mgLvnu5PmlLblsL7jgIJB5Lul6KeC54K55Y+l5byA5aS05LiU4pGh4pGi5LiO4pGg6KGU5o6l56qB5YWA77ybQ+S4reKRouaMh+S7o+iQveepuu+8m0Tpobrluo/miorlj43pnaLnjrDosaHmlL7ov5vmraPpnaLorrrov7DkuYvlkI7vvIzpgLvovpHmlq3oo4LjgIIifSwgeyJzIjogIuWwhuS4i+WIl+WPpeWtkOaOkuW6j++8muKRoOWug+iDveiHquWKqOivhuWIq+mBk+i3r+agh+W/l+WSjOihjOS6uuOAguKRoeaXoOS6uumpvumptuaxvei9puato+mAkOatpei1sOi/m+eOsOWunuOAguKRoumBh+WIsOeqgeWPkeaDheWGteaXtu+8jOezu+e7n+S8mui/hemAn+WItuWKqOOAguKRo+i/meW+l+ebiuS6juS8oOaEn+WZqOS4jueul+azleeahOi/m+atpeOAguKRpOS4jei/h++8jOWFtuWuieWFqOaAp+S7jemcgOWcqOWkjeadgui3r+WGteS4ree7p+e7remqjOivgeOAguato+ehrumhuuW6j+aYr++8miIsICJvIjogWyLikaDikaHikaLikaPikaQiLCAi4pGh4pGg4pGj4pGi4pGkIiwgIuKRoeKRoOKRouKRo+KRpCIsICLikaHikaPikaDikaLikaQiXSwgImEiOiAyLCAidyI6ICLpgIlD44CC4pGh5byV5YWl6K+d6aKY5L2c6aaW5Y+l77yb4pGg4oCc5a6D4oCd5oyH5Luj5peg5Lq66am+6am25rG96L2m6K6y5Yqf6IO977yb4pGi5om/5o6l6K6y56qB5Y+R5bqU5a+577yb4pGj4oCc6L+Z4oCd5oyH5Luj5LiK6L+w6IO95Yqb77yM5b2S5Zug5LqO5oqA5pyv6L+b5q2l77yb4pGk4oCc5LiN6L+H4oCd6L2s5oqY5pS25bC+44CCROS4reKRo+W9kuWboOi/h+aXqe+8m0Hku6XigJzlroPigJ3lvIDlpLTmjIfku6PmgqznqbrvvJtC5Lit4pGj5o+S5YWl4pGg4pGi5LmL6Ze077yM5omT5pat5Yqf6IO95Y+Z6L+w44CCIn0sIHsicyI6ICLlsIbkuIvliJflj6XlrZDmjpLluo/vvJrikaDmuIXmmajvvIzoloTpm77nrLznvannnYDmnZHluoTjgILikaHmnZHmsJHku6zpmYbnu63kuIvnlLDlirPkvZzjgILikaLlpKrpmLPljYfotbfvvIzpm77msJTmuJDmuJDmlaPljrvjgILikaPnlLDph47ph4zkvKDmnaXpmLXpmLXpuJ/puKPjgILikaTmlrDnmoTkuIDlpKnlsLHov5nmoLflvIDlp4vkuobjgILmraPnoa7pobrluo/mmK/vvJoiLCAibyI6IFsi4pGg4pGi4pGj4pGh4pGkIiwgIuKRoOKRouKRoeKRo+KRpCIsICLikaDikaHikaLikaPikaQiLCAi4pGi4pGg4pGh4pGj4pGkIl0sICJhIjogMSwgInciOiAi6YCJQuOAguaMieaXtumXtOaOqOi/m++8muKRoOa4heaZqOiWhOmbvu+8m+KRouWkqumYs+WNh+i1t+mbvuaVo++8m+KRoeadkeawkeS4i+eUsO+8m+KRo+eUsOmHjum4n+m4o++8m+KRpOaAu+e7k+aUtuWwvuOAgkPkuK3mnZHmsJHlnKjpm77mlaPkuYvliY3kuIvnlLDvvIzkuI7igJzpmYbnu63igJ3mj4/lhpnnmoTpobrluo/kuI3lkIjvvJtE5Lul4pGi5byA5aS05pe26Ze05YCS572u77ybQeS4reKRo+WcqOKRoeS5i+WJje+8jOm4n+m4o+WcuuaZr+S4juWKs+S9nOmhuuW6j+mioOWAkuOAgiJ9XX0sIHsiaWQiOiAiTDI4IiwgIm1vZCI6ICLoqIDor63nkIbop6MiLCAidGl0bGUiOiAi6K+t5Y+l6KGU5o6l5aGr56m6IiwgIm1pbnMiOiAyNSwgInJlYWwiOiB0cnVlLCAiaW50cm8iOiBbIuivreWPpeihlOaOpemimOWcqOivreauteS4reaMluWOu+S4gOaVtOWPpe+8jOimgeaxguS7jumAiemhueS4remAieWHuuWhq+WFpeWQjuS4iuS4i+aWh+acgOi/nui0r+eahOS4gOWPpeOAguepuueahOS9jee9ruWGs+WumuWKn+iDve+8muWPpemmluimgeaAu+mihuaIluW8leWFpe+8jOWPpeS4reimgeaJv+S4iuWQr+S4i++8jOWPpeWwvuimgeaAu+e7k+aIluWNh+WNjuOAgiIsICLop6Ppopjml7bmiornqbrliY3nqbrlkI7lkITor7vkuIDpgY3vvIzmmI7noa7nqbrlj6XopoHmib/mjqXku4DkuYjjgIHlvJXlh7rku4DkuYjvvIzlho3nnIvpgInpobnnmoTor53popjjgIHmjIfku6PjgIHlhbPogZTor43mmK/lkKblr7nlvpfkuIrjgILlj6rnnIvljZXlj6XmnKzouqvpgJrpobrkuI3nrpfmlbDvvIzlv4XpobvkuI7kuIrkuIvmloflkqzlkIjjgIIiXSwgIm1ldGhvZCI6IFsi5YWI55yL56m655qE5L2N572u77ya6aaW5Y+l5a6a6K+d6aKY5pa55ZCR77yM5Lit5Y+l5YGa5qGl5qKB77yM5bC+5Y+l5YGa5oC757uT77yM5Yqf6IO95YWI6KGM44CCIiwgIuaKk+ihlOaOpee6v+e0ou+8muepuuWJjeepuuWQjueahOaMh+S7o+ivjeOAgeWFs+iBlOivjeOAgemHjeWkjeWFs+mUruivje+8jOWGs+WumuepuuWPpeeahOWGheWuueS4juivreawlOOAgiIsICLor53popjkuIDoh7TvvJrnqbrlj6XkuLvor63lkozorrrov7Dlr7nosaHopoHkuI7kuIrkuIvmlofkuIDoh7TvvIznqoHnhLbmjaLkuLvkvZPnmoTpgInpobnmjpLpmaTjgIIiLCAi5Luj5YWl6YCa6K+777ya5pW05q616L+e6K+75LiA6YGN77yM6K+t5rCU44CB6YC76L6R44CB5oyH5Luj6YO96aG65omN5a6a56i/44CCIl0sICJleCI6IHsicyI6ICLkvKDnu5/miYvoibrnmoTkvKDmib/vvIzpnaDnmoTkuI3ku4XmmK/luIjlgoXmiYvmiormiYvnmoTmlZnjgIJfX19f44CC5Y+q5pyJ6K6p5a2m5b6S5Zyo55yf5a6e6K6i5Y2V5Lit5Y+N5aSN5omT56Oo77yM5oqA6Im65omN6IO95LuO4oCc55yL5Lya4oCd5Y+Y5oiQ4oCc5YGa5Lya4oCd44CC5aGr5YWl5qiq57q/5pyA5oGw5b2T55qE5piv77yaIiwgIm8iOiBbIuWmguS7iuaEv+aEj+WtpuaJi+iJuueahOS6uui2iuadpei2iuWwkSIsICLmiYvoibrkurrnmoTmlLblhaXmma7pgY3kuI3pq5giLCAi5pu06Z2g5Zyo5a6e6Le15Lit5LiA6YGN6YGN5Zyw57uDIiwgIuiAgeW4iOWCheeahOe7j+mqjOmdnuW4uOWunei0tSJdLCAiYSI6IDIsICJ3IjogIumAiUPjgILliY3lj6XigJzkuI3ku4XmmK/igKbigKbmlZnigJ3pooTnpLrlkI7mlofopoHooaXigJzmm7TpnaDigKbigKbigJ3vvIxD5Lul4oCc5pu06Z2g5Zyo5a6e6Le15Lit57uD4oCd5om/5o6l77yM5bm25byV5Ye65ZCO5paH4oCc55yf5a6e6K6i5Y2V5Lit5omT56Oo4oCd77yM5om/5LiK5ZCv5LiL44CCROmHjeWkjeWJjeaEj+S4lOaXoOmAkui/m++8m0HjgIFC6K+d6aKY6L2s5ZCR5Lq65pWw5LiO5pS25YWl77yM5LiO5ZCO5paH6ISx6IqC44CCIn0sICJleDIiOiB7InMiOiAi5Z+O5biC5YWs5Zut5LiN5LuF5piv5LyR6Zey5Zy65omA77yM5Lmf5piv55Sf5oCB5Z+656GA6K6+5pa944CCX19fX++8jOWug+iDvea7nuiThOmbqOawtOOAgee8k+ino+eDreWym+aViOW6lO+8jOS4uum4n+exu+aPkOS+m+agluaBr+WcsOOAguWhq+WFpeaoque6v+acgOaBsOW9k+eahOaYr++8miIsICJvIjogWyLmuIXmmajluLjmnInluILmsJHlnKjmraTmmajnu4MiLCAi5LuO55Sf5oCB5Yqf6IO955yLIiwgIuWFrOWbreeahOmXqOelqOS7t+agvOW+iOS9jiIsICLorr7orqHluIjnmoTnkIblv7XljYHliIblhYjov5siXSwgImEiOiAxLCAidyI6ICLpgIlC44CC5YmN5Y+l5o+Q5Ye64oCc55Sf5oCB5Z+656GA6K6+5pa94oCd77yM5ZCO5paH5YiX5Li+5rue6JOE6Zuo5rC0562J55Sf5oCB5Yqf6IO977yMQuKAnOS7jueUn+aAgeWKn+iDveeci+KAneato+WlveaJv+S4iuWQr+S4i+OAgkHorrLmmajnu4PvvIzlm57liLDkvJHpl7Lor53popjvvIzkuI7lkI7mlofkuI3ooZTmjqXvvJtD44CBROS4juS4iuS4i+aWh+Wdh+aXoOWFs+OAgiJ9LCAidHJhcHMiOiBbIuWPqumhuuWNleWPpeS4jemhuuWFqOaute+8mumAiemhueacrOi6q+WGjeWlve+8jOS4juepuuWJjeepuuWQjuWSrOS4jeS4iuWwsea3mOaxsOOAgiIsICLlhbPogZTor43pooTliKTvvJrnqbrliY3mnInigJzkuI3ku4XigJ3vvIznqbrlj6XlpJrljYrluKbigJzmm7TjgIHov5jigJ3vvJvnqbrlkI7mnInigJzlm6DmraTigJ3vvIznqbrliY3pobvmnInljp/lm6DjgIIiLCAi5oyH5Luj5a+55L2N77ya56m65ZCO5Ye6546w4oCc6L+Z44CB5a6D44CB5YW24oCd77yM56m65Y+l5Lit5b+F6aG75Ye6546w5a6D5oyH5Luj55qE5a+56LGh44CCIl0sICJzdW0iOiAi6KGU5o6l6aKY5YWI5a6a56m655qE5Yqf6IO977yM5YaN5oqT5oyH5Luj5LiO5YWz6IGU57q/57Si77yM5Luj5YWl5YWo5q616YCa6K+76aqM6K+B44CCIiwgInF1aXoiOiBbeyJzIjogIumYheivu+aOqOW5v+S4jeiDveWPquWKnua0u+WKqOOAgeWHkeS6uuWktOOAgl9fX1/vvIzlj6rmnInorqnpmIXor7vono3lhaXml6XluLjjgIHmiJDkuLrkuaDmg6/vvIzkuabpppnnpL7kvJrmiY3kuI3mmK/kuIDlj6Xlj6Plj7fjgILloavlhaXmqKrnur/mnIDmgbDlvZPnmoTmmK/vvJoiLCAibyI6IFsi5YWz6ZSu5Zyo5LqO5Z+5",
    "5YW75oyB5LmF55qE6ZiF6K+75Lmg5oOvIiwgIuWbvuS5pummhueahOiXj+S5pui2iuadpei2iuWkmiIsICLlj4LkuI7ogIXnmoTng63mg4XljYHliIbpq5jmtqgiLCAi5rS75Yqo55qE5b2i5byP5Y+v5Lul5aSa56eN5aSa5qC3Il0sICJhIjogMCwgInciOiAi6YCJQeOAguWJjeWPpeWQpuWumuKAnOWPquWKnua0u+WKqOKAne+8jOWQjuWPpeW8uuiwg+iejeWFpeaXpeW4uOaIkOS5oOaDr++8jEHku6XigJzlhbPplK7lnKjkuo7ln7nlhbvkuaDmg6/igJ3mib/kuIrlkK/kuIvjgIJE5LuN5YGc55WZ5Zyo5rS75Yqo5b2i5byP77ybQuiusuiXj+S5puOAgUPorrLng63mg4XvvIzlnYfkuI7lkI7mlofigJzmiJDkuLrkuaDmg6/igJ3ohLHoioLjgIIifSwgeyJzIjogIui/meW6p+WPpOahpeWOhue7j+aVsOeZvuW5tOmjjumbqOS7jeW3jeeEtuWxueeri+OAgl9fX1/vvIzmoaXouqvph4fnlKjmpqvlja/nu5PmnoTvvIznn7PlnZfkuYvpl7TlkqzlkIjntKflr4bvvIzml6Lmib/ph43lj4jmipfpnIfjgILloavlhaXmqKrnur/mnIDmgbDlvZPnmoTmmK/vvJoiLCAibyI6IFsi5qGl6L6555qE6aOO5pmv5Y2B5YiG5LyY576OIiwgIui/meW+l+ebiuS6juWFtueyvuW3p+eahOW7uumAoOW3peiJuiIsICLmuLjlrqLku6znurfnurfmi43nhafnlZnlv7UiLCAi5Y+k5qGl55qE5L+u57yu6LS555So5b6I6auYIl0sICJhIjogMSwgInciOiAi6YCJQuOAguWJjeWPpeiusuWPpOahpeWxueeri+aVsOeZvuW5tO+8jOWQjuWPpeiusuamq+WNr+W3peiJuu+8jELigJzov5nlvpfnm4rkuo7lu7rpgKDlt6XoibrigJ3miornjrDosaHkuI7ljp/lm6DooZTmjqXotbfmnaXjgIJB44CBQ+i9rOWIsOmjjuaZr+S4jua4uOWuou+8jETorrLotLnnlKjvvIzlnYfkuI7lkI7mloflt6Xoibror7TmmI7ml6DlhbPjgIIifSwgeyJzIjogIuaVsOaNruWuieWFqOS4jeaYr+aKgOacr+mDqOmXqOS4gOWutueahOS6i+OAgl9fX1/vvIzmr4/kuKrlkZjlt6Xngrnlh7vkuI3mmI7pk77mjqXjgIHkvb/nlKjlvLHlj6Pku6TvvIzpg73lj6/og73miJDkuLrmlLvlh7vnmoTlhaXlj6PjgILloavlhaXmqKrnur/mnIDmgbDlvZPnmoTmmK/vvJoiLCAibyI6IFsi5YWs5Y+455qE5Lia5Yqh5Y+R5bGV5b6I5b+rIiwgIuaKgOacr+mDqOmXqOeahOiuvuWkh+WNgeWIhuWFiOi/myIsICLlroPlhbPns7vliLDmr4/kuIDkvY3lkZjlt6XnmoTml6XluLjooYzkuLoiLCAi572R57uc5pS75Ye755qE5omL5q615LiN5pat57+75pawIl0sICJhIjogMiwgInciOiAi6YCJQ+OAguWJjeWPpeWQpuWumuKAnOS4gOWutuS5i+S6i+KAne+8jOWQjuWPpeS4vuWRmOW3peihjOS4uuS4uuS+i++8jEPngrnmmI7lhbPns7vliLDmr4/kuKrlkZjlt6XvvIzmraPlpb3mkK3moaXjgIJC5LiO5YmN5Y+l5pa55ZCR55u45Y+N77ybROiusuaUu+WHu+aJi+auteOAgUHorrLkuJrliqHvvIzlnYfkuI3og73lvJXlh7rlkI7mlofnmoTlkZjlt6XooYzkuLrjgIIifV19LCB7ImlkIjogIkwyOSIsICJtb2QiOiAi6KiA6K+t55CG6KejIiwgInRpdGxlIjogIue7huiKguWIpOaWrSIsICJtaW5zIjogMjUsICJyZWFsIjogdHJ1ZSwgImludHJvIjogWyLnu4boioLliKTmlq3popjnu5nlh7rkuIDmrrXmnZDmlpnvvIzpl67kuIvliJfor7Tms5Xlk6rpobnnrKblkIjmiJbkuI3nrKblkIjmlofmhI/jgILlroPkuI3ogIPmjqjmlq3lj5HmjKXvvIzogIPnmoTmmK/nsr7lh4bmr5Tlr7nvvJrpgInpobnnmoTmr4/kuKror43pg73opoHog73lnKjljp/mlofmib7liLDkvp3mja7vvIzmlLnliqjkuIDkuKrpmZDlrpror43vvIznu5PorrrlsLHlj6/og73lj43ovazjgIIiLCAi5bi46KeB6K6+6ZSZ5omL5rOV5pyJ5YG35o2i5qaC5b+144CB5omp5aSn6IyD5Zu044CB5re35reG5pe26Ze05LiO5pWw6YeP44CB5oqK5oiW54S26K+05oiQ5b+F54S244CB5oqK5pyq5o+Q5Y+K6K+05oiQ5bey5Y+R55Sf44CC5YGa6aKY5pe26YCQ6aG55Zue5Y6f5paH5a6a5L2N77yM5q+U5a+55Li76K+t44CB6IyD5Zu044CB56iL5bqm44CB5pe25oCB5Zub6KaB57Sg44CCIl0sICJtZXRob2QiOiBbIuWFiOeci+mXruazle+8mumXruKAnOespuWQiOKAneWwseaJvuS4juWOn+aWh+S4gOiHtOeahO+8jOmXruKAnOS4jeespuWQiOKAneWwseaJvuS4juWOn+aWh+efm+ebvuaIluaXoOaNrueahO+8jOWIq+eci+WPjeOAgiIsICLpgJDpobnlrprkvY3vvJrmr4/kuKrpgInpobnlm57ljp/mlofmib7lr7nlupTlj6XvvIzlnIjlh7rkuLvor63jgIHmlbDlrZfjgIHpmZDlrpror43pgJDkuIDmr5Tlr7njgIIiLCAi55uv6ZmQ5a6a6K+N77ya4oCc5omA5pyJ44CB5YWo6YOo44CB5b+F54S244CB6aaW5qyh44CB5ZSv5LiA4oCd562J57ud5a+56K+N77yM5Y6f5paH6Iul5Y+q5piv4oCc6YOo5YiG44CB5Y+v6IO94oCd77yM5Y2z5Li66K6+6ZSZ44CCIiwgIuaXoOS4reeUn+acieWNs+mUme+8mumAiemhueWGheWuueWOn+aWh+acquaPkOWPiu+8jOWTquaAleW4uOivhuS4iuaIkOeri++8jOS5n+S4jeiDvemAieS9nOKAnOespuWQiOaWh+aEj+KAneOAgiJdLCAiZXgiOiB7InMiOiAi5p+Q5biC5LuK5bm05o6o5Ye65oOg5rCR5o6q5pa977yaNjXlsoHku6XkuIrogIHkurrlj6/lhY3otLnkuZjlnZDlhazkuqTvvJvlt6XkvZzml6Xml6nmmZrpq5jls7Dml7bmrrXvvIzlnLDpk4Hnpajku7flhavmipjvvJvluILlm77kuabppoblkajkuIDpl63ppobvvIzlhbbkvZnml7bpl7TlhY3otLnlvIDmlL7jgILkuIvliJfor7Tms5XnrKblkIjmlofmhI/nmoTmmK/vvJoiLCAibyI6IFsi5biC5Zu+5Lmm6aaG5ZGo5LqM5YWN6LS55byA5pS+IiwgIjY15bKB5Lul5LiK6ICB5Lq65Y+v5YWN6LS55LmY5Z2Q5Zyw6ZOBIiwgIuaJgOacieiAgeS6uumDveiDveWFjei0ueS5mOWdkOWFrOS6pCIsICLlnLDpk4HlhajlpKnnpajku7flhavmipgiXSwgImEiOiAwLCAidyI6ICLpgIlB44CC5Zu+5Lmm6aaG5ZGo5LiA6Zet6aaG44CB5YW25L2Z5pe26Ze05YWN6LS55byA5pS+77yM5ZGo5LqM5Zyo5YW25L2Z5pe26Ze05YaF77yMQeespuWQiOOAgkPmianlpKfojIPlm7TvvIzljp/mlofmmK82NeWygeS7peS4iuiAgeS6uu+8m0TmianlpKfml7bmrrXvvIzlhavmipjku4XpmZDlt6XkvZzml6Xml6nmmZrpq5jls7DvvJtC5YG35o2i5Lqk6YCa5bel5YW377yM5YWN6LS555qE5piv5YWs5Lqk6ICM6Z2e5Zyw6ZOB44CCIn0sICJleDIiOiB7InMiOiAi56CU56m26KGo5piO77yM6YCC6YeP6aWu55So5ZKW5ZWh5Y+v6IO95pyJ5Yqp5LqO5o+Q6auY6K2m6KeJ5oCn77yM5L2G6L+H6YeP5pGE5YWl5Lya5byV6LW35b+D5oK45LiO5aSx55yg44CC5a2V5aaH5Y+K5b+D5b6L5aSx5bi45oKj6ICF5bqU6LCo5oWO6aWu55So44CC5LiL5YiX6K+05rOV5LiN56ym5ZCI5paH5oSP55qE5piv77yaIiwgIm8iOiBbIuWtleWmh+W6lOiwqOaFjumlrueUqOWSluWVoSIsICLlkpbllaHlv4XnhLbog73mj5Dpq5jorabop4nmgKciLCAi6YCC6YeP5ZKW5ZWh5Y+v6IO95o+Q6auY6K2m6KeJ5oCnIiwgIui/h+mHj+WSluWVoeWPr+iDveWvvOiHtOWkseecoCJdLCAiYSI6IDEsICJ3IjogIumAiULjgILljp/mlofor7TigJzlj6/og73mnInliqnkuo7igJ3vvIxC6K+04oCc5b+F54S26IO94oCd77yM5oqK5oiW54S25pS55oiQ5b+F54S277yM5LiN56ym5ZCI5paH5oSP44CCQ+OAgUTjgIFB5Z2H6IO95Zyo5Y6f5paH55u05o6l5a6a5L2N77yaQ+WvueW6lOKAnOWPr+iDveacieWKqeS6juaPkOmrmOitpuinieaAp+KAne+8jETlr7nlupTigJzov4fph4/lvJXotbflpLHnnKDigJ3vvIxB5a+55bqU4oCc5a2V5aaH5bqU6LCo5oWO6aWu55So4oCd44CCIn0sICJ0cmFwcyI6IFsi6IyD5Zu05YG35o2i77ya5Y6f5paH4oCc6YOo5YiG5Zyw5Yy64oCd77yM6YCJ6aG54oCc5YWo5Zu95ZCE5Zyw4oCd77yM6IyD5Zu05LiA5omp5aSn5bCx6ZSZ44CCIiwgIuaXtuaAgea3t+a3hu+8muWOn+aWh+KAnOiuoeWIkuaOqOWHuuKAne+8jOmAiemhueKAnOW3sue7j+WunuaWveKAne+8jOacqueEtuS4juW3sueEtuS4jeiDvea3t+OAgiIsICLlm6DmnpzlgJLnva7vvJrljp/mlodB5a+86Ie0Qu+8jOmAiemhueivtELlr7zoh7RB77yM6aG65bqP5Y+N5LqG5Y2z6ZSZ44CCIl0sICJzdW0iOiAi57uG6IqC6aKY6YCQ6aG55Zue5Y6f5paH5a6a5L2N77yM5q+U5a+55Li76K+t44CB6IyD5Zu044CB56iL5bqm44CB5pe25oCB77yM5peg5o2u5Y2z6ZSZ44CCIiwgInF1aXoiOiBbeyJzIjogIuaWsOS/ruiuoueahOadoeS+i+inhOWumu+8mueUteWKqOiHquihjOi9puS4iui3r+mhu+S9qeaItOWktOeblO+8m+i9veS6uuS7hemZkOaQrei9veS4gOWQjTEy5ZGo5bKB5Lul5LiL5YS/56ul77yb5pyA6auY5pe26YCf5LiN5b6X6LaF6L+HMjXlhazph4zjgILkuIvliJfor7Tms5XnrKblkIjmlofmhI/nmoTmmK/vvJoiLCAibyI6IFsi55S15Yqo6Ieq6KGM6L2m5pe26YCf5Y+v6L6+MzDlhazph4wiLCAi5pCt6L295YS/56ul55qE5bm06b6E5LiN5Y+X6ZmQ5Yi2IiwgIueUteWKqOiHquihjOi9puWPr+S7peaQrei9veS4gOWQjeaIkOS6uiIsICLpqpHooYznlLXliqjoh6rooYzovabpobvkvanmiLTlpLTnm5QiXSwgImEiOiAzLCAidyI6ICLpgIlE77yM5LiO5p2h5L6L56ys5LiA5p2h5a6M5YWo5LiA6Ie044CCQ+mUmeivr++8jOi9veS6uuS7hemZkDEy5ZGo5bKB5Lul5LiL5YS/56ul77yM5LiN6IO95pCt6L295oiQ5Lq677ybQemUmeivr++8jOacgOmrmOaXtumAnzI15YWs6YeM77yMMzDlhazph4zotoXmoIfvvJtC6ZSZ6K+v77yM5pCt6L295YS/56ul5pyJMTLlkajlsoHku6XkuIvnmoTlubTpvoTpmZDliLbjgIIifSwgeyJzIjogIuivpea5v+WcsOWFrOWbreWNoOWcsOe6pjMwMOWFrOmht++8jOWFtuS4reawtOWfn+mdouenr+WNoOWbm+aIkOOAguWbreWGheiusOW9leWIsOm4n+exuzEyMOS9meenje+8jOWMheaLrOWbveWutuS4gOe6p+S/neaKpOWKqOeJqeS4nOaWueeZvem5s+OAguS4i+WIl+ivtOazleS4jeespuWQiOaWh+aEj+eahOaYr++8miIsICJvIjogWyLlm63lhoXpuJ/nsbvmgbDlpb0xMjDnp40iLCAi5Lic5pa555m96bmz5piv5Zu95a625LiA57qn5L+d5oqk5Yqo54mpIiwgIuWFrOWbreawtOWfn+mdouenr+e6pjEyMOWFrOmhtyIsICLlm63lhoXmnInkuJzmlrnnmb3pubPmoJbmga/orrDlvZUiXSwgImEiOiAwLCAidyI6ICLpgIlB44CC5Y6f5paH5piv4oCcMTIw5L2Z56eN4oCd77yM5Y2z6LaF6L+HMTIw56eN77yMQeivtOKAnOaBsOWlvTEyMOenjeKAneS4juWOn+aWh+S4jeespuOAgkPnlLEzMDDlhazpobfnmoTlm5vmiJDorqHnrpfnuqYxMjDlhazpobfvvIzmraPnoa7vvJtE44CBQuWdh+WPr+ebtOaOpeWumuS9jeWOn+aWh+OAgiJ9LCB7InMiOiAi5LiT5a625o+Q6YaS77yM6YCJ6LSt5YeA5rC05Zmo6KaB55yL5ruk6Iqv5p2Q6LSo5LiO5pu05o2i5oiQ5pys77yM5bm26Z2e5Lu35qC86LaK6LS15pWI5p6c6LaK5aW977yb5a6J6KOF5ZCO6L+Y6ZyA5a6a5pyf5pu05o2i5ruk6Iqv77yM5ZCm5YiZ5Y+v6IO96YCg5oiQ5LqM5qyh5rGh5p+T44CC5LiL5YiX6K+05rOV56ym5ZCI5paH5oSP55qE5piv77yaIiwgIm8iOiBbIuWHgOawtOWZqOS4jeS8mumAoOaIkOS6jOasoeaxoeafkyIsICLlh4DmsLTlmajku7fmoLzotorotLXmlYjmnpzotorlpb0iLCAi5ruk6Iqv5peg6ZyA5pu05o2iIiwgIumAiei0reWHgOawtOWZqOW6lOiAg+iZkeabtOaNouaIkOacrCJdLCAiYSI6IDMsICJ3IjogIumAiUTvvIzljp/mlofmmI7noa7or7TpgInotK3opoHnnIvmu6Toiq/mnZDotKjkuI7mm7TmjaLmiJDmnKzjgIJC5LiO5Y6f5paH4oCc5bm26Z2e5Lu35qC86LaK6LS15pWI5p6c6LaK5aW94oCd55u45Y+N77ybQ+S4juKAnOWumuacn+abtOaNoua7pOiKr+KAneebuOWPje+8m0HkuI7igJzlj6/og73pgKDmiJDkuozmrKHmsaHmn5PigJ3nm7jlj43jgIIifV19LCB7ImlkIjogIkwzMCIsICJtb2QiOiAi6KiA6K+t55CG6KejIiwgInRpdGxlIjogIuagh+mimOS4juivjeWPpeeQhuinoyIsICJtaW5zIjogMjUsICJyZWFsIjogdHJ1ZSwgImludHJvIjogWyLmoIfpopjpopjmmK/kuLvml6jp",
    "opjnmoTlj5jkvZPvvJrlpb3moIfpopjopoHlh4bnoa7mpoLmi6zlhajmlofvvIzlj4jopoHmnInlkLjlvJXlipvvvIzkvYbogIPor5XkuK3lh4bnoa7kvJjlhYjjgILojIPlm7Tov4flpKfov4flsI/jgIHlj6rmipPnu4boioLjgIHkuI7kvZzogIXmgIHluqbnm7jlj43nmoTmoIfpopjpg73opoHmjpLpmaTjgIIiLCAi6K+N5Y+l55CG6Kej6aKY6Zeu5paH5Lit5p+Q5Liq6K+N5oiW5Y+l5a2Q5piv5LuA5LmI5oSP5oCd44CC562U5qGI5LiN5Zyo6K+N5YW46YeM77yM6ICM5Zyo5LiK5LiL5paH5Lit77ya5oqK6K+N6K+t5pS+5Zue5Y6f5Y+l77yM55So5YmN5ZCO5paH55qE6Kej6YeK44CB5oyH5Luj5ZKM6YC76L6R5YWz57O75p2l6ZSB5a6a5a6D5Zyo5paH5Lit55qE54m55a6a5ZCr5LmJ44CCIl0sICJtZXRob2QiOiBbIuagh+mimOWFiOWumuS4u+aXqO+8muWFiOeUqOS4gOWPpeivneamguaLrOWFqOaWh++8jOWGjeeci+WTquS4quagh+mimOS4juamguaLrOacgOi0tOWQiOOAgiIsICLmoIfpopjlv4zlgY/lv4zms5vvvJrlj6rorrLkuIDkuKrkvovlrZDnmoTlpKrlgY/vvIznqbrms5vliLDmlL7lk6rnr4fmlofnq6Dpg73ooYznmoTlpKrms5vvvIzpg73mjpLpmaTjgIIiLCAi6K+N5LmJ5Zue5LiK5LiL5paH77ya5om+6K+N6K+t5YmN5ZCO55qE6Kej6YeK5Y+l44CB5oyH5Luj5a+56LGh5ZKM5pCt6YWN5YWz57O777yM5Luj5YWl6YCJ6aG56YCa6K+744CCIiwgIuWPpeWtkOeQhuino+aKk+mAu+i+ke+8mueQhuino+aVtOWPpeWcqOauteiQveS4reeahOS9nOeUqO+8jOaYr+ingueCueOAgei9rOaKmOi/mOaYr+aAu+e7k++8jOWGjemAieihqOi/sOOAgiJdLCAiZXgiOiB7InMiOiAi5LuO5omr56CB54K56aSQ5Yiw5Yi36IS45pSv5LuY77yM5LuO5Zyo57q/5oyC5Y+35Yiw6L+c56iL5Yqe5YWs77yM5pWw5a2X5oqA5pyv5q2j6YeN5aGR5pel5bi455Sf5rS755qE5pa55pa56Z2i6Z2i77yb5LiO5q2k5ZCM5pe277yM6ICB5bm05Lq66Z2i5Li055qE4oCc5pWw5a2X6bi/5rKf4oCd5Lmf5o+Q6YaS5oiR5Lus77yM5oqA5pyv6L+b5q2l5LiN6IO96JC95LiL5Lu75L2V5LiA5Liq576k5L2T44CC5Li66L+Z5q616K+d5ouf5qCH6aKY77yM5pyA5oGw5b2T55qE5piv77yaIiwgIm8iOiBbIuiAgeW5tOS6uueahOeDpuaBvCIsICLov5znqIvlip7lhazmiJDotovlir8iLCAi5omr56CB54K56aSQ55qE5L6/5YipIiwgIuaVsOWtl+eUn+a0u+S4juWMheWuueaAp+WPkeWxlSJdLCAiYSI6IDMsICJ3IjogIumAiUTjgILmlofmrrXml6LorrLmlbDlrZfmioDmnK/ph43loZHnlJ/mtLvvvIzlj4jorrLkuI3og73okL3kuIvogIHlubTkurrvvIxE5ZCM5pe26KaG55uW5Lik5Liq5bGC6Z2i44CCQ+OAgULlj6rmipPliJfkuL7nmoTnu4boioLvvJtB5Y+q6K6y6ICB5bm05Lq65LiA6Z2i5LiU5pyq54K55Ye65pWw5a2X5Li76aKY77yM6IyD5Zu05YGP56qE44CCIn0sICJleDIiOiB7InMiOiAi5LuW6K+06Ieq5bex5a+56L+Z5Lu95bel5L2c4oCc55SY5LmL5aaC6aW04oCd44CC5q+P5aSp5aSp5LiN5Lqu5bCx5Yiw5bKX77yM6IqC5YGH5pel5Li75Yqo5YC854+t77yM5YaN6Ium5YaN57Sv5Lmf5LmQ5ZG15ZG155qE44CC5paH5Lit4oCc55SY5LmL5aaC6aW04oCd55qE5oSP5oCd5piv77yaIiwgIm8iOiBbIuaKiuiLpuW3ruS6i+aOqOe7meWIq+S6uiIsICLlr7nlt6XkvZzmhJ/liLDljozlgKYiLCAi6KeJ5b6X5bel5L2c5YOP57OW5LiA5qC355Sc77yM5LmQ5Zyo5YW25LitIiwgIuW3peS9nOW+hemBh+mdnuW4uOS8mOWOmiJdLCAiYSI6IDIsICJ3IjogIumAiUPjgILnlLHlkI7mlofigJzlho3oi6blho3ntK/kuZ/kuZDlkbXlkbXigJ3lj6/nn6XvvIzku5bmiorovpvoi6blvZPkvZznlJznvo7jgIHkuZDlnKjlhbbkuK3vvIxD5YeG56Gu44CCROiusuW+hemBh++8jOaWh+S4reacquaPkO+8m0HjgIFC5LiO4oCc5Li75Yqo5YC854+t44CB5LmQ5ZG15ZG14oCd5a6M5YWo55u45Y+N44CCIn0sICJ0cmFwcyI6IFsi5qCH6aKY5Y+q5oqT5L6L5a2Q77ya5L6L5a2Q5YaN6YaS55uu5Lmf5LiN6IO95b2T5qCH6aKY77yM6KaB55yL5YWo5paH6K666L+w5a+56LGh44CCIiwgIuivjeS5ieeUqOivjeWFuOS5ieehrOWll++8muaWh+S4reivjeS5ieW4uOaYr+W8leeUs+S5ie+8jOW/hemhu+e7k+WQiOS4iuS4i+aWh+OAgiIsICLmjIfku6Por43mib7plJnlr7nosaHvvJrigJzov5njgIHlhbbigJ3mjIfku6PosIHvvIzlhrPlrprmlbTlj6XnkIbop6PnmoTmlrnlkJHjgIIiXSwgInN1bSI6ICLmoIfpopjotLTkuLvml6jjgIHkuI3lgY/kuI3ms5vvvJvor43lj6XnkIbop6Plm57kuIrkuIvmlofvvIznlKjor63looPplIHlrprlkKvkuYnjgIIiLCAicXVpeiI6IFt7InMiOiAi5LiA57KS56eN5a2Q5Z+L6L+b5Zyf6YeM77yM55yL5Ly85rKJ5a+C77yM5a6e5YiZ5Zyo56ev6JOE5Yqb6YeP77yb5b6F5pil6aOO5LiA5Yiw77yM5L6/56C05Zyf6ICM5Ye644CC5Lq655qE5oiQ6ZW/5Lmf5piv5aaC5q2k77yM5L2O6LC35pyf55qE56ev57Sv77yM5b6A5b6A5Yaz5a6a5LqG5pel5ZCO6IO96LWw5aSa6L+c44CC5Li66L+Z5q616K+d5ouf5qCH6aKY77yM5pyA5oGw5b2T55qE5piv77yaIiwgIm8iOiBbIuaYpemjjueahOS9nOeUqCIsICLkvY7osLfmnJ/nmoTng6bmgbwiLCAi56eN5a2Q55qE55Sf6ZW/6L+H56iLIiwgIuayieWvguS4reenr+iThOWKm+mHjyJdLCAiYSI6IDMsICJ3IjogIumAiUTjgILmlofmrrXlgJ/np43lrZDorrLkurrlnKjkvY7osLfkuK3np6/ntK/vvIxE5qaC5ous5LqG5q+U5Za75LiO5pys5L2T5YWx5ZCM55qE5Li76aKY44CCQ+WPquiusuenjeWtkOihqOmdou+8m0Hlj6rmipPnu4boioLvvJtC5Y+q6K6y5L2O6LC35LiA6Z2i5LiU5YGP5raI5p6B77yM5LiO5paH5q6156ev5p6B6JC954K55LiN56ym44CCIn0sIHsicyI6ICLpnaLlr7notKjnlpHvvIzku5bmsqHmnInmgKXkuo7ovqnop6PvvIzogIzmmK/mi7/lh7rnv5Tlrp7nmoTmlbDmja7lkozorrDlvZXvvIzorqnkuovlrp7oh6rlt7Hor7Tor53jgILmlofkuK3igJzorqnkuovlrp7oh6rlt7Hor7Tor53igJ3nmoTmhI/mgJ3mmK/vvJoiLCAibyI6IFsi55So6K+B5o2u5p2l6K+B5piO5riF55m944CB5Zue5bqU6LSo55aRIiwgIuS/neaMgeayiem7mOS4jeS9nOWbnuW6lCIsICLorqnliKvkurrmm7/oh6rlt7Hovqnop6MiLCAi6K+36K+B5Lq65Ye66Z2i5L2c6K+BIl0sICJhIjogMCwgInciOiAi6YCJQeOAgueUseWJjeaWh+KAnOaLv+WHuue/lOWunueahOaVsOaNruWSjOiusOW9leKAneWPr+efpe+8jOaYr+eUqOivgeaNruWbnuW6lOi0qOeWke+8jEHlh4bnoa7jgIJE44CBQuOAgUPlnYfkuI7igJzmi7/lh7rmlbDmja7orrDlvZXigJ3nmoTooYzkuLrkuI3nrKbvvIxC55qE5rKJ6buY5pu05LiO5Li75Yqo5Li+6K+B55u45Y+N44CCIn0sIHsicyI6ICLov5nmnaHogIHooZfmlLnpgKDlkI7vvIzml6Lkv53nlZnkuobpnZLnoJbpu5vnk6bnmoTljp/osozvvIzlj4jlvJXlhaXkuobkuablupfjgIHlkpbllaHppobnrYnmlrDkuJrmgIHvvIzogIHlsYXmsJHkuI7lubTovbvkurrpg73og73lnKjov5nph4zmib7liLDlvZLlsZ7mhJ/jgILmlofkuK3igJzlvZLlsZ7mhJ/igJ3mjIfnmoTmmK/vvJoiLCAibyI6IFsi5a+56ICB6KGX55qE6K6k5ZCM5LiO5Lqy5YiH5oSfIiwgIui0reeJqeeahOa7oei2s+aEnyIsICLlr7nmlrDkuJrmgIHnmoTlpb3lpYflv4MiLCAi5oul5pyJ5oi/5Lqn55qE5oSf6KeJIl0sICJhIjogMCwgInciOiAi6YCJQeOAguiAgeWxheawkeS4juW5tOi9u+S6uumDveiDveWcqOiAgeihl+aJvuWIsOeahO+8jOaYr+iupOWQjOS4juS6suWIh++8jEHnrKblkIjor63looPjgIJE5oqK5b2S5bGe5oSf56qE5YyW5Li65oi/5Lqn77ybQuOAgUPlj6rmtonlj4rmtojotLnkuI7lpb3lpYfvvIzmnKrop6blj4rmg4XmhJ/orqTlkIzjgIIifV19LCB7ImlkIjogIkwzMSIsICJtb2QiOiAi5Yik5pat5o6o55CGIiwgInRpdGxlIjogIuWbvuW9ouaVsOmHj+inhOW+iyIsICJtaW5zIjogMjUsICJyZWFsIjogdHJ1ZSwgImludHJvIjogWyLlm77lvaLmlbDph4/op4TlvovogIPnmoTmmK/mlbDmlbDvvJrlsIHpl63ljLrln5/mlbDjgIHnrJTnlLvmlbDjgIHkuqTngrnmlbDjgIHnm7Tnur/kuI7mm7Lnur/mnaHmlbDjgIHlhYPntKDkuKrmlbDnrYnjgILpopjlubLlm77lvaLnnIvkvLzmnYLkubHvvIzog4zlkI7lvoDlvoDol4/nnYDkuIDmnaHmlbDph4/pgJLlop7jgIHpgJLlh4/miJbnrYnlt67nmoTmlbDliJfjgIIiLCAi5YGa6aKY5YWI5b+r6YCf5omr5LiA6YGN5Zu+5b2i54m55b6B77ya5pyJ5piO5pi+5bCB6Zet6Z2i5bCx5pWw6Z2i77yM5pyJ57q/5p2h5Lqk5Y+J5bCx5pWw5Lqk54K577yM5LiA56yU6IO955S75a6M55qE6ICD6JmR56yU55S744CC5pWw5Ye65YmN5Yeg5Liq55qE5pWw5YC877yM5om+6KeE5b6L77yM5YaN6aqM6K+B5ZCO6Z2i55qE5piv5ZCm5ZC75ZCI44CCIl0sICJtZXRob2QiOiBbIuWFiOaVsOWwgemXreWMuuWfn++8muWchuOAgeS4ieinkuW9ouOAgeaWueahhuWbtOaIkOeahOWwgemXremdouS4quaVsOacgOW4uOiAg++8jOmAkuWinumAkuWHj+S4gOecvOWPr+ingeOAgiIsICLlho3mlbDnrJTnlLvvvJrlpYfngrnmlbDkuLow5oiWMueahOWbvuW9ouWPr+S4gOeslOeUu+aIkO+8jOWlh+eCuei2iuWkmueslOeUu+i2iuWkmu+8jOeslOeUu+aVsOetieS6juWlh+eCueaVsOmZpOS7pTLjgIIiLCAi5pWw5Lqk54K55LiO57q/5p2h77ya55u057q/5LiO55u057q/55qE5Lqk54K544CB5puy57q/5p2h5pWw44CB55u057q/5p2h5pWw77yM5YiG5Yir57uf6K6h5LiN6KaB5re344CCIiwgIuaVsOWFg+e0oOS4quaVsO+8muWwj+WbvuW9ouOAgem7keeCueOAgeebuOWQjOWFg+e0oOeahOaVsOmHj+W4uOaIkOetieW3ruaIluWRqOacn+inhOW+i+OAgiJdLCAiZXgiOiB7InMiOiAi5LiA57uE5Zu+5b2i55qE5bCB6Zet5Yy65Z+f5pWw5L6d5qyh5Li677ya56ys5LiA5Liq5piv5ZyG77yIMeS4qu+8ie+8jOesrOS6jOS4quaYr+WchuWGheS4gOadoeebtOW+hO+8iDLkuKrvvInvvIznrKzkuInkuKrmmK/lnIblhoXkuKTmnaHnm7jkuqTnm7TlvoTvvIg05Liq77yJ77yM56ys5Zub5Liq5piv5ZyG5YaF5LiJ5p2h55u05b6E5Lik5Lik55u45Lqk5LqO5ZyG5b+D77yINuS4qu+8ieOAguaMieatpOinhOW+i++8jOesrOS6lOS4quWbvuW9ou+8iOWchuWGheWbm+adoeebtOW+hOS6pOS6juWchuW/g++8ieeahOWwgemXreWMuuWfn+aVsOaYr++8miIsICJvIjogWyI45LiqIiwgIjnkuKoiLCAiMTDkuKoiLCAiN+S4qiJdLCAiYSI6IDAsICJ3IjogIumAiUHjgILlnIblhoXmr4/lop7liqDkuIDmnaHov4flnIblv4PnmoTnm7TlvoTvvIzlsLHlpJrliIblh7oy5Liq5Yy65Z+f77yaMeOAgTLjgIE044CBNuS+neasoemAkuWinu+8jOesrOS6lOS4quWbm+adoeebtOW+hOaKiuWchuWIhuaIkDjkuKrmiYflvaLljLrln5/jgIJE5bCR566XMeS4qu+8jELjgIFD5aSa566X77yM5Z2H5LiO5omH5b2i5YiG5Ymy55qE5a6e6ZmF5pWw55uu5LiN56ym44CCIn0sICJleDIiOiB7InMiOiAi5LiL5YiX5Zu+5b2i5Lit77yM5Y+v5Lul5LiA56yU55S75oiQ55qE5piv77yaIiwgIm8iOiBbIuKAnOeUsOKAneWtl+W9ou+8iOWkluahhuWKoOWNgeWtl++8iSIsICLigJzml6XigJ3lrZflvaLvvIjlpJbmoYbliqDkuIDmnaHmqKrnur/vvIkiLCAi5Lik5Liq5YiG56a755qE5ZyGIiwgIuKAnOWTgeKAneWtl+W9ou+8iOS4ieS4quWIhuemu+eahOaWueahhu+8iSJdLCAiYSI6IDEsICJ3IjogIumAiULjgILigJzml6XigJ3lrZflvaLlj6rmnIky5Liq5aWH54K577yI5bem5Y+z5Lik6L655qiq57q/6L+e5o6l5aSE77yJ77yM5Y+v5LiA56yU55S75oiQ44CCQeKAnOeUsOKAneWtl+W9ouaciTTkuKrlpYfngrnvvIzpnIDkuKTnrJTnlLvvvJtD44CBROWbvuW9ouS4jei/numAmu+8jOavj+S4quWIhuemu+mDqOWIhuiHs+WwkeS4gOeslO+8jOS4jeWPr+iDveS4gOeslOeUu+OAgiJ9LCAidHJhcHMiOiBbIuWwgemXreWMuuWfn+aVsOa8j+aVsO+8muWbvuW9",
    "ouWll+WbvuW9ouaXtu+8jOWGheWkluWMuuWfn+imgeWIhuWIq+aVsOa4he+8jOWIq+WPquaVsOacgOWkluWxguOAgiIsICLlpYfngrnliKTmlq3vvJrpobbngrnov57mjqXnmoTnur/mnaHmlbDkuLrlpYfmlbDmiY3mmK/lpYfngrnvvIzmlbDplJnlpYfngrnnrJTnlLvlsLHlhajplJnjgIIiLCAi5YWI5pWw5ZCO6aqM77ya6KeE5b6L6KaB55So5YWo6YOo5Zu+5b2i6aqM6K+B77yM5Y+q5a+55LiK5YmN5Lik5Liq5bCx6YCJ5a655piT57+76L2m44CCIl0sICJzdW0iOiAi5pWw6YeP6aKY5YWI5pWw6Z2i44CB56yU55S744CB5Lqk54K544CB5YWD57Sg77yM5oiQ5pWw5YiX5ZCO6YCQ5Liq6aqM6K+B44CCIiwgInF1aXoiOiBbeyJzIjogIuS4gOe7hOWbvuW9ouS4re+8jOS4ieinkuW9ouS4quaVsOS+neasoeS4ujHjgIEz44CBNeOAgTfjgILmjInmraTop4TlvovvvIzkuIvkuIDkuKrlm77lvaLkuK3kuInop5LlvaLkuKrmlbDmmK/vvJoiLCAibyI6IFsiOSIsICIxMCIsICIxMSIsICI4Il0sICJhIjogMCwgInciOiAi6YCJQeOAguaVsOWIlzHjgIEz44CBNeOAgTfmmK/lhazlt67kuLoy55qE562J5beu5pWw5YiX77yM5LiL5LiA6aG55Li6OeOAgkTjgIFC44CBQ+Wdh+S4jeespuWQiOetieW3rumAkuWinuinhOW+i+OAgiJ9LCB7InMiOiAi5LiL5YiX5Zu+5b2i5Lit77yM5bCB6Zet5Yy65Z+f5pWw5Li6M+eahOaYr++8miIsICJvIjogWyLkuIDmnaHnm7Tnur/mrrUiLCAi5LiA5Liq5ZyGIiwgIuS4pOS4quebuOS6pOeahOWchu+8iOmHjeWPoOmDqOWIhuW9ouaIkOS4gOS4quWMuuWfn++8iSIsICLkuIDkuKrkuInop5LlvaLlhoXliIfkuIDkuKrlnIbvvIjlnIbkuI7kuInovrnnm7jliIfvvIkiXSwgImEiOiAyLCAidyI6ICLpgIlD44CC5Lik5Liq55u45Lqk5ZyG5b2i5oiQM+S4quWwgemXreWMuuWfn++8muW3puWchueLrOaciemDqOWIhuOAgeWPs+WchueLrOaciemDqOWIhuOAgemHjeWPoOmDqOWIhuOAgkLlj6rmnIkx5Liq77ybROS4ieinkuW9ouWGheWchuS4jui+ueebuOWIh++8jOWIhumalOWHuuWchuWGhTHkuKrliqDkuInkuKrop5Lpg6jljLrln5/lhbE05Liq77ybQee6v+auteaXoOWwgemXreWMuuWfn+OAgiJ9LCB7InMiOiAi5LiA57uE5Zu+5b2i55qE5Lqk54K55pWw5L6d5qyh5Li6MOOAgTHjgIEz44CBNu+8iOavj+WinuWKoOS4gOadoeebtOe6v++8jOS4juW3suacieebtOe6v+ebuOS6pOS6p+eUn+aWsOS6pOeCue+8ieOAguaMieatpOinhOW+i++8jOesrOS6lOS4quWbvuW9oueahOS6pOeCueaVsOaYr++8miIsICJvIjogWyI4IiwgIjkiLCAiMTAiLCAiMTIiXSwgImEiOiAyLCAidyI6ICLpgIlD44CC55u46YK75beu5L6d5qyh5Li6MeOAgTLjgIEz77yM5LiL5LiA5beu5Li6NO+8jDbliqA0562J5LqOMTDjgIJB44CBQuWinumHj+S4jei2s++8jETlop7ph4/ov4flpKfvvIzlnYfkuI3nrKblkIjlt67lgLzpgJLlop7op4TlvovjgIIifV19LCB7ImlkIjogIkwzMiIsICJtb2QiOiAi5Yik5pat5o6o55CGIiwgInRpdGxlIjogIuWbvuW9ouS9jee9ruinhOW+iyIsICJtaW5zIjogMjUsICJyZWFsIjogdHJ1ZSwgImludHJvIjogWyLlm77lvaLkvY3nva7op4TlvovogIPlhYPntKDlpoLkvZXliqjvvJrml4vovazjgIHnv7vovazjgIHlubPnp7vjgILlm77lvaLmnKzouqvnmoTlvaLnirbkuI3lj5jvvIzlj5jnmoTmmK/mnJ3lkJHlkozkvY3nva7jgILmipPkvY/kuIDkuKrmoIflv5fmgKflhYPntKDvvIzov73ouKrlroPmr4/kuIDmraXovazkuoblpJrlsJHluqbjgIHnp7vkuoblh6DmoLzvvIzop4TlvovlsLHmmL7lvaLkuobjgIIiLCAi5peL6L2s5YiG6aG65pe26ZKI5LiO6YCG5pe26ZKI44CB6KeS5bqm5pyJNDXluqbjgIE5MOW6puOAgTE4MOW6pu+8m+e/u+i9rOWIhuW3puWPs+mVnOWDj+S4juS4iuS4i+mVnOWDj++8m+W5s+enu+eci+aWueWQkeS4juatpemVv+OAguWkmuS4quWFg+e0oOWQjOaXtuWKqOaXtu+8jOWIhuWIq+i/vei4qu+8jOS4jeimgea3t+WcqOS4gOi1t+OAgiJdLCAibWV0aG9kIjogWyLlrprmoIflv5flhYPntKDvvJrpgInmnIDkuI3lr7nnp7DjgIHmnIDphpLnm67nmoTpg6jliIbkvZzlj4LnhafvvIzov73ouKrlroPnmoTmnJ3lkJHkuI7kvY3nva7jgIIiLCAi6YeP5peL6L2s6KeS5bqm77ya5q+U6L6D55u46YK75Zu+5b2i5qCH5b+X5YWD57Sg55qE5pyd5ZCR5beu77yM5Yik5pat5pa55ZCR5LiO6KeS5bqm5piv5ZCm5oGS5a6a5oiW6YCS5aKe44CCIiwgIuWIhua4hee/u+i9rOS4juaXi+i9rO+8mumVnOWDj+e/u+i9rOS8muaUueWPmOW3puWPs+aJi+aAp++8jOaXi+i9rOS4jeS8mu+8jOi/meaYr+acgOaYk+a3t+eahOS4gOeCueOAgiIsICLlubPnp7vmlbDmoLzlrZDvvJrmsr/ovajpgZPmlbDnp7vliqjmraXmlbDvvIzms6jmhI/liLDlpLTmmK/lkKbmipjov5TjgIHmmK/lkKblvqrnjq/jgIIiXSwgImV4IjogeyJzIjogIuS4gOS4queureWktOWbvuW9ouS+neasoeWPmOWMlu+8muesrOS4gOS4queureWktOaMh+WQkeato+S4iuaWue+8jOesrOS6jOS4quaMh+WQkeWPs+S4iuaWue+8iOmhuuaXtumSiOi9rDQ15bqm77yJ77yM56ys5LiJ5Liq5oyH5ZCR5q2j5Y+z5pa544CC5oyJ5q2k6KeE5b6L77yM56ys5Zub5Liq566t5aS05oyH5ZCR77yaIiwgIm8iOiBbIuWPs+S4i+aWuSIsICLlt6bkuIrmlrkiLCAi5q2j5bem5pa5IiwgIuato+S4i+aWuSJdLCAiYSI6IDAsICJ3IjogIumAiUHjgILnrq3lpLTmr4/mrKHpobrml7bpkojml4vovaw0NeW6pu+8muS4iuOAgeWPs+S4iuOAgeWPs++8jOesrOWbm+S4quW6lOS4uuWPs+S4i+OAgkTmmK/ovazkuoY5MOW6pueahOe7k+aenO+8jELjgIFD5pa55ZCR5LiO6aG65pe26ZKI5peL6L2s5LiN56ym44CCIn0sICJleDIiOiB7InMiOiAi5LiA5Liq5q2j5pa55b2i6L655qGG5YaF5pyJ5LiA6buR54K577yM6buR54K55L6d5qyh5L2N5LqO5bem5LiK6KeS44CB5Y+z5LiK6KeS44CB5Y+z5LiL6KeS44CC5oyJ5q2k6KeE5b6L77yM6buR54K55LiL5LiA5Liq5L2N572u5piv77yaIiwgIm8iOiBbIuW3puS4i+inkiIsICLkuK3lv4MiLCAi5Y+z5LiK6KeSIiwgIuW3puS4iuinkiJdLCAiYSI6IDAsICJ3IjogIumAiUHjgILpu5Hngrnmsr/ovrnmoYbpobrml7bpkojnp7vliqjvvJrlt6bkuIrjgIHlj7PkuIrjgIHlj7PkuIvvvIzkuIvkuIDmraXliLDlt6bkuIvop5LjgIJE5piv6Lez6L+H5LiA5q2l55qE5b6q546v5L2N572u77yMQuS4jeWcqOenu+WKqOi9qOmBk+S4iu+8jEPmmK/ph43lpI3kuIrkuIDkvY3nva7jgIIifSwgInRyYXBzIjogWyLml4vovazmlrnlkJHnnIvlj43vvJrlhYjmoIflh7rmoIflv5flhYPntKDnmoTliJ3lp4vmnJ3lkJHvvIzlho3pgJDkuKrmr5Tlr7nvvIzliKvlh63mhJ/op4njgIIiLCAi57+76L2s5b2T5peL6L2s77ya6ZWc5YOP5ZCO5bem5Y+z5LqS5o2i77yM5peL6L2s5YaN5aSa6KeS5bqm5Lmf5b6X5LiN5Yiw6ZWc5YOP5Zu+5b2i44CCIiwgIuWkmuWFg+e0oOa3t+i/ve+8muS4pOS4quWFg+e0oOWQhOWKqOWQhOeahO+8jOWIhuW8gOiusOW9leatpemVv+S4juaWueWQkeOAgiJdLCAic3VtIjogIuS9jee9rumimOi/veagh+W/l+WFg+e0oO+8jOaXi+i9rOmHj+inkuW6puOAgee/u+i9rOWIhumVnOWDj+OAgeW5s+enu+aVsOagvOWtkOOAgiIsICJxdWl6IjogW3sicyI6ICLkuIDkuKrkuInop5LlvaLlsJbop5Lkvp3mrKHmjIflkJHvvJrmraPkuIrmlrnjgIHmraPlj7PmlrnjgIHmraPkuIvmlrnjgILmjInmraTop4TlvovvvIzkuIvkuIDkuKrmjIflkJHvvJoiLCAibyI6IFsi5Y+z5LiL5pa5IiwgIuW3puS4iuaWuSIsICLmraPkuIrmlrkiLCAi5q2j5bem5pa5Il0sICJhIjogMywgInciOiAi6YCJROOAguWwluinkuavj+asoemhuuaXtumSiOaXi+i9rDkw5bqm77ya5LiK44CB5Y+z44CB5LiL77yM5LiL5LiA5q2l5Li65bem44CCQ+aYr+i9rOa7oeS4gOWRqOeahOS9jee9ru+8jOi3s+i/h+S6huS4gOatpe+8m0HjgIFC5pivNDXluqbmlrnlkJHvvIzkuI45MOW6puatpemVv+S4jeespuOAgiJ9LCB7InMiOiAi5a2X5q+N4oCcYuKAnee7j+i/h+W3puWPs+mVnOWDj+e/u+i9rOWQju+8jOW+l+WIsOeahOWbvuW9ouacgOWDj++8miIsICJvIjogWyJxIiwgImIiLCAiZCIsICJwIl0sICJhIjogMiwgInciOiAi6YCJQ+OAguW3puWPs+mVnOWDj+S9v+erlue6v+S7juW3puS+p+WPmOWIsOWPs+S+p+OAgeWchuWciOS7juWPs+S4i+WPmOWIsOW3puS4i++8jOW+l+WIsOKAnGTigJ3jgIJC5piv5Y6f5Zu+5pyq57+76L2s77ybROKAnHDigJ3mmK/kuIrkuIvnv7vovaznmoTnu5PmnpzvvJtB4oCcceKAneaYr+aXi+i9rDE4MOW6pueahOe7k+aenOOAgiJ9LCB7InMiOiAi5LiA5o6SNeS4quagvOWtkOS4re+8jOm7keWdl+S+neasoeS9jeS6juesrDHjgIEz44CBNeagvO+8jOavj+asoeWQkeWPs+enu+WKqDLmoLzvvIzliLDlpLTlkI7ku47lt6bnq6/nu6fnu63lvqrnjq/jgILpu5HlnZfkuIvkuIDkuKrkvY3nva7mmK/vvJoiLCAibyI6IFsi56ysNOagvCIsICLnrKwz5qC8IiwgIuesrDLmoLwiLCAi56ysMeagvCJdLCAiYSI6IDIsICJ3IjogIumAiUPjgILpu5HlnZfmr4/mrKHlj7Pnp7sy5qC877ya56ysMeagvOWIsOesrDPmoLzjgIHnrKwz5qC85Yiw56ysNeagvO+8m+WGjeenuzLmoLzml7blhYjotorov4flj7Pnq6/lvqrnjq/liLDnrKwx5qC877yM5YaN5Yiw56ysMuagvO+8jOaVheiQveWcqOesrDLmoLzjgIJE5piv5Y+q5b6q546vMeatpeeahOS9jee9ru+8jEHjgIFC5LiO5q+P5qyh56e7MuagvOeahOatpemVv+S4jeespuOAgiJ9XX0sIHsiaWQiOiAiTDMzIiwgIm1vZCI6ICLliKTmlq3mjqjnkIYiLCAidGl0bGUiOiAi5Zu+5b2i5qC35byP5p6E5oiQIiwgIm1pbnMiOiAyNSwgInJlYWwiOiB0cnVlLCAiaW50cm8iOiBbIuWbvuW9ouagt+W8j+aehOaIkOiAg+WbvuW9oueahOaAp+i0qOS4jue7hOaIkO+8muabsuebtOaAp+OAgeWvueensOaAp+OAgeW8gOmXreaAp+OAgeWFrOWFseWFg+e0oOOAgeebuOWQjOS4juS4jeWQjOOAgui/meS4gOexu+S4jeaVsOaVsOmHj+OAgeS4jei/veS9jee9ru+8jOiAjOaYr+e7meWbvuW9ouWIhuexu++8jOaJvuWHuuS4gOe7hOWbvuW9ouWFseS6q+eahOaAp+i0qOOAgiIsICLlr7nnp7DmgKfmnIDluLjogIPvvJrovbTlr7nnp7DnnIvog73lkKbmsr/kuIDmnaHnm7Tnur/lr7nmipjph43lkIjvvIzkuK3lv4Plr7nnp7DnnIvml4vovawxODDluqbog73lkKbph43lkIjjgILmm7Lnm7TmgKfliIblhajnm7TjgIHlhajmm7LjgIHmm7Lnm7Tmt7flkIjjgILlhYjliKTmlq3popjlubLlm77lvaLnmoTlhbHlkIzmgKfotKjvvIzlho3pgJDkuKrpqozpgInpobnjgIIiXSwgIm1ldGhvZCI6IFsi5p+l5a+556ew5oCn77ya5YiG5Yir5Yik5pat6L205a+556ew5LiO5Lit5b+D5a+556ew77yM5a2X5q+N44CB5rGJ5a2X44CB5Yeg5L2V5Zu+5b2i6YO95bi455So44CCIiwgIuafpeabsuebtOaAp++8mue7n+iuoeWbvuW9oueUseebtOe6v+OAgeabsue6v+i/mOaYr+S4pOiAhea3t+WQiOaehOaIkO+8jOaVtOe7hOmhu+S4gOiHtOOAgiIsICLmn6XlvIDpl63mgKfvvJrlm77lvaLmmK/lsIHpl63nmoTov5jmmK/lvIDmlL7nmoTvvIzmnInnvLrlj6PljbPkuLrlvIDmlL7lm77lvaLjgIIiLCAi5p+l5YWs5YWx5YWD57Sg77ya5aSa5Liq5Zu+5b2i5YWx5Lqr55qE56yU55S744CB6YOo5Lu25oiW5bCP5YWD57Sg77yM5bi45piv5YiG57G75L6d5o2u44CCIl0sICJleCI6IHsicyI6ICLkuIvliJflrZfmr43kuK3vvIzml6LmmK/ovbTlr7nnp7Dlm77lvaLlj4jmmK/kuK3lv4Plr7nnp7Dlm77lvaLnmoTmmK/vvJoiLCAibyI6IFsiTiIsICJGIiwgIkEiLCAiSCJdLCAiYSI6IDMsICJ3IjogIumAiUTjgILigJxI4oCd5rK/56uW55u044CB5rC05bmz5Lit57q/5a+55oqY6YO96YeN5ZCI77yM5piv6L205a+556ew77yb5peL6L2sMTgw5bqm5Lmf6YeN5ZCI77yM5piv5Lit5b+D5a+556ew44CCQ+KAnEHigJ3lj6rmnInovbTlr7nnp7DvvJtB4oCcTuKAneWPquacieS4reW/g+WvueensO+8m0LigJxG4oCd5Lik6ICF6YO95LiN5piv44CCIn0sICJleDIiOiB7InMi",
    "OiAi5LiA57uE5Zu+5b2i5L6d5qyh5Li677ya5ZyG44CB5qSt5ZyG44CB5rOi5rWq57q/5Zu05oiQ55qE5bCB6Zet5Zu+5b2i44CC5a6D5Lus5YWx5ZCM55qE5p6E5oiQ54m554K55piv77yaIiwgIm8iOiBbIumDveaYr+S4reW/g+WvueensOWbvuW9oiIsICLpg73nlLHnm7Tnur/mnoTmiJAiLCAi6YO955Sx5puy57q/5p6E5oiQIiwgIumDveaYr+i9tOWvueensOWbvuW9oiJdLCAiYSI6IDIsICJ3IjogIumAiUPjgILlnIbjgIHmpK3lnIbjgIHms6Lmtarnur/lsIHpl63lm77lvaLnmoTovrnmoYblhajpg6jnlLHmm7Lnur/mnoTmiJDjgIJC5LiO5LqL5a6e55u45Y+N77ybROazoua1que6v+WbvuW9ouacquW/hei9tOWvueensO+8m0Hms6Lmtarnur/lm77lvaLmnKrlv4XkuK3lv4Plr7nnp7DvvIzlj6rmnIlD5piv5LiJ6ICF5b+F54S25YWx5Lqr55qE5oCn6LSo44CCIn0sICJ0cmFwcyI6IFsi6L205a+556ew5LiO5Lit5b+D5a+556ew5re35reG77ya5a+55oqY6YeN5ZCI5piv6L205a+556ew77yM6L2sMTgw5bqm6YeN5ZCI5piv5Lit5b+D5a+556ew77yM5YiG5Yir6aqM6K+B44CCIiwgIuabsuebtOa3t+WQiOa8j+WIpO+8muWbvuW9ouWPquimgeacieS4gOadoeabsue6v+WwseaYr+absuebtOa3t+WQiO+8jOWIq+WPqueci+S4u+S9k+mDqOWIhuOAgiIsICLlhbHlkIzmgKfotKjopoHlhajopobnm5bvvJrnu4TlhoXku7vkuIDlm77lvaLkuI3lhbflpIfor6XmgKfotKjvvIzop4TlvovljbPkuI3miJDnq4vjgIIiXSwgInN1bSI6ICLmoLflvI/popjmn6Xlr7nnp7DjgIHmm7Lnm7TjgIHlvIDpl63kuI7lhazlhbHlhYPntKDvvIzlhbHlkIzmgKfotKjpobvlhajnu4Topobnm5bjgIIiLCAicXVpeiI6IFt7InMiOiAi5LiL5YiX5rGJ5a2X5Lit77yM5piv6L205a+556ew5Zu+5b2i55qE5piv77yaIiwgIm8iOiBbIuS4rSIsICLmnIgiLCAi6aOOIiwgIuS6uiJdLCAiYSI6IDAsICJ3IjogIumAiUHjgILigJzkuK3igJ3lrZfmsr/nq5bnm7TkuK3nur/lr7nmipjlt6blj7Pph43lkIjvvIzmmK/ovbTlr7nnp7DjgIJE4oCc5Lq64oCd5bem5Y+z56yU55S75LiN5a+556ew77ybQuKAnOaciOKAneOAgUPigJzpo47igJ3lr7nmipjlnYfkuI3og73ph43lkIjjgIIifSwgeyJzIjogIuS4i+WIl+WbvuW9ouS4re+8jOWxnuS6juW8gOaUvuWbvuW9oueahOaYr++8miIsICJvIjogWyLmraPmlrnlvaIiLCAi5LiJ6KeS5b2iIiwgIuWchiIsICLmnKrlsIHlj6PnmoTlnIblvKfliqDkuIDmnaHlvKbvvIjnlZnmnInnvLrlj6PvvIkiXSwgImEiOiAzLCAidyI6ICLpgIlE44CC55WZ5pyJ57y65Y+j44CB6L655qGG5pyq6Zet5ZCI55qE5Zu+5b2i5piv5byA5pS+5Zu+5b2i44CCQuOAgUPjgIFB6L655qGG5a6M5pW06Zet5ZCI77yM6YO95piv5bCB6Zet5Zu+5b2i44CCIn0sIHsicyI6ICLlm77lvaLigJzml6XjgIHnm67jgIHnlLDigJ3lhbHlkIzlkKvmnInnmoTmnoTmiJDlhYPntKDmmK/vvJoiLCAibyI6IFsi5ZyG54K5IiwgIuabsue6vyIsICLlpJbmoYbliqDlhoXpg6jmqKrnur/miJbljYHlrZfnur8iLCAi5pac57q/Il0sICJhIjogMiwgInciOiAi6YCJQ+OAguS4ieiAhemDveaYr+aWueahhuWkluW9ouWKoOWGhemDqOe6v+adoeaehOaIkOOAgkLkuInogIXlnYfml6Dmm7Lnur/vvJtE5Z2H5peg5pac57q/77ybQeWdh+aXoOWchueCue+8jOWPquaciUPmmK/lhbHlkIzmnoTmiJDnibnngrnjgIIifV19LCB7ImlkIjogIkwzNCIsICJtb2QiOiAi5Yik5pat5o6o55CGIiwgInRpdGxlIjogIuWumuS5ieWIpOaWrSIsICJtaW5zIjogMjUsICJyZWFsIjogdHJ1ZSwgImludHJvIjogWyLlrprkuYnliKTmlq3lhYjnu5nlh7rkuIDkuKrmpoLlv7XnmoTlrprkuYnvvIzlho3nu5nlm5vkuKrkuovkvovvvIzpl67lk6rkuKrnrKblkIjmiJbkuI3nrKblkIjor6XlrprkuYnjgILlroPogIPnmoTkuI3mmK/kvaDlr7nmpoLlv7XnmoTlm7rmnInorqTor4bvvIzogIzmmK/kuKXmoLzmjInpopjlubLlrprkuYnlip7kuovvvJrlrprkuYnph4zmnInlh6DkuKropoHku7bvvIzkuovkvovlsLHlv4Xpobvmu6HotrPlh6DkuKrjgIIiLCAi6Kej6aKY5pa55rOV5piv5ouG6KaB5Lu277ya5oqK5a6a5LmJ5ouG5oiQ5Li75L2T44CB6KGM5Li644CB5p2h5Lu244CB57uT5p6c562J5YWz6ZSu6K+N77yM6YCQ6aG55qC45a+56YCJ6aG544CC5beu5LiA5Liq6KaB5Lu244CB5Li75L2T5LiN5a+544CB5p2h5Lu25LiN5ruh6Laz77yM6YO9566X5LiN56ym5ZCI77yM5ZOq5oCV5LqL5L6L55yL6LW35p2l5b6I5YOP44CCIl0sICJtZXRob2QiOiBbIuaLhuWumuS5ieimgeS7tu+8muWciOWHuuS4u+S9k+OAgeaWueW8j+OAgeadoeS7tuOAgeebrueahOOAgee7k+aenOetiemZkOWumuivje+8jOWIl+aIkOa4heWNleOAgiIsICLpgJDpobnmoLjlr7npgInpobnvvJrmr4/kuKrpgInpobnlr7nnhafmuIXljZXmiZPpkqnvvIznvLrkuIDpobnljbPmjpLpmaTjgIIiLCAi5rOo5oSP5ZCm5a6a5a6a5LmJ77ya6Zeu4oCc5LiN5bGe5LqO4oCd5pe277yM5YWI5om+5Ye65LiJ5Liq56ym5ZCI55qE77yM5Ymp5LiL55qE5bCx5piv562U5qGI44CCIiwgIuS4jeS7o+WFpeW4uOivhu+8muWumuS5ieS4juaXpeW4uOeQhuino+WGsueqgeaXtu+8jOS7pemimOW5suWumuS5ieS4uuWHhuOAgiJdLCAiZXgiOiB7InMiOiAi57u/6Imy5raI6LS55piv5oyH5raI6LS56ICF5Zyo6LSt5Lmw44CB5L2/55So5ZKM5aSE572u5Lqn5ZOB5pe277yM5LyY5YWI6YCJ5oup6IqC6IO9546v5L+d5Lqn5ZOB77yM5bm25YeP5bCR5rWq6LS555qE6KGM5Li644CC5LiL5YiX5bGe5LqO57u/6Imy5raI6LS555qE5piv77yaIiwgIm8iOiBbIui0reS5sOWkp+mHj+S4gOasoeaAp+mkkOWFt+aWueS+v+iBmuS8miIsICLotK3kubDlpKfmjpLph4/msb3ovabku6XlvbDmmL7ouqvku70iLCAi6YCJ6LSt6IqC6IO95Yaw566x5bm25bCG5pen5Yaw566x5Zue5pS25aSE55CGIiwgIuS4uui/veaxguaWsOmynOavj+WkqeS4ouW8g+acquWQg+WujOeahOmjn+eJqSJdLCAiYSI6IDIsICJ3IjogIumAiUPjgILpgInotK3oioLog73lhrDnrrHnrKblkIjigJzkvJjlhYjpgInmi6noioLog73njq/kv53kuqflk4HigJ3vvIzlm57mlLbml6flhrDnrrHnrKblkIjlpITnva7njq/oioLlh4/lsJHmtarotLnvvIzopoHku7bpvZDlhajjgIJC6L+95rGC6Lqr5Lu95LiU5aSn5o6S6YeP5LiN6IqC6IO977ybROS4ouW8g+mjn+eJqeaYr+a1qui0ue+8m0HkuIDmrKHmgKfppJDlhbflop7liqDmtarotLnvvIzlnYfkuI3nrKblkIjlrprkuYnjgIIifSwgImV4MiI6IHsicyI6ICLooYzmlL/mjIflr7zmmK/mjIfooYzmlL/mnLrlhbPkuLrlrp7njrDooYzmlL/nm67nmoTvvIzpgJrov4flu7rorq7jgIHlip3lkYrnrYnpnZ7lvLrliLbmlrnlvI/vvIzlvJXlr7znm7jlr7nkurroh6rmhL/phY3lkIjnmoTooYzkuLrjgILkuIvliJflsZ7kuo7ooYzmlL/mjIflr7znmoTmmK/vvJoiLCAibyI6IFsi5Lqk6K2m5a+56Zev57qi54Gv6KGM5Lq66L+b6KGM5Yqd5a+85pWZ6IKyIiwgIuazlemZouWIpOWGs+iiq+WRiui1lOWBv+aNn+WksSIsICLnqI7liqHmnLrlhbPkvp3ms5XlvLrliLbmiaPnvLTnqI7mrL4iLCAi5biC5Zy655uR566h6YOo6Zeo5a+56L+d6KeE5ZWG5a62572a5qy+Il0sICJhIjogMCwgInciOiAi6YCJQeOAguS6pOitpuWKneWvvOaVmeiCsuaYr+ihjOaUv+acuuWFs+S7pemdnuW8uuWItuaWueW8j+W8leWvvOmFjeWQiO+8jOespuWQiOWumuS5ieOAgkTnvZrmrL7jgIFD5by65Yi25omj57y06YO95piv5by65Yi25oCn6KGM5pS/6KGM5Li677ybQuazlemZouaYr+WPuOazleacuuWFs+iAjOmdnuihjOaUv+acuuWFs++8jOS4u+S9k+S4jeespuOAgiJ9LCAidHJhcHMiOiBbIuS4u+S9k+mUmeS9je+8muWumuS5iemZkOWumuS6huS4u+S9k+i6q+S7ve+8jOS6i+S+i+S4u+S9k+S4jeWQjOebtOaOpeaOkumZpOOAgiIsICLopoHku7bnvLrlpLHvvJrlrprkuYnopoHmsYLlkIzml7bmu6HotrPlpJrkuKrmnaHku7bvvIzkuovkvovlj6rmu6HotrPkuIDpg6jliIbkuI3nrpfnrKblkIjjgIIiLCAi6KKr5LqL5L6L6L+35oOR77ya5LqL5L6L5YaN5YW45Z6L77yM5Y+q6KaB5LiO5a6a5LmJ6KaB5Lu25Yay56qB77yM5bCx5Lul5a6a5LmJ5Li65YeG44CCIl0sICJzdW0iOiAi5a6a5LmJ6aKY5ouG6KaB5Lu244CB6YCQ6aG55qC45a+577yM5Li75L2T44CB5p2h5Lu244CB5pa55byP57y65LiA5LiN5Y+v44CCIiwgInF1aXoiOiBbeyJzIjogIuayieayoeaIkOacrOaYr+aMh+W3sue7j+WPkeeUn+S4lOaXoOazleaUtuWbnueahOaIkOacrO+8jOWmguW3suaUr+S7mOeahOi0ueeUqOOAgeW3suaKleWFpeeahOaXtumXtOOAguS4i+WIl+WxnuS6juayieayoeaIkOacrOeahOaYr++8miIsICJvIjogWyLorqHliJLotK3kubDnmoTmlrDorr7lpIfotLnnlKgiLCAi5LiL5Liq5pyI6KaB5Lqk55qE5oi/56efIiwgIuW3sue7j+S7mOaOieS4lOS4jeWPr+mAgOeahOWfueiurei0uSIsICLmnKrmnaXlj6/og73kuIrmtqjnmoTljp/mnZDmlpnku7fmoLwiXSwgImEiOiAyLCAidyI6ICLpgIlD44CC5bey5LuY5LiU5LiN5Y+v6YCA55qE5Z+56K6t6LS55piv5bey57uP5Y+R55Sf44CB5peg5rOV5pS25Zue55qE5oiQ5pys77yM56ym5ZCI5a6a5LmJ44CCQuOAgUTjgIFB6YO95piv5pyq5p2l5Y+v6IO95Y+R55Sf55qE5pSv5Ye677yM5bCa5pyq5Y+R55Sf77yM5LiN5bGe5LqO5rKJ5rKh5oiQ5pys44CCIn0sIHsicyI6ICLmraPlvZPpmLLljavmmK/mjIfkuLrkvb/mnKzkurrmiJbku5bkurrnmoTkurrouqvjgIHotKLkuqflhY3lj5fmraPlnKjov5vooYznmoTkuI3ms5XkvrXlrrPvvIzogIzph4flj5bnmoTliLbmraLooYzkuLrjgILkuIvliJflsZ7kuo7mraPlvZPpmLLljavnmoTmmK/vvJoiLCAibyI6IFsi5Zug5Y+j6KeS5Li75Yqo5q605omT5a+55pa5IiwgIuS4uuaKpeWkjeiAjOavgeWdj+S7luS6uui0oueJqSIsICLkuovlkI7mib7liLDlsI/lgbflsIblhbbmiZPkvKQiLCAi5Zyo5q255b6S5oyB5YiA6KGM5Ye25pe25bCG5YW25Yi25pyNIl0sICJhIjogMywgInciOiAi6YCJROOAguatueW+kuato+WcqOihjOWHtuaXtuWItuacjeS7lu+8jOaYr+mSiOWvueato+WcqOi/m+ihjOeahOS4jeazleS+teWus+eahOWItuatouihjOS4uu+8jOespuWQiOWumuS5ieOAgkPmmK/kuovlkI7miqXlpI3vvIzkvrXlrrPlt7Lnu5PmnZ/vvJtB5piv5Li75Yqo5L615a6z77ybQuaYr+aKpeWkjeihjOS4uu+8jOWdh+S4jeespuWQiOOAgiJ9LCB7InMiOiAi576K576k5pWI5bqU5piv5oyH5Liq5L2T5Y+X576k5L2T5b2x5ZON77yM5pS+5byD6Ieq5bex55qE5Yik5pat6ICM6Lef6ZqP5aSn5LyX6KGM5Li655qE546w6LGh44CC5LiL5YiX5L2T546w576K576k5pWI5bqU55qE5piv77yaIiwgIm8iOiBbIuaMieiuoeWIkuWujOaIkOWtpuS5oOS7u+WKoSIsICLni6znq4vosIPnoJTlkI7lhrPlrprmipXotYQiLCAi55yL5Yiw5aSn5a626YO95o6S6Zif5Lmw5p+Q5ZWG5ZOB77yM6Ieq5bex5Lmf6Lef552A5o6S6Zif6LSt5LmwIiwgIuWdmuaMgeiHquW3seeahOiuvuiuoeaWueahiCJdLCAiYSI6IDIsICJ3IjogIumAiUPjgILlm6DlpKflrrbpg73kubDogIzot5/pmo/otK3kubDvvIzmmK/mlL7lvIPni6znq4vliKTmlq3ot5/pmo/lpKfkvJfvvIznrKblkIjlrprkuYnjgIJC44CBROOAgUHpg73mmK/ni6znq4vliKTmlq3miJbmjInorqHliJLooYzkuovvvIzmnKrlj5fnvqTkvZPlvbHlk43ot5/pmo/jgIIifV19LCB7ImlkIjogIkwzNSIsICJtb2QiOiAi5Yik5pat5o6o55CGIiwgInRpdGxlIjogIuexu+avlOaOqOeQhiIsICJtaW5zIjogMjUsICJyZWFsIjogdHJ1ZSwgImludHJvIjogWyLnsbvmr5TmjqjnkIbnu5nlh7rkuKTkuKror43vvIzopoHmsYLku47pgInpobnkuK3pgInlh7rlhbPns7vmnIDnm7jkvLznmoTkuIDlr7njgILlroPogIPnmoTmmK/or43kuI7or43kuYvpl7TnmoTpgLvovpHlhbPns7vvvJrnp43lsZ7jgIHnu4TmiJDjgIHlip/og73jgIHlm6DmnpzjgIHov5Hlj43kuYnjgIHlr7nlupTnrYnvvIzlhYjo",
    "r7TmuIXpopjlubLlhbPns7vvvIzlho3pgJDpobnmr5Tlr7njgIIiLCAi5YWz6ZSu5piv5oqK5YWz57O76K+057K+56Gu77ya5LiN5LuF6KaB6K+04oCc5pyJ5YWz4oCd77yM6L+Y6KaB6K+05riF5pa55ZCR5ZKM57G75Z6L77yM5aaC4oCc5Yy755Sf5Zyo5Yy76Zmi5bel5L2c4oCd5LiO4oCc5pWZ5biI5Zyo5a2m5qCh5bel5L2c4oCd6YO95piv6IGM5Lia5LiO5bel5L2c5Zy65omA55qE5a+55bqU77yM5pa55ZCR5LiA6Ie05omN566X57G75q+U5oiQ56uL44CCIl0sICJtZXRob2QiOiBbIuWFiOmAoOWPpeWumuWFs+ezu++8muaKiumimOW5suS4pOivjei/nuaIkOS4gOWPpeivne+8jOaYjuehruWFs+ezu+exu+Wei+S4juaWueWQkeOAgiIsICLliIbmuIXnp43lsZ7kuI7nu4TmiJDvvJroi7nmnpzmmK/msLTmnpzmmK/np43lsZ7vvIzova7og47mmK/msb3ovabnmoTkuIDpg6jliIbmmK/nu4TmiJDvvIzkuI3lj6/mt7fjgIIiLCAi5rOo5oSP5pa55ZCR77ya5Zug5p6c44CB5a+55bqU5YWz57O75pyJ5YWI5ZCO5Li75qyh77yM6YCJ6aG55pa55ZCR5Y+N5LqG5Y2z5o6S6Zmk44CCIiwgIuS6jOe6p+i+qOaekO+8muWkmuS4qumAiemhueWFs+ezu+Wkp+exu+ebuOWQjOaXtu+8jOWGjeavlOivjeaAp+OAgeaEn+aDheiJsuW9qeOAgeW/heeEtuS4juaIlueEtuetiee7huiKguOAgiJdLCAiZXgiOiB7InMiOiAi5Yy755Sf77ya5Yy76ZmiIOS4juS4i+WIl+WTque7hOWFs+ezu+acgOebuOS8vO+8nyIsICJvIjogWyLnl4XkurrvvJroja/miL8iLCAi5Y6o5biI77ya6I+c5YiAIiwgIuWtpueUn++8muS5puWMhSIsICLmlZnluIjvvJrlrabmoKEiXSwgImEiOiAzLCAidyI6ICLpgIlE44CC5Yy755Sf5Zyo5Yy76Zmi5bel5L2c77yM5piv6IGM5Lia5LiO5bel5L2c5Zy65omA55qE5a+55bqU77yb5pWZ5biI5Zyo5a2m5qCh5bel5L2c77yM5YWz57O755u45ZCM44CCQeeXheS6uuS4jeaYr+iBjOS4mu+8jOiNr+aIv+S5n+S4jeaYr+WFtuW3peS9nOWcuuaJgO+8m0LljqjluIjkuI7oj5zliIDmmK/ogYzkuJrkuI7lt6XlhbfvvJtD5a2m55Sf5LiO5Lmm5YyF5piv5Lq65LiO55So5ZOB77yM5Z2H5LiN5ZCM44CCIn0sICJleDIiOiB7InMiOiAi6L2u6IOO77ya5rG96L2mIOS4juS4i+WIl+WTque7hOWFs+ezu+acgOebuOS8vO+8nyIsICJvIjogWyLliqrlipvvvJrmiJDlip8iLCAi6Iu55p6c77ya5rC05p6cIiwgIuagkeWPtu+8muWkp+agkSIsICLljLvnlJ/vvJrnl4XkuroiXSwgImEiOiAyLCAidyI6ICLpgIlD44CC6L2u6IOO5piv5rG96L2m55qE57uE5oiQ6YOo5YiG77yM5qCR5Y+25piv5aSn5qCR55qE57uE5oiQ6YOo5YiG77yM6YO95piv6YOo5YiG5LiO5pW05L2T55qE57uE5oiQ5YWz57O744CCQuiLueaenOaYr+awtOaenOeahOS4gOenje+8jOaYr+enjeWxnuWFs+ezu++8m0TljLvnlJ/kuI7nl4XkurrmmK/mnI3liqHlr7nosaHlhbPns7vvvJtB5Yqq5Yqb5LiO5oiQ5Yqf5piv5p2h5Lu25YWz57O744CCIn0sICJ0cmFwcyI6IFsi56eN5bGe5LiO57uE5oiQ5re35reG77ya4oCcQeaYr0LnmoTkuIDnp43igJ3mmK/np43lsZ7vvIzigJxB5pivQueahOS4gOmDqOWIhuKAneaYr+e7hOaIkO+8jOmAoOWPpeWNs+WPr+WIhua4heOAgiIsICLmlrnlkJHpoqDlgJLvvJrpopjlubLmmK/ljp/lm6DliLDnu5PmnpzvvIzpgInpobnmmK/nu5PmnpzliLDljp/lm6DvvIzlhbPns7vlho3lg4/kuZ/mjpLpmaTjgIIiLCAi5Y+q55yL6K+N6Z2i55u45YWz77ya5Lik6K+N6YO95LiO5p+Q6aKG5Z+f5pyJ5YWz5LiN562J5LqO5YWz57O755u45ZCM77yM5b+F6aG76K+05riF5YW35L2T5YWz57O744CCIl0sICJzdW0iOiAi57G75q+U6aKY5YWI6YCg5Y+l5a6a5YWz57O75LiO5pa55ZCR77yM5YaN6YCQ6aG55q+U5a+577yM5b+F6KaB5pe25LqM57qn6L6o5p6Q44CCIiwgInF1aXoiOiBbeyJzIjogIuWLpOWli++8muaHkuaDsCDkuI7kuIvliJflk6rnu4TlhbPns7vmnIDnm7jkvLzvvJ8iLCAibyI6IFsi6ICB5biI77ya5a2m55SfIiwgIuawtO+8muWGsCIsICLpq5jlhbTvvJrlv6vkuZAiLCAi5YWJ5piO77ya6buR5pqXIl0sICJhIjogMywgInciOiAi6YCJROOAguWLpOWli+S4juaHkuaDsOaYr+WPjeS5ieWFs+ezu++8jOWFieaYjuS4jum7keaal+S5n+aYr+WPjeS5ieWFs+ezu+OAgkPpq5jlhbTkuI7lv6vkuZDmmK/ov5HkuYnvvJtB6ICB5biI5LiO5a2m55Sf5piv5a+55bqU5YWz57O777ybQuawtOS4juWGsOaYr+WQjOS4gOeJqei0qOeahOS4jeWQjOW9ouaAgeOAgiJ9LCB7InMiOiAi6ZKl5YyZ77ya5byA6ZSBIOS4juS4i+WIl+WTque7hOWFs+ezu+acgOebuOS8vO+8nyIsICJvIjogWyLkuabvvJrpmIXor7siLCAi54Gv77ya5oi/6Ze0IiwgIui9pu+8mumBk+i3ryIsICLnrJTvvJrlhpnlrZciXSwgImEiOiAzLCAidyI6ICLpgIlE44CC6ZKl5YyZ55qE5Yqf6IO95piv5byA6ZSB77yM56yU55qE5Yqf6IO95piv5YaZ5a2X77yM6YO95piv5bel5YW35LiO5YW25Yqf6IO955qE5a+55bqU44CCQeS5puaYr+mYheivu+eahOWvueixoeiAjOmdnuW3peWFt+WKn+iDve+8m0Lnga/kuI7miL/pl7TmmK/nianlk4HkuI7lnLrmiYDvvJtD6L2m5LiO6YGT6Lev5piv5Lqk6YCa5bel5YW35LiO6KGM6am25Zy65omA44CCIn0sIHsicyI6ICLmmrTpm6jvvJrmtKrmsLQg5LiO5LiL5YiX5ZOq57uE5YWz57O75pyA55u45Ly877yfIiwgIm8iOiBbIuWtpuS5oO+8muiAg+ivlSIsICLnp43lrZDvvJrlpKfmoJEiLCAi5Yas5aSp77ya5a+S5Ya3IiwgIuaEn+WGku+8muWPkeeDpyJdLCAiYSI6IDMsICJ3IjogIumAiUTjgILmmrTpm6jlj6/og73lr7zoh7TmtKrmsLTvvIzmmK/ljp/lm6DkuI7nu5PmnpznmoTlhbPns7vvvJvmhJ/lhpLlj6/og73lr7zoh7Tlj5Hng6fvvIzlkIzmoLfmmK/lm6DmnpzlhbPns7vjgIJB5a2m5Lmg5LiO6ICD6K+V5piv6KGM5Li65LiO5qOA6aqM77ybQuenjeWtkOS4juWkp+agkeaYr+eUn+mVv+a8lOWPmO+8m0PlhqzlpKnkuI7lr5LlhrfmmK/lraPoioLkuI7nibnlvoHjgIIifV19LCB7ImlkIjogIkwzNiIsICJtb2QiOiAi5Yik5pat5o6o55CGIiwgInRpdGxlIjogIuWKoOW8uuWJiuW8sSIsICJtaW5zIjogMjUsICJyZWFsIjogdHJ1ZSwgImludHJvIjogWyLliqDlvLrliYrlvLHpopjnu5nlh7rkuIDmrrXorrror4HvvIzpl67lk6rkuKrpgInpobnmnIDog73liqDlvLrmiJbliYrlvLHnu5PorrrjgILlhYjmib7nu5PorrrvvIzlho3mib7orrrmja7vvIzmnIDlkI7nnIvpgInpobnmmK/mlK/mjIHnu5PorrrjgIHliIfmlq3orrrmja7kuI7nu5PorrrnmoTogZTns7vvvIzov5jmmK/lj6bmnInku5blm6DjgIIiLCAi5YmK5byx55qE5bi46KeB5omL5rOV5pyJ5oyH5Ye65Y+m5pyJ5LuW5Zug44CB5ZCm5a6a6K665o2u44CB5YiH5pat5Zug5p6c6IGU57O777yb5Yqg5by655qE5bi46KeB5omL5rOV5pyJ6KGl5YWF6K665o2u44CB5o6S6Zmk5LuW5Zug44CB5bu656uL6IGU57O744CC6YCJ6aG55b+F6aG76ZKI5a+56K666K+B5pys6Lqr77yM6K6y5peg5YWz5LqL5a6e44CB6YeN5aSN57uT6K6655qE5Yqb5bqm5pyA5byx44CCIl0sICJtZXRob2QiOiBbIuWFiOWumuS9jee7k+iuuu+8muaJvuKAnOWboOatpOOAgeWPr+ingeOAgeivtOaYjuKAneetieagh+W/l++8jOe7k+iuuuaYr+WKoOW8uuWJiuW8seeahOmdtuW/g+OAgiIsICLnkIbmuIXorrror4Hpk77mnaHvvJrorrrmja7lpoLkvZXmjqjlh7rnu5PorrrvvIzkuK3pl7Tpu5jorqTkuobku4DkuYjlgYforr7vvIzpgInpobnlpJrlnKjmraTlpITlgZrmlofnq6DjgIIiLCAi5YmK5byx5om+5LuW5Zug5LiO5pat5qGl77ya5Y+m5pyJ5Y6f5Zug6IO96Kej6YeK546w6LGh77yM5oiW6K665o2u5LiO57uT6K665peg5YWz77yM6YO95piv5pyJ5Yqb5YmK5byx44CCIiwgIuavlOi+g+WKm+W6pu+8muebtOaOpemSiOWvuee7k+iuuueahOW8uuS6jumSiOWvueiuuuaNrueahO+8jOW/heeEtuaAp+ihqOi/sOW8uuS6juWPr+iDveaAp+ihqOi/sOOAgiJdLCAiZXgiOiB7InMiOiAi5p+Q5YWs5Y+45a6e6KGM5by55oCn5bel5L2c5Yi25ZCO77yM5ZGY5bel56a76IGM546H5piO5pi+5LiL6ZmN44CC566h55CG5bGC6K6k5Li677yM5by55oCn5bel5L2c5Yi25o+Q6auY5LqG5ZGY5bel5ruh5oSP5bqm77yM5LuO6ICM6ZmN5L2O5LqG56a76IGM546H44CC5LiL5YiX5ZOq6aG55pyA6IO95YmK5byx6L+Z5LiA57uT6K6677yfIiwgIm8iOiBbIuWQjOacn+WFrOWPuOWkp+W5heaPkOmrmOS6huWRmOW3peiWqui1hCIsICLpg6jliIblkZjlt6Xmm7TllpzmrKLlm7rlrprlt6XkvZzml7bpl7QiLCAi5by55oCn5bel5L2c5Yi26ZyA6KaB6YWN5aWX6ICD5Yuk57O757ufIiwgIuW8ueaAp+W3peS9nOWItuWcqOWbveWkluS5n+W+iOa1geihjCJdLCAiYSI6IDAsICJ3IjogIumAiUHjgILlkIzmnJ/lpKfluYXmtqjolqrmmK/nprvogYznjofkuIvpmY3nmoTlj6bkuIDljp/lm6DvvIzmjIflh7rlj6bmnInku5blm6DvvIzmnInlipvliYrlvLHlvLnmgKflt6XkvZzliLbnmoTlvZLlm6DjgIJE6K6y5Zu95aSW5rWB6KGM5LiO5pys5YWs5Y+457uT6K665peg5YWz77ybQuWPquaYr+mDqOWIhuWRmOW3peWBj+Wlve+8jOS4jeiDveWQpuWumuaVtOS9k+aViOaenO+8m0PorrLphY3lpZfns7vnu5/vvIzkuI7nprvogYznjofkuIvpmY3nmoTljp/lm6Dml6DlhbPjgIIifSwgImV4MiI6IHsicyI6ICLnoJTnqbblj5HnjrDvvIznu4/luLjpmIXor7vnmoTkurror43msYfph4/mm7TlpKfjgILnoJTnqbbogIXmja7mraTorqTkuLrvvIzpmIXor7vmnInliqnkuo7mianlpKfor43msYfph4/jgILkuIvliJflk6rpobnmnIDog73liqDlvLrov5nkuIDnu5PorrrvvJ8iLCAibyI6IFsi6K+N5rGH6YeP5aSn55qE5Lq65pu05Zac5qyi6ZiF6K+7IiwgIuWcqOaOp+WItuaVmeiCsueoi+W6puWQju+8jOmYheivu+mHj+S4juivjeaxh+mHj+S7jeato+ebuOWFsyIsICLpmIXor7vpnIDopoHoirHotLnlpKfph4/ml7bpl7QiLCAi55S15a2Q5Lmm5q+U57q46LSo5Lmm5pu05pa55L6/Il0sICJhIjogMSwgInciOiAi6YCJQuOAguaOp+WItuaVmeiCsueoi+W6puWQjuebuOWFs+aAp+S7jeaIkOeri++8jOaOkumZpOS6huaVmeiCsueoi+W6pui/meS4gOS7luWboOW5suaJsO+8jOWKoOW8uuS6humYheivu+S4juivjeaxh+mHj+eahOiBlOezu+OAgkHmjIflh7rlj43lkJHlm6DmnpzvvIzlj43ogIzliYrlvLHvvJtD44CBROS4jue7k+iuuuaXoOWFs+OAgiJ9LCAidHJhcHMiOiBbIuaXoOWFs+mAiemhue+8muWGheWuueecn+WunuS9huS4juiuuuivgemTvuadoeaXoOWFs++8jOS4jeiDveWKoOW8uuS5n+S4jeiDveWJiuW8seOAgiIsICLph43lpI3nu5PorrrvvJrmiornu5PorrrmjaLkuKror7Tms5Xlho3or7TkuIDpgY3vvIzkuI3nrpfliqDlvLrjgIIiLCAi5Yqb5bqm5q+U6L6D77ya5LuW5Zug5YmK5byx5by65LqO5Liq5L6L5Y+N6amz77yM6ZKI5a+557uT6K665by65LqO6ZKI5a+56IOM5pmv44CCIl0sICJzdW0iOiAi5Yqg5by65YmK5byx5YWI5om+57uT6K665LiO6ZO+5p2h77yM5YmK5byx5om+5LuW5Zug5pat5qGl77yM5Yqg5by66KGl5o2u5o6S5LuW5Zug44CCIiwgInF1aXoiOiBbeyJzIjogIuafkOagoeaOqOihjOaZqOi3keWQju+8jOWtpueUn+S9k+i0qOa1i+ivleWQiOagvOeOh+S4iuWNh+OAguagoeaWueiupOS4uuaZqOi3keWinuW8uuS6huWtpueUn+S9k+i0qOOAguS4i+WIl+WTqumhueacgOiDveWJiuW8sei/meS4gOe7k+iuuu+8nyIsICJvIjogWyLmmajot5HpnIDopoHlrabnlJ/ml6notbciLCAi5ZCM5pyf5a2m5qCh5pS55ZaE5LqG6aOf5aCC5LyZ6aOf5bm25aKe5Yqg5LqG5L2T6IKy6K++IiwgIumDqOWIhuWtpueUn+S4jeWWnOasouaZqOi3kSIsICLmmajot5HlnKjlhbbku5blrabmoKHkuZ/mnInmlYjmnpwiXSwgImEiOiAxLCAidyI6ICLpgIlC44CC5LyZ6aOf5pS55ZaE5LiO5L2T6IKy6K++5aKe5Yqg5piv5ZCI5qC8546H5LiK5Y2H55qE5Y+m5LiA5Y6f5Zug77yM5Y+m5pyJ5LuW5Zug5YmK5byx5pmo6LeR55qE5b2S5Zug44CCQeiusuaXqei1t+S4jue7k+iu",
    "uuaXoOWFs++8m0Plj6rmmK/pg6jliIblrabnlJ/mgIHluqbvvJtE5YW25LuW5a2m5qCh5pyJ5pWI5p6c5Y+N6ICM5pSv5oyB5pmo6LeR5L2c55So44CCIn0sIHsicyI6ICLlub/lkYrmipXmlL7lkI7vvIzkuqflk4HplIDph4/lop7plb/kuoYzMCXjgILnu4/nkIborqTkuLrlub/lkYrkv4Pov5vkuobplIDph4/jgILkuIvliJflk6rpobnmnIDog73liqDlvLrov5nkuIDnu5PorrrvvJ8iLCAibyI6IFsi5pyq5oqV5pS+5bm/5ZGK55qE5Zyw5Yy66ZSA6YeP5Z+65pys5oyB5bmzIiwgIuW5v+WRiui0ueeUqOavlOWOu+W5tOWinuWKoOS6hiIsICLkuqflk4HljIXoo4Xov5vooYzkuobmm7TmjaIiLCAi5ZCM5pyf56ue5ZOB5Zug6LSo6YeP6Zeu6aKY6KKr5Y+s5ZueIl0sICJhIjogMCwgInciOiAi6YCJQeOAguacquaKleaUvuWcsOWMuumUgOmHj+aMgeW5s++8jOaehOaIkOWvueeFp++8jOivtOaYjuWinumVv+S4juW5v+WRiuaKleaUvuebuOWFs++8jOWKoOW8uue7k+iuuuOAgkTnq57lk4Hlj6zlm57mmK/lj6bmnInku5blm6DvvIzlj43ogIzliYrlvLHvvJtC6LS555So5aKe5Yqg5LiO5pWI5p6c5peg5YWz77ybQ+WMheijheabtOaNouaYr+S7luWboO+8jOWJiuW8seW9kuWboOOAgiJ9LCB7InMiOiAi5LiT5a6256ew77yM5p+Q56eN5L+d5YGl5ZOB6IO95pS55ZaE552h55yg77yM5Zug5Li65pyN55So6ICF5pmu6YGN5Y+N5pig552h5b6X5pu06aaZ44CC5LiL5YiX5ZOq6aG55pyA6IO95YmK5byx6L+Z5LiA6K+05rOV77yfIiwgIm8iOiBbIumDqOWIhuacjeeUqOiAheaYr+iAgeW5tOS6uiIsICLkv53lgaXlk4HpnIDopoHplb/mnJ/mnI3nlKgiLCAi6K+l5L+d5YGl5ZOB5Lu35qC86L6D6auYIiwgIuWPjOebsuivlemqjOaYvuekuuacjeeUqOiAheS4juWuieaFsOWJgue7hOedoeecoOaXoOaYvuiRl+W3ruW8giJdLCAiYSI6IDMsICJ3IjogIumAiUTjgILlj4znm7Lor5Xpqozml6DmmL7okZflt67lvILvvIznm7TmjqXlkKblrprkv53lgaXlk4HnmoTlrp7pmYXmlYjmnpzvvIzmnInlipvliYrlvLHjgIJD5Lu35qC844CBQeW5tOm+hOaehOaIkOOAgULmnI3nlKjml7bplb/pg73kuI7mmK/lkKbmnInmlYjml6DlhbPjgIIifV19LCB7ImlkIjogIkwzNyIsICJtb2QiOiAi5Yik5pat5o6o55CGIiwgInRpdGxlIjogIue/u+ivkeaOqOeQhuS4juecn+WBhyIsICJtaW5zIjogMjUsICJyZWFsIjogdHJ1ZSwgImludHJvIjogWyLnv7vor5HmjqjnkIbmiorml6XluLjor63oqIDnv7vor5HmiJDpgLvovpHlvaLlvI/vvJrlhYXliIbmnaHku7bigJzlpoLmnpzigKbigKbpgqPkuYjigKbigKbigJ3jgIHlv4XopoHmnaHku7bigJzlj6rmnInigKbigKbmiY3igKbigKbigJ3jgIHogZToqIDkuI7pgInoqIDjgILnv7vor5Hlr7nkuobvvIzlho3nlKjpgIblkKblkb3popjnrYnop4TliJnmjqjnkIbvvIznrZTmoYjmsLTliLDmuKDmiJDjgIIiLCAi55yf5YGH6K+d6Zeu6aKY5YiZ57uZ5Ye65Yeg5Y+l6ZmI6L+w77yM6ZmQ5a6a5Y+q5pyJ5LiA5Y+l55yf5oiW5LiA5Y+l5YGH44CC6Kej5rOV5piv5om+55+b55u+5YWz57O777ya5Lik5Y+l5LqS55u455+b55u+5b+F5LiA55yf5LiA5YGH77yM57uT5ZCI6ZmQ5a6a5p2h5Lu26ZSB5a6a55yf5YGH77yM5YaN5o6o5Ye657uT6K6644CCIl0sICJtZXRob2QiOiBbIue/u+ivkeWFheWIhuadoeS7tu+8muWmguaenFDpgqPkuYhR77yM6K6wUOaOqOWHulHvvIzogq/liY3lv4Xogq/lkI7vvIzlkKblkI7lv4XlkKbliY3vvIzlkKbliY3ogq/lkI7mjqjkuI3lh7rjgIIiLCAi57+76K+R5b+F6KaB5p2h5Lu277ya5Y+q5pyJUOaJjVHvvIzorrBR5o6o5Ye6UO+8jFDmmK9R55qE5b+F6KaB5p2h5Lu277yM5Yir5oqK5pa55ZCR5YaZ5Y+N44CCIiwgIumAieiogOWRvemimO+8mlDmiJZR5Li655yf5pe277yM5ZCm5a6a5LiA5Liq5Y+v6IKv5a6a5Y+m5LiA5Liq77yM6IKv5a6a5LiA5Liq5o6o5LiN5Ye65Y+m5LiA5Liq44CCIiwgIuecn+WBh+ivneaJvuefm+ebvu+8muWFiOaJvuS6kuS4uuefm+ebvueahOS4pOWPpe+8jOe7k+WQiOecn+WBh+aVsOmHj+mZkOWumuWumuecn+WBh++8jOWGjeaOqOWFtuS9meOAgiJdLCAiZXgiOiB7InMiOiAi5aaC5p6c5LiL6Zuo77yM6YKj5LmI5Zyw6Z2i5Lya5rm/44CC5bey55+l5Zyw6Z2i5rKh5pyJ5rm/77yM5Y+v5Lul5o6o5Ye677yaIiwgIm8iOiBbIuS4gOWumuS4i+mbqOS6hiIsICLkuIDlrprmsqHmnInkuIvpm6giLCAi5Y+v6IO95LiL6Zuo5Lmf5Y+v6IO95rKh5LiL6ZuoIiwgIuWcsOmdoua5v+S4juS4i+mbqOaXoOWFsyJdLCAiYSI6IDEsICJ3IjogIumAiULjgILigJzlpoLmnpzkuIvpm6jpgqPkuYjlnLDpnaLmub/igJ3ljbPkuIvpm6jmjqjlh7rlnLDpnaLmub/vvJvlnLDpnaLmsqHmub/mmK/lkKblrprlkI7ku7bvvIznlLHpgIblkKblkb3popjlj6/lkKblrprliY3ku7bvvIzljbPkuIDlrprmsqHmnInkuIvpm6jjgIJB5LiO5o6o55CG55u45Y+N77ybQ+W/veinhuS6humAhuWQpuinhOWIme+8m0TkuI7popjlubLmnaHku7bnn5vnm77jgIIifSwgImV4MiI6IHsicyI6ICLlj6rmnInlubTmu6ExOOWRqOWyge+8jOaJjeiDveaKpeWQjeWPguWKoOivpeiAg+ivleOAguWwj+adjuW3sue7j+aIkOWKn+aKpeWQje+8jOWPr+S7peaOqOWHuu+8miIsICJvIjogWyLml6Dms5XliKTmlq3lsI/mnY7lubTpvoQiLCAi5bCP5p2O5bm05ruhMTjlkajlsoEiLCAi5bCP5p2O5pyq5ruhMTjlkajlsoEiLCAi5bCP5p2O5oGw5aW9MTjlkajlsoEiXSwgImEiOiAxLCAidyI6ICLpgIlC44CC4oCc5Y+q5pyJ5bm05ruhMTjmiY3og73miqXlkI3igJ3ljbPmiqXlkI3mjqjlh7rlubTmu6ExOO+8jOW5tOa7oTE45piv5oql5ZCN55qE5b+F6KaB5p2h5Lu277yb5bCP5p2O5bey5oql5ZCN77yM5b+F54S25bm05ruhMTjjgIJD55u45Y+N77ybROKAnOaBsOWlveKAneaXoOS+neaNru+8jOWPr+iDveWkp+S6jjE477ybQeW/veinhuW/heimgeadoeS7tuaOqOeQhuOAgiJ9LCAidHJhcHMiOiBbIuWQpuWJjeaOqOS4jeWHuu+8mueUseKAnOWmguaenFDpgqPkuYhR4oCd5ZKM4oCc6Z2eUOKAne+8jOS4jeiDveaOqOWHuumdnlHjgIIiLCAi5b+F6KaB5p2h5Lu25pa55ZCR5Y+N77ya5Y+q5pyJUOaJjVHmmK9R5o6o5Ye6UO+8jOS4jeaYr1Dmjqjlh7pR44CCIiwgIuaIluWFs+ezu+ivr+aOqO+8mlDmiJZR5Li655yf5LiUUOS4uuecn++8jOS4jeiDveaOqOWHulHkuLrlgYfvvIzpmaTpnZ7mmK/kupLmlqXnmoTopoHkuYjopoHkuYjjgIIiXSwgInN1bSI6ICLnv7vor5HpopjlhYjor5HlvaLlvI/lho3mjqjnkIbvvIzpgIblkKbkuI7lv4XopoHmnaHku7bmlrnlkJHmmK/kuKTlpKflhbPplK7jgIIiLCAicXVpeiI6IFt7InMiOiAi5aaC5p6c5Yqq5Yqb5a2m5Lmg77yM6YKj5LmI5oiQ57up5Lya5o+Q6auY44CC5bCP546L5oiQ57up5rKh5pyJ5o+Q6auY77yM5Y+v5Lul5o6o5Ye677yaIiwgIm8iOiBbIuWwj+eOi+ayoeacieWKquWKm+WtpuS5oCIsICLlsI/njovliqrlipvlrabkuaDkuoYiLCAi5bCP546L5oiQ57up5Lya5o+Q6auYIiwgIuaXoOazleWIpOaWrSJdLCAiYSI6IDAsICJ3IjogIumAiUHjgILliqrlipvmjqjlh7rmiJDnu6nmj5Dpq5jvvIzmiJDnu6nmnKrmj5Dpq5jmmK/lkKblrprlkI7ku7bvvIzpgIblkKblj6/lvpflsI/njovmsqHmnInliqrlipvlrabkuaDjgIJC55u45Y+N77ybQ+S4juW3suefpeefm+ebvu+8m0Tlv73op4bpgIblkKbop4TliJnjgIIifSwgeyJzIjogIueUsuOAgeS5meOAgeS4meS4ieS6uuS4reWPquacieS4gOS6uuivtOS6huecn+ivneOAgueUsuivtO+8muaIkeayoeaLv+WlluWTgeOAguS5meivtO+8mueUsuaLv+S6huWlluWTgeOAguS4meivtO+8muS5meayoeaLv+WlluWTgeOAguiLpeWPquacieS4gOS6uuivtOecn+ivne+8jOWImeaLv+WlluWTgeeahOaYr++8miIsICJvIjogWyLkuZkiLCAi5LiZIiwgIuaXoOazleehruWumiIsICLnlLIiXSwgImEiOiAwLCAidyI6ICLpgIlB44CC55Sy6K+04oCc5oiR5rKh5ou/5aWW5ZOB4oCd5LiO5LmZ6K+04oCc55Sy5ou/5LqG5aWW5ZOB4oCd5LqS55u455+b55u+77yM5b+F5LiA55yf5LiA5YGH77yb5LiJ5Lq65Lit5Y+q5pyJ5LiA5Lq66K+055yf6K+d77yM5omA5Lul5LiZ55qE6K+d5b+F5Li65YGH44CC5LiZ6K+04oCc5LmZ5rKh5ou/5aWW5ZOB4oCd5Li65YGH77yM5Y2z5LmZ5ou/5LqG5aWW5ZOB44CC5q2k5pe25LmZ6K+055Sy5ou/5LqG5Li65YGH44CB55Sy6K+05rKh5ou/5Li655yf77yM5oGw5aW95Y+q5pyJ55Sy5LiA5Lq66K+055yf6K+d77yM56ym5ZCI6ZmQ5a6a44CCIn0sIHsicyI6ICLlsI/mmI7miJbogIXljrvlm77kuabppobvvIzmiJbogIXljrvkvZPogrLppobjgILlt7Lnn6XlsI/mmI7msqHljrvlm77kuabppobvvIzlj6/ku6Xmjqjlh7rvvJoiLCAibyI6IFsi5bCP5piO5rKh5Y675L2T6IKy6aaGIiwgIuWwj+aYjuS4pOS4qumDveWOu+S6hiIsICLml6Dms5XliKTmlq0iLCAi5bCP5piO5Y675LqG5L2T6IKy6aaGIl0sICJhIjogMywgInciOiAi6YCJROOAguKAnOaIluiAheKApuKApuaIluiAheKApuKApuKAneS4uumAieiogOWRvemimO+8jOS4pOiAheiHs+WwkeWxheWFtuS4gO+8m+WQpuWumuWOu+WbvuS5pummhu+8jOWPr+iCr+WumuWOu+S9k+iCsummhuOAgkHnm7jlj43vvJtC5LiO5bey55+l5rKh5Y675Zu+5Lmm6aaG55+b55u+77ybQ+W/veinhumAieiogOaOqOeQhuinhOWImeOAgiJ9XX0sIHsiaWQiOiAiTDM4IiwgIm1vZCI6ICLmlbDph4/lhbPns7siLCAidGl0bGUiOiAi5pa556iL5LiO5q+U5L6LIiwgIm1pbnMiOiAyNSwgInJlYWwiOiB0cnVlLCAiaW50cm8iOiBbIuaWueeoi+mimOeahOaguOW/g+aYr+aKiuaWh+Wtl+WFs+ezu+e/u+ivkeaIkOetieW8j++8muiwgeavlOiwgeWkmuOAgeiwgeaYr+iwgeeahOWHoOWAjeOAgeaAu+mHj+aYr+WkmuWwke+8jOWFiOiuvuacgOaWueS+v+eahOacquefpeaVsO+8jOWGjeWIl+W8j+OAguiuvuWFg+aXtuS8mOWFiOiuvui+g+Wwj+mHj+aIluavlOS+i+S4reeahOS4gOS7vemHj++8jOW+gOW+gOiDvemBv+W8gOWIhuaVsOOAgiIsICLmr5TkvovpopjlhYjnnIvmuIXmmK/pg6jliIbkuI7pg6jliIbkuYvmr5TvvIzov5jmmK/pg6jliIbkuI7mlbTkvZPkuYvmr5TjgILmiormr5TnnIvmiJDku73mlbDvvIzmgLvph4/pmaTku6XmgLvku73mlbDlvpfliLDkuIDku73ph4/vvIzlho3kuZjlkITpg6jliIbku73mlbDvvJvlpJrkuKrmr5Tkvovov57lnKjkuIDotbfml7bvvIzopoHlhYjmiorkuK3pl7Tph4/nmoTku73mlbDnu5/kuIDjgIIiXSwgIm1ldGhvZCI6IFsi6K6+5YWD77ya6K6+6L6D5bCP6YeP5oiW5LiA5Lu96YeP5Li6eO+8jOWAjeaVsOWFs+ezu+ebtOaOpeWGmeaIkOS5mOazleOAgiIsICLliJflvI/vvJrmipPkvY/mgLvph4/jgIHlt67ph4/kuKTkuKrnrYnph4/lhbPns7vvvIzpgJDlj6Xnv7vor5HkuI3ot7PmraXjgIIiLCAi5q+U5L6L77yaYeKItmI9beKItm7ooajnpLphPW3ku73jgIFiPW7ku73vvIzkuIDku73ph4895oC76YePw7cobStuKeOAgiIsICLov57mr5TvvJph4oi2YuS4jmLiiLZj5YWI5oqKYueahOS7veaVsOWMluaIkOacgOWwj+WFrOWAjeaVsO+8jOWGjeWGmWHiiLZi4oi2Y+OAgiJdLCAiZXgiOiB7InMiOiAi55Sy44CB5LmZ5Lik5pWw5LmL5ZKM5Li6OTDvvIznlLLmlbDmmK/kuZnmlbDnmoQy5YCN77yM55Sy5pWw5piv5aSa5bCR77yfIiwgIm8iOiBbIjQ1IiwgIjUwIiwgIjYwIiwgIjcwIl0sICJhIjogMiwgInciOiAi6K6+5LmZ5pWw5Li6eO+8jOWImeeUsuaVsOS4ujJ444CC55Sx5ZKM5Li6OTDlvpd4KzJ4PTkw77yM6Kej5b6XeD0zMO+8jOaJgOS7peeUsuaVsD0yw5czMD02MOOAguazqOaEj+mimOebrumXrueahOaYr+eUsuaVsO+8jOS4jeaYr+iuvueahOS5meaVsOOAgiJ9LCAiZXgyIjogeyJzIjogIueUsuOAgeS5meOAgeS4meS4ieS6uueahOmSseaVsOS5i+avlOS4ujPiiLY14oi2N++8jOS4ieS6uuWFseaciTE1MOWFg++8jOS4meacieWkmuWwkeWFg++8nyIsICJvIjogWyI1MOWFgyIsICI2MOWFgyIsICI3MOWFgyIsICI4MOWFgyJdLCAiYSI6IDIsICJ3",
    "IjogIuaAu+S7veaVsOS4ujMrNSs3PTE15Lu977yM5LiA5Lu96YePPTE1MMO3MTU9MTDlhYPjgILkuJnljaA35Lu977yM5omA5Lul5LiZ5pyJN8OXMTA9NzDlhYPjgIIifSwgInRyYXBzIjogWyLpl67ku4DkuYjnrZTku4DkuYjvvJrorr7nmoTmmK/kuZnjgIHpl67nmoTmmK/nlLLvvIzop6Plh7p45ZCO6L+Y6KaB5YaN566X5LiA5q2l44CCIiwgIuavlOS+i+aWueWQkeWGmeWPje+8mueUsuKItuS5mT0y4oi2M+ihqOekuueUsjLku73jgIHkuZkz5Lu977yM5LiN6IO96aKg5YCS44CCIiwgIui/nuavlOacque7n+S4gOS4remXtOmHj++8mmHiiLZiPTLiiLYz44CBYuKItmM9NOKItjXml7bvvIxi55qE5Lu95pWwM+S4jjTkuI3lkIzvvIzlv4XpobvlhYjljJbnu5/kuIDjgIIiXSwgInN1bSI6ICLmlrnnqIvpnaDnrYnph4/lhbPns7vvvIzmr5TkvovpnaDku73mlbDvvJrkuIDku73ph4895oC76YePw7fmgLvku73mlbDvvIzov57mr5TlhYjnu5/kuIDkuK3pl7Tph4/jgIIiLCAicXVpeiI6IFt7InMiOiAi5Lik5Liq5pWw55qE5ZKM5Li6NDjvvIzlt67kuLoxMu+8jOi+g+Wkp+eahOaVsOaYr+WkmuWwke+8nyIsICJvIjogWyIxOCIsICIyNCIsICIzMCIsICIzNiJdLCAiYSI6IDIsICJ3IjogIuiuvuWkp+aVsOS4unjjgIHlsI/mlbDkuLp577yM5YiZeCt5PTQ444CBeC15PTEy44CC5Lik5byP55u45Yqg5b6XMng9NjDvvIx4PTMw77yb5Lmf5Y+v5YWI5rGC5bCP5pWw5Li6MTjvvIzlho3lvpflpKfmlbAzMOOAgiJ9LCB7InMiOiAi5p+Q54+t55S355Sf5LiO5aWz55Sf5Lq65pWw5LmL5q+U5Li6NeKItjTvvIzlhajnj63lhbExODDkurrvvIzlpbPnlJ/mnInlpJrlsJHkurrvvJ8iLCAibyI6IFsiNzLkuroiLCAiODDkuroiLCAiOTDkuroiLCAiMTAw5Lq6Il0sICJhIjogMSwgInciOiAi5oC75Lu95pWw5Li6NSs0PTnku73vvIzkuIDku73ph489MTgww7c5PTIw5Lq644CC5aWz55Sf5Y2gNOS7ve+8jOS4ujTDlzIwPTgw5Lq644CCIn0sIHsicyI6ICLlt7Lnn6Vh4oi2Yj0y4oi2M++8jGLiiLZjPTTiiLY177yM5YiZYeKItmPnrYnkuo7lpJrlsJHvvJ8iLCAibyI6IFsiMuKItjUiLCAiOOKItjE1IiwgIjPiiLY1IiwgIjTiiLY5Il0sICJhIjogMSwgInciOiAi5oqKYueahOS7veaVsOe7n+S4gOS4ujEy77yaYeKItmI9OOKItjEy77yMYuKItmM9MTLiiLYxNe+8jOaJgOS7pWHiiLZi4oi2Yz044oi2MTLiiLYxNe+8jOaVhWHiiLZjPTjiiLYxNeOAgiJ9XX0sIHsiaWQiOiAiTDM5IiwgIm1vZCI6ICLmlbDph4/lhbPns7siLCAidGl0bGUiOiAi57uP5rWO5Yip5ramIiwgIm1pbnMiOiAyNSwgInJlYWwiOiB0cnVlLCAiaW50cm8iOiBbIue7j+a1juWIqea2pumimOWPquacieS4ieS4qumHj++8muaIkOacrOOAgeWUruS7t+OAgeWIqea2pu+8jOWFs+ezu+aYr+WUruS7tz3miJDmnKwr5Yip5ram44CC5Yip5ram546H55qE5YiG5q+N5piv5oiQ5pys77yM5LiN5piv5ZSu5Lu377yM6L+Z5piv5pyA5bi46KeB55qE5Z2R77yb5omT5oqY5piv5ZSu5Lu355u45a+55LqO5a6a5Lu36ICM6KiA77yM5YiG5q+N5o2i5oiQ5LqG5a6a5Lu344CCIiwgIumBh+WIsOa2qOS7t+OAgemZjeS7t+OAgeaJk+aKmOi/nue7reWPmOWMlu+8jOimgeS4gOatpeS4gOatpeeul++8jOavj+S4gOatpeeahOWfuuWHhumDveWPmOS6huOAguWFiOa2qDIwJeWGjemZjTIwJeWbnuS4jeWIsOWOn+S7t++8jOWboOS4uuS4pOasoeeZvuWIhuavlOeahOWfuuaVsOS4jeWQjOOAgiJdLCAibWV0aG9kIjogWyLln7rmnKzlvI/vvJrliKnmtqY95ZSu5Lu3LeaIkOacrO+8jOWIqea2pueOhz3liKnmtqbDt+aIkOacrOOAgiIsICLmiZPmipjvvJrllK7ku7c95a6a5Lu3w5fmipjmiaPvvIzlhavmipjlsLHmmK/kuZgwLjjjgIIiLCAi5bey55+l5ZSu5Lu35ZKM5Yip5ram546H5rGC5oiQ5pys77ya5oiQ5pysPeWUruS7t8O3KDEr5Yip5ram546HKeOAgiIsICLov57nu63mtqjot4zvvJrpgJDmrKHkuZgoMSvmtqjluYUp5oiWKDEt6ZmN5bmFKe+8jOS4jeiDveaKiueZvuWIhuavlOebtOaOpeebuOWKoOOAgiJdLCAiZXgiOiB7InMiOiAi5LiA5Lu25ZWG5ZOB5oiQ5pysMTAw5YWD77yM5ZSu5Lu3MTIw5YWD77yM5Yip5ram546H5piv5aSa5bCR77yfIiwgIm8iOiBbIjE2LjclIiwgIjIwJSIsICIyNSUiLCAiMTIwJSJdLCAiYSI6IDEsICJ3IjogIuWIqea2pj0xMjAtMTAwPTIw5YWD44CC5Yip5ram546HPeWIqea2psO35oiQ5pysPTIww7cxMDA9MjAl44CC6Iul6K+v55So5ZSu5Lu35L2c5YiG5q+N5Lya5b6X5YiwMTYuNyXvvIzpgqPmmK/liKnmtqbljaDllK7ku7fnmoTmr5TkvovvvIzkuI3mmK/liKnmtqbnjofjgIIifSwgImV4MiI6IHsicyI6ICLkuIDku7bllYblk4Hlrprku7cyMDDlhYPvvIzmiZPlhavmipjlh7rllK7vvIzmiJDmnKzkuLoxMjjlhYPvvIzliKnmtqbnjofmmK/lpJrlsJHvvJ8iLCAibyI6IFsiMjAlIiwgIjI1JSIsICIyOCUiLCAiMzIlIl0sICJhIjogMSwgInciOiAi5ZSu5Lu3PTIwMMOXMC44PTE2MOWFg++8jOWIqea2pj0xNjAtMTI4PTMy5YWD44CC5Yip5ram546HPTMyw7cxMjg9MjUl44CC5rOo5oSP5omT5oqY55qE5Z+65YeG5piv5a6a5Lu377yM5Yip5ram546H55qE5Z+65YeG5piv5oiQ5pys77yM5Lik5Liq5Z+65YeG5LiN6KaB5re344CCIn0sICJ0cmFwcyI6IFsi5Yip5ram546H5YiG5q+N55So5ZSu5Lu377ya5Yip5ram546H5rC46L+c6Zmk5Lul5oiQ5pys44CCIiwgIuaKiuaKmOaJo+W9k+WIqea2pueOh++8muWFq+aKmOaYr+WUruS7t+S4uuWumuS7t+eahDgwJe+8jOS4juaIkOacrOaXoOWFs+OAgiIsICLmtqjot4znmb7liIbmr5Tnm7jliqDmirXmtojvvJrlhYjmtqjlkI7pmY3ln7rmlbDkuI3lkIzvvIznu5PmnpzkvY7kuo7ljp/ku7fjgIIiXSwgInN1bSI6ICLllK7ku7c95oiQ5pysK+WIqea2pu+8jOWIqea2pueOhz3liKnmtqbDt+aIkOacrO+8jOaJk+aKmOeci+WumuS7t++8jOi/nue7rea2qOi3jOmAkOasoeS5mOOAgiIsICJxdWl6IjogW3sicyI6ICLkuIDku7bllYblk4HmiJDmnKw4MOWFg++8jOWUruS7tzEwMOWFg++8jOWIqea2pueOh+aYr+WkmuWwke+8nyIsICJvIjogWyIyMCUiLCAiMjUlIiwgIjMwJSIsICI4MCUiXSwgImEiOiAxLCAidyI6ICLliKnmtqY9MTAwLTgwPTIw5YWD77yM5Yip5ram546HPTIww7c4MD0yNSXjgILliIbmr43mmK/miJDmnKw4MOWFg++8jOS4jeaYr+WUruS7tzEwMOWFg+OAgiJ9LCB7InMiOiAi5LiA5Lu25ZWG5ZOB5ZSu5Lu3MjQw5YWD77yM5Yip5ram546H5Li6MjAl77yM5oiQ5pys5piv5aSa5bCR5YWD77yfIiwgIm8iOiBbIjE5MuWFgyIsICIyMDDlhYMiLCAiMjIw5YWDIiwgIjI4OOWFgyJdLCAiYSI6IDEsICJ3IjogIuiuvuaIkOacrOS4unjvvIzliJl4w5coMSsyMCUpPTI0MO+8jOino+W+l3g9MjAw5YWD44CC5LiN6IO955SoMjQww5coMS0yMCUpPTE5MuWFg++8jOWboOS4ujIwJeeahOWfuuWHhuaYr+aIkOacrOiAjOmdnuWUruS7t+OAgiJ9LCB7InMiOiAi5LiA5Lu25ZWG5ZOB5Y6f5Lu3NTAw5YWD77yM5YWI5rao5Lu3MjAl77yM5YaN6ZmN5Lu3MjAl77yM546w5Lu35piv5aSa5bCR5YWD77yfIiwgIm8iOiBbIjUwMOWFgyIsICI0OTDlhYMiLCAiNDgw5YWDIiwgIjQ2MOWFgyJdLCAiYSI6IDIsICJ3IjogIua2qOS7t+WQjuS4ujUwMMOXMS4yPTYwMOWFg++8jOWGjemZjeS7tzIwJeS4ujYwMMOXMC44PTQ4MOWFg+OAguS4pOasoeWPmOWMluWfuuaVsOS4jeWQjO+8jOWFiOa2qOWQjumZjeWHgOS6jzIw5YWD77yM5Zue5LiN5Yiw5Y6f5Lu344CCIn1dfSwgeyJpZCI6ICJMNDAiLCAibW9kIjogIuaVsOmHj+WFs+ezuyIsICJ0aXRsZSI6ICLooYznqIvpl67popgiLCAibWlucyI6IDI1LCAicmVhbCI6IHRydWUsICJpbnRybyI6IFsi6KGM56iL6Zeu6aKY55qE5Z+65pys5YWz57O75piv6Lev56iLPemAn+W6psOX5pe26Ze044CC55u45ZCR6ICM6KGM55yL6YCf5bqm5ZKM77yM55u46Led5aSa6L+c6Zmk5Lul6YCf5bqm5ZKM5bCx5piv55u46YGH5pe26Ze077yb5ZCM5ZCR6L+95Y+K55yL6YCf5bqm5beu77yM6Led56a75beu6Zmk5Lul6YCf5bqm5beu5bCx5piv6L+95LiK5pe26Ze044CCIiwgIua1geawtOihjOiIueS4re+8jOmhuuawtOmAn+W6pj3oiLnpgJ8r5rC06YCf77yM6YCG5rC06YCf5bqmPeiIuemAny3msLTpgJ/vvIzkuKTlvI/nm7jliqDpmaTku6Uy5b6X6Ii56YCf77yM55u45YeP6Zmk5LulMuW+l+awtOmAn+OAguW5s+Wdh+mAn+W6puawuOi/nOaYr+aAu+i3r+eoi+mZpOS7peaAu+aXtumXtO+8jOS4jeiDveaKiuS4pOautemAn+W6pueugOWNleW5s+Wdh+OAgiJdLCAibWV0aG9kIjogWyLln7rmnKzlvI/vvJrot6/nqIs96YCf5bqmw5fml7bpl7TvvIznu5/kuIDljZXkvY3vvIjljYPnsbMv5pe26YWN5bCP5pe277yJ44CCIiwgIuebuOmBh++8muebuOmBh+aXtumXtD3liJ3lp4vot53nprvDtyjpgJ/luqYxK+mAn+W6pjIp44CCIiwgIui/veWPiu+8mui/veS4iuaXtumXtD3ot53nprvlt67Dtyjlv6vpgJ/luqYt5oWi6YCf5bqmKeOAgiIsICLlubPlnYfpgJ/luqY95oC76Lev56iLw7fmgLvml7bpl7TvvJvoiLnpgJ89KOmhuivpgIYpw7cy77yM5rC06YCfPSjpobot6YCGKcO3MuOAgiJdLCAiZXgiOiB7InMiOiAi5LiA6L6G5rG96L2m5LulNjDljYPnsbMv5pe255qE6YCf5bqm6KGM6am2Mi415bCP5pe277yM6KGM6am255qE6Lev56iL5piv5aSa5bCR77yfIiwgIm8iOiBbIjEyMOWNg+exsyIsICIxMzXljYPnsbMiLCAiMTUw5Y2D57GzIiwgIjE4MOWNg+exsyJdLCAiYSI6IDIsICJ3IjogIui3r+eoiz3pgJ/luqbDl+aXtumXtD02MMOXMi41PTE1MOWNg+exs+OAguazqOaEjzIuNeWwj+aXtuS4jeaYrzLlsI/ml7YzMOWIhuS5i+WklueahOmineWkluaXtumXtO+8jOebtOaOpeebuOS5mOWNs+WPr+OAgiJ9LCAiZXgyIjogeyJzIjogIueUsuOAgeS5meS4pOWcsOebuOi3nTMwMOWNg+exs++8jOS4pOi9puWIhuWIq+S7pTQw5Y2D57GzL+aXtuWSjDYw5Y2D57GzL+aXtueahOmAn+W6puebuOWQkeiAjOihjO+8jOWHoOWwj+aXtuWQjuebuOmBh++8nyIsICJvIjogWyIy5bCP5pe2IiwgIjIuNeWwj+aXtiIsICIz5bCP5pe2IiwgIjXlsI/ml7YiXSwgImEiOiAyLCAidyI6ICLnm7jlkJHogIzooYzpgJ/luqblkozkuLo0MCs2MD0xMDDljYPnsbMv5pe277yM55u46YGH5pe26Ze0PTMwMMO3MTAwPTPlsI/ml7bjgILnm7jlkJHnnIvlkozjgIHlkIzlkJHnnIvlt67vvIzkuI3opoHmt7fmt4bjgIIifSwgInRyYXBzIjogWyLlubPlnYfpgJ/luqbnlKjnrpfmnK/lubPlnYfvvJrlvoDov5TpgJ/luqbkuI3lkIzml7bvvIzlubPlnYfpgJ/luqblgY/lkJHmhaLnmoTpgqPmrrXjgIIiLCAi55u46YGH5LiO6L+95Y+K5re35reG77ya55u45ZCR55So6YCf5bqm5ZKM77yM5ZCM5ZCR6L+95Y+K55So6YCf5bqm5beu44CCIiwgIuWNleS9jeS4jee7n+S4gO+8muexsy/np5LkuI7ljYPnsbMv5pe25re355So5YmN5YWI5o2i566X77yMMeexsy/np5I9My425Y2D57GzL+aXtuOAgiJdLCAic3VtIjogIui3r+eoiz3pgJ/luqbDl+aXtumXtO+8m+ebuOmBh+mZpOS7pemAn+W6puWSjO+8jOi/veWPiumZpOS7pemAn+W6puW3ru+8jOW5s+Wdh+mAn+W6pueci+aAu+i3r+eoi+aAu+aXtumXtOOAgiIsICJxdWl6IjogW3sicyI6ICLnlLLovabku6U3MOWNg+exsy/ml7bov73otbbliY3mlrkxMDDljYPnsbPlpITku6U1MOWNg+exsy/ml7booYzpqbbnmoTkuZnovabvvIzlh6DlsI/ml7blkI7ov73kuIrvvJ8iLCAibyI6IFsiMuWwj+aXtiIsICI05bCP5pe2IiwgIjXlsI/ml7YiLCAiMTDlsI/ml7YiXSwgImEiOiAyLCAidyI6ICLpgJ/luqblt67kuLo3MC01MD0yMOWNg+exsy/ml7bvvIzmr4/lsI/ml7bnvKnnn63ot53nprsyMOWNg+exs+OAgui/veS4iuaXtumXtD0xMDDDtzIwPTXlsI/ml7bjgIIifSwgeyJzIjogIuS4gOiJmOiIuemhuuawtOmAn+W6puS4ujE45Y2D57GzL+aXtu+8jOmAhuawtOmAn+W6puS4ujEy5Y2D57GzL+aXtu+8jOawtOa1gemAn+W6puaYr+WkmuWwke+8nyIsICJvIjogWyIy5Y2D57GzL+aXtiIsICIz5Y2D57GzL+aXtiIsICI25Y2D57GzL+aXtiIsICIx",
    "NeWNg+exsy/ml7YiXSwgImEiOiAxLCAidyI6ICLpobrmsLQ96Ii56YCfK+awtOmAn++8jOmAhuawtD3oiLnpgJ8t5rC06YCf77yM5Lik5byP55u45YeP5b6XMuWAjeawtOmAnz0xOC0xMj0277yM5omA5Lul5rC06YCfPTPljYPnsbMv5pe244CC6Ii56YCf5YiZ5Li6KDE4KzEyKcO3Mj0xNeWNg+exsy/ml7bjgIIifSwgeyJzIjogIuS4gOi+hui9puihjOmptjI0MOWNg+exs++8jOWJjTEyMOWNg+exs+mAn+W6puS4ujQw5Y2D57GzL+aXtu+8jOWQjjEyMOWNg+exs+mAn+W6puS4ujYw5Y2D57GzL+aXtu+8jOWFqOeoi+W5s+Wdh+mAn+W6puaYr+WkmuWwke+8nyIsICJvIjogWyI0NeWNg+exsy/ml7YiLCAiNDjljYPnsbMv5pe2IiwgIjUw5Y2D57GzL+aXtiIsICI1MuWNg+exsy/ml7YiXSwgImEiOiAxLCAidyI6ICLliY3mrrXnlKjml7YxMjDDtzQwPTPlsI/ml7bvvIzlkI7mrrXnlKjml7YxMjDDtzYwPTLlsI/ml7bvvIzmgLvml7bpl7Q15bCP5pe244CC5bmz5Z2H6YCf5bqmPTI0MMO3NT00OOWNg+exsy/ml7bvvIzkuI3mmK8oNDArNjApw7cyPTUw5Y2D57GzL+aXtuOAgiJ9XX0sIHsiaWQiOiAiTDQxIiwgIm1vZCI6ICLmlbDph4/lhbPns7siLCAidGl0bGUiOiAi5bel56iL6Zeu6aKYIiwgIm1pbnMiOiAyNSwgInJlYWwiOiB0cnVlLCAiaW50cm8iOiBbIuW3peeoi+mXrumimOS4juihjOeoi+mXrumimOWQjOaehO+8muW3peS9nOaAu+mHjz3lt6XkvZzmlYjnjofDl+W3peS9nOaXtumXtOOAgumimOebruS4jee7meaAu+mHj+aXtu+8jOaKiuaAu+mHj+iuvuS4uuWQhOS6uuWNleeLrOWujOaIkOWkqeaVsOeahOacgOWwj+WFrOWAjeaVsO+8jOaViOeOh+WwsemDveWPmOaIkOaVtOaVsO+8jOiuoeeul+acgOaWueS+v+OAgiIsICLlkIjkvZzml7bmlYjnjofnm7jliqDvvJvmnInkurrkuK3pgJTliqDlhaXmiJbpgIDlh7rvvIzlsLHmjInml7bpl7TmrrXliIblvIDnrpfmr4/mrrXlrozmiJDnmoTlt6XkvZzph4/vvIzmnIDlkI7nm7jliqDnrYnkuo7mgLvph4/jgILlhYjnrpflt7LlrozmiJDpg6jliIbvvIzlho3nrpfliankvZnpg6jliIbnlLHosIHlgZrjgIHlgZrlpJrkuYXjgIIiXSwgIm1ldGhvZCI6IFsi6K6+5oC76YeP77ya5Y+W5Y2V54us5aSp5pWw55qE5pyA5bCP5YWs5YCN5pWw77yM5pWI546HPeaAu+mHj8O35aSp5pWw44CCIiwgIuWQiOS9nOaViOeOh+ebuOWKoO+8muWQiOS9nOaXtumXtD3mgLvph4/Dt+aViOeOh+WSjOOAgiIsICLliIbmrrXlgZrvvJrmr4/mrrXlt6XkvZzph4896K+l5q615pWI546Hw5for6XmrrXml7bpl7TvvIzlkITmrrXnm7jliqA95oC76YeP44CCIiwgIuWJqeS9memXrumimO+8muWJqeS9memHjz3mgLvph48t5bey5a6M5oiQ6YeP77yM5YaN6Zmk5Lul5o6l5omL6ICF55qE5pWI546H44CCIl0sICJleCI6IHsicyI6ICLkuIDpobnlt6XnqIvnlLLljZXni6zlgZrpnIAxMOWkqe+8jOS5meWNleeLrOWBmumcgDE15aSp77yM5Lik5Lq65ZCI5L2c6ZyA5Yeg5aSp5a6M5oiQ77yfIiwgIm8iOiBbIjXlpKkiLCAiNuWkqSIsICI3LjXlpKkiLCAiMTIuNeWkqSJdLCAiYSI6IDEsICJ3IjogIuiuvuaAu+mHj+S4ujMw77yIMTDkuI4xNeeahOacgOWwj+WFrOWAjeaVsO+8ie+8jOeUsuaViOeOh+S4ujPjgIHkuZnmlYjnjofkuLoy77yM5ZCI5L2c5pWI546H5Li6NeOAguWQiOS9nOaXtumXtD0zMMO3NT025aSp44CC5ZCI5L2c5pe26Ze05LiN6IO95oqK5aSp5pWw566A5Y2V5bmz5Z2H44CCIn0sICJleDIiOiB7InMiOiAi5LiA6aG55bel56iL55Sy5Y2V54us5YGa6ZyAMTLlpKnvvIzkuZnljZXni6zlgZrpnIA25aSp77yM55Sy5YWI5YGaNOWkqeWQjuS5meWKoOWFpe+8jOS4pOS6uuWGjeWQiOS9nOWHoOWkqeWujOaIkO+8nyIsICJvIjogWyIy5aSpIiwgIjgvM+WkqSIsICIz5aSpIiwgIjTlpKkiXSwgImEiOiAxLCAidyI6ICLorr7mgLvph4/kuLoxMu+8jOeUsuaViOeOhzHjgIHkuZnmlYjnjocy44CC55Sy5YWI5YGaNOWkqeWujOaIkDTvvIzliankvZk477yb5ZCI5L2c5pWI546H5Li6M++8jOmcgDjDtzM9OC8z5aSp44CC5YWI5omj5bey5a6M5oiQ6YeP77yM5YaN566X5Ymp5L2Z44CCIn0sICJ0cmFwcyI6IFsi5ZCI5L2c5pe26Ze05Y+W5bmz5Z2H77ya5pWI546H55u45Yqg77yM5LiN5piv5aSp5pWw55u45Yqg5oiW5bmz5Z2H44CCIiwgIuaAu+mHj+iuvjHnrpfliIbmlbDvvJrorr7mnIDlsI/lhazlgI3mlbDog73pgb/lvIDliIbmlbDjgIHlh4/lsJHlh7rplJnjgIIiLCAi5Lit6YCU5Yqg5YWl5b+Y6K6w5omj5bey5a6M5oiQ6YeP77ya5Ymp5L2Z6YeP5b+F6aG75YWI5YeP5Y675YWI5YGa6YOo5YiG44CCIl0sICJzdW0iOiAi5oC76YeP6K6+5pyA5bCP5YWs5YCN5pWw77yM5pWI546HPeaAu+mHj8O35aSp5pWw77yM5ZCI5L2c5pWI546H55u45Yqg77yM5YiG5q615a6M5oiQ6YeP55u45Yqg44CCIiwgInF1aXoiOiBbeyJzIjogIuS4gOmhueW3peeoi+eUsuWNleeLrOWBmumcgDIw5aSp77yM5LmZ5Y2V54us5YGa6ZyAMzDlpKnvvIzkuKTkurrlkIjkvZzpnIDlh6DlpKnvvJ8iLCAibyI6IFsiMTDlpKkiLCAiMTLlpKkiLCAiMTXlpKkiLCAiMjXlpKkiXSwgImEiOiAxLCAidyI6ICLorr7mgLvph4/kuLo2MO+8jOeUsuaViOeOhzPjgIHkuZnmlYjnjocy77yM5ZCI5L2c5pWI546HNe+8jOWQiOS9nOaXtumXtD02MMO3NT0xMuWkqeOAgiJ9LCB7InMiOiAi5LiA6aG55bel56iL55Sy5Y2V54us5YGa6ZyAOOWkqe+8jOeUsuOAgeS5meWQiOS9nOmcgDTlpKnvvIzkuZnljZXni6zlgZrpnIDlh6DlpKnvvJ8iLCAibyI6IFsiNOWkqSIsICI25aSpIiwgIjjlpKkiLCAiMTLlpKkiXSwgImEiOiAyLCAidyI6ICLorr7mgLvph4/kuLo477yM55Sy5pWI546HMe+8jOWQiOS9nOaViOeOh+S4ujjDtzQ9Mu+8jOaJgOS7peS5meaViOeOhz0yLTE9Me+8jOS5meWNleeLrOmcgDjDtzE9OOWkqeOAgiJ9LCB7InMiOiAi5LiA6aG55bel56iL55SxM+WPsOebuOWQjOacuuWZqOWQjOaXtuW3peS9nOmcgDblpKnlrozmiJDvvIzoi6XmlLnkuLoy5Y+w5py65Zmo5bel5L2c77yM6ZyA5Yeg5aSp5a6M5oiQ77yfIiwgIm8iOiBbIjTlpKkiLCAiOOWkqSIsICI55aSpIiwgIjEy5aSpIl0sICJhIjogMiwgInciOiAi5oC75bel5L2c6YeP5Li6M8OXNj0xOOWPsMK35aSp44CC5pS55Li6MuWPsOaXtumcgDE4w7cyPTnlpKnjgILmnLrlmajmlbDkuI7lpKnmlbDmiJDlj43mr5TvvIzmgLvph4/kuI3lj5jjgIIifV19LCB7ImlkIjogIkw0MiIsICJtb2QiOiAi5pWw6YeP5YWz57O7IiwgInRpdGxlIjogIuaOkuWIl+e7hOWQiCIsICJtaW5zIjogMjUsICJyZWFsIjogdHJ1ZSwgImludHJvIjogWyLmjpLliJfkuI7nu4TlkIjnmoTljLrliKvlj6rlnKjpobrluo/vvJrpgInlh7rmnaXov5jopoHmjpLpobrluo/nmoTmmK/mjpLliJfvvIzlj6rpgInkuI3mjpLnmoTmmK/nu4TlkIjjgILku45u5Liq5Lit6YCJbeS4queahOe7hOWQiOaVsOiusOS9nEMobixtKe+8jOaOkuWIl+aVsOiusOS9nFAobixtKT1DKG4sbSnDl20h44CCIiwgIuWIhuexu+eUqOWKoOazleOAgeWIhuatpeeUqOS5mOazleOAguaciemZkOWItuadoeS7tuaXtuS8mOWFiOWuieaOkuWPl+mZkOWFg+e0oO+8m+KAnOiHs+WwkeS4gOS4quKAneexu+mXrumimOW4uOeUqOaAu+aVsOWHj+WOu+KAnOS4gOS4qumDveayoeacieKAneeahOaDheWGte+8jOavlOmAkOexu+aemuS4vuabtOeos+OAgiJdLCAibWV0aG9kIjogWyLlhYjliKTmlq3pobrluo/vvJrkuI7pobrluo/mnInlhbPnlKjmjpLliJfvvIzml6DlhbPnlKjnu4TlkIjjgIIiLCAi5YiG57G755u45Yqg44CB5YiG5q2l55u45LmY77ya5q+P57G75pa55qGI5LqS5LiN6YeN5Y+g5omN6IO955u45Yqg44CCIiwgIueJueauiuWFg+e0oOS8mOWFiO+8muaciemZkOWItueahOS6uuaIluS9jee9ruWFiOWuieaOkuOAgiIsICLoh7PlsJHpl67popjnlKjooaXpm4bvvJrmgLvmlbAt5LiN5ruh6Laz5p2h5Lu255qE5oOF5Ya15pWw44CCIl0sICJleCI6IHsicyI6ICLku4415ZCN5a2m55Sf5Lit6YCJMuWQjeWPguWKoOa0u+WKqO+8jOacieWkmuWwkeenjemAieazle+8nyIsICJvIjogWyI156eNIiwgIjEw56eNIiwgIjIw56eNIiwgIjI156eNIl0sICJhIjogMSwgInciOiAi6YCJ5Lq65LiN5o6S6aG65bqP77yM5piv57uE5ZCI77yaQyg1LDIpPTXDlzTDtzI9MTDnp43jgILpmaTku6Uy5piv5Zug5Li65q+P57uE5Lik5Lq66KKr6YeN5aSN6K6h566X5LqG5Lik5qyh6aG65bqP44CCIn0sICJleDIiOiB7InMiOiAiNeWQjeWtpueUn+aOkuaIkOS4gOaOkueFp+ebuO+8jOacieWkmuWwkeenjeaOkuazle+8nyIsICJvIjogWyIyNeenjSIsICI2MOenjSIsICIxMjDnp40iLCAiMzEyNeenjSJdLCAiYSI6IDIsICJ3IjogIuaOkumYn+S4jumhuuW6j+acieWFs++8muesrOS4gOS9jTXnp43pgInmi6njgIHnrKzkuozkvY0056eN77yM5L6d5qyh6YCS5YeP77yM5YWxNcOXNMOXM8OXMsOXMT0xMjDnp43jgIIifSwgInRyYXBzIjogWyLpgInkuI7mjpLkuI3liIbvvJrpgIky5Lq65piv57uE5ZCIMTDnp43vvIzpgIky5Lq65YaN5YiG5bel5piv5o6S5YiXMjDnp43jgIIiLCAi5YiG57G76YeN5aSN6K6h5pWw77ya55u45Yqg55qE57G75Yir5b+F6aG75LqS5pal77yM5LiN6IO95pyJ6YeN5Y+g44CCIiwgIuiHs+WwkemXrumimOehrOaemuS4vu+8mueUqOaAu+aVsOWHj+ihpembhumAmuW4uOabtOW/q+abtOWHhuOAgiJdLCAic3VtIjogIumhuuW6j+WGs+WumuaOkuWIl+i/mOaYr+e7hOWQiO+8m+WIhuexu+WKoOOAgeWIhuatpeS5mOOAgeWPl+mZkOWFiOaOkuOAgeiHs+WwkeeUqOihpembhuOAgiIsICJxdWl6IjogW3sicyI6ICLku4405pys5Lmm5Lit6YCJMuacrOW5tuaMieWFiOWQjumhuuW6j+mYheivu++8jOacieWkmuWwkeenjeaWueazle+8nyIsICJvIjogWyI256eNIiwgIjjnp40iLCAiMTLnp40iLCAiMTbnp40iXSwgImEiOiAyLCAidyI6ICLlhYjpgInlkI7mjpLvvJpDKDQsMik9NuenjemAieazle+8jOavj+enjeaciTLnp43pmIXor7vpobrluo/vvIzlhbE2w5cyPTEy56eN77yb5Lmf5Y+v55u05o6l566XUCg0LDIpPTTDlzM9MTLjgIIifSwgeyJzIjogIuS7jjPlkI3nlLfnlJ/lkowy5ZCN5aWz55Sf5Lit5ZCE6YCJMeS6uue7hOaIkOWwj+e7hO+8jOacieWkmuWwkeenjemAieazle+8nyIsICJvIjogWyI156eNIiwgIjbnp40iLCAiMTDnp40iLCAiMTLnp40iXSwgImEiOiAxLCAidyI6ICLliIbmraXlrozmiJDvvJrpgInnlLfnlJ8z56eN44CB6YCJ5aWz55SfMuenje+8jOS4pOatpeebuOS5mOW+lzPDlzI9NuenjeOAgiJ9LCB7InMiOiAi5LuONeS6uuS4remAiTPkurrvvIzlhbbkuK3nlLLlv4XpobvlhaXpgInvvIzmnInlpJrlsJHnp43pgInms5XvvJ8iLCAibyI6IFsiM+enjSIsICI256eNIiwgIjEw56eNIiwgIjIw56eNIl0sICJhIjogMSwgInciOiAi55Sy5bey56Gu5a6a5YWl6YCJ77yM5Y+q6ZyA5LuO5YW25L2ZNOS6uuS4reWGjemAiTLkurrvvJpDKDQsMik9NMOXM8O3Mj0256eN44CC5Y+X6ZmQ5YWD57Sg5YWI5Zu65a6a77yM5YaN5aSE55CG5YW25L2Z44CCIn1dfSwgeyJpZCI6ICJMNDMiLCAibW9kIjogIuaVsOmHj+WFs+ezuyIsICJ0aXRsZSI6ICLmpoLnjociLCAibWlucyI6IDI1LCAicmVhbCI6IHRydWUsICJpbnRybyI6IFsi5qaC546HPea7oei2s+adoeS7tueahOaDheWGteaVsMO35oC75oOF5Ya15pWw77yM5YmN5o+Q5piv5q+P56eN5oOF5Ya1562J5Y+v6IO944CC5YWI5pWw5riF5oC75pWw77yM5YaN5pWw5riF55uu5qCH5pWw77yM5Lik6ICF55So5ZCM5LiA56eN6K6h5pWw5Y+j5b6E77yI6YO95oyJ57uE5ZCI5oiW6YO95oyJ5o6S5YiX77yJ5omN5LiN5Lya6ZSZ44CCIiwgIueLrOeri+S6i+S7tuWQjOaXtuWPkeeUn+eUqOS5mOazle+8jOS6kuaWpeS6i+S7tuiHs+WwkeS4gOS4quWPkeeUn+eUqOWKoOazleOAguKAnOiHs+WwkeS4gOS4quKAneS7jeWPr+eUqOihpembhu+8mjHlh4/ljrvigJzkuIDkuKrpg73kuI3lj5HnlJ/igJ3nmoTmpoLnjofjgILmir3lj5bkuI3mlL7lm57ml7bvvIzmr4/mir3kuIDmrKHmgLvmlbDlkoznm67moIfmlbDpg73opoHnm7jlupTlh4/l",
    "sJHjgIIiXSwgIm1ldGhvZCI6IFsi5Z+65pys5byP77ya5qaC546HPeebruagh+aDheWGteaVsMO35oC75oOF5Ya15pWw77yM5Y+j5b6E5LiA6Ie044CCIiwgIueLrOeri+S6i+S7tu+8muWQjOaXtuWPkeeUn+eahOamgueOhz3lkIToh6rmpoLnjofnm7jkuZjjgIIiLCAi6Iez5bCR5LiA5Liq77ya55SoMS3kuIDkuKrpg73kuI3lj5HnlJ/nmoTmpoLnjofjgIIiLCAi5LiN5pS+5Zue5oq95Y+W77ya5q+P5oq95LiA5qyh77yM5YiG5a2Q5YiG5q+N5ZCM5q2l5YeP5bCR44CCIl0sICJleCI6IHsicyI6ICLooovkuK3mnIkz5Liq57qi55CD5ZKMMuS4queZveeQg++8jOmaj+acuuaRuOWHujHkuKrvvIzmkbjliLDnuqLnkIPnmoTmpoLnjofmmK/lpJrlsJHvvJ8iLCAibyI6IFsiMi81IiwgIjEvMiIsICIzLzUiLCAiMy8yIl0sICJhIjogMiwgInciOiAi5oC75oOF5Ya1Neenje+8jOe6oueQgzPnp43vvIzmpoLnjoc9M8O3NT0zLzXjgILmpoLnjoflv4XpobvlnKgw5YiwMeS5i+mXtO+8jDMvMuaYjuaYvuS4jeWPr+iDve+8jOWPr+ebtOaOpeaOkumZpOOAgiJ9LCAiZXgyIjogeyJzIjogIuWQjOaXtuaKm+S4pOaemuWdh+WMgOehrOW4ge+8jOiHs+WwkeS4gOaemuato+mdouacneS4iueahOamgueOh+aYr+WkmuWwke+8nyIsICJvIjogWyIxLzQiLCAiMS8yIiwgIjMvNCIsICIxIl0sICJhIjogMiwgInciOiAi5oC75oOF5Ya1NOenje+8muato+ato+OAgeato+WPjeOAgeWPjeato+OAgeWPjeWPje+8jOWFtuS4reiHs+WwkeS4gOato+aciTPnp43vvIzmpoLnjoc9My8044CC5Lmf5Y+v55So6KGl6ZuG77yaMS3kuKTmnprpg73lj43nmoQxLzQ9My8044CCIn0sICJ0cmFwcyI6IFsi5Y+j5b6E5LiN5LiA6Ie077ya5YiG5a2Q5oyJ57uE5ZCI5pWw44CB5YiG5q+N5oyJ5o6S5YiX5pWw5b+F54S25Ye66ZSZ44CCIiwgIuS4jeaUvuWbnuW/mOiusOWHj+Wwke+8muesrOS6jOasoeaKveWPluaXtuaAu+aVsOW3suWwkeS4gOS4quOAgiIsICLoh7PlsJHpl67popjmvI/mg4XlhrXvvJrmraPlj43kuI7lj43mraPmmK/kuKTnp43kuI3lkIzmg4XlhrXvvIzkuI3og73lkIjlubbjgIIiXSwgInN1bSI6ICLmpoLnjoc955uu5qCH5pWww7fmgLvmlbDvvJvni6znq4vnm7jkuZjvvIzoh7PlsJHnlKjooaXpm4bvvIzkuI3mlL7lm57lkIzmraXlh4/lsJHjgIIiLCAicXVpeiI6IFt7InMiOiAi5o635LiA5p6a5Z2H5YyA6aqw5a2Q77yM54K55pWw5Li65YG25pWw55qE5qaC546H5piv5aSa5bCR77yfIiwgIm8iOiBbIjEvMyIsICIxLzIiLCAiMi8zIiwgIjUvNiJdLCAiYSI6IDEsICJ3IjogIuWBtuaVsOeCueaciTLjgIE044CBNuWFsTPnp43vvIzmgLvmg4XlhrU256eN77yM5qaC546HPTPDtzY9MS8y44CCIn0sIHsicyI6ICLku44x5YiwMTDnmoTmlbTmlbDkuK3pmo/mnLrmir3kuIDkuKrvvIzmir3liLDotKjmlbDnmoTmpoLnjofmmK/lpJrlsJHvvJ8iLCAibyI6IFsiMy8xMCIsICIyLzUiLCAiMS8yIiwgIjMvNSJdLCAiYSI6IDEsICJ3IjogIjHliLAxMOS4reeahOi0qOaVsOaYrzLjgIEz44CBNeOAgTflhbE05Liq77yIMeS4jeaYr+i0qOaVsO+8ie+8jOamgueOhz00w7cxMD0yLzXjgIIifSwgeyJzIjogIuiii+S4reaciTPkuKrnuqLnkIPlkowy5Liq55m955CD77yM5LiN5pS+5Zue5Zyw6L+e5pG4MuS4qu+8jOS4pOS4qumDveaYr+e6oueQg+eahOamgueOh+aYr+WkmuWwke+8nyIsICJvIjogWyI5LzI1IiwgIjMvMTAiLCAiMi81IiwgIjMvNSJdLCAiYSI6IDEsICJ3IjogIuesrOS4gOasoeaRuOe6ouamgueOhzMvNe+8jOaRuOi1sOS4gOS4que6oueQg+WQjuWJqTLnuqIy55m977yM56ys5LqM5qyh5pG457qi5qaC546HMi80PTEvMuOAguS4pOiAheebuOS5mOW+lzMvNcOXMS8yPTMvMTDjgIIifV19LCB7ImlkIjogIkw0NCIsICJtb2QiOiAi5pWw6YeP5YWz57O7IiwgInRpdGxlIjogIuWHoOS9lSIsICJtaW5zIjogMjUsICJyZWFsIjogdHJ1ZSwgImludHJvIjogWyLlh6DkvZXpopjlhYjorqTmuIXmsYLnmoTmmK/lkajplb/jgIHpnaLnp6/ov5jmmK/kvZPnp6/vvIzljZXkvY3pmo/kuYvkuI3lkIzjgILluLjnlKjlhazlvI/vvJrplb/mlrnlvaLpnaLnp6896ZW/w5flrr3vvIzmraPmlrnlvaI96L656ZW/wrLvvIzkuInop5LlvaI95bqVw5fpq5jDtzLvvIzmoq/lvaI9KOS4iuW6lSvkuIvlupUpw5fpq5jDtzLvvIzlnIbpnaLnp689z4BywrLjgIHlkajplb89Ms+AcuOAgiIsICLovrnplb/mianlpKdr5YCN77yM5ZGo6ZW/5omp5aSna+WAje+8jOmdouenr+aJqeWkp2vCsuWAje+8jOS9k+enr+aJqeWkp2vCs+WAjeOAguWLvuiCoeWumueQhuWPqumAgueUqOS6juebtOinkuS4ieinkuW9ou+8jDMtNC0144CBNS0xMi0xM+OAgTYtOC0xMOaYr+mrmOmikeWLvuiCoeaVsO+8jOingeWIsOWPr+ebtOaOpeeUqOOAgiJdLCAibWV0aG9kIjogWyLlhYjliIbmuIXlkajplb8v6Z2i56evL+S9k+enr++8jOWFrOW8j+S4juWNleS9jeWvueW6lOOAgiIsICLkuInop5LlvaLjgIHmoq/lvaLpnaLnp6/liKvmvI/pmaTku6Uy44CCIiwgIuebuOS8vOaUvuWkp++8mumVv+W6psOXa+OAgemdouenr8OXa8Ky44CB5L2T56evw5drwrPjgIIiLCAi55u06KeS5LiJ6KeS5b2i55So5Yu+6IKh5a6a55CG77yM54mi6K6wMy00LTXnrYnli77ogqHmlbDjgIIiXSwgImV4IjogeyJzIjogIuS4gOS4qumVv+aWueW9oumVvzjljpjnsbPjgIHlrr015Y6Y57Gz77yM6Z2i56ev5piv5aSa5bCR77yfIiwgIm8iOiBbIjEz5bmz5pa55Y6Y57GzIiwgIjI25bmz5pa55Y6Y57GzIiwgIjQw5bmz5pa55Y6Y57GzIiwgIjgw5bmz5pa55Y6Y57GzIl0sICJhIjogMiwgInciOiAi6Z2i56evPemVv8OX5a69PTjDlzU9NDDlubPmlrnljpjnsbPjgIIyNuaYr+WRqOmVv++8iDLDlyg4KzUp77yJ77yMMTPmmK/plb/lrr3kuYvlkozvvIzpg73kuI3mmK/pnaLnp6/jgIIifSwgImV4MiI6IHsicyI6ICLkuIDkuKrlnIbnmoTljYrlvoTkuLoz5Y6Y57Gz77yM6Z2i56ev5piv5aSa5bCR77yfIiwgIm8iOiBbIjbPgOW5s+aWueWOmOexsyIsICI5z4DlubPmlrnljpjnsbMiLCAiMTLPgOW5s+aWueWOmOexsyIsICIxOM+A5bmz5pa55Y6Y57GzIl0sICJhIjogMSwgInciOiAi5ZyG6Z2i56evPc+AcsKyPc+Aw5czwrI9Oc+A5bmz5pa55Y6Y57Gz44CCNs+A5piv5ZGo6ZW/Ms+Acu+8jOS4jeimgeaKiumdouenr+S4juWRqOmVv+WFrOW8j+a3t+eUqOOAgiJ9LCAidHJhcHMiOiBbIuWRqOmVv+mdouenr+a3t+a3hu+8muWFiOeci+mXrumimOmXruS7gOS5iO+8jOWGjemAieWFrOW8j+OAgiIsICLnm7TlvoTlvZPljYrlvoTvvJrpopjnm67nu5nnm7TlvoTml7blhYjpmaTku6Uy5YaN5Luj5YWl44CCIiwgIumdouenr+aUvuWkp+WAjeaVsO+8mui+uemVv+WPmDLlgI3pnaLnp6/lj5g05YCN77yM5LiN5pivMuWAjeOAgiJdLCAic3VtIjogIuWIhua4heWRqOmVv+mdouenr+S9k+enr++8m+S4ieinkuW9ouair+W9oumZpOS7pTLvvIzlnIbpnaLnp6/PgHLCsu+8jOaUvuWkp+WAjeaVsOmdouenr+W5s+aWueOAgiIsICJxdWl6IjogW3sicyI6ICLkuIDkuKrnm7Top5LkuInop5LlvaLnmoTkuKTmnaHnm7Top5LovrnliIbliKvkuLoz5Y6Y57Gz5ZKMNOWOmOexs++8jOWug+eahOWRqOmVv+aYr+WkmuWwke+8nyIsICJvIjogWyI35Y6Y57GzIiwgIjEy5Y6Y57GzIiwgIjE05Y6Y57GzIiwgIjI05Y6Y57GzIl0sICJhIjogMSwgInciOiAi55Sx5Yu+6IKh5a6a55CG77yM5pac6L65PeKImigzwrIrNMKyKT015Y6Y57Gz44CC5ZGo6ZW/PTMrNCs1PTEy5Y6Y57Gz44CCIn0sIHsicyI6ICLkuIDkuKrmraPmlrnlvaLovrnplb/kuLo25Y6Y57Gz77yM6Z2i56ev5piv5aSa5bCR77yfIiwgIm8iOiBbIjEy5bmz5pa55Y6Y57GzIiwgIjI05bmz5pa55Y6Y57GzIiwgIjM25bmz5pa55Y6Y57GzIiwgIjcy5bmz5pa55Y6Y57GzIl0sICJhIjogMiwgInciOiAi6Z2i56evPei+uemVv8KyPTbDlzY9MzblubPmlrnljpjnsbPjgIIyNOaYr+WRqOmVvzTDlzbvvIzkuI3opoHmt7fmt4bjgIIifSwgeyJzIjogIuS4gOS4quair+W9oueahOS4iuW6leS4ujTljpjnsbPjgIHkuIvlupXkuLo45Y6Y57Gz44CB6auY5Li6NeWOmOexs++8jOmdouenr+aYr+WkmuWwke+8nyIsICJvIjogWyIzMOW5s+aWueWOmOexsyIsICI0MOW5s+aWueWOmOexsyIsICI2MOW5s+aWueWOmOexsyIsICIxN+W5s+aWueWOmOexsyJdLCAiYSI6IDAsICJ3IjogIumdouenrz0o5LiK5bqVK+S4i+W6lSnDl+mrmMO3Mj0oNCs4KcOXNcO3Mj0zMOW5s+aWueWOmOexs+OAguW/mOiusOmZpOS7pTLkvJrlvpfliLA2MO+8jOaYr+W4uOingemUmeivr+OAgiJ9XX0sIHsiaWQiOiAiTDQ1IiwgIm1vZCI6ICLmlbDph4/lhbPns7siLCAidGl0bGUiOiAi5pWw5YiXIiwgIm1pbnMiOiAyNSwgInJlYWwiOiB0cnVlLCAiaW50cm8iOiBbIuaVsOWIl+mimOWFiOeci+ebuOmCu+mhueeahOW3ruS4juavlO+8muW3ruebuOetieaYr+etieW3ruaVsOWIl++8jOavlOebuOetieaYr+etieavlOaVsOWIl++8m+W3ruacrOi6q+aIkOinhOW+i+aXtu+8jOeci+S6jOe6p+W3ruOAguW5s+aWueaVsOOAgeeri+aWueaVsOOAgei0qOaVsOWIl+S5n+aYr+W4uOWuou+8jDHjgIE044CBOeOAgTE244CBMjXopoHkuIDnnLzorqTlh7rjgIIiLCAi6YCS5o6o5pWw5YiX55yL5YmN6aG55aaC5L2V5b6X5Yiw5ZCO6aG577yM5bi46KeB55qE5piv5YmN5Lik6aG555u45Yqg5b6X56ys5LiJ6aG544CC5YGa6aKY6aG65bqP77ya5YWI5p+l5beu44CB5YaN5p+l5q+U44CB5YaN5p+l5bmz5pa556uL5pa544CB5pyA5ZCO5p+l6YCS5o6o77yM6YCQ6aG56aqM6K+B5YWo6YOo5bey55+l6aG577yM56ym5ZCI5omA5pyJ6aG555qE6KeE5b6L5omN5oiQ56uL44CCIl0sICJtZXRob2QiOiBbIuWFiOeul+ebuOmCu+W3ru+8muW3ruaBkuWumuS4uuetieW3ru+8jOW3ruaIkOetieW3rueci+S6jOe6p+W3ruOAgiIsICLlho3nrpfnm7jpgrvmr5TvvJrmr5TmgZLlrprkuLrnrYnmr5TmlbDliJfjgIIiLCAi6K6k54m55q6K5YiX77ya5bmz5pa55pWw44CB56uL5pa55pWw44CB6LSo5pWw44CB5aWH5YG25Lqk5pu/44CCIiwgIumAkuaOqOmqjOivge+8muinhOW+i+W/hemhu+Wvueavj+S4gOS4quW3suefpemhuemDveaIkOeri+OAgiJdLCAiZXgiOiB7InMiOiAi5pWw5YiXMu+8jDXvvIw477yMMTHvvIzigKbnmoTkuIvkuIDpobnmmK/lpJrlsJHvvJ8iLCAibyI6IFsiMTIiLCAiMTMiLCAiMTQiLCAiMTUiXSwgImEiOiAyLCAidyI6ICLnm7jpgrvlt67pg73mmK8z77yM5piv562J5beu5pWw5YiX77yM5LiL5LiA6aG5PTExKzM9MTTjgIIifSwgImV4MiI6IHsicyI6ICLmlbDliJcz77yMNu+8jDEy77yMMjTvvIzigKbnmoTkuIvkuIDpobnmmK/lpJrlsJHvvJ8iLCAibyI6IFsiMzAiLCAiMzYiLCAiNDgiLCAiNzIiXSwgImEiOiAyLCAidyI6ICLnm7jpgrvmr5Tpg73mmK8y77yM5piv562J5q+U5pWw5YiX77yM5LiL5LiA6aG5PTI0w5cyPTQ444CC5LiN6KaB6K+v55yL5oiQ5beu5Zyo57+75YCN5ZCO5Y675Yqg5beu77yM57uT5p6c55u45ZCM5L2G6KeE5b6L6KGo6L+w5LiN5ZCM77yM5pys6aKY5Lik5rOV5LiA6Ie044CCIn0sICJ0cmFwcyI6IFsi5Y+q55yL5YmN5Lik6aG55bCx5a6a6KeE5b6L77ya5b+F6aG755So5YWo6YOo5bey55+l6aG56aqM6K+B44CCIiwgIuW3ruS4juavlOa3t+eci++8muWFiOeul+W3ruWGjeeul+avlO+8jOmhuuW6j+WbuuWumuS4jea8j+ajgOOAgiIsICLlubPmlrnmlbDorqTkuI3lh7rvvJox44CBNOOAgTnjgIExNuOAgTI144CBMzbopoHnhp/orrDjgIIiXSwgInN1bSI6ICLlhYjlt67lkI7mr5Tlho3nibnmrorliJfvvJvop4Tlvovpobvpqozor4Hmr4/kuIDpobnvvIzkuoznuqflt67kuI7pgJLmjqjmmK/ov5vpmLblhaXlj6PjgIIiLCAicXVpeiI6IFt7InMiOiAi5pWw5YiXMe+8jDTvvIw577yMMTbvvIzigKbnmoTkuIvkuIDpobnmmK/lpJrlsJHvvJ8iLCAibyI6IFsiMjAiLCAiMjQiLCAiMjUiLCAiMzYiXSwgImEiOiAyLCAidyI6ICLlkITpobnkvp3mrKHmmK8xwrLjgIEywrLjgIEzwrLjgIE0wrLvvIzkuIvkuIDpobnmmK81wrI9MjXjgIIifSwgeyJz",
    "IjogIuaVsOWIlzLvvIwz77yMNe+8jDjvvIwxM++8jOKApueahOS4i+S4gOmhueaYr+WkmuWwke+8nyIsICJvIjogWyIxOCIsICIyMCIsICIyMSIsICIyNiJdLCAiYSI6IDIsICJ3IjogIuS7juesrOS4iemhuei1t++8jOavj+mhueetieS6juWJjeS4pOmhueS5i+WSjO+8mjIrMz0144CBMys1PTjjgIE1Kzg9MTPvvIzmiYDku6XkuIvkuIDpobk9OCsxMz0yMeOAgiJ9LCB7InMiOiAi5pWw5YiXMTAw77yMOTDvvIw4Me+8jDcz77yM4oCm55qE5LiL5LiA6aG55piv5aSa5bCR77yfIiwgIm8iOiBbIjY0IiwgIjY1IiwgIjY2IiwgIjY3Il0sICJhIjogMiwgInciOiAi55u46YK75beu5L6d5qyh5Li6LTEw44CBLTnjgIEtOO+8jOW3ruavj+asoeWinuWKoDHvvIzkuIvkuIDlt67kuLotN++8jOaJgOS7peS4i+S4gOmhuT03My03PTY244CC6L+Z5piv5LqM57qn5beu6KeE5b6L44CCIn1dfSwgeyJpZCI6ICJMNDYiLCAibW9kIjogIuaVsOmHj+WFs+ezuyIsICJ0aXRsZSI6ICLmtZPluqblubTpvoTlkajmnJ8iLCAibWlucyI6IDI1LCAicmVhbCI6IHRydWUsICJpbnRybyI6IFsi5rWT5bqmPea6tui0qMO35rq25ray77yM5rq25rayPea6tui0qCvmurbliYLjgILmt7flkIjpl67popjmipPkvY/murbotKjmgLvph4/kuI3lj5jvvJrlkITpg6jliIbmurbotKjnm7jliqDvvIzpmaTku6XmurbmtrLmgLvotKjph4/jgILliqDmsLTnqIDph4rml7bmurbotKjkuI3lj5jvvIzliqDnm5Dml7bmurbliYLkuI3lj5jvvIzlhYjorqTmuIXkuI3lj5jph4/jgIIiLCAi5bm06b6E6Zeu6aKY5Lit5bm06b6E5beu5rC46L+c5LiN5Y+Y77yM5YCN5pWw5YWz57O76ZqP5pe26Ze05pS55Y+Y44CC5ZGo5pyf6Zeu6aKY55So5L2Z5pWw5a6a5L2N77ya5oC75aSp5pWw6Zmk5Lul5ZGo5pyf77yM5L2Z5pWw5piv5Yeg5bCx5b6A5ZCO5pWw5Yeg5aSp77yM5L2Z5pWw5Li6MOaXtuWbnuWIsOi1t+eCuemCo+WkqeOAgiJdLCAibWV0aG9kIjogWyLmtZPluqY95rq26LSow7fmurbmtrLvvJvmt7flkIjml7bmurbotKjnm7jliqDjgIHmurbmtrLnm7jliqDjgIIiLCAi56iA6YeK5rq26LSo5LiN5Y+Y77yM5Yqg55uQ5rq25YmC5LiN5Y+Y77yM5YWI5om+5LiN5Y+Y6YeP44CCIiwgIuW5tOm+hOW3ruaBkuWumu+8muiuvuS7iuW5tOW5tOm+hO+8jOeUqOW3ruaIluWAjeaVsOWIl+aWueeoi+OAgiIsICLlkajmnJ/nlKjkvZnmlbDvvJrkvZnlh6DlvoDlkI7mlbDlh6DvvIzkvZkw5Zue5Y6f54K544CCIl0sICJleCI6IHsicyI6ICLlsIYxMDDlhYvmtZPluqbkuLoxMCXnmoTnm5DmsLTkuI4xMDDlhYvmtZPluqbkuLoyMCXnmoTnm5DmsLTmt7flkIjvvIzmt7flkIjlkI7mtZPluqbmmK/lpJrlsJHvvJ8iLCAibyI6IFsiMTIlIiwgIjE1JSIsICIxOCUiLCAiMzAlIl0sICJhIjogMSwgInciOiAi5rq26LSo5YWxMTAww5cxMCUrMTAww5cyMCU9MTArMjA9MzDlhYvvvIzmurbmtrLlhbEyMDDlhYvvvIzmtZPluqY9MzDDtzIwMD0xNSXjgILkuKTmurbmtrLnrYnotKjph4/ml7bmtZPluqbkuLrlubPlnYflgLzvvIzkvYbkuIDoiKzmg4XlhrXkuI3og73nm7TmjqXlubPlnYfjgIIifSwgImV4MiI6IHsicyI6ICLniLbkurLku4rlubQ0MOWyge+8jOWEv+WtkOS7iuW5tDEw5bKB77yMMTDlubTlkI7niLbkurLlubTpvoTmmK/lhL/lrZDlubTpvoTnmoTlh6DlgI3vvJ8iLCAibyI6IFsiMuWAjSIsICIyLjXlgI0iLCAiM+WAjSIsICI05YCNIl0sICJhIjogMSwgInciOiAiMTDlubTlkI7niLbkurI1MOWygeOAgeWEv+WtkDIw5bKB77yMNTDDtzIwPTIuNeWAjeOAguW5tOm+hOW3rjMw5bKB5LiN5Y+Y77yM5L2G5YCN5pWw5LuO5LuK5bm055qENOWAjemZjeWIsDIuNeWAjeOAgiJ9LCAidHJhcHMiOiBbIua1k+W6puebtOaOpeW5s+Wdh++8muWPquacieetiei0qOmHj+a3t+WQiOaXtuaJjeaIkOeri+OAgiIsICLmurbmtrLkuI7murbliYLmt7fmt4bvvJrliIbmr43mmK/murbmtrLmgLvotKjph4/vvIzkuI3mmK/msLTph4/jgIIiLCAi5ZGo5pyf5L2Z5pWw5pWw6ZSZ77ya5L2Z5pWw5Li6MOWvueW6lOi1t+eCueaXpe+8jOS4jeaYr+W+gOWQjuS4gOWkqeOAgiJdLCAic3VtIjogIua1k+W6puaKk+a6tui0qOWuiOaBku+8jOW5tOm+hOaKk+W3ruS4jeWPmO+8jOWRqOacn+aKk+S9meaVsOWumuS9jeOAgiIsICJxdWl6IjogW3sicyI6ICIyMDDlhYvmtZPluqbkuLoxNSXnmoTnm5DmsLTkuK3lkKvnm5DlpJrlsJHlhYvvvJ8iLCAibyI6IFsiMTXlhYsiLCAiMjDlhYsiLCAiMzDlhYsiLCAiNDXlhYsiXSwgImEiOiAyLCAidyI6ICLlkKvnm5A95rq25rayw5fmtZPluqY9MjAww5cxNSU9MzDlhYvjgIIifSwgeyJzIjogIuS7iuWkqeaYr+aYn+acn+S4ie+8jDEwMOWkqeWQjuaYr+aYn+acn+WHoO+8nyIsICJvIjogWyLmmJ/mnJ/lm5siLCAi5pif5pyf5LqUIiwgIuaYn+acn+WFrSIsICLmmJ/mnJ/ml6UiXSwgImEiOiAxLCAidyI6ICIxMDDDtzc9MTTkvZky77yM5b6A5ZCO5pWwMuWkqe+8muaYn+acn+Wbm+OAgeaYn+acn+S6lO+8jOaJgOS7pTEwMOWkqeWQjuaYr+aYn+acn+S6lOOAgiJ9LCB7InMiOiAi5q+N5Lqy5LuK5bm0MzblsoHvvIzlpbPlhL/ku4rlubQxMuWyge+8jOWHoOW5tOWJjeavjeS6suW5tOm+hOaYr+Wls+WEv+W5tOm+hOeahDTlgI3vvJ8iLCAibyI6IFsiMuW5tOWJjSIsICI05bm05YmNIiwgIjblubTliY0iLCAiOOW5tOWJjSJdLCAiYSI6IDEsICJ3IjogIuiuvnjlubTliY3vvJozNi14PTTDlygxMi14Ke+8jOWxleW8gOW+lzM2LXg9NDgtNHjvvIzop6PlvpczeD0xMu+8jHg9NOOAgumqjOivge+8mjTlubTliY3mr43kurIzMuWygeOAgeWls+WEvzjlsoHvvIzmraPlpb005YCN44CCIn1dfSwgeyJpZCI6ICJMNDciLCAibW9kIjogIuaVsOmHj+WFs+ezuyIsICJ0aXRsZSI6ICLmnIDlgLznu5/nrbnlrrnmlqUiLCAibWlucyI6IDI1LCAicmVhbCI6IHRydWUsICJpbnRybyI6IFsi5a655pal5Y6f55CG5aSE55CG6YeN5Y+g6K6h5pWw77ya5Lik57G75LmL5ZKM5YeP5Y675Lik6ICF6YO95Y2g55qE6YOo5YiG77yM562J5LqO5oC75pWw44CC55Sx5q2k5Y+v5rGC4oCc6Iez5bCR5Lik6ICF6YO94oCd55qE5pyA5bCP5YC877yaQStCLeaAu+aVsO+8jOiLpeS4uui0n+WImeacgOWwj+S4ujDjgIIiLCAi5pyA5YC86Zeu6aKY5bi455So5p6B56uv5oCd57u077ya5ZKM5LiA5a6a5pe25Lik5pWw6LaK5o6l6L+R5LmY56ev6LaK5aSn77yb5oq95bGJ5Y6f55CG5L+d6K+B4oCc6Iez5bCR5Yeg5Liq55u45ZCM4oCd5pe277yM5oq95Y+W5pWwPeexu+WIq+aVsMOXKOS/neivgeaVsC0xKSsx44CC57uf56255a6J5o6S5YWI5YGa6IO95bm26KGM5oiW6ICX5pe26ZW/55qE546v6IqC77yM5YeP5bCR562J5b6F44CCIl0sICJtZXRob2QiOiBbIuWuueaWpe+8mkErQi3kuKTogIXpg7095oC75pWw77yM6YO955qE5pyA5bCP5YC8PW1heCgwLEErQi3mgLvmlbAp44CCIiwgIuWSjOWumuenr+acgOWkp++8muS4pOaVsOebuOetieaIluacgOaOpei/keaXtuS5mOenr+acgOWkp+OAgiIsICLmir3lsYnljp/nkIbvvJrkv53or4Fr5Liq5ZCM57G76ZyA5oq957G75Yir5pWww5coay0xKSsx5Liq44CCIiwgIue7n+etue+8muW5tuihjOeOr+iKguWQjOaXtui/m+ihjO+8jOaAu+aXtumXtOeci+acgOmVv+mTvuOAgiJdLCAiZXgiOiB7InMiOiAi5p+Q54+tNTDkurrvvIzkvJroi7Hor63nmoQzMOS6uuOAgeS8muazleivreeahDI15Lq677yM5Lik56eN6K+t6KiA6YO95Lya55qE6Iez5bCR5pyJ5aSa5bCR5Lq677yfIiwgIm8iOiBbIjDkuroiLCAiNeS6uiIsICIyNeS6uiIsICIzMOS6uiJdLCAiYSI6IDEsICJ3IjogIueUseWuueaWpe+8jOmDveS8muS6uuaVsD0zMCsyNS3kvJroh7PlsJHkuIDnp43kurrmlbDjgILkvJroh7PlsJHkuIDnp43mnIDlpJo1MOS6uu+8jOaJgOS7pemDveS8muiHs+WwkTMwKzI1LTUwPTXkurrjgIIifSwgImV4MiI6IHsicyI6ICLmir3lsYnkuK3mnInnuqLjgIHpu4TjgIHok53jgIHnu7/lm5vnp43popzoibLnmoToopzlrZDvvIjmlbDph4/lhYXotrPvvInvvIzoh7PlsJHmir3lh6Dlj6rmiY3og73kv53or4HmnIky5Y+q5ZCM6Imy77yfIiwgIm8iOiBbIjLlj6oiLCAiNOWPqiIsICI15Y+qIiwgIjjlj6oiXSwgImEiOiAyLCAidyI6ICLmnIDlnY/mg4XlhrXlhYjmir3liLA056eN6aKc6Imy5ZCEMeWPqu+8jOWFsTTlj6rku43ml6DlkIzoibLvvJvlho3mir0x5Y+q5b+F54S25LiO5bey5pyJ5p+Q5Y+q5ZCM6Imy44CC5omA5Lul6Iez5bCR5oq9NeWPqu+8jOWNs+exu+WIq+aVsCsx44CCIn0sICJ0cmFwcyI6IFsi5a655pal5ryP5YeP6YeN5Y+g77ya5Lik6ICF6YO955qE5Lq66KKr5pWw5LqG5Lik5qyh77yM5b+F6aG75YeP5LiA5qyh44CCIiwgIuacgOWdj+aDheWGteaDs+S4jeWFqO+8muS/neivgeexu+mXrumimOWFiOaehOmAoOacgOS4jeWIqeaDheW9ouOAgiIsICLlkozlrprnp6/mnIDlpKfor6/liKTvvJrkuKTmlbDotormjqXov5HkuZjnp6/otorlpKfvvIznm7jnrYnml7bmnIDlpKfjgIIiXSwgInN1bSI6ICLlrrnmlqXlh4/ph43lj6DvvIzmnIDlgLzmg7PmnoHnq6/vvIzmir3lsYnnnIvmnIDlnY/vvIznu5/nrbnnnIvmnIDplb/pk77jgIIiLCAicXVpeiI6IFt7InMiOiAi5p+Q54+tNDDkurrvvIzllpzmrKLmlbDlrabnmoQyOOS6uuOAgeWWnOasouivreaWh+eahDI15Lq677yM5Lik56eN6YO95Zac5qyi55qE6Iez5bCR5pyJ5aSa5bCR5Lq677yfIiwgIm8iOiBbIjPkuroiLCAiMTPkuroiLCAiMjXkuroiLCAiMjjkuroiXSwgImEiOiAxLCAidyI6ICLpg73kvJroh7PlsJEyOCsyNS00MD0xM+S6uuOAguiLpeS4pOenjemDveWWnOasouWwkeS6jjEz5Lq677yM5Lik57G75Lq65pWw5LmL5ZKM5bCG6LaF6L+H5YWo54+t5Lq65pWw77yM5peg5rOV5a6J5o6S44CCIn0sIHsicyI6ICLkuKTkuKrmraPmlbDnmoTlkozkuLoyMO+8jOWug+S7rOeahOS5mOenr+acgOWkp+aYr+WkmuWwke+8nyIsICJvIjogWyI3NSIsICI5NiIsICIxMDAiLCAiNDAwIl0sICJhIjogMiwgInciOiAi5ZKM5LiA5a6a5pe25Lik5pWw55u4562J5LmY56ev5pyA5aSn77yM5Y2zMTDDlzEwPTEwMOOAguS+i+WmgjnDlzExPTk544CBNcOXMTU9NzXvvIzpg73lsI/kuo4xMDDjgIIifSwgeyJzIjogIueDp+S4gOWjtuawtOmcgDEw5YiG6ZKf77yM5rSX6Iy25p2v6ZyAMuWIhumSn++8jOazoeiMtumcgDHliIbpkp/vvIjpobvmsLTng6flvIDlkI7vvInvvIzlkIjnkIblronmjpLmnIDlsJHpnIDlh6DliIbpkp/llp3liLDojLbvvJ8iLCAibyI6IFsiMTDliIbpkp8iLCAiMTHliIbpkp8iLCAiMTLliIbpkp8iLCAiMTPliIbpkp8iXSwgImEiOiAxLCAidyI6ICLng6fmsLTnmoQxMOWIhumSn+WGheWQjOaXtua0l+iMtuadr++8iDLliIbpkp/vvInvvIzmsLTlvIDlkI7ms6HojLYx5YiG6ZKf77yM5oC75pe26Ze0PTEwKzE9MTHliIbpkp/jgILog73lubbooYznmoTnjq/oioLkuI3opoHkuLLooYznrYnlvoXjgIIifV19LCB7ImlkIjogIkw0OCIsICJtb2QiOiAi6LWE5paZ5YiG5p6QIiwgInRpdGxlIjogIuWinumVv+eOhyIsICJtaW5zIjogMjUsICJyZWFsIjogdHJ1ZSwgImludHJvIjogWyLlop7plb/njoc95aKe6ZW/6YePw7fln7rmnJ/ph4/vvIznjrDmnJ/ph4895Z+65pyf6YePw5coMSvlop7plb/njocp44CC6LWE5paZ5YiG5p6Q6YeM5pyA6YeN6KaB55qE5piv6K6k5riF6LCB5piv5Z+65pyf77ya5ZCM5q+U55yL5Y675bm05ZCM5pyf77yM546v5q+U55yL5LiK5LiA5pyf77yM6aKY55uu6Zeu5LuA5LmI5bCx5Lul5LuA5LmI5Li65Z+65YeG44CCIiwgIuS4i+mZjeeOh+WQjOeQhu+8jOeOsOacnz3ln7rmnJ/DlygxLeS4i+mZjeeOhynjgILlpJrlubTov57nu63lop7plb/nlKjkuZjms5XlpI3lkIjvvIzkuI3og73miorlkITlubTlop7plb/njofnm7jliqDvvJvkuKTlubTlkITmtqgxMCXvvIzntK/orqHmtqgyMSXogIzpnZ4yMCXjgIIiXSwgIm1ldGhvZCI6IFsi5aKe6ZW/546HPeWinumVv+mHj8O35Z+65pyf6YeP77yM5YiG5q+N5rC46L+c5piv5Z+65pyf44CCIiwgIueOsOacnz3ln7rmnJ/DlygxK+WinumVv+eOhynvvIzkuIvpmY3liJnkuZgoMS3kuIvp",
    "mY3njocp44CCIiwgIuWQjOavlOWfuuacn+aYr+WOu+W5tOWQjOacn++8jOeOr+avlOWfuuacn+aYr+S4iuS4gOacn+OAgiIsICLov57nu63lop7plb/lpI3lkIjnm7jkuZjvvJooMStyMSkoMStyMiktMeS4uue0r+iuoeWinumVv+eOh+OAgiJdLCAiZXgiOiB7InMiOiAi5p+Q5Lqn5ZOB5Lqn6YeP55SxMTAw5ZCo5aKe5Yqg5YiwMTIw5ZCo77yM5aKe6ZW/546H5piv5aSa5bCR77yfIiwgIm8iOiBbIjE2LjclIiwgIjIwJSIsICIyNSUiLCAiMTIwJSJdLCAiYSI6IDEsICJ3IjogIuWinumVv+mHjz0yMOWQqO+8jOWfuuacn+mHjz0xMDDlkKjvvIzlop7plb/njoc9MjDDtzEwMD0yMCXjgILoi6Xor6/pmaTku6XnjrDmnJ8xMjDkvJrlvpfliLAxNi43Je+8jOWIhuavjeW/hemhu+aYr+Wfuuacn+OAgiJ9LCAiZXgyIjogeyJzIjogIuafkOW4guWOu+W5tOS6uuWPozIwMOS4h+S6uu+8jOS7iuW5tOWinumVvzE1Je+8jOS7iuW5tOS6uuWPo+aYr+WkmuWwkeS4h+S6uu+8nyIsICJvIjogWyIyMTXkuIfkuroiLCAiMjIw5LiH5Lq6IiwgIjIzMOS4h+S6uiIsICIzMDDkuIfkuroiXSwgImEiOiAyLCAidyI6ICLku4rlubTkurrlj6M9MjAww5coMSsxNSUpPTIwMMOXMS4xNT0yMzDkuIfkurrjgILlop7plb/ph4/kuLozMOS4h+S6uuOAgiJ9LCAidHJhcHMiOiBbIuWIhuavjeeUqOeOsOacn++8muWinumVv+eOh+awuOi/nOmZpOS7peWfuuacn+mHj+OAgiIsICLlkIzmr5Tnjq/mr5Tmt7fmt4bvvJrlhYjnoa7orqTmr5TovoPln7rlh4bmmK/lk6rkuIDmnJ/jgIIiLCAi5aKe6ZW/546H55u45Yqg77ya6L+e57ut5aKe6ZW/6KaB5aSN5ZCI55u45LmY77yM5LiN6IO955u45Yqg44CCIl0sICJzdW0iOiAi5aKe6ZW/546HPeWinumVv+mHj8O35Z+65pyf77yb546w5pyfPeWfuuacn8OXKDErcinvvIzov57nu63lop7plb/lpI3lkIjnrpfjgIIiLCAicXVpeiI6IFt7InMiOiAi5p+Q5LyB5Lia5Yip5ram55SxODDkuIflhYPlop7liqDliLAxMDDkuIflhYPvvIzlop7plb/njofmmK/lpJrlsJHvvJ8iLCAibyI6IFsiMjAlIiwgIjI1JSIsICI4MCUiLCAiMTI1JSJdLCAiYSI6IDEsICJ3IjogIuWinumVv+mHjz0yMOS4h+WFg++8jOWfuuacnz04MOS4h+WFg++8jOWinumVv+eOhz0yMMO3ODA9MjUl44CCIn0sIHsicyI6ICLmn5DllYblk4HplIDph4/nlLEyMDDku7bkuIvpmY3liLAxNzDku7bvvIzkuIvpmY3njofmmK/lpJrlsJHvvJ8iLCAibyI6IFsiMTUlIiwgIjE3LjYlIiwgIjMwJSIsICI4NSUiXSwgImEiOiAwLCAidyI6ICLkuIvpmY3ph489MzDku7bvvIzln7rmnJ89MjAw5Lu277yM5LiL6ZmN546HPTMww7cyMDA9MTUl44CCIn0sIHsicyI6ICLmn5DmjIfmoIfov57nu63kuKTlubTmr4/lubTlop7plb8xMCXvvIzkuKTlubTntK/orqHlop7plb/njofmmK/lpJrlsJHvvJ8iLCAibyI6IFsiMTAlIiwgIjIwJSIsICIyMSUiLCAiMTIxJSJdLCAiYSI6IDIsICJ3IjogIue0r+iuoeWAjeaVsD0xLjHDlzEuMT0xLjIx77yM57Sv6K6h5aKe6ZW/546HPTEuMjEtMT0yMSXjgILnrKzkuozlubTnmoQxMCXku6XnrKzkuIDlubTlop7plb/lkI7nmoTph4/kuLrln7rmnJ/vvIzmiYDku6XlpJrlh7ox5Liq55m+5YiG54K544CCIn1dfSwgeyJpZCI6ICJMNDkiLCAibW9kIjogIui1hOaWmeWIhuaekCIsICJ0aXRsZSI6ICLlop7plb/ph4/kuI7ln7rmnJ8iLCAibWlucyI6IDI1LCAicmVhbCI6IHRydWUsICJpbnRybyI6IFsi5bey55+l546w5pyf6YeP5ZKM5aKe6ZW/546H5rGC5Z+65pyf77yM55So6Zmk5rOV77ya5Z+65pyfPeeOsOacn8O3KDEr5aKe6ZW/546HKeOAgui/meaYr+i1hOaWmeWIhuaekOacgOmrmOmikeeahOmAhui/kOeul++8jOWNg+S4h+S4jeiDveeUqOeOsOacn+S5mCgxLeWinumVv+eOhynku6Pmm7/vvIzkuKTogIXkuI3nm7jnrYnjgIIiLCAi5aKe6ZW/6YePPeeOsOacny3ln7rmnJ/vvIzkuZ/lj6/lhpnmiJDln7rmnJ/Dl+WinumVv+eOh+OAguW3suefpeeOsOacn+WSjOWinumVv+eOh+aXtu+8jOWinumVv+mHjz3njrDmnJ/Dl+WinumVv+eOh8O3KDEr5aKe6ZW/546HKe+8jOiusOS9j+i/meS4quW8j+WtkOiDveecgeWOu+WFiOaxguWfuuacn+eahOS4gOatpeOAgiJdLCAibWV0aG9kIjogWyLln7rmnJ89546w5pyfw7coMSvlop7plb/njocp77yM5LiL6ZmN5pe26Zmk5LulKDEt5LiL6ZmN546HKeOAgiIsICLlop7plb/ph489546w5pyfLeWfuuacnz3ln7rmnJ/Dl+WinumVv+eOh+OAgiIsICLnjrDmnJ/kuI7lop7plb/njoflt7Lnn6XvvJrlop7plb/ph489546w5pyfw5dyw7coMStyKeOAgiIsICLnmb7ljJbliIbpgJ/nrpfvvJoyNSU9MS8044CBMjAlPTEvNeOAgTEyLjUlPTEvOO+8jOWinumVv+mHj+KJiOeOsOacn8O3KG4rMSnjgIIiXSwgImV4IjogeyJzIjogIuafkOS6p+WTgeS7iuW5tOS6p+mHjzEyMOWQqO+8jOavlOWOu+W5tOWinumVvzIwJe+8jOWOu+W5tOS6p+mHj+aYr+WkmuWwkeWQqO+8nyIsICJvIjogWyI5NuWQqCIsICIxMDDlkKgiLCAiMTA05ZCoIiwgIjE0NOWQqCJdLCAiYSI6IDEsICJ3IjogIuWfuuacnz3njrDmnJ/DtygxK+WinumVv+eOhyk9MTIww7cxLjI9MTAw5ZCo44CC5LiN6IO955SoMTIww5coMS0yMCUpPTk25ZCo77yM5Zug5Li6MjAl55qE5Z+65YeG5piv5Y675bm06ICM6Z2e5LuK5bm044CCIn0sICJleDIiOiB7InMiOiAi5p+Q5LyB5Lia5LuK5bm06JCl5pS2MzAw5LiH5YWD77yM5q+U5Y675bm05aKe5YqgNTDkuIflhYPvvIzlop7plb/njofmmK/lpJrlsJHvvJ8iLCAibyI6IFsiMTYuNyUiLCAiMjAlIiwgIjI1JSIsICI1MCUiXSwgImEiOiAxLCAidyI6ICLln7rmnJ89MzAwLTUwPTI1MOS4h+WFg++8jOWinumVv+eOhz3lop7plb/ph4/Dt+Wfuuacnz01MMO3MjUwPTIwJeOAguivr+mZpOS7peeOsOacnzMwMOS8muW+l+WIsDE2Ljcl44CCIn0sICJ0cmFwcyI6IFsi5Z+65pyf55So5LmY5rOV6YCG5o6o77ya546w5pyfw5coMS1yKeaYr+mUmeeahO+8jOW/hemhu+mZpOS7pSgxK3Ip44CCIiwgIuWinumVv+mHj+S4juWinumVv+eOh+a3t+a3hu+8muS4gOS4quW4puWNleS9je+8jOS4gOS4quaYr+eZvuWIhuavlOOAgiIsICLkuIvpmY3msYLln7rmnJ/nrKblj7fplJnvvJrkuIvpmY3ml7bpmaTku6UoMS3kuIvpmY3njocp77yM57uT5p6c5q+U546w5pyf5aSn44CCIl0sICJzdW0iOiAi5Z+65pyfPeeOsOacn8O3KDErcinvvIzlop7plb/ph489546w5pyfLeWfuuacn++8m+eZvuWMluWIhuiuqeWinumVv+mHj+S4gOatpeWHuuOAgiIsICJxdWl6IjogW3sicyI6ICLmn5DlnLDljLrku4rlubTnsq7po5/kuqfph48xODDkuIflkKjvvIzmr5TljrvlubTkuIvpmY0xMCXvvIzljrvlubTkuqfph4/mmK/lpJrlsJHkuIflkKjvvJ8iLCAibyI6IFsiMTYy5LiH5ZCoIiwgIjE5OOS4h+WQqCIsICIyMDDkuIflkKgiLCAiMjIw5LiH5ZCoIl0sICJhIjogMiwgInciOiAi5Z+65pyfPTE4MMO3KDEtMTAlKT0xODDDtzAuOT0yMDDkuIflkKjjgILkuIvpmY3lkI7nmoTnjrDmnJ/mr5Tln7rmnJ/lsI/vvIzmiYDku6Xln7rmnJ/lpKfkuo4xODDvvIzlj6/mjpLpmaQxNjLjgIIifSwgeyJzIjogIuafkOS6p+WTgeWOu+W5tOS6p+mHjzQwMOWQqO+8jOS7iuW5tOavlOWOu+W5tOWinuWKoDYw5ZCo77yM5LuK5bm05Lqn6YeP5ZKM5aKe6ZW/546H5YiG5Yir5piv77yfIiwgIm8iOiBbIjQ2MOWQqO+8jDE1JSIsICI0NjDlkKjvvIwxMyUiLCAiMzQw5ZCo77yMMTUlIiwgIjQ2MOWQqO+8jDYwJSJdLCAiYSI6IDAsICJ3IjogIuS7iuW5tOS6p+mHjz00MDArNjA9NDYw5ZCo77yb5aKe6ZW/546HPTYww7c0MDA9MTUl77yM5YiG5q+N5piv5Z+65pyfNDAw5ZCo44CCIn0sIHsicyI6ICLmn5DkvIHkuJrku4rlubTliKnmtqYxNTDkuIflhYPvvIzmr5TljrvlubTlop7plb8yNSXvvIzku4rlubTmr5TljrvlubTlop7liqDkuoblpJrlsJHkuIflhYPvvJ8iLCAibyI6IFsiMjXkuIflhYMiLCAiMzDkuIflhYMiLCAiMzcuNeS4h+WFgyIsICI1MOS4h+WFgyJdLCAiYSI6IDEsICJ3IjogIuWfuuacnz0xNTDDtzEuMjU9MTIw5LiH5YWD77yM5aKe6ZW/6YePPTE1MC0xMjA9MzDkuIflhYPjgILkuZ/lj6/nlKjlhazlvI8xNTDDlzI1JcO3MTI1JT0zMOS4h+WFg+OAgiJ9XX0sIHsiaWQiOiAiTDUwIiwgIm1vZCI6ICLotYTmlpnliIbmnpAiLCAidGl0bGUiOiAi5q+U6YeNIiwgIm1pbnMiOiAyNSwgInJlYWwiOiB0cnVlLCAiaW50cm8iOiBbIuavlOmHjT3pg6jliIbph4/Dt+aAu+mHj+OAguW3suefpemDqOWIhuWSjOaAu+mHj+axguavlOmHje+8jOW3suefpeaAu+mHj+WSjOavlOmHjeaxgumDqOWIhu+8jOW3suefpemDqOWIhuWSjOavlOmHjeaxguaAu+mHj++8jOS4ieS4qumHj+efpeS6jOaxguS4gOOAguS4pOS4quavlOmHjeebuOWHj+W+l+WIsOeahOaYr+eZvuWIhueCue+8jOS4jeaYr+eZvuWIhuaVsOOAgiIsICLliKTmlq3mr5Tph43ljYfpmY3kuI3nlKjnrpflhbfkvZPlgLzvvJrpg6jliIblop7plb/njoflpKfkuo7mgLvph4/lop7plb/njofvvIzmr5Tph43kuIrljYfvvJvlsI/kuo7liJnkuIvpmY3vvJvnm7jnrYnkuI3lj5jjgILov5nmmK/otYTmlpnliIbmnpDph4zmnIDnnIHml7bpl7TnmoTliKTmlq3ms5XvvIzlhYjmr5Tlop7pgJ/lho3lhrPlrpropoHkuI3opoHnrpfjgIIiXSwgIm1ldGhvZCI6IFsi5q+U6YeNPemDqOWIhsO35oC76YeP77yM55+l5LqM5rGC5LiA44CCIiwgIuavlOmHjeW3rueUqOeZvuWIhueCueihqOi/sO+8jOWmgjMwJeS4jjIwJeW3rjEw5Liq55m+5YiG54K544CCIiwgIuavlOmHjeWNh+mZje+8mumDqOWIhuWinumAnz7mgLvph4/lop7pgJ/liJnljYfvvIzlj43kuYvliJnpmY3jgIIiLCAi5Z+65pyf5q+U6YeNPeeOsOacn+mDqOWIhsO3KDEr6YOo5YiG5aKe6YCfKeWGjemZpOS7peWfuuacn+aAu+mHj++8jOWFiOmAhuaOqOWGjeebuOmZpOOAgiJdLCAiZXgiOiB7InMiOiAi5p+Q5qCh5YWx5pyJ5a2m55SfMTIwMOS6uu+8jOWFtuS4reWls+eUnzQ4MOS6uu+8jOWls+eUn+WNoOWFqOagoeWtpueUn+eahOavlOmHjeaYr+WkmuWwke+8nyIsICJvIjogWyIzMCUiLCAiNDAlIiwgIjQ4JSIsICI2MCUiXSwgImEiOiAxLCAidyI6ICLmr5Tph4096YOo5YiGw7fmgLvph489NDgww7cxMjAwPTQwJeOAgiJ9LCAiZXgyIjogeyJzIjogIuafkOW4gueUn+S6p+aAu+WAvDUwMOS6v+WFg++8jOWFtuS4reesrOS4ieS6p+S4muWNoOavlDE4Je+8jOesrOS4ieS6p+S4muS6p+WAvOaYr+WkmuWwkeS6v+WFg++8nyIsICJvIjogWyIxOOS6v+WFgyIsICI4MuS6v+WFgyIsICI5MOS6v+WFgyIsICIxMTjkur/lhYMiXSwgImEiOiAyLCAidyI6ICLpg6jliIbph4895oC76YePw5fmr5Tph409NTAww5cxOCU9OTDkur/lhYPjgIIifSwgInRyYXBzIjogWyLnmb7liIbngrnkuI7nmb7liIbmlbDmt7fmt4bvvJrmr5Tph43lt67or7vkvZzlh6DkuKrnmb7liIbngrnjgIIiLCAi6YOo5YiG5oC76YeP6aKg5YCS77ya5q+U6YeN5YiG5a2Q5piv6YOo5YiG44CB5YiG5q+N5piv5oC76YeP44CCIiwgIuavlOmHjeWNh+mZjeehrOeul++8muWFiOavlOmDqOWIhuS4juaAu+mHj+eahOWinumAn+WNs+WPr+WIpOaWreOAgiJdLCAic3VtIjogIuavlOmHjT3pg6jliIbDt+aAu+mHj++8m+W3rueci+eZvuWIhueCue+8jOWNh+mZjeavlOWinumAn+OAgiIsICJxdWl6IjogW3sicyI6ICLmn5DkvIHkuJrlpbPogYzlt6U0NeS6uu+8jOWNoOiBjOW3peaAu+aVsOeahDE1Je+8jOiBjOW3peaAu+aVsOaYr+WkmuWwkeS6uu+8nyIsICJvIjogWyI2MOS6uiIsICIyMDDkuroiLCAiMzAw5Lq6IiwgIjY3NeS6uiJdLCAiYSI6IDIsICJ3IjogIuaAu+mHjz3pg6jliIbDt+avlOmHjT00NcO3MTUlPTMwMOS6uuOAgiJ9LCB7InMiOiAi55Sy5Lqn5ZOB6ZSA5ZSu6aKdNjDkuIflhYPjgIHmgLvplIDllK7pop0yMDDkuIflhYPvvJvkuZnkuqflk4HplIDllK7pop00MOS4h+WFg+OAgeaAu+mUgOWUruminTIwMOS4h+WFg+OAgueUsueahOavlOmHjeavlOS5memrmOWkmuWwke+8nyIsICJvIjogWyIxMOS4queZvuWIhueCuSIsICIyMOS4queZvuWIhueCuSIsICI1MCUiLCAiMjAlIl0sICJhIjogMCwgInciOiAi55Sy5q+U6YeN",
    "PTYww7cyMDA9MzAl77yM5LmZ5q+U6YeNPTQww7cyMDA9MjAl77yM55u45beuMTDkuKrnmb7liIbngrnjgILmr5Tph43kuYvlt67nlKjnmb7liIbngrnooajov7DvvIzkuI3og73or7Tpq5gxMCXjgIIifSwgeyJzIjogIuafkOmDqOWIhumHj+S7iuW5tOWinumVvzIwJe+8jOaAu+mHj+S7iuW5tOWinumVvzEwJe+8jOivpemDqOWIhuWNoOaAu+mHj+eahOavlOmHjeS4juWOu+W5tOebuOavlOWmguS9leWPmOWMlu+8nyIsICJvIjogWyLkuIrljYciLCAi5LiL6ZmNIiwgIuS4jeWPmCIsICLml6Dms5XliKTmlq0iXSwgImEiOiAwLCAidyI6ICLpg6jliIblop7pgJ8yMCXlpKfkuo7mgLvph4/lop7pgJ8xMCXvvIzpg6jliIblop7plb/mm7Tlv6vvvIzmiYDku6Xmr5Tph43kuIrljYfjgILliKTmlq3ljYfpmY3lj6rmr5Tlop7pgJ/vvIzml6DpnIDnrpflhbfkvZPmr5Tph43jgIIifV19LCB7ImlkIjogIkw1MSIsICJtb2QiOiAi6LWE5paZ5YiG5p6QIiwgInRpdGxlIjogIuW5s+Wdh+aVsOS4juWAjeaVsCIsICJtaW5zIjogMjUsICJyZWFsIjogdHJ1ZSwgImludHJvIjogWyLlubPlnYfmlbA95oC76YePw7fku73mlbDvvIzlpoLkurrlnYfmlLblhaU95oC75pS25YWlw7fkurrmlbDjgILlubPlnYfmlbDljYfpmY3nmoTliKTmlq3kuI7mr5Tph43nm7jlkIzvvJrmgLvph4/lop7pgJ/lpKfkuo7ku73mlbDlop7pgJ/vvIzlubPlnYfmlbDkuIrljYfvvJvlj43kuYvkuIvpmY3jgIIiLCAi5YCN5pWw6Zeu6aKY6KaB5YiG5riF4oCc5piv5Yeg5YCN4oCd5LiO4oCc5aSa5Yeg5YCN4oCd77yaQeaYr0LnmoQz5YCN77yM5oSP5ZGz552AQeavlELlpJoy5YCN44CC6Zeu4oCc5aSa5Yeg5YCN4oCd5pe25YWI566X5YCN5pWw5YaN5YePMe+8jOi/meaYr+W5tOW5tOacieS6uuagveeahOWdkeOAgiJdLCAibWV0aG9kIjogWyLlubPlnYfmlbA95oC76YePw7fku73mlbDvvIzliIblrZDliIbmr43lr7nlupTlkIzkuIDojIPlm7TjgIIiLCAi5bmz5Z2H5pWw5Y2H6ZmN77ya5oC76YeP5aKe6YCfPuS7veaVsOWinumAn+WImeWNh+OAgiIsICJB5pivQueahOWHoOWAjT1Bw7dC77ybQeavlELlpJrlh6DlgI09QcO3Qi0x44CCIiwgIuWfuuacn+W5s+Wdh+aVsO+8muWfuuacn+aAu+mHj8O35Z+65pyf5Lu95pWw77yM5YiG5Yir6YCG5o6o44CCIl0sICJleCI6IHsicyI6ICLmn5Dnj63kuInnu4TkurrmlbDliIbliKvkuLozMOS6uuOAgTQw5Lq644CBNTDkurrvvIzlhajnj63lhbExMjDkurrvvIzlubPlnYfmr4/nu4TlpJrlsJHkurrvvJ8iLCAibyI6IFsiMzDkuroiLCAiNDDkuroiLCAiNDXkuroiLCAiNjDkuroiXSwgImEiOiAxLCAidyI6ICLlubPlnYfmr4/nu4Q95oC75Lq65pWww7fnu4TmlbA9MTIww7czPTQw5Lq644CC5rOo5oSP5YiG5q+N5piv57uE5pWwM++8jOS4jeaYr+aAu+S6uuaVsOOAgiJ9LCAiZXgyIjogeyJzIjogIueUsueahOmSseaVsOaYr+S5meeahDPlgI3vvIzkuKTkurrlhbHmnIkxNjDlhYPvvIzkuZnmnInlpJrlsJHlhYPvvJ8iLCAibyI6IFsiNDDlhYMiLCAiNTPlhYMiLCAiODDlhYMiLCAiMTIw5YWDIl0sICJhIjogMCwgInciOiAi6K6+5LmZ5Li6eO+8jOeUsuS4ujN477yMeCszeD0xNjDvvIx4PTQw5YWD44CC5YCN5pWw5YWz57O76L2s5YyW5Li65Lu95pWw77ya5LmZMeS7veOAgeeUsjPku73vvIzlhbE05Lu944CCIn0sICJ0cmFwcyI6IFsi5piv5Yeg5YCN5LiO5aSa5Yeg5YCN5re35reG77ya5aSa5Yeg5YCN6KaB5YePMeOAgiIsICLlubPlnYfmlbDliIbmr43nlKjplJnvvJrkurrlnYfnmoTliIbmr43mmK/kurrmlbDvvIzkuqnkuqfnmoTliIbmr43mmK/pnaLnp6/jgIIiLCAi5bmz5Z2H5pWw5Y2H6ZmN56Gs566X77ya5YWI5q+U5oC76YeP5LiO5Lu95pWw55qE5aKe6YCf44CCIl0sICJzdW0iOiAi5bmz5Z2H5pWwPeaAu+mHj8O35Lu95pWw77yM5Y2H6ZmN5q+U5aKe6YCf77yb5piv5Yeg5YCN55u05o6l6Zmk77yM5aSa5Yeg5YCN5YaN5YePMeOAgiIsICJxdWl6IjogW3sicyI6ICLmn5Dlt6XljoLkuIDlraPluqbnlJ/kuqfpm7bku7Y5MDAw5Liq77yM5YWxM+S4quaciO+8jOW5s+Wdh+avj+aciOeUn+S6p+WkmuWwkeS4qu+8nyIsICJvIjogWyIzMDAw5LiqIiwgIjQ1MDDkuKoiLCAiOTAwMOS4qiIsICIyNzAwMOS4qiJdLCAiYSI6IDAsICJ3IjogIuaciOWdh+S6p+mHjz3mgLvph4/Dt+aciOS7veaVsD05MDAww7czPTMwMDDkuKrjgIIifSwgeyJzIjogIuafkOWcsOWMuuS7iuW5tOaAu+aUtuWFpeWinumVvzIwJe+8jOS6uuWPo+WinumVvzEwJe+8jOS6uuWdh+aUtuWFpeS4juWOu+W5tOebuOavlOWmguS9leWPmOWMlu+8nyIsICJvIjogWyLkuIrljYciLCAi5LiL6ZmNIiwgIuS4jeWPmCIsICLml6Dms5XliKTmlq0iXSwgImEiOiAwLCAidyI6ICLkurrlnYfmlLblhaU95oC75pS25YWlw7fkurrlj6PjgILliIblrZDlop7pgJ8yMCXlpKfkuo7liIbmr43lop7pgJ8xMCXvvIzmiYDku6XkurrlnYfmlLblhaXkuIrljYfjgIIifSwgeyJzIjogIueUsuS6p+mHjzI0MOWQqO+8jOS5meS6p+mHjzgw5ZCo77yM55Sy5Lqn6YeP5q+U5LmZ5aSa5Yeg5YCN77yfIiwgIm8iOiBbIjLlgI0iLCAiM+WAjSIsICI05YCNIiwgIjE2MOWAjSJdLCAiYSI6IDAsICJ3IjogIueUsuaYr+S5meeahDI0MMO3ODA9M+WAje+8jOaJgOS7peeUsuavlOS5meWkmjMtMT0y5YCN44CC6Zeu4oCc5aSa5Yeg5YCN4oCd5b+F6aG75YePMe+8jDE2MOaYr+WkmuWHuueahOWQqOaVsOS4jeaYr+WAjeaVsOOAgiJ9XX0sIHsiaWQiOiAiTDUyIiwgIm1vZCI6ICLotYTmlpnliIbmnpAiLCAidGl0bGUiOiAi57u85ZCI5YiG5p6Q6YCf566XIiwgIm1pbnMiOiAyNSwgInJlYWwiOiB0cnVlLCAiaW50cm8iOiBbIue7vOWQiOWIhuaekOmimOaYr+i1hOaWmeWIhuaekOeahOaUtuWwvu+8jOmAmuW4uOWbm+S4qumAiemhuemAkOS4quWIpOaWreOAguetlueVpeaYr+WFiOWBmuWuueaYk+eahOOAgeiDveS4gOecvOaOkumZpOeahO+8jOaKiumcgOimgeeyvueul+eahOaUvuacgOWQju+8m+avj+S4qumAiemhueWPqueul+WIsOiDveWIpOaWreWvuemUmeS4uuatou+8jOS4jei/veaxgueyvuehruWAvOOAgiIsICLpgJ/nrpflt6XlhbfnrrHvvJrmiKrkvY3nm7TpmaTlj5bliY3kuInkvY3jgIHnmb7ljJbliIbmiornmb7liIbmr5TljJbmiJDliIbmlbDjgIHliIbmlbDmr5TovoPnlKjkuqTlj4nnm7jkuZjjgIHkvLDnrpfml7blhYjnnIvpgInpobnlt67ot53vvIzlt67ot53lpKflsLHlpKfog4bnspfnrpfvvIzlt67ot53lsI/lho3nsr7nrpfjgIIiXSwgIm1ldGhvZCI6IFsi57u85ZCI6aKY5YWI5piT5ZCO6Zq+77yM6YCQ5Liq5o6S6Zmk77yM57K+566X6YCJ6aG55pS+5pyA5ZCO44CCIiwgIuaIquS9jeebtOmZpO+8muWIhuWtkOWIhuavjeWQjOaIquWJjeS4ieS9je+8jOmAiemhueW3rui3neWkp+WPr+aIquS4pOS9jeOAgiIsICLnmb7ljJbliIbvvJoxNi43JeKJiDEvNuOAgTE0LjMl4omIMS8344CBMTIuNSU9MS8444CBMTEuMSXiiYgxLznjgIIiLCAi5YiG5pWw5q+U6L6D5Lqk5Y+J55u45LmY77yaYS9i5LiOYy9k5q+U5aSn5bCP77yM55yLYcOXZOS4jmPDl2LjgIIiXSwgImV4IjogeyJzIjogIuS8sOeulzM5OMOXNS4wMueahOWAvO+8jOacgOaOpei/keS4i+WIl+WTquS4gOmhue+8nyIsICJvIjogWyIxNTAwIiwgIjIwMDAiLCAiMjUwMCIsICIzMDAwIl0sICJhIjogMSwgInciOiAi5oqKMzk455yL5L2cNDAw44CBNS4wMueci+S9nDXvvIzkuZjnp6/nuqYyMDAw44CC6YCJ6aG55beu6Led5aSn77yM57KX566X5Y2z5Y+v77yM5LiN5b+F57K+566XMzk4w5c1LjAy44CCIn0sICJleDIiOiB7InMiOiAi6K6h566XMTIzNDXDtzMx55qE5YC877yM5pyA5o6l6L+R5LiL5YiX5ZOq5LiA6aG577yfIiwgIm8iOiBbIjI5OCIsICIzNDgiLCAiMzk4IiwgIjQ0OCJdLCAiYSI6IDIsICJ3IjogIjMxw5c0MDA9MTI0MDDvvIznlaXlpKfkuo4xMjM0Ne+8jOaJgOS7peWVhueVpeWwj+S6jjQwMO+8jOacgOaOpei/kTM5OOOAguWFiOeUqOaVtOeZvuaVsOivleWVhuWumuS9je+8jOWGjeeci+mAiemhueOAgiJ9LCAidHJhcHMiOiBbIuavj+mhuemDveeyvueul++8mue7vOWQiOmimOWPqueul+WIsOiDveWIpOaWreWvuemUmeS4uuatouOAgiIsICLmiKrkvY3mlrnlkJHplJnvvJrmiKrkvY3mmK/lm5voiI3kupTlhaXlj5bliY3lh6DkvY3vvIzkuI3mmK/nm7TmjqXnoI3lsL7jgIIiLCAi6YCJ6aG55beu6Led5bCP6L+Y57KX566X77ya5beu6Led5bCP5LqONSXml7bopoHmj5Dpq5jnsr7luqbjgIIiXSwgInN1bSI6ICLlhYjmmJPlkI7pmr7pgJDkuKrmjpLpmaTvvJvmiKrkvY3jgIHnmb7ljJbliIbjgIHkuqTlj4nnm7jkuZjmmK/kuInlpKfpgJ/nrpflt6XlhbfjgIIiLCAicXVpeiI6IFt7InMiOiAiMS825YyW5Li655m+5YiG5pWw57qm5piv5aSa5bCR77yfIiwgIm8iOiBbIjE0LjMlIiwgIjE2LjclIiwgIjIwJSIsICIyNSUiXSwgImEiOiAxLCAidyI6ICIxw7c24omIMC4xNjfvvIzljbMxNi43JeOAguW4uOeUqOeZvuWMluWIhu+8mjEvNuKJiDE2Ljcl44CBMS834omIMTQuMyXjgIExLzg9MTIuNSXjgIExLzniiYgxMS4xJeOAgiJ9LCB7InMiOiAi5q+U6L6DMTIwLzMwMeS4jjgwLzE5OeeahOWkp+Wwj++8jOato+ehrueahOaYr++8nyIsICJvIjogWyIxMjAvMzAx6L6D5aSnIiwgIjgwLzE5Oei+g+WkpyIsICLkuKTogIXnm7jnrYkiLCAi5peg5rOV5q+U6L6DIl0sICJhIjogMSwgInciOiAi5Lqk5Y+J55u45LmY77yaMTIww5cxOTk9MjM4ODDvvIw4MMOXMzAxPTI0MDgw44CC5ZCO6ICF5LmY56ev5aSn77yM5omA5LulODAvMTk56L6D5aSn44CC5YiG5pWw5q+U6L6D5LiN5b+F5YyW5bCP5pWw77yM5Lqk5Y+J55u45LmY5Y2z5Y+v44CCIn0sIHsicyI6ICLmn5DmjIfmoIfnlLE0OTXlop7plb/liLA1NDXvvIzlop7plb/njofnuqbkuLrlpJrlsJHvvJ8iLCAibyI6IFsiOCUiLCAiMTAlIiwgIjEyJSIsICIxNSUiXSwgImEiOiAxLCAidyI6ICLlop7plb/ph489NTDvvIzln7rmnJ89NDk177yM5aKe6ZW/546HPTUww7c0OTXiiYgxMC4xJe+8jOacgOaOpei/kTEwJeOAguS8sOeul+aXtuWfuuacn+WPr+eci+S9nDUwMO+8jDUww7c1MDA9MTAl44CCIn1dfSwgeyJpZCI6ICJMNTMiLCAibW9kIjogIuW4uOivhuWIpOaWrSIsICJ0aXRsZSI6ICLlrqrms5UiLCAibWlucyI6IDI1LCAicmVhbCI6IHRydWUsICJpbnRybyI6IFsi5a6q5rOV5piv5Zu95a6255qE5qC55pys5rOV77yM6KeE5a6a5Zu95L2T44CB5pS/5L2T44CB5Zu95a625py65p6E44CB5YWs5rCR5Z+65pys5p2D5Yip5ZKM5LmJ5Yqh562J5qC55pys6Zeu6aKY77yM5YW35pyJ5pyA6auY5rOV5b6L5pWI5Yqb44CC6KGM5rWL5bi46K+G5bi46ICD77ya6LCB5pyJ5p2D5L+u5pS55a6q5rOV44CB6LCB5piv5pyA6auY5p2D5Yqb5py65YWz44CB5Z+65pys5p2D5Yip5bGe5LqO5ZOq5LiA57G744CB5Zu95a625py65p6E55qE5Lqn55Sf5LiO5Lu75pyf44CC5YWI5oqK5qGG5p625pCt6LW35p2l77yM5YaN6K6w57uG6IqC77yM6L+c5q+U5a2k56uL6IOM5p2h5paH5pyJ5pWI44CCIiwgIuaIkeWbveWuquazleehrueri+S4reWbveWFseS6p+WFmumihuWvvOaYr+S4reWbveeJueiJsuekvuS8muS4u+S5ieacgOacrOi0qOeahOeJueW+ge+8jOS6uuawkeS7o+ihqOWkp+S8muWItuW6puaYr+agueacrOaUv+ayu+WItuW6puOAguWFqOWbveS6uuawkeS7o+ihqOWkp+S8muaYr+acgOmrmOWbveWutuadg+WKm+acuuWFs++8m+WbveWKoemZouaYr+acgOmrmOWbveWutuihjOaUv+acuuWFs++8m+WbveWutuebkeWvn+WnlOWRmOS8muaYr+acgOmrmOebkeWvn+acuuWFs++8m+acgOmrmOS6uuawkeazlemZouOAgeacgOmrmOS6uuawkeajgOWvn+mZouWIhuWIq+aYr+acgOmrmOWuoeWIpOOAgeajgOWvn+acuuWFs+OAgiJdLCAibWV0aG9kIjogWyLlhYjliIbmnLrlhbPvvJrkurrlpKfnrqHnq4vms5XkuI7ph43lpKflhrPlrprvvIzmlL/lupznrqHooYzmlL/miafooYzvvIznm5Hlr5/lp5TnrqHnm5Hlr5/vvIzms5XpmaLnrqHlrqHliKTvvIzmo4Dlr5/pmaLnrqHms5Xlvovnm5HnnaPvvIzkuI3opoHmiorigJjm",
    "nIDpq5jigJnlvKDlhqDmnY7miLTjgIIiLCAi6K6w6Zeo5qeb5pWw5a2X77ya5a6q5rOV5L+u5pS555Sx5YWo5Zu95Lq65aSn5bi45aeU5Lya5oiW5LqU5YiG5LmL5LiA5Lul5LiK5YWo5Zu95Lq65aSn5Luj6KGo5o+Q6K6u77yM5YWo5Zu95Lq65aSn5Lul5YWo5L2T5Luj6KGo5LiJ5YiG5LmL5LqM5Lul5LiK5aSa5pWw6YCa6L+H77yb5pmu6YCa5rOV5b6L6L+H5Y2K5pWw5Y2z5Y+v44CCIiwgIuWIhuadg+WIqeexu+Wei++8muW5s+etieadg+OAgeaUv+ayu+adg+WIqe+8iOmAieS4vuiiq+mAieS4vuOAgeiogOiuuuWHuueJiOmbhuS8mue7k+ekvua4uOihjOekuuWoge+8ieOAgeS6uui6q+iHqueUseOAgeS6uuagvOWwiuS4peOAgeS9j+WuheS4jeWPl+S+teeKr+OAgemAmuS/oeiHqueUseWSjOenmOWvhuOAgeWul+aVmeS/oeS7sOiHqueUseOAgeekvuS8mue7j+a1juaWh+WMluadg+WIqeetieOAgiIsICLnnIvkuLvkvZPpmZDlrprvvJrpgInkuL7mnYPlkozooqvpgInkuL7mnYPpobvlubTmu6HljYHlhavlkajlsoHkuJTmnKrooqvkvp3ms5XliaXlpLrmlL/msrvmnYPliKnvvJvlirPliqjjgIHlj5fmlZnogrLml6LmmK/mnYPliKnkuZ/mmK/kuYnliqHvvIzmmK/pq5jpopHogIPngrnjgIIiXSwgImV4IjogeyJzIjogIuWFs+S6juWuquazleS/ruaUue+8jOS4i+WIl+ivtOazleato+ehrueahOaYr++8nyIsICJvIjogWyLnlLHlhajlm73kurrlpKfluLjlp5TkvJrku6XlhajkvZPnu4TmiJDkurrlkZjkuInliIbkuYvkuozku6XkuIrlpJrmlbDpgJrov4ciLCAi55Sx5YWo5Zu95Lq65aSn5Lul5YWo5L2T5Luj6KGo5LiJ5YiG5LmL5LqM5Lul5LiK5aSa5pWw6YCa6L+HIiwgIueUseWbveWKoemZouaPkOWHuuW5tue7j+WFqOWbveS6uuWkp+i/h+WNiuaVsOmAmui/hyIsICLnlLHlm73lrrbkuLvluK3lhrPlrprlubblhazluIPkv67mlLkiXSwgImEiOiAxLCAidyI6ICLlrqrms5Xkv67mlLnpobvnlLHlhajlm73kurrlpKfluLjlp5TkvJrmiJbogIXkupTliIbkuYvkuIDku6XkuIrnmoTlhajlm73kurrlpKfku6Pooajmj5Dorq7vvIzlubbnlLHlhajlm73kurrmsJHku6PooajlpKfkvJrku6XlhajkvZPku6PooajnmoTkuInliIbkuYvkuozku6XkuIrnmoTlpJrmlbDpgJrov4fjgIJB6ZSZ5Zyo6YCa6L+H5Li75L2T5LiN5piv5bi45aeU5Lya77ybQ+mUmeWcqOaPkOiuruS4u+S9k+WSjOihqOWGs+mXqOanm++8m0Tlm73lrrbkuLvluK3lj6rog73moLnmja7lhajlm73kurrlpKflhrPlrprlhazluIPms5XlvovvvIzml6DmnYPlhrPlrprkv67lrqrjgIIifSwgImV4MiI6IHsicyI6ICLkuIvliJflk6rpobnml6LmmK/lhazmsJHnmoTln7rmnKzmnYPliKnvvIzlj4jmmK/lhazmsJHnmoTln7rmnKzkuYnliqHvvJ8iLCAibyI6IFsi6YCJ5Li+5p2DIiwgIuS+neazlee6s+eojiIsICLlj5fmlZnogrIiLCAi5a6X5pWZ5L+h5Luw6Ieq55SxIl0sICJhIjogMiwgInciOiAi5a6q5rOV6KeE5a6a5YWs5rCR5pyJ5Y+X5pWZ6IKy55qE5p2D5Yip5ZKM5LmJ5Yqh77yM5Yqz5Yqo5ZCM5qC35pei5piv5p2D5Yip5Lmf5piv5LmJ5Yqh44CC6YCJ5Li+5p2D5piv5pS/5rK75p2D5Yip77yM5L6d5rOV57qz56iO5piv5LmJ5Yqh77yM5a6X5pWZ5L+h5Luw6Ieq55Sx5piv5p2D5Yip77yM5LiJ6ICF6YO95LiN5YW85YW35Y+M6YeN5bGe5oCn44CCIn0sICJ0cmFwcyI6IFsi5oqK4oCY5YWo5Zu95Lq65aSn4oCZ5LiO4oCY5YWo5Zu95Lq65aSn5bi45aeU5Lya4oCZ5re35Li65LiA6LCI77ya5L+u5a6q44CB5Yi25a6a5L+u5pS55Z+65pys5rOV5b6L5piv5YWo5Zu95Lq65aSn6IGM5p2D77yM5bi45aeU5Lya5piv5YW25bi46K6+5py65YWz44CCIiwgIuaKiuiogOiuuuOAgeWHuueJiOetieaUv+ayu+iHqueUseivr+W9kuS4uuS6uui6q+iHqueUse+8m+S6uui6q+iHqueUseaguOW/g+aYr+S4jeWPl+mdnuazlemAruaNleaLmOemgeOAgemdnuazleaQnOafpei6q+S9k+OAgiIsICLor6/ku6XkuLrmiYDmnInlhazmsJHpg73mnInpgInkuL7mnYPvvJrpobvlubTmu6HljYHlhavlkajlsoHvvIzkuJTkvp3nhafms5XlvovooqvliaXlpLrmlL/msrvmnYPliKnnmoTkurrpmaTlpJbjgIIiXSwgInN1bSI6ICLlrqrms5XpopjmipPkuInmnaHnur/vvJrmnIDpq5jmlYjlipvkuI7kv67lrqrpl6jmp5vjgIHkupTnsbvmnIDpq5jmnLrlhbPlkITnrqHku4DkuYjjgIHln7rmnKzmnYPliKnliIbnsbvkuI7lirPliqjlj5fmlZnogrLnmoTlj4zph43lsZ7mgKfjgIIiLCAicXVpeiI6IFt7InMiOiAi5oiR5Zu95pyA6auY5Zu95a625p2D5Yqb5py65YWz5piv77yfIiwgIm8iOiBbIuWbveWKoemZoiIsICLlhajlm73kurrmsJHku6PooajlpKfkvJoiLCAi5Zu95a6255uR5a+f5aeU5ZGY5LyaIiwgIuacgOmrmOS6uuawkeazlemZoiJdLCAiYSI6IDEsICJ3IjogIuWFqOWbveS6uuawkeS7o+ihqOWkp+S8muaYr+acgOmrmOWbveWutuadg+WKm+acuuWFs++8jOWbveWKoemZouaYr+acgOmrmOihjOaUv+acuuWFs++8jOWbveWutuebkeWvn+WnlOWRmOS8muaYr+acgOmrmOebkeWvn+acuuWFs++8jOacgOmrmOS6uuawkeazlemZouaYr+acgOmrmOWuoeWIpOacuuWFs+OAguWbm+S4quKAmOacgOmrmOKAmeWQhOaciemihuWfn++8jOS4jeiDveS6kuaNouOAgiJ9LCB7InMiOiAi5LiL5YiX5bGe5LqO5YWs5rCR5pS/5rK75p2D5Yip5ZKM6Ieq55Sx55qE5piv77yfIiwgIm8iOiBbIuS9j+WuheS4jeWPl+S+teeKryIsICLpgJrkv6Hnp5jlr4blj5fms5Xlvovkv53miqQiLCAi6ZuG5Lya44CB5ri46KGM44CB56S65aiB6Ieq55SxIiwgIuS6uuagvOWwiuS4peS4jeWPl+S+teeKryJdLCAiYSI6IDIsICJ3IjogIuiogOiuuuOAgeWHuueJiOOAgembhuS8muOAgee7k+ekvuOAgea4uOihjOOAgeekuuWogeWxnuS6juaUv+ayu+iHqueUseOAguS9j+WuheOAgemAmuS/oeOAgeS6uuagvOWwiuS4peS4u+imgeWxnuS6juS6uui6q+adg+WIqeiMg+eVtOOAguWIhuexu+mimOWFiOeci+adg+WIqeaMh+WQkeeahOaYr+WPguS4juWbveWutuaUv+ayu+eUn+a0u++8jOi/mOaYr+S6uui6q+S4juS6uuagvOS/neaKpOOAgiJ9LCB7InMiOiAi5YWo5Zu95Lq65aSn5Luj6KGo44CB5Zyw5pa55ZCE57qn5Lq65aSn5Luj6KGo55qE5q+P5bGK5Lu75pyf5piv77yfIiwgIm8iOiBbIuS4ieW5tCIsICLlm5vlubQiLCAi5LqU5bm0IiwgIuWFreW5tCJdLCAiYSI6IDIsICJ3IjogIuWuquazleinhOWumuWFqOWbveS6uuawkeS7o+ihqOWkp+S8muWSjOWcsOaWueWQhOe6p+S6uuawkeS7o+ihqOWkp+S8muavj+WxiuS7u+acn+S6lOW5tOOAguWbveWKoemZouOAgeebkeWvn+WnlOWRmOS8muOAgeazlemZouOAgeajgOWvn+mZouetieS4u+imgeWbveWutuacuuWFs+eahOS7u+acn+S4gOiIrOS5n+S4juWQjOe6p+S6uuWkp+avj+WxiuS7u+acn+ebuOWQjO+8jOazqOaEj+S4juWfuuWxgue+pOS8l+iHquayu+e7hOe7h+S7u+acn+ebuOWMuuWIq+OAgiJ9XX0sIHsiaWQiOiAiTDU0IiwgIm1vZCI6ICLluLjor4bliKTmlq0iLCAidGl0bGUiOiAi5rCR5rOVIiwgIm1pbnMiOiAyNSwgInJlYWwiOiB0cnVlLCAiaW50cm8iOiBbIuawkeazleiwg+aVtOW5s+etieS4u+S9k+S5i+mXtOeahOS6uui6q+WFs+ezu+WSjOi0ouS6p+WFs+ezu++8jOaguOW/g+WOn+WImeWMheaLrOW5s+etieOAgeiHquaEv+OAgeWFrOW5s+OAgeivmuS/oeOAgeWuiOazleS4juWFrOW6j+iJr+S/l+OAgee7v+iJsuWOn+WImeOAguW4uOivhumimOWkmuS7peeUn+a0u+ahiOS+i+WHuueOsO+8muacquaIkOW5tOS6uuS5sOS4nOilv+eul+S4jeeul+aVsOOAgeWAn+mSseS4jei/mOS9leaXtui1t+ivieOAgeS4nOilv+WNlue7meiwgeeul+iwgeeahOOAgemBl+S6p+iwgeWFiOe7p+aJv+OAgiIsICLmsJHms5XlhbjmmK/miJHlm73nrKzkuIDpg6jku6XigJjms5XlhbjigJnlkb3lkI3nmoTms5XlvovvvIzliIbkuLrmgLvliJnjgIHnianmnYPjgIHlkIjlkIzjgIHkurrmoLzmnYPjgIHlqZrlp7vlrrbluq3jgIHnu6fmib/jgIHkvrXmnYPotKPku7vnrYnnvJbjgILlgZrpopjlhYjliKTmlq3ms5XlvovlhbPns7vnsbvlnovvvIzlho3lpZfop4TliJnvvIzkuI3opoHlh63nlJ/mtLvnm7Top4npgInjgIIiXSwgIm1ldGhvZCI6IFsi6KGM5Li66IO95Yqb5LiJ5qGj77ya5LiN5ruh5YWr5ZGo5bKB5peg5rCR5LqL6KGM5Li66IO95Yqb77yb5YWr5ZGo5bKB5Lul5LiK5pyq5oiQ5bm05Lq66ZmQ5Yi25rCR5LqL6KGM5Li66IO95Yqb77yb5Y2B5YWr5ZGo5bKB5Lul5LiK5a6M5YWo44CC5Y2B5YWt5ZGo5bKB5Lul5LiK5Lul6Ieq5bex5Yqz5Yqo5pS25YWl5Li65Li76KaB55Sf5rS75p2l5rqQ55qE77yM6KeG5Li65a6M5YWo5rCR5LqL6KGM5Li66IO95Yqb5Lq644CCIiwgIueJqeadg+WPmOWKqOeci+WFrOekuu+8muS4jeWKqOS6p+eJqeadg+eZu+iusOaJjeeUn+aViO+8iOazleW+i+WPpuacieinhOWumumZpOWklu+8ie+8jOWKqOS6p+eJqeadg+S6pOS7mOeUn+aViO+8m+WQiOWQjOaIkOeri+S4jeetieS6jueJqeadg+i9rOenu+OAgiIsICLml7bmlYjorrDkuInlubTvvJrlkJHms5XpmaLor7fmsYLkv53miqTmsJHkuovmnYPliKnnmoTor4norrzml7bmlYjmnJ/pl7TkuLrkuInlubTvvIzms5Xlvovlj6bmnInop4TlrprnmoTpmaTlpJbvvJvml7bmlYjlsYrmu6HkuI3mmK/mnYPliKnmtojnga3vvIzogIzmmK/kuYnliqHkurrlj6/mj5Dlh7rkuI3lsaXooYzmipfovqnjgIIiLCAi57un5om/5YWI6aG65bqP77ya56ys5LiA6aG65bqP6YWN5YG244CB5a2Q5aWz44CB54i25q+N77yb56ys5LqM6aG65bqP5YWE5byf5aeQ5aa544CB56WW54i25q+N44CB5aSW56WW54i25q+N44CC6YGX5Zix57un5om/5LyY5YWI5LqO5rOV5a6a57un5om/77yM6YGX6LWg5om25YW75Y2P6K6u5pWI5Yqb5pyA5LyY5YWI44CCIl0sICJleCI6IHsicyI6ICLlsI/mmI7kuIPlkajlsoHvvIznlKjljovlsoHpkrHlnKjllYblupfotK3kubDkuIDlj7Dku7fmoLzovoPpq5jnmoTmuLjmiI/mnLrvvIzniLbmr43kuovlkI7kuI3lkIzmhI/jgILor6XkubDljZbooYzkuLrnmoTmlYjlipvmmK/vvJ8iLCAibyI6IFsi5pyJ5pWIIiwgIuaViOWKm+W+heWumiIsICLml6DmlYgiLCAi5Y+v5pKk6ZSAIl0sICJhIjogMiwgInciOiAi5LiN5ruh5YWr5ZGo5bKB55qE5pyq5oiQ5bm05Lq65piv5peg5rCR5LqL6KGM5Li66IO95Yqb5Lq677yM55Sx5YW25rOV5a6a5Luj55CG5Lq65Luj55CG5a6e5pa95rCR5LqL5rOV5b6L6KGM5Li677yM5YW254us56uL5a6e5pa955qE5rCR5LqL5rOV5b6L6KGM5Li65peg5pWI44CC6ZmQ5Yi25rCR5LqL6KGM5Li66IO95Yqb5Lq65a6e5pa955qE6LaF5Ye65bm06b6E5pm65Yqb6IyD5Zu055qE6KGM5Li65omN5piv5pWI5Yqb5b6F5a6a44CB6ZyA6L+96K6k77yM5LqM6ICF5LiN6KaB5re35reG44CCIn0sICJleDIiOiB7InMiOiAi55Sy5bCG6Ieq5pyJ5oi/5bGL5Y2W57uZ5LmZ77yM5Y+M5pa5562+5LqG5ZCI5ZCM5bm25LuY5riF5oi/5qy+77yM5L2G5pyq5Yqe55CG6L+H5oi355m76K6w44CC5YWz5LqO5oi/5bGL5omA5pyJ5p2D77yM5LiL5YiX6K+05rOV5q2j56Gu55qE5piv77yfIiwgIm8iOiBbIuWQiOWQjOetvuiuouaXtuS5meWPluW+l+aJgOacieadgyIsICLku5jmrL7lkI7kuZnlj5blvpfmiYDmnInmnYMiLCAi5Yqe55CG55m76K6w5ZCO5LmZ5omN5Y+W5b6X5omA5pyJ5p2DIiwgIuS6pOS7mOmSpeWMmeWQjuS5meWPluW+l+aJgOacieadgyJdLCAiYSI6IDIsICJ3IjogIuS4jeWKqOS6p+eJqeadg+eahOiuvueri+OAgeWPmOabtOOAgei9rOiuqeWSjOa2iOeBre+8jOe7j+S+neazleeZu+iusOWPkeeUn+aViOWKm++8jOacque7j+eZu+iusOS4jeWPkeeUn+aViOWKm++8jOazleW+i+WPpuacieinhOWumueahOmZpOWkluOAguWQiOWQjOacieaViOOAgeS7mOasvuOAgeS6pOmSpeWMmemDveS4jeabv+S7o+eZu+iusO+8m+S5meWPr+S+neWQiOWQjOimgeaxgueUsuWNj+WKqei/h+aIt+OAgiJ9LCAidHJhcHMiOiBbIuaKiuWFq+WRqOWygeiusOaIkOWNgeWRqOWyge+8muawkeazleWFuOW3",
    "suWwhuaXoOawkeS6i+ihjOS4uuiDveWKm+W5tOm+hOS4iumZkOiwg+aVtOS4uuS4jea7oeWFq+WRqOWygeOAgiIsICLku6XkuLror4norrzml7bmlYjov4fkuoblsLHkuI3og73otbfor4nvvJrlj6/ku6Xotbfor4nvvIzlj6rmmK/lr7nmlrnmj5Dlh7rml7bmlYjmipfovqnml7bms5XpmaLkuI3mlK/mjIHlhbbor7fmsYLvvJvlr7nmlrnoh6rmhL/lsaXooYzlkI7kuI3lvpflj43mgpTntKLlm57jgIIiLCAi5oqK6YGX5Zix44CB5rOV5a6a57un5om/6aG65bqP6aKg5YCS77ya5pyJ5ZCI5rOV5pyJ5pWI6YGX5Zix5YWI5oyJ6YGX5Zix77yM5rKh5pyJ6YGX5Zix6YOo5YiG5omN5oyJ5rOV5a6a6aG65bqP44CCIl0sICJzdW0iOiAi5rCR5rOV5qGI5L6L5Zub5q2l77ya55yL5Li75L2T6IO95Yqb44CB55yL5YWz57O757G75Z6L44CB55yL5YWs56S65pa55byP44CB55yL5pe25pWI5LiO6aG65bqP77yM562U5qGI5Z+65pys5bCx6ZSB5a6a5LqG44CCIiwgInF1aXoiOiBbeyJzIjogIuS4i+WIl+S6uuWRmOS4re+8jOWxnuS6juWujOWFqOawkeS6i+ihjOS4uuiDveWKm+S6uueahOaYr++8nyIsICJvIjogWyLljYHkuIPlkajlsoHlnKjmoKHlrabnlJ/vvIzml6DmlLblhaUiLCAi5Y2B5LiD5ZGo5bKB77yM5Lul5omT5bel5pS25YWl5Li65Li76KaB55Sf5rS75p2l5rqQIiwgIuS4g+WRqOWygeWEv+erpSIsICLkuI3og73ovqjorqToh6rlt7HooYzkuLrnmoTmiJDlubTkuroiXSwgImEiOiAxLCAidyI6ICLljYHlhavlkajlsoHku6XkuIrmmK/miJDlubTkurrvvJvljYHlha3lkajlsoHku6XkuIrmnKrmiJDlubTkurrku6Xoh6rlt7HnmoTlirPliqjmlLblhaXkuLrkuLvopoHnlJ/mtLvmnaXmupDnmoTvvIzop4bkuLrlrozlhajmsJHkuovooYzkuLrog73lipvkurrjgILljYHkuIPlsoHml6DmlLblhaXku43mmK/pmZDliLbmsJHkuovooYzkuLrog73lipvkurrvvIzkuIPlsoHmmK/ml6DmsJHkuovooYzkuLrog73lipvkurrvvIzkuI3og73ovqjorqToh6rlt7HooYzkuLrnmoTmiJDlubTkurrkuLrml6DmsJHkuovooYzkuLrog73lipvkurrjgIIifSwgeyJzIjogIuaZrumAmuivieiuvOaXtuaViOacn+mXtOS4uu+8nyIsICJvIjogWyLkuIDlubQiLCAi5LqM5bm0IiwgIuS4ieW5tCIsICLkupTlubQiXSwgImEiOiAyLCAidyI6ICLmsJHms5Xlhbjop4TlrprlkJHkurrmsJHms5XpmaLor7fmsYLkv53miqTmsJHkuovmnYPliKnnmoTor4norrzml7bmlYjmnJ/pl7TkuLrkuInlubTvvIzms5Xlvovlj6bmnInop4TlrprnmoTkvp3nhaflhbbop4TlrprjgILotbfnrpfkuIDoiKzoh6rmnYPliKnkurrnn6XpgZPmiJblupTlvZPnn6XpgZPmnYPliKnlj5fliLDmjZ/lrrPlj4rkuYnliqHkurrkuYvml6XotbfnrpfjgIIifSwgeyJzIjogIuiiq+e7p+aJv+S6uuWOu+S4luS4lOacqueVmemBl+WYse+8jOWFtumBl+S6p+esrOS4gOmhuuW6j+e7p+aJv+S6uuaYr++8nyIsICJvIjogWyLphY3lgbbjgIHlrZDlpbPjgIHniLbmr40iLCAi5YWE5byf5aeQ5aa544CB56WW54i25q+NIiwgIumFjeWBtuOAgeWFhOW8n+WnkOWmuSIsICLlrZDlpbPjgIHnpZbniLbmr43jgIHlpJbnpZbniLbmr40iXSwgImEiOiAwLCAidyI6ICLms5Xlrprnu6fmib/nrKzkuIDpobrluo/kuLrphY3lgbbjgIHlrZDlpbPjgIHniLbmr43vvIznrKzkuozpobrluo/kuLrlhYTlvJ/lp5DlprnjgIHnpZbniLbmr43jgIHlpJbnpZbniLbmr43jgILnu6fmib/lvIDlp4vlkI7nlLHnrKzkuIDpobrluo/nu6fmib/kurrnu6fmib/vvIznrKzkuozpobrluo/kuI3nu6fmib/vvJvmsqHmnInnrKzkuIDpobrluo/ml7bmiY3nlLHnrKzkuozpobrluo/nu6fmib/jgIIifV19LCB7ImlkIjogIkw1NSIsICJtb2QiOiAi5bi46K+G5Yik5patIiwgInRpdGxlIjogIuWIkeazleihjOaUv+azlSIsICJtaW5zIjogMjUsICJyZWFsIjogdHJ1ZSwgImludHJvIjogWyLliJHms5XkuI7ooYzmlL/ms5XluLjlnKjlkIzkuIDor77lr7nmr5TvvJrliJHms5XnrqHniq/nvarkuI7liJHnvZrvvIzpgbXlvqrnvarliJHms5XlrprjgIHpgILnlKjliJHms5XlubPnrYnjgIHnvarotKPliJHnm7jpgILlupTvvJvooYzmlL/ms5XnrqHooYzmlL/mnLrlhbPkvp3ms5XooYzmlL/vvIzooYzmlL/lpITnvZrjgIHooYzmlL/orrjlj6/jgIHooYzmlL/lpI3orq7jgIHooYzmlL/or4norrzmmK/lm5vlpKfogIPngrnjgIIiLCAi5Yik5pat6aKY5YWI5a6a5oCn77ya5piv54qv572q44CB5piv6KGM5pS/6L+d5rOV44CB6L+Y5piv5rCR5LqL57qg57q377yf5a6a5oCn6ZSZ5LqG77yM5ZCO6Z2i5YWo6ZSZ44CC5YaN55yL5bm06b6E44CB5Li76KeC5pWF5oSP6L+H5aSx44CB56iL5bqP5pyf6ZmQ562J57uG6IqC44CCIl0sICJtZXRob2QiOiBbIuWIkeS6i+i0o+S7u+W5tOm+hOS4ieaho++8muW3sua7oeWNgeWFreWRqOWygeWujOWFqOi0n+i0o++8m+W3sua7oeWNgeWbm+S4jea7oeWNgeWFreWvueaVheaEj+adgOS6uuOAgeaVheaEj+S8pOWus+iHtOS6uumHjeS8pOatu+S6oeOAgeW8uuWluOOAgeaKouWKq+OAgei0qeavkuOAgeaUvueBq+OAgeeIhueCuOOAgeaKleaUvuWNsemZqeeJqei0qOWFq+exu+i0n+i0o++8m+W3sua7oeWNgeS6jOS4jea7oeWNgeWbm+eKr+aVheaEj+adgOS6uuOAgeaVheaEj+S8pOWus+iHtOS6uuatu+S6oeaIluS7peeJueWIq+aui+W/jeaJi+auteiHtOS6uumHjeS8pOmAoOaIkOS4pemHjeaui+eWvu+8jOaDheiKguaBtuWKo+e7j+acgOmrmOS6uuawkeajgOWvn+mZouaguOWHhui/veivieeahO+8jOW6lOi0n+WIkeS6i+i0o+S7u+OAgiIsICLmraPlvZPpmLLljavnnIvkupTopoHku7bvvJrkuI3ms5XkvrXlrrPmraPlnKjov5vooYzjgIHpkojlr7nkvrXlrrPkurrjgIHpmLLljavmhI/lm77jgIHmnKrmmI7mmL7otoXov4flv4XopoHpmZDluqbvvJvlr7nooYzlh7bjgIHmnYDkurrjgIHmiqLliqvjgIHlvLrlpbjjgIHnu5HmnrbnrYnkuKXph43ljbHlj4rkurrouqvlronlhajnmoTmmrTlipvniq/nvarpmLLljavoh7TmrbvkvKTnmoTvvIzkuI3otJ/liJHkuovotKPku7vjgIIiLCAi6Ieq6aaW5LiO5Z2m55m95YiG5riF77ya54qv572q5ZCO6Ieq5Yqo5oqV5qGI5aaC5a6e5L6b6L+w5piv6Ieq6aaW77yM5Y+v5Lul5LuO6L275oiW5YeP6L2777yM54qv572q6L6D6L275Y+v5YWN6Zmk77yb6KKr5Yqo5b2S5qGI5aaC5a6e5L6b6L+w5piv5Z2m55m977yM5Y+v5Lul5LuO6L2777yM6YG/5YWN54m55Yir5Lil6YeN5ZCO5p6c5Y+v5YeP6L2744CCIiwgIuihjOaUv+aVkea1juiusOacn+mZkO+8muihjOaUv+WkjeiuruS4gOiIrOiHquefpemBk+ihjOaUv+ihjOS4uuS5i+aXpei1t+WFreWNgeaXpeWGheaPkOWHuu+8m+ihjOaUv+ivieiuvOS4gOiIrOiHquefpemBk+aIluW6lOW9k+efpemBk+S9nOWHuuihjOaUv+ihjOS4uuS5i+aXpei1t+WFreS4quaciOWGhei1t+ivie+8jOWkjeiuruWQjuS4jeacjeeahOiHquaUtuWIsOWkjeiuruWGs+WumuS5puS5i+aXpei1t+WNgeS6lOaXpeWGhei1t+ivieOAgiJdLCAiZXgiOiB7InMiOiAi5Y2B5LqU5ZGo5bKB55qE55Sy5a6e5pa95LiL5YiX5ZOq56eN6KGM5Li677yM5bqU5b2T6LSf5YiR5LqL6LSj5Lu777yfIiwgIm8iOiBbIuebl+eqg+S7luS6uui0oueJqSIsICLmiqLliqvku5bkurrotKLniakiLCAi6K+I6aqX5LuW5Lq66LSi54mpIiwgIuWvu+ihhea7i+S6iyJdLCAiYSI6IDEsICJ3IjogIuW3sua7oeWNgeWbm+WRqOWygeS4jea7oeWNgeWFreWRqOWygeeahOS6uu+8jOWPquWvueaVheaEj+adgOS6uuOAgeaVheaEj+S8pOWus+iHtOS6uumHjeS8pOaIluiAheatu+S6oeOAgeW8uuWluOOAgeaKouWKq+OAgei0qeWNluavkuWTgeOAgeaUvueBq+OAgeeIhueCuOOAgeaKleaUvuWNsemZqeeJqei0qOWFq+exu+eKr+e9qui0n+WIkeS6i+i0o+S7u+OAguaKouWKq+WcqOWIl++8jOebl+eqg+OAgeiviOmql+OAgeWvu+ihhea7i+S6i+S4jeWcqOWIl+OAgiJ9LCAiZXgyIjogeyJzIjogIuafkOW4guW4guWcuuebkeeuoeWxgOWvueS4gOWVhuaIt+S9nOWHuue9muasvuWGs+Wumu+8jOWVhuaIt+S4jeacjeOAguS4i+WIl+aVkea1juivtOazleato+ehrueahOaYr++8nyIsICJvIjogWyLlj6rog73lhYjlpI3orq7lkI7or4norrwiLCAi5Y+v6Ieq55+l6YGT5Yaz5a6a5LmL5pel6LW35YWt5Y2B5pel5YaF55Sz6K+36KGM5pS/5aSN6K6uIiwgIuWPr+iHquefpemBk+WGs+WumuS5i+aXpei1t+S4ieWNgeaXpeWGheaPkOi1t+ihjOaUv+ivieiuvO+8jOmAvuacn+S4jeW+l+i1t+iviSIsICLlpI3orq7mnJ/pl7TkuIDlvovlgZzmraLmiafooYznvZrmrL4iXSwgImEiOiAxLCAidyI6ICLkuIDoiKzmg4XlhrXkuIvlhazmsJHlj6/pgInmi6nnlLPor7fooYzmlL/lpI3orq7miJbmj5DotbfooYzmlL/or4norrzvvIzms5Xlvovop4TlrprlpI3orq7liY3nva7nmoTpmaTlpJbvvJvlpI3orq7nlLPor7fmnJ/pmZDkuLrnn6XpgZPooYzmlL/ooYzkuLrkuYvml6Xotbflha3ljYHml6XjgILooYzmlL/or4norrzkuIDoiKzmnJ/pmZDkuLrlha3kuKrmnIjogIzpnZ7kuInljYHml6XvvJvlpI3orq7jgIHor4norrzmnJ/pl7Tljp/liJnkuIrkuI3lgZzmraLmiafooYzvvIzms5Xlvovlj6bmnInop4TlrprnmoTpmaTlpJbjgIIifSwgInRyYXBzIjogWyLmiorljYHlm5voh7PljYHlha3lsoHnmoTlhavnsbvniq/nvarmianlpKfliLDnm5fnqoPor4jpqpfvvJrkuI3lnKjlhavnsbvlhoXkuI3otJ/liJHkuovotKPku7vvvIzkvYblj6/otKPku6TnrqHmlZnmiJbkuJPpl6jnn6vmsrvmlZnogrLjgIIiLCAi5oqK6K2m5ZGK44CB572a5qy+44CB5ZCK6ZSA6K645Y+v6K+B562J6KGM5pS/5aSE572a5LiO5ouY5b2544CB5pyJ5pyf5b6S5YiR562J5YiR572a5re35reG77yb6KGM5pS/5ouY55WZ5piv5aSE572a77yM5YiR5LqL5ouY55WZ5piv5by65Yi25o6q5pa944CCIiwgIuivr+S7peS4uuWkjeiuruivieiuvOacn+mXtOWkhOe9muiHquWKqOaaguWBnO+8muWOn+WImeaYr+S4jeWBnOatouaJp+ihjOOAgiJdLCAic3VtIjogIuWIkeazleaKk+W5tOm+hOWFq+exu+S4jumYsuWNq+iHqummlu+8jOihjOaUv+azleaKk+WkhOe9muenjeexu+S4juWkjeiuruWFreWNgeaXpeOAgeivieiuvOWFreS4quaciOS4pOS4quacn+mZkOOAgiIsICJxdWl6IjogW3sicyI6ICLmiJHlm73liJHms5Xop4TlrprnmoTlrozlhajliJHkuovotKPku7vlubTpvoTmmK/lt7Lmu6HvvJ8iLCAibyI6IFsi5Y2B5Zub5ZGo5bKBIiwgIuWNgeWFreWRqOWygSIsICLljYHlhavlkajlsoEiLCAi5Y2B5LqM5ZGo5bKBIl0sICJhIjogMSwgInciOiAi5bey5ruh5Y2B5YWt5ZGo5bKB55qE5Lq654qv572q5bqU5b2T6LSf5YiR5LqL6LSj5Lu744CC5Y2B5Zub6Iez5Y2B5YWt5LuF5a+55YWr57G75Lil6YeN54qv572q6LSf6LSj77yM5Y2B5LqM6Iez5Y2B5Zub5LuF5Zyo5rOV5a6a5p6B5Lil6YeN5oOF5b2i57uP5pyA6auY5Lq65rCR5qOA5a+f6Zmi5qC45YeG6L+96K+J5pe26LSf6LSj77yM5Y2B5YWr5ZGo5bKB5piv5rCR5rOV5oiQ5bm05qCH5YeG77yM5LiN6KaB5re355So44CCIn0sIHsicyI6ICLkuIvliJflsZ7kuo7ooYzmlL/lpITnvZrnmoTmmK/vvJ8iLCAibyI6IFsi5ouY5b25IiwgIuacieacn+W+kuWIkSIsICLlkIrplIDorrjlj6/or4Hku7YiLCAi5rKh5pS25Liq5Lq65YWo6YOo6LSi5LqnIl0sICJhIjogMiwgInciOiAi6KGM5pS/5aSE572a5YyF5ous6K2m5ZGK44CB6YCa5oql5om56K+E44CB572a5qy+44CB5rKh5pS26L+d5rOV5omA5b6X5ZKM6Z2e5rOV6LSi54mp44CB5pqC5omj5oiW5ZCK6ZSA6K645Y+v6K+B5Lu244CB6ZmQ5Yi25oiW56aB5q2i5LuO5Lia44CB6KGM5pS/5ouY55WZ562J44CC5ouY5b2544CB5pyJ5pyf5b6S5YiR44CB5rKh5pS26LSi5Lqn5piv5YiR572a44CCIn0sIHsicyI6ICLniq/nvarlkI7oh6rliqjmipXmoYjvvIzlpoLlrp7kvpvov7Doh6rlt7HnvarooYznmoTvvIzlsZ7kuo7vvJ8iLCAibyI6IFsi5Z2m55m9IiwgIuiHqummliIsICLnq4vlip8iLCAi5oKU572qIl0sICJhIjogMSwgInciOiAi6Ieq",
    "5Yqo5oqV5qGI5Yqg5aaC5a6e5L6b6L+w5piv6Ieq6aaW77yb6KKr6YeH5Y+W5by65Yi25o6q5pa95ZCO5aaC5a6e5L6b6L+w5piv5Z2m55m977yb5o+t5Y+R5LuW5Lq654qv572q5oiW5o+Q5L6b6YeN6KaB57q/57Si5L6m56C05qGI5Lu25piv56uL5Yqf44CC5Yy65YiG5YWz6ZSu5Zyo5oqV5qGI5piv5ZCm6Ieq5Yqo44CCIn1dfSwgeyJpZCI6ICJMNTYiLCAibW9kIjogIuW4uOivhuWIpOaWrSIsICJ0aXRsZSI6ICLmlL/msrvnkIborroiLCAibWlucyI6IDI1LCAicmVhbCI6IHRydWUsICJpbnRybyI6IFsi5pS/5rK755CG6K666ICD55qE5piv6ams5YWL5oCd5Li75LmJ5Lit5Zu95YyW5pe25Luj5YyW55qE5Li757q/77ya5q+b5rO95Lic5oCd5oOz44CB6YKT5bCP5bmz55CG6K6644CB4oCY5LiJ5Liq5Luj6KGo4oCZ6YeN6KaB5oCd5oOz44CB56eR5a2m5Y+R5bGV6KeC44CB5Lmg6L+R5bmz5paw5pe25Luj5Lit5Zu954m56Imy56S+5Lya5Li75LmJ5oCd5oOz44CC5LiN6KaB5q276IOM5Y+j5Y+377yM6KaB5oqK5q+P56eN55CG6K665Zue562U55qE5pe25Luj6Zeu6aKY5a+55LiK5Y+344CCIiwgIuWBmumimOazqOaEj+ihqOi/sOeahOWHhuehruaAp++8muWFmueahOmihuWvvOOAgeS6uuawkeW9k+WutuS9nOS4u+OAgeS+neazleayu+Wbveacieacuue7n+S4gO+8m+WFqOi/h+eoi+S6uuawkeawkeS4u++8m+mrmOi0qOmHj+WPkeWxleaYr+WFqOmdouW7uuiuvuekvuS8muS4u+S5ieeOsOS7o+WMluWbveWutueahOmmluimgeS7u+WKoeOAgui/meexu+mimOmUmemhueW4uOWcqOWBt+aNouS4u+S9k+OAgemioOWAkuWFs+ezu+OAgee7neWvueWMluihqOi/sOOAgiJdLCAibWV0aG9kIjogWyLmjInml7bku6Ppl67popjkuLLnur/vvJrmr5vms73kuJzmgJ3mg7Plm57nrZTpnanlkb3kuI7lu7rorr7pgZPot6/vvIzpgpPlsI/lubPnkIborrrlm57nrZTku4DkuYjmmK/npL7kvJrkuLvkuYnmgI7moLflu7rorr7npL7kvJrkuLvkuYnvvIzigJjkuInkuKrku6PooajigJnlm57nrZTlu7rorr7ku4DkuYjmoLfnmoTlhZrmgI7moLflu7rorr7lhZrvvIznp5Hlrablj5HlsZXop4Llm57nrZTlrp7njrDku4DkuYjmoLfnmoTlj5HlsZXmgI7moLflj5HlsZXvvIzkuaDov5HlubPmlrDml7bku6PkuK3lm73nibnoibLnpL7kvJrkuLvkuYnmgJ3mg7Plm57nrZTlnZrmjIHlkozlj5HlsZXku4DkuYjmoLfnmoTkuK3lm73nibnoibLnpL7kvJrkuLvkuYnjgIHmgI7moLflnZrmjIHlkozlj5HlsZXnrYnph43lpKfml7bku6Por77popjjgIIiLCAi5q+b5rO95Lic5oCd5oOz5rS755qE54G16a2C5LiJ5Lu25aWX77ya5a6e5LqL5rGC5piv44CB576k5LyX6Lev57q/44CB54us56uL6Ieq5Li777yM5bm05bm06ICD44CB5bm05bm05pyJ5Lq66ZSZ6YCJ5YWa55qE5bu66K6+5oiW57uf5LiA5oiY57q/44CCIiwgIuiusOaAu+S9k+W4g+WxgOS4juaImOeVpeW4g+WxgO+8muKAmOS6lOS9jeS4gOS9k+KAmeaYr+e7j+a1juOAgeaUv+ayu+OAgeaWh+WMluOAgeekvuS8muOAgeeUn+aAgeaWh+aYjuW7uuiuvu+8m+KAmOWbm+S4quWFqOmdouKAmeaYr+WFqOmdouW7uuiuvuekvuS8muS4u+S5ieeOsOS7o+WMluWbveWutuOAgeWFqOmdoua3seWMluaUuemdqeOAgeWFqOmdouS+neazleayu+WbveOAgeWFqOmdouS7juS4peayu+WFmuOAgiIsICLmlrDlj5HlsZXnkIblv7XkupTor43vvJrliJvmlrDjgIHljY/osIPjgIHnu7/oibLjgIHlvIDmlL7jgIHlhbHkuqvvvJvliJvmlrDmmK/lvJXpooblj5HlsZXnmoTnrKzkuIDliqjlipvvvIzlhbHkuqvmmK/mnKzotKjopoHmsYLvvIzluLjogIPlr7nlupTlhbPns7vjgIIiXSwgImV4IjogeyJzIjogIuavm+azveS4nOaAneaDs+a0u+eahOeBtemtguaYr++8nyIsICJvIjogWyLlrp7kuovmsYLmmK/jgIHnvqTkvJfot6/nur/jgIHni6znq4voh6rkuLsiLCAi57uf5LiA5oiY57q/44CB5q2m6KOF5paX5LqJ44CB5YWa55qE5bu66K6+IiwgIueQhuiuuuiBlOezu+WunumZheOAgeWvhuWIh+iBlOezu+e+pOS8l+OAgeaJueivhOS4juiHquaIkeaJueivhCIsICLop6PmlL7mgJ3mg7PjgIHlrp7kuovmsYLmmK/jgIHkuI7ml7bkv7Hov5siXSwgImEiOiAwLCAidyI6ICLlrp7kuovmsYLmmK/jgIHnvqTkvJfot6/nur/jgIHni6znq4voh6rkuLvmmK/mr5vms73kuJzmgJ3mg7PmtLvnmoTngbXprYLjgILnu5/kuIDmiJjnur/jgIHmraboo4XmlpfkuonjgIHlhZrnmoTlu7rorr7mmK/pnanlkb3nmoTkuInlpKfms5Xlrp3vvJvnkIborrrogZTns7vlrp7pmYXjgIHlr4bliIfogZTns7vnvqTkvJfjgIHmibnor4TkuI7oh6rmiJHmibnor4TmmK/lhZrnmoTkuInlpKfkvZzpo47jgILkuInnu4TmpoLlv7Xlv4XpobvliIblvIDorrDjgIIifSwgImV4MiI6IHsicyI6ICLkuIvliJflhbPkuo7mlrDlj5HlsZXnkIblv7XnmoTor7Tms5XvvIzmraPnoa7nmoTmmK/vvJ8iLCAibyI6IFsi5Y2P6LCD5piv5byV6aKG5Y+R5bGV55qE56ys5LiA5Yqo5YqbIiwgIuWIm+aWsOaYr+W8lemihuWPkeWxleeahOesrOS4gOWKqOWKmyIsICLlvIDmlL7mmK/mnKzotKjopoHmsYIiLCAi57u/6Imy5piv5oyB57ut5YGl5bq35Y+R5bGV55qE5YaF5Zyo6KaB5rGCIl0sICJhIjogMSwgInciOiAi5Yib5paw5piv5byV6aKG5Y+R5bGV55qE56ys5LiA5Yqo5Yqb77yM5Y2P6LCD5piv5oyB57ut5YGl5bq35Y+R5bGV55qE5YaF5Zyo6KaB5rGC77yM57u/6Imy5piv5rC457ut5Y+R5bGV55qE5b+F6KaB5p2h5Lu277yM5byA5pS+5piv5Zu95a6257mB6I2j5Y+R5bGV55qE5b+F55Sx5LmL6Lev77yM5YWx5Lqr5piv5Lit5Zu954m56Imy56S+5Lya5Li75LmJ55qE5pys6LSo6KaB5rGC44CC5a+55bqU5YWz57O76aKY6YCQ6aG55qC45a+55Y2z5Y+v44CCIn0sICJ0cmFwcyI6IFsi5oqK5LiJ5aSn5rOV5a6d44CB5LiJ5aSn5L2c6aOO44CB5rS755qE54G16a2C5LiJ57uE5qaC5b+15LqS55u45Liy5L2N77yM6L+Z5piv5pS/5rK755CG6K665pyA57uP5YW455qE6Zm36Zix44CCIiwgIuaKiuKAmOS6lOS9jeS4gOS9k+KAmeaAu+S9k+W4g+WxgOS4juKAmOWbm+S4quWFqOmdouKAmeaImOeVpeW4g+WxgOa3t+WGme+8muWJjeiAheaYr+W7uuiuvumihuWfn++8jOWQjuiAheaYr+aImOeVpeS4vuaOquOAgiIsICLnnIvliLDigJjpppbopoHku7vliqHigJnigJjnrKzkuIDliqjlipvigJnigJjmoLnmnKzkv53or4HigJnnrYnlrprkvY3or43opoHmoLzlpJborabmg5XvvIzplJnpobnluLjmiorlrprkvY3lronliLDplJnor6/lr7nosaHkuIrjgIIiXSwgInN1bSI6ICLmlL/msrvnkIborrrkuLvnur/mmK/pqazlhYvmgJ3kuLvkuYnkuK3lm73ljJbml7bku6PljJbvvIzmipPmtLvnmoTngbXprYLjgIHkupTkvY3kuIDkvZPjgIHlm5vkuKrlhajpnaLjgIHmlrDlj5HlsZXnkIblv7Xlm5vnu4Tlr7nlupTlhbPns7vjgIIiLCAicXVpeiI6IFt7InMiOiAi4oCY5LqU5L2N5LiA5L2T4oCZ5oC75L2T5biD5bGA5YyF5ous57uP5rWO5bu66K6+44CB5pS/5rK75bu66K6+44CB5paH5YyW5bu66K6+44CB56S+5Lya5bu66K6+5ZKM77yfIiwgIm8iOiBbIueUn+aAgeaWh+aYjuW7uuiuviIsICLlhZrnmoTlu7rorr4iLCAi5Zu96Ziy5bu66K6+IiwgIuazleayu+W7uuiuviJdLCAiYSI6IDAsICJ3IjogIuS6lOS9jeS4gOS9k+aMh+e7j+a1juOAgeaUv+ayu+OAgeaWh+WMluOAgeekvuS8muOAgeeUn+aAgeaWh+aYjuW7uuiuvuS6lOS9jeS4gOS9k+OAguWFmueahOW7uuiuvuOAgeWbvemYsuOAgeazleayu+mDveW+iOmHjeimge+8jOS9huS4jeWcqOS6lOS9jeS4gOS9k+eahOaehOaIkOS5i+WGheOAgiJ9LCB7InMiOiAi5YWo6Z2i5bu66K6+56S+5Lya5Li75LmJ546w5Luj5YyW5Zu95a6255qE6aaW6KaB5Lu75Yqh5piv77yfIiwgIm8iOiBbIuWFqOmdoua3seWMluaUuemdqSIsICLpq5jotKjph4/lj5HlsZUiLCAi5YWo6Z2i5L6d5rOV5rK75Zu9IiwgIuaJqeWkp+WGhemcgCJdLCAiYSI6IDEsICJ3IjogIumrmOi0qOmHj+WPkeWxleaYr+WFqOmdouW7uuiuvuekvuS8muS4u+S5ieeOsOS7o+WMluWbveWutueahOmmluimgeS7u+WKoeOAguWFqOmdoua3seWMluaUuemdqeOAgeWFqOmdouS+neazleayu+WbveWxnuS6juWbm+S4quWFqOmdouaImOeVpeW4g+WxgO+8jOaJqeWkp+WGhemcgOaYr+WFt+S9k+S4vuaOqu+8jOWumuS9jeWxgue6p+S4jeWQjOOAgiJ9LCB7InMiOiAi5oiR5Zu956S+5Lya5Li75LmJ5rCR5Li75pS/5rK755qE5pys6LSo54m55b6B5piv77yfIiwgIm8iOiBbIuWkmuWFmui9rua1geaJp+aUvyIsICLkurrmsJHlvZPlrrbkvZzkuLsiLCAi5LiJ5p2D5YiG56uLIiwgIuiuruS8muiHs+S4iiJdLCAiYSI6IDEsICJ3IjogIuS6uuawkeW9k+WutuS9nOS4u+aYr+ekvuS8muS4u+S5ieawkeS4u+aUv+ayu+eahOacrOi0qOeJueW+ge+8jOaIkeWbveWPkeWxleWFqOi/h+eoi+S6uuawkeawkeS4u++8jOWdmuaMgeWFmueahOmihuWvvOOAgeS6uuawkeW9k+WutuS9nOS4u+OAgeS+neazleayu+Wbveacieacuue7n+S4gOOAguWkmuWFmui9rua1geaJp+aUv+OAgeS4ieadg+WIhueri+OAgeiuruS8muiHs+S4iumDveS4jeespuWQiOaIkeWbveWbveS9k+aUv+S9k+OAgiJ9XX0sIHsiaWQiOiAiTDU3IiwgIm1vZCI6ICLluLjor4bliKTmlq0iLCAidGl0bGUiOiAi57uP5rWO5bi46K+GIiwgIm1pbnMiOiAyNSwgInJlYWwiOiB0cnVlLCAiaW50cm8iOiBbIue7j+a1juW4uOivhuS4jeiAg+iuoeeul+mavumimO+8jOiAg+amguW/tei+qOaekO+8mkdEUOS4jkdOUOOAgUNQSeS4jlBQSeOAgemAmui0p+iGqOiDgOS4jumAmui0p+e0p+e8qeOAgei0ouaUv+aUv+etluS4jui0p+W4geaUv+etluOAgeW4guWcuuWkseeBteS4juWuj+inguiwg+aOp+OAguaKiuavj+S4quamguW/teeahOKAmOa1i+S7gOS5iOOAgeiwgeadpeiwg+OAgeW+gOWTquiwg+KAmeW8hOa4heWNs+WPr+OAgiIsICLmlL/nrZbpopjlhYjliKTmlq3nu4/mtY7lhrfng63vvJrov4fng63pgJrog4Dml7bntKfnvKnvvIzkvY7ov7flpLHkuJrml7bmianlvKDjgILlho3liIblt6XlhbflvZLlsZ7vvJrnqI7mlLbjgIHmlK/lh7rjgIHlm73lgLrmmK/otKLmlL/mlL/nrZbvvIzlvZLmlL/lupzvvJvliKnnjofjgIHlrZjmrL7lh4blpIfph5HnjofjgIHlhazlvIDluILlnLrmk43kvZzmmK/otKfluIHmlL/nrZbvvIzlvZLkuK3lpK7pk7booYzjgIIiXSwgIm1ldGhvZCI6IFsi5oyH5qCH5YiG5riF77yaR0RQ5piv5LiA5Zu95aKD5YaF5LiA5a6a5pe25pyf5pyA57uI5Lqn5ZOB5ZKM5pyN5Yqh55qE5biC5Zy65Lu35YC85oC75ZKM77yM5oyJ5Zyw5Z+f566X77ybR05Q5oyJ5Zu95rCR566X44CCQ1BJ5Y+N5pig5bGF5rCR5raI6LS55Lu35qC877yMUFBJ5Y+N5pig5bel5Lia55Sf5Lqn6ICF5Ye65Y6C5Lu35qC844CCIiwgIumAmuiDgOmAmue8qeeci+eJqeS7t+aAu+awtOW5s+aMgee7rea2qOi3jO+8mumAmuiDgOaXtui0p+W4gei0rOWAvOOAgeWIqeS6juWAuuWKoeS6uuS4jeWIqeWAuuadg+S6uu+8m+mAmue8qeaXtui0p+W4geWNh+WAvOOAgea2iOi0ueaOqOi/n+OAgeWAuuWKoei0n+aLheWKoOmHjeOAgiIsICLmlL/nrZblt6XlhbflvZLlj6PvvJrotKLmlL/mlL/nrZblt6XlhbfmmK/nqI7mlLbjgIHmlL/lupzmlK/lh7rjgIHlhazlgLrvvJvotKfluIHmlL/nrZblt6XlhbfmmK/ms5XlrprlrZjmrL7lh4blpIfph5HnjofjgIHlho3otLTnjrDnjofjgIHlhazlvIDluILlnLrkuJrliqHvvIzmj5Dpq5jlh4blpIfph5HnjofmmK/mlLbntKfpk7bmoLnjgIIiLCAi5biC5Zy65aSx54G15Zub5p2l5rqQ77ya5Z6E5pat44CB5aSW6YOo5oCn44CB5YWs5YWx54mp5ZOB44CB5L+h5oGv5LiN5a+556ew44CC5YWs5YWx54mp5ZOB6Z2e56ue5LqJ6Z2e5o6S5LuW77yM5aaC5Zu96Ziy44CB6Lev54Gv77yM5biC5Zy65LiN5oS/5o+Q5L6b6ZyA5pS/5bqc6KGl5L2N44CCIl0sICJleCI6IHsicyI6ICLnu4/mtY7ov4fng63jgIHnianku7fmjIHnu63kuIrmtqjml7bvvIzkuK3lpK7pk7booYzpgJrluLjph4flj5bnmoTmjqrmlr3mmK/vvJ8iLCAibyI6IFsi6ZmN5L2O5rOV",
    "5a6a5a2Y5qy+5YeG5aSH6YeR546HIiwgIuaPkOmrmOazleWumuWtmOasvuWHhuWkh+mHkeeOhyIsICLlop7liqDmlL/lupzmlK/lh7oiLCAi5YeP5bCR56iO5pS2Il0sICJhIjogMSwgInciOiAi5o+Q6auY5rOV5a6a5a2Y5qy+5YeG5aSH6YeR546H5Lya5YeP5bCR5ZWG5Lia6ZO26KGM5Y+v6LS36LWE6YeR77yM5pS257Sn6LSn5biB5L6b5bqU77yM5oqR5Yi26L+H54Ot77yM5bGe5LqO57Sn57yp5oCn6LSn5biB5pS/562W44CC6ZmN5L2O5YeG5aSH6YeR546H5piv5omp5byg77yb5aKe5Yqg5pSv5Ye644CB5YeP5bCR56iO5pS25piv5omp5byg5oCn6LSi5pS/5pS/562W5LiU5LiN5b2S5aSu6KGM77yM5pa55ZCR5LiO5Li75L2T5Y+M6ZSZ44CCIn0sICJleDIiOiB7InMiOiAi5LiL5YiX54mp5ZOB5pyA5o6l6L+R57qv5YWs5YWx54mp5ZOB55qE5piv77yfIiwgIm8iOiBbIuengeS6uuaxvei9piIsICLlm73pmLIiLCAi5pS26LS56auY6YCf5YWs6LevIiwgIuWVhuWTgeaIvyJdLCAiYSI6IDEsICJ3IjogIue6r+WFrOWFseeJqeWTgeWFt+aciemdnuernuS6ieaAp+WSjOmdnuaOkuS7luaAp++8jOWbvemYsuaYr+WFuOWei+S+i+WtkOOAguaxvei9puOAgeWVhuWTgeaIv+aYr+engeS6uueJqeWTge+8m+aUtui0uemrmOmAn+WFrOi3r+WPr+aOkuS7lu+8jOWxnuS6juWHhuWFrOWFseeJqeWTgeOAgiJ9LCAidHJhcHMiOiBbIuaKikdEUOivtOaIkOWbveawkeeUn+S6p+aAu+WAvO+8mkdEUOaYr+WbveWGheeUn+S6p+aAu+WAvOaMieWcsOWfn++8jEdOUOaYr+WbveawkeeUn+S6p+aAu+WAvOaMieWbveawkeOAgiIsICLmiorlop7nqI7jgIHlh4/mlK/or7TmiJDotKfluIHmlL/nrZbvvJrpgqPmmK/otKLmlL/mlL/nrZbvvJvliKnnjoflh4blpIfph5HnjofmiY3mmK/otKfluIHmlL/nrZbjgIIiLCAi5Lul5Li66YCa6IOA5a+55omA5pyJ5Lq66YO95LiN5Yip77ya6YCa6IOA5L2/5a6e6ZmF5YC65Yqh6LSf5ouF5YeP6L2777yM5Yip5LqO5YC65Yqh5Lq677yM5LiN5Yip5LqO5YC65p2D5Lq65ZKM5Zu65a6a5pS25YWl6ICF44CCIl0sICJzdW0iOiAi57uP5rWO6aKY5LiJ6Zeu77ya5oyH5qCH5rWL5LuA5LmI44CB5pS/562W5b2S6LCB566h44CB5pa55ZCR5Ya354Ot5a+55LiN5a+577yM5qaC5b+16aKY5Z+65pys5LiN5Lii5YiG44CCIiwgInF1aXoiOiBbeyJzIjogIuWxheawkea2iOi0ueS7t+agvOaMh+aVsOeahOiLseaWh+e8qeWGmeaYr++8nyIsICJvIjogWyJQUEkiLCAiQ1BJIiwgIkdEUCIsICJQTUkiXSwgImEiOiAxLCAidyI6ICJDUEnmmK/lsYXmsJHmtojotLnku7fmoLzmjIfmlbDvvIzlj43mmKDlsYXmsJHlrrbluq3otK3kubDmtojotLnlk4HlkozmnI3liqHnmoTku7fmoLzlj5jliqjvvJtQUEnmmK/lt6XkuJrnlJ/kuqfogIXlh7rljoLku7fmoLzmjIfmlbDvvJtHRFDmmK/lm73lhoXnlJ/kuqfmgLvlgLzvvJtQTUnmmK/ph4fotK3nu4/nkIbmjIfmlbDjgIIifSwgeyJzIjogIuS4i+WIl+WxnuS6jue0p+e8qeaAp+i0ouaUv+aUv+etlueahOaYr++8nyIsICJvIjogWyLlop7liqDmlL/lupzotK3kubAiLCAi5YeP5bCR56iO5pS2IiwgIuWinuWKoOeojuaUtuOAgeWHj+WwkeaUv+W6nOaUr+WHuiIsICLpmY3kvY7liKnnjociXSwgImEiOiAyLCAidyI6ICLntKfnvKnmgKfotKLmlL/mlL/nrZbpgJrov4flop7nqI7jgIHlh4/mlK/ljovnvKnmgLvpnIDmsYLvvIzmipHliLbov4fng63jgILlop7liqDotK3kubDjgIHlh4/nqI7mmK/mianlvKDmgKfotKLmlL/mlL/nrZbvvJvpmY3kvY7liKnnjofmmK/otKfluIHmlL/nrZbogIzpnZ7otKLmlL/mlL/nrZbjgIIifSwgeyJzIjogIuacuuS8muaIkOacrOaMh+eahOaYr++8nyIsICJvIjogWyLotK3kubDllYblk4Hlrp7pmYXmlK/ku5jnmoTotKfluIEiLCAi5Li65b6X5Yiw5p+Q56eN5Lic6KW/5omA5pS+5byD55qE5YW25LuW5Lic6KW/5Lit5Lu35YC85pyA6auY55qEIiwgIueUn+S6p+WVhuWTgeeahOWFqOmDqOaIkOacrCIsICLllYblk4HnmoTluILlnLrku7fmoLwiXSwgImEiOiAxLCAidyI6ICLmnLrkvJrmiJDmnKzmmK/kvZzlh7rpgInmi6nml7bmiYDmlL7lvIPnmoTlhbbku5bpgInpobnkuK3ku7flgLzmnIDpq5jogIXvvIzlvLrosIPigJjmlL7lvIPnmoTmnIDlpb3mm7/ku6PigJnjgILlroPkuI3nrYnkuo7lrp7pmYXmlK/ku5jnmoTotKfluIHvvIzkuZ/kuI3nrYnkuo7lhajpg6jnlJ/kuqfmiJDmnKzjgIIifV19LCB7ImlkIjogIkw1OCIsICJtb2QiOiAi5bi46K+G5Yik5patIiwgInRpdGxlIjogIuenkeaKgOW4uOivhiIsICJtaW5zIjogMjUsICJyZWFsIjogdHJ1ZSwgImludHJvIjogWyLnp5HmioDluLjor4bopobnm5bniannkIbjgIHljJblrabjgIHnlJ/nianjgIHlnLDnkIbnp5HmioDjgIHkv6Hmga/mioDmnK/nmoTln7rnoYDmpoLlv7XvvIzogIPnmoTmmK/kuK3lrabnkIbnp5HliqDnlJ/mtLvlupTnlKjvvJrlhYnnmoTmipjlsITjgIHmnaDmnYbjgIHphbjnorHjgIHlhYnlkIjkvZznlKjjgIHpgZfkvKDjgIHnlLXno4Hms6LjgILov5HlubTkuZ/ogIPoiKrlpKnjgIHkurrlt6Xmmbrog73jgIHph4/lrZDnrYnliY3msr/lkI3or43nmoTln7rmnKzlkKvkuYnvvIzkvYbkuI3ogIPlhbfkvZPml7bmlL/mlbDlrZfjgIIiLCAi5YGa6aKY55So55Sf5rS757uP6aqM6aqM6K+B77ya56235a2Q5Zyo5rC06YeM5byv5oqY5piv5oqY5bCE77yM6Zuo5ZCO5b2p6Jm55piv6Imy5pWj77yM5Yaw566x5L+d6bKc6Z2g5L2O5rip5oqR5Yi25b6u55Sf54mp44CC5oqK5qaC5b+15ZKM546w6LGh5LiA5LiA5a+55bqU77yM6ZSZ6aG55aSa5piv5oqK55u46L+R5qaC5b+15LqS5o2i44CCIl0sICJtZXRob2QiOiBbIueJqeeQhuaKk+WFieS4juWKm++8muWPjeWwhOaIkOWDj+WmgumVnOWtkO+8jOaKmOWwhOWmguett+WtkOW8r+aKmOOAgemAj+mVnO+8jOiJsuaVo+WmguW9qeiZue+8m+WjsOmfs+S8oOaSremcgOimgeS7i+i0qO+8jOecn+epuuS4jeiDveS8oOWjsO+8jOWFieWcqOecn+epuuS5n+iDveS8oOaSreOAgiIsICLljJblrabmipPphbjnorHkuI7nh4Png6fvvJpwSOWwj+S6jjfphbjmgKfjgIHlpKfkuo4356Kx5oCn77yb54eD54On5LiJ6KaB57Sg5Y+v54eD54mp44CB5rCn5rCU77yI5Yqp54eD54mp77yJ44CB6L6+5Yiw552A54Gr54K577yM54Gt54Gr5bCx5piv56C05Z2P5YW25LiA44CCIiwgIueUn+eJqeaKk+iDvemHj+S4jumBl+S8oO+8muWFieWQiOS9nOeUqOaKiuWFieiDvei9rOWMluS4uuWMluWtpuiDveW5tumHiuaUvuawp+awlO+8jOWRvOWQuOS9nOeUqOWIhuino+acieacuueJqemHiuaUvuiDvemHj++8m0ROQeaYr+S4u+imgemBl+S8oOeJqei0qO+8jOWPjOieuuaXi+e7k+aehO+8jOWfuuWboOaYr+aciemBl+S8oOaViOW6lOeahEROQeeJh+auteOAgiIsICLkv6Hmga/mipPov5vliLbkuI7nvZHnu5zvvJrorqHnrpfmnLrlhoXpg6jnlKjkuozov5vliLbvvJs1R+OAgeS6uuW3peaZuuiDveOAgeWMuuWdl+mTvuOAgemHj+WtkOiuoeeul+WPquiusOWfuuacrOWumuS5ie+8jOS4jeiDjOWOguWVhuWPguaVsOOAgiJdLCAiZXgiOiB7InMiOiAi5oqK56235a2Q5pac5o+S5YWl5rC05Lit77yM5LuO5L6n6Z2i55yL56235a2Q5Zyo5rC06Z2i5aSE5byv5oqY77yM6L+Z5LiA546w6LGh5Li76KaB5piv55Sx5LqO77yfIiwgIm8iOiBbIuWFieeahOWPjeWwhCIsICLlhYnnmoTmipjlsIQiLCAi5YWJ55qE6Imy5pWjIiwgIuWFieeahOebtOe6v+S8oOaSrSJdLCAiYSI6IDEsICJ3IjogIuWFieS7juawtOS4reaWnOWwhOWFpeepuuawlOaXtuS8oOaSreaWueWQkeWPkeeUn+WBj+aKmO+8jOWNs+aKmOWwhO+8jOS9v+ett+WtkOeahOawtOS4i+mDqOWIhueci+i1t+adpeS9jee9ruWBj+enu+OAgumVnOmdouaIkOWDj+aYr+WPjeWwhO+8jOW9qeiZueaYr+iJsuaVo++8jOaXpemjn+W9seWtkOaYr+ebtOe6v+S8oOaSreOAgiJ9LCAiZXgyIjogeyJzIjogIuS4i+WIl+WFs+S6juWFieWQiOS9nOeUqOeahOivtOazle+8jOato+ehrueahOaYr++8nyIsICJvIjogWyLlnKjliqjniannu4bog57nur/nspLkvZPkuK3ov5vooYwiLCAi5oqK5YWJ6IO96L2s5YyW5Li65YyW5a2m6IO95bm26YeK5pS+5rCn5rCUIiwgIuS4jemcgOimgeS6jOawp+WMlueisyIsICLlj6rlnKjlpJzpl7Tov5vooYwiXSwgImEiOiAxLCAidyI6ICLlhYnlkIjkvZznlKjlnKjmpI3nianlj7bnu7/kvZPkuK3ov5vooYzvvIzliKnnlKjlhYnog73miorkuozmsKfljJbnorPlkozmsLTlkIjmiJDmnInmnLrnianlubbph4rmlL7msKfmsJTvvIzlrp7njrDlhYnog73liLDljJblrabog73nmoTovazljJbjgILlhYnlkIjkvZznlKjlj5HnlJ/lnKjlkKvlj7bnu7/kvZPnmoTmpI3niannu4bog57kuK3vvIzpnIDopoHkuozmsKfljJbnorPkvZzljp/mlpnvvIzkuJTkuLvopoHlnKjmnInlhYnml7bov5vooYzjgIIifSwgInRyYXBzIjogWyLmiorlo7Dpn7PkuI7lhYnnmoTkvKDmkq3mnaHku7bmkJ7lj43vvJrlo7Dpn7PpnIDopoHku4votKjvvIzlhYnkuI3pnIDopoHku4votKjjgIHnnJ/nqbrlj6/kvKDjgIIiLCAi5oqKRE5B44CB5Z+65Zug44CB5p+T6Imy5L2T5bGC57qn5byE5re377ya5p+T6Imy5L2T55SxRE5B5ZKM6JuL55m96LSo57uE5oiQ77yM5Z+65Zug5pivRE5B5LiK5pyJ6YGX5Lyg5pWI5bqU55qE54mH5q6144CCIiwgIuaKinBI5YC85pa55ZCR6K6w5Y+N77ya5pWw5YC86LaK5bCP6YW45oCn6LaK5by677yM6LaK5aSn56Kx5oCn6LaK5by677yMN+S4uuS4reaAp+OAgiJdLCAic3VtIjogIuenkeaKgOmimOmdoOeOsOixoeWvueW6lOamguW/te+8muWFieWIhuWPjeWwhOaKmOWwhOiJsuaVo++8jOeUn+eJqeWIhuWFieWQiOWRvOWQuOmBl+S8oO+8jOWMluWtpuiusHBI5LiO54eD54On5LiJ6KaB57Sg44CCIiwgInF1aXoiOiBbeyJzIjogIuS4i+WIl+WTquenjeaDheWGteWjsOmfs+S4jeiDveS8oOaSre+8nyIsICJvIjogWyLlnKjnqbrmsJTkuK0iLCAi5Zyo5rC05LitIiwgIuWcqOecn+epuuS4rSIsICLlnKjpkqLpk4HkuK0iXSwgImEiOiAyLCAidyI6ICLlo7Dpn7PkvKDmkq3pnIDopoHku4votKjvvIzlj6/ku6XlnKjmsJTkvZPjgIHmtrLkvZPjgIHlm7rkvZPkuK3kvKDmkq3vvIznnJ/nqbrkuK3msqHmnInku4votKjkuI3og73kvKDlo7DjgILlhYnliJnlj6/ku6XlnKjnnJ/nqbrkuK3kvKDmkq3vvIzov5nmmK/nu4/lhbjlr7nmr5TogIPngrnjgIIifSwgeyJzIjogIuafkOa6tua2snBI5YC85Li6M++8jOivpea6tua2suWRiO+8nyIsICJvIjogWyLnorHmgKciLCAi5Lit5oCnIiwgIumFuOaApyIsICLml6Dms5XliKTmlq0iXSwgImEiOiAyLCAidyI6ICJwSOWwj+S6jjfkuLrphbjmgKfvvIznrYnkuo435Li65Lit5oCn77yM5aSn5LqON+S4uueiseaAp+OAgnBI5Li6M+mFuOaAp+i+g+W8uuOAgiJ9LCB7InMiOiAi6K6h566X5py65YaF6YOo5aSE55CG5L+h5oGv5omA6YeH55So55qE5pWw5Yi25piv77yfIiwgIm8iOiBbIuWNgei/m+WItiIsICLkuozov5vliLYiLCAi5YWr6L+b5Yi2IiwgIuWNgeWFrei/m+WItiJdLCAiYSI6IDEsICJ3IjogIuiuoeeul+acuuWGhemDqOmHh+eUqOS6jOi/m+WItu+8jOeUqDDlkowx6KGo56S65L+h5oGv44CC5YWr6L+b5Yi244CB5Y2B5YWt6L+b5Yi25Y+q5piv5L6/5LqO5Lq66K+75YaZ6KGo56S655qE566A5YaZ5b2i5byP77yM5py65Zmo5YaF6YOo5a2Y5YKo6L+Q566X5LuN5piv5LqM6L+b5Yi244CCIn1dfSwgeyJpZCI6ICJMNTkiLCAibW9kIjogIuW4uOivhuWIpOaWrSIsICJ0aXRsZSI6ICLkurrmlofljoblj7IiLCAibWlucyI6IDI1LCAicmVhbCI6IHRydWUsICJpbnRybyI6IFsi5Lq65paH5Y6G5Y+y6ICD5Lit5Zu95Y+y5Li757q/5Yqg5paH5a2m5bi46K+G77ya5pyd5Luj6aG65bqP44CB6YeN5aSn5Yi25bqm44CB6JGX5ZCN5Lq654mp5LiO5L2c5ZOB5a+55bqU44CC5YWI5oqK5pe26Ze06L206IOM6aG677ya5aSP5ZWG5ZGo44CB56em5rGJ44CB5LiJ5Zu95Lik5pmL5Y2X5YyX5pyd44CB6ZqL5ZSQ44CB5a6L5YWD5piO5riF77yM5YaN5b6A6L205LiK5oyC5LqL5Lu244CCIiwgIuaWh+Wt",
    "pumimOiAg+S9nOiAheS9nOWTgeacneS7o+S4ieWvueW6lO+8muadjueZveadnOeUq+WcqOWUkO+8jOiLj+i9vOadjua4heeFp+WcqOWui++8jOWFs+axieWNv+WcqOWFg++8jOabuembquiKueWcqOa4heOAgumUmemhueW4uOaKiuS9nOiAheacneS7o+aMquS4gOagvOOAgiJdLCAibWV0aG9kIjogWyLliLbluqbmsr/pnanorrDoioLngrnvvJrnp6bnu5/kuIDlha3lm73orr7pg6Hljr/vvIzmsYnmrabluJ3mjqjmganku6TkuI7ni6zlsIrlhJLmnK/vvIzpmovliJvnp5HkuL7vvIzllJDorr7kuInnnIHlha3pg6jvvIzlrovph43mlofovbvmrabvvIzmmI7lup/kuJ7nm7jorr7lhoXpmIHvvIzmuIXorr7lhpvmnLrlpITjgIIiLCAi5Zub5aSn5Y+R5piO5YiG5pyd5Luj77ya6YCg57q45pyv5Lic5rGJ6JSh5Lym5pS56L+b77yM5Y2w5Yi35pyv6ZqL5ZSQ6ZuV54mI44CB5YyX5a6L5q+V5piH5rS75a2X77yM54Gr6I2v5ZSQ5pyr5a6L5Yid55So5LqO5Yab5LqL77yM5oyH5Y2X6ZKI5YyX5a6L55So5LqO6Iiq5rW344CCIiwgIuivuOWtkOeZvuWutuWvueaAneaDs++8muWtlOWtkOS7geekvOOAgeWtn+WtkOS7geaUv+aAp+WWhOOAgeiNgOWtkOaAp+aBtuOAgeiAgeWtkOaXoOS4uuOAgeWiqOWtkOWFvOeIsemdnuaUu+OAgemfqemdnuWtkOazleayu+OAgiIsICLov5Hku6Plj7LmipPovazmipjvvJrpuKbniYfmiJjkuonkuK3lm73lvIDlp4vmsqbkuLrljYrmrpbmsJHlnLDljYrlsIHlu7rnpL7kvJrvvIzovpvkuqXpnanlkb3mjqjnv7vluJ3liLblu7rnq4vmsJHlm73vvIzkupTlm5vov5DliqjmmK/mlrDmsJHkuLvkuLvkuYnpnanlkb3lvIDnq6/jgIIiXSwgImV4IjogeyJzIjogIuenkeS4vuWItuW6puWIm+eri+S6juWTquS4quacneS7o++8nyIsICJvIjogWyLmsYnmnJ0iLCAi6ZqL5pydIiwgIuWUkOacnSIsICLlrovmnJ0iXSwgImEiOiAxLCAidyI6ICLnp5HkuL7liLbluqbliJvnq4vkuo7pmovmnJ3vvIzpmovngoDluJ3ml7borr7ov5vlo6vnp5HmoIflv5fnp5HkuL7lvaLmiJDvvIzllJDmnJ3lrozlloTjgIHlrovmnJ3ov5vkuIDmraXlj5HlsZXvvIzmmI7muIXlhavogqHlj5blo6vjgILmsYnmnJ3pgInlrpjkuLvopoHmmK/lr5/kuL7liLbjgIIifSwgImV4MiI6IHsicyI6ICLkuIvliJfkvZzogIXkuI7kvZzlk4Hlr7nlupTmraPnoa7nmoTmmK/vvJ8iLCAibyI6IFsi5p2O55m94oCU4oCU44CK6IyF5bGL5Li656eL6aOO5omA56C05q2M44CLIiwgIuadnOeUq+KAlOKAlOOAiuWwhui/m+mFkuOAiyIsICLoi4/ovbzigJTigJTjgIrmsLTosIPmrYzlpLTCt+aYjuaciOWHoOaXtuacieOAiyIsICLmnY7muIXnhafigJTigJTjgIrlv7XlpbTlqIfCt+i1pOWjgeaAgOWPpOOAiyJdLCAiYSI6IDIsICJ3IjogIuOAiuawtOiwg+atjOWktMK35piO5pyI5Yeg5pe25pyJ44CL5piv6IuP6L286K+N5L2c44CC44CK6IyF5bGL5Li656eL6aOO5omA56C05q2M44CL5L2c6ICF5p2c55Sr77yM44CK5bCG6L+b6YWS44CL5L2c6ICF5p2O55m977yM44CK5b+15aW05aiHwrfotaTlo4HmgIDlj6TjgIvkvZzogIXoi4/ovbzogIzpnZ7mnY7muIXnhafjgIIifSwgInRyYXBzIjogWyLmiorlr5/kuL7jgIHnp5HkuL7jgIHkuZ3lk4HkuK3mraPliLbmt7fmt4bvvJrmsYnlr5/kuL7jgIHprY/mmYvkuZ3lk4HkuK3mraPjgIHpmovllJDnp5HkuL7jgIIiLCAi5oqK5rS75a2X5Y2w5Yi36K+05oiQ5ZSQ5Luj77ya6ZuV54mI5Zyo6ZqL5ZSQ77yM5rS75a2X5piv5YyX5a6L5q+V5piH44CCIiwgIuaKiuS6lOWbm+i/kOWKqOS4jui+m+S6pemdqeWRveaEj+S5ieS6kuaNou+8mui+m+S6peaOqOe/u+W4neWItu+8jOS6lOWbm+aYr+aWsOawkeS4u+S4u+S5iemdqeWRveW8gOerr+OAgiJdLCAic3VtIjogIuS6uuaWh+WOhuWPsuS4gOadoeaXtumXtOi9tOWKoOS4iee7hOWvueW6lO+8muWItuW6puiKgueCueOAgeWbm+Wkp+WPkeaYjuOAgeS9nOiAheS9nOWTge+8jOeos+aJjueos+aJk+OAgiIsICJxdWl6IjogW3sicyI6ICLmj5Dlh7rigJjlhbzniLHigJnigJjpnZ7mlLvigJnmgJ3mg7PnmoTmmK/vvJ8iLCAibyI6IFsi5a2U5a2QIiwgIuiAgeWtkCIsICLloqjlrZAiLCAi6Z+p6Z2e5a2QIl0sICJhIjogMiwgInciOiAi5aKo5a2Q5Li75byg5YW854ix44CB6Z2e5pS744CB5bCa6LSk44CB6IqC55So44CC5a2U5a2Q5Li75LuB56S877yM6ICB5a2Q5Li75peg5Li66ICM5rK777yM6Z+p6Z2e5a2Q5piv5rOV5a625Luj6KGo5Li75byg5Lul5rOV5rK75Zu944CCIn0sIHsicyI6ICLkuK3lm73ljoblj7LkuIrnrKzkuIDkuKrnu5/kuIDnmoTkuK3lpK7pm4bmnYPlsIHlu7rlm73lrrbmmK/vvJ8iLCAibyI6IFsi5ZGo5pydIiwgIuenpuacnSIsICLmsYnmnJ0iLCAi5ZSQ5pydIl0sICJhIjogMSwgInciOiAi56em5pyd57uf5LiA5YWt5Zu977yM5bu656uL5Lit5Zu95Y6G5Y+y5LiK56ys5LiA5Liq57uf5LiA55qE5Lit5aSu6ZuG5p2D5bCB5bu65Zu95a6277yM5a6e6KGM55qH5bid5Yi25bqm44CB6YOh5Y6/5Yi277yM57uf5LiA5paH5a2X6LSn5biB5bqm6YeP6KGh44CCIn0sIHsicyI6ICLjgIrnuqLmpbzmoqbjgIvnmoTkvZzogIXmmK/vvJ8iLCAibyI6IFsi5pa96ICQ5bq1IiwgIue9l+i0r+S4rSIsICLlkLTmib/mgakiLCAi5pu56Zuq6Iq5Il0sICJhIjogMywgInciOiAi44CK57qi5qW85qKm44CL5L2c6ICF5pu56Zuq6Iq544CC5pa96ICQ5bq144CK5rC05rWS5Lyg44CL44CB572X6LSv5Lit44CK5LiJ5Zu95ryU5LmJ44CL44CB5ZC05om/5oGp44CK6KW/5ri46K6w44CL77yM5ZCI56ew5piO5riF5Zub5aSn5ZCN6JGX44CCIn1dfSwgeyJpZCI6ICJMNjAiLCAibW9kIjogIuW4uOivhuWIpOaWrSIsICJ0aXRsZSI6ICLlnLDnkIblm73mg4XmsrPljZciLCAibWlucyI6IDI1LCAicmVhbCI6IHRydWUsICJpbnRybyI6IFsi5Zyw55CG5Zu95oOF6ICD5Lit5Zu95Zyw55CG5qGG5p625Yqg5rKz5Y2X5pys5Zyf77ya5Zyw5Yq/5LiJ57qn6Zi25qKv44CB5Li76KaB5bGx5rKz44CB5rCU5YCZ57G75Z6L44CB55yB57qn6KGM5pS/5Yy6566A56ew55yB5Lya44CC5rKz5Y2X6aKY6YeN54K55piv566A56ew6LGr44CB55yB5Lya6YOR5bee44CB5Li76KaB5bGx6ISJ5rKz5rWB44CB5Y+k6YO95LiO5paH5YyW5Zyw5qCH77yM5LiN6ICD5YW35L2T57uf6K6h5pWw5a2X44CCIiwgIuWBmumimOWFiOWumuS9je+8muays+WNl+S9jeS6jum7hOays+S4reS4i+a4uOOAgeWNjuWMl+W5s+WOn+WNl+mDqO+8jOWcsOWKv+ilv+mrmOS4nOS9ju+8jOilv+mDqOWkquihjOWxseOAgeS8j+eJm+Wxse+8jOWNl+mDqOahkOafj+WxseOAgeWkp+WIq+Wxse+8jOS4nOmDqOS4uuW5s+WOn+OAgui3qOm7hOays+OAgea3ruays+OAgemVv+axn+OAgea1t+ays+Wbm+Wkp+a1geWfn+OAgiJdLCAibWV0aG9kIjogWyLkuK3lm73lnLDlir/opb/pq5jkuJzkvY7lkYjkuInnuqfpmLbmoq/vvJrnrKzkuIDnuqfpnZLol4/pq5jljp/vvIznrKzkuoznuqflhoXokpnlj6Tpq5jljp/jgIHpu4TlnJ/pq5jljp/jgIHkupHotLXpq5jljp/nrYnvvIznrKzkuInnuqfkuJzljJflubPljp/jgIHljY7ljJflubPljp/jgIHplb/msZ/kuK3kuIvmuLjlubPljp/jgILmsrPmtYHlpJroh6ropb/lkJHkuJzmtYHkuI7mraTmnInlhbPjgIIiLCAi5rCU5YCZ5YiG55WM6K6w56em5bKt4oCU5reu5rKz5LiA57q/77ya5Lul5YyX5rip5bim5a2j6aOO44CB5Yas5a2j5rKz5rWB57uT5Yaw77yM5LiA5pyI5Z2H5rip5L2O5LqO6Zu25bqm77yb5Lul5Y2X5Lqa54Ot5bim5a2j6aOO44CC5rKz5Y2X5aSn6YOo5YiG5L2N5LqO6K+l57q/5Lul5YyX77yM5Y2X6YOo5L+h6Ziz562J5Zyw6Leo57q/44CCIiwgIuays+WNl+WcsOagh+WvueW6lO+8mumDkeW3nuecgeS8mu+8jOa0m+mYs+eJoeS4ueS4jum+memXqOefs+eqn++8jOW8gOWwgeWPpOmDveS4jua4heaYjuS4iuays+Wbre+8jOWuiemYs+aut+Win+eUsumqqOaWh++8jOWNl+mYs+WMu+Wco+W8oOS7suaZr+aVhemHjO+8jOWwkeael+WvuuWcqOeZu+WwgeW1qeWxseOAgiIsICLmsrPmtYHlsbHohInlrprkvY3vvJrpu4TmsrPmqKrotK/msrPljZfljJfpg6jvvIzmtJvmsrPjgIHkvIrmsrPmsYflhaXpu4TmsrPvvJvlpKrooYzlsbHlnKjopb/ljJfvvIzkvI/niZvlsbHlnKjopb/pg6jvvIzmoZDmn4/lsbHjgIHlpKfliKvlsbHlnKjljZfpg6jjgIIiXSwgImV4IjogeyJzIjogIuays+WNl+ecgeeahOeugOensOWSjOecgeS8muWIhuWIq+aYr++8nyIsICJvIjogWyLlhoDjgIHnn7PlrrbluoQiLCAi6LGr44CB6YOR5beeIiwgIuaZi+OAgeWkquWOnyIsICLpsoHjgIHmtY7ljZciXSwgImEiOiAxLCAidyI6ICLmsrPljZfnroDnp7DosavvvIznnIHkvJrpg5Hlt57jgILlhoDmmK/msrPljJfnnIHkvJrnn7PlrrbluoTvvIzmmYvmmK/lsbHopb/nnIHkvJrlpKrljp/vvIzpsoHmmK/lsbHkuJznnIHkvJrmtY7ljZfjgILnroDnp7DnnIHkvJrpopjopoHmlbTnu4Tlr7nlupTvvIzkuI3og73lj6rorrDkuIDljYrjgIIifSwgImV4MiI6IHsicyI6ICLnp6blsq3igJTmt67msrPkuIDnur/mmK/miJHlm73ph43opoHnmoTlnLDnkIbliIbnlYznur/vvIzkuIvliJfor7Tms5XmraPnoa7nmoTmmK/vvJ8iLCAibyI6IFsi6K+l57q/5Lul5YyX5LiA5pyI5bmz5Z2H5rCU5rip5Zyo6Zu25bqm5Lul5LiKIiwgIuivpee6v+S7peWNl+ays+a1geWGrOWto+aZrumBjee7k+WGsCIsICLor6Xnur/lpKfoh7TmmK/kuprng63luKbkuI7mmpbmuKnluKbnmoTliIbnlYwiLCAi6K+l57q/5piv5a2j6aOO5Yy65LiO6Z2e5a2j6aOO5Yy655qE5YiG55WMIl0sICJhIjogMiwgInciOiAi56em5bKt4oCU5reu5rKz5LiA57q/5aSn6Ie05LiO5LiA5pyI6Zu25bqm562J5rip57q/44CB5YWr55m+5q+r57Gz5bm0562J6ZmN5rC06YeP57q/6YeN5ZCI77yM5piv5Lqa54Ot5bim5LiO5pqW5rip5bim44CB5rm/5ram5LiO5Y2K5rm/5ram5Zyw5Yy655qE5YiG55WM44CC5Lul5YyX5LiA5pyI5Z2H5rip5L2O5LqO6Zu25bqm5rKz5rWB57uT5Yaw77yM5Lul5Y2X55u45Y+N77yb5a2j6aOO5LiO6Z2e5a2j6aOO5YiG55WM5piv5aSn5YW05a6J5bKt4oCU6Zi05bGx4oCU6LS65YWw5bGx5LiA57q/44CCIn0sICJ0cmFwcyI6IFsi5oqK5rKz5Y2X566A56ew5YaZ5oiQ4oCY5rKz4oCZ5oiW5LiO5rKz5YyX5YaA5re35reG77ya5rKz5Y2X6LGr44CB5rKz5YyX5YaA77yM5LiA5a2X5LmL5beu44CCIiwgIuaKiuWwkeael+WvuuOAgem+memXqOefs+eqn+OAgeaut+Win+eahOWfjuW4guWuiemUme+8muWwkeael+WvuueZu+WwgeOAgem+memXqOa0m+mYs+OAgeaut+Win+WuiemYs+OAgiIsICLmiornp6blsq3mt67msrPnur/lip/og73mianlpKfljJbvvJrlroPkuI3mmK/lraPpo47pnZ7lraPpo47liIbnlYzvvIzkuZ/kuI3mmK/lnLDlir/pmLbmoq/liIbnlYzjgIIiXSwgInN1bSI6ICLlnLDnkIblm73mg4XmipPpmLbmoq/lnLDlir/jgIHnp6blsq3mt67msrPnur/jgIHmsrPljZfosavpg5HkuI7lj6Tpg73lnLDmoIflr7nlupTvvIzmnKzlnJ/popjkuI3kuKLliIbjgIIiLCAicXVpeiI6IFt7InMiOiAi5oiR5Zu95Zyw5Yq/55qE5oC75L2T54m55b6B5piv77yfIiwgIm8iOiBbIuS4nOmrmOilv+S9jiIsICLopb/pq5jkuJzkvY7vvIzlkYjkuInnuqfpmLbmoq8iLCAi5Y2X5YyX6auY5Lit6Ze05L2OIiwgIuWbm+WRqOmrmOS4remXtOS9jiJdLCAiYSI6IDEsICJ3IjogIuaIkeWbveWcsOWKv+ilv+mrmOS4nOS9ju+8jOWRiOS4iee6p+mYtuair+eKtuWIhuW4g++8jOacieWIqeS6jua1t+a0i+a5v+a2puawlOa1gea3seWFpeWGhemZhu+8jOS5n+S9v+Wkp+ays+WkmuiHquilv+WQkeS4nOa1geOAguWbm+WRqOmrmOS4remXtOS9juaYr+ebhuWcsOWcsOW9oueJueW+geOAgiJ9LCB7InMiOiAi55Sy6aqo5paH5Ye65Zyf55qE5Li76KaB5Zyw54K55q635aKf5L2N5LqO5rKz5Y2X5ZOq5bqn5Z+O5biC77yfIiwgIm8iOiBbIua0m+mYsyIsICLlvIDlsIEiLCAi5a6J6ZizIiwgIuWNl+mYsyJdLCAiYSI6IDIsICJ3IjogIuaut+Win+S9jeS6juWuiemYs++8jOaYr+WVhuS7",
    "o+aZmuacn+mDveWfjumBl+WdgO+8jOeUsumqqOaWh+WcqOatpOWHuuWcn+OAgua0m+mYs+S7pem+memXqOefs+eqn+OAgeeJoeS4uemXu+WQje+8jOW8gOWwgeaYr+WPpOmDve+8jOWNl+mYs+aYr+W8oOS7suaZr+aVhemHjOOAgiJ9LCB7InMiOiAi5LiL5YiX5bGx6ISJ5L2N5LqO5rKz5Y2X6KW/6YOo55qE5piv77yfIiwgIm8iOiBbIuWkquihjOWxseOAgeS8j+eJm+WxsSIsICLplb/nmb3lsbEiLCAi5q2m5aS35bGxIiwgIuWNl+WyrSJdLCAiYSI6IDAsICJ3IjogIuWkquihjOWxseS9jeS6juays+WNl+ilv+WMl+mDqO+8jOS8j+eJm+WxseS9jeS6juilv+mDqO+8jOahkOafj+WxseOAgeWkp+WIq+WxseS9jeS6juWNl+mDqOOAgumVv+eZveWxseWcqOS4nOWMl++8jOatpuWkt+WxseWcqOemj+W7uuaxn+ilv+S6pOeVjO+8jOWNl+WyreWcqOa5mOi1o+eypOahguS6pOeVjOOAgiJ9XX0sIHsiaWQiOiAiTDYxIiwgIm1vZCI6ICLnlLPorroiLCAidGl0bGUiOiAi5b2S57qz5qaC5ousIiwgIm1pbnMiOiAyNSwgInJlYWwiOiB0cnVlLCAiaW50cm8iOiBbIuW9kue6s+amguaLrOaYr+eUs+iuuuWcsOWfuu+8mue7meWumuadkOaWmeS4gOWghuS6i+S+i++8jOimgeaPkOeCvOaIkOadoeeQhuWIhuaYjuOAgeivreiogOeugOa0geeahOimgeeCueOAguiAg+WumOeci+S4ieeCue+8muimgeeCueWFqOS4jeWFqOOAgeWIhuexu+a4heS4jea4heOAgeihqOi/sOWHhuS4jeWHhuOAguaKhOWOn+WPpeWghuegjOWSjOiEseemu+adkOaWmeiHqueUseWPkeaMpemDveaYr+Wkp+W/jOOAgiIsICLmoLjlv4PliqjkvZzmmK/igJjmib7igJTlubbigJTooajigJnvvJrlhYjmib7lhbPplK7or43lj6XvvIzlho3lkIjlubblkIznsbvpobnvvIzmnIDlkI7nlKjmpoLmi6zmgKfor63oqIDooajov7DjgILmnZDmlpnkuK3nmoTlgZrms5XjgIHpl67popjjgIHljp/lm6DjgIHlvbHlk43jgIHlkK/npLrvvIzopoHlhYjliIbmuIXpopjnm67pl67nmoTmmK/lk6rkuIDnsbvjgIIiXSwgIm1ldGhvZCI6IFsi5a6h6aKY5YWI5ZyI5Zub6KaB57Sg77ya5qaC5ous5a+56LGh77yI6Zeu6aKYL+WOn+WboC/lgZrms5Uv5b2x5ZON77yJ44CB6IyD5Zu077yI5ZOq5YiZ5p2Q5paZ77yJ44CB5a2X5pWw44CB54m55q6K6KaB5rGC77yI5p2h55CG5riF5pmw44CB5YiG5p2h5L2c562U77yJ44CC5a+56LGh6ZSZ77yM5YaZ5YaN5aSa6Zu25YiG44CCIiwgIuaJvueCuemdoOagh+W/l+ivje+8mumXrumimOeci+KAmOS4jei2s+OAgee8uuS5j+OAgeWbsOmavuOAgea7nuWQjuKAme+8jOWOn+WboOeci+KAmOeUseS6juOAgeWboOS4uuOAgea6kOS6juKAme+8jOWBmuazleeci+WKqOivjeefreivre+8jOW9seWTjeeci+KAmOacieWIqeS6juOAgeWvvOiHtOOAgeS/g+i/m+OAgeWItue6puKAmeOAgiIsICLlkIjlubblkIznsbvpobnvvJrmhI/mgJ3ph43lpI3nmoTlj6rnlZnkuIDmnaHvvIzkuIrkuIvkvY3mpoLlv7XlvZLliLDlpKfnsbvkuIvvvIzlpoLmiorigJjkv67ot6/jgIHlu7rmoaXjgIHpgJrlhazkuqTigJnlubbkuLrigJjlrozlloTkuqTpgJrln7rnoYDorr7mlr3igJnvvIzlubbkv53nlZnmnZDmlpnlhbPplK7or43jgIIiLCAi6KGo6L+w5YWs5byP77ya5oC75ous5Y+l5Yqg5YiG5p2h77yM5q+P5p2h4oCY5bCP5qCH6aKY5Yqg5YW35L2T5YaF5a654oCZ77yM5aaC4oCY5LiA5piv5by65YyW6LWE6YeR5L+d6Zqc77yM4oCm4oCm4oCZ77yb6K+t6KiA55So5Yqo5a6+55+t6K+t77yM5LiN5YaZ5oqS5oOF6K6u6K6644CCIl0sICJleCI6IHsicyI6ICLmnZDmlpnvvJrmn5DmnZHkv67pgJrmsLTms6Xot6/vvIzlu7rotbflhrflupPvvIzlvJXov5vnlLXllYbnm7Tmkq3ljZblsbHotKfvvIzmnZHmsJHmlLblhaXmmI7mmL7lop7liqDvvIzlubTovbvkurrpmYbnu63ov5TkuaHliJvkuJrjgILpopjnm67opoHmsYLmpoLmi6zor6XmnZHlj5HlsZXnmoTkuLvopoHlgZrms5XvvIzmnIDmgbDlvZPnmoTkuIDpobnmmK/vvJ8iLCAibyI6IFsi5p2R5rCR5pS25YWl5aKe5Yqg77yM5bm06L275Lq66L+U5LmhIiwgIuWujOWWhOWfuuehgOiuvuaWve+8jOaLk+WuvemUgOWUrua4oOmBkyIsICLlsbHotKfnlYXplIDlhajlm73vvIzliY3mma/lub/pmJQiLCAi5pS/5bqc5aSn5Yqb5om25oyB77yM5oiQ5pWI5pi+6JGXIl0sICJhIjogMSwgInciOiAi6aKY55uu6Zeu5YGa5rOV77yM5bqU5qaC5ous5Li65a6M5ZaE5Z+656GA6K6+5pa977yI5L+u6Lev5bu65Ya35bqT77yJ5LiO5ouT5a696ZSA5ZSu5rig6YGT77yI55S15ZWG55u05pKt77yJ44CCQeaYr+aIkOaViOS4jeaYr+WBmuazle+8jEPmmK/mjqjmtYvlpLjlpKfvvIxE5p2Q5paZ5pyq5o+Q5pS/5bqc5om25oyB5Li75L2T44CC5b2S57qz5qaC5ous5b+F6aG757Sn5omj5a+56LGh5LiU5LiN5re75Yqg5p2Q5paZ5aSW5L+h5oGv44CCIn0sICJleDIiOiB7InMiOiAi5LiL5YiX5ZOq56eN6KGo6L+w5pyA56ym5ZCI5b2S57qz5qaC5ous55qE6K+t6KiA6KaB5rGC77yfIiwgIm8iOiBbIuivpeWcsOeahOWBmuazleecn+aYr+WkquWlveS6hu+8jOWAvOW+l+aJgOacieS6uuWtpuS5oCIsICLkuIDmmK/lgaXlhajmnLrliLbvvIzmmI7noa7pg6jpl6jogYzotKPvvJvkuozmmK/lvLrljJbnm5HnnaPvvIzlrprmnJ/ogIPmoLjpgJrmiqUiLCAi5LuW5Lus5YGa5LqG5b6I5aSa5b6I5aSa5bel5L2c77yM5pa55pa56Z2i6Z2i6YO95pyJIiwgIuaIkeiupOS4uuW6lOivpeWKoOWkp+aKleWFpe+8jOW8lei/m+S6uuaJjSJdLCAiYSI6IDEsICJ3IjogIkLliIbmnaHmuIXmmbDjgIHnlKjmpoLmi6zmgKfliqjlrr7nn63or63kuJTkuI3luKbkuLvop4Lor4Tku7fjgIJB5oqS5oOF6K6u6K6677yMQ+epuuazm+aXoOS/oeaBr++8jETmmK/mj5Dlr7nnrZbogIzpnZ7mpoLmi6zmnZDmlpnjgILnlLPorrrmpoLmi6zlv4zkuLvop4LjgIHlv4znqbror53jgIHlv4znrZTpnZ7miYDpl67jgIIifSwgInRyYXBzIjogWyLmiormiJDmlYjlvZPlgZrms5XjgIHmiorpl67popjlvZPljp/lm6DvvJrlhYjliIbmuIXmpoLmi6zlr7nosaHlho3kuIvnrJTjgIIiLCAi6YCQ5Y+l5oqE5p2Q5paZ5LiN5ZCI5bm277ya6KaB54K56YeN5aSN5Y2g5a2X5pWw77yM5YiG57G75LiN5riF5omj5p2h55CG5YiG44CCIiwgIua3u+WKoOadkOaWmeayoeacieeahOS4u+S9k+WSjOaVsOaNru+8muWmguaTheiHquWGmeaUv+W6nOaKleWFpemHkemine+8jOWxnuS6juiHhumAoOOAgiJdLCAic3VtIjogIuW9kue6s+amguaLrOWPo+ivgO+8muWuoeWvueixoeOAgeaJvuagh+W/l+OAgeW5tuWQjOexu+OAgeWIhuadoeWGme+8jOS4jeaKhOS4jee8luS4jeiuruiuuuOAgiIsICJxdWl6IjogW3sicyI6ICLmnZDmlpnlj43mmKDmn5DnpL7ljLrogIHkurrlkIPppa3pmr7jgIHnnIvnl4Xov5zjgIHmtLvliqjlsJHjgILmpoLmi6zlhbbkuLvopoHpl67popjvvIzmnIDlh4bnoa7nmoTmmK/vvJ8iLCAibyI6IFsi56S+5Yy65rK755CG5rC05bmz5L2OIiwgIuWFu+iAgeacjeWKoeS+m+e7meS4jei2s++8jOWMu+eWl+S4jua0u+WKqOiuvuaWvemFjeWll+asoOe8uiIsICLogIHkurropoHmsYLov4fpq5giLCAi5bm06L275Lq65aSW5Ye65omT5belIl0sICJhIjogMSwgInciOiAi5LiJ54K56Zeu6aKY5Y+v5ZCI5bm25Li65YW76ICB5pyN5Yqh5L6b57uZ5LiN6Laz77yM5bm25YW35L2T54K55Ye65Yy755aX44CB5rS75Yqo6YWN5aWX5qyg57y677yM6KaB54K55YWo5LiU5pyJ5qaC5ous44CCQeWkquepuuazm++8jEPlvZLlko7ogIHkurrml6Dkvp3mja7vvIxE5p2Q5paZ5pyq5o+Q44CCIn0sIHsicyI6ICLlvZLnurPmpoLmi6zml7bvvIzlkIjlubblkIznsbvpobnnmoTkuLvopoHnm67nmoTmmK/vvJ8iLCAibyI6IFsi5YeR5aSf5a2X5pWwIiwgIuS9v+imgeeCueWIhuexu+a4heaZsOOAgemBv+WFjemHjeWkjSIsICLlop7liqDmlofph4ciLCAi5byV5YWl5aSW6YOo55+l6K+GIl0sICJhIjogMSwgInciOiAi5ZCI5bm25ZCM57G76aG55piv5oqK5oSP5oCd55u46L+R55qE6KaB54K55b2S5Li65LiA57G777yM5p2h55CG5riF5pmw44CB5LiN6YeN5aSN5Y2g5a2X5pWw44CC55Sz6K665LiN6Z2g5paH6YeH5ZKM5aSW6YOo55+l6K+G5b6X5YiG77yM6Z2g6KaB54K55LiO5p2h55CG44CCIn0sIHsicyI6ICLpopjnm67opoHmsYLigJjmpoLmi6zljp/lm6DigJnvvIzmnZDmlpnkuK3kuIvliJflk6rlj6XlupTkvJjlhYjmj5Dlj5bvvJ8iLCAibyI6IFsi6K+l6aG555uu6I635b6X576k5LyX5aW96K+EIiwgIueUseS6jue8uuS5j+S4k+S4muS6uuaJje+8jOmhueebruaOqOi/m+e8k+aFoiIsICLkuIvkuIDmraXlsIbmianlpKfop4TmqKEiLCAi6aG555uu5bu65oiQ5ZCO5bCG5oOg5Y+K5ZGo6L65Il0sICJhIjogMSwgInciOiAi4oCY55Sx5LqO57y65LmP5LiT5Lia5Lq65omN4oCZ5piv5piO56Gu55qE5Y6f5Zug6KGo6L+w44CCQeaYr+ivhOS7t++8jEPmmK/orqHliJLvvIxE5piv6aKE5pyf5b2x5ZON77yM6YO95LiN5piv5Y6f5Zug44CC5oyJ5qCH5b+X6K+N5om+54K55pyA56iz44CCIn1dfSwgeyJpZCI6ICJMNjIiLCAibW9kIjogIueUs+iuuiIsICJ0aXRsZSI6ICLnu7zlkIjliIbmnpAiLCAibWlucyI6IDI1LCAicmVhbCI6IHRydWUsICJpbnRybyI6IFsi57u85ZCI5YiG5p6Q6ICD5a+55LiA5Y+l6K+d44CB5LiA5Liq546w6LGh44CB5LiA56eN6KeC54K555qE55CG6Kej5LiO6K+E5Lu377ya5YWI6Kej6YeK5ZCr5LmJ77yM5YaN5YiG5p6Q5Y6f5Zug5b2x5ZON77yM5pyA5ZCO5b6X5Ye657uT6K665oiW5o+Q5Ye65a+5562W44CC5a6D5piv5b2S57qz5qaC5ous5Yqg6YC76L6R5o6o55CG77yM5LiN6IO95Y+q5aSN6L+w5p2Q5paZ77yM5Lmf5LiN6IO96ISx56a75p2Q5paZ56m66LCI44CCIiwgIuW4uOingemimOWei++8muiwiOiwiOWvueafkOWPpeivneeahOeQhuino+OAgeWIhuaekOafkOeOsOixoeOAgeivhOS7t+afkOingueCueOAguetlOmimOmqqOaetue7n+S4gOS4uuKAmOaYr+S7gOS5iOKAlOS4uuS7gOS5iOKAlOaAjuS5iOWKnuKAme+8jOingueCuemimOi/mOimgeaYjuehruihqOaAge+8muaUr+aMgeOAgeWPjeWvueaIlui+qeivgeeci+W+heOAgiJdLCAibWV0aG9kIjogWyLnrKzkuIDmraXph4rkuYnooajmgIHvvJrnlKjkuIDlj6Xor53or7TmuIXov5nlj6Xor53miJbnjrDosaHnmoTmnKzotKjvvIzop4LngrnpopjlhYjkuq7mmI7mgIHluqbvvIzpgb/lhY3pqpHlopnlkKvns4rjgIIiLCAi56ys5LqM5q2l5aSa6KeS5bqm5YiG5p6Q77ya5Y6f5Zug5YiG5Li75a6i6KeC44CB5b2x5ZON5YiG5q2j5Y+N6Z2i44CB5Li75L2T5YiG5pS/5bqc5LyB5Lia576k5LyX77yM6Iez5bCR5Lik5Liq6KeS5bqm77yM6YG/5YWN5Y2V57q/5p2h44CCIiwgIuesrOS4ieatpee7k+WQiOadkOaWme+8muavj+S4quWIhuaekOeCuemDveimgeWbnuaJo+adkOaWmeS6i+S+i++8jOeUqOKAmOadkOaWmeS4reKApuKApuKAmeS9nOaUr+aSke+8jOivgeaYjuS4jeaYr+epuuiwiOOAgiIsICLnrKzlm5vmraXmlLbmnZ/vvJrlvpflh7rnu5PorrrmiJbnroDopoHlr7nnrZbvvIzkuI7lvIDlpLTlkbzlupTvvJvlr7nnrZbopoHnroDnn63vvIzlm6DkuLrmnKzpopjph43lv4PlnKjliIbmnpDkuI3lnKjlr7nnrZbjgIIiXSwgImV4IjogeyJzIjogIumimOebru+8muiwiOiwiOS9oOWvueKAmOWfuuWxguayu+eQhuaXouimgeWKm+W6pu+8jOS5n+imgeaciea4qeW6puKAmeeahOeQhuino+OAguS4i+WIl+W8gOWktOacgOaBsOW9k+eahOaYr++8nyIsICJvIjogWyLov5nlj6Xor53or7TlvpfpnZ7luLjlpb3vvIzmiJHlrozlhajotZ7lkIwiLCAi6L+Z5Y+l6K+d5by66LCD5Z+65bGC5rK755CG5bqU5Z2a5oyB5Lil5qC86KeE6IyD5LiO5Lq65paH5YWz5oCA55u457uf5LiAIiwgIuWfuuWxguayu+eQhuW+iOmHjeimge+8jOWFs+ezu+WNg+WutuS4h+aItyIsICLopoHliqDlpKfmiafms5XlipvluqbvvIzkuKXmg6nov53op4TooYzkuLoiXSwgImEiOiAxLCAidyI6ICJC5YeG56Gu5o+t56S65pys6LSo77ya5Yqb5bqm5oyH5Lil5qC86KeE6IyD44CB5L6d",
    "5rOV5rK755CG77yM5rip5bqm5oyH5Lq65paH5YWz5oCA44CB5pyN5Yqh576k5LyX77yM5bm254K55Ye657uf5LiA5YWz57O744CCQeWPquacieaAgeW6puaXoOmHiuS5ie+8jEPnqbrms5vvvIxE5Y+q6LCI5LiA6Z2i44CC55CG6Kej6aKY5byA5aS05b+F6aG76YeK5LmJ44CCIn0sICJleDIiOiB7InMiOiAi5YiG5p6Q4oCY5bm06L275Lq654Ot6KG36ICD5YWs4oCZ546w6LGh77yM5LiL5YiX6KeS5bqm57uE5ZCI5pyA5YWo6Z2i55qE5piv77yfIiwgIm8iOiBbIuWPquiwiOWwseS4muWOi+WKmyIsICLlj6rosIjkuKrkurrnkIbmg7MiLCAi5LuO5bCx5Lia546v5aKD44CB6IGM5Lia56iz5a6a5oCn44CB56S+5Lya6KeC5b+1562J5aSa6KeS5bqm5YiG5p6QIiwgIuWPquiwiOiAg+ivlemavuW6piJdLCAiYSI6IDIsICJ3IjogIue7vOWQiOWIhuaekOimgeWkmuinkuW6pu+8muWwseS4mueOr+Wig+S4juernuS6ieOAgeWFrOWKoeWRmOiBjOS4mueos+WumuaAp+S4juS/nemanOOAgeekvuS8muinguW/teS4juWutuW6reacn+W+heetieOAguWPquiwiOWNleS4gOinkuW6puWxnuS6juWIhuaekOeJh+mdou+8jOiAg+ivlemavuW6puabtOmdnuS4u+imgeWOn+WboOOAgiJ9LCAidHJhcHMiOiBbIuWPquino+mHiuS4jeWIhuaekO+8muWkjei/sOS4gOmBjeadkOaWmeWwsee7k+adn++8jOe8uuWwkeS4uuS7gOS5iOWSjOaAjuS5iOWKnuOAgiIsICLop4LngrnpopjkuI3ooajmgIHmiJbliY3lkI7nn5vnm77vvJrlhYjmlK/mjIHlkI7lj43lr7nvvIzogIPlrpjml6Dms5XliKTliIbjgIIiLCAi5YiG5p6Q6ISx56a75p2Q5paZ6Ieq6K+06Ieq6K+d77ya5rKh5pyJ5p2Q5paZ5pSv5pKR55qE5a6P5aSn6K6u6K665b6X5YiG5L2O44CCIl0sICJzdW0iOiAi57u85ZCI5YiG5p6Q6aqo5p6277ya6YeK5LmJ6KGo5oCB44CB5aSa6KeS5bqm5YiG5p6Q44CB5Zue5omj5p2Q5paZ44CB57uT6K665pS25p2f44CCIiwgInF1aXoiOiBbeyJzIjogIue7vOWQiOWIhuaekOmimOS4re+8jOWvueetlumDqOWIhuW6lOWmguS9leWkhOeQhu+8nyIsICJvIjogWyLor6bnu4blsZXlvIDvvIzljaDlpKfljYrnr4fluYUiLCAi566A6KaB5o+Q5Ye677yM5LiO5YiG5p6Q5ZG85bqUIiwgIuWujOWFqOS4jeWGmSIsICLlj6rlhpnlr7nnrZbkuI3liIbmnpAiXSwgImEiOiAxLCAidyI6ICLnu7zlkIjliIbmnpDph43lv4PlnKjliIbmnpDvvIzlr7nnrZbnroDopoHmlLbmnZ/ljbPlj6/jgILor6bnu4blr7nnrZbmmK/lr7nnrZbpopjnmoTku7vliqHvvIzmnKzpopjlhpnlpKrplb/kvJrmjKTljaDliIbmnpDnqbrpl7TvvJvlrozlhajkuI3lhpnliJnnu5PmnoTkuI3lrozmlbTjgIIifSwgeyJzIjogIuivhOS7t+KAmOe9kee7nOmXruaUv+iDveWujOWFqOabv+S7o+e6v+S4i+acjeWKoeKAmei/meS4gOingueCue+8jOacgOaBsOW9k+eahOihqOaAgeaYr++8nyIsICJvIjogWyLlrozlhajmraPnoa4iLCAi5a6M5YWo6ZSZ6K+v77yM5LiA5peg5piv5aSEIiwgIuacieWQiOeQhuaIkOWIhuS9hui/h+S6jue7neWvue+8jOW6lOe6v+S4iue6v+S4i+e7k+WQiCIsICLml6Dms5XliKTmlq0iXSwgImEiOiAyLCAidyI6ICLnvZHnu5zpl67mlL/kvr/mjbfpq5jmlYjmmK/lkIjnkIbmiJDliIbvvIzkvYbogIHlubTkurrmlbDlrZfpuL/msp/jgIHlpI3mnYLkuovpobnpnIDnjrDlnLrlip7nkIblhrPlrprkuobkuI3og73lrozlhajmm7/ku6PjgILovqnor4HooajmgIHliqDnkIbnlLHvvIzmmK/op4Lngrnor4Tku7fpopjnmoTmoIflh4bmiZPms5XjgIIifSwgeyJzIjogIuS4i+WIl+WTqumhueWxnuS6jue7vOWQiOWIhuaekOS4reKAmOW9seWTjeKAmeinkuW6pueahOihqOi/sO+8nyIsICJvIjogWyLnlLHkuo7mipXlhaXkuI3otrPlr7zoh7Torr7mlr3ogIHljJYiLCAi6K+l5Li+5o6q5o+Q5Y2H5LqG576k5LyX5ruh5oSP5bqm77yM5Lmf5aKe5Yqg5LqG5Z+65bGC5bel5L2c6LSf5ouFIiwgIuS4i+S4gOatpeW6lOWujOWWhOiAg+aguOacuuWItiIsICLov5nlj6Xor53nmoTlkKvkuYnmmK/igKbigKYiXSwgImEiOiAxLCAidyI6ICJC5ZCM5pe254K55Ye65q2j6Z2i5LiO6LSf6Z2i5b2x5ZON44CCQeaYr+WOn+WboO+8jEPmmK/lr7nnrZbvvIxE5piv6YeK5LmJ44CC5YiG5riF5YiG5p6Q57u05bqm77yM57uT5p6E5omN5LiN5Lmx44CCIn1dfSwgeyJpZCI6ICJMNjMiLCAibW9kIjogIueUs+iuuiIsICJ0aXRsZSI6ICLlr7nnrZblu7rorq4iLCAibWlucyI6IDI1LCAicmVhbCI6IHRydWUsICJpbnRybyI6IFsi5a+5562W5bu66K6u6aKY6KaB5rGC6ZKI5a+55p2Q5paZ6Zeu6aKY5o+Q5Ye65Y+v6JC95Zyw55qE5Yqe5rOV44CC6ICD5a6Y55yL5LiJ54K577ya5a+5562W5piv5ZCm6ZKI5a+56Zeu6aKY44CB5piv5ZCm5YW35L2T5Y+v6KGM44CB5Li75L2T5LiO5omL5q615piv5ZCm5piO56Gu44CC4oCY5Yqg5by66YeN6KeG44CB5Yqg5aSn5oqV5YWl44CB5a6M5ZaE5py65Yi24oCZ6L+Z57G756m66K+d5LiN57uZ5YiG77yM5b+F6aG76JC95Yiw6LCB5p2l5YGa44CB5YGa5LuA5LmI44CB5oCO5LmI5YGa44CCIiwgIuWvueetluadpea6kOacieS4ie+8muadkOaWmeS4reW3suacieeahOaIkOWKn+WBmuazleWPr+WAn+mJtOaOqOW5v++8jOmXrumimOWPjeaOqOWvueetlu+8jOWOn+WboOWPjeaOqOWvueetluOAguWFiOaKiumXrumimOWIl+WFqO+8jOWGjeS4gOS4gOWvueW6lOaPkOWvueetlu+8jOS/neivgeS4jea8j+mhueOAgiJdLCAibWV0aG9kIjogWyLpl67popjlr7nnrZbkuIDkuIDlr7nlupTvvJrmnZDmlpnmnInlh6DkuKrpl67popjlsLHmj5Dlh6DmnaHlr7nnrZbvvIzpobrluo/lr7nlupTvvIzogIPlrpjkuIDnm67kuobnhLbjgIIiLCAi5q+P5p2h5a+5562W5YaZ5YWo5LiJ6KaB57Sg77ya5Li75L2T77yI5pS/5bqc6YOo6ZeoL+S8geS4mi/npL7ljLov576k5LyX77yJ44CB5omL5q6177yI5Ye65Y+w5qCH5YeG44CB6LSi5pS/6KGl6LS044CB5Z+56K6t44CB6ICD5qC477yJ44CB55uu5qCH77yI6Kej5Yaz5LuA5LmI77yJ44CCIiwgIuWvueetluimgeWFt+S9k+WPr+aTjeS9nO+8muS4jeWGmeKAmOWKoOW8uuWuo+S8oOKAme+8jOWGmeKAmOmAmui/h+ekvuWMuuWFrOWRiuagj+OAgeefreinhumikeOAgeWFpeaIt+i1sOiuv+Wuo+S8oOaUv+etlu+8jOavj+Wto+W6puabtOaWsOS4gOasoeKAmeOAgiIsICLms6jmhI/mnYPpmZDkuI7lj6/ooYzmgKfvvJrkuI3mj5DotoXotormnZDmlpnkuLvkvZPmnYPpmZDnmoTlr7nnrZbvvIzlpoLorqnmnZHlp5TkvJrnq4vms5XvvJvkuI3mj5Dov53ms5Xov53op4TmiYvmrrXjgIIiXSwgImV4IjogeyJzIjogIuadkOaWmemXrumimO+8muWGnOadkeeVmeWuiOiAgeS6uuS4jeS8mueUqOaZuuiDveaJi+acuu+8jOaXoOazlee6v+S4iuaMguWPt+OAguS4i+WIl+WvueetluacgOaBsOW9k+eahOaYr++8nyIsICJvIjogWyLliqDlvLrph43op4bogIHlubTkurrnmoTmlbDlrZfnlJ/mtLsiLCAi56S+5Yy65byA6K6+5pm66IO95omL5py65Z+56K6t54+t77yM5bm25L+d55WZ57q/5LiL5oyC5Y+356qX5Y+j44CB5a6J5o6S5b+X5oS/6ICF5Y2P5YqpIiwgIuimgeaxguiAgeS6uuW/hemhu+WtpuS8mue6v+S4iuaMguWPtyIsICLlj5bmtojnur/kuIrmjILlj7fvvIzmgaLlpI3mjpLpmJ8iXSwgImEiOiAxLCAidyI6ICJC5Li75L2T5piO56Gu77yI56S+5Yy644CB5b+X5oS/6ICF77yJ44CB5omL5q615YW35L2T77yI5Z+56K6t5Yqg5L+d55WZ57q/5LiL56qX5Y+j5Yqg5Y2P5Yqp77yJ44CB6ZKI5a+56Zeu6aKY44CCQeepuuivne+8jEPlvLrliLbkuI3lkIjnkIbvvIxE5Zug5ZmO5bqf6aOf44CC5aW95a+5562W5piv5YW35L2T5Yqg5Y+v6KGM44CCIn0sICJleDIiOiB7InMiOiAi5LiL5YiX5a+5562W6KGo6L+w5pyA56ym5ZCI55Sz6K666KaB5rGC55qE5piv77yfIiwgIm8iOiBbIuacieWFs+mDqOmXqOimgemrmOW6pumHjeinhu+8jOiupOecn+eglOeptiIsICLluILkurrnpL7lsYDnibXlpLTvvIzogZTlkIjkvIHkuJrlvIDlsZXorqLljZXlvI/mioDog73ln7norq3vvIzln7norq3lkI7lrprlkJHmjqjojZDlsLHkuJoiLCAi5YWo56S+5Lya5YWx5ZCM5Yqq5Yqb77yM6b2Q5oqT5YWx566hIiwgIuWKoOWkp+WKm+W6pu+8jOWFqOmdouaOqOi/myJdLCAiYSI6IDEsICJ3IjogIkLmnInkuLvkvZPjgIHmnInmiYvmrrXjgIHmnInnm67moIfjgIJB44CBQ+OAgUTpg73mmK/ml6DkuLvkvZPml6DmiYvmrrXnmoTnqbror53lpZfor53vvIznlLPorrrlr7nnrZbpopjmmI7noa7kuI3nu5nliIbjgIIifSwgInRyYXBzIjogWyLlr7nnrZbkuI7pl67popjohLHoioLvvJrpl67popjmmK/otYTph5HkuI3otrPvvIzlr7nnrZblpKfosIjlrqPkvKDmlZnogrLjgIIiLCAi5Y+q5YaZ5Y+j5Y+35LiN5YaZ5omL5q6177ya5Yqg5by644CB5a6M5ZaE44CB5Yqg5aSn5ZCO6Z2i5rKh5pyJ5YW35L2T5Yqo5L2c44CCIiwgIuWvueetlui2hei2iuadg+mZkOaIlui/neazle+8muiuqeWfuuWxgue7hOe7h+WItuWumuazleW+i+OAgeW8uuWItue+pOS8l+aNkOasvuetieOAgiJdLCAic3VtIjogIuWvueetlumimOWFrOW8j++8mumXrumimOWvueW6lOOAgeS4u+S9k+aYjuehruOAgeaJi+auteWFt+S9k+OAgeebruagh+a4heaZsO+8jOaLkue7neepuuivneOAgiIsICJxdWl6IjogW3sicyI6ICLmnZDmlpnpl67popjvvJrlsI/lvq7kvIHkuJrotLfmrL7pmr7vvIzpk7booYzmgJXpo47pmankuI3mhL/otLfjgILmnIDmnInpkojlr7nmgKfnmoTlr7nnrZbmmK/vvJ8iLCAibyI6IFsi5LyB5Lia6KaB6K+a5L+h57uP6JClIiwgIuaUv+W6nOiuvueri+mjjumZqeihpeWBv+WfuumHke+8jOWvueWQiOinhOi0t+asvuaNn+Wksee7meS6iOS4gOWumuavlOS+i+ihpeWBv++8jOm8k+WKsemTtuihjOaUvui0tyIsICLnvqTkvJfopoHmlK/mjIHlsI/lvq7kvIHkuJoiLCAi6ZO26KGM5bqU5peg5p2h5Lu25pS+6LS3Il0sICJhIjogMSwgInciOiAiQumSiOWvuemTtuihjOaAlemjjumZqei/meS4gOeXh+e7k++8jOeUqOmjjumZqeihpeWBv+WIhuaLheaNn+Wkse+8jOS4u+S9k+aJi+auteebruagh+m9kOWFqOOAgkHjgIFD5LiN6Kej5Yaz5qC45b+D55+b55u+77yMROaXoOadoeS7tuaUvui0t+S4jeWPr+ihjOS4lOaciemHkeiejemjjumZqeOAgiJ9LCB7InMiOiAi5o+Q5Ye65a+5562W5pe277yM5YCf6Ym05p2Q5paZ5Lit5YW25LuW5Zyw5Yy655qE5oiQ5Yqf5YGa5rOV77yM5bGe5LqO77yfIiwgIm8iOiBbIuaKhOiireadkOaWmSIsICLlr7nnrZbmnaXmupDnmoTmraPlvZPov5DnlKgiLCAi6ISx56a75a6e6ZmFIiwgIumHjeWkjeS9nOetlCJdLCAiYSI6IDEsICJ3IjogIuadkOaWmeS4reeahOaIkOWKn+e7j+mqjOacrOWwseaYr+WHuumimOS6uue7meeahOWvueetlue6v+e0ou+8jOWAn+mJtOaOqOW5v+aYr+ato+W9k+S4lOW+l+WIhueahOWBmuazle+8jOWJjeaPkOaYr+e7k+WQiOacrOWcsOmXrumimOihqOi/sO+8jOS4jeiDveWOn+WPpeeFp+aKhOOAgiJ9LCB7InMiOiAi5LiL5YiX5ZOq5p2h5a+5562W5a2Y5Zyo5p2D6ZmQ6Zeu6aKY77yfIiwgIm8iOiBbIuadkeWnlOS8mue7hOe7h+adkeawkeiuruS6i+WNj+WVhiIsICLljr/mlL/lupzlh7rlj7DmibbmjIHmlL/nrZYiLCAi5Lmh6ZWH5pS/5bqc5Yi25a6a5Zyw5pa55oCn5rOV6KeEIiwgIuekvuWMuuW8gOWxleW/l+aEv+acjeWKoSJdLCAiYSI6IDIsICJ3IjogIuWcsOaWueaAp+azleinhOeUseacieeri+azleadg+eahOS6uuWkp+WPiuWFtuW4uOWnlOS8muWItuWumu+8jOS5oemVh+aUv+W6nOaXoOadg+WItuWumuOAguaPkOWvueetluimgeazqOaEj+S4u+S9k+adg+mZkO+8jOS4jeiDvei2iue6p+i2iuadg+OAgiJ9XX0sIHsiaWQiOiAiTDY0IiwgIm1vZCI6ICLnlLPorroiLCAidGl0bGUiOiAi5YWs5paH5YaZ5L2cIiwgIm1pbnMiOiAyNSwgInJlYWwiOiB0cnVlLCAiaW50cm8iOiBbIuWFrOaWh+WGmeS9nOiAg+W6lOeUqOaWh++8mumAmuefpeOAgeWAoeiuruS5puOAgeWFrOW8gOS/oeOAgeiwg+eglOaKpeWRiuaPkOe6suOAgeiusuivneeov+etieOAguag",
    "vOW8j+WIhuWKoOWGheWuueWIhu+8muagh+mimOOAgeensOiwk+OAgeato+aWh+OAgeiQveasvuaXpeacn+e8uuS4gOaJo+WIhu+8m+ato+aWh+imgeWujOaIkOmimOebruinhOWumueahOWFqOmDqOS7u+WKoe+8jOWmguivtOaYjuiDjOaZr+OAgeaPkOWHuuimgeaxguOAgeWPkeWHuuWPt+WPrOOAgiIsICLlhYjnnIvmlofnp43lrpror63msJTvvJrpgJrnn6XluoTph43mmI7noa7vvIzlgKHorq7kuabmnInlj7flj6zlipvvvIzlhazlvIDkv6HkurLliIfor5rmgbPvvIzorrLor53nqL/lj6Por63ljJbmnInmhJ/mn5PlipvjgILor63msJTplJnkvY3mmK/luLjop4HmiaPliIbngrnjgIIiXSwgIm1ldGhvZCI6IFsi5qC85byP5Zub5Lu25aWX77ya5qCH6aKY5bGF5Lit77yI5YWz5LqO4oCm4oCm55qE6YCa55+lL+WAoeiuruS5pu+8ie+8jOensOiwk+mhtuagvO+8jOato+aWh+WIhuaute+8jOiQveasvuWGmeWPkeaWh+WNleS9jeS4juaXpeacn+OAgumimOebruimgeaxguS4jeWGmeiQveasvueahOmZpOWkluOAgiIsICLmraPmlofkuInmrrXlvI/vvJrlvIDlpLTor7TmmI7og4zmma/nm67nmoTvvIzkuLvkvZPlhpnlhbfkvZPkuovpobnmiJbopoHmsYLvvIznu5PlsL7lj7flj6zmiJbluIzmnJvjgILmr4/mrrXku7vliqHlr7nlupTpopjnm67opoHmsYLvvIzpgJDpobnokL3lrp7jgIIiLCAi6YCa55+l6KaB57Sg5YWo77ya5pe26Ze044CB5Zyw54K544CB5Y+C5Yqg5Lq65ZGY44CB5YW35L2T6KaB5rGC44CB6IGU57O75pa55byP77yM57y65LiA6aG55omj5LiA6aG577yM6K+t6KiA566A5rSB5piO56Gu5LiN55So5oqS5oOF44CCIiwgIuWAoeiuruS5puWGmeazle+8muivtOaYjuWAoeiuruiDjOaZr+OAgeWIl+aYjuWAoeiuruWGheWuueWIhuadoeWGmeOAgee7k+WwvuWPt+WPrOetvuWQje+8m+ensOiwk+WPr+eUqOKAmOW5v+Wkp+W4guawkeaci+WPi+S7rOKAmeOAgiJdLCAiZXgiOiB7InMiOiAi5pKw5YaZ5LiA5Lu95Lya6K6u6YCa55+l77yM5q2j5paH5b+F6aG75YyF5ZCr55qE6KaB57Sg5piv77yfIiwgIm8iOiBbIuaKkuaDheiuruiuuu+8jOa4suafk+awlOawmyIsICLkvJrorq7ml7bpl7TjgIHlnLDngrnjgIHlj4LkvJrkurrlkZjjgIHorq7nqIvopoHmsYIiLCAi5Liq5Lq65oSf5oKf5LiO5L2T5LyaIiwgIuaWh+WtpuS/rui+nuS4juaOkuavlCJdLCAiYSI6IDEsICJ3IjogIumAmuefpemHjeWcqOS8oOi+vuS/oeaBr++8jOaXtumXtOWcsOeCueS6uuWRmOimgeaxguW/hemhu+m9kOWFqOWHhuehruOAguaKkuaDheOAgeaEn+aCn+OAgeS/rui+numDveS4jeespuWQiOmAmuefpeW6hOmHjeaYjuehrueahOaWh+mjjuOAgiJ9LCAiZXgyIjogeyJzIjogIuS4i+WIl+WAoeiuruS5puagh+mimOacgOinhOiMg+eahOaYr++8nyIsICJvIjogWyLlgKHorq7kuaYiLCAi5YWz5LqO5byA5bGV5Z6D5Zy+5YiG57G755qE5YCh6K6u5LmmIiwgIuWkp+WutuS4gOi1t+adpeWIhuexu+WQpyIsICLpgJrnn6UiXSwgImEiOiAxLCAidyI6ICLlhazmlofmoIfpopjkuIDoiKzkuLrigJjlhbPkuo7igKbigKbnmoTlgKHorq7kuabigJnvvIzkuovnlLHliqDmlofnp43pvZDlhajjgIJB57y65LqL55Sx77yMQ+WPo+ivreWMluS4jeinhOiMg++8jETmlofnp43plJnor6/jgIIifSwgInRyYXBzIjogWyLmvI/lhpnnp7DosJPjgIHokL3mrL7jgIHml6XmnJ/vvJrmoLzlvI/liIbnmb3nmb3kuKLlpLHvvIzliqjnrJTliY3lhYjliJfmoLzlvI/muIXljZXjgIIiLCAi5oqK5YCh6K6u5Lmm5YaZ5oiQ6YCa55+l44CB5oqK5YWs5byA5L+h5YaZ5oiQ5oql5ZGK77ya5paH56eN6K+t5rCU6ZSZ5L2N44CCIiwgIuato+aWh+mBl+a8j+mimOebruS7u+WKoe+8muimgeaxguWGmeS4ieeCueWPquWGmeS4pOeCue+8jOmAkOmhueWvueeFp+mimOebruaJk+WLvuOAgiJdLCAic3VtIjogIuWFrOaWh+WGmeS9nO+8muagvOW8j+Wbm+S7tuWll+OAgeato+aWh+S4ieauteW8j+OAgeimgee0oOm9kOWFqOOAgeivreawlOWQiOaWh+enjeOAgiIsICJxdWl6IjogW3sicyI6ICLlhazmlofokL3mrL7kuIDoiKzljIXmi6zvvJ8iLCAibyI6IFsi5L2c6ICF56yU5ZCNIiwgIuWPkeaWh+WNleS9jeWSjOaIkOaWh+aXpeacnyIsICLogZTns7vnlLXor53lkozpgq7nrrEiLCAi5qCH6aKY5ZKM56ew6LCTIl0sICJhIjogMSwgInciOiAi6JC95qy+5YaZ5Y+R5paH5Y2V5L2N5ZCN56ew5ZKM5oiQ5paH5pel5pyf77yM5L2N5LqO5q2j5paH5Y+z5LiL5pa544CC56yU5ZCN5LiN56ym5ZCI5YWs5paH6KeE6IyD77yM55S16K+d6YKu566x6KeG5paH56eN6ZyA6KaB77yM5qCH6aKY56ew6LCT5Zyo5paH6aaW44CCIn0sIHsicyI6ICLlhpnorrLor53nqL/ml7bvvIzor63oqIDpo47moLzlupTvvJ8iLCAibyI6IFsi5rOV6KiA5rOV6K+t77yM5p2h5paH5byPIiwgIuWPo+ivreWMluOAgeacieaEn+afk+WKm++8jOmAguWQiOacl+ivuyIsICLlpKfph4/mlbDmja7loIbnoIwiLCAi5paH6KiA5paH5Li65Li7Il0sICJhIjogMSwgInciOiAi6K6y6K+d56i/5piv6K+057uZ5ZCs5LyX5ZCs55qE77yM6KaB5Y+j6K+t5YyW44CB55+t5Y+l5aSa44CB5pyJ5oSf5p+T5Yqb44CC5p2h5paH5byP44CB5pWw5o2u5aCG56CM44CB5paH6KiA5paH6YO95LiN6YCC5ZCI546w5Zy66K6y6K+d44CCIn0sIHsicyI6ICLosIPnoJTmiqXlkYrmj5DnurLnmoTkuIDoiKznu5PmnoTmmK/vvJ8iLCAibyI6IFsi5qCH6aKY44CB56ew6LCT44CB6JC95qy+IiwgIuiwg+eglOiDjOaZr+OAgeiwg+eglOaDheWGteOAgemXrumimOWIhuaekOOAgeWvueetluW7uuiuriIsICLlvIDlpLTlj7flj6zjgIHnu5PlsL7nrb7lkI0iLCAi5pe26Ze05Zyw54K55Lq65ZGY6KaB5rGCIl0sICJhIjogMSwgInciOiAi6LCD56CU5oql5ZGK5oyJ6IOM5pmv44CB5oOF5Ya144CB6Zeu6aKY44CB5bu66K6u5bGV5byA77yM5o+Q57qy5YiX5piO5ZCE57qn5qCH6aKY5Y2z5Y+v44CC56ew6LCT6JC95qy+5piv5Lmm5L+h57G75qC85byP77yM5pe26Ze05Zyw54K55piv6YCa55+l6KaB57Sg44CCIn1dfSwgeyJpZCI6ICJMNjUiLCAibW9kIjogIueUs+iuuiIsICJ0aXRsZSI6ICLmlofnq6Dnq4vmhI/nu5PmnoQiLCAibWlucyI6IDI1LCAicmVhbCI6IHRydWUsICJpbnRybyI6IFsi5aSn5L2c5paH5YWI56uL5oSP5ZCO57uT5p6E77ya56uL5oSP5piv5Lit5b+D6K6654K577yM5b+F6aG757Sn5omj5p2Q5paZ5Li76aKY44CB6KeC54K55piO56Gu44CB5LiN5YGP6aKY44CC5p2Q5paZ6LCI5Z+65bGC5rK755CG77yM56uL5oSP5bCx5LiN6IO96LeR5Yiw56eR5oqA5Yib5paw77yb5p2Q5paZ5pyJ5aSa5Liq6KeS5bqm77yM6KaB6YCJ5pyA5qC45b+D55qE6YKj5Liq44CCIiwgIue7k+aehOaOqOiNkOS6lOauteW8j++8muW8gOWktOS6ruingueCue+8jOS4ieauteWIhuiuuueCueiuuuivge+8jOe7k+WwvuWNh+WNjuWRvOW6lOOAguWIhuiuuueCueS5i+mXtOaIluW5tuWIl+OAgeaIlumAkui/m+OAgeaIluato+WPjeWvueeFp++8jOS9huW/hemhu+WbtOe7leS4reW/g+iuuueCue+8jOS4jeiDveWQhOivtOWQhOivneOAgiJdLCAibWV0aG9kIjogWyLnq4vmhI/kuInmraXvvJror7vmnZDmlpnmipPpq5jpopHor43kuI7moLjlv4Ppl67popjvvIzliKTmlq3lkb3popjkurrmhI/lm77vvIznlKjkuIDlj6Xor53lhpnlh7rkuK3lv4Porrrngrnlubbmo4Dmn6XmmK/lkKbmtrXnm5bmnZDmlpnkuLvml6jjgIIiLCAi5qCH6aKY5Y2z6KeC54K577ya5qCH6aKY5pyA5aW955u05o6l5Lqu5piO5Lit5b+D6K6654K577yM5aaC4oCY5Lul5a6e5bmy5ouF5b2T5Lmm5YaZ5Z+65bGC562U5Y234oCZ77yM5LiN55So4oCY5rWF6LCI4oCZ4oCY6K664oCZ562J56m65rOb5qCH6aKY44CCIiwgIuWIhuiuuueCueaPkOeCvOazle+8muS7jumHjeimgeaAp+OAgemXrumimOOAgeWOn+WboOOAgeWvueetluetiee7tOW6puaLhuWIhu+8jOaIlueUqOKAmOaAneaDs+S4iuOAgeihjOWKqOS4iuOAgeWItuW6puS4iuKAmeW5tuWIl++8jOS/neivgeWxguasoeWIhuaYjuOAgiIsICLlvIDlpLTnu5PlsL7lkbzlupTvvJrlvIDlpLTlvJXmnZDmlpnkuq7op4LngrnvvIznu5PlsL7lm57miaPop4LngrnljYfljY7liLDml7bku6PkuI7kvb/lkb3vvIzpppblsL7kuI3ph43lpI3ljp/lj6XjgIIiXSwgImV4IjogeyJzIjogIuadkOaWmeS4u+mimOaYr+S5oeadkeaMr+WFtOS4reS6uuaJjeWbnua1ge+8jOS4i+WIl+eri+aEj+acgOWIh+mimOeahOaYr++8nyIsICJvIjogWyLnp5HmioDliJvmlrDlvJXpoobmnKrmnaUiLCAi5byV5omN6IKy5omN55WZ5omN77yM5Li65Lmh5p2R5oyv5YW05rOo5YWl5Lq65omN5rS75rC0IiwgIuWfjuW4guWMlui/m+eoi+S4jeWPr+mAhui9rCIsICLkv53miqTnlJ/mgIHnjq/looPliLvkuI3lrrnnvJMiXSwgImEiOiAxLCAidyI6ICJC57Sn5omj5Lq65omN5LiO5Lmh5p2R5oyv5YW05Y+M5qC45b+D44CCQeOAgUPjgIFE6Jm95piv5aW96K+d6aKY77yM5L2G5YGP56a75p2Q5paZ5Li76aKY77yM56uL5oSP5YGP6aKY5piv5L2c5paH5aSn5b+M44CCIn0sICJleDIiOiB7InMiOiAi5LiL5YiX5YiG6K6654K557uE5ZCI6YC76L6R5pyA5riF5pmw55qE5piv77yfIiwgIm8iOiBbIuimgemHjeinhuOAgeimgeWKquWKm+OAgeimgeWdmuaMgSIsICLmgJ3mg7PkuIrlh53ogZrlhbHor4bjgIHooYzliqjkuIrnnJ/mipPlrp7lubLjgIHliLbluqbkuIrkv53pmpzplb/mlYgiLCAi5pio5aSp44CB5LuK5aSp44CB5piO5aSp5ZCE6K+05LiA5q61IiwgIue7j+a1juOAgee7j+a1juOAgei/mOaYr+e7j+a1jiJdLCAiYSI6IDEsICJ3IjogIkLku47mgJ3mg7PjgIHooYzliqjjgIHliLbluqbkuInnu7TluqblubbliJflsZXlvIDvvIzlsYLmrKHliIbmmI7kuJTlhbHlkIzmlK/mkpHkuK3lv4PorrrngrnjgIJB56m65rOb6YeN5aSN77yMQ+aXtumXtOe6v+S4juiuuuivgeaXoOWFs++8jETph43lpI3ljZXkuIDjgIIifSwgInRyYXBzIjogWyLnq4vmhI/lgY/popjmiJbov4flpKfvvJrmnZDmlpnosIjlsI/kuovvvIznq4vmhI/llorlpKflj6Plj7fvvIzohLHnprvmnZDmlpnjgIIiLCAi5YiG6K6654K55LiO5Lit5b+D6K6654K55peg5YWz77ya5LiJ5q615ZCE5YaZ5LiA5Liq5Li76aKY77yM5paH56ug5pWj5p6244CCIiwgIuagh+mimOepuuazm++8muKAmOa1heiwiOaIkeeahOeci+azleKAmeS4jeS6ruingueCue+8jOiAg+WumOaKk+S4jeS9j+eri+aEj+OAgiJdLCAic3VtIjogIuS9nOaWh+eri+aEj+e0p+aJo+adkOaWmeOAgeagh+mimOS6ruingueCueOAgeS6lOauteW8j+e7k+aehOOAgeWIhuiuuueCueW5tuWIl+aIlumAkui/m+OAgiIsICJxdWl6IjogW3sicyI6ICLlpKfkvZzmlofkuK3lv4PorrrngrnlupTmlL7lnKjlk6rph4zmnIDphpLnm67vvJ8iLCAibyI6IFsi57uT5bC+5pyA5ZCO5LiA5Y+l5omN5Ye6546wIiwgIuagh+mimOWSjOW8gOWktOauteaYjuehruS6ruWHuiIsICLol4/lnKjorrrmja7kuYvkuK0iLCAi5LiN6ZyA6KaB5Lit5b+D6K6654K5Il0sICJhIjogMSwgInciOiAi5qCH6aKY5ZKM5byA5aS05Lqu5piO5Lit5b+D6K6654K577yM6ICD5a6Y5LiA55y85oqK5o+h56uL5oSP44CC6JeP552A5o6W552A5oiW57uT5bC+5omN5Ye6546w77yM5a655piT6KKr5Yik6KeC54K55LiN5piO44CCIn0sIHsicyI6ICLmnZDmlpnnu5nlh7rlpJrkuKrop5Lluqbml7bvvIznq4vmhI/lupTvvJ8iLCAibyI6IFsi5q+P5Liq6KeS5bqm6YO95YaZ5oiQ5Lit5b+D6K6654K5IiwgIumAieWPluacgOaguOW/g+inkuW6puehrueri+S4reW/g+iuuueCue+8jOWFtuS7luinkuW6puS9nOWIhuiuuueCuSIsICLpgb/lvIDmnZDmlpnoh6rpgInor53popgiLCAi5Y+q5YaZ6Ieq5bex5pyA54af5oKJ55qE6K+d6aKYIl0sICJhIjogMSwgInciOiAi5LiA56+H5L2c5paH5LiA5Liq5Lit5b+D6K6654K577yM5YW25LuW6KeS5bqm5Y+v5L2c5YiG6K6654K55pSv5pKR44CC5aSa5Liq5Lit5b+D562J5LqO5rKh5pyJ5Lit5b+D77yM6Ieq6YCJ6K+d6aKY562J5LqO5YGP6aKY44CCIn0sIHsicyI6ICLkupTmrrXlvI/n",
    "u5PmnoTmjIfnmoTmmK/vvJ8iLCAibyI6IFsi5LqU5q615Lu75oSP5YaF5a65IiwgIuW8gOWktOOAgeS4ieauteWIhuiuuueCueOAgee7k+WwviIsICLkupTmrrXpg73lhpnorrrmja4iLCAi5LqU5q616YO95YaZ5a+5562WIl0sICJhIjogMSwgInciOiAi5LqU5q615byP5Li65byA5aS05Lqu6KeC54K544CB5Lit6Ze05LiJ5q615YiG6K6654K56K666K+B44CB57uT5bC+5Y2H5Y2O5ZG85bqU77yM57uT5p6E5a6M5pW05bGC5qyh5riF5pmw77yM5piv6ICD5Zy656iz5aal6YCJ5oup44CCIn1dfSwgeyJpZCI6ICJMNjYiLCAibW9kIjogIueUs+iuuiIsICJ0aXRsZSI6ICLmlofnq6Dorrror4Hor63oqIAiLCAibWlucyI6IDI1LCAicmVhbCI6IHRydWUsICJpbnRybyI6IFsi6K666K+B5piv5L2c5paH55qE6KGA6IKJ77ya5YiG6K6654K55o+Q5Ye65ZCO6KaB55So6K665o2u5pSv5pKR77yM6K6y6YGT55CG5Yqg5pGG5LqL5a6e44CC5Y+q5ZaK5Y+j5Y+35rKh5pyJ6K665o2u5piv56m65rSe77yM5aCG56CM5LqL5L6L5rKh5pyJ5YiG5p6Q5piv572X5YiX44CC5aW955qE6K666K+B5piv6KeC54K544CB6K665o2u44CB5YiG5p6Q5LiJ6ICF57uT5ZCI44CCIiwgIuivreiogOimgeaxguinhOiMg+OAgeWHhuehruOAgeacieaWh+mHh+S9huS4jea1ruWkuO+8muWkmueUqOWKqOWuvuefreivreWSjOaOkuavlO+8jOWwkeeUqOe9kee7nOeUqOivreWSjOWPo+ivre+8m+W8leeUqOWQjeiogOimgeWHhuehru+8jOiusOS4jea4heeahOS4jeimgeehrOe8lu+8jOe8lumAoOWQjeiogOWSjOaVsOaNruaYr+ehrOS8pOOAgiJdLCAibWV0aG9kIjogWyLorrror4HkuInmraXvvJrmj5Dlh7rliIborrrngrnvvIzkuL7mnZDmlpnkuovkvovmiJblhbjlnovkuovkvovvvIzliIbmnpDkuovkvovlpoLkvZXor4HmmI7op4LngrnvvIzmnIDlkI7lm57miaPliIborrrngrnjgIIiLCAi6K665o2u6YCJ5oup77ya5LyY5YWI55So5p2Q5paZ5LqL5L6L77yM5YW25qyh55So54af55+l55qE5YW45Z6L5Lq654mp5LqL5Lu277yM5Y+k5LuK5Lit5aSW5pCt6YWN77yb5LiA5Liq5YiG6K6654K55LiA5Yiw5Lik5Liq6K665o2u6Laz5aSf77yM5LiN5aCG56CM44CCIiwgIuWIhuaekOWPpeaYr+WFs+mUru+8muS6i+S+i+WQjuW/hemhu+WGmeKAmOi/meWQr+ekuuaIkeS7rOKApuKApuKAmeKAmOato+aYr+WboOS4uuKApuKApuaJjeKApuKApuKAme+8jOaKiuS6i+S+i+S4juingueCuei/nui1t+adpeOAgiIsICLor63oqIDmiZPno6jvvJrlj6XlvI/plb/nn63nu5PlkIjvvIzpgILlvZPmjpLmr5Tlr7nlgbbvvJvkuI3nlKjigJjmiJHop4nlvpfigJnigJjlpKflrrbpg73nn6XpgZPigJnnrYnlj6Por63vvIzkuI3nvJbpgKDnu5/orqHmlbDmja7lkozpooblr7zkurrorrLor53jgIIiXSwgImV4IjogeyJzIjogIuS4i+WIl+iuuuivgeauteiQveacgOWujOaVtOeahOaYr++8nyIsICJvIjogWyLlrp7lubLlvojph43opoHvvIzmiJHku6zopoHlrp7lubLjgIIiLCAi5a6e5bmy5piv5oiQ5LqL5LmL5Z+644CC5p+Q5bmy6YOo5omO5qC55Lmh5p2R5aSa5bm077yM5bim6aKG5p2R5rCR5L+u6Lev5YW05Lia77yM5L2/6LSr5Zuw5p2R5Y+Y5a+M6KOV5p2R44CC6L+Z6K+05piO5ZSv5pyJ6ISa6LiP5a6e5Zyw44CB55yf5oqT5a6e5bmy77yM5omN6IO95oqK6JOd5Zu+5Y+Y5Li6546w5a6e44CCIiwgIuWunuW5suOAgeWunuW5suOAgeWGjeWunuW5su+8gSIsICLlvojlpJrkurrpg73or7Tlrp7lubLph43opoHjgIIiXSwgImEiOiAxLCAidyI6ICJC5YW35aSH5YiG6K6654K544CB5LqL5L6L44CB5YiG5p6Q5Zue5omj5LiJ6KaB57Sg44CCQeWPquacieWPo+WPt++8jEPph43lpI3lloror53vvIxE6K+J6K+45LyX5Lq65peg6K665o2u44CC5a6M5pW06K666K+B5b+F6aG75pyJ5o2u5pyJ5p6Q44CCIn0sICJleDIiOiB7InMiOiAi5L2c5paH5Lit5byV55So5ZCN6KiA5pe277yM5q2j56Gu5YGa5rOV5piv77yfIiwgIm8iOiBbIuiusOS4jea4heS5n+e8luS4gOWPpeaYvuW+l+acieaWh+mHhyIsICLlj6rlvJXnlKjnoa7liIforrDlvpfnmoTlkI3oqIDvvIzorrDkuI3muIXliJnnlKjoh6rlt7HnmoTor53ooajovr4iLCAi5aSn6YeP5aCG56CM5ZCN6KiA5Luj5pu/6K666K+BIiwgIuW8leeUqOe9kee7nOa1geihjOivreWFheW9k+WQjeiogCJdLCAiYSI6IDEsICJ3IjogIuW8leeUqOW/hemhu+WHhuehru+8jOe8lumAoOWQjeiogOaYr+ehrOS8pO+8m+WQjeiogOaYr+eCuee8gOS4jeiDveS7o+abv+iuuuivge+8jOe9kee7nOeUqOivreS4jeespuWQiOeUs+iuuuivreiogOinhOiMg+OAgiJ9LCAidHJhcHMiOiBbIuacieingueCueaXoOiuuuaNru+8mumAmuevh+WPo+WPt++8jOiAg+WumOWIpOepuua0nuOAgiIsICLmnInkuovkvovml6DliIbmnpDvvJrorrLlrozmlYXkuovnm7TmjqXkuIvkuIDmrrXvvIzkuovkvovkuI7op4LngrnohLHoioLjgIIiLCAi57yW6YCg5pWw5o2u5ZCN6KiA77ya6K6w5LiN5riF55qE5pWw5a2X44CB6K6y6K+d44CB5ZCN6KiA5LiA5b6L5LiN55So44CCIl0sICJzdW0iOiAi6K666K+B5YWs5byP77ya5YiG6K6654K55Yqg6K665o2u5Yqg5YiG5p6Q5Zue5omj77yb6K+t6KiA6KeE6IyD5YeG56Gu77yM5LiN57yW5LiN5aCG5LiN5Y+j6K+t44CCIiwgInF1aXoiOiBbeyJzIjogIuiuuuaNruS5i+WQjuWGmeWIhuaekOWPpeeahOS4u+imgeS9nOeUqOaYr++8nyIsICJvIjogWyLlh5HlrZfmlbAiLCAi5oqK5LqL5L6L5LiO6KeC54K56L+e5o6l6LW35p2l77yM5o+t56S66K+B5piO5YWz57O7IiwgIuWxleekuuaWh+mHhyIsICLph43lpI3op4LngrkiXSwgImEiOiAxLCAidyI6ICLliIbmnpDlj6Xop6Pph4rkuovkvovkuLrkvZXog73or4HmmI7op4LngrnvvIzmmK/orrror4HmiJDnq4vnmoTlhbPplK7jgILmsqHmnInliIbmnpDvvIzkuovkvovlj6rmmK/mlYXkuovnvZfliJfjgIIifSwgeyJzIjogIuS4i+WIl+ivreiogOacgOespuWQiOeUs+iuuuS9nOaWh+inhOiMg+eahOaYr++8nyIsICJvIjogWyLov5nkuovlhL/lkKfvvIznnJ/nmoTnibnliKvph43opoEiLCAi5Z+65bGC5rK755CG5LqL5YWz576k5LyX5YiH6Lqr5Yip55uK77yM5b+F6aG75oqT5a6e5oqT57uGIiwgInl5ZHPvvIzln7rlsYLmsrvnkIbnu53nu53lrZAiLCAi5oiR5Liq5Lq65oSf6KeJ5bqU6K+l6YeN6KeGIl0sICJhIjogMSwgInciOiAiQuinhOiMg+WHhuehruOAgeS5pumdouivreOAgkHlj6Por63ljJbvvIxD572R57uc55So6K+t77yMROS4u+ingumaj+aEj++8jOmDveS4jeespuWQiOeUs+iuuuivreiogOimgeaxguOAgiJ9LCB7InMiOiAi5LiA5Liq5YiG6K6654K55L2/55So6K665o2u55qE5oGw5b2T5pWw6YeP5piv77yfIiwgIm8iOiBbIui2iuWkmui2iuWlve+8jOWghua7oeaVtOautSIsICLkuIDliLDkuKTkuKrlhbjlnovorrrmja7vvIzliIbmnpDpgI/lvbsiLCAi5LiN55So6K665o2uIiwgIuWPqueUqOS4gOS4quWtlyJdLCAiYSI6IDEsICJ3IjogIuS4gOWIsOS4pOS4quWFuOWei+iuuuaNruWKoOmAj+W9u+WIhuaekO+8jOiDnOi/h+WghuegjOS6lOWFreS4quS6i+S+i+OAguiuuuivgemHjeWcqOivtOeQhua3seW6pu+8jOS4jeWcqOS6i+S+i+aVsOmHj+OAgiJ9XX1d"
]
