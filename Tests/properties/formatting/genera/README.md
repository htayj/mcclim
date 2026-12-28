# Formatting probes for Genera

The forms behind `Documentation/Fork/reports/fix-formatting.md`, and what CLIM
72.0 on Genera 8.5 answered. Nothing runs them automatically.

    cd Tools/genera-oracle
    ./oracle.sh up
    for f in start text tables items equal-items graphs align-y indented-tables moved-lines table-bodies mixed-cells unrecorded-text stop; do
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

`unrecorded-text`: "x" at 50 30, "ag" in a very large size with recording and drawing on or off, then
"z". The size is set inside or outside of `with-output-recording-options`; both give the same. If the
text is recorded or drawn, the cursor is at 82 30 after it. If it is neither, the cursor stays at 58 30.
