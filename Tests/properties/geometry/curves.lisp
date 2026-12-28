(cl:in-package #:clim-properties)

;;; Whether a position lies on an arc or a Bezier curve, or in a bezigon

(defun geometry-arc-position (arguments angle scale)
  "The position in the direction ANGLE from the center, SCALE times as far away as the outline."
  (destructuring-bind (cx cy r1dx r1dy r2dx r2dy start end) arguments
    (declare (ignore start end))
    (let ((dx (cos angle)) (dy (- (sin angle))))
      (multiple-value-bind (u v)
          (geometry-model-apply (geometry-model-inverse (list r1dx r2dx r1dy r2dy 0 0)) dx dy)
        (let ((distance (/ scale (sqrt (+ (* u u) (* v v))))))
          (values (+ cx (* distance dx)) (+ cy (* distance dy))))))))

(defun geometry-angle-in-slice-p (angle start end)
  (or (null start)
      (< (mod (- angle start) (* 2 pi)) (mod (- end start) (* 2 pi)))))

(defproperty geometry.membership.elliptical-arc
    ((ellipse (frequency (1 (gen-geometry-full-ellipse)) (2 (gen-geometry-slice))))
     (step (gen-integer-in 0 47))
     (scale (gen-member 0 1/2 9/10 99/100 101/100 11/10 3/2 2))
     (transformation (gen-invertible-transformation)))
    (:suite :mcclim.properties.geometry)
  (let ((arc (apply #'make-elliptical-arc*
                    (append (subseq ellipse 1 7)
                            (list :start-angle (eighth ellipse) :end-angle (ninth ellipse)))))
        (matrix (geometry-model-matrix transformation))
        (angle (* (+ step 1/2) (/ pi 24))))
    (unless (eq arc +nowhere+)
      (let ((image (transform-region (realize transformation) arc))
            (inside (geometry-angle-in-slice-p angle (eighth ellipse) (ninth ellipse))))
        (flet ((check (angle scale expected)
                 (multiple-value-bind (x y) (geometry-arc-position (rest ellipse) angle scale)
                   (holds (eq expected (geometry-member-p arc x y)))
                   (multiple-value-bind (x y) (geometry-model-apply matrix x y)
                     (holds (eq expected (geometry-member-p image x y)))))))
          (check angle 1 inside)
          (check angle scale nil)
          (when (eighth ellipse)
            (check (eighth ellipse) 1 t)
            (check (ninth ellipse) 1 t)))))))

(defproperty geometry.membership.almost-flat-arcs-have-an-answer
    ((exponents (tuple (gen-integer-in 0 14) (gen-integer-in 0 30)))
     (part (gen-boolean)) (turned (gen-boolean))
     (x (gen-geometry-near-coordinate)) (y (gen-geometry-near-coordinate)))
    (:suite :mcclim.properties.geometry)
  (let* ((long (expt 10f0 (first exponents))) (short (expt 10f0 (- (second exponents))))
         (radii (if turned (list long long short (- short)) (list long 0f0 0f0 short)))
         (arc (apply #'make-elliptical-arc* 0 0
                     (append radii (when part '(:start-angle 0 :end-angle 1))))))
    (geometry-member-p arc x y)
    (geometry-member-p arc (first radii) (second radii))
    (holds (not (geometry-member-p arc (* 2 long) (* 3 long))))))

(defun gen-geometry-curve ()
  (generator (tuple (gen-geometry-near-coordinate) (gen-geometry-near-coordinate)
                    (gen-geometry-near-coordinate) (gen-geometry-near-coordinate)
                    (gen-geometry-near-coordinate) (gen-geometry-near-coordinate))))

(defun gen-geometry-curves ()
  "The positions after the first of a composite curve, three for each segment."
  (generator (map #'cons (gen-geometry-curve) (list (gen-geometry-curve) :max-length 2))))

(defun geometry-curve-segments (curves closed)
  (let ((start '(0 0)))
    (loop for ((x1 y1 x2 y2 x3 y3) . others) on curves
          for end = (if (and closed (null others)) '(0 0) (list x3 y3))
          collect (list start (list x1 y1) (list x2 y2) end)
          do (setf start end))))

(defun geometry-curve-coordinates (segments)
  (list* 0 0 (loop for (nil . points) in segments
                   append (reduce #'append points))))

(defun geometry-curve-position (segment time)
  (let ((rest (- 1 time)))
    (flet ((mix (part)
             (destructuring-bind (a b c d) (mapcar part segment)
               (+ (* rest rest rest a) (* 3 rest rest time b)
                  (* 3 rest time time c) (* time time time d)))))
      (list (mix #'first) (mix #'second)))))

(defun geometry-curve-vertices (segments pieces)
  (loop for segment in segments
        append (loop for i below pieces
                     collect (geometry-curve-position segment (/ i (float pieces 1d0))))
          into vertices
        finally (return (append vertices (list (fourth segment))))))

(defun geometry-distance-to-edge (x y a b)
  (let* ((dx (- (first b) (first a))) (dy (- (second b) (second a)))
         (px (- x (first a))) (py (- y (second a)))
         (square (+ (* dx dx) (* dy dy)))
         (part (if (zerop square)
                   0
                   (max 0 (min 1 (/ (+ (* px dx) (* py dy)) square))))))
    (sqrt (+ (expt (- px (* part dx)) 2) (expt (- py (* part dy)) 2)))))

(defun geometry-odd-crossings-p (x y edges)
  (oddp (loop for ((x1 y1) (x2 y2)) in edges
              count (and (not (eq (> y1 y) (> y2 y)))
                         (< x (+ x1 (* (- x2 x1) (/ (- y y1) (- y2 y1)))))))))

(defun geometry-check-curves (curves region segments transformation closed)
  "Compare REGION with SEGMENTS cut into short lines, away from them and exactly on the curve."
  (classify (length curves))
  (let* ((matrix (geometry-model-matrix transformation))
         (image (transform-region (realize transformation) region))
         (vertices (geometry-curve-vertices segments 64))
         (edges (mapcar #'list vertices (rest vertices))))
    (flet ((check (x y expected)
             (holds (eq expected (geometry-member-p region x y)))
             (multiple-value-bind (x y) (geometry-model-apply matrix x y)
               (holds (eq expected (geometry-member-p image x y))))))
      (dolist (segment segments)
        (dolist (time '(0 1/8 1/3 1/2 3/4 1))
          (destructuring-bind (x y) (geometry-curve-position segment time)
            (check x y t))))
      (loop for x from -9/2 to 9/2
            do (loop for y from -9/2 to 9/2
                     when (loop for (a b) in edges
                                always (< 1/20 (geometry-distance-to-edge x y a b)))
                       do (check x y (and closed (geometry-odd-crossings-p x y edges))))))))

(defproperty geometry.membership.polybezier
    ((curves (gen-geometry-curves)) (transformation (gen-invertible-transformation)))
    (:suite :mcclim.properties.geometry)
  (let ((segments (geometry-curve-segments curves nil)))
    (geometry-check-curves curves
                           (climi::make-polybezier* (geometry-curve-coordinates segments))
                           segments transformation nil)))

(defproperty geometry.membership.bezigon
    ((curves (gen-geometry-curves)) (transformation (gen-invertible-transformation)))
    (:suite :mcclim.properties.geometry)
  (let ((segments (geometry-curve-segments curves t)))
    (geometry-check-curves curves
                           (climi::make-bezigon* (geometry-curve-coordinates segments))
                           segments transformation t)))

(defclass geometry-plain-rectangle (rectangle)
  ((edges :initarg :edges :reader geometry-plain-edges))
  (:documentation "A rectangle that has only the edges, as an application may define it."))

(defmethod rectangle-edges* ((rectangle geometry-plain-rectangle))
  (values-list (geometry-plain-edges rectangle)))

(defproperty geometry.membership.rectangle-of-an-application
    ((rectangle (gen-geometry-near-rectangle))
     (x (gen-geometry-near-coordinate)) (y (gen-geometry-near-coordinate)))
    (:suite :mcclim.properties.geometry)
  (destructuring-bind (left top width height) (rest rectangle)
    (let ((region (make-instance 'geometry-plain-rectangle
                                 :edges (list left top (+ left width) (+ top height)))))
      (holds (eq (and (<= left x (+ left width)) (<= top y (+ top height)))
                 (geometry-member-p region x y)))
      (holds (geometry-member-p region left top))
      (holds (geometry-member-p region (+ left width) (+ top height))))))
