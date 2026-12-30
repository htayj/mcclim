# Divergences that the mechanical ledger does not show

Written by `Tools/parity/divergences.py`; do not edit. The ledger
(`../mechanical/`) compares the fork and Franz CLIM 2 with the specification. It
does not compare them with CLIM 72.0 on Genera. This file does, symbol by symbol.

Only names and argument lists are compared. An argument list says what a call may
contain, not what it does. The groups of behaviour differences the tests accept are in
`Tests/parity/genera/known-gaps.lisp`. The reading of these lists is in
`../../reports/cart-franz.md`.

*Franz* tells how Franz CLIM 2 stands to the Genera symbol. "takes the Genera calls"
means that its argument list allows every call the Genera list allows. "absent"
means that Franz does not export the name; for a setf function, that none was found.

## On purpose

These were measured on Genera or read in the source of Franz, and decided otherwise here. The
notes for applications are in `../../reports/missing-names.md`.

- **Points and boxes do not change in place.** `(setf point-x)`, `(setf rectangle-min-x)`,
  `(setf bounding-rectangle*)` and the like are left out. On Genera a line made from a point that
  is moved keeps its old box, and a setter on the region of a sheet changes the sheet without a
  notification.
- **A setter of a shown pane shows.** `(setf gadget-label)`, `(setf pane-foreground)`,
  `(setf pane-text-style)`, `(setf stream-output-history)`, `(setf silica:gadget-editable-p)`,
  `(setf silica:pane-contents)` and `(setf window-label)` paint the pane, and it gets the space it
  needs within the window. Genera only stores the value. For `(setf silica:pane-contents)` and the
  scroll bars of a scroller only the source of Franz was read, which stores too. On Genera
  `window-label` is always NIL and its setter changes nothing; here it shows the label of a pane made
  with `:label` or the title of a window, and does nothing for a pane that has neither.
- **A medium that a program keeps does not see every option of its stream.** In Franz a stream has one
  medium for all processes, that of the window. Here `sheet-medium` of a stream that records returns
  one for each process, and a body with a medium of its own (`:record t` or `:record nil`,
  `with-new-output-record`, a cell, a clipping region) does not change the one from outside. What is
  drawn on it goes to the window with its own options, as in Franz. Only the source of Franz was read.
- **`(setf frame-state)` does it.** It calls `enable-frame`, `disable-frame`, `shrink-frame` or
  `disown-frame`. In the source of Franz it changes a slot, and the window stays as it was.
- **`(setf sheet-pointer-cursor)` of a sheet in no window keeps the cursor.** Genera signals an
  error: it has no method for a port that is `nil`.
- **`(setf viewport-viewport-region)` scrolls** to the upper left corner of the region. The size of the
  viewport comes from the layout, so that of the region does not count.
- **`invoke-with-text-style` has the order of the specification,** `(medium continuation style)`.
  Genera has `(medium style continuation original-stream)`, and Franz takes that order too. One
  function that takes both would have to guess from the types, and every method on it would need the
  fourth argument. Programs use `with-text-style`, which is the same everywhere. A method that a
  program brings from Genera or Franz needs its arguments in the other order, without the fourth.
- **Setters that would do harm are left out,** as are those that belong to the inside of Genera.
  A setter does harm if it changes something shown without showing it, or an object that others share.

  | Left out: `setf` of | Reason | Use |
  | --- | --- | --- |
  | `point-x`, `point-y`, `rectangle-min-x`, `rectangle-min-y`, `rectangle-max-x`, `rectangle-max-y` | shared: regions and sheets keep points and boxes, see above | a new point or box |
  | `space-requirement-width`, `space-requirement-height` | shared: panes keep the requirement they computed, and constants are among them | `change-space-requirements`, `make-space-requirement` |
  | `frame-top-level-sheet` | the old window would stay open without a frame | `adopt-frame`, `disown-frame` |
  | `port`, also with `:graft` | the sheet would have no mirror and no medium there | `sheet-adopt-child` |
  | `sheet-medium`, `medium-sheet` | sheet and medium would disagree on what is drawn where | `with-sheet-medium`, `engraft-medium` |
  | `sheet-event-queue` | shared by the panes of a frame; events in the old one would be lost | the option `:input-buffer` |
  | `sheet-device-transformation`, `sheet-native-transformation` | computed; the next change of the sheet would undo it, and nothing shows until then | `(setf sheet-transformation)` |
  | `medium-merged-text-style` | computed from the two styles; the next change of one would undo it | `(setf medium-text-style)` |
  | `output-record-contents-ok` | computed; the fork keeps no such mark | `:cache-value` of `updating-output` |
  | `output-record-unique-id` | shared: the parent finds the record by its old id | `:unique-id` of `updating-output` |
  | `stream-text-output-record` | the open line would be lost from the history | `stream-close-text-output-record` |
  | `stream-rescanning-p` | the input editor would read its buffer twice or not at all | `queue-rescan`, `immediate-rescan` |
  | `port-alive-p` | says whether the connection is there, which a setter does not change | `destroy-port` |
  | `port-modifier-state`, `pointer-button-state` | say what the user holds down; the next event would undo it | nothing |
  | `stream-pointers` | the reader fails on Genera; a port has one pointer | `stream-primary-pointer` |
  | `frame-shell`, `medium-+y-upward-p`, `sheet-cached-device-region`, `sheet-cached-device-transformation`, `scroller-pane-gadget-supplies-scrolling-p`, `port-dispatch-override` | inside of Genera | nothing |
  | `port-default-text-style`, `port-undefined-text-style`, `port-grabbing-sheet`, `port-input-focus-selection`, `port-process` | for the port, not for programs | `with-pointer-grabbed`, `stream-set-input-focus` |

