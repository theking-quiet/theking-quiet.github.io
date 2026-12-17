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

# 默认九宫格拼音(只保留九键,无全拼26键入口),手感/外观照 iOS 原生九键:
# 震动关(用户要求)、按键音关、候选栏52高/候选字19、空格键面空白(原生式)。
# 轻量化(2026-12-17用户:比苹果UI重):底色提亮、功能键灰减淡、阴影减淡、圆角加大、字号略收。
# 不启用仓配色方案:外观走系统原生色(浅:白键+深灰功能键+灰底;
# 深:深灰键+更深功能键),与苹果自带一致且自动跟随深色模式。
python3 - "$TMP/Hamster/Resources/SharedSupport/hamster.yaml" <<'YEOF'
import pathlib,sys
p=pathlib.Path(sys.argv[1]); s=p.read_text()
for a,b in [("useKeyboardType: chinese\n","useKeyboardType: chineseNineGrid\n"),("hapticFeedbackIntensity: 3","hapticFeedbackIntensity: 1"),("enableKeySounds: true","enableKeySounds: false"),("displayChineseEnglishSwitchButton: false","displayChineseEnglishSwitchButton: true"),("heightOfToolbar: 50","heightOfToolbar: 52"),("heightOfCodingArea: 10","heightOfCodingArea: 15"),("codingAreaFontSize: 12","codingAreaFontSize: 13"),("candidateWordFontSize: 18","candidateWordFontSize: 19"),("displayKeyboardDismissButton: false","displayKeyboardDismissButton: true"),("maximumNumberOfCandidateWords: 100","maximumNumberOfCandidateWords: 30"),("lockShiftState: true","lockShiftState: false"),('loadingTextForSpaceButton: ""','loadingTextForSpaceButton: "加载中…"'),("distanceThreshold: 20","distanceThreshold: 18"),("tangentThreshold: 0.577","tangentThreshold: 0.4")]:
    assert a in s, a; s=s.replace(a,b)
assert "useKeyboardType: chineseNineGrid" in s
assert "enableColorSchema: false" in s
assert "enableHapticFeedback: false" in s
assert "enableKeySounds: false" in s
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

# CI 预编译词库:键盘扩展内存上限约50-60MB,现场编译72MB词典易被系统杀;
# 宿主后台编译又可能被挂起/签名改写AppGroup导致键盘读不到。预编译产物
# (build/*.table.bin等)随包内置,键盘首次启动解压即用,不依赖宿主与AppGroup。
# brew librime 与 Hamster 内置 librime 同为 1.18.0,产物格式一致。
if ! command -v rime_deployer >/dev/null 2>&1; then brew install librime; fi
PRE="$(mktemp -d)"
mkdir -p "$PRE/shared" "$PRE/user"
unzip -q "$DEST/SharedSupport/SharedSupport.zip" -d "$PRE/shared"
unzip -q "$DEST/SharedSupport/wanxiang-mini.zip" -d "$PRE/user"
printf 'patch:\n  schema_list:\n    - schema: wanxiang_pure\n' > "$PRE/user/default.custom.yaml"
# 九宫格 T9:九键发送数字2-9,万象原 alphabet 不含2-6会被 selector 当选字键。
# custom patch 把数字纳入编码并派生 T9 拼写(derive 字母类->数字),
# 字母拼写保留(选拼音替换为字母仍可查)。预编译时一并编入 prism。
cat > "$PRE/user/wanxiang_pure.custom.yaml" <<'T9EOF'
patch:
  translator/enable_sentence: true
  translator/max_sentence_length: 100
  speller/alphabet: "zyxwvutsrqponmlkjihgfedcbaZYXWVUTSRQPONMLKJIHGFEDCBA234567890;"
  speller/initials: "zyxwvutsrqponmlkjihgfedcbaZYXWVUTSRQPONMLKJIHGFEDCBA23456789"
  speller/algebra:
    __patch:
      - wanxiang_algebra:/pro/全拼
      - wanxiang_algebra:/pro/间接辅助
      - __append:
          - derive/[abc]/2/
          - derive/[def]/3/
          - derive/[ghi]/4/
          - derive/[jkl]/5/
          - derive/[mno]/6/
          - derive/[pqrs]/7/
          - derive/[tuv]/8/
          - derive/[wxyz]/9/
T9EOF
rime_deployer --build "$PRE/user" "$PRE/shared"
test -f "$PRE/user/build/wanxiang_pure.table.bin"
test -f "$PRE/user/build/wanxiang_pure.prism.bin"
grep -q "234567890" "$PRE/user/build/wanxiang_pure.schema.yaml"
(cd "$PRE/user" && zip -qr "$DEST/SharedSupport/rime-prebuilt.zip" build default.custom.yaml wanxiang_pure.custom.yaml)
rm -rf "$PRE"
echo "rime prebuilt OK: $(du -h "$DEST/SharedSupport/rime-prebuilt.zip" | cut -f1)"
# 瘦身:源词典 dicts/*.pro.dict.yaml 只在上面 CI 预编译时用,运行时引擎只读
# build/*.table.bin/prism.bin(键盘 start 不跑 maintenance、不重新编译,
# deployment() 只在 Hamster 宿主包里、考公宿主不调用)。随包再带一份源词典
# 白占约27MB,剥掉后 wanxiang-mini.zip 约0.6MB;schema/algebra/symbols/opencc/
# custom_phrase 等运行时小文件保留。
zip -q -d "$DEST/SharedSupport/wanxiang-mini.zip" \
  "dicts/*.pro.dict.yaml" "custom/*.jpg" "README.md" "AGENTS.md" "weasel.yaml"
# 注意:不能写 unzip -l | grep -q。grep -q 命中即退出,unzip 继续写管道吃
# SIGPIPE(141),pipefail+set -e 会误杀脚本(#91 即死于此)。先落变量再匹配。
WANXIANG_LIST=$(unzip -l "$DEST/SharedSupport/wanxiang-mini.zip")
grep -q "wanxiang_pure.schema.yaml" <<<"$WANXIANG_LIST"
if grep -q "pro.dict.yaml" <<<"$WANXIANG_LIST"; then
  echo "wanxiang strip failed"; exit 1
fi
echo "wanxiang stripped OK: $(du -h "$DEST/SharedSupport/wanxiang-mini.zip" | cut -f1)"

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

# 启动绝不崩续:沙盒目录 try! 退回临时目录;资源 bundle 找不到退回 main,不 fatalError
patch("Packages/HamsterKit/Sources/Extensions/FileManager+.swift", lambda s: s.replace(
    """  static var sandboxDirectory: URL {
    try! FileManager.default
      .url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
  }""",
    """  static var sandboxDirectory: URL {
    (try? FileManager.default
      .url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
      ?? FileManager.default.temporaryDirectory
  }"""))
patch("Packages/HamsterKeyboardKit/Sources/KeyboardKit/Bundle/Bundle+.swift", lambda s: s.replace(
    'fatalError("Can\'t find custom bundle. See Bundle+KeyboardKit.swift")',
    'return Bundle.main'))

# 键盘启动容错:detached 任务 unowned self 在快速切键盘时可能访问已释放 VC -> weak;
# hasFullAccess 传真实值(写死 true 时未开完全访问会往无权限的 App Group 写 userData)
def fix_vc(s):
    s = s.replace(
        "    Task.detached { [unowned self] in",
        "    let fullAccess = hasFullAccess\n"
        "    Task.detached { [weak self] in\n"
        "      guard let self else { return }")
    s = s.replace("await rimeContext.start(hasFullAccess: true)",
                  "await rimeContext.start(hasFullAccess: fullAccess)")
    # 内存警告:只丢候选缓存保组合输入,别 shutdown/restart 引擎(慢且易丢记词),防 jetsam 杀键盘
    s = s.replace(
        """//  override open func didReceiveMemoryWarning() {
//    shutdownRIME()
//    setupRIME()
//  }""",
        """  override open func didReceiveMemoryWarning() {
    super.didReceiveMemoryWarning()
    rimeContext.suggestions.removeAll(keepingCapacity: false)
  }""")
    assert "[unowned self]" not in s and "hasFullAccess: fullAccess" in s
    assert "didReceiveMemoryWarning" in s and "//  override open func didReceiveMemoryWarning" not in s
    return s
