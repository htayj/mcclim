# Names of frames, gadgets, input and presentations

This is the share `names-frames` of table B in
`Documentation/Fork/parity/synthesis/divergences.md`: 112 of its 190 names. The
report `names-output.md` has the others. All 190 are accounted for below: 182 are done, 8
are left out and none is open.

## What an application notices

- **New exports can clash.** `CLIM` and `CLIM-SYS` export the names in
  `GENERA_EXTENSIONS` in `Tools/parity/ledger.py`. An application whose package uses
  them and defines a function, macro, class or variable of the same name now
  redefines the one of CLIM, or does not load. It has to shadow the name or use
  another. In this tree `Examples/method-browser.lisp` had a `present-method`.
  Scigraph has its own `noting-progress` and `note-progress`, which take other
  arguments, and its packages shadow them already.
- **`catch-abort-gestures`** returns `NIL` and `T` after an abort, and establishes an
  `abort` restart with the given text.
- **Presentation generic functions** have the names and argument lists of Genera:
  `present-method`, `accept-method` and so on, with the type key, the decoded
  parameters and the options. `define-presentation-method` on the plain name defines
  a method of that function, so both stay in step. The internal functions with `%` in
  their names are gone.
- **`note-viewport-position-changed`** is called on the frame once for each move of a
  viewport, and `note-frame-layout-changed` on the frame manager once for each new layout.
- **A menu bar** uses its text style. It ignored it.
- **Method lambda lists** without `&key` accept other keywords.
- **`input-editor-buffer`** returns a new vector of the items. On Genera it is the
  buffer itself, so there a change of the vector changes the input. Here
  `(setf input-editor-buffer)` does.
- **Histories**: input histories and the kill ring keep 40 elements, as on
  Genera, where they had no limit. A kill that is the same as the newest one is not
  repeated. `:provide-default` takes the newest object that was accepted, and input
  that was given up has no object.
- **A yank of foreign clipboard text** no longer moves the place in the kill ring.
- **Yanking**: a yank with a number does not move the place that a plain yank takes; the
  next `yank-next` goes on from the element with that number.
- **One kill ring**: Drei and the input editor share `*kill-ring*`, so what is killed in one
  is yanked in the other. The ring of Drei holds 40 elements, where it held 7. An
  object that is not input is yanked into the input editor as its printed text.
  `kill-ring-chain` and `kill-ring-cursor` of Drei are gone; nothing in this tree used
  them outside its kill ring.
- **`indirect-ink-ink`** is a generic function. It was a function.

## Differences from Genera that stay

Each has a probe in `Tests/parity/genera/probes` and an entry in `known-gaps.lisp`.

| Name | Genera | Fork | Reason |
|---|---|---|---|
| `gadget-indicator-type` of a toggle button | `:one-of` by default | `:some-of` | the look of the fork stays |
| `decode-indirect-view` of a completion, and of a bounded real | radio box, and no change | option pane, and slider | the dialogs of the fork stay |
| `presentation-typep-method` of `integer` | checks the parameters only | checks the object too | a direct call with a string answers false |
| `set-gadget-items` before a change | objects of its own | the items as given | |
| `activity-quit` | stops one frame and runs the next | stops all frames and ends | plainly broken on Genera |
| `with-delayed-recoloring` | always signals an error | paints once at the end | plainly broken on Genera |
| `layered-color` outside its set | an object that cannot be drawn with | an error | the mistake shows at once |

`(setf layered-color-color)`, `add-color-to-palette` and `remove-color-from-palette` fail
on Genera as `with-delayed-recoloring` does: CLIM there has no methods for the class of
its own palettes. A layered color has no RGB value there either. There is no behaviour of
Genera to compare with for these names. What they do in the fork follows the source of
Franz CLIM, which was read and not run. `make-dynamic-color` and its setf function take
any object on Genera and only colors in the fork.

Not in a probe: the exit boxes keep the labels OK and Cancel and their order, where
Genera has Exit and Cancel. An activity whose frame returns from its top level breaks
on Genera; in the fork that frame is stopped.
`with-presentations-to-string` signals an error or freezes the machine on Genera;
the fork returns the text.

## Divergences that were found and not changed

### `with-input-editing` waits for an activation gesture

On Genera `with-input-editing` returns when its body returns. In the fork it
then reads gestures until the input is activated
(`stream-read-until-activated-p`, called from `invoke-with-input-editing` in
`Toolkits/CLIM/input-editor/input-editing.lisp`), so a body that reads nothing
never returns when nobody types.

The probe, on a window without any input:

```lisp
(with-input-editing (window :initial-contents "xy")
  (coerce (input-editor-buffer window) 'list))
```

