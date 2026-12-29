# fix-sheets: sheet, port and event queue findings

Branch `w/fix-sheets`, based on `3d487809`, with master merged in `f6b71410`.
It covers the 27 known failures of `prop-sheets.md` and the queue findings 6 to 10 of `prop-input.md`.

- **Prop-sheets: 22 fixed, 4 not a defect, 1 changed later.** Prop-input: all 5 queue findings fixed.
- **The endless map and unmap loop is gone.** Its new replay counted 4,236 events
  before the fix and 2 after it.
- **On the merged tree, `scripts/test` and `scripts/gui-replay-all` exit 0 and
  `scripts/properties` exits 1.** Its one failure, `layout.frame.history`, also
  happens on master without this branch; see below.
- The five others describe what CLIM 2 on Genera does too. Their properties now
  test Genera's behaviour.
- In two of the fixes the fork deliberately differs from Genera; see below.

## Results

Every command ran through `agent-job --memory-max 4G -- nix develop -c`.

On the merged tree, at `b752db04`:

| Command | Result |
|---|---|
| `scripts/properties --seed 20261223` | **exit 1**, 885 checks passed, 1 failed |
| `scripts/test` | exit 0, 2,146 and 49 checks, 87 warnings (baseline 87) |
| `scripts/gui-replay-all` | exit 0, 10 of 10 runs |
| `scripts/properties --suite sheets --seed 20261223` | exit 0, 73 of 73 checks |
| `scripts/properties --suite input --seed 20261223` | exit 0, 40 of 40 checks |
| `scripts/properties --planted --suite sheets --seed 20261223` | exit 0, 11 of 11 caught |

Before the merge, not repeated after it:

| Command | Result |
|---|---|
| `scripts/properties --planted --suite input --seed 7` | exit 0, 8 of 8 caught |
| `scripts/properties --suite sheets`, seeds 1 to 5 | exit 0, 73 of 73 checks each |

### The failure in the layout suite

`scripts/properties --replay layout.frame.history:20261223:8:6` also exits 1 on an
unmodified copy of master at `a2c5eef7`, the commit that was merged, with the same
shrunk case and the same geometry. In a table, a leaf's preferred and largest
width change from 0 to 1. The cell in the second column then stays at x = 0, but a fresh layout of
the same tree puts it at x = 1. The property is not marked as a known failure. The
cause was not looked for: it is a layout matter, and those files belong to others.

### The state before each fix

The failing state before each fix is the known failure that `prop-sheets.md` and
`prop-input.md` recorded; the pins were not run again one by one before each fix.
Most fixes were tested together, not commit by commit.

## Deliberate differences

1. **Two results differ from Genera.** The specification wins here, by decision of
   the lead: Genera's results contradict each other or come from a stale cache.
   Both properties are back in the form that `prop-sheets.md` gave them.
   - `sheet-delta-transformation`. A leaf scaled by 2 lies in a sheet moved by
     (10, 0). Genera maps the leaf's point (1, 1) to (22, 2) with the delta
     transformation, but to (12, 2) with `map-sheet-position-to-parent` applied
     twice. The fork returns (12, 2) for both.
   - The device position of a sheet that gets another parent. On Genera the
     leaf's point (0, 0) was at (20, 0). It stayed there after the leaf left its
     parent, the parent moved to (50, 60) and the leaf came back, and also after
     the leaf went to a sheet at (7, 8). By the transformations it belongs at
     (50, 60) and (7, 8), and no layout had run. The fork derives the position from the new parent at once.
2. **Configuration events of top-level sheets are queued.** The specification,
   Franz and Genera handle them immediately. Here that would lay out the frame in
   the port's process while the frame's own process may be drawing. A comment at
   `dispatch-event` in `Silex/windowing/input.lisp` says so. Other mirrored sheets
   handle them immediately.

The corrections in `502e058c`, `1a5f9d6b` and `8c3e3d87` stay separate commits.

## Frames that are adopted again

