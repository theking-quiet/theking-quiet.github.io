/* 阅读 · 书源引擎 sources.js —— v1.2.0
 *
 * 独立模块：只依赖浏览器原生能力（fetch / DOMParser / document.evaluate /
 * IndexedDB），不依赖 app.js；以后带进 Flutter 分叉时按同名函数逐个移植。
 *
 * 规则格式：Legado（gedoor/legado）开源书源规则 JSON。
 *  - gedoor/legado 原仓库代码已被作者删除（仅剩公告），规则格式以
 *    Aminark/legado-ios（开源 Swift 移植版）为准核实：
 *    Sources/LegadoCore/Domain/BookSource.swift（顶层字段）、
 *    Sources/LegadoCore/Domain/BookSourceRules.swift（四组规则）、
 *    Sources/LegadoCore/RuleEngine/RuleExpression.swift（表达式语法）、
 *    Sources/LegadoCore/RuleEngine/HTMLRuleEvaluator.swift（CSS/XPath 语义）、
 *    Sources/LegadoCore/RuleEngine/JSONPathEvaluator.swift（JSONPath 子集）、
 *    Sources/LegadoCore/RuleEngine/RegexEvaluator.swift（正则与 ## 替换）。
 *  - 照用的是规则格式与解析逻辑，不是抄代码：下面是按上述语义手写的 JS 实现。
 *
 * ---- 顶层字段（import 时只认这些；未知字段原样保留，导出时带回）----
 *  bookSourceName   必填，源名（也是源的 id 一部分）
 *  bookSourceUrl    必填，源站首页；用作源 id（与 bookSourceName 一起）
 *  bookSourceGroup  分组，逗号分隔
 *  bookSourceType   0=文字（默认） 1=音频 2=图片 3=文件；本阅读器只收 0 和 3
 *  bookUrlPattern   搜索返回的 URL 命中该正则时，直接按详情处理（本实现：仅用于识别详情页）
 *  searchUrl        搜索地址模板，{{key}} = URL 编码后的关键词，{{page}} = 页码；
 *                   末尾可接 ,{"method":"POST","body":"q={{key}}","headers":{...}}
 *  header           请求头 JSON 字符串，如 {"User-Agent":"..."}（浏览器禁设的头会被 fetch 丢弃）
 *  loginUrl / loginUi  需要登录的源：暂不支持，导入时提示
 *  ruleSearch       { checkKeyWord, bookList, name, author, intro, kind, lastChapter,
 *                     updateTime, bookUrl, coverUrl, wordCount }
 *  ruleBookInfo     { init, name, author, intro, kind, lastChapter, updateTime,
 *                     coverUrl, tocUrl, wordCount, canReName, downloadUrls }
 *                   downloadUrls：取直接下载链接的规则（有它就优先走文件下载）
 *  ruleToc          { chapterList, chapterName, chapterUrl, isVolume, isVip, isPay,
 *                     updateTime, nextTocUrl }
 *  ruleContent      { content, subContent, title, nextContentUrl, webJs,
 *                     sourceRegex, replaceRegex, imageStyle, imageDecode }
 *  ruleExplore / exploreUrl：发现页，本版不做（找书只做搜索）
 *  enabled          是否启用（默认 true）
 *  weight           排序权重（越大越靠前）
 *
 * ---- 表达式语法（一条规则字符串）----
 *  前缀（可省，默认 CSS；JSON 输入默认 JSONPath）：
 *    @css:… / @@…        CSS 选择器链
 *    @xpath:… / /… / ./… XPath（浏览器 document.evaluate 全量支持）
 *    @json:… / $.… / $[… JSONPath（子集，见下）
 *    :…                  正则（捕获组；多段用 && 串联）
 *    @js:… / <js>…</js> / <webjs>…</webjs> / @put:{…} / @get:{…} / {{…}}
 *                        不支持：导入时直接拒收（含这类规则的源不让进）；
 *                        万一绕过导入、运行时遇到也会抛错，绝不执行。
 *  组合（顶层、引号/括号外才生效，先出现的那种为准）：
 *    A && B   拼接   A || B   回退（取第一个非空）   A %% B   交错合并
 *  替换后缀：expr##pattern##replacement（再加一段即只替换一次）
 *    例：class.body@text##广告##  ——取正文后删掉“广告”二字
 *  CSS 链：stage1@stage2@…@输出；@ 在 []/()/引号内不拆分。
 *    输出：text（全部文本）/ ownText（自身文本）/ textNodes（直接文本节点）
 *          html（外层 HTML，剔 script/style）/ all（外层 HTML）
 *          <属性名>（如 href / src / content）；不写输出默认 text。
 *    旧式简写：class.xxx（同 class 元素）/ tag.xxx / id.xxx / text.xxx（自身文本含 xxx 的元素）
 *    索引后缀：sel[0]、sel[0,2]、sel[0:2]、sel[-1:0]、sel!0（排除）、sel.0
 *  JSONPath 子集：$.a.b、$.a[0]、$.a[*]、$.a[1:3]、$..key（递归）、
 *    $.a['带空格的键']、模板 /book/{$.id}（大括号内嵌 JSONPath）。
 *    不支持：过滤器 [?(…)]、并集 ['a','b']。
 *  正则：NSRegularExpression 写法；(?m)(?i)(?s) 行内标志会转成 JS 对应标志；
 *    \A → ^、\z → $。替换里的 $1…$n 是捕获组。
 *  正文提取：content 规则的 text 输出按块级换行取（p/div/h1~h6/li/br 断行），
 *    段落不断成一整行；其他字段的 text 是单行归一化文本。这是为 TXT 拼书做的、
 *    已说明的适配，不是 Legado 原义。
 *
 * ---- 只出 EPUB / TXT ----
 *  1. 文件下载：只接受 .epub / .txt（URL 后缀或响应 Content-Type 判断）；
 *     .mobi/.azw3/.pdf 等直接过滤、不展示、不转格式。
 *  2. 章节源（ruleToc + ruleContent）：按规则抓章节正文拼成 UTF-8 TXT 存入书架，
 *     文件头注明来源与“按章节拼成”，这是 Legado 源的常规形态，不是转码。
 *  3. EPUB 文件下载一律字节原样保存：fetch 到 ArrayBuffer 后直接交给现有
 *     importOne 入库，不做任何转码、清洗、解包；书内 CSS、内嵌字体、排版样式
 *     一个字节都不动。打开时走现有阅读器（已按多看适配：保留书内全幅页、
 *     标题收敛、引用卡片化、插图 75% 居中）。
 *
 * ---- 纯本机 ----
 *  书源只在搜书、取详情、下载时联网；不设账号、不做同步、不做统计。
 *  搜到的封面只在结果列表里显示，不入库；下载的书与本地导入的书一样存本机。
 *  注意：App 是 WKWebView，fetch 受跨域限制——只有返回
 *  Access-Control-Allow-Origin 的源才能在 App 里直接用；不放行的源会报
 *  “网络不通或该源不允许跨域访问”。这是浏览器安全策略，不是源坏了。
 */
