# Review of keyboard routing and dialog lifetime

The starting comparison was `e45560e6...29060c68`. Line numbers below are those of
`c8f1841ba`. The tests use two queues read in a chosen order rather than trying to win a race.

## Confirmed failures

- `Silex/windowing/ports.lisp:646–680`. The port received focus for A, then B, then a key.
  The key could go to A. Reading the queues in the order B, A then left the focus in A.
  Choosing the destination at the port fixes delivery. Publishing that choice there too was
  wrong: a repaint in B between A → B → A could draw a cursor that no notification erased.
  Now the frame publishes the change when it can notify the sheets. A late loss cannot say
  that the keyboard is back. Test: `keyboard-between-frames` in `Tests/degraft-toolkit.lisp`.
- `Silex/windowing/ports.lisp:341–380`. Between the report and its handling, a late click or
  a dialog in A could cancel B's turn, or B could replace the pane that was to get the key.
  The port remembers the pending **window** and looks up its current child. A program can still
  set and read its own focus. If B closes, leaving neither a published nor a pending focus,
  A's queued report can restore A's remembered child. The same unit test covers all four cases.
- `Backends/SDL2/keyboard.lisp:91–115`. With both frames busy, typing `ab` and Return in B put
  `ab` in A and Return in B. Text now uses the same target as keys. Preedit looks up the port
  by the window of the event, not by the loop shared by the ports. Test: the GUI replay
  `keyboard-between-frames` checks the two queues before either frame processes its events.
- `Backends/SDL2/window.lisp:458`. When SDL already knew the window with the keyboard, it
  suppressed the loss even for a window on another port. The handler now compares the owner
  of the SDL window with the losing port. The replay injects the loss for each of two ports
  while SDL holds the keyboard in a known window. Only the other port must hear of a loss.
- `Toolkits/CLIM/frames/frame-managers.lisp:202–241`. Making a dialog with a frame manager can
  register and graft it, then fail in an `adopt-frame` after method, before `run-own-frame`
  has a frame to release. The manager now undoes an interrupted adoption, not a previous
  successful one. Test: `adoption-unwinds` in `Tests/frames/define-application-frame.lisp`
  signals an error and throws, through make, run and direct adoption. Run already cleaned up.

## Checks

- FiveAM `keyboard-between-frames`, as the case grew: 5 of 7 failed before `47a30a8a0`,
  7 passed there; 1 of 12 failed before `9cc4107b7`, 12 passed there; 8 of 23 failed before
  `a8d47367c`, 23 passed there; 1 of 27 failed before `baf91a1d2`, 27 passed there.
- FiveAM `adoption-unwinds`: 16 of 42 failed before `7a06b632b`, 42 passed there.
- `scripts/gui-replay keyboard-between-frames` and its `--backend sdl2` run both exited 0 at
  `a8d47367c` and `7b01bfa7a`. Before the latter fix the injected loss returned `nil` for the
  other port. Afterwards SDL2 printed `Only the other port lost the keyboard`.
- `scripts/lint` at `c8f1841ba`: `PASS: 1269 files, 564 known findings`.
- In the combined CI run on `36ec38de7`, `keyboard-after-dialog`, `keyboard-away`,
  `keyboard-between-frames`, `cursor-colors` and `field-cursor` each reported `0` and
  `passed` on CLX and SDL2, both without a window manager and with Openbox. This run
  included the focus and adoption changes, not the two-port SDL2 change.

## Limits of the review

No local full suite, window manager, live input method or display disconnect was exercised.
The replay checks committed text, not a preedit sequence. A frame that has not yet handled
its gain need not show its new cursor yet. Repaint and callbacks run outside the port lock.
This is not a guarantee that application callbacks in separate processes finish in order.

`Backends/CLX/input.lisp:109` asks the X server for the current focus on a qualifying loss.
This is a round trip, not a query of the disappearing window. No failure of that query was
reproduced. For an already disowned caller, `place-dialog-window` checks the graft, but
`frame-event-queue` at `frame-managers.lisp:251` can still choose the old caller's queue.
A single-process test should disown the caller first, open the dialog on a live manager and
check whether a new server event reaches it without another event reader. This was not tested.
The earlier history was sampled for shutdown, event and frame changes, not fully audited.
