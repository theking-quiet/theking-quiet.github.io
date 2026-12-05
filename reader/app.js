/* 阅读 · app.js —— 本地阅读器 v1（iOS 第一版）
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
  var DEFAULT_READ = { fontSize: 18, lineHeight: 1.6, margin: 24, align: 'justify', pageMode: 'paginated', fontFamily: 'system' };
  var DEFAULT_SETTINGS = {
    sort: 'recent', flowEnabled: true, flowMode: 'list',
    haptics: true, reduceMotion: false, followSystem: true, night: false, theme: 'light',
    defaultRead: DEFAULT_READ, flowCheckDone: false, flowCheckFailed: false
  };
  var settings = JSON.parse(JSON.stringify(DEFAULT_SETTINGS));
  async function loadSettings() {
    var s = await kvGet('settings', null);
    if (s) settings = Object.assign(JSON.parse(JSON.stringify(DEFAULT_SETTINGS)), s,
      { defaultRead: Object.assign({}, DEFAULT_READ, (s.defaultRead || {})) });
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
    return settings.theme; // eye / paper 由用户手动选
  }
  function applyTheme() {
    var t = resolveTheme();
    document.documentElement.setAttribute('data-theme', t);
    var meta = document.querySelector('meta[name="theme-color"]');
    if (meta) meta.setAttribute('content', t === 'dark' ? '#000000' : t === 'eye' ? '#E8F0E4' : t === 'paper' ? '#F5EFE0' : '#F7F7F5');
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
  function showBookDetail(book) {
    showModal(book.title,
      '<div class="left">作者：' + esc(book.author) + '<br>格式：' + book.format.toUpperCase() +
      '<br>大小：' + fmtSize(book.size) + '<br>导入时间：' + fmtDate(book.addedAt) +
      '<br>总章节：' + book.chapters.length + ' 章</div>',
      [{ label: '知道了', primary: true }]);
  }
  function confirmDelete(book) {
    showModal('删除《' + book.title + '》？', '本地文件与阅读进度会一起删除。', [
      { label: '取消' },
      { label: '删除', danger: true, onClick: function () { deleteBook(book); } }
    ]);
  }

  /* ================= 书架 ================= */
  var shelfFilter = '', listRendered = 0, LIST_PAGE = 40;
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
  function coverHTML(book, cls) {
    if (book.cover) return '<img alt="" src="' + book.cover + '">';
    return '<div class="ct" style="background:' + coverColor(book.title) + '">' + esc(shortTitle(book.title)) + '</div>';
  }
  function renderShelf() {
    var list = filteredBooks();
    var empty = $('shelf-empty');
    $('search-wrap').classList.toggle('hidden', books.length <= 10);
    var isFlow = settings.flowEnabled && settings.flowMode === 'flow' && list.length > 0;
    $('shelf-list').classList.toggle('hidden', isFlow);
    $('shelf-flow').classList.toggle('hidden', !isFlow);
    $('btn-view-toggle').style.visibility = settings.flowEnabled ? 'visible' : 'hidden';
    $('view-toggle-glyph').textContent = isFlow ? '☰' : '▦';
    empty.classList.toggle('hidden', !(list.length === 0));
    if (list.length === 0) {
      empty.textContent = shelfFilter.trim() ? '没找到这本书，换个书名或作者试试' : '书架还是空的，点右上角 ＋ 导入第一本书吧';
    }
    if (isFlow) { renderFlow(list); return; }
    listRendered = 0;
    var container = $('shelf-list');
    container.innerHTML = '';
    renderListMore(list);
    container.onscroll = function () {
      if (container.scrollTop + container.clientHeight > container.scrollHeight - 400) renderListMore(list);
    };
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
          '<div class="swipe-actions"><button class="rename">重命名</button><button class="del">删除</button></div>';
        row.querySelector('.rename').addEventListener('click', function (e) { e.stopPropagation(); promptRename(book); });
        row.querySelector('.del').addEventListener('click', function (e) { e.stopPropagation(); confirmDelete(book); });
        attachRowGestures(row, book);
        container.appendChild(row);
      })(list[i]);
    }
    listRendered = end;
  }
  function attachRowGestures(row, book) {
    var startX = 0, startY = 0, startT = 0, swiped = false, longTimer = null;
    row.addEventListener('pointerdown', function (e) {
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
      var dt = Date.now() - startT;
      var dx = e.clientX - startX, dy = e.clientY - startY;
      if (swiped) return;
      if (Math.abs(dx) < 10 && Math.abs(dy) < 10 && dt < 400) openBook(book);
    });
    row.addEventListener('pointercancel', function () { clearTimeout(longTimer); });
  }

  /* ---------- 立体书架 Cover Flow ---------- */
  var flow = { list: [], index: 0, pos: 0, dragging: false, startX: 0, lastX: 0, lastT: 0, vel: 0, raf: 0, nodes: [] };
  function flowOffset(i, center, n) {
    var d = i - center;
    if (n > 1) {
      if (d > n / 2) d -= n;
      if (d < -n / 2) d += n;
    }
    return d;
  }
  function renderFlow(list) {
    flow.list = list;
    if (flow.index >= list.length) flow.index = 0;
    flow.pos = flow.index;
    var track = $('flow-track');
    track.innerHTML = '';
    flow.nodes = [];
    for (var k = 0; k < 7; k++) {
      var node = document.createElement('div');
      node.className = 'flow-cover';
      track.appendChild(node);
      flow.nodes.push(node);
    }
    layoutFlow(false);
    updateFlowTitle();
  }
  function layoutFlow(animate) {
    var list = flow.list, n = list.length;
    if (!n) return;
    var center = Math.round(flow.pos) % n;
    if (center < 0) center += n;
    var scales = [1, 0.82, 0.68, 0.55], rots = [0, 28, 40, 48], ops = [1, 0.85, 0.65, 0.4];
    var used = 0;
    for (var off = -3; off <= 3; off++) {
      var idx = (center + off + n * 10) % n;
      var book = list[idx];
      var node = flow.nodes[used++];
      var a = Math.abs(off);
      var frac = flow.pos - Math.round(flow.pos);
      // 拖动中的连续位移：按浮点位置插值
      var x = off * 150 - frac * 150;
      var scale = scales[Math.min(3, a)], rot = rots[Math.min(3, a)] * (off === 0 ? 0 : (off < 0 ? -1 : 1)), op = ops[Math.min(3, a)];
      if (a === 3) { scale = 0.55; op = 0.4; }
      if (n < 3 && a >= n) { node.style.opacity = '0'; node.style.pointerEvents = 'none'; continue; }
      node.style.opacity = String(op);
      node.style.pointerEvents = off === 0 ? 'auto' : 'none';
      node.style.transform = 'translateX(' + x + 'px) scale(' + scale + ') rotateY(' + rot + 'deg)';
      node.style.zIndex = String(10 - a);
      var key = book.id;
      if (node.dataset.book !== key) {
        node.dataset.book = key;
        node.innerHTML = coverHTML(book);
      }
    }
    updateFlowTitle();
  }
  function updateFlowTitle() {
    var list = flow.list;
    if (!list.length) return;
    var idx = ((Math.round(flow.pos) % list.length) + list.length) % list.length;
    var book = list[idx];
    $('flow-book-title').textContent = book.title;
    $('flow-book-sub').textContent = (book.author || '未知作者') + ' · ' + Math.round(book.progress * 100) + '%';
    $('flow-book-bar').style.width = Math.round(book.progress * 100) + '%';
  }
  function flowGoTo(idx, animate) {
    var n = flow.list.length;
    if (!n) return;
    flow.index = ((idx % n) + n) % n;
    flow.pos = flow.index;
    layoutFlow(animate);
    if (settings.haptics && navigator.vibrate) navigator.vibrate(8);
  }
  function flowAnimateTo(target, done) {
    cancelAnimationFrame(flow.raf);
    var start = flow.pos, t0 = performance.now(), dur = settings.reduceMotion ? 0 : 250;
    // 最短循环距离
    var n = flow.list.length, d = target - start;
    if (n > 1) {
      var wrapped = ((d % n) + n) % n;
      if (wrapped > n / 2) wrapped -= n;
      d = wrapped;
    }
    if (dur === 0) { flow.pos = target; flow.index = ((Math.round(target) % n) + n) % n; layoutFlow(false); if (done) done(); return; }
    function step(t) {
      var p = clamp((t - t0) / dur, 0, 1);
      var e = 1 - Math.pow(1 - p, 3);
      flow.pos = start + d * e;
      layoutFlow(false);
      if (p < 1) flow.raf = requestAnimationFrame(step);
      else { flow.pos = target; flow.index = ((Math.round(target) % n) + n) % n; layoutFlow(false); if (done) done(); }
    }
    flow.raf = requestAnimationFrame(step);
  }
  function initFlowGestures() {
    var el = $('shelf-flow');
    el.addEventListener('pointerdown', function (e) {
      flow.dragging = true; flow.startX = e.clientX; flow.lastX = e.clientX; flow.lastT = performance.now(); flow.vel = 0;
      cancelAnimationFrame(flow.raf);
      el.setPointerCapture(e.pointerId);
    });
    el.addEventListener('pointermove', function (e) {
      if (!flow.dragging) return;
      var dx = e.clientX - flow.lastX;
      var now = performance.now();
      if (now - flow.lastT > 0) flow.vel = dx / (now - flow.lastT) * 1000; // pt/s
      flow.lastX = e.clientX; flow.lastT = now;
      flow.pos -= dx / 150;
      layoutFlow(false);
    });
    el.addEventListener('pointerup', function (e) {
      if (!flow.dragging) return;
      flow.dragging = false;
      var moved = Math.abs(e.clientX - flow.startX);
      if (moved < 10 && performance.now() - flow.lastT < 500) {
        // 点按：点居中封面进书，点非居中先居中
        var rect = el.getBoundingClientRect();
        var relX = (e.clientX - rect.left) / rect.width;
        if (relX >= 0.35 && relX <= 0.65) { var b = flow.list[flow.index]; if (b) openBook(b); }
        else if (relX < 0.35) flowAnimateTo(flow.index - 1);
        else flowAnimateTo(flow.index + 1);
        return;
      }
      // 惯性：初速度取松手瞬间手指速度，最多滑过 5 本
      var v = flow.vel, steps = clamp(Math.round(Math.abs(v) / 400), 0, 5) * (v > 0 ? -1 : 1);
      var target = Math.round(flow.pos) + steps;
      flowAnimateTo(target, function () {
        if (settings.haptics && navigator.vibrate) navigator.vibrate(8);
      });
    });
    el.addEventListener('pointercancel', function () { flow.dragging = false; flowAnimateTo(Math.round(flow.pos)); });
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
  var THEMES = {
    light: { bg: '#F7F7F5', fg: '#1A1A1A', sub: '#8A8A8E' },
    dark: { bg: '#000000', fg: '#E5E5E5', sub: '#98989D' },
    eye: { bg: '#E8F0E4', fg: '#2A332A', sub: '#6B7A6B' },
    paper: { bg: '#F5EFE0', fg: '#3A3226', sub: '#8A7D63' }
  };

  function showView(name) {
    ['shelf', 'reader', 'settings', 'fonts'].forEach(function (v) {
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
    var theme = THEMES[resolveTheme()];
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
    var theme = THEMES[resolveTheme()];
    var ff = fontFamilyCSS(cfg.fontFamily);
    r.themes.register('reader', {
      'body': {
        'color': theme.fg + ' !important',
        'background': theme.bg + ' !important',
        'font-family': ff + ' !important',
        'font-size': cfg.fontSize + 'pt !important',
        'line-height': cfg.lineHeight + ' !important',
        'padding-left': cfg.margin + 'px !important',
        'padding-right': cfg.margin + 'px !important',
        'text-align': cfg.align === 'justify' ? 'justify' : 'left'
      },
      'p': {
        'text-indent': '2em', 'margin': '0 0 12px 0',
        // 书内 CSS（如古登堡 pgepub.css）会给 p 单独设行高，body 继承被覆盖；
        // 段落必须自己带 !important 行高/字号，行距切换才生效
        'line-height': cfg.lineHeight + ' !important',
        'font-size': cfg.fontSize + 'pt !important',
        'font-family': ff + ' !important',
        'color': theme.fg + ' !important'
      },
      'li, blockquote, dd, dt': { 'line-height': cfg.lineHeight + ' !important' },
      'h1,h2,h3': { 'color': theme.fg + ' !important' },
      'a': { 'color': '#1DB954 !important' }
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
        var frac = e.clientX / w;
        handleTap(frac);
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
    $('bookmark-glyph').style.color = has ? '#1DB954' : '';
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
    var theme = THEMES[resolveTheme()];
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
      lines.forEach(function (line) {
        if (!line.trim()) return;
        var p = document.createElement('p');
        p.textContent = line.trim();
        if (/^(第|Chapter|楔子|序章|终章|后记|番外)/.test(line.trim())) p.className = 'no-indent';
        sec.appendChild(p);
      });
      container.appendChild(sec);
    });
  }
  function applyTxtLayout() {
    var cfg = readCfg();
    var theme = THEMES[resolveTheme()];
    var view = $('txt-view');
    var ff = fontFamilyCSS(cfg.fontFamily);
    view.style.background = theme.bg; view.style.color = theme.fg;
    var pages = $('txt-pages');
    pages.style.fontFamily = ff;
    pages.style.fontSize = cfg.fontSize + 'pt';
    pages.style.lineHeight = String(cfg.lineHeight);
    pages.style.textAlign = cfg.align === 'justify' ? 'justify' : 'left';
    pages.querySelectorAll('.txt-page').forEach(function (pg) {
      pg.style.paddingLeft = cfg.margin + 'px';
      pg.style.paddingRight = cfg.margin + 'px';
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
    $('txt-pages').style.transform = 'translateY(' + (-reader.txtPage * viewH) + 'px)';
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

  /* ---------- 点按分区：左 30% / 中 40% / 右 30% ---------- */
  function handleTap(frac) {
    if (frac < 0.3) tapLeft();
    else if (frac <= 0.7) setMenusVisible(!reader.menusVisible);
    else tapRight();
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
    var sx = 0, sy = 0, st = 0, zone = null;
    zones.addEventListener('pointerdown', function (e) { sx = e.clientX; sy = e.clientY; st = Date.now(); zone = e.target.id; });
    zones.addEventListener('pointerup', function (e) {
      var dx = e.clientX - sx, dy = e.clientY - sy;
      if (Math.abs(dx) >= 10 || Math.abs(dy) >= 10 || Date.now() - st > 300) return;
      var frac = zone === 'tap-left' ? 0.15 : zone === 'tap-right' ? 0.85 : 0.5;
      handleTap(frac);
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
    ['toc-drawer', 'toc-scrim', 'settings-sheet', 'sheet-scrim', 'bm-sheet', 'bm-scrim'].forEach(function (id) { $(id).classList.add('hidden'); });
  }
  function openToc() {
    var b = reader.book; if (!b) return;
    $('toc-book-title').textContent = b.title;
    $('toc-count').textContent = '共 ' + b.chapters.length + ' 章';
    $('toc-search').value = '';
    renderTocList('');
    $('toc-drawer').classList.remove('hidden');
    $('toc-scrim').classList.remove('hidden');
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
    $('bm-sheet').classList.remove('hidden');
    $('bm-scrim').classList.remove('hidden');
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
  var panelOpenGroup = 'size';
  function openReadSettings() {
    renderReadSettings();
    $('settings-sheet').classList.remove('hidden');
    $('sheet-scrim').classList.remove('hidden');
  }
  function renderReadSettings() {
    var cfg = readCfg();
    var g = $('settings-groups');
    g.innerHTML = '';
    function group(id, title, bodyHTML) {
      var div = document.createElement('div');
      div.className = 'set-group' + (panelOpenGroup === id ? ' open' : '');
      div.innerHTML = '<button class="ghead"><span>' + title + '</span><span class="chev">' + (panelOpenGroup === id ? '▾' : '▸') + '</span></button><div class="gbody">' + bodyHTML + '</div>';
      div.querySelector('.ghead').addEventListener('click', function () {
        panelOpenGroup = panelOpenGroup === id ? '' : id;
        renderReadSettings();
      });
      g.appendChild(div);
      return div.querySelector('.gbody');
    }
    function setRead(patch, applyNow) {
      var b = reader.book;
      if (!b.read) b.read = {};
      Object.assign(b.read, patch);
      saveBookMeta(b);
      applyReadSettings();
      if (applyNow !== false) renderReadSettings();
    }
    // 字号
    var bSize = group('size', '字号', '');
    bSize.innerHTML =
      '<div class="stepper"><button id="fs-minus">A-</button><div class="val">' + cfg.fontSize + ' pt</div><button id="fs-plus">A+</button></div>' +
      '<div class="quick5">' + [15, 17, 19, 21, 23].map(function (s) {
        return '<button data-s="' + s + '" class="' + (cfg.fontSize === s ? 'on' : '') + '">' + ({ 15: '小', 17: '中', 19: '大', 21: '特大', 23: '超大' })[s] + '</button>';
      }).join('') + '</div>';
    bSize.querySelector('#fs-minus').addEventListener('click', function () { setRead({ fontSize: clamp(cfg.fontSize - 1, 14, 24) }); });
    bSize.querySelector('#fs-plus').addEventListener('click', function () { setRead({ fontSize: clamp(cfg.fontSize + 1, 14, 24) }); });
    bSize.querySelectorAll('.quick5 button').forEach(function (btn) {
      btn.addEventListener('click', function () { setRead({ fontSize: parseInt(btn.dataset.s, 10) }); });
    });
    // 字体
    var curFont = cfg.fontFamily === 'system' ? '系统字体' : fontDisplayName(cfg.fontFamily);
    var bFont = group('font', '字体', '<div class="rowline"><div class="lab">' + esc(curFont) + '<div class="hint">默认用 iOS 系统字体；想换字体，去字体页按需下载（只存本机）。</div></div><button class="pill-btn ghost" id="go-fonts">选字体</button></div>');
    bFont.querySelector('#go-fonts').addEventListener('click', function () {
      closeReaderOverlays();
      showView('fonts');
      renderFonts();
    });
    // 行距 / 页边距 / 对齐 / 翻页方式
    function segGroup(id, title, options, cur, key) {
      var body = group(id, title, '');
      var seg = document.createElement('div');
      seg.className = 'seg';
      options.forEach(function (o) {
        var btn = document.createElement('button');
        btn.textContent = o.label;
        if (String(o.value) === String(cur)) btn.className = 'on';
        btn.addEventListener('click', function () { var p = {}; p[key] = o.value; setRead(p); });
        seg.appendChild(btn);
      });
      body.appendChild(seg);
    }
    segGroup('lh', '行距', [{ label: '紧凑 1.4', value: 1.4 }, { label: '适中 1.6', value: 1.6 }, { label: '疏朗 1.9', value: 1.9 }], cfg.lineHeight, 'lineHeight');
    segGroup('mg', '页边距', [{ label: '窄 16', value: 16 }, { label: '适中 24', value: 24 }, { label: '宽 36', value: 36 }], cfg.margin, 'margin');
    segGroup('al', '对齐', [{ label: '两端对齐', value: 'justify' }, { label: '左对齐', value: 'left' }], cfg.align, 'align');
    segGroup('pm', '翻页方式', [{ label: '滑动翻页', value: 'paginated' }, { label: '上下滚动', value: 'scrolled' }], cfg.pageMode, 'pageMode');
    // 主题
    var bTheme = group('theme', '主题', '');
    bTheme.innerHTML =
      '<div class="swatches">' +
      [['light', 'sw-light', '浅色'], ['dark', 'sw-dark', '深色'], ['eye', 'sw-eye', '护眼'], ['paper', 'sw-paper', '纸色']].map(function (t) {
        return '<button class="swatch ' + t[1] + (settings.theme === t[0] ? ' on' : '') + '" data-t="' + t[0] + '" title="' + t[2] + '"></button>';
      }).join('') +
      '<button class="pill-btn ghost" id="night-btn">' + (settings.night ? '🌙 夜间开' : '🌙 夜间关') + '</button></div>' +
      '<div class="rowline"><div class="lab">跟随系统外观<div class="hint">开：浅色/深色跟随 iOS 系统；护眼/纸色仍手动选。</div></div><button class="toggle' + (settings.followSystem ? ' on' : '') + '" id="follow-toggle"></button></div>' +
      '<div class="rowline"><div class="lab">设为全部书籍默认</div><button class="toggle" id="apply-all-toggle"></button></div>' +
      '<div class="rowline"><div class="lab">书签</div><button class="pill-btn ghost" id="open-bm">查看书签</button></div>';
    bTheme.querySelectorAll('.swatch').forEach(function (sw) {
      sw.addEventListener('click', function () {
        settings.theme = sw.dataset.t; settings.night = false;
        saveSettings(); applyTheme(); applyReadSettings(); renderReadSettings();
      });
    });
    bTheme.querySelector('#night-btn').addEventListener('click', function () {
      settings.night = !settings.night;
      saveSettings(); applyTheme(); applyReadSettings(); renderReadSettings();
    });
    bTheme.querySelector('#follow-toggle').addEventListener('click', function () {
      settings.followSystem = !settings.followSystem;
      saveSettings(); applyTheme(); applyReadSettings(); renderReadSettings();
    });
    bTheme.querySelector('#apply-all-toggle').addEventListener('click', function (e) {
      settings.defaultRead = Object.assign({}, readCfg());
      saveSettings();
      e.target.classList.add('on');
      toast('已设为全部书籍默认');
    });
    bTheme.querySelector('#open-bm').addEventListener('click', function () { closeReaderOverlays(); openBookmarks(); });
    // 示例文字实时预览
    var sample = $('settings-sample');
    sample.style.fontSize = cfg.fontSize + 'pt';
    sample.style.lineHeight = String(cfg.lineHeight);
    sample.style.fontFamily = fontFamilyCSS(cfg.fontFamily);
    var theme = THEMES[resolveTheme()];
    sample.style.color = theme.fg; sample.style.background = theme.bg;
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
      '<div class="sec"><div class="sec-title">书架</div>' +
      '<div class="srow"><div class="lab">立体书架<div class="sub">关掉后回到列表，顶栏切换按钮隐藏。</div></div><button class="toggle' + (settings.flowEnabled ? ' on' : '') + '" id="set-flow"></button></div>' +
      '<div class="srow"><div class="lab">触觉反馈<div class="sub">立体书架滑动、长按、加书签时的轻震。</div></div><button class="toggle' + (settings.haptics ? ' on' : '') + '" id="set-haptics"></button></div>' +
      '<div class="srow"><div class="lab">减弱动效<div class="sub">开后翻页、吸附、面板弹出都没有动画。</div></div><button class="toggle' + (settings.reduceMotion ? ' on' : '') + '" id="set-motion"></button></div>' +
      '<div class="srow"><div class="lab">排序</div><button class="pill-btn ghost" id="set-sort">' + ({ recent: '最近阅读', title: '按书名', added: '按导入时间' })[settings.sort] + '</button></div>' +
      '</div>' +
      '<div class="sec"><div class="sec-title">外观</div>' +
      '<div class="srow"><div class="lab">跟随系统外观</div><button class="toggle' + (settings.followSystem ? ' on' : '') + '" id="set-follow"></button></div>' +
      '<div class="srow"><div class="lab">夜间</div><button class="toggle' + (settings.night ? ' on' : '') + '" id="set-night"></button></div>' +
      '<div class="srow" id="set-font-row"><div class="lab">字体<div class="sub">默认系统字体；可按需下载开源字体。</div></div><span class="val">' + esc(fontDisplayName(readSettingsFor(null).fontFamily)) + '</span><span class="go">›</span></div>' +
      '</div>' +
      '<div class="sec"><div class="sec-title">数据</div>' +
      '<div class="srow"><div class="lab">导出备份<div class="sub">书架元数据 + 进度 + 书签，打成一个 JSON 文件。</div></div><button class="pill-btn ghost" id="set-export">导出</button></div>' +
      '</div>' +
      '<div class="about">阅读 v1.0 · 纯本机，不联网、不上传、不设书本数量上限。<br>EPUB 与 TXT  only；不做 PDF、听书、云同步。</div>';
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
    el.querySelector('#set-font-row').addEventListener('click', function () { showView('fonts'); renderFonts(); });
    el.querySelector('#set-export').addEventListener('click', exportBackup);
  }

  /* ================= 字体页 ================= */
  function renderFonts() {
    var el = $('fonts-scroll');
    if (!window.FONTS_CATALOG) { el.innerHTML = '<div class="empty">字体目录加载失败</div>'; return; }
    var cfg = readCfg();
    var html = '<div class="about">默认用 iOS 系统字体。下面的开源字体（全部 SIL OFL 1.1）可按需下载到本机；中文按字重单个下，只提供 Regular；西文多为单文件可变字体。下载后在阅读设置里选字体即生效。</div>';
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
            '<button class="pill-btn ghost" data-act="del" data-w="' + file.weight + '">删除</button>';
        } else if (state === 'downloading') {
          html += '<button class="pill-btn" disabled>下载中…</button>';
        } else {
          html += '<button class="pill-btn" data-act="dl" data-w="' + file.weight + '"' + (f.webDownloadable ? '' : ' title="GitHub 直链在网页里会被跨域拦"') + '>下载 ' + label + '</button>';
        }
      });
      if (!f.webDownloadable) html += '<span style="font-size:12px;color:var(--sub)">GitHub 直链在网页里打不开（无跨域头），jsDelivr 镜像已核实无此文件，先用其他字体。</span>';
      if (cfg.fontFamily === f.id) html += '<span style="font-size:13px;color:var(--accent)">正在使用</span>';
      html += '</div></div></div>';
    });
    el.innerHTML = html;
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
          }
        });
      });
    });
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
    return new Promise(function (resolve) {
      if (window.ReaderCap !== undefined && document.readyState === 'complete') { /* 模块可能仍在加载 */ }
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
    initFlowGestures();
    initTapZones();
    // 注册 Service Worker（离线可用），失败不阻塞
    if ('serviceWorker' in navigator) {
      window.addEventListener('load', function () {
        navigator.serviceWorker.register('sw.js').catch(function (err) { console.warn('[阅读] SW 注册失败:', err); });
      });
    }
    if (typeof window.JSZip === 'undefined') console.warn('[阅读] JSZip 未加载，EPUB 解析将不可用');
    if (typeof window.ePub === 'undefined') console.warn('[阅读] epub.js 未加载，EPUB 解析将不可用');
    // 事件绑定
    $('btn-import').addEventListener('click', triggerImport);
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
      if (settings.flowMode === 'list') {
        settings.flowMode = 'flow';
        await saveSettings();
        renderShelf();
        if (filteredBooks().length > 0) flowPerfCheck();
      } else {
        settings.flowMode = 'list';
        await saveSettings();
        renderShelf();
      }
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
    $('reader-progress').addEventListener('input', debounce(function (e) {
      var pct = parseInt(e.target.value, 10) / 1000;
      if (reader.kind === 'epub' && reader.rendition && reader.locationsReady) {
        try {
          var cfi = reader.epubBook.locations.cfiFromPercentage(pct);
          reader.rendition.display(cfi);
        } catch (err) { /* 忽略 */ }
      } else if (reader.kind === 'txt') {
        txtGoPage(Math.round(pct * (reader.txtPageCount - 1)));
      }
    }, 150));
    document.addEventListener('visibilitychange', function () {
      if (document.visibilityState === 'hidden') saveProgress();
    });
    window.addEventListener('pagehide', saveProgress);
    window.addEventListener('resize', debounce(function () {
      if (reader.book && reader.kind === 'txt') applyTxtLayout();
    }, 200));
    // 对外暴露（供本机验证脚本调用）
    window.Reader = {
      version: '1.0.0',
      books: function () { return books; },
      settings: function () { return settings; },
      openBook: openBook,
      importFiles: importFiles,
      deleteBook: deleteBook,
      renameBook: renameBook,
      parseTxt: parseTxt,
      parseEpub: parseEpub,
      decodeTxt: decodeTxt,
      isChapterLine: isChapterLine
    };
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init);
  else init();
})();
