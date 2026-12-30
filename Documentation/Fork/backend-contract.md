# The contract between CLIM and a backend

What a backend provides to the core, what the core promises in return, where the
two are not cleanly apart today, and a plan for a suite that any backend can run
against itself. The fork will get a TV layer of its own, with CLIM on top of it as
on Genera, and that layer has to fit in as one more backend.

How each statement is known:

- **[run]** printed by `nix develop -c Tools/conformance/run` on this branch. It
  loads every backend on a private Xvfb, lists the methods of each backend through
  the MOP, and calls a port of each one. Appendix A and B are its output.
- **[test]** held by an existing test, which is named.
- **[read]** read in the source, not run.
- **[plan]** a proposal; nothing in the tree does it.

A table or list carries one mark for all its rows unless a row says otherwise.
`$FRANZ` is a checkout of Franz `clim2`, `$MUSEUM` one of
`lisp-machine-container-museum`.

"Core" is `Silex/` and `Toolkits/CLIM/`. "Backend" is a system under `Backends/`.
Three libraries sit between them and are shared by several backends:
`Extensions/render` (software renderer and image mirrors: CLX-fb, SDL2, RasterImage),
`Extensions/fonts` (TrueType metrics and glyphs: all of these, CLX and SVG) and
`Backends/PostScript/font` (AFM metrics: PostScript and PDF).

## 1. Shape

```
  process of a frame            event process of the port
  (one per frame)               (one per port; SDL2: one for all its ports)
        |                                 |
        | draws, changes sheets           | process-next-event
        v                                 v
  +---------------------------------------------------------------+
  | core: sheets, queues, repaint, media state, frames, panes     |
  +---------------------------------------------------------------+
     |  mirror calls      |  medium calls     ^ distribute-event
     |  pointer, grab     |  text sizes       | (events of mirrors)
     v                    v                   |
  +---------------------------------------------------------------+
  | backend: port, graft, mirrors, pointer, medium, pixmaps,      |
  |          fonts, frame manager, clipboard                      |
  +---------------------------------------------------------------+
     |                                        ^
     v                                        |
   window system, or a file, or nothing
```

The core calls down from any process. The backend calls up in one way only: its
event process makes an event object and passes it to `distribute-event`.

| Backend | Server path | Windows | Input | Pixels | Text metrics |
|---|---|---|---|---|---|
| CLX | `:clx-ttf` (default), `:clx`, `:clx-ff` | X windows | X events | X server, XRender | TrueType, or X core fonts for `:clx` |
| CLX-fb | `:clx-fb` | X windows | as CLX | image in Lisp, sent with PutImage | TrueType |
| SDL2 | `:sdl2`, `:sdl2-soft` | SDL windows | SDL events | image in Lisp, copied to the window surface | TrueType |
| Null | `:null` | none (a symbol) | none | none | constants |
| RasterImage | `:raster` | none | none | image in Lisp | TrueType |
| PostScript, PDF | `:ps`, `:pdf` | none | none | a file | AFM |
| SVG | `:svg` | none | none | a file | TrueType |

## 2. The contract as it is

Columns: *Need* is **must** (the core signals or misbehaves without a method of
the backend), **may** (a default exists and is right for some backends) or
**unused** (nothing in the core calls it). *From* is the process that calls it:
**F** a frame's process, **E** the event process, **any**. Which backend has a
method of its own is in appendix A and not repeated here.

### 2.1 Port

| Function, arguments | Values and meaning | Need | From |
|---|---|---|---|
| `find-port-type (type)`, `eql` method on a keyword | the port class and a function that completes a server path | must | any, inside `*all-ports-lock*` |
| class of the port | a subclass of `basic-port`. Its `initialize-instance :after` opens the connection, makes the graft and the pointer and starts the event process: nothing in the core calls `restart-port` for a new port | must | the caller of `find-port`, inside `*all-ports-lock*` |
| `restart-port (port)` | default: kills and starts a process that loops over `process-next-event`. SDL2 replaces it and frees its resources | may | any |
| `destroy-port (port)` | an `:around` method of the core forgets the port, ends its frames while the connection still works, marks the port dead and waits for the end of the event process. Then it calls the methods of the backend, which close the connection. In the event process itself they are called after its loop. A backend whose events arrive in a process of its own adds it to `port-processes`. Frames are disowned, as in Franz | may | any |
| `process-next-event (port &key wait-function timeout)` | `t` after one event was distributed; `nil :timeout`; `nil :wait-function` when the function returned true. `timeout` is in seconds, and `nil :timeout` never comes before they are over: measure with `climi::clock-deadline` and `climi::clock-time`, not with `get-internal-real-time`, which moves in steps of 1 to 4 ms. For each event it calls `distribute-event`. An `:around` method of `basic-port` turns a lost connection into `port-terminated` | must for input | E; the reading process when `*multiprocessing-p*` is false |
| `port-connection-lost-p (port condition)` | whether the condition means the connection is gone. Default `nil`. An internal name | may | E and any |
| `port-force-output (port)` | flush. Default nothing. Called before every read of an event queue, and after a repaint in a process that does not read the queue of the window | may | any |
| `port-modifier-state (port)` | the modifier bits now | must for input | any |
| `port-pointer`, initarg `:pointer` | the one pointer of the port | must for input | any |
| `port-all-font-families (port &key invalidate-cache)` and the `font-family-*`, `font-face-*` readers | default: three families of fixed sizes | may | F |
| `set-mirror-ime (port sheet enabled-p)`, `set-mirror-ime-region (port sheet region)` | tell an input method that text is wanted, and where. Default: remember it. Turning it off gives up an open text, as `port-discard-composition` | may | F |
| `port-discard-composition (port)` | give up the text that an input method has begun. The sheet that was told of it gets a `window-ime-preedit-event` without text. Default: nothing. SDL2 starts its text input anew, as `SDL_ClearComposition` does nothing on X11 | may | |
| `invoke-with-port-locked (port continuation)` | default: the recursive lock of the port | may | any |

The core owns, with no backend method wanted: `find-port`, `port-server-path`,
`port-name`, `port-type`, `port-properties`, `map-over-ports`, `distribute-event`,
`port-keyboard-input-focus` and its setter, `port-grabbed-sheet`, `port-pressed-sheet`,
`port-terminated`, `synthesize-pointer-motion-event`. Two backends override three of
them: SDL2 has a `distribute-event :before` method for enter events and its own
`port-pointer`; Null replaces both focus functions so that the focus is never set.

### 2.2 Graft

| Function | Values and meaning | Need | From |
|---|---|---|---|
| `make-graft (port &key orientation units)` | a new `graft` (a sheet). The `:around` method on `basic-port` pushes it on `port-grafts` under the port lock. Only `find-graft` passes `:reuse`, to return a matching graft if another caller published it first. The `:around` method accepts this keyword; the backend method need not accept or inspect it. A direct call always makes a new graft. The default graft has the region 0 0 100 100 and no size [run, on Null] | must | the caller of `find-graft` |
| `graft-width`, `graft-height (graft &key units)` | the size in `:device`, `:inches`, `:millimeters`; 1 for `:screen-sized` | must | any |
| region of the graft | 0 0 width height in device units, given as `:region` | must | |
| `note-graft-region (graft region)` | the port calls it when its screen has a new size (`screen-size` replay). `graft-width` and `graft-height` follow; the pixels per inch stay. It calls `note-sheet-region-changed` for the graft with `:port-did-it t`, in the process of the caller: the event process on CLX, the process of SDL on SDL2. A method of a program must return soon there and must not wait for a window. No event is sent and no open window is moved or laid out again: that is left to the window manager. A menu or a dialog that is open stays in its place too. Without a window manager it can be outside of the smaller screen then; it goes on working and can be closed from the program. CLX hears it from the root window. SDL2 gets no event, so it asks SDL with each window event and before it makes a window | must, if the screen can change | the event process. An open menu comes back onto the screen, in the process that reads its events |
| `graft-orientation`, `graft-units` | readers of the initargs. Only `:default` and `:device` are honoured by the window backends | may | any |
| mirror of the graft | whatever `realize-mirror` of a child needs as the parent | may | |

### 2.3 Mirrors

A sheet of a class with `mirrored-sheet-mixin` gets a mirror when it is grafted.
The frame manager decides which panes are such classes (2.9).

