// Every build is atomic: existing tables finish on their cached engine version.
const prefix = "stackon:" + self.registration.scope + ":";
const version = prefix + VERSION;
const url = (path) => new URL(path, self.registration.scope).href;
const known = new Set(URLS.map(url));
self.addEventListener("install", (event) => {
  event.waitUntil(
    caches
      .open(version)
      .then((cache) =>
        cache.addAll(
          URLS.map((path) => new Request(url(path), { cache: "reload" })),
        ),
      ),
  );
});
self.addEventListener("activate", (event) => {
  event.waitUntil(
    (async () => {
      for (const key of await caches.keys())
        if (key.startsWith(prefix) && key !== version) await caches.delete(key);
      await self.clients.claim();
    })(),
  );
});
self.addEventListener("fetch", (event) => {
  const req = event.request;
  if (req.method !== "GET") return;
  const path = new URL(req.url);
  path.search = "";
  const target =
    path.href === self.registration.scope ? url("index.html") : path.href;
  if (!known.has(target)) return;
  event.respondWith(
    caches
      .open(version)
      .then(async (cache) => (await cache.match(target)) || fetch(req)),
  );
});
