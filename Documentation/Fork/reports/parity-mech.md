# Report: parity-mech

Worker `parity-mech`, branch `w/parity-mech`, 2026-12-23. Brief: worker 2 in
section 4 of `Documentation/Fork/plans/parity.md`.

## Result

All 1,512 spec entries have one status against McCLIM and one against Franz,
and no entry is unknown. Two runs, the second compiling McCLIM into an empty
directory, wrote byte-identical files.

- `Documentation/Fork/parity/mechanical/ledger.json`: the ledger, one entry per
  line, plus a row for each of the 2,297 exports of `clim`, `clim-sys`,
  `clim-extensions` and `clim-backend` with definition status (for `cart-mcclim`).
- `Documentation/Fork/parity/mechanical/summary.md`: generated tables of every
  disagreement on both sides, the status meanings and the limits.
- `Tools/parity/`: `run` does the whole pass.

| | McCLIM | Franz |
|---|---|---|
| Agrees (`conforms` or `extended`) | 1,425 | 1,285 |
| Recommended by the spec, not required, absent (`optional-absent`) | 3 | 0 |
| `not-in-published-text` | 24 | 24 |
| Disagrees | 60 | 203 |

These are signature and structure results. Behaviour was not compared.

## Revision: corrected inventory

The first version of this pass had 1,496 entries and took this repository's copy
of the spec as the text. The corrections in section 0 of the plan are applied:

- **1,512 entries.** The 12 `\Callback` and 4 `\Defdp` entries are included.
  McCLIM conforms on all 12 callbacks. It takes the spec's options for `:clx` and
  has no `:motif`, `:openlook` or `:genera` backend, which the spec does not
  require.
- **Keyword macros are expanded** (`\DrawingOptions` and five others). No drawing
  function in McCLIM fails on them: each passes its whole `&rest` list to
  `with-drawing-options*`.
- **`not-in-published-text`** covers the 20 entries in the `\comment{...}` block of
  `silica.tex` (the 18 Silica names, `:medium-type` and a second
  `process-next-event`) and 4 that only this repository's copy has:
  `standard-frame-manager`, `presentation-view`, its `setf` form and
  `:multiple-columns`. The underlying finding stays in `issues`.
- **The Franz copy decides.** Each entry has `copies_differ`: `definition` (19),
  `text` (121, wording and spelling included) or `no` (1,372). Where the
  definition differs, `edited` holds this repository's version.
- 50 of the 51 differences in `cart-spec.md` fall on flagged entries. The other,
  the input editor pointer relation, is chapter prose before the first entry of
  `input-editing.tex`, which no entry carries.
- `__pycache__` is removed and ignored. It stays in the branch's history.

Deciding by the original text changes these McCLIM results:

- `compute-difference-set`, `note-output-record-child-changed` and
  `propagate-output-record-changes` are now `lambda-list`. McCLIM follows the
  edited text; the original has the older positional arguments. Whether to change
  McCLIM here is a decision for the lead.
- `formatting-item-list` does not name `:stream-width` and `:stream-height`.
- `map-over-column-cells` is no longer an unexported spec name. The original calls
  both the row and the column function `map-over-row-cells`, probably by mistake.

## Revision: same ledger from any checkout

A run from the main checkout wrote a ledger with 1,255 `missing-symbol` entries.
Two defects in this tool caused wrong or unstable output:

- **Shared build cache.** `Tools/parity/probe` compiled every checkout into one
  directory, `~/.cache/mcclim-fork/parity`. When a checkout's files were older than
  the fasls that another checkout had left there, ASDF loaded those fasls. They
  record the other checkout's source paths, so the probe took McCLIM's packages for
  foreign ones and kept 3 of 26. Stale code could have been measured the same way.
  The directory name now includes a hash of the checkout path, as in
  `scripts/gui-replay`.
- **File order.** `gap.py` read files in directory order and kept the first
  definition of a name, so one text-pass count moved between 27 and 28 from clone
  to clone. It now reads them in sorted order.

