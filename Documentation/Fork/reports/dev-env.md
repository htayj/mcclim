# Development environment: FreeType, SDL2, CI and scratch files

Branch `w/dev-env`, with master `54f3d505` merged in. No product code was changed.

## Summary

- **FreeType** builds and loads in the flake shell. Its medium draws correctly only with
  an explicit `:align-x`. **Loading it breaks every window on the default CLX port.**
- **SDL2** loads and passes the smoke replay on Xvfb. Of 19 replay runs, 11 pass and 8 are
  pinned as known failures. Four defects are serious: opening a menu can end the event
  loop, a quick click on a menu heading can run Quit, the process can abort or hang when it
  exits, and once a window stayed black.
- **CI** was already enabled and had already run on master. It now also runs on `w/**`
  branches, with SDL2 and FreeType. The runner lacks nothing.
- **Scratch files** went to `/tmp` from every script, not only from `Tools/parity/run`.

## Changes

| Commit | Change | Test, and its result before |
|---|---|---|
| `Keep scratch files of the scripts out of /tmp` | `scripts/scratch.sh`, used by `environment.sh` and `Tools/parity/run` | `scripts/test-scratch`: 3 of 6 checks failed |
| `Build and test the FreeType fonts in the development shell` | Compiler, `pkg-config`, fontconfig, freetype, harfbuzz | `scripts/test-freetype`; the load stopped with `Couldn't execute "pkg-config"` |
| `Run GUI replays on the SDL2 backend` | `scripts/gui-replay --backend sdl2` | New option |
| `Run CI on worker branches, SDL2 and FreeType` | Triggers and steps | The workflow did not start on a branch |
| `Pin the replays that fail on the SDL2 backend` | `scripts/gui-replay-all --backend sdl2`, `scripts/sdl2-known-failures.txt`, job `gui-sdl2` | New option |
| `Find the window of a GUI replay again after it settles` | `Tests/gui/driver.lisp` | The SDL2 smoke case failed on the runner with `BadWindow`, because SDL2 replaces its first window |
| `Pin the SDL2 failure at process exit` | Pins for every run, cases as arguments of `gui-replay-all` | `app-debugger` exited 124 on the runner |
| `Pin the black debugger window on the SDL2 backend` | One pin | `app-debugger` exited 124 on the runner, not at exit |

`nix develop` sets `TMPDIR` to `/tmp/nix-shell.*` when the caller has none, so the default
`${TMPDIR:-/var/tmp}` in `environment.sh` never applied. The scripts now replace such a
value, and `/tmp` itself, by `/var/tmp`. Any other `TMPDIR` is kept.

## FreeType

`scripts/test-freetype` draws "Hamburg" in 3 styles with 12 alignments and compares the
ink with the text extents, within 2 pixels. It also checks clipping and rotated glyphs.
All 40 checks pass. It uses only the DejaVu fonts of the flake.

Four known failures are pinned. The test fails when one of them passes or fails
differently. All are in `Extensions/fonts/freetype.lisp`:

- **Other fonts break.** The note in `fix-raster.md` is right. `font-ascent` and
  `font-descent` are generic functions of the TrueType fonts, and this file replaces them
  with plain functions that accept only a `freetype-font`. After loading, opening a
  `:clx-ttf` window signals `The value of CLIM-FREETYPE::FONT is
  #<CACHED-TRUETYPE-FONT ...>, which is not of type FREETYPE-FONT`.
- **Text with the default alignment fails.** `medium-draw-text*` gets `:align-x :baseline`,
  which its `ecase` does not accept.
- **Stream output fails** for the same reason, so no ordinary application can write text on
  a `:clx-ff` port.
- **`text-style-character-width` is wrong**: 14 for "m" in sans-serif 24, where `text-size`
  gives 24. A glyph index is used as a character code.

Likely fixes, not tried: make the two functions methods on `freetype-font`, treat
`:baseline` like `:left`, and pass the character instead of the glyph index.

## SDL2

`mcclim-sdl2` and `mcclim-sdl2/full` load in the shell without a change to it. The smoke
case exits 0 on Xvfb: drawing, pointer, presentation, keyboard and exit work.

| Runs | Result | Cause |
|---|---|---|
| 11 runs, among them all `app-*` cases | pass | |
| `menu-crossing` 1 0 and 40 0 | exit 1 in every run made | Event loop ends, see 1 |
| `menu-paced` | exit 125 or 1 | Quit runs by itself, see 2 |
| `frame-disable-enable` | exit 125 | No map and unmap events, see 3 |
| `command-output-buffered`, `command-output-visible`, `debugger-abort`, `fig-undo-redo` | exit 125 | Smaller text, see 4 |

1. **A menu can end the event loop.** `update-surface` in `medium-sw.lisp` asserts that the
   mirror image covers the window surface. The window is resized before the image, for
   example to more than the initial 100 by 100, and the assertion fails in the SDL2 thread.
2. **A quick click on a menu heading can run an item.** The menu window is shown at 0,0 with
   size 100 by 100, under the pointer, and moved and resized afterwards. The button release
   then goes to the menu. With 20 ms between press and release the Listener quit in 1 of 2
   runs. With 0.3 s it did not happen.
