# Property suites and robustness: plan for Phases 2 and 3

Written 2026-12-23 against `c6dc3cef` (branch base `0f81a3e6`). Planner: `plan-properties`.
Nothing in this plan was built or executed. Every statement about McCLIM or
check-it behaviour comes from reading source; statements in section 4 are
suspicions, not confirmed defects.

Citations use `file:line` for source and `§N.M (file.tex:line)` for the
specification in `Documentation/Specification`.

## 0. Summary of decisions

- One new ASDF system, `mcclim/properties`, under `Tests/properties/`. FiveAM
  stays the runner and reporter; check-it supplies generators and shrinking
  only. Our own driver owns seeding, sizing, replay and error trapping,
  because check-it's own driver cannot replay a failure (section 1.4).
- Generators produce printable descriptors (lists, keywords, integers,
  rationals), never CLIM objects. A `realize` function per module builds the
  object. This makes counterexamples printable, shrinkable and pasteable into
  a regression file.
- Geometry uses exact rational coordinates wherever the law is algebraic.
  `coordinate` is `real` and `coordinate=` is `=` (`Silex/geometry/coordinates.lisp:46-57`),
  so rational inputs give exact results and laws can be stated without a
  tolerance. Floats are used only where the code forces them (rotation,
  ellipses, text metrics).
- The sheet and event model can reach the menu crash class headless, without
  Xvfb, on a scripted test port derived from the Null port (section 3.6).
  Whether the specific event ordering proposed there is the one in the
  recorded trace is unverified.
- Wave 2 starts with one harness worker that owns `mcclim.asd`, the driver and
  the shared generator library. Ten module workers follow, file-disjoint.

## 1. Wiring check-it in

### 1.1 Dependencies and how to obtain them

- check-it is `check-it-20150709-git` in the Quicklisp dist `2026-01-01`
  (system `check-it`, depends on `alexandria`, `closer-mop`, `optima`).
- The handoff Quicklisp home (`~/projects/lisp-machine/evidence/clim/home/quicklisp`)
  contains neither check-it nor FiveAM nor their extra dependencies. Missing
  releases, with the md5 recorded in that dist's `releases.txt`:
  - `check-it-20150709-git.tgz` `0baae55e5a9c8c884202cbc51e634c42`
  - `optima-20150709-git.tgz` `20523dc3dfc04bb2526008dff0842caa`
  - `fiveam-20241012-git.tgz` `fafcbbeb6f20d07cfd7bccc362bdc8cd`
  - `trivial-backtrace-20230214-git.tgz` `e4ca5a103fd923b398fd7795b432cbec`
  - `asdf-flv-version-2.2.tgz` `55f33e734bce84b3be67c9b4ed0a1462`
- The Phase 0 flake must provide these. Until it lands, the harness worker
  unpacks the five tarballs into a directory outside the repository (for
  example `~/worktrees/.property-deps/`), verifies the md5 sums above, and
  prepends that directory to `CL_SOURCE_REGISTRY`. The handoff home stays
  read only. Nothing is vendored into the repository.
- PLAN.md Phase 0 has the bullet "Add check-it alongside FiveAM in a new
  `mcclim/properties` system, with seed printing and replay". That bullet is
  the harness brief `prop-harness` below. Assign it to one worker only.

### 1.2 System and file layout

`mcclim.asd` gains two systems (owned by `prop-harness`, listed in full in
its brief so later workers never touch the file):

- `mcclim/properties`: depends on `mcclim`, `mcclim-raster-image`,
  `mcclim/test-util`, `fiveam`, `check-it`. `test-op` calls
  `clim-properties:run-properties`.
- `mcclim/robustness` (Phase 3): depends on `mcclim/properties`,
  `clim-examples`. `test-op` calls `clim-robustness:run-robustness`.

`mcclim/test` is unchanged and does not depend on check-it. The existing
`in-order-to` on `mcclim` keeps running only `mcclim/test`.

```
Tests/properties/
  package.lisp            package CLIM-PROPERTIES
  harness.lisp            defproperty, seeds, budgets, replay, traps
  planted.lisp            define-planted-defect, check-planted-defects
  generators/base.lisp    integers, rationals, choice, frequency, text
  generators/geometry.lisp points, rectangles, polygons, ellipses, transforms
  generators/scene.lisp   drawing-op descriptors and draw-scene
  support/raster.lisp     render to pattern, pixel access, image comparison
  support/self-test.lisp  generator domain tests, harness self-test
  geometry/               model.lisp transforms.lisp regions.lisp
                          bounding-rectangles.lisp planted.lisp regressions.lisp
  drawing/                oracle.lisp shapes.lisp options.lisp designs.lisp
                          planted.lisp regressions.lisp
  records/                model.lisp tree.lisp replay.lisp planted.lisp regressions.lisp
  redisplay/              documents.lisp redisplay.lisp planted.lisp regressions.lisp
  formatting/             text.lisp tables.lisp graphs.lisp planted.lisp regressions.lisp
  presentations/          generators.lisp lattice.lisp round-trip.lisp
                          translators.lisp planted.lisp regressions.lisp
  input/                  buffer-model.lisp editor.lisp gestures.lisp
                          queue-model.lisp planted.lisp regressions.lisp
  commands/               generators.lisp tables.lisp parsing.lisp planted.lisp regressions.lisp
  sheets/                 test-port.lisp model.lisp ops.lisp genealogy.lisp
                          events.lisp tracking.lisp planted.lisp regressions.lisp
  layout/                 generators.lisp space.lisp panes.lisp frames.lisp
                          planted.lisp regressions.lisp
Tests/robustness/         package.lisp fuzz.lisp faults.lisp threads.lisp
```

`prop-harness` creates every file above. Files outside its own set are
created as stubs holding only `(cl:in-package #:clim-properties)` (or
`#:clim-robustness`), so the system loads from the first merge and module
workers only fill files that already exist. A module worker that needs
another file stops and reports, per CONVENTIONS.md.

### 1.3 Coexistence with FiveAM

- Suite root `:mcclim.properties`, one child suite per module
  (`:mcclim.properties.geometry`, ...). It is not placed under `:mcclim`, so
  `(asdf:test-system "mcclim")` keeps its current cost and dependency set.
- `defproperty` expands to a FiveAM `test`. A failing trial calls
  `5am:fail` with the replay line; a passing property records one
  `5am:pass`. FiveAM therefore counts properties, not trials.
- check-it's `check-it` macro and its `regression-case` files are not used.
  Only `check-it:generator`, `generate`, `shrink`, `def-generator`,
  `def-genex-macro` and the size variables are used.
- Existing FiveAM `for-all` tests (`Tests/geometry/algebra.lisp`,
  `Tests/utils.lisp:90`, `Tests/presentations/standard-presentations.lisp:190`)
  stay as they are. They are not replayable: FiveAM stores the live
  `*random-state*` object in the result, prints no seed and does not shrink
  (`fiveam-20241012-git/src/random.lisp:126-150`). New properties must not
  use `for-all`. Porting the old ones is out of scope for wave 2 because no
  wave-2 worker owns those files.
- Pinned counterexamples are plain FiveAM tests in `<module>/regressions.lisp`
  written with `define-regression` (descriptor literal plus the property
  function). They run in both budgets and never use randomness.
- A property that fails because of a product defect is kept, marked
  `:known-failure "symptom"` in `defproperty`, and its shrunk descriptor is
  pinned. A known failure reports as expected; if it starts passing the test
  fails with "unexpected success", in the manner of `clim-test-util:fails`
  (`Tests/util/package.lisp:27-45`). Property workers do not edit product code.

### 1.4 Seeds: printing and replay

check-it's driver cannot be used for replay (`check-it-20150709-git/src/check-it.lisp:120-148`):
it seeds with `(make-random-state t)` unless told otherwise, and on failure
prints the `*random-state*` object as it is after the failing value was
generated, so re-running from the printed state yields the next value, not
the failing one. The harness therefore drives trials itself.

- Master seed: a non-negative integer. Taken from `MCCLIM_PROPERTY_SEED`, or
  from `(random (expt 2 62) (make-random-state t))` when unset. The first line
  of every run is `PROPERTY-RUN seed=<n> budget=<quick|deep> sbcl=<version>`.
- Per-trial state: `(sb-ext:seed-random-state (mix master (fnv1a-64 name) trial))`
  bound to `*random-state*` for generation only. `mix` is a fixed 64-bit
  integer hash written in the harness. `name` is the property's symbol name
  as a string. Each trial is independent of every other trial, so one trial
  replays without running its predecessors.
- Size: `check-it:*size*` and `*list-size*` are bound per trial from the trial
  index (ramp, section 1.5). The size is a function of budget and trial
  index and is also printed, so replay does not depend on the budget.
- Failure output, one line then details:
  `PROPERTY-FAILED <name> seed=<n> trial=<k> size=<s>`, followed by the
  generated descriptor with `~S`, the shrunk descriptor with `~S`, the
  condition (if any) with its type, and the form
  `(clim-properties:replay '<name> :seed <n> :trial <k> :size <s>)`.
- `replay` regenerates that one trial and runs the property body outside
  FiveAM with no handlers, so the debugger or a backtrace shows the failure.
  `MCCLIM_PROPERTY_REPLAY=<name>:<seed>:<trial>:<size>` does the same from
  the shell and exits non-zero on failure.
- Descriptors must be printed before the body runs (check-it does the same,
  `check-it.lisp:126`), because shrinking and careless bodies mutate lists.
- Stateful properties print the op list as the descriptor. Ops are written
  so that any subsequence is valid (indices are taken modulo the number of
  live objects, illegal ops are legal model transitions that expect an
  error), so list shrinking cannot leave the domain.

### 1.5 Trial budgets

`MCCLIM_PROPERTY_BUDGET` selects the budget; default `quick`.

- quick (every commit, CI unit job): 100 trials per property, size ramp
  2 to 30, stateful sequences up to 40 ops, 10 s wall cap per property
  (`sb-ext:with-timeout`; a timeout is a failure and prints the seed). Target
  for the whole system: under 5 minutes inside `agent-job --memory-max 4G`.
