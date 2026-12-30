# repaint: showing a window once instead of once per line

What a window full of output costs, and what was changed. The window of the measurements is
1000 x 800 with one application pane: a heading, a table of 30 rows and 6 columns with
presentations and bordered cells inside a drop shadow, and 8 lines of text, 1199 output records,
taller than the window.

## Cause

Every line end flushes the stream. The pane then grows, and setting its region repainted all that
is visible, once for each line. In a scroller, scrolling to the end repaints all of it again. One
display replayed the records of the window 13 times without a scroller and 31 times in one.

## 1. A pane that only grows

`dispatch-repaint-region` repaints only what is new, if

- the pane keeps its place, its new region contains the old one, and both are rectangles;
- its transformation into window coordinates is a translation. Scaled panes keep the full repaint;
- it was repainted whole by a change of its geometry since it was grafted. A sheet that is adopted
  in a window that is shown is not painted by the adoption;
- `growth-keeps-pixels-p` is true. That holds for stream panes without child sheets for which no
  subclass has its own method of `handle-repaint` or `repaint-sheet`: a border or an own drawing
  may depend on the size.

In all other cases the pane is repainted whole, as before. A pixel that the old edge covers in part
counts as new.

| Median, ms | CLX before | CLX after | SDL2 before | SDL2 after |
|---|---|---|---|---|
| Display, no scroller | 132 | 68 | 286 | 90 |
| Display, in a scroller | 199 | 119 | 432 | 309 |
| 10 more lines, no scroller | 127 | 5.8 | 234 | 3.3 |
| 10 more lines, in a scroller | 52 | 33 | 210 | 162 |
| One repaint of the window | 10 to 12 | 8 to 11 | 18 to 20 | 19 to 22 |

With the change of the stream panes that follow their output only for `:compute`, measured on
master d5b0c3bd: display without a scroller 60 on CLX and 77 on SDL2, in a scroller 117 and 299;
10 more lines without a scroller 1.5 and 1.6, in a scroller 32 and 160. The cheaper lookup of the
stream variables comes on top, see `dynamic-variables.md`.

20 displays and 10 times 10 lines in each case, SDL2 with the software renderer, on master
01ce024e. Another job ran on the machine. The time of the X server is not included.

A flush with nothing to show costs 4 to 6 microseconds. A line that ends below the visible part
of a pane without a scroller costs 0.3 to 0.6 ms: mostly the new record and the layout, not the
flush (concluded from the two numbers, not profiled).

## 2. Scrolling

A pane that moves copies the pixels that stay visible (`move-pixels`, `move-mirror-pixels`) and
repaints only the rest, if

- it moves by whole pixels, and its transformation into window coordinates is a translation before
  and after. Scaled and rotated panes are repainted whole;
- it was repainted whole since it was grafted, and no sheet of the window covers it;
- `move-keeps-pixels-p` is true. That holds for the stream panes that also grow without a full
  repaint, unless they mute repaints and so draw by themselves, and for borders around them;
- no repaint of the window ran between the change of the transformation and the copy;
- the port can copy. CLX and the software renderer can. SDL2 with OpenGL cannot, and CLX does not
  while output is buffered, as the buffer has no pixels of covered parts.

A copy can move pixels that are already damaged. `window-repaint-event` therefore notes how many
copies its window has had. If there were more when it is handled, the whole window is repainted. On
CLX the number of the last request that the server had seen tells whether an exposure is older than
a copy. The numbers have 16 bits, so an exposure that is read more than 32768 requests late is
taken for a new one.

If another window covers what is copied, the server reports the holes as `:graphics-exposure`. The
CLX port ignored that event, because its window is called `drawable`; now it is a repaint.

On CLX a shape can paint one pixel below or to the right of its extent. If the strip that scrolling
uncovers begins at that pixel, the strip erases it. The records next to the strip are therefore drawn
again as well (`map-over-records-to-replay`). Without that, the frame of an input field lost its
bottom edge in the replay `fault-two-frames scrolled`, 70 pixels.

Output that was recorded without being drawn used to appear when the pane was scrolled. Now it
appears only in the part that is repainted.

