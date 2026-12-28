(in-package #:gui-driver)

(defun exercise ()
  (with-open-file (stream (path "seen" "txt") :direction :output)
    (write-line "seen" stream))
  (wait-for-log "LEAVING")
  (assert (wait-until (lambda () (not (app-alive-p))) :timeout 5) ()
          "The program did not end within five seconds"))
