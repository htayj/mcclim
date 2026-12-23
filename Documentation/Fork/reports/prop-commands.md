# prop-commands: command tables, parser and enabled commands

Branch `w/prop-commands`, brief 5.8 of `Documentation/Fork/plans/properties.md`.
Only `Tests/properties/commands/*` and this file changed.

- **33 properties.** 18 hold; 15 fail on unmodified code and are kept as known
  failures with pinned descriptors.
- **The two that matter most to an application**: a command cannot be read from a
  string at all (1), and on an interactive stream every argument after an integer
  or keyword is dropped (2).
- Section 4 of the plan lists no suspicion for this module.

## Results

Commands ran through `agent-job --memory-max 4G -- nix develop -c`, the last four
rows and both replays also through a shared `flock` slot.

| Command | Result |
|---|---|
| `scripts/properties --suite commands --seed 3` | exit 0, before the size cap below |
| `scripts/properties --suite commands --seed 11` | exit 0 |
| `scripts/properties --suite commands --seed 12` | exit 0 |
| `scripts/properties --planted --suite commands --seed 7` | exit 0, 6 of 6 caught |
| `--replay commands.tables.model:7:13:9 --defect commands.after-ignored` | exit 1, same shrunk descriptors as the planted run |
| the same replay without the defect | exit 0 |

    PROPERTY-RUN seed=12 budget=quick sbcl=2.6.8
     Did 50 checks.
        Pass: 50 (100%)
        Skip: 0 ( 0%)
        Fail: 0 ( 0%)

The 50 checks are 33 properties and 17 pins. Known failures count as passes.

    PROPERTY-RUN seed=7 budget=quick sbcl=2.6.8
    PLANTED-CAUGHT commands.after-ignored by commands.tables.model
    PLANTED-CAUGHT commands.disabled-set-shared by commands.enabled.model
    PLANTED-CAUGHT commands.inheritance-depth-one by commands.tables.model
    PLANTED-CAUGHT commands.lookup-ignores-modifiers by commands.keystrokes.events
    PLANTED-CAUGHT commands.remove-leaves-menu-item by commands.keystrokes.events
    PLANTED-CAUGHT commands.unparser-omits-keywords by commands.parser.line-round-trip
    PLANTED-SUMMARY defects=6 caught=6 survived=0

The brief asks for four of these defects. `after-ignored` and
`disabled-set-shared` are additions. Each is caught by a law, not by an
incidental error.

**Deep not run.** It was queued, but the job was stopped because the workstation
ran out of memory. I did not start it again: swap was still full, and the
driver's caps use wall time, so a loaded machine causes false timeouts. The
command is `scripts/properties --deep --suite commands --seed 5`. The full suite
with all modules was not run either.

## Known failures

`tables.lisp`, `ptypes.lisp`, `parsers.lisp` and `processor.lisp` are in
`Toolkits/CLIM/commands`. "Spec" is `commands.tex` in the Franz copy unless
another file is named.

### Parser

1. **A command cannot be read from a string.** `parser.string-round-trip`,
   pinned with a command without arguments. `accept-from-string` signals
   `no-applicable-method` for `presentation-replace-input`.
   - Cause: the `command-name` accept method always calls `throw-object-ptype*`
     (`ptypes.lisp:120`), which leaves through the branch of `accept-1` meant for
     pointer selections (`input-editor/accept.lisp`, near 188). That branch calls
     `(setf stream-activator)` and `presentation-replace-input`, and neither has a
     method for a string stream. The throw also comes before the success test on
     line 121, so an unknown name throws `nil`.
   - Required: `accept-from-string` is "like `accept`, except that the input is
     taken from string" (presentation-types.tex:1264).
2. **Arguments after an integer or keyword are dropped.**
   `parser.argument-after-lisp-token`, pinned `(:integer 0) (:integer 0)`.
   Typing `Do Thing 0 0` and Return gives `(com-alpha 0)`.
   - Cause: `accept-using-read` (`input-editor/accept.lisp:221`) uses `read`,
     which consumes the space after the token. After the argument,
     `stream-read-until-activated-p` (`input-editor/input-editing.lisp`, near 87)
     peeks for a delimiter, sees the next argument instead and skips to the end of
     the line. The gesture log of one run shows this order. Strings, booleans and
     `member` types leave the delimiter and work.
   - Required: the argument delimiters "separate the command arguments from each
     other" and include Space (:996).
3. **A trailing delimiter adds a keyword without a value.**
   `parser.omitted-keywords`. With two keyword arguments, one supplied, the text
   `Do Thing  :key-0 Red ` is read as `(com-alpha :key-0 :red :key-1)`. With other
   argument types the parser asks for more input instead.
   - Cause: the keyword parser has the first remaining keyword as its default
     (`parsers.lisp:82`). The unparser writes the delimiter before it knows that
     no arguments are left (`processor.lisp:106`), so its own output triggers this.
   - Required: only keyword arguments "explicitly supplied by the user" are
     included (:11).
4. **Completion recurses without end on a stream that is not interactive.**
   `parser.plain-input-stream`, pinned `(:color :red)`. `accept` of a `member`
   type on a direct instance of a `standard-extended-input-stream` subclass
   recurses between `complete-input` and `invoke-with-input-editing`; integers and
   strings work. The first version of the test exhausted the control stack and
   killed the SBCL image. The property stops at 50 levels.
   - Cause: `complete-input` starts input editing again each time, but
     `invoke-with-input-editing` (`input-editing.lisp:189-202`) calls back with the
     same stream if it is not interactive. The source of `complete-input` was not
     read; this follows from the backtrace.
   - Required: the specification does not cover this case separately. Endless
     recursion is wrong in any reading.

### Enabled commands

