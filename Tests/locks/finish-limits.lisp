(cl:in-package #:clim-tests)

(in-suite :mcclim.locks)

(test locks.empty-recursive-flush
  (with-flush-frame (frame near far)
    (let ((calls 0))
      (flet ((flush ()
               (when (> (incf calls) 30) (error "Empty flushes never end"))
               (force-output near)))
        (climi::call-with-stream-finish near #'flush)
        (is (= 1 calls))))))

(test locks.layout-writes-on-every-pass
  (with-flush-frame (frame near far)
    (let ((calls 0))
      (flet ((layout (function stream)
               (when (eq stream near)
                 (when (> (incf calls) 40) (error "Layout never stops writing"))
                 (draw-box stream)
                 (setf (climi::needs-layout-p stream) t)
                 (finish-output stream))
               (funcall function stream)))
        (sb-int:encapsulate 'climi::output-changes-space-p 'endless-finish #'layout)
        (unwind-protect
             (progn
               (setf (climi::needs-layout-p near) t)
               (let ((failure (handler-case (force-output near)
                                (error (condition) condition))))
                 (is (eq 'climi::endless-stream-finish (type-of failure)))
                 (is (search (princ-to-string near) (princ-to-string failure)))
                 (is (<= 2 calls 40))))
          (sb-int:unencapsulate 'climi::output-changes-space-p 'endless-finish))
        (finish-output near)
        (is (not (pending-p near)))))))
