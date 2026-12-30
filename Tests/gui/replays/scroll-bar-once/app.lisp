(in-package "CLIM-USER")

(defvar *scroll-bar* 0)
(defvar *empty* 0)

(sb-int:encapsulate 'climi::dispatch-repaint 'count-repaints
                    (lambda (function sheet region)
                      (when (typep sheet 'climi::scroll-bar-pane)
                        (incf *scroll-bar*))
                      (when (region-equal region +nowhere+)
                        (incf *empty*))
                      (funcall function sheet region)))

(define-application-frame many-lines () ()
  (:menu-bar nil)
  (:panes (out :application :scroll-bars :vertical))
  (:layouts (default out))
  (:geometry :left 0 :top 0 :width 500 :height 300))

(define-many-lines-command (com-write) ()
  (dotimes (i 50)
    (format t "~D~%" i))
  (setf *scroll-bar* 0
        *empty* 0)
  (dotimes (i 50)
    (format t "~D~%" i))
  (gui-log:note "50 LINES: ~D REPAINTS OF THE SCROLL BAR, ~D OF NOTHING" *scroll-bar* *empty*)
  (frame-exit *application-frame*))

(let* ((frame (make-application-frame 'many-lines :frame-manager (find-frame-manager)))
       (sheet (frame-top-level-sheet frame)))
  (schedule-event sheet
                  (make-instance 'climi::execute-command-event
                                 :sheet sheet :frame frame :command '(com-write))
                  1)
  (run-frame-top-level frame))

(gui-log:note "LINES WRITTEN")
(gui-log:leave :code ;; Not every line moves the thumb by a pixel.
               (if (and (<= 1 *scroll-bar* 40) (zerop *empty*)) 0 1))
