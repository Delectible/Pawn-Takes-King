// Plays the built site in a real browser with the real engine, with pictures
// of every screen (one sheet a view, plus each picture):
//   node tool/serve.js & node tool/browser_check.js [url] [folder] [view ...]
const { chromium } = require('playwright'), fs = require('fs');
const [url = 'http://localhost:8123', out = '/tmp/shots', ...only] = process.argv.slice(2);
fs.mkdirSync(out, { recursive: true });
const sizes = { phone: [390, 844], sideways: [844, 390], desktop: [1280, 800] }, views = {};
for (const c of ['light', 'dark']) for (const [n, [width, height]] of Object.entries(sizes)) {
  if (!only.length || only.includes(`${n}-${c}`)) views[`${n}-${c}`] = { viewport: { width, height }, hasTouch: n !== 'desktop', colorScheme: c };
}
// Games as Chess.com's public pages give them, with a mate missed in the first.
const pgn = (w, b, r, m) => `[White "${w}"]\n[Black "${b}"]\n[Result "${r}"]\n[UTCDate "2026.12.20"]\n[WhiteElo "1180"]\n[BlackElo "1205"]\n\n${m} ${r}\n`;
const theirs = [
  pgn('tester', 'someone', '0-1', '1. e4 {[%clk 0:09:58]} 1... e5 2. Qh5 Nc6 3. Bc4 Nf6 4. Qh4 Be7 5. Qg3 O-O 6. Nf3 d6'),
  pgn('someone', 'Tester', '1-0', '1. e4 c5 2. Nf3 d6 3. d4 cxd4 4. Nxd4 Nf6 5. Nc3 a6 6. Be2 e5 7. Nb3 Qa5 8. O-O Nxe4'),
];
let failed = 0;
(async () => {
  const b = await chromium.launch();
  const one = async ([name, o]) => {
    let p = await (await b.newContext(o)).newPage();
    const errors = [], pics = [];
    const { width: w, height: h } = o.viewport, me = `${name}-${Date.now() % 1e6}`;
    p.on('pageerror', e => errors.push(String(e)));
    p.on('console', m => m.type() === 'error' && !/static\.cloudflareinsights/.test(m.text()) && errors.push(m.text()));
    const shot = async n => { const d = await p.screenshot({ path: `${out}/${name}-${n}.png` }); pics.push([n, d]); };
    const saved = k => p.evaluate(k => JSON.parse(JSON.parse(localStorage.getItem('flutter.' + k) || 'null') || 'null'), k);
    const moves = async () => ((await saved('current'))?.m || '').split(' ').filter(Boolean).length;
    const until = async (f, what, ms = 25000) => {
      for (const end = Date.now() + ms; Date.now() < end; await p.waitForTimeout(150)) { const v = await f(); if (v) return v; }
      throw Error(`${name}: timed out: ${what}`);
    };
    const ready = async () => {
      await p.waitForSelector('html[data-app=on]', { state: 'attached', timeout: 40000 });
      const same = await p.screenshot();
      for (let i = 0; i < 40 && (await p.screenshot()).equals(same) && !(await p.$('flt-semantics-placeholder')); i++) await p.waitForTimeout(100);
      await p.waitForTimeout(500);
      // Names for everything on the canvas, as a screen reader gets them.
      await p.evaluate(() => document.querySelector('flt-semantics-placeholder')?.click());
      await p.waitForSelector('flt-semantics', { state: 'attached' });
      await p.waitForTimeout(300);
    };
    // Finds something by its words; scrolls down for it when needed.
    const find = (text, biggest) => p.evaluate(([t, h, biggest]) => {
      const hits = [...document.querySelectorAll('flt-semantics')].filter(e => {
        const own = e.getAttribute('aria-label') || [...e.childNodes].filter(n => n.nodeType === 3 || n.nodeName === 'SPAN').map(n => n.textContent).join('');
        const r = e.getBoundingClientRect();
        return own.split('\n').some(l => l.trim() === t) && r.width && r.top + r.height / 2 > 0 && r.top + r.height / 2 < h;
      }).map(e => e.getBoundingClientRect());
      const r = biggest ? hits.sort((a, b) => b.width - a.width)[0] : hits.pop();
      return r ? [r.x + r.width / 2, r.y + r.height / 2] : null;
    }, [text, h, biggest]);
    const press = async (text, wait = 900, biggest = false) => {
      let at = null;
      for (let i = 0; i < 12 && !(at = await find(text, biggest)); i++) { await p.mouse.move(w * .7, h * .7); await p.mouse.wheel(0, i < 2 ? 0 : 220); await p.waitForTimeout(200); }
      if (!at) throw Error(`${name}: no "${text}"`);
      await p.mouse.click(...at);
      await p.waitForTimeout(wait);
    };
    // The mouse goes off the arrow: its label also says "Back".
    const back = async () => { await press('Back', 300); await p.mouse.move(w * .7, h * .7); await p.waitForTimeout(600); };
    try {
      const asked = [];
      await p.route('https://api.chess.com/**', r => {
        asked.push(r.request().url());
        if (r.request().url().endsWith('/stats')) return r.fulfill({ headers: { 'access-control-allow-origin': '*' }, json: { chess_rapid: { last: { rating: 1184, date: Math.floor(Date.now() / 1000) }, best: { rating: 1216 }, record: { win: 212, loss: 198, draw: 21 } }, tactics: { highest: { rating: 1650 } } } });
        const a = r.request().url().endsWith('/archives');
        const body = a ? { archives: ['https://api.chess.com/pub/player/' + me + '/games/2026/12'] } : { games: theirs.map(pgn => ({ pgn: pgn.replace(/tester/i, me), rules: 'chess', time_class: 'rapid' })) };
        return r.fulfill({ headers: { 'access-control-allow-origin': '*' }, json: body });
      });
      await p.goto(url);
      await shot('0-first');
      await ready();
      await until(() => find('Connect Chess.com'), 'the way to Chess.com');
      await p.waitForTimeout(500);
      await shot('1-home');
      await press('Play', 0, true); // the big one, not the tab
      await until(() => saved('current').then(c => c || find('Their plan')), 'game started');
      await until(() => find('Their plan'), 'the game page');
      await p.waitForTimeout(2300);
      await shot('2-guess');
      // The board is the biggest square there is: ask its squares by name.
      const board = () => p.evaluate(() => {
        const e = [...document.querySelectorAll('flt-semantics')].filter(e => /^Chess board/.test(e.getAttribute('aria-label') || e.textContent)).pop(), r = e.getBoundingClientRect();
        return [r.x, r.y, r.width];
      });
      let box = await board();
      const sq = s => [box[0] + (s.charCodeAt(0) - 96.5) * box[2] / 8, box[1] + (8.5 - s[1]) * box[2] / 8];
      const drag = async (a, z) => { await p.mouse.move(...sq(a)); await p.mouse.down(); for (const k of [.4, .8, 1]) { const [x, y] = sq(a), [u, v] = sq(z); await p.mouse.move(x + (u - x) * k, y + (v - y) * k); } await p.mouse.up(); };
      await p.mouse.click(...sq('e2')); await p.waitForTimeout(200);
      await p.mouse.click(...sq('e4'));
      await until(async () => await moves() === 2, 'the computer replied');
      await p.waitForTimeout(1800);
      await press('Their plan', 1500);
      await shot('3-threat');
      await drag('f1', 'a6'); // gives the bishop away
      await until(() => find('Keep Ba6'), 'a poor guess waits');
      await p.waitForTimeout(500);
      await shot('3-guess-poor');
      await press('Keep Ba6', 0);
      await until(async () => await moves() === 4, 'the second reply');
      await p.waitForTimeout(1800);
      await shot('4-poor-move');
      const c = await saved('current');
      if (!c.n.some(n => n.p === 2 && n.r?.length)) throw Error(`${name}: the answer to Ba6 wasn't kept`);
      if (await find('Show me why')) { await press('Show me why', 2600); await shot('5-why'); await back(); }
      await press('Help on your turn'); await shot('6-help');
      await press('One of these is a trap', 3500); await shot('7-trap');
      await press('Resign'); await press('Resign', 1300);
      await shot('8-end');
      console.log(name, 'ok', c.m, JSON.stringify(c.n.map(n => [n.p, n.b, n.a])), 'isolated', await p.evaluate(() => crossOriginIsolated));
      // A returning player: games, openings and a puzzle saved.
      await p.evaluate(() => {
        const put = (k, v) => localStorage.setItem('flutter.' + k, JSON.stringify(JSON.stringify(v))), at = Date.now();
        const fen = 'r1bqkb1r/pppp1ppp/2n2n2/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR w KQkq - 4 4';
        const m = 'e2e4 e7e5 d1h5 b8c6 f1c4 g8f6 h5h4 f8e7';
        put('you', { picked: ['italian', 'sicilian', 'qgd'], box: {}, due: {}, rating: 1100, solved: 16, tried: 20, seen: [], paths: true, level: 2 });
        put('games', [{ id: '1', at, w: true, l: 1, m, r: 'lost', o: 'Italian Game', n: [{ p: 2, b: 55, a: 50, m: 'g1f3', v: ['g1f3'] }, { p: 6, b: 100, a: 48, m: 'h5f7', v: ['h5f7'], r: ['f8e7', 'h4g3', 'f6e4'] }] },
          { id: '0', at: at - 864e5, w: false, l: 1, m: 'e2e4 c7c5', r: 'won', o: 'Sicilian Defense', n: [] }]);
        put('mine', [{ id: '1-6', f: fen, a: ['h5f7'], v: ['h5f7'], x: 'h5h4', h: 'opening', o: 'italian', b: 0, d: at, r: ['f6h5', 'h4h5', 'd7d5'], c: 48 }]);
        put('current', null);
      });
      await p.reload();
      await ready();
      await shot('a-home');
      await press('Change'); await shot('b-choose'); await p.mouse.move(w * .7, h * .7); await p.mouse.wheel(0, 500); await p.waitForTimeout(400); await shot('c-choose-2'); await back();
      await press('Games'); await shot('d-games');
      await press('Settings'); await shot('x-settings'); await p.mouse.move(w * .7, h * .7); await p.mouse.wheel(0, h * .8); await p.waitForTimeout(400); await shot('x-settings-2'); await back();
      await press('Lost against Casual'); await shot('e-review'); await back();
      await press('Train'); await shot('f-train');
      await press('Solve 1'); await shot('g-mine');
      const mate = async (a, z) => { box = await board(); await drag(a, z); };
      await mate('h5', 'f7'); await p.waitForTimeout(1500); await shot('g-solved');
      await press('Finish'); await shot('g-finish'); await back();
      await p.mouse.move(w * .7, h * .6); await p.mouse.wheel(0, 500); await p.waitForTimeout(400); await shot('h-train-2');
      await p.mouse.wheel(0, -999); await p.waitForTimeout(300); await press('Openings'); await shot('i-openings'); await press('Italian Game', 900, true); await shot('i-opening'); await p.mouse.move(w * .7, h * .7); await p.mouse.wheel(0, 700); await p.waitForTimeout(400); await shot('i-opening-2'); await back(); await back();
      // Games from elsewhere: the engine goes over them while you look around.
      await press('Games');
      await press('Connect Chess.com'); await shot('l-bring');
      const field = await p.evaluate(() => { const r = document.querySelector('input').getBoundingClientRect(); return [r.x + r.width / 2, r.y + r.height / 2]; });
      await p.mouse.click(...field); await p.waitForTimeout(400); await p.keyboard.type(me); await p.waitForTimeout(300);
      await press('Get my games', 1500); await shot('m-brought');
      if (asked.length !== 4) throw Error(`${name}: asked ${asked}`);
      await until(async () => (await saved('brought'))?.every(g => g.k !== false), 'the engine went over them', 60000);
      if (!(await saved('mine')).some(x => x.id.startsWith('b') && x.a[0] === 'h5f7')) throw Error(`${name}: the missed mate is no puzzle`);
      await press('Done'); await shot('n-games');
      await press('Lost against a 1205', 2500); await shot('o-review');
      await until(() => find('You 100%, they 0%'), 'the chances in words');
      await press('Forward one move', 2500); await shot('o-review-2');
      await p.mouse.move(w * .7, h * .7); await p.mouse.wheel(0, 260); await p.waitForTimeout(400); await shot('o-review-3');
      await press(await find('Your idea') ? 'Your idea' : 'Attack', 700); await shot('o-review-4');
      await press('Back one move', 700);
      await press('Play on from here', 3000); await shot('p-from-here');
      const f = await saved('current');
      if (!f.f || f.m) throw Error(`${name}: played on from ${JSON.stringify(f)}`);
      await back(); await back();
      // Another device: the name brings everything, with Chess.com silent.
      await until(async () => { const o = await saved('online'); return o?.rev && !o.dirty; }, 'saved online', 40000);
      const mine = (await saved('mine')).map(x => x.id).sort().join(), there = await b.newContext(o), first = p;
      p = await there.newPage();
      await p.route('https://api.chess.com/**', r => r.abort());
      await p.goto(url); await ready();
      await press('Connect Chess.com'); await shot('y-second');
      const box2 = await p.evaluate(() => { const r = document.querySelector('input').getBoundingClientRect(); return [r.x + r.width / 2, r.y + r.height / 2]; });
      await p.mouse.click(...box2); await p.waitForTimeout(400); await p.keyboard.type(me); await p.waitForTimeout(300);
      await press('Get my games', 1500);
      await until(async () => (await saved('games'))?.length === 2, 'the games on the second device');
      if ((await saved('mine')).map(x => x.id).sort().join() !== mine) throw Error(`${name}: other puzzles on the second device`);
      await until(async () => p.evaluate(() => document.body.innerHTML.includes('Your training is back')), 'the second device says so'); await shot('y-second-got');
      await back(); await press('Settings', 1500); await shot('y-online');
      await until(() => find('Open on'), 'the devices');
      await press('Unlink', 700); await shot('y-unlink'); await press('Keep it', 600);
      await there.close(); p = first;
      // The climb, with half a year behind it.
      await p.evaluate(() => {
        const key = k => 'flutter.' + k, get = k => JSON.parse(JSON.parse(localStorage.getItem(key(k)))), y = get('you'), b = get('brought'), day = 864e5, now = Date.now();
        let r = 1010;
        y.elo = { 'Chess.com/rapid': [...Array(60)].map((_, i) => [now - (180 - i * 3) * day, r += Math.round(Math.sin(i * 1.7) * 16 + 3)]), 'Chess.com/blitz': [[now - 9 * day, 905], [now - 2 * day, 931]] };
        y.elo['Chess.com/rapid'].push([now, 1184]);
        y.site.at = 0;
        y.plan = { '1000/pins': 5, '1000/mine': 10, 'end/pawn': 1 }; y.stage = 3;
        const put = (k, v) => localStorage.setItem(key(k), JSON.stringify(JSON.stringify(v)));
        put('you', y); localStorage.removeItem(key('current'));
        put('brought', [...b, ...[...Array(12)].map((_, i) => ({ ...b[0], id: 'bx' + i, k: true, g: i % 2 ? ['mh', 'ec'] : ['mh', 'ox'] }))]);
      });
      await p.reload(); await ready(); await shot('q-home-climb');
      await press('Climb to 1200', 1500); await shot('r-climb');
      if (asked.length !== 7) throw Error(`${name}: the climb asked ${asked.slice(4)}`);
      for (const n of ['s', 't', 'u']) { await p.mouse.move(w * .7, h * .7); await p.mouse.wheel(0, h * .75); await p.waitForTimeout(500); await shot(n + '-climb'); }
      await p.mouse.wheel(0, -9999); await p.waitForTimeout(400);
      await press('Endings to know', 1200); await shot('v-endings');
      await press('King and pawn: hold', 3500); await shot('w-ending');
      const g = await saved('current');
      if (g?.e !== 'hold' || !g.m) throw Error(`${name}: ending ${JSON.stringify(g)}`);
      // A real threat, then a real trap (Blackburne: Nxe5 looks free).
      for (const [help, m, n] of [['off', 'e2e4 e7e5 a2a3 f8c5 h2h3 d8h4', 'j-mate-threat'], ['trap', 'e2e4 e7e5 g1f3 b8c6 f1c4 c6d4', 'k-real-trap'], ['paths', 'e2e4 e7e5 g1f3 b8c6 f1c4 g8f6', 'k-path']]) {
        await p.evaluate(([help, m]) => {
          const get = k => JSON.parse(JSON.parse(localStorage.getItem('flutter.' + k))), put = (k, v) => localStorage.setItem('flutter.' + k, JSON.stringify(JSON.stringify(v)));
          put('you', { ...get('you'), help });
          put('current', { w: true, l: 1, m, n: [], g: {} });
        }, [help, m]);
        await p.reload(); await ready();
        await press('Carry on', 3200);
        if (help === 'off') { await press('Their plan', 1500); if (!await find('They want Qxf2#. Checkmate.')) throw Error(`${name}: the mate wasn't named`); }
        else if (help === 'paths') {
          // Open the first path: where it ends up.
          const at = await p.evaluate(() => { const r = [...document.querySelectorAll('flt-semantics')].filter(e => /(Even|Better|Worse) /.test(e.getAttribute('aria-label') || e.textContent)).map(e => e.getBoundingClientRect()).filter(r => r.height > 30 && r.height < 120)[0]; return r && [r.x + r.width / 2, r.y + 20]; });
          if (!at) throw Error(`${name}: no path to open`);
          await p.mouse.click(...at); await p.waitForTimeout(900);
          if (!await find('Watch it')) throw Error(`${name}: the path didn't open`);
        } else if (!await find('One of these is a trap. Which?')) console.log(name, 'no trap found in time');
        await shot(n);
      }
    } catch (e) {
      failed = 1; console.log('FAIL', e.message); await shot('failed');
      console.log(await p.evaluate(() => [...document.querySelectorAll('flt-semantics')].map(e => e.getAttribute('aria-label') || [...e.childNodes].filter(n => n.nodeType === 3 || n.nodeName === 'SPAN').map(n => n.textContent).join('')).filter(Boolean).join(' | ').slice(0, 900)));
    }
    // Nothing of the check stays on the server.
    const gone = await p.evaluate(async () => { const o = JSON.parse(JSON.parse(localStorage.getItem('flutter.online') || '"{}"')); return o.key ? (await fetch('/api/delete', { method: 'POST', headers: { 'X-Key': o.key } })).status : 0; }).catch(e => String(e));
    if (gone !== 200) { failed = 1; console.log(name, 'online copy not deleted:', gone); }
    if (errors.length) { failed = 1; console.log(name, 'errors:', errors.slice(0, 5)); }
    const s = await b.newPage({ viewport: { width: w > 1000 ? 1960 : 1700, height: 600 } }), th = w > 1000 ? 400 : h > w ? 600 : 260;
    await s.setContent('<body style="margin:0;background:#777;font:12px sans-serif">' + pics.map(([n, d]) => `<figure style="display:inline-block;margin:4px">${n}<br><img src="data:image/png;base64,${d.toString('base64')}" style="height:${th}px"></figure>`).join(''));
    await s.waitForTimeout(300);
    await s.screenshot({ path: `${out}/sheet-${name}.png`, fullPage: true });
    await p.close(); await s.close();
  };
  // Three at a time: more, and the engine gets too little time.
  const q = Object.entries(views);
  await Promise.all([0, 1, 2].map(async () => { while (q.length) await one(q.shift()); }));
  await b.close();
  process.exit(failed);
})();
