# Functions that nothing reaches

From the 412 functions that no test enters, see [coverage.md](coverage.md): those that could be removed.
The first table, `make-regular-polygon` and three of the files have been removed since; the rest stays.

A name is in this list if it is not exported, is not in the specification, and no code in the repository
mentions it outside of its own definition or of another function in the list. The branches that are not
merged were searched too. It is a search for names: `funcall` of a name that is put together at run time
would escape it, and programs outside of the repository that use internal names were not looked at.

As a check the functions of the first table were cut out of a copy. `mcclim`, `mcclim-sdl2` and `mcclim/test`
build without an undefined function, and the ledger tests pass. The properties, the replays, the examples and
the applications were not run on the copy.

## Removed: 56 functions, 408 lines

| File | Functions | Lines |
|---|---|---|
| `Backends/CLX/drawing.lisp` | `clx-fill-tristrip` | 3 |
| `Backends/CLX/keysyms-common.lisp` | `modifier-keycode->keysyms` | 9 |
| `Backends/CLX/mirror.lisp` | `release-help-buffer` | 5 |
| `Backends/PostScript/font/afm.lisp` | `assert-whitespace`, `skip-until-delimiter`, `take-integer` | 14 |
| `Backends/PostScript/graphics.lisp` | `write-angle` | 2 |
| `Backends/SDL2/utilities.lisp` | `%poll-sdl2`, `sdl2-window` | 7 |
| `Silex/drawing/medium.lisp` | `graphics-state-line-style-border` | 4 |
| `Silex/geometry/region-utilities.lisp` | `%ellipse-position->angle`, `ellipse-cubic-bezier-points`, `make-pg-edge`, `segment-difference` | 63 |
| `Silex/geometry/space-requirements.lisp` | `bound-combine*`, `ensure-space-requirements`, `fill-req-combine*`, `fuse-space-requirements`, `make-legacy-space-requirement*`, `make-space-requirement*`, `maximize-bound`, `minimize-bound`, `null-space-req-p`, `size-req-combine*`, `space-requirement-combine*` | 90 |
| `Silex/geometry/transforms.lisp` | `transformation-transformator` | 33 |
| `Silex/system/dynamic-vars.lisp` | `allocate-dynamic-slot` | 8 |
| `Silex/utilities/utilities.lisp` | `2+`, `2-`, `protocol-predicate-name` | 6 |
| `Silex/windowing/standard-keys.lisp` | `compute-keyboard-event-character` | 2 |
| `Toolkits/CLIM/commands/commands.lisp` | `make-unsupplied-arguments` | 2 |
| `Toolkits/CLIM/extended-input/standard-gestures.lisp` | `make-activation-gestures`, `make-delimiter-gestures` | 20 |
| `Toolkits/CLIM/extended-output/output-record.lisp` | `output-record-offset-x` | 2 |
| `Toolkits/CLIM/extended-output/redisplay.lisp` | `append-output-record`, `output-record-cache-ok` | 14 |
| `Toolkits/CLIM/gadgets/concrete.lisp` | `generic-list-pane-scroll`, `generic-option-pane-text-size` | 10 |
| `Toolkits/CLIM/input-editor/editing-stream.lisp` | `scan-next-item` | 6 |
| `Toolkits/CLIM/input-editor/edward.lisp` | `edward-insert-input` | 3 |
| `Toolkits/CLIM/input-editor/parsing-conditions.lisp` | `input-contains-junk`, `input-parsing-error` | 5 |
| `Toolkits/CLIM/panes/composition.lisp` | `find-viewport-for-scroll`, `get-scroll-extent`, `grid-p`, `pane-border`, `restraining-pane-p`, `table-pane-p` | 21 |
| `Toolkits/CLIM/presentations/presentation-types.lisp` | `map-over-lambda-list` | 8 |
| `Toolkits/CLIM/presentations/typed-input.lisp` | `input-context-cont`, `make-fake-input-context` | 9 |
| `Toolkits/CLIM/system/internal-buffer.lisp` | `map-over-lines-with-slides`, `mark-visible-p`, `smooth-warp-line` | 52 |
| `Toolkits/CLIM/system/utilities.lisp` | `parse-method` | 10 |

`bound-combine*`, `size-req-combine*` and `fill-req-combine*` are used only by others of the list.
`parse-method` in `Toolkits/CLIM/system/utilities.lisp` has a namesake in a file that is never loaded.
`graphics-state-line-style-border` and `pane-border` go with their generic functions, and
`transformation-transformator` with its comment, which says itself that it is used nowhere.

## To be decided: 11 functions, 41 lines

| File | Functions | Lines |
|---|---|---|
| `Backends/SDL2/keyboard.lisp` | `sdl2-grab-keyboard`, `sdl2-text-input-active-p` | 5 |
| `Backends/SDL2/pointer.lisp` | `sdl2-get-cursor`, `sdl2-get-grabbed-window` | 6 |
| `Backends/SDL2/port.lisp` | `sdl2-delay` | 3 |
| `Backends/SDL2/screen.lisp` | `sdl2-get-display-name`, `sdl2-get-display-orientation`, `sdl2-get-num-video-displays` | 7 |
| `Silex/drawing/pattern.lisp` | `bitmap-output-supported-p` | 3 |
| `Silex/geometry/3.2.2-polygons-and-polylines.lisp` | `make-regular-polygon` | 10 |
| `Toolkits/CLIM/frames/frames.lisp` | `schedule-command` | 7 |

- The requests of the SDL2 port wrap functions of the library. They are small, and a next piece on
  screens, grabs or cursors may want them.
- `schedule-command` does something that no exported function does, a command after a delay. Franz has
  `make-command-timer` for it, with a repetition and a timer that can be taken away again. It is not
  exported there either, but the process browser among its examples uses it.
- `bitmap-output-supported-p` belongs to its counterpart for reading.
- `make-regular-polygon` was added as a help for examples, and none used it. Removed.

## Files that no system loads

| File | Lines | Remark |
|---|---|---|
| `Silex/geometry/region-bounding-rectangles.lisp` | 26 | Only a comment and `in-package` |
| `Silex/windowing/pixmap.lisp` | 13 | Only a comment and `in-package`. The code is in `pixmaps.lisp` |
| `Toolkits/CLIM/utilities.lisp` | 68 | Repeats the first functions of `system/utilities.lisp`, and two variables |
| `Backends/CLX/standard-keysym-rules.lisp` | 328 | 23 definitions for the rules of X11 that turn a key code into a keysym. The port uses `keysyms-common.lisp` |
| `Backends/PostScript/font/generate-metrics.lisp` | 36 | A script that wrote the metrics of the fonts, for running by hand. Keep it if they are to be made again |

## Not in the list, although nothing mentions them

- `stream-line-length`, `stream-write-vector` and `slot-makunbound-using-class` are methods that Lisp or
  another protocol calls.
- `ie-release-object` and `ie-select-region` are commands of the input editor for the pointer.
- `push-button-show-as-default-p` is a name of Franz's CLIM.
- `load-afm-file` is described in the manual, and `frame-manager-display-pointer-documentation-string` and
  `unshrink-mirror` are exported.
- `update-graft-region` has been removed since the measurement.

The other functions of the 412 are mentioned by code that could call them. They lack a test, not a use.
