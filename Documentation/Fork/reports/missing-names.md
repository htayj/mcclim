# Names that Genera CLIM and Franz CLIM have and the fork does not

Branch `w/missing-names`, from next `52f00a25`. The list with proposals was written before any
code. The groups that were agreed on are added one by one:

## For applications

**F1, setters for a pane that is on the screen:**

- `(setf pane-foreground)` and `(setf pane-text-style)` work on all panes, and
  `(setf stream-output-history)` on stream panes. The pane is painted at once. After a new text
  style or output history it also gets the space that its contents ask for, within the window as
  it is. The same value again does nothing. They may be called from another thread. On Genera the
  setters only store the value. A text style can be a list such as `(:fix :roman 10)`.
- On a stream pane a new foreground shows on the earlier output too. A new text style counts for
  the later output of every thread; earlier output keeps its style, and so does output inside
  `with-text-style`. A new output history gets the later output of every thread; a presentation
  or other record that is open at that moment is still finished as it is. If recording is off and
  a text style is bound when the new one is set, unrecorded output keeps the old style afterwards.
- `silica:gadget-editable-p` reads and sets whether the user can change the text of a text field
  or text editor. The cursor now comes and goes at once; before, it stayed until the next paint.
- The package `CLIM-SILICA`, nickname `SILICA`, is there for ported code. It has only names that
  Genera and Franz have there. A name that `CLIM` exports too is the same symbol.

**S1 and S2, focus and readers of gadgets, in `CLIM-SILICA`:**

- A text field or text editor takes `:focus-in-callback` and `:focus-out-callback`. They are
  called with the gadget when it has got or lost the keyboard, for example to check a field that
  the user leaves. As other callbacks they can be a list or come from `command-callback`. The
  class is `silica:focus-gadget`; methods can be written on `silica:focus-in-callback` and
  `silica:focus-out-callback`. They run in the process of the frame, when it handles its next event.
  A gadget whose window is closed gets no more calls, so a field that has the keyboard then does
  not hear of losing it. A field is called when the user goes to a window of another application and
  when they return, as Franz with Motif does by its source.
- `silica:gadget-columns` and `silica:gadget-lines` read the size of a text editor,
  `silica:gadget-alignment` the horizontal alignment of a label, and
  `silica:gadget-visible-items` how many items a list pane shows, `nil` for all.
- `(silica:list-pane-selected-item-p pane item)` tells whether an item is selected.

**S3, S4 and S5, scrolling, classes to build on, sheets and frames, in `CLIM-SILICA`:**

- `(silica:pane-contents scroller)` is the pane that a scroller pane scrolls, which is the border
  if the pane was given with one;
  `silica:scroller-pane-vertical-scroll-bar` and `silica:scroller-pane-horizontal-scroll-bar`
  are its scroll bars, `nil` for one that it does not have.
- `(silica:viewport-contents-extent viewport)` is a region: the output history of a stream pane,
  or else the pane in the viewport.
- `silica:standard-sheet`, `silica:composite-pane` and `silica:leaf-pane` are superclasses for own
  sheets, for panes with children and for panes without.
- `(silica:sheet-top-level-sheet sheet)` is the window that a sheet is in, or `nil`.
- `silica:frame-user-specified-position-p` is `t` if a frame was made with left and top,
  `silica:frame-user-specified-size-p` if it was made with a width and a height. Else they return
  `:unspecified`, as on Genera and in Franz: compare with `(eq t ...)`, as that counts as true.
  The options `:user-specified-position-p` and `:user-specified-size-p` say otherwise.
- `(silica:invoke-callback-function callback &rest arguments)` calls a callback that can be a
  list.

**C1, names of Franz CLIM, in `CLIM`:**

- **A callback can be a list** of a function and more arguments. The function gets the gadget,
  then what the gadget passes, such as the value, then the arguments of the list, as in Franz:
  `(apply (first callback) gadget (append arguments (rest callback)))`. This goes for all
  callbacks of gadgets and for the `:enabled-callback` of a tab page. A callback that is not a
  list is called as before.
