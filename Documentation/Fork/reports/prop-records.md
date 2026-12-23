# prop-records: output record properties

Branch `w/prop-records`, based on `43693062`. Brief 5.3 of
`Documentation/Fork/plans/properties.md`: every law of section 2.3 has a
property in `Tests/properties/records/`. No product code changed.

- **22 properties hold and 14 are known failures**, with 15 pinned descriptors.
- **All 9 planted defects are caught**, including the five in the brief.
- **Suspicions 23 to 26 are confirmed.** The other failures are new. The worst
  are three kinds of bounds that are too small, so that replay leaves output out,
  and text that is recorded while recording is disabled.
- **The deep run passes.**

## Results

All commands ran through `agent-job --memory-max 4G -- nix develop -c`, one at a
time.

| Command | Result |
|---|---|
| `scripts/properties --suite records --seed 20261223` | exit 0, 13 s |
| `scripts/properties --planted --suite records --seed 7` | exit 0, 16 s |
| `scripts/properties --deep --suite records --seed 5` | exit 0, 91 s |

    PROPERTY-RUN seed=20261223 budget=quick sbcl=2.6.8
     Did 51 checks.
        Pass: 51 (100%)
        Skip: 0 ( 0%)
        Fail: 0 ( 0%)

    PROPERTY-RUN seed=5 budget=deep sbcl=2.6.8
     Did 51 checks.
        Pass: 51 (100%)

The 51 checks are 36 properties and 15 pins. A known failure counts as a pass
here, and its random trials do not run while a pin still fails.

Planted defects:

    PROPERTY-RUN seed=7 budget=quick sbcl=2.6.8
    PLANTED-CAUGHT records.diverted-output-moves-cursor by records.output-to-record-leaves-stream-alone
    PLANTED-CAUGHT records.erase-keeps-record by records.erase-checks-membership
    PLANTED-CAUGHT records.extent-never-shrinks by records.extent-is-union-of-children
    PLANTED-CAUGHT records.move-leaves-children by records.extent-contains-children
    PLANTED-CAUGHT records.replay-skips-last-child by records.moved-history-replays-translated
    PLANTED-CAUGHT records.sequence-position-query-strict by records.position-query-matches-brute-force
    PLANTED-CAUGHT records.text-record-drops-last-character by records.output-to-record-leaves-stream-alone
    PLANTED-CAUGHT records.tree-delete-keeps-count by records.recompute-keeps-extent
    PLANTED-CAUGHT records.tree-position-query-strict by records.position-query-matches-brute-force
    PLANTED-SUMMARY defects=9 caught=9 survived=0

- `records.tree-delete-keeps-count` is caught first through a `type-error` in the
  extent code, not through a law. Run alone against it,
  `records.structure-matches-model` fails on the count itself:
  `((:add 0 0 0 0 0) (:delete 0))`, count 1 instead of 0.
- Replaying `records.extent-is-union-of-children:7:5:4` with
  `--defect records.extent-never-shrinks` exits 1 with the shrunk descriptor of
  the planted run, `((:add-group 0 :sequence 0 0 1 1) (:move 1 0 -1))`.

## Suspicions of section 4

| No. | Result |
|---|---|
| 23 | Confirmed, finding 1 |
| 24 | Confirmed, finding 8. With `errorp` true the error is a missing method on `NIL`, not "is not a child" |
| 25 | Confirmed and worse than suspected: the call does not return, finding 7 |
| 26 | Confirmed, finding 11. A record at (5,6) left with only an empty child gets the extent (0 0 0 0); seen in a separate probe, not pinned |

## Findings

`O` is `Toolkits/CLIM/extended-output/output-record.lisp` and `R` is
`record-stream.lisp` beside it. Spec lines are in the Franz copy of
`output-recording.tex` unless another file is named. The two copies of that
chapter differ only in wording that does not affect these findings.

No finding was tried on Genera, so "requires" below means the specification.
Causes come from reading the code. No fix was tried.

### Output that replay leaves out

1. **Tree records miss children when queried with an offset.**
   `records.tree-region-query-with-offset`. `O:845` searches the index with the
   region as given, while `O:836-843` shifts the children. Sequence records are
   correct. The text at 338 gives the offsets without describing them; the two
   standard classes have to agree in any case.
2. **Output clipped to a region outside the sheet gets wrong bounds.**
   `records.clipped-output-keeps-bounds`. `R:766-768` sets the bounds of the
   clipping record to the clip intersected with the current sheet region. Wholly
   outside, they become (0 0 0 0), and the output stays missing if it is moved
   into view. Requires bounds that account for every child (290 ff.).
