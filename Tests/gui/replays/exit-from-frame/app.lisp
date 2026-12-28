(in-package #:clim-user)

(define-application-frame leaving-frame () ()
  (:menu-bar nil)
  (:pane :application :scroll-bars nil :width 200 :height 100))

(define-leaving-frame-command com-leave ()
  (gui-log:note-end)
  (gui-log:note "LEAVING")
  (sb-ext:exit :code 0))

(let ((frame (make-application-frame 'leaving-frame)))
  (clim-sys:make-process (lambda () (run-frame-top-level frame)))
  (loop until (probe-file (concatenate 'string (uiop:getenv "GUI_OUTPUT") "/seen.txt"))
        do (sleep 1/100))
  (execute-frame-command frame '(com-leave))
  (sleep 600))
