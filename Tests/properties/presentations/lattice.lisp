(cl:in-package #:clim-properties)

;;; PRESENTATION-SUBTYPEP

(defun presentations-relation (type supertype)
  "Return :YES, :NO or :UNKNOWN and check the second value of
PRESENTATION-SUBTYPEP on the way."
  (multiple-value-bind (yes known) (presentation-subtypep type supertype)
    (holds (or known (not yes)) "~S and ~S give ~S ~S" type supertype yes known)
    (cond (yes :yes) (known :no) (t :unknown))))

(defun presentations-related-types (typed-a typed-b)
  "Types built from two types, each with the values it is known to contain."
  (destructuring-bind (a . a-values) (realize typed-a)
    (destructuring-bind (b . b-values) (realize typed-b)
      (let ((a (presentations-expand a))
            (b (presentations-expand b)))
        `((,a ,@a-values)
          (,b ,@b-values)
          ((or ,a ,b) ,@a-values ,@b-values)
          ((and ,a (or ,b ,a)) ,@a-values)
          ((sequence ,a) ,a-values ())
          ((sequence (or ,b ,a)) ,a-values ,b-values ())
          ((sequence-enumerated ,a ,b) ,(list (first a-values) (first b-values))))))))

(defproperty presentations.subtypep.reflexive
    ((typed (gen-presentations-typed)))
    (:suite :mcclim.properties.presentations)
  (let ((type (presentations-expand (first (realize typed))))
        (copy (presentations-expand (first (realize typed)))))
    (discard-presentations-and typed)
    (holds (eq :yes (presentations-relation type copy)) "~S" type)))

(defproperty presentations.subtypep.and-reflexive
    ((typed (gen-presentations-and)))
    (:suite :mcclim.properties.presentations)
  (let ((type (presentations-expand (first (realize typed))))
        (copy (presentations-expand (first (realize typed)))))
    (holds (eq :yes (presentations-relation type copy)) "~S" type)))

(defproperty presentations.subtypep.bounds
    ((typed (gen-presentations-typed)))
    (:suite :mcclim.properties.presentations)
  (let ((type (presentations-expand (first (realize typed)))))
    (holds (eq :yes (presentations-relation type t)))
    (holds (eq :yes (presentations-relation nil type)))))

(defparameter *presentations-inexact-kinds*
  '(:ptype-and :ptype-or :ptype-token-or :ptype-null-or :ptype-or-string))

(defproperty presentations.subtypep.known
    ((typed-a (gen-presentations-typed)) (typed-b (gen-presentations-typed)))
    (:suite :mcclim.properties.presentations)
  (discard-presentations-kinds typed-a *presentations-inexact-kinds*)
  (discard-presentations-kinds typed-b *presentations-inexact-kinds*)
  (let ((a (presentations-expand (first (realize typed-a))))
        (b (presentations-expand (first (realize typed-b)))))
    (holds (not (eq :unknown (presentations-relation a b))) "~S ~S" a b)))

(defproperty presentations.subtypep.transitive
    ((typed-a (gen-presentations-typed)) (typed-b (gen-presentations-typed)))
    (:suite :mcclim.properties.presentations)
  (let* ((types (mapcar #'first (presentations-related-types typed-a typed-b)))
         (table (loop for a in types
                      collect (loop for b in types
                                    collect (presentations-relation a b)))))
    (flet ((relation (a b) (elt (elt table a) b)))
      (dotimes (a (length types))
        (dotimes (b (length types))
          (dotimes (c (length types))
            (when (and (/= a b) (/= b c)
                       (eq :yes (relation a b)) (eq :yes (relation b c)))
              (classify :chain)
              (holds (not (eq :no (relation a c)))
                     "~S, ~S, ~S" (elt types a) (elt types b) (elt types c)))))))))

(defproperty presentations.subtypep.implies-typep
    ((typed-a (gen-presentations-typed)) (typed-b (gen-presentations-typed)))
    (:suite :mcclim.properties.presentations)
  (let ((entries (presentations-related-types typed-a typed-b)))
    (loop for (type . values) in entries
          do (dolist (value values)
               (holds (presentation-typep value type)))
             (loop for (supertype) in entries
                   when (eq :yes (presentations-relation type supertype))
                     do (dolist (value values)
                          (holds (presentation-typep value supertype)
                                 "~S is a subtype of ~S" type supertype))))))

(defproperty presentations.subtypep.or-is-upper-bound
    ((typed-a (gen-presentations-leaf)) (typed-b (gen-presentations-leaf)))
    (:suite :mcclim.properties.presentations)
  (let ((a (presentations-expand (first (realize typed-a))))
        (b (presentations-expand (first (realize typed-b)))))
    (holds (eq :yes (presentations-relation a `(or ,a ,b))))
    (holds (eq :yes (presentations-relation b `(or ,a ,b))))
    (holds (eq (presentations-relation `(or ,a ,b) b)
               (presentations-relation a b)))))

