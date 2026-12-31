# meltycat.app

The website. `public/` is served as is by Cloudflare Pages (no build step, deploys on every push to `main`).

## The cat

The cat is drawn live in the page by `public/cat.js`, a line-for-line port of the app's
`macos/Sources/CatRenderer.swift`, `Animation.swift` and the `.meltycat` parser in `SkinSpec.swift`. It loads the
built-in skins from `public/skins/`, which are copies of `skins/*.meltycat`.

After a change to the renderer, the animation or a built-in skin:

1. Make the same change in `public/cat.js`, and copy the skins: `cp skins/*.meltycat website/public/skins/`.
2. Check the port against the app. This renders 50 poses for all nine skins in Swift, then draws them again in the
   browser with `cat.js` and lists the cells that differ:

   ```sh
   cd macos/Sources
   swiftc -O -swift-version 5 -framework CoreGraphics -framework ImageIO -framework CoreText \
     CatRenderer.swift Animation.swift Placement.swift Cadence.swift Localization.swift MenuIcon.swift SkinSpec.swift \
     SkinLibrary.swift Poof.swift Updates.swift Encounters.swift Scripted.swift CrabRenderer.swift Groove.swift \
     ../../website/port-check/main.swift -o /tmp/meltycat-port-check
   cd ../..
   mkdir -p /tmp/port-check && /tmp/meltycat-port-check . /tmp/port-check
   cp website/port-check/index.html website/public/cat.js /tmp/port-check/ && cp -R skins /tmp/port-check/
   python3 -m http.server 8766 --bind 127.0.0.1 --directory /tmp/port-check
   ```

   Open http://127.0.0.1:8766/. A faithful port differs only in anti-aliased edges: on 2026-12-26 (49 poses, a
   yawn included) the worst cell had 150 pixels (of 206,080) off by more than 64, and the picture below the numbers
   shows reference, port and difference for the four worst cells.
3. Raise the `?v=` of every changed script in all four pages, or returning visitors keep the old one.

`public/snow.js` is the same kind of port, of `Snow.swift`, `ShakeOff.swift` and the flakes in `SnowWindow.swift`; only
its pace is quicker. `public/perches/` holds copies of `perches/*.meltyperch`, which the page draws as they are: copy
them again after a change. `node tests/website-snow.mjs` checks both, and that every act has its pane, its sky and its
scrollbar colours, which are matched by position.

One thing differs on purpose: the page's cat has no deep sleep, as anything a visitor does should wake it. Half a
minute asleep counts as one, so it yawns when it wakes from that.

## The small sprites

`sprites/` renders `heads.png`, `crab.png` and `poof.png` with the app's renderers:

```sh
cd macos/Sources
swiftc -O -swift-version 5 -framework CoreGraphics -framework ImageIO -framework CoreText \
  CatRenderer.swift Animation.swift Placement.swift Cadence.swift Localization.swift MenuIcon.swift SkinSpec.swift \
  SkinLibrary.swift Poof.swift Updates.swift Encounters.swift Scripted.swift CrabRenderer.swift \
  ../../website/sprites/main.swift -o /tmp/meltycat-sprites
cd ../..
/tmp/meltycat-sprites . website/public/img
uv run --no-project --with pillow python -I website/sprites/towebp.py website/public/img
```

The skin order in `sprites/main.swift` and the `SKINS` list in `site.js` must match: the page finds each head by
its position. Browsers keep the pictures for a week, so raise the `?v=` of a changed one in `site.css`.

## On a release

Update the version in `index.html` and `zh/index.html` (the line under the download buttons and the JSON-LD block)
and in `llms.txt` if the facts there changed.

## Languages

`index.html` (English) and `zh/index.html` (简体中文) hold the words; both load the shared `site.css` and `site.js`. Browsers keep `site.css` for four hours, so raise its `?v=` in both when it changes.
The few words the script writes itself (hints, terminal lines, cat names) are in the `TEXT` table at the top of
`site.js`, keyed by the page's `lang`. A change to the page's wording goes into both files; a new language is a
new folder, a `TEXT` entry, a menu item in every page, and a `sitemap.xml` entry with its `hreflang` links.

## The Skins page's perches

`public/perches/parts.js` holds the boards, cups and cords the six built-in perches are drawn from, and bakes any mix of
them into the plain shapes of a `.meltyperch` file; it also writes which parts and colours were used (`parts`), which
only the page reads. `public/skins/perches.js` is the tab: browsing, the six ready-made ones; under Remix, beside the cat, their parts and colours, name, maker, line and tags. A perch may come in several palettes, shown as buttons while browsing too: the built-in ones' are in `SETS`, others' in the file's `colorways` (see the guide). Perches people shared come from the cattery's index (`perches`) and stand first. `public/perches/guide.md` is a copy of `perches/GUIDE.md`. `node tests/website-perches.mjs` checks
that the ready-made sets come out exactly as the app's files, and every mix as a file the app takes.
