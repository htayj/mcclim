(in-package "CLIM-USER")

;;; The two backends that copy an image to the window: SDL2, and CLX-fb instead of CLX.
(when (string= (uiop:getenv "GUI_BACKEND") "clx")
  (asdf:load-system "mcclim-clx-fb")
  (setf clim-internals::*default-server-path* '(:clx-fb)))

(defun place (pane name)
  (multiple-value-bind (x y)
      (transform-position (sheet-native-transformation pane)
                          (/ (bounding-rectangle-width pane) 2)
                          (/ (bounding-rectangle-height pane) 2))
    (gui-log:note "PLACE ~A ~D ~D" name (round x) (round y))))

(defparameter *texts* '(("Away" 300 200) ("from" 420 90) ("the origin" 150 330)))

(defun draw-texts (gadget)
  "Draw each text with a flush of its own. Nothing else changes between two flushes. A
stream that records clears the place of its output first, which would hide a mistake."
  (let ((pane (find-pane-named (gadget-client gadget) 'screen)))
    (finish-output pane)
    (with-output-recording-options (pane :record nil :draw t)
      (loop for (text x y) in *texts*
            do (draw-text* pane text x y :text-size 24)
               (finish-output pane)))
    (gui-log:note "DRAWN")))

(defun clear-texts (gadget)
  (let ((pane (find-pane-named (gadget-client gadget) 'screen)))
    (with-output-recording-options (pane :record nil :draw t)
      (with-bounding-rectangle* (x1 y1 x2 y2) pane
        (medium-clear-area (sheet-medium pane) (+ x1 100) (+ y1 50) (- x2 20) (- y2 20)))
      (finish-output pane))
    (gui-log:note "CLEARED")))

(defun repaint-texts (gadget)
  "Draw the texts again on a pane that is copied as a whole."
  (let ((pane (find-pane-named (gadget-client gadget) 'screen)))
    (with-output-recording-options (pane :record nil :draw t)
      (with-bounding-rectangle* (x1 y1 x2 y2) pane
        (draw-rectangle* pane x1 y1 x2 y2 :ink +background-ink+))
      (loop for (text x y) in *texts*
            do (draw-text* pane text x y :text-size 24))
      (finish-output pane))
    (gui-log:note "REPAINTED")))

(define-application-frame texts ()
  ()
  (:menu-bar nil)
  (:panes (screen :application :scroll-bars nil :display-time nil)
          (draw :push-button :label "Draw" :activate-callback #'draw-texts)
          (repaint :push-button :label "Repaint" :activate-callback #'repaint-texts)
          (clear :push-button :label "Clear" :activate-callback #'clear-texts)
          (leave :push-button :label "Leave"
                              :activate-callback (lambda (gadget)
                                                   (frame-exit (gadget-client gadget)))))
  (:layouts (default (vertically () (horizontally () draw repaint clear leave) (:fill screen))))
  (:geometry :left 0 :top 0 :width 600 :height 420))

(defmethod run-frame-top-level :before ((frame texts) &key)
  (dolist (name '(draw repaint clear leave))
    (place (find-pane-named frame name) name)))

(run-frame-top-level (make-application-frame 'texts :pretty-name "Texts"))
