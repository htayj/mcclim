(load (merge-pathnames "../app-resize/close.lisp" *load-truename*))
(in-package "CLIM-DEMO")

(defun visible-height (frame name)
  (round (bounding-rectangle-height (climi::sheet-visible-region (find-pane-named frame name)))))

(defmethod read-frame-command :before ((frame image-viewer) &key &allow-other-keys)
  (gui-log:note "HEIGHTS ~D ~D"
                (visible-height frame 'viewer) (visible-height frame 'interactor)))

(image-viewer :new-process nil)