- deep (nightly and before each milestone): 5,000 trials, size ramp 2 to
  100, stateful sequences up to 300 ops, 10 min cap per property.
- Cost classes scale the trial count: `:cost :light` ×1, `:heavy` ×1/4
  (anything rendering to a raster image), `:stateful` ×1/2.
- Raster properties render at 64×64 or smaller unless the property is about
  size, to stay inside the memory limit.
- A property may set `:max-size`; none may raise the wall cap.

### 1.6 check-it pitfalls confirmed from its source

Paths are relative to `check-it-20150709-git/src/`. These were read, not run.

1. Small default bound. `*size*` is 10 (`generators.lisp:3`). Integer
   generators clamp both requested bounds to ±`*size*`
   (`generators.lisp:284-300`): `(integer 0 1000)` yields 0..10, and
   `(integer 100 200)` yields only 10, which is outside the requested range.
   Rule: never pass bounds to `integer`. Generate `(integer)` and map into
   the domain; the harness ramps `*size*`.
2. `real` is unsafe. It yields single floats only, and the two-bound case
   computes the low bound from `(abs high)` (`generators.lisp:317-318`), so
   `(real -1 5)` ranges over [-5,5) and `(real 2 5)` calls `(random 0.0)`,
   which signals. Rule: do not use `real`. Build rationals and floats from
   integers with `map`.
3. Reals and characters never shrink (`shrink.lisp:71-74`, `127-133`).
4. List length is capped at `*list-size*` minus one, 19 by default, whatever
   `:max-length` says, and `*list-size*` decays by 0.8 per nesting level
   (`generators.lisp:4-5`, `204-217`). `:min-length` or `:length` at or above
   the current `*list-size*` calls `random` with a non-positive argument and
   signals. Rule: fixed-arity data uses `tuple`; `:min-length` at most 2 and
   only at nesting depth 0 or 1.
5. `or` has no weights, and a single-alternative `or` divides zero by zero in
   `compute-weights` (`generators.lisp:230-243`). The harness provides
   `frequency` (a `chain` over an integer) and forbids one-armed `or`.
6. `guard` retries by unbounded recursion (`generators.lisp:367-371`). A
   rarely satisfied guard exhausts the control stack, which is a
   `storage-condition`, not an `error`. Rule: construct values in the domain
   with `map`; `guard` only for predicates that hold for more than half of
   inputs.
7. Shrinkers leave the domain in three places:
   - a constant alternative of `or`, or a constant returned from a `chain`
     body, is shrunk by the plain value shrinkers when it is an integer or a
     list (`shrink.lisp:135-161`, `279-283`, `41-42`, `76-77`), so
     `(or 100 200)` can shrink to 1;
   - `string` shrinking drops characters without regard to `:min-length`
     (`shrink.lisp:118-120`);
   - `struct` shrinking sets slots one at a time with no cross-slot check
     (`shrink.lisp:234-252`).
   Rule: constants in `or` are keywords or symbols only; numbers come from
   `(map f (integer))`; `string` and `struct` generators are not used. Every
   module's `realize` normalises its descriptor (for example sorts corner
   coordinates and adds 1 to widths), so any shrunk descriptor still denotes
   a valid object. `support/self-test.lisp` checks this for every exported
   generator: 1,000 generated values and their shrinks under an always-false
   test must satisfy the generator's domain predicate.
8. Shrinking mutates cached lists in place and passes shallow copies to the
   test (`shrink.lisp:173-215`). Property bodies must not mutate descriptors.
9. Only `error` is trapped (`check-it.lisp:55-68`). Stack exhaustion,
   `sb-ext:timeout` and `sb-sys:interactive-interrupt` are not errors. The
   harness traps `serious-condition` except `sb-sys:interactive-interrupt`,
   and records the condition type in the failure.
10. The built-in `character` generator covers codes 0 to 127 including
    control characters, and `string` is alphanumeric only
    (`generators.lisp:107-123`, `321-339`). Text generators for Unicode and
    bidirectional cases are written in `generators/base.lisp` from integers.
11. `def-generator` stores bias in a class-allocated slot
    (`generators.lisp:634-637`). Recursive generators are not thread safe.
    Generation always happens on the test thread, also in Phase 3 thread
    tests.

### 1.7 Driver interface (for workers)

```lisp
(defproperty geometry.transform.compose-associative
    ((a (gen-transformation)) (b (gen-transformation)) (c (gen-transformation)))
    (:suite :mcclim.properties.geometry :cost :light)
  (let ((a (realize a)) (b (realize b)) (c (realize c)))
    (holds (transformation-equal
            (compose-transformations a (compose-transformations b c))
            (compose-transformations (compose-transformations a b) c)))))
```

- The body passes when it returns normally and every `holds` form was true.
  `holds` takes an optional format control and arguments for the report.
- `(discard)` rejects a trial; more than 5 discards per accepted trial fails
  the property as "generator too narrow".
- `(classify key)` counts trials by key; the distribution prints in deep
  runs so a worker can show the interesting cases were exercised.
- `define-regression name property descriptor...` pins a counterexample.
- `define-planted-defect name (&key function method) replacement` registers a
  mutant; `check-planted-defects suite` installs each mutant in turn, runs
  the suite quick, and requires at least one property to fail, then restores
  the original definition in an `unwind-protect`. It runs only when
  `MCCLIM_PROPERTY_PLANTED=1`, in its own SBCL image, never in the same image
  as a normal run.

## 2. Modules

Each module lists generators with domain restrictions, laws with their
source, the oracle, and the headless backend. "Null" is `mcclim-null`.
"Raster" is `mcclim-raster-image` via
`(with-output-to-drawing-stream (s :raster :pattern :width w :height h) ...)`
(`Backends/RasterImage/output-to-image.lisp:34-78`). "None" means no port.

### 2.1 Geometry (Silex/geometry)

Backend: none.

Generators (`generators/geometry.lisp`, descriptors in parentheses):

- `gen-coordinate`: integer; `gen-rational-coordinate`: integer over 1..8;
  `gen-float-coordinate`: double built from two integers. Constructors must
  accept any real (§3.1, regions.tex:36).
