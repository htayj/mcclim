# app-audit2: the in-tree applications after the gap and raster work

Branch `w/app-audit2`, based on `474adfb0`. Compared with `7d83fd7f`, called the
base tree here: the state before the changes of `gap-editor.md`, `gap-ptypes.md`,
`gap-ledger.md`, `fix-raster.md`, `fix-raster2.md` and `fix-commands2.md`.

- **One regression from those changes, in the toolkit**: the labels of cached dialog
  buttons shift by 0.43 pixels when a dialog refuses to be submitted. Open.
- **Four older toolkit defects are open.** The most serious: Cancel in a dialog returns
  to the caller as if the dialog had been submitted. All five are pinned in
  `scripts/clx-known-failures.txt`, which is new.
- **Defects in Clouseau, the Listener, Scigraph and the draw-text example are fixed**, with
  five replays that failed before. All five fail on the base tree too.

## Open: toolkit

| | Replay | Base tree | This branch |
|---|---|---|---|
| 1 | `app-dialog-cancel` | fails | fails |
| 2 | `app-button-drift` | passes | fails |
| 3 | `app-wrapped-command` | fails | fails |
| 4 | `app-sequence-default` | fails | fails |
| 5 | `app-editor-overlap` | fails | fails |

### 1. A cancelled dialog returns to its caller

`av-macro-cancel` (`Toolkits/CLIM/dialogs/accept-values-macro.lisp:278`) invokes the
restart `cancel`, and `accept-values-top-level` (line 128) handles it with `(values)`.
The code after `accepting-values` then runs with whatever its variables held.

`Documentation/Specification/dialogs.tex:25` requires the `abort` restart to be invoked.
Franz does the same: `com-abort-avv` calls `(abort)` (`clim/accept-values.lisp:1112`).

Effects seen or read:

- Address book: New, then Cancel, adds an address without a name, and the application
  ends with a `type-error`. Seen.
- Scigraph restores a graph only when it sees the `abort` restart
  (`Applications/Scigraph/dwim/macros.lisp:321`), so Cancel keeps the changes. Read from
  the code, not tested.

Both are written for the specified behaviour and were left alone.

### 2. Cached dialog buttons shift

In "Accepting With List Pane" of `accepting-values-test`, press Accept with nothing
selected. The dialog refuses. The labels of "cheer" and "Accept" move from y = 544.43 to
544.86 and the label of "Cancel" stays. On screen it is one pixel, inside a border that
does not move. Three further presses move nothing. Pressing "cheer" does not cause it.

The buttons are displayed by `display-command-buttons`
(`Toolkits/CLIM/dialogs/accept-values-mixin.lisp:595`), which now caches each one in
`updating-output` inside `formatting-item-list`. That the cache is the cause is
an inference from the comparison of the two trees; it was not tested by a change.

### 3. Output of a command covers its input if the input wrapped

In the Listener, a command whose arguments take three lines ends at y = 81, and its
output starts at y = 31. Show Directory and Show Class Superclasses are affected.

Likely place, not tested by a change: `close` of `standard-input-editing-stream`
(`Toolkits/CLIM/input-editor/editing-stream.lisp:69`) sets the cursor to the end of the
prompt and then redraws the buffer, which leaves the cursor at the insertion position.

### 4. The default of a sequence is refused

`(accept '(sequence integer) :default '(1 2))` offers `[1, 2]`, but Return gives "Empty
input for type INTEGER with no supplied default". `check-for-empty-input`
(`Toolkits/CLIM/input-editor/accept.lisp:243`) acts only on a string stream. On an
interactive stream the inner `accept` of the element signals first, at line 173.
`subset-completion` and `sequence-enumerated` were not tested.

### 5. A text editor in a dialog covers the exit box

With `+text-editor-view+`, the OK button lies behind the editor. `Examples/av-read-email.lisp`
cannot be submitted with the pointer. The accept method is at
`Toolkits/CLIM/dialogs/dialog-views.lisp:395`, and the cursor is set in
`setup-gadget-record` (`Toolkits/CLIM/gadgets/concrete.lisp:1657`). Which of them is
wrong was not determined.

### Question

In a dialog, a field that is emptied takes the default it was opened with, not its
current value (`av-accept-from-stream`, `accept-values-macro.lisp:237`). In the dingus an
emptied field shows 10 after it was 42. Both trees. Not checked against Genera.

## Fixed: applications

| Replay | Defect |
|---|---|
| `app-clouseau-back` | Meta-L did not go back. The frame did not inherit the keystroke, so the key reached the input editor. Back also discarded the previous object instead of returning to it |
| `app-listener-function` | Show Generic Function with an ordinary function, such as `car`, signalled an error |
| `app-scigraph-types` | Prompts read "an a graph" and "a nil"; an empty title became "NIL"; an empty number signalled `end-of-file` |
| `app-scigraph-dialog` | Editing a graph called a function that does not exist. The dialog was also longer than its window and could not be scrolled |
| `app-draw-text-dialog` | Control-P in the draw-text example used an unbound variable as the stream |

Scigraph lost six helper functions and their exports that only served the missing
function; nothing in the tree used them.

## What was driven

### Start-up

