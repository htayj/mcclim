# app-audit: the in-tree applications after today's fixes

Branch `w/app-audit`, based on `6ba21bec`. Compared with the original tree
`c6dc3cef`.

- **Three toolkit defects are open. Applications that worked on `c6dc3cef` are
  affected and this branch does not fix them.** See "Open".
- **`scripts/gui-replay-all` fails on this branch because of them.** Five new
  cases, `app-clouseau`, `app-debugger`, `app-indentation`,
  `app-scrolled-origin` and `app-text-field`, pass on `c6dc3cef` and fail here
  until the toolkit is fixed.
- The layout regressions found in the examples are fixed: 26 files under
  `Examples/`.
- The ESA example could not start on either tree. It does now.
- `menu-choose.lisp` and `accept-values-macro.lisp` need no edit.

## Open

### 1. Output after a table in `indenting-output` is drawn over the table

The debugger draws the backtrace over the restarts. Clouseau draws "Specializer
usage" over "Effective slots", which makes the page of a class unreadable. The
`indentation` example draws its second table over the first.

`invoke-with-indenting-output`
(`Toolkits/CLIM/extended-output/text-formatting.lisp`, changed in `91e9a704`)
closes the text output record when it is entered and when it is left. The line
is cut in two, and the second part does not know the height of the table in the
first, so the next newline advances by one line of text.

- On leaving (Clouseau, debugger): confirmed for Clouseau. With the closing call
  at the end of the method removed, the overlap is gone. **That is not a fix:** the
  table then loses its indentation.
- On entering (`indentation`): read from the code and the picture, not tested by
  a change.

| Case | `c6dc3cef` | this branch |
|---|---|---|
| `app-clouseau` | passes | 301 overlapping pairs of texts |
| `app-debugger` | passes | 19 |
| `app-indentation` | passes | 2 |

### 2. A pane whose contents start at negative coordinates opens without their start

In `scroll-test-2` the pane "bam" has contents from -104,-104 and shows them from
0,0. The scroll bars are full, so the rest cannot be reached until the window is
resized.

Read from the code: `%layout-sheet` calls `allocate-space` and not `resize-sheet`
if the size is unchanged. The `resize-sheet` method of a stream pane also moves
the origin of its region to the start of the contents, and its `allocate-space`
does nothing. The viewport has called `%layout-sheet` since `894c9ac0`.

`app-scrolled-origin` passes on `c6dc3cef` and prints here:

    BAD BAM shows its contents from 0 0, they start at -104 -104

### 3. Text fields and text editors do not follow the window

In `list-test` the text field keeps its 360 pixels when the window is enlarged; on
`c6dc3cef` it grew. The text line and text area of `gadget-test` do the same.

`wrap-text-gadget-pane` (`Toolkits/CLIM/input-editor/gadgets.lisp`) puts the gadget
in a scroller with a minimum and a `:width` and `:height`, but no maximum. That is
rigid now. An application cannot override it: a `:max-width` on the text field
reaches the gadget and not the scroller. I tried this in `list-test`, without
effect, and took it out again. A maximum on that scroller should be enough; not
tested.

`app-text-field` checks it.

## Sizes without limits

A pane with only `:width` or `:height` is rigid. I searched `Applications/`,
`Examples/`, `Libraries/ESA/` and `Libraries/Drei/` and decided for each:

| Files | Resizing intended | Edit |
|---|---|---|
| borders-and-outlines, concurrent-draw, seos-baseline, seos-wrfg, timer-gestures, sheet-geometry, misc-tests, render-image-tests | yes | explicit limits |
| dragndrop, hierarchy-tool, method-browser, small-tests (list-test), stopwatch, tabdemo, town-example, views, accepting-values-test, ESA example | yes | `(+fill+ pane)` |
| gadget-test, modifier, traffic-lights, draggable-graph | yes | explicit maximum |
| puzzle | yes | `:compute` removed; it fixed the size of the pane inside the scroller |
| image-viewer | yes | limits in `change-space-requirements` |
| pixmaps | yes | height for the instructions, which were cut off |
| Clouseau, debugger, Fig, font selector, calculator | already right | none |
| minibuffers and info panes of ESA and Drei, checkers, drawing-tests | no | none |
| contents of a viewport (debugger 326, ESA, Drei) | not limited by the window | none |
| scroll-test, concurrent-grid, nested-clipping, indentation, flipping-ink, patterns-overlap | `:pane` fills the window | none |
| `menu-choose.lisp`, `accept-values-macro.lisp` 86 | same as `c6dc3cef` | none |