- `(command-callback function &rest arguments)` returns such a callback. The function runs as a
  command of the frame of the gadget, with the same arguments, and not during the callback. In
  Franz the gadget only beeps when the frame is busy; here the command waits for its turn.
- `bulletin-board` places panes: `(bulletin-board () ((10 20) pane) ((100 20) other))`. The
  position is that of the upper left corner. The class `bulletin-board-pane` takes points too.
- `color-stream-p` is true for a stream whose palette has colors: that of its frame, or else
  that of its port. It is false for a stream that is not a CLIM output stream.
- `gadget-current-selection` returns the selected text of a text field or text editor, or `nil`.
- `iconic-view` and `+iconic-view+` are a gadget view for presentation methods that draw icons.
- `add-colors-to-palette` and `remove-colors-from-palette` are the names of Franz for
  `add-color-to-palette` and `remove-color-from-palette`.
- `gesture-name-button-and-modifiers` and `gesture-name-keysym-and-modifiers` return the button
  or the key of a gesture name, and the modifier state. The state is `t` for any modifiers. A
  key is a character or a name such as `:up`; in Franz it is always a name.
- `destroy-activity` destroys the frames of an activity.
- A text field or editor that gets a new value drops its selection. Before, the new text was
  selected if some of the old text had been.

**F2, setters for what could only be read:**

- `(setf gadget-active-p)` calls `activate-gadget` or `deactivate-gadget`.
- A gadget that becomes inactive while a button is pressed on it, or its thumb is dragged, ends
  that without the callback of a release. If a method of the client on `note-gadget-activated` or
  `note-gadget-deactivated` signals an error, the gadget is painted all the same.
- `(setf gadget-orientation)`, `(setf gadget-indicator-type)`, `(setf silica:gadget-alignment)`,
  `(setf silica:gadget-columns)` and `(setf silica:gadget-lines)` paint a gadget that is on the
  screen again. It gets the space that it now asks for, except after a new alignment, which needs
  none, and the window keeps its size. The buttons of a radio box or check box are placed anew.
  For a `:text-editor` the scroller around it follows; sizes that the program gave that scroller
  with `change-space-requirements` are lost. On Genera the setters only store the value; there
  was no answer for the indicator type.
- Columns and lines are numbers from 0, or `nil` for the usual size: 20 columns, and 6 lines for
  an editor, 1 for a field. Anything else is an error, as an option and in the setter, and
  changes nothing.
- `(setf displayed-output-record-ink)` paints the place of a record again, in the stream whose
  output history has the record now.
  All parts of a line of text get the ink.
- `(setf cursor-focus)` with true gives the keyboard to the stream of the cursor, and with `nil`
  takes it away, so that no pane has it. In Franz the cursor has a flag of its own instead, which
  the setter changes and which leaves the keyboard where it is.
- `(setf pane-name)`, `(setf frame-name)`, `(setf graph-node-object)`, `(setf cell-min-width)` and
  `(setf cell-min-height)` store the value. `find-pane-named` finds the new name of a pane. The
  title of a frame is its pretty name and stays. The sizes of a cell count in `formatting-cell`,
  so changing them later moves nothing.
- `(setf frame-current-layout)` returns the layout, also if it is the one that is shown.
- The same value again does nothing, and all of them may be called from another thread. An
  orientation, alignment or type of a toggle button that does not exist is an error.

**C3, a new label of a gadget shows:**

- `(setf gadget-label)` paints a gadget that is on the screen again and gives it the space that
  the new label asks for, as new items of a list pane do. Its neighbours may move. The window
  keeps its size, unless the frame has `:resize-frame t`. A size that the application gave stays.
  The same label again does nothing. Before, the new label was only stored; on Genera it still is.
- A label of `nil` is no label, as in Franz. Before, buttons, `labelling` and a title pane wrote
  "NIL". The same holds for the title of a tab page, which `find-tab-page-named` does not find
  as "NIL" any more.

**C3, bitmap files and palettes, in `CLIM`:**

- `(write-bitmap-file pathname array &key designs format)` has the arguments of Franz. The elements
  of the array number the designs. Without designs they are pixels, as `read-bitmap-file` returns
  them. The pathname can be a stream. `(make-bitmap-file-from-pattern pathname pattern &key format)`
  writes a pattern.
