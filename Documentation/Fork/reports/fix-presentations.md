# fix-presentations: the 17 findings of the presentation property suite

Branch `w/fix-presentations`, based on `16897d75`. The findings are numbered as
in `prop-presentations.md`.

- **11 findings are fixed**: 1, 2, 3, 4, 7, 11, 12, 13, 14, 15 and 16.
- **5 are not defects**: 5, 6, 9, 10 and 17. CLIM 72.0 on Genera does the same as
  the fork, and Genera comes first in the order of authority. For 5, 6, 9 and 10
  the fork therefore keeps text that does not read back, against §23.4 of the
  specification; for 17 it keeps a wrong "definitely not".
- **Finding 16 stops short of Genera on purpose**, because the full Genera
  behaviour broke the Listener's menu. See the notes.
- **1 is fixed in part**: 8. The `printer` option now works; the missing quotes
  are Genera's behaviour too.
- The property of 6 passes since the fix of 11. Those of 5, 8, 9, 10 and 17 stay
  marked as known failures, with "as on Genera" in their text.

**Decision for the lead**: 17 was fixed and then reverted because of the Genera
rule. If the specification should win there, revert `04e833b4`. The same holds
for the quoting part of 8, removed in `99266cde`.

## Findings

| # | Result | Genera | Commit |
|---|---|---|---|
| 1 | fixed | `t` matches every event | `bac4f632` |
| 2 | fixed | from `(integer * 2)`: 0 applies, 5 does not | `fa7f01b0` |
| 3 | fixed | parameters ignored; value tested unless definitive | `4bd344a0` |
| 4 | fixed | returns the character | `d5b7a88d` |
| 5 | not a defect | `"\""` comes back as `\"` | none |
| 6 | not a defect | `"1"` comes back as the integer 1 | `cdde5143` |
| 7 | fixed | prints `one` | `e53edb1a` |
| 8 | in part | prints `a,b, z`, then rejects it | `0e9f6178`, `99266cde` |
| 9 | not a defect | empty text signals a `parse-error` | none |
| 10 | not a defect | empty text signals a `parse-error` for `(sequence integer)` | none |
| 11 | fixed | all four separators tried work | `cdde5143` |
| 12 | fixed | signals `simple-parse-error` | `b721f3d3`, `92dcc45e` |
| 13 | fixed | predicate evaluated, also under two `not` | `dbc34fb7` |
| 14 | fixed, beyond Genera | signals an error | `dbc34fb7` |
| 15 | fixed | `T T` in both cases | `4f3030f3` |
| 16 | fixed, differs from Genera | `NIL NIL` for every `or` that is not a yes | `0a17de5d`, `63dec34d` |
| 17 | not a defect | `NIL T`, as in the fork | `3f434c2d`, reverted by `04e833b4` |

### Notes

- **1.** Fixed in `translators.lisp` alone. `gestures.lisp` was not changed.
- **3.** The comment protected against a definitive tester letting a wrong
  translator through. Two cases:
  - *A translator to an unrelated type.* `find-presentation-translators` returns
    these when `or`, `and` or `completion` is involved. This protection is kept:
    the types are compared again, exactly for `or` and `and`, by name otherwise.
  - *A value outside the parameters of the context.* This is not kept, because
    Genera and the specification both trust a definitive tester. A translator
    without a tester counts as definitive, so an integer 5 is now accepted from
    one in the context `(integer * 2)`, as on Genera.
- **4.** At the end of the text the fork signals a `parse-error`, Genera
  `end-of-file`.
- **6.** The value is still 1. `accept` of `integer` now takes the text `"1"` with
  its quotes, as a token, so `or` returns what its first type returns for the same
  text. That is what the property asks.
- **7.** `accept` now also uses the `name-key` and `partial-completers` of the type.
- **8.** Printers are called with `:acceptably`, as in Franz CLIM. A `name-key`
  must now return a string, as §23.8.5 says; before, any object was printed.
- **11.** Applies to `number` too. `accept` of a number now rejects text after
  the number, such as `1 x`. `(or integer string)` then returns the string `1 x`,
  as on Genera. Before, it returned 1.
- **12.** The method is in a file outside this brief, so an `:around` method in
  `standard-presentations.lisp` converts the condition. Streams with an input
  editor are unaffected. The new method added one style warning, so a redundant
  `presentation-typep` method for `expression` was removed.
- **14.** An abbreviation inside `not` works in `presentation-typep`.
  `expand-presentation-type-abbreviation` still leaves it alone.
