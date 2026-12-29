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

## Faults in a running frame

The forms behind `Documentation/Fork/reports/robust-faults.md`. `fault.expected` holds
the answers.

`fault-start` opens a frame with two panes and handles every error by the first `abort`
restart, after noting the restarts. `fault-more` replaces the display function by one
with three updating lines and adds a translator. An `arm` form chooses where the next
error is signalled. `fault-log` returns the notes and compares the state of the pane
with the state at the start, and `fault-texts` returns the text in the pane with its
place on the screen.

    ./oracle.sh eval .../fault-start.lisp
    ./oracle.sh eval .../fault-arm-body.lisp
    ./oracle.sh input type Body
    ./oracle.sh input key Return
    ./oracle.sh eval .../fault-log.lisp
    ./oracle.sh eval .../fault-stop.lisp

The commands are `Answer`, `Body`, `Dialog`, `Window`, `Menu`, `Destroy` and, after
`fault-more`, `Clear` and `Leave`. For the translator, click on `row 7`.

## Commands from outside

The forms behind `Documentation/Fork/reports/command-loop.md`, in `commands`.
`commands.expected` holds the answers.

`start` opens a frame with an application pane and an interactor. The other forms send it
commands with `execute-command-in-frame` while it waits for one, and `log` returns what the
commands noted.

    ./oracle.sh eval .../commands/start.lisp
    ./oracle.sh eval .../commands/send.lisp
    ./oracle.sh eval .../commands/log.lisp
    ./oracle.sh eval .../commands/disable.lisp
    ./oracle.sh eval .../commands/send-note.lisp
    ./oracle.sh eval .../commands/log.lisp
    ./oracle.sh eval .../commands/send-partial.lisp
    ./oracle.sh eval .../commands/log.lisp
    ./oracle.sh input type --enter 5
    ./oracle.sh eval .../commands/log.lisp
    ./oracle.sh eval .../commands/stop.lisp

Not measured: a command that comes while another one runs, and how the question for the
argument looks.

## The cursor of a window stream

`window-cursor` can be evaluated alone. It opens a window with `open-window-stream` for each value
of `:initial-cursor-visibility` and closes it again. `window-cursor.expected` holds the answers.
Without the option the cursor is as with `:off`: active, but not shown. The new window does not have
the keyboard, and reading a gesture from it changes nothing.

## Processes

`processes.lisp` can be evaluated alone and takes about ten seconds. It disables, interrupts,
restarts and ends a process that counts. `processes.expected` holds the answers.

## Copies with drawing options

The forms behind `Documentation/Fork/reports/copy-areas.md`, which has the answers. `copies` draws into the
pane that `start` of `Tests/properties/render/genera` opens. For each copy, with recording off and on, it
returns the edges of the ink of the pattern, to the right of it and below it, and the number of inked pixels.
The boxes include 2 pixels of the frame of the window at the left and at the top.

One request takes more than 60 s, so evaluate the list `*copies*` in three parts.
