// The Skins page's wardrobe (website/public/skins/items.js): checking an accessory item, reading a skin's outfit and
// dressing a cat. The Cattery data repo checks submitted items with the same code. Run: node tests/website-wardrobe.mjs
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import {fileURLToPath} from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const context = {TextEncoder, TextDecoder};
vm.createContext(context);
vm.runInContext(`${fs.readFileSync(path.join(root, 'website/public/cat.js'), 'utf8')};globalThis.MeltyCat = MeltyCat;`, context);
vm.runInContext(`${fs.readFileSync(path.join(root, 'website/public/skins/items.js'), 'utf8')};globalThis.Wardrobe = Wardrobe;`, context);
const {MeltyCat, Wardrobe} = context;

let failures = 0;
const check = (ok, message) => { if (!ok) { failures++; console.log(`FAIL: ${message}`); } };
const rejects = (item, pattern, message) => {
  try { Wardrobe.checkItem(item); check(false, `${message}: accepted`); } catch (e) { check(pattern.test(e.message), `${message}: ${e.message}`); }
};
const plain = v => JSON.parse(JSON.stringify(v));
const cat = accessories => JSON.stringify({formatVersion: 1, name: 'T', body: 'shorthair', palette: {coat: '#C0C0C0', iris: '#00AA00'}, accessories});

check(Wardrobe.MAX_WORN === 8, 'eight things worn at most');
check(Wardrobe.MAX_SHAPES === 40, 'forty shapes an item at most');

// Every built-in item is a valid item, and each dresses a cat the site can draw.
for (const item of Wardrobe.ITEMS) {
  const {id, name, ...body} = item;
  try { Wardrobe.checkItem(plain(body)); } catch (e) { check(false, `${id}: ${e.message}`); }
  try { MeltyCat.parseSkin(cat(Wardrobe.dress([{item: id}]))); } catch (e) { check(false, `${id} on a cat: ${e.message}`); }
}

// Everything on the head or face can be turned on the cat.
for (const item of Wardrobe.ITEMS.filter(i => i.slot === 'head' || i.slot === 'face')) check(item.tilt === true, `${item.id} can be turned`);

const good = {slot: 'face', roles: {main: '#FF0000'}, anchor: [0, 0], shapes: [{c: 'main', d: 'M 0 0 L 4 0 L 4 4 Z'}]};
const item = Wardrobe.checkItem(plain(good));
check(item.slot === 'face' && item.shapes.length === 1, 'a small item is read');
check(Wardrobe.checkItem({...plain(good), shapes: [{c: ['main', -.2], d: 'M0,0 L4,0 C 5,1 6,2 7,3 Q8,8 9,9 Z'}]}).shapes[0].d ===
  'M 0 0 L 4 0 C 5 1 6 2 7 3 Q 8 8 9 9 Z', 'commas and tight letters are spaced out');
check(Wardrobe.checkItem({...plain(good), name: 'Star'}).name === 'Star', 'a name may come along');

rejects({...plain(good), slot: 'ear'}, /slot/, 'an unknown slot');
rejects({...plain(good), roles: {}}, /roles/, 'no colours');
rejects({...plain(good), roles: {a: '#000000', b: '#000000', c: '#000000', d: '#000000'}}, /roles/, 'four colours');
rejects({...plain(good), roles: {main: 'red'}}, /roles/, 'a colour that is not hex');
rejects({...plain(good), shapes: []}, /shapes/, 'no shapes');
rejects({...plain(good), shapes: Array(41).fill(good.shapes[0])}, /shapes/, 'forty-one shapes');
rejects({...plain(good), shapes: [{c: 'trim', d: 'M 0 0 L 1 1 Z'}]}, /colour/, 'a shape whose colour is not one of the roles');
rejects({...plain(good), shapes: [{c: 'constructor', d: 'M 0 0 L 1 1 Z'}]}, /colour/, 'a colour named after an object key');
rejects({...plain(good), shapes: [{c: ['main', 2], d: 'M 0 0 L 1 1 Z'}]}, /colour/, 'a tone past white');
rejects({...plain(good), shapes: [{c: 'main', d: 'm 0 0 l 1 1 z'}]}, /path/, 'relative path commands');
rejects({...plain(good), shapes: [{c: 'main', d: 'M 0 0 H 4 Z'}]}, /path/, 'H in a path');
rejects({...plain(good), shapes: [{c: 'main', d: 'M 0 0 L 1 Z'}]}, /path/, 'a point missing its y');
rejects({...plain(good), shapes: [{c: 'main', d: 'M 0 0 L 900 0 Z'}]}, /path/, 'a point far off the cat');
rejects({...plain(good), shapes: [{c: 'main', d: 'M 0 0 L 1 1 Z', layer: 'top'}]}, /layer/, 'an unknown layer');
rejects({...plain(good), shapes: [{c: 'main', d: 'M 0 0 L 1 1 Z', glow: 1}]}, /glow/, 'an unknown shape key');
rejects({...plain(good), sparkle: true}, /sparkle/, 'an unknown item key');
rejects({...plain(good), slot: 'tail', at: 30}, /at/, 'a tail item tied past the tip');
rejects({...plain(good), anchor: [0]}, /anchor/, 'an anchor without y');
rejects('{}', /object/, 'text instead of an item');

