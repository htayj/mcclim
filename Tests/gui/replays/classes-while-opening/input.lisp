(in-package "GUI-DRIVER")

(defun exercise ()
  (click 95 15)
  (wait-for-log "OPENED" :timeout 30)
  (click 25 15)
  (wait-for-log "HOST ENDED"))
