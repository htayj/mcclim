(take-results)

(defun region-samples (region)
  (let ((rows '()))
    (dotimes (y 8 (reverse rows))
      (push (let ((row (make-string 16)))
              (dotimes (x 16 row)
                (setf (char row x)
                      (if (region-contains-position-p region (+ (* 2 x) 1/2) (+ (* 2 y) 1/2))
                          #\1 #\0))))
            rows))))

(defun region-summary (region)
  (cond ((eq region +nowhere+) :nowhere)
        ((eq region +everywhere+) :everywhere)
        ((pointp region)
         (list :point (point-x region) (point-y region)))
        ((linep region)
         (list :line
               (multiple-value-list (line-start-point* region))
               (multiple-value-list (line-end-point* region))))
        ((or (areap region) (region-set-p region))
         (list :area
               (multiple-value-list (bounding-rectangle* region))
               (region-samples region)))
        (t (list :other (multiple-value-list (bounding-rectangle* region))))))

(defvar *regions*
  (list (cons :a (make-rectangle* 0 0 10 10))
        (cons :b (make-rectangle* 4 4 16 14))
        (cons :far (make-rectangle* 20 0 30 10))
        (cons :inner (make-rectangle* 2 2 6 6))
        (cons :edge (make-rectangle* 10 0 20 10))
        (cons :triangle (make-polygon* '(0 0 16 0 0 16)))
        (cons :circle (make-ellipse* 8 8 6 0 0 6))
        (cons :line (make-line* 0 0 10 10))
        (cons :point (make-point 5 5))
        (cons :nowhere +nowhere+)
        (cons :everywhere +everywhere+)))

(defun region-named (name) (cdr (assoc name *regions*)))

(dolist (pair '((:a :a) (:a :b) (:a :far) (:a :inner) (:inner :a) (:a :edge)
                (:a :line) (:a :point) (:a :nowhere) (:nowhere :a)
                (:a :everywhere) (:everywhere :a) (:triangle :circle)
                (:line :point) (:point :point)))
  (let ((one (region-named (first pair)))
        (two (region-named (second pair))))
    (flet ((name (operation) (name-of "region" operation (first pair) (second pair))))
      (probe (name "equal") (truth (region-equal one two)))
      (probe (name "contains") (truth (region-contains-region-p one two)))
      (probe (name "intersects") (truth (region-intersects-region-p one two))))))

(dolist (pair '((:a :a) (:a :b) (:a :far) (:a :inner) (:inner :a) (:a :edge)
                (:a :point) (:a :line) (:a :nowhere) (:a :everywhere)))
  (let ((one (region-named (first pair)))
        (two (region-named (second pair))))
    (flet ((name (operation) (name-of "region" operation (first pair) (second pair))))
      (probe (name "union") (region-summary (region-union one two)))
      (probe (name "intersection") (region-summary (region-intersection one two)))
      (probe (name "difference") (region-summary (region-difference one two))))))

(dolist (entry *regions*)
  (let ((region (cdr entry)))
    (probe (name-of "region.kind" (car entry))
      (list (truth (regionp region)) (truth (pathp region)) (truth (areap region))
            (truth (region-set-p region)) (truth (rectanglep region))))
    (unless (member (car entry) '(:nowhere :everywhere))
      (probe (name-of "region.bounds" (car entry)) (bounding-rectangle* region)))))

(dolist (point '((0 0) (10 10) (5 5) (10 5) (11 5) (-1 0)))
  (probe (name-of "region.contains-position.a" (first point) (second point))
    (truth (region-contains-position-p (region-named :a) (first point) (second point)))))

(probe "region.rectangle.reversed-corners"
  (bounding-rectangle* (make-rectangle* 10 20 0 5)))
(probe "region.rectangle.size"
  (list (rectangle-width (region-named :b)) (rectangle-height (region-named :b))))
(probe "region.rectangle.degenerate"
  (region-summary (make-rectangle* 5 5 5 9)))
(probe "region.bounding.degenerate"
  (bounding-rectangle* (make-bounding-rectangle 5 5 5 9)))
(probe "region.set.count"
  (length (region-set-regions (region-union (region-named :a) (region-named :far)))))
(probe "region.set.normalize.x"
  (mapcar #'region-summary
          (region-set-regions (region-union (region-named :a) (region-named :b))
                              :normalize :x-banding)))
(probe "region.set.normalize.y"
  (mapcar #'region-summary
          (region-set-regions (region-union (region-named :a) (region-named :b))
                              :normalize :y-banding)))
(probe "region.polygon.points"
  (let ((points '()))
    (map-over-polygon-coordinates #'(lambda (x y) (push (list x y) points))
                                  (region-named :triangle))
    (reverse points)))
(probe "region.polygon.segments"
  (let ((segments '()))
    (map-over-polygon-segments #'(lambda (x1 y1 x2 y2) (push (list x1 y1 x2 y2) segments))
                               (region-named :triangle))
    (reverse segments)))
(probe "region.rectangle.segments"
  (let ((segments '()))
    (map-over-polygon-segments #'(lambda (x1 y1 x2 y2) (push (list x1 y1 x2 y2) segments))
                               (region-named :b))
    (reverse segments)))
(probe "region.polyline.closed"
  (truth (polyline-closed (make-polyline* '(0 0 5 5 0 5) :closed t))))
(probe "region.ellipse.center" (ellipse-center-point* (region-named :circle)))
(probe "region.ellipse.radii" (ellipse-radii (region-named :circle)))
(probe "region.ellipse.angles"
  (list (ellipse-start-angle (region-named :circle)) (ellipse-end-angle (region-named :circle))))
(probe "region.arc.angles"
  (let ((arc (make-elliptical-arc* 0 0 5 0 0 5 :start-angle 0 :end-angle 1)))
    (list (ellipse-start-angle arc) (ellipse-end-angle arc))))
(probe "region.circle.contains-corner"
  (truth (region-contains-position-p (region-named :circle) 3 3)))

(take-results)