// Face shapes marked lift stand off the face together, as one gently curved piece: one dome over all of them, highest
// in the middle and lower toward its edges, so touching parts never come apart. Shapes without it lie on the face.
const lifted = {...plain(good), shapes: [{c: 'main', d: 'M -20 -4 L 20 -4 L 20 4 L -20 4 Z', lift: true},
  {c: 'main', d: 'M 20 -2 L 32 -6 L 32 -4 Z', lift: true}, {c: 'main', d: 'M -6 6 L 6 6 L 0 10 Z'}]};
check(Wardrobe.checkItem(plain(lifted)).shapes[0].lift === true, 'a face shape keeps its lift');
const liftedOn = Wardrobe.dress([{item: 'x'}], () => Wardrobe.checkItem(plain(lifted)));
const [front, arm, flat] = liftedOn;
check(front.dome && JSON.stringify(front.dome) === JSON.stringify(arm.dome), 'lifted shapes share one dome');
check(front.dome && front.dome.base > 8 && front.dome.base < 16 && front.dome.height > 0, `the dome rests near the eyes and rises: ${JSON.stringify(front.dome)}`);
check(front.dome && front.dome.center[0] - front.dome.radius[0] <= -20 && front.dome.center[0] + front.dome.radius[0] >= 32,
  `the dome spans everything lifted: ${JSON.stringify(front.dome)}`);
check(!flat.dome, 'a shape without lift lies on the face');
check(liftedOn.every(a => !('lift' in a)), 'lift stays on the item, not on the cat');
try { MeltyCat.parseSkin(cat(liftedOn)); } catch (e) { check(false, `a lifted face item on a cat: ${e.message}`); }
rejects({...plain(lifted), shapes: [{c: 'main', d: 'M 0 0 L 1 1 Z', lift: 'yes'}]}, /lift/, 'a lift that is not true, false or "arm"');
rejects({...plain(lifted), slot: 'neck'}, /lift/, 'a lift off the face');
rejects({...plain(lifted), shapes: [{c: 'main', d: 'M 0 0 L 1 1 Z', depth: 19}]}, /depth/, 'depth is not an item key');
// An arm joins the lifted piece at one end and comes back down to the face at the other: its own dome has no base, so
// each point stands out from the face by the dome's rise there, which matches the piece where it joins and is nothing
// at its tip. It works whichever way it runs.
const surface = (x, y) => 16 * Math.sqrt(Math.max(1 - (x / 32) ** 2 - (y / 30) ** 2, 0));
const rise = (d, x, y) => d.height * Math.sqrt(Math.max(1 - ((x - d.center[0]) / d.radius[0]) ** 2 - ((y - d.center[1]) / d.radius[1]) ** 2, 0));
for (const [label, armPath, inner, tip] of [['sideways', 'M 20 -2 L 32 -6 L 32 -4 L 20 0 Z', [20, -1], [32, -5]],
  ['hanging down', 'M 4 4 L 6 4 L 7 24 L 5 24 Z', [5, 4], [6, 24]]]) {
  const withArm = Wardrobe.checkItem({...plain(good), shapes: [{c: 'main', d: 'M -20 -4 L 20 -4 L 20 4 L -20 4 Z', lift: true}, {c: 'main', d: armPath, lift: 'arm'}]});
  check(withArm.shapes[1].lift === 'arm', `${label}: an arm is read`);
  const [piece, armOn] = Wardrobe.dress([{item: 'x'}], () => withArm);
  check(armOn.dome && armOn.dome.base === undefined, `${label}: an arm rises from the face itself`);
  if (armOn.dome && piece.dome) {
    const joined = piece.dome.base + rise(piece.dome, ...inner), atJoin = surface(...inner) + rise(armOn.dome, ...inner);
    check(Math.abs(joined - atJoin) < .3, `${label}: the arm meets the piece (${atJoin.toFixed(2)} vs ${joined.toFixed(2)})`);
    check(rise(armOn.dome, ...tip) < .3, `${label}: the arm's tip is on the face (rises ${rise(armOn.dome, ...tip).toFixed(2)})`);
  }
  try { MeltyCat.parseSkin(cat([piece, armOn])); } catch (e) { check(false, `${label}: an item with an arm on a cat: ${e.message}`); }
  check(Wardrobe.bake(withArm, {}).shapes[1].lift === 'arm', `${label}: baking keeps the arm`);
}
const lonely = Wardrobe.checkItem({...plain(good), shapes: [{c: 'main', d: 'M 20 -2 L 32 -6 L 32 -4 Z', lift: 'arm'}]});
check(Wardrobe.dress([{item: 'x'}], () => lonely).every(a => !a.dome), 'an arm with nothing lifted to join lies on the face');
const glasses = Wardrobe.ITEMS.find(i => i.id === 'glasses');
check(glasses.shapes.filter(s => s.lift === 'arm').length === 2 && glasses.shapes.every(s => s.lift === true || s.lift === 'arm'),
  'the round glasses stand off the face, their arms come back to it');
