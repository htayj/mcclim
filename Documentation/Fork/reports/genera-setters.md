# Report: setters and calls of Genera that the fork rejected

Branch `w/genera-setters-2`, from `64f0e695b`. The subject is sections A, D and F of
[divergences.md](../parity/synthesis/divergences.md).

**State: done.** Of the setters of Genera 34 are left, each with a reason, and of its calls one.

## What was there

The table in section D was old. Of its 66 setters 16 existed, and the two of a presentation
history element came from `defstruct`, which the scan did not see. It sees them now.

## What is new

| Setter or call | What it does |
| --- | --- |
| `(setf silica:pane-contents)` | shows another pane in a scroller, from its upper left corner; runs the display function of a stream pane; output to the pane taken out is recorded and shows when it comes back |
| `(setf silica:scroller-pane-vertical-scroll-bar)`, and `horizontal` | exchange or remove a scroll bar |
| `window-label` and its setter | the label of a pane made with `:label`, or the title of a window |
| `(setf frame-state)` | calls `enable-frame`, `disable-frame`, `shrink-frame` or `disown-frame` |
| `(setf viewport-viewport-region)` | scrolls to the upper left corner of the region |
| `silica:pointer-x-position`, `pointer-y-position`, both with `native`, and their setters | one coordinate of the pointer; the setter moves it |
| `(setf stream-primary-pointer)` | another pointer for a stream, `nil` for that of the port |
| `silica:sheet-cursor`, `silica:sheet-grabbed-pointer-cursor` and their setters | the pointer cursor, and that during a grab |
| `silica:port-frame-managers` and its setter | the frame managers of a port |
| `make-frame-manager`, `find-frame-manager` | take `:palette` |
| `catch-abort-gestures`, `with-aligned-prompts` | take the argument lists of Genera |

`(setf sheet-pointer-cursor)` asked the port for its pointer also when the sheet had no port. It
does not any more.

34 setters stay out, and so do `(setf port)` with `:graft` and the argument order of
`invoke-with-text-style`. The reasons are in the section "On purpose" of the divergences.

## Found by the tests

- A pane with the display time `:command-loop`, the usual one of `:application`, lost what was written
  to it while another pane was in the scroller: the setter displayed it again, which clears it first.
  Now it keeps its output until the command loop displays it, and only an empty one is displayed at
  once. Franz does not clear a pane without a display function.
- No pin showed scroll bars that keep their old client. The page is the only thing they take from it,
  and each pin ended at the same place with either page. A pin with a large pane before and after does.
- Section C of the divergences had 29 names that `CLIM-SILICA` of the fork exports, because the ledger
  did not count that package. It has 170 names now, not 199.

## A pane without a display function

`redisplay-frame-pane` cleared a pane with the display time `:command-loop` before each command also if
it had no display function. CLIM on Genera was asked for the number of records in the history, in a frame
that was not opened: after two shapes, a redisplay, two more shapes, a redisplay, two more, and a forced
redisplay.

| Pane | Genera, and the fork now |
| --- | --- |
| no display function, display time `:command-loop`, `t` or the default | 2, 2, 4, 4, 6, 6 |
| with a display function that draws one shape | 2, 1, 3, 1, 3, 1 |

A program can also display a pane by a method on `redisplay-frame-pane`, as the inspector and the
debugger do. The method relies on an empty pane, so such a pane is still cleared.

Test: `ledger.redisplay-without-display-function`; six of its nine checks, with those of the place of a
scrolled pane, fail when the old behaviour is put back. The command loop itself was not run on Genera.

## What applications notice

- Methods on `clim-backend:make-frame-manager` must accept `&key &allow-other-keys`.
- `CLIM` exports one more name, `window-label`.
- `catch-abort-gestures` with a first argument that is not a list with a format string is an error
  when the macro is expanded.

## Tests

| Test | Result |
| --- | --- |
| Lint | PASS, 564 known findings |
| 14 new unit tests in `Tests/ledger`, and four that touch the same code | pass, 121 checks |
| Properties `layout.setter.scroller-contents`, `scroll-bars`, `viewport-region`, `window-label` and `layout.state.setter-does-it`, with ten pins | pass, 15 checks, seed 4101 |
| Six planted defects for them | all caught by the pins |
| Replay `scroller-contents`, and `minimise-restore` with states set from another process, CLX and SDL2 | pass |
| `Tools/parity/selftest.py` on the new ledger | 21 of 21 |

Not run: the other unit tests, suites and replays. None of the new tests was run on the code before the
branch; most of the names they use did not exist there.
