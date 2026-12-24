# The SDL2 backend and the FreeType fonts

Branch `w/fix-sdl2`, with master `b9a042d8` merged in.

## Summary

- All SDL2 pins of `dev-env.md` are gone, and so are the four FreeType pins.
- Twelve SDL2 defects are fixed. Each has a replay that fails without the fix.
- **The black window is not explained.** It never came locally, before or after the fixes.
  Its pin is removed, so CI fails if it comes again.
- **Two replays are pinned on SDL2.** The software renderer draws some rectangles one pixel
  too large. The cause is in `Extensions/render`, which this branch does not own. A tested
  fix is below.
- `medium-copy-area` on the SDL2 OpenGL medium was **not done**: it does not fit, see below.
- The branch was not pushed, so the `gui-sdl2` job has not run on it.

## SDL2 defects

"Before" is a run without the fix, on the commit before it or with only that fix left out.

| Commit | Symptom and cause | Test, and its result before |
|---|---|---|
| `Let any thread make a request to the SDL2 loop` | Requests from several threads corrupted the table of pending requests, which had no lock. Its entries were never removed, 10,445 in one short run | `sdl2-requests`, exit 1 |
| `Do not miss the start of the SDL2 loop` | A thread could check the flag, miss the notification and wait forever | `sdl2-start`, no window |
| `Draw on an SDL2 window that is larger than its image` | The window and its image are resized at different times. An assertion failed and ended the event loop | `menu-crossing`, the application ends |
| `Show an SDL2 menu only at its place` | A menu was visible at 0,0 before it was placed, and a quick click ran one of its items | `sdl2-quick-menu`, an item runs |
| `Report that an SDL2 window is mapped or unmapped` | No `window-map-event` and no `window-unmap-event` | `frame-disable-enable`, 0 of 2 events |
| `Keep the X window when SDL2 draws for the first time` | The first drawing replaced the X window by one for OpenGL, so it was unmapped and mapped again | `sdl2-first-map`, 2 map events and 1 unmap event |
| `Scale the fonts of the SDL2 backend for the screen` | The resolution was fixed at 72 dpi. It is that of the screen now, or 96 if SDL2 does not know it | `command-output-visible`, `fig-undo-redo` |
| `Send SDL2 pointer events to the window under the pointer` | While a button is held or the mouse is captured, SDL2 sends all events to one window. A drag from a menu heading to an item did not run it | `menu-crossing`, Quit does not run |
| `Release the mouse after an SDL2 pointer grab` | SDL2 returns 0 for "no grab", and Lisp takes 0 as true. The mouse stayed captured after a menu closed | `sdl2-pointer-release`, still captured |
| `Return the SDL2 pointer position on the screen` | `pointer-position` was relative to the window | `sdl2-pointer-position` |
| `Stop the SDL2 loop before the process exits` | SBCL stopped the loop thread inside Xlib, and `SDL_Quit` then waited forever | `sdl2-exit`, 5 of 5 hang. With the fix 5 of 5 pass |
| `Accept a click that comes together with the focus on SDL2` | SDL2 drops a click that arrives just after the focus, unless `SDL_MOUSE_FOCUS_CLICKTHROUGH` is set | `sdl2-focus-click`, the first click is lost |

The first version of two cases passed without the fix. `sdl2-exit` and
`sdl2-pointer-release` were changed in later commits, and the results above are those of the
changed cases.

Two cases fail only on the commit before their fix. With all later fixes in place,
`menu-crossing` passes without the fix for the larger window, and `sdl2-quick-menu` without
the fix for the place of the menu. The later fixes hide these defects in the cases.

### Exit under load

`app-debugger` on one core shared with two busy loops, 25 runs each:

| Backend | Hangs |
|---|---|
| Before the fixes | 9, all after `Good bye.`, inside the exit |
| With the fixes | 0 |

On two cores without other load, 60 runs with the fixes had no failure. `dev-env.md` had 8
hangs and 1 abort in 90 runs.

### The black window

