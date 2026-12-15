// Caches the app shell so the app opens with no internet. Lyrics live in IndexedDB.
const CACHE = 'milim-v5';
const SHELL = ['./', './index.html', './app.js', './manifest.json', './icon.svg','./icon-180.png','./icon-512.png'];
self.addEventListener('install', e => {
  e.waitUntil(caches.open(CACHE).then(c => c.addAll(SHELL)).then(() => self.skipWaiting()));
});
self.addEventListener('activate', e => {
  e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});
self.addEventListener('fetch', e => {
  const url = new URL(e.request.url);
  if (url.origin !== location.origin) return; // Spotify / LRCLIB go to the network
  // Network first, so a new version shows at once; the cache is the fallback with no internet.
  e.respondWith(
    fetch(e.request).then(r => {
      if (r.ok && e.request.method === 'GET') { const c = r.clone(); caches.open(CACHE).then(k => k.put(e.request, c)); }
      return r;
    }).catch(() => caches.match(e.request, { ignoreSearch: true }).then(r => r || caches.match('./index.html')))
  );
});
