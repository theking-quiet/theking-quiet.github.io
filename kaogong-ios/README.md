# 考公100天冲刺 · iOS 版

Capacitor 壳 + 100 天冲刺空间（静态站）打包的 iOS 应用。

- 网页内容：`theking-quiet/theking-quiet.github.io` 仓库里的 `kaogong-100/`（36,194 道题 + 22 节课），构建时从 Pages 仓库拉取，不放在本仓库。
- 构建：GitHub Actions 云 Mac（见 `.github/workflows/ios-build.yml`），编无签名 IPA，Artifacts 里下载，用 Sideloadly 自签安装（免费 Apple ID，7 天重签）。
- Bundle ID：`com.kaogong.app.ai`；显示名：考公100天冲刺。

## 安装

1. 打开本仓库 Actions 页，找到最新一次成功的 `Build iOS IPA (unsigned)` 运行，下载 Artifacts 里的 `Kaogong100-unsigned.ipa`。
2. 电脑上用 Sideloadly（或 AltStore）把 IPA 装到 iPhone 上（免费 Apple ID 登录）。
3. iPhone 上信任开发者证书后打开使用。7 天后证书过期，用 Sideloadly 重新签一次即可。

## 更新内容

网页内容改动后，只要推一次本仓库（或在 Actions 页手动触发 `Build iOS IPA (unsigned)`），就会重新拉取最新网页文件并编出新 IPA，下载重装即可。

## 本地开发

- `npm install` → `npx cap sync ios`（需要 Mac + Xcode 才能真机编译）。

<!-- build trigger 2026-12-14 v26 -->

<!-- build trigger 2026-12-14 v27 -->

<!-- build trigger 2026-12-16 ios112-runner-retry -->

<!-- build trigger 2026-12-23 native P0 retry -->
<!-- build trigger retry2 -->
<!-- build trigger retry3 2026-12-24 -->
<!-- build trigger retry4 2026-12-24 -->
<!-- build trigger retry5 2026-12-24 -->
