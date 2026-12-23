# events-selection: selection test, degrafted sheets, menu replays

Status: all four tasks done. `scripts/test` exits 0. Six findings are in files
this worker does not own; see "For the lead".

## 1. TEXT-SELECTION.SMOKE

Two causes, one in the test and one in the library.

- **Test.** It sent events to bare `BASIC-SHEET` instances. `silica.tex`
  ("Input Protocol Classes") gives `dispatch-event` methods to the input mixins,
  not to basic sheets. Franz `silica/event.lisp` does the same: its primary
  methods are on the input mixins. The test now uses a sheet class with
  `STANDARD-SHEET-INPUT-MIXIN`.
- **Test.** It expected `(release-selection sheet box nil)` to release whatever
  is in the box. `Documentation/Notes/selections.org` says only the publication
  in the box can be released. The test now passes the publication.
- **Library.** With dispatch working, a request for `FIXNUM` returned an object
  published only as `INTEGER`, labelled `FIXNUM`. `%FULFILL-SELECTION` ignored
  the format returned by `PORT-INTERNALIZE-SELECTION`. It now rejects an
  untranslated object in a format that was not requested, and returns the
  actual format. A translator may still return a more specific format
  (`REQUEST+FORMATS`).

| `mcclim/test` | Before | After |
|---|---|---|
| Exit status | 1 | 0 |
| Checks passed | 2088 of 2089 | 2104 of 2104 |
| Warnings (baseline 87) | 87 | 87 |

With only the test sheet and release call fixed, the smoke test failed 4 of 16
checks, all on formats.

## 2. Queued events for degrafted sheets

### Rule

`HANDLE-EVENT` has an `:around` method on `BASIC-SHEET`
(`Silex/windowing/input.lisp`) that ignores a `DISPLAY-EVENT` when the sheet is
not grafted. `DISPLAY-EVENT` (`events.lisp`) covers device, window, delete,
focus, iconify, deiconify and IME events.

Timers, thunks, commands, callbacks and selection events are still delivered:

- `SELECTION-ABORT-EVENT` has a `:DEGRAFTED` failure, sent to the sheet that
  was just degrafted. A rule for all events would discard it.
- A sheet taken out of a layout and put back would lose its timer chain.

Filtering when the queue is read was rejected: `EVENT-LISTEN` could return true
for an event that `EVENT-READ` then skips, and the read would block.

### Audit

"Reach" means that a queued event for a degrafted sheet could get there before
this change. Apart from the first two rows, evidence is from reading the code.

| Place | Reach | Now |
|---|---|---|
| Pointer tracking loop, `pointer-tracking.lisp` | Yes, replayed | Never buffers output on a degrafted sheet; passes the event to `HANDLE-EVENT` |
| Top-level sheet, map and unmap events, `composition.lisp:265` | Yes: null port error, unit test | Fixed by the rule |
| `SIMPLE-EVENT-LOOP`, `frames.lisp:854` | Yes: reads the shared queue, no check | Fixed by the rule |
| `STANDALONE-EVENT-LOOP`, `window-stream.lisp:93` | Yes, same | Fixed by the rule |
| `STREAM-INPUT-WAIT`, `stream-input.lisp:63`; also the default frame top level, `menu-choose` and `accepting-values`, which read through it | Yes, same | Fixed by the rule |
| Drag and drop, `drag-output-record`, `popup-list-box`, menu bar | Only through the tracking loop | Fixed there; see findings 3 and 4 |
| Gadgets, device events | No: `GADGET-ACTIVE-P` requires a grafted gadget | Unchanged |
| Immediate and delegate input mixins | Yes: call `HANDLE-EVENT` | Fixed by the rule |
| Repaint events | Yes, harmless: `REPAINT-SHEET` requires a mirror | Ignored earlier |
| `DISTRIBUTE-EVENT` with a degrafted pressed or pointer sheet | Yes, harmless: motion and release probed on the null port, no error | Unchanged; the event is ignored when handled |
| `REQUEST-SELECTION` | No: reads the event from the request, not the queue | Unchanged |

