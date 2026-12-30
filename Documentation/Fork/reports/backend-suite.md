# The suite that a backend runs against itself

The plan is section 7 of `Documentation/Fork/backend-contract.md`, the use is described in
`Tests/properties/README.md`. This report grows with each step.

## Step 1: skeleton, port, graft, first refusals

Subjects: `scripted`, the model server of the sheets module with a port that waits in real
time, and `null`. No library code is changed.

| Property | Law |
|---|---|
| `port.found-again` | after any sequence of finding, destroying and destroying again, `find-port` gives the live port or a new one, and only the live one is listed |
| `port.modifier-state` | one integer |
| `port.timeout` | `nil :timeout`, not before the time and less than 5 s after it |
| `port.wait-function-comes-first` | a wait function that is true already ends the call at once, with any timeout |
| `port.wait-function-ends-the-wait` | one that becomes true ends the wait |
| `graft.found-again` | one graft for each orientation and unit |
| `graft.region-is-its-size` | the region is 0 0 width height |
| `graft.units-agree` | positive sizes, and inches times 25.4 is millimeters within 1/2 |
| `graft.screen-is-one` | 1 in `:screen-sized` |
| `refusal.*` | a missing capability returns `nil`, changes nothing and does not warn |

Nine of these failed on `null` when the suite was new. The next section mends them.

Each property has a planted defect, in `scripted` or, for the refusals that `scripted`
does not have, in `null`.

## The mends that step 1 asked for

> **For applications: a program on the Null backend has a screen of 1920 by 1080.**
> Before, `graft-width` and `graft-height` returned `nil` and the region of the graft was
> 100 by 100. A frame without a size of its own is now at most as large as that screen, as
> on the other backends.

> **For applications: a backend without grabs or without a way to move the pointer says so
> by returning `nil`.** Before, `port-grab-pointer` warned and setting
> `pointer-screen-position` or `pointer-position` was an error. `with-pointer-grabbed`
> still warns that it has no grab.

| Where | Before | Now |
|---|---|---|
| Null: `graft-width`, `graft-height` | `nil` | 1920 by 1080 at 96 dots per inch, in all four units; the region is the same |
| Null: `port-modifier-state` | `nil` | 0 |
| Null: `raise-mirror`, `bury-mirror`, `set-mirror-name`, `set-mirror-icon` | no method | `nil` |
| Core: `(setf pointer-screen-position)` on a pointer that cannot be moved | an error | `nil` |
| Core: `port-grab-pointer`, `port-ungrab-pointer` on a port without grabs | a warning | `nil` |
| SVG: size of the graft in `:screen-sized`, and a graft with these units | an error; only `:screen` was known | 1; `:screen` still works |
| SDL2: `process-next-event` with a timeout, in a program without processes | divided the seconds by 1000, so that anything below 1000 s was no wait at all | waits for that time, also when events arrive that mean nothing to CLIM |

The first five rows and SVG are held by the backend suite, SDL2 by the replay
`port-timeout`.

SVG is a subject of the suite from here on.

## Step 2: every backend

`scripts/conformance SUBJECT...` builds once and runs each subject with an X server of its
own, all at the same time. The nine subjects take about a minute and a half with the build.
`raster`, `ps`, `pdf` and `svg` need no display, so the ordinary property run has them too.

| Subject | Known failures |
|---|---|
| all | none |

SVG gave each server path an id of its own, so `find-port` never found a port again. Only the path
of an output has the id now, as the paths of PostScript and PDF have the stream. Two outputs at the
same time, one inside of the other or in two processes, do not mix.

**A destroyed port on CLX.** `destroy-port` closed the display and only then stopped the event
process. In between that process read from a closed display and signalled an error that
nobody handled; a Lisp without a debugger ended. The first run of the suite ended this way on
`clx` and `clx-fb`. The property `port.ends-quietly` finds and destroys ports, with and
without a short pause between the two steps, and collects the errors of other processes.
This is mended: the core now waits for the end of the event process before the backend closes
the display, see [ended-ports.md](ended-ports.md). The property runs on both.

Mended here:

