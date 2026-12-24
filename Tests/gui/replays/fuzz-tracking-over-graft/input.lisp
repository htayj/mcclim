(in-package "GUI-DRIVER")
(load (merge-pathnames "../fuzz-examples/input.lisp" *load-truename*))

(defun exercise ()
  (replay-known-failure "tracking-pointer-test"
                        '((("mousemove" "--window" :window 850 300))
                          (("key" "ctrl+t")))))
