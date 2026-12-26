(in-package "CLIM-USER")

(defun note (control &rest arguments)
  (gui-log:note "~?" control arguments))

(define-application-frame select-file () ()
  (:panes (interactor :interactor))
  (:layouts (default interactor))
  (:geometry :width 500 :height 300))

(define-select-file-command (com-ask :name t) ()
  (let ((frame *application-frame*))
    (restart-case
        (note "SELECTED ~A" (frame-manager-select-file (frame-manager frame)
                                                       :frame frame
                                                       :default #p"/tmp/given.text"))
      (abort ()
        (note "ABORTED")))))

(define-select-file-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'select-file))
