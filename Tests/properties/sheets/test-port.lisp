(cl:in-package #:clim-properties)

;;; A window server small enough to reason about, and the port that talks to it.
;;; Windows are half-open integer rectangles relative to their parent, topmost
;;; first. The server queues its events in the order an X server sends them;
;;; the port turns them into CLIM events only when they are processed, as the CLX
;;; port does.

(defstruct (sheets-window (:conc-name sheets-window-) (:copier nil) (:predicate nil))
  (id 0 :read-only t)
  (sheet nil :read-only t)
  (parent nil :read-only t)
  (children '())
  (x 0) (y 0) (width 0) (height 0)
  (mapped nil)
  (alive t))

(defmethod print-object ((window sheets-window) stream)
  (print-unreadable-object (window stream :type t)
    (format stream "~D" (sheets-window-id window))))

(defclass sheets-pointer (standard-pointer)
  ((x :initform -1000 :accessor sheets-pointer-x)
   (y :initform -1000 :accessor sheets-pointer-y)
   (elsewhere :initform nil :accessor sheets-pointer-elsewhere-p
              :documentation "Whether the pointer is on a screen of another port.")))

(defmethod climb:pointer-screen-position ((pointer sheets-pointer))
  (unless (sheets-pointer-elsewhere-p pointer)
    (values (sheets-pointer-x pointer) (sheets-pointer-y pointer))))

(clim-sys:defmethod* (setf climb:pointer-screen-position) (x y (pointer sheets-pointer))
  (setf (sheets-pointer-x pointer) x
        (sheets-pointer-y pointer) y)
  (values x y))

(defclass sheets-port (clim-null:null-port)
  ((root :initform (make-sheets-window :id 0 :mapped t) :reader sheets-port-root)
   (window-count :initform 0 :accessor sheets-port-window-count)
   (live-windows :initform '() :accessor sheets-port-live-windows)
   (pointer-window :initform nil :accessor sheets-port-pointer-window)
   (button-window :initform nil :accessor sheets-port-button-window)
   (held-buttons :initform climi::+pointer-no-button+ :accessor sheets-port-held-buttons)
   (pending :initform '() :accessor sheets-port-pending
            :documentation "Server events the port has not processed.")
   (script :initform '() :accessor sheets-port-script
           :documentation "Thunks for later input. A list (:PACED thunk) waits
until the application blocks.")
   (echo :initform nil :accessor sheets-port-echo-p
         :documentation "Whether the server reports what the application does to
its windows.")
   (burst :initform nil :accessor sheets-port-burst-p
          :documentation "Whether one call processes every pending event.")
   (faults :initform '() :accessor sheets-port-faults
           :documentation "Mirror calls that name no live window.")
   (observer :initform nil :accessor sheets-port-observer
             :documentation "Called with each event before it is distributed."))
  (:default-initargs :pointer (make-instance 'sheets-pointer)))

(defmethod initialize-instance :after ((port sheets-port) &key)
  (setf (slot-value (port-pointer port) 'climi::port) port
        (sheets-port-pointer-window port) (sheets-port-root port)))

(defmethod climb:find-port-type ((type (eql :scripted)))
  (values 'sheets-port 'identity))

(defmethod pointer-button-state ((pointer sheets-pointer))
  (sheets-port-held-buttons (port pointer)))

(defclass sheets-graft (clim-null:null-graft) ())

(defmethod graft-width ((graft sheets-graft) &key (units :device))
  (ecase units (:device 1000) (:inches 10) (:millimeters 254) (:screen-sized 1)))

(defmethod graft-height ((graft sheets-graft) &key (units :device))
  (ecase units (:device 1000) (:inches 10) (:millimeters 254) (:screen-sized 1)))

(defmethod climb:make-graft ((port sheets-port) &key (orientation :default) (units :device))
  (make-instance 'sheets-graft :port port :mirror (sheets-port-root port)
                                 :orientation orientation :units units))

(defmacro with-sheets-port ((port) &body body)
  `(call-with-sheets-port (lambda (,port) ,@body)))

(defun call-with-sheets-port (function)
  (let ((clim-sys:*multiprocessing-p* nil)
        (climi::*all-ports* '()))
    (let ((port (find-port :server-path '(:scripted))))
      (unwind-protect (funcall function port)
        (destroy-port port)))))

;;; The server

(defun sheets-window-ancestry (window)
  "WINDOW and its ancestors, innermost first."
  (loop for ancestor = window then (sheets-window-parent ancestor)
        while ancestor
        collect ancestor))

(defun sheets-window-origin (window)
  (loop for ancestor in (sheets-window-ancestry window)
        sum (sheets-window-x ancestor) into x
        sum (sheets-window-y ancestor) into y
        finally (return (values x y))))

(defun sheets-window-at (window x y)
  "The innermost mapped window at a position relative to WINDOW."
  (loop for child in (sheets-window-children window)
        for child-x = (- x (sheets-window-x child))
        for child-y = (- y (sheets-window-y child))
        when (and (sheets-window-mapped child)
                  (< -1 child-x (sheets-window-width child))
                  (< -1 child-y (sheets-window-height child)))
          return (sheets-window-at child child-x child-y)
        finally (return window)))

(defun sheets-port-window-under-pointer (port)
  (multiple-value-bind (x y) (climb:pointer-screen-position (port-pointer port))
    (sheets-window-at (sheets-port-root port) x y)))

(defun sheets-window-pointer-position (port window)
  (multiple-value-bind (x y) (climb:pointer-screen-position (port-pointer port))
    (multiple-value-bind (origin-x origin-y) (sheets-window-origin window)
      (values (- x origin-x) (- y origin-y)))))

(defun sheets-send-server-event (port kind window &rest details)
  (alexandria:appendf (sheets-port-pending port) (list (list* kind window details))))

(defun sheets-send-pointer-event (port kind window &rest details)
  (multiple-value-bind (x y) (sheets-window-pointer-position port window)
    (apply #'sheets-send-server-event port kind window :x x :y y
           :button-state (sheets-port-held-buttons port) details)))

(defun sheets-send-crossing-events (port from to)
  "Report that the pointer moved from window FROM to TO. The kind INFERIOR, sent
when the pointer moves between a window and its descendant, is left out because
the CLX port drops it."
  (let* ((from-chain (sheets-window-ancestry from))
         (to-chain (sheets-window-ancestry to))
         (common (find-if (lambda (window) (member window to-chain)) from-chain))
         (root (sheets-port-root port)))
    (dolist (window (ldiff from-chain (member common from-chain)))
      (sheets-send-pointer-event port :exit window))
    (dolist (window (reverse (ldiff to-chain (member common to-chain))))
      (unless (eq window root)
        (sheets-send-pointer-event port :enter window)))))

(defun sheets-update-pointer-window (port)
  (let ((old (sheets-port-pointer-window port))
        (new (sheets-port-window-under-pointer port)))
    (unless (eq old new)
      (sheets-send-crossing-events port old new)
      (setf (sheets-port-pointer-window port) new))))

(defun sheets-event-window (port)
  "Where the server sends pointer events: the window under the pointer, or the
one with the button down if the pointer is outside every window."
  (let ((window (sheets-port-pointer-window port)))
    (cond ((not (eq window (sheets-port-root port))) window)
          ((sheets-port-button-window port)))))

(defun sheets-server-move-pointer (port x y)
  (let ((pointer (port-pointer port)))
    (setf (sheets-pointer-x pointer) x
          (sheets-pointer-y pointer) y))
  (sheets-update-pointer-window port)
  (let ((window (sheets-event-window port)))
    (when window
      (sheets-send-pointer-event port :motion window))))

(defun sheets-server-press (port button)
  (let ((window (sheets-event-window port)))
    (setf (sheets-port-held-buttons port) (logior (sheets-port-held-buttons port) button))
    (when window
      (sheets-send-pointer-event port :press window :button button)
      (setf (sheets-port-button-window port) window))))

(defun sheets-server-release (port button)
  (let ((window (sheets-event-window port)))
    (setf (sheets-port-held-buttons port) (logandc2 (sheets-port-held-buttons port) button))
    (when window
      (sheets-send-pointer-event port :release window :button button)))
  (setf (sheets-port-button-window port) nil))

(defun sheets-note-server-change (port)
  (when (sheets-port-echo-p port)
    (sheets-update-pointer-window port)))

;;; Mirrors

(defun sheets-live-window (port sheet call)
  (let ((window (sheet-direct-mirror sheet)))
    (cond ((and (typep window 'sheets-window) (sheets-window-alive window))
           window)
          (t (push (list call sheet window) (sheets-port-faults port))
             nil))))

(defmethod realize-mirror ((port sheets-port) (sheet mirrored-sheet-mixin))
  (let* ((parent (sheet-mirror (sheet-parent sheet)))
         (window (with-bounding-rectangle* (x y :width width :height height)
                     (climi::sheet-mirror-geometry sheet)
                   (make-sheets-window :id (incf (sheets-port-window-count port))
                                       :sheet sheet :parent parent
                                       :x x :y y :width width :height height
                                       :mapped (sheet-enabled-p sheet)))))
    (push window (sheets-window-children parent))
    (push window (sheets-port-live-windows port))
    (when (sheet-enabled-p sheet)
      (sheets-note-server-change port))
    window))

(defun sheets-forget-window (port window)
  (mapc (lambda (child) (sheets-forget-window port child)) (sheets-window-children window))
  (setf (sheets-window-alive window) nil)
  (when (eq window (sheets-port-button-window port))
    (setf (sheets-port-button-window port) nil))
  (when (eq window (sheets-port-pointer-window port))
    (setf (sheets-port-pointer-window port) (sheets-window-parent window))))

(defmethod destroy-mirror ((port sheets-port) (sheet mirrored-sheet-mixin))
  (let ((window (sheet-direct-mirror sheet)))
    (cond ((not (member window (sheets-port-live-windows port)))
           (push (list 'destroy-mirror sheet window) (sheets-port-faults port)))
          (t
           (alexandria:removef (sheets-port-live-windows port) window)
           (alexandria:removef (sheets-window-children (sheets-window-parent window)) window)
           (sheets-forget-window port window)
           (sheets-note-server-change port)))))

(defmethod climb:set-mirror-geometry ((port sheets-port) (sheet mirrored-sheet-mixin) region)
  (let ((window (sheets-live-window port sheet 'climb:set-mirror-geometry)))
    (with-bounding-rectangle* (x1 y1 x2 y2 :width width :height height) region
      (when window
        (setf (sheets-window-x window) x1
              (sheets-window-y window) y1
              (sheets-window-width window) width
              (sheets-window-height window) height)
        (when (sheets-port-echo-p port)
          (sheets-send-server-event port :configure window
                             :x x1 :y y1 :width width :height height)
          (when (sheets-window-mapped window)
            (sheets-send-server-event port :repaint window :width width :height height)))
        (sheets-note-server-change port))
      (values x1 y1 x2 y2))))

(defmethod climb:enable-mirror ((port sheets-port) (sheet mirrored-sheet-mixin))
  (let ((window (sheets-live-window port sheet 'climb:enable-mirror)))
    (when window
      (setf (sheets-window-mapped window) t)
      (when (sheets-port-echo-p port)
        (sheets-send-server-event port :map window)
        (sheets-send-server-event port :repaint window
                           :width (sheets-window-width window)
                           :height (sheets-window-height window)))
      (sheets-note-server-change port))))

(defmethod climb:disable-mirror ((port sheets-port) (sheet mirrored-sheet-mixin))
  (let ((window (sheets-live-window port sheet 'climb:disable-mirror)))
    (when window
      (setf (sheets-window-mapped window) nil)
      (when (sheets-port-echo-p port)
        (sheets-send-server-event port :unmap window))
      (sheets-note-server-change port))))

(defun sheets-restack-window (port sheet call place)
  (let ((window (sheets-live-window port sheet call)))
    (when window
      (let ((parent (sheets-window-parent window)))
        (setf (sheets-window-children parent)
              (funcall place window (remove window (sheets-window-children parent))))
        (sheets-note-server-change port)))))

(defmethod climb:raise-mirror ((port sheets-port) (sheet basic-sheet))
  (sheets-restack-window port sheet 'climb:raise-mirror #'cons))

(defmethod climb:bury-mirror ((port sheets-port) (sheet basic-sheet))
  (sheets-restack-window port sheet 'climb:bury-mirror
                  (lambda (window others) (append others (list window)))))

(defmethod climb:set-mirror-name ((port sheets-port) (sheet mirrored-sheet-mixin) name)
  (declare (ignore name))
  (sheets-live-window port sheet 'climb:set-mirror-name))

(defmethod climb:set-mirror-icon ((port sheets-port) (sheet mirrored-sheet-mixin) icon)
  (declare (ignore icon))
  (sheets-live-window port sheet 'climb:set-mirror-icon))

;;; Input

(defmethod port-modifier-state ((port sheets-port))
  climi::+no-key+)

(defmethod port-keyboard-input-focus ((port sheets-port))
  (climi::port-focused-sheet port))

(defmethod climi::port-grab-pointer ((port sheets-port) pointer sheet &key multiple-window)
  (declare (ignore pointer sheet multiple-window))
  t)

(defmethod climi::port-ungrab-pointer ((port sheets-port) pointer sheet)
  (declare (ignore pointer sheet))
  t)

(defun sheets-server-event-class (kind)
  (ecase kind
    (:motion 'pointer-motion-event)
    (:enter 'pointer-enter-event)
    (:exit 'pointer-exit-event)
    (:press 'pointer-button-press-event)
    (:release 'pointer-button-release-event)
    (:key 'key-press-event)
    (:configure 'window-configuration-event)
    (:repaint 'window-repaint-event)
    (:map 'climb:window-map-event)
    (:unmap 'climb:window-unmap-event)
    (:delete 'window-manager-delete-event)
    (:focus 'climb:window-manager-focus-event)))

(defun sheets-make-port-event (port server-event)
  (destructuring-bind (kind window &key (x 0) (y 0) (width 0) (height 0) button (button-state 0) key)
      server-event
    (let ((class (sheets-server-event-class kind))
          (sheet (sheets-window-sheet window)))
      (ecase kind
        ((:motion :enter :exit)
         (make-instance class :sheet sheet :pointer (port-pointer port) :x x :y y
                              :button-state button-state))
        ((:press :release)
         (make-instance class :sheet sheet :pointer (port-pointer port) :x x :y y
                              :button button :button-state button-state))
        (:key
         (make-instance class :sheet sheet :key-name key :key-character nil :key-code 0))
        ((:configure :repaint)
         (make-instance class :sheet sheet
                              :region (make-bounding-rectangle x y (+ x width) (+ y height))))
        ((:map :unmap) (make-instance class :sheet sheet :region nil))
        ((:delete :focus) (make-instance class :sheet sheet))))))

(defun sheets-process-server-event (port)
  (let* ((server-event (pop (sheets-port-pending port)))
         (window (second server-event)))
    (when (and (sheets-window-alive window) (sheets-window-sheet window))
      (let ((event (sheets-make-port-event port server-event)))
        (alexandria:when-let ((observer (sheets-port-observer port)))
          (funcall observer event))
        (distribute-event port event)))))

(defun sheets-run-next-input (port blocking)
  "Run the next thunk of the script, unless it waits for the application to block."
  (let ((next (first (sheets-port-script port))))
    (cond ((null next) nil)
          ((functionp next) (pop (sheets-port-script port)) (funcall next) t)
          (blocking (pop (sheets-port-script port)) (funcall (second next)) t))))

(defmethod process-next-event ((port sheets-port) &key wait-function timeout)
  (let ((blocking (or (null timeout) (plusp timeout))))
    (loop
      (cond ((and wait-function (funcall wait-function))
             (return (values nil :wait-function)))
            ((sheets-port-pending port)
             (loop do (sheets-process-server-event port)
                   while (and (sheets-port-burst-p port) (sheets-port-pending port)))
             (return t))
            ((sheets-run-next-input port blocking))
            (blocking
             (throw 'sheets-script-exhausted :exhausted))
            (t
             (return (values nil :timeout)))))))

(defun sheets-pump-port (port)
  "Process every event the server has sent."
  (loop while (sheets-port-pending port)
        do (sheets-process-server-event port)))

;;; The null medium gives every string the width zero, which would put all the
;;; buttons of a menu in the same place.

(defclass sheets-medium (clim-null:null-medium) ())

(defmethod make-medium ((port sheets-port) sheet)
  (make-instance 'sheets-medium :port port :sheet sheet))

(defmethod text-style-ascent (text-style (medium sheets-medium))
  (declare (ignore text-style))
  10)

(defmethod text-style-descent (text-style (medium sheets-medium))
  (declare (ignore text-style))
  2)

(defmethod climb:text-style-character-width (text-style (medium sheets-medium) character)
  (declare (ignore text-style character))
  8)

(defmethod text-size ((medium sheets-medium) string &key text-style (start 0) end)
  (let* ((string (string string))
         (width (* 8 (- (or end (length string)) start)))
         (ascent (text-style-ascent text-style medium)))
    (values width (+ ascent (text-style-descent text-style medium)) width 0 ascent)))
