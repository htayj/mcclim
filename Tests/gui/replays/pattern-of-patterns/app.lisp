(in-package "CLIM-USER")

(define-application-frame pattern-of-patterns () ()
  (:panes (canvas :application :scroll-bars nil :display-function 'draw-patterns)
          (interactor :interactor))
  (:layouts (default (vertically () (200 canvas) (100 interactor))))
  (:geometry :width 300 :height 300))

(define-pattern-of-patterns-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(defun stripes ()
  (make-rectangular-tile
   (make-pattern (coerce-to-row (loop for x below 16 collect (if (< x 8) 0 1)))
                 (list +yellow+ +blue+))
   16 1))

(defun coerce-to-row (list)
  (make-array (list 1 (length list)) :initial-contents (list list)))

(defun draw-patterns (frame pane)
  (declare (ignore frame))
  (let ((stripes (stripes)))
    (draw-rectangle* pane 0 0 80 80
                     :ink (transform-region
                           (make-scaling-transformation 40 40)
                           (make-pattern #2A((0 1) (1 0)) (list stripes +green+))))
    (draw-rectangle* pane 0 100 80 140
                     :ink (make-rectangular-tile
                           (make-pattern #2A((0 0 0 1 1)) (list stripes +green+))
                           5 1))))

(run-frame-top-level (make-application-frame 'pattern-of-patterns))
(gui-log:note "STOPPED")
