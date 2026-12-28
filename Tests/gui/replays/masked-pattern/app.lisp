(in-package "CLIM-USER")

(define-application-frame masked-pattern () ()
  (:panes (canvas :application :scroll-bars nil :display-function 'draw-masked-pattern)
          (interactor :interactor))
  (:layouts (default (vertically () (180 canvas) (100 interactor))))
  (:geometry :width 320 :height 280))

(define-masked-pattern-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(defun draw-masked-pattern (frame pane)
  (declare (ignore frame))
  (let* ((pattern (make-pattern #2A((0 1) (2 3)) (list +red+ +green+ +blue+ +yellow+)))
         (masked (compose-in pattern (make-rectangle* 0 0 2 2)))
         (scale (make-scaling-transformation 40 30))
         (left (transform-region (make-translation-transformation 1 1) masked))
         (right (transform-region (make-translation-transformation 4 1) masked)))
    (draw-design pane (transform-region scale left))
    (draw-design pane right :transformation scale)))

(run-frame-top-level (make-application-frame 'masked-pattern))
(gui-log:note "STOPPED")
