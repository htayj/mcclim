(in-package "GUI-DRIVER")

(defun exercise ()
  (settle)
  (enter "Point")
  (wait-for-log "POINTED 301 202")
  (enter "Leave")
  (wait-for-log "STOPPED"))
