;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 1998-2001 by Michael McDonald <mikemac@mikemac.com>
;;;  (c) Copyright 2000 by Iban Hatchondo <hatchond@emi.u-bordeaux.fr>
;;;  (c) Copyright 2000 by Julien Boninfante <boninfan@emi.u-bordeaux.fr>
;;;  (c) Copyright 2000,2014 by Robert Strandh <robert.strandh@gmail.com>
;;;
;;; ---------------------------------------------------------------------------
;;;

(in-package #:clim-internals)

;;; Server path and global port registry

(defvar *default-server-path* nil)

(defvar *server-path-search-order* '()
  "The types of ports of which FIND-PORT without a path takes the first one that is loaded.")

(defun note-default-port-type (type &optional (rank 50))
  "Let FIND-PORT without a server path consider TYPE. A backend calls this when it is loaded. A lower
RANK comes first, whatever is loaded first: CLX has 10, SDL2 20 and Null, which shows nothing, 100."
  (setf (get type 'default-port-rank) rank
        *server-path-search-order*
        (let ((others (remove type *server-path-search-order*)))
          (flet ((later-p (other) (< rank (get other 'default-port-rank 50))))
            (append (loop for other in others until (later-p other) collect other)
                    (list type)
                    (member-if #'later-p others)))))
  type)

(defmethod find-port-type ((port symbol))
  (values (get port :port-type)
          (get port :server-path-parser)))

(defvar *all-ports* nil)
(defvar *all-ports-lock* (make-lock "All ports lock."))
(defvar *opening-ports* '())

(defstruct (port-opening (:constructor make-port-opening (path)) (:copier nil))
  path
  (owner (current-process))
  (ready (make-condition-variable)))

(defun wait-for-port-opening (opening)
  (let ((ready (port-opening-ready opening)))
    (unwind-protect
         (loop while (member opening *opening-ports*)
               do (condition-wait ready *all-ports-lock*))
      (condition-notify ready))))

(defun find-or-open-port (server-path class initargs)
  ;; An opener can join the old event process, which needs the registry to forget
  ;; its port. Reserve just this path, not the registry, across MAKE-INSTANCE.
  (let ((reservation nil))
    (unwind-protect
         (progn
           (loop for ports = (with-lock-held (*all-ports-lock*) *all-ports*)
                 for port = (find server-path ports :test #'equal :key #'port-server-path)
                 do (with-lock-held (*all-ports-lock*)
                      (when (eq ports *all-ports*)
                        (when port
                          (return-from find-or-open-port (values port t)))
                        (let ((opening (find server-path *opening-ports*
                                             :key #'port-opening-path :test #'equal)))
                          (cond ((null opening)
                                 (setf reservation (make-port-opening server-path))
                                 (push reservation *opening-ports*)
                                 (return))
                                ((eq (port-opening-owner opening) (current-process))
                                 (return))
                                (t
                                 (wait-for-port-opening opening)))))))
           (unless reservation
             (error "Recursive attempt to open the port ~S." server-path))
           (let ((port (apply #'make-instance class :server-path server-path initargs)))
             (register-open-port port)
             (values port nil)))
      (when reservation
        (with-lock-held (*all-ports-lock*)
          (setf *opening-ports* (delete reservation *opening-ports*))
          (condition-notify (port-opening-ready reservation)))))))

(defun find-port (&rest initargs
                  &key (server-path *default-server-path*) &allow-other-keys)
  (setf server-path (alexandria:ensure-list server-path))
  (let (port-class)
    (flet ((try-port (type path)
             (multiple-value-bind (class parser) (find-port-type type)
               (when class
                 (setf port-class class
                       server-path (if (null parser)
                                       path
                                       (funcall parser path)))))))
      (if (null server-path)
          (loop for port-type in *server-path-search-order*
                do (try-port port-type (list port-type))
                while (null port-class))
          (try-port (first server-path) server-path))
      (when (null port-class)
        (case (first server-path)
          (:pdf (error "Load clim-pdf to write PDF files."))
          (:ps (error "Load clim-postscript to write PostScript files."))
          (otherwise (error "No CLIM backends have been loaded! (~s)." server-path))))
      (find-or-open-port server-path port-class initargs))))

(defmacro with-port ((port-var server &rest args &key &allow-other-keys)
                     &body body)
  `(invoke-with-port (lambda (,port-var) ,@body) ,server ,@args))

(defun invoke-with-port (continuation server &rest args &key &allow-other-keys)
  (multiple-value-bind (port foundp)
      (find-port :server-path (list* server args))
    (if foundp
        (funcall continuation port)
        (unwind-protect (funcall continuation port)
          (destroy-port port)))))

;;; Basic port

(defclass basic-port (properties-mixin port)
  ((server-path :initform nil
                :initarg :server-path
                :reader port-server-path)
   (grafts :initform nil
           :accessor port-grafts)
   (event-process
    :initform nil
    :initarg  :event-process
    :accessor port-event-process
    :documentation "In a multiprocessing environment, the particular process
                    reponsible for calling PROCESS-NEXT-EVENT in a loop.")
   (lock
    :initform (make-recursive-lock "port lock")
    :accessor port-lock)
   (text-style-mappings :initform (make-shared-table #'eq #'sxhash)
                        :reader port-text-style-mappings)
   (focused-sheet :initform nil :accessor port-focused-sheet
                  :reader port-keyboard-input-focus
                  :documentation "The sheet for the keyboard events, if any")
   (pending-window :initform nil :accessor port-pending-window
                   :documentation "The window to receive keys before its frame handles focus.")
   (keyboard-here-p :initform t :accessor port-keyboard-here-p
                    :documentation "False from the time the window system reports that no window
of this port has the keyboard until it reports the return.")
   (key-holders :initform (make-hash-table) :reader port-key-holders
                :documentation "The sheet that got the press of each held key, by key code.")
   (keyboard-away-p :initform nil :accessor port-keyboard-away-p
                    :documentation "True while the focused sheet knows that the keyboard is away.")
   (pointer :initform nil :initarg :pointer :accessor port-pointer
            :documentation "The pointer of the port")
   (cursors :initform (make-hash-table :synchronized t) :reader port-cursors)
   ;; The difference between grabbed-sheet and pressed-sheet is that
   ;; the former takes all pointer events while pressed-sheet receives
   ;; replicated pointer motion events. -- jd 2019-08-21
   ;;
   ;; If GRABBED-SHEET is T, then WITH-POINTER-GRABBED was invoked with
   ;; :MULTIPLE-WINDOW T, that is events should be delivered to their owner.
   ;; -- jd 2020-11-02
   (grabbed-sheet :initform nil :accessor port-grabbed-sheet
                  :documentation "The sheet the pointer is grabbing, if any")
   (pressed-sheet :initform nil :accessor port-pressed-sheet
                  :documentation "The sheet the pointer is pressed on, if any")
   (ime-enabled-p
    :initform nil
    :accessor ime-enabled-p
    :documentation
    "PORT communicates to windowing system to enable or disable IME input.")
   (ime-composing-p
    :initform nil
    :accessor ime-composing-p
    :documentation
    "When T, user is composing text input through an IME. Normal key-press events could be supressed.")
   (ime-anchor-region
    :initform +nowhere+
    :accessor ime-anchor-region
    :documentation
    "Region on the mirror of the focused sheet where an IME completion menu should align.")
   (termination
    :initform nil
    :accessor port-termination
    :documentation "The condition that ended the connection, or NIL.")
   (destroyed-p
    :initform nil
    :accessor port-destroyed-p
    :documentation "True from the start of DESTROY-PORT.")
   (closer
    :initform nil
    :accessor port-closer
    :documentation "What the event process calls after its loop when it destroyed the port itself.")))

(defmethod port-type ((port basic-port))
  (car (port-server-path port)))

(defmethod port-name ((port basic-port))
  (format nil "~{~s~^ ~}" (cdr (port-server-path port))))

(defmacro with-port-locked ((port) &body body)
  (let ((fn (gensym "CONT.")))
    `(flet ((,fn () ,@body))
       (declare (dynamic-extent (function ,fn)))
       (invoke-with-port-locked ,port (function ,fn)))))

(defmethod invoke-with-port-locked ((port basic-port) continuation)
  (with-recursive-lock-held ((port-lock port))
    (funcall continuation)))

(define-event-class port-terminated-event (window-manager-event)
  ((condition :initarg :condition :reader port-terminated-condition)))

(define-condition port-is-terminated (error)
  ((port :initarg :port :reader port-is-terminated-port)
   (condition :initarg :condition :reader port-is-terminated-condition))
  (:report (lambda (condition stream)
             (format stream "~A has died: ~A"
                     (port-is-terminated-port condition)
                     (port-is-terminated-condition condition)))))

(define-condition port-is-destroyed (error)
  ()
  (:report "The port was destroyed."))

(defun port-alive-p (port)
  (null (port-termination port)))

(defun port-takes-sheets-p (port)
  (and (port-alive-p port) (not (port-destroyed-p port))))

(defun check-port-takes-sheets (port)
  (unless (or (null port) (port-takes-sheets-p port))
    (error 'port-is-terminated :port port
                               :condition (or (port-termination port)
                                              (make-condition 'port-is-destroyed)))))

(defun terminate-port (port condition)
  "Note that CONDITION ended the connection of PORT. Return NIL if it had ended before."
  (with-port-locked (port)
    (when (port-alive-p port)
      (setf (port-termination port) condition))))

(defun register-open-port (port)
  ;; The event process can already have called FORGET-PORT during initialization.
  (with-lock-held (*all-ports-lock*)
    (unless (and (typep port 'basic-port)
                 (or (slot-value port 'termination) (slot-value port 'destroyed-p)))
      (push port *all-ports*))))

(defun forget-port (port)
  (with-lock-held (*all-ports-lock*)
    (setf *all-ports* (remove port *all-ports*))))

(defgeneric note-port-ending (sheet condition)
  (:documentation "The port of SHEET, a child of a graft, was destroyed, or its connection was lost
because of CONDITION. Take SHEET from the graft unless a process runs it, and return that process.")
  (:method ((sheet basic-sheet) condition)
    (when (and (null condition) (sheet-parent sheet))
      (sheet-disown-child (sheet-parent sheet) sheet :errorp nil))
    nil))

(defun release-port-sheets (port condition &optional (sheets '()))
  "Release SHEETS and those on the grafts of PORT. Return the ones that a process still runs, and
these processes."
  (map-over-grafts (lambda (graft)
                     (setf sheets (union (sheet-children graft) sheets)))
                   port)
  (loop for sheet in sheets
        for process = (note-port-ending sheet condition)
        when process
          collect sheet into used
          and collect process into processes
        finally (return (values used processes))))

(defgeneric port-connection-lost-p (port condition)
  (:documentation "Whether CONDITION means that the connection of PORT is lost.")
  (:method ((port basic-port) condition)
    (declare (ignore condition))
    nil))

(defgeneric port-terminated (port condition)
  (:documentation "Note that the connection of PORT is lost and wake up its frames.")
  (:method ((port basic-port) condition)
    (when (terminate-port port condition)
      (forget-port port)
      (release-port-sheets port condition)
      (let ((queues '()))
        (map-over-grafts
         (lambda (graft)
           (dolist (sheet (copy-list (sheet-children graft)))
             (when (typep sheet 'standard-sheet-input-mixin)
               (let ((queue (sheet-event-queue sheet)))
                 (unless (member queue queues)
                   (push queue queues)
                   (queue-prepend queue (make-instance 'port-terminated-event
                                                       :sheet sheet
                                                       :condition condition)))))))
         port)))))

(defun call-until-port-terminates (port function)
  "Call FUNCTION. Return no values if the connection of PORT is lost."
  (block nil
    (handler-bind ((error (lambda (condition)
                            (when (port-connection-lost-p port condition)
                              (port-terminated port condition)
                              (return (values))))))
      (funcall function))))

(defmacro when-port-alive ((port) &body body)
  (with-gensyms (connected)
    (once-only (port)
      `(flet ((,connected () ,@body))
         (declare (dynamic-extent (function ,connected)))
         (when (port-alive-p ,port)
           (call-until-port-terminates ,port (function ,connected)))))))

(defmethod handle-event ((sheet basic-sheet) (event port-terminated-event))
  (error 'port-is-terminated :port (port sheet)
                             :condition (port-terminated-condition event)))

(defmethod process-next-event :around ((port basic-port) &key wait-function timeout)
  (declare (ignore wait-function))
  (cond ((port-alive-p port)
         (let ((results (multiple-value-list
                         (call-until-port-terminates port #'call-next-method))))
           (if (port-alive-p port)
               (values-list results)
               t)))
        ((eql timeout 0)
         (values nil :timeout))
        (t
         (error 'port-is-terminated :port port :condition (port-termination port)))))

(defmethod note-input-focus-changed (sheet state)
  (declare (ignore sheet state)))

(defmethod note-input-focus-changed :after ((sheet sheet) state)
  (if state
      (note-sheet-gain-focus sheet)
      (note-sheet-lose-focus sheet)))

(defun in-closed-window-p (sheet)
  (when-let ((window (get-top-level-sheet sheet)))
    (not (sheet-grafted-p window))))

(defun window-keyboard-target (window)
  (let ((sheet (focused-sheet window)))
    (if (and sheet (sheet-ancestor-p sheet window)) sheet window)))

(defun keyboard-input-target (port)
  "Where keys and input method text go. A repaint still sees the last published focus."
  (if-let ((window (port-pending-window port)))
    (window-keyboard-target window)
    (port-keyboard-input-focus port)))

(defun chosen-keyboard-target (port window)
  "The sheet that the program of WINDOW chose for the keyboard, if that choice still counts. A
report for another program may be on its way to it."
  (flet ((in-program-p (sheet)
           (when-let ((chosen (get-top-level-sheet sheet)))
             (share-event-queue-p chosen window))))
    (with-port-locked (port)
      (when (port-keyboard-here-p port)
        (let ((target (keyboard-input-target port))
              (published (port-keyboard-input-focus port)))
          (cond ((in-program-p target)
                 target)
                ((in-program-p published)
                 (setf (port-pending-window port) nil)
                 published)))))))

(defun window-keyboard-input-target (port window)
  "Where a key or text goes that the window system reports for WINDOW. The choice of the program
counts among the windows that share an event queue. Otherwise the keyboard moves to WINDOW."
  (or (chosen-keyboard-target port window)
      (progn
        (distribute-event port (make-instance 'window-manager-focus-event :sheet window))
        (window-keyboard-target window))))

(defun focus-sheet (port new-sheet &optional event-window)
  "Publish a program's choice of NEW-SHEET, or the port's report for EVENT-WINDOW."
  (multiple-value-bind (old new)
      (with-port-locked (port)
        (let* ((published (port-keyboard-input-focus port))
               (old (unless (port-keyboard-away-p port) published))
               (pending (port-pending-window port)))
          (when (and (null new-sheet) (null event-window) (port-keyboard-here-p port))
            (return-from focus-sheet))
          (when event-window
            (unless (and (port-keyboard-here-p port)
                         (or (eq event-window pending) (not (or pending published))))
              (return-from focus-sheet))
            (setf new-sheet (window-keyboard-target event-window)))
          (when new-sheet
            (when (in-closed-window-p new-sheet)
              (return-from focus-sheet))
            (setf (port-focused-sheet port) new-sheet)
            (when-let ((window (get-top-level-sheet new-sheet)))
              (unless (eq new-sheet window)
                (setf (focused-sheet window) new-sheet))
              (when (and pending (chosen-after-report-p window pending))
                (setf (port-pending-window port) nil))))
          (setf (port-keyboard-away-p port) (not (port-keyboard-here-p port)))
          (values old (and (port-keyboard-here-p port) (port-keyboard-input-focus port)))))
    (unless (eq old new)
      (when old (note-input-focus-changed old nil))
      (when (and new (eq new (port-keyboard-input-focus port)) (not (port-keyboard-away-p port)))
        (note-input-focus-changed new t)))
    t))

(defmethod (setf port-keyboard-input-focus)
    ((top-sheet top-level-sheet-mixin) (port basic-port))
  (focus-sheet port (window-keyboard-target top-sheet)))

(defmethod (setf port-keyboard-input-focus)
    ((new-sheet sheet) (port basic-port))
  (focus-sheet port new-sheet))

(defmethod (setf port-keyboard-input-focus) :before
    (sheet (port basic-port))
  (let ((focus (port-keyboard-input-focus port)))
    (unless (eq sheet focus)
      (set-mirror-ime port sheet nil))))

(defun update-keyboard-ime (port sheet)
  (when-let ((focus (port-keyboard-input-focus port)))
    (update-sheet-ime-position focus)
    (set-mirror-ime port sheet t)))

(defmethod (setf port-keyboard-input-focus) :after
    (sheet (port basic-port))
  (update-keyboard-ime port sheet))


;;; Mirrors

(defmethod realize-mirror ((port basic-port) (sheet mirrored-sheet-mixin))
  (error "Don't know how to realize the mirror of a generic mirrored-sheet"))

(defmethod realize-mirror :before
    ((port basic-port) (sheet basic-sheet))
  (check-type sheet mirrored-sheet-mixin))

(defmethod realize-mirror :around
    ((port basic-port) (sheet mirrored-sheet-mixin))
  (or (sheet-direct-mirror sheet)
      (setf (sheet-direct-mirror sheet) (call-next-method))))

(defmethod destroy-mirror ((port basic-port) (sheet mirrored-sheet-mixin))
  (error "Don't know how to destroy the mirror of a generic mirrored-sheet"))

(defgeneric hide-left-mirror (port sheet)
  (:documentation "Hide the window of SHEET, which leaves it to a process that still repaints it.
SHEET loses its port and its mirror afterwards, so that the drawing of that process ends quietly.")
  (:method ((port basic-port) sheet)
    (disable-mirror port sheet)))

;;; A repaint uses what belongs to the mirror until its end. If it takes too long, the window is only
;;; hidden, and the process that repaints destroys it afterwards.
(defmethod destroy-mirror :around
    ((port basic-port) (sheet mirrored-sheet-mixin))
  (when-let ((mirror (sheet-direct-mirror sheet)))
    (flet ((destroy ()
             (when-port-alive (port)
               (call-next-method))))
      (cond ((or (not (port-alive-p port))
                 (call-between-repaints sheet #'destroy))
             (setf (sheet-direct-mirror sheet) nil))
            (t
             (when-port-alive (port)
               (hide-left-mirror port sheet))
             (setf (sheet-direct-mirror sheet) nil
                   (port sheet) nil)
             (sb-ext:atomic-push (lambda ()
                                   (letf (((sheet-direct-mirror sheet) mirror)
                                          ((port sheet) port))
                                     (destroy)))
                                 (slot-value sheet 'left-mirrors))
             (destroy-left-mirrors sheet))))))

(defmethod disable-mirror :around ((port basic-port) (sheet mirrored-sheet-mixin))
  (when-port-alive (port)
    (call-next-method)))

(defmethod port-properties ((port basic-port)
                            &optional (indicator nil indicatorp))
  (if indicatorp
      (get-property port indicator)
      (slot-value port 'properties)))

(defmethod (setf port-properties) (value (port basic-port)
                                   &optional (indicator nil indicatorp))
  (if indicatorp
      (set-property port indicator value)
      (setf (slot-value port 'properties) value)))

;;; This function determines the sheet to which the pointer event
;;; should be delivered. The right thing is not obvious:
;;;
;;; - we may assume that event-sheet is set correctly by port
;;; - we may find the innermost sheet's child and deliver to it
;;; - we may deliver event to sheet's graft and let it dispatch
;;;
;;; Third option would require a default handle-event method to call
;;; handle-event on its child under the cursor. For now we implement
;;; the second option with the innermost child. In general case we
;;; need z-ordering for both strategies. -- jd 2019-08-21
(defun compute-pointer-event-sheet (event &aux (sheet (event-sheet event)))
  ;; Traverse all descendants of EVENT's sheet which contain EVENT's
  ;; pointer position. The innermost such child that does not have a
  ;; direct mirror should be the new pointer event sheet (we do not
  ;; consider children with a direct mirror since for those EVENT's
  ;; sheet would have been the child in question).
  (labels ((rec (sheet x y)
             (if-let ((child (child-containing-position sheet x y)))
               (if (sheet-direct-mirror child)
                   sheet
                   (multiple-value-call #'rec
                     child (untransform-position
                            (sheet-transformation child) x y)))
               sheet)))
    (get-pointer-position (sheet event)
      (rec sheet x y))))

(defun sheets-below-graft (sheet)
  "SHEET and its ancestors without the graft, innermost first."
  (loop for ancestor = sheet then (sheet-parent ancestor)
        until (or (null ancestor) (graftp ancestor))
        collect ancestor))

;;; Function is responsible for making a copy of an immutable event
;;; and adjusting its coordinates to be in the target-sheet
;;; coordinates. Optionally it may change event's class.
(defun dispatch-event-copy (target-sheet event &optional new-class
                            &aux (sheet (event-sheet event)))
  (if (and (eql target-sheet sheet)
           (or (null new-class)
               (eql new-class (class-of event))))
      (dispatch-event sheet event)
      (let* ((event-class (if (null new-class)
                              (class-of event)
                              (find-class new-class)))
             (new-event (shallow-copy-object event event-class)))
        (when (typep new-event 'pointer-event)
          (get-pointer-position (target-sheet new-event)
            (setf (slot-value new-event 'sheet-x) x
                  (slot-value new-event 'sheet-y) y)
            (unless (eq (sheet-mirrored-ancestor sheet)
                        (sheet-mirrored-ancestor target-sheet))
              (setf (values (slot-value new-event 'x) (slot-value new-event 'y))
                    (transform-position (sheet-native-transformation target-sheet)
                                        x y)))))
        (setf (slot-value new-event 'sheet) target-sheet)
        (dispatch-event target-sheet new-event))))

;;; Synthesizing the pointer motion event (a portable method).
(defmethod synthesize-pointer-motion-event ((port basic-port) (pointer pointer)
                                            &optional sheet)
  (orf sheet (pointer-sheet pointer) (find-graft :port port))
  (multiple-value-bind (screen-x screen-y) (pointer-screen-position pointer)
    (when screen-x
      (let* ((sheets (sheet-ancestry (sheet-mirrored-ancestor sheet)))
             (graft (first (last sheets))))
        (unless (graftp graft)
          (setf graft (find-graft :port port)
                sheet graft
                sheets (list graft)))
        (multiple-value-bind (graft-x graft-y)
            (untransform-position (sheet-native-transformation graft) screen-x screen-y)
          (multiple-value-bind (x y)
              (untransform-position (ancestry-transformation sheets graft) graft-x graft-y)
            (make-instance 'pointer-motion-event
                           :sheet sheet
                           :pointer pointer
                           :modifier-state (port-modifier-state port)
                           :button-state (pointer-button-state pointer)
                           :x x :y y)))))))

;;; Synthesizing and dispatching boundary events
;;;
;;; PORT only generates boundary-events for mirrored sheets. For
;;; sheets without a mirror, we must synthesize boundary-events.
;;;
;;; This function works in two phases:
;;;
;;; 1) Retrieve the current pointer sheet of PORT and compute a new
;;;    pointer sheet for PORT. This has to be done differently,
;;;    depending on whether EVENT is an enter, exit or any other kind
;;;    of event.
;;;
;;; 2) Based on the old and new pointer sheets, synthesize and
;;;    dispatch boundary events and potentially dispatch EVENT.
;;;
;;; In the first phase, if EVENT is not an exit event, the new port
;;; pointer sheet is the innermost unmirrored child containing the
;;; pointer position of EVENT. If EVENT is an exit event, the new
;;; pointer sheet is the parent of the sheet of EVENT or NIL if the
;;; parent is a graft.
;;;
;;; In the second phase, exit and enter events are synthesized and
;;; dispatched based on the old and new pointer sheet of PORT (both
;;; can be NIL). If EVENT is an enter or exit event, it is dispatched
;;; as part of this process.
(defun synthesize-boundary-events (port event)
  (let* ((event-sheet (event-sheet event))
         (pointer (pointer-event-pointer event))
         (old-pointer-sheet (pointer-sheet pointer))
         (new-pointer-sheet old-pointer-sheet)
         (dispatch-event-p nil))
    ;; First phase: compute new pointer sheet for PORT.
    (flet ((update-pointer-sheet (new-sheet)
             (unless (or (eql old-pointer-sheet new-sheet)
                         (and (port-grabbed-sheet port) (null new-sheet)))
               (with-port-locked (port)
                 (setf (pointer-sheet pointer)
                       (unless (and new-sheet (in-closed-window-p new-sheet))
                         new-sheet)))
               (setf new-pointer-sheet new-sheet))))
      (typecase event
        ;; Ignore grab-enter and ungrab-leave boundary events.
        ((or pointer-grab-enter-event pointer-ungrab-leave-event))
        ;; For enter events, update PORT's pointer sheet to the
        ;; innermost child of EVENT's sheet containing EVENT's pointer
        ;; position. Mark EVENT to be dispatched together with
        ;; synthesize events.
        (pointer-enter-event
         ;; Only perform the update and dispatch EVENT if either
         ;; 1) EVENT is not a POINTER-UNGRAB-ENTER-EVENT
         ;; 2) EVENT is a POINTER-UNGRAB-ENTER-EVENT and its sheet is
         ;;    not an ancestor of the old pointer sheet (i.e. ensure
         ;;    that processing EVENT does not re-enter any sheets)
         (when (or (not (typep event 'pointer-ungrab-enter-event))
                   (not (and old-pointer-sheet
                             (sheet-ancestor-p old-pointer-sheet event-sheet))))
           (update-pointer-sheet (compute-pointer-event-sheet event))
           (setf dispatch-event-p t)))
        ;; For exit events, update PORT's pointer sheet to the parent
        ;; of EVENT's sheet, or NIL if that parent is a graft. Mark
        ;; EVENT to be dispatched together with synthesize events.
        (pointer-exit-event
         ;; Only perform the update and dispatch EVENT if either
         ;; 1) EVENT is not a POINTER-GRAB-ENTER-EVENT
         ;; 2) EVENT is a POINTER-GRAB-ENTER-EVENT and the old pointer
         ;;    sheet is an ancestor of its sheet (i.e. ensure that
         ;;    processing EVENT only exits sheets that are currently
         ;;    on the (imaginary) stack of entered sheets).
         (when (or (not (typep event 'pointer-grab-leave-event))
                   (and old-pointer-sheet
                        (sheet-ancestor-p event-sheet old-pointer-sheet)))
           (when (and event-sheet old-pointer-sheet)
             (let ((parent (sheet-parent event-sheet)))
               (update-pointer-sheet (if (graftp parent) nil parent))))
           (setf dispatch-event-p t)))
        ;; For non-boundary events, update PORT's pointer sheet to the
        ;; innermost child of EVENT's sheet containing EVENT's pointer
        ;; position (like for enter events). However, do not dispatch
        ;; EVENT (will be done elsewhere).
        (otherwise
         ;; While a button is down, a window gets events for positions
         ;; outside of it. Such an event does not enter a sheet again
         ;; after the pointer has left all sheets.
         (when (or old-pointer-sheet
                   (region-contains-position-p (sheet-region event-sheet)
                                               (pointer-event-x event)
                                               (pointer-event-y event)))
           (update-pointer-sheet (compute-pointer-event-sheet event))))))

    ;; Second phase: synthesize and dispatch boundary events.
    (flet ((should-synthesize-for-sheet-p (sheet)
             (or (and dispatch-event-p
                      (eq sheet event-sheet))
                 (not (sheet-direct-mirror sheet))))
           (synthesize-enter (sheet)
             (dispatch-event-copy sheet event 'pointer-enter-event))
           (synthesize-exit (sheet)
             (dispatch-event-copy sheet event 'pointer-exit-event)))
      (let* ((old-sheets (sheets-below-graft old-pointer-sheet))
             (new-sheets (sheets-below-graft new-pointer-sheet))
             (common-ancestor (find-if (lambda (sheet) (member sheet new-sheets))
                                       old-sheets)))
        ;; Distribute exit events for OLD-POINTER-SHEET and its
        ;; non-direct-mirrored ancestors (innermost first).
        (dolist (sheet (ldiff old-sheets (member common-ancestor old-sheets)))
          (when (should-synthesize-for-sheet-p sheet)
            (synthesize-exit sheet)))
        ;; Distribute enter events for NEW-POINTER-SHEET and its
        ;; non-direct-mirrored ancestors (innermost last).
        (dolist (sheet (reverse (ldiff new-sheets (member common-ancestor new-sheets))))
          (when (should-synthesize-for-sheet-p sheet)
            (synthesize-enter sheet)))))
    new-pointer-sheet))

(defmethod distribute-event ((port basic-port) event)
  (dispatch-event (event-sheet event) event))

;;; Keys can arrive before either frame reads its queue, and the frames can read in any order.
(defmethod distribute-event :before ((port basic-port) (event window-manager-focus-event))
  (let ((window (event-sheet event)))
    (with-port-locked (port)
      (when (and (typep window 'top-level-sheet-mixin) (sheet-grafted-p window))
        (setf (port-keyboard-here-p port) t
              (port-pending-window port) window)))))

(defmethod distribute-event ((port basic-port) (event window-manager-unfocus-event))
  (when-let* ((sheet (with-port-locked (port)
                       (setf (port-keyboard-here-p port) nil)
                       (port-keyboard-input-focus port)))
              (window (get-top-level-sheet sheet)))
    (dispatch-event-copy window event)))

(defun key-event-target (port event)
  (let ((sheet (event-sheet event)))
    (if-let ((window (get-top-level-sheet sheet)))
      (window-keyboard-input-target port window)
      (or (keyboard-input-target port) sheet))))

(defun take-key-holder (port code)
  "The sheet that got the last press of the key CODE and no release yet."
  (with-port-locked (port)
    (prog1 (gethash code (port-key-holders port))
      (remhash code (port-key-holders port)))))

(defun key-held-p (port code)
  "Whether a sheet got a press of the key CODE and no release yet."
  (with-port-locked (port)
    (nth-value 1 (gethash code (port-key-holders port)))))

(defun release-key-elsewhere (holder target event)
  "HOLDER got the press that EVENT repeats, and TARGET gets the repeat."
  (when (and holder (not (eq holder target)) (keyboard-event-repeat-p event))
    (dispatch-event holder
                    (make-instance 'key-release-event
                                   :sheet holder
                                   :timestamp (event-timestamp event)
                                   :modifier-state (event-modifier-state event)
                                   :key-code (keyboard-event-key-code event)
                                   :key-name (keyboard-event-key-name event)
                                   :key-character (keyboard-event-character event)))))

(defmethod distribute-event ((port basic-port) (event key-press-event))
  (let* ((code (keyboard-event-key-code event))
         (target (key-event-target port event)))
    (release-key-elsewhere (take-key-holder port code) target event)
    (with-port-locked (port)
      (setf (gethash code (port-key-holders port)) target))
    (dispatch-event-copy target event)))

(defmethod distribute-event ((port basic-port) (event key-release-event))
  (dispatch-event-copy (or (take-key-holder port (keyboard-event-key-code event))
                           (key-event-target port event))
                       event))

(defmethod handle-event ((sheet top-level-sheet-mixin)
                         (event window-manager-focus-event))
  (when-let ((port (port sheet)))
    (when (focus-sheet port nil sheet)
      (update-keyboard-ime port sheet))))

(defmethod handle-event ((sheet top-level-sheet-mixin)
                         (event window-manager-unfocus-event))
  (when-let ((port (port sheet)))
    (focus-sheet port nil)))

(defun other-button-held-p (event)
  "Whether a button is held after EVENT, apart from the one that EVENT is about."
  (/= 0 (logandc2 (pointer-button-state event) (pointer-event-button event))))

(defun forget-pressed-sheet (port window)
  "The release may never come when WINDOW is hidden."
  (when-let ((pressed-sheet (port-pressed-sheet port)))
    (when (sheet-ancestor-p pressed-sheet window)
      (setf (port-pressed-sheet port) nil))))

(defmethod distribute-event :before ((port basic-port) (event window-unmap-event))
  (forget-pressed-sheet port (event-sheet event)))

(defmethod distribute-event :before ((port basic-port) (event window-manager-iconify-event))
  (forget-pressed-sheet port (event-sheet event)))

;;; In the most general case we can't tell whether all sheets are mirrored or
;;; not. So this default method for pointer-events operates under the
;;; assumption that we must deliver events to sheets which doesn't have a
;;; mirror and that the sheet grabbing, pressing and input focusing is
;;; implemented locally. -- jd 2019-08-21
(defmethod distribute-event ((port basic-port) (event pointer-event))
  ;; When we receive pointer event we need to take into account
  ;; unmirrored sheets and grabbed/pressed sheets.
  ;;
  ;; - Grabbed sheet steals all pointer events, but the last release ends the press
  ;; - Pressed sheet receives replicated motion events
  ;; - Pressing/releasing the button assigns pressed-sheet
  ;; - Pressing the button sends the focus event
  ;; - Pointer motion may result in synthesized boundary events
  ;; - Events are delivered to the innermost child of the sheet
  (flet ((update-pointer-cursor (cursor-sheet)
           (when cursor-sheet
             (let* ((event-sheet (event-sheet event))
                    (old-pointer-cursor
                      (port-lookup-current-pointer-cursor port event-sheet))
                    (new-pointer-cursor
                      (sheet-pointer-cursor-now port cursor-sheet)))
               (unless (eql old-pointer-cursor new-pointer-cursor)
                 (set-sheet-pointer-cursor port event-sheet new-pointer-cursor))))))
    (when-let ((grabbed-sheet (port-grabbed-sheet port)))
      (unless (sheetp grabbed-sheet)
        (setf grabbed-sheet (synthesize-boundary-events port event)))
      (when (sheetp grabbed-sheet)
        (update-pointer-cursor grabbed-sheet)
        (unless (typep event 'pointer-boundary-event)
          (dispatch-event-copy grabbed-sheet event)))
      (when (and (typep event 'pointer-button-release-event)
                 (not (other-button-held-p event)))
        (setf (port-pressed-sheet port) nil))
      (return-from distribute-event))
    ;; Synthesize boundary events and update the port-pointer-sheet.
    (let ((pressed-sheet (port-pressed-sheet port))
          (pointer-sheet (synthesize-boundary-events port event)))
      ;; Set the pointer cursor.
      (update-pointer-cursor (or pressed-sheet pointer-sheet))
      ;; Handle some events specially.
      (typecase event
        ;; Pressing the pointer button over a sheet makes a sheet pressed and
        ;; focused. The first button that is held assigns the pressed sheet, also
        ;; when the release of an earlier press was lost. The event for focusing
        ;; the sheet is always dispatched.
        (pointer-button-press-event
         (when (or (null pressed-sheet) (not (other-button-held-p event)))
           (setf (port-pressed-sheet port) pointer-sheet))
         (when pointer-sheet
           (dispatch-event-copy pointer-sheet event 'window-manager-focus-event)))
        ;; Releasing the last button sets the pressed sheet to NIL without
        ;; changing the focus.
        (pointer-button-release-event
         (when pressed-sheet
           (unless (eql pressed-sheet pointer-sheet)
             (dispatch-event-copy pressed-sheet event))
           (unless (other-button-held-p event)
             (setf (port-pressed-sheet port) nil))))
        ;; Boundary events are dispatched in SYNTHESIZE-BOUNDARY-EVENTS.
        (pointer-boundary-event
         (return-from distribute-event))
        ;; Unless pressed sheet is already a target of the motion event,
        ;; event is duplicated and dispatched to it.
        (pointer-motion-event
         (when (and pressed-sheet (not (eql pressed-sheet pointer-sheet)))
           (dispatch-event-copy pressed-sheet event))))
      ;; Distribute event to the innermost child (may be none).
      (when pointer-sheet
        (dispatch-event-copy pointer-sheet event)))))

(defun map-over-ports (function)
  (mapc function *all-ports*))

(defun port-io-loop (port)
  (loop while (port-alive-p port)
        do (with-simple-restart
               (restart-event-loop "Restart CLIM's I/O loop.")
             (loop while (port-alive-p port)
                   do (block next-event
                        (handler-bind ((port-is-terminated
                                         (lambda (condition)
                                           (when (eq (port-is-terminated-port condition) port)
                                             (return-from next-event)))))
                          (process-next-event port)))))))

(defmethod restart-port ((port basic-port))
  (when-let ((process (port-event-process port)))
    (when (process-state process)
      (destroy-process process))
    (setf (port-event-process port) nil))
  (when *multiprocessing-p*
    (setf (port-event-process port)
          (clim-sys:make-process
           (lambda ()
             (port-io-loop port)
             (when-let ((closer (port-closer port)))
               (funcall closer)))
           :name (format nil "~A's I/O process." port))))
  t)

(defgeneric port-processes (port)
  (:documentation "The processes without which the sheets of PORT cannot be closed.")
  (:method ((port basic-port))
    (when-let ((process (port-event-process port)))
      (list process))))

(defvar *port-release-seconds* 2
  "How long DESTROY-PORT waits for the processes that run sheets of the port.")

(defun wait-for-port-sheets (port)
  "Release the sheets of PORT and wait until no process runs any, but not for the current one."
  (loop with deadline = (clock-deadline *port-release-seconds*)
        with sheets = '()
        with processes = '()
        do (setf (values sheets processes) (release-port-sheets port nil sheets))
        while (and sheets
                   (port-alive-p port)
                   (not (member (current-process) processes))
                   (not (member (current-process) (port-processes port)))
                   (< (clock-time) deadline))
        do (sleep 1/100)))

;;; The sheets are closed while the connection still works. A process that did not leave in time
;;; then finds a dead port, whose requests do nothing, and no closed connection.
(defmethod destroy-port :around ((port basic-port))
  (cond ((with-port-locked (port)
           (not (shiftf (port-destroyed-p port) t)))
         (forget-port port)
         (wait-for-port-sheets port)
         (terminate-port port (make-condition 'port-is-destroyed))
         (release-port-sheets port nil)
         (cond ((eq (port-event-process port) (current-process))
                (setf (port-closer port) (lambda () (call-next-method)))
                t)
               (t
                (stop-event-process port)
                (call-next-method))))
        (t t)))

(defgeneric wake-event-process (port)
  (:documentation "Make PROCESS-NEXT-EVENT return in the event process of PORT, which has ended.
Return NIL if that is not possible.")
  (:method ((port basic-port))
    nil))

(defun stop-event-process (port)
  "End the event process of PORT, unless it is the current one, before the connection is closed."
  (when-let ((process (port-event-process port)))
    (unless (eq process (current-process))
      (when (and (process-state process) (wake-event-process port))
        (sb-thread:join-thread process :timeout *port-release-seconds* :default nil))
      (when (process-state process)
        (destroy-process process))
      (sb-thread:join-thread process :timeout *port-release-seconds* :default nil))
    (setf (port-event-process port) nil)))

(defmethod destroy-port ((port basic-port))
  t)

(defun quiet-port (port)
  "End PORT, but leave its sheets to the processes that use them. Their requests do nothing then."
  (setf (port-destroyed-p port) t)
  (terminate-port port (make-condition 'port-is-destroyed))
  (stop-event-process port))

;;; Graft

(defmethod make-graft
    ((port basic-port) &key (orientation :default) (units :device))
  (make-instance 'graft :port port :mirror nil
                        :orientation orientation :units units))

(defmethod map-over-grafts (function (port basic-port))
  (map nil function (port-grafts port)))

(defun existing-graft (port orientation units)
  (map-over-grafts (lambda (graft)
                     (when (and (eq orientation (graft-orientation graft))
                                (eq units (graft-units graft)))
                       (return-from existing-graft graft)))
                   port)
  nil)

(defmethod make-graft :around ((port basic-port) &key orientation units reuse)
  ;; The backend may wait for the display thread, which can need the port lock.
  ;; Only publish the winner. Readers never see a change to an existing list.
  (let ((graft (call-next-method)))
    (with-port-locked (port)
      (or (and reuse (existing-graft port orientation units))
          (progn (push graft (port-grafts port)) graft)))))

(defun find-graft (&key (port nil)
                     (server-path *default-server-path*)
                     (orientation :default)
                     (units :device))
  (when (null port)
    (setq port (find-port :server-path server-path)))
  (or (existing-graft port orientation units)
      (make-graft port :orientation orientation :units units :reuse t)))

(defmethod port-modifier-state ((port basic-port))
  +no-key+)

(defmethod port-force-output ((port basic-port))
  (values))

(defmethod port-force-output :around ((port basic-port))
  (when-port-alive (port)
    (call-next-method)))

(defun call-if-medium-is-connected (medium function)
  (let ((port (port medium)))
    (if port
        (when-port-alive (port)
          (funcall function))
        (funcall function))))

(defmacro when-medium-is-connected ((medium) &body body)
  "Evaluate BODY, unless the port of MEDIUM has ended. Return no values if it ends meanwhile."
  (with-gensyms (connected)
    `(flet ((,connected () ,@body))
       (declare (dynamic-extent (function ,connected)))
       (call-if-medium-is-connected ,medium (function ,connected)))))

(defmethod medium-finish-output :around ((medium basic-medium))
  (call-if-medium-is-connected medium #'call-next-method))

(defmethod medium-force-output :around ((medium basic-medium))
  (call-if-medium-is-connected medium #'call-next-method))

;;; Design decision: Recursive grabs are a no-op.

(defmethod port-grab-pointer ((port basic-port) pointer sheet &key multiple-window)
  (declare (ignore pointer sheet multiple-window))
  nil)

(defmethod port-grab-pointer :around ((port basic-port) pointer sheet &key multiple-window)
  (declare (ignore pointer))
  (unless (port-grabbed-sheet port)
    (when (call-next-method)
      (setf (port-grabbed-sheet port)
            (if multiple-window
                t
                sheet)))))

(defmethod port-ungrab-pointer ((port basic-port) pointer sheet)
  (declare (ignore pointer sheet))
  nil)

(defmethod port-ungrab-pointer :around ((port basic-port) pointer sheet)
  (declare (ignore pointer sheet))
  (when (port-grabbed-sheet port)
    (setf (port-grabbed-sheet port) nil)
    (when-port-alive (port)
      (call-next-method))))

(defun invoke-with-pointer-grabbed (cont port sheet &key pointer multiple-window)
  "Call CONT while SHEET has the pointer. The debugger runs without the grab. Inside of
another grab, that one stays."
  (let* ((port (or port (port sheet)))
         (pointer (or pointer (port-pointer port)))
         (outer-hook sb-ext:*invoke-debugger-hook*))
    (labels ((grab ()
               (port-grab-pointer port pointer sheet :multiple-window multiple-window))
             (ungrab ()
               (port-ungrab-pointer port pointer sheet))
             (debug-without-grab (condition hook)
               (declare (ignore hook))
               (ungrab)
               (unwind-protect
                    (let ((sb-ext:*invoke-debugger-hook* outer-hook))
                      (invoke-debugger condition))
                 (when (eq (port sheet) port)
                   (when-port-alive (port)
                     (grab))))))
      (when (or (port-grabbed-sheet port)
                (not (let ((*error-output* (error-output-outside)))
                       (or (grab) (warn "Port ~A failed to grab a pointer." port)))))
        (return-from invoke-with-pointer-grabbed (funcall cont)))
      (unwind-protect
           (let ((sb-ext:*invoke-debugger-hook* #'debug-without-grab))
             (funcall cont))
        (ungrab)))))

(defmacro with-pointer-grabbed ((sheet &rest options) &body body)
  (with-gensyms (cont)
    `(flet ((,cont () ,@body))
       (declare (dynamic-extent (function ,cont)))
       (invoke-with-pointer-grabbed (function ,cont) nil ,sheet ,@options))))

(defmethod set-sheet-pointer-cursor ((port basic-port) sheet cursor)
  (declare (ignore sheet cursor))
  nil)

(defmethod set-sheet-pointer-cursor :before ((port basic-port) sheet cursor)
  (setf (gethash sheet (port-cursors port)) cursor))

(defmethod port-set-pointer-cursor ((port basic-port) pointer cursor)
  (when-let* ((sheet (pointer-sheet pointer))
              (window (sheet-mirrored-ancestor sheet)))
    (set-sheet-pointer-cursor port window cursor))
  cursor)

(defmethod port-lookup-current-pointer-cursor ((port basic-port) sheet)
  (gethash sheet (port-cursors port)))

(defmethod port-lookup-sheet-pointer-cursor ((port basic-port) sheet)
  (or (sheet-pointer-cursor sheet)
      (if-let ((parent (sheet-parent sheet)))
        (port-lookup-sheet-pointer-cursor port parent)
        (pointer-cursor (port-pointer port)))))

(defun sheet-pointer-cursor-now (port sheet)
  "The cursor for the pointer over SHEET, or anywhere if SHEET has grabbed it."
  (or (and (eq sheet (port-grabbed-sheet port))
           (sheet-grabbed-pointer-cursor sheet))
      (port-lookup-sheet-pointer-cursor port sheet)))

(defun port-refresh-current-pointer-cursor (port pointer)
  (when-let* ((event (synthesize-pointer-motion-event port pointer))
              (esheet (event-sheet event))
              (msheet (sheet-mirrored-ancestor esheet)))
    (let* ((grabbed-sheet (port-grabbed-sheet port))
           (cursor-sheet (if (sheetp grabbed-sheet) grabbed-sheet esheet))
           (old-cursor (port-lookup-current-pointer-cursor port msheet))
           (new-cursor (sheet-pointer-cursor-now port cursor-sheet)))
      (unless (eql old-cursor new-cursor)
        (set-sheet-pointer-cursor port msheet new-cursor)))))

(defmethod note-sheet-degrafted-internal :after ((port basic-port) (sheet basic-sheet))
  (when (eq sheet (port-pressed-sheet port))
    (setf (port-pressed-sheet port) nil)))

(defmethod note-sheet-degrafted-internal :after
    ((port basic-port) (window top-level-sheet-mixin))
  "Forget the sheets of a closed WINDOW, which would keep its frame from being collected."
  (flet ((in-window-p (sheet)
           (and sheet
                (or (eq sheet (focused-sheet window))
                    (sheet-ancestor-p sheet window)))))
    (with-port-locked (port)
      (when (in-window-p (port-focused-sheet port))
        (setf (port-focused-sheet port) nil))
      (when (eq window (port-pending-window port))
        (setf (port-pending-window port) nil))
      (dohash ((code holder) (port-key-holders port))
        (when (in-window-p holder)
          (remhash code (port-key-holders port))))
      (when-let ((pointer (port-pointer port)))
        (when (in-window-p (pointer-sheet pointer))
          (setf (pointer-sheet pointer) nil))))))

(defmethod destroy-mirror :after ((port basic-port) sheet)
  (remhash sheet (port-cursors port)))

;;; IME
(defgeneric sheet-wants-key-events-p (sheet)
  (:documentation "Whether SHEET gets a press and a release also for a key that comes as text. The
text follows its press. A sheet that takes its text from both gets each letter twice.")
  (:method (sheet)
    (declare (ignore sheet))
    nil))

(defgeneric port-discard-composition (port)
  (:documentation "Give up the text that an input method has begun and not finished. The sheet that
showed it gets an empty WINDOW-IME-PREEDIT-EVENT.")
  (:method (port)
    (declare (ignore port))
    nil))

(defgeneric set-mirror-ime (port sheet enabled-p)
  (:method (port sheet enabled-p)
    (setf (ime-enabled-p port) enabled-p)
    (unless enabled-p
      (setf (ime-composing-p port) nil))))

(defgeneric set-mirror-ime-region (port sheet region)
  (:method (port sheet region)
    (when-let ((mirrored-sheet (sheet-mirrored-ancestor sheet)))
      (setf (ime-anchor-region port) region)
      region)))

(defgeneric update-sheet-ime-position (client)
  (:method (client)
    (when-let ((port (port client)))
      (set-mirror-ime-region port client +nowhere+)))

  (:documentation
   "Method to communicate new location the external IME handler should display its
controls."))
