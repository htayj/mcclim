# frame-flush: output of commands and callbacks stays invisible; two driver bugs

Both tasks are done. A frame now shows the pending output of all its panes
before it waits for input, and the replay driver passes arguments and compares
grayscale images correctly.

## Results

| Check | Before the fix | With the fix |
|---|---|---|
| `command-output-visible` | exit 125, 8 of 8 steps stale | exit 0 |
| `command-output-driver one 2` | exit 125, both driver bugs reported | exit 0 |
| `Tests/frame-flush.lisp`, 16 checks | 10 fail (flush disabled in the image) | 16 pass |
| `command-output-buffered` | exit 0 (a guard, not a reproduction) | exit 0 |

Final runs, one after the other, through the flake:

- `scripts/test`: exit 0. 2146 and 49 checks, all pass; 87 warnings, baseline 87.
- `scripts/gui-replay-all`: exit 0, 9 runs.

## A. Output that stays invisible

**Symptom.** `draw-rectangle*`, `erase-output-record` and
`stream-add-output-record` on an application pane showed nothing, from the menu
and from a push button. This also held for a pane other than
`*standard-output*`. Each step appeared after an explicit `finish-output`.

**Cause.** On a recording stream these operations only mark a dirty region.
`force-output` or `finish-output` repaints it, and nothing called either before
the frame waited.

**What the sources say.**

- Specification, "Buffering of Output" (same text in both copies): for a
  bidirectional stream "a `force-output` is performed whenever any sort of
  input is requested on the stream".
- Franz, `clim/input-protocol.lisp`, `stream-read-gesture :around`: "All output
  should be visible before you do any input", then `force-output`.
- Franz draws and erases at once and has no dirty region, so output to its
  other panes needs no extra step. Here it does.
- Neither the specification nor Franz flushes in the command loop itself.

**Fix.** The flush is at the point of waiting:

- `event-read` and `event-listen-or-wait` have `:before` methods on
  `clim-stream-pane`. They cover the command loop, callbacks, event handlers,
  `tracking-pointer` and dialogs.
- `simple-event-loop` and the loop behind `open-window-stream` read the queue
  directly, so they flush before each read.
- The flush covers every stream pane of the waiting frame, of the frames that
  called it, and of `*application-frame*`. Output drawn just before a dialog
  opens is therefore shown.
- Only panes with pending output are touched, with `force-output`.

Flushing after `execute-frame-command` was not chosen: it would miss callbacks
and event handlers. The gadget callback code needed no change.

**Files.** `Toolkits/CLIM/frames/frames.lisp` and
`Toolkits/CLIM/frames/window-stream.lisp`.

## Cost

CLX on Xvfb, a grid of application panes, best of 5, on a heavily loaded
machine:

| Panes | Nothing pending | One pending: flush / `finish-output` | All pending: flush / `finish-output` each |
|---|---|---|---|
| 1 | 0.6 us | 530 / 253 us | 0.21 / 0.20 ms |
| 10 | 5 us | 369 / 337 us | 2.7 / 2.6 ms |
| 100 | 49 us | 996 / 831 us | 75 / 76 ms |
| 400 | 215 us | 2686 / 2532 us | 993 / 959 ms |

- A wait with nothing pending costs about 0.5 us per pane. It is paid each time
  the frame waits, so also for each pointer motion.
- Repainting costs what an explicit `finish-output` costs. It grows faster than
  the number of panes, because each repaint starts at the window and visits all
  its children. That was so before.
- 200 draws in one command are repainted once: 7 ms, against 340 ms with a
  `finish-output` after each (1 pane).

## Applications that batch output

- **Within a command or callback:** nothing changes. The flush happens only at
  the next wait.
- **`with-output-buffered` or `(setf medium-buffering-output-p)` still active
  while the frame waits:** the pane is skipped, and its output appears when the
  application finishes it. `command-output-buffered` checks this for the setter.
  With the skip removed it fails, showing 10000 red pixels instead of 0.
- **On CLX, `with-output-buffered` applies to the whole window,** so all panes of
  that window are skipped while it is active.
- **Batching by omission no longer works:** a pane left dirty across waits
  without buffering is now shown. The same goes for output another thread has
  not finished: a frame that waits may show it half done.
- **SDL2:** from reading the code, `with-output-buffered` does not set the
  medium's flag there, so waiting inside it would flush. Not run.

## Existing `finish-output` calls

They were left in place. Tested with scratch copies without them:

- **Fig, `com-undo` and `com-redo`:** redundant. `fig-undo-redo` exits 0.
- **Debugger:** still needed. The list no longer moves under the pointer, but it
  opens already scrolled down, and `debugger-abort` selects #6 and exits 125.

## B. Driver

- **`*arguments*`** is now `(rest sb-ext:*posix-argv*)`. SBCL removes the
  options it has processed, including `--end-toplevel-options`.
- **`diff`** converts both images to sRGB TrueColor first. A grayscale reference
  made the result grayscale and lost the difference: 0 pixels one way round, 100
  the other. Now both give 100.
- **Existing cases:** `menu-crossing 1 0` and `40 0` now run 1 and 40 cycles;
  before, both ran the default 40. `debugger-abort` runs three variants without
  arguments, and one each with `key` and `reaim`. All exit 0.

## Found on the way, not fixed

`(setf medium-buffering-output-p)` on a recording stream sets the flag of its
recording medium, but the reader asks the drawing medium. The setter therefore
reads back as `NIL` and does not switch CLX to double buffering. The flush
checks both flags. The fix belongs in `Toolkits/CLIM/extended-output/`, which is
not assigned to this worker.

## Not run or not covered

- SDL2, live Genera, and `scripts/properties` were not run.
- No replay covers `tracking-pointer`, `open-window-stream` or output from other
  threads. Dialogs are covered by a unit test with a calling frame only.
- `with-output-buffered` held across a wait has no test of its own.
- One replay job was killed by `systemd-oomd` while the machine was short of
  memory. It had peaked at 506 MB; it was repeated and passed.
