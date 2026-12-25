// Fills in build/web/sw.js: the version (a hash of every file and header) and
// what to keep for use without a connection. tool/serve.js and tool/deploy.js
// do it themselves, so there's nothing to remember.
const fs = require('fs'), p = require('path'), c = require('crypto');
exports.write = () => {
  const site = process.env.SITE || p.join(__dirname, '../build/web'), read = f => fs.readFileSync(p.join(site, f));
  const all = fs.readdirSync(site, { recursive: true }).filter(f => fs.statSync(p.join(site, f)).isFile()).map(f => f.split(p.sep).join('/')).sort();
  const files = all.filter(f => !/^(canvaskit\/|_headers|\.last_build_id|flutter_service_worker\.js|flutter\.js|sw\.js|build\.json|share\.png)/.test(f));
  const source = fs.readFileSync(p.join(__dirname, '../web/sw.js'), 'utf8'), h = c.createHash('sha256').update(source);
  h.update(JSON.stringify(require('./headers').headers(read('index.html').toString())));
  for (const f of files) h.update(f + '\0').update(read(f));
  const v = h.digest('hex').slice(0, 16), engine = /"engineRevision":"(\w+)"/.exec(read('flutter_bootstrap.js'))[1];
  const sums = Object.fromEntries(files.map(f => [f === 'index.html' ? '' : f, c.createHash('sha256').update(read(f)).digest('base64')]));
  fs.writeFileSync(p.join(site, 'sw.js'), source.replace("'@VERSION@'", `'${v}'`).replace("'@ENGINE@'", `'${engine}'`).replace("{'@SUMS@': ''}", () => JSON.stringify(sums)));
  fs.writeFileSync(p.join(site, 'build.json'), JSON.stringify({ v }));
  return v;
};
if (require.main === module) console.log(exports.write());
