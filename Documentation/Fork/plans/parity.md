# Parity plan: Phase 5 and the Genera oracle harness

Planner: `plan-parity`, 2026-12-23, on `0f81a3e6`. Covers `PLAN.md` Phase 5 and
the "Genera oracle harness" item of Phase 0.

Evidence labels used throughout:

- **[V]** verified by me in this session: I read the file or ran the command.
- **[D]** documented in the museum repo as a recorded run; I read the record or
  the prose but did not repeat the run.
- **[U]** unverified: an inference or a design choice nobody has exercised.

Nothing here was run on Genera and McCLIM was not loaded. Paths: `MUSEUM` is
`~/projects/lisp-machine-container-museum` (at `26e95f1`), `FRANZ` is
`~/projects/lisp-machine/evidence/clim/clim2` (at `6af41f1`).

## 0. Corrections to the task's premises

- `Documentation/Specification/clim-spec.lisp` is not a machine-readable symbol
  list. It is a 104-line Genera `defsystem` naming the TeX files plus a
  commented-out function that scraped `\def...` lines. **[V]** The machine-readable
  source is the TeX itself: every definition uses a macro from `spec-macros.tex`
  lines 90–139 (`\Defun {name} {arglist}`, `\Defgeneric`, `\Defclass`, ...).
- `PLAN.md` names `test/test-suite.lisp`; it exists (3,622 lines, 85
  `define-test` forms by line count). **[V]** The museum reports 73 `define-test`
  forms in the Genera copy, 69 active on Genera. **[D]** The two counts are of
  different files and are not reconciled. **[U]**
- The two spec copies differ. McCLIM's copy defines four names the Franz copy
  does not (`frame-manager-p`, `map-over-column-cells`, `presentation-view`,
  `standard-frame-manager`); the Franz copy has the typo `frame-mananger-p`.
  `diff -rq` reports most `.tex` files as differing. **[V]** The fork's copy is
  the working spec; a worker must diff the prose before trusting either. **[U]**
- Genera's CLIM implementation bodies are compiled `.vbin` only; the media has
  declarations, not source. **[D]** (`MUSEUM/docs/clim-2-on-genera.md` lines
  26–35.) The Franz tree carries a `genera/` port directory (`genera-port.lisp`,
  `genera-medium.lisp`, ...) and Symbolics copyright lines. **[V]** That it
  matches what CLIM 72 on Genera 8.5 runs is **[U]**; treat Franz source as a
  reading aid for Genera behaviour, never as proof of it.

### Corrections after the first catalogue and oracle runs (2026-12-23)

- The Franz copy of the spec TeX is the original text; the fork's copy carries
  later edits (51 recorded differences, see `reports/cart-spec.md`). Where they
  differ the Franz copy is the authority. This reverses the third bullet above.
- The 18 Silica names of section 2.2 lie in a `\comment{...}` block of
  `silica.tex` and are not in the published specification. Live Genera exports
  15 of them with no definition behind them. `gap-silica-input` and the Silica
  part of `gap-exports` are dropped unless the ledger finds another reason.
- The spec has 1,512 definition entries, not 1,496: `gap.py` misses 12
  `\Callback` and 4 `\Defdp` entries, and drops keywords that the
  `\DrawingOptions` family of macros expands to.
- `guix shell` does not work on this host; the oracle uses a private store
  (see `reports/genera-oracle.md`).

## 1. Genera oracle harness

### 1.1 What exists and is scriptable today

The museum already has a headless harness. Sources read:
`MUSEUM/docs/genera/genera-computer-use-harness.md` (whole file),
`MUSEUM/README.md` lines 399–470 and 536–600, `MUSEUM/scripts/genera-computer-use.sh`,
the argument parser and `WORLD_PROFILES` in `MUSEUM/scripts/genera-computer-use.py`
(lines 80–110, 2930–2970, 3600–3760), `MUSEUM/docs/genera/application-enablement-roadmap.md`
lines 14–60, `MUSEUM/docs/clim-2-on-genera.md` (whole file),
`MUSEUM/docs/clim-demonstrations-and-tutorial.md` (lines 32–104, 993–1040,
1135–1268), `MUSEUM/docs/genera/dynamic-windows-reimplementation-specification.md`
(outline, lines 1836–1858, 2576–2590, 2906–2968), the outline of
`MUSEUM/docs/dynamic-windows-and-presentation-based-interaction.md`, and one
ignored prior driver, `MUSEUM/build/genera-computer-use/dw-stock-driver/run.sh`.

