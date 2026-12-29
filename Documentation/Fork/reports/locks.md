# Which process can be waiting for which?

Source audit at `29060c686`. The line numbers in the tables refer to that tree, before
any repairs below. `W` is `Silex/windowing`, `T` is `Toolkits/CLIM`, `X` is
`Backends/CLX` and `S` is `Backends/SDL2`. File names omit `.lisp`. An arrow means
**still held** at the next acquisition or wait, not just that the two occur in that
order. `loop` is the one SDL2 process shared by the ports, not a mutex. A wait for
it matters just as much as a lock. A condition wait releases its own mutex, not
any outer ones. A recursive lock helps only on the same object in the same process.

## Frames, port and display

| Held | Next lock, wait or call | Path |
|---|---|---|
| All ports | Port constructor, including any application initialization methods | `W/ports:41–73` parses first but searches by `port-server-path` and calls `make-instance` inside the registry lock. `X/basic:34–59` opens the display, makes a graft (takes port), then starts events. |
| All ports → SDL2 main-thread lock | Join old loop or wait for initialization | `S/port:43–47,118–129`. The condition wait releases only the initialization mutex. `S/utilities:286–306` initializes SDL2 first, takes that mutex to publish the thread and notify. |
| SDL2 loop | Port, **then separately** all ports, then frame cleanup and event queues | Disconnect: `S/port:207–211` → `W/ports:236–253,199–207` → `T/frames/frames:615–629`. This can be the very process the opener joins. See below. |
| SDL2 main-thread lock | Loop reply, then join on last close; restart calls sheet methods | `S/port:49–70,131–143,216`. `sdl2-free-port` and `sdl2-exit-port` are synchronous. The self-join is skipped. The exit hook at `S/port:181–189` joins with a limit without taking this lock. |
| Caller of synchronous SDL2 request | Loop, unless already on loop (direct call) | `S/utilities:407–449,487–495`. Reply or error through a private queue; a live, blocked loop does not count as an ended loop. Calls include realize/destroy `S/window:31,43,55`, screen `S/screen:42–49`, modifiers `S/keyboard:19`, pointer position/grab/cursor `S/pointer:54–130`, image `S/resources:283`. |
| SDL2 loop | Port, event queue, or immediate sheet method | `S/port:92–100` → `W/ports:508,587–689` → `W/input:50–66,100`. For example a motion can change the pointer sheet under the port lock, then append an event. Do not wait for this loop under the port or queue lock. |
| SDL2 resource table | `maphash` function | `S/resources:54–57`. The two callers at `S/window:121` and `S/pointer:218` inspect mirrors on the loop. Getting dimensions there does not queue a reply to itself. |
| Port (recursive) | Focus, pointer and ancestry accessors; graft list search; palette constructor | `W/ports:302,318,508,931,795`; `T/frames/palettes:15`. Focus notifications at `W/ports:312–313,324` and the backend graft constructor at `W/ports:794` are **outside**. A notification may take a history and then repaint (`T/panes/stream-panes:154–163`). |
| Port = selection box | Selection state and event construction, possibly timestamp lock; on CLX, display and server reply | `W/selections:62,155–157,173,205,227,242`; `X/clipboard:157–178,256–266,272,303,310`. Publishing sets and checks ownership under the lock. The server answers, not a CLIM frame. Distribution follows unlock. `X/input:305–311` runs selection handlers in the event handler; no explicit `with-display` surrounds these calls in the backend. |
| CLX display | X requests or resource map | Explicit `with-display` for window creation `X/port:175`, late drawable `X/input:102`, scrolling `X/window:62` (under mirror). Shutdown `X/basic:92–108` shuts down the socket and waits for pending commands **before** trying the buffer lock to close. `X/input:359–384` distributes the returned event after `process-event`. Do not infer the locking of the CLX library from these sites. |
| None of the registry or port locks taken by teardown | End frames, wait for other processes, stop and join event process, call backend | `W/ports:730–770`. Claim destruction under port; forget under registry; release both before waiting. An outer lock supplied by the caller is a different matter. |
| Graft (recursive) | Body supplied by caller | `W/grafts:46–56`. Not a general sheet tree lock. Sibling order and children use atomic list replacement at `W/sheets:197,728–744`; the whole adopt/notify sequence is not one transaction. |
| Frame manager / frame runner | No manager list mutex; separate runner lock only for testing and claiming the runner | `T/frames/frame-managers:117–121` atomically changes the list. `T/frames/frames:842–849` does not hold the runner lock across commands, display or input. |
| Frame layout | One owner, not a lock around pane methods | `T/panes/layout-protocol:288–311` calls `call-with-only-layout`. For the top-level specialization see `robust-threads.md`, “Two processes lay out one frame”: requests are noted, not waited for; the owner may repaint and take histories. This part is from that report, not a fresh inspection of the specialization. |

