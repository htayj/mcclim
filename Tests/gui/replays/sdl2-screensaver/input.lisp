(in-package "GUI-DRIVER")

(defun exercise ()
  (settle)
  (enter "Ask")
  (wait-for-log "ALLOWED 1")
  (enter "Leave")
  (wait-for-log "STOPPED"))
