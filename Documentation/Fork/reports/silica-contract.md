# What a port must provide: the names of `CLIM-SILICA` and a port that owns the screen

Branch `w/silica-contract`. Planning; no code is changed and nothing was run.

Later the fork gets a window system of its own, with CLIM on top of it as on Genera, where CLIM
ran on TV. This report sorts the 199 names of `CLIM-SILICA` that
`parity/synthesis/divergences.md`, part C, lists, says what the contract of
`backend-contract.md` lacks for a port that owns the screen, and gives an ordered list of
pieces, each with its test.

## Result

- **The 199 names:** 51 are for programs, 75 for a port, 73 are internals of the toolkit that
  Genera and Franz share. The tables are in the appendix.
- Of the 51 for programs the fork exports 22 from `CLIM-SILICA` now, 25 exist under another
  name, and 4 have nothing: `compute-symmetric-value`, `map-endpoint-sequence`,
  `map-position-sequence`, `sheet-grabbed-pointer-cursor`. Part C was written before the
  package existed and still lists all of them.
- Of the 75 for a port the fork has 41 in another shape and nothing for 34. Most of the 34 are
  not wanted: the fork measures strings where Franz maps glyphs, keeps the geometry of a mirror
  itself where Franz asks the mirror, and has no pool of events. Twelve point at something a
  port that owns the screen cannot do through the contract of today. They are section 3.
- **The contract lacks, for such a port:** a rule for who paints a window that was shown or
  uncovered; a list of pointer cursors; a way for the port to show the text cursor itself; one
  table of key names, a rule for held keys, and a key that interrupts; a rule for which window
  has the keyboard when there is no window manager; a second screen; a screen that changes its
  size; a title and a border for a window; fonts without a file system.
- **Pieces:** 15, in section 4. The first is a screen in the test tree that all later ones use.
  Six need a decision first; each has a proposal.

## 1. How each statement is known

- **[read]** read in the source of the fork, of Franz (`$FRANZ/silica`, `$FRANZ/genera`) or in
  `$MUSEUM/docs/clim-2-on-genera.md`. Not run.
- **[scan]** a search of the source text of the fork for the name: a defining form, or any use,
  under `Silex`, `Toolkits`, `Backends`, `Extensions` and `Libraries`, and the export lists of
  `Silex/system/packages.lisp`. No Lisp was loaded, so a name that a macro makes is not seen.
- **[plan]** a proposal.

Nothing in this report was measured on Genera. What is said of Genera's port is what Franz's
source of the Genera port does and what the museum's description says; the catalogue has the
names and argument lists of the 199 and no behaviour.

`backend-contract.md` is the contract as it is. This report does not repeat it; "section 6.4"
and the like mean that file.

## 2. The three kinds

| Kind | Meaning | Count | The fork has |
|---|---|---|---|
| **P**, for programs | an application or a library on CLIM calls it or builds on it | 51 | 22 under this name in `CLIM-SILICA`, 25 under another name, 4 nothing |
| **B**, for a port | a port defines a method on it, or calls it to do its work | 75 | 41 in another shape, 34 nothing |
| **G**, internal | how the toolkit of Genera and Franz is built: its gadgets, menus, layout and drawing macros, and tables of its ports. Neither a program nor a port of ours needs it | 73 | its own internals |

A name is P if a program could want it even when a port also uses it, such as
`frame-user-specified-position-p`. A name is B if only a port has a use for it, also when the
fork does not want it.

By subject [scan for the right column of the appendix, the kind is a judgment]:

| Subject | P | B | G |
|---|---|---|---|
| Port and event loop | 1 | 4 | 1 |
| Mirrors | 1 | 17 | 7 |
| Grafts | 4 | 2 | 0 |
| Pointer | 6 | 5 | 0 |
| Cursors | 2 | 4 | 0 |
| Keys and modifiers | 0 | 8 | 0 |
| Events | 1 | 3 | 3 |
| Fonts and text | 1 | 14 | 4 |
| Pixmaps | 0 | 5 | 2 |
| Frames and frame managers | 3 | 13 | 2 |
| Drawing | 2 | 0 | 8 |
| Geometry helpers | 6 | 0 | 0 |
| Layout | 5 | 0 | 14 |
| Gadgets and scrolling | 18 | 0 | 20 |
| Menus | 1 | 0 | 12 |

The 34 names for a port that the fork has nothing for, and what follows from each group:

