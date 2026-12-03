/* 妇产科主治题库 · 离线缓存（v1） */
const CACHE = 'obgyn-assistant-v1';
const ASSETS = [
  './',
  './index.html',
  './style.css',
  './app.js',
  './data/manifest.json',
  './data/questions-0.js',
  './data/questions-1.js',
  './data/questions-2.js',
  './data/questions-3.js',
];
self.addEventListener('install', (event) => {
  event.waitUntil(
    caches.open(CACHE).then((cache) => cache.addAll(ASSETS)).then(() => self.skipWaiting())
  );
});
self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});
self.addEventListener('fetch', (event) => {
  if (event.request.method !== 'GET') return;
  event.respondWith(
    caches.match(event.request).then((cached) => cached || fetch(event.request))
  );
});