| Function | Values and meaning | Need | From |
|---|---|---|---|
| `realize-mirror (port sheet)` | the mirror, not `nil`. An `:around` method of `basic-port` stores it and returns an existing one. The sheet's geometry is in `sheet-mirror-geometry`; the mirror starts shown if the sheet is enabled | must for windows | F, at grafting |
| `destroy-mirror (port sheet)` | releases it. Not called on a dead port | must for windows | F |
| `enable-mirror`, `disable-mirror (port sheet)` | show, hide. Called again for a mirror that is already in that state | must for windows | F; E when a map or unmap event is handled immediately |
| `set-mirror-geometry (port sheet region)` | asks for a place and size in the coordinates of the parent mirror (of the screen for a top-level sheet). The region may have fractions. Returns four edges, which the core stores as `sheet-mirror-geometry`. Every backend returns the edges it was given, not those the window got, so that slot holds fractions [run: 134.643] | must for windows | F |
| `put-mirror-geometry (port sheet region)` | called in place of the former when the change came from a configuration event. Returns the edges. `Extensions/render` hangs the resize of its image on both | may | the process that handles the event |
| `move-mirror-pixels (port sheet x1 y1 x2 y2 dx dy)` | copies that rectangle of the mirror by dx dy and returns true, or returns false and changes nothing. Default false. The mirror is locked | may | F |
| `raise-mirror`, `bury-mirror (port sheet)` | stacking. The keyboard stays with the window that has it. A window manager may refuse: i3 leaves the order as it is, for floating windows too, and changes it only when a window gets the keyboard. No default method: an error on a backend without one | must for windows | F |
| `set-mirror-name (port sheet name)`, `set-mirror-icon (port sheet icon)` | title and icon of a top-level sheet. No default method | must for windows | F |
| `shrink-mirror (port sheet)` | iconify. No default method | must for windows | F |
| `note-size-limits-changed (port sheet)` | called after a top-level sheet was laid out. Tells the window manager the smallest and the largest size that `climi::window-size-limits` gives for the present size. The default does nothing. CLX and SDL2 also tell the limits in `set-mirror-geometry`, before the new size | may | |
| `note-window-shown (port sheet)` | called when the window of a top-level sheet has appeared. From then on `set-mirror-geometry` and the reports are about the inside of the window, also with a window manager. Before, the place is that of the whole window. The default does nothing. CLX and SDL2 tell the window manager the gravity and the place | may | |
| `window-frame-margins (port sheet)` | the width at the left and the height at the top of the frame that a window manager has put around the window, 0 and 0 by default. `position-sheet-carefully` keeps them on the screen | may | |
| `unshrink-mirror (port sheet)` | only SDL2 has a method, and nothing calls it: a shrunk frame is enabled again through `enable-mirror` | unused | |
| `set-sheet-pointer-cursor (port sheet cursor)` | show this cursor over the mirror; `cursor` is one of the 31 names in `*pointer-cursor-names*`, `nil` for the usual one, and a pattern on SDL2. `known-pointer-cursor` has the rule for anything else: `:default`, the arrow, and one warning for each name (`cursor-names` replay). Default: `nil`, nothing is shown | may | E and F |

What the mirror must tell the core, as events for the mirrored sheet (2.4):
its geometry when the window system changes it, that it was shown or hidden, that
part of it lost its pixels, that the user asked to close it, that it got the
keyboard, that no window of the port has the keyboard any more.

The core assumes of a mirror: its region is a rectangle at 0 0, it is placed by a
translation only, and it clips its children (`Silex/windowing/sheets.lisp`, the
comment before `mirrored-sheet-mixin`).

### 2.4 Events

The backend makes these and calls `distribute-event (port event)`. `:sheet` is the
sheet with the mirror; the core finds the inner sheet. `:x :y` are in the mirror.
`:timestamp` may be left out, the core then numbers the events.

| Class | Initargs the core reads | When |
|---|---|---|
| `key-press-event`, `key-release-event` | `:key-name` (a name of `Silex/windowing/standard-keys.lisp`), `:key-character`, `:modifier-state`, `:x :y`, `:sheet`; `:repeat-p` true if the server repeats a press | a key. A held key gives one press, then presses with `:repeat-p`, and one release at the end. A modifier key is not repeated. `:sheet` is the window that the server names; the core finds the pane. A choice of the program counts only among the windows that share an event queue with that window. A release goes to the pane of its press. If a repeated press goes to another pane, the old one gets a release first. No release is promised once the keyboard has gone to another program, or for a closed window. The first press of a key that was down when the keyboard came has `:repeat-p` too. SDL2 knows such keys only on X11, not on Wayland. While text input is on, a key that gives text comes as text only, unless `sheet-wants-key-events-p` is true for the pane: then the press comes, its text, and the release |
| `pointer-button-press-event`, `pointer-button-release-event` | `:pointer`, `:button`, `:button-state` (after the event), `:modifier-state`, `:x :y`, `:sheet` | a button. If nobody can see the window any more, for example on another desktop, no release is promised for a button that was held in it. The next press must come |
| `pointer-scroll-event` | the same and `:delta-x :delta-y` | the wheel |
| `pointer-motion-event` | `:pointer`, `:button-state`, `:modifier-state`, `:x :y`, `:sheet` | motion |
| `pointer-enter-event`, `pointer-exit-event` | the same | the pointer crosses the edge of a mirror; not when it moves between a mirror and one inside it |
| `pointer-grab-enter-event`, `pointer-grab-leave-event`, `pointer-ungrab-enter-event`, `pointer-ungrab-leave-event` | the same | crossings that a grab causes (CLX only) |
| `window-configuration-event` | `:region`, in the parent mirror | the window system moved or resized the mirror |
| `window-repaint-event` | `:region` in the mirror, or `+everywhere+` | pixels were lost |
| `window-map-event`, `window-unmap-event` | `:sheet` | shown, hidden |
| `window-manager-delete-event` | `:sheet` | the user closes the window |
| `window-manager-focus-event` | `:sheet` | the window got the keyboard; not for a menu |
| `window-manager-unfocus-event` | `:sheet` | no window of the port has the keyboard any more; not for a grab |
| `window-manager-iconify-event`, `window-manager-deiconify-event` | `:sheet` | the user minimised or restored the window |
| `window-destroy-event` | `:sheet` | CLX only |
| `window-ime-commit-event` | `:text`, `:sheet` (the focused sheet) | text from the keyboard or an input method (SDL2 only). It follows its press before any other press or release. SDL does not tell which press a text belongs to. An input method can take a press for itself or give the text later; then a text comes without a press |
| selection events | see 2.10 | CLX and SDL2 |

`text-input-event` and `text-input-event-string` are exported from `CLIM-BACKEND`
and defined nowhere [read].

What the core does with them, and so what a backend need not do: enter and exit
events of sheets without a mirror, the pressed sheet, the grabbed sheet, the
keyboard focus inside a window, compression of motions, and the focus event that
follows a press.

### 2.5 Pointer

| Function | Values and meaning | Need | From |
|---|---|---|---|
| class of the pointer | a subclass of `standard-pointer` with `:port` | must for input | |
| `pointer-screen-position (pointer)` | x and y on the graft, or `nil` if the pointer is on another screen. Default 0 0 | must for input | any |
| `(setf pointer-screen-position) (x y pointer)` | moves the pointer. Default: an error | may | F |
| `pointer-button-state (pointer)` | the buttons held now. Default none | must for input | any |
| `port-grab-pointer (port pointer sheet &key multiple-window)` | true if the sheet now gets all pointer events. Default: a warning and false. An `:around` method notes the grab and makes a second grab do nothing | may | F |
| `port-ungrab-pointer (port pointer sheet)` | default: a warning | may | F |
| `(setf pointer-cursor) (cursor pointer)` | the core then calls `set-sheet-pointer-cursor`; SDL2 sets the cursor here too | may | F |

`pointer-position`, `pointer-native-position` and their setters are computed by the
core from the screen position.

### 2.6 Medium

| Function | Values and meaning | Need | From |
|---|---|---|---|
| `make-medium (port sheet)` | a medium, of a subclass of `basic-medium`. The default makes a `basic-medium`, which cannot draw | must | F |
| `medium-draw-polygon* (medium coord-seq closed filled)` | the one drawing function without a default | must | any |
| `medium-draw-text* (medium string x y start end align-x align-y toward-x toward-y transform-glyphs)` | no default | must | any |
| `medium-draw-point*`, `-line*`, `-rectangle*`, `-ellipse*`, `-bezigon*` | default: through the polygon | may | any |
| `medium-draw-points*`, `-lines*`, `-rectangles*` | default: one by one | may | any |
| `medium-draw-areas* (medium areas)` | fill the union of polygons and ellipses once. An internal name; five backends have a method | may | any |
| `medium-draw-pattern*`, `medium-draw-pixmap*` | default: a rectangle in the pattern as ink; `copy-from-pixmap` | may | any |
| `medium-clear-area (medium x1 y1 x2 y2)` | default: a rectangle in the background over black | may | any |
| `medium-finish-output`, `medium-force-output (medium)` | default nothing. After `finish-output` the pixels are in the window | may | any |
| `medium-beep (medium)` | default nothing | may | any |
| `medium-miter-limit (medium)` | an angle below which a miter becomes a bevel | may | any |
| `line-style-effective-thickness`, `line-style-effective-dashes (line-style medium)` | in device units | may | any |
| `medium-buffering-output-p` and its setter, `invoke-with-output-buffered` | only CLX buffers | may | F |
| `(setf medium-text-style)`, `(setf medium-line-style)`, `(setf medium-clipping-region)` | `:before` or `:after` methods to follow the state. The state itself is the core's | may | any |
| `medium-drawable (medium)` | the mirror or pixmap the medium draws on; `nil` before the sheet has one | core | any |

The coordinates a backend gets: `transform-coordinates-mixin`, which is in
`basic-medium`, has applied the medium's transformation, so the arguments are in
the coordinates of the sheet, and the backend applies
`medium-native-transformation` (CLX) or `medium-device-transformation` and clips
to `medium-device-region`.

A position is rounded to a pixel with `climi::round-coordinate`, half up, an internal name that the
backends use. A filled shape with an edge on the center of a pixel follows it on all four sides:
from 0.5 to 8.5 are pixels 1 to 8. This is as on Genera (CLIM 72.0) and unlike
`Documentation/Specification/graphics.tex`, lines 203 to 212, which would give pixels 0 to 7. CLX
and the renderer do it, also for clipping regions, cleared areas and the origin of a text.

A level or upright line, or the outline of an upright rectangle, has whole pixels: its place is
rounded in the same way to c, its thickness to t, 1 at least, and it has t rows or columns from
c - floor(t/2). Butt ends are the rounded ends. This is as on Genera for thickness 1 to 4. Its ink
can lie a pixel outside of the bounds of its record; repaints allow for that. Slanted lines may be
smooth. The renderer scales the thickness with a scaled sheet, CLX does not.