| Names | What they do in Franz | For the fork |
|---|---|---|
| `mirror-edges*`, `mirror-inside-edges*`, `mirror-inside-region*`, `mirror-native-edges*`, `mirror-region*`, `mirror-region` | ask the mirror where it is | not wanted: the core keeps `sheet-mirror-geometry` and a second source would have to agree with it (section 6 of the contract, last paragraph). A port in the same image returns final edges instead, section 6.4 |
| `mirror-visible-p` | asks whether the mirror is shown | **missing**, 3.2 |
| `port-draw-cursor`, `port-note-cursor-change` | let the port show the text cursor; Genera uses a blinker of the window | **missing**, 3.1 |
| `port-set-sheet-grabbed-pointer-cursor` | a cursor for the time of a grab | not wanted: the core sets the cursor of the grabbing sheet on every event of a grab [read: `distribute-event` for pointer events]. Held by a test in piece 3 |
| `port-canonicalize-gesture-spec`, `port-canonical-gesture-specs`, `port-invalidate-gesture-specs` | ask the keyboard of the port which key and shifts give a character | **missing as a rule**, 3.3: the core compares names, so every port must name keys alike |
| `port-input-focus-selection` | `:click-to-select` or `:sheet-under-pointer` | **missing**, 3.3 |
| `fit-region*-in-region*` | keeps a window inside its superior | the toolkit does it for menus and windows of its own [read: `panes/windows.lisp`, `frames/frames.lisp`]; a frame at a place the program gave is not checked. Piece 12 |
| `frame-wrapper` | the frame manager puts a border and a menu bar around the panes | **missing**, 3.6 |
| `frame-manager-matches-options-p`, `gadget-supplied-scrolling` | a port with several kinds of frame manager, or gadgets of its window system | not wanted |
| `port-default-pane-foreground`, `port-default-pane-background`, `port-default-text-style`, `port-undefined-text-style` | defaults of one port | **missing for a screen without colors or with few fonts**, 3.4 and 3.5 |
| `port-glyph-for-character`, `stream-scan-string-for-writing`, `stream-scan-string-for-writing-1`, `stream-scan-character-for-writing`, `compute-text-x-adjustment`, `compute-text-y-adjustment` | the port maps characters to glyphs of its fonts and the stream lays them out | not wanted: a port measures strings (section 2.7) |
| `basic-pixmap-medium`, `make-pixmap-medium`, `pixmap` | classes for pixmaps | section 6.8 of the contract proposes the class `pixmap`; the other two are not wanted |
| `copy-event`, `deallocate-event` | a pool of events | not wanted |
| `mirror->sheet`, `port-mirror->sheet-table`, `note-sheet-tree-grafted` | the table from mirrors to sheets, and a call for a grafted tree | not wanted in the contract: private to a port |

## 3. What the contract lacks for a port that owns the screen

Such a port has a frame buffer, a mouse and a keyboard, and nothing between it and them: no
server that keeps windows, sends exposures, repeats keys, draws the pointer or lets the user
move a window. Sections 5.3 and 6 of the contract already name five points: who repaints
after a show (6.5), final geometry (6.4), an event loop that is not the port's process (6.7),
the default port (6.10), and pixels read back (6.3). They are not argued again here; the
pieces refer to them. What follows is new or more exact.

How Franz's Genera port does each thing is [read] in `$FRANZ/genera/genera-port.lisp` and
`genera-mirror.lisp`.

### 3.1 Cursors

**The pointer.**

| | Today | Lacking |
|---|---|---|
| Which cursors | `set-sheet-pointer-cursor (port sheet cursor)`; the cursor is a keyword, or a pattern on SDL2 | nothing: the 31 names are in `*pointer-cursor-names*`. Franz's Genera port has 18 |
| A port without cursors | the default method returns `nil`, as section 6.2 asks | nothing |
| A pattern as cursor | SDL2 only | no place for the hot spot |
| Who draws it | the server | the port draws the image over its windows. Nothing in the contract says that the pixels of a window must not contain it. A port that reads its pixels back (6.3) can get this wrong, and the suite would compare a picture with a pointer in it |
| During a grab | the core sets the cursor of the grabbing sheet | nothing; a test is missing |

**The text cursor.** The toolkit draws it through the medium, as a design, where an input line
or a text field has one [read: `extended-output/text-cursor.lisp`, `input-editor/gadgets.lisp`,
`input-editor/editing-stream.lisp`]. It does not blink, and the port never hears of it. Franz
calls `port-note-cursor-change (port cursor stream type old new)` for every change of a
cursor; the default draws, and the Genera port instead moves a blinker of the window, which
blinks while the stream has the keyboard, stands still while it has not, and is off otherwise.
A layer with blinkers of its own has no place to hang them in the fork.

### 3.2 Exposure

| | Today | Lacking |
|---|---|---|
| After a mirror is shown | CLX and SDL2 get an exposure from the server and send `window-repaint-event`. `Extensions/render` repaints by itself in `realize-mirror` [read] | section 6.5: one repaint event, or the pixels were kept. Not yet a rule, and no test |
| After a window that covered it goes away, moves or is buried | the same event from the server, with a region | the same rule, with the region that lost its pixels. A port with an image for each mirror keeps them and sends nothing; one that draws into the frame buffer must send the event. Both are right, the contract has to allow both and say which one a port is |
| Drawing on a mirror that is hidden or covered | allowed on every backend; where it goes is not said | it must be accepted: kept, or dropped and painted later by the rule above. Franz has `mirror-visible-p` and `medium-drawing-possible` so that the core can ask; with the rule the core need not |
| After a resize | `Extensions/render` makes a new image of the new size [read: `%set-image-region`] | who paints it is not said. Not checked whether the core always does |
| When pixels reach the screen | `medium-finish-output`, `medium-force-output`, `port-force-output` before every read of a queue | enough. `flushed-image-mirror-mixin` already notes which rectangles changed [read] |
| Stacking | `raise-mirror`, `bury-mirror`; the order is the window manager's | the port keeps the order itself. After either call the picture on the screen must follow |

### 3.3 Keyboard

