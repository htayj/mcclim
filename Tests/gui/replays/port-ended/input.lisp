(in-package #:gui-driver)

(defun exercise ()
  (wait-for-log "DESTROYED" :timeout 60)
  (assert (wait-until (lambda () (null (visible-windows)))) ()
          "Windows of the destroyed port are left: ~A" (visible-windows))
  (with-open-file (stream (path "gone" "txt") :direction :output)
    (write-line "gone" stream))
  (wait-for-log "DONE" :timeout 60))
