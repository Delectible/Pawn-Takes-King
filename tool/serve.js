// Serves build/web with the site's headers, and the online copy of the
// training kept in memory: node tool/serve.js [port]
const http = require('http'), fs = require('fs'), path = require('path');
const root = process.env.SITE || path.join(__dirname, '../build/web'), port = +process.argv[2] || 8123;
// The tests of saving online run without a build.
if (fs.existsSync(path.join(root, 'index.html'))) require('./offline').write();
const types = { html: 'text/html', js: 'text/javascript', mjs: 'text/javascript', wasm: 'application/wasm', json: 'application/json', png: 'image/png', svg: 'image/svg+xml', ttf: 'font/ttf', otf: 'font/otf' };
const { DatabaseSync } = require('node:sqlite'), db = new DatabaseSync(':memory:');
const players = import('../server/players.mjs').then(m => new m.Players((q, ...v) => db.prepare(q).all(...v)));
http.createServer(async (q, r) => {
  if (q.url.startsWith('/api/')) {
    const parts = [];
    for await (const x of q) parts.push(x);
    const a = await (await players).handle(new Request('http://' + q.headers.host + q.url, { method: q.method, headers: q.headers, ...(q.method === 'POST' && { body: Buffer.concat(parts) }) }));
    r.writeHead(a.status, { ...Object.fromEntries(a.headers), 'Cache-Control': 'no-store' });
    return r.end(Buffer.from(await a.arrayBuffer()));
  }
  let f = path.join(root, path.normalize(decodeURIComponent(q.url.split('?')[0])));
  if (!f.startsWith(root) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) f = path.join(root, 'index.html');
  r.writeHead(200, { 'Content-Type': types[f.split('.').pop()] || 'text/plain', 'Cache-Control': 'no-cache', ...require('./headers').headers(fs.readFileSync(path.join(root, 'index.html'), 'utf8')), ...(f.endsWith('.html') && { 'Cross-Origin-Resource-Policy': 'same-site' }) });
  fs.createReadStream(f).pipe(r);
}).listen(port, () => console.log('http://localhost:' + port));
