// Puts the built site live at chess.dingodigital.app (and the first address,
// chess.darkroomcamera.app), as two Cloudflare Workers:
//   flutter build web --release --wasm && node tool/deploy.js [--dry]
// The files travel inside the Workers, already compressed: a cloud session
// can't upload them separately (docs/NOTES.md, Hosting). A Worker holds 3 MB,
// so the chess engine has its own, `pawn-takes-king-engine`. It has no address:
// only the site's Worker, `pawn-takes-king`, can ask it. The site's Worker also
// keeps the trainings saved online (server/players.mjs), in a Durable Object.
const fs=require('fs'),z=require('zlib'),p=require('path'),c=require('crypto');
const T={html:'text/html; charset=utf-8',js:'text/javascript; charset=utf-8',mjs:'text/javascript; charset=utf-8',json:'application/json',wasm:'application/wasm',png:'image/png',svg:'image/svg+xml',txt:'text/plain; charset=utf-8',ttf:'font/ttf',otf:'font/otf',ico:'image/x-icon',webmanifest:'application/manifest+json'};
const root=p.join(__dirname,'..'),site=p.join(root,'build/web'),H=require('./headers').headers(fs.readFileSync(site+'/index.html','utf8'));
// The drawing engine comes from Google's CDN, as Flutter does by default.
const all=fs.readdirSync(site,{recursive:true}).sort().filter(f=>fs.statSync(p.join(site,f)).isFile()&&!f.startsWith('canvaskit')&&f!=='_headers'&&f!=='.last_build_id');
function pack(name,files,config,players){const out=p.join(root,'build/worker',name);
 fs.rmSync(out,{recursive:true,force:true});fs.mkdirSync(out+'/data',{recursive:true});
 let imp='',map='',tot=0;
 files.forEach((f,n)=>{const b=fs.readFileSync(p.join(site,f)),o=z.brotliCompressSync(b,{params:{[z.constants.BROTLI_PARAM_QUALITY]:11,[z.constants.BROTLI_PARAM_LGWIN]:22}});
  fs.writeFileSync(`${out}/data/f${n}.bin`,o);tot+=o.length;imp+=`import f${n} from './data/f${n}.bin';\n`;
  map+=`${JSON.stringify('/'+f)}:[f${n},${JSON.stringify(T[p.extname(f).slice(1)]||'application/octet-stream')},'W/"${c.createHash('sha1').update(b).digest('hex').slice(0,16)}"'],\n`});
 fs.writeFileSync(out+'/worker.js',imp+`const files={${map}},H=${JSON.stringify(H)};
${players?"import {DurableObject} from 'cloudflare:workers';import {Players} from './players.mjs';\nexport class Trainings extends DurableObject{constructor(c,e){super(c,e);this.p=new Players((q,...v)=>c.storage.sql.exec(q,...v).toArray())}fetch(r){return this.p.handle(r)}}\n":''}export default {async fetch(req,env){
 if(env.TRAININGS&&new URL(req.url).pathname.startsWith('/api/')){const a=await env.TRAININGS.get(env.TRAININGS.idFromName('all')).fetch(req);const r=new Response(a.body,a);for(const[k,v]of Object.entries({...H,'Cache-Control':'no-store'}))r.headers.set(k,v);return r}
 if(req.method!=='GET'&&req.method!=='HEAD')return new Response('Not allowed',{status:405});
 let path;try{path=decodeURIComponent(new URL(req.url).pathname)}catch{return new Response('Bad address',{status:400})}
 if(env.ENGINE&&path.startsWith('/engine/'))return env.ENGINE.fetch(req);
 const hit=files[path==='/'?'/index.html':path];
 if(!hit)return new Response('Not found',{status:404});
 const [body,type,tag]=hit;
 const h={'Content-Type':type,'ETag':tag,'Cache-Control':path.startsWith('/engine/')?'public, max-age=604800':'no-cache',...H};
 if(type.startsWith('text/html'))h['Cross-Origin-Resource-Policy']='same-site';
 if((req.headers.get('If-None-Match')||'').includes(tag))return new Response(null,{status:304,headers:h});
 return new Response(req.method==='HEAD'?null:body,{headers:{...h,'Content-Encoding':'br'},encodeBody:'manual'});
}};`);
 fs.writeFileSync(out+'/wrangler.jsonc',JSON.stringify({name,main:'worker.js',compatibility_date:'2026-12-01',preview_urls:false,rules:[{type:'Data',globs:['**/*.bin'],fallthrough:false}],...config}));
 if(players)fs.copyFileSync(p.join(root,'server/players.mjs'),out+'/players.mjs');
 console.log(name,files.length,'files',tot,'bytes');
 if(tot>3e6)throw Error('Too big for one Worker');
 return out}
const engine=f=>f.startsWith('engine'),outs=[
 pack('pawn-takes-king-engine',all.filter(engine),{workers_dev:false}),
 // The engine goes first: the site asks for it.
 pack('pawn-takes-king',all.filter(f=>!engine(f)),{workers_dev:true,durable_objects:{bindings:[{name:'TRAININGS',class_name:'Trainings'}]},migrations:[{tag:'v1',new_sqlite_classes:['Trainings']}],services:[{binding:'ENGINE',service:'pawn-takes-king-engine'}],routes:['chess.dingodigital.app','chess.darkroomcamera.app'].map(pattern=>({pattern,custom_domain:true}))},true),
];
if(process.argv[2]!=='--dry')for(const cwd of outs)require('child_process').execSync('npx --yes wrangler@4 deploy',{cwd,stdio:['ignore','inherit','inherit'],env:{CLOUDFLARE_API_TOKEN:'proxy-injected',WRANGLER_SEND_METRICS:'false',WRANGLER_HIDE_BANNER:'true',...process.env}});