- Entry point: `MUSEUM/scripts/genera-computer-use.sh SUBCOMMAND ...`. It runs
  `guix shell -m manifest.scm -- python3 scripts/genera-computer-use.py`. **[V]**
- Subcommands: `doctor`, `prepare-media`, `prepare-site`, `start`, `status`,
  `wait`, `key`, `type`, `mouse {move,click,down,up,drag}`, `screenshot`, `stop`.
  **[V]**
- `start` options: `--session NAME`, `--archive PATH`, `--fresh`,
  `--application-media`, `--world-profile {stock,clim,color,color-clim,who-calls}`,
  `--screen-depth {8,24}`, `--smtp-peer`. **[V]**
- The `clim` profile boots an increment with CLIM 72.0 and Genera CLIM 72.0
  resident; a three-form `define-application-frame` probe rendered a native
  frame (`media-audit-clim`, generations 3–4). **[D]**
- `--application-media` (after `prepare-media`) serves the release read-only at
  `DIS-EMB-HOST:/var/lib/symbolics/sys.sct/` and a writable directory at
  `DIS-EMB-HOST:/work/` over a private userspace NFSv2 peer. On the host that
  directory is `MUSEUM/build/genera-computer-use/<session>/application-media/work/`.
  **[V]** for the path (code line 2937 and an existing session directory);
  **[D]** for guest read and write (`roadmap-apps` generation 2 wrote and
  reopened `guest-test.txt`).
- `clim` profile and `--application-media` work together: `roadmap-clim-apps`
  `run.json` records `world_profile: clim`, `application_media_requested: true`,
  generation 8. **[V]** (record read.)
- `CLIM-Demo` loads from that media with `Load System CLIM-Demo` after the SYS
  translation below; `plot-demo`, `address-book`, `cad-demo`, `thinkadot` and
  `lisp-listener` ran through `make-application-frame` in a separate process;
  `graphics-editor` signalled an error; the general chooser stopped on NIL
  sheet-position coordinates; the Test Suite body needs a separate load. **[D]**
- Input is real XTEST to one selected X client (`--window-kind main` by
  default). `type --enter TEXT` types a line and presses Return. **[V]**
- `screenshot --label L` captures the exact 1,200 × 900 main client and writes
  a sidecar with window identity, action prefix, PNG hash and normalised pixel
  hash. **[D]**
- `stop` always ends in a forced kill after a confirmed shutdown stall and
  returns status 2. Nothing is saved; every boot starts from the same world.
  **[D]**
- Boot to marker-gated `running` took 3 seconds in the recorded validation run
  (`museum-final-current`). **[D]**
- A prior driver proves the loop "type one short form, sleep, screenshot,
  exchange files through `/work`": `dw-stock-driver/run.sh` and the Dynamic
  Windows ragged-border fixtures, which paused until the host acknowledged
  each stage through `/work`. **[V]** for the script text, **[D]** for the runs.

### 1.2 Exact boot sequence for the CLIM oracle

All commands run from `MUSEUM`, each through
`agent-job --memory-max 4G -- ...`, one session at a time. Session name
`mcclim-oracle`. The archive is `~/opengenera2.tar.bz2` (present, **[V]**).

```bash
./scripts/genera-computer-use.sh doctor --archive ~/opengenera2.tar.bz2
./scripts/genera-computer-use.sh prepare-media --session mcclim-oracle \
    --archive ~/opengenera2.tar.bz2            # once per session name
./scripts/genera-computer-use.sh start --session mcclim-oracle \
    --archive ~/opengenera2.tar.bz2 --application-media --world-profile clim
./scripts/genera-computer-use.sh wait --session mcclim-oracle --window-kind main
```

Then type these into the Listener with `type --enter`, one call each, and a
`wait --seconds 1` between them:

```lisp
(zl:login "LISP-MACHINE" :host "DIS-EMB-HOST" :load-init-file nil)
(setq tv:more-processing-global-enable nil)
(fs:set-logical-pathname-host "SYS" :physical-host "DIS-EMB-HOST" :rules nil :site-rules nil :translations (list (list "**;*.*.*" "DIS-EMB-HOST:/var/lib/symbolics/sys.sct/**/*.*")))
(load "DIS-EMB-HOST:/work/mcclim-oracle/bootstrap.lisp")
```

The first three forms are **[D]** (roadmap section 1 and `run.sh`). The `load`
pathname spelling is **[U]**; the docs give the directory, not a `load` call.
The combined order `prepare-media` then `start --world-profile clim` on one
session is **[U]** as a from-scratch sequence, though a session in that final
state exists.

Stop with `stop --session mcclim-oracle`; treat exit status 2 with
`forced_after_confirmed_shutdown_stall: true` as the normal result and any
other non-zero result as failure.