Another process may write to the pane meanwhile. Recorded output is only drawn by repaints, and a
repaint now locks the window before it computes where the pane is (`repaint-from-mirror-now`). A
scroll holds the same lock from the copy to the repaint of the rest, and does not copy if a repaint
ran since the pane got its new place. A copy counts as such a repaint. Output that is drawn without
being recorded takes no part in this: if a process draws it while another one scrolls, it can land at
the old place. The next repaint removes it in any case.

The place of a sheet in its window is cached. A process that was computing it while another one moved
the sheet stored the old place, and every later repaint used that: 11974 wrong pixels in the test,
also without copying. Now each change of the geometry counts, and a value is dropped if the count
changed while it was computed (`cache-geometry`).

Median, ms, both rounds, master feb22579 against 9a9dc5e9. The window of the measurements above, in a
scroller, written and scrolled by the process of the frame:

| | CLX before | CLX after | SDL2 before | SDL2 after |
|---|---|---|---|---|
| Scroll by 30 pixels | 8.3, 9.9 | 1.3, 1.6 | 22, 23 | 14, 14 |
| 10 more lines at the end | 27, 31 | 20, 23 | 171, 161 | 140, 146 |
| Display | 73, 83 | 73, 78 | 281, 267 | 209, 211 |
| One repaint of the window | 7.0, 8.4 | 6.9, 8.8 | 21, 18 | 21, 20 |

20 rounds each; a scroll is the tenth part of 5 steps down and 5 up. Every step was a copy. On CLX a
display does not gain, as its output is buffered. The load was between 4.7 and 6.6.

In that version nothing was copied if a second running process wrote and scrolled. Since background
writers are allowed it copies there too. Median, ms, both rounds, 8b2e4924 against c16ebabd, where
8b2e4924 already has the faster copy into the window of SDL2; written and scrolled by a second process:

| | CLX before | CLX after | SDL2 before | SDL2 after |
|---|---|---|---|---|
| Scroll by 30 pixels | 7.3, 8.3 | 1.2, 1.4 | 13, 16 | 4.2, 6.0 |
| 10 more lines at the end | 23, 29 | 22, 23 | 69, 75 | 45, 45 |
| Display | 35, 40 | 35, 38 | 92, 101 | 82, 84 |
| One repaint of the window | 6.9, 7.1 | 6.3, 6.9 | 10, 11 | 9.2, 10 |

The process of the frame scrolls as fast as before: 1.2 and 1.4 against 1.2 and 1.3 on CLX, 4.3 and 5.0
against 4.3 and 4.5 on SDL2. The load was between 5.5 and 9.4.

A sheet can change without being painted: a child is adopted, disowned, raised, buried or reordered.
The first version still took the sheets around it for shown, so a scroll copied old pixels. A pane
that was taken out of its scroller, put back and scrolled was wrong in 190 of 200 rows. Now such a
change withdraws "shown" from the parent, from all that contain it and from all in it
(`note-children-not-shown`). `repaint.scrolling-shows-sheets-that-were-not-painted` does these
things at random, also with sheets that are switched off, moved or put into another layout, and
scrolls. With copying switched off the same 90 trials pass too, so the property asks for nothing that
a repaint does not give. In every second trial nothing covers the pane, so that 92 scrolls copied.
With the covers in every trial it had been 16.

The wheel did not take part in this until `w/wheel-whole-pixels`. A step is four lines, 94.92 pixels
with the default font at 96 dpi, and a pane only copies if it moves by whole pixels, so each step painted
the whole pane. Scroll bars round, and the speed tests scrolled by whole pixels. Now the wheel stops at
whole pixels too, and the part of a pixel that is left goes to the next step in the same direction. It is
dropped when something else scrolls the pane and at its ends. `scroll-extent` still goes exactly where it
is told. If the contents begin or end at a part of a pixel, the wheel stops at the last whole pixel before
that. A pane of 782 by 582 pixels, one step in the middle of its contents, 99bbd1a6 against 7f211b8f:

