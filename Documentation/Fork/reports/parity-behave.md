# Report: `parity-behave`

2026-12-23, branch `w/parity-behave`. 677 probes run unchanged on CLIM 72.0
(Genera 8.5) and on the fork. With master `6ba21bec` merged, 520 agree, 156 are
known gaps in 24 groups, and one, `table.columns`, disagrees and is not listed,
so **the suite currently exits 1**. No product code was edited.

## After merging master `6ba21bec`

Before the merge 495 probes agreed and 182 were gaps. No Genera value changed.

**One regression, not listed as a gap.** `table.columns` draws a table by
columns without `:align-y`, giving the upper left corners of its cells as

- Genera: `((0 0) (50 18) (0 18) (50 0))`
- fork before: the same
- fork now: `((0 2) (50 26) (0 18) (50 0))`

It agrees on the parent of `ab905ae0` and disagrees on `ab905ae0`, "Align
graphical cells at the bottom under :baseline"; both commits were run. The
commit makes baseline alignment work for graphics, which exposes a difference in
defaults: `:align-y` of `formatting-cell` defaults to `:top` in the live Genera
argument list and to `:baseline` in the fork. The probes that pass `:align-y`
agree. Changing the default to `:top` should close it; that is not tested.

**26 gaps closed.**

- Commands (20): all `command.parse` probes except the abbreviated one, the
  three `command-name.accept` probes, `command.find.lower`, and the trailing
  space of `command.unparse` for `colour`, `base` and `partial`.
- Characters (3): `accept.character`, `accept-type.character`,
  `round-trip.character`.
- Item lists (3): `items-full.three-columns`, `items-full.two-rows`,
  `items-full.no-initial-spacing`.

`accept.default.empty` is still a gap but fails differently: it was a parse
error and is now a missing `presentation-replace-input` method for the string
stream, called with the default 9.

**Gate.** The suite is its own job, `parity-genera`, in
`.github/workflows/CI.yml`. It loads two more backends than `scripts/test`, so
putting it there would lengthen that script, which is unchanged and took 17.7 s.
The suite took 13.7 s compiling after the merge and 3.8 s from the cache.
The workflow has not been run on GitHub.

```bash
nix develop -c scripts/parity-genera         # suite; Genera is not needed
nix develop -c scripts/parity-genera --list  # verdict and both values, tab separated
Tests/parity/genera/collect.sh [BATCH...]    # collect the Genera values again
```

`Tests/parity/genera/results.txt` is the output of `--list`: every probe with
its verdict, Genera value and fork value.

| Batch | Probes | Known gaps |
| --- | --- | --- |
| regions | 117 | 17 |
| transformations | 57 | 2 |
| layout | 61 | 25 |
| presentations | 108 | 12 |
| types | 83 | 28 |
| commands | 59 | 8 |
| editor | 45 | 17 |
| accept | 147 | 47 |
| total | 677 | 156 |

## Findings, most useful first

Values are `Genera` / `fork`.

**Input editor.** Missing in the fork: the s-expression commands, insert
parentheses, and upcase, downcase and capitalize word.
- `C-M-f` from the start of `(a b) c`: `(a b)| c` / `|(a b) c`.
- `C-M-Rubout` after `a (b c)`: `a |` / `|`. In the fork this key, sent as
  `C-M-Backspace`, is bound to clear input.
- Control with a digit is not a numeric argument: `C-3 C-f` in `abcdef` gives
  `abc|def` / `a|bcdef`.
- `M-t` with the cursor before `def` in `abc def`: `def abc|` / `abc |def`.
- `C-v` scrolls in Genera and pastes in the fork.
- `M-Rubout M-Rubout C-y M-y` on `abc def`: `def|` / `abc def|`.
- Live Genera has Delete sexp on `C-M-k` and Insert parentheses on `M-(`. The
  museum document's `C-M-d` and `C-(` do neither.

**Commands.**
- Abbreviated words are not accepted: `"sh p 3"` gives `(com-show-page 3)` /
  parse error.
- Unparsing prints keywords in lower case (`:Loud Yes` / `:loud Yes`).
- `command-present-in-command-table-p` accepts a table name in the fork and
  signals an error for one in Genera.

**Presentation types.**
- `describe-presentation-type` signals an error in the fork for `member`,
  `subset` and `null-or-type` ("unknown presentation type"). For others it drops
  detail: `an integer between 0 and 10` / `an integer`,
  `an integer or a string` / `an or`, `a sequence of integers` / `a sequence`.
  Plurals are `three integers` / `3 integers`.
