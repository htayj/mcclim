# Names of Genera: drawing, geometry, windows and output records

Branch `w/names-output`, which contains master `a8aba901`. Not pushed.

## What applications will notice

1. **Graphs without explicit separations are laid out differently.** The defaults are now
   `*default-generation-separation*`, 20, and `*default-within-generation-separation*`, 10,
   in device units and for both orientations, as on Genera. Before, they depended on the
   text style. I looked at screenshots of these graphs on both backends, and no nodes
   overlap: the classes of the Listener, the conses of Clouseau, `draggable-graph`, and four
   of `graph-formatting-test`. No application got an explicit separation.
2. **`window-inside-edges` and `window-inside-size` of a scrolled pane** give the visible
   part, as on Genera, and no longer the whole drawing plane. Nothing in the tree calls them.
3. `draw-pixmap*` applies the drawing options: transformation (it moves the pixmap and does
   not scale it), clipping region and `:function`. It returns NIL.
4. Redisplay draws again when a pixmap record gets another pixmap or function.
5. `sheet-child` works on every sheet, and is an error when there is more than one child.
6. The internal `sheet-native-region*` is now `sheet-native-visible-region`. The exported
   function of the old name returns four coordinates.
7. **73 more names are exported from `CLIM`.** A program that uses the package and defines
   one of them itself now redefines the function or class of CLIM. The likeliest are
   `viewport`, `windowp`, `window-parent`, `window-children`, `window-root`,
   `window-margins`, `draw-triangle`, `draw-pixmap`, `top-level-sheet` and `sheet-child`.
   Two packages that both export such a name need a shadowing import. In the tree only
   Scigraph defines one, `draw-triangle`; its packages shadow it already. Completion over
   the names of `CLIM` finds more: two tests of Drei expected a single class.

## Summary

- 73 of the 78 names have the behaviour measured on Genera and are exported from `CLIM`.
  Five are left out, see below. Table B of `divergences.md` went from 190 names to 64; the
  other 53 are those of names-frames.
- Most are exports or thin definitions. New code: regular polygons, the pixmap functions,
  `note-cursor-change`, `text-style-mapping-exists-p`, the native positions of the pointer.

## Limits of single names

- **`with-medium-state-cached` saves nothing.** It has the values, the error when nested and
  the release on a non-local exit of Genera, but no cache stands behind it. Its docstring
  says so.
- `clim-stream-sheet`, `top-level-sheet`, `viewport`, `standard-graft`,
  `r-tree-output-record` and `r-tree-output-history` are second names of classes of the
  fork. `class-name` and the printed form keep the first name. Subclasses and methods work
  on both.
- `pointer-set-position` is the setter of `pointer-position`. Both use the coordinates of the sheet
  under the pointer, as on Genera, or those of the graft if there is none. This was changed later, in
  `2b94a787`; before, they used those of the screen. A backend has the position on the screen in
  `climb:pointer-screen-position`.
- `pointer-native-position` is relative to the window under the pointer, as measured.
- `port-set-pointer-cursor` lasts until the pointer enters a sheet with another cursor.
- `pointer-click-hold-event` is a class only. No backend of the fork makes such events.

## Left out

| Name | Reason |
|---|---|
| `stream-pointers` | The call fails on a Genera window: it has no method |
| `window-label` | Always NIL on Genera, and its setter changes nothing |
| `primitive-sheet-output-mixin` | An empty class; the Franz source has no method on it either |
| `realize-graft` | Called by the port when it makes a graft. In the fork `make-graft` has that role, so nothing would call it |
| `*x11-bitmap-search-path*` | Holds a path of the Lisp Machine file system. Whether binding it has an effect was not tested |

## Divergences that stay

In `Tests/parity/genera/known-gaps.lisp`:

- `geometry.center.odd`: Genera drops the half unit from the center.
- `geometry.set-position.rectangle`: `make-rectangle*` returns a movable rectangle in the fork.
- `record.set-start-cursor-position`: Genera moves the record too, against the specification.
- `text.style-mapping-exists-p.size`: fonts are scaled to any size in the fork.
- `draw.medium-string`: the medium of a stream that records only records, so
  `medium-draw-string*` on it is an error in the fork and draws on Genera.
- `shape.pixmap`: Genera puts the bounding rectangle of the record at the origin, not where
  the pixmap is.
- `shape.bezier.filled`, `shape.bezier.moved`: the bounds hold the control points on Genera
  and only the curve in the fork.

Not in the probes: `contrasting-dash-patterns-limit` is 9 in the fork and 16 on Genera, and
the fork clamps the viewport position to the contents.

## Tests

- `Tests/ledger/`: `geometry`, `drawing`, `windows` and `sheets` are new; `output-records`,
  `stream-pointer` and `streams` have more.
- Genera probes: `geometry`, `windows`, `shapes`, `sheets`, collected from CLIM 72.0.
- Replays: `graph-separations` (the defaults equal explicit 20 and 10, and differ from 60
  and 30) and `draw-pixmap` (colors, copy function, clipping, and the same after a redraw
  from the output history).
- No new property, so no new planted defect.
- **The tests of the first commits do not load one by one**: `Tests/ledger/streams.lisp`
  went into the first commit and needs names of the third. The commits were not built one
  by one.

## What was run

On `4c02910a`; only this report came after it.

| Step | Result |
|---|---|
| `scripts/parity-genera` | exit 0, 961 of 961 checks; 876 probes: 792 agree, 84 known gaps |
| `graph-separations`, `draw-pixmap`, CLX and SDL2 | exit 0, 4 of 4 |
| `scripts/test` | exit 0; 49, 3670 and 3672 checks passed, none failed; 87 warnings, baseline 87 |
| `scripts/properties --seed 11` | exit 0, 1489 passed, none failed |

Every in-tree system was loaded one after the other in one image, on `b8e32987` and on
master `a8aba901`. The result is the same: 71 of 74 load. `mcclim-bezier`,
`mcclim-bezier/core` and `mcclim-bezier/clx` fail on both, because `MCCLIM-RENDER` has no
symbol `CURVE-TO`.

## What was not run, or only read

- **`scripts/properties` on other seeds, `--planted`, and `scripts/gui-replay-all` on either
  backend.** The lead runs them after the merge.
- Master after `a8aba901` is not merged in.
- The inheritance graph of Clouseau was not looked at. A graph with the same options is in
  `graph-separations`.
- The new tests were not run against the code before each commit. Tests of a new name
  cannot pass there, since the symbol was not exported.
- `realize-graft` and `primitive-sheet-output-mixin` were judged from the Franz source.
- `port-set-pointer-cursor` and the native positions were tested with stand-ins for the port
  and the pointer, not with a real pointer on CLX or SDL2.
