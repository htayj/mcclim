# Clozure CL beside SBCL?

**Keep SBCL as the supported Lisp. Use CCL as a second compiler for finding
bugs, not as a replacement or a supported GUI runtime yet.** A separate
`nix develop .#ccl` shell on x86-64 Linux is enough to check geometry and
macros. It does not port McCLIM. The ordinary shell, SBCL tests and speed
requirements need not change.

A trial port loaded McCLIM, ran 49 Silex checks and opened both CLX and SDL2
windows. The CLX window matched SBCL pixel for pixel. Yet subtracting a
polygon from itself could leave a union of two empty regions. CCL also
exposed an argument forwarding bug that affects SBCL. Both fixes stand on
their own. Neither needs an implementation conditional.

**Do not merge the trial port.** Its single lock for writers, private CCL
operations, weaker table iteration and debugger changes are not suitable for
release. Even with frame multiprocessing off, its median times were 2.7 to
4.0 times SBCL's on three display actions. There is no evidence yet that CCL
can meet the shutdown, interrupt and shared-state guarantees under load.

## What it would cost

* **Once:** the experiment changed 16 product files, +147/−53 lines, of
  which 100 added lines were the two runtime files. This buys a load and a
  demonstration, not support. Budget separately for the writer and publication
  protocol, bounded driver shutdown, saved images, presentation classes and
  the test harness. There are more SBCL-dependent files in the tests alone
  than in the entire trial patch.
* **Per change:** keep one ASDF selection per Lisp, not reader conditionals
  at every call. Keep the SBCL implementations and all their tests. Add a
  CCL job for portable code first. A fresh `mcclim` load in the trial took
  27.646 seconds (0.46 runner minutes) on the measurement machine, before
  any tests. That is a scale for a job that loads the whole application,
  not a CI timing or a minimum for a geometry job. No full CCL CI time is
  known. Budget an additional run of each supported suite, and two backend
  runs for GUI changes. Do not extrapolate display timings to compilation,
  tests or waits.
* **Before promising support:** require the same assertions, deadlines,
  failure injection and replays on both Lisps. Measure cold and warm CI
  separately, and compare SBCL against unmodified SBCL before accepting any
  runtime abstraction. The measurements below compare Lisps, not the cost of
  changing SBCL. If nobody can maintain that second set of checks, stop at
  the compiler and the portable fixes.

The starting inventory at `b0507f62` counted lines mentioning `SB-*`, not
necessarily executed calls. Subtracting the files cleared by the trial gives
this estimate outside the runtime files. It is not a fresh whole-tree audit.

| Area | Starting lines / files | Trial work left |
|---|---:|---|
| Silex | 22 / 6 | 8 / 3, including conditional warning control |
| Toolkits | 23 / 13 | 14 / 10 |
| Backends | 18 / 6 | 0 / 0 by this measure, **not** semantic parity |
| Extensions, Libraries | 4 and 1 lines | unchanged |
| Applications | 39 / 10 | unchanged |
| Tests | 392 / 75 | only process helpers and part of speed measurement adapted |
| scripts | 85 / 9 | unchanged |

The trial removed references in three Silex, three toolkit and six backend
files. That leaves an estimated 13 Silex and toolkit files outside the
runtime pair, plus optional systems and applications. Keyword arguments such
as `:synchronized`, file suffixes and assumptions about expansion and
identity are invisible to that count.

## Two independent fixes

### An empty region in one file was not the empty region in another

For `(make-polygon* '(196 184 175 170 130 235 229 121 104 58))`, call the
result `p`. On CCL, `(region-equal p p)` was false. Both exclusive-or and
`(region-difference p p)` returned a `STANDARD-REGION-UNION` instead of a
`NOWHERE-REGION`. This was not floating-point error. The two Lisps produced
the same sweep bands, exact fractions, chains and two degenerate polygons.
Stable sorting and reversing ties before stable sorting each left 71 of 128
generated polygons failing self-equality on CCL, zero on SBCL.

`Silex/geometry/regions.lisp` supplied a `make-load-form` that created a
region, defined the constant and returned the freshly created object. The
constant definition could keep the old value. The two parts of the CCL union
were each `region-equal` to `+nowhere+`, neither `eq` to it. The `delete`
in `region-utilities.lisp` uses `eql`. It kept both. The load forms now
retrieve the values of `+nowhere+` and `+everywhere+` by name. No change to
sorting, tolerances, equality or the hot path.

