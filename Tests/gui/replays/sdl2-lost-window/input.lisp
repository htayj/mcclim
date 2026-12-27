(in-package "GUI-DRIVER")

(defun exercise ()
  (enter "Use")
  (wait-for-log "LOOP (NIL NIL NIL)")
  (wait-for-log "OTHER PROCESS (NIL NIL NIL)")
  (enter "Quit")
  (wait-for-log "STOPPED"))
