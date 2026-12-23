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

(defun dashed (length dashes cap)
  #'(lambda ()
      (clim:draw-line* *s* 5 5 (+ 5 length) 5 :line-thickness 3
                       :line-cap-shape cap :line-dashes dashes)))

(defun outline (width height thickness)
  #'(lambda ()
      (clim:draw-rectangle* *s* 6 6 (+ 6 width) (+ 6 height)
                            :filled nil :line-thickness thickness)))

(list (answer :solid-square 30 14 (dashed 10 nil :square))
      (answer :gap-ends-with-the-line 30 14 (dashed 10 #(3 7) :square))
      (answer :line-ends-in-the-next-dash 30 14 (dashed 12 #(3 7) :square))
      (answer :line-ends-in-the-gap 30 14 (dashed 9 #(3 7) :square))
      (answer :gap-ends-with-the-line-round 30 14 (dashed 10 #(3 7) :round))
      (answer :gap-ends-with-the-line-butt 30 14 (dashed 10 #(3 7) :butt))
      (answer :outline-3-by-1 20 20 (outline 3 1 5))
      (answer :outline-3-by-3 20 20 (outline 3 3 5)))