## Output, input and queues

| Held | Next lock, wait or call | Path |
|---|---|---|
| Stream finish (not recursive) | History to collect pending work, release history, then layout, scroll or paint → mirror | `T/extended-output/output-stream:161–181`, `W/repaint:199–201,265–285,443–445`. Layout and repaint methods run under the finish lock. A method that flushes the same stream again can come back to this lock. |
| Mirror (recursive) | Repaint and drawing methods → output history, display or backend requests | `W/sheets:850–859`, `W/repaint:134–173,279,445` → `T/extended-output/record-stream:955–970`. The mirror remains locked through the repaint, including application methods and replay of records. |
| Output history (recursive) | Recording, replay, redisplay tests and incremental display body | `T/extended-output/record-stream:362–375,396,462,491,507,626,966`, `T/extended-output/redisplay:103,306,860`, `T/panes/stream-panes:111–134,154`. Writing to another history in the body can nest histories in either order. A plain display does not get this lock just because it is a display. |
| Output history | Ordinary repaint and stream flush **deferred**, not a reverse edge | `W/repaint:230–268,443`; `T/extended-output/record-stream:333–373`. The test-only reader in `Tests/properties/robust/lock-order:15–19` rejects taking an unowned mirror here. This does not protect direct calls to other locking entry points or waits in user code. |
| Schedule | Event queue on expiry | `W/queues:69–79,505–506` → `queue-append` at `440`. Inserting a timer at `510–513` releases schedule **before** locking queue to wake a reader. |
| Event queue | Compression methods, event accessors and region operations; peek predicates | `W/queues:224–312,440–447,459–466`. `event-peek` at `W/input:82–85` can supply a type test. A predicate calling a queue operation can take schedule then queue, or wait for the very producer that needs queue. |
| Waiting reader | Neither queue nor schedule during wait | `W/queues:392–403,417–436,468–496`: flush and check timers before queue; wait functions outside queue; condition wait drops queue. |
| Input history (recursive, not output history) | Equality method or yank predicate | `T/system/histories:63–70,135–163,185`; `T/presentations/presentation-histories:52–63` can call `present-to-string`. `T/input-editor/edward:190–194` can convert items, including printing objects. Clipboard request at `168–177` precedes the short position adjustment. |

## Smaller locks

| Lock | What runs inside | Path |
|---|---|---|
| Class preparation | Walk and finalize classes, including metaclass methods; acquisition has a timeout | `T/frames/classes:130–151` |
| Stream styles | Read and set pane and medium styles | `T/panes/stream-panes:92–102` |
| Translator cache | Generation and cache operations, not translator tests | `T/presentations/translators:107,123,129` |
| CLX designs, glyph set | Check and install; construction and discarding a loser outside | `X/port:60–74`, `X/fonts-truetype:18–32` |
| Atomic operations | Read and write the place; e.g. glyph counter | `Silex/system/multiprocessing:170–191`, `X/fonts-truetype:35–36` |
| Shared table | Add, replace, filter and rehash, including hash, equality and filter functions. Value built before insertion | `Silex/utilities/shared-tables:96–146`; examples `Silex/drawing/text-style:116–140,282` |
| Resources | Counter lock and list lock separately. Constructor, matcher and initializer outside both | `Silex/utilities/resources:152–161,201–209,244–253,267–274,315` |
| Thread-local bindings, timestamp | Publish bindings after filtering by process state; serialize timestamp | `Silex/system/dynamic-vars:153–157`, `W/events:52–68` |

## Opening a port while the old event process ends

