(in-package "GUI-DRIVER")
(load (merge-pathnames "../fuzz-examples/input.lisp" *load-truename*))

(defun exercise ()
  (unless (run-round "tracking-pointer-test" 0 nil
                     (constantly '((("mousemove" "--window" :window 850 300))
                                   (("key" "ctrl+t")))))
    (error "The window differs from its repaint")))
