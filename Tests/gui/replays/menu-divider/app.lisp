(in-package "CLIM-USER")

(define-application-frame menu-divider () ()
  (:panes (interactor :interactor))
  (:layouts (default interactor))
  (:geometry :width 500 :height 300))

(define-menu-divider-command (com-ask :name t) ()
  (let ((items '(("Open" :value open) ("Save under another name" :value save)
                 ("Divider" :type :divider) ("Quit" :value quit))))
    (gui-log:note "CHOSEN ~A" (menu-choose items :default-item (fourth items)))))

(define-menu-divider-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'menu-divider))
