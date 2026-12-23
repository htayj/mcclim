# prop-input: input editor, gesture and event queue properties

Branch `w/prop-input`, based on `43693062`. Brief 5.7 of
`Documentation/Fork/plans/properties.md`. Only `Tests/properties/input/*` and
this file changed; no product code was edited.

- 29 properties and 11 pinned descriptors. The quick run passes: 19 properties
  hold and 10 are known failures.
- All 8 planted defects, the 5 in the brief and 3 more, are caught by a law.
- The 10 known failures are listed below with cause and requirement.
- The deep run and the complete property suite pass too.

## Results

`scripts/properties` ran through `agent-job --memory-max 4G -- nix develop -c`.

| Arguments | Result |
|---|---|
| `--suite input --seed 20261223` | exit 0 |
| `--planted --suite input --seed 7` | exit 0 |
| `--replay input.editor.rescan-ignores-corrected-errors:7:9:12 --defect input.unparse-drops-the-last-item` | exit 1, same shrunk descriptor |
| the same replay without the defect | exit 0 |
| `--deep --suite input --seed 5` | exit 0, 3 min 9 s |
| `--seed 3`, all modules, quick | exit 0, 218 of 218 checks pass |

Quick run:

    PROPERTY-RUN seed=20261223 budget=quick sbcl=2.6.8
    Did 40 checks.
       Pass: 40 (100%)
       Skip: 0 ( 0%)
       Fail: 0 ( 0%)

Planted defects:

    PROPERTY-RUN seed=7 budget=quick sbcl=2.6.8
    PLANTED-CAUGHT input.backward-stops-at-line-start by input.buffer.marks-track-edits
    PLANTED-CAUGHT input.gesture-match-ignores-shift by input.gestures.match-their-specifications
    PLANTED-CAUGHT input.motion-compression-ignores-sheet by input.queue.appended-events-keep-their-order
    PLANTED-CAUGHT input.position-off-by-one-after-first-line by input.buffer.marks-track-edits
    PLANTED-CAUGHT input.prepend-appends by input.queue.matches-model
    PLANTED-CAUGHT input.schedule-ignores-time by input.queue.schedule-is-ordered-by-time
    PLANTED-CAUGHT input.slide-forgets-its-anchor by input.slides.extend-and-edit
    PLANTED-CAUGHT input.unparse-drops-the-last-item by input.editor.rescan-ignores-corrected-errors
    PLANTED-SUMMARY defects=8 caught=8 survived=0

Replayed with its defect, the last one shrinks to `(-1) ((:mistake 2 ","))`
again, the descriptor the planted run printed.

Deep run:

    PROPERTY-RUN seed=5 budget=deep sbcl=2.6.8
    Did 40 checks.
       Pass: 40 (100%)
       Skip: 0 ( 0%)
       Fail: 0 ( 0%)

The 19 passing properties were also run with seeds 100 to 111 in one image,
quick budget: 228 runs, no failure. An earlier sweep, while the workstation was
swapping, had failures: one was an error in the model of counted line motion,
since fixed; one was a timeout; and `input.editor.yank-next-goes-round-the-ring`
failed with seed 101 with a condition that was not kept. That seed passes in a
replay and in the later sweep, so a timeout is the likely cause.

## Known failures

"Spec" is the Franz copy of the specification,
`~/projects/lisp-machine/evidence/clim/clim2/specs`. The two copies agree on
every passage cited here. "Franz" is the source in the same checkout; much of
its input editor carries a Symbolics copyright. Nothing was run on Genera, so
there is no statement below about observed Genera behaviour.

### Input editor

1. **Transposing after the first character inserts a newline.**
   `input.editor.transpose-permutes-the-text`, pinned `"a" 1`.
   Typing `a` and then control-T leaves `a` and a newline in the buffer.
   Cause: `Toolkits/CLIM/input-editor/edward.lisp:445`. At the end of a line the
   command steps back, which can reach the start of the buffer. It then takes
   the missing previous character to be a newline (line 454), erases nothing
   and inserts the newline.
   Required: spec input-editing.tex:375 only names the command "Transpose
   adjacent characters". Franz (`com-ie-transpose-characters`) beeps and changes
   nothing when there are not two characters.
2. **A counted kill cannot be yanked back.**
   `input.editor.counted-kill-then-yank-restores`, pinned `"a " 0 :delete-word`.
   Control-U followed by a kill makes one kill ring entry per repetition, so
   control-Y brings back only the last piece.
   Cause: `edward.lisp:312`, `328` and `344` call `edward-kill-object` inside the
   repeat loop, and line 113 merges only if the previous command was a kill.
   Required: spec input-editing.tex:387 says deletion commands repeat by the
   numeric argument and does not mention the kill ring. Franz kills the whole
   range as one entry for the word commands. Its kill-line uses only the sign of
   the argument, so for kill-line there is no precedent for the repetition.
3. **A kill after yank-next lands in the middle of the kill ring.**
   `input.editor.kill-goes-to-the-front-of-the-ring`, pinned `2 1`.
   After control-Y, meta-Y and a new kill, control-Y gives the new kill, but
   meta-Y then skips the most recent older entry.
   Cause: `Toolkits/CLIM/system/internal-buffer.lisp:68` splits the line at the
   rotated cursor, so the new entry goes after the current one instead of last.
   Required: the specification does not say. Franz (`push-history-element`)
   pushes at the front and resets the rotation.

