# 阅读 · 网页版（v1.0）

iOS 本地阅读器的网页版。纯本机、只支持 EPUB 和 TXT。
上线路径：网页版（仓库 `reader/`）→ Capacitor 套壳（`reader-ios/`）→
GitHub Actions 云编 IPA（`.github/workflows/reader-ios-build.yml`）。
显示名：**阅读**；Bundle ID：`com.tamei.reader`。

## 功能（v1.0，按 ui-spec.md）

| 功能 | 实现 |
| --- | --- |
| 导入 | 系统文件选择器多选 EPUB/TXT：App 内优先 `@capawesome/capacitor-file-picker` 6.2.0，网页版与插件不可用时回落 `<input type=file>`（WKWebView 里同样能调起系统选择器）；单本解析超时 15 秒、>200MB、损坏、错格式一律跳过继续、最后汇总一句人话提示 |
| EPUB | 自写 JSZip 解析（书名/作者/封面缩略图/目录：EPUB3 nav → NCX → spine），`epub.js` 0.3.93 渲染（滑动翻页/上下滚动）；注意：不要在首次 display 前调 `rendition.resize()`，0.3.93 会抛错 |
| TXT | 自写分章（UTF-8 严格解码失败回退 GBK；`第X章/节/回/卷`、Chapter X、楔子/序章/终章等；<2 章时整本为一章「全文」）；自写渲染器：翻页模式按视口高度分页、滚动模式连续滚动 |
| 书架 | 默认简洁列表（封面+书名+作者+进度条+百分比+上次读到）；立体书架 Cover Flow（只动 transform/opacity、最多 7 个封面节点、惯性+吸附+循环轮播），设置总开关 + 顶栏切换，首次开启 3 秒流畅度自检（≥55fps 且掉帧 ≤3 次才保留，否则回落列表并只提示一次）；搜索（>10 本出现）、排序（最近阅读/书名/导入时间）、重命名、删除（二次确认） |
| 阅读 | 目录抽屉、断点续读（EPUB 存 CFI、TXT 存页码/滚动位置，回到位置后轻提示）、书签；字号 14–24、行距/页边距/对齐、翻页方式；浅色/深色/护眼/纸色四主题 + 夜间 + 跟随系统；点按分区左 30%/中 40%/右 30%；进度百分比与滑块；设置面板实时预览 |
| 字体 | 默认 iOS 系统字体；17 个 SIL OFL 1.1 开源字体按需下载（`fonts-catalog.js`，由 `fonts-catalog.json` 生成）：CJK 只提供 Regular，单字重单个下；下载走 fetch（fonts.gstatic.com、raw.githubusercontent.com 带 ACAO，可直接下）；霞鹜文楷完整版/Lite 的 GitHub Releases 直链无跨域头、jsDelivr gh 镜像已核实 404（只镜像 git 文件，不镜像 Releases 附件），界面如实标注、下载失败给人话提示 |
| 存储 | 元数据 IndexedDB；书文件网页版放 IndexedDB blob，App 内优先 Capacitor Filesystem 沙箱 `Library/NoCloud/reader/`（不进 iCloud 备份），不可用时回落 IndexedDB；不设书本数量或大小的人为上限；备份导出：书架元数据 + 进度 + 书签打成一个 JSON 文件 |

## 文件

| 文件 | 作用 |
| --- | --- |
| `index.html` | 完整 UI：书架/阅读/设置/字体页 + 目录抽屉/设置面板/书签浮层；viewport 已锁死（`width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no, viewport-fit=cover`） |
| `app.js` | 全部逻辑（手写 JS，无打包步骤）；`window.Reader` 暴露导入/打开/解析等入口供验证 |
| `cap-plugins.js` | ES module：importmap 引入 Capacitor 插件 ESM；加载失败不阻塞，回落网页导入/存储 |
| `fonts-catalog.js` | 字体目录（17 字体，含各字体 OFL 许可链接） |
| `sw.js` | Service Worker，缓存版本 **v1**，预缓存应用壳；改动缓存内容时递增版本号 |
| `vendor/epub.js` | epub.js **0.3.93**（BSD-2-Clause，见 `epub.js.LICENSE`） |
| `vendor/jszip.min.js` | JSZip **3.10.2**（MIT 或 GPL-3.0 双许可，见 `jszip.min.js.LICENSE`） |
| `vendor/cap/` | Capacitor 6 核心与插件的 ESM 副本（无打包器直接用）：`capacitor-umd.js` + `capacitor-core.js`、`file-picker/`（@capawesome/capacitor-file-picker 6.2.0）、`filesystem/`（@capacitor/filesystem 6.0.4）。注意：插件 ESM 原文件里的 `'./web'`、`'./definitions'` 无后缀，浏览器 import 要求写全 `.js`，此处已改好；升级插件版本后要重新核对后缀 |

## 约定

- viewport 永远锁死，不要放开缩放（用户在考公 App 上抱怨过误触放大）。
- 改动 `sw.js` 缓存内容时，`CACHE_NAME` 版本号必须递增（v1→v2……），否则用户手机上的旧缓存不会更新。
- 字体：只用系统字体或开源字体按需下载，不要外链商业字体。
- 不做：PDF、听书/TTS、云同步、Supabase（运行时绝不调用）。
- 本地验证：`python3 -m http.server` 起服务后在桌面浏览器打开；真机验证用 Safari 打开 Pages 地址或后续的 IPA。注意：本机 headless Chrome 直连外网会被拦，字体下载验证要走 127.0.0.1:18080 转发代理；另 IndexedDB 在 `--virtual-time-budget` 下不推进，要用真实时间（CDP）测。

## 已知待真机核实

- Capacitor 插件在真机 WKWebView 里的原生桥接（系统文件选择器、沙箱 Filesystem）：网页版已验证 web 回落路径，真机首次编 IPA 后需实测。
- 立体书架在 iPhone 16 Pro 真机上的帧率自检与触觉反馈（网页端无 `navigator.vibrate`，iOS 上靠原生触觉，本版未接原生触觉插件）。
