// The workbench pages' halftone: dots on a 45° grid, largest at the top left and shrinking to nothing across the page. The dots
// stay put; the paper and the dots breathe together, slowly, through soft pairs of colours, ten seconds from one pair to
// the next. With reduced motion the page stays on the first pair.
const still = matchMedia('(prefers-reduced-motion: reduce)');
const PAIRS = [ // [paper, dots]
  [[251, 245, 238], [244, 166, 150]], // warm paper, peach
  [[251, 242, 243], [238, 152, 176]], // blush, pink
  [[246, 243, 251], [182, 164, 232]], // lavender mist, lavender
  [[234, 243, 252], [110, 168, 232]], // sky mist, sky
  [[235, 247, 238], [104, 190, 140]], // mint, leaf
  [[251, 247, 232], [236, 192, 112]], // butter, honey
], PAIR_SECONDS = 10;
function tint(t) {
  const p = (t / PAIR_SECONDS) % PAIRS.length, i = Math.floor(p), k = (1 - Math.cos((p - i) * Math.PI)) / 2;
  const a = PAIRS[i], b = PAIRS[(i + 1) % PAIRS.length];
  return [0, 1].map(m => a[m].map((v, n) => Math.round(v + (b[m][n] - v) * k)));
}
let dotsAt = 0;
function halftone(ms = 0) {
  const c = document.getElementById('halftone'), d = devicePixelRatio || 1, W = innerWidth, H = innerHeight;
  if (c.width !== Math.round(W * d) || c.height !== Math.round(H * d)) { c.width = Math.round(W * d); c.height = Math.round(H * d); }
  const g = c.getContext('2d');
  g.setTransform(d, 0, 0, d, 0, 0);
  const [paper, dots] = tint(ms / 1000);
  g.fillStyle = `rgb(${paper.join(',')})`;
  g.fillRect(0, 0, W, H);
  g.fillStyle = `rgba(${dots.join(',')},.42)`;
  const step = 16, max = step * .4, reach = (W + H) * .62;
  g.beginPath();
  // Rows half a step apart, every other one shifted half a step: a square grid turned 45°.
  for (let j = 0, y = 0; y <= H + step; j++, y += step / 2) {
    for (let x = (j % 2) * step / 2; x <= W + step; x += step) {
      const f = 1 - (x + y) / reach;
      if (f <= 0) break;
      const r = max * Math.pow(f, 1.35);
      if (r < .35) continue;
      g.moveTo(x + r, y); g.arc(x, y, r, 0, Math.PI * 2);
    }
  }
  g.fill();
  const wall = document.getElementById('wall');
  if (wall) wall.style.color = `rgb(${dots.join(',')})`;
}
// The colour moves so slowly that a few redraws a second look continuous.
function breathe(ms) {
  if (still.matches) { halftone(0); return; }
  if (ms - dotsAt > 200) { dotsAt = ms; halftone(ms); }
  requestAnimationFrame(breathe);
}
requestAnimationFrame(breathe);
addEventListener('resize', () => { if (still.matches) halftone(0); });
