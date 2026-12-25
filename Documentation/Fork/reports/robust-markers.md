# FIXME, TODO, XXX and "not implemented" sites

Branch `w/robust-markers`, at master `253c82d3`. Brief 6.4 of `plans/properties.md`.

**Everything here was only read.** No build, test, replay or Lisp image was run, so each
failing case below follows from the code and has not been seen to fail. Every site was read
with the code around it. The one row per site is in `robust-markers-ledger.tsv`.

443 sites were judged. 25 of them are "fix", and they are 21 defects: 5 end in an error,
8 give wrong output, 4 are missing features and 4 are cosmetic.

## The ten worst

1. **A menu of a vector signals an error.** Crash.
   `Toolkits/CLIM/dialogs/menu-choose.lisp:13` ("Default item"), cause at line 239.
   - Case: `(menu-choose #("One" "Two"))`.
   - Without `:default-item` the code calls `(first items)`, which wants a list. The
     specification says that `items` is a sequence (`menus.tex:21`). The value is then ignored.
2. **Ordinary XPM files cannot be read.** Crash.
   `Extensions/bitmap-formats/xpm.lisp:289`.
   - Case: a colour line `"X m black c #000000"`, read by `make-pattern-from-bitmap-file`.
   - The keys are tried from left to right. For `m`, `g`, or `s` with a symbolic name the
     function signals "Unimplemented key type", so the `c` that follows is never tried.
3. **`without-scheduling` cannot be compiled.** Crash.
   `Silex/system/multiprocessing.lisp:133`.
   - Case: `(clim-sys:without-scheduling (print 1))`.
   - The macro itself calls `error`, so expanding it fails. It is exported and specified.
     The comment above it says that `progn` was meant.
4. **A text style cannot be mapped to another style.** Crash.
   `Silex/drawing/text-style.lisp:297`.
   - Case: `(setf (text-style-mapping port style) '(:style :fix :roman 12))`.
   - The specification allows this list or a font name. The list signals "Delayed mapping is
     not supported".
5. **Clips are wrong in PDF.** Wrong output. `Backends/PDF/graphics.lisp:274`.
   - Case: draw a rectangle clipped to an ellipse, or to the intersection of two polygons.
   - The method for an ellipse (304) is empty, so nothing describes the clip. The one for an
     intersection (284) puts all parts on one path, which clips to their union. Neither
     warns. A complement or a difference warns and leaves the path empty. The last also holds
     for PostScript (`Backends/PostScript/graphics.lisp:225`).
6. **Patterns and translucent inks are magenta in PostScript and PDF.** Wrong output.
   `Backends/PostScript/graphics.lisp:368`, also called by PDF.
   - Case: `(draw-rectangle* stream 0 0 50 50 :ink (make-opacity 0.5))`. It prints a warning
     and draws solid magenta.
7. **Dashed lines are solid in PDF.** Wrong output. `Backends/PDF/graphics.lisp:384`.
   - Case: `(draw-line* stream 0 0 100 0 :line-dashes t)`. There is no warning. PostScript
     draws the dashes.
8. **`accept` takes everything from a string stream.** Wrong output.
   `Toolkits/CLIM/input-editor/accept.lisp:350`.
   - Case: two calls of `(accept 'integer :stream s)` on a string stream with 1 and 2 on two
     lines. The first call reads the stream to its end, so the 2 is lost.
9. **Show Directory ignores the sort key.** Wrong output.
   `Applications/Listener/dev-commands.lisp:1075`.
   - Case: Show Directory with `:sort-by size` or `modify`. Both are offered. The files come
     in the order of the directory, without a message.
10. **Text that wraps at the end of a page is printed over the old text.** Wrong output.
    `Toolkits/CLIM/extended-output/record-stream.lisp:471`.
    - Case: print more lines than fit, with `:end-of-page-action :wrap`. The cursor goes back
      to the top and the old text stays. The default is `:scroll`, so few programs see it.

## Counts

