// KgBookshelfLayout.swift
// 拟入仓路径: kaogong-ios/ios/App/App/KgBookshelfLayout.swift
// 原生重构 P0 子任务 B:文库式布局组件(只借布局机制:书架网格/封面卡/阅读排版/继续阅读卡,
// 不复制任何第三方 GPL 代码,全部 SwiftUI 原创实现)。
// 数据一律参数传入,不依赖现有 Store / NativeApp.swift 里的类型,集成时由主管做映射。
// 未编译、未真机验证(见 CHECKS.md)。

import SwiftUI
import UIKit

// MARK: - 传入数据(值类型,集成层从课程/进度映射过来)

/// 书架上一门课的展示数据。progress 0...1(系统判断,不让用户点把握度)。
struct KgShelfLesson: Identifiable, Equatable {
    var id: String
    var title: String
    var humanLine: String          // 人话副标题:先说干嘛,术语后置
    var module: String             // 言语理解/判断推理/数量关系/资料分析/常识判断/政治理论/申论
    var progress: Double = 0
    var isRequired: Bool = true    // 必修/选修
    var isPassed: Bool = false
    var isLocked: Bool = false
}

/// 「继续学习」卡数据:一条线唯一主按钮,点下去直达下一步,不进二级页选卡。
struct KgContinueInfo: Equatable {
    var headline: String           // 例:继续第 12 课
    var humanLine: String          // 例:先看老师做一题,再照着做
    var buttonTitle: String        // 例:继续学习
    var progress: Double = 0       // 本轮总进度 0...1
    var progressText: String = ""  // 例:必修过关 11/48
}

// MARK: - 阅读排版规格

/// 阅读排版:字号/行距/边距三档预设,申论材料、时政、范文共用。
/// lineSpacing 为 SwiftUI 额外行距(pt),不是行高倍数。
struct KgReadingStyle: Equatable {
    var fontSize: CGFloat
    var lineSpacing: CGFloat
    var horizontalMargin: CGFloat
    var paragraphSpacing: CGFloat

    static let compact = KgReadingStyle(fontSize: 15, lineSpacing: 5, horizontalMargin: 16, paragraphSpacing: 8)
    static let standard = KgReadingStyle(fontSize: 17, lineSpacing: 8, horizontalMargin: 20, paragraphSpacing: 12)
    static let large = KgReadingStyle(fontSize: 20, lineSpacing: 11, horizontalMargin: 22, paragraphSpacing: 16)
}

// MARK: - 模块配色(封面脊色;按模块名取色,未知模块落灰蓝,不依赖外部资源)

enum KgModulePalette {
    static func color(for module: String) -> Color {
        switch module {
        case "言语理解", "言语理解与表达": return Color(red: 0.16, green: 0.45, blue: 0.55)
        case "判断推理", "图形推理": return Color(red: 0.35, green: 0.32, blue: 0.62)
        case "数量关系": return Color(red: 0.72, green: 0.42, blue: 0.18)
        case "资料分析": return Color(red: 0.13, green: 0.52, blue: 0.38)
        case "常识判断": return Color(red: 0.55, green: 0.45, blue: 0.16)
        case "政治理论": return Color(red: 0.62, green: 0.22, blue: 0.24)
        case "申论": return Color(red: 0.30, green: 0.30, blue: 0.34)
        default: return Color(red: 0.40, green: 0.46, blue: 0.52)
        }
    }
}

// MARK: - 继续学习卡(学习页首屏主卡)

struct KgContinueLearningCard: View {
    var info: KgContinueInfo
    var onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(info.headline)
                .font(.headline)
            Text(info.humanLine)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if !info.progressText.isEmpty {
                HStack(spacing: 8) {
                    ProgressView(value: min(max(info.progress, 0), 1))
                    Text(info.progressText)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize()
                }
            }
            Button(action: onContinue) {
                Text(info.buttonTitle)
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground))
        .cornerRadius(14)
    }
}

// MARK: - 书架式课程网格

/// 单张「书封」卡:左侧色脊 + 课名 + 人话行 + 进度条 + 必修/选修/过关/锁定标记。
struct KgShelfLessonCard: View {
    var lesson: KgShelfLesson