- **Rows and cells start with a local cursor.** With a table at 50,30, `stream-cursor-position`
  starts at 50,30 in the table body here and on Genera. In the row and cell bodies it starts at
  0,0 here, also for a table inside a cell. On Genera it stays at 50,30 even in the second row,
  the second column and the nested table. The probe reads 58,30 after a single `a`, 98,44 after
  two rows of two cells and 74,44 after the inner table, 90,44 after the outer one on Genera.
  The difference affects layout. With `a` and a rectangle from 0,0 to 10,10 in one cell, in
  either order, Genera puts the rectangle at 50,30 and the letter at 100,60. The cell measures
  58 by 42. Here both start at the corner of the cell. Moving the table should not put empty
  space between the text and the rectangle or change the size of the cell.
  See `table-bodies.lisp` and `mixed-cells.lisp` in `Tests/properties/formatting/genera/`.
- **A word of two text sizes stays whole in `filling-output`.** Genera breaks it where the size
  changes. Franz keeps it whole too. See `mixed-sizes.lisp` in
  `Tests/properties/formatting/genera/`.
- **Text runs toward its target.** Genera takes `:towards-x` and `:towards-y` and draws the text level
  all the same. Here `:toward-x` and `:toward-y` are followed, as the specification says and Franz
  does: a program that gives a target wants it. Without a target text is level in all coordinates, as
  on Genera. See `text-direction.lisp` in `Tests/properties/render/genera/`.
  Open: a record of text that `write-string` or `format` has written still turns its letters when it is
  replayed in turned coordinates, while text of `draw-text` without a target is level there. How such
  text runs in Franz has to be read first.
- **A word wider than the line does not end the line in `filling-output`.** On Genera the cursor is
  at the start of the next line behind such a word, so what follows the body begins there. Here it
  stays behind the word, as in the source of Franz. Do: call `fresh-line` after the body if what
  follows shall begin on a new line. See `filled-tabs.lisp` in `Tests/properties/render/genera/`.
- **`command-callback` waits** until the frame reads its next command. In Franz the gadget beeps
  when the frame is busy.
- **`display-invalid-queries` shows a line in the dialog by default,** above the buttons, with the first
  field that is wrong, and that field gets the keyboard. Franz shows a window that lists all of them.
- **A field of a dialog without `:default` must be filled** before the dialog can end. In Franz it can
  stay empty, and its value is `nil`. With `:default nil` it can stay empty in both. That is from the
  source of Franz. Genera was not asked, as that needs an open dialog. See
  `ledger.accepting-values.nothing-in-a-field`.
- **Wrong text in a field of a dialog is handled as in an input line,** also in a text field: the text is
  read when the user leaves or finishes the field, it stays there in case it is not of the type, and the
  prompt turns red. The reason is shown when the user wants to end the dialog. In Franz a dialog pane
  shows it at once, and `accepting-values` at the end. Neither keeps the user in the field.
- **A text field in a dialog is made for `text-field-view` only,** or for a string. In Franz the usual view
  of a dialog also gives one to numbers, pathnames and sequences, which have an input line here.
- **A closed window gives up the keyboard and the pointer.** On Genera the port keeps the sheet
  that had them, and with it the frame. A pane that is taken out of an open window keeps them, as
  on Genera.
- **A window of `open-window-stream` takes the keyboard.** On Genera it does not. Its text cursor is
  as on Genera, `:off` unless `:initial-cursor-visibility` says otherwise, but the cursor of a stream
  is never drawn, also when it is `:on`; only those of input lines and text fields are. Measured with
  `Tests/properties/robust/genera/window-cursor.lisp`.
- **Copies follow the transformation and the clipping region.** On Genera `copy-area` takes its
  positions as they are and copies outside of the clipping region too, and so does the source of Franz
  on X. The specification says for all four copying functions that the positions are transformed. It
  does not mention the clipping region, which holds here for copies as for other output. Measured with
  `Tests/properties/robust/genera/copies.lisp`.
