(in-package #:gui-driver)

(defun exercise ()
  (wait-for-log "SHOWN" :timeout 60)
  (with-open-file (stream (path "seen" "txt") :direction :output)
    (write-line "seen" stream))
  (wait-for-log "ENDING")
  (loop repeat 300
        while (app-alive-p)
        do (sleep 1/10)
        finally (assert (not (app-alive-p)) ()
                        "The program does not end while other frames run")))
