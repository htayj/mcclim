# Report: fix-redisplay

Branch `w/fix-redisplay`, with master `b73f7b1c` merged in as `4f8c1bd8`. All five assigned defects of
`robust-faults.md` are fixed, and both items of `fix-drag.md`. Their known-failure marks and
the line in `scripts/clx-known-failures.txt` are gone.

| Defect | Commit | Cause |
|---|---|---|
| `cleared-pane-is-redisplayed` | `dbf9a170` | The pane kept a record that was no longer in its history |
| `failed-incremental-display-is-completed` | `a4f695d2` | Two causes, see below |
| `graph-is-drawn-at-once` | `6719644c` | The graph moved after its place was noted for the repaint |
| `translated-text-is-drawn-at-once` | `42da5122` | Text was drawn with the transformation, its record had bounds without it |
| `fault-two-frames scrolled` (CLX) | `31b6bd94` | The clipping rectangle was a row larger than the pane |
| Tooltip of a `highlight-presentation` method | `d790d75f` | `replay` recorded what it drew |
| `medium-clear-area` on a recording stream | `c603ed22` | The method did nothing |

## The defects

**Cleared pane.** `redisplay-frame-pane` looks whether the top level record is still in the
history, and displays from scratch if not. Franz looks for an empty history. This also
covers a record that was erased, and `clear-output-record` on the history.

**Interrupted redisplay.** Two things were wrong:

- A record took its new cache value before its body ran. A body that was left by a throw then
  counted as displayed. A record now notes whether its body returned.
- Text in a new output record that was left early stayed open on the stream and went into the
  history with the next output. It is dropped with its record now.

**Graph.** It is moved to the cursor before it enters the history.

**Text under a transformation.** The bounds were right and the drawing was wrong. Genera
answered, with the cursor at 50, 60 and the text "part":

| Under | Bounds of the history | Cursor |
|---|---|---|
| No transformation, translation, scaling or rotation | 0 0 82 72 | 82 60 |
| `draw-text*` at 50, 60 under a translation of 7, 5 | 0 0 89 67 | 50 60 |

Franz draws stream text with the identity transformation, too.

**CLX.** The interactor starts at y 168.98. A rectangle there is drawn from row 169, but the
clipping rectangle began at row 168, which belongs to the border. A line that was scrolled
half out was painted into it. The corners of a clipping rectangle are now rounded with
`round-coordinate`, as `clx-draw-rectangle` rounds them, ties included. Only
`region->clipping-values` changed. The bounds of a mask for other shapes still cover the
whole shape.

**Tooltip.** The specification says that `replay` turns recording off and does nothing if
drawing is off, and Franz does so. Nothing in `Extensions/tooltips` had to change.

**`medium-clear-area`.** On Genera the stream has no method for it. On the medium of the
stream it leaves the history as it is. The fork accepts streams here, so it clears the
window and records nothing, as the copying functions do.

## Where Genera is not followed

- After an interrupted redisplay Genera misplaces a line. The specification decides.
- After a throw out of `with-new-output-record` Genera keeps the text. "part" and the "next"
  written after it become one record of bounds 0 0 64 12, at the corner of the window and
  not at the cursor. The fork drops "part".

The forms and answers are in `Tests/properties/redisplay/genera/transformed-text`.

## Tests

| Test | Planted defect that a pin catches |
|---|---|
| `robust.raster.cleared-pane-is-redisplayed` | `robust.cleared-panes-keep-their-updating-record` |
| `robust.raster.failed-incremental-display-is-completed` | `robust.interrupted-output-counts-as-displayed`, `robust.abandoned-text-stays-open` |
| `robust.raster.graph-is-drawn-at-once` | `robust.graphs-are-announced-elsewhere` |
| `robust.raster.translated-text-is-drawn-at-once` | `robust.stream-text-is-transformed` |
| `redisplay.interrupted-redisplay-is-completed`, new | `redisplay.interrupted-bodies-count-as-displayed` |
| `redisplay.text.transformation-does-not-move-stream-text`, new | `redisplay.stream-text-is-transformed` |
| Replay `clip-rounding`, new | Its three `planted-*` runs |

- `robust.raster.command-output-is-drawn-at-once` and `robust.raster.abort-repaints-frame` no
  longer leave out graphs, translated text and the incremental pane.
- `ledger.replay`, `ledger.medium-clear-area` and the replay `tooltip-highlight` are new. The
  replay left 4225 pixels before the fix and leaves none now.
- `clip-rounding itself` compares 128 rectangles at every eighth of a pixel: drawn, clipped to
  themselves, cut out of a larger one, and cut out all at once. A clipping rectangle that is
  too large passes the second comparison, so the other two are needed.
