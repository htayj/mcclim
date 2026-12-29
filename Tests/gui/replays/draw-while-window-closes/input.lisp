(in-package #:gui-driver)

(defun exercise ()
  (with-open-file (stream (path "seen" "txt") :direction :output)
    (write-line "The first picture is taken" stream))
  (wait-for-log "DONE" :timeout 50)
  (assert (search "RIGHT port, leaving" (app-log)))
  (assert (not (search "WRONG" (app-log))) () "The end of a window or port was an error for a drawing process"))
