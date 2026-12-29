(take-results)

(define-command-table fc2-blanks)
(define-command (com-fc2-wine :command-table fc2-blanks :name "Wine")
    ((item '(member-alist (("red" . :red) ("red wine" . :red-wine) ("water" . :water))))
     (count 'integer))
  (list item count))
(define-command (com-fc2-only :command-table fc2-blanks :name "Only")
    ((item '(member-alist (("red wine" . :red-wine) ("water" . :water)))) (count 'integer))
  (list item count))

(dolist (text '("red wine 3" "red 3" "red w 3" "red wine" "red" "red w" "r w 3" "red  wine 3"
                "red x 3" "wat 3"))
  (dolist (choices '((("red" . :red) ("red wine" . :red-wine) ("water" . :water))
                     (("red wine" . :red-wine) ("water" . :water))
                     (("red wine" . :red-wine) ("red water" . :red-water))))
    (probe (name-of "accept" (list text (mapcar #'first choices)))
      (multiple-value-bind (object returned-type position)
          (accept-from-string `(member-alist ,choices) text :delimiter-gestures '(#\Space))
        (declare (ignore returned-type))
        (list object position)))))

(dolist (text '("wine red wine 3" "wine red 3" "wine red w 3" "wine wat 3"
                "only red wine 3" "only red 3" "only red w 3"))
  (probe (name-of "parse" text)
    (rest (nth-value 0 (accept-from-string '(command :command-table fc2-blanks) text)))))

(take-results)
