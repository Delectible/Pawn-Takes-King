// What does the app draw, and does anything hold it up? Goes through it with
// 100 games saved and the processor slowed four times, and says for each step:
//   frames   pictures drawn (at rest there should be next to none)
//   draws    calls to the graphics chip for each of them
//   new      programs the chip had to build (each can be a late frame)
//   busy     ms of work on the main thread
//   longest  its longest standstill, ms
//   node tool/serve.js & node tool/smooth_check.js [url] [--framed]
// --framed: as inside the Dingo Digital app, where drawing has no thread of
// its own. Compare runs with each other: these aren't a phone's milliseconds
// (no graphics chip here), but the counts are the same everywhere.
// --hot: names the busiest functions of the heaviest steps (build with
// --no-strip-wasm). --looking: only home and the lists, while it looks through
// games just brought in. Counting by graphics call learnt from Duel's tool/web/draws.cjs.
const { chromium } = require('playwright');
const framed = process.argv.includes('--framed'), hot = process.argv.includes('--hot'), looking = process.argv.includes('--looking'), url = process.argv.slice(2).find(a => !a.startsWith('--')) || 'http://localhost:8123';
const legs = 'e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f8e7 f1e1 b7b5 a4b3 d7d6 c2c3 e8g8 h2h3 c6a5 b3c2 c7c5 d2d4 d8c7 b1d2 c5d4 c3d4 a5c6 d2b3 a6a5 c1e3 a5a4 b3d2 c8d7 a1c1 c7b7 d2f1 f8c8 f1g3 e7f8 c2b1 h7h6'.split(' ');
const hook = `;(() => { const G = self.WebGL2RenderingContext, O = self.OffscreenCanvas; if (!G || self.gl) return;
  const c = self.gl = { frames: 0, draws: 0, links: 0 };
  const on = (o, k, f) => { const was = o[k]; if (was) o[k] = function (...a) { f(this); return was.apply(this, a); }; };
  for (const k of ['drawArrays', 'drawElements', 'drawArraysInstanced', 'drawElementsInstanced', 'drawRangeElements']) on(G.prototype, k, () => c.draws++);
  on(G.prototype, 'linkProgram', () => c.links++);
  if (O) on(O.prototype, 'transferToImageBitmap', () => c.frames++);
  const cib = self.createImageBitmap; self.createImageBitmap = function (s, ...a) { if (O && s instanceof O) c.frames++; return cib.call(self, s, ...a); };
})();`;
(async () => {
  const b = await chromium.launch({ args: ['--enable-unsafe-swiftshader'] }), p = await (await b.newContext({ viewport: { width: 390, height: 844 }, hasTouch: true })).newPage();
  // Flutter's drawing code, counted; served by us, so its thread has it too.
  await p.route(/skwasm[^/]*\.js$/, async r => { const a = await r.fetch(); await r.fulfill({ response: a, body: hook + await a.text() }); });
  if (framed) await p.route(u => u.href === url + '/' || u.href === url, async r => { const a = await r.fetch(), h = { ...a.headers() }; delete h['cross-origin-opener-policy']; delete h['cross-origin-embedder-policy']; await r.fulfill({ response: a, headers: h }); });
  await p.addInitScript(({ legs, looking }) => {
    if (!localStorage.getItem('flutter.brought')) {
      const put = (k, v) => localStorage.setItem('flutter.' + k, JSON.stringify(JSON.stringify(v)));
      // Shuffled back and forth to a usual length.
      const tail = ['g1h2', 'c8b8', 'h2g1', 'b8c8'], m = [...legs, ...Array(9).fill(tail).flat()];
      put('brought', [...Array(100)].map((_, i) => ({ id: 'b' + i, at: 1766e9 - i * 36e5, w: true, l: 0, m: m.join(' '), r: i % 2 ? 'won' : 'lost', o: 'Ruy Lopez', n: [], s: 'Chess.com', e: 1100, y: 1100, p: 'rapid', k: !looking, g: [] })));
    }
    window.gaps = []; let last = performance.now();
    const f = t => { const n = performance.now(); window.gaps.push([n, n - last]); last = n; requestAnimationFrame(f); }; requestAnimationFrame(f);
  }, { legs, looking });
  p.on('pageerror', e => console.log('error', String(e)));
  await p.goto(url); await p.waitForSelector('html[data-app=on]', { state: 'attached', timeout: 40000 });
  await p.waitForTimeout(2500);
  await p.evaluate(() => document.querySelector('flt-semantics-placeholder')?.click()); await p.waitForTimeout(800);
  console.log(await p.evaluate(() => crossOriginIsolated) ? 'drawing on its own thread' : 'drawing on the main thread');
  const cdp = await p.context().newCDPSession(p); await cdp.send('Emulation.setCPUThrottlingRate', { rate: 4 }); await cdp.send('Performance.enable');
  const find = (t, wide) => p.evaluate(([t, wide]) => {
    const e = [...document.querySelectorAll('flt-semantics')].filter(e => (e.getAttribute('aria-label') || [...e.childNodes].filter(n => n.nodeType === 3 || n.nodeName === 'SPAN').map(n => n.textContent).join('')).split('\n').some(l => l.trim().startsWith(t))).map(e => e.getBoundingClientRect()).filter(r => r.width && r.top + r.height / 2 > 0 && r.top + r.height / 2 < innerHeight && (!wide || r.width > 300)).pop();
    return e && [e.x + e.width / 2, e.y + e.height / 2, e.width, e.x, e.y];
  }, [t, wide]);
  const now = async () => {
    const all = await Promise.all([p, ...p.workers()].map(w => w.evaluate(() => self.gl).catch(() => null)));
    const s = { frames: 0, draws: 0, links: 0 };
    for (const g of all) if (g) for (const k in s) s[k] += g[k];
    s.busy = (await cdp.send('Performance.getMetrics')).metrics.find(m => m.name === 'TaskDuration').value * 1000;
    s.t = await p.evaluate(() => performance.now());
    return s;
  };
  // Time by function, with all it calls.
  const busiest = pr => {
    const by = new Map(pr.nodes.map(n => [n.id, n])), up = new Map(), sum = {}; let all = 0;
    for (const n of pr.nodes) for (const c of n.children || []) up.set(c, n.id);
    pr.samples.forEach((id, i) => {
      const d = (pr.timeDeltas[i] || 0) / 1000, seen = new Set(); all += d;
      for (let x = id; x; x = up.get(x)) { const f = by.get(x).callFrame.functionName; if (!seen.has(f)) { seen.add(f); sum[f] = (sum[f] || 0) + d; } }
    });
    const app = Object.entries(sum).filter(([f]) => f && !/^\(|^[$\w]{1,2}$/.test(f)).sort((a, b) => b[1] - a[1]).slice(0, 45);
    console.log('      ' + app.map(([f, d]) => `${Math.round(d)} ${f.replace(/ \(.*/, '').slice(0, 60)}`).join('\n      '));
  };
  const step = async (name, what, ms) => {
    if (hot) { await cdp.send('Profiler.enable'); await cdp.send('Profiler.setSamplingInterval', { interval: 400 }); await cdp.send('Profiler.start'); }
    const a = await now();
    await what?.(); await p.waitForTimeout(ms);
    const z = await now(), prof = hot && (await cdp.send('Profiler.stop')).profile, g = await p.evaluate(t => window.gaps.filter(x => x[0] > t).map(x => x[1]), a.t), f = z.frames - a.frames, n = (v, w) => String(Math.round(v)).padStart(w);
    console.log(`${name.padEnd(22)} ${n(f, 4)} frames ${n(f ? (z.draws - a.draws) / f : 0, 4)} draws ${n(z.links - a.links, 2)} new ${n(z.busy - a.busy, 5)} busy ${n(Math.max(...g), 4)} longest`);
    if (hot && z.busy - a.busy > 250) busiest(prof);
  };
  const tap = (what, wide) => async () => {
    const at = what === 'Back' ? [24, 24] : await find(what, wide);
    if (!at) { await p.screenshot({ path: '/tmp/shots/smooth.png' }); throw Error(`no "${what}": see /tmp/shots/smooth.png`); }
    await p.mouse.click(at[0], at[1]);
  };
  const wheel = async () => { await p.mouse.move(195, 600); for (let i = 0; i < 25; i++) { await p.mouse.wheel(0, i < 13 ? 60 : -60); await p.waitForTimeout(16); } };
  const go = async (what, name, rest = true, wide = false) => { await step(name, tap(what, wide), 1100); if (rest) await step('  at rest', null, 900); };
  if (looking) {
    for (let i = 0; i < 3; i++) await step('home, looking', null, 4000);
    await go('Games', 'tab: games'); await step('  scrolling', wheel, 300); await step('  looking', null, 4000);
    console.log(await find('Looking for') ? 'still looking' : 'not looking');
    return b.close();
  }
  await step('home, at rest', null, 1200);
  await go('Games', 'tab: games'); await step('  scrolling', wheel, 300);
  await go('Lost', 'open a past game'); await step('  scrolling', wheel, 300); await go('Back', 'back', false);
  await go('Train', 'tab: train'); await step('  scrolling', wheel, 300);
  await go('Make my plan', 'your climb'); await step('  scrolling', wheel, 300); await go('Back', 'back', false);
  await go('Play', 'tab: play'); await go('Change', 'choose a game'); await go('Back', 'back', false);
  await go('Play', 'start a game', true, true);
  await p.waitForTimeout(2500);
  // The board: as wide as the screen, or beside a bar; under the top row.
  const k = await p.evaluate(() => { const r = [...document.querySelectorAll('flt-semantics')].filter(e => /Chess board/.test(e.getAttribute('aria-label') || e.textContent)).map(e => e.getBoundingClientRect()).filter(r => r.width > 250 && Math.abs(r.width - r.height) < 3).pop(); return r && [0, 0, r.width, r.x, r.y]; });
  if (!k) { await p.screenshot({ path: '/tmp/shots/smooth.png' }); throw Error('no board: see /tmp/shots/smooth.png'); }
  const sq = (f, r) => [k[3] + k[2] * (f + .5) / 8, k[4] + k[2] * (7.5 - r) / 8];
  await step('pick a piece up', () => p.mouse.click(...sq(4, 1)), 700);
  await step('  held', null, 1000);
  await step('move it', () => p.mouse.click(...sq(4, 3)), 700);
  await step('  computer thinks', null, 2500);
  await step('  at rest', null, 900);
  await step('drag a piece', async () => { await p.mouse.move(...sq(3, 1)); await p.mouse.down(); for (let i = 1; i <= 40; i++) { const [x, y] = sq(3, 1 + i / 20); await p.mouse.move(x, y); await p.waitForTimeout(12); } await p.mouse.up(); }, 100);
  await step('  computer thinks', null, 2500);
  await b.close();
})().catch(e => { console.error(e.message); process.exit(1); });
