# Report: gap-ledger

Worker `gap-ledger`, branch `w/gap-ledger`, 2026-12-23. Brief: close the 60
disagreements between the specification and the fork that the mechanical ledger
lists.

## Result

The count went from 60 to 1. Five of the 60 were closed by `w/gap-editor`
(`with-accept-help`, `completing-from-suggestions`) and `w/gap-ptypes`
(`presentation-default-preprocessor`, `present`, `with-output-as-presentation`),
which are in master now.

| | Before | Now |
|---|---|---|
| `conforms` or `extended` | 1,425 | 1,478 |
| `genera-agrees` | - | 6 |
| `optional-absent` | 3 | 3 |
| `not-in-published-text` | 24 | 24 |
| Disagrees | 60 | 1 |

The one left is `medium-copy-area`: the SDL2 OpenGL medium has no method. PDF,
PostScript and SVG have. `Backends/SDL2` was not in this task.

`format-items` was defined twice. The definition in
`presentations/typed-output.lisp` loads later and was the one in force: it encloses
each item in a presentation when `:presentation-type` is given, and presents the
items when there is no printer. It names its keywords now and does the same as
before. The other, in `table-formatting.lisp`, did neither and is gone.

Six entries have the new status `genera-agrees`: the fork has the argument list
of CLIM 72.0 on Genera and the specification has another. They are counted as
agreeing, and `summary.md` lists them in a section of their own.
`Tests/parity/genera/probes/ledger.lisp` holds the probes (`arguments.*`):

| Operator | Genera, required and optional | Specification |
|---|---|---|
| `medium-draw-polygon*` | 4, 0 | 3, 0 |
| `medium-draw-rectangle*` | 6, 0 | 5, 0 |
| `medium-draw-rectangles*` | 3, 0 | 2, 0 |
| `medium-draw-ellipse*` | 10, 0 | 9, 0 |
| `note-output-record-child-changed` | 6, 5 | 6, 5 and `&key check-overlapping` |
| `propagate-output-record-changes` | 3, 7 | 3, 8 |

One comparison rule changed: optional arguments in front of `&rest` count as
named. This moved `with-bounding-rectangle*` from `keywords-unnamed` to
`extended`; its four coordinates are optional because it also takes keywords.

## Behaviour changes that applications will notice

- **`read-bitmap-file` takes the type first**: `(type pathname &key)`. The only
  callers in the tree with the old order were in `bitmaps.lisp`.
  `make-pattern-from-bitmap-file` takes `:type`, and still takes `:format`.
- **`with-graft-locked` takes `((graft) &body body)`** and holds a recursive
  lock. It has no caller in the tree.
- **Redisplay argument lists.** `compute-difference-set` returns five values and
  not a list. `note-output-record-child-changed` and
  `propagate-output-record-changes` take the five lists as optional arguments
  and no longer take `:difference-set` or `check-overlapping`. A method on one of
  them has to be changed. `redisplay-output-record` takes positions.
- **`decache-output-record` is now `decache-child-output-record`**, the name that
  was exported without a definition.
- **Command buttons in dialogs are cached.** A button whose prompt changes under
  one query identifier has to give `:cache-value`.
- **Default buttons draw a heavy border** (`:show-as-default`).
- **A text margin of NIL** gives the default right margin again.
- **`streamp` in CLIM and CLIM-LISP is another symbol than `cl:streamp`.** A
  package that uses COMMON-LISP and CLIM without shadowing already had a conflict
  on `interactive-stream-p`; one that shadows only that name now has a conflict
  on `streamp` too. No package in the tree uses both.
- **SVG documents of a fixed size are recorded and then replayed.** Output to
  the stream is the same. A program that draws straight on the medium writes
  before the rest of the document. Each drawing now carries the clipping path of
  the page.
- **SVG clipping in a scaled document** is scaled with the drawing.
- **SVG font families without a font file** are measured as sans-serif. Documents
  without a fixed size signalled an error for them.
- **The test system loads `mcclim-svg`.**

## Decisions

- **Copying in documents.** PDF, PostScript and SVG have no pixels to read back.
  A copy replays the output history of the stream into a new output record, cut
  to the area, with the background of the stream under it. Later output does not
  reach the copy. A pixmap holds such a record and is transparent where nothing
  was drawn. While it records, a stream has a stand-in medium; for these streams
  it is one that can copy.
- **Completion** in `command-table-complete-input` uses the shared completion
  engine. It differs from Genera in ways left alone here: for `"s"` with
  `:possibilities` Genera echoes `"Sh "` and the fork `"s"`; for `"sh"` with
  `:complete-limited` Genera gives `"Sh "` and 4 matches, the fork `"Sh"` and 2.
