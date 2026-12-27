(in-package #:gui-driver)

(defun exercise ()
  (wait-for-log "DONE" :timeout 120)
  (assert (not (search "WRONG" (app-log))) () "A dialog left its window"))