### 1.3 What must be built

Everything below is new, lives in the fork under `Tools/genera-oracle/`, and
never edits the museum repository. Session state stays where the museum harness
puts it, under its ignored `build/genera-computer-use/`.

1. `oracle.sh`: thin wrapper that fixes `MUSEUM`, archive and session, wraps
   each call in `agent-job`, and maps `stop` status 2 to success.
   Subcommands `up`, `down`, `eval FILE`, `shot LABEL`, `status`.
2. `bootstrap.lisp` (guest side, copied into `work/mcclim-oracle/` by `up`):
   defines package `ORACLE` with one entry point `(oracle:r N)`. It loads
   `/work/mcclim-oracle/req/N.lisp` inside `handler-case` with
   `*standard-output*` captured, and writes `/work/mcclim-oracle/res/N.sexp`
   holding `(:id N :status :ok|:error :values (...) :output "..."
   :condition-type ... :report "...")`, then an empty `res/N.done`. Values are
   written with `prin1` under `with-standard-io-syntax`; unreadable objects are
   replaced by their type name. **[U]**
3. `eval FILE`: copies `FILE` to `req/N.lisp`, types `(oracle:r N)` (letters,
   digits, colon and parentheses only, to avoid XTEST keymap trouble), polls
   for `res/N.done` with a timeout, prints `res/N.sexp`. On timeout it takes a
   screenshot, sends the `abort` key alias and reports failure.
4. Frame probes: a request starts a CLIM frame with
   `process:process-run-function` and explicit `:left :top :width :height`
   (the form in `clim-demonstrations-and-tutorial.md` lines 92–99, **[D]**),
   returns immediately, and a later request inspects or exits it. Geometry of
   output records and panes comes back as numbers in the result file.
5. `shot LABEL`: calls `screenshot`, then crops to the frame rectangle the
   guest reported. Crops stay in the museum's ignored tree; the fork stores only
   the path, PNG hash and the numeric result.
6. `symbols.lisp` request: dumps every external symbol of `CLIM`, `CLIM-SYS`,
   `CLIM-LISP` and `CLIM-SILICA` with `fboundp`, macro or generic or class
   status and argument list, for the mechanical pass. The Genera argument-list
   function to call is **[U]**.
7. A self-test script that boots, evaluates `(+ 40 2)`, checks
   `(clim:...)` package presence and `:clim-2` in `*features*`, runs the
   documented native-frame probe, captures it and stops.

Not needed for the first version: a guest polling loop (polling NFS from a
guest process is **[U]**), pointer-gesture replay inside CLIM frames, colour.

### 1.4 Risks

- `guix` is not on this account's `PATH`; only
  `/var/guix/profiles/per-user/root/current-guix/bin/guix` exists. `xdotool`
  and ImageMagick are also absent from `PATH` and come from the Guix manifest.
  **[V]** Whether this account can run `guix shell` is **[U]**. The prior
  driver used `/research/opengenera2.tar.bz2`, a path that does not exist on
  this host, so earlier runs were made inside some other container. **[V]**
  First action of the harness worker: run `doctor`; if it cannot, stop and
  report.
- The task forbids me to run Genera, so the whole of 1.2 as a sequence is
  untested here.
- Memory: the VLM's footprint under `agent-job --memory-max 4G` is **[U]**.
- XTEST typing of `"`, `#`, `|`, `*` and other shifted characters into the
  Listener is **[D]** for the forms above only. Keep typed text minimal and
  move everything else into files.
- An error outside `handler-case` puts the Listener in the debugger and stalls
  the protocol. Genera's debugger cannot draw inside a full-screen CLIM window.
  **[D]** Recovery by the `abort` alias is **[U]**.
- File syntax: the request files need a mode line selecting Common Lisp syntax
  and a package; the right attribute spelling for this world is **[U]**.
- The display is monochrome with Genera fonts. **[D]** Pixel equality with
  McCLIM is meaningless; compare returned values, record geometry in font-free
  units where possible, and keep screenshots as evidence for review.
- The runtime is CLIM 72 on Genera 8.5; the public manual describes CLIM 2.0
  with Genera 8.3. **[D]** Record version strings in every result.
- Licence: raw screenshots, logs and anything derived from licensed media stay
  out of the fork. Committing numeric and symbolic results of our own probe
  forms, and the external symbol name list, looks safe to me but is a decision
  for the user. **[U]**
- The harness holds a lifecycle lock per state root; two workers must not run
  sessions at once on this machine. Only the workers named in section 4 may
  boot Genera, serially.
