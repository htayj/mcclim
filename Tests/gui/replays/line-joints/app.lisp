(in-package "CLIM-USER")

(define-application-frame line-joints ()
  ()
  (:menu-bar nil)
  (:panes (canvas :application :display-time nil :scroll-bars nil :background +white+))
  (:layouts (default canvas))
  (:geometry :left 0 :top 0 :width 320 :height 200)
  (:top-level (show-joints)))

(defun show-joints (frame)
  (let ((pane (find-pane-named frame 'canvas)))
    (dolist (joint '(:none :bevel :miter))
      (window-clear pane)
      (draw-polygon* pane '(80 80 180 94 80 108) :filled nil :line-thickness 12
                                                 :line-joint-shape joint)
      (finish-output pane)
      (gui-log:note "JOINT ~(~A~)" joint)
      (loop until (eql (read-gesture :stream pane) #\Space)))))

(run-frame-top-level (make-application-frame 'line-joints))
