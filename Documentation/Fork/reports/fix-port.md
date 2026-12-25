# The port: lost connections, grabs, presses and repaints

Branch `w/fix-port`, which contains master `14768cda`. Not pushed.

## Summary

- The five defects are fixed, one commit each. Their pins pass, and both
  `fault-lost-connection` lines are gone from the known-failures files.
- The frame side of `w/fix-frames` is joined. See "Second round", which also replaces some
  open points below.
- The `register-resource` assertion on SDL2 was a product defect and is fixed. Its replay
  found three more defects of frames in several processes, which are fixed too.
- The `frame-disable-enable` flake was a defect of the replay, not of the product.

## Causes and fixes

| Defect | Cause | Fix |
|---|---|---|
| `fault-lost-connection` (CLX) | Only the event process met the error, and nothing told the frames | `port-connection-lost-p` tells which conditions mean a lost connection. `port-terminated` marks the port once, forgets it, and puts a `port-terminated-event` at the head of each event queue |
| `fault-lost-connection` (SDL2) | The X library calls `exit` after a lost connection | The display gets its own exit handler, and the I/O error handler returns. SDL has a second display that only wakes up its loop and is not accessible; its error is signaled out of the handler |
| `lost-connection-is-reported-once` | The cleanup of a frame talked to the server | On a dead port, requests that only undo something, and repaints, do nothing |
| `continued-error-keeps-grab` | The grab ended when a serious condition was signaled | The grab is released while the debugger runs, and taken again after it |
| `release-ends-press` | `distribute-event` returned before it cleared the pressed sheet | A release during a grab clears it. The two places in `faults.lisp` that ignored this are gone |
| `failed-repaint-is-repeated` | Unwinding dropped the exposed region | The window is painted once more. A sheet that failed twice is then left out |
| `repaint-may-remove-sheet` | The medium was restored through the sheet, which had none any more | It is restored on the medium |

The causes given in `robust-faults.md` were right.

## Frames that open at once

New replay `frames-open-at-once`: 20 rounds in which four processes open and close a frame
with a shared icon.

| Defect | Seen as | Fix |
|---|---|---|
| Each process looked up, created and registered the image of the icon by itself | The `register-resource` assertion (SDL2) | Lookup and creation are one request of the SDL2 loop. `find-clim-resource` also passed the arguments of `deregister-resource` in the wrong order |
| `sheet-adopt-child` and `sheet-disown-child` lost updates of the children of the graft | `SHEET-IS-NOT-CHILD` from `destroy-frame`, on both backends | `sb-ext:atomic-update` with `cons` and `remove`, also in raise and bury |
| A flush reached a window that was destroyed | The SDL2 loop ended | Such a window is skipped |
| The handlers of unmap and configure events asked the server about a window that was destroyed | `XLIB:WINDOW-ERROR` ended the event process | The error is handled there |

The children of a sheet, `Silex/windowing/sheets.lisp`:

- No destructive operation on the list is left. Besides the changed methods the only match
  is `delete-if-not` in `sheet-enabled-children`, which works on a copy.
- **`reorder-sheets` still replaces the list with a plain `setf`.** An adoption by another
  process at that moment can be lost. This was outside the agreed change.
- The property checks that the slot can be compared and swapped in
  `sheet-multiple-child-mixin` and all its loaded subclasses.
- Order of children and of notifications is unchanged; `sheets.genealogy.model` checks both
  the order and the number of notifications.

This does not explain the hash table and "is not a child of" under "Seen once" in
`robust-faults.md`. That message is about an output record, not a sheet, and neither text
is in any log of this work.

## `frame-disable-enable`

The replay wrote to the stream that the logger of the SDL2 loop also uses, from another
thread. The lost line is damaged in the log, and the window was right.

- A lock in the replay was not enough: 12 runs passed, then the full SDL2 gate failed,
  since the logger does not take the lock.
