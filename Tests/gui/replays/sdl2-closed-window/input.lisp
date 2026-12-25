(in-package "GUI-DRIVER")

(defun exercise ()
  (wait-for-log "CLOSED-WINDOW open")
  (loop repeat 200
        until (search "CLOSED-WINDOW done" (app-log))
        do (xd "mousemove" 150 100 "sleep" "0.02" "mousemove" 170 120 "sleep" "0.02"))
  (wait-for-log "CLOSED-WINDOW done")
  (let ((log (app-log)))
    (when (search "CLOSED-WINDOW cursor" log)
      (assert (search "CLOSED-WINDOW pointer inside" log))
      (assert (= 12 (loop for start = 0 then (1+ found)
                          for found = (search ": 0 errors" log :start2 start)
                          while found
                          count t))
              () "A request for a closed window failed"))))