check(Wardrobe.dress([{item: 'star-clip'}]).every(a => !a.dome), 'face items without lift lie on the face as before');

// Outfits: the older form keyed by slot reads as a list in slot order; the list keeps its order.
const old = Wardrobe.cleanOutfit({head: {item: 'santa', size: 9}, 'face-1': {item: 'glasses'}, neck: {item: 'bow-tie', tucked: true}});
check(JSON.stringify(old.map(w => w.item)) === '["santa","glasses","bow-tie"]', `older outfit reads as a list: ${JSON.stringify(old)}`);
check(old[0].size === 1.6, 'size is clamped');
check(old[2].tucked === true, 'a tucked neck item stays tucked');
const list = Wardrobe.cleanOutfit([{item: 'bow-tie'}, {item: 'santa'}, {item: 'santa'}, {item: 'nope'}, null]);
check(JSON.stringify(list.map(w => w.item)) === '["bow-tie","santa"]', `unknown and repeated items drop out: ${JSON.stringify(list)}`);
const many = Wardrobe.cleanOutfit(Wardrobe.ITEMS.map(i => ({item: i.id})));
check(many.length === 8, `eight at most: ${many.length}`);
check(Wardrobe.cleanOutfit('x').length === 0 && Wardrobe.cleanOutfit(undefined).length === 0, 'no outfit is an empty list');
const mine = {id: 'my-star', ...item};
check(Wardrobe.cleanOutfit([{item: 'my-star'}], id => id === 'my-star' ? mine : null).length === 1, 'items from elsewhere are found by the lookup');

// Dressing: each shape says which worn thing it came from; back things go under, hats on top, whatever the list order.
const shapes = Wardrobe.dress([{item: 'santa'}, {item: 'wings'}, {item: 'glasses'}]);
const from = shapes.map(s => s.outfit);
check(from.every(n => [0, 1, 2].includes(n)), 'each shape names its place in the outfit');
check(from.indexOf(1) < from.indexOf(2) && from.indexOf(2) < from.indexOf(0), 'drawn back, face, head');
check(shapes.filter(s => s.outfit === 0).every(s => s.dome && s.dome.base > 0), 'a hat gets a dome');
check(Wardrobe.dress([{item: 'santa', flat: true}]).every(s => s.dome.height === 0), 'a flat hat has no height');
check(shapes.filter(s => s.outfit === 1).every(s => !s.dome), 'only hats and lifted face things get a dome');
check(shapes.filter(s => s.outfit === 2).every(s => s.dome), 'the round glasses are lifted');
try { MeltyCat.parseSkin(cat(Wardrobe.dress(many))); } catch (e) { check(false, `eight things on a cat: ${e.message}`); }

