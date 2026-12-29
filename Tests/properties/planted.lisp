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

;;; A stand-in is stale when what it replaces has got other arguments. Its error about them
;;; would look like a defect that a property has caught.

(defun function-arguments (function)
  "The lambda list of FUNCTION, or (&REST ARGUMENTS) if it is not known."
  (let ((lambda-list (if (typep function 'generic-function)
                         (sb-mop:generic-function-lambda-list function)
                         (sb-kernel:%fun-lambda-list function))))
    (if (listp lambda-list)
        (substitute '&rest 'sb-int:&more lambda-list)
        '(&rest arguments))))

(defun argument-range (lambda-list)
  "The least and the greatest number of positional arguments, the latter NIL if there is
none, the names of the keyword arguments, and whether any others are allowed."
  (multiple-value-bind (required optional rest keywords allow-other-keys aux keyp)
      (alexandria:parse-ordinary-lambda-list lambda-list :normalize nil :allow-specializers t)
    (declare (ignore aux))
    (values (length required)
            (unless (or rest keyp)
              (+ (length required) (length optional)))
            (+ (length required) (length optional))
            (mapcar (lambda (keyword)
                      (let ((name (if (consp keyword) (first keyword) keyword)))
                        (if (consp name) (first name) (alexandria:make-keyword name))))
                    keywords)
            (or allow-other-keys (and rest (not keyp))))))

(defun arguments-that-do-not-fit (accepted given)
  "Why a function with the lambda list ACCEPTED cannot take each call that fits GIVEN, or NIL."
  (multiple-value-bind (least most positional keywords open-p) (argument-range accepted)
    (multiple-value-bind (given-least given-most given-positional given-keywords given-open-p)
        (argument-range given)
      (cond ((> least given-least)
             (format nil "it needs ~D arguments and can get ~D" least given-least))
            ((and most (or (null given-most) (> given-most most)))
             (format nil "it takes ~D arguments at most and can get more" most))
            ((and (null most) (not open-p) (> given-positional positional))
             (format nil "it takes ~D arguments before the keywords and can get ~D"
                     positional given-positional))
            ((and (null most) (null given-most) (not open-p))
             (let ((missing (set-difference given-keywords keywords)))
               (cond (missing (format nil "it does not take ~{~S~^, ~}" missing))
                     (given-open-p "it does not take all keyword arguments"))))))))

(defun call-that-does-not-fit (range arguments)
  "Why a function with RANGE, a list of the values of ARGUMENT-RANGE, cannot be called with
ARGUMENTS, or NIL."
  (destructuring-bind (least most positional keywords open-p) range
    (let ((count (length arguments)))
      (cond ((< count least) (format nil "it needs ~D arguments and got ~D" least count))
            ((and most (> count most)) (format nil "it takes ~D arguments and got ~D" most count))
            ((or most open-p) nil)
            (t
             (loop with rest = (nthcdr positional arguments)
                   for (keyword) on rest by #'cddr
                   unless (or (member keyword keywords) (eq keyword :allow-other-keys)
                              (getf rest :allow-other-keys))
                     return (format nil "it does not take ~S" keyword)))))))

(define-condition stale-planted-defect (error)
  ((name :initarg :name :reader stale-planted-defect-name)
   (reason :initarg :reason :reader stale-planted-defect-reason))
  (:report (lambda (condition stream)
             (format stream "The planted defect ~(~A~) is stale: ~A."
                     (stale-planted-defect-name condition)
                     (stale-planted-defect-reason condition)))))

(sb-ext:defglobal **stale-call** nil)
(setf (documentation '**stale-call** 'variable)
      "Why a call in the running defect had the wrong arguments, in any process, or NIL.")

(defun check-call (name what range arguments)
  (let ((reason (call-that-does-not-fit range arguments)))
    (when reason
      (let ((reason (format nil "~A was called with wrong arguments, ~A" what reason)))
        (setf **stale-call** reason)
        (error 'stale-planted-defect :name name :reason reason)))))

(defun method-arguments (method)
  "What METHOD takes. A call may have the keyword arguments of the other methods too."
  (let ((lambda-list (sb-mop:method-lambda-list method)))
    (if (and (member '&key lambda-list) (not (member '&allow-other-keys lambda-list)))
        (let ((end (or (position '&aux lambda-list) (length lambda-list))))
          (append (subseq lambda-list 0 end) '(&allow-other-keys)))
        lambda-list)))

(defun replaced-arguments (defect)
  "The lambda list of what DEFECT replaces."
  (if (planted-defect-function defect)
      (function-arguments (fdefinition (planted-defect-function defect)))
      (sb-mop:method-lambda-list (find-designated-method (planted-defect-method defect)))))

(defun stale-defect-reason (defect)
  "Why the stand-in of DEFECT cannot take the calls of what it replaces, or NIL."
  (handler-case (arguments-that-do-not-fit
                 (function-arguments (funcall (planted-defect-make-replacement defect)
                                              (constantly nil)))
                 (replaced-arguments defect))
    (error (condition)
      (format nil "it cannot be compared: ~A" condition))))

(defun stand-in-range (defect)
  (multiple-value-list
   (argument-range (function-arguments (funcall (planted-defect-make-replacement defect)
                                                (constantly nil))))))

(defun make-checked-replacement (defect range original original-range)
  "The stand-in of DEFECT, which reports a call with wrong arguments, of itself or of the
ORIGINAL."
  (let* ((name (planted-defect-name defect))
         (replacement (funcall (planted-defect-make-replacement defect)
                               (lambda (&rest arguments)
                                 (check-call name "the original" original-range arguments)
                                 (apply original arguments)))))
    (lambda (&rest arguments)
      (check-call name "the stand-in" range arguments)
      (apply replacement arguments))))

(defun find-designated-method (designator)
  (destructuring-bind (name &rest qualifiers-and-specializers) designator
    (find-method (fdefinition name)
                 (butlast qualifiers-and-specializers)
                 (loop for specializer in (alexandria:lastcar qualifiers-and-specializers)
                       collect (if (typep specializer '(cons (eql eql)))
                                   (sb-mop:intern-eql-specializer
                                    (eval (second specializer)))
                                   (find-class specializer))))))

(defun make-mutant-method (method defect)
  (let ((original (sb-mop:method-function method))
        (range (stand-in-range defect))
        (original-range (multiple-value-list (argument-range (method-arguments method)))))
    (make-instance 'standard-method
                   :qualifiers (method-qualifiers method)
                   :specializers (sb-mop:method-specializers method)
                   :lambda-list (sb-mop:method-lambda-list method)
                   :function (lambda (arguments next-methods)
                               (apply (make-checked-replacement
                                       defect range
                                       (lambda (&rest arguments)
                                         (funcall original arguments next-methods))
                                       original-range)
                                      arguments)))))

(defun install-planted-defect (defect)
  "Install the mutant and return a function that restores the original."
  (let ((name (planted-defect-function defect))
        (reason (stale-defect-reason defect)))
    (when reason
      (error 'stale-planted-defect :name (planted-defect-name defect) :reason reason))
    (sb-ext:without-package-locks
      (if name
          (let ((original (fdefinition name)))
            (setf (fdefinition name)
                  (make-checked-replacement
                   defect (stand-in-range defect) original
                   (multiple-value-list (argument-range (function-arguments original)))))
            (lambda ()
              (sb-ext:without-package-locks
                (setf (fdefinition name) original))))
          (let* ((original (find-designated-method (planted-defect-method defect)))
                 (generic-function (sb-mop:method-generic-function original)))
            (add-method generic-function (make-mutant-method original defect))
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

(defun failure-in-one-line (failure)
  (format nil "trial ~D: ~{~A~^ ~}"
          (failure-trial failure)
          (remove "" (uiop:split-string (princ-to-string (failure-condition failure))
                                        :separator '(#\Space #\Tab #\Newline))
                  :test #'string=)))

(defun sound-properties (suite seed)
  "The properties of SUITE that pass on the unmodified code."
  (loop for property in (remove-if #'property-left-out-p (suite-properties suite))
        for failure = (unless (property-known-failure property)
                        (failing-property (list property) seed))
        if (or failure (property-known-failure property))
          do (format t "~&PLANTED-SKIPPED ~(~A~): fails without a planted defect~@[, ~A~]~%"
                     (property-name property) (and failure (failure-in-one-line failure)))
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

(defgeneric law-failure-p (condition)
  (:documentation "Whether CONDITION says that a law does not hold, in contrast to an error on the
way to it, which can come from the stand-in itself.")
  (:method (condition)
    (declare (ignore condition))
    nil)
  (:method ((condition property-violation))
    t))

(defun catching-pin (pins)
  "The first of PINS that a law fails for, or else the first that ends with an error, and its
condition. A timeout does not count, because it depends on the machine."
  (loop with error-pin = nil
        with error = nil
        for pin in pins
        for condition = (run-pinned (first pin) (rest pin))
        when (and condition (not (typep condition 'sb-ext:timeout)))
          do (when (law-failure-p condition)
               (return (values pin condition)))
             (unless error
               (setf error-pin pin
                     error condition))
        finally (return (values error-pin error))))

(defun first-tried (property properties)
  "PROPERTIES, with PROPERTY at the front if it is one of them."
  (if (member property properties)
      (cons property (remove property properties))
      properties))

(defun report-stale-defect (defect reason)
  (format t "~&PLANTED-STALE ~(~A~): ~A~%" (planted-defect-name defect) reason)
  (finish-output)
  (values nil nil))

(defun check-planted-defect (defect pins properties seed)
  "Like TRY-PLANTED-DEFECT, but a stand-in with the wrong arguments catches nothing."
  (let ((reason (stale-defect-reason defect)))
    (setf **stale-call** nil)
    (if reason
        (report-stale-defect defect reason)
        (multiple-value-bind (pinned-p random-p) (try-planted-defect defect pins properties seed)
          (if **stale-call**
              (report-stale-defect defect **stale-call**)
              (values pinned-p random-p))))))

(defun stand-in-error-p (condition)
  "Whether CONDITION tells of the arguments or the values of a stand-in, not of the law."
  (or (typep condition 'program-error)
      (and (typep condition 'type-error)
           (search "from the function type declaration" (princ-to-string condition))
           t)))

(defun try-planted-defect (defect pins properties seed)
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
      (when (and pin (stand-in-error-p condition))
        (setf **stale-call** (format nil "a pinned case ends with ~A"
                                     (describe-condition condition))))
      (when pin
        (with-descriptor-syntax
          (format t "~&PLANTED-CAUGHT~:[-BY-ERROR~;~] ~(~A~) by ~(~A~)~{ ~S~}~%  condition: ~A~%"
                  (law-failure-p condition) name (property-name (first pin)) (rest pin)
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
