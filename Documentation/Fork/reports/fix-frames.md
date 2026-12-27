# fix-frames: errors, restarts and the end of a frame

Branch `w/fix-frames`. All six defects of `robust-faults.md` that were assigned are fixed,
and the frame side of a dead port is ready for `fix-port`.

| Defect | Cause, confirmed | Fix |
|---|---|---|
| `ending-caller-ends-dialog`, `fault-closed-caller` | As reported: the handler of the dialog took the `frame-exit` of its caller, disowned the caller and went on waiting | The handler of a frame acts on that frame only. The caller unwinds both |
| `destroyed-frame-ends` | After the handler that destroyed the frame returned, the loop waited on a queue without a port. The error in a line of input came from the same wait | `destroy-frame` of a running frame hides it and asks its top level to end. The top level disowns the frame after everything is unwound |
| `refused-window-leaves-no-dialog` | As reported. `adopt-frame` had the same hole | Both are inside of the cleanup |
| `display-offers-abort` | As reported | The panes are redisplayed inside of an `abort` restart |
| `debugger-offers-exit` | As reported | "~A top level" and "Exit ~A" |
| `translator-error-reaches-debugger` | As reported | The handler is removed |

## How a frame ends now

- A frame ends in its own process. `frame-exit`, `destroy-frame`, `disown-frame` and
  `frame-terminated` put an event at the head of its queue when it does not run in the
  process that calls them, or when it cannot be left at once. The frame leaves its top
  level when it handles the event, whatever it waits for.
- A frame also ends when the frame that called it in the same process has ended.
- `destroy-frame` first tears down nothing but the visibility of the window. The first
  attempt disowned the frame at once, and the cleanup of an input editor and of a drag
  then failed on sheets that were not grafted. Franz has the same order for the option
  `:destroy` of `frame-exit`, `clim/frames.lisp:831`.
- `disown-frame` of a running frame still acts at once, because `(setf frame-manager)`
  needs that. The frame ends too, but its cleanup can still fail if it was in a line of
  input or a drag.
- `Silex/windowing/queues.lisp` needed no change.

## Divergences from Genera

- `destroy-frame` of a running frame did not return on Genera within 10 s and left the
  frame `:disabled`. Here it returns, and the top level returns too.
- The restarts "top level" and "Exit" have no name on Genera and in Franz. Here they are
  `climi::return-to-top-level` and `climi::exit-frame`, so that programs can find them and
  the debugger does not show NIL. The texts are the same.
- After an abort from a display function Genera displays again in the same command loop.
  Here the panes are displayed after the next command. A display function that always
  fails would otherwise never let the user type a command.

## Behaviour changes that applications will notice

- An error in a presentation translator, or in the body of a drag, is signalled. It was
  printed to `*debug-io*`, and the click did nothing.
- `climi::*catch-presentation-translator-errors-p*` is gone. No other use is in the tree.
- `frame-exit` of the caller of a dialog leaves the dialog and the caller.
- `frame-exit` of a frame in another process ends that frame in its process. Before, it
  did nothing, or disowned the frame while its loop went on. `frame-exit` of a frame that
  does not run disowns it.
- `destroy-frame` of a running frame returns before the frame is disowned. Its state is
  `:disabled` until the top level has returned.
- A command that destroys its frame ends the top level when the command returns.
- The `abort` restart reads "Return to ~A command level" with the name of the frame. It
  was "Return to application command loop."
- The debugger lists two more restarts for each frame.
- `frame-process` is set while the frame is adopted and enabled, and also for frames with
  their own `run-frame-top-level` method, such as dialogs. A command sent to such a frame
  from another process is queued. It ran in the process of the sender.
- The process of a window stream ends when the stream is closed.
- `run-frame-top-level` runs a frame that is on the screen already, for example one made with
  `:state :enabled`. It returned at once, and the window stayed there without an answer.
- When `run-frame-top-level` returns, the frame is disabled whatever its state was before, as on
  Genera and in Franz. A frame that was disowned is disowned again. The frames of an activity keep
  their windows when the activity goes from one to another.
