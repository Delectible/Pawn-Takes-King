// Puts the built site live at chess.dingodigital.app (and the first address,
// chess.darkroomcamera.app), as the Cloudflare
// Worker `pawn-takes-king`:  flutter build web --release --wasm && node tool/deploy.js
// The files travel inside the Worker, already compressed: a cloud session can't
// upload them separately (docs/NOTES.md, Hosting). The limit is 3 MB in all.
const fs=require('fs'),z=require('zlib'),p=require('path'),c=require('crypto');
const T={html:'text/html; charset=utf-8',js:'text/javascript; charset=utf-8',mjs:'text/javascript; charset=utf-8',json:'application/json',wasm:'application/wasm',png:'image/png',svg:'image/svg+xml',txt:'text/plain; charset=utf-8',ttf:'font/ttf',otf:'font/otf',ico:'image/x-icon',webmanifest:'application/manifest+json'};
const root=p.join(__dirname,'..'),out=p.join(root,'build/worker'),site=p.join(root,'build/web');
fs.rmSync(out,{recursive:true,force:true});fs.mkdirSync(out+'/data',{recursive:true});
let imp='',map='',n=0,tot=0;
for(const f of fs.readdirSync(site,{recursive:true}).sort()){const a=p.join(site,f);
 // The drawing engine comes from Google's CDN, as Flutter does by default.
 if(!fs.statSync(a).isFile()||f.startsWith('canvaskit')||f==='_headers'||f==='.last_build_id')continue;
 const b=fs.readFileSync(a),o=z.brotliCompressSync(b,{params:{[z.constants.BROTLI_PARAM_QUALITY]:11,[z.constants.BROTLI_PARAM_LGWIN]:22}});
 fs.writeFileSync(`${out}/data/f${n}.bin`,o);tot+=o.length;imp+=`import f${n} from './data/f${n}.bin';\n`;
 map+=`${JSON.stringify('/'+f)}:[f${n},${JSON.stringify(T[p.extname(f).slice(1)]||'application/octet-stream')},'W/"${c.createHash('sha1').update(b).digest('hex').slice(0,16)}"'],\n`;n++}
fs.writeFileSync(out+'/worker.js',imp+`const files={${map}};
export default {fetch(req){
 if(req.method!=='GET'&&req.method!=='HEAD')return new Response('Not allowed',{status:405});
 let path;try{path=decodeURIComponent(new URL(req.url).pathname)}catch{return new Response('Bad address',{status:400})}
 const hit=files[path==='/'?'/index.html':path];
 if(!hit)return new Response('Not found',{status:404});
 const [body,type,tag]=hit;
 const h={'Content-Type':type,'ETag':tag,'Cache-Control':path.startsWith('/engine/')?'public, max-age=604800':'no-cache','Cross-Origin-Opener-Policy':'same-origin','Cross-Origin-Embedder-Policy':'credentialless','X-Content-Type-Options':'nosniff','Referrer-Policy':'strict-origin-when-cross-origin','X-Robots-Tag':'noindex','Content-Security-Policy':"frame-ancestors 'self' https://dingodigital.app"};
 if(type.startsWith('text/html'))h['Cross-Origin-Resource-Policy']='same-site';
 if((req.headers.get('If-None-Match')||'').includes(tag))return new Response(null,{status:304,headers:h});
 return new Response(req.method==='HEAD'?null:body,{headers:{...h,'Content-Encoding':'br'},encodeBody:'manual'});
}};`);console.log(n,'files',tot,'bytes')

fs.writeFileSync(out+'/wrangler.jsonc',JSON.stringify({name:'pawn-takes-king',main:'worker.js',compatibility_date:'2026-12-01',workers_dev:true,preview_urls:false,routes:['chess.dingodigital.app','chess.darkroomcamera.app'].map(pattern=>({pattern,custom_domain:true})),rules:[{type:'Data',globs:['**/*.bin'],fallthrough:false}]}));
if(tot>3e6)throw Error('Too big for one Worker');
if(process.argv[2]!=='--dry')require('child_process').execSync('npx --yes wrangler@4 deploy',{cwd:out,stdio:['ignore','inherit','inherit'],env:{CLOUDFLARE_API_TOKEN:'proxy-injected',WRANGLER_SEND_METRICS:'false',WRANGLER_HIDE_BANNER:'true',...process.env}});