An output-recording stream answers `sheet-medium` with a medium of the core
(`recording-context-medium`, or `output-copying-context-medium` on the document
backends) while it records, not with the medium of the backend. The first passes
what is drawn, copied, cleared or measured on it to the medium of the backend, with
its own options, and records nothing. Its `medium-sheet` is the stream, but
`medium-window-sheet` is NIL: options of recorded output do not touch the geometry
that is kept for the window.

### 2.7 Text sizes and fonts

All are called with a medium that may have no drawable yet: a frame is laid out
before its window exists (`Documentation/Fork/reports/measure-before-open.md`).

| Function | Values | Need |
|---|---|---|
| `text-size (medium string &key text-style start end)` | width, height, final x, final y, baseline | must |
| `text-bounding-rectangle* (medium string &key text-style start end)` | left, top, right, bottom of the space of the line (from 0 to the final x, from the ascent to the descent of the font) and of the ink together, and the final x and y | must |
| `text-style-ascent`, `text-style-descent (text-style medium)` | | must |
| `text-style-height`, `text-style-width (text-style medium)` | default: ascent + descent; the character width of `M` | may |
| `text-style-character-width (text-style medium char)` | default: `text-size` of the character | may |
| `text-style-fixed-width-p (text-style medium)` | default: true for the family `:fix` | may |
| `text-style-mapping (port text-style &optional character-set window)` and its setter | the font object of the backend | must |
| `make-device-font-text-style (port name)` | | may |

A string with newlines is measured line by line by `multiline-medium-mixin`, if the
medium has it. The lines are as far apart as `medium-draw-text*` draws them. `string` can be a
character for `text-size` and `text-bounding-rectangle*`.

### 2.8 Pixmaps

| Function | Values and meaning | Need |
|---|---|---|
| `allocate-pixmap (medium width height)` | a pixmap. Default: an error | may |
| `deallocate-pixmap (pixmap)` | default: an error | may |
| `pixmap-width`, `pixmap-height`, `pixmap-depth (pixmap)` | | with the former |
| `medium-copy-area (from from-x from-y width height to to-x to-y)` | four methods: medium to medium, medium to pixmap, pixmap to medium, pixmap to pixmap. Default: an error. The operation is in `climi::*copy-function*` | may |
| `copy-functions-supported-p (drawable)` | whether another operation than `boole-1` works. Default `nil`. An internal name | may |
| `invoke-with-output-to-pixmap (medium continuation &key width height)` | default: allocates a pixmap, makes a second medium with `make-medium` and sets its drawable to the pixmap. So a medium must draw on a pixmap as on a mirror | may |

There is no pixmap class in the contract. Each backend has its own, unrelated
class; `Tools/conformance/run` finds `clx-pixmap`, `image-pixmap-mixin`,
`null-pixmap` and `recorded-pixmap`.

### 2.9 Frame manager

| Function | Values and meaning | Need |
|---|---|---|
| `make-frame-manager (port &key palette &allow-other-keys)` | default: a `standard-frame-manager` with `:palette`. CLX and Null have classes of their own. A method must accept `&key` | may |
| `find-concrete-pane-class (frame-manager pane-type &optional errorp)` | the class a pane type stands for. CLX adds `mirrored-sheet-mixin` to it according to `:mirroring` in the server path (`:single`, the default, `:full`, `:random` or a function). This is the only way a backend chooses which sheets have mirrors | may |
| `adopt-frame :after (frame-manager frame)` | CLX sets window type, size hints and the transient parent here, and maps a menu | may |
| `note-space-requirements-changed (sheet pane)` | Null stops it at its graft | may |
| `frame-manager-menu-choose`, `-select-file`, `-notify-user`, `-display-pointer-documentation` and the other `frame-manager-*` | the core draws all of them with panes. No backend replaces one | may |

### 2.10 Clipboard

`publish-selection`, `release-selection` and `request-selection` call nine functions
of the port: `port-publish-selection`, `port-release-selection`,
`port-request-selection`, `port-cancel-selection-request`,
`port-materialize-selection`, `port-internalize-selection`,
`port-list-selection-wire-formats`, `port-list-selection-lisp-formats`,
`port-selection-format-equal-p`. The defaults keep the object in the port, so
copying works inside one Lisp image on every backend [run]. CLX and SDL2 exchange
text with other programs (`external-clipboard` replay).

CLX sends and reads a text that does not fit into one request in pieces (INCR of
ICCCM; `large-clipboard` replay). The paste ends only with the empty piece at the end.
After ten seconds without an answer or a further piece it ends with the failure
`:timeout`, also if the caller has given no limit. Its event process then looks at the
time limits of all open transfers, so a request has one before it is in the list.

SDL2 copies `string` as UTF-8 to `:clipboard` and, since SDL 2.26, `:primary`.
Other boxes stay local. An empty native selection gives no text. Empty text and
text containing a null character do not replace either selection; the publication
ends with `selection-abort-event`. Releasing the publication or closing
its sheet drops the Lisp object, not the native copy: SDL cannot conditionally
release it without risking another client's data. Persistence after exit depends
on the desktop.

Publishing an object without a text takes our own text away: other programs then find no
owner, not an empty text. A text of another program stays. The backend asks for the owner
and clears it while the server is grabbed, so a text that arrives meanwhile is not lost.
This needs X11. Elsewhere SDL can only put an empty text in its place, and the older text
stays instead.

Every text paste runs on the SDL thread. If X11 confirms that SDL still owns
the selection, the paste uses the snapshot. Otherwise it asks SDL for fresh text.
A local object advertised along with
text is available while its snapshot is current. `SDL_CLIPBOARDUPDATE` does not
identify the owner or box, and can follow our own write. On X11 the backend checks
the owner on notification and on paste; elsewhere it can detect changed text only
on paste and cannot distinguish a new copy of the same text. An update never
requests text. In the flake's SDL2 compatibility library on X11, a nonresponding
owner can stall the loop for up to one second per chunk during a paste. SDL then
takes over that selection. The CLIM request timeout cannot interrupt that call.

### 2.11 Output to a file

`invoke-with-output-to-drawing-stream (continuation backend destination &key)` has an
`eql` method on the keyword and one on the port for each of RasterImage,
PostScript, PDF and SVG. They make a stream pane of their own, adopt it by the
graft and call the continuation. PostScript and PDF also define `new-page`,
`pane-viewport`, `scroll-extent`, `change-space-requirements` and the region and
native transformation of their graft, and three of them
`invoke-with-standard-output` for command output.

### 2.12 Processes

[read] unless marked.

- **Event process.** CLX: one per port, made by `restart-port`, in
  `port-event-process` [run]. SDL2: one thread for all SDL2 ports, in a slot of the
  class; `port-event-process` is `nil` [run]. Others: none [run].
- **SDL2 has one more rule:** every call into SDL runs in that thread. A call from
  another process becomes a request that the thread answers; a synchronous one
  waits for the answer. Reading the pointer, the modifiers or a window size, making
  and destroying a window and `medium-finish-output` wait; showing, hiding, moving
  and `medium-force-output` do not.
- **What the event process runs of the core:** `distribute-event` and, for a sheet
  with `immediate-sheet-input-mixin` or `immediate-repainting-mixin`, its handlers.
  Configuration events of a top-level sheet are queued for the frame; those of an
  inner mirror are handled in the event process.
- **Any process may** draw, measure text, change sheets and so call every mirror
  function. `fix-port.md` and `robust-threads.md` tell what holds when two do so
  at once.
- **Without processes** (`*multiprocessing-p*` false) a queue calls
  `process-next-event` itself when it is empty. `Tests/properties/sheets` and the
  Null port run so [test].

### 2.13 Locks

| Lock | Guards | Taken by | Order |
|---|---|---|---|
| `*all-ports-lock*` | the list of ports | `find-port`, around the creation of a port; `destroy-port`; `port-terminated` | outermost; the port's start runs inside it |
| lock of a mirrored sheet, recursive (`with-mirror-locked`) | repaints and moves of pixels of one mirror | the repaint of a mirror; a move of a sheet inside it | before the lock of an output history [test: `Tests/properties/robust/lock-order.lisp`] |
| lock of an output history | the records | output and repaint | after the mirror |
| lock of an image (`with-image-locked`, `Extensions/render`) | the pixels of one mirror or pixmap | every drawing and the copy to the window | innermost |
| lock of the port, recursive (`with-port-locked`) | focus, pointer sheet, selections, default palette, font tables | short updates of slots; on CLX also requests to the X server about selections | must not be held while waiting for the event process |
| lock of the graft (`with-graft-locked`) | nothing | nobody: the macro is exported and has no caller [read: searched] | |
| inside a backend | CLX: the display (CLX itself), the cache of designs. SDL2: the start of its thread. Fonts: `*zpb-font-lock*` | | leaves |

Two rules follow that are written down nowhere and that no test holds:

- A process that holds a mirror lock or the port lock must not wait for the event
  process if the event process can ask for that lock. On SDL2 `medium-finish-output`
  waits for it, and a repaint holds the mirror lock. The event process asks for a
  mirror lock when it handles an event of a sheet that repaints immediately, or a
  configuration event of an inner mirror. Neither happens with the panes of the
  toolkit on SDL2, which has no inner mirrors. Not run.
- A function of the backend must be callable while the caller holds a mirror lock:
  `move-mirror-pixels`, all drawing.

## 3. Where the two are not apart

### 3.1 The core knows a backend

All [read].

