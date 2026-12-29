# GUI replays

A replay starts an application on a private Xvfb, sends it XTest input with
`xdotool`, takes screenshots, and exits with the application's exit status.

    nix develop -c scripts/gui-replay Tests/gui/smoke   # path, contains a slash
    nix develop -c scripts/gui-replay CASE              # Tests/gui/replays/CASE
    nix develop -c scripts/gui-replay CASE 40 0         # arguments for input.lisp

On the shared machine, prefix the command with `agent-job --memory-max 4G --`.
`--output DIR` chooses the output directory and `--timeout SECONDS` the limit
for the whole replay (default 900); see Time limits.

## Adding a case

Create `Tests/gui/replays/CASE/` with these files:

| File         | Required | Contents                                                      |
|--------------|----------|---------------------------------------------------------------|
| `app.lisp`   | yes      | Loaded in the application process. Defines and runs the frame |
| `input.lisp` | yes      | Loaded in the driver process. Defines `exercise`              |
| `systems`    | no       | ASDF systems to load first, one per line. Default: `mcclim`   |
| `runs`       | no       | Argument sets for `scripts/gui-replay-all`, one per line      |
| `backends`   | no       | The backends it is for, `clx` or `sdl2`, one per line         |

`app.lisp` must run the frame in the main thread and return when the frame
exits; SBCL then exits 0. An unhandled condition makes it exit 1. An application
that exits 0 before the end of `app.lisp` has failed, for example by the outermost
`abort` restart. One that must exit itself calls `(gui-log:leave :code code)`. Log with
`(gui-log:note control arguments...)`, which writes one line to `app.log`. The
standard streams are shared with other threads, such as the logger of the SDL2
loop, which damage lines. Inside a command, `*standard-output*` is a CLIM pane.

`input.lisp` starts with `(in-package "GUI-DRIVER")` and defines a function
`exercise` of no arguments. It should end by making the application quit.
Signal an error, for example with `assert`, to fail the replay.

`smoke/` is a complete small example. The application sees no window manager
unless one is asked for, no user configuration and no Quicklisp. The screen is
1280x900x24, or what the file `screen` of the case says.
Nothing gives the keyboard back when a menu closes on SDL2, so call
`(xd "windowfocus" *win*)` before typing after a menu.

The `command-output-*` cases share one application. `command-output-visible`
checks that output of commands and callbacks appears without `finish-output`,
`command-output-buffered` that output buffered on purpose does not, and
`command-output-driver` checks `*arguments*` and `diff`.

## Endurance

`Tests/gui/endurance` uses the Listener, Clouseau, the debugger, the address book, Scigraph and
the larger examples together, as a person would: commands, forms that fail, menus, dialogs,
drawing, scrolling, resizing and closing.

    nix develop -c scripts/gui-replay --timeout 5000 Tests/gui/endurance random SEED STEPS
    nix develop -c scripts/gui-replay --timeout 5000 Tests/gui/endurance steps FILE
    nix develop -c scripts/gui-replay --timeout 5000 Tests/gui/endurance shrink FILE TEXT

- `random` makes the script from the seed alone and writes it to `steps.lisp` in the output.
- `steps` runs such a file. Each step means something in every state, so any part of a script
  can be run. A step whose window or target does not exist does nothing.
- `shrink` starts the application anew for each try and leaves out the steps that are not needed
  for a find that contains TEXT. The result is `shrunk.lisp` in the output.

After about 45 steps come the checks of `:minute`: debuggers, dialogs and menus can be left,
every window answers, every picture equals its full repaint, and the log is clean. After five of
them `:lap` closes everything except one empty Listener and counts the heap, threads, files,
frames, sheets, and what all clients hold in the X server. What grows in three laps one
after the other is a find; the first lap does not count. An error is planned if a `planned-error` was signalled or a form that
the user typed failed; every other one is a find. Both go to the CLIM debugger.

A run goes on after a find, unless a window no longer answers or the application has ended. It
fails at its end with the list. The replay `endurance` is a short run, and `endurance-planted`
shows that each check finds a defect that was planted for it.

## Window managers

`--wm openbox` or `--wm i3` starts that window manager on the private screen before the
application. openbox puts windows into frames and runs with its own defaults. i3 tiles them,
with `wm/i3.conf`. A case can bring its own settings in `openbox.conf` or `i3.conf`. The output is in `wm.log`. A window manager decides about the place, the
size and the focus of a window, so a case that checks these may fail for a good reason.
`*win*` and `visible-windows` are always the windows of the application, not the frames.
`scripts/BACKEND-WM-known-failures.txt` lists the runs that fail only with that window manager.

## Running every case

    nix develop -c scripts/gui-replay-all

