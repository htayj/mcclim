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
- it is only moved against the window. Text is not scaled with its records, so a part of a scaled
  pane cannot be repainted on its own;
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

## Property

`repaint.grown-pane-equals-repaint`, suite `repaint`, in `Tests/properties/robust/growth.lisp`. A
stream pane, one with a border and one that marks its centre and diagonal grow to all sides,
shrink, are moved, scaled, mirrored, hidden, adopted again, covered, written to and given a child
sheet. A pane in a scroller gets lines. After each step the window equals a full repaint. Four
planted defects, each with a pin.

## Found on the way

- Text that is written into a scaled pane leaves wrong pixels. Known failure
  `repaint.text-in-a-scaled-pane-equals-repaint`; `repaint.grown-pane-equals-repaint` leaves out
  writes and partial exposures while the pane is scaled.
- A pane that got a rotated transformation showed 190 other pixels than a full repaint on master
  af0e0f85. The rotation alone is right since d5b0c3bd, but a change in the rotated pane is not: a
  child sheet or hiding the pane leaves wrong pixels. Known failure
  `repaint.changed-rotated-pane-equals-repaint`. `repaint.grown-pane-equals-repaint` leaves out
  rotations.
