# The port: lost connections, grabs, presses and repaints

> **For applications: `with-input-editing` returns when its body returns.**
> Before, the editor then waited until the user pressed Return, and dropped the rest of the
> line. Now, as on Genera, input that the body did not read stays for the next reader.
> `accept` still waits for Return, so commands, the Listener and dialogs work as before.
>
> Check each body that does not call `accept`. One that only sets up the editor and relied on
> the wait has to read until the end itself:
>
> ```lisp
> ;; Before: the prompt stayed open until Return.
> (with-input-editing (window :initial-contents "Something new...")
>   (input-editor-format window "[note]"))
>
> ;; After: without the loop the prompt closes at once.
> (with-input-editing (window :initial-contents "Something new...")
>   (input-editor-format window "[note]")
>   (loop until (activation-gesture-p (read-gesture :stream window))))
> ```
>
> A line break inside the text (C-j) is an activation gesture for `activation-gesture-p` too, so
> this loop also ends there. See "Sixth round".

> **For applications: the delimiter between two ACCEPTs is yours to read.**
> Inside one `with-input-editing`, each `accept` ate the gesture that ended it. Now, as on Genera,
> it leaves that gesture to the next reader. An `accept` outside an editor eats it as before, so
> single calls, commands, the Listener and dialogs need no change.
>
> Check each body with several calls of `accept` and `:delimiter-gestures`:
>
> ```lisp
> ;; Before: "3,4" gave 3 and 4.
> (with-input-editing (window)
>   (list (accept 'integer :stream window :delimiter-gestures '(#\,))
>         (accept 'integer :stream window)))
>
> ;; After: without PROG1 the second ACCEPT reads ",4" and reports an error.
> (with-input-editing (window)
>   (list (prog1 (accept 'integer :stream window :delimiter-gestures '(#\,))
>           (when (eql (read-gesture :stream window :peek-p t) #\,)
>             (read-gesture :stream window)))
>         (accept 'integer :stream window)))
> ```
>
> With Space as the delimiter nothing has to be read: `accept` skips the blank for the next type.
> Only `string`, and an `or` type with `string` in it, begin with it. A type of your own that wants
> the leading blank inherits from `string`, or the application reads it before the `accept`. Return ends all the `accept`s that are left: each gives its default, or reports
> an error if it has none. See "Tenth round".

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

## Third round: the tree changes while the event process reads it

Commits `b00616ec`, `13a23a6a` and `4682d43e`, on master `b73f7b1c`.

### `menu-crossing` dies in the event process

| | |
|---|---|
| Symptom | No applicable method for `sheet-direct-mirror` on `NIL`, from `synthesize-boundary-events` |
| Cause | `disown-frame` of a menu takes the panes out of their top-level sheet in the process of the frame. Meanwhile the event process computes the common ancestor of the old and new pointer sheet and then follows the parents a second time. If the chain is cut in between, the walk does not meet the common ancestor and ends in `NIL` |
| Earlier rounds | They did not change this function, the defect was still there |
| Fix | Each chain is read once into a list. The common ancestor, the exits and the enters come from the lists |

| `menu-crossing 40 0` on SDL2 | Before, `b73f7b1c` | After, `b00616ec` |
|---|---|---|
| Unchanged replay | 2 of 40 runs crash | 0 of 100 |
| With a delay of a few ms after the first reading of the chain | 10 of 10 crash | 0 of 10 |

The delayed replay is not committed. All crashes have the frames of the reported backtrace.

### The same pattern elsewhere in `Silex/windowing`

A relation of a sheet was tested and then read again in these places. Each now reads it once.

| Relation | Functions |
|---|---|
| Parent | `sheet-ancestor-p`, `sheet-viewable-p`, `sheet-siblings`, `sheet-delta-transformation`, `sheet-native-region*`, `raise-sheet`, `bury-sheet`, `dispatch-repaint-region` |
| Chain up to the mirror or graft | `repaint-from-mirror`, `synthesize-pointer-motion-event`, `port-refresh-current-pointer-cursor` |
| Port or mirror | `update-mirror-geometry`, `repaint-sheet`, `reorder-sheets`, `raise-sheet`, `bury-sheet`, `(setf sheet-enabled-p)`, `when-port-alive` |
| Medium | `invoke-with-sheet-medium-bound` |
| Child | `sheet-children` of `sheet-single-child-mixin`, which could return `(NIL)` |

Two properties disown a sheet at the N-th reading of a parent, mirror, port or only child:

| All cases of the property | Fail before | Fail after |
|---|---|---|
| `sheets.events.disown-while-distributing` | 20 of 486 | 0 |
| `sheets.events.disown-while-reading`, 16 operations | 1517 of 24400 | 0 |

The second row was counted before the hook for the only child worked. With it, one more case
fails before the fix and none after it. The medium is not covered by a test.

Twelve cases are pinned. Planted defects: `sheets.parents-are-read-again` and
`sheets.parent-is-tested-and-read-again`.

### `reorder-sheets` on a sheet with one child

Seeds 434 and 532 found a defect of the second round. The atomic update needs the slot
`children`, which a leaf and a sheet of `sheet-single-child-mixin` do not have, so an order
of several sheets signalled a missing slot instead of `sheet-is-not-child`. Fixed in
`13a23a6a`.

The other atomic methods, for adopting, disowning, raising and burying, are specialised on
`sheet-multiple-child-mixin`, which has the slot. No class in `Backends/` or `Toolkits/`
keeps its children in another way.

Tests: two pins of `sheets.genealogy.model`, the new property
`sheets.genealogy.reorder-strangers` with a pin for each class, and the planted defect
`sheets.reordering-needs-a-list`.

### What applications will notice

- `raise-sheet` and `bury-sheet` no longer put a sheet back into a parent that disowned it
  meanwhile.
- `update-mirror-geometry` does nothing for a sheet without a mirror. It failed an assertion
  before.

### Not changed

- Drawing on a sheet that was degrafted meanwhile still signals `Sheet ... is not grafted`.
  This is the documented error of `with-sheet-medium`, and a repaint can meet it when the
  sheet goes between the check and the drawing. `disown-while-reading` accepts this error.
- `sheet-adopt-child` and `sheet-disown-child` read the port after they tested that the
  parent is grafted. This matters when two processes take apart the same tree.

### The same pattern outside `Silex/windowing`

From reading, none of these was reproduced, and none was edited. "Event" is code that the
event process runs, or can run. The other places run in the process of a frame, and matter
when another process changes the tree.

| Place | Runs in | What is read |
|---|---|---|
| `Backends/SDL2/port.lisp:81` | Event | The port of the sheet of an event that was made earlier, may be `NIL` in `distribute-event`. The method has the port already |
| `Backends/SDL2/window.lisp:61` | Event | The mirror, without a test, in `set-mirror-geometry` |
| `Backends/SDL2/pointer.lisp:138-139` | Event | The mirror is tested, then the port is read from the sheet. The method has the port already |
| `Backends/SDL2/medium-gl.lisp:120` | Event | The mirror, without a test |
| `Backends/SDL2/medium-gl.lisp:204` | Frame | The mirror of `medium-sheet`, which may be `NIL` |
| `Backends/CLX/input.lisp:189-190` | Event | The graft twice, harmless |
| `Backends/CLX/input.lisp:361` | Frame | The mirror, without a test, in `port-grab-pointer` |
| `Backends/CLX/port.lisp:128` | Frame | The mirror of the parent, without a test |
| `Backends/CLX/window.lisp:168` | Frame | The mirror, without a test, in `shrink-mirror` |
| `Backends/CLX/frame-manager.lisp:118, 125, 141` | Frame | The mirror, without a test |
| `Backends/CLX/clipboard.lisp:146, 249, 314, 324` | Both | The mirror of the sheet of a selection, without a test |
| `Toolkits/CLIM/extended-input/stream-input.lisp:378, 381` | Both | The port of the sheet, then the port of the focus, in `update-sheet-ime-position` |
| `Toolkits/CLIM/input-editor/editing-stream.lisp:922, 926` | Both | The same |
| `Toolkits/CLIM/input-editor/edward.lisp:744, 750` | Both | The same |
| `Toolkits/CLIM/extended-input/pointer-tracking.lisp:92, 294` | Frame | The port, without a test |
| `Toolkits/CLIM/extended-input/pointer-tracking.lisp:326-327` | Frame | The graft, then the chain up to it |
| `Toolkits/CLIM/extended-output/utilities.lisp:57, 69` | Frame | The graft, then the chain up to it |
| `Toolkits/CLIM/extended-output/record-stream.lisp:861` | Frame | The medium, without a test |
| `Toolkits/CLIM/panes/composition.lisp:1694` | Frame | `pane-viewport` twice |
| `Toolkits/CLIM/panes/composition.lisp:1480, 1498, 1703` | Frame | The viewport, then the chain up to it |
| `Toolkits/CLIM/panes/composition.lisp:1504` | Frame | The parent of the viewport, without a test |
| `Toolkits/CLIM/panes/layout-protocol.lisp:498` | Frame | The parent, after `sheet-grafted-p` was tested |
| `Toolkits/CLIM/gadgets/concrete.lisp:1489-1492` | Frame | `sheet-ancestor-p`, then the chain up to the ancestor |
| `Toolkits/CLIM/gadgets/concrete.lisp:1416, 1704, 1755, 1782, 1791` | Frame | The graft, parent or mirrored ancestor, without a test |
| `Toolkits/CLIM/gadgets/menu.lisp:130-131, 176-188, 256, 266, 290, 295` | Frame | The parent, without a test |
| `Toolkits/CLIM/frames/frame-managers.lisp:156, 368` | Frame | The parent of the top-level sheet, without a test, when the frame is disowned |

