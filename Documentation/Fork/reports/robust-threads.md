# robust-threads: stress with real threads

Brief 6.3 of `Documentation/Fork/plans/properties.md`, and the error that
`robust-faults.md` had "Seen once". Tests and pins only; the product is unchanged.

- New suite `mcclim.properties.threads`, in `Tests/properties/robust/threads.lisp`,
  `thread-planted.lisp` and `thread-regressions.lisp`. `scripts/properties` and
  `scripts/properties --planted` run it by default.
- The error seen once is explained: two processes that make a text style at the same time
  damage `*text-style-hash-table*`.
- 10 known failures: 8 shared tables without a lock, one timer that wakes nobody, and one
  that needs no threads (`sheets.reports-keep-inner-windows`). The first 9 are fixed, see
  "Fixed on `w/fix-threads`". The last one is fixed too, see "Seventh round" in `fix-port.md`.
- Concurrent queues, port lock, selections and the isolation of two frames held.

## For applications

- **The size of a pane after a change of its space.** Only one process at a time lays out a
  frame. If another one asks meanwhile, the call returns at once, and the pane still has its old
  size, or one in between. The final size comes later, from the process that runs the layout. To
  get it, define an `:after` method of `note-sheet-region-changed` for the pane: it runs for each
  new size, the last one included, in the process that runs the layout. Or let only one process,
  that of the frame, change the space: then the layout is done when the call returns.
- **A pane that asks for a layout in each layout** gets 20 repeats and a warning.

Details are in "Two processes lay out one frame".

## The error seen once

"Unsafe concurrent operations on #<HASH-TABLE :TEST EQL :COUNT 9>" on CLX, with two
frames on one port.

**Cause.** `make-text-style`, `Silex/drawing/text-style.lisp`, looks into the global
`*text-style-hash-table*` and adds what is missing, without a lock. Every frame draws with
it. If two processes insert at once, SBCL may count both insertions and store one. Nothing
is signalled then. The table is damaged from that moment, and fails later, each time it has
to grow for a new style. So the message comes late, from one process, and comes again.

**Evidence.**

1. SBCL 2.6.8, `target-hash-table.lisp`: a small EQL table signals this message from
   `grow-hash-table` when its count differs from its number of used places. In a scratch
   program two threads damaged 2410 of 137636 new tables that way. One thread with a
   garbage collection every millisecond damaged none of 310002.
2. A replay of two frames that recorded the writers of every table found three EQL tables
   that both processes, or a process and the start of the program, had written. The other
   two are far larger than 9 entries. The table of text styles had 8 places and 6 entries.
3. The original input uses 6 text styles up to its first `Report`. `Fail display`, where
   the original run failed, needs 4 more, so the table must grow just there.
4. In a copy of `fault-two-frames`, two threads made those 6 styles with
   `make-text-style` until one insertion was counted twice (812 attempts). The rest of the
   replay was unchanged. It passed `CLEARED 1` and the first `Report` and then failed while
   `Fail display` was typed, with the same message, `:COUNT 9`, on the same table each
   time. The backtrace goes from `make-text-style` to `grow-hash-table`.

**Not explained.** The original run also had "is not a child of" an updating output record,
between two of these errors. The copy did not show it. An error in the middle of
redisplay may well leave such a record, but that is a guess.

The original log has no backtrace, so the identity of its table is inferred from the four
points above, not read from it.

**What is right.** A lock around the lookup and the insertion. A synchronized table is not
enough: two processes could still get two objects for one style, and the comment in that
file promises EQL styles.

## Do not reproduce this with a stress test

SBCL compiles table operations with safety 0. Four threads that used an unsynchronized EQ
table, the font mappings of a port, ended the Lisp with memory faults and "GC invariant
lost" within 10 runs. In an application the same defect can therefore crash the image, not
only signal an error.

The properties for shared tables avoid it. They replace the three functions that a table
keeps for lookup, insertion and removal. The first writer waits until another thread
arrives or no other thread can run. The real operations then run one after the other. So
the pins do not depend on timing: see the hit rates.

