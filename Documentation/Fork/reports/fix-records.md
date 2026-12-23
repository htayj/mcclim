# fix-records: the failures after the geometry merge and the 14 findings of prop-records

Branch `w/fix-records`, based on `6f8e6b70`.

- **All 14 known failures of prop-records are fixed.** No `:known-failure` mark is
  left in `Tests/properties/records/`, and every pin stays.
- **The records suite passes on 12 seeds** and in a deep run.
- **The whole property suite passes on 10 of the 12 seeds.** Seeds 21 and 20261223
  fail in the layout suite. The same two cases fail on `6f8e6b70`; see "Open".
- **One question for the lead**: the offsets of the two region and position queries
  have the opposite sign on Genera; see "Open".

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

## Gates

`nix develop -c`, one job per slot, `agent-job --memory-max 4G`, product code at
`de7e025a`.

| Command | Result |
|---|---|
| `scripts/properties --suite records`, seeds 1 2 3 7 21 42 99 1234 5150 31337 777777 20261223 | exit 0 on all, at `6a944539`; at `de7e025a` as part of the whole suite |
| `scripts/properties`, the same 12 seeds | exit 0 on 10; exit 1 on 21 and 20261223, layout suite only |
| `scripts/properties --deep --suite records --seed 5` | exit 0, 68 of 68 checks |
| `scripts/properties --planted --suite records --seed 7` | exit 0, 9 of 9 caught |
| `scripts/test` | exit 0, 2159 checks, 87 warnings (baseline 87) |
| `scripts/gui-replay-all` | **exit 1, 10 of 10 runs failed**, while `/tmp` was full |
| The same with a private `/tmp` on disk | exit 0, 10 runs |

The shared `/tmp` had no space left, and no X server came up. The second replay run
had `/tmp` bound to a directory under `/var/tmp` in its own mount namespace; the
scripts and the shared `/tmp` were not changed.

## Open

- **Sign of the query offsets.** `map-over-output-records-overlapping-region` and
  `map-over-output-records-containing-position` add the offsets to the region or point
  on Genera and in Franz. McCLIM subtracts them. With a leaf (0 0 10 10) and x-offset
  100, Genera finds it from x = -95 and not from 105; McCLIM does the reverse. The
  specification does not say. Following Genera also means negating the offsets in
  `table-formatting.lisp:222` and `:315`, which is outside this brief, so nothing was
  changed.
- **Two layout failures**, not pinned because `Tests/properties/layout/` belongs to
  another worker. The shrunk cases are the same on `6f8e6b70`:

      (define-regression layout.frame.resize-restores.pin-1 layout.frame.resize-restores
        (:restraining (:vbox 0 :left :top (:fill) (:leaf 0 0 0 0 0 0))) 0 1)

      (define-regression layout.frame.history.pin-1 layout.frame.history
        (:table 0 0 :left :top
          ((:hbox 0 :left :top (:leaf 0 0 0 0 0 0) (:leaf 0 6 6 0 0 0)))
          ((:table 0 0 :left :top ((:leaf 0 0 0 0 0 0)))
           (:hbox 0 :left :top (:share 1/2 (:leaf 0 0 0 0 0 0)) (:leaf 6 6 6 0 0 0))))
        ((:change 0 (:leaf 0 1 1 0 0 0))))

- **Recording with drawing off on a stream that repaints**: the new record is still
  marked for repaint, so it appears at the next `finish-output`. Seen while reading
  the code, not tested or changed.
- Finding 6 was tested on the raster backend only. The unit tests and replays cover
  finding 5 on CLX only as far as they write text.