| Place | What it knows |
|---|---|
| `Silex/windowing/ports.lisp`, `note-default-port-type (type &optional rank)` | a backend calls it when it is loaded. `find-port` without a path takes the loaded type with the lowest rank: CLX 10, SDL2 20, another backend 50 if it says nothing, Null 100. The order of loading does not matter |
| `mcclim.asd` | the system `mcclim` loads CLX, CLX-fb, Null, PDF, PostScript and RasterImage. SDL2 and SVG are loaded by hand |
| `Silex/silex.asd`, `Libraries/Drei/drei-mcclim.asd` | their tests need `mcclim-null` |
| `Extensions/fonts/freetype.lisp` | a second CLX port class, in an extension, built on internals of `clim-clx` and `xlib` |
| `Toolkits/CLIM/frames/frames.lisp`, documentation of the frame types | `:override-redirect`, `:dialog`, `:dock` are described as what CLX supports; only CLX reads them |
| `Toolkits/CLIM/extended-input/gestures.lisp`, `gesture-key-name-designator` | compares keys by a designator, so that `:escape` and `#\Escape` are the same key |
| `Silex/drawing/pattern.lisp` | the bitmap format `:x11` is the default of `make-pattern-from-bitmap-file` |
| `Silex/windowing/selections.lisp`, `request-selection` | takes a `nil` `port-event-process` to mean that no process reads events, and then calls `process-next-event` itself. True for Null, false for SDL2 |
| `Silex/windowing/sheets.lisp`, `+mirror-requests-limit+` | remembers 32 unanswered geometry requests, for "a server that reports no geometry of inner windows" |
| `Toolkits/CLIM/extended-output/record-stream.lisp`, `recorded-pixmaps.lisp` | `output-copying-medium-mixin` exists for the three backends that write files |
| `Tests/gui/driver.lisp` | reads pixels with an X client, so only backends that draw into X windows can be replayed |

### 3.2 The backends know the inside of the core

`CLIM-BACKEND` exports 115 names. The backends also use internal names of
`CLIM-INTERNALS`, counted with
`grep -rhoE "climi::[%a-z0-9*+-]+" Backends/NAME | sort -u | wc -l`, and import more:

| Backend | Internal names written with `climi::` | Imported from `CLIM-INTERNALS` in the package definition |
|---|---|---|
| CLX | 40 | 38 |
| CLX-fb | 0 | (uses the package of CLX) |
| SDL2 | 12 | 0 |
| Null | 1 | 1 |
| RasterImage | 3 | 6 |
| PostScript | 21 | 8 |
| PDF | 7 | 5, and 20 from `CLIM-POSTSCRIPT` |
| SVG | 22 | 0 |

The ones that are part of the contract in fact, and so belong in `CLIM-BACKEND`:
`port-connection-lost-p`, `port-terminated`, `port-alive-p`, `medium-draw-areas*`,
`copy-functions-supported-p`, `*copy-function*`, `round-coordinate`,
`sheet-mirror-geometry`, `update-mirror-geometry`, `sheet-mirror-move-count`,
`sheet-pointer-position`, `port-grabbed-sheet`, `port-add-selection-action`,
`port-del-selection-action`, `medium-device-region`, `standard-key-name`,
`+pointer-no-button+`, `unmanaged-top-level-sheet-pane`. Most of the rest are
geometry and design helpers (`pattern-array`, `%rgba-value`, `uniform-compositum`,
`polygonalize-ellipse`, `expand-point-seq`).

### 3.3 The backends know the toolkit

| Place | What it knows |
|---|---|
| `Backends/CLX/input.lisp`, map notify | asks whether the sheet is a `top-level-sheet-pane` and its frame is `:shrunk`, to tell a map from a deiconify |
| `Backends/CLX/frame-manager.lisp` | `menu-frame`, `frame-geometry*`, the slot `top-level-sheet` of a frame |
| `Backends/SDL2/pointer.lisp`, `find-window-under-pointer` | ranks a window of `unmanaged-sheet-mixin` (a menu) above the others |
| `Backends/RasterImage`, `PostScript`, `PDF`, `SVG` | their stream is a `clim-stream-pane`, so a backend that only draws needs the whole toolkit |
| `Backends/SDL2/plain-sheet.lisp` | loads an image of the system `clim-examples` (only in `mcclim-sdl2/full`) |

## 4. Where two backends differ in what the user sees

| Subject | CLX | SDL2 | Known from |
|---|---|---|---|
| Size of the same frame on the same screen | 200 x 134.643 | 200 x 133.729: the fonts are scaled by 96 dpi, on CLX by the size the X server reports (100 dpi here) | [run] |
| A fraction in a window size | rounded half up | position floored, size rounded up | [read] `Backends/CLX/window.lisp`, `Backends/SDL2/window.lisp` |
| Size limits, dialog type and transient parent for the window manager | set | not set: SDL2 has no frame manager of its own | [run] the class; [read] the rest |
| A menu | an override-redirect window | a borderless window, which a window manager may place | `fix-sdl2.md` |
| A letter typed without Control or Meta | a key event | text of the input method while one is enabled | `fix-port.md` |
| Name of a letter key | `:\|a\|` | `:a` | `fix-port.md` |
| Right Super | Super | Super and Hyper | `fix-port.md` |
| Wheel | one event of delta 1 per notch, horizontal too | precise deltas of SDL | [read] |
| Inner windows | optional, `:mirroring :full` | never | [read] |
| A pixmap that is drawn before it is cleared | old content of the X pixmap | a clear image | `fix-sdl2.md` |
| `port-modifier-state` | four values | one | [run] |
| Cursor of the pointer | per window | one for the program, set when the pointer enters | [read] |
| Lost connection | the frames get `port-terminated` | the same; restart after the X server is gone may fail | `fix-port.md` |

Text and pixmaps, from the probe [run], appendix B:

- The string "Hello, world" in the default style is 114 by 24 on CLX and CLX-fb, 109
  by 23 on SDL2 and SVG, 58 by 13 on RasterImage and 73.1 by 12.95 on PostScript and
  PDF. The three TrueType sizes are one font at three resolutions. So a picture with
  text from RasterImage cannot be compared with one from a window backend as it is.
- The height that `text-size` returns is more than ascent + descent on the TrueType
  backends (24 against 22.64 on CLX) and equal to it on PostScript and PDF.
- `text-style-character-width` returns one value on the TrueType backends and Null,
  and the five values of `text-size` on PostScript and PDF, which use the default.
- `text-bounding-rectangle*` starts left of 0 on PostScript and PDF (-1.08) and at 0
  elsewhere.
- A pixmap has the depth 24 on CLX and 32 on all others.
- Null says that it supports the copy functions; PostScript, PDF and SVG say no.

Between the others, from the probe [run]:

- Null: `graft-width` and `graft-height` return `nil` in every unit;
  `port-modifier-state` returns `nil`, not 0; a grab warns and fails; moving the
  pointer is an error; text has the width 0; raising or burying a frame and
  setting its title signal that no method applies (appendix B).
- RasterImage, PostScript, PDF and SVG have no `port-modifier-state` method and no
  pointer.
- RasterImage reports the orientation `:graphics` and draws as `:default`.
- SVG signals an error for `(graft-width graft :units :screen-sized)`: it knows
  `:screen` instead.
- The graft of `:raster` and `:svg` is 1 by 1 while a drawing of any size is made.
- PostScript and PDF: the origin of the stream is the lower left of the page in
  native coordinates (0 842 for A4).

Found by reading, not run:

- SDL2 `process-next-event` turns its timeout into milliseconds with
  `(truncate timeout 1000)`, so any timeout below 1000 seconds is 0. Only a call
  without the event thread, that is without processes, would meet it.
- CLX computes the size of a mirror in two ways: the X window gets the size rounded
  half up, `mirror-width` and the buffer of a buffered window the size rounded up.

## 5. Specification, Franz and Genera

### 5.1 What the specification fixes

`Documentation/Specification/silica.tex`, chapters 8 and 9 [read]. It names
`find-port`, `port`, `port-server-path`, `port-name`, `port-type`,
`port-properties`, `restart-port`, `destroy-port`, `map-over-ports`; `find-graft`,
`graft`, `map-over-grafts`, `graft-orientation`, `graft-units`, `graft-width`,
`graft-height`, `graft-pixels-per-millimeter`, `graft-pixels-per-inch`;
`mirrored-sheet-mixin`, `sheet-direct-mirror`, `sheet-mirrored-ancestor`,
`sheet-mirror`, `realize-mirror`, `destroy-mirror`, `raise-mirror`, `bury-mirror`;
`allocate-medium`, `deallocate-medium`, `make-medium`, `engraft-medium`,
`degraft-medium`; `process-next-event`, `distribute-event`,
`(setf port-keyboard-input-focus)`. The fork has all of them with these arguments.

It says nothing about showing and hiding a mirror, its geometry, the pointer, grabs,
cursors, pixmap allocation by the port, fonts, or processes. Its last part of
chapter 9 is an unfinished sketch (`display-medium`, `distribute-device-event`).
Everything in section 2 beyond the list above is the choice of an implementation.

### 5.2 Franz Silica

`$FRANZ/silica` [read]. The parity data: `Documentation/Fork/parity/synthesis/divergences.md`,
part C, lists 170 names of `CLIM-SILICA` that the fork does not export. The
package of the fork exports 49 names (`Silex/system/packages.lisp`), none of them
from the port layer besides
`find-port-type`, `make-medium`, `make-frame-manager`, `raise-mirror`,
`bury-mirror` and `invoke-with-output-to-pixmap`.

