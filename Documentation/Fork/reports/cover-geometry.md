# Geometry, drawing and resource coverage

## Faults found

- A complement of a bounded region failed to intersect itself. Two such complements always
  overlap outside both bounds. A bounded region misses a complement when the excluded region
  contains it, not the other way round. See the region predicates in `regions.tex`.
- `region-set-regions` can return any sequence (CLIM II §3.1). The default mapper expected a
  list. Both cubic Bézier constructors also accepted point sequences but passed vectors on to
  list operations. They now store a list. The Bézier protocol is an extension.
- Equality with the identity or a translation wrongly assumed that a transformation of another
  implementation could not have the same effect. The tests use a horizontal shift implemented
  with the transformation protocol. See `transforms.tex`, `transformation-equal`.
- The three device font readers disagreed with `text-style-components`: size was `:normal`
  instead of `:device`, and family and face had no method. They now use the components for
  that style (CLIM II §11.1.1). A more specific reader such as that for TrueType size still wins.
- Two successive transformations of a general design ran in reverse order. Separately,
  `draw-design` applied its `:transformation` before the design's own transformation. The
  option changes the medium; it scales a translation already in the design. The optional clip
  is in drawing coordinates, not those of the source design. See `designs.tex` lines 227–246
  and `drawing-options.tex` lines 239–261. The existing Genera probes check restoration of
  drawing options, not this order. See also `changes-for-applications.md`.

## Entries that coverage cannot distinguish

- In `regions.lisp` the two early `region-equal` methods on pairs of everywhere or nowhere
  regions serve constant definition. The later `def-method` forms replace both methods, so a
  test after load cannot enter the earlier bodies.
- `transform-region` on the identity and `t` is bypassed for every design, including every
  region: the around method returns the design before calling the primary method.
- `coordinate` is inline; the test also calls it out of line. The `text-style-size` method on
  `t` was reached by the device font test before the fix. It is now a fallback for objects
  without their own reader, not a reader used by the standard or device styles.
- The generic region-set traversal and right-hand identity and translation methods need
  application classes to exercise them. The tests supply those. A medium implementing only
  polygon drawing exercises the default drawing methods without a display.

## Runs

Only the new FiveAM cases were selected after loading `mcclim/test` on SBCL 2.6.8.

- `a4ded0b1c` plus the regression tests, before the fixes: 202 checks, 183 passed, 19 failed,
  none skipped. The failures included two vectors rejected as lists and a rectangle drawn at
  `(3 1 7 4)` instead of `(6 3 10 6)`.
- `59300155e`, including `next` through `b0507f62`: 20 cases, 208 checks, 208 passed,
  none skipped. The final tests also check clip placement and restoration and omit the device
  font merge checks covered separately. More assertions ran after the type errors were fixed.
- `42afc41c2` merges `next` through `b5763d228` after that run. No changed Lisp file of this
  work differed from `59300155e` after the merge. No rerun on the merge or this report.

No full suite, warning gate, lint, coverage measurement, backend run, GUI replay or Genera run.
These are unit tests, not new generated properties.

## Tier 4 and transformed patterns

The next pass covers the internal helpers of the same modules. The first pass already exercises
measure, padding and margins on a legacy space requirement and the circle and ellipse fallbacks
on a polygon-only medium. The new tests call the inline helpers out of line too. They check
points along a segment, slices, inversion of the y axis, equality of four kinds of objects,
optional arguments, collisions in a shared table and partial application.

- `5cfa6e695`: the compiler macro for `curry` evaluated the function and fixed arguments at each
  call, rather than once when making the function. The ordinary function was right. In
  `sheet-disown-child`, `(port sheet)` ran again for each descendant. The test in `1bbec829c`
  disowns the former parent in the first notification. With the old compiler macro the child
  and leaf then get nil, not the original port. The calls checked in Bézier transformation,
  space requirements, frame sizing and selection format tests pass variables or constant
  functions; no change in their answers was identified.
- `61bd792a2`: an ellipse from 0 to 2π excluded a smaller ellipse crossing its fictitious
  radial edge. Only the outline constrains containment for a full turn. This is about areas,
  not membership of a point in an elliptical arc.
- `135b1bee3`: SVG substituted pink for a transformed composite ink. Like other composite inks
  it is now sampled over the viewport by the stencil path. The more specific transformed
  pattern method stays in use for patterns.
- `07b59b5ce`: `draw-design` transformed the mask but left the ink in its original coordinates.
  Both now use the medium transformation composed with the drawing option. CLIM II
  `designs.tex` lines 227–234 applies a transformation to both components of a composite;
  this does not change what shows through a pattern cell (lines 145–162).

### Evidence

- First focused run, `5eb846ceb` plus the initial cases: 89 of 96 checks passed. Two failures
  each for partial application, full turns and masked drawing, one for SVG. In two masked
  drawings PDF, PostScript and SVG agreed with raster **but all were wrong**: raster differed
  from three plain reference rectangles at 21,396 pixels. With the masked pattern used as ink,
  SVG alone differed from raster at 40,000 pixels.
- Before the masked drawing fix, `masked-pattern` exited 125 on each of CLX and SDL2. Both
  showed white at (60,45), where the pattern is red.
- `1bbec829c`, including `920bd95d3` and `next` through `55f1fcc1a`: 11 focused FiveAM cases,
  106 checks passed, none skipped. Five drawings checked against rectangles on raster and
  against raster on PDF, PostScript and SVG. No unlike pixels by `count-unlike-pixels` in
  `Tests/ledger/documents.lisp` (two-pixel neighborhood, 40 levels per channel, not byte
  equality). The `masked-pattern` replay passed on CLX and SDL2, eight exact color samples
  each, exit 0 on both.
- After the passing run, restoring the old compiler macro and recompiling the disown method,
  restoring ellipse containment from `920bd95d3` and restoring the two masked drawing methods
  in the test image gave seven failures in 22 checks. Two wrong ports, both full-turn cases
  still wrong with the arc changes, and three masked drawings including the outside of a mask
  (23,184 unlike pixels).

No full suite, coverage measurement, lint, other replay or Genera run on the second pass.