- `stop` discards all guest state. Every run pays for login, translation and
  bootstrap; budget about a minute per cold run. **[U]**

## 2. First measured gap pass

Method: `gap.py`, a text-only script, reproduced in full in
`Documentation/Fork/reports/plan-parity.md`. It parses the spec TeX macros,
the `defpackage` export lists in `Silex/system/packages.lisp` and
`FRANZ/utils/packages.lisp`, and definition forms by regular expression in
both source trees (McCLIM without `Examples`, `Tests`, `Documentation`,
`Auxiliary`, `Applications`; Franz without `test`, `demo`, `specs`, `notes`).
All counts are **[V]** as script output. Their interpretation is **[U]** until
`parity-mech` repeats the pass with McCLIM loaded.

### 2.1 Spec inventory

- 1,496 definition entries in the fork's spec copy (1,492 in the Franz copy).
- By kind: 627 generic, 219 function, 92 macro, 50 predicate, 138 class,
  48 protocol class, 28 presentation type, 9 presentation type abbreviation,
  18 pane, 16 condition, 33 constant, 27 variable, 117 initarg, 39 option,
  19 method, 12 presentation method, 2 command table, 1 frame, 1 type.
- 1,203 distinct defined names once initargs, options and method entries are
  set aside. 948 distinct operators carry an argument list.

### 2.2 McCLIM against the spec

Exports in `Silex/system/packages.lisp`: `CLIM` 1,957, `CLIM-EXTENSIONS` 182,
`CLIM-BACKEND` 111, `CLIM-SYS` 47. `CLIM-LISP` is generated at load time and
was not measured.

Spec names not exported from their home package, nor from any of the four
packages above: **19**.

- Defined but not exported (1): `map-over-column-cells`
  (`Toolkits/CLIM/extended-output/protocol.lisp:285`).
- No export and no definition (18), all from `silica.tex` lines 1909–2106,
  sections "Providing a Display Medium Type", "Input Processing", "Input
  Contracts" and "Standard Polling Interfaces": `bursting-input-queuer`,
  `device-clipping-region`, `device-transformation`, `dispatch-crossing-event`,
  `dispatch-device-event`, `display-medium`, `distribute-device-event`,
  `enter-region`, `exit-region`, `invoking-input-contract`,
  `mute-input-contract`, `poll-pointer`, `queue-input`,
  `silica-clipping-region`, `silica-medium-transformation`,
  `standard-event-distributor`, `standard-input-contract`,
  `with-output-protection`. Franz exports all but three of these
  (`mute-input-contract`, `silica-clipping-region`,
  `silica-medium-transformation`), so most are a real Franz-and-spec surface
  McCLIM lacks. Whether Genera CLIM 72 has them is **[U]**.

Exported from `CLIM` but with no other occurrence anywhere in the scanned
tree: **4**: `command-table-complete-input`, `copy-textual-output-history`,
`decache-child-output-record`, `with-accept-help`.

`(setf ...)` forms in the spec with no definition site or accessor: **2**
beyond the Silica pair above: `(setf gadget-label-align-x)`,
`(setf gadget-label-align-y)`.

Exported with no plain `def...` form found: 78. Of these, 44 are protocol
predicates whose base class has a `define-protocol-class` form (the macro
generates the predicate, `Silex/utilities/utilities.lisp:735`); 30 occur
elsewhere in the tree and are presumably produced by other macros
(`draw-line*` and the other spread drawing functions, `formatting-table` and
its siblings, `vertically`, `horizontally`, the seven `*...-gestures*`
variables, `suggest`, `global-command-table`, `user-command-table`); 4 are the
unused exports above. "Presumably" is **[U]**.

Spec names whose definition carries a "not implemented" marker: **7**.

- `compose-in`: 18 methods, `Silex/drawing/design.lisp:622–713`.
- `compose-over`: 24 methods, `Silex/drawing/design.lisp:805–924`.
- `medium-copy-area`: `Silex/drawing/medium.lisp:276,281`.
- `queue-repaint`: `Silex/windowing/repaint.lisp:105`.
- `display-command-table-menu`: `Toolkits/CLIM/commands/processor.lisp:359`.
- `note-gadget-deactivated`: `Toolkits/CLIM/gadgets/mixins.lisp:85`.
- `accept`: one method, `Toolkits/CLIM/dialogs/dialog-views.lisp:249`.

The script found such markers in 18 top-level forms in total; `PLAN.md` counts
25 "not implemented" sites. The difference is not reconciled. **[U]**