- `gen-point` `(:point x y)`.
- `gen-rectangle` `(:rect x y w h)`, realised with `w,h ≥ 1`; a second
  generator `gen-degenerate-rectangle` allows zero width or height, which the
  constructor may turn into `+nowhere+` (§3.1, regions.tex:36 "may
  canonicalize it to +nowhere+").
- `gen-line` `(:line x1 y1 x2 y2)`; coincident ends give `+nowhere+`
  (`3.2.3-lines.lisp:43-51`).
- `gen-polygon` `(:polygon (x y)...)`, 3 to 7 vertices; variants: convex
  (sorted by angle around the centroid, exact with rationals), simple, and
  arbitrary (self-intersecting allowed). `gen-polyline` with `:closed`.
- `gen-ellipse` `(:ellipse cx cy r1dx r1dy r2dx r2dy start end)`; the two
  radius vectors must not be collinear (§3.2.5, regions.tex:689); angles
  either both absent or both in [0, 2π).
- `gen-rectangle-set`: union of 1 to 6 rectangles.
- `gen-region-expr`: a tree of `(:union a b)`, `(:intersection a b)`,
  `(:difference a b)`, `(:transform tr a)` over leaves, depth at most 4.
  Area-only, path-only and mixed-dimension variants are separate generators
  because of the dimensionality rule (§3.1.2, regions.tex:174).
- `gen-transformation` `(:tr mxx mxy myx myy tx ty)` rational; restricted
  generators: translation, scaling (non-zero factors), rectilinear (scaling
  composed with a quarter-turn given as an exact integer matrix), invertible
  (determinant non-zero, enforced by construction: a product of elementary
  matrices), singular, reflection, and rotation by a float angle.

Reference model (`geometry/model.lisp`): an independent evaluator
`(model-member expr x y)` returning `:in`, `:out` or `:boundary`, written
from the set definitions with exact rationals: rectangle by comparison,
polygon by exact crossing count plus exact on-segment test, ellipse by its
quadratic form with a relative tolerance band reported as `:boundary`,
set operations pointwise, transforms by applying the inverse. This is the
"rasterised reference model" of PLAN.md: properties sample it on a lattice
(default 24×24 points over the expression's model bounding box, offset by
1/3 and 1/7) and skip `:boundary` samples, because regions are closed
(§3.1, regions.tex:36) and the dimensionality rule makes boundaries
representation-dependent.

Laws:

- Transformations, group structure (§5.3.2, transforms.tex:261;
  `transforms.lisp:384-394`): composition is associative; identity is a left
  and right unit and `compose-transformations` returns
  `+identity-transformation+` for inverse pairs (`make-transformation`
  canonicalises, `transforms.lisp:142-160`); `(invert-transformation
  (invert-transformation t))` equals `t`; inverse of a composition is the
  reversed composition of inverses.
- `invertible-transformation-p` is true exactly when `invert-transformation`
  does not signal `singular-transformation` (§5.1.1, transforms.tex:37;
  §5.3.1, transforms.tex:175).
- Composition order (§5.3.2): `(transform-position (compose-transformations a b) x y)`
  equals applying `b` then `a`; `compose-translation-with-transformation`
  and `compose-transformation-with-translation` (and the scaling and
  rotation pairs) equal the corresponding explicit compositions
  (`transforms.lisp:429-451`).
- Predicate lattice (§5.3.1): identity ⇒ translation ⇒ rigid; translation ⇒
  even-scaling ⇒ scaling ⇒ rectilinear; reflection ⇔ negative determinant;
  each restricted generator satisfies its predicate; rectilinear ⇔ the image
  of every sampled axis-aligned rectangle is axis-aligned (model check).
- Applying (§5.3.3, transforms.tex:339): `untransform-position` inverts
  `transform-position`; `transform-distance` ignores translation and is
  linear; `transform-rectangle*` equals the bounding rectangle of the four
  transformed corners for rectilinear transformations and signals
  `rectangle-transformation-error` otherwise; `transform-positions` and
  `transform-position-sequence` agree element-wise with `transform-position`
  for lists and vectors (`transforms.lisp:560-643`).
- Angles: for a rotation by θ, `transform-angle` adds θ modulo 2π and
  `untransform-angle` inverts it; for a reflection the orientation reverses
  (`transforms.lisp:726-746`). Float tolerance 1e-9.
- `make-3-point-transformation*` maps the three points to their images and
  signals `transformation-underspecified` exactly for collinear inputs
  (§5.2, transforms.tex:64); `make-reflection-transformation*` is an
  involution fixing both points.
- Region membership against the model: for every `gen-region-expr` and every
  non-boundary sample, `region-contains-position-p` of the CLIM result
  equals the model (§3.1.1, regions.tex:134; §3.1.2). This single law covers
  `region-union`, `region-intersection`, `region-difference` and
  `transform-region` for all leaf pairs.
- Region algebra by `region-equal` on rectangle sets, where the band
  representation is canonical (`region-predicates.lisp:181-184`):
  commutativity, associativity, idempotence, absorption, distributivity,
  `A \ A = ∅`, `A ∪ ∅ = A`, `A ∩ everywhere = A`, De Morgan through
  `region-difference` from a common superset. The existing
  `Tests/geometry/algebra.lisp` covers polygons and rectangles with
  non-replayable generators; the new suite adds rectangle sets, points,
  lines, ellipses and mixed dimension, each in its own property so a known
  failure in one class does not hide the others.
- Predicates agree with composition (§3.1.1): `region-intersects-region-p a b`
  ⇔ `(region-intersection a b)` is not `+nowhere+`; `region-contains-region-p a b`
  ⇔ `(region-difference b a)` is `+nowhere+`; `region-equal` is an
  equivalence relation and is implied by descriptor equality for objects
  built twice from the same descriptor.
- Rectangle sets (§3.1.2, regions.tex:174): `region-set-regions` of a union
  of rectangles returns pairwise non-overlapping rectangles whose union has
  the same membership as the input; `:x-banding` and `:y-banding` give the
  same membership; normalising a non-rectangular set signals
  `region-set-not-rectangular`.
- Dimensionality rule (§3.1.2): union of an area with a path or point is the
  area; a path minus a point is the path (`region-composition.lisp:33-35`,
  `277-279`).
- Bounding rectangles (§4.1, bboxes.tex:6; §4.1.1, bboxes.tex:113): every
  model-in sample lies inside `bounding-rectangle*`; for points, lines,
  rectangles, polylines, polygons and rectangle sets the box is tight (equal
  to the min and max of the defining coordinates); for ellipses each side of
  the box is touched within tolerance; `bounding-rectangle*` of a transformed
  region contains the transformed samples; the convenience accessors
  (§4.1.2, bboxes.tex:156) agree with `bounding-rectangle*`.
- Space requirements (`Silex/geometry/space-requirements.lisp:358-410`):
  `space-requirement-combine` with `+` is associative and commutative,
  `space-requirement+*` equals `space-requirement+` with a constructed
  requirement, components satisfy `min ≤ preferred ≤ max` after
  `make-space-requirement` for generated consistent inputs.

### 2.2 Drawing (Silex/drawing, Extensions/render through RasterImage)

Backend: Raster. PDF, SVG and PostScript are compared only in deep runs and
only when a rasteriser is on `PATH` (section 2.2 "differential"). CLX and
CLX-fb need an X server and belong to the Phase 0 GUI job, not to this
system.

Generators (`generators/scene.lisp`):

- `gen-ink`: opaque colours from a fixed palette of 8 distinguishable RGB
  triples; a separate `gen-translucent-ink` with opacity k/4.
- `gen-line-style`: thickness 1..6, cap and joint shape from the three
  standard values each, dashes absent or from `+contrasting-dash-patterns+`
  (§10.3, drawing-options.tex:407).
- `gen-draw-op`: `(:rectangle rect filled ink)`, `(:polygon ...)`,
  `(:line ...)`, `(:ellipse ...)`, `(:point ...)`, `(:text string x y style)`
  with integer coordinates inside the canvas plus a margin so clipping at
  the canvas edge is exercised.
- `gen-scene`: 1 to 12 ops, optional scene transformation (translation by
  integers, or rectilinear) and optional clipping region (rectangle or
  rectangle set).
- `draw-scene stream scene` interprets a scene through the public drawing
  functions (§12.5, graphics.tex:335).

Oracle (`drawing/oracle.lisp`): a sandwich test against the geometry model.
For a filled shape drawn with an opaque ink at identity or integer
translation, a pixel whose whole unit square, grown by one pixel, is
model-in must have the ink colour; a pixel whose square grown by one pixel
is model-out must be unchanged; other pixels are unconstrained. This encodes
"drawing is approximate" (§12.3, graphics.tex:81) and the rendering
conventions (§12.4, graphics.tex:165) without fixing antialiasing. For
stroked shapes the model region is the path thickened by half the line
thickness.

Laws:

- Shape rendering satisfies the sandwich for rectangles, polygons, ellipses,
  thick lines and points (§12.4; `Silex/drawing/graphics.lisp:195-254`).
- Painter's order (§12.2, graphics.tex:42): for a scene of opaque filled
  shapes, each pixel that is interior to at least one shape has the ink of
  the last shape whose interior contains it.
- Translation equivariance: drawing a scene under an integer translation
  gives the image of the untranslated scene shifted by that translation,
  pixel exact, where both are inside the canvas (§10.2.1,
  drawing-options.tex:306).
- Transformation agrees with geometry: `(with-drawing-options (s :transformation tr) (draw-design s r))`
  equals `(draw-design s (transform-region tr r))` under the sandwich, for
  rectilinear `tr` (§10.2, drawing-options.tex:179; `graphics.lisp:86-90`).
- Clipping: drawing with `:clipping-region c` changes no pixel whose grown
  square is outside `c`, and equals the unclipped image on pixels whose
  grown square is inside `c` (§10.1, drawing-options.tex:12;
  `Silex/drawing/medium.lisp:260-268`). Nested clips intersect.
- Drawing options are restored: after `with-drawing-options` exits normally
  or by non-local exit, ink, line style, text style, transformation and
  clipping region equal their prior values (`graphics.lisp:91-116`).
- `draw-design` of a region equals the matching `draw-*` call
  (§14.5, designs.tex:237; `graphics.lisp:195-286`).
- Colour algebra (§13.3, colors.tex:124; §14.1, designs.tex:40):
  `make-rgb-color` and `color-rgb` round trip; `make-ihs-color` and
  `color-ihs` round trip within tolerance; `compose-over` with an opaque
  foreground is the foreground; `compose-in` with `+everywhere+` is the
  identity; opacity composition is multiplicative.
- Determinism: rendering the same scene twice gives identical patterns.
- Text: `text-size` width is additive over concatenation for a fixed style
  and no newlines, within a kerning tolerance of 1 pixel per joint, and
  monotone in string length; the drawn glyph pixels lie inside
  `text-bounding-rectangle*` placed at the draw position (§11.1.1,
  text-styles.tex:84).

Differential oracle (deep only): the same scene to Raster and to SVG and PDF
files, rasterised by `rsvg-convert` and `gs` when present, compared under
the sandwich with a 2 pixel band. The worker records which tools were found.
If none is found the property reports as skipped, not passed.

### 2.3 Output recording (Toolkits/CLIM/extended-output/output-record.lisp, record-stream.lisp)

Backend: none for structure, Raster for replay.

Generators (`records/model.lisp`): op lists over a forest of records:
`(:add parent-index class rect)`, `(:delete index)`, `(:move index dx dy)`,
`(:clear index)`, `(:add-compound parent-index class)`. Leaf records are
`standard-rectangle-displayed-output-record`-like records made by recording
a draw op on a recording stream with `:draw nil`; compound classes are
`standard-sequence-output-record` and `standard-tree-output-record`. Indices
are taken modulo the number of live records. Coordinates are integers;
zero-size leaves are generated on purpose.

Reference model: a plain tree of structs holding a rectangle and an ordered
child list. Differential oracle: the same op list applied to a sequence
record and to a tree record must give the same observable results.

Laws:

- After every op: `output-record-count` and the set returned by
  `output-record-children` match the model; every child's
  `output-record-parent` is its parent (§16.2.2, output-recording.tex:279).
- Extent: a compound record's bounding rectangle equals the union of its
  children's non-empty rectangles, and equals what `tree-recompute-extent`
  computes from scratch (§16.2.3, output-recording.tex:354;
  `output-record.lisp:487-626`).
- Move: `(setf output-record-position)` on a compound record moves every
  descendant by the same delta and leaves sibling records untouched
  (§16.2.1, output-recording.tex:123; `output-record.lisp:322-347`).
- Queries equal brute force over the model:
  `map-over-output-records-containing-position` and
  `map-over-output-records-overlapping-region`, with zero and non-zero
  `x-offset`/`y-offset`, visit exactly the model's records, most recent first
  for position queries (§16.2.2; `output-record.lisp:672-695`, `815-847`).
- Errors: adding a record that has a parent, adding a record to itself or to
  a descendant, and deleting a non-child with `errorp` true signal `error`;
  deleting a non-child with `errorp` false returns without signalling and
  without changing the tree (§16.2.2).
- Replay equals drawing: a scene drawn on a Raster recording stream with
  `:record t :draw t` gives image A; clearing the canvas and calling
  `stream-replay` on the history gives image B; A and B are identical. The
  same with `:draw nil` then replay equals direct drawing with `:record nil`
  (§16.4.1, output-recording.tex:595; §16.2.1 `replay-output-record`).
- Replay with a region changes no pixel outside the region (sandwich).
- Erase: `erase-output-record` followed by replay equals the scene without
  that op, for scenes of non-overlapping opaque shapes (§16.4.1,
  output-recording.tex:595).
- `with-output-to-output-record` leaves the stream's history, cursor
  position and drawing options unchanged (§16.4.4).
- Text records: for a generated text with newlines written to a recording
  stream, the concatenation of `text-displayed-output-record-string` over
  the history in order equals the text (§16.3.3, output-recording.tex:463).

### 2.4 Incremental redisplay (redisplay.lisp)

Backend: Raster.

Generators (`redisplay/documents.lisp`): a document is a list of rows
`(id value kind)` with unique ids and a small value alphabet; an edit script
is a list of `(:set i value)`, `(:insert i row)`, `(:delete i)`,
`(:swap i j)`, `(:resize)`. The display function writes each row inside
`updating-output` with `:unique-id id :cache-value value`; kinds select
text, a rectangle, a nested `updating-output`, or a table row.

Oracle: full redisplay. After each edit, `redisplay` on the long-lived
stream must give the same image and the same flattened record list
(class, rectangle, text) as a fresh stream displaying the current document
from scratch.

Laws:

- Incremental equals full after every edit (§21.2, redisplay.tex:180;
  §21.3, redisplay.tex:301). This is the property that would have caught
  the class of the Fig Undo/Redo report if Fig used incremental redisplay;
  the handoff's separate incremental frame passed 42 comparisons, so this
  property is expected to start green.
- Idempotence: a second `redisplay` with no edit changes neither image nor
  records, and the display function's cached branches are not re-run
  (counted through a closure) when `cache-value` is unchanged (§21.2).
- `:fixed-position t` rows do not move when earlier rows change height.
- Cursor: the stream cursor after incremental redisplay equals the cursor
  after full display.

### 2.5 Text, table and graph formatting (text-formatting.lisp, table-formatting.lisp, graph-formatting.lisp, bordered-output.lisp, Silex utilities line breaking)

Backend: Raster recording stream with `:draw nil` (real font metrics, no
display). The Null medium reports a text width of 0 for every string
(`Backends/Null/medium.lisp:112-122`), so it cannot carry layout properties.

Generators: words from a small alphabet plus spaces and newlines; a second
generator adds right-to-left runs and combining marks from
`Documentation/Notes/multi-directional-text.org`; tables as a rectangular or
ragged list of cell contents with options `:x-spacing`, `:y-spacing`,
`:equalize-column-widths`, `:multiple-columns`, `:align-x`, `:align-y`;
graphs as rooted DAGs and trees (adjacency lists over small integers) with
`:orientation`, `:merge-duplicates`, `:graph-type`.

Laws:

- Line breaking (`climi::line-breaks`, extends `Tests/utils.lisp:90`):
  concatenating the pieces gives the input; no piece is wider than the
  margin unless it is a single unbreakable unit; with a break strategy, breaks
  occur only at break characters or at emergency positions.
- Filling (§20.3, text-formatting.tex:65): inside `filling-output` every
  recorded text line's right edge is at most `:fill-width`, unless the line
  is a single word; the non-whitespace character sequence is preserved; the
  `:after-line-break` prefix appears at the start of every line after the
  first (`text-formatting.lisp:36-74`).
- Indentation (§20.2, text-formatting.tex:33): inside `indenting-output`
  every line's left edge is at least the indentation; the cursor's x returns
  to the prior line start after the form (`text-formatting.lisp:76-93`).
- `format-textual-list` (§20.1, text-formatting.tex:6): output equals a
  reference function over the item strings, separator and conjunction; the
  reference is written from the specification text and any disagreement is
  reported, not silently adopted.
- Tables (§17.2, table-formatting.tex:115; §17.3, table-formatting.tex:377):
  cells of one column share a left edge and cells of one row share a top
  edge; no two cells overlap; each cell record lies inside its column's and
  row's extent; adjacent columns are separated by at least `:x-spacing` and
  rows by `:y-spacing`; with `:equalize-column-widths` all columns have equal
  width; column width is the maximum content width; row-wise and column-wise
  tables of the transposed content have transposed cell positions;
  `:multiple-columns` preserves row order and cell count; a table inside a
  cell satisfies the same laws.
- `formatting-item-list` (§17.3.4, table-formatting.tex:566): every item
  appears once; with `:n-columns n` no row has more than `n` cells; order is
  row-major or column-major per `:row-wise`.
- Graphs (§18.1, graph-formatting.tex:39): every node of the model appears
  exactly once with `:merge-duplicates t` and once per path otherwise; node
  records do not overlap; along the orientation axis a child starts after
  its parent ends, by at least `:generation-separation`; siblings are
  separated by at least `:within-generation-separation`; one edge record per
  model edge; a cyclic input terminates with `:merge-duplicates t`.
- Bordered output (§19, bordered-output.tex): the border record contains the
  inner record with the stated padding for each standard shape.
- Text size (§15.4, extended-output.tex:371): `stream-string-width` is
  additive over concatenation within tolerance; cursor advance after
  `write-string` equals `text-size`'s cursor delta.

### 2.6 Presentations (Toolkits/CLIM/presentations)

Backend: none (`present-to-string`, `accept-from-string`, and the test
stream of `Tests/input-editing.lisp:6-19`).

Generators (`presentations/generators.lisp`): presentation type specifiers
as descriptors, with values that belong to them:

- leaves: `null`, `boolean`, `symbol`, `keyword`, `integer`, `rational`,
  `ratio`, `float`, `real` with optional low and high bounds (low ≤ high by
  construction), `character`, `string`, `pathname` (relative, portable
  characters only), `number`, `complex` (§23.8.1 to §23.8.4,
  presentation-types.tex:2001-2102);
- compound: `(member ...)`, `(member-sequence seq)`, `(member-alist alist)`,
  `(subset ...)`, `(completion ...)` over distinct printable keys
  (§23.8.5, presentation-types.tex:2116); `(sequence type)`,
  `(sequence-enumerated type...)` (§23.8.6); `(or ...)`, `(and ...)`
  (§23.8.7); `(token-or-type tokens type)`, `(null-or-type type)`,
  `(type-or-string type)` (§23.8.8); `expression`, `form` (§23.8.9);
- `gen-typed-value`: a pair of specifier and a value satisfying it, built
  together so no guard is needed.

Laws:

- Subtype lattice (§23.3.4, presentation-types.tex:742;
  `presentation-type-functions.lisp`): `presentation-subtypep` is reflexive
  and transitive; every generated type is a subtype of `t`; `nil` is a
  subtype of every type; the second value is true for every standard type
  pair; `(presentation-subtypep a b)` with both values true implies
  `(presentation-typep v b)` for every generated `v` of type `a`; for
  bounded numeric types the answer equals interval inclusion (extends
  `standard-presentations.lisp:190`); `(or a b)` is a supertype of `a` and
  `b`; `(and a b)` is a subtype of both.
- `presentation-typep` agrees with `typep` for types that are also Common
  Lisp types; `presentation-type-of` returns a type the object belongs to.
- Specifier functions (§23.3.4): `presentation-type-name`,
  `presentation-type-parameters` and `presentation-type-options` reassemble
  into a specifier that is `presentation-subtypep` both ways with the
  original; `expand-presentation-type-abbreviation` is idempotent.
- Round trip (§23.4, presentation-types.tex:928; §23.5,
  presentation-types.tex:1060): for every standard type and generated value,
  `(accept-from-string type (present-to-string value type :acceptably t))`
  returns a value equal to the original under the type's equality (`eql` for
  numbers and symbols, `equal` for strings, sequences and pathnames, `=` with
  printed precision for floats) and consumes the whole string; the returned
  type is a subtype of the requested type.
