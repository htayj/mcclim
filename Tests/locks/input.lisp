(cl:in-package #:clim-tests)

(in-suite :mcclim.locks)

(defun reset-during-history-test (history function)
  (let* ((inside (sb-thread:make-semaphore))
         (other (start-own-process
                 (lambda ()
                   (sb-thread:wait-on-semaphore inside)
                   (climi::reset-history history)
                   :reset)))
         (answer nil))
    (flet ((wait-for-reset ()
             (sb-thread:signal-semaphore inside)
             (setf answer (join-own-process other :timeout 5))))
      (unwind-protect
           (prog1 (funcall function #'wait-for-reset)
             (is (eq :reset answer)))
        (sb-thread:signal-semaphore inside)
        (join-own-process other)))))

(test locks.present-while-pushing
  (let ((history (make-instance 'climi::presentation-history))
        (old (climi::make-presentation-history-element :object 5 :type 'integer))
        (new (climi::make-presentation-history-element :input "5")))
    (climi::push-history-element history old)
    (reset-during-history-test
     history
     (lambda (wait)
       (flet ((show (function &rest arguments)
                (funcall wait)
                (apply function arguments)))
         (sb-int:encapsulate 'present-to-string 'lock-order #'show)
         (unwind-protect (climi::push-history-element history new)
           (sb-int:unencapsulate 'present-to-string 'lock-order)))))
    (is (eq new (climi::history-top-element history)))))

(test locks.yank-during-reset
  (dolist (yank (list #'climi::yank-from-history #'climi::yank-next-from-history))
    (let ((history (make-instance 'climi::basic-history)))
      (climi::push-history-element history :older)
      (climi::push-history-element history :newer)
      (is (null (reset-during-history-test
                 history
                 (lambda (wait)
                   (funcall yank history :test (lambda (item)
                                                  (declare (ignore item))
                                                  (funcall wait)
                                                  t))))))
      (is (null (climi::history-last-yanked history))))))
