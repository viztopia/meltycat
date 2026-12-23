// The Skins page's accessories: originals drawn to fit the cat, in the skin format's accessory shapes.
// Head and face items are in head space (origin at the face centre, y down; the skull top is near y -23, ear tips near
// (-21,-42) and (31,-38), eyes at (±13.6,-1), chin near y 27). Back items are in cat units on the body. Tail items
// are tied to a tail segment: x runs along the tail toward the tip, y across it (the tail is about ±4.6 wide).
// A shape's colour is a role of the item, optionally toned: ['main', .2] is main mixed 20% toward white, -.2 toward black.
const Wardrobe = (() => {
const F = v => +v.toFixed(2);
const circle = (cx, cy, r) => `M ${F(cx - r)} ${F(cy)} C ${F(cx - r)} ${F(cy - r * .552)} ${F(cx - r * .552)} ${F(cy - r)} ${F(cx)} ${F(cy - r)} C ${F(cx + r * .552)} ${F(cy - r)} ${F(cx + r)} ${F(cy - r * .552)} ${F(cx + r)} ${F(cy)} C ${F(cx + r)} ${F(cy + r * .552)} ${F(cx + r * .552)} ${F(cy + r)} ${F(cx)} ${F(cy + r)} C ${F(cx - r * .552)} ${F(cy + r)} ${F(cx - r)} ${F(cy + r * .552)} ${F(cx - r)} ${F(cy)} Z`;
const ellipse = (cx, cy, rx, ry) => `M ${F(cx - rx)} ${F(cy)} C ${F(cx - rx)} ${F(cy - ry * .552)} ${F(cx - rx * .552)} ${F(cy - ry)} ${F(cx)} ${F(cy - ry)} C ${F(cx + rx * .552)} ${F(cy - ry)} ${F(cx + rx)} ${F(cy - ry * .552)} ${F(cx + rx)} ${F(cy)} C ${F(cx + rx)} ${F(cy + ry * .552)} ${F(cx + rx * .552)} ${F(cy + ry)} ${F(cx)} ${F(cy + ry)} C ${F(cx - rx * .552)} ${F(cy + ry)} ${F(cx - rx)} ${F(cy + ry * .552)} ${F(cx - rx)} ${F(cy)} Z`;
// A ring: two circles, filled even-odd.
const ring = (cx, cy, r, w) => circle(cx, cy, r) + ' ' + circle(cx, cy, r - w);
function star(cx, cy, R, r, turn = 0) {
  let d = '';
  for (let i = 0; i < 10; i++) {
    const a = -Math.PI / 2 + turn + i * Math.PI / 5, rad = i % 2 ? r : R;
    d += `${i ? 'L' : 'M'} ${F(cx + rad * Math.cos(a))} ${F(cy + rad * Math.sin(a))} `;
  }
  return d + 'Z';
}
// A firework: n rounded petals out of (cx,cy), and the sparks beyond them.
const burst = (cx, cy, n, L, W) => Array.from({length: n}, (_, i) => petal(cx, cy, i * 2 * Math.PI / n, L, W)).join(' ');
const dots = (cx, cy, n, R, r) => Array.from({length: n}, (_, i) => {
  const a = (i + .5) * 2 * Math.PI / n;
  return circle(cx + R * Math.cos(a), cy + R * Math.sin(a), r);
}).join(' ');
// The shut eye's line as the built-in eye draws it, about 1.35 wide. Drawn flat: points along it let the lid's curve bend it.
const lidLine = () => {
  const xs = Array.from({length: 9}, (_, i) => -9.4 + i * 2.35);
  return `M ${xs.map(x => `${F(x)} -.68`).join(' L ')} Q 10.1 0 9.4 .68 L ${xs.reverse().map(x => `${F(x)} .68`).join(' L ')} Q -10.1 0 -9.4 -.68 Z`;
};
// A four-pointed glint.
const sparkle = (cx, cy, R) => `M ${F(cx)} ${F(cy - R)} Q ${F(cx + R * .18)} ${F(cy - R * .18)} ${F(cx + R)} ${F(cy)} Q ${F(cx + R * .18)} ${F(cy + R * .18)} ${F(cx)} ${F(cy + R)} Q ${F(cx - R * .18)} ${F(cy + R * .18)} ${F(cx - R)} ${F(cy)} Q ${F(cx - R * .18)} ${F(cy - R * .18)} ${F(cx)} ${F(cy - R)} Z`;
// A rounded petal from (cx,cy) toward angle a.
function petal(cx, cy, a, L, W) {
  const ux = Math.cos(a), uy = Math.sin(a), vx = -uy, vy = ux, tx = cx + ux * L, ty = cy + uy * L;
  return `M ${F(cx + vx * W * .3)} ${F(cy + vy * W * .3)} C ${F(cx + ux * L * .5 + vx * W)} ${F(cy + uy * L * .5 + vy * W)} ${F(tx + vx * W * .7)} ${F(ty + vy * W * .7)} ${F(tx)} ${F(ty)} C ${F(tx - vx * W * .7)} ${F(ty - vy * W * .7)} ${F(cx + ux * L * .5 - vx * W)} ${F(cy + uy * L * .5 - vy * W)} ${F(cx - vx * W * .3)} ${F(cy - vy * W * .3)} Z`;
}
// Moves every point of an SVG path made only of absolute commands and numbers.
function mapPath(d, f) {
  const t = d.trim().split(/\s+/), out = [];
  for (let i = 0; i < t.length;) {
    if (/^[A-Za-z]$/.test(t[i])) { out.push(t[i]); i++; continue; }
    const [x, y] = f(+t[i], +t[i + 1]);
    out.push(F(x), F(y)); i += 2;
  }
  return out.join(' ');
}
const tuck = (d, dx, dy) => mapPath(d, (x, y) => [x + dx, y + dy]);

// A bow of two loops and a knot, centred at (cx,cy), w across.
function bowShapes(cx, cy, w, main, stripe, sleep) {
  const s = w / 26, P = (x, y) => `${F(cx + x * s)} ${F(cy + y * s)}`;
  const list = [];
  for (const k of [-1, 1]) {
    const X = x => k * x;
    list.push({c: main, d: `M ${P(0, 0)} C ${P(X(4), -5)} ${P(X(11), -7)} ${P(X(13), -3)} C ${P(X(14.4), 0)} ${P(X(13), 5.6)} ${P(X(8.6), 5.4)} C ${P(X(5), 5)} ${P(X(2), 2.6)} ${P(0, 0)} Z`});
    list.push({c: [main, -.22], d: `M ${P(X(1.4), .4)} C ${P(X(4.6), 3)} ${P(X(8.6), 4.6)} ${P(X(12.4), 3.4)} C ${P(X(11.6), 5.2)} ${P(X(9.4), 5.8)} ${P(X(7.6), 5.4)} C ${P(X(4.8), 4.8)} ${P(X(2.4), 2.8)} ${P(X(1.4), .4)} Z`});
    if (stripe) list.push({c: stripe, d: `M ${P(X(2), -.8)} C ${P(X(5.6), -3.6)} ${P(X(9.6), -4.6)} ${P(X(13), -3.2)} L ${P(X(13.3), -2)} C ${P(X(9.6), -3.4)} ${P(X(5.6), -2.4)} ${P(X(2.4), .2)} Z`});
    list.push({c: [main, -.1], d: `M ${P(X(.6), 1.6)} C ${P(X(1.6), 4.4)} ${P(X(2.6), 7.6)} ${P(X(4), 10.4)} L ${P(X(6.4), 9.4)} C ${P(X(4.8), 6.8)} ${P(X(3.2), 3.6)} ${P(X(1.6), .8)} Z`});
  }
  list.push({c: [main, .12], d: `M ${P(-2.4, -2.4)} C ${P(-.8, -3.4)} ${P(.8, -3.4)} ${P(2.4, -2.4)} C ${P(3, -.6)} ${P(3, 1.2)} ${P(2.4, 2.8)} C ${P(.8, 3.8)} ${P(-.8, 3.8)} ${P(-2.4, 2.8)} C ${P(-3, 1.2)} ${P(-3, -.6)} ${P(-2.4, -2.4)} Z`});
  if (sleep) list.forEach(s => { s.asleep = tuck(s.d, sleep[0], sleep[1]); });
  return list;
}

// Body shapes follow the back as it rises in the hunt: the front of the back lifts, the belly drops a little.
function bracedBody(d) {
  return mapPath(d, (x, y) => y < 64 ? [x, y - 22 * Math.max(0, Math.min(1, 1 - (x - 62) / 65))]
    : [x, y + 4 * Math.max(0, Math.min(1, 1 - (x - 90) / 60))]);
}

const ITEMS = [
  // Head
  {id: 'beret', slot: 'head', name: {en: 'Beret', 'zh-CN': '贝雷帽'}, anchor: [6, -24], tilt: true,
    roles: {main: '#2E7D5B', band: '#F1E7CC'},
    colorways: [{name: {en: 'Burgundy', 'zh-CN': '酒红'}, colors: {main: '#9C2F3E', band: '#F1E7CC'}}],
    shapes: [
      {c: ['main', -.18], d: 'M -16 -25.6 C -21 -30 -14.6 -39.6 .6 -41.8 C 14.6 -43.6 27.4 -39.4 30.2 -32.8 C 32 -28.8 30 -25.6 25.6 -24.6 C 13.6 -22.8 -4 -22.8 -12 -23.8 C -14 -24.2 -15.4 -24.8 -16 -25.6 Z'},
      {c: 'main', d: 'M -13.6 -27.6 C -15.6 -33 -8.6 -38.8 3 -40.2 C 14.6 -41.2 24.4 -38 27.6 -32.2 C 20 -35.4 10 -36.4 1 -35.6 C -5 -35 -10.6 -31.8 -13.6 -27.6 Z'},
      {c: ['main', .3], d: 'M -6 -37.2 C -1 -39.6 7 -40.6 14 -39.8 C 7 -38.8 0 -38 -6 -37.2 Z'},
      {c: ['main', -.35], d: 'M 3.6 -41.6 C 4.6 -43.6 6.8 -43.8 7.6 -41.8 C 6.4 -41.4 4.8 -41.3 3.6 -41.6 Z'},
      {c: 'band', d: 'M -15.4 -26.6 C -6 -24.4 10 -24.4 24.8 -27.8 C 26 -26.6 25.4 -24.8 23.4 -24 C 10 -21.2 -6 -21.2 -13.6 -22.4 C -15.4 -23 -16 -25 -15.4 -26.6 Z'},
    ]},
  {id: 'santa', slot: 'head', name: {en: 'Santa hat', 'zh-CN': '圣诞帽'}, anchor: [6, -24], tilt: true,
    roles: {main: '#D63A3A', trim: '#FBF7EE'},
    colorways: [{name: {en: 'Green', 'zh-CN': '绿'}, colors: {main: '#2F7D4A', trim: '#FBF7EE'}}],
    shapes: [
      {c: ['main', -.2], d: 'M -12 -26 C -10 -40 2 -52 18 -54 C 28 -55 37 -50 41 -42 C 36 -46 29 -47 23 -44 C 19 -38 22 -30 24 -26 C 14 -21.5 -2 -21.5 -12 -26 Z'},
      {c: 'main', d: 'M -10.6 -27 C -8.4 -39 2.4 -50 16.4 -51.6 C 24 -52.4 31 -49.6 35.6 -44.4 C 30 -45.8 25 -44.6 21.4 -41.4 C 18.6 -36.4 20.2 -30.6 21.6 -27 C 12 -22 -1 -22 -10.6 -27 Z'},
      {c: ['main', .22], d: 'M -6 -32 C -3 -40 4 -46.6 12.6 -48.6 C 6 -45 0 -39 -3.4 -31.4 Z'},
      {c: ['trim', -.08], d: 'M -16.6 -25.2 C -6 -21.6 14 -21.6 27.4 -25.6 C 28.8 -24 28.4 -21.4 26.4 -20.4 C 12 -17 -6 -17.2 -15.4 -20.6 C -17.4 -21.6 -17.8 -23.8 -16.6 -25.2 Z'},
      {c: 'trim', d: 'M -16.2 -26.8 C -6 -23.4 14 -23.4 27 -27.4 C 28.2 -26 27.8 -23.8 26.2 -23 C 12 -19.6 -6 -19.8 -15.2 -22.8 C -16.8 -23.6 -17.2 -25.6 -16.2 -26.8 Z'},
      {c: ['trim', -.08], d: circle(40.6, -42, 5.2)},
      {c: 'trim', d: circle(40, -42.6, 4.4)},
    ]},
  {id: 'crown', slot: 'head', name: {en: 'Little crown', 'zh-CN': '小王冠'}, anchor: [5, -26], tilt: true,
    roles: {metal: '#E8B84A', gem: '#E2506A'},
    colorways: [{name: {en: 'Silver', 'zh-CN': '银'}, colors: {metal: '#C9D0DC', gem: '#4A7FD6'}}],
    shapes: [
      {c: ['metal', -.2], d: 'M -8 -24 L -9.6 -37 L -3.4 -31 L 2.6 -40.6 L 8.4 -31 L 14.6 -37.4 L 13.6 -24 C 6 -22.6 -1 -22.6 -8 -24 Z'},
      {c: 'metal', d: 'M -7 -25.2 L -8.4 -35.2 L -3.2 -29.6 L 2.6 -38.4 L 8.2 -29.6 L 13.4 -35.4 L 12.6 -25.2 C 6 -24 -1 -24 -7 -25.2 Z'},
      {c: ['metal', .35], d: 'M -7.4 -27.6 C -1 -26.6 6 -26.6 12.8 -27.8 L 12.7 -26.4 C 6 -25.2 -1 -25.2 -7.3 -26.2 Z'},
      {c: 'gem', d: circle(2.6, -29.2, 1.9)},
      {c: ['gem', .45], d: circle(2.1, -29.8, .6)},
      {c: ['metal', .4], d: circle(-8.4, -36, 1.1)},
      {c: ['metal', .4], d: circle(2.6, -39.4, 1.1)},
      {c: ['metal', .4], d: circle(13.8, -36.4, 1.1)},
    ]},
  {id: 'head-bow', slot: 'face', name: {en: 'Ribbon bow', 'zh-CN': '蝴蝶结发饰'}, anchor: [22, -30], tilt: true,
    roles: {main: '#F08AAE', stripe: '#FFFFFF'},
    colorways: [{name: {en: 'Blue', 'zh-CN': '蓝'}, colors: {main: '#7DAEE6', stripe: '#FFFFFF'}}],
    shapes: bowShapes(22, -30, 22, 'main', null).map(s => ({...s, d: mapPath(s.d, (x, y) => { const a = .5, dx = x - 22, dy = y + 30; return [22 + dx * Math.cos(a) - dy * Math.sin(a), -30 + dx * Math.sin(a) + dy * Math.cos(a)]; })}))},

  // Face
  {id: 'ear-flower', slot: 'face', name: {en: 'Ear flower', 'zh-CN': '耳边小花'}, anchor: [24, -28], tilt: true,
    roles: {petal: '#FFF6F0', center: '#F2C14E'},
    colorways: [{name: {en: 'Purple', 'zh-CN': '紫'}, colors: {petal: '#AE93E6', center: '#F6D26B'}}],
    shapes: [
      ...[0, 1, 2, 3, 4].map(i => ({c: i % 2 ? ['petal', -.06] : 'petal', d: petal(24, -28, -Math.PI / 2 + i * 2 * Math.PI / 5 + .3, 7.6, 3.6)})),
      {c: 'center', d: circle(24, -28, 2)},
      {c: ['center', -.25], d: circle(24.5, -27.4, .9)},
    ]},
  {id: 'glasses', slot: 'face', name: {en: 'Round glasses', 'zh-CN': '圆眼镜'}, anchor: [0, -1], tilt: true,
    roles: {frame: '#3B2F2A', lens: '#FFFFFF22'},
    colorways: [{name: {en: 'Red', 'zh-CN': '红'}, colors: {frame: '#C8354B', lens: '#FFFFFF22'}}],
    shapes: [
      {c: 'lens', d: circle(-13.6, -1, 10.4), lift: true}, {c: 'lens', d: circle(13.6, -1, 10.4), lift: true},
      {c: 'frame', d: ring(-13.6, -1, 11.4, 1.5), lift: true}, {c: 'frame', d: ring(13.6, -1, 11.4, 1.5), lift: true},
      {c: 'frame', d: 'M -3 -4 C -1.4 -5.6 1.4 -5.6 3 -4 L 2.6 -2.8 C 1 -4 -1 -4 -2.6 -2.8 Z', lift: true},
      {c: 'frame', d: 'M -24.6 -3.6 L -31.4 -6.4 L -31 -5 L -24.4 -2.2 Z', lift: 'arm'}, {c: 'frame', d: 'M 24.6 -3.6 L 34 -6.8 L 34 -5.4 L 24.4 -2.2 Z', lift: 'arm'},
    ]},
  {id: 'star-clip', slot: 'face', name: {en: 'Star clip', 'zh-CN': '星星发夹'}, anchor: [-20, -26], tilt: true,
    roles: {main: '#F6C744'},
    colorways: [{name: {en: 'Blue', 'zh-CN': '蓝'}, colors: {main: '#7DAEE6'}}],
    shapes: [
      {c: ['main', -.22], d: star(-19.6, -25.4, 6.6, 2.9, .18)},
      {c: 'main', d: star(-20, -26, 5.8, 2.5, .18)},
      {c: ['main', .5], d: circle(-21.4, -27.6, 1)},
    ]},

  // Neck
  {id: 'bow-tie', slot: 'neck', name: {en: 'Bow tie', 'zh-CN': '领结'}, anchor: [2, 27],
    roles: {main: '#23306A', stripe: '#E3C062'},
    colorways: [{name: {en: 'Red', 'zh-CN': '红'}, colors: {main: '#B02E3C', stripe: '#F1E7CC'}}],
    shapes: bowShapes(2, 27.4, 26, 'main', 'stripe', [2.5, -7])},
  {id: 'bell-collar', slot: 'neck', name: {en: 'Bell collar', 'zh-CN': '铃铛项圈'}, anchor: [2, 25],
    roles: {band: '#C8354B', bell: '#F0C24B'},
    colorways: [{name: {en: 'Blue', 'zh-CN': '蓝'}, colors: {band: '#4C7BD9', bell: '#F0C24B'}}],
    shapes: [
      {layer: 'back', c: 'band', d: 'M -24 18 C -12 25.6 16 25.6 30 18 L 30.4 22.4 C 16 30 -12 30 -24.6 22.4 Z', asleep: 'M -21.5 11 C -9.5 18.6 18.5 18.6 32.5 11 L 32.9 15.4 C 18.5 23 -9.5 23 -22.1 15.4 Z'},
      {c: 'band', d: 'M -10 25.8 C -3 27.6 7 27.6 14 25.8 L 14 28.6 C 7 30.4 -3 30.4 -10 28.6 Z', asleep: 'M -7.5 18.8 C -0.5 20.6 9.5 20.6 16.5 18.8 L 16.5 21.6 C 9.5 23.4 -0.5 23.4 -7.5 21.6 Z'},
      {c: ['bell', -.25], d: circle(2.4, 32.4, 4.4), asleep: circle(4.9, 25.4, 4.4)},
      {c: 'bell', d: circle(2, 31.8, 3.9), asleep: circle(4.5, 24.8, 3.9)},
      {c: ['bell', .5], d: circle(.8, 30.4, 1.1), asleep: circle(3.3, 23.4, 1.1)},
      {c: ['bell', -.5], d: 'M 1.2 33.6 L 2.8 33.6 L 2.6 35.4 L 1.4 35.4 Z', asleep: 'M 3.7 26.6 L 5.3 26.6 L 5.1 28.4 L 3.9 28.4 Z'},
    ]},
  {id: 'scarf', slot: 'neck', name: {en: 'Knit scarf', 'zh-CN': '毛线围巾'}, anchor: [2, 24],
    roles: {main: '#E2574C', stripe: '#FBF3E4'},
    colorways: [{name: {en: 'Green', 'zh-CN': '绿'}, colors: {main: '#3C8060', stripe: '#FBF3E4'}}],
    shapes: [
      {layer: 'back', c: ['main', -.15], d: 'M -27 14 C -12 24 18 24 33 14 L 34 22 C 18 32 -12 32 -27.6 22 Z', asleep: 'M -24.5 7 C -9.5 17 20.5 17 35.5 7 L 36.5 15 C 20.5 25 -9.5 25 -25.1 15 Z'},
      {c: 'main', d: 'M -16 22.6 C -4 28 12 28 22 22.6 C 23.4 25.6 23 28.6 21.6 30.4 C 10 34.6 -4 34.6 -15.4 30.4 C -17 28.4 -17.4 25.2 -16 22.6 Z', asleep: 'M -13.5 15.6 C -1.5 21 14.5 21 24.5 15.6 C 25.9 18.6 25.5 21.6 24.1 23.4 C 12.5 27.6 -1.5 27.6 -12.9 23.4 C -14.5 21.4 -14.9 18.2 -13.5 15.6 Z'},
      {c: 'stripe', d: 'M -15.8 26 C -4 30.6 11 30.6 22.2 26 L 22.2 27.6 C 11 32.2 -4 32.2 -15.8 27.6 Z', asleep: 'M -13.3 19 C -1.5 23.6 13.5 23.6 24.7 19 L 24.7 20.6 C 13.5 25.2 -1.5 25.2 -13.3 20.6 Z'},
      {c: 'main', d: 'M 9 30 C 12 34 13.4 40 12.6 46 L 20.4 46 C 21 40 19.4 33 15.4 28.6 Z', asleep: 'M 11.5 23 C 14.5 27 15.9 31 15.1 35 L 22.9 35 C 23.5 31 21.9 26 17.9 21.6 Z'},
      {c: 'stripe', d: 'M 12.2 37.6 L 20.6 37.6 L 20.6 39.4 L 12.4 39.4 Z', asleep: 'M 14.7 29.6 L 23.1 29.6 L 23.1 31.4 L 14.9 31.4 Z'},
      {c: ['main', -.2], d: 'M 12.6 46 L 13 48.6 L 14.6 46.4 L 15.8 48.8 L 17.2 46.4 L 18.6 48.8 L 20 46.4 L 20.4 46 Z', asleep: 'M 15.1 35 L 15.5 37.6 L 17.1 35.4 L 18.3 37.8 L 19.7 35.4 L 21.1 37.8 L 22.5 35.4 L 22.9 35 Z'},
    ]},

  // Back
  {id: 'capelet', slot: 'back', name: {en: 'Capelet', 'zh-CN': '小披肩'}, anchor: [110, 60],
    roles: {main: '#3A8F6A', lining: '#F3EAD3', trim: '#D8B65C'},
    colorways: [{name: {en: 'Red', 'zh-CN': '红'}, colors: {main: '#A83242', lining: '#F3EAD3', trim: '#D8B65C'}}],
    // A short shawl over the shoulders: it falls in soft waves and flares at the back, where the lining shows.
    shapes: [
      {c: 'lining', d: 'M 84 47 C 98 41 116 41.4 129 45 C 137 47.6 142 55 141 64 C 140.4 70 137.6 75 133.4 78.4 C 129 76.6 124.6 77 121 79.4 C 116.6 77.4 112 77.6 108.4 80 C 104 78 99.4 78.2 95.8 80.4 C 93.6 78.8 91.4 79.2 90 80.2 C 85.4 73 82.4 60 84 47 Z'},
      {c: ['lining', -.12], d: 'M 136.4 58 C 139.6 63 139.8 70 135.6 76.2 C 134.4 70.6 135 64 136.4 58 Z'},
      {c: 'main', d: 'M 84 47 C 98 41 116 41.4 128.6 45 C 135.6 47.4 139.4 54 138.6 62 C 138 67.6 135.6 72.4 132 75.6 C 127.8 73.8 123.6 74.2 120.2 76.6 C 116 74.6 111.6 74.8 108.2 77.2 C 104 75.2 99.6 75.4 96.2 77.6 C 93.4 75.8 91.6 76 90.4 77.2 C 85.8 70.4 83 59 84 47 Z'},
      {c: ['main', -.14], d: 'M 85.4 64 C 98 62 116 61 137.6 60.4 C 137.4 66 135.4 71.6 132 75.6 C 127.8 73.8 123.6 74.2 120.2 76.6 C 116 74.6 111.6 74.8 108.2 77.2 C 104 75.2 99.6 75.4 96.2 77.6 C 93.4 75.8 91.6 76 90.4 77.2 C 88.2 73.4 86.6 68.8 85.6 64 Z'},
      {c: ['main', .2], d: 'M 92 45.4 C 104 42.6 118 42.8 128 45.6 C 133 47 136.4 50 137.6 54 C 131 49.6 120 47.4 110 47.2 C 103 47.2 97 47.8 92 48.8 Z'},
      {c: ['main', -.1], d: 'M 104 48 C 106 56 106.6 66 105 76 C 107.4 67 108 57 106 48 Z'},
      {c: ['main', -.1], d: 'M 121 48 C 124 57 124.4 66 122.6 75.4 C 125.4 66.4 125.8 57 123.2 48.4 Z'},
      {c: 'trim', d: 'M 90 74.8 C 91.6 74 93.6 74 96.2 75.2 C 99.6 73.2 104 73 108.2 74.8 C 111.6 72.6 116 72.4 120.2 74.2 C 123.6 72 127.8 71.6 131.4 73.2 L 131 74.4 C 127.8 72.8 123.6 73.2 120.2 75.4 C 116 73.6 111.6 73.8 108.2 76 C 104 74.2 99.6 74.4 96.2 76.4 C 93.6 75 91.8 75.2 90.4 76 Z'},
      // The collar: a soft roll of lining at the neck, and a clasp.
      {c: ['lining', -.05], d: 'M 82.6 47.6 C 86 42.6 93 40.6 100 41.4 C 103.6 41.8 106 43.4 106.4 45.6 C 102 44.6 96 45 91.4 47 C 88 48.4 85.4 50.6 84 53.4 C 82.6 51.6 82 49.6 82.6 47.6 Z'},
      {c: 'trim', d: circle(98.4, 49.6, 2.2)},
      {c: ['trim', .45], d: circle(97.8, 49, .8)},
    ]},
  {id: 'wings', slot: 'back', name: {en: 'Little wings', 'zh-CN': '小翅膀'}, anchor: [104, 42],
    roles: {main: '#FFFFFF', edge: '#BFD7F2'},
    colorways: [{name: {en: 'Black', 'zh-CN': '黑'}, colors: {main: '#3A3844', edge: '#7A7690'}}],
    shapes: [
      {c: ['edge', -.1], d: 'M 100 46 C 96 36 98 24 108 16 C 112 13 117 13 118 16 C 115 18 114.6 21 117 22 C 113 24 112.6 27.6 115.4 28.6 C 111.6 30.6 111.4 34 114 35.4 C 110 37.6 106 41.6 103.6 46.6 Z'},
      {c: 'main', d: 'M 101 45.4 C 97.6 36 99.6 25 108.4 17.8 C 111.4 15.6 114.8 15.2 116 16.6 C 113.4 18.4 112.8 21.4 115 22.8 C 111.6 24.6 111 28 113.4 29.4 C 110 31.4 109.6 34.4 111.8 35.8 C 108.4 37.6 105.4 41 103.4 45.4 Z'},
      {c: ['edge', -.1], d: 'M 107 46 C 108 37 113 29 122 25 C 125.6 23.6 129 24.4 129.4 26.6 C 126.6 27.6 125.4 30 127.2 31.6 C 123.6 32.4 122.4 35.4 124.4 37 C 120.4 38 117.2 41 115.6 45 C 113 45.6 109.6 46.2 107 46 Z'},
      {c: 'main', d: 'M 108.2 45.6 C 109.4 37.4 114 30.4 122.2 26.8 C 125 25.6 127.6 26 128.2 27.2 C 125.6 28.4 124.6 30.6 126 32 C 122.8 33 121.8 35.6 123.2 37.2 C 119.4 38.4 116.6 41.2 115 44.8 C 112.6 45.4 110.4 45.8 108.2 45.6 Z'},
    ]},

  // Tail
  {id: 'tail-ribbon', slot: 'tail', name: {en: 'Ribbon', 'zh-CN': '尾巴蝴蝶结'}, at: 15,
    roles: {main: '#F08AAE'},
    colorways: [{name: {en: 'Blue', 'zh-CN': '蓝'}, colors: {main: '#7DAEE6'}}],
    shapes: [
      {c: ['main', -.15], d: 'M -2 -4.8 L 2.2 -4.8 L 2.4 4.8 L -2.2 4.8 Z'},
      ...bowShapes(0, -7.4, 18, 'main', null),
    ]},
  {id: 'tail-bell', slot: 'tail', name: {en: 'Bell', 'zh-CN': '尾巴铃铛'}, at: 16,
    roles: {band: '#4C7BD9', bell: '#F0C24B'},
    colorways: [{name: {en: 'Red', 'zh-CN': '红'}, colors: {band: '#C8354B', bell: '#F0C24B'}}],
    shapes: [
      {c: 'band', d: 'M -1.8 -4.9 L 1.8 -4.9 L 1.9 4.9 L -1.9 4.9 Z'},
      {c: ['bell', -.25], d: circle(.4, 9.2, 4)},
      {c: 'bell', d: circle(0, 8.8, 3.5)},
      {c: ['bell', .5], d: circle(-1, 7.6, 1)},
    ]},
];
// Outlines, fades and eyes, new in MeltyCat 0.7. Outline and fade colours are written in the item's roles, so they follow
// its colours when it is recoloured.
{
  // Where a neck piece sits while the cat sleeps, its head down on the ledge: as the knit scarf moves.
  const nap = d => mapPath(d, (x, y) => [x + 2.5, y - 7 - Math.max(0, y - 34) / 3]);
  ITEMS.push(
    // A snowman: an outline a shade lighter than the hat lets a black hat show on a black cat.
    {id: 'top-hat', slot: 'head', name: {en: 'Top hat', 'zh-CN': '小礼帽'}, anchor: [5, -26], tilt: true,
      roles: {main: '#2B2A33', band: '#C8354B', leaf: '#2F7D4A'},
      colorways: [{name: {en: 'Blue', 'zh-CN': '蓝'}, colors: {main: '#2B2A33', band: '#3F74B5', leaf: '#DCE8F2'}}],
      shapes: [
        {c: ['main', .12], to: ['main', -.2], line: ['main', .33], lw: .6, d: ellipse(5, -25.2, 20, 3.4)},
        {c: ['main', .17], to: ['main', .06], line: ['main', .33], lw: .6,
          d: 'M -6 -26 L -7 -47 C -7 -49.4 17 -49.4 17 -47 L 16 -26 C 16 -23.8 -6 -23.8 -6 -26 Z'},
        {c: ['main', .23], line: ['main', .43], lw: .78, d: ellipse(5, -47, 12, 2.3)},
        {c: 'band', to: ['band', -.25], line: ['band', -.5], lw: .4,
          d: 'M -6.25 -31.4 C -6.25 -29.2 16.25 -29.2 16.25 -31.4 L 16 -26.4 C 16 -24.2 -6 -24.2 -6 -26.4 Z'},
        {c: 'leaf', to: ['leaf', -.25], line: ['leaf', -.5], lw: .35, d: petal(12.4, -28.8, -.45, 7, 2.2) + ' ' + petal(12.4, -28.8, -2.5, 6.4, 2)},
        {c: ['band', .1], line: ['band', -.55], lw: .3, d: circle(11.8, -29.4, 1.5) + ' ' + circle(14, -28.2, 1.3) + ' ' + circle(10.6, -27.4, 1.2)},
        {c: ['band', .7], d: circle(11.4, -29.9, .45)},
      ]},
    {id: 'snowman-scarf', slot: 'neck', name: {en: 'Snowman scarf', 'zh-CN': '雪人围巾'}, anchor: [2, 24],
      roles: {main: '#C8303A', stripe: '#2F7D4A'},
      colorways: [{name: {en: 'Blue', 'zh-CN': '蓝'}, colors: {main: '#3667B0', stripe: '#EEF3F8'}}],
      // Chunky knit: its ribs are lines its outline draws. Knotted in front, one tail long and one short.
      shapes: [
        {layer: 'back', c: ['main', -.08], to: ['main', -.32], line: ['main', -.45], lw: .42, d: 'M -27.5 13.5 C -12 24 18 24 33.5 13.5 L 34.6 22.6 C 18 33 -12 33 -28.2 22.6 Z'},
        {c: ['main', .2], to: ['main', -.18], line: ['main', -.45], lw: .42, d: 'M -16.6 22.2 C -4 27.8 12.4 27.8 22.6 22.2 C 24.2 25.4 23.8 28.8 22.2 30.8 C 10 35.4 -4 35.4 -16 30.8 C -17.8 28.6 -18.2 25 -16.6 22.2 Z M -12.5 25.21 Q -11.9 28.02 -12 30.83 Q -11.9 28.02 -12.5 25.21 Z M -8 26.4 Q -7.4 29.15 -7.5 31.91 Q -7.4 29.15 -8 26.4 Z M -3.5 27.18 Q -2.9 29.9 -3 32.62 Q -2.9 29.9 -3.5 27.18 Z M 1 27.56 Q 1.6 30.26 1.5 32.96 Q 1.6 30.26 1 27.56 Z M 5.5 27.54 Q 6.1 30.24 6 32.94 Q 6.1 30.24 5.5 27.54 Z'},
        {c: ['main', 0], to: ['main', -.26], line: ['main', -.45], lw: .42, d: 'M 16.6 31.6 C 21 34 25.4 36.6 29.6 39.4 L 25.6 44.6 C 22.4 41.4 19.4 38 15.8 34.6 Z'},
        {c: ['main', -.3], d: 'M 25.6 44.6 L 27.83 45.14 L 26.98 43.3 L 28.97 43.65 L 28.12 41.81 L 30.12 42.17 L 29.27 40.33 L 29.6 39.4 Z'},
        {c: ['main', .14], to: ['main', -.24], line: ['main', -.45], lw: .42, d: 'M 11.4 32.6 C 12.6 37 13.2 42 12.4 48 L 20.6 48 C 21.2 42 19.8 36.4 17.6 32.8 Z'},
        {c: 'stripe', line: ['stripe', -.4], lw: .35, d: 'M 12.9 41.4 L 20.9 41.4 L 20.9 42.8 L 12.8 42.8 Z M 12.75 44 L 20.8 44 L 20.75 45.2 L 12.65 45.2 Z'},
        {c: ['main', -.28], d: 'M 12.4 48 L 12.8 50.6 L 14.4 48.4 L 15.6 50.8 L 17 48.4 L 18.4 50.8 L 19.8 48.4 L 20.6 48 Z'},
        {c: ['main', .12], to: ['main', -.2], line: ['main', -.45], lw: .42, d: 'M 10.6 28.2 C 12 26 17.6 26 18.8 28.6 C 20 31.4 17.6 34.2 14.6 34 C 11.4 33.8 9.6 30.6 10.6 28.2 Z'},
      ].map(sh => ({...sh, asleep: nap(sh.d)}))},
    {id: 'carrot-nose', slot: 'face', name: {en: 'Carrot nose', 'zh-CN': '胡萝卜鼻子'}, anchor: [0, 8.5], tilt: true,
      roles: {main: '#F59D40', ring: '#DC7527', edge: '#A45927'},
      // Stacked discs pointing out of the face, each a stiff piece further off toward the tip, so it turns as a solid
      // cone: as the cat looks aside the tip reaches out that way. A dark disc under each orange one leaves one edge
      // round the whole; two discs are rings.
      shapes: (() => {
        // Each orange disc, root to tip: [y, rx, ry, base, height]. The dark disc under it is .46 bigger.
        const discs = [[8.48, 3.43, 3.24, 15, 0], [8.62, 3.23, 3.04, 15.81, .61], [8.77, 3.03, 2.86, 16.64, 1.23],
          [8.92, 2.83, 2.67, 17.49, 1.86], [9.08, 2.64, 2.49, 18.35, 2.51], [9.23, 2.44, 2.3, 19.23, 3.17],
          [9.39, 2.25, 2.12, 20.12, 3.84], [9.55, 2.06, 1.95, 21.02, 4.51], [9.71, 1.87, 1.77, 21.92, 5.19],
          [9.87, 1.69, 1.59, 22.83, 5.86], [10.03, 1.51, 1.42, 23.73, 6.54], [10.19, 1.33, 1.25, 24.63, 7.21],
          [10.35, 1.15, 1.09, 25.51, 7.88], [10.51, .98, .93, 26.38, 8.53], [10.66, .82, .78, 27.22, 9.16],
          [10.8, .66, .62, 28.03, 9.76], [10.93, .5, .47, 28.78, 10.33], [11.05, .36, .34, 29.46, 10.83],
          [11.14, .24, .23, 29.95, 11.2]];
        const dome = (y, base, height) => ({center: [0, y], radius: [16, 16], height, base});
        return [
          ...discs.map(([y, rx, ry, base, height]) => ({c: 'edge', dome: dome(y, base, height), d: ellipse(0, y, rx + .46, ry + .46)})),
          ...discs.map(([y, rx, ry, base, height], i) => ({c: i === 3 || i === 8 ? 'ring' : 'main', dome: dome(y, base, height), d: ellipse(0, y, rx, ry)})),
        ];
      })()},
    {id: 'coal-eyes', slot: 'eyes', name: {en: 'Coal eyes', 'zh-CN': '煤球眼'},
      roles: {coal: '#38373E', light: '#FFFCEDAF'},
      // Two round lumps of coal that stay put, and a glint that looks about and grows on the hunt.
      shapes: [
        {c: 'coal', line: ['coal', .26], lw: .39,
          d: 'M 0 -5.53 C 2.76 -5.53 5.8 -2.51 5.8 0.4 C 5.8 3.31 2.76 6.33 0 6.33 C -2.75 6.33 -5.8 3.31 -5.8 0.4 C -5.8 -2.51 -2.75 -5.53 0 -5.53 Z',
          braced: 'M 0 -6.34 C 3.16 -6.34 6.65 -2.9 6.65 0.4 C 6.65 3.7 3.16 7.14 0 7.14 C -3.16 7.14 -6.65 3.7 -6.65 0.4 C -6.65 -2.9 -3.16 -6.34 0 -6.34 Z'},
        {c: 'light', pupil: true, d: circle(.12, -1.88, .68), braced: circle(-.73, -2.34, 1.16)},
        {c: ['coal', .23], closed: true, d: lidLine()},
      ]},

    // Eyes, in eye units: the right eye's centre at the origin, +x toward its outer corner, y down.
    // In the built-in eye's own style: a flat iris, a slit pupil that opens round on the hunt, a glint only then, and a
    // thin line for the shut eye.
    {id: 'sleepy-eyes', slot: 'eyes', name: {en: 'Sleepy eyes', 'zh-CN': '困困眼'},
      roles: {iris: '#9DBF6A', deep: '#23251C', light: '#FFFFF7'},
      colorways: [{name: {en: 'Blue', 'zh-CN': '蓝'}, colors: {iris: '#74AEDD', deep: '#23251C', light: '#FFFFF7'}}],
      shapes: [
        {c: 'iris', d: 'M -9.4 -2.6 C -3 -3.4 3 -3.4 9.4 -2.6 C 9.4 3.6 5.2 8.8 0 8.8 C -5.2 8.8 -9.4 3.6 -9.4 -2.6 Z',
          braced: 'M -9.6 -3.2 C -5 -9.4 5 -9.4 9.6 -3.2 C 9.6 3.6 5.2 9 0 9 C -5.2 9 -9.6 3.6 -9.6 -3.2 Z'},
        {c: 'deep', pupil: true, d: ellipse(0, 3.4, 2.1, 4.4), braced: ellipse(0, 1.4, 6, 6)},
        {c: 'light', pupil: true, d: circle(-.9, 1.2, 0), braced: circle(-2.4, -1.4, 1.35)},
        {c: ['iris', -.45], d: 'M -9.8 -3.3 C -3 -4.1 3 -4.1 9.8 -3.3 L 9.8 -1.9 C 3 -2.7 -3 -2.7 -9.8 -1.9 Z',
          braced: 'M -9.8 -3.9 C -5 -10.1 5 -10.1 9.8 -3.9 L 9.8 -2.5 C 5 -8.7 -5 -8.7 -9.8 -2.5 Z'},
        {c: ['iris', -.3], closed: true, d: lidLine()},
      ]},
    // Over the cat's own eyes: they keep its eye colour, and wear with a full pair too.
    {id: 'long-lashes', slot: 'eyes', over: true, name: {en: 'Long lashes', 'zh-CN': '长睫毛'},
      roles: {lash: '#2A2238'},
      shapes: [
        {c: 'lash', d: 'M -10.28 0.61 L -10.3 -0.48 L -10.19 -1.57 L -9.96 -2.65 L -9.6 -3.7 L -9.11 -4.71 L -8.51 -5.67 L -7.8 -6.56 L -6.99 -7.37 L -6.08 -8.1 L -5.09 -8.73 L -4.03 -9.26 L -2.9 -9.67 L -1.73 -9.96 L -0.53 -10.14 L 0.69 -10.18 L 1.91 -10.09 L 3.11 -9.88 L 4.29 -9.54 L 5.43 -9.08 L 6.51 -8.49 L 7.51 -7.79 L 8.43 -6.99 L 9.26 -6.09 L 9.97 -5.11 L 8.54 -4.41 L 7.96 -5.28 L 7.28 -6.09 L 6.51 -6.82 L 5.65 -7.46 L 4.72 -8.01 L 3.73 -8.45 L 2.7 -8.79 L 1.63 -9.02 L 0.54 -9.14 L -0.56 -9.13 L -1.65 -9.02 L -2.72 -8.79 L -3.75 -8.44 L -4.74 -8 L -5.67 -7.44 L -6.52 -6.8 L -7.3 -6.07 L -7.98 -5.26 L -8.56 -4.39 L -9.03 -3.46 L -9.38 -2.48 L -9.62 -1.48 L -9.74 -0.45 L -9.73 0.57 Z'},
        {c: 'lash', d: 'M 10.05 -3 Q 12.12 -4.83 13.6 -6.6 Q 11.71 -5.37 9.15 -4.2 Z M 9.09 -5.11 Q 11.15 -7.45 12.6 -9.6 Q 10.7 -7.9 8.11 -6.09 Z M 7.29 -6.86 Q 8.68 -9.16 9.6 -11.2 Q 8.24 -9.47 6.31 -7.54 Z'},
        {c: 'lash', d: 'M 8.62 3.55 Q 10.19 4.65 11.6 5.4 Q 10.44 4.34 9.18 2.85 Z M 7.28 5.24 Q 8.48 6.6 9.6 7.6 Q 8.76 6.38 7.92 4.76 Z'},
        {c: 'lash', closed: true, d: 'M 8.83 0.67 Q 10.59 1.85 12.2 2.6 Q 10.92 1.43 9.57 -0.27 Z M 6.96 1.33 Q 8.3 2.88 9.6 4 Q 8.7 2.58 7.84 0.67 Z M 4.75 1.81 Q 5.65 3.4 6.6 4.6 Q 6.06 3.21 5.65 1.39 Z M 2.4 2.12 Q 2.96 3.62 3.6 4.8 Q 3.32 3.52 3.2 1.88 Z'},
      ]},
    {id: 'sparkle-eyes', slot: 'eyes', over: true, name: {en: 'Sparkle', 'zh-CN': '星光'},
      roles: {light: '#FFFFFF'},
      shapes: [
        {c: 'light', pupil: true, d: 'M 2.6 -5.6 L 3.13 -3.53 L 5.2 -3 L 3.13 -2.47 L 2.6 -0.4 L 2.07 -2.47 L 0 -3 L 2.07 -3.53 Z', braced: 'M 3.2 -7.2 L 3.91 -4.31 L 6.8 -3.6 L 3.91 -2.89 L 3.2 0 L 2.49 -2.89 L -0.4 -3.6 L 2.49 -4.31 Z'},
        {c: ['light', -.04], pupil: true, d: 'M -3.4 2.7 L -3.05 3.25 L -2.5 3.6 L -3.05 3.95 L -3.4 4.5 L -3.75 3.95 L -4.3 3.6 L -3.75 3.25 Z', braced: 'M -4.2 3 L -3.74 3.74 L -3 4.2 L -3.74 4.66 L -4.2 5.4 L -4.66 4.66 L -5.4 4.2 L -4.66 3.74 Z'},
      ]},
  );
}

// Things on the back follow it as it rises in the hunt, unless a shape says otherwise.
for (const item of ITEMS) {
  if (item.slot === 'back') item.shapes.forEach(s => { if (!s.braced) s.braced = bracedBody(s.d); });
}

const SLOTS = [
  {id: 'head', name: {en: 'Head', 'zh-CN': '头顶'}},
  {id: 'face', name: {en: 'Face', 'zh-CN': '脸边'}},
  {id: 'neck', name: {en: 'Neck', 'zh-CN': '脖子'}},
  {id: 'back', name: {en: 'Back', 'zh-CN': '背上'}},
  {id: 'tail', name: {en: 'Tail', 'zh-CN': '尾巴'}},
  {id: 'eyes', name: {en: 'Eyes', 'zh-CN': '眼睛'}},
];

const hex = c => c.length >= 7 ? c : '#000000';
function tone(color, t) {
  const h = color.replace('#', ''), a = h.length === 8 ? h.slice(6) : '';
  const n = i => parseInt(h.slice(i, i + 2), 16);
  const mix = v => Math.round(t >= 0 ? v + (255 - v) * t : v * (1 + t));
  return '#' + [0, 2, 4].map(i => mix(n(i)).toString(16).padStart(2, '0')).join('').toUpperCase() + a;
}

// A colour written in the item's roles: a role, or [role, tone].
const roleColor = (colors, c) => hex(Array.isArray(c) ? tone(colors[c[0]], c[1]) : colors[c]);
// A shape's fade and outline, in the worn colours; outlines grow with the size and can be turned off where worn.
function styled(out, s, colors, wear, size) {
  if (s.to) out.fadeTo = roleColor(colors, s.to);
  if (s.line && wear.lines !== false) { out.stroke = wear.lineColor || roleColor(colors, s.line); out.strokeWidth = F((s.lw ?? .8) * size); }
  return out;
}

// How a wear's size, tilt and nudge move the item's points: around its anchor, then along.
function mover(item, wear) {
  const size = wear.size ?? 1, dx = wear.dx ?? 0, dy = wear.dy ?? 0, tilt = (item.tilt ? wear.tilt ?? 0 : 0) * Math.PI / 180;
  const [ax, ay] = item.anchor || [0, 0];
  return (x, y) => {
    const ux = (x - ax) * size, uy = (y - ay) * size;
    return [ax + ux * Math.cos(tilt) - uy * Math.sin(tilt) + dx, ay + ux * Math.sin(tilt) + uy * Math.cos(tilt) + dy];
  };
}
// One worn item, as accessory shapes for the skin file. `wear` holds the item's colours and nudges.
function expand(item, wear) {
  const colors = {...item.roles, ...(wear.colors || {})};
  const move = mover(item, wear);
  const part = item.slot === 'back' ? 'body' : item.slot === 'tail' ? 'tail' : 'head';
  return item.shapes.map(s => {
    const out = styled({part, space: part, color: roleColor(colors, s.c), path: mapPath(s.d, move)}, s, colors, wear, wear.size ?? 1);
    // Tucked, the whole item sits behind the chin and the head hides it as the cat looks up.
    if (s.layer === 'back' || wear.tucked) out.layer = 'back';
    if (s.asleep) out.asleep = mapPath(s.asleep, move);
    if (s.braced) out.braced = mapPath(s.braced, move);
    if (s.dome) out.dome = movedDome(s.dome, move, wear.size ?? 1);
    if (part === 'tail') out.at = wear.at ?? item.at ?? 16;
    return out;
  });
}

// Neck things go under the head's front shapes but over its back shapes; hats go last so they sit on everything.
const ORDER = {back: 0, tail: 1, neck: 2, face: 3, head: 4};
const MAX_WORN = 8, MAX_SHAPES = 40, MAX_COLORWAYS = 6;
const builtIn = id => ITEMS.find(i => i.id === id) || null;

// The points of the shapes' paths, how far they reach, the depth of the head's curved front at a point (as cat.js
// has it), and how far a dome rises above its base there.
const points = d => { const v = d.split(/\s+/).filter(t => !/^[A-Za-z]$/.test(t)).map(Number), out = []; for (let i = 0; i + 1 < v.length; i += 2) out.push([v[i], v[i + 1]]); return out; };
function reach(shapes) {
  const p = shapes.flatMap(a => points(a.path)), xs = p.map(q => q[0]), ys = p.map(q => q[1]);
  return {x0: Math.min(...xs), x1: Math.max(...xs), y0: Math.min(...ys), y1: Math.max(...ys)};
}
const surfaceAt = (x, y) => 16 * Math.sqrt(Math.max(1 - (x / 32) ** 2 - (y / 30) ** 2, 0));
const riseAt = (d, x, y) => d.height * Math.sqrt(Math.max(1 - ((x - d.center[0]) / d.radius[0]) ** 2 - ((y - d.center[1]) / d.radius[1]) ** 2, 0));
// A face shape's own dome goes where the shape goes: bigger as it is worn bigger, its base as far in front of the face
// where it is worn as where it was drawn (further, worn bigger).
function movedDome(d, move, size) {
  const [x, y] = move(d.center[0], d.center[1]);
  const out = {center: [F(x), F(y)], radius: [F(d.radius[0] * size), F(d.radius[1] * size)], height: F(Math.min(d.height * size, 30))};
  if (d.base !== undefined) out.base = F(Math.min(Math.max(surfaceAt(x, y) + (d.base - surfaceAt(d.center[0], d.center[1])) * size, 0), 30));
  return out;
}

// A hat gets a dome worked out from where its shapes are, after the wearer's size, place and tilt: centred on them,
// a little wider than they reach, and higher for taller hats. "Flat" gives it no height, so the hat still tips up and
// down as one piece and its bands stay joined.
function domed(shapes, wear) {
  const {x0, x1, y0, y1} = reach(shapes), cx = (x0 + x1) / 2;
  const rx = Math.max(1, (x1 - x0) / 2 * 1.06), ry = Math.max(1, (y1 - y0) / 2 * 1.1);
  // It turns and tips as one piece, on a bit under half the depth of the forehead below its lowest middle point: deep
  // enough to stay on the head when the cat looks down, shallow enough not to lift off when it looks up.
  const dome = {center: [F(cx), F((y0 + y1) / 2)], radius: [F(rx), F(ry)],
    height: wear.flat ? 0 : F(Math.min(10, Math.max(3, ry * .4))), base: F(.45 * surfaceAt(cx, y1))};
  return shapes.map(a => ({...a, dome}));
}

// Face shapes marked lift stand off the face together, on one gentle dome over all of them that rests a little in front
// of the face, so they turn with the head as one piece. An arm (a glasses' arm, a mask's strap) joins that piece at one
// end and comes back to the face at the other: its own dome has no base, so it rises from the face itself, as high as
// the piece where they join and not at all at its tip. Other shapes lie on the face, and so do arms with nothing to
// join, unless they have a dome of their own.
function lifted(shapes, lifts) {
  const up = shapes.filter((_, i) => lifts[i] === true);
  if (!up.length) return shapes;
  const {x0, x1, y0, y1} = reach(up), cx = (x0 + x1) / 2, cy = (y0 + y1) / 2;
  const rx = Math.max(1, (x1 - x0) / 2 * 1.06), ry = Math.max(1, (y1 - y0) / 2 * 1.1, rx * .8);
  const dome = {center: [F(cx), F(cy)], radius: [F(rx), F(ry)], height: 8, base: F(.75 * surfaceAt(cx, cy))};
  return shapes.map((a, i) => lifts[i] === true ? {...a, dome} : lifts[i] === 'arm' ? {...a, dome: armDome(points(a.path), dome)} : a);
}
// Where an arm joins is its points nearest the piece's centre, its tip those furthest, each averaged across its width.
function armDome(pts, piece) {
  const far = p => Math.hypot(p[0] - piece.center[0], p[1] - piece.center[1]), ds = pts.map(far);
  const near = Math.min(...ds), most = Math.max(...ds);
  const mean = list => [0, 1].map(k => list.reduce((t, p) => t + p[k], 0) / list.length);
  const [ix, iy] = mean(pts.filter((_, i) => ds[i] <= near + 1.5)), [tx, ty] = mean(pts.filter((_, i) => ds[i] >= most - 1.5));
  // An ellipse centred where it joins with the tip on its edge: the shorter way gets some room so the arm's width fits.
  const dx = Math.abs(tx - ix), dy = Math.abs(ty - iy), wide = dx >= dy, minor = Math.max((wide ? dy : dx) * Math.SQRT2, 3);
  const major = Math.max(1, (wide ? dx : dy) / Math.sqrt(1 - ((wide ? dy : dx) / minor) ** 2));
  const height = Math.max(piece.base + riseAt(piece, ix, iy) - surfaceAt(ix, iy), 0);
  return {center: [F(ix), F(iy)], radius: wide ? [F(major), F(minor)] : [F(minor), F(major)], height: F(Math.min(height, 30))};
}

// An outfit is a list of worn things, each {item, colors, size, dx, dy, tilt, at, tucked, flat}. Each shape it puts
// on the cat says which one it came from, so the page can take it off again when the file is reopened.
function dress(outfit, find = builtIn) {
  return outfit.map((w, n) => [w, n, w && find(w.item)]).filter(([, , item]) => item && item.slot !== 'eyes')
    .sort(([, a, x], [, b, y]) => ORDER[x.slot] - ORDER[y.slot] || a - b)
    .flatMap(([w, n, item]) => {
      const shapes = expand(item, w);
      const worn = item.slot === 'head' ? domed(shapes, w) : item.slot === 'face' ? lifted(shapes, item.shapes.map(s => s.lift)) : shapes;
      return worn.map(a => ({...a, outfit: n}));
    });
}

// Eyes are not worn things on the head but the cat's own eyes swapped out: the last pair in the outfit becomes the skin's
// eye layers, in eye units (the right eye's centre at the origin, its iris about 9.7 by 9.1 in radius; the left eye is a
// mirror copy). Each layer says which worn thing it came from.
// Things worn `over` the eyes (lashes, a sparkle) keep the cat's own eyes under them and stack in the order worn, on
// top of the one full pair if one is worn.
function eyes(outfit, find = builtIn) {
  const kind = w => w && find(w.item)?.slot === 'eyes' ? (find(w.item).over ? 'over' : 'full') : null;
  const full = outfit.findLastIndex(w => kind(w) === 'full');
  const worn = [full, ...outfit.map((w, n) => kind(w) === 'over' ? n : -1)].filter(n => n >= 0);
  return worn.flatMap(n => {
    const w = outfit[n], item = find(w.item), colors = {...item.roles, ...(w.colors || {})};
    return item.shapes.map(s => {
      const out = styled({color: roleColor(colors, s.c), path: s.d}, s, colors, w, 1);
      if (s.pupil) out.followPupil = true;
      if (s.closed) out.closed = true;
      if (item.over) out.over = true;
      if (s.braced) out.braced = s.braced;
      out.outfit = n;
      return out;
    });
  });
}

const HEX = /^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$/;
const RANGES = {size: [.5, 1.6], dx: [-50, 50], dy: [-30, 30], tilt: [-45, 45], at: [6, 22]};
// Older files keep the outfit as an object keyed by slot (head, face-1 … face-3, neck, back, tail); it reads as a list
// in that order. Unknown items and repeats drop out, and at most eight stay.
function cleanOutfit(o, find = builtIn) {
  const out = [], seen = new Set();
  if (!o || typeof o !== 'object') return out;
  for (const w of Array.isArray(o) ? o : Object.values(o)) {
    const item = w && typeof w === 'object' && typeof w.item === 'string' && !seen.has(w.item) && find(w.item);
    if (!item || out.length === MAX_WORN) continue;
    seen.add(item.id ?? w.item);
    const clean = {item: w.item};
    for (const [key, [lo, hi]] of item.slot === 'eyes' ? [] : Object.entries(RANGES)) {
      if (typeof w[key] === 'number' && isFinite(w[key])) clean[key] = Math.min(hi, Math.max(lo, w[key]));
    }
    if (item.slot === 'neck' && w.tucked === true) clean.tucked = true;
    if (item.slot === 'head' && w.flat === true) clean.flat = true;
    if (w.lines === false && item.shapes.some(s => s.line)) clean.lines = false;
    if (typeof w.lineColor === 'string' && /^#[0-9A-Fa-f]{6}$/.test(w.lineColor) && item.shapes.some(s => s.line)) clean.lineColor = w.lineColor.toUpperCase();
    if (w.colors && typeof w.colors === 'object') {
      const colors = Object.fromEntries(Object.entries(w.colors).filter(([role, c]) => Object.hasOwn(item.roles, role) && typeof c === 'string' && HEX.test(c)));
      if (Object.keys(colors).length) clean.colors = colors;
    }
    out.push(clean);
  }
  return out;
}

// Checks an accessory item, from the gallery's data or an AI's reply, and returns it with its paths spaced the way
// the wardrobe moves them. Throws with what is wrong.
const ARITY = {M: 1, L: 1, Q: 2, C: 3, Z: 0};
const NUMBER = /^-?(\d+\.?\d*|\.\d+)$/;
function cleanPath(d, where) {
  const bad = () => new Error(`${where}: a path of absolute M, L, C, Q and Z commands with numbers, within ±200`);
  if (typeof d !== 'string' || d.length > 4000) throw bad();
  const tokens = d.match(/[A-Za-z]|-?(\d+\.?\d*|\.\d+)/g) || [];
  if (d.replace(/[A-Za-z]|-?(\d+\.?\d*|\.\d+)/g, '').replace(/[\s,]/g, '') || tokens[0] !== 'M') throw bad();
  for (let i = 0; i < tokens.length;) {
    const cmd = tokens[i++];
    if (!(cmd in ARITY)) throw bad();
    let n = 0;
    while (i < tokens.length && NUMBER.test(tokens[i])) { if (Math.abs(+tokens[i]) > 200) throw bad(); n++; i++; }
    if (ARITY[cmd] === 0 ? n : !n || n % (2 * ARITY[cmd])) throw bad();
  }
  return tokens.map(t => NUMBER.test(t) ? String(+t) : t).join(' ');
}
const ROLE = /^[a-z][a-z0-9]{0,15}$/, ID = /^[a-z0-9]+(-[a-z0-9]+)*$/;

// What's worn, as an item of its own: its colours, size, place, tilt and tuck drawn in, so worn plain it looks the
// same. `from` notes the gallery or built-in item it started as. A hat's flat dome is the one thing left behind.
function bake(item, wear, from) {
  const fixed = item.slot === 'eyes', move = fixed ? (x, y) => [x, y] : mover(item, wear), size = fixed ? 1 : wear.size ?? 1, out = {name: item.name};
  if (from) out.from = from;
  out.slot = item.slot;
  out.roles = {...item.roles, ...(wear.colors || {})};
  // An outline colour picked where it is worn becomes a role of its own.
  const pickedLine = wear.lineColor && wear.lines !== false && item.shapes.some(s => s.line);
  if (pickedLine) out.roles.line = wear.lineColor;
  // Worn in another palette, that palette leads and the item's own stays on the list as Original.
  if (item.colorways) {
    const same = colors => Object.keys(item.roles).every(k => colors[k] === out.roles[k]);
    const ways = [{name: {en: 'Original', 'zh-CN': '原色'}, colors: item.roles}, ...item.colorways].filter(w => !same(w.colors))
      .slice(0, MAX_COLORWAYS).map(w => ({name: w.name, colors: {...w.colors, ...(pickedLine ? {line: wear.lineColor} : {})}}));
    if (ways.length) out.colorways = ways;
  }
  if (item.over) out.over = true;
  if (item.anchor) out.anchor = [F(item.anchor[0] + (wear.dx ?? 0)), F(item.anchor[1] + (wear.dy ?? 0))];
  if (item.tilt !== undefined) out.tilt = item.tilt;
  if (item.slot === 'tail' && (wear.at ?? item.at) !== undefined) out.at = wear.at ?? item.at;
  out.shapes = item.shapes.map(s => {
    const shape = {c: s.c, d: mapPath(s.d, move)};
    if (s.layer === 'back' || wear.tucked) shape.layer = 'back';
    if (s.asleep) shape.asleep = mapPath(s.asleep, move);
    if (s.braced) shape.braced = mapPath(s.braced, move);
    if (s.lift) shape.lift = s.lift;
    if (s.dome) shape.dome = movedDome(s.dome, move, size);
    if (s.to) shape.to = s.to;
    if (s.line && wear.lines !== false) { shape.line = pickedLine ? 'line' : s.line; if (s.lw !== undefined || size !== 1) shape.lw = F((s.lw ?? .8) * size); }
    if (s.pupil) shape.pupil = true;
    if (s.closed) shape.closed = true;
    return shape;
  });
  return out;
}
function checkItem(raw) {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) throw new Error('an item is a JSON object');
  for (const key of Object.keys(raw)) {
    if (!['name', 'from', 'slot', 'roles', 'colorways', 'shapes', 'anchor', 'tilt', 'at', 'over'].includes(key)) throw new Error(`${key}: unknown key`);
  }
  const item = {};
  if ('name' in raw) {
    const ok = v => typeof v === 'string' && v.trim() && [...v].length <= 40;
    if (!(ok(raw.name) || raw.name && typeof raw.name === 'object' && Object.values(raw.name).length && Object.values(raw.name).every(ok))) {
      throw new Error('name: up to 40 characters');
    }
    item.name = raw.name;
  }
  if ('from' in raw) {
    if (typeof raw.from !== 'string' || !ID.test(raw.from) || raw.from.length > 40) throw new Error('from: the id of the item this was changed from');
    item.from = raw.from;
  }
  if (!SLOTS.some(s => s.id === raw.slot)) throw new Error(`slot: one of ${SLOTS.map(s => s.id).join(', ')}`);
  item.slot = raw.slot;
  const roles = raw.roles && typeof raw.roles === 'object' && !Array.isArray(raw.roles) ? Object.entries(raw.roles) : [];
  // Up to three colours, and an outline colour named line besides.
  const counted = roles.filter(([k]) => k !== 'line').length;
  if (counted < 1 || counted > 3 || !roles.every(([k, c]) => ROLE.test(k) && typeof c === 'string' && HEX.test(c))) {
    throw new Error('roles: 1 to 3 colours, each a lowercase name and a #RRGGBB colour, and an outline colour named line if wanted');
  }
  item.roles = Object.fromEntries(roles.map(([k, c]) => [k, c.toUpperCase()]));
  // Other palettes the maker chose: each gives every colour of the item, so picking one leaves nothing of the last.
  if ('colorways' in raw) {
    const list = raw.colorways, seen = [JSON.stringify(item.roles)];
    if (!Array.isArray(list) || list.length < 1 || list.length > MAX_COLORWAYS) throw new Error(`colorways: 1 to ${MAX_COLORWAYS}`);
    const named = v => typeof v === 'string' && v.trim() && [...v].length <= 20;
    item.colorways = list.map((w, i) => {
      const colors = w && w.colors && typeof w.colors === 'object' && !Array.isArray(w.colors) ? w.colors : {};
      const keys = Object.keys(colors);
      const ok = w && typeof w === 'object' && Object.keys(w).every(k => k === 'name' || k === 'colors') &&
        (named(w.name) || w.name && typeof w.name === 'object' && Object.values(w.name).length && Object.values(w.name).every(named)) &&
        keys.length === Object.keys(item.roles).length && keys.every(k => Object.hasOwn(item.roles, k) && typeof colors[k] === 'string' && HEX.test(colors[k]));
      if (!ok) throw new Error(`colorways[${i}]: {"name": up to 20 characters, "colors": a #RRGGBB colour for each of the roles}`);
      const way = {name: w.name, colors: Object.fromEntries(Object.keys(item.roles).map(k => [k, colors[k].toUpperCase()]))};
      if (seen.includes(JSON.stringify(way.colors))) throw new Error(`colorways[${i}]: the same colours as the roles or another colourway`);
      seen.push(JSON.stringify(way.colors));
      return way;
    });
  }
  const isEyes = item.slot === 'eyes', most = isEyes ? 32 : MAX_SHAPES;
  if (!Array.isArray(raw.shapes) || raw.shapes.length < 1 || raw.shapes.length > most) throw new Error(`shapes: 1 to ${most}`);
  // A colour, a fade's end or an outline: a role name, or [role, tone].
  const colorRef = (v, where) => {
    const [role, t = 0] = Array.isArray(v) ? v : [v];
    if (!Object.hasOwn(item.roles, role) || typeof t !== 'number' || !(Math.abs(t) <= 1) || Array.isArray(v) && v.length !== 2) {
      throw new Error(`${where}: the colour is a role name, or [role, tone] with tone from -1 to 1`);
    }
    return v;
  };
  const keys = isEyes ? ['c', 'd', 'to', 'line', 'lw', 'braced', 'pupil', 'closed'] : ['c', 'd', 'to', 'line', 'lw', 'layer', 'asleep', 'braced', 'lift', 'dome'];
  item.shapes = raw.shapes.map((s, i) => {
    const at = `shapes[${i}]`;
    if (!s || typeof s !== 'object') throw new Error(`${at}: an object`);
    for (const key of Object.keys(s)) {
      if (!keys.includes(key)) throw new Error(`${at}.${key}: ${['pupil', 'closed'].includes(key) ? 'eyes items only' : isEyes && ['layer', 'asleep', 'lift', 'dome'].includes(key) ? 'not for eyes' : 'unknown key'}`);
    }
    const shape = {c: colorRef(s.c, `${at}.c`), d: cleanPath(s.d, `${at}.d`)};
    if ('to' in s) shape.to = colorRef(s.to, `${at}.to`);
    if ('line' in s) shape.line = colorRef(s.line, `${at}.line`);
    if ('lw' in s) {
      if (!('line' in s) || typeof s.lw !== 'number' || s.lw < .2 || s.lw > 3) throw new Error(`${at}.lw: an outline's width, .2 to 3`);
      shape.lw = s.lw;
    }
    for (const flag of ['pupil', 'closed']) {
      if (flag in s) { if (typeof s[flag] !== 'boolean') throw new Error(`${at}.${flag}: true or false`); if (s[flag]) shape[flag] = true; }
    }
    if ('layer' in s) { if (s.layer !== 'back') throw new Error(`${at}.layer: only "back"`); shape.layer = 'back'; }
    if ('asleep' in s) shape.asleep = cleanPath(s.asleep, `${at}.asleep`);
    if ('braced' in s) shape.braced = cleanPath(s.braced, `${at}.braced`);
    else if (item.slot === 'back') shape.braced = bracedBody(shape.d);
    if ('lift' in s) {
      if (item.slot !== 'face' || ![true, false, 'arm'].includes(s.lift)) throw new Error(`${at}.lift: true, false or "arm", face items only`);
      if (s.lift) shape.lift = s.lift;
    }
    if ('dome' in s) {
      const d = s.dome, pair = (v, lo, hi) => Array.isArray(v) && v.length === 2 && v.every(n => typeof n === 'number' && n >= lo && n <= hi);
      const deep = v => typeof v === 'number' && v >= 0 && v <= 30;
      if (item.slot !== 'face' || s.lift || !d || typeof d !== 'object' || Object.keys(d).some(k => !['center', 'radius', 'height', 'base'].includes(k)) ||
          !pair(d.center, -200, 200) || !pair(d.radius, 1, 200) || !deep(d.height) || 'base' in d && !deep(d.base)) {
        throw new Error(`${at}.dome: {"center": [x, y], "radius": [rx, ry], "height": h, "base": b}, radii at least 1, height and base 0 to 30 (base may be left out); face items only, not with lift`);
      }
      shape.dome = {center: d.center, radius: d.radius, height: d.height, ...('base' in d ? {base: d.base} : {})};
    }
    return shape;
  });
  for (const key of ['anchor', 'tilt', 'at']) if (isEyes && key in raw) throw new Error(`${key}: eyes sit where the eyes are, as they are`);
  if ('over' in raw) {
    if (!isEyes || typeof raw.over !== 'boolean') throw new Error('over: true or false, eyes items only');
    if (raw.over) item.over = true;
  }
  if ('anchor' in raw) {
    if (!Array.isArray(raw.anchor) || raw.anchor.length !== 2 || !raw.anchor.every(v => typeof v === 'number' && Math.abs(v) <= 200)) {
      throw new Error('anchor: [x, y], within ±200');
    }
    item.anchor = raw.anchor;
  }
  if ('tilt' in raw) { if (typeof raw.tilt !== 'boolean') throw new Error('tilt: true or false'); item.tilt = raw.tilt; }
  if ('at' in raw) {
    const [lo, hi] = RANGES.at;
    if (item.slot !== 'tail' || typeof raw.at !== 'number' || raw.at < lo || raw.at > hi) throw new Error(`at: tail items only, ${lo} to ${hi}`);
    item.at = raw.at;
  }
  return item;
}

return {ITEMS, SLOTS, MAX_WORN, MAX_SHAPES, RANGES, checkItem, cleanOutfit, dress, eyes, bake, tone};
})();
