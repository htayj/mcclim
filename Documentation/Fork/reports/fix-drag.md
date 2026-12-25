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

- (Fixed since, see the follow-up below.) `window-viewport` returns the region of the viewport itself, which starts at 0, 0 however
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

# Follow-up: `window-viewport` and its callers

| Commit | Change |
| --- | --- |
| `da60184d` | `window-viewport` returns the visible part of the pane, and its callers follow |
| `c8b1ae4f` | `window-erase-viewport` erases the visible part |
| `f524d466` | `force-output` and `finish-output` on a recording pane reach the medium that draws |
| `dcb54781` | Such a flush does nothing when the pane has no medium |
| `fa2c297a` | SDL2 text input stays on while the focus changes |

## Genera

Live CLIM 72.0. The window comes from
`(open-window-stream :left 100 :top 80 :width 300 :height 200 :scroll-bars :both)` and
shows `(draw-rectangle* window 0 0 1500 2010)`. The records are those in the output
history, and the stream was recording. What the screen shows was read from screenshots.

| After | Edges of `window-viewport` | Text margin | Records | Screen |
| --- | --- | --- | --- | --- |
| `(window-set-viewport-position window 40 300)` | 40 300 340 500 | 300 | 1 | All black |
| `(window-erase-viewport window)` | 40 300 340 500 | 300 | 1 | All white |
| `(window-set-viewport-position window 60 310)` | 60 310 360 510 | 300 | 1 | White, with black in the strips that came into view |
| `(window-refresh window)` | 60 310 360 510 | 300 | 1 | All black |
| `(window-clear window)` | 0 0 300 200 | 300 | 0 | Not looked at |

Text on the scrolled window: 100 letters written at 80, 320 with `:wrap` lie between 0 and
296, so lines still start at 0 and wrap at 300. `terpri` moves the cursor to x = 0.

So the viewport moves, the page of the text doesn't, and erasing leaves the history alone.
Franz has the same: `window-viewport` is `pane-viewport-region`, and the default text margin
is the width of the viewport.

## Callers

"Before" is `ce83e596`. "Between" is that commit with only `window-viewport` changed.

| Caller | Change | Test | Before | Between |
| --- | --- | --- | --- | --- |
| `window-erase-viewport` | Fills the visible part with the background, also while the pane records. It did nothing on a recording pane, scrolled or not | `ledger.window-erase-viewport`, replay `erase-viewport` | Fails: 0 of 107724 pixels erased | Fails |
| `window-clear`, `window-refresh` | No longer erase first. The repaint that follows draws the background | Replay `erase-viewport` | Same result | Not separated |
| Text margins in `output-buffer.lisp` | The page takes its size from the viewport and stays at the origin | `ledger.scrolled-text-margins` | **Passes** | Fails |
| `draw-tooltip` in `Extensions/tooltips` | None, `window-viewport` was the fault | Replay `tooltip-scrolled` | Fails: no tooltip visible | - |
| Status line of Scigraph (`dwim/wholine.lisp`) | Adds the left edge of the viewport to its columns | Replay `app-scigraph-status-line` | Fails: 936 pixels differ from the unscrolled pane | Fails: 1415 |
| Other uses of `stream-viewport` in Scigraph | None: they use the size only, or follow a `window-clear` | None | | |
| `Auxiliary/Experimental/ever-changing-layout.lisp` | Uses the right edge itself, not its distance from the viewport's edge | None: the file is in no system. Not run | | |

`window-viewport` itself has `ledger.window-viewport`, which got (0 0 282 182) instead of
(40 300 322 482).

The text margins were right for a scrolled pane before, so no test of them can fail on the
old code. The test shows that they would have gone wrong with `window-viewport` alone.

## Seen and left alone

- `medium-clear-area` in `Extensions/render/backend/medium.lisp` hands stream coordinates to
  `clear-image` without the transformation of the medium. By reading, it clears the wrong
  pixels of a scrolled or moved sheet. `window-erase-viewport` draws a rectangle instead.
- `medium-clear-area` on a recording stream does nothing.
- A tooltip drawn from a `highlight-presentation` method, as the comments of the tooltip
  extension suggest, isn't removed again: 1300 pixels stay on an unscrolled pane, on
  `ce83e596` too. The replay shows its tooltip from a command.
- `*status-line-sheet-lock*` of Scigraph is `nil` and nothing sets it, so using the status
  line is a type error. The replay makes the lock itself.

## Output flushes of a recording pane

The replay `tooltip-scrolled` failed on SDL2 with `c8b1ae4f`, each of the four times it was
run, and on an unscrolled pane as well. The tooltip is drawn from its own process. A trace
showed it drawn into the image of the window at 4.600 s, but the window updated only at
7.161 s, with the next input. While a pane records, its medium is the recording stand-in, a
`basic-medium`, whose `medium-force-output` and `medium-finish-output` do nothing. CLX showed
the tooltip all the same.

Both functions now have a method on `standard-output-recording-stream` that turns recording
off and passes the call to the medium of the pane.

