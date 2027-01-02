# v172 检查账
- 修 iOS CI NativeApp.swift:8327 closure control flow cannot ViewBuilder：TargetGapCardView 逻辑拆到 computed var（doneN/accPct/mock/xzNow）+ weakList() 函数，body 只剩 let weak + VStack。
- 双端版本号 v171→v172。
- 机检 5 轮每轮 6/6 PASS：版本号、weakList、mock 类型 MockHistoryItem、body 无 var/for/while 控制流、卡片括号配平、安卓版本号。
- 未本地编译（无 Xcode），待 CI 验证 ipa；未真机。
