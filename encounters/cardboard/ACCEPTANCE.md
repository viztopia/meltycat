# Box acceptance (v0.7.5)

Each build passes these on its own platform, in a real build. Report the platform, OS, display scale, commit, the
test command and its result, and what couldn't be checked. Recordings carry video only: no audio track.

| # | Scenario | Pass |
| --- | --- | --- |
| B1 | The replays in `reference/golden.json` (CONTRACT 6) | All seven scenarios match within 2e-3; events and end states exactly |
| B2 | Try, then touch nothing | Box walks in, three bites, three pairs of holes, box fades out by 12.63 s; no paper cats; the cat eases back |
| B3 | Try, press the box after the first bite and before the third | The box stays put and keeps its holes; the auto clock stops; feeding fills the rest |
| B4 | Hold still, move only up and down, then drag back over holed cells | No new holes; holes move with the paper; a holed cell is never bitten again |
| B5 | A fast sweep across several cells; let go before contact | No row of holes; a cancelled bite leaves none |
| B6 | Fill a box and keep holding, then let go | Nothing changes while held; one next box on release: 3 → 4 → 5 → 6, each with fresh holes |
| B7 | Fill six and let go | The box keeps its length and rests clear of the face; exactly six paper cats; then it fades out |
| B8 | A perch with room for only four (or five) cells | The visit stops at four (five): that many paper cats |
| B9 | Take the box, then stop: once holding still, once after letting go | 20 s held still or 6 s untouched: the box packs up and fades; the cat eases back |
| B10 | Click, scroll and select beside the box during a visit | They reach the window underneath; the foreground app never changes, also while dragging |
| B11 | Lock, screen sleep, Reduce Motion, perch lost, perch too narrow, switch off during a sleep visit | The visit ends, the hold is dropped, no half bite is kept, the cat is handed back |
| B12 | The box on, the crab on and off, the cat left asleep | Visits come on the shared roll (CONTRACT 1); switching the box on makes it come next; the cooldown follows its exit |
| B13 | The Encounters window | The row as in CONTRACT 7, on by default on a fresh install; Try works with the switch off |
| B14 | Sound | No audio is loaded or played anywhere in the visit; no sound setting |
| B15 | Scaled and mixed displays (Retina, 125 % / 150 %, two screens) | Mouth meets paper, no distortion, the grab area follows the drawn box |