(defproperty presentations.subtypep.and-below-first
    ((typed-a (gen-presentations-leaf)) (typed-b (gen-presentations-leaf)))
    (:suite :mcclim.properties.presentations)
  (let ((a (presentations-expand (first (realize typed-a))))
        (b (presentations-expand (first (realize typed-b)))))
    (holds (eq :yes (presentations-relation `(and ,a ,b) a)))
    (holds (not (eq :no (presentations-relation `(and ,a ,b) b))))))

(defproperty presentations.subtypep.and-below-second
    ((typed-a (gen-presentations-leaf)) (typed-b (gen-presentations-leaf)))
    (:suite :mcclim.properties.presentations)
  (let* ((a (presentations-expand (first (realize typed-a))))
         (b (presentations-expand (first (realize typed-b))))
         (both `(and ,a ,b)))
    (holds (eq :yes (presentations-relation both b)))))

(defproperty presentations.subtypep.stupid-is-weaker
    ((typed-a (gen-presentations-typed)) (typed-b (gen-presentations-typed)))
    (:suite :mcclim.properties.presentations)
  (let ((types (mapcar #'first (presentations-related-types typed-a typed-b))))
    (dolist (a types)
      (dolist (b types)
        (when (eq :yes (presentations-relation a b))
          (holds (climi::stupid-subtypep a b)))))))

(defun discard-presentations-kinds (typed kinds)
  (labels ((contains-p (descriptor)
             (and (consp descriptor)
                  (or (member (first descriptor) kinds)
                      (some #'contains-p (rest descriptor))))))
    (when (contains-p (presentations-typed-type typed))
      (discard))))

(defun discard-presentations-and (typed)
  (discard-presentations-kinds typed '(:ptype-and)))

;;; Numeric types against an interval model

(defparameter *presentations-numeric-parents*
  '(:integer :rational :ratio :rational :rational :real :float :real :real nil))

(defun presentations-numeric-ancestor-p (name ancestor)
  (loop for current = name then (getf *presentations-numeric-parents* current)
        while current
          thereis (eq current ancestor)))

(defun presentations-effective-bound (name bound direction)
  "The bound as a number and whether it is excluded, given that only integers or
only ratios lie in the range. DIRECTION points into the range."
  (let ((number (presentations-bound-number bound))
        (open (consp bound)))
    (cond ((null bound) nil)
          ((eq name :integer)
           (list (cond ((not (integerp number))
                        (if (plusp direction) (ceiling number) (floor number)))
                       (open (+ number direction))
                       (t number))
                 nil))
          ((eq name :ratio) (list number (or open (integerp number))))
          (t (list number open)))))

(defun presentations-interval-subset-p (sub super)
  (destructuring-bind (sub-name sub-low sub-high) (rest sub)
    (destructuring-bind (super-name super-low super-high) (rest super)
      (flet ((inside-p (bound super-bound direction)
               (or (null super-bound)
                   (let ((inner (presentations-effective-bound sub-name bound direction))
                         (outer (presentations-effective-bound super-name super-bound
                                                               direction)))
                     (and inner
                          (let ((difference (* direction (- (first inner) (first outer)))))
                            (or (plusp difference)
                                (and (zerop difference)
                                     (or (second inner) (not (second outer)))))))))))
        (and (presentations-numeric-ancestor-p sub-name super-name)
             (inside-p sub-low super-low 1)
             (inside-p sub-high super-high -1))))))

(defun check-presentations-interval (typed-a typed-b)
  (let* ((a (presentations-typed-type typed-a))
         (b (presentations-typed-type typed-b))
         (expected (presentations-interval-subset-p a b)))
    (classify (list (second a) (second b) expected))
    (holds (eq (if expected :yes :no)
               (presentations-relation (realize a) (realize b)))
           "~S ~S" (realize a) (realize b))))

(defproperty presentations.subtypep.intervals
    ((typed-a (gen-presentations-range :names '(:integer :rational :real :float)
                                       :bounds '(:none :closed)))
     (typed-b (gen-presentations-range :names '(:integer :rational :real :float))))
    (:suite :mcclim.properties.presentations)
  (check-presentations-interval typed-a typed-b))

(defproperty presentations.subtypep.integer-intervals
    ((typed-a (gen-presentations-range :names '(:integer)))
     (typed-b (gen-presentations-range :names '(:integer))))
    (:suite :mcclim.properties.presentations)
  (check-presentations-interval typed-a typed-b))

(defproperty presentations.subtypep.exclusive-integer-bound
    ((low (integer)) (width (gen-natural)) (name (gen-member :rational :real)))
    (:suite :mcclim.properties.presentations
     :known-failure "(integer (0) 3) is reported as definitely not a subtype of (rational 1 3), as on Genera")
  (let ((sub `(:ptype-range :integer (:open ,low) ,(+ low width 2)))
        (super `(:ptype-range ,name ,(1+ low) ,(+ low width 2))))
    (holds (not (eq :no (presentations-relation (realize sub) (realize super)))))))

(defproperty presentations.subtypep.integer-ratio-bound
    ((low (integer)) (width (gen-natural)) (name (gen-member :ratio :rational :real)))
    (:suite :mcclim.properties.presentations
     :known-failure "(ratio 0 2) is reported as definitely not a subtype of (ratio (0) (2)), as on Genera")
  (let ((sub `(:ptype-range :ratio ,low ,(+ low width 2)))
        (super `(:ptype-range ,name (:open ,low) (:open ,(+ low width 2)))))
    (holds (not (eq :no (presentations-relation (realize sub) (realize super)))))))

(defproperty presentations.subtypep.covering-or
    ((low (integer)) (left (gen-natural)) (right (gen-natural)))
    (:suite :mcclim.properties.presentations)
  (let* ((middle (+ low left))
         (high (+ middle 1 right))
         (range `(integer ,low ,high))
         (cover `(or (integer ,low ,middle) (integer ,(1+ middle) ,high))))
    (holds (not (eq :no (presentations-relation range cover))))))

(defproperty presentations.subtypep.or-never-denies
    ((typed-a (gen-presentations-leaf)) (typed-b (gen-presentations-leaf))
     (typed-c (gen-presentations-leaf)))
    (:suite :mcclim.properties.presentations)
  (let ((a (presentations-expand (first (realize typed-a))))
        (b (presentations-expand (first (realize typed-b))))
        (c (presentations-expand (first (realize typed-c)))))
    (when (member (presentation-type-name a) '(t nil))
      (discard))
    (let ((relation (presentations-relation a `(or ,b ,c))))
      (classify relation)
      (holds (not (eq :no relation)) "~S (or ~S ~S)" a b c)
      (holds (eq (eq :yes relation)
                 (and (or (eq :yes (presentations-relation a b))
                          (eq :yes (presentations-relation a c)))
                      t))))))

