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
                // 全功能逻辑验收(模拟器):收藏/笔记/错题删除防云复活 + 各记录功能
                let st = Store(); st.syncEnabled = false
                var fails: [String] = []
                func check(_ name: String, _ ok: Bool) { lines.append("feat-\(name)=\(ok ? "ok" : "FAIL")"); if !ok { fails.append(name) } }
                let q = QuizQ(key: 999001, stem: "自测题干", options: ["甲", "乙"], answer: 0,
                              explain: "解析", material: nil, module: "综合", qid: 999001)
                let k = qKeyString(q.stem, q.options, q.answer)
                func cloudFav(note: String, ts: Double) -> [String: JSONValue] {
                    ["fav": .array([.object(["key": .string(k), "s": .string(q.stem),
                        "o": .array(q.options.map { .string($0) }), "a": .number(0),
                        "note": .string(note), "updatedAt": .number(ts), "qid": .number(999001)])]),
                     "wrong": .array([.object(["key": .string(k), "s": .string(q.stem),
                        "o": .array(q.options.map { .string($0) }), "a": .number(0), "qid": .number(999001)])])]
                }
                _ = st.toggleFav(q); check("fav-add", st.isFav(q.key))
                st.setNote(q, note: "我的笔记"); check("note-save", st.favItem(q.key)?.note == "我的笔记")
                st.setNote(q, note: "")
                st.applyCloudToLocal(cloudFav(note: "我的笔记", ts: 1))
                check("note-clear-no-resurrect", st.favItem(q.key)?.note == "")
                if let f = st.favItem(q.key) { st.removeFav(f) }
                st.applyCloudToLocal(cloudFav(note: "我的笔记", ts: 1))
                check("fav-remove-no-resurrect", !st.isFav(q.key))
                _ = st.toggleFav(q); check("fav-readd", st.isFav(q.key))
                _ = st.toggleFav(q); check("fav-toggle-off", !st.isFav(q.key))
                let done0 = st.doneCount
                st.recordQuizQ(q, correct: false)
                check("quiz-record-wrong", st.doneCount == done0 + 1 && st.wrong.contains { $0.qid == q.key })
                if let w = st.wrong.first(where: { $0.qid == q.key }) { st.removeWrong(w) }
                st.applyCloudToLocal(cloudFav(note: "", ts: 1))
                check("wrong-remove-no-resurrect", !st.wrong.contains { $0.qid == q.key })
                st.checkinToday(); check("checkin", st.checkedToday)
                st.recordLesson(id: "L1", title: "自测课", score: 9, total: 10, passLine: 7)
                check("lesson", st.lessonProg["L1"]?.passed == true)
                st.recordMock(MockHistoryItem(day: todayString(), id: "selftest", title: "自测模考", score: 80, total: 120, perMod: [:]))
                check("mock", st.mockHistory.contains { $0.id == "selftest" })
                st.saveMockProgress(MockProgress(id: "selftest", title: "t", items: [], picked: [], idx: 0, deadline: nil, remaining: 60, paused: true, marked: []))
                check("mock-progress", st.mockProgress?.id == "selftest"); st.saveMockProgress(nil)
                st.recordShizheng(score: 5, total: 6, mode: "quiz", wrongIds: [1])
                check("shizheng", !st.szHistory.isEmpty)
                st.saveEssayDraft(id: "selftest", text: "草稿")
                check("essay-draft", st.essayDrafts["selftest"] == "草稿")
                st.saveEssayGrade(id: "selftest", grade: EssayGrade(scores: nil, total: 30, max: 40, feedback: "好", rewrite: "", raw: nil, day: todayString(), providerName: "selftest"))
                check("essay-grade", st.essayGrades["selftest"]?.total == 30)
                check("plan-day", dayNumber() >= 1 && dayNumber() <= 100 && daysToExam() >= 0)
                check("bili-path", kBiliStages.count == 6 && kBiliStages.flatMap { $0.items }.count == 24 && kBiliStages.flatMap { $0.items }.allSatisfy { $0.url.contains("bilibili.com/video/BV") })
                check("shenlun-tutorial", kShenlunTutorial.count == 8 && kShenlunTutorial.allSatisfy { $0.body.count > 150 })
                check("plan-tasks", kPlanTasks.count == 281 && (1...100).allSatisfy { !planTasks($0).isEmpty } && planTasks(14).count == 3 && planTasks(dayNumber()).allSatisfy { $0.minutes > 0 && !planAcceptance($0).isEmpty })
                check("cat-progress", st.doneOfCat("综合") >= 1 && st.accText(done: 10, right: 7).contains("70%"))
                st.setAutoNext(true); check("auto-next", st.autoNext); st.setAutoNext(false); check("auto-next-off", !st.autoNext); st.setAutoNext(true)
                check("qkey", qKeyString(q.stem, q.options, q.answer) == k && !k.isEmpty)
                st.saveEssayDraft(id: "selftest-empty", text: "")
                check("essay-empty-no-create", st.essayDrafts["selftest-empty"] == nil)
                check("acc-clamp", st.accText(done: 10, right: 12).contains("100%"))
                if let l1 = kLessons.first { check("passline-actual-total", lessonPassLine(l1, total: 5) == 4) }
                check("zero-next-lesson", lessonSequence().count == kLessons.count
                      && nextUnpassedLesson(passed: [])?.id == lessonSequence().first?.id
                      && nextUnpassedLesson(passed: Set(kLessons.map { $0.id })) == nil
                      && kZeroSteps.count == 5)
                lines.append("fails=\(fails.joined(separator: ","))")
                lines.append(hasRoot && fails.isEmpty ? "RESULT PASS" : "RESULT FAIL")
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