// An item can say which gallery or built-in item it was changed from.
check(Wardrobe.checkItem({...plain(good), from: 'santa'}).from === 'santa', 'from names an item');
rejects({...plain(good), from: 'Santa Hat'}, /from/, 'from that is not an id');

// Baking: what's worn, as an item of its own. Worn plain, it looks just as it did.
const paths = list => list.map(a => [a.path, a.asleep, a.braced, a.layer, a.color, a.at, a.depth, JSON.stringify(a.dome)].join('|'));
for (const [id, wear] of [['santa', {size: 1.3, dx: 4, dy: -2, tilt: 12, colors: {main: '#2E7D5B'}}],
  ['scarf', {size: .8, dx: -3, dy: 1.5, tucked: true}], ['capelet', {size: 1.1, dx: 2, dy: 3, colors: {trim: '#FFFFFF'}}],
  ['tail-bell', {at: 20, size: 1.2}], ['glasses', {}]]) {
  const item = Wardrobe.ITEMS.find(i => i.id === id);
  const baked = Wardrobe.bake(item, wear);
  check(JSON.stringify(Object.keys(baked)) === JSON.stringify(['name', 'slot', 'roles', ...['colorways', 'anchor', 'tilt', 'at'].filter(k => k in item), 'shapes']), `${id}: baked keys ${Object.keys(baked)}`);
  try { Wardrobe.checkItem(plain(baked)); } catch (e) { check(false, `${id}: baked item is valid: ${e.message}`); }
  const before = paths(Wardrobe.dress([{item: id, ...wear}])), after = paths(Wardrobe.dress([{item: 'x'}], () => Wardrobe.checkItem(plain(baked))));
  check(JSON.stringify(before) === JSON.stringify(after), `${id}: baked looks the same worn plain\n${before[0]}\n${after[0]}`);
}
check(Wardrobe.bake(Wardrobe.ITEMS[0], {}, 'beret').from === 'beret', 'baking can note where it came from');
check(!('from' in Wardrobe.bake(Wardrobe.ITEMS[0], {})), 'no from unless given');

// Outlines and fades are written in the item's roles, so recolouring a role recolours them too.
const fancy = Wardrobe.checkItem({slot: 'face', roles: {main: '#4080FF'}, anchor: [0, 0], tilt: true, shapes: [
  {c: 'main', to: ['main', -.5], line: ['main', -.6], lw: 1.2, d: 'M 0 0 L 4 0 L 4 4 Z'}, {c: ['main', .3], d: 'M 1 1 L 2 1 L 2 2 Z'}]});
check(fancy.shapes[0].line?.[0] === 'main' && fancy.shapes[0].lw === 1.2 && fancy.shapes[0].to?.[1] === -.5, 'a shape can have an outline and a fade');
rejects({...plain(good), shapes: [{c: 'main', line: 'gold', d: 'M 0 0 L 4 0 L 4 4 Z'}]}, /line/, 'an outline in a role the item lacks');
rejects({...plain(good), shapes: [{c: 'main', to: ['main', 2], d: 'M 0 0 L 4 0 L 4 4 Z'}]}, /to/, 'a fade toned past 1');
rejects({...plain(good), shapes: [{c: 'main', line: 'main', lw: 5, d: 'M 0 0 L 4 0 L 4 4 Z'}]}, /lw/, 'an outline wider than 3');
rejects({...plain(good), shapes: [{c: 'main', lw: 1, d: 'M 0 0 L 4 0 L 4 4 Z'}]}, /lw/, 'a width with no outline');
const lined = Wardrobe.dress([{item: 'f', size: 1.5}], () => fancy)[0];
check(lined.stroke === Wardrobe.tone('#4080FF', -.6) && lined.fadeTo === Wardrobe.tone('#4080FF', -.5), `dressed with its outline and fade: ${JSON.stringify(lined)}`);
check(lined.strokeWidth === 1.8, `an outline grows with the size it's worn at: ${lined.strokeWidth}`);
check(Wardrobe.dress([{item: 'f'}], () => fancy)[1].stroke === undefined, 'a shape without an outline has none');
const pink = Wardrobe.dress([{item: 'f', colors: {main: '#FF4080'}}], () => fancy)[0];
check(pink.fadeTo === Wardrobe.tone('#FF4080', -.5) && pink.stroke === Wardrobe.tone('#FF4080', -.6), 'recolouring the role recolours the fade and the outline');
check(Wardrobe.dress([{item: 'f', lines: false}], () => fancy).every(a => a.stroke === undefined), 'outlines can be turned off where it is worn');
check(Wardrobe.cleanOutfit([{item: 'f', lines: false}], () => ({...fancy, id: 'f'}))[0].lines === false, 'turned-off outlines stay off');
check(!('lines' in Wardrobe.cleanOutfit([{item: 'santa', lines: false}])[0]), 'only an item with outlines can turn them off');
try { MeltyCat.parseSkin(cat(Wardrobe.dress([{item: 'f'}], () => fancy))); } catch (e) { check(false, `an outlined item on a cat: ${e.message}`); }
const bakedFancy = Wardrobe.bake(fancy, {size: 2, lines: false});
check(bakedFancy.shapes[0].to?.[1] === -.5 && !('line' in bakedFancy.shapes[0]), 'baking keeps the fade and leaves out turned-off outlines');
check(Wardrobe.bake(fancy, {size: 2}).shapes[0].lw === 2.4, 'baking draws the size into the outline');