;;; PRESENTATION-TYPEP and PRESENTATION-TYPE-OF

(defparameter *presentations-common-lisp-types*
  '(:null :boolean :symbol :keyword :number :complex :real :rational :integer
    :ratio :float :character :string :pathname))

(defproperty presentations.typep.agrees-with-common-lisp
    ((typed (gen-presentations-typed)))
    (:suite :mcclim.properties.presentations)
  (dolist (value (list* #\a #p"a" #c(1 2) (rest (realize typed))))
    (dolist (name *presentations-common-lisp-types*)
      (let ((type (presentations-standard-name name)))
        (holds (eq (and (typep value type) t)
                   (and (presentation-typep value type) t))
               "~S ~S" value type)))))

(defproperty presentations.typep.ranges-agree-with-common-lisp
    ((typed (gen-presentations-range)) (number (gen-presentations-number)))
    (:suite :mcclim.properties.presentations)
  (destructuring-bind (type . values) (realize typed)
    (dolist (value (cons number values))
      (holds (eq (typep value (if (eq (first type) 'ratio)
                                  `(and ratio (rational ,@(rest type)))
                                  type))
                 (and (presentation-typep value type) t))
             "~S ~S" value type))))

(defproperty presentations.typep.meta-types
    ((typed-a (gen-presentations-leaf)) (typed-b (gen-presentations-leaf)))
    (:suite :mcclim.properties.presentations)
  (destructuring-bind (a . a-values) (realize typed-a)
    (destructuring-bind (b . b-values) (realize typed-b)
      (let ((a (presentations-expand a))
            (b (presentations-expand b)))
        (dolist (value (append a-values b-values))
          (let ((in-a (and (presentation-typep value a) t))
                (in-b (and (presentation-typep value b) t)))
            (flet ((agrees-p (expected type)
                     (eq expected (and (presentation-typep value type) t))))
              (holds (agrees-p (or in-a in-b) `(or ,a ,b)))
              (holds (agrees-p (and in-a in-b) `(and ,a ,b)))
              (holds (agrees-p (and in-a (not in-b)) `(and ,a (not ,b))))
              (holds (agrees-p (and in-a (presentations-even-p value))
                               `(and ,a (satisfies presentations-even-p)))))))))))

(defproperty presentations.typep.not-satisfies
    ((typed (gen-presentations-leaf)))
    (:suite :mcclim.properties.presentations)
  (destructuring-bind (type . values) (realize typed)
    (let ((type (presentations-expand type)))
      (dolist (value values)
        (holds (eq (not (presentations-even-p value))
                   (and (presentation-typep
                         value `(and ,type (not (satisfies presentations-even-p))))
                        t)))))))

(defproperty presentations.typep.not-abbreviation
    ((typed (gen-presentations-choice :names '(:member :member-sequence :member-alist)))
     (number (integer)))
    (:suite :mcclim.properties.presentations)
  (let ((type (first (realize typed))))
    (holds (eq (not (presentation-typep number (presentations-expand type)))
               (and (presentation-typep number (presentations-expand
                                                `(and integer (not ,type))))
                    t)))))

(defproperty presentations.type-of.contains-object
    ((typed (gen-presentations-typed)))
    (:suite :mcclim.properties.presentations)
  (dolist (value (list* #\a #p"a" #c(1 2) '(1 . 2) (make-array '(1 1) :initial-element 0)
                        (rest (realize typed))))
    (let ((type (presentation-type-of value)))
      (holds (presentation-type-specifier-p type))
      (holds (presentation-typep value type)))))

(defclass presentations-left () ())
(defclass presentations-right () ())
(defclass presentations-pair (presentations-left presentations-right) ())

(defproperty presentations.type-of.names-and-parents
    ((n (gen-integer-in -1000 1000)) (base (gen-integer-in 2 36)))
    (:suite :mcclim.properties.presentations)
  (declare (notinline presentation-type-name))
  (flet ((check (object name type parents)
           (holds (eq name (presentation-type-of object)))
           (holds (eq name (presentation-type-name type)))
           (holds (eq name (class-presentation-type-name (find-presentation-type-class name))))
           (let ((direct (coerce (presentation-type-direct-supertypes type) 'list)))
             (holds (= (length parents) (length direct)) "~S: ~S" type direct)
             (holds (null (set-difference parents direct)) "~S: ~S" type direct)
             (dolist (parent direct)
               (holds (eq :yes (presentations-relation type parent)) "~S: ~S" type parent)))))
    (check n 'integer `((integer ,n ,n) :base ,base) '(rational))
    (check (+ n 1/2) 'ratio 'ratio '(rational))
    (check (complex n 1) 'complex '(complex integer) '(number))
    (holds (eq 'float (presentation-type-of (float n))))
    (holds (member 'presentations-left (presentation-type-direct-supertypes 'presentations-pair)))
    (let ((object (make-instance 'presentations-pair)))
      (dolist (type (list 'presentations-pair (class-of object)))
        (check object 'presentations-pair type '(presentations-left presentations-right))))))

;;; Specifiers

(defun presentations-reassemble (type)
  (climi::with-presentation-type-decoded (name parameters options) type
    (if options
        `((,name ,@parameters) ,@options)
        `(,name ,@parameters))))

(defproperty presentations.specifier.reassembles
    ((typed (gen-presentations-typed)))
    (:suite :mcclim.properties.presentations)
  (discard-presentations-and typed)
  (let* ((type (presentations-expand (first (realize typed))))
         (copy (presentations-reassemble type)))
    (holds (eq (presentation-type-name type) (presentation-type-name copy)))
    (holds (presentation-type-specifier-p copy))
    (holds (eq :yes (presentations-relation type copy)))
    (holds (eq :yes (presentations-relation copy type)))))

(defproperty presentations.specifier.expansion-idempotent
    ((typed (gen-presentations-typed)))
    (:suite :mcclim.properties.presentations)
  (let* ((type (first (realize typed)))
         (expanded (presentations-expand type)))
    (multiple-value-bind (again expandedp)
        (expand-presentation-type-abbreviation expanded)
      (holds (equal expanded again))
      (holds (not expandedp)))
    (dolist (value (rest (realize typed)))
      (holds (presentation-typep value expanded)))))

(defproperty presentations.specifier.omits-default-options
    ((typed (gen-presentations-range)) (base (gen-integer-in 2 36)) (radix (gen-boolean)))
    (:suite :mcclim.properties.presentations)
  (let* ((type (first (realize typed)))
         (made (make-presentation-type-specifier type :base base :radix radix))
         (options (climi::with-presentation-type-decoded (name parameters options) made
                    (holds (eq name (first type)))
                    (holds (equal parameters (rest type)))
                    options)))
    (holds (equal options (append (unless (= base 10) (list :base base))
                                  (when radix (list :radix radix)))))))

(defproperty presentations.specifier.lambda-lists
    ((name (apply #'gen-member *presentations-range-types*)))
    (:suite :mcclim.properties.presentations)
  (let ((name (presentations-standard-name name)))
    (holds (equal '(&optional low high)
                  (mapcar (lambda (parameter)
                            (intern (symbol-name (alexandria:ensure-car parameter))
                                    '#:clim-properties))
                          (presentation-type-parameters name))))
    (holds (equal '("BASE" "RADIX")
                  (loop for option in (presentation-type-options name)
                        for option-name = (symbol-name (alexandria:ensure-car option))
                        unless (string= option-name "DESCRIPTION")
                          collect option-name)))))

;;; Descriptions

(defproperty presentations.describe.names-the-bounds
    ((typed (gen-presentations-range)))
    (:suite :mcclim.properties.presentations)
  (with-presentations-syntax ()
    (let* ((type (first (realize typed)))
           (text (describe-presentation-type type nil)))
      (dolist (bound (remove '* (rest type)))
        (holds (search (prin1-to-string (alexandria:ensure-car bound)) text)
               "~S does not name ~S" text bound)))))
