# Four faults of incremental redisplay

Branch `w/redisplay-audit`. Five were reported; one of them is how CLIM on Genera does it, and
stays. Each of the others has a property with a pin that failed before the change, and a planted
defect that the pin catches.

## Note for applications

- **`:cache-test` without `:cache-value` in `updating-output` now draws every time.** The old
  output stayed on the screen before, if the test said so. It is correct now, but draws more. If
  the output depends on nothing, or on something you can name, add `:cache-value`:

      (updating-output (stream :unique-id line :cache-value (line-tick line)) ...)

- **`redisplay` of a record that `updating-output` has not made replays it.** It was an error. No
  body inside it runs.
- **After `clear-output-record`, output with the same `:unique-id` is new.** This holds for the
  history, and for any record around the output that was cleared or taken out of the history.

## The faults

**A test without a value.** The specification says "the cache without a cache value is never
valid", and Franz asks for the value before it calls the test. Here the test was called with one
constant for both values, so `eql` was always true. A missing value is now noticed where the
record is updated, and `force-update-cache-test` is gone.

Two places of our own relied on the fault. The input editor used `(constantly t)` as the test, so
that only the changed lines are drawn; without a value each key would have drawn all lines. It now
gives the line as the value. `Examples/text-transformation-test.lisp` has a value too. No other
place in `Applications`, `Libraries`, `Extensions`, `Backends`, `Silex` or `Toolkits` has a test
without a value.

**`:all-new` inside, no fault.** The specification says that "all of the output done by body is
new, and will never match output previously recorded", and in the source of Franz the bodies inside
run. On Genera only the body with `:all-new` itself runs, and one inside it with the same
`:cache-value` is kept. The fork does the same, and Genera comes first, so nothing changes. A property holds it,
and `divergences.md` names it. To have a body inside run, give it a new `:cache-value`.

**An ordinary record.** Genera signals an error too, so it gives no answer. The specification says
that `redisplay-output-record` is then equivalent to `replay-output-record`. The method calls `replay`, which does not record what it draws.

**Several tests in one cache.** If the ids in a cache are compared with different functions, the
cache notes `:mismatch` instead of a function, and `decache-child-output-record` called that. It
uses the test of the record now. It also leaves the cache alone if another record has taken the
id in the meantime.

**After a clear.** The stream kept its cache when the history was cleared directly, and the next
output with the same id tried to take the old record out of a parent that was NIL. The cache is
now emptied with the history of the stream. If a record around the output was cleared or erased,
the cache still holds what was in it; so an `updating-output` that is not inside another one
looks whether the record it found is still in the history, and makes a new one if not.

## What a redisplay does

Counted on the raster backend for 160 cached rows, as lines and as a table of four columns: nothing
changed, one row changed, a new row in front, a row removed. The bodies that run, the records
replayed, the repaints, their pixels and the records in the cache are the same before and after in
all eight cases. Times were not measured.

In the input editor, a character draws one line and a motion none, in inputs of up to 21 lines
(`input.editor.a-key-draws-the-lines-that-it-changes`).

## Not checked

`Examples/unique-id-test.lisp` and `Documentation/Manual/examples/ex2c.lisp` have a `:cache-test`,
and were not read for a missing value.
