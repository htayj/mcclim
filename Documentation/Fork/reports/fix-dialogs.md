# fix-dialogs: dialog and menu defects

Branch `w/fix-dialogs`, based on `d6402941`. It fixes the dialog and menu defects
pinned in `app-audit2.md` (1, 2, 5 and the question about an emptied field) and the
three `robust.known` defects of `robust-fuzz.md`. No trial of the robustness
properties ends early any more; the code that did this is removed.

## Behaviour changes that applications will notice

1. **Cancel invokes the ABORT restart.** `accepting-values` used to return to its
   caller. An application that does not handle ABORT now leaves the command that opened
   the dialog, and code after `accepting-values` does not run.
2. **`accept-from-string` signals an error for text that matches no completion.** It
   returned NIL. The error is `simple-completion-error`, a `parse-error`. Text that
   matches several completions is refused in the same way. Types that allow any input,
   such as `pathname`, accept what they accepted before.
3. **An emptied dialog field keeps its current value**, not the default it opened with.
   An emptied **string** field becomes `""`, also when it has a default.
4. **The menu bar of a frame does nothing while a dialog in a window of its own is
   open.** Its commands used to run inside of the dialog.
5. **What follows a text field or text editor in a dialog starts below it.** Dialogs
   with several text fields are taller. Text on the same line as the field is level with
   the bottom of the field and not with its top.

## The defects

| Defect | Cause | Commit | Test |
|---|---|---|---|
| Labels of dialog buttons shift | A border was drawn around whole pixels, but its contents stayed at a fractional position; highlighting the border moved it | `4faf5367` | property `formatting.border.highlighting-keeps-the-bounds`, replay `app-button-drift` |
| Cancel returns to the caller | The `cancel` restart returned from the dialog | `98bef0ce` | `Tests/degraft-toolkit.lisp`, replay `app-dialog-cancel` |
| Text editor covers the exit boxes | The height of the line with the gadget was forgotten when its record was closed | `69057c16` | replay `app-editor-overlap` |
| Menu bar answers an open menu | The item went to the innermost context that takes a menu item, which was the open menu's | `97d436ff` | `robust.null.input-is-handled.menu-bar-under-translator-menu` |
| Menu bar runs commands in a dialog | `invoke-callback` binds `*application-frame*` to the frame of the gadget, so nothing told the two frames apart | `6d794e5e` | `robust.null.input-is-handled.menu-bar-under-dialog` |
| NIL accepted from a string | `complete-input` ignored that nothing matched | `d921d671` | property `input.completion.unmatched-text-is-refused` |
| Missing argument is presented | Refused text was tested with `presentation-typep`, which is true of anything for a type without a class | `f114341b` | `robust.null.input-is-handled.missing-argument` |
| Emptied field takes its opening default | The field was read with that default | `c834647f` | replay `app-emptied-field` |

app-audit2 suspected the cache of the buttons for the first defect. It is not the cause:
nothing moved at a whole or a fractional position until a button was highlighted.

**The address book and Scigraph** needed no change. `app-address-book-cancel` checks
that New and then Cancel adds no address; `app-scigraph-cancel` checks that Cancel
restores a slot that the dialog changed. Both fail if Cancel returns as it did before.

## What Genera does

CLIM 72.0 on Genera 8.5. The forms and answers are in
`Tests/properties/robust/genera/`; its README says how to run them.

| Question | Genera | Here |
|---|---|---|
| Integer field, default 1, set to 5, emptied | 5 | the same |
| Integer field without a default, set to 7, emptied (seen, not in the recorded answers) | 7 | the same |
| String field, default `"name"`, emptied | `""` | the same |
| Field without a value | description of the type, nothing is presented | the same |
| Text that does not parse | an "Input error" window; the field stays open | the text stays in the field in red |
| Abort | the caller's ABORT restart | the same |
| `accept-from-string`, text without a completion | `simple-completion-error` | the same |

**Divergences, where Genera does not return at all:**

- `accept-from-string` with text that matches several completions (`"tw"` for "two" and
  "twin") hangs. Here it signals `simple-completion-error`.