// Eyes: a pair the cat wears instead of its own, drawn as the skin's eye layers.
const eyeItem = {slot: 'eyes', roles: {iris: '#3080F0', deep: '#102060'}, shapes: [
  {c: 'iris', to: ['iris', .4], d: 'M -8 0 C -8 -6 8 -6 8 0 C 8 6 -8 6 -8 0 Z'},
  {c: 'deep', pupil: true, d: 'M -2 0 L 0 -3 L 2 0 L 0 3 Z', braced: 'M -4 0 L 0 -5 L 4 0 L 0 5 Z'},
  {c: 'deep', closed: true, d: 'M -9 0 L 9 0 L 9 1.5 L -9 1.5 Z'}]};
const pair = Wardrobe.checkItem(plain(eyeItem));
check(pair.slot === 'eyes' && pair.shapes[1].pupil === true && pair.shapes[2].closed === true, 'an eyes item is read');
rejects({...plain(eyeItem), anchor: [0, 0]}, /anchor/, 'eyes sit where the eyes are');
rejects({...plain(eyeItem), tilt: true}, /tilt/, 'eyes do not turn');
rejects({...plain(good), shapes: [{c: 'main', pupil: true, d: 'M 0 0 L 4 0 L 4 4 Z'}]}, /pupil/, 'only eyes have a pupil');
rejects({...plain(eyeItem), shapes: [{c: 'iris', lift: true, d: 'M 0 0 L 4 0 L 4 4 Z'}]}, /lift/, 'eyes are not lifted');
rejects({...plain(eyeItem), shapes: [{c: 'iris', dome: {center: [0, 0], radius: [9, 9], height: 2}, d: 'M 0 0 L 4 0 L 4 4 Z'}]}, /dome/, 'eyes have no dome');
rejects({...plain(eyeItem), shapes: [{c: 'iris', layer: 'back', d: 'M 0 0 L 4 0 L 4 4 Z'}]}, /layer/, 'eyes have no back layer');
const eyesOf = list => Wardrobe.eyes(list, id => id === 'e' ? pair : id === 'e2' ? {...pair, roles: {iris: '#F03080', deep: '#000000'}} : Wardrobe.ITEMS.find(i => i.id === id));
check(Wardrobe.dress([{item: 'e'}, {item: 'santa'}], id => id === 'e' ? pair : Wardrobe.ITEMS.find(i => i.id === id)).every(a => a.outfit === 1), 'eyes are not accessories');
const layers = eyesOf([{item: 'santa'}, {item: 'e', colors: {iris: '#20C060'}}]);
check(layers.length === 3 && layers.every(l => l.outfit === 1), `the eyes become eye layers, each naming its place: ${JSON.stringify(layers)}`);
check(layers[0].color === '#20C060' && layers[0].fadeTo === Wardrobe.tone('#20C060', .4), 'eye colours follow the roles');
check(layers[1].followPupil === true && layers[1].braced && !layers[0].followPupil && layers[2].closed === true, 'pupil, hunting and shut-eye shapes');
check(eyesOf([{item: 'e'}, {item: 'e2'}])[0].color === '#F03080', 'the last pair worn is the one that shows');
check(eyesOf([{item: 'santa'}]).length === 0, 'no eyes worn, none drawn');
try { MeltyCat.parseSkin(JSON.stringify({formatVersion: 1, name: 'T', body: 'shorthair', palette: {coat: '#C0C0C0', iris: '#00AA00'}, eyeLayers: layers})); }
catch (e) { check(false, `eyes on a cat: ${e.message}`); }
const bakedEyes = Wardrobe.bake(pair, {size: 2, dx: 5, colors: {iris: '#20C060'}});
check(bakedEyes.shapes[0].d === pair.shapes[0].d && bakedEyes.shapes[1].pupil === true && bakedEyes.roles.iris === '#20C060' && !('anchor' in bakedEyes),
  'baked eyes keep their place and shape, with the new colours');
