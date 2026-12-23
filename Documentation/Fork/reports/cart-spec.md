# Report: cart-spec

Worker `cart-spec`, branch `w/cart-spec`, 2026-12-23, on `6b8d8c5b`.
Cluster: `source/clim-2-spec`,
<http://192.168.7.152:7070/ui/#graph/source%2Fclim-2-spec>.

**Status: stuck, not done.** The model is complete, but only 1,090 of its
1,984 entities are in Cartulary. The server went down three times during my
loads, so I stopped writing to it.

## Decision needed

How should the remaining 894 entities be loaded? The server's logs and memory
limit need to be looked at first; I have no access to either. My suggestion is
to finish with one bulk writer at a time once the cause is known.

## Outages

| Load | Result |
| --- | --- |
| One 31 MB `import_cluster` request | Connection reset, then refused; back after at least 40 s |
| One entity per `tell`, about 12 a second | Refused after 487 entities |
| The same with a 0.25 s pause and rests | Dropped after 1,089 logged entities |

- `source/mcclim-fork` was being written throughout (v1370 to v1969), so its
  worker probably saw the same outages.
- The cause is not proven. Memory exhaustion fits; the large import probably
  caused the first outage.
- `source/clim-2` (v161), `source/franz-clim2` (v863) and
  `lisp-machines-genera` (v496) kept their versions. I wrote to none of them.

## Done criteria

| Criterion | State |
| --- | --- |
| `check_catalog_gate` ready | Not run; cannot pass on a partial load. Last status: draft |
| Entity count per kind equals section 2.1 | True of the local model; not true of the live cluster |
| `get_frontier` empty | Not run on the server; the model has no undefined targets |
| Web UI link | Above |

Live: all sections, invariants, classes, variables, constants, options,
initargs and presentation types, and 199 of 1,031 operations. A count query
returned 680 `spec-kind` facts against 679 in the log: the last write committed
although its connection dropped.

Missing: 832 operations, 7 relation entities, 51 divergences, the 3 spec-copy
entities and one type-level operator entity.

## Findings that affect the parity plan

1. **The 18 "missing" Silica names are not in the published specification.**
   They lie in a `\comment{...}` block, `silica.tex` lines 1867 to the end,
   whose closing line is `%% end of long comment`. It holds 20 entries: those
   18, `:medium-type`, and a second `process-next-event`. This removes the
   specification as a reason for `gap-silica-input` and for the Silica part of
   `gap-exports`. Franz still exports 15 of the names.
2. **The Franz copy is the original text; the fork's copy is an edited one.**
   The Franz TeX equals the text first imported here in December 2000
   (`a03608bb`), apart from whitespace and a header in `psfig+.tex`. Every
   difference between the copies is therefore a later edit in this repository.
   Under the rule that historical CLIM comes first, the Franz copy is the better
   authority wherever they differ. Section 0 of the plan says the opposite.
3. **`gap.py` misses 16 definitions**: 12 `\Callback` entries in `gadgets.tex`
   and 4 `\Defdp` server paths in `silica.tex`. The source has 1,512 entries,
   not 1,496. The extra ones have their own kinds, so the 19 counts in
   section 2.1 still match exactly.
4. **`gap.py` drops keywords from the drawing functions.** `\DrawingOptions`
   and similar macros expand to keywords such as `ink` and `line-style`; the
   script deletes them. The model expands them.
5. **The fork's copy contradicts itself on the input editor.** It relaxes the
   pointer rule from SP <= IP <= FP to SP <= FP and IP <= FP, while the
   `stream-scan-pointer` entry still requires SP <= IP.

## Differences between the copies

I recorded 51: 25 semantics, 10 signature, 7 correction, 3 definition name,
3 added definition, 2 parameter name, 1 definition kind. Each quotes a line in
both copies, except the 3 definitions Franz lacks; a script checked that each
quoted passage occurs in its own copy and not in the other. They are not loaded
yet. Those most likely to matter:

- `compute-difference-set`, `augment-draw-set`,
  `note-output-record-child-changed` and `propagate-output-record-changes`
  have different arguments. The planner's `augment-draw-set` gap differs
  between the copies.
- `redisplay-output-record` keeps `x y parent-x parent-y` in its argument list
  but no longer says what they do.
- `formatting-item-list` has a different layout rule and drops
  `:stream-width` and `:stream-height`.
- `draw-text` treats `toward-point` and `transform-glyphs` differently.
- Command table menus and keystrokes: inheritance and second return values.
- `gadget-value` on list and option panes returns the item in the Franz copy
  and its value in the fork's.

Spelling, grammar and figure-inclusion changes were read and left out.

## Modelling choices to check

- One entity per definition entry, so a symbol documented twice has two
  entities, linked by `restates`.
- An `absent` value means the entry text states none. `mutates` was classified
  by me from entry names and opening sentences; failure cases, superclasses and
  instantiability were extracted by pattern. None was reviewed by anyone else.
- Entries in the commented-out block carry `in-published-text` false.
- The home package of the Common Lisp Streams appendix follows the planner's
  `clim-lisp`. The text does not say so; confidence is 0.6.
- The type-level entity `clim-operator` gives root concepts the operation link
  that the gate requires.
- `exercised-by`, `observed-in` and `defined-in` are not used: the
  specification has no tests, observations or source modules.

## What was run

- `gap.py`: reproduced 1,496 entries and all 19 kind counts.
- My extractor: 1,512 entries and 299 chapters and sections; none of the
  planner's entries was missing.
- `resolve_entity` for all 1,984 names against the new cluster: no matches.
- `seed_source_anchors`: 1,811 inserted (1,512 definitions, 299 sections).
- Not run: the full comparison of the live cluster with the model,
  `check_catalog_gate`, `get_frontier`, `get_gaps`. No McCLIM build was run.

## Resuming

The scripts are outside the repository, in a temporary directory that a reboot
may clear: `/tmp/claude-1000/s/076428241841/scratchpad/` (`extract.py`,
`model.py`, `div.py`, `setup.py`, `load.py`, `tell.py`, `check.py`,
`done.log`). `python3 tell.py N PAUSE` loads the next N entities. First add the
one entity that committed without being logged to `done.log`, or it will be
sent twice. Then run `check.py`, `get_frontier` and `check_catalog_gate`.