### Gates

| Command | Commit | Exit | Result |
|---|---|---|---|
| `scripts/test` | `13a23a6a` | 0 | 49 and 3413 checks pass, 87 warnings, baseline 87 |
| `scripts/parity-genera` | `13a23a6a` | 0 | 856 checks pass |
| `scripts/gui-replay-all` | `13a23a6a` | 0 | 59 runs, one known failure: `fault-two-frames scrolled` |
| `scripts/gui-replay-all --backend sdl2` | `13a23a6a` | 0 | 59 runs pass, no known failure |
| `scripts/properties`, seeds 431 to 436 | `4682d43e` | 0 | 1469 of 1472 checks pass, 3 skipped (deep budget only), for each seed |
| `scripts/properties --seed 532` | `4682d43e` | 0 | 1469 of 1472 checks pass, 3 skipped |
| `scripts/properties --planted --seed 431` | `4682d43e` | 0 | 157 of 157 defects caught by their pins |

`4682d43e` changes only tests. An earlier gate on `b00616ec` passed except for seed 434.

## Fourth round: the places outside `Silex/windowing`, and repaints

Master `85d176a1` is merged in as `5002ed64`, and `55fcada3` as `788ad56c`. Commits `ff6cc5f3`, `eceaf376`, `7f99ac80` and `253c82d3`.

### A correction to the list of the third round

- The event loop of SDL2 can serve several ports, and the port that runs it need not be the
  port of the sheet. "The method has the port already" is wrong for
  `Backends/SDL2/port.lisp:81`.
- The three `update-sheet-ime-position` methods run in the process of the frame, because the
  focus is set by `handle-event`. The event process reaches them only through a sheet that
  handles its events immediately.

### SDL2

Each place was given a delay of 3 to 5 ms at the critical point, while another process
closed the window.

| Place | Before | After |
|---|---|---|
| `port.lisp:81`, port of the sheet of an event | 0 errors in 240 events | not changed |
| `window.lisp:61`, mirror gone in `set-mirror-geometry` | 19 errors in 40 rounds, in the event process | 0 |
| Resize, request for a window that was closed meanwhile | 36 in 40, in the event process | 0 |
| The same for show and hide, title, raise | 148, 75, 73 in 40 rounds, in the event process | 0 |
| `pointer.lisp:139`, port of the sheet, from another process | 31 in 40 | 0 in 40 |
| The same from the event process | 0 in 60 | 0 in 60 |
| `medium-gl.lisp:120` | cannot be judged | not changed |

- `port.lisp:81` cannot be reproduced and was left. A window is destroyed by a request that
  the closing process waits for, and the event process does not serve it while it handles an
  event. Only after a lost connection does nobody wait; this was not reproduced.
- The requests are the larger part of the defect. The caller tests the mirror, and the
  request reaches the event process after the window is gone. The error then stopped the
  event process, not the caller. Requests that change a window now do nothing in that case.
- `medium-gl.lisp:120` was left. The OpenGL port reports `Invalid window` on Xvfb without any
  window being closed, so nothing can be shown on it here.

The new replay `sdl2-closed-window` closes the window at the critical reading, without
delays. Its 12 checks fail on `5002ed64` and pass now.

### Focus and repaint

| Property, all cases | Fail before | Fail after |
|---|---|---|
| `sheets.events.disown-while-focusing`, stream pane | 9 of 61 | 0 |
| The same, text gadget | 59 of 61 | 0 |
| The same, editing stream | 2 of 61 | 0 |
| `sheets.events.disown-while-repainting` | 182 of 366 | 0 |
| `sheets.events.disown-while-reading`, no longer accepting the error | 630 of 24400 | 0 |

- The condition `sheet-is-not-grafted` existed without a sheet and was used by the queues.
  It names the sheet now, and `with-sheet-medium` signals it in place of a simple error with
  the same text.
- A repaint ends without an error when the condition names the sheet that is being repainted.
  It is not repeated. An error about another sheet, for example of a `handle-repaint` that
  draws on a sheet that was never grafted, is reported as before;
  `sheets.events.repaint-reports-other-sheets` checks that.
- Drawing outside of a repaint still signals the error.

Planted defects: `sheets.repaints-need-a-grafted-sheet`,
`sheets.repaints-ignore-every-degrafted-sheet` and `sheets.focus-needs-a-grafted-sheet`.

The older planted defect `robust.repaint-restores-a-removed-medium` survived the first gate of
this round. It needs the medium of a sheet that its own `handle-repaint` removed, and such a
repaint now ends silently, so it is no longer a defect that can be seen. It is replaced by
`robust.repaint-uses-the-port-of-a-removed-sheet`, for the same property and pins.

### What applications will notice

- A handler for `simple-error` no longer catches "Sheet ... is not grafted". The condition is
  an `error` of the type `sheet-is-not-grafted`.
- On SDL2 a change to a window that is closed at the same time is ignored.

### Seed 543

`sheets.events.consumers` fails with seed 543 from `c9490306` on, which stopped the focus from
going to a sheet that left its window; its parent passes. The product is right. The model of
the test still expected the focus on the disowned pane. Corrected and pinned in `7f99ac80`.

### The remaining entries of the list

Ending or destroying a running frame from another process sends the frame an event, and its
own process takes the sheets apart. So code that runs in the process of a frame can only race
with a call of `disown-frame`, `sheet-disown-child` or `destroy-port` from another process, or
with `destroy-frame` for a frame whose top level does not run. "Only so" in the table means
this. The error then appears in the process that reads, not in the event process. The table
comes from reading, except where a measurement is named.

| Place | Process | Can it race |
|---|---|---|
| `Backends/SDL2/port.lisp:81` | Event | No, see above |
| `Backends/SDL2/medium-gl.lisp:120` | Frame, or event for a sheet that handles events immediately | Only so |
| `Backends/SDL2/medium-gl.lisp:204` | The one that draws | Only so |
| `Backends/CLX/input.lisp:189-190` | Event | It can, without effect: the values are only compared |
| `Backends/CLX/input.lisp:361`, grab | Frame | Only so |
| `Backends/CLX/port.lisp:128`, realize | The one that adopts | Only so. For a top-level sheet the parent is the graft |
| `Backends/CLX/window.lisp:168`, shrink | The one that calls `shrink-frame` | Yes, if the frame closes meanwhile |
| `Backends/CLX/frame-manager.lisp:118, 125, 141` | The one that adopts the frame | Only so |
| `Backends/CLX/clipboard.lisp:146`, publish | The one that calls | Only so |
| `Backends/CLX/clipboard.lisp:249`, release | The one that calls or closes | Only so. Closing a frame that owns a selection gave no error |
| `Backends/CLX/clipboard.lisp:314`, answer to a request | Event | **Yes.** On CLX a window is closed without waiting for the event process |
| `Backends/CLX/clipboard.lisp:324`, request | The one that calls | Only so. The event process does not call it |
| `Toolkits/CLIM/extended-input/pointer-tracking.lisp:92, 294, 326-327` | Frame | Only so |
| `Toolkits/CLIM/extended-output/utilities.lisp:57, 69` | The one that draws | Only so |
| `Toolkits/CLIM/extended-output/record-stream.lisp:874` | The one that draws | It cannot fail: without a medium the default method calls the body |
| `Toolkits/CLIM/panes/composition.lisp:1480, 1498, 1504, 1694, 1703` | Frame | Only so |
| `Toolkits/CLIM/panes/layout-protocol.lisp:498` | The one that changes the layout | Only so |
| `Toolkits/CLIM/gadgets/concrete.lisp:1416, 1489-1492, 1704, 1755, 1782, 1791` | Frame | Only so |
| `Toolkits/CLIM/gadgets/menu.lisp:130-131, 176-188, 256, 266, 290, 295` | Frame, which also closes its menus | Only so |
| `Toolkits/CLIM/frames/frame-managers.lisp:156, 368` | The one that disowns the frame | Yes, if two processes disown the same frame |

The one entry that the event process can run and that can race is `clipboard.lisp:314`. It was
not reproduced and not edited.

### Gates on `253c82d3`

Run by this worker:

| Gate | Result |
|---|---|
| `scripts/test` | exit 0, 87 warnings, baseline 87 |
| `scripts/parity-genera` | exit 0 |
| `scripts/gui-replay-all` | exit 0, 68 runs |
| `scripts/gui-replay-all --backend sdl2` | exit 0, 68 runs |
| `scripts/properties`, seeds 441, 442, 443 | exit 0, 1489 of 1492 checks passed and 3 skipped, each |

Run by the lead on the same commit, as reported by the lead: seeds 543 and 561 to 564, the
planted defects (167 of 167), `scripts/test`, parity, freetype, and 68 replays on each backend,
all passed.

The six seeds of the done criteria are therefore split between the two. This worker's runs of
seeds 444, 445, 446 and 543 and of all planted suites on this commit were cancelled while they
waited for a slot. Seeds 441 to 446 had passed on `7f99ac80`, before `55fcada3` was merged in.
The planted suite `robust` passed with seed 441, 47 of 47, on the content of `253c82d3` before
it was committed.

## Fifth round: a paste whose sheet is gone (CLX)

Commit `a6368b2b`, on top of `43f361f6`; master was `253c82d3`, already merged.

The table of the fourth round says of `Backends/CLX/clipboard.lisp:314` that it can race when a
window closes. It is reproduced, and it was wider than that. If a pane leaves its window and the
window stays open, every later answer to a paste of that pane fails, without any race. The
entries `:249` and `:324` of that table were read as harmless; `:249` could fail too when the
sheet had gone before the call.