`find-port` used to hold the registry across initialization. On SDL2, after loss of the
connection, the opener joins the old loop. That loop has to forget the lost port before it
can end. Neither could proceed. Now an opener reserves its parsed path, constructs outside
the lock and publishes under the lock. Another opener of that path waits on a condition
variable private to that reservation, releasing the mutex. A throw also removes the
reservation. On either exit the opener wakes one waiter, which wakes the next before
retrying. A new reservation or a different path cannot take away that wakeup.
A recursive open of the identical path in the constructor signals an error. A port already
lost or destroyed during construction is not put back on the list. The result and found
flag for ordinary callers are unchanged. Initializers on different paths can now overlap.

`Tests/locks/ports.lisp` uses a headless port whose initializer wakes and joins a process
running the real `port-terminated`. The bounded join failed before the change: “The old loop
could not forget its port during initialization”. This exercises the dependency, not SDL2
itself. Also checked by this suite: competing openers, a throw and early loss of a port.

The first port cases alone passed all 6 checks after the change. The follow-up uses the
CLIM-SYS condition functions and stops three callers just as they wait on one reservation,
with the first constructor either returning normally or signalling an error. A third case
unwinds the first caller just after it wakes. The notification of the next waiter must be
in the cleanup, or the remaining callers may never learn that the port is ready.

## A queue predicate can wait for a producer

The concurrent queue used to run both peek predicates under its nonrecursive lock. In
`Tests/locks/queues.lisp` the predicate wakes a producer and joins it. Both joins timed
out before the fix; calling `queue-listen` on the same queue also signalled “Recursive
lock attempt”. `queue-peek-if` now tests a snapshot of the list. `queue-peek-discarding`
tests one head outside the lock and rechecks the cell and item before keeping or removing
it. A prepend during the test must not be lost or hidden by the previous answer.

Neither peek holds **any queue or schedule lock** for the predicate. It may inspect the
same queue or take an application lock. A non-discarding peek can report an item since
removed. A discarding peek may retry a predicate if another process changes the head;
a predicate that continually changes the head can prevent progress. The caller's own
outer locks are still held. This change does not move event compression out of the lock:
methods used for event data and region arithmetic there must not wait for a producer.

The first combined run, including the queue cases, passed all 15 checks.

## Input history while a program presents an object

`Tests/locks/input.lisp` stops `present-to-string` in the comparison of a new entry
with the previous one, or stops the predicate of either yank. Another process resets
the history. Before, all three joins timed out. The comparison suppressed a push and
the yanks returned entries the other process wanted to remove.

The list of entries is not changed in place. Push and yank now take its head under the
history lock, run the comparison or test **without** that lock, then check the head by
identity before committing. Yank also checks the two cursor positions. If a check fails
the operation starts again. Adding a separate kill must not hold an outer history lock
around the push. Merging with the newest kill still runs under the lock.

## A finish from within a finish

`Tests/locks/finish.lisp` calls `finish-output` when the outer flush asks whether the
output changes the space required. Before, this signalled “Recursive lock attempt” on
the finish mutex. Now this mutex protects only the choice of owner, pending pass and
waiters. History, layout and repaint run outside it.

A new request during a pass belongs to the **next** pass. Even if the owner was deferring
painting, an explicit request to paint is kept. A process flushing any pane or holding
a mirror or history leaves its request and returns. Anyone else waits with the mutex released until
the requested pass has ended. On a nonlocal exit, one of the callers waiting for that or the next
pass does the next one. The tests stop a second process at the wait, make the owner
leave by a throw, and make a request with the history locked.

### A mirror or a second flush

The first version waited on a condition variable even while holding a mirror. The owner
needed that mirror to repaint. SBCL could no longer identify this as a deadlock. There was
also a cycle if each of two flushes asked for the other pane to be flushed. The tests in
`Tests/locks/finish.lisp` start the owner's repaint only when the other process is about to
wait or has made its request without waiting. On `9aeec2427` both joins timed out in each
case. Two dynamic bindings now identify the critical regions. Neither process waits for
the other while it holds a mirror or is itself performing a flush. The history cycle check
below does not try to track the mirror mutex or waits on condition variables.

### A request left to an owner that throws

A process holding a mirror wrote to the pane, asked for a finish and returned. The owner
then left by a throw. On `146c89bbd` no waiter took the request and the pane stayed dirty.
Even with a waiter, `Tests/locks/finish-retry.lisp` found that a caller postponing its own
paint could lose the other process's request to paint now.

