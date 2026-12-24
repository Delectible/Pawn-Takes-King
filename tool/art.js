// The one source of the app's drawings: pieces in a 100 x 100 box, cut from
// flat paper, light from the top left. `node tool/make_art.js` turns them into
// lib/ui/art.dart, the first picture in web/index.html, icons and share.png.
const f = n => +n.toFixed(2);
const poly = (...p) => 'M' + p.map(([x, y]) => `${f(x)} ${f(y)}`).join('L') + 'Z';
const circle = (x, y, r) => { const k = r * .5523; return `M${f(x - r)} ${f(y)}C${f(x - r)} ${f(y - k)} ${f(x - k)} ${f(y - r)} ${f(x)} ${f(y - r)}C${f(x + k)} ${f(y - r)} ${f(x + r)} ${f(y - k)} ${f(x + r)} ${f(y)}C${f(x + r)} ${f(y + k)} ${f(x + k)} ${f(y + r)} ${f(x)} ${f(y + r)}C${f(x - k)} ${f(y + r)} ${f(x - r)} ${f(y + k)} ${f(x - r)} ${f(y)}Z`; };
const base = (w = 31) => poly([50 - w + 5, 78], [50 + w - 5, 78], [50 + w, 91], [50 - w, 91]);

// body: what's cut out. shade: the half turned from the light (clipped to the
// body). gold: crowns only. cut: slits, in the edge colour.
const pieces = {
  p: {
    body: circle(50, 32, 16) + poly([32, 46], [68, 46], [63, 56], [37, 56]) + poly([42, 52], [58, 52], [70, 80], [30, 80]) + base(30),
    shade: poly([56, 10], [100, 10], [100, 100], [66, 100], [52, 54], [60, 44]),
  },
  n: {
    body: 'M27 80L34 63L49 51L38 52L29 60L17 52L22 39L36 25L38 10L50 19C68 23 78 42 74 80Z' + base(31),
    shade: poly([50, 12], [100, 12], [100, 100], [62, 100], [60, 60], [66, 44]),
    cut: circle(39, 35, 3.6),
  },
  b: {
    body: circle(50, 13, 6) + 'M50 15C68 27 72 42 62 55L38 55C28 42 32 27 50 15Z' + poly([33, 53], [67, 53], [63, 62], [37, 62]) + poly([42, 60], [58, 60], [69, 80], [31, 80]) + base(31),
    shade: poly([54, 0], [100, 0], [100, 100], [66, 100], [53, 60], [60, 46]),
    cut: poly([50, 41], [63, 25], [67, 29], [54, 45]),
  },
  r: {
    body: poly([25, 14], [37, 14], [37, 23], [44, 23], [44, 14], [56, 14], [56, 23], [63, 23], [63, 14], [75, 14], [75, 34], [67, 42], [33, 42], [25, 34]) + poly([35, 40], [65, 40], [70, 80], [30, 80]) + base(32),
    shade: poly([56, 0], [100, 0], [100, 100], [66, 100], [54, 44], [60, 36]),
  },
  q: {
    body: poly([32, 42], [68, 42], [64, 52], [36, 52]) + poly([40, 50], [60, 50], [72, 80], [28, 80]) + base(33),
    shade: poly([60, 30], [100, 30], [100, 100], [67, 100], [53, 52], [60, 44]),
    gold: poly([31, 43], [18, 20], [35, 29], [41, 14], [50, 27], [59, 14], [65, 29], [82, 20], [69, 43]) + circle(18, 18, 4.6) + circle(41, 12, 4.6) + circle(59, 12, 4.6) + circle(82, 18, 4.6),
  },
  k: {
    body: poly([30, 44], [70, 44], [65, 54], [35, 54]) + poly([38, 52], [62, 52], [73, 80], [27, 80]) + base(34),
    shade: poly([60, 30], [100, 30], [100, 100], [68, 100], [53, 54], [60, 46]),
    gold: poly([30, 45], [23, 24], [39, 32], [50, 21], [61, 32], [77, 24], [70, 45]) + poly([46.2, 3], [53.8, 3], [53.8, 8], [60, 8], [60, 15.5], [53.8, 15.5], [53.8, 26], [46.2, 26], [46.2, 15.5], [40, 15.5], [40, 8], [46.2, 8]),
  },
};
const ink = '#1C1833', paper = '#FFFBF2', red = '#E3321F', gold = '#F5B21A';
const sides = {
  w: { body: paper, shade: '#EBCFA8', edge: ink },
  b: { body: '#332C5C', shade: ink, edge: '#FFEBD0' },
};
const goldShade = poly([56, 0], [100, 0], [100, 60], [62, 60]), goldDark = '#D98A00', edge = 5;

