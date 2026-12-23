(in-package "GUI-DRIVER")

(load (merge-pathnames "../command-output-visible/input.lisp" *load-truename*))

(defun exercise ()
  (click-and-wait 320 15)
  (check-red "batched" 0)
  (click-and-wait 380 15)
  (check-red "shown" 10000)
  (finish-checks))
