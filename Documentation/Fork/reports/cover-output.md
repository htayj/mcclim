# Output and presentation coverage

The assigned part of `coverage-never-entered.tsv` has 34 entries. Eight laws in
`Tests/properties/{records,presentations}` exercise the protocols, not method
bodies by hand. Three entries are shadowed on SBCL: `presentation-type-of` on
`number`, `real` and `rational`. Every actual number dispatches to `integer`,
`ratio`, `float` or `complex` first. The law checks those answers against
`presentations/genera/75-types-of-objects.expected`. It calls the otherwise
inline `presentation-type-name` out of line.

## Changes for applications

- `f15b388b1`: `presentation-type-direct-supertypes` returned `nil` for a plain
  class with two plain CLOS parents. It now reads direct superclasses without
  requiring class finalization. CLIM II §23 makes non-built-in CLOS classes
  presentation types even without an explicit definition. The private walk for
  method and translator dispatch did not change.
- `47d886430`: clearing a graphics leaf signalled `Cannot clear`. It has no
  children to remove under §16. Clearing it now preserves its bounds and parent.
  Adding a child is still an error; deletion still respects `errorp`.
- `b1aa3ddfe`: after moving a rectangle, rebuilding an ancestor changed the
  clipping record's bounds from `(9 6 26 21)` to `(1 2 33 30)`. The recursive
  walk bypassed the clipping method. It now clips each compound record that
  needs it before its parent indexes it, without a new region operation on
  leaves. This follows the fork's deliberate choice in `fix-records.md` to
  bound clipped output more tightly than Genera does.

`bb2b131c9` adds the other five laws: character recording across changes of the
recording flag, page corners and baseline in both writing axes, wrapped replay
compared with drawing a record as a design, pixmap depth and history isolation,
and clearing the child ID cache of an updating record. The character law calls
`stream-add-character-output` directly. It does not assert which hook a Gray
stream uses for `write-char`.

## Checks

- `scripts/properties --replay presentations.type-of.names-and-parents:4407:0:2`
  failed with no parents before the change (shrunk to `0 2`), passed on
  `f15b388b1`.
- Targeted SBCL run using the property harness's `run-pinned`: **20 failures in
  40 cases** on `964435f3e` with the new records tests, **40 passed** on
  `bb2b131c9`. These were the eight new pins, three further offsets for each
  of rectangle, polygon, ellipse, union, intersection, difference, everywhere
  and nowhere, and eight combinations of page and line directions. Clip cases
  compare both extents and raster replay with a freshly built record.
- On `bb2b131c9` each of the eight new planted defects failed its own pin with
  `PROPERTY-VIOLATION`. The property build passed.
- Null pane, 500 rows with two graphics cells each, 4,501 descendants. After
  three warm-up calls, ten calls to `tree-recompute-extent` made **0** calls
  counted by a `region-intersection` before method and allocated **0** bytes
  by `sb-ext:get-bytes-consed`, both before and after. No timing measurement.
- `8ee1015b3` also checks hits on the enclosing record inside and beside a
  rectangular clip. **56 passed, 0 failed**: eight pins with temporary call
  counters and six offsets per clip kind without counters. The pins entered
  **31 of 34** targets, counting the moved clipping hook under its new name.
  Only the three numeric fallback methods above had zero calls.
- Not run here: whole suites, lint, GUI replays, SB-COVER or live Genera.
