(load (merge-pathnames "Examples/clim-fig.lisp" fork-scripts:*root*))

(sb-int:encapsulate
 'clim-demo.clim-fig::com-move-figure 'note
 (lambda (function &rest arguments)
   (gui-log:note "MOVE")
   (apply function arguments)))

(clim:run-frame-top-level
 (clim:make-application-frame 'clim-demo.clim-fig:clim-fig :width 840 :height 580))
(gui-log:note "Fig stopped")
