(load (merge-pathnames "../../scripts/setup.lisp" *load-truename*))
(defpackage "CLIM-SPEED" (:use "CL"))
(load (merge-pathnames "instructions.lisp" *load-truename*))
(in-package "CLIM-SPEED")

;;; Checks that the work of a thread that starts after the counter is counted.

(defun work ()
  (let ((sum 0))
    (declare (type fixnum sum))
    (dotimes (index 50000000 sum)
      (setf sum (logxor sum index)))))

(let ((counter (open-counter)))
  (if counter
      (let ((before (read-counter counter)))
        (sb-thread:join-thread (sb-thread:make-thread #'work))
        (let ((counted (- (read-counter counter) before)))
          (format t "~D instructions counted~%" counted)
          (assert (> counted 50000000))))
      (format t "not checked: this machine does not let programs count instructions~%")))
(fork-scripts::end-run t)
