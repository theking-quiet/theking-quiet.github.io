# v177 知序大改检查账
- 答岸浅蓝白卡风:#F3F6FB底/白卡/#2563EB主色,双端强制浅色不随系统黑底
- 原生底栏:iOS系统TabView五项全显,安卓Material3 NavigationBar alwaysShowLabel;删手写浮岛(KgFloatingIslandTabBar/KgTabBarVisibility/安卓浮岛胶囊)
- 五页实际功能不砍:行测专项/模考、申论写作批改、学习继续/今日、课程带练、我的目标/统计/错题/收藏/新题/方法/设置/关于入口机检全在
- 二级页同风格:浅蓝底白卡全局卡片面统一;删英文眉题(00-04)
- 去双箭头蓝圈:我的页只留List系统箭头,图标补实义SF Symbol;安卓方法/新题字形换实义
- 名字知序:Info.plist/strings/学习页标题;梅花图标:iOS 1024 PNG补齐+安卓矢量五瓣梅花书页
- 删无用:浮岛代码、安卓appDarkColors/深色分支、英文眉题、未用动画import
- 机检:check_v177_all.py 35项 x5轮全PASS;git diff --check过;未本地编译未真机,CI双包待验
- 未推成:.github/workflows/ios-build.yml 图标步改本地梅花生成,GitHub连接器403(workflows权限),iOS包图标仍旧图待WorkBuddy/网页改workflow;安卓图标脚本已推本地梅花
