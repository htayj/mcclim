# Report: `parity-behave`

2026-12-23, branch `w/parity-behave`. 677 probes run unchanged on CLIM 72.0
(Genera 8.5) and on the fork. 495 agree and 182 disagree. The disagreements are
listed as known gaps in 25 groups. No product code was edited.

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
| layout | 61 | 28 |
| presentations | 108 | 13 |
| types | 83 | 28 |
| commands | 59 | 28 |
| editor | 45 | 17 |
| accept | 147 | 49 |
| total | 677 | 182 |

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

**Commands.** `accept-from-string` with type `command` or `command-name`
always signals an error in the fork, because the string stream has no method
for `presentation-replace-input` or `(setf stream-activator)`. `"Show Page 3"`
gives `(com-show-page 3)` / no applicable method. Also:
- `find-command-from-command-line-name` ignores case in Genera only.
- Unparsing leaves a trailing space (`"Parity Base"` / `"Parity Base "`) and
  prints keywords in lower case (`:Loud Yes` / `:loud Yes`).
- `command-present-in-command-table-p` accepts a table name in the fork and
  signals an error for one in Genera.

**Presentation types.**
- `describe-presentation-type` signals an error in the fork for `member`,
  `subset` and `null-or-type` ("unknown presentation type"). For others it drops
  detail: `an integer between 0 and 10` / `an integer`,
  `an integer or a string` / `an or`, `a sequence of integers` / `a sequence`.
  Plurals are `three integers` / `3 integers`.
- `accept-from-string` with `:default 9` on an empty string: 9 / parse error.
- `accept-from-string` with `:start 2 :end 4` on `xx42yy`: 42 / parse error.
- `float` from `2`: 2.0 / parse error. `keyword` from `foo`: `:foo` / parse error.
- `character` from `a`: a character / the string `"a"`.
- The end position returned by `accept-from-string` is one larger in the fork.
- Separators: `1, 2, 3` / `1,2,3`. A subset presented without `:acceptably`
  has a line break between its elements in the fork.
- `presentation-type-of`: a keyword is `symbol` / `keyword`, `nil` is
  `null` / `symbol`, a list is `expression` / `(sequence t)`.
- `(presentation-subtypep '(or integer string) 'integer)`: `nil nil` / `nil t`.

**Layout.** All 10 table probes agree exactly.
- Item lists: columns have equal widths in Genera, their own widths in the fork.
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

## Checks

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