* FiveAM `regions.unbounded-literals` checks both creation forms and the
  polygon. Before: SBCL 2/4, CCL 0/4. After (`8079c0514` on `55f1fcc1a`):
  4/4 on both; `:mcclim.algebra` 19/19 on each, no skips. The SBCL failures
  before the fix were the two load forms, not the sweep.
* A separate compiled file contained read-time literals for both regions,
  red and ghost white. Identity checks passed on both Lisps and again when
  loading that file into a restarted SBCL core, with the four checks above.
  Ordinary references to `+identity-transformation+` also agreed with the
  symbol value. No broader colour or application-image claim.
* `Tools/ccl-trial/differences.lisp` used two fixed and 128 generated integer
  polygons (state 3791), with two fixed rectangles. In order: self-equality,
  complement, distributivity, idempotence, absorption, double complement and
  inclusion. Before: SBCL 130/130 cases all true, CCL 45/130; CCL failure
  counts by predicate `71 71 0 77 78 71 39`. After: CCL 130/130 all true
  loading just `silex/geometry`. These seven probes are not the seven
  failing randomized FiveAM checks below.

### A missing argument became an explicit NIL

The long `defsetf` generated in `Silex/system/setf-star.lisp` decided
whether an argument was present by testing a supplied-p variable **during
expansion**. A reduced example with an optional and a keyword argument
printed `NIL NIL` then `T T` on SBCL, but temporary names in both expansions
on CCL. Evaluated in the generated code, the value/flag pairs agreed on both:
`(NIL NIL NIL NIL)` when omitted and `(NIL T NIL T)` for explicit NILs.
The old expansion also discarded rest arguments on both Lisps.

