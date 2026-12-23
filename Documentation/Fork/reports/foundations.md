# Foundations report

Branch `w/foundations`. Everything in the brief is in place. Two things need
the lead's attention:

- **`scripts/test` exits 1 on the current code.** One existing test,
  `TEXT-SELECTION.SMOKE`, fails, so the CI `test` job will be red until it is
  fixed. The fix is outside this worker's files.
- **The workflow has not been run.** GitHub Actions cannot be run here. The
  commands it calls were run locally.

## Baseline

Measured with library sources as at `c6dc3cef`, 32 cores, machine shared with
other work.

| Item                        | Value                                              |
|-----------------------------|----------------------------------------------------|
| SBCL                        | 2.6.8                                              |
| nixpkgs                     | `3ec636362e1816bc2f0888fa0fa2c69f1bc9e504`         |
| Tests run                   | 193                                                |
| Checks, as printed          | `Did 2089 checks.` Pass 2088, Skip 0, Fail 1       |
| Warnings                    | 87                                                 |
| Full build, inside SBCL     | 13.5 s in this run; 13.5 to 18.1 s across the runs |
| Tests, inside SBCL          | 2.2 s                                              |
| Whole command, wall time    | 18.8 s, with the development shell already built   |
| Peak memory, SBCL process   | 497,064 kB                                         |
| Peak memory, whole job      | 515,801,088 bytes (cgroup `memory.peak`)           |
| GUI smoke case, wall time   | 12.7 s with compiled files cached                  |

"Full build" is every McCLIM file `mcclim/test` needs, compiled into an empty
directory. Third-party libraries are compiled by Nix and are not included.

### The failing test

    TEXT-SELECTION.SMOKE in MCCLIM.TEXT-SELECTION
      Unexpected Error: NO-APPLICABLE-METHOD-ERROR
      There is no applicable method for DISPATCH-EVENT when called with
      (#<BASIC-SHEET> #<SELECTION-PASTE-EVENT>)

The test requests a selection on a plain `basic-sheet`. The request delivers
its answer with `dispatch-event`, whose methods are all on sheet input mixins,
so none applies. It fails on every run and does not depend on a display.

### The warnings

All 87 are listed in `scripts/warning-baseline.txt`:

- 68: `Cannot find type for specializer`, from presentation methods in
  `standard-presentations.lisp`, `ptypes.lisp` and `complete-input.lisp`.
- 11 full warnings: 9 distinct undefined variables.
- 8: `&OPTIONAL and &KEY` in one lambda list; 6 of them are in the tests.

## What was added

- `flake.nix`, `flake.lock`: SBCL, the Lisp libraries (including `check-it` and
  the SDL2 dependencies), Xvfb, xvfb-run, xdotool, ImageMagick and xmessage.
- `scripts/test`: compiles from scratch, runs `clim-tests:run-tests`, and exits
  nonzero on a load error, a test failure or a warning count above the
  baseline. `--update-baseline` rewrites the baseline file.
- `scripts/gui-replay`, `Tests/gui/`: the headless driver, its README and the
  smoke case.
- `.github/workflows/CI.yml`: jobs `test` and `gui-smoke`, both through the
  flake. The Roswell job is gone.

The scripts use an empty `HOME` and fail unless McCLIM was loaded from the
checkout. They do not call `agent-job`, because CI has none; prefix it locally.

### Limits of the warning gate

- It compares counts, as the brief asked. A new warning that replaces a removed
  one passes, but the added and removed lines are printed.
- Redefinition warnings are not counted. Compiling and loading in one image
  produces several hundred of them. A real duplicate definition is therefore
  not caught.
- Only what `mcclim/test` loads is covered. SDL2, the examples and the
  applications are not.

## Checks run

| Check                                                             | Result                             |
|-------------------------------------------------------------------|------------------------------------|
| `scripts/test` twice, warning lists compared                      | identical                          |
| Scratch copy, failing test disabled, network cut (`unshare -rn`)  | 2088 of 2088 pass, exit 0          |
| Scratch copy, one bad function added                              | 89 warnings, exit 1                |
| Scratch copy, unreadable form added                               | load failure, exit 1               |
| `scripts/gui-replay Tests/gui/smoke`                              | exit 0                             |
| Smoke variant where the application quits with status 7           | exit 7                             |
| Smoke variant with an unhandled error in a command                | exit 1                             |
| Variant whose application fails before opening a window           | exit 1                             |
| Variant whose application never quits                             | exit 124                           |
| Variant with a failing `assert` in `input.lisp`                   | exit 125                           |
| `--timeout 6` with an application that never quits                | exit 125                           |
| Handoff menu crossing case, one cycle, no pauses                  | exit 1, `Sheet ... is not grafted` |
| Handoff paced menu control                                        | exit 0, both actions and Quit run  |
| `mcclim-sdl2` loads in the development shell                      | exit 0                             |

The two menu cases were run from a temporary directory and are not committed,
because `Tests/gui/replays/` belongs to other workers.

## Not run

- The GitHub Actions workflow.
- The flake on `aarch64-linux`, which it also declares.
- Any SDL2 window; only loading was checked.
- The handoff's debugger and Fig cases.
