/* 考公上岸 · 100天冲刺 — offline cache */
var CACHE = 'kaogong100-v29';   /* v29: 2026-12-14 真坏题558道跳出练习池、填词空白补下划线；   /* v28: 2026-12-14 OTA 热更新（Capgo 手动模式）+ data 远程兜底；   /* v27: 2026-12-14 长列表 content-visibility+分片渲染、空闲预取申论、输入框16px、overscroll；   /* v26: 2026-12-14 图标改内嵌 data URI（不再依赖 Supabase 存储）、meta mobile-web-app-capable、密码框包 form；   /* v25: 2026-12-11 申论页签按题型分 24 类（题干关键词规则，index.html 内分类；data 文件未动）；v24: 2026-12-11 申论扩至 3,566 道（第二批 893 套已并入，范文全文改拆两文件 essay-fulltexts-1/2.json，须清旧缓存）；v23: 2026-12-11 申论写作扩至 181 道，data/essay-fulltexts.json 已更新（cache-first，须清旧缓存）；v22: 2026-12-05 课程页/解析回看/申论写作顶栏安全区（index.html §36：#view-player 裸 .crumb 加 env + html.android 兜底） — old v21 cache is purged on activation; images load from the user's own Supabase on first view, then cached here for offline use */
var PRECACHE = ['index.html', 'data/manifest.json'];
self.addEventListener('install', function (e) {
  e.waitUntil(caches.open(CACHE).then(function (c) { return c.addAll(PRECACHE); }).catch(function () {}));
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
  var isShizheng = url.indexOf('/data/shizheng.json') !== -1; /* 时政快照常更新：后台刷新，下次打开即新版，不用升缓存名 */
  if (isShizheng) {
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
    e.respondWith(fetch(e.request).catch(function () { return caches.match('index.html'); }));
  } else {
    e.respondWith(fetch(e.request).catch(function () { return caches.match(e.request); }));
  }
});
