#!/usr/bin/env python3
"""v177 知序大改机检:原生底栏/浅蓝白卡/知序梅花/去双箭头蓝圈/功能不砍。"""
import pathlib, sys
R = pathlib.Path(__file__).parent
def t(p): return (R/p).read_text(errors="ignore")
ios = t("kaogong-ios/ios/App/App/NativeApp.swift")
book = t("kaogong-ios/ios/App/App/KgBookshelfLayout.swift")
slice_ios = t("kaogong-ios/ios/App/App/KgXingceSlice.swift")
and_ = t("kaogong-ios/android/app/src/main/java/com/kaogong/app/ai/NativeActivity.kt")
checks = []
def ck(name, ok): checks.append((name, bool(ok)))
ck("ios_version_v177", 'kAppVersion = "v177"' in ios)
ck("and_version_v177", 'APP_VERSION = "v177"' in and_)
ck("ios_no_floating_island", "KgFloatingIslandTabBar" not in ios+book and "KgTabBarVisibility" not in ios+book)
ck("ios_native_tab_5", all(x in book for x in ["KgTabSpec.practice","KgTabSpec.essay","KgTabSpec.study","KgTabSpec.courses","KgTabSpec.mine"]) and ".tabItem" in book)
ck("ios_no_tabbar_hidden_shell", ".toolbar(.hidden, for: .tabBar)\n                .tabItem" not in book)
ck("and_native_navigationbar", "NavigationBar(containerColor = Color.White)" in and_ and "alwaysShowLabel = true" in and_)
ck("and_no_island_frac", "0.296f" not in and_ and "浮岛胶囊底栏" not in and_)
ck("light_only_ios", ".preferredColorScheme(.light)" in ios)
ck("light_only_and", "appDarkColors" not in and_ and "colorScheme = appLightColors()" in and_)
ck("daan_blue_ios", "0.145, green: 0.388, blue: 0.922" in ios)
ck("daan_blue_and", "0xFF2563EB" in and_ and "0xFFF3F6FB" in and_)
ck("white_cards_ios", "fill: Color = Color.white" in ios)
ck("name_zhixu_ios", "<string>知序</string>" in t("kaogong-ios/ios/App/App/Info.plist"))
ck("name_zhixu_and", ">知序<" in t("kaogong-ios/android/app/src/main/res/values/strings.xml"))
ck("icon_ios_plum_script", "知序梅花图标" in t("kaogong-ios/scripts/zhixu_icon.py") and "zhixu_icon.py" in t(".github/workflows/ios-build.yml"))
ck("icon_and_plum", "知序梅花图标" in t("kaogong-ios/android/app/src/main/res/drawable-v24/ic_launcher_foreground.xml"))
ck("no_english_eyebrow", all(x not in ios+slice_ios+and_ for x in ["PERSONAL ARCHIVE","APTITUDE TEST","02 / STUDY","01 / ESSAY","03 / COURSES"]))
ck("mine_icons_real", "exclamationmark.circle.fill" in ios and "bookmark.fill" in ios and '?? "circle"' not in ios)
ck("mine_single_chevron", "只留 List 系统箭头" in ios)
# 功能不砍:五页实际功能入口仍在
for name, kw in [("行测专项","KgXingceHomeView"),("模考","MockListView"),("申论","EssayView"),("学习继续","KgStudyHomeView"),("课程","RepeatView"),("我的错题","WrongCategoryView"),("收藏","FavListView"),("统计","StatsDetailView"),("设置","MineSettingsDetailView"),("方法速查","MineMethodsDetailView"),("新题候选","MineCandidateDetailView")]:
    ck(f"feature_{name}", kw in ios+slice_ios)
for name, kw in [("and_模考","MockListView"),("and_申论","EssayView"),("and_课程","RepeatView"),("and_错题","WrongCategoryView"),("and_统计","StatsView")]:
    ck(name, kw in and_)
fails = [n for n, ok in checks if not ok]
for n, ok in checks: print(("PASS " if ok else "FAIL ") + n)
print(f"{len(checks)-len(fails)}/{len(checks)}")
sys.exit(1 if fails else 0)
