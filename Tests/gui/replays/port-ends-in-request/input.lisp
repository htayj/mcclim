(in-package #:gui-driver)

(defun exercise ()
  (with-open-file (stream (path "seen" "txt") :direction :output)
    (write-line "The first picture is taken" stream))
  (wait-for-log "DONE" :timeout 50)
  (assert (search "RIGHT showing a buffer" (app-log)))
  (assert (not (search "WRONG" (app-log))) () "The end of the port was an error for a drawing process"))
