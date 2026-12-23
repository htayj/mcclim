# prop-commands: work in progress

Paused on the lead's request (workstation out of memory). Not finished, not
committed. Nothing below is a final result.

## State

- Written: `generators.lisp`, `tables.lisp`, `parsing.lisp`, `planted.lisp` in
  `Tests/properties/commands`. `regressions.lisp` is still the stub.
- One run so far: `scripts/properties --suite commands --seed 1`. It built
  without warnings and ended in a crash of the SBCL image in
  `commands.parser.stream-round-trip`, so the properties after it have not run.
- `commands.tables.model` failed in that run because of an error in the test
  (`multiple-value-call` on a function that returns no values). Edited since;
  not run again.
- Not run: planted defects, replay, deep budget, other seeds.

## Failures seen with seed 1, to be pinned as known failures

Spec references are to the Franz copy of `commands.tex`. Causes are in
`Toolkits/CLIM/commands/tables.lisp` unless another file is named.

| Property | Shrunk | Cause | Specification |
|---|---|---|---|
| `commands.tables.visit-commands-once` | `(:command-forest (:table nil nil) (:table (0) nil) (:table (1 2) nil))` | 153, `apply-with-command-table-inheritance` repeats shared ancestors | "all of the commands accessible"; ambiguous, and Franz repeats them too |
| `commands.menu.shadow-inherited-item` | `"One" t` | `find-menu-item` searches inherited menus in `add-menu-item-to-command-table` | error only if present in the table's own menu; inheritance is "union with shadowing" |
| `commands.menu.remove-inherited-item` | `"One" t` | `remove-menu-item-from-command-table` finds the inherited item, deletes nothing | `command-not-present` |
| `commands.keystrokes.replace-inherited` | `:commands-x t` | `add-menu-item-to-command-table` calls `remove-keystroke-from-command-table` for an inherited item, which signals despite `:errorp nil` | no error; old item removed if present |
| `commands.menu.remove-ignores-case` | `"One" :upcase` | found with `equalp`, deleted with `equal` | case ignored |
| `commands.tables.line-name-ignores-case` | `"One" :upcase` | `command-line-names` is an `equal` table | case ignored |
| `commands.tables.line-name-taken-over` | `"One" t` | `remove-command-from-command-table` removes the name even if another command now has it | not stated directly; the two lookups are inverses |
| `commands.keystrokes.missing-condition` | `:commands-x` | `find-menu-item*` signals `command-not-accessible` | `command-not-present`; the McCLIM copy differs |
| `commands.tables.redefinition` | `t "One"` | `define-command-table` resets `inherit-menu` | other attributes are left alone |
| `commands.tables.name-from-symbol` | `"CMD-" ("SHOW")` | `Toolkits/CLIM/system/utilities.lisp:23` strips more prefixes than `COM-` | only `COM-` is removed |

## Open

- `commands.parser.string-round-trip`, shrunk to a command without arguments:
  no applicable method for `presentation-replace-input` on a
  `string-input-stream`. Could be the product or how the test calls it; not
  diagnosed.
- `commands.parser.stream-round-trip`: control stack exhausted, with repeated
  `invoke-with-input-editing :around` frames. Not diagnosed. Until it is, this
  property must not run in the suite, because it kills the image.

## Next steps after RESUME

1. Diagnose the two parser failures in one small image.
2. Rerun quick; fix test errors; pin the known failures in `regressions.lisp`.
3. Run planted defects, one planted replay, further seeds and one deep run.
4. Replace this file with the final report, commit, `hc send` to `t2dm`.

Two file reads were denied during the work (`gestures.lisp`,
`standard-gestures.lisp`, the end of `accept.lisp`, `typed-output.lisp`,
`Tests/degraft-toolkit.lisp`), so causes in those files have not been read.
