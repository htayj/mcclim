# What the first window costs

Most of the first pause is SBCL compiling methods and constructors. Once the
system was loaded, the median time to open the first window fell from **476 to
375 ms on CLX** and **645 to 405 ms on SDL2**. Five openings together took
29% and 35% less time. Loading compiled files itself took about 80–90 ms more.
Counting that too, the first CLX window was nearly unchanged, while the first
SDL2 window was about 144 ms faster. An application that opens more than one
window benefits on both backends. An application shipped as an image can do
more of this work once, before saving.

Opening a window that scrolls during redisplay also exposed two sources of
waste in the software renderer. Filling only the exposed strips and avoiding
boxed coordinates along edges reduced allocation from about **106 to 15 MB**
per window. These changes came **after** the end-to-end comparison.

## End-to-end comparison

SBCL 2.6.8 on a private Xvfb without a window manager. We measured `195d5274`
and `87c46902` on the same machine without competing test jobs. Each revision
had its own build cache. We ran a warmup load of each backend and revision,
then three pairs of fresh Lisps, alternating which revision went first. Frame
and menu workloads used separate processes. CLX here is `:clx-ttf`; SDL2 is
the software backend. There was no image preparation.

Numbers are **median (minimum–maximum)** in ms. Load includes loading the GUI
test harness and backend from compiled files, not starting SBCL. Make constructs
the first, still disowned frame. Keeper starts at `run-frame-top-level` and
includes connection and adoption. From event is the shorter interval starting
at the first event in that same window. Five adds Make, Keeper and the next
four openings, without gaps or closes. The last two columns sum Load, Make and
Keeper, or Load and Five. Sums were computed within each run before taking the
median. They exclude defining the application and loading the measurement code.

| Backend | Revision | Load | Make | Keeper | From event | Five | With load, first | With load, five |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| CLX | `195d5274` | 1966 (1957–2019) | 1.2 (1.1–1.3) | 476 (473–501) | 285 (285–289) | 913 (879–931) | 2440 (2434–2521) | 2870 (2845–2950) |
| CLX | `87c46902` | 2049 (2048–2149) | 5.0 (4.7–7.0) | 375 (281–386) | 166 (155–176) | 644 (621–700) | 2435 (2429–2442) | 2693 (2669–2849) |
| SDL2 | `195d5274` | 2185 (2166–2294) | 1.1 (1.1–1.4) | 645 (632–683) | 362 (360–397) | 1092 (1092–1137) | 2831 (2799–2978) | 3277 (3258–3431) |
| SDL2 | `87c46902` | 2276 (2274–2289) | 5.2 (5.0–5.4) | 405 (395–406) | 285 (276–287) | 709 (700–726) | 2687 (2674–2700) | 2998 (2974–3002) |

| Backend | Revision | Next small | First rich | Small again | Rich again | First menu | Menu again |
|---|---|---:|---:|---:|---:|---:|---:|
| CLX | `195d5274` | 43.1 (41.2–45.5) | 301 (278–303) | 12.8 (12.6–13.1) | 72.4 (71.3–74.1) | 54.4 (51.7–55.2) | 5.5 (4.8–5.5) |
| CLX | `87c46902` | 7.8 (6.6–8.3) | 205 (196–366) | 3.2 (2.7–3.3) | 35.1 (33.4–38.8) | 33.7 (32.6–35.5) | 6.1 (5.4–6.4) |
| SDL2 | `195d5274` | 42.3 (41.7–45.8) | 284 (281–294) | 25.3 (24.8–25.5) | 98 (93–101) | 65.4 (62.0–66.1) | 28.1 (27.4–28.5) |
| SDL2 | `87c46902` | 9.2 (8.6–10.3) | 243 (240–255) | 3.7 (3.6–3.7) | 44.2 (43.9–47.8) | 35.6 (35.1–39.4) | 14.6 (14.3–14.8) |

On CLX the last pair included a 281 ms keeper followed by a 366 ms rich
window. In the other two runs on the new revision it was 375 and 386 ms for
the keeper, 196 and 205 ms for the rich window. A collection can move from one
window to another, as in the class experiment below. The three samples do not
establish a bound on latency. In particular the repeat CLX menu ranges overlap.

This compares whole revisions. In particular, SDL2 no longer starts every
device subsystem. In a separate experiment `SDL_Init` fell from 184 to 14 ms.
The backend needs only video and events. Applications using SDL audio or
other devices must initialize those subsystems themselves. See
[Starting SDL2](sdl-init.md).

## Loading compiled code in a fresh Lisp

A compiled file still has to run its top-level forms. For instance, loading
EXIF builds tag tables. The entries are objects. In one profile, 87% of the
CPU time in `zpb-exif` outside GC went to SBCL compiling CLOS code, not
reading the file or decoding an image. No application had asked for an image.
`mcclim` loads the bitmap readers, which depend on Opticl, which depends on
`pngload`, which depends on `zpb-exif`. JPEG is a separate, much smaller
part of that load.

We followed the two loads used above: `mcclim` and, for SDL2, then
`mcclim-sdl2`. On `081ede75` with SBCL 2.6.8 there were 647 compiled files
(33.2 MB) in the first part and another 135 (5.3 MB) in the second. These
counts exclude ASDF itself. We used fresh processes and already compiled
files. These profiles are **CPU shares** on shared machines, not new timings
of the desktop comparison. The denominator in the first column includes
loading ASDF and setting up the checkout. The last column covers only the
additional load, not the complete SDL2 startup.

| Work | `mcclim` | Additional SDL2 |
|---|---:|---:|
| SBCL compiling CLOS code inside compiled files | 21.7% | 15.3% |
| Installing ordinary methods, including their generic function lookup | 15.5% | 8.2% |
| Other generic function definition and lookup | 2.3% | 2.2% |
| Class definition | 2.7% | 2.3% |
| Updating classes and the rest of the class preparation walk | 2.5% | 2.3% |
| Presentation types and methods, command table operations | 0.5% | — |
| Loading the SDL foreign library | — | 2.1% |
| Other code called by top-level forms | 9.4% | 13.8% |
| Remaining work inside the compiled file loader | 11.6% | 19.7% |
| GC throughout the load | 4.7% | 7.6% |
| Setup and work outside those files, including ASDF | 29.2% | 26.6% |

We timed nested calls and subtracted the children and GC. Compiling a
constructor for a command, for example, is charged to CLOS compilation,
not command table operations. Hooks on named registration functions only
see calls made after their definitions are loaded. We recognized presentation
methods by the generic function named in the expansion. The probes counted
181 of these methods and 37 type registrations. They are not a count of
all source macros. Timed calls to `pcl-compile` outside system files, such
as ASDF's own first dispatches, are in the last row. The instrumented run
took about 6% more CPU than the mean of the two uninstrumented runs on
either side. GC can move between files or between the two loads.

The largest single system in the first load was `clim-core/frames` (13%).
Among its files, `global-commands.lisp` alone accounted for about 2%, mostly
compilation. Other large files were `exif.lisp` in `zpb-exif` (5%),
`api.lisp` in `cl-ppcre` (4%) and `pdf.lisp` in `cl-pdf` (2%). Babel's
encoding files together cost about 5%. CLX uses Babel for window titles
and the clipboard. `cl-unicode` loads tables of character properties;
`hash-tables.lisp` was about 1%. `mcclim-fonts/truetype` and `zpb-ttf`
together were about 1%, including setting up paths, not opening a catalog
of font files. Of the additional SDL2 load, the binding's `autowrap.lisp`
was about 16%. CFFI was already present from loading the PNG reader. These
file figures include the work in the table, not extra costs to add to it.

### What a fresh load of `clim-core` does

We measured `asdf:load-system` of just `clim-core` at `8b68c06e`, with ASDF
already loaded and all source files compiled. These are process CPU times
on a shared machine, not the wall times on the quiet desktop below. Two
fresh Lisps took 1,650 and 1,659 ms. The 86 `clim-core` files themselves
took 654 and 717 ms, Silex 239 and 223 ms, other prerequisites 93 and 96 ms.
The rest was outside the file loads, including ASDF's work. On another
machine the core files took 36–39% of total CPU in five fresh Lisps.

We timed the load functions in SBCL 2.6.8 and the registration functions
in McCLIM. The instrumented load took 1,703 ms, including 727 ms in the
core files. Here is that 727 ms by outer operation. A method includes
ensuring its generic function, for example. GC is separate. Counts are
calls, not a count of literal forms in the source.

| Work in the core files | Calls | CPU ms |
|---|---:|---:|
| Install optimized constructors outside other operations | 83 | 234 |
| Load ordinary methods | 1,943 | 163 |
| Load classes | 260 | 53 |
| Prepare classes | 1 | 44 |
| Load generic functions | 674 | 16 |
| Load methods on presentation protocols | 179 | 14 |
| Set up command tables and entries | 19 | 11 |
| Other calls to ensure generic functions | 307 | 7 |
| Record presentation types | 37 | 7 |
| Add gesture names, including normalization | 163 | 0.4 |
| Add translators after constructing them | 38 | 0.3 |
| Other top-level work | | 35 |
| Remaining file loading and measurement overhead | | 92 |
| GC | | 50 |

The same load made 661 calls to `make-hash-table` in the core files,
including those inside CLOS, for about 1 ms. We saw no calls through
`cl:eval` or `cl:compile` there. SBCL uses its own compiler entry point
for CLOS. Of 89 calls to `pcl-compile`, 87 compiled constructors (232 ms).
Four of the 87 were inside other operations in the table. A second probe
found just two dispatch compilations, 912 cache misses, 7,834 updates of
discriminating functions and 40 effective method cache flushes. Only one
constructor was installed twice, for `standard-command-table`.

The expensive generic function was `initialize-instance`. Its 63 method
definitions cost 64 ms, 59 of them in `ensure-generic-function`. The nine
dialog views have particularly long keyword lists. By comparison, 59
`handle-event` definitions took 3 ms. None of the `initialize-instance`
definitions recompiled dispatch code. The counts do not suggest moving
method definitions past calls or changing the keywords accepted by views.

### Sharing constructors for presentation definitions

SBCL includes constant initarg values in the key for a `make-instance`
constructor. Putting the call in a macro expansion meant compiling a new
constructor for every translator name. We saw 24 distinct constructors for
ordinary translators, eight for actions, four for drag and drop, two for
command translators and twelve for presentation generic function records.
Adding the translators to their tables took only 0.3 ms altogether.

The macros now pass the values to ordinary functions. They still create
new objects and register them at the same point. A redefinition replaces
the translator but keeps its place. Recompile a program's translator
definitions to get the new expansions.

We compared `97afa999` with a copy in which we restored the two previous
presentation files. Each copy had its own build cache. After warming both,
we ran five pairs of fresh Lisps, alternating the order. No trial compiled
source files. These are process CPU ms including GC, median (minimum–maximum),
on a shared machine. The core files are part of the first row. The last row
is a separate compiled file loaded after the core, not part of the first row.

