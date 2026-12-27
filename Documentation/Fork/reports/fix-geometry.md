# fix-geometry: the 20 findings of prop-geometry

Branch `w/fix-geometry`, based on `778db5ee`. One commit per finding.

- **16 findings are fixed** in `Silex/geometry/`.
- **4 are not defects** by the project's order of authority: 12, 13, 14 and 19.
  CLIM on Genera behaves as McCLIM already does. For 12, 14 and 19 the
  specification says otherwise, so **the lead may want to decide these again**.
- No `:known-failure` mark is left in `Tests/properties/geometry/`. All pinned
  descriptors stay; seven were added.
- **One caller outside this brief now needs a change**: the bounding box of a
  recorded slice, see "Affected callers".

## Gates

One job at a time in a shared slot with `agent-job --memory-max 4G`, in a clone of
the branch in a scratch directory.

| Command (after `nix develop -c`) | Commit | Result |
|---|---|---|
| `scripts/properties` | `9432d2e8` | exit 0, 584 of 584 checks, seed 201542405930454963 |
| `scripts/properties --planted --suite geometry --seed 12` | `9432d2e8` | exit 0, 8 of 8 caught, none by a timeout |
| `scripts/test` | `253355dd` | exit 0, 2143 and 49 checks passed, 87 warnings (baseline 87) |
| `scripts/gui-replay-all` | `253355dd` | exit 0, 5 runs |
| `scripts/properties --deep --suite geometry --seed 5` | `253355dd` | **exit 1**, 150 of 152 checks |

`9432d2e8` changes only `Tests/properties/geometry/`, which `scripts/test` and the
replays do not load.

**The two deep failures were an error in the test model.** In both, the sample was
the crossing point of a path and the path subtracted from it. The dimensionality
rule keeps that point, and McCLIM does; the model said it was removed. Such samples
are meant to be left out, and `9432d2e8` does so. Both trials pass when replayed,
and both are pinned. The deep run was not repeated, because the lead allows one.

An earlier planted run with seed 7 exited 0 too, but two of its eight catches were
timeouts on the overloaded machine, so it is not counted.

## What Genera says

Probe forms and answers are in `Tests/properties/geometry/genera/`
(`findings.lisp`, `refusals.lisp`, each with an `.expected` file). CLIM 72.0:

- Crossing lines, and lines that share an end, have the intersection
  `+nowhere+` and do not intersect.
- Rectangles that share an edge or a corner intersect.
- Collinear and zero radii make an ellipse; no condition is signalled, and
  `ellipse-not-well-defined` does not exist.
- `:normalize` is ignored for a set of lines, and `region-set-not-rectangular`
  does not exist.
- Transformations are compared exactly. A quarter turn made with
  `make-rotation-transformation` is not rectilinear, while the same matrix with
  exact zeros is. None of 24 rotations is rigid. A scaling by 1 + 1e-7 is not
  equal to the identity.
- Neither constructor modifies its argument.
- **Ellipses have no methods** for membership, equality, containment or
  intersection, and polylines have none for membership or intersection. Findings
  7, 8, 10, 11, 17 and 18 were therefore decided by mathematics and the
  specification.

## Findings

