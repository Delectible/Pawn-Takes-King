// Draws the app's icons and share picture from the pieces: node tool/make_icons.js
const fs = require('fs'), path = require('path'), { chromium } = require('playwright');
const root = path.join(__dirname, '..');
const uri = f => 'data:image/svg+xml;base64,' + fs.readFileSync(path.join(root, 'assets/pieces', f + '.svg')).toString('base64');
// A pawn standing over a toppled king.
const mark = (s, r) => `<div style="position:relative;overflow:hidden;width:${s}px;height:${s}px;border-radius:${r * s}px;background:#D9372C">
<div style="position:absolute;left:0;right:0;bottom:0;height:27%;background:#241A35"></div>
<img src="${uri('bK')}" style="position:absolute;width:62%;left:40%;top:32%;transform:rotate(97deg)">
<img src="${uri('wP')}" style="position:absolute;width:80%;left:-6%;top:6%"></div>`;
(async () => {
  const b = await chromium.launch(), p = await b.newPage();
  const shot = async (html, w, h, out) => {
    await p.setViewportSize({ width: w, height: h });
    await p.setContent(`<body style="margin:0;background:transparent">${html}</body>`);
    await p.waitForTimeout(150);
    await p.screenshot({ path: path.join(root, out), omitBackground: true });
  };
  await shot(mark(192, .22), 192, 192, 'web/icons/Icon-192.png');
  await shot(mark(512, .22), 512, 512, 'web/icons/Icon-512.png');
  await shot(mark(512, 0), 512, 512, 'web/icons/Icon-maskable-512.png');
  await shot(mark(192, 0), 192, 192, 'web/icons/Icon-maskable-192.png');
  await shot(mark(64, .22), 64, 64, 'web/favicon.png');
  await shot(mark(176, .22), 176, 176, 'assets/data/mark.png');
  const font = fs.readFileSync(path.join(root, 'assets/fonts/Gabarito-ExtraBold.ttf')).toString('base64');
  await shot(`<style>@font-face{font-family:G;src:url(data:font/ttf;base64,${font})}</style>
<div style="width:1200px;height:630px;background:#A894C6;display:flex;align-items:center;gap:64px;padding:0 90px;box-sizing:border-box">
${mark(330, .2)}<div style="font:800 104px/1 G;color:#241A35">Pawn<br>Takes<br>King</div></div>`, 1200, 630, 'web/share.png');
  await b.close();
})();
