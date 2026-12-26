(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.activities
  :in :mcclim.ledger)

(defvar *activity-log* '())
(defvar *activity-plan* '())

(defun activity-note (&rest event)
  (push event *activity-log*))

(defclass planned-activity (activity) ())

(defun planned-top-level (frame)
  (activity-note :top (frame-tag frame) (eq frame *application-frame*)
                 (frame-state frame))
  (alexandria:if-let ((step (pop *activity-plan*)))
    (funcall step)
    (frame-exit *activity*))
  (activity-note :returned (frame-tag frame)))

(define-application-frame planned-frame (activity-frame)
  ((tag :initarg :tag :reader frame-tag))
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil))
  (:layouts (default canvas))
  (:top-level (planned-top-level)))

(defmethod start-initial-application-frame ((activity planned-activity))
  (is (null *activity*))
  (activity-note :start-initial)
  (start-application-frame activity 'planned-frame :tag 1))

(defun activity-tags ()
  (mapcar #'frame-tag (climi::frame-manager-frames *activity*)))

(defun activity-frame-tagged (tag)
  (find tag (climi::frame-manager-frames *activity*) :key #'frame-tag))

(defun start-tagged-frame (tag)
  (start-application-frame *activity* 'planned-frame :tag tag))

(defun run-planned-activity (initargs &rest plan)
  "Returns what happened, and the tags of the frames that were left."
  (let* ((port (find-port :server-path '(:null)))
         (activity (apply #'make-instance 'planned-activity
                          :frame-manager (find-frame-manager :port port) initargs))
         (*activity-log* '())
         (*activity-plan* plan))
    (unwind-protect
         (progn
           (activity-note :value (run-frame-top-level activity))
           (list (reverse *activity-log*)
                 (mapcar #'frame-tag (climi::frame-manager-frames activity))
                 (mapcar #'frame-state (climi::frame-manager-frames activity))))
      (destroy-port port))))

(defmacro planned (initargs &body steps)
  `(run-planned-activity ',initargs
                         ,@(loop for step in steps collect `(lambda () ,step))))

(test ledger.activities.initial-frame
  "The activity starts its first frame, and leaves it disabled at the end."
  (is (equal '(((:start-initial) (:top 1 t :enabled) (:value nil)) (1) (:disabled))
             (planned ()))))

(test ledger.activities.names
  (let ((activity (make-instance 'planned-activity :frame-manager nil)))
    (is (string= "Planned Activity" (frame-pretty-name activity)))
    (is (typep activity 'application-frame)))
  (is (string= "Zork" (frame-pretty-name (make-instance 'activity :pretty-name "Zork"
                                                                  :frame-manager nil))))
  (signals error (make-application-frame 'planned-frame :tag 1)))

(test ledger.activities.select
  "Selecting a frame leaves the top level of the one that runs."
  (is (equal '(((:start-initial) (:top 1 t :enabled) (:top 2 t :enabled)
                (:top 1 t :enabled) (:value nil))
               (2 1) (:disabled :disabled))
             (planned ()
               (progn (start-tagged-frame 2)
                      (select-activity-active-frame *activity* (activity-frame-tagged 2)))
               (select-activity-active-frame *activity* (activity-frame-tagged 1))))))

(test ledger.activities.start
  "Starting a frame shows it and does not select it."
  (is (equal '(:started :enabled t (2 1) 1)
             (find :started
                   (first (planned ()
                            (let ((frame (start-tagged-frame 2)))
                              (activity-note :started (frame-state frame)
                                             (eq *activity* (frame-activity frame))
                                             (activity-tags)
                                             (frame-tag *application-frame*))
                              (frame-exit *activity*))))
                   :key #'first))))

(test ledger.activities.stop-other
  "Stopping another frame starts the top level of the active frame again."
  (is (equal '(((:start-initial) (:top 1 t :enabled) (:top 1 t :enabled) (:value nil))
               (1) (:disabled))
             (planned ()
               (progn (start-tagged-frame 2)
                      (stop-application-frame *activity* (activity-frame-tagged 2)))))))

(test ledger.activities.stop-active
  "Without :AUTO-SELECT the activity ends with its active frame."
  (is (equal '(((:start-initial) (:top 1 t :enabled) (:value nil)) (2) (:disabled))
             (planned ()
               (progn (start-tagged-frame 2)
                      (stop-application-frame *activity* *application-frame*)))))
  (is (equal '(((:start-initial) (:top 1 t :enabled) (:top 2 t :enabled) (:value nil))
               (2) (:disabled))
             (planned (:auto-select t)
               (progn (start-tagged-frame 2)
                      (stop-application-frame *activity* *application-frame*)))))
  (is (equal '(((:start-initial) (:top 1 t :enabled) (:value nil)) () ())
             (planned (:auto-select t)
               (stop-application-frame *activity* *application-frame*)))))

(test ledger.activities.frame-exit
  "A frame that exits, or whose top level returns, is stopped."
  (flet ((expected (&rest returned)
           `(((:start-initial) (:top 1 t :enabled) ,@returned
              (:top 2 t :enabled) (:value nil))
             (2) (:disabled))))
    (is (equal (expected)
               (planned (:auto-select t)
                 (progn (start-tagged-frame 2) (frame-exit *application-frame*)))))
    (is (equal (expected '(:returned 1))
               (planned (:auto-select t)
                 (start-tagged-frame 2))))))

(test ledger.activities.quit
  "All frames are stopped and the activity ends."
  (is (equal '(((:start-initial) (:top 1 t :enabled) (:value nil)) () ())
             (planned (:auto-select t)
               (progn (start-tagged-frame 2)
                      (start-tagged-frame 3)
                      (activity-quit *activity*))))))

(test ledger.activities.window-manager
  "Closing the window of a frame stops it. The focus selects only while a command is read."
  (is (equal '(((:start-initial) (:top 1 t :enabled) (:top 1 t :enabled) (:value nil))
               (1) (:disabled))
             (planned (:auto-select t)
               (progn (start-tagged-frame 2)
                      (let ((sheet (frame-top-level-sheet (activity-frame-tagged 2))))
                        (handle-event sheet (make-instance 'window-manager-delete-event
                                                           :sheet sheet)))))))
  (is (equal '(((:start-initial) (:top 1 t :enabled) (:selected nil) (:top 2 t :enabled)
                (:value nil))
               (2 1) (:disabled :disabled))
             (planned (:auto-select t)
               (progn (start-tagged-frame 2)
                      (activity-note :selected
                                     (activity-frame-window-select (activity-frame-tagged 2)))
                      (climi::letf (((climi::frame-reading-command-p *application-frame*) t))
                        (activity-frame-window-select (activity-frame-tagged 2))))))))
