// Does it open and play without a connection, and never stay on an old
// version? In a real browser, on a copy of build/web, about a minute:
//   node tool/offline_check.js [folder for pictures]
const { chromium } = require('playwright'), { spawn } = require('child_process'), fs = require('fs'), os = require('os'), path = require('path'), net = require('net');
const out = process.argv[2] || '/tmp/shots', site = fs.mkdtempSync(path.join(os.tmpdir(), 'ptk-site-')), port = 8194, url = `http://localhost:${port}/`;
fs.mkdirSync(out, { recursive: true });
fs.cpSync(path.join(__dirname, '../build/web'), site, { recursive: true });
let bad = 0, server;
const say = (ok, what, more = '') => { bad |= !ok; console.log(ok ? 'ok  ' : 'FAIL', what, ok ? '' : more); };
const wait = ms => new Promise(r => setTimeout(r, ms));
const until = async (f, ms = 30000) => { for (const end = Date.now() + ms; Date.now() < end; await wait(150)) { const v = await f().catch(() => null); if (v) return v; } return null; };
const up = () => new Promise(r => { server = spawn('node', [path.join(__dirname, 'serve.js'), port], { env: { ...process.env, SITE: site } }); server.stdout.once('data', r); server.stderr.on('data', d => /Error/.test(d) && console.log(String(d))); });
const down = () => new Promise(r => { server.once('exit', r); server.kill(); });
(async () => {
  await up();
  const b = await chromium.launch();
  // Which way to the home screen each device is shown.
  const safari = 'AppleWebKit/605.1.15 (KHTML, like Gecko)', phone = 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_6 like Mac OS X) ' + safari, mac = 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) ';
  const chrome = 'AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0';
  for (const [name, ua, want, o = {}] of [
    ['iPhone, Safari', phone + ' Version/18.6 Mobile/15E148 Safari/604.1', 'ios'],
    ['iPhone, Chrome', phone + ' CriOS/140.0 Mobile/15E148 Safari/604.1', 'ios-other'],
    ['iPhone, inside Instagram', phone + ' Mobile/15E148 Instagram 390.0', ''],
    ['iPad', mac + safari + ' Version/18.6 Safari/605.1.15', 'ios', { touch: 5 }],
    ['Mac, Safari', mac + safari + ' Version/18.6 Safari/605.1.15', 'mac'],
    ['Mac, old Safari', mac + safari + ' Version/16.4 Safari/605.1.15', ''],
    ['Mac, Chrome', mac + chrome + ' Safari/537.36', '', {}],
    ['Mac, Chrome, once it offers', mac + chrome + ' Safari/537.36', 'desktop', { ask: true }],
    ['Android, Chrome, once it offers', 'Mozilla/5.0 (Linux; Android 10; K) ' + chrome + ' Mobile Safari/537.36', 'android', { ask: true }],
    ['Android, Firefox', 'Mozilla/5.0 (Android 15; Mobile; rv:142.0) Gecko/142.0 Firefox/142.0', 'firefox'],
    ['iPhone, from the home screen', phone + ' Mobile/15E148 Safari/604.1', '', { apart: true }],
  ]) {
    const c = await b.newContext({ userAgent: ua, serviceWorkers: 'block' }), q = await c.newPage();
    await q.addInitScript(o => {
      Object.defineProperty(navigator, 'maxTouchPoints', { get: () => o.touch || 0 });
      if (o.apart) Object.defineProperty(navigator, 'standalone', { get: () => true });
    }, o);
    await q.route(/\.(wasm|mjs)$|main\.dart/, r => r.abort());
    await q.goto(url, { waitUntil: 'domcontentloaded' });
    if (o.ask) await q.evaluate(() => window.dispatchEvent(Object.assign(new Event('beforeinstallprompt', { cancelable: true }), { prompt: async () => {}, userChoice: Promise.resolve({ outcome: 'accepted' }) })));
    const got = await q.evaluate(() => window.ptk.way());
    say(got === want, name + ': ' + (want || 'nothing'), got);
    if (name.startsWith('Android, Chrome')) say(await q.evaluate(async () => await window.ptk.add() && window.ptk.way() === ''), 'added: not offered again');
    await c.close();
  }
  const x = await b.newContext({ viewport: { width: 390, height: 844 }, hasTouch: true }), p = await x.newPage(), errors = [];
  p.on('pageerror', e => errors.push(String(e)));
  let from = {};
  p.on('response', r => { if (r.url().startsWith('http')) from[r.url().replace(url, '/')] = r.fromServiceWorker(); });
  const on = () => p.waitForSelector('html[data-app=on]', { state: 'attached', timeout: 40000 }).then(() => true, () => false);
  const ready = ms => until(() => p.evaluate(() => window.ptk.offline === 'yes'), ms);
  const v = () => p.evaluate(() => fetch('version.json').then(r => r.json()));
  await p.goto(url);
  say(await on(), 'the first visit');
  say(await ready(), 'ready for use without a connection', await p.evaluate(() => window.ptk.offline));

  // The same version, connected: nothing comes from the site.
  from = {};
  await p.reload(); await on(); await wait(3000);
  const loud = Object.entries(from).filter(([, sw]) => !sw).map(([u]) => u);
  say(from['/main.dart.wasm'] === true && !loud.length, 'the next visit starts from the device', loud.join(' '));

  // No connection at all, a new page: a game against the engine.
  await x.setOffline(true); await down();
  await p.reload();
  say(await on(), 'opens without a connection');
  say(await p.evaluate(() => crossOriginIsolated), 'as well shut off as online');
  await wait(2500);
  await p.evaluate(() => document.querySelector('flt-semantics-placeholder')?.click()); await wait(500);
  const find = t => p.evaluate(t => { const r = [...document.querySelectorAll('flt-semantics')].filter(e => (e.getAttribute('aria-label') || e.textContent).trim() === t).map(e => e.getBoundingClientRect()).sort((a, b) => b.width - a.width)[0]; return r && [r.x + r.width / 2, r.y + r.height / 2]; }, t);
  const at = await until(() => find('Play'));
  if (at) await p.mouse.click(...at);
  const board = await until(() => p.evaluate(() => { const e = [...document.querySelectorAll('flt-semantics')].filter(e => /^Chess board/.test(e.getAttribute('aria-label') || e.textContent)).pop(), r = e?.getBoundingClientRect(); return r && [r.x, r.y, r.width]; }));
  await wait(2500);
  if (board) for (const [f, r] of [[4.5, 6.5], [4.5, 4.5]]) { await p.mouse.click(board[0] + f * board[2] / 8, board[1] + r * board[2] / 8); await wait(250); }
  const moves = () => p.evaluate(() => (JSON.parse(JSON.parse(localStorage.getItem('flutter.current') || 'null') || 'null')?.m || '').split(' ').filter(Boolean).length);
  say(await until(async () => await moves() === 2), 'the engine answers a move without a connection', String(await moves()));
  await p.screenshot({ path: `${out}/offline.png` });

  // A new version on the site: seen at once, then kept in its place.
  const f = path.join(site, 'version.json'), next = { ...JSON.parse(fs.readFileSync(f)), version: 'next' };
  fs.writeFileSync(f, JSON.stringify(next));
  await up(); await x.setOffline(false);
  from = {};
  await p.reload(); await on();
  say((await v()).version === 'next', 'a new version shows at the first visit');
  say(await until(async () => (await p.evaluate(() => caches.keys())).filter(k => k !== 'ptk-net').length === 1 && await p.evaluate(async () => { const k = (await caches.keys()).find(k => k !== 'ptk-net'); return (await (await (await caches.open(k)).match('/version.json')).json()).version === 'next'; })), 'and takes the old one’s place on the device');
  say(await ready(), 'ready again');
  await x.setOffline(true); await down();
  await p.reload();
  say(await on() && (await v()).version === 'next', 'the new version opens without a connection');

  // Right after an update the site can mix two versions: a mix is never kept,
  // and a start that fails tries again by itself.
  await up();
  const y = await b.newContext(), q = await y.newPage(), one = path.join(site, 'version.json'), good = fs.readFileSync(one);
  fs.writeFileSync(one, good + ' ');
  await q.goto(url); await q.waitForSelector('html[data-app=on]', { state: 'attached', timeout: 40000 });
  await wait(9000);
  say(await q.evaluate(async () => window.ptk.offline === 'no' && !(await navigator.serviceWorker.getRegistration())?.active), 'a mix of two versions isn’t kept');
  fs.writeFileSync(one, good);
  await q.reload();
  say(await until(() => q.evaluate(() => window.ptk.offline === 'yes')), 'and the whole one is, next time');
  await y.close();
  const z = await b.newContext({ serviceWorkers: 'block' }), w = await z.newPage();
  let mixed = 1;
  await w.route('**/main.dart.mjs', async r => mixed-- > 0 ? r.fulfill({ contentType: 'text/javascript', body: 'export const compileStreaming = async () => { throw new WebAssembly.LinkError("mix"); }; export const instantiate = compileStreaming;' }) : r.continue());
  await w.goto(url);
  say(await w.waitForSelector('html[data-app=on]', { state: 'attached', timeout: 25000 }).then(() => true, () => false) && mixed < 0, 'a start with a mix tries again by itself');
  await z.close(); await down();

  // A connection that never answers (a train, a hotel): not held up for long.
  await x.setOffline(false);
  const mute = net.createServer(() => {}).listen(port);
  await wait(200);
  const t = Date.now();
  await p.reload({ waitUntil: 'commit' });
  const ok = await on(), took = Date.now() - t;
  say(ok && took < 9000, `opens in ${(took / 1000).toFixed(1)} s when the site doesn’t answer`);
  mute.close();
  say(!errors.length, 'no errors', errors.slice(0, 3).join(' | '));
  await b.close();
  fs.rmSync(site, { recursive: true });
  process.exit(bad);
})();