patch("Packages/HamsterKeyboardKit/Sources/Controller/KeyboardInputViewController.swift", fix_vc)

# 隐私:剪贴板读写全删(默认布局无复制/粘贴键;键盘零联网零统计也不碰剪贴板)
def fix_clipboard(s):
    s = s.replace("      UIPasteboard.general.string = selectText\n", "")
    s = re.sub(r"  func pasteCommand\(\) \{.*?\n  \}\n",
               "  func pasteCommand() {}\n", s, flags=re.S, count=1)
    assert "UIPasteboard" not in s
    return s
patch("Packages/HamsterKeyboardKit/Sources/Controller/KeyboardInputViewController+.swift", fix_clipboard)

# 键盘自部署(根治只出拼音):词库zip+预编译产物已嵌进appex包内,
# 键盘首次启动自己解压到可写目录,不依赖宿主部署/AppGroup/完全访问:
#  - 完全访问且容器可用 -> AppGroup(记词与宿主共享)
#  - 否则 -> 键盘自己沙盒(签名改写AppGroup或未开完全访问也能打字)
# 方案列表兜底:UserDefaults(AppGroup suite)读不到时直接用内置万象,
# 否则 selectSchemas 为空、引擎无方案、按键原样上屏成拼音。
def fix_start(s):
    old = """  func start(hasFullAccess: Bool) async {
    Rime.shared.setNotificationDelegate(self)

    // 启动
    Rime.shared.start(Rime.createTraits(
      sharedSupportDir: FileManager.appGroupSharedSupportDirectoryURL.path,
      userDataDir: hasFullAccess ? FileManager.appGroupUserDataDirectoryURL.path : FileManager.sandboxUserDataDirectory.path
    ))

    // 设置初始输入方案
    setupRimeInputSchema()"""
    new = """  func start(hasFullAccess: Bool) async {
    Rime.shared.setNotificationDelegate(self)

    let dirs = await Self.ensureKeyboardData(hasFullAccess: hasFullAccess)
    Rime.shared.start(Rime.createTraits(
      sharedSupportDir: dirs.shared.path,
      userDataDir: dirs.user.path
    ))

    if selectSchemas.isEmpty {
      let schema = RimeSchema(schemaId: "wanxiang_pure", schemaName: "万象拼音Pure")
      schemas = [schema]
      selectSchemas = [schema]
      currentSchema = schema
    }

    // 设置初始输入方案
    setupRimeInputSchema()"""
    assert old in s
    s = s.replace(old, new)
    helper = '''
  /// 键盘自部署:解压 appex 内嵌词库包到可写目录(见 start 注释)
  private static func ensureKeyboardData(hasFullAccess: Bool) async -> (shared: URL, user: URL) {
    let fm = FileManager.default
    let group = fm.containerURL(
      forSecurityApplicationGroupIdentifier: HamsterConstants.appGroupName)
    let base = (hasFullAccess ? group : nil)?
      .appendingPathComponent("InputSchema", isDirectory: true)
      ?? FileManager.sandboxDirectory
        .appendingPathComponent("InputSchema", isDirectory: true)
    let shared = base.appendingPathComponent("SharedSupport", isDirectory: true)
    let user = base.appendingPathComponent("Rime", isDirectory: true)
    let marker = base.appendingPathComponent(".taimei-ime-v7")
    let tableBin = user.appendingPathComponent("build/wanxiang_pure.table.bin")
    let prismBin = user.appendingPathComponent("build/wanxiang_pure.prism.bin")
    let hasPrebuilt = fm.fileExists(atPath: tableBin.path)
      && fm.fileExists(atPath: prismBin.path)
    if fm.fileExists(atPath: marker.path), hasPrebuilt {
      return (shared, user)
    }
    do {
      let bundleShared = FileManager.appSharedSupportDirectory
      try fm.createDirectory(at: shared, withIntermediateDirectories: true)
      try fm.createDirectory(at: user, withIntermediateDirectories: true)
      // 配置送达:新包的 hamster.yaml 必须覆盖旧的,否则 UI/手感优化到不了已装用户。
      // 只刷小配置包(约几百KB),绝不在键盘进程里重解压41MB预编译词库:
      // 键盘扩展内存上限约50-60MB,更新后首次打开重解压易被jetsam杀=闪退。
      try? fm.removeItem(at: shared.appendingPathComponent("hamster.yaml"))
      try await fm.unzip(
        bundleShared.appendingPathComponent("SharedSupport.zip"), dst: shared)
      if !fm.fileExists(atPath: user.appendingPathComponent("wanxiang_pure.schema.yaml").path) {
        try await fm.unzip(
          bundleShared.appendingPathComponent("wanxiang-mini.zip"), dst: user)
      }
      // 预编译产物仅缺失时才解压(全新安装);已装用户更新只刷配置,记词不丢不崩
      if !hasPrebuilt {
        try await fm.unzip(
          bundleShared.appendingPathComponent("rime-prebuilt.zip"), dst: user)
      }
      if fm.fileExists(atPath: tableBin.path) {
        fm.createFile(atPath: marker.path, contents: Data())
      }
    } catch {
      NSLog("keyboard self-deploy failed: \\(error)")
    }
    return (shared, user)
  }
'''
    anchor = "  /// RIME 关闭"
    assert anchor in s
    s = s.replace(anchor, helper + "\n" + anchor, 1)
    assert "ensureKeyboardData" in s and "wanxiang_pure" in s
    return s
patch("Packages/HamsterKeyboardKit/Sources/RimeContext/RimeContext.swift", fix_start)

# 配置兜底:AppGroup build/hamster.plist 读不到(签名改写/未开完全访问)时,
# 从键盘自部署目录读 hamster.yaml,保证候选栏/深色/手感等 UI 默认生效
def fix_config_load(s):
    old = """      let data = try Data(contentsOf: FileManager.appGroupUserDataDirectoryURL.appendingPathComponent("/build/hamster.plist"))
      self.hamsterConfiguration = try PropertyListDecoder().decode(HamsterConfiguration.self, from: data)
    } catch {
      Logger.statistics.error("load build/hamster.yaml error: \\(error.localizedDescription)")
    }"""
    new = """      let data = try Data(contentsOf: FileManager.appGroupUserDataDirectoryURL.appendingPathComponent("/build/hamster.plist"))
      self.hamsterConfiguration = try PropertyListDecoder().decode(HamsterConfiguration.self, from: data)
    } catch {
      let yamlCandidates = [
        FileManager.sandboxDirectory.appendingPathComponent("InputSchema/SharedSupport/hamster.yaml"),
        FileManager.appGroupSharedSupportDirectoryURL.appendingPathComponent("hamster.yaml"),
      ]
      for yaml in yamlCandidates {
        if let config = try? HamsterConfigurationRepositories.shared.loadFromYAML(yaml) {
          self.hamsterConfiguration = config
          break
        }
      }
      if self.hamsterConfiguration == nil {
        Logger.statistics.error("load hamster config failed: \\(error.localizedDescription)")
      }
    }"""
    assert old in s
    return s.replace(old, new)
patch("Packages/HamsterKeyboardKit/Sources/KeyboardKit/Keyboard/KeyboardContext.swift", fix_config_load)

# 默认键盘兜底九键:首次启动 hamster.yaml 尚未部署时配置为空,
# 原默认 .chinese(.lowercased) 会出26键全拼,与"只留九宫格"相悖
def fix_default_ninegrid(s):
    s = s.replace("let defaultKeyboard: KeyboardType = .chinese(.lowercased)",
                  "let defaultKeyboard: KeyboardType = .chineseNineGrid")
    s = s.replace("public private(set) lazy var keyboardType = KeyboardType.chinese(.lowercased)",
                  "public private(set) lazy var keyboardType = KeyboardType.chineseNineGrid")
    assert "defaultKeyboard: KeyboardType = .chineseNineGrid" in s
    assert "keyboardType = KeyboardType.chineseNineGrid" in s
    return s
