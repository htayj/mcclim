# What the Franz CLIM 2 tests exercise

Source inspection of [Franz CLIM 2](https://github.com/franzinc/clim2/tree/6af41f1a6457ddcafbbde47939b432fe78453fdb/test)
at `6af41f1a`, against the fork at `29060c68`. The software there was developed by
the organizations credited in its [license](https://github.com/franzinc/clim2/blob/6af41f1a6457ddcafbbde47939b432fe78453fdb/LICENSE).
No Franz code, test data or captions are included here. The comparison is by
observable behaviour, not by name or by identical example. These are source
references, **not** results of running either implementation.

`C` = `test/test-clim.lisp`, `F` = `test/test.lisp`, `S` = `test/test-suite.lisp`,
`R` = `test/test-clim-tests.lisp`, `D` = `test/test-demos.lisp`. Numbers are
starting lines in that checkout. Adjacent variants with the same purpose share a
row. On the right, `ledger.*` is FiveAM under `Tests/ledger`, other dotted names
are under `Tests/properties` unless qualified. Bare replay names are directories
under `Tests/gui/replays`. **Part** means the test checks a component but not the
combination or observation named on the left. **Gap** means I found no counterpart
in the suites inspected. Neither is evidence of a product defect.

Most of S is an interactive gallery. A person compares pictures or tries to pick
an object. The driver in `test-driver.lisp` waits for input, sends commands,
gestures or callbacks, looks for presentations and waits for the frame to exit.
Finishing without an error is not a pixel comparison. Some gallery commands even
catch errors to print them in a cell. R drives a selection of S, including a run
with an R-tree history. The benchmarks are workloads, not pass thresholds.

## Frames, commands and controls

| Source | Behaviour | Fork check at the baseline |
|---|---|---|
| C10–34,48–109; F16–118,175 | Clear an interactor, append two tables, run a numeric command, insert a button in a bordered presentation; repeat with an icon, shared command table and changing layouts | **Part**: `ledger.command-changes-own-layout`, `kept-panes`, `commands.tables.model`, `table-then-text`; not the lifetime of the embedded button across the switch |
| C36–46,100–122; F262,356,375,425,610,990,1011 | Instantiate and quit mixtures of buttons, sliders, selection controls, scrolling text and constrained editors; fixed placement and graphical labels | **Part**: `layout.gadget.creation-calls-no-callback`, `layout.text-gadget.follows-the-frame`, `layout.label.holds-text`, `frame-limits`; not these combinations |
| F525–609,725; C56,105 | Batch changes in character and line units; mix physical sizes, proportions and fill; repeatedly select alternative layouts | **Part**: `layout.batch.resize-frame`, `layout.allocate.shares`, `layout.allocate.fill-surplus`, `layout.select.restores`; not the mixed-unit frame |
| C156–254 | Write, rename, display progress, bury/raise, reposition repeatedly and check native location, minimize/restore, continue and quit | **Part**: `ledger.progress-notes.display`, `ledger.position-sheet-carefully`, `bury-window`, `move-and-resize`, `minimise-restore`; sheet position is not a decorated shell coordinate |
| C273–308; F339–354 | Change availability of a command on a live frame, including commands used by translators | **Part**: `commands.enabled.model`, `commands.enabled.parser`, `ledger.genera-arguments.command-enabled`, `presentations.translators.cache-follows-changes` |
| C309 | A dynamically chosen manager wins even when the default server path changes | **Gap**: constructing a frame with an explicit manager is not this test |
| C323; S2236 | Open, expose, write to and close window streams; child and positioned sibling with scroll bars; change visibility | **Part**: `ledger.open-window-stream-cursor`, `ledger.window-tree`, `window-stream-cursor`; not the three related streams |
| C344 | Set four bounding edges in one multiple-value assignment | **Deliberate difference**: [immutability decision](../parity/synthesis/divergences.md#on-purpose); `bboxes.tex` also says bounding rectangles are immutable. `Tests/setf-star.lisp` tests multiple stores, not this setter |
| C354 | Define a presentation type inheriting string with its own history | Yes: `history-word` and `ledger.histories.by-frame-and-type` in `histories.lisp` |
| C380 | Run demos again on distinct ports | Disabled in C; not counted as a test. `port-reopen` checks reuse after closing instead |
| C397; F11,1077,1099; `test-buttons.lisp` | Text, patterned and multicolour labels, sizes, toggles, exclusive and multiple selection, orientations and initial choice | **Part**: `ledger.gadget-label-alignment`, `layout.setter.label`, `layout.colors.*`, `gadget-setters`; no complete label/box matrix |
| C255; F1029 | Repeatedly replace list and option items, then select values from the replacement collections | **Gap**: `layout.setter.gadget-setting` and `option-pane-wheel` do not establish this sequence |
| C414; F1143 | Read selection on both text gadgets and toggle editability | **Part**: `ledger.gadget-current-selection`, `layout.setter.editable`, `Tests/text-selection.lisp` |
| C419; F1161 | Set a radio or check group through `gadget-value`; the selection accessor must return the chosen button or list, also on the next change | **Gap**: the layout construction test checks callback silence, not agreement of the accessors |
| F610; `test-sliders.lisp` | Horizontal and vertical sliders with tick counts, range labels, displayed values, precision and quantization; drag and change callbacks | **Part**: `layout.gadget.slider-stays-in-its-space`, `layout.gadget.wheel-moves-a-slider-in-small-ranges`, `slider-wheel`; not all decorations or drag callbacks |
| F79,470,490,740–835,1064,1111 | Additional manual layout variants, moving a recorded gadget by erase/reinsert, different pointer cursors by pane | **Part**: `layout.compose.*`, `records.move-shifts-descendants-only`, `sdl2-pointer-cursors`; not an embedded control moved this way |

## Dialogs and input

| Source | Behaviour | Fork check at the baseline |
|---|---|---|
| S2088 | Independently identified, unlabelled integer queries in table cells keep edited values on rescan | **Gap**: `ledger.accept-values-pane.keys` tests one query; `layout.dialog.fields-keep-their-records` tests record retention |
| S2106–2221; R26; F843 | Change controls and redraw dependent geometry and colours, inline or in another window, with optional scrolling; repeatedly change a flag and colour and abort | **Part**: `app-draw-text-dialog`, `app-dialog-cancel`, `fields-shown-again`; not the drawing/field dependency |
| F122,630–723,972; S2222,2384 | Defaults for numbers, strings, truth values, choices and subsets; textual or gadget display, active states, buttons and nested dialogs with separate exits | **Part**: `app-emptied-field`, `app-sequence-default`, `app-two-prompts`, `ledger.accept-values-command-button.cache`, `fault-closed-caller`; not the full type/view matrix |
| S2226,2246,2276,2286,2354 | Place fields far from the origin; vary slider ranges, lists, read-only presentations, aligned prompts, printer, font and background | **Part**: `ledger.gadget-views-with-equal-colors`, `layout.colors.dialogs-take-them-from-the-calling-frame`, `app-scrolled-origin`; no matching read-only matrix |
| C446; F1182; S2430 | Lists and editors under different scroll policies in cells; resize a frame with several scrolled lists | **Part**: `layout.scroller.*`, `app-editor-overlap`, `app-resize`; not a per-control scroll-policy check |
| S2493 | Pick or cancel a file | Yes: `dialog-select-file` |
| C425 | Parse an unprefixed keyword and comma-separated subset; reject absent/unknown member and a bad subset element | `Tests/parity/genera/probes/accept.lisp`, `presentations.round-trip.keyword`, `.subset`, `presentations.rejects.other-names`, `input.completion.unmatched-text-is-refused`. **Difference**: Franz expects an empty subset from empty text. `presentations.round-trip.empty-subset` records rejection on Genera. Keep rejection |
| S1876,1885 | Parse a number and an integer sequence by both string entry points | **Part**: parity `accept.lisp` and `ledger.accept.string-stream`; the latter checks a delimiter, not an entire sequence |
| S1896,1944; R199 | Highlight translated thin, filled, outlined and compound presentations with different hit/highlight boxes; drag repeatedly to targets or blank space | **Part**: `presentations.translators.*`, `drag-outline`, `degraft-toolkit.drag-and-drop.grafted`, `tooltip-highlight`; not the full box matrix |
| S2424; R39 | Edit a form: help and introspection, clear, character/word/form and line motion, deletion, case, kill, paired insertion and abort | **Part**: `input.editor.commands-match-model`, `.sexp-commands-treat-a-list-as-one-thing`, `.insert-parentheses-puts-the-cursor-inside`, `.word-case-commands`, `input.accept-help.*`; not the interactive introspection sequence |

## Formatting, recording and redisplay

| Source | Behaviour | Fork check at the baseline |
|---|---|---|
| C362,369; S1537 | Wrap text at a character width on ordinary output and string streams; give lines a prefix | **Gap** on ordinary streams. `formatting.filling.*` uses recording streams; `ledger.genera-arguments.streamless-macros` binds standard output to a pane |
| S1515 | A presented string stays selectable in filled text at different break positions | **Gap**: breaking text alone does not check the presentation |
| S1211–1291 | Right-aligned numbers and styled headers by rows and columns, equal widths, split columns, inter-block spacing and equalization together | Yes for geometry: `formatting.table.rows-and-columns-align`, `.columns-equal-transposed-rows`, `.multiple-columns-keep-rows`; no styled-header image comparison |
| S1292–1361,1403 | Bordered nested tables, repeated negative-origin squares, empty alternating cells with zero spacing, mixed graphics and text after a prefix, offset preserved on refresh; rectangle, fill, shadow and underline | **Part**: `formatting.table.nested-tables-align`, `.graphics-start-at-the-cursor`, `.text-starts-at-the-cursor`, `formatting.border.*`, `table-then-text`; not the empty-square pattern or offset refresh |
| S1560–1727 | By row and column, combine a rectangle, circle overlap, negative origin, text plus graphics, border, drawing from cursor, measuring and framing text or graphics records, moving before writing | **Part**: `formatting.cell.fits-its-output`, `.minimum-size`, `formatting.table.graphics-align-at-the-bottom`, `Tests/properties/formatting/genera/mixed-cells.lisp`; not all pairings |
| S1378,1419,1435,1460,1487 | Vertical branch, multiple roots and shared classes, labelled graphical nodes, centring on/off in item lists, offset horizontal graph after refresh, cycles including self-links and cutoff depth | `formatting.graph.*` checks nodes, edges, spacing, duplicates, cycles, cutoff, cursor; `graph-separations` checks on screen. **Part** for embedding and refresh |
| S1135,1175 | Occlusion order on refresh; columns made by moving the cursor between writes survive repaint | **Part**: `records.replay-restores-cleared-canvas`, `.text-replay-equals-drawing`, `text-between-flushes` |
| S1142–1174,1192 | Pick overlapping circles and differently ordered rectangles; erase several presentations together without losing remaining marks | **Part**: `records.position-query-matches-brute-force`, `.erase-removes-one-shape`, `ledger.genera-arguments.erase-output-record`; not all topmost picks and multi-erase repaint |
| S1732; R82 | Pick a cell, increment its number, redisplay only affected output, repeat | **Part**: `redisplay.table.records-match-full-display`, `.table.image-matches-full-display`, `.only-changed-bodies-run`; not pick-to-update |
| S1751–1816 | Alternate disjoint/overlapping shapes; change the weight and size of an outline around an unchanged drawing | Yes for overlap and retention: `redisplay.flow.image-matches-full-display`, `.flow.image-without-overlap-check`, `.unchanged-text-looks-the-same` under `redisplay.text` for text |
| S1817,1839 | A border follows text growth and shrinkage; adding then removing descendants relays out a graph including its edges | **Gap**: `redisplay-shrinks`, `formatting.border.*` and `formatting.graph.*` check the parts separately |

## Drawing, printing and workloads

| Source | Behaviour | Fork check at the baseline |
|---|---|---|
| S136–237,624–669,705,845 | Refresh rectangles and circles before and after both rotation/scale orders; arcs, points, lines, basic and transformed shapes, Béziers | `drawing.shape.*`, `drawing.transform.*`, `records.replay-equals-drawing`, `ledger.draw-bezier-curve`; **part** for the exact transform/refresh combinations |
| S292–336,732,767 | Long plain, styled and coloured text, face/size changes, rotated text; scroll to negative coordinates | `drawing.text.*`, `drawing.options.text-style-merges-with-the-current-one`, `transformed-text`, `layout.scroller.shows-negative-contents`; **part** for long mixed styles |
| S375,421,485,542 | Cross-check region equality, point containment, region inclusion and intersection for pairs of sample shapes | Yes: `geometry.equality.*`, `.membership.*`, `.predicates.*` use explicit oracles instead of printed matrices |
| S675,884–1111 | Ink combinations, named colours, patterned shapes, line thickness/dashes/caps/joins, masking and layered designs | **Part**: `drawing.color.*`, `.design.*`, `render.dashed-line-is-its-dashes`, `line-joints`, `patterns-at-once`; not the whole named palette |
| S778,799,820,1112 | Copy and draw pixmaps, load images and display with clipping | **Part**: `ledger.draw-pixmap.record`, `draw-pixmap`, `ledger.read-bitmap-file.readers`, `drawing.clip.*`; not the same clipped files |
| C124; `postscript-tests.lisp` 77–241,293–392,614–733; `hpgl-tests.lisp` | Place records on pages, route to viewer/file/printer/buffer; pattern, line, ellipse, primitives, transform, replay, reserve graphics space, dashes and partial circle | **Part**: `drawing.backend.ps-agrees-with-raster`, `ledger.documents.*`. No HPGL or physical printer check |
| `postscript-tests.lisp` 393–613 | Text on rules, split string writes, large glyph placement, vertical alignment, table, nominal sizes, mixed baselines and anchor positions | **Part**: `formatting.text-size.*`, `drawing.backend.pdf-text-agrees-with-text-size`; not those PostScript baselines |
| S2504–2808,2811–3021 | Time recorded/unrecorded, transformed, thick, clipped, filled and patterned drawing, plain/styled/clipped text, scroll and refresh for text and graphics | **Part**: `Tests/speed/actions.lisp` measures shape drawing, writing, scrolling and repaint, not the full variant matrix or timing aggregation |
| S3024–3418,3477–3566 | Time hit search and highlight over shapes/text, simple/compound/graphic tables, graph, basic/graphic/compound updates and inline/window/compound dialogs | **Part**: same file measures pointer motion, clicks, tables, graphs and row updates; no equal dialog benchmark |

## Demo scripts and other fixtures

These are the actions driven by `test-demos.lisp`, not a claim that every
command available to a user of a demo is tested. Application-specific data,
external programs and native toolkit integration are not portable test oracles.

| Source | Behaviour | Fork check at the baseline |
|---|---|---|
| D6,22,68 | Pick tiles and scramble; zoom a map, describe objects, select waypoints, finish/delete routes and ask distances | **Gap** for these workflows; `presentations.translators.*` covers dispatch only |
| D81 | Listener command prefix, select a printer and dialog choice, help/abort, evaluate, clear history, draw far off screen, quit | **Part**: `listener-commands`, `listener-pathname-argument`, `listener-right-click`, `app-listener-function` |
| D111,128 | Run spinning, logo, polygon, circle and maze drawings; CAD setup, inspect outputs, refresh, clear, create and place components | **Part**: `drawing.*`, `fig-undo-redo`, `fig-right-click`; no CAD circuit workflow |
| D169,183 | Pick address entries; switch plot modes, interact with data and labels, drag, edit, change table size and data | **Part**: `app-address-book-cancel`, `app-scigraph-dialog`, `app-scigraph-types`; not these edits |
| D228,364,463 | Drive both colour coordinate sets; start and stop animation while changing faces and buffering; paint pixels after palette changes | **Part**: `drawing.color.*`, `dynamic-colors`; no equivalent interactive sequences |
| D254,309 | In two language variants, draw, clear, redraw, select, drag, describe, deselect and delete | **Part**: `fig-undo-redo`, `drag-outline`, `app-draw-text-dialog`; not both variants |
| D385 | Change class graph kind and depth; pick leaf, interior or root, describe/delete and redisplay twice | **Part**: `app-clouseau`, `app-clouseau-back`, `formatting.graph.*`; not graph editing |
| D434,443,453,479 | Open and quit status and process viewers; run custom recording examples then clear; sweep demo launches | **Part**: `fuzz-examples`, `app-scigraph-status-line`, `records.*`; not the same demo set |
| `simple-test.lisp`, `chess.lisp`, `color-ed.lisp`, `test-seeqfd.lisp` | Direct sheet event/repaint handling, square selection and external game state, colour controls, start a separate application and choose a database via presentations | **Part**: sheet properties, drag and colour checks; no external application or process equivalence |

Not covered here: menus, notification dialogs, pointer documentation and the
restricted input, presentation, view, composition, gesture and backend internals.
No judgement about these areas is implied. System declarations, package setup,
profiling machinery and demo preload lists are not behaviours of an application.

## Ordinary streams: where to draw the line

Use an ordinary character output stream when the contract needs only text. Do
not pretend a string stream records output. `Documentation/Specification/text-formatting.tex`
requires an output stream for `format-textual-list` and a stream for `filling-output`,
but an **output recording** stream for `indenting-output`. `table-formatting.tex`
requires recording for `formatting-table`, its parts, `formatting-item-list` and
`format-items`. Franz uses ordinary printing for lists, a stream wrapper for
filling, and records for indentation, tables and item lists (`clim/text-formatting.lisp`
332,363,383, `clim/formatted-output-defs.lisp` 11, `clim/table-formatting.lisp` 797).
The fork already checks textual lists on string streams in
`formatting.textual-list.matches-the-specification`; its two-item punctuation
follows the specification rather than the Franz special case. Its indentation
uses a text cursor; its tables and item lists use records. Keep these last three
operations for recording streams. Filling alone assumes a medium where the
contract does not require one.

## Follow-up checks

[franz-suite.md](franz-suite.md) reports runs of the gallery, the benchmarks, the frames and the
PostScript tests on the fork. Picking and updating a cell, the four kinds of single box and dragging,
above marked as parts, are now in `pick-and-drag` and
`ledger.picked-cell-is-updated`.

`Tests/ledger/franz-cases.lisp` adds one case each for replacing items before
making a choice in both pane kinds, editing independent unlabelled table cells,
growing and shrinking a bordered label, adding and removing a graph branch,
finding a presentation at successive wrap positions, and nested manager bindings.
The radio/check selection case belongs to `layout.gadget.box-value-is-its-selection`
in the separate gadget work. The border and presentation cases need real font
metrics: on the null medium text advances the cursor but has zero ink width.
The first border check there measured 10 both times. With raster metrics both
border checks and all 18 presentation checks passed in the comparison run.

`Tests/text-formatting.lisp` checks the ordinary-stream boundary above. Before
the fix all five checks failed: filling reached `after-line-break`, indentation
reached `stream-close-text-output-record` and the three table/list operations
reached `text-size`, each with no applicable method. On `6d72e05a` the focused
FiveAM suite passed 14 checks, none skipped. A subsequent test of the four
prefix policies exposed one difference: initially on and subsequent off still
requires a prefix after an explicit newline. The two paths now use the same
rule. A flush cannot add a break inside a word.

For comparison, reloading the two formatting files from `55f1fcc1a` and the new
wrapper test in the same disposable image gave 4 passes and 2 failures out of 6.
Tables agreed; on a standard encapsulating stream filling failed at
`after-line-break` and indentation at `stream-text-margins`. The first character
fallback instead produced different records for wrapped filling. With the
accessor forwarding in `fa6043db6`, select the fill protocol of the innermost
stream but keep the wrapper as the stream of the body. The test compares the
text and its bounds, not just whether the operation returned.

The final focused FiveAM runs passed 53 checks in `mcclim.ledger.franz-cases`
and 23 in `mcclim.text-formatting`. Neither skipped a check.

## Application checks

The following are runs of the fork, not of Franz. Each application shares its
source between the ledger and the GUI replay. The ledger enables null frames
but only adopts raster frames: raster has no native window to enable.

- `bordered-button` (`6d538551`): the same button in a bordered presentation
  executed a command before and after moving the record and after switching
  layouts twice. FiveAM passed 2/2. CLX and SDL2 exited 0. The moved and folded
  images differed by 127066 and 127416 pixels respectively; restoring the
  layout brought both differences back to zero.
- `overlapping-labels` (`66ee0124`): pick the visible label in a stack of
  equal-sized rectangles and circles, erase four presentations in one call,
  then pick again. Equal sizes avoid confusing stacking with the preference
  for a smaller target. FiveAM passed 2/2, including a miss in the gap. Both
  replays exited 0. Erasure changed 19994 pixels on CLX and 20370 on SDL2.
  The result matched a fresh drawing of the survivors and a crossing line
  exactly on both.
- `print-order`: cancelling a dialog called directly in the outer dialog body
  preserved the original stock. Changing the count from 2 to 5 grew the blue
  preview from 60 to 150 units; clicking the read-only stock presentation
  changed no pixels. A second dialog returned the defaults of the editor and
  list. CLX and SDL2 exited 0. `ledger.print-order` passed 3/3: the inline
  dialog loop on null, and the field bodies in an accept-values pane on null
  and raster. No full suite, warning gate, lint, window manager, benchmark,
  Genera or Franz run for these cases.

### A dialog opened by a dialog button could not be left

`scripts/gui-replay dialog-in-button cancel` and `ok`: click Proof in the outer dialog, then the exit
button of the inner one. Cancel and OK highlighted but did nothing, on CLX and SDL2.

Franz F703–723 opens a separate window from a command button and handles the inner abort. Our case
uses two panes in one window. CLIM II, Dialog Facilities (`dialogs.tex`, `accepting-values` and
`accept-values-command-button`), says to run the button body on a click and to return the values of
the dialog body on exit or invoke `abort` on cancellation. It does not prescribe a queue.

While an action of a dialog runs, other actions wait for its end. The exit buttons of the inner dialog
are actions too, so they waited for the button body, which waited for them. Now a dialog, or a frame,
that an action runs has actions of its own (`call-beside-av-actions` in `accept-values-mixin.lisp`).
A click in the outer dialog meanwhile is kept and done after the inner one. The laws
`robust.raster.dialog-of-a-button-ends` and `robust.raster.frame-of-a-dialog-button-has-its-own-dialogs`
nest dialogs in the pane and in windows of their own.

The display record of a field was found in the pane by its query identifier alone. A dialog inside
another one in the same pane, with an equal field, took the record of the outer field and showed none.
The identity of the record now has the dialog in it.

### Where the application checks stop

On an adopted raster frame, with `pane` an application pane, even
`(accepting-values (pane) nil)` needs the window title change at
`Toolkits/CLIM/dialogs/accept-values-macro.lisp:458`. In the inline test
`CLIM-BACKEND:SET-MIRROR-NAME` had no applicable method on the raster port
and top-level sheet, both setting and restoring the name. Adding
`(accept-values-resynchronize stream)` after the pane displayer in
`exercise-fields` also reached a missing `SYNTHESIZE-POINTER-MOTION-EVENT`
method on the raster port and `nil`. The raster check covers rendering the
fields, not running an interactive event loop.

Franz F1182 requests scroll bars separately on each view. The following
minimal view constructors both reported an invalid initialization argument
`:scroll-bars` in the null and raster checks:

```lisp
(make-instance 'text-editor-view :scroll-bars :vertical)
(make-instance 'list-pane-view :scroll-bars :horizontal)
```

On null, passing those view specifications as lists to `accept` inside
`accepting-values` failed the same way. The ordinary view constants do make
an editor and a list. Dialog-wide scroll bars are not a substitute for
independent scrolling. Treat this as an unsupported Franz extension, not
an assertion that the constructors must keep failing.
