(in-package #:gui-driver)

(defun exercise ()
  (with-open-file (stream (path "seen" "txt") :direction :output)
    (write-line "seen" stream))
  (wait-for-log "DONE" :timeout 100)
  (assert (not (search "WRONG" (app-log))) () "A process did not leave by itself"))