| Franz and Genera | Fork | Difference |
|---|---|---|
| `mirror-region*`, `mirror-inside-region*`, `mirror-native-edges*`, `mirror-inside-edges*`, `mirror-region (port sheet)` | none | Franz asks the mirror where it is. The fork keeps its own idea in `sheet-mirror-geometry` and corrects it from configuration events |
| `set-sheet-mirror-edges* (port sheet left top right bottom)` | `set-mirror-geometry (port sheet region)` | the fork's returns the edges |
| `mirror-visible-p (port sheet)` | none | the fork cannot ask |
| `realize-graft (port graft)`, `port-graft-class (port)` | `make-graft (port &key orientation units)` | |
| `mirror->sheet (port mirror)` and its table in the port | private to each backend: a property of the X window, a table of SDL2 | |
| `port-event-loop (port)` | the function `port-io-loop` | not replaceable in the fork; SDL2 has its own loop beside it |
| `port-terminated (port condition)`, `port-alive-p` | the same names, internal | the fork also marks the port dead and wakes every frame once |
| `port-set-pointer-position (port pointer x y)` | `(setf pointer-screen-position)` | on the pointer, not the port |
| `port-set-pointer-cursor`, `port-set-sheet-pointer-cursor`, `port-set-sheet-grabbed-pointer-cursor` | `port-set-pointer-cursor`, `set-sheet-pointer-cursor` | no cursor for a grab |
| `port-invoke-with-pointer-grabbed (port sheet continuation &key)` | `port-grab-pointer`, `port-ungrab-pointer` | the fork's pair lets the core release the grab for the debugger |
| `port-allocate-pixmap (port medium width height)`, `port-deallocate-pixmap (port pixmap)`, class `pixmap`, `make-pixmap-medium (port sheet &key width height)` | `allocate-pixmap (medium width height)`, `deallocate-pixmap (pixmap)`, no class, no pixmap medium | Franz dispatches on the port and has a medium class for pixmaps; the fork reuses the window's medium class |
| `port-glyph-for-character`, `stream-scan-string-for-writing`, `standardize-text-style`, `text-style-mapping*` | `text-size` and the other functions of 2.7 | Franz lets the port map characters to glyphs of its fonts; the fork measures strings |
| `port-canonicalize-gesture-spec`, `port-canonical-gesture-specs`, `port-invalidate-gesture-specs` | `standard-keys.lisp` and a key table in each backend | the fork fixes the names in the core |
| `port-draw-cursor`, `port-note-cursor-change` | none | the fork draws the text cursor through the medium |
| `port-note-frame-adopted`, `port-move-frame`, `frame-manager-matches-options-p`, `frame-wrapper` | `adopt-frame :after` methods | |
| `port-default-pane-foreground`, `-background`, `port-default-text-style`, `port-undefined-text-style` | none | defaults are constants of the core |
| `distribute-event-1`, `port-dispatch-override`, `process-event-locally` | `distribute-event` | |
| `invoke-with-text-style (medium style continuation original-stream)` | `(medium cont text-style)` | divergences.md, part A |

`Tests/ledger/silica-names.lisp` and `Tests/ledger/grafts.lisp` hold what the fork
has of these names [test].

### 5.3 CLIM on TV, as Franz's Genera port does it

`$FRANZ/genera`, eight files and about 3,500 lines; `$MUSEUM/docs/clim-2-on-genera.md`
counts the same eight modules in CLIM 72 on Genera: package, port, mirror, medium,
pixmaps, frames, activities, prefill [read; nothing here was run on Genera].

- A mirror is a TV window of one flavour, made as an inferior of the parent's mirror
  or of the screen, without borders and label: the toolkit draws those. Menus use a
  second flavour that saves the bits under it.
- Show is expose, hide is deactivate, destroy is kill, bury is bury. Raise also
  selects the window and its screen.
- The graft is the screen; its size is the inside size of the screen.
- TV calls methods of the window when it must be refreshed, when its size or margins
  change and when the mouse moves over it. These methods only note what happened.
- `process-next-event` waits, with the timeout and the wait function, until the
  mouse has moved, the modifier keys have changed or the selected window has
  input. Then it makes CLIM events and calls `distribute-event`. A key gives a press
  and a release at once.
- The medium draws with the graphics operations of the window, after decoding each ink
  into what TV draws with. Pixmaps are bit arrays with a medium class of their
  own.
- A text style is mapped to a Genera font; the port has the table.
- The frame manager places menus and dialogs. One file ties frames to
  activities.
- No connection can be lost, and there is no window manager between CLIM and the
  windows.

What this asks of the fork's contract, where it differs from X:

| Point | Today | For a TV layer |
|---|---|---|
| Repaint after show | CLX and SDL2 get an expose from the server; `Extensions/render` repaints by itself in `realize-mirror` | the contract must say who repaints a mirror that was shown: the backend sends one repaint event, or keeps the pixels and sends none |
| Geometry reports | the core waits for a configuration event after `set-mirror-geometry` and remembers the request | a layer in the same image applies it at once: the returned edges are final and no event follows. The core needs to be told which of the two a backend does |
| Placement, stacking, focus | left to the window manager | the backend, or the frame manager, decides them itself |
| Event process | a slot of the port, which SDL2 leaves empty | TV has processes of its own (mouse, keyboard); the port needs a defined way to say "events are read by someone" |
| Keys | X keysyms through `clim-xcommon`, SDL scancodes | its own table to the names of `standard-keys.lisp` |
| Pixels | `Extensions/render` already serves two backends that own a frame buffer | a TV backend is of this kind: `render-port-mixin`, a mirror with an image and a way to show it. SDL2's is 125 lines in `medium-sw.lisp` |
| Fonts | TrueType through `Extensions/fonts` | the same, or TV fonts with their own metrics |
| Default port | hard-wired to CLX | must be settable without a feature expression |

## 6. The contract as it should be

All [plan]. In the order in which the suite of section 7 needs them.

1. **One package.** Every name a backend defines a method on or calls is exported
   from `CLIM-BACKEND`, starting with the 18 of 3.2. The lint rule "no `climi::`
   under `Backends/`" keeps it so, with the helpers for geometry and designs
   exported from `CLIM-EXTENSIONS`.
2. **A backend says what it lacks.** `port-capabilities (port)` returns a list of
   keywords, default empty. Today the lack shows as a warning (grab), an
   error (pixmap, moving the pointer, raise and bury on Null), `nil` (graft size,
   modifier state) or silence (clipboard, iconify events). The keywords are in 7.2.
   For each one the contract names the single refusal: a function of a missing
   capability returns `nil` and changes nothing; it does not warn, and it is never
   left without a method.
3. **Pixels can be read back.** `medium-pixels (medium x y width height)` returns an
   array of 32-bit ARGB, for a medium on a mirror or a pixmap, after
   `medium-finish-output`. Three backends have it for the price of one method in
   `Extensions/render`; CLX reads the X window or pixmap.
4. **Geometry.** `set-mirror-geometry` returns the edges the mirror has or will
   have, as integers. A capability tells whether a configuration event follows. One
   rule for fractions, the same in every backend: each edge rounded half up with
   `round-coordinate`, the size being the difference. Today CLX rounds the position
   and the size separately and SDL2 floors the one and rounds up the other.
5. **Show and repaint.** After `enable-mirror` the backend either sends one repaint
   event for the whole mirror or has kept the pixels. `enable-mirror` and
   `disable-mirror` on a mirror already in that state do nothing and send nothing.
6. **Values.** `port-modifier-state` returns one integer. `graft-width` and
   `graft-height` return a positive number in all four units. `process-next-event`
   takes seconds. `pointer-screen-position` returns integers or `nil`.
7. **Processes.** The port answers `port-event-loop-running-p`, in place of the
   test of `port-event-process`. A backend makes events only in its event process.
   Every other function of section 2 may be called from any process. A backend
   function called from a process that holds a mirror lock or the port lock does
   not wait for the event process. `with-graft-locked` goes.
8. **Pixmaps.** A protocol class `pixmap` with the three readers, and
   `allocate-pixmap` dispatching on the port, as in Franz, so that the faux medium
   of a recording stream can allocate one.
9. **Mirrors of inner sheets** are chosen by an initarg of the frame manager that
   every backend understands, not by a CLX option; a backend without inner windows
   lists that as a lack.
10. **Out of the backend:** the test of the frame's state in `Backends/CLX/input.lisp`
    (the core can tell a deiconify from a map), the ranking of menus in SDL2 (a flag
    of the mirror), and the default server path (done: `note-default-port-type`).
11. **`unshrink-mirror`** is called by `note-frame-deiconified`, or removed.
12. **`text-input-event`** is removed from the package or defined; today the one
    class for text of an input method is `window-ime-commit-event`.

Not proposed: asking the mirror for its region as Franz does. The fork's events
carry it, and a second source would have to be kept equal to the first.

## 7. A suite that a backend runs against itself

### 7.1 Shape

A property suite `backend` in `Tests/properties/backend/`, in the existing harness
(`defproperty`, pins, planted defects, seeds). It never names a backend. It gets a
*subject*: a description of the backend under test, chosen by
`MCCLIM_BACKEND` (`scripted`, `null`, `raster`, `clx`, `clx-fb`, `sdl2`, `ps`,
`pdf`, `svg`; later `tv`).

```lisp
(define-backend-subject :sdl2
  :server-path '(:sdl2)
  :systems '("mcclim-sdl2")
  :lacks '(:inner-mirrors :iconify-events :geometry-is-final)
  :pixels #'subject-pixels-of-image-mirror
  :input #'subject-input-by-xtest)
```

`scripts/properties --suite backend` runs the subjects that need no display.
`scripts/conformance SUBJECT` starts a private Xvfb as `scripts/gui-replay` does and
runs the same suite for a subject that needs one. A TV backend adds one
`define-backend-subject` form and two functions.

### 7.2 What a backend lacks

Each property names the capabilities it needs. A subject that lacks one skips the
property and the run says so: `PROPERTY-SKIPPED backend.grab.release lacks :grab`,
and at the end one line per subject with the numbers run and skipped. A skip is
never silent, and a subject may not lack a capability of the first group.

