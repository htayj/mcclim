;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;; Activities, as in CLIM 2 on Genera: several frames that one process runs,
;;; one of them at a time.
;;;

(in-package #:clim-internals)

(defvar *activity* nil)

(defclass activity (application-frame)
  ((frames :initform '() :accessor frame-manager-frames)
   (pretty-name :initarg :pretty-name :accessor frame-pretty-name)
   (process :initform nil :accessor frame-process)
   (active-frame :initarg :initial-frame :initform nil :accessor activity-active-frame)
   (auto-select :initarg :auto-select :initform nil :accessor activity-auto-select)
   (frame-manager :initarg :frame-manager :reader frame-manager)
   (event-queue :initform (make-instance 'concurrent-queue :port nil)
                :reader activity-event-queue)
   (input-buffer :initform (make-instance 'concurrent-queue :port nil)
                 :reader frame-input-buffer)))

(defmethod initialize-instance :after ((activity activity) &key)
  (unless (slot-boundp activity 'frame-manager)
    (setf (slot-value activity 'frame-manager) (find-frame-manager)))
  (unless (slot-boundp activity 'pretty-name)
    (setf (frame-pretty-name activity)
          (string-capitalize (substitute #\space #\- (string (frame-name activity)))))))

(defmethod frame-name ((activity activity))
  (type-of activity))

(defclass activity-frame (standard-application-frame)
  ((activity :initarg :activity :initform nil :accessor frame-activity)))

(defmethod initialize-instance :after ((frame activity-frame) &key activity)
  (unless activity
    (error "The activity frame ~S requires an activity" frame)))

(defmethod frame-event-queue ((frame activity-frame))
  (if-let ((activity (frame-activity frame)))
    (values (activity-event-queue activity) nil)
    (call-next-method)))

(defmethod frame-runnable-p ((frame activity-frame))
  (or (call-next-method)
      (and *activity*
           (eq *activity* (frame-activity frame))
           (null (frame-process frame)))))

(defgeneric start-initial-application-frame (activity))

(defgeneric start-application-frame (activity frame-name &rest frame-options)
  (:method ((activity activity) frame-name &rest frame-options)
    (let ((frame (apply #'make-application-frame frame-name
                        :activity activity
                        :frame-input-buffer (frame-input-buffer activity)
                        :frame-manager (frame-manager activity)
                        frame-options)))
      (enable-frame frame)
      (push frame (frame-manager-frames activity))
      frame)))

(defun run-active-frame ()
  "Leave the top level of the frame that runs, and run the active frame of the activity."
  (throw 'run-active-frame nil))

(defun remove-activity-frame (activity frame)
  (disable-frame frame)
  (alexandria:removef (frame-manager-frames activity) frame)
  (setf (frame-activity frame) nil)
  (when (eq frame (activity-active-frame activity))
    (setf (activity-active-frame activity) nil)))

(defgeneric stop-application-frame (activity frame)
  (:method ((activity activity) (frame activity-frame))
    (remove-activity-frame activity frame)
    (when (eq activity *activity*)
      (run-active-frame))))

(defun select-activity-active-frame (activity frame)
  (setf (activity-active-frame activity) frame)
  (when (eq activity *activity*)
    (run-active-frame)))

(defgeneric activity-quit (activity)
  (:method ((activity activity))
    (dolist (frame (frame-manager-frames activity))
      (remove-activity-frame activity frame))
    (frame-exit activity)))

(defgeneric destroy-activity (activity)
  (:method ((activity activity))
    (mapc #'destroy-frame (copy-list (frame-manager-frames activity)))))

(defmethod frame-exit ((activity activity))
  (signal 'frame-exit :frame activity))

(defun activity-next-frame (activity)
  (or (activity-active-frame activity)
      (and (activity-auto-select activity)
           (setf (activity-active-frame activity)
                 (first (frame-manager-frames activity))))))

(defun run-activity-frames (activity)
  (if (frame-manager-frames activity)
      (progn
        (mapc #'enable-frame (frame-manager-frames activity))
        (setf (activity-active-frame activity) (first (frame-manager-frames activity))))
      (setf (activity-active-frame activity) (start-initial-application-frame activity)))
  (unwind-protect
       (loop with *activity* = activity
             for frame = (activity-next-frame activity)
             while frame
             do (catch 'run-active-frame
                  (run-frame-top-level frame)
                  (when (frame-activity frame)
                    (remove-activity-frame activity frame))))
    (mapc #'disable-frame (frame-manager-frames activity))))

;;; This does not call the next method, which runs the top level of one frame.
(defmethod run-frame-top-level :around ((activity activity) &key)
  (when (frame-process activity)
    (error "~S runs already in ~S." activity (frame-process activity)))
  (block nil
    (handler-bind ((frame-exit (lambda (condition)
                                 (when (eq activity (frame-exit-frame condition))
                                   (return nil)))))
      (with-simple-restart (exit-frame "Exit ~A" (frame-pretty-name activity))
        (letf (((frame-process activity) (current-process))
               ((queue-port (activity-event-queue activity))
                (port (frame-manager activity))))
          (run-activity-frames activity)))))
  nil)

(defgeneric activity-frame-window-select (frame)
  (:documentation "Called when the window manager gives the focus to the window of FRAME.")
  (:method ((frame activity-frame))
    (let ((activity (frame-activity frame)))
      (when (and activity
                 (activity-auto-select activity)
                 (when-let ((active (activity-active-frame activity)))
                   (frame-reading-command-p active)))
        (select-activity-active-frame activity frame))))
  (:method :around ((frame activity-frame))
    (let ((activity (frame-activity frame)))
      (unless (and activity (eq frame (activity-active-frame activity)))
        (call-next-method)))))

(defgeneric activity-frame-window-close (frame)
  (:documentation "Called when the window manager closes the window of FRAME.")
  (:method ((frame activity-frame))
    (when-let ((activity (frame-activity frame)))
      (stop-application-frame activity frame))))

(defmethod handle-event ((pane top-level-sheet-pane) (event window-manager-focus-event))
  (call-next-method)
  (when (typep (pane-frame pane) 'activity-frame)
    (activity-frame-window-select (pane-frame pane))))

(defmethod handle-event :around
    ((pane top-level-sheet-pane) (event window-manager-delete-event))
  (let ((frame (pane-frame pane)))
    (if (and (typep frame 'activity-frame) (frame-activity frame))
        (activity-frame-window-close frame)
        (call-next-method))))
