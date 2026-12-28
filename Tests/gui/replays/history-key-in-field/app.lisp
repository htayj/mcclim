(in-package "CLIM-USER")

(define-application-frame history-key-in-field () ()
  (:menu-bar nil)
  (:panes (field :text-field :value ""
                             :value-changed-callback (lambda (gadget value)
                                                       (declare (ignore gadget))
                                                       (gui-log:note "FIELD ~S" value)))
          (interactor :interactor :scroll-bars nil))
  (:layouts (default (vertically () (40 field) (260 interactor))))
  (:geometry :left 0 :top 0 :width 400 :height 300))

(define-history-key-in-field-command (com-hello :name t) ()
  (gui-log:note "HELLO"))

(define-history-key-in-field-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'history-key-in-field))
(gui-log:note "ENDED")
