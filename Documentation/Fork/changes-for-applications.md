# Changes for applications

This guide describes what changes when you port an application from upstream McCLIM (at `c6dc3cef`)
to this fork.

- **Part 1** lists changes that can break a working program. Read this part first.
- **Part 2** lists visible behavior changes that rarely require code changes.
- **Part 3** lists new functions and options.

Labels in parentheses show which source a change follows: **G** for CLIM 2 on Genera, **S** for the
CLIM 2 specification, **F** for Franz CLIM 2, and **own** for a choice specific to this fork. When
sources disagree, Genera takes precedence. Entries without a label fix bugs.

This fork is developed and tested on SBCL only, using the CLX and SDL2 backends. PDF, PostScript,
SVG, and raster images are output-only backends.

# Part 1: what can break a program

## Loading and compiling

- **CLX no longer loads `mcclim-bidi:directions`.**
  The CLX backend never used it and no longer pulls it in. Do: Add `mcclim-bidi` to your ASDF
  dependencies if your program calls it, and declare `cl-unicode` or `cl-ppcre` if your program uses
  them directly.
- **`CLIM` exports about 200 additional symbols.** (G, F)
  - Before: A package that used `CLIM` could define its own `viewport`, `palette`, `activity`,
    `windowp`, `draw-triangle`, `menu-bar`, `present-method`, or `history-length`.
  - Now: Those symbols belong to `CLIM`. Defining them in your package either signals an error or
    overwrites CLIM's definition and can break CLIM. No previously exported symbol was removed.
  - Do: Shadow any conflicting symbol in your `defpackage`, or rename it.
- **`streamp` in `CLIM` and `CLIM-LISP` is no longer `cl:streamp`.** (S)
  Packages that use both `CLIM` and `COMMON-LISP` already had to resolve a few conflicts, such as
  `interactive-stream-p`. Now `streamp` is another conflict. Do: Add `streamp` to your
  `:shadowing-import-from` clause, or use `CLIM-LISP` instead of `COMMON-LISP`.
- **Changed function and macro signatures.**
  The following operators have different parameter lists, macro forms, or return values. Do: Update
  your calls to match the signatures below.

  | Name | Now | Source |
  |---|---|---|
  | `read-bitmap-file` | `(type pathname ...)`, with the type first | S |
  | `climb:with-pointer-grabbed` | `((sheet ...) ...)`, without the port | G |
  | `highlight-presentation` | `(record type stream state)`, with the new `type` argument | G |
  | `with-graft-locked` | `((graft) ...)` | S |
  | `clim-sys:atomic-incf`, `clim-sys:atomic-decf` | macros taking a place; cannot be used with `funcall` | G |
  | `compute-difference-set` | returns five values instead of a list | S |

- **`accepting-values` warns if its stream argument is not a known variable.** (own)
  `accepting-values` takes an existing stream rather than creating a new one; previously, the
  compiler only reported an undefined variable. Do: Pass a variable holding an existing stream, such
  as `*query-io*`, or pass `t`.
- **Custom methods on several generic functions must accept additional arguments.**
  Methods that do not match the updated lambda lists below will fail to load. Do: Update your
  `defmethod` lambda lists to accept the arguments listed below.

  | Method on | Must accept | Source |
  |---|---|---|
  | `note-sheet-region-changed`, `note-sheet-transformation-changed` | `&key &allow-other-keys` | G |
  | `text-style-mapping` and its setter | `&optional character-set window` | G |
  | `menu-choose-from-drawer` | `:leave-menu-visible`, `:menu-type` | G |
  | `note-output-record-child-changed`, `propagate-output-record-changes` | the five lists as optional arguments, with no `:difference-set` | G |
  | `clim-backend:make-frame-manager` | `&key &allow-other-keys`; `:palette` specifies the manager's palette | G, F |

- **Presentation methods now use Genera's names.** (G)
  The internal functions with `%` in their names have been removed. Do: Use
  `define-presentation-method`, or `present-method` and the like.
- **The argument for the type in a presentation method can have any name,** such as
  `(object (ptype my-type) stream view &key)`. (F) Previously, any name other than `type` signaled an
  error.
- **SBCL no longer warns about unknown keywords in calls to CLIM generic functions,** such as
  `(compose-space pane :widht 10)`. (own)
  - Before: SBCL emitted a compile-time warning and signaled an error at run time.
  - Now: Only a run-time `program-error` is signaled. The first window opens sooner because SBCL no
    longer compiles keyword checks for each method combination. Some invalid keywords are not caught
    at all: those passed via `apply`, those passed via `funcall` of a function in a variable, and
    non-constant keywords. Methods with their own keywords still work as before and do not need
    `&allow-other-keys`.
  - Do: To restore all of SBCL's warnings and checks, run
    `(pushnew :mcclim-strict-keywords *features*)` before compiling McCLIM. Recompile both McCLIM
    and your program after changing this feature.

## Redisplay and output records

- **`:cache-test` without `:cache-value` in `updating-output`.** (G, S)
  - Before: The old output could remain forever.
  - Now: The body runs every time.
  - Do: Add a `:cache-value`, or the program draws more than necessary.
- **Mutating a record in place under an unchanged `:cache-value`.** (G, F, S)
  - Before: The next `redisplay` showed the change by accident.
  - Now: It does not.
  - Do: Give the body a new `:cache-value`, report the change with
    `note-output-record-child-changed`, or repaint with `dispatch-repaint`.
- **Redisplay without `:incremental-redisplay` resets the scroll position.** (G, F)
  - Before: A pane whose display function only draws, or writes its text inside tables and borders,
    could stay where the user scrolled it.
  - Now: It scrolls back to the top after each command. A pane that writes lines of text scrolls to
    their end as before, or to the top with `:end-of-page-action :allow`.
  - Do: Pass `:incremental-redisplay t` to preserve the user's scroll position. If the display does
    not change with every command, use `:display-time t` to display it once, or `:display-time nil`
    to leave drawing to your commands. Passing `:end-of-page-action :allow` alone does not preserve
    the scroll position.
- **An `:application` pane without a display function keeps its output.** (G, F)
  - Before: An `:application` pane without a display function was cleared before each command,
    unless it had `:display-time nil`. Its `pane-display-function` was a no-op function.
  - Now: Its output stays, even when `redisplay-frame-pane` is called with `:force-p`. Its
    `pane-display-function` is now `nil`. A pane with a display function, or with an application
    method on `redisplay-frame-pane`, is cleared as before.
  - Do: Call `window-clear` in any command that needs an empty pane.
- **Incremental redisplay keeps the user's scroll position.** (G, F)
  Previously, it scrolled to the end of the text. With `:force-p t`, the pane still resets to the
  end, or to the top with `:end-of-page-action :allow`. Do: Call `scroll-extent` after redisplay if
  newly added lines at the end should be visible.
- **The body of `formatting-table` starts at the table's insertion point.**
  - Before: `stream-cursor-position` returned `0, 0` on entry to the table, row, and cell bodies.
  - Now: If the cursor is at `50, 30` before the table, `stream-cursor-position` returns `50, 30` at
    the start of the table body, while still returning `0, 0` at the start of each `formatting-row`
    and `formatting-cell` body. This also holds with `:move-cursor nil`.
  - Do: Outside the rows, add the entry cursor position to any coordinates you draw at or move the
    cursor to; otherwise drawing at `0, 0` can leave an extra gap before the rows. For example, to
    draw a box at the start of the table:

        (multiple-value-bind (x y) (stream-cursor-position stream)
          (draw-rectangle* stream x y (+ x 5) (+ y 5)))

- **An item list stays in place when a cell changes.**
  Previously, it jumped to the top left of the pane. When the column count is automatic, an item
  list or a table with `:multiple-columns t` now measures available space from its own left edge
  rather than from the current cursor position.
- **Text after a table continues on its last row.** (G, S)
  This applies to `formatting-table`, `formatting-item-list`, and multi-line output inside
  `surrounding-output-with-border`.
  - Before: The cursor remained on the line of the first row. A line break in the same text moved
    past the whole table, whereas one inside `updating-output` or a presentation moved past only one
    row and drew over the table.
  - Now: The cursor sits at the right edge, on a line that ends where the table ends.
  - Do: Nothing is needed if a newline or `fresh-line` follows the table. If your program sets only
    the cursor's x coordinate to start a new line, it now writes over the last row; use `fresh-line`
    instead. To place text beside the first row, put it in its own cell, or use `:move-cursor nil`
    and position the cursor yourself.
- **Text aligns to the line's baseline, even inside a presentation or an `updating-output` body.** (G)
  - Before: Text inside a presentation or an `updating-output` body started its own baseline. After
    something taller on the same line—such as larger text, a border, or a drawing in
    `with-room-for-graphics`—it hung at the top of the line instead of sitting on the baseline as
    plain text did.
  - Now: It sits on the baseline in both cases, so it can appear lower than before. CLIM on Genera
    also draws it there, but moves text after a presentation of larger letters back up on repaint;
    here a repaint changes nothing. Text already on the line also moves down when something taller
    follows it—even if that earlier text lies inside a presentation or a kept `updating-output` body
    and the taller item follows either inside or outside it. This goes beyond CLIM on Genera, where
    such text stays in place.
  - Do: Nothing is needed if your lines use a single text size. Remove any manual cursor adjustment
    you added to compensate for the old placement. To align text to the top of the line, put it in a
    table cell with `:align-y :top`.
