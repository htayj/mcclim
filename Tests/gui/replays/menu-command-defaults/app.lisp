(in-package "CLIM-USER")

(define-application-frame menu-command-defaults () ()
  (:menu-bar t)
  (:pointer-documentation nil)
  (:panes (interactor :interactor :height 260 :width 500))
  (:layouts (default interactor)))

(define-menu-command-defaults-command (com-save :name t :menu t :keystroke (#\j :control))
    ((name 'string :default "first"))
  (gui-log:note "SAVED ~S" name))

(define-menu-command-defaults-command (com-places :name t) ()
  (dolist (button (climi::menu-children *application-frame*))
    (with-bounding-rectangle* (x1 y1 x2 y2)
        (transform-region (sheet-native-transformation button) (sheet-region button))
      (gui-log:note "ITEM ~D ~D" (round (+ x1 x2) 2) (round (+ y1 y2) 2)))))

(define-menu-command-defaults-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'menu-command-defaults))
