# Drawing a perch for meltycat

A perch is the board the cat brings along when it has no window to lie on: as a rule a plank on two cords, held by two
suction cups. The cups and cords may be left out: a board on its own will do, like Sisal and Live Edge.
A perch file is JSON with the extension `.meltyperch`. Answer with the JSON only.

```json
{
 "format": "meltycat-perch",
 "formatVersion": 1,
 "name": "Maple",
 "author": "you",
 "shapes": [
  {"color": "#EAD7B7", "path": "M -48 72 L 146 72 ... Z", "stroke": "#AE9369", "strokeWidth": 1}
 ]
}
```

Shapes are drawn in order, back to front, all behind the cat. Up to 200.

- `color`: `#RRGGBB` or `#RRGGBBAA`.
- `path`: SVG path data with M, L, H, V, C, Q and Z. Overlapping parts of one path cut holes in each other, so draw
  crossing things as separate shapes.
- `stroke`, `strokeWidth`: a line along the edge, 0.1 to 6. Optional.

## Colourways

To offer the same drawing in other colours too, add `colorways`, 1 to 6 of them. The Skins page on meltycat.app shows
them as buttons, and the one picked is the one taken home; the app draws the colours in `shapes`.

```json
"colorways": [
 {"name": {"en": "Walnut", "zh-CN": "胡桃木"}, "colors": {"#EAD7B7": "#8D6247", "#AE9369": "#553726"}}
]
```

- `name`: up to 20 characters, or one for each language as above.
- `colors`: what each colour of the drawing turns into, fills and outlines alike, written as in `shapes`. One left out
  stays as it is. So give things that should change apart from each other colours of their own in `shapes`.
- Remember the lighter and darker shades: they change only if they are listed too. Two or three palettes that look
  clearly different are plenty.

## Where things go

Units are the cat's own, y pointing down. Nothing outside x -64 to 162, y -44 to 132 is drawn.

- The board: x -54 to 152, y 72 to 106. Its top edge must be at y 72, because that is where the cat lies.
- The cat lies over the right end: its head covers x 5 to 95 above the board, its haunch x 137 to 168. What you want seen
  belongs at the left end, x -54 to 5.
- The cups: centred on (-44, -24) and (144, -24), about 11 in radius.
- The cords: from the cups down to the board's top edge, near x -40 and 140.

## What looks right

- Flat colours, no shadows and no gradients. The board is seen straight on: a flat front and a lighter strip 5 units
  high along its top.
- Keep it plain, so the cat stays the thing one looks at. One accent is enough. Put detail only where the cords meet
  the board.
- Outlines are a darker shade of the fill, 0.5 to 1.2 wide.
