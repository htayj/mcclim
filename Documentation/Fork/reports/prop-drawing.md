# prop-drawing: property suite for drawing, clipping and designs

Branch `w/prop-drawing`, started at `778db5ee` and since merged with master at
`7584de27`, which has the geometry, render and records fixes. Brief 5.2 of
`Documentation/Fork/plans/properties.md`. Product code was not edited.

- **78 properties** cover the laws of section 2.2: 57 hold on this master
  and 21 are known failures, each with a pinned descriptor.
- **The 21 known failures come down to 15 open findings.** Findings 1, 14, 15 and
  16 are fixed. The most damaging of the open ones are values that leak out of
  `with-drawing-options` (finding 4).
- **The miter joint defect in `fix-records.md` is finding 13**, not a second one.
- **All 7 planted defects are caught**, the four of the brief and three more.
- **Suspicions 20 and 21 are confirmed.** 22 is right about the code, but it
  causes no failure.
- **Rasterisers found**: `rsvg-convert` (librsvg 2.62.3) for SVG and `gs`
  (Ghostscript 10.08.0) for PDF.

## Results

### On master `7584de27`

Runs of all suites on the committed sources of `fa7c6979`, made as described below.
The product code is that of master:

| Options | Result |
|---|---|
| `--seed 20261223`, `--seed 1` and `--seed 2` (quick) | exit 0 each, 1058 of 1061 checks pass, 3 skipped, 0 fail |
| `--planted --seed 7` | exit 0, 76 of 76 caught, among them the 7 of this suite |

    PROPERTY-RUN seed=20261223 budget=quick sbcl=2.6.8
    PROPERTY-RUN seed=1 budget=quick sbcl=2.6.8
    PROPERTY-RUN seed=2 budget=quick sbcl=2.6.8
    each: Did 1061 checks.
       Pass: 1058 (99%)
       Skip: 3 ( 0%)
       Fail: 0 ( 0%)

    PROPERTY-RUN seed=7 budget=quick sbcl=2.6.8
    PLANTED-SUMMARY defects=76 caught=76 survived=0

The render fixes cured four known failures, by their pins and by random trials with
12 seeds: `clip.integer-edges-are-exact`, `text.glyphs-stay-in-their-rectangle`,
`text.width-is-additive` and `text.width-is-the-cursor-motion`. Their marks are removed
and their pins kept. All pins of the other 21 still fail. The 53 properties that were
sound before passed for the same 12 seeds.

### On master `6ba21bec`

Runs of all suites on the committed sources of `e222a994`, made as described below:

| Options | Result |
|---|---|
| `--seed 20261223`, `--seed 1` and `--seed 2` (quick) | exit 0 each, 1041 of 1044 checks pass, 3 skipped, 0 fail |
| `--planted --seed 7` | exit 0, 76 of 76 caught, among them the 7 of this suite |

    PROPERTY-RUN seed=20261223 budget=quick sbcl=2.6.8
    PROPERTY-RUN seed=1 budget=quick sbcl=2.6.8
    PROPERTY-RUN seed=2 budget=quick sbcl=2.6.8
    each: Did 1044 checks.
       Pass: 1041 (99%)
       Skip: 3 ( 0%)
       Fail: 0 ( 0%)

    PROPERTY-RUN seed=7 budget=quick sbcl=2.6.8
    PLANTED-SUMMARY defects=76 caught=76 survived=0

All known failures of this suite were checked again, by their pins and by random
trials with 12 seeds. One is cured, `transform.slice-agrees-with-geometry`.
`transform.curved-outlines-have-no-holes` reported an unexpected success for one of
its two pins only; the other still failed, so it stays a known failure (finding 13).
The pins of the other 24 still fail. The 53 sound properties pass for 12 seeds, in a
scratch image. The suite now has 78 properties and 28 pins.

### Before the merge

Each run was made as `flock SLOT agent-job --memory-max 4G -- nix develop -c
scripts/properties` with the options below and `TMPDIR` on disk. All but the deep
run used the committed sources of `f37cfa11`.

