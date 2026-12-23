# prop-layout: WORK IN PROGRESS, paused for memory

Draft notes, not a report. One quick run so far (`--suite layout --seed 1`). The
second run, after fixing DESTRUCTURING-BIND errors in `panes.lisp`, was stopped
and its results were not read.

## Spec copies

The Franz directory was not read: a command that listed it was denied. By
`cart-spec.md` the Franz text equals the first import, `a03608bb`. Diffed against
that commit, `panes.tex` and `frames.tex` differ only in wording, `:scroll-bars`,
`:icon`, `frame-manager-p` and an added `standard-frame-manager` entry.

## Failed in run 1, to pin once shrunk descriptors are read

- compose.table: width is the largest row sum, not the sum of column maxima
- compose.box-without-panes: spacing is subtracted when a box has no panes
- compose.gap-keeps-minor: a gap or fill sets the minor maximum to 0 (spec silent)
- compose.repeatable, frame.resize-restores: scroller maximum includes the
  child's current size; split scrollers into their own property
- options.unsupplied-limits: spec says they default to :width / :height
- options.relative-limits: `(n :relative)` signals CASE-FAILURE
- options.change-spacing: check that only `:spacing` is ignored
- allocate.fixed-content: `(n pane)` is clamped to the pane's own limits
- frame.history-in-grid: grid does not re-lay out a child of unchanged size
- restraining.inside-follows: contents not laid out again (my reading of the spec)
- work.resize-linear: allocations look quadratic in depth, from reading only
- batch.keep-frame-size: one layout per changed pane
- select.uses-new-requirement, select.keeps-frame-size: stale top-level
  requirement suspected; check the spec on :resize-frame

The output I read was the tail of the log, so this list may be incomplete.

## Next

1. Rerun the quick suite. allocate.tree, .fill-surplus, .fill-deficit, .table,
   .grid and .grid-spacing have not had a valid run.
2. Mark and pin known failures in `regressions.lisp`.
3. Write `planted.lisp` with the five planted defects of brief 5.10.
4. Planted run, one replay, deep run, report, commit, `hc send` to t2dm.
