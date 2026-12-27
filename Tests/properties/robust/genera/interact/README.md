# Probes for input, highlighting and pointer tracking

The forms behind `Documentation/Fork/reports/fix-interact.md`, and what CLIM 72.0
on Genera 8.5 answered. Nothing runs them automatically.

`start` opens a frame at (100, 80), 400 by 400, whose process evaluates the form
that the other files give it. `log` returns what was recorded, `stop` ends the
process. Between the two the frame needs real input:

    cd Tools/genera-oracle
    ./oracle.sh up
    P=../../Tests/properties/robust/genera/interact
    ./oracle.sh eval $P/start.lisp
    ./oracle.sh input mouse move 900 700
    ./oracle.sh eval $P/tracking.lisp
    ./oracle.sh eval $P/log.lisp
    ./oracle.sh down

| Form | Input | Answer |
|---|---|---|
| `tracking` | pointer outside of the frame | one motion clause, `TOP-LEVEL-SHEET` at (-1 -1) |
| | moved to another place outside | no further clause |
| | moved to (200, 130), in the pane | `APPLICATION-PANE` at (97 47) |
| `sequence` | Return | `(1 2)`, type `(SEQUENCE INTEGER)` |
| `enumerated` | Return | `(1 2)`, type `(SEQUENCE-ENUMERATED INTEGER INTEGER)` |
| `subset` | Return | `(:RED :BLUE)`, type `(SUBSET-COMPLETION (:RED :GREEN :BLUE))` |
| `subset-nil`, `sequence-nil` | Return | `NIL` |
| `sequence-bare` | Return | none, `accept` goes on waiting |
| `gesture` | pointer to (200, 130), to (240, 150), to (900, 700) | nothing returned; the default handler is `NIL` |
| | click at (200, 130) | one `POINTER-BUTTON-PRESS-EVENT`, nothing for the release |
| | `x`, `q` | the characters |
| `wrapped` | click at (300, 400), a number, Return | see below |
| `highlight` | pointer to (130, 95), on the presentation | `:HIGHLIGHT` |
| | pointer to (900, 700), outside of the frame | `:UNHIGHLIGHT` |

`wrapped`: the prompt takes three lines. After `accept` the cursor is at (232 28),
the end of the input on the third line, and after `fresh-line` at (0 42). The output
history is (0 0 384 40).
