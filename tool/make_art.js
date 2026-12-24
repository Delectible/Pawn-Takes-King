// node tool/make_art.js: everything drawn, from tool/art.js.
const fs = require('fs'), path = require('path'), A = require('./art.js');
const root = path.join(__dirname, '..'), put = (p, s) => fs.writeFileSync(path.join(root, p), s);

// 1. The app's copy.
const hex = c => `Color(0xFF${c.slice(1).toUpperCase()})`;
const piece = ([k, p]) => `  '${k}': PieceCut(\n    body: '${p.body}',\n    shade: '${p.shade}',${p.gold ? `\n    gold: '${p.gold}',` : ''}${p.cut ? `\n    cut: '${p.cut}',` : ''}\n  ),`;
const st = s => `Rect.fromLTWH(${s[0]}, ${s[1]}, ${s[2]}, ${s[2]})`;
const sc = s => `SceneColors(sky: ${hex(s.sky)}, ray: ${hex(s.ray)}, a: ${hex(s.a)}, b: ${hex(s.b)}, side: ${hex(s.side)}, word: ${hex(s.word)})`;
put('lib/ui/art.dart', `// Written by tool/make_art.js from tool/art.js. Change it there.
// ignore_for_file: lines_longer_than_80_chars
import 'dart:ui';

/// One piece cut from paper, in a 100 x 100 box.
class PieceCut {
  const PieceCut({required this.body, required this.shade, this.gold, this.cut});
  final String body, shade;
  final String? gold, cut;
}

class SceneColors {
  const SceneColors({required this.sky, required this.ray, required this.a, required this.b, required this.side, required this.word});
  final Color sky, ray, a, b, side, word;
}

const inkColor = ${hex(A.ink)}, paperColor = ${hex(A.paper)}, redColor = ${hex(A.red)};
const goldColor = ${hex(A.gold)}, goldDark = ${hex(A.goldDark)};
const pieceColors = {
  true: (body: ${hex(A.sides.w.body)}, shade: ${hex(A.sides.w.shade)}, edge: ${hex(A.sides.w.edge)}),
  false: (body: ${hex(A.sides.b.body)}, shade: ${hex(A.sides.b.shade)}, edge: ${hex(A.sides.b.edge)}),
};
const edgeWidth = ${A.edge}.0, goldShade = '${A.goldShade}';
const pieceCuts = {
${Object.entries(A.pieces).map(piece).join('\n')}
};

/// The home scene, 400 x 400.
const sceneTiles = ['${A.tiles[0]}', '${A.tiles[1]}'];
const sceneSide = '${A.side}';
const sceneRays = '${A.rays}';
const scenePawn = ${st(A.stand.pawn)}, sceneKing = ${st(A.stand.king)};
const sceneDay = ${sc(A.day)};
const sceneNight = ${sc(A.night)};
const eyes = [${A.eyes.map(e => `Offset(${e[0]}, ${e[1]})`).join(', ')}], eyeSize = Size(${A.eyes[0][2] * 2}, ${A.eyes[0][3] * 2});

/// Pawn Takes King, 217 x 275.
const wordPath =
    '${A.word}';
`);

