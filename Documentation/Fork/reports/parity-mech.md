# Report: parity-mech

Worker `parity-mech`, branch `w/parity-mech`, 2026-12-23. Brief: worker 2 in
section 4 of `Documentation/Fork/plans/parity.md`.

## Result

All 1,496 spec entries have one status against McCLIM and one against Franz,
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
| Agrees (`conforms` or `extended`) | 1,417 | 1,277 |
| Disagrees | 79 | 219 |

These are signature and structure results. Behaviour was not compared.

## Findings that change the plan

- **The 18 Silica names are not a working Franz surface.** Franz exports 15 of
  them and defines none. Section 2.2 took the exports as evidence of a real
  facility. `gap-silica-input` has no Franz source to follow, so its case rests
  on the Genera symbol dump.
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
| 19 names not exported | 18 missing, 1 unexported | same names |
| 4 exported and unused | 4, plus the `presentation-default-preprocessor` method | the text pass skipped presentation methods |
| 2 missing `setf` forms | 0 missing, 2 without methods | made by `define-accessor` |
| 78 without a definition form | 69 conform, 4 undefined, 1 extended, 4 with unnamed keywords | the rest come from macros, as presumed |
| 180 without an argument list | 151 conform; the other 29 are split in `summary.md` | macro-made, `setf*` or absent |
| 27 different argument lists | 7 break the spec, 1 has no methods, 19 accept every spec call | `&rest args &key` is not a difference; `make-lock` was misread |
| 81 macros not compared | compared, including nested lists | |
| 7 names with a stub marker | 4 stubs, 3 comments or another form's marker | each marker read |
| 248 Franz extensions absent | 247 | `invoke-accept-values-command-button` is a spec method entry |
| 313 Franz extensions | 307 | same rule, six names |
| 761 McCLIM-only exports | 761 | |
| 29 Franz names not exported from home | 32 entries | adds two `setf` entries and `stream-pathname`, `stream-truename`; `grid-pane` moves to undefined |

The five argument lists that the spec puts on the line after the macro are read
now; `gap.py` skips them.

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
  mcclim {'conforms': 1390, 'keywords-unnamed': 18, 'exported-undefined': 5, 'extended': 27, 'stub': 4, 'lambda-list': 10, 'missing-option': 13, 'no-methods': 7, 'operator-kind': 1, 'exported-elsewhere': 2, 'missing-symbol': 18, 'unexported': 1}
  franz {'conforms': 1207, 'class-structure': 2, 'operator-kind': 28, 'extended': 70, 'lambda-list': 32, 'keywords-unnamed': 20, 'missing-symbol': 15, 'exported-elsewhere': 10, 'exported-undefined': 56, 'missing-option': 49, 'unexported': 7}
  ```

- SHA-256 of both runs: `ledger.json` `a8125b1e4734...`, `summary.md`
  `3d863221561...`.
- `Tools/parity/selftest.py`: `Ran 13 tests`, `OK`. It covers the argument-list
  rules, one known status per entry and side, and one row per export.
- Planted defects: eight edits to the probed facts (an extra required argument, a
  removed superclass, initarg, presentation option, export, function and method
  set, and a generic function made ordinary) changed exactly those eight entries,
  each to the expected status.
- Instances made and forms called in the image confirmed the dropped and rejected
  initargs, `no-applicable-method` for `gadget-label-align-x` and
  `pointer-boundary-event-kind`, and the `accept-values-command-button` error.

## Not run

- `scripts/test` was not run: this branch changes no McCLIM source.
- The SDL2 backend was not loaded; `mcclim` does not depend on it.
- Franz was not run. Its statuses come from text, after teaching the scanner the
  Franz defining macros; `xlib`, `tk` and `pre-silica` are left out as other
  packages or dead code.

## Notes for whoever uses the ledger

- A status is the most serious finding; `issues` holds all of them.
- `keywords-unnamed` (18 on the McCLIM side) needs reading or running to settle:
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
