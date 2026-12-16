import UIKit
import SwiftUI
import HamsterKit

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // 首次启动在后台部署踏梅输入法词库到 App Group(纯本地,零联网)
        DispatchQueue.global(qos: .utility).async { Self.deployKeyboardIfNeeded() }
        // 原生 SwiftUI 界面(替代 Capacitor 网页壳)
        let win = UIWindow(frame: UIScreen.main.bounds)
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