| Load | Before | After | Median allocation, MB |
|---|---:|---:|---:|
| ASDF load of `clim-core` including prerequisites | 2,033 (1,996–2,146) | 1,823 (1,810–1,933) | 382 → 334 |
| Core files | 781 (773–828) | 618 (604–684) | 154.5 → 106.8 |
| File defining 50 integer translators | 249.5 (245–265) | 1.06 (0.71–1.21) | 49.7 → 0.29 |

The median of the paired CPU ratios was 90% for the whole load and 78%
for the core files. In the latter, calls to `pcl-compile` fell from 89 to
40. The user file went from 50 to zero. Excluding GC it took 178 ms before
and 1 ms after. Both versions compiled without warnings. We checked the
50 functions' results, source files and top-level form numbers, then
loaded the file again and checked for new objects in the same places.

The original test counted 62 installations when source files also needed
compiling, 50 with compiled files alone. After the change we measured
one, for the generic function records. The test now counts load actions
separately from compilation, as described below.

### Compiling and loading an application

At `33c0f14b` we compiled five separate files after loading `clim-core`.
We then loaded each compiled file in a fresh Lisp with the core already
loaded. Each interval is for the application file alone. The first command
trial built some prerequisites before starting its timer. Three trials
per file and operation, SBCL 2.6.8 on a shared machine. The numbers are
median process CPU ms including GC, and MB allocated, not retained space.
The last column counts calls to `pcl-compile` per definition during
compilation and during loading, not ordinary source compilation.

| File | Compile ms | MB | Load ms | MB | PCL per definition, compile / load |
|---|---:|---:|---:|---:|---:|
| 50 presentation types with `present` and `accept` | 767 | 176.6 | 33.9 | 6.0 | 0.02 / 0 |
| 50 commands | 284 | 61.0 | 76.3 | 23.0 | 0 / 1 |
| 10 five-pane frames | 198 | 61.4 | 2.92 | 0.78 | 0 / 0 |
| 50 command tables | 45 | 10.4 | 0.55 | 0.21 | 0 / 0 |
| 50 keyboard gestures | 4.75 | 1.63 | 0.26 | 0.08 | 0 / 0 |

Each type inherited from `integer`, printed the object and accepted an
integer token in a textual view. Compiling the methods issued style
warnings about the specializer types not being available yet. The single
PCL compilation was for `make-specializer-form-using-class`. We checked
printing and accepting all 50 types after loading. Each command took one
positional integer and one keyword integer with a default, and had a menu
entry and a distinct keystroke. Its command table was made before timing.
The frames had four application panes with a line of text and one
interactor. The command tables inherited from the global table. The last
file defined Control and Meta key combinations.

Another probe timed SBCL's top-level source processing on the other
machine. Of 775 ms in the type definitions, 355 went into `present`, 196
into `accept`, and 224 into the types themselves, including 70 for the
methods that translate a type specifier to its supertype. Of 326 ms in
the command definitions, 132 went into the functions and 100 into their
parser functions. The largest parts of defining frames were the classes
(88 ms) and the methods that reinitialize panes and layouts (81 of 240 ms).
These are compiler-thread times. The generated methods and functions do
real work. We found no comparable repeated compilation to remove here.

### Loading commands and default views

The 40 remaining calls to `pcl-compile` in core files included 17 for
default views, six for parser records and four for command tables. The
view variables still use `defparameter` or `defvar` as before. Their
shared function calls `make-instance` without inlining: otherwise SBCL
can still install a constructor per class. The command table helper takes
the original initargs in order, including the distinction between omitted
and supplied arguments. The parser function and lexical defaults stay at
the definition site; only constructing the parser record moved. Recompile
command definitions to get the change.

We repeated the five alternating pairs at `46dbd580`, restoring just the
four source files for comparison. The command file was compiled against
each version. Here are medians on the same machine within this series.

| Load | CPU ms | MB | PCL calls | Constructor installations |
|---|---:|---:|---:|---:|
| ASDF including prerequisites | 1,771 → 1,792 | 334 → 319 | 122 → 96 | 65 → 39 |
| Core files alone | 629 → 573 | 107 → 92 | 40 → 14 | 38 → 12 |
| File defining 50 commands | 98.0 → 2.22 | 23.63 → 0.63 | 50 → 0 | 50 → 0 |

The median of the paired CPU ratios was 99% for the whole load, 87%
for the core files and 2.3% for the commands. The whole load showed no
clear time saving. The command file took 94–111 ms before and 1.66–2.52
after. We checked parser callbacks in order, argument descriptions, menu
entries and key bindings, and that reloading replaced the parser records
but kept the table.

`scripts/test-light core` now counts optimized constructor installations
in ASDF file load actions, excluding compilation and prerequisites. It
limits Silex to 19, the core to 12 and the five presentation classes in
the core to one. Before this change it saw 19, 38 and one. Afterward it
saw 19, 12 and one with compiled files, 19, 11 and zero in a source build.

### Where the first five-pane window spends its time

On `33c0f14b`, loading the ten frame definitions compiled no CLOS code.
Making the first frame compiled none either. The work began when we ran
its top level. In three fresh Lisps per light backend, about **80% of
first-paint CPU on CLX and 78% on SDL2** went into `pcl-compile`. We timed
the compiler on the calling thread and the opening on the process. We
counted calls on all threads. Allocation is for the whole process.

Here are medians on a shared machine, not the desktop. We started the
clock at `run-frame-top-level`, checked that all four display functions
had written their lines and that the window was visible, and used the
last repaint or flush before 170 ms of quiet. The first window stayed
open. The second was another instance of the same class, the third an
instance of another class with the same panes and layout. We let input
setup settle between openings, outside the paint clock.

| Backend | Frame | Wall ms | CPU ms | MB | PCL calls | PCL CPU ms |
|---|---|---:|---:|---:|---:|---:|
| CLX-TTF | First | 869 | 932 | 219 | 196 | 753 |
| CLX-TTF | Same class | 44 | 54 | 6.3 | 3 | 10 |
| CLX-TTF | Other class | 86 | 88 | 17.7 | 11 | 42 |
| SDL2 | First | 1,088 | 1,204 | 263 | 236 | 940 |
| SDL2 | Same class | 91 | 69 | 10.7 | 3 | 11 |
| SDL2 | Other class | 119 | 99 | 21.7 | 11 | 42 |

Paint is not readiness for input. In two CLX trials another 26 compiles
finished after the first paint interval. In other runs some of this
work came before a later flush and the first interval counted 220
compiles. Opening the other class straight after the first paint on a
second machine counted 22 calls on CLX and 11 on SDL2. Nine for
`redisplay-frame-pane` stood out on both, no matter which order we used.

#### Can we save the compiler's work in a file?

We traced the keys in two more fresh processes per backend. The first
196 and 236 calls matched the counts by operation and generic function
at the paint boundary above. Every one had a distinct key or constructor
identity in its own cache.

| SBCL 2.6.8 cache | CLX | SDL2 |
|---|---:|---:|
| Function generators with only interned symbols and literal data in the key | 58 | 74 |
| Generators with a fresh restart location for keyword checks | 47 | 45 |
| Other generators with uninterned symbols or objects | 14 | 21 |
| Dispatch function constructors | 25 | 34 |
| Instance constructors and allocators | 52 | 62 |

`precompile-random-code-segments` is a local macro in SBCL's
`src/pcl/precom2.lisp`. Neither it nor the three precompilers it calls
were present in our running Lisp. `precompile-ctors` installs constructors
in the current process, not in an application FASL. All the new dispatch
constructor entries were already marked `PCL`, not selected by a dump for
another system. The generator table is global. Its precompiler is for a
single-threaded system build. The 58 and 74 simple keys matched between
runs, with 55 common to both backends. That does not establish that the
generated functions can be saved and safely installed in another Lisp.
We did not change SBCL's caches.

The nine `redisplay-frame-pane` keys look alike except for fresh symbols
and restart locations. `wrap-with-applicable-keyword-check` generates
these even when callers supply literal `:force-p`. `compose-space` had
nine such keys on CLX and seven on SDL2. Collapsing primary methods would
not remove the generic function's keyword checks. Accepting unknown keys
would change error handling; calling a private function instead could skip
application methods. Neither is a transparent optimization.

Only three and four constructor compilations came through the dynamic
class caches. We saw no compilation inside the traced calls to `slot-value`
or its setter. We therefore looked for objects made infrequently during
window setup, not a general change to slot access or instance creation.

#### Constructors used to open a window

An ordinary function now applies `make-instance` to the original class
and initargs for the graft, pointer, window or mirror, medium, default
frame manager, and a stream's history, cursor, recording context, context
medium and input queue. Events, output records, regions and editing
cursors still use their optimized constructors. The fresh opening in
`scripts/test-light` caught nine installations on CLX and ten on SDL2
before this change and none of those installations after it.

In three alternating pairs at `b0d5001f`, counting the first paint **and**
subsequent input setup gave consistent counts despite variation in when
the last flush occurred. CLX went from 222 to 213 calls to `pcl-compile`
and from 250 to 242 MB allocated. SDL2 went from 238 to 228 calls and
from 264 to 254 MB. The second and third openings still compiled three
and eleven times. On CLX a collection of about 285 ms moved from the
first opening to the second; on SDL2 a smaller collection moved from
the second to the third. We cannot infer a comparable saving in elapsed
time from the first interval alone.

The context medium has its optimized constructor again, and `Tests/light.lisp`
allows it. A stream makes one such medium for each output record, not one for
each window. Instructions in the thread that draws, CLX with TrueType fonts,
three runs in a fresh Lisp each:

| Millions of instructions | Before | After |
|---|---:|---:|
| First window with an interactor | 1770-1775 | 1783-1788 |
| Table of 1000 rows, 9001 media | 1370.8 | 1266.2 |

The first use compiles the constructor, 14 million instructions or 3 ms. That
is saved again after about 1,250 records. We did not move this to the time when
McCLIM is loaded: a program would pay the same there, also one that opens no
window. It can not go into the FASLs, as explained below for saved images. A
program that saves an image does pay it in the build, because the sample table
of `prepare-for-save` records its cells.

#### Sheets that show nothing

`redisplay-frame-panes` called `redisplay-frame-pane` for every sheet of the frame, so SBCL compiled a
check of its keywords for the class of each rack, scroll bar and menu button. Each call also asked
the window system for the pointer. Now only CLIM streams get the call, and sheets for which the
program has a method. The others still get their first display or a forced one, without the generic
function. What is under the pointer is highlighted once after the last of them.

A window with a menu bar, two application panes and an interactor needs 9 of 148 compilations less
on CLX and 9 of 169 on SDL2, each about 2 ms. A redisplay of a window with 20 sheets, none of them a
stream, took 1.05 ms and takes 0.12 ms on CLX, median of three times 500 in one process each.

The replay `quiet-sheets` checks the highlighting after a redisplay. `ledger.frame-panes` checks
methods of the program, also those defined after the frame was shown, and `:force-p`.

#### The dispatch code is in our files now