A waiter now inherits the paint request from either interrupted batch. If another process
left work and neither batch has a waiter, the owner releases the finish mutex and queues
one event on the pane, provided a process reads the events of the frame. That is the process of the
frame, or for a window stream its event loop or the process of the frame whose input buffer it takes.
Neither sets the process of the window stream's own frame. The event calls
`finish-output` only if the pane is still grafted. This keeps application layout and repaint
out of the owner's unwind. With no frame process, the next flush takes the pending output.
The owner's own recursive requests alone never cause a retry event. Nor does a waiter
that was ended while waiting. Its unwind cleanup removes its condition variable under
the finish mutex. On `b419442e2` the stale entry suppressed the event for a request left
by another process. The test stops a waiter after it has released the mutex to wait and
joins it before the owner leaves.

### An owner that flushes for the others

The owner went on as long as others asked for another pass. With two processes that write in turn
there always is one, so a frame process could stay in its flush and read no events, and its window
could not be closed. Now the owner does one pass and hands the next one, with all who wait for it,
to the process that has waited longest. The heir is the owner before the mutex is released, so
nobody competes for the pass, and a process waits for the pass under way and its own at most. If
the owner asked for that pass itself, from a layout method, it waits for it like the others.

Requests left by processes that cannot wait have no heir. After
`*most-finishes-within-finishes*` passes the owner stops and queues the retry event described above.
An heir that is ended before it starts hands the pass on, or queues that event for work that was
left. `Tests/locks/finish-limits.lisp` counts passes, not time.

### A flush that keeps asking for another

The owner can call a layout method that writes and flushes on every pass. On `9aeec2427`
the guard in `Tests/locks/finish-limits.lisp` stopped that layout after 40 calls, and a
flush that only asked for another empty flush went past 30. For a pass requested solely
by the owner, the stream now checks whether it needs layout, scrolling or painting. No
work ends the repetition. After 20 repeats with more work, `climi::endless-stream-finish`
names the pane. Work requested by another process does not count towards this limit.

### A finish deferred under a history

`with-deferred-stream-changes` used to drain the list while `*changing-stream*` was still
bound. The stream methods simply put each request back on a list nobody would read. On
`9aeec2427`, `Tests/locks/deferred.lisp` found pending output after both a normal and an
abnormal exit from the outer history lock and after an `updating-output` body that finished
another pane. The binding now ends before draining the list. This is why a repaint holding
the mirror must be allowed to request a flush without waiting for its owner.

A deferred force used to call `seos-paint-now` even without a finish request. It now calls
`stream-force-output`, unless the batch also contains a finish for that stream. One failed
flush used to leave the other streams untouched. Catching and re-signalling the first
error after the last flush lost the failing drawing function's bindings and restarts on
`b419442e2`. Each flush now runs the rest in its `unwind-protect` cleanup. A handler
can resume drawing, and even a throw runs the remaining flushes. A second error during
cleanup can supersede the first.

### A flush in the middle of a redisplay

Every `updating-output` ends with `force-output`. For a body inside a redisplayed record that
request waits for the history lock of `compute-new-output-records`. Once deferred requests
were no longer lost, the pane was flushed there, before the difference set was known. A body
that is new in the redisplay has marked its record, still empty, as dirty. That empty
rectangle grows to one whole pixel, so the pane was painted twice: `0 0 1 1` and then the
true region. Dirt from before the redisplay was painted early in the same way.

`redisplay-output-record` now holds all requests until the changes have been reported, also
those for other panes, and flushes then. `Tests/locks/deferred.lisp` redisplays a record with
a new body that asks for nothing else, forces, finishes, or finishes another pane. On
`ca6cdf824` each of the four painted twice.

## The options of the window's medium

All processes draw unrecorded output through the one medium of the window, and a repaint sets
its clip and transformation there too. Whoever saves and puts back these options without a
lock can save those of another process and leave them for good. `medium-clear-area` was the
worst case: with a translated stream, a repaint that began during the clearing kept the
translation, and every later repaint put it back again.

