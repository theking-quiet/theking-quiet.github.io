# 阅读 · iOS 版

Capacitor 壳 + 本地阅读器静态站（`reader/`）打包的 iOS 应用。纯本机，
只支持 EPUB 和 TXT，没有账号、没有云同步、没有在线书城。

- 网页内容：`theking-quiet/theking-quiet.github.io` 仓库里的 `reader/`，
  构建时从 Pages 仓库拉取，不放在本仓库。
- 构建：GitHub Actions 云 Mac（见 `.github/workflows/reader-ios-build.yml`），
  编无签名 IPA，Artifacts 里下载，用 Sideloadly 自签安装（免费 Apple ID，7 天重签）。
  **本工作流只接受手动触发（workflow_dispatch），推文件不会自动开编。**
- Bundle ID：`com.tamei.reader`；显示名：阅读。
- 图标/启动图：`ios/App/App/Assets.xcassets/` 里已放占位图（绿底白字“阅”），
  PNG 不能走 push-files（只收 UTF-8 文本），已传到 Supabase 公开桶
  `kaogong-img` 的 `reader/` 路径下（公开可读，无 key），工作流构建时
  curl 下来放进资源目录；换图标时替换 Supabase 上的同名文件即可，
  不用改工作流。
- 插件（已装进 `package.json` / `package-lock.json`，`Podfile` 里也写了
  对应的 pod）：`@capawesome/capacitor-file-picker` 6.2.0（系统文件选择器）、
  `@capacitor/filesystem` 6.0.4（书文件存沙箱 `Library/NoCloud/reader/`）。
  网页 JS 不走打包器：插件 ESM 以 importmap 形式放在 `reader/vendor/cap/`，
  构建时随网页文件一起拷进 `www/`。升级插件后要重新核对
  `reader/vendor/cap/` 里的 ESM 文件（相对 import 要带 `.js` 后缀）。

## 安装

1. 打开本仓库 Actions 页，找到最新一次成功的 `Build Reader iOS IPA (unsigned)` 运行，下载 Artifacts 里的 `Reader-unsigned.ipa`。
2. 电脑上用 Sideloadly（或 AltStore）把 IPA 装到 iPhone 上（免费 Apple ID 登录）。
3. iPhone 上信任开发者证书后打开使用。7 天后证书过期，用 Sideloadly 重新签一次即可。

## 更新内容

网页内容改动后，在 Actions 页手动触发 `Build Reader iOS IPA (unsigned)`，
就会重新拉取最新网页文件并编出新 IPA，下载重装即可。
注意：debug 签名每次构建都不同，大版本更新后可能需要先卸载旧版再装新版；
本地书籍与进度存在本机，卸载会丢失，开发子任务如要做导出/备份功能见 `reader/README.md`。

## 本地开发

- `npm install` → 把 `reader/` 的网页文件拷进 `www/` → `npx cap sync ios`
  （需要 Mac + Xcode 才能真机编译；`www/` 是构建期生成的占位目录，
  不要把开发中的网页文件直接提交进 `www/`，源头永远是 `reader/`）。
