// Training saved online. Every device has a private key of its own; a key
// opens one training, and a Chess.com name points to one. Typing a name is
// enough to open its training: there is no password, on purpose (Luca,
// 2026-12-25: friends and family). docs/NOTES.md, Saved online.
//
// Kept: a scrambled copy of each key, the kind of device, the name, and the
// training itself, compressed as the app sent it. Runs as a Durable Object
// (tool/deploy.js) and, for the checks, inside tool/serve.js.
const PART = 1_000_000, MOST = 6_000_000, TRAININGS = 2000, DEVICES = 20;

/** @param run (sql, ...values) => rows */
export class Players {
  constructor(run, now = Date.now) {
    this.run = run;
    this.now = now;
    this.calls = new Map();
    run('CREATE TABLE IF NOT EXISTS training (id TEXT PRIMARY KEY, rev INTEGER NOT NULL, at INTEGER NOT NULL)');
    run('CREATE TABLE IF NOT EXISTS part (id TEXT NOT NULL, n INTEGER NOT NULL, data BLOB NOT NULL, PRIMARY KEY (id, n))');
    run('CREATE TABLE IF NOT EXISTS name (low TEXT PRIMARY KEY, name TEXT NOT NULL, id TEXT NOT NULL)');
    run('CREATE TABLE IF NOT EXISTS device (key TEXT PRIMARY KEY, id TEXT NOT NULL, kind TEXT NOT NULL, seen INTEGER NOT NULL)');
  }

