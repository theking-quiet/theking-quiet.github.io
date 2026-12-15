#!/usr/bin/env bash
# 把开源仓输入法(Hamster)键盘扩展整合进考公 iOS 工程。
# 隐私要求:键盘零联网。克隆锁定提交后打补丁:
#  - App Group 改为考公自己的 group.com.kaogong.app.ai
#  - 删除远程词库下载模型(RemoteResourceItem)与 iCloud 元数据下载(MetadataProvider)
#  - 删除 iCloud 同步拷贝逻辑与 deployment 里的 iCloud 分支
#  - 整合后 grep 自检:键盘代码图内不得出现 URLSession/URLRequest/socket 等网络 API
set -euo pipefail
if [ "$(uname)" != "Darwin" ]; then echo "skip keyboard setup (not macOS)"; exit 0; fi

HAMSTER_COMMIT="6fdc80b2bec64dd2f15d29f60e44c78f2b27b571"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="$ROOT/ios/App/HamsterIME"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

git clone --quiet https://github.com/imfuxiao/Hamster.git "$TMP/Hamster"
git -C "$TMP/Hamster" checkout --quiet "$HAMSTER_COMMIT"

# 默认手感对标苹果自带/ReRime:震动开(强度2)、按键音关、显示中英切换键
python3 - "$TMP/Hamster/Resources/SharedSupport/hamster.yaml" <<'YEOF'
import pathlib,sys
p=pathlib.Path(sys.argv[1]); s=p.read_text()
for a,b in [("enableHapticFeedback: false","enableHapticFeedback: true"),("hapticFeedbackIntensity: 3","hapticFeedbackIntensity: 2"),("enableKeySounds: true","enableKeySounds: false"),("displayChineseEnglishSwitchButton: false","displayChineseEnglishSwitchButton: true")]:
    assert a in s, a; s=s.replace(a,b)
p.write_text(s)
YEOF
# 构建词库包(仅下载数据文件:OpenCC词典/基础配置/wanxiang-mini方案,非代码)
(cd "$TMP/Hamster" && bash ./InputSchemaBuild.sh)

mkdir -p "$DEST/Packages" "$DEST/SharedSupport"
for p in HamsterKeyboardKit HamsterKit HamsterUIKit RimeKit; do
  rm -rf "$DEST/Packages/$p"
  cp -R "$TMP/Hamster/Packages/$p" "$DEST/Packages/$p"
  rm -rf "$DEST/Packages/$p/Tests"
done
rm -rf "$DEST/Frameworks"
cp -R "$TMP/Hamster/Frameworks" "$DEST/Frameworks"
cp "$TMP/Hamster/Resources/SharedSupport/SharedSupport.zip" "$DEST/SharedSupport/"
# 词库用最新版万象拼音 Pure v18.4.0(2026-12-12, amzxyz/rime-wanxiang),内置离线
curl -fsSL -o "$DEST/SharedSupport/wanxiang-mini.zip" \
  https://github.com/amzxyz/rime-wanxiang/releases/download/v18.4.0/rime-wanxiang-pure.zip

# Yams/ZIPFoundation 改本地包,避免 SPM checkout 的 build 目录导致 pod install clean 失败
git clone --quiet --depth 1 --branch 5.4.0 https://github.com/jpsim/Yams.git "$DEST/Packages/Yams"
git clone --quiet --depth 1 --branch 0.9.20 https://github.com/weichsel/ZIPFoundation.git "$DEST/Packages/ZIPFoundation"
rm -rf "$DEST/Packages/Yams/.git" "$DEST/Packages/Yams/build" "$DEST/Packages/ZIPFoundation/.git"
sed -i '' 's#\.package(url: "https://github.com/jpsim/Yams.git", from: "5.1.3")#.package(path: "../Yams")#' "$DEST/Packages/HamsterKeyboardKit/Package.swift" "$DEST/Packages/HamsterKit/Package.swift"
sed -i '' 's#\.package(url: "https://github.com/weichsel/ZIPFoundation.git", exact: "0.9.20")#.package(path: "../ZIPFoundation")#' "$DEST/Packages/HamsterKit/Package.swift"

python3 - "$DEST" <<'PYEOF'
import pathlib, re, sys
dest = pathlib.Path(sys.argv[1])

def patch(rel, fn):
    p = dest / rel
    s = p.read_text()
    s2 = fn(s)
    assert s2 != s, f"patch no-op: {rel}"
    p.write_text(s2)

# App Group / bundle id 改为考公自己的;iCloud ID 置空
patch("Packages/HamsterKit/Sources/Constants/HamsterConstants.swift", lambda s: s
    .replace("group.dev.fuxiao.app.Hamster", "group.com.kaogong.app.ai")
    .replace("iCloud.dev.fuxiao.app.hamsterapp", "")
    .replace("dev.fuxiao.app.Hamster.HamsterKeyboard", "com.kaogong.app.ai.keyboard"))

# 删除远程词库下载模型与 iCloud 元数据下载器(键盘图内无引用)
for rel in ["Packages/HamsterKit/Sources/Model/RemoteResourceItem.swift",
            "Packages/HamsterKit/Sources/Utilities/MetadataProvider.swift"]:
    (dest / rel).unlink()

