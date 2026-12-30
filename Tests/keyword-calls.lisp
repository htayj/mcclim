;;; Calls of the functions of DEFINE-KEYWORD-GENERIC by a program. scripts/test runs this in a
;;; McCLIM compiled with :MCCLIM-STRICT-KEYWORDS, and scripts/keep-dispatch-code --check in one
;;; without.

(in-package "CLIM-USER")

(defclass measured () ())
(defclass enlarged (measured) ())

(defmethod compose-space ((thing measured) &key width height)
  (list :measured width height))

(climi::define-keyword-generic weigh (thing &key unit)
  (:method ((thing measured) &key (unit :gram))
    (list :weighs unit)))

(defun strict-keywords-p ()
  (not (member '&allow-other-keys (c2mop:generic-function-lambda-list #'weigh))))

(defun compile-call (form)
  "A function that evaluates FORM, and the number of warnings at compile time."
  (let ((warnings 0))
    (values (handler-bind ((warning (lambda (warning)
                                      (incf warnings)
                                      (muffle-warning warning))))
              (compile nil `(lambda () ,form)))
            warnings)))

(defun outcome (function)
  (handler-case (funcall function)
    (program-error () :program-error)
    (error (condition) (type-of condition))))

(defun check-outcome (expected form)
  (let ((outcome (outcome (compile-call form))))
    (assert (equal expected outcome) () "~S gave ~S and not ~S" form outcome expected)))

(defun check-wrong-keywords ()
  (check-outcome '(:measured 1 nil) '(compose-space (make-instance 'measured) :width 1))
  (check-outcome :program-error '(compose-space (make-instance 'measured) :widht 1))
  (check-outcome :program-error '(compose-space (make-instance 'measured) :width 1 :widht 1))
  (check-outcome :program-error '(funcall #'compose-space (make-instance 'measured) :widht 1))
  (dolist (form '((apply #'compose-space (make-instance 'measured) (list :widht 1))
                  (let ((function #'compose-space))
                    (declare (notinline funcall))
                    (funcall function (make-instance 'measured) :widht 1))))
    (check-outcome (if (strict-keywords-p) :program-error '(:measured nil nil)) form))
  (check-outcome :program-error '(weigh (make-instance 'measured) :untt 1))
  (check-outcome '(:measured nil 2)
                 '(compose-space (make-instance 'measured) :widht 1 :height 2
                                                           :allow-other-keys t))
  (check-outcome :program-error
                 '(setf (gadget-value (make-instance 'climi::value-gadget) :invoke-calback t) 1))
  (let ((warnings (nth-value 1 (compile-call '(weigh (make-instance 'measured) :untt 1)))))
    (assert (eq (plusp warnings) (strict-keywords-p)) () "~D warnings" warnings)))

(defun check-keywords-of-programs ()
  "A keyword that only a method of the program has, in a call compiled before the method."
  (let ((call (compile-call '(compose-space (make-instance 'enlarged) :width 2 :factor 3)))
        (wrong (compile-call '(compose-space (make-instance 'enlarged) :factr 3))))
    (assert (eq :program-error (outcome call)))
    (eval '(defmethod compose-space ((thing enlarged) &key width height (factor 1))
            (declare (ignore height))
            (list :enlarged (* width factor))))
    (assert (equal '(:enlarged 6) (outcome call)))
    (assert (equal '(:enlarged 6) (outcome call)))
    (assert (eq :program-error (outcome wrong)))
    (let ((traced (with-output-to-string (*trace-output*)
                    (eval '(trace compose-space))
                    (unwind-protect (funcall call)
                      (eval '(untrace compose-space))))))
      (assert (search "COMPOSE-SPACE" traced)))
    (eval '(defmethod compose-space :around ((thing enlarged) &key &allow-other-keys)
            (list :around (call-next-method))))
    (assert (equal '(:around (:enlarged 6)) (outcome call)))
    (remove-method #'compose-space (find-method #'compose-space '(:around)
                                                (list (find-class 'enlarged))))
    (assert (equal '(:enlarged 6) (outcome call)))
    (remove-method #'compose-space (find-method #'compose-space '()
                                                (list (find-class 'enlarged))))
    (assert (eq :program-error (outcome call)))))

(defun check-replaced-function ()
  "An ordinary function takes the place of a generic one, with a keyword that that did not have."
  (let ((call (compile-call '(weigh (make-instance 'measured) :scale 2))))
    (assert (eq :program-error (outcome call)))
    (let ((generic #'weigh))
      (unwind-protect
           (progn (setf (fdefinition 'weigh) (lambda (thing &key scale)
                                               (declare (ignore thing))
                                               (list :scale scale)))
                  (assert (equal '(:scale 2) (outcome call))))
        (setf (fdefinition 'weigh) generic)))
    (assert (eq :program-error (outcome call)))))

(defun keyword-generics ()
  "The names of the functions of DEFINE-KEYWORD-GENERIC in McCLIM. Strict ones cannot be told."
  (let ((names '()))
    (flet ((note (name)
             (when (and (fboundp name) (compiler-macro-function name)
                        (typep (fdefinition name) 'generic-function))
               (pushnew name names :test #'equal))))
      (do-symbols (symbol "CLIM-INTERNALS")
        (when (eql 0 (search "CLIM" (package-name (or (symbol-package symbol) "NONE"))))
          (note symbol)
          (note `(setf ,symbol)))))
    names))

(defun check-all-keyword-generics ()
  (let ((names (keyword-generics)))
    (assert (if (strict-keywords-p) (null names) (< 55 (length names))) () "~S" names)
    (dolist (name names)
      (let* ((lambda-list (c2mop:generic-function-lambda-list (fdefinition name)))
             (required (climi::count-required-arguments lambda-list)))
        (assert (member '&allow-other-keys lambda-list))
        (check-outcome :program-error
                       `(funcall #',name ,@(make-list required) :no-such-keyword 1))))))

(defun check-keyword-calls ()
  (check-wrong-keywords)
  (check-keywords-of-programs)
  (check-replaced-function)
  (check-all-keyword-generics)
  (format t "~&PASS: calls with keywords, McCLIM compiled ~:[without~;with~] strict keywords~%"
          (strict-keywords-p))
  t)