Short work takes the history lock around all of it: `medium-clear-area`,
`window-erase-viewport`, the outline while dragging and `replay` called by a program. If the
process already holds another history and this one is busy, it draws without the lock, as
before: two display functions may clear and replay on each other's pane. The options are then
taken away as described below. A `replay-output-record` method of a program runs under the
lock here as it does in a repaint, and must not wait for a process that writes to the pane. Output
that waits is forced before the clearing takes the lock. Otherwise it would be painted over it.

A body of the program must not run under that lock. `climi::call-with-window-options` takes it
only to set and to put back the options. Its callers are the unrecorded bodies of
`with-output-recording-options` and the copies of a recording stream.

- It waits for a busy history only if the process holds no other one. Waiting with another
  history could close a ring, and the error would come while the options are put back. So it
  tries once then, and goes on without the lock.
- The outermost call in a process leaves the plain options, because what it found can belong
  to another process. If the history is busy it does not wait. It marks the history, and the
  owner takes the options away after releasing the lock. A call inside of another one of the
  same process puts back what it found.
- A repaint starts with the plain options and puts back what it found, since the program that
  set them may still be drawing. If that one has ended meanwhile, its mark is still there.

The foreground, the background and the default text style of the medium are not among these
options: the stream itself keeps them for all processes. If the output history of a stream is
replaced while a repaint runs, a mark on the new history is not seen by that repaint.

Two limits remain. A body that starts while its process holds another history can change the
clip of a repaint that is running, and can lose its own options when that repaint ends. Two
processes that draw unrecorded at the same time can draw with each other's options. Only a
medium for each process would mend that. `with-drawing-options` in an unrecorded body still
saves and puts back all options without a lock.

## Nested displays

An `updating-output` body edits records that are still attached to a live tree. Unlocking
the history there would expose the tree in the middle of the update. Two display functions
that draw on each other's panes forced `SB-THREAD:THREAD-DEADLOCK` in one caller. This
case is different from contention: a second history that is busy with a repaint must not
cause an error.

`Tests/locks/output.lisp` arranges rings of two and three displays. The caller closing a
ring now gets `climi::output-history-deadlock` with the processes and panes. The check is
only for a second history. On SBCL it first tries once without waiting. Only on failure
does it take the short lock of the wait list to follow owners and register the wait. That
lock is released before waiting, signalling or calling out. The waiting entry is removed
before publishing the new owner, or on unwind. The test also counts wait registrations for
an uncontended second history and for one held by a process doing no nested drawing.

No such check can see an application mutex. If a process holds it and draws while a display
function takes it under a history, the application itself must change the order.

## Checks

- At `4ac4e4a10` the focused FiveAM suite `:mcclim.locks` passed 34 checks, none
  skipped, including the three input-history cases. The same cases passed in the unit
  job on `f265c439`.
- At `e806fa115` the same suite passed 60 checks, none skipped. This includes the
  finish and display changes together, not an independent run on `198f69541`.
  The second history registered no wait when free and one when busy; both the two-
  and three-process cycles identified all the panes and processes. `scripts/lint`:
  `PASS: 1253 files, 564 known findings`.
- With the six follow-up cases added to `9aeec2427`, 64 of 75 checks passed. Both
  finish cycles, both repetition checks and both deferred-finish cases failed. On
  `bb77ce235` all 75 checks passed, none skipped; `scripts/lint` reported `PASS: 1255
  files, 564 known findings`. This tests the three changes together.
- On `146c89bbd` with the deferred force, failed flush and abandoned finish tests,
  92 of 99 checks passed. On `ddbc428c0` with the waiter case added, 102 of 105
  passed; only the abandoned finish and the waiter's inherited paint still failed.
  On `37eef4cd8` all 105 passed, none skipped; `scripts/lint` reported `PASS: 1271
  files, 564 known findings`. The Null frame test reads and dispatches the queued
  event itself, with the test process registered as the frame process.
- With the redisplay change on `ca6cdf824` all 152 checks of `:mcclim.locks` passed, none
  skipped; with the old `redisplay.lisp` loaded over it, four of the 12 checks of the new
  test failed. The replays `redisplay.paints-its-region-once:2553:1:2` and
  `repaint.a-command-paints-a-pane-once:2553:7:10` failed before and pass, and the planted
  run of the redisplay suite passes.
