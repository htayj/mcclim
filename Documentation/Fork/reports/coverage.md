# Which functions no test ever runs

Measured on b0640600 with SB-COVER, for Silex, `Toolkits/CLIM` and the backends. A function
counts as entered if any expression of its body ran in at least one of these:

- the unit tests and all property suites (seed 3111)
- conformance on clx, clx-fb, sdl2, svg, raster, ps, pdf, null and scripted (seed 3111)
- all replays on CLX and SDL2, and nine that concern windows once more with openbox on both

The full list is `coverage-never-entered.tsv`, sorted by how likely a program calls the
function. Tier 1 is exported from CLIM or CLIM-SYS, 2 from CLIM-EXTENSIONS, 3 from
CLIM-BACKEND, 4 is internal and mentioned by an exported function, 5 is the rest. Within
a tier come first the names of which no method is entered at all.

## Share per module

| Module | Entered | Never | Share | Not measurable |
|---|---|---|---|---|
| Backends/CLX | 210 | 53 | 80% | 2 |
| Backends/CLX-fb | 11 | 2 | 85% | 0 |
| Backends/Null | 49 | 6 | 89% | 1 |
| Backends/PDF | 52 | 4 | 93% | 0 |
| Backends/PostScript | 114 | 29 | 80% | 0 |
| Backends/RasterImage | 14 | 6 | 70% | 1 |
| Backends/SDL2 | 169 | 41 | 80% | 0 |
| Backends/SVG | 57 | 5 | 92% | 0 |
| Silex/drawing | 245 | 58 | 81% | 2 |
| Silex/geometry | 360 | 113 | 76% | 0 |
| Silex/system | 46 | 11 | 81% | 0 |
| Silex/utilities | 33 | 23 | 59% | 0 |
| Silex/windowing | 373 | 88 | 81% | 3 |
| Toolkits/CLIM/builtin | 5 | 19 | 21% | 0 |
| Toolkits/CLIM/commands | 83 | 11 | 88% | 2 |
| Toolkits/CLIM/dialogs | 104 | 12 | 90% | 1 |
| Toolkits/CLIM/extended-input | 91 | 21 | 81% | 1 |
| Toolkits/CLIM/extended-output | 465 | 74 | 86% | 0 |
| Toolkits/CLIM/frames | 248 | 24 | 91% | 14 |
| Toolkits/CLIM/gadgets | 209 | 37 | 85% | 4 |
| Toolkits/CLIM/input-editor | 262 | 38 | 87% | 65 |
| Toolkits/CLIM/panes | 227 | 18 | 93% | 10 |
| Toolkits/CLIM/presentations | 255 | 29 | 90% | 0 |
| Toolkits/CLIM/system | 105 | 27 | 80% | 208 |
| **Silex** | 1057 | 293 | 78% | 5 |
| **Toolkits/CLIM** | 2054 | 310 | 87% | 305 |
| **Backends** | 676 | 146 | 82% | 4 |
| **All** | 3787 | 749 | 83% | 314 |

Never entered by tier: 266, 49, 24, 99, 311.

## Limits of the numbers

- Entered is not tested: a function counts even if no law looks at what it does.
- Inlined functions count as never entered, because their body runs in the caller. 35 are
  marked `inline` in the list. `curry` is never entered because it has a compiler macro.
- Readers and accessors from `defclass`, and functions that a macro writes, have no body of
  their own in the source. They are missing, or in the last column.
- A name in the list can be a default method that every class overrides, such as
  `text-style-size` on any object.
- "Mentioned by" and "examples" count names in the source, not calls. `event` is high up only
  because the word is common.
- The replay `transformed-sheet` left no data on CLX: with SB-COVER its last step takes longer
  than the 30 seconds that the driver allows. Without it the replay passes.
- Of the processes that the replays start, 14 of 423 on CLX and 14 of 447 on SDL2 left no data,
  the one above included. Which ones the others are was not looked up. What only they reach is
  listed wrongly as never entered.
- The replays use the SDL2 port with software drawing, so what the plain SDL2 port has instead,
  such as its `realize-mirror`, is in the list.

Files that no run loads: the tests that PDF, PostScript and RasterImage bring along, the
examples of SVG, `medium-gl`, `medium-hw` and `plain-sheet` of SDL2, `bidi` and
`standard-keysym-rules` of CLX, `generate-metrics` of PostScript,
`Silex/geometry/region-bounding-rectangles`, `Silex/windowing/pixmap`,
`Toolkits/CLIM/utilities`, and `Silex/system/singleprocessing`, which is for a Lisp without
processes. The first three are tests that exist and that no script ran.

## Proposal: twenty to test first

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
18. The wheel over a viewport, `handle-event` of `viewport-pane`.
19. `make-device-font-text-style`, with the PostScript fonts.
20. `frame-replay` and `reset-frame`.

The order is a judgement from the names and counts: first whole features that a program uses
directly. The functions themselves were not read for it.
