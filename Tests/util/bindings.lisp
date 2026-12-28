;;; The replays load this file alone, without the test libraries.
(cl:defpackage #:clim-binding-check
  (:use #:cl))

(cl:in-package #:clim-binding-check)

;;; A function that SBCL compiles wrongly can remove more special bindings than it made. The thread
;;; then faults much later, far from that function. See Documentation/Fork/reports/sbcl-bindings.md.

;;; ERROR looks at special variables that may be damaged here. Those of a new thread are not.
(defun end-with-report (function lost arguments)
  (sb-thread:join-thread
   (sb-thread:make-thread
    (lambda ()
      (unwind-protect
           (format *error-output* "~&~S removed ~D bytes of special bindings too many for ~S.~%"
                   function lost arguments)
        (finish-output *error-output*)
        (sb-ext:exit :code 1 :abort t))))))

(defun call-checking-bindings (function &rest arguments)
  (let ((before (sb-kernel::binding-stack-usage)))
    (multiple-value-prog1 (apply function arguments)
      (let ((lost (- before (sb-kernel::binding-stack-usage))))
        (unless (zerop lost)
          (end-with-report function lost arguments))))))

(loop for (package name) in '(("CLIM-INTERNALS" "HANDLE-EVENT")
                              ("CLIM-INTERNALS" "PROCESS-NEXT-EVENT")
                              ("CLIM-CLX" "EVENT-HANDLER"))
      for symbol = (and (find-package package) (find-symbol name package))
      when (and symbol (fboundp symbol))
        do (sb-int:encapsulate symbol 'check-bindings #'call-checking-bindings))
