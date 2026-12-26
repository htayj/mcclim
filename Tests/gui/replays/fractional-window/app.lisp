(in-package "CLIM-USER")

(define-application-frame fractional-window () ()
  (:pane :interactor)
  (:geometry :left 21/2 :top 31/2 :width 801/2 :height 601/2))

(define-fractional-window-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'fractional-window))
(gui-log:note "STOPPED")
