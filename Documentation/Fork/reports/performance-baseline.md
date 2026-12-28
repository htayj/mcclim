# performance-baseline: what a user feels, against a limit

    nix develop -c scripts/speed-limits c6dc3cef6

measures 20 actions with CLX, SDL2 and the raster image, with this checkout and in turn with
the McCLIM that the fork began from. It compares each with the time that it may take and
prints those that take longer, the ones that a user notices most first. Exit status 1: a
limit does not hold or an action fails. 2: a build or a measurement stopped.

`scripts/compare-speed` answers another question: did a change make something slower? Its
factors do not depend on the machine. The limits here do, so this command is not in the CI.

## The limits

| Limit | For | Reason |
|---|---|---|
| 16 ms | what follows the mouse or a key: typing, highlighting, scrolling | A screen shows 60 pictures in a second. What comes later than the next one lags behind the hand. |
| 100 ms | the answer to a command: a window, a menu, a dialog, a table, a graph, a redisplay | Up to a tenth of a second an answer seems to come from the user's own action. |
| 400 ms | the first window in a fresh Lisp | It comes after loading McCLIM, 2 s or more. A wait that becomes longer by less than a fifth seems the same. |
| 1024 kB | what an hour of work leaves in memory | A program that stays open for a week of 40 hours needs 40 MB more. |

A limit holds if the median of all rounds is within it. "Not always" means that the median is,
but one time in ten is not.

## What is measured

- A time runs from the key, the motion or the call until the server has answered and no event
  is left. Each repetition is one step.
- The first window is measured once in each round, in a fresh Lisp. Loading the libraries is
  not in it.
- Beside it is the first window of a saved image, with the limit of a command. Before saving,
  `prepare-for-save` opened a window of the same class with the same backend, see
  [What the first window costs](first-time.md). The base has no `prepare-for-save`.
- The other actions are done twice before they count. "First time" is the first.
- The garbage collector is set up as SBCL does it, so its pauses are in the times.
- The program has one thread, as with `scripts/compare-speed`.
- The raster image is `:clx-fb`: McCLIM draws into an image and sends that to the X server.
  Two more actions draw into a picture with `:raster`, without a window.
- **Waiting** is the mean time beyond the limit, times how often a user does this in an hour.
  How often is an estimate, in `Tests/speed/limits.lisp`: 3200 keys, 6000 motions of the
  pointer, 1700 steps of scrolling, 30 menus, 10 dialogs. It decides the order, not the verdict.
- **Memory**: the program does all that twice, in the first round. The growth is that of the
  second hour, after a full collection. The variants with 1000 lines or rows are left out.
  "Other memory" is what the process has outside the heap of the Lisp, such as that of SDL.

## The figures

Three rounds with each backend, this checkout at `35c45931c` and `c6dc3cef6` in turn, SBCL 2.6.8 on
a private Xvfb. At most two other Lisps ran on the machine.

### Limits that do not hold

| Action | Backend | Limit, ms | Base | Now | One in ten above | Times an hour | Waiting, s an hour |
|---|---|---:|---:|---:|---:|---:|---:|
| Type a key in a text editor of 1000 lines | sdl2 | 16 | 61.8 | 21.5 | 25.7 | 500 | 3.0 |
| Type a key in a text editor of 1000 lines | clx-ttf | 16 | 41.8 | 21.7 | 24.2 | 500 | 2.9 |
| Type a key in a text editor of 1000 lines | clx-fb | 16 | 60.7 | 21.1 | 24.1 | 500 | 2.7 |
| Show a table of 1000 rows | sdl2 | 100 | 551 | 296 | 341 | 5 | 1.0 |
| Show a table of 1000 rows | clx-ttf | 100 | 531 | 298 | 314 | 5 | 1.0 |
| Show a table of 1000 rows | clx-fb | 100 | 549 | 291 | 295 | 5 | 1.0 |
| Open the first window of a program in a fresh Lisp | sdl2 | 400 | 670 | 464 | 491 | 1 | 0.1 |
| Open the first window of a program in a fresh Lisp | clx-fb | 400 | 541 | 431 | 443 | 1 | 0.0 |
| Open another window | sdl2 | 100 | 130 | 102 | 107 | 10 | 0.0 |
| Open the first window of a program in a saved image | sdl2 | 100 | - | 124 | 127 | 1 | 0.0 |
| Open the first window of a program in a fresh Lisp | clx-ttf | 400 | 488 | 404 | 426 | 1 | 0.0 |

### clx-ttf