check(Wardrobe.SLOTS.some(s => s.id === 'eyes'), 'eyes have a slot of their own');

// A face shape can have a dome of its own, as a skin's accessory can: one stiff piece `base` in front of the head's
// middle, its points standing a further `height` out over the dome's ellipse as the head turns. A carrot nose of
// stacked discs, each further off toward its tip, then turns as a solid thing.
const poke = {slot: 'face', anchor: [0, 8.5], roles: {main: '#F59D40'}, shapes: [
  {c: 'main', d: 'M -3 8.5 L 3 8.5 L 0 11 Z', dome: {center: [0, 8.5], radius: [16, 16], height: 0, base: 15}},
  {c: 'main', d: 'M -1 11 L 1 11 L 0 12 Z', dome: {center: [0, 11.14], radius: [16, 16], height: 11.2, base: 29.95}},
  {c: 'main', d: 'M -6 12 L -4 12 L -5 13 Z', dome: {center: [-5, 12.5], radius: [3, 2], height: 2}}]};
const pokeItem = Wardrobe.checkItem(plain(poke));
check(JSON.stringify(pokeItem.shapes.map(s => s.dome)) === JSON.stringify(poke.shapes.map(s => s.dome)), 'a face shape keeps its dome');
const wearPoke = wear => Wardrobe.dress([{item: 'p', ...wear}], id => id === 'p' ? pokeItem : null);
const poked = wearPoke({});
check(JSON.stringify(poked.map(a => a.dome)) === JSON.stringify(poke.shapes.map(s => s.dome)), `worn plain, the domes are as drawn: ${JSON.stringify(poked.map(a => a.dome))}`);
check(poked.every(a => !('depth' in a)), 'a domed shape has no depth of its own');
try { MeltyCat.parseSkin(cat(poked)); } catch (e) { check(false, `a domed face item on a cat: ${e.message}`); }
// Moved, a dome goes with its shape and its base stays as far in front of the face; worn bigger, it is bigger and
// further off. Never past the deepest a dome can be.
const nudged = wearPoke({dx: 6, dy: -4})[0].dome;
check(nudged.center[0] === 6 && nudged.center[1] === 4.5 && Math.abs(nudged.base - 15 - (surface(6, 4.5) - surface(0, 8.5))) < .02,
  `a moved dome keeps its distance off the face: ${JSON.stringify(nudged)}`);
const big = wearPoke({size: 1.2});
check(big[1].dome.height === 13.44 && big[1].dome.radius[0] === 19.2 && big[0].dome.base < 15 && big[1].dome.base === 30,
  `worn bigger, a dome is bigger and further off, to 30 at most: ${JSON.stringify(big.map(a => a.dome))}`);
