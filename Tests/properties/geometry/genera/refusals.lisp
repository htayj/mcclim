(defmacro geo-try (&rest cases)
  `(list ,@(loop for (name form) in cases
                 collect `(list ,name
                                (handler-case (multiple-value-list ,form)
                                  (error (condition)
                                    (list :error (remove #\Newline (princ-to-string condition)))))))))

(defun geo-circle (x y r) (make-ellipse* x y r 0 0 r))
(defun geo-slice (start end) (make-ellipse* 0 0 4 0 0 4 :start-angle start :end-angle end))

(geo-try
 ("line contains position" (region-contains-position-p (make-line* 0 0 1 0) 1/2 0))
 ("polyline contains position" (region-contains-position-p (make-polyline* '(0 0 1 0 0 1)) 1 0))
 ("rectangle contains its corner" (region-contains-position-p (make-rectangle* 0 0 1 1) 1 1))
 ("ellipse contains center" (region-contains-position-p (geo-circle 0 0 1) 0 0))
 ("slice contains center" (region-contains-position-p (geo-slice 0 1) 0 0))
 ("ellipse contains ellipse" (region-contains-region-p (geo-circle 0 0 2) (geo-circle 0 0 1)))
 ("equal ellipses" (region-equal (geo-circle 0 0 2) (geo-circle 0 0 2)))
 ("ellipse equal to itself" (let ((e (geo-circle 0 0 2))) (region-equal e e)))
 ("equal slices" (region-equal (geo-slice 0 1) (geo-slice 0 1)))
 ("ellipses intersection" (type-of (region-intersection (geo-circle 0 0 2) (geo-circle 2 0 2))))
 ("ellipses intersect" (region-intersects-region-p (geo-circle 0 0 2) (geo-circle 2 0 2)))
 ("ellipses union" (type-of (region-union (geo-circle 0 0 2) (geo-circle 2 0 2))))
 ("line and slice" (type-of (region-intersection (make-line* -3 -1 3 -1) (geo-slice 0 1))))
 ("polylines union"
  (type-of (region-union (make-polyline* '(0 0 1 0 2 1)) (make-polyline* '(2 1 3 1 4 2)))))
 ("polylines intersect"
  (region-intersects-region-p (make-polyline* '(0 0 2 2 4 0)) (make-polyline* '(0 1 4 1 4 5))))
 ("rectangles touching, intersection is nowhere"
  (region-equal +nowhere+ (region-intersection (make-rectangle* 0 0 1 1) (make-rectangle* 1 0 2 1))))
 ("rectangles apart intersect"
  (region-intersects-region-p (make-rectangle* 0 0 1 1) (make-rectangle* 2 0 3 1)))
 ("rectangles apart, intersection"
  (eq +nowhere+ (region-intersection (make-rectangle* 0 0 1 1) (make-rectangle* 2 0 3 1))))
 ("rectangle through a shear" (transform-rectangle* (make-transformation 1 1 0 1 0 0) 0 1 2 3))
 ("rectangle through a quarter turn"
  (transform-rectangle* (make-rotation-transformation (/ pi 2)) 0 1 2 3))
 ("rectangle region through a quarter turn"
  (type-of (transform-region (make-rotation-transformation (/ pi 2)) (make-rectangle* 0 1 2 3))))
 ("exact quarter turn"
  (let ((turn (make-transformation 0 -1 1 0 0 0)))
    (list (rectilinear-transformation-p turn) (rigid-transformation-p turn)))))