patch("Packages/HamsterKeyboardKit/Sources/KeyboardKit/Keyboard/KeyboardContext.swift", fix_default_ninegrid)


# 底行宽度:空格被挤到约12%是手感大伤,系统键收窄、，。单独小宽,空格回到约1/3
patch("Packages/HamsterKeyboardKit/Sources/KeyboardKit/Layout/Providers/iPhoneChineseKeyboardLayoutProvider.swift", lambda s: s.replace(
    ".percentage(isPortrait(context) ? 0.123 : 0.095)",
    ".percentage(isPortrait(context) ? 0.10 : 0.085)").replace(
    "    case .character, .symbol: return isLastNumericInputRow(row, for: context) ? lastSymbolicInputWidth(for: context) : .input",
    "    case .character, .symbol: return row == 3 ? .percentage(0.075) : (isLastNumericInputRow(row, for: context) ? lastSymbolicInputWidth(for: context) : .input)"))
patch("Packages/HamsterKeyboardKit/Sources/KeyboardKit/Layout/Providers/SystemKeyboardLayoutProvider.swift", lambda s: s.replace(
    ".percentage(isPortrait(context) ? 0.19 : 0.135)",
    ".percentage(isPortrait(context) ? 0.16 : 0.12)"))

# 滑动吞键:该方向没配滑动动作就不生成 handle,回落原键;纯水平方向左右写反一并修
def fix_swipe(s):
    s = s.replace(
        "          if let direction = SwipeDirection.direction(distanceX: distanceX, distanceY: distanceY, tangentThreshold: tangentThreshold) {",
        "          if let direction = SwipeDirection.direction(distanceX: distanceX, distanceY: distanceY, tangentThreshold: tangentThreshold),\n             item.swipes.contains(where: { $0.direction.rawValue == direction.debugDescription }) {")
    s = s.replace("case (let x, let y) where x > 0 && y == 0: return .left",
                  "case (let x, let y) where x > 0 && y == 0: return .right")
    s = s.replace("case (let x, let y) where x < 0 && y == 0: return .right",
                  "case (let x, let y) where x < 0 && y == 0: return .left")
    assert "item.swipes.contains" in s
    return s
patch("Packages/HamsterKeyboardKit/Sources/View/KeyboardButton/KeyboardButton+Touch.swift", fix_swipe)

# 根视图叠层:每次出现先清旧根视图,防反复切键盘涨内存被 jetsam 杀
patch("Packages/HamsterKeyboardKit/Sources/Controller/KeyboardInputViewController.swift", lambda s: s.replace(
    "  open func viewWillSetupKeyboard() {\n    let keyboardRootView = KeyboardRootView(",
    "  open func viewWillSetupKeyboard() {\n    view.subviews.forEach { $0.removeFromSuperview() }\n    view.backgroundColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.145, green: 0.145, blue: 0.15, alpha: 1) : UIColor(red: 0.905, green: 0.905, blue: 0.92, alpha: 1) }\n    let keyboardRootView = KeyboardRootView("))

# 退格连删启动延迟 0.5->0.35,对标苹果
patch("Packages/HamsterKeyboardKit/Sources/KeyboardKit/Gestures/GestureButtonDefaults.swift",
      lambda s: s.replace("public static var repeatDelay = 0.5",
                          "public static var repeatDelay = 0.35"))

# 内存/长句:候选一次取30条(原50,长输入每键重算50条易卡),翻页再加载且总上限120
def fix_candidate_load(s):
    s = s.replace(
        "public private(set) lazy var maximumNumberOfCandidateWords: Int = 100",
        "public private(set) lazy var maximumNumberOfCandidateWords: Int = 30")
    s = s.replace("""  func nextPage() {
    self.pageIndex += 1""",
"""  func nextPage() {
    guard suggestions.count < 120 else { return }
    self.pageIndex += 1""")
    assert "maximumNumberOfCandidateWords: Int = 30" in s
    assert "suggestions.count < 120" in s
    return s
patch("Packages/HamsterKeyboardKit/Sources/RimeContext/RimeContext.swift", fix_candidate_load)

# 长句候选格封顶:横向布局原不封顶,长句首选一格宽过屏幕撑满候选栏、其余候选被挤走;
# 封顶屏宽,长候选截尾显示(空格上屏仍是整句);回滚到首选改 .left 防宽格偏移
def fix_long_candidate_cell(s):
    s = s.replace("""    return CGSize(
      // 垂直布局下，cell 宽度不能大于屏幕宽度
      width: isVerticalLayout ? min(width, maxWidth) : width,
      height: heightOfToolbar
    )""",
"""    return CGSize(
      width: min(width, maxWidth),
      height: heightOfToolbar
    )""")
    s = s.replace("scrollToItem(at: IndexPath(item: 0, section: 0), at: .right, animated: false)",
                  "scrollToItem(at: IndexPath(item: 0, section: 0), at: .left, animated: false)")
    assert "width: min(width, maxWidth)" in s and "at: .left" in s
    return s
patch("Packages/HamsterKeyboardKit/Sources/View/Compoents/CandidateWords/CandidateWordsCollectionView.swift",
      fix_long_candidate_cell)

# 手感:退格长按连删 0.1s/字 -> 0.08s/字,对标苹果加速连删
patch("Packages/HamsterKeyboardKit/Sources/KeyboardKit/Gestures/RepeatGestureTimer.swift",
      lambda s: s.replace("public var timeInterval: TimeInterval = 0.1",
                          "public var timeInterval: TimeInterval = 0.08"))

# 原生外观(不启用仓配色):键盘底色用系统原生灰(浅#D5D6DD/深#2C2C2C,
# asset catalog 内置色),按键白/深灰功能键由 standard 色自动区分、跟随深色;
# 圆角 5->8(液态玻璃大圆角),九键键面字号 23->19,底色提亮/阴影减淡
def fix_native_look(s):
    light_bg = "UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.145, green: 0.145, blue: 0.15, alpha: 1) : UIColor(red: 0.905, green: 0.905, blue: 0.92, alpha: 1) }"
    s = s.replace(
        "    style.backgroundColor = UIColor.white.withAlphaComponent(0.001)",
        f"    style.backgroundColor = {light_bg}")
    s = s.replace(
        "    return hamsterUIColor.clearInteractable",
        f"    return {light_bg}")
    s = s.replace(
        "      // cornerRadius: buttonCornerRadius(for: action),\n      cornerRadius: 5,",
        "      cornerRadius: 8,")
    # 按键阴影减淡:资产色 alpha0.3/0.7 太重 -> 黑12%细影,贴苹果液态玻璃轻感
    s = s.replace(
        "    default: return .standard\n    }\n  }\n\n  // TODO: 自定义阴影配色",
        "    default: return KeyboardButtonShadowStyle(color: UIColor.black.withAlphaComponent(0.12), size: 0.5)\n    }\n  }\n\n  // TODO: 自定义阴影配色")
    s = s.replace("shadowColor: hamsterUIColor.standardButtonShadow,",
                  "shadowColor: UIColor.black.withAlphaComponent(0.12),")
    s = s.replace(
        "    if action == .returnLastKeyboard || action == .cleanSpellingArea {",
        "    if case .chineseNineGrid = action { return 19 }\n"
        "    if action == .returnLastKeyboard || action == .cleanSpellingArea {")
    assert "0.905" in s and "cornerRadius: 8" in s and "withAlphaComponent(0.12)" in s
    assert "case .chineseNineGrid = action { return 19 }" in s
    return s
patch("Packages/HamsterKeyboardKit/Sources/KeyboardKit/Appearance/StandardKeyboardAppearance.swift",
      fix_native_look)

