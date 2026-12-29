# The time of one key in the input editor

Branch `w/input-speed`, from `w/input-newlines`, with `next` `73fe9b84` merged.

One key in a buffer of 1000 lines of 20 characters, median of 21 keys, null port:

| Commit | In the middle | At the end |
|---|---|---|
| before | 111 ms | 193 ms |
| Read the position of an input cursor from the tree of the lines | 94 | 123 |
| Rescan without a walk when the input has no noise strings | 60 | 98 |
| Compute the extents once for each row that a redisplay keeps | 38 | 60 |
| Compare two input cursors without moving both lines in the tree | 26 | 47 |

Other sizes and CLX, before and now, in ms:

| Lines | Null, middle | Null, end | CLX, middle | CLX, end |
|---|---|---|---|---|
| 10 | 2, 2 | 2, 2 | 6, 5 | 5, 5 |
| 100 | 8, 4 | 10, 4 | 13, 8 | 16, 8 |
| 500 | 45, 11 | 69, 18 | – | – |
| 1000 | 111, 27 | 193, 45 | 130, 30 | 199, 49 |
| 2000 | 349, 61 | 568, 117 | – | – |

The two tables are from different runs: 47 and 45 ms at the end of 1000 lines are the same
within the spread of a run.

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

On `2173e52e`, before the merge of `73fe9b84`, which changes none of these files:

- `scripts/properties --suite redisplay` on the seeds 11 to 16, `records` on 11 and 12,
  `input` on 11 to 13: no failure.
- `--planted`: 9 of 9 in `redisplay`, 48 of 48 in `input`.

On `1f969bf0`, after it:

- `scripts/test`: passes with 87 warnings, the baseline. All 72 systems load.
- 23 replays on both backends: those of the Listener, of dialogs, text fields, the input
  cursor, graphs, Clouseau, Scigraph and the figure editor. All pass.

On the code before the third commit `extents-cover-the-children` passes and
`extents-are-read-a-few-times-for-each-row` fails: the extents were right, but slow.

## New properties

| Property | Planted defect |
|---|---|
| `input.buffer.linear-positions-match-a-string` | newlines are not counted |
| `input.editor.a-rescan-removes-the-noise-strings-behind-it` | the mark is not set |
| `input.buffer.cursors-compare-like-their-positions` | the order is reversed |
| `redisplay.extents-cover-the-children`: kept, moved, changed and removed rows | the extents of the live records are not computed |
| `redisplay.extents-are-read-a-few-times-for-each-row`: at most 1.5 times as often for each of 160 rows as for each of 40 | the old contents compute their extent each time |

## Reading and showing only what is needed

A profile of a key at the end of 1000 lines had two thirds of the time in the reading of the input and
one third in the redisplay.

- **Reading.** Each character took two calls of `stream-read-gesture` with a list of all arguments, a
  comparison of two lines that turned the tree of the lines, and at a newline a search from the root.
  A plain character before the edit cursor is now returned at once, and two lines are compared once
  for all of their characters. Accelerator gestures are signalled as before. Accept results, noise
  strings, new input and every subclass of the stream go the old way, so the methods of a program see
  each character.
- **Showing.** Each line has its own `updating-output`, and all of them ran for each key. Lines are now
  in chunks of about 32, with an `updating-output` around each, so a key runs one chunk. A chunk begins
  at a certain line, not at a certain number, so a new line changes only the chunk it is in.
  Input that fits in one chunk has none around it.

| Median of 10 keys, processor time in ms, profiled here with `:clx-ttf` | Before | Reading | Showing too |
|---|---:|---:|---:|
| 1000 lines, in the middle | 24.0 | 15.3 | 9.1 |
| 1000 lines, at the end | 38.7 | 25.0 | 13.5 |
| 100 lines, in the middle | 3.1 | 2.7 | 2.1 |
| 100 lines, at the end | 4.2 | 3.3 | 3.0 |

The second column was measured before newlines, which are accelerator gestures here, took the short
way too. The time still grows with the text, because CLIM reads the input again after each key.

Two more steps came later. Whether a character is an accelerator gesture is looked up once for all equal
ones, as long as the gestures stay the same. The place of the cursor is looked for in the chunk that it
is in, not in all of the text.

| Instructions for one time, in millions | Before | After |
|---|---:|---:|
| Key at the end of 1000 lines | 142.5 | 111.3 |
| Key in the middle of 1000 lines | 94.1 | 77.1 |
| Command with two arguments | 105.9 | 105.9 |

| Property | Planted defect |
|---|---|
| `input.editor.reads-again-what-is-before-the-cursor` | `input.editor.reads-again-past-the-cursor` |
| `input.editor.reading-again-looks-up-no-lines` | `input.editor.reads-again-the-long-way` |
| `input.editor.a-subclass-reads-each-character` | `input.editor.reads-past-the-methods-of-a-subclass` |
| `input.editor.a-handler-may-edit-the-input` | `input.editor.goes-on-with-the-item-before-the-signal` |
| `input.editor.keeps-no-old-answer-about-accelerators` | `input.editor.never-asks-again-about-a-character` |
| `input.editor.finds-the-cursor-in-its-chunk` | `input.editor.counts-from-the-wrong-line` |
| `input.editor.chunks-hold-all-lines` | `input.editor.never-divides-a-chunk` |
| `input.editor.shows-what-it-would-show-anew` | `input.editor.shows-old-lines` |

## One long line

The tables above have short lines. In one line of many characters the time of a key grew with the
square of the length. The editor wrote the line again one character at a time, and all of the text was
measured for each. It now writes characters that follow each other as one string. The search for the end
of a line looks at 128 characters first, and guesses from the widths that it has found.

`7844996378b2` against `d26d201ca` on CLX, on a quiet machine: median of the time until the key is shown,
3 calls before and 20 after. For 2,000 characters before, only the range is known.

| Second and later keys at a place | Before | After | Calls above 16 ms |
|---|---:|---:|---:|
| 2,000 characters, at the start | 155 to 160 ms | 5.0 ms | none |
| 2,000 characters, in the middle | 155 to 160 | 5.1 | none |
| 2,000 characters, at the end | 155 to 160 | 5.3 | none |
| 10,000 characters, at the start | 3305 | 13.7 | 1 of 20 |
| 10,000 characters, in the middle | 3353 | 15.2 | 5 of 20 |
| 10,000 characters, at the end | 3291 | 16.7 | 16 of 20 |

**The limit of 16 ms is not kept everywhere.** At 10,000 characters it is missed at the end, and the
first key at a new place is slower:

| First key at a new place, after | At the start | In the middle | At the end |
|---|---:|---:|---:|
| 2,000 characters | 19.0 ms | 7.5 ms | 7.4 ms |
| 10,000 characters | 27.6 | 17.1 | 18.2 |

Other keys at 10,000 characters: the whole text at once takes 45.6 ms, 3348 before. `Left` takes 4.1 ms
in the middle and 5.7 at the end, 4.3 and 6.4 before. At the start it may be slower than before, 10.9 ms
against 9.2, with 4.0 MB allocated against 2.9. With 3 calls before, this is a hint and no proof.
