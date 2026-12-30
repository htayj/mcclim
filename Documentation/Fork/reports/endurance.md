# Many programs together, for a long time

## The driver

`Tests/gui/endurance` uses the Listener, Clouseau, the debugger, the address book, Scigraph and the
larger examples in one Lisp, as a person would. `Tests/gui/README.md` says how to run it.

- A script is a list of steps with fractions in place of coordinates: "press the third part of the
  presentations of the newest inspector". Each step means something in every state, so a script made
  from a seed can be cut into parts, and `shrink` finds a short one.
- A question about a window is answered by the process that handles its events. No answer is a hang,
  and the stacks of all processes go to the log.
- The X server tells how many windows, pixmaps, graphics contexts, pictures and cursors each client
  has (extension X-Resource). So the count knows nothing of the backend, and has what the backend
  has forgotten.
- A click never changes live objects of CLIM: in inspectors that did not get plain data only the
  left button is used, and pathnames outside of the directory of the run are not aimed at.

## Open findings of the fuzz series with seeds 202 to 206

| Finding | Cause | State |
|---|---|---|
| CLX, `text-size-test`: "Glyph won't fit in a single request" | A glyph went to the X server in one request, of 256 KB at most | Large glyphs go as strips, also with `mcclim-freetype`. Replay `huge-glyphs` and a check in `scripts/test-freetype` |
| SDL2, `drawing-tests`: no method of `CLIM-CLX::WINDOW` | The CLX frame manager told the window manager the window of the calling frame, also if that has another port | Only for a frame of the same port. Replay `app-drawing-tests-separate` |
| CLX, `drawing-tests`: `DRAW-FUNCTION` unbound | The separate frame of the example made its pane without that function | Corrected in the example. The same replay |
| CLX, `concurrent-grid`: `SHEET-IS-NOT-GRAFTED` | The processes of the example went on after its window | The example waits for them before its window goes. Replay `app-concurrent-grid-closed` |
| SDL2, `logic-cube`: the application ended without a condition | The handler that Xlib has by itself ended the process after `BadWindow` | The series ran on a commit without the handler of this fork (64fc66a7c). Replay `sdl2-failing-requests` |
| CLX, `dnd-commented`: 50 pixels differ from a repaint | They are the square that the example draws at the pointer without recording it, here over the menu bar | No fault. The picture of this example cannot be judged after `Pointer Tracking` |
| CLX, `concurrent-text` does not end when it is closed | Not reproduced: the same inputs end on the present code. A cause that fits the stack: the process that flushed a pane went on for the others as long as they wrote, so the frame could stay in its flush | A flush is handed on after one pass, see `locks.md`. Tests in `Tests/locks/finish-limits.lisp`, replay `app-concurrent-text-closed` |

## Finds of the driver

| Find | Cause | State |
|---|---|---|
| CLX: "Received CLX WINDOW-ERROR" in the log when a window closes | At `UnmapNotify` the port asks for the state of the window, which may be gone. It handles the error, but the general handler had warned already | No warning for this one question. Replay `clx-window-gone-at-unmap` |
| Both backends: Escape does not close the open list of an option pane | The list followed the pointer only | Escape closes it and keeps the value. Replay `option-pane-closed-by-key` |
| CLX without a window manager: Escape does not close a menu of the Listener | Another program had opened a window and chosen the keyboard for it. The X server had left the keyboard with the Listener, but the port sent every key to the pane that was chosen last | A key goes to the program whose window has the keyboard. Law `robust.raster.keys-stay-in-their-program`, replay `keys-with-refused-focus` |
| CLX, replay `exit-with-frames`, seldom: `NIL is not of type FIXNUM` in `COPY-AREA` | A window closed while another process drew there. `XLIB:FREE-GCONTEXT` clears the state of the graphics context in Lisp and gives it to the next one | The process that draws keeps the state. Its last output can still leave a warning about a drawable in the log. The same replay found that drawing, writing and the end of `with-output-buffered` let the error of a closed display through when the port ended, for a program that draws straight on the window with `:record nil`; they now end quietly, as `finish-output` did (replay `port-ends-in-request`, where the port ends inside each request). New text for a pane that has lost its window is still an error, `sheet-is-not-grafted`, because it has to be measured first. Replay `draw-while-window-closes` |
| Every event that came after a read one stayed alive, in a program whose queue never runs empty (found by reading in another review) | A cell that had left the queue still led to the later ones, and an old generation of the garbage collector kept it. The same for timers | The cell is cut off. Law `input.queue.taken-cells-lead-nowhere` |
| SDL2: one X colormap more for each window that was opened and closed | The SDL library, here 2.32.74: `SDL_CreateWindow` and `SDL_DestroyWindow` alone do the same without McCLIM | Not mended. The driver does not count colormaps |

Not faults: `gadget-test` draws random circles at each repaint; Scigraph keeps closed viewers to use
them again; while a program is in the debugger, its own windows do not answer, because the debugger
runs in the same process with its own events; a click on the window of another program leaves an open
menu open, on both backends.

A walk through the heap with `sb-vm:map-allocated-objects` missed frames that were certainly alive, so
the driver counts frames and sheets with weak tables that are filled when they are made.
