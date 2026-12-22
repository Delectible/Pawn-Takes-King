// Plays the built site in a real browser with the real engine, with pictures:
//   node tool/serve.js & node tool/browser_check.js [url] [folder for pictures]
const { chromium } = require('playwright'), fs = require('fs');
const url = process.argv[2] || 'http://localhost:8123', out = process.argv[3] || '/tmp/shots';
fs.mkdirSync(out, { recursive: true });
const views = { phone: { viewport: { width: 390, height: 844 }, hasTouch: true }, desktop: { viewport: { width: 1440, height: 900 } }, dark: { viewport: { width: 390, height: 844 }, hasTouch: true, colorScheme: 'dark' } };
let failed = 0;
(async () => {
  const b = await chromium.launch();
  await Promise.all(Object.entries(views).map(async ([name, o]) => {
    const p = await (await b.newContext(o)).newPage(), errors = [];
    p.on('pageerror', e => errors.push(String(e)));
    p.on('console', m => m.type() === 'error' && errors.push(m.text()));
    const shot = n => p.screenshot({ path: `${out}/${name}-${n}.png` });
    const current = () => p.evaluate(() => JSON.parse(JSON.parse(localStorage.getItem('flutter.current') || 'null') || 'null'));
    const until = async (f, what, ms = 25000) => {
      for (const end = Date.now() + ms; Date.now() < end; await p.waitForTimeout(200)) { const v = await f(); if (v) return v; }
      throw Error(`${name}: timed out: ${what}`);
    };
    try {
      await p.goto(url);
      await p.waitForSelector('#loading', { state: 'detached', timeout: 40000 });
      await p.waitForTimeout(700);
      await shot('1-setup');
      const { width: w, height: h } = o.viewport, wide = w > 900;
      await p.mouse.click(wide ? 340 : w / 2, wide ? h - 55 : h - 64 - 35);
      await until(current, 'game started');
      await p.waitForTimeout(2200);
      await shot('2-paths');
      // The board: full width under a 48 px bar, or on the left when wide.
      const side = wide ? 828 : w, pw = Math.min(420, w - side - 48), x0 = wide ? (w - side - 32 - pw - 12) / 2 + 16 : 0, y0 = wide ? 56 : 48;
      const sq = s => [x0 + (s.charCodeAt(0) - 96.5) * side / 8, y0 + (8.5 - s[1]) * side / 8];
      await p.mouse.click(...sq('e2')); await p.waitForTimeout(150);
      await shot('3-picked');
      await p.mouse.click(...sq('e4'));
      await until(async () => (await current())?.m.split(' ').length === 2, 'the computer replied');
      await p.waitForTimeout(2000);
      await shot('4-reply');
      // Open the first path.
      await p.mouse.click(wide ? x0 + side + 120 : 100, wide ? 125 : 48 + side + 75);
      await p.waitForTimeout(500);
      await shot('5-path-open');
      // Then a poor move, by dragging.
      await p.mouse.move(...sq('g2')); await p.mouse.down(); await p.mouse.move(...sq('g3'), { steps: 4 }); await p.mouse.move(...sq('g4'), { steps: 4 }); await p.mouse.up();
      await until(async () => (await current())?.m.split(' ').length === 4, 'the second reply');
      await p.waitForTimeout(1800);
      await shot('6-poor-move');
      const c = await current();
      // Resign, look back, solve the puzzle list, open the training pages.
      await p.mouse.click(w - 29, 24); await p.waitForTimeout(500);
      await shot('7-resign');
      await p.getByRole('button', { name: 'Resign', exact: true }).last().click({ timeout: 3000 }).catch(() => p.mouse.click(w / 2 + (wide ? 215 : 95), h / 2 + 55));
      await p.waitForTimeout(700);
      await shot('8-end');
      console.log(name, 'ok', c.m, JSON.stringify(c.n.map(n => [n.p, n.b, n.a])), 'isolated', await p.evaluate(() => crossOriginIsolated));
      // A returning player: games, openings and a puzzle saved.
      await p.evaluate(() => {
        const put = (k, v) => localStorage.setItem('flutter.' + k, JSON.stringify(JSON.stringify(v))), at = Date.now();
        const fen = 'r1bqkb1r/pppp1ppp/2n2n2/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR w KQkq - 4 4';
        put('you', { picked: ['italian', 'sicilian', 'qgd'], box: {}, due: {}, rating: 1100, solved: 14, tried: 20, seen: [], paths: true, level: 2 });
        put('games', [{ id: '1', at, w: true, l: 1, m: 'e2e4 e7e5 d1h5 b8c6 f1c4 g8f6 h5h4 f8e7', r: 'lost', o: 'Italian Game', n: [{ p: 2, b: 55, a: 50, m: 'g1f3', v: ['g1f3'] }, { p: 6, b: 100, a: 48, m: 'h5f7', v: ['h5f7'] }] }]);
        put('mine', [{ id: '1-6', f: fen, a: ['h5f7'], v: ['h5f7'], x: 'h5h4', h: 'opening', o: 'italian', b: 0, d: at }]);
        put('current', null);
      });
      await p.reload();
      await p.waitForSelector('#loading', { state: 'detached', timeout: 40000 });
      await p.waitForTimeout(2500);
      await shot('a-setup');
      const tab = i => wide ? p.mouse.click(40, 40 + 76 * i) : p.mouse.click(w * (i + .5) / 3, h - 30);
      await tab(2); await p.waitForTimeout(700); await shot('b-games');
      await p.mouse.click(wide ? 700 : 150, wide ? 105 : 105); await p.waitForTimeout(900); await shot('c-review');
      await p.mouse.click(28, 24); await p.waitForTimeout(500);
      await tab(1); await p.waitForTimeout(700); await shot('d-train');
      const left = wide ? 80 + (w - 80 - 680) / 2 : 16;
      await p.mouse.click(left + 60, wide ? 172 : 172); await p.waitForTimeout(900); await shot('e-mine');
      await p.mouse.click(28, 24); await p.waitForTimeout(500);
      await p.mouse.click(left + 150, 330); await p.waitForTimeout(900); await shot('f-opening');
    } catch (e) { failed = 1; console.log('FAIL', e.message); await shot('failed'); }
    if (errors.length) { failed = 1; console.log(name, 'errors:', errors.slice(0, 5)); }
  }));
  await b.close();
  process.exit(failed);
})();
