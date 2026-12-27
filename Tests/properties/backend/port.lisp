(cl:in-package #:clim-properties)

(defun backend-listed-ports ()
  (let ((ports '()))
    (map-over-ports (lambda (port) (push port ports)))
    ports))

(define-backend-property backend.port.found-again
    ((operations (list (gen-member :find :destroy :destroy-again))))
    (:needs (:port) :cost :stateful)
  (with-backend-ports ()
    (let ((current nil)
          (destroyed '()))
      (dolist (operation operations)
        (ecase operation
          (:find
           (multiple-value-bind (port foundp) (backend-find-port)
             (cond (current
                    (classify :found)
                    (holds (eq port current))
                    (holds foundp))
                   (t
                    (holds (not (member port destroyed)))
                    (holds (not foundp))))
             (setf current port)))
          (:destroy
           (when current
             (classify :destroyed)
             (destroy-port current)
             (push current destroyed)
             (setf current nil)))
          (:destroy-again
           (when destroyed
             (classify :destroyed-again)
             (destroy-port (first destroyed)))))
        (holds (equal (backend-listed-ports) (and current (list current))))))))

(define-backend-property backend.port.modifier-state
    ((times (gen-integer-in 0 2)))
    (:needs (:port))
  (with-backend-port (port)
    (loop repeat (1+ times)
          for values = (multiple-value-list (port-modifier-state port))
          do (holds (typep values '(cons (integer 0) null))))))

;;; The event process

(defvar *backend-pause-before-the-end* nil
  "Seconds between what a backend does first to destroy a port and what the core does.")

(defmethod destroy-port :before ((port climi::basic-port))
  (when *backend-pause-before-the-end*
    (sleep *backend-pause-before-the-end*)))

(defun backend-call-collecting-errors (function)
  "Call FUNCTION and return the conditions that no other process handled meanwhile. A
process with one ends without a debugger."
  (let* ((lock (sb-thread:make-mutex))
         (conditions '())
         (self sb-thread:*current-thread*)
         (hook (sb-ext:symbol-global-value 'sb-ext:*invoke-debugger-hook*)))
    (setf (sb-ext:symbol-global-value 'sb-ext:*invoke-debugger-hook*)
          (lambda (condition outer-hook)
            (cond ((eq sb-thread:*current-thread* self)
                   (when hook
                     (funcall hook condition outer-hook)))
                  (t
                   (sb-thread:with-mutex (lock)
                     (push (describe-condition condition) conditions))
                   (sb-thread:abort-thread)))))
    (unwind-protect (funcall function)
      (setf (sb-ext:symbol-global-value 'sb-ext:*invoke-debugger-hook*) hook))
    (sb-thread:with-mutex (lock)
      (copy-list conditions))))

(define-backend-property backend.port.ends-quietly
    ((ports (gen-integer-in 1 10)) (milliseconds (gen-member 0 20)))
    (:needs (:port :event-loop-thread) :cost :heavy :max-size 10)
  (with-backend-ports (:processes t)
    (let* ((*backend-pause-before-the-end* (/ milliseconds 1000))
           (errors (backend-call-collecting-errors
                    (lambda ()
                      (loop repeat ports
                            for port = (backend-find-port)
                            for process = (climi::port-event-process port)
                            do (destroy-port port)
                               (when process
                                 (sb-thread:join-thread process :default nil :timeout 10)
                                 (holds (not (sb-thread:thread-alive-p process)))))))))
      (holds (null errors)))))

;;; Waiting for events

(defun backend-handle-pending-events (port)
  "Handle what the window system says about the start of the port."
  (loop while (process-next-event port :timeout 0)))

(defmacro with-backend-reader ((port) &body body)
  "Run BODY with a port whose events nobody else reads."
  `(with-backend-port (,port :processes nil)
     (backend-handle-pending-events ,port)
     ,@body))

(define-backend-property backend.port.timeout
    ((milliseconds (gen-integer-in 0 40)))
    (:needs (:port :single-process) :cost :heavy)
  (with-backend-reader (port)
    (let* ((timeout (/ milliseconds 1000))
           (start (backend-now))
           (values (multiple-value-list (process-next-event port :timeout timeout)))
           (elapsed (- (backend-now) start)))
      (holds (equal values '(nil :timeout)))
      (holds (>= elapsed timeout))
      (holds (< elapsed (+ timeout 5))))))

(define-backend-property backend.port.wait-function-comes-first
    ((timeout (gen-member nil 0 1/100 5)))
    (:needs (:port :single-process) :cost :heavy)
  (with-backend-reader (port)
    (let ((start (backend-now)))
      (holds (equal (multiple-value-list
                     (process-next-event port :timeout timeout :wait-function (constantly t)))
                    '(nil :wait-function)))
      (holds (< (- (backend-now) start) 4)))))

;;; Without a timeout a backend may ask again only when an event arrives.
(define-backend-property backend.port.wait-function-ends-the-wait
    ((milliseconds (gen-integer-in 1 20)))
    (:needs (:port :single-process) :cost :heavy)
  (with-backend-reader (port)
    (let ((calls 0))
      (holds (equal (multiple-value-list
                     (process-next-event port :timeout (/ milliseconds 1000)
                                              :wait-function (lambda () (< 1 (incf calls)))))
                    '(nil :wait-function))))))
