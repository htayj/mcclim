(defvar *s* nil)
(setq *s* (clim:get-frame-pane *render-frame* 'canvas))

(defvar *blank* nil)
(setq *blank* (scl:send (clim:sheet-mirror *s*) :point 199 199))

(defun ink-p (window x y)
  (not (eql *blank* (scl:send window :point x y))))
(compile 'ink-p)

(defun ink-rows (left top width height)
  "One string for each row of a part of the window, # for a pixel with ink."
  (let ((window (clim:sheet-mirror *s*)))
    (loop for y from top below (+ top height)
          collect (let ((row (make-string width :initial-element #\.)))
                    (dotimes (x width row)
                      (when (ink-p window (+ left x) y)
                        (setf (char row x) #\#)))))))
(compile 'ink-rows)

(defun last-column (left right top bottom)
  "The rightmost column with ink in a part of the window."
  (let ((window (clim:sheet-mirror *s*)))
    (loop for x from (1- right) downto left
          do (loop for y from top below bottom
                   do (when (ink-p window x y)
                        (return-from last-column x))))))
(compile 'last-column)

(defun draw-and (function answer)
  (handler-case (progn (clim:window-clear *s*)
                       (funcall function)
                       (force-output *s*)
                       (funcall answer))
    (error (condition) (list :error (princ-to-string condition)))))

;;; The corner is at (100 100), its sides lead to the left, and the angle between
;;; them is ANGLE degrees.
(defun corner (angle thickness joint)
  (let* ((half (* angle (/ pi 360)))
         (dx (round (* 80 (cos half))))
         (dy (* 80 (sin half))))
    #'(lambda ()
        (clim:draw-polygon* *s* (list (- 100 dx) (- 100 dy) 100 100 (- 100 dx) (+ 100 dy))
                            :closed nil :filled nil :line-thickness thickness
                            :line-joint-shape joint))))

(defvar *offset* nil)
(setq *offset*
      (- (draw-and #'(lambda () (clim:draw-rectangle* *s* 90 95 100 105))
                   #'(lambda () (last-column 60 200 90 110)))
         99))

(defun tip (angle thickness joint)
  "How far the ink sticks out to the right of the corner."
  (list angle
        (draw-and (corner angle thickness joint)
                  #'(lambda ()
                      (let ((last (last-column 90 380 90 118)))
                        (and last (- (1+ last) *offset* 100)))))))

(defun picture (function)
  (draw-and function #'(lambda () (ink-rows 80 80 44 44))))

(defun star (&rest options)
  #'(lambda ()
      (apply #'clim:draw-polygon* *s* '(100 82 111 116 83 95 117 95 89 116) options)))

(list
 (list :offset *offset*)
 (cons :miter-10
       (mapcar #'(lambda (angle) (tip angle 10 :miter))
               '(120 90 60 45 30 29 28 25 20 15 14 12 11 10 8 5 3)))
 (cons :miter-5
       (mapcar #'(lambda (angle) (tip angle 5 :miter)) '(90 60 30 20 15 12 11 10 8 5 3)))
 (cons :bevel-10 (mapcar #'(lambda (angle) (tip angle 10 :bevel)) '(90 30 10)))
 (cons :round-10 (mapcar #'(lambda (angle) (tip angle 10 :round)) '(90 30 10)))
 (cons :none-10 (mapcar #'(lambda (angle) (tip angle 10 :none)) '(90 30 10)))
 (list :corner-90-miter (picture (corner 90 10 :miter)))
 (list :corner-90-none (picture (corner 90 10 :none)))
 (list :corner-90-bevel (picture (corner 90 10 :bevel)))
 (list :star-filled (picture (star :filled t)))
 (list :star-outline (picture (star :filled nil :closed t :line-thickness 3)))
 (list :square-wound-twice
       (picture #'(lambda ()
                    (clim:draw-polygon* *s* '(85 85 105 85 105 105 85 105
                                              90 90 100 90 100 100 90 100)
                                        :filled t)))))
