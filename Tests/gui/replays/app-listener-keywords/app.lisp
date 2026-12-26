(in-package "CLIM-USER")

(define-command (com-size :name t :command-table clim-listener::lisp-commands)
    ((number 'integer)
     &key (width 'integer :default 5)
          (height 'integer :default 6))
  (gui-log:note "SIZE ~D ~D ~D" number width height))

(clim-listener:run-listener :debugger nil)
