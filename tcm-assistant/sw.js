/* 中医助理题库 · 离线缓存 v2：页面网络优先，题库缓存优先 */
const CACHE = 'tcm-assistant-v2';
const ASSETS = ['./','./index.html','./style.css','./app.js','./training.html',
'./data/questions-0.js','./data/questions-1.js','./data/questions-2.js','./data/questions-3.js',
'./data/questions-4.js','./data/questions-5.js','./data/questions-6.js','./data/questions-7.js',
'./data/questions-8.js','./data/questions-9.js','/apple-touch-icon.png'];
self.addEventListener('install', (e) => { e.waitUntil(caches.open(CACHE).then(c => c.addAll(ASSETS)).then(() => self.skipWaiting())); });
self.addEventListener('activate', (e) => { e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim())); });
self.addEventListener('fetch', (e) => {
  if (e.request.method !== 'GET') return;
  const url = new URL(e.request.url);
  if (url.pathname.includes('/data/')) {
    e.respondWith(caches.match(e.request).then(c => c || fetch(e.request)));
  } else {
    e.respondWith(fetch(e.request).then(r => {
      const copy = r.clone();
      caches.open(CACHE).then(c => c.put(e.request, copy));
      return r;
    }).catch(() => caches.match(e.request)));
  }
});