- **A kept body runs again if its first line starts at another column.** On Genera a body of
  `updating-output` with the same `:cache-value` does not run again here; it moves as a whole. Behind text
  that grew by 40, its first line goes from x 28 to 68, and its second from the margin at x 0 to 40.
  A new display has the second line at the margin, and here a redisplay gives the picture of a new
  display. So a body with a line break runs once more in this case.
  Measured with `Tests/properties/formatting/genera/moved-lines.lisp`.
- **Text behind something larger in a presentation stays on the baseline of the line when it is
  replayed.** Drawn live, CLIM 72.0 puts a small letter behind very large ones on their baseline, with and
  without a presentation around the large ones, and so does the fork. A replay of the plain line shows all
  of it on one baseline. But a replay of the line with the presentation puts each text record on a baseline
  of its own there, and the small letter moves up by 6. Here a replay shows what was drawn.
  Measured from the pixels, with `Tests/properties/formatting/genera/baselines.lisp`.
- **A size on a box counts.** `(vertically (:height 300) ...)` and the like give the box that size,
  as the specification gives every pane these options. Genera ignores a size, a minimum and a
  maximum on a box; the box asks what its contents ask. Measured with
  `Tests/properties/layout/genera/small-window-more.lisp`.
- **A gadget with a `:width` or `:height` alone has that size and no other.** On Genera the size is
  only the preferred one and the gadget keeps its own least and greatest size, so a push button
  with `:width 300` asks for 300 between 57 and 57. Stream panes follow Genera: the size is also
  the least, and the pane may grow. Measured with the same probe.
- **A slider without `:value` starts within its range:** at 0, or at the end that is nearer to 0. On
  Genera it is 0 also with a range from 50 to 60. Measured on a frame that was made and not enabled.
- **A text style can have any face.** On Genera `make-text-style` signals an error for a face that it
  does not know. Here the port decides, because fonts have faces of their own, named by strings. A port
  without a font for the face signals an error, or warns and takes another font. Measured with the
  faces of the fixed family.
- **A graft makes pixmaps.** `with-output-to-pixmap` takes any sheet in the specification, and Franz
  uses it with a graft. On Genera a graft has no medium, and this is an error.
- **A `:min-width` or `:min-height` of a stream pane with scroll bars holds for the box around
  it.** On Genera only the scroller's own minimum counts there, and a minimum that the program
  gives has no effect. Measured with the same probe.
- **An argument of a command read from a string takes its default,** as in a typed line, if only its
  delimiter or nothing stands there. On Genera `accept-from-string` of a command signals a parse
  error for every such argument, though it takes the default of a type that is read alone. Franz takes
  it at a delimiter too. An argument without a default is an error everywhere.
- **`accept-from-string` of a `string` with a default gives the default for no input.** On Genera it
  is the empty string. Both measured with `Tests/properties/commands/genera/12-defaults.lisp`.
- **A pathname with a delimiter in it is presented in quotation marks if `:acceptably` is true,** as
  the specification says for `write-token` and as in Franz, so that it can be read again. On Genera
  it has no marks when nothing is a delimiter, as here; with a delimiter it was not measured.
  Measured with `Tests/properties/commands/genera/13-quoted-words.lisp`.
- **A quotation mark in a presented word is written twice** if the word stands in quotation marks:
  in strings, pathnames and choices with `:acceptably`. `read-token` and `complete-input` read two
  between quotation marks as one, so `accept` returns what was presented. The specification has no
  way to write one there. On Genera `present` of a string writes a backslash before a quotation mark
  or a backslash, and `accept` keeps it, so the string changes.
- **In a string, a choice that begins a longer one can stand before another argument.** With `red`
  and `red wine`, `red 3` gives `red` and 3 here. On Genera it is an error, though `red` alone is
  accepted. A text that fits several choices is an error; on Genera nothing came back when it was
  the whole string. The returned position is the end of the text that was read. Measured with
  `Tests/properties/commands/genera/14-choices-with-blanks.lisp`.
- **An expression reads its own blanks as the last argument of a command in a string.** With an
  argument of type `expression`, `(a b)` gives that list, as in a typed line. On Genera it is an error.
  A rest that nothing reads is an error behind every command, as there. Measured with
  `Tests/properties/commands/genera/15-unread-rest.lisp`.
- **A blank does not finish a choice in a typed line while a longer one begins with it.** With `red`
  and `red wine` both can be typed, and the string gives what the line gives. How Genera reads this
  typed line was not measured.

## As on Genera, unlike the specification and Franz

- **`:all-new` of `updating-output` holds for its own body only.** A body inside it is kept if its
  `:cache-value` is the same. The specification says that all of the output is new, and in the
  source of Franz the bodies inside run. To have them run, give them a new `:cache-value`.
  Measured with `Tests/properties/redisplay/genera/when-bodies-run.lisp`.
