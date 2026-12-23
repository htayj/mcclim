(take-results)

(dolist (case '(((or number) "1") ((or integer number) "1") ((or integer number) "1.2f0")
                ((or boolean symbol) "Yes") ((or boolean symbol) ":FOO")
                ((or symbol boolean) "Yes") ((or symbol boolean) ":FOO")))
  (probe (format nil "~S ~S" (first case) (second case))
    (accept-from-string (first case) (second case))))

(dolist (case '((integer (or symbol string)) ((integer 0 1) (or (integer 0 0) string))
                (t (or symbol string)) (menu-item (or command form))
                ((completion (1 2 3 "foo")) (or string integer))))
  (probe (format nil "~S ~S" (first case) (second case))
    (multiple-value-bind (yes sure) (presentation-subtypep (first case) (second case))
      (list (truth yes) (truth sure)))))

(take-results)