## Known failures

Property names are without `threads.`.

| Known failure | Table or place | Cause | What is right |
|---|---|---|---|
| `shared.text-styles` | `*text-style-hash-table*`, global | `make-text-style`, `Silex/drawing/text-style.lisp:128` | Lock lookup and insertion |
| `shared.extended-text-styles` | `*extended-text-style-hash-table*`, global | The same function | The same |
| `shared.text-style-mappings` | `port-text-style-mappings`, one for each port | `text-style-mapping :around`, the same file, line 278 | Lock, or a synchronized table |
| `shared.fonts` | `text-style-cache` of a TrueType port | `text-style-mapping`, `Extensions/fonts/mcclim-native-ttf.lisp:648`, looks before it takes `*zpb-font-lock*` | Look inside the lock |
| `shared.glyphs` | Four glyph tables of each font | `font-glyph-info`, the same file, line 401 | Lock, or synchronized tables |
| `shared.cursors` | `port-cursors` | `set-sheet-pointer-cursor :before` and `destroy-mirror :after`, `Silex/windowing/ports.lisp:724, 750` | Take the port lock |
| `shared.gestures` | `*gesture-for-pointer-documetation-cache*`, global | `gestures-for-pointer-documentation`, `Toolkits/CLIM/extended-input/gestures.lisp:187` | Lock, or a synchronized table |
| `shared.translators` | Cache of each command table | `find-presentation-translators`, `Toolkits/CLIM/presentations/translators.lisp:290` | Lock, with the `clrhash` for a new generation inside |
| `queue.timer-wakes-reader` | `queue-schedule :around` on `concurrent-queue`, `Silex/windowing/queues.lisp` | It does not notify `queue-processes`. A process that already waits in `event-read`, or for a later timer, sleeps on | The new timer ends the wait, as `queue-append` does |

The last one matters for `schedule-event` from another process: the event arrives only when
some other event wakes the frame. A frame that schedules an event for itself is not
affected, because it computes its waiting time afterwards.

`sheets.reports-keep-inner-windows` is a defect of a single process that this suite found.
A window lies inside another inner window. The outer one is moved and made smaller, and the
server reports the old and the new geometry of both. The inner sheet stays 38 wide instead
of 40. Cause: `%configure-inner-sheet`, `Silex/windowing/sheets.lisp:895`, changes a sheet
by the difference from the last known geometry, so that old reports cancel out. But an old
report about the outer window puts the outer sheet back for a moment, and the port then
asks for a new geometry of the inner window. After that the differences do not cancel.
Right: the last report leaves both sheets as the program set them. `fix-sheets.md` says that
no backend sends these reports for inner windows today, so no user sees it. The serial
property `sheets.events.distribution` has the same reports but does not compare regions.

Each of the 9 others passed 10 of 10 runs with a trial fix in a scratch image: one lock around
the function, or a notification after `queue-schedule`. So the pins will report "Unexpected
success" when the product is fixed.

## Fixed on `w/fix-threads`

Nine of the known failures are fixed. Their pins are normal cases now, and each has a
planted defect that undoes the fix. The first five:

| Property | Fix | Planted defect |
|---|---|---|
| `queue.timer-wakes-reader` | `queue-schedule` notifies `queue-processes` under the lock of the queue, after it has released the lock of the schedule | `schedule-wakes-nobody` |
| `shared.fonts` | `text-style-mapping` of a TrueType port looks inside `*zpb-font-lock*`. `invalidate-port-font-cache` takes that lock too | `fonts-are-found-without-the-lock` |
| `shared.translators` | A lock for the caches of all command tables. It is held only while the table is used, never while presentation types are compared. A result is kept only if no translator was defined meanwhile | `translators-are-cached-without-a-lock` |
| `shared.cursors` | The table is synchronized | `cursor-table-is-not-synchronized` |
| `shared.gestures` | A lock for the cache, also taken by `add-gesture-name` and `delete-gesture-name` | `gestures-are-cached-without-a-lock` |

