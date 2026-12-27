(in-package #:clim-user)

(define-application-frame beside ()
  ()
  (:menu-bar nil)
  (:panes (out :application :scroll-bars nil :width 200 :height 100))
  (:layouts (default out)))

(defun start (frame)
  (clim-sys:make-process (lambda () (run-frame-top-level frame)))
  (loop repeat 3000
        until (and (climi::frame-process frame) (eq (frame-state frame) :enabled))
        do (sleep 1/100)
        finally (gui-log:note "~A" (frame-state frame))))

(defvar *hidden* (make-application-frame 'beside :left 300 :top 0))

(start (make-application-frame 'beside :left 0 :top 0))
(start *hidden*)
(disable-frame *hidden*)
(gui-log:note "SHOWN")
(loop repeat 3000
      until (probe-file (concatenate 'string (uiop:getenv "GUI_OUTPUT") "/seen.txt"))
      do (sleep 1/100))
(gui-log:note "ENDING")
