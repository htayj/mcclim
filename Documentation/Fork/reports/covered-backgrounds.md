# covered-backgrounds: a pane paints its background only where no child does

Panes lie on top of each other: top level, racks, outline, scroller, viewport, stream pane. Each repaint
went through all of them and painted the background of each, so in a window with two scrolled panes
of 20 lines 86 % of the background pixels were painted for nothing.

## The rule

The background step, the `:before` method of `handle-repaint` on `always-repaint-background-mixin`,
leaves out what a child is going to paint right after it (`uncovered-area`). `handle-repaint` is
called as before. A child counts only if all of this holds (`paints-its-region-p`):

- it has our background step, so a sheet of the program that is no pane does not count;
- it is enabled, has no mirror of its own, and did not fail in an earlier attempt of the repaint;
- its background is a plain color at that moment, no pattern, no translucent and no dynamic ink;
- its region is a rectangle that is only moved, not turned or scaled; only whole pixels count;
- it is no stream that is painted later (`with-painting-later`);
- no method of the program can leave out its background: no `:around` or `:before` method of
  `handle-repaint` and no method of `repaint-sheet` that is not ours. Primary and `:after` methods
  run after the background and do no harm.

The parent must go on to its children: a pane with a method of its own on `repaint-sheet`, primary or
`:around`, paints all of its background. So does one whose handler did not return in an earlier attempt of
the same repaint. In the first attempt this cannot be known, and until the next one the place of the child
shows what lies below.

What the methods of a class do is asked once for each class. The answer is kept with the lists of methods and the
class precedence list it depends on, and asked again when one of them is another.

A sheet with more than 8 children paints its whole background.

## The state of the medium

A program can leave a transformation on the medium of a sheet. The background and the clipping region of a
repaint went through it, so a part of the sheet kept the old picture. Both are in the coordinates of the
sheet now, and the background covers all of it. Franz does the same in `medium-clear-area`; there is no
note about Genera. The handler of a program still finds its transformation. A clipping region
that a program leaves did no harm before, because a repaint puts its own in its place.

A second fault had the same cause. A repaint gave the medium its clipping region back through the
transformation that the medium had at the end. When the handler had left another one than it found, the
region came back in another place, and the next output of the program was cut off there.

The background sets the transformation of the medium only when it is not the identity. Setting it drops the
geometry that all sheets below have stored.

## Measured

Pixels of background painted, `:clx-ttf` at 96 dpi. The count is exact.

| | Before | After |
|---|---:|---:|
| Window with two scrolled panes, 20 lines | 26,644,234 | 3,807,009 (14 %) |
| 200 lines, one at a time | 14,848,124 | 3,301,132 (22 %) |
| Window of gadgets | 2,837,713 | 580,124 (20 %) |

In the first window 2.2 million of the remaining pixels are painted by viewports; see the next section.

On CLX the X server fills, so the program sends less but is not measurably faster:

| Action | X requests | Sent, kB |
|---|---:|---:|
| Open and close a window | 2,025 to 1,826 | 67.6 to 62.6 |
| Write 200 lines, one at a time | 8,693 to 7,446 | 213 to 187 |
| Scroll by a page, five times | 674 to 614 | 40.0 |
| Move the pointer over 10,000 presentations | 346 to 226 | 7.3 to 4.4 |

Over a line of 2 Mbit/s with 20 ms each way the time hardly changes either, 3 rounds each:

| Action | Elapsed before, ms | After, ms |
|---|---:|---:|
| Open and close a window | 3,328 | 3,313 |
| Write 200 lines, one at a time | 17,981 | 17,876 |
| Scroll by a page, five times | 1,243 | 1,237 |
| Move the pointer over 10,000 presentations | 2,544 | 2,537 |

There the program waits for answers of the server. 18 seconds for 200 lines are about 450 round trips of
40 ms, more than two for each line.

On SDL2 the program fills itself. The middle of 5 rounds is 2 to 14 percent less processor time (200 lines:
351 to 303 ms), but the rounds overlap, so this is no proof.

## Moves in a display function on CLX: left as they are

12 moves of the stream pane while the first window opens copied no pixels on CLX. 2 of them go by 15.8
pixels, which cannot be copied on any backend. SDL2 copies the other 10. CLX refuses them because
`redisplay-frame-pane` runs the display function with a buffer, and `move-mirror-pixels` returns false for a
buffered window. Lines that a command writes are not buffered, and are copied.

A refused move costs little: the stream is painted later, so it only becomes dirty and draws its text
once at the end. What is painted is the background of the viewport, one rectangle for each move. This was
read from the code and the count of pixels; a version without it was not measured.

Two ways to save it were not taken:

- Copying inside the buffer. The buffer starts as a copy of the window, and holds garbage where another
  window covers it. A move could bring that into view, and the X server reports such parts only for a copy
  from the window.
- Counting a stream that is painted later as covering its viewport. If its display function never comes to
  the flush, nobody paints that part.

## Tests

- `repaint.covered-panes-equal-repaint`: the window is filled with garbage and repainted, and shows the same
  as before, also after random operations. A part that nobody paints would keep the garbage.
- `repaint.covered-panes-look-as-if-all-were-painted`: the window is filled with garbage and repainted, once
  with the rule and once with all backgrounds, and shows the same pixels.
- `repaint.failed-panes-paint-their-background`: the same after 2 to 4 attempts with a handler that throws.
- `repaint.panes-beside-a-failed-one-are-painted`: a pane that throws before its neighbour is reached. After the
  third attempt the picture is the same as with all backgrounds.
- `repaint.covered-panes-paint-no-background`: fails without the change.
- `repaint.background-ignores-the-state-of-the-medium`: a transformation and a clipping region on the medium
  change nothing in the background.
- `repaint.handlers-keep-the-clipping-region`: a handler leaves a transformation, and the clipping region of
  the medium is where it was.
- Planted defects: `repaint.backgrounds-below-children-are-painted`, `repaint.own-methods-are-taken-for-ours`,
  `repaint.parts-of-pixels-are-covered`, `repaint.parents-are-taken-to-paint-their-children`,
  `repaint.failed-parents-leave-out-their-background`, `repaint.failed-panes-are-never-left-out`, `repaint.the-background-is-drawn-through-the-medium`,
  `repaint.the-clip-of-a-repaint-goes-through-the-medium`, `repaint.the-clip-is-given-back-through-the-medium`.
