// The faster-frames trial (web/frames.js) in a real browser, as Chrome on
// Android: the app runs on the worker's beats, looks the same, a finger moves
// a piece, it turns with the phone, and it copes when the worker is silent or
// breaks. (Whether it beats 60 only a phone can say: Settings, How fast is it?)
//   node tool/serve.js & node tool/frames/check.js [url] [--framed]
// --framed: drawing without its own thread, as inside the Dingo Digital app.
// The other two: nested.js (inside another page), sim.js (even steps at 120).
const { chromium } = require('playwright');
const framed = process.argv.includes('--framed'), url = process.argv.slice(2).find(a => !a.startsWith('--')) || 'http://localhost:8123';
const UA = 'Mozilla/5.0 (Linux; Android 16; Pixel 9 Pro) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Mobile Safari/537.36';
let bad = 0;
const say = (ok, what, more = '') => { if (!ok) bad++; console.log(ok ? 'ok  ' : 'BAD ', what, ok ? '' : more); };
const W = 390, H = 844;
const open = async (b, on, change, ua = UA) => {
  const ctx = await b.newContext({ viewport: { width: W, height: H }, userAgent: ua, hasTouch: true }), page = await ctx.newPage(), errors = [];
  page.on('pageerror', e => errors.push(String(e)));
  if (change) await page.route('**/frames.js', async r => { const a = await r.fetch(), was = await a.text(), now = change(was); if (was === now) say(false, 'the check changes frames.js'); await r.fulfill({ response: a, body: now }); });
  if (framed) await page.route(u => u.href === url + '/', async r => { const a = await r.fetch(), h = { ...a.headers() }; delete h['cross-origin-opener-policy']; delete h['cross-origin-embedder-policy']; await r.fulfill({ response: a, headers: h }); });
  await page.addInitScript(on => { if (sessionStorage.seeded) return; sessionStorage.seeded = 1; if (on) localStorage.setItem('ptk.frames', 'on'); }, on);
  await page.goto(url + '/'); await page.waitForTimeout(6000);
  return { ctx, page, errors, state: () => page.evaluate(() => ({ ...window.fasterFrames, set: 0 })) };
};
// The share of pixels far apart.
const apart = (page, a, b) => page.evaluate(async ([a, b]) => {
  const px = async s => { const i = await createImageBitmap(new Blob([Uint8Array.from(atob(s), c => c.charCodeAt(0))])), c = new OffscreenCanvas(i.width, i.height).getContext('2d'); c.drawImage(i, 0, 0); return c.getImageData(0, 0, i.width, i.height).data; };
  const [x, y] = [await px(a), await px(b)]; if (x.length !== y.length) return 1;
  let n = 0; for (let i = 0; i < x.length; i += 4) if (Math.abs(x[i] - y[i]) + Math.abs(x[i + 1] - y[i + 1]) + Math.abs(x[i + 2] - y[i + 2]) > 60) n++;
  return n / (x.length / 4);
}, [a.toString('base64'), b.toString('base64')]);
const same = async (a, b) => apart(a, await a.screenshot(), await b.screenshot());
const played = p => p.evaluate(() => JSON.parse(JSON.parse(localStorage.getItem('flutter.current') || '"null"'))?.m || '');

(async () => {
  const b = await chromium.launch({ args: ['--enable-unsafe-swiftshader'] });
  const [plain, fast, iphone] = await Promise.all([open(b, false), open(b, true), open(b, false, null, 'Mozilla/5.0 (iPhone) Safari/604.1')]);
  let s = await plain.state(); say(s.offered && !s.on && s.shown === 0, 'off unless chosen, offered on Android', JSON.stringify(s));
  s = await iphone.state(); say(!s.offered && !s.on, 'not offered elsewhere', JSON.stringify(s)); await iphone.ctx.close();
  s = await fast.state(); say(s.on && s.clock === 'worker' && s.shown > 0, 'on: beats and pictures through the worker', JSON.stringify(s));
  let d = await same(plain.page, fast.page); say(d < .02, 'home looks the same', d);
  // Into a game, through the swipe.
  for (const x of [plain, fast]) await x.page.touchscreen.tap(195, 646);
  await fast.page.waitForTimeout(3500);
  d = await same(plain.page, fast.page); say(d < .02, 'a game looks the same', d);
  // A finger drags the pawn e2 to e4. The board is as wide as the screen, under a 48 px bar.
  const cdp = await fast.ctx.newCDPSession(fast.page), put = (type, y) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: y === null ? [] : [{ x: W / 8 * 4.5, y }] });
  const y2 = 48 + W / 8 * 6.5, y4 = 48 + W / 8 * 4.5, had = (await fast.state()).moves;
  await fast.page.evaluate(() => { window.ys = []; addEventListener('pointermove', e => { if (!e.isTrusted) ys.push([e.timeStamp, e.clientY]); }); });
  await put('touchStart', y2);
  for (let i = 1; i <= 24; i++) { await put('touchMove', y2 + (y4 - y2) * i / 24); await fast.page.waitForTimeout(12); }
  await fast.page.waitForTimeout(80); await put('touchEnd', null); await fast.page.waitForTimeout(1500);
  const ys = await fast.page.evaluate(() => ys);
  say((await fast.state()).moves - had > 5 && ys.every((p, i) => !i || p[0] > ys[i - 1][0]) && Math.abs(ys.at(-1)?.[1] - y4) < 5, 'a finger: moves in order, to where it let go', JSON.stringify(ys));
  const m = await played(fast.page); say(m.startsWith('e2e4'), 'the dragged pawn is on e4', m);
  s = await fast.state(); say(s.hz > 40, 'it knows its rate', JSON.stringify(s));
  // The computer has answered: nothing moves, nothing is drawn.
  await fast.page.waitForTimeout(3500);
  const n = (await fast.state()).shown; await fast.page.waitForTimeout(1500);
  say((await fast.state()).shown - n < 3, 'a still page draws nothing', (await fast.state()).shown - n);
  // Turned on its side and back.
  await fast.page.setViewportSize({ width: H, height: W }); await fast.page.waitForTimeout(1500);
  const side = await fast.page.screenshot(); await fast.page.waitForTimeout(500);
  say(await apart(fast.page, side, await fast.page.screenshot()) < .01, 'turned on its side: steady');
  await fast.page.screenshot({ path: '/tmp/shots/frames-side.png' });
  say(!fast.errors.length, 'no errors', fast.errors.join('\n'));
  await fast.ctx.close(); await plain.ctx.close();
  // A worker that never beats, and one that breaks.
  const [mute, broken] = await Promise.all([
    open(b, true, js => js.replace('postMessage({ t: performance.timeOrigin', 'if (0) $&')),
    open(b, true, js => js.replace('} else if (m.picture) {', '$& throw new Error("broken");')),
  ]);
  const was = await mute.page.screenshot(); await mute.page.touchscreen.tap(195, 646); await mute.page.waitForTimeout(3500);
  s = await mute.state(); d = await apart(mute.page, was, await mute.page.screenshot());
  say(s.clock === 'page' && d > .05, 'a silent worker: the page carries on', JSON.stringify(s) + d);
  s = await broken.state();
  say(!s.on && await broken.page.evaluate(() => localStorage.getItem('ptk.frames')) === 'off' && await broken.page.evaluate(() => document.documentElement.dataset.app) === 'on', 'a broken worker: off, and the app starts again', JSON.stringify(s));
  await b.close(); process.exit(bad ? 1 : 0);
})().catch(e => { console.error(e.message); process.exit(1); });
