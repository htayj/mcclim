(cl:in-package #:clim-test-util)

;;; Processes of tests

(defun start-own-process (function)
  "Call FUNCTION in a new process, for JOIN-OWN-PROCESS. A condition that nothing handles there
would end the Lisp, and with it the run."
  (sb-thread:make-thread
   (lambda ()
     (handler-case (cons :returned (multiple-value-list (funcall function)))
       (serious-condition (condition) (cons :signaled condition))))))

(defun join-own-process (process &key timeout default)
  "Return the values of the function of PROCESS, or DEFAULT if it takes more than TIMEOUT
seconds. Signal the condition that ended it, if one did."
  (destructuring-bind (outcome . result)
      (sb-thread:join-thread process :timeout timeout :default '(:none))
    (ecase outcome
      (:returned (values-list result))
      (:signaled (error result))
      (:none (if timeout
                 default
                 (error "~S was ended from outside" process))))))

(defun call-in-own-process (function)
  (join-own-process (start-own-process function)))