| Options | Result |
|---|---|
| `--suite drawing --seed 20261223` (quick) | exit 0, 102 of 105 checks pass, 3 skipped |
| `--planted --suite drawing --seed 7` | exit 0, 7 of 7 caught |
| `--replay drawing.design.difference-inside-a-clip:7:8:11 --defect drawing.rectangle-shifted` | exit 1, same generated and shrunk descriptors as the planted run |
| the same replay without `--defect` | exit 0, passed |
| `--deep --suite drawing --seed 5`, on `911d0e1e` | **exit 1**, 98 of 100 checks pass, 2 fail, 16 min 5 s |

The 105 checks are 78 properties and 27 pins; checks of known failures count as
passes while their pins fail. The 3 skipped checks are the `backend` properties,
which run in the deep budget only.

**The deep run found two failures that the quick budget had missed**:
`shape.dashed-line` (now finding 19) and `transform.rectilinear-agrees-with-geometry`
(now part of finding 13). Both are pinned as known failures of their own, and the two
properties no longer judge the pixels concerned. Both failing trials then passed
when replayed in a scratch image, and the seven properties most affected passed
for 12 seeds in the quick budget. The deep run was not repeated, because only one was
allowed. The SVG and PDF comparisons passed in it with 1250 trials each.

    PROPERTY-RUN seed=20261223 budget=quick sbcl=2.6.8
    Did 105 checks.
       Pass: 102 (97%)
       Skip: 3 ( 2%)
       Fail: 0 ( 0%)

    PROPERTY-RUN seed=5 budget=deep sbcl=2.6.8
    Did 100 checks.
       Pass: 98 (98%)
       Skip: 0 ( 0%)
       Fail: 2 ( 2%)
    PROPERTY-FAILED drawing.shape.dashed-line seed=5 trial=49 size=5
    PROPERTY-FAILED drawing.transform.rectilinear-agrees-with-geometry seed=5 trial=832 size=67

    PROPERTY-RUN seed=7 budget=quick sbcl=2.6.8
    PLANTED-CAUGHT drawing.clip-ignored by drawing.clip.nested-clips-intersect
    PLANTED-CAUGHT drawing.ink-not-restored by drawing.options.are-restored
    PLANTED-CAUGHT drawing.over-swaps-colors by drawing.color.colored-over-any
    PLANTED-CAUGHT drawing.painters-order-reversed by drawing.scene.last-shape-wins
    PLANTED-CAUGHT drawing.rectangle-shifted by drawing.design.difference-inside-a-clip
    PLANTED-CAUGHT drawing.stroke-too-thick by drawing.shape.arc
    PLANTED-CAUGHT drawing.text-measured-short by drawing.text.cursor-motion-is-additive
    PLANTED-SUMMARY defects=7 caught=7 survived=0

The planted run skipped 28 properties: the 26 known failures and the two sound
`backend` properties. The replayed trial shrinks to

    (:difference (:ellipse 0 0 5 0 0 4 nil nil) (:polygon (3 0) (11 0) (3 8))) (:rgb 0 0 0)

## Findings

"Cause" says how it was established. *Patched*: a corrected definition, loaded
into a scratch image only, made the pinned descriptors pass. *Read*: from the
source and the failing values. Spec references are to the Franz copy
(`~/projects/lisp-machine/evidence/clim/clim2/specs`); the copy in this
repository has the same rules in every passage cited. Nothing was run on Genera.
Property names omit the prefix `drawing.`.

### Clipping

1. **A clip paints one more column and row at its right and bottom edges.** This
   is the defect named in the brief. Clipping to the unit square paints pixel (1, 0).
   - Cause: `Extensions/render/utilities.lisp:40` tests the corner of the pixel
     against a region that includes its boundary. Patched, with the center.
   - Required: the center of the pixel decides (graphics.tex:220 and 272).
   - Property `clip.integer-edges-are-exact`, which has no tolerance.
   - **Fixed** on master (`dc50b900`).
2. **A polygonal clip nested in a rectangular one can divide by zero.**
   - Cause: `Silex/geometry/region-utilities.lisp:572-573` divides by the height of
     an edge that is almost or exactly horizontal. The renderer gets there from
     `with-brushes` (`utilities.lisp:232`). Read, from a backtrace.
   - Required: drawing is clipped; nothing allows an error.
   - Property `clip.polygons-signal-nothing`. Two other properties discard such trials.