- **An edge of a filled shape on the center of a pixel goes to the next pixel,** on all four sides:
  from 0.5 to 8.5 are pixels 1 to 8. The specification has the center inside if the shape is to the
  right of it or below it, which gives 0 to 7. Clipping regions, cleared areas and the origin of a
  text follow the same rule. Measured with `Tests/properties/render/genera/half-edges.lisp`.


## A. Calls of Genera that the fork rejects (1)

The column *Spec* is the status the ledger gives the fork against the specification.

| Name | Spec | What the fork does not take | Franz | Genera | Fork |
| --- | --- | --- | --- | --- | --- |
| `invoke-with-text-style` | conforms | accepts at most 3 positional arguments, Genera 4 | takes the Genera calls | `(medium style continuation original-stream)` | `(medium cont text-style)` |

## B. Names of `CLIM` and `CLIM-SYS` that the fork does not export (7)

*Ledger* says whether the ledger lists the name among the Franz extensions.

| Name | Spec | Ledger | Franz | Genera |
| --- | --- | --- | --- | --- |
| `*x11-bitmap-search-path*` | no | not listed | absent |  |
| `add-watcher` | no | Franz extension | exported, nothing defined | `(port watcher)` |
| `define-genera-application` | no | not listed | absent | `(frame-name &body keys &key pretty-name select-key left top right bottom (width +fill+ width-p) (height +fill+ height-p) &allow-other-keys)` |
| `primitive-sheet-output-mixin` | no | Franz extension | defined |  |
| `realize-graft` | no | Franz extension | takes the Genera calls | `(port graft)` |
| `reset-watcher` | no | Franz extension | exported, nothing defined | `(watcher how)` |
| `stream-pointers` | no | Franz extension | takes the Genera calls | `(stream)` |

## C. Names of `CLIM-SILICA` that the fork does not export (170)

The package `CLIM-SILICA` of the fork has what programs use; most of these are internals of the Genera port. `../../reports/missing-names.md` says for each group why it is left out.

