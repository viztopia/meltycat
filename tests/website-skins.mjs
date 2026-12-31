// The website draws skins with its own port of the renderer (website/public/cat.js). This checks that it reads the
// built-in skins and the accessory test skins the way the apps do. Run: node tests/website-skins.mjs
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import {fileURLToPath} from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const context = {TextEncoder, TextDecoder};
vm.createContext(context);
vm.runInContext(`${fs.readFileSync(path.join(root, 'website/public/cat.js'), 'utf8')};globalThis.MeltyCat = MeltyCat;`, context);
const {parseSkin} = context.MeltyCat;

let failures = 0;
const check = (ok, message) => { if (!ok) { failures++; console.log(`FAIL: ${message}`); } };
const rejects = (text, pattern, message) => {
  try { parseSkin(text); check(false, `${message}: accepted`); } catch (e) { check(pattern.test(e.message), `${message}: ${e.message}`); }
};

const files = [
  ...fs.readdirSync(path.join(root, 'skins')).filter(f => f.endsWith('.meltycat')).map(f => path.join(root, 'skins', f)),
  ...fs.readdirSync(path.join(root, 'tests/skins')).filter(f => f.endsWith('.meltycat')).map(f => path.join(root, 'tests/skins', f))];
for (const file of files) {
  const text = fs.readFileSync(file, 'utf8'), raw = JSON.parse(text), name = path.basename(file);
  let spec;
  try { spec = parseSkin(text); } catch (e) { check(false, `${name}: ${e.message}`); continue; }
  check(Array.isArray(spec.accessories) && spec.accessories.length === (raw.accessories || []).length, `${name}: every accessory is read`);
  (raw.accessories || []).forEach((item, i) => {
    const read = spec.accessories?.[i];
    if (!read) return;
    check(read.front === (item.layer !== 'back'), `${name} accessories[${i}]: layer`);
    if (item.part === 'tail') check(read.at === Math.min(Math.max(item.at ?? 20, 0), 24), `${name} accessories[${i}]: tied at its segment`);
    if (item.part === 'head') check(!!read.mark.onHead === (item.depth === undefined), `${name} accessories[${i}]: lies on the head unless it has a depth`);
    if (item.dome) check(read.mark.dome?.base === item.dome.base, `${name} accessories[${i}]: dome base`);
  });
  // Fades, outlines and eye layers, as in tests/skins for every platform.
  const same = (color, hex) => hex === undefined ? !color
    : !!color && [color.r, color.g, color.b, color.a].join() === [1, 3, 5, 7].map(i => parseInt((hex + 'FF').slice(i, i + 2), 16)).join();
  const styled = (what, shapes, read) => {
    check(read.length === shapes.length, `${name}: every one of its ${what} is read`);
    shapes.forEach((shape, i) => {
      const mark = read[i], at = `${name} ${what}[${i}]`;
      if (!mark) return;
      check(same(mark.fadeTo, shape.fadeTo) && same(mark.stroke, shape.stroke), `${at}: fadeTo and stroke`);
      check(mark.strokeWidth === Math.min(Math.max(shape.strokeWidth ?? 1, .1), 6), `${at}: strokeWidth, 0.1 to 6`);
    });
  };
  styled('marks', raw.marks || [], spec.marks || []);
  styled('accessories', raw.accessories || [], (spec.accessories || []).map(a => a.mark));
  styled('eyeLayers', raw.eyeLayers || [], spec.eyeLayers || []);
  (raw.eyeLayers || []).forEach((layer, i) => {
    const read = spec.eyeLayers?.[i];
    check(read && read.followPupil === !!layer.followPupil && read.closed === !!layer.closed && read.over === !!layer.over,
      `${name} eyeLayers[${i}]: followPupil, closed, over`);
  });
}

const skin = accessory => JSON.stringify({formatVersion: 1, name: 'T', body: 'shorthair', palette: {coat: '#202020', iris: '#00FF00'},
  accessories: [{part: 'head', space: 'head', color: '#FF0000', path: 'M 0 0 L 4 0 L 4 4 Z', ...accessory}]});
rejects(skin({part: 'ear', space: 'ear'}), /part/, 'an accessory on the ear');
rejects(skin({layer: 'middle'}), /layer/, 'an unknown layer');
rejects(skin({part: 'body', space: 'body', dome: {center: [0, 0], radius: [4, 4], height: 2}}), /dome/, 'a dome off the head');
rejects(skin({dome: {center: [0, 0], radius: [0, 4], height: 2}}), /dome/, 'a dome without a size');
check((() => { try { return parseSkin(skin({part: 'tail', space: 'tail'})).accessories[0].at === 20; } catch (e) { return false; } })(),
  'a tail accessory on a shorthair is tied at segment 20 by default');

