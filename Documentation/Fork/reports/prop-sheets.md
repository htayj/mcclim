# prop-sheets: sheet and event model

Branch `w/prop-sheets`, brief 5.9 of `Documentation/Fork/plans/properties.md`.

- **The quick run passes.** The `sheets` suite has 39 properties: 12 hold and 27
  are pinned known failures. No product code was changed.
- **The pinned menu-crossing script does not fail** on this base, which already
  has the menu fix. With that fix undone by a planted defect it fails headless
  with the text of the original crash.
- **All 11 planted defects are caught**, including the five the brief names.
- **Most serious new finding**: hiding and showing a frame before its map events
  are read starts an endless loop that maps and unmaps the window. Confirmed on Xvfb.

## Results

Every command ran through `agent-job --memory-max 4G -- nix develop -c`.

| Command | Result |
|---|---|
| `scripts/properties --suite sheets --seed 20261223` | exit 0, 68 of 68 checks |
| `scripts/properties --seed 20261223` | exit 0, 252 of 252 checks |
| `scripts/properties --planted --suite sheets --seed 20261223` | exit 0, 11 of 11 caught |
| `scripts/properties --deep --suite sheets --seed 20261223` | exit 0, 68 of 68 checks, 52 s |

Quick run of the suite:

    PROPERTY-RUN seed=20261223 budget=quick sbcl=2.6.8
     Did 68 checks.
        Pass: 68 (100%)
        Skip: 0 ( 0%)
        Fail: 0 ( 0%)

Planted defects:

    PROPERTY-RUN seed=20261223 budget=quick sbcl=2.6.8
    PLANTED-CAUGHT sheets.degraft-stops-at-children by sheets.genealogy.model
    PLANTED-CAUGHT sheets.destroy-keeps-cursor by sheets.hygiene.cursors
    PLANTED-CAUGHT sheets.disabled-child-gets-events by sheets.events.distribution
    PLANTED-CAUGHT sheets.disown-keeps-parent by sheets.events.consumers
    PLANTED-CAUGHT sheets.enabling-is-silent by sheets.genealogy.model
    PLANTED-CAUGHT sheets.exits-outermost-first by sheets.events.distribution
    PLANTED-CAUGHT sheets.grab-ignores-coordinates by sheets.events.distribution
    PLANTED-CAUGHT sheets.raise-leaves-mirror by sheets.mirrors.stacking
    PLANTED-CAUGHT sheets.release-keeps-pressed-sheet by sheets.events.distribution
    PLANTED-CAUGHT sheets.stale-events-are-handled by sheets.events.consumers
    PLANTED-CAUGHT sheets.tracking-buffers-stale-sheet by sheets.tracking.menu-crossing
    PLANTED-SUMMARY defects=11 caught=11 survived=0

Two defects are planted beside the place the brief names. The disabled child gets
events through `compute-pointer-event-sheet`, which picks the target, not
`distribute-event`. The silent `(setf sheet-enabled-p)` runs normally and then
discards the probe's record of the notification.

Seeds 3 to 10 also catch all 11, run from a preloaded development image. An
earlier version of the generators missed `degraft-stops-at-children` with seed 3;
half of the `genealogy.model` trials now start from a populated tree. Before that
change, 40 quick seeds of the suite passed in one image.

Replay, with `--replay NAME:SEED:TRIAL:SIZE --defect DEFECT`:

| Replay | Defect | Exit | Shrunk descriptor |
|---|---|---|---|
| `sheets.genealogy.model:20261223:30:19` | `sheets.degraft-stops-at-children` | 1 | `t ((:disown 18 15 nil))`, same as the planted run |
| same | none | 0 | |
| `sheets.tracking.menu-crossing:20261223:16:11` | `sheets.tracking-buffers-stale-sheet` | 1 | `((:second nil) (:first-action nil))`, same as the planted run |

## Menu crossing

The script is pinned as `sheets.tracking.menu-crossing.pin-1`: First is open,
then the pointer visits its first item, Second, the item below Second, and First,
without waiting for the application.

| Code | Script | Result |
|---|---|---|
| unmodified | pinned | passes |
| `sheets.tracking-buffers-stale-sheet` | pinned | `Sheet #<MENU-UNMANAGED-TOP-LEVEL-SHEET-PANE ...> is not grafted.` |
| `sheets.tracking-buffers-stale-sheet` | same moves, paced | passes |

The planted defect makes `event-read` buffer output on the sheet of each event,
as the tracking loop did before `959c5ecd`.

The path is neither ordering A nor B as the plan words them. The event dequeued at the
failure is a `POINTER-ENTER-EVENT` for the old menu's
`MENU-UNMANAGED-TOP-LEVEL-SHEET-PANE`:

1. The server sends the enter event while the old menu is still on screen. The
   sheet is grafted when the event is queued.
