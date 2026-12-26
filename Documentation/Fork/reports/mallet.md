# Mallet, a linter for the Lisp files

Branch `w/mallet`, with master `bf498841` merged in. Not pushed. Mallet 0.10.1.

`nix develop .#lint -c scripts/lint` checks 1000 files in about 2 seconds. It fails on

- each finding of a rule that `.mallet.lisp` enforces,
- a file that Mallet cannot read or parse, and code that it skips,
- an entry of `scripts/lint-known.txt` that is higher than what is left. The list holds
  a number for each rule and file, so an old file cannot get a new finding of a kind it
  has already. `scripts/lint --update` lowers the numbers and never raises them.
- a run of Mallet that fails. A broken configuration prints no findings, only an exit code.

`scripts/test-lint` plants one finding for each enforced rule and tries the other cases,
28 checks. Both scripts run in the CI job `lint`, in a small shell of their own. The
package is for `x86_64-linux` only.

## Real bugs

| Where | Bug | State |
|---|---|---|
| `Scigraph/dwim/present.lisp`, `with-input-context` | a gesture variable made a dotted variable list; nothing in the tree gives one | fixed, `e2d8a33a`, with a test |
| `Scigraph/dwim/wholine.lisp`, the clock | when the update of the status lines failed each time, it never slept: 517185 turns in 2 s, now 1 | fixed, `da076963`, with a test |
| `Libraries/Drei/drei-redisplay.lisp`, `display-drei-area` | compares `new-y1` with `old-y2`, and both rectangles come from the same record. Seen beside a finding; no rule reports it | open, on a branch of its own |

The test of menu names with keystrokes in `Tests/commands.lisp` defined a check of the menu
item and never called it. It calls it now, and passes.

## Findings

Before: the default rules and `unused-loop-variables` on `ae5dd4b2`. After: what
`scripts/lint-known.txt` lists.

| Rule | Before | After | In place, with a reason |
|---|---|---|---|
| `no-tabs` | 4149 | 397 | |
| `trailing-whitespace` | 423 | 101 | |
| `missing-else` | 115 | 14 | |
| `unused-variables` | 76 | 10 | 2 |
| `no-ignore-errors` | 62 | 18 | 17 |
| `unused-loop-variables` | 47 | 37 | 1 |
| `unused-local-functions` | 5 | 0 | 1, for 4 findings |
| `asdf-component-strings` | 4 | 4 | |
| files that cannot be read | 3 | 1 | |
| `missing-final-newline` | 2 | 0 | |
| `wrong-otherwise` | 1 | 1 | |
| code that is skipped | 1 | 1 | |

Most of the difference is in paths where a rule is off, not in code that changed: Scigraph
alone has 3333 tabs. What is left is in files that the fork has not changed, except for
287 tabs in `Applications/Listener/dev-commands.lisp`, which would be a mass edit.

## Rules that are off

| Rule | Where | Findings | Why |
|---|---|---|---|
| `no-eval` | everywhere | 82 | the Listener, macros with constant arguments, and tests need it; none was wrong |
| `needless-let*` | everywhere | 148 | style only |
| `unused-imported-symbols` | everywhere | 27 | does not see the other files of a package |
| `unused-local-nicknames` | everywhere | 0 | the same |
| `mixed-optional-and-key` | everywhere | 3 | the specification prescribes these lambda lists |
| `no-tabs`, `trailing-whitespace`, `missing-else` | Scigraph | 3633 | written that way throughout |
| `no-ignore-errors` | `Tests`, `Tools` | 25 | they ask whether something fails, and clean up |
| `unused-variables`, `unused-loop-variables` | `image.lisp` and `vectors.lisp` of the renderer, `composition.lisp` | 35 | macros that use variables by name, and a `lambda` that picks one of two |
| all | `Auxiliary`, `Documentation` | 509 | not part of a system that we build, or examples in manuals |

The rules that only `--all` turns on stay off, apart from `unused-loop-variables`: thousands of
findings on style.

## Worth knowing

- In `.mallet.lisp` a directory below the top level needs its final slash. Without it the
  entry matches nothing, and Mallet does not say so.
- A suppression goes on the line before the form, or at the end of its line. Two rules are
  separated by a space. One that suppresses nothing is a finding itself.
- `text-style-mapping` signals a plain error when a port has no font, so
  `text-style-mapping-exists-p` has no condition to wait for and still ignores all errors.
- The two places in Drei that ignore all errors are left, with their reason.

## Checked

On a copy with the same Lisp files, before the merge of `bf498841`: `scripts/test` PASS, with 49, 4157, 3684
and 4 checks and 87 warnings, as in the baseline; 72 of 75 systems load, the other three
are `mcclim-bezier`, as before. On the merged tree: `scripts/lint` and `scripts/test-lint`.
Not run: the property suites, the replays, parity.