# ---- 苹果原生九键布局(4行5列,照用户截图还原,自有代码实现) ----
# 行1: 123 | ,。?! | ABC | DEF | 退格
# 行2: #@¥ | GHI | JKL | MNO | 重输(发送键上方,清空拼音重打;原^^_符号无用,2026-12-17用户要求换实用功能)
# 行3: ABC(中英) | PQRS | TUV | WXYZ | 回车(灰,跨行3-4,↑)
# 行4: 表情 | 选拼音 | 空格(宽,占2列)
def fix_nine_layout(s):
    s = re.sub(r"  static let actionRows: KeyboardActionRows = \[.*?\n  \]\n",
        """  static let actionRows: KeyboardActionRows = [
    [.keyboardType(.numericNineGrid), .symbol(Symbol(char: "，")), .chineseNineGrid(Symbol(char: "ABC")), .chineseNineGrid(Symbol(char: "DEF")), .backspace],
    [.keyboardType(.classifySymbolic), .chineseNineGrid(Symbol(char: "GHI")), .chineseNineGrid(Symbol(char: "JKL")), .chineseNineGrid(Symbol(char: "MNO")), .cleanSpellingArea],
    [.keyboardType(.alphabetic(.lowercased)), .chineseNineGrid(Symbol(char: "PQRS")), .chineseNineGrid(Symbol(char: "TUV")), .chineseNineGrid(Symbol(char: "WXYZ")), .primary(.return)],
    [.shortCommand(.emojiKeyboard), .shortCommand(.selectPinyin), .space],
  ]
""", s, flags=re.S, count=1)
    s = re.sub(r"  open func actions\(context: KeyboardContext\) -> KeyboardActionRows \{.*?\n  \}\n",
        """  open func actions(context: KeyboardContext) -> KeyboardActionRows {
    var result = Self.actionRows
    result[2][4] = keyboardReturnAction(for: context)
    return result
  }
""", s, flags=re.S, count=1)
    assert "selectPinyin" in s and "numericNineGrid), .symbol" in s and ".cleanSpellingArea]" in s
    return s
patch("Packages/HamsterKeyboardKit/Sources/KeyboardKit/Layout/Providers/ChineseNineGridLayoutProvider.swift",
      fix_nine_layout)

# 九键视图:去掉左侧符号/拼音列表(选拼音改底行按键循环选择),
# 约束改5列均分、空格占2列、回车跨行3-4
def fix_nine_view(s):
    # 防闪退:根视图每次出现重建,旧九键视图释放后 Combine 回调若仍触发,
    # unowned self 访问已释放对象即崩;全改 weak 并守卫
    s = s.replace("dataBuilder: { [unowned self] in",
                  "dataBuilder: { [weak self] in\n        guard let self else { return }")
    # collectionDelegateBuilder 返回非可选 delegate 且只在 lazy 初始化期调用,保留 unowned
    s = s.replace(".sink { [unowned self] in",
                  ".sink { [weak self] in\n        guard let self else { return }")
    assert ".sink { [unowned self]" not in s and "dataBuilder: { [unowned self]" not in s
    # layoutSubviews 在方向变化时把行高常量更新为新 rowHeight,保持原样
    s = s.replace("    // 添加右侧符号划动列表\n    addSubview(symbolsListContainerView)\n", "")
    s = re.sub(r"    // 屏蔽左侧候选拼音功能.*?\.store\(in: &subscriptions\)\n",
               "", s, flags=re.S, count=1)
    new_constraints = '''  override public func activateViewConstraints() {
    // 防重复激活累积约束(反复切键盘/旋转时 activate 可能再入)
    NSLayoutConstraint.deactivate(staticConstraints + dynamicHeightConstraints)
    staticConstraints = []
    dynamicHeightConstraints = []
    let layoutConfig = layoutConfig
    for (rowIndex, row) in keyboardRows.enumerated() {
      for (colIndex, button) in row.enumerated() {
        let isReturn = rowIndex == 2 && colIndex == row.endIndex - 1
        let isSpace = rowIndex == 3 && colIndex == row.endIndex - 1
        if !isReturn {
          // 行高必须给常量:系统靠按键高度约束反推键盘总高,乘数(高度的1/4)
          // 是循环约束无固有高度,真机切换过来键盘区塌成0只剩工具栏(2026-12-17视频)
          let h = button.heightAnchor.constraint(equalToConstant: layoutConfig.rowHeight)
          h.identifier = "\\(rowIndex)-\\(colIndex)-button-height"
          // 降优先级:与系统给键盘根视图的高度约束冲突时让步,宁可差几pt不崩不抖
          h.priority = .defaultHigh
          dynamicHeightConstraints.append(h)
        }
        let w = button.widthAnchor.constraint(
          equalTo: widthAnchor, multiplier: isSpace ? 0.4 : 0.2)
        w.priority = .defaultHigh
        staticConstraints.append(w)
        if colIndex == 0 {
          staticConstraints.append(button.leadingAnchor.constraint(equalTo: leadingAnchor))
        } else {
          staticConstraints.append(button.leadingAnchor.constraint(
            equalTo: row[colIndex - 1].trailingAnchor))
        }
        if rowIndex == 0 {
          staticConstraints.append(button.topAnchor.constraint(equalTo: topAnchor))
        } else {
          staticConstraints.append(button.topAnchor.constraint(
            equalTo: keyboardRows[rowIndex - 1][0].bottomAnchor))
        }
        if rowIndex == keyboardRows.endIndex - 1 || isReturn {
          staticConstraints.append(button.bottomAnchor.constraint(equalTo: bottomAnchor))
        }
      }
    }
    NSLayoutConstraint.activate(staticConstraints + dynamicHeightConstraints)
  }

'''
    s = re.sub(r"  override public func activateViewConstraints\(\) \{.*?\n  \}\n\n  override public func layoutSubviews",
               new_constraints + "  override public func layoutSubviews",
               s, flags=re.S, count=1)
    assert "addSubview(symbolsListContainerView)" not in s
    assert "multiplier: isSpace ? 0.4 : 0.2" in s and "w.priority = .defaultHigh" in s
    assert "equalToConstant: layoutConfig.rowHeight" in s
    return s
patch("Packages/HamsterKeyboardKit/Sources/View/StandarKeyboard/ChineseNineGridKeyboard.swift",
      fix_nine_view)

# 新增选拼音快捷指令(循环选择歧义拼音)+ 表情键打开内置表情面板(本地零联网)
def fix_shortcut(s):
    s = s.replace("  case dismissKeyboard\n",
                  "  case dismissKeyboard\n  case selectPinyin\n", 1)
    s = s.replace('    case "#关闭键盘":\n      self = .dismissKeyboard\n',
                  '    case "#关闭键盘":\n      self = .dismissKeyboard\n    case "#选拼音":\n      self = .selectPinyin\n')
    s = s.replace('    case .dismissKeyboard: return "#关闭键盘"\n',
                  '    case .dismissKeyboard: return "#关闭键盘"\n    case .selectPinyin: return "#选拼音"\n')
    s = s.replace('    case .selectSecondary:\n      return "次"\n',
                  '    case .selectSecondary:\n      return "次"\n    case .selectPinyin:\n      return "选拼音"\n    case .emojiKeyboard:\n      return "😀"\n')
    assert "case selectPinyin" in s and '"选拼音"' in s
    return s
patch("Packages/HamsterKeyboardKit/Sources/KeyboardKit/Actions/ShortcutCommand.swift",
      fix_shortcut)

