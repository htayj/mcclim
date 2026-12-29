# slow-check: noticing a change that makes McCLIM slower

    nix develop -c scripts/compare-speed master

builds the merge base (or any commit or directory) and this checkout, measures 28 actions with
each of them in turn, eight rounds, and prints what needs more than before. Exit status 1: something
needs more. 2: nothing was compared. The CI job `speed` does the same for each push, on CLX with all
measures and on SDL2 with the steady counts only, puts the tables into its summary and keeps the
numbers of each round as an artifact. It blocks nothing yet.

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

They are measured on the port `:clx-ttf`, which applications normally use, with the resolution set
to 96 dpi, so that the fonts have the same size on every screen. `--backend clx` measures with the
fonts of the X server, whose lines are less than half as high. A window then shows more lines,
scrolls less and draws text in another way: opening and closing a window with 20 lines makes 91
repaints there and 433 with `:clx-ttf`. On CLX the CI measures `:clx-ttf` only. The job took
6 minutes with `clx`, and both do not fit into the 10 minutes it may take.

The program runs in one thread and the port has no process of its own. So each exposure is handled
at the same place in every run, and the counts do not depend on the machine. The counters slow the
program down. They are installed after the times are taken, in the first round only.

An action that fails with the base only is shown as new. One that fails with the candidate is
named and counts as a failure.

## When something counts as more

The median of the candidate must be above the median of the base times a factor plus a margin, and
in at least 95 % of all pairs of a round of each side the candidate must need more. A disturbed
round changes few pairs, and more rounds do not make the rule stricter. The same rule the other
way round lists what needs less.

| Measure | Factor | Margin | Differs between runs of the same code |
|---|---|---|---|
| X requests | 1.05 | 5 | never |
| Records visited | 1.05 | 20 | never |
| Repaints, layouts | 1.05 | 1 | never |
| Sent to X | 1.05 | 1 kB | never |
| Allocated | 1.05 | 16 kB | to 1.022 times |
| Processor time | 1.2 | 0.5 ms | to 1.08 times |
| Elapsed time | 1.3 | 1 ms | to 1.06 times |

The factor for the counts is not about noise: a change may need a few more. A slowdown that adds
no request, record, repaint, layout or garbage is seen only by its time, so one below 20 % stays
hidden. The figures of each round are in the artifact for a closer look.

From 8 rounds on, a time below its limit that is higher in at least 80 % of the pairs is listed
under "Probably slower". It does not change the exit status.

**The place of the code in memory** changes the time of the same instructions, for some actions by
8 % (standard deviation), so one build of each side cannot prove a small slowdown. A small
difference in time, also one under "Probably slower", is a reason to measure with `--strict`.

`--strict` is for a quiet machine and refuses fewer than 8 rounds. Each round loads both sides with
functions of random size between their files, and runs with the stack at a random place. The
processor time then scatters too much for the rule of the pairs: of slowdowns of 20 % it would
find four in ten with 20 rounds. So the means over the rounds are compared, with their error:

- **more**: at least 5 % and 0.1 ms more, and more than three errors above zero. From 10 % on that
  is enough. Below 10 % the instructions must be more by 1 % as well. It changes the exit status.
- **more time for the same instructions**: below 10 %, and the instructions are not more.
- **count the instructions first**: below 10 %, on a machine that does not let programs count. It
  changes the exit status, as nobody knows yet.
- **open, more layouts**: between two and three errors above zero.
- **Seen from**: the slowdown that this run finds in nine of ten cases. A smaller one can stay
  hidden, so an empty row is no proof that there is none.

The mean is that of the logarithms without the lowest and the highest tenth. In 20 real rounds with
one of them made three times as long, it moves by 0.8 %, the mean of all logarithms by 5.6 %.
The other measures keep the usual limits.

**Two builds can differ although they do the same.** The rounds move the files against each other, but
not what lies inside a file. So the error covers the noise of one build, not the difference between
two. One comparison of 20 rounds, elapsed time, has shown it:

| Action | Time | Error | Instructions |
|---|---:|---:|---:|
| Open a dialog of 8 questions | +7.2 % | 1.7 % | +0.03 % |
| Open a menu of 40 items | +6.0 % | 2.0 % | +0.02 % |

That the same code compared with itself stays quiet, however often, shows only the noise of one
build. This is why `--strict` counts the instructions of each action that takes more time, three times
for each side, and prints them beside the time. The count of a pass is the lowest one of its
repetitions. A garbage collection counts as instructions too: a table of 1000 rows takes 954 million
without one, the same within 0.1 % in every pass, and 995 to 1179 million with one.

It works the other way round too: `Clear 200 small areas` took 4.2 % more in another comparison, with
an error of 0.9 %, and 3.4 % more instructions. That was a small real price.

