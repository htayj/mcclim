(in-package "CLIM-USER")

(defvar *copies* 0)

(defmethod climb:move-mirror-pixels :around ((port climi::basic-port) sheet x1 y1 x2 y2 dx dy)
  (declare (ignore sheet x1 y1 x2 y2 dx dy))
  (let ((copied (call-next-method)))
    (when copied
      (incf *copies*))
    copied))

(define-application-frame wheel-moves-pixels () ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil :borders nil :display-time t
                               :display-function 'display-lines))
  (:layouts (default (scrolling (:scroll-bars :vertical) canvas)))
  (:geometry :left 0 :top 0 :width 300 :height 200))

(defun display-lines (frame pane)
  (declare (ignore frame))
  (loop for y from 0 below 2000 by 20
        do (draw-rectangle* pane 0 y (+ 20 (mod y 90)) (+ y 10) :ink +blue+)))

(define-wheel-moves-pixels-command (com-place :keystroke #\p) ()
  (let ((place (nth-value 1 (window-viewport-position
                             (find-pane-named *application-frame* 'canvas)))))
    (gui-log:note "AT ~D, ~:[within~;at~] a pixel, ~D copies" (round place)
                  (= place (round place)) *copies*)))

(define-wheel-moves-pixels-command (com-leave :keystroke #\q) ()
  (frame-exit *application-frame*))

(defmethod climi::scroll-quantum ((pane application-pane))
  "A step of the wheel has a fraction, whatever the font."
  (/ 121/4 climi::*mouse-scroll-distance*))

(run-frame-top-level (make-application-frame 'wheel-moves-pixels))
(gui-log:note "ENDED")
