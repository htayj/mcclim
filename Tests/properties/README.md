# Property suites

Property tests for McCLIM, in the ASDF system `mcclim/properties`. FiveAM runs
and reports them, check-it generates and shrinks, and `harness.lisp` owns
seeds, sizes, replay and error trapping. The design is in
`Documentation/Fork/plans/properties.md`, section 1.

## Running

    nix develop -c scripts/properties                       # quick budget
    nix develop -c scripts/properties --deep
    nix develop -c scripts/properties --suite geometry      # one module
    nix develop -c scripts/properties --seed 42
    nix develop -c scripts/properties --planted --suite geometry
    nix develop -c scripts/properties --replay NAME:SEED:TRIAL:SIZE
    nix develop -c scripts/properties --replay NAME:SEED:TRIAL:SIZE --defect DEFECT

Prefix these with `agent-job --memory-max 4G --` locally. The script recompiles
this system on every run and exits nonzero on any warning in it, on a failure,
and on a replay that still fails. Do not run it twice at once in one checkout:
the second build replaces files the first may be loading.

`(asdf:test-system "mcclim/properties")` also works. It prints failures but, like
`mcclim/test`, does not signal.

Do not load this system and `mcclim/test` into one image: both watch the Null medium with
methods of the same signature, so the one that is loaded last blinds the tests of the other.

| Variable                                           | Same as                |
|----------------------------------------------------|------------------------|
| `MCCLIM_PROPERTY_BUDGET=quick` or `deep`           | `--deep`               |
| `MCCLIM_PROPERTY_SEED`, `_SUITE`, `_REPLAY`, `_DEFECT` | the option of that name |
| `MCCLIM_PROPERTY_PLANTED=1`                        | `--planted`            |

