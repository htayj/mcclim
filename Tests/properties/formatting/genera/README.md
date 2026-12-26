# Formatting probes for Genera

The forms behind `Documentation/Fork/reports/fix-formatting.md`, and what CLIM
72.0 on Genera 8.5 answered. Nothing runs them automatically.

    cd Tools/genera-oracle
    ./oracle.sh up
    for f in start text tables items equal-items graphs align-y indented-tables stop; do
      ./oracle.sh eval ../../Tests/properties/formatting/genera/$f.lisp
    done
    ./oracle.sh down

`start` opens a frame and defines `probe`. Each result is the name of the probe,
the cursor position afterwards and the edges of the recorded text, boxes, lines,
cells, tables and item lists. Characters are 8 by 12 with the baseline at 10, and
the vertical spacing is 2.