| | Today | Lacking |
|---|---|---|
| Names of keys | `standard-keys.lisp`; each backend has a table to them | CLX and SDL2 agree on letters and Escape; Right Super is Super or Super and Hyper (section 4 of the contract). A third port would add a third reading. Franz's Genera port names both cases of a letter `:a` and gives the character with the event [read] |
| Shifted keys in gestures | the core compares the name and the modifiers of the event with the gesture [read: `extended-input/gestures.lisp`, not followed to the end] | Franz asks the port (`port-canonicalize-gesture-spec`) which key and shifts make a character on its keyboard. The fork has no such question, so every port has to deliver the same name and modifiers for the same key. No test holds that the standard gestures can be typed on each backend |
| A held key | the server repeats it; the core knows nothing of it [scan: no "repeat" in the core; SDL2 reads a repeat flag] | what a port sends for a held key is not said: presses only, or a release before each press. A port that owns the keyboard must repeat by itself and needs the rule |
| Modifier keys | events with the names of `standard-keys.lisp`; `port-modifier-state` | nothing. Genera's port makes them from the change of the shift state |
| Which window has the keyboard | the window manager; the port reports it with `window-manager-focus-event` and `window-manager-unfocus-event`. Inside a window the core decides, and a press gives the focus [read: `ports.lisp`] | without a window manager the port decides and must send the same two events. When it does so is not said: on a press in another window, when a window is raised, when the window with the keyboard closes. On Genera raising selects the window [read: `raise-mirror` of the Genera port]; the contract says that the keyboard stays where it is. `port-input-focus-selection` of Franz also allows the keyboard to follow the pointer |
| A key that interrupts | `*asynchronous-abort-gestures*` is exported and `:asynchronous-abort` is Control-Meta-C, and nothing reads either [scan] | on Genera the window answers which process belongs to it, so that Control-Meta-Abort reaches a frame that is busy. In the fork a busy frame cannot be reached from the keyboard at all; under X the user has a terminal for that, on a screen of our own there is none |
| Text of an input method | `set-mirror-ime`, `window-ime-commit-event` | nothing; a port without one keeps the defaults |

### 3.4 Several screens

| | Today | Lacking |
|---|---|---|
| A screen | the graft; one port has grafts that differ in orientation and units only | the rule is not written down: one port for each screen, with the screen in the server path. CLX has it (`:screen-id`) [read]. SDL2 always takes the first display [read: `Backends/SDL2/screen.lisp`]. Franz's Genera port takes `:screen` in the server path, and a program with a second, color screen makes a port for it |
| The pointer | `pointer-screen-position` is `nil` when the pointer is on another screen (section 2.5) | two ports then share one mouse. No test has two ports of one backend: that exactly one answers, and that the windows of the screen it leaves get an exit event |
| A frame that moves to another screen | `(setf frame-manager)` [read: `frames/frames.lisp`] | no test that the mirrors go and come and the picture is the same |
| A screen that changes its size | `note-graft-region`, which CLX and SDL2 call [run: `screen-size` replay]; an open menu comes back onto the screen, other windows stay | SDL2 looks at the first display only |
| A screen without colors | `make-palette (port &key color-p dynamic-p)`, `port-default-palette`, `color-stream-p` | the default colors of panes are constants. A port for a screen in black and white cannot say that the background is white and the foreground black for all its panes |
| Which port is the default | the loaded one with the lowest rank, `note-default-port-type` | nothing |

### 3.5 Fonts

| | Today | Lacking |
|---|---|---|
| Metrics and glyphs | section 2.7. A port with `render-port-mixin` gets TrueType through `Extensions/fonts` [read] | nothing for such a port |
| Where the fonts are | files under `*truetype-font-path*`, opened when a style is first used [read: `fontconfig.lisp`, `mcclim-native-ttf.lisp`] | a machine that starts without a file system needs them in the image. Not checked whether a font that was used before the image was saved needs its file again |
| Fonts of the layer itself (bitmap fonts) | a port can give its own metrics by the functions of section 2.7 | no mixin does it; `Extensions/render` draws text with TrueType only. It is the work of a backend, not of the contract |
| Sizes | `normalize-font-size`: one table from `:normal` and the like to points, for all ports | Franz has it by port (`standardize-text-style`). Only wanted for a screen whose fonts come in few sizes |
| A style that the port has not | `*undefined-text-style*`, one for all ports | the same: only for a port with few fonts. The suite already asks that every standard style has a font (`text.*`, step 3) |
| Resolution | CLX scales by what the server reports, SDL2 by 96 dots per inch (section 4) | a rule: a port scales by the resolution of its graft |

### 3.6 Windows without a window manager

| | Today | Lacking |
|---|---|---|
| Title, border, moving, resizing, closing | the window manager. `set-mirror-name`, `set-mirror-icon`, `shrink-mirror`, `note-size-limits-changed` tell it | nobody draws a title or lets the user move a window. In Franz the frame manager wraps the panes of a frame: `frame-wrapper (frame-manager frame pane)` returns them inside a border and with the menu bar [read: `$FRANZ/genera/genera-frames.lisp`]. The fork has no such call; its menu bar is put in by the toolkit |
| Where a window goes | the window manager, unless the program says | the toolkit keeps its menus and its own windows on the screen. A frame that the program placed is taken as given |
| What the user closes or shrinks | `window-manager-delete-event`, `window-manager-iconify-event` | a port with a title of its own sends the same events |

### 3.7 Other points

- **Restart.** Nothing in the core calls `restart-port` for a new port (section 2.1), and what
  it must do with mirrors that exist is not said. Franz destroys all ports before an image is
  saved and restarts them after [read: `$FRANZ/silica/port.lisp`]. The fork has
  `clime:prepare-for-save`. For a port that owns the screen it is enough that a destroyed port
  leaves nothing behind; piece 13 holds that.
- **Where the debugger shows.** On Genera an error in a CLIM window that fills the screen gives
  a notification, and the user goes to a Listener [read: museum]. Not part of this contract;
  the layer below has to answer it.
- **Pointer documentation and progress notes** go to the who line on Genera. The fork's
  `frame-manager-display-pointer-documentation` and the other `frame-manager-*` functions can
  be replaced by a frame manager (section 2.9), so nothing lacks.
- **Double clicks** are told by time in the gadget, not by the port [read:
  `gadgets/concrete.lisp`]. Nothing lacks.