| Group | Capabilities |
|---|---|
| Every backend | `:port`, `:graft`, `:medium`, `:text-metrics` |
| Windows | `:mirrors`, `:inner-mirrors`, `:stacking`, `:title`, `:icon`, `:iconify`, `:iconify-events`, `:geometry-is-final` or `:geometry-events` |
| Input | `:events`, `:pointer`, `:pointer-warp`, `:grab`, `:cursors`, `:keys`, `:text-input` |
| Pixels | `:pixels`, `:read-pixels`, `:pixmaps`, `:copy-area`, `:copy-functions`, `:move-pixels`, `:buffering` |
| Other | `:external-clipboard`, `:connection-loss`, `:files`, `:pages`, `:event-loop-thread`, `:single-process` |

Until proposal 2 of section 6 is in the product, the list of a subject is written in
the suite. Then the subject's list is `port-capabilities`, and one more property
checks both directions: what a port declares as lacking refuses in the one agreed
way, and what it does not declare passes its properties.

For each lack there is a refusal property that runs *only* on subjects that lack
it, so a lack is also tested: a missing grab returns false and leaves
`port-grabbed-sheet` empty, a missing pixmap capability signals the one documented
condition, and so on.

### 7.3 How pixels are read back

Verified with a red square of 10 by 10 drawn at 0.5 0.5 on a white window: 100 red
pixels on each of the four [run].

| Subject | Way | Limits |
|---|---|---|
| `raster`, `clx-fb`, `sdl2`, later `tv` | the array of the image of the mirror, `mcclim-render:image-mirror-image` | reads what the renderer wrote, not what reached the screen |
| `clx` | `xlib:get-image` of the X window, or of a pixmap | the window must be mapped and not covered; a pixmap has no such limit |
| `null`, `ps`, `pdf`, `svg` | none | they run the properties that need no pixels |

The suite draws into a pixmap where it can (`with-output-to-pixmap`, then read the
pixmap), which is independent of exposure and window managers, and into a window
only for the properties about windows. The function is in the suite's support
first and becomes `medium-pixels` of the product (proposal 3).

What is compared:

- **Exact:** clearing, filled rectangles, an edge on the center of a pixel being rounded
  half up (2.6), the clipping region, an opaque ink, a translation of the medium,
  `medium-copy-area`, `copy-from-pixmap`, the BOOLE operations, `move-mirror-pixels`.
- **Against RasterImage, with a tolerance:** random scenes of the existing generators
  (`Tests/properties/generators/scene.lisp`) drawn on the subject and on `:raster`.
  The measure and the tolerance are those of `Tests/properties/drawing/oracle.lisp`.
- **Bounds only:** text. Its ink lies within `text-bounding-rectangle*`.

### 7.4 How input is put in

| Subject | Way |
|---|---|
| `scripted` | the model server of `Tests/properties/sheets/test-port.lisp` |
| `clx`, `clx-fb`, `sdl2` | XTest on the private X server, as `Tests/gui/driver.lisp` does |
| `tv` | its own input queue |

The suite records every event that reaches `distribute-event` and checks the record;
it runs no frame loop.

### 7.5 Properties

| Area | Properties | Needs |
|---|---|---|
| Port | `find-port` twice gives one port; a destroyed port is forgotten and the next is new; `destroy-port` twice is harmless; `process-next-event` with a timeout returns `nil :timeout` after that time and not before; with a wait function that is true it returns `nil :wait-function` | `:port`; the timeout ones `:single-process` |
| Graft | the region is 0 0 width height; inches times 25.4 is millimeters; `:screen-sized` is 1; `find-graft` twice gives one graft | `:graft` |
| Text | `text-size` of a string without newlines: the width is the sum over its characters where the font has no kerning; height at least ascent + descent; baseline equals ascent; two lines are twice as high; a fixed-width style has one character width; works on a medium without drawable; `text-style-mapping` is not `nil` for every standard family, face and size | `:text-metrics` |
| Mirrors | after adopting a random tree exactly the sheets of mirrored classes have mirrors and after disowning none; `realize-mirror` is called once per sheet; the edges returned by `set-mirror-geometry` are integers and, when final, are what the next read gives; enabling twice equals enabling once; the calls on a destroyed mirror do nothing | `:mirrors` |
| Window events | a shown mirror gets one map event and one repaint, or keeps its pixels; a hidden one an unmap event; a resize from outside gives a configuration event with the new region; a close request gives the delete event | `:mirrors`, `:events` |
| Pointer events | a press at x y in a window gives an event with these native coordinates, this button, a button state that includes it and the modifiers held; a release outside the window still reaches it; enter and exit events are balanced like a stack over any path of the pointer; the wheel gives a scroll event whose delta has the sign of the direction | `:events`, `:pointer` |
| Pointer | the screen position is inside the graft or `nil`; after warping it reads the same; a grab sends all events to the grabbing sheet until the release of the grab | `:pointer`, `:pointer-warp`, `:grab` |
| Keys | every key of `standard-keys.lisp` arrives with its standard name, and with its character where the table has one; modifier bits follow presses and releases | `:keys` |
| Pixels | the exact ones of 7.3; nothing is drawn outside `medium-device-region`; after `medium-finish-output` what was drawn can be read | `:pixels`, `:read-pixels` |
| Pixmaps | width, height, depth of a new pixmap; `with-output-to-pixmap` starts transparent; the four directions of `medium-copy-area` agree with reading and writing the pixels | `:pixmaps`, `:copy-area` |
| Scenes | 7.3, against RasterImage | `:pixels`, `:read-pixels` |
| Files | every scene is written without a condition and the file is not empty; `new-page` gives that number of pages | `:files`, `:pages` |
| Clipboard | what one sheet publishes another one of the port gets, in each format | `:port` |
| Frame manager | adopting a frame gives a top-level sheet with a mirror, a menu gives an unmanaged one, disowning removes the mirrors | `:mirrors` |
| Processes | two processes that draw on two sheets of one mirror lose no pixels; a mirror function called while its window is destroyed by another process does nothing; no backend function waits for the event process while the caller holds a mirror lock or the port lock (a hook as in `robust/lock-order.lisp`) | `:mirrors`, `:event-loop-thread` |
| Faults | a lost connection wakes every frame once, and `find-port` then gives a new port | `:connection-loss` |
| Refusals | 7.2 | the lack of each |

Each property gets a planted defect, as the conventions ask. They are planted in the
`scripted` subject, whose server is in the test tree: a wrong edge from
`set-mirror-geometry`, a lost exit event, a pixel off by one in `move-mirror-pixels`.

### 7.6 Order of building

Each step is half a day for one worker and ends with the suite green, or with
failures pinned as known, on the subjects it names. Steps 1 to 11 change no library
code. What is built so far, and what it found, is in `reports/backend-suite.md`; how to
write a property or a subject is in `Tests/properties/README.md`.

1. **Skeleton** (built). `Tests/properties/backend/`, `define-backend-subject`, the choice by
   `MCCLIM_BACKEND`, skips that are printed and counted. Subjects `scripted` and
   `null`. Port and graft properties, the first refusals.
2. **Display** (built). `scripts/conformance`; subjects `clx`, `clx-fb`, `sdl2`, `raster`,
   `ps`, `pdf`, `svg` with their lists of lacks taken from section 4. Port and graft
   properties on all nine.
3. **Text** (built). The text properties on all nine.
4. **Reading pixels** (built). The two ways of 7.3 in the suite's support, checked against
   each other on `clx-fb`, which has both. The exact pixel properties.
5. **Pixmaps and copies** (built). Pixmaps, the four copies, BOOLE operations,
   `move-mirror-pixels`.
6. **Scenes and files** (built). Scenes against the model of the drawing properties, on
   RasterImage too; the file properties.
7. **Mirrors without input.** The recorder of `distribute-event`; mirror life,
   geometry values, idempotence, the frame manager properties.
8. **Input.** The adapter of 7.4 for the scripted server and XTest; press, motion,
   release, coordinates, button state.
9. **Crossings, grabs, keys.** Balanced enter and exit, grabs, the key table.
10. **What the window system answers.** Map, unmap, repaint, configuration, delete,
    stacking.
11. **Processes and faults.** The lock hook, two processes, destroy during a call,
    the lost connection.
12. **A second scripted subject with pixels:** the scripted server with
    `render-port-mixin` and an image per window, with no X behind it. It must pass
    everything that `sdl2` passes. It is the proof that the suite can be met by a
    backend in the same image, and the pattern for TV.
13. **Into the product** (needs a decision): `port-capabilities` and
    `medium-pixels` in `CLIM-BACKEND`; the subjects read them; the property that
    declared and observed lacks agree.
14. **The names** (needs a decision): the internal names of 3.2 exported, the lint
    rule, and the points 4 to 12 of section 6, one worker each, each with the
    property of this suite that failed before.

## 8. What was run

- `nix develop -c Tools/conformance/run`, on this branch, five times; the last
  output is appendix A and B. It exits 0 and prints every line of the probe.
- Nothing else. No replay, no property suite and no Genera run belongs to this
  work; no library code is changed.

Not verified: every row marked [read]; SDL2 with a window manager or on Wayland;
the two lock rules of 2.13; the comparison with Genera, which rests on Franz's
source and the museum's description, not on a run.

## Appendix A. Methods of each backend

Output of `Tools/conformance/run` [run]. A row is a generic function of the core that at
least one backend has a method for. **own**: a method on a class of that backend, or on its
server path keyword. A name: a method inherited from that library or backend (`render` is
`Extensions/render`, `ttf` is `Extensions/fonts`, `ps-font` is `Backends/PostScript/font`).
**core**: only a method of the core applies. **-**: no method applies. CLX-fb uses the graft,
pointer and frame manager of CLX as they are, which the classification by classes shows as
`-` or `core` for the graft functions. Functions that are exported from none of the packages
are internal names.

