# fix-layout: seed failures and the 20 findings of prop-layout

Branch `w/fix-layout`, based on master `6f8e6b70`.

- **All layout seed failures and all 20 findings are fixed.** The layout suite has no
  known failures left; every pin is kept as a regression.
- **Finding 12 changes how applications look.** Read "What applications will
  notice" before merging.
- Findings 15 and 16 had local fixes and are done, not deferred.
- Four more defects came up on the way and are fixed.
- **`scripts/properties` without `--suite` does not pass on any of the 12 seeds,
  on this branch or on master.** The failures are in the records suite, which
  this branch does not touch. See "Runs".

## Seed failures

Twelve seeds on unmodified code: 1, 7, 21, 42, 99, 512, 1414, 2024, 31337,
65537, 777777, 20261223. Three failed.

| Seed | Property | Pins |
|---|---|---|
| 1414 | `frame.resize-restores` | `frame.resize-restores.pin-1` |
| 21 | `frame.resize-restores` | `frame.resize-restores.pin-2` |
| 20261223 | `frame.history` | `frame.history.pin-1` |

One cause, in the product (`c26fea33`): `layout-child` skipped the move if the
wanted position equalled the origin of the child's own region, always 0,0, and
the size was unchanged. A pane that had been moved away from 0 was never moved
back. The three pins fail before the fix (74 of 77 checks pass) and pass after
it. With only this fix, 40 seeds passed (21, 1414, 20261223, 1, 100 to 135).

## Findings

| # | Result | Commit | Decided by |
|---|---|---|---|
| 1 fill absorbs a deficit | fixed | `646ef0aa`, `07c54f60` | Genera, spec |
| 2 size of a table | fixed | `a4b32e49` | spec, Franz |
| 3 grid with spacing | fixed | `b1239515` | spec |
| 4 new layout, old size | fixed | `d1f2094d` | spec |
| 5 layout change resizes the frame | fixed | `c02ebaf9` | Franz; Genera inconclusive |
| 6 `(number pane)` | fixed | `0b68e2b5` | spec, Franz, Genera |
| 7 gap limits the minor size | fixed | `9cd7255e` | Genera, Franz |
| 8 box without panes | fixed | `5e0f72cc` | spec; differs from Genera |
| 9 grid child not laid out | fixed | `13b166fd` | McCLIM's own rule |
| 10 inside of a restraining pane | fixed | `2e54672c` | spec |
| 11 maximum of a scroller | fixed | `4acdc832` | Genera |
| 12 unsupplied limits | fixed | `dd291b02` | spec, Genera, Franz |
| 13 `(number :relative)` | fixed | `97139018` | spec; differs from Genera |
| 14 `:spacing` | fixed | `07755a25` | spec |
| 15 quadratic resize | fixed | `09bb9ff1` | measured |
| 16 one layout for each changed pane | fixed | `85c221fe` | measured |
| 17 new frame manager | fixed | `f06a57f1`, `dada40a4` | spec |
| 18 disowned frame enabled | fixed | `23ca7c87` | Genera, Franz |
| 19 layouts of a disowned frame | fixed | `e7ece7fd` | Genera, spec |
| 20 adopted twice | fixed | `8f096c0a` | Genera, Franz |

The 12 seeds were run on the layout suite at these commits only; the commits
between them were not tested one by one, so a bisection may meet failures there.

| Commit | Contains | Failing seeds |
|---|---|---|
| `b1239515` | findings 1 to 3 | 0 |
| `2e54672c` | and 4 to 10 | 0 |
| `8f096c0a` | and 13, 14, 17 to 20 | 0 |
| `85c221fe` | and 15, 16 | 12, in scroller and frame properties |
| `dd291b02` | and 11, 12 | 12, in `frame.history-in-scroller` |
| `8ca76b88` | and three of the further fixes | 0 |
| `aeb5349d` | all | 0 |

### Work, findings 15 and 16

| | before | after |
|---|---|---|
| `allocate-space` calls on a resize, spacing panes nested 2, 4, 8, 16 deep | 6, 15, 45, 153 | 3, 5, 9, 17 |
| layouts after a batch of 2, 8, 32 changed panes | 2, 8, 32 | 1, 1, 1 |

### Further defects

- **Contents of a scroller or label that keep their size were not laid out**
  (`894c9ac0`), the same fault as 9. New property `frame.history-in-scroller`.
- **A frame that asks for exactly 100 by 100 was not laid out when adopted**
  (`8ca76b88`): a new sheet already has that size, so nothing changed. The new
  property found it.
- **The menu bar relied on finding 7** (`d48dba43`). It ends in a fill, whose
  false limit kept the bar from growing. Without it the bar was 138 pixels high
  and the menu replays failed. The frame now gives its spare height to the
  application's panes.
- **The root pane did not get the size of the window** (`cb93cb74`,
  `aeb5349d`). It was kept within its own limits, which left margins in a large
  window and put the edge of the panes outside a small one.

