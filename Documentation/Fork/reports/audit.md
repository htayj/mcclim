# Presentation translators

- A `nil` priority, literal or computed, means zero (§23.7.1). Sorting two matching
  translators used to call `floor` on `nil`.
- The menu's item documentation and its printer now pass the matched context type
  to the same documentation function. One passed the whole stack and the other
  passed an entry containing a continuation.
- A named argument such as `|Context-Type|` now receives `:context-type` without
  changing the variable in the body, tester or either documentation function.

**Measured on Genera:** an integer identity translator accepts 5 and 50 in `integer`,
rejects only 50 with a nondefinitive tester in `(integer 0 9)`, and rejects both
before testing in `(or (integer 0 9) string)` and `(and integer (satisfies oddp))`.

Before the fixes, `scripts/properties --suite presentations --seed 4301` passed
132 of 138 checks: `nil-priority`, `menu-context`, `argument-names` and their
three pins failed. With the three fixes the same run passed all 138 checks.
The menu property uses a test frame manager; no graphical replay was run.

# Frames

- `(setf frame-manager)`, and `disown-frame` followed by `adopt-frame`, keep the state of
  a frame but make its panes anew. Output in the old panes is not carried over. Panes are
  kept only across a change of the layout, see `kept-panes.md`.
