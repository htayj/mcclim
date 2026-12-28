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