| Function | Exported from | clx | clx-fb | sdl2 | null | raster | ps | pdf | svg |
|---|---|---|---|---|---|---|---|---|---|
| `(setf clim-backend::.pointer-screen-position-star.)` | none | own | core | own | core | core | core | core | core |
| `adopt-frame` | clim, climb | own | core | core | own | core | core | core | core |
| `allocate-pixmap` | clim | own | render | render | own | render | core | core | core |
| `bury-mirror` | clim, climb, silica | own | clx | own | - | - | - | - | - |
| `change-space-requirements` | clim |  |
| `compose-space` | clim | core | core | core | core | own | core | core | core |
| `clim-internals::copy-functions-supported-p` | none | own | render | render | own | render | core | core | core |
| `deallocate-pixmap` | clim | own | core | core | own | core | core | core | core |
| `clim-backend:destination-element-type` | climb | core | core | core | core | own | core | core | core |
| `destroy-mirror` | clim, climb | own | own | own | own | render | core | core | core |
| `destroy-port` | clim, climb | own | clx+ttf | own | core | ttf | core | core | ttf |
| `clim-backend:disable-mirror` | climb | own | clx | own | own | core | core | core | core |
| `distribute-event` | clim | core | core | own | core | core | core | core | core |
| `clim-backend:enable-mirror` | climb | own | clx | own | own | - | - | - | - |
| `clim-backend:find-concrete-pane-class` | climb | own | core | core | core | core | core | core | core |
| `clim-backend:find-port-type` | climb, silica | own | own | own | own | own | own | own | own |
| `clim-extensions:font-face-all-sizes` | clime | own | core | core | core | core | core | core | core |
| `clim-extensions:font-face-text-style` | clime | own | core | core | core | core | core | core | core |
| `clim-extensions:font-family-all-faces` | clime | own | core | core | core | core | core | core | core |
| `graft-height` | clim, climb | own | - | own | own | own | own | own | own |
| `graft-orientation` | clim | core | core | core | core | own | core | core | core |
| `graft-width` | clim, climb | own | - | own | own | own | own | own | own |
| `clim-backend:invoke-with-output-buffered` | climb | own | core | core | core | core | core | core | core |
| `clim-extensions:invoke-with-output-to-drawing-stream` | climb, clime | core | core | core | core | own | own | own | own |
| `clim-backend:invoke-with-standard-output` | climb | core | core | core | core | own | own | own | core |
| `invoke-with-text-style` | clim | core | core | core | core | core | ps-font | ps-font | core |
| `clim-extensions:line-style-effective-dashes` | clime | own | core | core | core | core | own | own | core |
| `clim-extensions:line-style-effective-thickness` | clime | core | core | core | core | core | own | own | core |
| `make-device-font-text-style` | clim | ttf | ttf | ttf | core | ttf | ps-font | ps-font | ttf |
| `clim-backend:make-frame-manager` | climb, silica | own | clx | core | own | core | core | core | core |
| `clim-backend:make-graft` | climb | own | clx | own | own | own | own | own | own |
| `make-medium` | clim, climb, silica | own | own | own | own | own | own | own | own |
| `medium-beep` | clim, climb | own | core | own | own | core | core | core | core |
| `medium-buffering-output-p` | clim, climb | own | core | core | core | core | core | core | core |
| `(setf medium-buffering-output-p)` | clim, climb | own | core | core | core | core | core | core | core |
| `medium-clear-area` | clim, climb | own | render | render | own | render | core | core | core |
| `(setf medium-clipping-region)` | clim, climb | core | core | core | own | core | core | core | core |
| `medium-copy-area` | clim, climb | own | clx+render | render | own | render | core | core | core |
| `clim-internals::medium-draw-areas*` | none | core | render | render | core | render | own | own | own |
| `clim-extensions:medium-draw-bezigon*` | climb, clime | core | core | core | core | core | core | core | own |
| `medium-draw-ellipse*` | clim, climb | own | render | render | own | render | own | own | own |
| `medium-draw-line*` | clim, climb | own | render | render | own | render | own | own | own |
| `medium-draw-lines*` | clim, climb | core | core | core | own | core | own | own | core |
| `medium-draw-point*` | clim, climb | own | render | render | own | render | own | own | own |
| `medium-draw-points*` | clim, climb | own | core | core | own | core | own | own | core |
| `medium-draw-polygon*` | clim, climb | own | render | render | own | render | own | own | own |
| `medium-draw-rectangle*` | clim, climb | own | render | render | own | render | own | own | own |
| `medium-draw-rectangles*` | clim, climb | own | core | core | own | core | own | own | core |
| `medium-draw-text*` | clim, climb | own | render+ttf | render+ttf | own | render+ttf | own | own | own |
| `medium-drawable` | clim | core | core | core | core | core | core | core | own |
| `medium-finish-output` | clim, climb | own | own | own | own | core | core | core | core |
| `medium-force-output` | clim, climb | own | own | own | own | core | core | core | core |
| `(setf medium-line-style)` | clim, climb | core | core | core | own | core | core | core | core |
| `clim-extensions:medium-miter-limit` | climb, clime | own | render | render | own | render | own | own | own |
| `(setf medium-text-style)` | clim, climb | own | core | core | own | core | core | core | core |
| `clim-backend:move-mirror-pixels` | climb | own | clx+render | render | core | render | core | core | core |
| `new-page` | clim | - | - | - | - | - | own | own | - |
| `note-space-requirements-changed` | clim, climb | core | core | core | own | core | core | core | core |
| `pane-viewport` | clim | core | core | core | core | core | own | own | core |
| `clim-internals::pixmap` | none | own | - | - | - | - | - | - | - |
| `(setf clim-internals::pixmap)` | none | own | - | - | - | - | - | - | - |
| `pixmap-depth` | clim | own | core | core | own | core | core | core | core |
| `pixmap-height` | clim | own | core | core | own | core | core | core | core |
| `(setf pixmap-height)` | clim | own | - | - | - | - | - | - | - |
| `pixmap-width` | clim | own | core | core | own | core | core | core | core |
| `(setf pixmap-width)` | clim | own | - | - | - | - | - | - | - |
| `pointer-button-state` | clim, climb | own | core | own | core | core | core | core | core |
| `(setf pointer-cursor)` | clim | core | core | own | core | core | core | core | core |
| `clim-backend:pointer-screen-position` | climb | own | core | own | core | core | core | core | core |
| `port` | clim | core | core | core | core | core | own | own | core |
| `(setf port)` | clim | core | core | core | core | core | own | own | core |
| `clim-extensions:port-all-font-families` | clime | own | clx+ttf | ttf | core | ttf | core | core | ttf |
| `clim-extensions:port-cancel-selection-request` | clime | own | clx | core | core | core | core | core | core |
| `clim-internals::port-connection-lost-p` | none | own | clx | own | core | core | core | core | core |
| `clim-backend:port-force-output` | climb | own | own | own | own | core | core | core | core |
| `clim-backend:port-grab-pointer` | climb | own | clx | own | core | core | core | core | core |
| `clim-extensions:port-internalize-selection` | clime | own | clx | core | core | core | core | core | core |
| `port-keyboard-input-focus` | clim | core | core | core | own | core | core | core | core |
| `(setf port-keyboard-input-focus)` | clim | core | core | core | own | core | core | core | core |
| `clim-extensions:port-list-selection-lisp-formats` | clime | own | clx | core | core | core | core | core | core |
| `clim-extensions:port-list-selection-wire-formats` | clime | own | clx | core | core | core | core | core | core |
| `clim-extensions:port-materialize-selection` | clime | own | clx | core | core | core | core | core | core |
| `port-modifier-state` | clim | own | clx | own | own | - | - | - | - |
| `port-pointer` | clim | core | core | own | core | core | core | core | core |
| `clim-extensions:port-publish-selection` | clime | own | clx | own | core | core | core | core | core |
| `clim-extensions:port-release-selection` | clime | own | clx | core | core | core | core | core | core |
| `clim-extensions:port-request-selection` | clime | own | clx | own | core | core | core | core | core |
| `clim-extensions:port-selection-format-equal-p` | clime | own | clx | core | core | core | core | core | core |
| `clim-backend:port-ungrab-pointer` | climb | own | clx | own | core | core | core | core | core |
| `process-next-event` | clim | own | clx | own | own | core | core | core | core |
| `clim-backend:put-mirror-geometry` | climb | core | render | render | core | render | core | core | core |
| `raise-mirror` | clim, climb, silica | own | clx | own | - | - | - | - | - |
| `realize-mirror` | clim, climb | own | own | own | own | render | core | core | core |
| `resize-sheet` | clim | core | core | core | core | own | core | core | core |
| `restart-port` | clim | core | core | own | core | core | core | core | core |
| `scroll-extent` | clim | core | core | core | core | core | own | own | core |
| `clim-backend:set-mirror-geometry` | climb | own | clx+render | own | own | own | core | core | core |
| `clim-backend:set-mirror-icon` | climb | own | clx | own | - | - | - | - | - |
| `clim-extensions:set-mirror-ime` | clime | core | core | own | core | core | core | core | core |
| `clim-extensions:set-mirror-ime-region` | clime | core | core | own | core | core | core | core | core |
| `clim-backend:set-mirror-name` | climb | own | clx | own | - | - | - | - | - |
| `clim-backend:set-sheet-pointer-cursor` | climb | own | clx | own | own | core | core | core | core |
| `sheet` | clim | own | - | - | - | - | - | - | - |
| `sheet-native-region` | clim | core | core | core | core | core | own | own | own |
| `sheet-native-transformation` | clim | core | core | core | core | core | own | own | own |
| `sheet-region` | clim | core | core | core | core | core | own | own | core |
| `clim-backend:shrink-mirror` | climb | own | clx | own | own | - | - | - | - |
| `clim-backend:text-bounding-rectangle*` | climb | own | ttf | ttf | own | ttf | ps-font | ps-font | ttf |
| `text-size` | clim, climb | own | ttf | ttf | own | ttf | ps-font | ps-font | ttf |
| `text-style-ascent` | clim, climb | own | ttf | ttf | own | ttf | ps-font | ps-font | ttf |
| `clim-backend:text-style-character-width` | climb | own | ttf | ttf | own | ttf | core | core | ttf |
| `text-style-descent` | clim, climb | own | ttf | ttf | own | ttf | ps-font | ps-font | ttf |
| `text-style-height` | clim, climb | core | core | core | own | core | ps-font | ps-font | core |
| `text-style-mapping` | clim, climb | own | ttf | ttf | own | ttf | ps-font | ps-font | own |
| `(setf text-style-mapping)` | clim, climb | core | core | core | own | core | ps-font | ps-font | core |
| `text-style-width` | clim, climb | core | core | core | own | core | ps-font | ps-font | core |
| `clim-backend:unshrink-mirror` | climb | - | - | own | - | - | - | - | - |

