# fix-formatting: text, table, item list, graph and border fixes

Branch `w/fix-formatting`, with `master` merged. It covers the 23 known failures
of `prop-formatting.md`.

- **22 of 23 are fixed**, one commit each. Finding 10 is left alone as briefed.
- **`line-breaks` ends for every input.** It had three faults, not one.
- **Tables were rechecked** against Franz `table-formatting.lisp` and live
  Genera. All ten table findings stand; 16 and 18 are fixed differently from
  what the first report expected.

## Results

All runs are on `5cf31a96`, which contains master `6f8e6b70`.

| Gate | Exit | Result |
|---|---|---|
| `scripts/test` | 0 | 2159 of 2159 checks, 87 warnings (baseline 87) |
| `scripts/gui-replay-all` | 0 | 10 of 10 runs |
| `scripts/properties`, seed 4136423216727331769 | **1** | 896 of 899 checks; the three failures are on master too |
| `scripts/properties --planted --suite formatting --seed 7` | 0 | 8 of 8 defects caught |

**`scripts/properties` does not pass on this branch, and it cannot pass on
master `6f8e6b70` either.** A clean export of that master, run with
`--suite records` and the same seed, fails the same three checks:

- `records.arc-stays-in-bounds` and its pin report "Unexpected success" on
  every run. Slanted arcs now have the right bounds, but the property still
  carries `:known-failure` in `Tests/properties/records/replay.lisp`. Removing
  the mark is all it needs. That file is outside this task's ownership.
- `records.replay-equals-drawing:4136423216727331769:13:17` depends on the seed.
  The shrunk scene is a thin circle and a short thick arc with square caps under
  a rotating transformation. It was not investigated.

Before that master was merged, `1fcf1c83` passed `scripts/properties` with seed
1949798339514750870 (892 of 892). With seed 20261223 it failed
`layout.frame.history:20261223:8:6`; an earlier master, exported without this
branch, fails that trial too. It was not investigated.

No formatting property failed in any of these runs. A deep run was not made.

Every fixed property failed before its fix: it was a pinned known failure, which
reports "Unexpected success" as soon as its pin passes. The new property
`line-breaks.always-ends` failed on the old code with a division by zero, and
`line-breaks.no-margin-breaks-at-newlines` without `:count` timed out.

## Findings

Probe names refer to `Tests/properties/formatting/genera/`, which holds the forms
and the answers of CLIM 72.0.

### Text

| # | State | Genera |
|---|---|---|
| 1 `filling.needs-no-flush` | fixed | agrees, `unflushed` |
| 2 `filling.obeys-break-characters` | fixed | agrees, `dashes` |
| 3 `filling.keeps-long-words-whole` | fixed | agrees, `long-word` |
| 4 `filling.flushing-does-not-split-words` | fixed | agrees, `flushed` |
| 5 `filling.prefix-follows-newlines` | fixed | agrees, `prefix-newline` |
| 6 `filling.default-width-is-80-characters` | fixed | agrees, `default-width`: 640 pixels |
| 7 `indenting.needs-no-final-newline` | fixed | agrees, `indent-one-line` |
| 8 `indenting.leaves-earlier-output-alone` | fixed | agrees, `indent-after-text` |
| 9 `line-breaks.no-margin-breaks-at-newlines` | fixed | internal function |
| 10 `text-size.cursor-advances-by-the-width` | not fixed | font and render code, outside this brief |

- **9** had three faults: a nil margin repeated one break for ever; a numeric
  width with a negative margin moved the start backwards for ever; a width of 0
  divided by zero.
- **4** also applies to every stream that wraps at words, not only inside
  `filling-output`. Outside it, a word wider than the whole line is still split,
  because the rest would not be visible.

### Tables and item lists

| # | State | Evidence |
|---|---|---|
| 11 `cell.accepts-nil-minimum` | fixed | Genera and Franz accept nil |
| 12 `cell.fits-its-output` | fixed | `offset-output`: a box drawn at 7,9 gives a 10 by 10 cell |
| 13 `table.starts-at-the-cursor-it-does-not-move` | fixed | `text-keeps-cursor`: the table is at 50,30 |
| 14 `table.graphics-start-at-the-cursor` | fixed | `graphics-moves-cursor`: 50,30 |
| 15 `table.graphics-align-at-the-bottom` | fixed, by the specification | Genera and Franz reject `:baseline` |
| 16 `table.multiple-columns-accept-uneven-columns` | fixed | `uneven-columns`, `seven-row-columns`: the option is ignored |
| 17 `item-list.skips-intervening-records` | fixed | `two-rows-wrapped` equals `two-rows` |
| 18 `item-list.initial-spacing` | fixed | `initial-spacing`: starts at 6 for `:x-spacing 6` |
| 19 `item-list.too-many-items-ignore-n-rows` | fixed | `both-exceeded-down` |
| 20 `item-list.columns-align` | fixed | `two-columns`: both columns line up |

