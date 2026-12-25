// Serves build/web with the site's headers: node tool/serve.js [port]
const http = require('http'), fs = require('fs'), path = require('path');
const root = path.join(__dirname, '../build/web'), port = +process.argv[2] || 8123;
const types = { html: 'text/html', js: 'text/javascript', mjs: 'text/javascript', wasm: 'application/wasm', json: 'application/json', png: 'image/png', svg: 'image/svg+xml', ttf: 'font/ttf', otf: 'font/otf' };
http.createServer((q, r) => {
  let f = path.join(root, path.normalize(decodeURIComponent(q.url.split('?')[0])));
  if (!f.startsWith(root) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) f = path.join(root, 'index.html');
  r.writeHead(200, { 'Content-Type': types[f.split('.').pop()] || 'text/plain', 'Cache-Control': 'no-cache', 'Cross-Origin-Opener-Policy': 'same-origin', 'Cross-Origin-Embedder-Policy': 'credentialless', 'Content-Security-Policy': "frame-ancestors 'self' https://dingodigital.app", ...(f.endsWith('.html') && { 'Cross-Origin-Resource-Policy': 'same-site' }) });
  // (The page says who may show it: tool/deploy.js.)
  fs.createReadStream(f).pipe(r);
}).listen(port, () => console.log('http://localhost:' + port));