It was seen once, on the CI runner. None of the 85 runs above with the fixes showed it, and
none of the 25 before them. Two of the fixed defects could cause it: the first X window was
replaced after it had the focus, and the tables of requests and resources were damaged by
concurrent use. **Neither is shown to be the cause.**

## FreeType defects

All in `Extensions/fonts/freetype.lisp`. `scripts/test-freetype` had a pin for each symptom.

| Commit | Cause | Before |
|---|---|---|
| `Keep the TrueType font metrics when the FreeType system is loaded` | Two generic functions of the TrueType fonts were replaced by plain functions. They are methods now | A `:clx-ttf` window signals a type error |
| `Draw FreeType text that has the default alignment` | `:baseline` was not accepted as the horizontal alignment. This broke stream output too | An error from `ecase`, two pins |
| `Return the width of the character from TEXT-STYLE-CHARACTER-WIDTH` | A glyph index was used as a character code | 14 instead of 24 for "m" |

## The two pins, for the owner of `Extensions/render`

`command-output-buffered` and `command-output-visible` draw a red square of 100 by 100
pixels. On SDL2 it has 101 rows, 10,100 pixels instead of 10,000. CLX draws 10,000.

`with-brushes` in `Extensions/render/utilities.lisp` rounds the corners of a rectangle
outwards, with `floor` and `ceiling`. The convention stated in the same file is that a pixel
belongs to a shape if its center is inside. The pane is at a fractional coordinate on SDL2.
Until master repainted whole pixels, the clipping region removed the additional row.

This change was tried in a clone, not committed here:

```lisp
(defun fill-image (image-array design x1 y1 x2 y2 clipping-region)
  (declare #-ccl (type argb-pixel-array image-array)
           (type design design))
  (setf x1 (ceiling (- x1 1/2))
        y1 (ceiling (- y1 1/2))
        x2 (ceiling (- x2 1/2))
        y2 (ceiling (- y2 1/2)))
  ...
```

With it both cases pass on SDL2, `app-debugger` and `fig-undo-redo` still pass, and
`scripts/properties --seed 41` passes. `clear-image` rounds in the same way and was not
changed. With the fix, both lines in `scripts/sdl2-known-failures.txt` must go.

## `medium-copy-area` on the OpenGL medium

Not done. The medium is a demonstration: its file says that it has no pixmaps or textures.
It also clears its buffer for each buffered output and draws test shapes. Copying an area
needs a persistent image first, which is a new renderer and not a fix. The software medium,
which `:sdl2` selects, does copy areas.

## Open

- SDL2 does not exchange selections with other applications.
- Minimizing and restoring a window makes no event.
- Menu windows have no border but are not override-redirect. A window manager may place them.
- `Examples/pixmaps.lisp` shows blue frames on CLX and black ones on SDL2. The pixmap is
  cleared with `+transparent-ink+`, which draws nothing, so CLX shows the old content of the
  X pixmap.

## Gates

All ran with master `b9a042d8` merged in, as `flock ... agent-job --memory-max 4G -- nix
develop -c ...`. The replays ran on the last commit before this report. After the other
gates, only one SDL2 case and the two pins changed.

| Command | Exit | Result |
|---|---|---|
| `scripts/gui-replay-all --backend sdl2` | 0 | 47 runs: 45 pass, 2 known failures |
| `scripts/gui-replay-all` | 0 | 47 runs pass |
| `scripts/test` | 0 | 87 warnings, baseline 87 |
| `scripts/properties --seed N`, N 41, 42, 43 | 0 | PASS for each |
| `scripts/parity-genera` | 0 | |
| `scripts/test-freetype` | 0 | 44 checks pass, no known failure |

An earlier replay run, with both backends at once, was killed for memory. `systemd-oomd`
acted on the pressure of all jobs together; this one had used 1.2 GB. The runs above came
after it, one backend at a time.

## Not run

- The GitHub workflow on this branch.
- SDL2 under a window manager, on Wayland, or with a real OpenGL driver.
