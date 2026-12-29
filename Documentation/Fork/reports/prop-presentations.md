# prop-presentations: presentation type properties

Branch `w/prop-presentations`, based on `43693062`. Brief 5.6 of
`Documentation/Fork/plans/properties.md` is done. Only
`Tests/properties/presentations/*` and this report changed.

- **The quick run passes**: 101 checks, including 19 known failures with 23
  pinned descriptors.
- **All 7 planted defects are caught**, the four of the brief and three more.
- **The 19 known failures come from 17 defects in product code**, listed below.
  The most serious: a translator with `:gesture t` never matches an event, and
  type parameters stop translators from applying where the specification says
  they must not.
- Section 4 of the plan lists no suspicion in this module, so there is none to
  confirm or refute.

## Results

All commands ran through `agent-job --memory-max 4G -- nix develop -c`.

| Command | Result |
|---|---|
| `scripts/properties --suite presentations --seed 20261223` | exit 0 |
| `scripts/properties --planted --suite presentations --seed 7` | exit 0 |
| `scripts/properties --deep --suite presentations --seed 5` | exit 0, about one minute |
| `scripts/properties --suite self-test --seed 3` | exit 0, 194 of 194 pass; checks the new generators |
| 12 further seeds in one image, quick | 12 of 12 pass |

Quick run:

    PROPERTY-RUN seed=20261223 budget=quick sbcl=2.6.8
    Did 101 checks.
       Pass: 101 (100%)
       Skip: 0 ( 0%)
       Fail: 0 ( 0%)

Deep run:

    PROPERTY-RUN seed=5 budget=deep sbcl=2.6.8
    Did 101 checks.
       Pass: 101 (100%)
       Fail: 0 ( 0%)

Planted defects:

    PROPERTY-RUN seed=7 budget=quick sbcl=2.6.8
    PLANTED-CAUGHT presentations.integer-ignores-high-bound by presentations.subtypep.integer-intervals
    PLANTED-CAUGHT presentations.low-order-priority-ignored by presentations.translators.applicable
    PLANTED-CAUGHT presentations.member-tested-with-eq by presentations.specifier.expansion-idempotent
    PLANTED-CAUGHT presentations.numbers-read-in-octal by presentations.rejects.out-of-range
    PLANTED-CAUGHT presentations.sequence-printed-with-semicolons by presentations.round-trip.nested-sequence
    PLANTED-CAUGHT presentations.tester-ignored by presentations.translators.applicable
    PLANTED-CAUGHT presentations.translator-cache-kept by presentations.translators.find-meta-types
    PLANTED-SUMMARY defects=7 caught=7 survived=0

Each was caught by the law failing, not by an unrelated error. Replaying
`presentations.rejects.out-of-range:7:49:15` with `--defect
presentations.numbers-read-in-octal` exits 1 with the same shrunk descriptors,
`(:ptyped (:ptype-range :integer 0 9) 1 0 9) 0 t`. Without the defect it exits 0.

One earlier quick run with seed 20261223 failed: `round-trip.keyword` reached its
10 s cap at trial 5. The machine was out of memory and swap at the time. The
same seed then passed three times in one image, with every property under 0.2 s,
and passed again in the run above. I take it as a stall of the machine. The 12
seeds and the replay ran before the last change, which only made
`translators.test-is-sound` find applicable translators more often (1,827 of
5,000 deep trials instead of 12).

## Findings

Product code is unchanged. Paths without a directory are in
`Toolkits/CLIM/presentations/`. "Spec" gives the section and the line in the
Franz copy, `clim2/specs/presentation-types.tex`; the copy in
`Documentation/Specification` says the same in every case below. "Franz" is a
reading of the Franz source in `clim2/clim/`; it was not run. I found nothing on
these points in the museum's notes on CLIM 2 on Genera and did not run Genera,
so **Genera's behaviour is not known for any of them**.

Property names are given without the prefix `presentations.`.

### Translators

1. **`:gesture t` matches no event.** `translators.test-any-gesture`.
   `test-presentation-translator` returns false for every event and modifier
   state; the translator works only from a menu.
   - Cause: `translators.lisp:410` wraps the gesture as `(:indirect t t)`, so the
     test for `t` in `extended-input/gestures.lisp:294` never sees it and line
     284 looks for a gesture named `T`. I did not read `find-gesture` itself.
   - Spec: §23.7.4, step 3 (1934), "The translator's gesture is either `t`, or
     matches the event". Franz: tests `(eq gesture-name t)` first.
2. **A parameterised from-type rejects presentations of the plain type.**
   `translators.test-from-parameters`. An `integer` presentation of 0 does not
   match a translator from `(integer * 2)`.
   - Cause: `translators.lisp:426-428` calls `presentation-subtypep` with the
     parameters, which answers "definitely not".
   - Spec: step 1 ignores parameters (1929), step 4 tests the object, and "the
     type parameters from the presentation's type have no effect on translator
     lookup" (1948). Franz: as the specification.