| Action | Limit, ms | Base | Now | One in ten above | First time | Holds |
|---|---:|---:|---:|---:|---:|---|
| Open the first window of a program in a fresh Lisp | 400 | 488 | 404 | 426 | 404 | **no** |
| Open another window | 100 | 66.0 | 30.5 | 35.3 | 28.6 | yes |
| Type a key in the input editor | 16 | 3.8 | 1.4 | 1.6 | 7.7 | yes |
| Type a key in a text editor of 100 lines | 16 | 2.3 | 1.0 | 1.2 | 2.8 | yes |
| Type a key in a text editor of 1000 lines | 16 | 41.8 | 21.7 | 24.2 | 24.7 | **no** |
| Type a key in a field of a dialog | 16 | 7.9 | 3.0 | 3.2 | 5.8 | yes |
| Open a dialog of 8 questions | 100 | 25.7 | 11.5 | 13.0 | 12.0 | yes |
| Open a menu of 40 items | 100 | 13.5 | 6.4 | 7.0 | 50.4 | yes |
| Highlight one of 100 presentations | 16 | 1.9 | 1.4 | 1.9 | 22.7 | yes |
| Highlight one of 10,000 presentations | 16 | 3.9 | 4.0 | 11.1 | 1.4 | yes |
| Scroll 10,000 lines by a line | 16 | 2.2 | 0.6 | 0.8 | 0.7 | yes |
| Scroll 10,000 lines by a page | 16 | 2.2 | 1.3 | 1.5 | 1.4 | yes |
| Scroll a table of 1000 rows by a line | 16 | 7.7 | 0.7 | 0.8 | 0.7 | yes |
| Redisplay 300 rows, one changed | 100 | 54.4 | 6.3 | 7.2 | 7.3 | yes |
| Show a table of 100 rows | 100 | 61.4 | 25.3 | 27.7 | 29.6 | yes |
| Show a table of 1000 rows | 100 | 531 | 298 | 314 | 292 | **no** |
| Show a graph of 127 nodes | 100 | 23.7 | 11.0 | 14.2 | 16.8 | yes |
| Draw a table of 100 rows into a picture | 100 | 93.1 | 52.5 | 60.0 | 100 | yes |
| Draw a graph of 127 nodes into a picture | 100 | 98.5 | 43.5 | 46.8 | 43.2 | yes |
| Open the first window of a program in a saved image | 100 | - | 44.4 | 50.1 | 44.4 | yes |

### sdl2

| Action | Limit, ms | Base | Now | One in ten above | First time | Holds |
|---|---:|---:|---:|---:|---:|---|
| Open the first window of a program in a fresh Lisp | 400 | 670 | 464 | 491 | 464 | **no** |
| Open another window | 100 | 130 | 102 | 107 | 101 | **no** |
| Type a key in the input editor | 16 | 11.1 | 1.5 | 1.7 | 8.0 | yes |
| Type a key in a text editor of 100 lines | 16 | 11.5 | 1.0 | 1.2 | 4.7 | yes |
| Type a key in a text editor of 1000 lines | 16 | 61.8 | 21.5 | 25.7 | 26.6 | **no** |
| Type a key in a field of a dialog | 16 | 26.4 | 6.4 | 7.8 | 10.5 | yes |
| Open a dialog of 8 questions | 100 | 128 | 94.6 | 97.2 | 96.6 | yes |
| Open a menu of 40 items | 100 | 103 | 44.0 | 45.7 | 86.8 | yes |
| Highlight one of 100 presentations | 16 | 4.7 | 2.0 | 2.4 | 19.9 | yes |
| Highlight one of 10,000 presentations | 16 | 6.1 | 3.1 | 9.1 | 1.2 | yes |
| Scroll 10,000 lines by a line | 16 | 15.8 | 1.5 | 1.6 | 1.5 | yes |
| Scroll 10,000 lines by a page | 16 | 16.3 | 2.9 | 3.1 | 3.0 | yes |
| Scroll a table of 1000 rows by a line | 16 | 19.0 | 1.6 | 1.8 | 1.6 | yes |
| Redisplay 300 rows, one changed | 100 | 67.9 | 5.6 | 5.7 | 6.6 | yes |
| Show a table of 100 rows | 100 | 74.2 | 27.2 | 28.6 | 28.4 | yes |
| Show a table of 1000 rows | 100 | 551 | 296 | 341 | 290 | **no** |
| Show a graph of 127 nodes | 100 | 41.0 | 13.1 | 14.4 | 19.0 | yes |
| Draw a table of 100 rows into a picture | 100 | 98.6 | 60.2 | 66.5 | 107 | yes |
| Draw a graph of 127 nodes into a picture | 100 | 93.2 | 42.4 | 44.9 | 46.3 | yes |
| Open the first window of a program in a saved image | 100 | - | 124 | 127 | 124 | **no** |