The new replay `clx-paste-closed-sheet` removes the pane or closes the window at a chosen step
of a paste. Each error counts where it happened.

| The sheet goes | Before | After |
|---|---|---|
| Not at all, twice | text | text |
| Pane, before the answer | error in the event process | aborted |
| Pane, when the answer arrives | error in the event process | aborted |
| Pane, while the text is converted | error in the event process | aborted |
| Window, when the answer arrives | error in the event process, the paste never ends | aborted |
| Window, after the request is found | error in the event process, the paste never ends | aborted |
| Window, while the text is converted | error in the event process | aborted |
| Pane, then the paste is cancelled | error | aborted |
| Window, then the paste is cancelled | error in the caller | aborted |
| Pane or window of a copy, which is then released | not reached, the replay hung before | released |

The hang on the old code came at the next copy, after the errors above. Two copies from two
windows without such errors do not hang there. The cause of the hang was not looked into; it
does not occur in the replay now.

### Causes and changes

- The code looked for the window through the sheet each time. A request keeps its window now.
- CLX did not register its requests, so a sheet that went did not cancel them as it does for
  the selections inside the image. It does now, with the failure `:degrafted`.
- The server reports an error if the window is destroyed between finding the request and
  reading the answer. That ends the paste in the same way.
- Releasing a selection uses the connection of the port and does not need a window.
- A request for a paste, and the release of a selection, stayed in the output buffer until
  something else was sent. Seen in an experiment: a paste stayed unanswered for 3 seconds and
  was answered after a flush. Both are sent at once now.

### Read and left

- Publishing (`port-publish-selection`) needs the window of its sheet. For a sheet without one
  it still signals an error, in the process that calls it.
- A copy from a pane that is removed later stays available while its window is open. The
  selections inside the image are released in that case. Applications may rely on either, so
  this is not changed.

### What applications will notice

A paste whose sheet goes ends with a `selection-abort-event` with the failure `:degrafted`.
`request-selection` then returns no value, or signals `selection-request-error` with `:errorp`.

### Gates

Run by this worker on `a6368b2b`, before master `a8aba901` was merged in as `53c4fb25`:

| Gate | Result |
|---|---|
| `scripts/test` | exit 0, 87 warnings, baseline 87 |
| `scripts/properties`, seeds 451 and 452 | exit 0, 1489 of 1492 checks passed and 3 skipped, each |
| Planted suite `sheets`, seed 451 | 19 of 19 |
| Planted suite `robust`, seed 451 | 47 of 47 |
| `clx-paste-closed-sheet` alone, CLX and SDL2 | exit 0, run before the commit on the same content; SDL2 skips the case |

This worker did not run the set of CLX replays on `a6368b2b`, and ran nothing on `53c4fb25`.
The full gate on the merge is the lead's.

## Sixth round: input editing ends with its body, as on Genera

### Causes and changes

| Defect | Cause | Change |
|---|---|---|
| `with-input-editing` swallowed the rest of the line | It waited for the activation after its body | `accept` waits instead (`accept-1`), and so do the editors of dialog fields, whose body only waits (`edit-until-activated`) |
| `accept` of a type that reads nothing ran for ever when a line was typed | An object without text was put into the buffer. After the next rescan it lay in front of the scan pointer and asked for another rescan, which put in one more | Nothing is made sensitive when nothing was read |
| Return while a dialog opened ended its first display with an error (`98e6551b`, alone) | The `accept` of a field wanted to discard the key, and the stream of a dialog has no method for it | `accept-reads-input-p` is false for a dialog, and the key stays for it. The error also hit any `standard-encapsulating-stream` when an empty line followed |
| A replay could wait for ever for a picture | `import` does not return when its window has gone | A picture has a limit of 60 s, then the replay fails with a message |

Genera, measured: a field of a dialog reads nothing. Text typed ahead and a waiting Return are
still there after its `accept`, in order. When the dialog has been left, nothing is left in
the window. The fork was not compared in that last point.

The body of `input.editor.activated-buffer-matches-model` ended at the first activation gesture
it read, and a line break in the buffer is one. The wait had hidden that the rest was never
read. The body now ends when the stream is activated; the comparison is unchanged.

### Tests

| Test | Checks |
|---|---|
| `input.editor.early-return-leaves-input` | Up to four editors, side by side or nested, read less than was typed: the next reader gets the rest in order, and no body runs for ever |
| `input.editor.accept-waits-for-activation` | `accept` of a form, expression, symbol, integer and string does not return before Return |
| `input.editor.accept-without-reading-ends` | `accept` of a type that reads nothing ends |
| `listener-needs-return` (replay) | The Listener does not run a form at its closing parenthesis |
| `app-two-prompts` (replay) | The prompts of the example stay open until Return |

Each of the three properties has pins and a planted defect that it catches.

### Checks

- Input suite 99 of 99 (seed 463), all 31 of its planted defects caught.
- On CLX and SDL2: `listener-needs-return`, `app-two-prompts`, `app-dialog-cancel`,
  `app-emptied-field`, `app-sequence-default` and `app-text-field`.
- `import` on a missing window: without a limit still waiting after 8 s, with a limit of 4 s
  ended after 4 s. The message of the driver itself was not seen in a replay.
- The crash fix: `robust` 230 of 230 (seed 471), trial 622, and five dialog replays on both
  backends. On the old sources its two properties fail with the error.
- Not run here: `scripts/test`, parity, the other suites and replays.

### Open differences from Genera

- Two `accept`s in one editor, `1 2` with Space as delimiter: Genera returns both, the fork
  waits after the first.
- The type `form` had no option `:auto-activate`; the eleventh round adds it.
- `accept` of a type that reads nothing returns at once on Genera. The fork waits for Return.

`Documentation/Notes/input-editing.org` still describes the wait as it was decided upstream.

## Seventh round: reports about inner windows

`%configure-inner-sheet` changed a sheet by the difference from the last known geometry, so
that a series of old reports would cancel out. But a request of the port changes the known
geometry too. An old report about an outer window put the outer sheet back for a moment, the
port then asked for a new geometry of the window inside it, and the differences no longer
canceled out: the inner sheet stayed 38 wide instead of 40.

A mirrored sheet that is not a top-level sheet now remembers the geometries that were
requested and not reported yet.

| Report | What happens |
|---|---|
| Answers a request, and a later one is still open | Nothing. The answer to the latest one follows |
| Answers the latest request | The sheet changes by the difference. That is zero unless somebody else changed the window |
| Answers no request | Somebody else changed the window. The sheet changes by the difference |

At most 32 requests are remembered, because a server that reports nothing about inner windows
never answers. CLX is one: its event mask leaves these reports out. SDL2 has no inner windows.
So no user sees a difference today, and only the scripted port has exercised this code.

- `threads.sheets.reports-keep-inner-windows` was a known failure and is a normal case. The
  thread suite no longer takes over what the defect did (`threads-accept-reports`).
- New: `sheets.events.sheet-follows-its-window`. The program and somebody else change a window
  in any order while reports arrive late. In the end the sheet is where its window is.

## Eighth round: the highlight of a dragged presentation

`drag-outline` failed now and then on SDL2 with 196 pixels left after the drag: the highlight of
the source. Nothing removed it when the drag began. The drag loop asks where the pointer is; if
that is still over the source, the source counts as a possible destination, and its highlight
goes when the pointer leaves it. If the pointer had moved on before, the highlight stayed until
the next motion after the drag.

`invoke-drag-and-drop` removes it at its start now, in the frame of the window (`06224041`).
After a drag the frame also highlights the source again when the pointer comes back; before, it
still took it for highlighted.

- `robust.null.drag-unhighlights-its-source` lets the tester of the translator move the pointer
  on, between highlighting and drag. On `ecf4fbdd` it fails each time. It also covers a source
  that is redisplayed or erased, a way back over the source, and `(abort)`.
- `robust.null.drag-belongs-to-the-frame-of-its-window` covers a window whose frame is not
  `*application-frame*`.
- `drag-outline` passed 10 of 10 on SDL2 and 3 of 3 on CLX.
- Not tested: C-c as a key during a drag. Not known: why some builds hit the race more often.

## Ninth round: the position of the pointer

`pointer-position` gave the position on the screen. Measured on Genera, with a pane whose native
offset is 3,3 and the pointer at 40,30 in it:

| Call | Genera |
|---|---|
| `pointer-position` | 40 30 |
| `pointer-native-position` | 43 33 |
| `stream-pointer-position` of the pane | 40 30 |
| `(setf pointer-position)` or `pointer-set-position` to 60 50, then `pointer-position` | 60 50 |
| the same, then `pointer-native-position` | 63 53 |

- `pointer-position` and its setters now count in the sheet under the pointer (`pointer-sheet`).
  If there is none, or it is not grafted, they count on the graft.
- **Applications** that need the position on the graft call `sheet-pointer-position` with the
  graft. No application, example or extension in this repository used the old meaning.
- A backend implements `clim-backend:pointer-screen-position` and its setter instead, in the
  native coordinates of the graft. **A backend outside this repository has to rename its methods.**
- The transformation of the graft is applied in one place. CLX applied it twice for positions in
  a sheet, SDL2 left it out in `pointer-position`. It is the identity for every graft today, so
  this was not visible.
- `drag-output-record` and the placing of windows near the pointer ask for the graft.

Tests: `sheets.events.pointer-position` with a pin and a planted defect,
`ledger.pointer-native-position` extended, and the replay `sdl2-pointer-position` compares both
positions on a real server. In the new replay `program-moves-pointer` the program sets the
position inside `tracking-pointer` and inside `drag-output-record`; the pointer arrives at the
right place of the pane, and the record moves with it, on CLX and SDL2.

