# fix-raster2: coverage, joints and fills of the raster renderer

Branch `w/fix-raster2`, based on master `7d83fd7f`.

- **Both known failures of `planted-sweep.md` are fixed**, and so are the two open items
  on lines of `fix-raster.md`. The render suite has no known failure left.
- **One more defect was found and fixed**: polygons that cross themselves were filled
  by the wrong rule.
- **No remaining known failure of the drawing suite has its cause in the renderer.**
  They need changes in `Silex/drawing` and `Backends/PDF`; see "Open".

## Changes

| Commit | Symptom | Cause and change |
|---|---|---|
| `19875bb6` | An image with a computed width of 0 and height 5 is 0 by 0 | A region without area is `+nowhere+`, so the mirror loses the other dimension. The image is now made with the size asked for |
| `f2dfc147` | A line is too dark where it crosses itself | The coverage of a pixel was a sum of signed areas. `coverage.lisp` measures the area where the winding numbers do not add up to 0 |
| `1e800758` | Grey pixels inside thick outlines | The contour had loops that wind backwards, or cut off ink that no other segment covers. A corner between segments that are too short now ends the contour, and the joint gets its own |
| `4c8f7cd0` | Every miter was cut off at 4 times half the thickness | A miter is now whole down to 11 degrees, and a sharper corner gets a bevel |
| `82458bdf` | The middle of a filled star was painted | Filled polygons use the odd-even rule |

`a57f17f0` only removes an unused argument.

- **The renderer no longer uses cl-vectors.** `coverage.lisp` replaces it. Fonts still do.
- A pixel with more than 24 pieces of edges is measured on 64 lines instead of exactly,
  because the number of crossings can grow with the square of the pieces.
- `medium-miter-limit` has a method for the media of the renderer, so the bounds of
  output records follow the same limit.

## What Genera says

`Tests/properties/render/genera/joints.lisp` and `joints.expected`, CLIM 72.0, read from
the pixels of a window. The first run gave no usable answer, because the pixel taken as
blank was on the window border. The committed results are from the second run.

| Question | Genera | Fork now |
|---|---|---|
| Ink beyond a corner, thickness 10, at 30, 15, 12 and 11 degrees | 20, 40, 50 and 50 pixels | A whole miter |
| The same at 10, 8, 5 and 3 degrees | 1 pixel | A bevel |
| Thickness 5, at 11 and 10 degrees | 25 and 1 pixels | The same limit |
| Joint shape `:none` | The same pixels as `:bevel` | The same |
| Filled five-pointed star drawn in one stroke | The middle is empty | The same |

- The specification gives no miter limit. The one of Genera is that of X, and
  `medium-miter-limit` of the CLX backend already returned it.
- The specification asks for the odd-even rule (`regions.tex:424`), so all sources agree.

## Tests

| Property | On the old renderer |
|---|---|
| `render.empty-image-has-the-requested-size` | Was a known failure; 0 by 0 instead of 0 by 5 |
| `render.outline-covers-its-segments` | Was a known failure; both pins fail |
| `render.ink-is-the-covered-area` (new) | 178 levels of ink instead of 124 at a crossing |
| `render.miter-is-whole-or-a-bevel` (new) | At 11 degrees 8 pixels instead of 21; at 10 degrees 8 instead of 0 |
| `render.filled-polygon-is-odd-even` (new) | 255 levels instead of 64 in the star |

- The two new area laws compare each pixel with a model that shares no code with McCLIM.
  They allow 40 levels, because the model samples the pixel.
- `render.image-has-the-requested-size` no longer leaves out images without visible ink.
- `render.outline-has-no-large-hole` is removed, as the strict law covers it. Its pins
  moved there.
- The strict law also passed on seeds 1 to 60, 1,500 random outlines.

Six planted defects are new, each with a pin. The defect
`render.crossings-use-up-the-outline` is gone with the function it replaced.