- The format is `:bitmap`, the bitmap file of X11 with two colors, unless another one is given.
  `:pixmap` is XPM, which can hold colors and transparent pixels. `:png` keeps translucent colors
  too, `:tiff` makes every pixel opaque. Apart from that, what is written in these formats is the
  same when it is read again. The name of the file does not matter.
- `read-bitmap-file` keeps the order of the specification, `(type pathname)`. The order of Franz,
  `(pathname &key format)`, has only one required argument. If both were taken, a method of a
  program on `(type pathname)` would not load any more.
- `palette-full-palette` and `palette-full-color` read the condition `palette-full`. The fork does
  not signal it, since its palettes never fill up.

**C2, methods that an application can define, in `CLIM`:**

- `(frame-pointer-button-documentation frame button)` and
  `(frame-modifier-key-documentation frame modifier)` return the words of the pointer
  documentation for a keyword such as `:left` or `:shift`: `"L"` and `"sh"` by default.
  `(frame-menu-translator-documentation frame)` is the text for the menu, `"Menu"` by default.
- `(display-invalid-queries frame stream query-info)` is called when the user leaves a dialog
  and values are missing or wrong. `query-info` has a list `(query query-identifier condition)`
  for each; the condition is the error that refused the text, or `nil`. In Franz the default
  method shows a window. Here it shows a line in the dialog and gives the field the keyboard.
- `(note-sheet-gain-focus sheet)` and `(note-sheet-lose-focus sheet)` are called after the
  keyboard focus has changed. `note-input-focus-changed` of the fork still works.

## Count

Each name that CLIM 72.0 on Genera or Franz CLIM 2 defines was looked up in the loaded fork.
The setf functions were counted from the source text before, now by `(fboundp '(setf name))`.

| | Missing | of these on Genera |
|---|---|---|
| `CLIM-SILICA`, defined on Genera | 199 | 199 |
| Setf functions | 92 | 64 |
| `CLIM` and `CLIM-SYS` | 55 | 8 |

Not in the lists: 211 names that only `CLIM-UTILS` of Franz has, such as `dovector` and
`fintern`: tools for its own source and not CLIM. 20 names that only `CLIM-SILICA` of Franz
has: three of them are the frame options of F3, the others are internals. And names that
Genera only exports, with nothing behind them.

None of the missing names is an operator of the published specification. For setf functions
the specification has the reader and not the writer.

The order follows use. Counted were the demos and tests of Franz CLIM, without
`demo-prefill.lisp`, which lists methods for a build, and Scigraph. That is little code, so a
name without a use there can still have one elsewhere.

## Proposal by group

### Add or alias

| Group | Names | What it is for | Who has it | Here | Proposal |
|---|---|---|---|---|---|
| **S1** focus callbacks | 5 | Called when a gadget gets or loses the keyboard; an application checks a text field there | mixed | `note-input-focus-changed` on the sheet, not for gadgets | add |
| **S2** gadget readers | 6 | Read the size, alignment, items and editability of a gadget | both | internal `editable-p`, `text-editor-ncolumns`, `text-editor-nlines`, `visible-items`, so nothing public; `gadget-label-align-x` is exported; the last has nothing | alias, and add `list-pane-selected-item-p` |
| **S3** scrolling, used | 4 | What is scrolled, and its scroll bars. `plot.lisp` uses the first | both | slots of `scroller-pane` without readers | add |
| **S4** classes to build on | 3 | Superclasses for own sheets and panes. `simple-test.lisp` uses the first | mixed | `basic-sheet`, `sheet-leaf-mixin` with `basic-pane`, internal `composite-pane` | add as second class names |
| **S5** sheets and frames | 4 | Window of a sheet; whether the user gave position and size; calling a callback | both | internal `get-top-level-sheet`, slots of the frame, internal `invoke-callback` | add, thin |
| **F1** used by the demos | 7 | Change a pane or gadget while it runs, move a point, use an own output history | mixed | `reinitialize-instance`, `(setf rectangle-edges*)`; no way for points and histories | add four; the setters of points and boxes are left out, see below |
| **F2** useful, reader is here | 19 | Writers for what can only be read here | mixed | `activate-gadget` and `deactivate-gadget` for the first, nothing for most | add 12, without those of boxes |
| **C1** used by demos or Scigraph | 12 | Is the stream in color; icons as a view; several colors at once; selected text; run a callback as a command; a pane with children at fixed places; end an activity; keys of a gesture | Franz | `palette-color-p` of the frame palette, `add-color-to-palette`, `bboard-pane`; the others have nothing | add, two as aliases |
| **C2** methods an application writes | 6 | Other words in the pointer documentation line, another message for wrong input in a dialog, a sheet that gets the keyboard | Franz | the letters are a constant; `note-input-focus-changed` | add the first four, the last two as aliases |

