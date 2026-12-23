(load (merge-pathnames "../app-resize/close.lisp" *load-truename*))
(in-package "CLIM-DEMO")

(defmethod allocate-space :after ((top climi::top-level-sheet-pane) width height)
  (when (typep (pane-frame top) 'list-test)
    (format *trace-output* "~&FIELD ~D of ~D~%"
            (round (bounding-rectangle-width (find-pane-named (pane-frame top) 'substring)))
            (round width))
    (finish-output *trace-output*)))

(run-frame-top-level (make-application-frame 'list-test))