This runs each case in `Tests/gui/replays/`, prints the exit status of each
run and exits 1 if any is nonzero. A case with a `runs` file is run once for
each nonblank line, with the words of that line as arguments. Words are split
at whitespace; quoting is not supported. Other cases are run once without
arguments. `--output DIR` writes each run to `DIR/CASE-N`, and
`--timeout SECONDS` applies to each run.

A case with a file `backends` is left out on every other backend, and the summary
says so: `not for clx: ...`. Use it only for a case that has nothing to check there.
Run every other new case on both backends.

## Driver functions

Coordinates are relative to the application window. An optional last argument
`wait` is the shortest pause in seconds after the action. The driver then also
waits for the application to settle.

| Function                         | Effect                                                    |
|----------------------------------|-----------------------------------------------------------|
| `(click x y [wait])`             | Move, then press and release the left button              |
| `(move x y [wait])`              | Move the pointer                                          |
| `(away)`                         | Move the pointer off the window                           |
| `(enter string [wait])`          | Type a string and Return                                  |
| `(key keysym...)`                | Press keys, for example `(key "ctrl+q")`                  |
| `(resize width height [wait])`   | Resize the window                                         |
| `(snap name [root])`             | Save `name.png`; with `root`, the whole screen with menus |
| `(diff name-1 name-2)`           | Print and return the number of differing pixels           |
| `(wait-for-log text)`            | Wait for `text` in `app.log`, else signal                 |
| `(wait-until function)`          | Poll until `function` returns true, or return `NIL`       |
| `(settle)`                       | Wait until application and X server are idle for 0.14 s   |
| `(visible-windows)`              | X ids of the visible top-level windows                    |
| `(app-alive-p)`                  | Whether the application is still running                  |
| `(xd argument...)`               | Run `xdotool` and return its output lines                 |

`*win*` is the X id of the application window, `*proc*` the application
process and `*arguments*` the list of extra command line arguments (strings),
or `NIL` when none were given. `diff` compares colours, also when one of the
images was saved in grayscale; the images must have the same size.
One `xd` call with several chained `mousemove` commands moves the pointer
without pauses. A `sleep` command in an `xd` call also waits for the application
to settle, except in a call that uses `type`. `xmessage` is available for covering and exposing a window.

Prefer `wait-for-log` or `wait-until` to a fixed pause when the test depends on
the application having finished something.

## Time limits

A limit is meant to catch an application that is stuck, not a busy machine. The
driver looks in `/proc` at every thread of the X server, the application and the
programs it started. A thread that runs, waits for a processor or waits for the
disk is busy.

- `wait-until` and `wait-for-log` take `:timeout`, default 10. They give up when
  nothing was busy for that many seconds in total, or when the observed processes
  have used three times that many seconds of user CPU time.
- `click`, `move`, `enter`, `resize` and `snap` call `settle`, which signals if
  the application uses 30 s of CPU time without becoming idle.
- The whole replay may take 60 s times `MCCLIM_GUI_TIME_SCALE`, a positive
  integer, default 15, or `--timeout`. Only this limit counts elapsed time.

On an idle machine, an application that waits forever is given up after about
10 s and one that loops after about 30 s, or 30 s and 90 s if it never opens a
window. The worst case for one replay is
900 s plus 40 s for the outer `timeout`. The build before the replay has no
limit.

## Output

Each run writes to its own directory, `Tests/gui/output/CASE-TIME-XXXX` unless
`--output` is given:

- `build.log`: compilation of the systems
- `app.log`: output of the application, including the path McCLIM came from
- `app.end`: written when the application got to its end
- `run.log`: output of the driver and the application's exit status
- `start.png` and one file per `snap`

## Exit status

| Status | Meaning                                                               |
|--------|-----------------------------------------------------------------------|
| 0      | The application got to its end and `exercise` signalled nothing       |
| 1      | Unhandled condition in the application, or the build failed           |
| 2      | Bad command line or missing case file                                 |
| 124    | The application did not exit after `exercise` returned                |
| 125    | `exercise` failed, timed out or left the driver, or the application   |
|        | exited 0 before its end                                               |
| other  | The application's own status; 128 + N if signal N killed it           |

If the application exits nonzero, its status wins over a driver error.

## Porting scripts written for the earlier driver

`click`, `away`, `snap`, `diff`, `resize`, `xd`, `path`, `*win*` and `*proc*`
behave as before, except that `away` parks the pointer lower on the screen.
Put `(in-package "GUI-DRIVER")` first, move the
application setup to `app.lisp`, and read `(first *arguments*)` where the
script read `(fourth *opts*)`. `*tag*` and `*target*` are gone.
