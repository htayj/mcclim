(in-package "GUI-DRIVER")

(defun exercise ()
  (enter "Ask")
  (unless (wait-until (lambda () (= (length (visible-windows)) 2)))
    (error "The dialog did not open"))
  (settle)
  (close-window)
  (wait-for-log "CALLER ENDED"))
