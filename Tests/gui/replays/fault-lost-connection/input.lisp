(in-package "GUI-DRIVER")

(defun exercise ()
  (xd "windowkill" *win*)
  (wait-for-log "SECOND PORT WORKS" :timeout 20))
