# sdl2-geometry: position and size of a window only when they change

Branch `w/sdl2-geometry`. The mirror remembers the position and size last asked for, starting with
those the window is made with. `change-window-size` sends nothing if both are the same. The
memory is dropped when the window reports something else, and on minimize, maximize and restore.

## Why it takes time

Read in the source of sdl2-compat 2.32.74 and SDL 3.4.18, and measured on X11.

- sdl2-compat has SDL 3 wait after each window operation, for the whole program
  (`SDL_VIDEO_SYNC_WINDOW_OPERATIONS`). We leave that alone, others may rely on it.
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
