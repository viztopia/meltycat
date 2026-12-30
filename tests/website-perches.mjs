// The Skins page's third tab builds a perch from a board, a pair of cups and a pair of cords (perches/parts.js).
// This checks that its sets are the app's own files, that anything one can put together there is a file the app takes,
// and that both pages have what the tab needs and the ways to it hold. Run: node tests/website-perches.mjs
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import {fileURLToPath} from 'node:url';
import {BUILT_IN_PERCHES} from '../website/edge/counts.js';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const read = file => fs.readFileSync(path.join(root, file), 'utf8');
let failures = 0;
const check = (ok, message) => { if (!ok) { failures++; console.log(`FAIL: ${message}`); } };
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

const context = vm.createContext({structuredClone});
vm.runInContext(`${read('website/public/perches/parts.js')};globalThis.Perches = Perches;`, context);
const {Perches} = context;
const {SETS, BOARDS, CUPS, CORDS} = Perches;

// The sets are the app's perches, in the menu's order.
const order = /static let order = \[(.*?)\]/.exec(read('macos/Sources/Shelf.swift'))[1].match(/[\w]+/g);
check(same(SETS.map(s => s.id), order), `the sets in menu order: ${SETS.map(s => s.id)}`);
for (const set of SETS) {
  const file = JSON.parse(read(`perches/${set.id}.meltyperch`));
  check(same(Perches.bake(Perches.start(set.id)), file.shapes), `${set.id}: drawn as the app's own file`);
  check(read(`website/public/perches/${set.id}.meltyperch`) === read(`perches/${set.id}.meltyperch`), `${set.id}: served as it is in the app`);
}
check(read('website/public/perches/guide.md') === read('perches/GUIDE.md'), 'the guide is the app\'s own');

// Whatever is put together, the app takes it: what ShelfSpec.parse asks for, and nothing outside the drawn area.
const hexes = /^#[0-9A-F]{6}$/;
for (const board of BOARDS) for (const cup of [null, ...CUPS]) for (const cord of [null, ...CORDS]) {
  if (!cup !== !cord) continue;
  const design = Perches.start(board.id);
  Perches.put(design, 'cup', cup?.id ?? null);
  Perches.put(design, 'cord', cord?.id ?? null);
  const what = `${board.id} + ${cup?.id} + ${cord?.id}`, shapes = Perches.bake(design);
  check(shapes.length > 0 && shapes.length <= 200, `${what}: ${shapes.length} shapes`);
  for (const s of shapes) {
    check(hexes.test(s.color) && (s.stroke === undefined || hexes.test(s.stroke)), `${what}: colours ${s.color} ${s.stroke}`);
    check(/^[MLCQZ\d\s.-]+$/.test(s.path), `${what}: a path the app reads`);
    const n = s.path.match(/-?[\d.]+/g).map(Number);
    check(n.every(Number.isFinite) && n.every((v, i) => i % 2 ? v >= -44 && v <= 132 : v >= -64 && v <= 162), `${what}: inside the drawn area`);
  }
}

// No cup without a cord, and no cord without a cup.
{
  const d = Perches.start('maple');
  Perches.put(d, 'cord', null);
  check(d.cup === null && d.cord === null && Perches.bake(d).length === 3, 'taking the cords off takes the cups off');
  Perches.put(d, 'cup', 'daisy');
  check(d.cup === 'daisy' && d.cord !== null, 'a cup brings a cord');
  Perches.put(d, 'cup', null);
  Perches.put(d, 'cord', 'jute');
  check(d.cord === 'jute' && d.cup !== null, 'a cord brings a cup');
}

// An outline follows its colour until it is given one of its own.
{
  const d = Perches.start('maple');
  Perches.paint(d, 'board', 'main', '#335577');
  const line = d.colors.board.line;
  check(line !== '#AE9369' && parseInt(line.slice(1, 3), 16) < 0x33, `the outline is a darker shade of the new wood: ${line}`);
  Perches.paint(d, 'board', 'line', '#FF0000');
  Perches.paint(d, 'board', 'main', '#AABBCC');
  check(d.colors.board.line === '#FF0000', 'one chosen by hand stays');
  Perches.reset(d, 'board');
  check(d.colors.board.main === '#EAD7B7' && d.colors.board.line === '#AE9369', 'and all of it can go back');
}

