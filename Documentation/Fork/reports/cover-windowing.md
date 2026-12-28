# Windowing paths missed by the coverage run

Of the 72 tier 1–3 entries left after excluding the process operations and `medium-copy-area`,
one primary method is unreachable on a well-formed basic sheet: `sheet-disown-child` on
`sheet-leaf-mixin`. The leaf has no children, so the `basic-sheet` around method signals
`sheet-is-not-child` or returns without calling it. Nothing was removed. The other entries have
checks in `Tests/properties/sheets`; this is a source audit, not a new SB-COVER measurement.

## Changes

- CLIM II `silica.tex`, lines 425–441: mapping a bounding rectangle through a shear signalled
  `rectangle-transformation-error`. Sheet mapping now takes the extrema of all four transformed
  corners for non-rectilinear maps, even for lines and points. `transform-rectangle*` itself is
  unchanged. `shrink-sheet` on a basic sheet now signals the condition it named, not a type error
  from trying to construct an undefined condition.
- Lines 705–730: immediate input sheets now share the queue slot and ownership rules with standard
  input sheets. Dispatch stays synchronous. A mirrored immediate pane uses the frame's queue;
  removing the pane does not disconnect it. Dispatch with a nil delegate discards the event.
- The pulse handler scheduled one repeat per link in a delegation chain. Only the first handler
  schedules it now. Cancelling a pulse prevents the next repeat.
- A simple queue mistook the port's wait for an earlier alarm for the caller's timeout. Read and
  listen now use the same wait loop and check the schedule on that wakeup. The concurrent queue
  was not changed. The test moves a pending alarm to the present from the wait predicate, without
  sleeping, and checks both queues, including a timer already due at a zero timeout.

## Evidence

`scripts/properties --suite sheets --seed 5319`:

- `a9ee19c51`, before fixes: 158 of 170 passed. The failures included the mapping and shrink
  conditions, absent immediate queue, dispatch to nil, an extra pulse and nil in place of a timer.
  One test looked up a non-stream pane as a stream; it now uses `find-pane-named`.
- `3f34e442b`: 178 of 181 passed. The test clock rearmed an already delivered alarm; corrected
  in `cce67879a`.
- `3c5da99b3`: 266 of 266 passed, none skipped. This includes the port, font, selection, pixmap,
  drawing, repaint and program argument checks.
- `bfe8b0d1d`, same command with `--planted`: 31 pinned, 30 random, none left out. The new
  pins caught ignoring occluders, using the forward map in reverse, swapping oval radii,
  suppressing pulse repeats and returning timeout instead of a timer.

`14dfea1af` passed 270 of 270 `sheets` checks with seed 5321, including the empty queue,
wait predicate and two leaf disown pins. No deep budget, full unit suite, lint, GUI replays,
live display or historical implementation was run locally for these changes.

## Two readers of one queue

`frame-event-queue` shares a caller's queue with the called frame. An `:own-window` dialog
usually runs in the caller's process, with just one active reader. Two frames that run in
different processes can also share a queue. The queue did not distinguish those readers.

- A listener could take the only notification, but no event. The same happened when a wait
  predicate won, or a process unwound just as the wait returned. A waiter that takes no event
  now passes the wake to another waiter. `Tests/locks/queues.lisp` uses barriers at the final
  schedule check under the queue lock. No sleep orders the readers.
- A foreign reader could take `frame-ended-event`, which only the process of the frame can act
  on. It could also put a command into a frame's private command queue without waking the frame
  reading the shared event queue. The end and the notification of a ready command now address
  a particular run of the frame. The command itself stays in its command queue. An active
  command input context is still required to leave the current read.
- A concurrent queue keeps these private wakeups apart from the FIFO. Read, listen, peek and
  drain see only the current process's wakeups, then ordinary events. Draining cannot take a
  different process's wakeups. A timer remains an ordinary event for its sheet, even when the
  sheet has been disowned. No reader puts an event back to wait for another reader.
- Clearing the frame process retires just its reader under the queue lock. A late publisher
  checks the same reader under the same lock. A new run in the same process has a fresh reader;
  a nested run cannot clear its caller's wakeups.
- When an event opens a dialog during a command read, the dialog can receive either the
  caller's command or its private notification. It remembers the presentation types for
  the suspended read. On return one notice checks the caller's command queue and compares
  those types with the restored input context. An unrelated presentation does not end the read.

With an empty schedule, an ordinary append or prepend still takes the queue lock once. A read
of an available event takes the schedule lock once and the queue lock once, as before. Waiting
registers a sleeper under that lock, one cons per actual wait. A shared non-consuming return can take that
lock once more. A private notification takes the queue lock once and notifies once per current
waiter before any can re-enter. The version 1 Bordeaux Threads condition API has no broadcast.
Retiring a reader takes one queue lock at the end of a run. These are source counts, not timings.

Typed `event-peek` skips private nonmatches without consuming them. The next `event-read` can
return a skipped private notice instead of the match, so dispatch the event you actually read.
The peek still discards preceding ordinary nonmatches and does not reserve the match for a later read. A different reader may take
an ordinary match. Without multiprocessing a shared queue pumps its own port, not a different
port chosen for a separate dialog window. Scheduling a timer notifies one waiter to recompute
its deadline. Condition variables do not promise which waiter that will be. No missed alarm
from waiter order was demonstrated.

`mcclim.locks` on SBCL: the two lost-wakeup tests failed before the change (27/29), then
passed on `aa2d9cc1b` (29/29). Unwinding in the wait lost the wake in all three cases (29/32).
With the cleanup fixed and the frame tests added, only the frame tests failed (33/39).
`d8eb26784` passed 39/39. Adding a throw from a nested run, a failed reader process and a
publisher stopped across a restart gave 46/49: the inner event survived, the dead thread was
retained and the restarted frame saw its old end. `b7562d6fc` passed 50/50, including a
foreign drain. CCL was not run.

The next five cases gave 56/64 before the fixes. Both dialog deliveries left the caller
waiting. A second process could take the lock during the waiter decrement after an unlocked
unwind. An ordinary read that unwound on the next schedule check left a second reader asleep.
A typed peek lost the end before a timer. Ordinary and timed reads now use the same loop. An
interrupted wait leaves the lock scope and takes the lock again before changing the count,
whether the wait unwound holding the lock or not. `3bd5bd201` passed 75/75, including a
nonmatching input context and the new checks from the main branch.

Interrupting the reader just after incrementing or decrementing the count gave 79/81. The
empty queue reported one sleeper or minus one. A list now identifies each sleeping process.
Cleanup can withdraw a process before it was added or after it was removed without changing
anyone else's registration. A read of an available event does not allocate a registration.
