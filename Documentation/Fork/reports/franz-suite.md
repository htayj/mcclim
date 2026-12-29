# Running the Franz CLIM 2 test files on the fork

[franz-cases.md](franz-cases.md) lists what those tests exercise, from reading them. This report says
what happened when they ran on the fork. The files are those of
[Franz CLIM 2](https://github.com/franzinc/clim2/tree/6af41f1a6457ddcafbbde47939b432fe78453fdb/test)
at `6af41f1a`. None of their code is in this repository. Nothing here is a run of Franz CLIM.

## How they ran

A small driver loaded each file with stubs for the packages of Allegro and replaced the waits for a
person. The gallery and the benchmarks drew on raster images. After each step the driver compared the
picture with that of a full refresh. The frames ran on the null port and on the raster port.

| File | Ran | Not run |
|---|---|---|
| `test-suite.lisp`, gallery | 62 of 66 cases for graphics, regions, records, formatting, redisplay and presentations; its tables of region answers | 4 cases that only Allegro reads |
| `test-suite.lisp`, menus and dialogs | none | 18 cases. [franz-cases.md](franz-cases.md) has our cases for dialogs |
| `test-suite.lisp`, benchmarks | 37, one pass, for errors only; no time was measured | |
| `test.lisp` | 28 frames on both ports | 3 frames with panes of Motif |
| `postscript-tests.lisp` | 20, on a raster image, as PostScript and as encapsulated PostScript, drawn by Ghostscript | |

## Faults that were found and mended

| Seen in | Fault | Test |
|---|---|---|
| dialogs | A form as the prompt of a command button was evaluated too early, and its value was refused | `ledger.accept-values-command-button.prompt` |
| dialogs | The gadgets of a dialog that failed stayed on the pane | `ledger.accepting-values.failed-display` |
| menus | A menu was empty if its drawer did not end its line | `ledger.menu-choose-from-drawer.unfinished-line` |
| dialogs | A drawing in a dialog did not follow the fields | `ledger.accepting-values.drawing-follows` |
| dialogs | A dialog with a default of another type could not be ended | `ledger.accepting-values.default-of-another-type` |
| dialogs | A vertical slider was horizontal | `ledger.accepting-values.orientation-of-a-slider` |
| dialogs | The cursor of the stream of a dialog could not be set | `ledger.accepting-values.cursor-of-the-stream` |
| dialogs | `present` refused a view written as a list | `ledger.present-with-a-listed-view` |
| menus | `menu-choose` refused a text style written as a list, and items were always sans serif | `ledger.text-style-of-a-menu` |
| menus | The label of a menu could not have a text style | `ledger.label-of-a-menu` |
| gallery | An output history given to a pane got no stream, and `window-clear` failed | `ledger.output-record-of-a-pane` |
| gallery, frames | A text style given as a list was refused as a pane option | `ledger.pane-text-style-as-a-list` |
| frames | `(:command-table name)` was refused | in the frames of `Tests/ledger/franz-suite.lisp` |
| frames | A frame had no graft while its panes were made | `ledger.graft-while-panes-are-made` |
| frames | A slider without a value failed when it was drawn | `ledger.slider-without-a-value` |
| frames | A graft made no pixmap, and could not be the window of a menu | `ledger.pixmap-for-a-graft`, `ledger.menu-for-a-graft` |
| frames | A size for one layout, `(a :height 40)`, was refused | `ledger.sizes-behind-a-layout` |
| frames | A pixmap or a pattern as a label was refused | `ledger.labels-of-gadgets`, replay `draw-pixmap` |
| frames | An option pane without items could not be laid out | `ledger.option-pane-without-items` |
| benchmarks | A redisplay left pixels of lines of thickness 0 | `ledger.extent-of-the-thinnest-line` |
| PostScript | The face `:bold-italic` was an error on the screen and roman on paper | `ledger.bold-italic`, `ledger.documents.faces` |
| PostScript | `draw-text*` refused a character | `ledger.text-of-one-character` |
| PostScript | The last line of a page was lost or went to the next page, also in PDF | `ledger.documents.last-line-of-a-page` |

The last fault signalled nothing, and Ghostscript drew the pages without a complaint. It showed only in
the pictures.

The gallery cases for picking cells, for the four kinds of single box and for dragging are now the
replay `pick-and-drag`. The tests `ledger.checkerboard-of-empty-cells` and `ledger.picked-cell-is-updated`
needed no mend.

## Differences that stay

- Lines that touch at an end point intersect in the tables of Franz. On Genera they do not, and here
  they do not either. All other answers in the tables agree.
- `draw-pixmap*` is in `CLIM-EXTENSIONS`, not in `CLIM`.
- A border on the medium of a pixmap is an error. Output to a pixmap as to a stream is optional in the
  specification.
- `:drag-documentation` of a drag and drop translator, and `:scroll-bars` of a view, are not taken.
- `make-contrasting-dash-patterns` makes 9 patterns. Franz asks for 16; the specification wants 8.
- If the pane in `outlining` does not take all of the area, it keeps its size, and the rest has the
  background of what is around. Franz gives the pane the whole area.
- An unknown face is an error on Genera when the text style is made. Here only the port decides,
  because fonts have faces of their own, named by strings.
- `gadget-editable-p` is not in `CLIM`, on Genera neither.

## Open

- The raster port has no pointer. For that reason 2 frames and 2 benchmarks stop there. The 5 benchmarks
  for menus and dialogs need a window system and were not seen to work.