## What applications will notice

1. **A gadget or a box with `:width` or `:height` alone is now rigid.** To let
   it grow or shrink, add `:max-width +fill+` or `:min-width`, or put it in a
   box as `(+fill+ pane)`. For stream panes this was changed later: the size
   is the least size and the pane may grow, as on Genera; see
   [pane-sizes](pane-sizes.md).
2. **A box that is too small overflows** once its contents are at their minimum.
   Before, they shrank without a limit. Fills give way first, down to 0.
3. **A row with a gap or fill can grow in height**, which `(horizontally ()
   button +fill+)` in a column did not do before.
4. `adopt-frame` on a frame with a manager and `enable-frame` on a disowned
   frame signal an error.

Callers in this tree that give a size without limits. I did not edit them:

- `Applications/Debugger/clim-debugger.lisp:123-130` and
  `Applications/Clouseau/src/application.lisp:51-58`
- `Examples/clim-fig.lisp:353-369`; the canvas is a fill and still adapts
- `Libraries/ESA/esa.lisp:1049, 1225, 1499, 1590-1601`
- `Libraries/Drei/drei-redisplay.lisp:576, 979`, `Examples/image-viewer.lisp:40`,
  `Toolkits/CLIM/dialogs/menu-choose.lisp:297, 316` and
  `Applications/Debugger/clim-debugger.lisp:325`, which set the size of a live
  pane
- `Toolkits/CLIM/dialogs/accept-values-macro.lisp:86`

The list comes from searches of these files, not of the whole tree: a wider
search was denied. Other examples are likely to be affected. Only the
applications of the GUI replays were run, among them Fig and the Listener.

## Genera

Probes and results are in `Tests/properties/layout/genera/`. Evaluate
`panes.lisp`, `frames.lisp` and `scroller.lisp` in this order in one session.

| Question | Genera |
|---|---|
| vbox of 25: rigid 20, fill, pane 5 to 30 preferring 20 | panes 20 and 5, second at y = 20 |
| the same with `(:fill pane)` | 20 and 5; the fill pane gives way |
| `(1 pane)`, pane of 2 | gets 1, not clamped |
| hbox of a pane 1 to 9 high and a fill | maximum height 9 |
| `:width 7 :height 5` alone | 7 7 7, 5 5 5 |
| scroller around a rigid child of 50 | 64 wide; 300 with `:width 300` |
| `layout-frame` 400 by 350, root maximum 302 by 202 | root gets 400 by 350 |
| enable, disable a disowned frame | error; nothing |
| layouts of a disowned frame | still listed |
| second `adopt-frame` | error, frame listed once |

Where the fork differs from Genera on purpose:

- **Box without panes.** Genera gives a box of one fill a width of -1.
- **`(number pane)`.** Genera refuses numbers above 1; the specification takes
  them as device units.
- **`(number :relative)`.** Genera puts the list into the requirement unread.
- **Gaps.** Genera signals an error when it allocates space to a box with a
  number in it.

Genera has no hrack, vrack, grid or restraining pane and no `shrink-frame`.
Changing the layout of my probe frames failed there with "No applicable method
for SHEET-PARENT", so finding 5 rests on the Franz source.

Not one of the findings: `with-look-and-feel-realization` is lexical on Genera.
`make-pane` in a function called from its body warns there; here it works.

One `oracle.sh up` was reported as failed under load but had started a session
without a guest. It blocked the oracle from 13:02 to 13:16, until I saw that it
was mine and stopped it.

## Runs

All at `aeb5349d`, the last commit with code. Master was still `6f8e6b70`, so
there was nothing to merge.

| Check | Result |
|---|---|
| layout suite, 12 seeds | passes, 81 checks for each seed |
| whole property suite, 12 seeds | **fails on all 12**, in the records suite only |
| records suite on master `6f8e6b70`, 12 seeds | fails on all 12 with the same failures |
| planted layout defects, seed 7 | 5 of 5 caught |
| `scripts/test` | passes, 2159 checks, 87 warnings (baseline 87) |
| `scripts/gui-replay-all` | passes, 10 of 10 runs |

The seeds were run in one image for each group by a driver that calls
`run-properties`, not by twelve calls of `scripts/properties`.

**So the condition that `scripts/properties` exits 0 on 12 seeds is not met.**
What fails, on master too, in files this branch does not own:

- `records.arc-stays-in-bounds` and its pin-1 are marked as known failures but
  pass now. This alone fails every seed.
- `records.replay-restores-cleared-canvas`, not pinned: seed 21 trial 6 size 9,
  seed 20261223 trial 6 size 9, seed 42 trial 13 size 17, seed 31337 trial 20
  size 25, seed 777777 trial 21 size 26.
- `records.replay-equals-drawing`, not pinned: seed 99 trial 16 size 20.

Not run: the deep budget, the SDL2 backend, and applications outside the GUI
replays.
