# Report: setters and calls of Genera that the fork rejected

Branch `w/genera-setters`, from `528a75472`. The subject is sections A, D and F of
[divergences.md](../parity/synthesis/divergences.md).

**State: written, not tested.** Only lint was run. The code was never compiled.

## What was there

The table in section D was old. Of its 66 setters 16 existed, and the two of a presentation
history element came from `defstruct`, which the scan did not see. It sees them now.

## What is new

| Setter or call | What it does |
| --- | --- |
| `(setf silica:pane-contents)` | shows another pane in a scroller, from its upper left corner; runs the display function of a stream pane; output to the pane taken out is recorded |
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

## What applications notice

- Methods on `clim-backend:make-frame-manager` must accept `&key &allow-other-keys`.
- `CLIM` exports one more name, `window-label`.
- `catch-abort-gestures` with a first argument that is not a list with a format string is an error
  when the macro is expanded.

## Tests

| Test | Result |
| --- | --- |
| Lint | PASS, 564 known findings |
| 15 new unit tests in `Tests/ledger` | not run |
| Properties `layout.setter.scroller-contents`, `scroll-bars`, `viewport-region`, `window-label` and `layout.state.setter-does-it`, with pins | not run |
| Six planted defects for them | not run |
| Replay `scroller-contents`, and `minimise-restore` with states set from another process, CLX and SDL2 | not run |
| `Tools/parity/run`, for the new ledger | not run; the ledger and `divergences.md` in the tree are the old ones |

None of the new tests was seen to fail on the old code.