3. **A parameterised context type rejects translators to the plain type.**
   `translators.test-context-parameters`. A translator to `integer` does not
   match the context `(integer * 2)`, even if its value would.
   - Cause: `translators.lisp:429-431`. A comment there says this is deliberate,
     to protect against definitive testers. It also makes the check of the
     translated value at the end of the function unreachable in this case.
   - Spec: step 2 ignores parameters (1932) and step 6 tests the value unless
     the tester is definitive. Franz: as the specification.

### PRESENT and ACCEPT

The rule for all of these is §23.4 (1027): with `acceptably` true, `present`
produces "text that is recognized by the `accept` method".

4. **`accept` of `character` returns a string.** `round-trip.character`.
   `#\a` comes back as `"a"`.
   - Cause: `standard-presentations.lisp:370` returns the result of accepting
     `(string 1)`.
   - Spec: §23.8.3 (2081), "The type that represents a character object". Franz:
     returns `read-char`.
5. **Strings with `"` or `\` gain backslashes.** `round-trip.string-with-quotes`. Mended since:
   a quotation mark is written twice and read as one, a backslash stays as it is.
   The string of one quote comes back as a backslash and a quote.
   - Cause: `present` uses `prin1` (`standard-presentations.lisp`, method for
     `string`), but `read-token` (`input-editor/input-editing.lisp:384-393`) does
     not know escapes.
   - Spec: the rule above. `read-token` and `write-token` (§24.4) define quoting
     without escapes, so either side could change. Franz: `present` also writes
     escapes; I did not check its `read-token`.
6. **`or` takes the quotes off a string before trying the types.**
   `round-trip.or-with-numeric-strings`. As `(or integer string)` or
   `(type-or-string integer)`, `"1"` comes back as the integer 1.
   - Cause: `standard-presentations.lisp:954-957` reads a token, which drops the
     quotes, then parses the token.
   - Spec: §23.8.7 (2245) sketches calling `accept` for each type on the input.
     Franz: resets the scan pointer and calls each `accept` on the same text.
7. **`subset-alist` prints values instead of names.** `round-trip.subset-alist`.
   For `(subset-alist (("one" . 1)))`, `(1)` prints as `1`, which `accept`
   rejects. Any `subset-completion` with a `value-key` is affected.
   - Cause: `standard-presentations.lisp:720` applies `name-key` to the value,
     not to the element it came from.
   - Spec: §23.8.5 (2107), `name-key` takes "an element of sequence". Franz:
     finds the element first.
8. **Names that contain the separator are not quoted.**
   `round-trip.names-with-separators`, for `completion` in a `sequence` and for
   `subset-completion`.
   - Cause: `standard-presentations.lisp:610` uses `princ` and `:720` onwards
     `write-string`. Both ignore `acceptably` and the `printer` option.
   - Spec: §24.4, "Typically, `present` methods will use `write-token`". Franz:
     calls `printer`, by default `write-token`, with `acceptably`.
9. **The empty subset does not come back.** `round-trip.empty-subset`. It prints
   as empty text, which signals `parse-error`; with one possibility, `accept`
   returns that possibility.
   - Cause: `standard-presentations.lisp:733-735` always reads an element.
   - Spec: §23.8.5 (2194), values are "lists of zero or more values". Franz:
     returns the empty list at the end of the input, but a comment there
     asks whether there is meant to be a way to enter it.
10. **The empty sequence does not come back.** `round-trip.empty-sequence`.
    - Cause: `standard-presentations.lisp:832`, as in 9.
    - Spec: the rule above; §23.8.6 does not mention empty sequences. Franz: also
      reads at least one element. This may be a limit to accept.
11. **Some separators do not separate numbers.** `round-trip.other-separators`.
    With `:separator #\Space`, `1 1` gives `(1)`; with `|` it is an error.
    Comma and semicolon work.
    - Cause: `accept-using-read` (`input-editor/accept.lisp:221`) calls `read`,
      which ignores delimiter gestures and swallows one space.
    - Spec: §23.8.6 (2225), `separator` is "a character that will act as the
      separator", without a restriction. Franz: has special cases for a space
      separator in `sequence`; I did not check its number reader.
12. **Incomplete text for `expression` signals `end-of-file`.**
    `any-text.expression`, for `""` and `"("`. `end-of-file` is not a
    `parse-error`, so an `or` that contains `expression` does not handle it.
    - Cause: `Toolkits/CLIM/builtin/global-commands.lisp:310` calls the reader
      with no handler, and the handler in `input-editor/accept.lisp:173-175` does
      nothing on a string stream.
    - Spec: §23.8.7 (2254) relies on `parse-error` for unparsable input. Franz:
      signals `simple-parse-error`.

### Types

13. **`(not (satisfies p))` inside `and` signals an error.**
    `typep.not-satisfies`: "SATISFIES is an unknown presentation type".
    - Cause: `standard-presentations.lisp:979-981` passes the inner form to
      `presentation-typep`.
    - Spec: §23.8.7 (2269), "`not` can surround either `satisfies` or a
      presentation type". Franz: handles both, recursively.