def fix_shortcut_handler(s):
    s = s.replace("""    case .dismissKeyboard:
      self.dismissKeyboard()""",
        """    case .dismissKeyboard:
      self.dismissKeyboard()
    case .emojiKeyboard:
      self.keyboardContext.setKeyboardType(.emojis)
    case .selectPinyin:
      self.selectPinyinCandidate()""")
    helper = '''
  /// 选拼音:循环选择当前歧义拼音音节(照苹果九键选拼音,点按轮换)
  func selectPinyinCandidate() {
    var seen = Set<String>()
    let list = rimeContext.getPinyinCandidates().filter {
      $0.allSatisfy { $0.isLowercase } && seen.insert($0).inserted
    }
    guard !list.isEmpty else { return }
    let current = rimeContext.selectCandidatePinyin?.0
    let next: String
    if let current, let idx = list.firstIndex(of: current) {
      next = list[(idx + 1) % list.count]
    } else {
      next = list[0]
    }
    var startPos = 0
    var inputKeys = rimeContext.getInputKeys()
    let inputKeysCount = inputKeys.utf8.count
    if let t9 = pinyinToT9Mapping[next] {
      while !inputKeys.isEmpty {
        if inputKeys.hasPrefix(t9) { break }
        startPos += inputKeys.first?.utf8.count ?? 0
        inputKeys = String(inputKeys.dropFirst())
      }
    }
    if inputKeys.isEmpty, startPos == inputKeysCount,
       let sel = rimeContext.selectCandidatePinyin {
      startPos = sel.1
    }
    _ = rimeContext.tryHandleReplaceInputTexts(next, startPos: startPos, count: next.utf8.count)
  }
'''
    s = s.rstrip()
    assert s.endswith("}")
    s = s[:s.rfind("}")] + helper + "}\n"
    assert "selectPinyinCandidate" in s and "setKeyboardType(.emojis)" in s
    return s
patch("Packages/HamsterKeyboardKit/Sources/Controller/KeyboardInputViewController+.swift",
      fix_shortcut_handler)

# 地球键真正切换系统键盘(含表情键盘)
patch("Packages/HamsterKeyboardKit/Sources/Controller/KeyboardInputViewController.swift",
      lambda s: s.replace("    // advanceToNextInputMode()",
                          "    advanceToNextInputMode()"))

# 键面标签:选拼音/表情文字、,。?! 合键、回车↑(九键)
def fix_button_text(s):
    s = s.replace('    case .cleanSpellingArea: return "重输"',
        '    case .cleanSpellingArea: return "重输"\n'
        '    case .shortCommand(let command): return command.text')
    s = s.replace('    case .symbol(let symbol), .symbolOfDark(let symbol): return symbol.char',
        '    case .symbol(let symbol), .symbolOfDark(let symbol):\n'
        '      if symbol.char == "，", context.keyboardType.isChineseNineGrid { return ",。?!" }\n'
        '      return symbol.char')
    s = s.replace('    case .primary(let type): return type.standardButtonText()',
        '    case .primary(let type):\n'
        '      if context.keyboardType.isChineseNineGrid, type == .return { return "↑" }\n'
        '      return type.standardButtonText()')
    assert '",。?!"' in s and '"↑"' in s and "command.text" in s
    return s
patch("Packages/HamsterKeyboardKit/Sources/KeyboardKit/Actions/KeyboardAction+Button.swift",
      fix_button_text)

# ABC键面文字(不用中/英状态图)、#@¥标签(九键符号键)
def fix_type_button(s):
    s = s.replace("    case .alphabetic: return HamsterUIImage.shared.keyboardStateChinese\n", "")
    s = s.replace('    case .classifySymbolic, .classifySymbolicOfLight: return "#+="',
        '    case .classifySymbolic, .classifySymbolicOfLight:\n'
        '      return context.keyboardType.isChineseNineGrid ? "#@¥" : "#+="')
    assert '"#@¥"' in s and "case .alphabetic: return HamsterUIImage" not in s
    return s
patch("Packages/HamsterKeyboardKit/Sources/KeyboardKit/Keyboard/KeyboardType+Button.swift",
      fix_type_button)

# 字号与回车灰底:表情22/选拼音与重输15/,。?! 15;九键回车灰色(非蓝)
def fix_appearance2(s):
    s = s.replace("""    if action.isShortCommand {
      return 16
    }""",
        """    if case .shortCommand(.emojiKeyboard) = action { return 22 }
    if case .shortCommand(.selectPinyin) = action { return 15 }
    if action == .cleanSpellingArea { return 15 }
    if case .symbol(let symbol) = action, symbol.char.count > 1 { return 15 }
    if action.isShortCommand {
      return 16
    }""")
    s = s.replace("    if isPrimaryAction { return UIColor.systemBlue }",
        "    if isPrimaryAction {\n"
        "      return context.keyboardType.isChineseNineGrid\n"
        "        ? HamsterUIColor.shared.standardDarkButtonBackground(for: context)\n"
        "        : UIColor.systemBlue\n"
        "    }")
    assert "emojiKeyboard) = action { return 22 }" in s
    assert "isChineseNineGrid\n        ? HamsterUIColor" in s
    return s
patch("Packages/HamsterKeyboardKit/Sources/KeyboardKit/Appearance/StandardKeyboardAppearance.swift",
      fix_appearance2)

