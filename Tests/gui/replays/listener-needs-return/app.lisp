(in-package "CLIM-USER")

(defun note (text)
  (gui-log:note "NOTE ~A" text))

(clim-listener:run-listener :debugger nil)
