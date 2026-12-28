// The app's snow for the web: a port of macos/Sources Snow.swift, ShakeOff.swift and the falling flakes of
// SnowWindow.swift. Keep it in step with those files. Only the pace differs: a reader stays seconds, not an afternoon.
'use strict';
const MeltySnow = (() => {
const LEFT = -230, RIGHT = 200, EDGE_FADE = 150, CORNER_X = 152, LEDGE = 72;
const PILE_RIGHT = 170, STEP = .5, COUNT = PILE_RIGHT / STEP;
const FULL = 10, LEDGE_FULL = 6, THIN = 2, CRUMB = 5, MOST_CRUMBS = 60, MEAN_SQUARE = 2.16, IN_FRONT = .25;
// Flakes a second at the thickest, seconds until they fill the coat and the ledge, seconds the ledge takes to melt and
// the fall to thicken. The app's own are 18, 48, 40, 25 and 12.
const pace = {most: 26, coat: 9, ledge: 9, melt: 4, thicken: 2};

const ease = v => { const u = Math.min(Math.max(v, 0), 1); return u * u * (3 - 2 * u); };
const swell = (t, a, b, c, d) => ease((t - a) / (b - a)) - ease((t - c) / (d - c));
const density = x => ease((x - LEFT) / EDGE_FADE) * ease((RIGHT - x) / 45);
let WIDTH = 0;
for (let x = LEFT; x < RIGHT; x++) WIDTH += density(x + .5);
const hash = n => { const v = Math.sin(n * 127.1 + 11.7) * 43758.5453; return v - Math.floor(v); };
const pileX = i => (i + .5) * STEP;

// Snow lying along x, heaped up by the flakes that came down on it.
class Bed {
  constructor(left, right, step) {
    this.left = left; this.step = step; this.isEmpty = true;
    this.heights = new Float64Array(Math.trunc((right - left) / step));
  }
  copy() {
    const bed = Object.create(Bed.prototype);
    return Object.assign(bed, {left: this.left, step: this.step, isEmpty: this.isEmpty, heights: this.heights.slice()});
  }
  x(i) { return this.left + (i + .5) * this.step; }
  index(x) { return Math.floor((x - this.left) / this.step); }
  height(x) { return this.heights[this.index(x)] || 0; }
  mean(from, to) {
    const part = this.heights.subarray(this.index(from), this.index(to));
    return this.isEmpty ? 0 : part.reduce((a, b) => a + b, 0) / part.length;
  }
  land(x, area, most) {
    x = [x, x - 5, x + 5].reduce((a, b) => this.height(b) < this.height(a) ? b : a);
    const spread = 2.2, middle = this.index(x), reach = Math.trunc(6 / this.step), h = this.heights;
    for (let i = Math.max(0, middle - reach); i <= Math.min(h.length - 1, middle + reach); i++) {
      const d = (this.x(i) - x) / spread;
      const more = Math.min(area / (spread * 2.507) * Math.exp(-d * d / 2), Math.max(0, most(this.x(i)) - h[i]));
      h[i] += more;
      if (more > 0) this.isEmpty = false;
    }
    this.slump(middle, middle, 14);
  }
  // Deep snow slumps smooth, a thin dusting stays as it fell.
  slump(first, last, around) {
    around = Math.trunc(around / this.step);
    const h = this.heights, from = Math.max(1, first - around), to = Math.min(h.length - 1, last + around + 1);
    if (from >= to) return;
    for (let n = 0; n < 3; n++) {
      const was = h.slice();
      for (let i = from; i < to; i++) h[i] += (was[i - 1] + was[i + 1] - 2 * was[i]) * .4 * Math.min(1, was[i] / 2);
    }
  }
  // A pointer goes through from a to b: where it touches the snow, it takes off all above its lowest point, or as much
  // of that as it has time for. Returns what came off, and where.
  brush(a, b, seconds, surface) {
    if (this.isEmpty) return [];
    const reach = 7, h = this.heights, steps = Math.max(1, Math.ceil(Math.hypot(b.x - a.x, b.y - a.y)));
    const first = Math.max(0, this.index(Math.min(a.x, b.x) - reach));
    const last = Math.min(h.length - 1, this.index(Math.max(a.x, b.x) + reach)), off = [];
    if (first > last) return [];
    for (let i = first; i <= last; i++) {
      if (h[i] <= 0) continue;
      const at = surface(this.x(i));
      if (!at || at.floor <= at.top) continue;
      let touches = 0, lowest = at.top;
      for (let n = 0; n <= steps; n++) {
        const u = n / steps, dx = a.x + (b.x - a.x) * u - this.x(i), y = a.y + (b.y - a.y) * u;
        if (Math.abs(dx) >= reach) continue;
        const half = Math.sqrt(reach * reach - dx * dx);
        if (y - half < at.floor && y + half > at.top) {
          touches++;
          lowest = Math.max(lowest, Math.min(at.floor, y + half));
        }
      }
      if (!touches) continue;
      const time = seconds * touches / (steps + 1);
      let height = h[i] * (1 - (lowest - at.top) / (at.floor - at.top) * (1 - Math.exp(-time / .02)));
      if (height < .05) height = 0;
      off.push({x: this.x(i), y: at.top, area: (h[i] - height) * this.step});
      h[i] = height;
    }
    if (off.length) {
      this.slump(first, last, 5);
      this.isEmpty = h.every(v => v === 0);
    }
    return off;
  }
  // Half of what lies there jumps off, at most three units of it, less where `loose` is less. Returns how much.
  loosen(loose) {
    let off = 0;
    this.heights.forEach((v, i) => {
      if (v <= 0 || loose[i] <= 0) return;
      const less = Math.min(3, v * .5) * loose[i];
      this.heights[i] -= less;
      off += less * this.step;
    });
    return off;
  }
  melt(by) {
    if (this.isEmpty) return;
    this.heights = this.heights.map(v => Math.max(0, v - by));
    this.isEmpty = this.heights.every(v => v === 0);
  }
}
const newCoat = () => new Bed(0, PILE_RIGHT, STEP), newLedge = () => new Bed(LEFT, CORNER_X, 1);

// How a loose bit of snow flies: thrown, slowed by the air, falling, gone below the ledge.
const flight = (t, c) => ({x: c.x + c.vx * t * (1 - .25 * Math.min(t, 1)), y: c.y + c.vy * t + 210 * t * t});
const flightFade = y => Math.min(1, Math.max(0, (118 - y) / 30));

function noise(x, span, seed) {
  const t = x / span, n = Math.floor(t), u = ease(t - n);
  return hash(seed + n) * (1 - u) + hash(seed + n + 1) * u - .5;
}
const cells = make => Array.from({length: COUNT}, (_, i) => make(i));
// Snow doesn't lie smooth: swells, small heaps on them, and grain.
const relief = cells(i => 3.4 * noise(pileX(i), 8.7, 100) + 2.4 * noise(pileX(i), 3.3, 200) + 1.2 * noise(pileX(i), 1.45, 400));
// How far down over the fur it reaches.
const contact = cells(i => {
  const x = pileX(i), tuft = ease(.46 + noise(x, 6.3, 610) + .48 * noise(x, 2.7, 720));
  return Math.min(Math.max(.5 + 2.85 * tuft + .95 * noise(x, 1.8, 880), .15), 3.8);
});
const overFur = (i, height) => contact[i] * Math.min(1, height / 5);

function blurred(values, radius, counts) {
  return values.map((v, i) => {
    if (!counts(i, i)) return v;
    const r = radius(i), reach = Math.trunc(r * 3 / STEP);
    let sum = 0, total = 0;
    for (let j = Math.max(0, i - reach); j <= Math.min(values.length - 1, i + reach); j++) {
      if (!counts(j, i)) continue;
      const d = (j - i) * STEP / r, weight = Math.exp(-d * d / 2);
      sum += values[j] * weight;
      total += weight;
    }
    return sum / total;
  });
}

function asleep(ear) {
  return Object.assign(MeltyCat.newPose({x: 0, y: 0}), {alert: 0, eyeOpen: 0, tailMotion: 0, earTwitch: ear});
}

// Where snow can lie on one sleeping cat, read from its own drawing, so any skin and any hat works.
class Pile {
  constructor(spec, outline = Pile.outline) {
    this.spec = spec;
    this.outline = outline;
    this.rest = MeltyCat.stockHead(asleep(0), 0, spec.isLonghair);
    const {floor, onHead} = outline(spec, 0);
    this.floor = floor; this.onHead = onHead; this.ears = {};
    // Where the outline drops sheer, as from a hat's bobble to the back, the snow on one side takes no notice of the other.
    let part = 0;
    this.part = cells(i => i && floor[i] !== null && floor[i - 1] !== null && Math.abs(floor[i] - floor[i - 1]) > 9 ? ++part : part);
    // Steep fur holds little, and the coat thins out toward both ends of the cat.
    const reach = 6;
    const hold = cells(i => {
      const a = floor[Math.max(0, i - reach)], b = floor[Math.min(COUNT - 1, i + reach)];
      if (floor[i] === null || a === null || b === null) return 0;
      const slope = Math.abs(b - a) / (2 * reach * STEP);
      return 1 - ease((slope - .55) / (pileX(i) > 130 ? 1.75 : 1));
    });
    const first = hold.findIndex(v => v > 0), last = hold.findLastIndex(v => v > .5);
    if (first >= 0 && last >= 0) hold.forEach((v, i) => { hold[i] = v * ease((i - first) * STEP / 10) * ease((last + 11 - i) / 28); });
    this.hold = blurred(hold, () => 4, () => true);
    const patch = 16, seam = 24;
    this.letGo = cells(i => {
      const n = Math.floor(i / patch), u = ease((i % patch) / patch);
      const own = .16 + .62 * (hash(n + 3) * (1 - u) + hash(n + 4) * u);
      let near = 0;
      while (near < seam && onHead[Math.max(0, i - near)] === onHead[i] && onHead[Math.min(COUNT - 1, i + near)] === onHead[i]) near++;
      return .02 + (own - .02) * ease(near / seam);
    });
  }
  static outline(spec, ear) {
    // Past the window's edge the rump hangs free, and can be snowed on some way below the ledge.
    const scale = 4, top = -40, below = 22, width = PILE_RIGHT * scale, height = (LEDGE + below - top) * scale;
    const canvas = document.createElement('canvas');
    canvas.width = width; canvas.height = height;
    const g = canvas.getContext('2d', {willReadFrequently: true});
    g.setTransform(scale, 0, 0, scale, 0, -top * scale);
    const read = () => {
      const pixels = g.getImageData(0, 0, width, height).data;
      return cells(i => {
        const column = Math.trunc((i + .5) * STEP * scale), alpha = row => pixels[(row * width + column) * 4 + 3] / 255;
        for (let row = 1; row < height; row++) {
          if (alpha(row) > .5) return top + (row + 1 - alpha(row) - alpha(row - 1)) / scale;
        }
        return null;
      });
    };
    let body, head;
    MeltyCat.draw(g, asleep(ear), spec, 24, {
      body: () => { body = read(); g.clearRect(0, top, PILE_RIGHT, LEDGE + below - top); },
      head: () => { head = read(); },
    });
    const floor = cells(i => {
      const y = Math.min(body[i] ?? Infinity, head[i] ?? Infinity);
      return y < (pileX(i) > CORNER_X ? LEDGE + below : LEDGE - 2) ? y : null;
    });
    return {floor, onHead: cells(i => (head[i] ?? Infinity) <= (body[i] ?? Infinity))};
  }
  // The surface is the cat's outline raised by the snow and rounded off, more so the deeper it lies: hollows fill,
  // ear tips poke through. Beds given here are copies that never change, so the last one's answer is kept.
  heights(coat) {
    if (this.kept === coat) return this.keptHeights;
    const {floor, hold} = this, there = i => floor[i] !== null, depth = coat.heights;
    if (coat.isEmpty) return cells(() => 0);
    const joined = (j, i) => there(j) && this.part[j] === this.part[i];
    const surface = blurred(cells(i => (floor[i] ?? 0) - depth[i] * hold[i]), i => 1 + depth[i] * .55, joined);
    const raw = cells(i => there(i) ? Math.max(0, floor[i] - surface[i]) * Math.min(1, hold[i] * 4 * Math.min(1, depth[i] / 2)) : 0);
    const smooth = blurred(cells(i => (floor[i] ?? 0) - raw[i]), () => 1.2, joined);
    const heights = cells(i => there(i) ? Math.max(0, floor[i] - smooth[i]) * Math.min(1, raw[i] * 2) : 0);
    // Too steep and it slides down: against the side of an ear it only fills up from below.
    const settle = (i, j) => {
      if (there(i) && there(j)) heights[i] = Math.min(heights[i], Math.max(0, floor[i] - (floor[j] - heights[j] - 2 * STEP)));
    };
    heights.forEach((v, i) => { if (v > 0) heights[i] = Math.max(0, v + relief[i] * Math.min(1, v / 4)); });
    for (let i = 1; i < COUNT; i++) settle(i, i - 1);
    for (let i = COUNT - 2; i >= 0; i--) settle(i, i + 1);
    this.kept = coat; this.keptHeights = heights;
    return heights;
  }
  ear(side) {
    return this.ears[side] ??= (() => {
      const {floor, onHead} = this, flicked = this.outline(this.spec, side).floor;
      const moved = cells(i => onHead[i] && floor[i] !== null && flicked[i] !== null && Math.abs(flicked[i] - floor[i]) >= .7);
      const loose = cells(i => {
        let most = 0;
        if (onHead[i] && floor[i] !== null) {
          for (let j = Math.max(0, i - 12); j <= Math.min(COUNT - 1, i + 12); j++) {
            if (moved[j]) most = Math.max(most, ease(1 - Math.abs(j - i) / 13));
          }
        }
        return most;
      });
      return {floor: flicked, loose};
    })();
  }
  // The snow while an ear is on its way: it goes down with the ear, and the ear comes up through it.
  flicked(heights, ear) {
    if (!ear) return {floor: this.floor, heights};
    const flicked = this.ear(ear > 0 ? 1 : -1).floor, part = Math.min(1, Math.abs(ear));
    const ground = this.floor.slice(), snow = heights.slice();
    this.floor.forEach((was, i) => {
      if (was === null || flicked[i] === null || Math.abs(flicked[i] - was) <= .05) return;
      ground[i] = was + (flicked[i] - was) * part;
      if (ground[i] < was) snow[i] = Math.max(0, heights[i] - (was - ground[i]));
    });
    return {floor: ground, heights: snow};
  }
  // The snow lying on the cat at x: its top and the fur under it.
  lying(x, coat) {
    const i = Math.trunc(x / STEP), floor = x < 0 ? null : this.floor[i] ?? null;
    return floor === null ? null : {top: floor - this.heights(coat)[i], floor};
  }
  clumps(coat) {
    if (this.clumpsOf === coat) return this.keptClumps;
    const heights = this.heights(coat), made = [];
    this.floor.forEach((y, i) => {
      if (y === null || heights[i] <= .8 || i % 2) return;
      const r = n => hash(i * 7 + n), at = this.letGo[i] + .05 * r(0), head = this.onHead[i];
      const side = Math.sin(2 * Math.PI * 9.4 * at) > 0 ? 1 : -1;
      made.push({x: pileX(i) - (head ? 4 : 0), y: y - heights[i] * r(1) - (head ? 5 : 0),
        vx: side * (35 + 120 * r(2)) * (head ? 1.15 : .6), vy: -25 - 95 * r(3), r: .8 + 2.3 * r(4) * r(5), at});
    });
    this.clumpsOf = coat; this.keptClumps = made;
    return made;
  }
}

const SHAKE = 2, SLIDE = .9;
// The cat's own shake-off, laid over whatever pose it is in.
function shaken(own, age, lying) {
  if (age < 0 || age >= SHAKE) return own;
  const p = {...own, dreamCount: 0, alert: Math.max(own.alert, .7 * swell(age, 0, .3, 1.25, 1.85))};
  if (lying) p.eyeOpen = 0;
  else {
    p.eyeOpen *= 1 - swell(age, 0, .06, 1.1, 1.25);
    if (age > 1.42 && age < 1.58) p.eyeOpen *= 1 - Math.sin(Math.PI * (age - 1.42) / .16);
  }
  const shake = age - .05, flap = age - .1;
  p.grooveTilt += 3.5 * swell(shake, 0, .16, .76, 1.1) * Math.sin(2 * Math.PI * 9.4 * shake);
  p.earTwitch += .8 * swell(flap, 0, .1, .8, 1) * Math.sin(2 * Math.PI * 9.4 * flap - Math.PI / 2);
  if (age > 1.62 && age < 1.98) p.earTwitch -= Math.sin(Math.PI * (age - 1.62) / .36);
  return p;
}

// The weather and what has come of it. `random` is for the tests.
class Snow {
  constructor(random = Math.random) {
    this.random = random;
    this.coat = newCoat(); this.ledge = newLedge();
    this.shown = {coat: this.coat.copy(), ledge: this.ledge.copy()};
    this.shed = null; this.crumbs = []; this.air = [];
    this.falling = this.settles = false;
    this.brushed = this.thrown = this.ear = this.shownFor = this.fallingFor = this.due = this.clock = 0;
  }
  get lying() { return !this.shown.coat.isEmpty || !!this.shed; }
  get idle() { return !this.falling && !this.lying && this.ledge.isEmpty && this.shown.ledge.isEmpty && !this.crumbs.length && !this.air.length; }
  show() { this.shown = {coat: this.coat.copy(), ledge: this.ledge.copy()}; this.shownFor = 0; }

  // `room` is how far the window reaches left of the cat.
  step(dt, {asleep, alert, ear = 0, pile, room}) {
    this.clock += dt;
    this.falling = asleep;
    this.fallingFor = asleep ? this.fallingFor + dt : 0;
    if (this.shed) {
      this.shed.age += dt;
      if (alert > .02) this.shed.lying = false;
      if (this.shed.age >= (this.shed.shakes ? SHAKE : SLIDE)) this.shed = null;
    } else if (alert > .02 && !this.coat.isEmpty) {
      this.shed = {coat: this.coat.copy(), shakes: this.coat.mean(30, 140) >= THIN, lying: false, age: 0};
      this.coat = newCoat();
      this.show();
    }
    this.crumbs.forEach(c => { c.age += dt; });
    this.crumbs = this.crumbs.filter(c => crumbSize(c) > 0 && flightFade(flight(c.age, c).y) > 0);
    this.settles = this.falling && !this.shed && alert <= .02;
    if (!this.falling) this.ledge.melt(dt * LEDGE_FULL / pace.melt);
    this.shownFor += dt;
    if (this.shownFor >= .25 && !(this.ledge.isEmpty && this.shown.ledge.isEmpty && this.coat.isEmpty && this.shown.coat.isEmpty)) this.show();
    this.twitch(ear, pile);
    this.fly(dt, pile, room);
  }
  fly(dt, pile, room) {
    const perSecond = this.fallingFor > 0 ? pace.most * Math.min(1, Math.max(.12, this.fallingFor / pace.thicken)) : 0;
    this.due = perSecond > 0 ? this.due + dt * perSecond : 0;
    for (; this.due >= 1; this.due--) this.air.push(this.flake(pile, room, this.clock));
    const down = f => f.born + f.life <= this.clock;
    this.air.forEach(f => { if (!f.landed && down(f)) { f.landed = true; this.land(f, room); } });
    this.air = this.air.filter(f => this.clock - f.born < f.life + f.rest);
  }
  flake(pile, room, born) {
    const pick = (a, b) => a + (b - a) * this.random();
    let x = pick(LEFT, RIGHT);
    while (this.random() > density(x)) x = pick(LEFT, RIGHT);
    const size = this.random(), inFront = this.random() < IN_FRONT, on = pile && pile.lying(x, this.shown.coat);
    let y = LEDGE + 48, ground = 'nothing';
    if (on) [y, ground] = inFront ? [LEDGE, 'nothing'] : [on.top, 'cat'];
    else if (x >= -room && x <= CORNER_X) [y, ground] = [LEDGE - this.ledge.height(x), 'ledge'];
    const radius = .9 + 1.5 * size * size, top = LEDGE - 170, speed = pick(17, 34);
    return {x, top, ground, speed, sway: pick(2, 6), phase: pick(0, 2 * Math.PI), radius, born,
      life: (Math.max(y - radius, top + 10) - top) / speed, rest: ground === 'nothing' ? 0 : .6};
  }
  // As if it had been snowing for a while: a reader arrives to flakes in the air, not to an empty sky.
  fillSky(pile, room, seconds = 9) {
    for (let t = 0; t < seconds; t += 1 / pace.most) {
      const f = this.flake(pile, room, this.clock - t);
      if (t < f.life) this.air.push(f);
    }
  }
  land(f, room) {
    const x = flakeAt(f, f.life).x;
    const share = (deep, seconds) => deep * WIDTH / (pace.most * seconds) * f.radius * f.radius / MEAN_SQUARE;
    if (f.ground === 'cat' && this.settles) this.coat.land(x, share(FULL, pace.coat * (1 - IN_FRONT)), () => FULL);
    else if (f.ground === 'ledge' && this.falling) {
      this.ledge.land(x, share(LEDGE_FULL, pace.ledge), at => LEDGE_FULL * density(at)
        * (1 + .13 * Math.sin(at * .085 + .6) + .07 * Math.sin(at * .21 + 2)) * ease((at + room) / 8) * ease((CORNER_X - at) / 8));
    }
  }
  // The pointer went from a to b, in cat units, and brushes off what it goes through.
  brush(a, b, seconds, pile) {
    if ((this.coat.isEmpty && this.ledge.isEmpty) || seconds <= 0 || Math.hypot(b.x - a.x, b.y - a.y) <= .2) return;
    const lying = this.ledge.copy(), coat = this.shown.coat;
    const off = [...this.coat.brush(a, b, seconds, x => pile.lying(x, coat)),
      ...this.ledge.brush(a, b, seconds, x => ({top: LEDGE - lying.height(x), floor: LEDGE}))];
    if (!off.length) return;
    this.show();
    const push = v => Math.min(Math.max(v / seconds * .25, -110), 110);
    for (const piece of off) {
      this.brushed += piece.area;
      if (this.brushed <= CRUMB) continue;
      this.brushed = 0;
      const seed = ++this.thrown * 7, r = n => hash(seed + n);
      this.throwUp({x: piece.x, y: piece.y, vx: push(b.x - a.x) + 50 * (r(1) - .5),
        vy: -30 - 60 * r(2) + Math.min(0, push(b.y - a.y)), r: .8 + 1.5 * r(3) * r(4), life: Infinity, age: 0});
    }
  }
  // An ear flicks in its sleep: some of the snow around it jumps off, the rest goes along with the ear.
  twitch(ear, pile) {
    const side = Math.abs(ear) <= .2 ? 0 : Math.sign(ear), was = this.ear;
    this.ear = side;
    if (!side || side === was || !this.settles || this.coat.isEmpty) return;
    const shows = pile.heights(this.coat.copy()), {loose} = pile.ear(side);
    const off = this.coat.loosen(loose.map((v, i) => shows[i] >= .35 ? v : 0));
    if (off <= 0) return;
    this.show();
    const from = loose.flatMap((v, i) => v > .28 && shows[i] >= .35 ? [i] : []), count = Math.min(5, Math.max(1, Math.trunc(off / 6)));
    for (let n = 0; n < count && from.length; n++) {
      const seed = ++this.thrown * 7, u = m => hash(seed + m), i = from[Math.trunc((n + u(0)) / count * from.length)];
      this.throwUp({x: pileX(i), y: pile.floor[i] - shows[i] * (.55 + .45 * u(1)), vx: side * (24 + 55 * u(2)),
        vy: -25 - 45 * u(3), r: .9 + Math.min(1.1, off / 20) * u(4), life: .42 + .22 * u(5), age: 0});
    }
  }
  throwUp(crumb) { this.crumbs = [...this.crumbs, crumb].slice(-MOST_CRUMBS); }
  pose(pose) { return this.shed && this.shed.shakes ? shaken(pose, this.shed.age, this.shed.lying) : pose; }
}
const crumbSize = c => c.r * Math.min(1, Math.max(0, (c.life - c.age) / .18));
const flakeAt = (f, age) => ({x: f.x + f.sway * Math.sin(f.phase + age * 1.3), y: f.top + f.speed * age});

const color = (hex, a) => `rgba(${hex >> 16 & 255},${hex >> 8 & 255},${hex & 255},${a})`;
// Snow along a line of points: how high it lies at each and how far it reaches down over what bears it.
function paint(g, snow, rimBelow) {
  const band = (fill, up, down) => {
    g.beginPath();
    snow.forEach(s => g.lineTo(s.x, s.floor - up(s.height, s.over)));
    for (let i = snow.length - 1; i >= 0; i--) g.lineTo(snow[i].x, snow[i].floor + snow[i].over + down(snow[i].height));
    g.closePath();
    g.fillStyle = fill;
    g.fill();
  };
  const rim = h => Math.min(.55, h * .3);
  band(color(0x8FA9C4, .75), h => h + rim(h), h => rimBelow ? rim(h) : 0);
  band('#fff', h => h, () => 0);
  for (let k = 1; k <= 6; k++) {
    const part = k / 8;
    band(color(0xB9CFE6, .12), (h, over) => (h + over) * part + .45 * over * (1 - part) - over, () => 0);
  }
}
function paintCoat(g, floor, heights) {
  let run = [];
  const flush = () => {
    if (run.length > 4) paint(g, run.map(i => ({x: pileX(i), floor: floor[i], height: heights[i], over: overFur(i, heights[i])})), true);
    run = [];
  };
  heights.forEach((h, i) => {
    if (h <= .05 || floor[i] === null) { flush(); return; }
    if (run.length && Math.abs(floor[run[run.length - 1]] - floor[i]) > 9) flush();
    run.push(i);
  });
  flush();
}
function loose(g, p, r) {
  const fade = flightFade(p.y);
  if (fade <= 0) return;
  for (const [fill, size] of [[color(0x8FA9C4, .35 * fade), r + .4], [`rgba(255,255,255,${.96 * fade})`, r]]) {
    g.beginPath(); g.arc(p.x, p.y, size, 0, 2 * Math.PI); g.fillStyle = fill; g.fill();
  }
}

// The window's top edge, behind the cat.
function drawLedge(g, snow) {
  const ledge = snow.shown.ledge;
  if (!ledge.isEmpty) paint(g, Array.from(ledge.heights, (height, i) => ({x: ledge.x(i), floor: LEDGE, height, over: 0})), false);
}

// What MeltyCat.draw lays over the body and the head: the coat, or what is left of it while it comes off.
function onCat(snow, pose, pile) {
  if (!snow.lying) return undefined;
  if (!snow.shed) {
    const {floor, heights} = pile.flicked(pile.heights(snow.shown.coat), pose.earTwitch);
    return {head: g => paintCoat(g, floor, heights)};
  }
  const {coat, shakes, age} = snow.shed, whole = pile.heights(coat);
  const left = whole.map((h, i) => h * (shakes ? 1 - ease((age - pile.letGo[i]) / .13)
    : 1 - ease(age / SLIDE * 1.3 - .3 * hash(Math.floor(i / 14)))));
  return {
    body: g => paintCoat(g, pile.floor, left.map((h, i) => pile.onHead[i] ? 0 : h)),
    // The head carries its own share as it lifts and shakes.
    head: g => {
      const now = MeltyCat.stockHead(pose, 0, pile.spec.isLonghair);
      g.save();
      g.translate(now.center.x, now.center.y);
      g.rotate((now.angle - pile.rest.angle) * Math.PI / 180);
      g.translate(-pile.rest.center.x, -pile.rest.center.y);
      paintCoat(g, pile.floor, left.map((h, i) => pile.onHead[i] ? h : 0));
      g.restore();
    },
  };
}

// In front of everything: clumps off a shaking cat, crumbs off the pointer, and the falling flakes.
function drawAir(g, snow, pile, alpha = 1) {
  if (snow.shed) {
    const {coat, shakes, age} = snow.shed, push = shakes ? 1 : .12;
    pile.clumps(coat).forEach((c, n) => {
      const t = age - c.at;
      if (t > 0 && (shakes || n % 5 === 0)) loose(g, flight(t, {...c, vx: push * c.vx, vy: push * c.vy}), c.r);
    });
  }
  snow.crumbs.forEach(c => loose(g, flight(c.age, c), crumbSize(c)));
  for (const f of snow.air) {
    const age = snow.clock - f.born, whole = f.life + f.rest, p = flakeAt(f, Math.min(age, f.life));
    g.globalAlpha = alpha * Math.max(0, Math.min(1, age / (.09 * whole), (whole - age) / .35));
    for (const [fill, r] of [['rgba(128,153,184,.4)', f.radius * 22 / 17], ['rgba(255,255,255,.96)', f.radius]]) {
      g.beginPath(); g.arc(p.x, p.y, r, 0, 2 * Math.PI); g.fillStyle = fill; g.fill();
    }
  }
  g.globalAlpha = 1;
}

return {Snow, Pile, Bed, drawLedge, onCat, drawAir, shaken, pace};
})();
