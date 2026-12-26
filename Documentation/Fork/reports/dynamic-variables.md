# The weak tables behind the state of an output stream

A report only. Nothing is changed. It answers one question from the profile of raster text:
what are the weak tables for that each drawing looks into, and is there something cheaper?

Read, not tested, unless a line says "measured".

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
