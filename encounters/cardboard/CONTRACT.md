# Box / 纸箱 (v0.7.5)

A built-in Encounter since v0.7.5. A cardboard box turns up and the cat bites a row of holes into it. While it bites,
you can take the box and feed it to the cat yourself, cell by cell. Each box you fill comes back one cell longer, up
to six. The six holes then fold up into six paper cats. It is silent.

The game and its look began as a browser prototype ("多订了", silent v2). This folder holds that reference and the
changes MeltyCat made to it. Platform rules are in [`../CONTRACT.md`](../CONTRACT.md), cited here as *root* with their
section number. Changing this folder takes a PR that both sides review, as for the root.

| File | What it is |
| --- | --- |
| `CONTRACT.md` | This file: when it comes, the visit, the hand on the box, the look, the window |
| `ACCEPTANCE.md` | The scenarios both builds must pass |
| `reference/score.js`, `hybrid.js`, `art.js` | The browser reference: the authored scenes, the one desk interaction, the drawing |
| `reference/CHANGES.md` | Every way MeltyCat differs from the original reference |
| `reference/golden.mjs`, `golden.json` | The generator and the replays each build checks its port against (section 6) |

There is no Encounter file: the box is native code in each build, like the crab's renderer. Its values are the
reference's. Nothing here is open to imported files (root 3.7).

## 1. When it comes

- **Try** (root 6.2) plays it at once, whether its switch is on or off. Try starts the automatic visit (section 2).
- **While the cat sleeps.** Until slots arrive in 0.8, the box and the crab share the crab's idle roll and cooldown (root
  3.3, the crab's values):
  - When the roll hits and only one of them fits, that one comes.
  - When both fit, whichever was switched on most recently comes. Switching the box on also makes the next roll a sure
    hit, as for the crab. Otherwise a fair coin decides.
  - With the crab off, the box rolls on its own with the same values.
  - The box's exit starts the shared cooldown, as every guest's does.
- **Fits** means the perch has room for at least three cells (section 4).
- **One at a time** (root 5.5): never beside the crab or a Scripted Encounter.
- A visit that came to a sleeping cat follows root 3.2.2. Ordinary input doesn't end it. A real interruption (root 4.5),
  or switching the box off, sends it home.

## 2. The visit

All times are seconds; positions are cat units, y down, with the window's lip at y = 72.

1. **Auto.** The box walks in and the cat wakes and bites exactly three times (about 3.59, 4.49 and 6.13 s), leaving
   three pairs of holes. The box then leaves, and at 12.63 s the visit is over. No paper cats, and no box grows.
2. **Taking the box.** From 1.13 s until the third bite lands, a press on the box (section 3) takes it.
   - The automatic clock stops.
   - The box stays where it is drawn and keeps the holes already made.
   - The box becomes a three-cell box in the hand.
   - A press after the third bite does nothing; Try again starts a new visit.
3. **Feeding.** Only the hand that took the box moves it, and only left and right.
   - A cell whose goal crosses the cat's mouth starts a bite.
   - The bite makes holes only if, 0.071 s later, the cell is still within 11.8 of the mouth.
   - The rest are the reference's rules:
     - a holed cell is never bitten again;
     - a move of more than 17.8 in one step, or faster than 158 per second, bites nothing;
     - two crossings in one step bite nothing;
     - after a bite starts, the next waits 0.304 s;
     - a cancel before contact leaves no holes.
4. **Next box.** A full box waits until the hand lets go. Then it leaves and one a cell longer arrives (1.22 s): 4, then 5,
   then 6.
5. **Ending.** The box limit is 6, or less if there is no room (section 4). Filling and releasing a box at the limit
   ends the visit:
   - The box rests where the three-cell box arrives, at x = −53, and keeps its full length.
   - Each pair of holes folds up into a paper cat: exactly as many cats as cells.
   - Then the box leaves.
