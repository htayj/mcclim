(in-package "CLIM-USER")

(define-application-frame layout-while-reading () ()
  (:menu-bar nil)
  (:panes (button :push-button :label "Switch"
                               :activate-callback
                               (lambda (gadget)
                                 (let ((frame (pane-frame gadget)))
                                   (setf (frame-current-layout frame)
                                         (if (eq (frame-current-layout frame) 'above)
                                             'below
                                             'above)))))
          (interactor :interactor :scroll-bars nil))
  (:layouts (above (vertically () (40 button) interactor))
            (below (vertically () interactor (40 button))))
  (:geometry :left 0 :top 0 :width 300 :height 200))

(define-layout-while-reading-command (com-say :name t) ((word 'string))
  (gui-log:note "SAID ~A in ~A" word (frame-current-layout *application-frame*)))

(define-layout-while-reading-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'layout-while-reading))
