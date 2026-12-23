(in-package "GUI-DRIVER")

(defun exercise ()
  (wait-for-log "OVERLAPS")
  (snap "class")
  (unless (search "OVERLAPS 0 " (app-log))
    (error "The inspector draws texts over each other"))
  (enter "Quit"))
