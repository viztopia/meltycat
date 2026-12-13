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

console.log(failures ? `${failures} failed` : `ok: ${files.length} skins`);
process.exit(failures ? 1 : 0);