| | Painted of the pane, pixels | Records visited | CLX, million instructions | SDL2 |
|---|---|---|---|---|
| 10,000 lines | 455,124 to 74,290 | 49 to 10 | 5.10 to 2.51 | 36.9 to 25.9 |
| 10,000 presentations, one in a line | 455,124 to 74,290 | 97 to 19 | 5.85 to 2.66 | 37.7 to 26.0 |
| 10,000 presentations, 100 in a row | 455,124 to 74,290 | 2,600 to 600 | 64.2 to 16.4 | 78.3 to 35.5 |

`layout.scroller.wheel-goes-by-whole-pixels` compares the place after each step with a model,
`layout.scroller.small-steps-of-the-wheel-go-as-far-as-a-large-one` goes the same way twice, and
`repaint.the-wheel-moves-pixels` checks that a step copies.

## 3. The order of the locks

The rule: **the lock of a mirror is taken before the lock of an output history.** Each repaint does
so: it locks the window, and then the history of each stream pane it shows. The files of Franz CLIM
on redisplay and output streams take no lock, and the specification only defines the functions for
locks, so the order is a choice of this fork. Genera was not asked.

`updating-output` holds the lock of the history while it runs. A `scroll-extent` inside it repainted
the viewport at once and so asked for the lock of the window second. Together with a repaint in
another process that was a deadlock. SBCL finds it and signals an error in one of the two. With both
processes stopped at the two places on purpose it came in 8 of 8 trials, also on `feb22579`, which
does not copy on scroll.

Now a process that holds the lock of a history only notes what it has to repaint
(`with-deferred-repaints`). It repaints when it has released the outermost one, however the display
ends: also by a throw or a restart. The pane has its new place at once. Such a scroll repaints the
viewport and copies nothing.

After the noted repaint the pane counts as shown again, so the next scroll copies. The cost was not visible in `format` and `draw-point*`; the locking alone takes 20
to 27 ns more, 6 times for a short line and twice for a point, so at most 0.02 % and 0.2 %.

In the property suites the reader `mirrored-sheet-lock` signals an error if a process that holds the
lock of a history is about to lock a mirror it has not locked yet. That needs no second process, so
every suite looks for the next breach.

## 4. The extent of a long history

The highlight of a presentation is a record in the output history. When it goes, the history
needs its extent again, and it took that from all its records, which it sorted first. A history is
a tree record, and now each of the four edges is looked up in the spatial tree, outermost branch
first. Records without an extent do not count, as before. An entry of the spatial tree can be
larger than its record (a clipped record shrinks after its parent was told), so the entry says
where to look and the record gives the edge. An entry must not be smaller. `tree-recompute-extent`
sets the edges of nested records, and now tells the tree that holds them.

Sequence records walk their children as before.

### Note for applications

A program that sets the edges of a record itself, for example with a method of its own that stores
new edges after the record was added, must tell the parent. If the record is larger than the parent
was told, the parent may leave it out when it looks for its extent. Before, the next walk over all
children found it. After the change call

    (recompute-extent-for-changed-child parent record old-x1 old-y1 old-x2 old-y2)

with the edges the record had before, or `(tree-recompute-extent ancestor)` after changes to many
records. Both are functions of the specification. `(setf output-record-position)`,
`add-output-record`, `delete-output-record` and `clear-output-record` call the first one themselves.

Medians in ms, two rounds each, Xvfb without a window manager, load 3.4 to 7.6. The state before
is `195d5274`.

| 10000 presentations | CLX before | CLX now | SDL2 before | SDL2 now |
|---|---|---|---|---|
| pointer motion, the highlight changes | 18.3 / 18.5 | 3.8 / 3.4 | 17.2 / 18.8 | 3.8 / 3.3 |
| press on a presentation until all is painted | 17.5 / 19.2 | 2.6 / 1.9 | 19.2 / 17.2 | 2.2 / 2.1 |

| 1000 presentations | CLX before | CLX now | SDL2 before | SDL2 now |
|---|---|---|---|---|
| pointer motion, the highlight changes | 4.8 / 4.8 | 3.2 / 3.6 | 4.6 / 5.1 | 3.5 / 3.5 |
| press on a presentation until all is painted | 3.5 / 3.6 | 2.1 / 2.4 | 3.5 / 4.0 | 2.3 / 2.2 |