// A perch taken home opens here again as it was, part by part; any other keeps its shapes and lends its colours.
{
  const d = Perches.start('branch');
  Perches.put(d, 'cup', 'paw');
  Perches.paint(d, 'cord', 'leaf', '#123456');
  const text = Perches.file(d, '  My branch  ', 'me'), file = JSON.parse(text), again = Perches.open(text);
  check(file.format === 'meltycat-perch' && file.formatVersion === 1 && file.name === 'My branch' && file.author === 'me', 'a perch file');
  check(again.name === 'My branch' && again.author === 'me' && same(Perches.bake(again.design), file.shapes) && again.design.cup === 'paw', 'opens again as it was');
  check(SETS.every(s => Perches.open(read(`perches/${s.id}.meltyperch`)).design.board === s.id), "the app's own files are known");
  const sisal = JSON.parse(read('perches/sisal.meltyperch'));
  sisal.shapes.pop();
  const plain = Perches.open(JSON.stringify(sisal));
  check(plain.design.shapes?.length === 5 && same(Perches.bake(plain.design), sisal.shapes), 'a perch from elsewhere is kept as drawn');
  const [first] = Perches.shades(plain.design);
  Perches.repaint(plain.design, first, '#ABCDEF');
  check(Perches.bake(plain.design).some(s => s.color === '#ABCDEF') && !Perches.shades(plain.design).includes(first), 'its colours can be changed');
  file.shapes[0].color = '#000000';
  check(Perches.open(JSON.stringify(file)).design.shapes, 'parts that no longer say what the shapes are give way to the shapes');
  const refused = (text, why) => { try { Perches.open(text); check(false, `refused: ${why}`); } catch (e) { check(why.test(e.message), `${why}: ${e.message}`); } };
  refused('{', /not valid JSON/);
  refused(read('skins/black.meltycat'), /meltycat-perch/);
  refused(JSON.stringify({...file, formatVersion: 2}), /newer/);
  refused(JSON.stringify({...file, name: ' '}), /name/);
  refused(JSON.stringify({...file, shapes: []}), /shapes/);
  refused(JSON.stringify({...file, shapes: [{color: 'red', path: 'M 0 0 Z'}]}), /shapes\[0\]\.color/);
  refused(JSON.stringify({...file, shapes: [{color: '#123456', path: 'M 0 0 A 1 1'}]}), /shapes\[0\]\.path/);
  check(Perches.open('Here you are:\n```json\n' + text + '\n```\nEnjoy!').name === 'My branch', "an AI's whole reply will do");
}

