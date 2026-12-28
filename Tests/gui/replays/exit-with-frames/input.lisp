(in-package #:gui-driver)

(defun exercise ()
  (wait-for-log "DONE" :timeout 100)
  (assert (not (search "WRONG" (app-log))) () "A process did not leave by itself"))
