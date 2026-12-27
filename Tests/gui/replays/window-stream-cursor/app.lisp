(in-package "CLIM-USER")

(define-application-frame window-stream-cursor () ()
  (:pretty-name "McCLIM Window Stream Cursor")
  (:pane :interactor)
  (:geometry :left 500 :top 400 :width 400 :height 200))

(define-window-stream-cursor-command (com-open :name t) ((visibility '(member default :on :off nil)))
  (let ((window (apply #'open-window-stream
                       :port (port *application-frame*)
                       :left 40 :top 60 :width 300 :height 200 :scroll-bars nil
                       (unless (eq visibility 'default)
                         (list :initial-cursor-visibility visibility)))))
    (write-line "text" window)
    (finish-output window)
    (sleep 1)
    (gui-log:note "CURSOR ~A ~S" visibility (cursor-visibility (stream-text-cursor window)))
    (close window)))

(define-window-stream-cursor-command (com-quit :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'window-stream-cursor))
(gui-log:note "STOPPED")
