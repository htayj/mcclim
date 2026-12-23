# fix-render: clipping, text bounds, cursor advance and redisplay

Branch `w/fix-render`, based on master `6ba21bec`. It covers the three findings of
`prop-redisplay.md`, finding 10 of `prop-formatting.md` and the raster clip
observation in `prop-harness.md`.

- **All of them are fixed**, in five commits. No tolerance was widened, and the
  formatting property is now exact.
- **The cursor after a fixed-position body follows Genera**, which is not what the
  old property demanded. The property was replaced; its pin is kept.
- **Four known-failure marks in the drawing suite can go**; see below.
- **No formatting property changed its result.**

## Results

Master was still `6ba21bec` at the end, so there was nothing to merge. The runs used
the product code of `ca08e6ab`.

| Gate | Exit | Result |
|---|---|---|
| `scripts/properties`, seeds 1 to 6, 21, 42, 99, 31337, 777777, 20261223 | 0 | 949 of 949 checks each |
| The same, seed 7, on `ca08e6ab` with one more pin | 0 | 950 of 950 checks |
| Formatting, redisplay and records suites, seeds 1 to 12 in one image | 0 | all pass |
| `scripts/test` | 0 | 49 and 2218 checks pass, 87 warnings (baseline 87) |
| `scripts/gui-replay-all` | 0 | 10 of 10 runs |
| `scripts/properties --planted --suite redisplay --seed 7` | 0 | 5 of 5 caught |
| `scripts/properties --planted --suite formatting --seed 7` | 0 | 8 of 8 caught |

Each of the first four commits passed the redisplay and formatting suites on seeds 1
and 2 on its own. The pin "T" was added to the third and later commits after that run.

`filling.keeps-other-scripts` did fail in between, at seed 1, until the record of
baseline-aligned text was corrected. The final code passes it.

## Changes

| Finding | Commit | Change |
|---|---|---|
| Clip, and redisplay 1 | `dc50b900` | The center of a pixel decides whether a clip lets it through |
| Redisplay 1 | `a9e9b87c` | The bounding rectangle of a string covers its ink |
| Formatting 10 | `96590851` | The cursor advances by the width of the string |
| Redisplay 2 | `873a46f4` | The cursor after a fixed-position body is where Genera leaves it |
| Redisplay 3 | `ca08e6ab` | Bodies without a unique id are numbered |

- **Clip**: a center that lies on an edge belongs to the shape on its right or
  below it (Franz `graphics.tex`, rendering conventions). A clip with fractional
  edges was also ignored if it contained the unrounded rectangle being painted.
- **Text bounds** had a second fault: the left bearing entered the alignment box
  with the wrong sign. "." was 7 wide with an advance of 3. Text aligned at the left,
  right or center therefore moves by a pixel or so for glyphs with a side bearing.
- **Width of `text-size`**: it is now the cursor motion, as `text-styles.tex` says.
- **Record of baseline-aligned text** (`output-record.lisp`, edited with the
  lead's permission): it assumed that nothing sticks out left of the origin.
- **Outside of redisplay**, a changed fixed-position body still starts at its old
  place. Only this implementation finds the old record there, and
  `Examples/concurrent-grid.lisp` relies on it.

## What Genera says

Forms and answers: `Tests/properties/redisplay/genera/`. CLIM 72.0. Two sessions
gave the same answers.

| Question | Genera | Fork before | Fork now |
|---|---|---|---|
| Cursor after a cached fixed body, old motion (20 40) to (23 45), reached at (20 55) | (23 45) | (20 40) | (23 45) |
| Cursor when a fixed body runs, reached at (20 55) | starts at (20 55) | starts at (20 40) | starts at (20 55) |
| Bodies that run after 1 2 3 becomes 1 9 3, no ids | 9 | all | 9 |
| After 7 is inserted in front of 1 2 3 | all four | all | all four |
| `text-size` width, final x, string width, cursor motion | always equal | differ | equal |

The "Fork" columns state the rule that the properties check; these exact forms were
not run on the fork. Franz moves the cursor in the same way for a cached fixed body.

## Tests

Each fails on the old product code (seeds 1 and 2) and passes now.

| Property | Failure on the old code |
|---|---|
| `redisplay.text.replaced-text-is-erased` | "W" leaves pixels |
| `redisplay.text.unchanged-text-looks-the-same` | "W" changes |
| `redisplay.unnamed-bodies-are-cached` | the body runs again |
| `formatting.text-size.cursor-advances-by-the-width` | shrinks to "!"; pin 2, "T", moves the cursor by 8 for a width of 6 even after the second commit |
| `redisplay.clip.paints-the-pixels-inside` (new) | shrinks to a 3 by 3 clip |
| `redisplay.text.ink-stays-in-its-record` (new) | shrinks to an italic "J" |
| `redisplay.fixed.cursor-after-fixed-rows` (replaces `fixed.records-match-full-display`) | a cached row that moved the cursor |
| `redisplay.unnamed-bodies-are-numbered` (new) | the body runs again |

- The clip property is exact. It covers integer and fractional edges and clips with
  a hole.
- `ink-stays-in-its-record` pins the case the lead asked for: a string that starts
  with a combining accent, and an italic "J".
- The kept pin of the fixed-position property passes on the old code under the new
  rule, because that body does not move the cursor. Pins 2 and 3 are the ones that
  tell the versions apart.

## For the drawing suite

Run with my product code and the committed files of `w/prop-drawing` (`2baf6775`),
seeds 1 to 4. These four report "Unexpected success", so their marks can go:

- `drawing.clip.integer-edges-are-exact`
- `drawing.text.glyphs-stay-in-their-rectangle`
- `drawing.text.width-is-additive`
- `drawing.text.width-is-the-cursor-motion`

`transform.slice-agrees-with-geometry` and a check of
`transform.curved-outlines-have-no-holes` also succeed there. A run with that
worker's uncommitted revision did not report either, so it seems to deal with them.
All its other known failures still fail, among them
`drawing.clip.polygons-signal-nothing`. No other drawing property fails.

## Open

- **`text-style-character-width`** (`mcclim-native-ttf.lisp`) adds the left bearing
  to the advance, so a single character can be reported too wide. Not among my
  findings, so not changed.
- **Several lines in one string**: `text-bounding-rectangle*` in
  `Silex/drawing/medium.lisp` spaces the lines by the height of their boxes. If a glyph
  rises above the ascent, the box is now a little too tall. It still contains the ink.
- **Text in vertical lines** keeps its cursor motion as before. It was not tested.
- **Bodies without an id are matched by order**, as the specification says. If such a
  body is left out in one redisplay, the next one with an equal cache value takes its
  output. In this repository only bodies without a cache value are written that
  way, and those always run.

## Not run

- The FreeType medium (`Extensions/fonts/freetype.lisp`): changed to return the
  cursor motion, but neither compiled nor run here.
- SDL2.
- Deep property runs.
