# fix-records: the failures after the geometry merge and the 14 findings of prop-records

Branch `w/fix-records`, based on `6f8e6b70`.

- **All 14 known failures of prop-records are fixed.** No `:known-failure` mark is
  left in `Tests/properties/records/`, and every pin stays.
- **A second round**, on master `6ba21bec`, fixed the bounds failure of seed 61, the
  sign of the query offsets and the default `:align-y` of table cells; see "Second
  round". The sections before it describe the first round.
- **One timeout is unexplained**: seed 61 stopped once in a records property and passed
  in every other run; see "Second round".

## Failures after the geometry merge

| Seeds | On `89bef5c9` | Cause |
|---|---|---|
| 21, 42, 99, 777777, 20261223 | pass | Recorded slices transformed their angles by the inverse |
| 31337 | fails too | The bounds left out the corners of square caps (finding 4) |

- The slice angles were also wrong under a reflected quarter turn, not only under a
  scaling that is not uniform. All five seeds failed that way.
- Nothing in `Silex/geometry` had to change. The record now calls
  `climi::transform-ellipse-angles`.
- `records.arc-stays-in-bounds` passes because of the geometry fixes; its mark is gone.

## Findings

Numbers are those of `prop-records.md`.

| Nr | Commit | Change |
|---|---|---|
| 3, 4 | `6a944539` | Slice angles as above. Square caps are included in the bounds of lines, open paths, arcs and dashed outlines, and round caps of dashes at bevelled corners |
| 1, 13 | `0f31f460` | A tree record shifts the region once, as sequence records do, and tests the child itself |
| 2 | `28b54a2d` | A clipping record has the bounds of its clipped children, whatever the sheet region is |
| 5 | `9e10aa4d` | A text record keeps the recording and drawing switches it was opened with, and closing it obeys them |
| 6 | `c0f3084e` | A stream that ignores repaints draws a record when it joins the history |
| 7 | `ded8710f` | Adding a record to any of its descendants is an error |
| 8 | `a08d4a4d` | A record that is not a child is found out before the index is searched |
| 9 | `4e09fbb0` | Nothing is recomputed, and no sheet is reported lost, if nothing was deleted |
| 10 | `dd697e41` | A record without children has the extent (0 0 0 0) |
| 11 | `d406108f` | Computing an extent from scratch leaves empty children out |
| 12 | `de7e025a` | So does the update after a child has changed |

Two commits hold two findings each, because one change fixes both.

- **5**: `with-output-recording-options` cannot close the open text record when it is
  entered, as the specification asks, because the text metrics call it while a
  record is open. The record is closed when text is next written under other
  switches, or earlier by anything that closes it now.
- **6**: PDF, PostScript and the raster backend record with drawing off and replay
  afterwards, so nothing is drawn twice.
- **10**: the property is now `records.clear-resets-extent-to-origin`. It also covers
  deleting every child.

New properties: `records.transformed-arc-stays-in-bounds`,
`records.outline-stays-in-bounds` and `records.switched-recording-keeps-its-text`.
The first two fail on the old product code. The third was not run against it. The
replay properties now use slanted arcs, and square caps in region replays.

## What Genera says

Forms and answers: `Tests/properties/records/genera/`. CLIM 72.0. Each pair is a
sequence record and a tree record, which always agreed.

| Question | Genera | Decision |
|---|---|---|
| Region query, child without width | Found | Followed (13) |
| Extent after clearing, or deleting the last child | (0 0 0 0), also for a record made at (7,9) | Followed (10). The specification says "initial state" |
| Leaf (50 50 60 60) and an empty record | (0 0 60 60) | **Not followed** (11, 12) |
| Line (100,100) to (130,130), thickness 6 | (97 97 133 133) for every cap | **Not followed** (4) |
| Rectangle (0 0 100 100) clipped to (20 20 40 40) | (0 0 100 100) | **Not followed** (2) |
| Deleting a foreign record with `errorp` false | An error in both classes | **Not followed** (8, 9) |
| Adding a record to itself | Does not return | **Not followed** (7) |
| Cursor after text written with recording off | Moves | McCLIM does the same |

Reasons for the divergences:

- **Empty children**: coordinates on Genera are relative to the parent, so an empty
  child stretches it to its own origin. In McCLIM's absolute coordinates it would
  stretch to the corner of the window. The specification asks only for a rectangle
  that is large enough, and unit tests in the fork expect empty records to count for
  nothing.
- **Caps**: the corner of a square cap lies outside Genera's rectangle, so a replay of
  a region can leave it out.
- **Clipping**: McCLIM records the clipping region, so the smaller rectangle still
  contains everything that is drawn.
- **Foreign records**: `errorp` exists to prevent the error. The tree record fails with
  another message, "was not an ancestor of NIL", which looks accidental.

**The probe for finding 5 is inconclusive.** Genera reported no record for text
written with recording off, but none for ordinary text in that pane either. Finding 5
follows the specification.

## Gates of the first round

`nix develop -c`, one job per slot, `agent-job --memory-max 4G`, product code at
`de7e025a`.

