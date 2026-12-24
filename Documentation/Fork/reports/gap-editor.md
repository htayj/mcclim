# gap-editor: input editor commands as in CLIM on Genera

Branch `w/gap-editor`, based on master `7d83fd7f`.

- **Every input editor gap in the brief is closed**, one commit per item. `C-k` is
  unchanged.
- **`with-accept-help` is defined and `completing-from-suggestions` names its
  keywords.** The default help text for `accept` still needs a form in `accept.lisp`.
- **`C-v` no longer pastes.** It scrolls, also in text fields. `C-y` pastes instead.
- **Two recorded differences are left from before**, `C-M-d` and `C-(`; the new
  comparison lists three more that are not fixed.

## Gates

Run on the code of `c8cdb864`. Master had no commits after the base, so there was
nothing to merge.

| Command | Result |
|---|---|
| `scripts/properties`, seeds 1 to 12 | exit 0 on each, 1195 checks pass, 0 fail |
| `scripts/properties --planted`, seeds 1 to 3 | exit 0 on each, 98 of 98 defects caught by a pin |
| `scripts/test` | exit 0, 49 and 2262 checks pass, 87 warnings (baseline 87) |
| `scripts/parity-genera` | exit 0, 843 checks pass |
| `scripts/gui-replay-all` | exit 0, 19 runs |

One warning in `standard-presentations.lisp` names the type `number` where the
baseline names `real`. The number of warnings is the same.

## What changed

| Commit | Item |
|---|---|
| `79713d7d` | `C-`, `M-` and `C-M-` digits and minus accumulate a count; `C-u` multiplies it by 4 |
| `8ded00c9`, `fdecaab6` | `C-M-f`, `C-M-b`, `C-M-k`, `C-M-Backspace`, `C-M-t` on expressions |
| `2d186c19` | `M-(` inserts a pair of parentheses |
| `796addb0` | `M-u`, `M-l`, `M-c` |
| `a6dc2cb3` | `M-t` |
| `794fb4e3`, `c8cdb864` | `C-v` and `M-v` scroll the output, a page or as many lines as the count |
| `ba1e2a2f`, `29f235f7` | `M-y` after `M-Backspace` and `C-y` gives the previous kill |
| `2dbf2d8e` | `C-d` and Backspace with a count above 1 save the text in the kill ring |
| `ff2199b7` | `with-accept-help` |
| `b973c8fa` | Keywords of `completing-from-suggestions` |
| `2d39a6bb`, `6e5a0c21` | 53 more editor cases in the parity suite |

`ba1e2a2f` says that equal kills in a row make one entry. `29f235f7` takes that
part back, because it would change what `C-k` stores.

## What applications notice

These hold for text fields and text editors as well as `accept`, unless noted.

- **`C-v` scrolls.** Paste is on `C-y`, which takes the clipboard when it holds
  something other than the newest kill, and in the context menu of text gadgets.
- **`C-M-Backspace` deletes an expression** instead of clearing the input. Clearing
  is on `C-M-Shift-Backspace`.
- Digits and minus with Control or Meta no longer reach the application while an
  editor reads.
- A count repeats motion, deletion and typed characters. A negative count
  reverses motion and deletion.
- `M-t`, `M-u`, `M-l`, `M-c`, `M-(` and the `C-M-` keys above are now taken.
- A deletion with a count goes into the kill ring and the clipboard.
- The scrolling commands move the standard output pane of the frame. In a text
  gadget they still move the cursor by lines.
- Help and possibilities gestures in `accept` show the help of `with-accept-help`,
  and beep when there is none. When completing, the help comes before the
  possibilities.
- A misspelled keyword of `completing-from-suggestions` is an error at expansion.

In-tree keystrokes found by a search for Control and Meta: Clouseau has `M-l` and
`Examples/selections-test.lisp` has `C-v`. Neither was tried in a running
application.

## Where the fork differs from Genera on purpose

`|` is the cursor. All values are from CLIM 72 on Genera. Those marked * are in
`known-gaps.lisp`; the others were probed by hand.

| Case | Genera | Fork | Reason |
|---|---|---|---|
| `C-- C-2 C-b` * | moves 8 | moves 2 | Minus counts as the first digit: -1 * 10 + 2 |
| `C-- x` on `\|ab` * | character goes to the end | goes to the cursor | Broken in Genera |
| `C-M-f` on `#(a b) c` * | stops after `a` | crosses the vector | `C-M-b` crosses it in Genera |
| `C-M-f` on `("a)" b) c` * | stops at the `)` in the string | crosses the list | As above |
| `C-M-t` on `(a)(b)` * | `(b))(a` | `(b)(a)` | Genera splits an expression |
| `C-M-t` on `(a)  (b)` * | moves one separator character | separator kept | Broken in Genera |
| `M-t` on `abc, def` * | `def abc,` | `def, abc` | As above |
| `M-u` with a count that is too large * | changes nothing | changes the words there are | `M-c` does so in Genera |
| `M-c` with a negative count * | changes nothing | changes the words before | `M-u` does so in Genera |
| `with-accept-help` mode `:append` | signals an error | appends | The specification has this mode as the default |

## Not fixed

Found while probing. The first four are in `known-gaps.lisp`.

- One uncounted `C-d` right after a kill joins that kill in Genera, not here.
- `C-2 C-y` yanks the second entry in Genera. The fork ignores counts for `C-y`.
- `M-f`, `M-b`, `M-d` and `M-Backspace` stop at punctuation in Genera and only at
  spaces here. `M-t` and the case commands use Genera's words.
- `C-M-d` and `C-(` have no binding. An unbound Control key ends the input in Genera.
- Genera keeps one entry for equal kills in a row. The fork keeps each, and `M-y`
  skips the equal ones, so `C-k` is unaffected.
- Accelerator gestures do not see the count: `stream-input.lisp` reads it from the
  inner stream. That file is not in this branch's area.

## Needed in `accept.lisp`

`accept` has no default help, because `accept.lisp` belongs to another worker. This
form goes into the `nest` of `accept-1`, before `with-input-context`:

    (with-accept-help
        (((:top-level-help :establish-unless-overridden)
          (lambda (stream action string)
            (declare (ignore action string))
            (write-string "You are being asked to enter " stream)
            (describe-presentation-type type stream)
            (write-char #\. stream)))))

It has not been compiled or run.

## Tests

Each new property has a planted defect or shares one, and each defect has a pin.

The new tests ran against the product code of `7d83fd7f`, without the
`with-accept-help` tests, which do not compile there: 39 of 83 checks fail, among
them a case for every item. For `with-accept-help` the failure before is that the
macro has no definition.

The properties found two defects in the new code before the gates:

- `C-M-f` stopped at a parenthesis inside `|a (b|` in a list (`fdecaab6`).
- `C-- C-v` moved a page instead of a line (`c8cdb864`).

## Not run

- Applications by hand, on CLX or SDL2. The GUI replays do not press the new keys.
- `:append` and the scrolling keys in the parity suite: Genera signals an error for
  the first, and the suite compares only the text for the second.
