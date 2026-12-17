import UIKit
import SwiftUI
import HamsterKit
#if DEBUG
import HamsterKeyboardKit
#endif

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // 首次启动在后台部署踏梅输入法词库到 App Group(纯本地,零联网)
        DispatchQueue.global(qos: .utility).async { Self.deployKeyboardIfNeeded() }
        // 原生 SwiftUI 界面(替代 Capacitor 网页壳)
        let win = UIWindow(frame: UIScreen.main.bounds)
        #if DEBUG
        // CI 模拟器键盘验收:--keyboard-selftest 时嵌入真实键盘 VC 跑出字/记词/表情
        if ProcessInfo.processInfo.arguments.contains("--keyboard-selftest") {
            win.rootViewController = KeyboardSelfTestViewController()
            win.makeKeyAndVisible()
            window = win
            return true
        }
        #endif
        win.rootViewController = UIHostingController(rootView: RootView())
        win.makeKeyAndVisible()
        window = win
        return true
    }

    func applicationWillResignActive(_ application: UIApplication) {
        // Sent when the application is about to move from active to inactive state. This can occur for certain types of temporary interruptions (such as an incoming phone call or SMS message) or when the user quits the application and it begins the transition to the background state.
        // Use this method to pause ongoing tasks, disable timers, and invalidate graphics rendering callbacks. Games should use this method to pause the game.
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        // Use this method to release shared resources, save user data, invalidate timers, and store enough application state information to restore your application to its current state in case it is terminated later.
        // If your application supports background execution, this method is called instead of applicationWillTerminate: when the user quits.
    }

    func applicationWillEnterForeground(_ application: UIApplication) {
        // Called as part of the transition from the background to the active state; here you can undo many of the changes made on entering the background.
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        // Restart any tasks that were paused (or not yet started) while the application was inactive. If the application was previously in the background, optionally refresh the user interface.
    }

    func applicationWillTerminate(_ application: UIApplication) {
        // Called when the application is about to terminate. Save data if appropriate. See also applicationDidEnterBackground:.
    }

    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        // Called when the app was launched with a url. Feel free to add additional processing here,
        // but if you want the App API to support tracking app url opens, make sure to keep this call
        return true
    }

    func application(_ application: UIApplication, continue userActivity: NSUserActivity, restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void) -> Bool {
        // Called when the app was launched with an activity, including Universal Links.
        // Feel free to add additional processing here, but if you want the App API to support
        // tracking app url opens, make sure to keep this call
        return true
    }

    private static func deployKeyboardIfNeeded() {
        // 瘦身后词库三件 zip 只嵌键盘 appex 一份,键盘首次启动自部署
        // (ensureKeyboardData),宿主不再编译部署、也不读自己 bundle 的词库包。
        // 这里只做一件事:键盘已把预编译词库部署进 App Group 时写标记,
        // 纯观测、无副作用;容器取不到直接跳过,绝不拖崩宿主。
        guard FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: "group.com.kaogong.app.ai") != nil else {
            NSLog("keyboard deploy skipped: app group unavailable"); return
        }
        let marker = FileManager.shareURL.appendingPathComponent(".taimei-ime-deployed-v3")
        if FileManager.default.fileExists(atPath: marker.path) { return }
        let tableBin = FileManager.appGroupUserDataDirectoryURL
            .appendingPathComponent("build/wanxiang_pure.table.bin")
        if FileManager.default.fileExists(atPath: tableBin.path) {
            try? FileManager.default.createDirectory(at: FileManager.shareURL, withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: marker.path, contents: Data())
        }
    }
}

#if DEBUG
// MARK: - CI 模拟器键盘自测(仅 Debug,Release 包不含)
// 在宿主内嵌入与键盘扩展同一套 KeyboardInputViewController,程序化按键:
// 九键 T9 出候选 -> 空格上屏中文 -> 复打看候选/记词落盘 -> 表情面板点选上屏
// -> 返回九键(空白回归)。结果写 Documents/keyboard-selftest-result.txt,
// 各阶段截图写 Documents/keyboard-selftest-*.png,CI 取回验收。
// 注意:这跑的是键盘代码本身;系统级切换键盘/jetsam 仍需真机确认。
private final class SelfTestKeyboardVC: KeyboardInputViewController {
    var captureProxy: UITextDocumentProxy?
    override var textDocumentProxy: UITextDocumentProxy {
        captureProxy ?? super.textDocumentProxy
    }
}

final class KeyboardSelfTestViewController: UIViewController {
    private let statusLabel = UILabel()
    private let textView = UITextView()
    private let kb = SelfTestKeyboardVC()
    private var lines: [String] = []
    private var failures = 0

