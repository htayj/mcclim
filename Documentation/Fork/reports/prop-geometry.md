# prop-geometry: property suite for Silex/geometry

Branch `w/prop-geometry`, based on `43693062`. Brief 5.1 of
`Documentation/Fork/plans/properties.md`. Product code was not edited.

- **112 properties** cover every law of section 2.1: 77 hold on unmodified code
  and 35 are known failures, each with a pinned descriptor.
- **The 35 known failures come from 20 defects**, listed below. The most
  damaging is that open polylines lose their last edge when it closes the path.
- **All 8 planted defects are caught**, the five of the brief and three more.
- **Suspicions 11, 12, 15, 16, 17 and 19 are confirmed**, 14 in part, 18 as
  described; 13 is refuted.
- **No region operation on polygons, rectangles and rectangle sets failed**,
  apart from the edge-sharing predicate (finding 13).

## Results

All runs used `agent-job --memory-max 4G -- nix develop -c scripts/properties`
with `--suite geometry` and `TMPDIR` on disk.

| Options | Result |
|---|---|
| `--seed 20261223` (quick) | exit 0, 147 of 147 checks, 14 s |
| `--deep --seed 5` | exit 0, 147 of 147 checks, 2 min 35 s |
| `--planted --seed 7` | exit 0, 8 of 8 caught |
| `--replay geometry.transform.compose-applies-second-first:7:1:2 --defect geometry.compose-swapped` | exit 1, same generated and shrunk descriptors as the planted run |
| the same replay without `--defect` | exit 0, passed |

The 147 checks are 112 properties and 35 pins; checks of known failures count as
passes while their pins fail. The sound properties also passed for 14 more seeds in
the quick budget, run in a scratch image.

    PROPERTY-RUN seed=20261223 budget=quick sbcl=2.6.8
    Did 147 checks.
       Pass: 147 (100%)
       Skip: 0 ( 0%)
       Fail: 0 ( 0%)

    PROPERTY-RUN seed=5 budget=deep sbcl=2.6.8
    Did 147 checks.
       Pass: 147 (100%)
       Skip: 0 ( 0%)
       Fail: 0 ( 0%)

    PROPERTY-RUN seed=7 budget=quick sbcl=2.6.8
    PLANTED-CAUGHT geometry.angle-ignores-transformation by geometry.transform.reflection-reverses-angles
    PLANTED-CAUGHT geometry.collinear-lines-unnoticed by geometry.algebra.lines
    PLANTED-CAUGHT geometry.compose-swapped by geometry.transform.compose-applies-second-first
    PLANTED-CAUGHT geometry.inverse-is-transpose by geometry.composition.ellipse-and-polygon
    PLANTED-CAUGHT geometry.polygon-bounds-skip-last-vertex by geometry.bounds.arbitrary-polygon-is-tight
    PLANTED-CAUGHT geometry.polygon-difference-swapped by geometry.algebra.polygons
    PLANTED-CAUGHT geometry.rectangle-set-intersection-is-union by geometry.algebra.rectangle-sets
    PLANTED-CAUGHT geometry.strict-rectangle by geometry.membership.boundaries-are-closed
    PLANTED-SUMMARY defects=8 caught=8 survived=0

The planted run skipped exactly the 35 known failures.

## Findings

"Cause" says how it was established. *Patched*: a corrected definition, loaded
into a scratch image only, made the pinned descriptors pass. *Read*: from the
source and the failing values. Spec references are to the Franz copy
(`~/projects/lisp-machine/evidence/clim/clim2/specs`); it has the same text as
ours for every rule cited. Nothing was run on Genera, so its behaviour is known
here only as far as the specification and the Franz source show it. Paths are in
`Silex/geometry/`; property names omit the prefix `geometry.`.

### Polylines and lines