With the pointer on another screen (CLX) there is no position: see the tenth round.

## Tenth round: a pointer on another screen, and several ACCEPTs in one editor

### A pointer on another screen

A backend may return no position, as CLX does with the pointer on another X screen.
`pointer-position` signalled an error then. Now `pointer-position`, `pointer-native-position` and
`sheet-pointer-position` return `nil`, and `synthesize-pointer-motion-event` makes no event. A
dialog field whose reader waits is woken by a motion event outside its sheet.

Not changed: `drag-output-record`, and menus and frames that are placed near the pointer, still
expect a position.

Tests: `sheets.tracking.pointer-elsewhere` with a pin and a planted defect. No replay uses two X
screens. Suite `sheets` 122 of 122, its planted defects 23 of 23, `robust` 239 of 239 (seed 511).

### Several ACCEPTs in one `with-input-editing`

Each ACCEPT ate the gesture that ended it. On Genera only the outermost one does; an ACCEPT inside
an input editor leaves it to the next reader. Two integers in one editor, the first with Space as
its delimiter, the second with default 7 where one is named; `⏎` is Return:

| Input | Genera, and now here | Before |
|---|---|---|
| `1 2⏎` | 1 2 | 1 2 |
| `1⏎`, default | 1 7 | waited |
| `1 ⏎`, default | 1 7 | 1 7 |
| `⏎`, defaults 7 and 8 | 7 8 | waited |
| `1 2⏎`, both with Space as delimiter | waits: the second one sees the Space | 1 2 |
| `1 2`, two rubouts, `3 4⏎` | 13 4 | 13 4 |
| `1 2⏎`, the application reads one gesture between them | 1, Space, 2 | waited |
| `ab cd⏎`, strings | `"ab"` `" cd"` | `"ab"` `"cd"` |

- **Applications** that read several arguments with one delimiter have to read the delimiter
  between them themselves.
- The blank stays in the buffer. When the user erases it, the whole body runs again.
- A number reader and an `or` type take blanks alone for empty input: the default, or an error
  without one.
- `accept` skips one blank that the last ACCEPT left before it calls the accept method of the
  type, unless the type is `string` or an `or` with `string`, or the blank is a delimiter of its
  own. See the next table.
- A presentation that was clicked on ends only its own ACCEPT.

The second type after an integer and a blank, measured on Genera:

| Second type | Genera | Here |
|---|---|---|
| `integer`, `and`, `symbol`, `keyword`, `form`, `pathname`, `sequence` | skip the blank | the same |
| `string`, `(or integer string)` | `" ab"` | the same |
| `boolean`, `(or integer boolean)` with a default, blank only | the default | the same |
| `boolean` | "Attempting to complete the null string" | the object |
| `member`, `subset`, `(or integer boolean)`, `(or (member ...) integer)` | no answer in 25 s | the object |
| `character` | the blank; the character stays in the input | the character |
| a type of an application that calls `read-token` | `" ab"` | `"ab"` |
| a type of an application that calls `complete-input` | not measured | `"ab"` |

The rows from `boolean` on are deliberate. There Genera leaves the blank to each accept method, and its
own completion types fail on it. These inputs worked here before this change; without the skip a
pathname became ` foo` and `character` did not end.

Empty input and a default, here now as on Genera:

- `(or integer string)` gives its default after Return and after a blank, `(or string integer)`
  gives `""`: the first type decides.
- `member` and `boolean` as the first of two take their default when only the blank is typed.
  They waited before. `pathname` puts its default into the buffer.

Differences from Genera that remain:

- `expression`, `form` and `keyword` with a default waited on empty input; the eleventh round
  changes it.
- `string` with a default gives the default for empty input. Genera gives `""`.
- `1⏎2⏎` without a default gives 1 2 here, after an error for the empty second number. Genera
  still waited.
- `stream-input-buffer` does not show prompts and `input-editor-format` text. Genera has a noise
  string there. Text of the application stands before the blank here, after it on Genera.

Tests: `input.editor.accepts-share-an-editor`, `input.editor.accept-leaves-its-delimiter` and
`input.editor.accept-skips-the-delimiter-before-it`, with 8 pins and 3 planted defects.
`input.editor.types-share-an-editor` reads 17 types alone, first and second, with and without a
default.
`commands.parser.keyword-arguments-as-typed` covers keyword arguments typed in full and
completed, a value left out, two in a row, Return after the name, and one erased, alone and before
another ACCEPT; the replay `app-listener-keywords` does so in the Listener. Suite
`input` 114 of 114, its planted defects 36 of 36 (seed 521). Replays on CLX and SDL2, all passed:
`listener-needs-return`, `app-listener-function`, `app-listener-sort`, `app-wrapped-command`,
`app-two-prompts`, `app-dialog-cancel`, `app-emptied-field`, `app-sequence-default`,
`app-text-field`, `command-output-visible`.

## Eleventh round: `:auto-activate`, and defaults of types that `read` parses

### `:auto-activate`

