# Report: cart-franz

Worker `cart-franz`, branch `w/cart-franz`, 2026-12-24. All times are EST.

| Cluster | State |
| --- | --- |
| `source/franz-clim2` | **Complete.** Symbol layer loaded, equal to the model, gate `ready` |
| `synth/clim-parity@rev1` | **Not complete.** 1,136 of 8,088 steps, gate `draft` |

The synthesis stopped because the server ran out of heap while it stored an
alignment. Alignment writes are off until the server is changed. The comparison the
synthesis was for does not depend on the load. It was made offline and is in
[`parity/synthesis/divergences.md`](../parity/synthesis/divergences.md).

Web UI:

- <http://192.168.7.152:7070/ui/#graph/source%2Ffranz-clim2>
- <http://192.168.7.152:7070/ui/#graph/synth%2Fclim-parity%40rev1>

## Still divergent, and not shown by the ledger

The ledger compares the fork with the specification and has one open disagreement,
`medium-copy-area`. Against CLIM 72.0 on Genera there are these besides:

| Divergence | Count | Table |
| --- | ---: | --- |
| The fork rejects a call that Genera accepts | 57 | A |
| `CLIM` and `CLIM-SYS` names that the fork does not export | 190 | B |
| `CLIM-SILICA` names that the fork does not export | 199 | C |
| Setf function not found, accessor exported by the fork | 35 | D |
| Setf function not found, accessor absent too | 50 | D |
| Exported by the fork with nothing defined, defined on Genera | 2 | E |
| Groups of behaviour differences the tests accept (72 probes) | 21 | `known-gaps.lisp` |

- **The 57 rejected calls need a decision.** In 53 the ledger says `conforms`: the
  fork follows the specification, and Genera takes more. In 53 (not the same 53)
  Franz takes every call Genera takes, so the fork stands alone. The four where Franz
  differs too are `accept-values-command-button`, `command-enabled`,
  `erase-output-record` and `with-input-editing`. Historical CLIM comes first by our
  rules, so I recommend to accept the Genera calls wherever the specification does
  not forbid it.
- In 14 of the 57 the fork requires an argument that Genera does not:
  `frame-properties` and `port-properties` with their setf functions,
  `stream-text-output-record`, `propagate-output-record-changes-p`,
  `presentation-refined-position-test`, `accept-values-command-button`,
  `filling-output`, `tracking-pointer`, `with-first-quadrant-coordinates`,
  `with-local-coordinates`, `with-look-and-feel-realization`, `with-pointer-grabbed`.
- **169 of the 190 missing names are in the wrong tier.** The ledger has them only as
  Franz extensions, tier 2. Genera defines them, so they belong in tier 1. The other
  21 are in no list of the ledger. Franz defines 165 of the 190.
- `suggest` and `cursor-set-position` are the two names of table E. The ledger counts
  them among its exports without a definition.
- Outside the specification the fork and Franz share 73 names. 60 agree, 9 differ in
  their argument lists (table F), and in 4 one side has nothing defined.
- Genera exports 45 names of the specification with nothing defined (table G), so it
  gives no behaviour to match for them.

Limits: names and argument lists only. 952 symbols had a list on both sides. Classes,
superclasses and initargs were not compared with Genera. "Not found" for a setf
function rests on a scan of the source and on the catalogue, not on a loaded image.

## Part 1: the Franz symbol layer

It is a layer of the existing `source/franz-clim2`, not a new cluster. Two sources
describing one checkout at one commit would split the graph, the Cartulary skill
says to extend an existing cluster, and the definition sites can point at the
`franz-source-file` entities that were already there. Section 4 of the plan asks
for the same. No earlier entity or fact was changed.

| | Count |
| --- | ---: |
| Entities added | 2,122 |
| Facts added | 21,887 |
| Exports of `CLIM` | 1,437 |
| Exports of `CLIM-SYS` | 32 |
| Exports of `CLIM-SILICA` | 235 |
| Exports of `CLIM-UTILS` | 232 |
| Setf functions of exported names | 179 |
| Symbols with a definition | 1,988 |
| Symbols exported with no definition found | 116 |
| Symbols marked `franz-extension` | 296 |

- The four export counts equal the plan's. The plan's 313 extensions are 296 now,
  which is what the current ledger has.
- Each symbol has package, kind, definition site, argument list, definition
  status, and for classes direct superclasses and initargs.
- The tool is `Tools/parity/franz_exports.py`. Two runs gave identical output. It
  adds to the scan of the ledger the names made by `define-gadget-view`,
  `define-presentation-generic-function`, `define-modify-macro` and `defstruct`.
