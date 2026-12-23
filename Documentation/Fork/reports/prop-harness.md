# prop-harness: property test system

Branch `w/prop-harness`, based on `73fd1448`. Brief 5.0 of
`Documentation/Fork/plans/properties.md` is done, with the lead's changes.
Module workers should read `Tests/properties/README.md`, which documents the
driver interface.

- **`scripts/properties` passes**: 170 checks, quick budget.
- **`scripts/test` still exits 1 on this base**, on `TEXT-SELECTION.SMOKE`, which
  the foundations report lists. Its check count (2089) and warnings (87,
  baseline 87) are unchanged.
- **Merged with `origin/master` at `454c7ac4`, both gates pass.** The merge has no
  conflicts. It was built in a scratch directory; no branch was merged.
- **One observation for `prop-drawing`**: a rectangular clip on the raster
  backend paints one extra column and row; see below.
- **The CI job has not been run.**

## Results

All commands ran through `agent-job --memory-max 4G -- nix develop -c`.

| Command | Result |
|---|---|
| `scripts/properties --seed 20261223` | exit 0 |
| `scripts/properties --planted --seed 7` | exit 0 |
| `scripts/properties --deep --seed 5` | exit 0, 24 s including a full build |
| `scripts/properties --seed 1`, earlier revision | 9.2 s wall, compiled library cached |
| `scripts/test` | exit 1: Pass 2088, Fail 1; `Warnings: 87 (baseline 87)` |
| `scripts/test` on the merged tree | exit 0: 49 and 2104 checks pass, 87 warnings |
| `scripts/properties --seed 11` on the merged tree | exit 0, 170 of 170 pass |
| 12 further seeds in one image, quick | 12 of 12 pass |
| `(asdf:test-system "mcclim/properties")` | loads all stubs, 170 of 170 pass |
| `(asdf:test-system "mcclim/robustness")` | loads and runs; the suites are empty |

Quick run:

    PROPERTY-RUN seed=20261223 budget=quick sbcl=2.6.8
    Did 170 checks.
       Pass: 170 (100%)
       Skip: 0 ( 0%)
       Fail: 0 ( 0%)

Planted defects:

    PROPERTY-RUN seed=7 budget=quick sbcl=2.6.8
    PLANTED-CAUGHT self-test.clamp-to-eleven by self-test.clamped-numbers
    PLANTED-CAUGHT self-test.describe-without-integer by self-test.described-integers
    PLANTED-SUMMARY defects=2 caught=2 survived=0

Replaying `self-test.clamped-numbers:7:0:2` with `--defect
self-test.clamp-to-eleven` exits 1 with the same generated (12) and shrunk (11)
descriptors. Without the defect it exits 0.

Script failure paths, each checked once: a failing suite, a failing replay and
an undefined function added to a stub in a scratch copy all exit 1.

## Self-tests

- 1,000 values from each of the 38 named generators, and every value tried while
  shrinking them, satisfy the generator's domain predicate.
- One seed gives the same descriptors for 50 trials whether they are generated
  forwards or backwards. All 50 differ, and another seed gives others.
- A timeout, a `serious-condition` that is not an `error`, and stack exhaustion
  are each reported with a seed and replay to the same condition type.
- The three false properties fail and shrink to the documented minimum, and
  `replay` hits the same failure:
  - addition off by one when the first operand exceeds 6: `7 0`
  - "all lists are shorter than 5": `(0 0 0 0 0)`
  - a body that signals on trial 37: that trial's own descriptors, since no
    smaller value fails
- Function and method mutants install and are restored, also after a non-local
  exit.

## check-it defects found beyond section 1.6

The harness repairs the first three by adding methods to check-it's generic
functions; the fourth is a rule in the README.

1. Shrinking a `map` generator does not update its cached value, so a `map`
   nested in another generator never shrinks. Custom generators do the same.
2. Shrinking a `boolean` generator returns the generator object.
3. Shrinking a `map` over a constant signals.
4. Constant numbers and lists inside `tuple` are shrunk like values, so
   `(tuple :tr 1 0 0 1 ...)` leaves its domain.

## Differences from the plan

- Dependencies come from the flake, so the tarballs and md5 sums of 1.1 were not
  used or checked. `flake.nix` gained `ghostscript` and `librsvg` for the
  drawing comparison; `flake.lock` did not change.
- Drawing operations are named `:draw-rectangle` and so on, and carry a line
  style, because `:polygon`, `:line`, `:ellipse` and `:point` already name
  regions.
- Generators produce valid values directly, for example a width of at least 1,
  so descriptors show the real values and `realize` does not adjust them.
- `replay` shrinks before it calls the body, so a planted failure can be compared
  by its shrunk descriptors.
- Shrinking accepts only the same kind of failure as the original.
- A known failure is decided by its pinned descriptors first, so a rare failure
  does not turn into an "unexpected success".
- Added: `:skip-when`, which 2.2 needs to report a missing rasteriser as
  skipped; `:suite` on `define-planted-defect`, which `check-planted-defects`
  needs to select mutants; `call-original` inside a mutant.
- `replay` is shadowed in `clim-properties`, because CLIM exports that name.

## Observation in product code

Not fixed or pinned, since product code is outside this brief. On the raster
backend, a red rectangle over columns 8 to 23, drawn with clipping region
`(make-rectangle* 0 0 16 64)`, paints columns 8 to 16. Unclipped, a rectangle
that ends at 24 stops at column 23. The same happens for rows. The one pixel band
of the oracle in 2.2 tolerates this, so `prop-drawing` would need an exact
property for integer clip edges to catch it.

## Limits

- The property system has its own warning gate, in `scripts/properties`, with an
  allowance of zero. `scripts/test` does not load it.
- A mutant has no effect on callers that inlined the original.
- A body that handles every `serious-condition` can hide a timeout.
- The time cap uses wall time, so a heavily loaded machine can cause timeouts.

## Not run

- The GitHub Actions job `properties`. The command it calls was run locally.
- `scripts/properties` on `aarch64-linux`.
