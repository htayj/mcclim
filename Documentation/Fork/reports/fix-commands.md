# fix-commands: the known failures of the command properties

Branch `w/fix-commands`. The 15 findings are those of `prop-commands.md`.

- **Fixed: 1, 3, 7, 8, 9, 10, 11, 12, 13.**
- **Not a defect: 15, and 6 for `:errorp t`.** Genera does what McCLIM does.
- **Not fixed: 2, 4, 5, 14.** Each is caused in a file outside this brief. A
  small fix for each is given below; it was tried in memory and makes the
  property and its pins pass.

**Decision for the lead:** who applies those four fixes. When one lands, the
`:known-failure` mark of its property has to go in the same commit, or
`scripts/properties` fails with "Unexpected success".

## Gates

**`scripts/properties` exits 1, on this branch and on plain `master`.** The slanted
arc bounds are now right, but `records.arc-stays-in-bounds` is still marked as a
known failure. The mark is at `Tests/properties/records/replay.lisp:188`, outside
this brief. It has to be removed before this gate can pass.

Run on 322bdd16, which has `master` at 6f8e6b70 merged in. Only this report was
added afterwards.

| Command | Result |
|---|---|
| `scripts/test` | exit 0, 2,185 of 2,185 checks, 87 warnings (baseline 87) |
| `scripts/properties` | **exit 1**, 896 of 898 checks; the 2 failures are the mark above and its pin. Seed 2825129574258839860 |
| `scripts/properties --seed 20261223` | **exit 1**, 894 of 898 checks: the same 2, and the 2 below |
| `scripts/gui-replay-all` | exit 0, 10 of 10 runs |
| `scripts/properties --planted --suite commands --seed 7` | exit 0, 6 of 6 caught |

An export of `master` at 6f8e6b70, without this branch:

| Command | Result |
|---|---|
| `scripts/properties --suite records` | exit 1, 49 of 51 checks, the same mark and pin |
| `scripts/properties --seed 20261223` | exit 1, 891 of 895 checks, the same 4 failures |

With seed 20261223 two more properties fail on both trees:

- `layout.frame.history`, trial 8, size 6. `fix-sheets.md` already records it.
- `records.replay-restores-cleared-canvas`, trial 6, size 9. No earlier report
  mentions it. The scene draws a line of length zero and an arc of an ellipse.

No property of the commands suite fails in these runs. Earlier runs:

- Seeds 3, 11 and 77, before the last two merges: all 53 command property checks
  and all 142 unit checks of that run pass.
- Each fix commit alone, seed 12: its command properties pass. The unit tests fail
  in the commits before 343ce165, which removed tests of the end position of
  `accept-from-string` (see "Remaining differences").
- `scripts/test` on 7206b972 exited 1 with 88 warnings. The accept method of
  `keyword-argument-name` was compiled in the same file as its type; it is now in
  `processor.lisp`.
- One job was killed by `systemd-oomd` under memory pressure on the whole machine.
  Its run was repeated and passed.

The deep budget was not run.

## Findings

| | Finding | Result |
|---|---|---|
| 1 | A command cannot be read from a string | Fixed |
| 2 | Arguments after an integer or keyword are dropped | Not fixed: `input-editor/accept.lisp` |
| 3 | A trailing delimiter adds a keyword without a value | Fixed |
| 4 | Completion recurses without end | Not fixed: `input-editor/complete-input.lisp` |
| 5 | Disabling a command signals without a menu bar | Not fixed: `gadgets/menu.lisp` |
| 6 | An inherited menu item blocks one with the same name | Not a defect with `:errorp t`; `:errorp nil` fixed with 8 |
| 7 | An inherited keystroke makes `:errorp nil` signal | Fixed |
| 8 | Removing an inherited item does nothing, silently | Fixed, as Genera does it |
| 9 | A menu item named in another case is not removed | Fixed, also for `:after` |
| 10 | Command-line names are looked up by exact case | Fixed |
| 11 | Removing a command removes a name another has taken | Fixed |
| 12 | `find-keystroke-item` signals `command-not-accessible` | Fixed, also for `find-menu-item` |
| 13 | Redefining a table resets `inherit-menu` | Fixed, following the specification |
| 14 | `command-name-from-symbol` removes more than `COM-` | Not fixed: `system/utilities.lisp` |
| 15 | A command inherited along two paths is visited twice | Not a defect |

### What changed

- **1.** There were two causes. The name parser threw its result to the input
  context, which needs methods a string stream does not have; it now does so only
  on an input editing stream. Completion on a string also stops at the first
  space, so `Do Thing` was read as `Do`; names are now matched to the longest
  one. As on Genera, missing arguments and extra text signal a parse error.
- **3.** An empty keyword name no longer chooses the first remaining keyword, and
  the unparser writes a delimiter only before an argument. `:color` with no value
  is a parse error. The keyword name has its own presentation type,
  `keyword-argument-name`, as in Franz.
- **8.** The child table records which inherited items were removed from it. The
  parent keeps them. Redefining the table with `:inherit-menu` true brings them
  back, as on Genera.
- **9.** An `:after` string that names no item signals `command-not-present`. It
  used to be a type error from `(setf cdr)`.
- **11.** The command that loses its name stays in the table without one.
- **12.** The Franz copy of the specification says `command-not-accessible` for
  `find-menu-item`. Genera and the Franz source signal `command-not-present`.

### Fixes for the four that are not mine

2, in `accept-using-read`: `read` consumes the space after the token.

    (read stream)  ->  (read-preserving-whitespace stream)

