// Keeps a copy of the app's own files, so it opens without a connection, and
// shows what the server pushes. With a connection the files always come from
// the network, so updates are never stale.
const CACHE = 'twofold-app-v2';
const OFFLINE_PAGE = 'offline.html';
// Loaded by a worker, which the page's own list doesn't include.
const ALWAYS = [OFFLINE_PAGE, './', 'sqlite3.wasm', 'drift_worker.js'];

const isApp = (url) => new URL(url).origin === self.location.origin;

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches.open(CACHE)
      .then((cache) => cache.addAll(ALWAYS.map((url) => new Request(url, { cache: 'reload' }))))
      .then(() => self.skipWaiting()),
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys()
      .then((names) => Promise.all(
        names.filter((name) => name.startsWith('twofold-') && name !== CACHE)
          .map((name) => caches.delete(name)),
      ))
      .then(() => self.clients.claim()),
  );
});

self.addEventListener('message', (event) => {
  const { keep } = event.data;
  if (!keep) return;
  event.waitUntil(
    caches.open(CACHE).then((cache) => Promise.all(
      keep.filter((url) => isApp(url) && !url.endsWith('/sw.js')).map(async (url) => {
        if (!(await cache.match(url))) await cache.add(url).catch(() => {});
      }),
    )),
  );
});

const fromNetwork = async (request) => {
  const response = await fetch(request);
  if (response.ok) {
    const copy = response.clone();
    caches.open(CACHE).then((cache) => cache.put(request, copy)).catch(() => {});
  }
  return response;
};

self.addEventListener('fetch', (event) => {
  const { request } = event;
  // Never anything of the couple's, in case the server has the same address.
  if (request.method !== 'GET' || request.headers.has('Authorization')) return;
  if (request.headers.has('Range') || !isApp(request.url)) return;
  event.respondWith((async () => {
    try {
      return await fromNetwork(request);
    } catch (error) {
      const kept = await caches.match(request, { ignoreSearch: request.mode === 'navigate' });
      if (kept) return kept;
      if (request.mode === 'navigate') return caches.match(OFFLINE_PAGE);
      throw error;
    }
  })());
});

self.addEventListener('push', (event) => {
  const { title, body, tag } = event.data.json();
  event.waitUntil(
    self.registration.showNotification(title, {
      body,
      tag,
      // A newer message replaces the last one, and still makes itself heard.
      renotify: Boolean(tag),
      icon: 'icons/Icon-192.png',
    }),
  );
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const { tag } = event.notification;
  event.waitUntil((async () => {
    const [open] = await self.clients.matchAll({ type: 'window' });
    if (!open) return self.clients.openWindow(tag ? `./?open=${encodeURIComponent(tag)}` : '.');
    open.postMessage({ opened: tag });
    return open.focus();
  })());
});
