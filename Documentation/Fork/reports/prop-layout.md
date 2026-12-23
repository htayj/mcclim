# prop-layout: space composition, allocation, layouts and frame states

Branch `w/prop-layout`, brief 5.10 of `Documentation/Fork/plans/properties.md`.
Only `Tests/properties/layout/*` and this file changed.

- **50 properties.** 29 hold; 21 fail on unmodified code and are kept as known
  failures with 24 pinned descriptors.
- **The ones an application is most likely to meet**: panes overlap when a box
  with a `+fill+` shrinks (1), tables are given too little space (2), a grid with
  spacing draws past its edges (3), and switching layouts leaves the frame with
  the old layout's size and limits (4, 5).
- Section 4 of the plan lists no suspicion for this module.
- **Deep not run**; see below.

## Results

Every command ran as `flock -w 14400 ~/worktrees/.mcclim-slot.N agent-job
--memory-max 4G -- nix develop -c ...`, several to one slot.

| Command | Result |
|---|---|
| `scripts/properties --suite layout --seed 1` | exit 0 |
| the same with `--seed 12` and `--seed 345` | exit 0, exit 0 |
| `scripts/properties --planted --suite layout --seed 7` | exit 0, 5 of 5 caught |
| `--replay layout.state.follows-model:7:4:4 --defect layout.enable-stays-disabled` | exit 1, shrunk to `(:adopt :enable)` as in the planted run |
| the same replay without the defect | exit 0 |

    PROPERTY-RUN seed=12 budget=quick sbcl=2.6.8
     Did 74 checks.
        Pass: 74 (100%)
        Skip: 0 ( 0%)
        Fail: 0 ( 0%)

The 74 checks are 50 properties and 24 pins. Known failures count as passes.

    PROPERTY-RUN seed=7 budget=quick sbcl=2.6.8
    PLANTED-CAUGHT layout.allocation-ignores-maximum by layout.allocate.fill-surplus
    PLANTED-CAUGHT layout.change-keeps-cached-requirement by layout.change.resize-frame
    PLANTED-CAUGHT layout.enable-stays-disabled by layout.state.follows-model
    PLANTED-CAUGHT layout.horizontal-box-sums-heights by layout.allocate.tree
    PLANTED-CAUGHT layout.vertical-spacing-once-less by layout.compose.after-change
    PLANTED-SUMMARY defects=5 caught=5 survived=0

These are the five defects of the brief. Each is caught by a law, not by an
incidental error.

**Deep not run.** Swap was 15.3 of 16 GB full. The command is
`scripts/properties --deep --suite layout --seed 5`. The full suite with all
modules and `scripts/test` were not run either.

## Spec copies

I diffed `panes.tex` and `frames.tex` between the Franz copy and
`Documentation/Specification`. No difference affects a law here: they are
wording, `:scroll-bar` against `:scroll-bars`, `:icon`, the spelling of
`frame-manager-p`, and an added `standard-frame-manager` entry. Line numbers
below are in the Franz copy. "Franz source" is `silica/db-box.lisp`,
`silica/db-layout.lisp` and `clim/frames.lisp` beside it, read in part for
comparison and not run. A later search there was denied, so its tables,
restraining panes and handling of deficits were not compared.

## Known failures

`composition.lisp` and `layout-protocol.lisp` are in `Toolkits/CLIM/panes`;
`frames.lisp` and `frame-managers.lisp` are in `Toolkits/CLIM/frames`. Causes
marked "probed" were checked by running code; the others are from reading.

### Allocation and composition

1. **A fill absorbs a deficit, so later panes move back over earlier ones.**
   `allocate.fill-deficit`. Probed: a vbox of a rigid 20-high pane, a `+fill+`
   and a pane of 5 to 30, preferred 20, laid out 25 high, puts the last pane at
   y = -5 with height 30.
   - Cause: `composition.lisp:502` gives a fill weight 1 whatever the sign of the
     excess, so the fill becomes negative and no pane shrinks.
   - Required: a fill can absorb space (panes.tex, contents of `horizontally`),
     and panes give up space down to their minimum. 25 is this box's own minimum.
2. **A table is as wide as its widest row and as high as its highest column.**
   `compose.table`. Rows of widths (9 0) and (0 9) ask for 9; the columns
   need 18.
   - Cause: `composition.lisp:826-845` takes the width from the row totals and the
     height from the column totals. They should be exchanged.
   - Required: a two-dimensional table arrangement (panes.tex:358).
3. **The cells of a grid with spacing extend past its edges.**
   `allocate.grid-spacing`. Two rows, spacing 1, height 1: the second cell spans
   1.5 to 2.
   - Cause: `allocate-space` (`composition.lisp:923`) adds the spacing between
     cells but does not subtract it before dividing the space.
4. **A new layout gets the size and limits of the previous one.**
   `select.uses-new-requirement`. Probed: from a layout of 0 by 0 to one of 9 by
   9, `layout-frame` without arguments gives 0 by 0. With the top-level sheet's
   cached requirement cleared first, it gives 9 by 9.
   - Cause: `generate-panes` puts new panes under the top-level sheet and does not
     clear that sheet's cache.
   - Required: `layout-frame` without a size uses the preferred size of the
     top-level pane (frames.tex:581).
5. **A layout change resizes a frame without `:resize-frame`.**
   `select.keeps-frame-size`. Probed: a frame laid out at 100 by 100 becomes
   5 by 5.
   - Cause: `adopt-frame-panes` (`frame-managers.lisp:242-245`) resets the size
     as for a new frame. `(setf frame-current-layout)` then reads that size as
     the one to keep (`frames.lisp:283`).
   - The spec is silent. The code intends to keep the size, and the Franz source
     does so for frames that are not resizable.