The section above asks whether the functions that SBCL generates can be saved. They can, if the SBCL
that compiles McCLIM generates them itself. `Auxiliary/kept-dispatch.lisp` and
`Backends/SDL2/kept-dispatch.lisp` hold lists of names: generic functions with the methods that apply
together, and kinds of dispatch. `keep-dispatch-code` in `Toolkits/CLIM/frames/dispatch-code.lisp` has
SBCL generate the code for them while it compiles the file, with its own functions and under its own
keys. Loading the file enters it where SBCL looks before it compiles.

- An entry that SBCL or McCLIM no longer knows is left out. So is everything if an internal function
  of SBCL is missing. An error while loading is ignored: the code is then compiled when needed.
- SBCL refuses a compiled file of another version.
- With `:mcclim-without-kept-dispatch-code` in `*features*` before McCLIM is loaded, nothing is kept.
- `scripts/keep-dispatch-code` writes the lists. It opens a window with streams, one of gadgets, a text
  editor, a dialog and a menu, and types a command. With `--check`, as in the CI, it fails if a fifth
  of what SBCL compiles is not in the lists. A list that lacks something costs time, nothing else.

The two files have 144 and 146 kB and load in 0.7 ms or less each. Processor time of the first window
without garbage collection, median of four fresh Lisps, all on one machine that also did other work:

| Window | Backend | Compilations | Without the lists, ms | With them, ms |
|---|---|---:|---:|---:|
| Two application panes, an interactor and a menu bar | CLX | 139 to 87 | 348 | 240 |
| The same | SDL2 | 162 to 103 | 452 | 322 |
| A graph, a title, a radio box and pointer documentation | CLX | 152 to 100 | 415 | 291 |
| The same | SDL2 | 170 to 111 | 507 | 417 |

The lists were not made with the window in the last two rows. On SDL2 nearly every first window also
has a garbage collection of 190 to 380 ms, with and without the lists. It is due then because loading
has filled the memory. The lists do not change that.

What was left were constructors, and functions with keywords; the next section has the latter. The
systems `mcclim/light-clx` and `mcclim/light-sdl2` load no list for CLX; the one for SDL2 comes with
its backend.

#### Functions with keywords are kept too

SBCL puts a symbol without a package into the key of such a function, so no other Lisp could find
it. It is always the same symbol, from the expansion of `multiple-value-bind`. In our files
`:ignored` stands for it, and loading puts the symbol of the running SBCL in its place. If an SBCL
has no such symbol, or another one, the code is not found and compiled as before.

The lists name the classes of the arguments of a call and no longer the methods. SBCL finds the
methods while it compiles the file, so a method that we add or remove needs no new list. ASDF compiles
the file again when a file before it changes. Where the classes do not tell, as with a method for one
object, a list names the methods as before. A key describes the code completely, so an old entry is
never used for something else: it is only useless. The lists have no paths. A compiled file names its
source, as every file that SBCL compiles.

| | CLX before | CLX now | SDL2 before | SDL2 now |
|---|---:|---:|---:|---:|
| Pieces of code that the windows of `keep-dispatch-code` need and the list lacks | | 1 of 428 | | 1 of 437 |
| Effective methods in the compiled file | 89 | 127 | 93 | 130 |
| Compiled file, kB | 147 | 185 | 148 | 183 |
| Compiling it, s | 3.5 | 4.6 | 2.9 | 3.9 |
| Loading it, ms | 1.5 | 1.1 | 1.0 | 1.1 |
| Memory after loading, kB | 317 | 441 | 281 | 413 |

All compiled files of McCLIM together grow by 0.5 %. `scripts/test` prints how many entries this SBCL
finds again, 389 of 389 now. It does not fail for a lower number, since the windows only open as
without the lists then.

How much sooner the first window opens with these entries is not yet measured on a quiet machine.

### Keywords are checked at the call

SBCL compiles a check of the keywords into the effective method of each combination of classes that
a program calls. The kept code cannot help there, because the key under which SBCL looks for such
code holds a symbol without a package, which is another one in each Lisp.

`define-keyword-generic` defines our 60 generic functions with keywords with `&allow-other-keys`, so
that there is nothing to check. A compiler macro finds a constant keyword in a call that is not in the
lambda list, and that call asks the applicable methods when it runs. It accepts what an ordinary
generic function accepts: a keyword that one of them has, any keyword if one of them has
`&allow-other-keys`, and any with `:allow-other-keys t`. A right call is as it was before. With
`:mcclim-strict-keywords` the macro is `defgeneric`. In our own files `scripts/test` hears of each
call that asks while it is compiled, and fails if no method takes the keyword.

First window in a fresh Lisp, tried by changing the functions after loading. Median of 40 starts, on a
machine that only measures:

| Program | CLX, ms | CLX, MB | SDL2, ms | SDL2, MB |
|---|---:|---:|---:|---:|
| Command loop of the measurement | 275 to 191 | 116 to 76 | 494 to 261 | 136 to 94 |
| Frame, pane and gadget classes of its own | 273 to 192 | 118 to 79 | 496 to 323 | 138 to 97 |
| Image viewer of the examples | 188 to 126 | 85 to 53 | 375 to 178 | 98 to 65 |

`Tests/keyword-calls.lisp` calls these functions as a program does, and `scripts/test` runs it. For
each of the functions an ordinary one
with the same methods is the judge of which calls are right.

The first version looked for the keyword by its name only, and so refused `:x-position` in
`menu-choose`, whose method has `&allow-other-keys`. `scripts/test` compiled McCLIM with the feature
then, which has no such check, and could not see it. It tests the ordinary build now. The test of all
functions demanded an error for an unknown keyword also where a method takes all. The property suites
have no such call; the replay `screen-size` has.
[What a program can notice](../changes-for-applications.md) has the calls that are not checked.

`notify-user`, `display-command-menu` and `find-cached-output-record` take any keyword and pass it on
with `apply`. A wrong one was no error any more in the ordinary build, and a test of the ledger found
this as soon as `scripts/test` tested that build. They call `apply-with-keywords` now, which asks
first.

### Would one compiled file help?

We recorded the ordered file names from ASDF and replayed them with `load`,
then loaded the same bytes concatenated in order into one SBCL FASL. Across
three fresh Lisps per case, including setup, median CPU relative to ASDF was:

| Load | ASDF | Separate files | One file |
|---|---:|---:|---:|
| `mcclim` | 100% | 89% | 82% |
| With SDL2 | 100% | 85% | 84% |

The ranges overlapped. The bundle was made in advance. Neither shortcut is a
replacement for ASDF. The first bare load failed looking for a font because
`cl-dejavu` looks up registered ASDF components. We included registering that
system in both shortcuts. The replay could then display text, but did not
run the `mcclim` action that adds `:clim` to `*features*`. ASDF reported four
systems loaded instead of 99 with SDL2. A later `load-system` would not know
what was current. Concatenation also does not avoid any of the top-level work
and the bundle has to be rebuilt on changes. We would keep normal ASDF
loading for development.

### A smaller load for everyday development

We compared three alternatives in a private copy of `294337eb`:

* **Full** loads `mcclim`, then `mcclim-sdl2` if requested.
* **Without bidi** omits just the CLX `bidi.lisp` file and the dependency
  on `cl-unicode`. We found no callers of its direction analysis in the
  tree. With CLX this also avoids `cl-ppcre`. SDL2 still needs it through
  its bindings and `cl-autowrap`.
* **Light** starts from just `mcclim-clx` without bidi or `mcclim-sdl2`
  alone. Both variants install the two default icons, prepare classes and
  add `:clim` to `*features*`. Requests for a missing bitmap reader or
  writer, PDF or PostScript output report which system to load. They do
  not load code behind the caller's back.

These timings are of the prototype, not the installed systems. We
used an otherwise quiet machine, SBCL 2.6.8 with a 1,250 MiB dynamic space,
a private Xvfb, CLX-TTF and software SDL2. After warming the build cache,
we ran three rounds, rotating which variant went first. All 18 fresh Lisps
loaded compiled files without compiling source files. Load starts before
loading the GUI harness and ASDF, not before starting SBCL. First includes
making the frame and running it through the last repaint or flush before
170 ms of quiet. It excludes the quiet wait. As above, we exclude defining
the sample application and installing the probes. This sample defines
only the small frame with one pane and a line of text.

Wall ms, median (minimum–maximum). The last column adds the two intervals
within each run before taking the median.

| Backend | Load choice | Load | First | Load and first |
|---|---|---:|---:|---:|
| CLX | Full | 2118 (2117–2186) | 286 (283–300) | 2403 (2401–2486) |
| CLX | Without bidi | 1933 (1932–1968) | 282 (281–287) | 2215 (2213–2255) |
| CLX | Light | 1343 (1341–1349) | 308 (302–325) | 1651 (1643–1675) |
| SDL2 | Full | 2393 (2357–2402) | 334 (323–349) | 2727 (2680–2751) |
| SDL2 | Without bidi | 2307 (2290–2354) | 347 (323–350) | 2640 (2630–2701) |
| SDL2 | Light | 1651 (1643–1686) | 296 (292–312) | 1955 (1943–1982) |

Light saved **752 ms (31%) on CLX and 772 ms (28%) on SDL2** by difference
of median totals. The CLX window itself cost 22 ms more, far less than the
load saved. Omitting bidi alone saved 188 and 87 ms; the SDL2 ranges for
that comparison overlap. ASDF reported 43 instead of 85 systems on CLX
and 61 instead of 99 on SDL2. SVG was not in either full load.

The default icons are 64 by 64 and 16 by 16. We decoded the two PNGs once
and compiled the resulting arrays of 32-bit pixels as literals. The icon
FASL was 19,770 bytes. On both backends the arrays matched the ordinary
PNG reader pixel for pixel. In a separate check we loaded `mcclim-bitmaps`,
`clim-postscript` and `clim-pdf` explicitly after the corresponding errors,
wrote a PNG, a PostScript file and a PDF, then loaded the full system. This
checked file signatures and sizes, not the rendering of the documents.

An explicit choice also avoids running ASDF in a repaint or while several
threads first request a format. The bitmap reader and writer tables are
populated by loading code. The stream macros are not the only way to reach
PDF and PostScript: there are drawing streams, ports and registered output
destinations. A delivered application without ASDF or source files must
load what it needs before saving. The prototype did not test delivering
a light image. The separate restart check below covers that case.

### What the light systems install

`mcclim/light-clx` and `mcclim/light-sdl2` are opt-in. `mcclim` still loads
the output backends and readers eagerly. Neither CLX nor the full system
loads the unused direction analysis. Load `mcclim-bidi` for
`mcclim-bidi:directions`. The Listener declares its own dependency on
`cl-ppcre` for parsing MIME types.

Run `scripts/generate-icons` after changing either default PNG. The light
systems use the resulting `Auxiliary/light-icons.lisp`, not a PNG reader.
The PDF and PostScript stream macros expand to the usual drawing protocol.
This lets an application compile before loading either backend. A request
without the backend names the system to load, as do missing image readers
and writers. No new code is loaded by the request itself.