Argument lists, 948 spec operators: 652 same shape, 8 McCLIM adds keywords
only, 81 macros not compared, 180 with no argument list found by the regular
expression (macro-generated or absent), 27 different. Of the 27, 13 differ only
because McCLIM writes `&rest args &key ...`. The other 14:

- Incompatible with the spec text (9): `make-lock` (takes no `name`);
  `read-bitmap-file` (spec `type pathname &key`, McCLIM
  `pathname &key format`); `make-pattern-from-bitmap-file` (no `:type`);
  `medium-draw-polygon*`, `medium-draw-rectangle*`, `medium-draw-rectangles*`,
  `medium-draw-ellipse*` (one more required argument than the spec text);
  `redisplay-output-record` (one optional where the spec has five);
  `augment-draw-set` (two required where the spec has six).
- Extensions or keyword absorption (5): `draw-arrow`, `draw-arrow*`
  (`:angle`, `:head-filled`), `format-graph-from-roots`
  (`:maximize-generations`), `accept-from-string` (gesture keywords),
  `format-items` (spec keywords taken through `&rest`).

For the four `medium-draw-*` functions Franz also differs from the spec text,
so the spec text is probably the outlier. **[U]**

Not measured at all: class precedence lists, the 117 initargs, the 39 pane and
frame options, presentation type parameters and options, the 19 method and 12
presentation method entries, gadget and pane class existence beyond the name.

### 2.3 Franz against the spec

Exports in `FRANZ/utils/packages.lisp`: `CLIM` 1,437, `CLIM-LISP` 1,008,
`CLIM-SILICA` 235, `CLIM-UTILS` 232, `CLIM-SYS` 32.

Spec names Franz does not export from the home package: **29**. Eleven are
exported from `CLIM-SILICA` or `CLIM-UTILS` instead (`bury-mirror`,
`raise-mirror`, `generic-list-pane`, `generic-option-pane`, `grid-pane`,
`make-medium`, `space-requirement+`, `space-requirement+*`,
`space-requirement-combine`, `space-requirement-components`,
`with-identity-transformation`). Absent from every Franz package: `bboard-pane`,
`contrasting-dash-pattern-limit`, `frame-manager-p`, `frame-parent`,
`invoke-updating-output`, `map-over-column-cells`, `medium-buffering-output-p`,
`medium-current-text-style`, `mute-input-contract`,
`pointer-click-and-hold-event`, `presentation-view`, `range-gadget-mixin`,
`sheet-with-medium-mixin`, `silica-clipping-region`,
`silica-medium-transformation`, `simple-completion-error`,
`slider-drag-callback`, `title-pane`.

Argument lists: 504 same shape, 15 keyword extensions, 89 macros not compared,
264 not found, 76 different (16 of them `&rest` only).

### 2.4 Franz extensions and McCLIM-only surface

- Franz `CLIM` exports that the spec does not define: 313.
- Of those, McCLIM exports 43 from `CLIM` and 22 from another of its packages;
  **248** are in none of McCLIM's four packages. The full list is in the
  report. Largest families: palettes and dynamic or layered colours, activities,
  kanji input servers, `window-*` CLIM 1 compatibility functions, progress
  notes, presentation histories, `frame-manager-*` hooks, coordinate
  conversion helpers, focus events. Some may live in McCLIM packages defined
  outside `packages.lisp` (for example the bezier extension). **[U]**
- McCLIM `CLIM` exports that the spec does not define: 804; 761 of those are
  in no Franz package either. This is the McCLIM-only tier.

### 2.5 Genera

No symbol-level data exists for Genera CLIM 72. The museum documents it at
facility, module and gesture grain only. **[D]** The symbol dump in 1.3 item 6
is the first Genera measurement.

## 3. Cartulary modelling plan

Checked with `list_clusters` and `cy export` on 2026-12-23. **[V]** Relevant
existing clusters:

- `source/clim-2` (source-catalog, ready): "CLIM II (McCLIM 1.0.0-koliada)",
  104 entities at concept grain (31 concept, 31 operation, 21 invariant,
  21 relation), with 825 package-symbol and 266 manual-section anchors.
  Imported by five other clusters. Leave it unchanged.
- `source/franz-clim2` (source-catalog, ready): pinned to `6af41f1a`, 707
  entities, mostly the 531-file inventory plus 56 operations and 44 invariants.
  No symbol layer.
- `lisp-machines-genera` (general): already holds `clim-72`, `clim-profile`,
  `inc-clim-world`, `clim-demo-72`, `clim-tutorial`, `run-clim-native-frame`,
  `genera-harness-launcher`, `clim-debugger-placement` and others.
- `lisp-machines-software`, `source/lisp-machine-museum`: dossier and document
  anchors.

