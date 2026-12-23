# prop-redisplay: incremental redisplay properties

Branch `w/prop-redisplay`, with master merged at `778db5ee`. Brief 5.4 of
`Documentation/Fork/plans/properties.md` is done. No product code was edited.

- **Incremental redisplay equals full display** for text, rectangles, overlapping
  shapes, nested `updating-output` and tables: same records, same image, same
  cursor. 1,250 random edit scripts per property found no counterexample.
- **Three findings**, covered by four known failures, each pinned:
  1. Text leaves stale pixels and darkens on repaint (two properties).
  2. A cached `:fixed-position` body moves the cursor to a stale position.
  3. A body with a `:cache-value` and no `:unique-id` is never cached.
- **All 5 planted defects are caught.**
- Section 4 of the plan lists no suspicion about `redisplay.lisp`.

## Results

All through `agent-job --memory-max 4G -- nix develop -c`, one at a time.

| Command | Result |
|---|---|
| `scripts/properties --suite redisplay --seed 20261223` | exit 0 |
| `scripts/properties --planted --suite redisplay --seed 7` | exit 0, 5 of 5 caught |
| `scripts/properties --replay redisplay.idempotent:7:0:2 --defect redisplay.cache-never-valid` | exit 1, same shrunk descriptor as the planted run |
| `scripts/properties --deep --suite redisplay --seed 5` | exit 0, 5 min 45 s including the build |

Quick run (the deep run printed the same counts):

    PROPERTY-RUN seed=20261223 budget=quick sbcl=2.6.8
    Did 20 checks.
       Pass: 20 (100%)
       Skip: 0 ( 0%)
       Fail: 0 ( 0%)

8 of the 20 passes are the known failures and their pins.

One earlier run reported a timeout in `redisplay.cursor-matches-full-display`
while the machine was swapping. It did not recur in the later quick, planted and
deep runs.

## Findings

For findings 1 and 2 the cause was tested by replacing the suspected function at
run time and running the pins again.

### 1. Text leaves stale pixels and darkens on repaint

    (define-regression redisplay.text.replaced-text-is-erased.pin-1
        redisplay.text.replaced-text-is-erased "W")
    (define-regression redisplay.text.unchanged-text-looks-the-same.pin-1
        redisplay.text.unchanged-text-looks-the-same "W")

Symptom: replacing "W" by the empty string leaves 4 coloured pixels. Redisplaying
an unchanged "W" changes 4 pixels. In "wide row" (fix, roman, 8) the record covers
x 5 to 29 and the last glyph also paints column 29. The repaint erases columns 5 to
28 and then draws column 29 again on top of itself.

Two causes contribute:

- `Extensions/fonts/mcclim-native-ttf.lisp:729`. `text-bounding-rectangle*` returns
  the alignment box of `line-metrics` and drops the ink box (`x1 y1 x2 y2`), which
  is one column wider here.
- `Extensions/render/utilities.lisp:40`. The clip test uses
  `region-contains-position-p`, which includes the maximum edges, while the fill
  loops exclude them. This is the extra column and row the prop-harness report
  describes.

Correcting either one makes both pins pass, so these properties cannot tell the
two apart. Correcting only the clip should cut off the last column of such glyphs,
because the record's bounds would still be too small; that was not checked.

Specification: a bounding rectangle is the smallest rectangle that contains every
point of the region (Franz `bboxes.tex:11`), and repainting is driven from bounding
rectangles (`bboxes.tex:41`). A pixel belongs to a shape if its centre is inside,
so a region that ends at 29 does not own column 29 (Franz `graphics.tex:204`).

### 2. A cached fixed-position body moves the cursor

    (define-regression redisplay.fixed.records-match-full-display.pin-1
        redisplay.fixed.records-match-full-display
      (:document (:row 0 :rectangle 0) (:row 1 :fixed 0))
      (:script ((:insert 0 (:row 0 :fixed 0)) (:swap 0 2))))

Symptom: the rectangle after a cached fixed row is placed at y 9; full display
places it at y 5.

Cause: `Toolkits/CLIM/extended-output/redisplay.lisp:329` sets the stream cursor to
the record's old start before the cache test. The branch for a valid cache
(line 345) does not put it back. Restoring the cursor there makes the pin pass.

Specification: only the position of the record is specified; it must not change
(Franz `redisplay.tex:237-242`). That part holds: `redisplay.fixed.rows-stay`
passes. The cursor afterwards is not specified. Franz also moves it, to the
record's position plus its cursor motion, and a comment there says the choice is
not the result of a well-thought-out design (`incremental-redisplay.lisp:861-877`).
So this breaks the plan's law, not a stated requirement. **The lead should decide**
whether to fix it or record it as a deliberate divergence. Genera was not asked.

### 3. Bodies without a unique id are never cached

    (define-regression redisplay.unnamed-bodies-are-cached.pin-1
        redisplay.unnamed-bodies-are-cached (0))

Symptom: with `:cache-value` and no `:unique-id`, the body runs on every redisplay
although the cache value is unchanged. The output is right; the work is wasted.

Cause: `Toolkits/CLIM/extended-output/redisplay.lisp:270` makes a new gensym each
time, so the lookup cannot find the old record. This was read, not tested by a
patch.

Specification: giving a `:cache-value` without a `:unique-id` is valid, and the ids
are then assigned sequentially (Franz `redisplay.tex:100-107`). A later passage says
only that CLIM generates an id that is guaranteed to be unique (line 225). Franz
assigns sequential ids (`incremental-redisplay.lisp:993`). The plan does not list
this law; I added it.

## Planted defects

| Defect | Caught by | How |
|---|---|---|
| `cache-always-valid` | `cursor-matches-full-display` | the changed row is not redrawn |
| `cache-never-valid` | `idempotent` | count of bodies that ran, as the brief asks |
| `old-position-not-erased` | `fixed-last.image-matches-full-display` | stale pixels |
| `cached-record-not-moved` | `cursor-matches-full-display` | position |
| `fixed-position-ignored` | `fixed-last.image-matches-full-display` | position |

`--planted` stops at the first property that fails. `old-position-not-erased` was
also run against the flow and table image properties, and both catch it. It is
planted in `dispatch-repaint` because the difference set and the stream's dirty
region both cover old positions; from reading the code, a defect in only one of
them would be hidden by the other.

## Choices and limits

- The panes of the raster backend ignore repaint requests, so `redisplay` on them
  changes the history and not the image. `documents.lisp` defines a stream and a
  top-level sheet that use the normal repaint code. Their size is set by the test
  and does not follow the content, so layout and scrolling are not covered.
- `:resize`, which the plan does not define, switches the pane between 64 by 64 and
  48 by 40.
- The plan asks that the stream cursor after redisplay equal the cursor after full
  display. Franz saves and restores the stream cursor around redisplay
  (`incremental-redisplay.lisp:340`), and this code does the same. The suite checks
  both parts: the display function ends at the same cursor as in a full display,
  and the stream's own cursor is preserved.
- The other image properties use text whose glyphs stay inside their records, so
  finding 1 does not hide redisplay errors.
- Coordinates are compared to 1/1000.
- `redisplay.flow.image-without-overlap-check` covers `:check-overlapping nil`.

## Not run

- `scripts/test`, and the other property modules after the merge.
- Anything on CLX, SDL2 or Genera.