## 4. Pieces

In order. Each is for one worker. "Decide" means that the lead or Taylor chooses before the
piece starts; the proposal follows the order of authority. A piece changes library code only
where it says so. All properties go into the suite `backend` of `Tests/properties/backend/`,
with a planted defect each, and run on the subjects named.

Where a piece needs a step of section 7.6 of the contract, it says so; those steps are the
work of `backend-suite` and are not listed again.

| # | Piece | Test | Needs |
|---|---|---|---|
| 1 | **A screen in the test tree.** A subject `screen`: one frame buffer; windows with an image each (`render-port-mixin`), drawn onto the buffer in their order; a pointer image; a key table of its own; events from its own queue; no X. This is step 12 of the contract with the frame buffer added. No library code | it passes what `sdl2` passes. New property `screen.is-its-windows`: for random windows, places and order, each pixel of the buffer is that of the topmost shown window there, or the background. Planted: the order reversed | steps 4 and 7 |
| 2 | **Who paints.** The rule of 3.2 in the contract, and a capability `:keeps-pixels`. `screen` gets a second mode that draws into the buffer and keeps nothing. Mends in a backend only if a property fails; until then listed as known | `window.shown-is-painted`, `window.uncovered-is-painted`, `window.resized-is-painted`, `window.drawn-while-hidden`: after the step the pixels of the mirror equal those of the same sheet painted anew. A port that keeps pixels sends no repaint event, another sends events whose regions cover what was lost and no more than the mirror. On `screen` in both modes, `clx`, `clx-fb`, `sdl2`. Planted: an event dropped; a strip of the image lost | 1 |
| 3 | **Pointer cursors.** The list of names moves from the CLX table into the core and is exported from `CLIM-BACKEND`. `set-sheet-pointer-cursor` without a method returns `nil` and does not warn; a name that a port does not know is `:default`. Library code: the list, the default method | `cursor.every-name`: each name can be set and is read back with the port alive. `cursor.of-the-grab`: during a grab the cursor is that of the grabbing sheet wherever the pointer is. `cursor.not-in-the-window`, on `screen`: the buffer shows the image of the name at the pointer, and the pixels read from the window never do. Planted: the image drawn into the window | 1 |
| 4 | **One table of key names.** Decide: a letter key is `:a` in both cases and the character has the case; Escape has `#\Escape`; Right Super is Super. This is what Franz's Genera port and SDL2 do, so CLX changes. Before the change, run every replay that types letters or Escape on CLX | the property "Keys" of section 7.5 on `clx`, `sdl2`, `screen`: every key of `standard-keys.lisp` arrives with its name and character. New `keys.gestures-can-be-typed`: for every standard gesture of the toolkit, the event that the subject makes for its key and modifiers matches the gesture. Planted: a letter named by its shifted character | 1, step 9. Decide |
| 5 | **A held key.** First measure, with a small program on CLX and SDL2, what arrives while a key is held. Then the rule in the contract; proposal: presses repeat, one release at the end, modifier keys do not repeat. `screen` repeats by the rule | `keys.held-key`: n presses of the same key and character, then one release; a held modifier gives one press. Planted: a release before each press | 4. Decide after the measurement |
| 6 | **The keyboard between windows.** Decide: a port says whether it has a window manager (a capability). Without one, a press in a window gives it the keyboard, raising a frame does too, and when the window with the keyboard closes the topmost shown one gets it. This is Genera's `:click-to-select`. With one, nothing changes. Library code only if the core has to help | on `screen`: `focus.follows-press`: one focus event for the pressed window, later keys reach a sheet in it. `focus.follows-raise`. `focus.after-close`: the next window gets one focus event; with no window left, one unfocus event. Planted: the focus event left out | 1. Decide |
| 7 | **A key that interrupts.** Decide: a port may recognise the gestures of `*asynchronous-abort-gestures*` in its event process and then interrupts the process of the frame of the window that has the keyboard, with the `abort` restart. The core gets one function for it, which a port calls with the sheet. Library code: that function | a unit test and a property on `screen`: a frame whose command loops is back at its command loop within a second after the key; a frame that waits for input is not disturbed; a key that is no such gesture arrives as an event. Planted: the wrong frame | 6. Decide |
| 8 | **Two screens.** The scripted server gets a second screen: two ports whose server paths differ in `:screen`, one mouse. The rule "one port for each screen" goes into the contract. No library code unless a property fails | `screens.pointer-is-on-one`: for any path of the mouse exactly one port gives a position, and the windows of the screen it leaves get exit events that balance their enter events. `screens.frame-moves`: after `(setf frame-manager)` the first port has no mirror of the frame, the second has them, and the picture is the same. Planted: both ports answer | 1 |
| 9 | **A screen that changes its size.** Decide: the port sends `window-configuration-event` for the graft; the core sets its region. Library code: the handler | `graft.follows-its-screen`: after the event `graft.region-is-its-size` and `graft.units-agree` hold again, `find-graft` gives the same graft, and a frame opened afterwards is no larger than the new screen. Planted: the region left as it was | 1. Decide |
| 10 | **The event loop is the layer's.** Section 6.7: `port-event-loop-running-p` in place of the test of `port-event-process` in `request-selection`. Library code: the function, its use, a method on SDL2 | a property on `sdl2` and on `screen` with a thread of its own: while that thread runs, no other process calls `process-next-event` during a paste. It fails on `sdl2` first | 1 |
| 11 | **The default port.** Section 6.10: `*server-path-search-order*` becomes a list that a backend puts itself on when it is loaded. Library code: the variable and each backend | a unit test: with `screen` first in the list, `find-port` without a path gives a `screen` port; with the list as today it gives what it gives today | none |
| 12 | **A title and a border.** Decide: `frame-wrapper (frame-manager frame pane)` as in Franz, called when the panes of a frame are made; the default returns the pane. The frame manager of `screen` wraps it in a title that moves the window and has a button that sends `window-manager-delete-event`. A frame that the program placed outside the screen is moved inside when there is no window manager. Library code: the call and the default | `frames.wrapped-is-the-same`: the panes of a wrapped frame have the same sizes and pixels as those of the frame without the wrapper. `frames.title-moves`: a drag on the title calls `set-mirror-geometry` with the new place and no other size. `frames.stay-on-screen`: for random places and sizes the mirror lies in the graft if it fits. Planted: the wrapper left out of the layout | 1, 6. Decide |
| 13 | **Nothing left behind.** No library code unless it fails | `port.leaves-nothing`: after `destroy-port` on `screen` the buffer has no window, no thread of the port lives, and a new port starts with an empty screen; the same after `clime:prepare-for-save`. Planted: a window kept | 1 |
| 14 | **Fonts without files.** No library code unless it fails | a unit test: use every standard style on a `raster` port, then bind `*truetype-font-path*` to a directory that does not exist, and measure and draw each style again. If it fails, the mend is to keep what was loaded | none |
| 15 | **The text cursor of the port.** Decide: `note-text-cursor-changed (port cursor stream)` in `CLIM-BACKEND`, called when a cursor is shown, hidden, moved or its stream gets or loses the keyboard. The default draws as today. A port with the capability `:text-cursors` shows the cursor itself and may let it blink, as on Genera. Library code: the call in the places that draw a cursor | on `screen` with the capability: the calls are exactly the changes, and the medium gets no cursor. Without it, the replays that show an input cursor give the pictures they give now, on both backends. Planted: a call left out when the stream loses the keyboard | 1. Decide |

