(in-package "CLIM-DEMO.ADDRESS-BOOK")

(defun note (control &rest arguments)
  (gui-log:note "~?" control arguments))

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
