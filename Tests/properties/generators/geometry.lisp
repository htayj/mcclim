(cl:in-package #:clim-properties)

;;; Exact plane geometry on (x y) pairs

(defun cross (o a b)
  (- (* (- (first a) (first o)) (- (second b) (second o)))
     (* (- (second a) (second o)) (- (first b) (first o)))))

(defun collinear-p (points)
  (destructuring-bind (a &optional b &rest others) points
    (or (null b) (every (lambda (point) (zerop (cross a b point))) others))))

(defun strictly-convex-p (points)
  (let ((turns (loop for (a b c) on (append points (subseq points 0 2))
                     while c
                     collect (signum (cross a b c)))))
    (and (or (every #'plusp turns) (every #'minusp turns))
         (simple-polygon-p points))))

(defun point-on-segment-p (p a b)
  (and (zerop (cross a b p))
       (<= (min (first a) (first b)) (first p) (max (first a) (first b)))
       (<= (min (second a) (second b)) (second p) (max (second a) (second b)))))

(defun segments-meet-p (a b c d)
  (or (point-on-segment-p a c d) (point-on-segment-p b c d)
      (point-on-segment-p c a b) (point-on-segment-p d a b)
      (and (minusp (* (cross a b c) (cross a b d)))
           (minusp (* (cross c d a) (cross c d b))))))

(defun simple-polygon-p (points)
  "True if edges meet only at the vertex shared by neighbours."
  (let* ((count (length points))
         (points (coerce points 'vector)))
    (flet ((vertex (index) (aref points (mod index count))))
      (and (>= count 3)
           (loop for i below count
                 never (or (equal (vertex i) (vertex (1+ i)))
                           (point-on-segment-p (vertex (+ i 2)) (vertex i) (vertex (1+ i)))
                           (point-on-segment-p (vertex i) (vertex (1+ i)) (vertex (+ i 2)))))
           (loop for i below count
                 never (loop for j from (+ i 2) below count
                             thereis (and (/= (mod (1+ j) count) i)
                                          (segments-meet-p
                                           (vertex i) (vertex (1+ i))
                                           (vertex j) (vertex (1+ j))))))))))

(defun convex-hull (points)
  "The strict hull of POINTS, counterclockwise in a y-up plane."
  (let ((sorted (sort (remove-duplicates points :test #'equal)
                      (lambda (a b)
                        (or (< (first a) (first b))
                            (and (= (first a) (first b)) (< (second a) (second b))))))))
    (flet ((chain-of (points)
             (let ((chain '()))
               (dolist (point points (nreverse (rest chain)))
                 (loop while (and (rest chain)
                                  (<= (cross (second chain) (first chain) point) 0))
                       do (pop chain))
                 (push point chain)))))
      (append (chain-of sorted) (chain-of (reverse sorted))))))

(defun star-order (points)
  "Order POINTS by angle around their centroid, keeping the farthest of those at
one angle, which gives a simple polygon unless all points are collinear."
  (let* ((points (remove-duplicates points :test #'equal))
         (count (length points))
         (center (list (/ (reduce #'+ points :key #'first) count)
                       (/ (reduce #'+ points :key #'second) count))))
    (labels ((lower-half-p (p)
               (or (< (second p) (second center))
                   (and (= (second p) (second center)) (< (first p) (first center)))))
             (distance (p)
               (+ (expt (- (first p) (first center)) 2)
                  (expt (- (second p) (second center)) 2)))
             (same-angle-p (a b)
               (and (eq (lower-half-p a) (lower-half-p b))
                    (zerop (cross center a b))))
             (before-p (a b)
               (cond ((not (eq (lower-half-p a) (lower-half-p b))) (lower-half-p b))
                     ((same-angle-p a b) (> (distance a) (distance b)))
                     (t (plusp (cross center a b))))))
      (remove-duplicates (sort (remove center points :test #'equal) #'before-p)
                         :test #'same-angle-p :from-end t))))

;;; Coordinates

(define-generator gen-coordinate () #'integerp
  (integer))

(define-generator gen-rational-coordinate () #'rationalp
  (gen-rational))

(define-generator gen-float-coordinate () (lambda (value) (typep value 'double-float))
  (gen-float))

(defun gen-extent ()
  (generator (map #'1+ (gen-natural))))

;;; Regions. The keyword COORDINATE is a function that returns a generator.

(defun coordinates-p (&rest values)
  (every #'realp values))

(defun vertices-p (vertices)
  (every (lambda (vertex) (and (= (length vertex) 2) (apply #'coordinates-p vertex)))
         vertices))

(define-descriptor :point (x y)
  :valid (coordinates-p x y)
  :realize (make-point x y))

(define-descriptor :rect (x y width height)
  :valid (and (coordinates-p x y width height) (>= width 0) (>= height 0))
  :realize (make-rectangle* x y (+ x width) (+ y height)))

(define-descriptor :line (x1 y1 x2 y2)
  :valid (coordinates-p x1 y1 x2 y2)
  :realize (make-line* x1 y1 x2 y2))

(define-descriptor :polygon (&rest vertices)
  :valid (and (>= (length vertices) 3) (vertices-p vertices))
  :realize (make-polygon* (alexandria:flatten vertices)))

(define-descriptor :polyline (closed &rest vertices)
  :valid (and (typep closed 'boolean) (>= (length vertices) 2) (vertices-p vertices))
  :realize (make-polyline* (alexandria:flatten vertices) :closed closed))

(define-descriptor :ellipse (cx cy r1dx r1dy r2dx r2dy start end)
  :valid (and (coordinates-p cx cy r1dx r1dy r2dx r2dy)
              (/= 0 (- (* r1dx r2dy) (* r1dy r2dx)))
              (or (and (null start) (null end))
                  (and (<= 0 start) (< start (* 2 pi))
                       (<= 0 end) (< end (* 2 pi)))))
  :realize (make-ellipse* cx cy r1dx r1dy r2dx r2dy :start-angle start :end-angle end))

(define-descriptor :rectangle-set (&rest rectangles)
  :valid (and rectangles (every #'proper-rectangle-p rectangles))
  :realize (reduce #'region-union (mapcar #'realize rectangles)))

(define-descriptor :union (a b)
  :valid (and (region-descriptor-p a) (region-descriptor-p b))
  :realize (region-union (realize a) (realize b)))

(define-descriptor :intersection (a b)
  :valid (and (region-descriptor-p a) (region-descriptor-p b))
  :realize (region-intersection (realize a) (realize b)))

(define-descriptor :difference (a b)
  :valid (and (region-descriptor-p a) (region-descriptor-p b))
  :realize (region-difference (realize a) (realize b)))

(define-descriptor :transform (transformation region)
  :valid (and (transformation-descriptor-p transformation) (region-descriptor-p region))
  :realize (transform-region (realize transformation) (realize region)))

(defun region-descriptor-p (descriptor)
  (descriptor-kind-p descriptor :point :rect :line :polygon :polyline :ellipse
                     :rectangle-set :union :intersection :difference :transform))

(defun proper-rectangle-p (descriptor)
  (and (descriptor-kind-p descriptor :rect)
       (plusp (fourth descriptor))
       (plusp (fifth descriptor))))

(defun kind-predicate (&rest kinds)
  (lambda (descriptor) (apply #'descriptor-kind-p descriptor kinds)))

(define-generator gen-point (&key (coordinate #'gen-coordinate)) (kind-predicate :point)
  (tuple :point (funcall coordinate) (funcall coordinate)))

(define-generator gen-rectangle (&key (coordinate #'gen-coordinate)) #'proper-rectangle-p
  (tuple :rect (funcall coordinate) (funcall coordinate) (gen-extent) (gen-extent)))

(define-generator gen-degenerate-rectangle (&key (coordinate #'gen-coordinate))
    (lambda (value)
      (and (descriptor-kind-p value :rect)
           (zerop (* (fourth value) (fifth value)))))
  (map (lambda (x y extent shape)
         (list :rect x y
               (if (eq shape :vertical) 0 extent)
               (if (eq shape :horizontal) 0 extent)))
       (funcall coordinate) (funcall coordinate) (gen-natural)
       (gen-member :horizontal :vertical)))

(define-generator gen-line (&key (coordinate #'gen-coordinate)) (kind-predicate :line)
  (tuple :line (funcall coordinate) (funcall coordinate)
         (funcall coordinate) (funcall coordinate)))

(defun gen-vertex (coordinate)
  (generator (tuple (funcall coordinate) (funcall coordinate))))

(define-generator gen-polygon (&key (coordinate #'gen-coordinate)) (kind-predicate :polygon)
  (map (lambda (a b c others) (list* :polygon a b c others))
       (gen-vertex coordinate) (gen-vertex coordinate) (gen-vertex coordinate)
       (list (gen-vertex coordinate) :max-length 4)))

(defun gen-spanning-points (coordinate)
  "Three points that are not collinear and up to four more."
  (generator
   (map (lambda (corner width slant height others)
          (destructuring-bind (x y) corner
            (list* corner (list (+ x width) y) (list (+ x slant) (+ y height)) others)))
        (gen-vertex coordinate) (gen-extent) (integer) (gen-extent)
        (list (gen-vertex coordinate) :max-length 4))))

(define-generator gen-convex-polygon (&key (coordinate #'gen-coordinate))
    (lambda (value)
      (and (descriptor-kind-p value :polygon) (strictly-convex-p (rest value))))
  (map (lambda (points) (cons :polygon (convex-hull points)))
       (gen-spanning-points coordinate)))

(define-generator gen-simple-polygon (&key (coordinate #'gen-coordinate))
    (lambda (value)
      (and (descriptor-kind-p value :polygon) (simple-polygon-p (rest value))))
  (map (lambda (points) (cons :polygon (star-order points)))
       (gen-spanning-points coordinate)))

(define-generator gen-polyline (&key (coordinate #'gen-coordinate) (closed (gen-boolean)))
    (lambda (value)
      (and (descriptor-kind-p value :polyline) (not (equal (third value) (fourth value)))))
  (map (lambda (closed start dx dy others)
         (destructuring-bind (x y) start
           (list* :polyline closed start (list (+ x dx) (+ y dy)) others)))
       closed
       (gen-vertex coordinate) (gen-extent) (integer)
       (list (gen-vertex coordinate) :max-length 5)))

(defun gen-angle-pair ()
  "NIL or two distinct angles in [0, 2 pi)."
  (generator
   (frequency
    (1 nil)
    (1 (map (lambda (start extent)
              (flet ((angle (step) (* (mod step 48) (/ pi 24))))
                (list (angle start) (angle (+ start extent)))))
            (gen-integer-in 0 47) (gen-integer-in 1 47))))))

(define-generator gen-ellipse (&key (coordinate #'gen-coordinate) (angles (gen-angle-pair)))
    (kind-predicate :ellipse)
  (map (lambda (cx cy dx dy swap along across angles)
         (multiple-value-bind (dx dy) (if swap (values dy dx) (values dx dy))
           (list :ellipse cx cy dx dy
                 (- (* along dx) (* across dy)) (+ (* along dy) (* across dx))
                 (first angles) (second angles))))
       (funcall coordinate) (funcall coordinate)
       (gen-extent) (integer) (gen-boolean)
       (map (lambda (n) (/ n 2)) (gen-integer-in -4 4))
       (map (lambda (sign n) (/ (* sign n) 2)) (gen-member 1 -1) (gen-integer-in 1 4))
       angles))

(define-generator gen-rectangle-set (&key (coordinate #'gen-coordinate))
    (kind-predicate :rectangle-set)
  (map (lambda (rectangle others) (list* :rectangle-set rectangle others))
       (gen-rectangle :coordinate coordinate)
       (list (gen-rectangle :coordinate coordinate) :max-length 5)))

;;; Transformations

(define-descriptor :tr (mxx mxy myx myy tx ty)
  :valid (coordinates-p mxx mxy myx myy tx ty)
  :realize (make-transformation mxx mxy myx myy tx ty))

(define-descriptor :rotation (angle)
  :valid (realp angle)
  :realize (make-rotation-transformation angle))

(defun transformation-descriptor-p (descriptor)
  (descriptor-kind-p descriptor :tr :rotation))

(defun matrix-predicate (function)
  (lambda (value)
    (and (descriptor-kind-p value :tr)
         (destructuring-bind (mxx mxy myx myy tx ty) (rest value)
           (declare (ignore tx ty))
           (funcall function mxx mxy myx myy)))))

(defun determinant (mxx mxy myx myy)
  (- (* mxx myy) (* mxy myx)))

(define-generator gen-translation (&key (coordinate #'gen-coordinate))
    (matrix-predicate (lambda (mxx mxy myx myy) (equal '(1 0 0 1) (list mxx mxy myx myy))))
  (map (lambda (tx ty) (list :tr 1 0 0 1 tx ty))
       (funcall coordinate) (funcall coordinate)))

(define-generator gen-scaling (&key (coordinate #'gen-coordinate))
    (matrix-predicate (lambda (mxx mxy myx myy) (and (= 0 mxy myx) (/= 0 (* mxx myy)))))
  (map (lambda (sx sy tx ty) (list :tr sx 0 0 sy tx ty))
       (gen-nonzero-rational) (gen-nonzero-rational)
       (funcall coordinate) (funcall coordinate)))

(define-generator gen-rectilinear-transformation (&key (coordinate #'gen-coordinate))
    (matrix-predicate (lambda (mxx mxy myx myy)
                        (and (/= 0 (determinant mxx mxy myx myy))
                             (or (= 0 mxy myx) (= 0 mxx myy)))))
  (map (lambda (sx sy quarter-turn tx ty)
         (if quarter-turn
             (list :tr 0 (- sy) sx 0 tx ty)
             (list :tr sx 0 0 sy tx ty)))
       (gen-nonzero-rational) (gen-nonzero-rational) (gen-boolean)
       (funcall coordinate) (funcall coordinate)))

(defun shear-product (shear-x sx sy shear-y tx ty)
  "The matrix of an x shear after a scaling after a y shear."
  (list :tr (+ sx (* shear-x sy shear-y)) (* shear-x sy) (* sy shear-y) sy tx ty))

(defun gen-shear ()
  (generator (map #'/ (gen-integer-in -4 4) (gen-integer-in 1 2))))

(define-generator gen-invertible-transformation (&key (coordinate #'gen-coordinate))
    (matrix-predicate (lambda (&rest matrix) (/= 0 (apply #'determinant matrix))))
  (map #'shear-product
       (gen-shear) (gen-nonzero-rational) (gen-nonzero-rational) (gen-shear)
       (funcall coordinate) (funcall coordinate)))

(define-generator gen-reflection (&key (coordinate #'gen-coordinate))
    (matrix-predicate (lambda (&rest matrix) (minusp (apply #'determinant matrix))))
  (map (lambda (shear-x sx sy shear-y tx ty)
         (shear-product shear-x sx (if (plusp (* sx sy)) (- sy) sy) shear-y tx ty))
       (gen-shear) (gen-nonzero-rational) (gen-nonzero-rational) (gen-shear)
       (funcall coordinate) (funcall coordinate)))

(define-generator gen-singular-transformation (&key (coordinate #'gen-coordinate))
    (matrix-predicate (lambda (&rest matrix) (= 0 (apply #'determinant matrix))))
  (map (lambda (a b factor swap tx ty)
         (if swap
             (list :tr (* factor a) (* factor b) a b tx ty)
             (list :tr a b (* factor a) (* factor b) tx ty)))
       (gen-shear) (gen-shear) (gen-shear) (gen-boolean)
       (funcall coordinate) (funcall coordinate)))

(define-generator gen-rotation () (kind-predicate :rotation)
  (tuple :rotation (map (lambda (n) (* n (/ pi 24))) (gen-integer-in -96 96))))

(define-generator gen-transformation (&key (coordinate #'gen-coordinate))
    (kind-predicate :tr)
  (frequency
   (1 '(:tr 1 0 0 1 0 0))
   (2 (gen-translation :coordinate coordinate))
   (2 (gen-scaling :coordinate coordinate))
   (2 (gen-rectilinear-transformation :coordinate coordinate))
   (5 (gen-invertible-transformation :coordinate coordinate))))

;;; Region expressions

(defparameter *expression-depth* 4)

(defun expression-depth (descriptor)
  (case (first descriptor)
    ((:union :intersection :difference)
     (1+ (max (expression-depth (second descriptor)) (expression-depth (third descriptor)))))
    (:transform (1+ (expression-depth (third descriptor))))
    (t 0)))

(defun expression-leaves (descriptor)
  (case (first descriptor)
    ((:union :intersection :difference)
     (append (expression-leaves (second descriptor)) (expression-leaves (third descriptor))))
    (:transform (expression-leaves (third descriptor)))
    (t (list descriptor))))

(defun expression-predicate (&rest leaf-kinds)
  (lambda (value)
    (and (region-descriptor-p value)
         (<= (expression-depth value) *expression-depth*)
         (every (lambda (leaf) (member (first leaf) leaf-kinds))
                (expression-leaves value)))))

(defun gen-expression (gen-leaf depth)
  (if (zerop depth)
      (funcall gen-leaf)
      (flet ((operand () (chain-to (lambda () (gen-expression gen-leaf (1- depth))))))
        (generator
         (frequency
          (3 (chain-to gen-leaf))
          (3 (tuple (gen-member :union :intersection :difference) (operand) (operand)))
          (1 (tuple :transform (gen-invertible-transformation) (operand))))))))

(defun chain-to (function)
  "A generator that calls FUNCTION for its generator only when it is drawn from,
which keeps recursive generators finite."
  (generator (chain () (funcall function))))

(defun gen-area-leaf ()
  (generator (frequency (3 (gen-rectangle)) (2 (gen-simple-polygon)) (1 (gen-ellipse)))))

(defun gen-path-leaf ()
  (generator (frequency (1 (gen-line)) (1 (gen-polyline)))))

(define-generator gen-area-expr (&key (depth *expression-depth*))
    (expression-predicate :rect :polygon :ellipse)
  (gen-expression #'gen-area-leaf depth))

(define-generator gen-path-expr (&key (depth *expression-depth*))
    (expression-predicate :line :polyline)
  (gen-expression #'gen-path-leaf depth))

(define-generator gen-region-expr (&key (depth *expression-depth*))
    (expression-predicate :point :rect :polygon :ellipse :line :polyline)
  (gen-expression (lambda ()
                    (generator (frequency (3 (gen-area-leaf)) (2 (gen-path-leaf))
                                          (1 (gen-point)))))
                  depth))
