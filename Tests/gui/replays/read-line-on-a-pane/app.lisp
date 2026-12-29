(in-package "CLIM-USER")

(define-application-frame read-line-on-a-pane () ()
  (:pretty-name "McCLIM Read Line on a Pane")
  (:pane :interactor)
  (:geometry :left 100 :top 100 :width 400 :height 200)
  (:top-level (read-three-lines)))

(defun read-three-lines (frame)
  (let ((stream (frame-standard-input frame)))
    (stream-set-input-focus stream)
    (gui-log:note "READY")
    (dotimes (index 3)
      (gui-log:note "LINE ~D ~S" index (multiple-value-list (read-line stream))))))

(run-frame-top-level (make-application-frame 'read-line-on-a-pane))
(gui-log:note "STOPPED")
