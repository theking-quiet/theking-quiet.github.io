/* 阅读 · 字体目录（由 fonts-catalog.json 生成，2026-12-05 核实）
 * 37 个开源字体，按需下载、按字重单个下：36 个 SIL OFL 1.1 + 1 个 IPA Font License v1.0（霞鹜緻宋）。
 * 下载地址核实：fonts.gstatic.com 与 raw.githubusercontent.com 返回 ACAO:*，
 * WKWebView 内 fetch 可用；GitHub Releases 直链落到 release-assets.
 * githubusercontent.com，不带 ACAO 头，网页 fetch 会被跨域拦——
 * jsDelivr gh 镜像已核实对 Releases 资产返回 404（它只镜像 git 文件，
 * 不镜像 Releases 附件），故霞鹜文楷（完整版/Lite）与朱雀仿宋三个条目标注
 * webDownloadable:false，界面会如实提示，下载失败不闪退。朱雀仿宋官方只提供
 * zip 包，App 内暂不支持解压下载。芫荽走 raw 直链，可直接下载。新增的霞鹜緻宋
 * 与得意黑亦然（Releases 直链无 ACAO 头；得意黑只有 zip 包）。
 * CJK 字体只提供 Regular（400）下载；西文可变字体 woff2 单文件覆盖 400-700。
 */