### Tests

In `Silex/tests/common.lisp`. Each queues an event, degrafts the sheet, reads
the event back and handles it.

| Test | Before | After |
|---|---|---|
| `DEGRAFT.DISPLAY-EVENTS` | 10 of 10 event types reached the handler | none do |
| `DEGRAFT.UNMAP-TOP-LEVEL` | no applicable method error | passes |
| `DEGRAFT.CLIENT-EVENTS` | passes | passes (guards against dropping too much) |

The `silex` suite had a string name that FiveAM could not run, and the selection
tests were not in it. It is now `:silex`: 49 of 49 checks pass.

## 3. Menu replays

Both cases use `app.lisp` and `input.lisp`; `menu-paced/app.lisp` loads the
application of `menu-crossing`. The old files are deleted.

`menu-crossing`, 5 trials each, fresh processes, three at a time in one 4G job:

| Arguments | Branch | Tracking fix reverted |
|---|---|---|
| `1 0` | 0, 0, 0, 0, 0 | 1, 1, 1, 1, 1 |
| `40 0` | 0, 0, 0, 0, 0 | 1, 1, 1, 1, 1 |

The scratch copy had `pointer-tracking.lisp` from before `959c5ecd` and every
other change from this branch, including the `HANDLE-EVENT` rule. All ten
failures were `Sheet #<MENU-UNMANAGED-TOP-LEVEL-SHEET-PANE ...> is not grafted.`
`app.log` shows each run loaded McCLIM from its own tree. The trials predate the
last selection commit; `gui-replay-all` was run after it.

## 4. scripts/gui-replay-all

- Branch: exit 0, 3 of 3 runs pass (`menu-crossing 1 0`, `menu-crossing 40 0`,
  `menu-paced`).
- Reverted copy: exit 1, both `menu-crossing` runs fail.
- The smoke case still exits 0.
- The CI `gui-smoke` job runs it and uploads its output. The workflow itself has
  not been run.

Text for `Tests/gui/README.md`, after the table in "Adding a case":

> | `runs`       | no       | Argument sets for `scripts/gui-replay-all`, one per line      |
>
> ## Running every case
>
>     nix develop -c scripts/gui-replay-all
>
> This runs each case in `Tests/gui/replays/`, prints the exit status of each
> run and exits 1 if any is nonzero. A case with a `runs` file is run once for
> each nonblank line, with the words of that line as arguments. Words are split
> at whitespace; quoting is not supported. Other cases are run once without
> arguments. `--output DIR` writes each run to `DIR/CASE-N`, and
> `--timeout SECONDS` applies to each run.

## For the lead

Not fixed, because the files are not assigned to this worker. Findings 2 to 6
are from reading the code and were not reproduced.

1. `scripts/test` does not run the `silex` suite, so the degraft tests are not
   in the gate. `scripts/run-tests.lisp` would need to load `silex/tests` and
   also require `(silex/tests::run-tests)` to return true.
2. `input-editor/gadgets.lisp:133`: the `:around` method on
   `TEXT-EDITING-GADGET` is more specific than the new rule. An activation key
   queued before the gadget is degrafted still runs its activate callback.
3. `drag-and-drop.lisp`, `ERASE-OLD`: draws on the sheet of the last event. If
   that sheet is degrafted during the drag, feedback draws on it.
4. `stream-input.lisp:99`: a press already moved to a stream's input buffer is
   passed to the button press handler with its own sheet, which may have been
   degrafted since. The buffer is not an event queue, so the rule does not apply.
5. `accept-values-mixin.lisp`, `AV-ACCEPT-QUERY`: uses `(port sheet)` without a
   check, which is null for a degrafted sheet.
6. `accept-values-macro.lisp:113`: the initial query is queued as a thunk. If an
   earlier event ends a dialog that shares its parent's queue, the thunk runs
   later against the closed dialog.

## Not run

- SDL2, and live Genera.
- The CI workflow.
- No GUI replay covers the event loops other than pointer tracking.