3. **Bounds of slanted arcs are too small.** `records.arc-stays-in-bounds`.
   `ellipse-bounding-rectangle*` (`Silex/geometry/region-utilities.lisp:1023`,
   called at `O:1582`) puts the extreme points on the axes through the center,
   which is right only for upright ellipses. One arc in a scene was not replayed
   at all. Requires the smallest rectangle that contains the region
   (`bboxes.tex:11`). `prop-geometry` may find the same function.
4. **Bounds of lines leave out square caps.**
   `records.square-cap-stays-in-bounds`. `O:1395` adds half the thickness on each
   side, but the corner of a square cap on a diagonal line reaches further. The
   file's own TODO mentions it. Same requirement as the previous item.

### Recording and drawing switches

5. **Text written with recording disabled is recorded, and on the raster stream
   not drawn.** `records.disabled-recording-keeps-text-out`,
   `records.text-replay-equals-drawing`. `R:509` always collects text in a text
   record, and `R:462-476` adds it to the history without testing
   `stream-recording-p`. Drawing is left to a repaint. Requires that recording is
   disabled and output is drawn (808 ff.).
6. **A raster stream that records does not draw.**
   `records.recording-stream-draws`. With recording on, `O:1053` only makes the
   record and relies on a later repaint, and the raster stream ignores repaints
   (`Backends/RasterImage/sheets.lisp:44`). Requires the drawing method to run
   after recording when `stream-drawing-p` is true (693). Streams that do repaint
   were not tested.

### Record tree

7. **Adding a record to a descendant two or more levels down does not return.**
   `records.add-rejects-distant-ancestor`. `O:457` compares only the immediate
   parent; `find-output-record-sheet` (`O:186`) then probably walks the cycle
   forever. The specification names no error; section 2.3 of the plan asks for
   one. The property reports `:HUNG` after half a second.
8. **`(delete-output-record child tree nil)` signals for a record that is not a
   child.** `records.tree-delete-ignores-foreign-child`. `O:771` searches the
   index with `NIL`. Requires an error only if `errorp` is true (306).
9. **The same call on a sequence record changes its bounds.**
   `records.sequence-delete-ignores-foreign-child`. The `:after` method at `O:467`
   runs although nothing was deleted and takes in the rectangle of a record that
   belongs to another parent. An empty record grows to that rectangle.
10. **`clear-output-record` does not restore the initial extent.**
    `records.clear-restores-initial-extent`. `O:483` resets to the slots `x` and
    `y`, which `O:581` overwrites when a child changes or is deleted. Requires the
    initial state (315).
11. **`tree-recompute-extent` includes empty children.**
    `records.recompute-ignores-empty-children`. `O:590-610` has no test for an
    empty rectangle, unlike `O:506-531`. An empty compound record at the origin
    stretches the result to (0,0).
12. **An empty child that moves or is cleared stretches its parent.**
    `records.extent-ignores-empty-children`. The shortcut at `O:559` merges the
    child's rectangle without testing whether it is empty.
13. **Region queries on tree records skip children without width or height.**
    `records.region-query-agrees-on-thin-children`. `O:836` builds a new
    rectangle, which is `+nowhere+` when it is flat; sequence records test the
    child itself.

For findings 11 and 12 the specification asks only for a rectangle "large enough"
(375, 388), so the result is permitted. They are listed because McCLIM's own code
treats empty records as having no extent and does so inconsistently. Finding 13
is likewise a difference between the two classes, not a clear violation.

## Limits of the properties

- Rectangles that only touch count as overlapping in region queries, as McCLIM
  does. Suspicion 15 belongs to `prop-geometry`.
- Replay equals drawing exactly, except in scenes with arcs: up to 8 pixels for
  each arc may differ by more than 64 of 255 levels. The record stores the end
  angle above the start angle, so the renderer splits the same arc elsewhere.
- After a move, up to 8 pixels for each operation may differ by more than 2
  levels, because moving makes coordinates double floats.
- Scenes with arcs use upright ones, and the test that a region replay is complete
  uses no square caps and no clipping, so findings 3 and 4 do not hide others.
- `records.region-replay-stays-inside` allows one extra column and row, for the
  raster clipping defect in the `prop-harness` report.
- The replay properties cancel the layout that a growing history asks for, through
  the internal `needs-layout-p`. Otherwise the raster stream replaces its image by
  a new one filled with `#x88FF88` (`Extensions/render/types.lisp:48`), losing
  what was drawn, and shifts its origin. That behavior has no property.
- Only the raster backend was used.

## Not run

- The whole property suite and `scripts/test`: only the records suite was run.
- Any comparison on Genera.
