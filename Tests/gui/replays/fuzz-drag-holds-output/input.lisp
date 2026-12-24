(in-package "GUI-DRIVER")
(load (merge-pathnames "../fuzz-examples/input.lisp" *load-truename*))

(defun exercise ()
  (unless (run-round "pixmaps" 0 nil
                     (constantly '((("mousemove" "--window" :window 216 418 "mousedown" 1))
                                   (("mouseup" 1)))))
    (error "The window differs from its repaint")))