const cat = extra => JSON.stringify({formatVersion: 1, name: 'T', body: 'shorthair', palette: {coat: '#202020', iris: '#00FF00'}, ...extra});
const read = extra => { try { return parseSkin(cat(extra)); } catch (e) { return {error: e.message}; } };
check(read({}).huntTail === 'sharp', 'the hunting tail is sharp by default');
for (const [value, expected] of [['sharp', 'sharp'], ['gentle', 'gentle'], ['wiggly', 'sharp'], [3, 'sharp']]) {
  check(read({huntTail: value}).huntTail === expected, `huntTail ${JSON.stringify(value)} reads as ${expected}`);
}
check(read({body: 'longhair', ears: 'folded'}).ears === 'plain', 'a longhair with folded ears is drawn with plain ones');
check(read({ears: 'folded'}).ears === 'folded', 'a shorthair keeps its folded ears');

// Sustained hunting, as the apps test it: a sharp tail (the default) twitches fast at the tip, a gentle one slowly.
const {Animation, tailSpine} = context.MeltyCat;
const fastestTip = (huntTail, longhair) => {
  const a = new Animation(() => .5);
  let t = 0, i = 0, tips = [];
  const step = x => { t += 1 / 60; const c = {x, y: 53}; a.observe(t, c, t, 1, false); return a.sample(t, c, 1, t === 1 / 60, huntTail); };
  for (; i < 30; i++) step(56 + (i % 2 ? 3 : 0));
  for (let j = 0; j < 600; j++, i++) {
    const pose = step(56 + (i % 2 ? 25 : -25));
    if (j >= 480) tips.push(tailSpine(pose, longhair, huntTail === 'gentle').at(-1));
  }
  return Math.max(...tips.slice(1).map((p, k) => Math.hypot(p.x - tips[k].x, p.y - tips[k].y)));
};
const sharp = fastestTip('sharp', false), gentle = fastestTip('gentle', false);
check(sharp > 2.4 && sharp > 1.5 * gentle, `a sharp tail tip twitches fast during sustained hunting (${sharp} vs ${gentle})`);
check(gentle > 0 && gentle < 2, `a gentle tail tip flicks slowly during sustained hunting (${gentle})`);
check(fastestTip('gentle', true) < fastestTip('sharp', true), 'a gentle longhair tail flicks slower too');

