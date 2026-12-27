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
  repaint, as long as no other running process has written to them, and for borders around them;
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
uncovers begins at that pixel, the strip erases it and the shape is not chosen to be drawn again. In
the replay `fault-two-frames scrolled` the frame of an input field loses its bottom edge that way,
70 pixels. Open until the records are chosen with a wider region.

Output that was recorded without being drawn used to appear when the pane was scrolled. Now it
appears only in the part that is repainted.

## Properties

`repaint.grown-pane-equals-repaint`, suite `repaint`, in `Tests/properties/robust/growth.lisp`. A
stream pane, one with a border and one that marks its centre and diagonal grow to all sides,
shrink, are moved, scaled, mirrored, hidden, adopted again, covered, written to and given a child
sheet. A pane in a scroller gets lines. After each step the window equals a full repaint. Four
planted defects, each with a pin.

The operations also scroll a bordered pane and handle an exposure after a scroll that came later.
`repaint.scrolling-moves-pixels` checks that scrolling does copy. The replay `scroll-covered`
scrolls below another window on CLX and SDL2; without the handling of `:graphics-exposure` 6605
pixels are wrong on CLX. No test covers a process that writes while another one scrolls, nor the
overflow of the request numbers.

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