  async handle(req) {
    const url = new URL(req.url), from = req.headers.get('origin');
    if (req.method !== 'POST') return say(405);
    if (from && new URL(from).host !== url.host) return say(403);
    if (this.tooMany(req.headers.get('cf-connecting-ip') || '')) return say(429);
    const secret = req.headers.get('x-key') || '';
    if (!/^[0-9a-f]{32}$/.test(secret)) return say(400);
    if (+req.headers.get('content-length') > MOST) return say(413);
    const body = new Uint8Array(await req.arrayBuffer());
    if (body.length > MOST) return say(413);
    const hash = new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(secret)));
    const key = [...hash].map(b => b.toString(16).padStart(2, '0')).join('');
    // Nothing below waits: each call is done before the next one starts.
    const kind = kindOf(req.headers.get('user-agent') || ''), what = url.pathname.slice('/api/'.length);
    if (what === 'open') return this.open(key, kind, text(body));
    const [d] = this.run('SELECT id FROM device WHERE key = ?', key);
    // Deleted, here or from another device.
    if (!d) return say(410);
    this.run('UPDATE device SET seen = ?, kind = ? WHERE key = ?', this.now(), kind, key);
    const rev = +req.headers.get('x-rev') || 0;
    switch (what) {
      case 'info': return say(200, this.about(d.id, key));
      case 'read': return this.read(d.id, rev);
      case 'save': return this.save(d.id, rev, body);
      case 'unlink':
        this.run('DELETE FROM name WHERE id = ?', d.id);
        return say(200, this.about(d.id, key));
      case 'delete':
        this.drop(d.id);
        return say(200, {});
    }
    return say(404);
  }

  /// This device opens the training under a name; with `ask` it only hears if
  /// there is one. A new name goes to the training this device has if
  /// that has no name, and otherwise starts a new one.
  open(key, kind, body) {
    let q;
    try { q = JSON.parse(body); } catch { return say(400); }
    const name = String(q.name ?? '').trim(), low = name.toLowerCase();
    if (!/^[a-z0-9_-]{2,30}$/.test(low)) return say(400);
    const [had] = this.run('SELECT id FROM device WHERE key = ?', key), [there] = this.run('SELECT id FROM name WHERE low = ?', low);
    if (q.ask) return say(200, { found: !!there });
    let id = there?.id;
    if (!id && had && !this.run('SELECT low FROM name WHERE id = ?', had.id).length) id = had.id;
    if (!id) {
      if (this.run('SELECT count(*) AS n FROM training')[0].n >= TRAININGS) return say(507);
      id = crypto.randomUUID();
      this.run('INSERT INTO training VALUES (?, 0, ?)', id, this.now());
    }
    if (!there) this.run('INSERT INTO name VALUES (?, ?, ?)', low, name, id);
    this.run('INSERT INTO device VALUES (?, ?, ?, ?) ON CONFLICT (key) DO UPDATE SET id = excluded.id, kind = excluded.kind, seen = excluded.seen', key, id, kind, this.now());
    this.run('DELETE FROM device WHERE id = ? AND key NOT IN (SELECT key FROM device WHERE id = ? ORDER BY seen DESC LIMIT ?)', id, id, DEVICES);
    // Left behind with no name and no device, nothing could open it again.
    if (had && had.id !== id && !this.run('SELECT low FROM name WHERE id = ?', had.id).length && !this.run('SELECT key FROM device WHERE id = ?', had.id).length) this.drop(had.id);
    return say(200, { found: !!there, ...this.about(id, key) });
  }

  about(id, key) {
    const [t] = this.run('SELECT rev, at FROM training WHERE id = ?', id);
    return {
      rev: t.rev, at: t.at, name: this.nameOf(id),
      devices: this.run('SELECT key, kind, seen FROM device WHERE id = ? ORDER BY seen DESC', id).map(d => ({ kind: d.kind, seen: d.seen, here: d.key === key })),
    };
  }

  nameOf(id) { return this.run('SELECT name FROM name WHERE id = ?', id)[0]?.name ?? ''; }

  read(id, rev) {
    const [t] = this.run('SELECT rev FROM training WHERE id = ?', id), h = { 'X-Rev': String(t.rev), 'X-Name': this.nameOf(id) };
    if (t.rev === rev || !t.rev) return new Response(null, { status: 204, headers: h });
    const parts = this.run('SELECT data FROM part WHERE id = ? ORDER BY n', id).map(p => new Uint8Array(p.data));
    const all = new Uint8Array(parts.reduce((n, p) => n + p.length, 0));
    let at = 0;
    for (const p of parts) { all.set(p, at); at += p.length; }
    return new Response(all, { headers: { ...h, 'Content-Type': 'application/octet-stream' } });
  }

  save(id, rev, data) {
    const [t] = this.run('SELECT rev FROM training WHERE id = ?', id), h = { 'X-Name': this.nameOf(id) };
    // Something newer is there: the device joins it with its own first.
    if (t.rev !== rev) return new Response(null, { status: 409, headers: { ...h, 'X-Rev': String(t.rev) } });
    if (!data.length) return say(400);
    this.run('DELETE FROM part WHERE id = ?', id);
    for (let n = 0; n * PART < data.length; n++) this.run('INSERT INTO part VALUES (?, ?, ?)', id, n, data.slice(n * PART, (n + 1) * PART));
    this.run('UPDATE training SET rev = ?, at = ? WHERE id = ?', rev + 1, this.now(), id);
    return new Response(null, { status: 200, headers: { ...h, 'X-Rev': String(rev + 1) } });
  }

  drop(id) {
    for (const t of ['training', 'part', 'name', 'device']) this.run(`DELETE FROM ${t} WHERE id = ?`, id);
  }

  /// 240 calls a minute from one place.
  tooMany(ip) {
    const m = Math.floor(this.now() / 60000);
    if (this.minute !== m) { this.minute = m; this.calls.clear(); }
    const n = (this.calls.get(ip) || 0) + 1;
    this.calls.set(ip, n);
    return n > 240;
  }
}

const text = b => new TextDecoder().decode(b);
const say = (status, body) => new Response(body ? JSON.stringify(body) : null, { status, headers: { 'Content-Type': 'application/json' } });

function kindOf(ua) {
  if (/iPhone/.test(ua)) return 'iPhone';
  if (/iPad/.test(ua)) return 'iPad';
  if (/Android/.test(ua)) return /Mobile/.test(ua) ? 'Android phone' : 'Android tablet';
  if (/Windows/.test(ua)) return 'Windows computer';
  if (/Macintosh/.test(ua)) return 'Mac';
  if (/CrOS/.test(ua)) return 'Chromebook';
  return /Linux/.test(ua) ? 'Linux computer' : 'Browser';
}