- One process at a time runs a frame. A second call returns `nil` at once while the first runs or
  closes the frame; two calls at the same moment could both get in. Franz signals a continuable
  error for a second call. A process that has died does not count, also for `frame-process`.

## Interface for fix-port

`(climi::frame-terminated frame cause)` is called in the process of the frame. It signals
`climi::frame-port-terminated`, "Port for frame ~A has died: ~A", once, with an innermost
`abort` restart. The frame and its callers end whatever restart is taken. The one method
that joins the two sides is `handle-event` for `port-terminated-event` on
`top-level-sheet-mixin`; whoever merges second adds it.

It is not on this branch, because the event class is not on master yet. So
`fault-lost-connection` stays a known failure here. `frame-terminated` is tested headless
only, by calling it.

## Tests

New properties in `Tests/properties/robust/faults.lisp`, all `robust.null.`:

| Property | Checks |
|---|---|
| `exit-reaches-other-process`, `frame-destroyed-from-outside-ends` | A second thread ends the frame in each of the 12 contexts |
| `disowned-frame-ends` | The contexts whose cleanup needs no grafted sheet |
| `frame-may-destroy-itself` | From a command, an event handler and two callbacks |
| `closed-window-stream-ends-its-loop` | With a real second process |
| `top-level-restart-restores-frame`, `exit-restart-ends-frame` | Each restart from 22 places |
| `terminated-frame-ends` | 12 contexts with each of three restarts |

`refused-window-leaves-no-dialog` now also refuses the creation of the window.

`frames-come-and-go-at-once` came from a finding of `fix-port`: the list of frames of a
frame manager was read and written without a lock by the processes of the frames. It is
updated atomically now. The planted race was caught in 40 of 40 runs.

Eleven planted defects in `fault-planted.lisp`, each caught by a pin.

### The replay `fault-closed-caller`

The pin as merged could not pass, whatever the product did. Its driver used
`xdotool windowquit`, which does nothing without a window manager: a log of the events on
CLX showed that no delete event reached the program. The driver now gives the window the
size at which `app-resize/close.lisp` closes a frame.

| Product code | CLX | SDL2 |
|---|---|---|
| `14768cda`, before the fix | 125, did not log "CALLER ENDED" | 125 |
| This branch | 0 | 0 |

## In-tree applications

- No error surfaced in `Applications/` or `Examples/` when translator errors were let
  through: all replays pass on both backends, and `fuzz-examples` already let them through
  before. Applications and translators that no replay reaches were only read, for the
  listener, Clouseau and Functional Geometry.
- `run-listener` disowned its frame a second time if the frame had been destroyed. It
  looks first now.

## History of the branch

The first drafts of six commits had errors: restarts without their names, and a
`destroy-frame` that disowned too early. The commit "Destroyed frames are unwound before
their windows go" corrects them for three defects at once. The commits before it do not
pass the tests on their own.

Left in place: the branch `backup/fix-frames-draft`, which is contained in this branch, and
three scratch worktrees, `series`, `series2` and `old`, under `/var/tmp/mcclim-fix-frames/`.

## Gates

On the last commit before this report. Master is `14768cda`, which this branch contains.

| Check | Result |
|---|---|
| `scripts/test` | exit 0, 87 warnings, baseline 87 |
| `scripts/properties`, seeds 402, 417, 433, 458, 476, 499 | exit 0 each |
| `scripts/properties --planted --seed 433` | exit 0, all 144 planted defects caught by a pin |
| `scripts/parity-genera` | exit 0 |
| `scripts/gui-replay-all` | exit 0, 58 runs, 2 known failures: `fault-lost-connection`, `fault-two-frames scrolled` |
| `scripts/gui-replay-all --backend sdl2` | exit 0, 58 runs, 1 known failure: `fault-lost-connection` |

Genera was not started. The answers in `Tests/properties/robust/genera/fault.expected`
were enough.