- Both this replay and `frames-open-at-once` now have a stream of their own.
- Two threads, one of them like the logger: on the shared stream 9988 of
  20000 lines were intact, on an own stream all 20000.
- `frame-disable-enable` on SDL2 then passed 40 of 40 runs, and in the full gates after that.
- **About 40 other replays still log to the shared stream** and can fail in this way on
  SDL2. `sdl2-text-focus-change` did so once in a full gate: the log has
  `PROBE typed` and `a as text` with a line of another thread between them. A stream of
  their own, `(sb-sys:make-fd-stream 1 :output t :buffering :full)`, would fix them. They
  are not among the files of this task and were not changed.

## What applications will notice

- A frame whose port died gets an error, and its top level can be left. Before, it waited
  forever on CLX, and the process ended on SDL2.
- `find-port` makes a new port after the old one died.
- The grab is released only when the debugger is entered, also by `break`, and no longer
  for each serious condition that a handler takes care of.
- `port-pressed-sheet` is empty after a drag or an option menu.
- **A repaint handler that always fails enters the debugger twice per exposure**, and its
  pane is then skipped.
- A repaint handler may disown its sheet.

## Limits

- After a shutdown of the whole X server, SDL2 may refuse to start again in the same
  process, with an error that says so. This case was not run.
- On SDL2 a connection that is lost before the first window opens, Wayland, and an X
  library without `XSetIOErrorExitHandler` are as before.
- The SDL2 cursor cache is keyed by new lists in an `eql` table, so it never hits. Not
  changed.

## To do at the merge

Whoever merges the second of `w/fix-port` and `w/fix-frames` adds this method in
`Toolkits/CLIM/frames/frames.lisp`, as agreed with fix-frames:

```lisp
(defmethod handle-event ((sheet top-level-sheet-mixin) (event port-terminated-event))
  (frame-terminated (pane-frame sheet) (port-terminated-condition event)))
```

`fault-lose` in `Tests/properties/robust/faults.lisp` must then also pass
`climi::frame-port-terminated` to the debugger. Until then `port-is-terminated` is signaled
in the process of the frame. The two branches were not tested together.

## Tests

New properties: `robust.null.broken-repaint-is-given-up`,
`robust.null.destroyed-port-is-forgotten`, `sheets.genealogy.shared-parent`. New planted
defects, each caught by a pin: six in `fault-planted.lisp` and `sheets.adoption-loses-siblings`.

`robust.ports-are-never-forgotten` survived for a while, because a lost port is now
forgotten before `destroy-port`. `destroyed-port-is-forgotten` catches it on a live port.

Failing before:

| Test | Before | After |
|---|---|---|
| `sheets.genealogy.shared-parent`, 4 processes, `push` and `delete` | fails 5 of 5 | holds |
| `frames-open-at-once` on SDL2 with the old lookup of the icon | fails 2 of 2 | passes 6 of 6 |
| `frames-open-at-once` on CLX | `SHEET-IS-NOT-CHILD`, then `XLIB:WINDOW-ERROR` in 2 of 2 | passes 6 of 6 |

## Gates

On the ten commits up to `ad35da97`:

| Command | Exit | Result |
|---|---|---|
| `scripts/test` | 0 | 49 and 3413 checks pass, 87 warnings, baseline 87 |
| `scripts/parity-genera` | 0 | 856 checks pass |
| `scripts/properties`, seeds 411 to 416 | 0 | 1414 of 1417 checks pass, 3 skipped (deep budget only), for each seed |
| `scripts/properties --planted --seed 411` | 0 | 140 of 140 defects caught by their pins |
| `scripts/gui-replay-all` | 0 | 59 runs pass |
| `scripts/gui-replay-all --backend sdl2` | 1 | `frame-disable-enable` fails, damaged log line |

After that only the two replays changed. With them:

| Command | Exit | Result |
|---|---|---|
| `scripts/gui-replay-all` | 0 | 59 runs pass |
| `scripts/gui-replay-all --backend sdl2`, first run | 1 | `sdl2-text-focus-change` fails, damaged log line |
| `scripts/gui-replay-all --backend sdl2`, second run, on `3d72fc7b` | 0 | 59 runs pass, one of them the known failure `fault-closed-caller` |

The commits were tested as a whole, not one by one.

## Second round, with `w/fix-frames`

Master `ee8e89d1` is merged in as `2dd7a7df`. This section replaces "To do at the merge",
the open point on `reorder-sheets`, and the open point on the logs of the other replays.

### The joined code

`handle-event` for `port-terminated-event` on `top-level-sheet-mixin` is in `frames.lisp`
as agreed, and `fault-lose` passes `climi::frame-port-terminated` to the debugger.

The tests of a lost connection threw out of the frame, so they passed with or without this
method. They now also take `abort`: `robust.null.lost-connection-ends-frame` has six pins,
and `fault-lost-connection` wants the frame to end by itself after one report.

That showed one more defect:

| | |
|---|---|
| Symptom | After `abort`, the debugger was entered three more times, on CLX and SDL2, with `closed-display` or `sdl2-connection-lost` |
| Cause | An input editor that is left redraws its buffer and flushes the medium. `port-force-output` was silent on a dead port, `medium-force-output` was not |
| Fix | `medium-force-output` and `medium-finish-output` do nothing on a dead port, `aa927183` |
| Why the headless tests missed it | The test port did not refuse a flush. It does now, and without the fix 8 of the 12 pins fail |

`fault-lost-connection`, with half a command typed before the connection is lost: failed 6
of 6 runs before the fix (without the typed text), passes 3 of 3 on each backend after it.
Each run logs `FRAME-PORT-TERMINATED` once, `LEFT ENDED after 1 reports` and
`SECOND PORT WORKS`.

New planted defects: `robust.frames-ignore-their-dead-port` and
`robust.flushes-reach-dead-ports`.

### `reorder-sheets`

The check of the new order and the replacement of the list are one atomic update. An order
that another process has overtaken is refused with the errors that existed before.

`sheets.genealogy.reorder-shared-parent`: with the old method the pin failed 5 of 5 times
with `SHEET-IS-NOT-CHILD`, now it holds 5 of 5. Planted defect:
`sheets.reordering-loses-siblings`. A subclass of `basic-sheet` that keeps several children
without `sheet-multiple-child-mixin` can no longer be reordered; there is none in the tree.

### The logs of the replays

There was no common helper. `Tests/gui/log.lisp` has one now, `gui-log:note`, with a stream
of its own and a lock. All replays that wrote to the shared stream use it, and
`Tests/gui/README.md` says so. The lock is needed too: in `sdl2-text-focus-change` two
threads of the replay itself damaged the line.

| Lines intact of 20000, while a second thread writes | Before | After |
|---|---|---|
| Second thread like the logger of SDL2 | 84 | 20000 |
| Second thread of the replay | 208 | 20000 |

| `sdl2-text-focus-change` on SDL2 | Passes |
|---|---|
| Before | 26 of 30, each failure on a damaged line |
| After | 30 of 30 |

### Gates on `aa927183`

| Command | Exit | Result |
|---|---|---|
| `scripts/test` | 0 | 49 and 3413 checks pass, 87 warnings, baseline 87 |
| `scripts/parity-genera` | 0 | 856 checks pass |
| `scripts/properties`, seeds 421 to 426 | 0 | 1450 of 1453 checks pass, 3 skipped (deep budget only), for each seed |
| `scripts/properties --planted --seed 421` | 0 | 154 of 154 defects caught by their pins |
| `scripts/gui-replay-all` | 0 | 59 runs, one known failure: `fault-two-frames scrolled` |
| `scripts/gui-replay-all --backend sdl2` | 0 | 59 runs pass, no known failure |

Each command ran once. After them only this report changed.