check(!('base' in poked[2].dome), 'a dome without a base rises from the face');
check(JSON.stringify(Wardrobe.bake(pokeItem, {dx: 6, dy: -4}).shapes[0].dome) === JSON.stringify(nudged), 'baking keeps the dome where it was worn');
const pokeAt = (dome, slot = 'face') => ({...plain(poke), slot, shapes: [{c: 'main', d: 'M 0 0 L 1 0 L 1 1 Z', dome}]});
rejects(pokeAt(poke.shapes[0].dome, 'neck'), /dome/, 'a dome off the face');
rejects(pokeAt({center: [0, 0], radius: [.5, 16], height: 2}), /dome/, 'a dome narrower than 1');
rejects(pokeAt({center: [0, 0], radius: [16, 16]}), /dome/, 'a dome without a height');
rejects(pokeAt({center: [0, 0], radius: [16, 16], height: 31}), /dome/, 'a dome higher than 30');
rejects(pokeAt({center: [0, 0], radius: [16, 16], height: 2, base: -1}), /dome/, 'a base behind the head');
rejects(pokeAt({center: [0, 0], radius: [16, 16], height: 2, tip: 1}), /dome/, 'a dome with keys of its own');
rejects({...pokeAt(poke.shapes[0].dome), shapes: [{c: 'main', d: 'M 0 0 L 1 0 L 1 1 Z', lift: true, dome: poke.shapes[0].dome}]}, /dome/, 'lifted and domed at once');
rejects({...plain(poke), shapes: [{c: 'main', d: 'M 0 0 L 1 0 L 1 1 Z', lift: 12}]}, /lift/, 'a lift is not a number');

// Eyes worn over the cat's own: lashes or a sparkle that keep its eye colour. One full pair and one over pair can be worn.
const lashes = Wardrobe.checkItem({slot: 'eyes', over: true, roles: {lash: '#202040'}, shapes: [{c: 'lash', d: 'M 6 -9 L 11 -9 L 11 -7 Z'},
  {c: 'lash', closed: true, d: 'M 7 1 L 10 3 L 8 3.4 Z'}]});
check(lashes.over === true, 'an eyes item can sit over the eyes');
rejects({...plain(good), over: true}, /over/, 'only eyes sit over the eyes');
rejects({...plain(eyeItem), over: 'yes'}, /over/, 'over is true or false');
const both = id => id === 'e' ? pair : id === 'l' ? lashes : id === 'l2' ? {...lashes, roles: {lash: '#FF0000'}} : null;
const worn = Wardrobe.eyes([{item: 'l'}, {item: 'e'}], both);
check(worn.length === 5 && worn.slice(0, 3).every(l => !l.over && l.outfit === 1) && worn.slice(3).every(l => l.over && l.outfit === 0),
  `a full pair is drawn first, the over pair on it: ${JSON.stringify(worn.map(l => [l.outfit, !!l.over]))}`);
check(Wardrobe.eyes([{item: 'l'}, {item: 'l2'}], both).length === 4 && Wardrobe.eyes([{item: 'l'}, {item: 'l2'}], both)[2].color === '#FF0000',
  'things worn over the eyes stack, in the order worn');
check(Wardrobe.eyes([{item: 'l'}], both).every(l => l.over), 'over pairs alone keep the cat its own eyes');
check(Wardrobe.bake(lashes, {}).over === true, 'baking keeps over');

// An outline colour picked where the item is worn overrides every outline of it, and bakes into a role named line.
const recoloured = Wardrobe.dress([{item: 'f', lineColor: '#00AA55'}], () => fancy);
check(recoloured[0].stroke === '#00AA55' && recoloured[1].stroke === undefined, 'the picked outline colour is used for every outline');
check(Wardrobe.cleanOutfit([{item: 'f', lineColor: '#00AA55'}], () => ({...fancy, id: 'f'}))[0].lineColor === '#00AA55', 'the outline colour is kept');
check(!('lineColor' in Wardrobe.cleanOutfit([{item: 'santa', lineColor: '#00AA55'}])[0]), 'only an item with outlines keeps an outline colour');
check(!('lineColor' in Wardrobe.cleanOutfit([{item: 'f', lineColor: 'green'}], () => ({...fancy, id: 'f'}))[0]), 'an outline colour is #RRGGBB');
const bakedLine = Wardrobe.bake(fancy, {lineColor: '#00AA55'});
check(bakedLine.roles.line === '#00AA55' && bakedLine.shapes[0].line === 'line', 'baking puts the picked outline colour in a line role');
try { Wardrobe.checkItem(plain(bakedLine)); } catch (e) { check(false, `a baked item with a line role is valid: ${e.message}`); }
check(Wardrobe.dress([{item: 'x'}], () => Wardrobe.checkItem(plain(bakedLine)))[0].stroke === '#00AA55', 'baked, it looks the same worn plain');
const fourRoles = {slot: 'face', roles: {a: '#111111', b: '#222222', c: '#333333', line: '#444444'}, shapes: [{c: 'a', line: 'line', d: 'M 0 0 L 4 0 L 4 4 Z'}]};
check(Wardrobe.checkItem(plain(fourRoles)).roles.line === '#444444', 'a line role is a fourth role');
rejects({...plain(fourRoles), roles: {a: '#111111', b: '#222222', c: '#333333', d: '#444444'}}, /roles/, 'four roles without a line role');
for (const item of Wardrobe.ITEMS.filter(i => i.slot === 'eyes')) {
  check(Wardrobe.eyes([{item: item.id}]).length <= 32, `${item.id}: fits the 32 eye layers`);
  if (!item.over) check(item.shapes.some(s => s.closed), `${item.id}: a full pair has a shut eye`);
}

