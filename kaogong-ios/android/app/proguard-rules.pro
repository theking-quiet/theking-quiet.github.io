# R8 rules for the release build (2026-12-15).
# Capacitor's own consumer rules already keep @CapacitorPlugin classes and
# Plugin subclasses; the explicit keeps below are belt-and-braces for the
# two things that must never break: the activity entry point and the Capgo
# OTA updater (loaded by class name from capacitor.plugins.json).
-keep class com.kaogong.app.ai.MainActivity { *; }
-keep class com.kaogong.app.ai.NativeActivity { *; }
-keep class com.getcapacitor.** { *; }
-keep class ee.forgr.** { *; }

# Keep line numbers so any future crash report stays readable.
-keepattributes SourceFile,LineNumberTable
