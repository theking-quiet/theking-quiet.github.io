/* 妇产科主治题库 · 离线缓存（v2） */
const CACHE = 'obgyn-assistant-v2';
const ASSETS = [
  './',
  './index.html',
  './style.css',
  './app.js',
  './data/manifest.json',
  './data/knowledge.js',
  './data/questions-0.js',
  './data/questions-1.js',
  './data/questions-2.js',
  './data/questions-3.js',
  './data/questions-4.js',
  './data/questions-5.js',
  './data/questions-6.js',
  './data/questions-7.js',
  './data/questions-8.js',
  './data/questions-9.js',
  './data/questions-10.js',
  './data/questions-11.js',
  './data/questions-12.js',
  './data/questions-13.js',
  './data/questions-14.js',
  './data/questions-15.js',
  './data/questions-16.js',
  './data/questions-17.js',
  './data/questions-18.js',
  './data/questions-19.js',
  './data/questions-20.js',
  './data/questions-21.js',
  './data/questions-22.js',
  './data/questions-23.js',
  './data/questions-24.js'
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
