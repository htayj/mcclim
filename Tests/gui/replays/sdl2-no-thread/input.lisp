(in-package "GUI-DRIVER")

(defun exercise ()
  (resize 420 260)
  (wait-for-log "SIZE 420 260")
  (settle)
  (click 210 130)
  (wait-for-log "PORT DESTROYED"))
