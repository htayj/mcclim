# What a redisplay paints again

Branch `w/redisplay-surplus`, measured on `f065f319`. Only this report; nothing of the product is
changed.

## Result

A redisplay paints the whole redisplayed record, twice, whatever has changed. Painting it once
takes a third to a half off the time. Painting only the rectangle around the changes brings a
table with one changed row from 86 to 17 ms. Painting each changed piece by itself is much
slower than today as soon as there are many.

## Measurement

160 rows of four cells: number, name, number, an ellipse that overlaps its neighbors and is
translucent in every second row. 1280 records without contents of their own, all visible. The
layouts are a table with cached rows, a table with cached cells, and plain lines, one record for
each row. *Needed* are the pixels that differ between the pictures before and after.

| | Needed, CLX | Painted, CLX | Needed, SDL2 | Painted, SDL2 | Records replayed |
|---|---|---|---|---|---|
| Table, nothing changed | 0 | 2 x 111534 | 0 | 2 x 94248 | 2 x 1280 |
| Table, one row or cell | 62 | 2 x 111534 | 10501 | 2 x 95370 | 2 x 1280 |
| Table, one row wider | 17958 | 2 x 142302 | 20115 | 2 x 121176 | 2 x 1280 |
| Table, new row in front | 13612 | 2 x 111534 | 15561 | 2 x 95370 | 2 x 1280 |
| Lines, nothing changed | 0 | 2 x 81600 | 0 | 2 x 72000 | 2 x 160 |
| Lines, one row | 62 | 2 x 81600 | 50 | 2 x 72000 | 2 x 160 |
| Lines, new row in front | 9001 | 2 x 81600 | 7591 | 2 x 72000 | 2 x 160 |

On SDL2 the new name has another width, so a column moves. The new row replaces the last one, so
the height stays. `:check-overlapping` t and nil give the same numbers in all cases.

## Where the surplus comes from

1. **Twice.** `incremental-redisplay` paints its region at once with `dispatch-repaint`. The
   `force-output` at the end of `redisplay-output-record` then paints the dirty region of the
   stream, which is the same area.
2. **Too large, in two places.** `compute-difference-set` puts the whole contents of the record on
   which `redisplay` was called on the list of what to draw. And
   `compute-new-output-records/invoke-displayer` makes the old extent of each record whose body
   runs dirty; the body of the outermost one always runs. To mend only one of them gains nothing.
3. **Not the union.** The region is one rectangle, because the outermost record covers the rest.
4. **Not the background.** It is painted once for each repaint, in the same area.

## Variants

Tried in the measuring program only. After each redisplay the picture was compared with that of
today: no pixel differs in any of the 62 comparisons.

- *once*: the region goes to the dirty region of the stream, and the flush paints.
- *rectangle*: also, only the rectangle around the records without contents that are new, gone
  or in another place.
- *pieces*: the same records, each with its own rectangle.

Median of 7 redisplays in ms, CLX / SDL2:

| | today | once | rectangle | pieces |
|---|---|---|---|---|
| Rows cached, nothing | 89 / 88 | 51 / 52 | 12 / 12 | 11 / 13 |
| Rows cached, one row | 86 / 86 | 47 / 59 | 17 / 54 | 15 / 203 |
| Rows cached, one row wider | 86 / 88 | 52 / 59 | 50 / 52 | 2395 / 279 |
| Rows cached, new row in front | 94 / 97 | 56 / 60 | 50 / 53 | 4027 / 567 |
| Cells cached, nothing | 158 / 167 | 111 / 118 | 104 / 119 | 6354 / 526 |
| Cells cached, one cell | 156 / 161 | 115 / 117 | 102 / 130 | 6527 / 825 |
| Cells cached, one cell wider | 155 / 160 | 116 / 121 | 108 / 118 | - / 1064 |
| Cells cached, new row in front | 164 / 183 | 126 / 132 | 107 / 118 | - / 726 |
| Lines, nothing | 14 / 15 | 7 / 8 | 1 / 1 | - / 1 |
| Lines, one row | 15 / 16 | 8 / 10 | 2 / 2 | - / 2 |
| Lines, new row in front | 16 / 20 | 11 / 12 | 9 / 10 | - / 13 |

The pieces were so slow on CLX that the run reached its time limit; the last four cases are
missing there, and one time. Other jobs may have run on the machine. The time of the X server is
not included.

With cached cells the rectangle gains little, because `formatting-cell` makes an invisible
`ensure-gutter` record of one pixel in each cell, new each time. They count as changed, in every
row.

## Proposal

1. **Paint once.** `incremental-redisplay` adds its region to the dirty region of the stream, and
   the flush paints it. Small, and without a new comparison.
2. **Paint the rectangle around the changes.** `redisplay-output-record` notes the records and
   their places before the body runs and compares afterwards. The status `:select` and `:modify`
   is not enough: a table moves the cells of kept rows, and may move them back. The outermost
   record is no longer made dirty by itself. Records without ink are left out, which should
   help the tables with cached cells; this was not tried.
3. **No list of pieces.** If two distant changes turn out to matter, a few rectangles at most,
   with one rectangle as soon as there are more.

I recommend 1 now and by itself, then 2 with a property that compares each redisplay with a full
repaint, pixel by pixel. A new row in front needs almost everything; there copying pixels would
help, not a smaller region.

All of it is in `redisplay.lisp`. `repaint.lisp` is not touched, nor are
`stream-add-dirty-region` and `stream-pop-dirty-region`.

## Risks

Only the first two are covered by the pictures above; the others are from reading the code.

| | Step | Risk |
|---|---|---|
| Translucent inks, overlapping neighbors | 1, 2 | None seen: the background is painted first, then every record that meets the region, clipped to it. |
| Moved records | 2 | The old and the new place are both needed. A place read after the table has moved its cells is too late. |
| Changed order | 2 | Two overlapping records that change their order, but not their places, look different, and the comparison of places does not see it. The order of kept records has to be compared too. |
| Changed records | 2 | A record that a program changes in place is the same record in the same place. Today the redisplay shows the change. |
| Records that draw and have contents | 2 | Borders and an application's own `replay-output-record` on a compound record: they must count like a record without contents, or their change is missed. |
| Ink outside the extent | 2 | Smooth edges and overhanging glyphs. The region grows to whole pixels, no further. Today only the edge of the whole record can be wrong, then the edge of each change. |
| Highlighting | 2 | The outline is kept with the record, as a region fixed when it was highlighted. If the record moves or goes, the old outline has to be in the region. |
| Direct calls | 1 | A program that calls `incremental-redisplay` itself sees the change at the next flush only. |
| Other output meanwhile | 2 | What else becomes dirty during the redisplay must stay so. The prototype drops it. |

## Step 1, done: paint once

Branch `w/paint-once`. `redisplay-output-record` marks its stream while it reports the difference
set, and `incremental-redisplay` then adds the region to the dirty region of the stream instead
of painting it. The flush at the end of `redisplay-output-record` paints. A program that calls
`incremental-redisplay` itself sees the change at once, as before.

- `redisplay.paints-its-region-once` and `redisplay.a-direct-call-paints-at-once` count the
  repaints, each with a pin and a planted defect.
- Run before `next` `59d0076e` was merged: `--suite redisplay` on the seeds 11, 12 and 13, the
  planted defects of the suite (12 of 12), `scripts/test` with 87 warnings, the baseline.
- Not run: replays on a backend, and loading all systems.
