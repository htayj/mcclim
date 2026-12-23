(define-command-table probe-other-table :inherit-from nil)
(define-command (com-probe :command-table probe-table) ((number 'integer)) number)
(define-presentation-to-command-translator probe-command
    (integer com-probe probe-table :gesture :probe-left) (object) (list object))
(define-presentation-translator probe-completion
    (string (member "a" "b") probe-table :gesture :probe-left) (object) object)
(define-presentation-translator probe-to-symbol
    (string symbol probe-table :gesture :probe-left) (object) (intern object))
(defun probe-names (from to)
  (mapcar #'(lambda (translator) (slot-value translator 'clim-internals::name))
          (coerce (find-presentation-translators from to 'probe-table) 'list)))
(defun probe-applies (name object type context)
  (let ((translator (find name (find-presentation-translators type context 'probe-table)
                          :key #'(lambda (translator)
                                   (slot-value translator 'clim-internals::name)))))
    (if translator
        (and (test-presentation-translator
              translator (make-instance 'standard-presentation :object object :type type)
              context nil nil 0 0 :for-menu t)
             t)
        :not-found)))
(probe
 (probe-names 'integer 'command)
 (probe-applies 'probe-command 1 'integer '(command :command-table probe-table))
 (probe-applies 'probe-command 1 'integer '(command :command-table probe-other-table))
 (probe-names 'integer '(or integer string))
 (probe-names 'integer '(or symbol string))
 (probe-names 'integer '(or pathname character))
 (probe-names 'integer '(and integer (satisfies oddp)))
 (probe-applies 'probe-tested 1 'integer '(or symbol pathname))
 (probe-applies 'probe-tested 1 'integer '(or pathname character))
 (probe-applies 'probe-tested 9 'integer '(or symbol pathname))
 (probe-applies 'probe-left 5 'integer '(or (integer 0 2) string))
 (probe-applies 'probe-left 5 'integer '(and integer (satisfies oddp)))
 (probe-applies 'probe-left 4 'integer '(and integer (satisfies oddp)))
 (probe-names (quote string) (quote completion))
 (probe-names 'string (expand-presentation-type-abbreviation '(member "a" "c")))
 (probe-names 'string (expand-presentation-type-abbreviation '(member 1 2)))
 (probe-applies 'probe-completion "a" 'string
                (expand-presentation-type-abbreviation '(member "a" "c")))
 (probe-applies 'probe-completion "b" 'string
                (expand-presentation-type-abbreviation '(member "a" "c")))
 (probe-applies 'probe-to-symbol "b" 'string
                (expand-presentation-type-abbreviation '(member a c))))