5. **Disabling or enabling a command signals if the frame has no menu bar.**
   `enabled.without-menu-bar`. The set of disabled commands does change first.
   - Cause: `menu-bar-refresh-command` (`gadgets/menu.lisp:59-61`) repaints
     `(frame-menu-bar-pane frame)` without checking for `nil`.
   - Required: the frame manager is notified "to update the appearance of the
     interface" (frames.tex:889). A menu bar is not a precondition.

### Tables

6. **An inherited menu item blocks one with the same name.**
   `menu.shadow-inherited-item`, pinned `"One" t`.
   - Cause: `add-menu-item-to-command-table` tests with `find-menu-item`, which
     searches inherited menus (`tables.lisp:406`, `390`).
   - Required: an error only if the item is "already present in the command
     table's menu" (:561); inheritance is "by union with shadowing" (:240).
7. **An inherited keystroke makes `:errorp nil` signal.**
   `keystrokes.replace-inherited`. Adding it signals `command-not-present`.
   - Cause: `tables.lisp:418` removes the inherited keystroke from the table's
     own menu, where it is not, with the default `:errorp t`.
   - Required: with `errorp` false the old item is "first removed" (:696), and
     no error is described.
8. **Removing an item that is only inherited signals nothing.**
   `menu.remove-inherited-item`. The item stays.
   - Cause: `tables.lisp:427` finds it in the parent, 428 deletes from the child.
   - Required: `command-not-present` (:574).
9. **A menu item named in another case is not removed, and nothing is
   signalled.** `menu.remove-ignores-case`.
   - Cause: found with `equalp`, deleted with `equal` (`tables.lisp:430`).
     By reading only, not tested: `:after` also compares with `equal` (264).
   - Required: case is ignored (:576).
10. **Command-line names are looked up by exact case.**
    `tables.line-name-ignores-case`.
    - Cause: the name table uses `equal` (`tables.lisp:33`).
    - Required: `find-command-from-command-line-name` "ignores character case"
      (:431).
11. **Removing a command removes a name that another command has taken.**
    `tables.line-name-taken-over`.
    - Cause: `tables.lisp:336` removes the name without checking its owner; line
      316 let the second command replace the first silently.
    - Required: the specification does not say what adding a taken name does. The
      two lookups are inverses (:446), and here they stop being so.
12. **`find-keystroke-item` signals `command-not-accessible`.**
    `keystrokes.missing-condition`.
    - Cause: `find-menu-item*` signals one condition for both callers
      (`tables.lisp:364`, `476`).
    - Required: `command-not-present` (:737). The copy in
      `Documentation/Specification` says `command-not-accessible`, so this is a
      difference between the copies.
13. **Redefining a table resets `inherit-menu`.**
    `tables.redefinition-keeps-inherit-menu`.
    - Cause: `define-command-table` always sets the slot (`tables.lisp:144`).
    - Required: new values for `inherit-from` and `menu`, other attributes left
      alone (:260). Low severity; read strictly, even an explicit `:inherit-menu`
      would be ignored.
14. **`command-name-from-symbol` removes more prefixes than `COM-`.**
    `tables.name-keeps-other-prefixes`, pinned `"CMD" ("SHOW")`.
    - Cause: `system/utilities.lisp:28-35` also strips `CMD-`, `ACT-`, `EXE-`,
      `TRN-` and `TRL-`. It looks deliberate.
    - Required: only `COM-` (:368).
15. **A command inherited along two paths is visited twice.**
    `tables.visit-commands-once`.
    - Cause: `apply-with-command-table-inheritance` (`tables.lisp:154`) does not
      remember visited tables.
    - Required: ambiguous. The function is applied "to all of the commands
      accessible" (:384), but in the order of `do-command-table-inheritance`, which
      is described as plain recursion. Franz also repeats, with a comment that it
      should not (`clim/command.lisp:305`), and
      `commands.command-table-inheritance.smoke` in `Tests/commands.lisp` accepts
      repeats. The lead may prefer to drop this one.

Strings with `"` or `\` also fail to round-trip. That is finding 5 of
prop-presentations, so the generator here leaves those characters out.

## What the passing properties cover

- `tables.model`: random operations on up to 6 tables against a model written
  from the specification. It compares presence, accessibility, names, menus,
  `:after` positions, keystrokes, sub-menu lookup and error classes after every
  operation. It skips operations that would run into findings 6 to 8 and 11.
- Adding and then removing a command restores the table; `:sort`; unknown and
  duplicate tables; redefinition.
- Keystroke lookup with key events and all modifier combinations in use;
  `lookup-keystroke-command-item` with numeric arguments.
- Round trip through the input editor on a raster pane, for values other than
  integers and keywords in any number and for any single value.
- Partial commands, disabled and unknown names, and per-frame enabling on the
  Null port.

## Differences from the brief

- The round trip runs on a raster pane, because an extended input stream without
  a pane runs into finding 4.
- Franz says menus and keystrokes are not inherited in the text of the lookup
  functions, and that they are in `define-command-table`. The model follows the
  latter. Sub-menus with a keystroke of their own are not searched, as in Franz's
  source.

## Notes

- Several shell reads of product files were denied during the work. The denied
  ones covered `gestures.lisp`, `standard-gestures.lisp`, `typed-output.lisp`,
  `complete-input.lisp`, `Tests/degraft-toolkit.lisp` and part of `accept.lisp`
  and `translators.lisp`. I did not repeat them, but a later search for
  `accept-using-read` printed `accept.lisp:219-264`, which overlaps one of them;
  finding 2 uses it.
- `tables.model` has `:max-size 40`, which limits it to about 50 operations in
  a deep run, because each operation is followed by a comparison of all tables.
  Whether every property then fits the deep cap has not been measured.
