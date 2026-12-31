/* 考公学习 · 反复学 — offline cache */
var CACHE = 'kaogong100-v137-pack11-shards'; /* v137:同型真池/带做与出口上限/解疑去模板/申论自写出口/概念卡/删样板门禁/模考不单独列/计数闭合/背诵手册与范文离线 */
var PRECACHE = ['index.html', 'ciyu.html', 'data/manifest.json', 'data/iso-bundle.json', 'data/iso-bundle-1.json', 'data/iso-bundle-2.json', 'data/iso-bundle-3.json', 'data/iso-bundle-4.json', 'data/subcategories.json', 'data/lesson-questions.json', 'data/quality-index.json', 'data/daily-essays-v1.json']; /* v137 首开离线:题包/小类同型索引/背诵手册/每日范文一并预缓存,单个失败不拖垮整包 */
self.addEventListener('install', function (e) {
  e.waitUntil(caches.open(CACHE).then(function (c) { return Promise.all(PRECACHE.map(function (u) { return c.add(u).catch(function () {}); })); }).catch(function () {})); /* 逐个预缓存:单个失败不拖垮整包 */
  self.skipWaiting();
});
self.addEventListener('activate', function (e) {
  e.waitUntil(caches.keys().then(function (keys) {
    return Promise.all(keys.filter(function (k) { return k !== CACHE; }).map(function (k) { return caches.delete(k); }));
  }));
  self.clients.claim();
});
self.addEventListener('fetch', function (e) {
  if (e.request.method !== 'GET') return;  /* let POST etc. pass through; caches.match would reject */
  var url = e.request.url;
  var isData = url.indexOf('/data/') !== -1;
  var isImg = url.indexOf('supabase.co/storage/v1/object/public/kaogong-img/') !== -1;
  var isShizheng = url.indexOf('/data/shizheng.json') !== -1 || url.indexOf('/data/bilibili-path.json') !== -1 || url.indexOf('/data/shenlun-tutorial.json') !== -1; /* 时政快照常更新：后台刷新，下次打开即新版，不用升缓存名 */
  var isEssayIndex = url.indexOf('/data/essays-index.json') !== -1 || url.indexOf('/data/manifest.json') !== -1 || url.indexOf('/data/daily-essays-v1.json') !== -1 || url.indexOf('/data/quality-index.json') !== -1 || url.indexOf('/data/subcategories.json') !== -1 || url.indexOf('/data/lesson-questions.json') !== -1 || url.indexOf('/data/iso-bundle') !== -1; /* v126:题包走SWR,新版bundle后台刷新、下次打开按version覆盖旧包 */ /* v30：申论索引同理走 SWR，索引重生成不用等升缓存名，避免占位与全文对不上 */
  if (isShizheng || isEssayIndex) {
    /* stale-while-revalidate：有缓存先给缓存，同时后台拉新版写进缓存；没缓存就等网络，断网回缓存 */
    e.respondWith(caches.match(e.request).then(function (hit) {
      var net = fetch(e.request).then(function (res) {
        if (res && res.ok) {
          var copy = res.clone();
          caches.open(CACHE).then(function (c) { c.put(e.request, copy); }).catch(function () {});
        }
        return res;
      }).catch(function () { return hit || null; });
      if (hit) { e.waitUntil(net); return hit; }
      return net;
    }));
  } else if (isData || isImg) {
    e.respondWith(caches.match(e.request).then(function (hit) {
      if (hit) return hit;
      return fetch(e.request).then(function (res) {
        if (res && res.ok) {
          var copy = res.clone();
          caches.open(CACHE).then(function (c) { c.put(e.request, copy); }).catch(function () {});
        }
        return res;
      }).catch(function () { return caches.match(e.request); });
    }));
  } else if (e.request.mode === 'navigate') {
    /* v30：导航拉到新版顺手回填缓存，断网打开的也是最近一版，不再是首次 precache 的旧版。
       v86 修：只有 App 首页（目录或 index.html）才回填 'index.html'；ciyu.html/coach.html
       等子页按自身地址缓存，否则点过背诵手册后离线打开 App 会变成词语页。 */
    var path = '';
    try { path = new URL(url).pathname; } catch (err) {}
    var isAppHome = path.charAt(path.length - 1) === '/' || /\/index\.html$/.test(path);
    e.respondWith(fetch(e.request).then(function (res) {
      if (res && res.ok) {
        var copy = res.clone();
        caches.open(CACHE).then(function (c) { c.put(isAppHome ? 'index.html' : e.request, copy); }).catch(function () {});
      }
      return res;
    }).catch(function () {
      return caches.match(isAppHome ? 'index.html' : e.request).then(function (hit) {
        return hit || caches.match('index.html');
      });
    }));
  } else {
    e.respondWith(fetch(e.request).catch(function () { return caches.match(e.request); }));
  }
});
