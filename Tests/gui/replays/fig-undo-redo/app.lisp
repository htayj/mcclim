(load (merge-pathnames "Examples/clim-fig.lisp" fork-scripts:*root*))
(clim:run-frame-top-level
 (clim:make-application-frame 'clim-demo.clim-fig:clim-fig :width 840 :height 580))
(format *trace-output* "~&Fig stopped~%")
(finish-output *trace-output*)
