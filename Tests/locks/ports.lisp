(cl:in-package #:clim-tests)

(def-suite* :mcclim.locks :in :mcclim)

(defclass lock-test-port (climi::basic-port) ())

(defmethod climb:find-port-type ((type (eql :lock-test)))
  (values 'lock-test-port 'identity))

(defmethod initialize-instance :after ((port lock-test-port) &key during-open lose-port)
  (when during-open
    (funcall during-open))
  (when lose-port
    (climi::port-terminated port (make-condition 'climi::port-is-destroyed))))

(defun lock-test-path ()
  (list :lock-test (gensym)))

(test locks.open-while-the-old-loop-ends
  "Play the SDL2 opener joining a loop that has yet to forget its lost port."
  (let* ((old (find-port :server-path (lock-test-path)))
         (opening (sb-thread:make-semaphore))
         (loop-process
           (start-own-process
            (lambda ()
              (sb-thread:wait-on-semaphore opening)
              (climi::port-terminated old (make-condition 'climi::port-is-destroyed))
              :ended)))
         (joined nil)
         (new nil))
    (unwind-protect
         (progn
           (setf new (find-port :server-path (lock-test-path)
                                :during-open (lambda ()
                                               (sb-thread:signal-semaphore opening)
                                               (setf joined (join-own-process loop-process
                                                                              :timeout 5)))))
           (is (eq :ended joined) "The old loop could not forget its port during initialization"))
      (sb-thread:signal-semaphore opening)
      (join-own-process loop-process)
      (when new (destroy-port new))
      (destroy-port old))))

(define-condition test-open-failed (error) ())

(defun check-port-waiters (fail-first &optional end-first-waiter)
  (let ((path (lock-test-path))
        (waiting (sb-thread:make-semaphore))
        (waiters '())
        (threads '())
        (ended nil)
        (first nil))
    (flet ((watch-wait (function cv lock &rest args)
             (when (and (eq lock climi::*all-ports-lock*)
                        (not (member (clim-sys:current-process) waiters)))
               (push (clim-sys:current-process) waiters)
               (sb-thread:signal-semaphore waiting))
             (multiple-value-prog1 (apply function cv lock args)
               (when (and end-first-waiter (eq lock climi::*all-ports-lock*) (not ended))
                 (setf ended t)
                 (throw 'end-waiter :ended))))
           (open-first ()
             (loop repeat 3 do
               (push (start-own-process
                      (lambda ()
                        (catch 'end-waiter
                          (multiple-value-list (find-port :server-path path)))))
                     threads))
             (loop repeat 3 do
               (unless (sb-thread:wait-on-semaphore waiting :timeout 5)
                 (error "Not all three callers waited for the first opener")))
             (when fail-first (error 'test-open-failed))))
      (sb-int:encapsulate 'clim-sys:condition-wait 'port-waiters #'watch-wait)
      (unwind-protect
           (progn
             (handler-case (setf first (find-port :server-path path :during-open #'open-first))
               (test-open-failed () (is (not (null fail-first)))))
             (let* ((results (loop for thread in threads
                                   collect (join-own-process thread :timeout 5)))
                    (answers (remove :ended results))
                    (winner (or first (caar answers))))
               (is (= (if end-first-waiter 1 0) (count :ended results)))
               (is (every #'consp answers))
               (is (every (lambda (answer) (eq winner (car answer))) answers))
               (is (= (if fail-first 1 0) (count nil answers :key #'second)))))
        (sb-int:unencapsulate 'clim-sys:condition-wait 'port-waiters)
        (dolist (thread threads)
          (when (sb-thread:thread-alive-p thread)
            (sb-thread:terminate-thread thread))
          (sb-thread:join-thread thread :default nil))
        (dolist (port climi::*all-ports*)
          (when (equal path (climi::port-server-path port))
            (destroy-port port)))))))

(test locks.one-port-per-path
  (check-port-waiters nil))

(test locks.three-waiters-after-error
  (check-port-waiters t))

(test locks.first-waiter-unwinds
  (check-port-waiters nil t))

(test locks.port-lost-before-publication
  (let* ((path (lock-test-path))
         (lost (find-port :server-path path :lose-port t)))
    (unwind-protect
         (multiple-value-bind (port foundp) (find-port :server-path path)
           (unwind-protect (is (not (or foundp (eq port lost))))
             (destroy-port port)))
      (destroy-port lost))))

(test locks.failed-open-can-be-retried
  (let ((path (lock-test-path)))
    (is (eq :failed (catch 'failed
                      (find-port :server-path path :during-open (lambda ()
                                                                  (throw 'failed :failed))))))
    (multiple-value-bind (port foundp) (find-port :server-path path)
      (unwind-protect (is (not foundp))
        (destroy-port port)))))
