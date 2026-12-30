(in-package "GUI-DRIVER")

(defun exercise ()
  (enter "Use")
  (wait-for-log "LOOP :GONE")
  (wait-for-log "OTHER PROCESS :GONE")
  (enter "Quit")
  (wait-for-log "STOPPED"))
