;;; Not a defect of McCLIM: random inputs must find the error planted here.
(defun clim-demo::com-move-cell (cell)
  (declare (ignore cell))
  (error "planted"))

(defvar *fuzz-known-failure* "SIMPLE-ERROR: planted")
(load (merge-pathnames "../fuzz-examples/app.lisp" *load-truename*))
