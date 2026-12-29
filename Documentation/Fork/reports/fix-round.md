# Filled rectangles of the raster renderer

Branch `w/fix-round`, with master `ce83e596` merged in as `a7867177`. Not pushed.

The rule for an edge exactly on a pixel center has changed since: it goes up, as on CLX and on
Genera. See `backend-suite.md`, "The renderer rounds halves up". The rest holds.

## Summary

- The raster renderer rounded a filled rectangle outwards. It now fills the pixels whose
  centers are inside, as it does for polygons and clipping regions.
- Both pins in `scripts/sdl2-known-failures.txt` are gone, and both replays pass on SDL2.
- `medium-clear-area` ignored the transformation of the medium. It applies it now.
- Text is placed by the same rule, so it keeps its place in a rectangle at half pixels.
- SDL2 and CLX draw the same pixels for a rectangle, unless an edge is exactly on a pixel
  center. CLX is then one pixel further right or down.
- **Two SDL2 replays fail now and then, on master too**: `debugger-abort` and
  `frame-disable-enable`. The SDL2 gate passed on its second run on this merge.

## Cause

`with-brushes` in `Extensions/render/utilities.lisp` used `floor` for the first corner and
`ceiling` for the second. Before the fix, on the raster renderer:

| Drawing | Result before |
|---|---|
| Rectangle 8 wide, at each fractional eighth | 9 columns, where the polygon has the ink of 8 |
| Rectangle 1 wide, at a fraction | 2 columns |
| Clearing under a translation of 3.25 | columns 0 to 7 instead of 3 to 10 |

## Every place that rounds

Changed:

| Place | Change |
|---|---|
| `with-brushes`, used by `fill-image`, `clear-image`, `fill-image-mask` and for the bounds of a design in `draw-contours` | Uses the new `rectangle-pixels`: `(ceiling (- edge 1/2))` for all four edges |
| `medium-clear-area` | Transforms its corners first |
| `draw-glyphs/fast` | The origin of the text uses the same rule. It rounded halves up |

Not changed:

| Place | Reason |
|---|---|
| `clip-to-rectangle` | Had this rule already. It now shares `rectangle-pixels` |
| `+pixel-center+` in the same file | Is this rule |
| `copy-image`, `blend-image`, `%medium-draw-image`, `%combine-images` | Copying an area. See "Open" |
| `%medium-fill-image-mask` | Uses `floor` on the offset of the mask. Glyphs pass integers |
| `%create-mirror-image`, `%set-image-region`, `output-to-image.lisp` | `ceiling` gives the size of an image, which must hold all output |
| `coverage.lisp`, `path.lisp` | Finds the pixels that an antialiased contour touches, or counts segments |
| Rounding of colors | Not geometry |

`Backends/RasterImage` rounds only sizes of images, so nothing changed there.

## Tests

In `Tests/properties/render/strokes.lisp`, because a new file needs a change of `mcclim.asd`:

| Property | Before |
|---|---|
| `render.rectangle-is-its-pixel-centers` | Fails, shrunk to `:rectangle 0 1 1 1/8 1/8` |
| `render.rectangle-covers-the-pixels-of-its-polygon`, for drawing one, drawing several and clearing | Fails, shrunk to `:rectangle 0 1 1 2 17/8` |
| `render.text-moves-with-a-rectangle` | Fails at half pixels, shrunk to `1 13/2` |
| `render.pattern-shows-every-pixel-once` | Passes. It guards the change |

Polygons are antialiased and rectangles are not. The polygon property therefore compares
the share of whole columns and rows: a column belongs to the polygon if at least half of it
is covered, with a tie going to the shape on its right or below.

With the render suite at seed 41, 2 of 33 checks failed before the fix. After the change of
`with-brushes` alone, 3 of 39 failed, all for clearing under a transformation. Now all 42
pass. Eight pins were added.

| Planted defect | Caught by |
|---|---|
| `render.rectangles-are-rounded-outwards` | `render.rectangle-covers-the-pixels-of-its-polygon` |
| `render.clearing-ignores-the-transformation` | `render.rectangle-covers-the-pixels-of-its-polygon` |
| `render.glyphs-are-placed-further-right` | `render.text-moves-with-a-rectangle` |

## Comparison with CLX

One application drew the same rectangles in a CLX and an SDL2 window, after the fix.

- The pixels are the same unless an edge is exactly on a pixel center.
- On a center, CLX rounds the corner up before it calls X. A rectangle 8 wide at .5 covers
  columns 1 to 8 on CLX and 0 to 7 on SDL2. The size is the same.
