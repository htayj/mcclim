# debugger-fig: debugger ABORT moves under the pointer; Fig Undo/Redo stale

Both findings reproduce on `a28a65d9` and both are fixed, each with a replay
that fails without the fix. The Fig defect is one case of a general problem:
output made by a command is not shown until something flushes the pane. The
shared code was not changed; see "Fig: scope".

## Results

Fresh process per trial, private Xvfb, `scripts/gui-replay`. `app.log` names
this worktree in every trial.

| Replay | Without the fix | With the fix |
|---|---|---|
| `debugger-abort` | exit 125 in 2 of 2, restart #6 selected, Listener gone | exit 0 in 3 of 3 |
| `fig-undo-redo` | exit 125, 42500 stale pixels in 5 of 5 undo/redo steps | exit 0 in 3 of 3, images byte-identical |

`scripts/test` with both fixes: 2089 checks, 2088 pass, 1 fail; 87 warnings,
baseline 87. The failure is `TEXT-SELECTION.SMOKE`, which `menu-crash.md`
also records without these changes. `scripts/test` therefore exits 1.

## A. Debugger

**Symptom.** Restart #1 ABORT starts at (58,178). Moving the pointer there
scrolled the pane 141 px, and the click selected #6, "Skip rest of --eval and
--load options". The number and distance differ from the handoff (#3, 63 px)
because loading a file adds restarts.

**Cause.** The debugger's `redisplay-frame-pane` method did not finish its
output. `formatting-table` writes the backtrace table into the pane's open
text line, so the last table was still pending when the method returned. A
trace of `scroll-extent` shows what followed on the first hover:

1. `highlight-output-record` calls `updating-output`, which calls
   `force-output`.
2. The pending line is closed, which sets `needs-scroll-p`.
3. `seos-update-scroll` scrolls to the text cursor at the end of the
   backtrace, because the pane is `:end-of-page-action :scroll`.

**Fix.** `(finish-output pane)` after the backtrace, in
`Applications/Debugger/clim-debugger.lisp`. `invoke-display-function` does the
same for ordinary display functions; this method bypasses it.

**Second effect.** The pane was also laid out before the last table counted
towards its height. Toggling a stack frame while scrolled down dropped the
scroll offset from 447 to 63. With the fix it stays at 394.29 through two
toggles.

**Rejected.** `:end-of-page-action :allow` also passed the ABORT replay, but
left the toggle jump: the next click in that trial landed on a restart and
ended the Listener.

**Controls.** One `debugger-abort` run covers three variants, each followed by
`(* 123 456)` giving 56088:

- `initial`: hover, then click at (58,178).
- `reaim`: hover #1, move to #2, return to #1, click.
- `key`: press `1`. This also passed without the fix.

The handoff's `reaim` clicks at (58,115), where #1 used to land after the
scroll. The list no longer moves, so #1 is not there and the literal
coordinates no longer apply.

## B. Fig

**Cause.** `erase-output-record` and `stream-add-output-record` only add to
the stream's dirty region. It is repainted by `finish-output` or
`force-output`, which `com-undo` and `com-redo` never called.

**Fix.** Both commands in `Examples/clim-fig.lisp` end with
`(finish-output *standard-output*)`. The replay covers Undo and Redo from the
buttons and the Edit menu, plus Undo of Clear, which had the same defect.

## Fig: scope

**It is general.** A small unrelated frame, with one application pane, menu
commands and `default-frame-top-level`, shows the same thing on unmodified
toolkit code:

| Command body | Pixels missing until `finish-output` |
|---|---|
| `erase-output-record` | 15000 of 15000 |
| `stream-add-output-record` | 15000 of 15000 |
| `draw-rectangle*` only | 10000 of 10000 |

With an added interactor pane, the erase was still stale. The add and the draw
did appear, but the interactor grew after each command, so the resulting
layout repaint probably hid the defect.

`default-frame-top-level/process-command` finishes output only on an
interactor query stream. Nothing finishes `*standard-output*`.

**Proposed shared change (not made, not tested).** Finish output on the
frame's stream panes just before the frame waits for input. Flushing after
`execute-frame-command` would be simpler, but from reading the code it would
miss Fig's buttons: their callbacks call `com-undo` directly, inside event
handling. Whoever takes this should check the cost for frames with many panes
and for applications that batch output on purpose.

## Found on the way, not fixed

- `Tests/gui/driver.lisp`, `*arguments*` is always empty. SBCL removes
  `--end-toplevel-options` from `*posix-argv*`, so the `member` search fails.
  `(rest sb-ext:*posix-argv*)` would work. Until then `debugger-abort key`
  runs all three variants.
- `Tests/gui/driver.lisp`, `diff` can report 0 for different images when the
  reference is a grayscale PNG: 0 one way round, 15000 with the arguments
  swapped. `fig-undo-redo` also compares file bytes, so it is not affected.
- Debugger "Eval in frame" by the `e` key showed no prompt, and later keys,
  including `1`, did nothing. Seen on the unfixed debugger; not investigated.

## Not run or not covered

- SDL2, live Genera and Franz CLIM were not consulted or tested.
- The shared-flush proposal has no trial behind it.
- The new `reaim` variant was not run without the fix.
- The stack-frame toggle check is not part of a committed replay.
- No FiveAM test was added; `Tests/` outside the two replay directories is not
  assigned to this worker.