Pieces 2, 3, 8, 13 and 14 can run side by side once piece 1 is there; 4, 5, 6 and 7 are one
line of work on the keyboard; 9 to 12 and 15 are independent of each other.

### State on 2026-12-29

By reading, unless a run is named. "Waits" is for a decision.

| # | State |
|---|---|
| 1, 2, 6, 8, 12 | open, for later |
| 3 | done but for the tests on a port of its own (needs 1). `*pointer-cursor-names*` and `known-pointer-cursor` are exported from `CLIM-BACKEND`: 31 names on both backends; any other gives the arrow and one warning. A port without cursors does nothing and does not warn. `cursor-names` replay |
| 4 | done on CLX and SDL2: a letter is `:a` in both cases and the character has the case, and Escape has the character `#\Escape` (`key-names` replay). As both ports of Franz, not confirmed on Genera itself. Right Super stays Super and Hyper on SDL2. The property `keys.gestures-can-be-typed` is not written |
| 5 | open, with the work on the ports |
| 7 | waits |
| 9 | done, without the event that the table proposes: a port calls `note-graft-region`. `screen-size` replay on both backends; the property `graft.follows-its-screen` is not written |
| 10 | no fault found: 1,200 pastes on each backend, none lost or read by the asking process [run: a probe; `many-pastes` is its small form, with two processes that ask at once]. `request-selection` still tests `port-event-process` |
| 11 | done. A backend calls `note-default-port-type` with a rank when it is loaded, so the order of loading does not matter. CLX stays in front of SDL2; a port of somebody else comes behind both and before Null. Unit tests `ports.default-order` and `ports.default-port` |
| 13 | in part, for later |
| 14 | done. A face in use goes on without its file. One whose file cannot be opened is replaced: another face of the same family, then the default family, then any font. One warning per file names it and the face used instead. Without any font the error names the file. `drawing.gone-font.*`, replay `gone-fonts`. Not for the FreeType port, which takes its fonts from Fontconfig |
| 15 | in part, for later. A change of the cursor is noted when it becomes active, changes its state or gets the keyboard, not when it moves |

Not a piece: the names of the appendix that the fork has only as internal names
(`port-grabbed-sheet`, `port-grafts`, `port-event-process`, `port-terminated`,
`update-mirror-geometry`, `get-top-level-sheet`, `unmanaged-top-level-sheet-pane`). They belong
to step 14 of the contract, which waits.

## 5. Open, with a proposal each

1. **Part C is out of date.** `Tools/parity/divergences.py` still says that the fork has no
   package `CLIM-SILICA` and lists the 22 names that it exports now. Proposal: whoever runs
   `Tools/parity/run` next writes the file again; `genera-setters` has that in its brief.
2. **Does raising select?** The contract says that the keyboard stays with the window that has
   it; Genera's port selects the raised window. Proposal in piece 6: as Genera where there is
   no window manager, as now where there is one.
3. **Is a blinking text cursor wanted?** Piece 15 only makes it possible.
4. **Who draws the title:** the frame manager with panes of CLIM (piece 12), or the layer below
   with margins of its own windows. Genera's CLIM turns the margins of TV off and lets the
   toolkit draw [read: `realize-mirror` of the Genera port makes the window with no border and
   no label]. Proposal: panes of CLIM.

## 6. What was run

Nothing. No build, test, replay or Genera session belongs to this work, and no library code is
changed.

