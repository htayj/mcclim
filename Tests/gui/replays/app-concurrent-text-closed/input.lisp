(in-package "GUI-DRIVER")

(defun exercise ()
  (with-open-file (stream (path "ready" "txt") :direction :output)
    (write-line "The application may close its window." stream))
  (wait-for-log "CLOSED WHILE DRAWING-P" :timeout 60)
  (wait-for-log "CLOSED WHILE WRITING-P" :timeout 60)
  (wait-for-log "NO ERROR" :timeout 20))