(function () {
  'use strict';

  var VERSION = '1.2.0';

  /* ================= 工具 ================= */
  function isStr(v) { return typeof v === 'string'; }
  function trim(s) { return String(s == null ? '' : s).replace(/^\s+|\s+$/g, ''); }
  function absUrl(base, href) {
    if (!href) return '';
    try { return new URL(href, base || undefined).href; } catch (e) { return String(href); }
  }
  function fileNameOf(url) {
    try {
      var p = new URL(url).pathname;
      var base = p.split('/').pop() || '';
      return decodeURIComponent(base);
    } catch (e) { return String(url).split('/').pop().split('?')[0].split('#')[0] || 'book'; }
  }
  function sanitizeFileName(name) {
    var n = String(name || '未命名').replace(/[\\/:*?"<>|]/g, '_').replace(/\s+/g, ' ').trim();
    return n || '未命名';
  }
  function detectFormat(url, contentType) {
    var u = String(url || '').split('?')[0].split('#')[0].toLowerCase();
    if (/\.epub$/.test(u)) return 'epub';
    if (/\.txt$/.test(u)) return 'txt';
    var ct = String(contentType || '').toLowerCase();
    if (ct.indexOf('application/epub+zip') >= 0) return 'epub';
    if (ct.indexOf('text/plain') >= 0) return 'txt';
    return null;
  }
  function isUnsupportedFileUrl(url) {
    var u = String(url || '').split('?')[0].split('#')[0].toLowerCase();
    return /\.(mobi|azw3|azw|mobi8|pdf|kepub|apk|zip|rar|7z|exe|dmg)$/.test(u);
  }
  function isSupportedFileUrl(url) {
    var f = detectFormat(url, '');
    return f === 'epub' || f === 'txt';
  }

  /* 正则：把 NSRegularExpression 行内标志转成 JS 标志；\A→^、\z→$ */
  function translateRegex(pattern) {
    var p = String(pattern || '');
    var flags = 'g';
    var m = p.match(/^\(\?([imsxU-]+)\)/);
    if (m) {
      var fl = m[1];
      if (fl.indexOf('i') >= 0) flags += 'i';
      if (fl.indexOf('m') >= 0) flags += 'm';
      if (fl.indexOf('s') >= 0) flags += 's';
      p = p.slice(m[0].length);
    }
    p = p.replace(/\\A/g, '^').replace(/\\z/g, '$');
    return { pattern: p, flags: flags };
  }
  function makeRegex(pattern) {
    var t = translateRegex(pattern);
    return new RegExp(t.pattern, t.flags);
  }
  function regexCaptures(pattern, input) {
    var re = makeRegex(pattern);
    var out = [], m;
    re.lastIndex = 0;
    var guard = 0;
    while ((m = re.exec(input)) !== null) {
      out.push(Array.prototype.slice.call(m));
      if (m[0] === '') re.lastIndex++;
      if (++guard > 10000) break;
    }
    return out;
  }
  function regexReplaceAll(pattern, input, replacement, firstOnly) {
    var t = translateRegex(pattern);
    var flags = firstOnly ? t.flags.replace('g', '') : t.flags;
    var re = new RegExp(t.pattern, flags);
    return String(input).replace(re, replacement || '');
  }

  /* ================= 规则解析 ================= */
  // 顶层组合拆分：引号/括号外才认 && || %%；先出现的那种为准（与 legado-ios 一致）
  function splitCombination(source) {
    var quote = null, escaped = false, round = 0, square = 0, curly = 0;
    var found = null, parts = [], start = 0;
    for (var i = 0; i < source.length; i++) {
      var ch = source[i];
      if (escaped) { escaped = false; continue; }
      if (ch === '\\') { escaped = true; continue; }
      if (quote) { if (ch === quote) quote = null; continue; }
      if (ch === '"' || ch === "'") { quote = ch; continue; }
      if (ch === '(') round++;
      else if (ch === ')') round--;
      else if (ch === '[') square++;
      else if (ch === ']') square--;
      else if (ch === '{') curly++;
      else if (ch === '}') curly--;
      if (round < 0 || square < 0 || curly < 0) throw new Error('规则括号未平衡');
      if (round === 0 && square === 0 && curly === 0) {
        var rest = source.slice(i);
        var cand = null;
        if (rest.indexOf('&&') === 0) cand = '&&';
        else if (rest.indexOf('||') === 0) cand = '||';
        else if (rest.indexOf('%%') === 0) cand = '%%';
        if (cand) {
          if (!found) found = cand;
          if (found === cand) {
            parts.push(source.slice(start, i));
            i += 1; // 跳过第二个字符（for 循环再 +1）
            start = i + 1;
          }
        }
      }
    }
    if (quote || round !== 0 || square !== 0 || curly !== 0) throw new Error('规则引号或括号未闭合');
    if (found) {
      parts.push(source.slice(start));
      if (parts.some(function (p) { return !trim(p); })) throw new Error('组合规则存在空分支');
      return { parts: parts, combination: found };
    }
    return { parts: [source], combination: 'single' };
  }

  // 解析一条分支：前缀定模式，## 定替换
  function parseBranch(src, isJson) {
    var value = trim(src);
    var mode;
    if (/^@css:/i.test(value)) { mode = 'css'; value = value.slice(5); }
    else if (value.indexOf('@@') === 0) { mode = 'css'; value = value.slice(2); }
    else if (/^@xpath:/i.test(value)) { mode = 'xpath'; value = value.slice(7); }
    else if (/^@json:/i.test(value)) { mode = 'json'; value = value.slice(6); }
    else if (/^@js:/i.test(value) || /^<js>/i.test(value) || /^<webjs>/i.test(value)) { mode = 'js'; }
    else if (value.charAt(0) === ':') { mode = 'regex'; value = value.slice(1); }
    else if (value.indexOf('$.') === 0 || value.indexOf('$[') === 0 || isJson) { mode = 'json'; }
    else if (value.charAt(0) === '/' || value.indexOf('./') === 0) { mode = 'xpath'; }
    else { mode = 'css'; }
    var parts = value.split('##');
    var expression = trim(parts[0]);
    return {
      mode: mode,
      expression: expression,
      replacePattern: parts.length > 1 ? parts[1] : null,
      replacement: parts.length > 2 ? parts[2] : '',
      replaceFirst: parts.length > 3
    };
  }

  // 解析整条规则：## 替换后缀属于整条规则（先按第一个 ## 切开，组合只拆前半段）
  function parseRulePlan(source, isJson) {
    var s = trim(source == null ? '' : source);
    if (!s) throw new Error('规则为空');
    var repIdx = s.indexOf('##');
    var head = repIdx >= 0 ? s.slice(0, repIdx) : s;
    var suffix = repIdx >= 0 ? s.slice(repIdx) : '';
    var split = splitCombination(head);
    var branches = split.parts.map(function (p) { return parseBranch(p + suffix, isJson); });
    return { source: source, combination: split.combination, branches: branches };
  }

  // 对结果应用 ## 替换（listMode 时逐条，否则先拼成一段再换）
  function applyReplacement(values, plan, listMode) {
    var branch = plan.branches[0];
    if (!branch || !branch.replacePattern) return values;
    function repOne(s) {
      try { return regexReplaceAll(branch.replacePattern, s, branch.replacement, branch.replaceFirst); }
      catch (e) { return s; }
    }
    if (listMode) return values.map(repOne);
    return [repOne(values.join('\n'))];
  }
  function combineResults(results, combination) {
    if (combination === '||') {
      for (var i = 0; i < results.length; i++) {
        if (results[i].length && results[i].some(function (v) { return trim(v) !== ''; })) return results[i];
      }
      return [];
    }
    if (combination === '%%') {
      var out = [], max = 0;
      results.forEach(function (r) { max = Math.max(max, r.length); });
      for (var k = 0; k < max; k++) {
        results.forEach(function (r) { if (k < r.length) out.push(r[k]); });
      }
      return out;
    }
    // && 与 single：拼接
    var all = [];
    results.forEach(function (r) { all = all.concat(r); });
    return all;
  }

  /* ================= 规则求值 ================= */
  // CSS 链按 @ 拆分（[]/()/引号内的 @ 不拆）
  function splitChain(rule) {
    var parts = [], quote = null, escaped = false, square = 0, round = 0, start = 0;
    for (var i = 0; i < rule.length; i++) {
      var ch = rule[i];
      if (escaped) { escaped = false; continue; }
      if (ch === '\\') { escaped = true; continue; }
      if (quote) { if (ch === quote) quote = null; continue; }
      if (ch === '"' || ch === "'") { quote = ch; continue; }
      if (ch === '[') square++;
      else if (ch === ']') square--;
      else if (ch === '(') round++;
      else if (ch === ')') round--;
      else if (ch === '@' && square === 0 && round === 0) {
        parts.push(rule.slice(start, i));
        start = i + 1;
      }
    }
    parts.push(rule.slice(start));
    return parts;
  }

  // 旧式简写：class. / tag. / id. / text.（:containsOwn 是 Jsoup 扩展，标准 CSS 没有，手动实现）
  function legacySelector(sel) {
    if (sel.indexOf('class.') === 0) {
      var tokens = sel.slice(6).split(/\s+/).filter(Boolean).map(function (t) { return t.charAt(0) === '.' ? t.slice(1) : t; });
      return tokens.length ? tokens.map(function (t) { return '.' + t; }).join('') : sel;
    }
    if (sel.indexOf('tag.') === 0) return sel.slice(4);
    if (sel.indexOf('id.') === 0) return '#' + sel.slice(3);
    return sel;
  }
  function isIndexSuffix(s) {
    return /^[!-]?[0-9:, ]+$/.test(s);
  }
  // 解析索引后缀：sel[0] / sel[0,2] / sel[0:2] / sel[-1:0] / sel!0 / sel.0
  function parseIndexedSelector(source) {
    var value = trim(source);
    if (value.charAt(value.length - 1) === ']') {
      var open = value.lastIndexOf('[');
      if (open >= 0) {
        var content = trim(value.slice(open + 1, value.length - 1));
        if (content && /^[!-]?[0-9:, ]+$/.test(content)) {
          var excludes = content.charAt(0) === '!';
          if (excludes) content = content.slice(1);
          var items = content.split(',').map(function (part) { return parseIndexItem(trim(part)); }).filter(Boolean);
          if (items.length) return { selector: trim(value.slice(0, open)), excludes: excludes, items: items };
        }
      }
    }
    var idx = Math.max(value.lastIndexOf('!'), value.lastIndexOf('.'));
    if (idx > 0) {
      var suffix = value.slice(idx + 1);
      var nums = suffix.split(':');
      if (suffix && nums.every(function (n) { return /^-?\d+$/.test(trim(n)); })) {
        return { selector: value.slice(0, idx), excludes: value.charAt(idx) === '!', items: nums.map(function (n) { return { kind: 'index', index: parseInt(trim(n), 10) }; }) };
      }
    }
    return { selector: value, excludes: false, items: [] };
  }
  function parseIndexItem(part) {
    var vs = part.split(':');
    if (vs.length === 1) {
      var n = parseInt(vs[0], 10);
      return isNaN(n) ? null : { kind: 'index', index: n };
    }
    if (vs.length === 2 || vs.length === 3) {
      var start = vs[0] === '' ? null : parseInt(vs[0], 10);
      var end = vs[1] === '' ? null : parseInt(vs[1], 10);
      var step = vs.length === 3 ? (parseInt(vs[2], 10) || 1) : 1;
      if (step === 0) return null;
      return { kind: 'range', start: start, end: end, step: step };
    }
    return null;
  }
  function applyIndex(items, elements) {
    if (!items.length || !elements.length) return elements;
    var indexes = [];
    function append(idx) {
      var r = idx < 0 ? elements.length + idx : idx;
      if (r >= 0 && r < elements.length && indexes.indexOf(r) < 0) indexes.push(r);
    }
    items.forEach(function (it) {
      if (it.kind === 'index') { append(it.index); return; }
      var start = it.start == null ? 0 : it.start;
      var end = it.end == null ? elements.length - 1 : it.end;
      if (start < 0) start += elements.length;
      if (end < 0) end += elements.length;
      if ((start < 0 && end < 0) || (start >= elements.length && end >= elements.length)) return;
      start = Math.min(Math.max(start, 0), elements.length - 1);
      end = Math.min(Math.max(end, 0), elements.length - 1);
      var dir = end >= start ? 1 : -1;
      var step = Math.max(it.step > 0 ? it.step : it.step + elements.length, 1) * dir;
      var cur = start;
      while (dir > 0 ? cur <= end : cur >= end) { append(cur); cur += step; }
    });
    return indexes.map(function (i) { return elements[i]; });
  }
  // 对一组父元素应用一层选择器（含 text. 特殊处理与索引后缀）
  function selectStage(stage, parents) {
    var parsed = parseIndexedSelector(stage);
    var sel = trim(parsed.selector);
    var out = [];
    parents.forEach(function (parent) {
      var cands = [];
      if (!sel || sel === 'children') {
        cands = Array.prototype.slice.call(parent.children || []);
      } else if (sel.indexOf('text.') === 0) {
        var needle = sel.slice(5).replace(/^["']|["']$/g, '');
        var all = parent.querySelectorAll('*');
        for (var i = 0; i < all.length; i++) {
          var own = ownText(all[i]);
          if (own.indexOf(needle) >= 0) cands.push(all[i]);
        }
      } else {
        try { cands = Array.prototype.slice.call(parent.querySelectorAll(legacySelector(sel))); }
        catch (e) { cands = []; }
      }
      out = out.concat(applyIndex(parsed.items, cands));
    });
    return out;
  }
  function ownText(el) {
    var t = '';
    for (var i = 0; i < el.childNodes.length; i++) {
      if (el.childNodes[i].nodeType === 3) t += el.childNodes[i].textContent;
    }
    return t.trim();
  }
  function normalizeText(s) { return String(s == null ? '' : s).replace(/\s+/g, ' ').trim(); }
  // 块级换行取文本：p/div/h1~h6/li/blockquote/section/article/br 断行（正文用）
  var BLOCK_TAGS = { P: 1, DIV: 1, H1: 1, H2: 1, H3: 1, H4: 1, H5: 1, H6: 1, LI: 1, BLOCKQUOTE: 1, SECTION: 1, ARTICLE: 1, TR: 1, PRE: 1, HR: 1 };
  function blockText(el) {
    var out = [];
    function walk(node, inline) {
      if (node.nodeType === 3) { out.push(node.textContent); return; }
      if (node.nodeType !== 1) return;
      var tag = node.tagName;
      if (tag === 'SCRIPT' || tag === 'STYLE' || tag === 'NOSCRIPT') return;
      if (tag === 'BR') { out.push('\n'); return; }
      var isBlock = !!BLOCK_TAGS[tag];
      if (isBlock && out.length && out[out.length - 1].slice(-1) !== '\n') out.push('\n');
      for (var i = 0; i < node.childNodes.length; i++) walk(node.childNodes[i]);
      if (isBlock) out.push('\n');
    }
    walk(el);
    return out.join('').replace(/[ \t]+\n/g, '\n').replace(/\n{3,}/g, '\n\n').replace(/^\n+|\n+$/g, '');
  }
  function extractFromElements(elements, output, forContent) {
    if (output === 'html' || output === 'all') {
      var html = elements.map(function (el) {
        var clone = el.cloneNode(true);
        var bad = clone.querySelectorAll('script, style');
        for (var i = 0; i < bad.length; i++) bad[i].remove();
        return clone.outerHTML;
      }).join('\n');
      return html ? [html] : [];
    }
    var seen = {};
    var vals = [];
    elements.forEach(function (el) {
      var v = '';
      if (output === 'text') v = forContent ? blockText(el) : normalizeText(el.textContent);
      else if (output === 'ownText') v = ownText(el);
      else if (output === 'textNodes') {
        var parts = [];
        for (var i = 0; i < el.childNodes.length; i++) {
          if (el.childNodes[i].nodeType === 3) {
            var t = trim(el.childNodes[i].textContent);
            if (t) parts.push(t);
          }
        }
        v = parts.join('\n');
      } else {
        v = el.getAttribute ? (el.getAttribute(output) || '') : '';
        if (v && seen[v]) return; // 属性值去重（与 legado-ios 一致）
        if (v) seen[v] = true;
      }
      if (v !== '') vals.push(v);
    });
    return vals;
  }
  // CSS 求值：listMode 返回元素数组（供 bookList/chapterList），否则返回字符串数组
  function evalCss(rule, root, opts) {
    var stages = splitChain(rule).map(trim).filter(Boolean);
    if (!stages.length) return [];
    if (opts.listMode) {
      // 列表模式：整条规则都是选择器链（与 legado-ios selectCSSFragments 一致）
      var current = [root];
      for (var i = 0; i < stages.length; i++) {
        current = selectStage(stages[i], current);
        if (!current.length) return [];
      }
      return current;
    }
    // 单个 bare 词（如 text / href）：对当前节点直接取值
    if (stages.length === 1 && /^[\w:-]+$/.test(stages[0])) {
      return extractFromElements([root], stages[0], !!opts.forContent);
    }
    var output, sels;
    if (stages.length === 1) { sels = stages; output = 'text'; }
    else { sels = stages.slice(0, -1); output = stages[stages.length - 1]; }
    var current2 = [root];
    for (var j = 0; j < sels.length; j++) {
      current2 = selectStage(sels[j], current2);
      if (!current2.length) return [];
    }
    return extractFromElements(current2, output, !!opts.forContent);
  }

  // XPath 求值：document.evaluate 全量支持
  function evalXPath(rule, root, opts) {
    var doc = root.ownerDocument || root;
    var result;
    try {
      result = doc.evaluate(rule, root, null, XPathResult.ANY_TYPE, null);
    } catch (e) { throw new Error('XPath 规则无效：' + e.message); }
    var type = result.resultType;
    if (type === XPathResult.STRING_TYPE) {
      var s = result.stringValue;
      return s ? [s] : [];
    }
    if (type === XPathResult.NUMBER_TYPE) return [String(result.numberValue)];
    if (type === XPathResult.BOOLEAN_TYPE) return [String(result.booleanValue)];
    var nodes = [], node;
    while ((node = result.iterateNext())) nodes.push(node);
    if (opts.listMode) return nodes.filter(function (n) { return n.nodeType === 1; });
    return nodes.map(function (n) {
      if (n.nodeType === 1) return opts.forContent ? blockText(n) : normalizeText(n.textContent);
      return trim(n.textContent || n.nodeValue || '');
    }).filter(Boolean);
  }

  // JSONPath 子集：$.a.b、$.a[0]、$.a[*]、$.a[1:3]、$..key、$.a['带空格的键']、{$.x} 模板
  function jsonSelect(selector, node) {
    var out = [];
    if (Array.isArray(node)) {
      if (selector === '*') return node.slice(); // [*]：取数组元素本身，不再拆一层
      node.forEach(function (item) { out = out.concat(jsonSelect(selector, item)); });
      return out;
    }
    if (node && typeof node === 'object') {
      if (selector === '*') {
        Object.keys(node).forEach(function (k) { out.push(node[k]); });
      } else if (Object.prototype.hasOwnProperty.call(node, selector)) {
        out.push(node[selector]);
      }
    }
    return out;
  }
  function jsonRecursive(selector, node, out) {
    out = out || [];
    if (Array.isArray(node)) node.forEach(function (item) { jsonRecursive(selector, item, out); });
    else if (node && typeof node === 'object') {
      Object.keys(node).forEach(function (k) {
        if (selector === '*' || k === selector) out.push(node[k]);
        jsonRecursive(selector, node[k], out);
      });
    }
    return out;
  }
  function parseJsonPath(path) {
    var p = trim(path);
    if (p.charAt(0) !== '$') throw new Error('JSONPath 必须以 $ 开始');
    var segments = [], i = 1;
    while (i < p.length) {
      var ch = p[i];
      if (ch === '.') {
        var next = i + 1;
        if (p[next] === '.') {
          i = next + 1;
          var key = readJsonKey(p, i);
          segments.push({ kind: 'recursive', key: key.value });
          i = key.next;
        } else if (p[next] === '[') {
          i = next;
        } else {
          var k = readJsonKey(p, next);
          segments.push({ kind: 'child', key: k.value });
          i = k.next;
        }
      } else if (ch === '[') {
        var br = readJsonBracket(p, i);
        segments.push(br.segment);
        i = br.next;
      } else {
        throw new Error('JSONPath 意外字符：' + ch);
      }
    }
    return segments;
  }
  function readJsonKey(p, i) {
    if (p[i] === '*') return { value: '*', next: i + 1 };
    var end = i;
    while (end < p.length && p[end] !== '.' && p[end] !== '[') end++;
    var key = p.slice(i, end);
    if (!key) throw new Error('JSONPath 属性名不能为空');
    return { value: key, next: end };
  }
  function readJsonBracket(p, i) {
    var j = i + 1, quote = null, depth = 1;
    while (j < p.length) {
      var ch = p[j];
      if (quote) { if (ch === quote) quote = null; }
      else if (ch === '"' || ch === "'") quote = ch;
      else if (ch === '[') depth++;
      else if (ch === ']') { depth--; if (depth === 0) break; }
      j++;
    }
    if (j >= p.length) throw new Error('JSONPath 方括号未闭合');
    var inner = trim(p.slice(i + 1, j));
    var next = j + 1;
    if (inner === '*') return { segment: { kind: 'child', key: '*' }, next: next };
    if (/^\d+$/.test(inner) || /^-\d+$/.test(inner)) return { segment: { kind: 'index', index: parseInt(inner, 10) }, next: next };
    if (/^['"]/.test(inner)) {
      var key = inner.replace(/^['"]|['"]$/g, '');
      return { segment: { kind: 'child', key: key }, next: next };
    }
    if (/^-?\d*\s*:\s*-?\d*\s*(?::\s*-?\d*\s*)?$/.test(inner)) {
      var parts = inner.split(':').map(function (x) { x = trim(x); return x === '' ? null : parseInt(x, 10); });
      return { segment: { kind: 'slice', start: parts[0], end: parts[1], step: parts[2] || 1 }, next: next };
    }
    if (inner.indexOf('?(') === 0) throw new Error('JSONPath 过滤器 [?(…)] 暂不支持');
    throw new Error('JSONPath 方括号内容不支持：' + inner);
  }
  function evalJsonPath(path, root) {
    var segments = parseJsonPath(path);
    var current = [root];
    segments.forEach(function (seg) {
      var next = [];
      if (seg.kind === 'child') {
        current.forEach(function (node) { next = next.concat(jsonSelect(seg.key, node)); });
      } else if (seg.kind === 'recursive') {
        current.forEach(function (node) { next = next.concat(jsonRecursive(seg.key, node)); });
      } else if (seg.kind === 'index') {
        current.forEach(function (node) {
          if (Array.isArray(node)) {
            var idx = seg.index < 0 ? node.length + seg.index : seg.index;
            if (idx >= 0 && idx < node.length) next.push(node[idx]);
          }
        });
      } else if (seg.kind === 'slice') {
        current.forEach(function (node) {
          if (!Array.isArray(node)) return;
          var start = seg.start == null ? 0 : (seg.start < 0 ? node.length + seg.start : seg.start);
          var end = seg.end == null ? node.length : (seg.end < 0 ? node.length + seg.end : seg.end);
          var step = seg.step || 1;
          for (var i = start; i < end; i += step) next.push(node[i]);
        });
      }
      current = next;
    });
    return current;
  }
  // JSON 规则里的 {$.path} 模板
  function evalJsonTemplate(rule, root) {
    var out = '', cursor = 0, found = false;
    while (true) {
      var open = rule.indexOf('{$.', cursor);
      if (open < 0) break;
      found = true;
      out += rule.slice(cursor, open);
      var start = open + 1, end = start, depth = 1, quote = null;
      while (end < rule.length) {
        var ch = rule[end];
        if (quote) { if (ch === quote) quote = null; }
        else if (ch === '"' || ch === "'") quote = ch;
        else if (ch === '{') depth++;
        else if (ch === '}') { depth--; if (depth === 0) break; }
        end++;
      }
      if (end >= rule.length) throw new Error('JSONPath 模板大括号未闭合');
      var values = evalJsonPath(rule.slice(start, end), root);
      out += values.map(jsonToString).join('\n');
      cursor = end + 1;
    }
    if (!found) return null;
    out += rule.slice(cursor);
    return [out];
  }
  function jsonToString(v) {
    if (v == null) return '';
    if (typeof v === 'string') return v;
    if (typeof v === 'number' || typeof v === 'boolean') return String(v);
    return JSON.stringify(v);
  }
  function evalJson(rule, root) {
    var tpl = evalJsonTemplate(rule, root);
    if (tpl) return tpl;
    var path = trim(rule);
    if (path.charAt(0) !== '$') path = '$.' + path;
    return evalJsonPath(path, root).map(jsonToString).filter(function (s) { return s !== ''; });
  }

  // 正则规则（: 前缀）：多段用 && 串联，前一段的捕获拼成下一段的输入
  function evalRegexRule(rule, text) {
    var patterns = rule.split('&&').map(trim).filter(Boolean);
    if (!patterns.length) return [];
    var stage = text, captures = [];
    for (var i = 0; i < patterns.length; i++) {
      captures = regexCaptures(patterns[i], stage);
      if (i + 1 < patterns.length) stage = captures.map(function (c) { return c[0]; }).join('');
    }
    return captures.map(function (c) {
      return c.length > 1 ? c.slice(1).join('') : (c[0] || '');
    }).filter(function (s) { return s !== ''; });
  }

  /* ================= 统一求值入口 ================= */
  function tryParseJson(text) {
    if (typeof text !== 'string') return null;
    var t = trim(text);
    if (!t || (t.charAt(0) !== '{' && t.charAt(0) !== '[')) return null;
    try { return JSON.parse(t); } catch (e) { return null; }
  }
  function scopeValues(scope) {
    if (scope.kind === 'json') return [scope.json];
    if (scope.kind === 'html') return [scope.el || scope.doc];
    return [scope.text || ''];
  }
  // 文本模式：返回字符串数组
  function evalBranchText(branch, scope, opts) {
    if (!branch.expression) return scopeValues(scope).map(function (v) {
      if (typeof v === 'string') return v;
      if (v && v.nodeType === 1) return opts.forContent ? blockText(v) : normalizeText(v.textContent);
      return jsonToString(v);
    });
    switch (branch.mode) {
      case 'css':
        if (scope.kind !== 'html') return [];
        return evalCss(branch.expression, scope.el || scope.doc, { listMode: false, forContent: !!opts.forContent });
      case 'xpath':
        if (scope.kind !== 'html') return [];
        return evalXPath(branch.expression, scope.el || scope.doc, { listMode: false, forContent: !!opts.forContent });
      case 'json': {
        var root = scope.kind === 'json' ? scope.json : tryParseJson(scope.text);
        if (root == null) return [];
        return evalJson(branch.expression, root);
      }
      case 'regex':
        return evalRegexRule(branch.expression, scope.text || '');
      case 'js':
        throw new Error('JS 规则（@js:/<js>/webJs）不被支持：导入的规则含任意代码，本阅读器拒绝执行');
      default:
        return [];
    }
  }
  // 列表模式：返回元素 / JSON 值数组
  function evalBranchList(branch, scope, opts) {
    if (!branch.expression) return scopeValues(scope);
    switch (branch.mode) {
      case 'css':
        if (scope.kind !== 'html') return [];
        return evalCss(branch.expression, scope.el || scope.doc, { listMode: true });
      case 'xpath':
        if (scope.kind !== 'html') return [];
        return evalXPath(branch.expression, scope.el || scope.doc, { listMode: true });
      case 'json': {
        var root = scope.kind === 'json' ? scope.json : tryParseJson(scope.text);
        if (root == null) return [];
        var tpl = evalJsonTemplate(branch.expression, root);
        if (tpl) return tpl;
        var path = trim(branch.expression);
        if (path.charAt(0) !== '$') path = '$.' + path;
        return evalJsonPath(path, root);
      }
      case 'regex':
        return evalRegexRule(branch.expression, scope.text || '');
      case 'js':
        throw new Error('JS 规则不被支持');
      default:
        return [];
    }
  }
  function evalRuleText(rule, scope, opts) {
    opts = opts || {};
    if (!trim(rule)) return [];
    var isJson = scope.kind === 'json' || tryParseJson(scope.text) !== null;
    var plan = parseRulePlan(rule, isJson);
    var results = [];
    for (var i = 0; i < plan.branches.length; i++) {
      var vals = [];
      try { vals = evalBranchText(plan.branches[i], scope, opts); } catch (e) { if (e && /JS 规则/.test(e.message || '')) throw e; vals = []; }
      results.push(vals);
      if (plan.combination === '||' && vals.length && vals.some(function (v) { return trim(v) !== ''; })) break;
    }
    var combined = combineResults(results, plan.combination);
    return applyReplacement(combined, plan, false);
  }
  function evalRuleList(rule, scope, opts) {
    opts = opts || {};
    if (!trim(rule)) return [];
    var isJson = scope.kind === 'json';
    var plan = parseRulePlan(rule, isJson);
    var results = [];
    for (var i = 0; i < plan.branches.length; i++) {
      var vals = [];
      try { vals = evalBranchList(plan.branches[i], scope, opts); } catch (e) { if (e && /JS 规则/.test(e.message || '')) throw e; vals = []; }
      results.push(vals);
      if (plan.combination === '||' && vals.length) break;
    }
    return combineResults(results, plan.combination);
  }
  // 对单个条目（元素或 JSON 值）取一个字段
  function evalField(rule, item, baseUrl, forContent) {
    if (!trim(rule)) return '';
    var scope;
    if (item && typeof item === 'object' && item.nodeType === 1) {
      scope = { kind: 'html', el: item, doc: item.ownerDocument, text: '', baseUrl: baseUrl };
    } else if (item && typeof item === 'object' && item.nodeType === 9) {
      scope = { kind: 'html', el: item, doc: item, text: '', baseUrl: baseUrl };
    } else {
      scope = { kind: 'json', json: item, text: typeof item === 'string' ? item : '', baseUrl: baseUrl };
    }
    var vals = evalRuleText(rule, scope, { forContent: !!forContent });
    return vals.length ? vals[0] : '';
  }

  /* ================= 联网 ================= */
  var PAGE_MAX = 8 * 1024 * 1024;   // 搜索/详情页上限（与 Legado 一致）
  var FILE_MAX = 200 * 1024 * 1024; // 下载文件上限（与本机导入上限一致）
  function fetchTimeout(url, options, ms) {
    var ctrl = new AbortController();
    var timer = setTimeout(function () { ctrl.abort(); }, ms);
    var opts = Object.assign({}, options || {}, { signal: ctrl.signal });
    return fetch(url, opts).then(function (res) { clearTimeout(timer); return res; },
      function (err) { clearTimeout(timer); throw err; });
  }
  function fetchErrorMessage(err) {
    if (err && err.name === 'AbortError') return '请求超时';
    if (err && err.message) return err.message;
    return '网络不通或该源不允许跨域访问';
  }
  function decodeHtml(buf, contentType) {
    var bytes = new Uint8Array(buf);
    var head = '';
    try { head = new TextDecoder('utf-8', { fatal: false }).decode(bytes.subarray(0, 4096)); } catch (e) { head = ''; }
    var charset = '';
    var m = (contentType || '').match(/charset=([\w-]+)/i);
    if (m) charset = m[1].toLowerCase();
    if (!charset) {
      var mm = head.match(/<meta[^>]+charset=["']?([\w-]+)/i);
      if (mm) charset = mm[1].toLowerCase();
    }
    if (charset === 'gbk' || charset === 'gb2312' || charset === 'gb18030') {
      try { return new TextDecoder('gbk').decode(buf); } catch (e) { /* fall through */ }
    }
    var text = new TextDecoder('utf-8', { fatal: false }).decode(buf);
    var bad = (text.match(/\uFFFD/g) || []).length;
    if (bad > 20 && bad / Math.max(1, text.length) > 0.005) {
      try {
        var gb = new TextDecoder('gbk').decode(buf);
        if ((gb.match(/\uFFFD/g) || []).length < bad) return gb;
      } catch (e) { /* ignore */ }
    }
    return text;
  }
  async function fetchPage(url, options, ms) {
    var res;
    try {
      res = await fetchTimeout(url, options || {}, ms || 20000);
    } catch (e) {
      throw new Error(fetchErrorMessage(e));
    }
    if (!res.ok) throw new Error('HTTP ' + res.status);
    var buf = await res.arrayBuffer();
    if (buf.byteLength > PAGE_MAX) throw new Error('页面太大（超过 8MB）');
    var ct = res.headers.get('content-type') || '';
    var text = decodeHtml(buf, ct);
    var json = tryParseJson(text);
    return { url: res.url || url, text: text, json: json, contentType: ct };
  }
  function parseHtml(text, baseUrl) {
    var doc = new DOMParser().parseFromString(text, 'text/html');
    return doc;
  }
  function parseHeaderJson(headerJson) {
    if (!headerJson) return {};
    try {
      var h = typeof headerJson === 'string' ? JSON.parse(headerJson) : headerJson;
      if (h && typeof h === 'object') return h;
    } catch (e) { /* 忽略 */ }
    return {};
  }
  // searchUrl 模板：{{key}} / {{page}}；末尾可接 ,{"method":"POST","body":"…","headers":{…}}
  function buildRequest(template, vars, headerJson) {
    var tpl = trim(template || '');
    if (!tpl) throw new Error('缺少搜索地址');
    var options = { method: 'GET', headers: {} };
    var url = tpl;
    var m = tpl.match(/,\s*(\{.*\})\s*$/);
    if (m) {
      try {
        var extra = JSON.parse(m[1]);
        url = tpl.slice(0, m.index);
        if (extra.method) options.method = String(extra.method).toUpperCase();
        if (extra.body != null) options.body = String(extra.body);
        if (extra.headers) Object.keys(extra.headers).forEach(function (k) { options.headers[k] = extra.headers[k]; });
        if (extra.type) options.headers['Content-Type'] = extra.type;
      } catch (e) { /* 不是合法 JSON 后缀，整串当 URL */ }
    }
    url = url.split('{{key}}').join(encodeURIComponent(vars.key || ''))
             .split('{{page}}').join(String(vars.page || 1));
    if (options.body != null) {
      options.body = String(options.body).split('{{key}}').join(encodeURIComponent(vars.key || ''))
                                        .split('{{page}}').join(String(vars.page || 1));
      if (!options.headers['Content-Type']) options.headers['Content-Type'] = 'application/x-www-form-urlencoded';
    }
    var headers = parseHeaderJson(headerJson);
    Object.keys(headers).forEach(function (k) { options.headers[k] = headers[k]; });
    if (Object.keys(options.headers).length === 0) delete options.headers;
    if (options.method === 'GET') delete options.body;
    return { url: url, options: options };
  }

  /* ================= 书源模型与存储 ================= */
  var KNOWN_TOP_FIELDS = ['bookSourceName', 'bookSourceUrl', 'bookSourceGroup', 'bookSourceType',
    'bookUrlPattern', 'searchUrl', 'header', 'loginUrl', 'loginUi', 'ruleSearch', 'ruleBookInfo',
    'ruleToc', 'ruleContent', 'ruleExplore', 'exploreUrl', 'enabled', 'weight',
    'bookSourceComment', 'note', '_builtin'];
  function ruleGroup(v) {
    if (v == null) return null;
    if (typeof v === 'string') {
      var t = trim(v);
      if (!t) return null;
      try { return JSON.parse(t); } catch (e) { return { _parseError: '规则组不是合法 JSON：' + e.message }; }
    }
    if (typeof v === 'object') return v;
    return null;
  }
  function normalizeSource(raw) {
    var errors = [], warnings = [];
    if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return { ok: false, errors: ['书源不是 JSON 对象'] };
    var src = {
      bookSourceName: trim(raw.bookSourceName),
      bookSourceUrl: trim(raw.bookSourceUrl),
      bookSourceGroup: raw.bookSourceGroup != null ? String(raw.bookSourceGroup) : '',
      bookSourceType: parseInt(raw.bookSourceType, 10) || 0,
      bookUrlPattern: trim(raw.bookUrlPattern || ''),
      searchUrl: trim(raw.searchUrl || ''),
      header: raw.header != null ? raw.header : '',
      loginUrl: trim(raw.loginUrl || ''),
      loginUi: raw.loginUi != null ? String(raw.loginUi) : '',
      ruleSearch: ruleGroup(raw.ruleSearch),
      ruleBookInfo: ruleGroup(raw.ruleBookInfo),
      ruleToc: ruleGroup(raw.ruleToc),
      ruleContent: ruleGroup(raw.ruleContent),
      ruleExplore: ruleGroup(raw.ruleExplore),
      exploreUrl: trim(raw.exploreUrl || ''),
      enabled: !(raw.enabled === false || raw.enabled === 0 || raw.enabled === 'false'),
      weight: parseInt(raw.weight, 10) || 0,
      bookSourceComment: trim(raw.bookSourceComment || ''),
      note: trim(raw.note || ''),
      _builtin: !!raw._builtin,
      _extra: {}
    };
    Object.keys(raw).forEach(function (k) { if (KNOWN_TOP_FIELDS.indexOf(k) < 0) src._extra[k] = raw[k]; });
    if (!src.bookSourceName) errors.push('缺少 bookSourceName（源名）');
    if (!src.bookSourceUrl) errors.push('缺少 bookSourceUrl（源站地址）');
    if (!src.searchUrl && !src.exploreUrl) errors.push('缺少 searchUrl（搜索地址），本版只做搜索');
    if (src.bookSourceType !== 0 && src.bookSourceType !== 3) warnings.push('bookSourceType=' + src.bookSourceType + '（音频/图片源），阅读器只收文字书');
    if (src.loginUrl || src.loginUi) warnings.push('该源需要登录，本版暂不支持');
    [src.ruleSearch, src.ruleBookInfo, src.ruleToc, src.ruleContent].forEach(function (g) {
      if (g && g._parseError) errors.push(g._parseError);
    });
    // 动态规则（任意代码）导入时直接拒收：只扫真正会执行的四组规则，
    // searchUrl 里的 {{key}}/{{page}} 是模板占位，不在此列。
    var dynamicRe = /@js\s*:|@put\s*:|@get\s*:|<js\s*>|<webjs\s*>|\{\{[^}]*\}\}/i;
    var dynamicHit = '';
    [src.ruleSearch, src.ruleBookInfo, src.ruleToc, src.ruleContent].forEach(function (g) {
      if (!g || dynamicHit) return;
      JSON.stringify(g, function (k, v) {
        if (typeof v === 'string' && !dynamicHit && dynamicRe.test(v)) dynamicHit = v.slice(0, 60);
        return v;
      });
    });
    if (dynamicHit) errors.push('该源含动态规则（@js:/<js>/webJs/@put:/@get:/{{…}}），本阅读器拒绝执行导入源里的代码：' + dynamicHit);
    src.id = src.bookSourceUrl + '|' + src.bookSourceName;
    return { ok: errors.length === 0, source: src, errors: errors, warnings: warnings };
  }
  function exportSource(src) {
    var out = JSON.parse(JSON.stringify(src._extra || {}));
    ['bookSourceName', 'bookSourceUrl', 'bookSourceGroup', 'bookSourceType', 'bookUrlPattern',
     'searchUrl', 'header', 'loginUrl', 'loginUi', 'ruleSearch', 'ruleBookInfo', 'ruleToc',
     'ruleContent', 'ruleExplore', 'exploreUrl', 'enabled', 'weight', 'bookSourceComment', 'note'
    ].forEach(function (k) { if (src[k] !== undefined && src[k] !== null && src[k] !== '') out[k] = src[k]; });
    return out;
  }

  /* ---- 内置书源（Legado 规则 JSON；不内置任何盗版站）---- */
  var BUILTIN_SOURCES = [
    {
      _builtin: true,
      bookSourceName: 'Standard Ebooks',
      bookSourceGroup: '公共版权',
      bookSourceUrl: 'https://standardebooks.org',
      bookSourceType: 0,
      enabled: true,
      weight: 10,
      bookSourceComment: '公共版权英文书，可直接下载 EPUB。',
      searchUrl: 'https://standardebooks.org/ebooks?query={{key}}',
      ruleSearch: {
        bookList: 'ol.ebooks-list > li',
        name: 'span[property="schema:name"]@text',
        author: 'p.author span[property="schema:name"]@text',
        bookUrl: 'p a@href',
        coverUrl: 'picture img@src'
      },
      ruleBookInfo: {
        name: 'h1@text',
        author: 'p.author span@text',
        downloadUrls: 'a.epub[href$=".epub"]@href'
      },
      note: '公共版权书源，搜索与下载均已实测可用。'
    },
    {
      _builtin: true,
      bookSourceName: 'Project Gutenberg',
      bookSourceGroup: '公共版权',
      bookSourceUrl: 'https://gutendex.com',
      bookSourceType: 0,
      enabled: false,
      weight: 9,
      bookSourceComment: 'Gutendex 搜索接口 + Gutenberg 书文件。',
      searchUrl: 'https://gutendex.com/books/?search={{key}}&languages=en',
      ruleSearch: {
        bookList: '$.results[*]',
        name: '$.title',
        author: '$.authors[0].name',
        intro: '$.subjects[0]',
        bookUrl: 'https://gutendex.com/books/{$.id}',
        coverUrl: '$.formats.image/jpeg'
      },
      ruleBookInfo: {
        downloadUrls: '$.formats.application/epub+zip'
      },
      note: '默认关闭：沙箱里连不上 gutendex.com（待真机验证）；且书文件在 gutenberg.org 上不放行跨域请求，App 里暂时下不了。'
    },
    {
      _builtin: true,
      bookSourceName: '文库8',
      bookSourceGroup: '轻小说',
      bookSourceUrl: 'https://www.wenku8.net',
      bookSourceType: 0,
      enabled: false,
      weight: 8,
      bookSourceComment: '轻小说文库。',
      searchUrl: 'https://www.wenku8.net/modules/article/search.php?searchkey={{key}}',
      ruleSearch: null,
      note: '默认关闭：尚未实测——沙箱访问被站点防火墙拦截（403），搜索页选择器未验证；且该站不返回跨域头，App 里直接搜会被浏览器拦截。以后接原生请求或在真机上验证通过后再开。'
    }
  ];
  // 内置源自检：启动时即按同一套 normalize 走一遍，规则写错了会在控制台报出来
  BUILTIN_SOURCES = BUILTIN_SOURCES.map(function (raw) {
    var r = normalizeSource(raw);
    if (!r.ok) console.warn('[阅读] 内置书源规则有误：', raw.bookSourceName, r.errors);
    return r.source;
  });

  var DB_NAME = 'reader-db', DB_VER = 1, STORE_KEY = 'sources-v1';
  function openKvDb() {
    return new Promise(function (resolve, reject) {
      var req = indexedDB.open(DB_NAME, DB_VER);
      req.onupgradeneeded = function () {
        var d = req.result;
        if (!d.objectStoreNames.contains('kv')) d.createObjectStore('kv', { keyPath: 'key' });
      };
      req.onsuccess = function () { resolve(req.result); };
      req.onerror = function () { reject(req.error); };
    });
  }
  function kvGet(key) {
    return openKvDb().then(function (db) {
      return new Promise(function (resolve, reject) {
        var tx = db.transaction('kv', 'readonly');
        var req = tx.objectStore('kv').get(key);
        req.onsuccess = function () { resolve(req.result ? req.result.value : null); };
        req.onerror = function () { reject(req.error); };
      });
    });
  }
  function kvPut(key, value) {
    return openKvDb().then(function (db) {
      return new Promise(function (resolve, reject) {
        var tx = db.transaction('kv', 'readwrite');
        tx.objectStore('kv').put({ key: key, value: value });
        tx.oncomplete = function () { resolve(); };
        tx.onerror = function () { reject(tx.error); };
      });
    });
  }
  var storeState = { loaded: false, stored: { custom: [], enabled: {}, deletedBuiltin: [] } };
  async function loadStored() {
    var v = await kvGet(STORE_KEY).catch(function () { return null; });
    storeState.stored = v || { custom: [], enabled: {}, deletedBuiltin: [] };
    if (!Array.isArray(storeState.stored.custom)) storeState.stored.custom = [];
    if (!storeState.stored.enabled) storeState.stored.enabled = {};
    if (!Array.isArray(storeState.stored.deletedBuiltin)) storeState.stored.deletedBuiltin = [];
    storeState.loaded = true;
    return effectiveSources();
  }
  function effectiveSources() {
    var list = [];
    BUILTIN_SOURCES.forEach(function (b) {
      if (storeState.stored.deletedBuiltin.indexOf(b.id) >= 0) return;
      var s = JSON.parse(JSON.stringify(b));
      if (Object.prototype.hasOwnProperty.call(storeState.stored.enabled, s.id)) s.enabled = !!storeState.stored.enabled[s.id];
      list.push(s);
    });
    storeState.stored.custom.forEach(function (c) { list.push(JSON.parse(JSON.stringify(c))); });
    list.sort(function (a, b) { return (b.weight || 0) - (a.weight || 0); });
    return list;
  }
  function findSource(id) {
    var all = effectiveSources();
    for (var i = 0; i < all.length; i++) if (all[i].id === id) return all[i];
    return null;
  }
  async function setEnabled(id, on) {
    storeState.stored.enabled[id] = !!on;
    var c = storeState.stored.custom.find(function (x) { return x.id === id; });
    if (c) c.enabled = !!on;
    await kvPut(STORE_KEY, storeState.stored);
  }
  async function deleteSource(id) {
    var ci = storeState.stored.custom.findIndex(function (x) { return x.id === id; });
    if (ci >= 0) storeState.stored.custom.splice(ci, 1);
    else if (BUILTIN_SOURCES.some(function (b) { return b.id === id; })) storeState.stored.deletedBuiltin.push(id);
    await kvPut(STORE_KEY, storeState.stored);
  }
  async function addSources(list) {
    var added = [], skipped = [];
    var existing = effectiveSources();
    list.forEach(function (src) {
      if (existing.some(function (x) { return x.id === src.id; })) { skipped.push(src.bookSourceName); return; }
      storeState.stored.custom.push(src);
      added.push(src.bookSourceName);
    });
    await kvPut(STORE_KEY, storeState.stored);
    return { added: added, skipped: skipped };
  }
  function importSourcesJson(text) {
    var data;
    try { data = JSON.parse(text); } catch (e) { return { ok: false, sources: [], errors: ['JSON 解析失败：' + e.message], warnings: [] }; }
    var arr = Array.isArray(data) ? data : [data];
    var sources = [], errors = [], warnings = [];
    arr.forEach(function (raw, idx) {
      var r = normalizeSource(raw);
      if (!r.ok) { errors.push('第 ' + (idx + 1) + ' 个：' + r.errors.join('；')); return; }
      if (r.warnings.length) {
        r.source.enabled = false;
        r.source.note = (r.source.note ? r.source.note + '；' : '') + r.warnings.join('；');
        warnings.push(r.source.bookSourceName + '：' + r.warnings.join('；'));
      }
      sources.push(r.source);
    });
    return { ok: sources.length > 0, sources: sources, errors: errors, warnings: warnings };
  }
  async function importFromUrl(url) {
    var page = await fetchPage(url, {}, 20000);
    return importSourcesJson(page.text);
  }

  /* ================= 搜索 / 详情 / 目录 / 正文 / 下载 ================= */
  function extractSearchItem(source, rules, raw, baseUrl) {
    var title = evalField(rules.name, raw, baseUrl);
    var author = evalField(rules.author, raw, baseUrl);
    var intro = evalField(rules.intro, raw, baseUrl);
    var kind = evalField(rules.kind, raw, baseUrl);
    var lastChapter = evalField(rules.lastChapter, raw, baseUrl);
    var bookUrl = evalField(rules.bookUrl, raw, baseUrl);
    var coverUrl = evalField(rules.coverUrl, raw, baseUrl);
    if (bookUrl) bookUrl = absUrl(baseUrl, bookUrl);
    if (coverUrl) coverUrl = absUrl(baseUrl, coverUrl);
    return {
      title: title, author: author, intro: intro, kind: kind, lastChapter: lastChapter,
      bookUrl: bookUrl, coverUrl: coverUrl, format: detectFormat(bookUrl, '') || null,
      sourceId: source.id, sourceName: source.bookSourceName
    };
  }
  async function searchSource(source, keyword, page) {
    page = page || 1;
    var rules = source.ruleSearch || {};
    if (!source.searchUrl) throw new Error('该源没有搜索地址');
    if (!rules.bookList) throw new Error('该源缺少搜索规则（ruleSearch.bookList），尚未验证，暂不可用');
    var req = buildRequest(source.searchUrl, { key: keyword, page: page }, source.header);
    var res = await fetchPage(req.url, req.options, 20000);
    var items = [];
    if (res.json) {
      var rawItems = evalRuleList(rules.bookList, { kind: 'json', json: res.json, text: res.text }, {});
      items = rawItems.map(function (raw) { return extractSearchItem(source, rules, raw, res.url); });
    } else {
      var doc = parseHtml(res.text, res.url);
      var els = evalRuleList(rules.bookList, { kind: 'html', doc: doc, el: doc, text: res.text }, {});
      items = els.map(function (el) { return extractSearchItem(source, rules, el, res.url); });
    }
    return items.filter(function (it) {
      if (!it || !it.title || !it.bookUrl) return false;
      // 直接文件链接：只留 EPUB/TXT，其他格式不展示
      if (isUnsupportedFileUrl(it.bookUrl)) return false;
      return true;
    });
  }
  async function searchAll(keyword, sourceIds) {
    var sources = effectiveSources().filter(function (s) {
      return s.enabled && (!sourceIds || sourceIds.indexOf(s.id) >= 0);
    });
    var out = [];
    await Promise.all(sources.map(async function (s) {
      try {
        var items = await searchSource(s, keyword, 1);
        out.push({ source: s, items: items, error: '' });
      } catch (e) {
        out.push({ source: s, items: [], error: e.message || '搜索失败' });
      }
    }));
    out.sort(function (a, b) { return (b.source.weight || 0) - (a.source.weight || 0); });
    return out;
  }
  async function fetchBookInfo(source, item) {
    var book = Object.assign({}, item);
    var rules = source.ruleBookInfo || {};
    // bookUrl 本身就是直接文件链接：详情就是它
    if (isSupportedFileUrl(item.bookUrl)) {
      book.downloadUrl = item.bookUrl;
      book.downloadFormat = detectFormat(item.bookUrl, '');
      return book;
    }
    if (!rules || (!rules.name && !rules.author && !rules.downloadUrls && !rules.tocUrl && !rules.init)) {
      return book; // 没有详情规则：只靠搜索结果
    }
    var res = await fetchPage(item.bookUrl, {}, 20000);
    var isJson = !!res.json;
    var doc = isJson ? null : parseHtml(res.text, res.url);
    var ctxEl = doc;
    if (rules.init && doc) {
      var inits = evalRuleList(rules.init, { kind: 'html', doc: doc, el: doc, text: res.text }, {});
      if (inits.length && inits[0] && inits[0].nodeType === 1) ctxEl = inits[0];
    }
    function field(rule, fallback) {
      if (!trim(rule)) return fallback || '';
      var scope = isJson
        ? { kind: 'json', json: res.json, text: res.text }
        : { kind: 'html', doc: doc, el: ctxEl, text: res.text };
      var vals = evalRuleText(rule, scope, {});
      return vals.length ? vals[0] : (fallback || '');
    }
    book.title = field(rules.name, book.title);
    book.author = field(rules.author, book.author);
    book.intro = field(rules.intro, book.intro);
    var cover = field(rules.coverUrl, '');
    if (cover) book.coverUrl = absUrl(res.url, cover);
    var tocUrl = field(rules.tocUrl, '');
    if (tocUrl) book.tocUrl = absUrl(res.url, tocUrl);
    if (rules.downloadUrls) {
      var scope2 = isJson
        ? { kind: 'json', json: res.json, text: res.text }
        : { kind: 'html', doc: doc, el: ctxEl, text: res.text };
      var urls = evalRuleText(rules.downloadUrls, scope2, {});
      book.downloadUrls = urls.map(function (u) { return absUrl(res.url, u); });
    }
    return book;
  }
  function pickFileLink(urls) {
    if (!urls || !urls.length) return null;
    var eps = urls.filter(function (u) { return detectFormat(u, '') === 'epub'; });
    var txts = urls.filter(function (u) { return detectFormat(u, '') === 'txt'; });
    function prefer(list) {
      var plain = list.filter(function (u) {
        var l = u.toLowerCase();
        return l.indexOf('kepub') < 0 && l.indexOf('_advanced') < 0;
      });
      return plain[0] || list[0];
    }
    if (eps.length) return { url: prefer(eps), format: 'epub' };
    if (txts.length) return { url: prefer(txts), format: 'txt' };
    return null;
  }
  // 下载文件：字节原样。有些站先回“下载已开始”页，用 meta refresh 跳到带 token 的真文件，最多跟 2 跳。
  async function downloadFile(url, depth) {
    depth = depth || 0;
    var res;
    try {
      res = await fetchTimeout(url, {}, 60000);
    } catch (e) { throw new Error(fetchErrorMessage(e)); }
    if (!res.ok) throw new Error('HTTP ' + res.status);
    var ct = res.headers.get('content-type') || '';
    var finalUrl = res.url || url;
    if (/text\/html|application\/xhtml/i.test(ct) && depth < 2) {
      var buf0 = await res.arrayBuffer();
      if (buf0.byteLength > PAGE_MAX) throw new Error('页面太大');
      var html = decodeHtml(buf0, ct);
      var m = html.match(/<meta[^>]+http-equiv=["']?refresh["']?[^>]*content=["']?\d+\s*;\s*url=([^"'\s>]+)/i) ||
              html.match(/content=["']?\d+\s*;\s*url=([^"'\s>]+)/i);
      if (m) return downloadFile(absUrl(finalUrl, m[1].replace(/&amp;/g, '&')), depth + 1);
      throw new Error('这个链接没有直接给文件（只返回了一个页面）');
    }
    var buf = await res.arrayBuffer();
    if (buf.byteLength > FILE_MAX) throw new Error('文件太大（超过 200MB）');
    if (buf.byteLength === 0) throw new Error('下载到空文件');
    var fmt = detectFormat(finalUrl, ct);
    if (!fmt) throw new Error('这个文件不是 EPUB/TXT，暂不支持');
    var filename = '';
    var cd = res.headers.get('content-disposition') || '';
    var cm = cd.match(/filename\*=UTF-8''([^;]+)|filename=["']?([^;"']+)/i);
    if (cm) { try { filename = decodeURIComponent(cm[1] || cm[2] || ''); } catch (e) { filename = cm[2] || ''; } }
    if (!filename) filename = fileNameOf(finalUrl);
    if (!filename || !/\.(epub|txt)$/i.test(filename)) filename = (filename || 'book') + '.' + fmt;
    return { buffer: buf, format: fmt, filename: filename, contentType: ct, url: finalUrl };
  }
  async function fetchToc(source, book) {
    var rules = source.ruleToc || {};
    if (!rules.chapterList) throw new Error('该源没有目录规则（ruleToc.chapterList），下不了章节');
    var chapters = [], seen = {};
    var url = book.tocUrl || book.bookUrl, guard = 0;
    while (url && guard < 5) {
      guard++;
      var res = await fetchPage(url, {}, 20000);
      var isJson = !!res.json;
      var doc = isJson ? null : parseHtml(res.text, res.url);
      var scope = isJson
        ? { kind: 'json', json: res.json, text: res.text }
        : { kind: 'html', doc: doc, el: doc, text: res.text };
      var items = evalRuleList(rules.chapterList, scope, {});
      items.forEach(function (it) {
        var name = evalField(rules.chapterName, it, res.url);
        var chUrl = evalField(rules.chapterUrl, it, res.url);
        if (!name && !chUrl) return;
        if (chUrl) chUrl = absUrl(res.url, chUrl);
        if (chUrl && seen[chUrl]) return;
        if (chUrl) seen[chUrl] = true;
        chapters.push({ name: name || '未命名章节', url: chUrl || '' });
      });
      var next = '';
      if (rules.nextTocUrl) {
        next = evalField(rules.nextTocUrl, isJson ? res.json : doc, res.url);
      }
      var nextUrl = next ? absUrl(res.url, next) : '';
      if (!nextUrl || nextUrl === url) break;
      url = nextUrl;
    }
    if (!chapters.length) throw new Error('目录是空的');
    return chapters;
  }
  async function fetchChapterText(source, chapterUrl) {
    var rules = source.ruleContent || {};
    if (!rules.content) throw new Error('该源没有正文规则（ruleContent.content）');
    var res = await fetchPage(chapterUrl, {}, 20000);
    var text = res.text;
    // sourceRegex：先从原页面里截出正文区，再按 content 规则取
    if (rules.sourceRegex) {
      try {
        var caps = regexCaptures(rules.sourceRegex, text);
        if (caps.length) text = caps[0].length > 1 ? caps[0].slice(1).join('') : caps[0][0];
      } catch (e) { /* 忽略，用全文 */ }
    }
    var out = await extractContentText(source, text, res.url);
    // nextContentUrl：分页正文（按完整页面取，不用 sourceRegex 截过的文本）
    var guard = 0, nextUrl = nextContentUrl(source, res.text, res.url);
    while (nextUrl && guard < 5) {
      guard++;
      var res2 = await fetchPage(nextUrl, {}, 20000);
      out += '\n' + await extractContentText(source, res2.text, res2.url);
      nextUrl = nextContentUrl(source, res2.text, res2.url);
      if (nextUrl) nextUrl = absUrl(res2.url, nextUrl);
    }
    // replaceRegex：##pattern##replacement，可多行多条（规则自带的清理，本引擎不另加清洗）
    if (rules.replaceRegex) {
      String(rules.replaceRegex).split('\n').forEach(function (line) {
        line = trim(line);
        if (!line) return;
        var parts = line.split('##');
        var pattern = '', replacement = '', firstOnly = false;
        if (parts[0] === '') { pattern = parts[1] || ''; replacement = parts[2] || ''; firstOnly = parts.length > 3; }
        else { pattern = parts[0]; replacement = parts[1] || ''; firstOnly = parts.length > 2; }
        if (!pattern) return;
        try { out = regexReplaceAll(pattern, out, replacement, firstOnly); } catch (e) { /* 忽略 */ }
      });
    }
    return trim(out);
  }
  function nextContentUrl(source, text, baseUrl) {
    var rules = source.ruleContent || {};
    if (!rules.nextContentUrl) return '';
    var json = tryParseJson(text);
    var scope = json
      ? { kind: 'json', json: json, text: text }
      : { kind: 'html', doc: parseHtml(text, baseUrl), text: text };
    var vals = evalRuleText(rules.nextContentUrl, scope, {});
    return vals.length ? absUrl(baseUrl, vals[0]) : '';
  }
  async function extractContentText(source, text, baseUrl) {
    var rules = source.ruleContent || {};
    var json = tryParseJson(text);
    var scope = json
      ? { kind: 'json', json: json, text: text }
      : { kind: 'html', doc: parseHtml(text, baseUrl), text: text };
    var vals = evalRuleText(rules.content, scope, { forContent: true });
    return vals.join('\n');
  }
  async function assembleTxt(source, book, chapters, onProgress) {
    var MAX_CH = 5000;
    if (chapters.length > MAX_CH) chapters = chapters.slice(0, MAX_CH);
    var texts = new Array(chapters.length);
    var done = 0, failed = 0, idx = 0;
    async function worker() {
      while (idx < chapters.length) {
        var i = idx++;
        try {
          texts[i] = chapters[i].url ? await fetchChapterText(source, chapters[i].url) : '';
        } catch (e) { texts[i] = ''; failed++; }
        done++;
        if (onProgress) onProgress(done / chapters.length, '正在下载第 ' + done + '/' + chapters.length + ' 章…');
      }
    }
    await Promise.all([worker(), worker(), worker(), worker()]);
    if (chapters.length && failed === chapters.length) throw new Error('全部章节都取不到正文，下载失败');
    var parts = [];
    parts.push(book.title || '未命名');
    if (book.author) parts.push('作者：' + book.author);
    parts.push('来源：' + source.bookSourceName + '（按章节拼成 TXT，非原站文件）');
    parts.push('');
    chapters.forEach(function (ch, i) {
      parts.push(ch.name);
      parts.push('');
      if (texts[i]) parts.push(texts[i]);
      parts.push('');
    });
    var buf = new TextEncoder().encode(parts.join('\n')).buffer;
    if (buf.byteLength > FILE_MAX) throw new Error('拼出来的 TXT 太大（超过 200MB）');
    return { buffer: buf, chapters: chapters.length, failed: failed };
  }
  // 下载一本书：文件源字节原样下；章节源拼成 TXT
  async function downloadBook(source, item, onProgress) {
    // 1. 搜索结果本身就是直接文件链接
    if (isSupportedFileUrl(item.bookUrl)) {
      var f = await downloadFile(item.bookUrl);
      return { format: f.format, filename: f.filename, buffer: f.buffer, assembled: false, sourceName: source.bookSourceName };
    }
    // 2. 取详情
    var book = await fetchBookInfo(source, item);
    // 3. 详情里有直接下载链接 → 字节原样下
    if (book.downloadUrls && book.downloadUrls.length) {
      var picked = pickFileLink(book.downloadUrls);
      if (picked) {
        var f2 = await downloadFile(picked.url);
        return { format: f2.format, filename: f2.filename, buffer: f2.buffer, assembled: false, sourceName: source.bookSourceName };
      }
      throw new Error('该源只有 ' + book.downloadUrls.map(fileNameOf).join('、') + '，没有 EPUB/TXT，暂不支持');
    }
    // 4. 章节源 → 拼 TXT
    if (source.ruleToc && source.ruleToc.chapterList && source.ruleContent && source.ruleContent.content) {
      if (onProgress) onProgress(0, '正在取目录…');
      var chapters = await fetchToc(source, book);
      var txt = await assembleTxt(source, book, chapters, onProgress);
      return { format: 'txt', filename: sanitizeFileName(book.title || '未命名') + '.txt', buffer: txt.buffer, assembled: true, chapters: txt.chapters, failed: txt.failed, sourceName: source.bookSourceName };
    }
    throw new Error('该源没有可下载的 EPUB/TXT，也没有目录规则');
  }

  window.ReaderSources = {
    version: VERSION,
    normalizeSource: normalizeSource,
    exportSource: exportSource,
    parseRulePlan: parseRulePlan,
    evalRuleText: evalRuleText,
    evalRuleList: evalRuleList,
    detectFormat: detectFormat,
    isSupportedFileUrl: isSupportedFileUrl,
    isUnsupportedFileUrl: isUnsupportedFileUrl,
    loadSources: loadStored,
    getSources: effectiveSources,
    findSource: findSource,
    setEnabled: setEnabled,
    deleteSource: deleteSource,
    addSources: addSources,
    importSourcesJson: importSourcesJson,
    importFromUrl: importFromUrl,
    searchSource: searchSource,
    searchAll: searchAll,
    fetchBookInfo: fetchBookInfo,
    downloadBook: downloadBook,
    downloadFile: downloadFile,
    fetchToc: fetchToc,
    fetchChapterText: fetchChapterText,
    buildRequest: buildRequest,
    BUILTIN_SOURCES: BUILTIN_SOURCES
  };
})();