# 内置表情面板(对标微信输入法极简+搜狗/百度表情分类,本地零联网):
# 分类页签(常用含最近使用/笑脸/手势/爱心/动物/食物/活动/物品/颜文字)
# + 网格点选上屏(不跳回拼音,可连发)+ 底行返回/空格/退格(长按连删)。
# 原 EmojisKeyboard 是空壳、根视图 .emojis 是红色占位,一并填实。
EMOJI_SWIFT = r'''
//  EmojisKeyboard.swift — 踏梅输入法内置表情面板(本地零联网)
import UIKit

class EmojisKeyboard: KeyboardTouchView {
  private let actionHandler: KeyboardActionHandler
  private let keyboardContext: KeyboardContext
  private var categoryIndex = 0
  private var tabButtons: [UIButton] = []
  private var emojiButtons: [UIButton] = []
  private var deleteTimer: Timer?

  private static let recentKey = "taimei.recentEmojis"
  private static let defaultCommon = "😀 😂 🤣 😊 😍 😘 😎 🤔 😅 😭 😡 👍 👏 🙏 ❤️ 🎉 🔥 ✨ 💯 👀"
  private static let categories: [(String, String)] = [
    ("常用", ""),
    ("笑脸", "😀 😁 😂 🤣 😃 😄 😅 😆 😉 😊 😋 😎 😍 😘 🥰 😗 😙 😚 🙂 🤗 🤩 🤔 🤨 😐 😑 🙄 😏 😣 😥 😮 🤐 😯 😪 😫 🥱 😴 😌 😛 😜 😝 🤤 😒 😓 😔 😕 🙃 🤑 😲 ☹️ 🙁 😖 😞 😟 😤 😢 😭 😦 😧 😨 😩 🤯 😬 😰 😱 🥵 🥶 😳 🤪 😵 🥴 😠 😡 🤬 😷 🤒 🤕 🤢 🤮 🤧 😇 🥳 🥸 😈 👿 💀 💩 🤡 👹 👺 👻 👽 🤖 😺 😸 😹 😻 😼 😽 🙀 😿 😾"),
    ("手势", "👋 🤚 🖐️ ✋ 🖖 👌 🤌 🤏 ✌️ 🤞 🤟 🤘 🤙 👈 👉 👆 🖕 👇 ☝️ 👍 👎 ✊ 👊 🤛 🤜 👏 🙌 👐 🤲 🤝 🙏 ✍️ 💅 🤳 💪 🦵 🦶 👂 👃 🧠 👀 👁️ 👅 👄 💋"),
    ("爱心", "❤️ 🧡 💛 💚 💙 💜 🖤 🤍 🤎 💔 ❣️ 💕 💞 💓 💗 💖 💘 💝 💟 ♥️ 💌 💋 🌹 🌸 🌺 🌻 🌼 🌷 🌱 🌿 🍀 ⭐ 🌟 ✨ ⚡ 🔥 💥 🎉 🎊 🎈"),
    ("动物", "🐶 🐱 🐭 🐹 🐰 🦊 🐻 🐼 🐨 🐯 🦁 🐮 🐷 🐸 🐵 🙈 🙉 🙊 🐒 🐔 🐧 🐦 🐤 🦆 🦅 🦉 🦇 🐺 🐗 🐴 🦄 🐝 🐛 🦋 🐌 🐞 🐜 🦟 🦗 🕷️ 🦂 🐢 🐍 🦎 🐙 🦑 🦐 🦞 🦀 🐡 🐠 🐟 🐬 🐳 🐋 🦈 🐊 🐅 🐆 🦓 🦍 🦧 🐘 🦛 🦏 🐪 🐫 🦒 🦘 🐃 🐂 🐄 🐎 🐖 🐏 🐑 🦙 🐐 🦌 🐕 🐩 🦮 🐈 🐓 🦃 🦚 🦜 🦢 🦩 🕊️ 🐇 🦝 🦨 🦡 🦦 🦥 🐁 🐀 🐿️ 🦔"),
    ("食物", "🍎 🍐 🍊 🍋 🍉 🍇 🍓 🫐 🍈 🍒 🍑 🥭 🍍 🥥 🥝 🍅 🍆 🥑 🥦 🥬 🥒 🌶️ 🌽 🥕 🧄 🧅 🥔 🍠 🥐 🥯 🍞 🥖 🥨 🧀 🥚 🍳 🧈 🥞 🧇 🥓 🥩 🍗 🍖 🦴 🌭 🍔 🍟 🍕 🥪 🥙 🧆 🌮 🌯 🥗 🥘 🍝 🍜 🍲 🍛 🍣 🍱 🥟 🦪 🍤 🍙 🍚 🍘 🍥 🥠 🥮 🍢 🍡 🍧 🍨 🍦 🥧 🧁 🍰 🎂 🍮 🍭 🍬 🍫 🍿 🍩 🍪 🌰 🥜 🍯 🥛 🍼 ☕ 🍵 🧃 🥤 🧋 🍶 🍺 🍻 🥂 🍷 🥃 🍸 🍹 🧉 🍾"),
    ("活动", "⚽ 🏀 🏈 ⚾ 🥎 🎾 🏐 🏉 🥏 🎱 🪀 🏓 🏸 🏒 🏑 🥍 🏏 🪃 🥅 ⛳ 🪁 🏹 🎣 🤿 🥊 🥋 🎽 🛹 🛼 🛷 ⛸️ 🥌 🎿 ⛷️ 🏂 🪂 🏋️ 🤼 🤸 🤺 🤾 🏌️ 🏇 🧘 🏄 🏊 🤽 🚣 🧗 🚵 🚴 🏆 🥇 🥈 🥉 🏅 🎖️ 🏵️ 🎗️ 🎫 🎟️ 🎪 🤹 🎭 🩰 🎨 🎬 🎤 🎧 🎼 🎹 🥁 🪘 🎷 🎺 🪗 🎸 🪕 🎻 🎲 ♟️ 🎯 🎳 🎮 🎰 🧩"),
    ("物品", "⌚ 📱 💻 ⌨️ 🖥️ 🖨️ 🖱️ 🕹️ 💽 💾 💿 📀 📼 📷 📸 📹 🎥 📽️ 🎞️ 📞 ☎️ 📟 📠 📺 📻 🎙️ 🎚️ 🎛️ 🧭 ⏱️ ⏰ ⌛ ⏳ 📡 🔋 🔌 💡 🔦 🕯️ 🧯 🛢️ 💸 💵 💴 💶 💷 🪙 💰 💳 💎 ⚖️ 🪜 🧰 🔧 🔨 ⚒️ 🛠️ ⛏️ 🪚 🔩 ⚙️ 🧱 ⛓️ 🔫 💣 🧨 🪓 🔪 🗡️ ⚔️ 🛡️ 🚬 ⚰️ ⚱️ 🏺 🔮 📿 🧿 💈 ⚗️ 🔭 🔬 🕳️ 🩹 🩺 💊 💉 🩸 🧬 🦠 🧫 🧪 🌡️ 🧹 🪠 🧺 🧻 🚽 🚰 🚿 🛁 🛀 🧼 🪥 🪒 🧽 🪣 🧴 🛎️ 🔑 🗝️ 🚪 🪑 🛏️ 🛋️ 🪟 🪞 🧳 🛍️ 🛒 🎁 🎈 🎀 🪄 🪅 🪆"),
    ("颜文字", "(^^_) (^_^) (T_T) (>_<) (^o^) (o_o) (-_-) (=_=) (\'o\') (^.^) (>.<) (T▽T) (≧▽≦) (╯°□°)╯︵┻━┻ ┬─┬ノ(º_ºノ) ¯\\_(ツ)_/¯ (•_•) (•‿•) (◕‿◕) (¬_¬) (ʘ‿ʘ) (ಥ_ಥ) (ง •̀_•́)ง (づ￣ ³￣)づ (づ｡◕‿‿◕｡)づ (╥﹏╥) (˘▾˘) (⌒‿⌒)"),
  ]

  init(actionHandler: KeyboardActionHandler, keyboardContext: KeyboardContext) {
    self.actionHandler = actionHandler
    self.keyboardContext = keyboardContext
    super.init(frame: .zero)
    buildTabs()
    buildBottomRow()
    reloadEmojis()
  }

  private var tabBar: UIScrollView!
  private var gridScroll: UIScrollView!
  private var bottomRow: UIView!

  private func recentEmojis() -> [String] {
    let saved = UserDefaults.standard.stringArray(forKey: Self.recentKey) ?? []
    if !saved.isEmpty { return saved }
    return Self.defaultCommon.split(separator: " ").map(String.init)
  }

  private func currentEmojis() -> [String] {
    guard Self.categories.indices.contains(categoryIndex), categoryIndex != 0 else {
      return recentEmojis()
    }
    return Self.categories[categoryIndex].1.split(separator: " ").map(String.init)
  }

  override func willMove(toWindow newWindow: UIWindow?) {
    super.willMove(toWindow: newWindow)
    if newWindow == nil {
      deleteTimer?.invalidate()
      deleteTimer = nil
    }
  }

  deinit { deleteTimer?.invalidate() }

  private func buildTabs() {
    tabBar = UIScrollView()
    tabBar.showsHorizontalScrollIndicator = false
    addSubview(tabBar)
    for (i, cat) in Self.categories.enumerated() {
      let b = UIButton(type: .custom)
      b.setTitle(cat.0, for: .normal)
      b.titleLabel?.font = .systemFont(ofSize: 14)
      b.layer.cornerRadius = 14
      b.tag = i
      b.addTarget(self, action: #selector(tabTapped(_:)), for: .touchUpInside)
      tabBar.addSubview(b)
      tabButtons.append(b)
    }
    gridScroll = UIScrollView()
    gridScroll.showsVerticalScrollIndicator = false
    addSubview(gridScroll)
    refreshTabs()
  }

  private func refreshTabs() {
    for (i, b) in tabButtons.enumerated() {
      let selected = i == categoryIndex
      b.backgroundColor = selected
        ? UIColor { $0.userInterfaceStyle == .dark
            ? UIColor.white.withAlphaComponent(0.22)
            : UIColor.black.withAlphaComponent(0.08) }
        : UIColor.clear
      b.setTitleColor(UIColor.label, for: .normal)
    }
  }

  @objc private func tabTapped(_ sender: UIButton) {
    categoryIndex = sender.tag
    refreshTabs()
    reloadEmojis()
  }

  private func reloadEmojis() {
    emojiButtons.forEach { $0.removeFromSuperview() }
    emojiButtons = []
    let isKaomoji = categoryIndex == Self.categories.count - 1
    for emoji in currentEmojis() {
      let b = UIButton(type: .custom)
      b.setTitle(emoji, for: .normal)
      b.titleLabel?.font = .systemFont(ofSize: isKaomoji ? 14 : 30)
      b.titleLabel?.adjustsFontSizeToFitWidth = true
      b.titleLabel?.minimumScaleFactor = 0.5
      b.layer.cornerRadius = 8
      b.accessibilityLabel = emoji
      b.addTarget(self, action: #selector(emojiDown(_:)), for: .touchDown)
      b.addTarget(self, action: #selector(emojiTapped(_:)), for: [.touchUpInside, .touchCancel, .touchDragExit])
      gridScroll.addSubview(b)
      emojiButtons.append(b)
    }
    gridScroll.setContentOffset(.zero, animated: false)
    setNeedsLayout()
  }

  @objc private func emojiDown(_ sender: UIButton) {
    sender.backgroundColor = UIColor.secondarySystemBackground
  }

  @objc private func emojiTapped(_ sender: UIButton) {
    sender.backgroundColor = .clear
    guard let emoji = sender.currentTitle else { return }
    let action = KeyboardAction.symbol(Symbol(char: emoji))
    actionHandler.handle(.press, on: action)
    actionHandler.handle(.release, on: action)
    var recent = UserDefaults.standard.stringArray(forKey: Self.recentKey) ?? []
    recent.removeAll { $0 == emoji }
    recent.insert(emoji, at: 0)
    UserDefaults.standard.set(Array(recent.prefix(32)), forKey: Self.recentKey)
  }

  private func buildBottomRow() {
    bottomRow = UIView()
    addSubview(bottomRow)
    let back = bottomButton("拼音", #selector(backTapped))
    let space = bottomButton("空格", #selector(spaceTapped))
    let del = bottomButton("⌫", #selector(deleteUp))
    del.removeTarget(self, action: #selector(deleteUp), for: .touchUpInside)
    del.addTarget(self, action: #selector(deleteDown), for: .touchDown)
    del.addTarget(self, action: #selector(deleteUp), for: [.touchUpInside, .touchCancel, .touchDragExit])
    back.tag = 1; space.tag = 2; del.tag = 3
    [back, space, del].forEach { bottomRow.addSubview($0) }
  }

  private func bottomButton(_ title: String, _ action: Selector) -> UIButton {
    let b = UIButton(type: .custom)
    b.setTitle(title, for: .normal)
    b.titleLabel?.font = .systemFont(ofSize: 16)
    b.setTitleColor(UIColor.label, for: .normal)
    b.backgroundColor = UIColor.secondarySystemBackground
    b.layer.cornerRadius = 8
    b.addTarget(self, action: action, for: .touchUpInside)
    return b
  }

  @objc private func backTapped() {
    actionHandler.handle(.press, on: .returnLastKeyboard)
    actionHandler.handle(.release, on: .returnLastKeyboard)
  }

  @objc private func spaceTapped() {
    actionHandler.handle(.press, on: .space)
    actionHandler.handle(.release, on: .space)
  }

  @objc private func deleteDown() {
    deleteOnce()
    deleteTimer?.invalidate()
    deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
      guard let self else { return }
      self.deleteTimer = Timer.scheduledTimer(
        timeInterval: 0.08, target: self, selector: #selector(self.deleteOnceObjc),
        userInfo: nil, repeats: true)
    }
  }

  @objc private func deleteUp() {
    deleteTimer?.invalidate()
    deleteTimer = nil
  }

  @objc private func deleteOnceObjc() { deleteOnce() }

  private func deleteOnce() {
    actionHandler.handle(.press, on: .backspace)
    actionHandler.handle(.release, on: .backspace)
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    let w = bounds.width, h = bounds.height
    guard w > 0, h > 0 else { return }
    let tabH: CGFloat = 40, bottomH: CGFloat = 52
    tabBar.frame = CGRect(x: 0, y: 0, width: w, height: tabH)
    var x: CGFloat = 8
    for b in tabButtons {
      let bw = max(52, (b.currentTitle?.count ?? 2) * 16 + 24)
      b.frame = CGRect(x: x, y: 4, width: CGFloat(bw), height: 32)
      x += CGFloat(bw) + 8
    }
    tabBar.contentSize = CGSize(width: x, height: tabH)
    bottomRow.frame = CGRect(x: 0, y: h - bottomH, width: w, height: bottomH)
    for b in bottomRow.subviews {
      switch b.tag {
      case 1: b.frame = CGRect(x: 6, y: 5, width: w * 0.2 - 9, height: bottomH - 10)
      case 2: b.frame = CGRect(x: w * 0.2 + 3, y: 5, width: w * 0.6 - 6, height: bottomH - 10)
      default: b.frame = CGRect(x: w * 0.8 + 3, y: 5, width: w * 0.2 - 9, height: bottomH - 10)
      }
    }
    gridScroll.frame = CGRect(x: 0, y: tabH, width: w, height: max(h - tabH - bottomH, 0))
    let isKaomoji = categoryIndex == Self.categories.count - 1
    let cols: CGFloat = isKaomoji ? 4 : 8
    let cell = w / cols
    for (i, b) in emojiButtons.enumerated() {
      let row = CGFloat(i) / cols
      let col = CGFloat(i).truncatingRemainder(dividingBy: cols)
      b.frame = CGRect(x: col * cell + 2, y: row.rounded(.down) * cell + 2,
                       width: cell - 4, height: cell - 4)
    }
    let rows = ceil(CGFloat(emojiButtons.count) / cols)
    gridScroll.contentSize = CGSize(width: w, height: rows * cell + 8)
  }
}
'''
(dest / "Packages/HamsterKeyboardKit/Sources/View/StandarKeyboard/EmojisKeyboard.swift").write_text(EMOJI_SWIFT)