| erasing one record (200 erased, load 5.0 to 5.7) | before | now |
|---|---|---|
| out of 1000 | 0.15 to 0.20 | 0.009 to 0.013 |
| out of 10000 | 2.8 to 3.6 | 0.013 to 0.022 |

The properties are in `Tests/properties/records/tree.lisp`: after every step the extent is that of
all records together, in trees of up to some 200 records too, and an ancestor hears of a deletion
only when the extent changed. Clipped records have a property of their own.

### Moving a tree record

When a tree record moves, its children move along. Each child was deleted from the spatial tree and
inserted again. As all move by the same distance, the tree can keep its shape: now one pass gives the
entries and the nodes above them their new rectangles (`refresh-moved-entries`).

CPU time in ms for one move with all children, nine rounds that alternate between the two versions in
one process, on a shared machine:

| children | before, lowest / median | now, lowest / median |
|---|---|---|
| 100 | 1.6 / 1.8 | 0.21 / 0.22 |
| 1000 | 30 / 33 | 2.7 / 3.6 |
| 10000 | 298 / 328 | 22 / 33 |

In a tree record of 10000 children the position query, the query for a small region, the replay of a
small region and adding and deleting in the middle take as long as with 1000. Sequence records are
linear in all of these and stay so.

`records.every-way-tells-the-parent` writes text, draws, moves, deletes, formats tables, item lists
and graphs and redisplays on one stream. After each step no parent takes a child for smaller than it
is, and the extents are those of a full walk. Gadgets in a stream are not in it.

## Properties

`repaint.grown-pane-equals-repaint`, suite `repaint`, in `Tests/properties/robust/growth.lisp`. A
stream pane, one with a border and one that marks its centre and diagonal grow to all sides,
shrink, are moved, scaled, mirrored, hidden, adopted again, covered, written to and given a child
sheet. A pane in a scroller gets lines. After each step the window equals a full repaint. Four
planted defects, each with a pin.

The operations also scroll a bordered pane and handle an exposure after a scroll that came later.
`repaint.scrolling-moves-pixels` checks that scrolling does copy. The replay `scroll-covered`
scrolls below another window on CLX and SDL2; without the handling of `:graphics-exposure` 6605
pixels are wrong on CLX. No test covers the overflow of the request numbers.

`Tests/properties/robust/thread-repaint.lisp` uses real threads. One process is stopped on purpose
where it could do harm, and another one works meanwhile: a writer that knows where to paint, a scroll
that has moved the pane and not copied yet, a display function in the command loop, and a process that
has read the place of a sheet and not stored the result. One more property lets up to two writers and
two scrollers run at once.

## Found on the way

- The raster backend placed transformed glyphs in window coordinates, then passed them to
  `draw-design`, which expects sheet coordinates. In the scaled-pane test, 550 pixels differed
  after a full repaint, with or without other drawings behind the text. The glyph pattern now
  goes back into sheet coordinates before drawing. The property checks both the repaint and
  whether the ink lies inside the record.
- On f065f319, adding a child to a rotated pane or hiding the pane left 80 or 117 pixels,
  respectively, different from a full repaint. At the mirror, a slanted repaint region now
  expands to pixel-aligned bounds so the old picture is erased even along the edge. The two
  cases remain pinned; rotations are also back in the growth property.
- An image that was copied onto itself to the right or down lost its first column, and one row and
  one column too many were written, at the edge of the image outside the array. `blend-image`, which
  `copy-area` uses, also ran in the wrong direction and smeared the picture. Both affected the
  software renderer. Property `render.copy-within-an-image`.
- In floats the common edge of two sheets can come out as two numbers, one from the sheet and one
  from its neighbour. A repaint of one painted the other once more in the crumb between them, less
  than a hundred-thousandth of a pixel high. What is left over below one of 256 shades of a pixel is
  not repainted now, but a request that is as thin itself is: `repaint.thin-requests-are-painted`.

