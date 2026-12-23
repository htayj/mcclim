# fix-input: input editor and gesture findings

Branch `w/fix-input`, based on `3d487809`. Covers findings 1 to 5 of
`prop-input.md`. All five are fixed. Findings 6 to 10 have their cause in
`Silex/windowing/` and were left alone, with their known-failure marks.

| Finding | Commit | Result |
|---|---|---|
| 1. Transpose inserts a newline | `87aa09bf` | fixed, as Genera |
| 2. Counted kill cannot be yanked back | `829a33d2` | fixed, as Genera |
| 3. Kill after yank-next lands in the middle of the ring | `c025758a` | fixed, as Genera |
| 5. Matching some button events signals a type error | `fceb01d8` | fixed, as Genera |
| 4. Wildcard modifiers ignored | `3fe80d7a` | fixed; Genera has no wildcard |

## Checks

Run on the final code, `3fe80d7a`, each through `agent-job --memory-max 4G --
nix develop -c`.

| Command | Result |
|---|---|
| `scripts/properties --seed 13` | exit 0, 427 of 427 checks |
| `scripts/properties --planted --suite input --seed 7` | exit 0, `defects=8 caught=8 survived=0` |
| `scripts/test` | exit 0, 2130 of 2130 checks, `Warnings: 87 (baseline 87)` |
| `scripts/gui-replay-all` | exit 0, `PASS: 5 runs` |

The only known failures left in the input suite are the five queue findings. The
input suite also passed after each of findings 1, 2 and 3, and once with 4 and 5
applied together; the commit for 5 alone was not run. The deep run was not
repeated.

### New tests on the old code

The three product files were put back to `3d487809` and the input suite run with
seed 13. It exits 1 with 14 failures in 42 checks: the seven properties below
and their seven pinned descriptors.

| Property | Shrunk to | Old result |
|---|---|---|
| `transpose-permutes-the-text` | `"a" 1` | `a` and a newline |
| `transpose-swaps-neighbours` | `"a" 1` | the same; pinned `ab`, newline, `a` at 2 gives `ba` |
| `counted-kill-then-yank-restores` | `"a " 0 :delete-word` | only the space comes back |
| `commands-match-model` | open line, `a`, backward, counted kill-line | the newline is killed too |
| `kill-goes-to-the-front-of-the-ring` | `2 1` | meta-Y gives `0`, not `1` |
| `wildcard-modifiers-match-any-state` | `0` | false |
| `every-button-event-can-be-matched` | `:hold` | type error |

## What Genera does

CLIM 72.0, one session, stopped afterwards. The editor was driven inside
`with-input-editing` on an interactor pane by calling `stream-process-gesture`
with key press events. `/` stands for a newline.

Transpose, control-T:

| Text, position | Result, position |
|---|---|
| empty 0; `a` 0; `a` 1; `ab` 0 | unchanged |
| `ab` 1; `ab` 2 | `ba` 2 |
| `abc` 1 | `bac` 2 |
| `ab/cd` 2 | `a/bcd` 3 |
| `ab/cd` 3 | `abc/d` 4 |
| `a/` 2 | `/a` 2 |
| `/a` 1 | `a/` 2 |

Kills. Control-digit sets the count:

| Text, position, keys | Text after the kill | Kill ring |
|---|---|---|
| `one two three four five` 0, c-4 m-D | ` five` | `one two three four` |
| the same at 23, c-4 m-Rubout | `one ` | `two three four five` |
| `one two` 0, c-4 m-D | empty | `one two` |
| `one two three` 0, m-D m-D | ` three` | `one two` |
| `ab/cd/ef` 0, c-K | `/cd/ef` | `ab` |
| `ab/cd/ef` 0, c-4 c-K | `/cd/ef` | `ab` |
| `ab/cd/ef` 1, c-2 c-K | `a/cd/ef` | `b` |
| `ab/cd/ef` 2, c-K | unchanged | an empty string |
| `abcdef` 0, c-4 c-D | `ef` | `abcd` |

Ring order: kill `one`, `two`, `three` separately, c-Y, m-Y, then kill `four`.
The ring is `four three two one`; c-Y gives `four`, and four m-Y give `three`,
`two`, `one`, `four`.

Gestures:

- `(add-gesture-name :probe-any :pointer-button '(:left t))` signals
  `The gesture spec (:LEFT T) is invalid`.
- With `:pointer-button (:left)`, `event-matches-gesture-name-p` is true for
  press, release, click and double click events with the left button and false
  with the right one. `pointer-button-hold-event` and
  `pointer-click-and-hold-event` have no class.

The form that drove the editor:

```lisp
(clim:with-input-editing (window)
  (unless started
    (setq started t)
    (loop for c across text
          do (vector-push-extend
              c (slot-value window 'clim-internals::input-buffer)))
    (setf (clim:stream-insertion-pointer window) position))
  (loop while keys
        do (let ((key (pop keys)))
             (clim-internals::stream-process-gesture
              window
              (make-instance 'clim:key-press-event
                             :sheet window :character nil
                             :key-name (first key)
                             :modifier-state (clim:make-modifier-state (second key)))
              nil))))
```

`keys` is kept outside the body because a kill that empties the buffer rescans
at once and runs the body again. `reset-history` clears
`clim-internals::*kill-ring*` before each case.

## Changes in behaviour

1. **Transpose.** Control-T now swaps the characters on either side of the
   cursor and counts a newline as a character; at the end of the buffer it swaps
   the last two. Before, at the end of any line it swapped the two characters
   before the newline. The old property demanded that, so its law was changed to
   what Genera does, and the case is pinned.
2. **Counted kill.** Counted word kills add one entry. Control-K ignores the
   count. The specification says deletion commands should repeat, but Genera does
   not repeat this one. The model test now includes counted kills.
3. **Kill ring.** A new kill always goes to the front. By reading the code, this
   also covers a kill after a yank from the clipboard, which moves the same
   cursor; that path is not tested, because the tests turn the clipboard off.
4. **Wildcard modifiers.** `modifier-state-matches-gesture-name-p` now agrees with
   `event-matches-gesture-name-p`. Timer gestures ignore modifiers, so a name with
   one now matches any modifier state.
5. **Button events.** Hold, click, double click, and click and hold events match
   `:pointer-button` gestures. They do not match `:pointer-button-press` or
   `:pointer-button-release`. No gesture types were added.

The change for finding 5 is at `event-matches-gesture-p` for
`pointer-button-event`, and for finding 4 at `modifier-state-matches-gesture-name-p`.
The lines that match a translator gesture of `T` were not touched.

## Affected callers

- The text gadgets share the commands through `edward-mixin`, so 1 to 3 apply to
  them too. `gadgets.lisp` needs no edit.
- Nothing in this repository calls `modifier-state-matches-gesture-name-p` or
  creates the click and hold events, apart from the tests.
- Drei has its own commands and is not affected.

## Other differences seen on Genera, not changed

These are not among the findings, so they need a decision:

- At the end of a line, control-K on Genera kills nothing. Here it kills the
  newline.
- A counted control-D on Genera saves the deleted text in the kill ring. Here it
  does not.

From Franz source only, not checked on Genera: a numeric argument between two
kills does not stop them from merging. Here it does.

## Notes

- Reads of the two `gestures.lisp` files were refused at first by an unattended
  permission prompt. The lead cleared them, and findings 4 and 5 were done after
  that.
- One run of the final checks was stopped by the agent harness when the machine
  ran low on memory. It was waiting for a slot; the checks were run again.
