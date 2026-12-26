# Defects of the marker audit

Branch `w/fix-markers`, from master `3a2ed880`. Source: the entries marked "fix" in
`robust-markers-ledger.tsv`. Of these 25, 4 are in PDF and PostScript and belong to the
documents. The other 21 are 17 defects. The first 8, three more (`:border-color`, the
divider and `:state`) and three defects that were found on the way are done. Open are
patterns of patterns on CLX, translators on pointer motion, possibilities on a right click,
`bury-frame` on SDL2, the keys of an accept-values pane, and the height of the input cursor.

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

On `7d76dbe5`, which has master `431d4356`: `scripts/test` passes with 87 warnings, as in the
baseline, and `scripts/parity-genera --list` has 832 agreements, 87 known gaps and no
disagreement. The new replays pass on CLX and SDL2. The planted defects of the input suite
were caught, 28 of 28, before the last two merges. Not run: the property suites with other
seeds, all planted defects, and the full sets of replays.