def fix_emoji_root(s):
    old = """  private var emojisKeyboardView: UIView {
    // TODO:
    let view = UIView()
    view.backgroundColor = .red
    view.translatesAutoresizingMaskIntoConstraints = false
    return view
  }"""
    new = """  private var emojisKeyboardView: UIView {
    let view = EmojisKeyboard(actionHandler: actionHandler, keyboardContext: keyboardContext)
    view.translatesAutoresizingMaskIntoConstraints = false
    return view
  }"""
    assert old in s
    return s.replace(old, new)
patch("Packages/HamsterKeyboardKit/Sources/View/KeyboardRootView.swift", fix_emoji_root)

# 功能键灰减淡:黑15%压在灰底上显重 -> 黑8%,贴苹果浅灰功能键
patch("Packages/HamsterKeyboardKit/Sources/KeyboardKit/Color/KeyboardColorReader.swift",
      lambda s: s.replace("alpha: 0.15)", "alpha: 0.08)"))
# 切键盘大面积空白根治:类型切换时旧约束未停用就清空数组(约束仍挂在已移除视图上),
# 候选栏展开状态残留时 primaryKeyboardView 被移除且工具栏撑满整高 -> 空白消失。
def fix_root_switch(s):
    # 1) 切换前先停用旧动态约束再清空
    s = s.replace("""          // NSLayoutConstraint.deactivate(toolbarCollapseDynamicConstraints)
          toolbarCollapseDynamicConstraints.removeAll(keepingCapacity: true)
          toolbarExpandDynamicConstraints.removeAll(keepingCapacity: true)""",
"""          NSLayoutConstraint.deactivate(toolbarCollapseDynamicConstraints + toolbarExpandDynamicConstraints)
          toolbarCollapseDynamicConstraints.removeAll(keepingCapacity: true)
          toolbarExpandDynamicConstraints.removeAll(keepingCapacity: true)
          // 切键盘强制回候选收起态:工具栏恢复标准高,新键盘必须在场
          candidateViewState = .collapse
          keyboardContext.candidatesViewState = .collapse
          toolbarHeightConstraint?.constant = keyboardContext.heightOfToolbar""")
    # 2) layoutSubviews 展开候选时防零高/超高撑满:高度封顶根视图高,primary 移除前记录
    s = s.replace("""      let toolbarHeight = primaryKeyboardView.bounds.height + keyboardContext.heightOfToolbar""",
"""      let kbH = primaryKeyboardView.bounds.height > 0 ? primaryKeyboardView.bounds.height : max(bounds.height - keyboardContext.heightOfToolbar, 0)
      let toolbarHeight = min(kbH + keyboardContext.heightOfToolbar, max(bounds.height, keyboardContext.heightOfToolbar))""")
    # 3) 收起时若 primary 不在场先加回再激活约束(防约束挂空视图)
    s = s.replace("""      toolbarHeightConstraint?.constant = keyboardContext.heightOfToolbar
      addSubview(primaryKeyboardView)""",
"""      toolbarHeightConstraint?.constant = keyboardContext.heightOfToolbar
      if primaryKeyboardView.superview == nil { addSubview(primaryKeyboardView) }""")
    assert "candidateViewState = .collapse" in s
    assert "deactivate(toolbarCollapseDynamicConstraints + toolbarExpandDynamicConstraints)" in s
    assert "let kbH = primaryKeyboardView.bounds.height" in s
    assert "if primaryKeyboardView.superview == nil" in s
    return s
