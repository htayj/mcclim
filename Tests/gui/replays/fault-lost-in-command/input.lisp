(in-package "GUI-DRIVER")

(defun lose (what)
  (wait-for-log (format nil "BUSY WITH ~A" what) :timeout 30)
  ;; The command keeps the application busy, so waiting for quiet would not end.
  (sleep .5)
  (setf *win* (first (visible-windows)))
  (xd "windowkill" *win*)
  (wait-for-log (format nil "~A LEFT" what) :timeout 20))

(defun exercise ()
  (lose "WRITING")
  (lose "WAITING"))
