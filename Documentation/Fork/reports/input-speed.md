# The time of one key in the input editor

Branch `w/input-speed`, from `w/input-newlines`.

One key in a buffer of 1000 lines of 20 characters, median of 21 keys, null port:

| Commit | In the middle | At the end |
|---|---|---|
| before | 111 ms | 193 ms |
| Read the position of an input cursor from the tree of the lines | 94 | 123 |
| Rescan without a walk when the input has no noise strings | 60 | 98 |
| Compute the extents once for each row that a redisplay keeps | 38 | 60 |
| Compare two input cursors without moving both lines in the tree | 26 | 47 |

OPEN: 2000 lines, CLX

What is left is mostly the reading of the whole input again for each key, and one
`updating-output` for each line. The reading was left as it is.

## The position of a cursor

Cluffer keeps the lines in a tree, and each node counts the lines and the items below it.
Insertion, deletion, splitting and joining keep these counts. With the line of the cursor at
the root, all that is on the left of it is before the cursor. So no sums of our own are needed.
The code uses unexported names of Cluffer, as `internal-buffer-string` did before.

A position before the start of the buffer leaves the cursor in its place, as one after the end
does. It gave a cursor in front of its line.

## Noise strings

`reset-scan-pointer` takes the noise strings behind the scan pointer out of the buffer. The
buffer notes when one is inserted: each insertion calls `cluffer:insert-item`, and a method for
noise strings sets the mark. A rescan from the start takes out all of them and clears it.

## The extents in a redisplay

Two things computed the extent of a parent from all its children, for each row:

- **A row that is kept** leaves the old contents of the updating output record. They are thrown
  away, so they keep the extent they had. The area to erase is remembered before.
- **A row that moves** was added to the new contents at its old place, then moved. It is moved
  while it has no parent.

How often the extents of the rows are read when one row is added:

| New row | 40 rows, before | 160 rows, before | 40 rows, now | 160 rows, now |
|---|---|---|---|---|
| in front | 3927 | 54087 | 487 | 1927 |
| in the middle | 3287 | 46727 | 347 | 1367 |
| at the end | 1847 | 26567 | 207 | 807 |

**A limit.** A program that takes a record out of the old contents itself, after rows have left
it, and shows it again gets a record that can be larger than what is in it.
`tree-recompute-extent` puts that right.

## The comparison of two cursors

The reader compares the edit cursor with the scan cursor for each character. Asking for the
number of a line moves it to the root, so the two lines took turns. Now the first is moved, and
the other is looked for up to 8 steps below it. If it is not there, the numbers are compared.

## What was run

OPEN

## New properties

| Property | Planted defect |
|---|---|
| `input.buffer.linear-positions-match-a-string` | newlines are not counted |
| `input.editor.a-rescan-removes-the-noise-strings-behind-it` | the mark is not set |
| `input.buffer.cursors-compare-like-their-positions` | the order is reversed |
| `redisplay.extents-cover-the-children`: kept, moved, changed and removed rows | the extents of the live records are not computed |
| `redisplay.extents-are-read-a-few-times-for-each-row`: at most 1.5 times as often for each of 160 rows as for each of 40 | the old contents compute their extent each time |
