(cl:in-package #:clim-properties)

;;; Timers of commands against a model. The steps run inside of a command, where the command of a
;;; timer has to wait. A tick is the event of the timer, handled without waiting for its time.

(defvar *timed-steps* '())
(defvar *timed-notes* '())
(defvar *timed-timer* nil)
(defvar *timed-events* '()
  "The events that the timer has scheduled, the newest first.")
(defvar *timed-command-runs-p* nil)

(define-application-frame timed-frame () ()
  (:menu-bar nil)
  (:panes (notes :application :scroll-bars nil))
  (:layouts (default notes)))

(define-timed-frame-command (com-timed-note) ()
  (push (if (or *timed-command-runs-p*
                (not (eq *application-frame* (climi::timer-frame *timed-timer*)))
                (not (eq (clim-sys:current-process) (climi::frame-process *application-frame*))))
            :runs-elsewhere
            :runs)
        *timed-notes*))

(defun timed-note-event ()
  (alexandria:when-let ((event (climi::timer-firing *timed-timer*)))
    (pushnew event *timed-events*)))

(defun timed-perform (frame step)
  (flet ((handle (event)
           (when event
             (handle-event (frame-top-level-sheet frame) event))))
    (ecase step
      (:tick (handle (first *timed-events*)))
      (:late (handle (second *timed-events*)))
      (:stop (clime:delete-timer *timed-timer*))
      (:start (climi::add-timer *timed-timer*))
      (:disable (setf (command-enabled 'com-timed-note frame) nil))
      (:enable (setf (command-enabled 'com-timed-note frame) t))
      (:turn (push :turn *timed-notes*))
      (:end (push :end *timed-notes*)
       (frame-exit frame))))
  (timed-note-event))

(define-timed-frame-command (com-timed-steps) ()
  (let ((*timed-command-runs-p* t))
    (loop for step = (pop *timed-steps*)
          while step
          do (timed-perform *application-frame* step)
          until (eq step :turn))))

(defmethod read-frame-command ((frame timed-frame) &key stream)
  (declare (ignore stream))
  (if *timed-steps*
      '(com-timed-steps)
      (frame-exit frame)))

(defun timed-model (repeats steps)
  (let ((notes '()) (scheduled t) (queued nil) (enabled t))
    (dolist (step steps (reverse notes))
      (ecase step
        (:tick (when scheduled
                 (setf scheduled repeats)
                 (when enabled (setf queued t))))
        (:late)
        (:stop (setf scheduled nil queued nil))
        (:start (setf scheduled t queued nil))
        (:disable (setf enabled nil))
        (:enable (setf enabled t))
        (:turn (push :turn notes)
         (when (and (shiftf queued nil) enabled)
           (push :runs notes)))
        (:end (push :end notes)
         (setf scheduled nil queued nil))))))

(defproperty robust.timer.commands-equal-the-model
    ((repeats (gen-boolean))
     (steps (list (gen-member :tick :tick :tick :late :stop :start :disable :enable :turn :turn
                              :end)
                  :max-length 20)))
    (:suite :mcclim.properties.robust :cost :stateful)
  (robust-call-with-port
   '(:robust-null)
   (lambda (port)
     (let* ((frame (make-application-frame 'timed-frame
                                           :frame-manager (find-frame-manager :port port)))
            (steps (append steps '(:turn)))
            (*timed-steps* steps)
            (*timed-notes* '())
            (*timed-events* '())
            (*timed-timer* (clime:make-command-timer frame '(com-timed-note)
                                                     :delay 3600 :interval (and repeats 3600))))
       (timed-note-event)
       (loop while *timed-steps*
             do (run-frame-top-level frame))
       (let ((expected (timed-model repeats steps)))
         (classify (if (member :runs expected) :runs :rests))
         (holds (equal expected (reverse *timed-notes*)) "~S" (reverse *timed-notes*)))))))

(define-regression robust.timer.commands-equal-the-model.stopped-in-the-queue
  robust.timer.commands-equal-the-model t (:tick :stop :turn))

(define-regression robust.timer.commands-equal-the-model.stopped-before-its-event
  robust.timer.commands-equal-the-model t (:stop :tick :turn))

(define-regression robust.timer.commands-equal-the-model.started-again
  robust.timer.commands-equal-the-model nil (:start :late :turn :tick :turn))

(define-regression robust.timer.commands-equal-the-model.frame-ends
  robust.timer.commands-equal-the-model t (:tick :turn :end :tick :turn))

(define-regression robust.timer.commands-equal-the-model.frame-ends-before-the-command
  robust.timer.commands-equal-the-model t (:tick :end :turn))

(define-regression robust.timer.commands-equal-the-model.slow-command
  robust.timer.commands-equal-the-model t (:tick :tick :tick :turn :turn))

(define-regression robust.timer.commands-equal-the-model.disabled
  robust.timer.commands-equal-the-model t (:disable :tick :turn :enable :turn :tick :turn))

(define-regression robust.timer.commands-equal-the-model.disabled-in-the-queue
  robust.timer.commands-equal-the-model t (:tick :disable :turn :enable :tick :turn))

(define-planted-defect robust.timer.command-runs-inside-of-another
    (:suite :mcclim.properties.robust
     :method (handle-event (climi::top-level-sheet-mixin climi::command-timer-event)))
  (lambda (sheet event)
    (declare (ignore sheet))
    (let ((timer (climi::event-timer event)))
      (when (climi::take-timer-event timer event)
        (apply #'funcall (climi::queued-command event))))))

(define-planted-defect robust.timer.stopped-command-stays-in-the-queue
    (:suite :mcclim.properties.robust :method (climi::stop-timer (climi::command-timer)))
  (lambda (timer)
    (setf (climi::timer-firing timer) nil)))

(define-planted-defect robust.timer.stopped-timer-takes-its-event
    (:suite :mcclim.properties.robust :function climi::take-timer-event)
  (lambda (timer event)
    (setf (climi::timer-firing timer) event)
    (call-original timer event)))

(define-planted-defect robust.timer.outlives-its-frame
    (:suite :mcclim.properties.robust
     :method ((setf climi::frame-process) :after (null standard-application-frame)))
  (lambda (process frame)
    (declare (ignore process frame))
    nil))

(define-planted-defect robust.timer.commands-pile-up
    (:suite :mcclim.properties.robust
     :method (handle-event (climi::top-level-sheet-mixin climi::command-timer-event)))
  (lambda (sheet event)
    (declare (ignore sheet))
    (let ((timer (climi::event-timer event)))
      (when (climi::take-timer-event timer event)
        (setf (climi::timer-queued timer) nil)
        (climi::queue-frame-command (climi::timer-frame timer) (climi::timer-command timer)
                                    'command)))))

(define-planted-defect robust.timer.disabled-command-runs
    (:suite :mcclim.properties.robust :function climi::timer-command-disabled-p)
  (lambda (timer)
    (declare (ignore timer))
    nil))
