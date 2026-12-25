(in-package "CLIM-USER")

(defun note (control &rest arguments)
  (gui-log:note "~?" control arguments))

(define-application-frame dialog-cancel () ()
  (:panes (interactor :interactor))
  (:layouts (default interactor))
  (:geometry :width 500 :height 300))

(define-dialog-cancel-command (com-ask :name t) ()
  (let ((stream *standard-input*)
        (name nil))
    (restart-case
        (progn
          (accepting-values (stream)
            (setf name (accept 'string :stream stream :prompt "Name")))
          (note "RETURNED ~S" name))
      (abort ()
        (note "ABORTED")))))

(define-dialog-cancel-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'dialog-cancel))
