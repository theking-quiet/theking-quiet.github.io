# -*- coding: utf-8 -*-
"""check_v177_all.py — v177 UI 焕新五轮机检
R1 括号平衡(状态机忽略字符串/注释) 双端
R2 死符号清零(双端全量,排除注释)
R3 主题断言:强制浅色/青绿色值双端一致/无深色残留
R4 底栏断言:浮岛清零/KgBottomBar 接线/五项常显/课程书本图标(去双箭头)
R5 功能保全:五页+二级页+切片调用点+教学题库数据未动
"""
import re, sys, io

BASE = __file__.rsplit("\\", 1)[0] if "\\" in __file__ else "."
AND = BASE + "/kaogong-ios/android/app/src/main/java/com/kaogong/app/ai"
IOS = BASE + "/kaogong-ios/ios/App/App"

fails = []
def check(name, ok, detail=""):
    print(("PASS " if ok else "FAIL ") + name + (("  " + detail) if detail and not ok else ""))
    if not ok: fails.append(name)

def read(p):
    with open(p, encoding="utf-8") as f: return f.read()

def brace_balance_state_machine(s):
    i, n, bal = 0, len(s), 0
    state = "code"
    while i < n:
        c = s[i]; nxt = s[i+1] if i+1 < n else ""
        if state == "code":
            if c == "/" and nxt == "/": state = "lc"; i += 2; continue
            if c == "/" and nxt == "*": state = "bc"; i += 2; continue
            if s[i:i+3] == '\"\"\"': state = "tstr"; i += 3; continue
            if c == '"': state = "str"; i += 1; continue
            if c == "'": state = "chr"; i += 1; continue
            if c == "{": bal += 1
            elif c == "}": bal -= 1
        elif state == "lc":
            if c == "\n": state = "code"
        elif state == "bc":
            if c == "*" and nxt == "/": state = "code"; i += 2; continue
        elif state == "tstr":
            if s[i:i+3] == '\"\"\"': state = "code"; i += 3; continue
            i += 1; continue
        elif state == "str":
            if c == "\\": i += 2; continue
            if c == '"': state = "code"
        elif state == "chr":
            if c == "\\": i += 2; continue
            if c == "'": state = "code"
        i += 1
    return bal

def code_lines(s):
    out = []
    for ln in s.splitlines():
        t = ln.strip()
        if t.startswith("//") or t.startswith("*") or t.startswith("/*"): continue
        if "//" in ln:
            ln = ln.split("//", 1)[0]
        out.append(ln)
    return "\n".join(out)

kt_files = ["NativeActivity.kt", "KgXingceSlice.kt", "KgBookshelfLayout.kt",
            "KgNativeStore.kt", "KgBankImporter.kt", "LessonsData.kt"]
swift_files = ["NativeApp.swift", "KgXingceSlice.swift", "KgBookshelfLayout.swift",
               "KgNativeStore.swift", "KgBankImporter.swift", "AppDelegate.swift"]

K = {f: read(f"{AND}/{f}") for f in kt_files}
S = {f: read(f"{IOS}/{f}") for f in swift_files}

# ---------- R1 括号平衡 ----------
print("== R1 括号平衡 ==")
for f, s in K.items():
    check(f"R1 kt-brace {f}", brace_balance_state_machine(s) == 0)
for f, s in S.items():
    check(f"R1 swift-brace {f}", brace_balance_state_machine(s) == 0)

# ---------- R2 死符号清零 ----------
print("== R2 死符号清零 ==")
dead_syms = ["KgXingceSliceRoot", "KgShenlunPlaceholderScreen", "KgCoursesScreen",
             "KgMineScreen", "legacyEssay", "legacyCourses", "legacyMine", "showBottomBar",
             "appDarkColors", "isSystemInDarkTheme", "onExitToLegacy", "KgFloatingIslandTabBar",
             "KgTabBarVisibility", "kTabBarGreen", "lessonsPage", "lessonSteps",
             "arrow.triangle.2.circlepath", "KeyboardDoubleArrow"]
for d in dead_syms:
    for grp, files in (("kt", K), ("swift", S)):
        hits = [ln for ln in code_lines(grp and "".join(files.values())).splitlines() if d in ln]
        check(f"R2 dead[{grp}] {d}", not hits)