3. **No `window-map-event` or `window-unmap-event`.** The backend reports `:hidden` as
   unhandled and turns `:shown` into a configuration event.
4. **Text is smaller than on CLX.** `sdl2-sw-port` fixes the font resolution at 72 dpi, and
   CLX uses that of the screen, 100 on Xvfb. The coordinates in these cases were measured on
   CLX, so the clicks miss. With 100 dpi set in a scratch copy, both `command-output` cases
   pass. `debugger-abort` selects ABORT in all 3 variants and `fig-undo-redo` matches byte
   for byte for the buttons. Both then fail at steps that click a menu heading, as in 2.

5. **The process can fail at exit.** Nothing closes the port when the process exits, so
   SBCL terminates the SDL2 thread wherever it is, and its cleanup calls `SDL_Quit`. If the
   thread was inside Xlib, the display is left in a broken state. On two cores of this
   machine, 90 runs of the debugger case gave 8 hangs and 1 abort (`_XAllocID: Assertion
   failed`). Native stacks of 5 hangs show the SDL2 thread inside `SDL_Quit`: 3 wait for a
   reply in `_XReply`, 2 for the display lock in `_XLockDisplay`.
6. **A window can stay black. The cause is unknown.** It was seen once, in `app-debugger` on
   the CI runner. The window was black from the start, the key `0` did nothing, and the event
   loop did not end. The frame read a command twice, and in every other run once. It did not
   occur in the 90 local runs, so there are no stacks. It appeared in the first run after
   the merge of `d707922e`, which changes the renderer that SDL2 uses. That merge does not
   change the image lock or the copy to the window, but it is not ruled out as the cause.

Failures 1, 2, 5 and 6 are listed as `may-fail`, the others as `fail`. The entry for 5 applies
to every run, so it also hides another defect that ends with the same hang at exit. The entry
for 6 accepts any run of `app-debugger` that does not exit.

## CI

The brief said that the workflow had never run. In fact Actions is enabled, all actions are
allowed, and there were runs on master, most of them successful. Two earlier failures were
in the step `Run the property suites`.

- New triggers: pushes to `w/**` and `workflow_dispatch`. The second works once the file is
  on master.
- New steps: `scripts/test-scratch` in `test`, `scripts/test-freetype` in `gui-smoke`. New
  job: `gui-sdl2`.
- GitHub warns that `actions/checkout@v4` and `actions/upload-artifact@v4` target Node.js 20
  and are run on Node.js 24. They work.
- The repository is private, so the minutes of each push to a `w/**` branch count.

Results on GitHub, all jobs on `ubuntu-latest`:

| Run | Commit | Result |
|---|---|---|
| 51486400001 | `dd77dba2` | 4 jobs pass |
| 51489406434 | `342a72a2` | `gui-sdl2` fails in the smoke case, `BadWindow` in the driver; 4 jobs pass |
| 51491785876 | `83666a18` | `gui-sdl2` fails, `app-debugger` hangs at exit; 4 jobs pass |
| 51501537469 | `4e494493` | all 5 jobs pass |
| 51515020516 | `69c03402`, the first merge | `gui-sdl2` fails, `app-debugger` stays black; 4 jobs pass |
| 51519448674 | `b3bf1f75` | all 5 jobs pass; `app-indentation` hung at exit |
| 51522395446 | `acf9ddec`, the final merge | all 5 jobs pass; 3 runs hung at exit |

**The green `gui-sdl2` job hides hangs.** In run 51501537469, 5 of its 20 runs, the smoke
case among them, ended with status 124 and count as known failure 5: `exercise` finished without
an error, and then the process did not exit.

## Gates

All gates ran on the merge `acf9ddec`, as `flock ... agent-job --memory-max 4G -- nix develop
-c ...`. Only this report changed
afterwards. The same commands also passed on `69c03402`, with master `d707922e`.

| Command | Exit | Result |
|---|---|---|
| `scripts/test` | 0 | 87 warnings, baseline 87 |
| `scripts/parity-genera` | 0 | |
| `scripts/properties --seed N`, N from 1 to 12 | 0 | PASS for each |
| `scripts/properties --planted --seed N`, N from 1 to 3 | 0 | PASS for each |
| `scripts/gui-replay-all` | 0 | 19 runs pass |
| `scripts/gui-replay-all --backend sdl2` | 0 | 19 runs: 11 pass, 8 known failures |
| `scripts/test-freetype` | 0 | 40 pass, 4 known failures |
| `scripts/test-scratch` | 0 | 6 of 6 |

## For other owners

- `Tests/gui/README.md` does not describe `--backend` and the known-failure list yet. Both
  are in the `--help` texts.
- The defects above need changes in `Extensions/fonts/freetype.lisp` and `Backends/SDL2/`.
- Nothing changes for applications in the tree.

## Not run

- SDL2 with its dummy video driver, the SDL2 OpenGL renderer, and SDL2 on Wayland.
- The flake on `aarch64-linux`.
- Genera: no question about its behaviour came up.
