(cl:in-package #:clim-properties)

;;; Distribution. The server's events are processed one at a time and what each
;;; one delivers is compared with the model.

(defun sheets-pointer-position (world)
  (multiple-value-list (pointer-position (port-pointer (sheets-world-port world)))))

(defun sheets-event-position (event)
  (list (pointer-event-x event) (pointer-event-y event)))

(defun sheets-from-graft (node position)
  "POSITION, given in graft coordinates, in the coordinates of NODE."
  (multiple-value-bind (dx dy) (sheets-offset node)
    (list (- (first position) dx) (- (second position) dy))))

(defun sheets-graft-position (node event)
  "Where EVENT, whose sheet is NODE's, happened in graft coordinates. A sheet may
have moved since the server sent the event, so this is not always where the
pointer is."
  (multiple-value-bind (dx dy) (sheets-offset node)
    (list (+ (pointer-event-x event) dx) (+ (pointer-event-y event) dy))))

(defun sheets-check-boundary (world node event)
  "Enter and exit events keep a stack: a sheet is entered from its parent and
left before its parent."
  (let ((top (first (sheets-world-entered world))))
    (etypecase event
      (pointer-enter-event
       (holds (eq (or top (sheets-world-graft world)) (sheets-node-parent node))
              "~A entered from ~A" node top)
       (push node (sheets-world-entered world)))
      (pointer-exit-event
       (holds (eq node top) "~A left from ~A" node top)
       (pop (sheets-world-entered world))))))

(defun sheets-expected-targets (world event target)
  "The sheets that EVENT, which is not a boundary event, goes to."
  (let ((pressed (sheets-world-pressed world)))
    (if (and pressed (not (eq pressed target))
             (typep event '(or pointer-motion-event pointer-button-release-event)))
        (list pressed target)
        (list target))))

(defun sheets-same-elements-p (list other)
  (and (= (length list) (length other))
       (null (set-exclusive-or list other))))

(defun sheets-check-pointer-event (world event deliveries)
  (let* ((source (sheets-find-node world (event-sheet event)))
         (position (sheets-graft-position source event))
         (target (apply #'sheets-innermost source (sheets-event-position event)))
         (others '()))
    (unless (typep event 'pointer-boundary-event)
      (holds (equal position (sheets-pointer-position world))))
    (loop for (sheet delivered grafted) in deliveries
          for node = (sheets-find-node world sheet)
          do (holds grafted "~A got ~A" sheet delivered)
             (typecase delivered
               (climb:window-manager-focus-event
                (holds (typep event 'pointer-button-press-event))
                (holds (eq node target)))
               (t
                (holds (eq (event-sheet delivered) sheet))
                (holds (equal (sheets-event-position delivered)
                              (sheets-from-graft node position)))
                (if (typep delivered 'pointer-boundary-event)
                    (sheets-check-boundary world node delivered)
                    (push node others)))))
    (if (typep event 'pointer-boundary-event)
        (holds (null others))
        (holds (sheets-same-elements-p others (sheets-expected-targets world event target))))
    (holds (= (count 'climb:window-manager-focus-event deliveries
                     :key #'second :test (lambda (type event) (typep event type)))
              (if (typep event 'pointer-button-press-event) 1 0)))
    (let ((entered (if (typep event 'pointer-exit-event)
                       (sheets-path-below-graft (sheets-node-parent source))
                       (sheets-path-below-graft target))))
      (holds (equal (sheets-world-entered world) entered)))
    (typecase event
      (pointer-button-press-event
       (unless (sheets-world-pressed world)
         (setf (sheets-world-pressed world) target)))
      (pointer-button-release-event
       (setf (sheets-world-pressed world) nil)))
    (holds (eq (climi::port-pressed-sheet (sheets-world-port world))
               (and (sheets-world-pressed world)
                    (sheets-node-sheet (sheets-world-pressed world)))))))

(defun sheets-check-event (world event deliveries)
  (typecase event
    (pointer-event
     (sheets-check-pointer-event world event deliveries))
    (keyboard-event
     (let ((focus (sheets-world-focus world)))
       (holds (equal (mapcar #'first deliveries)
                     (list (if focus (sheets-node-sheet focus) (event-sheet event)))))
       (holds (eq (event-sheet (second (first deliveries)))
                  (first (first deliveries))))))
    (t
     (holds (equal (mapcar #'first deliveries) (list (event-sheet event)))))))

(defun sheets-process-events (world)
  "Process and check what the server has sent."
  (let* ((port (sheets-world-port world))
         (event nil))
    (setf (sheets-port-observer port) (lambda (next) (setf event next)))
    (loop while (sheets-port-pending port)
          do (setf event nil
                   *sheets-deliveries* '())
             (sheets-process-server-event port)
             (when event
               (sheets-check-event world event (reverse *sheets-deliveries*))))
    (setf (sheets-port-observer port) nil)))

;;; Input operations

(defun sheets-pointer-inside-p (port)
  (not (eq (sheets-port-pointer-window port) (sheets-port-root port))))

(defun sheets-window-under (port x y)
  (let ((window (sheets-window-at (sheets-port-root port) x y)))
    (unless (eq window (sheets-port-root port))
      window)))

(defmethod sheets-perform ((kind (eql :motion)) world &rest arguments)
  "While a button is down the pointer stays inside the windows: see
SHEETS.EVENTS.DRAG-OUTSIDE."
  (destructuring-bind (x y) arguments
    (let ((port (sheets-world-port world)))
      (when (or (null (sheets-port-button-window port)) (sheets-window-under port x y))
        (sheets-server-move-pointer port x y)))))

(defmethod sheets-perform ((kind (eql :motion-into)) world &rest arguments)
  (let* ((node (sheets-child-node world (first arguments)))
         (box (and node (sheets-live-p node) (sheets-visible-box node))))
    (when box
      (destructuring-bind (x y x2 y2) box
        (declare (ignore x2 y2))
        (sheets-perform :motion world (1+ x) (1+ y))))))

(defmethod sheets-perform ((kind (eql :press)) world &rest arguments)
  (declare (ignore arguments))
  (when (sheets-pointer-inside-p (sheets-world-port world))
    (sheets-server-press (sheets-world-port world) +pointer-left-button+)))

(defmethod sheets-perform ((kind (eql :release)) world &rest arguments)
  (declare (ignore arguments))
  (when (sheets-port-button-window (sheets-world-port world))
    (sheets-server-release (sheets-world-port world) +pointer-left-button+)))

(defmethod sheets-perform ((kind (eql :key)) world &rest arguments)
  (let ((node (sheets-child-node world (first arguments))))
    (when (and node (sheets-live-p node) (sheets-mirrored-p node))
      (sheets-send-server-event (sheets-world-port world) :key
                                (sheet-direct-mirror (sheets-node-sheet node))
                                :key :|a|))))

(defun sheets-focus-target (world node)
  "A top-level sheet passes the focus to the descendant that had it last."
  (or (and (eq (sheets-node-kind node) :top)
           (climi::focused-sheet (sheets-node-sheet node))
           (sheets-find-node world (climi::focused-sheet (sheets-node-sheet node))))
      node))

(defmethod sheets-perform ((kind (eql :focus)) world &rest arguments)
  (let ((node (sheets-child-node world (first arguments))))
    (when (and node (sheets-live-p node))
      (let ((target (sheets-focus-target world node))
            (port (sheets-world-port world)))
        (setf (port-keyboard-input-focus port) (sheets-node-sheet node)
              (sheets-world-focus world) target)
        (holds (eq (port-keyboard-input-focus port) (sheets-node-sheet target)))))))

(defun sheets-forget-focus (world)
  "Clear what a port remembers about the focus: see SHEETS.HYGIENE.FOCUS and
SHEETS.HYGIENE.TOP-LEVEL-FOCUS."
  (setf (climi::port-focused-sheet (sheets-world-port world)) nil
        (sheets-world-focus world) nil)
  (dolist (node (sheets-world-nodes world))
    (when (eq (sheets-node-kind node) :top)
      (setf (climi::focused-sheet (sheets-node-sheet node)) nil))))

(defun sheets-withdraw-input (world)
  "Release the button and move the pointer out of every window."
  (sheets-perform :release world)
  (sheets-process-events world)
  (sheets-server-move-pointer (sheets-world-port world) -1001 -1001)
  (sheets-process-events world))

(defproperty sheets.events.distribution
    ((operations (gen-sheets-session)))
    (:suite :mcclim.properties.sheets :cost :stateful)
  (with-sheets-world (world)
    (setf (sheets-port-echo-p (sheets-world-port world)) t)
    (sheets-standard-tree world)
    (sheets-process-events world)
    (dolist (operation operations)
      (case (first operation)
        ((:motion :motion-into :press :release :key :focus))
        ((:adopt :disown :disown-from-parent)
         (sheets-withdraw-input world)
         (sheets-forget-focus world))
        (t (sheets-perform :release world)
           (sheets-process-events world)))
      (sheets-perform-operation world operation)
      (sheets-process-events world)
      (when (> (length (sheets-world-entered world)) 2)
        (classify :deep-pointer))
      (when (sheets-world-pressed world)
        (classify :pressed)))))

(define-generator gen-sheets-positions ()
    (lambda (value) (every (lambda (position) (and (= (length position) 2)
                                                   (every #'integerp position)))
                           value))
  (list (tuple (gen-sheets-odd -5 40) (gen-sheets-odd -5 40)) :max-length 8))

(defproperty sheets.events.grab
    ((index (gen-integer-in 0 4)) (positions (gen-sheets-positions)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let* ((port (sheets-world-port world))
           (node (nth index (sheets-standard-tree world)))
           (sheet (sheets-node-sheet node))
           (window (sheet-mirror sheet))
           (pointer (port-pointer port)))
      (climi::with-pointer-grabbed (port sheet)
        (holds (eq (climi::port-grabbed-sheet port) sheet))
        (loop for (x y) in positions
              do (setf (sheets-pointer-x pointer) x
                       (sheets-pointer-y pointer) y
                       *sheets-deliveries* '())
                 (sheets-send-pointer-event port :motion window)
                 (sheets-pump-port port)
                 (holds (equal (mapcar #'first *sheets-deliveries*) (list sheet)))
                 (holds (equal (sheets-event-position (second (first *sheets-deliveries*)))
                               (sheets-from-graft node (list x y))))))
      (holds (null (climi::port-grabbed-sheet port))))))

(defproperty sheets.events.drag-outside
    ((positions (gen-sheets-positions)))
    (:suite :mcclim.properties.sheets
     :known-failure "dragging out of a window and back loses its enter event")
  (with-sheets-world (world)
    (let ((port (sheets-world-port world)))
      (sheets-standard-tree world)
      (sheets-server-move-pointer port 1 1)
      (sheets-server-press port +pointer-left-button+)
      (loop for (x y) in positions
            do (sheets-server-move-pointer port x y))
      (sheets-server-release port +pointer-left-button+)
      (sheets-server-move-pointer port -1001 -1001)
      (sheets-pump-port port)
      (let ((entered '()))
        (loop for (sheet event) in (reverse *sheets-deliveries*)
              do (typecase event
                   (pointer-enter-event
                    (holds (not (member sheet entered)) "~A entered twice" sheet)
                    (push sheet entered))
                   (pointer-exit-event
                    (holds (member sheet entered) "~A left but not entered" sheet)
                    (setf entered (remove sheet entered)))))
        (holds (null entered))))))

(defproperty sheets.events.native-coordinates
    ((from (gen-integer-in 0 4)) (to (gen-integer-in 0 4)))
    (:suite :mcclim.properties.sheets
     :known-failure "a replicated event keeps the native coordinates of another mirror")
  (with-sheets-world (world)
    (let ((port (sheets-world-port world))
          (nodes (sheets-standard-tree world)))
      (flet ((move-into (index)
               (destructuring-bind (x y x2 y2) (sheets-visible-box (nth index nodes))
                 (declare (ignore x2 y2))
                 (sheets-server-move-pointer port (1+ x) (1+ y)))))
        (move-into from)
        (sheets-server-press port +pointer-left-button+)
        (move-into to)
        (sheets-pump-port port)
        (loop for (sheet event) in *sheets-deliveries*
              when (typep event '(and pointer-event (not pointer-boundary-event)))
                do (holds (equal (sheets-event-position event)
                                 (multiple-value-list
                                  (untransform-position (sheet-native-transformation sheet)
                                                        (pointer-event-native-x event)
                                                        (pointer-event-native-y event))))
                          "~A at ~A" event sheet))))))

;;; What a port keeps after a sheet is degrafted

(defun sheets-call-with-degrafted (function depth prepare)
  "Call PREPARE on the port and a sheet that holds the pointer, degraft the
sheet or its ancestor DEPTH levels up, and call FUNCTION on the port."
  (with-sheets-world (world)
    (let* ((port (sheets-world-port world))
           (leaf (third (sheets-standard-tree world)))
           (victim (nth depth (sheets-path-below-graft leaf))))
      (setf (sheets-port-echo-p port) t)
      (sheets-perform :motion-into world 2)
      (sheets-pump-port port)
      (holds (eq (pointer-sheet (port-pointer port)) (sheets-node-sheet leaf)))
      (funcall prepare port (sheets-node-sheet leaf))
      (sheets-pump-port port)
      (sheets-disown (sheets-node-parent victim) victim)
      (sheets-pump-port port)
      (funcall function port world))))

(defun sheets-grafted-or-null-p (sheet)
  (or (null sheet) (sheet-grafted-p sheet)))

(defmacro define-sheets-hygiene-property (name known-failure (port sheet) prepare kept)
  `(defproperty ,name
       ((depth (gen-integer-in 0 2)))
       (:suite :mcclim.properties.sheets :known-failure ,known-failure)
     (sheets-call-with-degrafted
      (lambda (,port world)
        (declare (ignorable world))
        (holds (sheets-grafted-or-null-p ,kept)))
      depth
      (lambda (,port ,sheet)
        (declare (ignorable ,port ,sheet))
        ,prepare))))

(define-sheets-hygiene-property sheets.hygiene.pointer-sheet
    "the pointer keeps a degrafted sheet"
    (port sheet)
  nil
  (pointer-sheet (port-pointer port)))

(define-sheets-hygiene-property sheets.hygiene.pressed-sheet
    "the port keeps a degrafted pressed sheet"
    (port sheet)
  (sheets-server-press port +pointer-left-button+)
  (climi::port-pressed-sheet port))

(define-sheets-hygiene-property sheets.hygiene.grabbed-sheet
    "the port keeps a degrafted grabbing sheet"
    (port sheet)
  (climi::port-grab-pointer port (port-pointer port) sheet)
  (climi::port-grabbed-sheet port))

(define-sheets-hygiene-property sheets.hygiene.focus
    "the port keeps a degrafted keyboard focus"
    (port sheet)
  (setf (port-keyboard-input-focus port) sheet)
  (port-keyboard-input-focus port))

(defproperty sheets.hygiene.top-level-focus
    ((depth (gen-integer-in 0 1)))
    (:suite :mcclim.properties.sheets
     :known-failure "a top-level sheet passes the focus to a sheet it has disowned")
  (sheets-call-with-degrafted
   (lambda (port world)
     (setf (port-keyboard-input-focus port)
           (sheets-node-sheet (first (sheets-world-nodes world))))
     (holds (sheets-grafted-or-null-p (port-keyboard-input-focus port))))
   depth
   (lambda (port sheet) (setf (port-keyboard-input-focus port) sheet))))

(defproperty sheets.hygiene.cursors
    ((cursors (list (tuple (gen-integer-in 0 4) (gen-member :busy :button nil)) :max-length 6))
     (depth (gen-integer-in 0 2)))
    (:suite :mcclim.properties.sheets)
  (sheets-call-with-degrafted
   (lambda (port world)
     (declare (ignore world))
     (loop for sheet being the hash-keys of (climi::port-cursors port)
           do (holds (sheet-grafted-p sheet))))
   depth
   (lambda (port sheet)
     (loop for (index cursor) in cursors
           for path = (loop for step = sheet then (sheet-parent step)
                            until (climi::graftp step) collect step)
           do (setf (sheet-pointer-cursor (nth (mod index (length path)) path)) cursor)
              (sheets-server-move-pointer port 9 9)
              (sheets-pump-port port)))))

(defproperty sheets.events.none-to-degrafted
    ((depth (gen-integer-in 0 2)) (press (gen-boolean)))
    (:suite :mcclim.properties.sheets
     :known-failure "boundary events are dispatched to degrafted sheets")
  (sheets-call-with-degrafted
   (lambda (port world)
     (declare (ignore world))
     (setf *sheets-deliveries* '())
     (sheets-server-move-pointer port 41 1)
     (sheets-pump-port port)
     (loop for (sheet event grafted) in *sheets-deliveries*
           do (holds grafted "~A got ~A" sheet event)))
   depth
   (lambda (port sheet)
     (declare (ignore sheet))
     (when press
       (sheets-server-press port +pointer-left-button+)))))

;;; Queues

(defun sheets-read-with (operation sheet)
  (ecase operation
    (:read-no-hang (event-read-no-hang sheet))
    (:peek (event-peek sheet))
    (:peek-type (event-peek sheet 'pointer-motion-event))
    (:listen (climi::event-listen-or-wait sheet :timeout 0))))

(defproperty sheets.queues.read-while-grafted
    ((operation (gen-member :read-no-hang :peek :peek-type)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let* ((sheet (sheets-node-sheet (sheets-node-in world t :top)))
           (event (make-instance 'pointer-motion-event :sheet sheet :x 1 :y 1)))
      (holds (null (sheets-read-with operation sheet)))
      (queue-event sheet event)
      (holds (eq (sheets-read-with operation sheet) event)))))

(defproperty sheets.queues.read-after-degraft
    ((operation (gen-member :read-no-hang :peek :peek-type :listen)) (queued (gen-boolean)))
    (:suite :mcclim.properties.sheets
     :known-failure "reading the queue of a degrafted sheet signals")
  (with-sheets-world (world)
    (let* ((node (sheets-node-in world t :top))
           (sheet (sheets-node-sheet node))
           (event (make-instance 'pointer-motion-event :sheet sheet :x 1 :y 1)))
      (when queued
        (queue-event sheet event))
      (sheets-disown (sheets-world-graft world) node)
      (sheets-attempt '() (lambda ()
                            (let ((result (sheets-read-with operation sheet)))
                              (holds (eq (and result t) queued))))))))

(defproperty sheets.queues.listen
    ((queued (gen-boolean)))
    (:suite :mcclim.properties.sheets
     :known-failure "EVENT-LISTEN calls zero as a wait function")
  (with-sheets-world (world)
    (let ((sheet (sheets-node-sheet (sheets-node-in world t :top))))
      (when queued
        (queue-event sheet (make-instance 'pointer-motion-event :sheet sheet :x 1 :y 1)))
      (catch 'sheets-script-exhausted
        (holds (eq (and (event-listen sheet) t) queued))))))

(defproperty sheets.queues.configuration
    ((kind (gen-member :child :top)) (width (gen-sheets-even 1 25)))
    (:suite :mcclim.properties.sheets
     :known-failure "the queue drops configuration events of mirrored children")
  (with-sheets-world (world)
    (let* ((node (sheets-node-in world (if (eq kind :top) t (sheets-node-in world t :top)) kind))
           (sheet (sheets-node-sheet node)))
      (dispatch-event sheet (make-instance 'window-configuration-event
                                           :sheet sheet
                                           :region (make-bounding-rectangle 0 0 width 10)))
      (let ((event (event-read-no-hang sheet)))
        (when event
          (handle-event sheet event)))
      (holds (= (bounding-rectangle-width sheet) width)))))

;;; Consumers. All sheets share a queue, as the panes of a frame do. Structure
;;; and input change in any order, and events are read long after they arrive.

(define-generator gen-sheets-consumer-session () #'sheets-operations-p
  (list (frequency (2 (gen-sheets-structure-operation))
                   (2 (gen-sheets-input-operation))
                   (1 (tuple :pump))
                   (2 (tuple :read)))))

(defmethod sheets-perform ((kind (eql :pump)) world &rest arguments)
  (declare (ignore arguments))
  (sheets-pump-port (sheets-world-port world)))

(defun sheets-consume (event)
  (let ((sheet (event-sheet event)))
    (setf *sheets-handled* '())
    (cond ((sheet-grafted-p sheet)
           (with-output-buffered (sheet)
             (handle-event sheet event))
           (holds (equal *sheets-handled* (list (list sheet event)))))
          (t
           (classify :stale-event)
           (handle-event sheet event)
           (holds (null *sheets-handled*))))))

(defmethod sheets-perform ((kind (eql :read)) world &rest arguments)
  (declare (ignore arguments))
  (let ((event (climi::queue-read-no-hang (sheets-world-queue world))))
    (when event
      (sheets-consume event)
      event)))

(defproperty sheets.events.consumers
    ((operations (gen-sheets-consumer-session)))
    (:suite :mcclim.properties.sheets :cost :stateful)
  (with-sheets-world (world :shared-queue t)
    (setf (sheets-port-echo-p (sheets-world-port world)) t)
    (sheets-standard-tree world)
    (dolist (operation operations)
      (sheets-perform-operation world operation))
    (loop while (sheets-perform :read world))))
