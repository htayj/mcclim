(in-package "GUI-DRIVER")

(defun exercise ()
  (wait-for-log "OVERLAPS")
  (snap "tables")
  (unless (search "OVERLAPS 0 " (app-log))
    (error "A table is drawn over the text that follows it"))
  (key "q"))