- `accept-from-string` with `:default 9` on an empty string: 9 / missing method.
- `accept-from-string` with `:start 2 :end 4` on `xx42yy`: 42 / parse error.
- `float` from `2`: 2.0 / parse error. `keyword` from `foo`: `:foo` / parse error.
- The end position returned by `accept-from-string` is one larger in the fork.
- Separators: `1, 2, 3` / `1,2,3`. A subset presented without `:acceptably`
  has a line break between its elements in the fork.
- `presentation-type-of`: a keyword is `symbol` / `keyword`, `nil` is
  `null` / `symbol`, a list is `expression` / `(sequence t)`.
- `(presentation-subtypep '(or integer string) 'integer)`: `nil nil` / `nil t`.

**Layout.** Nine of the 10 table probes agree exactly; `table.columns` is above.
- Item lists filled by columns, or limited by `:max-width`, still differ:
  `items-full.column-wise` starts its columns at 0, 34, 70 / 0, 30, 64, and
  `:max-width 110` gives two columns / three.
- Graphs drawn as trees: Genera separates the subtrees by one more
  within-generation separation. All merged graphs agree.
- `draw-oval*` centred on (50, 50) with radii 30 and 10: x from 20 to 82 / 10
  to 90. The fork adds the y radius to the x radius.
- Other record bounds differ mostly by rounding: Genera uses whole units,
  extended right and down for outlines; the fork extends by half the line
  thickness on every side. Filled polygons and rectangles agree.

**Regions and transformations.** `point` is one unit wide in Genera. A quarter
turn and a reflection are `rigid-transformation-p` in the fork only. Everything
else outside the next section agrees.

## Where Genera looks wrong

The suite records what Genera does. In these cases I recommend against copying
it; the decision is the lead's.

- `region-intersection` and `region-difference` of two `make-rectangle*` areas
  return a lazy set that claims points outside the result: the intersection of
  (0 0 10 10) and (4 4 16 14) contains (1, 1) and has bounds (0 0 16 14).
  Checked directly in the live image. The same call on two
  `make-bounding-rectangle` objects gives (4 4 10 10).
- An item list whose last row or column is not full signals an array subscript
  error, for example 7 items in 3 columns.
- Containment tests on an ellipse signal an error.
- `(accept-from-string '(member :blue :black) "b")` had not returned after 3 s.
- A subset or an enumerated sequence does not survive its own round trip.

## Mouse input

`oracle.sh input mouse` reaches CLIM frames (`mouse/collect.sh`).

- `input mouse click 160 125` on an integer presentation ran its translator:
  the command received 42. Four sessions gave the same result.
- `input mouse click` on a push button delivered both events at the right
  position, but the release was handled before the press and the callback did
  not run. `mouse move`, `mouse down 1`, one second, `mouse up 1` ran it once.
  Use the separate form for gadgets.

## Checks before the merge

| Run | Result |
| --- | --- |
| suite | 860 checks, 100% pass, exit 0 |
| `transformation.position.translate` changed from 17 to 18 | 1 failure, both values printed, exit 1 |
| one gap unlisted and one agreeing probe listed | exit 1 |
| files restored | exit 0 |
| `scripts/test` | PASS, 87 warnings, baseline 87 |

A first attempt at the wrong-value check passed because the edit had not changed
the file; the row above is the repeat, with the edit confirmed. The layout batch
was collected twice in separate boots: all 58 cases in both runs were identical.
The other batches have one stored run each.

## How to read the comparison

- Symbols are compared by name, and errors only as parse error, undefined
  function, no answer or other. Geometry has a tolerance of 0.001.
- Known gaps are checked both ways: the suite also fails when a listed gap
  starts to agree, so whoever fixes one must remove it from `known-gaps.lisp`.
- `:ID` in each file under `expected/` is the request number in its session.
- The fork's Rubout is sent as Backspace, and Clear Input as `C-M-Backspace`,
  its binding for that command.
- Layout probes draw rectangles of known size, so no result depends on fonts.
- Editor results show the cursor as `|`, which each probe types last.

## Not covered

- Next line, previous line and insert new line (`C-n`, `C-p`, `C-o`): `accept`
  ends at the inserted newline, so the probes showed nothing and were removed.
- The show and scroll commands are only checked to leave the buffer alone.
- Gestures come from the event queue, not from the keyboard.
- Command parsing in the fork was only tried from strings, not in a pane.

## Notes for oracle users

- `oracle.sh up` can fail in `start` on a loaded machine and leave its session
  host running, after which `status` stays `running`. `session.sh` here handles
  that for its own checkout only.
- A process that writes to its terminal stream blocks. `guest/streams.lisp`
  redirects those streams.
- A custom frame `:top-level` must call `enable-frame` itself.
- Give each probe its own process and time limit (`guest/runner.lisp`).
- Several sessions were lost while the machine was short of memory. One ended
  in the middle of the editor batch for no reason I found; the retry passed.
