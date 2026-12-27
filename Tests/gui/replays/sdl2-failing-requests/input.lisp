(in-package "GUI-DRIVER")

(defun exercise ()
  (enter "Fail")
  (wait-for-log "LOOP LIVES")
  (enter "Quit")
  (wait-for-log "STOPPED"))
