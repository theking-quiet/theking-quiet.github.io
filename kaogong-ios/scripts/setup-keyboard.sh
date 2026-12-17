#!/usr/bin/env bash
# 纯考公 App(2026-12-17 用户决定删除踏梅输入法键盘扩展)。
# 本脚本文件名保留(工作流按此名调用),内容已改为:
#  1) 自检工程内无键盘扩展/Hamster/App Group 引用
#  2) 预编译 Release 并把错误发 annotation
#  3) iOS 模拟器验收:Debug 构建 -> boot -> install -> --app-selftest 启动
#     -> 取回 Documents 结果与首页截图,确认无 PlugIns/appex,出 annotation
set -euo pipefail
if [ "$(uname)" != "Darwin" ]; then echo "skip (not macOS)"; exit 0; fi
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if grep -rnE "Hamster|HamsterKeyboard|group\.com\.kaogong|app-extension" \
    ios/App/App.xcodeproj/project.pbxproj ios/App/App/AppDelegate.swift \
    ios/App/App/NativeApp.swift ios/App/App/App.entitlements; then
  echo "::error::keyboard remnants found in project"
  exit 1
fi
echo "pure-app check OK: no keyboard extension / App Group"

rm -rf ~/Library/Developer/Xcode/DerivedData/App-*
if ! xcodebuild -project ios/App/App.xcodeproj -scheme App -configuration Release \
    -sdk iphoneos -derivedDataPath build/derived CODE_SIGNING_ALLOWED=NO \
    > /tmp/xcodebuild.log 2>&1; then
  msg=$(grep -E "error:" /tmp/xcodebuild.log | sed -n '1,6p' | tr '\n' '|' | cut -c1-950)
  echo "::error::xcodebuild-fail: $msg"
  exit 1
fi
echo "release prebuild OK"
APP_REL=$(find build/derived/Build/Products -name "App.app" -maxdepth 3 | head -1)
echo "release app=$APP_REL size=$(du -sh "$APP_REL" | cut -f1)"
if [ -d "$APP_REL/PlugIns" ]; then
  echo "::error::PlugIns present in release app: $(ls "$APP_REL/PlugIns" | tr '\n' ' ')"
  exit 1
fi
echo "no PlugIns/appex in release app OK"
if [ -n "${GITHUB_ENV:-}" ]; then echo "PATH=$ROOT/scripts/shim:$PATH" >> "$GITHUB_ENV"; fi

# iOS 模拟器验收
{
  echo "simulator app selftest $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  SIM_ID=$(xcrun simctl list devices available | grep -E "iPhone 1[567]" | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
  echo "sim_id=$SIM_ID"
  if [ -n "$SIM_ID" ] && perl -e 'alarm 900; exec @ARGV' xcodebuild \
      -project ios/App/App.xcodeproj -scheme App -configuration Debug \
      -sdk iphonesimulator -destination "id=$SIM_ID" \
      -derivedDataPath build/sim CODE_SIGNING_ALLOWED=NO > /tmp/simbuild.log 2>&1; then
    echo "sim_build=ok"
    APP=$(find build/sim/Build/Products -name "App.app" -maxdepth 3 | head -1)
    echo "app=$APP size=$(du -sh "$APP" | cut -f1)"
    ls "$APP/PlugIns" 2>/dev/null && echo "plugins=present" || echo "plugins=none"
    xcrun simctl boot "$SIM_ID" 2>/dev/null || true
    xcrun simctl bootstatus "$SIM_ID" -b 2>/dev/null || sleep 8
    xcrun simctl install "$SIM_ID" "$APP" && echo "sim_install=ok" || echo "sim_install=fail"
    BID=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Info.plist" 2>/dev/null)
    echo "bundle_id=$BID"
    xcrun simctl launch "$SIM_ID" "$BID" --app-selftest && echo "sim_launch=ok" || echo "sim_launch=fail"
    DATA=$(xcrun simctl get_app_container "$SIM_ID" "$BID" data 2>/dev/null)
    RESULT="$DATA/Documents/app-selftest-result.txt"
    for i in $(seq 1 30); do
      if [ -f "$RESULT" ] && grep -q "^RESULT" "$RESULT" 2>/dev/null; then break; fi
      sleep 2
    done
    echo "--- app selftest result ---"
    cat "$RESULT" 2>/dev/null || echo "no result file (timeout/crash)"
    ls -lh "$DATA/Documents/"app-selftest-*.png 2>/dev/null || echo "no screenshots"
    xcrun simctl io "$SIM_ID" screenshot "$ROOT/sim-screenshot.png" \
      && echo "sim_screenshot=ok $(stat -f%z "$ROOT/sim-screenshot.png") bytes" \
      || echo "sim_screenshot=fail"
    SUMMARY=$(grep -E "^(RESULT|rootView|window|screenshotBytes|feat-|fails)" "$RESULT" 2>/dev/null | tr '\n' ';' | cut -c1-900)
    if grep -q "^RESULT PASS" "$RESULT" 2>/dev/null && [ ! -d "$APP/PlugIns" ]; then
      echo "::notice::app-selftest PASS no-keyboard $SUMMARY"
    else
      echo "::error::app-selftest FAIL $SUMMARY"
    fi
  else
    echo "sim_build=fail"; grep -E "error:" /tmp/simbuild.log 2>/dev/null | sed -n '1,10p'
    echo "::error::app-selftest sim build fail"
  fi
} > "$ROOT/sim-test.txt" 2>&1 || true
cat "$ROOT/sim-test.txt"
echo "pure kaogong app setup done"
