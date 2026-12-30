# Which functions no test ever runs

Measured on 67fe685bc with SB-COVER, for Silex, `Toolkits/CLIM` and the backends. A function
counts as entered if any expression of its body ran in at least one of these:

- the unit tests and all property suites (seed 3111)
- conformance on clx, clx-fb, sdl2, svg, raster, ps, pdf, null and scripted (seed 3111)
- all replays on CLX and SDL2, and nine that concern windows once more with openbox on both

What of it nothing reaches at all is in [unreached.md](unreached.md). The full list is
`coverage-never-entered.tsv`, sorted by how likely a program calls the
function. Tier 1 is exported from CLIM or CLIM-SYS, 2 from CLIM-EXTENSIONS, 3 from
CLIM-BACKEND, 4 is internal and mentioned by an exported function, 5 is the rest. Within
a tier come first the names of which no method is entered at all.

## Share per module

| Module | Entered | Never | Share | Not measurable |
|---|---|---|---|---|
| Backends/CLX | 243 | 39 | 86% | 2 |
| Backends/CLX-fb | 11 | 2 | 85% | 0 |
| Backends/Null | 50 | 5 | 91% | 1 |
| Backends/PDF | 56 | 1 | 98% | 0 |
| Backends/PostScript | 132 | 12 | 92% | 0 |
| Backends/RasterImage | 20 | 0 | 100% | 1 |
| Backends/SDL2 | 198 | 32 | 86% | 0 |
| Backends/SVG | 58 | 5 | 92% | 0 |
| Silex/drawing | 292 | 15 | 95% | 2 |
| Silex/geometry | 433 | 48 | 90% | 0 |
| Silex/system | 49 | 8 | 86% | 0 |
| Silex/utilities | 43 | 13 | 77% | 0 |
| Silex/windowing | 502 | 14 | 97% | 3 |
| Toolkits/CLIM/builtin | 5 | 19 | 21% | 0 |
| Toolkits/CLIM/commands | 87 | 8 | 92% | 2 |
| Toolkits/CLIM/dialogs | 132 | 8 | 94% | 1 |
| Toolkits/CLIM/extended-input | 93 | 20 | 82% | 1 |
| Toolkits/CLIM/extended-output | 580 | 44 | 93% | 0 |
| Toolkits/CLIM/frames | 288 | 9 | 97% | 14 |
| Toolkits/CLIM/gadgets | 242 | 13 | 95% | 4 |
| Toolkits/CLIM/input-editor | 288 | 35 | 89% | 14 |
| Toolkits/CLIM/panes | 243 | 15 | 94% | 10 |
| Toolkits/CLIM/presentations | 259 | 25 | 91% | 0 |
| Toolkits/CLIM/system | 118 | 22 | 84% | 213 |
| **Silex** | 1319 | 98 | 93% | 5 |
| **Toolkits/CLIM** | 2335 | 218 | 91% | 259 |
| **Backends** | 768 | 96 | 89% | 4 |
| **All** | 4422 | 412 | 91% | 268 |

Never entered by tier: 84, 5, 8, 53, 262. The first measurement, on b0640600, had 3787 functions entered
and 749 never, 83%.

## Limits of the numbers

- Entered is not tested: a function counts even if no law looks at what it does.
- Inlined functions count as never entered, because their body runs in the caller. 20 are
  marked `inline` in the list. `curry` is never entered because it has a compiler macro.
- Readers and accessors from `defclass`, and functions that a macro writes, have no body of
  their own in the source. They are missing, or in the last column.
- A name in the list can be a default method that every class overrides, such as
  `text-style-size` on any object.
- "Mentioned by" and "examples" count names in the source, not calls. `event` is high up only
  because the word is common.
- What a replay reaches is missing if its process left no data. In the first measurement that were 14 of
  423 processes on CLX and 14 of 447 on SDL2; this time it was not counted.
- Two laws ran into their limit of two seconds, as measuring makes them slow:
  `commands.parser.line-round-trip` and `render.ellipse-outline-is-an-even-band`.
- The replays use the SDL2 port with software drawing, so what the plain SDL2 port has instead,
  such as its `realize-mirror`, is in the list.

Files that no run loads: the tests that PDF, PostScript and RasterImage bring along, the
examples of SVG, `medium-gl`, `medium-hw` and `plain-sheet` of SDL2, `bidi` and
`standard-keysym-rules` of CLX, `generate-metrics` of PostScript,
`Silex/geometry/region-bounding-rectangles`, `Silex/windowing/pixmap`,
`Toolkits/CLIM/utilities`, and `Silex/system/singleprocessing`, which is for a Lisp without
processes. The first three are tests that exist and that no script ran. `region-bounding-rectangles`, `pixmap`
and `Toolkits/CLIM/utilities` have been removed since.