- Rejection: a string produced for a value outside the type (for example a
  number beyond a bound) signals `parse-error`, never another condition
  (§24.3, input-editing.tex:478).
- Translators (§23.7.3, presentation-types.tex:1838; §23.7.4,
  presentation-types.tex:1915): for generated small translator sets in a
  fresh command table, `find-presentation-translators from to table` returns
  exactly the translators with `from` a supertype of the presentation type
  and `to` a subtype match as the specification orders them; the result
  order respects priority, then specificity; `test-presentation-translator`
  is false whenever the tester returns false or the gesture does not match.

### 2.7 Input: editor, gestures, event queue (Toolkits/CLIM/system/internal-buffer.lisp, input-editor, extended-input/gestures.lisp, Silex/windowing/queues.lisp)

Backend: none.

Generators: editor op lists over
`(:insert char)`, `(:forward)`, `(:backward)`, `(:delete)`, `(:erase)`,
`(:bol)`, `(:eol)`, `(:bob)`, `(:eob)`, `(:next-line)`, `(:previous-line)`,
`(:kill-line)`, `(:set-position n)`, `(:insert-string s)`; characters from
a small alphabet plus newline. Gesture descriptors `(type key modifiers)`
over the standard keys and the five modifier bits. Queue op lists (below).

Reference models: the buffer model is a string and an index; the kill ring
is a list. The queue model is a list of event descriptors with the three
compression rules written from the comments in `queues.lisp:207-297`.

Laws:

- Buffer (§24.1, input-editing.tex:11; `internal-buffer.lisp:192-421`):
  after every op `internal-buffer-string` equals the model string and
  `cursor-linear-position` equals the model index; no op signals at buffer
  boundaries (the specification's suggested commands are no-ops or beeps
  there, §24.1.2, input-editing.tex:345); `(setf cursor-linear-position)`
  followed by `cursor-linear-position` returns the value for every position
  in 0..length.
- Kill and yank: `smooth-kill-line` followed by inserting the returned items
  at the same position restores the string.
- Slides: after `extend-buffer-slide`, `lcursor ≤ rcursor`, and
  `smooth-delete-input` removes exactly the model substring
  (`internal-buffer.lisp:173-185`, `380-385`).
- Editor commands through an input editing stream fed by
  `stream-append-gesture`: for op lists that end with an activation gesture,
  `read-line`-style `accept` of type `string` returns the model string
  (§24.1.1, input-editing.tex:215; §24.2, input-editing.tex:404).
- Rescan invariance (§24.1): `accept` of `(sequence integer)` returns the
  same value when the input is typed straight and when it is typed with
  generated errors corrected by erase commands.
- Gesture tables (§22.3, extended-input.tex:294): after
  `add-gesture-name name type spec`, an event built from `spec` matches
  `name`; an event differing in key or in any modifier bit does not, unless
  another spec of `name` matches it; `delete-gesture-name` removes all
  matches; `event-matches-gesture-name-p` agrees with
  `event-data-matches-gesture-p` on the event's data.
