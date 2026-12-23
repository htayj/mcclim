(take-results)

(define-command-table fc2-keys)
(define-command (com-fc2-keys :command-table fc2-keys :name "Do Keys")
    (&key (loud 'boolean :default nil) (very-loud 'boolean :default nil)
          (count 'integer :default 0) (count-max 'integer :default 0))
  (list loud very-loud count count-max))
(define-command (com-fc2-set-one :command-table fc2-keys :name "Set")
    ((text 'string)) text)
(define-command (com-fc2-set-two :command-table fc2-keys :name "Set Colour") () nil)
(define-command (com-fc2-dash :command-table fc2-keys :name "Fast-Forward Tape") () nil)

(dolist (text '("do keys :very loud yes" "do keys :very-loud yes" "do keys :Very-Loud yes"
                "do keys :v yes" "do keys :v l yes" "do keys :very yes" "do keys very-loud yes"
                "do keys loud yes" "do keys :count 3" "do keys :count max 3"
                "do keys :count-max 3" "do keys :c 3" "do keys :c m 3"
                "do keys :count 3 :very loud yes" "do keys :absent 3" "do keys :loud"
                "do keys :loud yes :loud no"
                "set abc" "set c" "set colour" "set colour x" "set co x"
                "fast-forward tape" "fast forward tape" "f t" "f f t" "f-f t"
                " set colour" "set " "set  colour" "do keys "))
  (probe (name-of "parse" text)
    (nth-value 0 (accept-from-string '(command :command-table fc2-keys) text))))

(dolist (command '((com-fc2-keys :very-loud t) (com-fc2-keys :count-max 3 :count 4)))
  (let ((text nil))
    (probe (name-of "unparse" (rest command))
      (setq text (present-to-string command '(command :command-table fc2-keys)
                                    :acceptably t)))
    (probe (name-of "round-trip" (rest command))
      (nth-value 0 (accept-from-string '(command :command-table fc2-keys)
                                       (present-to-string
                                        command '(command :command-table fc2-keys)
                                        :acceptably t))))))

(probe "default.command-supplied"
  (nth-value 0 (accept-from-string '(command :command-table fc2-keys) "set abc"
                                   :default '(com-fc2-set-two))))
(probe "default.command-blank"
  (multiple-value-list (accept-from-string '(command :command-table fc2-keys) " "
                                           :default '(com-fc2-set-two))))

(take-results)
