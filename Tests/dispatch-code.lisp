;;; Records what SBCL compiles for the dispatch of generic functions while windows open, for
;;; scripts/keep-dispatch-code. The kept code of McCLIM must not be loaded.

(in-package "CLIM-INTERNALS")

(defvar *effective* '() "Lists of function, methods, the two flags and classes of arguments.")
(defvar *classes* '() "The function that looks for its methods, and the classes of its arguments.")
(defvar *dispatch* '() "Lists of generator and arguments.")

(defun methods-in-form (form)
  (let ((methods '()))
    (labels ((walk (object)
               (typecase object
                 (cons (walk (car object)) (walk (cdr object)))
                 (method (pushnew object methods)))))
      (walk form))
    (nreverse methods)))

(defun start-recording ()
  (sb-int:encapsulate (pcl-symbol "CACHE-MISS-VALUES-INTERNAL") 'record
                      (lambda (original function information wrappers classes &rest arguments)
                        (let ((*classes* (cons function classes)))
                          (apply original function information wrappers classes arguments))))
  (sb-int:encapsulate (pcl-symbol "MAKE-EFFECTIVE-METHOD-FUNCTION-INTERNAL") 'record
                      (lambda (original function form method-alist-p wrappers-p)
                        (push (list function (methods-in-form form)
                                    (and method-alist-p t) (and wrappers-p t)
                                    (when (eq function (first *classes*))
                                      (rest *classes*)))
                              *effective*)
                        (funcall original function form method-alist-p wrappers-p)))
  (sb-int:encapsulate (pcl-symbol "GET-DFUN-CONSTRUCTOR") 'record
                      (lambda (original generator &rest arguments)
                        (let ((before (kept-dispatches generator)))
                          (multiple-value-prog1 (apply original generator arguments)
                            (dolist (entry (ldiff (kept-dispatches generator) before))
                              (push (list (symbol-name generator) (first entry)) *dispatch*)))))))

(defun kept-dispatches (generator)
  (rest (assoc generator (symbol-value (pcl-symbol "*DFUN-CONSTRUCTORS*")))))

(defun loaded-with-mcclim-p (names)
  "Whether NAMES are of packages that every program with McCLIM has, so not of ASDF or a test."
  (loop for name in (alexandria:flatten names)
        for package = (subseq name 0 (position #\: name))
        never (or (string= package "CLIM-SPEED") (string= package "KEYWORD")
                  (alexandria:starts-with-subseq "ASDF" package)
                  (alexandria:starts-with-subseq "LOG4CL" package))))

(defun leads-to-used-key-p (arguments)
  (let ((code (ignore-errors (apply #'effective-method-code arguments))))
    (and code
         (loop for (key) in code
               always (gethash (key-from-file key) (symbol-value (pcl-symbol "*FGENS*")))))))

(defun recorded-effective-method (function methods method-alist-p wrappers-p classes)
  "The arguments of EFFECTIVE-METHOD-CODE, if they lead to a key that SBCL has used, with the
classes of the call if these are enough."
  (ignore-errors
   (let ((name (name-of-symbol (c2mop:generic-function-name function))))
     (flet ((try (names list-of-names)
              (let ((arguments (list name names method-alist-p wrappers-p)))
                (when (and (loaded-with-mcclim-p (cons name list-of-names))
                           (leads-to-used-key-p arguments))
                  arguments))))
       (or (ignore-errors
            (when (and classes
                       (alexandria:set-equal methods (methods-for-classes function classes)))
              (let ((names (mapcar #'name-of-specializer classes)))
                (try (cons :classes names) names))))
           (let ((names (loop for method in methods
                              collect (cons (method-qualifiers method)
                                            (mapcar #'name-of-specializer
                                                    (c2mop:method-specializers method))))))
             (try names (remove-if #'consp (mapcan (lambda (name) (copy-list (rest name)))
                                                   names)))))))))

(defun one-of-each-method-list (effective)
  "Calls with different classes can have the same methods; one of them is enough."
  (remove-duplicates (stable-sort (copy-list effective) (lambda (one other)
                                                          (and (null (fifth one)) (fifth other))))
                     :test #'equal :key (lambda (entry) (subseq entry 0 4))))

(defun recorded-lists ()
  (flet ((in-order (list)
           (sort (remove-duplicates list :test #'equal) #'string<
                 :key (lambda (entry) (with-standard-io-syntax (prin1-to-string entry))))))
    (values (in-order (remove-if-not (lambda (entry) (made-of-names-p (second entry)))
                                     *dispatch*))
            (in-order (loop for entry in (one-of-each-method-list *effective*)
                            for recorded = (apply #'recorded-effective-method entry)
                            when recorded collect recorded)))))

(defun write-lists (pathname dispatch effective-methods)
  (with-open-file (stream pathname :direction :output :if-exists :supersede)
    (let ((*package* (find-package "CLIM-INTERNALS")) (*print-case* :downcase)
          (*print-pretty* t) (*print-right-margin* 100))
      (format stream ";;; Written by scripts/keep-dispatch-code, see dispatch-code.lisp.~%~%")
      (format stream "(in-package \"CLIM-INTERNALS\")~%~%(keep-dispatch-code~% :dispatch~% (")
      (format stream "~{~S~^~%  ~}" dispatch)
      (format stream ")~% :effective-methods~% (~{~S~^~%  ~}))~%" effective-methods))))

(defun read-lists (pathname)
  (with-open-file (stream pathname)
    (let ((*package* (find-package "CLIM-INTERNALS")))
      (loop for form = (read stream)
            when (eq (first form) 'keep-dispatch-code)
              return (values (getf (rest form) :dispatch)
                             (getf (rest form) :effective-methods))))))

(defun check-lists (pathname)
  "New and changed methods make a list worse, not wrong. Return whether it is still good."
  (multiple-value-bind (dispatch effective) (recorded-lists)
    (multiple-value-bind (kept-dispatch kept-effective) (read-lists pathname)
      (let* ((missing (+ (length (set-difference dispatch kept-dispatch :test #'equal))
                         (length (set-difference effective kept-effective :test #'equal))))
             (all (+ (length dispatch) (length effective)))
             (good (<= missing (* 1/5 all))))
        (format t "~&~:[FAIL~;PASS~]: ~A lacks ~D of the ~D pieces of code that SBCL compiled~%"
                good (file-namestring pathname) missing all)
        good))))
