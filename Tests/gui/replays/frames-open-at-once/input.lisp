(in-package "GUI-DRIVER")

(defun exercise ()
  (away)
  (snap "menu")
  (click 95 15)
  (wait-for-log "ROUNDS DONE" :timeout 30)
  (click 25 15)
  (wait-for-log "HOST ENDED"))
