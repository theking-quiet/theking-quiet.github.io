# R8 rules for the release build.
# 2026-12-16 原生版：Capacitor/Capgo 已移除（MainActivity 与 ee.forgr.**
# 都不在 APK 里，旧 keep 规则一并删掉，避免 R8 对不存在的类报警）。
# 只保住入口 Activity；Compose/Material3 自带 consumer rules，
# 本 App 无反射序列化（org.json 手写解析），不需要额外 keep。
-keep class com.kaogong.app.ai.NativeActivity { *; }

# Keep line numbers so any future crash report stays readable.
-keepattributes SourceFile,LineNumberTable
