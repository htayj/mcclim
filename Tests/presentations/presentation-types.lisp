(cl:in-package #:clim-tests)

(def-suite* :mcclim.presentations
  :in :mcclim)


;;; Presentation Types
;;; ============================================================================

(defparameter *presentation-type-supertypes*
  '(;; 23.8.1
    (t)
    ;; NIL is a special case
    (null t) (boolean t) (symbol t) (keyword symbol t) (blank-area t)
    ;; 23.8.2
    (number t) (complex number t) (real number t) (rational real number t)
    (integer rational real number t) (ratio rational real number t)
    (float real number t)
    ;; 23.8.3
    (character t) (string t)
    ;; 23.8.4
    (pathname t)
    ;; 23.8.5
    ((completion (42)) t)
    ;; not allowed abbreviations
    ;; (member t) ((member-sequence nil) t) ((member-alist nil) t)
    ((subset-completion nil) t)
    ;; (subset t) ((subset-sequence nil) t) ((subset-alist nil) t)
    ;; 23.8.6
    ((sequence t) t) (sequence-enumerated t)
    ;; 23.8.7
    ;;   OR, AND
    ;; 23.8.8
    ;;   ((token-or-type nil t) t) ((null-or-type t) t) ((type-or-string t) t)
    ;; 23.8.9
    (expression t)
    (form expression t)))

;;; The function STUPID-SUBTYPEP is used by translators to quickly determine
;;; whether a particular translator is potentially applicable to a given
;;; presentation (see 23.7.2 FIND-PRESENTATION-TRANSLATORS). Specification
;;; says, that type parameters should not be taken into account. That leads to
;;; a conclusion:
;;;
;;;   (stupid-subtypep a b) ; -> nil
;;;
;;; implies
;;;
;;;   (presentation-subtypep a b) ; -> (nil t)
;;;
;;; reverse implication is not true. For example:
;;;
;;;   (presentation-subtypep '(integer 1 2) '(integer 2 4)) ; -> (nil t)
;;;   (stupid-subtypep       '(integer 1 2) '(integer 2 4)) ; -> t
;;;
;;; McCLIM makes an exception for types OR, AND and SUBSET-COMPLETION and
;;; sometimes accesses parameters. This is because subtypep relation in these
;;; cases may be an exception, because type A may be a subtype of type B despite
;;; not inheriting from it.