- `clip-rounding scrolled` scrolls text, lines, rectangles, patterns and ellipses through the
  edge of a pane at a fractional position. The window equals its repaint, and the border above
  does not change.

| Planted on CLX | Pixels that differ, for the three comparisons |
|---|---|
| Rounding outwards, as before | 0, 1535, 1535 |
| The tie of the raster renderer | 201, 403, 403 |

SDL2 has no such function to plant a defect in. The planted runs pass there without one.

## Who depended on the old behavior

I searched `Applications`, `Examples`, `Extensions`, `Libraries`, `Toolkits` and `Backends`
for transformations around output, and followed the functions and presentation methods that
are called inside them.

**Stream text under a transformation: nothing.**

- Clouseau, Functional-Geometry, Scigraph and the graphs and images of the Listener draw shapes
  or use `draw-text*` there. The Debugger uses no transformation.
- The labels of `Extensions/dot` are written before the transformation is set, and are moved
  as records.
- `Examples/seos-wrfg.lisp` writes text in first quadrant coordinates. The baseline is at 0
  there, so the text was not displaced. Screenshots of master and of this branch show it in
  the same place.

**`replay`: Drei, fixed in `da654924`.** A Drei pane drew its cursors through `replay`, into the
output record of the cursor, and measured that record to make the pane large enough. With
the new `replay` the record stayed empty:

| On CLX | Master `ee8e89d1` | `432b71fc` | Now |
|---|---|---|---|
| Cursor recorded after "hello" | At 46 | Not at all | At 46 |
| Width of the pane when the cursor passes its edge | 288 | 285 | 288 |

The cursor on the window was right in all three, because a repaint draws it again. Drei calls
`display-drei-view-cursor` now, as its documentation says. The other callers of `replay` and
`stream-replay` draw with recording off already: PDF, PostScript, SVG, the raster image,
`Examples/stopwatch.lisp` and Scigraph.

No check loaded Drei before. The replay `drei-cursor` types into a Drei pane, moves the cursor
and erases. It passes on both backends and fails on `432b71fc` on both. On SDL2 it failed there
because of the typing, so I also ran `432b71fc` with only the typing fixed: it fails because of
the cursor.

**Typing into Drei on SDL2, fixed in `55e6c198`.** SDL2 reports typed characters as committed
text, which a Drei gadget ignored. This was so on master too.

**The input editor of Drei is not in use.** The fork uses `standard-input-editing-stream`. No
class in the tree is built on `drei-input-editing-mixin`.

### Found in Drei and not fixed

- A line that is wider than the pane ends the application with an index error in
  `bounding-rectangle*` of the view. Master does the same. `draw-stroke` changes the size of the
  pane while the lines are being counted, which seems to start a second display inside the
  first one.
- Seven checks of `drei-mcclim/test` fail, the same ones on master: `forward-delete-paragraph`
  and `forward-kill-paragraph` (two each), `indent-form-3`, `indent-form-4` and
  `lisp-syntax-comment-region`. No gate runs this suite. It has two new tests,
  `displayed-cursor-is-recorded` and `committed-text-is-inserted`, which fail on `432b71fc`.

## What applications will notice

- **Stream text ignores the user transformation.** `write-string`, `format` and presenting as
  text inside `with-translation`, `with-scaling` or `with-rotation` go to the cursor. Before,
  they were drawn displaced, and cut off until a repaint. Use `draw-text*` or move the cursor
  to place text. Nothing in the tree depends on the old behavior, see below.
- **`replay` no longer records.** Code that used it to copy a record into a history must add the
  record itself. With drawing off it does nothing.
- `medium-clear-area` on a pane has an effect now.
- A pane with incremental redisplay comes back after `window-clear`.
- After an interrupted redisplay the body that was left, and those around it, run again even if
  their cache values have not changed.
- On CLX, clipping to a rectangle at a fractional position can hide a row or column that was
  visible before. A clipping rectangle without a pixel center in it hides everything.

## Not done

- The unsafe concurrent hash table access of `robust-faults.md` did not appear in the logs of the final gate.
- The suite of Drei was not run again after `b73f7b1c` was merged.

## Gates

On `4f8c1bd8`, one job at a time, each on its first try. Only this report changed after it.

| Check | Result |
|---|---|
| `scripts/test` | Exit 0, 49 and 3422 checks, 87 warnings (baseline 87) |
| `scripts/parity-genera` | Exit 0, 856 of 856 |
| `scripts/properties`, seeds 401 to 406 | Exit 0 each |
| `scripts/properties --planted --seed 407` | Exit 0, 161 defects, all caught by a pin, 156 also by random trials |
| `scripts/gui-replay-all` | Exit 0, 66 runs, no known failures |
| `scripts/gui-replay-all --backend sdl2` | Exit 0, 66 runs, no known failures |

The separate commits were not run through the gates one by one.
