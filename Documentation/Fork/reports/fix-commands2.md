# fix-commands2: the rest of the command findings

Branch `w/fix-commands2`, based on `7584de27`.

- **Seed 5150 is fixed.** It was a defect in the tables, not in the test. A sweep of
  30 seeds found no other failure in the commands suite.
- **Findings 2, 4, 5 and 14 of `fix-commands.md` are fixed.** Their known-failure
  marks are gone and their pins stay.
- **Finding 16 of `fix-presentations.md` now follows Genera fully.** Exit in the
  Listener's menu still works: `debugger-abort` passed in all 3 runs.
- **41 parity gaps are closed.** The five that stay in the commands group are
  deliberate.

- **Added later: seed 93 of `formatting.table.nested-tables-align` is fixed.** The
  layout was wrong, not the property. See "Nested tables".

**Two decisions for the lead:**

1. *Keyword names of several words.* The fork writes `:Very-Loud`, as Franz does;
   Genera writes `:Very Loud`. Genera cannot always read its own form back: with
   keywords `:count` and `:count-max` it rejects `Do Keys :Count 3`. I took that as
   "plainly broken". To follow Genera anyway, change
   `keyword-arg-name-from-symbol`, and the reader for strings with it.
2. *The priority of the default translator.* It is 100 here. The identity
   translator of Genera has the lowest precedence, so it can apply more often
   without taking over from others. See "Finding 16".

## Gates

### On the merged tree

On `bda2d278`, with `master` at `6facf03b` merged in. Only this report was committed
after them.

| Command | Result |
|---|---|
| `scripts/test` | exit 0, 49 and 2262 checks, 87 warnings (baseline 87) |
| `scripts/parity-genera` | exit 0, 793 checks |
| `scripts/gui-replay-all` | exit 0, 19 runs |
| All property suites, seeds 1 2 3 7 21 42 93 99 1234 5150 31337 777777 20261223 | exit 0 on all 13 |
| Formatting suite alone, seeds 61 77 81 82 101 to 113 | exit 0 on all 17, so 30 seeds with the above |
| Planted defects of the formatting suite, seed 7 | 9 of 9 caught |

### Before the merge

On `4466085b`.

| Command | Result |
|---|---|
| `scripts/test` | exit 0, 49 and 2262 checks, 87 warnings (baseline 87) |
| `scripts/parity-genera` | exit 0, 793 checks |
| `scripts/gui-replay-all` | exit 0, 10 runs |
| All property suites, seeds 1 2 3 7 21 42 99 1234 5150 31337 777777 20261223 | exit 0 on all 12 |
| Planted defects, seed 7, suites commands and presentations | 6 of 6 and 7 of 7 caught |
| Commands suite, 30 seeds: the 12 above, 61, 77 and 101 to 116 | exit 0 on all, at `a17cbbca` |

The gates ran in a copy of the worktree. The property system was compiled there once,
with 0 warnings, and then `scripts/run-properties.lisp` ran once for each seed;
`scripts/properties` itself would compile it again every time.

**Before the fixes:**

- Seed 5150 failed in `commands.tables.model`, in its trial and in the new pin.
- The properties of 2, 4, 5 and 14 were marked as known failures, which the suite
  only accepts while they fail.
- The 41 gaps were listed, which the parity suite only accepts while they disagree.
- The old unit tests asserted the opposite of the four new answers of finding 16. The
  new tests of the tester and of abbreviated names were not run on the old code.

## What changed

| Commit | Change |
|---|---|
| `a17cbbca` | Seed 5150: replacing a command hid an inherited menu item of the same name |
| `a531888d` | 14: only `COM-` is removed from a symbol, as the specification says |
| `a588f53e` | 5: a command can be disabled in a frame without a menu bar |
| `dea50e40` | 2: arguments after an integer or keyword are no longer dropped |
| `20111898` | 4: completion ends on a stream that is not interactive |
| `2ee0ac7c` | Each word of a command name can be abbreviated in a string |
| `71128c14` | Keyword names are written capitalized |
| `e64bea65` | The default is returned for an empty string |
| `e557b8b2` | `accept-from-string` returns the right position and obeys `:end` |
| `3769c876` | 16: the tester of the default translator |
| `4466085b` | 16: `presentation-subtypep` with an `or` supertype |

**Seed 5150.** `add-command-to-command-table` removed the old command with its own
menu item, and then looked the menu name up again. It found the inherited item and
hid it. The name is now released first. Pinned as `commands.tables.model.pin-1`.

