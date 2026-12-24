;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 2021 Jan Moringen <jmoringe@techfak.uni-bielefeld.de>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Unit tests for the standard presentations types.

(cl:in-package #:clim-tests)

(def-suite* :mcclim.presentations.standard-presentations
  :in :mcclim.presentations)

(defun make-presentation-type (presentation-type-name parameters)
  (if (typep parameters '(cons list t))
      (apply #'make-presentation-type-specifier
             `(,presentation-type-name ,@(first parameters))
             (rest parameters))
      (make-presentation-type-specifier
       `(,presentation-type-name ,@parameters))))

(defun %typep-cases (presentation-type-name cases)
  (map nil (lambda (case)
             (destructuring-bind (parameters object expected) case
               (let* ((presentation-type (make-presentation-type
                                          presentation-type-name parameters))
                      (result            (presentation-typep
                                          object presentation-type)))
                 (is (eql expected result)
                     "For presentation type ~S and value ~S, expected ~
                      ~S but got ~S"
                     presentation-type object expected result))))
       cases))

(defmacro typep-cases ((presentation-type-name) &body clauses)
  `(%typep-cases ',presentation-type-name (list ,@clauses)))

(defun %present-cases (presentation-type-name cases)
  (map nil (lambda (case)
             (destructuring-bind (parameters object expected-string) case
               (let* ((presentation-type (make-presentation-type
                                          presentation-type-name parameters))
                      (string            (present-to-string object presentation-type
                                                            :acceptably t)))
                 (is (string= expected-string string)
                     "For presentation type ~S and object ~S, expected ~
                      string ~S but got ~S"
                     presentation-type object expected-string string))))
       cases))

(defmacro present-cases ((presentation-type-name) &body clauses)
  `(%present-cases ',presentation-type-name (list ,@clauses)))

(defun %accept-cases (presentation-type-name cases)
  (map nil (lambda (case)
             (destructuring-bind
                 (parameters input expected-value
                  &optional (expected-position (length input))
                            (expected-type     (make-presentation-type
                                                presentation-type-name parameters)))
                 case
               (let ((presentation-type (make-presentation-type
                                         presentation-type-name parameters)))
                 (flet ((do-it ()
                          (accept-from-string presentation-type input)))
                   (case expected-value
                     (parse-error
                      (signals parse-error (do-it)))
                     (t
                      (multiple-value-bind (value type position) (do-it)
                        (is (equalp expected-value value)
                            "For presentation type ~S and input ~S, ~
                             expected value ~S but got ~S"
                            presentation-type input expected-value value)
                        (is (equalp expected-type type)
                            "For presentation type ~S and input ~S, ~
                             expected type ~S but got ~S"
                            presentation-type input expected-type type)
                        ;; The input may and at the expected-position or we
                        ;; might have also consumed the activation gesture.
                        (is (or (eql expected-position position)
                                (eql (1+ expected-position) position))
                            "For presentation type ~S and input ~S, ~
                             expected final position ~D but got ~D"
                            presentation-type input expected-position position))))))))
       cases))

(defmacro accept-cases ((presentation-type-name) &body clauses)
  `(%accept-cases ',presentation-type-name (list ,@clauses)))

(defmacro define-presentation-type-tests
    ((presentation-type-name) &key typep present accept)
  (flet ((test-name (method)
           (alexandria:symbolicate
            '#:standard-presentations. presentation-type-name '#:. method))
         (test-documentation (method)
           (format nil "Smoke test for the `~(~A~)' method for type ~
                        `~(~A~)'."
                   method presentation-type-name)))
    `(progn
       ,@(when typep
           `((test ,(test-name 'typep)
               ,(test-documentation 'typep)
               (typep-cases (,presentation-type-name)
                 ,@typep))))
       ,@(when present
           `((test ,(test-name 'present)
               ,(test-documentation 'present)
               (let ((*read-default-float-format* 'single-float))
                 (present-cases (,presentation-type-name)
                   ,@present)))))
       ,@(when accept
           `((test ,(test-name 'accept)
               ,(test-documentation 'accept)
               (accept-cases (,presentation-type-name)
                 ,@accept)))))))

(define-presentation-type-tests (null)
  :typep
  ('(() 1 nil))
  :present
  ('(() nil "None"))
  :accept
  (;; Invalid
   '(() ""     parse-error)
   '(() "1"    parse-error)
   ;; Valid
   '(() "None" nil)))

(define-presentation-type-tests (boolean)
  :typep
  ('(() 1   nil)
   '(() nil t)
   '(() t   t))
  :present
  ('(() nil "No")
   '(() t   "Yes"))
  :accept
  (;; Invalid
   '(() "foo" parse-error)
   ;; Valid
   '(() "yes" t)
   '(() "Yes" t)
   '(() "no"  nil)
   '(() "No"  nil)))

(define-presentation-type-tests (symbol)
  :typep
  ('(() 1    nil)
   '(() nil  t)
   '(() :foo t))
  :present
  ('(() :foo ":FOO")
   '(() mod  "MOD"))
  :accept
  (;; Invalid
   '(() "5"    parse-error)
   ;; Valid
   '(() ":foo" :foo)
   '(() ":FOO" :foo)
   '(() "mod"  mod)
   '(() "MOD"  mod)))

(define-presentation-type-tests (keyword)
  :typep
  ('(() 1    nil)
   '(() nil  nil)
   '(() :foo t))
  :present
  ('(() :foo   "FOO")
   '(() :|a b| "|a b|"))
  :accept
  (;; Invalid
   '(() "12"           parse-error)
   '(() "clim:present" parse-error)
   ;; Valid
   '(() "foo"         :foo)
   '(() "Foo"         :foo)
   '(() "|foo|"       :|foo|)
   '(() "nil"         :nil)
   '(() "keyword:foo" :foo)
   '(() ":foo" :foo)
   '(() ":FOO" :foo)))

;;; Numeric types

(defun gen-bound ()
  (let ((integer (gen-integer :min -10 :max 10)))
    (lambda ()
      (case (random 5)
        ((0)   '*)
        ((1 2) (funcall integer))
        ((3 4) (list (funcall integer)))))))

(test number-subtypep.random
  "Random test for `number-subtypep'."

  (flet ((do-subtype (integerp)
           (for-all ((low1     (gen-bound))
                     (high1    (gen-bound))
                     (low2     (gen-bound))
                     (high2    (gen-bound)))
             (labels ((bound-number (bound)
                        (cond ((numberp bound)
                               bound)
                              ((consp bound)
                               (first bound))))
                      (fixup-high (low high)
                        (let ((low-number  (bound-number low))
                              (high-number (bound-number high))
                              (required    (+ (if (consp low)  1 0)
                                              (if (consp high) 1 0))))
                          (cond ((or (not low-number) (not high-number))
                                 high)
                                ((> (- high-number low-number) required)
                                 high)
                                ((consp high)
                                 (list (+ low-number required)))
                                (t
                                 (+ low-number required))))))
               (let* ((high1    (fixup-high low1 high1))
                      (high2    (fixup-high low2 high2))
                      (subtype  (if integerp 'integer 'real))
                      (expected (subtypep `(,subtype ,low1 ,high1)
                                          `(,subtype ,low2 ,high2)))
                      (actual   (climi::number-subtypep low1 high1 low2 high2 integerp)))
                 (is (eql expected actual)
                     "(~(~A~) ~A ~A) (~(~A~) ~A ~A) -> ~A but expected ~A~%"
                     subtype low1 high1 subtype low2 high2
                     actual expected))))))
    (do-subtype nil)
    (do-subtype t)))

(define-presentation-type-tests (number)
  :typep
  ('(() nil     nil)
   '(() 1       t)
   '(() 1/2     t)
   '(() 1.3     t)
   '(() #C(1 2) t))
  :present
  ('(() 1       "1")
   '(() 1/2     "1/2")
   '(() 1.5f0   "1.5")
   '(() #C(1 2) "#C(1 2)"))
  :accept
  (;; Invalid
   '(() ""        parse-error)
   '(() ":foo"    parse-error)
   ;; Valid
   '(() "1"       1)
   '(() "1/2"     1/2)
   '(() "1.5f0"   1.5f0)
   '(() "#C(1 2)" #C(1 2))))

(define-presentation-type-tests (complex)
  :typep
  ('(()        nil         nil)
   '(()        1           nil)
   '((integer) #C(1/2 2/3) nil)
   '(()        #C(1/2 2/3) t)
   '((integer) #C(1 2)     t))
  :present
  ('(() 1       "1 0")
   '(() #C(1 2) "1 2"))
  :accept
  (;; Invalid
   '(()        ":foo"      parse-error)
   '((integer) "1.2f0 .5"  parse-error)
   ;; Valid
   '(()        "1 0"       1)
   '(()        "1 2"       #C(1 2))
   '((integer) "1 0"       1)
   '((integer) "1 2"       #C(1 2))
   '((real)    "1/2 0.5f0" #C(.5f0 .5f0))
   '((real)    "1/2 3/4"   #C(1/2 3/4))))

(define-presentation-type-tests (real)
  :typep
  ('(() nil     nil)
   '(() 1       t)
   '(() 1/2     t)
   '(() 1.3     t)
   '(() #C(1 2) nil))
  :present
  ('(()                     15 "15")
   '((() :base 16)          15 "F")
   '((() :base 16 :radix t) 15 "#xF"))
  :accept
  (;; Invalid
   '(()            "f"   parse-error)
   ;; Valid
   '(()            "15"  15)
   '(()            "#xf" 15)
   '((() :base 16) "f"   15)
   '(()            "1/2" 1/2)))

(define-presentation-type-tests (integer)
  :typep
  ('(() nil     nil)
   '(() 1       t)
   '(() 1/2     nil)
   '(() 1.3     nil)
   '(() #C(1 2) nil))
  :present
  ('(()                     15 "15")
   '((() :base 16)          15 "F")
   '((() :base 16 :radix t) 15 "#xF"))
  :accept
  (;; Invalid
   '(()            "1/2" parse-error)
   '(()            "f"   parse-error)
   ;; Valid
   '(()            "15"  15)
   '(()            "#xf" 15)
   '((() :base 16) "f"   15)))

(define-presentation-type-tests (float)
  :typep
  ('(() 1   nil)
   '(() 1.0 t))
  :accept
  (;; Invalid
   '(()      "foo"      parse-error)
   '(()      "1e999999" parse-error)
   '((0 1)   "2"        parse-error)
   ;; Valid
   '(()      "2"        2.0f0)
   '(()      "-3"       -3.0f0)
   '(()      "1/2"      0.5f0)
   '(()      " 2 "      2.0f0)
   '((0 1)   "1"        1.0f0)
   '((1/2 *) "1/2"      0.5f0)))

(define-presentation-type-tests (character)
  :typep
  ('(() nil nil)
   '(() 1   nil)
   '(() #\a t))
  :present
  ('(() #\a "a"))
  :accept
  (;; Invalid
   '(() ""   parse-error)
   ;; Valid
   '(() "a"  #\a)
   '(() " "  #\Space)
   '(() "\"" #\")
   '(() "ab" #\a 1)))

(define-presentation-type-tests (string)
  :typep
  ('(() nil nil)
   '(() ""  t))
  :present
  ('(()  ""    "\"\"")
   '(()  "foo" "\"foo\"")
   '((3) "foo" "\"foo\""))
  :accept
  (;; Invalid
   '((5) "foo" parse-error)
   ;; Valid
   '(()  "foo" "foo")))

(define-presentation-type-tests (pathname)
  :typep
  ('(() nil     nil)
   '(() ""      nil)
   '(() #P"foo" t))
  :present
  ('(() "foo"    "foo")
   '(() #P"foo"  "foo")
   '(() "foo/"   "foo/")
   '(() #P"foo/" "foo/"))
  :accept
  (#+ (or);; This was labeled "Invalid", but "" is a valid namestring.
   '(() "" parse-error)
   #+ (or) ;; This was labeled "Valid", but why would it parse to string?
   '(() "does-not-exist" "does-not-exist" 15 string) ;parses to a pathname
   (let* ((pathname   #.(or *compile-file-pathname*
                            *load-pathname*))
          (namestring (namestring pathname)))
     `(() ,namestring ,pathname))))

(define-presentation-type-tests (completion)
  :typep
  ('((((1 2 3)))                   :foo nil)
   '((((1 2 3)))                   4    nil)
   '((((1 2 3)))                   1    t)
   '((((-1 -2 -3) :value-key abs)) 1 t  ))
  :present
  ('((((1 2 3)))                               1    "1")
   '((((1 2 3)))                               2    "2")
   '((((:foo :bar)))                           :foo "Foo")
   '((((:foo :bar)) :name-key string-downcase) :foo "foo"))
  :accept
  (;; Invalid
   '((((1 2 3)))                                            "4"   parse-error)
   ;; Valid
   '((((1 2 3)))                                            "1"   1)
   '((((1 2 3)))                                            "2"   2)
   '((((-1 -2 -3) :value-key abs))                          "-2"  2)
   '((((("a" . 1) ("b" . 2)) :value-key cdr) :name-key car) "a"   1)
   '((((:foo :bar)))                                        "Foo" :foo)
   '((((:foo :bar)))                                        "foo" :foo)))

(define-presentation-type-tests (subset-completion)
  :typep
  ('((((1 2 3)))                                            1     nil)
   '((((1 2 3)))                                            4     nil)
   '((((1 2 3)))                                            ()    t)
   '((((1 2 3)))                                            (1 2) t)
   '((((-1 -2 -3) :value-key abs))                          (4)   nil)
   '((((-1 -2 -3) :value-key abs))                          (1)   t)
   '((((("a" . 1) ("b" . 2)) :value-key cdr) :name-key car) (3)   nil)
   '((((("a" . 1) ("b" . 2)) :value-key cdr) :name-key car) (1)   t))
  :present
  ('((((1 2 3)))                               ()     "")
   '((((1 2 3)))                               (1 3)  "1, 3")
   '((((:foo :bar)))                           (:foo) "Foo")
   '((((:foo :bar)) :name-key string-downcase) (:foo) "foo")
   '((((-1 -2) :value-key abs))                (1 2)  "-1, -2")
   '((((("a" . 1) ("b" . 2)) :value-key cdr) :name-key car) (1 2) "a, b"))
  #+not-implemented :accept
  #+not-implemented (;; Invalid
                     '((((1 2 3)))                                            "4"   parse-error)
                     ;; Valid
                     '((((1 2 3)))                                            "1"   (1))
                     '((((1 2 3)))                                            "1,3" (1 3))
                     '((((-1 -2 -3) :value-key abs))                          "-2"  (2))
                     '((((("a" . 1) ("b" . 2)) :value-key cdr) :name-key car) "a"   (1))
                     '((((:foo :bar)))                                        "Foo" (:foo))
                     '((((:foo :bar)))                                        "foo" (:foo))))

(define-presentation-type-tests (sequence)
  :typep
  ('((number) 1     nil)
   '((number) (:a)  nil)
   '((number) ()    t)
   '((number) (1)   t)
   '((number) (1 2) t))
  :present
  ('((number)  ()       "")
   '((number)  #()      "")
   '((number)  (1)      "1")
   '((number)  #(1)     "1")
   '((boolean) (nil t)  "No, Yes")
   '((boolean) #(nil t) "No, Yes"))
  :accept
  (;; Invalid
   '((boolean)        "1"       parse-error)
   '((number)         "Yes"     parse-error)
   '((number)         "1,Yes"   parse-error)
   '((number)         "1 2"     parse-error)
   ;; Valid
   '((number)         "1"       (1))
   '((number)         "1,2"     (1 2))
   '((((number)) :separator #\Space) "1 2" (1 2))
   '((((number)) :separator #\|)     "1|2" (1 2))
   '((((string)) :separator #\;)     "a; b" ("a" "b"))
   '((((string)) :echo-space nil)    "a, b" ("a" " b"))
   '((string)         "a, b"    ("a" "b"))
   '((string)         "a,b"     ("a" "b"))
   '((string)         "a,  b"   ("a" " b"))
   '((t)              "1, :foo" (1 :foo))))

(define-presentation-type-tests (sequence-enumerated)
  :typep
  ('(()              1      nil)
   '((number)        (:a)   nil)
   '((number number) (1)    nil)
   '((number)        (1 2)  nil)
   '(()              ()     t)
   '((number)        (1)    t)
   '((number symbol) (1 :a) t))
  :present
  ('(()               ()     "")
   '(()               #()    "")
   '((number)         (1)    "1")
   '((number)         #(1)   "1")
   '((number boolean) (1 t)  "1, Yes")
   '((number boolean) #(1 t) "1, Yes")
   '((number number)  (1 2)  "1, 2")
   '((number number)  #(1 2) "1, 2"))
  :accept
  (;; Invalid
   '((boolean)        "1"     parse-error)
   '((number number)  "1"     parse-error)
   '((number)         "1, 2"  (1)         2)
   ;; Valid
   '((number)         "1"     (1))
   '((number boolean) "1,yes" (1 t))
   '((number number)  "1, 2"  (1 2))
   '((number string)  "1, b"  (1 "b"))))

(test standard-presentations.separators
  "The elements are separated alike whether or not the text is acceptable."
  (loop for (type object expected)
          in '(((sequence integer) (1 2 3) "1, 2, 3")
               (((sequence integer) :separator #\;) (1 2 3) "1; 2; 3")
               (((sequence integer) :separator #\Space) (1 2 3) "1 2 3")
               (((sequence integer) :echo-space nil) (1 2 3) "1,2,3")
               ((sequence-enumerated integer ratio) (1 2/3) "1, 2/3")
               (((sequence-enumerated integer ratio) :separator #\;) (1 2/3) "1; 2/3")
               ((subset :red :green :blue) (:red :blue) "Red, Blue")
               (((subset-completion (:red :green)) :echo-space nil)
                (:red :green) "Red,Green"))
        do (dolist (acceptably '(nil t))
             (is (string= expected
                          (present-to-string object type :acceptably acceptably))))))

(define-presentation-type-tests (or)
  :typep
  ('(()              :foo nil)
   '((number)        :foo nil)
   '((number symbol) ""   nil)
   '((number)        1    t)
   '((number symbol) 1    t)
   '((number symbol) :foo t))
  :present
  ('((number)          1    "1")
   '((number integer)  1    "1")
   '((boolean symbol)  t    "Yes")
   '((boolean symbol)  :foo ":FOO")
   '((symbol boolean)  t    "T")
   '((symbol boolean)  :foo ":FOO"))
  :accept
  (;; Invalid
   '(()               "1"     parse-error)
   '((number)         "T"     parse-error)
   ;; Valid
   '((number)         "1"     1      1 number)
   '((integer number) "1"     1      1 integer)
   '((integer number) "1.2f0" 1.2f0  5 number)
   '((boolean symbol) "Yes"   t      3 boolean)
   '((boolean symbol) ":FOO"  :foo   4 symbol)
   '((symbol boolean) "Yes"   yes    3 symbol)
   '((symbol boolean) ":FOO"  :foo   4 symbol)))

(define-presentation-type-tests (and)
  :typep
  ('((number)        :foo nil)
   '((number real)   ""   nil)
   '(()              :foo t)
   '((number)        1    t)
   '((number real)   1    t)
   '((number real)   1.0  t)
   '((integer (not (satisfies oddp)))       1 nil)
   '((integer (not (satisfies oddp)))       2 t)
   '((integer (not (not (satisfies oddp)))) 1 t))
  :present
  ('((number)          1 "1")
   '((number integer)  1 "1")
   '((boolean symbol)  t "Yes")
   '((symbol boolean)  t "T"))
  :accept
  (;; Invalid
   '(()               "1"     parse-error)
   '((number)         "T"     parse-error)
   '((number integer) "1.2"   parse-error)
   ;; Valid
   '((number)         "1"    1 1 number)
   '((number integer) "1"    1 1 number)
   '((boolean symbol) "Yes"  t 3 boolean)
   '((symbol boolean) "T"    t 1 symbol)
   '((((integer 0 9) (satisfies evenp)))       "4" 4 1 (integer 0 9))
   '((((or integer string) (satisfies atom))) "4" 4 1 integer)))

(test standard-presentations.null-or-type
  (is (string= "None" (present-to-string nil '(null-or-type integer))))
  (is (eql 6 (accept-from-string '(null-or-type integer) "6")))
  (multiple-value-bind (object type)
      (accept-from-string '(null-or-type integer) "none")
    (is (null object))
    (is (eq 'completion (presentation-type-name type)))))

(test standard-presentations.accept-empty-string
  (loop for (type default)
          in '((integer 5) (integer nil) (symbol foo) (keyword :zip) (null 5)
               (boolean nil) ((member :red) :red) ((member :red :green) :green)
               ((member "" "a") "a") ((null-or-type integer) 5)
               ((null-or-type integer) nil) ((subset :red :green) (:red))
               ((sequence integer) (1 2)) ((sequence integer) nil)
               ((sequence-enumerated integer string) (1 "a"))
               ((and integer (satisfies evenp)) 4) (expression foo))
        do (is (equal (list default (expand-presentation-type-abbreviation type) 0)
                      (multiple-value-list
                       (accept-from-string type "" :default default)))
               "~S does not return the default ~S" type default)
           (signals parse-error (accept-from-string type ""))))