Before the change, `scripts/test-light bidi` failed because loading
`mcclim` created the `MCCLIM-BIDI` package. `scripts/test-light clx` stopped
at `Component "mcclim/light-clx" not found`. The check starts a fresh Lisp
for each light system and checks the excluded systems, TrueType support,
`:clim`, the prepared pane class and selection of the display backend.
It opens a visible window with text and checks the four diagnostics. Then
it prepares and saves that Lisp and repeats the checks after restart. It
loads `mcclim` in the restarted Lisp, compares both icon arrays with the
PNG reader and writes PNG, PDF and PostScript through the already compiled
functions. It checks file signatures and sizes, not the pictures in the
files. It does not test an installation without source files.

On `86c1e79f` the optional bidi check and both light runs passed. An earlier
version defined the print macros twice on the way from light to full. Moving
the macros to `clim-pdf/stream` and `clim-postscript/stream` removed both
redefinition warnings. The original full-image check on `2ce3b451` passed
12 restarts, headless checks, live-port refusals and the FreeType diagnostic.
`scripts/test-ends` passed all 49 checks there.

## First use, before the changes

SBCL 2.6.8, CLX on a private Xvfb, no window manager, the system already loaded.
Times in milliseconds on `83cfd6db`. The wall column shows all three fresh Lisps.
The other columns show separate medians, so the rows need not add up exactly.

| Action | Wall, three runs | Dispatch | Compile dispatch | Compile effective methods | Compile constructors | Finalize classes | Fonts | X connection | CLIM | Other compilation |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| First window | 503, 498, 499 | 31 | 67 | 224 | 56 | 83 | 16 | 0.6 | 8 | 9 |
| Next small | 50, 45, 47 | 5 | 4 | 19 | 13 | 1 | <1 | — | 4 | 0 |
| First rich | 289, 293, 327 | 43 | 19 | 138 | 28 | 17 | 11 | — | 40 | 2 |
| First menu | 53, 53, 52 | 8 | 0 | 17 | 9 | 8 | 2 | — | 3 | 2 |
| Next menu | 5, 5, 7 | 1 | 0 | 0 | 0 | 0 | <1 | — | 3 | 0 |

The first window here starts at `run-frame-top-level`. Its `make-application-frame`
took another 1–2 ms. The earlier timer began only at the first event, **after**
connecting to the server and much of frame adoption. By that timer the first window
took 294 ms. For the other windows we start just before launching the frame process,
including `make-application-frame`. The end is the last repaint or medium flush before
170 ms of quiet, not the end of that wait. This measures neither compositor latency
nor time to the first event that an application can read.

The first and second frames have one application pane and a line of text. The rich
frame adds a menu bar, scroll bar, four buttons, three toggles, slider, two text fields
and a 30 by 6 table. In a separate Lisp we opened a submenu of eight commands after
showing 1,000 presentations, scrolling and selecting one. Its timer starts at dispatch
of the button press, not at the request to move the mouse.

The profiler wrapped SBCL functions in the frame process and subtracted time inside
nested probes. Dispatch includes `cache-miss-values`, cache fills, installing dispatch
functions and building effective methods, apart from compilation. `pcl-compile` is
charged to the enclosing dispatcher, effective method generator or optimized
constructor/allocator installation. Class work is `update-class`, including work it
triggers outside the other probes. Fonts include registration, opening TrueType files,
style lookup and producing glyphs. The X connection is `open-display` alone. CLIM is
pane generation, adoption, layout, native mirrors, enabling, redisplay and repaint,
less the probes within them. Small remainders include installing constructors, cursor
and icon setup, other code and probe overhead. The probes measure elapsed time,
including GC and waits, not CPU samples. They do not separately time the event thread.

For the first window alone there were about 2,370 calls to `cache-miss-values`, 77
compilations for effective methods, 20 for dispatch and 38 for constructors. The first
rich frame still needed 62 effective method compilations. The bulk of the first pause
is not time in the layout algorithm or the server.

## Do not read every TrueType file to open one window

The CLX TrueType port used to open twelve loaders and ask for 120 font sizes on
connection before the application asked for a font. A standard style already tells us
which file to open. Now it opens just that one. A family given by name or a request for
the full listing still gets the catalog. The port's own catalog lock serializes
discovery and invalidation. We read DPI before taking either the catalog lock or the
shared font lock: the first request can create a graft, waiting on the display
thread. The catalog takes the font lock one file at a time. Lookup by family name
keeps the catalog lock through lookup, so another process cannot invalidate it in
between. Keyword families need only the font lock. A partial list is not a complete
catalog, and finishing it does not close fonts already in use.
This also makes lookup by family name work on SDL2 after using a standard style.
A missing family still signals the mapping error. The cost of discovery moves to the
first listing or named-family lookup; a change to files before then can now be seen.

The two batches of three uninstrumented CLX first opens gave 479 to 471 ms and 486 to
468 ms (medians), about 213 to 205 MB allocated. The timer that starts at the first
event can actually **increase** because it now includes opening the font. No change
to the CLX server-font or FreeType paths was intended.

Why not take the shared font lock for the whole listing? With 120 additional
files (copies of the default faces) alongside the twelve usual ones, three
listings on a render port took 135, 132 and 136 ms. One file took about 0.84 ms
at the median, 1.7 ms at the 95th percentile and at most 12.6 ms across these
runs. These were times around registration, not a bound on how long a waiting
painter can block. They were measured before the change to loader lifetime.

### Discovery, refresh and painters

Before the lock change, four concurrent lookups by family name entered the
port lock six times, and the first request for DPI happened while holding the
font lock. Removing that lock from the first DPI request exposed a second race:
four callers on a new SDL2 port got four default grafts. The display thread
answers the requests for display bounds and DPI. It can also need the port lock
while distributing events, so we cannot lock around those requests.

`find-graft` now checks again for the same orientation and units under the port
lock when publishing a graft. Only one is added to the list. A reader can keep
walking an earlier list because nobody changes its cells. Direct `make-graft`
still adds a fresh graft, as SVG needs. The losing SDL2 candidate owns no window;
the CLX one wraps the existing root, with no pixmap. Only `realize-mirror`, not
`make-graft`, records a sheet on an X window. `fonts-on-demand` brings eight
callers to the point of making a graft on Null, CLX and SDL2. CLX already has a
default graft, so it asks for inches. The first caller for SDL2 is the display
thread itself. The replay also asks for fonts before opening the first frame.

A lookup after invalidation must get a new font, but a painter may still hold
the previous one. Asking that font for its first Q used to signal a closed stream
error when reading its bounding box. Simply waiting for garbage collection to
close old files peaked at 284 open descriptors with 200 refreshes. Preloading
every font instead would cost 340,712 bytes for the usual fixed face, 5,349,360
for all twelve. A separate comparison opened the font, read its names and looked
up the characters of a short line. Twenty pairs alternated order in one process.
These are relative costs on a shared machine, not the isolated startup timings.

| Files | From file, minimum / median ms | From bytes, minimum / median ms |
|---|---:|---:|
| One | 0.89 / 1.50 | 3.45 / 6.36 |
| Twelve | 12.32 / 22.94 | 112.08 / 135.27 |

Instead, only an explicit refresh copies the open file into memory. This is
not a new read by pathname: the name might already point to a different font.
After clearing the mappings, `retire-font-loader` replaces the stream at its old
position under the font lock, then closes the file. The lock is released between
files; the catalog lock stays held. Refreshing a large catalog still reads every
file in it, even those that nobody will use again. If copying fails we leave
the file open, tracking the loader by weak reference so a live one can be
closed when the port is destroyed. An
application that keeps older fonts also keeps their bytes. Destroying a port,
unlike refreshing its catalog, does not copy its current loaders.

Registration and mapping call `ensure-truetype-font` under the font lock, including
reading names and initializing metrics. `make-glyph-pixarray` holds the same lock
for glyphs, bounds, advances and kerning; the public kerning method and the
polygon renderer also lock before reading the loader. The stream accessor is
private to the font library. The replay checks that its original file closed,
the replacement stream is open and the held font can still generate the glyph.
It also forces a failed copy and verifies closing the retained file at destruction.

After warming up the render port, we refreshed a catalog of twelve files 200
times, retaining one font every ten refreshes and asking each for a new glyph.
There were nine open descriptors before, 21 with the catalog, at most 21 when
sampled after each refresh and nine again after destroying the port. Dynamic
space after full GC rose from 111,451,872 to 111,468,128 bytes (16,256 more)
when the process doing the refreshes and its fonts were gone.

Before the changes `fonts-on-demand` found 12 loaders instead of zero on CLX.
The lock check on SDL2 reported `:DPI-UNDER-FONT-LOCK` and six entries to the
port lock. A later run got four grafts instead of one. Reading a held glyph
after refresh signaled `SB-INT:CLOSED-STREAM-ERROR`. On `a79ca288` the replay
passed on CLX and SDL2, as did the descriptor check above. The backend suite
passed 72/72 at seed 6424 and the threads suite 83/83 at seed 6425. Neither
skipped a test.

## Finalize the superclasses before starting frame processes

The class experiment is separate from font discovery and preparing an image. On
`b33198c0`, with the old eager CLX fonts and the new SDL2 initialization, we compiled
and loaded a helper, then defined the application frames **after** the experiment.
The helper visits classes under `standard-object` whose name is in a package with
`CLIM` or `SILICA` in its name, and their superclasses. It finalizes eligible classes
in superclass order. A second walk calls `typep` with each finalized class and its
prototype. The parents-only version skips finalizing classes with no subclasses.
A prototype check on its own does not exercise frame construction or painting.

Three new Lisps per row, medians in ms. Pairs count `update-class` and
`%force-cache-flushes` calls, not the number of cache entries removed. We counted
on all threads. **First three** adds the cost of the first settling pass and making
the keeper to the openings of the keeper, the next small frame and the first rich
frame. **Five** also includes another small and rich frame. Both totals are medians
of the sums in individual runs, excluding the diagnostic second pass, compilation
of the helper and gaps between openings.

| Backend | Classes | Settle | Calls | Keeper | Calls | Rich | Calls | First three | Five |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| CLX | None | — | — | 470 | 174/63 | 285 | 94/35 | 805 | 890 |
| CLX | Including leaves | 44 | 492/87 | 298 | 20/1 | 326 | 11/2 | 673 | 714 |
| CLX | Parents only | 23 | 257/40 | 311 | 94/1 | 343 | 72/2 | 689 | 732 |
| SDL2 | None | — | — | 501 | 173/57 | 284 | 93/44 | 818 | 932 |
| SDL2 | Including leaves | 47 | 504/87 | 386 | 18/1 | 253 | 11/2 | 700 | 752 |
| SDL2 | Parents only | 25 | 262/40 | 411 | 91/1 | 260 | 70/2 | 722 | 776 |

The second call took about 1 ms and made no updates or flushes. The first CLX
window still flushed for `spatial-trees-impl::r-tree`; the first rich frame flushed
twice for `cluffer-standard-buffer::node`. Neither belongs to McCLIM. The first
rich frame on CLX got slower even though its allocation fell from 134 to 108 MB
and its flush count fell from 35 to two. That cost is included in both totals.