**Abbreviated names.** As on Genera, words can be left out only at the end of the
input. `Duplicate abc 4` for `Duplicate Item abc 4` was accepted before and is now a
parse error.

**Position and `:end`** were not in the brief. `accept.default.empty` could not close
without the position, and `:end` is ignored in the same function.

## Finding 16

`presentation-subtypep` now answers "not known" for every `or` supertype that is not a
yes. The subtype `t` stays a definite no, also as on Genera.

The default translator used to test the object against the whole `or` type. In the
context `(or command form)` every object passes, because every object is a `form`. Its
tester now needs a type in the `or` that is related by name to the type of the
presentation.

**Correction to `fix-presentations.md`.** It inferred from the Franz source that the
identity translator does not treat "not known" as a maybe. Live Genera does: it applies
to a `menu-item` in `(or command form)`. It is harmless there because of its low
precedence. With priority 100 here, the translator would also hand a symbol to the
Listener as an unquoted form.

So the fork differs from Genera on purpose in these cases:

| Object, type, context | Genera | Fork |
|---|---|---|
| `x`, `menu-item`, `(or command form)` | applies | does not |
| `5`, `t`, `(or symbol integer)` | applies | does not |
| `x`, `expression`, `(or symbol integer)` | applies | does not |
| `1`, `(member 1 2 3 "foo")`, `(or string integer)` | applies | does not |

**New finding, not changed.** Without an `or`, Genera also tests the object when only the
parameters differ: 2 of type `(integer 0 9)` applies in the context `(integer 0 3)`, and
1 of type `integer` in `(member 1 2)`. The fork takes the definite no.

## Nested tables

Commit `bda2d278`. A nested table is an object on a line of text. A `:baseline` cell took
the baseline of that line, even if the table held no text. In the case of seed 93 the
table holds one box of height 1, the baseline was 10, and the row became 10 high.

The specification aligns textual cells on their baselines and graphical cells at the
bottom. Genera signals an error for `:baseline`. The baseline is now that of the first
string in the cell, and a cell without one goes to the bottom. This also corrects a
nested table with text below a box: its text did not line up with the text beside it.

The case is pinned. `formatting.table.nested-tables-align-on-their-text` is new, with two
pins. With seed 93 both properties fail on the old code and pass on the new.

## Gaps that stay

- `command-present-in-command-table-p` with a table name (5 probes). The specification
  asks for a designator, and Genera accepts a name in
  `command-accessible-in-command-table-p`. The entry in `known-gaps.lisp` says so now.
- `accept-position.float-integer` and `accept-position.keyword` signal a parse error,
  as their `accept` probes do. They moved to that group.

## Other differences from Genera

- An empty string for `command` with a default returns the default, as specified.
  Genera returns `NIL`.
- `set abc`, with commands `Set` (one string) and `Set Colour`, gives `(set "abc")`.
  Genera signals a parse error.
- Leading spaces before a command name are skipped. Genera returns `NIL`.

## Affected callers

- **The returned position**: none. `accept-values-macro.lisp:229`,
  `accept-values-mixin.lisp:152` and the accept method of `or`
  (`standard-presentations.lisp:983`) use only the object and the type.
- **The default for an empty string**: `av-accept-from-stream` in
  `accept-values-macro.lisp` passes a default. An emptied field in a dialog used to
  signal a missing method there; it now takes the default. Seen in the code, not run.
- **14**: names starting with `cmd-` or `act-` keep the prefix where they are shown, as
  in `Examples/sheet-geometry.lisp` and `Examples/selections-test.lisp`.

## Genera probes

Forms and results are in `Tests/properties/commands/genera/`. Load
`Tests/parity/genera/guest/streams.lisp`, `probes/prelude.lisp` and `guest/runner.lisp`
first. `sh p`, which two commands match, gave no answer within 3 s.

## Notes

- `Tests/parity/genera/results.txt` was not regenerated, so it shows the old values.
- `Toolkits/CLIM/utilities.lisp` holds a second definition of
  `command-name-from-symbol`. No system loads that file; I left it alone.
- `%accept-cases` in `Tests/presentations/standard-presentations.lisp` still allows a
  position one past the expected one. It could now be exact.
- One shell read and one shell edit that named `complete-input.lisp` were refused by the
  permission system. I used the file tools instead, as the brief asks.
