# Report: gap-args

Worker `gap-args`, branch `w/gap-args`, 2026-12-24.

CLIM 72.0 on Genera accepts 57 calls that the fork rejected. The fork now accepts 56
of them. The one left is `invoke-with-text-style`. `suggest` and `cursor-set-position`,
which were exported without a definition, have one.

In the ledger, `genera-agrees` went from 6 entries to 54, `conforms` from 1443 to 1393
and `extended` from 35 to 34. Three entries are now `keywords-unnamed`:
`stream-line-height`, `stream-character-width` and `notify-user` take the keywords of the
specification through `&rest`. `stream-accept` became `extended`, because it takes the
`:present-p` that `accept` hands on.

## Not done

- **`invoke-with-text-style`** keeps the order of the specification,
  `(medium continuation style)`. Genera has `(medium style continuation original-stream)`.
  One function can't take both.
- **The readers of partial commands** (`command-line-read-remaining-arguments-for-partial-command`
  and `menu-read-remaining-arguments-for-partial-command`) keep the argument order of the
  specification and take `:for-accelerator` besides. A call in Genera's order still doesn't
  work, although table A of the divergences no longer lists them: it compares counts and
  keywords, not the order of arguments.
- **BOOLE operations in documents** (PDF, PostScript, SVG) signal an error, except `boole-1`.
  A document has no pixels to combine. The OpenGL medium of SDL2 copies nothing at all, as
  before.

## Behaviour changes that applications will notice

Calls that worked before and are different now:

| Operator | Change |
| --- | --- |
| `find-pane-named` | A missing pane is an error. Pass `nil` as the third argument to get `nil`. A callback that runs while the panes are being made meets this: it stopped the `list-test` example from opening until the example was changed |
| `highlight-presentation` | The function takes `(record type stream state)`. The type is new |
| `with-pointer-grabbed` | Takes `((sheet &rest options) ...)`. The port before the sheet is gone |
| `menu-choose-from-drawer` | Hides the menu when it returns, unless `:leave-menu-visible` is true |
| `deallocate-resource` | An object that is already free, or not in the resource, is an error |
| `cache-output-record` | A second record for the same id is a continuable error |
| `atomic-incf`, `atomic-decf` | Macros that take a place. They can't be passed to `funcall` |
| `present` | Accepts unknown keywords, so a misspelt one is no longer an error |
| Drag and drop | The pointer cursor is `:move` during a drag, unless the translator names another |
| `pointer-input-rectangle` | The default stream is `*standard-input*`, and `:rectangle` has an effect |
| `(setf port-properties)` | Without an indicator it replaces the whole list, with McCLIM's own entries |

Methods that applications define need a wider argument list, or they don't load:

| Generic function | Methods must accept |
| --- | --- |
| `note-sheet-region-changed`, `note-sheet-transformation-changed` | `&key &allow-other-keys` |
| `text-style-mapping` and its setf function | `&optional character-set window` |
| `menu-choose-from-drawer` | The keywords `:leave-menu-visible` and `:menu-type` |

## Where the fork differs from Genera on purpose

| Operator | Genera | Fork | Reason |
| --- | --- | --- | --- |
| `propagate-output-record-changes-p` | `nil` for every change | As specified | Genera's answer makes the function useless |
| `erase-output-record` | Erasing a record twice is silent | Signals an error | Specification |
| `with-input-editing` without `:scroll-after-motion-commands` | Doesn't scroll after a motion | Scrolls | Existing behaviour; the option selects either |
| Local coordinate macros without an origin | Origin at the text cursor | Origin at 0, 0 | Specification |
| `lookup-keystroke-command-item` | Rejects `:numeric-arg` | Accepts it and `:numeric-argument` | The specification has the first |

## Arguments that have no effect

Genera accepts these and does nothing with them, and so does the fork: the direction of
`coordinate`, the environment of `presentation-type-specifier-p`, the port of
`event-matches-gesture-name-p`, the timeout of `stream-pointer-position`, the presentation
type of a suggestion.

For two arguments only the Franz source was read: `:menu-type` of `menu-choose-from-drawer`
and the window of `text-style-mapping`. Franz ignores both.

