(take-results)

(defun noted-progress (note)
  (list (slot-value note 'clim-internals::numerator)
        (slot-value note 'clim-internals::denominator)))

(probe "progress.numbers"
  (call-with-parity-window
   #'(lambda (window)
       (noting-progress (window "Count" note)
         (list (noted-progress note)
               (note-progress 1 2 note)
               (noted-progress note)
               (progn (note-progress 1/4 1 note) (noted-progress note))
               (progn (note-progress 3 1 note) (noted-progress note))
               (progn (note-progress-in-phases 1 4 2 3 note) (noted-progress note))
               (progn (note-progress-in-phases 1 4 1 1 note) (noted-progress note)))))))
(probe "progress.phases.optional"
  (call-with-parity-window
   #'(lambda (window)
       (noting-progress (window "Count" note)
         (let ((*current-progress-note* note))
           (mapcar #'(lambda (arguments)
                       (apply #'note-progress-in-phases arguments)
                       (noted-progress note))
                   '((3) (1/4) (1 4) (1 4 2))))))))
(probe "progress.values"
  (call-with-parity-window
   #'(lambda (window)
       (multiple-value-list (noting-progress (window "Count") (values 1 2 3))))))
(probe "progress.names"
  (call-with-parity-window
   #'(lambda (window)
       (noting-progress (window "Outer")
         (list (progress-note-name *current-progress-note*)
               (noting-progress (window "Inner")
                 (progress-note-name *current-progress-note*))
               (setf (progress-note-name *current-progress-note*) "Changed")
               (progress-note-name *current-progress-note*))))))
(probe "progress.dolist"
  (call-with-parity-window
   #'(lambda (window)
       (let ((seen '()))
         (list (dolist-noting-progress (item '(a b c) "Items" window)
                 (push (cons item (noted-progress *current-progress-note*)) seen))
               (reverse seen)
               (dolist-noting-progress (item '() "Items" window) item)
               (dolist-noting-progress (item '(1 2) "Items" window) (return 7)))))))
(probe "progress.dotimes"
  (call-with-parity-window
   #'(lambda (window)
       (let ((seen '()))
         (list (dotimes-noting-progress (index 3 "Items" window)
                 (push (cons index (noted-progress *current-progress-note*)) seen))
               (reverse seen))))))

(defvar *activity-log* '())
(defvar *activity-plan* '())
(defvar *probed-activity* nil)
(defun activity-note (&rest event) (push event *activity-log*) nil)

(defclass probed-activity (activity) ())
(define-application-frame probed-frame (activity-frame)
  ((tag :initarg :tag :accessor frame-tag))
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil))
  (:layouts (default canvas))
  (:top-level (probed-top-level)))
(defun probed-top-level (frame)
  (activity-note :top (frame-tag frame)
                 (truth (eq frame *application-frame*))
                 (truth (eq *activity* *probed-activity*))
                 (frame-state frame))
  (let ((step (pop *activity-plan*)))
    (if step (funcall step) (frame-exit *activity*))))
(defun start-probed-frame (tag &optional (activity *activity*))
  (start-application-frame activity 'probed-frame :tag tag
                           :left 100 :top 100 :width 100 :height 100))
(defmethod start-initial-application-frame ((activity probed-activity))
  (activity-note :initial (truth *activity*))
  (start-probed-frame 1 activity))
(defun probed-frames ()
  (clim-internals::frame-manager-frames *probed-activity*))
(defun probed-frame (tag) (find tag (probed-frames) :key #'frame-tag))

(defun run-activity-plan (options &rest plan)
  (setq *activity-log* '() *activity-plan* plan)
  (call-in-activity-process
   #'(lambda ()
       (setq *probed-activity* (apply #'make-instance 'probed-activity options))
       (activity-note :value (run-frame-top-level *probed-activity*))))
  (list (reverse *activity-log*)
        (mapcar #'frame-tag (probed-frames))
        (mapcar #'frame-state (probed-frames))))

(probe "activity.initial-frame" (run-activity-plan '()))
(probe "activity.without-initial-method"
  (run-frame-top-level (make-instance 'activity)))
(probe "activity.frame-without-activity" (make-application-frame 'probed-frame :tag 1))
(probe "activity.select"
  (run-activity-plan '()
    #'(lambda ()
        (start-probed-frame 2)
        (activity-note :started (mapcar #'frame-tag (probed-frames))
                       (frame-state (probed-frame 2))
                       (truth (eq *activity* (frame-activity (probed-frame 2)))))
        (select-activity-active-frame *activity* (probed-frame 2)))
    #'(lambda () (select-activity-active-frame *activity* (probed-frame 1)))))
(probe "activity.stop-other"
  (run-activity-plan '()
    #'(lambda ()
        (start-probed-frame 2)
        (stop-application-frame *activity* (probed-frame 2)))))
(probe "activity.stop-active"
  (run-activity-plan '()
    #'(lambda ()
        (start-probed-frame 2)
        (stop-application-frame *activity* *application-frame*))))
(probe "activity.stop-active.auto-select"
  (run-activity-plan '(:auto-select t)
    #'(lambda ()
        (start-probed-frame 2)
        (stop-application-frame *activity* *application-frame*))))
(probe "activity.stop-only"
  (run-activity-plan '(:auto-select t)
    #'(lambda () (stop-application-frame *activity* *application-frame*))))
(probe "activity.frame-exit"
  (run-activity-plan '(:auto-select t)
    #'(lambda () (start-probed-frame 2) (frame-exit *application-frame*))))
(probe "activity.window-close"
  (run-activity-plan '(:auto-select t)
    #'(lambda ()
        (start-probed-frame 2)
        (activity-frame-window-close (probed-frame 2)))))
(probe "activity.quit"
  (run-activity-plan '(:auto-select t)
    #'(lambda () (start-probed-frame 2) (activity-quit *activity*))))

(take-results)