`FIXME|TODO|XXX`, upper case, in `.lisp` files: 353 at `c6dc3cef`, the commit of the brief,
and **339 now**. One more is in an `.asd` file, which makes 340. The other two columns are
lines without such a marker: lower-case markers and `IMPLEMENTME`, and wordings such as "not
implemented", "unimplemented" and "not supported". That pattern is wider than the one behind
the brief's 25, so the two numbers cannot be compared.

| Directory | Marker | Lower case | Not implemented | Sites | fix | ticket | delete | keep | upstream-only |
|---|---|---|---|---|---|---|---|---|---|
| Applications | 38 | 3 | 7 | 48 | 1 | 8 | 1 | 6 | 32 |
| Auxiliary | 27 | 10 | 3 | 40 | 0 | 0 | 4 | 36 | 0 |
| Backends | 54 | 0 | 9 | 63 | 6 | 35 | 6 | 16 | 0 |
| Examples | 25 | 9 | 2 | 36 | 0 | 19 | 2 | 15 | 0 |
| Extensions | 9 | 3 | 4 | 16 | 1 | 8 | 3 | 4 | 0 |
| Libraries | 54 | 0 | 1 | 55 | 0 | 7 | 0 | 5 | 43 |
| Silex | 22 | 3 | 28 | 53 | 2 | 22 | 4 | 25 | 0 |
| Tests | 11 | 8 | 1 | 20 | 0 | 0 | 10 | 10 | 0 |
| Toolkits | 100 | 5 | 7 | 112 | 15 | 59 | 10 | 28 | 0 |
| Total | 340 | 41 | 62 | 443 | 25 | 158 | 40 | 145 | 75 |

- Some matches are no markers at all: sample text, names of conditions, and 14 lines of a
  picture in `Libraries/Drei/lr-syntax.lisp`. Their rows say so.
- "Upstream-only" is given only to files under Libraries and Applications that have not
  changed since `c6dc3cef`.
- Markers outside `.lisp` and `.asd` files are not in the ledger. The files `TODO` and
  `Applications/Listener/TODO` and the notes under `Documentation` have some.

## The fix list, by the tests that reach the site

**A property already runs this code**, and only its generator has to be wider. These are the
cheapest to cover. `drawing.backend.pdf-agrees-with-raster` makes solid lines, opaque colours
and rectangular clips only, and it runs only with the deep budget and `gs`.

| Site | Rating | Widen by |
|---|---|---|
| `Backends/PDF/graphics.lisp:274` | wrong output | clips that are not rectangles |
| `Backends/PostScript/graphics.lisp:368` | wrong output | opacities and patterns |
| `Backends/PDF/graphics.lisp:384` | wrong output | dashes |

**A suite or a ledger file is next to it**, and a new case is needed.

| Site | Rating | Where |
|---|---|---|
| `menu-choose.lisp:13` | crash | `Tests/ledger/menus.lisp` |
| `xpm.lisp:289` | crash | `Tests/ledger/bitmap-files.lisp` |
| `text-style.lisp:297` | crash | beside `ledger.genera-arguments.text-style-mapping` |
| `theming.lisp:77` | crash | `Tests/ledger/gadgets.lisp` |
| `accept.lisp:350` | wrong output | beside `presentations.round-trip.*`, which reads strings by another method |
| `record-stream.lisp:471` | wrong output | `formatting.*`, with the page action `:wrap` |
| `PostScript/graphics.lisp:225` | wrong output | a PostScript twin of the PDF property |
| `gestures.lisp:39`, `stream-input.lisp:111`, `115` | missing feature | input properties, with a translator |
| `accept-values-mixin.lisp:543`, `546` | missing feature | `Tests/ledger/dialogs.lisp`, or a replay beside `app-dialog-cancel` |
| `menu-choose.lisp:138` | cosmetic | `Tests/ledger/menus.lisp` |
| `frames.lisp:858` | cosmetic | `Tests/ledger/frame-panes.lisp` |
| `theming.lisp:80` | cosmetic | `Tests/ledger/gadgets.lisp` |

**Nothing reaches it.**

