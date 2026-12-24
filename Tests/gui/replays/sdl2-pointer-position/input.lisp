(in-package "GUI-DRIVER")

(defun exercise ()
  (xd "windowmove" *win* 200 150 "sleep" ".3")
  (xd "mousemove" 333 222 "sleep" ".3")
  (enter "Where")
  (wait-for-log "SDL2-POINTER at 333,222")
  (enter "Quit")
  (wait-for-log "SDL2-POINTER stopped"))