- **The `:arc-drawer` of `format-graph-from-roots` receives the two node objects instead of their
  output records.** (G, S, F)
  - Before: `:arc-drawer` received the two node output records, and an `mcclim-dot` drawer could be
    called directly as a function outside a graph.
  - Now: `:arc-drawer` receives the two node objects directly. With `:store-objects nil`, an arc
    redrawn after graph layout receives `nil` for both objects. An `mcclim-dot` drawer still
    receives its records (this holds for methods on `draw-dot-arc`, `draw-dot-edge`, and
    `draw-dot-label`), because it fetches the records itself; calling it directly as a function
    outside a graph now signals an error.
  - Do: Use the arguments directly where you previously called `graph-node-object`. If your drawer
    needs the output records (for example, to inspect a node's edges), call
    `(clim-extensions:graph-arc-nodes)` inside the drawer to retrieve both records. To invoke an
    `mcclim-dot` drawer outside a graph, call `mcclim-dot:draw-dot-arc` with the drawer first and
    the two records.
- **Text after a graph continues on its last line, as after a table.** (G)
  This applies to `format-graph-from-roots` and `format-graph-from-root`.
  - Before: The cursor was placed at the lower-right corner, so text written immediately appeared
    below the graph and `fresh-line` left a blank line.
  - Now: Text continues on the graph's last line, as after a table.
  - Do: Nothing is needed if a newline or `fresh-line` follows the graph. Otherwise, add
    `fresh-line`.
- **`replay` does not record what it draws.** (S, F)
  Output drawn by `replay` is no longer added to the output history. Do: Add the record to the
  history yourself if you used `replay` to copy it.
- **Parent records may miss bounds changed directly on a child record.**
  - Before: The parent found the new size by walking all of its children.
  - Now: If you modify a record's edges directly, its parent may miss the change. Using
    `(setf output-record-position)` and adding or deleting a record still update the parent
    automatically.
  - Do: Call `recompute-extent-for-changed-child` or `tree-recompute-extent` after setting a
    record's edges yourself.
- **Custom record classes with their own `add-output-record` must notify enclosing table cells.** (own)
  A table cell tracks the height of its last line via notifications from `compound-output-record`
  when children are added, deleted, or cleared. If your class stores its own children without being
  a `compound-output-record`, the enclosing cell is not notified and text after the table can be
  placed too high or too low. Do: Inherit from `standard-sequence-output-record`, or redisplay the
  table.
- **Tables and item lists no longer reposition cells that have not moved.** (own)
  - Before: Every layout, even an unchanged redisplay, called `(setf output-record-position)` on
    every cell with its existing position.
  - Now: `(setf output-record-position)` is called only for cells whose position changes.
  - Do: Nothing is needed unless your `(setf output-record-position)` method on a cell class relies
    on being called every time; move that work to where the cell contents are drawn.
- **`cache-output-record` signals a continuable error on duplicate `:unique-id`.** (G)
  If the cache already contains another record with the same `:unique-id`, `cache-output-record`
  signals a continuable error.

## Commands and dialogs

- **The command loop displays the panes each time around.** (F)
  - Before: it did so only after a command or an abort. When `read-frame-command` returned `nil`, panes with
    `:display-time :command-loop` kept their old contents.
  - Now: it displays them in every case. A frame can wait in its `read-frame-command` with a `:timeout`, return
    `nil`, and show what is new. Return on an empty line also displays the panes. A key or a motion of the
    pointer does not.
  - Do: if your `read-frame-command` often returns `nil`, give panes that are slow to display
    `:incremental-redisplay t`.
- **Canceling `accepting-values` invokes the `abort` restart.** (G)
  - Before: `accepting-values` returned to its caller.
  - Now: The command that opened the dialog is aborted, and code after `accepting-values` does not
    run.
  - Do: Wrap `accepting-values` in `with-simple-restart` for `abort` if you need execution to
    continue.
- **Menu items and accelerators prompt for every required argument.** (S, G, F)
  - Before: A required argument with a `:default` was not prompted for, so a command whose required
    arguments all had defaults ran immediately.
  - Now: A dialog prompts for every required argument, with defaults filled in. Keyword arguments
    keep their defaults unless you change them. Typed commands still use defaults as before. A frame
    without an interactor does not prompt yet: it uses defaults, and for any argument without a
    default it waits for a click on an object of that type.
  - Do: To run a command immediately, supply the arguments in the item, as in
    `:command (com-save "name")`, or make them keyword arguments.
- **Keys go to the line being typed first, and menu items work while an argument is typed.** (F, own)
  - Before: An accelerator ran its command from anywhere in the line and discarded the typed text,
    even when the key was a letter of the word. A menu item chosen while an argument was typed did
    nothing.
  - Now: On an empty line, everything still runs immediately. Once the line has text:

    | Input | While the command name is typed | While an argument is typed |
    |---|---|---|
    | Menu item or button | runs immediately, text is lost | runs after the line, text stays |
    | Key that types a character or is an input editor command | goes to the editor | goes to the editor |
    | Any other key, such as F5 | same as a menu item | same as a menu item |

    Control-J is an input editor key: it inserts a newline.
  - Do: For a command that must be available in the middle of a line, choose a key that the input
    editor does not use.
- **A click can invoke a different presentation translator.** (G, F)
  - Before: The innermost input context took precedence, and the identity translator had priority
    100.
  - Now: Precedence is determined first by the smallest presentation under the pointer, then by the
    highest priority, then by the innermost input context, and finally by the translator defined
    first. The identity translator now has priority 0.
  - Do: Check the `:priority` of your translators; any translator with a priority above 0 now wins
    over the identity translator.
- **Additional presentation translators now run.** (G)
  A translator with `:gesture t` applies to every pointer button. Translators whose gesture is a
  pointer motion or a button release now run, whereas they never ran before.
- **Errors in a translator or during a drag are now signaled.** (G, F)
  Previously, they were printed and ignored. Do: Handle errors inside the translator.
- **`find-pane-named` signals an error if no pane has that name.** (G)
  Callbacks that run while panes are being created meet this. Do: Pass `nil` as the third argument
  to get `nil` instead.
- **`accept-from-string` rejects unread text before a delimiter or activation gesture.** (G)
  - Before: `1 x` was read as `1` for type `integer`, and empty text was an error.
  - Now: `accept-from-string` reads one value up to the end of the string, a delimiter, or an
    activation gesture (such as a newline), leaves the rest from there on, and returns that
    position. Unread text before that point signals `parse-error`, such as `1 x` for an `integer`.
    `expression` and `form` end by themselves, so `(a b) x` leaves `x`; `command` does not, so
    text that no argument consumes signals `parse-error` in a string too. For example,
    `(accept-from-string 'integer "1,2" :delimiter-gestures '(#\,))` returns `1` and position `1`.
    Empty text now takes the `:default`, even before a delimiter; the same applies to a command
    argument read from a string.
  - Do: Trim any unread text yourself, pass a delimiter gesture, or handle `parse-error`.
- **Names containing spaces can be quoted.** (S, F)
  - Before: `"sub dir"` was read as `"sub` by completing types such as `pathname` and `member`.
  - Now: Quoted text runs until the closing quotation mark, both when typed and when read from a
    string. Calling `present` with `:acceptably` quotes pathnames that contain a delimiter. A
    quotation mark inside a quoted word is written twice, and two quotation marks are read as one.
    Calling `present` on a string with `:acceptably` no longer writes backslashes. (own)
  - Do: Use `prin1` if Lisp needs to read the output.
- **Multi-word choices are read from a string without quotation marks.** (G, own)
  - Before: With the choices `red wine` and `water`, `red wine 3` signaled `parse-error` in a
    command read from a string, while `red 3` yielded `red wine`.
  - Now: The longest matching choice wins, and each of its words may be abbreviated. `red 3` is now
    an error, matching typed input.
  - Do: Write all words of the choice.
- **Unread trailing input now signals an error.** (G)
  - Before: `Number 3 x` ran the command with `3` and silently discarded the rest of the typed line.
    Likewise, `Last red wine` ran with `red` if `red` was also a choice.
  - Now: The error names the unread remainder, the input line stays intact, and the cursor moves to
    the remainder. This applies to commands and to a single `accept` on a window; a dialog field
    turns red. Trailing spaces are allowed, and a delimiter declared by the program still ends the
    value. One space after a list comma may now be typed, as in a string (`red, blue`).
    `accept-from-string` likewise signals `parse-error` for unread text before the end of the
    string, a delimiter, or an activation gesture (such as a newline)—including for `command`, while
    `expression` and `form` end by themselves—and leaves the rest from a delimiter or activation
    gesture onward, returning its position.
  - Do: Accept any trailing input with another argument, or supply a delimiter to `accept`.
- **Invalid-input messages and typeout stay visible in a full pane, and a beep sounds.** (F)
  - Before: Error messages, completion possibilities, help, and output written in
    `with-input-editor-typeout` appeared below the visible area of a full pane, and `beep` did
    nothing on a stream pane (on CLX as well).
  - Now: The pane scrolls to show those messages while keeping the cursor line visible. `beep` now
    works on stream panes, and SDL2 beeps under X11.
- **`accelerator-gesture` is signalled only for accelerators.** (S, F)
  - Before: The input editor also signalled it for the Return that ends the input, for the blanks and
    commas between arguments, for the completion keys, and for a value already in the input. A program
    with its own handler took a finished line for a shortcut and lost the value.
  - Now: It is signalled only for gestures in `*accelerator-gestures*`. If your program puts Return
    there, Return is still signalled.
  - Do: Remove any test for Return from your handler. If your handler waited for the end of the input,
    use the return of `accept` instead.
- **Messages about invalid input use plain words.** (own)
  - Before: A message named the Lisp type, such as `Input |12X| is not of required type INTEGER.`, or
    only said `Completion for "gren" failed.` It always ended with `issue a gesture :ABORT.`
  - Now: The message quotes the text as the user typed it, such as `"12x" is not an integer.` or
    `"gren" is not one of Red, Green, or Blue.` `describe-presentation-type` names the type, and
    `*abort-gestures*` supplies the key that leaves the input. A failed completion signals
    `simple-completion-error`, which is still a `simple-parse-error`. Unread text, a keyword without
    a value, an unknown command name or command table, and text that fits no type of an `or` signal
    other subclasses of `parse-error`, no longer `simple-parse-error`.
  - Do: Give your own types a `:description`, because users now read it. Handle `parse-error` instead
    of `simple-parse-error`, and do not compare the text of these conditions. To change the words or
    the place of the message, define a method on `clime:frame-manager-display-input-editor-error`
    for your frame or condition.
- **Messages in `with-input-editor-typeout` fit the visible width and wrap between words.** (own)
  Previously, in a narrow pane, the end of each line was hidden and words were split. Now lines wrap
  between words, splitting only words wider than a line. Do: Use `with-end-of-line-action` inside
  the body if lines should not wrap.
- **The output record of a line with a sharp corner no longer extends past what is drawn.** (own)
  Previously, its bounding box could reach far beyond the corner, expanding scroll bars and
  highlighting with it.
- **Typing a space no longer finishes a choice or command name when a longer one starts with it.** (own)
  - Before: Typing a space ended the choice or command name, and trailing spaces after `red` at the
    end of input made it `red wine`.
  - Now: With `red` and `red wine`, users can type `red wine`. The next prompt appears once
    subsequent characters show that `red` was meant; Return, Tab, and pointer clicks finish
    completion as before. Trailing spaces after `red` at the end of input no longer make it
    `red wine`, and a space after another space completes nothing. Words may be abbreviated: with
    commands `Set` and `Setup Foo`, `set foo` resolves to `Setup Foo`, both when typed and when read
    from a string. A string matching several choices is an error, even at the end of input.
  - Do: In your own presentation types whose choices contain spaces, pass
    `:partial-completers '(#\Space)` to `complete-input` or `completing-from-suggestions`. Without
    it, a space still ends the choice.
- **`accept` on a string stream stops at the end of the line.** (G)
  It leaves the newline or delimiter in the stream. Do: Read that character before continuing with
  other input functions.
- **Default presentation types changed for objects presented without an explicit type.** (G)
  Lists and vectors now have type `expression` instead of `sequence`, and keywords have type
  `symbol`. Translators from `sequence` no longer apply to them. Do: Pass the presentation type
  explicitly to `present`.
- **`(or float integer)` reads `2` as `2.0`.** (G)
  Do: Put `integer` first.
- **`find-keystroke-item` and `find-menu-item` signal `command-not-present` for missing items.** (G)
  Previously, they signaled `command-not-accessible`. Do: Handle `command-not-present`, or handle
  `command-table-error` to cover both.
- **`menu-choose-from-drawer` hides its menu when it returns.** (G)
  Do: Pass `:leave-menu-visible t` to keep the menu visible.
- **`frame-exit` and `destroy-frame` terminate the frame in its own process.** (own)
  Previously, calling them from another process either did nothing or removed the window while the
  command loop kept running. Now `destroy-frame` returns immediately, and the frame ends once its
  top level has exited.
- **`*error-output*` inside a command is bound to `frame-error-output`.** (G, F)
  - Before: Warnings and other output to `*error-output*` went to the terminal.
  - Now: They go to the window—specifically to `frame-standard-output` by default. A pane that
    redisplays after each command clears them immediately. Debugger output still goes to the
    terminal.
  - Do: To restore the old behavior, define a method on `frame-error-output` that returns the
    terminal stream.
- **A command continues after changing another frame's layout.**
  Previously, the command was abandoned at that point.
- **A second call to `run-frame-top-level` while the frame is already running returns `nil`
  immediately.** (own)
- **`run-frame-top-level` runs a frame that is already enabled.** (G, F)
  - Before: It returned immediately and left the window open.
  - Now: It runs the command loop and closes the window when the loop ends.
  - Do: Call `enable-frame` instead of `run-frame-top-level` if you only want to show a window.

## Panes, layout and gadgets

- **A frame's window opens after the `:before` methods of `run-frame-top-level`.** (G)
  - Before: The window was open and painted before these methods ran, so a display function could
    meet slots that they had not set yet.
  - Now: The window opens once, in its final size, between the `:before` methods and the primary
    method, also if the program defines the primary method. In a `:before` method the frame is
    `:disabled`, and its panes exist and are laid out. A pane with a `:compute` size has no output
    there yet; if the frame has one, its places and those of its neighbors are not final. A frame
    that is already enabled stays as it is.
  - Do: Call `enable-frame` in the `:before` method if the window must be open there. It then opens
    in its final size, and what its display functions read must be set before the call.
- **The panes of a frame can be found while it is initialized.** (G)
  - Before: In an `:after` or `:around` method of `initialize-instance`, `get-frame-pane` and
    `find-pane-named` signaled an error and `frame-panes` returned `nil`.
  - Now: The first such question in a frame that `make-application-frame` makes creates its panes.
    Without `:frame-manager`, the default frame manager adopts the frame then; its state is
    `:disabled` instead of `:disowned`, and it is disowned when its top level returns, as before.
  - Do: Set what the pane options read before the first question. Pass `:frame-manager` if the frame
    belongs to another one than the default.
- **Stream panes with only `:width` or `:height` treat that size as a minimum.** (G)
  - Before: The pane grew and shrank with the window.
  - Now: `:width` or `:height` sets both the preferred and minimum size, and the pane grows in a
    larger window. With scroll bars, the box around it can shrink down to the scroll bars; in a
    window that is too small, scrolled panes share the available space, each giving up space in
    proportion to how much it exceeds its minimum. Without scroll bars, the pane keeps its size and
    anything that does not fit is clipped. An explicit minimum still holds, even with scroll bars. A
    pane with `:height :compute` grows too. A scrolled pane that gains enough room for all of its
    output shows it from the top and stays there when it shrinks again; this can now happen when
    switching to a layout with fewer panes.
  - Do: To keep a pane at a fixed size, pass all three options: `:height 60 :min-height 60
    :max-height 60`. To allow an unscrolled pane to shrink, add `:min-height 0`. To keep a
    `:height :compute` pane as tall as its output, add `:max-height :compute`.
- **A gadget or box pane with only `:width` or `:height` keeps that size.** (S, own)
  Previously, it grew and shrank with the window. Do: Add `:max-width +fill+` or `:min-width 0`
  (and likewise for height), or wrap the pane in `(+fill+ pane)`.
- **A stream pane without scroll bars no longer grows with its output.** (G, F)
  - Before: The pane expanded to fit its output.
  - Now: Output that does not fit is clipped.
  - Do: Use `:height :compute` for text, specify a numeric size, or add scroll bars. With
    `:width :compute`, also pass `:end-of-line-action :allow`.
- **Named panes are preserved across layout changes.** (F, S)
  - Before: Changing `frame-current-layout` created new, empty panes.
  - Now: The same panes return with their output, scroll position, and values intact.
  - Do: Call `window-clear` if you want an empty pane.
- **`:foreground`, `:background`, and `:text-style` are now frame options.** (S, F)
  - Before: If your frame class had a slot using one of these initargs, only that slot received the
    value.
  - Now: The frame's panes receive the value as well. Passing a value that is not an ink or text
    style signals an error when the frame is created; `+flipping-ink+`, `+foreground-ink+`, and
    `+background-ink+` also signal an error.
  - Do: Give your slot a different initarg if it serves another purpose.
- **A display function can run before the window opens on a pane with `:compute`.** (G, F)
  Do: Initialize the data it needs in `initialize-instance` rather than in a method on
  `note-frame-enabled`.
- **A string as the `:current-selection` of a radio box or check box selects the button with that
  label.** (F)
  - Before: No button was on, and `gadget-value` of the box returned the string.
  - Now: The button is on, and `gadget-value` returns the button, as after a press. A string that is
    not among the `:choices` signals an error.
  - Do: If you compare the value of the box with a string, compare the `gadget-id` or
    `gadget-label` of the button instead.
- **Invalid frame adoption and sheet parenting now signal errors.** (G, F)
  Calling `adopt-frame` on a frame that already has a frame manager, calling `enable-frame` on a
  disowned frame, or calling `sheet-adopt-child` a second time with the same parent now signals an
  error.
- **`window-viewport` and `clime:window-inside-edges` return the visible portion of the pane.** (G, F)
  Previously, `window-viewport` always started at `0, 0`.
- **Command buttons in dialogs are cached.** (S)
  Do: Pass a `:cache-value` if a button's prompt changes.
- **Space changes batched inside `changing-space-requirements` now take effect.**
  Previously, a size passed to `change-space-requirements` inside `changing-space-requirements` was
  lost. Now the layout performed at the end of the batch uses it.

## Input and gestures

- **`frame-find-innermost-applicable-presentation` now controls both highlighting and clicks.**
  A custom method runs once per handled pointer motion, and its `:event` can be a motion event rather
  than only a button event. The default method matches modifiers alone on motion and the full gesture
  on a button press. Do: Keep custom methods fast, and check the event type before reading the
  button.
- **`pointer-position` and its setter now use coordinates of the sheet under the pointer.** (G)
  Previously, they used screen coordinates measured from the corner of the screen. Backends implement
  `climb:pointer-screen-position`.
- **`read-gesture` with `:peek-p t` now waits.** (F)
  - Before: On a pane outside an input editor, it returned immediately (`nil` if no input was ready)
    and ignored `:timeout`. Programs that polled this way kept the CPU busy.
  - Now: It waits just as without `:peek-p`—forever or until `:timeout` expires, returning `nil` and
    `:timeout` on expiry—and leaves the gesture for the next read. It returns a character rather than
    the key event, and a click on a presentation selects it for an enclosing `with-input-context`.
  - Do: Pass `:timeout 0` when you want an immediate return. Add `:pointer-button-press-handler nil`
    if a click should not be handled yet.
- **`read-gesture` waits for the key following a dead key.**
  Previously, it returned an internal hash table for the dead key itself. Now it returns only the
  composed character.
- **`read-gesture` returns only characters, keys, and pointer button presses.** (G)
  - Before: It also returned pointer motion events and button releases.
  - Now: It skips motions and releases while `:timeout` continues to count down.
  - Do: Use `tracking-pointer` or `event-read` if you need pointer motions or button releases.
- **`read-line` on a pane waits for a complete line.** (S)
  - Before: It returned whatever had been typed so far (`""` if nothing). The second return value was
    inverted (true when a newline ended the line), and an empty line signaled end-of-file.
  - Now: It waits until the user presses Return or Enter, and the second return value is true only if
    input ended before that. An empty line returns `""`. The same applies to `stream-read-line` and
    streams wrapping a pane. Backspace removes the last character; the pane does not echo the typed
    text.
  - Do: Remove any workarounds for the old behavior, especially a `not` around the second return
    value, an end-of-file handler for empty lines, or a loop calling `read-line` until text arrives.
    To read only currently available input, use `read-char-no-hang`. For a visible, editable input
    line, use `(accept 'string :stream pane)`.
- **Keys have the same names on CLX and SDL2.** (own)
  Several key names now match across both backends. Gestures and keystrokes may keep the old names.
  Do: Update code that compares `keyboard-event-key-name` directly.

  | Key | Before (CLX / SDL2) | Now |
  |---|---|---|
  | Page Up, Page Down | `:prior`, `:next` / `:page-up`, `:page-down` | `:page-up`, `:page-down` |
  | Escape | `:escape` / `:esc` | `:escape` |
  | Shift, Control, Alt alone | `:shift-left` etc. / `:lshift` etc. | `:lshift`, `:lctrl`, `:lalt` (`r` for right) |
  | Shift+Tab | `:iso-left-tab` / `:tab` | `:tab` with Shift |

- **Additional keystrokes are claimed while an input editor or text gadget is reading.** (G)
  Control-V now scrolls and Control-Y pastes in the input editor and text gadgets. Meta-T, Meta-U,
  Meta-L, Meta-C, Meta-(, and digits with Control or Meta are also claimed while an editor reads. Do:
  Choose different keystrokes for your commands.
- **Shift+Return and Shift+Enter now behave like Return.** (own)
  - Before: They inserted a carriage return.
  - Now: They start a new line in a text editor, activate a text field, and end an input line. The
    `:newline` gesture matches them too.
  - Do: Assign a different keystroke to any command bound to Shift+Return if it is read on an input
    line.
- **An open menu moves back onto the screen if the screen shrinks.** (own)
  Previously, it stayed where it was and could end up off-screen. Windows and dialogs still stay
  where they are; the window manager can move them.
- **A text field loses keyboard focus when the user switches to another program, and regains it on
  return.** (F)
  - Before: The program received no notification, and the cursor remained red.
  - Now: The cursor turns blue while another program has focus. `note-input-focus-changed` and
    `:focus-out-callback` run when focus leaves, and `:focus-in-callback` runs when focus returns.
    Typed text is preserved, and the user resumes in the same field or in another one they click.
  - Do: Do not open a dialog in `:focus-out-callback` while the user is in another program. In that
    case `port-keyboard-input-focus` still returns the field that lost focus, whereas it returns
    another sheet if focus moved within the program:

    ```lisp
    (defun check-field (field)
      (unless (eq field (clim:port-keyboard-input-focus (clim:port field)))
        (ask-for-another-value field)))
    ```

    Marking an invalid value in the field itself works in both cases.
- **Drawing on an ungrafted sheet signals `climi::sheet-is-not-grafted` instead of `simple-error`.** (own)
  Do: Handle `error`.
- **Letters and Escape on CLX now match SDL2.**
  - Before: Without Shift, `keyboard-event-key-name` returned `:|a|` for a letter. Escape had no
    character, so `read-gesture` returned the event for a plain Escape.
  - Now: `keyboard-event-key-name` returns `:a` for a letter with or without Shift, while
    `keyboard-event-character` still preserves case. Escape has the character `#\Escape`, so
    `read-gesture` returns `#\Escape` instead of the event for a plain Escape. Gestures on `:escape`,
    `#\Escape`, `#\a`, or `:a` match as before.
  - Do: Update any method that compares `keyboard-event-key-name` with `:|a|` to compare with `:a`
    instead.
- **Key presses no longer insert control characters other than newlines into text fields or input
  lines.** (own)
  Previously, Shift+Tab inserted a tab, and on SDL2 Escape inserted its character; now they insert
  nothing. Text that is pasted or set programmatically may still contain control characters.

## Drawing and text

- **A font whose file cannot be opened is replaced instead of signaling an error.** (own)
  - Before: Drawing or measuring text in that font signaled an error.
  - Now: Another face of the same family is used, then the default family, and finally any other
    font. One warning per file names the file and face, and `text-style-mapping-exists-p` returns
    `nil`. This also holds for a font named by its file. A text style keeps its replacement; when
    the file returns, only a style or size not previously used gets its own font.
  - Do: Call `port-all-font-families` with `:invalidate-cache t` to look again for all of them.
- **Functions passed as spacing options now receive the stream.** (S)
  This applies to `:x-spacing`, `:y-spacing`, and `:multiple-columns-x-spacing` on tables and item
  lists, graph separations, and margins.
  - Before: The function was called without arguments, so a function taking the stream signaled an
    error.
  - Now: The function is called with the stream, and the spacing is the space taken by its output.
  - Do: Add a stream parameter to any zero-argument spacing function.
- **`make-rgb-color` returns a fresh color object each time.** (G)
  - Before: `(eq (make-rgb-color 1 0 0) +red+)` returned true.
  - Now: It returns false, including in `case`, `member`, and `assoc`.
  - Do: Compare colors with `clime:design-equalp`, and pass `:cache-test #'clime:design-equalp` when
    a color is the `:cache-value` of `updating-output`.
- **Stream text ignores the current transformation.** (G, F)
  `write-string` and `format` inside `with-translation` or `with-scaling` write at the cursor. Do:
  Use `draw-text*`, or move the cursor explicitly.
- **Output with `:record nil` now follows surrounding drawing options.** (G)
  - Before: Inside `with-output-recording-options` with `:record nil`, the ink, line style, text
    style, transformation, and clipping region from an outer `with-drawing-options` were lost, so
    text also advanced the cursor by a different size.
  - Now: Outer drawing options apply, and anything the body sets on the medium is undone at its end,
    as with `:record t`.
  - Do: Remove drawing options you previously repeated inside the body; a repeated translation or
    scaling now counts twice. If a body needs plain options despite outer ones, set them inside.
- **Drawing on the medium that `sheet-medium` returns for a recording stream now works.** (S, F)
  - Before: It signaled an error. `medium-sheet` and `graft` of this medium returned `nil`.
  - Now: The drawing goes straight to the window with the options of this medium. It is not recorded,
    so a repaint erases it. Output that the stream has recorded but not yet painted is painted first.
    `medium-sheet` returns the stream. After the window is closed, drawing signals
    `sheet-is-not-grafted`. Each process that calls `sheet-medium` gets a medium with its own options.
    In Franz a stream has a single medium. Here, a medium you keep does not see options set on the
    stream inside a body that has its own medium: `:record t` or `:record nil`,
    `with-new-output-record`, a table cell, or a clipping region.
  - Do: Set the options on the medium you draw on.
- **Repainting a recording stream or stream pane starts with plain drawing options.** (own)
  - Before: A custom `handle-repaint` method saw any transformation, clipping region, ink, line
    style, or text style left on the window's medium by the program, including across threads.
  - Now: `handle-repaint` starts with the default ink and line style, the stream's text style, no
    transformation, and the repaint region as its clipping region, including when multiple threads
    use the pane. The previous medium options are restored after the repaint. Nothing drawn in
    `handle-repaint` is recorded, even when you call `handle-repaint` yourself.
  - Do: Set any drawing options the method needs inside the method.
- **Presentation highlighting now moves and is removed along with the presentation.**
  Previously, highlighting stayed behind when a presentation moved or was deleted by redisplay or by
  the program. Anything your `highlight-presentation` method draws for a presentation with
  `:single-box` now moves as a whole—including parts drawn elsewhere—and is removed with the
  presentation. Do: Remove code that ends highlighting before a move or erases it afterward.
- **Medium changes made inside `with-drawing-options` are undone on exit.**
  Do: Set medium properties outside `with-drawing-options` if they should last.
- **`draw-design` applies `:transformation` after the design's own transformation.** (S)
  Translating a design right by 3 and drawing it at twice the scale now moves it right by 6 instead
  of 3. The `:transformation` drawing option also transforms `:clipping-region`, whereas the
  design's own transformation does not. Do: Remove any adjustment that compensated for the old
  order.
- **A transformed masked pattern now moves and scales with its mask.** (S)
  Previously, `draw-design` transformed only the mask. SVG now also renders a transformed composite
  used as ink instead of substituting pink. Do: Do not move the pattern separately to compensate.
- **`draw-oval*` draws a shorter oval.** (G, F)
  The radii are half of the total width and height; previously, the rounded ends extended beyond
  them. Do: Stop compensating for the rounded ends.
- **Graphs without explicit separations default to 20 and 10 units.** (G)
  Previously, default separations depended on the text style. Do: Pass `:generation-separation` and
  `:within-generation-separation`.
- **Table cells default to top vertical alignment.** (G, F)
  Previously, they defaulted to `:baseline`. Do: Pass `:align-y :baseline` to restore baseline
  alignment.
- **Crossing lines do not intersect as regions.** (G)
  `region-intersection` returns `+nowhere+` instead of a point.
- **`medium-clear-area` now applies the medium's transformation.**
  Do: Do not transform the corners yourself.
- **`copy-area` now transforms the destination position as well.** (S)
  - Before: Inside `with-translation` or `with-scaling`, `copy-area` on a pane or its medium
    transformed the source position but not the target position; the same held for
    `medium-copy-area` within one medium.
  - Now: Both positions are transformed, while width and height are not.
  - Do: Stop adding the transformation to the target position yourself.
- **Area copies on a recording stream now follow drawing options.** (S)
  - Before: `copy-area`, `copy-from-pixmap`, `copy-to-pixmap`, and `medium-copy-area` ignored the
    transformation and clipping region while the stream recorded, which is the normal state of an
    application pane.
  - Now: Both positions are transformed, and only what lies inside the target's clipping region
    changes.
  - Do: Remove any adjustment you added to the positions for this reason. If you are porting from
    Genera or Franz—where `copy-area` uses positions as given and ignores the clipping region—copy
    outside `with-translation`, `with-scaling`, and clipping regions, or pass positions in user
    coordinates.
- **An area copy changes only pixels inside the clipping region and leaves out missing pixels.** (S)
  - Before: On SDL2, CLX-fb, and in raster images, a copy filled the whole box around a clipping
    region that is not a rectangle. It signaled an error if the source did not have all the pixels,
    or if a target pixmap was too small. On CLX, a copy to the medium of a pixmap used the clipping
    region of the last drawing.
  - Now: Only pixels inside the target's clipping region change. Pixels that lie outside the source
    or the target are left out, and all others are copied to their places.
- **A raster image starts at `0, 0` with the `:width` and `:height` you specify.**
  Previously, output at negative coordinates enlarged the image. Do: Move output at negative
  coordinates, or it is clipped.
- **`make-design-from-output-record` returns a design that replays the record at its own position.** (S, G)
  Previously, it returned a pattern starting at `0, 0`. The design keeps the record itself rather
  than a copy. Do: Stop moving the design to the record's position, and do not modify the record
  while using the design.

## SDL2

- **Only video and events are initialized.** (own)
  Previously, audio and joysticks were initialized as well. Do: Call `SDL_InitSubSystem` for any
  other subsystem you need, and call `SDL_QuitSubSystem` before the last port is destroyed.

## CLX

- **A held key no longer sends release events until the key is released.** (own)
  Previously, each key repeat sent both a release and a press. Do: Count key presses instead of
  releases if you counted releases as keystrokes.
- See "Keys have the same names on CLX and SDL2" above.

## Ports

- **`move-sheet` positions the interior of an open window, even under a window manager.** (own)
  - Before: On CLX, `move-sheet` positioned the outer window frame, while the sheet reported the
    position of its interior.
  - Now: Moving a window to its reported position leaves it unchanged. `:left` and `:top` for a new
    frame still position the outer window including its title bar.
  - Do: Remove any offset you previously subtracted for the title bar. If your program saves and
    restores a window's position, open the frame first and then move it; passing the saved
    coordinates as `:left` and `:top` would shift it by the title bar each time.
- **Key events go to the window with window-system focus, not to another program in the same Lisp.**
  - Before: A program that opened a window and set keyboard focus on one of its panes received keys
    even if the window system had left focus with another program.
  - Now: `(setf port-keyboard-input-focus)` and `stream-set-input-focus` choose only among the
    windows of that program (including its menus and dialogs); windows sharing an event queue count
    as one program. A key release goes to the pane that received its press.
  - Do: Nothing is needed if the window manager gives new windows keyboard focus. Without a window
    manager, a new independent frame receives keys only when the user switches to it.
- **`destroy-port` terminates all frames on the port.** (F)
  - Before: Frames remained on the dead port with their frame manager, and any running frame waited
    forever.
  - Now: Every frame ends in state `:disowned` without a frame manager. `run-frame-top-level`
    returns without an error in the frame's process, and the frame can run again on another port.
  - Do: Nothing is needed if you end your frames before destroying the port. Otherwise, expect
    `run-frame-top-level` to return, and do not use the frame's old frame manager afterward.
- **`destroy-port` can take up to two seconds.** (own)
  It waits up to two seconds for a non-returning command before removing the frame's windows. It
  does not wait when called from a command on a frame of that port or from the event process.
- **Adopting a sheet into an open window paints it, and disowning one repaints its former area.** (own)
  This happens on the window's next event, while sheets with their own native windows are still left
  to the window system. Do: You may omit any `dispatch-repaint` workaround you added for this,
  though leaving it in does no harm.
- **A frame manager belonging to a destroyed port no longer accepts frames.** (own)
  Calling `adopt-frame`, or `make-application-frame` with that `:frame-manager`, signals
  `climi::port-is-terminated`. Do: Call `find-frame-manager` again, and do not keep a frame manager
  longer than its port.
- **`find-port` with an SVG server path already in use returns the existing port.** (own)
  Previously, it created a new port each time; `with-output-to-drawing-stream` still creates its own
  port for each output as before. Do: Nothing is needed unless you drew several outputs at once on
  ports from `find-port`.

## Threads

- **An incremental display function holds its pane's output history lock.** (own)
  A process about to close a cycle of history waits signals `climi::output-history-deadlock`, naming
  the processes and panes. Do: Write to other panes after the display function returns, or always
  lock panes in the same order. Do not draw while holding an application lock that a display
  function needs, because McCLIM cannot see or break that cycle.
- **Clearing and replaying now lock the pane's output history.** (own)
  This applies to `medium-clear-area` and `replay` on a stream pane, and to `window-erase-viewport`.
  - Before: Another process could leave its transformation or clipping region on the window.
  - Now: Those operations hold the pane's output history lock. A `replay-output-record` method that
    waits for a process wanting to write to the same pane hangs, now even when your program calls
    `replay` directly.
  - Do: Do not wait inside `replay-output-record` for a process that writes to the same pane.
- **Flushes requested while holding an output history lock are deferred until release.** (own)
  - Before: A `finish-output` requested inside `updating-output` or another operation holding an
    output history lock was lost.
  - Now: `finish-output` takes effect when the outermost history lock is released. A deferred
    `force-output` stays a force unless the same stream also had a `finish-output`. A failed flush
    keeps its restarts, and other streams are flushed on exit, even by a throw. As with any
    `unwind-protect`, an error during cleanup can replace an earlier one.
- **Nested or concurrent flushes hand work to the active flush instead of waiting.** (own)
  If another flush is active on the pane, a flush requested from inside any flush—or while holding a
  mirror or output history lock—leaves its work for the active flush instead of waiting for it. If
  the owner exits abnormally, a waiter retries. When another process left work and no waiter
  remains, the frame's event loop retries `finish-output` if the pane is still grafted; without a
  running frame process, pending output waits for the next flush.
- **Each flush performs one pass, then yields to any waiting process.** (own)
  - Before: One process kept flushing for others as long as they asked for more, so a frame whose
    pane two processes wrote to could stop reading events.
  - Now: Layout and repaint of a pane can run in any process that flushes it, one at a time.
  - Do: Nothing is needed unless a `handle-repaint` method relies on the variables of a specific
    process.
- **Self-triggering flushes are bounded.** (own)
  A flush that keeps requesting another flush stops if there is nothing to do, and signals
  `climi::endless-stream-finish` if it needs more than 20 consecutive repeats of its own.
- **Only one process lays out a frame at a time.** (own)
  - Before: Two processes could lay out a frame at once and mix up the sizes.
  - Now: If another process is laying out the frame, `change-space-requirements` returns immediately
    and the new size takes effect later.
  - Do: Change space requirements in the frame's process, or use an `:after` method on
    `note-sheet-region-changed`.
- **A command sent to a dialog from another process now waits for the dialog's own process.** (own)
  Previously, it ran in the sender's process.

## Saved images

- **Close all SDL2 ports before saving an image.** (own)
  Otherwise, `save-lisp-and-die` stops with an error. Do: Close every SDL2 port before calling
  `save-lisp-and-die`.
- **An image saved with CLX FreeType fonts loaded cannot open a FreeType port after startup.** (own)
  Do: Use `:clx-ttf`, or load `mcclim-fonts/clx-freetype` after the saved image starts.

# Part 2: what you may see

## Redisplay and output records

- **Your own output record classes work with only the functions the specification names.** (S)
  - Before: Adding a record built directly on `displayed-output-record` signaled an error, because
    internal functions had methods only for the built-in classes. A group built directly on
    `output-record` failed in tables and graphs, and was not highlighted inside a presentation.
  - Now: Such records can be added, replayed, highlighted, moved, erased, and used in tables, graphs,
    borders, and redisplay. A record needs a parent, `bounding-rectangle*`, `replay-output-record`,
    and a way to change its position if it is to be moved; it may get its first position by being
    moved before it is added. A group also needs the functions for its children, including
    `output-record-children`, and has to report changes of its extent to its parent.
  - Do: Remove methods you defined on internal functions to make this work.
- **Scrolling by whole pixels keeps every edge on its pixels.** (own)
  - Before: At places that are parts of a pixel, rounding errors added up while scrolling, so that
    single rows of pixels could differ from a full repaint.
  - Now: `move-sheet` adds a step to the exact place of the sheet and takes a step that is whole
    except for rounding noise as whole. The translation of a sheet can contain double floats.
  - Do: Compare places with a tolerance instead of `eql`.
- **An error in one output record no longer leaves the whole pane empty.** (own)
  The error is signaled as before. When the pane is painted again after it, only the records that
  fail are left out. A record of your own whose `bounding-rectangle*` signals an error is not added.
- Redisplay paints once, repainting only the area around what changed. A custom
  `replay-output-record` method covering all displayed records causes it to paint the whole record.
- **Redisplay skips inspecting unchanged, unmoved `updating-output` bodies.**
  - Before: A record with a custom `replay-output-record` method added manually inside such a body
    between redisplays caused the next redisplay to paint the whole record.
  - Now: Redisplay does not look inside a body that neither reruns nor moves, so grouping cached
    bodies inside an `updating-output` with its own `:cache-value` makes redisplay faster. Changes
    that your program moves, adds, or deletes inside such a body during redisplay are still painted,
    while a manually added record with a custom `replay-output-record` method no longer forces a
    full repaint.
  - Do: Call `dispatch-repaint` when what such a record draws changes.
- After a redisplay exits early, bodies that did not finish run again.
- `redisplay-frame-panes` calls `redisplay-frame-pane` on a sheet that is not a CLIM stream (such as
  a rack or scroll bar) only if you define a method for it; traces now show fewer calls.
- Calling `redisplay` on a record not created by `updating-output` now replays it instead of
  signaling an error. (S)
- After `clear-output-record`, output with the same `:unique-id` is created fresh.
- After a layout change, a click beside nested clipped output no longer hits its enclosing record.
- An inner `updating-output` body inside one with `:all-new t` is kept if its `:cache-value` is
  unchanged, as before. (G; S and F rerun it) Do: Give it a new `:cache-value`.
- **Cached `updating-output` bodies rerun when line-break or baseline changes cannot be shifted
  cleanly.**
  - Before: A body with a line break whose first line started at a different column shifted its text
    sideways as a whole.
  - Now: A body with a line break reruns—even with the same `:cache-value`—if its first line starts
    at a different column. If only the line's baseline changes, a text-only body moves without
    rerunning; a body reruns if it draws, sets the cursor or baseline, holds a presentation, table,
    or another body, or if its lines would not all move by the same distance.
- An `updating-output` body reruns—even with the same `:cache-value`—if an inner body was
  redisplayed on its own and now ends at a different position. Previously, the next redisplay left
  text after the inner body where it was or shifted a new second line sideways. A body around a
  table does not rerun for a body inside a cell.
- A line break inside `updating-output` or a presentation advances past everything on the line,
  including borders, graphics, and larger text. Previously, it advanced past only one line of text,
  and the next line was drawn over the rest.
- After `indenting-output`, text continues from where it left off, even if it ended right at the
  indentation. Previously, it returned to the margin and drew over the line.
- A pane shows its output before the frame waits, even without `finish-output`. Do: Use
  `with-output-buffered` to hold output back.
- When a repaint returns, it has been sent to the window system, not yet shown. `finish-output`
  waits until it is shown.
- Unrecorded drawing from a display function stays on an incremental pane until that area is
  repainted. (G)
- **Redisplaying part of a table on its own now reflows surrounding tables and item lists.** (own)
  Calling `redisplay` on an `updating-output` record inside a cell, or between a row and its cells,
  lays out every enclosing table and item list and paints moved cells and borders. Previously, new
  text could cover the next cell, new cells of a bordered row landed at `0, 0`, and old borders
  stayed on screen.
- **A cached body with a line break or tab in a table cell reruns only if its starting position in
  the cell changes.** (own) Previously, it ran on every redisplay, and by chance could be kept when
  it needed to run, placing its second line at the wrong column.
- **A bordered row, column, or cell stays in its written order.** (own) Previously, a bordered item
  with one line of text came after the next unbordered row, column, or cell; likewise, a border with
  `:move-cursor nil` came before text and borders written earlier on its line.
- **A border around empty output stands at the cursor, even on the first display.** (F) This applies
  to empty `updating-output`, presentations, tables, and strings; outside tables, it was previously
  drawn in the upper-left corner of the pane.

## Commands and dialogs

- **A window opened by `open-window-stream` using a frame's input buffer has its events handled by
  that frame's process.** (F)
  - Before: Nobody read events for such a window.
  - Now: The frame's process reads the window's events, so the window repaints and can be closed by
    the user. When the frame ends, the window stays open and its events go unread until the frame
    runs again, as in Franz CLIM.
  - Do: Close the window with `close` if you do not want it to stay open after the frame ends.
- Prompts are longer because presentation types name their range or choices. Lists print as `a, b`,
  keywords print without the colon, and `nil` prints as `None`. (G)
- An emptied field keeps its previous value; an emptied string field becomes `""`. (G)
- A command sent with `execute-command-in-frame` prompts for missing arguments. If a program sends a
  command that is disabled in the frame, it is still executed immediately rather than waiting for
  the next command. (G)
- Panes with `:display-time :command-loop` are redisplayed even after an aborted command;
  previously, they kept showing the old state until the next command.
- `destroy-frame` now does nothing for a frame without a frame manager instead of signaling an
  error.
- `notify-user`, `frame-manager-select-file`, and `accepting-values` with a `:frame-manager` no
  longer leave a frame behind; previously, each call kept its closed window for the life of the
  program.
- `reset-frame` with `:width`, `:height`, or `:title` updates the window immediately, within layout
  limits: a pane with a `:width` and no `:max-width` can keep the window at that width. Previously,
  there was no visible effect. Before the frame has a frame manager, and for every other setting,
  the value is only stored. (S)
- The menu bar does nothing while a dialog in its own window is open. (F)
- A dialog opened by a button inside another dialog can be exited with OK and Cancel. A click in the
  outer dialog meanwhile is processed after the inner dialog ends. (S, F)
- `menu-choose` places the pointer on `:default-item`, and a button press outside the menu closes
  it. (own; on Genera the menu stays) A button press inside the menu on empty space, a label, a
  divider, or an inactive item now does nothing instead of closing the menu. (own)
- `hierarchical-menu-choose` keeps a parent menu open while one of its submenus is open, displays
  the submenu beside it, and keeps the title on the first menu; previously, it behaved like
  `menu-choose`. (F)
- **`menu-choose` and `hierarchical-menu-choose` support keyboard navigation.** (own)
  The arrow keys, Home, End, and initial letters move to an item, while Return and Space choose it;
  in `hierarchical-menu-choose`, Right opens an item's submenu and Left closes it. Even when chosen
  by keyboard, the returned event is a pointer event. A menu that opens under the pointer highlights
  an item only once the pointer moves.
- In a frame without an interactor, the abort gesture (Control-c) now exits a command waiting for a
  click on an argument; previously, no key aborted it. (F)
- The abort gesture exits only the current field while a field is being edited, and a second press
  exits the dialog like Cancel; previously, it had no effect outside a field. (S, F)
- **Dialog OK and Cancel keys (Control-[ and Control-]) now work while editing a field, including in
  a text gadget.**
  - Before: Control-[ and Control-] did nothing while a field was being edited.
  - Now: OK commits the field's text first, refusing to close the dialog if it cannot be parsed, and
    Cancel discards the text. An application command bound to the same key still takes precedence
    and works as before. Any other key that a text gadget does not use is passed to its dialog.
- With `:align-prompts`, a field inside a cell of a custom table now places its prompt beside it;
  previously, the prompt and field overlapped.
- A dialog field with `pop-up-menu-view` now supports completion with a `:value-key`; previously, it
  did not. A field with no value, or with a value not among the choices, now appears blank instead
  of showing the first choice. Its menu can be closed without picking a choice, leaving the field's
  value unchanged. (own)
- **`menu-choose-command-from-command-table` preserves table order and always returns a command.** (S, F)
  - Before: All submenus appeared last under selectable headings, and a plain command could be
    returned as `com-plain`.
  - Now: Items appear in command-table order with dividers and `:function` items, and disabled
    commands are inactive. The result is always a command form—`(com-plain)` rather than
    `com-plain`—with missing arguments marked.
- **`:n-rows`, `:max-width`, and `:max-height` now work in `menu-choose`.** (S, G)
  - Before: `:n-rows`, `:max-width`, and `:max-height` had no effect.
  - Now: `:n-rows` sets the row count, and `:max-width` and `:max-height` constrain the whole menu
    window, adding scrolling if needed. `:n-columns nil` behaves like omitting `:n-columns`: one
    column unless `:n-rows` or `:max-height` is given. Multiple columns fill column by column. (G;
    the specification has `t` as the default)
  - Do: Pass `:row-wise t` to fill multiple columns row by row.
- A menu shows a scroll bar only when there is content to scroll, regardless of `:scroll-bars`; short
  menus are narrower as a result. (own)
- A menu is painted when the window system shows it rather than already when it is enabled. A
  program that draws in a menu itself now sees one repaint, and a highlighted presentation is
  repainted once. (own)
- A menu-bar menu taller than the available screen space now scrolls via the mouse wheel, by resting
  on the edge arrow, and via the arrow keys. The parent of the button pane is no longer the menu
  border, and in a scrolled menu it is a viewport. (own)
- A submenu of a menu bar opens on the opposite side of its item when it would run off the screen.
  An item is highlighted only while a button release or Return would choose it, and a key closes the
  menus before the command runs. (own)
- `disarm-gadget` now also disarms an inactive gadget and invokes its disarmed callback. (own)
- An empty input line takes the default for most presentation types. (G)
- Only the `COM-` prefix is stripped when deriving a command name from a symbol, so `cmd-show`
  becomes "Cmd Show". (S, G)
- An error in a display function now offers a restart that returns to the command loop. (G, F)
- Input histories and the kill ring retain 40 elements. (G)
- **A window that chooses its own size has whole pixels.** (own)
  A frame without `:width` and `:height`, a notice, or a menu whose contents need 77.6 pixels opens
  78 pixels high and is laid out once. Previously, the window system rounded the size, and the panes
  were laid out again.
- **`notify-user` centers over its window and supports keyboard exits and shorthand exit boxes.**
  (own; S for the window)
  - Before: `notify-user` opened in the corner of the screen, and an exit box given only as a name
    such as `:exit` signaled an error.
  - Now: It opens centered over its `:associated-window` (or over its frame). Return and End choose
    the first exit box that is not `:abort`; Escape and Abort choose `:abort` if present. An exit
    box may be given as a name alone, such as `:exit`. (F)
- **`accepting-values` with `:own-window t` sizes to the dialog and centers over its frame.** (F)
  - Before: It opened at 480 by 360 unless you passed an explicit size.
  - Now: Its window opens sized to the dialog and centered over its frame, and grows if the dialog
    grows. Explicit `:width`, `:height`, `:x-position`, and `:y-position` arguments are still
    respected. The body runs before the window opens.
- **Queries in an `:accept-values` pane no longer depend on the command the frame is reading.** (own)
  Previously, their prompts changed from `Name:` to `(Name)` when the pane redisplayed during
  command input. Values typed there now go into the presentation-type history, as in
  `accepting-values`.
- **Editing a field in an `:accept-values` pane no longer disturbs a half-typed command.** (own)
  Previously, pressing Return in the field also applied to the interactor and ended its line, while
  part of the old text—as long as the half-typed command—remained in the field.
- **`accept` in a dialog no longer returns text that is not of the type.** (F)
  - Before: While a field held a wrong text, such as `12x` for an integer, `accept` returned that
    string.
  - Now: It returns the last value of the field that was right, or the default. The text stays in the
    field in red, and the dialog cannot end with it.
  - Do: To see that the text is wrong, look at the second value, the type. It is `nil` then, as before.
- **`text-field-view` gives a text field to every type,** as in Franz, such as `integer`, `pathname`,
  or `(member :red :blue)`. (F)
  - Before: Only strings had a text field; other types had another gadget or an input line.
  - Now: The text is read when the user leaves the field, presses Return or OK, or opens another field.
    Until then `accept` returns the old value. A string field still updates its value after each key. A
    value whose text cannot be read back, or takes several lines, has an input line.
  - Do: If you do not want a text field, pass the view of the gadget you want, such as
    `+option-pane-view+`.
- **Gadget views accept any option for their underlying gadget,** as in Franz, such as
  `(radio-box-view :columns 2)`. (F)
  - Before: Any option unknown to the abstract gadget class signaled an error.
  - Now: All gadget options are accepted, so a misspelled option is no longer reported when the view
    is created. `:show-value-p` on a slider view takes effect, and `:width` on a text-field view can
    be `(4 :character)` or fewer than 20 characters.
- **Radio boxes and check boxes accept `:rows` and `:columns`.** (F) The buttons fill row by row.
- **Panes of type `:accept-values` have a border, a vertical scroll bar, and an optional label.** (G, F)
  - Before: `:label`, `:scroll-bars`, and `:borders` had no effect. A dialog taller than its pane opened
    at its last questions.
  - Now: These options work as they do for `:application` panes, and the pane opens at its first question.
  - Do: Pass `:scroll-bars nil :borders nil` for the old look. A pane made with
    `(make-pane 'accept-values-pane)` still has neither.
- **`accept-values-pane-displayer` aligns its prompts with `:align-prompts`,** as in Franz and as in
  `accepting-values`. (F) The values are `t` or `:right`, `:left`, and `nil`; the option had no effect.
  Each question now gets its own table row, even without line breaks between the questions.
- **Closing the window of `accepting-values` with `:own-window t` cancels the dialog.** (F)
  Previously, the call returned `nil` as if that were the result.
- A command that fails while redirecting output to a file now leaves the existing file intact;
  previously, the file was removed.

## Gadgets

- Changing a gadget's label updates the display immediately and gives the gadget space for it.
- `radio-box-selections` and `check-box-selections` return buttons in choice order instead of
  reverse order. (F)
- A check box calls its value-changed callback once for a new value rather than once for each
  changed button, and its buttons have the value true or false. (own)
- Pressing a radio-box button that is already on invokes no callback on the box, because the box does
  not change. (F)
- The strings among the `:choices` of a radio box now become round radio buttons instead of square
  check buttons, and each string is the `gadget-id` of its button. (F)
- Changing a slider's minimum or maximum updates the display immediately. (own)
- A slider without `:value` starts at `0`, or at whichever end of its range is nearer to `0`;
  previously, its value was `nil` and drawing the slider signaled an error. (own; Genera and Franz
  start at `0` even outside the range)
- An output record can be a gadget's label, just like a pattern or pixmap. A toggle button is at
  least as tall as its indicator, even with a short picture as its label. (own)
- A picture label on an inactive gadget is drawn faded; previously, it was drawn twice in full
  color. (F)
- A label of `nil` means no label, and a tab page with title `nil` has no title; previously, both
  showed `NIL`. (F)
- The default button of a dialog has a heavy border. (S)
- A submenu that a program disables while it is open closes when the pointer returns to the menu's
  heading; previously, it stayed open with its item highlighted.
- If a frame has a `:background`, the edges and scroll bars of its panes use shades of it.
- A text field keeps newlines in its value and displays them as spaces. (G, F)
- A text field shows its input cursor only when it has keyboard focus. Previously, every field
  showed a cursor, blue without focus; now a blue cursor means another program has keyboard focus.
  (own)
- Escape closes the open list of an option pane and keeps the current value; previously, no key
  closed it. (own)
- Sliders and option panes respond to small wheel steps. With `:number-of-quanta`, a step moves to
  the next quantum; otherwise it moves by `1`, or by one-tenth of the range if that is smaller.
- The wheel scrolls a pane by whole pixels—just like its scroll bars—carrying any fractional pixel
  to the next step, so content that stays in view is copied rather than redrawn. If a program has
  scrolled the pane to a fractional pixel, the first wheel step ends that. `scroll-extent` still
  scrolls where you specify. (own)
- A scroll bar moves a pane by whole pixels, even if the contents begin at a fractional pixel, so
  scrolling one line or page back undoes one line or page. Moving the bar of one direction no longer
  changes the position in the other direction; previously, a pane with only one bar jumped back to its
  beginning there. (own)
- The head of an unfilled arrow now has the size given by `:head-length` and `:head-width`;
  previously, it grew with the line thickness. (S, F) Do: Pass larger values if you want the old
  size with thick lines.
- Twenty columns of a text field are up to 20 pixels narrower with TrueType fonts.
- `gadget-value` of a text field or text editor now returns a fresh string instead of the buffer
  string, which changed with each key.
- Setting a new value on a text field or text editor ends what the user had begun: input-method
  text, a yank that `M-y` could replace, and a sequence of kills that form one kill-ring entry.
- An empty text from an input method removes composed text from a text field, a text editor, and the
  input editor; previously, it stayed after a cancel, and on SDL2 with X11 a committed text came
  after it.

## Input and gestures

- `immediate-sheet-input-mixin` now has an event queue, while event dispatch still handles events
  immediately. (S)
- Without multiprocessing, `event-read-with-timeout` delivers any timer that becomes due before the
  timeout expires.
- Timed waits and timers never expire early. Previously, they could end up to one kernel tick
  early (1 to 4 ms), and the event-queue clock lost precision over time: after ten days, a 7 ms
  timer fired immediately and a 7 ms wait took up to 66 ms.
- Numeric arguments such as Meta-5 repeat motion and deletion commands. (G)
- The input cursor is as tall as its line.
- A cursor whose `cursor-visibility` is `:off` is no longer drawn; previously, it appeared in dark
  gray (for example in inactive dialog fields). (G, S)
- A pointer gesture of type `:pointer-button` also matches a click and a hold.
- During a drag, the pointer uses the `:move` cursor.
- In-place mutations (`nconc`, `(setf car)`) to `*accelerator-gestures*` are not seen until the
  next `with-accelerator-gestures`. Do: Bind or push onto `*accelerator-gestures*` instead.

## Drawing and text

- Filled rectangles cover exactly the pixels whose center lies inside; a rectangle thinner than one
  pixel can vanish. (S) Do: Draw a line instead.
- An edge lying exactly on a pixel center rounds to the next pixel to the right or below on SDL2
  and in raster images, matching CLX. This applies to filled shapes, cleared areas, clipping
  regions, patterns, and text origins, so a rectangle from 0.5 to 8.5 covers pixels 1 to 8. (G)
- **Horizontal and vertical lines and axis-aligned rectangle outlines snap to whole pixels on SDL2
  and in raster images, as on CLX.** (G)
  - Before: A line of thickness 1 at an integer coordinate was two gray rows, a line of thickness 3
    had a gray row on each side, and drawing over a line in the background color left a gray trace.
  - Now: A thickness-1 line is one black row, and drawing over a line in the background color erases
    it completely. Positions are rounded (half rounds up), and non-integer line thicknesses and dash
    lengths are rounded too (to at least 1). A path with a slanted segment stays smooth as before,
    as does everything in a scaled pane.
- A pattern scaled to half its size shows the first of every two columns and rows on SDL2 and in
  raster images, matching CLX, rather than the second. (own)
- `medium-finish-output`, `medium-force-output`, and `with-output-buffered` now work on a pixmap's
  medium instead of signaling an error.
- Any pattern can now be used as a frame icon on SDL2 and CLX. Previously, an indexed pattern ended
  every SDL2 window and had wrong colors on CLX, where a stencil signaled an error.
- A `region-union` of areas is painted as one shape and recorded as one output record, so
  translucent overlaps are no longer darker. (S)
- Self-intersecting polygons have holes on SDL2 and in raster images, as on CLX.
- `draw-design` on a region intersection, region complement, or `compose-out` now respects the given
  `:clipping-region` instead of ignoring it. (S)
- `text-size` returns the width by which the cursor advances. (G, S)
- **Tabs advance to the next tab stop.** (G, F)
  Tab stops are spaced eight times the width of the digit `0` apart.
  - Before: `write-string`, `write-char`, and `format` wrote eight spaces for a tab, while
    `draw-text*` and text gadgets drew it as a glyph of the font (a box or nothing).
  - Now: `text-size` and `draw-text*` measure from the start of the string. Text on a stream
    measures from its left margin, including from the indentation in `indenting-output` and from the
    cell edge in a table. The tab stays one character in the text record and in copied text. Drei
    uses the same stops unless its view specifies others. `filling-output` still breaks lines only
    after spaces, whereas text wrapping with `:wrap*` breaks after both spaces and tabs.
  - Do: Remove any workaround that aligned columns after a tab or turned eight copied spaces into a
    tab. Pass `:break-characters '(#\space #\tab)` to `filling-output` if it should also break lines
    after tabs.
- **Text stays horizontal under rotated and mirrored transformations unless given a target or
  `:transform-glyphs`.** (G, S, F)
  - Before: Text direction also rotated, in 45-degree steps, and could change when text moved by a
    fraction of a pixel.
  - Now: Only the text position is transformed. With `:toward-x` and `:toward-y`, text runs
    directly toward the transformed target. This also holds for `draw-text` in an output record
    replayed in different coordinates or used as a design: text without a target stays horizontal
    there too, and a target is transformed along with the record.
  - Do: To slant text, pass a target (`:toward-x` and `:toward-y`), or pass `:transform-glyphs t`
    if its letters should also be scaled. If you define a `medium-draw-text*` method on a stream
    class, handle `nil` for `toward-x` and `toward-y` when text has no target; methods on a medium
    class always receive numbers.
- **An arrow that is shorter than its two unfilled heads stays inside its `:head-width`.** (own)
  Previously, half of the line around it lay outside.
- **`draw-text` and `draw-text*` also accept `:towards-point`, `:towards-x` and `:towards-y`,** the
  names in older CLIMs, for the same target. (G, F) Previously, they were ignored without an error, and
  the text was horizontal. Passing both spellings of an argument signals an error.
- **All lines of rotated text run in the same direction—that of the first line.** (own) Previously,
  each line rounded its own direction, so lines could cross.
- `filling-output` fills to 80 characters by default and does not split long words. (G)
- **`:fill-width` in `filling-output` specifies the line width rather than the right-edge
  coordinate.** (G, S, F)
  - Before: `:fill-width` specified the right edge, so indented lines were narrower by the
    indentation and all lines were narrower by the pane's left margin (5 pixels by default).
  - Now: `:fill-width` is measured from where the lines start, even when `indenting-output` is
    inside `filling-output`. `filling-output` now also works on ordinary character output streams,
    including string streams, where width is in characters rather than pixels; a stream wrapped
    around a pane still uses the pane's font metrics. (F) `indenting-output`, `formatting-table`,
    `formatting-item-list`, and `format-items` require an output recording stream and now signal a
    `type-error` naming `output-recording-stream` for an ordinary stream.
  - Do: If you previously passed the width of a pane, pass
    `(clim-extensions:stream-line-width pane)` instead. If you added an indentation to `:fill-width`,
    remove it.
- `:end-of-page-action :wrap` scrolls. (G; S goes back to the top)
- Slanted ellipses on CLX are now round, even small ones, so their pixels and those of clipping
  regions made from them change; previously, they had sides up to ten pixels long.
- **Bezier curves are now smooth and drawn completely, changing their pixels.**
  - Before: The line segments used to draw them were up to six pixels from the curve, and a curve
    going past its endpoint—or out and back along one line—could lose its tip or vanish.
  - Now: Curves are drawn smoothly and completely, and PostScript, PDF, and SVG emit the curves
    themselves.
- `:smaller` never makes a small text style larger, and `:larger` never makes a large one smaller;
  without another size, both are relative to the default text style.
- PDF, PostScript, and SVG now draw patterns and translucent inks. `:point` lines in PDF and
  PostScript are 1.5 times as thick as before, which is their correct thickness, and SVG text now
  renders at the size it is measured in.
- **`cursor-visibility` defaults to `:off` in a window of `open-window-stream`** unless you pass
  `:initial-cursor-visibility`, which had no effect before. Because McCLIM draws only the cursors of
  input lines and text fields, you see no difference. (G)

## Fonts

- A TrueType font named by family and face now accepts any size; previously, sizes other than 8, 10,
  12, 14, 18, 24, 48, and 72 signaled an error. `clime:font-face-scalable-p` now works on these
  fonts instead of having no method.
- TrueType font files are opened on demand, so the first window opens sooner.
- Character width is measured by its advance; previously, it was too small in italic styles.
- A character without a glyph renders as a question mark with a warning in PDF and PostScript
  instead of signaling an error.
- A PostScript document now embeds the `make-device-font-text-style` fonts its text uses;
  previously, they were only referenced by name, causing text to render in another font.
- **Stream text lines and text output records now use the full font height in PDF, PostScript,
  `:clx`, and `:clx-ff`.**
  - Before: A line's baseline sat below its tallest letter, so "one" stood higher than "One", and an
    underline (`:shape :underline`) sat below the baseline.
  - Now: Lines in PDF and PostScript are as tall as their font, matching screen output, so such
    lines now sit lower by up to the difference between the font ascent and the height of their
    letters. The same applies to multi-line strings aligned at top, center, or bottom with `draw-text*`, and to
    text output records. As a result, borders around text are taller, and `:shape :underline` sits
    at the baseline rather than below it. The same holds for windows using X server fonts (`:clx`)
    or `mcclim-fonts/clx-freetype` (`:clx-ff`).
- With `mcclim-fonts/clx-freetype`, a text style from `make-font-replacement-text-style` now pulls
  only missing glyphs from replacement fonts instead of taking all glyphs from another font.
- With `mcclim-fonts/clx-freetype`, a string using replacement fonts now has the combined width of
  all its pieces; previously, it had only the width of the last piece, causing following text to
  draw over it.

## SDL2

- **A click arrives after the pointer has jumped back into a window with a button held.**
  Previously, the next press was lost if the button was released without another motion, as
  `xdotool` and remote desktops can do. The pane now hears one motion at the new position.
- `pointer-button-state` of an event now includes all held buttons, matching CLX; previously, it
  held only one.
- A character pressed with Super or Hyper now produces key press and release events rather than text
  input, matching Control and Meta; Super+c in a text field no longer types `c`.
- A key release always follows its press, even when Alt or Control is released before the key.
- **Copy and paste now share text with other programs.**
  - Before: Copy and paste did not share text with other desktop programs.
  - Now: Control-C copies, Control-Y yanks, and the middle button pastes the primary selection (SDL
    2.26 or later), including in the Listener, text fields, and text editors. SDL copies the text at
    publication, so closing the pane or releasing the selection does not erase the desktop copy.
    Empty text and text containing a null character do not replace the desktop copy; a kill still
    puts the full text on the kill ring, so after a kill containing a null, Control-Y pastes the
    older clipboard text first and the next yank command brings back the kill. A paste from a slow X
    client can pause all SDL2 frames for a second per chunk; on timeout SDL takes over the
    selection, so the other program's copy is no longer available for paste.
  - Do: Use `:local-selection` for private data that should not be shared with other programs.
- The screensaver can now start. Do: Set `SDL_VIDEO_ALLOW_SCREENSAVER=0` in the environment to
  prevent it.
- Fonts follow the screen resolution, or 96 DPI; previously, resolution was fixed at 72 DPI.
- Windows send map and unmap events, and `bury-frame` works on X11.
- Any process can issue SDL2 requests, and errors are signaled in the requesting process.
- A failed X server request is logged instead of terminating the entire program.
- Menus are no longer managed by the window manager, matching CLX. A window's class is now the name
  of its frame, so window-manager rules matching the old name no longer apply.
- A window whose frame specifies no position is placed by the window manager.
- Without a window manager, closing a menu, dialog, or notice restores keyboard focus to the window
  that previously had it; previously, no window had focus and keystrokes were lost.
- `frame-state` becomes `:shrunk` when the user minimizes a window and `:enabled` when it is
  restored, matching CLX. `enable-frame` now restores a minimized window instead of having no
  effect.
- Windows open about 50 ms sooner on X11 because SDL no longer waits for each window change before
  showing the window.
- A window appears directly at the position specified by its frame rather than appearing at `0, 0`
  and then moving. Under a window manager, that position is for the outer window including its title
  bar (matching CLX) rather than for its contents.
- A top-level sheet that is already enabled when `sheet-adopt-child` attaches it to the graft is
  shown immediately, matching CLX; previously, its window stayed hidden until enabled again. Frames
  behave as before.
- `raise-frame` brings a window to the front without stealing keyboard focus, matching CLX; under a
  window manager, it previously took focus from the user's active window.
- The window manager constrains each window to its layout's minimum and maximum sizes, matching CLX;
  a frame whose panes have a fixed width can no longer be widened by the user.
- A program now exits cleanly while frames are still running in other processes; previously, it
  could hang.
- Making a request after the last port is destroyed signals `mcclim-sdl2::sdl2-loop-ended` instead
  of a plain error.
- Publishing a non-text object replaces any text the program previously placed on the clipboard or
  primary selection; previously, the older text was returned when text was requested. (X11)
- When `mcclim-sdl2` is loaded without CLX, `find-port` and `run-frame-top-level` without a server
  path now default to SDL2 instead of reporting that no backend is loaded. With both loaded, CLX
  remains the default.

## CLX

- A program that has pasted from another program can now destroy its port without a memory fault.
- Pasting between windows prefers UTF-8 even if the owner lists Latin-1 first. Copying text outside
  Latin-1 no longer offers `STRING` or sends replacement characters.
- When the X connection is lost, running frames receive a single `climi::frame-port-terminated`
  error (even if a command is currently drawing) and can exit, while non-running frames are
  disowned; previously, a frame waited forever.
- A pane that draws after another pane in the same window without an intervening repaint now shows
  all of its output; previously, it could be clipped at the other pane's edges. The same applies to
  `copy-area` targeting a pane and to a second medium on a sheet.
- **A program can exit while its frames are still running.**
  - Before: The program could wait forever on exit—in about 1 of 100 exits while drawing.
  - Now: Ports shut down first, so further requests do nothing and `pointer-position` returns no
    position. Port shutdown delays exit by at most two seconds, or four seconds if a process other
    than the main one calls `exit` (for example if the server does not answer). A frame that calls
    `exit` leaves its top level first, without that limit.
- A top-level sheet that is already enabled when `sheet-adopt-child` attaches it to the graft
  appears directly at its position instead of appearing at `-5, -5` and moving. Frames behave as
  before.
- A window whose width and height both change is laid out once; previously, it was laid out with the
  new width and old height in between.
- The window manager receives a new layout's size limits immediately; previously, it kept the old
  limits unless the window changed size.
- Pixmaps of garbage-collected patterns are now freed.
- Clipping to a rectangle covers the same pixels as filling it.
- A line whose first pixel inside a clipping region lies just past its bounds is shown immediately
  (for example, a thickness-1 line at 20.5 with a clip starting at 21); previously, it appeared only
  when the whole pane repainted.
- A program can resize its window to any size, even under a window manager that enforces limits.
- Text can now be drawn at any size. Previously, a character larger than about 256,000 pixels (for
  example at size 430) signaled an error, as did `mcclim-freetype` starting at about 64,000 pixels.
- A frame can now have a calling frame on a different port, such as an SDL2 port; previously, that
  signaled an error.
- **Large clipboard texts now transfer completely in both directions.**
  - Before: Pasting stopped silently after 256,000 bytes, and copying about 262,200 bytes or more to
    another program signaled an error in the event process.
  - Now: Large transfers complete. A paste from a program that does not answer or stops mid-transfer
    times out after ten seconds and returns no text, or signals an error with `:errorp t`;
    `clime:selection-error-failure` reports the reason, such as `:timeout`.
- When the screen changes size, `graft-width` and `graft-height` update accordingly (on SDL2 as
  well), and new content-sized windows, menus, and dialogs respect the new size. Open windows and
  dialogs stay where they are; an open menu moves back onto the screen. A method on
  `note-sheet-region-changed` specialized on the graft class is notified of the change.
- An unknown pointer cursor name now displays the arrow cursor and emits one warning on both CLX and
  SDL2; previously, CLX kept the previous cursor and SDL2 logged every time. SDL2 now supports all
  CLX cursor names, such as `:lower-right` and `:scroll-up`, listed in
  `clim-backend:*pointer-cursor-names*`.

## Threads

- Frames may be started and ended concurrently in multiple processes.
- `clim-sys:destroy-process` does nothing if the process has already ended, or ends at that moment.
  Previously, it signaled an error.
- A predicate passed to `event-peek` may itself access the queue. If the head changes, the predicate
  may run again.
- An input history no longer holds its lock while comparing entries or testing what to yank. The
  comparison or test may run again if another process modifies the history.
- Changing a stream's text style, foreground, or output history takes effect across all processes.

# Part 3: new functions and options

All symbols are in `CLIM` unless another package is named.

- **`clim-extensions:keyboard-event-repeat-p`** returns true for a key press generated by holding a
  key down. (own) It is also true for the first press of a key that was already held down before the
  window received keyboard focus; SDL2 can report this only on X11, not on Wayland.
- **`clim-extensions:sheet-wants-key-events-p`** (own)
  When a pane's method returns true, SDL2 delivers key press and release events even for keys that
  arrive as text, followed by the text as a `window-ime-commit-event`; the key name and character on
  a press can reflect another keyboard layout. CLX has no text input, so the letter arrives in the
  press event there. Do: On SDL2, take letters only from the text events.
- **`clim-extensions:port-discard-composition`** cancels text that an input method has begun
  composing. (own)
- **Setters that update the display immediately:** `(setf gadget-label)`, `(setf pane-foreground)`,
  `(setf pane-text-style)`, `(setf stream-output-history)`, `(setf gadget-active-p)`,
  `(setf gadget-orientation)`, `(setf displayed-output-record-ink)`,
  `(setf clim-silica:gadget-editable-p)`, `(setf clim-silica:gadget-columns)`, and
  `(setf clim-silica:gadget-lines)`. (own; Genera stores the value)
- **Line wrapping in text editors:** pass `:end-of-line-action :wrap*` to enable wrapping (it is off
  by default). (own)
  - A line wider than the view is displayed across multiple visual rows, breaking after spaces and
    tabs—and inside a word only if the word is wider than the view. Wrapping adds no newlines to the
    underlying text, so `gadget-value` and copied text remain free of inserted line breaks.
  - Up and down movement keys move by visual rows while preserving the column; start-of-line,
    end-of-line, and kill-to-end-of-line keys operate on logical lines of text.
  - `:row-count-changed-callback` is called with the gadget and the new row count whenever the
    displayed row count changes (after a keystroke, paste, new value, width change, or text-style
    change). As with other callbacks, a method on the generic function
    `clim-extensions:row-count-changed-callback` also receives the client and id.
    `(clim-extensions:gadget-row-count gadget)` returns the current row count.
  - A gadget with this callback does not request more space on its own; the program sets the height
    (including inside the callback), and the cursor stays in view. Do: Set the initial height
    yourself, because empty text has one row and triggers no callback, and update the height again
    when changing the text style, because rows become taller even if the row count stays the same.
- **Faster first-window startup on SBCL:** McCLIM retains precomputed dispatch code that SBCL would
  otherwise compile when opening the first window, using internal SBCL functions. (own) Do: To
  disable this, run `(pushnew :mcclim-without-kept-dispatch-code *features*)` before loading McCLIM.
- **Replacing scroller contents:** `(setf (silica:pane-contents scroller) pane)` displays `pane`
  from its upper-left corner; `pane` must not already have a parent. The previous contents can be
  restored later with anything written to them in the meantime, and if a named pane is added or
  removed, `frame-current-panes`, `frame-standard-output`, and `frame-standard-input` are recomputed
  as for a layout change. (own; Franz stores the value)
- **`(setf silica:scroller-pane-vertical-scroll-bar)`** and
  `(setf silica:scroller-pane-horizontal-scroll-bar)` accept a scroll bar (which then scrolls the
  contents) or `nil` for none, and update the display immediately. (own; Franz stores the value)
- **`window-label` and its setter** access the label of a pane created with `:label` or the title of
  a window. Setting a new label updates the display immediately; a pane with neither stays
  unchanged. (own; on Genera it is always `nil`)
- **`(setf frame-state)` and `(setf viewport-viewport-region)`:** `(setf frame-state)` calls
  `enable-frame`, `disable-frame`, `shrink-frame`, or `disown-frame`, and
  `(setf viewport-viewport-region)` scrolls to the upper-left corner of the region. (own)
- **Pointer accessors:** `silica:pointer-x-position`, `silica:pointer-y-position`, and their
  `native` counterparts read and move the pointer; `(setf stream-primary-pointer)` assigns a stream
  another pointer. (G, F) Do: To change both coordinates in a single move, use
  `(setf (pointer-position pointer) (values x y))`.
- **`silica:sheet-cursor`** and its setter alias `sheet-pointer-cursor`, and
  `silica:sheet-grabbed-pointer-cursor` controls the cursor while the sheet has grabbed the pointer.
  Both setters work even before a sheet is in a window. (G, F)
- **`silica:port-frame-managers`** and its setter access the frame managers of a port. (G)
- **`:palette` on `find-frame-manager`** finds or creates a frame manager with that palette. (F)
- **Frame colors and text style:** `make-application-frame` accepts `:foreground`, `:background`,
  and `:text-style`, and `frame-foreground`, `frame-background`, and `frame-text-style` have setters
  that update the display immediately. Menus and dialogs of the frame follow. (S, F)
- **Pane `:text-style` option:** `:text-style` now also accepts a list such as `'(:serif :roman 14)`,
  matching `(setf pane-text-style)`. (F)
- **Frame `:command-table` shorthand:** `(:command-table name)` is shorthand for
  `(:command-table (name))`. (F)
- **`graft` of a frame** now returns the graft while the frame's panes are being created;
  previously, it returned `nil`. (F)
- **Per-layout pane sizes:** an entry in `:layouts` can end with size overrides such as
  `(a :height 40)`, giving pane `a` that size in that layout and restoring its own size in the next.
  (F)
- **Pattern and pixmap labels:** buttons and label panes now draw a pattern or pixmap used as a
  label. (F)
- **Last line of a page in PostScript and PDF:** the final line is printed even without a trailing
  newline; previously, it moved to the next page, and that of the last page was lost. (F)
- **`draw-text` and `draw-text*` accept a character** as the specification states; previously,
  passing a character signaled an error. (F)
- **A character that a TrueType font lacks is always a box.** Previously, one behind the last range
  of the font, such as an emoji, had the width 0 and could not be seen.
- **Lines thinner than one device unit** are drawn one device unit wide, and their output records
  now match that width so redisplay leaves nothing behind. (F)
- **A recorded line in the unit `:point` keeps its thickness in points.**
  - Before: Its thickness became pixels of the window that recorded it, so a line of 6 points from a
    window of 96 dots per inch was 8 units thick in PostScript and PDF.
  - Now: It is 6 units thick there, and the line style of the record still has the unit `:point`.
  - Do: Nothing, unless your program reads the thickness of recorded lines as pixels.
- **`outlining` draws only its outline.**
  - Before: Any area inside `outlining`, `raising`, `lowering`, or `bordering` not filled by its
    child pane was drawn black or with the background given to `outlining`.
  - Now: Unfilled interior space takes the surrounding background instead (Franz enlarges the inner
    pane instead).
- **Aliases for the `(:bold :italic)` text-style face:** `(:italic :bold)`, `:bold-italic`, and
  `(:bold-italic)` are now accepted as on Genera.
  - Before: In PostScript and PDF, the other three forms rendered as roman.
  - Now: All four produce the same text style, and `text-style-components` always returns
    `(:bold :italic)`.
  - Do: If your program adds custom fonts to `mcclim-truetype:*families/faces*`, use the key
    `(:bold :italic)`, because an entry under `(:italic :bold)` is no longer found.
- **Unmapped text styles emit a warning in PostScript, PDF, and SVG.** Text is still drawn in
  another font, and `text-style-mapping-exists-p` returns `nil` for it in PostScript and PDF. The
  CLX port using X server fonts still signals an error for an unknown face.
- **`:output-record` on a stream pane** accepts a class name or class as in the specification, as
  well as an existing output history. The pane now sets the history's stream, whereas previously the
  first `window-clear` signaled an error. (S, F)
- **Drawable prompts in `accept-values-command-button`:** the prompt can be a form that draws the
  button, as in the specification. It runs when the button is drawn with the stream variable bound
  to the button's stream rather than when the body runs; previously, it was evaluated immediately and
  had to return a string or function (forms that return one of those and draw nothing still work as
  before). (S, F)
- **Failed first display of an inline dialog:** a dialog within a pane whose first display fails now
  leaves no gadgets behind on the pane.
- **`menu-choose-from-drawer` includes all drawer output,** including a final line without a newline;
  previously, that line was omitted and excluded from size calculations, and `with-room-for-graphics`
  writes in such a line. (F)
- **The body of `accepting-values` reruns after every field change and command button,** as in the
  specification, so drawings and text follow field values. (S)
  - Before: Only the modified field itself was redisplayed.
  - Now: The whole body reruns after each field change and command button, and runs twice with
    `:resynchronize-every-pass` or after a button with `:resynchronize`. The body must be able to
    run at any time.
  - Do: Compute expensive work outside the body or cache it between runs, because slow code in the
    body is felt on every change—and on every keystroke in a text gadget.
- **Gadgets inside a cached `updating-output` body keep their identity when moved,** including
  inside a table.
  - Before: The gadget was recreated on each table redisplay, losing focus and state; with
    `:align-prompts`, a dialog text gadget was removed after the first change and typing into it
    failed.
  - Now: The same gadget is preserved, so in a dialog a text gadget keeps its cursor and selection
    when another field changes. A gadget is still recreated if it has a border and preceding text on
    its line changes height.
- **Radio boxes and check boxes in dialogs render their type's `:printer` output,** as in Franz,
  including drawings. (F)
  - Before: They displayed only the choice names, and `:background`, `:foreground`, and
    `:text-style` on the view applied only to the surrounding space.
  - Now: The printer draws in the button's foreground, and the buttons inherit `:background`,
    `:foreground`, and `:text-style` from the view. Option panes (F) and list panes (own) display
    printer drawings as well.
- **Non-string names in option panes** are displayed as printed, matching list panes; previously,
  `:name-key identity` with numbers or symbols caused layout and every repaint to fail.
- **A dialog can finish with a default value outside its field's type** as long as the user leaves
  it untouched, matching `accept` outside a dialog—including `:default nil`, as in Franz. (F)
  - Before: The label turned red and the dialog could only be canceled.
  - Now: The dialog can be accepted with that default; fields without a default must still be
    filled, and anything the user types is validated as before.
  - Do: Check for `nil` if your program requires a value, or omit `:default`.
- **A dialog that cannot finish now explains why.**
  - Before: Invalid fields only turned red.
  - Now: A message line appears above the buttons naming the first invalid field (such as "Number:
    a value is missing") until that field changes, and the field scrolls into view and receives
    keyboard focus if it accepts key input. A method on `display-invalid-queries` replaces this
    behavior.
- **`:text-style` and `:label` in `menu-choose`:** `:text-style` can be a list, and its family is
  used for the items (previously they were always sans serif). `:label` can be a list of the label
  text and `:text-style`. (F)
- **`:orientation` on a slider view** now takes effect in dialogs. (F)
- **`present` accepts a view just as `accept` does:** a class name, or a list of a class name and
  its options. (F)
- **`stream-set-cursor-position`** now works on the stream of `accepting-values`. (F)
- **An option pane without `:items`** can now be laid out instead of signaling an error. (F)
- **`:label` on an option pane** is accepted and stored as its `gadget-label`, though not displayed.
  (G, F)
- **Grafts can create pixmaps and host menus:** `with-output-to-pixmap`, `allocate-pixmap`, and
  `with-sheet-medium` now accept a graft like any sheet, and a graft can be the associated window of
  `with-menu` and `menu-choose`; previously, all of these signaled errors. (S, F)
- **`:key` and `:test` on `format-graph-from-root`** act as `:duplicate-key` and `:duplicate-test`
  of `format-graph-from-roots`. (G, F)
- **`:store-objects nil` in `format-graph-from-root` and `format-graph-from-roots`:** graph nodes do
  not retain your objects once the graph is drawn, and `graph-node-object` returns `nil`. (G, F)
- **Setters that store values:** `(setf pane-name)`, `(setf frame-name)`, `(setf graph-node-object)`,
  and `(setf cell-min-width)`.
- **Callbacks:** a callback can be a list of a function and additional arguments, and
  `command-callback` runs a function as a command of the frame. (F)
- **Gadgets:** `gadget-current-selection`, `bulletin-board`, `:show-as-default`, and `iconic-view`.
  (F, S)
- **Bitmap files:** `(write-bitmap-file pathname array &key designs format)` writes a bitmap and
  `(make-bitmap-file-from-pattern pathname pattern &key format)` writes a pattern. The default
  format `:bitmap` for writing and reading is now X11 bitmap format (previously unreadable), while
  other files are still read by that default as before. (F)
- **`palette-full-palette` and `palette-full-color`** read slots of the `palette-full` condition.
  (F)
- **Focus:** `:focus-in-callback` and `:focus-out-callback` on text fields and text editors, plus
  `note-sheet-gain-focus` and `note-sheet-lose-focus`. (F)
- **Command timers:** `(clime:make-command-timer frame command :delay 1 :interval 5)` runs a command
  on a running frame after an initial delay and then repeatedly at each interval, returning a timer
  that `clime:delete-timer` stops. (G, F) The name and arguments follow Genera and Franz CLIM, while
  the lifecycle rules are our own: a stopped timer runs nothing further (including any already
  queued command), ending the frame stops its timers, at most one command per timer is queued at a
  time, and a disabled command is skipped while the timer keeps running.
- **Commands arriving from timers or other processes wait while the user is typing a line.** (F)
  - Before: A command from a timer, `execute-command-in-frame`, or `execute-frame-command`
    interrupted the input line and discarded the typed text.
  - Now: Such commands wait until the line has been read or becomes empty again (so a clock pauses
    while a line is half typed). Part 1 describes what menus, buttons, and keys do.
- **A method on `read-frame-command` may specify `&key` alone,** without `stream`; previously, it
  failed to load. (F)
- **Package `CLIM-SILICA` (nickname `SILICA`):** exports 49 names for ported code, such as
  `silica:standard-sheet`, `silica:pane-contents`, and `silica:viewport-contents-extent`. (G, F)
- **Progress:** `noting-progress`, `note-progress`, and `dolist-noting-progress`. (G)
- **Activities:** `activity`, `activity-frame`, and `start-application-frame`. (G)
- **Palettes:** `make-palette`, `frame-palette`, `add-color-to-palette`, `find-named-color`, and
  `make-dynamic-color`. (G)
- **Histories:** `*kill-ring*`, `make-presentation-type-history`, and `yank-from-history`. (G)
- **Drawing:** `draw-bezier-curve*`, `draw-regular-polygon*`, `draw-triangle*`, and `draw-pixmap`.
  (G) Borders accept `:line-dashes` and `:border-color`; item lists accept
  `:equalize-column-widths`.
- **Frames:** `iconify-frame`, `deiconify-frame`, `relayout-frame`, and
  `frame-manager-select-file`. (G)
- **Dialogs and input:** `with-accept-help`, `suggest`, `display-invalid-queries`,
  `hierarchical-menu-choose`, `catch-abort-gestures`, and `:auto-activate` for `expression`, `form`,
  and `command-or-form`. (G, S, F)
- **Pointer documentation:** `frame-pointer-button-documentation`,
  `frame-modifier-key-documentation`, and `frame-menu-translator-documentation`. (F)
- **Colors:** `clime:design-equalp` compares two designs by their contents. (own)
- **Classes used across multiple processes:** `clime:prepare-classes` prepares your own classes that
  do not inherit from CLIM classes before multiple processes use them. (own)
- **Light systems:** `mcclim/light-clx` and `mcclim/light-sdl2` load a single display backend with
  fonts and icons; you can load `mcclim` afterward for the full set of extensions.
- **Saved images:** `mcclim/prepare-image` no longer pulls in the full `mcclim` system. Without
  preparation before saving, SBCL recompiles generic-function dispatch code when the first window
  opens on every startup. (own) Do: Load your program first, then prepare it before calling
  `save-lisp-and-die`:

  ```lisp
  (asdf:load-system "mcclim/prepare-image")
  (clime:prepare-for-save :server-path '(:clx-ttf) :frame-class 'my-frame)
  (sb-ext:save-lisp-and-die "my-program.core")
  ```

  The second line opens two internal windows and then one window of `my-frame`, moves the pointer
  into each and back out, and closes them, so it requires a display. Calling it without arguments
  requires no display but helps less. Milliseconds from opening the port until the first window is
  shown:

  | Program | CLX | SDL2 |
  |---|---|---|
  | loaded, not saved | 357 | 373 |
  | saved without preparation | 368 | 407 |
  | saved after `(clime:prepare-for-save)` | 103 | 139 |
  | saved after the lines above | 8 | 47 |

  Medians of three runs on one laptop (Intel Core i7-8665U, SBCL 2.6.8), with an X server without a
  screen and without a window manager; for SDL2 with `'(:sdl2)`. The frame contains a text field and
  an application pane.