- The cursors do not use the port lock. On SDL2 a frame may hold that lock while it waits for
  the main thread, which also sets cursors. This was read, not tested. Each use of the
  table is a single operation, so a synchronized table is enough.
- `add-translator` invalidates the caches after it has added the translator. Before, a
  cache that was filled in between kept the old list.
- None of these locks is taken for each drawing or output call.
- `queue-schedule` wakes one reader, as `queue-append` does.

Checked with 3a2ed880 merged: thread suite on seeds 1 and 1601, planted on the same seeds
(12 of 12 pinned), suites `presentations`, `input` and `commands` on seed 1, and
`scripts/test` (87 warnings), all with exit 0. The replays, the parity probes and the full
seeds were not run here.

### Text styles, fonts and glyphs

These four tables are used for each drawing, so a lookup takes no lock and allocates
nothing. They have a type of their own, `Silex/utilities/shared-tables.lisp`: open
addressing in one vector. All changes take the lock of the table. A new entry gets its value
before its key, with a barrier between, and an entry that readers may see is never changed. A
larger table, and any change other than an addition, makes a new vector and publishes it whole.

| Property | Planted defect |
|---|---|
| `shared.text-styles` | `portable-styles-are-replaced` |
| `shared.extended-text-styles` | `extended-styles-are-replaced` |
| `shared.text-style-mappings` | `mappings-are-replaced` |
| `shared.glyphs` | `glyphs-are-replaced` |
| The table type itself | `additions-take-no-lock`, `larger-table-loses-an-entry` |
| `shared.mapping-changes-are-seen` | `changes-do-not-replace` |
| `shared.mapping-changes-win` | `old-fonts-are-kept` |
| `shared.font-changes-are-seen` | `closed-fonts-stay-in-use` |

A planted defect is listed at the property it was made for. The run may catch it with another.

- **Equal styles are EQ**, also when several processes make one at once. This is pinned: all
  makers wait at the lock and must then return one object.
- **Changes are seen by the next lookup in every process.** A font that was looked for before
  a change is used by that caller but not kept. A chain of mapped styles is followed within
  one state of the table.
- `invalidate-port-font-cache` removes the TrueType fonts from the mappings of the port.
  Before, the port went on using fonts whose files were closed.
- **No table grows more than before.** There is one entry for each key, and the old vectors
  are garbage.
- `(setf text-style-mapping)` copies the table of the port, so its price grows with the
  number of styles in use.
- On CLX, glyph numbers are counted atomically and a port gets one glyph set. Two processes
  that need the same new glyph at once may both send it, and one copy stays unused in the
  server. The replay `clx-glyphs-at-once` tests it: two processes draw the same letters in
  opposite order with new glyphs, then one process does, and the screenshots must be equal.
  The replay pauses after each read of the number or of a missing glyph set. Without the
  pauses it also passed on the old code. With them the old counting differs in 150,054 and
  135,850 pixels, the old creation of the glyph set in 10,276, and the fixed code in none.
  The texts fit in the panes, and the replay fails if a pane changes its size: see "Two
  processes lay out one frame" below.
  On SDL2 there are no glyph numbers and no glyph set. There the replay only checks that two
  processes can fill the glyph tables at once.

**Why the hash is stable.** A hash table with objects as keys hashes by address. SBCL 2.6.8
allows several readers, and lets one of them rehash after a collection moved a key. Its source
says of `check-excessive-probes` that a reader caught by this could "falsely signal a corrupt
chain". So the tables hash by `sxhash`, which is stable for a style.

**Stress with collections.** Four readers, 300 styles as keys, full collections in a loop, no
misses. This SBCL has the mark-region collector, which rarely moves objects: in two first runs
no key moved, so they show nothing. With compaction forced:

| Table | Collections | With moved keys | Moves | Lookups | Errors |
|---|---|---|---|---|---|
| Shared table | 453 | 70 | 8,509 | 12.1 million | 0 |
| Plain EQ table | 448 | 72 | 8,950 | 5.9 million | 0 |