1. **An open polyline loses its last edge if that ends at its first point or on
   the way to it.** `(make-polyline* '(0 0 1 0 0 1 0 0))` has two edges.
   - Cause: `region-utilities.lisp:638`. The successor of the last point is taken
     to be the first point even if the polyline is open. Patched.
   - Required: a segment between each two consecutive points (regions.tex:449).
   - Property `membership.open-polyline`. Clipping or subtracting from a path joins
     the pieces with `region-union`, so this also breaks
     `composition.polyline-union`, `.polyline-intersection`, `.polyline-difference`,
     `.path-and-rectangle-set`, `.polyline-and-polygon`, `expression.paths`,
     `equality.reversed-paths` and `dimension.polyline-loses-no-points`.
2. **The union of two polylines that share an end joins the wrong points**
   (suspicion 11).
   - Cause: `region-composition.lisp:73` and `:75`; the two `append` forms are
     exchanged. Patched.
   - Required: all points in either region (regions.tex, `region-union`).
   - Properties `composition.joined-polylines` and `algebra.polylines`. The pin of
     the second also passes with the patch for finding 1.
3. **The difference of collinear lines can extend beyond the first line**
   (suspicion 12). `(2,0)-(3,0)` minus `(0,0)-(1,0)` is `(1,0)-(3,0)`.
   - Cause: `region-composition.lisp:317-318`; each parameter is clamped on one side
     only. Patched.
   - Required: points of the first region only (regions.tex, `region-difference`).
   - Properties `composition.collinear-difference` and `equality.equal-polylines`:
     a polyline with separate collinear edges is not `region-equal` to itself.
4. **The intersection of crossing paths is a point.**
   - Cause: `region-composition.lisp:164`. Patched.
   - Required: another path or `+nowhere+` (regions.tex:296). Franz agrees:
     `utils/extended-regions.lisp:125-141` accepts coincident lines only and
     cites the dimensionality rule. `region-intersects-region-p` inherits the
     difference. Callers that use the point need checking before this changes.
   - Property `dimension.path-intersection-has-no-points`.
5. **`make-polyline` removes points from the caller's list**, and `region-union`
   thereby removes vertices from its operands.
   - Cause: `region-utilities.lisp:640`, a `(setf cdr)` on the argument;
     `region-composition.lisp:73-75` shares list tails with the operands. Patched.
   - Required: the constructor may capture its argument (regions.tex, `make-polyline`);
     nothing allows it to modify it. Regions are immutable.
   - Properties `constructor.polyline-keeps-its-argument` and
     `composition.polyline-union-keeps-its-operands`.
6. **`make-polygon` removes points from the caller's list** in the same way.
   - Cause: `region-utilities.lisp:606`. Read.
   - Property `constructor.polygon-keeps-its-argument`.

### Ellipses

7. **An ellipse contains positions outside it**, up to about one unit. The unit
   circle contains `(1.7, 0)`.
   - Cause: `3.2.5-ellipses-and-elliptical-arcs.lisp:171-172` adds an epsilon for
     CLX rendering, as a comment there says; `:152` does it for arcs. Patched for
     ellipses.
   - Required: exact membership with a closed boundary (regions.tex:39).
   - Property `membership.ellipse-is-exact`. The other ellipse properties treat the
     widened rim as undecided, so they still test the rest.
8. **Crossing ellipses can count as one containing the other**, so their
   intersection is the whole of one.
   - Cause: `region-utilities.lisp:1353-1370`. The iteration stops only at an exact
     zero or a step below 1e-20, gives up after 100 steps and returns no roots.
     `containment-ellipse/unit-circle` (1212) reads that as "no crossing". For the
     pin of `predicates.ellipse-contains-ellipse` the polynomial has four roots in
     [-1, 1] and `newton-iteration` returns `NIL`. Patched.
   - Required: every point of the second region is in the first (`region-contains-region-p`).
   - Properties `predicates.ellipse-contains-ellipse`, `composition.ellipses` and
     `expression.areas`.
