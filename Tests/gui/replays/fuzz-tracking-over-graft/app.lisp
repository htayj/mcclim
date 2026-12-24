(clim:add-keystroke-to-command-table 'clim-demo::tracking-pointer-test '(#\t :control)
                                     :command '(clim-demo::track-pointer))
(defvar *fuzz-examples* '("tracking-pointer-test"))
(load (merge-pathnames "../fuzz-examples/app.lisp" *load-truename*))
