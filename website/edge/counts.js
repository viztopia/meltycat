// The Skins page's download counts: a cat, accessory or perch taken home (downloaded or copied), per day. Nothing about
// the visitor is kept. Only what the page offers is counted, so the public totals hold no made-up names.
export const BUILT_IN_ITEMS = ['top-hat', 'carrot-nose', 'coal-eyes', 'snowman-scarf', 'sleepy-eyes', 'long-lashes', 'sparkle-eyes', 'beret', 'santa', 'crown', 'head-bow', 'ear-flower', 'glasses', 'star-clip', 'bow-tie',
  'bell-collar', 'scarf', 'capelet', 'wings', 'tail-ribbon', 'tail-bell'];
export const BUILT_IN_PERCHES = ['maple', 'honey', 'dipped', 'branch', 'sisal', 'bark'];
const INDEX = 'https://data.meltycat.app/index.json';
const ID = /^[a-z0-9-]{1,64}$/;

export function parseHit(body) {
  if (!body || typeof body !== 'object') return null;
  const {kind, id, how} = body;
  if (!['cat', 'item', 'perch'].includes(kind) || !['download', 'copy'].includes(how) || typeof id !== 'string' || !ID.test(id)) return null;
  return {kind, id, how};
}

export async function offered({kind, id}) {
  if ({item: BUILT_IN_ITEMS, perch: BUILT_IN_PERCHES}[kind]?.includes(id)) return true;
  const res = await fetch(INDEX, {cf: {cacheTtl: 300, cacheEverything: true}});
  if (!res.ok) return false;
  const index = await res.json();
  return ({cat: index.cats, item: index.accessories, perch: index.perches}[kind] || []).some(e => e.id === id);
}

const SCHEMA = 'CREATE TABLE IF NOT EXISTS counts (day TEXT NOT NULL, kind TEXT NOT NULL, id TEXT NOT NULL, how TEXT NOT NULL, n INTEGER NOT NULL, PRIMARY KEY (day, kind, id, how))';
let ready = null;
const ensure = db => ready ??= db.prepare(SCHEMA).run().catch(e => { ready = null; throw e; });

export async function record(db, {kind, id, how}, day = new Date().toISOString().slice(0, 10)) {
  await ensure(db);
  await db.prepare('INSERT INTO counts (day, kind, id, how, n) VALUES (?, ?, ?, ?, 1) ON CONFLICT (day, kind, id, how) DO UPDATE SET n = n + 1')
    .bind(day, kind, id, how).run();
}

export async function totals(db) {
  await ensure(db);
  const {results} = await db.prepare('SELECT kind, id, how, SUM(n) AS n FROM counts GROUP BY kind, id, how ORDER BY kind, id, how').all();
  const out = {cats: {}, items: {}, perches: {}};
  for (const r of results) {
    const group = out[{cat: 'cats', item: 'items', perch: 'perches'}[r.kind]];
    group[r.id] ??= {download: 0, copy: 0};
    group[r.id][r.how] = Number(r.n);
  }
  return out;
}
