(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.commands
  :in :mcclim.ledger)

(define-command-table ledger-parent-table)
(define-command-table ledger-table :inherit-from (ledger-parent-table))

(define-command (com-ledger-show :name "Show File" :command-table ledger-table) ())
(define-command (com-ledger-shut :name "Shut Door" :command-table ledger-table) ())
(define-command (com-ledger-copy :name "Copy File" :command-table ledger-parent-table) ())

(define-application-frame ledger-command-frame ()
  ()
  (:command-table (ledger-command-frame :inherit-from (ledger-table)))
  (:pane :application))

(defun complete-command (string action &rest args)
  (multiple-value-list
   (apply #'command-table-complete-input 'ledger-table string action args)))

(test ledger.command-table-complete-input
  "Completion over the command names of a table, including inherited ones."
  (is (equal '("Show File" t com-ledger-show 1 nil) (complete-command "show" :complete)))
  (is (equal '("Show File" t com-ledger-show 1 nil) (complete-command "s f" :complete)))
  (is (equal '("Sh " nil nil 2 nil) (complete-command "sh" :complete)))
  (is (equal '("Copy File" t com-ledger-copy 1 nil) (complete-command "copy file" :complete)))
  (is (equal '("zz" nil nil 0 nil) (complete-command "zz" :complete)))
  (destructuring-bind (string success object matches possibilities)
      (complete-command "s" :possibilities)
    (declare (ignore string))
    (is (null success))
    (is (null object))
    (is (= 2 matches))
    (is (equal '("Show File" "Shut Door")
               (mapcar #'first possibilities)))))

(test ledger.command-table-complete-input.disabled
  "Disabled commands of the given frame are not offered unless asked for."
  (with-ledger-frame (frame 'ledger-command-frame)
    (setf (command-enabled 'com-ledger-show frame) nil)
    (is (equal '("show" nil nil 0 nil) (complete-command "show" :complete :frame frame)))
    (is (equal "Show File" (first (complete-command "show" :complete))))
    (is (equal "Show File" (first (complete-command "show" :complete :frame frame
                                                    :include-disabled-commands t))))))

(define-command-table ledger-default-table)

(define-command (com-ledger-save :name t :menu t :keystroke (#\j :control)
                                 :command-table ledger-default-table)
    ((name 'string :default "first") (count 'integer :default (+ 1 2))
     &key (loud 'boolean :default t))
  (list name count loud))

(define-command (com-ledger-send :name t :menu t :command-table ledger-default-table)
    ((name 'string) (count 'integer :default 3))
  (list name count))

(test ledger.missing-arguments
  "An item of a menu and an accelerator ask for every required argument, also for one that has a
default. A command that is typed takes the defaults."
  (let ((marker *unsupplied-argument-marker*))
    (flet ((item-command (command)
             (climi::extract-menu-item-command
              (find-menu-item (command-name-from-symbol command) 'ledger-default-table) nil)))
      (is (equal `(com-ledger-save ,marker ,marker) (item-command 'com-ledger-save)))
      (is (equal `(com-ledger-send ,marker ,marker) (item-command 'com-ledger-send))))
    (is (equal `(com-ledger-save "other" ,marker)
               (climi::mark-missing-arguments '(com-ledger-save "other"))))
    (is (equal '(com-ledger-save "other" 5 :loud nil)
               (climi::mark-missing-arguments '(com-ledger-save "other" 5 :loud nil))))
    (is (eq 'com-ledger-unknown (climi::mark-missing-arguments 'com-ledger-unknown)))
    (with-ledger-frame (frame 'ledger-command-frame)
      (setf (frame-command-table frame) (find-command-table 'ledger-default-table))
      (is (equal `(com-ledger-save ,marker ,marker)
                 (lookup-keystroke-command-item '(#\j :control) 'ledger-default-table
                                                :test #'equal)))
      (is (equal '(com-ledger-save "first" 3)
                 (accept-from-string '(command :command-table ledger-default-table)
                                     "Ledger Save"))))))

(test ledger.missing-arguments.without-a-command-line
  "Where the user can only click on objects, an argument with a default is not asked for."
  (is (equal '(com-ledger-send "given" 3)
             (menu-read-remaining-arguments-for-partial-command
              'ledger-default-table nil
              `(com-ledger-send "given" ,*unsupplied-argument-marker*) 2)))
  (is (equal '(com-ledger-save "first" 3)
             (subseq (menu-read-remaining-arguments-for-partial-command
                      'ledger-default-table nil
                      (climi::mark-missing-arguments 'com-ledger-save) 1)
                     0 3))))