2. The application handles an earlier event for the other heading, which disowns
   the old menu.
3. The application reads the enter event. Its sheet is no longer grafted.

### Xvfb run compared with the echo model

One run of the `menu-crossing` case on unmodified code, with `queue-append` and
`queue-read` traced from a scratch copy of the case, exited 0. The first event
read for a degrafted sheet:

    append e53 POINTER-ENTER-EVENT MENU-UNMANAGED-TOP-LEVEL-SHEET-PANE#9 grafted
    append e54 POINTER-ENTER-EVENT RAISED-PANE#10 grafted
    append e55 POINTER-ENTER-EVENT VMENU-PANE#11 grafted
    append e56 POINTER-ENTER-EVENT MENU-BUTTON-LEAF-PANE#12 grafted
    ...
    read e48 POINTER-ENTER-EVENT MENU-BUTTON-SUBMENU-PANE#13 grafted
    read e50 POINTER-EXIT-EVENT MENU-BUTTON-SUBMENU-PANE#13 grafted
    read e51 POINTER-EXIT-EVENT HMENU-PANE#7 grafted
    read e52 POINTER-EXIT-EVENT VRACK-PANE#2 grafted
    read e53 POINTER-ENTER-EVENT MENU-UNMANAGED-TOP-LEVEL-SHEET-PANE#9 DEGRAFTED

The headless run reads the same classes in the same order around the failure.
Differences:

- Xvfb sent several configuration events for each new window; the model sends one.
- On Xvfb the port's thread queued over 1,000 events before the first stale read.
  The model has one thread, and moves the pointer only when the script says so.
- Xvfb delivered 478 stale events in the run, and three events were already stale
  when queued. The headless script produces about ten, all queued while grafted.

The run was started with the arguments `1 0`, but the trace shows about 40 cycles,
the default. Why was not examined; `Tests/gui/replays/menu-crossing/runs` lists
`1 0` as a separate case, so it may not be testing one cycle.

## Known failures

Paths are in `Silex/windowing/` unless given. "Spec" is
`Documentation/Specification/silica.tex`. The Franz specs and source are under
`~/projects/lisp-machine/evidence/clim/clim2`. Live Genera was not consulted, and
`docs/clim-2-on-genera.md` says nothing at this level, so the Genera behavior is
unknown for every row. The shrunk descriptors are pinned in `regressions.lisp`.

### Genealogy and geometry

| Property | Failure | Suspected cause | What is required |
|---|---|---|---|
| `sheets.genealogy.adopt-twice` | A parent that adopts its own child again lists it twice | `sheets.lisp:498` signals only when the parent differs; `:598` pushes | Spec 200-204: signal `sheet-already-has-parent`. Franz does |
| `sheets.genealogy.disown-stranger` | With `:errorp nil`, disowning a sheet that is not a child detaches it from its real parent, or drops an only child | `sheets.lisp:97-108`, `506-510`, `574-578` | Spec 210-215 defines no change for this case. Franz always signals |
| `sheets.genealogy.reorder-only-child` | `reorder-sheets` signals on a single-child parent | `sheets.lisp:138` calls `(setf sheet-children)`, which `sheet-single-child-mixin` (`:559`) lacks | Spec 245-255: reorder. Franz works |
| `sheets.genealogy.occluding-sheets` | Siblings are compared without their transformations | `sheets.lisp:151` | Spec 277-283: siblings that occlude the child. Franz transforms both |
| `sheets.geometry.delta-transformation` | Wrong result when a parent's and child's transformations do not commute | `sheets.lisp:300`, `308` compose child after parent; `sheet-native-transformation` (`:398`) uses the other order | Spec 481-487 with the composition order in `transforms.tex` |
| `sheets.geometry.resize-ungrafted` | `resize-sheet` signals "is not grafted" | `sheets.lisp:215` uses the device transformation, which needs a medium | Spec 382-392: only sets the region |
| `sheets.geometry.reparented-native-position` | A moved subtree keeps the native transformation of its last parent | `sheets.lisp:84-95` do not invalidate the cache that `:379` fills | Spec 1849-1855: invalidate when the native transformation changes |

### Mirrors

