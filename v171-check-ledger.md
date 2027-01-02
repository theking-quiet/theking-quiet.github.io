# v171 检查账
- iOS NativeApp.swift 目标差距卡弱项:链式 map/filter/sorted/prefix 拆为显式类型中间变量+循环+sort,修 CI type-check 超时(8330)。
- 双端版本号 v170->v171。安卓仅版本号。
- 检查:5 轮机检(版本号/链式已拆/显式类型/括号配平/diff 范围/红线词),结果见提交说明。未本地编译,待 CI。