Clusters to create (none created by this plan):

1. `source/clim-2-spec`, source-catalog, prefix `cspec`. Anchors: one per spec
   definition entry, key `<file>.tex:<line>`, plus one per chapter and section.
   That is the 1,496 entries of 2.1.
2. `source/genera-clim-72`, source-catalog, prefix `gclim`, imports
   `lisp-machines-genera`. Anchors: museum document sections, manual page
   references, and oracle result identifiers
   (`<session>/gen<N>/<request-id>`). Never stores licensed text.
3. `source/mcclim-fork`, source-catalog, prefix `mcf`, pinned to a fork commit.
   Anchors: `<path>:<line>` definition sites and `packages.lisp` export lines.
   This is a fourth catalogue beyond the three in `PLAN.md`; the ledger needs
   something concrete on the McCLIM side to align against.
4. `synth/clim-parity@rev1`, synthesis, prefix `par`, imports the three above
   and `source/franz-clim2`. Profile `historical-first` with source weights
   Genera 1.0, spec 0.9, Franz 0.6, McCLIM 0.3.

`source/franz-clim2` is extended in place with a symbol layer, not duplicated.

Entity types. Source catalogues only accept the meta kinds concept, relation,
invariant and operation, so the symbol kind is a facet:

- `api-operation` (operation), parent of `api-function`, `api-generic`,
  `api-macro`, `api-predicate`. Facets: `symbol-name`, `home-package`,
  `lambda-list` (string), `setf-p`, `definition-status`
  (`defined`, `exported-only`, `stub`, `absent`).
- `api-class` (concept), parent of `api-protocol-class`, `api-pane`,
  `api-gadget`, `api-condition`. Facets: `symbol-name`, `home-package`,
  `instantiable`.
- `api-presentation-type` (concept). Facets: `parameters`, `options`.
- `api-variable` (concept), parent of `api-constant`.
- `api-option` (concept) for initargs and pane or frame options.
- `spec-section` (concept) in the spec cluster; `source-module` in the others
  (reuse `franz-source-file` in the Franz cluster).
- `default-binding` (concept) in the Genera cluster: the 36 input-editor
  commands and the activation, completion and dialog gestures.
- `conformance-case` (concept) in Genera and Franz clusters: the 69 active
  Genera test commands, the Franz `define-test` and `define-frame-test` forms,
  each demo frame.
- `oracle-observation` (invariant) in the Genera cluster: one statement of
  observed behaviour with `form-sha256`, `result-sha256`, `session`,
  `clim-version`.

Relations (each a `:relation` entity with `relation-kind`, `forward-verb`,
`inverse-verb`):

- `documented-in` / `documents`: API entity to `spec-section`.
- `defined-in` / `defines`: API entity to source module or file.
- `exported-from` / `exports`: API entity to package (package as a concept).
- `subclass-of` / `superclass-of`; `specializes-on` / `specialized-by`;
  `accepts-option` / `option-of`.
- `exercised-by` / `exercises`: API entity to `conformance-case`.
- `observed-in` / `evidences`: API entity or binding to `oracle-observation`.

Gap ledger, in `synth/clim-parity@rev1`:

- One `record_alignment` per symbol pair across sources: `equivalent-role`
  when name and shape match, `partial-analog` when the argument list or
  behaviour differs, `false-friend` when the name matches and the meaning does
  not.
- One `gap` entity (meta kind general) per divergence. Facets: `gap-kind`
  (`missing-symbol`, `unexported`, `exported-undefined`, `stub`,
  `lambda-list`, `missing-option`, `class-structure`, `behaviour`,
  `franz-extension`, `mcclim-only`), `tier` (1 Genera or spec, 2 Franz,
  3 McCLIM-only), `status` (`open`, `implemented`, `divergent`,
  `out-of-scope`), `reason`, `evidence` (anchor or observation id), `commit`,
  `test`. Relations: `concerns` to the source entities, `blocked-by` to
  another gap.
- Final dispositions also go through `apply_derivation` so that
  `unaccounted-source-entity` gaps reach zero: `borrow` or `adapt` for
  implemented, `adapt` with rationale for deliberately divergent, `drop` with
  one of the four fixed reasons or `defer` with `until` for out of scope.
- M5 ("gap ledger fully dispositioned") is: no `gap` with `status` `open`, and
  `get_gaps` on the synthesis cluster returns no `unaccounted-source-entity`.

Slugs: lower-case symbol name; `(setf x)` becomes `setf.x`; characters outside
`[a-z0-9*+=!?_.-]` (for example `%`, `&`, `/`) are spelled out. Bulk loads use
`cy` with `import_cluster` JSONL or `mutate` in batches of at most 200 facts;
run `resolve_entity` before each create.