A separate pair of runs counted GC and dispatch work on CLX. There was no
increase in rebuilding generic functions in the first rich window: cache misses
fell from 2,668 to 1,961 and fills from 3,198 to 2,208. Compilations of effective
methods fell from 62 to 53, constructors from 21 to 16, and dispatch stayed at
six. The large garbage collection moved. Without settling there were two
collections during the keeper and one during the rich window. With settling
there was one in each, but the rich window's share of their combined GC time
rose from 7% to 88%. We saw the same shift with the dispatch probes off.
These are counts and shares from a separate machine, not additional timing
trials. There is no evidence here for changing the order of finalization.

A preliminary experiment on every finalizable class in the Lisp cost 233 ms for
CLX and 341 ms for SDL2. There is no reason to do that work for unrelated libraries.

### Cost of checking on each frame

The first implementation included spatial trees and called `prepare-classes`
again from `make-application-frame`. A full walk even when nothing changed
would be expensive. We compared making 1,000 small frames **without opening
them** to another 1,000 in the same Lisp with only `prepare-classes` bypassed.
After ten warmups, ten pairs of 100 alternated order. Each batch made exactly
100 calls. The medians below are per frame. This is a relative comparison
on a shared machine, not the isolated desktop benchmark.

| Version | Check bypassed | Check enabled | Allocated with check |
|---|---:|---:|---:|
| `8c193cf9`, full walk | 0.011 ms | 1.65 ms | about 460 KB |
| `71973ae4`, check the class record first | 0.011 ms | 0.028 ms | about 2.7 KB |
| `d997c521`, including the leaves | 0.012 ms | 0.038 ms | about 2.6 KB |

There were no updates or flushes during the 2,000 timed constructions on any
version. Checking the record costs about 17–26 microseconds per frame here. In
the second version Cluffer is included too. On CLX the keeper and first rich
frame then needed 81 and 68 class updates, on SDL2 82 and 66. Neither backend
flushed any caches in the five openings. These counts include two explicit
checks after loading the backend, before defining application frames. The first
check updated four classes on SDL2 and none on CLX; the second updated none.
Defining the frames and making the keeper added three updates on each backend.

The [class finalization report](sbcl-race.md) explains why the later version
includes classes with no subclasses for correctness: another
thread creating an instance while SBCL finalizes its class could miss default
initialization arguments. On `d997c521`, loading the file that runs the first
pass took 49 and 34 ms of processor time in two fresh Lisps, about 12.3 MB
allocated in either. After loading the backends the first explicit check
updated 0 CLX and 11 SDL2 classes. The second made no updates. Defining the
application frames and making the keeper added four updates on each backend.
CLX had 13 more on opening the keeper (Paths, ZPB and sockets), SDL2 had 11
(Paths, ZPB and CFFI). All four subsequent openings, including the first rich
frame, made **no** updates. No flushes occurred in any of these steps after
loading the backends.

## Before saving an image

`mcclim/prepare-image` depends on the core and Null backend, not the full
`mcclim` system. Loading `mcclim` does not load or run it.
With no arguments `clim-extensions:prepare-for-save` opens a sample frame twice on a private null port,
including a table and gadgets. A second instance exercises constructor and dispatch
paths that the first does not. No display server, SBCL internals or cache files are
needed for preparation. The command table is anonymous. No hook automatically
runs the preparation. Load the application first, then run:

```lisp
(asdf:load-system "mcclim/prepare-image")
(clim-extensions:prepare-for-save)
```

Then save as usual, with the native ports closed. Before the sample ran, the
check of `class-finalized-p` on `application-pane` failed. The test runs the
preparation twice and checks that the display function ran twice per call,
and that the ports, threads, file descriptors, shared libraries, command
tables, default styles, frame manager and server path have not changed.

No extra meter probes for these measurements. Each cell is the median in milliseconds
of three runs from new Lisps or three restarts from the same uncompressed core. The
application definitions were loaded after preparation or restart, not saved in the
core. Each run opens the keeper, small, rich, small and rich frames in that order.
The last column is the median of the five non-overlapping opening times summed in
each run. These exploratory measurements precede the SDL initialization and class
changes. We later found a stale foreign pointer on another machine. The SDL2
restart numbers describe the runs that finished; they are **not** evidence that
an image made before the restart fix is safe. Rebuild such images.

| Backend | Start | Keeper | Next small | First rich | Five opens |
|---|---|---:|---:|---:|---:|
| CLX | Fresh Lisp | 471 | 46 | 297 | 897 |
| CLX | Fresh Lisp, prepared | 134 | 15 | 92 | 312 |
| CLX | Saved | 409 | 44 | 252 | 799 |
| CLX | Saved after preparation | 172 | 27 | 118 | 397 |
| SDL2 | Fresh Lisp | 653 | 37 | 287 | 1,083 |
| SDL2 | Fresh Lisp, prepared | 300 | 16 | 113 | 520 |
| SDL2 | Saved | 566 | 28 | 273 | 972 |
| SDL2 | Saved after preparation | 344 | 21 | 146 | 599 |

**For saved images only.** In an ordinary Lisp, preparing cost 715 ms on CLX and
704 ms on SDL2, plus 58 and 55 ms to load the extra system from a FASL. We saved
only 585 and 563 ms across the five opens. In saved images the build pays that cost
once. The measured cores grew by 32 KiB in each case. Timings exclude starting the
Lisp and loading the application. One prepared SDL2 restart took 620 ms for the
keeper, the others 325 and 344; this is not a bound on the first pause.

The first menu did not get faster. The sample exercises a menu bar but not its popup
or input. Native mirrors and medium methods still have work to do. In a separate
profile on restart, CLX still spent 68 ms compiling effective methods and 41 ms
compiling constructors in the first window. A CLX medium needs a real display and
glyph set to draw; calling it on a null port would not exercise the native path.
The SDL2 software medium shares some code with RasterImage, but sending pixels to
its mirror needs the SDL window. Using a real display at image build time would also
bring in process, file, connection and foreign-library state. We did not try to save
that state. Do not bake SBCL's private, image-wide constructor and method caches into
application FASLs; those depend on the classes, methods and implementation in the
receiving Lisp. The application builder can exercise more of its own code headlessly
before saving if that code has no lasting side effects.

### Preparing a window on a real display

We tried this separately on the five-pane application described above.
We loaded one light backend and the preparation system, called the
no-argument function and saved the image. We compared that with a fresh
Lisp loading the same light backend without preparation. Both loaded
the compiled application after startup. Three trials per backend and
case on the same shared machine. Through first paint, CLX went from
1,152 to 521 ms process CPU (220 to 105 PCL compilations), SDL2 from
992 to 596 ms (236 to 124). The second window of the same class in the
prepared image took only 37 and 43 ms. The no-argument call cost 688
and 744 ms in the build.

For the next comparison, before saving we also opened a window on the
real backend under Xvfb. We let its normal command loop start, closed
it and destroyed the port. We checked that no ports or new threads
remained. In one case the window had the same panes and layout but a
different frame class, and we loaded the application after restart. In
the other, we loaded the application before saving and used its first
frame class. Three restarts per image in rotating order, median times
in ms. The clock still starts at `run-frame-top-level`, not at process
startup. These are exploratory measurements at `e3988824`, before the
window constructor changes, not measurements of the eventual API.

| Backend | Preparation | First wall | First CPU | First MB | PCL calls | Second CPU |
|---|---|---:|---:|---:|---:|---:|
| CLX-TTF | Null only | 514 | 535 | 128 | 105 | 44 |
| CLX-TTF | Also another class | 155 | 151 | 21 | 10 | 63 |
| CLX-TTF | Also the program's class | 74 | 75 | 8.6 | 1 | 45 |
| SDL2 | Null only | 636 | 696 | 144 | 125 | 52 |
| SDL2 | Also another class | 174 | 150 | 24 | 10 | 90 |
| SDL2 | Also the program's class | 120 | 88 | 12 | 1 | 49 |

For the other class we still saw nine compilations for
`redisplay-frame-pane` and one for `make-graft` on each backend. For the
program's own class only `make-graft` remained. It still has to connect,
create native resources and draw. The extra opening cost 883 or 961 ms
CPU for CLX, 666 or 756 for SDL2. Core sizes were 239, 233 and 233 MB
for CLX, 264, 279 and 279 MB for SDL2. The amount of unused space in a
saved core varies; this is not a measurement of retained objects.

### Preparing the program with `:server-path` and `:frame-class`

With a server path, `prepare-for-save` also runs a real command loop.
Without `:frame-class` it uses four text panes and an interactor. A class
name or a list of names selects the program's own frames instead. These
must work without extra initargs. We enqueue an event on the adopted
frame. The normal command loop redisplays the panes and starts reading
input before dispatching it. The caller waits for that event or the end
of the top level, calls `destroy-port` and joins the frame process. There
is a 30 second limit on the event wait and on the join. There is no attempt
to undo the program's own side effects. Do not save on error.

We repeated the three-image comparison with the implemented interface at
`16b669148`. Three restarts each, rotating the order, on another shared
machine. Medians, with the same paint boundary as above. Preparation CPU
includes the null sample in all three cases, one build per image.

| Backend | Prepare | Build CPU ms | First wall ms | First CPU ms | PCL calls | Second CPU ms |
|---|---|---:|---:|---:|---:|---:|
| CLX-TTF | No arguments | 793 | 696 | 589 | 100 | 46 |
| CLX-TTF | Server path | 1,550 | 150 | 117 | 10 | 60 |
| CLX-TTF | Server path and class | 1,561 | 104 | 68 | 1 | 48 |
| SDL2 | No arguments | 778 | 905 | 745 | 116 | 79 |
| SDL2 | Server path | 1,359 | 203 | 160 | 10 | 76 |
| SDL2 | Server path and class | 1,279 | 152 | 103 | 1 | 56 |

The first paint with the program's class took 67–74 ms CPU on CLX and
95–110 on SDL2. It allocated 8.6 and 12.2 MB. The first compilation was
for `make-graft`. In separate traces two more compilations on each
backend, for `handle-event` and `type-name`, fell after the last paint.
One no-argument CLX trial counted only 77 calls before that boundary.
Uncompressed cores were about 236 MB for CLX and 266 MB for SDL2 in all
three cases. These tests used Xvfb, not a window manager or Wayland.

The original function failed the new `scripts/test-prepare-for-save`
check with `invalid number of arguments: 2`. The first implementation
failed another check: `Started preparation before checking the server
path.` We now open the display before running either sample. With no
display, the check requires an error mentioning the display and compares
the same image state as for the null sample. The real-window tests also
check refusal of a live port, a frame that does not handle events, a
single class and two classes, and no new threads or ports left over.
They open the program's own window again after restart.

At `3a6fc2961` the quick image check passed all twelve restarts, both
headless checks and both live SDL2 save refusals. The separate FreeType
refusal passed. `scripts/test-light` passed both backends including the
upgrade from the saved image. `scripts/test-ends` passed 49 checks;
lint reported 1,215 files and 584 known findings. We did not build the
manual or test a standalone executable.

