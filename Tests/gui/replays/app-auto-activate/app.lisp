(in-package "CLIM-USER")

(define-application-frame auto-activate () ()
  (:panes (interactor :interactor))
  (:layouts (default interactor))
  (:geometry :width 500 :height 300))

(define-auto-activate-command (com-read :name t) (&key (count 'integer :default 5))
  (loop with stream = *standard-input*
        for n from 1 to count
        do (fresh-line stream)
           (let ((object (accept '((form) :auto-activate t) :stream stream :prompt nil)))
             (format stream "~&Read ~S~%" object)
             (finish-output stream)
             (gui-log:note "READ ~D ~S" n object))))

(define-auto-activate-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'auto-activate))
