# Formatting probes for Genera

The forms behind `Documentation/Fork/reports/fix-formatting.md`, and what CLIM
72.0 on Genera 8.5 answered. Nothing runs them automatically.

    cd Tools/genera-oracle
    ./oracle.sh up
    for f in start text tables items equal-items graphs align-y indented-tables moved-lines table-bodies mixed-cells graph-from-root store-objects baselines arc-objects mixed-sizes table-cursor table-cursor-sizes unrecorded-text stop; do
      ./oracle.sh eval ../../Tests/properties/formatting/genera/$f.lisp
    done
    ./oracle.sh down

`start` opens a frame and defines `probe`. Each result is the name of the probe,
the cursor position afterwards and the edges of the recorded text, boxes, lines,
cells, tables and item lists. Characters are 8 by 12 with the baseline at 10, and
the vertical spacing is 2.

`moved-lines`: a body A and, behind it on the same line, a body B with an unchanged
`:cache-value` that writes "one", a line break and "two". It gives the bodies that ran, the
cursor and the output for the first display and for a redisplay with a larger A. B does not run
again and moves as a whole: after a text that is 40 wider, "two" stands at x 40 and not at 0.

`table-bodies`: the cursor in the bodies of a table, its rows and its cells. It stays where the
table began, also in a table inside a cell, and stands at the right edge of the last row after it.

`mixed-cells`: a table at 50 30 with one cell that writes "a" and draws a rectangle from 0 0 to
10 10, in both orders. The letter is written at the cursor, which is at 50 30 in the cell too, and
the rectangle at 0 0 of the cell. So the cell is 58 by 42, with the rectangle at its top left and
the letter at its bottom right.

An error is named by keywords, `:not-one-of` with the value and the choices or `:invalid-keyword`,
otherwise by the type of the condition. `refusal` in `start` makes them from the message. The
answers were first recorded with the text of the messages and rewritten by hand. A later run on
Genera gave the same errors.

In `tables`, a later run also showed the texts beside the table, "xx" and "yy", for
`graphics-after-text` and `text-table-after-text`. The answers kept here do not have them; the
cause is unknown.

`graph-from-root`: `format-graph-from-root` with a root and `format-graph-from-roots` with a list of it,
with five sets of options. Cursor, edges and order of the records are the same in each pair. The function
names `:key` and `:test` where the other one has `:duplicate-key` and `:duplicate-test`.

`store-objects`: a graph of three nodes with and without `:store-objects`. The edges are the same. With
`nil`, `graph-node-object` gives `nil` afterwards, from both functions; without the option it gives the
object. The arc drawer gets the objects of the two nodes there and not their records, so
`graph-node-object` signals an error in it.

`arc-objects`: a graph whose two paths lead to a node D, which the inferior producer makes anew each time.
The arc drawer gets the objects and not their keys. Merged by `:key`, or by `:duplicate-key` in
`format-graph-from-roots`, both arcs to D get the object that was made first. Without a key that makes them
equal, nothing is merged.

`baselines`: small letters x and z around very large letters "ag" at 50 30, plain, in a presentation,
in `updating-output` and in borders. The edges of the records do not show where the letters stand, so
the rows of their ink were read from the pixels, drawn live and after a replay. The baseline is the row
after the last one of x, a and z: 40 for small letters on a line of their own, 46 for large ones.

| Form | Cursor | x | large a | z live | z replayed |
|---|---|---|---|---|---|
| `plain` | 90 30 | 34-39, replayed 40-45 | 36-45 | 40-45 | 40-45 |
| `presented` | 90 30 | 34-39 | 36-45 | 40-45 | 34-39 |
| `updating` | 90 30 | 34-39 | 36-45 | 40-45 | 34-39 |
| `updating-after`, z and then x behind the large letters | 90 30 | 40-45, replayed 34-39 | 36-45 | 40-45 | 34-39 |
| `border` | 93 30 | 34-39 | 36-45 | 40-45 | 34-39 |
| `border-of-two-lines`, the second line small at y 52 | 93 52 | 34-39 | 36-45 | 56-61 | 56-61 |
| `border-of-two-lines-large-last`, the second line at y 44 | 77 44 | 34-39 | 50-59 | 54-59 | 48-53 |
| `border-of-a-box`, 10 high at y 0 | 21 -2 | 34-39 | | 2-7 | 2-7 |
| `border-of-a-high-box`, 40 high at y 0 | 21 28 | 34-39 | | 32-37 | 32-37 |

So text drawn live stands on the baseline of its line, whatever is around the parts of the line. In a
replay each text record has a baseline of its own. Letters that are on the page do not move for larger
ones after them, except in the replay of the plain line, which is one record. After a border the cursor
is at its right edge on the last line of the body, and that line goes on with its baseline. After a
body without text it is one line above the lower edge of the body.

`unrecorded-text`: "x" at 50 30, "ag" in a very large size with recording and drawing on or off, then
"z". The size is set inside or outside of `with-output-recording-options`; both give the same. If the
text is recorded or drawn, the cursor is at 82 30 after it. If it is neither, the cursor stays at 58 30.

`mixed-sizes`: small and very large letters, 8 and 12 wide and 12 and 20 high, in indented and filled output,
with presentations and tables. A line is as high as its highest part and the next one follows 2 below it,
whatever is around the parts. The width of filled lines counts from the indentation, also if the
indentation is inside `filling-output`: with 80 and an indentation of 24 the lines reach to 96, and the next
word would have ended at 136.

What stands otherwise there and was left alone here:

- A word that goes on in another size, or in a presentation, is broken where that begins, in
  `fill-word-of-two-sizes` and `fill-word-that-ends-in-a-presentation`. Here a word of two sizes stays whole,
  as in Franz CLIM, and a presentation is a place for a break.
- In `fill-table` the text after a table goes past the width, to 120 with 80.

`table-cursor` and `table-cursor-sizes`: the cursor after one to three tables on a line, and after tables
with small and very large letters. It stands at the right edge of the table, and above its lower edge by
the height of the line: 12, or 20 if there are very large letters on the line before the table, in any of
its cells, or in the text style around it. So tables of letters stand level, a box of 20 by 20 moves the
next table down by 8, and one of 20 by 5 moves it up by 7. A new line in a cell begins a new line, so very
large letters above small ones in one cell do not count. The other way round they do not count either,
though they are on the last line; here they do. `item-lists` fails because its lists do not fill their grid.
