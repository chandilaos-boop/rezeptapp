const CACHE_NAME = 'rezept-app-v4';
const ASSETS = [
  './',
  './index.html',
  './manifest.webmanifest',
  './icons/icon.svg',
  './styles/main.css',
  './src/app.js',
  './src/data/nutritionDb.js',
  './src/data/sampleRecipes.js',
  './src/lib/markdown.js',
  './src/lib/scaling.js',
  './src/lib/nutrition.js',
  './src/lib/storage.js',
  './src/lib/wakelock.js',
  './src/lib/timers.js',
  './src/lib/importer.js',
  './src/ui/icons.js',
  './images/spaghetti-bolognese.jpg',
  './images/thai-red-curry.jpg',
  './images/kaiserschmarrn.jpg',
  './images/shakshuka.jpg'
];

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches.open(CACHE_NAME).then((cache) => cache.addAll(ASSETS)).catch(() => {})
  );
  self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    (async () => {
      const keys = await caches.keys();
      const hadOldCache = keys.some((k) => k !== CACHE_NAME);
      await Promise.all(keys.filter((k) => k !== CACHE_NAME).map((k) => caches.delete(k)));
      await self.clients.claim();
      if (hadOldCache) {
        const clients = await self.clients.matchAll({ type: 'window' });
        for (const client of clients) {
          client.navigate(client.url).catch(() => {});
        }
      }
    })()
  );
});

// Network-first strategy: always show latest version when connected, fall back to cache offline
self.addEventListener('fetch', (event) => {
  const url = new URL(event.request.url);
  if (event.request.method !== 'GET' || url.pathname.startsWith('/api/') || url.origin !== self.location.origin) {
    return;
  }
  event.respondWith(
    fetch(event.request)
      .then((res) => {
        if (res && res.status === 200 && res.type === 'basic') {
          const clone = res.clone();
          caches.open(CACHE_NAME).then((cache) => cache.put(event.request, clone));
        }
        return res;
      })
      .catch(() => caches.match(event.request))
  );
});