9. **The quadratic solver returns roots with the wrong sign.**
   `(maybe-solve-polynom-trivially #(1 -3 2))` returns -1 and -2; the roots are 1 and 2.
   - Cause: `region-utilities.lisp:1304-1307`, `p/2` for `-p/2`. Executed. No
     property isolates it, because finding 8 hides its effect.
10. **The intersection of ellipses is not `region-equal` to the one with the
    operands exchanged.**
    - Cause: for nested ellipses with a common tangent point, each counts as
      containing the other. For crossing ellipses the results are unreduced
      `standard-region-intersection` objects, which `region-predicates.lisp:157`
      cannot prove equal. Read; the patches for 7 and 8 do not repair it.
    - Required: true for the same set of points (regions.tex:148). The specification
      lets an implementation support only part of non-rectangular composition, but
      it must then signal an error rather than answer false.
    - Property `algebra.ellipses`.
11. **The intersection of disjoint ellipses, or of an ellipse and a disjoint
    polygon, is not `+nowhere+`**, while `region-intersects-region-p` is false.
    - Cause: `region-composition.lisp:112` builds a set without testing for
      disjoint bounding rectangles. Read.
    - Required: the predicate is false exactly if the intersection is `+nowhere+`
      (regions.tex:170).
    - Property `predicates.ellipses`.
12. **Collinear radii give `+nowhere+`.**
    - Cause: `3.2.5-ellipses-and-elliptical-arcs.lisp:82`; the condition does not
      exist in the source tree. Read.
    - Required: `ellipse-not-well-defined` is signalled (regions.tex:765 and 814).
      The Franz source does not define it either.
    - Property `constructor.collinear-radii-are-refused`.

### Rectangles and region sets

13. **Rectangles that share only an edge or corner intersect, but their
    intersection is `+nowhere+`** (suspicion 15).
    - Cause: `region-predicates.lisp:57-71`. Patched.
    - Required: false (regions.tex:170 with 296). Franz also answers true:
      `ltrb-well-formed-p` accepts empty rectangles, with a comment that questions
      it. Repaint code may rely on the wider test, so check callers.
    - Property `predicates.rectangles-intersect`.
14. **Normalizing a set that is not rectangular signals nothing** (suspicion 19).
    - Cause: `regions.lisp:196-203` ignores `:normalize`, and
      `region-set-not-rectangular` is only announced in `protocol.lisp:56`. Read.
    - Required: `region-set-not-rectangular` (regions.tex:257). Franz ignores
      `:normalize` for general unions too (`utils/region-arithmetic.lisp:23-25`).
    - Property `region-set.non-rectangular-is-refused`.

### Pie slices

15. **Transforming a slice transforms its angles by the inverse.** Correct for
    rotations only: scaling y by 2 turns an end angle of 7.5 degrees into 3.8 instead of 14.7.
    - Cause: `region-utilities.lisp:992-993`. The angles grow toward negative y, so
      the new angle is `(- (transform-angle tr (- eta)))`. Patched.
    - Required: regions are closed under affine transformations, so the image of the
      slice (regions.tex, "Other Region Types"). Franz keeps the angles unchanged
      and marks that as open (`utils/extended-regions.lisp:957-968`).
    - Properties `membership.transformed-slice` and `expression.mixed`.
16. **The bounding rectangle of a slanted slice is wrong**, too small or too large.
    - Cause: `region-utilities.lisp:1041-1048`. It adds the extreme x and y of the full
      ellipse when the slice covers an axis direction. A slanted ellipse reaches its
      extremes elsewhere. Read.
    - Required: the smallest rectangle that contains the region (bboxes.tex, section 4.1).
    - Property `bounds.slice`. Too small a rectangle can leave stale pixels.
17. **A line that crosses both sides of a narrow slice is clipped to the parts
    outside the slice.**
    - Cause: `region-composition.lisp:225-233` assumes a slice wider than a half
      turn. Read.
    - Required: the path clipped to stay inside the area (regions.tex, `region-intersection`).
    - Property `composition.line-and-slice`.
