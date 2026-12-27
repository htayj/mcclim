# window-managers: McCLIM under openbox and i3

Until this work every replay ran without a window manager. A user nearly always has one. All
replays now also run under openbox in CI, on CLX and SDL2 (`scripts/gui-replay-all --wm openbox`,
jobs `gui-wm-clx` and `gui-wm-sdl2`). `--wm i3` works too, but CI does not run it.

## What was wrong, and what became of it

| | Backend | Fault | Now | Replay |
|---|---|---|---|---|
| 1 | SDL2 | Dialogs did not belong to their window, and all windows had the same type | mended | `window-kinds` |
| 2 | SDL2 | A menu was a window like any other, with a place in the list of windows | mended | `window-kinds`, `menu-place` |
| 3 | SDL2 | Moved and resized at once, a window told the program only one half | mended | `move-and-resize` |
| 4 | SDL2 | The program did not hear that its window was minimised or restored, and could not bring it back | mended | `minimise-restore` |
| 5 | both | i3 ignores minimising, so a frame that shrinks itself is `:shrunk` though it can be seen | open | |
| 6 | SDL2 | Every program had the class `sbcl` | mended | `window-kinds` |
| 7 | CLX | The preferred size told to the window manager was not that of the window | right when measured again | none |
| 8 | both | The program did not hear that another program took the keyboard | mended | `keyboard-away` |

Found on the way:

| Backend | Fault | Now | Replay |
|---|---|---|---|
| SDL2 | A click after a change of the focus arrived twice | mended | `window-kinds` |
| SDL2 | A window hidden, minimised or closed with a held button lost the next click | mended | `closed-while-pressed` |
| SDL2 | A maximized window refuses a new size, and the frame was not told | mended | none; seen with i3 |
| SDL2 | A window with a place of its own was shown at 0 0 and moved there | mended | `first-place` |
| SDL2, no window manager | Nobody had the keyboard after a menu, a dialog or a notice closed | mended | `keyboard-after-dialog` |
| SDL2 | The window manager was told no smallest and no largest size, so a window could become too small for its panes | mended | `window-limits`, `app-resize` |
| both | After a change of the layout the window manager kept to the limits of the old one | mended | `window-limits` |
| CLX | A window that got a new width and height had a third size in between | mended | `window-limits` |
| both | `:initial-cursor-visibility` of `open-window-stream` had no effect, a cursor that is off was grey | mended | `window-stream-cursor` |

## A gap in the start of openbox

`app-auto-activate` failed in CI with "The application opened no window". McCLIM did not hang. By its
source, openbox takes over the screen and names itself on the root window before it reads its
settings. Requests that it reads into its own queue in that time are not seen by its main loop until
the next event comes. The window exists, but stays hidden.

Openbox and the program were started at nearly the same moment, on another machine than CI: 11 of
298 starts had no window, in a second series 18 of 240. All 18 appeared as soon as a property of the
root window changed. That CI met the same gap is likely, but its files do not prove it.

The driver now waits until openbox has carried out a request. A user can meet the gap at login with
any program, until the next event.

## What stays

- On SDL2 the size refused for a window that is not maximized goes unnoticed.
- SDL2 does not say which part of a window was uncovered, so McCLIM repaints all of it. Drawings that
  were not recorded are lost when a covered window comes to the front. CLX repaints the part.
- A window manager that gives the keyboard to nobody after a window closes is not helped.
- `app-text-field` fails with i3 on SDL2: it wants a width that i3 does not give.
- Not tested: Wayland, other window managers, a real input method when the keyboard goes away.

## app-resize

It failed on both backends, and openbox was right each time. On CLX it asked for sizes that the
application rules out, and openbox kept to the limits; the panes of all 14 applications followed at
the sizes that they got. It now expects the size that the limits of the window allow. On SDL2 there
were no limits, so `render-image-tests` became smaller than its panes. The lists of known failures
are empty now.

Openbox makes a window larger in one direction before it makes it smaller in the other one, so a
window that does both still has a size in between there. That is so for every program.

## The jobs in CI

From `fe0c5b86` to `09fdaaa1` the six jobs had two causes of failure. On CLX it was the gap above, on
`fe0c5b86` only. On SDL2 it was `port-ended`, in seven jobs from `f998fc79` to `2f64c9c6`; it passes since
`09fdaaa1`. All six jobs passed there and on `e45560e6`, the state after it. Since then they block: a
failure that is not listed makes the run fail.