| Name | Spec | Franz | Genera |
| --- | --- | --- | --- |
| `*all-drawing-options*` | no | defined |  |
| `*default-pane-background*` | no | defined |  |
| `*default-pane-foreground*` | no | defined |  |
| `*modifier-keys*` | no | defined |  |
| `*null-text-style*` | no | defined |  |
| `*pointer-buttons*` | no | defined |  |
| `*ports*` | no | defined |  |
| `*standard-character-set*` | no | defined |  |
| `+highlighting-line-style+` | no | defined |  |
| `activate-gadget-event` | no | defined |  |
| `all-drawing-options-lambda-list` | no | takes the Genera calls | `(drawing-options)` |
| `allocate-event` | no | takes the Genera calls | `(event-class &rest initargs)` |
| `basic-pixmap-medium` | no | defined |  |
| `change-scroll-bar-values` | no | takes the Genera calls | `(scroll-bar &key)` |
| `change-space-requirements-to-default` | no | takes the Genera calls | `(pane)` |
| `change-space-requirements-to` | no | takes the Genera calls | `(pane space-requirement)` |
| `choose-from-pull-down-menu` | no | takes the Genera calls | `(menu &optional button &key cascade-p)` |
| `clear-space-requirement-cache` | no | takes the Genera calls | `(pane)` |
| `clear-space-requirement-caches-in-tree` | no | takes the Genera calls | `(sheet)` |
| `clear-space-requirement-caching-in-ancestors` | no | takes the Genera calls | `(menu)` |
| `client-overridability-mixin` | no | defined |  |
| `compute-gadget-label-size` | no | takes the Genera calls | `(pane)` |
| `compute-list-pane-selected-items` | no | takes the Genera calls | `(sheet value)` |
| `compute-menu-bar-pane` | no | takes the Genera calls | `(frame command-table)` |
| `compute-symmetric-value` | no | takes the Genera calls | `(min1 max1 value1 min2 max2)` |
| `compute-text-x-adjustment` | no | takes the Genera calls | `(align-x stream string text-style &optional start end)` |
| `compute-text-y-adjustment` | no | takes the Genera calls | `(align-y descent ascent height)` |
| `copy-event` | no | takes the Genera calls | `(event)` |
| `deallocate-event` | no | takes the Genera calls | `(event)` |
| `default-space-requirements` | no | takes the Genera calls | `(pane &key)` |
| `define-display-device` | no | takes the Genera calls | `(name class &key font-for-undefined-style)` |
| `define-graphics-generic` | no | takes the Genera calls | `(name arguments &rest args &key keywords-to-spread drawing-options optional-positions-to-transform positions-to-transform distances-to-transform position-sequences-to-transform medium-method-body)` |
| `define-text-style-mappings-1` | no | takes the Genera calls | `(port character-set specs)` |
| `define-text-style-mappings` | no | takes the Genera calls | `(port character-set &body specs)` |
| `distribute-event-1` | no | takes the Genera calls | `(port event)` |
| `drag-gadget-event` | no | defined |  |
| `draw-gadget-label` | no | takes the Genera calls | `(pane medium x y &key)` |
| `dropshadow-pane` | no | absent |  |
| `fit-region*-in-region*` | no | takes the Genera calls | `(left1 top1 right1 bottom1 left2 top2 right2 bottom2)` |
| `focus-in-gadget-event` | no | defined |  |
| `focus-out-gadget-event` | no | defined |  |
| `foreground-background-and-text-style-mixin` | no | absent |  |
| `frame-input-buffer` | no | takes the Genera calls | `(standard-application-frame)` |
| `frame-manager-matches-options-p` | no | takes the Genera calls | `(framem port &key)` |
| `frame-manager-note-pretty-name-changed` | no | takes the Genera calls | `(framem frame)` |
| `frame-shell` | no | takes the Genera calls | `(standard-application-frame)` |
| `frame-wrapper` | no | takes the Genera calls | `(framem frame pane)` |
| `gadget-event` | no | defined |  |
| `gadget-supplied-scrolling` | no | takes the Genera calls | `(frame-manager frame contents &rest #:ignore-93)` |
| `generic-label-pane` | no | defined |  |
| `generic-scroller-pane` | no | defined |  |
| `get-drawing-function-description` | no | takes the Genera calls | `(name)` |
| `graft-mm-height` | no | takes the Genera calls | `(standard-graft)` |
| `graft-mm-width` | no | takes the Genera calls | `(standard-graft)` |
| `graft-pixel-height` | no | takes the Genera calls | `(standard-graft)` |
| `graft-pixel-width` | no | takes the Genera calls | `(standard-graft)` |
| `inhibit-updating-scroll-bars` | no | differs: requires 1 arguments, Genera 0 | `(&body body)` |
| `initialize-pull-down-menu` | no | takes the Genera calls | `(menu &body buttons)` |
| `invoke-with-menu-as-popup` | no | takes the Genera calls | `(framem window continuation)` |
| `invoke-with-mouse-grabbed-in-window` | no | takes the Genera calls | `(framem window continuation &key)` |
| `invoke-with-pointer-grabbed` | no | takes the Genera calls | `(sheet continuation &rest options)` |
| `invoke-with-sheet-medium` | no | takes the Genera calls | `(sheet continuation)` |
| `layout-mixin` | no | defined |  |
| `make-pane-arglist` | no | takes the Genera calls | `(framem type &rest options)` |
| `make-pane-class` | no | takes the Genera calls | `(framem class &rest options)` |
| `make-pixmap-medium` | no | takes the Genera calls | `(port sheet &key width height)` |
| `make-pull-down-menu` | no | takes the Genera calls | `(&key port)` |
| `map-endpoint-sequence` | no | takes the Genera calls | `(function positions)` |
| `map-position-sequence` | no | takes the Genera calls | `(function positions)` |
| `medium-+y-upward-p` | no | takes the Genera calls | `(stream)` |
| `medium-draw-transformed-rectangles*` | no | takes the Genera calls | `(medium position-seq filled)` |
| `medium-text-bounding-box` | no | takes the Genera calls | `(sheet string x y start end align-x align-y text-style towards-x towards-y transform-glyphs transformation)` |
| `menu-bar-button` | no | defined |  |
| `menu-bar-pane` | no | defined |  |
| `merged-text-style` | no | takes the Genera calls | `(character style)` |
| `mirror->sheet` | no | takes the Genera calls | `(port mirror)` |
| `mirror-edges*` | no | exported, nothing defined | `(port sheet)` |
| `mirror-inside-edges*` | no | takes the Genera calls | `(port sheet)` |
| `mirror-inside-region*` | no | takes the Genera calls | `(port sheet)` |
| `mirror-native-edges*` | no | takes the Genera calls | `(port sheet)` |
| `mirror-region*` | no | takes the Genera calls | `(port sheet)` |
| `mirror-region-updated` | no | takes the Genera calls | `(port sheet)` |
| `mirror-region` | no | takes the Genera calls | `(port sheet)` |
| `mirror-visible-p` | no | takes the Genera calls | `(port sheet)` |
| `modifier-keysym` | no | defined |  |
| `non-drawing-option-keywords` | no | takes the Genera calls | `(arglist)` |
| `note-layout-mixin-region-changed` | no | takes the Genera calls | `(pane &key)` |
| `note-sheet-tree-grafted` | no | takes the Genera calls | `(port sheet)` |
| `parse-gesture-spec` | no | takes the Genera calls | `(gesture-spec)` |
| `pixmap-from-menu-item` | no | differs: accepts at most 4 positional arguments, Genera 5 | `(associated-window menu-item printer presentation-type &optional text-style)` |
| `pixmap-sheet` | no | defined |  |
| `pixmap-stream` | no | defined |  |
| `pixmap` | no | defined |  |
| `popup-menu-sheet` | no | defined |  |
| `port-allocate-pixmap` | no | takes the Genera calls | `(port medium width height)` |
| `port-canonical-gesture-specs` | no | takes the Genera calls | `(basic-port)` |
| `port-canonicalize-gesture-spec` | no | takes the Genera calls | `(port gesture-spec &optional modifier-state)` |
| `port-deallocate-pixmap` | no | takes the Genera calls | `(port pixmap)` |
| `port-default-pane-background` | no | absent | `(port &optional background)` |
| `port-default-pane-foreground` | no | absent | `(port &optional foreground)` |
| `port-default-text-style` | no | absent | `(basic-port)` |
| `port-dispatch-override` | no | absent | `(basic-port)` |
| `port-display` | no | takes the Genera calls | `(genera-port)` |
| `port-draw-cursor` | no | differs: requires 8 arguments, Genera 6 | `(port cursor stream x y on-p &optional focus)` |
| `port-event-loop` | no | takes the Genera calls | `(port)` |
| `port-event-wait` | no | takes the Genera calls | `(port waiter &key (wait-reason *whostate-awaiting-user-input*) timeout)` |
| `port-glyph-for-character` | no | takes the Genera calls | `(port character style &optional our-font)` |
| `port-grabbing-sheet` | no | absent | `(basic-port)` |
| `port-graft-class` | no | takes the Genera calls | `(port)` |
| `port-grafts` | no | takes the Genera calls | `(basic-port)` |
| `port-input-focus-selection` | no | takes the Genera calls | `(basic-port)` |
| `port-invalidate-gesture-specs` | no | takes the Genera calls | `(port)` |
| `port-invoke-with-pointer-grabbed` | no | takes the Genera calls | `(port sheet continuation &key)` |
| `port-mirror->sheet-table` | no | takes the Genera calls | `(basic-port)` |
| `port-move-frame` | no | takes the Genera calls | `(port frame x y)` |
| `port-note-cursor-change` | no | takes the Genera calls | `(port cursor stream type old new)` |
| `port-note-frame-adopted` | no | takes the Genera calls | `(port frame)` |
| `port-pointer-position` | no | absent | `(port pointer)` |
| `port-process` | no | takes the Genera calls | `(basic-port)` |
| `port-set-pointer-position` | no | takes the Genera calls | `(port pointer x y)` |
| `port-set-sheet-grabbed-pointer-cursor` | no | takes the Genera calls | `(port sheet cursor)` |
| `port-set-sheet-pointer-cursor` | no | takes the Genera calls | `(port sheet cursor)` |
| `port-terminated` | no | takes the Genera calls | `(port condition)` |
| `port-trace-thing` | no | takes the Genera calls | `(basic-port)` |
| `port-undefined-text-style` | no | takes the Genera calls | `(basic-port)` |
| `process-event-locally` | no | takes the Genera calls | `(sheet event)` |
| `pull-down-menu-button` | no | defined |  |
| `pull-down-menu-frame` | no | defined |  |
| `pull-down-menu` | no | defined |  |
| `repaint-affected-command-buttons` | no | absent | `(frame command-name enable)` |
| `scroll-bar-shaft-pane` | no | defined |  |
| `scroll-bar-target-pane` | no | defined |  |
| `scroll-bar-value-changed-callback` | no | takes the Genera calls | `(sheet client id value size)` |
| `scroller-pane-gadget-supplies-scrolling-p` | no | takes the Genera calls | `(scroller-pane)` |
| `set-mirror-edges*` | no | exported, nothing defined | `(port sheet minx miny maxx maxy)` |
| `set-mirror-region*` | no | exported, nothing defined | `(port sheet minx miny maxx maxy)` |
| `set-sheet-mirror-edges*` | no | takes the Genera calls | `(port sheet left top right bottom)` |
| `sheet-actual-native-edges*` | no | takes the Genera calls | `(sheet)` |
| `sheet-cached-device-region` | no | takes the Genera calls | `(sheet-transformation-mixin)` |
| `sheet-cached-device-transformation` | no | takes the Genera calls | `(sheet-transformation-mixin)` |
| `sheet-shell` | no | takes the Genera calls | `(sheet)` |
| `sheet-top-level-mirror` | no | takes the Genera calls | `(sheet)` |
| `space-requirement-cache-mixin` | no | defined |  |
| `space-requirement-mixin` | no | defined |  |
| `standardize-text-style-1` | no | takes the Genera calls | `(port style character-set size-alist)` |
| `standardize-text-style` | no | takes the Genera calls | `(port style &optional character-set)` |
| `stream-scan-character-for-writing` | no | takes the Genera calls | `(stream medium character style cursor-x max-x)` |
| `stream-scan-string-for-writing-1` | no | exported, nothing defined | `(stream medium string start end style cursor-x max-x &optional glyph-buffer)` |
| `stream-scan-string-for-writing` | no | takes the Genera calls | `(stream medium string start end style cursor-x max-x &optional glyph-buffer)` |
| `text-style-index` | no | takes the Genera calls | `(text-style)` |
| `text-style-mapping*` | no | takes the Genera calls | `(port style &optional character-set window)` |
| `transform-distances` | no | takes the Genera calls | `(transform &body distances)` |
| `transform-position-sequence` | no | takes the Genera calls | `(transform positions &optional copy-p)` |
| `transform-positions` | no | takes the Genera calls | `(transform &body positions)` |
| `update-frame-settings` | no | takes the Genera calls | `(framem frame)` |
| `update-mirror-region-1` | no | takes the Genera calls | `(port sheet parent)` |
| `update-mirror-region` | no | takes the Genera calls | `(port sheet)` |
| `update-mirror-transformation-1` | no | takes the Genera calls | `(port sheet parent)` |
| `update-mirror-transformation` | no | takes the Genera calls | `(port sheet)` |
| `update-region` | no | takes the Genera calls | `(sheet nleft ntop nright nbottom &key no-repaint)` |
| `update-scroll-bar-value` | no | takes the Genera calls | `(pane scroll-bar coord min max)` |
| `update-scroll-bars` | no | takes the Genera calls | `(viewport)` |
| `update-slider-value` | no | takes the Genera calls | `(pane coord min max)` |
| `value-changed-gadget-event` | no | defined |  |
| `viewport-region-changed` | no | takes the Genera calls | `(pane viewport)` |
| `window-shift-visible-region` | no | takes the Genera calls | `(window old-left old-top old-right old-bottom new-left new-top new-right new-bottom)` |
| `with-medium-clipping-region` | no | takes the Genera calls | `((medium region) &body body)` |
| `with-menu-as-popup` | no | takes the Genera calls | `((menu) &body body)` |
| `with-mouse-grabbed-in-window` | no | takes the Genera calls | `((window &rest options) &body body)` |
| `wrapping-space-mixin` | no | defined |  |