18. **Slices with equal angles are not `region-equal`** (suspicion 14).
    - Cause: `region-predicates.lisp:220-221`, and `:210-211` for arcs: `eq` on
      floats. Patched for ellipses.
    - Required: true (regions.tex:148).
    - Property `equality.equal-slices`.

### Transformations

19. **Rotations fail exact predicates** (suspicion 16). A quarter turn is not
    rectilinear, most rotations are not rigid, and a rotation composed with its
    inverse is not `transformation-equal` to the identity.
    - Cause: `coordinates.lisp:55-57` makes `coordinate=` exact, so the clamping in
      `transforms.lisp:200-221` has no effect; the tests are at 346-350 and 367-375.
      Read.
    - Required: rectilinear transformations include 90 degree rotations
      (transforms.tex:247), rigid ones include rotations (221), and the composition
      with the inverse is equal to the identity (286). A tolerance of about
      `single-float-epsilon` is encouraged (188). Franz also compares exactly.
    - Properties `transform.quarter-turn-is-rectilinear`, `.rotation-is-rigid` and
      `.rotation-inverse-is-identity`.
20. **`rectangle-transformation-error` carries `y2` where `y1` belongs**
    (suspicion 17).
    - Cause: `transforms.lisp:652`. Read.
    - Required: the specification only says "it is an error"; this is McCLIM's own
      condition.
    - Property `transform.rectangle-error-names-rectangle`.

## Suspicions 11 to 19

| Number | Verdict |
|---|---|
| 11 | Confirmed, both branches: finding 2 |
| 12 | Confirmed: finding 3 |
| 13 | Refuted as a failure. The union of a line and its reversal is a polyline object, but it is `region-equal` to the line (`equality.line-and-its-reversal`) |
| 14 | Confirmed for the angles: finding 18. Not confirmed for the radius vectors: exchanged and negated vectors give equal ellipses (`equality.ellipse-representation`) |
| 15 | Confirmed: finding 13 |
| 16 | Confirmed: finding 19 |
| 17 | Confirmed: finding 20 |
| 18 | Correct reading, not a failure. `transform-positions` is internal, and its values agree with `transform-position` for lists and vectors. For the identity it returns its argument, although a comment promises a vector |
| 19 | Confirmed: finding 14 |

## How the suite is built

- `model.lisp` evaluates descriptors in exact arithmetic and shares no region code
  with McCLIM. Areas are sampled on a 24 by 24 lattice, paths along their edges and
  beyond the ends of each.
- A sample on a boundary is undecided. So is a sample where a path only crosses
  another region, since the dimensionality rule may add or drop that point.
- Three mutants were added to those of the brief: polygon difference with its
  operands exchanged, coincident lines reported as disjoint, and `transform-angle`
  returning its argument.
- Known failures are split by defect where a generator allows it. Sound neighbours
  avoid the defect, for example by discarding collinear lines, so they keep running.
- After a fix, remove `:known-failure` from the properties whose pins then pass.
  Some may fail again for another defect in this list, mainly 1 to 3.

## Limits

- Elliptical arcs and Bezier regions have no descriptors, so they are not tested.
  The `eq` in `region-equal` for arcs and the epsilon for arcs were only read.
- Known failures do not run random trials, so the areas they cover may hide more
  defects. With findings 1 to 5 patched in a scratch image, all path properties
  passed for three seeds.
- Properties that need floats use tolerances: 1e-9 for angles, 1e-5 for ellipse
  membership, 1e-4 relative for ellipse bounds. Ellipses take `sqrt` of rationals,
  which gives single floats.

## Not run

- `scripts/test`: no file it loads was changed.
- Anything on Genera or Franz CLIM.

## Note on time caps

While the workstation was out of memory, trials that need 1 to 50 ms of CPU time
stalled for 10 to 40 s and were reported as timeouts. The harness caps wall time. A
`SB-EXT:TIMEOUT` in this suite should be replayed before it is treated as a defect;
none occurred in the runs above.
