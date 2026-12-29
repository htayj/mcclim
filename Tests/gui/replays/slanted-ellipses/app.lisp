(in-package "CLIM-USER")

;;; Small slanted ellipses, filled, as outlines and as clipping regions. The second page has the
;;; same shapes as polygons of 400 lines.

(defun ellipse-lines (x y dx1 dy1 dx2 dy2)
  (loop for index below 400
        for angle = (* index (/ pi 200))
        collect (+ x (* dx1 (cos angle)) (* dx2 (sin angle)))
        collect (+ y (* dy1 (cos angle)) (* dy2 (sin angle)))))

(defun draw-shape (stream kind polygon x y dx1 dy1 dx2 dy2)
  (let ((lines (ellipse-lines x y dx1 dy1 dx2 dy2)))
    (cond ((eq kind :clip)
           (draw-rectangle* stream (- x 40) (- y 40) (+ x 40) (+ y 40) :ink +blue+
                            :clipping-region (if polygon
                                                 (make-polygon* lines)
                                                 (make-ellipse* x y dx1 dy1 dx2 dy2))))
          (polygon
           (draw-polygon* stream lines :filled (eq kind :filled)))
          (t
           (draw-ellipse* stream x y dx1 dy1 dx2 dy2 :filled (eq kind :filled))))))

(defun draw-shapes (stream polygon)
  (loop for kind in '(:filled :outline :clip)
        for y from 40 by 75
        do (loop with x = 40
                 for (a b) in '((7 3) (12 5) (30 12))
                 do (dolist (turn '(0.5 1.2 2.1))
                      (draw-shape stream kind polygon x y
                                  (* a (cos turn)) (* a (sin turn))
                                  (- (* b (sin turn))) (* b (cos turn)))
                      (incf x (+ 14 (* 2 a)))))))

(define-application-frame ellipse-probe ()
  ((polygon :initform nil :accessor polygon))
  (:menu-bar nil)
  (:panes (canvas :application :display-function 'display-canvas :scroll-bars nil
                               :background +white+)
          (next :push-button :label "Next" :activate-callback 'next-step))
  (:layouts (default (vertically () (+fill+ canvas) (40 next))))
  (:geometry :left 0 :top 0 :width 440 :height 300))

(defun display-canvas (frame stream)
  (draw-shapes stream (polygon frame)))

(defun next-step (gadget)
  (let ((frame (gadget-client gadget)))
    (cond ((polygon frame) (frame-exit frame))
          (t (setf (polygon frame) t)
             (redisplay-frame-pane frame 'canvas :force-p t)
             (gui-log:note "STEP polygons")))))

(defmethod read-frame-command :before ((frame ellipse-probe) &key &allow-other-keys)
  (unless (get 'ellipse-probe 'noted)
    (setf (get 'ellipse-probe 'noted) t)
    (gui-log:note "READY")))

(run-frame-top-level (make-application-frame 'ellipse-probe))
