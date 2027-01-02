#!/usr/bin/env python3
"""v165 五页功能布局与整体 UI 优化回归检查（机检，非真机验证）。"""
import os, re, subprocess, sys

ROOT = os.path.dirname(os.path.abspath(__file__))
IOS = os.path.join(ROOT, "kaogong-ios", "ios", "App", "App")
AND = os.path.join(ROOT, "kaogong-ios", "android", "app", "src", "main", "java", "com", "kaogong", "app", "ai")

def read(p):
    with open(p, encoding="utf-8", errors="replace") as f:
        return f.read()

NATIVE_SWIFT = read(os.path.join(IOS, "NativeApp.swift"))
SLICE_SWIFT = read(os.path.join(IOS, "KgXingceSlice.swift"))
SHELL_SWIFT = read(os.path.join(IOS, "KgBookshelfLayout.swift"))
NATIVE_KT = read(os.path.join(AND, "NativeActivity.kt"))

CHECKS = [
    ("版本不动(v165)", lambda: 'let kAppVersion = "v165"' in NATIVE_SWIFT and 'const val APP_VERSION = "v165"' in NATIVE_KT),
    ("安卓HomeToolCard左图标38+右箭头+圆角18", lambda: all(x in slice(NATIVE_KT, "fun HomeToolCard", "@Composable", 50) for x in ["size(38.dp)", 'Text("›"', "cardSurface(18.dp)"])),
    ("安卓EntryRow同规格38+右箭头+圆角18", lambda: all(x in slice(NATIVE_KT, "fun EntryRow", "@Composable", 40) for x in ["size(38.dp)", 'Text("›"', "cardSurface(18.dp)"])),
    ("安卓学习页单列独立卡+间距10", lambda: "spacedBy(10.dp)" in slice(NATIVE_KT, "fun HomeView(", "fun ExitReviewDueCard", 100)
        and "IntrinsicSize.Max" not in slice(NATIVE_KT, "fun HomeView(", "fun ExitReviewDueCard", 100)),
    ("安卓课程页去重复17sp标题+圆角18", lambda: 'Text("必修 48 课"' not in slice(NATIVE_KT, "fun RepeatView(", "fun CategoryListView", 180)
        and "cardSurface(18.dp)" in slice(NATIVE_KT, "fun RepeatView(", "fun CategoryListView", 180)),
    ("安卓申论页细边框0.5+圆角18", lambda: "border(0.5.dp" in slice(NATIVE_KT, "fun EssayView(", "fun EssayFollowCard", 260)
        and "RoundedCornerShape(18.dp)" in slice(NATIVE_KT, "fun EssayView(", "fun EssayFollowCard", 260)),
    ("安卓底栏悬浮毛玻璃+细边框", lambda: "alpha = 0.80f" in slice(NATIVE_KT, "bottomBar = {", "Scaffold", 60)
        and "border(0.5.dp" in slice(NATIVE_KT, "bottomBar = {", "Scaffold", 60)),
    ("iOS通用入口卡左图标38+右箭头+圆角18", lambda: all(x in slice(SLICE_SWIFT, "struct KgLegacyEntryCard", "// MARK: - 双账对齐", 60) for x in ["width: 38, height: 38", 'Text("›")', "cornerRadius(18)"])),
    ("iOS行测页英文小字00+模块卡左图标", lambda: "00 / APTITUDE TEST" in slice(SLICE_SWIFT, "struct KgXingceHomeView", "// MARK: - 题目分页列表", 120)
        and "width: 38, height: 38" in slice(SLICE_SWIFT, "struct KgXingceHomeView", "// MARK: - 题目分页列表", 120)),
    ("iOS行测模块教学示例未丢", lambda: 'Text("比如:\\(m.example)")' in slice(SLICE_SWIFT, "struct KgXingceHomeView", "// MARK: - 题目分页列表", 120)),
    ("iOS学习页去重复书架headline+间距10", lambda: 'Text("书架:点一本就开始练这一块")' not in slice(SLICE_SWIFT, "struct KgStudyHomeView", "// MARK: - 学习页其他", 120)
        and "spacing: 10" in slice(SLICE_SWIFT, "struct KgStudyHomeView", "// MARK: - 学习页其他", 120)),
    ("iOS五页主列表间距10", lambda: all("spacing: 10" in s for s in [
        slice(NATIVE_SWIFT, "struct HomeView: View", "struct CoachView", 40),
        slice(NATIVE_SWIFT, "struct RepeatView: View", "struct PracticeView", 30),
        slice(NATIVE_SWIFT, "struct PracticeView: View", "struct CategoryListView", 30),
        slice(NATIVE_SWIFT, "struct CourseSectionsView: View", "// MARK: -", 60),
    ])),
    ("iOS底栏毛玻璃规格", lambda: ".toolbarBackground(.ultraThinMaterial, for: .tabBar)" in SHELL_SWIFT),
    ("无账户赞助新增", lambda: not re.search(r"赞助|账户卡|VIP会员", branch_diff())),
    ("未触碰同步/题库/教学与计分逻辑", lambda: not re.search(r'^[+-][^+-].*(syncNow|recordQuizQ|APP_VERSION|kAppVersion|isIsolatedQ|flushIsoAnswers|correctIndex|saveAll\()',
        branch_diff(), re.M)),
]

def branch_diff():
    """对比本分支与 main 的差异（提交后仍可复跑）。"""
    try:
        return subprocess.check_output(["git", "diff", "-U0", "origin/main...HEAD", "--", "kaogong-ios/"],
                                       cwd=ROOT, text=True, stderr=subprocess.DEVNULL)
    except Exception:
        return subprocess.check_output(["git", "diff", "-U0", "--", "kaogong-ios/"], cwd=ROOT, text=True)

def slice(text, start, end, max_lines=100):
    i = text.find(start)
    if i < 0:
        return ""
    j = text.find(end, i + len(start))
    seg = text[i:] if j < 0 else text[i:j]
    return "\n".join(seg.splitlines()[:max_lines])

def main():
    for rnd in range(1, 6):
        passed = 0
        failed = []
        for name, fn in CHECKS:
            try:
                ok = fn()
            except Exception as e:
                ok = False
                name += f"({e})"
            if ok:
                passed += 1
            else:
                failed.append(name)
        print(f"Round {rnd}: {passed}/{len(CHECKS)} PASS" + (f" FAIL={failed}" if failed else ""))
        if failed:
            sys.exit(1)
    print("ALL 5 ROUNDS PASS")

if __name__ == "__main__":
    main()
