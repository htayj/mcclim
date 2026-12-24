(in-package "GUI-DRIVER")
(load (merge-pathnames "../fuzz-examples/input.lisp" *load-truename*))

(defun exercise ()
  (handler-case (fuzz *arguments*)
    (error (condition)
      (format t "~&Stopped: ~A~%" condition)))
  (unless (search "KNOWN FAILURE" (app-log))
    (error "The planted error was not found")))