| Command | Result |
|---|---|
| `scripts/properties --suite records`, seeds 1 2 3 7 21 42 99 1234 5150 31337 777777 20261223 | exit 0 on all, at `6a944539`; at `de7e025a` as part of the whole suite |
| `scripts/properties`, the same 12 seeds | exit 0 on 10; exit 1 on 21 and 20261223, layout suite only, as on `6f8e6b70` |
| `scripts/properties --deep --suite records --seed 5` | exit 0, 68 of 68 checks |
| `scripts/properties --planted --suite records --seed 7` | exit 0, 9 of 9 caught |
| `scripts/test` | exit 0, 2159 checks, 87 warnings (baseline 87) |
| `scripts/gui-replay-all` | **exit 1, 10 of 10 runs failed**, while `/tmp` was full |
| The same with a private `/tmp` on disk | exit 0, 10 runs |

The shared `/tmp` had no space left, and no X server came up. The second replay run
had `/tmp` bound to a directory under `/var/tmp` in its own mount namespace; the
scripts and the shared `/tmp` were not changed.

## Second round

### Seed 61: one pixel outside the bounds of an ellipse

The record is right; the pixel comes from the renderer. The case is

    records.transformed-arc-stays-in-bounds (:ellipse 6 29 11 0 -6 16 nil nil) nil 1 1/2

Scaled, the ellipse reaches y = 38.5, and its outline of thickness 1 ends exactly at
39. The raster renderer strokes a curve as short segments, and with `:miter` each joint
reaches slightly beyond the curve. Pixel (0,39) changes by 1 level of 255. With `:round`
or `:bevel` nothing changes. The renderer was not edited. The property now allows one
level outside the bounds of curves; straight shapes stay exact. Pinned as `pin-3`.

### Sign of the query offsets

`map-over-output-records-overlapping-region` and
`map-over-output-records-containing-position` add the offsets to the region or point, as
on Genera and in Franz. With a leaf (0 0 10 10) and x-offset 100, Genera finds it from
x = -95 and not from 105. The specification does not say. The replay methods negate the
offset they pass, also the two in `table-formatting.lisp`. **Code outside the fork that
passes offsets to these functions has to change its sign.**

`records.offset-replay-is-complete` is new. It fails if the two table methods keep the
old sign.

### Default `:align-y`

`formatting-cell` puts cells at the top by default, as on Genera. The probe and the
decision on `:baseline` are in `fix-formatting.md`. The new property
`formatting.table.cells-default-to-the-top` fails on the old code.

### Gates

| Command | Commit | Result |
|---|---|---|
| Records suite, 30 seeds: 1 2 3 7 21 42 99 1234 5150 31337 777777 20261223 and 61 to 78 | `1ff8fe93` | no failure |
| `scripts/properties --planted --suite records --seed 7` | `1ff8fe93` | exit 0, 9 of 9 caught |
| `scripts/properties`, seeds 1 2 3 7 21 42 99 1234 31337 777777 20261223 | `ecb96429` | exit 0 |
| `scripts/properties --seed 61` | `ecb96429` | **exit 1 once**, then exit 0 in 8 runs |
| `scripts/properties --seed 5150` | `1ff8fe93` | **exit 1**, `commands.tables.model` |
| `scripts/test` | `ecb96429` | exit 0, 2218 and 49 checks, 87 warnings (baseline 87) |
| `scripts/gui-replay-all` | `ecb96429` | exit 0, 10 runs |
| `scripts/parity-genera` | `ecb96429` without its pin | exit 0, 834 checks |

**The failure of seed 61 on `ecb96429` was a timeout** in
`records.sequence-delete-ignores-foreign-child`, trial 50, "stopped after 2.21 s of CPU
time". No law failed. The cause is not known:

- The trial takes 0.3 ms (median of 93,715 runs, slowest 0.2 s).
- A limit near 2 s means the property had already used most of its 10 s, though its
  trials are that short.
- Garbage collection does not explain it: 2.1 s in the whole suite, and no long pause.
- Passes since then: 8 runs of the whole suite and two of the records suite alone,
  all with seed 61.

**The failure of seed 5150** is the same on plain `6ba21bec`. It is not pinned, because
`Tests/properties/commands/` belongs to another worker:

    (define-regression commands.tables.model.pin-1 commands.tables.model
      (:command-forest (:table nil nil) (:table nil nil) (:table nil nil) (:table nil nil)
                       (:table (2) t))
      ((:add-command 4 3 nil "Three" nil nil nil)
       (:add-menu-item 2 "Three" :command 0 nil nil nil)
       (:add-command 4 3 nil "Three" nil nil nil)))

## Open

- The two layout failures of the first round, seeds 21 and 20261223, pass on
  `ecb96429`.
- **Recording with drawing off on a stream that repaints**: the new record is still
  marked for repaint, so it appears at the next `finish-output`. Seen while reading
  the code, not tested or changed.
- Finding 6 was tested on the raster backend only. The unit tests and replays cover
  finding 5 on CLX only as far as they write text.
