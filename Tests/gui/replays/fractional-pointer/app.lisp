(in-package "CLIM-USER")

(define-application-frame fractional-pointer () ()
  (:pane :interactor)
  (:geometry :width 400 :height 300))

(define-fractional-pointer-command (com-point :name t) ()
  (let ((pointer (port-pointer (port *application-frame*))))
    (setf (climb:pointer-screen-position pointer) (values 601/2 403/2))
    (multiple-value-bind (x y) (climb:pointer-screen-position pointer)
      (gui-log:note "POINTED ~D ~D" (round x) (round y)))))

(define-fractional-pointer-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'fractional-pointer))
(gui-log:note "STOPPED")
