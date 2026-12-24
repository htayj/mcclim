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