Read: `backend-contract.md`; `parity/synthesis/divergences.md`, parts C and D; the reports
`missing-names.md`, `cart-genera.md`, `cart-franz.md`, `backend-suite.md`;
`Silex/system/packages.lisp` from `CLIM-BACKEND` on; of `Silex/windowing`: `mirrors.lisp`,
`grafts.lisp`, `pointer.lisp`, `fonts.lisp`, `pixmaps.lisp` and parts of `ports.lisp`;
`Extensions/render/backend/mirror.lisp` and `port.lisp`; of `Backends/SDL2`: `screen.lisp`,
`medium-sw.lisp`; the head of `Tests/properties/sheets/test-port.lisp`. Of Franz:
`silica/port.lisp`, `silica/mirror.lisp`, the port class in `silica/classes.lisp`,
`genera/genera-port.lisp`, `genera-mirror.lisp`, `genera-frames.lisp`, `genera-pixmaps.lisp`.

Not done:

- Part D, the 66 setters, is the work of `genera-setters` and is not sorted here. 25 of
  them belong to names of this report (`port-process`, `sheet-cursor`, `pointer-x-position` and
  the like) and go with their readers.
- The names were not looked up in a loaded image.
- `Backends/CLX`, `Backends/Null`, `genera-medium.lisp` and the event code of Franz
  (`silica/event.lisp`) were searched, not read through.
- The statements marked "not checked" in section 3: who paints after a resize, whether a used
  font needs its file again, and how the core compares a shifted key with a gesture.

## Appendix. The 199 names

"Ours" is what the fork has for it [scan]. `silica:` means that the fork exports the name from
`CLIM-SILICA`. "none" means that nothing in the fork does this.

### For programs (51)

| Name | Subject | Ours |
|---|---|---|
| `sheet-cursor` | cursor | `sheet-pointer-cursor` |
| `sheet-grabbed-pointer-cursor` | cursor | none |
| `invoke-with-sheet-medium` | draw | `with-sheet-medium`; the function of this name is internal |
| `with-medium-clipping-region` | draw | `with-drawing-options` with `:clipping-region` |
| `process-event-locally` | events | `handle-event` |
| `merged-text-style` | fonts | `merge-text-styles`, `medium-merged-text-style` |
| `frame-user-specified-position-p` | frames | `silica:frame-user-specified-position-p` |
| `frame-user-specified-size-p` | frames | `silica:frame-user-specified-size-p` |
| `port-frame-managers` | frames | `find-frame-manager` |
| `change-scroll-bar-values` | gadgets | internal `(setf scroll-bar-values)` |
| `focus-gadget` | gadgets | `silica:focus-gadget` |
| `focus-in-callback` | gadgets | `silica:focus-in-callback` |
| `focus-out-callback` | gadgets | `silica:focus-out-callback` |
| `gadget-alignment` | gadgets | `silica:gadget-alignment` |
| `gadget-columns` | gadgets | `silica:gadget-columns` |
| `gadget-editable-p` | gadgets | `silica:gadget-editable-p` |
| `gadget-focus-in-callback` | gadgets | `silica:gadget-focus-in-callback` |
| `gadget-focus-out-callback` | gadgets | `silica:gadget-focus-out-callback` |
| `gadget-lines` | gadgets | `silica:gadget-lines` |
| `gadget-visible-items` | gadgets | `silica:gadget-visible-items` |
| `invoke-callback-function` | gadgets | `silica:invoke-callback-function` |
| `list-pane-selected-item-p` | gadgets | `silica:list-pane-selected-item-p` |
| `pane-contents` | gadgets | `silica:pane-contents` |
| `scroller-pane-horizontal-scroll-bar` | gadgets | `silica:scroller-pane-horizontal-scroll-bar` |
| `scroller-pane-vertical-scroll-bar` | gadgets | `silica:scroller-pane-vertical-scroll-bar` |
| `viewport-contents-extent` | gadgets | `silica:viewport-contents-extent` |
| `window-shift-visible-region` | gadgets | `scroll-extent` |
| `compute-symmetric-value` | geometry | none |
| `map-endpoint-sequence` | geometry | none |
| `map-position-sequence` | geometry | none |
| `transform-distances` | geometry | `transform-distance` for each |
| `transform-positions` | geometry | internal function of this name with other arguments; `transform-position` for each |
| `transform-position-sequence` | geometry | internal function of this name with other arguments |
| `graft-mm-height` | graft | `graft-height` with `:units :millimeters` |
| `graft-mm-width` | graft | `graft-width` with `:units :millimeters` |
| `graft-pixel-height` | graft | `graft-height` with `:units :device` |
| `graft-pixel-width` | graft | `graft-width` with `:units :device` |
| `change-space-requirements-to` | layout | `change-space-requirements` |
| `change-space-requirements-to-default` | layout | `change-space-requirements` without options |
| `composite-pane` | layout | `silica:composite-pane` |
| `leaf-pane` | layout | `silica:leaf-pane` |
| `standard-sheet` | layout | `silica:standard-sheet` |
| `with-menu-as-popup` | menus | `menu-choose` |
| `sheet-top-level-sheet` | mirror | `silica:sheet-top-level-sheet` |
| `invoke-with-pointer-grabbed` | pointer | `with-pointer-grabbed`; the internal function of this name takes other arguments |
| `pointer-native-x-position` | pointer | `pointer-native-position`: two values |
| `pointer-native-y-position` | pointer | `pointer-native-position` |
| `pointer-x-position` | pointer | `pointer-position`: two values |
| `pointer-y-position` | pointer | `pointer-position` |
| `with-mouse-grabbed-in-window` | pointer | `with-pointer-grabbed` |
| `*ports*` | port | `map-over-ports` |

### For a port (75)

