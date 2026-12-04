/* 考公上岸 · 100天冲刺 — offline cache */
var CACHE = 'kaogong100-v2';   /* v2: 2026-12-04 GongkaoNaoku merge (data + graphic banks, math formula fix) — old v1 cache is purged on activation; images load from the user's own Supabase on first view, then cached here for offline use */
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
  var url = e.request.url;
  var isData = url.indexOf('/data/') !== -1;
  var isImg = url.indexOf('supabase.co/storage/v1/object/public/kaogong-img/') !== -1;
  if (isData || isImg) {
    e.respondWith(caches.match(e.request).then(function (hit) {
      if (hit) return hit;
      return fetch(e.request).then(function (res) {
        var copy = res.clone();
        caches.open(CACHE).then(function (c) { c.put(e.request, copy); });
        return res;
      });
    }));
  } else {
    e.respondWith(fetch(e.request).catch(function () { return caches.match(e.request); }));
  }
});
