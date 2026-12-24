(in-package "GUI-DRIVER")
(load (merge-pathnames "../fuzz-examples/input.lisp" *load-truename*))

(defun exercise ()
  (replay-known-failure "calculator-app"
                        '((("mousemove" "--window" :window 240 15 "click" 2)))))