- The same tie decides whether a rectangle thinner than a pixel is visible. One of width .5
  at 0 shows one pixel on CLX and none on SDL2; at .5 it is the reverse.
- On CLX, a polygon with the same corners covers the same pixels as the rectangle.

The backends agree except for this tie. The comparison was run before the change to text,
and drew no text. SDL2 was not compared before the fix.

## `region-of-whole-pixels`

No change is needed. It grows the region by half a pixel and then to whole native pixels.
Edges on whole pixels round to themselves, so the background and the clipping region cover
the same pixels as before. This is from reading the code. The repaint properties of the
`robust` suite pass on the 12 seeds, and the replays pass.

## The two trials of the lead

| Tree | `records.moved-history-replays-translated:103:12:16` | `robust.raster.window-equals-repaint:101:15:19` |
|---|---|---|
| Master `ced44cd1` | fails, 3 of 3 | fails, 3 of 3, 116 pixels |
| The same with this change | passes, 3 of 3 | fails, 3 of 3, the same 116 pixels |
| `36f0a24d`, with master `09ba12ee` | passes | fails, 116 pixels |
| `a7867177`, with master `ce83e596` | passes | passes |

The rounding change makes the first pass and does not alter the second. The second passes
since the drag-and-drop fix was merged.

## What applications will notice

On the raster and SDL2 backends, and others that use this renderer:

- A filled rectangle at a fractional coordinate is no longer up to a pixel larger on each
  axis. Neighbors that share an edge no longer overlap.
- A filled rectangle thinner than a pixel can draw nothing, if it has no pixel center
  inside. It always drew something before. A thin rule should be a line, or a pixel wide.
- Text at exactly half a pixel is one pixel further left or up.
- `medium-clear-area` follows the transformation of the medium, as on CLX. Code that
  transformed the corners itself to make up for this must stop doing so.

## Replays that fail now and then on SDL2

Neither depends on this change. "Without" is master `09ba12ee`, "with" is `36f0a24d`.

| Replay | Without | With |
|---|---|---|
| `debugger-abort key`, failures per abort | 9 of 41 | 8 of 46 |
| `frame-disable-enable`, failures per run | 2 of 12 | 0 of 12 |

- `debugger-abort`: after a key closes the debugger and the Listener gets the focus, the
  first characters typed can be lost. The Listener got `* 123 456)` for `(* 123 456)`. In
  ordinary runs of the case it failed 0 of 10 times without the change and 3 of 11 with it,
  so the step was repeated as above. The cause was not looked for.
- `frame-disable-enable`: the log has `toggled 2` without the `FRAME-VISIBILITY` before it.
  The window did what it should. Two threads that write to the log at once would explain
  this; that was not verified.

## Open

- Copying an area uses `round`, which sends halves to the even number. At exact halves it
  can differ by a pixel from the rule used here. This was found by reading, not tested.
- The two replays above can fail the SDL2 gate at random.

## Gates

All on `a7867177`, as `flock ... agent-job --memory-max 4G -- nix develop -c ...`, one job
at a time.

| Command | Exit | Result |
|---|---|---|
| `scripts/properties --seed N`, N from 41 to 52 | 0 | PASS for each of the 12 |
| `scripts/properties --planted --seed N`, N 41, 42, 43 | 0 | PASS for each |
| `scripts/test` | 0 | 87 warnings, baseline 87 |
| `scripts/parity-genera` | 0 | no failure |
| `scripts/gui-replay-all` | 0 | 49 runs pass |
| `scripts/gui-replay-all --backend sdl2`, first run | 1 | `frame-disable-enable` fails, 48 pass |
| `scripts/gui-replay-all --backend sdl2`, second run | 0 | 49 runs pass |

After these runs only comments were removed, from `Tests/properties/render/strokes.lisp`.
`scripts/properties --suite render --seed 41` then passed with 42 checks. The last comment, a
heading, was removed after that run.

Failures of earlier runs, before the last merge:

- Seeds 41 and 42 stopped at the CPU limit in three properties of text and tables. They
  passed later. Without and with this change, the drawing suite used 22.7 to 23.4 s and 21.2
  to 23.5 s of CPU time, and the formatting suite 30.8 to 31.6 s and 30.5 to 31.3 s.
- On CLX, `app-listener-function` got a key twice, and `command-output-visible` did not
  settle within its CPU limit. Each then passed 5 of 5 times on both trees.
- On SDL2, `debugger-abort` failed on `36f0a24d`, as described above.
- Two runs of `scripts/test` and one of the CLX replays were killed for memory and repeated.

## Not run

- The GitHub workflow on this branch.
- `scripts/properties --deep`.
- SDL2 under a window manager or on Wayland.
