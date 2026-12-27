(in-package #:gui-driver)

(defun exercise ()
  (click 100 40)
  (wait-for-log "DONE"))
