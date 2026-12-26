(in-package "CLIM-USER")

(define-application-frame guest () ()
  (:menu-bar nil)
  (:pane :application)
  (:geometry :left 0 :top 0 :width 300 :height 200))

(define-application-frame host () ((guest :accessor guest))
  (:pane :interactor)
  (:geometry :left 0 :top 0 :width 300 :height 200))

(define-host-command (com-open :name t) ()
  (setf (guest *application-frame*)
        (make-application-frame 'guest :enable t
                                       :frame-manager (frame-manager *application-frame*)))
  (gui-log:note "OPENED"))

(define-host-command (com-guest :name t) ()
  (bury-frame (guest *application-frame*)))

(define-host-command (com-host :name t) ()
  (bury-frame *application-frame*))

(define-host-command (com-leave :name t) ()
  (destroy-frame (guest *application-frame*))
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'host))
(gui-log:note "STOPPED")
