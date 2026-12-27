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

An action that fails with the base only is shown as new. One that fails with the candidate only is
named and counts as a failure.
