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

## Dialog fields and completion

The forms behind `Documentation/Fork/reports/fix-dialogs.md`. `dialog.expected` and
`completion.expected` hold the answers.

`completion` can be evaluated alone. `completion-hangs`, evaluated after it, gives no
answer: text with several completions, and text without one where any input is allowed.
The session may stop answering then.

The dialogs need input between the forms, with a pause of a second after each step.
`dialog-state` returns the values of each pass of the dialog and its texts with their
positions on the screen, which is where to click:

    ./oracle.sh eval .../dialog-start.lisp
    ./oracle.sh eval .../dialog-unfilled.lisp
    ./oracle.sh eval .../dialog-state.lisp
    ./oracle.sh input mouse move X Y
    ./oracle.sh input mouse click X Y --button 1
    ./oracle.sh input type 5
    ./oracle.sh input key Return

`dialog-inline` opens the dialog with a string field; `dialog-stop` ends the frame.
A click on a value opens an empty field, so Return at once is what empties it.
