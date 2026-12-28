# Formatting probes for Genera

The forms behind `Documentation/Fork/reports/fix-formatting.md`, and what CLIM
72.0 on Genera 8.5 answered. Nothing runs them automatically.

    cd Tools/genera-oracle
    ./oracle.sh up
    for f in start text tables items equal-items graphs align-y indented-tables moved-lines table-bodies mixed-cells graph-from-root store-objects mixed-sizes stop; do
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
`graph-node-object` signals an error in it. Here the arc drawer gets the records.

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
