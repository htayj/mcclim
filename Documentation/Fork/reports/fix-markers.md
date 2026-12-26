# Defects of the marker audit

Branch `w/fix-markers`, from master `3a2ed880`. Source: the entries marked "fix" in
`robust-markers-ledger.tsv`. Of these 25, 4 are in PDF and PostScript and belong to the
documents. The other 21 are 17 defects. All 17 are done, and the defects that were found on
the way.

## What an application notices

- **`menu-choose`** puts the pointer on `:default-item`. Without one the pointer stays where
  it is. The items can be any sequence. `menu-choose-from-drawer` does the same for
  `:default-presentation`.
- **`accept` on a string stream** reads up to an activation gesture, usually a newline, and
  leaves it in the stream, also a delimiter gesture that ends the input. A program that calls
  `accept` twice has to read that character in between, as on Genera. Input that goes on
  after a newline is no longer read by the first call.
- **`:end-of-page-action :wrap`** scrolls like `:scroll`.
- **`without-scheduling`** can be compiled. It is a `progn`: other processes run on.
- **`(setf text-style-mapping)`** takes `(:style family face size)`. The other style is
  looked up when the font is needed, so a later change of its mapping counts.
- **XPM files** with mono, grey or symbolic colors can be read. The color key wins wherever
  it stands; a grey or mono color is used if there is none.
- **Borders** can be `:dotted` and `:dashed`.
- **Show Directory** sorts by size and by date, the largest or newest file first.
- **A divider of a menu** is a line as wide as the widest item, and its text is not shown.
  The item can have `:width`, `:thickness` and `:ink`.
- **`:border-color`** colors a border. The styles with a lit and a shaded side use a lighter
  and a darker shade.
- **`make-application-frame`** takes `:state :disabled` without a warning. A state that does
  not exist is an error; it was a warning.
- **SDL2:** the monitor can go to standby and the screensaver can start while an application
  is open. `SDL_VIDEO_ALLOW_SCREENSAVER=0` in the environment brings back the old behaviour.
- **SDL2:** the pointer can be moved to a position that is no integer.
- **CLX:** a frame can have a position that is no integer.
- **Translators** run on pointer motion and on the release of a button if their gesture is of
  type `:pointer-motion` or `:pointer-button-release`. They never ran before. The gesture `t`
  and gestures of type `:pointer-button` still stand for presses.
- **A right click during completion** on an empty area shows or hides the possibilities.
- **Control-[ and Control-]** in an accept-values pane of an application display it with the
  new values, and reset them to their defaults. They only printed a note.
- **The input cursor** is as high as its line, also beside a high object. Behind an object or
  text that is lower than its line it stands on the line and does not hang below it.
- **Scaled and turned patterns** on the raster and SDL2, and in PDF and PostScript, are drawn
  in their place. They were shifted by up to half a cell. A pattern that is only moved does not
  change.
- **CLX:** two processes can draw with the same patterns at the same time.
- **CLX:** a pattern with patterns in its cells can be scaled, turned and tiled. Only the cells
  change, not the patterns in them.
- **SDL2:** `bury-frame` and `bury-sheet` work on X11. Elsewhere there is still a warning.

## Commits and tests

Each test fails on the old code and passes now, except the replay
`sdl2-screensaver-environment`, which guards what worked already. The tests were run with all
fixes together, not after each commit.

| Commit | Defect | Test |
| --- | --- | --- |
| `ca4f4a0a` | notes that are done or describe code that is gone | none, no code changed |
| `e1e2704d` | `without-scheduling` | `ledger.without-scheduling` |
| `f7c8a147` | XPM colors | `ledger.xpm-color-keys` |
| `a3015d90` | text style mapped to a style | `ledger.text-style-mapping.to-style` |
| `05a50ae9` | dotted and dashed borders | `ledger.border-styles` |
| `acee30ad` | `accept` on a string stream | `ledger.accept.string-stream`, property `input.string-stream.keeps-what-follows` with a planted defect and a pin |
| `ea245651` | Show Directory | replay `app-listener-sort` |
| `bbcb0e00` | pointer position on SDL2 | replay `fractional-pointer` |
| `1c886480` | position of a frame on CLX | replay `fractional-window` |
| `79610ba8` | menus | `ledger.draw-standard-menu`, replay `menu-default-item` |
| `eb5ad37f`, `8aa59b0b` | `:wrap` | `ledger.end-of-page-action`, parity probe `window.end-of-page-action` |
| `847c193d` | `:state :disabled` | `ledger.make-application-frame.state` |
| `e7e62011` | `:border-color` | `ledger.border-color` |
| `e19a3668` | divider of a menu | `ledger.menu-divider`, replay `menu-divider` with a screenshot |
| `7d76dbe5` | screensaver on SDL2 | replays `sdl2-screensaver` and `sdl2-screensaver-environment` |
| `b9801755` | keys of an accept-values pane | `ledger.accept-values-pane.keys` |
| `f52f5437` | possibilities on a right click | replay `right-click-possibilities` |
| `fc4d922c` | translators on motion and release | `ledger.motion-translators` and `.focus` |
| `035de8f6` | patterns of patterns on CLX | replay `pattern-of-patterns`, which counts pixels |
| `88148909` | `bury-frame` on SDL2 | replay `bury-window`, which asks X for the window on top |
| `1502cd2c`, `4a099e4f` | height of the input cursor | `ledger.input-cursor`, replay `tall-input-cursor` with a screenshot |
| `27ae4a00` | scaled and turned patterns on the raster | `design-ink.transformed-pattern`, `ledger.documents.ink` |
| `3bd715d1` | input cursor over two lines | property `input.cursor.stays-on-its-line` with a planted defect |
| `05fbd13e` | design cache of a CLX port | replay `patterns-at-once`, which comes with the next commit |
| `f8831c9f` | pattern layers of a CLX port | replay `patterns-at-once`, which counts pixels and pixmaps |