| Where | Before | Now |
|---|---|---|
| Core: `port-modifier-state` of a port without a method, that is RasterImage, PostScript, PDF and SVG | no method | 0 |
| CLX: `port-modifier-state` | the modifiers and three flags | the modifiers, as on the other backends |
| RasterImage: `graft-orientation` | always `:graphics`, although it draws as `:default`; `find-graft` never found the graft again and made a new one each time | what was asked for, `:default` if nothing was |

The other properties run without processes where a backend allows it, so that nothing but the
property reads events. SDL2 is listed as lacking `:single-process`, for the reason under
Open; the replay `port-timeout` holds its timeout instead.

A wait function that becomes true is asked for at the latest when the timeout ends. Without
a timeout CLX and SDL2 ask again only when an event arrives, so the property gives one.

`port.ends-quietly` has no planted defect: no subject that runs without a display has an
event process. `clx` and `clx-fb` failed it before the mend, which shows that it can fail.

## Icons, and requests to SDL2 that fail

> **For applications: any pattern can be the icon of a frame.** Before, only an image
> pattern worked. An indexed pattern ended the event loop of SDL2 for all windows and gave a
> window on CLX the wrong colors without an error.

| Where | Before | Now |
|---|---|---|
| SDL2: an icon that is not an image pattern | an error in the thread of SDL2, whose loop ended, and with it every window | the process that sets the icon makes an image of it first |
| SDL2: an error in any request | the same; the caller got the condition as a value | the caller gets the error. If nobody waits for the answer, it is logged. The loop goes on. A lost connection still ends it |
| CLX, CLX-fb: such an icon | a stencil was an error, an indexed pattern gave its indices as colors | the colors of the pattern |
| CLX-fb: the icon that a frame has when it opens | ignored | installed |

`clim-backend:image-of-pattern` makes the image for all three. +foreground-ink+ is black
there and +background-ink+ white, since nothing is drawn.

`window.icon-keeps-its-colors` reads the icon as a window manager does, from the property of
the X window over a connection of its own. The new capability `:x-windows` says that this is
possible. `window.icon` and `window.wrong-icon-hurts-only-the-caller` need no X window: they
check that setting an icon leaves the port alive and no error in another process. The replay
`sdl2-failing-requests` lets requests fail in the three ways a caller can wait: always, for a
time, and not at all.

## A request that the X server refuses

> **For applications: SDL2 no longer ends the program when an X request fails.** The log gets a
> line with the error, the request and the window.

SDL2 wakes its loop with an event to one of its windows. It sends it over a second connection,
in the process that pushes an event. If the window is gone by then, the server refuses the
request, and the handler that Xlib has by itself ends the program. It was seen in a series of
random input and once while a port was closed right before the next one opened.

- The backend sets a handler as soon as SDL2 has started, and keeps it until SDL2 has quit.
  SDL2 sets handlers of its own for a moment and puts back the one it found.
- Xlib has one handler for the whole program. If another library has set one before, it keeps
  the errors of all displays but the main one of SDL2, and is put back at the end. In such a
  program an error of the second connection of SDL2 goes to that handler too, because the
  backend cannot tell this connection from one of the other library.
- A lost connection is treated as before. CLX does not use Xlib.

Replays: `sdl2-lost-window` sends an event to a window that is gone, from the loop and from
another process. `sdl2-other-x-client` has a second client with its own handler, before,
during and after the port.

## Step 3: text

> **For applications: text of several lines moves on PostScript and PDF if it is aligned at its
> center or bottom.** It now stands where `:align-y` says. On the other backends nothing moves.

`text.*` has nine properties: the size of a line, several lines, a part of a string, a
character for a string, fixed width, the ink and its end, the ink of several lines, and a font
for every style. They use a medium that has no window. The capabilities `:text-widths` and
`:fonts` are new; Null lacks both, the scripted subject lacks `:fonts`.

| Where | Before | Now |
|---|---|---|
| Core: `text-bounding-rectangle*` of several lines | each line moved on by the height of its ink, and the end was that of the last line alone | the lines are as far apart as they are drawn, and the end agrees with `text-size` |
| Core: `text-bounding-rectangle*` of a character | an error | as for a string of one character |
| Null: the ink of a text | top and bottom exchanged, so it had no height | from the ascent to the descent |

