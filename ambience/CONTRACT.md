# Ambience contract (v0.8)

What is in the air around the cat, shared by the macOS build (`macos/`) and the Windows build (`src/`). An ambience is
always there while it is chosen; an [Encounter](../encounters/CONTRACT.md) comes and goes. An ambience never takes the
stage, asks nothing of the cat's guests, and no guest knows about it.

v0.8 has one: snow. Units are cat units unless a time or a pixel is named (cat-local axes, y down, ledge at `y = 72`,
corner at `x = 152`). Values were settled by play-testing on both platforms on 2026-12-24.

## 1. Menu and setting

One menu item with a submenu, next to the music item, not in the Settings window: **Ambience** ▸ Snow, which is checked
while it is on. Brushing (5) comes with it and has no switch of its own. The setting is `none` or `snow`; missing or
anything else reads as `none`, so it is off until someone switches it on, after an update too.

With reduce motion on there is no snow; the setting is kept. Switching it off clears what lies at once.

## 2. When it snows

- It falls while the cat is asleep, and stops when the cat wakes. If a guest has the stage when the cat wakes, it goes
  on until the stage is free.
- 18 flakes a second at its thickest, rising from 12 % of that over the first 12 s.
- Around the cat only: `x` from −230 to 200, density `ease((x + 230) / 150) · ease((200 − x) / 45)`. A flake starts up to
  170 above the ledge (lower if the screen ends sooner), falls at 17–34 a second, sways 2–6 and has a radius of
  `0.9 + 1.5·u²`. Flakes in the air ignore the pointer and never take a click.
- One flake in four over the cat falls in front of it and lands on nothing.

## 3. What lies

**Only a flake that comes down adds snow, and only where it comes down.** Nothing grows with time.

- Two heaps, each a row of heights: the window's top edge (step 1, 6 deep) and the cat (step 0.5, `x` 0–170, 10 deep).
  A flake's snow is its share by area, so that the cat is covered in about 48 s of full snowfall and the edge in 40.
  It spreads as a bell 2.2 wide; deep snow then slumps smooth, a dusting stays as it fell.
- The heap on the edge ends where the window does and thins with the snowfall. It starts anew on another window, and
  melts over 25 s once the snow stops.
- The cat's heap lies on its own sleeping outline, whatever it wears. Hollows fill, steep fur holds little, no snow
  stands steeper than 2 : 1. Past the corner it follows the rump to 22 below the ledge.
- Its upper edge is uneven and its lower edge comes down over the fur in patches. Both patterns belong to the place, so
  nothing moves unless snow lands there. With `noise(span, seed)` between −0.5 and 0.5, interpolated by `ease`:
  - upper: `3.4·noise(8.7, 100) + 2.4·noise(3.3, 200) + 1.2·noise(1.45, 400)`, times `min(1, h / 4)`, before the
    2 : 1 rule;
  - lower: `clamp(0.5 + 2.85·ease(0.46 + noise(6.3, 610) + 0.48·noise(2.7, 720)) + 0.95·noise(1.8, 880), 0.15, 3.8)`,
    times `min(1, h / 5)`.
- What is drawn may follow up to a quarter of a second behind, except under the pointer (5) and at an ear (4).

## 4. The cat clears itself

- **Awake means clean.** When the cat wakes, and when a guest takes the stage (6), the coat comes off: shaken off in 2 s
  when it is 2 deep or more on average, sliding off in 0.9 s when it is less. Asleep, the cat keeps its eyes shut for it.
- **An ear that flicks in its sleep** sheds a little around that ear only: half the snow, at most 3 deep, less toward the
  sides, and one to five bits fly outward and are gone within 0.64 s. What is left goes with the ear.

## 5. The pointer brushes

Moving the pointer through lying snow brushes it off, on the edge and on the cat. It has nothing to do with whether the
cat wakes and is not petting; the edge can be brushed while the cat is up.

- It reaches 7 around the pointer's tip and takes off everything above its lowest point there, by
  `1 − exp(−t / 0.02 s)` of it for the time `t` it touches a column. A quick crossing leaves a mark, a slow stroke clears.
- The whole way since the last frame counts, in cat units, so a window dragged along with the pointer brushes nothing. A
  pointer at rest digs no hole.
- After each stroke the snow slumps, as when a flake lands, from 5 before to 5 behind it. Falling flakes fill it in.
- One bit of snow flies up for every 5 square units brushed off, at most 60 at a time, along with the pointer's motion.

`replays/brush.json` has strokes over an even heap and the heights both builds must end up with.

## 6. Guests

The rule is the stage's, not the snow's: [Encounters contract, 5.6](../encounters/CONTRACT.md). While a guest is out,
flakes go on falling and lie on the edge, none stays on the cat.