14. **An abbreviation inside `not` is not expanded.** `typep.not-abbreviation`.
    `(and integer (not (member 1 2)))` signals "MEMBER is an unknown presentation
    type".
    - Cause: `presentation-types.lisp:876-878` expands the parameters of `and` but
      not those of `not`.
    - Spec: the elements of `and` "can be presentation type abbreviations"; it
      does not say so for the type inside `not`. Franz: expands the parameters of
      types declared with `parameters-are-types`; whether that covers `not` was
      not checked.
15. **`(and a b)` is a subtype of `a` only.** `subtypep.and-below-second` and
    `subtypep.and-reflexive`: the answer for `b`, and for an equal but not
    identical `(and a b)`, is "not known".
    - Cause: `presentation-type-functions.lisp:237-242` looks only at the first
      type.
    - Spec: §23.3.4 (845) permits "not known", so this is incomplete, not wrong.
      Franz: yes in both cases.
16. **A range covered by an `or` is "definitely not" a subtype.**
    `subtypep.covering-or`: `(integer 0 1)` and `(or (integer 0 0) (integer 1 1))`.
    - Cause: `presentation-type-functions.lisp:231`; a `FIXME` above it describes
      the case.
    - Spec: §23.3.4 (850-855), a true second value means the answer is definite.
      "Not known" would satisfy it. Franz: "not known".
17. **Bounds that no value reaches give a wrong "definitely not".**
    `subtypep.exclusive-integer-bound`: `(integer (0) 2)` and `(rational 1 2)`.
    `subtypep.integer-ratio-bound`: `(ratio 0 2)` and `(ratio (0) (2))`.
    - Cause: `standard-presentations.lisp:333-335` compares bounds by the name of
      the supertype, so the rule for integers at line 284 is lost when an integer
      type is widened, and there is none for ratios.
    - Spec: as in 16. Franz: not checked.

## Round trip by standard type (§23.8)

| Type | Round trip |
|---|---|
| `t`, `expression`, `form` | covered |
| `nil` | not covered: it has no values |
| `null`, `boolean`, `symbol`, `keyword` | covered |
| `blank-area` | not covered: it has no text; its objects are pointer events |
| `number`, `complex` | covered; `complex` with a nonzero imaginary part |
| `real`, `rational`, `integer`, `ratio`, `float` | covered, with bounds; `:base` and `:radix` for `rational`, `integer` and `ratio` |
| `character` | covered, fails (4) |
| `string` | covered |
| `pathname` | covered for relative names in portable characters, with and without `:merge-default` |
| `completion` | covered through its abbreviations |
| `member`, `member-sequence`, `member-alist` | covered; fails inside a sequence if a name contains the separator (8) |
| `subset-completion` | covered through its abbreviations |
| `subset`, `subset-sequence` | covered; fails when empty (9) or if a name contains the separator (8) |
| `subset-alist` | covered, fails (7) |
| `sequence` | covered, also nested with two separators; fails when empty (10) and with some separators (11) |
| `sequence-enumerated` | covered |
| `or` | covered; fails for strings that look like another type (6) |
| `and` | covered, with `satisfies`, `not` and a repeated type |
| `token-or-type`, `null-or-type`, `type-or-string` | covered |

A value of an `or` type whose text an earlier alternative accepts cannot come
back as itself. Such trials only check that the result belongs to that
alternative.

## Differences from the plan

- `presentation-type-parameters` and `-options` take a type name and return
  lambda lists (§23.3.4), so they cannot reassemble a specifier. The law uses
  `with-presentation-type-decoded`, and another checks the two functions.
- "The second value is true for every standard type pair" excludes `and`,
  because of finding 15.
- `find-presentation-translators` is checked for the order the specification
  gives for `find-applicable-translators`; it leaves the order of the former
  open. `find-applicable-translators` is checked too.
- Added: any text either parses to an object of the type or signals
  `parse-error`; translator lookup after adding, removing and changing
  inheritance; `stupid-subtypep` never denies what `presentation-subtypep`
  affirms.
- The planted defects for `present` and `presentation-typep` replace the generic
  function and act only on `sequence` and on strings in `completion`.

## Limits

- `accept` was tested through `accept-from-string` only, not on an interactive
  stream.
- `accept` of a longer list than `sequence-enumerated` allows stops early and
  reports the position. An existing unit test expects this, so it is not listed.
- Drag and drop translators, histories and views other than the textual one are
  not covered.

## Not run

- Any form on Genera or Franz CLIM.
- `scripts/test`: product code and `mcclim/test` did not change.
- One read of `extended-input/gestures.lisp:60-272` and of parts of Franz's
  `standard-types.lisp` was denied by the permission system and was not repeated.
  Findings 1, 5, 11 and 17 say what is unchecked as a result.