What moves, for lines "acne" in the default style; y grows downward:

| Backend | Lines | Bottom of the ink before, now | `:center` moves up by | `:bottom` moves up by |
|---|---|---|---|---|
| PostScript | 2 | 7.95, 13.16 | 2.60 | 5.21 |
| PostScript | 3 | 15.69, 26.11 | 5.21 | 10.42 |
| PostScript | 4 | 23.44, 39.06 | 7.81 | 15.62 |
| CLX | 2, 3, 4 | 29, 53, 77 both times | 0 | 0 |
| RasterImage | 2, 3, 4 | 16, 29, 42 both times | 0 | 0 |

The TrueType backends give the height of the line as that of the ink, so only the end was
wrong there. `:top`, `:baseline` and text of one line move nowhere. PDF measures text with the
same code as PostScript.

Text on Null has a height now, as on every other backend, and the layout of lines uses it. Three
tests had relied on flat text: a property wrote more lines than its pane can show, another
moved the pointer from one mark to empty ground where now the next mark is, and
`ledger.input-cursor` expected the cursor beside a tall object at the top of the line. On CLX
it has always stood at the top of the object, 24 and not 5, because the origin of the object is
on the baseline. The test expects that now. Genera was not asked.

## Step 4: reading pixels

`Tests/properties/backend/pixels.lisp` reads what a backend has drawn in one of two ways: from the
image of the renderer, or from the X server. It compares each of 40 by 30 pixels with a model.

| Property | What it asks | Backends |
|---|---|---|
| `backend.pixels.rectangles-are-exact` | Rectangles and cleared areas at thirds of a pixel on a pixmap, with a clip, a translation and opaque colors | raster, clx, clx-fb, sdl2 |
| `backend.pixels.halves-are-rounded-up` | The same with edges on the centers of pixels | the same |
| `backend.pixmap.output-can-be-finished` | `medium-finish-output` and `medium-force-output` on the medium of a pixmap | the same |
| `backend.window.starts-as-its-sheet` | The window of an enabled sheet is shown, that of a disabled one is not | clx, clx-fb, sdl2 |
| `backend.window.starts-at-its-place` | Another client sees the window of an enabled sheet shown at the place of the sheet from the start, not moved there afterwards | the same |
| `backend.window.pixels-reach-the-screen` | The X window has the pixels of the model, read over a connection of its own. On clx-fb and sdl2 the image of the mirror has them too | the same |

What they found, listed as known failures:

| Backends | Failure |
|---|---|
| raster, clx-fb, sdl2 | The renderer rounds an edge on the center of a pixel down. The rule is half up, as on CLX and on Genera, see section 2.6 of the contract. Mended, see below |
| clx, clx-fb, sdl2 | Finishing or forcing the output to a pixmap is an error. Each has a method that takes the pixmap for a window. Mended, see below |
| sdl2 | A top-level sheet that is enabled when it gets its window is not shown. Frames do not meet this: they enable the sheet afterwards. Mended, see below |
| clx, clx-fb | The window of a sheet that is enabled from the start is seen at (-5 -5) first and then moved to its place. Frames do not meet this either. Mended, see below |

Two planted defects on raster, a rectangle that is a pixel too wide and a clearing that ignores
the clip, are caught by `backend.pixels.rectangles-are-exact`. The properties about windows have
none, since planted defects are not checked on a display.

## A window that is enabled from the start

The SDL2 methods of `realize-mirror` for top-level sheets left the window hidden also when the sheet
was enabled. Those for menus showed it, but before the sheet's transformation had given it its place,
so it could have jumped. Now `note-sheet-grafted-internal` has an `:after` method for the port, which
runs when the window is made and placed, and shows it through `enable-mirror`. This also tells the
window manager the limits of the size. Frames and menus of CLIM enable their sheets later, so
they are not concerned.

Planted defects are not checked on a display. Instead both properties ran with the old code:
the window stayed unmapped and both failed, on their pins and on random cases.