`(+fill+ pane)` is not enough around `lowering` or `spacing`: they offer the space
to a child that still has its own maximum. The limits belong on the scroller.

## Survey

Each application ran under its own Xvfb on both trees with the same script:
default size, larger, smaller, restored, then one or more commands where the
script had any. I read the pictures of those that differed.

### Regressions fixed here

| Application | Symptom |
|---|---|
| the "yes" rows above | grey space when enlarged, or the last pane pushed out of the window when shrunk |
| accepting-values-test | the options took half of the window |
| image-viewer | the image pane shrank to 100 pixels after a small image |
| text-transformation-test | the text gadget covered an option |
| bordered-output | centred contents went out of view |

### Intended differences

| Application | Difference |
|---|---|
| accepting-values-test, file-manager, bordered-output | items line up in columns, fewer in a row |
| Clouseau, debugger | tables in a section are indented |
| nested-clipping, names-and-icons | table spacing and column widths |
| dnd-commented | graphics start at the cursor |
| demodemo, checkers, label-test, drawing-tests | contents spread to fill a larger window |
| Fig, address book, menu-test, image-transform, dingus, colorslider, animation, text-size-test, slider-test, reinitialize-frame, drawing-benchmark, table-test, option-test, drag-test | contents fit a smaller window better, or are cut off elsewhere |
| calculator, font selector | all buttons and columns are visible |
| hbox-test | buttons overflow a window that is too narrow instead of overlapping |
| selections-test, sheet-geometry | the pointer documentation is visible |
| wrfg-test | the table is visible |
| flipping-ink | the pane is 2 pixels smaller, inside its border |
| misc-tests, "Empty Records" | the circle is at the left. An empty record used to widen the extent to 0,0. A bordered circle without an empty record is at the left on both trees |

### Noise or identical

Random or changing contents: listener, Clouseau of a list, scigraph, logic-cube,
graph-toy, functional-geometry, seos texts, text-gadgets. Identical: drei-gadget,
concurrent-text, coordinate-swizzling, homogenous, graph-formatting, patterns,
patterns-overlap, presentation-translators, tables-with-borders, unique-id,
summation, scigraph bars, scroll-test, tracking-pointer, stream-test. Menus and
own-window dialogs of accepting-values-test behave the same.

Climacs is not in the tree. Drei was run through its gadget only.

## ESA example

Not a regression. It passed `:scroll-bars` to `vertically`, which signals an error
on both trees. After that fix the first message signalled an error too, because
the frame has no interactor and ESA took the info pane for the minibuffer.

Not changed: ESA ends a key sequence when a modifier is pressed alone, so
C-x C-c works only if Control is held down. A comment in `esa.lisp` mentions it.

## Replays

"Before" is `6ba21bec` with the new cases.

| Case | Checks | Before | Now |
|---|---|---|---|
| `app-resize` | the panes of 14 applications keep their distance from the edges | fails: 13 stray, the ESA example opens no window | passes |
| `app-default-layout` | visible size of four panes, gadgets do not overlap | fails, 5 of 5 | passes |
| `app-image-viewer` | image and interactor stay visible | fails, image 100 pixels | passes, 565 |
| `app-esa` | extended command, abort, message, quit | fails, opens no window | passes |
| `app-clouseau`, `app-debugger`, `app-indentation`, `app-scrolled-origin`, `app-text-field` | the open defects | fail | fail |

Not covered by a replay, only by the survey: bordered-output, concurrent-draw's
second pane, dragndrop, draggable-graph, gadget-test, seos-wrfg, traffic-lights,
views.

## Runs

On the committed tree, `1f4db0c3`:

- `scripts/test`: exit 0. 2218 of 2218 checks pass, 87 warnings (baseline 87).
- `scripts/gui-replay-all`: **exit 1, 5 of 19 runs failed**: `app-clouseau`,
  `app-debugger`, `app-indentation`, `app-scrolled-origin`, `app-text-field`. All
  of them are the open defects. The 10 runs of the older cases pass.

On `c6dc3cef`, with the scripts and `Tests/gui` copied in: the same five cases
exit 0. There the text field is 592 wide in a window of 600, here 360.

On `6ba21bec`: `app-resize`, `app-default-layout`, `app-image-viewer`,
`app-clouseau`, `app-debugger`, `app-indentation` and `app-esa` fail.
`app-scrolled-origin` and `app-text-field` were not run there; the toolkit files
are the same on this branch.

One batch of the survey on `c6dc3cef` was killed by systemd-oomd with four
applications at a time and was repeated with two.

Not run: `scripts/properties`, other backends than CLX, and window managers. The
survey exercised commands only where its script had any; many examples were only
started and resized.
