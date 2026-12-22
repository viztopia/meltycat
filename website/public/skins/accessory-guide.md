# Drawing a MeltyCat accessory

MeltyCat is a small cat that lives on the edges of your windows. On meltycat.app/skins people dress it from a
wardrobe. You are drawing one new thing for that wardrobe: a hat, a hair clip, a collar, a cape, a tail ribbon.

The cat is drawn about 100 pixels tall, so an accessory reads by its outline and two or three flat colours. Bold
shapes, a light and a dark tone of each colour, no tiny details. An outline or a fade can help a shape read, used sparingly.

## What to reply with

One JSON object, and nothing after it:

```json
{
  "name": "Star clip",
  "slot": "face",
  "roles": {"main": "#F0C24B"},
  "anchor": [-20, -26],
  "tilt": true,
  "shapes": [
    {"c": ["main", -0.2], "d": "M -24 -30 L -16 -30 L -18 -22 Z"},
    {"c": "main", "d": "M -23 -29 L -17 -29 L -19 -23 Z"}
  ]
}
```

| Key | | |
|---|---|---|
| `name` | yes | What it is, up to 40 characters |
| `slot` | yes | Where it goes: `head`, `face`, `neck`, `back`, `tail` or `eyes`. This only decides where it sits and what it moves with |
| `roles` | yes | 1 to 3 named colours, `#RRGGBB`. Names are lowercase letters and digits, such as `main`, `trim`, `gem`. People can recolour each role. A fourth, named `line`, may hold an outline colour |
| `colorways` | no | 1 to 6 more palettes for the same drawing, which people pick with one click. Below |
| `shapes` | yes | 1 to 40 shapes, drawn in order, later ones on top |
| `anchor` | no | `[x, y]`, the point it grows, shrinks and turns around. Put it where the thing touches the cat |
| `tilt` | no | `true` if people may turn it (hats, glasses, clips, flowers) |
| `over` | eyes only | `true`: the item sits on the cat's own eyes instead of replacing them, such as lashes or a sparkle. Below |
| `at` | tail only | Which tail segment it is tied to, 6 (near the body) to 22 (near the tip) |
| `from` | no | Leave it out for something new. If you were given an item to change and it has `from`, keep it as it is |

Each shape:

| Key | | |
|---|---|---|
| `c` | yes | Its colour: a role name, or `[role, tone]` with tone from -1 to 1. `["main", 0.2]` is main mixed 20% toward white, `["main", -0.2]` 20% toward black |
| `d` | yes | An SVG path with absolute commands only: `M`, `L`, `C`, `Q`, `Z`. No `H`, `V`, `A` or lowercase. Every number within ±200 |
| `layer` | no | `"back"` puts the shape behind the head (for the back of a collar, the far side of a scarf) |
| `asleep` | neck only | The same path where it sits while the cat sleeps: every point moved by (+2.5, −7) |
| `lift` | face only | `true`: the shape stands off the face with the others marked so; `"arm"`: it joins them at one end and comes back to the face at the other. Below |
| `dome` | face only | The shape's own depth: `{"center": [x, y], "radius": [rx, ry], "height": h, "base": b}`, radii at least 1, `height` and `base` 0 to 30. Not with `lift`. Below |
| `to` | no | A fade: the shape runs from `c` at its top to this colour at its bottom. Written like `c`, so it follows the role when recoloured: `["main", -0.3]` |
| `line` | no | An outline along the shape's edge, written like `c`; usually a darker tone of the shape's own role, such as `["main", -0.6]` |
| `lw` | no | The outline's width, 0.2 to 3; 0.8 if left out, the width of the cat's own outline |
| `pupil` | eyes only | `true`: the shape moves with the pupil as the cat looks around |
| `closed` | eyes only | `true`: the shape is drawn only while the eye is shut, instead of the open eye |
| `braced` | no | The same path where it sits while the cat hunts. Eyes: the hunting pupil, such as a pupil opening wide |

A path may hold several closed parts; overlapping parts are filled even-odd, so a circle inside a circle makes a ring.

## Colourways

`roles` is the item's own palette. To offer it in other colours too, add `colorways`; the shapes stay as they are:

```json
"roles": {"main": "#C8303A", "trim": "#E3B04B"},
"colorways": [
  {"name": {"en": "Blue", "zh-CN": "蓝"}, "colors": {"main": "#27458F", "trim": "#E3B04B"}},
  {"name": "Silver", "colors": {"main": "#5A6FA8", "trim": "#C9D0DC"}}
]
```

