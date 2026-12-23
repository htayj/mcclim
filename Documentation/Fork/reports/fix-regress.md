# fix-regress: the three toolkit defects of app-audit

Branch `w/fix-regress`, from `w/app-audit`, with master `7584de27` merged.

- **All three regressions are fixed**, one commit each, and the five replays that
  failed pass.
- **`scripts/properties` passes on 11 of 12 seeds, so that condition is not met.**
  Seed 65537 fails in `commands.tables.model`, a command table property. The same
  trial fails in the same way on a clean export of master `7584de27`. It is outside
  the files of this task and I did not investigate it.
- All replays, `scripts/test` and `scripts/parity-genera` pass.

## Fixes

### 1. Output after a table in `indenting-output` (`41327eed`)

`invoke-with-indenting-output` closes the text record on entry and exit, so that
text is placed with the right margin. The rest of the line went into a new record
that started with the height of a line of text, and the next newline advanced by
that much only. The new record now starts with the height of the line so far. The
records are still closed, so tables and last lines keep their indentation.

Both places matter. With only the exit changed, `app-clouseau` passed and
`app-indentation` still had 2 overlaps.

Genera agrees: after an indented table of two rows, a newline goes below the
table, whether it is written inside or after `indenting-output`, nested or not.
Forms and answers are in `Tests/properties/formatting/genera/indented-tables.*`.
Where the text after a newline inside the body starts still differs from Genera
on purpose, see `fix-formatting.md`.

### 2. Contents at negative coordinates (`75930508`)

`%layout-sheet` called `allocate-space` and not `resize-sheet` if the size was
unchanged. Only the `resize-sheet` method of a stream pane moves the origin of its
region to the start of the contents. It now always resizes, and allocates space
itself only if the region stayed the same, as `layout-child` does.

### 3. Text fields and text editors (`b3937b14`)

The scroller around the gadget had a size and no maximum, which is rigid. It now
gets the maximum of the gadget, in both directions. A `:max-width` given to the
gadget now works; before, it did not reach the scroller.

## Tests

"Before" is the merged branch without the fixes, "after" is with them.

| Replay | Before | After |
|---|---|---|
| `app-clouseau` | 301 overlaps | 0 |
| `app-debugger` | 19 overlaps | 0 |
| `app-indentation` | 2 overlaps | 0 |
| `app-scrolled-origin` | shows from 0 0, contents start at -104 -104 | shows from -104 -104 |
| `app-text-field` | 360 wide in a window of 600 | 592 |

New properties. All failed before the fixes with seed 7 and pass now. Each has
pins.

| Property | Law |
|---|---|
| `formatting.indenting.keeps-line-heights` | indentation leaves the height of every line of text and tables alone |
| `formatting.indenting.indents-tables` | tables start at the indentation, the text after them below at the margin |
| `layout.scroller.shows-negative-contents` | a pane shows the start of its contents, with or without a new size |
| `layout.text-gadget.follows-the-frame` | the gadget fills the frame, and its maximum limits the scroller |

Planted defects `formatting.indentation-forgets-the-line-height` and
`layout.same-size-keeps-the-origin` put the first two faults back and are caught.
There is none for the third. With seed 7, all 9 formatting and 6 layout defects
are caught.

## Final runs

On `b3937b14`.

| Gate | Exit | Result |
|---|---|---|
| `scripts/gui-replay-all` | 0 | 19 of 19 runs |
| `scripts/test` | 0 | 2218 of 2218 checks, 87 warnings (baseline 87) |
| `scripts/parity-genera` | 0 | 834 of 834 checks |
| `scripts/properties`, seeds 1 7 21 42 99 512 1414 2024 31337 777777 20261223 | 0 | 967 of 967 checks each |
| `scripts/properties`, seed 65537 | **1** | 966 of 967 checks |

To repeat the failure:

    scripts/properties --replay commands.tables.model:65537:40:24

It shrinks to a menu in which two items named "Three" are expected and one is
found.

## Left open

- `filling-output` closes the text record on entry and exit in the same way, so a
  table next to it on one line may lose its height. Read from the code, not
  tested, and not one of the three definitions of this task.
- The height is lost too if something else closes the text record between the
  table and the newline, for example `force-output`. Also read from the code.

## Not run

- The deep budget and the SDL2 backend.
- The five replays on `c6dc3cef`; that they pass there is from `app-audit.md`.
- Genera on text gadgets and on contents at negative coordinates: both probes got
  no answer within 60 s and were dropped. Fixes 2 and 3 restore the behaviour of
  `c6dc3cef`. The oracle was stopped afterwards.
