(in-package "CLIM-USER")

(define-application-frame menu-keys () ()
  (:panes (interactor :interactor))
  (:layouts (default interactor))
  (:geometry :width 300 :height 200))

(defparameter *items*
  (append (loop for index below 40
                collect (list (format nil "Item ~D" index) :value index :active (plusp index)))
          '(("Zebra" :value :zebra))))

(define-menu-keys-command (com-ask :name t) ()
  (gui-log:note "CHOSEN ~A" (menu-choose *items*)))

(define-menu-keys-command (com-chain :name t) ()
  (gui-log:note "CHOSEN ~A"
                (hierarchical-menu-choose '(("First" :value :first)
                                            ("Below" :items (("Third" :value :third)
                                                             ("Fourth" :value :fourth)))))))

(define-menu-keys-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'menu-keys))