(defun expect-t-t (type supertype)
  (multiple-value-bind (yesp surep)
      (presentation-subtypep type supertype)
    (is (and yesp surep)
        "Expected (T T), got (~s ~s) for~%~
         ~2@T~2@T(presentation-subtypep ~s ~s)"
        yesp surep type supertype))
  #+mcclim
  ;; we can do this because *presentation-type-supertypes* doesn't do
  ;; clever things with type parameters
  (is-true (climi::stupid-subtypep type supertype)
           "(~S ~S ~S) did not return a true value"
           'climi::stupid-subtypep type supertype))

(defun expect-nil-t (type supertype)
  (multiple-value-bind (yesp surep)
      (presentation-subtypep type supertype)
    (is (and (null yesp) surep)
        "Expected (NIL T) but got (~s ~s) for~%~
         ~2@T(presentation-subtypep ~s ~s)"
        yesp surep type supertype)))

(defun expect-nil-nil (type supertype)
  (multiple-value-bind (yesp surep)
      (presentation-subtypep type supertype)
    (is (and (null yesp) (null surep))
        "Expected (NIL NIL) but got (~s ~s) for~%~
         ~2@T(presentation-typetypep ~s ~s)"
        yesp surep type supertype))
  ;; stupid-subtypep must be conservative in what it reports as possibly
  ;; acceptable.
  #+mcclim
  (is-true (climi::stupid-subtypep type supertype)
           "(~S ~S ~S) did not return a true value"
           'climi::stupid-subtypep type supertype))

(defun expect-t-nil (type supertype)
  (multiple-value-bind (yesp surep)
      (presentation-subtypep type supertype)
    (is (and yesp (null surep))
        "Expected (T NIL), got (~s ~s)~%for ~s~%and ~s"
        yesp surep type supertype))
  ;; stupid-subtypep must be conservative in what it reports as possibly
  ;; acceptable.
  #+mcclim
  (is-true (climi::stupid-subtypep type supertype)))

(defun constantly-t (object)
  (declare (ignore object))
  t)

(test presentations.type-relations.1
  (loop for (type . supertypes) in *presentation-type-supertypes*
        do (expect-t-t type type)
        do (expect-t-t nil type)
           ;; The following assertion is not true for empty sets and meta
           ;; types, but the test data does not contain such examples. For
           ;; instance:
           ;;
           ;; (presentation-subtypep '(completion nil) nil) -> t t
           ;; (presentation-subtypep '(and (integer 1 2)
           ;;                              (integer 3 4)) nil) -> nil nil
        do (expect-nil-t type nil)
        do (mapcar (lambda (x) (expect-t-t type x)) supertypes)))

(test presentations.type-relations.2
  (loop for (type) in *presentation-type-supertypes*
        do (expect-t-t type `(and ,type))
        do (expect-t-t `(and ,type) type)
        do (expect-t-t `(and ,type) `(and ,type))
        do (expect-t-t type `(or ,type))
        do (expect-t-t `(or ,type) type)
        do (expect-t-t `(or ,type) `(or ,type))
        do (expect-t-t `(or ,type) `(and ,type))
        do (expect-t-t `(and ,type) `(or ,type))))

(test presentations.type-relations.3
  (loop for (type) in *presentation-type-supertypes*
        do (expect-t-t `(and ,type (satisfies constantly-t)) type)
        unless (eq (presentation-type-name type) 'completion)
          ;; This assertion is not true for COMPLETION, because in this case
          ;; we may test for each element.
          do (expect-nil-nil type `(and ,type (satisfies constantly-t)))
        do (expect-t-t `(and ,type (not nil)) type)
        do (expect-nil-nil type `(and ,type (not nil)))))

(test presentations.type-relations.4
  (expect-t-t '(or integer symbol) '(or integer symbol))
  (expect-t-t '(or integer symbol) '(or symbol integer))

  (expect-t-t '(or real complex) 'number)
  (fails (expect-t-t 'number '(or real complex)))
  (expect-nil-nil 'number '(or real complex))
  (expect-nil-nil '(integer 0 1) '(or (integer 0 0) (integer 1 1)))
  (expect-nil-nil 'integer '(or symbol string))
  (expect-nil-nil '(integer 0 1) '(or (integer 0 0) string))
  (expect-nil-t t '(or symbol string))
  (expect-nil-nil 'climi::menu-item '(or command form)))

(test presentations.type-relations.5
  (let ((type (expand-presentation-type-abbreviation '(member "a" 3))))
    (fails (expect-t-t type '(or string integer)))))

;;; COMPLETION
(test presentations.type-relations.6
  (expect-nil-t '(completion (1 2 3)) 'integer)
  (expect-nil-t '(completion (1 2 3)) 'string)
  (expect-nil-t '(completion (1 2 3 "foo")) 'integer)
  (expect-nil-nil '(completion (1 2 3 "foo")) '(or string integer))
  (expect-nil-t '(completion (1 2 3)) '(and number (satisfies integerp)))
  (expect-nil-t '(completion (1 2 3 3.14)) '(and number (satisfies integerp)))
  (expect-nil-nil '(completion (3)) '(and (satisfies integerp)))
  ;; completion vs completion
  (expect-t-t '(completion (3)) '(completion (3 4 5)))
  (expect-nil-t '(completion (3 4)) '(completion (3 5)))
  ;; other presentation vs completion
  (expect-nil-t 'integer '(completion (1 2 3 "foo")))
  (expect-nil-t 'integer '(completion ("foo" "bar"))))

;;; SUBSET-COMPLETION
(test presentations.type-relations.7
  (expect-nil-t '(subset-completion (1 2 3 4)) '(sequence integer))
  (expect-nil-t '(subset-completion (1 2 3 4.3)) '(sequence integer))
  (expect-nil-t '(subset-completion (1 2 "fam")) '(sequence t))
  (expect-nil-t '(subset-completion (1 2)) 'integer)
  ;; subset-completion vs subset-completion
  (expect-t-t '(subset-completion (1 2)) '(subset-completion (1 2 3)))
  (expect-nil-t '(subset-completion (1 2)) '(subset-completion (1))))

(test presentations.type-relations.sequence-enumerated
  ;; vs SEQUENCE-ENUMERATED
  (expect-t-t '(sequence-enumerated) '(sequence-enumerated))
  (expect-t-t '(sequence-enumerated integer integer) '(sequence-enumerated integer real))
  (expect-nil-t '(sequence-enumerated integer real) '(sequence-enumerated integer integer))
  (expect-nil-t '(sequence-enumerated integer) '(sequence-enumerated integer integer))
  (expect-nil-t '(sequence-enumerated integer integer) '(sequence-enumerated integer))
  ;; vs SEQUENCE
  (expect-t-t '(sequence-enumerated) '(sequence integer))
  (expect-t-t '(sequence-enumerated integer integer) '(sequence integer))
  (expect-nil-t '(sequence-enumerated real integer) '(sequence integer))
  (expect-nil-t '(sequence integer) '(sequence-enumerated real integer))
  (expect-nil-t '(sequence integer) '(sequence-enumerated integer integer)))

;;; This is a test for an issue where a parametrized class without
;;; defined PRESENTATION-TYPEP method doesn't error.
(test presentations.typep.1
  (defclass foo () ())
  (define-presentation-type foo (a))
  (is (not (presentation-typep 3 '(foo 3))))
  (signals error (presentation-typep (make-instance 'foo) '(foo 3))))

;;; Presentation type specifiers, names, parameters and options

(defclass class-presentation-type () ())

(define-presentation-type simple-presentation-type ())

(define-presentation-type presentation-type-with-parameters (foo bar))

(define-presentation-type presentation-type-with-options ()
  :options (baz fez))

(test presentations.type-parameters.smoke
  (flet ((expect (expected-parameters type-name)
           (let ((result (presentation-type-parameters type-name)))
             (is (equal expected-parameters result)
                 "~@<Expected ~S to have parameters ~:S, but got ~
                  ~:S.~@:>"
                 type-name expected-parameters result))))
    (expect '()        'class-presentation-type)
    (expect '()        (find-class 'class-presentation-type))
    (expect '()        'simple-presentation-type)
    (expect '(foo bar) 'presentation-type-with-parameters)
    (expect '()        'presentation-type-with-options)))

(test presentations.type-options.smoke
  (flet ((expect (expected-options type-name)
           (let ((result (presentation-type-options type-name)))
             (is (equal expected-options result)
                 "~@<Expected ~S to have options ~:S, but got ~
                  ~:S.~@:>"
                 type-name expected-options result))))
    (expect '()        'class-presentation-type)
    (expect '()        (find-class 'class-presentation-type))
    (expect '()        'simple-presentation-type)
    (expect '()        'presentation-type-with-parameters)
    (expect '(baz fez) 'presentation-type-with-options)))

(test presentations.forward-referenced-class
  (flet ((make-defclass-lambda (name super)
           (compile nil `(lambda ()
                           (defclass ,name (,super) ()))))
         (make-defptype-lambda (name super)
           (compile nil `(lambda ()
                           (define-presentation-type ,name ()
                             :inherit-from ',super)))))
    (flet ((do-test (root-type leaf-type)
             (let ((root (gensym))
                   (leaf (gensym)))
               ;; Undefined types do not have prototypes.
               (signals error (climi::prototype-or-error root))
               (signals error (climi::prototype-or-error leaf))
               ;; We may define a type with a forward-referenced supertype.
               (finishes
                 (funcall (ecase leaf-type
                            (:class (make-defclass-lambda leaf root))
                            (:ptype (make-defptype-lambda leaf root)))))
               ;; However it can't be finalized due to a forward reference.
               (signals error (climi::prototype-or-error leaf))
               ;; Define the forward-referenced super.
               (finishes
                 (funcall (ecase root-type
                            (:class (make-defclass-lambda root t))
                            (:ptype (make-defptype-lambda root t)))))
               (finishes (climi::prototype-or-error root))
               (finishes (climi::prototype-or-error leaf)))))
      (do-test :class :ptype)
      (do-test :ptype :ptype)
      ;; Anything fancy going on here?
      #+ (or) (do-test :class :class)
      ;; Standard classes does not inherit from the presentation-type classes.
      #+ (or) (do-test :ptype :class))))

;;; Descriptions
;;;
;;; The expected texts are those of CLIM 72 on Genera, see
;;; Tests/properties/presentations/genera/7*.expected.

(defun %describe-cases (cases)
  (loop for (type . descriptions) in cases
        do (loop for expected in descriptions
                 for plural-count in '(1 nil t 3)
                 for actual = (describe-presentation-type type nil plural-count)
                 do (is (string= expected actual)
                        "The description of ~S with plural count ~S is ~S, not ~S"
                        type plural-count actual expected))))

(test presentations.describe.plural-count
  (%describe-cases
   '((integer "an integer" "integer" "integers" "three integers")
     (string  "a string"   "string"  "strings"  "three strings")
     (null    "None"       "None"    "None"     "None")
     (((integer 0 255) :description "octet")
      "an octet" "octet" "octets" "three octets")
     (((member :red :green) :description "colour")
      "a colour" "colour" "colours" "three colours")
     (((sequence integer) :description "row")
      "a row" "row" "rows" "three rows"))))

(test presentations.describe.number-ranges
  (%describe-cases
   '(((integer 0 10)
      "an integer between 0 and 10" "integer between 0 and 10"
      "integers between 0 and 10" "three integers between 0 and 10")
     ((integer 5)   "an integer greater than or equal to 5")
     ((integer * 5) "an integer less than or equal to 5")
     ((integer (0) (10))  "an integer between 0 and 10 (exclusive)")
     ((integer (0) 10)    "an integer > 0 and <= 10")
     ((integer 0 (10))    "an integer >= 0 and < 10")
     ((integer (5))       "an integer greater than 5")
     ((integer * (5))     "an integer less than 5")
     (((integer) :base 16) "an integer in base 16")
     (((integer 0 255) :base 16) "an integer between 0 and FF in base 16")
     (real "a real number" "real number" "real numbers" "three real numbers")
     (rational "a rational number")
     (ratio "a ratio")
     ((float 0 1) "a floating-point number between 0 and 1")
     (complex "a complex number")
     ((complex integer)
      "a complex number whose components are integers"
      "complex number whose components are integers"
      "complex numbers whose components are integers"
      "three complex numbers whose components are integers"))))

(define-presentation-type described-row ()
  :inherit-from '(sequence integer) :description "row")
(define-presentation-type described-choice ()
  :inherit-from '(completion (:a :b)) :description "letter")
(define-presentation-type described-code ()
  :inherit-from '(string 3) :description "code")

(test presentations.describe.subtypes
  "A type that inherits a primary method does not use its own description."
  (%describe-cases
   '((described-row    "a row of integers")
     (described-choice "one of A or B")
     (((described-choice) :description "option") "an option")
     (described-code   "a string of length 3")
     ((string 3)       "a string of length 3" "string of length 3"
                       "strings of length 3" "three strings of length 3")
     (t                "an object" "object" "objects" "three objects"))))

(test presentations.describe.choices
  (%describe-cases
   '(((member :red :green :blue)
      "one of Red, Green, or Blue" "one of Red, Green, or Blue"
      "one or more of Red, Green, or Blue" "three of Red, Green, or Blue")
     ((member :red :green)          "one of Red or Green")
     ((member :apple)               "Apple" "Apple" "Apples" "three Apples")
     ((member-sequence (1 2 3))     "one of 1, 2, or 3")
     ((member-alist (("One" 1) ("Two" 2))) "one of One or Two")
     ((completion #(:x :y))         "one of X or Y")
     ((subset :red :green)
      "a subset of Red and Green" "subset of Red and Green"
      "subsets of Red and Green" "three subsets of Red and Green")
     ((subset :red :green :blue)    "a subset of Red, Green, and Blue")
     ((subset-alist (("One" 1) ("Two" 2))) "a subset of One and Two"))))

(test presentations.describe.sequences
  (%describe-cases
   '(((sequence integer)
      "a sequence of integers" "sequence of integers"
      "sequences of integers" "three sequences of integers")
     ((sequence (member :a :b :c)) "a sequence of one or more of A, B, or C")
     ((sequence (sequence string)) "a sequence of sequences of strings")
     ((sequence-enumerated integer string) "an integer and a string")
     ((sequence-enumerated integer string (member :a :b))
      "an integer, a string, and one of A or B")
     ;; Genera prints "2 two integers".
     ((sequence-enumerated integer integer) "two integers"))))

(test presentations.describe.meta-types
  (%describe-cases
   '(((or integer string)
      "an integer or a string" "integer or string"
      "integers or strings" "three integers or three strings")
     ((or integer string symbol) "an integer, a string, or a symbol")
     ((null-or-type integer)
      "None or an integer" "None or integer"
      "Nones or integers" "three Nones or three integers")
     ((type-or-string integer)   "an integer or a string")
     ((token-or-type (("All" :all)) integer) "All or an integer")
     ((and integer (satisfies oddp)) "an integer that satisfies ODDP")
     ((and integer (not (satisfies oddp)))
      "an integer that doesn't satisfy ODDP")
     ((and integer (not (integer 0 5)) (satisfies oddp))
      "an integer that is not an integer between 0 and 5 and that satisfies ODDP"))))

(test presentations.describe.articles-and-plurals
  (loop for (description singular plural)
          in '(("city" "a city" "cities") ("day" "a day" "days")
               ("small box" "a small box" "small boxes") ("ox" "an ox" "oxen")
               ("church" "a church" "churches") ("wife" "a wife" "wives")
               ("woman" "a woman" "women") ("human" "a human" "humans")
               ("child" "a child" "children") ("path" "a path" "paths")
               ("8" "an 8" "8s") ("11th item" "an 11th item" "11th items")
               ("one item" "a one item" "one items")
               ("unicorn" "a unicorn" "unicorns")
               ("uninformed" "an uninformed" "uninformeds")
               ("umbrella" "an umbrella" "umbrellas")
               ("eunuch" "a eunuch" "eunuches") ("xl400" "an xl400" "xl400s")
               ("" "" ""))
        do (flet ((text (plural-count)
                    (with-output-to-string (stream)
                      (default-describe-presentation-type
                       description stream plural-count))))
             (is (string= singular (text 1)))
             (is (string= plural (text t))))))

(define-presentation-type even-default () :inherit-from 'integer)

(define-presentation-type asked-type () :inherit-from 'integer)

(test presentations.type-of
  (loop for (type . objects) in `((symbol :a foo t)
                                  (null nil)
                                  (expression (1 2) (1 . 2) ,(vector 1 2) #*01)
                                  (string "a")
                                  (integer 1) (ratio 1/2) (float 1.0) (complex #c(1 2))
                                  (character #\a) (pathname #p"a"))
        do (dolist (object objects)
             (is (eq type (presentation-type-of object))))))
