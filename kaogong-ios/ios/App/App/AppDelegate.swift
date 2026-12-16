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
        // 标记带版本:部署逻辑/默认配置升级时改版本号,老装机自动重部署一次
        let marker = FileManager.shareURL.appendingPathComponent(".taimei-ime-deployed-v3")
        if FileManager.default.fileExists(atPath: marker.path) { return }
        // 键盘已自部署(预编译词库在 AppGroup)就别再编译/同步覆盖,免得冲掉已记词
        let tableBin = FileManager.appGroupUserDataDirectoryURL
            .appendingPathComponent("build/wanxiang_pure.table.bin")
        if FileManager.default.fileExists(atPath: tableBin.path) {
            try? FileManager.default.createDirectory(at: FileManager.shareURL, withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: marker.path, contents: Data())
            return
        }
        do {
            try FileManager.initSandboxSharedSupportDirectory(override: true)
            // 解压内置万象方案包到沙盒 userData;漏了这步 deployment 编译的是空目录,
            // 键盘能打开但无方案无候选(上游宿主 App 首次启动正是先做这步)
            try FileManager.initSandboxUserDataDirectory(override: true, unzip: true)
            var config = try HamsterConfigurationRepositories.shared
                .loadFromYAML(FileManager.hamsterConfigFileOnSandboxSharedSupport)
            config.general?.enableAppleCloud = false
            // 候选上限100->50:键盘扩展内存上限约50-60MB,降内存与翻页卡顿
            config.rime?.maximumNumberOfCandidateWords = 50
            // 重部署前先把 App Group 里已记的词(userdb/txt)拷回沙盒,别被新方案包覆盖掉
            config.rime?.overrideDictFiles = false
            try HamsterConfigurationRepositories.shared.saveToUserDefaultsOnDefault(config)
            try HamsterConfigurationRepositories.shared.saveToUserDefaults(config)
            let rime = RimeContext()
            try rime.deployment(configuration: &config)
            // 默认方案锁定万象:deployment 只取排序首个方案,纯包里多方案时可能选错
            if let wanxiang = rime.schemas.first(where: { $0.schemaId == "wanxiang_pure" }) {
                rime.selectSchemas = [wanxiang]
                rime.currentSchema = wanxiang
            }
            // 部署校验:没编译出任何方案就不写标记,下次打开考公自动重试
            let schemaFile = FileManager.appGroupUserDataDirectoryURL
                .appendingPathComponent("default.custom.yaml")
            guard !rime.schemas.isEmpty,
                  FileManager.default.fileExists(atPath: schemaFile.path) else {
                NSLog("keyboard deploy incomplete, will retry next launch"); return
            }
            try FileManager.default.createDirectory(at: FileManager.shareURL, withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: marker.path, contents: Data())
        } catch {
            NSLog("keyboard deploy failed: \(error)")
        }
    }
}
