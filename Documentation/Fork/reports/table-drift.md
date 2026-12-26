# Tables with cached rows drifted away

Branch `w/table-drift`, from `next` `30980475`.

## What was wrong

A table whose rows are `updating-output` records got wrong cursors at the first redisplay, also
if nothing had changed. Later its extent was wrong too. Row 100 of 160 rows, 4 pixels each, on
the null port:

| Redisplays | Start of row 100 | Bottom of the table |
|---|---|---|
| 0 | 5 | 645 |
| 1 | -20195 | 645 |
| 2 | -706995 | 645 |
| 4 | -3.9e8 | 773 |
| 8 | -1.7e13 | 133 |
| 23 | -1.0e26 | 45 |

With 8 rows the extent is wrong between the 40th and the 60th redisplay. With 1 to 3 rows it was
right for 60; the cursors were not looked at there. A table with only its cells cached kept its
extent.

## Why

`compute-new-output-records` compares the start cursor of a kept record with the cursor of the
stream to see if the record has to move. It then moved the *origin* of the record to the cursor.
The origin of a row is at its cells, which the table puts in their place after the row has
ended, so the two distances differ. The end of a row is the cursor of the next one: the error
adds up over the rows, and grows by a factor with each redisplay. Large coordinates have no
digits left for the height of a row, and the rows collapse.

The redisplay has done this since `3eaf6d52` (2025-02-12); before, it moved the record by the
distance it had compared. `d5b0c3bd`, `b0a5bdd0` and `30980475` drift alike.

## The change

The record moves by the compared distance (`move-output-record`): start, end and extent
together, with everything inside. `set-output-record-origin*` had no other caller and is gone.

**Divergence:** the `master` of upstream still moves the origin.

## Tests

- `redisplay.many-redisplays-equal-a-new-display`: 30 to 60 redisplays of up to four rows, below
  a block that can change its height. After each one the start and end cursors, the extents and
  the leaves equal those of a new display. Layouts: rows cached, cells cached, both, the whole
  table cached, tables in a table, an item list, a graph. The older properties make at most
  eight steps and compare the cursor of the stream, not those of the records.
- Three pins: rows that do not change, a cached table that moves, a row that changes its height.
- Planted defect `redisplay.kept-record-moves-from-its-origin`, the old rule.

## What was run

- The table above with the fix: row 100 starts at 5 and the bottom is at 645 after each of 23
  redisplays.
- `scripts/properties --suite redisplay` on the seeds 11 to 14, `--suite formatting` on 11:
  no failure.
- `scripts/properties --planted --suite redisplay`: 10 of 10 found.
- `scripts/test`: passes with 87 warnings, the baseline. All 72 systems load.
- No replay on a backend was run.
