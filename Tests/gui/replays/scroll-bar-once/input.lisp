(in-package "GUI-DRIVER")

(defun exercise ()
  (xd "windowfocus" *win*)
  (key "ctrl+w")
  (wait-for-log "LINES WRITTEN" :timeout 60))