`expression`, `form` and `command-or-form` have the option `:auto-activate`, off by default. With it
an object ends the ACCEPT as soon as it is complete, without Return:

    (accept '((form) :auto-activate t))

As measured on Genera:

- A list, a string, a quoted list, `#(1 2)` and a backquoted list end with their last character.
- A symbol, a keyword, a number, a character, `'ab` and `#'car` can go on. They end at the next
  space or at Return.
- A list inside a list and a parenthesis inside a string end nothing.
- With `:preserve-whitespace nil` the blank after the object is read too.

The Listener does not use the option; a form there still needs Return.

Different from Genera, on purpose:

- Only a blank is eaten after the object. Genera also swallows another character: of `(a)(b)` it
  leaves `b)`, here `(b)` is left.
- `|a b|` ends at the next space, as other symbols do. On Genera it ends at once.
- Comments are read as `read` does. Genera reports that the input is not complete.
- `ab(c)` waits for Return. Genera gave no answer.

Tests: `input.editor.auto-activate-ends-with-the-object` and
`input.editor.auto-activate-leaves-what-follows`, with 5 pins and 2 planted defects.
The replay `app-auto-activate` types an object and then nothing for a second: a list and a string
have returned by then, a symbol only after its space.

The blank after the object is eaten only if it is already there when the ACCEPT returns. One that is
typed later goes to the next reader.

### Defaults of `expression`, `form`, `keyword` and `symbol`

These types ignored their default: with nothing typed, or only blanks, Return did nothing. Now the
ACCEPT returns the default, as on Genera, where it was measured for the type alone and as the first
and the second of two ACCEPTs, after Return and after a blank. The blank between two ACCEPTs stays.

What applications will notice: Return on empty input ends such an ACCEPT if it has a default.
Without a default it waits as before.

`command-or-form` is left as it was: with a default it waits on empty input, so Return on an empty
line of the Listener does nothing. Genera's `command-or-form` returns the default there (measured
with ACCEPT, not in Genera's Listener).

Tests: 12 pins of `input.editor.types-share-an-editor`, the planted defect
`input.lisp-types-ignore-their-default`, and the replay `listener-empty-line`.

## Twelfth round: which translator wins

### Translators that tie completely

Two translators can agree in priority, `from-type` and command table. Which of them came first was
left to an unstable sort over a hash table, so it could change when an unrelated translator was
added. Now the order is that of Genera (measured) and Franz (source):

1. the translators of the command table itself, then those of the inherited tables in their order;
2. within a table, the one defined first. One that is defined again keeps its place.

The body of the winning translator was compared before and after, for 36 objects in 12 contexts and
all command tables of 15 systems. No combination lost its translator. These change:

- Listener, Clouseau and the ESA example, where an `expression` is wanted: `X-to-expression` instead
  of `X-to-form`. In the Listener a list clicked there was quoted, now it is returned as it is.
- Listener, context `t`: the symbol `integer` gives the class instead of the class name with the
  right button; with the left one this holds for the inherited tables `lisp-dev-commands` and
  `show-commands` alone.
- `lisp-commands` of the Listener: a class name runs Show Class Documentation instead of Show Class
  Subclasses or Show Class Generic Functions.

The menu of a right click has the same order, so its entries can change places. In
`Examples/two-prompts.lisp` it was Act Grid, Act Clear, Act New Prompt, and is now Act New Prompt,
Act Clear, Act Grid, as they are defined. The replay `app-two-prompts` took the third entry; now it
finds Act New Prompt by the command, and passes with either order on CLX and SDL2.

Tests: `presentations.translators.ties` checks the lookup and the menu, with 3 pins and the planted
defect `presentations.redefined-translator-goes-last`.

### The identity has the priority 0

`default-translator`, the identity, had the priority 100. No translator of an application could come
before it without an even higher one. On Genera (measured) and in Franz (source) it has the
priority 0, so a translator for a more specific type wins. The same holds here now.

What applications will notice: a translator with `:gesture :select` that also fits where the object
itself fits now runs on a left click. To keep the identity first, give the translator a tester.
Genera's macro rejects negative priorities. This also holds for a value that a dialog or a list pane returns by
`throw-object-ptype`, which stands for a click.

In the Listener, where anything is wanted (`(accept t)`):

| Clicked | Result |
|---|---|
| a class | its class name |
| a class name | runs Show Class Documentation, the first of five that tie |
| a symbol that names a class | the class |
| a package | becomes the current package |
| a memory figure | runs its Room translator |
| an expression, a form or a symbol that names a function | the same object, as a function name |

Where a symbol is wanted, one that names a class comes back with the type `class-name`.

The translators to `expression` and `form` that McCLIM defines for symbols, numbers, strings and so
on have no counterpart on Genera. They now have testers: they apply only where the identity does
not, and nothing is quoted where an expression will do.

Different from Genera, on purpose: a presented expression `car` that is clicked on for an
`expression`, or for anything, stays `car`. Genera's `expression-to-form` gives `(quote car)` there
(measured). The object clicked on is itself of the type asked for, and typing `car` gives `car` too.
To follow Genera, remove the tester of `expression-to-form`.

The selection translators of the demo `selections-test` were in `global-command-table` and so
applied everywhere: a number clicked on for a string became one. They are in the table of the demo
now. These are the only combinations, 214 of 148,176, that lost their translator.

A right click: the order of the translators for it has not changed, and `presentation-menu` keeps
its priority, as in Franz.

Tests: `presentations.translators.identity`, with 4 pins and 2 planted defects, and the replays
`listener-right-click`, `fig-right-click` and `selections-demo`, which pass before and after the
change on CLX and SDL2.

### Nested input contexts

Needs the identity at the priority 0: with 100, the identity of an outer context would win over the
translators of the inner one.

While input contexts are nested, for example an argument inside a command, a click used to take the
innermost context that had any translator. Now, as on Genera (measured) and in Franz (source):

1. The smallest presentation at the point that matches any of the contexts wins, in the innermost
   context that it matches.
2. For presentations with the same box, a translator with a higher priority wins, in any context. At
   the same priority the inner context keeps the click.
3. For one presentation in one context only the first translator that applies counts. Its order is
   that of `find-presentation-translators`.

This departs from the specification (23.7), which searches the innermost context first and counts a
priority only within one context.

Measured on Genera CLIM 72, with a small `tp-place` inside a large `tp-animal`:

| Contexts, innermost first | Click | Priorities | Wins |
|---|---|---|---|
| `tp-animal` | on the small one | the same | the large one |
| `tp-animal`, `tp-place` | on the small one | the same | the small one |
| `tp-animal`, `tp-place` | beside the small one | the same | the large one |
| `tp-animal`, `tp-place` | on the small one | small 1, large 10 | the small one |
| `tp-place`, `tp-animal` | on the small one | small 1, large 10 | the small one |

The size comes before the priority. It makes no difference whether the small presentation is a part
of the large one or only drawn over it.

Not measured: two boxes of the same size that are not the same box. Here the one that matches the
innermost context wins.

`with-null-input-context` still separates contexts: nothing outside it is searched.

`find-presentation-match` does the search for a click and for highlighting. The pointer documentation
applies the same rules for each button. A click runs the translator that was found for the
highlighted presentation, not for one inside it. The output history is walked once for each search,
not once for each context, and an outer context runs testers only if one of its translators has a
higher priority than the choice so far.

Every pair of 18 contexts was compared, for 47 objects, both buttons and the 177 command tables of 15
systems: 5,390,712 cases. No click lost its translator. These left clicks change by the priority, no
right click does. In each, a command of the outer context (`command` or `t`) runs, where the inner context got
the object before:

| Application | Clicked | Wanted in the inner context | Now |
|---|---|---|---|
| Listener | a pathname that exists | `pathname`, `form` or `expression` | Show Directory, or for a Lisp file Compile and Load |
| Listener | the package in the status line | `package` | Choose Package |
| Clouseau | a place that holds a boolean | `place` | sets it to false |
| Clouseau | a sequence range | a sequence range | adjusts the range |

In the Listener itself none of them was seen. While it reads an argument of a command, the null
context is in between. Inside a form that is typed halfway, a click only moves the cursor, before and
after the change, although the pointer documentation names Show Directory there. An application that
asks for such an object while a command context is open around it can keep the click with
`:override t` in `with-input-context`.

Time to find the presentation under the pointer, for the command table of the Listener and 4000
presentations, before and after in microseconds, the lower of two runs:

| Contexts | Over | Before | After |
|---|---|---|---|
| `command` | an integer | 12.0 | 9.0 |
| `expression`, `command` | an integer | 23.3 | 5.3 |
| five contexts | an integer | 28.7 | 11.7 |
| five contexts | an empty area | 23.3 | 20.0 |
| `pathname`, `command`, `t` | a pathname | 29.0 | 40.3 |

Of 20 cases only the last one takes longer. The translator of the outer context wins there, and its
tester looks for the file. The pointer documentation takes as long as before or less, within 3
microseconds.

The size rule came later (measured against `52f00a25`). It changes a click only where a small
presentation matches an outer context alone, inside a larger one that matches the inner context.
Every pair of 47 objects was compared in every pair of 18 contexts, for both buttons and the 177
command tables. 182 kinds of click on a small presentation can change (button, type, outer context and
translator), most of them with types that no application puts inside each other:

- 14 are left clicks with `command` as the outer context. A small command, command name, class name,
  package, pathname, integer, form or expression, or one of Clouseau's places and ranges, now runs its
  command where the larger object around it was wanted.
- 17 are right clicks, with `t`, `expression`, `symbol`, `class` or `class-name` as the outer context.
- The other 151 are left clicks that return the small object to the outer context.

No click loses its translator, because the larger presentation is still found where the small one
matches nothing.

In real applications no difference was seen. With both rules side by side in each search, 14
replays on CLX (Listener, clim-fig, Clouseau, Scigraph, address book, dialogs, demos) and the three
runs of `fuzz-examples` never chose differently. A pair of presentations made to differ was reported.

Time per search, 20 cases as above, the lowest of three runs: from 1.6 microseconds slower to 9
faster. The pointer documentation takes up to 6 microseconds longer (48 to 54), in most cases less
than 3.

Tests: `presentations.translators.nested-contexts` compares the click, what it runs, the highlighted
presentation and the pointer documentation with a search of all pairs; 10 pins and 4 planted defects.
The replay `listener-pathname-argument` clicks on a pathname as the argument of a command, and then
at the empty prompt, where Show Directory runs. It originally paused between moving and pressing on
SDL2. The replay no longer needs that pause; see below.

## SDL2: the keyboard after a menu

In a replay on SDL2, letters typed after a menu has closed are lost, though Return and clicks still
arrive. The backend is not changed, because this needs a server without a window manager. The Listener
was run on the state before the priority change: right click on a class name, Escape, a click beside
the menu, `4242`, Return.

| Window manager | Focus in X after the menu | Letters |
|---|---|---|
| none, as in the replays | no window | lost |
| twm 1.0.13.1 | the Listener | arrive |
| openbox 3.6.1 | the Listener | arrive |

SDL gives the menu's window the keyboard focus. When the window is hidden, SDL does not give the focus
back; a window manager does. The text input of SDL stays on all the time, and starting it again
changes nothing. `SDL_SetWindowInputFocus` reported success and changed nothing without a window
manager; setting the focus in X brought the letters back.

A replay that types after a menu sets the focus itself with `(xd "windowfocus" *win*)`, as
`app-two-prompts` does.

On Wayland the letters arrive. The same steps were run once on `151f5f0a` in sway 1.12, headless,
without XWayland, in a private `/tmp` and runtime directory; SDL reported the driver `wayland`. The
input came from a virtual pointer and keyboard of the compositor.

| The menu is closed by | Focus in sway afterwards | Letters |
|---|---|---|
| a click beside it, on the Listener | the Listener | arrive |
| a click on Show Class Superclasses | the Listener | arrive |

In the second run nothing clicks on the Listener, so sway gives the focus back by itself. Escape alone
left the menu open and focused in all four runs, and in a run that never closed the menu the letters
did not reach the Listener. The section "A key and its character are one gesture" mends that. Sway put
the menu in the middle of the Listener, not at the pointer.

Not tried: another compositor than sway, tiled windows (the configuration made all windows float), a
library of SDL2 itself (the one here is sdl2-compat 2.32.74 on SDL3), and other windows than a menu
(a dialog, a second frame, an iconified frame).

## Button state belongs to the pointer event

On SDL2 a move immediately followed by a press could select text in the input editor instead of
supplying a pathname argument. On the old code, the gesture matcher logged button mask 1 for the
move and the Listener ran Show Directory instead of Take Path. With the fix the same trace showed
no motion with a button held: Take Path received the pathname, and only the next click at the
empty prompt ran Show Directory. The replay without the extra pause passed on both SDL2 and CLX.

CLX takes coordinates, modifiers and held buttons from the X event. Motion compression retains
the last motion itself, including its state. SDL2 takes the mask from a motion and tracks button
transitions for events without a mask, including window crossings. Program-created events that
omit `:button-state` report zero rather than querying a live device; synthesizing a motion samples
the pointer when creating it. Code asking the pointer itself still gets the current state.

Gesture matching and translator selection read the event mask. `tracking-pointer` passes the
event to handlers; `dragging-output` and menus that select on release use the release event.
Scroll bars and sliders track presses and releases themselves and use the event coordinates.
None needs a later button press to change the meaning of an earlier motion.

`sheets.events.button-state` compares immediate and batched delivery and checks the retained
motions. The sheets suite passed 126 checks; pins caught all 24 planted defects, including a
switch back to querying the pointer. The two replay batches passed 31 backend runs; `scripts/test`
passed with 87 warnings (baseline 87).

## A key and its character are one gesture

Escape closed a menu on CLX but not on SDL2. CLX reports Escape without a character, SDL2 with
`#\Escape`, and a stream reads an unmodified key as its character. A gesture defined with `:escape`
matched only the first, one defined with `#\Escape` only the second.

`gesture-key-name-designator` already gave Return, Newline, Linefeed, Tab, Backspace, Page and Rubout
their characters when a gesture was defined. It now knows Escape, Space and Delete (the character of
Rubout) too, and the matcher applies it to the gesture and to the event. Modifiers count as before.
What a stream reads and what an editor inserts are not touched.

Replays on `feb22579` without and with the change:

| Replay | CLX before | SDL2 before | Both after |
|---|---|---|---|
| `menu-closed-by-key`: Escape and C-c, then a number typed in the Listener | passes | Escape does not close the menu | passes |
| `escape-prefix`: Escape x in the ESA example, as M-x | nothing happens | passes | passes |
| `listener-delete-key`: Delete in the middle of a number | passes | nothing is deleted | passes |

The last two count: each key acts once, also where it worked before.

`:unique` only replaces the entries of the same gesture name, so no definition is lost. A comparison of
the old and the new matcher over 119 gesture names and the keystrokes of 201 command tables, each
special key with 8 modifier states, with and without a character, showed no gesture that stopped
matching. New for keys as the backends send them:

- Escape with a character: `menu-choose-exit` and `:menu-exit`.
- Escape without a character: the prefix tables of Drei and ESA.
- Delete without a character: `:delete`, the delete commands of the input editor and of Drei.

### Keys in a menu

| In `menu-choose` | CLIM 72.0 on Genera | Fork |
|---|---|---|
| Abort (here C-c) | the command is aborted, `menu-choose` does not return | NIL |
| Escape | nothing | NIL |
| a letter, Return | nothing | nothing |
| a click beside the menu | nothing, the menu stays | NIL |

Franz reads as Genera for Abort: only the command loop handles the condition.

Divergence on purpose: C-c gives NIL. The specification says that a single value, NIL, is returned if
the user aborts out of the menu, and a program written for that works. On Genera the abort also hung in
"Sheet Lock" until a click elsewhere when the menu covered the frame. Escape and the click beside the
menu are additions of McCLIM.

The arrow keys, Return and Space work in the menu bar; `menu-choose` has none of them. C-c does not
close a menu of the menu bar, and C-g is the abort gesture only in ESA programs.

`input.gestures.a-key-and-its-character-are-one` covers all these keys, both ways to write the gesture
and four forms of the event; it has 2 planted defects, one of them a matcher that compares as before.
`robust.null.closed-menu-leaves-nothing` closes `menu-choose`, the menu of a presentation and one of the
menu bar by key and checks windows, grab, pointer cursors and the state of the frame; it has 1.

Run on `feb22579` with the change:

- `scripts/test`: PASS, 87 warnings, as in the baseline.
- Property suites: input 170 checks, commands 62, presentations 132, robust 244, all pass.
- Planted defects of input: 50 of 50 caught by their pins and by random trials. Of robust: 51 of 51 by
  their pins, 48 by random trials; `menu-bar-answers-open-menus`, `menu-bar-answers-other-frames` and
  `refused-text-becomes-a-value` were missed at random.
- 16 older replays that use menus, keys and text fields, on CLX and SDL2: all pass.

## A gadget that calls back while it is made

A pane of type `:accept-values` with `:display-time :command-loop` failed when it was displayed again:
"The assertion (ZEROP (OUTPUT-RECORD-COUNT RECORD)) failed". Text fields and text editors called their
value-changed callback for the initial value. In a dialog this callback changes the query and
redisplays its record, here while the body of that record was still running. The body then found a
child in its record. Neither the identifiers nor the number of rows matter: one string field was
enough, displayed twice, with a symbol or a list as identifier. Integer fields use no such gadget and
worked. A field without a default took the same way, because its body stores the first value itself.

- A new text field or editor sets its value without the callback. CLIM 72.0 on Genera calls none when
  a text field, text editor, toggle button or slider is made, and for a new value only with
  `:invoke-callback t`. The specification calls `:value` the initial value.
- While the body of a field runs, a changed value is only stored in its query. So a callback of an
  application that sets a value there does no harm either.

Of the 8 places in the tree that make a text gadget with such a callback, only
`Examples/text-size-test.lisp` relied on the call. It now gives its state the text itself. A program
outside the tree that does the same no longer gets the call.

`layout.gadget.creation-calls-no-callback` covers ten gadgets with an initial value.
`layout.dialog.fields-are-displayed-again` displays fields of 6 types with 4 types of identifiers, with
and without a default and with a changing number of rows, and `layout.dialog.fields-keep-their-records`
checks that equal identifiers find the same record. Three planted defects belong to them. The replay
`fields-shown-again` does the same on both backends.

Run on the branch with `next` at `4ec08740`: `scripts/test` PASS with 87 warnings as in the baseline; the
suites layout (132 checks), input (170), redisplay (66) and robust (244) pass; 21 of 21 planted defects of
layout are caught by their pins and by random trials. On CLX and SDL2 the replays `fields-shown-again`,
`app-text-field`, `app-emptied-field`, `app-dialog-cancel`, `text-field-newline` and `app-editor-overlap`
pass. `fields-shown-again` fails on `feb22579` with the assertion above, on both backends.
`Examples/text-size-test.lisp` was started once by hand on both and shows its text.

## A press beside an open menu

With `menu-choose` open, a click on a stream of the calling frame closed the menu, but a click on a
gadget did not. The gadget handled the click, a text editor also took the keyboard, and then neither
Escape nor C-c reached the menu. This was the same on CLX and SDL2. The click closed the menu only
as a click on a blank area, which exists only in streams.

Now a press on any sheet of the calling frame closes the menu with NIL. The press and its release do
not reach the sheet, and the keyboard focus returns to where it was before the menu. This holds for
the menus of presentations too, which use `menu-choose`. Windows of other frames work as before. The
menu bar has its own rule for its own menus.

Divergence on purpose: on Genera a click beside a menu does nothing and the menu stays.

The replay `press-beside-menu` presses a text editor, a push button, an inactive button, a scroll bar
and a stream with the menu open, and then types into the field that had the focus.
`robust.null.press-beside-menu-only-closes-it` presses six kinds of panes with each button, also
inactive gadgets, and checks that a later click works as usual.
`robust.null.menu-returns-the-chosen-item` chooses entries in the menu itself. The panes of a menu have
the calling frame as their frame too, so a press is compared by window, not by frame. Together they have
4 planted defects.

Run with `next` at `8b2e4924`: `scripts/test` PASS with 87 warnings as in the baseline; the suites robust
(250 checks), input (170) and presentations (132) pass; 55 of 55 planted defects of robust are caught by
their pins, 52 by random trials (missed: `menu-bar-answers-open-menus`, `menu-bar-answers-other-frames`,
`refused-text-becomes-a-value`). On CLX and SDL2 `press-beside-menu` passes with the change and fails
without it, and 8 older replays with menus pass. That a window of another frame stays usable while a menu
is open was read in the code, not run.

## Names of keys

`Silex/windowing/standard-keys.lisp` lists the names of keys that all backends must use. Neither CLX nor
SDL2 kept to it, so a gesture on such a key worked on one backend and not on the other. Both now send
these names, and the list has the keypad, Print and Pause too.

### Behaviour changes that applications will notice

`keyboard-event-key-name` gives other names:

| Key | CLX, before | SDL2, before | Both, now |
|---|---|---|---|
| Page Up, Page Down | `:prior`, `:next` | `:page-up`, `:page-down` | `:page-up`, `:page-down` |
| Shift, Control, Alt, Super alone | `:shift-left`, `:control-left`, `:alt-left`, `:super-left` | `:lshift`, `:lctrl`, `:lalt`, `\|Left GUI\|` | `:lshift`, `:lctrl`, `:lalt`, `:lsuper`; `r` for the right ones |
| Shift+Tab | `:iso-left-tab` without a modifier | `:tab` with Shift | `:tab` with Shift |
| Escape | `:escape` | `:esc` | `:escape` |
| F1 to F12, Menu, Print, Pause | `:f1`, `:menu`, `:print`, `:pause` | `F1`, `\|Menu\|`, `\|PrintScreen\|`, `\|Pause\|` in the current package | as CLX before |
| Keypad 7 with Num Lock | `:kp-home`, no character | `\|Keypad 7\|`, no character | `:kp-7` and `#\7` |
| Keypad 7 without Num Lock | `:kp-home` | `\|Keypad 7\|` | `:kp-home` |
| Keypad 9 and 3 without Num Lock | `:kp-prior`, `:kp-next` | `\|Keypad 9\|`, `\|Keypad 3\|` | `:kp-page-up`, `:kp-page-down` |
| Keypad Enter | `:kp-enter`, no character | `\|Keypad Enter\|`, no character | `:kp-enter` and `#\Return` |
| Keypad + - * / = | `:kp-add` and so on, no character | `\|Keypad +\|` and so on, no character | `:kp-add` and so on, with the character |
| Delete | `:delete` and `#\Rubout` | `:delete`, no character | `:delete` and `#\Rubout` |
| Keys without a standard name | `nil` | a symbol in the current package | a keyword |

- Gestures and keystrokes of command tables may use the old names of CLX, `:esc` and `:rubout`. A gesture
  gives back the standard name. Two keystrokes that differ only so are the same one in a command table.
- With Shift the keypad does the opposite of what Num Lock says, as in other X programs.
- Without Num Lock a key of the keypad also matches gestures on the key that does the same: `:kp-home`
  matches `:home`. `:home` does not match a gesture on `:kp-home`.
- A program that compares `keyboard-event-key-name` itself with an old name has to change. In this tree
  there was none; ESA already compared with `:lshift` and the like, which CLX never sent.

### Differences that stay

- On SDL2 a character without Control or Meta arrives as text input, not as a key event.
- The right Super key is also Hyper on SDL2.

### What was run

- `key-names` on CLX and SDL2: passes; without the change 31 keys have a wrong event on CLX and 49 on
  SDL2, in the same table. The replay then types on the keypad and pages in Drei; without the change it
  stops before that.
- On SDL2 gestures on F1 to F12 matched before too, because names of keys are compared as text.
- With `next` at `4ef4be04`: `scripts/test` PASS with 87 warnings as in the baseline, the suites input
  (175 checks), commands (62) and robust (250), all 53 planted defects of input by pins and at random, and
  7 older replays that use the keyboard on both backends.

## Foreground, background and text style of a frame

`:foreground`, `:background` and `:text-style` are options of `make-application-frame` now, as in
Franz CLIM, with the readers and setters `frame-foreground`, `frame-background` and
`frame-text-style`, exported from CLIM. A pane takes each of them from its own options, then from its
frame, then from the default of its class. A setter shows at once, also in panes that the current layout
does not show. Buttons, labels, scroll bars, the menu bar, the pointer documentation, menus and dialogs
of the frame follow.

- A `:default-initargs` of a class in a program counts as an option of the pane, as in Franz. The classes
  of CLIM name their defaults with `pane-default-colors` and `pane-default-text-style` instead.
- Foreground and background go together. A gadget that keeps its own background, such as the white text
  field, keeps its foreground too. So does the highlight of a selected item.
- If a program gives a pane only one of the two colours, the other is not adapted to it.
- The medium gets the values when the pane is grafted and when a setter runs, not at each drawing.
- Recorded output keeps the colours it was recorded with. A record without an ink of its own replays with
  the foreground of the pane.
- Several processes can set these options at once, also during a repaint: the last value wins, in the
  frame and in the media of its panes.
- All panes get their colours before the first of them is painted. A repaint holds the lock of the
  window, and a method that waits for another process there would stop both.
- A stream that records has one medium that paints and one for its record in each process. All of them
  follow, also those of other processes and of panes that are not shown. A colour that a program has set
  in the medium of the record stays.
- Inks that a pane cannot be drawn with signal an error before anything changes: flipping inks,
  `+foreground-ink+`, `+background-ink+`, whatever is no ink, and for the foreground also opacities and
  regions. Patterns and translucent colours are possible. One exception was measured: a toggle button
  cannot be drawn with a pattern as its foreground, neither its own nor that of the frame.
- The setters of a pane, such as `(setf pane-background)`, do not refuse these inks.

### Behaviour changes that applications will notice

- The three names are new in the package CLIM. A program can still have accessors with these names on its
  own frame class. They answer its own callers; the panes do not ask them. SBCL gives no warning for that.
  It warns of a redefinition for a function or a generic function of that name, and for a method on
  `standard-application-frame` itself; the package is not locked.
- If a slot of a frame in a program has the initarg `:foreground`, `:background` or `:text-style`, the slot
  and the panes both get the value. If the value is not an ink or not a text style, making the frame
  signals an error now.
- The slot and initarg `text-style` of the frame that `notify-user` makes is `message-text-style` now.

### Differences

- Menus and dialogs take the colours of the frame that calls them. In Franz they do not.
- A pane does not take colours or a text style from the panes around it, only from its frame. In Franz it
  does. Measured on Genera, where an application pane in a `vertically` or `spacing` with a foreground and
  a background is drawn in the usual colours, and one with options of its own in those. For buttons it is
  only known that the options of the box are not stored in them.

### Edges

Edges, scroll bars and the texts of inactive gadgets were drawn in fixed greys. When a pane takes its
background from the frame, they are shades of that background now. A pane with a background of its own
keeps the greys, and with the usual grey as the option of the frame the picture is the usual one.

- An outlined pane draws its line in the foreground of the frame. Raised and lowered panes take the
  background of the frame.
- The highlight of an inactive text is left out where it would have the colour of the background.
- The borders `:inset` of text in a stream keep the fixed greys.
- The arrows of an option pane were one pixel aside where the layout made the pane 113.99999 wide and not
  114. They no longer depend on what the rounding of floats leaves.

### What was run

- Properties in `Tests/properties/layout/colors.lisp`, with pins and planted defects: which source wins,
  texts are visible on their ground, setters show at once, dialogs and recorded output, accessors and
  initargs of a program, inactive texts, edges, the usual picture for the usual grey, several processes,
  hidden panes of dialogs, media of other processes, and inks that are refused.
- The replay `frame-colors` on CLX and SDL2.
- 12 older replays on both backends, before the frame colours and after the edges: the pictures are the
  same to the byte. They were not compared again after the changes for several processes and the media.
- What it costs that the media follow the colours: 10,000 short texts, written lines and points each, 15
  rounds in turns, processor time. The fastest rounds differ by -1.5, -0.1 and +0.6 percent; the old state
  against itself by +0.5, +0.8 and -0.2 percent.

## Steps of the wheel

CLX reports the wheel in whole steps. SDL2 reports distances as floats, and a touchpad sends many small
ones. A slider added the distance to its value, so an integer slider got 5.0 instead of 5 on SDL2. An
option pane moved a whole item, and a scroll bar a whole page, for each event, however small.

Now these three gadgets add the distances up until a whole step is there, each gadget for itself. The rest
is dropped when the direction turns. Panes in a scroller still scroll by the distance itself, so that a
touchpad scrolls them smoothly.

### Behaviour changes that applications will notice

- The value of a slider keeps its type of number when the wheel moves it.
- With `:number-of-quanta` a step of the wheel goes to the next quantum. Before, the wheel ignored it.
- A sideways turn over a scroll bar does not turn pages any more.

- A slider without quanta moves by 1 only if its minimum, maximum and value are integers and its range is
  above 1. Otherwise it moves by a tenth of the range, at most by 1. Before, one step took a slider from 0
  to 1 from one end to the other. The last step ends exactly at the end.

`:decimal-places` is only for the display of the value, as before.

Franz CLIM ignores events of the wheel. Genera was not asked.

The replay `slider-wheel` turns the wheel over an integer slider. Four properties turn it over an option
pane, sliders and a scroll bar by random distances whose sum is known, with 5 planted defects.

## A second press on a scroll bar

A press on an arrow of a scroll bar draws the arrow pressed. A second press without a release between
them, on the thumb of the same bar, began to drag, and nobody painted the arrow again. Now a press first
ends the one before as if it had been released: the bar is painted again, and a drag calls the
value-changed callback.

`robust.raster.window-equals-repaint` found this; its new pin has the two presses. Without the change 84
pixels differ from a full repaint.

## Notices

`notify-user` opened its window at 0,0 of the screen, ignored `:associated-window`, and no key answered
it.

| | Specification | Franz CLIM 2 | Now |
|---|---|---|---|
| Place | belongs to `:associated-window` | a dialog in its own window for `:associated-window`, by default the window of the frame, without a frame the screen | over the middle of the window that holds `:associated-window`, else of the frame, else of the screen |
| Exit boxes | as for `accepting-values` | `:exit`, `:abort` and `:help` by default | names or lists; `(:exit "OK")` by default, as before |
| Keys | not said | those of the dialog | those of `dialog-exit-box-for-gesture` |
| Value | not said | that of the dialog; `:abort` leaves it as a dialog is left | the name of the box, as before |

Nothing about `notify-user` was found in the documentation of Genera. Genera itself was not asked.

- Return and End answer with the first box that is not `:abort`, Escape and Abort with `:abort`. A key
  that stands for no box leaves the notice open, so Escape does not close a notice with only "OK".
- A box that is only a name gets the label of `frame-manager-exit-box-labels`, or its name. It was an
  error. `:help` is left out, as in `frame-manager-select-file`, because a notice has no help.
- A window on another display is not used for the place.
- A window manager puts a dialog over the window that it belongs to, whatever place it asks for. The
  window that holds `:associated-window` is named as the owner now, on CLX and SDL2; it was the calling
  frame. With the screen as `:associated-window`, or without a frame, there is no owner, and a window
  manager puts the notice where it likes.
- `:documentation` and `:style` still have no effect.

The report that a window has the keyboard waits until its frame reads it. A program that opened a notice
before that lost the keyboard to its own frame, seen on CLX without a window manager. A choice of the
program now counts more than a waiting report for a window with the same event queue, which a dialog
shares with the frame that opened it. A report for an independent frame still counts more than the
choice, so that a notice does not take the keyboard from a window to which the user has gone.

### What was run

- The properties `robust.raster.keys-answer-a-notice`, `robust.raster.notice-gets-the-keyboard` and
  `robust.raster.notice-lies-over-its-window` with their pins and 7 planted defects, and the properties
  of the other dialogs.
- The replay `notice-answers` on CLX and SDL2, three times each: Return, Escape, End and keys without a
  box, and the place over the frame and over a window of another frame. The same with openbox, where the
  owner of each notice is checked too, and `window-kinds` with openbox. Its step for a notice before the
  report of the keyboard was run three times in each of the four combinations.
- The replays `keyboard-between-frames` and `keyboard-after-dialog` on both, also with openbox, and
  `keyboard-away` without.
- The replays `frame-colors` and `dialogs-leave-no-window` on both backends.
- Not run: the whole suites, the unit tests and the other replays.

## A repaint that another process asks for

`dispatch-repaint` of most panes paints in the process of the caller, as the specification says of
`immediate-repainting-mixin`. The port sends its output to the display before a process looks for an event,
and here the process of the frame was asleep and looked for none. On SDL2 the change stayed invisible until
other output came, in frames with and without an interactor. CLX showed it.

Now a queue knows the process whose look for an event returned last. A repaint in any other process calls
`port-force-output` itself when it has released the window. So does a repaint in the wait function of a
reader. A repaint in the process that reads the events is sent before its next look, together with others.
A wrong guess can send once too often and never too rarely.

A program that draws from another process without `dispatch-repaint` still has to call `force-output`.

`port-force-output` of SDL2 asks only for windows that have changed. 1000 repaints of 10 by 10 pixels from
another process, in a program with two windows, made 969 requests and 399 copies; the same in both windows
at once made 2082 requests and 1074 copies. Before, there were none, and nothing was shown.

### What was run

- The replay `repaint-is-shown` on CLX and SDL2, and on SDL2 with openbox. Without the mend none of the 10
  repaints is shown on SDL2. The replay `transformed-sheet` on both.
- The property `threads.repaint.repaint-is-sent-unless-the-reader-does` with its pins and 3 planted defects,
  and the properties of the queues and of repaints by several processes, with 3 seeds.
- Two processes that repaint two windows at once, 1000 times each, came to their end on both.

## Keys on SDL2 while text input is on

A plain character comes as text and not as a key while text input is on. The port decided that for the press
and again for the release, from the modifiers of that moment. With Alt or Control released first, the
release of the key never came. A key that began as text could get a release without a press. Super and Hyper
did not count as command modifiers, so Super+c typed a c.

Now a release comes only if a sheet got the press, and a press with Super or Hyper is a key event, as with
Control and Meta. SDL sends the text of such a key too. It is dropped if it is the character of that press.
The core keeps the table of held keys. SDL sends the releases when the keyboard goes to another program.
If the layout changes while a key is down, its release can have another code. Then it is dropped.

A character typed with AltGr was not tried. By reading, it arrives once as text; where the system reports
AltGr as Control and Alt, a press with Control comes as well, as before.

### Behaviour changes that applications will notice

- Super and Hyper with a character give a press and a release on SDL2, and no text.
- A pane may get releases that it did not get before.

### What was run

- The replay `keys-with-text-input` on CLX and SDL2, and on SDL2 with openbox. Without the mend 7 of its 13
  sequences are wrong on SDL2.
- On SDL2 the replays `key-names`, `sdl2-text-focus-change`, `sdl2-text-ignored`, `app-text-field`,
  `escape-prefix`, `app-esa` and `keyboard-between-frames`. No input method was used.

## The limits of a window while its size changes

A new layout with a new size sent three requests: limits that hold both sizes, the size, and at once the
final limits. A window manager reads the limits when it gets to them. When openbox was late, it saw the
final ones while the window still had the old size, and forced it into them. A window of 600x140 on its way
to 400x200 became 600x150 first, and the program was laid out for that size too.

Now the limits include the size that the window server reported last, until it reports a size that the
layout allows. If the window manager gives another size and keeps it, as i3 does with a tiled window, the
limits are told again for that size.

A window manager that never answers a request would leave the limits too wide. The X conventions ask for an
answer also to a refusal, so nothing is done about that.

## A press after a lost release

The pane that got a press also gets the release, wherever the pointer is then. The port noted it with a
press only when it had noted none. When a window was hidden with a button held, the release never came and
the note stayed: the next press in another pane did not replace it, and its release went to the old pane.

Now a press while no other button is held always sets the pane, whatever was lost before. A hidden or
iconified window gives up the note. With two buttons held, the pane of the first one keeps it until the last
is released; before, any release ended it.

The button state of SDL2 events had only one of the held buttons. It has all of them now, as on CLX and as
the contract says.

### Behaviour changes that applications will notice

- `pointer-button-state` of an event on SDL2 is the sum of all held buttons.
- After a press with a second button, the pane of the first press gets both releases.

### What was run

- The property `sheets.events.press-gets-its-release` with its pins and 3 planted defects: random presses
  and releases of two buttons, lost releases, and windows that another program hides and shows.
- The replay `press-after-hiding` on CLX and SDL2: a drag, two buttons, and a drag after hiding. Without the
  change only the first is right.
- The replays `closed-while-pressed`, `app-button-drift`, `pick-and-drag`, `press-beside-menu` and
  `menu-closed-by-key` on both.

## A held key

The X server sends a release and a press for each repeat of a held key, and SDL presses only. So a program
on CLX could not tell a held key from one that is pressed again and again. Now both ports send one press,
the repeated presses and one release at the end. `clim-extensions:keyboard-event-repeat-p` is true for a
repeated press.

The CLX port leaves a release out if the next event is a press of the same key with the same time stamp. In
the measurement each repeat was such a pair. The extension of X that turns these releases off is not in the
CLX library. A program that sends two presses of one key within a millisecond would look like a held key.

To see whether a repeat follows, the port waits for the event after each release. So on CLX a real release
reaches the program up to 50 ms later than before, if no other event comes in the meantime.

The limits of a window are also computed only once for each time they are told.

## The place of a window

A window manager puts a title and a border around a window. The place that a sheet reported was that of the
inside, but on CLX a place that was set was meant for the whole window. So a program that moved its window
away and back to the reported place moved it by 1 and 20 pixels each time under openbox. SDL2 moved the
inside, but took the place for the whole window when it showed a hidden one again.

Now the place of a window that has appeared is that of its inside, on both, for reading, moving and showing
again. The hint `win-gravity` says so to the window manager. It is set only when the window has appeared, as a
window manager reads the hints late and could place a new frame by it.

Openbox keeps the place that it knows when the gravity changes, but reads it by the new gravity. A first new
size, or a first move to the reported place, then moved the window. So both ports also send the place once
with its gravity, in the message `_NET_MOVERESIZE_WINDOW`, which moves nothing.

SDL takes the margins off each place that it is asked for. I3 places the inside, so there the window came 2
and 22 pixels too far to the left and the top with each move. The SDL2 port now asks X itself.

A window that is hidden is new to a window manager when it is shown again. The SDL2 port notes the place and
the margins when it hides a window, and shows it with the place of the whole window. A window that nobody had
moved reported the place 0 0 while it was hidden. The CLX port keeps the place in the hints up to date, where
i3 looks for it.

The place of a new frame is still that of the whole window, which keeps the title on the screen.
`position-sheet-carefully` leaves room for the title and the left border.

The replay `bury-window` cannot pass under i3. I3 ignores a request to lower or raise a window, for a floating
window too. Requests of `xdotool` had no effect either, while openbox obeyed them.

## Presses beside text, and keys that were down before

A plain letter came only as text on SDL2 while text input is on. A pane for which `sheet-wants-key-events-p`
is true now also gets its press and its release, with the text between them. Other panes get what they got.

SDL2 forgets its keys when the keyboard leaves. So a key that was held when the keyboard came looked like one
that is pressed. Its first press now has the mark of a repeat, as on CLX. The plan
[held-keys.md](../plans/held-keys.md) says where the port knows it from.

## A press lost after the window was hidden

If another program hid the window while a button was held in it, SDL2 sometimes lost the next press. SDL took
the button for held and ignored it. There were two ways to this.

- A window manager takes a hidden window out of its frame. If that has happened before SDL reads that the
  window is hidden, SDL says nothing of it. It happened each time when the program was stopped meanwhile.
- I3 hides only the frame when the workspace changes. The window itself gets no word of that. It happened each
  time.

The port now looks at the X events itself. When the window is hidden, or when the pointer leaves it with a
button held and X says that nobody can see it, the port sends SDL the release. A drag out of a visible window
goes on as before. A pane does not always get this release, as on CLX.

The question whether anybody can see the window is a precaution. In the replay the port got no word that the
pointer left a visible window with a button held, so the replay also passes without the question.

If another client destroys the window, no event can be sent to it. SDL then gets the release through a hidden
window that lives only for that. The replay `release-in-a-lost-window` checks it, and also a window that the
port destroys just before it releases the button.

A press was also lost after the pointer had left the window with a button held and jumped back. SDL 3 notes the
new place in its handler for `EnterNotify`, then drops the motion there as one that changes nothing, and keeps
the place outside. Without a further motion, the next press belongs to no window. The port now puts two crossing
events in front, with the old place and with the new one, before SDL reads the next event. It hides the motion to
the old place from the program, and the second one if SDL has told that place already. The replay
`press-after-leaving` checks presses, motions, a slider and `tracking-pointer`. It was not run on SDL 2 itself,
only on sdl2-compat.

Held keys had no such gap: SDL sends the releases when the keyboard leaves.

If the program reads nothing while the workspace goes away and comes back, the window is visible again when
the port asks. Then the press can still be lost. That was not tried.

## The bell

`beep` did nothing on SDL2. Under X11 the port now rings the bell of the X server, as on CLX. Elsewhere it
still does nothing.

For a stream pane `beep` did nothing on CLX either. Such a pane records its output with a medium that knows no
backend, and the bell went there. Now the pane asks the medium of its port, as it does to measure text.

Nobody has heard the bell: the replay `beep` counts the requests to the X server.

The other functions with a plain default that a stream sends to that medium: `medium-miter-limit`, mended too;
`medium-native-transformation` and `medium-native-region`, which ask the sheet and give the same answer. The
functions to finish, force, clear and copy output had methods for a stream already.

The miter limit is the least angle that gets a pointed corner. The stream knew nearly none, but the ports cut
corners below 11 degrees. The record of a sharp corner then reached far beyond what was drawn, and with it the
scroll bars and the highlighting.

`(medium-beep (sheet-medium pane))` still does nothing for a stream pane.

## A full-screen window that keeps its size

SDL2 gives a full-screen window no new size and says nothing of it. The panes then got the layout of the size
that the program had asked for. The SDL2 port now reports the size that the window has, as it did for a
maximized window. The replay `window-limits` checks it under i3 on both backends.

## Windows with a fraction of a pixel

A window that takes the size of its contents, such as a notice, got a size like 197 x 79.4. CLX made 79 of it
and SDL2 the next larger number. The report of that size then laid out the panes again. Now the size is rounded
up first. The replay `size-of-a-notice` checks that a notice is laid out for one size only.