Each has a `name`, up to 20 characters or one for each language, and `colors` with a colour for every role, `line` too if
there is one, even those that stay the same. No two may be alike, nor the same as `roles`. Two or three that look clearly
different are plenty. Write shades as tones of a role, such as `["main", -0.2]`, so they change with it.

## Where things are

**Head and face** (`head`, `face`) and **neck** are drawn in head space: origin at the centre of the face, x to the
right, y down, in the cat's own units. The skull top is near y −23, the ear tips near (−21, −42) and (31, −38), the
eyes at (−13.6, −1) and (13.6, −1), the chin near y 27. The cat's head turns and tips; things in head space go with it.

- `head` is for things that sit on top of the skull: hats, crowns, berets. A hat's brim should sit near y −24 and run
  from about x −16 to x 28. The site gives every head item a gentle dome so it turns with the head as one piece.
  Its top should be no higher than y −55: when the cat stretches up to hunt, the app's window cuts off anything above.
- `face` is for things on the face or by the ears: glasses, clips, flowers, bows, blush. A face shape lies on the
  curved face like a sticker, which suits blush, a painted mark or a shadow cast on the face. Mark the shapes that
  stand in front of the face `"lift": true`: the site puts all of them on one gentle dome a little in front of the
  eyes, highest in the middle, so they turn with the head as one piece. Mark a long part that runs from that piece back
  to the face `"lift": "arm"`, such as a glasses' arm or a mask's strap: it starts as high as the piece where they meet
  and comes down to the face at its far end, so it stays joined and its tip stays on the head. For glasses: rims,
  lenses and bridge `true`, each arm `"arm"`, and a shadow on the face nothing.
  Something that sticks out toward the viewer, like a carrot nose or a beak, is drawn as it looks with the head
  straight on and built of pieces, each with a `dome` of its own. A piece with a `base` moves as one stiff piece that
  far in front of the head's middle; the front of the face is about 16 there and less toward its edge,
  16·√(1 − (x/32)² − (y/30)²). As the head turns sideways its points stand out a further `height` over the dome's
  ellipse, the most at its centre; as it tips up and down only `base` counts. Pieces further out swing further than
  near ones, so the thing looks solid. Overlapping discs, shrinking toward the tip and each with a larger `base` and
  `height`, make a cone; a slightly larger dark disc under each, all drawn before the coloured ones, gives the whole
  one edge. Without a `base` a piece rises from the face itself.
- `neck` is for collars, bow ties and scarves. The neck is near y 24 to 30, from about x −16 to x 22.

**Back** (`back`) is drawn on the body, in the cat's canvas units. The cat lies facing left: the shoulders are near
(84, 46), the top of the back runs at about y 44 from x 90 to x 140. A capelet spans roughly x 82 to 142, y 41 to 80.
When the cat crouches to hunt, the site bends back items with the back.

**Tail** (`tail`) items are tied to one tail segment, `at`, and turn with it: x runs along the tail toward the tip, y
across it. The tail is about ±4.6 wide, so a band is about `M -2 -4.8 L 2 -4.8 L 2 4.8 L -2 4.8 Z`.

**Eyes** (`eyes`) replace the cat's own eyes: the item draws the whole eye, iris, pupil and shine. They are in eye
units: the right eye's centre at the origin, x toward its outer corner, y down; the cat's own iris is an ellipse about
9.7 wide and 9.1 tall in radius. The left eye is a mirror copy. Draw from the back: a dark rim, the iris (a fade
reads well), the pupil and its shine with `pupil`, a catchlight, an upper lid line that may flick out past x 10, and
one or two `closed` shapes for the shut eye: a lash line around y 0 from x −10 to x 10, which the cat bends as it
smiles or sleeps. Eyes have no `anchor`, `tilt`, `layer`, `lift`, `dome` or `asleep`, and at most 32 shapes.

With `"over": true` the item draws only what it adds, over the cat's own eyes, which keep their colour: lashes along
the top of the iris (y about −9 at x 0, reaching past x 10 at the outer corner), a sparkle with `pupil`, or lashes on the
shut eye with `closed`, hanging below the lid line. Several such items can be worn at once, over a full pair or none.

## Checks

The site checks the reply before the cat wears it, and the gallery checks it again: the keys above and no others,
1 to 3 roles, up to 6 colourways, 1 to 40 shapes (32 for eyes), absolute paths within ±200. Two examples from the
built-in wardrobe follow.
