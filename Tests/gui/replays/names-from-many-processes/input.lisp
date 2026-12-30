(in-package "GUI-DRIVER")

(defun exercise ()
  (key "a")
  (assert (wait-until (lambda () (search "ENDED" (app-log))) :timeout 90))
  (assert (search "ENDED WELL" (app-log)))
  (key "q"))
