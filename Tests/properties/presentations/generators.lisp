(cl:in-package #:clim-properties)

;;; Presentation type specifiers

(defpackage #:clim-properties-symbols (:use))

(defparameter *presentations-symbols* (find-package '#:clim-properties-symbols))

(defparameter *presentations-simple-types*
  '(:t :nil :null :boolean :symbol :keyword :number :complex :real :rational
    :integer :ratio :float :character :string :pathname :expression :form))

(defparameter *presentations-range-types*
  '(:integer :rational :real :float :ratio))

(defparameter *presentations-choice-types*
  '(:member :member-sequence :member-alist :subset :subset-sequence :subset-alist))

(defun presentations-descriptors-p (kinds descriptors)
  (every (lambda (descriptor) (apply #'descriptor-kind-p descriptor kinds))
         descriptors))

(defparameter *presentations-type-kinds*
  '(:ptype :ptype-range :ptype-base :ptype-exact-pathname :ptype-string :ptype-complex :ptype-choice
    :ptype-sequence :ptype-enumerated :ptype-or :ptype-and :ptype-not
    :ptype-satisfies :ptype-token-or :ptype-null-or :ptype-or-string))

(defun presentations-types-p (&rest descriptors)
  (presentations-descriptors-p *presentations-type-kinds* descriptors))

(defun presentations-standard-name (keyword)
  (intern (symbol-name keyword) '#:clim))

(define-descriptor :ptype (name)
  :valid (member name *presentations-simple-types*)
  :realize (presentations-standard-name name))

(defun presentations-bound-p (bound)
  (typep bound '(or null rational (cons (eql :open) (cons rational null)))))

(defun presentations-bound-number (bound)
  (if (consp bound) (second bound) bound))

(defun presentations-realize-bound (bound)
  (cond ((null bound) '*)
        ((consp bound) (list (second bound)))
        (t bound)))

(define-descriptor :ptype-range (name low high)
  :valid (and (member name *presentations-range-types*)
              (presentations-bound-p low)
              (presentations-bound-p high)
              (or (null low) (null high)
                  (< (presentations-bound-number low)
                     (presentations-bound-number high))))
  :realize (list (presentations-standard-name name)
                 (presentations-realize-bound low)
                 (presentations-realize-bound high)))

(define-descriptor :ptype-exact-pathname ()
  :valid t
  :realize '((pathname) :merge-default nil))

(define-descriptor :ptype-base (type base radix)
  :valid (and (presentations-types-p type)
              (typep base '(integer 2 36))
              (typep radix 'boolean))
  :realize (list (alexandria:ensure-list (realize type)) :base base :radix radix))

(define-descriptor :ptype-string (length)
  :valid (typep length '(integer 0))
  :realize (list 'string length))

(define-descriptor :ptype-complex (part-type)
  :valid (presentations-types-p part-type)
  :realize (list 'complex (realize part-type)))

(define-descriptor :pentry (form name value)
  :valid (and (member form '(:dotted :listed :plist)) (stringp name) (atom value))
  :realize (ecase form
             (:dotted (cons name value))
             (:listed (list name value))
             (:plist (list name :value value))))

(define-descriptor :ptype-choice (name &rest elements)
  :valid (and (member name *presentations-choice-types*)
              (every (lambda (element)
                       (or (atom element) (descriptor-kind-p element :pentry)))
                     elements))
  :realize (let ((elements (mapcar #'realize elements))
                 (name (presentations-standard-name name)))
             (case name
               ((member subset) (cons name elements))
               (t (list name elements :test 'equal)))))

(define-descriptor :ptype-sequence (type &optional separator)
  :valid (and (presentations-types-p type)
              (typep separator '(or null character)))
  :realize (let ((specifier (list 'sequence (realize type))))
             (if separator (list specifier :separator separator) specifier)))

(define-descriptor :ptype-enumerated (&rest types)
  :valid (apply #'presentations-types-p types)
  :realize (cons 'sequence-enumerated (mapcar #'realize types)))

(define-descriptor :ptype-or (&rest types)
  :valid (apply #'presentations-types-p types)
  :realize (cons 'or (mapcar #'realize types)))

(define-descriptor :ptype-and (&rest types)
  :valid (and types (apply #'presentations-types-p types))
  :realize (cons 'and (mapcar #'realize types)))

(define-descriptor :ptype-not (type)
  :valid (presentations-types-p type)
  :realize (list 'not (realize type)))

(defun presentations-anything-p (object)
  (declare (ignore object))
  t)

(defun presentations-even-p (object)
  (and (integerp object) (evenp object)))

(define-descriptor :ptype-satisfies (predicate)
  :valid (member predicate '(:anything :even))
  :realize (list 'satisfies (ecase predicate
                              (:anything 'presentations-anything-p)
                              (:even 'presentations-even-p))))

(define-descriptor :ptype-token-or (tokens type)
  :valid (and (every #'keywordp tokens) (presentations-types-p type))
  :realize (list 'token-or-type tokens (realize type)))

(define-descriptor :ptype-null-or (type)
  :valid (presentations-types-p type)
  :realize (list 'null-or-type (realize type)))

(define-descriptor :ptype-or-string (type)
  :valid (presentations-types-p type)
  :realize (list 'type-or-string (realize type)))

;;; Values

(define-descriptor :pvalue-symbol (name)
  :valid (stringp name)
  :realize (values (intern name *presentations-symbols*)))

(define-descriptor :pvalue-complex (real imaginary)
  :valid (and (realp real) (realp imaginary) (/= imaginary 0))
  :realize (complex real imaginary))

(define-descriptor :pvalue-pathname (directories name type)
  :valid (and (every #'stringp directories) (stringp name)
              (typep type '(or null string)))
  :realize (make-pathname :directory (when directories
                                       (cons :relative directories))
                          :name name :type type))

(defun presentations-value-p (value)
  (or (atom value)
      (descriptor-kind-p value :pvalue-symbol :pvalue-complex :pvalue-pathname
                         :pvalue-list :pvalue-vector)))

(defun presentations-realize-value (value)
  "Copies strings, so that a value is never identical to one inside its type."
  (if (stringp value) (copy-seq value) (realize value)))

(define-descriptor :pvalue-list (&rest elements)
  :valid (every #'presentations-value-p elements)
  :realize (mapcar #'presentations-realize-value elements))

(define-descriptor :pvalue-vector (&rest elements)
  :valid (every #'presentations-value-p elements)
  :realize (map 'vector #'presentations-realize-value elements))

;;; A type with values that belong to it, built together

(define-descriptor :ptyped (type &rest values)
  :valid (and (presentations-types-p type) values
              (every #'presentations-value-p values))
  :realize (cons (realize type) (mapcar #'presentations-realize-value values)))

(defun presentations-typed-p (value)
  (descriptor-kind-p value :ptyped))

(defun presentations-typed-type (typed)
  (second typed))

(defun presentations-typed-values (typed)
  (cddr typed))

(defun presentations-first-value (typed)
  (first (presentations-typed-values typed)))

;;; Numbers

(defun presentations-make-range (name low width low-kind high-kind offset)
  "A range of at least two units with one value inside it and, where the type and
bound allow, the end points."
  (let* ((high (+ low width 2))
         (interior (+ low 1 (mod offset (1+ width)))))
    (flet ((bound (kind number)
             (ecase kind (:none nil) (:closed number) (:open (list :open number))))
           (value (number)
             (ecase name
               ((:integer :rational) number)
               (:ratio (+ number 1/2))
               (:real (if (evenp offset) number (+ number 1/2)))
               (:float (+ number 0.5d0)))))
      `(:ptyped (:ptype-range ,name ,(bound low-kind low) ,(bound high-kind high))
                ,(value interior)
                ,@(unless (member name '(:ratio :float))
                    (append (when (eq low-kind :closed) (list low))
                            (when (eq high-kind :closed) (list high))))))))

(define-generator gen-presentations-range
    (&key (names *presentations-range-types*) (bounds '(:none :closed :open)))
    #'presentations-typed-p
  (map #'presentations-make-range
       (apply #'gen-member names) (integer) (gen-natural)
       (apply #'gen-member bounds) (apply #'gen-member bounds) (gen-natural)))

(define-generator gen-presentations-number () #'realp
  (frequency (3 (integer)) (2 (gen-rational)) (2 (gen-float))
             (1 (map (lambda (float) (coerce float 'single-float)) (gen-float)))
             (1 (map (lambda (mantissa exponent) (* mantissa (expt 10d0 exponent)))
                     (integer) (gen-integer-in -20 20)))))

(define-generator gen-presentations-real () #'presentations-typed-p
  (tuple :ptyped (gen-member '(:ptype :real)) (gen-presentations-number)))

(define-generator gen-presentations-float () #'presentations-typed-p
  (map (lambda (number) `(:ptyped (:ptype :float) ,(if (floatp number)
                                                       number
                                                       (coerce number 'double-float))))
       (gen-presentations-number)))

(define-generator gen-presentations-based-number () #'presentations-typed-p
  (map (lambda (typed base radix)
         `(:ptyped (:ptype-base ,(presentations-typed-type typed) ,base ,radix)
                   ,@(presentations-typed-values typed)))
       (gen-presentations-range :names '(:integer :rational :ratio))
       (gen-integer-in 2 36) (gen-boolean)))

(define-generator gen-presentations-complex () #'presentations-typed-p
  (frequency
   (2 (map (lambda (real imaginary)
             `(:ptyped (:ptype-complex (:ptype :integer))
                       (:pvalue-complex ,real ,(if (zerop imaginary) 1 imaginary))))
           (integer) (integer)))
   (2 (map (lambda (real imaginary)
             `(:ptyped (:ptype :complex)
                       (:pvalue-complex ,real ,(if (zerop imaginary) 1 imaginary))))
           (gen-presentations-number) (gen-presentations-number)))))

;;; Symbols, characters, strings and pathnames

(defparameter *presentations-word-characters*
  (coerce "abcXYZ019-" 'list))

(defparameter *presentations-plain-characters*
  (set-difference *ascii-characters* '(#\" #\\)))

(defun presentations-gen-word ()
  (generator (map (lambda (first rest) (concatenate 'string first rest))
                  (gen-member "a" "b" "X" "z")
                  (gen-string-of *presentations-word-characters* :max-length 8))))

(define-generator gen-presentations-symbol () #'presentations-typed-p
  (tuple :ptyped (gen-member '(:ptype :symbol))
         (tuple :pvalue-symbol (gen-ascii-string))))

(define-generator gen-presentations-keyword () #'presentations-typed-p
  (tuple :ptyped (gen-member '(:ptype :keyword))
         (map #'alexandria:make-keyword (gen-ascii-string))))

(define-generator gen-presentations-string
    (&key (characters *presentations-plain-characters*))
    #'presentations-typed-p
  (map (lambda (string sizedp)
         `(:ptyped ,(if sizedp `(:ptype-string ,(length string)) '(:ptype :string))
                   ,string))
       (gen-string-of characters) (gen-boolean)))

(define-generator gen-presentations-pathname () #'presentations-typed-p
  (tuple :ptyped (gen-member '(:ptype :pathname))
         (tuple :pvalue-pathname
                (list (presentations-gen-word) :max-length 3)
                (presentations-gen-word)
                (gen-member nil "lisp" "txt"))))

(define-generator gen-presentations-exact-pathname () #'presentations-typed-p
  (map (lambda (typed)
         `(:ptyped (:ptype-exact-pathname) ,@(presentations-typed-values typed)))
       (gen-presentations-pathname)))

;;; Choices. The names of the pool differ from each other when case is ignored,
;;; and some are prefixes of others.

(defparameter *presentations-keyword-pool*
  '(:red :redder :green :dark-red :dark 1 12 -3))

(defparameter *presentations-string-pool*
  '("a" "ab" "abc" "New" "New file" "new york" "x-y" "12"))

(defun presentations-pick (mask pool)
  (loop for index from 0
        for element in pool
        when (logbitp index mask) collect element))

(defun presentations-make-choice (name mask offset)
  (let* ((pool (ecase name
                 ((:member :subset) *presentations-keyword-pool*)
                 ((:member-sequence :subset-sequence) *presentations-string-pool*)
                 ((:member-alist :subset-alist)
                  '((:pentry :dotted "one" 1) (:pentry :listed "one more" 2)
                    (:pentry :plist "Three" :three) (:pentry :dotted "four" "4")
                    :five 6 (:pentry :listed "seven" "one")
                    (:pentry :dotted "eight" 1/2)))))
         (elements (presentations-pick mask pool))
         (values (loop for element in elements
                       collect (if (atom element) element (fourth element)))))
    `(:ptyped (:ptype-choice ,name ,@elements)
              ,@(if (member name '(:member :member-sequence :member-alist))
                    (alexandria:rotate values offset)
                    (list `(:pvalue-list
                            ,@(or (presentations-pick offset values) values)))))))

(define-generator gen-presentations-choice
    (&key (names '(:member :member-sequence :member-alist :subset :subset-sequence)))
    #'presentations-typed-p
  (map #'presentations-make-choice
       (apply #'gen-member names) (gen-integer-in 1 255) (gen-integer-in 0 255)))

(define-generator gen-presentations-boolean () #'presentations-typed-p
  (tuple :ptyped (gen-member '(:ptype :boolean)) (gen-boolean)))

(define-generator gen-presentations-null () #'presentations-typed-p
  (gen-member '(:ptyped (:ptype :null) nil)))

(define-generator gen-presentations-leaf () #'presentations-typed-p
  (frequency (4 (gen-presentations-range)) (1 (gen-presentations-based-number))
             (1 (gen-presentations-boolean)) (1 (gen-presentations-null))
             (2 (gen-presentations-keyword)) (2 (gen-presentations-string))
             (2 (gen-presentations-choice
                 :names '(:member :member-sequence :member-alist)))))

;;; Compound types

(defun presentations-repeat (values count)
  (loop for index below count collect (elt values (mod index (length values)))))

(define-generator gen-presentations-sequence (&key (element #'gen-presentations-leaf))
    #'presentations-typed-p
  (map (lambda (typed extra kind)
         `(:ptyped (:ptype-sequence ,(presentations-typed-type typed))
                   (,kind ,@(presentations-repeat (presentations-typed-values typed)
                                                  (1+ extra)))))
       (funcall element) (gen-integer-in 0 4) (gen-member :pvalue-list :pvalue-vector)))

(define-generator gen-presentations-enumerated () #'presentations-typed-p
  (map (lambda (typed kind)
         `(:ptyped (:ptype-enumerated ,@(mapcar #'presentations-typed-type typed))
                   (,kind ,@(mapcar #'presentations-first-value typed))))
       (list (gen-presentations-leaf) :min-length 1)
       (gen-member :pvalue-list :pvalue-vector)))

(define-generator gen-presentations-or () #'presentations-typed-p
  (map (lambda (first second)
         `(:ptyped (:ptype-or ,(presentations-typed-type first)
                              ,(presentations-typed-type second))
                   ,@(presentations-typed-values second)
                   ,@(presentations-typed-values first)))
       (gen-presentations-leaf) (gen-presentations-leaf)))

(define-generator gen-presentations-and () #'presentations-typed-p
  (map (lambda (typed second)
         (let ((type (presentations-typed-type typed)))
           `(:ptyped (:ptype-and ,type ,(if (eq second :self) type second))
                     ,@(presentations-typed-values typed))))
       (gen-presentations-leaf)
       (gen-member :self '(:ptype-satisfies :anything) '(:ptype-not (:ptype :pathname)))))

(define-generator gen-presentations-typed () #'presentations-typed-p
  (frequency (6 (gen-presentations-leaf)) (1 (gen-presentations-real))
             (1 (gen-presentations-float)) (1 (gen-presentations-symbol))
             (1 (gen-presentations-choice)) (2 (gen-presentations-sequence))
             (1 (gen-presentations-enumerated)) (2 (gen-presentations-or))
             (2 (gen-presentations-and))
             (1 (map (lambda (typed)
                       `(:ptyped (:ptype-null-or ,(presentations-typed-type typed))
                                 nil ,@(presentations-typed-values typed)))
                     (gen-presentations-leaf)))))

;;; Reading and printing in a fixed environment

(defmacro with-presentations-syntax (() &body body)
  `(let ((*package* *presentations-symbols*)
         (*read-default-float-format* 'single-float)
         (*read-base* 10) (*print-base* 10) (*print-radix* nil)
         (*print-case* :upcase) (*print-pretty* nil)
         (*print-length* nil) (*print-level* nil)
         (*read-eval* nil)
         (*default-pathname-defaults* #p"/nonexistent-mcclim-properties/"))
     ,@body))

(defun presentations-expand (type)
  (values (expand-presentation-type-abbreviation type)))

(defun presentations-equal (a b)
  "Lists and vectors are equal if their elements are, because the specification
leaves it open which one ACCEPT returns for the sequence types."
  (cond ((and (stringp a) (stringp b)) (string= a b))
        ((or (stringp a) (stringp b)) nil)
        ((and (typep a 'sequence) (typep b 'sequence))
         (and (= (length a) (length b)) (every #'presentations-equal a b)))
        (t (equal a b))))
