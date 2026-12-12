// Revalidate mutable player files and navigations; do not keep an offline cache.
self.addEventListener('install', event => event.waitUntil(self.skipWaiting()));
self.addEventListener('activate', event => event.waitUntil(self.clients.claim()));
self.addEventListener('fetch', event => {
  const url = new URL(event.request.url);
  const scope = new URL(self.registration.scope);
  if (event.request.method !== 'GET' || url.origin !== scope.origin) return;
  if (event.request.mode === 'navigate' ||
      url.pathname.startsWith(scope.pathname + 'assets/player/addon/') ||
      url.pathname.startsWith(scope.pathname + 'documentation/')) {
    event.respondWith(fetch(event.request, {cache: 'no-cache'}));
  }
});