## Writing a property

    (defproperty geometry.transform.inverse-undoes
        ((transformation (gen-invertible-transformation))
         (point (gen-point :coordinate #'gen-rational-coordinate)))
        (:suite :mcclim.properties.geometry)
      (let ((transformation (realize transformation)))
        (multiple-value-bind (x y) (point-position (realize point))
          (classify (if (zerop x) :on-axis :off-axis))
          (multiple-value-bind (tx ty) (transform-position transformation x y)
            (multiple-value-bind (ux uy) (untransform-position transformation tx ty)
              (holds (= x ux) "x at ~S" (list tx ty))
              (holds (= y uy)))))))

`(defproperty name ((variable generator)...) (options...) body...)`

- `:suite` is required. It is one of `:mcclim.properties.` followed by
  `geometry`, `drawing`, `records`, `redisplay`, `formatting`, `presentations`,
  `input`, `commands`, `sheets`, `layout`, `robust`, `threads`. The suite `backend`
  has a macro of its own; see The backend suite.
  `NIL` registers the property without a test.
- `:cost` is `:light` (default), `:stateful` or `:heavy`; see Budgets.
- `:max-size` lowers the largest size. Nothing raises the time cap.
- `:known-failure "symptom"` marks a product defect; see below.
- `:skip-when form` is evaluated when the test runs. If it returns a string, the
  property reports as skipped with that reason, for example
  `(unless (deep-budget-p) "deep budget only")`.

Generators in one property cannot refer to each other. Use `chain` or `map`.

The body gets descriptors, not CLIM objects. It passes if it returns normally
and no `holds` failed. Any other `serious-condition`, stack exhaustion and
timeouts included, is a failure.

- `(holds form [control arguments...])` fails if `form` is false. If `form` is
  an ordinary function call, the report shows the values of its arguments. A
  failure counts even if the body handles the condition. In another thread,
  `holds` only signals, so pass results back to the test thread.
- `(discard)` rejects the trial. More than 5 discards per accepted trial fail
  the property as "generator too narrow".
- `(classify key)` counts trials by key. Deep runs print a `PROPERTY-CLASSES`
  line, and `check-property` returns the counts in any budget.

`*random-state*` is the same for every call of the body with one trial, so a
body may use `random` and still replay.

## Failures and replay

    PROPERTY-FAILED geometry.left-edge seed=3 trial=0 size=2
      generated: (:rect -1 2 3 1)
      shrunk:    (:rect 0 0 1 1)
      condition: PROPERTY-VIOLATION: ...
      replay:    (clim-properties:replay 'clim-properties::geometry.left-edge :seed 3 :trial 0 :size 2)
      pin:       (define-regression geometry.left-edge.pin-1 geometry.left-edge (:rect 0 0 1 1))

A trial depends only on the seed, the property's name, the trial number and the
size, never on earlier trials or on the budget. Renaming a property therefore
changes its trials. `replay` prints the same report, then calls the body on the
shrunk descriptors with no handlers, so the original condition reaches the
debugger. It returns `:passed` or `:discarded` if the trial does not fail.

Shrinking accepts only failures of the same kind: the same `holds` form or the
same condition type. It stops after 2,000 calls of the body or 10 seconds of CPU
time and says so. Timeouts are not shrunk.

Paste the `pin` line into the module's `regressions.lisp`. The descriptors are
literals, one for each generator of the property:

    (define-regression name property descriptor...)

### Known failures

A property that fails because of a product defect stays in the suite with
`:known-failure "symptom"` and a pinned descriptor. While any of its pinned
descriptors fails, it reports as expected and its random trials do not run. Once
the defect is fixed, the property and its pins fail with "Unexpected success"
until `:known-failure` is removed. Always pin one: without a pin, a rare failure
that the random trials miss looks like an unexpected success.

## Planted defects

    (define-planted-defect geometry.compose-swapped
        (:suite :mcclim.properties.geometry :function compose-transformations)
      (lambda (a b) (call-original b a)))

    (define-planted-defect geometry.strict-rectangle
        (:suite :mcclim.properties.geometry
         :method (region-contains-position-p (standard-rectangle t t)))
      (lambda (region x y)
        (and (call-original region x y) (/= x (rectangle-min-x region)))))

`:function` takes a name as for `fdefinition`, so `(setf name)` works, and
replaces a whole generic function if that is what the name denotes. `:method`
takes `(name qualifier... (specializer...))` with one specializer for each
required argument, `t` included, and `(eql form)` where needed.

Every defect needs a pinned case that catches it. Random trials alone may miss a
defect on some seeds, but a pin catches it on all of them.

`--planted` installs each defect in turn. It runs the pinned cases of the module
until one fails, then the random trials of one seed. Pins and properties that
already fail without a defect are left out: a `PLANTED-SKIPPED` line names each such
property with its known failure, or says that it `fails without a planted defect` and
prints the failure, which is then a fault without an entry. For each defect it prints:

| Line | Meaning | Exit |
|---|---|---|
| `PLANTED-CAUGHT` | a law fails for a pinned case | zero |
| `PLANTED-CAUGHT-BY-ERROR` | no law fails, but a pinned case ends with an error; read the stand-in and see that the error is the doing of the defect | zero |
| `PLANTED-UNPINNED` | only random trials fail; paste the `pin` line it prints into `regressions.lisp` | nonzero |
| `PLANTED-SURVIVED` | nothing fails | nonzero |
| `PLANTED-STALE` | the stand-in does not take the arguments of what it replaces, or calls the original with wrong ones, or a pinned case ends with an error about arguments or a declared type of values; it catches nothing | nonzero |
| `PLANTED-MISSED` | the random trials of this seed pass; the pin decides the result | |

It also exits nonzero if there are no defects. A pinned case that only times out
does not count. Two things to check in its output:

- The condition should be the law failing, or an error that the library signals because
  of the defect. Return as many values as the original, and of the same types: a second
  value may become an argument of the caller.
- A defect may survive because the original is inlined or called directly from
  its own file, not because the law is weak.

`(with-planted-defect (name) body...)` installs one defect at the REPL.

## The backend suite

`backend/` checks any backend against the contract in
`Documentation/Fork/backend-contract.md`. No property in it names a backend.

    nix develop -c scripts/properties --suite backend
    nix develop -c scripts/properties --suite backend.null
    MCCLIM_BACKEND=null nix develop -c scripts/properties --suite backend
    nix develop -c scripts/conformance clx clx-fb sdl2      # each on a private Xvfb

Without `MCCLIM_BACKEND` every subject that needs no display runs. The run ends with a
line `BACKEND-SUBJECT name run=N known-failures=N skipped=N` for each subject.

    (define-backend-subject :null
      :server-path '(:null)
      :lacks '(:grab :title ...)
      :known-failures '((backend.graft.screen-is-one "symptom" :horizontal)))

    (define-backend-property backend.port.timeout
        ((milliseconds (gen-integer-in 0 40)))
        (:needs (:port :single-process) :cost :heavy)
      (with-backend-reader (port) ...))

- `:lacks` takes the capabilities of `*backend-capabilities*`. All that is not listed is
  claimed. `:port`, `:graft`, `:medium` and `:text-metrics` cannot be lacking, and a
  subject with `:mirrors` lacks exactly one of `:geometry-is-final` and
  `:geometry-events`.
- `backend.port.timeout` becomes one property for each subject,
  `backend.null.port.timeout`. Use that name with `--replay`.
- `:needs` skips the property on a subject that lacks one of the capabilities, and says so.
- `:refuses :grab` runs the property only on subjects that lack `:grab`: it checks how the
  lack is answered. The function returns `nil`, changes nothing and does not warn.
- `:known-failures` belongs to the subject and pins one case. The other pins of that
  property do not run on that subject until the entry is removed.
- `:skips '((property "reason"))` is for a defect that does not show every time. The
  property is skipped with that reason, and the run counts it.
- `define-backend-regression` pins a case on every subject that runs the property.
- Plant a defect for one subject, with `:suite :mcclim.properties.backend.scripted`.
- A property of a single backend, made with `defproperty`, goes into `:mcclim.properties.backend`. The
  suite of a subject is there only if `MCCLIM_BACKEND` chooses it.

A backend outside this system defines its subject after loading `mcclim/properties`; the
properties that exist already are made for it then.

## Generators and descriptors

A descriptor is a number, string, keyword or a list that starts with a keyword.
It must print and read back. `realize` builds the object and
`valid-descriptor-p` checks the domain.

    (define-descriptor :rect (x y width height)
      :valid (and (coordinates-p x y width height) (>= width 0) (>= height 0))
      :realize (make-rectangle* x y (+ x width) (+ y height)))

    (define-generator gen-rectangle (&key (coordinate #'gen-coordinate))
        #'proper-rectangle-p
      (tuple :rect (funcall coordinate) (funcall coordinate) (gen-extent) (gen-extent)))

`(define-generator name lambda-list domain body...)` defines a function that
returns a new generator. It must accept a call without arguments. `domain` is a
predicate; `self-test.generators-stay-in-domain` checks it on 1,000 values and
everything they shrink to, for every generator defined this way in any module.

Provided generators; `:coordinate` takes a function that returns a generator:

- Numbers: `gen-natural`, `gen-integer-in low high`, `gen-rational`,
  `gen-nonzero-rational`, `gen-float`, `gen-boolean`, `gen-member value...`
- Text: `gen-ascii-string`, `gen-unicode-string`, `gen-bidi-string`,
  `gen-string-of characters &key max-length`
- Geometry: `gen-coordinate`, `gen-rational-coordinate`, `gen-float-coordinate`,
  `gen-point`, `gen-rectangle`, `gen-degenerate-rectangle`, `gen-line`,
  `gen-polygon`, `gen-convex-polygon`, `gen-simple-polygon`, `gen-polyline`,
  `gen-ellipse`, `gen-rectangle-set`
- Region expressions, `:depth` at most 4: `gen-region-expr`, `gen-area-expr`,
  `gen-path-expr`
- Transformations: `gen-transformation`, `gen-translation`, `gen-scaling`,
  `gen-rectilinear-transformation`, `gen-invertible-transformation`,
  `gen-singular-transformation`, `gen-reflection`, `gen-rotation`
- Scenes: `gen-ink`, `gen-translucent-ink`, `gen-line-style`, `gen-text-style`,
  `gen-draw-op`, `gen-scene`

| Descriptor | Arguments |
|---|---|
| `:point` | `x y` |
| `:rect` | `x y width height` |
| `:line` | `x1 y1 x2 y2` |
| `:polygon` | `(x y)...` |
| `:polyline` | `closed (x y)...` |
| `:ellipse` | `cx cy r1dx r1dy r2dx r2dy start end`, angles both `nil` or both given |
| `:rectangle-set` | `rect...`, their union |
| `:union`, `:intersection`, `:difference` | `a b` |
| `:transform` | `transformation region` |
| `:tr` | `mxx mxy myx myy tx ty` |
| `:rotation` | `angle` |
| `:rgb`, `:translucent` | `red green blue`; `rgb opacity` |
| `:line-style` | `thickness cap joint dashes`, `dashes` a contrasting pattern's index or `nil` |
| `:text-style` | `family face size` |
| `:draw-rectangle`, `:draw-polygon`, `:draw-ellipse` | `shape filled ink line-style` |
| `:draw-line`, `:draw-point` | `shape ink line-style` |
| `:draw-text` | `string x y ink text-style` |
| `:scene` | `operations transformation clipping-region`, the last two may be `nil` |

Raster support: `(with-raster-image (stream &key width height) body...)` and
`(render-scene scene &key width height)` return an image, 64 by 64 by default.
`(pixel image x y)` and `(ink-pixel ink)` return `#xAARRGGBB` integers. Compare
with `images-equal` and `image-diff-count a b &key tolerance`. `draw-scene` and
`draw-op` draw on any stream.

## Rules for generator expressions

These follow from check-it's source; the plan's section 1.6 has the details.

- Do not give `integer` bounds and do not use `real`, `string`, `struct` or
  `character`. Use `gen-integer-in` and the generators above.
- `(integer)` and `gen-natural` grow with the trial's size. `gen-integer-in` and
  `gen-member` do not.
- A constant inside `tuple`, `or` or `list` must be a keyword or a symbol,
  because check-it shrinks constant numbers and lists. Build others with `map`,
  or write `(gen-member 1)`.
- Use `(frequency (weight generator)...)` for weighted choice. `or` needs at
  least two alternatives.
- In `list`, use `:min-length` of at most 2 and only at the first two nesting
  levels. For longer minimums, combine fixed elements and a `list` with `map`,
  as `gen-polygon` does.
- Use `guard` only for predicates that most values satisfy.
- In `(chain ((n generator)) body)`, the body returns a generator. Values bound
  by `chain` do not shrink.
- In a recursive generator, wrap the recursive call as `(chain () (gen-...))`,
  or it builds the whole tree before drawing.

For stateful properties, generate a list of operations and make every subset of
it valid, for example by taking indices modulo the number of live objects.

## The library stays as it is

The package `clim-properties` uses the packages of the library, so a helper with the name of
an exported symbol replaces the definition of the library for the whole run. The build
compares the library before and after it loads the files of the tests, and fails with the
names of what was replaced: functions, macros, methods with the same specializers, classes,
types and variables. New methods are allowed. To replace something for a single check, use
`with-planted-defect` or bind it while the check runs.

## Budgets

|       | trials light / stateful / heavy | size     | list length, stateful | CPU cap per property |
|-------|---------------------------------|----------|-----------------------|----------------------|
| quick | 100 / 50 / 25                   | 2 to 30  | up to 40              | 10 s                 |
| deep  | 5,000 / 2,500 / 1,250           | 2 to 100 | up to 300             | 10 min               |

The cap counts CPU time of the test thread, so waiting for a processor on a busy
machine does not use it up. It limits a single trial to what the earlier trials
left over, but never to less than 2 s (`*minimum-seconds*`), also while
shrinking. A trial that uses no CPU time, for example in a deadlock, is stopped
after 300 s elapsed (`*wall-seconds*`). Either limit signals
`time-limit-exceeded`, a subtype of `sb-ext:timeout`, and its report gives both
times. `(with-time-limit (seconds) body...)` sets a CPU limit inside a body; it
has no minimum. CPU time of other threads that a body starts is not counted.

Lists have at most 20 elements in light and heavy properties, and less when
nested. Render at 64 by 64 or smaller unless the property is about size.

## Files and names

Each module worker edits only its own directory. All files are listed in
`mcclim.asd` already. Everything lives in the package `clim-properties`, so
start every name you define with your module's name, such as `records-model` or
`gen-records-operation`: two modules that define the same name silently replace
each other's definition. The package uses `clim-lisp`, `clim` and `clime`. It
shadows `replay`, so write `clim:replay` for the output record function. Write
`5am:` before FiveAM names.

`mcclim/robustness` in `Tests/robustness` uses the same driver, with suites
under `:mcclim.robustness`. Its test operation is
`(asdf:test-system "mcclim/robustness")`; `scripts/properties` does not load it.
