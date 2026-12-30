(cl:in-package #:clim-properties)

(defun presentations-print (value type)
  (present-to-string value type :acceptably t))

(defun presentations-accepted-type (type)
  (if (eq (presentation-type-name type) 'and)
      (presentations-accepted-type (presentations-expand (second type)))
      type))

(defun check-presentations-round-trip (typed &key (test #'presentations-equal))
  (destructuring-bind (type . values) (realize typed)
    (with-presentations-syntax ()
      (dolist (value values)
        (let ((string (presentations-print value type)))
          (multiple-value-bind (object returned-type position)
              (accept-from-string type string)
            (holds (funcall test value object) "from ~S" string)
            (holds (<= (length string) position) "stopped inside ~S" string)
            (let ((returned (presentations-expand returned-type))
                  (wanted (presentations-accepted-type (presentations-expand type))))
              (holds (or (equal returned wanted)
                         (eq :yes (presentations-relation returned wanted)))
                     "~S from ~S" returned string))))))))

(defmacro define-presentations-round-trip (name generator &rest options)
  `(defproperty ,name ((typed ,generator))
       (:suite :mcclim.properties.presentations ,@options)
     (check-presentations-round-trip typed)))

(define-presentations-round-trip presentations.round-trip.null
  (gen-presentations-null))
(define-presentations-round-trip presentations.round-trip.boolean
  (gen-presentations-boolean))
(define-presentations-round-trip presentations.round-trip.symbol
  (gen-presentations-symbol))
(define-presentations-round-trip presentations.round-trip.keyword
  (gen-presentations-keyword))
(define-presentations-round-trip presentations.round-trip.number
  (tuple :ptyped (gen-member '(:ptype :number)) (gen-presentations-number)))
(define-presentations-round-trip presentations.round-trip.real
  (gen-presentations-real))
(define-presentations-round-trip presentations.round-trip.float
  (gen-presentations-float))
(define-presentations-round-trip presentations.round-trip.ranges
  (gen-presentations-range))
(define-presentations-round-trip presentations.round-trip.based-numbers
  (gen-presentations-based-number))
(define-presentations-round-trip presentations.round-trip.complex
  (gen-presentations-complex))
(define-presentations-round-trip presentations.round-trip.character
  (tuple :ptyped (gen-member '(:ptype :character))
         (apply #'gen-member *ascii-characters*)))
(define-presentations-round-trip presentations.round-trip.string
  (gen-presentations-string))
(define-presentations-round-trip presentations.round-trip.string-with-quotes
  (gen-presentations-string :characters '(#\a #\Space #\" #\\)))
(define-presentations-round-trip presentations.round-trip.pathname
  (gen-presentations-exact-pathname))
(define-presentations-round-trip presentations.round-trip.member
  (gen-presentations-choice :names '(:member)))
(define-presentations-round-trip presentations.round-trip.member-sequence
  (gen-presentations-choice :names '(:member-sequence)))
(define-presentations-round-trip presentations.round-trip.member-alist
  (gen-presentations-choice :names '(:member-alist)))
(define-presentations-round-trip presentations.round-trip.subset
  (gen-presentations-choice :names '(:subset :subset-sequence)))
(define-presentations-round-trip presentations.round-trip.subset-alist
  (gen-presentations-choice :names '(:subset-alist)))
(define-presentations-round-trip presentations.round-trip.sequence
  (gen-presentations-sequence))
(define-presentations-round-trip presentations.round-trip.sequence-of-other-types
  (gen-presentations-sequence
   :element (lambda ()
              (generator (frequency (1 (gen-presentations-complex))
                                    (1 (gen-presentations-symbol))
                                    (1 (gen-presentations-real))
                                    (1 (gen-presentations-float))
                                    (1 (gen-presentations-exact-pathname)))))))
(define-presentations-round-trip presentations.round-trip.sequence-enumerated
  (gen-presentations-enumerated))
(define-presentations-round-trip presentations.round-trip.and
  (gen-presentations-and))

(defproperty presentations.round-trip.merged-pathname
    ((typed (gen-presentations-pathname)))
    (:suite :mcclim.properties.presentations)
  (with-presentations-syntax ()
    (let* ((pathname (second (realize typed)))
           (string (presentations-print pathname 'pathname)))
      (holds (equal (merge-pathnames pathname *default-pathname-defaults*)
                    (accept-from-string 'pathname string))))))

(defproperty presentations.round-trip.nested-sequence
    ((outer (gen-presentations-sequence
             :element (lambda ()
                        (gen-presentations-sequence
                         :element (lambda ()
                                    (gen-presentations-range :names '(:integer :ratio))))))))
    (:suite :mcclim.properties.presentations)
  (destructuring-bind (type . values) (rest outer)
    (check-presentations-round-trip
     `(:ptyped (:ptype-sequence ,(second type) #\;) ,@values))))

(defproperty presentations.round-trip.other-separators
    ((typed (gen-presentations-sequence
             :element (lambda () (gen-presentations-range :names '(:integer)))))
     (separator (gen-member #\Space #\| #\:)))
    (:suite :mcclim.properties.presentations)
  (destructuring-bind (type . values) (rest typed)
    (check-presentations-round-trip
     `(:ptyped (:ptype-sequence ,(second type) ,separator) ,@values))))

;;; OR and the types defined in terms of it. A value whose text an earlier
;;; alternative accepts cannot come back as itself, so such trials only check
;;; that some alternative took the text.

(defun presentations-accepts-p (type string)
  "Whether TYPE reads all of STRING but blanks at its end."
  (handler-case (let ((end (nth-value 2 (accept-from-string type string))))
                  (every #'climi::whitespace-character-p (subseq string end)))
    (parse-error () nil)))

(defun check-presentations-or (typed)
  (destructuring-bind (type . values) (realize typed)
    (with-presentations-syntax ()
      (let ((alternatives (rest (presentations-expand type))))
        (dolist (value values)
          (let* ((string (presentations-print value type))
                 (own (find-if (lambda (alternative)
                                 (presentation-typep value alternative))
                               alternatives))
                 (first (find-if (lambda (alternative)
                                   (presentations-accepts-p alternative string))
                                 alternatives)))
            (multiple-value-bind (object returned-type) (accept-from-string type string)
              (cond ((eq own first)
                     (classify :own)
                     (holds (presentations-equal value object) "from ~S" string)
                     (holds (eq :yes (presentations-relation
                                      (presentations-expand returned-type) own))
                            "from ~S" string))
                    (t
                     (classify :ambiguous)
                     (holds (presentation-typep object first) "from ~S" string))))))))))

(defun presentations-stringless-p (typed)
  (notany #'stringp (presentations-typed-values typed)))

(defproperty presentations.round-trip.or
    ((typed (gen-presentations-or)))
    (:suite :mcclim.properties.presentations)
  (unless (presentations-stringless-p typed) (discard))
  (check-presentations-or typed))

(defproperty presentations.round-trip.or-with-strings
    ((typed-a (gen-presentations-range)) (string (gen-ascii-string)))
    (:suite :mcclim.properties.presentations)
  (check-presentations-or
   `(:ptyped (:ptype-or ,(presentations-typed-type typed-a) (:ptype :string))
             ,(concatenate 'string "x" (remove-if (lambda (character)
                                                    (find character "\"\\"))
                                                  string)))))

(defproperty presentations.round-trip.or-with-numeric-strings
    ((typed (gen-presentations-range)))
    (:suite :mcclim.properties.presentations)
  (check-presentations-or
   `(:ptyped (:ptype-or ,(presentations-typed-type typed) (:ptype :string))
             ,(prin1-to-string (presentations-first-value typed)))))

(defproperty presentations.round-trip.token-or-type
    ((typed (gen-presentations-range)))
    (:suite :mcclim.properties.presentations)
  (check-presentations-or
   `(:ptyped (:ptype-token-or (:all :none) ,(presentations-typed-type typed))
             :all :none ,@(presentations-typed-values typed))))

(defproperty presentations.round-trip.null-or-type
    ((typed (gen-presentations-leaf)))
    (:suite :mcclim.properties.presentations)
  (unless (presentations-stringless-p typed) (discard))
  (check-presentations-or
   `(:ptyped (:ptype-null-or ,(presentations-typed-type typed))
             nil ,@(presentations-typed-values typed))))

(defproperty presentations.round-trip.type-or-string
    ((typed (gen-presentations-range)))
    (:suite :mcclim.properties.presentations)
  (check-presentations-or
   `(:ptyped (:ptype-or-string ,(presentations-typed-type typed))
             "plain" ,@(presentations-typed-values typed))))

(define-generator gen-presentations-expression () #'presentations-value-p
  (frequency (3 (gen-presentations-number)) (2 (gen-ascii-string))
             (2 (map #'alexandria:make-keyword (gen-ascii-string)))
             (2 (tuple :pvalue-symbol (gen-ascii-string)))
             (1 (apply #'gen-member *ascii-characters*))
             (1 (gen-boolean))
             (2 (map (lambda (kind numbers strings)
                       `(,kind ,@numbers (:pvalue-list ,@strings)))
                     (gen-member :pvalue-list :pvalue-vector)
                     (list (gen-presentations-number)) (list (gen-ascii-string))))))

(defproperty presentations.round-trip.expression
    ((value (gen-presentations-expression)) (name (gen-member :expression :form :t)))
    (:suite :mcclim.properties.presentations)
  (check-presentations-round-trip `(:ptyped (:ptype ,name) ,value) :test #'equalp))

;;; Names are printed as they are, also with the separator in them, as on Genera

(defproperty presentations.prints.names-with-separators
    ((name (gen-member "a,b" "a,b c" ",")) (kind (gen-member :member-sequence :subset-sequence)))
    (:suite :mcclim.properties.presentations)
  (let ((type (realize `(:ptype-choice ,kind ,name "z"))))
    (with-presentations-syntax ()
      (holds (equal (format nil "~A,z" name)
                    (remove #\Space
                            (presentations-print (list name "z")
                                                 (if (eq kind :member-sequence)
                                                     `(sequence ,type)
                                                     type))
                            :start (length name)))))))

;;; Text that does not denote a value of the type

(defun check-presentations-rejects (type string)
  (holds (eq :rejected (handler-case (list :accepted (accept-from-string type string))
                         (parse-error () :rejected)))
         "~S ~S" type string))

(defproperty presentations.rejects.out-of-range
    ((typed (gen-presentations-range :bounds '(:closed :open)))
     (distance (gen-natural)) (abovep (gen-boolean)))
    (:suite :mcclim.properties.presentations)
  (destructuring-bind (name low high) (rest (presentations-typed-type typed))
    (let* ((beyond (+ distance (if (eq name :ratio) 1/2 1)))
           (value (if abovep
                      (+ (presentations-bound-number high) beyond)
                      (- (presentations-bound-number low) beyond)))
           (value (if (eq name :float) (float value 1d0) value)))
      (with-presentations-syntax ()
        (check-presentations-rejects (first (realize typed)) (prin1-to-string value))))))

(defproperty presentations.rejects.other-names
    ((typed (gen-presentations-choice
             :names '(:member :member-sequence :member-alist :subset))))
    (:suite :mcclim.properties.presentations)
  (with-presentations-syntax ()
    (check-presentations-rejects (first (realize typed)) "zebra")))

(defproperty presentations.rejects.other-lengths
    ((typed (gen-presentations-string)) (extra (gen-integer-in 1 5)))
    (:suite :mcclim.properties.presentations)
  (with-presentations-syntax ()
    (let ((string (presentations-first-value typed)))
      (check-presentations-rejects `(string ,(+ (length string) extra))
                                   (prin1-to-string string)))))

(defproperty presentations.rejects.short-enumerations
    ((typed (gen-presentations-range)) (missing (gen-integer-in 1 3)))
    (:suite :mcclim.properties.presentations)
  (destructuring-bind (type value &rest values) (realize typed)
    (declare (ignore values))
    (with-presentations-syntax ()
      (check-presentations-rejects
       `(sequence-enumerated ,type ,@(loop repeat missing collect type))
       (presentations-print value type)))))

(defun check-presentations-rejects-empty (type)
  "No elements are printed as the empty text, which is no input, as on Genera."
  (with-presentations-syntax ()
    (holds (equal "" (presentations-print '() type)))
    (check-presentations-rejects type "")))

(defproperty presentations.rejects.empty-sequences
    ((typed (gen-presentations-range)))
    (:suite :mcclim.properties.presentations)
  (check-presentations-rejects-empty `(sequence ,(first (realize typed)))))

(defproperty presentations.rejects.empty-subsets
    ((typed (gen-presentations-choice :names '(:subset :subset-sequence))))
    (:suite :mcclim.properties.presentations)
  (check-presentations-rejects-empty (first (realize typed))))

(defun check-presentations-any-text (type string)
  "ACCEPT either signals PARSE-ERROR or returns an object of TYPE."
  (let ((type (presentations-expand type)))
    (with-presentations-syntax ()
      (multiple-value-bind (acceptedp object)
          (handler-case (values t (accept-from-string type string))
            (parse-error () nil))
        (classify (if acceptedp :accepted :rejected))
        (when acceptedp
          (holds (presentation-typep object type) "from ~S" string))))))

(define-generator gen-presentations-text () #'stringp
  (gen-string-of "a1 -/.,\"():'|\\;" :max-length 10))

(defproperty presentations.any-text.is-parsed-or-rejected
    ((typed (gen-presentations-typed)) (string (gen-presentations-text)))
    (:suite :mcclim.properties.presentations)
  (check-presentations-any-text (first (realize typed)) string))

(defproperty presentations.any-text.expression
    ((string (gen-presentations-text)))
    (:suite :mcclim.properties.presentations)
  (check-presentations-any-text 'expression string))

(defproperty presentations.any-text.other-presentation
    ((typed-a (gen-presentations-typed)) (typed-b (gen-presentations-typed)))
    (:suite :mcclim.properties.presentations)
  (destructuring-bind (type . values) (realize typed-b)
    (dolist (value values)
      (check-presentations-any-text
       (first (realize typed-a))
       (with-presentations-syntax () (presentations-print value type))))))

;;; Methods

(define-presentation-type measured-thing (&optional (unit "mm")) :options ((mark "+")))

(defproperty presentations.method.type-argument-has-any-name
    ((argument (gen-member 'type 'kind 'typep 'ptype)) (unit (gen-member "mm" "inch"))
     (mark (gen-member "+" "-")))
    (:suite :mcclim.properties.presentations :cost :heavy)
  "A method calls the argument with the type as it likes, and gets the parameters and options."
  (handler-bind ((warning #'muffle-warning))
    (funcall (compile nil `(lambda ()
                             (define-presentation-method present
                                 (object (,argument measured-thing) stream (view textual-view) &key)
                               (format stream "~A~D ~A ~(~A~)" mark object unit
                                       (presentation-type-name ,argument)))))))
  (holds (equal (format nil "~A7 ~A measured-thing" mark unit)
                (present-to-string 7 `((measured-thing ,unit) :mark ,mark)))))