| Nr | Result | Change |
|---|---|---|
| 1 | Fixed | The first point follows the last one only in a closed polyline |
| 2 | Fixed | The two `append` forms are exchanged |
| 3 | Fixed | Both parameters are clamped to 0 and 1 |
| 4 | Fixed | Crossing paths give `+nowhere+`, as on Genera |
| 5 | Fixed | `make-polyline` copies its argument, and also accepts a vector |
| 6 | Fixed | `make-polygon` likewise |
| 7 | Fixed for ellipses | Membership evaluates the implicit equation of the radii given to the constructor; exact for rationals. Arcs keep their widened rim, see "Limits" |
| 8 | Fixed | Containment is decided by the sign of a quartic with rational coefficients, using Sturm chains; no tolerance |
| 9 | Fixed by removal | Nothing calls the Newton and quadratic solver any more |
| 10 | Fixed | Intersections with equal members are equal; ellipses are compared by outline and not by rounded axes |
| 11 | Fixed | Disjoint and nested ellipses and polygons are recognized before a set is built, also for `region-difference` |
| 12 | Not a defect | Genera signals nothing. The result stays `+nowhere+` |
| 13 | Not a defect | Genera answers true for touching rectangles. The intersection stays `+nowhere+` (on Genera it is an unreduced set) |
| 14 | Not a defect | Genera and Franz ignore `:normalize` here. The CLX backend passes `:normalize t` for any clipping region, so an error would reach drawing code |
| 15 | Fixed | The angles are transformed forward |
| 16 | Fixed | The extremes are those of the slanted ellipse |
| 17 | Fixed | The line is cut at the sides and at the center, and each piece is tested |
| 18 | Fixed | Angles are compared by value, after normalization |
| 19 | Not a defect | Genera compares exactly, a quarter turn included |
| 20 | Fixed | `y1` |

The four properties for 12, 13, 14 and 19 now state the behaviour above. Five were
renamed to say so; the pins keep their descriptors under the new names:

- `constructor.collinear-radii-are-accepted`
- `region-set.normalize-leaves-other-sets-alone`
- `transform.quarter-turn-class-is-exact`
- `transform.rotation-rigidity-is-exact`
- `transform.undone-rotation-equality-is-exact`

`predicates.rectangles-intersect` keeps its name.

One change has no finding of its own: a slice or arc with only one angle given
left the other `NIL`, and membership then failed with an error. It now gets the
default of the specification (0 or 2 pi). Test: `regions.ellipse.default-angles`.

`Tests/geometry/regions.lisp` marked one membership check of finding 7 as an
expected failure. It is an ordinary check now.

## Failing before, passing after

The marked properties and pins of `prop-geometry` are the failing state. Pins
that stopped failing because of an earlier commit got a successor:

- 5: `constructor.polyline-keeps-its-argument.pin-2` failed without the copy.
- 8: `composition.ellipses.pin-2` and `predicates.ellipse-contains-ellipse.pin-2`
  come from random failures with findings 1 to 7 fixed.
- 10: `algebra.ellipses.pin-2` comes from a random failure with findings 1 to 9
  fixed. `pin-3` is a plain crossing pair.

## Affected callers

Not edited, since they are outside this brief.

- **`Toolkits/CLIM/extended-output/output-record.lisp:1575-1576` needs the change
  of finding 15.** It transforms the angles of a recorded slice with its own copy
  of the inverse. `transform-ellipse`, which draws the slice, is now correct, so
  under a scaling that is not uniform the record's bounding box no longer fits
  what is drawn. Rotations and uniform scalings are not affected. The internal
  helper `climi::transform-ellipse-angles` does the whole computation.
- `Silex/drawing/medium.lisp:365` and `Backends/CLX/drawing.lisp:158` call
  `transform-ellipse`: slices drawn through a scaling change to the right angles.
- `Backends/CLX/drawing.lisp:268`, `Backends/CLX/medium.lisp:337` and
  `Extensions/render/utilities.lisp:40` test single pixels against a region. An
  ellipse used as a clipping region loses its extra rim of up to one pixel.
- Users of `region-intersects-region-p` with two paths now get false for paths that
  only cross. A search of the tree found no caller that passes two paths or uses
  the crossing point.

## Limits

- Elliptical arcs still contain positions near them. No property covers arcs, and
  an exact test would make almost no position with float coordinates a member.
- An intersection or difference that cannot be reduced is still a set. For slices,
  containment and disjointness may answer false when they cannot be decided, which
  gives such a set and never a wrong region.
- On Genera the angles of a slice stay as they are under a transformation, and its
  box for the angles 0 to pi/4 lies toward positive y, so its angles seem to be
  measured from the first radius to the second. The specification measures them
  counter-clockwise from the x axis, as McCLIM does. This was not examined further.