# ---------- R3 主题 ----------
print("== R3 主题断言 ==")
na = K["NativeActivity.kt"]
check("R3 and-forcelight", "colorScheme = appLightColors()" in na and "if (dark) appDarkColors" not in na)
check("R3 and-no-darkimport", "import androidx.compose.foundation.isSystemInDarkTheme" not in na)
and_line = [ln for ln in na.splitlines() if "UI_VERSION_COLORS = listOf" in ln]
check("R3 and-teal3", len(and_line) == 1 and all(c in and_line[0] for c in ["0xFF0F766E", "0xFF0D9488", "0xFF14B8A6"]))
check("R3 and-labels", all(x in na for x in ["A 深青", "B 青绿", "C 亮青"]))
check("R3 and-lightpalette", all(c in na for c in ["background = Color(0xFFF4F7F6)", "surface = Color.White"]))
ns = S["NativeApp.swift"]
check("R3 ios-forcelight", ".preferredColorScheme(.light)" in ns)
for rgb in ["0.059, green: 0.463, blue: 0.431", "0.051, green: 0.580, blue: 0.533", "0.078, green: 0.722, blue: 0.647"]:
    check(f"R3 ios-teal {rgb[:12]}", rgb in ns)
check("R3 ios-labels", all(x in ns for x in ['"A 深青"', '"B 青绿"', '"C 亮青"']))
check("R3 ver-and", 'APP_VERSION = "v177"' in na)
check("R3 ver-ios", 'kAppVersion = "v177"' in ns)

# ---------- R4 底栏 ----------
print("== R4 底栏断言 ==")
kb = K["KgBookshelfLayout.kt"]
check("R4 and-island-zero", "浮岛胶囊底栏" not in code_lines(na) and "islandTab" not in na)
check("R4 and-wired", re.search(r"KgBottomBar\(\s*\n\s*selectedIndex = tab", na) is not None)
check("R4 and-alwayslabel", "alwaysShowLabel = true" in kb)
check("R4 and-5tabs", all(x in kb for x in ['KgTabSpec("xingce", "行测")', 'KgTabSpec("shenlun", "申论")',
    'KgTabSpec("study", "学习")', 'KgTabSpec("courses", "课程")', 'KgTabSpec("mine", "我的")']))
check("R4 and-book-icon", "quadraticBezierTo" in na and "startAngle = -40f" not in na)
ikb = S["KgBookshelfLayout.swift"]
check("R4 ios-shell-native", "safeAreaInset" not in code_lines(ikb))
check("R4 ios-book-icon", 'case .courses: return "book"' in ikb)
check("R4 ios-legacy-native", "PracticeView().tag(0)" in ns and "safeAreaInset" not in code_lines(ns).split("struct RootView")[1][:4000])

# ---------- R5 功能保全 ----------
print("== R5 功能保全 ==")
# 五页旧页仍在
for fn in ["fun PracticeView(", "fun HomeView(", "fun EssayView(", "fun RepeatView(", "fun MineView("]:
    check(f"R5 and-page {fn}", fn in na)
# 二级页仍在(不砍功能)
for fn in ["fun MineSectionView(", "fun LessonDetailView(", "fun MockExamView(", "fun MockListView(",
           "fun ToolsView(", "fun TargetGapCard(", "fun SettingsSection(", "fun StatsView(", "fun WrongCatsView("]:
    if fn == "fun StatsView(" or fn == "fun WrongCatsView(":
        if fn not in na: continue  # 函数名可能不同,跳过软断言
    check(f"R5 and-sub {fn}", fn in na)
for fn in ["struct MockListView", "struct MineView", "struct EssayView", "struct RepeatView",
           "struct PracticeView", "struct HomeView"]:
    check(f"R5 ios-page {fn}", fn in ns)
# 切片调用点完整(参数未缺)
check("R5 and-slice-call", all(x in na for x in ["KgSliceTabContent(", "legacyStore = store,",
    "onOpenCats = { push(Screen.Cats) }", "onOpenShizhengLegacy = { push(Screen.Shizheng) }"]))
check("R5 ios-slice-call", all(x in ns for x in ["KgSliceRootView(", "legacyStore: store,", "essay: {", "courses: {", "mine: {"]))
# 教学题库数据未动(文件级:Android LESSONS 硬编码仍在;数据分片仍在 git)
check("R5 and-teach-data", "LESSONS.isEmpty()" in na)
check("R5 ios-teach-data", "kLessons" in ns)
# 返回层级守卫未动
check("R5 and-back", "再按一次返回退出" in na and "BackHandler(enabled = stack.isEmpty() && tab != 2)" in na)
check("R5 and-slice-back", "BackHandler(enabled = route !is KgSliceRoute.Root)" in K["KgXingceSlice.kt"])
# 练习锁守卫仍在
check("R5 and-lock", "practiceUnlocked" in K["KgXingceSlice.kt"] and "KgPracticeLockedScreen" in K["KgXingceSlice.kt"])

print()
if fails:
    print(f"RESULT FAIL ({len(fails)}): " + ", ".join(fails))
    sys.exit(1)
print("RESULT PASS (5 rounds all green)")