// 2. The first picture: the home screen's scene before Flutter is there. Its
// sizes are HomeScene's (lib/ui/scene.dart): change both.
const g = (cls, s, inner) => `<g class="${cls}"><g transform="translate(${s[0]} ${s[1]}) scale(${s[2] / 100})">${inner}</g></g>`;
const eyesSvg = A.eyes.map(e => `<ellipse cx="${e[0]}" cy="${e[1]}" rx="${e[2]}" ry="${e[3]}" fill="${A.ink}"/>`).join('');
const vars = s => `--s:${s.sky};--r:${s.ray};--a:${s.a};--b:${s.b};--e:${s.side};--g:${s.ground};--n:${s.nav};--t:${s.word}`;
const ff = `<!-- FIRST-FRAME -->
  <!-- Written by tool/make_art.js. -->
  <style>:root{--vh:1vh;${vars(A.day)}}@supports (height:1dvh){:root{--vh:1dvh}}@media (prefers-color-scheme:dark){:root{${vars(A.night)}}}html{background:var(--s)}body{background:transparent}#ff{position:fixed;inset:0;z-index:-1;overflow:hidden;background:var(--s);--nav:calc(64px + env(safe-area-inset-bottom,0px));--w:100vw;--h:calc(100*var(--vh) - var(--nav) - 252px);--k:min(var(--w),calc(var(--h)*1.12),560px)}#ff svg{position:absolute;overflow:visible;display:block}.ff-scene{width:var(--k);height:var(--k);left:calc((var(--w) - var(--k))/2);top:calc(var(--h) - var(--k)*.985)}.ff-word{left:20px;top:calc(env(safe-area-inset-top,0px) + 18px);height:min(calc(var(--h)*.55 - 64px),200px);width:auto;fill:var(--t)}.ff-land,.ff-nav{position:absolute;right:0;bottom:0}.ff-land{left:0;top:calc(var(--h) - 34px);background:var(--g);clip-path:polygon(0 34px,100% 0,100% 100%,0 100%)}.ff-nav{left:0;height:var(--nav);background:var(--n)}@media (min-aspect-ratio:21/20){#ff{--nav:84px;--w:calc((100vw - 84px)*.52);--h:calc(100*var(--vh));--k:min(calc(var(--w)*.98),calc(var(--h)*.86),680px)}.ff-scene{left:calc(84px + (var(--w) - var(--k))/2);top:calc(var(--h) - var(--k)*1.02)}.ff-word{left:104px;height:min(calc(var(--h)*.34),250px)}.ff-land{left:calc(84px + var(--w) - 40px);top:0;clip-path:polygon(80px 0,100% 0,100% 100%,0 100%)}.ff-nav{right:auto;top:0;height:auto;width:84px}}</style>
  <!-- /FIRST-FRAME -->`;
const body = `<!-- FIRST-FRAME -->
  <div id="ff" aria-hidden="true"><svg class="ff-scene" viewBox="0 0 400 400"><path fill="var(--r)" d="${A.rays}"/><path fill="var(--e)" d="${A.side}"/><path fill="var(--a)" d="${A.tiles[0]}"/><path fill="var(--b)" d="${A.tiles[1]}"/>${g('ff-king', A.stand.king, A.draw('k', 'b'))}${g('ff-pawn', A.stand.pawn, A.draw('p', 'w') + eyesSvg)}</svg><svg class="ff-word" viewBox="0 0 217 275"><path d="${A.word}"/></svg><div class="ff-land"></div><div class="ff-nav"></div></div>
  <!-- /FIRST-FRAME -->`;
