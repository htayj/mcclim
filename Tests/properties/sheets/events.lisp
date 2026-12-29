(cl:in-package #:clim-properties)

;;; Distribution. The server's events are processed one at a time and what each
;;; one delivers is compared with the model.

(defun sheets-pointer-position (world)
  (multiple-value-list
   (climb:pointer-screen-position (port-pointer (sheets-world-port world)))))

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
    (let ((alone (and (typep event 'pointer-button-event)
                      (zerop (logandc2 (pointer-button-state event)
                                       (pointer-event-button event))))))
      (typecase event
        (pointer-button-press-event
         (when (or alone (null (sheets-world-pressed world)))
           (setf (sheets-world-pressed world) target)))
        (pointer-button-release-event
         (when alone
           (setf (sheets-world-pressed world) nil)))))
    (holds (eq (climi::port-pressed-sheet (sheets-world-port world))
               (and (sheets-world-pressed world)
                    (sheets-node-sheet (sheets-world-pressed world)))))))

(defun sheets-window-node (node)
  (find :top (sheets-path node) :key #'sheets-node-kind))

(defun sheets-check-key (world event deliveries)
  "A key goes to the chosen sheet of the window that it was reported for."
  (let* ((source (sheets-find-node world (event-sheet event)))
         (window (sheets-window-node source))
         (focus (sheets-world-focus world))
         (keys (remove 'climb:window-manager-focus-event deliveries
                       :key #'second :test (lambda (type event) (typep event type)))))
    (when (and window (not (and focus (eq window (sheets-window-node focus)))))
      (setf focus (sheets-focus-target world window)
            (sheets-world-focus world) focus))
    (holds (equal (mapcar #'first keys) (list (sheets-node-sheet (or focus source)))))
    (loop for (sheet delivered) in deliveries
          do (holds (eq (event-sheet delivered) sheet))
             (unless (typep delivered 'keyboard-event)
               (holds (eq sheet (sheets-node-sheet window)))))))

(defun sheets-check-event (world event deliveries)
  (typecase event
    (pointer-event
     (sheets-check-pointer-event world event deliveries))
    (keyboard-event
     (sheets-check-key world event deliveries))
    (t
     (when (and (typep event 'climb:window-unmap-event)
                (sheets-world-pressed world)
                (member (sheets-find-node world (event-sheet event))
                        (sheets-path (sheets-world-pressed world))))
       (setf (sheets-world-pressed world) nil))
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
  "A top-level sheet passes the focus to the descendant that had it last, unless that
one has left."
  (let ((last (and (eq (sheets-node-kind node) :top)
                   (climi::focused-sheet (sheets-node-sheet node))
                   (sheets-find-node world (climi::focused-sheet (sheets-node-sheet node))))))
    (if (and last (member node (sheets-path last)))
        last
        node)))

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
        (climi::port-pending-window (sheets-world-port world)) nil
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
      (climi::with-pointer-grabbed (sheet)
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
    (:suite :mcclim.properties.sheets)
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

(defproperty sheets.events.pointer-position
    ((from (gen-integer-in 0 4)) (dx (gen-integer-in 0 3)) (dy (gen-integer-in 0 3)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let* ((port (sheets-world-port world))
           (pointer (port-pointer port))
           (nodes (sheets-standard-tree world)))
      (flet ((in-graft () (sheets-pointer-position world))
             (in-sheet () (multiple-value-list (pointer-position pointer))))
        (sheets-server-move-pointer port 500 400)
        (sheets-pump-port port)
        (holds (null (pointer-sheet pointer)))
        (holds (equalp (in-sheet) (list 500 400)))
        (destructuring-bind (x y x2 y2) (sheets-visible-box (nth from nodes))
          (declare (ignore x2 y2))
          (sheets-server-move-pointer port (1+ x) (1+ y)))
        (sheets-pump-port port)
        (let ((node (sheets-find-node world (pointer-sheet pointer))))
          (holds node)
          (holds (equalp (in-sheet) (sheets-from-graft node (in-graft))))
          (setf (pointer-position pointer) (values dx dy))
          (holds (equalp (sheets-from-graft node (in-graft)) (list dx dy)))
          (holds (equalp (in-sheet) (list dx dy))))))))

(defproperty sheets.events.native-coordinates
    ((from (gen-integer-in 0 4)) (to (gen-integer-in 0 4)))
    (:suite :mcclim.properties.sheets)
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

;;; The buttons that an event says were held

(define-generator gen-sheets-button-operations () #'sheets-operations-p
  (list (frequency (4 (tuple :motion (gen-sheets-odd -2 42) (gen-sheets-odd -2 22)))
                   (2 (tuple :press (gen-member +pointer-left-button+ +pointer-right-button+)))
                   (2 (tuple :release (gen-member +pointer-left-button+
                                                  +pointer-right-button+))))
        :max-length 10))

(defun sheets-perform-button-operation (port operation)
  (destructuring-bind (kind &rest arguments) operation
    (apply (ecase kind
             (:motion #'sheets-server-move-pointer)
             (:press #'sheets-server-press)
             (:release #'sheets-server-release))
           port arguments)))

(defun sheets-pointer-delivery (sheet event)
  (list (sheets-label sheet) (type-of event) (sheets-event-position event)
        (pointer-button-state event)
        (climi::event-matches-gesture-p
         event (list (list :pointer-motion +pointer-left-button+ 0)))))

(defun sheets-check-compressed-motions (world)
  "The motion that stays in the queue is the last one of its sheet, unchanged."
  (loop for event = (climi::queue-read-no-hang (sheets-world-queue world))
        while event
        when (typep event '(and pointer-motion-event (not pointer-boundary-event)))
          do (holds (eq event (second (find-if (lambda (delivery)
                                                 (and (eq (first delivery) (event-sheet event))
                                                      (eq (type-of (second delivery))
                                                          'pointer-motion-event)))
                                               *sheets-deliveries*))))))

(defun sheets-pointer-deliveries (operations at-once)
  "What OPERATIONS deliver, if the port reads them one at a time or all AT-ONCE.
Each event is described as soon as the port has read what was sent."
  (with-sheets-world (world :shared-queue t)
    (let ((port (sheets-world-port world))
          (described '()))
      (flet ((read-and-describe ()
               (let ((before *sheets-deliveries*))
                 (sheets-pump-port port)
                 (loop for (sheet event) in (reverse (ldiff *sheets-deliveries* before))
                       when (typep event 'pointer-event)
                         do (push (sheets-pointer-delivery sheet event) described)))))
        (sheets-standard-tree world)
        (read-and-describe)
        (dolist (operation operations)
          (sheets-perform-button-operation port operation)
          (unless at-once
            (read-and-describe)))
        (read-and-describe))
      (sheets-check-compressed-motions world)
      (reverse described))))

(defproperty sheets.events.button-state
    ((operations (gen-sheets-button-operations)))
    (:suite :mcclim.properties.sheets)
  (let ((deliveries (sheets-pointer-deliveries operations nil)))
    (when (some #'fifth deliveries)
      (classify :drag))
    (holds (equal (sheets-pointer-deliveries operations t) deliveries))))

;;; Each press gets its release

(define-generator gen-sheets-press-operations () #'sheets-operations-p
  (list (frequency (4 (tuple :motion (gen-integer-in -5 90) (gen-integer-in -5 45)))
                   (4 (tuple :press (gen-member +pointer-left-button+ +pointer-right-button+)))
                   (3 (tuple :release (gen-member +pointer-left-button+
                                                  +pointer-right-button+)))
                   (1 (tuple :lose-releases))
                   (2 (tuple :hide (gen-integer-in 0 1)))
                   (2 (tuple :show (gen-integer-in 0 1))))
        :max-length 16))

(defun sheets-two-windows (world)
  "Two windows beside each other, each with two panes, as lists of a window and its panes."
  (loop for dx in '(0 45)
        collect (let ((top (sheets-make-node world :top :dx dx)))
                  (sheets-adopt world (sheets-world-graft world) top)
                  (cons top (loop for y in '(0 20)
                                  collect (let ((pane (sheets-make-node world :leaf :dy y
                                                                        :region '(0 0 40 20))))
                                            (sheets-adopt world top pane)
                                            pane))))))

(defun sheets-server-map (port node mapped)
  "Another program shows or hides the window of NODE."
  (let ((window (sheet-direct-mirror (sheets-node-sheet node))))
    (unless (eq mapped (sheets-window-mapped window))
      (setf (sheets-window-mapped window) mapped)
      (when (and (not mapped) (eq window (sheets-port-button-window port)))
        (setf (sheets-port-button-window port) nil))
      (sheets-send-server-event port (if mapped :map :unmap) window)
      (sheets-update-pointer-window port))))

(defproperty sheets.events.press-gets-its-release
    ((operations (gen-sheets-press-operations)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let* ((port (sheets-world-port world))
           (windows (sheets-two-windows world))
           (pressed nil))
      (sheets-pump-port port)
      (loop for (kind argument y) in operations
            for held = (sheets-port-held-buttons port)
            for window = (sheets-event-window port)
            do (setf *sheets-deliveries* '())
               (ecase kind
                 (:motion (sheets-server-move-pointer port argument y))
                 (:press (unless (logtest argument held)
                           (sheets-server-press port argument)))
                 (:release (when (logtest argument held)
                             (sheets-server-release port argument)))
                 (:lose-releases
                  (setf (sheets-port-held-buttons port) climi::+pointer-no-button+
                        (sheets-port-button-window port) nil))
                 (:hide (sheets-server-map port (first (nth argument windows)) nil))
                 (:show (sheets-server-map port (first (nth argument windows)) t)))
               (sheets-pump-port port)
               (flet ((sheet-with (type)
                        (first (find-if (lambda (delivery) (typep (second delivery) type))
                                        *sheets-deliveries*)))
                      (got-it-p (sheet type)
                        (find-if (lambda (delivery)
                                   (and (eq sheet (first delivery))
                                        (typep (second delivery) type)))
                                 *sheets-deliveries*)))
                 (case kind
                   (:press
                    (when (and window (not (logtest argument held))
                               (or (null pressed) (zerop held)))
                      (setf pressed (sheet-with 'pointer-button-press-event))))
                   (:release
                    (when (and window (logtest argument held))
                      (when pressed
                        (classify :released)
                        (holds (got-it-p pressed 'pointer-button-release-event)
                               "~A gets no release" pressed))
                      (when (= argument held)
                        (setf pressed nil))))
                   (:lose-releases (classify :lost))
                   (:hide
                    (when (and pressed
                               (sheet-ancestor-p pressed (sheets-node-sheet
                                                          (first (nth argument windows)))))
                      (classify :hidden)
                      (setf pressed nil))))
                 (holds (eq pressed (climi::port-pressed-sheet port))))))))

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
  (or (null sheet) (sheets-below-a-graft-p sheet)))

(defmacro define-sheets-hygiene-property (name (port sheet) prepare law)
  "PREPARE gives SHEET a role in PORT. LAW must hold after SHEET is degrafted."
  `(defproperty ,name
       ((depth (gen-integer-in 0 2)))
       (:suite :mcclim.properties.sheets)
     (sheets-call-with-degrafted
      (lambda (,port world)
        (let ((,sheet (sheets-node-sheet (third (sheets-world-nodes world)))))
          (declare (ignorable ,sheet))
          (holds ,law)))
      depth
      (lambda (,port ,sheet)
        (declare (ignorable ,port ,sheet))
        ,prepare))))

(define-sheets-hygiene-property sheets.hygiene.pressed-sheet (port sheet)
  (sheets-server-press port +pointer-left-button+)
  (sheets-grafted-or-null-p (climi::port-pressed-sheet port)))

;;; In CLIM 2 on Genera a sheet keeps these roles after it is degrafted. Here the
;;; pointer sheet and the focus are given up when the window is closed.

(defun sheets-role-kept-p (holder sheet depth)
  (eq holder (if (= depth 2) nil sheet)))

(define-sheets-hygiene-property sheets.hygiene.pointer-sheet (port sheet)
  nil
  (sheets-role-kept-p (pointer-sheet (port-pointer port)) sheet depth))

(define-sheets-hygiene-property sheets.hygiene.grabbed-sheet (port sheet)
  (climi::port-grab-pointer port (port-pointer port) sheet)
  (eq (climi::port-grabbed-sheet port) sheet))

(define-sheets-hygiene-property sheets.hygiene.focus (port sheet)
  (setf (port-keyboard-input-focus port) sheet)
  (sheets-role-kept-p (port-keyboard-input-focus port) sheet depth))

(define-sheets-hygiene-property sheets.hygiene.focus-in-closed-window (port sheet)
  nil
  (progn
    (setf (port-keyboard-input-focus port) sheet)
    (sheets-role-kept-p (port-keyboard-input-focus port) sheet depth)))

(defproperty sheets.hygiene.top-level-focus
    ((depth (gen-integer-in 0 1)))
    (:suite :mcclim.properties.sheets)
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
           do (holds (sheets-below-a-graft-p sheet))))
   depth
   (lambda (port sheet)
     (loop for (index cursor) in cursors
           for path = (loop for step = sheet then (sheet-parent step)
                            until (climi::graftp step) collect step)
           do (setf (sheet-pointer-cursor (nth (mod index (length path)) path)) cursor)
              (sheets-server-move-pointer port 9 9)
              (sheets-pump-port port)))))

;;; CLIM 2 on Genera sends the exit event of a degrafted sheet when the pointer
;;; moves on. It has no pressed sheet.
(defproperty sheets.events.none-to-degrafted
    ((depth (gen-integer-in 0 2)) (press (gen-boolean)))
    (:suite :mcclim.properties.sheets)
  (sheets-call-with-degrafted
   (lambda (port world)
     (declare (ignore world))
     (setf *sheets-deliveries* '())
     (sheets-server-move-pointer port 41 1)
     (sheets-pump-port port)
     (loop for (sheet event grafted) in *sheets-deliveries*
           do (holds (or grafted (typep event 'pointer-exit-event))
                     "~A got ~A" sheet event)))
   depth
   (lambda (port sheet)
     (declare (ignore sheet))
     (when press
       (sheets-server-press port +pointer-left-button+)))))

;;; Another process disowns a sheet while this one reads the tree

(defvar *sheets-reads* nil
  "The number of times that the tree may be read, and what to do then.")

(defun sheets-count-read ()
  (when (and *sheets-reads* (minusp (decf (car *sheets-reads*))))
    (funcall (cdr (shiftf *sheets-reads* nil)))))

(defmethod sheet-parent :before ((sheet sheets-probe))
  (sheets-count-read))

(defmethod climi::sheet-child :before ((sheet sheets-single))
  (sheets-count-read))

(defmethod sheet-direct-mirror :before ((sheet sheets-probe))
  (sheets-count-read))

(defmethod port :before ((sheet sheets-probe))
  (sheets-count-read))

(defun sheets-disown-during (reads sheet function)
  "Call FUNCTION and disown SHEET after READS reads of the tree. Return true if
that many were made."
  (let* ((parent (sheet-parent sheet))
         (disowned nil)
         (*sheets-reads* (cons reads (lambda ()
                                       (setf disowned t)
                                       (sheet-disown-child parent sheet)))))
    (sheets-attempt '() function)
    (when disowned
      (classify :disowned)
      (holds (not (member sheet (sheet-children parent))))
      (holds (null (sheet-parent sheet))))
    disowned))

(defproperty sheets.events.disown-while-distributing
    ((reads (gen-integer-in 0 80)) (victim (gen-integer-in 0 2)) (enter (gen-boolean)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let* ((port (sheets-world-port world))
           (sheet (sheets-node-sheet (nth victim (sheets-standard-tree world)))))
      (flet ((move (inside)
               (sheets-server-move-pointer port (if inside 8 25) 8)
               (sheets-pump-port port)))
        (move (not enter))
        (sheets-disown-during reads sheet (lambda () (move enter)))
        (sheets-attempt '() (lambda () (move (not enter))))))))

(defvar *sheets-reader-port*)

(defgeneric sheets-read-tree (operation sheet top)
  (:method ((operation (eql :ancestor)) sheet top)
    (sheet-ancestor-p sheet top))
  (:method ((operation (eql :viewable)) sheet top)
    (sheet-viewable-p sheet))
  (:method ((operation (eql :siblings)) sheet top)
    (handler-case (sheet-siblings sheet)
      (climi::sheet-is-not-child ())))
  (:method ((operation (eql :children)) sheet top)
    (holds (notany #'null (sheet-children sheet))))
  (:method ((operation (eql :transformation)) sheet top)
    (climi::sheet-delta-transformation sheet nil)
    (handler-case (climi::sheet-delta-transformation sheet top)
      (climi::sheet-is-not-ancestor ())))
  (:method ((operation (eql :region)) sheet top)
    (climi::sheet-visible-region sheet))
  (:method ((operation (eql :raise)) sheet top)
    (raise-sheet sheet))
  (:method ((operation (eql :bury)) sheet top)
    (bury-sheet sheet))
  (:method ((operation (eql :reorder)) sheet top)
    (handler-case (reorder-sheets sheet (reverse (sheet-children sheet)))
      ((or climi::sheet-is-not-child climi::sheet-ordering-underspecified) ())))
  (:method ((operation (eql :disable)) sheet top)
    (setf (sheet-enabled-p sheet) nil)
    (setf (sheet-enabled-p sheet) t))
  (:method ((operation (eql :resize)) sheet top)
    (setf (sheet-region sheet) (make-rectangle* 0 0 7 7)))
  (:method ((operation (eql :move)) sheet top)
    (setf (sheet-transformation sheet) (make-translation-transformation 3 3)))
  (:method ((operation (eql :repaint)) sheet top)
    (repaint-sheet sheet +everywhere+))
  (:method ((operation (eql :dispatch-repaint)) sheet top)
    (dispatch-repaint sheet +everywhere+))
  (:method ((operation (eql :pointer)) sheet top)
    (let ((pointer (port-pointer *sheets-reader-port*)))
      (holds (sheetp (event-sheet (climi::synthesize-pointer-motion-event
                                   *sheets-reader-port* pointer sheet))))))
  (:method ((operation (eql :cursor)) sheet top)
    (let ((pointer (port-pointer *sheets-reader-port*)))
      (setf (climi::pointer-sheet pointer) sheet)
      (climi::port-refresh-current-pointer-cursor *sheets-reader-port* pointer))))

(defparameter *sheets-tree-readers*
  '(:ancestor :viewable :siblings :children :transformation :region :raise :bury
    :reorder :disable :resize :move :repaint :dispatch-repaint :pointer :cursor))

(defproperty sheets.events.disown-while-reading
    ((operation (apply #'gen-member *sheets-tree-readers*)) (reads (gen-integer-in 0 60))
     (reader (gen-integer-in 0 4)) (victim (gen-integer-in 0 4)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let* ((top (sheets-node-in world t :top :region (list 0 0 40 40)))
           (pane (sheets-node-in world top :multi :dx 4 :dy 4 :region (list 0 0 30 30)))
           (single (sheets-node-in world pane :single :dx 2 :dy 2
                                                      :region (list 0 0 10 10)))
           (leaf (sheets-node-in world single :leaf :region (list 0 0 10 10)))
           (child (sheets-node-in world pane :child :dx 14 :dy 14
                                                    :region (list 0 0 10 10)))
           (sheets (sheets-of (list top pane single leaf child)))
           (*sheets-reader-port* (sheets-world-port world)))
      (sheets-disown-during
       reads (nth victim sheets)
       (lambda ()
         (sheets-read-tree operation (nth reader sheets) (first sheets)))))))

(defclass sheets-damage-probe (sheets-leaf)
  ((damage :initform nil :accessor sheets-damage)))

(defmethod handle-repaint ((sheet sheets-damage-probe) region)
  (push region (sheets-damage sheet)))

(5am:def-test sheets.events.immediate-damage (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let* ((top (sheets-node-sheet (sheets-node-in world t :top)))
           (sheet (make-instance 'sheets-damage-probe
                                 :transformation (make-translation-transformation 3 4)))
           (damage (make-rectangle* 2 1 7 6)))
      (sheet-adopt-child top sheet)
      (let ((event (make-instance 'window-repaint-event :sheet sheet
                                  :region (make-rectangle* 5 5 10 10))))
        (5am:is (eq top (window-event-mirrored-sheet event)))
        (5am:is (region-equal damage (window-event-region event)))
        (setf (sheets-damage sheet) nil)
        (queue-repaint sheet (window-event-region event))
        (5am:is (= 1 (length (sheets-damage sheet))))
        (5am:is (region-equal damage (first (sheets-damage sheet))))))))

(5am:def-test sheets.events.sheet-to-pixmap (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let* ((sheet (sheets-node-sheet (sheets-node-in world t :top)))
           (original (sheet-medium sheet))
           (drawable nil)
           (pixmap (with-output-to-pixmap (medium sheet :width 7 :height 5)
                     (setf drawable (medium-drawable medium))
                     (draw-line* medium 0 0 6 4))))
      (unwind-protect
           (progn
             (5am:is (eq drawable pixmap))
             (5am:is (eq original (sheet-medium sheet)))
             (5am:is (>= (pixmap-width pixmap) 7))
             (5am:is (>= (pixmap-height pixmap) 5)))
        (deallocate-pixmap pixmap)))))

(defproperty sheets.media.point-arguments
    ((x (gen-integer-in 12 20)) (y (gen-integer-in 12 20)) (filled (gen-boolean)))
    (:suite :mcclim.properties.sheets :cost :heavy)
  (let ((points (with-raster-image (stream :width 48 :height 48)
                  (draw-oval stream (make-point x y) 10 5 :filled filled :ink +blue+)
                  (draw-arrow stream (make-point 4 38) (make-point 42 y) :from-head t :ink +red+)))
        (spread (with-raster-image (stream :width 48 :height 48)
                  (draw-oval* stream x y 10 5 :filled filled :ink +blue+)
                  (draw-arrow* stream 4 38 42 y :from-head t :ink +red+))))
    (holds (images-equal points spread))))

(defclass sheets-painter (sheets-multi) ())

(defmethod sheet-medium :before ((sheet sheets-painter))
  (sheets-count-read))

(defmethod handle-repaint ((sheet sheets-painter) region)
  (declare (ignore region))
  (draw-rectangle* sheet 0 0 5 5 :ink +blue+)
  (with-output-buffered (sheet)
    (draw-line* sheet 0 0 9 9)))

(defproperty sheets.events.disown-while-repainting
    ((reads (gen-integer-in 0 60)) (victim (gen-integer-in 0 2)) (whole (gen-boolean)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let* ((top (sheets-node-sheet (sheets-node-in world t :top :region (list 0 0 40 40))))
           (pane (make-instance 'sheets-painter :region (make-rectangle* 0 0 30 30)))
           (leaf (make-instance 'sheets-painter :region (make-rectangle* 0 0 10 10))))
      (sheet-adopt-child top pane)
      (sheet-adopt-child pane leaf)
      (loop while (event-read-no-hang top))
      (sheets-disown-during reads (nth victim (list top pane leaf))
                            (lambda ()
                              (climi::repaint-window
                               top (if whole +everywhere+ (make-rectangle* 1 1 20 20)))))
      (holds (loop for event = (event-read-no-hang top)
                   while event
                   never (typep event 'climi::lambda-event))
             "the repaint of a sheet that is gone is repeated"))))

(defclass sheets-careless-painter (sheets-multi)
  ((other :initarg :other :reader sheets-painter-other)))

(defmethod handle-repaint ((sheet sheets-careless-painter) region)
  (declare (ignore region))
  (draw-line* (sheets-painter-other sheet) 0 0 9 9))

(defproperty sheets.events.repaint-reports-other-sheets
    ((nested (gen-boolean)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let* ((top (sheets-node-sheet (sheets-node-in world t :top :region (list 0 0 40 40))))
           (pane (make-instance 'sheets-multi :region (make-rectangle* 0 0 30 30)))
           (other (make-instance 'sheets-multi :region (make-rectangle* 0 0 30 30)))
           (painter (make-instance 'sheets-careless-painter
                                   :other other :region (make-rectangle* 0 0 10 10))))
      (sheet-adopt-child top pane)
      (sheet-adopt-child (if nested pane top) painter)
      (sheets-attempt '(climi::sheet-is-not-grafted)
                      (lambda () (repaint-sheet top +everywhere+))))))

(defclass sheets-stream (clim-stream-pane) ())
(defclass sheets-editor (climi::text-editing-gadget) ())

(macrolet ((count-reads (&rest classes)
             `(progn
                ,@(loop for class in classes
                        append (loop for function in '(sheet-parent port sheet-medium)
                                     collect `(defmethod ,function :before ((sheet ,class))
                                                (sheets-count-read)))))))
  (count-reads sheets-stream sheets-editor))

(defproperty sheets.events.disown-while-focusing
    ((kind (gen-member :stream :gadget :editing-stream)) (reads (gen-integer-in 0 90)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let* ((port (sheets-world-port world))
           (top (sheets-node-sheet (sheets-node-in world t :top :region (list 0 0 400 400))))
           (sheet (make-instance (if (eq kind :gadget) 'sheets-editor 'sheets-stream)
                                 :region (make-rectangle* 0 0 100 100))))
      (sheet-adopt-child top sheet)
      (if (eq kind :editing-stream)
          (let ((editing-stream (make-instance 'climi::standard-input-editing-stream
                                               :stream sheet)))
            (setf (port-keyboard-input-focus port) sheet)
            (sheets-disown-during reads sheet
                                  (lambda ()
                                    (climi::update-sheet-ime-position editing-stream))))
          (sheets-disown-during reads sheet
                                (lambda ()
                                  (setf (port-keyboard-input-focus port) sheet)))))))

;;; Queues

(defclass sheets-delegate (delegate-sheet-input-mixin basic-sheet) ())
(defclass sheets-mute (sheet-mute-input-mixin basic-sheet) ())
(defclass sheets-immediate (immediate-sheet-input-mixin sheet-parent-mixin
                            sheet-translation-mixin basic-sheet) ())

(defmethod handle-event :before ((sheet sheets-immediate) (event timer-event))
  (push (list sheet event) *sheets-handled*))

(5am:def-test sheets.events.mute (:suite :mcclim.properties.sheets)
  (let* ((sheet (make-instance 'sheets-mute))
         (event (make-instance 'timer-event :sheet sheet)))
    (5am:signals climi::sheet-is-mute-for-input (dispatch-event sheet event))
    (5am:signals climi::sheet-is-mute-for-input (handle-event sheet event))
    (5am:signals climi::sheet-is-mute-for-input (queue-event sheet event))
    (5am:signals climi::sheet-is-mute-for-input (schedule-event sheet event 0))
    (5am:signals climi::sheet-is-mute-for-input (event-unread sheet event))
    (5am:signals climi::sheet-is-mute-for-input (event-read sheet))
    (5am:signals climi::sheet-is-mute-for-input (event-read-no-hang sheet))
    (5am:signals climi::sheet-is-mute-for-input (event-listen sheet))
    (5am:signals climi::sheet-is-mute-for-input (event-peek sheet))
    (5am:signals climi::sheet-is-mute-for-input (event-read-with-timeout sheet :timeout 0))
    (5am:signals climi::sheet-is-mute-for-input (event-listen-or-wait sheet :timeout 0))))

(5am:def-test sheets.events.change-delegate (:suite :mcclim.properties.sheets)
  (let* ((*sheets-handled* nil)
         (receiver (make-instance 'sheets-immediate))
         (sheet (make-instance 'sheets-delegate :delegate receiver))
         (event (make-instance 'timer-event :sheet sheet)))
    (dispatch-event sheet event)
    (5am:is (equal *sheets-handled* (list (list receiver event))))
    (setf (delegate-sheet-delegate sheet) nil)
    (dispatch-event sheet event)
    (5am:is (equal *sheets-handled* (list (list receiver event))))))

(5am:def-test sheets.events.immediate-queue (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let* ((top (sheets-node-sheet (sheets-node-in world t :top)))
           (sheet (make-instance 'sheets-immediate))
           (event (make-instance 'timer-event :sheet sheet))
           (queue (sheet-event-queue sheet)))
      (5am:is (null (climi::queue-port queue)))
      (sheet-adopt-child top sheet)
      (5am:is (eq (sheets-world-port world) (climi::queue-port queue)))
      (dispatch-event sheet event)
      (5am:is (equal *sheets-handled* (list (list sheet event))))
      (5am:is (null (climi::queue-read-no-hang queue)))
      (sheet-disown-child top sheet)
      (5am:is (eq queue (sheet-event-queue sheet)))
      (5am:is (null (climi::queue-port queue))))))

(defclass sheets-immediate-pane (immediate-sheet-input-mixin mirrored-sheet-mixin basic-pane) ())

(define-application-frame sheets-immediate-frame () ()
  (:panes (body (make-pane 'sheets-immediate-pane :width 40 :height 40)))
  (:layouts (default body)))

(5am:def-test sheets.events.shared-immediate-queue (:suite :mcclim.properties.sheets)
  (with-sheets-port (port)
    (let* ((manager (find-frame-manager :port port))
           (frame (make-application-frame 'sheets-immediate-frame :frame-manager manager)))
      (unwind-protect
           (let* ((top (frame-top-level-sheet frame))
                  (pane (find-pane-named frame 'body))
                  (queue (sheet-event-queue top)))
             (5am:is (not (null (sheet-direct-mirror pane))))
             (5am:is (eq queue (sheet-event-queue pane)))
             (5am:is (eq port (climi::queue-port queue)))
             (sheet-disown-child (sheet-parent pane) pane)
             (5am:is (eq port (climi::queue-port queue)))
             (disown-frame manager frame)
             (5am:is (null (climi::queue-port queue))))
        (destroy-frame frame)))))

(defproperty sheets.events.delegated-timers
    ((depth (gen-integer-in 0 3)) (pulses (gen-integer-in 1 4)) (concurrent (gen-boolean)))
    (:suite :mcclim.properties.sheets)
  (let* ((clim-sys:*multiprocessing-p* concurrent)
         (*sheets-deliveries* nil) (*sheets-handled* nil)
         (receiver (make-instance 'sheets-leaf))
         (client receiver))
    (loop repeat depth do (setf client (make-instance 'sheets-delegate :delegate client)))
    (let ((timer (schedule-timer-event client :once 0)))
      (holds (eq (event-sheet timer) client))
      (holds (eq (timer-event-qualifier timer) :once))
      (holds (event-listen-or-wait client :timeout 0))
      (holds (eq (event-read-with-timeout client :timeout 0) timer))
      (dispatch-event client timer)
      (holds (eq (event-peek client 'timer-event) timer))
      (holds (eq (event-read client) timer))
      (queue-event client timer)
      (holds (eq (event-read-no-hang receiver) timer))
      (event-unread client timer)
      (holds (event-listen client))
      (holds (eq (event-read-no-hang client) timer)))
    (let ((pulse (schedule-pulse-event client :tick 0)))
      (holds (eq (timer-event-qualifier pulse) :tick))
      (loop repeat pulses do
        (holds (eq (event-read-no-hang client) pulse))
        (holds (not (event-listen receiver)))
        (handle-event client pulse))
      (holds (eq (event-read-no-hang client) pulse))
      (delete-pulse-event pulse)
      (handle-event client pulse)
      (holds (not (event-listen receiver)))
      (holds (equal *sheets-handled* (make-list (1+ pulses) :initial-element (list receiver pulse)))))))

(defproperty sheets.queues.timer-deadline
    ((concurrent (gen-boolean)) (listen (gen-boolean))
     (first (gen-member :timer :timeout :tie :wait-function :empty)))
    (:suite :mcclim.properties.sheets)
  (let* ((clim-sys:*multiprocessing-p* concurrent)
         (sheet (make-instance 'sheets-leaf))
         (queue (sheet-event-queue sheet))
         (timer (unless (eq first :empty)
                  (schedule-timer-event sheet :due (if (eq first :tie) 0 60))))
         (timeout (if (eq first :timer) 120 0))
         (waits 0))
    (flet ((wait-function ()
             (incf waits)
             ;; Move the alarm to the present after the initial queue poll.
             (when (and (eq first :timer) (climi::event-schedule-time queue))
               (setf (climi::event-schedule-time queue) 0))
             (eq first :wait-function)))
      (multiple-value-bind (result reason)
          (funcall (if listen #'event-listen-or-wait #'event-read-with-timeout)
                   sheet :timeout timeout :wait-function #'wait-function)
        (holds (plusp waits))
        (case first
          ((:empty :timeout :wait-function)
           (holds (null result))
           (holds (eq reason (if (eq first :empty) :timeout first))))
          (otherwise
           (holds (eq result (if listen t timer)))
           (when listen (holds (eq (event-read-no-hang sheet) timer)))
           (holds (not (event-listen sheet)))))))))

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
    (:suite :mcclim.properties.sheets)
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
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let ((sheet (sheets-node-sheet (sheets-node-in world t :top))))
      (when queued
        (queue-event sheet (make-instance 'pointer-motion-event :sheet sheet :x 1 :y 1)))
      (catch 'sheets-script-exhausted
        (holds (eq (and (event-listen sheet) t) queued))))))

(defproperty sheets.queues.configuration
    ((kind (gen-member :child :top)) (width (gen-sheets-even 1 25)))
    (:suite :mcclim.properties.sheets)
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

(define-generator gen-sheets-window-changes ()
    (lambda (value) (every (lambda (change) (member (first change) '(:request :foreign :read)))
                           value))
  (list (frequency (3 (tuple (gen-member :request :foreign)
                             (gen-sheets-even 0 10) (gen-sheets-even 0 10)
                             (gen-sheets-even 1 20) (gen-sheets-even 1 20)))
                   (2 (tuple :read)))
        :max-length 12))

(defproperty sheets.events.sheet-follows-its-window
    ((changes (gen-sheets-window-changes)))
    (:suite :mcclim.properties.sheets)
  (with-sheets-world (world)
    (let* ((port (sheets-world-port world))
           (top (sheets-node-in world t :top :region (list 0 0 80 80)))
           (sheet (sheets-node-sheet (sheets-node-in world top :child)))
           (window (sheet-direct-mirror sheet)))
      (setf (sheets-port-echo-p port) t)
      (loop for (kind x y width height) in changes
            do (ecase kind
                 (:request (move-and-resize-sheet sheet x y width height))
                 (:foreign (setf (sheets-window-x window) x
                                 (sheets-window-y window) y
                                 (sheets-window-width window) width
                                 (sheets-window-height window) height)
                  (sheets-send-server-event port :configure window
                                            :x x :y y :width width :height height))
                 (:read (when (sheets-port-pending port)
                          (sheets-process-server-event port)))))
      (sheets-pump-port port)
      (multiple-value-bind (x y) (transform-position (sheet-transformation sheet) 0 0)
        (holds (= x (sheets-window-x window)))
        (holds (= y (sheets-window-y window))))
      (with-bounding-rectangle* (:width width :height height) sheet
        (holds (= width (sheets-window-width window)))
        (holds (= height (sheets-window-height window)))))))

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
    (cond ((sheets-below-a-graft-p sheet)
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
