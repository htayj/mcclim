(in-package "GUI-DRIVER")

(defun exercise ()
  (wait-for-log "BEFORE: 1 of its own, 0 of others")
  (enter "Use")
  (wait-for-log "OPEN: 2 of its own, 0 of others")
  (enter "Quit")
  (wait-for-log "AFTER: 3 of its own, 0 of others"))