| Site | Rating | Needs |
|---|---|---|
| `multiprocessing.lisp:133` | crash | a ledger test that compiles the form |
| `dev-commands.lisp:1075` | wrong output | a Listener replay, or a test of `sort-pathnames` |
| `medium-xrender.lisp:78` | wrong output | a CLX replay with a pattern of patterns |
| `global-commands.lisp:197`, `complete-input.lisp:29` | missing feature | a replay of a right click during completion |
| `Backends/SDL2/window.lisp:102` | missing feature | an SDL2 replay of `bury-frame` |
| `editing-stream.lisp:342` | cosmetic | a replay with a tall object in the input |

What a user sees in the cases outside the ten worst:

- `theming.lisp:77`: an option pane or scroll bar with `:border-style :dotted`, a listed
  value, signals an error in every repaint. `:border-color` (80) does nothing.
- `medium-xrender.lisp:78`: a scaled pattern whose cells are patterns scales those too.
- `accept-values-mixin.lisp:543`: Control-[ and Control-] in a dialog neither submit nor
  cancel. They print "implementme" on `*debug-io*`.
- `gestures.lisp:39`: a translator on pointer motion or button release never runs.
- `global-commands.lisp:197`: the menu of possible completions never appears.
- `window.lisp:102`: `bury-frame` on SDL2 logs a line and the window stays on top.
- `menu-choose.lisp:138`: a divider is a line of italic text, not a rule.
- `frames.lisp:858`: `:state :disabled` works, and warns that it does not.
- `editing-stream.lisp:342`: the cursor is too short beside a tall object.

## Notes to delete

40 sites are stale, done, or in dead code. The reason is in each row. Some examples:

- `Backends/SVG/svg-backend.lisp:128` and `130` raise errors for two kinds of clip. Methods at
  lines 132 and 148 replace them.
- `Toolkits/CLIM/dialogs/menu-choose.lisp:363` and `record-stream.lisp:891` describe code that
  is no longer there.
- `Extensions/Franz/franz.lisp:48` and `107` call `:multiple-window` unimplemented. It works
  through `tracking-pointer`.
- `Toolkits/CLIM/gadgets/concrete.lisp:850` says that lists ignore being disabled. They get no
  device events then (`mixins.lisp:75`).
- Nine notes in `Tests/geometry/algebra.lisp` and one in `bounding-rectangles.lisp` ask for
  tests that `Tests/properties/geometry` has.

## Against the brief and earlier findings

- **Starting points.** `queue-repaint` no longer signals "Not implemented yet!", and
  `ledger.queue-repaint` covers it. The marker at `queues.lisp:125` is gone. `redisplay.lisp` has two
  left, at 271 and 333, both tickets.
- **Section 4 of `properties.md`.** None of its 28 suspected defects is the subject of a fix
  above. Number 10 is the one whose marker is gone.
- **Known failures.** `known-gaps.lisp` has no entry for any fix. One pin is in the same PDF
  code: `drawing.backend.pdf-fills-without-stroking`.
- **`medium-copy-area` on the OpenGL medium of SDL2** still signals the error of
  `Silex/drawing/medium.lisp:300`. `fix-sdl2.md` lists it as not done, so it is not counted
  here again.

## Found beside the markers

- `Backends/SVG/svg-backend.lisp:434` and `437`: the baselines for `:top` and `:bottom` look
  exchanged. This was not followed further.
- `Applications/Clouseau/src/objects/class.lisp:35`: Remove Value is offered on a slot
  definition and signals "not implemented". The file is upstream-only.
- `Libraries/Drei/core-commands.lisp:65`: an empty string where a character is asked for
  reaches `(subseq string 0 1)`, which signals an error. The file is upstream-only.

## Not certain

These were judged from the code, but only a run can settle them:

- `Examples/checkers.lisp:281`: an error on CLX with the line unit `:coordinate`.
- `Examples/presentation-translators-test.lisp:43`: inheritance of `presentation-typep`.
- `Toolkits/CLIM/commands/processor.lisp:238`: whether typeout is still broken.

## Not done

- No Cartulary cluster was written, as instructed. The ledger is the table file.
- No product or test code was changed.