'use strict';
window.FONTS_CATALOG = 
{
 "version": 2,
 "licenseNote": "全部 37 个字体均为开源协议，可免费嵌入 App、随软件分发、按需下载到用户本机；其中 36 个为 SIL OFL 1.1，霞鹜緻宋为 IPA Font License v1.0；分发时须随附对应许可文本，不得单独售卖字体文件，不得改名后以原名再发行。",
 "fonts": [
  {
   "id": "noto-serif-sc",
   "name": "Noto Serif SC",
   "nameZh": "思源宋体",
   "lang": "zh",
   "style": "serif",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/notoserifsc/OFL.txt",
   "note": "简体中文全套字形（Noto Serif CJK SC，覆盖 GBK 及常用生僻字）。与 Source Han Serif SC 同源（同一套字形，Google 发行版）。无官方单文件 woff2；Google Fonts 的 woff2 按 unicode-range 切成上百个分片，不适合单文件下载，故只列 OTF。单字重约 24MB。整包备选：https://github.com/notofonts/noto-cjk/releases/download/Serif2.003/09_NotoSerifCJKsc.zip（138,631,496 字节，含全部 7 个字重）。raw.githubusercontent.com 带 Access-Control-Allow-Origin: *，App 内 fetch 可用。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "otf",
     "bytes": 24543080,
     "url": "https://raw.githubusercontent.com/notofonts/noto-cjk/main/Serif/OTF/SimplifiedChinese/NotoSerifCJKsc-Regular.otf"
    },
    {
     "weight": 500,
     "format": "otf",
     "bytes": 24805308,
     "url": "https://raw.githubusercontent.com/notofonts/noto-cjk/main/Serif/OTF/SimplifiedChinese/NotoSerifCJKsc-Medium.otf"
    },
    {
     "weight": 700,
     "format": "otf",
     "bytes": 25521460,
     "url": "https://raw.githubusercontent.com/notofonts/noto-cjk/main/Serif/OTF/SimplifiedChinese/NotoSerifCJKsc-Bold.otf"
    }
   ]
  },
  {
   "id": "source-han-serif-sc",
   "name": "Source Han Serif SC",
   "nameZh": "思源宋体（Adobe 版）",
   "lang": "zh",
   "style": "serif",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/adobe-fonts/source-han-serif/release/LICENSE.txt",
   "note": "简体中文全套字形（Source Han Serif 2.003R）。与 Noto Serif SC 同源，Adobe 官方发行版；两个版本字形相同，任选其一即可，目录里并列是为多一条下载通道。无官方单文件 woff2，只列 OTF，单字重约 24MB。raw.githubusercontent.com 带 Access-Control-Allow-Origin: *。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 300,
     "format": "otf",
     "bytes": 24501300,
     "url": "https://raw.githubusercontent.com/adobe-fonts/source-han-serif/release/OTF/SimplifiedChinese/SourceHanSerifSC-Light.otf"
    },
    {
     "weight": 400,
     "format": "otf",
     "bytes": 24543332,
     "url": "https://raw.githubusercontent.com/adobe-fonts/source-han-serif/release/OTF/SimplifiedChinese/SourceHanSerifSC-Regular.otf"
    },
    {
     "weight": 500,
     "format": "otf",
     "bytes": 24805580,
     "url": "https://raw.githubusercontent.com/adobe-fonts/source-han-serif/release/OTF/SimplifiedChinese/SourceHanSerifSC-Medium.otf"
    },
    {
     "weight": 700,
     "format": "otf",
     "bytes": 25521732,
     "url": "https://raw.githubusercontent.com/adobe-fonts/source-han-serif/release/OTF/SimplifiedChinese/SourceHanSerifSC-Bold.otf"
    }
   ]
  },
  {
   "id": "zcool-xiaowei",
   "name": "ZCOOL XiaoWei",
   "nameZh": "站酷小薇体",
   "lang": "zh",
   "style": "serif",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/zcoolxiaowei/OFL.txt",
   "note": "宋体风格，仅 Regular 一个字重，文件仅 6.3MB。字库覆盖为常用字级别（非思源级全套），长文遇到生僻字会回退到系统字体，适合标题、短文和轻量正文，不建议作唯一正文字体。raw.githubusercontent.com 带 Access-Control-Allow-Origin: *。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 6313808,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/zcoolxiaowei/ZCOOLXiaoWei-Regular.ttf"
    }
   ]
  },
  {
   "id": "noto-sans-sc",
   "name": "Noto Sans SC",
   "nameZh": "思源黑体",
   "lang": "zh",
   "style": "sans",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/notosanssc/OFL.txt",
   "note": "简体中文全套字形（Noto Sans CJK SC）。与 Source Han Sans SC 同源（Google 发行版）。无官方单文件 woff2，只列 OTF，单字重约 16MB。整包备选：Noto Sans CJK SC 全部字重 zip 约 95MB（以 Source Han Sans SC 的 09_SourceHanSansSC.zip 实测 95,177,106 字节为参照）。raw.githubusercontent.com 带 Access-Control-Allow-Origin: *。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "otf",
     "bytes": 16437364,
     "url": "https://raw.githubusercontent.com/notofonts/noto-cjk/main/Sans/OTF/SimplifiedChinese/NotoSansCJKsc-Regular.otf"
    },
    {
     "weight": 500,
     "format": "otf",
     "bytes": 16523632,
     "url": "https://raw.githubusercontent.com/notofonts/noto-cjk/main/Sans/OTF/SimplifiedChinese/NotoSansCJKsc-Medium.otf"
    },
    {
     "weight": 700,
     "format": "otf",
     "bytes": 17002248,
     "url": "https://raw.githubusercontent.com/notofonts/noto-cjk/main/Sans/OTF/SimplifiedChinese/NotoSansCJKsc-Bold.otf"
    }
   ]
  },
  {
   "id": "source-han-sans-sc",
   "name": "Source Han Sans SC",
   "nameZh": "思源黑体（Adobe 版）",
   "lang": "zh",
   "style": "sans",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/adobe-fonts/source-han-sans/release/LICENSE.txt",
   "note": "简体中文全套字形（Source Han Sans 2.005R）。与 Noto Sans SC 同源，Adobe 官方发行版；任选其一即可。无官方单文件 woff2，只列 OTF，单字重约 16MB。整包备选：https://github.com/adobe-fonts/source-han-sans/releases/download/2.005R/09_SourceHanSansSC.zip（95,177,106 字节，含全部 7 个字重）。raw.githubusercontent.com 带 Access-Control-Allow-Origin: *。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 300,
     "format": "otf",
     "bytes": 16460112,
     "url": "https://raw.githubusercontent.com/adobe-fonts/source-han-sans/release/OTF/SimplifiedChinese/SourceHanSansSC-Light.otf"
    },
    {
     "weight": 400,
     "format": "otf",
     "bytes": 16529832,
     "url": "https://raw.githubusercontent.com/adobe-fonts/source-han-sans/release/OTF/SimplifiedChinese/SourceHanSansSC-Regular.otf"
    },
    {
     "weight": 500,
     "format": "otf",
     "bytes": 16546328,
     "url": "https://raw.githubusercontent.com/adobe-fonts/source-han-sans/release/OTF/SimplifiedChinese/SourceHanSansSC-Medium.otf"
    },
    {
     "weight": 700,
     "format": "otf",
     "bytes": 16963428,
     "url": "https://raw.githubusercontent.com/adobe-fonts/source-han-sans/release/OTF/SimplifiedChinese/SourceHanSansSC-Bold.otf"
    }
   ]
  },
  {
   "id": "lxgw-wenkai",
   "name": "LXGW WenKai",
   "nameZh": "霞鹜文楷",
   "lang": "zh",
   "style": "kai",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/lxgw/LxgwWenKai/main/OFL.txt",
   "note": "简体中文全套字形（v1.530，基于 Fontworks Klee One 改造，含简繁常用字及 GBK 扩展）。只有 Light/Regular/Medium 三个字重，无 Bold（加粗需 App 端合成或只用 Medium 代替）。无 woff2，只有 TTF，单文件约 26MB。注意：GitHub Releases 直链最终地址（objects.githubusercontent.com）不返回 Access-Control-Allow-Origin，WKWebView 里直接 fetch 会被跨域拦；原生 URLSession 下载不受影响，或改走 jsDelivr 镜像。",
   "webDownloadable": false,
   "files": [
    {
     "weight": 300,
     "format": "ttf",
     "bytes": 28625516,
     "url": "https://github.com/lxgw/LxgwWenKai/releases/download/v1.530/LXGWWenKai-Light.ttf"
    },
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 25928940,
     "url": "https://github.com/lxgw/LxgwWenKai/releases/download/v1.530/LXGWWenKai-Regular.ttf"
    },
    {
     "weight": 500,
     "format": "ttf",
     "bytes": 25800076,
     "url": "https://github.com/lxgw/LxgwWenKai/releases/download/v1.530/LXGWWenKai-Medium.ttf"
    }
   ]
  },
  {
   "id": "lxgw-wenkai-lite",
   "name": "LXGW WenKai Lite",
   "nameZh": "霞鹜文楷 Lite",
   "lang": "zh",
   "style": "kai",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/lxgw/LxgwWenKai-Lite/main/OFL.txt",
   "note": "霞鹜文楷轻量版（v1.530），删减生僻字后单文件约 14MB，比完整版小约 45%，日常小说正文足够，遇到生僻字会回退。同样只有 Light/Regular/Medium，无 Bold、无 woff2。同款跨域提醒：GitHub Releases 直链无 ACAO 头，原生下载可用，WKWebView fetch 会被拦。",
   "webDownloadable": false,
   "files": [
    {
     "weight": 300,
     "format": "ttf",
     "bytes": 15670668,
     "url": "https://github.com/lxgw/LxgwWenKai-Lite/releases/download/v1.530/LXGWWenKaiLite-Light.ttf"
    },
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 13949472,
     "url": "https://github.com/lxgw/LxgwWenKai-Lite/releases/download/v1.530/LXGWWenKaiLite-Regular.ttf"
    },
    {
     "weight": 500,
     "format": "ttf",
     "bytes": 13801408,
     "url": "https://github.com/lxgw/LxgwWenKai-Lite/releases/download/v1.530/LXGWWenKaiLite-Medium.ttf"
    }
   ]
  },
  {
   "id": "zhuque-fangsong",
   "name": "Zhuque Fangsong",
   "nameZh": "朱雀仿宋",
   "lang": "zh",
   "style": "serif",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/TrionesType/zhuque/main/LICENSE.txt",
   "note": "简体仿宋 · 轻盈书卷气，字体预览版（v0.212，TrionesType）。官方只提供 zip 包（内含 ZhuqueFangsong-Regular.ttf，8,824,084 字节）；GitHub Releases 直链无跨域头，WKWebView 里打不开，先用其他字体。",
   "webDownloadable": false,
   "files": [
    {
     "weight": 400,
     "format": "zip",
     "bytes": 5743932,
     "url": "https://github.com/TrionesType/zhuque/releases/download/v0.212/ZhuqueFangsong-v0.212.zip",
     "archiveEntry": "ZhuqueFangsong-Regular.ttf"
    }
   ]
  },
  {
   "id": "iansui",
   "name": "Iansui",
   "nameZh": "芫荽",
   "lang": "zh",
   "style": "kai",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/ButTaiwan/iansui/main/OFL.txt",
   "note": "繁体楷书 · 台湾字形与温润笔意（v1.020，ButTaiwan）。常用繁体字齐全；简体小说正文慎用（缺简体字形会回退系统字体）。单文件约 9.4MB。raw.githubusercontent.com 带 ACAO，App 内可直接下载。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 9447424,
     "url": "https://raw.githubusercontent.com/ButTaiwan/iansui/v1.020/fonts/ttf/Iansui-Regular.ttf"
    }
   ]
  },
  {
   "id": "zcool-qingke-huangyou",
   "name": "ZCOOL QingKe HuangYou",
   "nameZh": "站酷庆科黄油体",
   "lang": "zh",
   "style": "rounded",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/zcoolqingkehuangyou/OFL.txt",
   "note": "圆润粗黑的圆体风格，仅 Regular 一个字重，8.3MB。站酷官方以 OFL-1.1 在 Google Fonts 发行，允许嵌入 App、随软件分发（不得单独售卖字体文件）。字库覆盖为常用字级别，非全套，长文生僻字会回退，定位是标题/装饰/短文用圆体，不是正文字体。raw.githubusercontent.com 带 Access-Control-Allow-Origin: *。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 8328684,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/zcoolqingkehuangyou/ZCOOLQingKeHuangYou-Regular.ttf"
    }
   ]
  },
  {
   "id": "zcool-kuaile",
   "name": "ZCOOL KuaiLe",
   "nameZh": "站酷快乐体",
   "lang": "zh",
   "style": "rounded",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/zcoolkuaile/OFL.txt",
   "note": "圆润活泼的手写感圆体，仅 Regular 一个字重，仅 1.5MB。OFL-1.1，允许嵌入 App、随软件分发。只收 6763 个 GB2312 汉字，覆盖有限，标题/装饰用，不适合正文。raw.githubusercontent.com 带 Access-Control-Allow-Origin: *。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 1514968,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/zcoolkuaile/ZCOOLKuaiLe-Regular.ttf"
    }
   ]
  },
  {
   "id": "eb-garamond",
   "name": "EB Garamond",
   "nameZh": "EB 加拉蒙",
   "lang": "en",
   "style": "serif",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/ebgaramond/OFL.txt",
   "note": "西文衬线，拉丁文。woff2 为可变字体（variable），同一文件覆盖 400-700 字重，仅 44KB，优先用它；TTF 为可变字体备选（851KB）。fonts.gstatic.com 带 Access-Control-Allow-Origin: *，App 内 fetch 可用。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "woff2",
     "bytes": 44172,
     "url": "https://fonts.gstatic.com/s/ebgaramond/v33/SlGUmQSNjdsmc35JDF1K5GR1SDk_YAPI.woff2"
    },
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 851176,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/ebgaramond/EBGaramond%5Bwght%5D.ttf"
    }
   ]
  },
  {
   "id": "literata",
   "name": "Literata",
   "nameZh": "Literata",
   "lang": "en",
   "style": "serif",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/literata/OFL.txt",
   "note": "西文衬线，拉丁文，原为 Google Play Books 正文字体，屏幕长文阅读优化。woff2 为可变字体（400-700），仅 86KB；TTF 备选 955KB。fonts.gstatic.com 带 Access-Control-Allow-Origin: *。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "woff2",
     "bytes": 85780,
     "url": "https://fonts.gstatic.com/s/literata/v40/or3PQ6P12-iJxAIgLa78DkTtAoDhk0oVpaK3YLanFLHpPf2TbLi4J_HWTEKVt8k.woff2"
    },
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 955132,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/literata/Literata%5Bopsz%2Cwght%5D.ttf"
    }
   ]
  },
  {
   "id": "merriweather",
   "name": "Merriweather",
   "nameZh": "Merriweather",
   "lang": "en",
   "style": "serif",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/merriweather/OFL.txt",
   "note": "西文衬线，拉丁文，大 x-height，屏幕阅读友好。woff2 为可变字体（400-700），仅 98KB；TTF 备选是全可变字体，4.6MB，偏大，一般不用。fonts.gstatic.com 带 Access-Control-Allow-Origin: *。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "woff2",
     "bytes": 97608,
     "url": "https://fonts.gstatic.com/s/merriweather/v33/u-4e0qyriQwlOrhSvowK_l5UcA6zuSYEqOzpPe3HOZJ5eX1WtLaQwmYiSeqqJ-mXq1Gi.woff2"
    },
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 4628080,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/merriweather/Merriweather%5Bopsz%2Cwdth%2Cwght%5D.ttf"
    }
   ]
  },
  {
   "id": "lora",
   "name": "Lora",
   "nameZh": "Lora",
   "lang": "en",
   "style": "serif",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/lora/OFL.txt",
   "note": "西文衬线，拉丁文，笔触柔和，适合长文。woff2 为可变字体（400-700），仅 38KB；TTF 备选 212KB。fonts.gstatic.com 带 Access-Control-Allow-Origin: *。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "woff2",
     "bytes": 37792,
     "url": "https://fonts.gstatic.com/s/lora/v37/0QIvMX1D_JOuMwr7I_FMl_E.woff2"
    },
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 212196,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/lora/Lora%5Bwght%5D.ttf"
    }
   ]
  },
  {
   "id": "source-serif-4",
   "name": "Source Serif 4",
   "nameZh": "思源衬线（西文）",
   "lang": "en",
   "style": "serif",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/sourceserif4/OFL.txt",
   "note": "西文衬线，拉丁文，Adobe 思源系列的西文字体，与思源黑/宋体搭配合适。woff2 为可变字体（400-700），122KB；TTF 备选 1.2MB。fonts.gstatic.com 带 Access-Control-Allow-Origin: *。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "woff2",
     "bytes": 122168,
     "url": "https://fonts.gstatic.com/s/sourceserif4/v15/vEFI2_tTDB4M7-auWDN0ahZJW1gb8te1Xb7G.woff2"
    },
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 1209508,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/sourceserif4/SourceSerif4%5Bopsz%2Cwght%5D.ttf"
    }
   ]
  },
  {
   "id": "atkinson-hyperlegible",
   "name": "Atkinson Hyperlegible",
   "nameZh": "阿特金森无障碍体",
   "lang": "en",
   "style": "sans",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/googlefonts/atkinson-hyperlegible/main/OFL.txt",
   "note": "西文无衬线，拉丁文，美国盲人协会（Braille Institute）为低视力读者设计，字母区分度高（b/d、p/q、I/l/1 易区分），无障碍方向首选。两个字重各约 11KB，极小。fonts.gstatic.com 带 Access-Control-Allow-Origin: *。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "woff2",
     "bytes": 11208,
     "url": "https://fonts.gstatic.com/s/atkinsonhyperlegible/v12/9Bt23C1KxNDXMspQ1lPyU89-1h6ONRlW45G04pIoWQeCbA.woff2"
    },
    {
     "weight": 700,
     "format": "woff2",
     "bytes": 11364,
     "url": "https://fonts.gstatic.com/s/atkinsonhyperlegible/v12/9Bt73C1KxNDXMspQ1lPyU89-1h6ONRlW45G8Wbc9dCWPRl-uFQ.woff2"
    },
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 54348,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/atkinsonhyperlegible/AtkinsonHyperlegible-Regular.ttf"
    },
    {
     "weight": 700,
     "format": "ttf",
     "bytes": 55256,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/atkinsonhyperlegible/AtkinsonHyperlegible-Bold.ttf"
    }
   ]
  },
  {
   "id": "inter",
   "name": "Inter",
   "nameZh": "Inter",
   "lang": "en",
   "style": "sans",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/inter/OFL.txt",
   "note": "西文无衬线，拉丁文，屏幕界面/正文通用。woff2 为可变字体（400-700），仅 48KB；TTF 备选 877KB。fonts.gstatic.com 带 Access-Control-Allow-Origin: *。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "woff2",
     "bytes": 48432,
     "url": "https://fonts.gstatic.com/s/inter/v20/UcC73FwrK3iLTeHuS_nVMrMxCp50SjIa1ZL7W0Q5nw.woff2"
    },
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 876576,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/inter/Inter%5Bopsz%2Cwght%5D.ttf"
    }
   ]
  },
  {
   "id": "source-sans-3",
   "name": "Source Sans 3",
   "nameZh": "思源黑（西文）",
   "lang": "en",
   "style": "sans",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/sourcesans3/OFL.txt",
   "note": "西文无衬线，拉丁文，Adobe 思源系列的西文字体，与思源宋体/黑体搭配最协调。woff2 为可变字体（400-700），仅 29KB；TTF 备选 646KB。fonts.gstatic.com 带 Access-Control-Allow-Origin: *。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "woff2",
     "bytes": 28804,
     "url": "https://fonts.gstatic.com/s/sourcesans3/v20/nwpStKy2OAdR1K-IwhWudF-R3w8aZejf5Hc.woff2"
    },
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 646340,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/sourcesans3/SourceSans3%5Bwght%5D.ttf"
    }
   ]
  },
  {
   "id": "genyomin-2-tw",
   "name": "GenYoMin 2 TW",
   "nameZh": "源樣明體",
   "lang": "zh",
   "style": "serif",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/ButTaiwan/genyo-font/master/SIL_Open_Font_License_1.1.txt",
   "note": "繁体传统宋体 · 端正耐看，繁体书与文言阅读的正文首选（GenYoMin 2 TW-R，ButTaiwan，约 15.5MB）。raw.githubusercontent.com 带 Access-Control-Allow-Origin: *，App 内可直接下载。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "otf",
     "bytes": 16221020,
     "url": "https://raw.githubusercontent.com/ButTaiwan/genyo-font/master/otf/TW/GenYoMin2TW-R.otf"
    }
   ]
  },
  {
   "id": "genryumin-2-tw",
   "name": "GenRyuMin 2 TW",
   "nameZh": "源流明體",
   "lang": "zh",
   "style": "serif",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/ButTaiwan/genryu-font/master/SIL_Open_Font_License_1.1.txt",
   "note": "繁体文艺宋体 · 修长秀气，小说与散文长文最舒服（GenRyuMin 2 TW-R，ButTaiwan，约 15.7MB）。raw 直链可直接下载。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "otf",
     "bytes": 16449288,
     "url": "https://raw.githubusercontent.com/ButTaiwan/genryu-font/master/otf/TW/GenRyuMin2TW-R.otf"
    }
   ]
  },
  {
   "id": "genwanmin-2-tw",
   "name": "GenWanMin 2 TW",
   "nameZh": "源雲明體",
   "lang": "zh",
   "style": "serif",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/ButTaiwan/genwan-font/master/SIL_Open_Font_License_1.1.txt",
   "note": "繁体柔和宋体 · 笔触圆润温和，轻松读物与睡前长文（GenWanMin 2 TW-R，ButTaiwan，约 21.7MB）。raw 直链可直接下载。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "otf",
     "bytes": 22772928,
     "url": "https://raw.githubusercontent.com/ButTaiwan/genwan-font/master/otf/TW/GenWanMin2TW-R.otf"
    }
   ]
  },
  {
   "id": "lxgw-zhisong",
   "name": "LXGW ZhiSong",
   "nameZh": "霞鹜緻宋",
   "lang": "zh",
   "style": "serif",
   "license": "IPA-1.0",
   "licenseUrl": "https://cdn.jsdelivr.net/gh/lxgw/LxgwZhiSong@main/LICENSE.md",
   "note": "简繁宋体 · 最轻的宋体（约 8.4MB），现代惯用写法，简繁都覆盖。协议是 IPA Font License v1.0（不是 OFL）。GitHub Releases 直链无 ACAO 头，网页 fetch 会被拦，标 webDownloadable:false，原生下载可用。",
   "webDownloadable": false,
   "files": [
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 8791958,
     "url": "https://github.com/lxgw/LxgwZhiSong/releases/download/v1.003/LXGWZhiSongMN.ttf"
    }
   ]
  },
  {
   "id": "smiley-sans",
   "name": "Smiley Sans",
   "nameZh": "得意黑",
   "lang": "zh",
   "style": "sans",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/atelier-anchor/smiley-sans/main/LICENSE",
   "note": "圆润活泼的黑体，轻小说与轻松读物换口味；注意这款字天生就是斜体（只有 Oblique 一个款式）。官方只提供 zip 包（内含 SmileySans-Oblique.ttf，约 2.5MB）；Releases 直链无 ACAO 头，网页端不可直接下载。",
   "webDownloadable": false,
   "files": [
    {
     "weight": 400,
     "format": "zip",
     "bytes": 5781344,
     "url": "https://github.com/atelier-anchor/smiley-sans/releases/download/v2.0.1/smiley-sans-v2.0.1.zip",
     "archiveEntry": "SmileySans-Oblique.ttf"
    }
   ]
  },
  {
   "id": "ibm-plex-serif",
   "name": "IBM Plex Serif",
   "nameZh": "IBM Plex Serif",
   "lang": "en",
   "style": "serif",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/ibmplexserif/OFL.txt",
   "note": "西文衬线，IBM 官方衬线，结构清晰，极轻，英文正文性价比最高。TTF 单文件约 159KB，raw 直链可直接下载。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 163068,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/ibmplexserif/IBMPlexSerif-Regular.ttf"
    }
   ]
  },
  {
   "id": "pt-serif",
   "name": "PT Serif",
   "nameZh": "PT Serif",
   "lang": "en",
   "style": "serif",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/ptserif/OFL.txt",
   "note": "西文衬线，俄罗斯报刊经典衬线，笔画结实，屏幕长文不累眼。TTF 单文件约 351KB，raw 直链可直接下载。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 359048,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/ptserif/PTSerif-Regular.ttf"
    }
   ]
  },
  {
   "id": "spectral",
   "name": "Spectral",
   "nameZh": "Spectral",
   "lang": "en",
   "style": "serif",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/spectral/OFL.txt",
   "note": "西文衬线，为屏幕阅读设计的柔和衬线，书卷气，英文小说首选之一。TTF 单文件约 255KB，raw 直链可直接下载。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 261088,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/spectral/Spectral-Regular.ttf"
    }
   ]
  },
  {
   "id": "crimson-pro",
   "name": "Crimson Pro",
   "nameZh": "Crimson Pro",
   "lang": "en",
   "style": "serif",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/crimsonpro/OFL.txt",
   "note": "西文衬线，经典 Garalde 风衬线，文学气质浓，电子书正文标杆。可变字体，TTF 按默认实例（400 Regular）加载，约 241KB。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 246324,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/crimsonpro/CrimsonPro%5Bwght%5D.ttf"
    }
   ]
  },
  {
   "id": "newsreader",
   "name": "Newsreader",
   "nameZh": "Newsreader",
   "lang": "en",
   "style": "serif",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/newsreader/OFL.txt",
   "note": "西文衬线，专为新闻与长文阅读而生，光学尺寸自适应，英文长文首选。可变字体，TTF 按默认实例加载，约 441KB。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 451664,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/newsreader/Newsreader%5Bopsz%2Cwght%5D.ttf"
    }
   ]
  },
  {
   "id": "alegreya",
   "name": "Alegreya",
   "nameZh": "Alegreya",
   "lang": "en",
   "style": "serif",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/alegreya/OFL.txt",
   "note": "西文衬线，优雅的人文主义衬线，节奏感好，文学与散文。可变字体，TTF 按默认实例加载，约 415KB。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 425288,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/alegreya/Alegreya%5Bwght%5D.ttf"
    }
   ]
  },
  {
   "id": "gentium-book-plus",
   "name": "Gentium Book Plus",
   "nameZh": "Gentium Book Plus",
   "lang": "en",
   "style": "serif",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/gentiumbookplus/OFL.txt",
   "note": "西文衬线，覆盖拉丁/希腊/西里尔字母最广的阅读衬线，多语种书籍。TTF 单文件约 800KB，raw 直链可直接下载。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 818952,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/gentiumbookplus/GentiumBookPlus-Regular.ttf"
    }
   ]
  },
  {
   "id": "bitter",
   "name": "Bitter",
   "nameZh": "Bitter",
   "lang": "en",
   "style": "serif",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/bitter/OFL.txt",
   "note": "西文衬线，粗壮的 Slab 衬线，屏幕上辨识度极高，小字号也不糊。可变字体，TTF 按默认实例加载，约 321KB。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 328636,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/bitter/Bitter%5Bwght%5D.ttf"
    }
   ]
  },
  {
   "id": "libre-baskerville",
   "name": "Libre Baskerville",
   "nameZh": "Libre Baskerville",
   "lang": "en",
   "style": "serif",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/librebaskerville/OFL.txt",
   "note": "西文衬线，Baskerville 复刻，古典优雅，轻量，经典小说正文。可变字体，TTF 按默认实例加载，约 168KB。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 171900,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/librebaskerville/LibreBaskerville%5Bwght%5D.ttf"
    }
   ]
  },
  {
   "id": "open-sans",
   "name": "Open Sans",
   "nameZh": "Open Sans",
   "lang": "en",
   "style": "sans",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/opensans/OFL.txt",
   "note": "西文无衬线，最中性的干净黑体，英文说明文与工具书。可变字体，TTF 按默认实例加载，约 520KB。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 532636,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/opensans/OpenSans%5Bwdth%2Cwght%5D.ttf"
    }
   ]
  },
  {
   "id": "public-sans",
   "name": "Public Sans",
   "nameZh": "Public Sans",
   "lang": "en",
   "style": "sans",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/publicsans/OFL.txt",
   "note": "西文无衬线，美国政府开源黑体，极轻极干净，短文首选。可变字体，TTF 按默认实例加载，约 101KB。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 103316,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/publicsans/PublicSans%5Bwght%5D.ttf"
    }
   ]
  },
  {
   "id": "fira-sans",
   "name": "Fira Sans",
   "nameZh": "Fira Sans",
   "lang": "en",
   "style": "sans",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/google/fonts/main/ofl/firasans/OFL.txt",
   "note": "西文无衬线，Mozilla 出品，略带人文气息的黑体，代码与说明文都舒服。TTF 单文件约 446KB，raw 直链可直接下载。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 456996,
     "url": "https://raw.githubusercontent.com/google/fonts/main/ofl/firasans/FiraSans-Regular.ttf"
    }
   ]
  },
  {
   "id": "ibm-plex-sans",
   "name": "IBM Plex Sans",
   "nameZh": "IBM Plex Sans",
   "lang": "en",
   "style": "sans",
   "license": "OFL-1.1",
   "licenseUrl": "https://raw.githubusercontent.com/IBM/plex/master/LICENSE.txt",
   "note": "西文无衬线，与 Plex Serif 成套，风格统一，英文正文与标题都稳。TTF 单文件约 203KB，raw 直链可直接下载。",
   "webDownloadable": true,
   "files": [
    {
     "weight": 400,
     "format": "ttf",
     "bytes": 207768,
     "url": "https://raw.githubusercontent.com/IBM/plex/master/packages/plex-sans/fonts/complete/ttf/IBMPlexSans-Regular.ttf"
    }
   ]
  }
 ]
};