`26beb2df3` uses `define-setf-expander` to evaluate the object and actual
arguments once in order before the new values, then forward exactly those
arguments. The method supplies defaults. `:mcclim.setf-star` with the new
rest and evaluation-order regression went from 11/12 on SBCL and 6/11 on
CCL to 12/12 on each, zero skips. An error can end a test before all its
checks. See [DEFSETF](https://www.lispworks.com/documentation/HyperSpec/Body/m_defset.htm)
and [its lambda list](https://www.lispworks.com/documentation/HyperSpec/Body/03_dg.htm).

## Getting as far as a window

The shell change is `4ebb4f7ca`. It follows the pinned SBCL package closure
for Lisp **sources**, including patches and generated Unicode data, and
supplies native libraries. ASDF builds CCL files, not SBCL binaries. From
the checkout root, a small check that does not need the trial is:

```sh
nix develop .#ccl -c ccl -n -b -e '(require :asdf)' \
  -e '(asdf:load-system "silex/geometry")' -e '(ccl:quit)'
```

The first unadapted `silex` load stopped at `Silex/windowing/sheets.lisp:197`,
`CCL::NO-SUCH-PACKAGE There is no package named "SB-EXT" .` The experimental
branch `w/ccl-trial` ends at `9a095c1e4`, **without** the two fixes above.
Only on that tree, run the load and window probes with:

```sh
nix develop .#ccl -c xvfb-run -a ccl -n -b -l Tools/ccl-trial/probe.lisp
```

The following are changes from the shell commit, not a proposed patch series.

| Stage | Stop or result | Trial change (+/− lines) |
|---|---|---|
| Runtime selection | SBCL packages at read time | `Silex/silex.asd` +2, `system/{sbcl,ccl}-trial.lisp` +28 and +72 |
| `silex` | Atomics, barriers, joins, debugger and tables | `windowing/sheets` 9/9, `windowing/ports` 5/5, `utilities/shared-tables` 1/2 |
| `mcclim-null` | SBCL mutex, layout shortcut, frame updates and debugger | `Toolkits/CLIM/frames/classes` 3/3, `frame-managers` 2/2, `frames` 5/5; full class walk on CCL |
| `mcclim-raster-image` | Loaded after the above | No backend edit. Load `mcclim-bitmaps` too for PNG output. |
| `mcclim-clx` | No `SB-ALIEN` in `Backends/CLX/basic.lisp` at socket shutdown | `basic` 2/4, ASDF +1 for CFFI, `port` 2/2 for the finalizer queue |
| `mcclim-sdl2` | No `SB-ALIEN` in `Backends/SDL2/utilities.lisp` loading X11 | `utilities` 2/5, `port` 4/6, `resources` 4/5, `saved-image` 5/5 for CFFI, clock, joins, tables, hooks and MOP |
| `mcclim` | Loaded after both backends | No further product edit |

### What ran

* At the trial tip: all six loads passed. Four threads made 500 updates
  each; the slot, cons and global checks, pushed sequence, successful and
  failed compare-and-swap, timed-out and completed joins passed. Silex
  `Did 49 checks`, 49 passed, 0 skipped, 0 failed.
* CLX-TTF and SDL2 under Xvfb each ran a frame with a three-by-two table
  and a text field changed from `Hello` to `World`. Both printed
  `1 records, field "World", frame :ENABLED`, exited and destroyed the port.
  X reported `:VIEWABLE` on CLX. These were direct frame probes, **not**
  replay-driver runs or evidence of SDL pixel equality.
* At `f984acb73` the CLX window after repaint was 360×180, 195 colours,
  2,070 bytes on both Lisps. ImageMagick absolute error 0; PNG SHA-256
  `17611dfc841bd8cf98145d162d861d9f03df127395108e4416f0fb0362e291f1`.
* The 240×120 raster drawing (rectangle, circle, diagonal line and text)
  matched byte for byte between SBCL at `4ebb4f7ca` and CCL at `7122d98f3`:
  `fc0190bc0e4eb4c26b68d3f3f1409ec88c745a7cfb6f12490b96e75ab04f7ef7`.

The null-port FiveAM subset at `7122d98f3` loaded 25 files including its
harness (`Tools/ccl-trial/null.lisp`). **2,006 checks: 1,988 passed, 18
failed, 0 skipped.** Do not subtract the later focused passes from this run.

| Failed | Observation |
|---:|---|
| 7 | Region identity, complement, distributivity, idempotence, absorption, involution and inclusion. See the compiled literals above. |
| 4 | `SETF*`: two argument errors and two optional/default failures. See forwarding above. |
| 4 | `PGF-WARNING`: unexpected `STYLE-WARNING` on presentation methods. Do not suppress all warnings. |
| 1 | `PTI.0003.INHERITANCE-VALIDITY`: `AND in :INHERIT-FROM only supports classes, not AND.` |
| 1 | `PRESENTATIONS.FORWARD-REFERENCED-CLASS`: forward-referenced class in the precedence list. |
| 1 | `COLOR-LITERALS`: the test requested a `.fasl` destination; CCL wanted `lx64fsl`. Use `compile-file-pathname`. |

At the trial tip `mcclim/test` stopped reading `Tests/degraft-toolkit.lisp`
(positions 3635–3817), `mcclim/properties` in `Tests/properties/harness.lisp`
(1054–1217), both missing `SB-EXT`. Neither full system ran. In particular,
FiveAM algebra is not a pass of the seeded property harness. No full warning,
lint, coverage, replay, fault-injection or speed suite was run for this report.

## Speed on one machine

SBCL 2.6.8 then CCL 1.13, same quiet x86-64 Linux machine and trial tree
`f984acb73`, CLX-TTF under Xvfb, 96 dpi, frame multiprocessing off. One
process per Lisp. `Tools/ccl-trial/speed.lisp` used `Tests/speed` actions
and its incremental table fixture, changing row 10 back and forth. Two
warm-ups excluded. Elapsed ms including settling, min / median / max;
median is the midpoint of the middle pair.

| Action | n | SBCL | CCL |
|---|---:|---:|---:|
| Write 200 lines individually | 2 | 67.801 / 69.133 / 70.466 | 268.309 / 275.059 / 281.809 |
| Repaint shapes | 20 | 3.964 / 4.442 / 5.893 | 12.593 / 13.537 / 15.078 |
| Redisplay 500 rows, one changed | 6 | 26.833 / 33.105 / 33.629 | 87.493 / 88.261 / 89.332 |

ASDF `load-system "mcclim"` took 15.676 s and 27.646 s respectively,
not including Lisp startup. These are single runs, not confidence intervals.
CCL had the trial writer lock and different clock, GC and random-state
adapters. No comparable request counters. No McCLIM saved-image size or
startup measurement on either Lisp; the SBCL literal restart was a different
experiment.

## What the adapters still owe

Use [the thread investigation](robust-threads.md), the lock-order review,
[the class race](sbcl-race.md) and [SDL initialization](sdl-init.md) as
acceptance tests, not just a list of symbols to translate.

| Facility | Evidence and cost of a real replacement |
|---|---|
| Atomic update, push, increment and CAS | `ccl:conditional-store` and `ccl:atomic-incf` did not read as external symbols. The trial serialized `get-setf-expansion` reads and writes. A plain writer outside the lock can still lose an update. The lock also runs the update function inside it and couples unrelated objects. Keep SBCL native; audit **all** writers of each place and use a supported primitive or a common per-object protocol. Test old vs new return values, retries and multiple writers. |
| Publication and `defglobal` | CCL exports `defglobal`. No corresponding public barrier names in the probe. The trial used private `ccl::conditional-store` on a shared vector for every barrier. That extra contention is not proof of compiler or CPU ordering. Prove publication for the geometry change count and shared-table readers, or lock both readers and writers on CCL. Recheck on ARM. |
| Shared and weak tables | `:synchronized` was rejected; `:shared t` and a key-weak EQ table worked. Single operations do not protect lookup plus insertion, invalidation or iteration. Plain `maphash` in the trial is **not** SBCL locked iteration. Protect the transaction or take an owned snapshot. Test retention under forced GC. CCL 1.13 limits non-EQ weak tables to value weakness; the separate runtime investigation also found that `trivial-garbage:make-weak-pointer` rejected NIL. |
| Locks, joins, timers | BT join returned 42. A timed condition wait with no notifier returned T; loop on the predicate with a deadline, not the return flag. CCL 1.13 `join-process` has no `:timeout`. The trial used private termination state and polled a try-lock. Prefer an explicit completion event and stored result, test several waiters, errors and timeouts. Preserve recursive versus ordinary lock semantics and a monotonic clock. |
| Finalizers and CLX | `trivial-garbage` can register cleanup; no guarantee when or on which thread it runs. A finalizer waiting on the writer lock is unsafe. Enqueue without calling X or retaining the object; drain on the owner while the connection is live. Test late GC, connection loss and a blocked reply. CFFI `shutdown` still needs a validated descriptor and ordering before the display lock. |
| Interrupts, debugger and exit | A standard `*debugger-hook*` does not cover every SBCL invocation path. Test release of a grab and error output outside the failing frame. Do not interrupt through arbitrary locks or rely on killing a process in foreign code. Use explicit wake, owner cleanup, acknowledgement and bounded join. |
| Startup, save and cleanup | CCL exports `*lisp-startup-functions*`, `*save-exit-functions*`, `*lisp-cleanup-functions*` and `save-application`. Mapping lists does not prove order or replace SBCL's non-saved foreign handles. Refuse live ports; on restart reopen libraries, restore event types and logging before an application hook opens a window. Test headless and used images, early and late hooks and repeated exits. |
| Classes and macros | `closer-mop` and a full class walk let the trial load without the SBCL layout shortcut. More work on each preparation. Test invalid initargs, custom effective slots, forward references, method changes and redefinition with live instances under concurrent creation. The presentation failures remain open. The `defgeneric*` place expander now forwards directly to `defmethod*` writers without a Lisp-specific path. |
| Packages and introspection | CCL exported `package-local-nicknames`; the probe found no `PACKAGE-LOCKED-P`, `CLOSUREP` or `FUNCTION-CLOSURE-P` by those names. Retain SBCL lock checks. Prefer explicit metadata to inspecting a closure; isolate implementation-only diagnostics and test instrumentation. Do not silently skip assertions or substitute elapsed time for thread CPU budgets. |
| Floats, streams and characters | `float-features` masked division by zero, produced infinity and restored the previous FPU mode. Test unwind and per-thread state too. `trivial-gray-streams` loaded and the display probes wrote text. Test stream positions, input, encodings and EOF separately. `name-char` accepted Null, Escape, Rubout, Linefeed, Page, Bell, Backspace, Return, Tab and U+2192. Use `code-char` for nonportable source names. |

Two independent runtime probes from the parallel CLIM 3 investigation matter
more than a successful window. During a 150 ms native wait, CCL delivered a
process interrupt only **after** the call returned (about 149 ms); SBCL ran
the handler while still in C. During a 240 ms native wait another thread
could collect on either Lisp, but with CCL `with-pointer-to-ivector` around
the wait the GC request returned with **zero** GC-time increment. SBCL could
collect with a pinned object. These were runtime probes, not McCLIM timings.
Keep borrowed pointers short-lived, never across waits or callbacks; copy or
use explicitly owned foreign storage for long operations.

For McCLIM this means a frame exit, timeout or `destroy-port` cannot depend
on interrupting a blocked SDL wait. Wake it, and wait for the owner **outside**
the port, registry and event-queue locks. The SDL loop itself may need the
port or queue to finish the request. A condition wait releases only its own
mutex. Test a dead display, a live but stalled loop, two frames sharing a
port, a newly earlier timer and a finalizer arriving during shutdown. The
trial establishes none of those guarantees.

## Dependencies and upstream

CCL 1.13 LinuxX8664, ASDF 3.3.7, nixpkgs `3ec63636`. All 40 direct systems
loaded from the shell's source registry. Versions are ASDF's where given;
`git` dates are the pinned Nix source versions where ASDF gave NIL. Swank
uses the Nix override. Load success includes warnings, notably from Swank;
it does not imply the library's own tests passed.

| Systems | Version(s), in order | CCL result |
|---|---|---|
| alexandria, babel, bordeaux-threads | 1.0.1, 20260101-git, 0.9.4 | Loaded; join and wait probes above |
| cffi, cffi-grovel | both 20260101-git | Loaded; native SDL call worked |
| check-it, fiveam | 0.1.0, 1.4.3 | Loaded; FiveAM ran |
| cl-aa, cl-paths-ttf, cl-vectors | all 20241012-git | Loaded |
| cl-base64, cl-dejavu, cl-dot, cl-fad | 3.4, 20210124-git, 0.9.2, 0.7.6 | Loaded |
| cl-freetype2, cl-opengl | 20241012-git, 20260101-git | Loaded |
| cl-pdf, cl-pdf-parser | 2.0, 20231021-git | Loaded |
| cl-unicode, cl-who, closer-mop, cluffer | 0.1.6, 1.1.5, 1.0.0, 20241012-git | Loaded |
| clx, sdl2 | 0.7.7, 20231021-git | Xvfb opened; `SDL_Init` returned 0, driver `x11` |
| flexi-streams, flexichain, float-features | 1.0.20, 1.5.1, 1.0.0 | Loaded; float probe above |
| log4cl, lorem-ipsum, lparallel | 1.1.4, 1.0, 2.8.4 | Loaded; queue returned 42 |
| opticl, parse-number, shasht | 20220220-git, 1.8, 0.1 | Loaded |
| spatial-trees, split-sequence, swank | 20140826-git, 2.0.1, 2.29.1 | Loaded |
| trivial-features, trivial-garbage, trivial-gray-streams, zpb-ttf | 20250622-git, 20231021-git, 2.1, 1.0.6 | Loaded |

The pinned [1.13 release](https://github.com/Clozure/ccl/releases/tag/v1.13)
(2024-08-14) has x86 Linux, Windows, FreeBSD and Solaris, Intel 64-bit
macOS and **32-bit** ARM Linux, not native aarch64 Linux. The latest release
reviewed, [1.14](https://github.com/Clozure/ccl/releases/tag/v1.14)
(2026-10-28), adds ARM64 Linux and macOS and needs new bootstrap binaries,
images and compiled files. [Upstream development](https://github.com/Clozure/ccl/commits/master/)
continued through December 24 with GC and weak-table changes. Recheck those
areas before changing the pin. Neither 1.14 nor another architecture was
tested. See the [manual](https://ccl.clozure.com/docs/ccl.html) and
[1.13 sources](https://github.com/Clozure/ccl/tree/v1.13), especially
`level-1/l1-processes.lisp`, `level-0/l0-hash.lisp`, `lib/macros.lisp` and
`lib/setf.lisp`.