## 4. Wave-2 worker briefs

Every worker follows `Documentation/Fork/CONVENTIONS.md`, writes
`Documentation/Fork/reports/<name>.md`, and owns only what its brief lists.
New test or tool code gets its own `.asd` inside the worker's directory so
nobody edits `mcclim.asd`. Order is priority order. Workers 1–4 start at once;
the rest wait for what they name.

### Tier 1: Genera CLIM and the spec

**1. `genera-oracle`**
- Owns: `Tools/genera-oracle/**`.
- Task: build section 1.3 on top of the museum harness without editing the
  museum repository. Start with `doctor`; if Guix or the tools are unavailable,
  report and stop.
- Done: from a stopped state, one command boots the `clim` profile, evaluates
  `(+ 40 2)` and returns a result file containing 42; a second request returns
  the CLIM version and `:clim-2` feature; the native-frame probe from
  `clim-2-on-genera.md` lines 171–183 runs and a cropped capture exists with
  its hash; the external-symbol dump of 1.3 item 6 is produced; the whole
  self-test passes twice in a row from cold; `git status` in the museum
  repository shows no tracked change. The report lists every **[U]** item of
  sections 1.2–1.4 as confirmed or refuted.

**2. `parity-mech`**
- Owns: `Tools/parity/**`, `Documentation/Fork/parity/mechanical/**`.
- Task: commit `gap.py` from the planner's report, then redo section 2 with
  McCLIM loaded in SBCL (through `agent-job`, per the conventions): `fboundp`,
  real argument lists, class precedence lists, initargs, pane and frame
  options, presentation types with parameters and options, gadget and pane
  classes. Resolve the 180 "no argument list found" and the 78 "no definition
  form" cases. Keep the Franz side text-only. Emit one JSON ledger and one
  generated Markdown summary.
- Done: every one of the 1,496 spec entries has exactly one status against
  McCLIM and one against Franz, none `unknown`; the counts in section 2 are
  reproduced or each change is explained; the 25-versus-18 stub count is
  reconciled; rerunning the tool on the same commit gives a byte-identical
  ledger.

**3. `cart-spec`**
- Owns: Cartulary cluster `source/clim-2-spec`.
- Task: create and fill it per section 3 from the spec TeX. Diff the fork's
  and Franz's spec prose and record real differences as facts.
- Done: `check_catalog_gate` reports ready; entity count per kind equals 2.1;
  `get_frontier` is empty; report gives the Web UI link.

**4. `cart-mcclim`**
- Owns: Cartulary cluster `source/mcclim-fork`.
- Task: catalogue every export of `CLIM`, `CLIM-SYS`, `CLIM-EXTENSIONS` and
  `CLIM-BACKEND` with definition site and status. Text pass first; refresh
  from `parity-mech`'s ledger when it lands.
- Done: gate ready; 1,957 + 47 + 182 + 111 export facts present; each entity
  has `definition-status`.

**5. `cart-genera`** (after `genera-oracle`)
- Owns: Cartulary cluster `source/genera-clim-72`.
- Task: catalogue the six CLIM systems, module groups, the default binding
  inventory, the demo frames and 69 test commands from the museum docs, then
  the live external-symbol dump. Link to `lisp-machines-genera` entities by
  QID. No licensed prose.
- Done: gate ready; every binding in `clim-2-on-genera.md` lines 403–467
  present; symbol count equals the dump; each entity cites a document anchor
  or an oracle result id.

**6. `parity-behave`** (after `genera-oracle`)
- Owns: `Tests/parity/genera/**`.
- Task: write probe forms that run unchanged on Genera CLIM and on the fork
  and return comparable values. First batch, from the museum's deferred tests
  (`clim-2-on-genera.md` lines 598–612): region and transformation algebra,
  `present` then `accept` round trips for the standard types,
  `accept-from-string`, table and item-list cell geometry, graph layout node
  order, command-line parsing and unparsing, output-record bounding rectangles
  for the drawing functions, the 36 input-editor commands against a buffer.
  Run each on both sides and store expected values from Genera with the
  result id.
- Done: at least 200 probes; each has a Genera result, a fork result and a
  verdict; every disagreement is reported with both values; the fork side runs
  as a FiveAM suite that fails on disagreement unless the case is listed as a
  known gap; a planted wrong expected value makes it fail.