/// One piece as SVG groups. part: 'body', 'crown' or both.
let n = 0;
function draw(type, side, { part, shadow = true, edgeWidth = edge } = {}) {
  const p = pieces[type], c = sides[side], id = 'c' + n++;
  let o = '';
  const all = (part === 'crown' ? '' : p.body) + (part === 'body' ? '' : p.gold || '');
  if (shadow) o += `<path d="${all}" transform="translate(7 6)" fill="${ink}" opacity=".28"/>`;
  const cut = (d, fill, shade, shadeFill, i) => `<path d="${d}" fill="${c.edge}" stroke="${c.edge}" stroke-width="${edgeWidth}" stroke-linejoin="round"/><path d="${d}" fill="${fill}"/><clipPath id="${i}"><path d="${d}"/></clipPath><path d="${shade}" fill="${shadeFill}" clip-path="url(#${i})"/>`;
  if (part !== 'crown') o += cut(p.body, c.body, p.shade, c.shade, id);
  if (p.cut) o += `<path d="${p.cut}" fill="${c.edge}"/>`;
  if (p.gold && part !== 'body') o += cut(p.gold, gold, goldShade, goldDark, id + 'g');
  return o;
}
const svg = (inner, extra = '') => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" ${extra}>${inner}</svg>`;
module.exports = { pieces, sides, draw, svg, poly, circle, ink, paper, red, gold, goldDark, goldShade, edge };

// ---- The home scene, 400 x 400: a board's corner, the pawn, and the king
// on the square it takes on, a diagonal away. Tiles lie in 2:1 projection.
const W2 = 80, H2 = 40, near = 372, n3 = 3, thick = 22;
const at = (i, j) => [200 + (i - j) * W2, near - (i + j) * H2]; // corner of tile (i, j) nearest to us
const tile = (i, j) => poly(at(i, j), at(i + 1, j), at(i + 1, j + 1), at(i, j + 1));
const down = ([x, y]) => [x, y + thick];
const tiles = [0, 1].map(k => { let d = ''; for (let i = 0; i < n3; i++) for (let j = 0; j < n3; j++) if ((i + j) % 2 === k) d += tile(i, j); return d; });
const side = poly(at(0, n3), at(0, 0), at(n3, 0), down(at(n3, 0)), down(at(0, 0)), down(at(0, n3)));
// Where they stand (box left, top, size) and what each knows of the light.
const stand = { pawn: [39, 144, 162], king: [184, 98, 208] };
// 16 rays from behind the two.
const rays = (() => { let d = ''; const c = [205, 235], R = 3000; for (let k = 0; k < 16; k++) { const a = (k * 22.5 + 4) * Math.PI / 180, b = a + 11.25 * Math.PI / 180; d += poly(c, [c[0] + R * Math.cos(a), c[1] + R * Math.sin(a)], [c[0] + R * Math.cos(b), c[1] + R * Math.sin(b)]); } return d; })();
const eyes = [[45, 32, 2.6, 4], [56.5, 32, 2.6, 4]];
// "Pawn / Takes / King" in the poster letters (Londrina Solid Black) as one
// path, 217 x 275, so the first picture needs no font.
const word = require('fs').readFileSync(__dirname + '/word.txt', 'utf8').trim();
const day = { sky: red, ray: '#EE4B33', a: ink, b: '#FFEBD0', side: '#120F24', ground: '#FBE8CC', nav: ink, word: paper };
const night = { sky: ink, ray: '#28224A', a: '#120F24', b: '#E3321F', side: '#0C0A19', ground: '#17142B', nav: '#0F0D1E', word: '#FFEBD0' };
Object.assign(module.exports, { tiles, side, stand, rays, eyes, word, day, night });
