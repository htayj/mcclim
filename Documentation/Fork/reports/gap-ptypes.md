# gap-ptypes: presentation types and accept

Branch `w/gap-ptypes`, based on master `7d83fd7f`, with master `d707922e` merged in.

- **The listed presentation type and accept gaps are closed.** `known-gaps.lisp` went from
  115 entries to 74. What it still lists for these groups is under "Open".
- **The three extra items are done**: `presentation-default-preprocessor` is defined, and
  `present` and `with-output-as-presentation` name their keyword arguments.
- **`accept` has a default help** (`902a96b0`, on top of master `66e4229b`). The Help key
  shows "You are being asked to enter an integer.", as in Franz. Help from an application
  or from an enclosing `accept` replaces it. Genera was not asked about the wording.
- **Prompts and printed lists change in applications.** See "What applications will notice".

## Changes

| Item | Commit | Now |
|---|---|---|
| Descriptions | `3a94872d`, `c5cdf5f3` | Ranges, choices, element types and plurals as on Genera; no error for `member`, `subset`, `null-or-type` |
| Separators | `5b32cb86` | `1, 2, 3`; no line breaks in subsets |
| `float` | `c03dd7cb` | `2` gives 2.0, and a ratio is accepted |
| `keyword` | `5e4b9fe7` | `foo` gives `:foo`; prints without the colon |
| `and` | `a6535112` | `accept` returns the type of the first member |
| `null-or-type` | `2da650da` | `None` is a completion |
| Default for an empty string | `f795203f` | Works for every type that was probed |
| `presentation-type-of` | `547632ee` | Keyword `symbol`, `nil` `null`, lists and vectors `expression` |
| Default preprocessor | `36af3738` | See below |
| `with-output-as-presentation` | `9a7970e8` | Names its arguments as the specification does; `:parent` also works where nested presentations are not allowed |
| `present` | `83844af3` | Names `:acceptably` and `:for-context-type` |

- `352cbab3` corrects two tests of these commits, and `af6f1864` moves the descriptions to
  `presentations/descriptions.lisp`. SBCL warns about each presentation method that is
  compiled in the file that defines its type, which put the warnings at 102 against 87.
  The new file is one more component in `clim-core.asd`, as agreed with the lead.
- **Already closed on master**: the default of an empty string for `integer`, `:start` and
  `:end`, `character`, and the end positions.
- **`presentation-default-preprocessor`** was defined under a misspelt name, and nothing
  called it. On Genera `accept` calls it once if a default was supplied, and
  `accept-from-string` never does (probe 82). The fork does the same. `pathname` merges its
  options into the default, and `sequence` makes a list of a single element.
- **`define-presentation-method`** adds `&allow-other-keys` to a method that has `&key`
  without it, if the generic function allows other keys. Such methods are valid on Genera.

## Where the fork still differs from Genera

Forms and answers: `Tests/properties/presentations/genera/`, files 70 to 82, CLIM 72.0.

| Form | Genera | Fork | Reason |
|---|---|---|---|
| Describe `(sequence-enumerated integer integer)` | `2 two integers` | `two integers` | Genera prints the count twice |
| Describe `(sequence-enumerated)` | Error | Empty text | Genera breaks |
| Describe `nil` | Error | `a nil` | Genera breaks |
| Describe a class without a type | `a PROBE-CLASS` | `a probe class` | Kept |
| Accept `"a, b"` as strings | `("a" " b")` | `("a" "b")` | Genera cannot read its own text |
| Accept `Red, Blue` as a subset | Parse error | Both | The same |
| Accept `""` as `string`, default `"d"` | `""` | `"d"` | The default would be unreachable |
| Accept `""` as `character` with a default | End of file error | The default | Genera breaks |
| `accept` from an empty string stream with a default | Parse error | The preprocessed default | The same rule as `accept-from-string` |
| Accept `clim:present` as `keyword` | `:present` | Parse error | Kept |
| Accept `"a"` with its quotes as `keyword` | `:a` | Parse error | Kept |
| Accept `foo bar` as `symbol` or `keyword` | Parse error | `foo`, position 3 | Kept |
| `sequence` preprocessor, default `(5)`, type `(sequence real)` | `nil` | The default | Genera breaks |
| Type of a structure without a presentation type | Its class name | `expression` | Not a listed gap |
| Accept an ambiguous prefix of a `member` | Never returns | Parse error | Genera breaks |

"Kept" means that the fork's behaviour was left as it was and no listed gap covers it.

## What applications will notice

- **Prompts are longer**, because descriptions name ranges, choices and element types.
  A subtype of `completion` is described by its choices and a subtype of `string` as a
  string: `package-name` in the Listener, and the type in `dragndrop-translator`. The
  `(integer 0 15)` subtype of the puzzle shows its range.
- **Lists print on one line** as `a, b`. Subsets had line breaks.
- **Keywords of type `keyword` print without the colon**, for example the orientation
  arguments of Listener commands.
- **`(present nil)` prints `None`**, and keywords have the type `symbol`. This shows in
  Listener apropos and in `describe` of `nil`.
- **Lists and vectors have the type `expression`** when they are presented without a type.
  Translators from `sequence`, such as sequence to expression and sequence to form in
  `global-commands.lisp`, no longer apply to them. Expression to form does.
- **`(or float integer)` reads `2` as 2.0.** Put `integer` first to get 2.
- **An empty string for `null-or-type` is a parse error** without a default, and so is one
  for a choice of one element. Both completed before.

## Tests

- Unit tests in `Tests/presentations/` cover each item. Run on the
  `Toolkits/` of `7d83fd7f`, 25 of them fail. The suite does not compile there until the
  method on `presentation-default-preprocessor` is taken out of the test file, because the
  name is undefined, so that run used a copy without the method.
- The property `presentations.describe.names-the-bounds` is new, with a planted defect and
  a pin. The round trip property now expects the first type of an `and`.
- The other items have unit tests and parity probes, and no new property.

## Runs

All on `4c627ac6`, which includes master `d707922e`. The default help came later; see below the table.

| Command | Result |
|---|---|
| `scripts/test` | Exit 0, no failures, 87 warnings (baseline 87) |
| `scripts/parity-genera` | Exit 0, 603 agree, 74 known gaps |
| `scripts/properties --seed N`, N from 1 to 12 | Exit 0 and `PASS` on all 12 |
| `scripts/properties --planted --seed N`, N from 1 to 3 | Exit 0 on all 3: `defects=87 pinned=87 random=86` |
| `scripts/gui-replay-all` | Exit 0, `PASS: 19 runs` |

The same gates ran again on `902a96b0`, which adds the default help. All of them exit 0
again: 87 warnings, 12 seeds, 3 planted seeds and 19 replays. The two tests of the help,
`accept.default-help` and `accept.help-gesture`, fail without the form.

## Open

- **Round trips** of strings with quotes, quoted digits and empty sequences are unchanged,
  because a user decision is pending.
- **Subsets with spaces**: five probes stay listed, because Genera keeps the space that it
  prints after a separator and cannot read its own text. Three of them
  (`accept.subset-spaces`, `accept-position.subset-spaces`, `accept-type.subset-spaces`)
  are entries that this branch added.
- **`accept.member-ambiguous`** stays listed, because Genera never returns.
- **Two `presentation-subtypep` probes** stay listed. That function was outside this task.