CLX showed the window as soon as it was made, at (-5 -5), and then moved it. It shows the window of a
top-level sheet in the same place as SDL2 now. A window inside of another is shown as before.

## Finishing the output to a pixmap

`medium-finish-output` and `medium-force-output` on the medium of `with-output-to-pixmap` were
errors on CLX, CLX-fb and SDL2. On CLX, `with-output-buffered` asks the same question of the
drawable. The methods took it for a window:

| Backend | Error before |
|---|---|
| CLX | No method of `buffering-p` for a pixmap |
| CLX-fb | The slot `change-count` is missing |
| SDL2 | No method of `sdl2-resource-deallocated-p` for a pixmap |

A pixmap has nothing to show, so CLX says that its output is not held back, and still waits for
the server, and CLX-fb and SDL2 copy only a window to the screen. An application can now call
these functions wherever it draws.

## The renderer rounds halves up

An edge exactly on the center of a pixel went down in the renderer and up on CLX. Genera takes it
up on all four sides, for rectangles, for polygons with the same corners and for shapes that share
an edge (`Tests/properties/render/genera/half-edges.lisp`). RasterImage, CLX-fb and SDL2 do the
same now.

| Place | Change |
|---|---|
| `first-pixel`, for filled rectangles, cleared areas, rectangular clipping regions and the origin of a text | `round-coordinate` instead of `(ceiling (- edge 1/2))` |
| `+pixel-center+`, for other clipping regions | A point just before the center instead of just after it |
| `fill-strips`, for clipping regions of several rectangles | The exception for an edge between that point and the center lies on the other side |
| `shows-pixels-of-p`, which decides whether a clip hides a recorded shape | The same rule, which is that of CLX as well |

The color of a pattern at a pixel had to follow, in `design-ink` of a transformed pattern. The
center of a pixel between two cells belongs to the cell on its left or above it.

What applications notice on these backends, only for an edge or a text exactly at half a pixel:

- A filled rectangle, a cleared area or a clipping region is one pixel further right or down. Its
  size is the same.
- A rectangle of width .5 shows a pixel from 0 to .5 and none from .5 to 1. It was the reverse.
- A text is one pixel further right or down.
- A pattern at half a pixel is one pixel further right or down.
- A pattern scaled to half its size shows the first of each two columns and rows, not the second.
  CLX did so before.

Not changed: filled polygons with slanted edges, whose pixel at such an edge is half covered as
before, and the copies of images and pixmaps, which went up already. Lines follow in the next
section.

## Level and upright lines have whole pixels

The renderer drew a line of thickness 1 at a whole place as two gray rows. Genera and CLX have one
rule for lines and for outlines of upright rectangles, seen on Genera for thickness 1 to 4 at whole
places and at .5: the place is rounded, a half goes up, to c, and the stroke has as many pixels as
it is thick, from c minus half the thickness, rounded down. RasterImage, CLX-fb and SDL2 do the same
now for paths whose segments are all level or upright. A path with a slanted segment stays smooth
as a whole, so that its corners do not break.

| Case | Renderer now | CLX |
|---|---|---|
| Thickness that is not whole | rounded, a half to the even number, 1 at least | the same, but below 1 the line has its end pixel too |
| Butt and square ends, mitered corners | whole pixels | the same |
| Dashes | lengths rounded, 1 at least | rounded. A length below .5 becomes 0, which gives a wrong pattern |
| Round ends and corners | square up to thickness 3, smooth above | square for 1 and 3, a pixel is missing for 2, steps above |
| Cut corners (`:bevel`, `:none`) | whole for thickness 1, a smooth cut above | whole for 1, a pixel is missing above |
| Outline of a rectangle without width or height | a line | nothing |
| A pane with a scaling | as before, smooth, and the thickness is scaled | the thickness is not scaled |