The count does not clear a large slowdown. More misses of the cache cost time without an instruction,
so from 10 % on it stays **more** when the instructions are the same.

**The proof.** A build with a planted slowdown of 12 % was compared with one without it, 20 rounds on
CLX. `--strict` reported 8 of the 10 actions as **more**:

| Action | Change | Error | Verdict |
|---|---:|---:|---|
| Type a key at the end of 1000 lines | +14.9 % | 2.2 % | more |
| Redisplay 300 rows, one changed | +14.4 % | 3.8 % | more |
| Open and close a window of gadgets | +14.3 % | 1.5 % | more |
| Show a graph of 127 nodes | +12.7 % | 1.6 % | more |
| Draw 400 shapes | +12.6 % | 1.6 % | more |
| Show a table of 1000 rows | +12.4 % | 1.9 % | more |
| Clear 200 small areas | +11.2 % | 1.4 % | more |
| Open a menu of 40 items | +10.9 % | 2.0 % | more |
| Add a line to a log and scroll | +11.7 % | 2.9 % | not reported: 0.09 ms, below the limit of 0.1 ms |
| Scroll by a line, five times | +8.4 % | 3.3 % | open, more layouts |

So two were not found, and the table shows why. The planted build compared with itself gave no
alarm, and neither did ten other comparisons of a build with itself, eight of them with layouts.

**An intended price** is shown too. The report says what it is; whether it is worth it is for the
reader.

## Counts only

    nix develop -c scripts/compare-speed --backend sdl2 --counts master

measures one round and compares only the visited records, the repaints and the layouts, with the
limits of the table above. Time and memory are left out of the verdict.

In ten runs of the same code on SDL2 these three counts were the same for all 28 actions. The
allocated bytes were the same for two actions only. Requests and bytes sent are always 0 there.
Two of the runs went at a time, on a machine with 8 cores that did other builds and tests meanwhile
(load 3.7 to 5.7), so other work does not move the counts.
The CI does this after the comparison on CLX, also when that one found something.

## The noise on the machines of the CI

A push to the branch `measure/slow-check` starts `.github/workflows/speed-noise.yml`: ten jobs that
compare the commit with itself, and two that apply a patch from `Tests/speed/planted` first. Repeat
it after changes to the actions or the limits.

| Run | Rounds | Jobs | Worst processor time | Worst elapsed time | A job takes |
|---|---|---|---|---|---|
| 1, ad43d71a | 5 | 8 | 1.26 | 1.25 | 3 to 5 min |
| 2, 114ef159 | 8 | 10 | 1.08 | 1.06 | 4 to 6 min |

Both runs used `--backend clx`. With `:clx-ttf` the noise on these machines is not known yet; eight
rounds on another machine with other work gave no false alarm.

The numbers are the lowest round of one side over the median of the other one, in both directions,
for the worst action. The jobs of both runs, with the planted ones, had six kinds of processor. All
115 counts were the same in every job of a run. Neither run gave a false alarm.

The runs themselves used wider limits, up to 1.3 and 1 ms for processor time. That was too wide:
run 2 missed one of the two typing actions below. The limits in the table above were chosen after
it. With them `compare.lisp` gives no false alarm on the recorded rounds of all 18 jobs. They have
not been through a run of their own.

## The planted slowdowns

| Patch | What it does | Found by |
|---|---|---|
| `scrolling-repaints` | scrolling repaints instead of copying pixels | requests 338 to 669, records 18 to 242, bytes to X, allocation |
| `cursors-move-lines` | takes back a faster comparison of two input cursors | time only: a key in 1000 lines 50 to 90 ms in the middle, 101 to 147 ms at the end; every count stays |

These are the figures with `:clx-ttf`, from five rounds on a machine that is slower than those of the
CI. There, with `clx`, the two keys took 22 to 30 ms and 36 to 53 ms.

`scripts/test-compare-speed` gives the comparison invented rounds and checks its verdicts, among
them one disturbed round, an action that fails, and seven with `--counts`.

## What it does not see

- Contention between processes, as there is only one.
- On SDL2 in the CI: time and memory, whose noise is not known there, and what is sent to the
  screen, which is counted on CLX only.
- What only the X server does: only the elapsed time has it.
- Actions that are not in the list.

## Slow places found on the way

Not changed here. The figures are those with `--backend clx`.

- A table of 1000 rows visits 1.2 million records, so its cost grows faster than its rows.
- 200 lines that are written one at a time to a pane that is shown make 863 repaints and 7969 requests.
- A key in a text editor pane of 1000 lines sends 1012 requests: every line is drawn again.
- On SDL2 opening and closing a window allocates 104 MB and takes 360 ms, on CLX 2.6 MB and 30 ms.
