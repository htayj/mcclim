# Fork conventions

Read `PLAN.md` at the repository root first. It states the aim, the settled
decisions and the phases.

## Scope and priority

- SBCL only. CLX and SDL2 are first-class backends; PDF, SVG and PostScript
  are output only.
- When sources conflict: historical CLIM (CLIM 2 on Genera) first, then the
  CLIM 2 specification and Franz CLIM 2, then upstream McCLIM behaviour.
- Nothing goes to upstream McCLIM on Codeberg: no issues, pull requests,
  patches, comments or pushes. The `upstream` remote is fetch only.

## Workers

- Each worker has its own git worktree and branch `w/<name>` and edits only
  the files its brief assigns. If the task needs a file outside that set,
  stop and report instead of editing it.
- Commit on your own branch. Never push, never touch `master`, never rebase
  or merge other branches.
- Do not start subagents or other agents.
- Write the final report to `Documentation/Fork/reports/<name>.md`, commit
  it, then send one line with its path to the lead.
- The repository is public. Reports, comments and commit messages name no
  address of our servers, no path of our machines, no user and no session.
  Write a variable: `$CARTULARY_URL` is our knowledge server, `$KEPT` the files
  kept outside the repository, `$FRANZ` a checkout of Franz `clim2` and `$MUSEUM`
  one of `lisp-machine-container-museum`. Merge with a message of your own,
  `git merge -m "Merge next into w/NAME"`, since the default has the path in it.
- A report states what was run and what it printed. A step that was not run
  is listed as not run.

## Builds and tests

- The machine is shared and short of memory. Run every build, test, SBCL
  image, Xvfb session and benchmark through
  `agent-job --memory-max 4G -- COMMAND ...`, one job at a time.
- At most two builds run at once across all workers. Take a slot for every
  build, test, SBCL image or replay:
  `flock -w 14400 SLOT.N agent-job --memory-max 4G -- COMMAND ...`
  with N 0 or 1 (pick one at random each time). Do not hold a slot while you
  read or think.
- If a job is killed for memory, report it; do not raise the limit above 6G.
- Use the flake: `nix develop -c scripts/test` runs the unit suite and the
  warning gate, and `nix develop -c scripts/gui-replay CASE` runs a GUI
  replay. Both check that McCLIM was loaded from the checkout.
- `nix develop .#lint -c scripts/lint` checks the Lisp files with Mallet in a few
  seconds; `.mallet.lisp` says which rules hold where. Suppress a finding in place,
  with a reason, only if the code is right. `scripts/lint-known.txt` lists what
  upstream left behind and only shrinks. Never run `mallet --fix` unchecked.
- `nix develop .#manual -c make -C Documentation/Manual` builds the manual as PDF, Info and HTML.
- GUI cases follow `Tests/gui/README.md` (`app.lisp`, `input.lisp` defining
  `exercise`).
- `/tmp` is RAM-backed and small. Keep scratch files, build output and logs
  in a directory of your own on disk, set `TMPDIR` to it, and never save SBCL
  cores or dumps in `/tmp`.
- Never use the operator's `DISPLAY`. GUI runs use a private Xvfb.

## Tests

- Every fix lands with a test that failed before the fix. State the failing
  and passing output in the report.
- UI fixes need a replay under `Tests/gui/replays/<case>/` that exits
  nonzero before the fix and 0 after it.
- Unit tests use FiveAM in `mcclim/test`. Property tests use `check-it` and
  print the seed needed to replay a failure.
- A new property suite is not done until a deliberately planted defect in the
  code under test makes it fail. Record the planted defect and the result.

## Code and prose

- No comments unless the code is structurally unusual and unclear without
  one.
- Commit messages and reports describe failures by symptom, cause and
  mechanism. They do not attribute a defect to a person, commit author or
  upstream project.
- Commit messages carry no `Co-Authored-By` trailer and no other AI
  attribution line.