### Nothing left to compile for the first window

A prepared image still compiled when it opened the window that it had prepared, at `2415176f0`:

| Pointer | CLX-TTF | SDL2 |
|---|---:|---:|
| Inside of the window | 7 | 11 |
| Outside | 0 | 1 |

- `make-graft` meets the null port and then the native one. A generic function that meets a second
  class makes a cache for several classes then, but fills it at the next call, which was the one after
  the restart. The same happened to `read-frame-command` with a second class of frame. So the
  preparation opens two windows of its own before the program's now, each with a port of its own. The
  program's window is opened once, as before, since its code can have side effects.
- The events of the pointer, its cursor on SDL2 and the search for a presentation under it were never
  used. So the preparation moves the pointer into the window, does the search that a reader does when
  it starts to wait, and moves the pointer back. Where the window system does not let a program move
  the pointer, it goes on after a second.

Now nothing is compiled in any of these cases. `scripts/test-prepare-for-save program` makes an image
with only the call that the manual shows, for each backend, and counts what SBCL compiles while the
first window opens after a restart. It fails with a list if that is not zero. More calls before
saving would hide what one call leaves out: after two more on the null port, `make-graft` was not on
the list.

### What survives a save

Do not ship an SDL2 image from before the restart fix. No open windows are
needed to trigger the fault. With the backend loaded but unused, the first
request for display bounds on restart could fault in `sdl2::add-user-data`.
The binding allocates the event counter in foreign memory when it loads. An
address in the saved Lisp is not an allocation in the new process. There was
also a separate collision: the first new `SDL_RegisterEvents(1)` returned
32768, a code already assigned in the saved Lisp tables. Successful restarts
on another system did not establish safety.

The following inventory is for SBCL and the software SDL2 and CLX TrueType
backends, not application-owned foreign data.

