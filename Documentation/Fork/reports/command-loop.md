# The command loop

Four faults of the command loop and one that came to light on the way.

## What was wrong, and what happens now

| Fault | Now |
|---|---|
| A command that changes the layout of another frame, or defines its class again, was abandoned after that change | Only a change of the own layout ends the command |
| `*error-output*` was not bound in a command | It is `frame-error-output`, or the stream from outside if the frame has none |
| `destroy-frame` signalled an error for a frame without a frame manager, so also the second time | It does nothing then |
| A command in the queue ran with `*unsupplied-argument-marker*` as an argument | It asks for what is missing when its turn comes |
| A disabled command that arrived while the frame waited lay in the queue until the next command | It is executed at once |

**Layouts.** `frame-layout-changed` names the frame, but the top level did not look at it. A
frame that a command calls may also change the layout of its caller. Then neither of the two
commands is abandoned: the called frame goes on, and the caller takes its new panes when its
command has returned.

**Error output.** Five things follow from the binding.

- `frame-error-output` was the first application pane, also for a frame with its own method of
  `frame-standard-output`. The warnings of the Listener went to its status line. Now the default
  is `frame-standard-output`, as the specification says.
- SBCL writes the message of the debugger, and with `--disable-debugger` the whole backtrace, to
  `*error-output*`. In a window nobody would see it, since the window waits for the debugger. So
  the debugger gets the stream from outside. A debugger that a command installs stays installed.
- A handler can write about an error before the debugger. That of `load` in SBCL does, so a
  program that is started by `load` wrote into its pane when the connection to the X server was
  lost. That failed, and the program landed in the debugger with `closed-display` instead of
  ending. A frame reports a lost port with the stream from outside now.
- While the pane itself is displayed or painted, `*error-output*` is the stream from outside.
  A warning in a repaint would otherwise write into the pane, which has to be painted for that.
- `stream-line-column` divided by the width of a character. On the null backend that is 0, and
  `warn` asks for the column. The column is 0 there now.

**Commands from outside.** `execute-command-in-frame` offers a command to the input context of
the frame. The type `command` does not accept a disabled command, so it went to the queue, and
the frame went on waiting. Now the frame stops reading if it waits for a command. A frame that
reads something else, for example an argument in a dialog, is not disturbed.

## Genera

CLIM 72.0, commands sent with `execute-command-in-frame` while the frame waits for one. The forms
and answers are in `Tests/properties/robust/genera/commands`.

- In a command `*error-output*` is the error output of the frame.
- A disabled command is executed.
- A partial command asks for its argument.

Not measured: a frame without error output, a command that comes while another one runs, and
how the question for the argument looks. For the first, the stream from outside is our choice;
Franz binds `(or (frame-error-output frame) *error-output*)` too. For the second, the command
asks when its turn comes.

## What applications will notice

- Warnings and other output to `*error-output*` in a command appear in the window, not in the
  terminal. For the old way, define a method of `frame-error-output` for the frame that returns
  the stream of the terminal.
- A pane with a display function that is displayed after each command loses such a message at
  once. A frame with such panes only should choose another stream in the same way.
- A command goes on after it has changed the layout of another frame.

## Tests

- `Tests/ledger/command-loop.lisp`: each row of the table, the debugger, and the layout of a
  caller.
- Replay `commands-from-outside`: partial and disabled commands with the real dialog, the
  warnings in the window, the layout of another frame, and `destroy-frame` twice.
