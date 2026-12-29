# sdl2-geometry: position and size of a window only when they change

Branch `w/sdl2-geometry`. The mirror remembers the position and size last asked for, starting with
those the window is made with. `change-window-size` sends nothing if both are the same. The
memory is dropped when the window reports something else, and on minimize, maximize and restore.

## Why it takes time

Read in the source of sdl2-compat 2.32.74 and SDL 3.4.18, and measured on X11.

- sdl2-compat has SDL 3 wait after each window operation, for the whole program
  (`SDL_VIDEO_SYNC_WINDOW_OPERATIONS`). For an open window we leave that alone, others may rely on
  it. For a hidden one see "No waiting for a hidden window".
- After an operation, SDL 3 compares the window with the state it expects. If they differ, it sleeps
  10 ms and looks again (`X11_SyncWindowTimeout`).
- Of a hidden window SDL 3 only notes a new position. So the state differs, and it sleeps.

A menu was given its position three times before it was shown, another window twice. Two of the
calls for a menu slept, one of them for a position it had already.

## The size has to follow a new position

A hidden window that is not resizable moves when its **size** is set, also to the size it has. A
menu is such a window. A first version left out the size when only the position was new. Then the
menu was shown at the wrong place, at 1260 870 and partly off the screen, and moved to 987 744
afterwards. Showing it took 21 ms instead of 0.4. So a new position is always sent with the size
after it.

The existing replays did not notice this. The new replay `menu-place` does: a second connection to
the X server watches a right-click menu near the corner of the screen, a menu of the menu bar and
a submenu. Each has to be at its place when it is shown first, and to stay there.

## Measured

From the creation of the window until it is shown, in ms, before and after, alternating, with a
load average of 4.9 to 7.6 over one minute.

| Window | Before | After |
|---|---|---|
| Menu, the third to the eleventh | 22 | 11.5 |
| Menu, the first after the start | 26 to 27 | 27 to 28 |
| Window of 200 x 100 at 100 80 | 72.5 | 52.3 |
| Window of 900 x 548 at 0 0, the first of the program | 276, 287 | 306, 295 |

The small window was opened 42 times in each state, the menu 22 times. The large window was opened
twice only. No gain shows there, and two runs do not tell whether it takes longer.

## No waiting for a hidden window

Added later. A new window still waited for its size, for each of its two limits and for being shown.
Nobody sees it in between, so `call-without-waiting-if-hidden` switches the waiting off during these
calls and on again after them. A value that the user has set in the environment stays.

It has to be off while the window is shown as well. SDL 3 then leaves full screen as a matter of
routine and waits once more for the size, but drops the confirmations while it shows a window. A
first version waited there for the whole 100 ms that SDL allows. `SDL_ShowWindow` itself returns
only when X11 has mapped the window.

Time in the calls for a window with a menu bar and three panes, in ms, mean of ten windows, one run:

| Calls | Before | After | Before, openbox | After, openbox |
|---|---:|---:|---:|---:|
| Size | 10.7 | 0.0 | 19.9 | 0.1 |
| Limits | 20.9 | 0.2 | 20.7 | 0.3 |
| Showing | 22.2 | 1.0 | 25.5 | 6.2 |

The first two resizes and moves after showing take no longer than before, so the waiting has not
gone there. The replay `hidden-geometry` changes a window right after opening it, once and twice
while it is hidden, and right after showing it again. Its place, its size and its limits have to be
right each time, without a window manager, with openbox and with i3.

The whole of it for a user, measured later on a quiet machine: 20 rounds of each side in turn on one
processor, without a window manager. Elapsed time in ms; the waiting is not processor time.

| Action | Before | After |
|---|---:|---:|
| Open and close a window | 99.1 | 46.2 |
| Open and close a window of gadgets | 72.2 | 20.0 |
| Open a menu of 40 items | 47.2 | 15.2 |

Resizing a window takes 16.2 ms, and is no slower. No action needs more processor time; the window
of gadgets needs 7 % less, the menu 10 % less.

## Left out

**Sending the position once, just before a hidden window is shown**, gains nothing. A position
that is really new always sleeps 10 ms, also as a single call. What is left is to make the window
of a menu only when its place is known.

## Found on the way

On SDL2 a resizable window appears at 0 0 first and then moves to its place, for example to
680 400. It did so before this change. The size does not move a hidden window that is resizable, so
SDL 3 moves it after it is shown. On CLX it is at its place from the start.

## What was run

- `menu-place` on SDL2 and CLX. With the first version it fails on SDL2.
- `sdl2-same-geometry`, new: the number of calls for an open window, the same request twice, a new
  position, a new size, and a request after the window was moved and resized from outside. It
  fails if the memory is never dropped.
- `sdl2-quick-menu`, `sdl2-first-map`, `sdl2-pointer-position`, `app-resize` and `menu-crossing`
  on SDL2. All pass.
- Not run: a window manager, and Wayland. The test X server has no window manager.
