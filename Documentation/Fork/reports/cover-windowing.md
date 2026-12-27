# Windowing paths missed by the coverage run

Of the 72 tier 1–3 entries left after excluding the process operations and `medium-copy-area`,
one primary method is unreachable on a well-formed basic sheet: `sheet-disown-child` on
`sheet-leaf-mixin`. The leaf has no children, so the `basic-sheet` around method signals
`sheet-is-not-child` or returns without calling it. Nothing was removed. The other entries have
checks in `Tests/properties/sheets`; this is a source audit, not a new SB-COVER measurement.

## Changes

- CLIM II `silica.tex`, lines 425–441: mapping a bounding rectangle through a shear signalled
  `rectangle-transformation-error`. Sheet mapping now takes the extrema of all four transformed
  corners for non-rectilinear maps, even for lines and points. `transform-rectangle*` itself is
  unchanged. `shrink-sheet` on a basic sheet now signals the condition it named, not a type error
  from trying to construct an undefined condition.
- Lines 705–730: immediate input sheets now share the queue slot and ownership rules with standard
  input sheets. Dispatch stays synchronous. A mirrored immediate pane uses the frame's queue;
  removing the pane does not disconnect it. Dispatch with a nil delegate discards the event.
- The pulse handler scheduled one repeat per link in a delegation chain. Only the first handler
  schedules it now. Cancelling a pulse prevents the next repeat.
- A simple queue mistook the port's wait for an earlier alarm for the caller's timeout. Read and
  listen now use the same wait loop and check the schedule on that wakeup. The concurrent queue
  was not changed. The test moves a pending alarm to the present from the wait predicate, without
  sleeping, and checks both queues, including a timer already due at a zero timeout.

## Evidence

`scripts/properties --suite sheets --seed 5319`:

- `a9ee19c51`, before fixes: 158 of 170 passed. The failures included the mapping and shrink
  conditions, absent immediate queue, dispatch to nil, an extra pulse and nil in place of a timer.
  One test looked up a non-stream pane as a stream; it now uses `find-pane-named`.
- `3f34e442b`: 178 of 181 passed. The test clock rearmed an already delivered alarm; corrected
  in `cce67879a`.
- `3c5da99b3`: 266 of 266 passed, none skipped. This includes the port, font, selection, pixmap,
  drawing, repaint and program argument checks.
- `bfe8b0d1d`, same command with `--planted`: 31 pinned, 30 random, none left out. The new
  pins caught ignoring occluders, using the forward map in reverse, swapping oval radii,
  suppressing pulse repeats and returning timeout instead of a timer.

The explicit empty-queue and wait-predicate pins were added after these runs. No deep budget,
full unit suite, lint, GUI replays, live display or historical implementation was run.
