;;; Several programs on one port. The window system decides which window has the keyboard, and each
;;; program decides which of its panes gets the keys.

(in-package #:clim-properties)

(define-application-frame keyboard-frame () ()
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (upper :application :width 80 :height 40 :scroll-bars nil)
          (lower :application :width 80 :height 40 :scroll-bars nil))
  (:layouts (default (vertically () upper lower))))

(defstruct keyboard-world
  "The third frame is a dialog of the first and shares its event queue."
  port manager
  (frames (make-array 3 :initial-element nil))
  (chosen nil)
  (here t)
  (serial 0)
  (holders (make-hash-table)))

(defun keyboard-world-frame (world index)
  (aref (keyboard-world-frames world) index))

(defun keyboard-world-window (world index)
  (alexandria:when-let ((frame (keyboard-world-frame world index)))
    (frame-top-level-sheet frame)))

(defun same-program-p (index other)
  (or (= index other) (and (/= index 1) (/= other 1))))

(defun open-keyboard-frame (world index)
  (setf (aref (keyboard-world-frames world) index)
        (apply #'make-application-frame 'keyboard-frame
               :frame-manager (keyboard-world-manager world) :enable t
               (when (= index 2)
                 (list :calling-frame (keyboard-world-frame world 0))))))

(defun close-keyboard-frame (world index)
  (alexandria:when-let ((frame (keyboard-world-frame world index)))
    (when (= index 0)
      (close-keyboard-frame world 2))
    (setf (aref (keyboard-world-frames world) index) nil)
    (maphash (lambda (code holder)
               (when (eq (pane-frame holder) frame)
                 (remhash code (keyboard-world-holders world))))
             (keyboard-world-holders world))
    (when (and (keyboard-world-chosen world)
               (eq (pane-frame (keyboard-world-chosen world)) frame))
      (setf (keyboard-world-chosen world) nil))
    (layout-disown frame)))