- `render.empty-image-has-no-size`
- `render.contours-are-drawn-one-by-one`
- `render.crossings-leave-the-segments`
- `render.crossings-lose-their-triangle`, which random trials missed on seeds 1 and 2
- `render.miters-are-cut-off`
- `render.polygons-count-every-winding`

## What applications will notice

These apply to raster images, CLX-fb and the software medium of SDL2, which share the
renderer. The other backends are unchanged.

- **Filled polygons that cross themselves have holes** where the boundary winds around
  twice. CLX sets no fill rule, and the default of X is the same one.
- **Sharp corners are longer.** Between 11 and 29 degrees the miter now reaches its tip,
  up to 5.2 times the thickness from the corner. `Examples/drawing-tests.lisp` has a
  test with such angles ("Polygon", "Cap Shape").
- **Corners below 11 degrees are shorter**, and their records have smaller bounds.
- **Crossings, touching dashes and overlapping joints are lighter** at their edges.
- **An image can have a width or height of 0** while the other is not 0.

Most other shapes differ by at most one level: 296 of 400 random shapes, measured before
the last two changes. Many of the remaining ones cross themselves or have dashes.

## Speed

Time for one shape on a 600 by 600 image, best of 5 runs of 100, before the last two
changes. The machine was shared, so small differences mean nothing.

| Shape | Before (ms) | After (ms) |
|---|---|---|
| Line | 0.280 | 0.360 |
| Rectangle outline | 0.460 | 0.400 |
| Circle outline, radius 200 | 1.150 | 1.040 |
| Filled circle, radius 200 | 1.200 | 1.210 |
| Circle outline, radius 8 | 0.150 | 0.130 |
| Dashed line | 0.360 | 0.510 |
| Random plot of 1,000 points | 121.6 | 43.4 |

## Gates

Run on `a57f17f0`. Master was still `7d83fd7f`, so there was nothing to merge.

| Command | Exit | Result |
|---|---|---|
| Property suites, seeds 1 2 3 7 17 21 30 42 61 99 1234 20261223 | 0 | 1162 of 1165 checks each, 3 skipped (deep budget only) |
| Planted check, seeds 1 11 42 | 0 | 86 of 86 pinned, 85 also caught by random trials |
| `scripts/test` | 0 | 2262 checks in the last suite, 87 warnings (baseline 87) |
| `scripts/parity-genera` | 0 | 793 checks |
| `scripts/gui-replay-all` | 0 | 19 runs |

- The property runs were not started with `scripts/properties` itself. A driver outside the
  repository built once with `scripts/run-properties.lisp` and then ran that file with the
  same settings, five images at once in one job.
- The first `scripts/test` failed with 88 warnings. `a57f17f0` removes the cause.
- One warning about a presentation type differs from the baseline in the name of the type
  (`number` instead of `real`). The count is the same, and no file it names was changed.
- No entry of `known-gaps.lisp` started to agree, so none was removed.

## Open

The remaining known failures of the drawing suite, with the numbers of `prop-drawing.md`.
I read the code for 3, 4, 5, 6, 7 and 18; the causes of 8 to 11 are taken from that report.

| Findings | Where the cause is |
|---|---|
| 3, 4: options that leak or merge wrongly | `Silex/drawing/graphics.lisp`, `medium.lisp` |
| 5, 6, 7: designs without a clip, unions drawn member by member | `Silex/drawing/graphics.lisp` |
| 8, 9, 10, 11: composition and colors | `Silex/drawing/design.lisp` |
| 18: PDF strokes filled shapes | `Backends/PDF/graphics.lisp` |

- The seam in a union (7) could now be drawn right by one fill with several contours,
  but `draw-design` would have to pass them on together.
- `Auxiliary/Deprecated/bezier` imports `curve-to` from the renderer, which no longer
  has it since `fix-raster`. It was not loaded or changed.

## Not run

- Deep property runs, and with them the comparisons with SVG and PDF.
- Drawing with CLX-fb or SDL2.
