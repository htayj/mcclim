(in-package "CLIM-USER")

(define-application-frame rotated-rectangles () ()
  (:menu-bar nil)
  (:geometry :left 0 :top 0 :width 640 :height 320)
  (:panes (canvas :application :display-function 'display-rectangles :scroll-bars nil))
  (:layouts (default canvas)))

(defun display-rectangles (frame pane)
  "The left half draws all rectangles at once, the right half each one for itself."
  (declare (ignore frame))
  (let ((rectangles '(0 0 60 40 100 40 80 90 10 80 60 110)))
    (dolist (filled '(t nil))
      (flet ((draw (x function)
               (with-translation (pane x (if filled 10 170))
                 (with-rotation (pane 0.3)
                   (with-drawing-options (pane :ink +blue+ :line-thickness 7
                                               :line-joint-shape :miter)
                     (funcall function))))))
        (draw 50 (lambda () (draw-rectangles* pane rectangles :filled filled)))
        (draw 370 (lambda ()
                    (loop for (x1 y1 x2 y2) on rectangles by #'cddddr
                          do (draw-rectangle* pane x1 y1 x2 y2 :filled filled))))))))

(defmethod frame-exit :before ((frame rotated-rectangles))
  (gui-log:note "LEFT"))

(define-rotated-rectangles-command (com-refresh :keystroke #\r) ()
  (window-refresh (find-pane-named *application-frame* 'canvas))
  (gui-log:note "REFRESHED"))

(define-rotated-rectangles-command (com-leave :keystroke #\q) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'rotated-rectangles))
