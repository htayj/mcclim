# harness-timecap: time limits that mean "stuck"

Branch `w/harness-timecap`, based on `a2c5eef7`. Code: `aef9896b` (properties)
and `2ad15092` (GUI replays).

- **All three gates exit 0**: `scripts/properties`, `scripts/test` and
  `scripts/gui-replay-all`.
- **Under a synthetic load the old code gives false failures and the new code
  passes**, for seed 1313 and for the replays.
- **Hangs are still caught**, both spinning and blocked.
- **Memory pressure is not solved.** When the shared jobs slice is at its memory
  limit, replays can still fail or be killed; see Limits.

## Cause

**Properties.** The cap was 10 s of elapsed time shared by all trials of a
property, and each trial got what was left. On a busy machine the last trials got
a fraction of a second. Shrinking was not the cause of the reported failures,
since timeouts are not shrunk, but its calls had the same shrinking remainder.

**GUI replays.** Input followed fixed pauses of 0.05 to 0.7 s, so on a busy
machine the menu or window it was meant for was not open yet. Log and exit waits
ended after 10 s elapsed.

## Changes

Properties (`harness.lisp`):

- The cap and the shrinking limit count CPU time of the test thread.
- No call of a generator or body gets less than 2 s of CPU time, also while
  shrinking and replaying.
- A call that uses no CPU time is stopped after 300 s elapsed.
- Either limit signals `time-limit-exceeded`, a subtype of `sb-ext:timeout`,
  which reports CPU time and elapsed time.

GUI (`driver.lisp`, `gui-replay`):

- The driver reads the thread states of the X server, the application and its
  helpers from `/proc`. After each action it waits until all have been asleep for
  0.14 s. The `wait` arguments remain as shortest pauses. `sleep` inside an `xd`
  call does the same, so no case had to change.
- `wait-until` gives up after 10 s in which nothing was busy, or 30 s of user CPU
  time.
- The only limit in elapsed time is the one for the whole replay: 60 s times
  `MCCLIM_GUI_TIME_SCALE` (default 15), so 900 s, or `--timeout`.
- The driver waits for the X server to answer instead of a fixed 3 s. Display
  numbers start from the process id, so parallel replays do not race for one.

## Evidence under load

The load was busy loops pinned to the same CPUs as the gate, inside one
`agent-job`, so that it competed with the gate and not with other workers:
48 loops on 8 CPUs for properties, 24 on 4 CPUs for replays.

| Command | Code | Calm | Under load |
|---|---|---|---|
| `scripts/properties --seed 1313 --suite formatting` | old | 79 of 79 | **78 of 79, exit 1** |
| `scripts/properties --seed 1313` | new | 894 of 894, 55 s | 894 of 894, exit 0, 18 min |
| `scripts/gui-replay-all` | old | not run | **4 of 9, exit 1** |
| `scripts/gui-replay-all` | new | 9 of 9, 2 min 10 s | 9 of 9, exit 0, 12 min 40 s |

The old property failure is the reported one:

    PROPERTY-FAILED formatting.filling.breaks-between-words seed=1313 trial=99 size=30
      condition: SB-EXT:TIMEOUT: Timeout occurred after 66061/1000000 seconds.
      note:      not shrunk; this trial had run for 0.1 s

The old replay failures were `command-output-visible`, `debugger-abort`,
`fig-undo-redo` and `menu-paced` with 125 and `menu-crossing 40 0` with 124.

`scripts/test` exits 0: 49 and 2146 checks pass, 87 warnings (baseline 87).

## Hangs

New or changed self-tests, all passing in the runs above:

- `self-test.trapped-conditions`: a body that spins forever and one that sleeps
  past the elapsed limit both fail with a seed and replay to the same condition.
- `self-test.waiting-is-not-stuck`: a body that sleeps 0.75 s under a 0.5 s cap
  passes.
- `self-test.used-up-cap-leaves-the-minimum`: trials after the cap is used up
  still pass, and a failing one still shrinks and replays. It failed at first
  because the last call in `replay` had no minimum; that is fixed.

Two scratch applications that hang in a button callback, calm machine:

| Application | Exit | Whole command | Message |
|---|---|---|---|
| `(loop)` | 125 | 36 s | did not settle within 30 s of CPU time, 30 s elapsed |
| `(sleep 100000)` | 125 | 17 s | did not log "NEVER" within 10 s idle or 30 s of CPU time, 10 s elapsed |

## Worst cases

- Property body that spins: the 10 s cap in the quick budget, 10 min in deep.
- Property body that blocks: 300 s per call.
- Property whose trials are all slow but below 2 s each: the cap no longer ends
  it. The bound is the cap plus 2 s of CPU time for each further call.
- Replay: 900 s plus 40 s for the outer `timeout`. The build before it has no
  limit.

## Limits

- **Memory pressure.** All `agent-job` scopes share 6 GiB before the kernel slows
  them down. Four of my GUI jobs ran into this:
  - An earlier revision had elapsed limits per wait. A scratch case and the
    smoke case failed while the slice was slowed down.
  - The next revision allowed 10 s of CPU time per wait. Between about 12:01 and
    12:31 its calm run failed 3 of 9 and its loaded run failed
    `command-output-driver one 2` at 900 s. The CPU limit is now 30 s.
  - The first loaded run of the final driver passed 6 replays, then
    `systemd-oomd` killed the job (exit 137, peak 661 MB of its 4 GB).
  - The passing loaded run started after I had waited 13 min for the pressure to
    drop. A replay during such a phase can still fail.
- CPU time of threads that a property body starts is not counted; only the 300 s
  limit covers them.
- An application that never becomes idle, for example one with an animation,
  cannot be used with `click`, `move`, `enter`, `resize` or `snap`.

## Not run

`scripts/properties --deep` and `--planted`, `Tests/robustness`, the CI job, and
the old replays on a calm machine.
