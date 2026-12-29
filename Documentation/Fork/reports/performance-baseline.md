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

Twenty rounds with each backend, McCLIM at `1508a46f3` and at `c6dc3cef6` in turn, SBCL 2.6.8 on a
private Xvfb, all on one processor of a machine that did nothing else. Each round had the code and
the stack at other places in memory. The two actions that scroll 10,000 lines are not in it, as the
base takes too long to write them.

### Limits that do not hold

| Action | Backend | Limit, ms | Base | Now | One in ten above | Times an hour | Waiting, s an hour |
|---|---|---:|---:|---:|---:|---:|---:|
| Show a table of 1000 rows | clx-fb | 100 | 633 | 299 | 359 | 5 | 1.0 |
| Show a table of 1000 rows | sdl2 | 100 | 637 | 285 | 319 | 5 | 1.0 |
| Show a table of 1000 rows | clx-ttf | 100 | 623 | 290 | 327 | 5 | 1.0 |
| Open the first window of a program in a fresh Lisp | sdl2 | 400 | 776 | 556 | 684 | 1 | 0.2 |
| Open another window | sdl2 | 100 | 89.8 | 103 | 114 | 10 | 0.1 |
| Open the first window of a program in a fresh Lisp | clx-fb | 400 | 644 | 437 | 520 | 1 | 0.0 |
| Open the first window of a program in a fresh Lisp | clx-ttf | 400 | 597 | 428 | 490 | 1 | 0.0 |
| Open the first window of a program in a saved image | sdl2 | 100 | - | 132 | 141 | 1 | 0.0 |
| Open a dialog of 8 questions | sdl2 | 100 | 89.5 | 98.1 | 103 | 10 | 0.0 |

### clx-ttf

| Action | Limit, ms | Base | Now | One in ten above | First time | Holds |
|---|---:|---:|---:|---:|---:|---|
| Open the first window of a program in a fresh Lisp | 400 | 597 | 428 | 490 | 428 | **no** |
| Open another window | 100 | 73.2 | 34.3 | 37.1 | 38.7 | yes |
| Type a key in the input editor | 16 | 4.5 | 2.1 | 2.6 | 10.1 | yes |
| Type a key in a text editor of 100 lines | 16 | 2.7 | 1.1 | 1.3 | 3.1 | yes |
| Type a key in a text editor of 1000 lines | 16 | 68.6 | 5.4 | 5.9 | 6.8 | yes |
| Type a key in a field of a dialog | 16 | 9.6 | 4.4 | 5.0 | 8.6 | yes |
| Open a dialog of 8 questions | 100 | 31.5 | 15.6 | 17.2 | 16.0 | yes |
| Open a menu of 40 items (1) | 100 | 15.7 | 8.3 | 10.8 | 60.1 | yes |
| Highlight one of 100 presentations | 16 | 2.5 | 2.3 | 3.0 | 27.8 | yes |
| Highlight one of 10,000 presentations | 16 | 5.8 | 5.5 | 13.4 | 1.8 | yes |
| Scroll a table of 1000 rows by a line | 16 | 8.8 | 1.1 | 1.4 | 1.7 | yes |
| Redisplay 300 rows, one changed | 100 | 64.2 | 8.9 | 10.7 | 11.5 | yes |
| Show a table of 100 rows | 100 | 69.3 | 32.4 | 35.6 | 36.2 | yes |
| Show a table of 1000 rows | 100 | 623 | 290 | 327 | 283 | **no** |
| Show a graph of 127 nodes | 100 | 26.6 | 13.9 | 15.5 | 20.7 | yes |
| Draw a table of 100 rows into a picture | 100 | 106 | 61.8 | 71.7 | 120 | yes |
| Draw a graph of 127 nodes into a picture | 100 | 102 | 43.9 | 51.8 | 47.8 | yes |
| Open the first window of a program in a saved image | 100 | - | 53.4 | 59.4 | 53.4 | yes |

### sdl2

