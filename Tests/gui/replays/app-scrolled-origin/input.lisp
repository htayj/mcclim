(in-package "GUI-DRIVER")

(defun exercise ()
  (wait-for-log "BAM shows")
  (snap "origin")
  (when (search "BAD " (app-log))
    (error "The pane does not show the start of its contents"))
  (resize 333 222 0))
