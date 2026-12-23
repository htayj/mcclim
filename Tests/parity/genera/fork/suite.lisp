(cl:defpackage "MCCLIM-PARITY-GENERA"
  (:use "COMMON-LISP" "FIVEAM")
  (:export "RUN-TESTS" "PRINT-DISAGREEMENTS"))

(cl:in-package "MCCLIM-PARITY-GENERA")

(def-suite :mcclim-parity-genera)
(in-suite :mcclim-parity-genera)

(defvar *directory* (asdf:system-source-directory "mcclim-parity-genera"))

(defparameter *batches*
  '(("regions" 1/1000) ("transformations" 1/1000) ("layout" 1/1000)
    ("presentations" nil) ("types" nil) ("commands" nil) ("editor" nil)
    ("accept" nil)))

(defun read-forms (name)
  (let ((*package* (find-package "CLIM-USER"))
        (*read-default-float-format* 'single-float))
    (uiop:read-file-forms (merge-pathnames name *directory*))))

(defun evaluate-probes (name)
  (let ((*package* (find-package "CLIM-USER"))
        (*print-pretty* nil)
        (*error-output* (make-broadcast-stream))
        (*debug-io* (make-two-way-stream (make-string-input-stream "")
                                         (make-broadcast-stream)))
        (value nil))
    (handler-bind ((warning #'muffle-warning))
      (dolist (form (read-forms (format nil "probes/~A.lisp" name)) value)
        (setf value (eval form))))))

(defun genera-results (name)
  (first (getf (first (read-forms (format nil "expected/~A.sexp" name))) :values)))

(defun known-gaps ()
  (loop for (nil . names) in (read-forms "known-gaps.lisp")
        append names))

(defun agree-p (expected actual tolerance)
  (cond ((and tolerance (realp expected) (realp actual))
         (<= (abs (- expected actual)) tolerance))
        ((and (consp expected) (consp actual))
         (and (agree-p (car expected) (car actual) tolerance)
              (agree-p (cdr expected) (cdr actual) tolerance)))
        (t (equal expected actual))))

(defun compare-batch (name tolerance)
  (let ((fork (evaluate-probes name)))
    (loop for (probe expected) in (genera-results name)
          for (nil actual) = (assoc probe fork :test #'string=)
          collect (list probe expected actual (agree-p expected actual tolerance)))))

(defun results ()
  (evaluate-probes "prelude")
  (loop for (name tolerance) in *batches*
        append (compare-batch name tolerance)))

(defun print-disagreements ()
  (loop for (probe expected actual agree) in (results)
        for count from 1
        unless agree
          do (format t "~A~%  Genera ~S~%  fork   ~S~%" probe expected actual)
             (incf disagreements)
        finally (format t "~D probes, ~D disagreements~%" (1- count) disagreements)
        with disagreements = 0))

(test probes-agree-with-genera
  (let ((gaps (known-gaps))
        (results (results)))
    (is (<= 200 (length results)))
    (loop for (probe expected actual agree) in results
          for known = (member probe gaps :test #'string=)
          do (is (if known (not agree) agree)
                 (if known
                     "~A agrees with Genera now; remove it from known-gaps.lisp"
                     "~A~%  Genera ~S~%  fork   ~S")
                 probe expected actual))
    (dolist (gap gaps)
      (is (assoc gap results :test #'string=) "~A is a known gap without a probe" gap))))

(defun run-tests ()
  (run! :mcclim-parity-genera))
