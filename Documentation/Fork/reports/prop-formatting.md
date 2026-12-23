# prop-formatting: text, table, graph and border properties

Branch `w/prop-formatting`, with `master` merged at the lead's request. Brief 5.5 of
`Documentation/Fork/plans/properties.md`. Product code is unchanged.

- **The quick budget passes** apart from 23 known failures, each pinned.
- **All 8 planted defects are caught**, each by a violated law: the five of
  the brief and three more.
- **Most urgent**: `filling-output` often does not fill at all (1), tables with
  `:move-cursor nil` go to the page origin (13), and `line-breaks` can loop
  forever while allocating (9).

## Results

All commands ran through `agent-job --memory-max 4G -- nix develop -c`, except the
saved-core row, which used the same SBCL and environment without `nix develop`.

| Command | Result |
|---|---|
| `scripts/properties --suite formatting --seed 20261223` | exit 0: 79 of 79 checks pass, 46 of them known-failure reports (23 properties and their pins) |
| `... --planted --suite formatting --seed 7` | exit 0: 8 of 8 caught |
| `... --replay formatting.graph.maximized-cycles-stay-apart:7:0:2 --defect formatting.generation-separation-halved` | exit 1, same shrunk descriptor as the planted run |
| `... --suite self-test --seed 7` | exit 0: 230 of 230 pass, including the domains of the new generators |
| All properties, seeds 1, 2 and 3, from a saved core | only the 23 known failures fail |
| `... --deep --suite formatting --seed 5` | **did not finish**; see below |

**Deep run.** It was killed when the machine ran out of memory. Until then it
had finished the text and table properties and had started the item lists. Its
one failure was a timeout: trial 4639 of `item-list.items-flow-in-order` ran for
178 s while the machine was swapping. Replayed alone, that trial passes, in a job
of 14 s including the build. The remaining item-list properties and all graph and
border properties have had no deep run. It was not repeated, because the lead
limits deep runs to one.

Quick run:

    PROPERTY-RUN seed=20261223 budget=quick sbcl=2.6.8
    Did 79 checks.
    Pass: 79 (100%)
    Skip: 0 ( 0%)
    Fail: 0 ( 0%)

Planted defects:

    PROPERTY-RUN seed=7 budget=quick sbcl=2.6.8
    PLANTED-CAUGHT formatting.border-padding-dropped by formatting.border.surrounds-the-padded-output
    PLANTED-CAUGHT formatting.conjunction-dropped by formatting.textual-list.matches-the-specification
    PLANTED-CAUGHT formatting.fills-one-word-too-few by formatting.filling.breaks-between-words
    PLANTED-CAUGHT formatting.fills-one-word-too-many by formatting.filling.breaks-between-words
    PLANTED-CAUGHT formatting.generation-separation-halved by formatting.graph.maximized-cycles-stay-apart
    PLANTED-CAUGHT formatting.item-list-slices-too-long by formatting.item-list.items-flow-in-order
    PLANTED-CAUGHT formatting.widths-from-the-first-row by formatting.table.multiple-columns-keep-rows
    PLANTED-CAUGHT formatting.x-spacing-ignored by formatting.table.multiple-columns-keep-rows
    PLANTED-SUMMARY defects=8 caught=8 survived=0

## Findings

Property names omit the prefix `formatting.`. Source files are in
`Toolkits/CLIM/extended-output`. "Spec" is the Franz copy,
`clim2/specs/*.tex`. Causes come from reading the source; no fix was tried.

### Text (`text-formatting.tex`)

1. **`filling.needs-no-flush`**. Text still buffered when the body returns is
   not filled. The text record is wrapped when it is closed, and by then the
   margin is restored: `text-formatting.lisp:28-34` does not close the record
   first. Spec line 73: the stream inserts line breaks into the output written
   to it.
2. **`filling.obeys-break-characters`**. `:break-characters` has no effect.
   `stream-text-break` tests for `#\space` (`output-buffer.lisp:422`), and
   nothing reads `line-break-strategy`. Spec lines 84-86: words are separated
   by the given characters, and lines break there.
3. **`filling.keeps-long-words-whole`**. A word wider than the fill width is
   split (`output-buffer.lisp:415-418`). Spec line 87: words are not split, so
   output may be wider than `fill-width`.
4. **`filling.flushing-does-not-split-words`**. After a flush in mid-line, a word
   that does not fit is split even if it fits on the next line. The search in
   `output-buffer.lisp:415-425` keeps the character position when the new
   record has no space before it. Same spec text as 3.
5. **`filling.prefix-follows-newlines`**. `:after-line-break` is not written
   after an explicit newline (`text-formatting.lisp:66-67`). Spec line 91: the
   string appears at the beginning of each new line. Franz's `stream-terpri`
   on a filling stream writes it.
6. **`filling.default-width-is-80-characters`**. The default is the right edge of
   the page (`text-formatting.lisp:26`). Spec line 80: 80 characters.
7. **`indenting.needs-no-final-newline`**. A last line without a newline is not
   indented. Same mechanism as 1: `text-formatting.lisp:84-93`. Spec line 38:
   whitespace is inserted at the beginning of each line.
8. **`indenting.leaves-earlier-output-alone`**. Text already written on the line
   moves right with the form, because `text-formatting.lisp:91` moves the
   cursor under an open text record. The spec advises starting with
   `fresh-line`, but gives no licence to move earlier output.