// The rest follows macos/Tests/main.swift. A page has no deep sleep, so half a minute asleep counts as one.
const {newPose} = context.MeltyCat;
class Driver {
  constructor(seed = 1) {
    this.now = 1000; this.input = 1000; this.cursor = {x: 200, y: 300};
    let state = seed;
    this.anim = new Animation(() => { state = (state * 1103515245 + 12345) % 2147483648; return state / 2147483648; });
  }
  run(seconds, move, over = false) {
    return Array.from({length: Math.round(seconds * 60)}, (_, i) => {
      this.now += 1 / 60;
      if (move) { this.cursor = move(i / 60); this.input = this.now; }
      this.anim.observe(this.now, this.cursor, this.input, 1, over);
      return this.anim.sample(this.now, this.cursor, 1, false);
    });
  }
  still(seconds) { return this.run(seconds); }
  jiggle(seconds) { return this.run(seconds, t => ({x: 200 + 30 * Math.sin(8 * t), y: 300})); }
  stroke(seconds) { return this.run(seconds, t => ({x: 65 - 15 * Math.cos(10 * t), y: 40}), true); }
}
const most = values => Math.max(...values), seeds = [1, 2, 3, 4, 5, 6, 7, 8];
{
  const d = new Driver(5), from = d.jiggle(1).at(-1).cursor.x;
  const turned = d.run(.1, () => ({x: -160, y: 53}));
  check(Math.abs((turned.at(-1).cursor.x + 160) / (from + 160) - Math.exp(-1.9)) < .01, 'the eyes and the head turn together, at the usual pace');
}
{
  const rested = seed => { const d = new Driver(seed); d.jiggle(1); d.still(40); return d; };
  const woken = (() => { const d = rested(19); return [...d.jiggle(.5), ...d.still(4)]; })();
  check(most(woken.map(p => p.yawn)) > .99, 'a cat that has slept half a minute yawns when it wakes');
  check(woken.slice(0, 60).every(p => p.yawn === 0), 'but not before it has its eyes open');
  const end = woken.at(-1);
  check(end.yawn === 0 && end.eyeOpen > .9 && end.headNudge.y === 0 && end.headNudge.angle === 0, 'and is itself again afterwards');
  check(seeds.every(seed => { const d = rested(seed); return [...d.jiggle(.5), ...d.still(4)].some(p => p.yawn > .99); }), 'every time');
  check(seeds.every(seed => { const d = new Driver(seed); d.jiggle(1); d.still(28); return [...d.jiggle(.5), ...d.still(4)].every(p => p.yawn === 0); }),
    'no yawn after a short nap');
  const blinks = Array.from({length: 40}, (_, i) => {
    const d = new Driver(i + 1);
    d.jiggle(1); d.still(12);
    let open = false, count = 0;
    for (const p of [...d.jiggle(.5), ...d.still(1.5)]) {
      if (p.eyeOpen > .9) open = true;
      if (open && p.eyeOpen < .5) { open = false; count += 1; }
    }
    return count;
  });
  check([...new Set(blinks)].sort().join() === '0,1', `waking, it blinks once or not at all, got ${blinks}`);
  const held = rested(19);
  held.anim.holdsStill = true;
  check([...held.jiggle(.5), ...held.still(4)].every(p => p.yawn === 0 && p.headNudge.y === 0), 'nor under reduced motion or while it is being dressed');
  const danced = new Driver(19);
  danced.jiggle(1);
  danced.anim.musicPlaying = true;
  danced.still(40);
  danced.anim.musicPlaying = false;
  check([...danced.jiggle(.5), ...danced.still(4)].every(p => p.yawn === 0), 'nor after a doze with music on');
  const stroked = rested(19), before = [...stroked.jiggle(.5), ...stroked.still(1.6)], all = [...before, ...stroked.stroke(1.5)];
  check(before.at(-1).yawn > .9 && all.at(-1).yawn === 0, 'a hand ends the yawn');
  check(most(all.slice(1).map((p, i) => all[i].yawn - p.yawn)) < .15, 'and the mouth closes rather than vanishing');
}
{
  const d = new Driver(3);
  d.jiggle(1);
  check(d.stroke(2.5).every(p => p.purr === 0 && p.nuzzle === 0), 'no purring before the cat settles into being petted');
  const petted = d.stroke(3);
  check(petted.slice(0, 180).some(p => p.petSymbolCount > 0 && !p.petIsNote), 'the first heart follows the squint');
  check(petted.some(p => p.purr > .5 && p.nuzzle > .5) && petted.every(p => p.hunt === 0 && p.brace === 0), 'a petted cat purrs with its body, without hunting');
  const released = d.still(2).at(-1);
  check(released.purr === 0 && released.nuzzle === 0, 'and relaxes afterwards');
}
{
  const spine = tailSpine({...newPose({x: 56, y: 53}), brace: 1}, false, false);
  const angle = i => Math.atan2(spine[i].x - spine[i - 1].x, spine[i].y - spine[i - 1].y);
  check(angle(1) < 1.4 && Math.abs(angle(5) - 1.77) < .01 && Math.abs(angle(24) - 1.77) < .01, 'a raised short tail bends in its first fifth and is straight from there');
}
check([read({}).mouth?.r, read({}).mouth?.g, read({}).mouth?.b].join() === '112,42,54', 'a mouth nobody chose a colour for is wine red');

// Fades, outlines and the skin's own eyes, as the apps read them.
const square = 'M 0 0 L 4 0 L 4 4 Z';
const styled = read({accessories: [{part: 'head', space: 'head', color: '#FF0000', fadeTo: '#0000FF', stroke: '#FFFFFF', strokeWidth: 9, path: square}],
  marks: [{part: 'head', space: 'head', color: '#FF0000', stroke: '#000000', path: square}]});
check(styled.accessories?.[0]?.mark.fadeTo?.b === 255 && styled.accessories[0].mark.stroke?.r === 255, 'an accessory fades and has an outline');
check(styled.accessories?.[0]?.mark.strokeWidth === 6, 'an outline is at most 6 wide');
check(styled.marks?.[0]?.strokeWidth === 1, 'an outline is 1 wide unless it says otherwise');
check(read({accessories: [{part: 'head', space: 'head', color: '#FF0000', stroke: '#000000', strokeWidth: 0, path: square}]}).accessories?.[0]?.mark.strokeWidth === .1,
  'an outline is at least 0.1 wide');
