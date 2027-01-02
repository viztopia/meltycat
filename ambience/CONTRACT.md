# Ambience contract (v0.9.2)

What is in the air around the cat, shared by the macOS build (`macos/`) and the Windows build (`src/`). An ambience is
always there while it is chosen; an [Encounter](../encounters/CONTRACT.md) comes and goes. An ambience never takes the
stage, asks nothing of the cat's guests, and no guest knows about it.

There is one: snow. Units are cat units unless a time or a pixel is named (cat-local axes, y down, ledge at `y = 72`,
corner at `x = 152`). Values were settled by play-testing on both platforms on 2026-12-24 and, for snow all the time,
2027-01-01. `ease(v) = u²(3 − 2u)` with `u = clamp(v, 0, 1)`.

## 1. Menu and setting

One menu item with a submenu, next to the music item, not in the Settings window: **Ambience** ▸ Snow (While Asleep) /
Snow (Always). The one that is on is checked; choosing it again switches it off. A later ambience is named the same way:
what it is, then when. Brushing (5) comes with both and has no switch of its own.

`ambience` is `none` or `snow`; missing or anything else reads as `none`, so it is off until someone switches it on,
after an update too. `ambienceWhen` is `asleep` or `always`; missing or anything else reads as `asleep`, so whoever had
snow before keeps it as it was.

With reduce motion on there is no snow; the setting is kept. Switching it off clears what lies at once.

## 2. When it snows

- While Asleep: it falls while the cat is asleep, and stops when the cat wakes. If a guest has the stage when the cat
  wakes, it goes on until the stage is free. Always: it never stops.
- 18 flakes a second at its thickest, rising from 12 % of that over the first 12 s.
- Around the cat only: `x` from −230 to 200, density `ease((x + 230) / 150) · ease((200 − x) / 45)`. A flake starts up to
  170 above the ledge (lower if the screen ends sooner), falls at 17–34 a second, sways 2–6 and has a radius of
  `0.9 + 1.5·u²`. Flakes in the air ignore the pointer and never take a click.
- One flake in four over a cat that is asleep falls in front of it and lands on nothing. Over a cat that is up none
  does: it would cross the face.
- On the cat's own perch `x` starts at 40 left of its board, over 40 instead of 150.
- Always: when the cat goes to another window or its perch, the flakes in the air go along at once, as does the snow on
  the edge (3). While the cat is out of sight they stand still, and go on from there.

## 3. What lies

**Only a flake that comes down adds snow, and only where it comes down.** Nothing grows with time.

- Two heaps, each a row of heights: the window's top edge (step 1, 6 deep) and the cat (step 0.5, `x` 0–170, 10 deep).
  A flake's snow is its share by area, so that the cat is covered in about 48 s of full snowfall and the edge in 40.
  It spreads as a bell 2.2 wide; deep snow then slumps smooth, a dusting stays as it fell.
- The heap on the edge ends where the window does and thins with the snowfall. While Asleep it starts anew on another
  window, Always it comes along and what has no place there is gone. It melts over 25 s once the snow stops.
- **On the cat's own perch the edge is the perch itself**, read from its drawing; nothing is set per perch. In each column
  it is the highest painted point with open sky above, and every level (a step of more than 4) is a heap of its own.
  What hangs or stands there narrow and high (at most 22 wide, 10 above either side: cups, cords, knots) is passed over;
  before a back wall it is the board's top. A level of less than 12 bears none. It holds `1 − ease(slope − 0.55)`, and is
  rounded off over 8 at an edge, 4 against what rises beside it.
- The cat's heap lies on its own sleeping outline, whatever it wears. Hollows fill, steep fur holds little, no snow
  stands steeper than 2 : 1. Past the corner it follows the rump to 22 below the ledge. Where
  something worn goes on past 170, the heap thins out to nothing over its last 14.
- Its upper edge is uneven and its lower edge comes down over the fur in patches. Both patterns belong to the place, so
  nothing moves unless snow lands there. With `noise(span, seed)` between −0.5 and 0.5, interpolated by `ease`:
  - upper: `3.4·noise(8.7, 100) + 2.4·noise(3.3, 200) + 1.2·noise(1.45, 400)`, times `min(1, h / 4)`, before the
    2 : 1 rule;
  - lower: `clamp(0.5 + 2.85·ease(0.46 + noise(6.3, 610) + 0.48·noise(2.7, 720)) + 0.95·noise(1.8, 880), 0.15, 3.8)`,
    times `min(1, h / 5)`.
- What is drawn may follow up to a quarter of a second behind, except under the pointer (5) and at an ear (4).

### On the head, wherever it goes

- The cat's heap belongs to the sleeping outline, but is drawn, landed on and brushed where the head now is: the head's
  columns go with every move of it, to music too, the back's stand still. The back's snow is as high as its own columns
  say and runs on under the head, level for 12, to nothing over 4. None lies on the back of an ear.
- What is worn may go further than the head when the cat looks round, as a hood does. The snow keeps to it: each column
  goes to the nearest point of the outline, measured for a look ahead, left, right, up and down and mixed by where the cat
  looks. A heap less than 20 wide moves as one.
- **The far cheek** is under the ear asleep and sticks out while the cat is up, so it has a heap of its own, at most 2.25
  deep: on the outline of a head that is up, turned by 45°, the longest stretch that is neither steep nor snowed on from
  above, at most 18 long.
- It slides off as the cat lies down. With `t = clamp(2(1 − alert), 0, 1)` it is `3t²` further left and `6t²` further
  down, and `ease((alert − 0.5) / 0.23)` as thick. As that falls, a bit comes off every 3.5 of it, the lowest first: left
  at 10–26 and down at 14–38 a second, whole for 0.19 s and gone over 0.32 s. None for a hunt, a shake or a guest.

## 4. The cat clears itself

- **While Asleep: awake means clean.** When the cat wakes, and when a guest takes the stage (6), the coat comes off:
  shaken off in 2 s when it is 2 deep or more on average, sliding off in 0.9 s when it is less. Asleep, the cat keeps its
  eyes shut for it.
- **Always: a little may stay.** Up, the cat and the edge gather snow at a third of the pace, the cat at most 3 deep; once
  it lies down the pace rises back to the full over 20 s. Waking under 6 or more on average it shakes all of it off,
  under less the coat sinks to 3 at 4 a second. A hunt and a guest have it all come off.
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