- `cl-sdl2`, `src/events.lisp`: `*user-event-id*` is a foreign `SDL_atomic_t`.
  `*user-events*` holds pending data and reply queues. `*user-event-codes*`
  and `*user-event-types*` are Lisp tables, but the corresponding registration
  in SDL is process-local. Allocate an atomic at zero without reading or freeing
  the old address. Discard pending payloads, preserve the names (including an
  application's own), and register them again in order in both directions.
  Backend handlers dispatch on names. Applications too should use names, not
  numeric codes embedded in compiled code or other application state.
- `cl-sdl2`, `src/sdl2.lisp`: the binding's own `init` creates a foreign wakeup
  event and a message event code, main thread and channel. McCLIM calls the C
  initializer directly and starts its own loop. Reset the binding's wakeup,
  message, thread, channel and event-loop variables. The autowrap type tables
  and trivial-channels synchronization objects are Lisp data, not a second SDL
  event queue. The optional autowrap libffi cache is not a dependency here.
- `Backends/SDL2`: clients, the loop thread and the resource index are shared
  across ports. A live SDL2 port prevents saving. In the new process clear the
  manager index, old thread and loop flags, and the cached X display. Ports own
  the native windows, cursors, surfaces and other display resources. Xlib is
  loaded with `:dont-save` and its handlers installed when a window is watched.
  The saved image does not carry live displays, queued input or callbacks
  installed in the old X server connection into the new session.
- `Backends/CLX`: no persistent allocated C object was found at load time. The
  X connection and server resources such as glyph sets belong to an open port.
  This is not support for saving an open CLX connection. The SDL2 save check
  does not change CLX behavior.
- The optional FreeType backend is not part of this configuration. Fontconfig
  initializes its foreign `*config*` lazily. `cl-freetype2` creates `*library*`
  and the callback structure `*outline-funcs*` at load time. Later face,
  character set, shaping and glyph caches can also contain native state.
  Saving these objects is unsupported.

SBCL reopens shared libraries before calling initialization hooks. Restoring
SDL2 before application hooks proved necessary but not sufficient. An application
hook that ran before the logging library's own hook faulted as the new port
started logging. The save hook puts log4cl's console restoration first, then
the SDL2 reset, then the remaining hooks, including those added after loading
the backend. SDL event registration needs no display; the first port, not the
restart hook, starts video. The libraries still need to be available at runtime.
No ASDF load is required on restart.

On `0a7724e9`, `scripts/test-prepare-for-save` built an image after loading both
backends and another after using and destroying both ports. For **each** image:
headless startup and event registration passed, ten CLX and ten SDL2 restarts
passed, and a save with a live SDL2 port was refused. Each restart opened two
windows and handled a queued CLIM event. SDL2 also round-tripped a user event;
two of its ten restarts opened windows in application hooks registered before
and after backend loading. The `freetype` case checked the diagnostic at port
type lookup after restart; previously the lookup succeeded with a stale
library handle. The shorter CI command `scripts/test-prepare-for-save --quick`
ran three restarts per backend and image on `b1583346`, passing 12/12, plus
the headless checks and live-port refusals. `scripts/test-prepare-for-save
freetype` passed too. These tests do not cover OpenGL, other Lisps or
application-owned native handles.

With the class changes in `87c46902`, a separate check loaded the preparation
system and SDL2, ran `prepare-for-save` and `prepare-classes`, then saved. After
restart, constructing the sample frame twice made zero calls to `walk-classes`,
including on the first construction.

## What stays in the heap

At `f8044462` we saved a fresh SBCL 2.6.8 image after loading just one
light system, without calling `prepare-for-save`. We restarted it under
Xvfb. These are **dynamic space in decimal MB after two full collections**,
not core file size, process RSS, foreign memory or X server resources.
The first row precedes loading the probe and defining the test frame.
The remaining rows are successive checkpoints in one process per backend.

| Checkpoint | CLX-TTF | SDL2 |
|---|---:|---:|
| Light system loaded | 61.91 | 68.36 |
| With probe and frame definition | 62.47 | 68.78 |
| First five-pane frame open | 67.05 | 75.32 |
| One more opened and closed | 67.28 | 75.54 |
| 100 more opened and closed in all | 67.33 | 75.58 |
| 10,000 lines in a pane | 82.62 | 90.75 |
| After `window-clear` | 67.76 | 76.01 |
| After another 10,000 lines and clear | 67.76 | 76.01 |
| 50-row table, after ten incremental redisplays | 68.81 | 77.05 |
| After 1,000 redisplays | 68.57 | 76.80 |
| After 5,000 | 68.81 | 77.06 |
| After 10,000 | 68.58 | 76.81 |
| After 15,000 | 68.81 | 77.06 |
| After 20,000 | 68.62 | 76.83 |

The first frame stayed open. It had four application panes and an
interactor at 800 by 600. All frames ran their usual command loop. Each
additional frame handled a queued event before we asked it to exit,
joined its process and checked that it was disowned. Weak pointers to
all 100 frames, their top sheets and one pane each were empty on both
backends. One finished thread object remained on each. `search-roots`
found it in SBCL's list of joinable threads, not a list of frames.
Three Lisp threads were running, as for the first window. Open file
descriptors stayed at nine on CLX and ten on SDL2, returning to six
when we closed the first window and its port.

On the frame thread we wrote numbered lines with output buffered and
end-of-page action `:allow`. The history held 10,000 records, then zero
after clearing. The second cycle left only 128 more bytes on CLX and 256
on SDL2. We used a different pane for incremental redisplay. Each row had
three text cells and a rectangle. A pass changed one string, rotating
through the rows, and forced frame output. The row bodies ran 20,050
times: 50 initially and once per pass. **The heap did not grow with the
number of redisplays.** Cumulative allocation, including the probes, was
17.80 GB on CLX and 17.90 GB on SDL2. That is about 890 and 895 KB per
pass, mostly garbage rather than retained records.

### What the object counts show

We repeated the first part with 500 more frames, a fixed ring of weak
pointers for the last 100, and 1,000 redisplays. For this check we walked
the allocation bitmap across dynamic space. On this mark-region build of
SBCL the ordinary heap walk missed some objects, including known live
rows. We also counted the records directly through the output history.
Object sizes below do not include unused space on partially filled pages.

* Opening the first window added about 60,000 conses, 12,000 strings,
  7,200 closures, 1,200 PCL caches and 2,400 fast method calls on each
  backend. SDL2 also added 1.93 MB of 32-bit pixel arrays. One 800 by 600
  image alone takes 1.92 MB. These costs did not repeat with each frame.
* Between frames 100 and 500 the net size of objects grew by 112 bytes
  on SDL2, but **26,016 bytes on CLX**. Of that, 19,104 bytes were 398
  more `xlib:window` objects, including 200 in the last 200 frames.
  A dead frame need not mean a dead window entry.
* Each line had a text record, a drawing record, a cursor and an entry in
  the spatial index. After clearing, no lines remained. The empty index
  still had room for 10,444 keys and held 274,512 bytes of hash table
  vectors, up from 224 bytes. We also found 130 more glyphs and 278 more
  outline control points. A second batch left the same object counts and
  sizes. This is capacity for reuse, not another copy of each batch.
* At passes 100 and 1,000 the history contained 50 row records, 200 cell
  records and 51 updating records. The only net increase in the heap
  walk on either backend was a semaphore, its mutex and a wait queue
  (128 bytes in all). The probe itself uses a semaphore to wait for the
  frame thread.

### Which X objects stay

We repeated the CLX test without an event thread. After each action we
waited for the server and handled pending events. We counted entries in
the display's resource map, not just calls to make and free resources.

* 500 five-pane frames left 500 windows. A search from a weak pointer
  led through a vector of the resource map to the live display.
* With a further frame open, 500 eight-item menus closed with Escape
  left another 500 windows and **1,500 plain drawables**. A menu used
  three successive pixmaps for its back buffer as it changed size.
* We drew 500 patterns, every other one containing a tiled pattern.
  After each 100 we collected garbage and freed the collected resources
  on the drawing thread. The map held four pixmaps after each batch,
  none after closing the last frame. In all, 4,004 pixmaps, 7,005 graphics
  contexts and 4,005 pictures were made and as many freed. The number
  of cursors stayed at 25.

`destroy-window` removed the id. Decoding a later `UnmapNotify` for
that id put a new `xlib:window` in the map. It had no sheet. `DestroyNotify`
found it there. Likewise, the replies to `CopyArea` (`NoExposure` and
`GraphicsExpose`) put the three freed pixmap ids back as `xlib:drawable`.
These are Lisp objects, not live windows and pixmaps on the server. But
CLX skips occupied ids when choosing the next one. Forcing the allocator
to try a released id **before** event decoding also showed why removing
an id unconditionally would be wrong: the old event then named the new
window or pixmap.

The `port-reopen` replay failed before the change with `Late events put
(XLIB:WINDOW XLIB:DRAWABLE XLIB:DRAWABLE) back into the resource map`.
The CLX handler now checks events without a sheet. It forgets an unmarked
window on a server destroy notification or a plain drawable on a copy
notification, only if the map still holds that very object. Creation marks
our windows under the same display lock, before attaching a sheet. This
neither sends another request nor changes how live windows are painted.

At `9ba14d649`, the replay passed on both backends and on CLX with
Openbox. It checks reuse before and after decoding, and a notification
before the new window gets its sheet. The 500 frames, 500 menus and 500
patterns left **no** window or drawable entries after closing the last
frame, down from 2,501. The allocator could reuse the old id after the
events. The backend suite at seed 6550 passed 245 checks, skipped 73 and
failed none. Lint passed with 564 known findings in 1,227 files. We forced
id reuse rather than running until the counter wrapped naturally.

### How much a cached row costs

We compared three cases in the same five-pane frame: no change, a change
to row three in view, and a change to the last row out of view. Each
case warmed up three times, then ran 60 times for 50 rows or ten times
for 500. The table displayer ran once per pass. The row bodies ran zero
or one time per pass as intended. Here are mean **KB allocated per pass**
without profiling hooks, including forcing the output.

| Backend | Rows | Unchanged | Third row | Last row |
|---|---:|---:|---:|---:|
| CLX-TTF | 50 | 829 | 985 | 866 |
| SDL2 | 50 | 832 | 990 | 870 |
| CLX-TTF | 500 | 8,343 | 8,421 | 8,311 |
| SDL2 | 500 | 8,336 | 8,443 | 8,281 |

Ten times as many unchanged rows cost ten times as much: about 16.7 KB
per row. Wrapping groups of functions and subtracting nested calls changed
total allocation by less than 2%. The process counter advances in blocks,
so the shares are approximate. For a visible change in 500 rows on either
backend, moving the 499 reused rows in `compute-new-output-records/update-parent`
cost about 2.8 MB, closing text records another 2.8 MB, comparing places
and drawing order 1.35 MB, laying out the table 0.59 MB and inserting it
0.58 MB. Repainting cost about 0.12 MB, much as for 50 rows. Neither
unchanged case repainted the pane.

Only one text record actually opened and closed for 500 unchanged rows:
it held the entire table. Placing the table on the line moved it from
(0, 0) to (5, 5). The next pass moved every kept row back by (−5, −5).
At `9ba14d649`, including the change to table placement in `92c65d5b`,
no text record opened for unchanged rows. The table now moves by (5, 5)
in `format-insert-table` itself. A pass no longer moves the whole table by
(0, 0) first, but still moves every row twice in opposite directions.
The two moves each cost about 2.8 MB for 500 rows. In 50 and seven passes
respectively, unchanged 50- and 500-row tables allocated 0.77 and 7.74 MB
per pass on CLX, 0.77 and 7.70 MB on SDL2. With the third row changed the
figures were 0.92 and 7.84 MB on CLX, 0.93 and 7.87 MB on SDL2.

### Two costs of moving the records

`0c5adc504` stops making an old bounding rectangle for each displayed
record that moves. The two methods that tell an updating record it has
changed passed the rectangle along or ignored it. Neither read it. The
new test first failed with `Made 20 rectangles moving 20 drawings`. It
also checks that the group still marks the cached row as modified.
This is separate from the old bounds in the public difference set.

`0a6e5ac2d` stops moving the children of a compound record when both
offsets are exactly zero. The new test counted a move of a child when its
parent had stayed put. It also checks moves in one direction at a time,
including a fraction. Setting a 50-row table to its current position used
to call 1,101 position setters. Now it calls one. A redisplay of that
unchanged table used to make 1,100 rectangles just to tell the ancestors
about moves. Now it makes none for that purpose. The 100 rectangles for
recomputing page regions are still made.

We compared `5e2a48e0` with both changes, three pairs per backend,
reversing the order in the second pair. Each run started a fresh Lisp
from an unprepared light image under Xvfb. After three warmups we
redisplayed 500 rows 20 times per case, forcing frame output each time.
These are medians of the three per-pass means on a shared machine,
including collection. The changed row was the third, in view.

| Backend | Changed rows | MB allocated | Process CPU, ms | Elapsed, ms |
|---|---:|---:|---:|---:|
| CLX-TTF | 0 | 7.67 → 4.34 | 55.3 → 50.5 | 54.4 → 51.4 |
| CLX-TTF | 1 | 7.84 → 4.52 | 57.4 → 47.5 | 56.4 → 49.0 |
| SDL2 | 0 | 7.68 → 4.36 | 55.8 → 48.3 | 54.8 → 49.4 |
| SDL2 | 1 | 7.85 → 4.55 | 59.1 → 56.0 | 58.2 → 68.8 |

Allocation fell by about 43%. Timing was less consistent. For example,
the last row ranged from 56 to 76 ms elapsed before and 44 to 83 ms after.
The two changes do not eliminate the two opposite moves. At 50 rows,
100 passes allocated 0.76 → 0.43 MB per pass unchanged and 0.92 → 0.59 MB
with a change on both backends. We compared window pixels for the initial
table and after widening, swapping, removing and adding rows. All 30 pairs
of RGB hashes matched.

### What takes 50 ms when no row changes?

At `e45560e6` none of the 500 cached row bodies ran. Reading a row's
entry in the actual 500-key hash table, checking completeness and calling
its cache test took 0.06 µs on CLX-TTF and 0.09 µs on SDL2. Reading the
stream cursor and the saved start and end and advancing the cursor by the
difference brought that to 0.51 and 0.61 µs. These are medians of three
loops of 250,000 hits in the frame process. Neither loop allocated a
measurable amount. This is a control, not a way to redisplay a document:
it omits even attaching the rows to the new table. A full pass took about
100 µs and 8.7 KB per row, including the work shared by all rows.

We sampled the frame process with SBCL's statistical profiler on the same
unchanged table. In 260 passes in CPU mode it collected 2,879 stacks on
CLX-TTF and 3,656 on SDL2. In 160 passes in allocation mode it collected
23,957 and 23,897. The table assigns each sample to one part of the call
stack. The last column scales the mean CPU share to a 50 ms pass. It is
not a separate timer. Allocation samples mark allocation region refills,
not objects or exact byte counts.

| Call and caller | CPU %, CLX / SDL2 | Allocation %, CLX / SDL2 | ms of 50 |
|---|---:|---:|---:|
| Move rows back in `update-parent` | 25.1 / 24.0 | 30.6 / 30.3 | 12.3 |
| Move table forward in `format-insert-table` | 22.9 / 23.5 | 21.8 / 21.8 | 11.6 |
| Position setters with the caller missing | 2.9 / 2.1 | 9.1 / 9.0 | 1.3 |
| `map-over-updating-output` to mark old records and set the status of hits | 7.2 / 8.2 | 0.2 / 0.2 | 3.8 |
| Other work in `invoke-updating-output`, including reparenting | 5.1 / 5.5 | 0.6 / 0.6 | 2.6 |
| `make-table-array` and `layout-cell-grid` in `adjust-table-cells` | 5.9 / 5.7 | 6.7 / 6.5 | 2.9 |
| `tree-recompute-extent-aux` after layout | 8.2 / 8.9 | 0 / 0 | 4.3 |
| `shown-places` before and after computing the new output | 11.4 / 11.7 | 18.3 / 18.5 | 5.8 |
| `changed-places` and `drawing-order-kept-p` in `compared-region` | 3.2 / 3.0 | 9.6 / 9.7 | 1.6 |
| `incremental-redisplay`, mostly sheet notifications | 4.0 / 4.4 | 2.5 / 2.5 | 2.1 |
| Other, including incomplete stacks | 4.1 / 3.0 | 0.7 / 1.0 | 1.8 |

`map-over-output-records-1` for sequences appeared on 79% of CPU stacks,
but only 7% ended there. Its callers included the compound position setter,
the extent walk and both walks of the drawings. SBCL's PCL dispatch and
slot routines in `dlisp3` and `braid` accounted for about 29% of CPU,
17 percentage points under position setters. These shares overlap the table.
Constructing translations accounted for 28% of allocation samples, growing
hash tables for 11% and `same-place-p` for 8%. The latter used `every` on
four coordinates for each of two directions and once more for drawing order.

### Lay the table out at the cursor

`122f849d1` starts the table body and the grid at the insertion point. A
cached row now starts where it did on the preceding pass. The table still
sets its final position, but no longer has to move every row to get there.
In the 50-row example that leaves 201 position setters instead of 2,401
and no page regions rebuilt for the moves, down from 100. Rows and cells
still start with a local cursor. See the note on mixed text and graphics
in [the differences from Genera](../parity/synthesis/divergences.md).

Keeping only the table body's cursor at zero did not work. When a cached
table moved down three units, a kept row's saved start and end read 0,3
instead of the 0,0 of a fresh display. The regression for a cached table
that moves caught it. With the body and grid at the same point, the new
checks also cover a sideways move with a line break inside a kept row or
cell, a nested table, `:move-cursor nil`, pending text and a slanted sheet.
Before the change three rows made three unnecessary moves on insertion.

One short pair per backend on a shared machine, with the two versions of
`table-formatting.lisp` loaded from source in separate restarts of the same
light image. CLX-TTF ran the old version first, SDL2 the new one first.
These are means of 15 passes after three warmups, 500 rows, including
collection. The row bodies ran zero times or once per pass as intended.

| Backend | Changed rows | MB allocated | Process CPU, ms | Elapsed, ms |
|---|---:|---:|---:|---:|
| CLX-TTF | 0 | 4.35 → 1.80 | 49.5 → 22.5 | 48.9 → 21.8 |
| CLX-TTF | 1 | 4.52 → 1.97 | 50.6 → 23.1 | 50.0 → 23.1 |
| SDL2 | 0 | 4.36 → 1.80 | 54.1 → 26.8 | 53.7 → 26.1 |
| SDL2 | 1 | 4.51 → 1.96 | 49.7 → 25.3 | 50.3 → 25.8 |

The five comparisons on each backend matched for window pixels, record
classes and edges, start and end cursors, saved margins and the final cursor.
One pair does not measure the spread of the timings.

Review found two more cases after this measurement. A narrow first cell
aligned right in a column of width 21 left a gap of 16. Using the visible
corner as the grid origin added another 16 on each adjustment. The table
now remembers both the corner and the gap. It also moves both far margins
with the page and finishes pending text there, so a border around a row or
text between rows has the same space as before. One limitation remains:
when a kept multiline body outside the rows moves with the table and is
later redisplayed on its own, it can still use the old left margin.

## Opening a window that scrolls

This is a separate test of opening and closing an **additional** window,
not the first window in a Lisp. `Tests/speed/actions.lisp` opens an 800 by
600 window with a menu bar, two application panes and an interactor. Each
application pane writes 20 lines. The port is already open. We ran the port
in the calling thread as `scripts/compare-speed` does. The following figures
come from probes on a shared machine, not the desktop comparison.

The SDL2 software renderer allocated about 106 MB of Lisp storage. This was
not 50 copies of a pixel buffer. There was one 100 by 100 image and one
800 by 600 image, 1.96 MB of 32-bit pixels in all. The 17 surface updates
allocated next to nothing on the Lisp heap. One native exposure accounted
for about 2.3 MB. Nearly 99 MB went into initial redisplay before that.

The smaller the window, the worse it could get. A 400 by 300 window took
138 MB, a 1200 by 800 one 23 MB. At 800 by 600, changing only the number
of lines in each pane from 10 to 18, 20 and 22 raised allocation from
8 to 80, 106 and 151 MB. The CLX run with 20 lines took 2.7 MB. On CLX
we counted one call to `scroll-extent`, on SDL2 thirteen. On SDL2 there
were 18 repaints of viewports through sets of rectangles. The scroll
exposes strips of the window. The background fill tested membership in the
set for every pixel in the enclosing rectangle, including the gap between
the strips. Each test adds a fractional offset to both integer coordinates.
The 308 fills through sets took 77.5 MB; 435 through single bounding
rectangles took less than 0.1 MB. Another 17.7 MB went into filling paths,
including repainting the scroll bars. The numbers for nested operations
such as scrolling and filling must not be added together.

Why the extra scrolling? The speed test's `:clx` uses X server fonts, not
`:clx-ttf`. With server fonts the cursor advanced 11 pixels per line, ending
at y = 225 in a viewport 368 pixels high. With SDL2 the advance was 25 and
the last position 505 in a viewport about 362 pixels high. Lines 15 to 20
scrolled in **both** panes. That accounts for all twelve extra calls. The
CLX TrueType port at the display's 100 dpi scrolled seven times per pane.
At 96 dpi on both TrueType ports, all six scroll positions per pane agreed
exactly. In every case, each of the two panes forced output and checked
layout 20 times. None called `finish-output` in the display function. The
fill change does not alter the font, the layout or the number of scrolls.

`fill-image` now uses the disjoint rectangles of a normalized set. This
matters with overlapping source rectangles: drawing a pixel twice could
undo a flip or change a translucent color. We keep the original bounding
box for the mirror to flush. The former membership test samples just past
the pixel center, by 1/1024 of a pixel. A single rectangle uses the exact
center. Where an edge between those positions could change the answer we
keep the old membership test. The vector antialiasing code and glyph mask
code are unchanged.

A probe on `b9aa10cd` brought the 308 fills down to 0.48 MB altogether.
Opening and closing the window went from 106.4 to 29.2 MB and from 349 to
133 ms of processor time in the two runs. At 400 by 300 the allocations
fell from 137.7 to 37.3 MB. At 1200 by 800 the change was small, 22.7 to
22.5 MB. Processor time on a shared machine varies; it is the drop in
allocation at the smaller sizes that identifies the removed work.

### Checks

Before the change `scripts/properties --suite render --seed 6530` reported
`31457280 bytes for twenty fills through two strips` in a 128 by 96 image.
The property and its pinned case failed. On `b9aa10cd` the same command
passed 72/72. The pixel check compares randomized sets of fractional and
overlapping rectangles with the original membership test at each pixel,
including opaque, translucent and flipping inks. It also checks that the
returned dirty region covers the changed pixels. Pinned cases include edges
at and just before the offset sample. `--planted` at seed 6530 reported
`defects=23 pinned=23 random=21 left-out=0`. Painting the strips twice
failed the pixel comparison. Going back to membership tests on every pixel
failed the allocation check.

After changing the inner call to pass the four edges directly and merging
the intervening changes, `31484a01` passed 72/72 at seed 6531, with no skips.
The 800 by 600 case allocated 29.8 MB and used 128 ms of processor time on
that run. `scripts/lint` reported 1,162 files and 584 known findings. We did
not repeat the full unit or GUI suites for this change or measure this case
on an isolated machine.

### What was left after filling strips

For a fairer comparison, we measured the same test on the TrueType backends
again, this time with matching font resolution. Five opens after warmup on
`1f1b6cef`, medians. Processor time is that of the Lisp process. It includes
the SDL2 software rasterizer but not the X server, which does some of the
work for CLX. The counts come from an additional instrumented open.

| Backend | Font dpi | Allocated, MB | Processor, ms | Scrolls | Scroll bar repaints |
|---|---:|---:|---:|---:|---:|
| CLX TrueType | Display, about 100 | 10.49 | 59.6 | 15 | 39 |
| SDL2 | Default, 96 | 29.85 | 134.2 | 13 | 35 |
| CLX TrueType | 96 | 9.47 | 52.5 | 13 | 35 |
| SDL2 | 96 | 29.81 | 116.0 | 13 | 35 |

At equal resolution the scroll bars accounted for 1.63 MB on CLX and 19.36
on SDL2. Inside those repaints the software renderer filled 560 paths, 490
quadrilaterals and 70 triangles. None of the quadrilaterals could be
replaced by an axis-parallel rectangle. After transformation, 350 had two
oblique edges, 56 had three and 84 had four. The bevels join at slanted
edges. `map-edge-coverage` alone accounted for
17.92 MB. Preparing its scratch rows took 2.00 MB of that. None of the
vectors had to grow. The window surface was updated 17 times; copying the
45 changed rectangles took about 9 ms and no measurable Lisp allocation.

The edges are stored in arrays of double floats. The problem was passing
those numbers to separately compiled functions. SBCL's compiler notes show
conversions from floats to pointers. A narrow bevel with two long edges
allocated about 154 KB at height 400 and 306 KB at height 800 even though
the row was the same width. In a separate experiment, compiling the file
as a block reduced the 400-pixel case to 46 KB and the whole window to
18.8 MB. Inlining just five helpers left 73 KB and 20.8 MB. Inlining eight
helpers brought those figures to 9.6 KB and 14.5 MB. The last option kept
the ordinary build and the same arithmetic. In this experiment compiling
this one file cost about 0.85 s more and the compiled file grew by 36 KB.
The whole window still took about 120 ms of processor time in these trials;
the saving was mainly in allocation. Block compilation was not used.

Before the inline declarations, the render suite at seed 6532 reported
`3071744 bytes for twenty narrow bevels`. The new property and its pinned
case failed. The other 72 checks passed. On `67ae5c0b` the same run passed
74/74, with no skips. At the same seed, both the pin and the first random
trial caught `render.coverage-collects-pixels`, which saves each pixel in a
list. We ran just that planted defect (`--share 5/24`). Lint reported 1,170
files and 584 known findings.

We also compared the new coverage code with the original on 1,000 random
sets of contours, each with the odd-even and nonzero winding rules. The
cases included fractional coordinates, rotation, clipping to the image and
30 contours in a single pixel. At seed 6533 the 2,000 arrays of alpha values
(3,840,000 bytes) and their returned bounds agreed exactly. The bevel still
covered 800 pixels. In this check, 100 successive fills averaged 154,624 bytes
per bevel before and 6,881 after.

With both TrueType ports at 96 dpi, five more opens on `67ae5c0b` gave
medians of 14.64 MB and 120 ms of processor time on SDL2, 9.47 MB and 46 ms
on CLX. The 560 vector fills on SDL2 took 2.88 MB, of which 2.20 MB was in
`map-edge-coverage`. Creating the rows now accounts for 1.80 MB of that.
There is no longer a large allocation per row of a long edge. Repainting
scroll bars repeatedly and updating layout after each line still cost time.
We did not change how often those operations run. We did not repeat the full
unit or GUI suites for the inlining change.

### Opaque rectangle fills

Where did the remaining difference go? On `d93b27ea`, seven warmed opens
of the same 800 by 600 window at 96 dpi averaged 135.7 ms of processor time
on SDL2 and 60.1 ms on CLX-TTF with probes installed. Subtracting nested
calls, drawing accounted for 50.7 ms of the difference. SDL2 spent 31.1 ms
on rectangle fills, 19.7 on vectors and 1.5 on glyph masks. The 35 scroll
bar repaints cost 33.5 ms against 12.2 on CLX, including their drawing.
Copying 3.12 million pixels into the SDL surface cost 7.9 ms; presenting it
17 times cost 1.35 ms. The X server's time is not included. There was no
separate SDL thread in this test. With a separate thread, three waits for
replies took 4.7 ms elapsed but only 0.05 ms of processor time on average,
not counting the extra requests to drain the queue for the measurement.

Counting the clipped rectangles on `1126fd1b` gave 18,942,283 writes to
480,000 pixels, or 39.5 writes per pixel. These counts include the bars'
backgrounds, arrow boxes and thumbs, but not vector shapes or glyphs.
The two vertical racks alone accounted for 5,131,442 writes. A repaint
starting at a child can paint the backgrounds of all its ancestors first.

| Cause | Calls to `handle-repaint` | Calls to `fill-image` | Pixel writes |
|---|---:|---:|---:|
| Enabling the window | 24 | 56 | 3,577,824 |
| Layout after output | 175 | 323 | 2,617,747 |
| Scrolling | 168 | 352 | 5,045,136 |
| Other initial redisplay | 29 | 29 | 4,123,752 |
| First exposure | 24 | 56 | 3,577,824 |

The rectangular clip was already applied once. On SBCL, a solid color
now goes into the pixel storage vector with one `fill` per row when at
least 16 pixels remain across. In a trial, doing this for a single column
made a 200-row fill slower, from 1.16 to 2.80 microseconds. Narrow rows,
nonrectangular clips and other inks keep the old loop.

A separate processor-time check compared nine alternating batches of 24
solid 800 by 600 fills with a copy of the old loop. Before the change it
failed the target of less than 65% of the reference time (78.1%). On
`51f0c6f5` the median fell from 686 to 156 microseconds (22.8%). In nine
alternating pairs of opens the median time in `fill-image` fell from 31.94
to 14.01 ms; the whole open and close went from 128.59 (123.42–134.98) to
104.99 (94.60–113.38) ms. These are shared-host measurements, not a timing
threshold in CI. The full arrays and dirty bounds agreed after each of
816 fills. The render suite passed 77/77 at seed 6540. Both the offset pin
and trial 3 caught a missing last column in the planted check (`--share
15/25`). We did not repeat the full unit or GUI suites for this change.

### Reusing the image on first exposure: considered, not built

On `c7febb97` the first SDL2 exposure of the 20-line window caused 24
calls to `handle-repaint` without changing a single RGB pixel. Could the
backend just present the window surface again? On Xvfb that gave the same
picture, until we deliberately cleared the native surface before handling
the exposure. The mirror still reported no pending changes, but all 480,000
pixels were wrong. `SDL_UpdateWindowSurface` alone showed a blank window.
Copying the full Lisp image to the surface again before presenting it
restored the original picture, with and without an SDL event thread.

SDL invalidates the surface on resize and may change its pixel buffer on
presentation. The backend also clears the surface when showing a window.
In the threaded run the exposure arrived while the application was still
painting. To omit a repaint we would need to know that the current mirror
image had been painted in full, without failure, at the current size. An
empty list of dirty rectangles does not establish that. This experiment
says nothing about GL buffers, restoring a minimized window or later
exposures.

In nine interleaved trials, copying the image instead of repainting reduced
median open and close CPU time from 103 to 94 ms without an event thread
and from 96 to 87 ms with one. The ranges overlapped in both cases. We
kept the repaint rather than add state to track image validity for that
saving. Avoiding covered backgrounds would reduce the cost of both paints.