## D. Setf functions of Genera that were not found in the fork (34)

Found by a scan of the source text, not in a loaded image.

| Name | Accessor in the fork | Franz |
| --- | --- | --- |
| `(setf frame-shell)` | absent | takes the Genera calls |
| `(setf frame-top-level-sheet)` | exported | takes the Genera calls |
| `(setf medium-+y-upward-p)` | absent | takes the Genera calls |
| `(setf medium-merged-text-style)` | exported | takes the Genera calls |
| `(setf medium-sheet)` | exported | takes the Genera calls |
| `(setf output-record-contents-ok)` | exported | takes the Genera calls |
| `(setf output-record-unique-id)` | exported | takes the Genera calls |
| `(setf point-x)` | exported | takes the Genera calls |
| `(setf point-y)` | exported | takes the Genera calls |
| `(setf pointer-button-state)` | exported | takes the Genera calls |
| `(setf port-alive-p)` | exported | absent |
| `(setf port-default-text-style)` | absent | absent |
| `(setf port-dispatch-override)` | absent | absent |
| `(setf port-grabbing-sheet)` | absent | absent |
| `(setf port-input-focus-selection)` | absent | takes the Genera calls |
| `(setf port-modifier-state)` | exported | takes the Genera calls |
| `(setf port-process)` | absent | takes the Genera calls |
| `(setf port-undefined-text-style)` | absent | takes the Genera calls |
| `(setf rectangle-max-x)` | exported | takes the Genera calls |
| `(setf rectangle-max-y)` | exported | takes the Genera calls |
| `(setf rectangle-min-x)` | exported | takes the Genera calls |
| `(setf rectangle-min-y)` | exported | takes the Genera calls |
| `(setf scroller-pane-gadget-supplies-scrolling-p)` | absent | takes the Genera calls |
| `(setf sheet-cached-device-region)` | absent | takes the Genera calls |
| `(setf sheet-cached-device-transformation)` | absent | takes the Genera calls |
| `(setf sheet-device-transformation)` | exported | takes the Genera calls |
| `(setf sheet-event-queue)` | exported | takes the Genera calls |
| `(setf sheet-medium)` | exported | takes the Genera calls |
| `(setf sheet-native-transformation)` | exported | takes the Genera calls |
| `(setf space-requirement-height)` | exported | takes the Genera calls |
| `(setf space-requirement-width)` | exported | takes the Genera calls |
| `(setf stream-pointers)` | absent | absent |
| `(setf stream-rescanning-p)` | exported | takes the Genera calls |
| `(setf stream-text-output-record)` | exported | takes the Genera calls |