- All 2,023 definition sites point at files in the catalogue. In 1,752 the name
  itself stands within four lines of the site. I read the start of the list of the
  other 271: they were names made by a macro or by a slot option. I did not read
  all 271.

Choices to check:

- API entities have meta kind `general`, as in `source/mcclim-fork`. The gate asks
  of an operation what it mutates and preserves, which a text scan cannot say.
- `CLIM-LISP` (1,008 names, nearly all Common Lisp) is not catalogued.
- Facts cite the files (`utils/packages.lisp` and the defining file), not one
  anchor per symbol. This made 574 writes in place of about 2,100. The gate
  therefore does not count exports; I compared them with the model instead.
- The directories `pre-silica`, `xlib` and `tk` are not scanned, as in the ledger.
- The description of the cluster still says "File-level inventory".

## Part 2: the synthesis

The plan is `plan.jsonl`, 1.9 MB, one write per line; line N is step N. It names all
3,056 entities of the Genera catalogue and so repeats much of the symbol dump. For that
reason it is **kept out of the repository**, as `cart-genera.md` did with its results. It
is in `~/worktrees/.mcclim-cartulary/cart-franz/`, with `resume.jsonl` and the inputs.

It can be made again from the four catalogues: `readsrc.py` reads them, `homo.py` finds
the pairs the gate forces, `align.py` and `derive.py` make the alignments and derivations
with the comparison in `Tools/parity/synthesis.py`, and `mkplan.py` writes the plan.
These scripts are in the same folder. `synthesis.py` alone does not write the plan.
`readsrc.py` does not read the 51 `spec-divergence` entities of the specification; I added
them from the import file of `cart-spec`.

| Steps | Content | On the server |
| --- | --- | --- |
| 1 | The cluster with its four imports and its profile | yes |
| 2 to 3699 | 3,698 alignments of one symbol in two catalogues | 1,135 |
| 3700 to 3885 | 186 derivations | none |
| 3886 to 6765 | 2,880 alignments the gate forces on equal names | none |
| 6766 to 8088 | 1,323 alignments the gate forces on equal head nouns | none |

- The 1,135 alignments are specification with Franz 513, specification with the fork
  404, Genera with the fork 134, specification with Genera 48, Franz with Genera 36.
- **The fact left out of `source/clim-2-spec`** (`spec-copy.fork` `derived-from`
  `spec-copy.original-import`) is step 3700 and is **not on the server**.
- Offline, no entity of the four catalogues is without a derivation that
  accounts for it, and no two derivations make the same target. Whether the gate
  becomes `ready` is a prediction until the load is done.
- A synthesis accepts no free entities. The `gap` entities of the plan are therefore
  derivation targets named `gap.*`, with tier, status and evidence in the summary.
  `implemented.*` targets hold what the fork has, by chapter of the specification.
  Open decisions are `deferred-until` facts that begin with the tier.
- Relations: `conforms`, `extended` and the like are `equivalent-role`, `subsumes` for
  an option or a method; a differing argument list is `partial-analog`; a name with
  nothing behind it is `false-friend`.
- The 1,323 head-noun alignments say only that two panes, frames, windows or buffers
  share a noun. They say nothing about parity.
- I assigned the operators behind each behaviour gap by reading the probe forms.
- `check_catalog_gate` refuses a synthesis. Its gate is computed after each write and
  read from the cluster's `gate_status`. `get_gaps` and `get_frontier` were not run for
  completeness, because the cluster is not complete.
- `source/mcclim-fork` is pinned to `6b8d8c5b` and the ledger is newer: two exports of
  `CLIM-BACKEND` (`output-copying-medium-mixin`, `output-copying-stream-mixin`) are not
  in the catalogue, and six names it calls `exported-only` are defined now. The plan
  uses the ledger where the two differ.

## How to resume

Not before the server is changed so that an alignment does not load the imported
catalogues again. No pace makes it safe.

```
KEPT=~/worktrees/.mcclim-cartulary/cart-franz
cp $KEPT/resume.jsonl STATE
python3 Tools/parity/load_synthesis.py $KEPT/plan.jsonl STATE \
    --url http://192.168.7.152:7070 --agent NAME --limit 0
```

`--limit 0` writes nothing. It compares version and commit with the log and reads the
number of derivations back. Then give `--limit 100` and look at the server's memory
before a longer run. Keep STATE: it is the log every later run continues from.

