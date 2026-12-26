(in-package "CLIM-USER")

(define-application-frame menu-default-item () ()
  (:panes (interactor :interactor))
  (:layouts (default interactor))
  (:geometry :width 500 :height 300))

(define-menu-default-item-command (com-ask :name t) ()
  (let ((items (vector "One" "Two" "Three")))
    (gui-log:note "CHOSEN ~A" (menu-choose items :default-item (elt items 1)))))

(define-menu-default-item-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'menu-default-item))
