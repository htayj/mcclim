(cl:in-package #:clim-properties)

(defstruct (planted-defect (:copier nil))
  (name (error "required") :read-only t)
  (suite (error "required") :read-only t)
  (function nil :read-only t)
  (method nil :read-only t)
  (make-replacement (error "required") :read-only t))

(defvar *planted-defects* (make-hash-table :test 'equal))

(defun find-planted-defect (designator)
  (or (gethash (string-upcase designator) *planted-defects*)
      (error "There is no planted defect named ~A." designator)))

(defun register-planted-defect (defect)
  (setf (gethash (symbol-name (planted-defect-name defect)) *planted-defects*) defect))

(defmacro define-planted-defect (name (&key suite function method) replacement)
  "Register a mutant of a function, named as for FDEFINITION, or of a method,
given as (generic-function qualifier* (specializer*)). REPLACEMENT evaluates to
the new function and may call the original with CALL-ORIGINAL."
  (check-type name (and symbol (not null)))
  (check-type suite keyword)
  (unless (alexandria:xor function method)
    (error "Planted defect ~S needs either :FUNCTION or :METHOD." name))
  (alexandria:with-gensyms (original arguments)
    `(progn
       (register-planted-defect
        (make-planted-defect
         :name ',name :suite ,suite :function ',function :method ',method
         :make-replacement
         (lambda (,original)
           (flet ((call-original (&rest ,arguments) (apply ,original ,arguments)))
             (declare (ignorable #'call-original))
             ,replacement))))
       ',name)))

(defun find-designated-method (designator)
  (destructuring-bind (name &rest qualifiers-and-specializers) designator
    (find-method (fdefinition name)
                 (butlast qualifiers-and-specializers)
                 (loop for specializer in (alexandria:lastcar qualifiers-and-specializers)
                       collect (if (typep specializer '(cons (eql eql)))
                                   (sb-mop:intern-eql-specializer
                                    (eval (second specializer)))
                                   (find-class specializer))))))

(defun make-mutant-method (method make-replacement)
  (let ((original (sb-mop:method-function method)))
    (make-instance 'standard-method
                   :qualifiers (method-qualifiers method)
                   :specializers (sb-mop:method-specializers method)
                   :lambda-list (sb-mop:method-lambda-list method)
                   :function (lambda (arguments next-methods)
                               (apply (funcall make-replacement
                                               (lambda (&rest arguments)
                                                 (funcall original arguments next-methods)))
                                      arguments)))))

(defun install-planted-defect (defect)
  "Install the mutant and return a function that restores the original."
  (let ((make-replacement (planted-defect-make-replacement defect))
        (name (planted-defect-function defect)))
    (sb-ext:without-package-locks
      (if name
          (let ((original (fdefinition name)))
            (setf (fdefinition name) (funcall make-replacement original))
            (lambda ()
              (sb-ext:without-package-locks
                (setf (fdefinition name) original))))
          (let* ((original (find-designated-method (planted-defect-method defect)))
                 (generic-function (sb-mop:method-generic-function original)))
            (add-method generic-function (make-mutant-method original make-replacement))
            (lambda ()
              (sb-ext:without-package-locks
                (add-method generic-function original))))))))

(defun call-with-planted-defect (name function)
  (let ((restore (install-planted-defect (find-planted-defect name))))
    (unwind-protect (funcall function)
      (funcall restore))))

(defmacro with-planted-defect ((name) &body body)
  `(call-with-planted-defect ',name (lambda () ,@body)))

(defun suite-planted-defects (suite)
  (sort (loop for defect being the hash-values of *planted-defects*
              when (suite-includes-p suite (planted-defect-suite defect))
                collect defect)
        #'string< :key #'planted-defect-name))

(defun failing-property (properties seed)
  (loop for property in properties
        for failure = (outcome-failure (check-property (property-name property)
                                                       :seed seed :budget :quick))
        when failure
          return failure))

(defun sound-properties (suite seed)
  "The properties of SUITE that pass on the unmodified code."
  (loop for property in (suite-properties suite)
        for reason = (cond ((funcall (property-skip-reason property)))
                           ((or (property-known-failure property)
                                (failing-property (list property) seed))
                            "fails without a planted defect"))
        if reason
          do (format t "~&PLANTED-SKIPPED ~(~A~): ~A~%" (property-name property) reason)
        else
          collect property))

(defun check-planted-defects (suite &key (seed (default-seed)))
  "Install each defect of SUITE in turn and run the properties of the defect's
own suite, quick budget, until one fails. Return true if every defect was
caught. Needs MCCLIM_PROPERTY_PLANTED=1 and an image without a normal run."
  (unless (equal (environment-value "MCCLIM_PROPERTY_PLANTED") "1")
    (error "CHECK-PLANTED-DEFECTS runs only with MCCLIM_PROPERTY_PLANTED=1."))
  (claim-image :planted)
  (print-run-line seed (find-budget :quick))
  (let* ((suite (find-suite suite))
         (defects (suite-planted-defects suite))
         (sound (alexandria:alist-hash-table
                 (loop for name in (remove-duplicates
                                    (mapcar #'planted-defect-suite defects))
                       collect (cons name (sound-properties name seed)))))
         (survivors '()))
    (dolist (defect defects)
      (let* ((name (planted-defect-name defect))
             (failure (call-with-planted-defect
                       name
                       (lambda ()
                         (failing-property (gethash (planted-defect-suite defect) sound)
                                           seed)))))
        (cond (failure
               (format t "~&PLANTED-CAUGHT ~(~A~) by ~(~A~)~%" name
                       (property-name (failure-property failure)))
               (report-failure failure))
              (t
               (format t "~&PLANTED-SURVIVED ~(~A~)~%" name)
               (push name survivors)))))
    (format t "~&PLANTED-SUMMARY defects=~D caught=~D survived=~D~%"
            (length defects) (- (length defects) (length survivors))
            (length survivors))
    (finish-output)
    (and defects (null survivors))))