9. **`line-breaks.no-margin-breaks-at-newlines`**. With `:margin nil`,
   `climi::line-breaks` never advances its start (`utilities.lisp:244-255`). It
   returns the same index repeatedly and, without `:count`, does not end. It
   also reports soft breaks, against its docstring. The function is internal,
   and its only caller in the toolkit passes a margin. **Do not call it on
   `" a"` with a nil margin and no `:count`: it conses until killed.**
10. **`text-size.cursor-advances-by-the-width`**. Writing `"."` advances the
    cursor by 7, but `stream-string-width` and the cursor delta of `text-size`
    are 3. `text-metrics` returns the extent of the ink as the advance
    (`output-buffer.lisp:248`). `extended-output.tex:384-391`: the width is how
    the cursor would move.

### Tables and item lists (`table-formatting.tex`)

11. **`cell.accepts-nil-minimum`**. `:min-width nil` and `:min-height nil`
    signal in `parse-space` (`table-formatting.lisp:178-181`). Spec line 250:
    nil is the default.
12. **`cell.fits-its-output`**. Output drawn at 1,0 gives a cell one unit too
    wide, because `ensure-gutter` draws at 0,0 (`table-formatting.lisp:184`).
    Spec lines 76-78: the bounding rectangle of the output is the cell's
    contents.
13. **`table.starts-at-the-cursor-it-does-not-move`**. With `:move-cursor nil`
    the table is added at the page origin (`table-formatting.lisp:150-154`).
    Spec line 127: its upper left corner is at the cursor position. A probe
    showed the same for item lists. Borders use the same function, but
    their placement was not tested.
14. **`table.graphics-start-at-the-cursor`**. A table that starts with graphics
    lands one ascent below the cursor, because it is inserted as an item on the
    text baseline (`table-formatting.lisp:159-161`). Same spec line.
15. **`table.graphics-align-at-the-bottom`**. Under `:align-y :baseline`, boxes
    hang from the baseline by their origin (`table-formatting.lisp:714-717`).
    Spec lines 243-245: graphical cells are aligned at the bottom.
16. **`table.multiple-columns-accept-uneven-columns`**. With
    `formatting-column`, `:multiple-columns` signals no-applicable-method if an
    earlier column is shorter than a later one. The loop at
    `table-formatting.lisp:600-603` does not skip missing cells. The spec sets
    no such restriction.
17. **`item-list.skips-intervening-records`**. `:n-rows` counts children, not
    cells, so items inside one presentation are miscounted
    (`table-formatting.lisp:687`). Line 694 has the same fault for `:n-columns`
    but is not tested. Spec line 591: intervening records are skipped.
18. **`item-list.initial-spacing`**. It has no effect by default. The blank space
    is computed (`table-formatting.lisp:618`), but the list is then inserted by
    its first item's edge (`:159-161`). It works with `:move-cursor nil`. Spec
    line 321: whitespace precedes the first item on each line.
19. **`item-list.too-many-items-ignore-n-rows`**. The spec copies differ. Franz,
    lines 311-313: if both `:n-columns` and `:n-rows` are given and exceeded,
    `:n-rows` is ignored. The copy in this repository lets `:row-wise` decide,
    and `table-formatting.lisp:692-694` does that.
20. **`item-list.columns-align`**. The spec copies differ. Franz speaks of the
    columns of an item list, their spacing and their widths (lines 297-307).
    The copy in this repository says items are not aligned, as in
    `adjust-item-list-1`. That Franz means aligned columns is my reading, not
    an explicit sentence.

### Graphs and borders

21. **`graph.cutoff-keeps-shallower-nodes`**. With merged duplicates and
    `:cutoff-depth`, a node first reached at the cutoff loses its inferiors,
    even if a shorter path also leads to it (`graph-formatting.lisp:290-298`).
    `graph-formatting.tex:77` omits only nodes deeper than the cutoff. A comment
    in Franz's `graph-formatting.lisp:581` names the same possible bug there.
22. **`graph.maximized-roots-may-be-inferiors`**. With `:maximize-generations t`,
    a root listed before another root that is its parent is placed in the first
    generation, and nodes can overlap. `graph-formatting.lisp:455` skips it,
    but the loop at `:507` places it first. The option is not in the spec;
    overlapping nodes are wrong under any reading.
23. **`border.underline-follows-the-baseline`**. `:underline` is drawn at the
    bottom of the text, below the descent (`bordered-output.lisp:391`).
    `bordered-output.tex:44-45`: along the baseline.

## Other observations

- `format-textual-list` matches the specification text. Franz's code differs from
  that text for two items with a conjunction: it prints `1 and 2`, not
  `1, and 2`.
- Section 4 of the plan lists no suspicion in this module.
- The laws for transposed tables, nested tables, equal widths, tree and DAG
  layout, unmerged paths and cycles from one root hold.

## Limits

- Franz's `clim/table-formatting.lisp` was not read: access was denied. Table and
  item-list findings rest on the specification text alone.
- `:max-height` with `:row-wise t` and `:max-width` with `:row-wise nil` are
  ignored. I dropped a property for this, because its failures needed limits that
  conflict, and the spec does not rank them.
- Filling is checked with a 2 pixel tolerance for glyph bearings. Wrapping is
  otherwise tested only on bodies that flush, because of finding 1.
- Bidirectional and combining text is checked for preservation and fit only.
- Border tests compare bounding rectangles, not the drawn curves.
- Multiple-column tables are tested with rows of equal length, apart from 16.

## Not run

- `scripts/test` and the rest of `scripts/properties`: only the suites above ran.
- GUI replays: nothing here needs one.