### Decide

| Group | Names | What it is for | Who has it | Here | Proposal |
|---|---|---|---|---|---|
| **F3** options of a frame | 3 | Colors and text style for all panes of a frame, with init options of the same names | Franz | was nothing | done, see [fix-port.md](fix-port.md) |
| **S6** geometry macros | 7 | Transform many coordinates in place, for own output records | both | `transform-position` for each point. Internal functions of two of the names take other arguments | leave out until a program needs them |
| **C3** here, not exported or nearly here | 11 | Write and read bitmap files, look into palettes, focus as an event | Franz | see above | `write-bitmap-file`, `make-bitmap-file-from-pattern`, `palette-full-palette` and `palette-full-color` are done; the rest on request |

### Leave out

| Group | Names | What it is for | Who has it | Here | Proposal |
|---|---|---|---|---|---|
| **S7** same thing under another name | 33 | Various | mixed | the same under another name, see the table below | leave out, give the table to porters |
| **F5** the toolkit sets it itself | 46 | State that the toolkit keeps. Setting it breaks a frame or a stream | mixed | `enable-frame`, `(setf pointer-position)` and other operations | leave out |
| **C4** features we do not have | 7 | Word wrap of editors, space in boxes, color of cursors, printing on Windows, a search path for icons | Franz | - | leave out; word wrap is worth a task of its own |
| **F4** only with a new feature | 6 | Writers for things the fork does not have at all | mixed | - | leave out |
| **S8** gadget events | 6 | Events by which the port of Genera delivers callbacks | both | callbacks are called directly | leave out, nothing would send them |
| **S9** pull-down menus and menu bar | 12 | How Genera builds its own menus | mixed | `menu-choose`, `:menu-bar`, `make-menu-bar` | leave out, internals |
| **S10** parts of gadgets and scroll bars | 16 | Pieces of its own gadgets | mixed | own gadgets of the fork | leave out, internals |
| **S11** layout internals | 16 | Mixins and caches of its layout, default colors | mixed | `change-space-requirements`, `space-requirement-options-mixin`, `layout-protocol-mixin` | leave out, internals |
| **S12** drawing machinery | 8 | Macros that generate its drawing functions | both | written by hand here | leave out, internals |
| **S13** fonts | 15 | Font tables of its ports | mixed | `(setf text-style-mapping)`, `text-size` | leave out, port internals |
| **S14** gestures inside the port | 7 | Gesture tables of the port | both | `add-gesture-name`, `event-matches-gesture-name-p` | leave out, port internals |
| **S15** pixmap classes | 7 | Classes behind pixmaps | both | `with-output-to-pixmap`, `allocate-pixmap` | leave out, port internals |
| **S16** mirrors | 25 | Windows of the window system behind sheets | mixed | `sheet-mirror`, `set-mirror-geometry` | leave out, port internals |
| **S17** port and frame manager | 25 | What a port or frame manager implements for Genera | mixed | the backend protocol of the fork, `CLIM-BACKEND` | leave out, port internals |
| **F6** protocol macros of CLIM-UTILS | 11 | Macros that Franz builds its protocols with | Franz | `defgeneric` | leave out |
| **C5** Japanese input servers | 11 | Connection to Japanese conversion servers of the 1990s | Franz | the SDL2 backend has input methods | leave out |
| **C6** Genera itself | 8 | Tied to the Lisp Machine, or failing there. Decided before | mixed | - | leave out |