Known: bounds without height or width paint nothing when they are asked for at the parent of the
pane, because they contain no point. At the pane itself they work, and a line works at both.

## One sending for each line of output

At a newline McCLIM itself calls `force-output`. The pane gets a new size, scrolls, and its scroll
bar is painted. Each of the three steps was a repaint that went to the display by itself, so for a
moment the display showed text that had moved beside a scroll bar that had not. In a window with a
menu bar, two panes of 20 lines and an interactor, 38 of its 47 sendings on SDL2 came from this.

`seos-finish-output` now sends the repaints of its window once, after the last step
(`invoke-with-repaints-shown-once`). On CLX the start and the end of buffered output wait for that
too; the server still gets all requests in their order.

- It also sends when a step is left early, by an error or by a restart.
- A newline within another one is sent at the end of the outer one.
- It holds for one window and one process. `finish-output` of a program within a step, and output
  of other processes, are sent at once as before.

| Sendings by the writing process | Before | Now |
|---|---:|---:|
| CLX, 14 lines, each after a pause | 68 | 14 |
| SDL2, 14 lines, each after a pause | not counted | 14 |

On CLX one more process sends: the one that reads events flushes the connection before it waits,
with whatever another process has written so far. So 1000 lines written in one go still reach the
server in 5727 parts instead of 10642. This is not changed here.

**The price on CLX.** A single line is on the screen a little later. Before, the X server got the
first steps while the program still computed the next ones, and worked alongside. Now it starts when
the line is complete. One line in a log that scrolls, medians of 600 lines of each kind in turn:

| Rule | Program has written it, ms | Server is done, ms | Processor time, ms | Flushes | Waits |
|---|---:|---:|---:|---:|---:|
| Each step by itself | 0.78 | 0.96 | 0.81 | 4 | 1 |
| Once for each line | 0.70 | 1.22 | 0.76 | 1 | 1 |

There is no new wait: the one is that of `finish-output`. The program is done earlier. The 0.26 ms
buy a picture without half steps. When many lines follow each other, the server works alongside
again. To send only what is not visible in advance gains nothing, as the first step is visible.

On a machine where the program and the X server share one processor, the server cannot work
alongside, and there the line takes as long as before: 1.42 and 1.39 ms until the server is done,
medians of 20 rounds. Processor time there, with its error, in one comparison on CLX:

| Action | Before, ms | Now, ms | Change | Error |
|---|---:|---:|---:|---:|
| Add a line to a log and scroll | 0.88 | 0.84 | +0.6 % | 4.9 % |
| Write 200 lines, one at a time | 78.6 | 79.1 | -1.1 % | 3.1 % |
| Open and close a window | 24.8 | 23.7 | -0.7 % | 3.4 % |
| Type a command with two arguments | 27.8 | 27.6 | +1.0 % | 3.6 % |

The change is the mean over the rounds, the times are medians. So there is no gain in time either;
the machine was only just quiet, and a change of less than about 15 % can hide in these errors.

**A scroll bar is painted only when it looks different.** Each new line changes the values of the
scroll bar, but in a long text the thumb seldom moves by a pixel. The bar remembers which picture all
of it shows; after a repaint of a part with other values it remembers none. Instructions on CLX, in
millions:

| Action | Before | Now |
|---|---:|---:|
| Write 3000 lines, one at a time | 4759 | 1836 |
| Write 200 lines, one at a time | 337.5 | 300.4 |
| Add a line to a log and scroll | 3.45 | 2.41 |

`repaint.a-scroll-bar-shows-its-values` paints strips of the bar while its values change, and
`repaint.a-new-line-paints-the-scroll-bar-once` allows no painting while the thumb stays.

A display function on CLX is shown when it has ended, or at a `finish-output` in it, because its
whole output is buffered. On SDL2 each of its lines is shown at once. This was so before.

`threads.repaint.newline-is-sent-once` checks after every line that the picture equals a full
repaint, and that n lines need at most n + 2 sendings. The replays `newline-sent-once` and
`finish-inside-display` check the same on the screen, on both backends.