The first version, `f524d466`, broke panes that are no longer grafted. A menu that closes
while an item is highlighted is flushed once more when the highlighting is removed, and that
signaled "Sheet is not grafted". `dcb54781` does nothing when there is no medium.

| Check | Without the methods | With them |
| --- | --- | --- |
| `ledger.recording-pane-flushes-output` | Fails: no flush reaches the medium | Passes |
| `ledger.recording-pane-flush-only-flushes`: same records, open text record, dirty region, cursor and flags, nothing drawn | Fails, for the missing flushes only | Passes |
| `command-output-*` and `drag-outline` on CLX and SDL2 | | Same pixel counts and results, line by line |
| `tooltip-scrolled` on SDL2 | Fails: 0 pixels | Passes: 1200 pixels, 0 left |

`ledger.closed-recording-pane-flushes-nothing` fails on `f524d466` with that error and passes on
`dcb54781`.

By reading, one more thing changes on CLX: `finish-output` on a recording pane inside
`with-output-buffered` now swaps the buffers, as the method of the CLX medium says. No test
covers that case.

## Keys lost on SDL2 after a focus change

`debugger-abort` fails on SDL2 now and then. After the third debugger closed, the Listener
got `* 123 456)` instead of `(* 123 456)`. **This is an existing race, not a regression of the
flushes in `f524d466`:** it fails on plain master as well.

| Code | `debugger-abort` on SDL2, failed runs |
| --- | --- |
| `09ba12ee`, plain master (the before count) | 9 of 41 |
| `c8b1ae4f`, before the flushes | 0 of 12 |
| `dcb54781` (6 of the runs with a trace, 4 with an extra screenshot) | 8 of 22 |
| `dcb54781`, `sdl2-stop-text-input` disabled in a scratch copy | 0 of 16 |
| `fa2c297a`, with the fix | 0 of 40 |

The count for `09ba12ee` was measured by another worker and passed on by the lead. The other
counts are from this branch. CI also failed on this replay once on `ce83e596`, which has no
flushes. The 12 runs of `c8b1ae4f` were too few to show the race: at the rate of master, 12 runs
without a failure happen about once in 20 times.

In a traced failing run the Listener had the focus, and SDL2 reported the key press but sent
no text for it. Each focus change called `set-mirror-ime` with false and then true, which
queued `SDL_StopTextInput` and `SDL_StartTextInput`.

**The cause is inferred, not observed.** That text input was off when the key of
`debugger-abort` was lost was not seen directly: the runs meant to log it crashed in the
logging code. The conclusion rests on the counts: 8 of 22 against 0 of 16 with the stop
disabled, and 9 of 41 on master against 0 of 40 with the fix.

`set-mirror-ime` no longer stops the text input. The replays build the situation on purpose:

| Replay on SDL2, 3 runs each | Without the fix | With it | With it, but without the guard in the `:textinput` handler |
| --- | --- | --- | --- |
| `sdl2-text-focus-change`: keys read by SDL2 during a focus change | 3 failed, all keys lost | 3 passed | 3 passed |
| `sdl2-text-ignored`: text that arrives while `ime-enabled-p` is false | 3 failed, no text event arrives | 3 passed | 3 failed, the text is accepted |

Both pass on CLX with and without the fix, 3 runs each.

Consequences:

- **SDL2 text input now stays on when nothing has the focus.** The `:textinput` handler
  ignores what arrives then.
- By reading, the `:textediting` handler, for unfinished input of an input method, has no
  such guard, and a focus change no longer ends such input through `SDL_StopTextInput`. Not
  tested with an input method, and left alone.
- By reading, a short gap remains: `ime-enabled-p` is still false for a moment during a focus
  change. If it changes between the key press and its text, the character could be lost or
  come twice.

## Checks of the follow-up

All on `fa2c297a`, one check at a time, each on its first try. Only this report changed after
it. Master was at `ce83e596`, which the branch contains, so there was nothing to merge.

| Check | Result |
| --- | --- |
| `scripts/test` | Exit 0, 3413 checks, 87 warnings (baseline 87) |
| `scripts/parity-genera` | Exit 0, 856 of 856 |
| `scripts/properties`, seeds 101, 301 to 305, 311 to 315 | Exit 0 for each of the 11 |
| `scripts/properties --planted`, one seed | Exit 0, 121 defects, 121 pinned, 117 found by random trials |
| `scripts/gui-replay-all` | Exit 0, 54 runs |
| `scripts/gui-replay-all --backend sdl2` | Exit 0, 54 runs, of which `command-output-buffered` and `command-output-visible` are the known failures of `scripts/sdl2-known-failures.txt` |
| `debugger-abort` alone on SDL2 | 0 of 40 failed |

The gate failed on the earlier commits, and each failure led to the next commit:

| Commit | Failed |
| --- | --- |
| `c8b1ae4f` | SDL2: `tooltip-scrolled` |
| `f524d466` | Seed 304, and one `fuzz-examples` run on each backend |
| `dcb54781` | SDL2: `debugger-abort` |

Not run: seed 103.