## Cost of translators on motion

Time to queue and read one motion event over 200 presentations on the null port, in
microseconds. Five alternating rounds of the code before and after `fc4d922c`, each the median
of 7 runs of 4000 events:

| | before | after |
| --- | --- | --- |
| no translator with such a gesture | 7.3 to 7.5 | 7.3 to 7.8 |
| one translator with such a gesture | 7.0 to 8.0, it did not run | 19.2 to 20.7, it runs |

Without such a translator the median of the five rounds is 7.5 before and after. A motion costs
one look at a list that is kept until a translator or a gesture is defined.

## Cost of the input cursor

The line of the cursor is found in one pass over the text records for each redisplay. With 1000
lines this takes 0.15 ms, and the redisplay about 710 ms. It was 0.22 ms before `3bd715d1`.

## Two processes that draw the same patterns

Before the two commits, two processes that drew 8 new patterns left 26 pixmaps on the X server
where one process leaves 13, and 4760 pixels were wrong when they drew known patterns. SBCL allows
no two lookups in a weak table at the same time, so each lookup holds the lock of the port. Nothing
waits for the server while it holds the lock. The entries of both tables still go away with their
patterns: of 600 none was left after a full collection.

The pixmap of a pattern that is collected stays on the server until the connection closes. This was
so before and is not changed.

## Where Genera decided

- **String streams.** On Genera the second `accept` of "1, newline, 2" stops at the same
  newline and signals a parse error. The audit expected 1 and then 2.
- **`:wrap`.** The specification says that text goes back to the top of the viewport. In a
  window with a scroll bar on Genera the cursor and the viewport move exactly as with
  `:scroll`. The fork follows Genera.

## Coordinates that are sent to the window system

- **SDL2.** Only the pointer position was not rounded and failed. Changing the size or the
  position of a window and the text input area round. The hot spot of a cursor is constant.
  `sdl2-create-mirror` does not round what it gets, but no frame made it fail, so it is
  unchanged. Whether the area that the renderer copies to a window always has integer
  coordinates was not checked.
- **CLX.** Only the position in the hints for the window manager was not rounded. Windows,
  the pointer, pixmaps, copied areas and clipping round.

## Left as it is

- 7 of the 40 notes marked "delete". Five are code and not notes: `dev-commands.lisp:707`,
  `svg-backend.lisp:128` and `130`, `utilities.lisp:27`, `internal-buffer.lisp:631`. Two are
  in `Backends/PostScript/sheet.lisp`, which belongs to the documents.
- The value of the drawer of `menu-choose-from-drawer` is not used. The specification gives
  it no meaning, and a drawer that happens to end with `present` would move the pointer.
- `accept` on a composite stream, such as a two-way stream, is unchanged.
- In the replay of the menu on SDL2 the Escape key did not reach a second menu. There is no
  window manager in a replay, and the cause was not looked for.

## Checks

On `2a309ab9`, which has `next` `9a6f991b`: `scripts/test` passes with 87 warnings, as in the
baseline, `scripts/lint` has no new finding, `scripts/parity-genera --list` has 832 agreements,
87 known gaps and no disagreement, and 72 in-tree systems load. The property suite of the
drawing passes with seed 12, and all 38 planted defects of the input suite are found. The
replays `patterns-at-once`, `pattern-of-patterns`, `clx-glyphs-at-once`, `tall-input-cursor`,
`right-click-possibilities` and `draw-pixmap` pass on CLX and SDL2.

The input suite has one failure with seed 12:
`input.editor.or-and-and-types-share-an-editor` with `0 :second t nil`. The same trial fails on
`9a6f991b` without the commits of this branch. The input suite passed with seed 11 before that
merge.

The input cursor was also tried with 10000 random inputs beyond the property, without a failure.
Not run after the last merge: the other property suites, their planted defects, and the full
sets of replays.