- Editor command table determinism (exhaustive, not random): no physical
  gesture in `*input-editor-commands*` matches two command gesture names,
  because `find-input-editor-command` returns the first hash-table hit
  (`editor.lisp:49-61`).
- Queue (§8.1.1, silica.tex:570; `queues.lisp`): for op lists over
  `(:append event)`, `(:prepend event)`, `(:read)`, `(:read-no-hang)`,
  `(:peek)`, `(:peek-if type)`, `(:listen)`, `(:drain)` on a `simple-queue`
  with a port that produces no events, and on a `concurrent-queue` used from
  one thread: results equal the model; FIFO order holds for non-compressible
  events; at most one plain motion event per sheet is queued; a
  configuration event for a top-level sheet precedes every repaint event;
  merged repaint regions have the membership of the union of the merged
  regions; no event is lost other than by the three compression rules.
- Timestamps: events created without a timestamp get strictly increasing
  timestamps (`Silex/windowing/events.lisp:65-71`).

### 2.8 Commands (Toolkits/CLIM/commands)

Backend: none for tables and parsing; Null for menu items that need a frame.

Generators: command table forests (names are fresh uninterned-style symbols
interned in a scratch package that is deleted after the trial), each with
commands, menu items, keystrokes and `:inherit-from` lists forming a DAG;
command definitions with 0 to 4 positional arguments and 0 to 3 keyword
arguments typed from the presentation generators of 2.6; command instances
with values of those types.

Laws:

- Tables (§27.2, commands.tex:162): `command-accessible-in-command-table-p`
  equals reachability in the model DAG; `map-over-command-table-commands`
  with `:inherited t` visits each accessible command once;
  `add-command-to-command-table` then `remove-command-from-command-table`
  restores every observable; the error classes `command-not-present`,
  `command-not-accessible`, `command-already-present` and
  `command-table-not-found` are signalled exactly when the model says so.
- Menus and keystrokes (§27.3, commands.tex:487; §27.4, commands.tex:671):
  `find-menu-item` and `find-keystroke-item` find what was added;
  `lookup-keystroke-item` searches inherited and submenu tables as the model
  does; removing an item removes exactly that item; `:after` positions give
  the model order.
