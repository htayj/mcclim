(in-package "CLIM-DEMO.ADDRESS-BOOK")

(defvar *log* *trace-output*)

(defun note (control &rest arguments)
  (format *log* "~&~?~%" control arguments)
  (finish-output *log*))

(defmethod execute-frame-command :around ((frame address-book) command)
  (let ((outcome "ABORTED"))
    (note "STARTED ~A" (first command))
    (unwind-protect
         (handler-bind ((error (lambda (condition)
                                 (setf outcome (format nil "~A" (type-of condition))))))
           (call-next-method)
           (setf outcome "RETURNED"))
      (note "~A WITH ~D ADDRESSES" outcome (length *addresses*)))))

(run-frame-top-level (make-application-frame 'address-book :width 600 :height 400))
