(in-package "CLIM-USER")

;;; When a window is unmapped, the port asks for its state. Here the window is destroyed just before
;;; that question, as when a frame closes.

(define-application-frame gone-window () ()
  (:menu-bar nil)
  (:pane :application)
  (:geometry :left 0 :top 0 :width 300 :height 200))

(defvar *asked* (sb-thread:make-semaphore))
(defvar *window* nil)

(sb-int:encapsulate 'xlib:get-property 'gone-window
  (lambda (function window property &rest arguments)
    (when (and (eq window *window*) (eq property :wm_state))
      (xlib:destroy-window window)
      (sb-thread:signal-semaphore *asked*))
    (apply function window property arguments)))

(let* ((port (find-port :server-path '(:clx-ttf)))
       (frame (make-application-frame 'gone-window :frame-manager (find-frame-manager :port port))))
  (enable-frame frame)
  (loop with seen = (concatenate 'string (uiop:getenv "GUI_OUTPUT") "/seen.txt")
        repeat 6000
        until (probe-file seen)
        do (sleep 1/100))
  (setf *window* (clim-clx::window (sheet-mirror (frame-top-level-sheet frame))))
  (gui-log:note "UNMAP")
  (xlib:unmap-window *window*)
  (xlib:display-force-output (clim-clx::clx-port-display port))
  (gui-log:note "~:[NOT ASKED~;ASKED~]" (sb-thread:wait-on-semaphore *asked* :timeout 5))
  (sleep 1/2)
  (gui-log:note "UNEXPECTED")
  (handler-case (xlib:get-property *window* :wm_name)
    (xlib:window-error () (gui-log:note "WINDOW ERROR"))))
(gui-log:leave)
