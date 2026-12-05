/* 阅读 · app.js —— 本地阅读器 v1.3.0（文库8 设计语言统一改版）
 *
 * 纯本机、只支持 EPUB 与 TXT。网页版手写 JS，无打包步骤。
 * 存储：元数据 IndexedDB；书文件 App 内优先 Capacitor Filesystem
 * 沙箱 Library/NoCloud，网页版与 Filesystem 不可用时放 IndexedDB blob。
 * 导入：优先 @capawesome/capacitor-file-picker（系统文件选择器），
 * 不可用时回落 <input type=file>（WKWebView 里同样能调起系统选择器）。
 * 字体：默认 iOS 系统字体；17 个 OFL 开源字体按需下载（见 fonts-catalog.js）。
 * 规范：ui-spec.md；字体下载是任务对 §2.5“只用系统字体”的扩展——
 * 默认仍是系统字体，下载字体只在字体页由用户主动点下载。
 * 不做：PDF、听书、云同步、Supabase（运行时绝不调用）。
 */
(function () {
  'use strict';

  /* ================= 工具 ================= */
  var $ = function (id) { return document.getElementById(id); };
  function uid() { return 'b' + Date.now().toString(36) + Math.random().toString(36).slice(2, 8); }
  function esc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
  function fmtSize(n) {
    if (n == null) return '—';
    if (n < 1024) return n + ' B';
    if (n < 1048576) return (n / 1024).toFixed(1) + ' KB';
    return (n / 1048576).toFixed(1) + ' MB';
  }
  function fmtDate(t) {
    var d = new Date(t);
    return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0') +
      ' ' + String(d.getHours()).padStart(2, '0') + ':' + String(d.getMinutes()).padStart(2, '0');
  }
  function fmtLastRead(t) {
    if (!t) return '未开始';
    var d = new Date(t), now = new Date();
    var sameDay = d.toDateString() === now.toDateString();
    var y = new Date(now); y.setDate(now.getDate() - 1);
    var hh = String(d.getHours()).padStart(2, '0') + ':' + String(d.getMinutes()).padStart(2, '0');
    if (sameDay) return '今天 ' + hh;
    if (d.toDateString() === y.toDateString()) return '昨天 ' + hh;
    return (d.getMonth() + 1) + '-' + d.getDate() + ' ' + hh;
  }
  function debounce(fn, ms) { var t; return function () { var a = arguments, c = this; clearTimeout(t); t = setTimeout(function () { fn.apply(c, a); }, ms); }; }
  function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)); }

  var COVER_COLORS = ['#E8DCC8', '#DCE5DC', '#DCE6F0', '#F0DCE0', '#E2DCF0', '#F0EAD2'];
  function coverColor(title) {
    var h = 0; for (var i = 0; i < title.length; i++) h = (h * 31 + title.charCodeAt(i)) >>> 0;
    return COVER_COLORS[h % COVER_COLORS.length];
  }
  function shortTitle(title) { return title.length > 8 ? title.slice(0, 8) : title; }

  var toastTimer = null;
  function toast(msg, ms) {
    var t = $('toast'); t.textContent = msg; t.classList.remove('hidden');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(function () { t.classList.add('hidden'); }, ms || 2500);
  }

  /* ================= IndexedDB ================= */
  var DB_NAME = 'reader-db', DB_VER = 1, db = null;
  function openDB() {
    return new Promise(function (resolve, reject) {
      var req = indexedDB.open(DB_NAME, DB_VER);
      req.onupgradeneeded = function () {
        var d = req.result;
        if (!d.objectStoreNames.contains('books')) d.createObjectStore('books', { keyPath: 'id' });
        if (!d.objectStoreNames.contains('blobs')) d.createObjectStore('blobs', { keyPath: 'id' });
        if (!d.objectStoreNames.contains('fonts')) d.createObjectStore('fonts', { keyPath: 'key' });
        if (!d.objectStoreNames.contains('kv')) d.createObjectStore('kv', { keyPath: 'key' });
      };
      req.onsuccess = function () { db = req.result; resolve(db); };
      req.onerror = function () { reject(req.error); };
    });
  }
  function tx(store, mode, fn) {
    return new Promise(function (resolve, reject) {
      var t = db.transaction(store, mode), s = t.objectStore(store), r = fn(s);
      t.oncomplete = function () { resolve(r && r.result !== undefined ? r.result : undefined); };
      t.onerror = function () { reject(t.error); };
    });
  }
  function idbPut(store, val) { return tx(store, 'readwrite', function (s) { return s.put(val); }); }
  function idbGet(store, key) {
    return new Promise(function (resolve, reject) {
      var t = db.transaction(store, 'readonly'), req = t.objectStore(store).get(key);
      req.onsuccess = function () { resolve(req.result || null); };
      req.onerror = function () { reject(req.error); };
    });
  }
  function idbAll(store) {
    return new Promise(function (resolve, reject) {
      var t = db.transaction(store, 'readonly'), req = t.objectStore(store).getAll();
      req.onsuccess = function () { resolve(req.result || []); };
      req.onerror = function () { reject(req.error); };
    });
  }
  function idbDel(store, key) { return tx(store, 'readwrite', function (s) { return s.delete(key); }); }
  function kvGet(key, fallback) {
    return idbGet('kv', key).then(function (r) { return r ? r.value : fallback; });
  }
  function kvSet(key, value) { return idbPut('kv', { key: key, value: value }); }

  /* ================= 文件存储后端 ================= */
  // App 内优先 Capacitor Filesystem（Library/NoCloud，不进 iCloud 备份）；
  // 网页版或插件不可用时用 IndexedDB blob。失败时单文件回落 IDB。
  var FS = { backend: 'idb', ready: false };
  function cap() { return window.ReaderCap || null; }
  function isNative() { var c = cap(); return !!(c && c.isNative); }
  function b64encode(buf) {
    var bytes = new Uint8Array(buf), out = '', CH = 0x8000;
    for (var i = 0; i < bytes.length; i += CH) out += String.fromCharCode.apply(null, bytes.subarray(i, i + CH));
    return btoa(out);
  }
  function b64decode(b64) {
    var bin = atob(b64), len = bin.length, bytes = new Uint8Array(len);
    for (var i = 0; i < len; i++) bytes[i] = bin.charCodeAt(i);
    return bytes.buffer;
  }
  function fsPath(kind, id) { return 'NoCloud/reader/' + kind + '/' + id; }
  async function fsInit() {
    var c = cap();
    if (!c || !c.isNative || !c.Filesystem) { FS.backend = 'idb'; FS.ready = true; return; }
    try {
      var Dir = c.Directory;
      await c.Filesystem.mkdir({ path: 'NoCloud/reader/books', directory: Dir.Library, recursive: true });
      await c.Filesystem.mkdir({ path: 'NoCloud/reader/fonts', directory: Dir.Library, recursive: true });
      FS.backend = 'fs'; FS.ready = true;
    } catch (e) { console.warn('[阅读] Filesystem 不可用，回落 IndexedDB：', e); FS.backend = 'idb'; FS.ready = true; }
  }
  async function blobPut(kind, id, arrayBuffer) {
    if (FS.backend === 'fs') {
      try {
        await cap().Filesystem.writeFile({ path: fsPath(kind, id), data: b64encode(arrayBuffer), directory: cap().Directory.Library, recursive: true });
        return;
      } catch (e) { console.warn('[阅读] 沙箱写入失败，回落 IndexedDB：', e); }
    }
    await idbPut('blobs', { id: kind + ':' + id, blob: new Blob([arrayBuffer]) });
  }
  async function blobGet(kind, id) {
    if (FS.backend === 'fs') {
      try {
        var r = await cap().Filesystem.readFile({ path: fsPath(kind, id), directory: cap().Directory.Library });
        if (r && r.data) return b64decode(r.data);
      } catch (e) { /* 文件不在沙箱，试 IDB */ }
    }
    var rec = await idbGet('blobs', kind + ':' + id);
    if (!rec) return null;
    return await rec.blob.arrayBuffer();
  }
  async function blobDel(kind, id) {
    if (FS.backend === 'fs') {
      try { await cap().Filesystem.deleteFile({ path: fsPath(kind, id), directory: cap().Directory.Library }); } catch (e) { /* 已无文件 */ }
    }
    await idbDel('blobs', kind + ':' + id);
  }

  /* ================= 设置 ================= */
  // v1.3 默认值（文库8 ReaderPreferences）：字号 19、行距 1.72、左右边距 26、上下边距 8、段间距 12、字距 0.1、字重 400、翻页动效滑动
  var DEFAULT_READ = { fontSize: 19, lineHeight: 1.72, margin: 26, marginV: 8, paraSpace: 12, letterSpacing: 0.1, fontWeight: 400, pageEffect: 'slide', align: 'justify', pageMode: 'paginated', fontFamily: 'system', titleFont: 'system' };
  var DEFAULT_SETTINGS = {
    sort: 'recent', flowEnabled: true, flowMode: 'shelfList', gridDensity: 'm',
    tapLayout: 'standard', nightBrightness: 0.82,
    haptics: true, reduceMotion: false, followSystem: true, night: false, theme: 'light',
    defaultRead: DEFAULT_READ, flowCheckDone: false, flowCheckFailed: false
  };
  var settings = JSON.parse(JSON.stringify(DEFAULT_SETTINGS));
  async function loadSettings() {
    var s = await kvGet('settings', null);
    if (s) settings = Object.assign(JSON.parse(JSON.stringify(DEFAULT_SETTINGS)), s,
      { defaultRead: Object.assign({}, DEFAULT_READ, (s.defaultRead || {})) });
    // 迁移：v1 的 flow → shelfList；eye/paper → sage/parchment
    if (settings.flowMode === 'flow') settings.flowMode = 'shelfList';
    if (settings.theme === 'eye') settings.theme = 'sage';
    if (settings.theme === 'paper') settings.theme = 'parchment';
    if (settings.gridDensity == null) settings.gridDensity = 'm';
    if (settings.tapLayout == null) settings.tapLayout = 'standard';
    if (settings.nightBrightness == null) settings.nightBrightness = 0.82;
    // 迁移：v1.2 的 defaultRead 补新键（上下边距/字距/字重/翻页动效），老用户设置无缝继承
    if (settings.defaultRead.marginV == null) settings.defaultRead.marginV = 8;
    if (settings.defaultRead.letterSpacing == null) settings.defaultRead.letterSpacing = 0.1;
    if (settings.defaultRead.fontWeight == null) settings.defaultRead.fontWeight = 400;
    if (settings.defaultRead.pageEffect == null) settings.defaultRead.pageEffect = 'slide';
  }
  function saveSettings() { return kvSet('settings', settings); }
  function readSettingsFor(book) {
    return Object.assign({}, settings.defaultRead, (book && book.read) || {});
  }
  function resolveTheme() {
    if (settings.night) return 'dark';
    if (settings.theme === 'light' || settings.theme === 'dark') {
      if (settings.followSystem) return window.matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light';
      return settings.theme;
    }
    return settings.theme; // milk / parchment / sage 由用户手动选
  }
  function applyTheme() {
    var t = resolveTheme();
    document.documentElement.setAttribute('data-theme', t);
    var meta = document.querySelector('meta[name="theme-color"]');
    if (meta) meta.setAttribute('content', { dark: '#191919', milk: '#F6F5EF', parchment: '#EDE2CA', sage: '#E4EBDD', light: '#F4F3EF' }[t] || '#F4F3EF');
  }
  function mixHex(a, b, t) {
    function ch(s, i) { return parseInt(s.slice(i, i + 2), 16); }
    var r = Math.round(ch(a, 1) + (ch(b, 1) - ch(a, 1)) * t);
    var g = Math.round(ch(a, 3) + (ch(b, 3) - ch(a, 3)) * t);
    var bl = Math.round(ch(a, 5) + (ch(b, 5) - ch(a, 5)) * t);
    return '#' + [r, g, bl].map(function (v) { return v.toString(16).padStart(2, '0'); }).join('');
  }

  /* ================= 字体下载 ================= */
  var fontState = {}; // key -> 'downloading' | 'ready'
  function fontKey(fontId, weight) { return fontId + '-' + weight; }
  function fontDownloadUrl(font, file) {
    // jsDelivr gh 镜像已核实对 GitHub Releases 附件返回 404，故不走镜像；
    // raw / gstatic 直链带 ACAO，可直接 fetch；Releases 直链在网页里会被跨域拦。
    return file.url;
  }
  async function downloadFont(font, file) {
    var key = fontKey(font.id, file.weight);
    if (fontState[key] === 'ready' || fontState[key] === 'downloading') return fontState[key] === 'ready';
    fontState[key] = 'downloading';
    renderFonts();
    try {
      var res = await fetch(fontDownloadUrl(font, file));
      if (!res.ok) throw new Error('HTTP ' + res.status);
      var buf = await res.arrayBuffer();
      if (buf.byteLength < 1000) throw new Error('文件太小，可能不是字体');
      await blobPut('fonts', key, buf);
      await registerFont(font, file, buf);
      fontState[key] = 'ready';
      toast('已下载' + font.nameZh + '（' + (file.weight === 400 ? '常规' : file.weight) + '）');
      renderFonts();
      return true;
    } catch (e) {
      fontState[key] = undefined;
      console.warn('[阅读] 字体下载失败：', font.id, e);
      toast(font.nameZh + '下载失败：' + (font.webDownloadable ? '网络不通，稍后再试' : '这个字体只能在电脑上下载，App 里打不开它的下载链接'));
      renderFonts();
      return false;
    }
  }
  async function registerFont(font, file, buf) {
    try {
      var face = new FontFace(font.id, buf || await blobGet('fonts', fontKey(font.id, file.weight)), { weight: String(file.weight) });
      await face.load();
      document.fonts.add(face);
      return true;
    } catch (e) { console.warn('[阅读] 字体注册失败：', font.id, e); return false; }
  }
  async function loadDownloadedFonts() {
    if (!window.FONTS_CATALOG) return;
    for (var i = 0; i < window.FONTS_CATALOG.fonts.length; i++) {
      var f = window.FONTS_CATALOG.fonts[i];
      for (var j = 0; j < f.files.length; j++) {
        var file = f.files[j], key = fontKey(f.id, file.weight);
        var buf = await blobGet('fonts', key);
        if (buf) { await registerFont(f, file, buf); fontState[key] = 'ready'; }
      }
    }
  }
  function fontFamilyCSS(familyId) {
    if (!familyId || familyId === 'system') return '-apple-system, BlinkMacSystemFont, "PingFang SC", "Hiragino Sans GB", "Microsoft YaHei", sans-serif';
    return '"' + familyId + '", -apple-system, BlinkMacSystemFont, "PingFang SC", "Hiragino Sans GB", sans-serif';
  }
  async function deleteFont(font, file) {
    var key = fontKey(font.id, file.weight);
    await blobDel('fonts', key);
    fontState[key] = undefined;
    toast('已删除' + font.nameZh);
    renderFonts();
  }

  /* ================= EPUB / TXT 解析 ================= */
  var MAX_FILE = 200 * 1024 * 1024; // 200MB
  function withTimeout(promise, ms, label) {
    return Promise.race([promise, new Promise(function (_, rej) {
      setTimeout(function () { rej(new Error('timeout:' + label)); }, ms);
    })]);
  }
  function parseXml(text) { return new DOMParser().parseFromString(text, 'text/xml'); }
  function xmlText(doc, tag) {
    var els = doc.getElementsByTagName(tag);
    return els.length ? els[0].textContent.trim() : '';
  }
  function resolveHref(base, href) {
    if (!href) return '';
    if (/^[a-z]+:/i.test(href)) return href;
    var parts = (base + '/' + href).split('/');
    var out = [];
    for (var i = 0; i < parts.length; i++) {
      if (parts[i] === '..') out.pop();
      else if (parts[i] !== '.' && parts[i] !== '') out.push(parts[i]);
    }
    return out.join('/');
  }

  // 封面缩到 144px 宽的 dataURL，书架只存小图
  function coverToThumb(blob) {
    return new Promise(function (resolve) {
      var url = URL.createObjectURL(blob);
      var img = new Image();
      img.onload = function () {
        try {
          var w = Math.min(144, img.naturalWidth), h = Math.round(img.naturalHeight * w / img.naturalWidth);
          var cv = document.createElement('canvas'); cv.width = w; cv.height = h;
          cv.getContext('2d').drawImage(img, 0, 0, w, h);
          URL.revokeObjectURL(url);
          resolve(cv.toDataURL('image/jpeg', 0.8));
        } catch (e) { URL.revokeObjectURL(url); resolve(null); }
      };
      img.onerror = function () { URL.revokeObjectURL(url); resolve(null); };
      img.src = url;
    });
  }

  async function parseEpub(arrayBuffer, fileName) {
    var zip = await new JSZip().loadAsync(arrayBuffer);
    var container = zip.file('META-INF/container.xml');
    if (!container) throw new Error('not-epub');
    var cxml = parseXml(await container.async('text'));
    var rootfile = cxml.getElementsByTagName('rootfile')[0];
    if (!rootfile) throw new Error('not-epub');
    var opfPath = rootfile.getAttribute('full-path');
    var opfDir = opfPath.indexOf('/') >= 0 ? opfPath.slice(0, opfPath.lastIndexOf('/')) : '';
    var opfFile = zip.file(opfPath);
    if (!opfFile) throw new Error('not-epub');
    var opf = parseXml(await opfFile.async('text'));
    var title = xmlText(opf, 'dc:title') || fileName.replace(/\.epub$/i, '');
    var author = xmlText(opf, 'dc:creator') || '未知作者';
    // manifest
    var manifest = {}, items = opf.getElementsByTagName('item');
    for (var i = 0; i < items.length; i++) {
      manifest[items[i].getAttribute('id')] = {
        href: resolveHref(opfDir, items[i].getAttribute('href')),
        type: items[i].getAttribute('media-type') || '',
        props: items[i].getAttribute('properties') || ''
      };
    }
    // spine
    var spine = [], refs = opf.getElementsByTagName('itemref');
    for (var j = 0; j < refs.length; j++) {
      var m = manifest[refs[j].getAttribute('idref')];
      if (m) spine.push(m.href);
    }
    // 封面
    var cover = null, coverMeta = null;
    var metas = opf.getElementsByTagName('meta');
    for (var k = 0; k < metas.length; k++) {
      if (metas[k].getAttribute('name') === 'cover') { coverMeta = metas[k].getAttribute('content'); break; }
    }
    if (coverMeta && manifest[coverMeta]) {
      var cf = zip.file(manifest[coverMeta].href);
      if (cf) cover = await coverToThumb(new Blob([await cf.async('arraybuffer')]));
    }
    // 目录：EPUB3 nav → NCX → spine 顺序
    var chapters = [];
    var navItem = null, ncxItem = null;
    Object.keys(manifest).forEach(function (id) {
      if (manifest[id].props.indexOf('nav') >= 0) navItem = manifest[id];
      if (manifest[id].type === 'application/x-dtbncx+xml') ncxItem = manifest[id];
    });
    if (navItem) {
      var navFile = zip.file(navItem.href);
      if (navFile) {
        var navDoc = new DOMParser().parseFromString(await navFile.async('text'), 'text/html');
        var navEl = navDoc.querySelector('nav[epub\\:type="toc"], nav');
        if (navEl) {
          var links = navEl.querySelectorAll('a');
          links.forEach(function (a) {
            var href = a.getAttribute('href') || '';
            var depth = 0, p = a.parentElement;
            while (p && p !== navEl) { if (p.tagName === 'LI' || p.tagName === 'OL' || p.tagName === 'UL') depth++; p = p.parentElement; }
            chapters.push({ title: a.textContent.trim(), href: resolveHref(navItem.href.slice(0, navItem.href.lastIndexOf('/')), href).split('#')[0], depth: Math.max(0, Math.floor(depth / 2) - 1) });
          });
        }
      }
    }
    if (!chapters.length && ncxItem) {
      var ncxFile = zip.file(ncxItem.href);
      if (ncxFile) {
        var ncx = parseXml(await ncxFile.async('text'));
        var points = ncx.getElementsByTagName('navPoint');
        for (var n = 0; n < points.length; n++) {
          var label = points[n].getElementsByTagName('text')[0];
          var content = points[n].getElementsByTagName('content')[0];
          if (label && content) {
            chapters.push({ title: label.textContent.trim(), href: resolveHref(ncxItem.href.slice(0, ncxItem.href.lastIndexOf('/')), content.getAttribute('src')).split('#')[0], depth: 0 });
          }
        }
      }
    }
    // 目录退化回落：NCX/nav 只有 ≤1 章时（如古登堡西遊記 NCX 只有版权页）
    // 视为无有效目录，按 spine 文件顺序切章（ui-spec §3.2）
    if (chapters.length <= 1 && spine.length > 1) {
      chapters = spine.map(function (href, idx) {
        return { title: '第 ' + (idx + 1) + ' 节', href: href, depth: 0 };
      });
    }
    if (!chapters.length) {
      chapters = spine.map(function (href, idx) {
        return { title: '第 ' + (idx + 1) + ' 节', href: href, depth: 0 };
      });
    }
    return { title: title, author: author, format: 'epub', chapters: chapters, cover: cover, spine: spine };
  }

  var TXT_CHAPTER_RES = [
    /^\s*第[0-9一二三四五六七八九十百千零〇两]+[章节节回卷篇集部].{0,24}\s*$/,
    /^\s*Chapter\s+[0-9IVXLC]+\b.{0,24}\s*$/i,
    /^\s*(楔子|序章|序言|前言|引子|终章|尾声|后记|番外|结局)\s*$/
  ];
  function isChapterLine(line) {
    var t = line.trim();
    if (!t || t.length > 30) return false;
    return TXT_CHAPTER_RES.some(function (re) { return re.test(t); });
  }
  function decodeTxt(arrayBuffer) {
    try {
      return { text: new TextDecoder('utf-8', { fatal: true }).decode(arrayBuffer), encoding: 'UTF-8' };
    } catch (e) {
      try {
        return { text: new TextDecoder('gbk').decode(arrayBuffer), encoding: 'GBK' };
      } catch (e2) { throw new Error('bad-encoding'); }
    }
  }
  function parseTxt(arrayBuffer, fileName) {
    var dec = decodeTxt(arrayBuffer);
    var text = dec.text.replace(/\r\n/g, '\n').replace(/\r/g, '\n');
    // 首行作书名备选：实现时以文件名为准（见 ui-spec §3.2）
    var title = fileName.replace(/\.txt$/i, '');
    var lines = text.split('\n');
    var chapters = [], offset = 0, lineOffsets = [];
    for (var i = 0; i < lines.length; i++) { lineOffsets.push(offset); offset += lines[i].length + 1; }
    for (var j = 0; j < lines.length; j++) {
      if (isChapterLine(lines[j])) chapters.push({ title: lines[j].trim(), start: lineOffsets[j], line: j, depth: 0 });
    }
    if (chapters.length < 2) chapters = [{ title: '全文', start: 0, line: 0, depth: 0 }];
    return { title: title, author: '未知作者', format: 'txt', chapters: chapters, cover: null, textLength: text.length };
  }

  /* ================= 导入 ================= */
  var books = []; // 元数据（不含 blob）
  async function loadBooks() {
    books = await idbAll('books');
    sortBooks();
  }
  function sortBooks() {
    if (settings.sort === 'title') books.sort(function (a, b) { return a.title.localeCompare(b.title, 'zh-CN'); });
    else if (settings.sort === 'added') books.sort(function (a, b) { return b.addedAt - a.addedAt; });
    else books.sort(function (a, b) { return (b.lastReadAt || 0) - (a.lastReadAt || 0) || b.addedAt - a.addedAt; });
  }
  function saveBookMeta(book) { return idbPut('books', stripBookForStore(book)); }
  function stripBookForStore(b) {
    var c = Object.assign({}, b);
    return c; // blob 不在元数据里
  }

  function showImportBar(show, text, frac) {
    var bar = $('import-bar');
    if (!show) { bar.classList.add('hidden'); return; }
    bar.classList.remove('hidden');
    if (text) $('import-text').textContent = text;
    if (frac != null) $('import-fill').style.width = Math.round(frac * 100) + '%';
  }

  async function importFiles(fileList) {
    var files = Array.prototype.slice.call(fileList || []);
    if (!files.length) return;
    var ok = 0, fails = [];
    showImportBar(true, '', 0);
    for (var i = 0; i < files.length; i++) {
      var f = files[i];
      var name = f.name || '未命名';
      showImportBar(true, '正在导入第 ' + (i + 1) + '/' + files.length + ' 本《' + name.replace(/\.(epub|txt)$/i, '') + '》…', i / files.length);
      try {
        var r = await importOne(f);
        if (r === 'dup') { /* 已在书架，轻提示在 importOne 里处理 */ }
        else ok++;
      } catch (e) {
        fails.push({ name: name.replace(/\.(epub|txt)$/i, ''), reason: e.message || 'bad' });
      }
      await new Promise(function (res) { setTimeout(res, 30); }); // 让进度条有机会刷新
    }
    showImportBar(false);
    sortBooks(); renderShelf();
    if (ok) toast('已导入 ' + ok + ' 本书');
    if (fails.length === 1) {
      toast('《' + fails[0].name + '》打不开，文件可能损坏，已跳过', 3500);
    } else if (fails.length > 1) {
      var lines = fails.map(function (x) {
        var why = x.reason === 'too-big' ? '文件太大（超过 200MB）' : x.reason === 'bad-type' ? '格式不对，只要 EPUB 和 TXT' : x.reason === 'timeout' ? '解析超时，已跳过' : '文件损坏，打不开';
        return '《' + x.name + '》：' + why;
      });
      showModal('有 ' + fails.length + ' 本书没导进来',
        '<div class="left">' + lines.map(function (l) { return '<div class="fail-line">' + esc(l) + '</div>'; }).join('') + '</div>',
        [{ label: '知道了', primary: true }]);
    }
  }

  async function importOne(f) {
    var name = f.name || '未命名';
    var ext = /\.epub$/i.test(name) ? 'epub' : /\.txt$/i.test(name) ? 'txt' : '';
    if (!ext) throw new Error('bad-type');
    if (f.size > MAX_FILE) throw new Error('too-big');
    var dup = books.find(function (b) { return b.fileName === name && b.size === f.size; });
    if (dup) { toast('《' + dup.title + '》已在书架中'); return 'dup'; }
    var buf = await f.arrayBuffer();
    var parsed;
    // 解析超时按文件大小缩放：30 秒起，每 MB 加 1 秒，上限 120 秒
    // （15 秒固定超时对 24.9MB 插图版 EPUB 在慢设备上偏紧）
    var parseMs = Math.min(120000, 30000 + Math.ceil(f.size / (1024 * 1024)) * 1000);
    try {
      parsed = await withTimeout(
        ext === 'epub' ? parseEpub(buf, name) : Promise.resolve(parseTxt(buf, name)),
        parseMs, 'parse');
    } catch (e) {
      if (e && String(e.message).indexOf('timeout:') === 0) throw new Error('timeout');
      throw new Error('bad');
    }
    var id = uid();
    await blobPut('books', id, buf);
    var book = {
      id: id, title: parsed.title, author: parsed.author, format: ext,
      fileName: name, size: f.size, addedAt: Date.now(), lastReadAt: 0,
      progress: 0, finished: false, chapters: parsed.chapters, cover: parsed.cover || null,
      position: null, bookmarks: [], read: null
    };
    books.unshift(book);
    await saveBookMeta(book);
    return book;
  }

  async function pickFilesNative() {
    var c = cap();
    if (!c || !c.isNative || !c.FilePicker) return null;
    try {
      var res = await c.FilePicker.pickFiles({ types: ['application/epub+zip', 'text/plain'], multiple: true, readData: true });
      var files = (res.files || []).map(function (pf) {
        var bin = b64decode(pf.data || '');
        return new File([bin], pf.name, { type: pf.mimeType || '' });
      });
      return files;
    } catch (e) {
      if (e && (e.message === 'User cancelled' || /cancel/i.test(e.message || ''))) return [];
      throw e;
    }
  }

  function triggerImport() {
    pickFilesNative().then(function (files) {
      if (files === null) { $('file-input').click(); return; } // 无插件：回落 <input>
      if (files.length) importFiles(files);
    }).catch(function (e) {
      console.warn('[阅读] 系统选择器失败，回落 <input>：', e);
      $('file-input').click();
    });
  }

  /* ================= “用阅读打开”（iOS 文档类型 + appUrlOpen） =================
   * 别的 App（文件、Safari、微信等）里对 EPUB/TXT 点“用阅读打开”时：
   * 系统把文件拷进沙箱 Documents/Inbox，并经 @capacitor/app 的 appUrlOpen
   * 把 file:// URL 送进来（冷启动也不丢：原生侧 retainUntilConsumed，
   * cap-plugins.js 先存到 window.__readerOpenUrl；app.js 初始化后取走）。
   * 这里读出 Inbox 里的文件，走正常导入流程（importOne：查重、解析、入库），
   * 导入成功后直接打开这本书；Inbox 里的副本随后删掉（已入库，不再需要）。
   * 只处理 file:// URL、只认 .epub/.txt；网页环境下不会触发。
   */
  var handledOpenUrls = {}; // 已处理过的 URL（appUrlOpen 与 getLaunchUrl 可能送同一条）
  async function handleOpenUrl(url) {
    if (!url || typeof url !== 'string') return;
    if (handledOpenUrls[url]) return;
    handledOpenUrls[url] = true;
    if (url.indexOf('file://') !== 0) return; // 只处理本地文件
    var path;
    try { path = decodeURIComponent(url.replace(/^file:\/\//, '')); } catch (e) { path = url.replace(/^file:\/\//, ''); }
    var base = path.split('/').pop() || '';
    if (!/\.epub$/i.test(base) && !/\.txt$/i.test(base)) { toast('只要 EPUB 和 TXT，其他格式打不开'); return; }
    var c = cap();
    if (!c || !c.isNative || !c.Filesystem) { toast('这台设备上打不开这个文件'); return; }
    toast('正在打开《' + base.replace(/\.(epub|txt)$/i, '') + '》…');
    try {
      var rel = null, dir = null;
      var inboxAt = path.indexOf('/Documents/Inbox/');
      if (inboxAt >= 0) { rel = path.slice(inboxAt + '/Documents/'.length); dir = c.Directory.Documents; }
      var r = rel
        ? await c.Filesystem.readFile({ path: rel, directory: dir })
        : await c.Filesystem.readFile({ path: path });
      if (!r || !r.data) throw new Error('empty');
      var buf = b64decode(r.data);
      var file = new File([buf], base, { type: /\.epub$/i.test(base) ? 'application/epub+zip' : 'text/plain' });
      var book = await importOne(file);
      if (book === 'dup') {
        book = books.find(function (b) { return b.fileName === base && b.size === file.size; });
      }
      sortBooks(); renderShelf(); // 书架保持最新，返回书架时能看到这本
      // Inbox 副本已入库，删掉（只删 Inbox 里的，外面的不动）
      if (rel) { try { await c.Filesystem.deleteFile({ path: rel, directory: dir }); } catch (e) { /* 删不掉就算了 */ } }
      if (book && book !== 'dup') openBook(book);
    } catch (e) {
      console.warn('[阅读] “用阅读打开”失败：', e);
      toast('《' + base.replace(/\.(epub|txt)$/i, '') + '》打不开，文件可能损坏，已跳过', 3500);
    }
  }

  async function deleteBook(book) {
    await blobDel('books', book.id);
    await idbDel('books', book.id);
    books = books.filter(function (b) { return b.id !== book.id; });
    renderShelf();
    toast('已删除');
  }
  async function renameBook(book, newName) {
    book.title = newName;
    await saveBookMeta(book);
    renderShelf();
  }

  /* ================= 弹框 / 操作表 ================= */
  function showModal(title, bodyHtml, buttons, onInput) {
    var wrap = $('modal-wrap'), modal = $('modal');
    modal.innerHTML = '<div class="mt">' + esc(title) + '</div><div class="mb">' + bodyHtml + '</div>';
    var inputEl = null;
    if (onInput) {
      inputEl = document.createElement('input');
      inputEl.className = 'minput'; inputEl.value = onInput.value || '';
      inputEl.setAttribute('maxlength', '60');
      modal.appendChild(inputEl);
      var err = document.createElement('div'); err.className = 'merr'; err.id = 'modal-err';
      modal.appendChild(err);
    }
    var btnRow = document.createElement('div'); btnRow.className = 'mbtns';
    var close = function (val) { wrap.classList.add('hidden'); modal.innerHTML = ''; if (onInput && onInput.onClose) onInput.onClose(val); };
    (buttons || [{ label: '知道了', primary: true }]).forEach(function (b) {
      var btn = document.createElement('button');
      btn.textContent = b.label;
      if (b.primary) btn.className = 'primary';
      if (b.danger) btn.className = 'danger';
      if (b.disabled) btn.disabled = true;
      btn.addEventListener('click', function () {
        if (b.validate && inputEl) {
          var errMsg = b.validate(inputEl.value);
          var errEl = $('modal-err');
          if (errMsg) { if (errEl) errEl.textContent = errMsg; return; }
        }
        close(inputEl ? inputEl.value : true);
        if (b.onClick) b.onClick(inputEl ? inputEl.value : true);
      });
      btnRow.appendChild(btn);
    });
    modal.appendChild(btnRow);
    wrap.classList.remove('hidden');
    if (inputEl) {
      inputEl.focus();
      inputEl.setSelectionRange(inputEl.value.length, inputEl.value.length);
      inputEl.addEventListener('input', function () {
        var errEl = $('modal-err');
        var msg = (onInput && onInput.validateLive) ? onInput.validateLive(inputEl.value) : '';
        if (errEl) errEl.textContent = msg || '';
        var saveBtn = btnRow.querySelector('.primary');
        if (saveBtn && onInput && onInput.validateLive) saveBtn.disabled = !!msg;
      });
      // 打开时也跑一次校验：初始值若不合法，红字与置灰立即一致
      if (onInput && onInput.validateLive) {
        var initMsg = onInput.validateLive(inputEl.value);
        var initErr = $('modal-err');
        if (initErr) initErr.textContent = initMsg || '';
        var initSave = btnRow.querySelector('.primary');
        if (initSave) initSave.disabled = !!initMsg;
      }
    }
    wrap.onclick = function (e) { if (e.target === wrap) close(null); };
  }
  function showActionSheet(items) {
    var wrap = $('actionsheet-wrap'), sheet = $('actionsheet');
    sheet.innerHTML = '';
    items.forEach(function (it) {
      var b = document.createElement('button');
      b.textContent = it.label;
      if (it.danger) b.className = 'danger';
      b.addEventListener('click', function () { wrap.classList.add('hidden'); sheet.innerHTML = ''; if (it.onClick) it.onClick(); });
      sheet.appendChild(b);
    });
    var cancel = document.createElement('button');
    cancel.textContent = '取消';
    cancel.addEventListener('click', function () { wrap.classList.add('hidden'); sheet.innerHTML = ''; });
    sheet.appendChild(cancel);
    wrap.classList.remove('hidden');
    wrap.onclick = function (e) { if (e.target === wrap) { wrap.classList.add('hidden'); sheet.innerHTML = ''; } };
  }
  function bookActions(book) {
    showActionSheet([
      { label: '重命名', onClick: function () { promptRename(book); } },
      { label: '查看详情', onClick: function () { showBookDetail(book); } },
      { label: '删除', danger: true, onClick: function () { confirmDelete(book); } }
    ]);
  }
  function promptRename(book) {
    showModal('重命名', '', [
      { label: '取消' },
      {
        label: '保存', primary: true,
        validate: function (v) {
          if (!v.trim()) return '书名不能为空';
          if (books.some(function (b) { return b.id !== book.id && b.title === v.trim(); })) return '已有同名书籍';
          return '';
        },
        onClick: function (v) { renameBook(book, v.trim()); }
      }
    ], {
      value: book.title,
      validateLive: function (v) {
        if (!v.trim()) return '书名不能为空';
        if (books.some(function (b) { return b.id !== book.id && b.title === v.trim(); })) return '已有同名书籍';
        return '';
      }
    });
  }
  /* ---------- 弹层显隐（NovelMotion enter 420ms / exit 320ms） ---------- */
  function showOverlay(id) {
    var el = $(id);
    if (!el) return;
    clearTimeout(el._ht);
    el.classList.remove('closing');
    el.classList.remove('hidden');
  }
  function hideOverlay(id) {
    var el = $(id);
    if (!el || el.classList.contains('hidden') || el.classList.contains('closing')) return;
    if (settings.reduceMotion) { el.classList.add('hidden'); return; }
    el.classList.add('closing');
    el._ht = setTimeout(function () { el.classList.add('hidden'); el.classList.remove('closing'); }, 320);
  }
  function showBookDetail(book) {
    var idx = books.findIndex(function (b) { return b.id === book.id; });
    var sheet = $('detail-sheet');
    sheet.innerHTML =
      '<div class="dt-cover">' + coverHTML(book) + '</div>' +
      '<div class="dt-code">NO.' + String(idx + 1).padStart(3, '0') + ' / ' + flowFileCode(idx) + '</div>' +
      '<div class="dt-title">' + esc(book.title) + '</div>' +
      '<div class="dt-author">' + esc(book.author || '未知作者') + '</div>' +
      '<div class="dt-meta">' + book.format.toUpperCase() + ' · ' + fmtSize(book.size) + ' · ' + book.chapters.length + ' 章<br>导入于 ' + fmtDate(book.addedAt) + '</div>' +
      '<div class="dt-prog"><div class="bar"><i style="width:' + Math.round(book.progress * 100) + '%"></i></div><span class="pct">' + Math.round(book.progress * 100) + '%</span></div>' +
      '<div class="dt-last">' + esc(lastReadText(book)) + '</div>' +
      '<div class="dt-actions"><button class="pill-btn" id="dt-open">' + (book.progress > 0 && !book.finished ? '继续阅读' : '开始阅读') + '</button></div>' +
      '<div class="dt-links"><button id="dt-rename">重命名</button><button id="dt-del" class="danger">删除</button></div>';
    showOverlay('detail-scrim');
    showOverlay('detail-sheet');
    sheet.querySelector('#dt-open').addEventListener('click', function () { closeDetailSheet(); openBook(book); });
    sheet.querySelector('#dt-rename').addEventListener('click', function () { closeDetailSheet(); promptRename(book); });
    sheet.querySelector('#dt-del').addEventListener('click', function () { closeDetailSheet(); confirmDelete(book); });
  }
  function closeDetailSheet() { hideOverlay('detail-sheet'); hideOverlay('detail-scrim'); }
  function confirmDelete(book) {
    showModal('删除《' + book.title + '》？', '本地文件与阅读进度会一起删除。', [
      { label: '取消' },
      { label: '删除', danger: true, onClick: function () { deleteBook(book); } }
    ]);
  }

  /* ================= 书架 ================= */
  var shelfFilter = '', listRendered = 0, gridRendered = 0, LIST_PAGE = 40;
  function filteredBooks() {
    var q = shelfFilter.trim().toLowerCase();
    if (!q) return books;
    return books.filter(function (b) {
      return b.title.toLowerCase().indexOf(q) >= 0 || (b.author || '').toLowerCase().indexOf(q) >= 0;
    });
  }
  function lastReadText(book) {
    if (book.finished) return '已读完';
    if (!book.lastReadAt) return '未开始';
    var ch = currentChapterName(book);
    return '上次读到：' + ch + ' · ' + fmtLastRead(book.lastReadAt);
  }
  function currentChapterName(book) {
    if (!book.position) return '第 1 章';
    var idx = book.position.chapterIndex || 0;
    var ch = book.chapters[idx];
    return ch ? ch.title : '第 1 章';
  }
  function coverImg(book) {
    if (!book.cover) return null;
    var img = document.createElement('img');
    img.alt = '';
    img.src = book.cover;
    return img;
  }
  function coverHTML(book, cls) {
    if (book.cover) return '<img alt="" src="' + book.cover + '">';
    return '<div class="ct" style="background:' + coverColor(book.title) + '">' + esc(shortTitle(book.title)) + '</div>';
  }
  function renderShelf() {
    var list = filteredBooks();
    var empty = $('shelf-empty');
    $('search-wrap').classList.toggle('hidden', books.length <= 10);
    // 4 档视图（文库8 BookCollectionMode）：flowEnabled 为 false 时强制 list
    var mode = settings.flowMode;
    if (!settings.flowEnabled) mode = 'list';
    var hasFlow = (mode === 'shelfList' || mode === 'shelfGrid') && list.length > 0;
    var hasGrid = (mode === 'shelfGrid' || mode === 'grid') && list.length > 0;
    var hasList = (mode === 'list' || mode === 'shelfList') && list.length > 0;
    // 顶栏 56px 只放操作按钮；书架标题统一用大标题块 ArchiveMasthead（23pt/800 + 档案编号行）
    $('shelf-title').classList.add('hidden');
    $('masthead').classList.remove('hidden');
    $('masthead-code').textContent = String(list.length).padStart(2, '0') + ' / LOCAL ARCHIVE';
    $('shelf-flow').classList.toggle('hidden', !hasFlow);
    $('flow-info').classList.toggle('hidden', !hasFlow);
    $('shelf-list').classList.toggle('hidden', !hasList);
    $('shelf-grid').classList.toggle('hidden', !hasGrid);
    $('view-shelf').classList.toggle('combo', mode === 'shelfList' || mode === 'shelfGrid');
    var gridEl = $('shelf-grid');
    gridEl.classList.remove('d-s', 'd-m', 'd-l');
    gridEl.classList.add('d-' + settings.gridDensity);
    $('view-toggle-glyph').textContent = mode === 'list' ? '☰' : mode === 'shelfList' ? '▦' : mode === 'shelfGrid' ? '▤' : '▧';
    $('btn-view-toggle').style.visibility = settings.flowEnabled ? 'visible' : 'hidden';
    empty.classList.toggle('hidden', !(list.length === 0));
    if (list.length === 0) {
      empty.textContent = shelfFilter.trim() ? '没找到这本书，换个书名或作者试试' : '书架还是空的，点右上角 ＋ 导入第一本书吧';
    }
    // 分页滚动监听按模式挂到对应容器，切换前先清掉三处
    $('shelf-body').onscroll = null;
    $('shelf-list').onscroll = null;
    $('shelf-grid').onscroll = null;
    // 组合模式（书架+列表/宫格）滚动在 #shelf-body 上；纯模式滚动在各自容器上
    var scroller = (mode === 'shelfList' || mode === 'shelfGrid') ? $('shelf-body') : null;
    if (hasFlow) renderFlow(list);
    if (hasList) {
      listRendered = 0;
      var container = $('shelf-list');
      container.innerHTML = '';
      renderListMore(list);
      var listScroller = scroller || container;
      listScroller.onscroll = function () {
        if (listScroller.scrollTop + listScroller.clientHeight > listScroller.scrollHeight - 400) renderListMore(list);
      };
    }
    if (hasGrid) {
      gridRendered = 0;
      var gc = $('shelf-grid');
      gc.innerHTML = '';
      renderGridMore(list);
      var gridScroller = scroller || gc;
      gridScroller.onscroll = function () {
        if (gridScroller.scrollTop + gridScroller.clientHeight > gridScroller.scrollHeight - 400) renderGridMore(list);
      };
    }
  }
  function renderListMore(list) {
    var container = $('shelf-list');
    var end = Math.min(list.length, listRendered + LIST_PAGE);
    for (var i = listRendered; i < end; i++) {
      (function (book) {
        var row = document.createElement('div');
        row.className = 'book-row';
        row.innerHTML =
          '<div class="cover">' + coverHTML(book) + '</div>' +
          '<div class="info"><div class="title">' + esc(book.title) + '</div>' +
          '<div class="author">' + esc(book.author || '未知作者') + '</div>' +
          '<div class="prog"><div class="bar"><i style="width:' + Math.round(book.progress * 100) + '%"></i></div>' +
          '<span class="pct">' + Math.round(book.progress * 100) + '%</span></div>' +
          '<div class="last">' + esc(lastReadText(book)) + '</div></div>' +
          '<button class="row-more" title="更多">···</button>' +
          '<div class="swipe-actions"><button class="rename">重命名</button><button class="del">删除</button></div>';
        row.querySelector('.row-more').addEventListener('click', function (e) { e.stopPropagation(); showBookDetail(book); });
        row.querySelector('.rename').addEventListener('click', function (e) { e.stopPropagation(); promptRename(book); });
        row.querySelector('.del').addEventListener('click', function (e) { e.stopPropagation(); confirmDelete(book); });
        attachRowGestures(row, book);
        container.appendChild(row);
      })(list[i]);
    }
    listRendered = end;
  }
  function renderGridMore(list) {
    var container = $('shelf-grid');
    var end = Math.min(list.length, gridRendered + LIST_PAGE);
    for (var i = gridRendered; i < end; i++) {
      (function (book) {
        var cell = document.createElement('div');
        cell.className = 'grid-cell';
        cell.innerHTML =
          '<button class="grid-more" title="更多">···</button>' +
          '<div class="gcover">' + coverHTML(book) + '</div>' +
          '<div class="gt">' + esc(book.title) + '</div>' +
          '<div class="ga">' + esc(book.author || '未知作者') + '</div>' +
          '<div class="gp">' + Math.round(book.progress * 100) + '%</div>';
        cell.querySelector('.grid-more').addEventListener('click', function (e) { e.stopPropagation(); showBookDetail(book); });
        attachGridGestures(cell, book);
        container.appendChild(cell);
      })(list[i]);
    }
    gridRendered = end;
  }
  function attachGridGestures(cell, book) {
    var startX = 0, startY = 0, startT = 0, longTimer = null;
    cell.addEventListener('pointerdown', function (e) {
      if (e.target.closest && e.target.closest('.grid-more')) return;
      startX = e.clientX; startY = e.clientY; startT = Date.now();
      longTimer = setTimeout(function () {
        if (navigator.vibrate && settings.haptics) navigator.vibrate(10);
        bookActions(book);
      }, 400);
    });
    cell.addEventListener('pointermove', function (e) {
      if (Math.abs(e.clientX - startX) > 12 || Math.abs(e.clientY - startY) > 12) clearTimeout(longTimer);
    });
    cell.addEventListener('pointerup', function (e) {
      clearTimeout(longTimer);
      if (e.target.closest && e.target.closest('.grid-more')) return;
      var dt = Date.now() - startT;
      if (Math.abs(e.clientX - startX) < 10 && Math.abs(e.clientY - startY) < 10 && dt < 400) openBook(book);
    });
    cell.addEventListener('pointercancel', function () { clearTimeout(longTimer); });
  }
  function attachRowGestures(row, book) {
    var startX = 0, startY = 0, startT = 0, swiped = false, longTimer = null;
    row.addEventListener('pointerdown', function (e) {
      if (e.target.closest && e.target.closest('.row-more')) return;
      startX = e.clientX; startY = e.clientY; startT = Date.now(); swiped = false;
      longTimer = setTimeout(function () {
        if (navigator.vibrate && settings.haptics) navigator.vibrate(10);
        bookActions(book);
      }, 400);
    });
    row.addEventListener('pointermove', function (e) {
      var dx = e.clientX - startX, dy = e.clientY - startY;
      if (Math.abs(dx) > 12 || Math.abs(dy) > 12) clearTimeout(longTimer);
      if (dx > 60 && Math.abs(dy) < 30) { row.classList.add('swiped'); swiped = true; }
      else if (dx < -20) { row.classList.remove('swiped'); swiped = false; }
    });
    row.addEventListener('pointerup', function (e) {
      clearTimeout(longTimer);
      if (e.target.closest && e.target.closest('.row-more')) return;
      var dt = Date.now() - startT;
      var dx = e.clientX - startX, dy = e.clientY - startY;
      if (swiped) return;
      if (Math.abs(dx) < 10 && Math.abs(dy) < 10 && dt < 400) openBook(book);
    });
    row.addEventListener('pointercancel', function () { clearTimeout(longTimer); });
  }

  /* ---------- 立体书架（文库8 3D 波形书架，移植自 Wenku8_Flutter archive_shelf_geometry/archive_wave） ---------- */
  // 只移植布局参数与变换公式（思想/功能性数值），不复制 Dart 代码；致谢见设置页关于。
  var flow = { list: [], index: 0, pos: 0, dragging: false, startX: 0, lastX: 0, lastT: 0, vel: 0, raf: 0, nodes: [], geo: null, lastBook: null };
  function flowGeo() {
    var w = Math.min($('shelf-flow').clientWidth || 360, 520); // maxViewportWidth 520
    var cover = clamp(w * 0.32, 100, 128);
    var spine = clamp(w * 0.043, 14, 18);
    var height = (cover - 20) * 166 / 118;
    var depthX = 0.66, depthY = -0.30;
    var pullDistance = cover * 0.84;
    var footprint = spine + cover * depthX;
    var baseY = -cover * depthY + height * 0.60 + 12;
    return { w: w, cover: cover, spine: spine, height: height, depthX: depthX, depthY: depthY,
      pullDistance: pullDistance, footprint: footprint, baseY: baseY, pitch: spine + 11,
      rowHeight: baseY + height + 60 };
  }
  // 波形权重：radius 1.48，cos²
  function flowWeight(d) { var a = Math.abs(d) / 1.48 * Math.PI / 2; return Math.pow(Math.cos(Math.min(a, Math.PI / 2)), 2); }
  // 槽位下沉轨道：clamp(d,-7,7)*2.5 + d²*0.45
  function flowRailY(d) { return clamp(d, -7, 7) * 2.5 + d * d * 0.45; }
  function flowLoopable() { return flow.list.length >= 8; } // <8 本不复制同一本书
  function flowSlotBook(slot) {
    var n = flow.list.length;
    if (!n) return null;
    var idx = Math.round(flow.pos) + slot;
    if (flowLoopable()) { idx = ((idx % n) + n) % n; }
    else if (idx < 0 || idx >= n) return null;
    return flow.list[idx];
  }
  // 书脊竖排标题：去空白、最多 7 字组
  function spineTitle(title) {
    var t = (title || '无题').replace(/\s+/g, '');
    return t.length > 7 ? t.slice(0, 7) + '…' : t;
  }
  function flowFileCode(idx) { return 'WK-' + String(idx + 1).padStart(5, '0'); } // WK-00001
  function renderFlow(list) {
    flow.list = list;
    flow.lastBook = null;
    if (flow.index >= list.length) flow.index = 0;
    flow.pos = flow.index;
    flow.geo = flowGeo();
    var flowEl = $('shelf-flow');
    flowEl.style.height = flow.geo.rowHeight + 'px';
    var nodesEl = $('flow-nodes');
    nodesEl.innerHTML = '';
    flow.nodes = [];
    // 15 个节点池（7 槽位 ×2 + 1 居中）
    for (var k = 0; k < 15; k++) {
      var node = document.createElement('div');
      node.className = 'wb';
      node.innerHTML = '<svg class="wb-floor"><polygon class="wb-floor-poly" points="" fill="url(#wb-floor-grad)"/></svg>' +
        '<div class="wb-top"></div>' +
        '<div class="wb-spine"><div class="wb-spine-in"><div class="num"></div><div class="vt"></div><div class="dot"></div></div></div>' +
        '<div class="wb-cover"><div class="wb-cover-in"><div class="code-row"><span class="code"></span><span class="fmt"></span></div>' +
        '<div class="pic"></div><div class="filecode"></div></div></div>';
      nodesEl.appendChild(node);
      flow.nodes.push(node);
    }
    // 地板渐变 defs（墨色 alpha 0.10→0，topRight→bottomLeft）
    if (!document.getElementById('wb-floor-defs')) {
      var svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
      svg.id = 'wb-floor-defs'; svg.setAttribute('width', '0'); svg.setAttribute('height', '0');
      svg.setAttribute('aria-hidden', 'true');
      svg.innerHTML = '<defs><linearGradient id="wb-floor-grad" x1="1" y1="0" x2="0" y2="1">' +
        '<stop offset="0" stop-color="#8A806B" stop-opacity="0.10"/><stop offset="1" stop-color="#8A806B" stop-opacity="0"/></linearGradient></defs>';
      document.body.appendChild(svg);
    }
    layoutFlow(false);
    updateFlowInfo();
  }
  function layoutFlow(animate) {
    var list = flow.list, n = list.length;
    if (!n || !flow.geo) return;
    var g = flow.geo, focus = Math.round(flow.pos);
    var start = g.w / 2 - g.footprint / 2 + g.pullDistance * g.depthX;
    var dx = g.cover * 0.66, dy = g.cover * -0.30; // 深度向量
    for (var k = 0; k < flow.nodes.length; k++) {
      var node = flow.nodes[k];
      var slot = k - 7; // -7..7
      var book = flowSlotBook(slot);
      if (!book) { node.style.display = 'none'; continue; }
      node.style.display = '';
      var d = slot - (flow.pos - focus); // 到焦点的连续距离
      var weight = flowWeight(d);
      var x = start + slot * g.pitch;
      var y = flowRailY(d);
      // origin：pull 与 lift（smoothstep）；节点内用相对坐标（减去节点自身的 y）
      var pull = g.pullDistance * weight * (1.24 - 0.24 * weight);
      var lift = weight * weight * (3 - 2 * weight);
      var ox = -pull * g.depthX;
      var oy = g.baseY - pull * g.depthY - g.height * 0.60 * lift - y;
      // 书脊矩阵 (1,.10,0,1,ox,oy)；封面矩阵 (.66,-.30,0,1,ox+spine,oy+.10*spine)
      var spine = node.querySelector('.wb-spine');
      var cover = node.querySelector('.wb-cover');
      var top = node.querySelector('.wb-top');
      var floor = node.querySelector('.wb-floor');
      node.style.left = x + 'px';
      node.style.top = y + 'px';
      node.style.zIndex = String(slot + 100); // 固定按 x 遮挡，不按 lift
      spine.style.width = g.spine + 'px';
      spine.style.height = g.height + 'px';
      cover.style.width = g.cover + 'px';
      cover.style.height = g.height + 'px';
      spine.style.transform = 'matrix(1, 0.10, 0, 1, ' + ox + ', ' + oy + ')';
      cover.style.transform = 'matrix(0.66, -0.30, 0, 1, ' + (ox + g.spine) + ', ' + (oy + 0.10 * g.spine) + ')';
      // 顶面四边形：[origin, origin+(spine,.10*spine), +depth, origin+depth]
      var px = ox, py = oy;
      top.style.clipPath = 'polygon(' + px + 'px ' + py + 'px, ' + (px + g.spine) + 'px ' + (py + 0.10 * g.spine) + 'px, ' +
        (px + g.spine + dx) + 'px ' + (py + 0.10 * g.spine + dy) + 'px, ' + (px + dx) + 'px ' + (py + dy) + 'px)';
      // 地板多边形在槽位地面（baseY+height，不跟随抬升）：点为
      // (0,0),(spine,1.4),(spine+.66c,1.4-.30c),(.66c,-.30c),(.66c-10,-.30c+10),(-10,10)
      var pts = [[0, 0], [g.spine, 1.4], [g.spine + dx, 1.4 + dy], [dx, dy], [dx - 10, dy + 10], [-10, 10]];
      var minX = -10, maxX = g.spine + dx, minY = dy, maxY = 10;
      var ground = g.baseY + g.height - y; // 节点内地面高度
      floor.style.left = (ox + minX - 2) + 'px';
      floor.style.top = (ground + minY - 2) + 'px';
      floor.style.width = (maxX - minX + 4) + 'px';
      floor.style.height = (maxY - minY + 4) + 'px';
      floor.setAttribute('viewBox', (minX - 2) + ' ' + (minY - 2) + ' ' + (maxX - minX + 4) + ' ' + (maxY - minY + 4));
      floor.querySelector('polygon').setAttribute('points', pts.map(function (pt) { return pt[0] + ',' + pt[1]; }).join(' '));
      // 内容：只在焦点 ±2 内挂封面图
      var idx = flowLoopable() ? ((focus + slot) % n + n) % n : focus + slot;
      var key = book.id;
      if (node.dataset.book !== key) {
        node.dataset.book = key;
        node.querySelector('.wb-spine .num').textContent = String(idx + 1).padStart(2, '0');
        node.querySelector('.wb-spine .vt').textContent = spineTitle(book.title);
        node.querySelector('.wb-cover .code').textContent = 'NO.' + String(idx + 1).padStart(3, '0');
        node.querySelector('.wb-cover .fmt').textContent = book.fmt || '';
        node.querySelector('.wb-cover .filecode').textContent = flowFileCode(idx);
        var picBox = node.querySelector('.wb-cover .pic');
        picBox.innerHTML = '';
        if (Math.abs(slot) <= 2) {
          var img = coverImg(book);
          if (img) picBox.appendChild(img);
          else {
            var ct = document.createElement('div');
            ct.className = 'ct';
            ct.style.background = coverColor(book.title);
            ct.textContent = shortTitle(book.title);
            picBox.appendChild(ct);
          }
        }
        node.style.animation = 'none';
        void node.offsetWidth; // 重启动画
        node.style.animation = '';
        if (!settings.reduceMotion) {
          // 首次渲染按离焦点距离错峰淡入
          node.style.animationDelay = (Math.abs(slot) * 0.06) + 's';
          node.classList.add('flow-in');
        }
      }
    }
    updateFlowInfo();
  }
  function updateFlowInfo() {
    var list = flow.list;
    if (!list.length) return;
    var idx = ((Math.round(flow.pos) % list.length) + list.length) % list.length;
    var book = list[idx];
    if (flow.lastBook === book) return;
    flow.lastBook = book;
    $('flow-book-title').textContent = book.title;
    $('flow-book-sub').textContent = (book.author || '未知作者') + ' · ' + Math.round(book.progress * 100) + '%';
    $('flow-count').textContent = String(idx + 1).padStart(2, '0') + ' / ' + String(list.length).padStart(2, '0');
  }
  function flowGoTo(idx, animate) {
    var n = flow.list.length;
    if (!n) return;
    flow.index = ((idx % n) + n) % n;
    flow.pos = flow.index;
    layoutFlow(animate);
    if (settings.haptics && navigator.vibrate) navigator.vibrate(8);
  }
  // 吸附 420ms，settle 曲线 cubic-bezier(.2,1.08,.34,1)（NovelMotion.settle，带轻微过冲）；循环时走最短距离；减弱动效 dur=0
  // 通用 cubic-bezier 求解（牛顿迭代 + 二分兜底）
  function cubicBezierEasing(x1, y1, x2, y2) {
    function sampleX(t) { var u = 1 - t; return 3 * u * u * t * x1 + 3 * u * t * t * x2 + t * t * t; }
    function sampleY(t) { var u = 1 - t; return 3 * u * u * t * y1 + 3 * u * t * t * y2 + t * t * t; }
    function sampleDX(t) { var u = 1 - t; return 3 * u * u * x1 + 6 * u * t * (x2 - x1) + 3 * t * t * (1 - x2); }
    return function (x) {
      if (x <= 0) return 0;
      if (x >= 1) return 1;
      var t = x;
      for (var i = 0; i < 8; i++) {
        var err = sampleX(t) - x;
        if (Math.abs(err) < 1e-4) break;
        var d = sampleDX(t);
        if (Math.abs(d) < 1e-4) break;
        t -= err / d;
      }
      if (t < 0 || t > 1) {
        var lo = 0, hi = 1;
        t = x;
        for (var j = 0; j < 12; j++) { if (sampleX(t) < x) lo = t; else hi = t; t = (lo + hi) / 2; }
      }
      return sampleY(clamp(t, 0, 1));
    };
  }
  var easeSettle = cubicBezierEasing(0.2, 1.08, 0.34, 1);
  function flowAnimateTo(target, done) {
    cancelAnimationFrame(flow.raf);
    var start = flow.pos, t0 = performance.now(), dur = settings.reduceMotion ? 0 : 420;
    var n = flow.list.length, d = target - start;
    if (flowLoopable()) {
      var wrapped = ((d % n) + n) % n;
      if (wrapped > n / 2) wrapped -= n;
      d = wrapped;
    }
    if (dur === 0) { flow.pos = target; flow.index = ((Math.round(target) % n) + n) % n; layoutFlow(false); if (done) done(); return; }
    function step(t) {
      var p = clamp((t - t0) / dur, 0, 1);
      var e = easeSettle(p);
      flow.pos = start + d * e;
      layoutFlow(false);
      if (p < 1) flow.raf = requestAnimationFrame(step);
      else { flow.pos = target; flow.index = ((Math.round(target) % n) + n) % n; layoutFlow(false); if (done) done(); }
    }
    flow.raf = requestAnimationFrame(step);
  }
  function initFlowGestures() {
    var el = $('shelf-flow');
    // 不 setPointerCapture：touch-action: pan-y 让浏览器分流纵向滚动
    el.addEventListener('pointerdown', function (e) {
      flow.dragging = true; flow.startX = e.clientX; flow.lastX = e.clientX; flow.lastT = performance.now(); flow.vel = 0;
      cancelAnimationFrame(flow.raf);
    });
    var lastLayout = 0;
    el.addEventListener('pointermove', function (e) {
      if (!flow.dragging) return;
      var dx = e.clientX - flow.lastX;
      var now = performance.now();
      if (now - flow.lastT > 0) flow.vel = dx / (now - flow.lastT) * 1000; // pt/s
      flow.lastX = e.clientX; flow.lastT = now;
      flow.pos -= dx / (flow.geo ? flow.geo.pitch : 150);
      // 拖动过本轻震 65ms 节流
      if (now - lastLayout > 65) { lastLayout = now; layoutFlow(false); }
    });
    el.addEventListener('pointerup', function (e) {
      if (!flow.dragging) return;
      flow.dragging = false;
      layoutFlow(false);
      var moved = Math.abs(e.clientX - flow.startX);
      if (moved < 10 && performance.now() - flow.lastT < 500) {
        // 点按：按 x 算槽位（取模比对），点焦点开书，点别处先居中
        var rect = el.getBoundingClientRect();
        var relX = (e.clientX - rect.left) / rect.width;
        var g = flow.geo, start = g.w / 2 - g.footprint / 2 + g.pullDistance * g.depthX;
        var slot = Math.round((e.clientX - rect.left - start) / g.pitch);
        var n = flow.list.length;
        if (relX >= 0.35 && relX <= 0.65 || slot === 0) { var b = flow.list[flow.index]; if (b) openBook(b); }
        else {
          var target = flow.index + slot;
          if (flowLoopable()) target = ((target % n) + n) % n;
          else target = clamp(target, 0, n - 1);
          flowAnimateTo(target);
        }
        return;
      }
      // 惯性：初速度取松手瞬间手指速度，最多滑过 5 本
      var v = flow.vel, steps = clamp(Math.round(Math.abs(v) / 400), 0, 5) * (v > 0 ? -1 : 1);
      var target2 = Math.round(flow.pos) + steps;
      if (!flowLoopable()) target2 = clamp(target2, 0, flow.list.length - 1);
      flowAnimateTo(target2, function () {
        if (settings.haptics && navigator.vibrate) navigator.vibrate(8);
      });
    });
    el.addEventListener('pointercancel', function () { flow.dragging = false; layoutFlow(false); flowAnimateTo(Math.round(flow.pos)); });
  }
  // 首次开启 3 秒流畅度自检：模拟一次惯性滑动并采样帧率
  async function flowPerfCheck() {
    if (settings.flowCheckDone) return true;
    settings.flowCheckDone = true;
    // 先持久化：即使采样中途抛错，重进后也不再重复自检
    try { await saveSettings(); } catch (e) { /* 持久化失败不阻塞自检 */ }
    var samples = [];
    var start = performance.now(), last = start;
    try {
      await new Promise(function (resolve) {
        function tick(t) {
          samples.push(t - last); last = t;
          // 模拟滑动：来回移动 pos，触发 transform 更新
          flow.pos = flow.index + Math.sin((t - start) / 300) * 2;
          layoutFlow(false);
          if (t - start < 3000) requestAnimationFrame(tick);
          else resolve();
        }
        requestAnimationFrame(tick);
      });
    } catch (e) { console.warn('[阅读] 流畅度自检采样失败：', e); }
    flow.pos = flow.index; layoutFlow(false);
    var drops = samples.filter(function (d) { return d > 33; }).length;
    var avgFps = samples.length ? 1000 / (samples.reduce(function (a, b) { return a + b; }, 0) / samples.length) : 0;
    var pass = samples.length > 10 && avgFps >= 55 && drops <= 3;
    if (!pass) {
      settings.flowCheckFailed = true;
      settings.flowEnabled = false;
      settings.flowMode = 'list';
      await saveSettings();
      renderShelf();
      toast('立体书架在这台设备上不够流畅，已为你切回列表');
    }
    await saveSettings();
    return pass;
  }

  /* ================= 阅读 ================= */
  var reader = {
    book: null, kind: null, epubBook: null, rendition: null,
    txtText: null, txtChapters: [], txtPage: 0, txtPageCount: 1,
    chapterIndex: 0, progress: 0, menusVisible: false, menuTimer: null,
    saveTimer: null, currentCfi: null, locationsReady: false,
    iframeHooked: false, swipeStart: null
  };
  // 5 种纸（文库8 ReaderPaper）：浅 #F7F7F2 / 奶白 #F6F5EF / 羊皮纸 #EDE2CA / 浅苔 #E4EBDD / 夜 #191919
  var THEMES = {
    light: { bg: '#F7F7F2', fg: '#30352F', sub: '#6E6E68' },
    milk: { bg: '#F6F5EF', fg: '#30352F', sub: '#6E6E68' },
    parchment: { bg: '#EDE2CA', fg: '#30352F', sub: '#6E6250' },
    sage: { bg: '#E4EBDD', fg: '#30352F', sub: '#5F6F5B' },
    dark: { bg: '#191919', fg: '#F2F2F2', sub: '#B7B7B7' }
  };
  // 夜间亮度（文库8）：深色纸的正文色 = 背景与正文色按该比例插值；控件不受影响，只暗正文
  function readerTheme() {
    var t = THEMES[resolveTheme()] || THEMES.light;
    var b = clamp(settings.nightBrightness == null ? 0.82 : settings.nightBrightness, 0.35, 1);
    if (resolveTheme() === 'dark') {
      return {
        bg: t.bg, fg: mixHex(t.bg, t.fg, b), sub: mixHex(t.bg, t.sub, Math.min(1, b + 0.1)),
        cardBg: mixHex(t.bg, t.fg, 0.06), sel: 'rgba(255,255,255,.20)'
      };
    }
    return { bg: t.bg, fg: t.fg, sub: t.sub, cardBg: mixHex(t.bg, t.fg, 0.06), sel: 'rgba(0,0,0,.18)' };
  }

  function showView(name) {
    ['shelf', 'reader', 'settings', 'fonts', 'sources'].forEach(function (v) {
      $('view-' + v).classList.toggle('hidden', v !== name);
    });
  }
  function showResumeTip(text) {
    var tip = $('resume-tip');
    tip.textContent = text; tip.classList.remove('hidden');
    setTimeout(function () { tip.classList.add('hidden'); }, 2000);
  }
  function setMenusVisible(v) {
    reader.menusVisible = v;
    $('reader-top').classList.toggle('menus-hidden', !v);
    $('reader-bottom').classList.toggle('menus-hidden', !v);
    clearTimeout(reader.menuTimer);
    if (v) reader.menuTimer = setTimeout(function () { setMenusVisible(false); }, 5000);
  }
  function scheduleSave() {
    clearTimeout(reader.saveTimer);
    reader.saveTimer = setTimeout(saveProgress, 1000);
  }
  async function saveProgress() {
    var b = reader.book;
    if (!b) return;
    b.lastReadAt = Date.now();
    b.progress = clamp(reader.progress, 0, 1);
    b.finished = b.progress >= 0.999;
    // 断点位置：EPUB 存 CFI，TXT 存页码/滚动位置
    if (reader.kind === 'epub') {
      b.position = { cfi: reader.currentCfi || null, chapterIndex: reader.chapterIndex, href: (b.chapters[reader.chapterIndex] || {}).href || null };
    } else if (reader.kind === 'txt') {
      var cfg = readCfg();
      b.position = cfg.pageMode === 'scrolled'
        ? { chapterIndex: reader.chapterIndex, scrollTop: $('txt-scroll').scrollTop }
        : { chapterIndex: reader.chapterIndex, page: reader.txtPage };
    }
    await saveBookMeta(b);
    var idx = books.findIndex(function (x) { return x.id === b.id; });
    if (idx >= 0) books[idx] = b;
  }
  function readCfg() { return readSettingsFor(reader.book); }

  async function openBook(book) {
    showView('reader');
    $('reader-loading').classList.remove('hidden');
    $('reader-loading').textContent = '正在打开，请稍等…';
    $('epub-view').classList.add('hidden');
    $('txt-view').classList.add('hidden');
    closeReaderOverlays();
    setMenusVisible(false);
    reader.book = book; reader.epubBook = null; reader.rendition = null;
    reader.txtText = null; reader.progress = book.progress || 0;
    reader.txtPage = 0; reader.currentCfi = null; reader.locationsReady = false;
    reader.chapterIndex = (book.position && book.position.chapterIndex) || 0;
    $('reader-book-title').textContent = book.title;
    try {
      var buf = await blobGet('books', book.id);
      if (!buf) throw new Error('missing-blob');
      if (book.format === 'epub') await openEpub(book, buf);
      else await openTxt(book, buf);
    } catch (e) {
      console.warn('[阅读] 打开失败：', e);
      $('reader-loading').textContent = '《' + book.title + '》打不开，文件可能损坏，已跳过';
      setTimeout(function () { showView('shelf'); renderShelf(); }, 1800);
      return;
    }
    $('reader-loading').classList.add('hidden');
    updateBookmarkGlyph();
    // 断点续读提示
    if (book.finished) {
      showResumeTip('已读完，从头再读一遍吧');
    } else if (book.position) {
      showResumeTip('已回到上次读到的位置 · ' + currentChapterName(book));
    } else if (!book.position && book.progress > 0) {
      showResumeTip('上次的位置找不到了，从第一章开始吧');
    }
  }

  /* ---------- EPUB ---------- */
  async function openEpub(book, buf) {
    $('epub-view').classList.remove('hidden');
    reader.kind = 'epub';
    var cfg = readCfg();
    var theme = readerTheme();
    var epubBook = ePub(buf);
    reader.epubBook = epubBook;
    await epubBook.ready;
    var rendition = epubBook.renderTo($('epub-view'), {
      width: '100%', height: '100%',
      flow: cfg.pageMode === 'scrolled' ? 'scrolled' : 'paginated',
      manager: cfg.pageMode === 'scrolled' ? 'continuous' : 'default',
      snap: false
    });
    reader.rendition = rendition;
    applyEpubTheme();
    rendition.on('relocated', function (loc) {
      reader.currentCfi = loc.start.cfi;
      if (reader.locationsReady && loc.start.percentage != null) reader.progress = loc.start.percentage;
      else reader.progress = spineFraction(loc);
      var chIdx = chapterIndexForHref(loc.start.href);
      if (chIdx >= 0) reader.chapterIndex = chIdx;
      updateReaderChrome();
      scheduleSave();
      // 翻页动效（文库8 ReaderPageEffect）：渐隐用容器透明度过渡近似；滑动是 epub.js 自带；无动画则去掉渡
      var eff = (readCfg().pageEffect || 'slide');
      var ev = $('epub-view');
      if (eff === 'fade') {
        ev.style.transition = 'opacity 300ms ease';
        ev.style.opacity = '0';
        requestAnimationFrame(function () { requestAnimationFrame(function () { ev.style.opacity = '1'; }); });
      } else {
        ev.style.transition = 'none';
        ev.style.opacity = '1';
      }
    });
    rendition.on('rendered', function () { hookEpubIframe(); });
    // 位置生成（百分比进度用）；失败则用 spine 位置估算
    epubBook.locations.generate(1000).then(function () { reader.locationsReady = true; }).catch(function () { reader.locationsReady = false; });
    var start = null;
    if (book.position && book.position.cfi && !book.finished) start = book.position.cfi;
    else if (book.position && book.position.href) start = book.position.href;
    try {
      await rendition.display(start || undefined);
    } catch (e) {
      await rendition.display(undefined); // 位置失效：从头开始
    }
    reader.progress = book.finished ? 0 : (book.progress || 0);
    updateReaderChrome();
    hookEpubIframe();
  }
  function spineFraction(loc) {
    var b = reader.epubBook;
    if (!b || !b.spine || !loc.start.href) return reader.progress;
    var idx = b.spine.spineItems.findIndex(function (it) { return (it.href || '').split('#')[0] === loc.start.href.split('#')[0]; });
    if (idx < 0) return reader.progress;
    return (idx + 0.5) / Math.max(1, b.spine.spineItems.length);
  }
  function chapterIndexForHref(href) {
    if (!reader.book || !href) return -1;
    var h = href.split('#')[0];
    var idx = -1;
    reader.book.chapters.forEach(function (ch, i) {
      if (ch.href && ch.href.split('#')[0] === h && idx < 0) idx = i;
    });
    return idx;
  }
  function applyEpubTheme() {
    var r = reader.rendition; if (!r) return;
    var cfg = readCfg();
    var theme = readerTheme();
    var ff = fontFamilyCSS(cfg.fontFamily);
    var tff = fontFamilyCSS(cfg.titleFont || 'system');
    r.themes.register('reader', {
      'body': {
        'color': theme.fg + ' !important',
        // 不用 !important 背景：书内全幅页（如多看 EPUB 的 body.VOL）靠更高 specificity 保留底图；容器底色兜底
        'background': theme.bg,
        'font-family': ff + ' !important',
        'font-size': cfg.fontSize + 'pt !important',
        'line-height': cfg.lineHeight + ' !important',
        'padding-left': cfg.margin + 'px !important',
        'padding-right': cfg.margin + 'px !important',
        'padding-top': (cfg.marginV == null ? 8 : cfg.marginV) + 'px !important',
        'padding-bottom': (cfg.marginV == null ? 8 : cfg.marginV) + 'px !important',
        'letter-spacing': (cfg.letterSpacing == null ? 0.1 : cfg.letterSpacing) + 'px !important',
        'font-weight': (cfg.fontWeight || 400) + ' !important',
        'text-align': cfg.align === 'justify' ? 'justify' : 'left'
      },
      'p': {
        'text-indent': '2em', 'margin': '0 0 ' + cfg.paraSpace + 'px 0',
        // 书内 CSS（如古登堡 pgepub.css）会给 p 单独设行高，body 继承被覆盖；
        // 段落必须自己带 !important 行高/字号，行距切换才生效
        'line-height': cfg.lineHeight + ' !important',
        'font-size': cfg.fontSize + 'pt !important',
        'letter-spacing': (cfg.letterSpacing == null ? 0.1 : cfg.letterSpacing) + 'px !important',
        'font-weight': (cfg.fontWeight || 400) + ' !important',
        'font-family': ff + ' !important',
        'color': theme.fg + ' !important'
      },
      'li, dd, dt': { 'line-height': cfg.lineHeight + ' !important' },
      // 标题收敛（多看）：标题不大，靠字体、颜色与留白区分
      'h1': { 'color': theme.fg + ' !important', 'font-size': '1.15em !important', 'line-height': '1.6 !important', 'text-align': 'center', 'font-family': tff + ' !important', 'margin-top': '2em !important', 'margin-bottom': '2em !important' },
      'h2': { 'color': theme.fg + ' !important', 'font-size': '1.1em !important', 'line-height': '1.6 !important', 'font-family': tff + ' !important', 'margin-bottom': '2em !important' },
      'h3': { 'color': theme.sub + ' !important', 'font-size': '1.05em !important', 'line-height': '1.6 !important', 'font-family': tff + ' !important' },
      // 引用/信件卡片化（多看）：左右缩进 10% 的圆角卡片
      'blockquote': {
        'background': theme.cardBg + ' !important', 'border-radius': '3px !important',
        'padding': '0.8em 1em !important', 'margin-left': '10% !important', 'margin-right': '10% !important',
        'page-break-inside': 'avoid', 'font-size': '0.9em !important', 'line-height': '1.2 !important'
      },
      'blockquote p': { 'font-size': '0.9em !important', 'line-height': '1.2 !important', 'text-indent': '0', 'margin': '0.5em 0 !important' },
      'figure': { 'text-align': 'center', 'margin': '1em 0 !important' },
      'figure img': { 'width': '75% !important', 'max-width': '100% !important' },
      'figcaption': { 'color': theme.sub + ' !important', 'font-size': '0.9em !important', 'margin-left': '15% !important', 'margin-right': '15% !important' },
      'img': { 'max-width': '100% !important' },
      'hr': { 'width': '40% !important', 'margin': '1.5em auto !important', 'border-top': '1px solid ' + theme.sub + ' !important', 'border-bottom': 'none !important' },
      'sup a': { 'color': theme.sub + ' !important', 'font-size': '0.8em !important' },
      'a': { 'color': '#607D71 !important' },
      '::selection': { 'background': theme.sel + ' !important' }
    });
    r.themes.select('reader');
    try { r.themes.fontSize(cfg.fontSize + 'pt'); } catch (e) { /* 旧版 API 差异可忽略 */ }
    // 注意：不要在这里调 rendition.resize()——epub.js 0.3.93 在首次
    // display 之前 manager 未就绪，resize 会抛错；display 本身会布局。
  }
  function hookEpubIframe() {
    if (!reader.rendition || reader.iframeHooked) return;
    try {
      var contents = reader.rendition.getContents();
      if (!contents || !contents.length) return;
      var doc = contents[0].document;
      if (!doc || doc.documentElement.dataset.readerHooked) return;
      doc.documentElement.dataset.readerHooked = '1';
      reader.iframeHooked = true;
      var sx = 0, sy = 0, st = 0;
      doc.addEventListener('pointerdown', function (e) { sx = e.clientX; sy = e.clientY; st = Date.now(); });
      doc.addEventListener('pointerup', function (e) {
        var dx = e.clientX - sx, dy = e.clientY - sy;
        if (Math.abs(dx) >= 10 || Math.abs(dy) >= 10 || Date.now() - st > 300) return;
        if (e.target && e.target.closest && e.target.closest('a')) return; // 书内链接照常跳转
        var w = doc.documentElement.clientWidth || 1;
        var h = doc.documentElement.clientHeight || 1;
        handleTap(e.clientX / w, e.clientY / h);
      });
    } catch (e) { /* 跨域/未渲染完成时下次 rendered 再挂 */ reader.iframeHooked = false; }
  }
  function updateReaderChrome() {
    var b = reader.book; if (!b) return;
    var ch = b.chapters[reader.chapterIndex];
    $('reader-chapter').textContent = ch ? ch.title : '';
    $('prog-book').textContent = Math.round(reader.progress * 100) + '%';
    var chPct = 0;
    if (reader.kind === 'txt') chPct = reader.txtPageCount > 1 ? reader.txtPage / (reader.txtPageCount - 1) : 1;
    $('prog-chapter').textContent = Math.round(chPct * 100) + '%';
    $('reader-progress').value = Math.round(reader.progress * 1000);
  }
  function updateBookmarkGlyph() {
    var b = reader.book; if (!b) { $('bookmark-glyph').textContent = '☆'; return; }
    var has = b.bookmarks.some(function (bm) {
      if (reader.kind === 'epub') return bm.cfi === reader.currentCfi;
      return bm.chapter === reader.chapterIndex && Math.abs((bm.offset || 0) - currentTxtOffset()) < 200;
    });
    $('bookmark-glyph').textContent = has ? '★' : '☆';
    $('bookmark-glyph').style.color = has ? '#607D71' : '';
  }

  /* ---------- TXT ---------- */
  async function openTxt(book, buf) {
    $('txt-view').classList.remove('hidden');
    var dec = decodeTxt(buf);
    reader.kind = 'txt';
    reader.txtText = dec.text.replace(/\r\n/g, '\n').replace(/\r/g, '\n');
    reader.txtChapters = book.chapters;
    buildTxtPages();
    var cfg = readCfg();
    var pos = book.position;
    if (pos && !book.finished && typeof pos.page === 'number') reader.txtPage = clamp(pos.page, 0, reader.txtPageCount - 1);
    else if (pos && typeof pos.chapterIndex === 'number') reader.chapterIndex = pos.chapterIndex;
    else reader.txtPage = 0;
    applyTxtLayout();
    updateReaderChrome();
  }
  function buildTxtPages() {
    var container = $('txt-pages');
    container.innerHTML = '';
    var cfg = readCfg();
    var theme = readerTheme();
    reader.txtChapters.forEach(function (ch, ci) {
      var sec = document.createElement('div');
      sec.className = 'txt-page';
      sec.dataset.chapter = String(ci);
      var nextStart = ci + 1 < reader.txtChapters.length ? reader.txtChapters[ci + 1].start : reader.txtText.length;
      var body = reader.txtText.slice(ch.start, nextStart);
      var h = document.createElement('h2');
      h.textContent = ch.title;
      sec.appendChild(h);
      // 章名行只保留一次：切片本身就以章名行开头（h2 已显示），正文里跳过该行
      var lines = body.split('\n');
      if (lines.length && lines[0].trim() === ch.title) lines.shift();
      var card = null;
      function flushCard() { card = null; }
      lines.forEach(function (line) {
        if (!line.trim()) { flushCard(); return; }
        var t = line.trim();
        // 场景分隔行 → 装饰行（多看式）
        if (/^(?:[*·•—\-‐‑…＊]\s*){2,}$/.test(t) || /^[✦❦]{1,3}$/.test(t)) {
          flushCard();
          var sep = document.createElement('div');
          sep.className = 'txt-sep';
          sep.textContent = '— ✦ —';
          sec.appendChild(sep);
          return;
        }
        // 连续的【】行成组卡片（信件/系统提示等）
        if (/^【[^】]{1,40}】/.test(t)) {
          if (!card) { card = document.createElement('div'); card.className = 'txt-card'; sec.appendChild(card); }
          var cp = document.createElement('p');
          cp.textContent = t;
          card.appendChild(cp);
          return;
        }
        flushCard();
        var p = document.createElement('p');
        p.textContent = t;
        if (/^(第|Chapter|楔子|序章|终章|后记|番外)/.test(t)) p.className = 'no-indent';
        sec.appendChild(p);
      });
      flushCard();
      container.appendChild(sec);
    });
  }
  function applyTxtLayout() {
    var cfg = readCfg();
    var theme = readerTheme();
    var view = $('txt-view');
    var ff = fontFamilyCSS(cfg.fontFamily);
    view.style.background = theme.bg; view.style.color = theme.fg;
    var pages = $('txt-pages');
    pages.style.fontFamily = ff;
    pages.style.fontSize = cfg.fontSize + 'pt';
    pages.style.lineHeight = String(cfg.lineHeight);
    pages.style.letterSpacing = (cfg.letterSpacing == null ? 0.1 : cfg.letterSpacing) + 'px';
    pages.style.fontWeight = String(cfg.fontWeight || 400);
    pages.style.textAlign = cfg.align === 'justify' ? 'justify' : 'left';
    pages.style.transition = 'none';
    pages.style.opacity = '1';
    pages.querySelectorAll('.txt-page').forEach(function (pg) {
      pg.style.paddingLeft = cfg.margin + 'px';
      pg.style.paddingRight = cfg.margin + 'px';
      pg.style.paddingTop = (cfg.marginV == null ? 8 : cfg.marginV) + 'px';
      pg.style.paddingBottom = (cfg.marginV == null ? 8 : cfg.marginV) + 'px';
    });
    pages.querySelectorAll('.txt-page > h2').forEach(function (h) {
      h.style.fontFamily = fontFamilyCSS(cfg.titleFont || 'system');
    });
    pages.querySelectorAll('.txt-page > p').forEach(function (p) {
      p.style.marginBottom = cfg.paraSpace + 'px';
    });
    var scroll = $('txt-scroll');
    if (cfg.pageMode === 'scrolled') {
      scroll.style.overflowY = 'auto';
      pages.style.transform = '';
      var pos = reader.book && reader.book.position;
      if (pos && typeof pos.scrollTop === 'number') scroll.scrollTop = pos.scrollTop;
      else if (reader.chapterIndex > 0) {
        var target = pages.querySelector('[data-chapter="' + reader.chapterIndex + '"]');
        if (target) scroll.scrollTop = target.offsetTop - 100;
      }
      reader.txtPageCount = 1;
    } else {
      scroll.style.overflowY = 'hidden';
      scroll.scrollTop = 0;
      requestAnimationFrame(function () {
        var viewH = view.clientHeight;
        var totalH = pages.scrollHeight;
        reader.txtPageCount = Math.max(1, Math.ceil(totalH / Math.max(1, viewH)));
        reader.txtPage = clamp(reader.txtPage, 0, reader.txtPageCount - 1);
        pages.style.transform = 'translateY(' + (-reader.txtPage * viewH) + 'px)';
        reader.progress = reader.txtPageCount > 1 ? reader.txtPage / (reader.txtPageCount - 1) : 1;
        updateReaderChrome();
      });
    }
  }
  function txtGoPage(page) {
    var cfg = readCfg();
    if (cfg.pageMode === 'scrolled') {
      $('txt-scroll').scrollBy({ top: (page - reader.txtPage) * $('txt-view').clientHeight * 0.5, behavior: 'smooth' });
      return;
    }
    reader.txtPage = clamp(page, 0, reader.txtPageCount - 1);
    var viewH = $('txt-view').clientHeight;
    // 翻页动效（文库8，TXT 完整实现）：滑动 300ms 位移 / 渐隐 300ms 透明度 / 无动画
    var eff = cfg.pageEffect || 'slide';
    var pagesEl = $('txt-pages');
    if (eff === 'fade') {
      pagesEl.style.transition = 'opacity 300ms ease';
      pagesEl.style.opacity = '0';
      pagesEl.style.transform = 'translateY(' + (-reader.txtPage * viewH) + 'px)';
      requestAnimationFrame(function () { requestAnimationFrame(function () { pagesEl.style.opacity = '1'; }); });
    } else if (eff === 'none') {
      pagesEl.style.transition = 'none';
      pagesEl.style.transform = 'translateY(' + (-reader.txtPage * viewH) + 'px)';
    } else {
      pagesEl.style.transition = 'transform 300ms ease';
      pagesEl.style.opacity = '1';
      pagesEl.style.transform = 'translateY(' + (-reader.txtPage * viewH) + 'px)';
    }
    reader.progress = reader.txtPageCount > 1 ? reader.txtPage / (reader.txtPageCount - 1) : 1;
    // 推断当前章节：取页面顶部所在的 section
    var y = reader.txtPage * viewH;
    var secs = $('txt-pages').querySelectorAll('.txt-page');
    for (var i = 0; i < secs.length; i++) {
      if (secs[i].offsetTop <= y + 10) reader.chapterIndex = parseInt(secs[i].dataset.chapter, 10);
    }
    updateReaderChrome();
    scheduleSave();
  }
  function currentTxtOffset() {
    // 按页估算字符偏移（书签定位用，粗粒度即可）
    if (!reader.txtText) return 0;
    var frac = reader.txtPageCount > 1 ? reader.txtPage / (reader.txtPageCount - 1) : 0;
    return Math.floor(frac * reader.txtText.length);
  }

  /* ---------- 点按分区：28% / 44% / 28%（文库8 标准布局）+ 四档 ---------- */
  function handleTap(fracX, fracY) {
    var layout = settings.tapLayout || 'standard';
    if (layout === 'bothNext') {
      if (fracX < 0.28 || fracX > 0.72) tapRight();
      else setMenusVisible(!reader.menusVisible);
      return;
    }
    if (layout === 'rightHand') {
      if (fracX > 0.4 && fracY < 0.3) tapLeft();
      else if (fracX > 0.4) tapRight();
      else setMenusVisible(!reader.menusVisible);
      return;
    }
    if (layout === 'leftHand') {
      if (fracX < 0.6 && fracY < 0.3) tapLeft();
      else if (fracX < 0.6) tapRight();
      else setMenusVisible(!reader.menusVisible);
      return;
    }
    if (fracX < 0.28) tapLeft();
    else if (fracX > 0.72) tapRight();
    else setMenusVisible(!reader.menusVisible);
  }
  function tapLeft() {
    var cfg = readCfg();
    if (reader.kind === 'txt') {
      if (cfg.pageMode === 'scrolled') { $('txt-scroll').scrollBy({ top: -$('txt-view').clientHeight / 2, behavior: 'smooth' }); return; }
      txtGoPage(reader.txtPage - 1); return;
    }
    if (reader.rendition) reader.rendition.prev();
  }
  function tapRight() {
    var cfg = readCfg();
    if (reader.kind === 'txt') {
      if (cfg.pageMode === 'scrolled') { $('txt-scroll').scrollBy({ top: $('txt-view').clientHeight / 2, behavior: 'smooth' }); return; }
      txtGoPage(reader.txtPage + 1); return;
    }
    if (reader.rendition) reader.rendition.next();
  }
  function initTapZones() {
    var zones = $('tap-zones');
    var sx = 0, sy = 0, st = 0;
    zones.addEventListener('pointerdown', function (e) { sx = e.clientX; sy = e.clientY; st = Date.now(); });
    zones.addEventListener('pointerup', function (e) {
      var dx = e.clientX - sx, dy = e.clientY - sy;
      if (Math.abs(dx) >= 10 || Math.abs(dy) >= 10 || Date.now() - st > 300) return;
      var rect = zones.getBoundingClientRect();
      handleTap((e.clientX - rect.left) / rect.width, (e.clientY - rect.top) / rect.height);
    });
    // TXT 滑动翻页（横滑）与滚动模式原生滚动共存：横滑才翻页
    var tv = $('txt-view'), tsx = 0, tsy = 0;
    tv.addEventListener('touchstart', function (e) { tsx = e.touches[0].clientX; tsy = e.touches[0].clientY; }, { passive: true });
    tv.addEventListener('touchend', function (e) {
      var dx = e.changedTouches[0].clientX - tsx, dy = e.changedTouches[0].clientY - tsy;
      var cfg = readCfg();
      if (cfg.pageMode === 'paginated' && Math.abs(dx) > 40 && Math.abs(dx) > Math.abs(dy) * 1.5) {
        if (dx < 0) txtGoPage(reader.txtPage + 1); else txtGoPage(reader.txtPage - 1);
      }
    }, { passive: true });
    // 滚动模式：记录滚动位置
    $('txt-scroll').addEventListener('scroll', debounce(function () {
      if (!reader.book || readCfg().pageMode !== 'scrolled') return;
      var sc = $('txt-scroll');
      reader.progress = sc.scrollHeight > sc.clientHeight ? sc.scrollTop / (sc.scrollHeight - sc.clientHeight) : 1;
      updateReaderChrome();
      scheduleSave();
    }, 300));
  }

  /* ---------- 目录 / 书签 ---------- */
  function closeReaderOverlays() {
    ['toc-drawer', 'toc-scrim', 'settings-sheet', 'sheet-scrim', 'bm-sheet', 'bm-scrim', 'detail-sheet', 'detail-scrim'].forEach(function (id) { hideOverlay(id); });
  }
  function openToc() {
    var b = reader.book; if (!b) return;
    $('toc-book-title').textContent = b.title;
    $('toc-count').textContent = '共 ' + b.chapters.length + ' 章';
    $('toc-search').value = '';
    renderTocList('');
    showOverlay('toc-drawer');
    showOverlay('toc-scrim');
  }
  function renderTocList(q) {
    var b = reader.book;
    var list = $('toc-list');
    list.innerHTML = '';
    var query = (q || '').trim().toLowerCase();
    var shown = 0, lastGroup = null;
    b.chapters.forEach(function (ch, i) {
      if (query && ch.title.toLowerCase().indexOf(query) < 0) return;
      shown++;
      var row = document.createElement('div');
      row.className = 'toc-item' + (ch.depth ? ' indent' : '') + (i === reader.chapterIndex ? ' current' : '');
      var st = '';
      if (i < reader.chapterIndex) st = '已读';
      else if (i === reader.chapterIndex) st = Math.round(reader.progress * 100) + '%';
      row.innerHTML = '<span class="nm">' + esc(ch.title) + '</span><span class="st">' + st + '</span>';
      row.addEventListener('click', function () {
        if (i === reader.chapterIndex) return;
        closeReaderOverlays();
        jumpToChapter(i);
      });
      list.appendChild(row);
    });
    if (!shown) {
      var em = document.createElement('div');
      em.className = 'empty'; em.textContent = '这一章没找到，换个词试试';
      list.appendChild(em);
    }
  }
  async function jumpToChapter(i) {
    var b = reader.book; if (!b) return;
    reader.chapterIndex = i;
    if (reader.kind === 'epub' && reader.rendition) {
      var href = b.chapters[i] && b.chapters[i].href;
      try { await reader.rendition.display(href || undefined); } catch (e) { /* 忽略 */ }
    } else if (reader.kind === 'txt') {
      var target = $('txt-pages').querySelector('[data-chapter="' + i + '"]');
      if (target) {
        var cfg = readCfg();
        if (cfg.pageMode === 'scrolled') {
          $('txt-scroll').scrollTop = target.offsetTop - 100;
        } else {
          var viewH = $('txt-view').clientHeight;
          reader.txtPage = Math.floor(target.offsetTop / viewH);
          txtGoPage(reader.txtPage);
        }
      }
    }
    // 跳章后顶栏立即显示目标章：txtGoPage 会按页顶所在章重算
    // chapterIndex（目标章标题可能在页中部），跳章意图优先于页顶推断
    reader.chapterIndex = i;
    updateReaderChrome();
    scheduleSave();
  }
  function openBookmarks() {
    var b = reader.book; if (!b) return;
    var list = $('bm-list');
    list.innerHTML = '';
    if (!b.bookmarks.length) {
      var em = document.createElement('div');
      em.className = 'empty'; em.textContent = '还没有书签，点右上角的书签就能留一个';
      list.appendChild(em);
    }
    b.bookmarks.slice().reverse().forEach(function (bm) {
      var row = document.createElement('div');
      row.className = 'bm-item';
      var ch = b.chapters[bm.chapter] || {};
      row.innerHTML = '<div class="ex">' + esc(bm.excerpt || '') + '</div><div class="meta">' + esc(ch.title || '') + ' · ' + fmtDate(bm.time) + '</div>';
      row.addEventListener('click', function () {
        closeReaderOverlays();
        jumpToBookmark(bm);
      });
      list.appendChild(row);
    });
    showOverlay('bm-sheet');
    showOverlay('bm-scrim');
  }
  async function jumpToBookmark(bm) {
    if (reader.kind === 'epub' && reader.rendition && bm.cfi) {
      try { await reader.rendition.display(bm.cfi); } catch (e) { jumpToChapter(bm.chapter || 0); }
    } else {
      jumpToChapter(bm.chapter || 0);
    }
  }
  function toggleBookmark() {
    var b = reader.book; if (!b) return;
    var isEpub = reader.kind === 'epub';
    var idx = b.bookmarks.findIndex(function (bm) {
      if (isEpub) return bm.cfi === reader.currentCfi;
      return bm.chapter === reader.chapterIndex && Math.abs((bm.offset || 0) - currentTxtOffset()) < 200;
    });
    if (idx >= 0) {
      b.bookmarks.splice(idx, 1);
      toast('书签已删除');
    } else {
      var excerpt = '';
      if (isEpub) {
        try {
          var contents = reader.rendition.getContents();
          if (contents && contents.length) {
            var txt = contents[0].document.body.innerText || '';
            excerpt = txt.replace(/\s+/g, ' ').slice(0, 30);
          }
        } catch (e) { /* 取不到正文时用章节名 */ }
      } else if (reader.txtText) {
        excerpt = reader.txtText.slice(currentTxtOffset(), currentTxtOffset() + 30).replace(/\s+/g, ' ');
      }
      var ch = b.chapters[reader.chapterIndex] || {};
      b.bookmarks.push({
        chapter: reader.chapterIndex, chapterTitle: ch.title || '',
        excerpt: excerpt || (ch.title || ''), time: Date.now(),
        cfi: isEpub ? reader.currentCfi : null,
        offset: isEpub ? null : currentTxtOffset()
      });
      if (settings.haptics && navigator.vibrate) navigator.vibrate(10);
    }
    saveBookMeta(b);
    updateBookmarkGlyph();
  }
  async function closeReader() {
    await saveProgress();
    if (reader.rendition) { try { reader.rendition.destroy(); } catch (e) { /* 忽略 */ } }
    if (reader.epubBook) { try { reader.epubBook.destroy(); } catch (e) { /* 忽略 */ } }
    reader.book = null; reader.rendition = null; reader.epubBook = null; reader.iframeHooked = false;
    reader.kind = null;
    showView('shelf');
    renderShelf();
  }

  /* ================= 阅读设置面板 ================= */
  var panelCat = null; // 阅读设置面板当前分类：null = 九宫格总览
  var fontPickTarget = 'body'; // 字体页从哪来：body 正文 / title 标题
  /* ---------- 阅读设置面板：文库8 ReaderTools「分类九宫格 + 详情页」两级 ---------- */
  var READ_CATS = [
    { id: 'font', name: '字体', glyph: 'Aa' },
    { id: 'para', name: '段落', glyph: '¶' },
    { id: 'screen', name: '屏幕', glyph: '◐' },
    { id: 'theme', name: '主题', glyph: '◑' },
    { id: 'turn', name: '翻页', glyph: '⇄' },
    { id: 'bookmark', name: '书签', glyph: '⚑' }
  ];
  function catSummary(id) {
    var cfg = readCfg();
    var nb = settings.nightBrightness == null ? 0.82 : settings.nightBrightness;
    if (id === 'font') return cfg.fontSize + ' pt · ' + ({ 400: '常规', 500: '适中', 600: '加粗' })[cfg.fontWeight || 400];
    if (id === 'para') return Number(cfg.lineHeight).toFixed(2) + ' 倍 · ' + (cfg.paraSpace === 0 ? '经典' : cfg.paraSpace + ' px');
    if (id === 'screen') return '左右 ' + cfg.margin + ' · 上下 ' + (cfg.marginV == null ? 8 : cfg.marginV);
    if (id === 'theme') return ({ light: '浅色', milk: '奶白', parchment: '羊皮纸', sage: '浅苔', dark: '夜读' })[resolveTheme()] + ' · ' + Math.round(nb * 100) + '%';
    if (id === 'turn') return ({ slide: '滑动', fade: '渐隐', none: '无动画' })[cfg.pageEffect || 'slide'] + ' · ' + ({ standard: '标准', bothNext: '两侧下一页', rightHand: '右手', leftHand: '左手' })[settings.tapLayout || 'standard'];
    if (id === 'bookmark') { var n = reader.book ? reader.book.bookmarks.length : 0; return n ? n + ' 个已保存' : '暂无书签'; }
    return '';
  }
  function openReadSettings() {
    panelCat = null; // 每次打开回到九宫格总览
    renderReadSettings();
    showOverlay('settings-sheet');
    showOverlay('sheet-scrim');
  }
  function renderReadSettings() {
    var g = $('settings-groups');
    g.innerHTML = '';
    if (!panelCat) {
      var grid = document.createElement('div');
      grid.id = 'set-grid';
      READ_CATS.forEach(function (c) {
        var t = document.createElement('button');
        t.className = 'set-tile';
        t.dataset.cat = c.id;
        t.innerHTML = '<span class="tile-glyph">' + c.glyph + '</span><span class="tile-name">' + c.name + '</span><span class="tile-sum">' + esc(catSummary(c.id)) + '</span>';
        t.addEventListener('click', function () { panelCat = c.id; renderReadSettings(); });
        grid.appendChild(t);
      });
      g.appendChild(grid);
    } else {
      var cat = READ_CATS.filter(function (c) { return c.id === panelCat; })[0] || READ_CATS[0];
      var wrap = document.createElement('div');
      wrap.id = 'set-detail';
      wrap.innerHTML = '<div class="set-detail-head"><button class="icon-btn" id="set-back"><span class="glyph">‹</span></button><div class="sd-title">' + cat.name + '</div></div><div class="sd-body"></div>';
      wrap.querySelector('#set-back').addEventListener('click', function () { panelCat = null; renderReadSettings(); });
      g.appendChild(wrap);
      renderReadDetail(wrap.querySelector('.sd-body'), panelCat);
    }
    updateSample();
  }
  // live：拖动滑杆时只实时重绘排版，不重建面板
  function setRead(patch, mode) {
    var b = reader.book;
    if (!b.read) b.read = {};
    Object.assign(b.read, patch);
    saveBookMeta(b);
    if (mode === 'live') {
      applyReadSettingsLive();
      updateSample();
      refreshReadPanelValues();
      return;
    }
    applyReadSettings();
    renderReadSettings();
  }
  function sliderValText(key, v) {
    if (key === 'fontSize') return v + ' pt';
    if (key === 'lineHeight') return Number(v).toFixed(2);
    if (key === 'margin' || key === 'marginV') return v + ' px';
    if (key === 'paraSpace') return v === 0 ? '经典' : v + ' px';
    if (key === 'letterSpacing') return (v > 0 ? '+' : '') + Number(v).toFixed(1);
    if (key === 'nightBrightness') return Math.round(v * 100) + '%';
    return String(v);
  }
  function refreshReadPanelValues() {
    var cfg = readCfg();
    document.querySelectorAll('#settings-groups .slider-block').forEach(function (row) {
      var key = row.dataset.key;
      if (!key) return;
      var v = key === 'nightBrightness' ? (settings.nightBrightness == null ? 0.82 : settings.nightBrightness) : cfg[key];
      var val = row.querySelector('.sval');
      if (val) val.textContent = sliderValText(key, v);
      var input = row.querySelector('input[type=range]');
      if (input) input.value = v;
      row.querySelectorAll('.quick5 button').forEach(function (btn) {
        btn.classList.toggle('on', String(btn.dataset.s) === String(v));
      });
    });
    document.querySelectorAll('#settings-groups .set-tile').forEach(function (tile) {
      var sum = tile.querySelector('.tile-sum');
      if (sum) sum.textContent = catSummary(tile.dataset.cat);
    });
  }
  // 滑杆组（竖排：标题行 + 滑杆 + 快捷档），拖动实时预览（多看/微信读书式连续调节）
  function readSlider(body, title, key, min, max, step, quick) {
    var cfg = readCfg();
    var row = document.createElement('div');
    row.className = 'slider-block';
    row.dataset.key = key;
    row.innerHTML =
      '<div class="slider-head"><span>' + title + '</span><span class="sval">' + sliderValText(key, cfg[key]) + '</span></div>' +
      '<input type="range" min="' + min + '" max="' + max + '" step="' + step + '" value="' + cfg[key] + '" aria-label="' + title + '">' +
      (quick ? '<div class="quick5">' + quick.map(function (q) {
        return '<button data-s="' + q.value + '" class="' + (String(cfg[key]) === String(q.value) ? 'on' : '') + '">' + q.label + '</button>';
      }).join('') + '</div>' : '');
    var input = row.querySelector('input');
    function applyVal(v) {
      var p = {}; p[key] = parseFloat(v);
      setRead(p, 'live');
    }
    input.addEventListener('input', function () { applyVal(input.value); });
    row.querySelectorAll('.quick5 button').forEach(function (btn) {
      btn.addEventListener('click', function () { applyVal(btn.dataset.s); });
    });
    body.appendChild(row);
  }
  // 设置级滑杆（夜间亮度，存在 settings 不在 read 里）
  function settingsSlider(body, title, key, min, max, step) {
    var row = document.createElement('div');
    row.className = 'slider-block';
    row.dataset.key = key;
    var v = settings[key] == null ? 0.82 : settings[key];
    row.innerHTML =
      '<div class="slider-head"><span>' + title + '</span><span class="sval">' + sliderValText(key, v) + '</span></div>' +
      '<input type="range" min="' + min + '" max="' + max + '" step="' + step + '" value="' + v + '" aria-label="' + title + '">';
    var input = row.querySelector('input');
    input.addEventListener('input', function () {
      settings[key] = parseFloat(input.value);
      saveSettings();
      applyTheme();
      applyReadSettingsLive();
      updateSample();
      refreshReadPanelValues();
    });
    body.appendChild(row);
  }
  function segRow(body, title, options, cur, onPick) {
    var wrap = document.createElement('div');
    wrap.className = 'seg-block';
    wrap.innerHTML = '<div class="seg-title">' + title + '</div>';
    var seg = document.createElement('div');
    seg.className = 'seg seg-wrap';
    options.forEach(function (o) {
      var btn = document.createElement('button');
      btn.textContent = o.label;
      if (String(o.value) === String(cur)) btn.className = 'on';
      btn.addEventListener('click', function () { onPick(o.value); });
      seg.appendChild(btn);
    });
    wrap.appendChild(seg);
    body.appendChild(wrap);
  }
  function renderReadDetail(body, id) {
    var cfg = readCfg();
    if (id === 'font') {
      readSlider(body, '字号', 'fontSize', 10, 27, 1,
        [{ label: '小', value: 15 }, { label: '中', value: 17 }, { label: '大', value: 19 }, { label: '特大', value: 21 }, { label: '超大', value: 23 }]);
      segRow(body, '字重', [{ label: '常规', value: 400 }, { label: '适中', value: 500 }, { label: '加粗', value: 600 }], cfg.fontWeight || 400,
        function (v) { setRead({ fontWeight: v }); });
      var curFont = cfg.fontFamily === 'system' ? '系统字体' : fontDisplayName(cfg.fontFamily);
      var curTitleFont = cfg.titleFont === 'system' ? '系统字体' : fontDisplayName(cfg.titleFont);
      var f = document.createElement('div');
      f.innerHTML =
        '<div class="rowline"><div class="lab">正文：' + esc(curFont) + '<div class="hint">默认用 iOS 系统字体；想换字体，去字体页按需下载（只存本机）。</div></div><button class="pill-btn ghost" id="go-fonts">选字体</button></div>' +
        '<div class="rowline"><div class="lab">标题：' + esc(curTitleFont) + '<div class="hint">标题另用一种字体，与正文区分。</div></div><button class="pill-btn ghost" id="go-fonts-title">选标题字体</button></div>';
      f.querySelector('#go-fonts').addEventListener('click', function () { openFontsFor('body'); });
      f.querySelector('#go-fonts-title').addEventListener('click', function () { openFontsFor('title'); });
      body.appendChild(f);
    } else if (id === 'para') {
      readSlider(body, '行距', 'lineHeight', 1.3, 2.2, 0.05,
        [{ label: '紧凑', value: 1.3 }, { label: '适中', value: 1.4 }, { label: '标准', value: 1.6 }, { label: '疏朗', value: 1.9 }]);
      readSlider(body, '段间距', 'paraSpace', 0, 32, 1,
        [{ label: '经典', value: 0 }, { label: '标准', value: 12 }, { label: '疏朗', value: 20 }]);
      readSlider(body, '字距', 'letterSpacing', -0.5, 3, 0.05, null);
      segRow(body, '对齐', [{ label: '两端对齐', value: 'justify' }, { label: '左对齐', value: 'left' }], cfg.align,
        function (v) { setRead({ align: v }); });
    } else if (id === 'screen') {
      readSlider(body, '左右边距', 'margin', 0, 80, 1,
        [{ label: '窄', value: 16 }, { label: '适中', value: 24 }, { label: '宽', value: 36 }]);
      readSlider(body, '上下边距', 'marginV', 0, 80, 1,
        [{ label: '窄', value: 8 }, { label: '适中', value: 16 }, { label: '宽', value: 32 }]);
      settingsSlider(body, '夜间亮度', 'nightBrightness', 0.35, 1, 0.01);
      var hint = document.createElement('div');
      hint.className = 'hint';
      hint.style.cssText = 'margin:4px 0 8px';
      hint.textContent = '夜间亮度：只暗正文，控件不受影响（文库8 默认 82%）。';
      body.appendChild(hint);
    } else if (id === 'theme') {
      var t = document.createElement('div');
      t.innerHTML =
        '<div class="swatches">' +
        [['light', 'sw-light', '浅色'], ['milk', 'sw-milk', '奶白'], ['parchment', 'sw-parchment', '羊皮纸'], ['sage', 'sw-sage', '浅苔'], ['dark', 'sw-dark', '夜读']].map(function (x) {
          return '<button class="swatch ' + x[1] + (resolveTheme() === x[0] ? ' on' : '') + '" data-t="' + x[0] + '" title="' + x[2] + '"></button>';
        }).join('') +
        '<button class="pill-btn ghost" id="night-btn">' + (settings.night ? '🌙 夜间开' : '🌙 夜间关') + '</button></div>' +
        '<div class="rowline"><div class="lab">跟随系统外观<div class="hint">开：浅色/深色跟随 iOS 系统；奶白/羊皮纸/浅苔仍手动选。</div></div><button class="toggle' + (settings.followSystem ? ' on' : '') + '" id="follow-toggle"></button></div>' +
        '<div class="rowline"><div class="lab">设为全部书籍默认</div><button class="toggle" id="apply-all-toggle"></button></div>';
      t.querySelectorAll('.swatch').forEach(function (sw) {
        sw.addEventListener('click', function () {
          settings.theme = sw.dataset.t; settings.night = false;
          saveSettings(); applyTheme(); applyReadSettings(); renderReadSettings();
        });
      });
      t.querySelector('#night-btn').addEventListener('click', function () {
        settings.night = !settings.night;
        saveSettings(); applyTheme(); applyReadSettings(); renderReadSettings();
      });
      t.querySelector('#follow-toggle').addEventListener('click', function () {
        settings.followSystem = !settings.followSystem;
        saveSettings(); applyTheme(); applyReadSettings(); renderReadSettings();
      });
      t.querySelector('#apply-all-toggle').addEventListener('click', function (e) {
        settings.defaultRead = Object.assign({}, readCfg());
        saveSettings();
        e.target.classList.add('on');
        toast('已设为全部书籍默认');
      });
      body.appendChild(t);
    } else if (id === 'turn') {
      segRow(body, '翻页方式', [{ label: '滑动翻页', value: 'paginated' }, { label: '上下滚动', value: 'scrolled' }], cfg.pageMode,
        function (v) { setRead({ pageMode: v }); });
      segRow(body, '翻页动效', [{ label: '滑动', value: 'slide' }, { label: '渐隐', value: 'fade' }, { label: '无动画', value: 'none' }], cfg.pageEffect || 'slide',
        function (v) { setRead({ pageEffect: v }); });
      segRow(body, '点按分区', [{ label: '标准', value: 'standard' }, { label: '两侧下一页', value: 'bothNext' }, { label: '右手', value: 'rightHand' }, { label: '左手', value: 'leftHand' }], settings.tapLayout,
        function (v) { settings.tapLayout = v; saveSettings(); renderReadSettings(); });
      var note = document.createElement('div');
      note.className = 'hint';
      note.style.cssText = 'margin:8px 0';
      note.textContent = '标准：左 28% 上一页、右 28% 下一页、中间呼出菜单；右手：右侧上方上一页、其余下一页；左手：左侧上方上一页、其余下一页。';
      body.appendChild(note);
    } else if (id === 'bookmark') {
      var b = reader.book;
      var add = document.createElement('div');
      add.className = 'rowline';
      add.innerHTML = '<div class="lab">书签<div class="hint">' + (b && b.bookmarks.length ? b.bookmarks.length + ' 个已保存，点一条跳过去。' : '还没有书签，点右上角的星星就能留一个。') + '</div></div><button class="pill-btn ghost" id="bm-add">加当前页书签</button>';
      add.querySelector('#bm-add').addEventListener('click', function () {
        toggleBookmark();
        renderReadSettings();
      });
      body.appendChild(add);
      if (b) {
        b.bookmarks.slice().reverse().forEach(function (bm) {
          var row = document.createElement('div');
          row.className = 'bm-row';
          var ch = b.chapters[bm.chapter] || {};
          row.innerHTML = '<div class="ex">' + esc(bm.excerpt || '') + '</div><div class="meta">' + esc(ch.title || '') + ' · ' + fmtDate(bm.time) + '</div>';
          row.addEventListener('click', function () { closeReaderOverlays(); jumpToBookmark(bm); });
          body.appendChild(row);
        });
      }
    }
  }
  function openFontsFor(target) {
    fontPickTarget = target;
    closeReaderOverlays();
    showView('fonts');
    renderFonts();
  }

  // 实时预览：只改样例文字样式，不重建面板
  function updateSample() {
    var cfg = readCfg();
    var sample = $('settings-sample');
    if (!sample) return;
    sample.style.fontSize = cfg.fontSize + 'pt';
    sample.style.lineHeight = String(cfg.lineHeight);
    sample.style.letterSpacing = (cfg.letterSpacing == null ? 0.1 : cfg.letterSpacing) + 'px';
    sample.style.fontWeight = String(cfg.fontWeight || 400);
    sample.style.fontFamily = fontFamilyCSS(cfg.fontFamily);
    var theme = readerTheme();
    sample.style.color = theme.fg; sample.style.background = theme.bg;
  }
  // 实时应用排版（滑杆拖动时）：EPUB 只重设主题不重定位，TXT 只重排不重建段落
  function applyReadSettingsLive() {
    if (!reader.book) return;
    if (reader.kind === 'epub' && reader.rendition) {
      applyEpubTheme();
    } else if (reader.kind === 'txt') {
      applyTxtLayout();
    }
    updateReaderChrome();
  }
  function applyReadSettings() {
    if (!reader.book) return;
    var cfg = readCfg();
    if (reader.kind === 'epub' && reader.rendition) {
      var cfi = reader.currentCfi;
      applyEpubTheme();
      if (cfi) reader.rendition.display(cfi).catch(function () { /* 忽略 */ });
    } else if (reader.kind === 'txt') {
      buildTxtPages();
      applyTxtLayout();
    }
    updateReaderChrome();
  }
  function fontDisplayName(id) {
    if (!window.FONTS_CATALOG) return id;
    var f = window.FONTS_CATALOG.fonts.find(function (x) { return x.id === id; });
    return f ? (f.nameZh || f.name) : id;
  }

  /* ================= 设置页 ================= */
  function renderSettings() {
    var el = $('settings-scroll');
    el.innerHTML =
      '<div class="sec-head"><div class="sh-code">01 / SHELF</div><div class="sh-title">书架</div><div class="sh-sub">视图、密度与动效</div></div><div class="sec">' +
      '<div class="srow"><div class="lab">立体书架<div class="sub">关掉后回到列表，顶栏切换按钮隐藏。</div></div><button class="toggle' + (settings.flowEnabled ? ' on' : '') + '" id="set-flow"></button></div>' +
      '<div class="srow"><div class="lab">书架视图<div class="sub">列表 / 书架+列表 / 书架+宫格 / 宫格。</div></div><button class="pill-btn ghost" id="set-view">' + ({ list: '列表', shelfList: '书架+列表', shelfGrid: '书架+宫格', grid: '宫格' })[settings.flowMode] + '</button></div>' +
      '<div class="srow"><div class="lab">宫格密度<div class="sub">每格宽度：小 92 / 中 140 / 大 196。</div></div><button class="pill-btn ghost" id="set-density">' + ({ s: '小', m: '中', l: '大' })[settings.gridDensity] + '</button></div>' +
      '<div class="srow"><div class="lab">触觉反馈<div class="sub">立体书架滑动、长按、加书签时的轻震。</div></div><button class="toggle' + (settings.haptics ? ' on' : '') + '" id="set-haptics"></button></div>' +
      '<div class="srow"><div class="lab">减弱动效<div class="sub">开后翻页、吸附、面板弹出都没有动画。</div></div><button class="toggle' + (settings.reduceMotion ? ' on' : '') + '" id="set-motion"></button></div>' +
      '<div class="srow"><div class="lab">排序</div><button class="pill-btn ghost" id="set-sort">' + ({ recent: '最近阅读', title: '按书名', added: '按导入时间' })[settings.sort] + '</button></div>' +
      '</div>' +
      '<div class="sec-head"><div class="sh-code">02 / APPEARANCE</div><div class="sh-title">外观</div><div class="sh-sub">跟随系统与夜间</div></div><div class="sec">' +
      '<div class="srow"><div class="lab">跟随系统外观</div><button class="toggle' + (settings.followSystem ? ' on' : '') + '" id="set-follow"></button></div>' +
      '<div class="srow"><div class="lab">夜间</div><button class="toggle' + (settings.night ? ' on' : '') + '" id="set-night"></button></div>' +
      '<div class="srow" id="set-font-row"><div class="lab">字体<div class="sub">默认系统字体；可按需下载开源字体。</div></div><span class="val">' + esc(fontDisplayName(readSettingsFor(null).fontFamily)) + '</span><span class="go">›</span></div>' +
      '</div>' +
      '<div class="sec-head"><div class="sh-code">03 / DATA</div><div class="sh-title">数据</div><div class="sh-sub">备份与导出</div></div><div class="sec">' +
      '<div class="srow"><div class="lab">导出备份<div class="sub">书架元数据 + 进度 + 书签，打成一个 JSON 文件。</div></div><button class="pill-btn ghost" id="set-export">导出</button></div>' +
      '</div>' +
      '<div class="sec-head"><div class="sh-code">04 / SOURCES</div><div class="sh-title">书源</div><div class="sh-sub">找书与书源管理</div></div><div class="sec">' +
      '<div class="srow"><div class="lab">找书<div class="sub">搜书、下载进本地书架；只出 EPUB 和 TXT，下载的书存本机。</div></div><button class="pill-btn ghost" id="set-find">打开</button></div>' +
      '<div id="settings-sources"></div>' +
      '<div class="srow"><div class="lab">导入书源<div class="sub">粘贴 Legado 书源 JSON，或从地址导入。</div></div><button class="pill-btn ghost" id="set-import-source">导入</button></div>' +
      '</div>' +
      '<div class="about">阅读 v1.3.0 · 纯本机，不联网、不上传、不设书本数量上限。<br>EPUB 与 TXT only；不做 PDF、听书、云同步。<br>书源只在搜书和下载时联网；不设账号、不同步、不统计。下载的 EPUB 原样保存，书内样式一个字节都不动。<br>书架与阅读界面设计参考 <a class="link" href="https://github.com/mikufoxxx/Wenku8_Flutter" target="_blank" rel="noopener">mikufoxxx/Wenku8_Flutter</a>（GPL-3.0）。书源规则格式兼容 <a class="link" href="https://github.com/Aminark/legado-ios" target="_blank" rel="noopener">Legado</a> 开源书源。</div>';
    function bindToggle(id, key, after) {
      el.querySelector(id).addEventListener('click', function (e) {
        settings[key] = !settings[key];
        e.target.classList.toggle('on', settings[key]);
        saveSettings(); applyTheme();
        if (after) after();
      });
    }
    bindToggle('#set-flow', 'flowEnabled', function () { if (!settings.flowEnabled) settings.flowMode = 'list'; renderShelf(); });
    bindToggle('#set-haptics', 'haptics');
    bindToggle('#set-motion', 'reduceMotion');
    bindToggle('#set-follow', 'followSystem');
    bindToggle('#set-night', 'night');
    el.querySelector('#set-sort').addEventListener('click', function () {
      var order = ['recent', 'title', 'added'];
      settings.sort = order[(order.indexOf(settings.sort) + 1) % 3];
      saveSettings(); sortBooks(); renderShelf(); renderSettings();
    });
    el.querySelector('#set-view').addEventListener('click', function () {
      var order = ['list', 'shelfList', 'shelfGrid', 'grid'];
      settings.flowMode = order[(order.indexOf(settings.flowMode) + 1) % 4];
      if (settings.flowMode !== 'list') settings.flowEnabled = true;
      saveSettings(); renderShelf(); renderSettings();
    });
    el.querySelector('#set-density').addEventListener('click', function () {
      var order = ['s', 'm', 'l'];
      settings.gridDensity = order[(order.indexOf(settings.gridDensity) + 1) % 3];
      saveSettings(); renderShelf(); renderSettings();
    });
    el.querySelector('#set-font-row').addEventListener('click', function () { showView('fonts'); renderFonts(); });
    el.querySelector('#set-export').addEventListener('click', exportBackup);
    el.querySelector('#set-find').addEventListener('click', function () { openSources(); });
    el.querySelector('#set-import-source').addEventListener('click', openSourceImport);
    renderSettingsSources();
  }

  /* ================= 书源管理（设置页内嵌） ================= */
  async function renderSettingsSources() {
    var box = $('settings-sources');
    if (!box || !window.ReaderSources) return;
    try { await ensureSourcesLoaded(); } catch (e) { box.innerHTML = ''; return; }
    var list = window.ReaderSources.getSources();
    var html = '';
    list.forEach(function (s) {
      html += '<div class="srow"><div class="lab">' + esc(s.bookSourceName) +
        '<div class="sub">' + esc([s.bookSourceGroup, s.note].filter(Boolean).join(' · ')) + '</div></div>' +
        (s._builtin ? '' : '<button class="pill-btn ghost" data-del="' + esc(s.id) + '">删除</button>') +
        '<button class="toggle' + (s.enabled ? ' on' : '') + '" data-toggle="' + esc(s.id) + '"></button></div>';
    });
    box.innerHTML = html;
    box.querySelectorAll('[data-toggle]').forEach(function (btn) {
      btn.addEventListener('click', async function () {
        var src = window.ReaderSources.findSource(btn.dataset.toggle);
        await window.ReaderSources.setEnabled(btn.dataset.toggle, !(src && src.enabled));
        renderSettingsSources();
      });
    });
    box.querySelectorAll('[data-del]').forEach(function (btn) {
      btn.addEventListener('click', function () {
        var id = btn.dataset.del;
        showModal('删除这个书源？', '只删书源设置，已下载的书不受影响。', [
          { label: '取消' },
          { label: '删除', danger: true, onClick: function () { window.ReaderSources.deleteSource(id).then(renderSettingsSources); } }
        ]);
      });
    });
  }

  /* ================= 字体页 ================= */
  function renderFonts() {
    var el = $('fonts-scroll');
    if (!window.FONTS_CATALOG) { el.innerHTML = '<div class="empty">字体目录加载失败</div>'; return; }
    var cfg = readCfg();
    var html = '<div class="about">默认用 iOS 系统字体。下面的开源字体（全部 SIL OFL 1.1）可按需下载到本机；中文按字重单个下，只提供 Regular；西文多为单文件可变字体。下载后在阅读设置里选字体即生效。</div>';
    html += '<div class="sec-head"><div class="sh-code">01 / FONTS</div><div class="sh-title">字体</div><div class="sh-sub">系统字体默认 · 开源字体按需下载，只存本机</div></div>';
    var curBody = cfg.fontFamily === 'system' ? '系统字体' : fontDisplayName(cfg.fontFamily);
    var curTitle = (cfg.titleFont || 'system') === 'system' ? '系统字体' : fontDisplayName(cfg.titleFont);
    html += '<div class="sec"><div class="font-cur srow"><div class="lab">正文字体<div class="sub">' + esc(curBody) + '</div></div><button class="pill-btn ghost" data-act="sys-body">恢复系统</button></div>' +
      '<div class="font-cur srow"><div class="lab">标题字体<div class="sub">' + esc(curTitle) + '</div></div><button class="pill-btn ghost" data-act="sys-title">恢复系统</button></div></div>';
    window.FONTS_CATALOG.fonts.forEach(function (f) {
      var files = f.lang === 'zh' ? f.files.filter(function (x) { return x.weight === 400; }) : f.files;
      html += '<div class="sec"><div class="font-item"><div class="fn">' + esc(f.nameZh || f.name) + ' <span style="font-weight:400;color:var(--sub);font-size:13px">' + esc(f.name) + '</span></div>' +
        '<div class="fz">' + (f.lang === 'zh' ? '中文' : '西文') + ' · ' + esc(f.style) + ' · OFL-1.1 · <a class="link" href="' + esc(f.licenseUrl) + '" target="_blank" rel="noopener">许可文本</a></div>' +
        '<div class="fnote">' + esc(f.note || '') + '</div>' +
        '<div class="fbtns" data-font="' + esc(f.id) + '">';
      files.forEach(function (file) {
        var key = fontKey(f.id, file.weight);
        var state = fontState[key];
        var label = (file.weight === 400 ? '常规' : file.weight) + ' · ' + fmtSize(file.bytes);
        if (state === 'ready') {
          html += '<button class="pill-btn" data-act="use" data-w="' + file.weight + '">使用</button>' +
            '<button class="pill-btn ghost" data-act="title" data-w="' + file.weight + '">标题</button>' +
            '<button class="pill-btn ghost" data-act="del" data-w="' + file.weight + '">删除</button>';
        } else if (state === 'downloading') {
          html += '<button class="pill-btn" disabled>下载中…</button>';
        } else if (file.format === 'zip') {
          html += '<button class="pill-btn" disabled>zip 包暂不支持下载</button>';
        } else {
          html += '<button class="pill-btn" data-act="dl" data-w="' + file.weight + '"' + (f.webDownloadable ? '' : ' title="GitHub 直链在网页里会被跨域拦"') + '>下载 ' + label + '</button>';
        }
      });
      if (!f.webDownloadable) html += '<span style="font-size:12px;color:var(--sub)">GitHub 直链在网页里打不开（无跨域头），jsDelivr 镜像已核实无此文件，先用其他字体。</span>';
      if (cfg.fontFamily === f.id) html += '<span style="font-size:13px;color:var(--accent)">正在使用</span>';
      if (cfg.titleFont === f.id) html += '<span style="font-size:13px;color:var(--accent)">用作标题</span>';
      html += '</div></div></div>';
    });
    el.innerHTML = html;
    el.querySelectorAll('.font-cur button').forEach(function (btn) {
      btn.addEventListener('click', function () {
        var target = btn.dataset.act === 'sys-body' ? 'fontFamily' : 'titleFont';
        if (reader.book) {
          if (!reader.book.read) reader.book.read = {};
          reader.book.read[target] = 'system';
          saveBookMeta(reader.book);
          applyReadSettings();
        }
        settings.defaultRead[target] = 'system';
        saveSettings();
        renderFonts();
      });
    });
    el.querySelectorAll('.fbtns').forEach(function (wrap) {
      var font = window.FONTS_CATALOG.fonts.find(function (x) { return x.id === wrap.dataset.font; });
      wrap.querySelectorAll('button[data-act]').forEach(function (btn) {
        btn.addEventListener('click', function () {
          var file = font.files.find(function (x) { return String(x.weight) === btn.dataset.w; });
          if (btn.dataset.act === 'dl') downloadFont(font, file);
          else if (btn.dataset.act === 'del') deleteFont(font, file);
          else if (btn.dataset.act === 'use') {
            if (reader.book) {
              if (!reader.book.read) reader.book.read = {};
              reader.book.read.fontFamily = font.id;
              saveBookMeta(reader.book);
              applyReadSettings();
            }
            settings.defaultRead.fontFamily = font.id;
            saveSettings();
            toast('已切换为' + font.nameZh);
            renderFonts();
          } else if (btn.dataset.act === 'title') {
            if (reader.book) {
              if (!reader.book.read) reader.book.read = {};
              reader.book.read.titleFont = font.id;
              saveBookMeta(reader.book);
              applyReadSettings();
            }
            settings.defaultRead.titleFont = font.id;
            saveSettings();
            toast('标题已切换为' + font.nameZh);
            renderFonts();
          }
        });
      });
    });
  }

  /* ================= 找书（书源） ================= */
  var srcState = { keyword: '', sourceId: 'all', results: [], searching: false, loaded: false };
  async function ensureSourcesLoaded() {
    if (srcState.loaded) return;
    if (!window.ReaderSources) throw new Error('书源引擎未加载');
    await window.ReaderSources.loadSources();
    srcState.loaded = true;
  }
  function enabledSources() {
    return window.ReaderSources.getSources().filter(function (s) { return s.enabled; });
  }
  async function openSources() {
    try { await ensureSourcesLoaded(); } catch (e) { toast('书源加载失败：' + e.message); return; }
    showView('sources');
    renderSourceChips();
    renderSourceResults();
  }
  function renderSourceChips() {
    var el = $('sources-chips');
    var list = enabledSources();
    var html = '<button class="src-chip' + (srcState.sourceId === 'all' ? ' on' : '') + '" data-id="all">全部</button>';
    list.forEach(function (s) {
      html += '<button class="src-chip' + (srcState.sourceId === s.id ? ' on' : '') + '" data-id="' + esc(s.id) + '">' + esc(s.bookSourceName) + '</button>';
    });
    el.innerHTML = html;
    el.querySelectorAll('.src-chip').forEach(function (btn) {
      btn.addEventListener('click', function () {
        srcState.sourceId = btn.dataset.id;
        renderSourceChips();
        if (srcState.keyword.trim()) runSourceSearch();
      });
    });
  }
  async function runSourceSearch() {
    var key = $('sources-input').value.trim();
    if (!key) { toast('先输入书名或作者'); return; }
    srcState.keyword = key;
    srcState.searching = true;
    renderSourceStatus('正在搜索…');
    renderSourceResults();
    var ids = srcState.sourceId === 'all' ? null : [srcState.sourceId];
    var out;
    try {
      out = await window.ReaderSources.searchAll(key, ids);
    } catch (e) {
      srcState.searching = false;
      renderSourceStatus('搜索失败：' + (e.message || '未知错误'), true);
      return;
    }
    srcState.searching = false;
    srcState.results = out;
    renderSourceStatus('');
    renderSourceResults();
  }
  function renderSourceStatus(text, isErr) {
    var el = $('sources-status');
    if (!text) { el.innerHTML = ''; return; }
    el.innerHTML = isErr ? '<span class="err">' + esc(text) + '</span>' : esc(text);
  }
  function renderSourceResults() {
    var el = $('sources-results');
    var out = srcState.results || [];
    if (srcState.searching) { el.innerHTML = '<div class="empty">正在搜索…</div>'; return; }
    if (!srcState.keyword) {
      el.innerHTML = '<div class="empty">输入书名或作者，点搜索。<br>只出 EPUB 和 TXT；下到的书直接进本地书架，离线可读。</div>';
      return;
    }
    var html = '';
    var total = 0;
    out.forEach(function (group, gi) {
      var items = group.items || [];
      total += items.length;
      if (group.error) {
        html += '<div class="src-status"><span class="err">' + esc(group.source.bookSourceName) + '：' + esc(group.error) + '</span></div>';
      }
      items.forEach(function (it, i) {
        html += '<div class="src-row" data-g="' + gi + '" data-i="' + i + '">' +
          '<div class="cover">' + (it.coverUrl ? '<img alt="" src="' + esc(it.coverUrl) + '">' : '<div class="ct" style="background:' + coverColor(it.title) + '">' + esc(shortTitle(it.title)) + '</div>') + '</div>' +
          '<div class="info"><div class="title">' + esc(it.title) + '</div>' +
          '<div class="author">' + esc(it.author || '未知作者') + '</div>' +
          (it.intro ? '<div class="meta">' + esc(it.intro.slice(0, 80)) + '</div>' : '') +
          '<div class="src">' + esc(it.sourceName) + (it.format ? ' · ' + it.format.toUpperCase() : '') + '</div></div></div>';
      });
    });
    if (!total) {
      html += '<div class="empty">没搜到这本书，换个书名或作者试试</div>';
    }
    el.innerHTML = html;
    el.querySelectorAll('.src-row').forEach(function (row) {
      row.addEventListener('click', function () {
        var g = out[parseInt(row.dataset.g, 10)];
        var it = g.items[parseInt(row.dataset.i, 10)];
        openSourceDetail(g.source, it);
      });
    });
  }
  function openSourceDetail(source, item) {
    var isFile = window.ReaderSources.isSupportedFileUrl(item.bookUrl);
    var body = '<div class="left">作者：' + esc(item.author || '未知作者') +
      (item.intro ? '<br>简介：' + esc(item.intro.slice(0, 200)) : '') +
      '<br>来源：' + esc(source.bookSourceName) +
      (isFile ? '<br>格式：' + (item.format || 'EPUB/TXT') + '（直接下载，原样保存）' : '<br>下载方式：按章节拼成 TXT 存入书架') + '</div>';
    showModal(item.title, body, [
      { label: '取消' },
      { label: isFile ? '下载' : '下载（拼成 TXT）', primary: true, onClick: function () { downloadSourceBook(source, item); } }
    ]);
  }
  async function downloadSourceBook(source, item) {
    showImportBar(true, '正在准备下载…', 0);
    try {
      var dl = await window.ReaderSources.downloadBook(source, item, function (frac, text) {
        showImportBar(true, text, frac);
      });
      showImportBar(true, '正在导入《' + item.title + '》…', 1);
      var type = dl.format === 'epub' ? 'application/epub+zip' : 'text/plain';
      var file = new File([dl.buffer], dl.filename, { type: type });
      var book = await importOne(file);
      showImportBar(false);
      sortBooks(); renderShelf();
      if (book === 'dup') { toast('《' + item.title + '》已在书架中'); return; }
      toast('已下载《' + book.title + '》' + (dl.assembled ? '（' + dl.chapters + ' 章拼成 TXT）' : ''));
      showView('shelf');
      openBook(book);
    } catch (e) {
      showImportBar(false);
      toast('下载失败：' + (e.message || '未知错误'), 3500);
    }
  }
  function openSourceImport() {
    $('source-import-text').value = '';
    $('source-import-url').value = '';
    $('source-import-err').textContent = '';
    showOverlay('source-import-scrim');
    showOverlay('source-import-sheet');
  }
  function closeSourceImport() {
    hideOverlay('source-import-scrim');
    hideOverlay('source-import-sheet');
  }
  function afterSourceImport(r, errEl) {
    var msg = '';
    if (r.errors.length) msg += '失败：' + r.errors.join('\n');
    if (r.warnings.length) msg += (msg ? '\n' : '') + r.warnings.join('\n');
    return msg;
  }
  async function finishSourceImport(r) {
    var errEl = $('source-import-err');
    if (!r.ok) { errEl.textContent = r.errors.join('\n'); return; }
    var added = await window.ReaderSources.addSources(r.sources);
    var msg = '';
    if (added.added.length) msg += '已导入：' + added.added.join('、');
    if (added.skipped.length) msg += (msg ? '\n' : '') + '已存在，跳过：' + added.skipped.join('、');
    msg += (msg ? '\n' : '') + afterSourceImport(r, errEl);
    errEl.textContent = msg;
    if (added.added.length) {
      toast('已导入 ' + added.added.length + ' 个书源');
      renderSettingsSources();
      setTimeout(closeSourceImport, 700);
    }
  }
  async function doSourceImportFromText() {
    var text = $('source-import-text').value.trim();
    var errEl = $('source-import-err');
    if (!text) { errEl.textContent = '先粘贴书源 JSON'; return; }
    var r = window.ReaderSources.importSourcesJson(text);
    await finishSourceImport(r);
  }
  async function doSourceImportFromUrl() {
    var url = $('source-import-url').value.trim();
    var errEl = $('source-import-err');
    if (!url) { errEl.textContent = '先填书源 JSON 地址'; return; }
    errEl.textContent = '正在拉取…';
    try {
      var r = await window.ReaderSources.importFromUrl(url);
      await finishSourceImport(r);
    } catch (e) {
      errEl.textContent = '拉取失败：' + (e.message || '网络不通或该地址不允许跨域访问');
    }
  }

  /* ================= 备份导出 ================= */
  function exportBackup() {
    var data = {
      app: '阅读', version: 1, exportedAt: new Date().toISOString(),
      settings: settings,
      books: books.map(function (b) {
        return {
          title: b.title, author: b.author, format: b.format, fileName: b.fileName,
          size: b.size, addedAt: b.addedAt, lastReadAt: b.lastReadAt, progress: b.progress,
          finished: b.finished, chapters: b.chapters, position: b.position,
          bookmarks: b.bookmarks, read: b.read || null
        };
      })
    };
    var blob = new Blob([JSON.stringify(data, null, 2)], { type: 'application/json' });
    var a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    var d = new Date();
    a.download = '阅读备份-' + d.getFullYear() + String(d.getMonth() + 1).padStart(2, '0') + String(d.getDate()).padStart(2, '0') + '.json';
    document.body.appendChild(a); a.click();
    setTimeout(function () { URL.revokeObjectURL(a.href); a.remove(); }, 1000);
    toast('备份已导出');
  }

  /* ================= 初始化 ================= */
  function waitCapReady() {
    if (window.__readerCapReady) return Promise.resolve(); // 模块已执行完（事件在 init 前就发了）
    return new Promise(function (resolve) {
      var done = false;
      function fin() { if (!done) { done = true; resolve(); } }
      window.addEventListener('readercap-ready', fin);
      setTimeout(fin, 1500); // 最多等 1.5 秒，不阻塞启动
    });
  }
  async function init() {
    await openDB();
    await waitCapReady();
    await fsInit();
    await loadSettings();
    applyTheme();
    if (window.matchMedia) {
      window.matchMedia('(prefers-color-scheme: dark)').addEventListener('change', applyTheme);
    }
    await loadBooks();
    await loadDownloadedFonts();
    renderShelf();
    // 默认是书架模式且有书且未自检过：首次渲染后跑一次流畅度自检
    if (settings.flowEnabled && (settings.flowMode === 'shelfList' || settings.flowMode === 'shelfGrid') && filteredBooks().length > 0) flowPerfCheck();
    initFlowGestures();
    initTapZones();
    // “用阅读打开”：接住冷启动时已到的 URL（cap-plugins.js 存在 window.__readerOpenUrl），
    // 并用 getLaunchUrl 再兜底查一次；之后到达的走 reader-open-url 事件。
    window.addEventListener('reader-open-url', function (e) { handleOpenUrl(e.detail); });
    if (window.__readerOpenUrl) { var _openUrl = window.__readerOpenUrl; window.__readerOpenUrl = null; handleOpenUrl(_openUrl); }
    try {
      var _rc = cap();
      if (_rc && _rc.isNative && _rc.App && _rc.App.getLaunchUrl) {
        var _lu = await _rc.App.getLaunchUrl();
        if (_lu && _lu.url) handleOpenUrl(_lu.url);
      }
    } catch (e) { /* 兜底失败就算了，appUrlOpen 是主路 */ }
    // 注册 Service Worker（离线可用），失败不阻塞
    // 注意：init 在 DOMContentLoaded 后才跑到这里，load 事件可能已经触发过，
    // 所以 readyState 已是 complete 时直接注册，不要只等 load（v1 首屏从不注册就是这个原因）
    if ('serviceWorker' in navigator) {
      var regSW = function () {
        navigator.serviceWorker.register('sw.js').catch(function (err) { console.warn('[阅读] SW 注册失败:', err); });
      };
      if (document.readyState === 'complete') regSW();
      else window.addEventListener('load', regSW);
    }
    if (typeof window.JSZip === 'undefined') console.warn('[阅读] JSZip 未加载，EPUB 解析将不可用');
    if (typeof window.ePub === 'undefined') console.warn('[阅读] epub.js 未加载，EPUB 解析将不可用');
    // 事件绑定
    $('btn-import').addEventListener('click', triggerImport);
    $('btn-find').addEventListener('click', openSources);
    $('btn-sources-back').addEventListener('click', function () { showView('shelf'); renderShelf(); });
    $('btn-sources-search').addEventListener('click', runSourceSearch);
    $('sources-input').addEventListener('keydown', function (e) { if (e.key === 'Enter') runSourceSearch(); });
    $('sources-input').addEventListener('input', debounce(function (e) {
      if (e.target.value.trim()) runSourceSearch();
    }, 600));
    $('btn-source-manage').addEventListener('click', function () { renderSettings(); showView('settings'); });
    $('source-import-scrim').addEventListener('click', closeSourceImport);
    $('btn-source-import-cancel').addEventListener('click', closeSourceImport);
    $('btn-source-import-text').addEventListener('click', doSourceImportFromText);
    $('btn-source-import-url').addEventListener('click', doSourceImportFromUrl);
    $('file-input').addEventListener('change', function (e) {
      importFiles(e.target.files);
      e.target.value = '';
    });
    $('btn-settings').addEventListener('click', function () { renderSettings(); showView('settings'); });
    $('btn-settings-back').addEventListener('click', function () { showView('shelf'); renderShelf(); });
    $('btn-fonts-back').addEventListener('click', function () {
      if (reader.book) { showView('reader'); }
      else { renderSettings(); showView('settings'); }
    });
    $('btn-view-toggle').addEventListener('click', async function () {
      if (!settings.flowEnabled) return;
      var order = ['list', 'shelfList', 'shelfGrid', 'grid'];
      settings.flowMode = order[(order.indexOf(settings.flowMode) + 1) % 4];
      await saveSettings();
      renderShelf();
      if ((settings.flowMode === 'shelfList' || settings.flowMode === 'shelfGrid') && filteredBooks().length > 0) flowPerfCheck();
    });
    $('flow-prev').addEventListener('click', function (e) { e.stopPropagation(); flowAnimateTo(flow.pos - 1); });
    $('flow-next').addEventListener('click', function (e) { e.stopPropagation(); flowAnimateTo(flow.pos + 1); });
    $('flow-info').addEventListener('click', function (e) {
      if (e.target.closest('button')) return;
      var b = flow.list[flow.index];
      if (b) openBook(b);
    });
    $('flow-book-title').addEventListener('click', function (e) {
      e.stopPropagation(); // 点书名看详情，不直接打开
      var b = flow.list[flow.index];
      if (b) showBookDetail(b);
    });
    $('masthead').querySelector('.mh-title').addEventListener('click', function () {
      // 点大标题切排序（与设置里同步）
      var order = ['recent', 'title', 'added'];
      settings.sort = order[(order.indexOf(settings.sort) + 1) % 3];
      saveSettings(); sortBooks(); renderShelf();
      toast('排序：' + ({ recent: '最近阅读', title: '按书名', added: '按导入时间' })[settings.sort]);
    });
    $('shelf-title').addEventListener('click', function () {
      // 长按标题改排序在设置里；点标题切排序（与设置里同步）
      var order = ['recent', 'title', 'added'];
      settings.sort = order[(order.indexOf(settings.sort) + 1) % 3];
      saveSettings(); sortBooks(); renderShelf();
      toast('排序：' + ({ recent: '最近阅读', title: '按书名', added: '按导入时间' })[settings.sort]);
    });
    $('search-input').addEventListener('input', debounce(function (e) {
      shelfFilter = e.target.value;
      renderShelf();
    }, 200));
    $('btn-back').addEventListener('click', closeReader);
    $('btn-bookmark').addEventListener('click', toggleBookmark);
    $('btn-bookmark').addEventListener('contextmenu', function (e) { e.preventDefault(); openBookmarks(); });
    $('btn-toc').addEventListener('click', openToc);
    $('toc-scrim').addEventListener('click', closeReaderOverlays);
    $('toc-search').addEventListener('input', debounce(function (e) { renderTocList(e.target.value); }, 200));
    $('btn-read-settings').addEventListener('click', openReadSettings);
    $('sheet-scrim').addEventListener('click', closeReaderOverlays);
    $('bm-scrim').addEventListener('click', closeReaderOverlays);
    $('btn-reset-read').addEventListener('click', function () {
      if (reader.book) {
        reader.book.read = JSON.parse(JSON.stringify(DEFAULT_READ));
        saveBookMeta(reader.book);
        applyReadSettings();
        renderReadSettings();
        toast('已恢复默认');
      }
    });
    var progTipTimer = null;
    $('reader-progress').addEventListener('input', debounce(function (e) {
      var pct = parseInt(e.target.value, 10) / 1000;
      // 进度拖动浮窗（微信读书式）：章节名 · N%，1.2 秒后隐藏
      var tip = $('prog-tip');
      var ch = reader.book && reader.book.chapters[reader.chapterIndex];
      tip.textContent = (ch ? ch.title + ' · ' : '') + Math.round(pct * 100) + '%';
      tip.classList.remove('hidden');
      clearTimeout(progTipTimer);
      progTipTimer = setTimeout(function () { tip.classList.add('hidden'); }, 1200);
      if (reader.kind === 'epub' && reader.rendition && reader.locationsReady) {
        try {
          var cfi = reader.epubBook.locations.cfiFromPercentage(pct);
          reader.rendition.display(cfi);
        } catch (err) { /* 忽略 */ }
      } else if (reader.kind === 'txt') {
        txtGoPage(Math.round(pct * (reader.txtPageCount - 1)));
      }
    }, 150));
    $('reader-progress').addEventListener('change', function () { $('prog-tip').classList.add('hidden'); });
    document.addEventListener('visibilitychange', function () {
      if (document.visibilityState === 'hidden') saveProgress();
    });
    window.addEventListener('pagehide', saveProgress);
    window.addEventListener('resize', debounce(function () {
      if (reader.book && reader.kind === 'txt') applyTxtLayout();
      if (settings.flowEnabled && (settings.flowMode === 'shelfList' || settings.flowMode === 'shelfGrid') && flow.list.length) {
        flow.geo = flowGeo();
        $('shelf-flow').style.height = flow.geo.rowHeight + 'px';
        layoutFlow(false);
      }
    }, 200));
    // 对外暴露（供本机验证脚本调用）
    window.Reader = {
      version: '1.3.0',
      books: function () { return books; },
      settings: function () { return settings; },
      openBook: openBook,
      importFiles: importFiles,
      importOne: importOne,
      handleOpenUrl: handleOpenUrl,
      deleteBook: deleteBook,
      renameBook: renameBook,
      parseTxt: parseTxt,
      parseEpub: parseEpub,
      decodeTxt: decodeTxt,
      isChapterLine: isChapterLine,
      sources: {
        open: openSources,
        searchAll: function (key, ids) { return window.ReaderSources.searchAll(key, ids); },
        getSources: function () { return window.ReaderSources.getSources(); },
        importJson: function (text) { return window.ReaderSources.importSourcesJson(text); },
        addSources: function (list) { return window.ReaderSources.addSources(list); },
        setEnabled: function (id, on) { return window.ReaderSources.setEnabled(id, on); },
        deleteSource: function (id) { return window.ReaderSources.deleteSource(id); },
        downloadBook: function (source, item, onProgress) { return window.ReaderSources.downloadBook(source, item, onProgress); }
      }
    };
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init);
  else init();
})();