## A package `CLIM-SILICA`

The fork has no package of this name, and `CLIM-SYS` or `CLIM` would be the wrong place for
names that Genera and Franz do not have there. Ported code writes `silica:viewport-contents-extent`.
So there is a package `CLIM-SILICA` with the nickname `SILICA`. It exports the names of S1 to S5,
as they are added, and the 20 names of the Genera package that the fork already exports from
another one, such as `make-medium` and `raise-mirror`. `CLIM` gets none of the new Silica names,
so nothing can clash.

## S7: the same under another name

| Genera and Franz | Fork |
|---|---|
| `pointer-x-position`, `pointer-y-position`, and `native` | `pointer-position`, `pointer-native-position`: two values; the single ones work now too |
| `graft-pixel-width`, `graft-mm-width`, and `height` | `graft-width`, `graft-height` with `:units :device` or `:millimeters` |
| `sheet-cursor` | `sheet-pointer-cursor`; both work now |
| `with-medium-clipping-region` | `with-drawing-options` with `:clipping-region` |
| `with-mouse-grabbed-in-window` | `with-pointer-grabbed` |
| `with-menu-as-popup` | not needed, `menu-choose` does it |
| `change-space-requirements-to` | `change-space-requirements` |
| `change-scroll-bar-values` | internal `(setf scroll-bar-values)` |
| `merged-text-style` | `merge-text-styles`, `medium-merged-text-style` |
| `define-text-style-mappings` | `(setf text-style-mapping)` for each style |
| `allocate-event`, `deallocate-event`, `copy-event` | `make-instance`; the fork has no pool of events |
| `invoke-with-pointer-grabbed`, `invoke-with-sheet-medium` | the macros `with-pointer-grabbed`, `with-sheet-medium` |
| `*ports*` | `map-over-ports` |
| `port-grabbing-sheet`, `port-grafts`, `port-frame-managers` | internal `port-grabbed-sheet`, `map-over-grafts`, no list of managers |
| `make-pane-class` | `find-concrete-pane-class` |
| `window-shift-visible-region` | `scroll-extent` |
| `process-event-locally` | `handle-event` |
| `medium-text-bounding-box` | `text-bounding-rectangle*` |
| a method on `invoke-with-text-style` with `(medium style continuation original-stream)` | `(medium continuation style)`, as in the specification. Exchange the two and drop the fourth argument; the continuation is called with the medium or stream itself. In the old order the method does not load. Calls are better written with `with-text-style` |
| `(setf point-x)`, `(setf point-y)` | make a new point |
| `(setf bounding-rectangle*)`, `(setf rectangle-min-x)` and the others of a box | a new box from `make-bounding-rectangle`; for a record `(setf output-record-position)`; for a sheet `move-and-resize-sheet` |

`(setf rectangle-edges*)` exists in the fork and changes a box in place. Use it only on a box that
nothing else holds: the region of a sheet would change without a notification.

## Points and boxes that change in place: left out

Measured on Genera: a line made from a point that is moved keeps its old box, and
`(setf rectangle-max-x)` on the region of a sheet changes the sheet without a word to anyone.
The fork is worse off, since polygons keep the box that they computed.

If a program needs movable points one day: a class `mutable-point`, a subclass of
`standard-point`, has the setters, and on other points they stay an error. `make-polygon`,
`make-polyline`, `make-polybezier` and `make-bezigon` put a fixed copy of such a point in the
region, so a cached box stays right. The graphics editor of Franz would then need only another
superclass for its handles.

## Points to know

- `(setf gadget-active-p)` has to go through `activate-gadget` and `deactivate-gadget`.
- On Genera the setters of a shown pane were tried: they store the value, and the pane keeps its
  size and its picture. Stream panes have no `pane-foreground` or `pane-text-style` there.
  `(setf gadget-editable-p)` is there for sliders as well.

## All names