patch("Packages/HamsterKeyboardKit/Sources/View/KeyboardRootView.swift", fix_root_switch)

# 根视图总高锚定:表情/符号等临时键盘无固有高度,切过去总高塌到只剩工具栏,
# 表情网格零高按钮零尺寸(2026-12-17 #115 自测 FAIL failures=2:emoji-button+emoji-commit)。
# 给根视图一条 defaultHigh 总高约束(工具栏+4行),系统给的高度(required)仍可覆盖。
def fix_root_height(s):
    old = """  override func activateViewConstraints() {
    if keyboardContext.enableToolbar {"""
    new = """  override func activateViewConstraints() {
    let totalHeight = heightAnchor.constraint(equalToConstant:
      (keyboardContext.enableToolbar ? keyboardContext.heightOfToolbar : 0) + layoutConfig.rowHeight * 4)
    totalHeight.priority = .defaultHigh
    totalHeight.isActive = true
    if keyboardContext.enableToolbar {"""
    assert old in s
    s = s.replace(old, new, 1)
    assert "let totalHeight = heightAnchor.constraint" in s
    return s
patch("Packages/HamsterKeyboardKit/Sources/View/KeyboardRootView.swift", fix_root_height)

# viewWillAppear 每次新建根视图却不移除旧的:系统切走再切回就叠一层,
# 旧根视图的 Combine 订阅还活着一起响应类型切换,易空白/错乱。加新前先清旧。
def fix_vc_root_rebuild(s):
    old = """    // 设置键盘的View
    keyboardRootView.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(keyboardRootView)"""
    new = """    // 设置键盘的View(先移除旧根视图,防切键盘反复叠加)
    view.subviews.forEach { $0.removeFromSuperview() }
    keyboardRootView.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(keyboardRootView)"""
    assert old in s
    s = s.replace(old, new, 1)
    assert "view.subviews.forEach { $0.removeFromSuperview() }" in s
    return s
patch("Packages/HamsterKeyboardKit/Sources/Controller/KeyboardInputViewController.swift",
      fix_vc_root_rebuild)

PYEOF

# 零联网自检:键盘代码图内禁止网络 API 与统计/上报 SDK
if grep -rnE "URLSession|URLRequest|Alamofire|NWConnection|CFSocket|dataTask|downloadTask|Firebase|Sentry|Crashlytics|umeng|bugly|UIPasteboard" \
    "$DEST/Packages" "$DEST/HamsterKeyboard" --include=*.swift --include=*.m --include=*.mm; then
  echo "ERROR: network/analytics API found in keyboard code" >&2; exit 1
fi
echo "keyboard setup OK: $(du -sh "$DEST" | cut -f1)"

# Capacitor 已移除:不再 cap sync
rm -rf ~/Library/Developer/Xcode/DerivedData/App-*
# 预编译并把错误发 annotation(便于无登录查错);成功则 workflow 正式编译复用缓存外重编
if ! (cd "$ROOT" && xcodebuild -project ios/App/App.xcodeproj -scheme App -configuration Release -sdk iphoneos -derivedDataPath build/derived CODE_SIGNING_ALLOWED=NO) > /tmp/xcodebuild.log 2>&1; then
  msg=$(grep -E "error:" /tmp/xcodebuild.log | sed -n '1,6p' | tr '\n' '|' | cut -c1-950)
  echo "::error::xcodebuild-fail: $msg"
fi
if [ -n "${GITHUB_ENV:-}" ]; then echo "PATH=$ROOT/scripts/shim:$PATH" >> "$GITHUB_ENV"; fi
echo "keyboard setup done"

# iOS 模拟器键盘验收:构建 Debug -> boot -> install -> 以 --keyboard-selftest 启动,
# 宿主内嵌真实键盘 VC 程序化按键(九键出候选/空格上屏/复打记词/表情点选/返回九键),
# 结果与各阶段截图由 App 写进 Documents,这里取回打印并出 annotation。
# 系统级切键盘/jetsam 模拟器测不了,仍需真机确认(见 sim-test.txt 尾注)。
{
  echo "simulator keyboard selftest $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  SIM_ID=$(xcrun simctl list devices available | grep -E "iPhone 1[567]" | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
  echo "sim_id=$SIM_ID"
  if [ -n "$SIM_ID" ] && (cd "$ROOT" && perl -e 'alarm 900; exec @ARGV' xcodebuild -project ios/App/App.xcodeproj -scheme App -configuration Debug -sdk iphonesimulator -destination "id=$SIM_ID" -derivedDataPath build/sim CODE_SIGNING_ALLOWED=NO) > /tmp/simbuild.log 2>&1; then
    echo "sim_build=ok"
    APP=$(find "$ROOT/build/sim/Build/Products" -name "App.app" -maxdepth 3 | head -1)
    echo "app=$APP"
    ls "$APP/PlugIns" 2>/dev/null || echo "no PlugIns dir"
    ls -lh "$APP/PlugIns/HamsterKeyboard.appex/SharedSupport" 2>/dev/null || echo "no appex SharedSupport"
    # 词库 zip 只嵌 appex;模拟器自测在宿主内跑键盘代码,临时拷一份进宿主包
    # (仅模拟器 Debug 包,正式 IPA 不受影响)
    mkdir -p "$APP/SharedSupport"
    cp "$APP/PlugIns/HamsterKeyboard.appex/SharedSupport/"*.zip "$APP/SharedSupport/" 2>/dev/null || echo "copy SharedSupport fail"
    xcrun simctl boot "$SIM_ID" 2>/dev/null || true
    xcrun simctl bootstatus "$SIM_ID" -b 2>/dev/null || sleep 8
    xcrun simctl install "$SIM_ID" "$APP" && echo "sim_install=ok" || echo "sim_install=fail"
    BID=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Info.plist" 2>/dev/null)
    echo "bundle_id=$BID"
    xcrun simctl launch "$SIM_ID" "$BID" --keyboard-selftest && echo "sim_launch=ok" || echo "sim_launch=fail"
    DATA=$(xcrun simctl get_app_container "$SIM_ID" "$BID" data 2>/dev/null)
    echo "data_container=$DATA"
    RESULT="$DATA/Documents/keyboard-selftest-result.txt"
    for i in $(seq 1 60); do
      if [ -f "$RESULT" ] && grep -q "^RESULT" "$RESULT" 2>/dev/null; then break; fi
      sleep 5
    done
    echo "--- keyboard selftest result ---"
    cat "$RESULT" 2>/dev/null || echo "no result file (timeout/crash)"
    echo "--- screenshots ---"
    ls -lh "$DATA/Documents/"keyboard-selftest-*.png 2>/dev/null || echo "no screenshots"
    xcrun simctl io "$SIM_ID" screenshot "$ROOT/sim-screenshot.png" && echo "sim_screenshot=ok $(stat -f%z "$ROOT/sim-screenshot.png") bytes" || echo "sim_screenshot=fail"
    SUMMARY=$(grep -E "^(RESULT|FAIL|candidates1|committed1|userdb|afterEmoji|kbHeight|afterSwitchHeight)" "$RESULT" 2>/dev/null | tr '\n' ';' | cut -c1-900)
    if grep -q "^RESULT PASS" "$RESULT" 2>/dev/null; then
      echo "::notice::keyboard-selftest PASS $SUMMARY"
    else
      echo "::error::keyboard-selftest FAIL $SUMMARY"
    fi
  else
    echo "sim_build=fail"; grep -E "error:" /tmp/simbuild.log 2>/dev/null | sed -n '1,10p'
    echo "::error::keyboard-selftest sim build fail"
  fi
  echo "note: simulator runs real keyboard VC code in host; system keyboard switching/jetsam still need real device"
} > "$ROOT/sim-test.txt" 2>&1 || true
cat "$ROOT/sim-test.txt"