    private var docs: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        statusLabel.numberOfLines = 0
        statusLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        statusLabel.text = "键盘自测启动中…"
        textView.font = .systemFont(ofSize: 28)
        textView.layer.borderWidth = 1
        textView.layer.borderColor = UIColor.separator.cgColor
        kb.captureProxy = TextInputProxy(input: textView)
        addChild(kb)
        view.addSubview(statusLabel)
        view.addSubview(textView)
        view.addSubview(kb.view)
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        textView.translatesAutoresizingMaskIntoConstraints = false
        kb.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            statusLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            textView.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 12),
            textView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            textView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            textView.heightAnchor.constraint(equalToConstant: 90),
            kb.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            kb.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            kb.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        kb.didMove(toParent: self)
        Task { @MainActor in await self.run() }
    }

    private func log(_ s: String) {
        lines.append(s)
        NSLog("KBSELFTEST %@", s)
        statusLabel.text = lines.suffix(6).joined(separator: "\n")
        let body = lines.joined(separator: "\n") + "\n"
        try? body.write(to: docs.appendingPathComponent("keyboard-selftest-result.txt"),
                        atomically: true, encoding: .utf8)
    }

    private func check(_ name: String, _ ok: Bool, _ detail: String = "") {
        if !ok { failures += 1 }
        log("\(ok ? "PASS" : "FAIL") \(name) \(detail)")
    }

    private func sleep(_ sec: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(sec * 1_000_000_000))
    }

    private func snapshot(_ name: String) {
        view.layoutIfNeeded()
        let renderer = UIGraphicsImageRenderer(bounds: view.bounds)
        let img = renderer.image { _ in
            view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
        }
        if let data = img.pngData() {
            let url = docs.appendingPathComponent("keyboard-selftest-\(name).png")
            try? data.write(to: url)
            log("screenshot \(name) bytes=\(data.count)")
        } else {
            check("screenshot-\(name)", false, "png nil")
        }
    }

    private func allLabels(_ v: UIView) -> [String] {
        var out: [String] = []
        if let l = v as? UILabel, let t = l.text, !t.isEmpty { out.append(t) }
        if let b = v as? UIButton, let t = b.currentTitle, !t.isEmpty { out.append(t) }
        if let a = v.accessibilityLabel, !a.isEmpty { out.append(a) }
        for sub in v.subviews { out += allLabels(sub) }
        return out
    }

    private func findButton(_ v: UIView, title: String) -> UIButton? {
        if let b = v as? UIButton, b.currentTitle == title, b.bounds.width > 0, b.bounds.width < 90 {
            return b
        }
        for sub in v.subviews {
            if let hit = findButton(sub, title: title) { return hit }
        }
        return nil
    }

    private func tap(_ action: KeyboardAction) {
        kb.keyboardActionHandler.handle(.press, on: action)
        kb.keyboardActionHandler.handle(.release, on: action)
    }

    @MainActor
    private func tapNine(_ keys: [String]) async {
        for k in keys {
            tap(.chineseNineGrid(Symbol(char: k)))
            await sleep(0.35)
        }
    }

    @MainActor
    private func waitCandidates(timeout: Double) async -> [String] {
        var waited = 0.0
        while waited < timeout {
            let cands = kb.rimeContext.suggestions.map { $0.text }
            if !cands.isEmpty { return cands }
            await sleep(0.5)
            waited += 0.5
        }
        return kb.rimeContext.suggestions.map { $0.text }
    }

    @MainActor
    private func run() async {
        log("start keyboardType=\(kb.keyboardContext.keyboardType)")
        // 等键盘自部署词库(首次解压预编译包)完成
        let marker = docs.appendingPathComponent("InputSchema/.taimei-ime-v7")
        var waited = 0.0
        while !FileManager.default.fileExists(atPath: marker.path) && waited < 120 {
            await sleep(1)
            waited += 1
        }
        check("self-deploy", FileManager.default.fileExists(atPath: marker.path),
              "waited=\(Int(waited))s")
        await sleep(5) // 引擎启动+方案加载

        let labels = allLabels(kb.view)
        log("labels=\(labels.prefix(40).joined(separator: "|"))")
        check("ninegrid-visible",
              labels.contains("ABC") && labels.contains("DEF") && labels.contains("WXYZ") && labels.contains("重输"),
              "type=\(kb.keyboardContext.keyboardType)")
        view.layoutIfNeeded()
        log("kbHeight=\(Int(kb.view.bounds.height))")
        check("kb-height-intrinsic", kb.view.bounds.height > 200,
              "h=\(Int(kb.view.bounds.height)) (no fixed height, like system switch)")
        snapshot("01-ninegrid")

        // 你好 = nihao = 6 4 4 2 6
        await tapNine(["MNO", "GHI", "GHI", "ABC", "MNO"])
        var cands = await waitCandidates(timeout: 30)
        if cands.isEmpty {
            log("candidates empty, retry once")
            for _ in 0..<6 { tap(.backspace); await sleep(0.2) }
            await sleep(2)
            await tapNine(["MNO", "GHI", "GHI", "ABC", "MNO"])
            cands = await waitCandidates(timeout: 30)
        }
        log("candidates1=\(cands.prefix(10).joined(separator: "|")) input=\(kb.rimeContext.userInputKey)")
        check("candidates", !cands.isEmpty && cands.contains(where: { $0.contains("你") || $0.contains("好") }))
        snapshot("02-candidates")

        tap(.space)
        await sleep(1.5)
        let committed1 = textView.text ?? ""
        log("committed1=\(committed1)")
        check("commit-chinese",
              committed1.unicodeScalars.contains(where: { $0.value >= 0x4E00 && $0.value <= 0x9FFF })
              && !committed1.contains("64426"))
        snapshot("03-committed")

        // 复打同一词:候选仍出 + 记词落盘(userdb)
        await tapNine(["MNO", "GHI", "GHI", "ABC", "MNO"])
        let cands2 = await waitCandidates(timeout: 20)
        let rank = cands2.firstIndex(of: "你好").map { String($0) } ?? "none"
        log("candidates2=\(cands2.prefix(10).joined(separator: "|")) nihaoRank=\(rank)")
        check("retype-candidates", !cands2.isEmpty)
        tap(.space)
        await sleep(1.5)
        log("committed2=\(textView.text ?? "")")
        var userdb: [String] = []
        if let en = FileManager.default.enumerator(
            at: docs.appendingPathComponent("InputSchema"),
            includingPropertiesForKeys: [.fileSizeKey]) {
            for case let url as URL in en {
                let name = url.lastPathComponent.lowercased()
                if name.contains("userdb") || name == "user.yaml" {
                    let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                    userdb.append("\(url.lastPathComponent):\(size)")
                }
            }
        }
        log("userdb=\(userdb.joined(separator: "|"))")
        check("memory-userdb", !userdb.isEmpty)

        // 模拟系统切走再切回:摘掉键盘视图再挂回,viewWillAppear 重建根视图,
        // 高度仍须靠固有约束撑起(真机空白回归)
        kb.view.removeFromSuperview()
        await sleep(0.5)
        view.addSubview(kb.view)
        NSLayoutConstraint.activate([
            kb.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            kb.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            kb.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        kb.viewWillAppear(false)
        await sleep(1.5)
        view.layoutIfNeeded()
        let switchLabels = allLabels(kb.view)
        log("afterSwitchHeight=\(Int(kb.view.bounds.height)) labels=\(switchLabels.prefix(20).joined(separator: "|"))")
        check("system-switch-back", kb.view.bounds.height > 200 && switchLabels.contains("ABC"),
              "h=\(Int(kb.view.bounds.height))")
        snapshot("03b-switch-back")

        // 表情面板
        tap(.shortCommand(.emojiKeyboard))
        await sleep(1.5)
        let emojiLabels = allLabels(kb.view)
        log("emojiLabels=\(emojiLabels.prefix(30).joined(separator: "|")) type=\(kb.keyboardContext.keyboardType) h=\(Int(kb.view.bounds.height))")
        check("emoji-panel", emojiLabels.contains("常用") && emojiLabels.contains("😀"))
        snapshot("04-emoji")
        if let btn = findButton(kb.view, title: "😀") {
            btn.sendActions(for: .touchUpInside)
        } else {
            check("emoji-button", false, "not found")
        }
        await sleep(1)
        log("afterEmoji=\(textView.text ?? "")")
        check("emoji-commit", (textView.text ?? "").contains("😀"))
        snapshot("05-emoji-committed")

        // 返回九键:空白回归
        tap(.returnLastKeyboard)
        await sleep(1.5)
        let backLabels = allLabels(kb.view)
        log("backLabels=\(backLabels.prefix(30).joined(separator: "|")) type=\(kb.keyboardContext.keyboardType)")
        check("back-ninegrid", backLabels.contains("ABC") && backLabels.contains("WXYZ"))
        snapshot("06-back-ninegrid")


        // 长句候选:今天天气很好我们一起去吃饭(T9 546842684267443642696636947478244326)
        await tapNine(["JKL", "GHI", "MNO", "TUV", "GHI", "ABC", "MNO", "TUV", "GHI", "ABC", "MNO", "PQRS", "GHI", "GHI", "DEF", "MNO", "GHI", "ABC", "MNO", "WXYZ", "MNO", "MNO", "DEF", "MNO", "WXYZ", "GHI", "PQRS", "GHI", "PQRS", "TUV", "ABC", "GHI", "GHI", "DEF", "ABC", "MNO"])
        let longCands = await waitCandidates(timeout: 30)
        log("longCandidates=\(longCands.prefix(5).joined(separator: "|"))")
        check("long-sentence-candidates",
              !longCands.isEmpty && (longCands.first?.count ?? 0) >= 4,
              "first=\(longCands.first ?? "none")")
        snapshot("07-long-sentence")
        tap(.space)
        await sleep(1.5)
        log("longCommitted=\(textView.text ?? "")")

        log(failures == 0 ? "RESULT PASS" : "RESULT FAIL failures=\(failures)")
    }
}
#endif
