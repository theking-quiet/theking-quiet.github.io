import UIKit
import Capacitor
import HamsterKeyboardKit
import HamsterKit

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // 首次启动在后台部署踏梅输入法词库到 App Group(纯本地,零联网)
        DispatchQueue.global(qos: .utility).async { Self.deployKeyboardIfNeeded() }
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
        return ApplicationDelegateProxy.shared.application(app, open: url, options: options)
    }

    func application(_ application: UIApplication, continue userActivity: NSUserActivity, restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void) -> Bool {
        // Called when the app was launched with an activity, including Universal Links.
        // Feel free to add additional processing here, but if you want the App API to support
        // tracking app url opens, make sure to keep this call
        return ApplicationDelegateProxy.shared.application(application, continue: userActivity, restorationHandler: restorationHandler)
    }

    private static func deployKeyboardIfNeeded() {
        // App Group 容器取不到(签名改写/剥掉)就跳过,绝不拖崩宿主
        guard FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: "group.com.kaogong.app.ai") != nil else {
            NSLog("keyboard deploy skipped: app group unavailable"); return
        }
        let marker = FileManager.shareURL.appendingPathComponent(".taimei-ime-deployed")
        if FileManager.default.fileExists(atPath: marker.path) { return }
        do {
            try FileManager.initSandboxSharedSupportDirectory(override: true)
            var config = try HamsterConfigurationRepositories.shared
                .loadFromYAML(FileManager.hamsterConfigFileOnSandboxSharedSupport)
            config.general?.enableAppleCloud = false
            // 候选上限100->50:键盘扩展内存上限约50-60MB,降内存与翻页卡顿
            config.rime?.maximumNumberOfCandidateWords = 50
            try HamsterConfigurationRepositories.shared.saveToUserDefaultsOnDefault(config)
            try HamsterConfigurationRepositories.shared.saveToUserDefaults(config)
            try RimeContext().deployment(configuration: &config)
            // 部署校验:方案文件没落到App Group就不写标记,下次打开考公自动重试
            let schemaFile = FileManager.appGroupUserDataDirectoryURL
                .appendingPathComponent("default.custom.yaml")
            guard FileManager.default.fileExists(atPath: schemaFile.path) else {
                NSLog("keyboard deploy incomplete, will retry next launch"); return
            }
            try FileManager.default.createDirectory(at: FileManager.shareURL, withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: marker.path, contents: Data())
        } catch {
            NSLog("keyboard deploy failed: \(error)")
        }
    }
}
