# menu-crash: crossing menu headings quickly ended the application

Status: fixed in `Toolkits/CLIM/extended-input/pointer-tracking.lisp`.
All replays pass. The unit suite has one failure, which also occurs without
the fix.

## Symptom

Moving the pointer quickly across menu headings signalled
`Sheet #<MENU-UNMANAGED-TOP-LEVEL-SHEET-PANE ...> is not grafted.` during
pointer tracking. Noninteractive SBCL exited 1.

## Cause

The queued-event hypothesis in the handoff is correct. An instrumented run of
`boundary.lisp 1 0` logged sheet identity, graft state and thread for each
event (sheet and event numbers are trace labels):

1. The port's I/O thread appends pointer enter event 69 for menu top-level
   sheet 41. The sheet is grafted, with a port and a medium.
2. The application thread, still working through earlier events, handles the
   motion or enter event for the "Second" heading. `ARM-GADGET` disarms
   "First", which disowns its menu frame and degrafts sheet 41.
3. The "Second" menu opens as a new sheet, 82.
4. The application thread reads event 69. Sheet 41 now has no graft, port or
   medium.
5. The tracking loop calls `WITH-OUTPUT-BUFFERED` on sheet 41 before
   dispatch, and `INVOKE-WITH-SHEET-MEDIUM` signals.

An instrumented `40 0` run ended the same way, also reading an enter event for
the degrafted sheet 41. With 180 ms between moves the queue is empty before
each menu is dismissed, so the paced control does not fail.

## Fix

`INVOKE-TRACKING-POINTER` skips an event read from the queue when its sheet is
no longer grafted (`SHEET-GRAFTED-P`). No condition is caught.

- Menus are degrafted by the application thread, which also reads the queue,
  so the check cannot go stale before the event is dispatched.
- Removing a sheet's events from the queue at teardown was rejected: the I/O
  thread picks an event's target before queueing it, so it could still queue
  one afterwards. This is from reading the code, not from a trace.
- Franz `clim2/silica/event.lisp` follows the same rule.
  `dispatch-pointer-event-to-sheet` dispatches only `(when (and sheet (port
  sheet)) ...)`, and `distribute-event` on a null port ignores the event.
- `silica.tex` defines a degrafted sheet as one that cannot be visible, and
  allows `dispatch-event` to ignore events. It does not say what happens to
  events already queued when a sheet is degrafted.

## Results

SBCL 2.6.8, private Xvfb, XTest input. `app.log` shows McCLIM loaded from this
worktree in every uninstrumented trial. Each trial is a fresh process; up to
three ran at once inside one 4G job.

| Input | Before: child exit | After: child exit | After: log |
|---|---|---|---|
| `boundary.lisp 1 0` | 1, 1, 1 | 0 in 6 of 6 | QUIT, STOPPED |
| `boundary.lisp 40 0` | 1, 1, 1 | 0 in 6 of 6 | QUIT, STOPPED |
| `menupaced.lisp` | 0 | 0, 0 | FIRST-ACTION, SECOND-ACTION, QUIT, STOPPED |

- A screenshot after one `40 0` trial shows only the "First" menu open, which
  matches the final pointer position.
- Extra check, after the fix only: six rapid clicks on "First Action" ran the
  command once, and Quit still worked. Exit 0 in 2 of 2.

`mcclim/test`, with the fix: 2089 checks, 2088 pass, 1 fail. An unmodified
export of `0f81a3e6` gives the same counts and the same failure:
`TEXT-SELECTION.SMOKE`, no applicable `DISPATCH-EVENT` method for
`(BASIC-SHEET SELECTION-PASTE-EVENT)`. It was not investigated.

## Replays

`Tests/gui/replays/menu-crossing/` and `Tests/gui/replays/menu-paced/` each
hold `input.lisp` (loaded by `driver.lisp`), `frame.lisp` (the 51-line probe
frame) and `expected.txt`. The runner's file format was not available, so
`expected.txt` uses `key: value` lines: `exit`, one `log` per required line,
and one `arguments` line per invocation. Adjust the keys if the runner differs.

## Not run or not covered

- The replays were run from copies in the handoff's layout, not through the
  in-repo runner.
- SDL2 was not tested. The change is in backend-independent code.
- Live Genera was not consulted.
- No FiveAM or property test was added; `Tests/` outside the two replay
  directories is not assigned to this worker.
- Other event loops that call `HANDLE-EVENT` on a queued event's sheet were
  not audited for degrafted sheets.

## Environment

The first job was killed by systemd-oomd while building, with host swap full.
It was retried at the same 4G limit with the sandbox moved from tmpfs to disk.
Trial logs and traces are in `/var/tmp/mcclim-menu-crash/`.