    var body: some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(KgModulePalette.color(for: lesson.module))
                .frame(width: 6)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(lesson.isRequired ? "必修" : "选修")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(KgModulePalette.color(for: lesson.module).opacity(0.15))
                        .cornerRadius(4)
                    if lesson.isPassed {
                        Label("已过关", systemImage: "checkmark.seal.fill")
                            .font(.caption2).foregroundColor(.green)
                    } else if lesson.isLocked {
                        Label("未解锁", systemImage: "lock.fill")
                            .font(.caption2).foregroundColor(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                Text(lesson.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(lesson.humanLine)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                ProgressView(value: min(max(lesson.progress, 0), 1))
                    .tint(KgModulePalette.color(for: lesson.module))
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 118)
        .background(Color(.secondarySystemBackground))
        .cornerRadius(12)
        .opacity(lesson.isLocked ? 0.55 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(lesson.title),\(lesson.humanLine)\(lesson.isLocked ? ",未解锁" : "")")
    }
}

/// 书架网格:自适应列宽(手机 2 列、平板更多),整页铺满不留大空白。
/// 锁定课也可点(onSelect 照常回调,由集成层决定弹说明还是直达),避免空按钮。
struct KgBookshelfGrid: View {
    var lessons: [KgShelfLesson]
    var onSelect: (KgShelfLesson) -> Void

    // 计算属性而非 private let:private 存储属性会把 memberwise init 拖成 private(Swift<6.4),
    // 跨文件 KgBookshelfGrid(lessons:onSelect:) 构造会报 initializer inaccessible。
    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 12)]
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(lessons) { lesson in
                Button { onSelect(lesson) } label: {
                    KgShelfLessonCard(lesson: lesson)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

// MARK: - 阅读页(材料/时政/范文排版)

/// 阅读排版视图:标题 + 副信息 + 正文分段(按空行切段),行距边距字号走 KgReadingStyle。
/// 正文可选中复制(申论划材料抄句子场景);不做翻页动画,滚动阅读优先。
struct KgReadingView: View {
    var title: String
    var subtitle: String = ""
    var bodyText: String
    var style: KgReadingStyle = .standard

    private var paragraphs: [String] {
        bodyText
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: style.paragraphSpacing) {
                Text(title)
                    .font(.system(size: style.fontSize + 5, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, para in
                    Text(para)
                        .font(.system(size: style.fontSize))
                        .lineSpacing(style.lineSpacing)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, style.horizontalMargin)
            .padding(.vertical, 16)
        }
    }
}


// v167 浮岛让位底栏(参考 xiaxia-motion 动效库 MIT,只借参数/布局思路,原生重写):
// 悬浮小岛,选中项变宽露文字,其他只图标,宽度弹簧动画;减少动态时直接切换。
final class KgTabBarVisibility: ObservableObject {
    static let shared = KgTabBarVisibility()
    @Published var hideCount = 0
}
let kTabBarGreenTop = Color(red: 0.24, green: 0.81, blue: 0.49)   // #3DCF7D
let kTabBarGreenBottom = Color(red: 0.12, green: 0.65, blue: 0.36) // #1FA65C
struct KgFloatingIslandTabBar: View {
    @Binding var selection: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var visibility = KgTabBarVisibility.shared
    var body: some View {
        if visibility.hideCount == 0 {
            GeometryReader { geo in
                HStack(spacing: 3) {
                    ForEach(KgTabSpec.allCases, id: \.rawValue) { spec in
                        let selected = selection == spec.rawValue
                        Button {
                            if reduceMotion { selection = spec.rawValue }
                            else { withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) { selection = spec.rawValue } }
                        } label: {
                            Group {
                                if selected {
                                    // v172 选中:绿底白字横排变宽
                                    HStack(spacing: 5) {
                                        Image(systemName: spec.systemImage).font(.system(size: 18, weight: .semibold))
                                        Text(spec.title).font(.system(size: 13, weight: .bold)).lineLimit(1)
                                    }
                                    .foregroundColor(.white)
                                } else {
                                    // v172 未选中:灰图标+灰字竖排,五项全可见
                                    VStack(spacing: 2) {
                                        Image(systemName: spec.systemImage).font(.system(size: 18, weight: .medium))
                                        Text(spec.title).font(.system(size: 10, weight: .medium)).lineLimit(1)
                                    }
                                    .foregroundColor(.secondary)
                                }
                            }
                            .frame(width: max(44, geo.size.width * (selected ? 0.296 : 0.176) - 5), height: 52)
                            .background(selected ? AnyShapeStyle(LinearGradient(colors: [kTabBarGreenTop, kTabBarGreenBottom], startPoint: .leading, endPoint: .trailing)) : AnyShapeStyle(Color.clear))
                            .clipShape(Capsule())
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(spec.title)
                        .accessibilityAddTraits(selected ? [.isSelected] : [])
                    }
                }
                .padding(5)
                .background(.regularMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.primary.opacity(0.08), lineWidth: 0.5))
                .shadow(color: Color.black.opacity(0.10), radius: 12, y: 5)
            }
            .frame(height: 62)
            .padding(.horizontal, 14)
            .padding(.bottom, 6)
            .transition(.opacity)
        } else {
            Color.clear.frame(height: 0)
        }
    }
}

// MARK: - 底栏五大项规格(行测/申论/学习中间默认/课程/我的)

/// 底栏规格与现行 v141 一致:顺序与 tag 不可乱改(集成层 selectedTab 默认 2=学习)。
enum KgTabSpec: Int, CaseIterable {
    case practice = 0   // 行测
    case essay = 1      // 申论
    case study = 2      // 学习(中间,默认选中)
    case courses = 3    // 课程
    case mine = 4       // 我的

    static let defaultTab: KgTabSpec = .study

    var title: String {
        switch self {
        case .practice: return "行测"
        case .essay: return "申论"
        case .study: return "学习"
        case .courses: return "课程"
        case .mine: return "我的"
        }
    }

    var systemImage: String {
        switch self {
        case .practice: return "pencil.and.list.clipboard"
        case .essay: return "doc.text"
        case .study: return "house"
        case .courses: return "arrow.triangle.2.circlepath"
        case .mine: return "person"
        }
    }
}

/// 五页壳:集成时把现有五页塞进来即可,底栏顺序/tag/默认页由规格保证。
/// 例:KgFiveTabShell(selection: $tab) { PracticeView() } essay: { EssayView() } ...
/// 计时不单独占底栏:模拟考试在行测页内点进自动计时(集成层负责,本壳不加计时入口)。
struct KgFiveTabShell<Practice: View, Essay: View, Study: View, Courses: View, Mine: View>: View {
    @Binding var selection: Int
    @ViewBuilder var practice: () -> Practice
    @ViewBuilder var essay: () -> Essay
    @ViewBuilder var study: () -> Study
    @ViewBuilder var courses: () -> Courses
    @ViewBuilder var mine: () -> Mine

    var body: some View {
        TabView(selection: $selection) {
            practice().toolbar(.hidden, for: .tabBar)
                .tabItem { Label(KgTabSpec.practice.title, systemImage: KgTabSpec.practice.systemImage) }
                .tag(KgTabSpec.practice.rawValue)
            essay().toolbar(.hidden, for: .tabBar)
                .tabItem { Label(KgTabSpec.essay.title, systemImage: KgTabSpec.essay.systemImage) }
                .tag(KgTabSpec.essay.rawValue)
            study().toolbar(.hidden, for: .tabBar)
                .tabItem { Label(KgTabSpec.study.title, systemImage: KgTabSpec.study.systemImage) }
                .tag(KgTabSpec.study.rawValue)
            courses().toolbar(.hidden, for: .tabBar)
                .tabItem { Label(KgTabSpec.courses.title, systemImage: KgTabSpec.courses.systemImage) }
                .tag(KgTabSpec.courses.rawValue)
            mine().toolbar(.hidden, for: .tabBar)
                .tabItem { Label(KgTabSpec.mine.title, systemImage: KgTabSpec.mine.systemImage) }
                .tag(KgTabSpec.mine.rawValue)
        }
        // v167 浮岛让位:系统底栏隐藏,悬浮小岛接管(顺序/tag/默认页不变)
        .safeAreaInset(edge: .bottom, spacing: 0) { KgFloatingIslandTabBar(selection: $selection) }
    }
}
