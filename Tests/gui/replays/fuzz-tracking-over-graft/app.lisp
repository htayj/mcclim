;;; Known failure. TRACKING-POINTER with :MULTIPLE-WINDOW true invents a motion event
;;; when it starts. If the pointer is outside of the application's windows then, the
;;; clause gets the graft as the window, which is not a pane and has no medium
;;; (INVOKE-TRACKING-POINTER in Toolkits/CLIM/extended-input/pointer-tracking.lisp).
(clim:add-keystroke-to-command-table 'clim-demo::tracking-pointer-test '(#\t :control)
                                     :command '(clim-demo::track-pointer))
(defvar *fuzz-known-failure* "PANE-NAME")
(defvar *fuzz-examples* '("tracking-pointer-test"))
(load (merge-pathnames "../fuzz-examples/app.lisp" *load-truename*))
