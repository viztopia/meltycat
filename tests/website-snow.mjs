// The site's snow (website/public/snow.js) keeps to the app's rules, and the page's perches are the app's own files.
// Run: node tests/website-snow.mjs
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import {fileURLToPath} from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const read = file => fs.readFileSync(path.join(root, file), 'utf8');
const context = {TextEncoder, TextDecoder};
vm.createContext(context);
vm.runInContext(`${read('website/public/cat.js')}\n${read('website/public/snow.js')};globalThis.MeltySnow = MeltySnow;`, context);
const {Snow, Pile, Bed} = context.MeltySnow;
let failures = 0, seed = 7;
const check = (ok, message) => { if (!ok) { failures++; console.log(`FAIL: ${message}`); } };
const random = () => { seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648; };

// A plain hump of a cat, 30 units high over the ledge.
const hump = () => ({floor: Array.from({length: 340}, (_, i) => i < 20 || i > 320 ? null : 42 + ((i - 170) / 150) ** 2 * 18), onHead: Array.from({length: 340}, (_, i) => i < 140)});
const pile = new Pile({isLonghair: false}, hump), room = 300;
const run = (snow, seconds, world) => { for (let t = 0; t < seconds; t += 1 / 60) snow.step(1 / 60, {pile, room, ...world}); };
const asleep = {asleep: true, alert: 0}, awake = {asleep: false, alert: 1};

const snow = new Snow(random);
check(snow.idle, 'nothing to draw before it snows');
snow.fillSky(pile, room);
check(snow.air.length > 60, 'a reader arrives to flakes in the air');
run(snow, 20, asleep);
const deep = snow.coat.mean(30, 140);
check(deep > 5 && deep <= 10, `twenty seconds cover the cat: ${deep.toFixed(1)}`);
check(snow.ledge.mean(-60, 100) > 2.5 && snow.ledge.height(151.5) < 1, 'and the ledge, thin at the corner');
check(snow.ledge.height(-225) < .5, 'thinning out to the left');

const lying = pile.lying(80, snow.shown.coat);
snow.brush({x: 60, y: lying.floor}, {x: 100, y: lying.floor}, .3, pile);
check(snow.coat.height(80) < .5 && snow.coat.height(130) > 3, 'a slow stroke clears its patch and no more');
check(snow.crumbs.length > 0 && !snow.shed, 'crumbs fly and the cat sleeps on');

run(snow, .1, awake);
check(snow.shed && snow.shed.shakes && snow.coat.isEmpty, 'woken, it shakes the coat off');
check(Math.abs(snow.pose({alert: 1, eyeOpen: 1, grooveTilt: 0, earTwitch: 0, dreamCount: 0}).grooveTilt) > 0, 'shaking its head');
run(snow, 14, awake);
check(snow.idle, 'awake, it all melts away');

// A hat's bobble hangs over the back: the snow under it lies as it does elsewhere, not heaped up toward the bobble.
const bobble = new Pile({isLonghair: false}, () => ({floor: Array.from({length: 340}, (_, i) => i < 20 || i > 320 ? null : i < 186 ? 4 : 42), onHead: Array.from({length: 340}, (_, i) => i < 186)}));
const even = new Bed(0, 170, .5);
for (let x = 0; x < 170; x += .5) even.land(x, 40, () => 9);
const beside = bobble.heights(even), far = Math.max(...beside.slice(220, 280));
check(far > 5 && Math.max(...beside.slice(186, 220)) <= far + 1, `no heap beside a drop: ${Math.max(...beside.slice(186, 220)).toFixed(1)} against ${far.toFixed(1)}`);

const thin = new Snow(random);
run(thin, 9, asleep);
thin.coat.melt(thin.coat.mean(30, 140) - 1);
run(thin, .1, awake);
check(!thin.shed || !thin.shed.shakes, 'a dusting only slides off');

const perches = fs.readdirSync(path.join(root, 'perches')).filter(f => f.endsWith('.meltyperch'));
check(perches.length === 6 && perches.every(f => read(`perches/${f}`) === read(`website/public/perches/${f}`)), 'the page has the app\'s perches');
const order = read('macos/Sources/Shelf.swift').match(/static let order = \[(.*?)\]/)[1].replace(/"/g, '\'');
check(read('website/public/site.js').includes(`const PERCHES = [${order}]`), 'in the app\'s order');

// The pages call the snow what the app's menu calls it, and the full-screen picture carries nothing that looks clickable.
const words = lang => read('macos/Sources/Localization.swift').match(new RegExp(`"${lang}": AmbienceText\\(title: "(.*?)", snow: "(.*?)"\\)`)).slice(1);
for (const [page, lang] of [['website/public/index.html', 'en'], ['website/public/zh/index.html', 'zh-CN']]) {
  const html = read(page), act = html.match(/<section class="act" data-title="(?:weather|天气)">([\s\S]*?)<\/section>/)[1];
  for (const word of words(lang)) check(act.includes(word), `${page}: the snow act names ${word}`);
  check((html.match(/<div class="film"[\s\S]*?<div class="grain">/)[0].match(/<svg/g) || []).length === 1, `${page}: only the view fills the screen`);
}

// Acts, panes, skies and scrollbar colours are matched by position.
for (const page of ['website/public/index.html', 'website/public/zh/index.html']) {
  const html = read(page), count = re => (html.match(re) || []).length;
  const day = ['notes', 'photos', 'sketch', 'player', 'dress', 'weather', 'term', 'full', 'install'];
  check([...html.matchAll(/<div class="pane (\w+)/g)].map(m => m[1]).join() === day.join(), `${page}: what the cat always does, then what can be turned on`);
  const acts = count(/<section class="act/g), sky = html.match(/id="sky">([\s\S]*?)<\/div>/)[1];
  check(count(/<div class="pane /g) === acts && (sky.match(/<i /g) || []).length === acts, `${page}: a pane and a sky for each of ${acts} acts`);
  for (const list of ['SKY_TRACK', 'SKY_THUMB']) {
    const colours = read('website/public/site.js').match(new RegExp(`const ${list} = \\[(.*)\\]`))[1].split(',').length;
    check(colours === acts, `${list} has ${colours} colours for ${acts} acts`);
  }
}
console.log(failures ? `${failures} failure(s)` : 'website snow OK');
process.exit(failures ? 1 : 0);
