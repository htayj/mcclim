(defvar *s* nil)
(setq *s* (clim:get-frame-pane *render-frame* 'canvas))

(defun ink-rows (width height)
  "One string for each row of the window, # for a pixel that differs from the corner.
The window has a border, and the pane begins a few pixels inside it."
  (let* ((window (clim:sheet-mirror *s*))
         (blank (scl:send window :point 199 199)))
    (loop for y from 0 below height
          collect (let ((row (make-string width :initial-element #\.)))
                    (dotimes (x width row)
                      (unless (eql blank (scl:send window :point x y))
                        (setf (char row x) #\#)))))))

(defun answer (name width height function)
  (list name
        (handler-case
            (progn (clim:window-clear *s*)
                   (funcall function)
                   (force-output *s*)
                   (ink-rows width height))
          (error (condition) (list :error (princ-to-string condition))))))

;;; A mirrored rectangle, and the rectangle at the place where the mirrored one is.
(defun dashed-rectangle (transformation x1 y1 x2 y2)
  #'(lambda ()
      (clim:with-drawing-options (*s* :transformation transformation)
        (clim:draw-rectangle* *s* x1 y1 x2 y2 :filled nil :line-dashes #(9 4)))))

(list (answer :plain 48 34 (dashed-rectangle clim:+identity-transformation+ 5 5 35 25))
      (answer :mirrored-in-x 48 34
              (dashed-rectangle (clim:make-transformation -1 0 0 1 40 0) 5 5 35 25))
      (answer :mirrored-in-y 48 34
              (dashed-rectangle (clim:make-transformation 1 0 0 -1 0 30) 5 5 35 25))
      (answer :quarter-turn 48 34
              (dashed-rectangle (clim:make-transformation 0 1 -1 0 0 40) 15 5 35 35))
      (answer :other-corners 48 34
              (dashed-rectangle clim:+identity-transformation+ 35 25 5 5)))
