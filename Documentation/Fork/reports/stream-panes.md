# A stream pane without scroll bars keeps its size

Branch `w/stream-panes`, from next `01ce024e`. Not pushed.

## Note for applications

**A stream pane without scroll bars no longer grows with its output.** Output that does not fit
is cut off, and it is there again when the window gets larger. Say what the pane needs:

- `:height :compute` for a pane that shall be as high as its text, such as an explanation or a
  status line. The same with `:width :compute`, but then also `:end-of-line-action :allow`: a
  pane that wraps its lines starts 100 pixels wide, wraps there and stays that narrow.
- a number, or `'(3 :line)`, for a pane with a fixed size.
- scroll bars for a pane whose output has no limit. Panes with scroll bars are as before.

`:max-width` and `:max-height` now limit a computed size. Title, command menu and accept-values
panes are `:compute` in both directions without asking; an option of the application wins.

**Sizes that are too small are no longer repaired.** A pane with `:height 20 :max-height 20` was
as high as its output all the same and is 20 pixels high now. ESA applications: `info-pane` is
`:height :compute` by default, so remove a height of your own from an info pane, or give it one
that fits. In the default text style a line and its margin need 29.

**The window does not follow.** A window without a size of its own is made before its panes are
displayed. A computed pane counts as 100 then and takes its space from its neighbors later. If
such a pane is most of the window, give a number, as `Examples/pixmaps.lisp` does.

## The rule

| | Fork before | Fork now | Franz, read | Genera, asked |
|---|---|---|---|---|
| Output outside of a viewport | pane grows | only `:compute` | only `:compute` | only `:compute` |
| No size given | 100 or the output | 100, at least 0, no upper limit | the same | the same |
| `:max-width` with `:width :compute` | ignored | limits | limits | limits only what stretches; the width stays computed |
| Title, command menu, accept-values | grow | `:compute` | `:compute` | `:compute` |
| Pointer documentation | 2 lines | 2 lines | no default | 1 line |

Probes and answers of Genera: `stream-panes`, `stream-panes-again` and `pane-kinds` in
`Tests/properties/layout/genera/`. Franz: `clim/db-stream.lisp`,
`compute-space-for-clim-stream-pane`, and `clim/panes.lisp`.

## Divergences

- **A computed pane is laid out at once** when its output or its requirements change. In Genera
  that waits for the next `layout-frame` or for `:resize-frame t`. The specification lets
  `change-space-requirements` lead to a new layout, and a computed pane that is right only after
  a call by hand helps nobody.
- **The window is made before the output is measured.** Franz and Genera run the display function
  of a computed pane before the window opens. This is a task of its own.
- **`:min-width` is respected** for panes with a share of a box. Genera ignores it.

## Layouts

Output leads to a layout only if the pane then asks for another size. A clock or an incremental
redisplay that keeps the size causes none, and output in a pane without `:compute` never does.
Before, every change of the extent laid out the whole frame. This is also why two processes that
draw in two panes no longer lead to two layouts at once; the protection against that stays.

## What changed in the tree

Of 81 frames in the examples, Listener, Clouseau, debugger, Scigraph and ESA 13 changed their
layout. Menus, `menu-choose`, `accept-values` in its own window, `notify-user`, the inspector,
the debugger and the Listener did not.

- `:height :compute` in `file-manager`, `animation-pulse` and `frame-sheet-name-test`. The info
  pane of the ESA example has no height of its own any more. `av-dingus` needed nothing.
- `pixmaps` has a height that fits its text, it was one pixel too low.
- `font-selector`: a sample wider than the pane starts at the left edge.
- `open-window-stream` without scroll bars: the pane stays inside of its window.
- `patterns-overlap`, `indirect-gestures`, `flipping-ink`, `graph-toy`, `selections-test`: the
  panes fit their windows now. In `selections-test` the longest strings lose the right edge of
  their frames.

## Tests

- `layout.stream-pane.only-compute-follows-the-output`: sizes against a model, and no layout if
  the size stays.
- `layout.stream-pane.larger-window-shows-what-was-cut-off`
- `layout.stream-pane.kinds-that-follow-their-output`
- Planted defects: a pane grows with its output, every output causes a layout.