- **16.** The answer for an `or` supertype is "not known" only if the subtype is
  related by name to at least two of its types, as `number` is to `real` and
  `complex`. Genera answers so for unrelated types too, and `0a17de5d` first did
  the same. The replay `debugger-abort` then failed at its last step: Exit in the
  Listener's menu did nothing.
  - *Mechanism, from reading the code.* The Listener reads in the context `(or command form)`. The default
    translator, with the highest priority, tests the object when the types do not
    decide, and every object is a `form`. It returned the menu item as a form.
  - *Why Genera is safe.* The identity translator in the Franz source, which
    descends from the same code, does not take "not known" as a maybe.
  - *What stays wrong.* `(completion (1 2 3 "foo"))` is still "definitely not" a
    subtype of `(or string integer)`, though each of its members is one or the
    other. `3588caca` changed that unit test and `63dec34d` changed it back, so it
    asserts what it did before this branch.
  - *To follow Genera fully*, the tester of `default-translator` in
    `builtin/global-commands.lisp:114` has to change first. It is outside this
    brief.

## Affected callers

None was edited. These follow from reading the code; the applications were not
run, apart from the GUI replays.

- `Applications/Listener/dev-commands.lisp:167-213` (finding 1): six translators
  with `:gesture t` now apply to every pointer button in a matching context.
- `Libraries/Drei/drei.lisp:123`, `Libraries/ESA/esa.lisp:725` and `1021`
  (finding 3): their contexts name a command table. Command translators in the
  frame's table now apply there even if the context's table does not inherit
  from the translator's.
- Contexts with an `or` type (finding 16): the default translator now tests the
  object of a presentation whose type is related to two of the types, such as a
  `number` presentation in the context `(or real complex)`.

`Examples/accepting-values-test.lisp` and `Applications/Scigraph` use subset and
bounded number types; I saw nothing there that depends on the old results.

## Genera probes

The forms and results are in `Tests/properties/presentations/genera/`, eight
probe files and a setup file. Load `00-setup.lisp` first and keep the order: 15 and
16 use the table from 10. They were run in two sessions. The probes for 8 were
corrected between the two: they had compared strings with `eql`.

In `16-command-contexts`, Genera signals an error because the probe has no frame.
It comes from `command-enabled`, which is called only after the types matched, for
the context's own table and for an unrelated one. That is the evidence that
Genera ignores the command table in step 2.

## Runs

The three final gates ran one after the other on the clean tree at `07ec0e87`,
at a load of about 6. Only this report was committed after them.

| Command | Exit | Printed |
|---|---|---|
| `scripts/properties` | 0 | 295 of 295 pass, seed 126870802542945683 |
| `scripts/test` | 0 | 49 of 49 and 2163 of 2163 pass; warnings 87 (baseline 87) |
| `scripts/gui-replay-all` | 0 | `PASS: 5 runs` |

`scripts/properties --planted --suite presentations --seed 7` caught 7 of 7 planted
defects. It ran before `63dec34d` and was not repeated.

### The `debugger-abort` regression

`debugger-abort` was replayed three times each on the presentations directory of
the base and of `64e39d3e`, alternating in one job, and then three times with the
fix `63dec34d`:

| Code | Exit statuses |
|---|---|
| base `16897d75` | 125, 0, 0 (the 125 is the 120 s timeout) |
| `64e39d3e` | 125, 1, 125 (both 125: no "Listener stopped" within 10 s) |
| with the fix `63dec34d` | 0, 0, 0 |

`menu-crossing 1 0` ran in the same alternation: 0, 0, 0 on the base, and 124
(timeout), 0, 0 on `64e39d3e`.

Earlier full replays also failed. At `92dcc45e`, `fig-undo-redo` hit the 120 s
timeout with the machine at load 51. At `64e39d3e`, `debugger-abort` and
`menu-crossing 1 0` failed. I did not find a cause in the code for the timeouts of
`fig-undo-redo` and `menu-crossing`.

## Not done

- Reading `extended-input/gestures.lisp:55-330` was refused by the permission
  system and not repeated, and so was one read that included part of
  `input-editor/complete-input.lisp`. Neither was needed.
- `accept` was tested on strings only, not on an interactive stream. This matters
  most for 4 and 11: `character` now returns after one character, and a number
  is read up to an activation or delimiter gesture.
- The commits before `4bd344a0` were made by a script that did not check the exit
  status. I checked their results by eye; the one for 16 did not build and was
  amended.