| System | Result |
|---|---|
| CLIM 72.0 on Genera | returns `(#\x #\y)` at once |
| Fork | waits in `stream-read-gesture`, seen in a backtrace after 73 minutes |

The form is not in the parity suite, because it does not end on the fork. The
probe `name.input-editor-buffer` there leaves the body with `return-from`.

## All 190 names of table B

| | names-frames | names-output | Together |
|---|---|---|---|
| Done: exported from `CLIM` or `CLIM-SYS` | 109 | 73 | 182 |
| Left out, with the reason below | 3 | 5 | 8 |
| Still open | 0 | 0 | 0 |
| | 112 | 78 | 190 |

Done means that the name does what the probes measured on Genera, or that the
difference is listed in one of the two reports.

**Done by names-frames (109):** `*activity*`, `*asynchronous-abort-gestures*`, `*current-progress-note*`, `*kill-ring*`,
`accept-method`, `accept-present-default-method`, `accept-values-command-parser`,
`activity`, `activity-frame`, `activity-frame-window-close`,
`activity-frame-window-select`, `activity-quit`, `add-color-to-palette`,
`catch-abort-gestures`, `color-not-found`, `command-menu-enabled`,
`decode-indirect-view`, `define-frame-command`, `define-pane-type`, `deiconify-frame`,
`describe-presentation-type-method`, `do-history-elements`, `dolist-noting-progress`,
`dotimes-noting-progress`, `dynamic-color-color`, `execute-command-in-frame`,
`find-named-color`, `frame-activity`, `frame-manager-clear-progress-note`,
`frame-manager-default-exit-boxes`, `frame-manager-dialog-view`,
`frame-manager-display-help`, `frame-manager-display-pointer-documentation`,
`frame-manager-display-pointer-documentation-string`,
`frame-manager-display-progress-note`, `frame-manager-exit-box-labels`,
`frame-manager-palette`, `frame-manager-pointer-documentation-stream`,
`frame-manager-select-file`, `frame-palette`, `gadget-indicator-type`,
`hierarchical-menu-choose`, `highlight-presentation-method`, `history-element`,
`history-length`, `history-maximum-length`, `history-top-element`, `iconify-frame`,
`input-editor-buffer`, `invoke-accept-values-command-button`, `layered-color`,
`layered-color-color`, `list-pane-mode`, `make-accept-result`, `make-dynamic-color`,
`make-layered-color-set`, `make-noise-string`, `make-palette`,
`make-presentation-history-element`, `make-presentation-type-history`,
`map-over-presentation-type-supertypes-method`, `menu-bar`, `menu-bar-command-table`,
`menu-bar-text-style`, `note-frame-layout-changed`, `note-progress`,
`note-progress-in-phases`, `note-viewport-position-changed`, `noting-progress`,
`palette`, `palette-color-p`, `palette-dynamic-p`, `palette-full`, `palettep`,
`pop-history-element`, `port-default-palette`, `present-method`,
`presentation-default-preprocessor-method`, `presentation-event`,
`presentation-history-element-object`, `presentation-history-element-type`,
`presentation-refined-position-test-method`, `presentation-subtypep-method`,
`presentation-type-history-method`, `presentation-type-specifier-p-method`,
`presentation-typep-method`, `print-history-element`, `progress-note-name`,
`push-history-element`, `relayout-frame`, `remove-color-from-palette`, `reset-history`,
`scroll-bar-current-size`, `scroll-bar-current-value`, `select-activity-active-frame`,
`set-gadget-items`, `set-gadget-name-key`, `set-gadget-test`, `set-gadget-value-key`,
`size-frame-from-contents`, `slider-decimal-places`, `start-application-frame`,
`start-initial-application-frame`, `stop-application-frame`, `with-aligned-prompts`,
`with-delayed-recoloring`, `with-presentations-to-string`, `yank-from-history`,
`yank-next-from-history`.

