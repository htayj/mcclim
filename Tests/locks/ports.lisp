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

(test locks.one-port-per-path
  "The second caller must not construct a second port or see an unfinished one."
  (let ((path (lock-test-path))
        (opening (sb-thread:make-semaphore))
        (other-ready (sb-thread:make-semaphore))
        (finished nil)
        (port nil))
    (flet ((open-first ()
             (sb-thread:signal-semaphore opening)
             (unless (sb-thread:wait-on-semaphore other-ready :timeout 5)
               (error "The other opener did not start"))
             (setf finished t)))
      (let ((other (start-own-process
                    (lambda ()
                      (sb-thread:wait-on-semaphore opening)
                      (sb-thread:signal-semaphore other-ready)
                      (multiple-value-bind (second foundp) (find-port :server-path path)
                        (values second foundp finished))))))
        (unwind-protect
             (progn
               (setf port (find-port :server-path path :during-open #'open-first))
               (multiple-value-bind (second foundp ready) (join-own-process other :timeout 5)
                 (is (eq port second))
                 (is (and foundp ready))))
          (sb-thread:signal-semaphore opening)
          (let ((second (join-own-process other :timeout 5)))
            (when (and second (not (eq second port))) (destroy-port second)))
          (when port (destroy-port port)))))))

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