| Action | Limit, ms | Base | Now | One in ten above | First time | Holds |
|---|---:|---:|---:|---:|---:|---|
| Open the first window of a program in a fresh Lisp | 400 | 776 | 556 | 684 | 556 | **no** |
| Open another window | 100 | 89.8 | 103 | 114 | 104 | **no** |
| Type a key in the input editor | 16 | 9.8 | 1.9 | 2.3 | 10.2 | yes |
| Type a key in a text editor of 100 lines | 16 | 9.8 | 1.0 | 1.2 | 4.6 | yes |
| Type a key in a text editor of 1000 lines | 16 | 81.8 | 5.3 | 5.7 | 8.2 | yes |
| Type a key in a field of a dialog | 16 | 27.5 | 7.2 | 8.5 | 11.4 | yes |
| Open a dialog of 8 questions | 100 | 89.5 | 98.1 | 103 | 99.0 | not always |
| Open a menu of 40 items (1) | 100 | 69.0 | 44.2 | 46.6 | 95.5 | yes |
| Highlight one of 100 presentations | 16 | 2.5 | 2.4 | 3.1 | 23.3 | yes |
| Highlight one of 10,000 presentations | 16 | 4.5 | 4.8 | 13.0 | 1.5 | yes |
| Scroll a table of 1000 rows by a line | 16 | 16.1 | 2.0 | 2.4 | 2.2 | yes |
| Redisplay 300 rows, one changed | 100 | 75.7 | 8.0 | 9.9 | 11.1 | yes |
| Show a table of 100 rows | 100 | 79.3 | 31.9 | 35.2 | 34.6 | yes |
| Show a table of 1000 rows | 100 | 637 | 285 | 319 | 281 | **no** |
| Show a graph of 127 nodes | 100 | 40.9 | 14.3 | 15.6 | 21.8 | yes |
| Draw a table of 100 rows into a picture | 100 | 108 | 62.5 | 72.9 | 119 | yes |
| Draw a graph of 127 nodes into a picture | 100 | 103 | 44.2 | 53.9 | 46.3 | yes |
| Open the first window of a program in a saved image | 100 | - | 132 | 141 | 132 | **no** |

### clx-fb

| Action | Limit, ms | Base | Now | One in ten above | First time | Holds |
|---|---:|---:|---:|---:|---:|---|
| Open the first window of a program in a fresh Lisp | 400 | 644 | 437 | 520 | 437 | **no** |
| Open another window | 100 | 122 | 59.3 | 71.2 | 61.3 | yes |
| Type a key in the input editor | 16 | 6.6 | 1.7 | 2.2 | 9.7 | yes |
| Type a key in a text editor of 100 lines | 16 | 10.8 | 1.1 | 1.4 | 7.6 | yes |
| Type a key in a text editor of 1000 lines | 16 | 86.2 | 5.0 | 5.7 | 11.0 | yes |
| Type a key in a field of a dialog | 16 | 27.3 | 8.3 | 10.6 | 12.3 | yes |
| Open a dialog of 8 questions | 100 | 78.6 | 24.9 | 29.9 | 25.2 | yes |
| Open a menu of 40 items (1) | 100 | 20.0 | 10.9 | 13.6 | 60.8 | yes |
| Highlight one of 100 presentations | 16 | 2.1 | 1.9 | 2.3 | 26.6 | yes |
| Highlight one of 10,000 presentations | 16 | 3.9 | 3.5 | 10.6 | 1.2 | yes |
| Scroll a table of 1000 rows by a line | 16 | 12.4 | 4.4 | 5.2 | 4.6 | yes |
| Redisplay 300 rows, one changed | 100 | 70.6 | 7.8 | 12.3 | 10.6 | yes |
| Show a table of 100 rows | 100 | 73.9 | 34.5 | 42.5 | 38.3 | yes |
| Show a table of 1000 rows | 100 | 633 | 299 | 359 | 292 | **no** |
| Show a graph of 127 nodes | 100 | 36.1 | 16.8 | 19.6 | 23.4 | yes |
| Draw a table of 100 rows into a picture | 100 | 108 | 63.3 | 83.9 | 122 | yes |
| Draw a graph of 127 nodes into a picture | 100 | 103 | 44.2 | 56.1 | 48.1 | yes |

(1) The time ends when the menu is laid out and drawn by us, not when the window system has shown it.
The action waits for that now, so later figures cannot be compared with these.

