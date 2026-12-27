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

The last question is answered once for each class. The answer is kept with the lists of methods and the
class precedence list it depends on, and asked again when one of them is another.

A sheet with more than 8 children paints its whole background.

## Measured

Pixels of background painted, `:clx-ttf` at 96 dpi. The count is exact.

| | Before | After |
|---|---:|---:|
| Window with two scrolled panes, 20 lines | 26,644,234 | 3,807,009 (14 %) |
| 200 lines, one at a time | 14,848,124 | 3,301,132 (22 %) |
| Window of gadgets | 2,837,713 | 580,124 (20 %) |

In the first window 2.2 million of the remaining pixels are painted by viewports. The likely cause is
a stream pane that is painted later and so does not count as covering; this was not looked at closer.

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

## Tests

- `repaint.covered-panes-equal-repaint`: the window is filled with garbage and repainted, and shows the same
  as before, also after random operations. A part that nobody paints would keep the garbage.
- `repaint.covered-panes-paint-no-background`: fails without the change.
- Planted defects: `repaint.backgrounds-below-children-are-painted`, `repaint.own-methods-are-taken-for-ours`,
  `repaint.parts-of-pixels-are-covered`.
