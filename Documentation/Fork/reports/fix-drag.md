# Report: fix-drag

Worker `fix-drag`, branch `w/fix-drag`, 2026-12-24. Based on master `09ba12ee`.

| Defect from `gap-args.md` | Result |
| --- | --- |
| `robust.raster.window-equals-repaint:101:15:19` | Fixed in the drag-and-drop code |
| `window-viewport-position` always returns 0, 0 | Fixed |
| Copies onto a recording stream aren't recorded | Left alone: Genera and Franz don't record them either |

## The drag

The default feedback of a drag is a dashed outline, drawn without recording it. A repaint
of the pane during the drag cleared the outline, and nothing drew it again. The trial
differed from its repaint by 116 pixels for that reason.

- `6a363aa0`: `invoke-drag-and-drop` binds `*drag-outline*`, the default feedback keeps
  the stream and the edges of the outline there, and `handle-repaint` on an output
  recording stream draws it again.

Two more faults in the same code left feedback on the screen after a drag:

- `bbc3a1ed`: feedback was erased at the position and on the window of the event that
  ended the drag, not where it was drawn. A press on no presentation ended the drag
  without its event.
- `72b7129a`: a drag that ended without a button, by a non-local exit, didn't erase its
  feedback at all.

Tests: `ledger.drag-feedback.release`, `.press`, `.other-window` and `.non-local-exit`
fail with master's product code and pass now. The new GUI replay `drag-outline` covers
and uncovers the window during a drag. With the old code it exited 125 on CLX, "A repaint
changes 100 pixels during a drag". It passes on CLX and SDL2 now.

`b6720e01` changes only the tests. The translators of the new tests were in the command
table of `degraft-frame`, where the older `degraft-toolkit.drag-and-drop` tests found them
too and failed. They have a table of their own now.

### Limits

- Only the default outline is drawn again. A feedback function of a translator that draws
  without recording still loses its drawing on a repaint. Calling it again from a repaint
  isn't safe: some of these functions record output, scroll or clear the window.
- `*drag-outline*` is a dynamic binding, so a repaint done by another process than the one
  that tracks the pointer doesn't see it.

## `window-viewport-position`

`d304296d`: it returns the position of the region that the viewport shows. Without a
viewport it is 0, 0. `ledger.window-viewport-position` got (0 0) instead of (40 300)
before.

Live CLIM 72.0, a window from `open-window-stream` with content of 1500 by 2010:

| After | `window-viewport-position` | Edges of `window-viewport` |
| --- | --- | --- |
| Opening | 0 0 | 0 0 300 200 |
| `(window-set-viewport-position window 40 300)` | 40 300 | 40 300 340 500 |
| `(window-set-viewport-position window 0 0)` | 0 0 | 0 0 300 200 |

Franz reads `pane-viewport-region` in `clim/db-stream.lisp`.

## Copies

Live CLIM 72.0, on a stream with recording on:

| Form | Records in the history | Bounds |
| --- | --- | --- |
| `(draw-rectangle* stream 10 10 30 30)` | 1 | 0 0 30 30 |
| `(copy-area stream 10 10 20 20 60 60)` | 1 | 0 0 30 30 |
| `(copy-area medium 10 10 20 20 60 60)` | 1 | 0 0 30 30 |
| `(copy-to-pixmap medium 10 10 20 20)` | 1 | 0 0 30 30 |
| `(copy-from-pixmap pixmap 0 0 20 20 medium 100 60)` | 1 | 0 0 30 30 |

`medium` is the medium of the stream. On the stream itself `copy-to-pixmap` signals "No
applicable method for CLIM:MEDIUM-DRAWABLE", so `copy-from-pixmap` onto the stream wasn't
tested on Genera.

Franz (`silica/pixmaps.lisp`) hands the copies to `medium-copy-area` and records nothing.
The specification (`graphics.tex`) says that pixmap operations affect "only the display,
not the output history". The fork already does this, so nothing was changed.

## Seen and left alone

- `window-viewport` returns the region of the viewport itself, which starts at 0, 0 however
  far the pane is scrolled. Genera and Franz return the visible part of the pane. By
  reading, `window-erase-viewport` therefore clears the wrong part of a scrolled pane; this
  wasn't tested. `output-buffer.lisp` takes text margins from `window-viewport`, so a change
  reaches beyond this task.
- The failing trial isn't pinned, because `Tests/properties/robust` belongs to another
  worker. The pin would be:

  ```lisp
  (define-regression robust.raster.window-equals-repaint.pin-1
    robust.raster.window-equals-repaint
    :workbench (((:press (18 19 6) :left) nil)))
  ```

No property was added, so there is no new planted defect.

## Checks

Master had no commits after `09ba12ee`, so there was nothing to merge.

| Check | Commit | Result |
| --- | --- | --- |
| `scripts/test` | `b6720e01` | Exit 0, 87 warnings (baseline 87) |
| `scripts/properties --seed 302` | `b6720e01` | Exit 0 |
| `scripts/properties --seed` 101, 301, 303, 304, 305 | `d304296d` | Exit 0 |
| `scripts/properties --planted --seed 301` | `d304296d` | Exit 0, 121 defects pinned, 117 found at random |
| `scripts/parity-genera` | `d304296d` | Exit 0, 856 checks |
| `scripts/gui-replay-all` | `d304296d` | Exit 0, 49 runs |
| `scripts/gui-replay-all --backend sdl2` | `d304296d` | Exit 0, 49 runs |

The checks on `d304296d` were not repeated on `b6720e01`, which changes only
`Tests/ledger/repaint.lisp`.

Two checks failed on `d304296d` first:

- `scripts/test` had 4 failures in `degraft-toolkit.drag-and-drop`, which `b6720e01` fixes.
- Seed 302 had one failure: `render.ellipse-outline-is-an-even-band`, trial 16, size 20,
  stopped at the time limit after 2.13 s of CPU time and 5.29 s elapsed. The trial passed
  when replayed alone on the same commit, and so did the whole seed afterwards. The cause of
  the slow run wasn't looked into.

Seed 103 was not run.