| Name | Subject | Ours |
|---|---|---|
| `port-draw-cursor` | cursor | none; the text cursor is drawn through the medium (`draw-design`) |
| `port-note-cursor-change` | cursor | none |
| `port-set-sheet-grabbed-pointer-cursor` | cursor | none |
| `port-set-sheet-pointer-cursor` | cursor | `set-sheet-pointer-cursor` |
| `allocate-event` | events | `make-instance`; no pool of events |
| `copy-event` | events | none; an event is not changed after it is made |
| `deallocate-event` | events | none; no pool of events |
| `compute-text-x-adjustment` | fonts | none; a medium aligns its text from `text-size` |
| `compute-text-y-adjustment` | fonts | none; the same |
| `define-text-style-mappings` | fonts | `(setf text-style-mapping)` for each style |
| `define-text-style-mappings-1` | fonts | `(setf text-style-mapping)` for each style |
| `medium-text-bounding-box` | fonts | `text-bounding-rectangle*` |
| `port-default-text-style` | fonts | none; `*default-text-style*` for all ports |
| `port-glyph-for-character` | fonts | none; `text-size`, `text-style-character-width` |
| `port-undefined-text-style` | fonts | none; `*undefined-text-style*` for all ports |
| `standardize-text-style` | fonts | `normalize-font-size`, `parse-text-style*` |
| `standardize-text-style-1` | fonts | `normalize-font-size` |
| `stream-scan-character-for-writing` | fonts | none; the stream measures with `text-size` |
| `stream-scan-string-for-writing` | fonts | none; the stream measures with `text-size` |
| `stream-scan-string-for-writing-1` | fonts | none |
| `text-style-mapping*` | fonts | `text-style-mapping` |
| `fit-region*-in-region*` | frames | none; keeping a window on the screen is left to the window manager |
| `frame-manager-matches-options-p` | frames | none; `find-frame-manager` chooses by the port alone |
| `frame-manager-note-pretty-name-changed` | frames | `note-frame-pretty-name-changed`, which calls `set-mirror-name` |
| `frame-wrapper` | frames | none; the toolkit puts the menu bar around the panes, and nothing draws a title or a border |
| `gadget-supplied-scrolling` | frames | none; only a port with gadgets of its window system asks for it |
| `invoke-with-menu-as-popup` | frames | `frame-manager-menu-choose`; a menu is an `unmanaged-top-level-sheet-pane` |
| `make-pane-arglist` | frames | `find-concrete-pane-class`, `make-pane-1` |
| `make-pane-class` | frames | `find-concrete-pane-class` |
| `port-default-pane-background` | frames | none; constants of the toolkit |
| `port-default-pane-foreground` | frames | none; constants of the toolkit |
| `port-move-frame` | frames | `move-sheet` of the top-level sheet, then `set-mirror-geometry` |
| `port-note-frame-adopted` | frames | an `:after` method of `adopt-frame` on the frame manager |
| `update-frame-settings` | frames | an `:after` method of `adopt-frame`; `note-size-limits-changed` |
| `port-graft-class` | graft | `make-graft` |
| `port-grafts` | graft | internal `port-grafts`; `map-over-grafts` |
| `*modifier-keys*` | keys | `+shift-key+`, `+control-key+`, `+meta-key+`, `+super-key+`, `+hyper-key+`, `make-modifier-state` |
| `modifier-keysym` | keys | the modifier names of `standard-keys.lisp` |
| `parse-gesture-spec` | keys | internal `normalize-keyboard-physical-gesture` |
| `*pointer-buttons*` | keys | `+pointer-left-button+` and the other four constants |
| `port-canonical-gesture-specs` | keys | none |
| `port-canonicalize-gesture-spec` | keys | none; the core compares the key name and the modifiers of an event with the gesture |
| `port-input-focus-selection` | keys | none; the keyboard follows a press, never the pointer alone |
| `port-invalidate-gesture-specs` | keys | none |
| `mirror-edges*` | mirror | none; the core keeps `sheet-mirror-geometry` |
| `mirror-inside-edges*` | mirror | none; a mirror has no margins, its inside is 0 0 width height |
| `mirror-inside-region*` | mirror | none; the same |
| `mirror-native-edges*` | mirror | none; `sheet-mirror-geometry` |
| `mirror-region` | mirror | none; `sheet-mirror-geometry` |
| `mirror-region*` | mirror | none; `sheet-mirror-geometry` |
| `mirror-region-updated` | mirror | `window-configuration-event` and its handler |
| `mirror->sheet` | mirror | private to each backend |
| `mirror-visible-p` | mirror | none |
| `note-sheet-tree-grafted` | mirror | none; `realize-mirror` is called for each mirrored sheet |
| `port-mirror->sheet-table` | mirror | private to each backend |
| `set-mirror-edges*` | mirror | `set-mirror-geometry` |
| `set-mirror-region*` | mirror | `set-mirror-geometry` |
| `set-sheet-mirror-edges*` | mirror | `set-mirror-geometry (port sheet region)`, which returns the edges |
| `sheet-top-level-mirror` | mirror | `sheet-mirrored-ancestor`; internal `get-top-level-sheet` |
| `update-mirror-region` | mirror | internal `update-mirror-geometry`, which calls `set-mirror-geometry` |
| `update-mirror-transformation` | mirror | internal `update-mirror-geometry` |
| `basic-pixmap-medium` | pixmaps | none; the medium class of the window, with the pixmap as `medium-drawable` |
| `make-pixmap-medium` | pixmaps | none; `invoke-with-output-to-pixmap` calls `make-medium` |
| `pixmap` | pixmaps | none; every backend has a class of its own |
| `port-allocate-pixmap` | pixmaps | `allocate-pixmap (medium width height)` |
| `port-deallocate-pixmap` | pixmaps | `deallocate-pixmap (pixmap)` |
| `invoke-with-mouse-grabbed-in-window` | pointer | `port-grab-pointer`, `port-ungrab-pointer` |
| `port-grabbing-sheet` | pointer | internal `port-grabbed-sheet` |
| `port-invoke-with-pointer-grabbed` | pointer | `port-grab-pointer`, `port-ungrab-pointer` |
| `port-pointer-position` | pointer | `pointer-screen-position` |
| `port-set-pointer-position` | pointer | `(setf pointer-screen-position)` |
| `port-event-loop` | port | the function `port-io-loop`, which a port cannot replace |
| `port-event-wait` | port | `process-next-event` with `:wait-function` and `:timeout` |
| `port-process` | port | internal `port-event-process` |
| `port-terminated` | port | internal `port-terminated` |