The top-level sheet of a frame that is adopted again gets the queue of the old
sheet. It did not own that queue, so grafting it did not give the queue a port.
It now owns it. The queue is kept, not replaced, because an event loop may still
be reading it. `sheets.frames.life-cycle` used to avoid this case and now covers it.

`layout.state.adopt-twice`, a known failure of the layout suite, is about adopting
a frame without disowning it first. It is in the same file and was left alone.

## Findings of prop-sheets.md

| Property | Status | Authority | Commit |
|---|---|---|---|
| `sheets.frames.disable-settles` | fixed | Genera: settles enabled and exposed | `5539a4ff` |
| `sheets.frames.adopt-again` | fixed | none | `e589ec00` |
| `sheets.queues.listen` | fixed | spec, Franz, Genera | `0cc9be21` |
| `sheets.queues.read-after-degraft` | fixed | Genera returns `nil` | `d09f933d` |
| `sheets.queues.configuration` | fixed below the top level | spec, Franz, Genera | `d07bc346`, `1a5f9d6b`, `8c3e3d87` |
| `sheets.events.drag-outside` | fixed | all silent | `a74333b1` |
| `sheets.events.native-coordinates` | fixed | Franz | `6d990210` |
| `sheets.events.none-to-degrafted` | not a defect | Genera sends the exit event | `44058199` |
| `sheets.hygiene.pointer-sheet` | not a defect | Genera keeps the sheet | `44058199` |
| `sheets.hygiene.grabbed-sheet` | not a defect | Genera keeps the sheet | `44058199` |
| `sheets.hygiene.focus` | not a defect | Genera keeps the sheet and sends it keys | `44058199` |
| `sheets.hygiene.pressed-sheet` | fixed | Genera has no such role | `d6020cac` |
| `sheets.hygiene.top-level-focus` | fixed | Genera has no such role | `c9490306` |
| `sheets.genealogy.adopt-twice` | fixed | spec, Franz, Genera | `8d5c7a53` |
| `sheets.genealogy.disown-stranger` | fixed | spec; Genera has no `:errorp` | `06bb3111` |
| `sheets.genealogy.reorder-only-child` | fixed | spec, Franz, Genera | `4e3feb9d` |
| `sheets.genealogy.occluding-sheets` | fixed | spec, Franz; Genera has no method | `e45d3fda`, `1a5f9d6b` |
| `sheets.geometry.delta-transformation` | fixed | spec, against Genera | `1362a8ac` |
| `sheets.geometry.reparented-native-position` | fixed | spec, against Genera | `74358a1f` |
| `sheets.geometry.resize-ungrafted` | fixed | spec, Genera | `e401170e` |
| `sheets.mirrors.enable-ungrafted` | fixed | spec, Franz, Genera | `24efced7` |
| `sheets.mirrors.icon-ungrafted` | fixed | none; as for the name | `a3f6867b` |
| `sheets.mirrors.cursor-ungrafted` | changed later | none; as for the icon. Genera signals an error, see [the differences on purpose](../parity/synthesis/divergences.md#on-purpose) | `6466f0f46` |
| `sheets.mirrors.visibility` | fixed | spec, Franz | `1b6f84e4` |
| `sheets.mirrors.stacking-after-reorder` | fixed | spec, Franz | `a126a512` |
| `sheets.mirrors.stacking-after-grafting` | fixed | spec | `31afc371` |
| `sheets.mirrors.grafted-geometry` | fixed | none; Franz leaves it to layout | `edf87321` |

Only the top-level sheet of a Genera frame has a mirror, so Genera could not be
asked about mirrors inside other mirrors.

Every pin is kept. Where a finding is not a defect, the property now states what
Genera does and keeps its pinned descriptor. The operations of the model no
longer avoid the cases that were broken.

## Queue findings of prop-input.md

| Finding | Status | Commit |
|---|---|---|
| 6 `event-listen` signals | fixed | `0cc9be21` |
| 7 configuration events are dropped | fixed | `d07bc346`, `1a5f9d6b`, `8c3e3d87` |
| 8 `event-peek` with a type keeps the other events | fixed; Genera discards them | `6c713b51` |
| 9 a simple queue without a port cannot be read | fixed | `d09f933d` |
| 10 one overdue timer event per operation | fixed | `52fe420e` |

## The map and unmap loop

`Tests/gui/replays/frame-disable-enable` runs commands that call `disable-frame`
and `enable-frame` once and twice, waits two seconds and counts the events.

Before the fix, exit 125:

    1 disable and enable: 4236 map and unmap events
    Driver: Expected 2 map and unmap events, got 4236

After it, exit 0:

    1 disable and enable: 2 map and unmap events
    2 disable and enable: 4 map and unmap events


The top-level sheet now counts the changes the application made that no event has
confirmed. An event that confirms one is ignored. With none open, an event is a
change made by the window manager: it updates the sheet and sends nothing back.
A new property, `sheets.frames.window-manager-visibility`, covers that case.
Iconify events follow the same rule; no window manager was available to test them.

## Genera probes

One session of CLIM 72.0 on Genera 8.5, two batches, started and stopped by this
worker. The forms are in the appendix.

| Question | Result |
|---|---|
| Children after adopting `a`, `b`, `c` | `(:a :b :c)` |
| Adopt a child again | error, children unchanged |
| Disown a stranger | error, its parent unchanged |
| Reorder one child, or none | returns |
| `sheet-occluding-sheets` | no applicable method |
| Leaf scaled by 2 in a sheet moved by 10; leaf point (1, 1) mapped to the outer sheet by `sheet-delta-transformation` | (22, 2) |
| The same point through `map-sheet-position-to-parent` twice | (12, 2) |
| `resize-sheet` 20 by 30 on an ungrafted (3 4 13 14) | (3 4 23 34) |
| `resize-sheet` on a sheet scaled by 2: 20 by 30 ungrafted, 30 by 40 grafted | (0 0 20 30), (0 0 30 40) |
| Enable and disable an ungrafted mirrored sheet | works |
| Set the pointer cursor of an ungrafted sheet | no applicable method for port `nil` |
| `event-listen` on an empty and on a filled queue | false, true |
| `event-peek` for a repaint event behind a key event | the repaint event; the key event is gone |
| Dispatch a configuration event to a sheet that is not top-level | handled at once, not queued |
| Disable and enable a frame, once and twice, then wait 2 s | enabled, exposed |
| Roles of a sheet after it is disowned | still pointer sheet, focus and grabbing sheet |
| Read and listen on its queue | `nil`, `nil` |
| Key event after that | dispatched to the degrafted sheet |
| Pointer moves away after that | the degrafted sheet gets the exit event |
| Device position after moving the sheet to another parent | the old one |

So a pane that is taken out of its window stays the pointer sheet of the port until the next
pointer event, which sends it the exit event. This keeps the pane in memory until then, and is
not a leak to mend: without the slot the pane would miss its exit event.

## Affected callers

Found by searching the tree. No file outside the assigned set was edited.

| Change | Callers |
|---|---|
| `event-peek` with a type removes events | none pass a type; `encapsulate.lisp:145` forwards the call |
| Adopting an own child signals | none found that adopt twice; `concrete.lisp:1620` checks first |
| Disowning a stranger with `:errorp nil` does nothing | none pass it; `encapsulate.lisp` and `Libraries/Slim/slim.lisp:57` forward it |
| Disabling a sheet without a mirror hides mirrors inside it | `tab-layout.lisp`, `entity-enabledness-handling.lisp`; only if a pane inside has its own window |
| A new mirror gets its geometry at once | every backend: one more `set-mirror-geometry` call for each grafted mirror |
| `event-read` on a degrafted simple queue signals `sheet-is-not-grafted` when nothing can arrive | single-process mode only; it was a no-applicable-method error |
| `sheet-delta-transformation` composes in the other order | `ports.lisp:284`, `repaint.lisp:111,138`, `pointer-tracking.lisp:320`, `utilities.lisp:69`, `concrete.lisp:1391-1479`, `menu.lisp:304`, `composition.lisp:1510-1731`; the result is the same when all sheets are only moved |
| Adopting or disowning a sheet clears the cached geometry of its subtree | every caller; it is computed again when needed |

## Configuration events of inner windows

Handling these events showed that their handler was written for top-level sheets:
it took window coordinates for coordinates of the parent sheet, and the visible
part for the whole sheet. `sheets.events.distribution` caught both, and both
cases are pinned. The handler now applies the difference from the last known
geometry, so a series of outdated events cancels out. No backend here sends these
events for inner windows today: the CLX event mask leaves them out, and SDL2 has
no inner windows. Only the scripted port has exercised this code.

## Seen but not changed

- Genera appends an adopted child to `sheet-children`, as Franz does. McCLIM puts
  it in front. The properties follow McCLIM.
- `resize-sheet` on a *grafted* scaled sheet counts in device units here and in
  sheet units on Genera. `resize-sheet` of `clim-stream-pane`
  (`Toolkits/CLIM/panes/stream-panes.lisp`) counts in device units too, so both
  have to change together.
- `move-and-resize-sheet` moves the region to the origin; Genera keeps its corner.
- A blocking read of a *simple* queue returns `nil` with reason `:timeout` when a
  scheduled event becomes due before the timeout, or without one
  (`queue-read-or-wait`, by reading the code; not tested).
- `now` returns a `single-float`, as `prop-input.md` observed. Not changed.

## Not run

- SDL2, a real window manager and `--deep`.
- Anything with `e80724c6` (fix-input), which reached master after the merge here.
- The Genera probes were not repeated in a second boot.

## Appendix: probe forms

### Definitions, evaluated first

```lisp
(defmacro try (&body body)
  `(handler-case (list :ok (progn ,@body))
     (error (c) (list :error (type-of c) (remove #\newline (princ-to-string c))))))

(defclass probe-sheet (clim:sheet-transformation-mixin clim:standard-sheet-input-mixin
                       clim:basic-sheet)
  ((label :initarg :label :reader label)))
(defclass probe-multi (clim:sheet-multiple-child-mixin probe-sheet) ())
(defclass probe-single (clim:sheet-single-child-mixin probe-sheet) ())
(defclass probe-leaf (clim:sheet-leaf-mixin probe-sheet) ())
(defclass probe-mirrored (clim:mirrored-sheet-mixin clim:sheet-multiple-child-mixin probe-sheet) ())

(defun mk (class label &key (region '(0 0 10 10)) (tr clim:+identity-transformation+))
  (let ((sheet (make-instance class :label label)))
    (setf (clim:sheet-region sheet) (apply #'clim:make-bounding-rectangle region))
    (setf (clim:sheet-transformation sheet) tr)
    sheet))
(defun labels-of (sheets) (mapcar #'label sheets))
(defun edges (sheet) (multiple-value-list (clim:bounding-rectangle* (clim:sheet-region sheet))))
(defvar *handled* '())
(defmethod clim:handle-event ((sheet probe-sheet) event)
  (push (list (label sheet) (type-of event)) *handled*))
:defined
```

### Sheets without a graft

```lisp
(list
 :adopt-order
 (try (let ((p (mk 'probe-multi :p)))
        (dolist (l '(:a :b :c)) (clim:sheet-adopt-child p (mk 'probe-leaf l)))
        (labels-of (clim:sheet-children p))))
 :adopt-twice
 (let ((p (mk 'probe-multi :p)) (c (mk 'probe-leaf :c)))
   (clim:sheet-adopt-child p c)
   (list (try (clim:sheet-adopt-child p c) :returned) (labels-of (clim:sheet-children p))))
 :disown-stranger
 (let ((p (mk 'probe-multi :p)) (q (mk 'probe-multi :q)) (c (mk 'probe-leaf :c)))
   (clim:sheet-adopt-child q c)
   (list (try (clim:sheet-disown-child p c) :returned)
         (try (clim:sheet-disown-child p c :errorp nil) :returned)
         (labels-of (clim:sheet-children q)) (eq (clim:sheet-parent c) q)))
 :reorder-only-child
 (let ((p (mk 'probe-single :p)) (c (mk 'probe-leaf :c)))
   (clim:sheet-adopt-child p c)
   (list (try (clim:reorder-sheets p (list c)) :returned) (labels-of (clim:sheet-children p))))
 :reorder-none
 (let ((p (mk 'probe-single :p)))
   (try (clim:reorder-sheets p '()) :returned))
 :occluding
 (labels ((run (order dx-a dx-b)
            (let* ((p (mk 'probe-multi :p :region '(0 0 100 100)))
                   (a (mk 'probe-leaf :a :tr (clim:make-translation-transformation dx-a 0)))
                   (b (mk 'probe-leaf :b :tr (clim:make-translation-transformation dx-b 0))))
              (clim:sheet-adopt-child p a)
              (clim:sheet-adopt-child p b)
              (clim:reorder-sheets p (if (eq order :a-first) (list a b) (list b a)))
              (try (labels-of (clim:sheet-occluding-sheets p a))))))
   (list :apart (run :b-first 0 50) :overlapping (run :b-first 0 5)
         :underneath (run :a-first 0 5)))
 :delta
 (let ((root (mk 'probe-multi :root))
       (middle (mk 'probe-multi :middle :tr (clim:make-translation-transformation 10 0)))
       (leaf (mk 'probe-leaf :leaf :tr (clim:make-scaling-transformation 2 2))))
   (clim:sheet-adopt-child root middle)
   (clim:sheet-adopt-child middle leaf)
   (try (multiple-value-list
         (clim:transform-position (clim:sheet-delta-transformation leaf root) 1 1))))
 :resize-ungrafted
 (let ((s (mk 'probe-leaf :s :region '(3 4 13 14))))
   (list (try (clim:resize-sheet s 20 30) :returned) (edges s)))
 :resize-scaled
 (let ((s (mk 'probe-leaf :s :tr (clim:make-scaling-transformation 2 2))))
   (list (try (clim:resize-sheet s 20 30) :returned) (edges s)))
 :move-and-resize-ungrafted
 (let ((s (mk 'probe-leaf :s :region '(3 4 13 14))))
   (list (try (clim:move-and-resize-sheet s 5 6 20 30) :returned) (edges s)))
 :enable-ungrafted-mirrored
 (let ((s (mk 'probe-mirrored :s)))
   (list (clim:sheet-enabled-p s)
         (try (setf (clim:sheet-enabled-p s) t) (clim:sheet-enabled-p s))
         (try (setf (clim:sheet-enabled-p s) nil) (clim:sheet-enabled-p s))))
 :cursor-ungrafted
 (let ((s (mk 'probe-leaf :s)))
   (try (setf (clim:sheet-pointer-cursor s) :busy) (clim:sheet-pointer-cursor s)))
 :disable-then-viewable
 (let ((s (mk 'probe-leaf :s)))
   (try (clim:sheet-viewable-p s))))
```

### Queues

```lisp
(progn
 (setf *handled* '())
 (let* ((frame-graft (clim:find-graft))
        (graft-children (length (clim:sheet-children frame-graft))))
  (labels ((key (s) (make-instance 'clim:key-press-event :sheet s :key-name :a
                                   :character #\a :modifier-state 0))
           (timer (s) (make-instance 'clim:window-repaint-event :sheet s
                                     :region clim:+everywhere+ :mirrored-sheet s))
           (kinds (s) (loop for e = (clim:event-read-no-hang s) while e
                            collect (type-of e))))
    (list
     :graft-children graft-children
     :ungrafted-queue
     (let ((s (mk 'probe-leaf :s)))
       (list (try (not (null (clim:sheet-event-queue s))))
             (try (clim:event-listen s))
             (try (clim:event-read-no-hang s))))
     :queued
     (let ((s (mk 'probe-leaf :s)))
       (list (try (setf (clim:sheet-event-queue s) (clim-silica::make-queue)) :made)
             (try (clim:event-listen s))
             (try (clim:event-read-no-hang s))
             (try (clim:queue-event s (key s)) (clim:event-listen s))
             (try (clim:queue-event s (timer s)) :queued)
             (try (type-of (clim:event-peek s 'clim:window-repaint-event)))
             (try (kinds s))
             (try (clim:event-read-no-hang s))))
     :dispatch-configuration
     (let ((s (mk 'probe-leaf :s)))
       (setf (clim:sheet-event-queue s) (clim-silica::make-queue))
       (setf *handled* '())
       (list (try (clim:dispatch-event
                   s (make-instance 'clim:window-configuration-event :sheet s
                                    :region clim:+everywhere+ :mirrored-sheet s))
                  :dispatched)
             (copy-list *handled*)
             (try (kinds s))))))))
```

### With the frame of `Tools/genera-oracle/probes/frame-start.lisp`

```lisp
(let* ((frame *probe-frame*)
       (top (clim:frame-top-level-sheet frame))
       (canvas (clim:get-frame-pane frame 'canvas))
       (port (clim:port top))
       (pointer (clim:port-pointer port))
       (results '()))
  (labels ((mirror (sheet) (clim:sheet-direct-mirror sheet))
           (mirrored () (let ((n '())) (clim:map-over-sheets
                                         #'(lambda (s) (when (mirror s) (push (type-of s) n))) top) n))
           (exposed () (try (not (null (scl:send (mirror top) :exposed-p)))))
           (note (key value) (push key results) (push value results)))
    (note :mirrored (mirrored))
    (note :initial (list (clim:frame-state frame) (clim:sheet-enabled-p top) (exposed)))
    (note :disable (try (clim:disable-frame frame)
                        (list (clim:frame-state frame) (clim:sheet-enabled-p top) (exposed))))
    (note :enable (try (clim:enable-frame frame)
                       (list (clim:frame-state frame) (clim:sheet-enabled-p top) (exposed))))
    (sleep 2)
    (note :settled (list (clim:frame-state frame) (clim:sheet-enabled-p top) (exposed)))
    (note :twice (try (loop repeat 2 do (clim:disable-frame frame) (clim:enable-frame frame))
                      (sleep 2)
                      (list (clim:frame-state frame) (clim:sheet-enabled-p top) (exposed))))
    (let* ((parent (clim:sheet-parent canvas))
           (leaf (mk 'probe-leaf :leaf)))
      (note :parent (type-of parent))
      (setf (clim:sheet-region leaf) (clim:make-bounding-rectangle 0 0 5 5))
      (let ((host (mk 'probe-multi :host)))
        (note :graft-host (try (clim:sheet-adopt-child top host) :adopted))
        (clim:sheet-adopt-child host leaf)
        (note :leaf-port (eq (clim:port leaf) port))
        (setf (clim:pointer-sheet pointer) leaf)
        (setf (clim:port-keyboard-input-focus port) leaf)
        (setf (clim-silica:port-grabbing-sheet port) leaf)
        (note :device-before (try (multiple-value-list
                                   (clim:transform-position (clim:sheet-device-transformation leaf) 0 0))))
        (note :disown (try (clim:sheet-disown-child host leaf) :disowned))
        (note :kept (list :pointer (eq (clim:pointer-sheet pointer) leaf)
                          :focus (eq (clim:port-keyboard-input-focus port) leaf)
                          :grab (eq (clim-silica:port-grabbing-sheet port) leaf)
                          :port (null (clim:port leaf))))
        (setf (clim-silica:port-grabbing-sheet port) nil)
        (note :read-degrafted (try (clim:event-read-no-hang leaf)))
        (note :listen-degrafted (try (clim:event-listen leaf)))
        (let ((second (mk 'probe-multi :second :tr (clim:make-translation-transformation 30 40))))
          (clim:sheet-adopt-child host second)
          (clim:sheet-adopt-child second leaf)
          (note :device-after (try (multiple-value-list
                                    (clim:transform-position
                                     (clim:sheet-device-transformation leaf) 0 0)))))
        (note :cleanup (try (clim:sheet-disown-child top host) :disowned))))
    (nreverse results)))
```

### Same frame, second batch

```lisp
(defvar *dispatched* '())
(defvar *recording* nil)
(defmethod clim:dispatch-event :before ((sheet probe-sheet) event)
  (when *recording* (push (list (label sheet) (type-of event) (not (null (clim:port sheet)))) *dispatched*)))
(let* ((frame *probe-frame*)
       (top (clim:frame-top-level-sheet frame))
       (port (clim:port top))
       (pointer (clim:port-pointer port))
       (host (mk 'probe-multi :host :region '(0 0 300 150)))
       (results '()))
  (labels ((note (key value) (push key results) (push value results))
           (at (sheet x y) (multiple-value-list
                            (clim:transform-position (clim:sheet-device-transformation sheet) x y)))
           (recorded (function)
             (setf *dispatched* '() *recording* t)
             (let ((outcome (try (funcall function) :done)))
               (setf *recording* nil)
               (list outcome (reverse *dispatched*))))
           (event (class x y &rest args)
             (apply #'make-instance class :sheet top :pointer pointer :native-x x :native-y y
                    :x x :y y :modifier-state 0 args))
           (move (x y) (recorded #'(lambda () (clim:distribute-event port (event 'clim:pointer-motion-event x y)))))
           (key () (recorded #'(lambda ()
                                 (clim:distribute-event
                                  port (make-instance 'clim:key-press-event :sheet top :key-name :a
                                                      :character #\a :modifier-state 0))))))
    (setf (clim:sheet-enabled-p host) t)
    (clim:sheet-adopt-child top host)
    (clim:raise-sheet host)
    (note :host-first (eq host (first (clim:sheet-children top))))
    (let ((middle (mk 'probe-multi :middle :region '(0 0 100 100)
                      :tr (clim:make-translation-transformation 10 0)))
          (leaf (mk 'probe-leaf :leaf :region '(0 0 20 20)
                    :tr (clim:make-scaling-transformation 2 2))))
      (setf (clim:sheet-enabled-p middle) t (clim:sheet-enabled-p leaf) t)
      (clim:sheet-adopt-child host middle)
      (clim:sheet-adopt-child middle leaf)
      (note :map-twice (multiple-value-list
                        (multiple-value-call #'clim:map-sheet-position-to-parent middle
                          (clim:map-sheet-position-to-parent leaf 1 1))))
      (note :delta (multiple-value-list
                    (clim:transform-position (clim:sheet-delta-transformation leaf host) 1 1)))
      (note :device (list (at host 0 0) (at leaf 1 1)))
      (note :resize-grafted-scaled (progn (clim:resize-sheet leaf 30 40) (edges leaf)))
      (note :focus (try (setf (clim:port-keyboard-input-focus port) leaf) :set))
      (note :move-in (move 20 10))
      (note :key-grafted (key))
      (clim:sheet-disown-child middle leaf)
      (note :key-degrafted (key))
      (note :move-after-disown (move 22 12))
      (note :move-away (move 200 120))
      (setf (clim-silica:port-grabbing-sheet port) leaf)
      (note :grabbed-degrafted (move 24 12))
      (setf (clim-silica:port-grabbing-sheet port) nil)
      (setf (clim:sheet-transformation middle) (clim:make-translation-transformation 50 60))
      (clim:sheet-adopt-child middle leaf)
      (note :device-readopted (at leaf 0 0))
      (clim:sheet-disown-child middle leaf)
      (let ((other (mk 'probe-multi :other :tr (clim:make-translation-transformation 7 8))))
        (clim:sheet-adopt-child host other)
        (clim:sheet-adopt-child other leaf)
        (note :device-reparented (at leaf 0 0)))
      (note :cleanup (try (clim:sheet-disown-child top host) :disowned)))
    (nreverse results)))
```