- **12**: text counts from the cursor position where it starts, so leading spaces
  keep their width.
- **16**: Genera and Franz break up only tables made of rows. A table made with
  `formatting-column` is now never broken up, even if its columns are equal.
- **18**: the space is the whole `:x-spacing`, on the left only. The
  specification says about half, but Genera and Franz agree with each other.
- **20**: item lists now share the grid layout of tables. `:max-width` and
  `:max-height` work both row-wise and column-wise; two combinations used to be
  ignored.

### Graphs and borders

| # | State | Evidence |
|---|---|---|
| 21 `graph.cutoff-keeps-shallower-nodes` | fixed, by the specification | `cutoff-merged-loses`: Genera loses node D too |
| 22 `graph.maximized-roots-may-be-inferiors` | fixed | `root-is-inferior-maximized`: A is one generation after B |
| 23 `border.underline-follows-the-baseline` | fixed | `underline-text`: line at 40, text from 30 with its baseline at 10 |

- **21**: nodes are now generated breadth first, so the object printer is called
  in a different order. Placement does not depend on that order.

## Where the fork differs from Genera on purpose

| Behaviour | Genera | Fork |
|---|---|---|
| `:align-y :baseline` | error: fell through ECASE, for text and for graphics | specification |
| Cutoff with merged duplicates | loses D in A→B→C, A→C→D at depth 3 | keeps D |
| Item list that does not fill its grid | error: subscript out of bounds | laid out |
| Item list with the cursor at 50,30 | placed at 0,0, though tables go to the cursor | at the cursor |
| `:underline` of a box, or of several lines | one line across everything | under text only, once per line |
| Word wider than the fill width, last in the body | followed by a line break | no line break |
| Cursor after a table with a cell of small letters, a new line and very large letters | above the lower edge by a small line, 12 | by a large line, as for all other tables |
| Cursor after an indented body that ends in a newline | right of the last text: `yy` at 32,14 | start of the next line |

The default `:align-y` of a cell used to be `:baseline` here, as in the
specification. It is now `:top`, as on Genera and in Franz, where text and graphics
both start at the top of the row (`genera/align-y.lisp`). `nil`, which `format-items`
passes when it is given no alignment, means the default too.

## Differences left alone

These are not among the findings. Someone should decide on them.

- Genera ignores `:multiple-columns` for tables of five rows or fewer, and puts
  at least three rows in a column.
- With `:max-width` and items that do not fit in one row, Genera uses the widest
  item for every column. The fork uses the real column widths, so it may fit
  more columns.
- Without limits, Genera picks a shape by the golden ratio. The fork fills the
  width of the stream.
- `indenting-output` that starts in mid-line indents the rest of that line on
  Genera (`indent-in-mid-line`: `a` at 40). The fork indents from the next line.
- Borders with `:move-cursor nil` still start text at the origin of the page; on
  Genera it is at the cursor. Graphics stay where they are drawn in both, and
  several callers rely on that, so I did not touch it.
- In filled output with a prefix, a word wider than the line that comes right
  after an explicit newline leaves a line with only the prefix.

## Affected callers

From reading the callers; none was run except through the gates above.

- **Item lists now line up in columns**: possibilities in
  `Toolkits/CLIM/input-editor/complete-input.lisp`, command menus in
  `Toolkits/CLIM/commands/processor.lisp`, `Applications/Listener/`
  (`asdf.lisp`, `dev-commands.lisp`, `util.lisp`), `Applications/Clouseau`,
  `Applications/Scigraph`, `Toolkits/CLIM/dialogs/accept-values-mixin.lisp` and
  several examples. They may show fewer items in a row than before. Menus from
  `menu-choose` have one column by default and keep their shape.
- **Graphics in table cells** move to the bottom of the row, and space drawn
  around them by offset is dropped: `Examples/borders-and-outlines.lisp`.
- **`filling-output`**: one form in `Examples/misc-tests.lisp` gives no width and
  now fills to 80 characters instead of the page. `Libraries/ESA/esa.lisp` gives
  a width; long words in its minibuffer now reach over the edge.
- **Panes that wrap at words** move a word that does not fit after a flush to the
  next line, where they used to split it.

## Ownership

Outside the files the brief names, with the lead's permission:

- `Toolkits/CLIM/extended-output/output-buffer.lisp`: only `stream-text-break`
  and its call in `stream-rewrap-text-record`.
- `Toolkits/CLIM/extended-output/utilities.lisp`: only `line-breaks`.

`Tests/text-formatting.lisp` is unchanged; the regressions are pinned properties.
Two planted defects were adapted to the new arguments of the functions they wrap.