6. **A pane in `(number pane)` gets its own limits instead.**
   `allocate.fixed-content`. `(1 pane)` with a pane of width 2 composes to 1 and
   allocates 2, so the pane overflows the box.
   - Cause: `layout-child` clamps to the pane's requirement.
   - Required: "that many device units are allocated to the pane" (after
     panes.tex:313). The Franz source does not clamp.
7. **A gap or fill stops a box from growing in the other dimension.**
   `compose.gap-keeps-minor`.
   - Cause: a content without a pane counts with a minor maximum of 0 in the
     `minimize` at `composition.lisp:465`.
   - The spec has no rule. The Franz source counts only panes.
8. **A box without panes subtracts its spacing from its size.**
   `compose.box-without-panes`.
   - Cause: `(1- n)` at `composition.lisp:474-476` is -1. Minor. The Franz source
     has the same arithmetic.

### Changes that are not laid out

9. **A grid does not lay out a child whose cell keeps its size.**
   `frame.history-in-grid`.
   - Cause: `allocate-space` for a grid calls only `move-and-resize-sheet`
     (`composition.lisp:939`), which does nothing for an unchanged region. The
     FIXME above `layout-child` in `layout-protocol.lisp` describes this.
10. **A change inside a restraining pane does not lay out its contents.**
    `restraining.inside-follows`.
    - Cause: `note-space-requirements-changed` for that pane is empty
      (`composition.lisp:1053`).
    - Required: the pane stops relayout of panes "outside of the restraining
      context" (panes.tex:401). That the inside is still laid out is my reading.
11. **The maximum of a scroller includes the current size of its child.**
    `scroller.compose-repeatable` and `scroller.resize-restores`, with one
    scroller inside another. Resizing a frame and restoring its size leaves
    another geometry, and `compose-space` depends on the last layout.
    - Cause: `composition.lisp:1216` and the matching height line.

### Options

12. **Unsupplied limits are 0 and `+fill+`.** `options.unsupplied-limits`.
    - Cause: the defaults in `merge-one-option` (`layout-protocol.lisp:150-180`).
      A comment there gives consistency with `make-space-requirement` as the reason.
    - Required: they default to `:width` and `:height` (panes.tex:246). Fixing
      this changes the layout of existing applications.
13. **`(number :relative)` signals an error.** `options.relative-limits`.
    - Cause: `layout-protocol.lisp:169` and `174` expect `(:relative number)`; the
      documented form reaches an `ecase` in `spacing-value-to-device-units`.
    - Required: panes.tex:253.
14. **`change-space-requirements` ignores `:spacing`.**
    `options.change-both-spacings`. `:x-spacing` and `:y-spacing` work.
    - Cause: the `:before` method in `layout-protocol.lisp` has no `:spacing`.
    - Required: any creation option can be passed (panes.tex:610).

### Work

15. **A resize allocates space quadratically in the depth of the panes.**
    `work.resize-linear`. Probed with nested spacing panes: 6, 15, 45 and 153
    calls of `allocate-space` at depths 2, 4, 8 and 16.
    - Cause: `layout-child` resizes the child, whose region notification already
      allocates space, and then allocates space again.
    - The bound of four calls for each pane is from plan 2.10, not the spec.
16. **A batch lays out the frame once for each changed pane.**
    `batch.keep-frame-size`. With `:resize-frame t` it is laid out once.
    - Cause: the loop at the end of `invoke-with-changing-space-requirements`
      notifies the parent of each pane, and each notification reaches the frame.
    - The spec says only that the layout protocol is invoked "appropriately"
      (panes.tex:635). One layout is the law of plan 2.10.

### Frames

17. **A new frame manager disables the frame.** `state.transfer-preserves`.
    - Cause: `(setf frame-manager)` (`frames.lisp:212`) disowns and adopts without
      restoring the state.
    - Required: a transfer preserves `frame-state` (frames.tex:1039).
18. **A disowned frame becomes enabled or disabled.**
    `state.disowned-not-enabled`. Probed: `enable-frame` signals a `case-failure`
    but leaves `:enabled`; `disable-frame` returns and leaves `:disabled`.
    - Cause: both set the state first (`frames.lisp:688-702`).
    - Required: `frame-state` gives the current state (frames.tex:1068). The Franz
      source signals an error for enabling and ignores disabling.
19. **A disowned frame has no layouts, even after it is adopted again.**
    `select.layouts-survive-disown`. The second part was probed.
    - Cause: `disown-frame` clears the slot (`frame-managers.lisp:153`).
    - Required: `frame-all-layouts` returns all possible layouts (frames.tex:567).
20. **A frame adopted twice is listed twice, and its first top-level sheet stays
    grafted.** `state.adopt-twice`, probed.
    - Cause: `adopt-frame` does not check for a manager (`frame-managers.lisp:135`).
    - The spec does not say what a second adoption does. The property accepts an
      error or a clean second adoption.

Items 1 to 20 cover 21 properties because item 11 has two.

## Changes to the draft properties

- `allocate.fill-deficit` first failed because it held a pane in `(+fill+ pane)`
  inside a rack to its own maximum. That was an error in the law. Corrected, the
  property found item 1.
- `state.adopt-twice` first reported an error from its own cleanup.
- Scrollers, `:spacing` and the operations on disowned frames have their own
  properties, so that their failures do not stop the sound cases from running.

## Limits

- Minor maxima follow my model, the smallest maximum but not less than the
  preferred size, because the spec has no rule. It agrees with the code.
- A known failure does not run its random trials, so a second defect behind one
  stays hidden until the first is fixed.
- Trees have at most three levels above the leaves, not the four of the plan.
- Only the label property uses the raster port. The rest run on the null port.
- Limits in units such as `(3 :mm)` are not tested.
