;;; Calls of the functions of DEFINE-KEYWORD-GENERIC by a program, compared with what an ordinary
;;; generic function does. scripts/test runs this.

(in-package "CLIM-USER")

(defclass measured () ())
(defclass enlarged (measured) ())

(defmethod compose-space ((thing measured) &key width height)
  (list :measured width height))

(climi::define-open-keyword-generic weigh (thing &key unit)
  (:method ((thing measured) &key (unit :gram))
    (list :weighs unit)))

(defun strict-keywords-p ()
  (not (member '&allow-other-keys (c2mop:generic-function-lambda-list #'compose-space))))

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
  (check-outcome '(:weighs :gram)
                 '(weigh (make-instance 'measured) :untt 1 :allow-other-keys t))
  (check-outcome :program-error '(weigh (make-instance 'measured) :untt 1 :allow-other-keys nil))
  (check-outcome '(:measured nil 2)
                 '(compose-space (make-instance 'measured) :widht 1 :height 2
                                                           :allow-other-keys t))
  (check-outcome :program-error
                 '(setf (gadget-value (make-instance 'climi::value-gadget) :invoke-calback t) 1))
  (let ((warnings (nth-value 1 (compile-call
                                '(compose-space (make-instance 'measured) :widht 1)))))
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
    (check-outcome '(:enlarged 6)
                   '(apply #'compose-space (make-instance 'enlarged) (list :width 2 :factor 3)))
    (check-outcome :program-error '(compose-space (make-instance 'measured) :factor 3))
    (assert (eq :program-error (outcome wrong)))
    (let ((traced (with-output-to-string (*trace-output*)
                    (eval '(trace compose-space))
                    (unwind-protect (funcall call)
                      (eval '(untrace compose-space))))))
      (assert (search "COMPOSE-SPACE" traced)))
    (eval '(defmethod compose-space :around ((thing enlarged) &key &allow-other-keys)
            (list :around (call-next-method))))
    (assert (equal '(:around (:enlarged 6)) (outcome call)))
    (check-outcome '(:around (:enlarged 2)) '(compose-space (make-instance 'enlarged)
                                              :width 2 :factr 3))
    (remove-method #'compose-space (find-method #'compose-space '(:around)
                                                (list (find-class 'enlarged))))
    (assert (equal '(:enlarged 6) (outcome call)))
    (remove-method #'compose-space (find-method #'compose-space '()
                                                (list (find-class 'enlarged))))
    (assert (eq :program-error (outcome call)))))

(defclass silent-frame () ()
  (:documentation "A frame that is its own frame manager, and does not open windows."))

(defmethod frame-manager ((frame silent-frame)) frame)

(defmethod climi::frame-manager-notify-user ((manager silent-frame) message &key frame title)
  (list message (eq manager frame) title))

(defmethod climi::frame-manager-menu-choose ((manager silent-frame) items &key label x-position)
  (list items label x-position))

(defun check-keywords-that-are-passed-on ()
  "Functions of McCLIM that take any keyword and hand it to the one that knows it."
  (check-outcome '("x" t "y") '(notify-user (make-instance 'silent-frame) "x" :title "y"))
  (check-outcome :program-error '(notify-user (make-instance 'silent-frame) "x" :titel "y"))
  (check-outcome '((1) "y" 2) '(let ((*application-frame* (make-instance 'silent-frame)))
                                (menu-choose '(1) :label "y" :x-position 2)))
  (check-outcome :program-error '(let ((*application-frame* (make-instance 'silent-frame)))
                                  (menu-choose '(1) :lable "y"))))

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

;;; For each function of DEFINE-KEYWORD-GENERIC in McCLIM an ordinary generic function is the
;;; judge. It has the methods with their lambda lists, but not what they do.

(defun imitation (function lambda-list)
  (let ((imitation (make-instance 'standard-generic-function
                                  :lambda-list lambda-list
                                  :method-combination
                                  (c2mop:generic-function-method-combination function))))
    (dolist (method (c2mop:generic-function-methods function) imitation)
      (add-method imitation
                  (make-instance 'standard-method
                                 :qualifiers (method-qualifiers method)
                                 :lambda-list (c2mop:method-lambda-list method)
                                 :specializers (c2mop:method-specializers method)
                                 :function (constantly t))))))

(defun example-of (specializer)
  (cond ((typep specializer 'c2mop:eql-specializer)
         (c2mop:eql-specializer-object specializer))
        ((eq specializer (find-class t)) nil)
        (t
         (unless (c2mop:class-finalized-p specializer)
           (c2mop:finalize-inheritance specializer))
         (c2mop:class-prototype specializer))))

(defun calls-to-compare (function)
  "Required arguments for which FUNCTION has a primary method, at least one list for each method."
  (loop for method in (c2mop:generic-function-methods function)
        for required = (mapcar #'example-of (c2mop:method-specializers method))
        when (loop for applicable in (compute-applicable-methods function required)
                   thereis (null (intersection '(:before :after :around)
                                               (method-qualifiers applicable))))
          collect required))

(defun keywords-to-compare (function)
  (let ((all (list :no-such-keyword)))
    (dolist (lambda-list (cons (c2mop:generic-function-lambda-list function)
                               (mapcar #'c2mop:method-lambda-list
                                       (c2mop:generic-function-methods function))))
      (setf all (union all (climi::lambda-list-keys lambda-list))))
    (append (loop for keyword in all collect (list keyword nil))
            '((:no-such-keyword nil :allow-other-keys t)
              (:no-such-keyword nil :allow-other-keys nil)
              (:allow-other-keys t :no-such-keyword nil)))))

(defun accepted-p (function required keywords)
  (handler-case (progn (apply function (append required keywords)) t)
    (program-error () nil)))

(defun check-compiled-calls (name ordinary open required-lists keyword-lists)
  "Compile calls of NAME, and run them while OPEN stands in for it."
  (let* ((variables (loop repeat (length (first required-lists)) collect (gensym)))
         (calls (loop for keywords in keyword-lists
                      collect (compile nil `(lambda ,variables
                                              (funcall #',name ,@variables ,@keywords)))))
         (original (fdefinition name))
         (differences '()))
    (unwind-protect
         (progn (setf (fdefinition name) open)
                (dolist (required required-lists)
                  (loop for call in calls
                        for keywords in keyword-lists
                        for expected = (accepted-p ordinary required keywords)
                        unless (and (eq expected (accepted-p call required '()))
                                    (or (not expected) (accepted-p open required keywords)))
                          do (push (list expected required keywords) differences))))
      (setf (fdefinition name) original))
    (assert (null differences) () "~S accepts other calls than an ordinary function: ~S"
            name (subseq differences 0 (min 3 (length differences))))))

(defun check-all-keyword-generics ()
  (assert (< 55 (length climi::*keyword-generics*)))
  (let ((compared 0) (accepted 0))
    (dolist (name climi::*keyword-generics*)
      (let* ((function (fdefinition name))
             (lambda-list (c2mop:generic-function-lambda-list function))
             (usual (remove '&allow-other-keys lambda-list))
             (ordinary (imitation function usual))
             (required-lists (calls-to-compare function))
             (keyword-lists (keywords-to-compare function)))
        (assert (not (member '&optional lambda-list)))
        (dolist (required required-lists)
          (dolist (keywords keyword-lists)
            (let ((expected (accepted-p ordinary required keywords)))
              (assert (eq expected (not (climi::refused-keyword function required keywords))) ()
                      "~S for ~S and ~S: an ordinary function ~:[refuses~;accepts~] this"
                      name required keywords expected)
              (incf compared)
              (when expected (incf accepted)))))
        (unless (strict-keywords-p)
          (assert (member '&allow-other-keys lambda-list))
          (when required-lists
            (check-compiled-calls name ordinary (imitation function lambda-list)
                                  required-lists keyword-lists)))))
    (assert (< 100 accepted compared))
    (format t "~&~D calls of ~D functions with keywords, ~D of them right~%"
            compared (length climi::*keyword-generics*) accepted)))

(defun check-strict-definition ()
  (flet ((definition (features)
           (let ((*features* features))
             (first (second (macroexpand-1 '(climi::define-keyword-generic f (thing &key a))))))))
    (assert (eq 'defgeneric (definition (list* :mcclim-strict-keywords *features*))))
    (assert (eq 'climi::define-open-keyword-generic
                (definition (remove :mcclim-strict-keywords *features*))))))

(defun check-notes-of-calls ()
  "What scripts/test hears while a call is compiled."
  (flet ((notes (form)
           (let ((notes '()))
             (handler-bind ((climi::call-that-asks
                              (lambda (note)
                                (pushnew (list (climi::function-asked note)
                                               (climi::keywords-asked-for note))
                                         notes :test #'equal))))
               (compile-call form))
             notes)))
    (assert (equal '((weigh (:untt))) (notes '(weigh (make-instance 'measured) :unit 1 :untt 2))))
    (assert (null (notes '(weigh (make-instance 'measured) :unit 1))))
    (assert (not (climi::keyword-of-some-method-p :untt 'weigh)))
    (assert (climi::keyword-of-some-method-p :unit 'weigh))
    (assert (climi::keyword-of-some-method-p :x-position 'menu-choose))))

(defun check-keyword-calls ()
  (check-strict-definition)
  (check-notes-of-calls)
  (check-wrong-keywords)
  (check-keywords-of-programs)
  (check-keywords-that-are-passed-on)
  (check-replaced-function)
  (check-all-keyword-generics)
  (format t "~&PASS: calls with keywords, McCLIM compiled ~:[without~;with~] strict keywords~%"
          (strict-keywords-p))
  t)