4, in `complete-input`: the method for any stream starts input editing even if
the stream is not interactive, and `invoke-with-input-editing` then calls back
with the same stream. It should start editing only if `interactive-stream-p`, and
otherwise do what the `string-input-stream` method does.

5, in `menu-bar-refresh-command`:

    (when-let ((menu-bar (frame-menu-bar-pane frame)))
      (dispatch-repaint menu-bar +everywhere+))

14, in `command-name-from-symbol`: test only for `COM-`. The names of commands and
translators starting with `CMD-`, `ACT-`, `EXE-`, `TRN-` or `TRL-` then keep the
prefix where they are shown. Examples are `sheet-geometry.lisp` (`cmd-`) and
`selections-test.lisp` (`act-`).

## Genera

CLIM 72.0 on Genera 8.5. `T`, `:menu` and so on are values of `:inherit-menu`.

| Probe | Result |
|---|---|
| Parent has "One"; add "One" to the child | `T`, `:menu`: `command-already-present`. `NIL`, `:keystrokes`: added |
| Remove the inherited "One" from the child | `T`, `:menu`: no condition, child empty, parent keeps it. `NIL`, `:keystrokes`: `command-not-present` |
| Add an inherited keystroke with `:errorp nil` | No condition for any value |
| Add an item to the parent after the child was made | The child does not get it |
| `:after "ONE"` with an item "One" | Added after it |
| `:after "Absent"` | `command-not-present`, menu unchanged |
| Remove "ONE" with an item "One" | Removed |
| Look up "ONE" with a command "One" | Found |
| Command B takes the name of A | No condition. A stays, its name is `NIL`; removing A leaves B's name |
| Missing keystroke, missing menu item | `command-not-present` for both |
| Missing command-line name | `command-not-accessible` |
| Redefine a child that inherited "One", with a parent holding "Two" | No `:inherit-menu`: "One". `T`: "One", "Two". Then `NIL`: "One", "Two" |
| `command-name-from-symbol` | "Show File", "Cmd Show", "Act Show", "Exe Show", "Trn Show", "Trl Show" |
| Table with two parents that share a parent holding `fc-a` | `fc-a` twice; visits: table, left, root, right, root |

Commands read from a string, with `Do Nothing ()`, `Do Two (integer integer)`,
`Do Keys (&key color count)` and `Do Mixed (integer &key color)`:

| Text | Result |
|---|---|
| `Do Nothing`, `do nothing`, with or without a final space | `(com-none)` |
| `Do Two 1 2`, with or without a final space | `(com-two 1 2)` |
| `Do Two`, `Do Two 1`, `Do Two 1 2 3` | `simple-parse-error` |
| `Do Keys`, `Do Keys ` | `(com-keys)` |
| `Do Keys :Color Red `, `Do Keys :Count 3 :Color Green` | as typed, no other keyword |
| `Do Keys :Color` | `empty-completion-error` |
| `Do Mixed 1 `, `Do Mixed 1 :Color Green` | `(com-mixed 1)`, `(com-mixed 1 :color :green)` |
| `Absent` | `simple-completion-error` |
| empty | `NIL` |
| `Do`, a prefix of every name | no answer in 6 s |

Commands are written without a final delimiter: `Do Nothing`, `Do Keys`,
`Do Mixed 1`.

The central forms, for repeating this:

    (let* ((parent (make-command-table (gensym)))
           (dummy (add-menu-item-to-command-table parent "One" :command '(fc-a)))
           (child (make-command-table (gensym) :inherit-from (list parent)
                                               :inherit-menu t)))
      (remove-menu-item-from-command-table child "One")
      (list (find-menu-item "One" child :errorp nil)
            (find-menu-item "One" parent :errorp nil)))

    (accept-from-string '(command :command-table fd-parser-table) "Do Two 1")

Two warnings about the oracle. `accept-from-string` can loop, as with `Do`, so run
each case in a process of its own with a deadline. Redefining a command from a
second request file also gave no answer until the limit; new names worked.

## Remaining differences from Genera

- **Genera copies menus when a table is made; McCLIM looks them up.** An item
  added to a parent later appears in the child here, but not on Genera. Copying
  would empty the ESA tables, which are filled after they are inherited, and
  `Tests/commands.lisp` tests the lookup. 13 therefore follows the specification
  ("leaves the other attributes ... alone"): the redefined child shows "Two".
- Removing a keystroke that is only inherited still signals
  `command-not-present`. Genera was not asked.
- An empty string is a parse error here and `NIL` on Genera.
- Values that are read back use McCLIM's lower-case keyword names (`:color`).
- **New finding, outside these files:** the position returned by
  `accept-from-string` is one past the end, for example 11 for `Do Nothing`
  against 10 on Genera. `with-accept-activators` (`input-editor/accept.lisp:41`)
  consumes the final gesture after the parser has returned.

## Affected callers

None found by searching the tree. `accept-from-string` is not called with a
command type, no code gives a string for `:after`, and the only handlers for
these conditions (`Drei/drei.lisp:126`, `ESA/esa.lisp:1024`) name both.

## Tests

- The marks of 1, 3, 6 to 13 and 15 are gone and every pinned descriptor is kept.
  The property of 15 now checks the order of visits, and is renamed
  `commands.tables.visit-order`. Those of 6 and 8 changed to what Genera does.
- New properties: `parser.trailing-delimiter`, `parser.unparser-delimiters`,
  `menu.after-ignores-case`.
- New tests in `Tests/commands.lisp` hold the strings of the table above.
