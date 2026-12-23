(in-package "GUI-DRIVER")

(defun exercise ()
  (wait-for-log "OVERLAPS")
  (snap "restarts")
  (unless (search "OVERLAPS 0 " (app-log))
    (error "The debugger draws texts over each other"))
  (key "0"))