6. **Nobody touches it.** A box that nobody holds and that hasn't moved for 6 s, or that is held without moving for 20 s,
   packs up and goes (0.6 s). A bite in progress or a full box waiting for release doesn't time out.
7. **Exits fade.** The auto box, the finished box and a box that packs up all fade as they slide away. A visit ended
   early (root 5.4) fades with the cat's return to its own pose.

The cat's pose is the reference's while the box is out, eased in and out over 0.35 s from the cat's own pose. Two pose
fields carry it, and both builds' renderers support them:

- `headNudge` (x, y, angle) is added to the head after it is placed, wherever the head is placed.
- `tailBrace`, when set, replaces the brace the tail is drawn with.

## 3. The hand on the box

- The cat's overlay stays click-through and never takes focus. Only the box's grab area takes the mouse, and only
  while the box can be taken or is held. The grab area is x from `box.x − 54 − extra` to `box.x + 54`, and y from
  `35.6 − 16.3·flap + box.y` to `73 + box.y`.
- A press there takes the box. A drag moves it; letting go releases it.
- If the button comes up unseen, or the capture is lost, the hold is cancelled.
- While the box is held, its mouse motion is neither a hunt shake nor petting (root 4.5).
- No global mouse or keyboard monitor and no new permission. There is no Esc: the overlay never takes the keyboard.

## 4. Room

The room is the space left of the cat on its perch window, never past the window's or the screen's left edge, in cat
units. A box of n cells needs

`needed(n) = max(60 + 27(n−3) − home(n), 43 + 17/8 + 27(n−3) + 53) + 2`, with `home(n) = −53 + 14.9(n−3)`.

That is 115, 127.125, 154.125 and 181.125 for 3 to 6 cells.

- The limit of a visit is the largest n that fits when it starts.
- With less than `needed(3)`, it doesn't come, and Try does nothing.
- If the room shrinks below the current box during a visit, the visit ends early.
- The overlay reaches up to 300 left of the cat while the box is out; a box walking in from further away is clipped
  at that edge.

## 5. Look

The reference's `art.js` in each platform's drawing API, in the same order:

1. the lid and back walls, behind the cat;
2. the cat;
3. the chip on the fang;
4. the front panel with its holes, the paper cats and the flecks, then the fang tips, in front.

The end of the box by the cat is open: only the far end has a wall and a lid wing (`reference/CHANGES.md`). No sound
of any kind.

## 6. Replays

`reference/golden.json` holds seven scenarios generated from the reference: auto, handoffToSix, tooLate, fastSweep,
holdFull, reverse and cancelPending. Each build drives its visit like `golden.mjs` `run()`:

- 60 Hz steps;
- `t = round4(t + 1/60)`;
- a move goes to `x + speed/60`;
- a frame is recorded every 0.1 s.

Each recorded frame must match within 2e-3: box, pose, head nudge, fangs, lock, paper bits, bumps. The events (type, k,
time) and the end state must match exactly. Regenerate with `node reference/golden.mjs` after changing the reference.

## 7. Window and settings

- **Row.** A row after the crab: the closed box as its thumbnail, the name, the built-in badge, a description, when it
  comes, Try and a switch.
  - Name, in the crab's 15 languages: en Box, zh-CN 纸箱, zh-TW 紙箱, ja 段ボール, ko 상자, es Caja, fr Carton, ru Коробка,
    th กล่อง, vi Hộp giấy, de Karton, id Kardus, pt Caixa, tr Kutu, it Scatola.
  - Description (zh): 有个纸箱送上门，小猫会咬上几口。趁它咬的时候抓住纸箱，左右喂到它嘴边。
  - Description (en): A box turns up and the cat bites it. Grab the box while it bites and feed it to its mouth.
  - When it comes: 小猫睡着时 / While the cat sleeps. Other languages use English for now.
- **Switch.** Kept with the other Encounters' switches under the id `cardboard` (root 6.1). A missing value means on.
  It is the only Encounter that starts on. `cardboard` is a built-in id: no imported file may use it.
