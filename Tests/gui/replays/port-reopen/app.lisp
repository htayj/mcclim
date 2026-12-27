(in-package #:clim-user)

(if (string= (uiop:getenv "GUI_BACKEND") "sdl2")
    (load (merge-pathnames "subsystems.lisp" *load-truename*))
    (destroy-port (find-port)))

(define-application-frame reopened () ()
  (:menu-bar nil)
  (:pane :push-button :label "Done"
         :activate-callback (lambda (button) (frame-exit (gadget-client button))))
  (:geometry :width 200 :height 80))

(run-frame-top-level (make-application-frame 'reopened))
(gui-log:note "DONE")