- With the options of the window's medium under the lock, on a merge with the fourteenth collection, all 67
  tests of `:mcclim.locks` passed with 263 checks, none skipped. So did `scripts/test` and the redisplay,
  threads and repaint suites of the properties, seeds 81, 82 and 83.
  `locks.window-options.defects-are-found` plants six defects, and each fails the test named for it:
  nothing left to the owner, never waiting, waiting with another history, a repaint that
  keeps the options, one that always puts back the plain ones, and the old clearing.
- The focused runs loaded `mcclim/test` and checked its source directory. No full
  suites, GUI replays or second Lisp implementation were run here. The two speed
  measurements below are separate from these tests.

## Cost with one process

`55f1fcc1` (the base when the measurement began) against `bb77ce235`. SBCL 2.6.8,
CLX with TrueType, private Xvfb, `Tests/speed/run.lisp` with the port's own process
switched off. Eight rounds on the same machine, one checkout after the other, alternating
which went first. Both used the same actions; for the second action only, a temporary
copy of `actions.lisp` changed the row count and its label from 300 to 500.

Milliseconds per action, medians across rounds of the harness's median fields. The last
two columns instead take the median of each round's fastest time. This distinction matters
for lines: there are only two timed repetitions and the harness puts the slower one in the
median field. Redisplay has six timed repetitions. Processor time excludes the X server.

| Action | Elapsed, before → after | Processor, before → after | Fastest elapsed, before → after | Fastest processor, before → after |
|---|---:|---:|---:|---:|
| Write 200 lines singly | 191.91 → 186.88 | 278.72 → 270.32 | 77.17 → 75.88 | 76.49 → 75.30 |
| Redisplay 500 rows, one changed | 31.28 → 32.44 | 30.09 → 31.08 | 28.34 → 27.65 | 27.32 → 26.55 |

No clear change against the spread: for instance the median elapsed fields for redisplay
ranged from 22.05 to 38.57 ms before and 24.63 to 40.03 ms after. Median allocation changed
by −0.02% for lines and +0.09% for rows. The first round counted X requests, bytes sent,
records visited, repaints and layouts separately: all five counts matched for both actions.

## Cost of the options under the lock

The options of the window's medium under the history lock, `a27e37ee5` against `6b68cc8fa`. SBCL,
CLX with TrueType, a machine of its own for measurements. One build says little here: where the code
and the stack lie in memory moves these actions by up to a quarter, and a first measurement with one
build each showed 26 % on the replay and 27 % on the strip. So this is over random layouts of code and
stack, 89 of the base and 178 of the change.

| Action | Processor ms, median, before → after | Trimmed mean of the change | Its error |
|---|---:|---:|---:|
| Replay 400 shapes | 2.742 → 2.751 | -0.1 % | 1.3 % |
| Repaint a strip over 10,000 presentations | 3.911 → 3.986 | +1.7 % | 0.9 % |
| Clear 200 small areas | 1.583 → 1.662 | +4.2 % | 0.9 % |
| Scroll by a line, five times | 2.423 → 2.484 | +2.0 % | 0.6 % |

Clearing takes the lock for each area, which it needs. The change against itself differed by at most 1.2 %.
The instructions, counted: replay and strip the same, scrolling 0.6 % more, clearing 3.1 % more.
Counted again on CLX with three seeds a side, clearing has 3.4 % more, 9.26 and 9.58 million, so its
cost is real and does not come from the place of the code.

On SDL2, 20 rounds: clearing 6.75 → 6.94 ms, +2.8 % (error 0.7 %), which is as real as on CLX.
Replay +1.1 % (0.9 %), strip +1.3 % (2.0 %), scrolling -0.8 % (1.6 %). Nothing is above the limit of 5 %.

## Limits of the audit

These are source paths, not a proof that arbitrary methods, handlers or foreign libraries cannot
add other edges. In particular a lock around a user-supplied body is not permission to wait for
a process that needs that lock. A pass requested during a flush runs in the owner's process:
its dynamic bindings, including the choice to keep the scroll position, apply, and an error
in the pass goes to that process. The restricted input, dialog, gesture, presentation, command,
composition, menu, notification, pointer documentation and backend pixel-reading paths were not
inspected. Neither were library-internal locks. No build, test, replay or benchmark for this
initial table.

`destroy-mirror` takes the lock of the mirror for at most two seconds, and only tries it while an
output history is held, so it cannot close a circle (`call-between-repaints`).
