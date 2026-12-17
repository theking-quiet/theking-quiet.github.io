import UIKit
import SwiftUI

// 纯考公 App(2026-12-17 用户决定删除踏梅输入法键盘扩展):
// 无键盘扩展、无 App Group、无词库部署,签名不再需要保留 App Group。
@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let win = UIWindow(frame: UIScreen.main.bounds)
        win.rootViewController = UIHostingController(rootView: RootView())
        win.makeKeyAndVisible()
        window = win
        #if DEBUG
        // CI 模拟器验收:--app-selftest 时等首页渲染后写结果+截图到 Documents
        if ProcessInfo.processInfo.arguments.contains("--app-selftest") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak win] in
                guard let win else { return }
                let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                var lines = ["app-selftest"]
                let hasRoot = win.rootViewController != nil && win.bounds.width > 0
                lines.append("rootView=\(hasRoot ? "ok" : "missing")")
                lines.append("window=\(Int(win.bounds.width))x\(Int(win.bounds.height))")
                let renderer = UIGraphicsImageRenderer(bounds: win.bounds)
                let img = renderer.image { _ in win.drawHierarchy(in: win.bounds, afterScreenUpdates: true) }
                if let png = img.pngData() {
                    try? png.write(to: docs.appendingPathComponent("app-selftest-home.png"))
                    lines.append("screenshotBytes=\(png.count)")
                } else {
                    lines.append("screenshotBytes=0")
                }
                lines.append(hasRoot ? "RESULT PASS" : "RESULT FAIL")
                try? lines.joined(separator: "\n").write(
                    to: docs.appendingPathComponent("app-selftest-result.txt"),
                    atomically: true, encoding: .utf8)
            }
        }
        #endif
        return true
    }

    func applicationWillResignActive(_ application: UIApplication) {}
    func applicationDidEnterBackground(_ application: UIApplication) {}
    func applicationWillEnterForeground(_ application: UIApplication) {}
    func applicationDidBecomeActive(_ application: UIApplication) {}
    func applicationWillTerminate(_ application: UIApplication) {}

    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        return true
    }

    func application(_ application: UIApplication, continue userActivity: NSUserActivity, restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void) -> Bool {
        return true
    }
}
