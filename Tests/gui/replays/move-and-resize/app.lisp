(in-package "CLIM-USER")

(define-application-frame geometry () ()
  (:menu-bar nil)
  (:pane :interactor)
  (:geometry :left 100 :top 80 :width 400 :height 300))

(define-geometry-command (com-wait :name t) ()
  (gui-log:note "WAITING")
  (sleep 3)
  (gui-log:note "WAITED"))

(define-geometry-command (com-report :name t) ()
  (let ((top (frame-top-level-sheet *application-frame*)))
    (multiple-value-bind (x y) (transform-position (sheet-transformation top) 0 0)
      (multiple-value-bind (width height) (bounding-rectangle-size top)
        (gui-log:note "GEOMETRY ~S" (mapcar #'round (list x y width height)))))))

(define-geometry-command (com-quit :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'geometry))
(gui-log:note "STOPPED")