### Drawing options

3. **`:text-style` fills null components from the default text style.** Binding
   a style with only a size also binds the family and face.
   - Cause: `Silex/drawing/graphics.lisp:66` merges with
     `medium-merged-text-style`. Patched.
   - Required: `(merge-text-styles ts (medium-text-style medium))`
     (drawing-options.tex:288-290). Franz does that (`silica/medium.lisp:443-452`).
   - Property `options.text-style-merges-with-the-current-one`.
   - **Fixed** on `w/drawing-options`, see `drawing-options.md`.
4. **An assignment inside `with-drawing-options` leaks out** if the option
   given equals the current value, for ink, line style, text style,
   transformation and clipping region.
   - Cause: `graphics.lisp:97-103` saves and restores only a changed value, and
     `Silex/drawing/medium.lisp:262-265` skips the binding of a clip that changes
     nothing. Patched.
   - Required: such a change "is undone when the dynamic binding context is exited"
     (drawing-options.tex:22). Franz saves ink, transformation, clip and line style
     unconditionally (`silica/medium.lisp:326-373`).
   - Properties `options.assigned-ink-is-undone` and the same for `line-style`,
     `text-style`, `transformation` and `clip`.
   - **Fixed** on `w/drawing-options`, see `drawing-options.md`.

### Designs

5. **`draw-design` of an intersection, a complement, a color, an opacity or
   `+everywhere+` signals an error on a medium without a clip** (suspicion 20).
   - Cause: `graphics.lisp:285` takes the bounding rectangle of the clip, and
     `+everywhere+` has none. Patched, with the region of the sheet.
   - Required: a color or opacity paints the whole plane, subject to the clip
     (designs.tex:253).
   - Properties `design.unbounded-designs-paint-the-plane` and
     `design.intersection-without-a-clip`.
   - **Fixed** on `w/fix-documents`, see `fix-documents.md`.
6. **A translucent ink blends twice where members of a union overlap**
   (suspicion 21).
   - Cause: `graphics.lisp:256-260` draws the members one by one. Read.
   - Required: a region is one solid design (designs.tex:213).
   - Property `design.union-is-painted-once`. Rectangle sets are not affected,
     because their members are disjoint.
   - **Fixed** in the renderer on `w/unions`.
7. **The seam between adjoining members of a union shows the background**, even
   with an opaque ink. Same cause and requirement as 6. Property
   `design.union-of-opaque-areas`. **Fixed** in the renderer on `w/unions`.
8. **`compose-in` of an opacity with a translucent color squares the opacity of
   the mask** and ignores that of the ink.
   - Cause: `Silex/drawing/design.lisp:599-601`. Patched.
   - Required: the product of both (designs.tex:78).
   - Property `color.colorless-in-mask`.
9. **`compose-over` of an opacity and a translucent color signals an error.**
   - Cause: `design.lisp:793-798` calls `color-rgb` on an opacity. Patched.
   - Property `color.colorless-over-colored`.
10. **`compose-over` of two transparent designs divides zero by zero.**
    - Cause: `design.lisp:419-425`, when the resulting opacity is 0. Patched.
    - Property `color.transparent-over-transparent`.
11. **`make-rgb-color` can return a slightly different color made earlier.**
    - Cause: `design.lisp:154-164` looks colors up by components rounded to 8 bits.
      The table is weak, so the result also depends on garbage collection. As
      `design.lisp:966` truncates where the key rounds, one level of a pixel can
      change: `128/255` was once painted as `7F`. Read.
    - Required: the arguments are the components of the color (colors.tex:161-163).
    - Property `color.components-are-kept`.
    - Fixed, see `exact-colors.md`. The suite accepts no difference in painted pixels.

### Shapes

12. **Parts of a closed outline are only half covered if the line is thicker
    than both sides of the shape.** Seen for a 3 by 1 rectangle with thickness 5.
    - Cause: in `stroke-path` of the library cl-vectors, called from
      `Extensions/render/vectors.lisp:31`. Not isolated further.
    - Required: all points within half the thickness are inked (graphics.tex:213).
    - Property `shape.outline-thicker-than-the-rectangle`.
