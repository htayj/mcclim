# Frames of a destroyed or lost port

A port ends in two ways: `destroy-port` is called, or its connection is lost. In both cases every
frame of the port now ends `:disowned`, without a frame manager. It can run again on another port.

## Note for applications

- `destroy-port` ends the frames of the port. A frame that runs leaves its top level in its own
  process, without a condition. `run-frame-top-level` returns there as after `frame-exit`.
  Before, such a frame stayed on the dead port, and its process waited for ever.
- `destroy-port` may take up to two seconds (`climi::*port-release-seconds*`), when a command of a
  frame does not return. It does not wait when it is called in the event process or in a command of
  a frame of this port.
- A command that is still running after that keeps its panes, but its windows are gone. The frame
  ends when the command returns, or earlier when the command needs the connection.
- A frame manager of an ended port takes no frames. `adopt-frame`, and so
  `make-application-frame` with this `:frame-manager`, signals `climi::port-is-terminated`.
- `destroy-frame` does nothing for a frame without a frame manager. Code that destroys the port first
  and the frame afterwards works.
- When the connection is lost, a running frame signals `climi::frame-port-terminated` once, as before.
  This now also holds when a command, a display function or the opening of the window is the
  first to meet the lost connection.
  Before, the application got the error of the backend there, on CLX `xlib:closed-display`.
  Idle frames are now disowned too.
- A window of `open-window-stream` is closed with its port, and its event process ends.
- On SDL2 a program now ends while frames still run in other processes. Before, it could hang.
- A request to SDL2 after its loop has ended signals `mcclim-sdl2::sdl2-loop-ended`, a kind of
  `sdl2-connection-lost`, with a restart that ignores the request. While the program ends, it
  returns `nil` instead.

## What was wrong

- `destroy-port` told no frame. Idle and running frames stayed on the port with their manager.
- A frame whose command destroyed its own port never ended.
- An ended port still took new frames.
- CLX closed the display first and stopped the event process afterwards. That process then read a
  closed display and signalled an error that nobody handled. Without a debugger the Lisp ended.
- In SDL2 all ports share one process, whose loop belonged to the port that started it. Windows of a
  destroyed port stayed in the table that leads from a window to its port.
- On CLX the connection was closed under a process that waited for a reply. It got a type error from
  the closed stream. Now the socket is shut down first, so that the process finds the end of the
  connection, and the stream is closed after that.
- A lost port could be reported twice, when the cleanup of its frame needed the connection again.
- A request to SDL2 waited for an answer also when the loop had ended. When a program ends, the
  loop is stopped first, and then the Lisp terminates the other processes. A frame in one of them
  destroys its window during that, and waited there for ever.
- A window went while another process painted it. On CLX the painter got a type error from a graphics
  context that had been freed. A mirror is now destroyed between two repaints. If a repaint takes
  longer than two seconds, the window is hidden and the end goes on. The process that repaints destroys
  the window when it is done. The replay `window-in-use` shows it. Each backend hides the window in its
  own way (`climi::hide-left-mirror`): the SDL2 loop still needs the port of the sheet for that.
- Open: the process of a frame that repaints its own window waits without a limit for another one that
  repaints it and hangs. Such a frame does not get to its end.

## The order in `destroy-port`

1. Forget the port, so that `find-port` makes a new one and its frame managers refuse frames.
2. End its frames while the connection works, and wait for them.
3. Mark the port dead, and look for frames once more. One may have come in between.
4. Wait for the end of the event process, then close the connection. If `destroy-port` runs in the
   event process, the connection is closed after its loop.

A lost port is marked dead first, because its connection no longer works.

## Tests

The properties are in `Tests/properties/robust/ended-ports.lisp` and use the null port. The replay
`port-ended` runs on CLX and SDL2: idle and running frames, a command that does not return, a port
destroyed by its event process, and frames that run again on a new port. On SDL2 a second port goes
on after the first is destroyed. On CLX the replay also ends an X server of its own.

The replay `exit-beside-frames` ends a program while a shown and a hidden frame run in processes of
their own. `exit-with-frames` does so while other processes draw, and `exit-with-held-lock` while
one keeps the lock of the port or of the connection. The exit then goes on after two seconds. SBCL
calls the exit hooks twice if another process than the main one calls `exit`, so this can be four.
In `exit-from-frame` a command calls `exit`.

Open, with and without the exit hook of the CLX ports:

- `exit` that a finalizer calls does not end while a frame runs.
- `exit` that the process of a frame calls does not end while another process keeps the lock of the
  connection. It waits before the first exit hook runs, so the limit does not count for it.

The replay `fault-lost-in-command` loses the connection while a command draws, and before a command
signals an error of its own. That error reaches the debugger. A handler that prints it, like the one
of `load`, writes to the output from before the window.

## An open observation

`robust.null.input-is-handled` failed with seed 4613, only in the check of the planted defects
(`scripts/properties --planted --suite robust --seed 4613`), on two states before the merge: the
work on `2a295295` that later became `19cef391`, and `00509af5`. The message was
`PLANTED-SKIPPED robust.null.input-is-handled: fails without a planted defect`. This check does not
print the trial or the condition. At `1e8b2919` the property passed with this seed in that check and
in the plain suite. The reason is not known. The check prints both now. With seed 4613 nothing is
skipped any more. The failure with seed 3119, the wheel over a closed menu, had another cause: the
states above do not scroll their menus.