This list is as it was planned. Setters of it that were added later are in
[genera-setters.md](genera-setters.md). Of the names that were to be left out, these exist now:
the readers of the position of a pointer, `sheet-cursor`, `sheet-grabbed-pointer-cursor`,
`port-frame-managers` and `window-label`.

- **S1, focus callbacks:** `focus-gadget`, `focus-in-callback`, `focus-out-callback`, `gadget-focus-in-callback`, `gadget-focus-out-callback`
- **S2, gadget readers:** `gadget-editable-p`, `gadget-columns`, `gadget-lines`, `gadget-alignment`, `gadget-visible-items`, `list-pane-selected-item-p`
- **S3, scrolling, used:** `viewport-contents-extent`, `scroller-pane-horizontal-scroll-bar`, `scroller-pane-vertical-scroll-bar`, `pane-contents`
- **S4, classes to build on:** `standard-sheet`, `leaf-pane`, `composite-pane`
- **S5, sheets and frames:** `sheet-top-level-sheet`, `frame-user-specified-position-p`, `frame-user-specified-size-p`, `invoke-callback-function`
- **F1, used by the demos:** `(setf pane-foreground)`, `(setf pane-text-style)`, `(setf gadget-editable-p)`, `(setf point-x)`, `(setf point-y)`, `(setf bounding-rectangle*)`, `(setf stream-output-history)`
- **F2, useful, reader is here:** `(setf gadget-active-p)`, `(setf gadget-orientation)`, `(setf gadget-indicator-type)`, `(setf gadget-columns)`, `(setf gadget-lines)`, `(setf gadget-alignment)`, `(setf pane-name)`, `(setf frame-name)`, `(setf cell-min-width)`, `(setf cell-min-height)`, `(setf graph-node-object)`, `(setf displayed-output-record-ink)`, `(setf bounding-rectangle-position)`, `(setf bounding-rectangle-size)`, `(setf rectangle-min-x)`, `(setf rectangle-min-y)`, `(setf rectangle-max-x)`, `(setf rectangle-max-y)`, `(setf cursor-focus)`
- **C1, used by demos or Scigraph:** `color-stream-p`, `iconic-view`, `+iconic-view+`, `add-colors-to-palette`, `remove-colors-from-palette`, `gadget-current-selection`, `command-callback`, `bulletin-board`, `bulletin-board-pane`, `destroy-activity`, `gesture-name-button-and-modifiers`, `gesture-name-keysym-and-modifiers`
- **C2, methods an application writes:** `frame-pointer-button-documentation`, `frame-modifier-key-documentation`, `frame-menu-translator-documentation`, `display-invalid-queries`, `note-sheet-gain-focus`, `note-sheet-lose-focus`
- **F3, options of a frame:** `(setf frame-background)`, `(setf frame-foreground)`, `(setf frame-text-style)`
- **S6, geometry macros:** `transform-positions`, `transform-distances`, `map-position-sequence`, `map-endpoint-sequence`, `transform-position-sequence`, `fit-region*-in-region*`, `compute-symmetric-value`
- **C3, here, not exported or nearly here:** `write-bitmap-file`, `make-bitmap-file-from-pattern`, `make-pattern-from-pixmap`, `pattern-designs`, `palette-full-color`, `palette-full-palette`, `find-closest-matching-color`, `*use-closest-color*`, `focus-event`, `focus-in-event`, `focus-out-event`
- **S7, same thing under another name:** `pointer-x-position`, `pointer-y-position`, `pointer-native-x-position`, `pointer-native-y-position`, `graft-pixel-width`, `graft-pixel-height`, `graft-mm-width`, `graft-mm-height`, `sheet-cursor`, `with-medium-clipping-region`, `with-mouse-grabbed-in-window`, `invoke-with-mouse-grabbed-in-window`, `with-menu-as-popup`, `invoke-with-menu-as-popup`, `change-space-requirements-to`, `change-space-requirements-to-default`, `change-scroll-bar-values`, `merged-text-style`, `define-text-style-mappings`, `define-text-style-mappings-1`, `copy-event`, `allocate-event`, `deallocate-event`, `invoke-with-pointer-grabbed`, `invoke-with-sheet-medium`, `*ports*`, `port-grabbing-sheet`, `port-grafts`, `port-frame-managers`, `make-pane-class`, `window-shift-visible-region`, `process-event-locally`, `medium-text-bounding-box`
- **F5, the toolkit sets it itself:** `(setf frame-state)`, `(setf frame-top-level-sheet)`, `(setf frame-shell)`, `(setf medium-sheet)`, `(setf medium-merged-text-style)`, `(setf medium-merged-text-style-valid)`, `(setf medium-+y-upward-p)`, `(setf sheet-medium)`, `(setf sheet-event-queue)`, `(setf sheet-device-transformation)`, `(setf sheet-native-transformation)`, `(setf sheet-cached-device-region)`, `(setf sheet-cached-device-transformation)`, `(setf sheet-cursor)`, `(setf sheet-grabbed-pointer-cursor)`, `(setf mirror->sheet)`, `(setf output-record-contents-ok)`, `(setf output-record-unique-id)`, `(setf stream-redisplaying-p)`, `(setf stream-rescanning-p)`, `(setf stream-text-output-record)`, `(setf stream-pointers)`, `(setf stream-primary-pointer)`, `(setf pointer-button-state)`, `(setf pointer-native-position)`, `(setf pointer-native-x-position)`, `(setf pointer-native-y-position)`, `(setf pointer-x-position)`, `(setf pointer-y-position)`, `(setf port-alive-p)`, `(setf port-default-text-style)`, `(setf port-dispatch-override)`, `(setf port-frame-managers)`, `(setf port-grabbing-sheet)`, `(setf port-input-focus-selection)`, `(setf port-modifier-state)`, `(setf port-process)`, `(setf port-undefined-text-style)`, `(setf pane-contents)`, `(setf scroller-pane-gadget-supplies-scrolling-p)`, `(setf scroller-pane-horizontal-scroll-bar)`, `(setf scroller-pane-vertical-scroll-bar)`, `(setf viewport-viewport-region)`, `(setf space-requirement-width)`, `(setf space-requirement-height)`, `(setf dynamic-color-palettes)`
- **C4, features we do not have:** `gadget-word-wrap`, `gadget-spacing`, `cursor-color`, `*default-cursor-color*`, `frame-manager-print-file`, `*bitmap-search-path*`, `compute-filter-for-bitmap-format`
- **F4, only with a new feature:** `(setf gadget-word-wrap)`, `(setf gadget-spacing)`, `(setf cursor-color)`, `(setf window-label)`, `(setf scroll-bar-size)`, `(setf scroller-pane-drag-scroll)`
- **S8, gadget events:** `gadget-event`, `activate-gadget-event`, `value-changed-gadget-event`, `drag-gadget-event`, `focus-in-gadget-event`, `focus-out-gadget-event`
- **S9, pull-down menus and menu bar:** `choose-from-pull-down-menu`, `initialize-pull-down-menu`, `make-pull-down-menu`, `pull-down-menu`, `pull-down-menu-button`, `pull-down-menu-frame`, `popup-menu-sheet`, `menu-bar-button`, `menu-bar-pane`, `compute-menu-bar-pane`, `repaint-affected-command-buttons`, `pixmap-from-menu-item`
- **S10, parts of gadgets and scroll bars:** `compute-gadget-label-size`, `draw-gadget-label`, `compute-list-pane-selected-items`, `dropshadow-pane`, `generic-label-pane`, `generic-scroller-pane`, `scroll-bar-shaft-pane`, `scroll-bar-target-pane`, `scroll-bar-value-changed-callback`, `update-scroll-bar-value`, `update-scroll-bars`, `update-slider-value`, `inhibit-updating-scroll-bars`, `scroller-pane-gadget-supplies-scrolling-p`, `gadget-supplied-scrolling`, `viewport-region-changed`
- **S11, layout internals:** `clear-space-requirement-cache`, `clear-space-requirement-caches-in-tree`, `clear-space-requirement-caching-in-ancestors`, `default-space-requirements`, `client-overridability-mixin`, `foreground-background-and-text-style-mixin`, `layout-mixin`, `space-requirement-cache-mixin`, `space-requirement-mixin`, `wrapping-space-mixin`, `note-layout-mixin-region-changed`, `make-pane-arglist`, `*default-pane-background*`, `*default-pane-foreground*`, `port-default-pane-background`, `port-default-pane-foreground`
- **S12, drawing machinery:** `*all-drawing-options*`, `all-drawing-options-lambda-list`, `non-drawing-option-keywords`, `define-graphics-generic`, `get-drawing-function-description`, `medium-draw-transformed-rectangles*`, `medium-+y-upward-p`, `+highlighting-line-style+`
- **S13, fonts:** `*null-text-style*`, `*standard-character-set*`, `standardize-text-style`, `standardize-text-style-1`, `text-style-index`, `text-style-mapping*`, `define-display-device`, `port-default-text-style`, `port-undefined-text-style`, `port-glyph-for-character`, `stream-scan-character-for-writing`, `stream-scan-string-for-writing`, `stream-scan-string-for-writing-1`, `compute-text-x-adjustment`, `compute-text-y-adjustment`
- **S14, gestures inside the port:** `*modifier-keys*`, `*pointer-buttons*`, `modifier-keysym`, `parse-gesture-spec`, `port-canonical-gesture-specs`, `port-canonicalize-gesture-spec`, `port-invalidate-gesture-specs`
- **S15, pixmap classes:** `pixmap`, `pixmap-sheet`, `pixmap-stream`, `basic-pixmap-medium`, `make-pixmap-medium`, `port-allocate-pixmap`, `port-deallocate-pixmap`
- **S16, mirrors:** `mirror->sheet`, `mirror-edges*`, `mirror-inside-edges*`, `mirror-inside-region*`, `mirror-native-edges*`, `mirror-region`, `mirror-region*`, `mirror-region-updated`, `mirror-visible-p`, `set-mirror-edges*`, `set-mirror-region*`, `set-sheet-mirror-edges*`, `sheet-actual-native-edges*`, `sheet-cached-device-region`, `sheet-cached-device-transformation`, `sheet-top-level-mirror`, `sheet-shell`, `frame-shell`, `update-mirror-region`, `update-mirror-region-1`, `update-mirror-transformation`, `update-mirror-transformation-1`, `update-region`, `port-mirror->sheet-table`, `note-sheet-tree-grafted`
- **S17, port and frame manager:** `distribute-event-1`, `frame-input-buffer`, `frame-manager-matches-options-p`, `frame-manager-note-pretty-name-changed`, `frame-wrapper`, `update-frame-settings`, `port-dispatch-override`, `port-display`, `port-draw-cursor`, `port-event-loop`, `port-event-wait`, `port-graft-class`, `port-input-focus-selection`, `port-invoke-with-pointer-grabbed`, `port-move-frame`, `port-note-cursor-change`, `port-note-frame-adopted`, `port-pointer-position`, `port-process`, `port-set-pointer-position`, `port-set-sheet-grabbed-pointer-cursor`, `port-set-sheet-pointer-cursor`, `port-terminated`, `port-trace-thing`, `sheet-grabbed-pointer-cursor`
- **F6, protocol macros of CLIM-UTILS:** `(setf compile-time-property)`, `(setf find-protocol)`, `(setf find-role)`, `(setf operation-extra-args)`, `(setf operation-name)`, `(setf operation-required-args)`, `(setf operation-specs)`, `(setf protocol-name)`, `(setf protocol-operations)`, `(setf protocol-roles)`, `(setf role-slots)`
- **C5, Japanese input servers:** `*default-kanji-server-path*`, `basic-kanji-server`, `find-kanji-server`, `jie-begin-kanji-conversion`, `jie-end-kanji-conversion`, `jie-get-kanji`, `kanji-server`, `kanji-server-p`, `kanji-server-path`, `kanji-server-type`, `map-over-kanji-servers`
- **C6, Genera itself:** `*x11-bitmap-search-path*`, `define-genera-application`, `add-watcher`, `reset-watcher`, `stream-pointers`, `window-label`, `primitive-sheet-output-mixin`, `realize-graft`
