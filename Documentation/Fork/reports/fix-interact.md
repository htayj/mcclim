# fix-interact: input, output and CLX defects

Branch `w/fix-interact`. Fixes the nine defects below, pinned by `robust-fuzz.md` and
`app-audit2.md`. Each pin stays as a regression test.

| Pin | Commit | Cause |
|---|---|---|
| `fuzz-paste-without-owner` | `171d68ac` | The X server refuses with the property `None`, which matched no request |
| `fuzz-drag-holds-output` | `5d027905` | The body of the translator ran inside `with-output-buffered` |
| `fuzz-tracking-over-graft` | `dc90b9c2` | The invented motion event was used whatever its sheet was |
| `app-wrapped-command` | `e85d711c` | The accepted command is one object several lines high; the cursor went to its first line |
| `app-sequence-default` | `e8aa2095` | Only the inner `accept`, for an element, saw the empty input, and it has no default |
| `robust.null.cursor-follows-text` | `902954b1` | Text that was not yet displayed did not count |
| `robust.raster.hidden-document-is-redisplayed` | `6089abc6` | `redisplay-frame-panes` skipped sheets that are not viewable |
| `robust.null.highlighting-ends-outside` | `03f6a781` | A pointer over no stream was ignored |
| `robust.raster.window-equals-repaint-exactly` | `d3186e46` | The repainted region ended inside a row of pixels |

`ee10e45a` adds the Genera probes.

## Corrections to the earlier reports

- **Wrapped command.** The cause is not that a redraw leaves the cursor at the insertion
  position. `close` used the end position of the record, which lies on the first line of
  an object that is several lines high.
- **Completion types** did not take a default either. `complete-input` signalled
  `Completion for "" failed` before the default was considered.
- **Row of pixels.** It is not a matter of drawing order. The outline of the text cursor
  is antialiased and tints the row below its bounds. A partial repaint was clipped to
  the exact bounds, (67 184.168) to (93 198.168), and clipping keeps the pixels whose
  center is inside, so row 198 was left out. A full repaint draws it. Streams now repaint
  whole pixels. Nothing in `Extensions/render` or `Backends/RasterImage` changed.

## What Genera does

CLIM 72.0. Forms and answers are in `Tests/properties/robust/genera/interact`.

| Question | Genera | Fork now |
|---|---|---|
| Return with a default: sequence, `sequence-enumerated`, `subset-completion` | the default, with the type asked for | the same |
| Cursor after a prompt of three lines | on the last line, (232 28) | on the last line |
| Cursor after `"abc "` | 32, at once | at once |
| Pointer leaves the frame | unhighlights | unhighlights, and clears the documentation |
| Tracking starts outside of the frame | one motion clause, `TOP-LEVEL-SHEET` at (-1 -1) | no clause |

The last row is a deliberate divergence: (-1 -1) is no position of the pointer. Hidden
panes were not asked; Franz redisplays them (`clim/frames.lisp:1153`).

## Tests

- `app-sequence-default` also covers `sequence-enumerated`, `subset-completion`, a nested
  sequence, and a comma followed by Return, which must not take the default.
- The two pixel laws no longer accept differences of one pixel. The exact law became the
  same as `robust.raster.window-equals-repaint` and was removed. Its script is now the pin
  `robust.raster.window-equals-repaint.edge-of-cursor`.
- Four new planted defects, each caught by a pin: `cursor-ignores-pending-text`,
  `leaving-streams-is-ignored`, `hidden-panes-are-not-redisplayed`,
  `repaint-ends-inside-pixels`.
- `Tests/gui/replays/fuzz-examples/app.lisp` lost its limit of 1 s for a paste, a
  workaround for the first defect.

## Behaviour changes that applications will notice

- `read-gesture` no longer returns motion, enter, exit and button release events, as on
  Genera. They do not prolong its timeout. A program that wants them uses
  `tracking-pointer`, or `event-read`. `stream-listen` answers at once and ignores them.
- `stream-cursor-position`, and so `stream-line-column`, count text that was written but
  not displayed. Pretty-printed output may break lines at other places.
- On a stream with an `after-line-break` function, asking for the cursor position ends
  the current text record, so that the function is called once only.
- Return on empty input takes the default of a sequence or completion. It was an error.
- Output of a drag-and-drop translator appears while the translator runs.
- Clauses of `tracking-pointer` no longer get the graft. Without `:multiple-window`, a
  change of modifiers over another window is not reported.
- A paste that no client can answer ends at once.
- Output after a wrapped command starts below it.
- `redisplay-frame-panes` calls the display functions of panes that are not visible.
- `frame-input-context-wait-handler` is also called when the pointer is over no stream,
  with the graft as its stream. A method specialized on an application's own frame class
  only will see that.
- Streams repaint up to two pixels more on each side.

## Checks

Run on the final code, which contains all of master `d6402941`. Some runs started before
the last two commits, on the same product code; only a blank line at the end of a test
file differs.

| Command | Result |
|---|---|
| `scripts/properties --seed N`, N 1 to 12 | exit 0 for all 12; seeds 10 and 11 failed once, see below |
| `scripts/properties --planted --seed N`, N 1 to 3 | exit 0; 115 of 115 defects pinned |
| `scripts/test` | exit 0; 3115 checks; 87 warnings, baseline 87 |
| `scripts/parity-genera` | exit 0; 825 checks |
| `scripts/gui-replay-all` | exit 0; 36 runs, 3 of them known failures that belong to `fix-dialogs` |

The first run of seeds 10 and 11 failed with seven trials over the time limit, six in
`input.editor` and one in `robust.raster.window-equals-repaint`. No property was violated.

- Four of the trials were replayed alone and passed. The input suite passed on both seeds,
  and so did the second full run of both.
- The input suite with seed 10 takes 26.1 s and 26.7 s on master, 26.4 s and 26.3 s on
  this branch, so the changes did not slow it down.
- The swap space of the host was full and its load about 20 when this was looked at. That
  this slowed the trials is an inference. The time limit is unchanged.

Not run: the deep budget, and any replay with `--backend sdl2`.
