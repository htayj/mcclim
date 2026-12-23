# degraft-toolkit: findings 2 to 6 of events-selection

Status: all five findings reproduced on the null port and fixed. `scripts/test`
and `scripts/gui-replay-all` exit 0. No GUI replay was added, because every
finding fails in FiveAM.

Tests are in `Tests/degraft-toolkit.lisp`, suite `:mcclim.degraft-toolkit`.
Findings 2, 3, 4 and 6 have a control test in which nothing is degrafted or
closed. Finding 5 has one for `AV-ACCEPT-QUERY`. The controls pass before and
after the fixes.

## Results

"Before" is the final test file run against an unmodified export of `11c23766`.

| Finding | Test (`DEGRAFT-TOOLKIT.`) | Before | After |
|---|---|---|---|
| 2 | `TEXT-FIELD.DEGRAFTED` | activate callback ran: 1, expected 0 | passes |
| 3 | `DRAG-AND-DROP.DEGRAFTED` | feedback and highlighting called with `:UNHIGHLIGHT` on the degrafted window | passes |
| 4 | `INPUT-BUFFER.DEGRAFTED` | returned `(:PRESENTATION 42)` from the degrafted window | passes |
| 4 | `INPUT-BUFFER.AVAILABLE` | peek and read returned the stale press | passes |
| 5 | `ACCEPT-QUERY.DEGRAFTED` | no applicable method `PORT-POINTER (NIL)` | passes |
| 5 | `RESYNCHRONIZE.DEGRAFTED` | the same error | passes |
| 5 | `SELECT-QUERY.DEGRAFTED` | `Sheet #<ACCEPT-VALUES-PANE QUERIES> is not grafted.` | passes |
| 6 | `INITIAL-QUERY.CLOSED` | no applicable method `STREAM-INPUT-BUFFER (NIL)`, then a type error | passes |

| Run | Before | After |
|---|---|---|
| `:mcclim.degraft-toolkit` | 13 of 24 checks pass | all pass, 5 of 5 repeats |
| `mcclim/test` | not run | 2130 of 2130 checks pass |
| Warnings (baseline 87) | not run | 87 |
| `scripts/gui-replay-all` | not run | 3 of 3 runs exit 0 |

The two totals for this suite differ because a test stops at an error.

## Fixes

- **2, `input-editor/gadgets.lisp`.** The `:AROUND` method checks for an
  activation gesture only if the gadget is grafted. Otherwise the general rule
  on `BASIC-SHEET` decides.
- **3, `presentations/drag-and-drop.lisp`.** `ERASE-OLD` does nothing if the
  window of the last event is no longer grafted.
- **4, `extended-input/stream-input.lisp`.** `STREAM-GESTURE-AVAILABLE-P` drops
  pointer events at the head of the buffer whose sheet is degrafted. Waiting,
  peeking and reading all use it. Dropping them in `STREAM-READ-GESTURE` alone
  would let a stream report input and then block. Keys are kept: they were
  already delivered, and the buffer is shared by the panes of a frame.
- **5, `dialogs/accept-values-mixin.lisp`.** `AV-ACCEPT-QUERY` still signals the
  activation gesture, but queues its wake-up motion event only if the sheet has
  a port. With that fixed, resynchronizing or selecting a query went on to
  redisplay the degrafted pane, so `ACCEPT-VALUES-RESYNCHRONIZE` and
  `ACCEPT-VALUES-REDISPLAY-QUERIES` now skip a degrafted stream.
- **6, `dialogs/accept-values-macro.lisp`.** The thunk invokes the query only
  while its dialog is open. The flag is cleared on every exit from the dialog.

## Consequences

- A record highlighted by a drag keeps its highlight property if its window is
  degrafted during the drag. If the window is grafted again, the record is
  probably drawn highlighted until it is next unhighlighted. From reading
  `HIGHLIGHT-OUTPUT-RECORD`, not tested.
- An accepting-values pane that is changed while degrafted is not redisplayed
  until something redisplays it after it is grafted again.
- A query dialog that is reading input when its pane is degrafted is not woken by
  `AV-ACCEPT-QUERY`: there is no port, and a motion event would be ignored. Not
  tested.

## Fixture notes

- Drawing on a degrafted null port pane does not signal: `SHEET-MEDIUM` is then
  a `BASIC-MEDIUM`. The drag tests record the calls instead.
- The null port has no modifier state, so the tracking loop synthesizes a motion
  after the first event. This hid finding 3 until the test queued an enter event
  first.
- The null port has no `SET-MIRROR-NAME` method. The test frame class skips
  changes to its pretty name.

## For the lead

- `drag-and-drop.lisp`, `:POINTER-BUTTON-PRESS` clause: it does not bind `EVENT`,
  so `LAST-EVENT` becomes the event that started the drag. With
  `:FINISH-ON-RELEASE NIL`, a drag ended on empty space would erase feedback at
  the wrong place. From reading the code; not reproduced and not changed.
- Degrafting the source window during a multiple-window drag was probed once
  after the fixes: no error, and no feedback call on the degrafted window.

## Not run

- SDL2, live Genera, and a GUI replay of these five cases on CLX.
