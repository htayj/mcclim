(in-package "GUI-DRIVER")

(defun exercise ()
  (assert (wait-until (lambda () (search "FAILED" (app-log))) :timeout 60))
  (assert (search "FAILED NIL" (app-log))))
