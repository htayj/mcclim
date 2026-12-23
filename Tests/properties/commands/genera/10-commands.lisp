(take-results)

(define-command-table fc2-parent)
(define-command-table fc2-table :inherit-from (fc2-parent))
(define-command (com-fc2-base :command-table fc2-parent :name "Parity Base") () nil)
(define-command (com-fc2-show-page :command-table fc2-table :name "Show Page")
    ((number 'integer :prompt "page"))
  number)
(define-command (com-fc2-show-paper :command-table fc2-table :name "Show Paper Size") () nil)
(define-command (com-fc2-copy :command-table fc2-table :name "Duplicate Item")
    ((from 'string :prompt "from") (count 'integer :prompt "count"))
  (list from count))
(define-command (com-fc2-colour :command-table fc2-table :name "Set Colour")
    ((colour '(member :red :green)) &key (loud 'boolean :default nil)
     (very-loud 'boolean :default nil))
  (list colour loud very-loud))
(define-command (com-fc2-set :command-table fc2-table :name "Set") () nil)
(define-command (com-fc2-three :command-table fc2-table :name "Add Three Things") () nil)

(dolist (text '("show page 3" "sh page 3" "show pag 3" "sh pag 3" "sh pap" "sh p 3" "sh p"
                "s p 3" "sh 3" "show 3" "s 3" "d i abc 4" "dup abc 4" "duplicate abc 4"
                "set c red" "set" "se" "se c red" "s c red" "set c r" "set colour g :l yes"
                "set colour green :loud yes" "set colour green :LOUD yes"
                "set colour green :very-l yes" "a t t" "a t" "add three" "add" "ad th th"
                "a h t" "p" "p b" "par" "x p" ""))
  (probe (name-of "parse" text)
    (nth-value 0 (accept-from-string '(command :command-table fc2-table) text)))
  (probe (name-of "name" text)
    (nth-value 0 (accept-from-string '(command-name :command-table fc2-table) text))))

(probe "default.command-name"
  (multiple-value-list
   (accept-from-string '(command-name :command-table fc2-table) "" :default 'com-fc2-set)))
(probe "default.command"
  (multiple-value-list
   (accept-from-string '(command :command-table fc2-table) "" :default '(com-fc2-show-page 3))))
(probe "default.integer"
  (multiple-value-list (accept-from-string 'integer "" :default 9)))
(probe "default.integer-space"
  (multiple-value-list (accept-from-string 'integer " " :default 9)))
(probe "default.integer-type"
  (multiple-value-list (accept-from-string 'real "" :default 9 :default-type 'integer)))
(probe "default.string"
  (multiple-value-list (accept-from-string 'string "" :default "abc")))
(probe "default.nil"
  (multiple-value-list (accept-from-string 'boolean "" :default nil)))
(probe "default.unused"
  (multiple-value-list (accept-from-string 'integer "4" :default 9)))

(probe "unparse.very-loud"
  (present-to-string '(com-fc2-colour :green :very-loud t) '(command :command-table fc2-table)))
(probe "unparse.both"
  (present-to-string '(com-fc2-colour :green :very-loud t :loud nil)
                     '(command :command-table fc2-table)))

(probe "present.object"
  (truth (command-present-in-command-table-p 'com-fc2-set (find-command-table 'fc2-table))))
(probe "present.name"
  (truth (command-present-in-command-table-p 'com-fc2-set 'fc2-table)))
(probe "present.inherited"
  (truth (command-present-in-command-table-p 'com-fc2-base (find-command-table 'fc2-table))))
(probe "accessible.name"
  (truth (command-accessible-in-command-table-p 'com-fc2-set 'fc2-table)))
(probe "accessible.object"
  (truth (command-accessible-in-command-table-p 'com-fc2-set (find-command-table 'fc2-table))))

(take-results)
