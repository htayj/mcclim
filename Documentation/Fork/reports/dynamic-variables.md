# The weak tables behind the state of an output stream

It answers one question from the profile of raster text: what are the weak tables for that each
drawing looks into, and is there something cheaper? The first sections describe the state before
the change and are read, not tested, unless a line says "measured". Steps 1 and 2 of "What could
be cheaper" are done, see "What was done" at the end.

## What they are for

Two processes may write to one recording stream at once, for example a frame and a process
that it started. Each needs its own answer to "am I recording?" and "into which record?".
So this state is kept for each stream **and** each process.

`tls-record-context`, `Toolkits/CLIM/extended-output/record-stream.lisp:145`, holds it. It is
the only class that uses `Silex/system/dynamic-vars.lisp`. The state belongs to the stream,
not to the medium.

| Slot | Kind | Value outside of any binding |
|---|---|---|
| `medium` (only for recording) | `:tls` | One for each process |
| `save-p`, `draw-p` | `:tls` | One for each process |
| `draw-output-record`, `text-output-record` | `:tls` | One for each process |
| `text-cursor`, `page-layout` | `t` | Shared by all processes, bindings are private |

Each slot holds a variable object. The object has a hash table from the process to its list of
bindings, and a lock. A stream therefore has 7 weak tables and 7 locks.

**Why weak.** The key is the process. A stream may live as long as the application, while
processes come and go. A normal table would keep every ended process, with its recording
medium and its last output record. With a weak key the entry goes when the process does.

**Why a lock.** SBCL does not allow concurrent lookups in a weak table at all, not even two
readers (`target-hash-table.lisp`, before `findhash-weak`).

**Why not special variables.** A binding belongs to one stream, so each stream would need
symbols of its own. SBCL gives a symbol that is bound in a thread a fixed place in the storage
of all threads, so an application that opens many streams could use that storage up. This is a
reason I infer; the notes in `Documentation/Notes/dynamic-vars.org` do not discuss it.

## What a lookup costs

`(stream-drawing-p stream)` takes these steps: a generic function, the reader of the slot
through `slot-value-using-class`, `dynamic-variable-bound-p`, then the value. The last two
each find the process, take the lock and look into the weak table. So **one read looks twice**.

Measured: 8 % of the time of raster text (43 of 555 samples, so a rough figure) once the dirty
region is out of the way, and no visible allocation.

Not measured: the price for the garbage collector, which must treat weak tables specially, and
the price of 7 tables for each new stream.

## What could be cheaper

1. **Look once.** `slot-value-using-class` can fetch the binding a single time and compare it
   with the unbound marker. This is small and changes no behavior. It should save up to half.
2. **A short list instead of the table.** Few processes ever write to one stream. The variable
   could hold a list of (process . bindings) that is never changed in place: readers walk it
   without a lock, a new process adds itself under the lock, and ended processes are dropped
   at that moment. That needs no weak table, and reads from several processes no longer wait
   for each other. The difference: the entry of an ended process stays until the next process
   comes. It would keep one recording medium and one output record for each such process.
3. **Remember the last process in the variable.** Fast for the usual case of one process, but
   the pair of process and bindings must be replaced as one object, and it keeps the last
   process alive. It gains little over 2.

I would do 1 first and measure. 2 only if the lookup still shows, with a property in the
thread suite: processes that bind the state of one stream at once each see only their own, and
an ended process does not stay for more than one further process.

## What was done

Step 1, look once: `slot-value-using-class` fetches the binding a single time.

Step 2, a list instead of the weak table: `tls-table` holds a list of (process . bindings).
Readers walk it without a lock. Only the process itself writes to its entry, and the spine of the
list is never modified. The first access of a process to a variable adds its entry under the lock
and drops those of ended processes.

Medians in ms of the window in `repaint.md`, single runs with other jobs on the machine:

| | master d5b0c3bd | Step 1 | Step 2 |
|---|---|---|---|
| CLX, display | 60 | 51 | 35 |
| CLX, display in a scroller | 117 | 93 | 70 |
| CLX, one repaint | 10.8 | 8.4 | 6.5 |
| SDL2, display | 77 | 67 | 53 |
| SDL2, display in a scroller | 299 | 283 | 237 |
| SDL2, one repaint | 21 | 18 | 15 |
| CLX, 1000 flushes with nothing to show | 4.1 | 3.0 | 1.2 |

The lookup took 38 % of a display on CLX before (on 51623e2d), and 22 % after step 1. It was not
profiled again after step 2.

What is different now:

- The entry of an ended process stays until another process uses the same variable for the first
  time. It keeps the last output record of that process, and its recording medium if it had one.
- A lookup takes longer the more living processes have used one stream. Many were not measured.
- The function that makes the first value of a process, for example its recording medium, runs
  outside of the lock.
- A reader without a lock may see a new entry only if its cells are written before the list is.
  x86-64 keeps that order. On a processor with weaker order this is not shown.

Properties in the thread suite: `threads.streams.each-process-sees-its-own-state` and
`threads.streams.ended-processes-are-forgotten`, each with a planted defect.
