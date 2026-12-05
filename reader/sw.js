/* 阅读 · Service Worker
 * 缓存版本：v5（每次改动缓存内容时递增版本号，例如 v2、v3……）
 * 策略：安装时预缓存应用壳；运行时缓存优先、网络兜底。
 * 注意：Capacitor 的 iOS WebView 里 Service Worker 行为与 Safari 略有差异，
 * 离线能力以真机实测为准，不要只信桌面浏览器。
 */
var CACHE_NAME = 'reader-v5';
var CORE_ASSETS = [
  './',
  './index.html',
  './app.js',
  './sources.js',
  './cap-plugins.js',
  './fonts-catalog.js',
  './vendor/jszip.min.js',
  './vendor/epub.js',
  './vendor/cap/capacitor-umd.js',
  './vendor/cap/capacitor-core.js',
  './vendor/cap/file-picker/index.js',
  './vendor/cap/file-picker/web.js',
  './vendor/cap/file-picker/definitions.js',
  './vendor/cap/filesystem/index.js',
  './vendor/cap/filesystem/web.js',
  './vendor/cap/filesystem/definitions.js',
  './vendor/cap/app/index.js',
  './vendor/cap/app/web.js',
  './vendor/cap/app/definitions.js'
];

self.addEventListener('install', function (event) {
  event.waitUntil(
    caches.open(CACHE_NAME).then(function (cache) {
      return cache.addAll(CORE_ASSETS);
    }).then(function () {
      return self.skipWaiting();
    })
  );
});

self.addEventListener('activate', function (event) {
  event.waitUntil(
    caches.keys().then(function (keys) {
      return Promise.all(keys.map(function (key) {
        if (key !== CACHE_NAME) return caches.delete(key);
      }));
    }).then(function () {
      return self.clients.claim();
    })
  );
});

self.addEventListener('fetch', function (event) {
  if (event.request.method !== 'GET') return;
  event.respondWith(
    caches.match(event.request, { ignoreSearch: true }).then(function (cached) {
      return cached || fetch(event.request).then(function (response) {
        // 只缓存同源的成功响应；书籍文件本身不进 SW 缓存（走 IndexedDB/文件系统，见 README）
        if (response.ok && new URL(event.request.url).origin === self.location.origin) {
          var copy = response.clone();
          caches.open(CACHE_NAME).then(function (cache) {
            cache.put(event.request, copy);
          });
        }
        return response;
      }).catch(function () {
        return cached;
      });
    })
  );
});
