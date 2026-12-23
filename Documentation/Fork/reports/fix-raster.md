# fix-raster: strokes, arcs and image size of the raster renderer

Branch `w/fix-raster`, based on master `7584de27`, with master `4a398894` and
`w/prop-drawing` merged in.

- **The records bounds property is strict again.** The pixel outside the bounds of an
  ellipse and finding 13 of `prop-drawing.md` are one defect.
- **Findings 12, 13, 17 and 19 of `prop-drawing.md` are fixed**, and no tolerance was
  widened. Findings 1, 15 and 16 were fixed in `fix-render`. The causes of the others
  are outside the renderer. Finding 2 no longer occurs there; see "Drawing marks".
- **The FreeType change is correct.** It compiles and runs once the tools that the
  flake shell lacks are supplied.

## Changes

| Finding | Commit | Change |
|---|---|---|
| Records seed 61, 13 | `6064dd63` | An ellipse is sampled on the curve, and a whole one is closed |
| 12, and holes in thin ellipses | `e0148584` | The contour of a stroke has no loop that takes ink away |
| 19 | `436b5dc5` | No dash starts where the line ends |
| 17 | `6b867e07` | An image has the requested size and begins at the origin |

- **Arc pieces**: `prim-arc.lisp` cut an ellipse into quarters. Rounding could leave a
  piece about 1e-15 long with an arbitrary direction, and its joints painted or
  missed pixels. Dropping only those pieces in the old renderer cures the records pin
  and all pins of finding 13. The explanation in `fix-records.md`, that mitered
  joints of a flattened curve reach beyond it, was not the cause.
- **Curves have round joints now**, whatever the line style says, because a smooth
  curve has no corners. The points are at most 1/128 of a pixel from the curve.
- **Contour loops**: on the inner side of a corner the contour made a loop that counts
  negatively. If a segment is shorter than the loop, ink is missing. The contour now
  turns where the offset edges cross. If a segment ends before that, it goes through
  the corner of the path. Inner corners were also slightly too dark, because part of
  them was counted twice.
- **Image size**: a stream was laid out as a pane, which is at least as large as its
  output, so an explicit size could be exceeded too. The replay was also clipped to
  the unrounded extent of the output, because the history was passed as the region.
- **The renderer no longer strokes or dashes with the paths library.** `path.lisp`,
  `stroke.lisp` and `dash.lisp` replace `prim-arc.lisp`.

**A caller that relied on a raster image growing beyond an explicit `:width` or
`:height` gets a cropped image now.**

## What Genera says

Forms and answers: `Tests/properties/render/genera/`. CLIM 72.0, one session, read from
the pixels of a window.

| Question | Genera | Fork now |
|---|---|---|
| Line of 10, dashes 3 and 7, square, round or butt caps | One dash, nothing at the end | The same |
| Rectangles 3 by 1 and 3 by 3, thickness 5 | Solid, 8 by 6 and 8 by 8 | Solid |

Genera draws only whole pixels, so it does not decide how partly covered pixels look.

## Tests

`Tests/properties/render/` is new and has seven properties. The first five fail on the old
renderer, with the shrunk cases as pins:

| Property | Failure on the old renderer |
|---|---|
| `render.ellipse-outline-moves-by-whole-pixels` | 2 levels after a move by one pixel |
| `render.outline-covers-its-segments` | a pixel at `#x1F1F1F` instead of black |
| `render.ellipse-outline-is-an-even-band` | ink beyond the band |
| `render.dashed-line-is-its-dashes` | a dash after the last gap |
| `render.image-has-the-requested-size` | a larger image |
| `render.small-closed-outline-has-no-hole` | not run there; it was added for a planted defect |
| `render.used-up-outline-has-no-hole` | not run there; it was added for the same defect |

All three planted defects are caught on seeds 1 2 3 5 7 11 42 61 1234 20261223. Before the
last property existed, `render.crossings-use-up-the-outline` survived seed 11, because
random shapes seldom have crossings that use up every side. Every shape of the last
property has them: all 630 possible inputs pass on the renderer and fail with the defect.

The pins were also run at each commit. Each commit cures its own finding and leaves
the later ones failing.

