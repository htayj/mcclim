(in-package #:gui-driver)

(defun exercise ()
  (with-open-file (stream (path "seen" "txt") :direction :output)
    (write-line "The first picture is taken" stream))
  (wait-for-log "DONE" :timeout 50)
  (assert (search "RIGHT window" (app-log)))
  (assert (search "RIGHT port" (app-log))))