- The loader sends one request at a time, waits 2 s after each write, and logs a write
  before it sends it. If the answer is lost, the next run sees from the server's
  version whether the write was committed, and does not send it twice.
- It stops, and sends nothing more, on any error, on one write over 5 s, or on five in
  a row over 3 s.
- `Tools/parity/test_load_synthesis.py` runs it against a local stand-in: no fault,
  answer lost with and without commit, a refused write, a slow write, and a foreign
  write. All six are ok. This committed form has not been run against the real server;
  the 1,136 steps were sent by the scratch loader it was made from.
- The statuses in the plan are those of the ledger at this commit. If the fork has moved
  on, steps 2 to 1136 are on the server as they are, and the rest should be made again.
- The tables of divergences are made from `inputs.json` (the facts of the four
  catalogues, 2.4 MB) in the same folder. The plan scripts have paths of this machine in
  them, among them `/var/tmp/mcclim-cart-franz/`.

## What happened on the server

| Time | Event |
| --- | --- |
| 07:17 | A 404 from a mistake in my loader (a type updated before it was defined). Fixed |
| 07:30, 07:32 | Two slow spells in the Franz load, one write of 38 s. Admin: a stall of the shared storage |
| 07:49 | `source/franz-clim2` complete at v1435, gate `ready` |
| 07:52 | Five writes in a row over 1 s; pause |
| 07:55 | A 400: my loader sent an alignment again that was already stored. The server refused it. Fixed |
| 08:14 to 08:21 | Three slow spells, slowest write 4.4 s |
| 08:50:26 | Connection refused at v922. Planned storage migration |
| 08:58 to 09:35 | 108 writes on the new pod, median 1.15 s; stopped by my limit on slow spells |
| 09:38 to 09:44 | 100 writes, median 1.16 s. Admin: memory rose about 450 MiB |
| 09:45:40 | The server ran out of heap and restarted, in the sixth write of the next run |

Nothing was lost or stored twice. After the restart the synthesis is at v1136, commit
`01a2a883-d074-723f-a48b-d4cddf82253f` (read by the lead), and `source/franz-clim2` is
still at v1435 with its gate `ready` (read by me at 09:48).

**Cause, found by the cluster admin:** SBCL heap exhaustion at 5,120 MiB, in

```
RECORD-ALIGNMENT -> COMMIT-TO-STATE -> BUILD-CLUSTER-STATE
  -> IMPORT-SNAPSHOTS -> LOAD-CLUSTER-SNAPSHOT
```

Each alignment builds the state of the cluster again and copies the four imported
catalogues to do so.

What I measured:

- Time per write was 0.30 s (median of 922) before the migration and 1.15 s (median of
  213) after it. It was a step at the first write on the new pod, and not growth.
- It did not depend on the number of facts around the two entities, on the size of the
  request, or on the pair of catalogues. This fits a fixed cost per write.
- In the run of 100 the four writes over 2 s came 21 to 24 writes apart. The admin found
  a checkpoint every 50 commits, which explains some of the slow writes, and the CPU
  throttled in about 41 % of periods.
- Reads stayed fast: 6 ms for a small `ask`, 0.25 to 0.35 s for `get_gaps`.

From reading the server's source (checkout `121bb78`; I do not know that the pod runs
it), for whoever changes it: after each alignment the rule `unaligned-homonyms` in
`src/synthesis/rules-synthesis.lisp` goes over every entity of all imported catalogues.
A state that keeps the imports while their versions do not change, or a request that
takes many alignments in one commit, would avoid most of the work. Neither was tried.

## Files

| File | Content |
| --- | --- |
| `Tools/parity/franz_exports.py` | Extracts the exports of Franz CLIM 2 |
| `Tools/parity/synthesis.py` | Compares the four catalogues symbol by symbol |
| `Tools/parity/divergences.py` | Writes the tables of divergences |
| `Tools/parity/load_synthesis.py`, `test_load_synthesis.py` | The loader and its test |
| `Documentation/Fork/parity/synthesis/divergences.md` | The tables, written by the tool |

From Franz and Genera sources these hold names and argument lists only. Outside the
repository, in `~/worktrees/.mcclim-cartulary/cart-franz/`: `plan.jsonl`, `resume.jsonl`,
`inputs.json` and the scratch scripts.

## Not done

- The remaining 6,952 steps, and the gate of the synthesis.
- A new catalogue of the fork at the present commit.
- No Lisp was built or loaded, and no test suite of the fork was run. No Lisp source of
  the fork was changed.
