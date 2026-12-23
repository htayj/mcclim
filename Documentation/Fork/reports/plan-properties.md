# Report: plan-properties

Worker `plan-properties`, branch `w/plan-properties`, 2026-12-23.
Deliverable: `Documentation/Fork/plans/properties.md`.

## What was done

- Read PLAN.md, CONVENTIONS.md and the handoff
  (`MCCLIM-HANDOFF.md`, `driver.lisp`, `boundary.lisp`, the probe frame,
  `menu-once/app.log` and `run.log`).
- Read in full: `Silex/windowing` (`sheets`, `ports`, `input`, `queues`,
  `events`, `repaint`, `mirrors`, `grafts`, `pointer`, start of `output`),
  `Backends/Null`, `Silex/geometry` (`coordinates`, `transforms`, `regions`,
  `region-predicates`, `region-composition`), `Silex/drawing/graphics.lisp`
  to line 310, `Toolkits/CLIM/gadgets/menu.lisp` to line 330,
  `pointer-tracking.lisp` lines 60-260, `internal-buffer.lisp` to line 428,
  `input-editor/editor.lisp`, `text-formatting.lisp`,
  `Backends/RasterImage/output-to-image.lisp`.
- Read in part or by outline only: `output-record.lisp` (lines 290-860 and
  the definition outline), `frame-managers.lisp`, `frames.lisp`,
  `menu-frame.lisp`, `region` constructors, `space-requirements.lisp`,
  `layout-protocol.lisp`, `commands/*`, `presentations/*` (outline and the
  existing tests' harness only), `redisplay.lisp`, `table-formatting.lisp`,
  `graph-formatting.lisp` (marker scan only).
- Read the specification's section headings for all chapters cited, and the
  text of §3.1, §3.1.2 and §5.3.1.
- Read `Documentation/Notes/regions.org` and `layout-protocol.org`.
- Read existing tests: `Tests/package.lisp`, `Tests/utils.lisp`,
  `Tests/geometry/algebra.lisp` (generators), `Tests/input-editing.lisp`,
  `Tests/extended-streams/stream-input.lisp`,
  `Tests/presentations/standard-presentations.lisp` (harness part),
  `Silex/tests/common.lisp`, `Silex/tests/selections.lisp`,
  `Backends/RasterImage/test/*`, and the list of all test names.
- Read check-it's source in full (`check-it-20150709-git/src`, 1,348 lines)
  and FiveAM's `random.lisp` driver.

## What was run

- `rg`, `grep`, `sed`, `wc`, `ls` and the Read tool over the worktree and the
  handoff directory.
- Two downloads to the session scratch directory, outside the repository:
  `check-it-20150709-git.tgz` (md5 `0baae55e5a9c8c884202cbc51e634c42`) and
  `fiveam-20241012-git.tgz` (md5 `fafcbbeb6f20d07cfd7bccc362bdc8cd`) from
  `beta.quicklisp.org`. Both sums match the handoff dist's `releases.txt`.
  They were unpacked and read, not loaded.
- One Python one-off to apply six citation corrections to the plan file.

## What was not run

- No SBCL image, no McCLIM build, no test suite, no Xvfb session.
- No check-it or FiveAM code was executed. The pitfalls in section 1.6 of
  the plan are from reading; item 5 (single-alternative `or` dividing zero
  by zero) and item 2 (`(real 2 5)` signalling) in particular depend on
  SBCL float-trap behaviour that I did not exercise.
- None of the 28 suspected defects in section 4 was reproduced.
- The headless reproduction of the menu crash (plan section 3.6) is a
  design. The code path from a dequeued event with a degrafted sheet to the
  error is read from source; that the recorded CLX trace took that path
  through window events queued behind the disowning event is a hypothesis.

## Not read

- `Silex/geometry/region-utilities.lisp` (1,770 lines: polygon clipping and
  ellipse intersection), `region-set-composition.lisp`,
  `bounding-rectangle.lisp` beyond the constructor,
  `Silex/drawing/design.lisp`, `colors.lisp`, `pattern.lisp`,
  `text-style.lisp`, `Extensions/render`, `record-stream.lisp` beyond two
  methods, `redisplay.lisp`, `table-formatting.lisp`, `graph-formatting.lisp`,
  `bordered-output.lisp`, `presentations/*` bodies, `commands/*` bodies,
  `panes/composition.lisp`, `Backends/CLX`, `Backends/PDF`, `Backends/SVG`,
  most of `Documentation/Notes`.
- Laws for those modules are taken from the specification sections cited
  beside them, not from the implementation. Module workers should expect to
  adjust generator domains to what the implementation accepts and to report
  where it differs from the specification.

## Points the lead should know

- The handoff Quicklisp home has neither check-it nor FiveAM (nor `optima`,
  `trivial-backtrace`, `asdf-flv`). Plan section 1.1 gives the release names
  and md5 sums.
- PLAN.md Phase 0 bullet "Add check-it ... in a new `mcclim/properties`
  system" is the same work as brief `prop-harness`; assign it once.
- PLAN.md's baseline says no existing test is property-based. There are 21
  uses of FiveAM `for-all`; they are random but print no seed and do not
  shrink.
- `prop-harness` is the only wave-2 worker that edits `mcclim.asd`, and it
  owns the shared generator library. It must merge before any other
  property worker starts. `prop-drawing` also needs `prop-geometry`.
- `prop-sheets` is the brief tied to the menu crash and can start as soon as
  the harness is merged, in parallel with geometry.
- Two corrections made while writing, for the record: I first read
  `move-sheet` and `rigid-transformation-p` as defective and withdrew both
  after checking §5.3.2 and §5.3.1; they are not in section 4.
