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
  (gethash (climi::key-from-file key) (symbol-value (climi::pcl-symbol "*FGENS*"))))

#+sbcl
(defun without-identity (form)
  "FORM with names in place of symbols without a package. Each file has its own."
  (typecase form
    (cons (cons (without-identity (car form)) (without-identity (cdr form))))
    (symbol (if (symbol-package form) form (symbol-name form)))
    (t form)))

#+sbcl
(defun holds-p (object tree)
  (if (consp tree)
      (or (holds-p object (car tree)) (holds-p object (cdr tree)))
      (eq object tree)))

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
  "All that was loaded is what this SBCL generates now under the same key. With an SBCL whose keys
McCLIM can no longer write to a file, nothing is found again. Its windows then open as without the
kept code, so that is told and is no failure."
  (let ((all 0) (compared 0) (with-symbol 0))
    (dolist (arguments (getf (kept-lists) :effective-methods))
      (loop for (key nil lambda) in (ignore-errors
                                     (apply #'climi::effective-method-code arguments))
            for kept = (kept-by-sbcl key)
            do (incf all)
               (when kept
                 (is (equal (without-identity lambda)
                            (without-identity (climi::call-pcl "FGEN-GENERATOR-LAMBDA" kept))))
                 (incf compared)
                 (when (holds-p :ignored key)
                   (incf with-symbol)))))
    (format t "~&Kept effective methods found again: ~D of ~D, ~D of them with a symbol of SBCL~%"
            compared all with-symbol)))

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
    (remhash (climi::key-from-file key) (symbol-value (climi::pcl-symbol "*FGENS*")))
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
    (dolist (name '("*FGENS*" "WRAP-WITH-APPLICABLE-KEYWORD-CHECK"
                    "MAKE-EFFECTIVE-METHOD-FUNCTION-INTERNAL" "*PRECOMPILING-LAP*" "ENSURE-FGEN"
                    "*DFUN-CONSTRUCTORS*"))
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

#+sbcl
(defgeneric kept-values (first)
  (:method ((first integer)) (values first 1 2))
  (:method :after ((first integer)) first))

#+sbcl
(test kept-dispatch.without-the-symbol-of-sbcl
  "An SBCL that puts no symbol of its own into its keys, or another one, loses code and no more."
  (let ((original #'climi::ignored-symbol)
        (arguments '("CLIM-TESTS:KEPT-VALUES"
                     ((nil "COMMON-LISP:INTEGER") ((:after) "COMMON-LISP:INTEGER"))
                     nil t)))
    (dolist (symbol (list nil (make-symbol "OTHER")))
      (unwind-protect
           (progn (setf (fdefinition 'climi::ignored-symbol) (constantly symbol))
                  (finishes (funcall (compile nil `(lambda ()
                                                     (climi::keep-dispatch-code
                                                      :effective-methods
                                                      (,*kept-example* ,arguments))))))
                  (is (example-kept-p :effective-methods (list *kept-example*))))
        (setf (fdefinition 'climi::ignored-symbol) original))
      (is (equal '(1 2) (kept-example 1 2)))
      (is (equal '(1 1 2) (multiple-value-list (kept-values 1)))))))

#+sbcl
(test kept-dispatch.key-for-file
  (let ((symbol (climi::ignored-symbol)))
    (is (not (null symbol)))
    (let ((key `(a (b ,symbol) . ,symbol)))
      (is (climi::made-of-names-p (climi::key-for-file key)))
      (is (equal key (climi::key-from-file (climi::key-for-file key)))))
    (is (not (climi::made-of-names-p (climi::key-for-file (list (make-symbol "ELSE"))))))))

#+sbcl
(defgeneric kept-keywords (first &key &allow-other-keys)
  (:method ((first integer) &key size) (list first size)))

#+sbcl
(test kept-dispatch.function-with-keywords
  "The key is the one that SBCL uses for a call."
  (let* ((table (symbol-value (climi::pcl-symbol "*FGENS*")))
         (key (climi::key-from-file
               (first (first (climi::effective-method-code
                              "CLIM-TESTS:KEPT-KEYWORDS" '((nil "COMMON-LISP:INTEGER")) nil t))))))
    (is (not (null key)))
    (remhash key table)
    (reinitialize-instance #'kept-keywords)
    (is (equal '(1 2) (funcall 'kept-keywords 1 :size 2)))
    (is (not (null (gethash key table))))
    (signals program-error (funcall 'kept-keywords 1 :size))))

#+sbcl
(defgeneric kept-shape (shape)
  (:method ((shape (eql :circle))) shape)
  (:method ((shape symbol)) (list shape)))

#+sbcl
(test kept-dispatch.method-for-one-object
  (let ((methods '(((nil (:eql "KEYWORD:CIRCLE")) (nil "COMMON-LISP:SYMBOL")))))
    (is (equal (first methods)
               (loop for method in (climi::named-methods #'kept-shape (first methods))
                     collect (cons (method-qualifiers method)
                                   (mapcar #'climi::name-of-specializer
                                           (c2mop:method-specializers method))))))
    (is (not (null (climi::effective-method-code "CLIM-TESTS:KEPT-SHAPE" (first methods) nil t))))
    (signals error (climi::effective-method-code
                    "CLIM-TESTS:KEPT-SHAPE" '(:classes "COMMON-LISP:SYMBOL") nil t))))

#+sbcl
(defvar *growth* '())

#+sbcl
(defgeneric kept-growing (first)
  (:method ((first integer)) (list first)))

#+sbcl
(test kept-dispatch.compiling-finds-the-methods-of-now
  "A list with the classes of a call needs no renewal when a method is added or removed."
  (flet ((key ()
           (climi::key-from-file
            (first (first (climi::effective-method-code
                           "CLIM-TESTS:KEPT-GROWING" '(:classes "COMMON-LISP:FIXNUM") nil t)))))
         (used-p (key)
           (let ((table (symbol-value (climi::pcl-symbol "*FGENS*"))))
             (remhash key table)
             (reinitialize-instance #'kept-growing)
             (kept-growing 1)
             (nth-value 1 (gethash key table)))))
    (setf *growth* '())
    (let ((method (compile nil '(lambda ()
                                 (defmethod kept-growing :before ((first integer))
                                   (push first *growth*))))))
      (let ((added (funcall method)))
        (unwind-protect
             (progn (is (equal '(1) (kept-growing 1)))
                    (is (equal '(1) *growth*))
                    (is (not (null (key))))
                    (is (used-p (key))))
          (remove-method #'kept-growing added))
        (is (equal '(1) (kept-growing 1)))))))