# deployment():删 iCloud 分支;并改为 public 供宿主 App 首次启动部署词库
def fix_rime(s):
    s = re.sub(r"    // 如果开启 iCloud.*?\n    \}\n", "", s, flags=re.S, count=1)
    s = s.replace("func deployment(configuration:", "public func deployment(configuration:")
    return s
patch("Packages/HamsterKeyboardKit/Sources/RimeContext/RimeContext.swift", fix_rime)

# URL+:删 iCloud 地址扩展块(键盘图内无引用)
patch("Packages/HamsterKit/Sources/Extensions/URL+.swift",
      lambda s: re.sub(r"// MARK: iCloud 相关地址.*\Z", "", s, flags=re.S))

# FileManager+:删 iCloud 拷贝函数组(从 copyAppleCloud 注释到文件内该组结束)
def fix_fm(s):
    # 删除所有 AppleCloud 拷贝函数(含其上方注释行)
    s = re.sub(r"(  ///[^\n]*\n)?  static func \w*AppleCloud\w*\([^)]*\) throws \{.*?\n  \}\n", "", s, flags=re.S)
    s = s.replace("ToAppleCloud", "ToSandbox")
    assert "static func" not in s or "AppleCloud" not in s
    assert "iCloudSharedSupportURL" not in s and "iCloudUserDataURL" not in s
    # 闪退修复:shareURL 强制解包 App Group 容器,免费签名改写/剥掉
    # App Group 后 containerURL 返回 nil -> 启动即崩。取不到就退回沙盒目录,绝不崩。
    s = s.replace(
        """  static var shareURL: URL {
    FileManager.default.containerURL(
      forSecurityApplicationGroupIdentifier: HamsterConstants.appGroupName)!
      .appendingPathComponent("InputSchema")
  }""",
        """  static var shareURL: URL {
    if let group = FileManager.default.containerURL(
      forSecurityApplicationGroupIdentifier: HamsterConstants.appGroupName) {
      return group.appendingPathComponent("InputSchema")
    }
    return sandboxDirectory.appendingPathComponent("InputSchema", isDirectory: true)
  }""")
    assert "containerURL(\n      forSecurityApplicationGroupIdentifier: HamsterConstants.appGroupName)!" not in s
    return s
patch("Packages/HamsterKit/Sources/Extensions/FileManager+.swift", fix_fm)

# 同类强制解包一并容错:共享 UserDefaults 取不到退回 standard;CoreData 容器退回沙盒
patch("Packages/HamsterKit/Sources/Extensions/UserDefaults+.swift", lambda s: s.replace(
    "static let hamster = UserDefaults(suiteName: HamsterConstants.appGroupName)!",
    "static let hamster = UserDefaults(suiteName: HamsterConstants.appGroupName) ?? .standard"))
patch("Packages/HamsterKit/Sources/Persistent/PersistentController.swift", lambda s: s.replace(
    """    let storeURL = FileManager.default.containerURL(
      forSecurityApplicationGroupIdentifier: HamsterConstants.appGroupName)!
      .appendingPathComponent("\\(name).sqlite")""",
    """    let storeURL = (FileManager.default.containerURL(
      forSecurityApplicationGroupIdentifier: HamsterConstants.appGroupName)
      ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0])
      .appendingPathComponent("\\(name).sqlite")""").replace(
    'fatalError("Unresolved error \\(error), \\(error.userInfo)")',
    'NSLog("PersistentController load failed: \\(error)")'))
PYEOF

# 零联网自检:键盘代码图内禁止网络 API 与统计/上报 SDK
if grep -rnE "URLSession|URLRequest|Alamofire|NWConnection|CFSocket|dataTask|downloadTask|Firebase|Sentry|Crashlytics|umeng|bugly" \
    "$DEST/Packages" "$DEST/HamsterKeyboard" --include=*.swift --include=*.m --include=*.mm; then
  echo "ERROR: network/analytics API found in keyboard code" >&2; exit 1
fi
echo "keyboard setup OK: $(du -sh "$DEST" | cut -f1)"

# 提前 cap sync 并把错误发 annotation;随后清 DerivedData 让 workflow 的 cap sync 重跑
if ! (cd "$ROOT" && npx cap sync ios) > /tmp/capsync.log 2>&1; then
  msg=$(grep -iE "error:|failed|unable" /tmp/capsync.log | tail -4 | tr '\n' '|' | cut -c1-900)
  echo "::error::capsync-fail: $msg"
fi
rm -rf ~/Library/Developer/Xcode/DerivedData/App-*
# 预编译并把错误发 annotation(便于无登录查错);成功则 workflow 正式编译复用缓存外重编
if ! (cd "$ROOT" && xcodebuild -project ios/App/App.xcodeproj -scheme App -configuration Release -sdk iphoneos -derivedDataPath build/derived CODE_SIGNING_ALLOWED=NO) > /tmp/xcodebuild.log 2>&1; then
  msg=$(grep -E "error:" /tmp/xcodebuild.log | head -6 | tr '\n' '|' | cut -c1-950)
  echo "::error::xcodebuild-fail: $msg"
fi
if [ -n "${GITHUB_ENV:-}" ]; then echo "PATH=$ROOT/scripts/shim:$PATH" >> "$GITHUB_ENV"; fi
echo "keyboard setup done"
