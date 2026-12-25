(in-package "GUI-DRIVER")

(defun exercise ()
  (xd "type" "Lea")
  (settle)
  (xd "windowkill" *win*)
  (wait-for-log "SECOND PORT WORKS" :timeout 20))