The plain table did not fail either. The reason against it is the source, not this run.

**Price of a hit**, median of 7 runs in ns. The two columns "before" are from an earlier run.

| Lookup | Before, 1 thread | Before, 4 threads | Now, 1 thread | Now, 4 threads |
|---|---|---|---|---|
| Portable style | 29 | 38 | 27.5 | 33.3 |
| Style with named fonts | 78 | 165 | 50.8 | 60.0 |
| Font of a style | 41 | 48 | 42.5 | 50.0 |
| Glyph | 18 | 73 | 9.2 | 13.3 |

Hits allocate nothing; before, one with named fonts took 48 bytes. The real case, 10,000
strings on the raster backend, was measured with the trial variants only: 0.98 to 1.03 of
the old time, with noise of about 2 %.

The real case with the final code against 28944d41, 9 runs each, in turns, in seconds:

| Code | Least | Median | Most |
|---|---|---|---|
| Before | 11.43 | 12.15 | 12.98 |
| After | 11.46 | 12.27 | 12.48 |

The machine was not quiet (load 5 to 7) and the runs of one version differ by up to 13 %, so
this shows no loss, but it cannot show a loss of 1 or 2 %.

Checked with 28944d41 merged: thread suite on seeds 1 and 1601 (53 checks), planted on seed
1601 (21 of 21 pinned; also on seed 1 before the merge), suites `presentations`, `input`,
`commands` and `render` on seed 1, and `scripts/test` (87 warnings), all with exit 0. The
replays, the parity probes, the full seeds and CLX and SDL2 were not run here.

## Shared tables

"Tested" means by a property of this suite. "Read" means that only the source was read.

| Table | Shared by | Synchronized | State |
|---|---|---|---|
| The 8 above | See above | Fixed, see above | Tested, passes |
| `*named-colors*` | All frames | Yes, a shared table | Tested, passes. Other colors are in no table |
| `:selection-boxes`, `:selection-actions` of a port | Frames of a port | No, but used under the port lock | Tested, passes |
| `clim->resource`, `sdl2->resource`, `sdl2->manager` (SDL2) | Frames of a port | Yes | Read. `register-resource` still tests and inserts in two steps; see "Seen once" in `robust-faults.md` for its failed assertion |
| `sdl2::*user-events*` | All SDL2 ports | Yes | Read |
| `design-cache` (CLX) | Frames of a port | Yes, weak | Read |
| `color-table` (CLX) | Frames of a port | Yes, a shared table | Read. Unused on true color screens |
| `cursor-table` (CLX) | Frames of a port | No | Read: written when the port is made |
| `help-buffers` (CLX) | One mirror | No | Read: one frame, unless another process draws into it |
| `font-loader-cache`, `font-family-cache`, `font-direct-cache`, `back-memory-cache` | Frames of a port, the last one all ports | No, but used under `*zpb-font-lock*` | Read |
| `*text-styles*`, `*replacement-font-cache*`, faces and glyphs (FreeType) | All frames | No | Read. Suspected |
| `naive-atlas` | One medium | No | Read: one frame |
| Commands and names of a command table, `*command-tables*`, `*command-parser-table*` | All frames | No | Read: written by definitions and by `add-command-to-command-table`, so a frame that changes a shared command table at run time is exposed |
| `*gesture-names*`, tables of presentation types, functions and translators | All frames | No | Read: written by definitions |
| Keysym tables, `*dead-key-table*`, bitmap readers and writers, graph types | All frames | No | Read: written at load time |
| `*resource-table*` | All frames | No | Read: written by `defresource` |
| Variables local to a process, `Silex/system/dynamic-vars.lisp` | All processes | Weak and under a lock | Read |
| Children of an output record, histories of presentations, queries of a dialog | One frame | No | Read: histories have a lock for output from other processes |

A graft and a frame manager have no hash tables. Their lists are covered by `fix-port.md`.

Next to the tables, by reading only:

- `Backends/CLX/fonts-truetype.lisp` incremented `next-glyph-id` without a lock, and
  `ensure-glyph-set` tested and set in two steps. Both are fixed; see `clx-glyphs-at-once`.
- `make-graft :around` now checks for a competing `find-graft` and pushes on `port-grafts`
  under the port lock. Construction runs outside the lock so the display thread can answer.
  See `fonts-on-demand`. The property list of a port is still changed without a lock.

## Two processes lay out one frame

Tried on master 678d1df5 with two stream panes without scroll bars in
`(horizontally () (1/2 left) (1/2 right))`, in a window 1000 pixels wide.

**One process.** The end does not depend on who draws first, on CLX and on SDL2. The state
between the two drawings does: the first pane takes what it needs and leaves the rest. At the
end each pane is as wide as its output, or half of the window if that is more. With output 1079
pixels wide in both, the left pane reaches from 1 to 1080 and the right one from 1082 to
2161, outside of the window.

The reason was `compose-space` of `clim-stream-pane`: a pane without scroll bars was at least as
wide as its output, even against a `:max-width` of the user. Now only a size given as `:compute`
follows the output, and `:max-width` limits it; see `stream-panes.md`. The two panes above keep
their halves of the window, so output alone does not lead to the race below any more.

**Two processes.** The layout of a frame was not protected. `seos-finish-output` holds a lock of
its own stream, but it lays out the whole frame, and two streams have two locks. In 44 of 100
rounds without any pause the right pane ended with a width of 0. In 2 of 100 it did so when the
processes started up to 40 ms apart, and in none of 60 with another definition of the panes. In
each wrong round the cached space requirements of both panes were right, and laying out the
frame once more gave the right end. So the requirements are not lost: a process that has
divided the space before the other pane grew writes its result last. The property below puts
the two in this order and gets the same end.

**The fix.** `call-with-only-layout` lets one process at a time lay out a top-level sheet. Who asks
while a layout runs leaves a note on the sheet and goes on. The process that runs the layout
repeats it until there is no note.

- *Why nobody waits.* A layout repaints the panes that it moves, and a repaint takes the lock of
  the output history. The process that asks may hold that lock. If it waited for the layout,
  both could wait for ever. The lock of the notes is held only to read and set two slots. This
  is concluded from the code; the deadlock was not provoked.
- *What is noted.* Whether the frame has to find its own size again, or only to divide the
  size that it has. A new size is already on the sheet when the note is left.
- *A repeat forgets all space requirements first.* A running layout can store a requirement just
  after another process has cleared it.
- *A pane that asks from inside the layout* leaves a note too. An inner layout would run at once,
  and the outer one would then write its older division over it.
- *A throw or an error* out of a layout ends it and leaves a note for the next layout, which makes
  up for it.

What remains:

- Who leaves a note goes on before the layout is done. The size of a pane that is read right after
  is the old one, or one in between if the running layout has placed that pane already. This can
  happen only while another process lays out the same frame. The property
  `threads.layout.who-leaves-a-note-reads-the-old-size` shows the first case. Code that needs the
  final size cannot read it right after it asked.
- A layout that asks for another one each time is repeated 20 times
  (`*most-layouts-within-layouts*`). Then it ends with a warning, and the last request is
  ignored. Before, such a pane called the layout from within itself without an end (read, not
  tried).
- Requests of other processes are not counted there. A process that asks again and again keeps
  the one that runs the layout busy.
- A pane in a viewport lays out its own part and does not come here. A pane that grew in a
  scroller while the frame was resized gave the right end in 100 of 100 rounds, before the fix
  and with it.

Checked with `next` 51623e2d: 320 of 320 rounds with two processes end right on CLX and on SDL2,
with panes that ask for `:compute`. The suite `threads` passes on seeds 1 to 5, the other suites
on seed 1 except `input.editor.or-and-and-types-share-an-editor`, which failed in the same way
without the fix. With `next` 4b3a3c89 and the limit of 20: `threads`, `layout` and `robust` on seed
6, the 320 rounds on both backends, `scripts/test`, and the planted suite `threads` on seed 1, 26
of 26 pinned. `scripts/gui-replay-all` passes on CLX and on SDL2. Not run: the other planted suites and
the parity probes.

