(load (merge-pathnames "../app-clouseau/overlap.lisp" *load-truename*))
(in-package "CLIM-DEBUGGER")

(defmethod read-frame-command :before ((frame clim-debugger) &key &allow-other-keys)
  (app-overlap:report-overlaps (find-pane-named frame 'debugger-pane)))

(with-debugger ()
  (with-simple-restart (continue "Leave the replay.")
    (error "test error")))