## E. Exported by the fork with nothing defined, defined on Genera (0)

The ledger counts these among the exports without a definition and does not say that Genera defines them.

| Name | Franz | Genera |
| --- | --- | --- |

## F. Names outside the specification where the fork and Franz differ (6)

Exported by both and defined in both. Where only Franz rejects something, the fork takes every call of Franz.

| Name | Difference | Franz | Fork |
| --- | --- | --- | --- |
| `(setf port)` | the fork rejects: keywords not accepted: graft | `(port sheet &key graft)` | `(value object)` |
| `accept-values-pane-displayer` | Franz rejects: rejects other keywords | `(frame pane &key displayer resynchronize-every-pass check-overlapping view align-prompts max-height max-width)` | `(frame stream &key displayer resynchronize-every-pass align-prompts &allow-other-keys)` |
| `draw-pixmap*` | Franz rejects: rejects other keywords; keywords not accepted: copy-hs copy-ws from-x from-y | `(medium pixmap x y &rest rest &key ink clipping-region transformation function)` | `(sheet pixmap x y &rest rest &key function from-x from-y copy-ws copy-hs &allow-other-keys)` |
| `format-graph-from-root` | Franz rejects: rejects other keywords | `(root-object object-printer inferior-producer &rest rest &key stream orientation center-nodes cutoff-depth merge-duplicates graph-type key test arc-drawer arc-drawing-options generation-separation within-generation-separation maximize-generations store-objects move-cursor)` | `(root-object object-printer inferior-producer &rest rest &key key test &allow-other-keys)` |
| `pointer-input-rectangle*` | Franz rejects: keywords not accepted: draw-on-exit | `(&key left top right bottom stream pointer multiple-window finish-on-release)` | `(&key stream pointer multiple-window left top right bottom finish-on-release draw-on-exit)` |
| `pointer-place-rubber-band-line*` | Franz rejects: keywords not accepted: draw-on-exit finish-on-release | `(&key start-x start-y stream pointer multiple-window)` | `(&key stream pointer multiple-window start-x start-y finish-on-release draw-on-exit)` |