// Palettes: every built-in perch has at least two, all of them files the app takes, and each can be picked and taken home.
for (const set of SETS) {
  const d = Perches.start(set.id), ways = Perches.ways(d);
  check(ways.length >= 2, `${set.id}: ${ways.length} palettes`);
  check(same(Perches.bake(ways[0].design), Perches.bake(d)) && ways[0].name === null, `${set.id}: its own comes first`);
  check(new Set(ways.map(w => JSON.stringify(Perches.bake(w.design)))).size === ways.length, `${set.id}: no two alike`);
  for (const w of ways.slice(1)) {
    check(w.name.en && w.name['zh-CN'], `${set.id}: a palette named in both languages`);
    const shapes = Perches.bake(w.design);
    check(same(shapes.map(s => s.path), Perches.bake(d).map(s => s.path)), `${set.id} ${w.name.en}: the same drawing`);
    check(shapes.every(s => hexes.test(s.color) && (s.stroke === undefined || hexes.test(s.stroke))), `${set.id} ${w.name.en}: colours`);
    const again = Perches.open(Perches.file(w.design, 'x', ''));
    check(again.design.board === set.id && same(Perches.bake(again.design), shapes) && Perches.ways(again.design).length === ways.length, `${set.id} ${w.name.en}: opens again with all its palettes`);
  }
}
{
  const d = Perches.start('maple');
  Perches.put(d, 'cup', 'daisy');
  check(Perches.ways(d).length === 0, 'other parts, no palettes');
}
// A perch from elsewhere brings its own: each says what the drawing's colours turn into.
{
  const A = '#AA0000', B = '#BB0000', C = '#CC0000', path = 'M 0 0 L 9 0 L 9 9 Z';
  const raw = {format: 'meltycat-perch', formatVersion: 1, name: 'Two', author: 'me', shapes: [{color: A, path, stroke: B, strokeWidth: 1}, {color: C, path}],
    colorways: [{name: {en: 'Blue', 'zh-CN': '蓝'}, colors: {[A]: '#0000AA', '#bb0000': '#0000bb'}}, {name: 'Plain', colors: {[A]: '#EEEEEE', [B]: '#EEEEEE', [C]: '#EEEEEE'}}]};
  const read1 = o => Perches.open(JSON.stringify(o)).design, look = d => Perches.bake(d).flatMap(s => [s.color, s.stroke]).filter(Boolean);
  const d = read1(raw), ways = Perches.ways(d);
  check(same(look(d), [A, B, C]) && ways.length === 3, 'a perch with palettes opens in its own colours');
  check(same(look(ways[1].design), ['#0000AA', '#0000BB', C]), `colours left out stay: ${look(ways[1].design)}`);
  check(Perches.ways(read1({...raw, colorways: undefined})).length === 0, 'without palettes there is nothing to pick');
  // Taken home in another palette, that one leads and the rest come along, its own as Original.
  const back = Perches.ways(read1(JSON.parse(Perches.file(ways[1].design, 'Two', 'me'))));
  check(same(look(back[0].design), ['#0000AA', '#0000BB', C]), 'the palette picked leads the file');
  check(same(back.slice(1).map(w => w.name.en ?? w.name), ['Original', 'Plain']) && same(look(back[1].design), [A, B, C]), 'the rest come along');
  // One that makes two colours the same can still be told apart in the file, by a shade no one sees.
  const flat = Perches.ways(read1(JSON.parse(Perches.file(ways[2].design, 'Two', 'me'))));
  check(look(flat[0].design).every(c => /^#EEEEE[EF]$|^#EEEEF0$/.test(c)) && same(look(flat[1].design), [A, B, C]), `and turns back: ${look(flat[0].design)} ${look(flat[1].design)}`);
  // One changed by hand keeps them all.
  const own = ways[1].design;
  Perches.repaint(own, '#0000AA', '#123456');
  check(Perches.ways(read1(JSON.parse(Perches.file(own, 'Two', 'me')))).length === 4, 'changed by hand, every palette is still there');
  const bad = (colorways, why) => { try { Perches.open(JSON.stringify({...raw, colorways})); check(false, `refused: ${why}`); } catch (e) { check(why.test(e.message), `${why}: ${e.message}`); } };
  const [one] = raw.colorways;
  bad([], /colorways: 1 to 6/);
  bad(Array(7).fill(one), /colorways: 1 to 6/);
  bad([{...one, name: ''}], /colorways\[0\]\.name/);
  bad([{...one, name: 'A name far too long for a button'}], /colorways\[0\]\.name/);
  bad([{...one, colors: {'#123456': A}}], /colorways\[0\]\.colors: #123456 is not a colour of the drawing/);
  bad([{...one, colors: {[A]: 'blue'}}], /colorways\[0\]\.colors/);
  bad([{...one, colors: {}}], /colorways\[0\]: the same as/);
  bad([one, {...one, name: 'Again'}], /colorways\[1\]: the same as/);
}

// Both pages have what the tab's script and the page's own ask for, and load the same files.
const en = read('website/public/skins/index.html'), zh = read('website/public/zh/skins/index.html');
const ids = html => [...html.matchAll(/\bid="([^"]+)"/g)].map(m => m[1]);
check(same(ids(en), ids(zh)), 'both pages have the same parts');
for (const file of ['perches', 'skins']) {
  for (const [, id] of read(`website/public/skins/${file}.js`).matchAll(/\$\('([^']+)'\)/g)) check(ids(en).includes(id), `${file}.js: the page has #${id}`);
}
const versions = html => [...html.matchAll(/(?:src|href)="(\/[^"?]+\.(?:js|css)\?v=\d+)"/g)].map(m => m[1]);
check(same(versions(en), versions(zh)), `both load the same files: ${versions(en)}`);
for (const item of [...BOARDS, ...CUPS, ...CORDS]) check(item.name.en && item.name['zh-CN'], `${item.id}: named in both languages`);

// Sharing one: its tab in the dialog, for the one being remixed and for a file, and the count of the built-in ones.
check(same(BUILT_IN_PERCHES, SETS.map(s => s.id)), `the built-in perches counted are the page's: ${BUILT_IN_PERCHES}`);
for (const [what, html] of [['en', en], ['zh', zh]]) {
  for (const part of ['data-dt="perch"', 'data-dp="perch"', 'data-dp="file-perch"', 'data-copy="perch"', 'data-copy="perchPrompt"', 'data-copy="filePerchPrompt"', 'data-pick="perch"', 'data-pickcopy="perch"', 'template=submit-perch.yml']) {
    check(html.includes(part), `${what}: the share dialog has ${part}`);
  }
}
const copied = [...read('website/public/skins/skins.js').matchAll(/copiedWhat: \{([\s\S]*?)\},\n/g)].map(m => m[1]);
for (const [, key] of zh.matchAll(/data-copy="([^"]+)"/g)) check(copied.length === 2 && copied.every(t => t.includes(` ${key}: '`) || t.startsWith(`${key}: '`)), `${key}: says it is copied, in both languages`);

// The apps and the home page lead to the tab.
check(read('website/public/skins/skins.js').includes("location.hash === '#perches'"), 'the page opens on the perches when asked to');
check(read('macos/Sources/Localization.swift').includes('page("skins", "#perches")'), 'the Mac app asks for them');
for (const z of ['', 'zh/']) check(read(`website/public/${z}index.html`).includes(`href="/${z}skins/#perches"`), `${z}index.html leads to the perches`);

// The home page's picture starts exactly on the window, also where a scrollbar takes its own strip of the page (Windows).
const from = {}, box = (left, top, right, bottom) => ({getBoundingClientRect: () => ({left, top, right, bottom})});
vm.runInNewContext(`${/function filmFrom\(\) \{[\s\S]*?\n\}/.exec(read('website/public/site.js'))[0]};filmFrom();`, {innerWidth: 1280, innerHeight: 800, moved: {x: 5, y: 7},
  win: box(705, 207, 1185, 537), film: {...box(0, 0, 1265, 800), style: {setProperty: (name, value) => { from[name] = value; }}}});
check(from['--from'] === 'inset(200px 85px 270px 700px round 22px)', `the picture starts on the window: ${from['--from']}`);

console.log(failures ? `${failures} failed` : 'website perches: all good');
process.exit(failures ? 1 : 0);
