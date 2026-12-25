// Keeps the app on the device, so it opens without a connection. Not used as
// it stands: tool/offline.js fills in the version and the files.
//
// Never a mix of two versions, and never an old one while there's a
// connection: each time the app is opened, the site is asked for its version.
// The same: everything comes from here. Newer: everything comes from the
// site, and the new version is stored behind it. No answer: from here.
const VERSION = '@VERSION@', ENGINE = '@ENGINE@';
// Each file with its SHA-256: for a minute after an update the site can answer
// with files of two versions, and a mix must never be kept.
const SUMS = {'@SUMS@': ''}, FILES = Object.keys(SUMS).filter(f => !f.startsWith('main.dart.')), BUILDS = ['main.dart.wasm', 'main.dart.mjs', 'main.dart.js'];
const CACHE = 'ptk-' + VERSION, NET = 'ptk-net', DRAWING = 'https://www.gstatic.com/flutter-canvaskit/';
const google = u => u.startsWith(DRAWING) || u.startsWith('https://fonts.gstatic.com/');
const here = f => new URL(f, registration.scope).href;

async function newest(ms) {
  if (navigator.onLine === false) return null;
  try {
    const r = await fetch(here('build.json'), { cache: 'no-store', signal: AbortSignal.timeout(ms) });
    return r.ok ? (await r.json()).v : null;
  } catch { return null; }
}

async function get(c, u) {
  const r = await fetch(u, google(u) ? { mode: 'cors', credentials: 'omit' } : { cache: 'no-cache' });
  if (!r.ok) throw Error(r.status + ' ' + u);
  const sum = SUMS[u.slice(here('').length)];
  if (u.startsWith(here('')) && sum) {
    const h = new Uint8Array(await crypto.subtle.digest('SHA-256', await r.clone().arrayBuffer()));
    if (btoa(String.fromCharCode(...h)) !== sum) throw Error('not of this version: ' + u);
  }
  await c.put(u, r);
}

/// The app's own code and the drawing engine: which ones depends on the
/// browser, so those come from what the page really used.
async function whole() {
  const c = await caches.open(CACHE), k = (await c.keys()).map(r => r.url);
  const has = f => k.includes(here(f));
  return has('') && (has('main.dart.js') || (has('main.dart.wasm') && has('main.dart.mjs'))) && k.some(u => u.startsWith(DRAWING) && u.endsWith('.wasm'));
}

addEventListener('install', e => e.waitUntil((async () => {
  const c = await caches.open(CACHE), had = new Set();
  for (const n of await caches.keys()) if (n.startsWith('ptk-') && n !== NET && n !== CACHE) for (const r of await (await caches.open(n)).keys()) had.add(r.url);
  const want = [...FILES, ...BUILDS.filter(f => had.has(here(f)))].map(here);
  for (const u of had) if (google(u)) want.push(u.startsWith(DRAWING) ? DRAWING + ENGINE + u.slice(u.indexOf('/', DRAWING.length)) : u);
  const q = [...new Set(want)];
  await Promise.all([0, 1, 2, 3].map(async () => { while (q.length) await get(c, q.shift()); }));
  // The site changed while this was going on: try again next time.
  if (await newest(8000) !== VERSION) { await caches.delete(CACHE); throw Error('changed meanwhile'); }
})()));

addEventListener('activate', e => e.waitUntil((async () => {
  for (const n of await caches.keys()) if (n.startsWith('ptk-') && n !== CACHE) await caches.delete(n);
  await clients.claim();
})()));

const fromNet = new Set();
const key = id => here('net/' + id);
async function onNet(id) {
  if (!id) return false;
  if (fromNet.has(id)) return true;
  return !!await (await caches.open(NET)).match(key(id));
}

async function open(e) {
  const id = e.resultingClientId, c = await caches.open(CACHE), now = await newest(2500), full = await whole();
  if (full && (now === VERSION || now === null)) return c.match(here(''));
  if (now !== VERSION && id) {
    fromNet.add(id);
    await (await caches.open(NET)).put(key(id), new Response(''));
  }
  try { return await fetch(e.request); } catch (x) {
    if (!full) throw x;
    fromNet.delete(id);
    await (await caches.open(NET)).delete(key(id));
    return c.match(here(''));
  }
}

async function file(e) {
  if (await onNet(e.clientId)) return fetch(e.request);
  const c = await caches.open(CACHE), hit = await c.match(e.request, { ignoreSearch: true, ignoreVary: true });
  return hit || fetch(e.request);
}

addEventListener('fetch', e => {
  const u = new URL(e.request.url), own = u.origin === location.origin;
  if (e.request.method !== 'GET' || (!own && !google(u.href))) return;
  if (own && (u.pathname.startsWith('/api/') || /\/(sw\.js|build\.json)$/.test(u.pathname))) return;
  if (e.request.mode === 'navigate') {
    if (own && (u.origin + u.pathname === here('') || u.origin + u.pathname === here('index.html'))) e.respondWith(open(e));
    return;
  }
  e.respondWith(file(e));
});

addEventListener('message', e => {
  if (e.data.go) return void skipWaiting();
  if (!e.data.used) return;
  e.waitUntil((async () => {
    let ok = await whole();
    if (!await onNet(e.source.id) && await newest(8000) === VERSION) {
      const c = await caches.open(CACHE), own = BUILDS.map(here);
      for (const u of e.data.used) if ((google(u) || own.includes(u)) && !await c.match(u)) await get(c, u);
      ok = await whole();
    }
    e.source.postMessage({ ready: ok });
  })().catch(() => {}));
});