The first determinism check missed both: it used one checkout and never let one
checkout read another's fasls.

Checked on two fresh clones of `58d23a72` in different directories, both with
`MCCLIM_BUILD_DIR` set to one new cache: the first found it empty; the second had
its files dated two days back, which with the old code reproduced the 1,255. Both
wrote the committed ledger and summary byte for byte.

`ledger.py` now stops with an error, before writing anything, if a public McCLIM
package or `clim-internals` was not found in the checkout, or if under 80% of a
public package's exports are defined. A correct image has at least 94% for each. Given the facts from the
failing configuration it exits 1 and creates no output directory.

`run` no longer prints `gap.py`'s own counts. They describe the planner's 1,496
entry pass, are kept in `text_pass`, and are not the ledger's.

## Findings that change the plan

- **The 18 Silica names are not a gap.** They are commented out of the spec, and
  Franz exports 15 of them and defines none.
- **`make-lock` is not a gap.** The definition without a name argument is a
  bootstrap one in `Silex/system/dynamic-vars.lisp`; the loaded function takes
  `&optional name`. `gap-sys` has nothing left to do.
- **`(setf gadget-label-align-x)` and `(setf gadget-label-align-y)` do have
  definitions, but no methods.** Seven spec entries are generic functions with no
  method, so every call signals an error: those two, their readers,
  `push-button-show-as-default`, `pointer-boundary-event-kind` and
  `augment-draw-set`. The last two are in no gap closer's brief under that finding.
- **Four initargs or options are taken silently and have no effect:**
  `:text-margin`, `:draw` and `:record` on stream panes, `:panes` on
  `standard-application-frame`. Checked by making instances with them.
- **New argument-list gaps:** `accept-values-command-button` rejects
  `:cache-value` and `:cache-test`; `(setf stream-pointer-position)` rejects
  `:pointer`; `with-graft-locked` takes `graft` where the spec has `(graft)`.
- `presentation-default-preprocessor` is exported and is no presentation
  generic function, so no method can be defined on it.
- `medium-copy-area` signals "not implemented" for the SDL2 OpenGL, PDF, SVG and
  PostScript media, which define no method of their own (read, not run).

## Section 2 counts

`gap.py` prints the same counts as in the planner's report. What the loaded image
changes:

| Section 2 | Now | Why |
|---|---|---|
| 19 names not exported | 0 | 18 are not in the published text; `map-over-column-cells` is a name from the edited copy |
| 4 exported and unused | 4, plus the `presentation-default-preprocessor` method | the text pass skipped presentation methods |
| 2 missing `setf` forms | 0 missing, 2 without methods | made by `define-accessor` |
| 78 without a definition form | 70 conform, 4 undefined, 1 extended, 3 with unnamed keywords | the rest come from macros, as presumed |
| 180 without an argument list | 151 conform; the other 29 are split in `summary.md` | macro-made, `setf*` or absent |
| 27 different argument lists | 7 break the spec, 1 has no methods, 19 accept every spec call | `&rest args &key` is not a difference; `make-lock` was misread |
| 81 macros not compared | compared, including nested lists | |
| 7 names with a stub marker | 4 stubs, 3 comments or another form's marker | each marker read |
| 248 Franz extensions absent | 247 | `invoke-accept-values-command-button` is a spec method entry |
| 313 Franz extensions | 296 | six method names and eleven callbacks are spec names |
| 761 McCLIM-only exports | 761 | |
| 29 Franz names not exported from home | 26 entries | adds one `setf` entry, `stream-pathname` and `stream-truename`; drops `grid-pane`, now undefined, and five names not in the published text |

`gap.py` is unchanged in its counts, so its figures are still for 1,496 entries.
Argument lists that the spec puts on the line after the macro are read by
`spec.py`; `gap.py` skips them.

### 25 against 18 stub sites

