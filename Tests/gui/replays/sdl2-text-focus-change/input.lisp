(in-package "GUI-DRIVER")

(defun exercise ()
  (click 200 75)
  (wait-for-log "PROBE holding")
  (xd "type" "--delay" 14 "abc")
  (dolist (character '("a" "b" "c"))
    (wait-for-log (format nil "PROBE typed ~A as " character)))
  (xd "mousemove" "--window" *win* 200 75 "click" 3))