## Properties

| Property | Law |
|---|---|
| `queue.events-arrive-once` | 1 to 4 producers and 1 to 3 readers, six ways of reading. Each event that is not compressed arrives once, events of a producer keep their order for each reader, compressed events leave a last one, repaint regions keep their union, and every reader ends after the producers |
| `queue.event-wakes-reader` | A reader that waits gets an event that is appended or prepended |
| `queue.operations-wait-for-lock` | No operation of a queue ends while another process has the queue |
| `queue.timers-arrive-once` | Timers from 1 to 4 threads arrive once and not early |
| `sheets.port-lock-keeps-invariants` | Threads adopt, disown, enable, move, focus and inject input, each operation under the port lock. The sheets then agree with the model (`sheets-check-world`), and no degrafted sheet is pressed or has a cursor |
| `sheets.reports-keep-inner-windows` | Reports about a window that was moved leave it and the window inside it as the program set them. One process |
| `tables.like-a-hash-table` | Additions, changes and removals leave a shared table with the entries of a hash table |
| `tables.entries-stay-found` | While 1 to 3 processes add 400 entries each, 1 to 3 others find every entry that was added, with its own value |
| `shared.*` | See above |
| `frames.fault-does-not-stop-neighbour` | A frame in its own process signals at one of 8 places and is held in the debugger. The other frame on the port answers 1 to 4 commands. The first goes on after its restart, and both end |
| `threads.layout.nothing-asked-is-lost` | A pane grows while the frame is laid out, by another thread, by the same one, or before a throw. The end is that of a new frame with these sizes |
| `threads.layout.ends-if-each-asks-for-another` | A layout that asks for 0 to 40 others ends, with a warning above 20, and the next one is right |
| `threads.layout.who-leaves-a-note-reads-the-old-size` | See "Two processes lay out one frame" |

Differences from the brief:

- A deadlock is recognized when the kernel shows every thread asleep for a second. That
  does not depend on the load of the machine, as a plain time limit would. It is reported
  as a suspected deadlock with a backtrace of each thread. Threads that still run after 20
  seconds are reported as a timeout, which the harness does not count for a planted defect.
- I9 covers the pressed sheet and the cursors. The pointer sheet, the grab and the focus
  keep a degrafted sheet on Genera too, as `sheets.hygiene.*` already records.
- The event process of the port is played by the test thread. The CLX event process itself
  is only covered by the replays.
- The port-lock property failed on seed 1601, without load, because of the defect that
  `sheets.reports-keep-inner-windows` describes. It took over those changes until the fix.
- No worker outlives its trial: each property ends its workers and waits for them.
- An error in a worker fails the trial. Before, a worker that was interrupted could end the
  whole run: SBCL cannot describe every frame of an interrupted thread, and printing the
  backtrace signalled `unknown-code-location` where no handler was left. With busy readers
  and a limit of 1/5 s the old code ended the process; the new one survived 100 such trials.
- The two-frame property ran with synchronized copies of the unsafe tables until these were
  fixed. It uses the tables of the product now.

A failure of these properties depends on the scheduler, so a replay with its seed may pass.

## Hit rates

Measured before the fixes.

Each pin ran 100 times or more in one image.

| Pins | Failed |
|---|---|
| The 8 shared tables with a known failure | 100 of 100 each |
| `queue.timer-wakes-reader`, 2 pins | 300 of 300 each, in six images at once |
| All pins of the other properties | 0 of 100 each |
| `sheets.reports-keep-inner-windows` | 20 of 20 |

No known failure needs a mark that it may also pass, so the harness is unchanged.

An earlier form of the second timer pin failed only 99 of 100 times. It took a sleeping
reader for a waiting one. The property now watches the queue until the reader has given up
the lock, which it does only by waiting. The one miss itself was not traced. A garbage
collection was suspected, and is not the cause: it woke the reader 0 of 20 times.

