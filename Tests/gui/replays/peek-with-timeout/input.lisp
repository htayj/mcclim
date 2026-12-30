(in-package "GUI-DRIVER")

(defun ticks ()
  (loop with log = (app-log)
        for start = (search "TICK" log) then (search "TICK" log :start2 (1+ start))
        while start count t))

(defun exercise ()
  (wait-for-log "TICK 3 :TIMEOUT")
  (let ((before (ticks)))
    (sleep 2)
    (assert (<= 2 (- (ticks) before) 5) () "Peeking for half a second took ~D turns in 2 s"
            (- (ticks) before)))
  (key "x")
  (wait-for-log "READ #\\x after peeking at #\\x")
  (click 150 100)
  (wait-for-log "SELECTED 42")
  (assert (not (search "after peeking at #<" (app-log))) () "The click was read as an event")
  (key "q"))
