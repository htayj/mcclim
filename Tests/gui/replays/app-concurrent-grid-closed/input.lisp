(in-package "GUI-DRIVER")

(defun exercise ()
  (with-open-file (stream (path "ready" "txt") :direction :output)
    (write-line "ready" stream))
  (wait-for-log "NO ERROR" :timeout 60))