Two arguments are stored and not shown. The mnemonic of a command menu item can be read
back, but the fork's menus don't draw it. The wrapped flag of
`stream-close-text-output-record` marks the record; Franz also draws an indicator.

## Defects seen and left alone

- `copy-area` in `Extensions/render` signals an error for a pixmap medium without a sheet.
- `window-viewport-position` always returns 0, 0, so it doesn't show scrolling.
- Copies onto a stream that records output aren't recorded. They disappear when the pane is
  repainted from its history. Copies in a `handle-repaint` method are safe.

## Property failures that master has too

Two of the twelve seeds fail. Both trials were replayed on plain master `ced44cd1` and fail
there with the same counterexample and the same count. The lead accepted 10 of 12; a
separate fixer gets the two. Neither property was changed.

`robust.raster.window-equals-repaint:101:15:19`: 116 pixels in (48 25 68 65) of the top
level sheet change when the window is repainted; none may. Shrunk:

    :workbench (((:press (18 19 6) :left) nil))

The backtrace is inside `invoke-drag-and-drop`. Unverified reading: the outline of the
dragged mark is still shown, and a repaint doesn't draw it.

`records.moved-history-replays-translated:103:12:16`: 17 pixels differ where 16 are
allowed. The cause was not looked into. Shrunk:

    (:scene ((:draw-rectangle (:rect 0 0 17 10) t (:rgb 0 0 0) (:line-style 1 :butt :miter nil))
             (:draw-text "" 0 0 (:rgb 0 0 0) (:text-style :fix :roman 10)))
            nil nil)
    0 -10

`scripts/properties --replay` takes either name as printed here.

## Tests

- `Tests/ledger/genera-arguments.lisp`: tests for each operator. They were run on the old
  code and failed there, with these exceptions:
  - The tests of the sheet notifications and of the copy functions can't be loaded on the
    old code, so they were never seen to fail.
  - The tests of `with-pointer-grabbed`, the drag cursor, `notify-user`, the macros called
    without a stream, `accept-present-default` and scrolling after a motion failed on the
    old code in their first form. Some of that was a fault in the test. The corrected tests
    were not run on the old code again.
- `Tests/parity/genera/probes/arguments.lisp`: 31 probes with the answers of Genera.
- `Tests/gui/replays/copy-functions`: nine BOOLE operations through the three copy
  functions. It reads the colours from the screen, on CLX and on SDL2.
- `Tools/parity/selftest.py`: how the ledger splits additions between Genera and the fork.

No property was added, so there is no new planted defect.

`mcclim.asd` was not in the approved file list. It has the new test file, and
`mcclim/test` now depends on `mcclim-raster-image`, which the copy test draws with.

## What was run

On 1c07d16f, with master ced44cd1 merged in:

| Check | Result |
| --- | --- |
| `scripts/test` | exit 0; 3380 checks pass; 87 warnings, baseline 87 |
| `scripts/test-freetype` | exit 0 |
| `scripts/parity-genera` | exit 0; 856 checks pass |
| `scripts/gui-replay-all` | exit 0; 48 runs |
| `scripts/gui-replay-all --backend sdl2` | exit 0; 48 runs, 2 of them the listed known failures `command-output-buffered` and `command-output-visible` |
| `scripts/properties --seed N`, N 101 to 112 | exit 0 for 10; exit 1 for 101 and 103, one failure each, see above |
| `scripts/properties --planted --seed N`, N 201 to 203 | exit 0; 121 of 121 defects pinned |

The CLX replays were killed for memory three times (exit 137) and passed on the fourth
run. An earlier full run, on 5322a5fa, had failed three CLX replays because `list-test`
didn't open; 1c07d16f fixes that. No replay covers the same change in
`Examples/text-gadgets.lisp`. Only this report was committed after the checks.

`Tools/parity/run`, `divergences.py` and `selftest.py` were run before the commit that
holds their output; the self test passes 21 tests.

Not run: `scripts/properties --deep`. The BOOLE operations were not tried on the OpenGL
medium of SDL2.
