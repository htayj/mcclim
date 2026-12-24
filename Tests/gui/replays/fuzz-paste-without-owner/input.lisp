(in-package "GUI-DRIVER")
(load (merge-pathnames "../fuzz-examples/input.lisp" *load-truename*))

(defun exercise ()
  (unless (run-round "calculator-app" 0 nil
                     (constantly '((("mousemove" "--window" :window 240 15 "click" 2)))))
    (error "The window differs from its repaint")))
