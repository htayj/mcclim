# Report: `genera-oracle`

2026-12-23, branch `w/genera-oracle`. The oracle works. From a stopped state
one command boots CLIM 72.0 on Genera 8.5, and Lisp files can then be evaluated
in it with structured results. The self-test passes from cold, repeatedly.

## Using the oracle

Run from the root of your worktree. Only one session may run on this machine
at a time, so check first and always stop when you finish.

```bash
cd Tools/genera-oracle
./oracle.sh status              # must print "stopped"
./oracle.sh up                  # about 17 s; the first ever run adds about 16 s
./oracle.sh eval my-probe.lisp  # prints the result; under 1 s for small forms
./oracle.sh shot some-label     # prints SHA-256 and path of a capture
./oracle.sh down                # about 21 s; always do this
```

If `status` prints `running` and you did not start it, somebody else is using
it. Wait; do not run `down`. `oracle.sh` puts Guix on `PATH` and wraps the
session in `agent-job --memory-max 4G` itself, so do not wrap it again.

A probe file is ordinary Common Lisp. Its forms are read and evaluated in
order in package `CLIM-USER`, with ANSI syntax, and the values of the last form
are the result:

```lisp
(defvar *r* (clim:make-rectangle* 0 0 10 20))
(multiple-value-list (clim:bounding-rectangle* *r*))
```

```
(:ID 1
 :STATUS :OK
 :VALUES ((0 0 10 20))
 :OUTPUT ""
 :CLIM-VERSION (72 0)
 :LISP-VERSION "System 452.22, Ivory revision 5")
```

- `:VALUES` is the list of returned values. `:OUTPUT` is what the forms wrote
  to `*standard-output*`; `*error-output*` is not captured.
- An error gives `:STATUS :ERROR` with `:CONDITION-TYPE` and `:REPORT`. This
  includes read errors, such as a symbol that is not external.
- Numbers, strings, symbols, lists and vectors are written out. Vectors are
  `(:VECTOR ...)`, characters `(:CHAR code)` with ASCII codes for newline, tab,
  backspace, page and rubout, and any other object is `(:OBJECT type-name)`.
  Symbols outside Common Lisp and `KEYWORD` carry `HOME-PACKAGE::`. The home
  package is Genera's, often `CLIM-INTERNALS` or `CLIM-SILICA`, so compare
  symbol names rather than packages. Return coordinates, not regions.
- Exit status is 0 for `:OK`, 1 for `:ERROR`, 2 for no answer and 3 for a usage
  or session problem. The time limit is 60 s; set `ORACLE_TIMEOUT` to change
  it. After a timeout the request is killed and the session stays usable.
- Definitions last until `down`. Nothing is saved in the world.
- Forms are interpreted, not compiled. `(compile 'name)` works.
- Only errors in the request itself are reported. If a process you start fails,
  such as one running a frame, you see nothing except that the frame never
  appears. Put a `handler-case` in it that stores the condition in a variable.

To examine a frame, start it in its own process, return, and look at it from
later requests. Copy `probes/frame-start.lisp`, `frame-inspect.lisp` and
`frame-stop.lisp`. A frame takes the keyboard, so you can drive it:

```bash
./oracle.sh input type --enter "text"
./oracle.sh input key Return
./oracle.sh input mouse click 200 120
./oracle.sh shot my-frame 100 80 320 160   # crop: X Y WIDTH HEIGHT
```