| Property | Failure | Suspected cause | What is required |
|---|---|---|---|
| `sheets.mirrors.enable-ungrafted` | Enabling an ungrafted mirrored sheet signals | `sheets.lisp:715-719`, nil port | Spec 257-268: no graft needed. Franz checks for a mirror first |
| `sheets.mirrors.icon-ungrafted` | Same for `(setf sheet-icon)` | `sheets.lisp:725-726`; `:721` has the check | Not in the spec |
| `sheets.mirrors.cursor-ungrafted` | Same for `(setf sheet-pointer-cursor)` | `sheets.lisp:484-488` | Not in the spec |
| `sheets.mirrors.grafted-geometry` | A new mirror does not get its sheet's geometry until the sheet changes | `sheets.lisp:709-710` | Not stated. Franz leaves it to layout |
| `sheets.mirrors.visibility` | Disabling an unmirrored sheet leaves mirrors inside it mapped | `sheets.lisp:172-181` handles only the sheet itself | Spec 268: not visible unless all ancestors are enabled. Franz updates mirrored descendants |
| `sheets.mirrors.stacking-after-reorder` | `reorder-sheets` does not restack mirrors | `sheets.lisp:133-139` | Spec 245-251: front of the list is on top. Franz raises the mirrors |
| `sheets.mirrors.stacking-after-grafting` | Grafting a tree stacks sibling mirrors in reverse | `sheets.lisp:94`, front child realized first | Spec 238-241: the earlier child is on top |

### Events, queues and frames

| Property | Failure | Suspected cause | What is required |
|---|---|---|---|
| `sheets.events.drag-outside` | After dragging out of a window and back, the window gets no enter event | `ports.lisp:363-369`: the comment describes a check that the code does not make | Spec does not cover grabs |
| `sheets.events.native-coordinates` | An event copied to a sheet on another mirror keeps the first mirror's native x and y | `ports.lisp:262-266` sets only the sheet x and y | Not explicit. Franz converts them |
| `sheets.events.none-to-degrafted` | Exit events are dispatched to degrafted sheets | `ports.lisp:373-391` | Spec: a degrafted sheet cannot be visible. Franz `event.lisp:597` checks for a port |
| `sheets.hygiene.pointer-sheet`, `pressed-sheet`, `grabbed-sheet`, `focus` | The port keeps a degrafted sheet in each of these roles | `sheets.lisp:712-713` clears none of them | Not stated |
| `sheets.hygiene.top-level-focus` | A top-level sheet passes focus to a sheet it has disowned | `ports.lisp:147` | Not stated |
| `sheets.queues.listen` | `event-listen` signals: 0 is not a function | `queues.lisp:350` passes nil as timeout and 0 as wait function | Spec 678-681: true or false |
| `sheets.queues.read-after-degraft` | Reading a degrafted sheet's queue signals | `queues.lisp:152`, `171`, `181`; the port is nil | Spec 662-665: `event-read-no-hang` returns nil when empty |
| `sheets.queues.configuration` | Configuration events of mirrored sheets that are not top-level are dropped | `queues.lisp:239-246`, push inside the `when` | Spec 699-700: handled immediately. Franz does |
| `sheets.frames.disable-settles` | See below | `Toolkits/CLIM/panes/composition.lisp:265-269` | Not stated |
| `sheets.frames.adopt-again` | A disowned frame that is adopted again has a queue without a port | `Toolkits/CLIM/frames/frame-managers.lisp:146-156` keeps the old top-level sheet, whose queue `:168-181` reuses | Not stated |

`sheets.frames.disable-settles`: a map event enables the top-level sheet and an
unmap event disables it, and each of those changes maps or unmaps the window
again. If both events are queued at once they chase each other. On Xvfb, a
command that called `disable-frame` and then `enable-frame` was followed by 13,957
logged `queue-append` calls for map and unmap events in about six seconds, still
rising steadily when the probe ended.
Reading the queue between the two calls avoids it.

`sheets.frames.adopt-again` was seen in single-process mode only.

## Suspicions from section 4

| | Verdict |
|---|---|
| 1 `event-listen` | Confirmed |
| 2 exit events to degrafted sheets | Confirmed. No crash follows: `input.lisp:45-48` ignores them |
| 3 tracking loop on a stale sheet | Not present on this base; the loop checks `sheet-grafted-p`. The planted defect brings the failure back |
| 4 reading after degraft | Confirmed |
| 5 configuration events | Confirmed |
| 6 adopting twice | Confirmed |
| 7 disowning a stranger | Confirmed |
| 8 occluding sheets | Transformations confirmed. A child that is not in the list was not tested |
| 9 nil port | Confirmed for the cursor, enabled flag and icon |
| 10 `check-schedule` | Not reached; `prop-input` owns the queue model |

## Limits of the model

- X's grab and ungrab crossing events are not modelled.
- `reorder-sheets` is not tested with duplicates, since the spec does not define it.
- The 27 known failures are decided by their pins, so random trials do not explore
  them further. `--planted` skips them for the same reason.
- A new child goes to the front of `sheet-children`; Franz appends it. The spec
  does not say, so the model follows this code.

## Not run

- `scripts/test`, `scripts/gui-replay-all`, SDL2, live Genera.
- The Xvfb probes are not committed: the brief gives this worker no files under
  `Tests/gui/`.

Several early development jobs were killed by systemd-oomd while host swap was
full. The one checked had peaked at 73 MB. They were rerun at the same 4G limit.