- `accept-from-string` with `:allow-any-input t` and text without a completion hangs.
  Here the completion returns NIL and the text, as the specification says.

**Not asked on Genera: the menu bar** during a menu or dialog. The command menu of the
probe frame stayed empty. The fix follows Franz (`clim/frames.lisp`, 1378-1410), where a
menu command is typed `command` and runs only if its frame is the application frame.
Franz beeps otherwise; here nothing happens.

## Planted defects

Each new property and pin has a planted defect that it catches:
`formatting.border-bounds-are-rounded`, `robust.menu-bar-answers-open-menus`,
`robust.menu-bar-answers-other-frames`, `robust.refused-text-becomes-a-value`,
`input.unmatched-text-is-accepted`, `input.string-completion-refuses-any-input`.

## Changes outside of my files

Agreed with the lead: `%prepare-bordered-output-record` in
`Toolkits/CLIM/extended-output/bordered-output.lisp`; `run-dialog` in
`Tests/degraft-toolkit.lisp`; `complete-input-by-character` and the two methods that
call it in `Toolkits/CLIM/input-editor/complete-input.lisp`.

## Open

- **Closing the window of a dialog** with the window manager returns to the caller as if
  the dialog had been submitted. Read from the code, not tested.
- **A field takes the program's default again on Genera** once another field is edited, if
  the program passes the same `:default` each time: 5 went back to 1. Here it stays 5.
  Seen on Genera, not changed.

## Checks

Master was at the base of the branch, `d6402941`, so there was nothing to merge.
Everything below ran on `1a5ef85f`; only this report was added after it.

| Check | Result |
|---|---|
| Properties, all suites, seeds 1 to 12 | exit 0 for each |
| Planted defects, all suites, seeds 1 to 3 | exit 0 for each, 117 defects, 117 pinned |
| `scripts/test` | exit 0, 87 warnings, baseline 87 |
| `scripts/parity-genera` | exit 0 |
| `scripts/gui-replay-all` | exit 0, 39 runs; `app-sequence-default` and `app-wrapped-command` stay listed as known failures |
| `fuzz-examples 1 1 60` on `bordered-output` | passed, 0 pixels differ |
| `fuzz-examples 1 1 60` on `clim-demo.borders-and-outlines:frame` and `tables-with-borders` | passed, 0 pixels differ |

The property seeds ran several at a time after one build, with the two commands that
`scripts/properties` runs, and not through that script itself.

Shown to fail without its fix: the border property (fix reversed), the cancel replays
(old `cancel` clause), `app-emptied-field` (commit `6d794e5e`: the field went back to 1),
the three robustness pins and the replays of app-audit2 (before the fixes). `97d436ff`
was checked alone on the robustness suite, 3 seeds and planted; the later commits were
checked only together.

Not run: `--deep` budgets, the SDL2 backend, a window manager.

## A dialog inside a pane

`Tests/properties/robust/dialogs.lisp`, suite `robust`, on the raster backend.

- A dialog leaves its pane as it was: the same output history, the same cursor and, after the next
  output, the same pixels as without the dialog. This holds after Exit, after Cancel and after an
  error in the first or a later pass, also if the cursor was in the middle of a line. Before, an
  empty text record stayed behind, and an error in the first pass left the cursor where it was.
- What is done while a field is edited waits and is done in its order. Before, only the last action
  was done, so a changed value could be lost. A field that waits to be opened is left out if another
  action follows it, and what still waits when the dialog ends goes with it.
- The menu bar of the frame keeps its place, its items and its look while the dialog is open. An item
  does nothing meanwhile, unless the command table of the dialog has its command. Before, the bar
  showed the table of the dialog, so it lost its items and all panes moved. Replay `menu-bar-dialog`.
- The label is broken between words, whatever the pane does at the end of a line. Before, it was
  broken like the text of the pane, in an interactor at any character, and not at all when the dialog
  was displayed again.

Known: if a program changes the value of a closed text field, the field shows the new value, but its
text is still the old one. If the field is opened and accepted then, the old value comes back. No
gesture does this: only gadget fields change their value in this way, and they keep no text.