## The fifteen gaps after this measurement

Besides whole functions, 904 branches never ran in functions that did. From both lists, by what a program
or a user meets first:

| | Gap | Now |
|---|---|---|
| 1 | `read-line` on a pane | It did not wait for a whole line. Mended; `read-line.*`, replay `read-line-on-a-pane` |
| 2 | Functions as spacings | Not called on the stream. Mended, with tests |
| 3 | `read-command` with input that does not parse | No fault; `read-command.*` |
| 4 | `request-selection`: refusal, timeout, `:errorp` | No fault; `selections` tests |
| 5 | `with-input-editing` with `:initial-contents` as an object | No fault; `input-editing.*` |
| 6 | A click on a possibility | No fault; replay `click-possibilities` |
| 7 | `menu-choose-command-from-command-table` | Order, dividers, functions and the answer were wrong. Mended; replay `command-table-menu` |
| 8 | Waiting for an argument without an interactor | No key left it, nor a dialog. Mended; replays `click-missing-arguments`, `abort-key-in-dialogs` |
| 9 | Dialogs: resetting a field to an object with its type, a completion in a pop-up view | The first had no fault. The view failed with a `:value-key`, showed a choice where there was none, and took `nil` from a closed menu. Mended; replay `dialog-objects` |
| 10 | List panes: Shift, the right button, the list of an option pane | No fault; replay `list-pane-clicks` |
| 11 | `draw-rectangles*` under a rotation | No fault; replay `rotated-rectangles` |
| 12 | The extent of a parent whose child changed | No fault; `ledger.propagate-output-record-changes.extent` |
| 13 | The extent of an outline with cut off corners | No fault; `ledger.extent-of-bevel-joints` |
| 14 | `draw-pixmap*` with a part of a pixmap | An error for a part from the right when it is recorded. Mended; replay `part-of-a-pixmap` |
| 15 | The wheel over a viewport, a press beside the thumb of a scroll bar | No fault; `ledger.wheel-over-a-viewport`, replay `scroll-places`. The wheel over an option pane has `option-pane-wheel` |

The figures above are from before these tests.

## The twenty after the first measurement

1. Output destinations: `invoke-with-standard-output` and `accept` for a stream, a file, PDF,
   PostScript and an image. Only the method for no destination is entered. Tests exist in three backends; loading them is the
   first step.
2. `stream-read-line` and `stream-peek-char` on input streams, that is `read-line` and
   `peek-char` on a pane. Tested now, by `read-line.*` and the replay `read-line-on-a-pane`.
3. `(setf radio-box-current-selection)`, which seven example files mention.
4. Check boxes: `check-box-selections`, `check-box-current-selection` and its writer,
   `radio-box-selections`, and the change of the value by a click.
5. `(setf gadget-min-value)` and `(setf gadget-max-value)` on sliders and scroll bars.
6. `(setf scroll-bar-current-value)` and `(setf scroll-bar-current-size)`.

   Items 3 to 6 have tests now, `layout.gadget.*` and `layout.setter.*`, and their faults are mended.
7. `draw-design` of an elliptical arc, a polyline, both kinds of Bezier curves, a transformed
   design, a compositum and an output record. Tested now, see [cover-drawing.md](cover-drawing.md)
   and [draw-design.md](draw-design.md).
8. `draw-arrow` and `draw-oval`, the ones that take points.
9. `format-graph-from-root`. Tested now, by `formatting.graph.one-root-*`.
10. `raise-frame`, with `raise-mirror` on CLX and SDL2.
11. `medium-copy-area` between two windows, between sheets, and from and to a recording stream.
12. `region-contains-position-p` for elliptical arcs, Bezier regions and the general rectangle.
13. `hierarchical-menu-choose`.
14. `process-interrupt`, `process-wait-with-timeout`, `restart-process`, `disable-process` and
    `enable-process`.
15. Selection of text and areas in the output, `builtin/output-selection`: 19 functions, the
    module with the lowest share.
16. `make-design-from-output-record`.
17. `accept` and `present` of a command table, and `accept` of a completion in a pop-up view.
18. The wheel over a viewport, `handle-event` of `viewport-pane`. Tested now.
19. `make-device-font-text-style`, with the PostScript fonts.
20. `frame-replay` and `reset-frame`.

The order is a judgement from the names and counts: first whole features that a program uses
directly. The functions themselves were not read for it.