The ink of a line at .5 lies up to a pixel outside of the bounds of its record, as on CLX. Repaints
cover that already: `region-of-whole-pixels` widens each of them. The bounds are as they were.
Only a record with a clipping region had to learn it. A line whose bounds end where its clip begins
was taken for hidden, and its pixels inside of the clip were not drawn. CLX had this fault before: of a
line of 40 pixels at 20.5, with a clip from 21, none was there after drawing or after a repaint of its
place, and all were after a repaint of the whole pane. SDL2 had its ink in row 20, outside of the clip.

## One clock for waits and timers

`backend.clx.port.timeout` failed once: a wait of 40 ms ended after 39.25 ms. The waits read
`get-internal-real-time`, which moves with the tick of the kernel, in steps of 1 to 4 ms. The queues of events and their timers turned it
into seconds as a single float as well, whose steps grow with the time that the program runs, to 8 ms
after a day and 62 ms after ten.

`Silex/system/clock.lisp` has the one clock now: `clock-time`, the monotonic clock of the system in
whole nanoseconds, a fixnum. Seconds are only at the borders, `clock-deadline` for a limit that a caller
gives and `clock-seconds-until` for a wait of the system, which is rounded up. The queues, the timers,
`process-wait-with-timeout`, the clipboard and the event loops of CLX and SDL2 use it.
`climi::*clock-offset*` lets a test see a program that has run for days.

200 waits of 7 ms each, on a kernel with a tick of 1 ms:

| Wait | Before, first day | Before, after ten days | Now, both |
|---|---|---|---|
| Queue with a limit | 7.0 to 8.0 ms | 53 to 66 ms | 7.1 to 7.3 ms |
| Timer | 7.0 to 8.0 ms | 0 to 0.03 ms, all early | 7.1 to 9.2 ms |
| `process-wait-with-timeout` | 6.0 to 7.0 ms, 199 early | 6.0 to 7.1 ms, 198 early | 7.0 ms |

## Step 5: pixmaps and copies

`copies.lisp` compares copies with a model that has the pictures of the source and the target. A copy
goes from a pixmap or a medium to a pixmap or a medium, or stays within one medium. The laws:

- a copy carries the pixels, also between places that overlap, under a translation and a clip;
- pixels that the source or the target does not have are left out;
- the 16 operations of `boole` combine the colors of source and target;
- a clip that is round or made of two rectangles selects the pixels of a copy as it does those of a
  rectangle;
- a new pixmap has the size that was asked for, and `move-mirror-pixels` moves what the X server shows.

The suite found three faults, which are mended:

- CLX took the clip of the last drawing for a copy to the medium of a pixmap. That medium has a
  transparent background, and the graphics context for a transparent ink gets no clip.
- The renderer signaled an error if the source lacked pixels, or a pixmap as target.
- The renderer copied to the box around a clip of another shape.

Places are whole numbers in these laws; what a copy does at parts of a pixel is not tested. A window as
the target of a copy is not tested here either, only the medium of a pixmap.

## Step 6: scenes and files

`scenes.lisp` draws random scenes on a pixmap of each backend with pixels and compares every pixel with
the model of the drawing properties. The model shares no code with the library, so RasterImage is held to
it as well. Pixels within two of an edge may have any color. A scene has opaque rectangles, polygons,
ellipses and lines, moved by an offset and cut by a clip; text and patterns are not in it.

PostScript, PDF and SVG write each scene to a file that has its beginning and its end and is longer than
the file of an empty drawing. In PostScript and PDF, `new-page` gives that number of pages.

A pixmap of the renderer starts transparent. On CLX a pixmap has no opacity, so the law says nothing there.

## Open

- **SDL2 copies `clim-sys:*multiprocessing-p*` when it is loaded** (`Backends/SDL2/utilities.lisp`).
  A program that sets the CLIM variable to `nil` afterwards still gets the event thread of
  SDL2, and so two threads read its events. A program without processes has to set it before
  the backend is loaded. Seen in the first run of the replay `port-timeout`: the log had
  "SDL2 loop started" although the variable was `nil`. The replay now binds both variables.
  Proposal: SDL2 uses the variable of CLIM itself. Not changed, a decision is needed.
- **An X server keeps one colormap for each SDL2 window that was opened and closed**, until the
  port is destroyed. The cause is not known; it needs a look into the sources of SDL.
