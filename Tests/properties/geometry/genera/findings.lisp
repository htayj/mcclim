(defun geo-points (region)
  (let ((points '()))
    (map-over-polygon-coordinates #'(lambda (x y) (push (list x y) points)) region)
    (nreverse points)))

(defun geo-describe (region)
  (cond ((eq region +nowhere+) :nowhere)
        ((eq region +everywhere+) :everywhere)
        ((typep region 'point) (list :point (point-x region) (point-y region)))
        ((typep region 'line) (list :line (geo-points region)))
        ((typep region 'polyline) (list :polyline (polyline-closed region) (geo-points region)))
        ((typep region 'rectangle)
         (list :rectangle (multiple-value-list (rectangle-edges* region))))
        ((typep region 'polygon) (list :polygon (geo-points region)))
        ((typep region 'ellipse)
         (list :ellipse (multiple-value-list (ellipse-center-point* region))
               (multiple-value-list (ellipse-radii region))
               (ellipse-start-angle region) (ellipse-end-angle region)))
        ((typep region 'region-set)
         (list (type-of region) (mapcar #'geo-describe (region-set-regions region))))
        ((typep region 'region) (list :region (type-of region)))
        (t region)))

(defmacro geo-probe (&rest cases)
  `(list ,@(loop for (name form) in cases
                 collect `(list ,name
                                (handler-case
                                    (mapcar #'geo-describe (multiple-value-list ,form))
                                  (error (condition)
                                    (list :error (type-of condition))))))))

(defun geo-line (a b c d) (make-line* a b c d))
(defun geo-rect (a b c d) (make-rectangle* a b c d))
(defun geo-circle (x y r) (make-ellipse* x y r 0 0 r))
(defun geo-slice (start end) (make-ellipse* 0 0 4 0 0 4 :start-angle start :end-angle end))
(defun geo-image (transformation)
  (list (multiple-value-list (transform-position transformation 0 0))
        (multiple-value-list (transform-position transformation 1 0))
        (multiple-value-list (transform-position transformation 0 1))))
(defun geo-classes (transformation)
  (list :rectilinear (rectilinear-transformation-p transformation)
        :rigid (rigid-transformation-p transformation)
        :scaling (scaling-transformation-p transformation)
        :even-scaling (even-scaling-transformation-p transformation)
        :identity (identity-transformation-p transformation)))

(geo-probe
 ("1 open polyline that returns" (make-polyline* '(0 0 1 0 0 1 0 0)))
 ("1 its last edge" (region-contains-position-p (make-polyline* '(0 0 1 0 0 1 0 0)) 0 1/2))
 ("2 union of joined polylines"
  (region-union (make-polyline* '(0 0 1 0 2 1)) (make-polyline* '(2 1 3 1 4 2))))
 ("3 collinear difference, disjoint" (region-difference (geo-line 2 0 3 0) (geo-line 0 0 1 0)))
 ("3 collinear difference, overlap" (region-difference (geo-line 0 0 4 0) (geo-line 1 0 2 0)))
 ("4 crossing lines" (region-intersection (geo-line 0 0 2 2) (geo-line 0 2 2 0)))
 ("4 crossing lines intersect" (region-intersects-region-p (geo-line 0 0 2 2) (geo-line 0 2 2 0)))
 ("4 lines sharing an end" (region-intersection (geo-line 0 0 1 0) (geo-line 0 0 1 -1)))
 ("4 lines sharing an end intersect"
  (region-intersects-region-p (geo-line 0 0 1 0) (geo-line 0 0 1 -1)))
 ("4 collinear lines sharing an end" (region-intersection (geo-line 0 0 1 0) (geo-line 1 0 2 0)))
 ("4 collinear lines sharing an end intersect"
  (region-intersects-region-p (geo-line 0 0 1 0) (geo-line 1 0 2 0)))
 ("4 overlapping lines" (region-intersection (geo-line 0 0 2 0) (geo-line 1 0 3 0)))
 ("4 crossing polylines"
  (region-intersection (make-polyline* '(0 0 2 2 4 0)) (make-polyline* '(0 1 4 1 4 5))))
 ("4 crossing polylines intersect"
  (region-intersects-region-p (make-polyline* '(0 0 2 2 4 0)) (make-polyline* '(0 1 4 1 4 5))))
 ("4 line touching a rectangle" (region-intersection (geo-line 0 0 2 2) (geo-rect 2 2 4 4)))
 ("4 line touching a rectangle intersects"
  (region-intersects-region-p (geo-line 0 0 2 2) (geo-rect 2 2 4 4)))
 ("5 make-polyline argument"
  (let ((points (list (make-point 0 0) (make-point 1 0) (make-point 2 0) (make-point 0 0))))
    (make-polyline points)
    (length points)))
 ("6 make-polygon argument"
  (let ((points (list (make-point 0 0) (make-point 1 0) (make-point 2 0) (make-point 0 2))))
    (make-polygon points)
    (length points)))
 ("7 circle contains" (loop for x in '(1 1.01 1.1 1.5 1.7)
                            collect (region-contains-position-p (geo-circle 0 0 1) x 0)))
 ("7 large circle contains" (loop for x in '(100 100.01 100.1 101)
                                  collect (region-contains-position-p (geo-circle 0 0 100) x 0)))
 ("8 crossing ellipses contain"
  (list (region-contains-region-p (make-ellipse* 0 0 7 0 0 3.5) (make-ellipse* 0 -1 -4 1 -2.5 7))
        (region-contains-region-p (make-ellipse* 0 -1 -4 1 -2.5 7) (make-ellipse* 0 0 7 0 0 3.5))))
 ("10 crossing ellipses" (region-intersection (geo-circle 0 0 2) (geo-circle 2 0 2)))
 ("10 tangent nested ellipses"
  (region-intersection (make-ellipse* 0 0 1 0 0 1/2) (geo-circle 0 0 1)))
 ("10 commuted intersections equal"
  (region-equal (region-intersection (geo-circle 0 0 2) (geo-circle 2 0 2))
                (region-intersection (geo-circle 2 0 2) (geo-circle 0 0 2))))
 ("10 equal ellipses" (region-equal (geo-circle 0 0 2) (geo-circle 0 0 2)))
 ("11 disjoint ellipses" (region-intersection (geo-circle 0 0 1) (geo-circle 9 0 1)))
 ("11 disjoint ellipses intersect"
  (region-intersects-region-p (geo-circle 0 0 1) (geo-circle 9 0 1)))
 ("11 disjoint boxes that touch"
  (region-intersection (geo-circle 0 0 1) (make-polygon* '(5 5 6 5 5 6))))
 ("12 collinear radii" (make-ellipse* 0 0 1 0 1 0))
 ("12 zero radii" (make-ellipse* 0 0 0 0 0 0))
 ("12 one zero radius" (make-ellipse* 0 0 1 0 0 0))
 ("12 collinear radii of an arc" (make-elliptical-arc* 0 0 1 0 1 0))
 ("12 condition" (not (null (find-class 'ellipse-not-well-defined nil))))
 ("13 rectangles sharing an edge" (region-intersection (geo-rect 0 0 1 1) (geo-rect 1 0 2 1)))
 ("13 rectangles sharing an edge intersect"
  (region-intersects-region-p (geo-rect 0 0 1 1) (geo-rect 1 0 2 1)))
 ("13 rectangles sharing a corner intersect"
  (region-intersects-region-p (geo-rect 0 0 1 1) (geo-rect 1 1 2 2)))
 ("13 rectangle and polygon sharing an edge intersect"
  (region-intersects-region-p (geo-rect 0 0 1 1) (make-polygon* '(1 0 2 0 1 1))))
 ("13 overlapping rectangles intersect"
  (region-intersects-region-p (geo-rect 0 0 2 2) (geo-rect 1 1 3 3)))
 ("13 empty rectangle" (geo-rect 1 1 1 2))
 ("14 normalize lines" (region-set-regions (region-union (geo-line 0 0 1 0) (geo-line 5 0 6 1))
                                           :normalize :x-banding))
 ("14 normalize ellipse and rectangle"
  (region-set-regions (region-union (geo-circle 0 0 1) (geo-rect 5 5 6 6)) :normalize :x-banding))
 ("14 normalize a line" (region-set-regions (geo-line 0 0 1 0) :normalize :x-banding))
 ("14 condition" (not (null (find-class 'region-set-not-rectangular nil))))
 ("15 slice" (geo-slice 0 (/ pi 4)))
 ("15 slice, y times 2"
  (transform-region (make-scaling-transformation 1 2) (geo-slice 0 (/ pi 4))))
 ("15 slice, y negated"
  (transform-region (make-scaling-transformation 1 -1) (geo-slice 0 (/ pi 4))))
 ("15 slice, quarter turn"
  (transform-region (make-rotation-transformation (/ pi 2)) (geo-slice 0 (/ pi 4))))
 ("16 slice box" (bounding-rectangle* (geo-slice 0 (/ pi 4))))
 ("16 slanted slice box"
  (bounding-rectangle* (make-ellipse* 0 0 1 2 -3.5 3 :start-angle 1.178 :end-angle 1.5707)))
 ("16 slanted ellipse box" (bounding-rectangle* (make-ellipse* 0 0 1 2 -3.5 3)))
 ("17 line across a slice"
  (region-intersection (geo-line -3 -1 3 -1) (geo-slice (/ pi 4) (* 3 (/ pi 4)))))
 ("17 slice contains above and below"
  (list (region-contains-position-p (geo-slice (/ pi 4) (* 3 (/ pi 4))) 0 -1)
        (region-contains-position-p (geo-slice (/ pi 4) (* 3 (/ pi 4))) 0 1)))
 ("18 equal slices" (region-equal (geo-slice 0 (/ pi 4)) (geo-slice (- pi pi) (/ pi 4))))
 ("18 different slices" (region-equal (geo-slice 0 (/ pi 4)) (geo-slice 0 (/ pi 3))))
 ("18 slice and ellipse" (region-equal (geo-slice 0 (/ pi 4)) (geo-circle 0 0 4)))
 ("19 quarter turn" (geo-classes (make-rotation-transformation (/ pi 2))))
 ("19 quarter turn image" (geo-image (make-rotation-transformation (/ pi 2))))
 ("19 half turn" (geo-classes (make-rotation-transformation pi)))
 ("19 rotation by 2.1" (geo-classes (make-rotation-transformation 2.1)))
 ("19 rotation by 2.1d0" (geo-classes (make-rotation-transformation 2.1d0)))
 ("19 rotation by 2.1 image" (geo-image (make-rotation-transformation 2.1)))
 ("19 rotations are rigid"
  (loop for i from 1 to 24
        collect (rigid-transformation-p (make-rotation-transformation (* i 0.26179938)))))
 ("19 rotations undone are the identity"
  (loop for i from 1 to 24
        for rotation = (make-rotation-transformation (* i 0.26179938))
        collect (transformation-equal +identity-transformation+
                                      (compose-transformations
                                       rotation (invert-transformation rotation)))))
 ("19 equal to the identity within"
  (loop for d in '(1e-3 1e-4 1e-5 1e-6 2e-7 1e-7)
        collect (transformation-equal +identity-transformation+
                                      (make-scaling-transformation (+ 1 d) 1))))
 ("19 translations equal within"
  (loop for d in '(1e-3 1e-4 1e-5 1e-6 1e-7)
        collect (transformation-equal +identity-transformation+
                                      (make-translation-transformation d 0))))
 ("19 shear is rectilinear within"
  (loop for d in '(1e-3 1e-4 1e-5 1e-6 1e-7)
        collect (rectilinear-transformation-p (make-transformation 1 d 0 1 0 0))))
 ("20 rectangle through a shear" (transform-rectangle* (make-transformation 1 1 0 1 0 0) 0 1 2 3)))
