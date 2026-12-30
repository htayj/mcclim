(in-package #:climi)

(defclass timer ()
  ((delay :initarg :delay :initform 0 :type (real 0) :reader timer-delay)
   (interval :initarg :interval :initform nil :type (or null (real 0)) :reader timer-interval)
   (function :initarg :function :initform nil :type (or null function symbol)
             :reader timer-function)
   (firing :initform nil :accessor timer-firing
           :documentation "What is scheduled for the next time, or NIL if the timer is stopped."))
  (:documentation "Calls a function with itself in a process of the timers, once after a delay or
again after each interval."))

(defvar *timer-lock* (make-lock "timers")
  "Protects the slots of all timers that change, *TIMER-FIRINGS* and *TIMER-PROCESS*.")
(defvar *timers-changed* (make-condition-variable))
(defvar *timer-firings* '()
  "Pairs of a time of the clock and a timer, the earliest first.")
(defvar *timer-process* nil)

(defgeneric schedule-timer (timer seconds)
  (:documentation "Schedule TIMER and return the firing that will come. The caller has the lock."))

(defgeneric stop-timer (timer)
  (:documentation "Let nothing that is scheduled or queued for TIMER run. The caller has the lock."))

(defun check-timer-seconds (delay interval)
  (check-type delay (real 0))
  (check-type interval (or null (real 0))))

(defun make-timer (&key (delay 0) interval function)
  "A timer that calls FUNCTION with itself DELAY seconds after ADD-TIMER, and then again INTERVAL
seconds after each call has returned. Without INTERVAL it is called once."
  (check-timer-seconds delay interval)
  (make-instance 'timer :delay delay :interval interval :function function))

(defun add-timer (timer)
  "Start TIMER, from the beginning if it runs already."
  (with-lock-held (*timer-lock*)
    (stop-timer timer)
    (setf (timer-firing timer) (schedule-timer timer (timer-delay timer))))
  timer)

(defun delete-timer (timer)
  "Stop TIMER. A call or a command that has begun goes on, and nothing more follows."
  (with-lock-held (*timer-lock*)
    (stop-timer timer))
  timer)

(defun repeat-timer (timer)
  "Schedule the next firing of TIMER, if it has one. The caller has the lock."
  (setf (timer-firing timer)
        (when-let ((interval (timer-interval timer)))
          (schedule-timer timer interval))))

;;; Timers that call a function

(defmethod schedule-timer ((timer timer) seconds)
  (let ((firing (cons (clock-deadline seconds) timer)))
    (setf *timer-firings* (merge 'list *timer-firings* (list firing) #'< :key #'car))
    (unless (process-running-p *timer-process*)
      (setf *timer-process* (make-process #'run-timers :name "Timers")))
    (condition-notify *timers-changed*)
    firing))

(defmethod stop-timer ((timer timer))
  (setf (timer-firing timer) nil
        *timer-firings* (remove timer *timer-firings* :key #'cdr))
  (condition-notify *timers-changed*))

(defun next-timer-firing ()
  "Wait for the next firing and return it, or NIL if none is left."
  (loop
    (with-lock-held (*timer-lock*)
      (let ((firing (first *timer-firings*)))
        (cond ((null firing)
               (setf *timer-process* nil)
               (return nil))
              ((<= (car firing) (clock-time))
               (return (pop *timer-firings*)))
              (t
               (condition-wait *timers-changed* *timer-lock* (clock-seconds-until (car firing)))))))))

(defun run-timers ()
  (loop for firing = (next-timer-firing)
        while firing
        do (let ((timer (cdr firing)))
             (with-simple-restart (abort "Leave this call of ~S" timer)
               (when-let ((function (timer-function timer)))
                 (funcall function timer)))
             (with-lock-held (*timer-lock*)
               (when (eq firing (timer-firing timer))
                 (repeat-timer timer))))))

;;; Timers that execute a command of a frame

(defclass command-timer (timer)
  ((frame :initarg :frame :reader timer-frame)
   (command :initarg :command :reader timer-command)
   (command-table :initarg :command-table :reader timer-command-table)
   (queued :initform nil :accessor timer-queued
           :documentation "The firing whose command waits in the queue of the frame, or NIL."))
  (:documentation "Executes a command in the process of its frame."))

(define-event-class command-timer-event (timer-event)
  ((timer :initarg :timer :reader event-timer)))

(defun make-command-timer (frame command
                           &key (delay 0) interval (command-table (frame-command-table frame)))
  "Execute COMMAND in the process of FRAME after DELAY seconds, and then again every INTERVAL
seconds, and return the timer. DELETE-TIMER stops it, and so does the end of FRAME."
  (check-type command cons)
  (check-timer-seconds delay interval)
  (unless (frame-top-level-sheet frame)
    (error "The frame ~S has no window yet, so it cannot have a timer." frame))
  (add-timer (make-instance 'command-timer :frame frame :command command
                                           :command-table command-table
                                           :delay delay :interval interval)))

(defun timer-running-p (timer)
  (or (timer-firing timer) (timer-queued timer)))

(defmethod schedule-timer ((timer command-timer) seconds)
  (let* ((frame (timer-frame timer))
         (sheet (frame-top-level-sheet frame))
         (event (make-instance 'command-timer-event :sheet sheet :timer timer)))
    (setf (frame-command-timers frame)
          (adjoin timer (remove-if-not #'timer-running-p (frame-command-timers frame))))
    (schedule-event sheet event seconds)
    event))

(defmethod stop-timer ((timer command-timer))
  (setf (timer-firing timer) nil
        (timer-queued timer) nil))

(defun timer-command-disabled-p (timer)
  (member (command-name (timer-command timer)) (disabled-commands (timer-frame timer))))

(defun take-timer-event (timer event)
  "Schedule the next firing, and return true if the command must be queued now. One that waits
already stands for this one too."
  (with-lock-held (*timer-lock*)
    (when (eq event (timer-firing timer))
      (repeat-timer timer)
      (unless (or (timer-queued timer) (timer-command-disabled-p timer))
        (setf (timer-queued timer) event)))))

(defmethod handle-event ((sheet top-level-sheet-mixin) (event command-timer-event))
  (let ((timer (event-timer event)))
    (when (take-timer-event timer event)
      (queue-frame-command (timer-frame timer) event
                           `(command :command-table ,(timer-command-table timer))))))

(defmethod queued-command ((event command-timer-event))
  (let ((timer (event-timer event)))
    (with-lock-held (*timer-lock*)
      (when (eq event (timer-queued timer))
        (setf (timer-queued timer) nil)
        (unless (timer-command-disabled-p timer)
          (copy-list (timer-command timer)))))))

(defmethod waits-for-typed-line-p ((event command-timer-event))
  t)

(defmethod (setf frame-process) :after ((process null) (frame standard-application-frame))
  (with-lock-held (*timer-lock*)
    (mapc #'stop-timer (shiftf (frame-command-timers frame) '()))))