- **`streamp`** is a generic function of `clim-lisp-patch`, whose default method
  calls `cl:streamp`. Nothing in COMMON-LISP is redefined or unlocked.
  Writing 20,000 lines to a recording stream, two processes for each tree in turn,
  five runs each: 4187 to 4296 ms before, 4074 to 4324 ms after. One such loop
  calls `streamp` no times before and once after. Ten million calls take 28 ms
  before and 71 to 75 ms after, about 5 ns more for each call.
- **`compose-in` and `compose-over`**: Genera builds a lazy composite for each of
  the 36 pairs tried, and none signals an error. The 42 empty methods are gone.

Where Genera was not followed, with the probe values:

- `copy-textual-output-history` on an empty history: an array error on Genera,
  the empty string here. In `known-gaps.lisp`.
- `pointer-boundary-event-kind` without `:kind`: an unbound slot on Genera, NIL
  here, which the specification allows.
- `:button` for a motion event: refused on Genera, required by the specification,
  accepted here.
- `gadget-label-align-x` and `gadget-label-align-y`: unbound on Genera, defined by
  the specification and here. The pane options `:draw` and `:record` are not
  keywords there.

## Tests

`Tests/ledger/` has 43 tests, run by `scripts/test`. All but the two named below ran against the
starting commit `7d83fd7f` in a scratch checkout: 66 of 274 checks failed there,
and every item has a test among them. Samples:

| Test | On `7d83fd7f` |
|---|---|
| `pane-text-margin` | margin 593, not 200 |
| `pane-draw-and-record` | (T T), not (NIL T) and (T NIL) |
| `command-table-complete-input`, `copy-textual-output-history`, `decache-child-output-record` | undefined function |
| `queue-repaint` | "Not implemented yet!" |
| `copy-area.stream`, `.medium`, `.document` | "MEDIUM-COPY-AREA is not implemented for basic MEDIUMs" |
| `copy-area.pixmap` | "Don't know how to allocate a pixmap for a generic medium" |
| `output-record-size`, `graph-hash-table`, `pointer-boundary-event-kind` | initarg error |
| `difference-set`, `propagate-output-record-changes` | invalid number of arguments |
| `compose-all-pairs` | opacity 1/2 in 3/4 gave 9/16, not 3/8 |
| `streamp` | not a generic function |
| `named-arguments` for `format-items` (on the merged tree, before its fix) | ten keywords not named |

- `ledger.named-arguments.others-still-accepted` passes on both sides on purpose.
- The first version of `ledger.copy-area.svg-clip` also passed there. It was
  replaced by one with a scaled document. The new version and
  `ledger.copy-area.svg-font` were not run as tests against the starting commit;
  the font error was seen there with the backend's own example.
- No property was added, so there is no new planted defect. Three properties in
  `Tests/properties/drawing/designs.lisp` lost their known-failure mark and kept
  their pins: `colorless-in-mask`, `transparent-over-transparent` and
  `colorless-over-colored`.

## Checks

At `22505beb`, this branch with master `313db740` merged in:

| Command | Exit | Printed |
|---|---|---|
| `scripts/properties --seed N`, N from 1 to 12 | 0 each | no failure |
| `scripts/properties --planted --seed N`, N from 1 to 3 | 0 each | `defects=104 pinned=104 random=103` |
| `scripts/test` | 0 | 3,115 and 49 checks pass; 87 warnings, baseline 87 |
| `scripts/parity-genera` | 0 | 825 checks pass |
| `scripts/gui-replay-all` | 0 | `PASS: 19 runs` |
| `Tools/parity/run` | 0 | 1 disagreement |
| `Tools/parity/selftest.py` on the new ledger | 0 | 19 tests, OK |

The planted defect that random trials miss is `render.crossings-lose-their-triangle`;
its pin catches it. An earlier round failed: the three marks named above, one
argument too many in `propagate-output-record-changes`, and three warnings. All
of these are fixed.

SVG documents before and after, for the examples in `svg-backend-tests.lisp`,
with a fixed size and without: every shape and transformation is the same. The
files differ in resource names and, with a fixed size, in the added clipping path.

## Not done

- PDF and PostScript output was checked by its text and by the output history. No
  viewer was used, and no SVG was looked at as an image.
- The deep-budget comparisons of SVG and PDF with the raster backend were not run.
- `:hash-table` is used only when it is given; no default table is made.

## Files outside the first list

All agreed with the lead: `extended-output/record-stream.lisp`,
`Extensions/bitmap-formats/bitmaps.lisp`, `Silex/geometry/bounding-rectangle.lisp`,
`Silex/system/patch.lisp`, `Toolkits/CLIM/clim-core.asd` (one component, the new
file `extended-output/recorded-pixmaps.lisp`),
`Toolkits/CLIM/presentations/typed-output.lisp` (`format-items`). `Tests/properties/drawing/designs.lisp`
was edited before asking, and the lead agreed afterwards.

Commit `f460e44c` removed the commands tests from `mcclim.asd` by mistake;
`34ed2370` restores them.
