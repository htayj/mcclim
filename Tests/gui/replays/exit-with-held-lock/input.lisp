(in-package #:gui-driver)

(defun exercise ()
  (with-open-file (stream (path "seen" "txt") :direction :output)
    (write-line "seen" stream))
  (wait-for-log "DONE" :timeout 30)
  (assert (not (search "WRONG" (app-log))) () "The exit hooks took too long"))