const eyes = read({eyeLayers: [{color: '#2060E0', fadeTo: '#80C0FF', path: square}, {color: '#FFFFFF', followPupil: true, path: square, braced: 'M 0 0 L 8 0 L 8 8 Z'},
  {color: '#102060', closed: true, path: square}]});
check(eyes.eyeLayers?.length === 3, `eye layers are read: ${eyes.error || ''}`);
check(eyes.eyeLayers?.[1]?.followPupil === true && eyes.eyeLayers?.[2]?.closed === true && !eyes.eyeLayers?.[0]?.followPupil, 'eye layers follow the pupil or draw the shut eye');
check(read({}).eyeLayers?.length === 0, 'a skin without eye layers has none');
rejects(cat({eyeLayers: Array(33).fill({color: '#FFFFFF', path: square})}), /eyeLayers/, 'at most 32 eye layers');
rejects(cat({eyeLayers: [{color: '#FFFFFF', path: square, braced: 'M 0 0 L 1 0 Z'}]}), /braced/, 'an eye layer morphs with the same commands');
const overEyes = read({eyeLayers: [{color: '#FFFFFF', over: true, path: square}, {color: '#FFFFFF', path: square}]});
check(overEyes.eyeLayers?.[0]?.over === true && overEyes.eyeLayers?.[1]?.over === false, "an eye layer can sit over the cat's own eye");

// The Skins page opens on Uni, whatever came in last.
const openingCat = vm.runInNewContext(/const openingCat = (.*);/.exec(fs.readFileSync(path.join(root, 'website/public/skins/skins.js'), 'utf8'))?.[1] ?? 'cats => cats[0]');
const opensOn = (...ids) => openingCat(ids.map(id => ({id}))).id;
check(opensOn('newest', 'older', 'uni') === 'uni', 'the page opens on Uni');
check(opensOn('newest', 'older') === 'newest', 'without Uni, on the first cat');

// Popular puts the most taken first and keeps the newest first among equals; a number shows from ten up.
const skinsJs = fs.readFileSync(path.join(root, 'website/public/skins/skins.js'), 'utf8');
const lift = name => vm.runInNewContext(new RegExp(`const ${name} = (.*);`).exec(skinsJs)?.[1] ?? '() => []');
const taken = {a: {download: 3, copy: 1}, b: {download: 8, copy: 4}, c: {download: 4, copy: 0}}, timesTaken = lift('timesTaken');
check(timesTaken(taken, 'b') === 12 && timesTaken(taken, 'nobody') === 0 && timesTaken(undefined, 'b') === 0, 'downloads and copies add up, and nothing counts as none');
check([...lift('popular')([{id: 'd'}, {id: 'a'}, {id: 'c'}, {id: 'b'}], id => timesTaken(taken, id))].map(c => c.id).join('') === 'bacd', 'popular: most taken first, equals newest first');
const shown = lift('shownTimes');
check(shown(9) === '' && shown(10) === '10' && shown(1240) === '1,240', 'a number shows from ten up');

// A tag written in English only is the same tag as its two-language twin, and leads somewhere only when two carry it.
const xmas = {en: 'Christmas', 'zh-CN': '圣诞'}, known = lift('bothLanguages')([{tags: [xmas, 'Elf']}, {}, {tags: ['christmas']}]);
const sameTag = vm.runInNewContext(`(t, known) => { const tagKey = ${/const tagKey = (.*);/.exec(skinsJs)?.[1] ?? 'null'}; return (${/const sameTag = (.*);/.exec(skinsJs)?.[1] ?? '() => 0'})(t, known); }`);
check(sameTag('Christmas', known) === xmas && sameTag(xmas, known) === xmas && sameTag('Elf', known) === 'Elf', 'one tag, whichever way it was written');
const followable = lift('followable');
check(followable([{tags: ['a', 'b']}, {tags: ['a']}, {}], 'a') === true && followable([{tags: ['a', 'b']}, {tags: ['a']}, {}], 'b') === false, 'a tag can be followed when two share it');

console.log(failures ? `${failures} failed` : `ok: ${files.length} skins`);
process.exit(failures ? 1 : 0);