- The table of 1000 rows takes the same on all three. Its time is not in the backends.
- **On SDL2 a window and a dialog open more slowly than with the base**, in nearly every pair of
  rounds: 90 to 103 ms and 90 to 98 ms. The likely cause is the smallest and the largest size of a
  window, which the base does not set: SDL waits about 20 ms until they are confirmed. The revision
  measured still waits; see "No waiting for a hidden window" in
  [the report on SDL2 windows](sdl2-geometry.md) for the mend.
- Every other action is faster than with the base, except the highlighting, which takes the same.
- The first menu and the first highlighting in a program take longer than the later ones, see
  "First time". They do not count for the verdict.

### The first window in a fresh Lisp after two mends

Two changes came after the tables above: sheets with nothing to show are not redisplayed, and the
dispatch code that SBCL compiled for the first window is kept from the build. The second was measured
against the revision with the first (`bd6cdcc2a` against `87c75caee`), on the machine of the tables, 20
rounds of the old and 40 of the new, each with the code at other places in memory. Elapsed
milliseconds:

| Backend | Limit | Before | Now | Middle half | Highest | Rounds above the limit | Holds |
|---|---:|---:|---:|---:|---:|---:|---|
| clx-ttf | 400 | 444 | 305 | 283 to 339 | 408 | 2 of 40 | yes |
| sdl2 | 400 | 568 | 404 | 388 to 431 | 508 | 21 of 40 | **no** |

**On SDL2 the limit does not hold, and it stays where it is.** About half of what is left is the
garbage collection of the next section. Fewer optimised constructors would save about 18 ms, by the
time SBCL takes to compile them. They would have to be written in a second way for a gain that nobody
feels, so that is left alone.

Opening another window, a dialog or a menu, a key in a dialog and a redisplay need no more than
before: no time is proven to be higher on either backend, and with CLX the instructions differ by at
most 0.14 %.

### The garbage collection at the first window with SDL2

Nearly every first window with SDL2 in a fresh Lisp has a garbage collection of about 200 ms. It is no
work of the window: loading has filled the memory, so the next collection is due. What a program can
do, two or three fresh Lisps each on a machine that also did other work, at `058c84688`:

| What the program does | Collection in the window, ms | Window, elapsed ms | Before the window |
|---|---:|---:|---|
| Nothing | 222, 239 | 485, 494 | |
| `(setf (sb-ext:bytes-consed-between-gcs) (* 200 1024 1024))` **before** it loads McCLIM | 53 to 62 | 353 to 371 | 297 MB in use, not 164 |
| `(sb-ext:gc)` after loading | 0 | 333 to 399 | the collection takes 98 to 107 ms |
| `(sb-ext:gc :full t)` after loading | 0 | 354 to 371 | the collection takes 225 to 263 ms |
| The same `setf`, but after loading | 202 to 284 | 383 to 498 | no use: the next collection is due already |

- More memory between collections, set before loading, is the only one that saves time in all.
- `(sb-ext:gc)` only moves the time. That helps if the program shows something else meanwhile.
- A saved image has loaded everything before, see [What the first window costs](first-time.md).

McCLIM does none of this itself: how much memory to use is for the program to say.

The menu does less work since `bca26cf3b`. With the action that waits for the window system on both
sides, CLX, 8 rounds in the CI: 836 to 266 X requests, 23.7 to 6.8 kB sent, 7.5 to 4.7 ms of
processor time against `1508a46f3`. These times are from another machine than those above.

The memory, one run on another machine, growth in the second hour of work in kB, limit 1024:

| Backend | Memory | Base | Now | In all |
|---|---|---:|---:|---:|
| clx-ttf | Lisp heap | 30 | 34 | 99,827 |
| clx-ttf | Other memory | -352 | -108 | 66,524 |
| sdl2 | Lisp heap | 276 | 21 | 115,627 |
| sdl2 | Other memory | 512 | -2,392 | 78,564 |
| clx-fb | Lisp heap | - | 38 | 102,004 |
| clx-fb | Other memory | - | -144 | 67,732 |

The memory of the X server is not measured. The base with clx-fb was too slow to finish this work in
the 20 minutes it has.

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
- That a line on CLX is shown about 0.3 ms later since it is sent once, and the program done earlier.
  It is intended, see "One sending for each line of output" in [repaint.md](repaint.md).
