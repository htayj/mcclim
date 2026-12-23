(cl:in-package #:clim-properties)

(defun geometry-box (region)
  (multiple-value-list (bounding-rectangle* region)))

(defun geometry-box-holds-p (box x y &optional (slack 0))
  (destructuring-bind (left top right bottom) box
    (and (<= (- left slack) x (+ right slack)) (<= (- top slack) y (+ bottom slack)))))

(defproperty geometry.bounds.vertices-are-tight
    ((shape (frequency (1 (gen-point)) (2 (gen-line)) (2 (gen-rectangle)) (2 (gen-polyline))
                       (2 (gen-simple-polygon)) (2 (gen-rectangle-set))))
     (transformation (gen-transformation)))
    (:suite :mcclim.properties.geometry)
  (classify (first shape))
  (let ((region (realize shape)))
    (when (eq region +nowhere+) (discard))
    (flet ((check (descriptor region)
             (holds (equalp (multiple-value-list
                             (geometry-extent (geometry-model-corners descriptor)))
                            (geometry-box region)))))
      (check shape region)
      (check (list :transform transformation shape)
             (transform-region (realize transformation) region)))))

(defproperty geometry.bounds.arbitrary-polygon-is-tight
    ((polygon (gen-polygon)))
    (:suite :mcclim.properties.geometry)
  (let ((region (realize polygon))
        (vertices (rest polygon)))
    (when (or (eq region +nowhere+) (not (simple-polygon-p vertices)))
      (discard))
    (holds (equalp (multiple-value-list (geometry-extent vertices)) (geometry-box region)))))

(defun geometry-ellipse-points (ellipse)
  "Points of the outline, and the center of a slice."
  (destructuring-bind (cx cy r1dx r1dy r2dx r2dy start end) (rest ellipse)
    (append
     (when start (list (list cx cy)))
     (loop for step below 720
           for angle = (* step (/ pi 360))
           for dx = (+ (* r1dx (cos angle)) (* r2dx (sin angle)))
           for dy = (+ (* r1dy (cos angle)) (* r2dy (sin angle)))
           when (or (null start)
                    (eq :in (geometry-model-sector start end dx dy)))
             collect (list (+ cx dx) (+ cy dy))))))

(defun geometry-check-ellipse-box (ellipse)
  (let* ((points (geometry-ellipse-points ellipse))
         (box (geometry-box (realize ellipse)))
         (size (reduce #'max (mapcar #'abs (subseq (rest ellipse) 2 6)))))
    (loop for (x y) in points
          do (holds (geometry-box-holds-p box x y (* size 1d-4))))
    (multiple-value-bind (left top right bottom) (geometry-extent points)
      (loop for side in box
            for sampled in (list left top right bottom)
            do (holds (< (abs (- side sampled)) (* size 3/100))
                      "the side at ~S is loose" side)))))

(defproperty geometry.bounds.ellipse
    ((ellipse (gen-geometry-full-ellipse)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-ellipse-box ellipse))

(defproperty geometry.bounds.slice
    ((ellipse (gen-geometry-slice)))
    (:suite :mcclim.properties.geometry
     :known-failure "the bounding rectangle of a slanted pie slice misses its extremes")
  (geometry-check-ellipse-box ellipse))

(defun geometry-check-expression-box (expression)
  (let ((region (realize expression)))
    (unless (or (eq region +nowhere+)
                (typep region 'climi::standard-region-complement))
      (let ((box (geometry-box region)))
        (destructuring-bind (left top right bottom) box
          (holds (<= left right))
          (holds (<= top bottom)))
        (loop for (x y) in (geometry-lattice expression)
              when (eq :in (geometry-model-member expression x y))
                do (holds (geometry-box-holds-p box x y 1d-5)))))))

(defproperty geometry.bounds.contain-rectangle-expressions
    ((expression (gen-geometry-expression #'gen-geometry-near-rectangle 4
                                          #'gen-rectilinear-transformation)))
    (:suite :mcclim.properties.geometry :cost :stateful)
  (geometry-check-expression-box expression))

(defproperty geometry.bounds.contain-area-expressions
    ((expression (gen-geometry-expression #'gen-geometry-unsliced-area 2
                                          #'gen-invertible-transformation)))
    (:suite :mcclim.properties.geometry :cost :stateful :max-size 10)
  (geometry-check-expression-box expression))

(defproperty geometry.bounds.accessors-agree
    ((shape (frequency (1 (gen-point)) (2 (gen-line)) (2 (gen-rectangle)) (2 (gen-polyline))
                       (2 (gen-polygon)) (2 (gen-rectangle-set)) (2 (gen-ellipse)))))
    (:suite :mcclim.properties.geometry)
  (let ((region (realize shape)))
    (when (eq region +nowhere+) (discard))
    (destructuring-bind (left top right bottom) (geometry-box region)
      (geometry-values= (left top) (bounding-rectangle-position region))
      (geometry-values= ((- right left) (- bottom top)) (bounding-rectangle-size region))
      (holds (= left (bounding-rectangle-min-x region)))
      (holds (= top (bounding-rectangle-min-y region)))
      (holds (= right (bounding-rectangle-max-x region)))
      (holds (= bottom (bounding-rectangle-max-y region)))
      (holds (= (- right left) (bounding-rectangle-width region)))
      (holds (= (- bottom top) (bounding-rectangle-height region)))
      (with-bounding-rectangle* (x1 y1 x2 y2) region
        (holds (equalp (list x1 y1 x2 y2) (list left top right bottom))))
      (let ((rectangle (bounding-rectangle region)))
        (holds (rectanglep rectangle))
        (geometry-values= (left top right bottom) (rectangle-edges* rectangle))
        (geometry-values= ((- right left) (- bottom top)) (rectangle-size rectangle))
        (geometry-values= (left top) (point-position (rectangle-min-point rectangle)))
        (geometry-values= (right bottom) (point-position (rectangle-max-point rectangle)))))))

(defproperty geometry.bounds.degenerate-rectangle
    ((rectangle (gen-degenerate-rectangle)))
    (:suite :mcclim.properties.geometry)
  (destructuring-bind (x y width height) (rest rectangle)
    (holds (eq +nowhere+ (realize rectangle)))
    (geometry-values= (x y (+ x width) (+ y height))
      (rectangle-edges* (make-bounding-rectangle (+ x width) (+ y height) x y)))))

;;; Space requirements

(define-descriptor :space (min-width width max-width min-height height max-height)
  :valid (and (<= 0 min-width width max-width) (<= 0 min-height height max-height))
  :realize (make-space-requirement
            :min-width min-width :width width :max-width max-width
            :min-height min-height :height height :max-height max-height))

(define-generator gen-geometry-space () (kind-predicate :space)
  (map (lambda (a b c d e f) (list :space a (+ a b) (+ a b c) d (+ d e) (+ d e f)))
       (gen-natural) (gen-natural) (gen-natural) (gen-natural) (gen-natural) (gen-natural)))

(defun geometry-space-components (requirement)
  (multiple-value-bind (width min-width max-width height min-height max-height)
      (space-requirement-components requirement)
    (list min-width width max-width min-height height max-height)))

(defproperty geometry.space.components-are-ordered
    ((space (gen-geometry-space))
     (loose (tuple (gen-natural) (gen-natural) (gen-natural)
                   (gen-natural) (gen-natural) (gen-natural))))
    (:suite :mcclim.properties.geometry)
  (holds (equal (rest space) (geometry-space-components (realize space))))
  (destructuring-bind (min-width width max-width min-height height max-height)
      (geometry-space-components (realize (cons :space loose)))
    (holds (<= 0 min-width width max-width))
    (holds (<= 0 min-height height max-height))))

(defproperty geometry.space.sum-is-commutative-and-associative
    ((a (gen-geometry-space)) (b (gen-geometry-space)) (c (gen-geometry-space)))
    (:suite :mcclim.properties.geometry)
  (let ((expected (mapcar #'+ (rest a) (rest b)))
        (a (realize a)) (b (realize b)) (c (realize c)))
    (flet ((sum (a b) (space-requirement-combine #'+ a b)))
      (holds (equal expected (geometry-space-components (sum a b))))
      (holds (climi::space-requirement-equal (sum a b) (sum b a)))
      (holds (climi::space-requirement-equal (sum a (sum b c)) (sum (sum a b) c)))
      (holds (climi::space-requirement-equal (sum a b) (space-requirement+ a b))))))

(defproperty geometry.space.keyword-sum-matches-sum
    ((a (gen-geometry-space)) (b (gen-geometry-space)))
    (:suite :mcclim.properties.geometry)
  (destructuring-bind (min-width width max-width min-height height max-height) (rest b)
    (holds (climi::space-requirement-equal
            (space-requirement+ (realize a) (realize b))
            (space-requirement+* (realize a)
                                 :width width :min-width min-width :max-width max-width
                                 :height height :min-height min-height
                                 :max-height max-height)))))
