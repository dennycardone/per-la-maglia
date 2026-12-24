// Per la Maglia — service worker: the game works offline after the first visit.
const CACHE = "perlamaglia-v102";
const CORE = ["./", "./index.html", "./manifest.webmanifest", "./icon-192.png", "./icon-512.png",
  "./fonts/bigshouldersdisplay.woff", "./fonts/barlowcondensed-Medium.woff", "./fonts/barlowcondensed-SemiBold.woff", "./fonts/barlowcondensed-Bold.woff",
  "./fonts/barlow-Regular.woff", "./fonts/barlow-Medium.woff", "./fonts/barlow-SemiBold.woff",
  "./audio/stadio.mp3", "./audio/gol.mp3"];

self.addEventListener("install", e => {
  e.waitUntil(caches.open(CACHE).then(c => c.addAll(CORE)).then(() => self.skipWaiting()));
});
self.addEventListener("activate", e => {
  e.waitUntil(caches.keys().then(keys => Promise.all(keys.filter(k => k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});
self.addEventListener("fetch", e => {
  const req = e.request;
  if (req.method !== "GET") return;
  const url = new URL(req.url);
  // the page itself: try the network first so updates arrive, fall back to the cache offline
  if (req.mode === "navigate") {
    // only good answers replace the offline copy (a server error page must never become the offline game)
    // only the game page is stored as the offline copy; privacy and terms pages are cached under their own name
    const root = new URL(self.registration.scope).pathname, isGame = url.pathname === root || url.pathname === root + "index.html";
    const key = isGame ? "./index.html" : req;
    const net = fetch(req, { cache: "no-store" });
    // the whole page must be here: a connection that opens and then stalls would leave the game on its icon
    const full = net.then(async r => { const c = r.clone(); await r.clone().blob(); if (r.ok && !r.redirected) await caches.open(CACHE).then(k => k.put(key, c)); return r; });
    e.waitUntil(full.catch(() => {}));
    // with a copy on the phone the network has 3 seconds, then the copy opens (the new version is stored for the next time)
    e.respondWith(caches.match(key).then(hit => !hit ? net
      : Promise.race([full.then(r => r.ok ? r : hit).catch(() => hit), new Promise(ok => setTimeout(ok, 3000, hit))])));
    return;
  }
  // the tutorial video is streamed in pieces by the browser itself: never through this cache
  if (url.origin === location.origin && url.pathname.indexOf("/video/") >= 0) return;
  // own files: cache first, refresh in the background
  if (url.origin === location.origin) {
    e.respondWith(caches.match(req).then(hit => {
      const net = fetch(req).then(r => { if (r.ok || r.type === "opaque") { const copy = r.clone(); caches.open(CACHE).then(c => c.put(req, copy)); } return r; }).catch(() => hit);
      return hit || net;
    }));
  }
});
