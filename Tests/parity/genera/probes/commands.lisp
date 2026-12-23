(take-results)

(define-command-table parity-base)
(define-command-table parity-table :inherit-from (parity-base))

(define-command (com-parity-base :command-table parity-base :name t) () nil)
(define-command (com-show-page :command-table parity-table :name t)
    ((number 'integer :prompt "page"))
  number)
(define-command (com-copy-item :command-table parity-table :name "Duplicate Item")
    ((from 'string :prompt "from") (count 'integer :prompt "count"))
  (list from count))
(define-command (com-set-colour :command-table parity-table :name t)
    ((colour '(member :red :green)) &key (loud 'boolean :default nil))
  (list colour loud))
(define-command (com-unnamed :command-table parity-table) () nil)

(dolist (case '((:base com-parity-base) (:show com-show-page) (:copy com-copy-item)
                (:unnamed com-unnamed) (:unknown com-no-such-command)))
  (probe (name-of "command.name" (first case))
    (command-line-name-for-command (second case) 'parity-table :errorp nil))
  (probe (name-of "command.accessible" (first case))
    (truth (command-accessible-in-command-table-p (second case) 'parity-table)))
  (probe (name-of "command.present" (first case))
    (truth (command-present-in-command-table-p (second case) 'parity-table))))

(probe "command.name.create"
  (command-line-name-for-command 'com-unnamed 'parity-table :errorp :create))
(probe "command.name.error"
  (command-line-name-for-command 'com-unnamed 'parity-table :errorp t))

(dolist (case '((:exact "Show Page") (:lower "show page") (:prefix "Show")
                (:renamed "Duplicate Item") (:inherited "Parity Base") (:unknown "Nothing")))
  (probe (name-of "command.find" (first case))
    (nth-value 0 (find-command-from-command-line-name (second case) 'parity-table :errorp nil))))

(dolist (case '((:plain "Show Page 3") (:lower "show page 3") (:abbreviated "sh p 3")
                (:inherited "Parity Base") (:two "Duplicate Item abc 4")
                (:quoted "Duplicate Item \"a b\" 4")
                (:member "Set Colour Red") (:keyword "Set Colour Red :Loud Yes")
                (:missing "Show Page") (:wrong-type "Show Page x") (:unknown "Nothing")))
  (probe (name-of "command.parse" (first case))
    (nth-value 0 (accept-from-string '(command :command-table parity-table) (second case)))))

(dolist (case '((:show (com-show-page 3)) (:copy (com-copy-item "abc" 4))
                (:copy-spaces (com-copy-item "a b" 4)) (:colour (com-set-colour :red))
                (:keyword (com-set-colour :green :loud t)) (:base (com-parity-base))
                (:partial (com-show-page))))
  (probe (name-of "command.unparse" (first case))
    (present-to-string (second case) '(command :command-table parity-table)))
  (probe (name-of "command.unparse-acceptably" (first case))
    (present-to-string (second case) '(command :command-table parity-table) :acceptably t)))

(dolist (case '((:show com-show-page) (:copy com-copy-item)))
  (probe (name-of "command-name.present" (first case))
    (present-to-string (second case) '(command-name :command-table parity-table))))
(dolist (case '((:exact "Show Page") (:prefix "Dup") (:unknown "Nothing")))
  (probe (name-of "command-name.accept" (first case))
    (nth-value 0 (accept-from-string '(command-name :command-table parity-table)
                                     (second case)))))

(probe "command.partial-p"
  (list (truth (partial-command-p (list 'com-show-page *unsupplied-argument-marker*)))
        (truth (partial-command-p (list 'com-show-page 3)))))
(probe "command.table.inherit"
  (mapcar #'command-table-name
          (mapcar #'find-command-table
                  (command-table-inherit-from (find-command-table 'parity-table)))))
(probe "command.table.duplicate"
  (add-command-to-command-table 'com-show-page 'parity-table))
(probe "command.table.duplicate-no-error"
  (progn (add-command-to-command-table 'com-show-page 'parity-table :name t :errorp nil) t))
(probe "command.table.remove-missing"
  (remove-command-from-command-table 'com-no-such-command 'parity-table))
(probe "command.table.not-found"
  (truth (find-command-table 'no-such-table :errorp nil)))

(take-results)
