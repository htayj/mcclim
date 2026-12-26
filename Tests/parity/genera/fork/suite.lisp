(cl:defpackage "MCCLIM-PARITY-GENERA"
  (:use "COMMON-LISP" "FIVEAM")
  (:export "RUN-TESTS" "PRINT-RESULTS"))

(cl:in-package "MCCLIM-PARITY-GENERA")

(def-suite :mcclim-parity-genera)
(in-suite :mcclim-parity-genera)

(defvar *directory* (asdf:system-source-directory "mcclim-parity-genera"))

(defparameter *batches*
  '(("regions" 1/1000) ("transformations" 1/1000) ("layout" 1/1000)
    ("presentations" nil) ("types" nil) ("commands" nil) ("editor" nil)
    ("accept" nil) ("ledger" nil) ("arguments" nil)
    ("geometry" 1/1000) ("windows" 1/1000) ("shapes" 1) ("sheets" 1/1000)
    ("names" nil) ("activities" nil) ("histories" nil)
    ("palettes" 1/1000)))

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

(defun one-line (string)
  (format nil "~{~A~^ ~}"
          (remove "" (uiop:split-string string :separator '(#\Space #\Newline #\Tab))
                  :test #'string=)))

(defun genera-results (name)
  (loop for (probe value) in (first (getf (first (read-forms (format nil "expected/~A.sexp" name)))
                                          :values))
        collect (list (one-line probe) value)))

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
  (let ((genera (genera-results name))
        (fork (evaluate-probes name)))
    (unless (equal (mapcar #'first genera) (mapcar #'first fork))
      (error "The probes in ~A.lisp are not those Genera answered: ~S" name
             (set-exclusive-or (mapcar #'first genera) (mapcar #'first fork)
                               :test #'string=)))
    (loop for (probe expected) in genera
          for (nil actual) in fork
          collect (list probe expected actual (agree-p expected actual tolerance)))))

(defun results ()
  (evaluate-probes "prelude")
  (loop for (name tolerance) in *batches*
        append (compare-batch name tolerance)))

(defun verdict (probe agree gaps)
  (let ((known (member probe gaps :test #'string=)))
    (cond ((and agree known) :stale-gap)
          (agree :agree)
          (known :known-gap)
          (t :disagree))))

(defun print-results ()
  (let ((*print-pretty* nil)
        (gaps (known-gaps))
        (counts '()))
    (loop for (probe expected actual agree) in (results)
          for verdict = (verdict probe agree gaps)
          do (incf (getf counts verdict 0))
             (format t "~(~A~)~C~A~C~S~C~S~%"
                     verdict #\Tab probe #\Tab expected #\Tab actual))
    (format t "total~C~{~(~A~) ~D~^, ~}~%" #\Tab counts)
    t))

(test probes-agree-with-genera
  (let ((gaps (known-gaps))
        (results (results)))
    (is (<= 200 (length results)))
    (loop for (probe expected actual agree) in results
          for verdict = (verdict probe agree gaps)
          do (is (member verdict '(:agree :known-gap))
                 "~(~A~): ~A~%  Genera ~S~%  fork   ~S" verdict probe expected actual))
    (dolist (gap gaps)
      (is (assoc gap results :test #'string=)
          "~A is a known gap without a probe" gap))))

(defun run-tests ()
  (run! :mcclim-parity-genera))