- Parser and unparser round trip (§27.6, commands.tex:868; §27.6.1,
  commands.tex:1023): for a generated command, unparsing with
  `command-line-command-unparser` to a string and reading it back with
  `command-line-command-parser` over a test stream gives an `equal` command;
  the same through `(accept-from-string `(command :command-table ,table) ...)`
  and `present-to-string`; partial commands keep
  `*unsupplied-argument-marker*` in the unfilled positions.
- `command-name` and `command-arguments` invert the list form
  (§27.1, commands.tex:6).
- `command-enabled` after `(setf command-enabled)` reads back per frame
  (§28.3, frames.tex:427).

### 2.9 Sheets and events (Silex/windowing)

Backend: scripted test port derived from the Null port. Full design in
section 3.

### 2.10 Frames and layout (Toolkits/CLIM/panes, frames)

Backend: Null for space composition and frame state; Raster top-level sheet
where real text metrics matter.

Generators: pane trees as descriptors over `:hbox`, `:vbox`, `:table`,
`:grid`, `:spacing`, `:border`, `:outlined`, `:restraining`, `:bboard`,
`:hrack`, `:vrack`, `:scroller` and leaves `:leaf` with space options
`min ≤ preferred ≤ max` (each either an integer, `+fill+` for max, or
absent); depth at most 4; box contents may include integer gaps and
`+fill+`. Frame op lists over `:adopt`, `:enable`, `:disable`, `:shrink`,
`:disown`, `:resize w h`, `:change-space leaf options`, `:set-layout name`.

Reference model: a direct recursive computation of composed space
requirements written from §29.3.4 (panes.tex:468), and a frame state
machine from §28.5.2 (frames.tex:1035).

Laws:

- Composition (§29.3.4; `Toolkits/CLIM/panes/layout-protocol.lisp:217-225`,
  `composition.lisp`): for a horizontal box, minimum, preferred and maximum
  widths are the sums of the children's plus spacing, and heights are the
  maxima of minima, and so on per the specification; the result always
  satisfies `min ≤ preferred ≤ max`; `compose-space` is deterministic and
  cached results equal recomputed results after
  `change-space-requirements`.
- Allocation (§29.3.4): after `allocate-space pane w h`, children lie inside
  the pane's region and do not overlap along the major axis; each child's
  size is within its own minimum and maximum whenever the pane's size is
  within its own; the children's major sizes plus spacing sum to the pane's
  major size when some child can stretch.
- Resize idempotence: `layout-frame frame w h` twice gives the same sheet
  regions and transformations as once; a resize to (w,h) then back to the
  original size restores the original geometry.
- No layout cycles: a counter on `allocate-space` and `compose-space` stays
  under a bound proportional to the tree size for one `layout-frame`, and
  `change-space-requirements` inside `changing-space-requirements` triggers
  one layout (Documentation/Notes/layout-protocol.org).
- Frame states (§28.5.2; `frames.lisp:688-713`,
  `frame-managers.lisp:135-156`): `frame-state` follows the model for every
  op list; illegal transitions either follow the specification's stated
  behaviour or signal `error`, never another serious condition; after
  `disown-frame` the frame's panes are not grafted; `adopt-frame` after
  `disown-frame` yields a frame that lays out to the same geometry.
- `:scroller`: the viewport region is inside the scroller, and
  `scroll-extent` clamps to the stream's extent.

## 3. Stateful model for sheets and events

### 3.1 What the defect class is

The crash in the handoff is an unhandled `SIMPLE-ERROR "Sheet ... is not grafted."`
raised from `invoke-with-sheet-medium` (`Silex/windowing/output.lisp:33-47`)
inside the tracking loop, which calls `with-output-buffered` on the sheet of
every event it dequeues (`Toolkits/CLIM/extended-input/pointer-tracking.lisp:182-189`).
The class is: an event names a sheet; the sheet's graft state changes
between enqueue and dequeue; the consumer assumes the sheet is still
grafted. Facts read from source that make this reachable:

- Every pane is a `standard-sheet-input-mixin` and every pane of a frame
  shares the frame's queue (`Toolkits/CLIM/panes/construction.lisp:180-186`,
  `Toolkits/CLIM/frames/frame-managers.lisp:179-180`), so all events,
  including repaint and configuration events, are queued
  (`Silex/windowing/input.lisp:43-47`).
- Opening a submenu creates a new top-level sheet and grafts it; closing it
  disowns that sheet (`frame-managers.lisp:316-330`, `351-357`;
  `Toolkits/CLIM/gadgets/menu.lisp:297-321`).
- Nothing removes queued events for a sheet when it is degrafted; the only
  degraft hook on the queue clears the queue's port for the queue owner
  (`input.lisp:38-41`).
- The port keeps `pointer-sheet`, `port-pressed-sheet` and the focused sheet
  across a degraft; `synthesize-boundary-events` walks up from the old
  pointer sheet and dispatches exit events to every ancestor without a
  direct mirror (`Silex/windowing/ports.lisp:372-389`). A degrafted
  top-level sheet has lost its mirror (`sheets.lisp:712-713`), so it now
  qualifies and receives an exit event.

Two orderings produce a queued event for a degrafted menu sheet. Both are
hypotheses; neither was run.

- Ordering A (proposed for the recorded trace): the handler for "enter
  Second" grafts and maps the second menu; the window system answers with
  window events (repaint, configuration, map) for the new top-level sheet;
  with fast input those are appended behind an already queued "enter First"
  event, whose handler disowns the second menu; the loop then dequeues a
  window event whose sheet is the degrafted `MENU-UNMANAGED-TOP-LEVEL-SHEET-PANE`.
  This fits one cycle sufficing, the paced control passing, and the sheet
  class in the backtrace.
- Ordering B: a menu is disowned while the port's pointer sheet is still
  inside it; the next pointer event makes `synthesize-boundary-events`
  dispatch exit events to the degrafted sheets, as described above.

### 3.2 Test port (`sheets/test-port.lisp`)

A class `scripted-port` that subclasses `mcclim-null:null-port`, registered
under server path `(:scripted)`:

- Mirrors: `realize-mirror` returns a fresh mirror struct (id, sheet,
  geometry, enabled, alive); `destroy-mirror` marks it dead. A log records
  every mirror call in order.
- Pointer: `port-grab-pointer` and `port-ungrab-pointer` return true and log
  (the Null port only warns, `Silex/windowing/ports.lisp:555-576`, so
  tracking would run ungrabbed); `pointer-position` and
  `port-modifier-state` return settable slots (the Null port returns `nil`
  for the modifier state, `Backends/Null/port.lisp:83-84`);
  `port-keyboard-input-focus` is the basic-port slot, not the Null override.
- Events: no event thread. `process-next-event` pops the next entry from an
  environment script. An entry is either an event descriptor, which the
  port turns into an event and passes to `distribute-event` exactly as a
  backend would, or a thunk (for "window system reacts" steps). When the
  script is empty it throws to a tag established by the test, which ends a
  blocking read. All sheets and frames are created with
  `climi::*multiprocessing-p*` bound to `nil` so they get `simple-queue`s
  (`input.lisp:25-27`), whose `queue-read` calls `process-next-event` when
  empty (`Silex/windowing/queues.lisp:149-161`). The whole test is
  single-threaded and deterministic.
- Window-system echo: when enabled, `enable-mirror` and `set-mirror-geometry`
  append the events a real server would send (map, configuration, repaint
  for the mirror's sheet) to the end of the environment script. This is what
  makes ordering A reachable.
- Medium: `make-medium` returns a `null-medium` subclass that logs draw
  calls, so "drew on a dead sheet" is observable.

### 3.3 Model state (`sheets/model.lisp`)

- Sheets: id, kind (`:top` mirrored top-level, `:multi`, `:single`, `:leaf`,
  `:mirrored-child`), parent id, ordered children, enabled flag, region
  (integer rectangle), transformation (integer translation), counters for
  the six notifications.
- Derived: grafted (path to the graft), viewable (grafted and every
  ancestor enabled), native position.
- Port: pointer position, pointer sheet, pressed sheet, grab (`nil`, `t`, or
  a sheet id), focus sheet, set of live mirrors.
- Queues: per queue owner, the model queue of section 2.7.
- Entered set: the sheets that have received an enter without a matching
  exit.
- Level 2 only: frames with state, and open menus.

### 3.4 Operations (`sheets/ops.lisp`)

Indices are modulo the live count; every op is defined in every state.

- Structure: `(:make kind)`, `(:adopt parent child)`,
  `(:disown parent child errorp)`, `(:enable s)`, `(:disable s)`,
  `(:raise s)`, `(:bury s)`, `(:reorder parent permutation)`,
  `(:move s x y)`, `(:resize s w h)`, `(:move-and-resize s x y w h)`,
  `(:set-transformation s dx dy)`, `(:set-region s rect)`.
- Environment (appended to the port script): `(:motion x y)`,
  `(:press button)`, `(:release button)`, `(:enter top)`, `(:exit top)`,
  `(:key name modifiers)`, `(:configure top rect)`, `(:repaint top rect)`,
  `(:delete top)`, `(:focus top)`.
- Application: `(:read)` reads one event without hanging and handles it the
  way a consumer does (see 3.5 I8), `(:drain)`, `(:peek)`, `(:unread)`,
  `(:grab s multiple-window)`, `(:ungrab)`, `(:focus-sheet s)`,
  `(:set-cursor s cursor)`, `(:listen)`.
- Level 2 (frames): `(:adopt-frame f)`, `(:enable-frame f)`,
  `(:disable-frame f)`, `(:disown-frame f)`, `(:open-menu button)`,
  `(:menu-script moves...)`.

### 3.5 Invariants checked after every operation

- I1 Genealogy (§7.2.1, silica.tex:183; `sheets.lisp:79-139`, `494-612`):
  `sheet-parent`, `sheet-children` (order included) and `sheet-siblings`
  equal the model; no sheet appears twice in a child list;
  `sheet-ancestor-p` equals model reachability.
- I2 Errors (§7.2.1): `sheet-already-has-parent`, `sheet-is-not-child`,
  `sheet-is-ancestor`, `sheet-supports-only-one-child` and
  `sheet-ordering-underspecified` are signalled exactly when the model says
  the op is illegal, and the observable state is unchanged afterwards.
- I3 Grafting and mirrors (§9.3, silica.tex:1606; §9.4, silica.tex:1719;
  `sheets.lisp:702-713`, `grafts.lisp:28-33`): `sheet-grafted-p` equals the
  model; `port` is non-nil exactly for grafted sheets; a mirrored sheet has
  a direct mirror exactly while grafted; every realized mirror is destroyed
  exactly once; no mirror call names a dead mirror.
- I4 Notifications (§8.5, silica.tex:1414): `note-sheet-adopted`,
  `-disowned`, `-grafted`, `-degrafted`, `-enabled`, `-disabled` fire once per
  model transition and not otherwise, counted by `:after` methods on the
  test sheet classes.
- I5 Enabling (§7.2.1 `sheet-viewable-p`): `sheet-enabled-p` and
  `sheet-viewable-p` equal the model; `sheet-enabled-children` is the
  enabled subsequence.
- I6 Geometry (§7.3.1, silica.tex:326): `sheet-delta-transformation` to any
  ancestor equals the composed model translations;
  `map-sheet-position-to-parent` and `-to-child` are inverse;
  after `move-sheet s x y` the sheet's region mapped to the parent has its
  minimum corner at (x,y); `resize-sheet` and `move-and-resize-sheet` give
  the requested size; `child-containing-position` and
  `children-overlapping-region` equal brute force over the model, enabled
  children only, topmost first.
- I7 Event delivery (§8.1, silica.tex:531; §8.2, silica.tex:735;
  `ports.lisp:401-479`): every delivered pointer event's sheet coordinates
  equal its native coordinates mapped through the model; with no grab and no
  pressed sheet, a non-boundary pointer event is delivered to the innermost
  enabled unmirrored descendant containing the pointer; with a sheet grab
  every pointer event goes to the grabbing sheet; a release goes to the
  pressed sheet as well when it differs; per sheet, enter and exit events
  alternate starting with enter; after each event the entered set is the
  chain from the pointer sheet up to its mirrored ancestor; keyboard events
  go to the focus sheet when there is one.
- I8 Consumers tolerate every queue content: `(:read)` runs, for the event
  read, both `handle-event` and the tracking loop's preamble
  `(with-output-buffered (sheet) ...)` when the sheet class has a medium,
  inside a handler that turns any `serious-condition` into a failure. This
  is the invariant the menu crash violates.
- I9 Port hygiene: after any degraft, `pointer-sheet`, `port-pressed-sheet`,
  `port-grabbed-sheet`, the focused sheet and the keys of the port's cursor
  table name only grafted sheets. Violations are failures because they are
  the precondition of ordering B.
- I10 No event is delivered to a sheet that was degrafted at the time of
  `distribute-event`; no draw call reaches the medium of a degrafted sheet.
- I11 Queue reads never signal for a degrafted queue owner
  (`queues.lisp:152`, `171` call `process-next-event` on the queue's port,
  which is `nil` after degraft).

Level 1 properties use bare sheet classes assembled from the Silex mixins
(as `Silex/tests/common.lisp:29-40` does) and check I1 to I7, I9 to I11.
Level 2 properties use real frames and panes and check I8 to I10.

### 3.6 Finding the menu crash headless

It is possible without Xvfb, by construction of the test port. The property
`sheets.tracking.menu-crossing`:

- builds the 51-line probe frame's structure (two menus of one and two
  items, one application pane) on the scripted port with the frame manager
  for that port, window-system echo enabled;
- starts the menu exactly as a click does, by calling `handle-event` on the
  first menu button with a press event, inside a `catch` for the
  script-exhausted tag; this enters `%start-menu-bar` and the real
  `tracking-pointer` loop (`menu.lisp:79-112`, `287-289`);
- feeds a generated script of pointer positions chosen from the centres of
  the two headings, the three items, the application pane and a point
  outside the frame, each optionally followed by a "flush" marker. Between
  flush markers the port delivers all pending positions in one batch, which
  models input arriving faster than the application consumes it;
- passes when the loop ends by script exhaustion or normal return, and fails
  on any `serious-condition`.

The fixed script "First heading, first item, Second heading, second item,
First heading" with no flush markers is the handoff's `boundary.lisp` cycle
and is pinned as a regression regardless of what the random search finds.
Expected outcome on `c6dc3cef`: failure with the handoff's error text, by
ordering A. If the pinned script passes, the test port's echo model differs
from CLX in a way that matters; the worker then records the event sequence
from one Xvfb run of the handoff replay (class, sheet identity, order) and
adjusts the echo model to match, and reports the difference. The property
is in the defect class either way, and I8 and I9 at level 1 do not depend on
the echo model.

What the headless model cannot cover: real thread interleaving between the
CLX event process and the application process, CLX's own window-to-sheet
lookup for events that arrive after `destroy-window`, and server-side grab
semantics. Those stay with the Phase 0 Xvfb harness and the Phase 3 fuzz
job. The paced control (`menupaced.lisp`) remains the acceptance check for
the eventual fix.

## 4. Suspected defects noticed while reading (all unverified)

None of these was executed. Each is a reading of the code at `c6dc3cef`.
Confidence is my own estimate.

Windowing:

1. `Silex/windowing/queues.lisp:349-350`. `queue-listen` calls
   `(queue-listen-or-wait queue nil 0)`, whose parameters are
   `(queue timeout wait-function)`. The wait function is therefore `0`, and
   `maybe-funcall` applies it (`Silex/utilities/utilities.lisp:477-479`), so
   `event-listen` should signal a type error on any standard input sheet.
   The intended call is probably timeout 0. High.
2. `Silex/windowing/ports.lisp:372-389` with `sheets.lisp:712-713`. After a
   top-level sheet is degrafted its direct mirror is `nil`, so
   `should-synthesize-for-sheet-p` is true for it and exit events are
   dispatched to degrafted sheets when the port's pointer sheet is stale.
   Nothing resets `pointer-sheet`, `port-pressed-sheet` or the focused sheet
   on degraft. Medium; this is ordering B.
3. `Toolkits/CLIM/extended-input/pointer-tracking.lisp:188-189`. The loop
   requests buffered output on the sheet of every dequeued event without
   checking that the sheet is still grafted. Any stale event ends the
   application. High that the code does this; the exact event in the
   handoff trace is a hypothesis (ordering A).
4. `Silex/windowing/queues.lisp:152`, `171`, `181`, `305`, `313`, `322`.
   `simple-queue` reads call `process-next-event` on `(queue-port queue)`,
   which `input.lisp:38-41` sets to `nil` at degraft. Reading or peeking the
   queue of a degrafted queue owner would signal no-applicable-method.
   Medium.
5. `Silex/windowing/queues.lisp:239-246`. A `window-configuration-event`
   whose sheet is not a `top-level-sheet-mixin` is neither compressed nor
   queued: the `%queue-push-head` is inside the `when`. Mirrored child
   sheets would never see configuration events through a queue. Medium; may
   be intended.
6. `Silex/windowing/sheets.lisp:497-504` with `598`. Adopting a child by the
   parent it already has passes the `:before` check and pushes the child
   onto the children list a second time. §7.2.1 says a sheet that already
   has a parent signals `sheet-already-has-parent`. Medium.
7. `Silex/windowing/sheets.lisp:97-108`, `506-510`, `574-578`.
   `(sheet-disown-child p x :errorp nil)` where `x` is not a child of `p`
   still runs the primary and `:after` methods: `x`'s parent is set to `nil`
   even when `x` belongs to another parent, the disowned and degrafted
   notifications run for `x`, and a single-child `p` drops its real child.
   Medium.
8. `Silex/windowing/sheets.lisp:146-154`. `sheet-occluding-sheets` compares
   `sheet-region`s of siblings without applying their transformations,
   while `sheet-allocated-region` (`313-318`) transforms them. It also walks
   off the end of the list when the child is not in it. Medium.
9. `Silex/windowing/sheets.lisp:484-488`, `715-719`, `725-726`. Setting the
   pointer cursor, the enabled flag of a mirrored sheet, or the icon on an
   ungrafted sheet passes a `nil` port to port generic functions. Low to
   medium; depends on methods specialised on `t`.
10. `Silex/windowing/queues.lisp:68-77`. `check-schedule` moves at most one
    due entry per call, so several overdue timer events are released one per
    queue operation. Low; the file has a FIXME nearby.

Geometry:

11. `Silex/geometry/region-composition.lisp:72-75`. In the polyline union,
    when `a` ends where `b` starts the code builds
    `(append b-points (rest a-points))`, which joins the end of `b` to the
    second point of `a`; the two branches look exchanged. The polyline and
    line method at `87-90` does it the other way round. High.
12. `Silex/geometry/region-composition.lisp:317-330`. In line minus
    collinear line, `k1` is clamped only below and `k2` only above. When the
    subtrahend lies wholly beyond one end, the result extends past the
    minuend's end point. High.
13. `Silex/geometry/region-composition.lisp:47-60`. The union of a line with
    its own reversal takes the "end meets start" branch and returns the
    polyline A-B-B-A rather than the line, although `region-equal` treats
    the two lines as equal (`region-predicates.lisp:197-201`). Medium;
    `make-polyline` may clean duplicate points.
14. `Silex/geometry/region-predicates.lisp:210-211`, `220-221`. Ellipse and
    arc equality compares start and end angles with `eq`. Two ellipses built
    from equal double-float angles are different under `eq`, so
    `region-equal` is not reflexive across separately built equal arcs. The
    comparison of conjugate diameters is also representation-dependent.
    High for the `eq` part.
15. `Silex/geometry/region-predicates.lisp:57-71` against
    `region-composition.lisp:245-247`. Two rectangles that share only an
    edge or corner pass the bounding-box test and
    `region-intersects-region-p` returns true, while their
    `region-intersection` through rectangle sets is presumably
    `+nowhere+`. §3.1.1 defines the predicate by the intersection. Medium.
16. `Silex/geometry/transforms.lisp:367-375`, `200-221`.
    `rectilinear-transformation-p` requires exact zeros, and the clamping in
    `make-rotation-transformation*` is a no-op because `coordinate=` is exact
    (`coordinates.lisp:55-57`). A quarter turn built from `(/ pi 2)` has
    `mxx` about 6e-17, is not rectilinear by this test, and
    `transform-rectangle*` signals. §5.3.1 says rectilinear includes 90
    degree rotations; the code comment at `370` concedes it. High.
17. `Silex/geometry/transforms.lisp:652`. The
    `rectangle-transformation-error` is built with `(list x1 y2 x2 y2)`; the
    second element should be `y1`. High, cosmetic.
18. `Silex/geometry/transforms.lisp:569-570`. `transform-positions` returns
    the input sequence itself, list or vector, for the identity, and a fresh
    simple vector otherwise. Callers that mutate the result alias the input
    only for the identity. Low.
19. `Silex/geometry/regions.lisp:196-203`. `region-set-regions` and
    `map-over-region-set-regions` on a `standard-region-union` ignore
    `:normalize`; §3.1.2 requires `region-set-not-rectangular` for a
    non-rectangular set. Medium.

Drawing:

20. `Silex/drawing/graphics.lisp:269-286` with `medium.lisp:174-176`.
    `draw-design` of a region intersection, a region complement, a colour or
    `+everywhere+` calls `(bounding-rectangle (medium-clipping-region medium))`
    before the new clipping region is installed. On a medium whose clipping
    region is the default `+everywhere+` there is no bounding rectangle
    (no method found in `Silex/geometry`). Medium.
21. `Silex/drawing/graphics.lisp:256-260`. A `standard-region-union` is
    drawn member by member, so overlapping members are blended twice with a
    translucent ink. Medium.
22. `Backends/RasterImage/output-to-image.lisp:54`.
    `(change-space-requirements stream :width (or width 400) ...)` passes
    the keyword `:compute` as the width when the caller asked for computed
    size, since `:compute` is non-nil. Medium; the existing smoke test uses
    `:compute` and is reported to pass, so the keyword may be tolerated
    downstream.

Output records and input:

23. `Toolkits/CLIM/extended-output/output-record.lisp:828-847`. The tree
    record's `map-over-output-records-overlapping-region` offsets each
    child's rectangle by the x and y offsets but searches the R-tree with
    the unshifted bounding rectangle of the region, so children are missed
    when offsets are non-zero. The sequence record (`687-695`) shifts the
    region instead. High.
24. `output-record.lisp:768-780`. Deleting a record that is not a child of a
    tree record passes `nil` to `spatial-trees:search`, so the outcome is an
    internal error rather than the "not a child" error, and `errorp nil`
    does not suppress it. Medium.
25. `output-record.lisp:447-459`. The cycle check looks only at the
    immediate parent; adding a parentless ancestor two or more levels up as
    a child creates a cycle. Medium.
26. `output-record.lisp:590-610` against `506-531`. `tree-recompute-extent-aux`
    includes children with a null bounding rectangle, while
    `%tree-recompute-extent*` skips them; and the latter returns (0,0,0,0)
    when every child is empty, discarding the record's origin. The two
    from-scratch computations can disagree. Medium.
27. `Toolkits/CLIM/system/internal-buffer.lisp:374-378`. `smooth-kill-line`
    at the end of the last line calls `cluffer:join-line`, which signals
    `cluffer:end-of-buffer` there; whether the editor command handles it was
    not traced. Low.
28. `Toolkits/CLIM/input-editor/editor.lisp:49-61`. When an event matches
    two editor gesture names the command chosen depends on hash-table
    iteration order. Low; no overlapping pair was identified.

## 5. Wave-2 worker briefs

Common rules for every brief:

- Read PLAN.md, `Documentation/Fork/CONVENTIONS.md` and this file first.
- Edit only the files listed. Product code is never edited, including for
  the planted-defect check: mutants are runtime redefinitions registered in
  the worker's own `planted.lisp` with `define-planted-defect`.
- Use only the driver interface of section 1.7 and the rules of 1.6.
- A property that fails on unmodified code stays in the suite as
  `:known-failure`, with the shrunk descriptor pinned in `regressions.lisp`
  and listed in the report with file and line of the suspected cause. Check
  section 4 first; say whether each listed suspicion in your module was
  confirmed, refuted or not reached.
- Run through `agent-job --memory-max 4G --`, one job at a time. The report
  gives the command, the `PROPERTY-RUN` line, the FiveAM summary line and
  the planted-defect output, quick budget; plus one deep run if it fits in
  30 minutes, otherwise "deep not run".
- Done means: quick run green apart from listed known failures; every
  planted defect makes at least one property fail; replay of one failing
  planted run reproduces the same shrunk descriptor from the printed seed;
  report committed.

Order is bottom up. Dependencies name what must be merged first.

### 5.0 `prop-harness` (prerequisite for all)

- Owns: `mcclim.asd` (the two new systems only); `Tests/properties/package.lisp`,
  `harness.lisp`, `planted.lisp`, `generators/base.lisp`,
  `generators/geometry.lisp`, `generators/scene.lisp`, `support/raster.lisp`,
  `support/self-test.lisp`; creates every other file in the layout of 1.2
  as a stub; `Tests/robustness/package.lisp`;
  `Documentation/Fork/reports/prop-harness.md`.
- Task: implement sections 1.2 to 1.7; the generators of 2.1 and 2.2 with
  `realize` and a domain predicate each; `render-scene` returning a pattern,
  `pixel`, `images-equal`, `image-diff-count`; the dependency fetch of 1.1
  as documented shell steps in the report, not as a committed script that
  reaches the network.
- Self-test properties: each generator's values and shrinks satisfy its
  domain predicate; two runs with the same master seed generate identical
  descriptors for every trial; different trials differ; a property that
  times out, one that signals a non-error serious condition and one that
  exhausts the stack are each reported as failures with a seed.
- Planted-defect check: three deliberately false properties in
  `support/self-test.lisp` (an off-by-one in integer addition, "all lists are
  shorter than 5", a body that signals on the 37th trial) must fail, print
  the seed line, shrink to the minimal descriptor (documented in the test),
  and `replay` with the printed values must hit the same failure. Also one
  mutant through `define-planted-defect` on a function defined in the
  self-test file, to prove install and restore work, including restore
  after a failing run.
- Done: `(asdf:test-system "mcclim/properties")` loads all stubs and passes
  the self-tests in quick budget under 60 s; `(asdf:test-system "mcclim")`
  is unchanged in test count; report states the md5 check results of 1.1.

### 5.1 `prop-geometry` (needs 5.0)

- Owns: `Tests/properties/geometry/*`; `Documentation/Fork/reports/prop-geometry.md`.
- Task: the model and every law of 2.1.
- Planted defects: `compose-transformations` with its arguments exchanged;
  `region-contains-position-p` on `standard-rectangle` with one comparison
  made strict; `invert-transformation` returning the transpose;
  `bounding-rectangle*` of a polygon ignoring the last vertex;
  rectangle-set intersection returning the union.
- Done: common rule, plus a statement for suspicions 11 to 19.

### 5.2 `prop-drawing` (needs 5.0, 5.1)

- Owns: `Tests/properties/drawing/*`; `Documentation/Fork/reports/prop-drawing.md`.
- Task: the oracle and every law of 2.2 on Raster; the deep-only
  differential against SVG and PDF with tool detection.
- Planted defects: `medium-draw-rectangle*` on the render medium shifted by
  3 pixels; clipping region ignored in `invoke-with-clipping-region`;
  `with-drawing-options` not restoring the ink; painter's order reversed in
  `draw-scene` (a test-side mutant to show the order law has teeth).
- Done: common rule, plus suspicions 20 to 22, plus the list of rasterisers
  found.

### 5.3 `prop-records` (needs 5.0)

- Owns: `Tests/properties/records/*`; `Documentation/Fork/reports/prop-records.md`.
- Task: every law of 2.3.
- Planted defects: `recompute-extent-for-changed-child` never shrinking;
  tree-record `delete-output-record` not decrementing the count;
  `(setf output-record-position)` not moving children; replay skipping the
  last child; `map-over-output-records-containing-position` using strict
  comparisons.
- Done: common rule, plus suspicions 23 to 26.

### 5.4 `prop-redisplay` (needs 5.0)

- Owns: `Tests/properties/redisplay/*`; `Documentation/Fork/reports/prop-redisplay.md`.
- Task: every law of 2.4.
- Planted defects: cache-value test always true (never redraws); cache-value
  test always false (must be caught by the "cached branches are not re-run"
  count, not by image comparison); moved records not erased at the old
  position.
- Done: common rule.

### 5.5 `prop-formatting` (needs 5.0)

- Owns: `Tests/properties/formatting/*`; `Documentation/Fork/reports/prop-formatting.md`.
- Task: every law of 2.5.
- Planted defects: table column width taken from the first row only;
  `:x-spacing` ignored; graph generation separation halved; filling margin
  off by one word; `format-textual-list` dropping the conjunction.
- Done: common rule.

### 5.6 `prop-presentations` (needs 5.0)

- Owns: `Tests/properties/presentations/*`; `Documentation/Fork/reports/prop-presentations.md`.
- Task: every law of 2.6. The report lists every standard type of §23.8
  with "round trip covered", or the reason it is not.
- Planted defects: `presentation-subtypep` for `integer` ignoring the high
  bound; the `accept` method of `integer` reading with `*read-base*` 8; the
  `present` method of `sequence` using a different separator than `accept`;
  `presentation-typep` for `member` using `eq` on strings.
- Done: common rule.

### 5.7 `prop-input` (needs 5.0)

- Owns: `Tests/properties/input/*`; `Documentation/Fork/reports/prop-input.md`.
- Task: every law of 2.7.
- Planted defects: `smooth-backward-item` not crossing line boundaries;
  `(setf cursor-linear-position)` off by one after the first line;
  motion compression in `queue-append` ignoring the sheet;
  `queue-prepend` appending; a gesture match ignoring the shift bit.
- Done: common rule, plus suspicions 1, 4, 5, 10, 27, 28.

### 5.8 `prop-commands` (needs 5.0)

- Owns: `Tests/properties/commands/*`; `Documentation/Fork/reports/prop-commands.md`.
- Task: every law of 2.8. Argument types come from this worker's own
  `commands/generators.lisp`, limited to `integer`, `string`, `keyword`,
  `boolean` and `(member ...)`, so the brief does not depend on 5.6.
- Planted defects: inheritance lookup stopping at depth one; unparser
  omitting keyword argument names; `remove-command-from-command-table`
  leaving the menu item; keystroke lookup ignoring modifiers.
- Done: common rule.

### 5.9 `prop-sheets` (needs 5.0; highest priority after the harness)

- Owns: `Tests/properties/sheets/*`; `Documentation/Fork/reports/prop-sheets.md`.
- Task: section 3 in full: the scripted port, the model, level 1 and level
  2 properties, and `sheets.tracking.menu-crossing` with the pinned script.
- Planted defects: `sheet-disown-child` not clearing the child's parent;
  `note-sheet-degrafted` not run for grandchildren; `(setf sheet-enabled-p)`
  skipping the notification; `distribute-event` delivering to a disabled
  child; exit events synthesised outermost first.
- Additional done condition: the report states whether the pinned
  menu-crossing script fails headless on unmodified code, with the
  condition text, and whether the failure is by ordering A, ordering B or
  another path, with the dequeued event's class and sheet. If it does not
  fail, the report contains the event sequence captured from one Xvfb run of
  the handoff replay and the difference from the echo model. Also
  suspicions 2, 3, 6 to 9.
- Coordination: the Phase 1 worker fixing the menu crash should take the
  pinned script as its failing-first test once this brief is merged.

### 5.10 `prop-layout` (needs 5.0)

- Owns: `Tests/properties/layout/*`; `Documentation/Fork/reports/prop-layout.md`.
- Task: every law of 2.10 on Null and Raster.
- Planted defects: horizontal box summing heights; spacing counted once
  less; `allocate-space` ignoring a child's maximum; `enable-frame` leaving
  the state `:disabled`; cached `compose-space` not invalidated by
  `change-space-requirements`.
- Done: common rule.

## 6. Phase 3 briefs (after wave 2; need 5.0 and 5.9 merged)

Phase 3 runs in `mcclim/robustness`. The first brief needs the Phase 0
Xvfb harness and is blocked until it exists.

### 6.1 `robust-fuzz` (needs Phase 0 GUI harness)

- Owns: `Tests/robustness/fuzz.lisp`; `Tests/gui/fuzz/` (replay scripts it
  generates); `Documentation/Fork/reports/robust-fuzz.md`.
- Task: for every frame class in `Examples/` and the demos in
  `Examples/demodemo.lisp`, launch under a private Xvfb through the Phase 0
  driver, and send a seeded random sequence of XTest pointer moves, button
  presses and releases, key presses from a fixed key set, window resizes and
  exposures. Input positions are biased toward pane boundaries, menu
  headings and items (taken from a first screenshot-free query of sheet
  geometry printed by the child at startup). Burst lengths with no delay are
  part of the script, since pacing hides the menu crash.
- Oracle: child exit status and `app.log`; any unhandled condition, debugger
  entry or exit other than by the driver is a defect. Each failing seed is
  minimised by delta-debugging the input script and saved under
  `Tests/gui/replays/fuzz-<example>-<seed>/` in the driver's format.
- Budgets: quick 20 sequences of 200 inputs for five named examples; deep
  200 sequences of 2,000 inputs for all examples.
- Planted-defect check: on the unfixed tree the menu probe frame must be
  found crashing within the quick budget; after the Phase 1 fix lands, a
  planted `(error "planted")` in one example's command (through a loaded
  patch file, not a source edit) must be found.
- Done: every example listed with sequences run, failures found and replay
  paths; M3 needs zero unhandled conditions here.

### 6.2 `robust-faults` (headless, scripted port)

- Owns: `Tests/robustness/faults.lisp`; `Documentation/Fork/reports/robust-faults.md`.
- Task, three fault families as properties over the level 2 model of
  section 3:
  - display disconnect: the scripted port signals a port error from
    `process-next-event`, from a medium draw call, or from
    `set-mirror-geometry` at a generated step; the frame's top level must
    end with a defined condition or restart, the port must be removable
    with `destroy-port`, and a new frame on a new port must run;
  - sheet destroyed mid-event: a generated op disowns or degrafts the event's
    sheet, an ancestor, or the frame inside a handler; I8 to I10 must hold;
  - error inside a display function or a command body: the default frame top
    level must offer its restarts, and after invoking the "return to command
    loop" restart the frame must accept the next command; output recording
    state (`stream-recording-p`, `stream-drawing-p`, current output record)
    must equal its state before the failing call.
- Planted-defect check: remove one `unwind-protect` cleanup by redefinition
  (the grab release in `invoke-with-pointer-grabbed`,
  `Silex/windowing/ports.lisp:578-591`) and require the "grab released after
  error" property to fail.
- Done: common rule of section 5.

### 6.3 `robust-threads`

- Owns: `Tests/robustness/threads.lisp`; `Documentation/Fork/reports/robust-threads.md`.
- Task: stress with real threads. Generation stays on the test thread
  (1.6 item 11); threads execute pre-generated op lists.
  - `concurrent-queue`: N producers and M consumers over generated event
    lists; every non-compressible event is consumed exactly once; per
    producer order is preserved; no reader blocks after producers finish and
    a sentinel is sent (`Silex/windowing/queues.lisp:356-473`).
  - port lock: threads interleave adopt, disown, enable and event injection
    on the scripted port with `with-port-locked`; after joining, I1, I3 and
    I9 hold.
  - frame isolation: a frame whose command signals in its own thread does
    not stop a second frame on the same port from processing a scripted
    command.
  - schedule: `schedule-event` from several threads delivers every timer
    event once.
- Each property runs under `sb-ext:with-timeout`; a timeout is reported as a
  suspected deadlock with thread backtraces. Failures here do not replay
  deterministically; the report must say so and give the hit rate over 100
  runs of the failing seed.
- Planted-defect check: `queue-append` on `concurrent-queue` without taking
  the lock must produce a lost or duplicated event within the deep budget.
- Done: common rule; quick budget under 2 minutes.

### 6.4 `robust-markers`

- Owns: `Documentation/Fork/reports/robust-markers.md` and a Cartulary
  cluster for the ledger; no code.
- Task: list the 25 "not implemented" sites and the 353 `FIXME`/`TODO`/`XXX`
  markers with file, line and text; classify each as fix (with the property
  or test that would cover it), ticket, or delete; cross-reference section 4
  and the known failures from wave 2. Known starting points:
  `Silex/windowing/repaint.lisp:102-113` (`queue-repaint` signals "Not
  implemented yet!" for `standard-repainting-mixin`), the three markers in
  `redisplay.lisp:209-291`, `queues.lisp:125`.
- Done: every marker has a disposition; the fix list is ordered by which
  wave-2 property already exercises the site.

## 7. Open points for the lead

- The handoff Quicklisp home lacks FiveAM as well as check-it, so
  `mcclim/test` cannot currently be run from that environment either.
- PLAN.md says the 144 existing tests are "all example-based, none
  property-based". There are 21 uses of FiveAM's `for-all` (17 in
  `Tests/geometry/algebra.lisp`, plus `line-breaks.random`,
  `normalize-margin-spec.validation`, `validate-parse-space` and
  `number-subtypep.random`); they are random but not replayable.
- PLAN.md lists CLX-fb in the drawing comparison. CLX-fb needs an X server,
  so it cannot be in the headless system; this plan places it with the
  Phase 0 GUI job. PDF and SVG comparison needs `gs` and `rsvg-convert` in
  the flake.
- Bidirectional text cases are specified here only at the level of
  generators and the layout laws they feed; the notes in
  `Documentation/Notes/multi-directional-text.org` were not read in detail.