**Done by names-output (73):** `*default-generation-separation*`, `*default-within-generation-separation*`,
`bounding-rectangle-bottom`, `bounding-rectangle-center`, `bounding-rectangle-center*`,
`bounding-rectangle-left`, `bounding-rectangle-right`,
`bounding-rectangle-set-position`, `bounding-rectangle-top`, `clim-stream-sheet`,
`contrasting-dash-patterns-limit`, `convert-from-absolute-to-relative-coordinates`,
`convert-from-ancestor-to-descendant-coordinates`,
`convert-from-descendant-to-ancestor-coordinates`,
`convert-from-relative-to-absolute-coordinates`, `draw-bezier-curve`,
`draw-bezier-curve*`, `draw-pixmap`, `draw-regular-polygon`, `draw-regular-polygon*`,
`draw-triangle`, `draw-triangle*`, `fix-coordinate`, `fix-coordinates`,
`graft-pixels-per-point`, `medium-draw-bezier-curve*`, `medium-draw-character*`,
`medium-draw-pixmap*`, `medium-draw-string*`, `note-cursor-change`,
`output-record-set-end-cursor-position`, `output-record-set-position`,
`output-record-set-start-cursor-position`, `pointer-click-hold-event`,
`pointer-native-position`, `pointer-set-native-position`, `pointer-set-position`,
`port-alive-p`, `port-set-pointer-cursor`, `position-sheet-carefully`,
`position-sheet-near-pointer`, `r-tree-output-history`, `r-tree-output-record`,
`sheet-child`, `sheet-native-region*`, `sheet-permanently-enabled-mixin`,
`standard-graft`, `stream-primary-pointer`, `stream-restore-input-focus`,
`stream-set-pointer-position`, `stream-string-output-size`,
`text-style-mapping-exists-p`, `top-level-sheet`, `translate-coordinates`,
`translate-positions`, `viewport`, `viewport-viewport-region`, `window-children`,
`window-inside-bottom`, `window-inside-height`, `window-inside-left`,
`window-inside-right`, `window-inside-top`, `window-inside-width`, `window-margins`,
`window-parent`, `window-root`, `window-set-inside-size`,
`window-set-viewport-position`, `window-stream-p`, `window-top-level-window`, `windowp`,
`with-medium-state-cached`.

**Left out (8):**

| Name | Reason |
|---|---|
| `define-genera-application` | It makes a frame an activity of the Lisp Machine with a select key, which the fork does not have |
| `add-watcher`, `reset-watcher` | Generic functions without a method on Genera, so every call fails |
| `stream-pointers` | The call fails on a Genera window: it has no method |
| `window-label` | Always NIL on Genera, and its setter changes nothing |
| `primitive-sheet-output-mixin` | An empty class |
| `realize-graft` | Called by the port when it makes a graft; in the fork `make-graft` has that role |
| `*x11-bitmap-search-path*` | Holds a path of the Lisp Machine file system |

The last five are from `names-output.md`, which says more about them.

## Limits

- A color that changes repaints every frame of every port, whether the frame shows the
  color or not.
- A design composed from a dynamic color keeps the color of the time it was composed
  (read in the source, not tested).
- `frame-manager-select-file` ignores `:help` in its exit boxes: the dialogs of the fork
  have no such button. On Genera only its method and arguments were looked at; the dialog
  was read in the source of Franz CLIM.
- The kill ring was tested with processes that add elements at the same time, not with
  two frames that run.
- A pattern that contains a dynamic color keeps its old look in the CLX render
  backend, which keeps patterns by identity (read in the source, not tested).

## Tests

- `Tests/ledger/`: `genera-names`, `progress-notes`, `activities`, `histories` and
  `palettes` are new. Drei has `shared-kill-ring-tests`; its other tests are unchanged.
- The tests of the kill ring and of input histories were first written for the old code.
  They pass on master `253c82d3` and on the new code.
- Genera probes: `names`, `activities`, `histories`, `palettes`, collected from CLIM 72.0.
- Replays: `dynamic-colors` (pixels before and after a color changes) and
  `dialog-select-file` (the default is accepted, then the dialog is cancelled).
- No new property. The planted defect `input.own-kill-counts-as-foreign` now breaks
  `yank-from-history`, since the function it broke is gone.

## What was run

On `c764ce63`, which contains master `330d2ba5`. After it came only the generated ledger and
this report.

| Step | Result |
|---|---|
| `scripts/test` | exit 0; 49, 3858 and 3684 checks passed, 1 skipped, none failed; 87 warnings, baseline 87 |
| `scripts/parity-genera` | exit 0, 1006 of 1006 checks; 918 probes: 831 agree, 87 known gaps |
| `scripts/properties --seed 11` | exit 0, 1509 of 1512 checks passed, 3 skipped, none failed |
| Every in-tree system loaded one after the other in one image | 71 of 74 load, the same as on master `330d2ba5`; the three `mcclim-bezier` systems fail on both |

Before the last commits: `dynamic-colors` and `dialog-select-file` on CLX and SDL2, 4 of 4
pass; `scripts/properties --planted --suite input --seed 11`, 27 of 27 caught, before the
merge of `330d2ba5`.

## What was not run, or only read

- **The other five seeds, the planted defects of the other suites, `scripts/test-freetype`
  and `scripts/gui-replay-all` on either backend.** The lead runs them after this.
- The commits were not all built one by one: `8927a5c3` was built only together with
  `3bbeb17e`.
- `add-watcher`, `reset-watcher` and `define-genera-application` were judged from their
  definitions on Genera.
- The colors that Genera cannot change were judged from the source of Franz CLIM.
