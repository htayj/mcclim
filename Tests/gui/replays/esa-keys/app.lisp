(in-package "ESA")

(macrolet ((define-noting-commands (&rest names-and-gestures)
             `(progn
                ,@(loop for (name . gestures) in names-and-gestures
                        collect `(define-command (,name :command-table global-example-table) ()
                                   (gui-log:note "COMMAND ~A." ',name))
                        collect `(set-key ',name 'global-example-table ',gestures)))))
  (define-noting-commands
    (com-note-control (#\t :control))
    (com-note-meta (#\t :meta))
    (com-note-both (#\t :control :meta))
    (com-note-two-keys (#\x :control) (#\t))
    (com-note-plain (#\t))))

(define-command (com-note-answer :command-table global-example-table)
    ((text 'string :prompt "Text"))
  (gui-log:note "COMMAND COM-NOTE-ANSWER ~A." text))
(set-key `(com-note-answer ,*unsupplied-argument-marker*) 'global-example-table
         '((#\x :control) (#\a)))

(example)
