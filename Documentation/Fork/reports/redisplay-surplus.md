# What a redisplay paints again

Measured on `f065f319`. The two steps at the end were made afterwards, on `w/paint-once` and
`w/paint-changes`; step 2 has a note for applications.

## What the figures hold for

**All figures down to "Step 3" are for a program that calls `redisplay` itself**, as the measuring
program does. For a pane that the command loop redisplays, the figures are under "Step 3".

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

## Step 2: paint the rectangle around the changes

Branch `w/paint-changes`.

### Note for applications

**A redisplay no longer shows what a program changed in place below a cache value that stayed the
same**: a record that was moved, or drawn with another ink, while the body did not run. That is
what Genera and Franz do, and what the specification says of `:cache-value`. Instead,

- give the body another `:cache-value`, then it runs and all is right; or
- report the change, after making it:

      (let ((old (multiple-value-call #'make-bounding-rectangle
                   (bounding-rectangle* record))))
        (setf (output-record-position record) (values x y))
        (note-output-record-child-changed
         (output-record-parent record) record :move nil old stream
         '() '() (list (list record (bounding-rectangle record)))
         (list (list record old)) '()))

  `(bounding-rectangle record)` is no copy: it is the record itself, and moves with it.
  With `:delete` leave out the draws, with `:add` the overlapping erases; or
- repaint the region with `dispatch-repaint`, or all with `window-refresh`.

`erase-output-record` and `stream-add-output-record` repaint by themselves, as before.

**A method on `replay-output-record` for all displayed records**, for example one that counts
them, makes every redisplay paint the whole record, because such a method may draw anything.

**The outline of a highlighted record follows the record** when a redisplay moves it, and goes
with it. It stayed at its first place, and could remain on the screen after the record was gone.

### How

The records that draw are noted with their place and their number in the drawing order before the
bodies run, and compared afterwards. What is new, gone or somewhere else gives one rectangle.
The difference set itself is as before, and programs can still read the old boxes in it: only the
region that `incremental-redisplay` paints for exactly these sets is smaller.

The whole record is painted, as before, if

- a record has a method of `replay-output-record` that is not known to depend on the record only:
  an application's own method, a gadget, an outlined or a clipping record;
- the records that stay are drawn in another order, also if they do not overlap;
- a highlighted record moved or went;
- the redisplayed record is inside a table, an item list, a graph or a text record, which may
  move it;
- a method of the protocol changed the difference set on the way.

What became dirty in another way stays dirty. A body that is left by a `throw` leaves the old and
the new extent dirty. Records with `+transparent-ink+`, such as the gutter of a cell, do not count.

### Risks of the table above

| Risk | Answer | Planted defect |
|---|---|---|
| Translucent inks | background and all records in the rectangle | `painted-over-the-old-picture` |
| Moved records | old and new place | `old-place-is-not-painted` |
| Changed order | whole record | `drawing-order-is-not-compared` |
| Changed in place | not shown, see the note; the reported way is tested | none |
| Records that draw and have contents | whole record; borders are made of ordinary records | `own-replay-methods-are-trusted` |
| Ink outside the extent | on the raster port none of 2160 texts in 36 text styles and sizes, at whole and fractional positions, painted outside its record | none |
| Highlighting | outline erased and moved | `moved-highlight-is-not-noticed` |
| Direct calls | step 1 | `direct-call-waits-for-the-flush` |
| Other output meanwhile | stays dirty | `other-dirt-is-dropped` |

Also `gutters-count-as-drawn` and `whole-record-is-dirty`, against painting too much.

### Changes in place in our own programs

Read were all places in `Applications`, `Examples`, `Extensions` and `Libraries` that change the
position or the children of a record. None relies on a redisplay to show it: `clim-fig` refreshes
the window, Drei and `concurrent-draw` erase and add records, Scigraph changes a cache value, and
`stopwatch` moves its record in the body.

### Found on the way

Two overlapping records, one a translucent ellipse and one with a drop shadow, both highlighted,
one of them moved in between: right after the second highlight 14 pixels of an outline differed
from a full repaint. This took two faults at once, and both are corrected. The outline stayed at
the old place of its record, so outside the extent of the record, and a repaint chose the records
to replay by their extent only. With both faults put back, the same 14 pixels are wrong; with one
of them, none. The property compares the picture right after a highlight too now.

### Measured

For a direct call of `redisplay` only, see the beginning of this report.

The table of the first part, on the commit `89f8819b`, all variants in one run: *whole* paints
the whole record once, as step 1 does; *step 2*; and step 2 with the gutters counted. Pixels
painted / records replayed, and the median of 11 redisplays in ms. The times are lower than those
above for all variants; the machine was less busy. All 44 compared pictures are equal.

| CLX | whole | step 2 | gutters counted |
|---|---|---|---|
| Rows cached, nothing | 111534 / 1280, 33 | nothing, 13 | nothing, 12 |
| Rows cached, one row | 111534 / 1280, 29 | 870 / 19, 15 | 870 / 19, 16 |
| Rows cached, one row wider | 142302 / 1280, 33 | 142302 / 1280, 36 | 142302 / 1280, 32 |
| Rows cached, new row in front | 111535 / 1280, 39 | 111535 / 1280, 44 | 111535 / 1280, 46 |
| Cells cached, nothing | 111534 / 1280, 64 | nothing, 41 | 99450 / 1280, 73 |
| Cells cached, one cell | 111534 / 1280, 67 | 180 / 5, 52 | 99450 / 1280, 75 |
| Cells cached, one cell wider | 142302 / 1280, 67 | 110252 / 960, 65 | 142302 / 1280, 71 |
| Cells cached, new row in front | 111535 / 1280, 80 | 111535 / 1280, 76 | 111535 / 1280, 83 |
| Lines, nothing | 81600 / 160, 4 | nothing, 1 | nothing, 1 |
| Lines, one row | 81600 / 160, 4 | 500 / 1, 1 | 500 / 1, 2 |
| Lines, new row in front | 81601 / 160, 6 | 81601 / 160, 6 | 81601 / 160, 6 |

| SDL2 | whole | step 2 | gutters counted |
|---|---|---|---|
| Rows cached, nothing | 94248 / 1280, 31 | nothing, 15 | nothing, 14 |
| Rows cached, one row | 95370 / 1280, 34 | 95370 / 1280, 37 | 95370 / 1280, 37 |
| Rows cached, one row wider | 121176 / 1280, 31 | 121176 / 1280, 36 | 121176 / 1280, 36 |
| Rows cached, new row in front | 95371 / 1280, 47 | 95371 / 1280, 44 | 95371 / 1280, 46 |
| Cells cached, nothing | 94248 / 1280, 76 | nothing, 42 | 83700 / 1280, 74 |
| Cells cached, one cell | 95370 / 1280, 71 | 68442 / 960, 62 | 95370 / 1280, 67 |
| Cells cached, one cell wider | 121176 / 1280, 67 | 94248 / 960, 62 | 121176 / 1280, 69 |
| Cells cached, new row in front | 95371 / 1280, 77 | 95371 / 1280, 74 | 95371 / 1280, 79 |
| Lines, nothing | 72000 / 160, 7 | nothing, 1 | nothing, 1 |
| Lines, one row | 72000 / 160, 6 | 450 / 1, 1 | 450 / 1, 1 |
| Lines, new row in front | 72001 / 160, 10 | 72001 / 160, 8 | 72001 / 160, 8 |

On SDL2 the new name of the changed row has another width, so a column moves. If most of the
record changes, the comparison gains nothing and costs up to 5 ms for the 1280 records, which is
about as much as the times vary. What remains of the time is the body and the layout of the table.

### What was run

Before the last merge of `next` (`151f5f0a`):

- `scripts/properties --suite redisplay` on the seeds 12 and 13, `records`, `formatting` and
  `presentations` on 11: no failure. `redisplay.shows-what-a-repaint-shows` on 125 more seeds,
  `redisplay.reported-change-is-shown` on 60 more: no failure.
- `scripts/properties --planted --suite redisplay`: 20 of 20 found, all by a pin.
- `scripts/test`: passes with 87 warnings, the baseline.
- Ten replays on CLX and SDL2: `app-address-book-cancel`, `app-clouseau`, `app-dialog-cancel`,
  `app-scigraph-dialog`, `union-painted-once`, `fig-undo-redo`, `tooltip-highlight`,
  `app-two-prompts`, `app-draw-text-dialog`, `selections-demo`.

Not run: the other replays, and loading all systems. `stopwatch` and `concurrent-draw` were read
only, no replay shows them.

## The records next to a repainted region

2540 shapes were drawn on each backend and repainted in full, and the pictures searched for ink
outside the extents of the records.

| | CLX | SDL2 |
|---|---|---|
| Text: 3 families, 4 faces, 8 sizes, 10 strings, written and drawn, 1920 cases | none | none |
| Lines, borders at half pixels | 1 pixel to the right or below | none |
| The same at whole pixels or at .3 | none | none |
| Polygons with the joint `:none` | more than 10 pixels, drawn as `:miter` | none |

The joint `:none` is now drawn as `:bevel` on CLX, as the renderer and SVG do.

The painted region is wide enough for the one pixel: `rounded-bounding-rectangle` adds half a
pixel before it rounds. But a record *next to* the region could have ink in it. The region was
painted over, and the record was not drawn again, because its extent only touches the region.
This was so for each region of several rectangles: changes in several places, and the strip that is
exposed by scrolling. In a region of a single rectangle a record that touches it counts as inside.
The three methods of `replay-output-record` that choose
records, for compound records, tables, and rows and columns, now choose them with the pixels next
to the region. The clip is still the region.

The replay `half-pixels` compares each change with a full repaint: a line at a half pixel beside a
square that is drawn, moved and erased, then random shapes that change, are drawn, exposed and
erased. It then breaks the covered region and the choice of the records, one after the other, and
fails on CLX if it does not notice either of them.

## Step 3: the command loop

`do-redisplay-pane` ended each `redisplay-frame-pane` with a repaint of the whole pane and its
scroll bars, so the first two steps gained nothing there. A pane that is cleared was painted
twice in full: empty after the clearing, and once more at the end.

### Why the repaint was there

It was taken out and put back in October 2024. At that time a display function ran with `:draw
nil` and nothing remembered what it had drawn, so nothing else painted it. This is from reading
the code of that time. Now each record that is added, erased or cleared makes the stream dirty.

With the line taken out of today's tree, 22 replays pass on CLX, and of their 121 pictures only
those differ that show a path or an address. 40 random command sequences showed one reason that
was left: a new `pane-background` was painted by that line only. A cleared pane, output outside
`updating-output`, output with `:draw nil`, an extent that gets smaller and the scroll bar are
all in the random commands and need no such line.

### What is done now

- While the display function runs and the pane gets its new size, whatever would paint the pane
  makes it dirty instead (`with-painting-later`). At the end the pane is laid out first and then
  painted once. A `finish-output` of the display function does the same for what is dirty then
  (`seos-paint-now`). Our own code called `finish-output` in four places that a redisplay can
  reach: after the display function, in `draw-standard-menu`, in Drei, and when the lock of the
  output history is released. During a redisplay these do not paint now.
- A pane is painted in full if it is cleared, if the redisplay is forced, or if a class of the
  application has its own `handle-repaint` or `repaint-sheet` for it.
- `(setf pane-background)` repaints the pane, as `(setf pane-foreground)` does.

### Note for applications

- What a display function draws without recording stays on an incremental pane until something
  repaints that place. Until now the next redisplay removed it.
- A method on `handle-repaint` for a class of your own, also a `:before` or `:after` method, has
  the pane painted in full for each command. If the method only counts or logs, that is the price.
- During a redisplay by the command loop nothing of the pane is painted before the end. The
  display function of a normal pane can show what it has drawn so far with `finish-output`: each
  call paints what is dirty at that moment. `force-output` does not. Within an open
  `updating-output` nothing is shown until it ends, as before. That includes the whole display
  function of a pane with `:incremental-redisplay t`.

### Measured

One pane of 752640 pixels, alone in its frame, with the rows of the table above. Before and after,
pixels painted and the median in ms of one `redisplay-frame-pane`, of 9 runs for 160 rows and 41
for 20.

| Pane | Change | Pixels, CLX | ms, CLX | Pixels, SDL2 | ms, SDL2 |
|---|---|---|---|---|---|
| 160 rows, incremental | Table, nothing changed | 752640 to 0 | 49 to 17 | 752640 to 0 | 53 to 13 |
| 160 rows, incremental | Table, one row | 753510 to 870 | 48 to 15 | 848010 to 95370 | 84 to 41 |
| 160 rows, incremental | Table, new row in front | 864175 to 111535 | 67 to 42 | 848011 to 95371 | 95 to 51 |
| 160 rows, incremental | Table with cached cells, one cell | 752820 to 180 | 84 to 51 | 821082 to 68442 | 116 to 74 |
| 160 rows, incremental | Lines, one row | 753140 to 500 | 8 to 2 | 753090 to 450 | 35 to 2 |
| 160 rows, normal | Table, nothing changed | 1616973 to 752640 | 133 to 100 | 1599687 to 752640 | 167 to 106 |
| 160 rows, normal | Table, one row | 1616973 to 752640 | 152 to 107 | 1600809 to 752640 | 170 to 110 |
| 160 rows, normal | Table, new row in front | 1616973 to 752640 | 145 to 95 | 1600809 to 752640 | 167 to 101 |
| 160 rows, normal | Table with cached cells, one cell | 1616973 to 752640 | 158 to 125 | 1600809 to 752640 | 195 to 127 |
| 160 rows, normal | Lines, one row | 1585099 to 752640 | 86 to 38 | 1576989 to 752640 | 137 to 58 |
| 20 rows, incremental | Table, nothing changed | 752640 to 0 | 11 to 3 | 752640 to 0 | 22 to 2 |
| 20 rows, incremental | Table, one row | 753510 to 870 | 13 to 4 | 764710 to 12070 | 36 to 7 |
| 20 rows, incremental | Table, new row in front | 766735 to 14095 | 16 to 7 | 764711 to 12071 | 36 to 9 |
| 20 rows, incremental | Table with cached cells, one cell | 752820 to 180 | 17 to 8 | 761302 to 8662 | 39 to 11 |
| 20 rows, incremental | Lines, one row | 753140 to 500 | 3 to 1 | 753090 to 450 | 30 to 1 |
| 20 rows, normal | Table, nothing changed | 1519393 to 752640 | 23 to 17 | 1517227 to 752640 | 53 to 27 |
| 20 rows, normal | Table, one row | 1519393 to 752640 | 24 to 17 | 1517369 to 752640 | 52 to 27 |
| 20 rows, normal | Table, new row in front | 1519393 to 752640 | 25 to 19 | 1517369 to 752640 | 51 to 26 |
| 20 rows, normal | Table with cached cells, one cell | 1519393 to 752640 | 26 to 20 | 1517369 to 752640 | 56 to 30 |
| 20 rows, normal | Lines, one row | 1514819 to 752640 | 13 to 8 | 1513849 to 752640 | 46 to 20 |

After each case the window equals a full repaint, on both backends.

### Together with the copy on scroll

A command that adds lines at the end of a pane scrolls it. The scroll makes the pane dirty where
it cannot copy, and the pane is painted once, at the end. In the replay `command-loop-panes` a
command adds six lines. On SDL2 each redisplay copies pixels six times and paints the pane once.
On CLX it paints the pane once and copies nothing, because the output is buffered during a
redisplay. After each step the window equals a full repaint.

### Genera

`Tests/properties/robust/genera/unrecorded.lisp` draws without recording in a display function.
On an incremental pane it stays after a redisplay, and is gone after a forced one. On a pane that
is cleared it does not show, not even right after the display function. It is the same here.

### What was run

- `repaint.command-loop-shows-what-a-repaint-shows` with 40 seeds,
  `repaint.a-command-paints-a-pane-once` with 10, `repaint.new-lines-paint-a-pane-once` with 20,
  and the 13 planted defects of the suite. All pass; each defect has a pinned case.
- `command-loop-panes` on both backends. It has a pane that paints itself, an `:accept-values`
  pane and a pane that keeps its content.
- 22 replays on both backends, before `finish-output` got its exception and before the merge with
  the copy on scroll. All pass. Of the 121 pictures those differ that show a path or an address.
  On SDL2 also three pixels at the corners of a scroll bar differ, by one level of 255.
- After both: `scroll-covered`, `shown-setters`, `fault-two-frames`, `app-scrolled-origin`,
  `app-listener-sort` and `half-pixels` on both backends. All pass.

### Found on the way

An `:accept-values` pane with `:display-time :command-loop` fails an assertion when it is
redisplayed, `(zerop (output-record-count record))` for the record of a field. It did so before
this step.

## The normal pane

A normal pane runs its display function and is painted in full for each command. This part is
about what that costs for a table of 160 rows and 4 columns, and for 160 plain lines.

### What is done now

- SDL2 copies the picture into the window row by row with declared types.
- CLX composites a translucent shape over its own area, not over the whole window.
- Nothing is drawn with `+transparent-ink+`. The record stays, with its extent. Each cell of a
  table has such a rectangle.
- A stream that records measures text with the medium of the port, without turning recording off.

### Measured

The time of one `redisplay-frame-pane` in ms, before and after all of it together. Each number is
the median of nine medians, three runs of each state, alternating. The load average over one
minute was 5.6 to 6.9 on CLX and 3.6 to 5.0 on SDL2.

| Pane | Change | CLX | SDL2 |
|---|---|---|---|
| Normal, table, opaque marks | a name | 95 to 73 | 97 to 82 |
| Normal, table, each second mark translucent | a name | 101 to 75 | 97 to 82 |
| Normal, plain lines | a name | 42 to 37 | 59 to 41 |
| Incremental, table | a name | 19 to 18 | 42 to 34 |
| Incremental, table | a number | 19 to 18 | 19 to 17 |

The incremental pane on CLX, and the number on SDL2, differ by less than the runs do. On SDL2 the
new name is wider than the old one and moves the columns after it, on CLX it is not. That is why
the name takes longer than the number there.

The state after also had the change for moved inks, which is left out now, see below. It makes no
difference to the times that can be measured.

### What is left

Where the time goes now, in ms, from the statistical profiler, the mean of two runs with 40
redisplays each, with opaque marks. The load was 5.7 to 5.9. The second run of the table on SDL2
was 10 % slower than the first.

| Part | Table, CLX | Table, SDL2 | Lines, CLX | Lines, SDL2 |
|---|---|---|---|---|
| Making records | 17.6 | 18.8 | 4.6 | 4.5 |
| Painting | 10.1 | 14.3 | 2.8 | 4.3 |
| Measuring text | 8.0 | 10.2 | 7.4 | 8.7 |
| Closing and wrapping lines | 8.1 | 7.5 | 4.0 | 4.0 |
| Adding records, extents | 5.9 | 6.7 | 2.6 | 2.6 |
| The program itself | 4.7 | 5.5 | 3.9 | 4.2 |
| Table layout | 3.8 | 4.5 | | |
| Drawing options, copies of mediums | 3.6 | 3.9 | 1.0 | 1.5 |
| Layout of the pane | 1.9 | 2.1 | 3.5 | 4.2 |
| Locks | 0.6 | 8.5 | 0.6 | 4.9 |

No part stands out any more. Across all of them, about 30 ms of the 67 on CLX are the calling of
methods and the access to slots.

### Looked at and left out

- **Measuring a string only once while a line is closed.** The profile shows 2 ms less measuring,
  the total shows nothing: 88.5 and 89.5 ms for the table, 38.5 and 37 for lines.
- **No transformation for an ink that looks the same everywhere** when its record moves. It saves
  0.3 MB of the 11.4 MB that a redisplay of the table allocates, but no time: on CLX the two
  tables took 73 and 75 ms with it, 72 and 71 without it, the latter from one run only.
- **Using a medium again for recording.** Each cell makes two. Making them takes about 2 ms on
  CLX and a little over 1 on SDL2, and a medium that is used again could keep something of its
  last use.
- **More compiled constructors.** The calls with a constant class are compiled already. The two
  that are not, in `invoke-with-output-to-output-record` and `invoke-with-new-output-record`,
  allocate 1.1 MB of 12.3.
- **Garbage.** The collector takes 0.5 to 0.9 ms for each redisplay. A cell with one word makes 18
  objects of about 1.2 KB together, of about 19 KB that it allocates. The rest is spread over rest
  lists, boxed floats and the initialization of instances.
