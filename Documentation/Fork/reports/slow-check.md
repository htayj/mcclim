# slow-check: noticing a change that makes McCLIM slower

    nix develop -c scripts/compare-speed master

builds the merge base (or any commit or directory) and this checkout, measures 23 actions with
each of them in turn, five rounds, and prints what needs more than before. Exit status 1: something
needs more. 2: nothing was compared. The CI job `speed` does the same for each push, puts the table
into its summary and keeps the numbers of each round as an artifact. It blocks nothing yet.

## What is measured

| Measure | How |
|---|---|
| Processor time | of the Lisp process, without the X server |
| Elapsed time | until the server has answered and no event is left |
| Allocated | bytes, `get-bytes-consed` |
| X requests, bytes sent to X | counted where CLX empties its buffer |
| Records visited | calls of the function given to one of the three `map-over-output-records` functions |
| Repaints | calls of `handle-repaint` |
| Layouts | calls of `compose-space` |

The actions are in `Tests/speed/actions.lisp`: windows, resizing, a menu, writing lines, a log, a
table, a graph, shapes, scrolling, repainting, the pointer and a click over 10,000 presentations,
typing in the input editor, a text editor and a command, and three redisplays. To add one, write a
`define-action` with the body to measure in `repeat`.

The program runs in one thread and the port has no process of its own. So each exposure is handled
at the same place in every run, and the counts do not depend on the machine. The counters slow the
program down. They are installed after the times are taken, in the first round only.

An action that fails with the base only is shown as new. One that fails with the candidate is
named and counts as a failure.

## When something counts as more

All rounds of the candidate must be above the median of the base times a factor plus a margin. One
disturbed round changes neither side. The same rule the other way round lists what needs less.

| Measure | Factor | Margin | Differs between runs of the same code |
|---|---|---|---|
| X requests | 1.05 | 5 | never |
| Records visited | 1.05 | 20 | never |
| Repaints, layouts | 1.05 | 1 | never |
| Sent to X | 1.05 | 1 kB | never |
| Allocated | 1.05 | 16 kB | by 2.2 % or 70 kB of 35 MB at most |
| Processor time | 1.3 | 1 ms | see below |
| Elapsed time | 1.5 | 2 ms | see below |

The factor for the counts is not about noise: a change may need a few more. A slowdown that adds
no request, record, repaint, layout or garbage is seen only by its time, so one below 30 % stays
hidden. The figures of each round are in the artifact for a closer look.

**An intended price** is shown too. The report says what it is; whether it is worth it is for the
reader.
