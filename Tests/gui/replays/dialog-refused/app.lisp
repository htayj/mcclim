(in-package "CLIM-USER")

(define-application-frame refused-dialog () ()
  (:panes (interactor :interactor))
  (:layouts (default interactor))
  (:geometry :width 500 :height 300))

(define-refused-dialog-command (com-ask :name t) ()
  (let ((stream *standard-input*))
    (accepting-values (stream)
      (accept 'string :stream stream :prompt "Name" :default "name")
      (terpri stream)
      (let ((number (accept 'integer :stream stream :prompt "Number")))
        (terpri stream)
        (gui-log:note "VALUE ~S" number)))
    (gui-log:note "RETURNED")))

(define-refused-dialog-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'refused-dialog))
