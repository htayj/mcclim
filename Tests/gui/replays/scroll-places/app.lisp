(in-package "CLIM-USER")

(define-application-frame scroll-places () ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil :display-time t
                               :display-function 'display-lines))
  (:layouts (default (scrolling (:scroll-bars :vertical) canvas)))
  (:geometry :left 0 :top 0 :width 300 :height 200))

(defun display-lines (frame pane)
  (declare (ignore frame))
  (loop for y from 0 below 2000 by 20
        do (draw-text* pane (princ-to-string y) 10 (+ y 15))))

(define-scroll-places-command (com-place :keystroke #\p) ()
  (gui-log:note "AT ~D" (round (nth-value 1 (window-viewport-position
                                             (find-pane-named *application-frame* 'canvas))))))

(define-scroll-places-command (com-leave :keystroke #\q) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'scroll-places))
(gui-log:note "ENDED")
