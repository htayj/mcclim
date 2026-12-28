# Geometry, drawing and resource coverage

## Faults found

- A complement of a bounded region failed to intersect itself. Two such complements always
  overlap outside both bounds. A bounded region misses a complement when the excluded region
  contains it, not the other way round. See the region predicates in `regions.tex`.
- `region-set-regions` can return any sequence (CLIM II §3.1). The default mapper expected a
  list. Both cubic Bézier constructors also accepted point sequences but passed vectors on to
  list operations. They now store a list. The Bézier protocol is an extension.
- Equality with the identity or a translation wrongly assumed that a transformation of another
  implementation could not have the same effect. The tests use a horizontal shift implemented
  with the transformation protocol. See `transforms.tex`, `transformation-equal`.
- The three device font readers disagreed with `text-style-components`: size was `:normal`
  instead of `:device`, and family and face had no method. They now use the components for
  that style (CLIM II §11.1.1). A more specific reader such as that for TrueType size still wins.
- Two successive transformations of a general design ran in reverse order. Separately,
  `draw-design` applied its `:transformation` before the design's own transformation. The
  option changes the medium; it scales a translation already in the design. The optional clip
  is in drawing coordinates, not those of the source design. See `designs.tex` lines 227–246
  and `drawing-options.tex` lines 239–261. The existing Genera probes check restoration of
  drawing options, not this order. See also `changes-for-applications.md`.

## Entries that coverage cannot distinguish

- In `regions.lisp` the two early `region-equal` methods on pairs of everywhere or nowhere
  regions serve constant definition. The later `def-method` forms replace both methods, so a
  test after load cannot enter the earlier bodies.
- `transform-region` on the identity and `t` is bypassed for every design, including every
  region: the around method returns the design before calling the primary method.
- `coordinate` is inline; the test also calls it out of line. The `text-style-size` method on
  `t` was reached by the device font test before the fix. It is now a fallback for objects
  without their own reader, not a reader used by the standard or device styles.
- The generic region-set traversal and right-hand identity and translation methods need
  application classes to exercise them. The tests supply those. A medium implementing only
  polygon drawing exercises the default drawing methods without a display.

## Runs

Only the new FiveAM cases were selected after loading `mcclim/test` on SBCL 2.6.8.

- `a4ded0b1c` plus the regression tests, before the fixes: 202 checks, 183 passed, 19 failed,
  none skipped. The failures included two vectors rejected as lists and a rectangle drawn at
  `(3 1 7 4)` instead of `(6 3 10 6)`.
- `59300155e`, including `next` through `b0507f62`: 20 cases, 208 checks, 208 passed,
  none skipped. The final tests also check clip placement and restoration and omit the device
  font merge checks covered separately. More assertions ran after the type errors were fixed.
- `42afc41c2` merges `next` through `b5763d228` after that run. No changed Lisp file of this
  work differed from `59300155e` after the merge. No rerun on the merge or this report.

No full suite, warning gate, lint, coverage measurement, backend run, GUI replay or Genera run.
These are unit tests, not new generated properties.