// Colourways: other palettes the maker chose. Baking an item worn in one puts it first and keeps the maker's own as Original.
const RED = {main: '#C8303A', trim: '#E3B04B'}, BLUE = {main: '#27458F', trim: '#E3B04B'}, PINK = {main: '#E982AC', trim: '#A65392'};
const dyed = {slot: 'face', roles: RED, colorways: [{name: {en: 'Blue', 'zh-CN': '蓝'}, colors: BLUE}, {name: 'Pink', colors: PINK}],
  shapes: [{c: 'main', line: ['main', -.5], d: 'M 0 0 L 9 0 L 4 -9 Z'}, {c: 'trim', d: 'M 2 -1 L 7 -1 L 4 -6 Z'}]};
const dyeable = Wardrobe.checkItem(plain(dyed)), waysOf = i => i.colorways.map(w => [w.name.en ?? w.name, w.colors.main]);
check(JSON.stringify(waysOf(dyeable)) === '[["Blue","#27458F"],["Pink","#E982AC"]]', 'colourways are kept in order');
for (const [label, colorways] of [['none', []], ['seven', Array(7).fill(dyed.colorways[0])], ['a missing colour', [{name: 'Half', colors: {main: '#27458F'}}]],
  ['an unknown colour', [{name: 'Extra', colors: {...BLUE, edge: '#000000'}}]], ['no name', [{colors: BLUE}]], ['a long name', [{name: 'x'.repeat(21), colors: BLUE}]],
  ['the roles again', [{name: 'Same', colors: RED}]], ['two alike', [{name: 'A', colors: BLUE}, {name: 'B', colors: BLUE}]]]) {
  rejects({...plain(dyed), colorways}, /colorways/, `colourways with ${label}`);
}
check(JSON.stringify(waysOf(Wardrobe.bake(dyeable, {}))) === JSON.stringify(waysOf(dyeable)), 'baking keeps the colourways');
const blue = Wardrobe.bake(dyeable, {colors: BLUE});
check(blue.roles.main === BLUE.main && JSON.stringify(waysOf(blue)) === '[["Original","#C8303A"],["Pink","#E982AC"]]', 'baked in a colourway, it leads and the original stays');
const outlined = Wardrobe.bake(dyeable, {lineColor: '#00AA55'});
check(outlined.colorways.every(w => w.colors.line === '#00AA55'), 'a picked outline colour joins every colourway');
for (const baked of [blue, outlined]) try { Wardrobe.checkItem(plain(baked)); } catch (e) { check(false, `baked colourways are valid: ${e.message}`); }

// The built-in items worth a second palette carry one, seen on a cat; what is only itself in its own colours carries none.
const ONE_COLOUR = ['carrot-nose', 'coal-eyes', 'long-lashes', 'sparkle-eyes'];
for (const item of Wardrobe.ITEMS) {
  check(!!item.colorways === !ONE_COLOUR.includes(item.id), `${item.id} ${ONE_COLOUR.includes(item.id) ? 'keeps to its own colours' : 'comes in a second palette'}`);
  for (const way of item.colorways || []) {
    check(way.name.en && way.name['zh-CN'], `${item.id}: a colourway is named in both languages`);
    const worn = [{item: item.id, colors: way.colors}], raw = JSON.parse(cat(Wardrobe.dress(worn)));
    if (item.slot === 'eyes') raw.eyeLayers = Wardrobe.eyes(worn);
    try { MeltyCat.parseSkin(JSON.stringify(raw)); } catch (e) { check(false, `${item.id} in ${way.name.en}: ${e.message}`); }
  }
}

if (failures) { console.log(`${failures} failed`); process.exit(1); }
console.log('wardrobe ok');
