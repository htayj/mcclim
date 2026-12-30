(cl:in-package #:clim-properties)

;;; The functions of CLIM-SYS for processes

(defun processes-seconds-of (function)
  (let ((start (input-exact-time)))
    (funcall function)
    (/ (- (input-exact-time) start) (expt 10 9))))

(defproperty threads.processes.timeouts-are-exact
    ((milliseconds (list (gen-integer-in 0 60) :max-length 2)))
    (:suite :mcclim.properties.threads)
  (let* ((timeouts (loop for number in (list* 0 10 milliseconds) collect (/ number 1000)))
         (seconds (processes-seconds-of
                   (lambda ()
                     (dolist (timeout timeouts)
                       (holds (null (clim-sys:process-wait-with-timeout
                                     "test" timeout (constantly nil)))))))))
    (holds (<= (reduce #'+ timeouts) seconds))
    (holds (< seconds (+ 9/10 (reduce #'+ timeouts))))))

(defproperty threads.processes.wait-gives-the-value
    ((timeout (gen-member nil 0 60)) (at-once (gen-boolean)))
    (:suite :mcclim.properties.threads)
  (let* ((value (list (and (or at-once (eql timeout 0)) 7)))
         (setter (threads-start "setter" (lambda () (sleep 1/50) (setf (car value) 7)))))
    (with-threads-ended ((list setter))
      (holds (eql 7 (clim-sys:process-wait-with-timeout "test" timeout
                                                       (lambda () (car value)))))
      (holds (eql 7 (clim-sys:process-wait "test" (lambda () (car value)))))
      (threads-join (list setter)))))

(defproperty threads.processes.interrupt-runs-in-the-process
    ((times (gen-integer-in 1 5)))
    (:suite :mcclim.properties.threads)
  (let* ((where (make-array times :initial-element nil))
         (worker (threads-start "interrupted"
                                (lambda ()
                                  (clim-sys:process-wait "test"
                                                         (lambda () (every #'identity where)))
                                  :ended)))
         (process (threads-worker-thread worker)))
    (with-threads-ended ((list worker))
      (dotimes (index times)
        (let ((index index))
          (clim-sys:process-interrupt
           process (lambda () (setf (aref where index) (clim-sys:current-process))))))
      (holds (equal '((:ended)) (threads-join (list worker))))
      (holds (every (lambda (place) (eq place process)) where)))))

(defproperty threads.processes.destroying-ends-or-does-nothing
    ((moment (gen-member :running :just-before-its-end :ended)))
    (:suite :mcclim.properties.threads)
  (let* ((endp nil)
         (process (clim-sys:make-process
                   (lambda () (clim-sys:process-wait "test" (lambda () endp)) :returned)
                   :name "destroyed")))
    (flet ((finish ()
             (setf endp t)
             (sb-thread:join-thread process :timeout 10 :default :none)))
      (unwind-protect
           (progn
             (ecase moment
               (:running (clim-sys:destroy-process process))
               (:just-before-its-end
                (sb-int:encapsulate 'bt:destroy-thread 'end-first
                                    (lambda (function process)
                                      (finish)
                                      (funcall function process)))
                (unwind-protect (clim-sys:destroy-process process)
                  (sb-int:unencapsulate 'bt:destroy-thread 'end-first)))
               (:ended (finish)
                (clim-sys:destroy-process process)
                (clim-sys:destroy-process process)))
             (holds (eq (if (eq moment :running) :none :returned)
                        (sb-thread:join-thread process :timeout 10 :default :none)))
             (holds (not (clim-sys:process-state process))))
        (finish)))))

(define-regression threads.processes.timeouts-are-exact.two
    threads.processes.timeouts-are-exact
  (30 30))

(define-regression threads.processes.wait-gives-the-value.no-limit
    threads.processes.wait-gives-the-value
  nil nil)

(define-regression threads.processes.interrupt-runs-in-the-process.once
    threads.processes.interrupt-runs-in-the-process
  1)

(define-regression threads.processes.destroying-ends-or-does-nothing.running
    threads.processes.destroying-ends-or-does-nothing
  :running)

(define-regression threads.processes.destroying-ends-or-does-nothing.ended
    threads.processes.destroying-ends-or-does-nothing
  :ended)

(define-regression threads.processes.destroying-ends-or-does-nothing.just-before-its-end
    threads.processes.destroying-ends-or-does-nothing
  :just-before-its-end)

(define-planted-defect threads.destroying-an-ended-process-fails
    (:suite :mcclim.properties.threads :function clim-sys:destroy-process)
  (lambda (process)
    (bt:destroy-thread process)))

(define-planted-defect threads.destroying-asks-only-before
    (:suite :mcclim.properties.threads :function clim-sys:destroy-process)
  (lambda (process)
    (when (clim-sys:process-state process)
      (bt:destroy-thread process))))

(define-planted-defect threads.timeouts-count-whole-seconds
    (:suite :mcclim.properties.threads :function clim-sys:process-wait-with-timeout)
  (lambda (reason timeout predicate)
    (if (null timeout)
        (clim-sys:process-wait reason predicate)
        (loop with end = (+ (get-universal-time) timeout)
              for value = (funcall predicate)
              until (or value (> (get-universal-time) end))
              do (clim-sys:process-yield)
              finally (return value)))))

(define-planted-defect threads.interrupts-run-at-the-caller
    (:suite :mcclim.properties.threads :function clim-sys:process-interrupt)
  (lambda (process function)
    (declare (ignore process))
    (funcall function)))
