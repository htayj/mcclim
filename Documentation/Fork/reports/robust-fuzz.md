# robust-fuzz: random input against running frames

Branch `w/robust-fuzz`, with master `474adfb0` merged in. Tests and pins only; no
product code changed.

- **Ten defects found, all pinned** as known failures: seven headless, three on CLX.
- **Everything else holds**: outside of the pinned defects, no unhandled condition,
  no stuck event loop, and no window that differs from its repaint.
- **Three pinned defects reach users of the examples**: a middle click on a text
  field freezes the application, a click on the menu bar while a presentation menu is
  open is an error, and a drag in `pixmaps` stops all painting.

## Defects that need a fix

| Known failure | Symptom | Cause area |
|---|---|---|
| `fuzz-paste-without-owner` (CLX) | A paste waits forever if no client owns the selection. The event loop does not run meanwhile | `find-outstanding-request` in `Backends/CLX/clipboard.lisp`: the X server answers with the property `None`, which matches no request |
| `fuzz-tracking-over-graft` (CLX) | `tracking-pointer` with `:multiple-window t` calls the motion clause with the graft as the window if the pointer is outside of the application when it starts | `invoke-tracking-pointer` in `Toolkits/CLIM/extended-input/pointer-tracking.lisp`, the motion event it invents |
| `fuzz-drag-holds-output` (CLX) | Nothing is painted while the body of a drag-and-drop translator waits for input | `invoke-drag-and-drop`, `Toolkits/CLIM/presentations/drag-and-drop.lisp:213`: the body runs inside `with-output-buffered` |
| `robust.known.translator-menu-takes-command` | With the menu of a presentation open, a click on the menu bar is a type error | `throw-object-ptype` as called from `Toolkits/CLIM/gadgets/menu.lisp`: the item goes to the innermost input context |
| `robust.known.dialog-takes-outer-command` | With an own-window dialog open, a menu item of the calling frame runs with `*application-frame*` bound to the dialog | The same call, and `accept-values-top-level` in `Toolkits/CLIM/dialogs/accept-values-macro.lisp` |
| `robust.known.missing-argument-is-presented` | The dialog for a missing command argument presents `NIL`, which is not of its type | `query-for-accept` and `accept-present-default` in `Toolkits/CLIM/dialogs` |
| `robust.raster.hidden-document-is-redisplayed` | A pane that changes while its window is hidden keeps its old output when the window comes back | `redisplay-frame-panes`, `Toolkits/CLIM/frames/frames.lisp:356`: it skips sheets that are not viewable |
| `robust.null.highlighting-ends-outside` | A presentation stays highlighted, and documented, when the pointer leaves the window | Pointer exit events in `Toolkits/CLIM/extended-input` |
| `robust.null.cursor-follows-text` | `stream-cursor-position` is stale after `write-string` until the output is finished | Text output of the output-recording streams |
| `robust.raster.window-equals-repaint-exactly` | A row of pixels at a fractional coordinate depends on what was drawn before | Not traced |

The cause areas come from backtraces and reading the code. No fix was tried.

## What is right

| Question | Genera, CLIM 72 | Franz source |
|---|---|---|
| Argument without a default | `present` is not called; the dialog shows the description of the type | the same, `clim/ptypes2.lisp:489` |
| Cursor after `"abc "` at x 0 | 32, at once (the fork: 0) | not checked |
| Pointer leaves the window | not asked | unhighlights, `clim/input-protocol.lisp:380` |
| Hidden panes | not asked | redisplayed too, `clim/frames.lisp:1153` |
| Menu of the calling frame during a dialog | not asked | own-window dialogs are modal in the Windows port, `aclpc/acl-mirror.lisp:67` |

The probes and the answers are in `Tests/properties/robust/genera`. The other rows
follow from the invariants of the brief and need no reference.

## Headless: `Tests/properties/robust`

Four frames (gadgets, a document with incremental redisplay, dialogs, and a workbench
with menus, a text editor, a graph and drag and drop) run their real top level on a
scripted port. A script moves, clicks, drags, types, scrolls, sends commands, and
resizes, covers, hides and shows the window. Steps arrive one at a time or in bursts.

