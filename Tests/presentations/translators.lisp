(cl:in-package #:clim-tests)

(def-suite* :mcclim.presentation-translators
  :in :mcclim)

(test presentation-translators.smoke
  (define-command-table pt.smoke-ct)
  (let ((tr (define-presentation-translator pt-smoke-tr
                (integer string pt.smoke-ct)
                (object)
              (format nil "~a" object)))
        (all (find-presentation-translators 'integer 'string 'pt.smoke-ct)))
    (is (member tr all))))

(test presentation-translators.meta
  (define-command-table pt.smoke-ct2)
  (let ((translator (define-presentation-translator pt-smoke-tr2
                ((or real string) string pt.smoke-ct2)
                (object)
              (etypecase object
                (real (format nil "~a" object))
                (string object)))))
    (labels ((find-translators (from to)
               (find-presentation-translators from to 'pt.smoke-ct2))
             (is-applicable (from to)
               (is (member translator (find-translators from to))
                   "~@<Expected ~A to be applicable when translating from ~
                    ~S to ~S~@:>"
                   translator from to)
               ;; Run the same query again, so the cache is used.
               (is (member translator (find-translators from to))
                   "~@<Expected ~A to be applicable when translating WITH ~
                    CACHE from ~S to ~S~@:>"
                   translator from to)))
      (is-applicable 'real                                'string)
      (is-applicable 'string                              'string)
      (is-applicable '(or string real)                    'string)
      (is-applicable '(or string integer)                 'string)
      (is-applicable '(and string (completion ("a" "b"))) 'string)
      (is-applicable '(completion ("a" "b"))              'string)
      (is-applicable '(completion ("dan" 3))              'string)
      (is-applicable 'number                              'string)
      (is-applicable '(or string number)                  'string)
      (is-applicable '(completion ("dan" :foo))           'string)
      ;; Make sure meta type as "to" type do not result in invalid caching.
      (is-applicable 'real                                '(or real string))
      (is-applicable 'real                                '(or real number)))))

(test presentation-translators.integer-contexts
  "An integer translator in plain and compound contexts, as measured on Genera."
  (define-command-table integer-contexts :inherit-from nil)
  (let* ((tested nil)
         (implicit (define-presentation-translator implicit-tester
                       (integer integer integer-contexts) (object) object))
         (definitive (define-presentation-translator definitive-tester
                         (integer integer integer-contexts
                          :tester ((object) (setf tested t)) :tester-definitive t)
                         (object) object))
         (ordinary (define-presentation-translator ordinary-tester
                       (integer integer integer-contexts
                        :tester ((object) (setf tested t)) :tester-definitive nil)
                       (object) object)))
    (loop for (context value expected)
            in '((integer 5 (t t t))
                 (integer 50 (t t t))
                 ((integer 0 9) 5 (t t t))
                 ((integer 0 9) 50 (t t nil))
                 ((or (integer 0 9) string) 5 (nil nil nil))
                 ((or (integer 0 9) string) 50 (nil nil nil))
                 ((and integer (satisfies oddp)) 5 (nil nil nil))
                 ((and integer (satisfies oddp)) 50 (nil nil nil)))
          for presentation = (make-instance 'standard-presentation :object value :type 'integer)
          do (loop for translator in (list implicit definitive ordinary)
                   for result in expected
                   do (setf tested nil)
                      (is (eq result (test-presentation-translator
                                      translator presentation context nil nil 0 0 :for-menu t))
                          "~S on ~S in ~S" translator value context)
                      (unless (eq translator implicit)
                        (is (eq tested (first expected))
                            "Tester of ~S on ~S in ~S" translator value context))))))

(test presentation-translators.default-translator
  (flet ((applicable-p (object type context)
           (let ((type (expand-presentation-type-abbreviation type))
                 (context (expand-presentation-type-abbreviation context)))
             (climi::default-translator-applicable-p object type context))))
    (loop for (object type context)
            in '((3 number (or real complex))
                 (0 (integer 0 1) (or (integer 0 0) (integer 1 1)))
                 (5 (integer 3 6) (or (integer 2 5) string))
                 (5 integer (or integer string))
                 (5 (or integer symbol) (or integer string)))
          do (is-true (applicable-p object type context) "~S ~S" type context))
    (loop for (object type context)
            in '((x climi::menu-item (or command form))
                 (x expression (or command form))
                 (x symbol (or command form))
                 (5 (integer 0 9) (or (integer 0 0) (integer 1 1)))
                 (5 integer (or symbol string))
                 (5 t (or symbol integer))
                 (x (or symbol integer) (or command form))
                 (3 number real))
          do (is-false (applicable-p object type context) "~S ~S" type context))))