## G. Names of the specification that Genera exports with nothing defined (45)

Not a gap of the fork. Genera gives no behaviour to compare with, so the specification and Franz decide.

| Name | Franz |
| --- | --- |
| `adjust-item-list-cells` | exported, nothing defined |
| `bursting-input-queuer` | exported, nothing defined |
| `cell-align-x` | exported, nothing defined |
| `cell-align-y` | exported, nothing defined |
| `device-clipping-region` | exported, nothing defined |
| `device-transformation` | exported, nothing defined |
| `dispatch-crossing-event` | exported, nothing defined |
| `dispatch-device-event` | exported, nothing defined |
| `display-medium` | exported, nothing defined |
| `distribute-device-event` | exported, nothing defined |
| `enter-region` | exported, nothing defined |
| `exit-region` | exported, nothing defined |
| `extended-input-stream` | exported, nothing defined |
| `extended-output-stream` | exported, nothing defined |
| `find-pane-for-frame` | exported, nothing defined |
| `gadget-label-align-x` | exported, nothing defined |
| `gadget-label-align-y` | exported, nothing defined |
| `grid-pane` | exported, nothing defined |
| `hrack-pane` | exported, nothing defined |
| `invoke-with-output-to-output-record` | exported, nothing defined |
| `invoking-input-contract` | exported, nothing defined |
| `make-device-font-text-style` | defined |
| `menu-item-options` | exported, nothing defined |
| `output-record-hit-detection-rectangle*` | exported, nothing defined |
| `pointer-button-hold-event` | exported, nothing defined |
| `poll-pointer` | exported, nothing defined |
| `presentation-modifier` | exported, nothing defined |
| `queue-input` | exported, nothing defined |
| `restraining-pane` | exported, nothing defined |
| `restraining` | exported, nothing defined |
| `sheet-allocated-region` | exported, nothing defined |
| `sheet-grafted-p` | exported, nothing defined |
| `shrink-frame` | defined |
| `standard-event-distributor` | exported, nothing defined |
| `standard-extended-input-stream` | exported, nothing defined |
| `standard-extended-output-stream` | exported, nothing defined |
| `standard-graph-output-record` | exported, nothing defined |
| `standard-input-contract` | exported, nothing defined |
| `standard-input-stream` | exported, nothing defined |
| `standard-output-recording-stream` | exported, nothing defined |
| `standard-output-stream` | exported, nothing defined |
| `toggle-button-indicator-type` | exported, nothing defined |
| `vrack-pane` | exported, nothing defined |
| `with-output-buffered` | exported, nothing defined |
| `with-output-protection` | exported, nothing defined |
