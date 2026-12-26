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

(defun planted-share (defects share)
  "The part of DEFECTS that SHARE names, a string such as \"2/4\". The parts of
one count are disjoint and make up DEFECTS. All of DEFECTS if SHARE is NIL."
  (if (null share)
      defects
      (destructuring-bind (index count)
          (mapcar #'parse-integer (uiop:split-string share :separator "/"))
        (unless (<= 1 index count)
          (error "There is no share ~A of the planted defects." share))
        (loop for defect in defects
              for position from 0
              when (= (mod position count) (1- index))
                collect defect))))

(defun failing-property (properties seed)
  (loop for property in properties
        for failure = (outcome-failure (check-property (property-name property)
                                                       :seed seed :budget :quick))
        when failure
          return failure))

(defun property-left-out-p (property)
  (funcall (property-skip-reason property)))

(defun left-out-properties (suites)
  "The properties of SUITES that do not run in this budget or on this machine, as
lists of the name and the reason. No planted defect is tried on them."
  (sort (remove-duplicates
         (loop for suite in suites
               append (loop for property in (suite-properties suite)
                            for reason = (property-left-out-p property)
                            when reason
                              collect (list (property-name property) reason)))
         :key #'first)
        #'string< :key #'first))

(defun sound-properties (suite seed)
  "The properties of SUITE that pass on the unmodified code."
  (loop for property in (remove-if #'property-left-out-p (suite-properties suite))
        if (or (property-known-failure property)
               (failing-property (list property) seed))
          do (format t "~&PLANTED-SKIPPED ~(~A~): fails without a planted defect~%"
                     (property-name property))
        else
          collect property))

(defun sound-pins (suite)
  "The pinned cases of SUITE that pass on the unmodified code, whatever the seed,
as lists of a property and its descriptors."
  (loop for property in (suite-properties suite)
        unless (or (property-known-failure property)
                   (property-left-out-p property))
          append (loop for descriptors in (pinned-descriptors property)
                       unless (run-pinned property descriptors)
                         collect (cons property descriptors))))

(defun catching-pin (pins)
  "The first of PINS that fails and its condition. A timeout does not count,
because it depends on the machine."
  (loop for pin in pins
        for condition = (run-pinned (first pin) (rest pin))
        when (and condition (not (typep condition 'sb-ext:timeout)))
          return (values pin condition)))

(defun first-tried (property properties)
  "PROPERTIES, with PROPERTY at the front if it is one of them."
  (if (member property properties)
      (cons property (remove property properties))
      properties))

(defun check-planted-defect (defect pins properties seed)
  "Return true if a pinned case catches DEFECT. The random trials of SEED run as
well and are reported, but whether they catch it depends on the seed."
  (let ((name (planted-defect-name defect)))
    (multiple-value-bind (pin condition failure)
        (call-with-planted-defect
         name
         (lambda ()
           (multiple-value-bind (pin condition) (catching-pin pins)
             (values pin condition
                     (let ((*shrink-failures* (null pin)))
                       (failing-property (first-tried (first pin) properties) seed))))))
      (when pin
        (with-descriptor-syntax
          (format t "~&PLANTED-CAUGHT ~(~A~) by ~(~A~)~{ ~S~}~%  condition: ~A~%"
                  name (property-name (first pin)) (rest pin)
                  (describe-condition condition))))
      (cond ((null failure)
             (format t "~&PLANTED-MISSED ~(~A~) by the random trials of seed ~D~%"
                     name seed))
            (pin
             (format t "  random:    ~A~%" (failure-line failure)))
            (t
             (format t "~&PLANTED-UNPINNED ~(~A~): only random trials catch it~%" name)
             (report-failure failure)))
      (unless (or pin failure)
        (format t "~&PLANTED-SURVIVED ~(~A~)~%" name))
      (finish-output)
      (values (and pin t) (and failure t)))))

(defun check-planted-defects (suite &key (seed (default-seed))
                                      (share (environment-value "MCCLIM_PROPERTY_SHARE")))
  "Install each defect of SUITE, or of the SHARE of them, in turn and run the pinned cases of the defect's
own suite, then its random trials, quick budget. Return true if a pinned case
caught every defect. Needs MCCLIM_PROPERTY_PLANTED=1 and an image without a
normal run."
  (unless (equal (environment-value "MCCLIM_PROPERTY_PLANTED") "1")
    (error "CHECK-PLANTED-DEFECTS runs only with MCCLIM_PROPERTY_PLANTED=1."))
  (claim-image :planted)
  (print-run-line seed (find-budget :quick))
  (let* ((suite (find-suite suite))
         (defects (planted-share (suite-planted-defects suite) share))
         (suites (remove-duplicates (mapcar #'planted-defect-suite defects)))
         (pins (loop for name in suites collect (cons name (sound-pins name))))
         (sound (loop for name in suites
                      collect (cons name (sound-properties name seed))))
         (left-out (left-out-properties suites))
         (pinned 0)
         (by-trials 0))
    (dolist (defect defects)
      (multiple-value-bind (pinned-p random-p)
          (let ((suite (planted-defect-suite defect)))
            (check-planted-defect defect (cdr (assoc suite pins))
                                  (cdr (assoc suite sound)) seed))
        (when pinned-p (incf pinned))
        (when random-p (incf by-trials))))
    (format t "~&~:{PLANTED-LEFT-OUT ~(~A~): ~A~%~}" left-out)
    (format t "~&PLANTED-SUMMARY defects=~D pinned=~D random=~D left-out=~D~%"
            (length defects) pinned by-trials (length left-out))
    (finish-output)
    (and defects (= pinned (length defects)))))