| Property | Checks |
|---|---|
| `robust.null.input-is-handled` | No condition; every request is answered; at most 2000 idle polls in a row |
| `robust.raster.window-equals-repaint` | Each window equals its repaint each time the application waits |
| `robust.raster.document-equals-fresh-display` | At the end, incremental output equals a display from scratch |

- A trial that meets one of the three `robust.known` defects ends there and counts as
  passed, so that they do not hide others. In one run of about 2,800 trials that were 42.
- Differences one pixel thick are accepted by the two pixel laws, because of the last
  row in the table of defects.
- Seven planted defects, each with a pinned case that catches it. Random trials alone
  miss `tracking-buffers-stale-sheet` on some seeds.

## CLX: `Tests/gui/replays/fuzz-*`

`fuzz-examples SEED ROUNDS INPUTS EXAMPLE...` sends seeded bursts through `xdotool`,
compares the window with itself after it was covered, and closes it. A condition ends
the application with a backtrace in `app.log`. `fuzz-planted` puts an error into a
command of `puzzle` and passes only if random input finds it.

### Survey

Every example on the menu of `Examples/demodemo.lisp`, seed 1, one round of 120
inputs each, on master `66e4229b`:

| Result | Examples |
|---|---|
| Pass, picture equals its repaint | 57 |
| Pass, ended by the random input before the picture | `address-book`, `stopwatch` |
| Pass, picture not judged | `graph-toy`, `gadget-test`, `le-dot`, `pixmaps`, `drawing-benchmark`, `animation-pulse`, `concurrent-text`, `concurrent-grid` |
| Pinned defect `translator-menu-takes-command` | `selections-test`, `concurrent-draw` |
| Does not close in time | `traffic-lights`: its handler sleeps for some seconds for each pointer event over the light. This is the example's design |

- To replay one: `scripts/gui-replay fuzz-examples 1 1 120 selections-test`.
- Earlier rounds with a driver that aimed only at panes covered the same examples.
  They found the tracking and drag defects, in `tracking-pointer-test`,
  `dnd-commented` and `pixmaps`.
- `demodemo` itself was run in such a round. Its picture was right, but it did not
  close, because an example it had started in the same process was still open.

## Limits

- The survey is one round per example. It finds what is common, not what is rare.
- Timing on CLX is real, so a seed repeats the inputs but not always the interleaving.
- Animated examples (marked `!`) and `pixmaps`, whose copies a repaint erases on
  purpose, are not compared with a repaint.
- A picture is judged after up to 10 s of idle time. A late repaint is not a failure.
- There is no window manager. The driver asks for a close by giving the window an
  agreed size, on which the case queues the event a window manager would send.
- The cases were run on CLX only, not with `--backend sdl2`. The paste case pins a
  defect of the CLX backend and will report an unexpected success on others.
- The survey gives a paste a limit of 1 s, because of the first defect above.
- `medium-copy-area` on the SDL2 OpenGL medium, the last open item of the gap ledger, was
  not done here: it is product code. It belongs to `fix-sdl2`, if it fits there.

## Effects on in-tree applications

None, as no product code changed. Fixing the menu defects will change which clicks on
a menu bar are accepted while a dialog or a presentation menu is open.

## Gates

With master `474adfb0` merged in:

| Check | Result |
|---|---|
| `scripts/properties --seed N`, N 1 to 12 | exit 0 for all 12; seed 3 failed once, see below |
| `scripts/properties --planted --seed N`, N 1 to 3 | exit 0; 111 of 111 defects pinned |
| `scripts/test` | exit 0; 3115 checks; 87 warnings, baseline 87 |
| `scripts/parity-genera` | exit 0; 825 checks |
| `scripts/gui-replay-all` | exit 0; 26 runs |

The first run of seed 3 failed: `robust.raster.window-equals-repaint`, trial 7, met the
time limit after 6.20 s of CPU time. No defect was found behind it:

- The trial takes about 0.18 s. It passed 40 more times, and 482 trials run to find a
  slow one had a maximum of 1.3 s.
- The host was short of memory at that time; `systemd-oomd` killed another job four
  minutes later. That this slowed the trial is an inference.
- Two more runs of seed 3 passed. The time limit is unchanged.

Not run: the deep budget, and any replay with `--backend sdl2`.
