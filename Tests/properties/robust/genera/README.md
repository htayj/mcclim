# Probes for the robustness findings

The forms behind `Documentation/Fork/reports/robust-fuzz.md`, and what CLIM 72.0
on Genera 8.5 answered. Nothing runs them automatically.

    cd Tools/genera-oracle
    ./oracle.sh up
    for f in start missing-default cursor stop; do
      ./oracle.sh eval ../../Tests/properties/robust/genera/$f.lisp
    done
    ./oracle.sh down

`start` opens a frame whose top level is a dialog with one query without a
default. It may give no answer within the 60 s of a request; the later forms work
all the same.

- `missing-default`: the objects passed to `present`, the condition if any, and the
  text of the dialog. The query shows the description of its type; `present` is not
  called.
- `cursor`: the cursor position at the start, after `"abc "`, after `#\d`, and after
  `"abc "` inside of a presentation. Characters are 8 wide. The position is right
  without finishing the output.
