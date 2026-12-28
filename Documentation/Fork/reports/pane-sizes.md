# A size given alone to a stream pane

Branch `w/pane-sizes`.

## What was wrong

A frame with `(vertically () (horizontally () table summary) interactor)`, the two application
panes `:width 520 :height 380` and `:width 400 :height 380`, the interactor `:height 170`, lost
its interactor when the window was made smaller. Each size was the least, the preferred and the
greatest size of its pane, so nothing shrank: at 600 by 400 the two panes kept 380 pixels and the
interactor lay below the window. In a larger window nothing grew.

## What Genera does

Asked with `Tests/properties/layout/genera/small-window.lisp`, `small-window-allocate.lisp`,
`small-window-more.lisp` and `scroll-kept.lisp`; the answers of CLIM 72.0 are beside them.
`layout-frame` with a size changed nothing there, so the probes give the root pane its size.

| Stream pane | asks: least, preferred, greatest |
|---|---|
| `:height 380` | 380, 380, open |
| `:height 200 :min-height 60` | 60, 200, open |
| `:height 200 :max-height 300` | 200, 200, 300 |
| all three the same | 200, 200, 200 |
| `:height :compute`, output 451 high | 451, 451, open |
| no size | 0, 100, open |

With scroll bars the viewport asks 0 as its least size and passes the preferred and the greatest
size of the stream outward. The scroller has a least size of its own: 40 by 40 with both bars.
A box that gets less than it wants takes from each pane in proportion to what the pane has above
its least size. The frame above at 600 by 400: 334 by 274, 263 by 274, and the interactor 598 by
123. When the window is smaller than the least sizes together, the panes that can give go down to
0, where Genera signals an error, and the others keep their least size and are cut off.

## The change

A stream pane, and the box that CLIM puts around it, takes a size that is given without limits
as its preferred and its least size; the greatest size stays open. If the pane has scroll bars
the least size stays that of the box, which is the scroll bars and the border. Limits that the
program gives are kept. The place is `merge-one-option` in `Toolkits/CLIM/panes/layout-protocol.lisp`,
with a slot `size-rule` that `make-clim-stream-pane` sets for the box. Title, command menu and
accept-values panes keep the height of their output, as Genera's do.

The natural size of a window does not change: the size still counts for the box, with its
scroll bars and border inside. On Genera it counts for the stream, and the box is 14 and 4
pixels larger.

## Left as it was, on purpose

They are in `Documentation/Fork/parity/synthesis/divergences.md`.

- A size on a box, `(vertically (:height 300) ...)`, counts. Genera ignores it.
- A gadget with a size alone is rigid. On Genera the size is only the preferred one.
- A least size given to a pane with scroll bars holds for the box. On Genera it has no effect.

## What applications will notice

- A stream pane with `:width` or `:height` alone grows with its window. To keep it rigid give
  the three values: `:height 60 :min-height 60 :max-height 60`.
- With scroll bars it also shrinks, down to its scroll bars.
- A pane with `:height :compute` grows. `:height :compute :max-height :compute` keeps it as
  high as its output; the examples `animation-pulse` and `frame-sheet-name-test` have that now.
- A scrolled pane that gets room for all of its output shows it from the top and stays there when
  it is small again. This happens when a layout with fewer panes is shown in the same window.
  Genera does the same (`scroll-kept`).

## The frames of this tree

`Tools/frame-survey/run` makes every application frame of the examples, the applications and
the replays on the raster test port and records what each sheet asks for and where it lies at the
natural size, at half and at one and a half. `compare.py` compares two such files.

Compared with the tree before the change, which is also some merges older: 179 frames, 8 of
them new since then. No frame has another natural size. In 34 frames a stream pane asks for
something else, always the open greatest size or the smaller least size. At half or one and a
half of the natural size sheets lie elsewhere in 5 frames (stopwatch, tabdemo, list-test and the
replays kept-panes and menu-bar-dialog), and in none of them a pane that was in sight is outside
now. Three frames give a least size to a pane with scroll bars, which still holds.

## Tests

- `layout.stream-pane.size-alone-is-the-least-size`: three stream panes in a column, two with a
  generated height, with both, one or no scroll bars, in a window from a tenth to twice the natural
  height. Pins: the frame above at 600 by 400, and the same without scroll bars in a larger
  window. Planted defect `layout.size-alone-is-rigid`.
- The model of `layout.stream-pane.only-compute-follows-the-output` has an open greatest size.
- The frame of the `layout.change` properties names its sizes with all three values. Without
  that `layout.change.scrolled-pane-stays-where-it-was` fails for the reason in the last entry
  of the list above.

On the branch with next merged: lint clean; the unit tests pass; all property suites, seed
3103, 3133 checks; the planted defects of the layout suite, 81 of 81 caught by their pins; eleven
replays about sizes and layouts on CLX and on SDL2. The whole series of replays was left to the
gate.
