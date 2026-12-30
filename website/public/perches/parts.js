// The Perches page's parts: six boards, the cups they hang by and the cords between, in cat units with y down. A shape's
// colour is a role of its part, optionally toned: ['main', .2] is main mixed 20% toward white, -.2 toward black. Put
// together they are baked into plain shapes, back to front, which is all a .meltyperch file holds.
const Perches = (() => {
const F = v => +v.toFixed(2), X0 = -54, X1 = 152, Y0 = 72, Y1 = 106;
const box = (x0, y0, x1, y1, r, s = r) => `M ${F(x0 + r)} ${F(y0)} L ${F(x1 - r)} ${F(y0)} Q ${F(x1)} ${F(y0)} ${F(x1)} ${F(y0 + r)} L ${F(x1)} ${F(y1 - s)} Q ${F(x1)} ${F(y1)} ${F(x1 - s)} ${F(y1)} L ${F(x0 + s)} ${F(y1)} Q ${F(x0)} ${F(y1)} ${F(x0)} ${F(y1 - s)} L ${F(x0)} ${F(y0 + r)} Q ${F(x0)} ${F(y0)} ${F(x0 + r)} ${F(y0)} Z`;
const lid = (x0, y0, x1, r, h = 5) => `M ${F(x0 + r)} ${F(y0)} L ${F(x1 - r)} ${F(y0)} Q ${F(x1)} ${F(y0)} ${F(x1)} ${F(Math.min(y0 + r, y0 + h))} L ${F(x1)} ${F(y0 + h)} L ${F(x0)} ${F(y0 + h)} L ${F(x0)} ${F(Math.min(y0 + r, y0 + h))} Q ${F(x0)} ${F(y0)} ${F(x0 + r)} ${F(y0)} Z`;
const vein = (x0, x1, y, w = 1) => { const k = (x1 - x0) / 3; return `M ${x0} ${F(y)} C ${F(x0 + k)} ${F(y - 1.8)} ${F(x0 + 2 * k)} ${F(y + 1.8)} ${x1} ${F(y)} C ${F(x0 + 2 * k)} ${F(y + 1.8 + w)} ${F(x0 + k)} ${F(y - 1.8 + w)} ${x0} ${F(y)} Z`; };
const dash = (x0, x1, y, w = 1.4) => box(x0, y - w / 2, x1, y + w / 2, w / 2);
const oval = (cx, cy, rx, ry, turn) => {
  const k = .5523, c = Math.cos(turn), n = Math.sin(turn), p = (x, y) => `${F(cx + x * rx * c - y * ry * n)} ${F(cy + x * rx * n + y * ry * c)}`;
  return `M ${p(1, 0)} C ${p(1, k)} ${p(k, 1)} ${p(0, 1)} C ${p(-k, 1)} ${p(-1, k)} ${p(-1, 0)} C ${p(-1, -k)} ${p(-k, -1)} ${p(0, -1)} C ${p(k, -1)} ${p(1, -k)} ${p(1, 0)} Z`;
};
const hoop = (cx, cy, rx, ry, turn, w) => oval(cx, cy, rx, ry, turn) + ' ' + oval(cx, cy, rx - w, ry - w, turn);
const board = (main, top) => [{c: main, d: box(X0, Y0, X1, Y1, 6), line: 'line', lw: 1}, {c: [main, top], d: lid(X0 + .5, Y0 + .5, X1 - .5, 5.5)}];
const grain = (c, y0 = 85.6, y1 = 95.8) => ({c, d: [vein(-42, 28, y0), vein(-30, 58, y1), vein(82, 128, y1 + 1.5)].join(' ')});

// Each turn of the rope runs down the front, and at the fold turns the other way across the top.
const rope = [
  {c: 'wood', d: 'M -48 73.5 L 146 73.5 Q 152 73.5 152 79.5 L 152 98.5 Q 152 104.5 146 104.5 L -48 104.5 Q -54 104.5 -54 98.5 L -54 79.5 Q -54 73.5 -48 73.5 Z', line: 'line', lw: 1},
  {c: ['wood', .35], d: 'M -48 74 L 146 74 Q 151.5 74 151.5 79 L 151.5 79 L -53.5 79 L -53.5 79 Q -53.5 74 -48 74 Z'},
  {c: 'rope', d: 'M -30.22 75.2 Q -29.9 71.6 -27.24 71.6 Q -25.59 71.6 -24.48 72.6 Q -21.72 70.6 -18.97 72.6 Q -16.21 70.6 -13.45 72.6 Q -10.69 70.6 -7.93 72.6 Q -5.17 70.6 -2.41 72.6 Q 0.34 70.6 3.1 72.6 Q 5.86 70.6 8.62 72.6 Q 11.38 70.6 14.14 72.6 Q 16.9 70.6 19.66 72.6 Q 22.41 70.6 25.17 72.6 Q 27.93 70.6 30.69 72.6 Q 33.45 70.6 36.21 72.6 Q 38.97 70.6 41.72 72.6 Q 44.48 70.6 47.24 72.6 Q 50 70.6 52.76 72.6 Q 55.52 70.6 58.28 72.6 Q 61.03 70.6 63.79 72.6 Q 66.55 70.6 69.31 72.6 Q 72.07 70.6 74.83 72.6 Q 77.59 70.6 80.34 72.6 Q 83.1 70.6 85.86 72.6 Q 88.62 70.6 91.38 72.6 Q 94.14 70.6 96.9 72.6 Q 99.66 70.6 102.41 72.6 Q 105.17 70.6 107.93 72.6 Q 110.69 70.6 113.45 72.6 Q 116.21 70.6 118.97 72.6 Q 121.72 70.6 124.48 72.6 Q 125.59 71.6 127.24 71.6 Q 129.9 71.6 129.78 75.2 L 129.55 78 L 127.06 103 Q 126.8 106.6 124.04 106.6 Q 122.39 106.6 121.28 105.6 Q 118.52 107.6 115.77 105.6 Q 113.01 107.6 110.25 105.6 Q 107.49 107.6 104.73 105.6 Q 101.97 107.6 99.21 105.6 Q 96.46 107.6 93.7 105.6 Q 90.94 107.6 88.18 105.6 Q 85.42 107.6 82.66 105.6 Q 79.9 107.6 77.14 105.6 Q 74.39 107.6 71.63 105.6 Q 68.87 107.6 66.11 105.6 Q 63.35 107.6 60.59 105.6 Q 57.83 107.6 55.08 105.6 Q 52.32 107.6 49.56 105.6 Q 46.8 107.6 44.04 105.6 Q 41.28 107.6 38.52 105.6 Q 35.77 107.6 33.01 105.6 Q 30.25 107.6 27.49 105.6 Q 24.73 107.6 21.97 105.6 Q 19.21 107.6 16.46 105.6 Q 13.7 107.6 10.94 105.6 Q 8.18 107.6 5.42 105.6 Q 2.66 107.6 -0.1 105.6 Q -2.86 107.6 -5.61 105.6 Q -8.37 107.6 -11.13 105.6 Q -13.89 107.6 -16.65 105.6 Q -19.41 107.6 -22.17 105.6 Q -24.92 107.6 -27.68 105.6 Q -28.79 106.6 -30.44 106.6 Q -33.2 106.6 -32.94 103 L -30.45 78 Z', line: ['line', -.1], lw: 1},
  {c: ['rope', .5], d: 'M -29.76 75.7 Q -29.4 72.1 -27.24 72.1 Q -25.59 72.1 -24.48 73.1 Q -21.72 71.1 -18.97 73.1 Q -16.21 71.1 -13.45 73.1 Q -10.69 71.1 -7.93 73.1 Q -5.17 71.1 -2.41 73.1 Q 0.34 71.1 3.1 73.1 Q 5.86 71.1 8.62 73.1 Q 11.38 71.1 14.14 73.1 Q 16.9 71.1 19.66 73.1 Q 22.41 71.1 25.17 73.1 Q 27.93 71.1 30.69 73.1 Q 33.45 71.1 36.21 73.1 Q 38.97 71.1 41.72 73.1 Q 44.48 71.1 47.24 73.1 Q 50 71.1 52.76 73.1 Q 55.52 71.1 58.28 73.1 Q 61.03 71.1 63.79 73.1 Q 66.55 71.1 69.31 73.1 Q 72.07 71.1 74.83 73.1 Q 77.59 71.1 80.34 73.1 Q 83.1 71.1 85.86 73.1 Q 88.62 71.1 91.38 73.1 Q 94.14 71.1 96.9 73.1 Q 99.66 71.1 102.41 73.1 Q 105.17 71.1 107.93 73.1 Q 110.69 71.1 113.45 73.1 Q 116.21 71.1 118.97 73.1 Q 121.72 71.1 124.48 73.1 Q 125.59 72.1 127.24 72.1 Q 129.4 72.1 129.24 75.7 L 129.05 78 L -29.95 78 Z'},
  {c: ['rope', -.22], d: 'M -25.43 78 L -24.43 78 L -27.15 105.3 L -28.15 105.3 Z M -19.92 78 L -18.92 78 L -21.64 105.3 L -22.64 105.3 Z M -14.4 78 L -13.4 78 L -16.12 105.3 L -17.12 105.3 Z M -8.88 78 L -7.88 78 L -10.6 105.3 L -11.6 105.3 Z M -3.36 78 L -2.36 78 L -5.08 105.3 L -6.08 105.3 Z M 2.15 78 L 3.15 78 L 0.43 105.3 L -0.57 105.3 Z M 7.67 78 L 8.67 78 L 5.95 105.3 L 4.95 105.3 Z M 13.19 78 L 14.19 78 L 11.47 105.3 L 10.47 105.3 Z M 18.71 78 L 19.71 78 L 16.99 105.3 L 15.99 105.3 Z M 24.22 78 L 25.22 78 L 22.5 105.3 L 21.5 105.3 Z M 29.74 78 L 30.74 78 L 28.02 105.3 L 27.02 105.3 Z M 35.26 78 L 36.26 78 L 33.54 105.3 L 32.54 105.3 Z M 40.77 78 L 41.77 78 L 39.05 105.3 L 38.05 105.3 Z M 46.29 78 L 47.29 78 L 44.57 105.3 L 43.57 105.3 Z M 51.81 78 L 52.81 78 L 50.09 105.3 L 49.09 105.3 Z M 57.33 78 L 58.33 78 L 55.61 105.3 L 54.61 105.3 Z M 62.84 78 L 63.84 78 L 61.12 105.3 L 60.12 105.3 Z M 68.36 78 L 69.36 78 L 66.64 105.3 L 65.64 105.3 Z M 73.88 78 L 74.88 78 L 72.16 105.3 L 71.16 105.3 Z M 79.39 78 L 80.39 78 L 77.67 105.3 L 76.67 105.3 Z M 84.91 78 L 85.91 78 L 83.19 105.3 L 82.19 105.3 Z M 90.43 78 L 91.43 78 L 88.71 105.3 L 87.71 105.3 Z M 95.95 78 L 96.95 78 L 94.23 105.3 L 93.23 105.3 Z M 101.46 78 L 102.46 78 L 99.74 105.3 L 98.74 105.3 Z M 106.98 78 L 107.98 78 L 105.26 105.3 L 104.26 105.3 Z M 112.5 78 L 113.5 78 L 110.78 105.3 L 109.78 105.3 Z M 118.02 78 L 119.02 78 L 116.3 105.3 L 115.3 105.3 Z M 123.53 78 L 124.53 78 L 121.81 105.3 L 120.81 105.3 Z'},
  {c: ['rope', -.08], d: 'M -25.01 72.9 L -24.01 72.9 L -24.43 78 L -25.43 78 Z M -19.49 72.9 L -18.49 72.9 L -18.92 78 L -19.92 78 Z M -13.97 72.9 L -12.97 72.9 L -13.4 78 L -14.4 78 Z M -8.46 72.9 L -7.46 72.9 L -7.88 78 L -8.88 78 Z M -2.94 72.9 L -1.94 72.9 L -2.36 78 L -3.36 78 Z M 2.58 72.9 L 3.58 72.9 L 3.15 78 L 2.15 78 Z M 8.1 72.9 L 9.1 72.9 L 8.67 78 L 7.67 78 Z M 13.61 72.9 L 14.61 72.9 L 14.19 78 L 13.19 78 Z M 19.13 72.9 L 20.13 72.9 L 19.71 78 L 18.71 78 Z M 24.65 72.9 L 25.65 72.9 L 25.22 78 L 24.22 78 Z M 30.16 72.9 L 31.16 72.9 L 30.74 78 L 29.74 78 Z M 35.68 72.9 L 36.68 72.9 L 36.26 78 L 35.26 78 Z M 41.2 72.9 L 42.2 72.9 L 41.77 78 L 40.77 78 Z M 46.72 72.9 L 47.72 72.9 L 47.29 78 L 46.29 78 Z M 52.23 72.9 L 53.23 72.9 L 52.81 78 L 51.81 78 Z M 57.75 72.9 L 58.75 72.9 L 58.33 78 L 57.33 78 Z M 63.27 72.9 L 64.27 72.9 L 63.84 78 L 62.84 78 Z M 68.79 72.9 L 69.79 72.9 L 69.36 78 L 68.36 78 Z M 74.3 72.9 L 75.3 72.9 L 74.88 78 L 73.88 78 Z M 79.82 72.9 L 80.82 72.9 L 80.39 78 L 79.39 78 Z M 85.34 72.9 L 86.34 72.9 L 85.91 78 L 84.91 78 Z M 90.85 72.9 L 91.85 72.9 L 91.43 78 L 90.43 78 Z M 96.37 72.9 L 97.37 72.9 L 96.95 78 L 95.95 78 Z M 101.89 72.9 L 102.89 72.9 L 102.46 78 L 101.46 78 Z M 107.41 72.9 L 108.41 72.9 L 107.98 78 L 106.98 78 Z M 112.92 72.9 L 113.92 72.9 L 113.5 78 L 112.5 78 Z M 118.44 72.9 L 119.44 72.9 L 119.02 78 L 118.02 78 Z M 123.96 72.9 L 124.96 72.9 L 124.53 78 L 123.53 78 Z'},
];

const leaf = (x, y, a, n) => { const c = Math.cos(a), s = Math.sin(a), p = (u, v) => `${F(x + u * c - v * s)} ${F(y + u * s + v * c)}`; return {blade: `M ${p(0, 0)} C ${p(n * .25, -n * .42)} ${p(n * .7, -n * .36)} ${p(n, 0)} C ${p(n * .7, n * .36)} ${p(n * .25, n * .42)} ${p(0, 0)} Z`, rib: `M ${p(0, -.35)} L ${p(n * .74, 0)} L ${p(0, .35)} Z`}; };
const sprig = list => ({c: 'leaf', d: list.map(l => l.blade).join(' '), line: ['leaf', -.35], lw: .7});
const bark = (...marks) => [{c: ['bark', -.24], d: [...marks, [28, 54, 96.2], [82, 94, 96.6], [106, 128, 95.2]].map(m => dash(...m)).join(' ')}];
const wave = (y, close) => `M -53.5 ${y} C -46 ${y - 2.5} -34 ${y + 2} -18 ${y + .5} C 0 ${y - 1.5} 10 ${y - 3} 28 ${y} C 46 ${y + 2.5} 60 ${y + 1} 78 ${y - 1.5} C 98 ${y - 3} 116 ${y + 2} 151.5 ${y - 1} ${close}`;
const boards = [
  {id: 'maple', name: {en: 'Maple', 'zh-CN': '浅枫木'}, roles: {main: '#EAD7B7', line: '#AE9369'}, shapes: [...board('main', .5), grain(['main', -.13])]},
  {id: 'honey', name: {en: 'Honey Wood', 'zh-CN': '原木'}, roles: {main: '#DDA96F', line: '#9A6E44'}, shapes: [...board('main', .35), grain(['main', -.16])]},
  {id: 'dipped', name: {en: 'Dipped', 'zh-CN': '蘸色'}, roles: {main: '#EAD7B7', dip: '#7F9E8D', line: '#93856A'}, shapes: [...board('main', .5), grain(['main', -.13]),
    {c: 'dip', d: 'M -48 72.5 L -8 72.5 L -17 105.5 L -48 105.5 Q -53.5 105.5 -53.5 100 L -53.5 78 Q -53.5 72.5 -48 72.5 Z'}, {c: ['dip', .25], d: 'M -48 72.5 L -8 72.5 L -9.3 77.5 L -53.5 77.5 Q -53.5 72.5 -48 72.5 Z'},
    {c: 'dip', d: 'M 136 72.5 L 146 72.5 Q 151.5 72.5 151.5 78 L 151.5 100 Q 151.5 105.5 146 105.5 L 127 105.5 Z'}, {c: ['dip', .25], d: 'M 136 72.5 L 146 72.5 Q 151.5 72.5 151.5 77.5 L 134.7 77.5 Z'}]},
  {id: 'branch', name: {en: 'Branch', 'zh-CN': '树枝'}, roles: {bark: '#A87B56', line: '#6E4A30'}, shapes: [...board('bark', .22), ...bark([-28, -21, 86], [-49, -43, 96.6], [6, 20, 85], [2, 14, 96.4])]},
  {id: 'sisal', name: {en: 'Sisal', 'zh-CN': '麻绳'}, roles: {rope: '#DCCBA6', wood: '#DDA96F', line: '#8F7347'}, shapes: rope},
  {id: 'bark', name: {en: 'Live Edge', 'zh-CN': '树皮'}, roles: {wood: '#EFD6AC', bark: '#A87B56', line: '#7A5538'}, shapes: [...board('wood', .4), grain(['wood', -.17], 82.8, 91.4),
    {c: 'bark', d: wave(98.5, 'L 151.5 100 Q 151.5 105.5 146 105.5 L -48 105.5 Q -53.5 105.5 -53.5 100 Z'), line: 'line', lw: .8}]},
];

// A cup is a plain disc drawn round 0,0 and used twice. A cord runs straight down from behind it, from 0,0, to the
// board's top edge at 0,96, leaned inwards when drawn. Its wrap is how it holds the board: drawn over the front, from the
// top edge at 0,0 down to 34. The right-hand side is the left one mirrored.
const disc = (r, cx = 0, cy = 0) => oval(cx, cy, r, r, 0);
const petal = a => oval(8.2 * Math.cos(a), 8.2 * Math.sin(a), 6.2, 4.6, a);
// Flat, not a ball: a thin pale rim and the slanting shine of a pane of glass, and nothing raised in the middle.
const shine = 'M -8.6 3.4 L 3.4 -8.6 L 6.4 -7.4 L -7.4 6.4 Z M -5.4 8.2 L 8.2 -5.4 L 8.9 -4 L -4 8.9 Z';
const tinted = (id, en, zh, main, line) => ({id, name: {en, 'zh-CN': zh}, roles: {main, line}, shapes: [{c: ['main', .45], d: disc(14), line: 'line', lw: 1.2}, {c: 'main', d: disc(11.4)}, {c: ['main', .5], d: shine}]});
const paw = (id, en, zh, fur, pad, line) => ({id, name: {en, 'zh-CN': zh}, roles: {fur, pad, line}, shapes: [{c: 'fur', d: disc(14), line: 'line', lw: 1.1},
  {c: 'pad', d: 'M 0 .2 C 3 .2 4.6 2.4 5.8 4.8 C 7.2 7.6 5 9.8 2.6 9 C .9 8.4 -.9 8.4 -2.6 9 C -5 9.8 -7.2 7.6 -5.8 4.8 C -4.6 2.4 -3 .2 0 .2 Z'},
  {c: 'pad', d: [oval(-7.6, -1.3, 2.1, 2.9, -.35), oval(-2.9, -6, 2.2, 3, -.1), oval(2.9, -6, 2.2, 3, .1), oval(7.6, -1.3, 2.1, 2.9, .35)].join(' ')}]});
// Threads of a ball of yarn, in a frame turned by t: one lot right across the lower half, the other up from it.
const thread = (t, x0, y0, cx, cy, x1, y1, w = 1) => { const p = (x, y) => `${F(x * Math.cos(t) - y * Math.sin(t))} ${F(x * Math.sin(t) + y * Math.cos(t))}`; return `M ${p(x0, y0)} Q ${p(cx, cy)} ${p(x1, y1)} L ${p(x1 + w * .5, y1 + w * .5)} Q ${p(cx + w * .7, cy + w)} ${p(x0 + w * .5, y0 + w * .5)} Z`; };
const yarn = (id, en, zh, main, line) => ({id, name: {en, 'zh-CN': zh}, roles: {main, line}, shapes: [{c: 'main', d: disc(13.6), line: 'line', lw: 1.1},
  {c: ['main', -.24], d: [-1.6, 2, 5.4, 8.6].map(y => { const x = Math.sqrt(12.6 * 12.6 - y * y); return thread(-.6, -x, y, 0, y + 3.4, x, y); }).join(' ')},
  {c: ['main', .32], d: [-6.6, -2.4, 1.8, 6].map(x => thread(-.6, x, -1.4, x - 3, -6, x * .8, -Math.sqrt(12.4 * 12.4 - x * x * .64))).join(' ')}]});
const cups = [
  tinted('clear', 'Clear', '透明', '#D9E4E9', '#8FA2AD'), tinted('sage', 'Sage', '灰绿', '#8FB09F', '#5F7F6E'), tinted('pink', 'Pink', '粉色', '#F0B3B0', '#B9756F'), tinted('butter', 'Butter', '奶黄', '#F1D583', '#AE8C39'),
  paw('paw', 'Paw', '猫爪', '#FAEBE1', '#E39A95', '#B98A80'), paw('pawGreen', 'Green paw', '绿猫爪', '#F7F1E3', '#7F9E8D', '#7F9184'),
  yarn('yarn', 'Rope ball', '麻线球', '#DCCBA6', '#8F7347'),
  {id: 'slice', name: {en: 'Wood slice', 'zh-CN': '木片'}, roles: {bark: '#A87B56', wood: '#EFD6AC', line: '#6E4A30'}, shapes: [{c: 'bark', d: oval(0, 0, 14.2, 13.5, .3), line: 'line', lw: 1}, {c: 'wood', d: oval(.2, 0, 11.5, 10.8, .3)},
    {c: ['wood', -.24], d: hoop(.5, .2, 7.9, 7.3, .3, .9)}, {c: ['wood', -.24], d: hoop(.9, .5, 4, 3.6, .3, .9)}]},
  tinted('brass', 'Brass', '黄铜', '#D3AE5F', '#8A6A2E'),
  {id: 'daisy', name: {en: 'Daisy', 'zh-CN': '小花'}, roles: {petal: '#FFF9EE', heart: '#F2C14E', line: '#B9A273'}, shapes: [...[0, 1, 2, 3, 4, 5, 6].map(i => ({c: 'petal', d: petal(i * Math.PI * 2 / 7 - Math.PI / 2), line: 'line', lw: .8})), {c: 'heart', d: disc(5), line: ['heart', -.3], lw: .8}]},
];

const slants = (x, y0, y1, step, rise, t = .9) => { const d = []; for (let y = y0; y + rise + t <= y1; y += step) d.push(`M ${-x} ${F(y + rise)} L ${x} ${F(y)} L ${x} ${F(y + t)} L ${-x} ${F(y + rise + t)} Z`); return d.join(' '); };
const stemAt = y => 2.6 * Math.sin(y / 106 * Math.PI * 4);
const stem = (y0, y1, w = .9) => { const a = [], b = []; for (let y = y0; y <= y1; y += 3) { a.push(`${F(stemAt(y) - w)} ${F(y)}`); b.unshift(`${F(stemAt(y) + w)} ${F(y)}`); } return `M ${[...a, ...b].join(' L ')} Z`; };
const leaves = list => [{c: 'leaf', d: list.map(l => l.blade).join(' '), line: 'line', lw: .7}, {c: ['leaf', -.25], d: list.map(l => l.rib).join(' ')}];
const strand = (w, more = []) => [{c: 'main', d: box(-w, 0, w, 107, .1), line: 'line', lw: .8}, ...more];
const band = (x, w) => ({c: 'main', d: box(x - w, -1, x + w, 35, 1.8), line: 'line', lw: .8});
const over = (x, w) => ({c: ['main', .3], d: box(x - w + .4, -.6, x + w - .4, 4.6, .6)});
const twist = (x, w) => { const d = []; for (let y = 7; y < 31; y += 5.4) d.push(`M ${F(x - w)} ${F(y + 2.6)} L ${F(x + w)} ${F(y)} L ${F(x + w)} ${F(y + .9)} L ${F(x - w)} ${F(y + 3.5)} Z`); return d.join(' '); };
// Points along joined cubic curves, each with the way it runs there.
const along = (curves, n = 12) => curves.flatMap(([p0, p1, p2, p3], c) => Array.from({length: n + (c === curves.length - 1)}, (_, i) => {
  const t = i / n, u = 1 - t, at = k => u * u * u * p0[k] + 3 * u * u * t * p1[k] + 3 * u * t * t * p2[k] + t * t * t * p3[k], to = k => u * u * (p1[k] - p0[k]) + 2 * u * t * (p2[k] - p1[k]) + t * t * (p3[k] - p2[k]);
  return {x: at(0), y: at(1), a: Math.atan2(to(1), to(0))};
}));
// A stem as a closed ribbon with round ends, thinning from w0 to w1.
const tube = (pts, w0, w1 = w0) => {
  const side = q => pts.map((p, i) => { const w = w0 + (w1 - w0) * i / (pts.length - 1), a = p.a + q * Math.PI / 2; return [p.x + w * Math.cos(a), p.y + w * Math.sin(a)]; });
  const cap = (p, a, w) => [-1, 0, 1].map(k => [p.x + w * Math.cos(a + k * .8), p.y + w * Math.sin(a + k * .8)]), first = pts[0], last = pts[pts.length - 1];
  return `M ${[...side(-1), ...cap(last, last.a, w1), ...side(1).reverse(), ...cap(first, first.a + Math.PI, w0)].map(p => p.map(F).join(' ')).join(' L ')} Z`;
};
// A vine winds round the board: each turn comes over the top edge, slants down the front and goes under. The first turn is
// the hanging stem itself, and the last runs on past the lower edge as the loose end.
const vine = (id, zh, dx, starts, sprouts) => {
  const turns = starts.map((x, i) => along([...(i ? [[[x, -.4], [x + dx * .2, 10], [x + dx * .7, 23], [x + dx, 34.8]]] : [[[-2.5, -7], [-2.4, 6], [dx * .45 - 1, 20], [dx, 34.8]]]),
    ...(i === starts.length - 1 ? [[[x + dx, 34.8], [x + dx + 1.8, 38.6], [x + dx - .6, 42], [x + dx + 2.4, 47.5]]] : [])]));
  const wide = i => 1.55 - i * .12, sprout = ([i, t, side, n, open = 1]) => { const p = turns[i][Math.round(t * (turns[i].length - 1))]; return leaf(p.x, p.y, p.a + side * open, n); };
  return {id, name: {en: 'Vine', 'zh-CN': zh}, roles: {leaf: '#86A96C', stem: '#86975A', line: '#4F6A3A'},
    shapes: [{c: 'stem', d: stem(0, 100, 1.45), line: 'line', lw: .6}, ...leaves([[18, -1, 10], [30, 1, 11], [43, -1, 11], [55, 1, 10], [68, -1, 11], [80, 1, 11]].map(([y, side, n]) => leaf(stemAt(y), y, side > 0 ? .5 : Math.PI - .5, n)))],
    wrap: [...turns.map((t, i) => ({c: 'stem', d: tube(t, wide(i), i === turns.length - 1 ? .5 : wide(i)), line: 'line', lw: .6})), ...sprouts.flatMap(l => leaves([sprout(l)]))]};
};
const wool = (id, en, zh, main, line) => ({id, name: {en, 'zh-CN': zh}, roles: {main, line}, shapes: strand(1.3), wrap: [band(-3.4, 1.6), band(0, 1.6), band(3.4, 1.6)]});
const cords = [
  {id: 'wire', name: {en: 'Wire', 'zh-CN': '钢丝'}, roles: {main: '#8B8F98'}, shapes: [{c: 'main', d: 'M -.9 0 L .9 0 L .9 90.6 L -.9 90.6 Z'}],
    wrap: [{c: 'main', d: hoop(0, -3.1, 3.2, 3.2, 0, 1.3)}, {c: 'main', d: box(-3.6, -.9, 3.6, 1.4, .8), line: ['main', -.3], lw: .6}]},
  {id: 'jute', name: {en: 'Jute', 'zh-CN': '麻绳'}, roles: {main: '#D3B98B', line: '#8F7347'}, shapes: strand(2, [{c: ['main', -.2], d: slants(1.9, 1, 106, 5.4, 2.6)}]),
    wrap: [band(-2.7, 2.6), band(2.7, 2.6), over(-2.7, 2.6), over(2.7, 2.6), {c: ['main', -.2], d: twist(-2.7, 2.3) + ' ' + twist(2.7, 2.3)}, {c: ['main', .12], d: oval(0, -1.6, 5, 3.8, 0), line: 'line', lw: .8}, {c: ['main', -.2], d: 'M -3.4 .4 L 2.4 -4.4 L 3.2 -3.8 L -2.6 1 Z'}]},
  {id: 'cotton', name: {en: 'Cotton', 'zh-CN': '棉绳'}, roles: {main: '#F8F3E8', line: '#A99D88'}, shapes: strand(1.8), wrap: [band(0, 2.2), {c: 'main', d: oval(0, -1.4, 3.9, 3.3, 0), line: 'line', lw: .8}]},
  {id: 'leather', name: {en: 'Leather', 'zh-CN': '皮带'}, roles: {main: '#96633F', brass: '#D9B768', line: '#5E3B24'}, shapes: strand(2.4), wrap: [band(0, 3.2), over(0, 3.2), {c: 'brass', d: disc(1.8, 0, 10.5), line: 'line', lw: .6}]},
  vine('vine', '藤蔓', 13, [0, 23], [[0, 0, 1, 10, .9], [0, .04, -1, 9, .9], [0, .5, 1, 9], [0, .86, -1, 8], [1, .06, -1, 9, 1.1], [1, .3, -1, 10, .9], [1, .6, 1, 8, 1], [1, .8, -1, 8, .9], [1, 1, 1, 9, .1]]),
  wool('yarn', 'Twine', '麻线', '#DCCBA6', '#8F7347'),
  {id: 'ribbon', name: {en: 'Ribbon', 'zh-CN': '丝带'}, roles: {main: '#E08E93', line: '#A9585F'}, shapes: strand(2.2), wrap: [band(0, 2.8), over(0, 2.8)]},
];

// The app's own perches, in its menu's order: which cup and cord each board comes with, and the other palettes the set is
// offered in, by part and role. Two are boards on their own.
const way = (en, zh, board, cup, cord) => ({name: {en, 'zh-CN': zh}, colors: {board, ...(cup && {cup, cord})}});
const SETS = [
  {id: 'maple', cup: 'clear', cord: 'wire', colorways: [
    way('White', '白', {main: '#F4EEE2', line: '#A9A08F'}, {main: '#A9D3EE', line: '#5E8FB0'}, {main: '#8FA6B5'}),
    way('Walnut', '胡桃木', {main: '#8D6247', line: '#553726'}, {main: '#E9D9BF', line: '#A08966'}, {main: '#C2A268'})]},
  {id: 'honey', cup: 'brass', cord: 'leather', colorways: [
    way('Red Leather', '红皮带', {main: '#EBCB9B', line: '#A9824F'}, {main: '#E3BE68', line: '#96752F'}, {main: '#C24B44', brass: '#F0CC74', line: '#7E2C29'}),
    way('Blue Leather', '蓝皮带', {main: '#EBCB9B', line: '#A9824F'}, {main: '#D5DAE0', line: '#828B96'}, {main: '#4C78B8', brass: '#E6EAF0', line: '#2D4C7C'})]},
  {id: 'dipped', cup: 'pawGreen', cord: 'cotton', colorways: [
    way('Pink', '粉', {main: '#F1DEC0', dip: '#F29BAC', line: '#A98468'}, {fur: '#FFF6EF', pad: '#F08CA2', line: '#BF8C8C'}, {main: '#FFF8EF', line: '#C2A79A'}),
    way('Blue', '蓝', {main: '#F1DEC0', dip: '#5F9BD8', line: '#8D8069'}, {fur: '#F6F8FB', pad: '#5F9BD8', line: '#7F95AD'}, {main: '#F9F7F0', line: '#A3A6A6'})]},
  {id: 'branch', cup: 'daisy', cord: 'vine', colorways: [
    way('Cherry Blossom', '樱花', {bark: '#96705F', line: '#5E4238'}, {petal: '#FBC7D4', heart: '#E9718E', line: '#C98198'}, {leaf: '#B4CF86', stem: '#A4AE6C', line: '#66793E'}),
    way('Autumn', '秋天', {bark: '#8F6A50', line: '#593E2C'}, {petal: '#FFE9BC', heart: '#D2592E', line: '#C29A5C'}, {leaf: '#EA9440', stem: '#B07A44', line: '#8C4A1E'})]},
  {id: 'sisal', cup: null, cord: null, colorways: [
    way('Pink', '粉', {rope: '#F3B9C2', wood: '#EAD3B0', line: '#A8697A'}),
    way('Sage', '灰绿', {rope: '#A9C4A8', wood: '#E3C89C', line: '#627F68'})]},
  {id: 'bark', cup: null, cord: null, colorways: [
    way('Walnut', '胡桃木', {wood: '#B98A64', bark: '#61412F', line: '#40291C'}),
    way('Mossy', '青苔', {wood: '#E9CFA2', bark: '#7F9A5B', line: '#4E633A'})]},
];
const LISTS = {board: boards, cup: cups, cord: cords};
const part = (kind, id) => LISTS[kind].find(p => p.id === id) ?? null;

const hex = c => typeof c === 'string' ? c.toUpperCase() : ('#' + c.map(n => n.toString(16).padStart(2, '0')).join('')).toUpperCase();
function tone(color, t) {
  const c = [1, 3, 5].map(i => parseInt(color.slice(i, i + 2), 16)), to = t < 0 ? 0 : 255, k = Math.abs(t);
  return c.map(v => Math.round(v + (to - v) * k));
}

// A design: the ids of its board, cup and cord, and each one's colours by role; or the shapes of a file from elsewhere.
function start(id) {
  const set = SETS.find(s => s.id === id), design = {board: id, cup: null, cord: null, colors: {}, own: {}};
  put(design, 'board', id);
  if (set.cup) { put(design, 'cup', set.cup); put(design, 'cord', set.cord); }
  return design;
}
function reset(design, kind) {
  design.colors[kind] = {...part(kind, design[kind]).roles};
  design.own[kind] = false;
}
// A cup needs a cord to hold the board by, and a cord a cup to hang from: they come and go together.
function put(design, kind, id) {
  design[kind] = id;
  if (id) reset(design, kind); else { delete design.colors[kind]; delete design.own[kind]; }
  if (kind === 'board') return;
  const other = kind === 'cup' ? 'cord' : 'cup', set = SETS.find(s => s.id === design.board);
  if (!id && design[other]) put(design, other, null);
  if (id && !design[other]) put(design, other, set[other] ?? (other === 'cup' ? 'clear' : 'cotton'));
}
// Which colour an outline is a darker shade of: the first one its part is painted with.
const lead = kindPart => Object.keys(kindPart.roles).find(r => r !== 'line');
function paint(design, kind, role, color) {
  const colors = design.colors[kind];
  colors[role] = hex(color);
  if (role === 'line') design.own[kind] = true;
  else if (role === lead(part(kind, design[kind])) && 'line' in colors && !design.own[kind]) colors.line = hex(tone(colors[role], -.34));
}

const move = (d, [a, b, c, e, x, y]) => {
  const t = d.match(/[A-Za-z]|-?[\d.]+/g), out = [];
  for (let i = 0; i < t.length;) {
    if (/[A-Z]/.test(t[i])) { out.push(t[i++]); continue; }
    const px = +t[i++], py = +t[i++];
    out.push(F(a * px + c * py + x), F(b * px + e * py + y));
  }
  return out.join(' ');
};
function bake(design) {
  if (design.shapes) return design.shapes;
  const shapes = [], add = (kind, key, m) => {
    const colors = design.colors[kind], w = Math.sqrt(Math.abs(m[0] * m[3]));
    const color = c => hex(Array.isArray(c) ? tone(colors[c[0]], c[1]) : colors[c]);
    for (const s of part(kind, design[kind])[key]) shapes.push({color: color(s.c), path: move(s.d, m), ...(s.line && {stroke: color(s.line), strokeWidth: F((s.lw ?? .8) * w)})});
  };
  const sides = design.cup && design.cord ? [[-44, 1], [144, -1]] : [];
  for (const [x, s] of sides) { add('cord', 'shapes', [s * .8, 0, s * .04, 1, x, -24]); add('cup', 'shapes', [.8, 0, 0, .8, x, -24]); }
  add('board', 'shapes', [1, 0, 0, 1, 0, 0]);
  // The cat's haunch hides where the right-hand cord meets the board; a vine's turns would show past it.
  for (const [x, s] of design.cord === 'vine' ? sides.slice(0, 1) : sides) add('cord', 'wrap', [s * .88, 0, 0, 1, x + s * 3.8, 72]);
  return shapes;
}

// The palettes a perch can be picked in, each as a design of its own: the maker's first, without a name. The app's sets
// have theirs above; a perch from elsewhere brings them along, as what each colour of its drawing turns into.
const COLORWAYS = 6;
const dyed = (shapes, colors) => shapes.map(s => ({...s, color: colors[s.color] ?? s.color, ...(s.stroke && {stroke: colors[s.stroke] ?? s.stroke})}));
function ways(design) {
  if (design.shapes) return design.source ? [{name: null, design: {...design, shapes: design.source.shapes}}, ...design.source.colorways.map(w => ({name: w.name, design: {...design, shapes: dyed(design.source.shapes, w.colors)}}))] : [];
  const set = SETS.find(s => s.id === design.board && s.cup === design.cup && s.cord === design.cord);
  return set ? [{name: null, design: start(set.id)}, ...set.colorways.map(w => ({name: w.name, design: {...start(set.id), colors: structuredClone(w.colors)}}))] : [];
}
// The shapes as they look now, and the other palettes as what these colours turn into, its own as Original. Two colours
// this palette makes the same are written one shade apart, so that the others can still tell them from each other.
function told(design) {
  const shapes = bake(design);
  if (!design.source) return {shapes};
  const now = new Map(), paint = s => [s.color, s.stroke].filter(Boolean);
  design.source.shapes.forEach((s, i) => paint(s).forEach((c, k) => {
    if (now.has(c)) return;
    let to = paint(shapes[i])[k];
    for (const taken = [...now.values()]; taken.includes(to);) { const b = parseInt(to.slice(5, 7), 16); to = to.slice(0, 5) + hex([b < 255 ? b + 1 : b - 9]).slice(1) + to.slice(7); }
    now.set(c, to);
  }));
  const colorways = [{name: {en: 'Original', 'zh-CN': '原色'}, colors: {}}, ...design.source.colorways]
    .filter(w => JSON.stringify(dyed(design.source.shapes, w.colors)) !== JSON.stringify(shapes)).slice(0, COLORWAYS)
    .map(w => ({name: w.name, colors: Object.fromEntries([...now].map(([c, to]) => [to, w.colors[c] ?? c]).filter(([a, b]) => a !== b))}));
  return {shapes: dyed(design.source.shapes, Object.fromEntries(now)), colorways};
}

// The parts travel in the file beside the shapes, so this page can take it apart again; the app reads only the shapes.
function file(design, name, author) {
  const {shapes, colorways} = told(design), {board, cup, cord, colors} = design;
  const head = {format: 'meltycat-perch', formatVersion: 1, name: name.trim().slice(0, 40), ...(author.trim() && {author: author.trim().slice(0, 40)}),
    ...(!design.shapes && {parts: {board, cup, cord, colors}}), ...(colorways?.length && {colorways}), shapes: 0};
  return JSON.stringify(head, null, 1).replace('"shapes": 0', '"shapes": [\n' + shapes.map(s => '  ' + JSON.stringify(s)).join(',\n') + '\n ]') + '\n';
}
function open(text) {
  let root;
  const inside = text.slice(text.indexOf('{'), text.lastIndexOf('}') + 1);
  try { root = JSON.parse(inside); } catch (e) { throw new Error('not valid JSON'); }
  if (root.format !== 'meltycat-perch') throw new Error('format: expected "meltycat-perch"');
  if (root.formatVersion > 1) throw new Error(`formatVersion ${root.formatVersion} needs a newer meltycat`);
  if (root.formatVersion !== 1) throw new Error('formatVersion: expected 1');
  const name = typeof root.name === 'string' ? root.name.trim().slice(0, 40) : '', author = typeof root.author === 'string' ? root.author.trim().slice(0, 40) : '';
  if (!name) throw new Error('name: required');
  if (!Array.isArray(root.shapes) || !root.shapes.length) throw new Error('shapes: required');
  if (root.shapes.length > 200) throw new Error('shapes: at most 200');
  const shapes = root.shapes.map((s, i) => {
    const color = key => {
      if (s[key] === undefined || s[key] === null) return null;
      if (typeof s[key] !== 'string' || !/^#([0-9a-f]{6}|[0-9a-f]{8})$/i.test(s[key])) throw new Error(`shapes[${i}].${key}: expected #RRGGBB or #RRGGBBAA`);
      return s[key].toUpperCase();
    };
    if (!s || typeof s !== 'object') throw new Error(`shapes[${i}]: must be an object`);
    const fill = color('color'), stroke = color('stroke');
    if (!fill) throw new Error(`shapes[${i}].color: required`);
    if (typeof s.path !== 'string' || !/^\s*M[MLHVCQZ\d\s,.eE+-]*$/.test(s.path)) throw new Error(`shapes[${i}].path: use M, L, H, V, C, Q and Z`);
    return {color: fill, path: s.path, ...(stroke && {stroke, strokeWidth: Math.min(Math.max(+(s.strokeWidth ?? 1) || 1, .1), 6)})};
  });
  const colorways = palettes(root.colorways, shapes);
  return {name, author, design: apart(root.parts, shapes) ?? builtIn(shapes) ?? {shapes, ...(colorways && {source: {shapes, colorways}})}};
}
function palettes(list, shapes) {
  if (list === undefined || list === null) return null;
  if (!Array.isArray(list) || !list.length || list.length > COLORWAYS) throw new Error(`colorways: 1 to ${COLORWAYS}`);
  const own = shades({shapes}), seen = [JSON.stringify(shapes)], label = v => typeof v === 'string' && v.trim() && [...v].length <= 20;
  return list.map((w, i) => {
    const at = `colorways[${i}]`, name = w?.name, both = name && typeof name === 'object' && label(name.en) && label(name['zh-CN']);
    if (!label(name) && !both) throw new Error(`${at}.name: up to 20 characters, or one for each of en and zh-CN`);
    if (!w.colors || typeof w.colors !== 'object') throw new Error(`${at}.colors: what each colour of the drawing turns into`);
    const colors = {};
    for (const [from, to] of Object.entries(w.colors)) {
      if (!own.includes(from.toUpperCase())) throw new Error(`${at}.colors: ${from} is not a colour of the drawing`);
      if (typeof to !== 'string' || !/^#([0-9a-f]{6}|[0-9a-f]{8})$/i.test(to)) throw new Error(`${at}.colors.${from}: expected #RRGGBB or #RRGGBBAA`);
      colors[from.toUpperCase()] = to.toUpperCase();
    }
    const look = JSON.stringify(dyed(shapes, colors));
    if (seen.includes(look)) throw new Error(`${at}: the same as the drawing or another palette`);
    seen.push(look);
    return {name: both ? {en: name.en.trim(), 'zh-CN': name['zh-CN'].trim()} : name.trim(), colors};
  });
}
// Parts are believed only if they still make these very shapes.
function apart(parts, shapes) {
  try {
    const design = {board: null, cup: null, cord: null, colors: {}, own: {}};
    for (const kind of ['board', 'cup', 'cord']) {
      if (parts[kind] === null && kind !== 'board') continue;
      const {roles} = part(kind, parts[kind]);
      design[kind] = parts[kind];
      design.colors[kind] = Object.fromEntries(Object.keys(roles).map(r => [r, hex(parts.colors[kind][r])]));
      design.own[kind] = design.colors[kind].line !== roles.line;
    }
    return JSON.stringify(bake(design)) === JSON.stringify(shapes) ? design : null;
  } catch (e) { return null; }
}
// The app's own files say nothing of parts, but these are known.
const builtIn = shapes => SETS.map(s => start(s.id)).find(d => JSON.stringify(bake(d)) === JSON.stringify(shapes)) ?? null;
// The colours of a perch from elsewhere, in the order they are drawn.
const shades = design => [...new Set(design.shapes.flatMap(s => [s.color, s.stroke]).filter(Boolean))];
function repaint(design, from, to) {
  const next = c => c === from ? hex(to) + from.slice(7) : c;
  design.shapes = design.shapes.map(s => ({...s, color: next(s.color), ...(s.stroke && {stroke: next(s.stroke)})}));
}

return {SETS, BOARDS: boards, CUPS: cups, CORDS: cords, part, start, put, paint, reset, bake, ways, file, open, shades, repaint, tone};
})();