## Drawing marks

Branch `w/prop-drawing` (`d76cbba2`) is merged, and its suite was edited with the lead's
permission. Six marks are removed and all pins kept:

- `drawing.shape.outline-thicker-than-the-rectangle` (12)
- `drawing.scene.translation-moves-curved-outlines` (13)
- `drawing.transform.curved-outlines-have-no-holes` (13)
- `drawing.scene.computed-size-with-negative-coordinates` (17)
- `drawing.shape.dashes-stop-with-the-line` (19)
- `drawing.clip.polygons-signal-nothing` (2), see below

**The oracle is stricter.** It left out the pixels that findings 12, 13 and 19 got wrong,
in the properties without a mark as well. These exemptions are gone. The planted defect
`drawing.stroke-too-thick` replaced a function that no longer exists, so it changes
`stroke-contours` now.

**Finding 2 is avoided, and its cause is not fixed.** With 1200 random triangles as
clips, drawing divided by zero 45 times on the old tree and never on the new one. The
division is in `restrict-line-on-y-interval*` in `Silex/geometry`, called through
`region-contains-region-p`; that code is unchanged. The probable reason is that the
region of the stream now has the exact integers it was given. I could not make the
geometry fail directly: 300 triangles cut by a rectangle with double-float edges
passed.

## FreeType

`mcclim-fonts/clx-freetype` does not load in the flake shell. `cl-freetype2` does, but
`mcclim-fontconfig` and `mcclim-harfbuzz` stop with "Couldn't execute "pkg-config"".
Missing are:

- `pkg-config` and a C compiler, as the shell is made with `mkShellNoCC`
- `fontconfig`, `freetype` and `harfbuzz` with their headers, and `LD_LIBRARY_PATH` for the
  libraries

With these added from the same nixpkgs revision in a scratch shell, the file compiles
without a warning of its own and opens a `:clx-ff` port on a private Xvfb. For 6 strings
in 3 text styles, the width equals the cursor motion and widths add up. Nothing was
drawn with it. `flake.nix` was not changed.

## Speed

Time for one shape on a 600 by 600 image, best of 5 runs of 200:

| Shape | Before (ms) | After (ms) |
|---|---|---|
| Line | 0.230 | 0.230 |
| Rectangle outline | 0.340 | 0.340 |
| Circle outline, radius 200 | 1.000 | 1.065 |
| Filled circle, radius 200 | 1.200 | 1.180 |
| Circle outline, radius 8 | 0.455 | 0.135 |
| Dashed line | 0.595 | 0.395 |

## Gates

Run on `0da47c91`, one job per slot, `agent-job --memory-max 4G -- nix develop -c`.

| Command | Exit | Result |
|---|---|---|
| `scripts/properties`, seeds 1 2 3 7 21 42 61 99 1234 31337 777777 20261223 | 0 | 1085 of 1088 checks each, 3 skipped (deep budget only) |
| `scripts/test` | 0 | 2218 checks in the last suite, 87 warnings (baseline 87) |
| `scripts/parity-genera` | 0 | 834 checks; no listed gap started to agree |
| `scripts/gui-replay-all` | 0 | 19 runs |
| `scripts/properties --planted --suite drawing --seed 7` | 0 | 7 of 7 caught, on the sources of `0da47c91` before the commit |

After merging master `4a398894` and adding the last property:

| Command | Exit | Result |
|---|---|---|
| `scripts/properties --planted --suite render`, the 10 seeds above | 0 | 3 of 3 caught each |
| `scripts/properties --seed 11` | 0 | 1093 of 1096 checks, 3 skipped (deep budget only) |

## Open

- **Loading the FreeType system changes the other fonts.** It redefines
  `mcclim-truetype:font-ascent` and `font-descent` for the whole image. Seen in the
  compiler output, not tested.
- **Lines that cross themselves** can still be too dark in partly covered pixels at the
  crossing, because the coverage of both parts is added.
- **Miters are cut off at 4 times half the thickness**, as before. The specification
  gives no limit.

## Not run

- Deep property runs, and with them the comparisons with SVG and PDF.
- SDL2, and drawing with the FreeType medium.
