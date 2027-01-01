// The Skins page's perches (perches/parts.js). Browsing, the tab shows the ready-made ones; editing, a copy of the chosen
// one is changed part by part and colour by colour. skins.js shows the perch under the cat of the moment and says when
// editing begins and ends; this holds the perch, its tab's panel and its dialog.
const PerchBench = (() => {
const $ = id => document.getElementById(id);
const esc = s => String(s).replace(/[&<>"]/g, c => ({'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;'})[c]);
const LANG = document.documentElement.lang === 'zh-CN' ? 'zh-CN' : 'en';
const T = {
  en: {
    ways: 'Colourways', original: 'Original', shows: {own: 'Colours', board: 'Board', cup: 'Cups', cord: 'Cords'},
    roles: {main: 'Colour', line: 'Outline', dip: 'Dipped ends', bark: 'Bark', wood: 'Wood', rope: 'Rope', fur: 'Fur', pad: 'Pads', petal: 'Petals', heart: 'Centre', leaf: 'Leaves', stem: 'Stem', brass: 'Rivet'},
    back: 'Original colours', none: 'None', mine: 'My perch', shade: n => `Colour ${n}`,
    about: 'About', name: 'Name of the perch', builtIn: 'Built in', by: 'By', line: 'One line', tags: 'Tags', tagsHint: 'Up to 5, with commas', anon: 'Cat staff',
    take: 'Take the perch home', make: 'Want another kind of perch? Ask an AI →', stage: 'Your cat, lying on its perch',
    how: 'Put it up in MeltyCat', steps: ['Press <b>Take the perch home</b> to save the .meltyperch file, or <b>Copy text</b>.', 'In the MeltyCat menu, choose <b>Perch ▸ Change Perch…</b>.', 'Drop the file on that window, or paste the text.'],
    needs: 'The cat brings its perch when an app fills the screen; to keep it there, choose Perch ▸ Always.', version: 'Perches need MeltyCat 0.9 or later.',
    copied: "Copied. Paste it into MeltyCat's Change Perch… window.", guideCopied: 'Guide copied. Paste it into your AI and say what you would like.',
    notPerch: "This file isn't a MeltyCat perch: ", noReply: m => `That doesn't look like a perch yet: paste the AI's whole reply. (${m})`, opened: n => `${n} is up.`,
  },
  'zh-CN': {
    ways: '配色', original: '原色', shows: {own: '颜色', board: '板子', cup: '吸盘', cord: '挂绳'},
    roles: {main: '颜色', line: '描边', dip: '蘸色', bark: '树皮', wood: '木头', rope: '绳子', fur: '毛', pad: '肉垫', petal: '花瓣', heart: '花心', leaf: '叶子', stem: '藤', brass: '铜扣'},
    back: '恢复原色', none: '不要', mine: '我的猫架', shade: n => `颜色 ${n}`,
    about: '介绍', name: '猫架的名字', builtIn: '内置', by: '作者', line: '一句话简介', tags: '标签', tagsHint: '最多 5 个，用逗号分开', anon: '无名铲屎官',
    take: '带猫架回家', make: '想要别的样子？请 AI 帮你画 →', stage: '你的猫，趴在猫架上',
    how: '把猫架挂到桌面上', steps: ['点「带猫架回家」存下 .meltyperch 文件，或者点「复制文本」。', '在 MeltyCat 菜单里选「猫架 ▸ 换猫架…」。', '把文件拖进那个窗口，或者直接粘贴。'],
    needs: '窗口铺满屏幕时，猫会带着猫架出现；想让它一直在，选「猫架 ▸ 一直出现」。', version: '猫架要 MeltyCat 0.9 及以后才有。',
    copied: '复制好了，到 MeltyCat 的「换猫架…」窗口里粘贴。', guideCopied: '指南复制好了，贴给你的 AI，再说说你想要什么样的。',
    notPerch: '这个文件不是 MeltyCat 猫架：', noReply: m => `这里还没有猫架：把 AI 的整段回答都贴进来。（${m}）`, opened: n => `「${n}」挂好了。`,
  },
}[LANG];
const KINDS = ['board', 'cup', 'cord'], LIST = {board: Perches.BOARDS, cup: Perches.CUPS, cord: Perches.CORDS};
const nameOf = p => p.name[LANG];

// The app's own six, with a line and a tag each as the cats have. `tags` are typed as one line.
const ABOUT = {
  maple: [['Holds up to 5 kg. The cat swears it is 4.9.', '限重五公斤，猫坚称自己四公斤九。'], ['Wood', '木头']],
  honey: [['Strapped in. Nap away.', '皮带扣好了，放心趴。'], ['Wood', '木头']],
  dipped: [['Paint on the ends, cat in the middle.', '两头蘸了颜色，中间留给猫。'], ['Wood', '木头']],
  branch: [['Straight from the tree, leaves and all.', '刚从树上搬下来的，叶子都还在。'], ['Plants', '植物']],
  sisal: [['Wound tight. No scratching, please.', '缠得很紧，请勿磨爪。'], ['Rope', '绳子']],
  bark: [["No cords, no cups. Don't ask what holds it up.", '没有绳子，也没有吸盘，别问它是怎么挂住的。'], ['Wood', '木头']],
};
const mine = pair => pair[LANG === 'en' ? 0 : 1];
const BUILT = Perches.SETS.map(({id}) => ({id, name: nameOf(Perches.part('board', id)), author: 'MeltyCat', line: mine(ABOUT[id][0]), tags: mine(ABOUT[id][1]), date: '', licence: '', design: Perches.start(id)}));
let shelf = BUILT;
// `chosen` is the one picked while browsing, and what editing leaves behind; `origin` the one a remix began from, if any;
// `about` is what is said of the one on show.
let page = null, editing = false, chosen = shelf[0], origin = chosen.id, design = structuredClone(chosen.design), titled = '', about = {name: '', author: '', line: '', tags: ''};

// What can be undone, and what is still only here.
const snap = () => JSON.stringify([design, about]);
let past = [], now = null, kept = null, settle = 0;
function checkpoint() {
  clearTimeout(settle);
  const s = snap();
  if (s !== now) { past.push(now); if (past.length > 60) past.shift(); now = s; }
  page.changed();
}
const canUndo = () => past.length > 0 || snap() !== now;
function undo() {
  checkpoint();
  if (!past.length) return;
  now = past.pop();
  [design, about] = JSON.parse(now);
  if (design.shapes ? showing !== 'own' : showing === 'own') showing = design.shapes ? 'own' : 'board';
  show();
  page.changed();
}
const isSet = ({design: d}) => design.shapes || d.shapes ? JSON.stringify(design.shapes) === JSON.stringify(d.shapes) : JSON.stringify([d.board, d.cup, d.cord, d.colors]) === JSON.stringify([design.board, design.cup, design.cord, design.colors]);
const unsaved = () => editing && snap() !== kept;
const markKept = () => { kept = snap(); };

// Drawing. AREA is all a perch may cover, in cat units, and what the stage's canvas shows.
const AREA = {left: -64, top: -44, width: 226, height: 176};
const pathed = shapes => shapes.map(s => ({...s, path: new Path2D(s.path)}));
function drawShapes(g, shapes) {
  g.lineJoin = g.lineCap = 'round';
  for (const s of shapes) {
    g.fillStyle = s.color; g.fill(s.path, 'evenodd');
    if (s.stroke) { g.strokeStyle = s.stroke; g.lineWidth = s.strokeWidth; g.stroke(s.path); }
  }
}
function draw() {
  const c = $('perch'), r = c.getBoundingClientRect(), u = r.width * devicePixelRatio / AREA.width, g = c.getContext('2d');
  c.width = Math.round(AREA.width * u); c.height = Math.round(AREA.height * u);
  g.setTransform(u, 0, 0, u, -AREA.left * u, -AREA.top * u);
  drawShapes(g, pathed(Perches.bake(design)));
}
function picture(shapes, {left, top, width, height}) {
  const c = document.createElement('canvas'), k = 440 / width;
  c.width = 440; c.height = Math.round(height * k);
  const g = c.getContext('2d');
  g.setTransform(k, 0, 0, k, -left * k, -top * k);
  drawShapes(g, pathed(shapes));
  return c.toDataURL();
}
function pixels(shapes) {
  const c = document.createElement('canvas'), g = c.getContext('2d', {willReadFrequently: true});
  c.width = AREA.width; c.height = AREA.height;
  g.translate(-AREA.left, -AREA.top);
  drawShapes(g, pathed(shapes));
  return g.getImageData(0, 0, c.width, c.height).data;
}
// Halfway down what is drawn of a perch: some have no cords, some have legs.
function middle(shapes) {
  const px = new Uint32Array(pixels(shapes).buffer), row = i => Math.floor(i / AREA.width);
  return AREA.top + (row(px.findIndex(Boolean)) + row(px.findLastIndex(Boolean)) + 1) / 2;
}
// What a tile shows: a whole perch in the middle, with room for all it may cover, the board alone, one cup as large as it goes, or a cord's hold on the board.
const FRAME = {shelf: {left: -82, width: 262, height: 183.4}, board: {left: -72, top: 4.3, width: 242, height: 169.4}, cup: {left: -62, top: -42, width: 36, height: 36}, cord: {left: -67, top: 37, width: 62, height: 62}};
const pictures = new Map();
function tilePicture(kind, id) {
  const key = `${kind} ${id}`;
  if (!pictures.has(key)) {
    const d = kind === 'shelf' ? shelf.find(p => p.id === id).design : Perches.start(kind === 'board' ? id : 'maple');
    if (kind === 'board') Perches.put(d, 'cup', null);
    if (kind === 'cup' || kind === 'cord') Perches.put(d, kind, id);
    let shapes = Perches.bake(d);
    if (kind === 'cup') { const n = Perches.part('cord', d.cord).shapes.length; shapes = shapes.slice(n, n + Perches.part('cup', id).shapes.length); }
    pictures.set(key, picture(shapes, kind === 'shelf' ? {...FRAME.shelf, top: middle(shapes) - FRAME.shelf.height / 2} : FRAME[kind]));
  }
  return pictures.get(key);
}

const NONE = '<span class="pic no"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><circle cx="12" cy="12" r="9"/><path d="M5.8 18.2 18.2 5.8"/></svg></span>';
const tile = (kind, id, name, [by, date] = []) => `<div class="cardwrap"><button type="button" class="card" data-kind="${kind}" data-id="${id ?? ''}" aria-pressed="false">${id ? `<span class="pic"><img src="${tilePicture(kind, id)}" alt=""></span>` : NONE}<span class="txt"><b>${esc(name)}</b>${by ? `<span class="meta"><span>by ${esc(by)}</span>${date ? `<span>${esc(date)}</span>` : ''}</span>` : ''}</span></button></div>`;
const swatch = (key, label, color) => `<label class="sw"><input type="color" data-role="${key}" value="${color.slice(0, 7).toLowerCase()}"><i style="background:${color}"></i>${label}</label>`;
const tint = (kind, title) => `<section class="tint" data-tint="${kind}"><div class="head"><h4>${title}</h4>${kind === 'own' ? '' : `<button type="button" class="linkish" data-back="${kind}">${T.back}</button>`}</div><div class="swatches"></div></section>`;

// Browsing, the panel shows the ready-made perches. Editing, one part at a time with its colours, or only the colours of
// a perch from elsewhere, which has no parts.
let showing = 'shelf';
function build() {
  $('perchShows').innerHTML = Object.entries(T.shows).map(([id, label]) => `<button type="button" class="chip" data-show="${id}">${label}</button>`).join('');
  const tiles = {shelf: ''};
  for (const kind of KINDS) tiles[kind] = (kind === 'board' ? '' : tile(kind, null, T.none)) + LIST[kind].map(p => tile(kind, p.id, nameOf(p))).join('');
  $('perchParts').innerHTML = `<div class="ways" role="group" aria-label="${T.ways}"></div>` + Object.entries(tiles).map(([kind, html]) => `<div class="grid parts-${kind}" data-tiles="${kind}">${html}</div>`).join('')
    + KINDS.map(kind => tint(kind, T.shows[kind])).join('') + tint('own', T.shows.own)
    + `<section class="tint" data-tint="about"><h4>${T.about}</h4><div class="fields"><input class="itemname" data-about="name" maxlength="40" aria-label="${T.name}">`
    + [['author', T.by, T.anon, 40], ['line', T.line, '', 80], ['tags', T.tags, T.tagsHint, 80]].map(([key, label, hint, max]) => `<label class="field"><span>${label}</span><input data-about="${key}" placeholder="${hint}" maxlength="${max}"></label>`).join('') + '</div></section>';
  stock([]);
}
// The palettes the perch on show comes in, each a dot of what one sees most of in it.
const dots = new Map();
function dot(shapes) {
  const key = JSON.stringify(shapes);
  if (!dots.has(key)) {
    const px = pixels(shapes), seen = new Map();
    for (let i = 0; i < px.length; i += 4) if (px[i + 3] === 255) { const k = px[i] << 16 | px[i + 1] << 8 | px[i + 2]; seen.set(k, (seen.get(k) ?? 0) + 1); }
    const main = [], rgb = k => [k >> 16, k >> 8 & 255, k & 255], far = (a, b) => Math.hypot(...rgb(a).map((v, i) => v - rgb(b)[i])) > 70;
    for (const [k] of [...seen].sort((a, b) => b[1] - a[1])) if (main.length < 3 && main.every(m => far(k, m))) main.push(k);
    dots.set(key, `linear-gradient(90deg,${main.map((k, i) => `rgb(${rgb(k)}) ${i / main.length * 100}% ${(i + 1) / main.length * 100}%`).join(',')})`);
  }
  return dots.get(key);
}
const look = d => JSON.stringify(Perches.bake(d));
function showWays() {
  const el = $('perchParts').querySelector('.ways'), ways = Perches.ways(design), now = look(design);
  el.hidden = !ways.length;
  el.innerHTML = ways.map((w, i) => `<button type="button" data-way="${i}" aria-pressed="${look(w.design) === now}"><i style="background:${dot(Perches.bake(w.design))}"></i>${esc(w.name ? w.name[LANG] ?? w.name : T.original)}</button>`).join('');
}
const box = kind => $('perchParts').querySelector(`[data-tint=${kind}]`);
function show() {
  draw();
  $('perchShows').hidden = !editing;
  for (const b of $('perchShows').children) { b.setAttribute('aria-pressed', b.dataset.show === showing); b.hidden = b.dataset.show === 'own' && !design.shapes; }
  box('about').hidden = !editing;
  for (const i of box('about').querySelectorAll('[data-about]')) if (i !== document.activeElement) i.value = about[i.dataset.about];
  for (const g of $('perchParts').querySelectorAll('[data-tiles]')) g.hidden = g.dataset.tiles !== showing;
  pressed(); showWays();
  for (const kind of KINDS) {
    const colors = design.colors?.[kind];
    box(kind).hidden = !colors || showing !== kind;
    if (!colors) continue;
    box(kind).querySelector('.swatches').innerHTML = Object.entries(colors).map(([r, c]) => swatch(r, T.roles[r], c)).join('');
    fresh(kind);
  }
  box('own').hidden = !design.shapes || showing !== 'own';
  if (design.shapes) box('own').querySelector('.swatches').innerHTML = Perches.shades(design).map((c, i) => swatch(i, T.shade(i + 1), c)).join('');
}
function pressed() {
  for (const c of $('perchParts').querySelectorAll('.card')) {
    const {kind, id} = c.dataset;
    c.setAttribute('aria-pressed', kind === 'shelf' ? id === chosen.id : !design.shapes && (design[kind] ?? '') === id);
  }
}
// Whether the part is in colours of its own, so there is something to go back to.
const fresh = kind => { box(kind).querySelector('.linkish').hidden = JSON.stringify(Perches.part(kind, design[kind]).roles) === JSON.stringify(design.colors[kind]); };

let before = null;
function repaint(input) {
  const kind = input.closest('[data-tint]').dataset.tint, color = input.value.toUpperCase();
  if (kind === 'own') {
    // Two of its colours made the same stay apart while the picker is open.
    before ??= {design: structuredClone(design), color: Perches.shades(design)[input.dataset.role]};
    design = structuredClone(before.design);
    Perches.repaint(design, before.color, color);
    input.nextElementSibling.style.background = color;
  } else {
    Perches.paint(design, kind, input.dataset.role, color);
    for (const other of box(kind).querySelectorAll('[data-role]')) {
      const c = design.colors[kind][other.dataset.role];
      if (other !== input) other.value = c.toLowerCase();
      other.nextElementSibling.style.background = c;
    }
    fresh(kind);
  }
  rename(T.mine);
  draw(); pressed(); showWays();
  clearTimeout(settle);
  settle = setTimeout(checkpoint, 400);
}
// The name follows the perch until it is given one by hand.
function rename(to) {
  if (!about.name.trim() || about.name === titled) { titled = to; about.name = to; }
}
// Perches people shared (`list`, newest first) stand before the app's own.
function stock(list) {
  shelf = [...list, ...BUILT];
  $('perchParts').querySelector('[data-tiles=shelf]').innerHTML = shelf.map(p => tile('shelf', p.id, p.name, [p.author, p.date.slice(5)])).join('');
  pressed();
}
// One off the shelf, as it comes.
function choose(perch) {
  chosen = perch; origin = perch.id; design = structuredClone(perch.design); showing = 'shelf';
  titled = perch.name; about = {name: perch.name, author: perch.author, line: perch.line, tags: perch.tags};
  show();
  page.changed();
}
// A remix is yours: the maker starts empty, and a file left so reads "Cat staff".
function begin() {
  about.author = '';
  editing = true; showing = design.shapes ? 'own' : 'board'; past = []; now = kept = snap();
  show();
}
function end() { editing = false; clearTimeout(settle); choose(chosen); }
// A perch from a file, or from an AI's reply, which exists nowhere else yet (`fresh`), goes straight into editing.
function open(source, fresh = false) {
  const opened = Perches.open(source);
  page.edit();
  design = opened.design; origin = null; titled = ''; about = {name: opened.name, author: opened.author, line: '', tags: ''};
  showing = design.shapes ? 'own' : 'board';
  show(); checkpoint();
  kept = fresh ? null : snap();
  page.toast(T.opened(opened.name));
}

// `hooks`: toast, noCopy, changed (what can be undone changed) and edit (a perch came in: show it, in editing).
function start(hooks) {
  page = hooks;
  build();
  $('perchShows').addEventListener('click', e => { const b = e.target.closest('[data-show]'); if (b) { showing = b.dataset.show; show(); } });
  $('perchParts').addEventListener('click', e => {
    const c = e.target.closest('.card'), back = e.target.closest('[data-back]'), way = e.target.closest('[data-way]');
    if (way) {
      const i = way.dataset.way;
      design = structuredClone(Perches.ways(design)[i].design);
      show();
      $('perchParts').querySelector(`[data-way="${i}"]`).focus({preventScroll: true});
      if (editing) checkpoint(); else page.changed();
      return;
    }
    if (back) { Perches.reset(design, back.dataset.back); show(); checkpoint(); return; }
    if (!c) return;
    const {kind, id} = c.dataset;
    if (kind === 'shelf') { choose(shelf.find(p => p.id === id)); return; }
    // A perch from elsewhere has no parts to swap, so choosing one starts over from the first board.
    if (design.shapes) design = Perches.start('maple');
    Perches.put(design, kind, id || null);
    rename(shelf.find(isSet)?.name ?? T.mine);
    show(); checkpoint();
  });
  $('perchParts').addEventListener('input', e => {
    if (e.target.dataset.role !== undefined) repaint(e.target);
    else if (e.target.dataset.about) tell(e.target.dataset.about, e.target.value);
  });
  $('perchParts').addEventListener('change', e => { if (e.target.dataset.role !== undefined) { checkpoint(); if (before) { before = null; show(); } } });
  addEventListener('resize', draw);
  $('perchGuide').addEventListener('click', async () => {
    try { await navigator.clipboard.writeText(await fetch('/perches/guide.md').then(r => { if (!r.ok) throw new Error(r.status); return r.text(); })); page.toast(T.guideCopied); } catch (e) { page.toast(page.noCopy); }
  });
  $('usePerch').addEventListener('click', () => {
    $('perchNote').textContent = '';
    try { open($('perchReply').value, true); } catch (e) { $('perchNote').textContent = T.noReply(e.message); return; }
    $('perchReply').value = '';
    $('makePerch').close();
  });
  choose(chosen);
}
// What is said of the perch, from its fields or from the name on the stage's window.
function tell(key, value) {
  about[key] = value;
  if (key === 'name') box('about').querySelectorAll('[data-about=name]').forEach(i => { if (i !== document.activeElement) i.value = value; });
  page.changed();
  clearTimeout(settle);
  settle = setTimeout(checkpoint, 400);
}
const name = () => about.name.trim() || T.mine;
const told = () => ({name: editing ? about.name : name(), desc: about.line.trim(), by: about.author.trim() || T.anon, date: editing ? '' : chosen.date || T.builtIn, tags: about.tags, licence: editing ? '' : chosen.licence});
return {T, start, stock, draw, begin, end, open, undo, canUndo, unsaved, markKept, name, told, tell, origin: () => origin,
  text: () => Perches.file(design, name(), about.author.trim() || T.anon)};
})();
