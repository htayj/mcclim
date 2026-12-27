# Named panes are kept when the layout changes

## Note for applications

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
- When the frame class is defined again while its window is open, all panes are new, as before.

## Cause

`disown-frame-panes` emptied the list of named panes, which `generate-panes` calls before it
builds a layout. The constructor of the panes returns the list if there is one, so it never
found any.

Two flaws showed only when panes were kept: output to a pane outside the window signaled
"Sheet is not grafted", and a pane that came back had its text cursor at the top, so that new
text was drawn over the old.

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

## Tests

Properties in `Tests/properties/robust/layouts.lisp`, all `layout.change.`, with seven planted
defects:

| Property | Checks |
|---|---|
| `panes-are-kept` | A frame that changes its layout has the same contents as one that does not, and its window looks as after a full repaint |
| `output-to-an-absent-pane-is-there-when-it-returns` | Text, tables, borders, presentations, clearing, scrolling |
| `text-cursor-stays-where-it-was` | Also after output while the pane is absent |
| `scrolled-pane-stays-where-it-was`, `size-options-go-back` | There and back |
| `keyboard-stays-with-its-pane` | In a running frame, with the focus callbacks |
| `display-function-runs-when-its-pane-returns` | Once for each return |

The replay `kept-panes` does the same with the pointer and the keyboard on CLX and SDL2.
