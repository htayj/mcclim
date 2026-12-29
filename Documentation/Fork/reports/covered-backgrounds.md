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
note about Genera. The handler of a program still finds its transformation, except on a stream pane, where a repaint
starts with plain drawing options (see `locks.md`). A clipping region
that a program leaves did no harm before, because a repaint puts its own in its place.

A second fault had the same cause. A repaint gave the medium its clipping region back through the
transformation that the medium had at the end. When the handler had left another one than it found, the
region came back in another place, and the next output of the program was cut off there.

The background sets the transformation of the medium only when it is not the identity. Setting it drops the
geometry that all sheets below have stored.

## Measured

Pixels of background painted, with the rule switched off and on in the same program. The count is exact.

| Backend | Action | Off | On |
|---|---|---:|---:|
| `:clx-ttf` | Window with two scrolled panes of 20 lines | 27,823,871 | 3,952,669 (14 %) |
| | Window of gadgets | 3,016,323 | 616,711 (20 %) |
| | 200 lines, one at a time | 14,900,244 | 3,320,868 (22 %) |
| `:clx` | Window with two scrolled panes of 20 lines | 13,277,922 | 1,826,402 (14 %) |
| | Window of gadgets | 1,126,832 | 226,200 (20 %) |
| | 200 lines, one at a time | 13,532,388 | 3,006,324 (22 %) |
| `:sdl2` | Window with two scrolled panes of 20 lines | 18,602,420 | 2,635,807 (14 %) |
| | Window of gadgets | 2,869,351 | 588,316 (21 %) |
| | 200 lines, one at a time | 14,810,876 | 3,301,132 (22 %) |

The other tables compare the change with the version before it: `scripts/compare-speed`, 8 rounds in turn, 96 dpi.
On CLX the program sends less:

| Action, `:clx-ttf` | X requests | Sent, kB |
|---|---:|---:|
| Open and close a window | 1,968 to 1,768 | 67.3 to 62.3 |
| Open and close a window of gadgets | 967 to 960 | 41.3 to 41.5 |
| Resize a window | 1,140 to 1,098 | 29.7 to 29.0 |
| Write 200 lines, one at a time | 8,285 to 7,038 | 211 to 186 |
| Scroll by a page, five times | 654 to 594 | 41.1 to 39.9 |
| Move the pointer over 10,000 presentations | 306 to 186 | 7.2 to 4.3 |

Processor time, the middle of the 8 rounds, with the fastest and the slowest:

| Action | `:clx-ttf` before, ms | After, ms | `:sdl2` before, ms | After, ms |
|---|---:|---:|---:|---:|
| Open and close a window | 24.6 (20.7-26.2) | 26.0 (22.5-28.2) | 41.5 (40.6-46.1) | 39.0 (37.7-50.1) |
| Open and close a window of gadgets | 8.1 (7.7-10.9) | 8.7 (8.0-9.8) | 17.1 (16.3-19.1) | 17.1 (16.6-18.0) |
| Resize a window | 6.0 (5.8-6.5) | 6.4 (6.0-8.1) | 12.5 (11.7-14.7) | 11.7 (11.2-15.2) |
| Write 200 lines, one at a time | 60.7 (58.4-64.7) | 61.3 (56.2-67.3) | 118.1 (108.8-122.7) | 113.9 (109.4-135.0) |
| Scroll by a page, five times | 3.9 (3.7-4.2) | 3.8 (3.7-3.9) | 13.7 (13.3-14.9) | 12.3 (11.9-12.5) |
| Move the pointer over 10,000 presentations | 6.9 (6.5-9.4) | 6.8 (6.1-8.5) | 5.6 (5.1-5.9) | 5.2 (4.8-5.8) |

Only the scrolling is faster beyond the spread: by 10 percent on SDL2, and on `:clx-ttf` in elapsed time, from
5.9 (5.7-6.6) to 5.4 ms (5.1-5.5). All other rounds overlap. On CLX the X server fills, and what the program saves in requests it may spend on finding out what is covered: three actions have a
middle that is 6 to 7 percent higher, within the spread. The machine had other work, with a load of about 3.

## Moves in a display function on CLX: left as they are

A move of the stream pane in its display function copies no pixels on CLX. `redisplay-frame-pane` runs the
display function with a buffer, and `move-mirror-pixels` returns false for a buffered window. Lines that a
command writes are not buffered, and are copied. This was read from the code.

A refused move costs little: the stream is painted later, so it only becomes dirty and draws its text
once at the end. What is painted is the background of the viewport, one rectangle for each move.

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

## Sheets that are adopted or disowned in an open window

Only a change of the geometry painted a sheet without a window of its own. One that was adopted at its final
place stayed invisible, and one that was disowned stayed on the screen, until something else repainted the
place. The specification says that an enabled sheet with enabled ancestors will be visible and does not say who
paints it. Franz's CLIM leaves it to the exposures of the window system, which such sheets do not get.

- The mirrored sheet notes the adopted sheet, or the region that a disowned one left, and puts one event into
  its queue. The event repaints what is still noted. So a layout that comes after the adoption is done first, and
  waiting for an event costs nothing more.
- A repaint that covers a noted place takes the note away. A sheet that gets its place after its adoption is
  painted once.
- Nothing is noted for sheets with a window of their own, for sheets below a disabled one, and in a window
  without an event queue.

Tests: `repaint.adopted-and-disowned-panes-equal-repaint`, `repaint.adopted-panes-are-painted-once` and the replay
`adopted-sheets`, where also another process adopts and disowns while the window waits. Planted defects:
`repaint.adopted-panes-wait-for-a-change`, `repaint.disowned-panes-stay-on-the-screen`,
`repaint.painted-places-are-not-forgotten`.