### clx-fb

| Action | Limit, ms | Base | Now | One in ten above | First time | Holds |
|---|---:|---:|---:|---:|---:|---|
| Open the first window of a program in a fresh Lisp | 400 | 541 | 431 | 443 | 431 | **no** |
| Open another window | 100 | 107 | 51.3 | 54.5 | 48.5 | yes |
| Type a key in the input editor | 16 | 4.6 | 1.4 | 1.7 | 6.9 | yes |
| Type a key in a text editor of 100 lines | 16 | 8.1 | 1.1 | 1.1 | 6.1 | yes |
| Type a key in a text editor of 1000 lines | 16 | 60.7 | 21.1 | 24.1 | 27.2 | **no** |
| Type a key in a field of a dialog | 16 | 24.7 | 5.8 | 6.7 | 8.4 | yes |
| Open a dialog of 8 questions | 100 | 67.6 | 18.4 | 22.1 | 19.0 | yes |
| Open a menu of 40 items | 100 | 17.2 | 8.0 | 8.7 | 47.8 | yes |
| Highlight one of 100 presentations | 16 | 1.9 | 1.5 | 1.6 | 20.3 | yes |
| Highlight one of 10,000 presentations | 16 | 3.0 | 2.5 | 6.1 | 0.8 | yes |
| Scroll 10,000 lines by a line | 16 | 8.4 | 2.7 | 2.9 | 2.8 | yes |
| Scroll 10,000 lines by a page | 16 | 8.7 | 4.2 | 4.3 | 4.2 | yes |
| Scroll a table of 1000 rows by a line | 16 | 10.0 | 2.8 | 3.1 | 2.7 | yes |
| Redisplay 300 rows, one changed | 100 | 58.7 | 6.4 | 7.3 | 8.1 | yes |
| Show a table of 100 rows | 100 | 66.8 | 30.1 | 31.3 | 31.1 | yes |
| Show a table of 1000 rows | 100 | 549 | 291 | 295 | 286 | **no** |
| Show a graph of 127 nodes | 100 | 31.9 | 14.0 | 15.1 | 20.0 | yes |
| Draw a table of 100 rows into a picture | 100 | 97.3 | 57.2 | 59.9 | 95.0 | yes |
| Draw a graph of 127 nodes into a picture | 100 | 97.8 | 39.5 | 45.4 | 41.2 | yes |

- The key in 1000 lines and the table of 1000 rows take the same on all three. Their time is not
  in the backends. A key in 100 lines takes 1 ms, so its time grows with the text.
- A window costs 70 to 80 ms more on SDL2 than on CLX. That is why a further window does not hold
  there, and why a dialog only just does. The cause was not looked for.
- No action needs more than with the base, beyond the noise.
- The first menu and the first highlighting in a program take longer than the later ones, see
  "First time". They do not count for the verdict.

The memory, one run on another machine, growth in the second hour of work in kB, limit 1024:

| Backend | Memory | Base | Now | In all |
|---|---|---:|---:|---:|
| clx-ttf | Lisp heap | 30 | 34 | 99,827 |
| clx-ttf | Other memory | -352 | -108 | 66,524 |
| sdl2 | Lisp heap | 276 | 21 | 115,627 |
| sdl2 | Other memory | 512 | -2,392 | 78,564 |
| clx-fb | Lisp heap | - | 38 | 102,004 |
| clx-fb | Other memory | - | -144 | 67,732 |

The memory of the X server is not measured. The base with clx-fb was too slow to finish this work in the 20 minutes it has.

## The checks

`scripts/test-speed-limits` gives the report invented rounds and checks eight verdicts.

Planted: `scroll-extent` waits 20 ms and keeps 4 kB each time. One round with CLX, two actions and
the memory, on a slower machine. The command says that scrolling by a line (22.8 ms) and the Lisp
heap (12,259 kB in an hour) do not hold, and that highlighting (6.9 ms) does. Without the plant,
in the same place, scrolling takes 2.9 ms, the heap grows by 49 kB, and the exit status is 0.

## What it does not see

- A real screen, a graphics card or a window manager.
- Programs whose event loop has a thread of its own.
- Why an action is slow.