(defun keys-in-queue (window)
  "The key events in the queue of WINDOW. The others stay there."
  (let ((events (loop for event = (event-read-no-hang window)
                      while event collect event)))
    (loop for event in (reverse events)
          unless (typep event 'keyboard-event)
            do (event-unread window event))
    (remove-if-not (lambda (event) (typep event 'keyboard-event)) events)))

(defun send-key (world index class code &rest options)
  "Report a key for a window. Return the kind and the sheet of each event that comes of it, in
order, and check that they are in the queue of the same program."
  (let ((window (keyboard-world-window world index)))
    (distribute-event (keyboard-world-port world)
                      (apply #'make-instance class
                             :sheet window :key-code code :key-name :|a| :key-character #\a
                             :modifier-state 0 options))
    (loop for other below 3
          for other-window = (keyboard-world-window world other)
          for keys = (when other-window (keys-in-queue other-window))
          unless (= other 2)
            collect keys into queues
          finally (return
                    (destructuring-bind (first second) queues
                      (values (loop for event in (if (= index 1) second first)
                                    collect (list (if (typep event 'key-press-event) :press :release)
                                                  (event-sheet event)))
                              (if (= index 1) first second)))))))

(defun holder-event (world code target)
  "The release that the pane of the last press gets first if a repeat goes to TARGET."
  (let ((holder (gethash code (keyboard-world-holders world))))
    (when (and holder (not (eq holder target)))
      (list (list :release holder)))))

(defun pane-of-program-p (world index sheet)
  (loop for other below 3
        for window = (keyboard-world-window world other)
          thereis (and window (same-program-p index other)
                       (climi::sheet-ancestor-p sheet window))))

(defgeneric keyboard-step (kind world index &rest arguments))

(defmethod keyboard-step ((kind (eql :report)) world index &rest arguments)
  (declare (ignore arguments))
  (setf (keyboard-world-here world) t
        (keyboard-world-chosen world) nil)
  (distribute-event (keyboard-world-port world)
                    (make-instance 'climb:window-manager-focus-event
                                   :sheet (keyboard-world-window world index))))

(defmethod keyboard-step ((kind (eql :leave)) world index &rest arguments)
  (declare (ignore arguments))
  (setf (keyboard-world-here world) nil
        (keyboard-world-chosen world) nil)
  (distribute-event (keyboard-world-port world)
                    (make-instance 'climb:window-manager-unfocus-event
                                   :sheet (keyboard-world-window world index))))

(defmethod keyboard-step ((kind (eql :choose)) world index &rest arguments)
  (let ((pane (find-pane-named (keyboard-world-frame world index) (first arguments))))
    (setf (port-keyboard-input-focus (keyboard-world-port world)) pane
          (keyboard-world-chosen world) (when (keyboard-world-here world) pane))))

(defmethod keyboard-step ((kind (eql :press)) world index &rest arguments)
  (destructuring-bind (code) arguments
    (let* ((held (gethash code (keyboard-world-holders world)))
           (chosen (keyboard-world-chosen world))
           (expected (when (and chosen (pane-of-program-p world index chosen))
                       chosen)))
      (multiple-value-bind (events strays)
          (send-key world index 'key-press-event code :repeat-p (and held t))
        (let ((target (second (alexandria:lastcar events))))
          (classify (if held :repeat :press))
          (holds (null strays) "~S got the key of another program" strays)
          (holds (equal events (append (holder-event world code target)
                                       (list (list :press target)))))
          (holds (pane-of-program-p world index target))
          (when expected
            (holds (eq target expected) "~S was chosen, and ~S got the key" expected target))
          (setf (gethash code (keyboard-world-holders world)) target
                (keyboard-world-here world) t
                (keyboard-world-chosen world) expected))))))

(defmethod keyboard-step ((kind (eql :release)) world index &rest arguments)
  (destructuring-bind (code) arguments
    (alexandria:when-let ((holder (gethash code (keyboard-world-holders world))))
      (let ((index (position (pane-frame holder) (keyboard-world-frames world))))
        (remhash code (keyboard-world-holders world))
        (multiple-value-bind (events strays) (send-key world index 'key-release-event code)
          (holds (null strays))
          (holds (equal events (list (list :release holder)))))))
    index))

(defmethod keyboard-step ((kind (eql :read)) world index &rest arguments)
  "The frame comes to the reports of the keyboard."
  (declare (ignore arguments))
  (let ((window (keyboard-world-window world index)))
    (loop for event = (event-read-no-hang window)
          while event
          when (typep event '(or climb:window-manager-focus-event
                              climb:window-manager-unfocus-event))
            do (handle-event (event-sheet event) event))))

(defmethod keyboard-step ((kind (eql :close)) world index &rest arguments)
  (declare (ignore arguments))
  (close-keyboard-frame world index))

(defun perform-keyboard-step (world step)
  (destructuring-bind (kind index &rest arguments) step
    (cond ((keyboard-world-window world index)
           (apply #'keyboard-step kind world index arguments))
          ((and (eq kind :open)
                (or (/= index 2) (keyboard-world-frame world 0)))
           (open-keyboard-frame world index)))))

(defmethod keyboard-step ((kind (eql :open)) world index &rest arguments)
  (declare (ignore world index arguments)))

(define-generator gen-keyboard-step () #'consp
  (frequency
   (6 (tuple :press (gen-integer-in 0 2) (gen-integer-in 0 1)))
   (3 (tuple :release (gen-integer-in 0 2) (gen-integer-in 0 1)))
   (4 (tuple :choose (gen-integer-in 0 2) (gen-member 'upper 'lower)))
   (3 (tuple :report (gen-integer-in 0 2)))
   (1 (tuple :leave (gen-integer-in 0 2)))
   (3 (tuple :read (gen-integer-in 0 2)))
   (1 (tuple :close (gen-integer-in 0 2)))
   (3 (tuple :open (gen-integer-in 0 2)))))

(defproperty robust.raster.keys-stay-in-their-program
    ((steps (list (gen-keyboard-step) :max-length 25)))
    (:suite :mcclim.properties.robust :cost :stateful)
  "A key goes to a pane of the program that has the window it was reported for, and there to the
one that the program chose last. A release goes to the pane of its press. If a repeated press goes
to another pane, the old one gets a release first."
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let* ((manager (find-frame-manager :port port))
            (climi::*default-frame-manager* manager)
            (world (make-keyboard-world :port port :manager manager)))
       (unwind-protect
            (progn
              (dotimes (index 3)
                (open-keyboard-frame world index))
              (assert (eq (climi::sheet-event-queue (keyboard-world-window world 0))
                          (climi::sheet-event-queue (keyboard-world-window world 2))))
              (assert (not (eq (climi::sheet-event-queue (keyboard-world-window world 0))
                               (climi::sheet-event-queue (keyboard-world-window world 1)))))
              (dolist (step steps)
                (perform-keyboard-step world step)))
         (dolist (index '(2 1 0))
           (close-keyboard-frame world index)))))))

(define-regression robust.raster.keys-stay-in-their-program.new-window
  robust.raster.keys-stay-in-their-program
  ((:report 0) (:read 0) (:choose 0 upper) (:choose 1 upper) (:press 0 0) (:release 0 0)))

(define-regression robust.raster.keys-stay-in-their-program.dialog
  robust.raster.keys-stay-in-their-program
  ((:report 0) (:choose 2 lower) (:press 0 0) (:release 0 0)))

(define-regression robust.raster.keys-stay-in-their-program.dialog-while-other-is-late
  robust.raster.keys-stay-in-their-program
  ((:report 0) (:read 0) (:report 1) (:choose 2 lower) (:press 0 0) (:read 1) (:press 0 0)))

(define-regression robust.raster.keys-stay-in-their-program.release-after-change
  robust.raster.keys-stay-in-their-program
  ((:choose 0 upper) (:press 0 0) (:choose 0 lower) (:release 0 0)))

(define-regression robust.raster.keys-stay-in-their-program.repeat-after-change
  robust.raster.keys-stay-in-their-program
  ((:choose 0 upper) (:press 0 0) (:choose 0 lower) (:press 0 0) (:release 0 0)))

(define-regression robust.raster.keys-stay-in-their-program.repeat-in-other-window
  robust.raster.keys-stay-in-their-program
  ((:choose 0 upper) (:press 0 0) (:report 1) (:press 1 0) (:release 1 0)))

(define-regression robust.raster.keys-stay-in-their-program.closed-pane
  robust.raster.keys-stay-in-their-program
  ((:choose 2 upper) (:press 0 0) (:close 2) (:press 0 0) (:release 0 0)))

(define-planted-defect robust.keys-follow-any-choice
    (:suite :mcclim.properties.robust :function climi::window-keyboard-input-target)
  (lambda (port window)
    (or (climi::keyboard-input-target port) window)))

(define-planted-defect robust.keys-leave-dialogs
    (:suite :mcclim.properties.robust :function climi::share-event-queue-p)
  (lambda (window other)
    (eq window other)))

(define-planted-defect robust.releases-follow-the-keyboard
    (:suite :mcclim.properties.robust :function climi::take-key-holder)
  (lambda (port code)
    (call-original port code)
    nil))

(define-planted-defect robust.old-pane-keeps-the-key-down
    (:suite :mcclim.properties.robust :function climi::release-key-elsewhere)
  (constantly nil))