The 88 entries below were started on both trees and their first pictures compared.
Differences: printed addresses (Clouseau, debugger), a printed number (`seos-wrfg`), an
animation frame (`animation-pulse`) and the longer prompt "Enter real number"
(`summation`). None is a defect.

- **Applications**: Clouseau on a class and on a list, debugger, Listener, functional
  geometry, ESA example.
- **Examples**: clim-fig, calculator, method-browser, address-book, dingus,
  modifier-demo, puzzle, colorslider, logic-cube, checkers, draggable-graph-demo,
  tabdemo, town-example, graph-toy, traffic-lights, image-transform-demo, file-manager,
  stopwatch, sheet-geometry, stream-test, summation, label-test, table-test,
  scroll-test, scroll-test-2, list-test, option-test, hbox-test, menu-test, slider-test,
  gadget-test, text-gadgets, accepting-values-test, hierarchy, tracking-pointer-test,
  selections-test, drag-and-drop-example, bordered-output, borders-and-outlines,
  tables-with-borders, draw-text-test, seos-baseline, seos-wrfg, indentation,
  graph-formatting-test, flipping-ink, pattern-design-test, patterns-overlap, wrfg-test,
  nested-clipping, misc-tests, drawing-tests, names-and-icons, reinitialize-frame,
  execute-frame-command, indirect-gestures, timer-gestures,
  presentation-translators-test, drag-test, dragndrop, text-size-test,
  render-image-tests, pixmaps, drawing-benchmark, coord-swizzling, unique-id-test,
  animation-pulse, concurrent-draw, concurrent-text, concurrent-grid, demodemo, views,
  image-viewer, font-selector, two-prompts, av-read-email, av-cmd-test, av-test,
  output-record-example-1, superapp.
- **No window in this survey**: Scigraph, because its start function returned at once;
  it was driven separately. `Examples/gadget-test-kr.lisp` cannot be loaded on either
  tree: no system contains it and it refers to a package symbol that does not exist.

### Sessions

The text of each window was compared with the base tree after every step. Some steps of
the scripts did not take effect, because a click found no target or an earlier input was
still open. Later scripts repeated part of them. Equal text therefore covers less than
all the steps of the scripts.

| Application | Checked |
|---|---|
| Clouseau | Navigation by pointer, Meta-L, history |
| `selections-test` | Copy a float, paste it with Control-V: works, because the frame binds the key itself. Control-Y does nothing: the frame has no input editor. The other types were not pasted. Checked by picture |
| Listener | Printed forms clicked and read back: list, keyword, nil, vector, `:\|a b\|`, pathname, string, 2D array, double, class, symbol, package. Show Command Table, Class Slots, Class Generic Functions, Package Users, Directory with `:Sort-By` and `:Style`, Apropos, Run, Set Package, Change and Up Directory |
| Debugger | Backtrace and restarts |
| Dialogs | `accepting-values-test`: interval, square, both clocks, tag, popup, list pane, text field, gadgets. Also address book, `av-test`, `av-cmd-test`, `av-read-email`, dingus, town example |
| Redisplay | unique-id test, views, stopwatch, puzzle, dingus, benchmark |
| Images | image viewer, Display Image in the Listener |
| Scigraph | Demo, bar and plain graphs, presentation types, graph dialog |
| Others | modifier demo, two prompts, summation, text gadgets, draw-text |

### Read, not driven

- `accept-from-string`: no caller in the applications or examples.
- Bitmap files: callers use `make-pattern-from-bitmap-file`, which is unchanged for them.
- Redisplay functions with changed argument lists: no application defines a method that
  no longer fits.
- Packages using both COMMON-LISP and CLIM: none in the tree.
- Default buttons with a heavy border: no caller of `:show-as-default` in the tree.

## Not checked

- In the Listener: accepting a subset with a default, null or a type, a union of number
  types, a boolean default, and the possibilities shown by Control-?.
- `Examples/` entries in the start-up list that are not in the session table were only
  started, not operated.
- Scigraph's dialogs other than the one for a graph, and Cancel in any of them. The graph
  dialog also ignores an edited name (`popup-accept-methods.lisp:110`), which was
  seen and not changed.
- The fixes on the SDL2 backend.

## Verification

Run on `7eac1799` with the flake's shell. `master` was at `474adfb0`, which this branch
contains, so there was nothing to merge. Only this report was added afterwards.

| Command | Exit | Printed |
|---|---|---|
| `scripts/gui-replay-all` | 0 | 29 runs: 24 pass, 5 known failures |
| `scripts/test` | 0 | 49 and 3115 checks pass; 87 warnings, baseline 87 |
| `scripts/properties --seed 1`, `2`, `3` | 0 each | 1207 checks: 1204 pass, 3 skipped as "deep budget only" |

Not run: `scripts/parity-genera`, `scripts/properties --planted`, `scripts/test-freetype`,
and the replays on SDL2.

Each new replay was run on the base tree and on this branch. The five for application
defects fail on the base tree and pass here. `app-listener-function` had a wait changed
after its run on the base tree and was not run there again.

When one of the five toolkit defects is fixed, its replay passes and `gui-replay-all`
fails until its line in `scripts/clx-known-failures.txt` is removed.
