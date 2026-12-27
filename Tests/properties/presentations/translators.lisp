(cl:in-package #:clim-properties)

;;; The specification's name lattice (23.8). Translator lookup ignores
;;; parameters, so names are all it needs.

(defparameter *presentations-parents*
  '(:null :t :boolean :t :symbol :t :keyword :symbol :number :t :complex :number
    :real :number :rational :real :integer :rational :ratio :rational :float :real
    :character :t :string :t :pathname :t :expression :t :form :expression :t nil))

(defun presentations-ancestors (name)
  (loop for current = name then (getf *presentations-parents* current)
        while current collect current))

(defun presentations-name-subtype-p (name supername)
  (and (or (eq name :nil) (member supername (presentations-ancestors name))) t))

(defparameter *presentations-context-types*
  (remove :nil *presentations-simple-types*))

(defun presentations-gen-name ()
  (apply #'gen-member :integer (remove :integer *presentations-context-types*)))

(defun presentations-gen-numeric-name ()
  (gen-member :integer :rational :ratio :real :number :t))

;;; Translators

(defclass presentations-frame ()
  ((table :initarg :table :reader frame-command-table)))

(defparameter *presentations-gestures*
  '((t) (nil) (:select (:pointer-button-press :left 0))
    (:edit (:pointer-button-press :left :shift) (:keyboard nil 0))
    (:menu (:pointer-button-press :right 0))))

(define-descriptor :ptranslator (from to priority gesture tester definitive value)
  :valid (and (presentations-types-p from to) (integerp priority)
              (assoc gesture *presentations-gestures*)
              (typep tester 'boolean) (typep definitive 'boolean)
              (presentations-value-p value))
  :realize (make-instance 'climi::presentation-translator
                          :name (gensym "TRANSLATOR")
                          :from-type (realize from) :to-type (realize to)
                          :gesture gesture :priority priority
                          :tester (lambda (object &key &allow-other-keys)
                                    (declare (ignore object))
                                    tester)
                          :tester-definitive definitive
                          :documentation nil :pointer-documentation nil :menu t
                          :translator-function
                          (lambda (object &key &allow-other-keys)
                            (declare (ignore object))
                            (realize value))))

(define-generator gen-presentations-translator
    (&key (from #'presentations-gen-numeric-name) (to #'presentations-gen-numeric-name)
          (gestures '(:select :edit :menu nil)) (priority (lambda () (gen-integer-in -5 35))))
    (lambda (value) (descriptor-kind-p value :ptranslator))
  (tuple :ptranslator
         (tuple :ptype (funcall from)) (tuple :ptype (funcall to))
         (funcall priority)
         (apply #'gen-member gestures)
         (gen-member t t t nil) (gen-boolean) (integer)))

(defun presentations-make-table (&rest superiors)
  (make-command-table nil :inherit-from superiors :errorp nil))

(defun presentations-add-translators (table translators)
  (dolist (translator translators)
    (climi::add-translator (climi::presentation-translators table) translator)))

(defun presentations-find (from to table)
  (coerce (find-presentation-translators (presentations-standard-name from)
                                         (presentations-standard-name to)
                                         table)
          'list))

(defstruct (presentations-candidate (:constructor make-presentations-candidate
                                        (descriptor translator depth)))
  descriptor translator depth)

(defun presentations-candidate-applies-p (candidate from to)
  (destructuring-bind (translator-from translator-to &rest rest)
      (rest (presentations-candidate-descriptor candidate))
    (declare (ignore rest))
    (and (presentations-name-subtype-p from (second translator-from))
         (presentations-name-subtype-p (second translator-to) to))))

(defun presentations-candidate-key (candidate from)
  "The four ordering rules of FIND-APPLICABLE-TRANSLATORS as ascending numbers."
  (destructuring-bind (translator-from translator-to priority &rest rest)
      (rest (presentations-candidate-descriptor candidate))
    (declare (ignore translator-to rest))
    (multiple-value-bind (high low) (floor priority 10)
      (list (- high)
            (position (second translator-from) (presentations-ancestors from))
            (- low)
            (presentations-candidate-depth candidate)))))

(defun presentations-key<= (a b)
  (loop for x in a for y in b
        when (/= x y) return (< x y)
        finally (return t)))

(defun same-presentations-set-p (a b)
  (and (= (length a) (length b)) (null (set-exclusive-or a b))))

(defun check-presentations-order (found candidates from)
  (loop for (a b) on (loop for translator in found
                           collect (find translator candidates
                                         :key #'presentations-candidate-translator))
        while b
        do (holds (presentations-key<= (presentations-candidate-key a from)
                                       (presentations-candidate-key b from))
                  "~S before ~S" (presentations-candidate-descriptor a)
                  (presentations-candidate-descriptor b))))

(defun presentations-table-chain (levels)
  "Tables that inherit each from the next, filled with the translators of
LEVELS. Return the first table and the candidates."
  (let ((candidates '())
        (table nil))
    (loop for depth from (1- (length levels)) downto 0
          for translators = (mapcar #'realize (elt levels depth))
          do (setf table (if table
                             (presentations-make-table table)
                             (presentations-make-table)))
             (presentations-add-translators table translators)
             (loop for descriptor in (elt levels depth)
                   for translator in translators
                   do (push (make-presentations-candidate descriptor translator depth)
                            candidates)))
    (values table candidates)))

(defproperty presentations.translators.find
    ((near (list (gen-presentations-translator)))
     (middle (list (gen-presentations-translator)))
     (far (list (gen-presentations-translator)))
     (from (presentations-gen-numeric-name)) (to (presentations-gen-numeric-name)))
    (:suite :mcclim.properties.presentations)
  (multiple-value-bind (table candidates)
      (presentations-table-chain (list near middle far))
    (let ((expected (loop for candidate in candidates
                          when (presentations-candidate-applies-p candidate from to)
                            collect (presentations-candidate-translator candidate)))
          (found (presentations-find from to table)))
      (classify (cond ((null expected) :none) ((rest expected) :several) (t :one)))
      (holds (same-presentations-set-p expected found))
      (check-presentations-order found candidates from)
      (holds (equal found (presentations-find from to table))))))

(defproperty presentations.translators.find-any-standard-type
    ((translators (list (gen-presentations-translator :from #'presentations-gen-name
                                                      :to #'presentations-gen-name)
                        :min-length 1))
     (from (presentations-gen-name)) (to (presentations-gen-name)))
    (:suite :mcclim.properties.presentations)
  (multiple-value-bind (table candidates) (presentations-table-chain (list translators))
    (holds (same-presentations-set-p
            (loop for candidate in candidates
                  when (presentations-candidate-applies-p candidate from to)
                    collect (presentations-candidate-translator candidate))
            (presentations-find from to table)))))

(defproperty presentations.translators.find-meta-types
    ((typed-a (gen-presentations-typed)) (typed-b (gen-presentations-typed)))
    (:suite :mcclim.properties.presentations)
  (let ((types (mapcar #'first (presentations-related-types typed-a typed-b)))
        (table (presentations-make-table)))
    (dolist (from types)
      (let ((translator (make-instance 'climi::presentation-translator
                                       :name (gensym) :from-type from :to-type from
                                       :gesture t :tester nil :tester-definitive t
                                       :documentation nil)))
        (presentations-add-translators table (list translator))
        (dolist (type types)
          (when (eq :yes (presentations-relation type from))
            (holds (member translator
                           (find-presentation-translators type from table))
                   "~S ~S" type from)))))))

;;; Changes to the tables must show in the next lookup.

(defparameter *presentations-inheritance*
  '((() () ()) ((1) () ()) ((1) (2) ()) ((1 2) () ()) ((2) (2) ())))

(define-generator gen-presentations-table-operation () #'consp
  (frequency
   (3 (tuple :add (gen-integer-in 0 2) (gen-integer-in 0 4)
             (gen-presentations-translator)))
   (2 (tuple :remove (gen-integer-in 0 2) (gen-integer-in 0 4)))
   (1 (tuple :inherit (gen-integer-in 0 4)))
   (4 (tuple :find (gen-integer-in 0 2) (presentations-gen-numeric-name)
             (presentations-gen-numeric-name)))))

(defun presentations-reachable (index inheritance)
  (remove-duplicates
   (cons index (loop for superior in (elt inheritance index)
                     append (presentations-reachable superior inheritance)))))

(defproperty presentations.translators.cache-follows-changes
    ((operations (list (gen-presentations-table-operation))))
    (:suite :mcclim.properties.presentations :cost :stateful)
  (let ((tables (vector (presentations-make-table) (presentations-make-table)
                        (presentations-make-table)))
        (names (vector 'translator-a 'translator-b 'translator-c 'translator-d
                       'translator-e))
        (model (vector '() '() '()))
        (inheritance (first *presentations-inheritance*)))
    (dolist (operation operations)
      (ecase (first operation)
        (:add
         (destructuring-bind (index name descriptor) (rest operation)
           (let ((translator (realize descriptor)))
             (setf (slot-value translator 'climi::name) (aref names name))
             (presentations-add-translators (aref tables index) (list translator))
             (setf (aref model index)
                   (cons (list name (make-presentations-candidate descriptor translator 0))
                         (remove name (aref model index) :key #'first))))))
        (:remove
         (destructuring-bind (index name) (rest operation)
           (climi::remove-translator
            (climi::presentation-translators (aref tables index)) (aref names name))
           (setf (aref model index) (remove name (aref model index) :key #'first))))
        (:inherit
         (setf inheritance (elt *presentations-inheritance* (second operation)))
         (loop for table across tables
               for superiors in inheritance
               do (setf (command-table-inherit-from table)
                        (loop for superior in superiors
                              collect (aref tables superior)))))
        (:find
         (destructuring-bind (index from to) (rest operation)
           (let ((expected
                   (loop for reachable in (presentations-reachable index inheritance)
                         append (loop for (nil candidate) in (aref model reachable)
                                      when (presentations-candidate-applies-p
                                            candidate from to)
                                        collect (presentations-candidate-translator
                                                 candidate)))))
             (classify (if expected :found :none))
             (holds (same-presentations-set-p
                     expected (presentations-find from to (aref tables index)))))))))))

(define-command-table presentations-priorities :inherit-from nil)

(define-presentation-translator literal-nil
    (integer integer presentations-priorities :priority nil) (object) object)

(defproperty presentations.translators.nil-priority
    ((priority (gen-integer-in -10 10)))
    (:suite :mcclim.properties.presentations)
  (define-presentation-translator computed-priority
      (integer integer presentations-priorities :priority (unless (zerop priority) priority))
      (object) object)
  (let ((found (presentations-find :integer :integer 'presentations-priorities)))
    (holds (equal (mapcar #'climi::priority found)
                  (list (max priority 0) (min priority 0))))))

;;; Translators that tie completely, after 23.7.2 and Genera: those of the table
;;; itself, then inherited ones, each in the order of definition.

(defparameter *presentations-tie-names*
  '(tie-m tie-z tie-a tie-q tie-b tie-y tie-c tie-x))

(defun presentations-tied-translator (name)
  (let ((translator (realize '(:ptranslator (:ptype :integer) (:ptype :number) 0 :select
                               t t 0))))
    (setf (slot-value translator 'climi::name) name)
    translator))

(defproperty presentations.translators.ties
    ((operations (list (tuple (gen-member :define :define :remove) (gen-integer-in 0 2)
                              (gen-integer-in 0 (1- (length *presentations-tie-names*))))
                       :max-length 24))
     (inheritance (gen-integer-in 0 (1- (length *presentations-inheritance*)))))
    (:suite :mcclim.properties.presentations)
  (let ((tables (vector (presentations-make-table) (presentations-make-table)
                        (presentations-make-table)))
        (inheritance (elt *presentations-inheritance* inheritance))
        (model (vector '() '() '())))
    (loop for table across tables
          for superiors in inheritance
          do (setf (command-table-inherit-from table)
                   (loop for superior in superiors collect (aref tables superior))))
    (loop for (operation index name-index) in operations
          for name = (elt *presentations-tie-names* name-index)
          for translators = (climi::presentation-translators (aref tables index))
          do (ecase operation
               (:define
                (climi::add-translator translators (presentations-tied-translator name))
                (unless (member name (aref model index))
                  (setf (aref model index) (append (aref model index) (list name)))))
               (:remove
                (climi::remove-translator translators name)
                (setf (aref model index) (remove name (aref model index))))))
    (labels ((expected (index)
               (append (aref model index)
                       (loop for superior in (elt inheritance index)
                             append (expected superior)))))
      (let ((names (mapcar #'climi::name (presentations-find :integer :number
                                                             (aref tables 0)))))
        (classify (if (rest names) :tie :none))
        (holds (equal names (expected 0))))
      (let* ((frame (make-instance 'presentations-frame :table (aref tables 0)))
             (menu (find-applicable-translators
                    (presentations-make-presentation 1 '(:ptype :integer))
                    (list (cons 'number #'identity)) frame nil nil nil :for-menu t)))
        (holds (equal (loop for (translator) in menu collect (climi::name translator))
                      (expected 0)))))))

;;; TEST-PRESENTATION-TRANSLATOR against the six steps of 23.7.4

(defun presentations-button (button)
  (ecase button
    (:left +pointer-left-button+)
    (:right +pointer-right-button+)))

(defun presentations-modifiers (modifiers)
  (ecase modifiers (0 0) (:shift +shift-key+)))

(defun presentations-gesture-applies-p (gesture button modifiers)
  "BUTTON is NIL when only the modifiers are to be matched."
  (let ((physical (rest (assoc gesture *presentations-gestures*))))
    (or (eq gesture t)
        (loop for (nil gesture-button gesture-modifiers) in physical
                thereis (and (eql modifiers gesture-modifiers)
                             (or (null button) (eq button gesture-button)))))))

(defun presentations-descriptor-parameters-p (type)
  (not (eq (first type) :ptype)))

(defun presentations-expected-match-p (descriptor type object context &rest criteria)
  (destructuring-bind (from to priority gesture tester definitive value) (rest descriptor)
    (declare (ignore priority))
    (and (presentations-name-subtype-p (second type) (second from))
         (presentations-name-subtype-p (second to) (second context))
         (or (null criteria) (apply #'presentations-gesture-applies-p gesture criteria))
         (or (not (presentations-descriptor-parameters-p from))
             (presentation-typep object (realize from)))
         tester
         (or (not (presentations-descriptor-parameters-p context))
             definitive
             (presentation-typep (realize value) (realize context)))
         t)))

(defun presentations-make-presentation (object type)
  (make-instance 'standard-presentation :object object :type (realize type)
                                        :view +textual-view+))

(defun presentations-test (translator presentation context &rest criteria)
  (and (apply #'test-presentation-translator translator presentation (realize context)
              nil nil 0 0 criteria)
       t))

(defun check-presentations-test (descriptor type object context button modifiers)
  (let ((translator (realize descriptor))
        (presentation (presentations-make-presentation object type)))
    (flet ((expected (&rest criteria)
             (apply #'presentations-expected-match-p descriptor type object context
                    criteria)))
      (classify (list :menu (expected) :button (expected button modifiers)))
      (holds (eq (expected)
                 (presentations-test translator presentation context :for-menu t)))
      (holds (eq (expected nil modifiers)
                 (presentations-test translator presentation context
                                     :modifier-state (presentations-modifiers modifiers))))
      (holds (eq (expected button modifiers)
                 (presentations-test
                  translator presentation context
                  :event (make-instance 'pointer-button-press-event
                                        :sheet nil :x 0 :y 0
                                        :button (presentations-button button)
                                        :modifier-state
                                        (presentations-modifiers modifiers))))))))

(defproperty presentations.translators.test
    ((descriptor (gen-presentations-translator)) (object (integer))
     (type (gen-member :integer :integer :rational :t))
     (context (presentations-gen-numeric-name))
     (button (gen-member :left :right)) (modifiers (gen-member 0 :shift)))
    (:suite :mcclim.properties.presentations)
  (check-presentations-test descriptor (list :ptype type) object (list :ptype context)
                            button modifiers))

(defun presentations-replace-type (descriptor index type)
  (let ((copy (copy-list descriptor)))
    (setf (elt copy index) type)
    copy))

(defproperty presentations.translators.test-any-gesture
    ((descriptor (gen-presentations-translator :gestures '(t)))
     (button (gen-member :left :right)) (modifiers (gen-member 0 :shift)))
    (:suite :mcclim.properties.presentations)
  (check-presentations-test (presentations-replace-type descriptor 1 '(:ptype :t))
                            '(:ptype :integer) 0 '(:ptype :t) button modifiers))

(defproperty presentations.translators.test-from-parameters
    ((descriptor (gen-presentations-translator)) (range (gen-presentations-range))
     (object (integer)))
    (:suite :mcclim.properties.presentations)
  (check-presentations-test
   (presentations-replace-type descriptor 1 (presentations-typed-type range))
   '(:ptype :integer) object '(:ptype :t) :left 0))

(defproperty presentations.translators.test-context-parameters
    ((descriptor (gen-presentations-translator)) (range (gen-presentations-range))
     (object (integer)))
    (:suite :mcclim.properties.presentations)
  (check-presentations-test descriptor '(:ptype :integer) object
                            (presentations-typed-type range) :left 0))

(defproperty presentations.translators.test-is-sound
    ((descriptor (gen-presentations-translator)) (from (gen-presentations-range))
     (context (gen-presentations-range)) (other (gen-presentations-range))
     (relatedp (gen-member t t t nil)))
    (:suite :mcclim.properties.presentations)
  (let* ((presented (if relatedp from other))
         (from-type (presentations-typed-type from))
         (context-type (presentations-typed-type context))
         (type (presentations-typed-type presented))
         (descriptor (presentations-replace-type descriptor 1 from-type))
         (descriptor (if relatedp
                         (presentations-replace-type descriptor 2 context-type)
                         descriptor)))
    (dolist (object (presentations-typed-values presented))
      (when (presentations-test (realize descriptor)
                                (presentations-make-presentation object type)
                                context-type :for-menu t)
        (classify :applies)
        (holds (presentations-expected-match-p descriptor type object context-type))))))

(define-command-table presentations-menu :inherit-from nil)

(define-presentation-translator menu-integer
    (integer integer presentations-menu
     :documentation ((object context-type stream) (prin1 context-type stream)))
    (object) object)

(defclass presentations-menu-frame (presentations-frame)
  ((expected :initarg :expected :reader presentations-menu-expected)))

(defmethod frame-manager ((frame presentations-menu-frame)) frame)

(defmethod frame-manager-menu-choose ((frame presentations-menu-frame) items
                                      &key printer &allow-other-keys)
  (let ((item (first items))
        (expected (prin1-to-string (presentations-menu-expected frame))))
    (holds (equal (getf (rest item) :documentation) expected))
    (holds (equal (with-output-to-string (stream) (funcall printer item stream)) expected))
    (first item)))

(defproperty presentations.translators.menu-context
    ((type (gen-member 'integer 'rational 'number '(integer 0 9))))
    (:suite :mcclim.properties.presentations)
  (let* ((*application-frame* (make-instance 'presentations-menu-frame
                                            :table (find-command-table 'presentations-menu)
                                            :expected type))
         (*pointer-documentation-output* nil)
         (presentation (presentations-make-presentation 5 '(:ptype :integer))))
    (holds (eql 5 (with-input-context (type :override t) (object)
                      (with-input-context ('string) ()
                          (call-presentation-menu presentation *input-context*
                                                  *application-frame* nil nil nil))
                    (integer object))))))

;;; Lookup through a frame

(defproperty presentations.translators.applicable
    ((near (list (gen-presentations-translator)))
     (far (list (gen-presentations-translator)))
     (object (integer)) (type (gen-member :integer :rational :t))
     (inner (presentations-gen-numeric-name)) (outer (presentations-gen-numeric-name)))
    (:suite :mcclim.properties.presentations)
  (multiple-value-bind (table candidates) (presentations-table-chain (list near far))
    (let* ((frame (make-instance 'presentations-frame :table table))
           (presentation (presentations-make-presentation object (list :ptype type)))
           (contexts (list inner outer))
           (found (find-applicable-translators
                   presentation
                   (loop for context in contexts
                         collect (cons (presentations-standard-name context) #'identity))
                   frame nil nil nil)))
      (flet ((expected (context)
               (loop for candidate in candidates
                     when (presentations-expected-match-p
                           (presentations-candidate-descriptor candidate)
                           (list :ptype type) object (list :ptype context) nil 0)
                       collect (presentations-candidate-translator candidate))))
        (let* ((inner-count (length (expected inner)))
               (inner-found (mapcar #'first (subseq found 0 (min inner-count
                                                                 (length found)))))
               (outer-found (mapcar #'first (nthcdr inner-count found))))
          (holds (same-presentations-set-p (expected inner) inner-found))
          (holds (same-presentations-set-p (expected outer) outer-found))
          (check-presentations-order inner-found candidates type)
          (check-presentations-order outer-found candidates type))
        (dolist (context contexts)
          (holds (eq (and (expected context) t)
                     (and (presentation-matches-context-type
                           presentation (presentations-standard-name context)
                           frame nil 0 0 :modifier-state 0)
                          t))))))))

;;; The identity has the priority 0, as on Genera. A translator of an application
;;; comes before it, the built-in ones to EXPRESSION and FORM do not.

(defparameter *presentations-clicked*
  '((symbol car (quote car)) (integer 12 12) (string "ab" "ab") (keyword :key :key)
    (null nil nil) ((sequence t) (1 2) (quote (1 2))) (character #\a #\a)
    (expression car (quote car)) (expression (a b) (quote (a b))) (expression 12 12)
    (form (+ 1 2) (+ 1 2)) (form car car))
  "Lists of a type, an object, and what a click gives where a FORM is wanted.")

(defun presentations-click (type object context table)
  "The name of the translator that a left click runs, and what it returns."
  (let ((presentation (make-instance 'standard-presentation
                                     :object object :type type :view +textual-view+))
        (frame (make-instance 'presentations-frame :table table)))
    (loop for translator in (find-presentation-translators type context table)
          when (test-presentation-translator translator presentation context frame nil 0 0
                                             :gesture-type :pointer-button-press
                                             :button +pointer-left-button+)
            return (multiple-value-call #'values
                     (climi::name translator)
                     (call-presentation-translator translator presentation context
                                                   frame nil nil 0 0)))))

(defproperty presentations.translators.identity
    ((clicked (gen-integer-in 0 (1- (length *presentations-clicked*))))
     (context (gen-member :same t 'expression 'form)) (application (gen-boolean)))
    (:suite :mcclim.properties.presentations)
  (destructuring-bind (type object form) (elt *presentations-clicked* clicked)
    (let ((context (if (eq context :same) type context))
          (table (presentations-make-table 'global-command-table)))
      (when application
        (presentations-add-translators
         table
         (list (make-instance 'climi::presentation-translator
                              :name 'application :from-type type :to-type context
                              :gesture :select :priority 0 :tester nil
                              :tester-definitive t :documentation nil
                              :translator-function
                              (lambda (object &key &allow-other-keys) (list object))))))
      (multiple-value-bind (name result) (presentations-click type object context table)
        (classify (list context application))
        (cond (application
               (holds (eq name 'application)))
              ((and (eq context 'form) (not (eq type 'form)))
               (holds (equal result form)))
              (t
               (holds (eq result object))
               (when (or (eq context t) (eq context type))
                 (holds (eq name 'climi::default-translator)))))))))

(define-command-table presentations-arguments :inherit-from nil)

(define-presentation-translator mixed-case-arguments
    (integer integer presentations-arguments
     :tester ((object cl-user::|Context-Type|) (eq cl-user::|Context-Type| 'integer))
     :documentation ((object cl-user::|sTream| |x|)
                     (declare (ignore object))
                     (princ |x| cl-user::|sTream|))
     :pointer-documentation ((object |stream| cl-user::|y|)
                             (princ cl-user::|y| |stream|)))
    (object cl-user::|X| |y| |Event|)
  (declare (ignore |Event|))
  (+ object cl-user::|X| |y|))

(defproperty presentations.translators.argument-names
    ((x (gen-integer-in 0 99)) (y (gen-integer-in 0 99)))
    (:suite :mcclim.properties.presentations)
  (let ((translator (find-presentation-translator 'mixed-case-arguments
                                                'presentations-arguments))
        (presentation (presentations-make-presentation 1 '(:ptype :integer))))
    (holds (test-presentation-translator translator presentation 'integer nil nil x y))
    (holds (= (+ 1 x y)
              (call-presentation-translator translator presentation 'integer nil nil nil x y)))
    (flet ((document (kind)
             (with-output-to-string (stream)
               (document-presentation-translator translator presentation 'integer nil nil nil
                                                 x y :stream stream :documentation-type kind))))
      (holds (equal (document :normal) (princ-to-string x)))
      (holds (equal (document :pointer) (princ-to-string y))))))

;;; Which translator a click runs when input contexts are nested. As on Genera, the
;;; smallest presentation that matches any context is the first choice, and a higher
;;; priority wins for the same box in any context.

(defclass presentations-window ()
  ((history :initarg :history :reader stream-output-history)
   (blank-area :initform nil :accessor climi::%pointer-documentation-blank-area)))

(defmethod bounding-rectangle* ((window presentations-window))
  (values 0 0 100 100))

(defmethod sheet-native-transformation ((window presentations-window))
  +identity-transformation+)

(defclass presentations-port () ())

(defmethod climi::port-modifier-state ((port presentations-port))
  0)

(defmethod port ((frame presentations-frame))
  (make-instance 'presentations-port))

(defun presentations-naive-match (presentations input-context frame window &rest criteria)
  "A list of presentation, translator and context, or NIL. Every pair is searched."
  (let* ((matches
           (loop for context in input-context
                 append (loop for presentation in presentations
                              for found = (first (apply #'find-applicable-translators
                                                        presentation (list context) frame
                                                        window 5 5 criteria))
                              when found
                                collect (list presentation (first found) context)))))
    (flet ((box (match)
             (list (rectangle-width (first match)) (rectangle-height (first match)))))
      (when matches
        (let* ((smallest (reduce #'min matches :key (lambda (match) (reduce #'* (box match)))))
               (first-choice (find smallest matches
                                   :key (lambda (match) (reduce #'* (box match))))))
          (reduce (lambda (best match)
                    (if (> (climi::priority (second match)) (climi::priority (second best)))
                        match
                        best))
                  (remove (box first-choice) matches :key #'box :test-not #'equal)))))))

(defun presentations-naive-click (presentations input-context frame window event)
  (or (presentations-naive-match presentations input-context frame window :event event)
      (presentations-naive-match
       (list (climi::make-blank-area-presentation window 5 5 event))
       input-context frame window :event event)))

(defproperty presentations.translators.nested-contexts
    ((translators (list (gen-presentations-translator
                         :priority (lambda () (gen-member 0 0 0 1 2 10 11)))
                        :min-length 1 :max-length 6))
     (presented (list (tuple (presentations-gen-numeric-name) (gen-integer-in 1 3))
                      :max-length 3))
     (contexts (list (presentations-gen-numeric-name) :min-length 1 :max-length 3)))
    (:suite :mcclim.properties.presentations)
  (multiple-value-bind (table candidates) (presentations-table-chain (list translators '()))
    (declare (ignore candidates))
    (let* ((frame (make-instance 'presentations-frame :table table))
           (*application-frame* frame)
           (history (make-instance 'standard-sequence-output-record))
           (window (make-instance 'presentations-window :history history))
           (*pointer-documentation-output* window)
           (thrown nil)
           (input-context
             (loop for name in contexts
                   collect (let ((name name))
                             (cons (presentations-standard-name name)
                                   (lambda (object type event options)
                                     (declare (ignore object type event options))
                                     (push name thrown))))))
           (presentations
             (loop for (name shape) in presented
                   for (width height) = (elt '((10 10) (20 10) (10 20)) (1- shape))
                   for presentation = (make-instance 'standard-presentation
                                                     :object 1 :view +textual-view+
                                                     :type (presentations-standard-name name)
                                                     :single-box t
                                                     :x1 0 :y1 0 :x2 width :y2 height)
                   do (add-output-record presentation history)
                   collect presentation))
           (presentations (reverse presentations)))
      (holds (equal (let ((naive (or (presentations-naive-match
                                      presentations input-context frame window
                                      :modifier-state 0)
                                     (presentations-naive-match
                                      (list climi::*null-presentation*)
                                      input-context frame window :modifier-state 0))))
                      (if (member (first naive) presentations) (first naive) (and naive t)))
                    (let ((found (find-innermost-applicable-presentation
                                  input-context window 5 5 :frame frame :modifier-state 0)))
                      (if (member found presentations) found (and found t)))))
      (loop with documented = (second (climi::compute-pointer-documentation-state
                                       frame input-context window 5 5))
            for button in (list +pointer-left-button+ +pointer-right-button+)
            for event = (make-instance 'pointer-button-press-event
                                       :sheet window :x 5 :y 5 :button button
                                       :modifier-state 0)
            for (presentation translator context)
              = (presentations-naive-click presentations input-context frame window event)
            do (multiple-value-bind (found found-translator found-context)
                   (climi::find-innermost-presentation-context
                    input-context window 5 5 :frame frame :event event)
                 (classify (cond ((null context) :nothing)
                                 ((not (member presentation presentations)) :blank-area)
                                 ((eq context (first input-context)) :inner)
                                 (t :outer)))
                 (holds (eq translator found-translator))
                 (holds (eq context found-context))
                 (when (member presentation presentations)
                   (holds (eq presentation found)))
                 (holds (eq translator (third (assoc button documented))))
                 (holds (equal (first context) (fourth (assoc button documented))))
                 (when found
                   (setf thrown '())
                   (climi::throw-highlighted-presentation found input-context event)
                   (holds (equal thrown
                                 (list (elt contexts
                                            (position context input-context)))))))))))
