(in-package #:clim-internals)

;;; SBCL compiles the dispatch of a generic function and its effective methods when they are first
;;; needed, which is most of the time that the first window takes. It keeps what it has compiled
;;; under a key and asks for that key first. KEEP-DISPATCH-CODE has the SBCL that compiles McCLIM
;;; generate the code for a list of such keys, so that it is in the FASL. A list has names only.
;;; Whatever is missing, in SBCL or in the list, is left out.

(defvar *keep-dispatch-code* (not (member :mcclim-without-kept-dispatch-code *features*))
  "Whether files loaded from now on give SBCL the dispatch code that they have.")

(defun pcl-symbol (name)
  (or (find-symbol name "SB-PCL")
      (error "This SBCL has no ~A." name)))

(defun call-pcl (name &rest arguments)
  (apply (fdefinition (pcl-symbol name)) arguments))

(defun named-symbol (name)
  "The symbol that NAME, such as \"CLIM:PORT\", stands for. A list stands for a list."
  (if (consp name)
      (mapcar #'named-symbol name)
      (let* ((colon (position #\: name))
             (package (find-package (subseq name 0 colon))))
        (multiple-value-bind (symbol status)
            (when package
              (find-symbol (subseq name (1+ colon)) package))
          (if status symbol (error "There is no ~A." name))))))

(defun name-of-symbol (symbol)
  (if (consp symbol)
      (mapcar #'name-of-symbol symbol)
      (format nil "~A:~A" (package-name (symbol-package symbol)) (symbol-name symbol))))

(defun made-of-names-p (object)
  "Whether a key with OBJECT can be equal to a key in another Lisp."
  (typecase object
    (cons (and (made-of-names-p (car object)) (made-of-names-p (cdr object))))
    (symbol (or (null object) (and (symbol-package object) t)))
    ((or number character) t)))

;;; Keys can hold a symbol without a package, which MULTIPLE-VALUE-BIND of SBCL puts into each of
;;; its expansions. In a file :IGNORED stands for it. If an SBCL has no such symbol, its keys do not
;;; need this, or the code that has one is left out as before.

(defun ignored-symbol ()
  "The symbol without a package in the expansion of MULTIPLE-VALUE-BIND, or NIL."
  (labels ((search-in (form)
             (typecase form
               (cons (or (search-in (car form)) (search-in (cdr form))))
               (symbol (and form (null (symbol-package form)) form)))))
    (search-in (macroexpand-1 '(multiple-value-bind (first second) form body)))))

(defun key-for-file (key)
  (alexandria:if-let ((symbol (ignored-symbol)))
    (subst :ignored symbol key)
    key))

(defun key-from-file (key)
  (alexandria:if-let ((symbol (ignored-symbol)))
    (subst symbol :ignored key)
    key))

(defun with-keyword-check (function methods form)
  "FORM as SBCL compiles it for METHODS of FUNCTION. Before a function with keywords it puts a check
of them, or only of their number if a method takes all."
  (if (call-pcl "GF-REQUIRES-EMF-KEYWORD-CHECKS" function)
      (multiple-value-bind (keys start) (call-pcl "COMPUTE-APPLICABLE-KEYWORDS" function methods)
        (call-pcl "WRAP-WITH-APPLICABLE-KEYWORD-CHECK" form keys start))
      form))

(defun effective-method-code (function-name methods method-alist-p wrappers-p)
  "What SBCL keeps for the effective method of METHODS, each a list of qualifiers and names of
classes: lists of key, variables and lambda expression."
  (let* ((function (fdefinition (named-symbol function-name)))
         (methods (loop for (qualifiers . classes) in methods
                        collect (find-method function qualifiers
                                             (mapcar (alexandria:compose #'find-class
                                                                         #'named-symbol)
                                                     classes))))
         (form (with-keyword-check
                   function methods
                 (call-pcl "COMPUTE-EFFECTIVE-METHOD" function
                           (c2mop:generic-function-method-combination function) methods)))
         (kept (pcl-symbol "*FGENS*"))
         (before (symbol-value kept))
         (generated (make-hash-table :test #'equal)))
    ;; Another thread that compiles meanwhile only loses what it wanted to keep.
    (unwind-protect
         (progn (setf (symbol-value kept) generated)
                (call-pcl "MAKE-EFFECTIVE-METHOD-FUNCTION-INTERNAL" function form
                          method-alist-p wrappers-p))
      (setf (symbol-value kept) before))
    (loop for used-key being the hash-keys of generated using (hash-value generator)
          for key = (key-for-file used-key)
          when (made-of-names-p key)
            collect (list key (call-pcl "FGEN-GENSYMS" generator)
                          (call-pcl "FGEN-GENERATOR-LAMBDA" generator)))))

(defun dispatch-code (generator arguments)
  "The lambda expression that SBCL compiles for a kind of dispatch."
  (progv (list (pcl-symbol "*PRECOMPILING-LAP*")) '(t)
    (values (apply #'call-pcl generator arguments))))

(defun give-effective-method (key variables function lambda)
  (call-pcl "ENSURE-FGEN" (key-from-file key) variables function lambda 'mcclim))

(defun give-dispatch (generator arguments function)
  (let* ((generator (pcl-symbol generator))
         (kept (pcl-symbol "*DFUN-CONSTRUCTORS*"))
         (entries (assoc generator (symbol-value kept)))
         (entry (list arguments function 'mcclim nil)))
    (cond ((null entries)
           (push (list generator entry) (symbol-value kept)))
          ((not (assoc arguments (rest entries) :test #'equal))
           (push entry (rest entries))))))

(defmacro keep-dispatch-code (&key dispatch effective-methods)
  "Give SBCL the code for DISPATCH, lists of generator and arguments, and for EFFECTIVE-METHODS,
argument lists of EFFECTIVE-METHOD-CODE, when the file is loaded."
  #-sbcl (declare (ignore dispatch effective-methods))
  #+sbcl
  (let ((keys (make-hash-table :test #'equal)))
    `(when *keep-dispatch-code*
       (ignore-errors
        ,@(loop for (generator arguments) in dispatch
                for code = (ignore-errors (dispatch-code generator arguments))
                when code
                  collect `(give-dispatch ,generator ',arguments ,code))
        ,@(loop for arguments in effective-methods
                append (loop for (key variables lambda)
                               in (ignore-errors (apply #'effective-method-code arguments))
                             unless (gethash key keys)
                               collect `(give-effective-method ',key ',variables
                                                               (function ,lambda) ',lambda)
                             do (setf (gethash key keys) t)))
        nil))))
