(cl:in-package #:clim-tests)

#+sbcl
(def-suite* :mcclim.kept-dispatch
  :in :mcclim)

#+sbcl
(defun kept-lists ()
  "The arguments of KEEP-DISPATCH-CODE in the file that MCCLIM loads."
  (with-open-file (stream (asdf:system-relative-pathname "mcclim" "Auxiliary/kept-dispatch.lisp"))
    (let ((*package* (find-package "CLIM-INTERNALS")))
      (loop for form = (read stream)
            when (eq (first form) 'climi::keep-dispatch-code)
              return (rest form)))))

#+sbcl
(defun kept-by-sbcl (key)
  (gethash key (symbol-value (climi::pcl-symbol "*FGENS*"))))

#+sbcl
(defmacro with-pcl-name-missing ((name) &body body)
  "Run BODY as if SBCL had no internal NAME."
  (let ((original (gensym "ORIGINAL")))
    `(let ((,original #'climi::pcl-symbol))
       (unwind-protect
            (progn (setf (fdefinition 'climi::pcl-symbol)
                         (lambda (name)
                           (if (string= name ,name)
                               (error "This SBCL has no ~A." name)
                               (funcall ,original name))))
                   ,@body)
         (setf (fdefinition 'climi::pcl-symbol) ,original)))))

#+sbcl
(test kept-dispatch.same-code-as-sbcl-generates
  "All that was loaded is what this SBCL generates now under the same key."
  (let ((compared 0))
    (dolist (arguments (getf (kept-lists) :effective-methods))
      (loop for (key nil lambda) in (ignore-errors
                                     (apply #'climi::effective-method-code arguments))
            for kept = (kept-by-sbcl key)
            do (is (not (null kept)))
               (when kept
                 (is (equal lambda (climi::call-pcl "FGEN-GENERATOR-LAMBDA" kept)))
                 (incf compared))))
    (is (< 50 compared))))

#+sbcl
(defgeneric kept-example (first second)
  (:method ((first integer) second) (list first second))
  (:method :before ((first integer) second) (declare (ignore first second))))

#+sbcl
(defparameter *kept-example*
  '("CLIM-TESTS:KEPT-EXAMPLE"
    (((:before) "COMMON-LISP:INTEGER" "COMMON-LISP:T") (nil "COMMON-LISP:INTEGER" "COMMON-LISP:T"))
    nil t))

#+sbcl
(defun example-kept-p (&rest lists)
  "Whether SBCL has the code for the example after a file with LISTS was loaded."
  (let ((key (first (first (apply #'climi::effective-method-code *kept-example*)))))
    (remhash key (symbol-value (climi::pcl-symbol "*FGENS*")))
    (funcall (compile nil `(lambda () (climi::keep-dispatch-code ,@lists))))
    (not (null (kept-by-sbcl key)))))

#+sbcl
(test kept-dispatch.leaves-out-what-is-missing
  (is (example-kept-p :effective-methods (list *kept-example*)))
  (is (equal '(1 2) (kept-example 1 2)))
  (is (example-kept-p
       :dispatch '(("EMIT-NOTHING-KNOWN" (t)) ("EMIT-CHECKING" (:wrong)))
       :effective-methods
       (list '("NO-SUCH-PACKAGE:FUNCTION" ((nil "COMMON-LISP:T")) nil t)
             '("CLIM-TESTS:NO-SUCH-FUNCTION" ((nil "COMMON-LISP:T")) nil t)
             '("CLIM-TESTS:KEPT-EXAMPLE" ((nil "COMMON-LISP:STRING" "COMMON-LISP:T")) nil t)
             *kept-example*))))

#+sbcl
(test kept-dispatch.without-the-internals-of-sbcl
  "Neither compiling nor loading fails when a later SBCL lacks what is used here."
  (let ((lists (kept-lists)))
    (dolist (name '("*FGENS*" "MAKE-EFFECTIVE-METHOD-FUNCTION-INTERNAL" "*PRECOMPILING-LAP*"
                    "ENSURE-FGEN" "*DFUN-CONSTRUCTORS*"))
      (with-pcl-name-missing (name)
        (finishes
          (funcall (compile nil `(lambda ()
                                   (climi::keep-dispatch-code
                                    :dispatch ,(subseq (getf lists :dispatch) 0 3)
                                    :effective-methods (,*kept-example*))))))))))

#+sbcl
(test kept-dispatch.switch
  (let ((climi::*keep-dispatch-code* nil))
    (is (not (example-kept-p :effective-methods (list *kept-example*))))))
