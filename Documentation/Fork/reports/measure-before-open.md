# A window opens with the size of its output

Branch `w/measure-before-open`, from next `73fe9b84`. Not pushed.

## Note for applications

**A display function can run before the window opens.** This is so for a frame without a size of
its own that has a stream pane with `:compute` outside of a viewport. Title, command menu and
accept-values panes are such panes by default. Only the first run of a frame does it.

- The call comes before `enable-frame` and `note-frame-enabled`. An application that prepares the
  data of its display function in a method on one of them prepares it too late now. Do it in
  `initialize-instance`, in a method on `adopt-frame` or `run-frame-top-level`, or in the display
  function itself.
- `frame-state` is `:disabled` in that call, and drawing past the output history is not visible.
- Everything that `default-frame-top-level` binds, such as `*standard-output*`, is the same. A
  frame with a top level of its own that binds more does not have those bindings in that call.
- `:width` and `:height` of the frame, both together, bring back the old order.

**It is one call, not two.** The output stays in the history and the first normal display of the
command loop leaves the pane alone. The function runs a second time if the pane got another size
in a dimension that is not `:compute`, for example when a wide title makes all panes wider. The
output and the gadgets of the first call are gone then.

**A pane that computes more than the screen has is cut off.** The window is at most as large as
the screen. A pane with `:height :compute` does not get smaller by that: its minimum is its size,
and a pane below it is pushed out of the window. Add `:min-height 0`, then the pane gives way and
its neighbors stay visible, or use scroll bars.

**An error in the display function** offers the usual restarts. After one that skips the pane or
returns to the command level the window opens. `return-to-top-level` displays the panes again and
then opens the window.

**A display function can leave the frame**, with `frame-exit` or by a restart outside of the
display. Then no window opens, and `run-frame-top-level` returns the same values as after leaving
a normal display. The output so far is cleared, so the frame can run again.

`:width :compute` for text that wraps still wraps at 100 pixels, and the window is now as high as
that text needs. Use `:end-of-line-action :allow`.

## The rule

| | Fork now | Franz, read | Genera, asked |
|---|---|---|---|
| Display before the window opens | into the history | into a record that is thrown away | the same as Franz |
| Calls until the frame waits for a command | 1, or 2 if another dimension changed | 2 | 2 |
| Frame with a width and a height | not before the window opens | - | the same |
| Panes without `:compute` | not before the window opens | the same | the same |
| Larger than the screen | limited to the screen | - | limited to the screen |
| Pane of a fixed height below a computed one of 1400 on a screen of 852 | outside; visible with `:min-height 0` | - | the same |

The size of the screen is `graft-width` and `graft-height`. On CLX that is the whole X screen, over
all monitors. On SDL2 it is the first display. A dimension that the frame gives is not limited.

Probes and answers of Genera: `display-count`, `wide-text` and `high-neighbour` in
`Tests/properties/layout/genera/`.

## Divergences

- **One call instead of two.** Genera and Franz throw the measured output away and run the function
  again. Here a second run only repairs what another size could have changed.
- **`run-frame-top-level` measures, not `enable-frame`.** Who calls `enable-frame` alone gets the
  window as before, and so does `open-window-stream`. `frame-state` is `:disabled` during the call,
  in Genera it is `:enabled`.

## How it works

`open-frame` in `Toolkits/CLIM/frames/frames.lisp` displays the panes, lays out the frame and
enables it. While it displays them no layout happens, otherwise the output of one pane would
squeeze the next one in a window that is still too small. For that, output in a batch of
`changing-space-requirements` only causes a layout at once if its pane is in a viewport; there it
is needed to scroll. This holds for a normal display too.

## What changed in the tree

- `animation-pulse` is 7 pixels higher, `frame-sheet-name-test` 5: the text no longer takes them
  from its neighbors.
- The ESA example is 71 pixels lower: its info line counted as 100.
- The other 76 frames that could be compared, menus, dialogs, debugger, inspector and Listener
  are as before.

## Tests

- `layout.open.window-has-the-size-of-the-output`: size of the window, and the number of calls
- `layout.open.display-is-like-any-other`: output records, bindings, text size and cursor
- `layout.open.second-call-replaces-the-first`: gadgets of the first call are gone
- `layout.open.window-opens-after-an-error`
- `layout.open.window-fits-on-the-screen`
- `layout.open.frame-is-left-before-its-window-opens`: `frame-exit`, `exit-frame` and an abort
  outside of the frame, against leaving a normal display; then the frame runs again
- `layout.open.top-level-restart-opens-the-window`
- Planted defects: the window opens first, the second call adds to the first, no limit, output of
  a display that was left stays.

What ran on the finished code, on `73fe9b84`: `scripts/test` (87 warnings, the baseline), the
suites layout (six seeds), redisplay, threads and robust, the planted defects of layout, lint, the
comparison of all frames, 17 replays on CLX and 29 on SDL2. The other replays did not run.

## Panes lower than their margins

In a pane less than 10 pixels high the margins did not fit, the edges of the page changed places,
and text started above the pane. The page now ends at its left and top margin at the least, so
text starts at the same place whatever the size of the pane is. In Genera it does too: at 0,0 in
panes 100, 4 and 1 pixel high (probe `tiny-pane`). In a pane narrower than a letter Genera signals
an error, the fork goes on.

Property `formatting.page.text-starts-at-the-margins`, with a planted defect.
