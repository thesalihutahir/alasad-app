// Al-Asad Platform, iPhone (web) app: service worker.
// 1. Serves saved lectures, videos and books at <scope>offline/<key> from Cache
//    storage, with Range support so audio and video can seek offline.
// 2. Keeps a copy of the app itself so it opens without internet.
// 3. Shows push notifications and opens the right screen when one is tapped.
const OFFLINE = 'aef-offline';
const SHELL = 'aef-shell-v1';
const scope = self.registration.scope; // e.g. https://www.alasadfoundation.org/app/

self.addEventListener('install', (e) => {
  self.skipWaiting();
  e.waitUntil(caches.open(SHELL).then((c) => c.addAll(['./', 'index.html', 'manifest.json']).catch(() => {})));
});

self.addEventListener('activate', (e) => {
  e.waitUntil(
    caches.keys().then((keys) => Promise.all(keys.filter((k) => k.startsWith('aef-shell-') && k !== SHELL).map((k) => caches.delete(k)))).then(() => self.clients.claim()),
  );
});

async function offline(request) {
  const cache = await caches.open(OFFLINE);
  const hit = await cache.match(request.url);
  if (!hit) return new Response('Not saved', { status: 404 });
  const range = request.headers.get('range');
  if (!range) return hit;
  // "bytes=start-end": answer with just that part, as a media player expects.
  const blob = await hit.blob();
  const m = /bytes=(\d*)-(\d*)/.exec(range);
  const size = blob.size;
  let start = m && m[1] ? parseInt(m[1], 10) : 0;
  let end = m && m[2] ? parseInt(m[2], 10) : size - 1;
  if (m && !m[1] && m[2]) { start = Math.max(0, size - parseInt(m[2], 10)); end = size - 1; }
  if (start >= size || end < start) return new Response(null, { status: 416, headers: { 'Content-Range': `bytes */${size}` } });
  end = Math.min(end, size - 1);
  return new Response(blob.slice(start, end + 1), {
    status: 206,
    headers: {
      'Content-Type': hit.headers.get('Content-Type') || 'application/octet-stream',
      'Content-Length': String(end - start + 1),
      'Content-Range': `bytes ${start}-${end}/${size}`,
      'Accept-Ranges': 'bytes',
    },
  });
}

self.addEventListener('fetch', (e) => {
  const req = e.request;
  if (req.method !== 'GET' || !req.url.startsWith(scope)) return; // the website, APIs and other sites go straight to the network
  if (req.url.startsWith(scope + 'offline/')) {
    e.respondWith(offline(req));
    return;
  }
  // The app's own files: use the network when there is one (so updates arrive), the saved copy when not.
  e.respondWith(
    fetch(req)
      .then((res) => {
        if (res.ok && res.type === 'basic') {
          const copy = res.clone();
          caches.open(SHELL).then((c) => c.put(req, copy));
        }
        return res;
      })
      .catch(() => caches.match(req).then((hit) => hit || caches.match(scope))),
  );
});

// Push: the website sends {title, body, image?, path?}.
self.addEventListener('push', (e) => {
  let d = {};
  try { d = e.data ? e.data.json() : {}; } catch (_) { d = { title: 'Al-Asad', body: e.data ? e.data.text() : '' }; }
  e.waitUntil(
    self.registration.showNotification(d.title || 'Al-Asad Platform', {
      body: d.body || '',
      image: d.image || undefined,
      icon: scope + 'icons/Icon-192.png',
      badge: scope + 'icons/Icon-192.png',
      data: { path: d.path || '/notifications', title: d.title || '', body: d.body || '', image: d.image || '' },
    }),
  );
});

self.addEventListener('notificationclick', (e) => {
  e.notification.close();
  const data = e.notification.data || {};
  const target = scope + '?open=' + encodeURIComponent(data.path || '/notifications');
  e.waitUntil(
    self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then((list) => {
      for (const c of list) {
        if (c.url.startsWith(scope)) {
          c.postMessage({ aefOpen: data.path || '/notifications', aefPush: data });
          return c.focus();
        }
      }
      return self.clients.openWindow(target);
    }),
  );
});