`git grep -E 'FIXME|TODO|XXX' c6dc3cef -- '*.lisp'` gives the plan's 353, so its
scope was all `.lisp` files, case-sensitive. In that scope
`not .*implemented|not-implemented|unimplemented` gives exactly 25 lines. That
pattern is inferred from the count; the plan does not record the command.

- 25 lines, less 7 in `Applications`, `Auxiliary`, `Examples` and `Tests`, which
  `gap.py` skips: 18.
- Less 3 keywords in `fontconfig.lisp` that its pattern does not match, 1 file
  comment outside any definition, and 1 because `medium-copy-area` has two: 13.
- Plus 5 names only `gap.py` matches, through `nyi` or upper case: `compose-in`,
  `compose-over`, `display-command-table-menu`, `queue-repaint`,
  `xpm-parse-single-color`: 18.

The equal 18s in the first and last lines are a coincidence.

## What was run

All builds went through `agent-job --memory-max 4G`, one at a time.

- `nix develop -c Tools/parity/run ~/projects/lisp-machine/evidence/clim/clim2`:
  about 11 seconds with a warm build directory, 22 from an empty one. It printed

  ```text
  mcclim {'conforms': 1397, 'keywords-unnamed': 16, 'exported-undefined': 5, 'extended': 28, 'stub': 4, 'lambda-list': 13, 'missing-option': 12, 'not-in-published-text': 24, 'no-methods': 7, 'operator-kind': 1, 'exported-elsewhere': 2, 'optional-absent': 3}
  franz {'conforms': 1234, 'class-structure': 2, 'operator-kind': 28, 'extended': 51, 'lambda-list': 40, 'keywords-unnamed': 20, 'missing-symbol': 9, 'exported-elsewhere': 10, 'exported-undefined': 40, 'missing-option': 47, 'unexported': 7, 'not-in-published-text': 24}
  ```

- SHA-256 of both runs: `ledger.json` `a5e20ae631ac...`, `summary.md`
  `ae8514fa6983...`.
- `Tools/parity/selftest.py ~/projects/lisp-machine/evidence/clim/clim2`:
  `Ran 17 tests`, `OK`. It covers the argument-list
  rules, one known status per entry and side, one row per export, the commented-out
  block, the choice of text, the keyword macros and the plausibility check.
- Planted defects: eight edits to the probed facts (an extra required argument, a
  removed superclass, initarg, presentation option, export, function and method
  set, and a generic function made ordinary) changed exactly those eight entries,
  each to the expected status.
- Instances made and forms called in the image confirmed the dropped and rejected
  initargs, `no-applicable-method` for `gadget-label-align-x` and
  `pointer-boundary-event-kind`, and the `accept-values-command-button` error.

The ledger records the git hashes of `mcclim.asd` and the source directories, so a
later change to any of them changes its `source` section even if no status moves.
Rerun `Tools/parity/run` after such a merge.

## Not run

- `scripts/test` was not run: this branch changes no McCLIM source.
- The SDL2 backend was not loaded; `mcclim` does not depend on it.
- Franz was not run. Its statuses come from text, after teaching the scanner the
  Franz defining macros; `xlib`, `tk` and `pre-silica` are left out as other
  packages or dead code.

## Notes for whoever uses the ledger

- A status is the most serious finding; `issues` holds all of them.
- `keywords-unnamed` (16 on the McCLIM side) needs reading or running to settle:
  the call is accepted, and whether the keyword is honoured is not known.
- The four `medium-draw-*` differences are the same in Franz, which supports the
  plan's guess that the spec text is the outlier.
- Superclasses come from the spec's prose by pattern, with eight conditions
  added by hand (`FOLLOWING` in `Tools/parity/spec.py`). Classes whose prose
  states none are only checked for existence.
- `gap.py` is the planner's script with three changes: it can be imported, it
  closes its files, and it also saves the names without an argument list.
- `python3` is not in the flake; the host's 3.14 was used. Adding it to
  `flake.nix` is outside this worker's files.
