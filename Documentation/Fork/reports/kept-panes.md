# Named panes are kept when the layout changes

## Note for applications

This holds for every change of the layout. When the class of a frame is defined again, a window
that is open follows the new definition only with `(:reinitialize-frames t)` in it, or when the
program calls `reinitialize-instance`. Without either it stays as it is, with the old panes and
the old layouts, and only frames made later follow, as on Genera. In Franz CLIM the next change
of the layout uses the new layouts, with the old panes. See the second list.

- The panes that `:panes` of a frame names are made once. `(setf frame-current-layout)` puts
  the same panes into the new layout, with their output, scroll position, text cursor and
  gadget values. Before, every change made new, empty panes. Code that relied on that has to
  clear them, for example with `window-clear`.
- A pane that is not in the new layout stays with the frame. Output to it is recorded and
  not drawn, scrolls the pane as usual, and its gadget values can be set. All of that is there
  when a later layout shows the pane again. `find-pane-named` and `get-frame-pane` look only at
  the panes in the present layout, so a program that writes to an absent pane keeps the pane
  itself.
- A pane with `:display-time t` is displayed again after the change if it is in the new
  layout, and one with `:command-loop` as after each command. With `nil` or `:no-clear` the
  output that is there stays. Franz CLIM also displays again a pane with `nil` that has a
  display function.
- Sizes that a program set with `change-space-requirements` last until the layout changes.
  Then the options that the pane was made with count again, as in Franz CLIM.
- The pane with the keyboard keeps it if it is in the new layout, and its focus callbacks are
  not called. Otherwise the query I/O pane of the frame gets it. Before, that pane got it at
  every change.
- What a layout form makes itself, such as `vertically` or a pane without a name, is made anew
  at every change, and so are the menu bar and the pointer documentation.
- After an error while a layout is built or gets its sizes, or if there is no layout of that
  name, the window shows the layout that it had, with the same named panes, sizes and keyboard
  focus. Before, it was left without panes. Panes without a name are made anew there too.
- `(setf frame-current-layout)` can be called from any process, without a binding of
  `*application-frame*`. While the frame runs in another process, its command loop goes on with
  the streams that it has.

For an open frame that follows a new definition of its class:

- A pane whose definition is the same stays as it is, with its contents. All panes were new.
- A pane given by its type, such as `:application`, stays also when options were added or
  changed. Only these are passed to `reinitialize-instance`. Sizes, borders, label and scroll
  bars of a stream pane follow the new definition, also when one of them is gone.
- A pane is made anew if its type changed, if another option is gone, because
  `reinitialize-instance` cannot take back a default, if it does not accept a changed option,
  such as `:end-of-line-action`, or if a form such as `(make-pane ...)` changed.
- Output to a pane that is gone from the definition is an error, as to any pane without a
  window.
- After an error in the new definition the window has its old panes and layouts and goes on.
  The error is signaled where the definition is evaluated, or in the process of the frame if
  that runs. Options of the frame, such as `:menu-bar`, have their old values again. An error in
  a layout that is not shown comes when the layout changes to it.

## Cause

`disown-frame-panes` emptied the list of named panes, which `generate-panes` calls before it
builds a layout. The constructor of the panes returns the list if there is one, so it never
found any.

Two flaws showed only when panes were kept: output to a pane outside the window signaled
"Sheet is not grafted", and a pane that came back had its text cursor at the top, so that new
text was drawn over the old.

A definition that was evaluated again made new panes too: the function that reinitialized the
old ones never got them. An error in it left the instance obsolete, so that the next access to
the frame signaled it once more. The panes are now exchanged after the instance is converted.

## Other implementations

| | A named pane that is in both layouts |
|---|---|
| CLIM on Genera (72.0) | No answer, see below |
| Franz CLIM (source) | The same pane: `find-or-make-pane-named` makes each one once, and a change of the layout disowns and adopts them |
| CLIM 2 specification, 28.2 | Not said outright. "The contents of each of the panes must be displayed to the degree necessary to ensure that all output is visible" presumes it |

On Genera `(setf frame-current-layout)` failed with "No applicable method for SHEET-PARENT with
arguments (NIL)". It was tried with two layouts of one application pane each, with the same
two panes in another order, with one more pane, with scroll bars and an interactor, and with a
text field; each on an enabled frame and on one that was not, and inside a running frame.

An open frame whose class is defined again, without a call by the program:

| | |
|---|---|
| CLIM on Genera (72.0) | It has the same pane, output and size as before. A frame made afterwards has the new width and the added pane. What a later change of the layout does is not known, as that failed |
| Franz CLIM (source) | Nothing is shown at once. `generate-panes` is a method of the class, so the next change of the layout uses the new layouts. The functions that make the panes are in a slot of the frame, so the panes and their definitions stay the old ones |

## Tests

Properties in `Tests/properties/robust/layouts.lisp`, all `layout.change.`, with nine planted
defects:

| Property | Checks |
|---|---|
| `panes-are-kept` | A frame that changes its layout has the same contents as one that does not, and its window looks as after a full repaint |
| `output-to-an-absent-pane-is-there-when-it-returns` | Text, tables, borders, presentations, clearing, scrolling |
| `text-cursor-stays-where-it-was` | Also after output while the pane is absent |
| `scrolled-pane-stays-where-it-was`, `size-options-go-back` | There and back |
| `keyboard-stays-with-its-pane` | In a running frame, with the focus callbacks |
| `display-function-runs-when-its-pane-returns` | Once for each return |
| `failed-change-changes-nothing` | An error in a layout form, in the size of a pane, or an unknown layout, in a running frame |

Properties in `Tests/properties/robust/redefinition.lisp` evaluate `define-application-frame`
again, also with an error in a pane, an option or the layout; six planted defects.
`layout.change.another-process-may-change-it` changes the layout of a running frame.

The replay `kept-panes` does the same with the pointer and the keyboard on CLX and SDL2.
