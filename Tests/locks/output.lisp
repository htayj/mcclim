(cl:in-package #:clim-tests)

(in-suite :mcclim.locks)

(define-application-frame lock-frame () ()
  (:menu-bar nil)
  (:panes (one :application) (two :application) (three :application))
  (:layouts (default (vertically () one two three))))

(defun lock-two-histories (first second mine other)
  (handler-case
      (progn
        (updating-output (first :unique-id 'lock-order)
          (sb-thread:signal-semaphore mine)
          (unless (sb-thread:wait-on-semaphore other :timeout 5)
            (error "The other display did not start"))
          (draw-box second))
        :finished)
    (serious-condition (condition) condition)))

(defun try-history-ring (frame names)
  (let* ((panes (mapcar (lambda (name) (find-pane-named frame name)) names))
         (ready (loop repeat (length panes) collect (sb-thread:make-semaphore)))
         (threads '()))
    (flet ((start (first second mine other)
             (start-own-process
              (lambda ()
                (let ((*application-frame* frame))
                  (lock-two-histories first second mine other))))))
      (unwind-protect
           (progn
             (loop for (pane next) on panes
                   for (mine other) on ready
                   do (push (start pane (or next (first panes)) mine (or other (first ready)))
                            threads))
             (let ((outcomes (loop for thread in threads
                                   collect (join-own-process thread :timeout 5))))
               (is (= (1- (length panes)) (count :finished outcomes)))
               (is (= 1 (count 'climi::output-history-deadlock outcomes :key #'type-of))
                   "The displays returned ~S" outcomes)
               (let* ((condition (find 'climi::output-history-deadlock outcomes :key #'type-of))
                      (waits (climi::output-history-deadlock-waits condition)))
                 (is (equal (length panes) (length waits)))
                 (is (null (set-difference threads (mapcar #'car waits))))
                 (is (null (set-difference (mapcar #'stream-output-history panes)
                                           (mapcar #'cdr waits))))
                 (is (search "Deadlock between output histories" (princ-to-string condition))))))
        (dolist (thread threads)
          (when (sb-thread:thread-alive-p thread)
            (sb-thread:terminate-thread thread))
          (sb-thread:join-thread thread :default nil))))))

(test locks.opposite-histories
  (let* ((port (find-port :server-path '(:null)))
         (frame (make-application-frame 'lock-frame :frame-manager (find-frame-manager :port port)))
         (*application-frame* frame))
    (unwind-protect
         (progn
           (enable-frame frame)
           (try-history-ring frame '(one two))
           (try-history-ring frame '(one two three)))
      (destroy-frame frame)
      (destroy-port port))))

(test locks.second-history-may-be-busy
  (with-flush-frame (frame near far)
    (let ((busy (sb-thread:make-semaphore))
          (waiting (sb-thread:make-semaphore))
          (attempts 0))
      (flet ((note (function wait)
               (incf attempts)
               (prog1 (funcall function wait)
                 (sb-thread:signal-semaphore waiting)))
             (hold ()
               (climi::with-stream-history-locked (far :test)
                 (sb-thread:signal-semaphore busy)
                 (sb-thread:wait-on-semaphore waiting :timeout 5))))
        (sb-int:encapsulate 'climi::begin-history-wait 'count-waits #'note)
        (unwind-protect
             (progn
               (climi::with-stream-history-locked (near :test)
                 (draw-box far))
               (is (zerop attempts))
               (let ((worker (start-own-process #'hold)))
                 (unwind-protect
                      (progn
                        (is (not (null (sb-thread:wait-on-semaphore busy :timeout 5))))
                        (climi::with-stream-history-locked (near :test)
                          (draw-box far))
                        (is (= 1 attempts)))
                   (sb-thread:signal-semaphore waiting)
                   (join-own-process worker))))
          (sb-int:unencapsulate 'climi::begin-history-wait 'count-waits))))))