let html = fs.readFileSync(path.join(root, 'web/index.html'), 'utf8'), k = 0;
html = html.replace(/<!-- FIRST-FRAME -->[\s\S]*?<!-- \/FIRST-FRAME -->/g, () => [ff, body][k++]);
if (k !== 2) throw Error('web/index.html needs the FIRST-FRAME marks twice: in head and in body');
html = html.replace(/(theme-color" content=")[^"]*(" media="\(prefers-color-scheme: light)/, `$1${A.day.sky}$2`).replace(/(theme-color" content=")[^"]*(" media="\(prefers-color-scheme: dark)/, `$1${A.night.sky}$2`);
put('web/index.html', html);

// 3. Icons and the share picture (skip with --no-icons).
if (process.argv[2] === '--no-icons') return;
const { chromium } = require('playwright');
const mark = r => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" width="100%" height="100%" style="display:block"><clipPath id="m"><rect width="100" height="100" rx="${r}"/></clipPath><g clip-path="url(#m)"><path fill="${A.red}" d="M0 0H100V100H0Z"/><g transform="translate(50 52) scale(.25) translate(-205 -235)"><path fill="${A.day.ray}" d="${A.rays}"/></g><path fill="${A.ink}" d="M0 88L100 62V100H0Z"/><g transform="translate(90 42) rotate(76) scale(.5)">${A.draw('k', 'b', { shadow: false })}</g><g transform="translate(1 16) scale(.72)">${A.draw('p', 'w')}</g></g></svg>`;
// A PNG with its 256 commonest colours, every pixel the nearest: flat
// drawings look the same at a third of the size (the site has 3 MB in all).
const small = (px, w, t) => {
  const z = require('zlib'), n = new Map(), rgba = i => px.readUInt32BE(i * 4);
  for (let i = 0; i < w * t; i++) n.set(rgba(i), (n.get(rgba(i)) || 0) + 1);
  const pal = [...n].sort((a, b) => b[1] - a[1] || a[0] - b[0]).slice(0, 256).map(e => e[0]), at = new Map(pal.map((c, i) => [c, i])), split = c => [c >>> 24, c >>> 16 & 255, c >>> 8 & 255, c & 255];
  const parts = pal.map(split);
  const near = c => {
    if (at.has(c)) return at.get(c);
    const s = split(c); let best = 0, d = 1e9;
    parts.forEach((q, i) => { const e = q.reduce((a, x, k) => a + (x - s[k]) ** 2, 0); if (e < d) { d = e; best = i; } });
    at.set(c, best); return best;
  };
  const raw = Buffer.alloc((w + 1) * t);
  for (let y = 0; y < t; y++) for (let x = 0; x < w; x++) raw[y * (w + 1) + 1 + x] = near(rgba(y * w + x));
  const chunk = (k, d) => { const b = Buffer.concat([Buffer.from(k), d]), o = Buffer.alloc(b.length + 8); o.writeUInt32BE(d.length); b.copy(o, 4); o.writeUInt32BE(z.crc32(b), b.length + 4); return o; };
  const head = Buffer.alloc(13); head.writeUInt32BE(w); head.writeUInt32BE(t, 4); head[8] = 8; head[9] = 3;
  return Buffer.concat([Buffer.from('89504e470d0a1a0a', 'hex'), chunk('IHDR', head), chunk('PLTE', Buffer.from(parts.flatMap(q => q.slice(0, 3)))), chunk('tRNS', Buffer.from(parts.map(q => q[3]))), chunk('IDAT', z.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
};
(async () => {
  const b = await chromium.launch(), p = await b.newPage();
  const shot = async (h, w, t, out) => {
    await p.setViewportSize({ width: w, height: t });
    await p.setContent(`<body style="margin:0;background:transparent">${h}</body>`);
    const png = (await p.screenshot({ omitBackground: true })).toString('base64');
    const px = await p.evaluate(async ([png, w, t]) => {
      const i = new Image(); i.src = 'data:image/png;base64,' + png; await i.decode();
      const c = new OffscreenCanvas(w, t).getContext('2d'); c.drawImage(i, 0, 0);
      let s = ''; for (const v of c.getImageData(0, 0, w, t).data) s += String.fromCharCode(v);
      return btoa(s);
    }, [png, w, t]);
    fs.writeFileSync(path.join(root, out), small(Buffer.from(px, 'base64'), w, t));
  };
  for (const [s, r, o] of [[192, 22, 'web/icons/Icon-192.png'], [512, 22, 'web/icons/Icon-512.png'], [512, 0, 'web/icons/Icon-maskable-512.png'], [192, 0, 'web/icons/Icon-maskable-192.png'], [64, 22, 'web/favicon.png']]) await shot(mark(r), s, s, o);
  const d = A.day;
  await shot(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1200 630" width="1200" height="630" style="display:block;background:${d.sky}"><g transform="translate(560 6) scale(1.56)"><path fill="${d.ray}" d="${A.rays}"/><path fill="${d.side}" d="${A.side}"/><path fill="${d.a}" d="${A.tiles[0]}"/><path fill="${d.b}" d="${A.tiles[1]}"/>${g('', A.stand.king, A.draw('k', 'b'))}${g('', A.stand.pawn, A.draw('p', 'w') + eyesSvg)}</g><path transform="translate(70 90) scale(1.65)" fill="${d.word}" d="${A.word}"/></svg>`, 1200, 630, 'web/share.png');
  await b.close();
})();