## Planted defects

| Defect | Caught by the pin of |
|---|---|
| `append-takes-no-lock`: `queue-append` on `concurrent-queue` without the lock, as in the brief | `queue.operations-wait-for-lock`. `queue.events-arrive-once` finds lost and doubled events with it, in most runs |
| `append-wakes-nobody` | `queue.event-wakes-reader` |
| `schedule-takes-no-lock` | `queue.operations-wait-for-lock` |
| `destroyed-windows-keep-cursors` | `sheets.port-lock-keeps-invariants` |
| `port-lock-excludes-nobody` | `shared.selections` |
| `commands-hold-the-port`: a command runs under the port lock | `frames.fault-does-not-stop-neighbour` |
| `named-colors-are-not-shared` | `shared.colors` |

- The properties with a known failure have no planted defect of their own, because the
  planted check skips them. The trial fixes above show that they can pass.
- The first pins for unlocked and silent appends were races, and one planted run missed a
  defect. The two properties in the table do not depend on timing.
- A property that passes in every trial of the stress kind shows only that this machine
  did not meet the failure.

## Not run and not tested

- `--deep`.
- Everything marked "Read" in the table of shared tables, and the two items after it.
- The CLX and SDL2 ports under stress. On CLX only single replays with two frames ran, for
  the hunt. On SDL2 nothing ran.
- `scripts/properties` with all suites on six seeds, `scripts/gui-replay-all` and
  `scripts/gui-replay-all --backend sdl2`. The lead runs them, and the planted and parity
  gates, on the merge with 330d2ba5.
- Genera was not asked: it has no question here that the symbols or a probe could settle.

## Time added

| Run | Thread suite |
|---|---|
| `scripts/properties --suite threads` | 24 to 30 s, with the build. The part without the build was not measured, so a full run grows by less than that |
| `scripts/properties --planted --suite threads`, 7 defects | 84 s and 128 s, each beside two other suites |
| The same with 21 defects, alone | 548 s, and 90 s after the change below |

Of the 548 s, 240 were spent on shrinking one failure of the random trials that nobody reads.
The limit of the shrinker counts CPU time, and threads that wait use none. A planted run now
shrinks only if no pinned case caught the defect, and its random trials begin with the property
whose pin caught it. The cases are the same: 21 of 21 pinned and caught by the random trials on
seeds 1 and 1601, and 28 of 28 for the suite `input`.

The suite is separate from `robust`, which took 1415 s and 1467 s in the same planted runs.

## Gates

| Check | Merged master | Result |
|---|---|---|
| Thread suite, seeds 21 and 22 | 253c82d3 | Exit 0, 38 checks each, no failure |
| Planted thread suite, seeds 1 to 3 | 253c82d3 | 7 of 7 pinned each |
| Planted, all 14 suites, seed 1 | a8aba901 | Exit 0, 174 of 174 pinned, as many as there are `define-planted-defect` forms |
| `scripts/test` | a8aba901 | Exit 0, 87 warnings (baseline 87) |
| `scripts/parity-genera` | a8aba901 | Exit 0, 898 checks |
| Thread suite, seed 1 | 330d2ba5 | Exit 0, 38 checks, no failure |
| Planted thread suite, seed 1 | 330d2ba5 | 7 of 7 pinned |
| `scripts/test` | 330d2ba5 | Exit 0, 87 warnings |
| Planted thread suite, seed 1601 | 330d2ba5 | Failed: the two findings above |
| Port-lock property after the correction, 136 seeds | 330d2ba5 | No failure |
| Planted thread suite, seeds 1601 to 1603 and 31 to 33, three at once | 330d2ba5, corrected | Exit 0, 7 of 7 pinned each |
| Planted thread suite, seeds 34 to 39, one after the other | 330d2ba5, corrected | Exit 0, 7 of 7 pinned each |

Each result was read from the summary line of its log, not from the exit code alone: until
a8aba901 a run that was killed with SIGTERM ended with `PASS` and exit 0.
