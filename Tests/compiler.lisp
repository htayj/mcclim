(cl:in-package #:clim-tests)

(def-suite* :mcclim.compiler :in :mcclim)

(declaim (notinline compiled-step))
(defun compiled-step (value)
  value)

(defun lose-binding (first-p value)
  (labels ((finish () (compiled-step value))
           (one () (compiled-step 1) (finish))
           (two () (compiled-step 2) (finish)))
    (ignore-errors (if (compiled-step first-p) (one) (two)))))

(test compiler.sbcl-removes-a-binding-twice
  "If this fails, SBCL compiles LOSE-BINDING rightly. This test and the report on it can go then."
  (is (plusp (call-in-own-process
              (lambda ()
                (let ((before (sb-kernel::binding-stack-usage)))
                  (lose-binding t 1)
                  (- before (sb-kernel::binding-stack-usage))))))))
