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

(defun levels ()
  (let ((window (clim:sheet-mirror *s*)) (seen nil))
    (dotimes (y 20 seen) (dotimes (x 30) (pushnew (scl:send window :point x y) seen)))))
(defmacro try (name form)
  `(list ,name (handler-case ,form (error (c) (list :error (princ-to-string c))))))
(defun drawn (name design &rest options)
  (list (answer name 30 20 #'(lambda () (apply #'clim:draw-design design *s* options))) (levels)))
(let* ((left (clim:make-rectangle* 5 5 15 15)) (right (clim:make-rectangle* 10 5 25 15))
       (e1 (clim:make-ellipse* 10 10 5 0 0 5)) (e2 (clim:make-ellipse* 16 10 5 0 0 5))
       (p1 (clim:make-polygon* '(5 5 15 5 5 15))) (p2 (clim:make-polygon* '(5 12 20 5 20 15))))
  (list
   (try :rectangles (list (type-of (clim:region-union left right)) (drawn :r (clim:region-union left right))))
   (try :ellipse-rectangle (type-of (clim:region-union e1 right)))
   (try :ellipses (list (type-of (clim:region-union e1 e2)) (drawn :e (clim:region-union e1 e2))))
   (try :polygons (list (type-of (clim:region-union p1 p2)) (drawn :p (clim:region-union p1 p2))))
   (try :polygon-rectangle (list (type-of (clim:region-union p1 right)) (drawn :pr (clim:region-union p1 right))))
   (try :faint-ink (type-of (clim:compose-in clim:+red+ (clim:make-opacity 1/2))))
   (try :faint-rectangle (drawn :fr left :ink (clim:compose-in clim:+red+ (clim:make-opacity 1/2))))
   (try :faint-rectangles (drawn :frs (clim:region-union left right) :ink (clim:compose-in clim:+red+ (clim:make-opacity 1/2))))
   (try :opacity-ink (drawn :o left :ink (clim:make-opacity 1/2)))
   (try :opacity-ink-ellipses (drawn :oe (clim:region-union e1 e2) :ink (clim:make-opacity 1/2)))))