`input` arguments are those of the museum harness (`README.md` there, "Genera
headless computer-use harness"). Coordinates are those of the 1200 by 900 main
window, the same ones the guest reports for `:left` and `:top`.

`./oracle.sh symbols` writes one line per external symbol of `CLIM`,
`CLIM-SYS`, `CLIM-LISP` and `CLIM-SILICA` to
`mcclim-oracle-driver/symbols.sexp` in the museum's state directory: package,
name, `:HOME` package, `:KINDS`, and `:ARGLIST` (a one-element list, or `NIL`
when the symbol is not a function).

`./selftest.sh` checks everything in about 65 s and needs a stopped session.

All state is in `~/projects/lisp-machine-container-museum/build/genera-computer-use/`
(git-ignored): `mcclim-oracle/` for the session and captures,
`mcclim-oracle-driver/` for logs. **Never commit captures, logs or the symbol
dump.** Commit your probe forms and their numeric or symbolic results only.

If something fails:

- `sandbox failed`: read `mcclim-oracle-driver/server.log`.
- `the guest evaluator is not answering`: `down`, then `up`.
- `another Genera session is running`: another museum session owns the VLM.
- Results are kept in `mcclim-oracle/application-media/work/mcclim-oracle/res/`
  until the next `up`, which deletes them.

## What was built

All under `Tools/genera-oracle/`; nothing else was edited.

- `sandbox.sh`: runs a command in the museum's Guix manifest without a system
  daemon (see below). The museum tree is mounted read-only except for `build/`
  and `.lm-home/`, both git-ignored.
- `server.sh`: holds the session open and runs harness commands one by one.
- `oracle.sh`: the client. `config.sh`: paths and session name.
- `bootstrap.lisp`: the guest evaluator.
- `symbols.lisp`: the symbol dump. `probes/`: probe forms and expected results.
- `selftest.sh`.

### Guix

`guix shell` fails on the host as the plan expected it to be used:

```
guix shell: error: failed to connect to `/var/guix/daemon-socket/socket': No such file or directory
```

There is no Guix daemon service here. Earlier museum sessions ran an
unprivileged daemon in a user namespace on a private store at
`build/genera-computer-use/media-audit-20261206/guix-bootstrap/root`.
`sandbox.sh` does the same with that same store, needs no root, and calls
`scripts/genera-computer-use.py` unmodified. **The oracle therefore depends on
that directory and its sibling `staging/`; deleting them breaks it.** Two
sandboxes on that store at once is untested.

Only the first `up` uses the network: the museum's `prepare-media` downloads
six Debian packages by pinned hash. All later runs have no network.

## Changes from the plan

- **Requests are not typed.** The plan typed `(oracle:r N)` for each request. A
  running CLIM frame takes the keyboard, so the text went into the frame's
  interactor and the request never ran. A guest process now polls
  `/work/mcclim-oracle/req/` every 0.1 s. Only login, two settings and the
  bootstrap `load` are typed.
- **Each request runs in its own guest process**, killed on timeout. The
  `abort` key did not stop a looping request.
- **Result printing is a small custom writer**, not `prin1` under
  `with-standard-io-syntax`, so that objects without a readable form print
  without addresses and results are identical between boots.

## Runs

`doctor` returned `"ok": true`. `selftest.sh` was run from a stopped state;
each run boots a fresh world:

| Run | State | Result |
| --- | --- | --- |
| 1 | no session media, so `up` staged it again | passed, 79 s |
| 2 | directly after run 1 | passed, 64 s |
| 3 | final code | passed |
| 4 | final code, directly after run 3 | passed |

Output of run 4 (paths shortened to the museum's state directory):

```
up: mcclim-oracle
ok    arithmetic
ok    identity
ok    encoding
ok    error
ok    runaway-times-out
ok    arithmetic
ok    frame-start
ok    frame-inspect
ok    frame-capture
      498661db581bfaa20e0b9e6812546de996a18f782fbe1e9e94b5cde52fe2e11e  mcclim-oracle/screenshots/0026-native-frame-crop.png
ok    frame-stop
ok    symbols
      b4b0c5a70b9bf429662ef322558126e8b045017ddf5834401679b35b72bf9d6b  mcclim-oracle-driver/symbols.sexp
down: mcclim-oracle (harness status 2)
ok    down
ok    stopped
ok    museum-tracked-files
selftest: passed
```

Between runs 2 and 3 one line of `oracle.sh` changed: the message naming
another running session now prints one process id instead of four.

- `(+ 40 2)` returned `(42)`. The identity probe returned CLIM 72.0, Genera
  CLIM 72.0 and `:CLIM-2 T`.
- Planted defect: with 43 in `arithmetic.expected`, the self-test's check
  printed `FAIL  arithmetic` and counted one failure. The file was restored.
- With a session running, `up` refused a second one, both under the same name
  and under another name, with exit status 3.
- Native frame probe: frame at (100, 80) to (420, 240); output records
  rectangle (20 20 151 65) and text (32 35 88 49). The crop is 320 by 160,
  SHA-256 `498661db581bfaa20e0b9e6812546de996a18f782fbe1e9e94b5cde52fe2e11e`,
  for example `mcclim-oracle/screenshots/0019-native-frame-crop.png`.
- Symbol dump: 358,171 bytes, SHA-256
  `b4b0c5a70b9bf429662ef322558126e8b045017ddf5834401679b35b72bf9d6b`, the same
  in every boot.
- Memory: 672 MB peak for the whole job, limit 4 GB.
- Museum repository: `git status` and the hash of `git diff` were the same
  before and after. It already had five modified tracked files and some
  untracked ones, which are not from this work.

## First findings for other workers

External symbols on Genera: `CLIM` 1,394, `CLIM-SYS` 32, `CLIM-LISP` 1,007,
`CLIM-SILICA` 238.

- For `gap-silica-input` (plan section 2.2): of the 18 Silica names McCLIM
  lacks, Genera exports 15 from `CLIM` but they have no function, macro,
  variable, class or presentation type behind them. The other three,
  `mute-input-contract`, `silica-clipping-region` and
  `silica-medium-transformation`, are not exported from the four packages.
  Genera CLIM does not implement this part of the specification.
- For `gap-exports` and `gap-commands`: the four names McCLIM exports without
  defining are all implemented on Genera: `command-table-complete-input` and
  `copy-textual-output-history` (functions), `decache-child-output-record`
  (generic function) and `with-accept-help` (macro).
- `map-over-column-cells` is not exported on Genera.

## Unverified items of sections 1.2 to 1.4

| Item | Result |
| --- | --- |
| 1.2 `load` pathname spelling | Confirmed: `DIS-EMB-HOST:/work/mcclim-oracle/bootstrap.lisp`. |
| 1.2 `prepare-media` then `start --world-profile clim` from scratch | Confirmed. |
| 1.2 whole typed sequence | Confirmed. The `SYS` translation finds `SYS:SITE;JOSHUA.SYSTEM`. |
| 1.3 result writer | Refuted as designed, replaced; see "Changes from the plan". |
| 1.3 argument-list function | `scl:arglist`. |
| 1.3 guest polling over NFS | Confirmed to work, and required. |
| 1.4 whether this account can run `guix shell` | Not directly; yes inside `sandbox.sh`. |
| 1.4 VLM memory under 4 GB | Confirmed: 672 MB peak. |
| 1.4 `abort` recovers a stalled Listener | Refuted for a loop: neither `abort` nor Control with it worked. Killing the request's process does. A request that calls `(break)` also times out, and the next request works. |
| 1.4 request file mode line | Not needed for requests. `bootstrap.lisp` uses `Syntax: ANSI-Common-Lisp; Package: FUTURE-COMMON-LISP-USER`. |
| 1.4 cost of a cold run | Better than a minute: 17 s up, 21 s down. |
| 1.4 committing symbolic results | Decided by the lead: probe results yes, symbol dump no. |

The typing risk in 1.4 is smaller than feared: `"`, `#`, `|` and `*` typed into
a CLIM interactor arrived correctly.

## Not done or not tested

- Mouse input is not verified. `oracle.sh input mouse click` returned success,
  but neither attempt to observe a click in a CLIM frame got that far: the first
  probe had a syntax error, and in the second the frame never opened, for a
  reason not investigated.
- `CLIM-Demo` was not loaded.
- Colour and pointer-gesture replay are outside the first version, as planned.