**7. `parity-demos`** (after `genera-oracle`; licence check first)
- Owns: `Tests/parity/demos/**`.
- Task: port the demonstrations that ran on Genera (`address-book`, `cad-demo`,
  `plot-demo`, `thinkadot`, `lisp-listener`, `puzzle`) from `FRANZ/demo/`,
  not from licensed Genera source, and drive each on the fork under Xvfb. The
  first step is to state whether the Franz licence notice allows this in an
  LGPL tree and how the notice is carried; if unclear, stop and report.
- Done: each ported frame starts, accepts a scripted command sequence and
  exits without an unhandled condition; each failure is reported, not patched;
  the same sequence is recorded against Genera where the museum has shown the
  frame to run.

**8. `gap-exports`** (after `parity-mech`)
- Owns: `Silex/system/packages.lisp`, `Tests/parity/exports/**`.
- Task: export `map-over-column-cells`; for the four exported-but-unused names
  and the 18 Silica names, apply the ledger's decision (implement elsewhere is
  not this worker's job: it adds or removes exports only).
- Done: a test asserts every spec name is exported from its home package or
  is listed with a ledger id; the test failed before the change.

### Tier 2: Franz

**9. `cart-franz`**
- Owns: the symbol layer of `source/franz-clim2` (new entities of type
  `api-*` and their facts only; existing entities untouched).
- Task: catalogue the exports of 2.3 with defining file, linked to existing
  `franz-source-file` entities.
- Done: 1,437 + 32 + 235 + 232 export facts; gate still ready; the 313
  extensions carry a `franz-extension` facet.

**10. `parity-franz-tests`** (licence check first, as worker 7)
- Owns: `Tests/parity/franz/**`.
- Task: port `FRANZ/test/test-suite.lisp` and the frame tests driven by
  `test-driver.lisp` (`define-frame-test`, `define-command-sequence`) to run on
  the fork under Xvfb.
- Done: every `define-test` form is ported, skipped with a reason, or marked
  Allegro-only; results table in the report; no test is edited to pass.

### Ledger and closure

**11. `cart-ledger`** (after workers 2–5 and 9)
- Owns: Cartulary cluster `synth/clim-parity@rev1`.
- Task: alignments and `gap` entities per section 3, seeded from the
  mechanical ledger, then from `parity-behave`, `parity-demos` and
  `parity-franz-tests` reports. Assign tiers.
- Done: every non-equal row of the mechanical ledger has a `gap`; every gap
  has tier and status; a saved query lists open gaps by tier; Web UI link in
  the report.

**12. Gap closers** (wave 3, one worker per file set, started from the ledger)

Seeded from section 2; each lands with a test that failed first and updates
its ledger entries through the lead, since `cart-ledger` owns the cluster.

- `gap-design`: `Silex/drawing/design.lisp` — the 42 `compose-in` and
  `compose-over` methods.
- `gap-medium`: `Silex/drawing/medium.lisp`, `Silex/drawing/pattern.lisp`,
  `Silex/drawing/protocol.lisp` — `medium-copy-area`, `read-bitmap-file`,
  `make-pattern-from-bitmap-file`, the `medium-draw-*` shapes.
- `gap-redisplay`: `Toolkits/CLIM/extended-output/protocol.lisp` and the
  incremental redisplay files — `redisplay-output-record`, `augment-draw-set`.
- `gap-gadgets`: `Toolkits/CLIM/gadgets/**` — `(setf gadget-label-align-x)`,
  `(setf gadget-label-align-y)`, `note-gadget-deactivated`.
- `gap-commands`: `Toolkits/CLIM/commands/**` —
  `display-command-table-menu`, `command-table-complete-input`.
- `gap-sys`: `Silex/system/dynamic-vars.lisp`,
  `Silex/system/multiprocessing.lisp` — `make-lock` name argument.
- `gap-silica-input`: new files only, for the 18 Silica names, and only if the
  ledger marks them in scope after the Genera symbol dump.

### Tier 3: McCLIM-only

**13. `mcclim-only-triage`** (after `cart-ledger`)
- Owns: `Documentation/Fork/parity/mcclim-only.md`.
- Task: classify the 761 McCLIM-only `CLIM` exports as keep, move to
  `CLIM-EXTENSIONS`, shim, or remove, with the conflicting historical name
  where one exists.
- Done: every one of the 761 has a class and a reason; nothing is changed in
  code.

## 5. Open decisions for the lead

- May numeric results and the external symbol-name list obtained from Genera
  be committed to the fork? (Section 1.4.)
- May Franz test and demo code be ported into the tree under its notice?
  (Workers 7 and 10.)
- Is a fourth source catalogue, `source/mcclim-fork`, acceptable, or should
  the existing `source/clim-2` be extended instead?
- How will workers get a working `guix`?
