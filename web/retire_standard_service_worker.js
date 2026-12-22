// Replacement at the retired /app/flutter_service_worker.js URL. It releases
// cached standard-client tabs so they can reach the server's /agent/ redirect.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    await Promise.all(['flutter-app-manifest', 'flutter-temp-cache',
      'flutter-app-cache'].map((name) => caches.delete(name)));
    await self.registration.unregister();
    const windows = await self.clients.matchAll({type: 'window', includeUncontrolled: true});
    await Promise.all(windows.filter((client) =>
      new URL(client.url).pathname.startsWith('/app/'))
      .map((client) => client.navigate('/agent/')));
  })());
});