### Internal (73)

| Name | Subject | Ours |
|---|---|---|
| `*all-drawing-options*` | draw | none; the drawing functions are written by hand |
| `all-drawing-options-lambda-list` | draw | none |
| `define-graphics-generic` | draw | none |
| `get-drawing-function-description` | draw | none |
| `+highlighting-line-style+` | draw | none |
| `medium-draw-transformed-rectangles*` | draw | `medium-draw-rectangles*`, `medium-draw-polygon*` |
| `medium-+y-upward-p` | draw | the orientation of the graft |
| `non-drawing-option-keywords` | draw | none |
| `distribute-event-1` | events | the methods of `distribute-event` |
| `port-dispatch-override` | events | none |
| `port-trace-thing` | events | none; the core keeps the sheet under the pointer |
| `define-display-device` | fonts | none |
| `*null-text-style*` | fonts | `(make-text-style nil nil nil)` |
| `*standard-character-set*` | fonts | none; characters are Unicode |
| `text-style-index` | fonts | none |
| `frame-input-buffer` | frames | internal `frame-event-queue` |
| `frame-shell` | frames | none; the top-level sheet has the mirror |
| `activate-gadget-event` | gadgets | none; callbacks are called directly |
| `compute-gadget-label-size` | gadgets | none |
| `compute-list-pane-selected-items` | gadgets | none |
| `drag-gadget-event` | gadgets | none |
| `draw-gadget-label` | gadgets | none |
| `focus-in-gadget-event` | gadgets | none |
| `focus-out-gadget-event` | gadgets | none |
| `gadget-event` | gadgets | none |
| `generic-label-pane` | gadgets | `label-pane` |
| `generic-scroller-pane` | gadgets | `scroller-pane` |
| `inhibit-updating-scroll-bars` | gadgets | none |
| `scroll-bar-shaft-pane` | gadgets | none |
| `scroll-bar-target-pane` | gadgets | none |
| `scroll-bar-value-changed-callback` | gadgets | `value-changed-callback`, `drag-callback` |
| `scroller-pane-gadget-supplies-scrolling-p` | gadgets | none |
| `update-scroll-bars` | gadgets | none |
| `update-scroll-bar-value` | gadgets | none |
| `update-slider-value` | gadgets | none |
| `value-changed-gadget-event` | gadgets | none |
| `viewport-region-changed` | gadgets | none |
| `clear-space-requirement-cache` | layout | none; `change-space-requirements` drops the cache |
| `clear-space-requirement-caches-in-tree` | layout | none |
| `clear-space-requirement-caching-in-ancestors` | layout | none |
| `client-overridability-mixin` | layout | `space-requirement-options-mixin` (internal) |
| `*default-pane-background*` | layout | constants of the toolkit (`*3d-normal-color*`, `+white+`) |
| `*default-pane-foreground*` | layout | constants of the toolkit |
| `default-space-requirements` | layout | none |
| `dropshadow-pane` | layout | none |
| `foreground-background-and-text-style-mixin` | layout | the initargs of `basic-pane` |
| `layout-mixin` | layout | `layout-protocol-mixin` (internal) |
| `note-layout-mixin-region-changed` | layout | `note-sheet-region-changed` |
| `space-requirement-cache-mixin` | layout | none |
| `space-requirement-mixin` | layout | `space-requirement-options-mixin` (internal) |
| `wrapping-space-mixin` | layout | none |
| `choose-from-pull-down-menu` | menus | `menu-choose` |
| `compute-menu-bar-pane` | menus | the option `:menu-bar`; the toolkit builds the bar |
| `initialize-pull-down-menu` | menus | none |
| `make-pull-down-menu` | menus | none |
| `menu-bar-button` | menus | `menu-button-pane` |
| `menu-bar-pane` | menus | `menu-bar` |
| `pixmap-from-menu-item` | menus | none |
| `popup-menu-sheet` | menus | `unmanaged-top-level-sheet-pane` (internal) |
| `pull-down-menu` | menus | none |
| `pull-down-menu-button` | menus | none |
| `pull-down-menu-frame` | menus | none |
| `repaint-affected-command-buttons` | menus | none |
| `sheet-actual-native-edges*` | mirror | computed in `update-mirror-geometry` |
| `sheet-cached-device-region` | mirror | `sheet-device-region` |
| `sheet-cached-device-transformation` | mirror | `sheet-device-transformation` |
| `sheet-shell` | mirror | none |
| `update-mirror-region-1` | mirror | part of `update-mirror-geometry` |
| `update-mirror-transformation-1` | mirror | part of `update-mirror-geometry` |
| `update-region` | mirror | `resize-sheet`, `move-and-resize-sheet` |
| `pixmap-sheet` | pixmaps | none |
| `pixmap-stream` | pixmaps | none; `with-output-to-pixmap` gives a medium |
| `port-display` | port | none; a slot of each backend |
