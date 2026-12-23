# McCLIM fork: hardening, performance and CLIM parity — plan and roadmap

## Decisions (settled 2026-12-23)

- SBCL is the only supported implementation.
- CLX and SDL2 are first-class backends; PDF, SVG and PostScript are output only.
- Open Genera is a live behavioural oracle, run from the museum repo with our own binaries.
- Franz `clim2` is a source-level oracle only; we do not run it.
- Nothing is offered to Codeberg upstream: no issues, pull requests or patches. The fork may be made public.
- When sources conflict: historical CLIM first, then Franz, then upstream McCLIM. Adopt CLIM 2 standards where they make sense.

## Aim

Make `htayj/mcclim` a good and solid implementation of CLIM and CLIM 2 that applications can depend on: no unhandled conditions from user input, measured and defended performance, and no unexplained gap against CLIM 2 on Genera, the CLIM 2 specification or Franz CLIM 2.

McCLIM is the starting point, not the destination. The longer goal is a full Lisp machine, with our own TV layer underneath this CLIM in the way Genera layered DW and CLIM on TV, so the port and sheet boundary must stay clean enough to take a new backend.

## Where the fork starts (measured at `c6dc3cef`)

- About 159,000 lines of Lisp; 144 FiveAM tests, all example-based, none property-based.
- 353 `FIXME`/`TODO`/`XXX` markers and 25 "not implemented" sites; `TODO` file dates from 2003–2004.
- CI is one GitHub Actions job (Roswell, SBCL only, no display), so no GUI path is tested.
- Three reproduced UI defects from the handoff: menu crossing crash (on this commit), debugger ABORT scrolling under the pointer, Fig Undo/Redo stale pixels (both on `fbd55cfa`, unconfirmed here).
- Reference material on disk: spec TeX in `Documentation/Specification`, Franz `clim2` checkout with its own test suite at `~/projects/lisp-machine/evidence/clim/clim2`, and museum docs (`clim-2-on-genera.md`, Dynamic Windows specification).
- `~/projects/lisp-machine-museum` does not exist; I assumed `~/projects/lisp-machine-container-museum`.

## Principles

- Every fix lands with a test that failed before it; UI fixes need a replayable Xvfb input script.
- Properties and models over examples: generators for regions, transforms, output records, sheet trees and event sequences.
- Four oracles: live Genera behaviour, the spec text, Franz source, and differential comparison between backends.
- A worker's report is checked against its actual test output before its branch merges.
- Upstream is read only: we may cherry-pick useful Codeberg commits, but we diverge freely and never push or submit there.

## Phase 0 — Foundations (week 1)

- Nix flake with pinned SBCL, CLX, Xvfb, xdotool and ImageMagick; all runs through `agent-job`.
- Add `check-it` alongside FiveAM in a new `mcclim/properties` system, with seed printing and replay.
- Headless harness from the handoff's `driver.lisp`: private Xvfb, XTest input, screenshot and child exit capture.
- CI on the fork: unit, property, headless GUI and benchmark jobs; compile warnings are failures.
- Baseline report: test counts, warning count, benchmark numbers, known-failure list.
- Disable the push URL on the `upstream` remote so nothing can reach Codeberg by accident.
- Genera oracle harness: boot Open Genera from the museum repo, script CLIM forms and capture results and screenshots.

## Phase 1 — Known defects (weeks 1–2)

- Menu crossing crash: trace sheet identity and graft state across dismissal and event dequeue, fix in pointer tracking or menu teardown, keep the paced control passing, and add a random menu-crossing property.
- Debugger ABORT: confirm on the fork, then stop hover from scrolling the restart list under the pointer.
- Fig Undo/Redo: confirm, fix the refresh path, compare against exposed references byte for byte.
- CLX `X0` versus `X0_`: reproduce on Xwayland and fix socket lookup in CLX or document it as environment.

## Phase 2 — Property suites, bottom up (weeks 2–8)

- Geometry: region algebra laws, transformation group laws, bounding rectangle containment, against a rasterised reference model.
- Drawing: the same random scene rendered on RasterImage, CLX-fb, PDF and SVG must agree within a stated tolerance.
- Output recording: replay equals original drawing; add, delete and move keep the spatial index consistent; incremental redisplay equals full redisplay.
- Text and formatting: table, graph and filling layout invariants; text-size additivity; bidirectional cases.
- Presentations: subtype lattice laws, `present` then `accept` round trip for every standard type, translator applicability.
- Input: input editor against a simple buffer model; gesture matching; command parser and unparser round trip.
- Sheets and events: stateful model test of graft, adopt, disown, enable and event queue, which is the class of the menu crash.
- Frames and layout: space requirement composition, resize idempotence, no layout cycles.
- Every surviving counterexample becomes a pinned regression test.

## Phase 3 — Robustness (weeks 6–12)

- Random event-sequence fuzzing of every example and demo under Xvfb; any unhandled condition is a defect.
- Fault injection: display disconnect, sheet destroyed mid-event, error inside a display function or command.
- Concurrency: event-queue and port locking under threaded stress; no frame may take down the image.
- Burn down the 25 unimplemented sites and triage the 353 markers into fix, ticket or delete.

## Phase 4 — Performance (weeks 8–16)

- Benchmark suite: output record insertion and hit testing at 10^3 to 10^6 records, redisplay, text output, scrolling, table and graph layout, presentation lookup, startup.
- Profile and fix the top costs; likely candidates are the output record tree, repaint region handling, text measurement caching and generic dispatch in drawing paths.
- CI fails on regression beyond a set threshold; property suites guard every optimisation.

## Phase 5 — Parity with historical and Franz CLIM (weeks 4–20, parallel)

- Catalogue in Cartulary: one source catalogue each for the CLIM 2 spec, Franz `clim2` and CLIM 2 on Genera, plus a synthesis cluster holding the gap ledger.
- Mechanical pass: diff exported symbols, lambda lists, classes, presentation types, gadgets and pane options against the spec's `clim-spec.lisp` and the Franz packages.
- Behavioural pass: run the same forms on live Genera CLIM and on the fork and compare; port the Genera CLIM demonstrations and the Franz `test/test-suite.lisp` and demos as conformance tests.
- Close gaps in priority order: divergence from Genera CLIM and the spec, then Franz extensions, then McCLIM-only behaviour worth keeping.
- Where McCLIM's own API conflicts with historical CLIM, historical CLIM wins and the McCLIM form is removed or kept as a shim.
- Each ledger entry ends as implemented, deliberately divergent with a reason, or out of scope.

## Phase 6 — Platform (weeks 16–24)

- Backend conformance suite that CLX and SDL2 must both pass, written so a future TV backend can be held to it.
- Document the port and sheet contract a new backend must satisfy.
- Stable API statement, versioned releases on the fork, manual updated from the gap ledger.

## How the agentic work runs

- Herdr workers, one module per worker, each in its own worktree and branch; integration is serial on `master`.
- Planted-bug checks on each new property suite: a suite that misses a seeded defect is not done.
- Operational notes and quirks go to NoteCards; structured gap data to Cartulary.

## Milestones

- M1: foundations and the three handoff defects fixed with regression tests.
- M2: geometry, drawing and output-record properties green, with headless GUI CI.
- M3: full property coverage and fuzzing with zero unhandled conditions across examples.
- M4: benchmarks gated in CI with agreed targets met.
- M5: gap ledger fully dispositioned.
- M6: first tagged release.