### Gestures

4. **`modifier-state-matches-gesture-name-p` ignores wildcard modifiers.**
   `input.gestures.wildcard-modifiers-match-any-state`, pinned `0`.
   With the gesture `(:left t)`, `event-matches-gesture-name-p` accepts an event
   and this function rejects the same event's modifier state.
   Cause: `Toolkits/CLIM/extended-input/gestures.lisp:357` compares with `eql`.
   Required: the wildcard is a McCLIM extension. Spec extended-input.tex:416
   asks for a match on the modifiers of any specification of the name, so the
   two functions should agree.
5. **Matching some button events signals a type error.**
   `input.gestures.every-button-event-can-be-matched`, pinned `:hold`.
   Affects hold, click, double click, and click and hold events.
   Cause: `gestures.lisp:314` passes `event-type` on, and the types at line 33 do
   not include theirs, so the `check-type` at line 275 fails.
   Required: spec extended-input.tex:401 returns true or false for a device
   event, and silica.tex:909 defines the hold event. Franz accepts every
   `pointer-button-event`. No code in this repository creates these events, so
   only an application or a new backend can hit this.

### Event queue

6. **`event-listen` always signals a type error.** Suspicion 1, confirmed.
   `input.queue.listen-tells-whether-events-are-queued`, pinned for both queue
   classes with an empty queue.
   Cause: `Silex/windowing/queues.lisp:350` passes `nil 0` for the parameters
   `timeout wait-function`, so 0 is called as a function.
   Required: spec silica.tex:665, true if any events are queued, otherwise false.
7. **Configuration events below the top level are dropped.** Suspicion 5,
   confirmed. `input.queue.child-configuration-events-are-kept`, pinned `:simple`.
   Cause: `queues.lisp:240-246`; the push is inside the test for a top-level sheet.
   Required: spec silica.tex:630, `queue-event` places the event into the queue.
   Franz does not queue this event for standard sheets; it handles it at once,
   for sheets at any level. Whether dropping was intended is not recorded in the
   code.
8. **`event-peek` with a type keeps the other events.**
   `input.queue.typed-peek-discards-other-events`, pinned `1`.
   After a typed peek returns an event, `event-read` returns a different one.
   Cause: `Silex/windowing/input.lisp:73` uses `queue-peek-if`, which is
   documented to leave the queue unchanged.
   Required: spec silica.tex:654, "events that are not of that type are first
   removed and discarded". Franz does that. A fix changes behaviour that callers
   may rely on.
9. **A simple queue without a port cannot be read.** Suspicion 4, confirmed.
   `input.queue.events-remain-readable-without-a-port`, pinned `:simple :read`.
   Cause: `queues.lisp:152`, `171` and `305` call `process-next-event` on the
   port, which is `nil` after degrafting. Concurrent queues, the default when
   threads are supported, are not affected.
   Required: spec silica.tex describes reading as taking the next event out of
   the queue and says nothing about degrafted sheets.
10. **One overdue timer event is released per queue operation.** Suspicion 10,
    confirmed. `input.queue.overdue-events-are-released-together`, pinned
    `:simple 2`. With two overdue events, `queue-drain` returns one.
    Cause: `check-schedule`, `queues.lisp:68`. Line 125 has a FIXME about it.
    Required: nothing in the specification covers scheduling. Repeated reads
    should still deliver all of them, later than they were due.

## The other suspicions

- **27, `smooth-kill-line` at the end of the buffer: the condition occurs but
  does not reach the user.** The function signals `cluffer:end-of-buffer`. The
  command `ie-kill-line` handles it and leaves the buffer unchanged, and
  `smooth-clean-buffer` relies on it. The model expects the condition there.
- **28, ambiguous editor gestures: refuted for the standard table.** No physical
  gesture in `*input-editor-commands*` matches two names. The catch-all
  `:ie-insert-object` is excluded, because it is matched last on purpose.

## Where the laws differ from section 2.7

- `accept` of `string` is tested on one line only. An embedded newline is an
  activation gesture, so it ends the token when the buffer is rescanned, and the
  accepted part becomes a single item. Text of several lines is compared through
  `with-input-editing` and `stream-input-buffer`.
- No signal at buffer boundaries: holds for every operation except the kill-line
  case above.
- A counted line motion moves by the whole count from the original column, as in
  Franz. Repeating single steps would lose the column on short lines.
- `:newline` and `:linefeed` count as one key, because SBCL has one character
  for both.
- Editor properties run on a 32 by 32 raster stream, because the stream in
  `Tests/input-editing.lisp` is not interactive and never creates an editor.
  Clipboard use is off (`*killring-uses-clipboard*`), and the kill ring, which
  all editors share, is cleared for each trial.

## Observation, not tested

`now` (`queues.lisp:55`) returns a `single-float`, checked in a running image.
By arithmetic its resolution is 1/8 s after 2^20 s, about 12 days, of image
uptime, and timer delays round accordingly.

## Not run or not read

- `Toolkits/CLIM/extended-input/stream-input.lisp` was not read: two shell
  commands that included it were denied. It implements gesture reading below the
  editor. No finding above depends on it.
- `scripts/test`, because no file it loads changed.
- Genera.
