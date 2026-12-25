(in-package "GUI-DRIVER")

(defun exercise ()
  (enter "Ask")
  (unless (wait-until (lambda () (= (length (visible-windows)) 2)))
    (error "The dialog did not open"))
  (settle)
  (resize 333 222 0)
  (wait-for-log "CALLER ENDED"))