13. **A stray joint is drawn where the outline of an ellipse or arc starts or
    ends.** It changes with the joint shape, and with rounding when the ellipse moves.
    - Cause: `Extensions/render/render/prim-arc.lisp:134-137`. Splitting into
      quarters can leave an arc of almost no length and arbitrary direction. Patched.
    - Ink can also be missing where the pieces of the outline join, up to a pixel
      that is not painted at all: `(:ellipse 50 50 47 2 0 32 nil nil)` with
      thickness 6 at pixel (2, 50). The same patch cures that. In a scan of 3000
      outlines some stayed up to 23 levels too light with it, for a reason that was
      not isolated.
    - **Not cured by the geometry fixes.** They only move the rounding. The
      descriptor of the deep run now passes, but the same ellipse a few pixels
      away fails, and so does the one above.
    - **The same defect as the miter joint in `fix-records.md`.** See below.
    - Required: as in finding 12.
    - Properties `scene.translation-moves-curved-outlines` and
      `transform.curved-outlines-have-no-holes`.
14. **A slice under a scaling or reflection is drawn with the wrong angles.**
    - **Fixed** on master (`851fd8db`): its pin and 12 seeds pass, and the mark is
      removed. The cause was finding 15 of `prop-geometry.md`.
    - Property `transform.slice-agrees-with-geometry`.

### Text

15. **The width from `text-size` is that of the glyph rectangle**, not the cursor
    motion, so widths do not add up. For "!" the width is 7 and the final x is 3.
    - Cause: `Extensions/fonts/mcclim-native-ttf.lisp:744`. Patched.
    - Required: without newlines, the final x "is the same as the width"
      (text-styles.tex:185).
    - Properties `text.width-is-the-cursor-motion` and `text.width-is-additive`.
    - **Fixed** on master (`96590851`).
16. **Glyphs that start left of the origin leave their bounding rectangle**, for
    example an italic "J".
    - Cause: `mcclim-native-ttf.lisp:277` has the wrong sign for `x1`. Patched.
    - Required: `text-bounding-rectangle*` is McCLIM's own function. Too small a
      rectangle can leave stale pixels on repaint.
    - Property `text.glyphs-stay-in-their-rectangle`.
    - **Fixed** on master (`a9e9b87c`).

### Backends and dashes

17. **With a computed size, a strip of the image is not cleared** if output has
    negative coordinates. It keeps the color `#x88FF88`.
    - Cause: the image is as large as the whole extent of the output, but
      `Backends/RasterImage/output-to-image.lisp:67` clears only up to the largest
      coordinate. Read. Clearing a larger area there did not help, apparently
      because the sheet region ends at the largest coordinate too.
    - Property `scene.computed-size-with-negative-coordinates`.
18. **PDF strokes filled polygons and ellipses**, so they grow by half the line
    thickness.
    - Cause: `Backends/PDF/graphics.lisp:73-76`, and `medium-draw-ellipse*` in the
      same file, fill and stroke. Read. Rectangles are only filled.
    - Required: a filled shape has the pixels whose centers are inside it
      (graphics.tex:205).
    - Property `backend.pdf-fills-without-stroking`.
    - **Fixed** on `w/fix-documents`, see `fix-documents.md`.
19. **A dash of no length is drawn if a gap ends exactly where the line ends.**
    With square or round caps it leaves a mark. Minor.
    - Cause: `dash-path` in `paths.lisp:1479` of the library cl-vectors, called from
      `Extensions/render/vectors.lisp:30`, starts the next dash when the rest of the
      line equals the gap. Read, and seen in its return value.
    - Required: the specification gives the lengths of dashes and gaps
      (drawing-options.tex:521-526) but does not mention this case. Whether to
      change it is a decision, not a clear violation.
    - Property `shape.dashes-stop-with-the-line`.

## The miter joint defect of the records suite

`fix-records.md` reports that the outline of `(:ellipse 6 29 11 0 -6 16 nil nil)`,
scaled by 1/2 in y, changes pixel (0, 39) outside its bounds, and explains it by the
joints between the segments of a curve. It is finding 13:

- The renderer splits a full ellipse into 10 pieces, of which the shortest are about
  1e-15 long. Their direction is rounding noise, so a miter there points anywhere.
- Without those pieces (the patch of finding 13, 8 pieces) the pixel stays blank.
- In a scan of 3000 outlines with miter joints and thickness 1 to 6, 233 had ink
  outside their exact bounds, up to 32 levels. With the patch none had. So the ordinary
  joints of a curve do not reach outside.
- Round and bevel joints never left ink outside, with or without the patch.

A fix is to ignore a remainder of less than, for example, 1e-9 in `approximate-arc`,
where `long-float-epsilon` is too small to absorb rounding. After it,
`*records-curve-tolerance*` can go back to 0, subject to a run of that suite.

How far the tolerance of one level in the records suite reaches, from 800 full
ellipses with miter joints for each thickness and kind:

| Outline | With ink outside the bounds | Most levels |
|---|---|---|
| Slanted, thickness 1 | 0 | 0 (1 in the records case, at half coordinates) |
| Slanted, thickness 2 | 125 | 7 |
| Slanted, thickness 3 | 0 | 0 |
| Slanted, thickness 4 | 149 | 20 |
| Slanted, thickness 5 | 2 | 34 |
| Slanted, thickness 6 | 145 | 33 |
| Upright, thickness 1 to 6 | 0 | 0 |

The records properties draw slanted ellipses with thickness 1 and thicker ones only
upright, so the tolerance suffices for the cases scanned here. Partial arcs were
not scanned. The records suite does not cover thick slanted outlines, which can
leave visible pixels when their record is erased.

## Suspicions 20 to 22

| Number | Verdict |
|---|---|
| 20 | Confirmed: finding 5 |
| 21 | Confirmed: finding 6 |
| 22 | The keyword `:compute` is passed on as described, but the size is computed again before drawing, so nothing fails. The fallback of 400 is not useful either: a width of `nil` signals a type error at line 70 |

## Rasterisers

Detected with the tools of the flake shell:

| Tool | State |
|---|---|
| `rsvg-convert` 2.62.3 | Found, used for SVG |
| `gs` 10.08.0 | Found, used for PDF |
| ImageMagick 7.1.2 | Found, not used |
| `pdftoppm`, `mutool`, `inkscape` | Not found |

The comparisons run in the deep budget only. Without the tool they are
reported as skipped.

## How the suite is built

- `oracle.lisp` decides for each pixel, without calling McCLIM, whether its square
  lies inside a shape, outside it, or on an edge. Edge pixels are not checked.
- The band around an edge is one pixel wide. It is 0 for integer rectangles and 2
  for vector backends. Ellipses needed 2 as well until master decided membership in
  them exactly.
- Three planted defects were added to those of the brief: strokes that are too
  thick, `compose-over` with its operands exchanged, and text measured too short.
- After a fix, remove `:known-failure` from the properties whose pins then pass.

## Limits

- Known failures do not run random trials, so they may hide more defects.
- Antialiased pixels on edges are checked only by the translation laws, which allow
  16 levels of difference.
- Dashes are checked piece by piece on lines. On dashed outlines only the absence
  of ink outside the outline is checked, as dashes may restart at a vertex.
- Ink inside the outline of an ellipse is not checked within one line thickness of
  the points where the renderer joins its pieces, because of finding 13. Few pixels
  remain: over 12 quick seeds, 17 of 300 trials of `shape.outlined-ellipse` sampled
  one, and 4 of 300 of `shape.arc`. Ink outside the outline is checked everywhere.
- Bezier regions, patterns, stencils and flipping inks are not drawn.

## Not run

- A deep run on the final sources or on any merged master. The one deep run allowed was
  made on `911d0e1e`, before finding 19 and the second part of finding 13 were pinned.
- `scripts/test`: no file it loads was changed.
- Anything on Genera or Franz CLIM.

## Note on time caps

The harness caps wall time. While the workstation was out of memory, trials that
take milliseconds stalled for up to 26 s and were reported as `SB-EXT:TIMEOUT` in
one scratch sweep. None of them was a violated law. Replay such a failure before
treating it as a defect.
