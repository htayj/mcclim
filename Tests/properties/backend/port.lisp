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

(define-backend-property backend.port.wait-function-ends-the-wait
    ((refusals (gen-integer-in 0 2)))
    (:needs (:port :single-process) :cost :heavy)
  (with-backend-reader (port)
    (let ((calls 0))
      (holds (equal (multiple-value-list
                     (process-next-event port :wait-function (lambda ()
                                                               (> (incf calls) refusals))))
                    '(nil :wait-function)))
      (holds (> calls refusals)))))