## Appendix B. What a port of each backend returns

Output of `Tools/conformance/run` [run], on Xvfb with a screen of 1280 by 900 and no window
manager. The frame has an application pane of 200 by 100 above a push button. "error" with a
type means that the call signalled that condition. An empty cell: not asked of that backend.

| Asked | null | raster | ps | pdf | svg | clx | clx-fb | sdl2 |
|---|---|---|---|---|---|---|---|---|
| process-next-event with a timeout of 0.3 s | nil timeout 0.308 |  |  |  |  |  |  |  |
| port class | null-port | raster-image-port | postscript-port | pdf-port | svg-port | clx-ttf-port | clx-fb-port | sdl2-sw-port |
| port type | null | raster | ps | pdf | svg | clx-ttf | clx-fb | sdl2 |
| event process | nil | nil | nil | nil | nil | t | t | nil |
| port lock held by nobody | t | t | t | t | t | t | t | t |
| modifier state | nil | error no-applicable-method-error | error no-applicable-method-error | error no-applicable-method-error | error no-applicable-method-error | 0 nil nil nil | 0 nil nil nil | 0 |
| frame manager | null-frame-manager | standard-frame-manager | standard-frame-manager | standard-frame-manager | standard-frame-manager | clx-frame-manager | clx-frame-manager | standard-frame-manager |
| pointer class | standard-pointer | nil | nil | nil | nil | clx-basic-pointer | clx-basic-pointer | sdl2-pointer |
| pointer screen position | 0 0 |  |  |  |  | 640 450 | 30 40 | 30 40 |
| pointer button state | 0 |  |  |  |  | 0 | 0 | 0 |
| font families | 3 | 3 | 3 | 3 | 1 | 3 | 3 | 3 |
| focus | nil | nil | nil | nil | nil | nil | nil | nil |
| graft class | null-graft | raster-image-graft | postscript-graft | pdf-graft | svg-graft | clx-graft | clx-graft | sdl2-graft |
| graft orientation, units | default device | graphics device | default device | default device | default device | default device | default device | default device |
| graft mirror | symbol | nil | fd-stream | fd-stream | fd-stream | clx-window | clx-window | nil |
| graft size in device | nil nil | 1 1 | 595 842 | 595 842 | 1 1 | 1280 900 | 1280 900 | 1280 900 |
| graft size in inches | nil nil | 0.020 0.020 | 8.264 11.694 | 8.264 11.694 | 0.010 0.010 | 12.795 9.016 | 12.795 9.016 | 13.333 9.375 |
| graft size in millimeters | nil nil | 0.500 0.500 | 209.903 297.039 | 209.903 297.039 | 0.265 0.265 | 325 229 | 325 229 | 338.667 238.125 |
| graft size in screen-sized | nil nil | 1 1 | 1 1 | 1 1 | error case-failure | 1 1 | 1 1 | 1 1 |
| graft region | 0 0 100 100 | 0 0 1 1 | 0 0 595 842 | 0 0 595 842 | 0 0 1 1 | 0 0 1280 900 | 0 0 1280 900 | 0 0 1280 900 |
| window class | top-level-sheet-pane |  |  |  |  | top-level-sheet-pane | top-level-sheet-pane | top-level-sheet-pane |
| sheets, with a mirror of their own | 4 1 | 3 1 | 2 0 | 2 0 | 2 0 | 4 1 | 4 1 | 4 1 |
| mirror class | symbol | image-mirror-mixin |  |  |  | clx-window | clx-fb-mirror | sdl2-sw-mirror |
| button class | push-button-pane |  |  |  |  | push-button-pane | push-button-pane | push-button-pane |
| window region | 0 0 200 114 |  |  |  |  | 0 0.000 200 134.643 | 0 0.000 200 134.643 | 0 0.000 200 133.729 |
| window position in the graft | 0 0 |  |  |  |  | 0 0 | 0 0 | 0 0 |
| pane native transformation | 0 0 |  |  |  |  | 0 0 | 0 0 | 0 0 |
| mirror geometry | 0 0 200 114 |  |  |  |  | 0 0.000 200 134.643 | 0 0.000 200 134.643 | 0 0.000 200 133.729 |
| medium class | null-medium | raster-image-medium | postscript-medium | pdf-medium | svg-medium | clx-render-medium | clx-fb-medium | sdl2-sw-medium |
| medium drawable | symbol | image-mirror-mixin | fd-stream | fd-stream | fd-stream | clx-window | clx-fb-mirror | sdl2-sw-mirror |
| text style mapping | null | cached-truetype-font | postscript-font-name | postscript-font-name | cached-truetype-font | cached-truetype-font | cached-truetype-font | cached-truetype-font |
| text size of Hello, world | 0 2 12 0 1 | 58 13 58 0 9.169 | 73.122 12.950 73.122 0 10.052 | 73.122 12.950 73.122 0 10.052 | 109 23 109 0 17.327 | 114 24 114 0 18.055 | 114 24 114 0 18.055 | 109 23 109 0 17.327 |
| text size of two lines | 0 4 1 2 1 | 12 26 5 13 9.169 | 15.568 25.900 7 12.950 10.052 | 15.568 25.900 7 12.950 10.052 | 23 46 10 23 17.327 | 24 48 11 24 18.055 | 24 48 11 24 18.055 | 23 46 10 23 17.327 |
| text bounding rectangle | 0 0 0 0 12 0 | 0 -10 58 3 58 0 | -1.078 -10.052 72.324 2.058 73.122 0.000 | -1.078 -10.052 72.324 2.058 73.122 0.000 | 0 -18 109 5 109 0 | 0 -19 114 5 114 0 | 0 -19 114 5 114 0 | 0 -18 109 5 109 0 |
| ascent, descent, height, width | 1 1 2 1 | 9.169 2.330 11.498 9 | 10.052 2.898 12.950 11.662 | 10.052 2.898 12.950 11.662 | 17.327 4.402 21.729 16 | 18.055 4.587 22.643 17 | 18.055 4.587 22.643 17 | 17.327 4.402 21.729 16 |
| fixed width of :fix | t | t | t | t | t | t | t | t |
| character width of m | 1 | 10 | 11.662 12.950 11.662 0 10.052 | 11.662 12.950 11.662 0 10.052 | 18 | 19 | 19 | 18 |
| miter limit | 0 | 0.192 | 0.192 | 0.192 | 0.192 | 0.192 | 0.192 | 0.192 |
| copy functions | t | t | nil | nil | nil | t | t | t |
| buffering output | nil | nil | nil | nil | nil | nil | nil | nil |
| contrasting inks, dash patterns | 8 9 | 8 9 | 8 9 | 8 9 | 8 9 | 8 9 | 8 9 | 8 9 |
| pixmap | null-pixmap 10 7 32 | image-pixmap-mixin 10 7 32 | recorded-pixmap 10 7 32 | recorded-pixmap 10 7 32 | recorded-pixmap 10 7 32 | clx-pixmap 10 7 24 | image-pixmap-mixin 10 7 32 | image-pixmap-mixin 10 7 32 |
| copy to pixmap and back | done | done | done | done | done | done | done | done |
| red pixels of a square of 10 by 10 at 0.5 | no way symbol | 100 returned pattern |  |  |  | 100 GetImage of the window | 100 image of the mirror | 100 image of the mirror |
| move pixels of the window | nil |  |  |  |  | t | t | t |
| grab, ungrab | nil nil nil |  |  |  |  | t the top-level-sheet-pane nil | t the top-level-sheet-pane nil | t the top-level-sheet-pane nil |
| pointer position set to 30 40 in the window | error simple-error |  |  |  |  | 30 40 | 30 40 | 30 40 |
| publish and request the clipboard | text string |  |  |  |  | text string | text string | text string |
| raise | error no-applicable-method-error |  |  |  |  | done | done | done |
| bury | error no-applicable-method-error |  |  |  |  | done | done | done |
| new title | error no-applicable-method-error |  |  |  |  | done | done | done |
| shrink | shrunk |  |  |  |  | shrunk | shrunk | shrunk |
| enable after shrink | enabled |  |  |  |  | enabled | enabled | enabled |
| destroy port | done |  |  |  |  | done | done | done |
| stream class |  | raster-image-stream | postscript-stream | clim-pdf-stream | svg-stream |  |  |  |
| stream native transformation |  |  | 0 842 | 0 842 | 0 0 |  |  |  |
| draws |  |  | done | done | done |  |  |  |
| bytes written |  |  | 8296 | 1367 | 638 |  |  |  |

