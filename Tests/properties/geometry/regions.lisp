(cl:in-package #:clim-properties)

(define-generator gen-geometry-near-coordinate () (lambda (value) (typep value '(integer -4 4)))
  (gen-integer-in -4 4))

(defun gen-geometry-near-line ()
  (gen-line :coordinate #'gen-geometry-near-coordinate))

(defun gen-geometry-near-polyline ()
  (gen-polyline :coordinate #'gen-geometry-near-coordinate))

(defun gen-geometry-grid-coordinate ()
  (gen-integer-in 0 2))

(defun gen-geometry-grid-polyline ()
  (gen-polyline :coordinate #'gen-geometry-grid-coordinate))

(defun gen-geometry-grid-path ()
  (generator (frequency (1 (gen-line :coordinate #'gen-geometry-grid-coordinate))
                        (1 (gen-geometry-grid-polyline)))))

(defun gen-geometry-grid-rectangle ()
  (generator (tuple :rect (gen-integer-in 0 2) (gen-integer-in 0 2)
                    (gen-integer-in 1 3) (gen-integer-in 1 3))))

(defun gen-geometry-near-path ()
  (generator (frequency (1 (gen-geometry-near-line)) (1 (gen-geometry-near-polyline)))))

(defun gen-geometry-near-rectangle ()
  (generator
   (map (lambda (x y width height) (list :rect x y width height))
        (gen-geometry-near-coordinate) (gen-geometry-near-coordinate)
        (gen-integer-in 1 5) (gen-integer-in 1 5))))

(defun gen-geometry-near-rectangle-set ()
  (generator (map (lambda (rectangle others) (list* :rectangle-set rectangle others))
                  (gen-geometry-near-rectangle)
                  (list (gen-geometry-near-rectangle) :max-length 5))))

(defun gen-geometry-full-ellipse ()
  (gen-ellipse :coordinate #'gen-geometry-near-coordinate
               :angles (generator (map (constantly nil) (gen-boolean)))))

(defun gen-geometry-slice ()
  (gen-ellipse :coordinate #'gen-geometry-near-coordinate
               :angles (generator
                        (map (lambda (start extent)
                               (list (* start (/ pi 24)) (* (mod (+ start extent) 48) (/ pi 24))))
                             (gen-integer-in 0 47) (gen-integer-in 1 47)))))

(defun gen-geometry-operation ()
  (gen-member :union :intersection :difference))

(defun geometry-check-pair (operation a b)
  "Check one operation on two leaves against the model on areas and on paths."
  (classify operation)
  (let* ((descriptor (list operation a b))
         (region (realize descriptor)))
    (geometry-check-lattice descriptor region)
    (geometry-check-paths descriptor region)))

;;; Membership

(defproperty geometry.membership.point
    ((point (gen-point :coordinate #'gen-rational-coordinate)) (other (gen-point)))
    (:suite :mcclim.properties.geometry)
  (let ((region (realize point)))
    (holds (geometry-member-p region (second point) (third point)))
    (holds (eq (equal point other)
               (geometry-member-p region (second other) (third other))))))

(defproperty geometry.membership.boundaries-are-closed
    ((shape (frequency (2 (gen-rectangle)) (2 (gen-polygon)) (1 (gen-rectangle-set))))
     (transformation (gen-invertible-transformation)))
    (:suite :mcclim.properties.geometry)
  (let ((region (realize shape))
        (matrix (geometry-model-matrix transformation)))
    (unless (eq region +nowhere+)
      (let ((image (transform-region (realize transformation) region)))
        (flet ((check (vertices)
                 (loop for (a b) in (geometry-edges vertices t)
                       do (loop for s in '(0 1/3 1)
                                for x = (+ (first a) (* s (- (first b) (first a))))
                                for y = (+ (second a) (* s (- (second b) (second a))))
                                do (holds (geometry-member-p region x y))
                                   (multiple-value-bind (x y)
                                       (geometry-model-apply matrix x y)
                                     (holds (geometry-member-p image x y)))))))
          (loop for part in (if (eq (first shape) :rectangle-set) (rest shape) (list shape))
                do (destructuring-bind (kind &rest arguments) part
                     (if (eq kind :polygon)
                         (geometry-call-on-simple #'check arguments)
                         (destructuring-bind (x y width height) arguments
                           (check `((,x ,y) (,(+ x width) ,y)
                                    (,(+ x width) ,(+ y height)) (,x ,(+ y height)))))))))))))

(defun geometry-call-on-simple (function vertices)
  "Call FUNCTION on the vertices of a simple polygon. An edge of another polygon
may bound no area, in which case the region need not hold it."
  (when (simple-polygon-p vertices)
    (funcall function vertices)))

(defproperty geometry.membership.line
    ((line (gen-line)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-paths line (realize line)))

(defproperty geometry.membership.closed-polyline
    ((polyline (gen-polyline :coordinate #'gen-geometry-grid-coordinate
                             :closed (generator (map (constantly t) (gen-boolean))))))
    (:suite :mcclim.properties.geometry)
  (geometry-check-paths polyline (realize polyline)))

(defproperty geometry.membership.open-polyline
    ((polyline (gen-polyline :coordinate #'gen-geometry-grid-coordinate
                             :closed (generator (map (constantly nil) (gen-boolean))))))
    (:suite :mcclim.properties.geometry)
  (geometry-check-paths polyline (realize polyline)))

(defun geometry-check-argument-kept (constructor vertices)
  (let* ((points (loop for (x y) in vertices collect (make-point x y)))
         (argument (copy-list points)))
    (funcall constructor argument)
    (holds (equal points argument))))

(defproperty geometry.constructor.polygon-keeps-its-argument
    ((polygon (gen-polygon :coordinate #'gen-geometry-grid-coordinate)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-argument-kept #'make-polygon (rest polygon)))

(defproperty geometry.constructor.polyline-keeps-its-argument
    ((polyline (gen-geometry-grid-polyline)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-argument-kept #'make-polyline (cddr polyline)))

(defproperty geometry.constructor.collinear-radii-are-accepted
    ((center (gen-point)) (radius (gen-point)) (factor (gen-integer-in -3 3)))
    (:suite :mcclim.properties.geometry)
  (destructuring-bind ((x y) (dx dy)) (list (rest center) (rest radius))
    (holds (eq +nowhere+ (make-ellipse* x y dx dy (* factor dx) (* factor dy))))))

(defproperty geometry.composition.polyline-union-keeps-its-operands
    ((a (gen-geometry-grid-polyline)) (b (gen-geometry-grid-path)))
    (:suite :mcclim.properties.geometry)
  (let ((a (realize a)) (b (realize b)))
    (flet ((vertices (region)
             (loop for point in (polygon-points region)
                   collect (multiple-value-list (point-position point)))))
      (let ((before (list (vertices a) (vertices b))))
        (region-union a b)
        (region-union b a)
        (holds (equal before (list (vertices a) (vertices b))))))))

(defproperty geometry.membership.ellipse
    ((ellipse (gen-ellipse)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-lattice ellipse (realize ellipse)))

(defproperty geometry.membership.ellipse-is-exact
    ((ellipse (gen-ellipse)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-lattice ellipse (realize ellipse) :pads '()))

(defproperty geometry.membership.transformed-ellipse
    ((transformation (gen-invertible-transformation)) (ellipse (gen-geometry-full-ellipse)))
    (:suite :mcclim.properties.geometry)
  (let ((descriptor (list :transform transformation ellipse)))
    (geometry-check-lattice descriptor (realize descriptor))))

(defproperty geometry.membership.transformed-slice
    ((transformation (gen-invertible-transformation)) (ellipse (gen-geometry-slice)))
    (:suite :mcclim.properties.geometry)
  (let ((descriptor (list :transform transformation ellipse)))
    (geometry-check-lattice descriptor (realize descriptor))))

;;; Composition of two leaves

(defun geometry-collinear-lines-p (a b)
  (loop for (nil x1 y1 x2 y2) in (list a b)
        collect (list x1 y1) into points
        collect (list x2 y2) into points
        finally (return (or (collinear-p points)
                            (= 0 (cross (first points) (second points) (third points))
                               (cross (first points) (second points) (fourth points)))))))

(defproperty geometry.composition.lines
    ((operation (gen-geometry-operation))
     (a (gen-geometry-near-line)) (b (gen-geometry-near-line)))
    (:suite :mcclim.properties.geometry)
  (when (geometry-collinear-lines-p a b) (discard))
  (geometry-check-pair operation a b))

(define-generator gen-geometry-collinear-lines ()
    (lambda (value) (every #'valid-descriptor-p value))
  (map (lambda (x y dx dy ends)
         (loop for (from to) in ends
               collect (list :line (+ x (* from dx)) (+ y (* from dy))
                             (+ x (* to dx)) (+ y (* to dy)))))
       (gen-geometry-near-coordinate) (gen-geometry-near-coordinate)
       (gen-extent) (integer)
       (tuple (tuple (gen-integer-in 0 6) (gen-integer-in 0 6))
              (tuple (gen-integer-in 0 6) (gen-integer-in 0 6)))))

(defproperty geometry.composition.collinear-union
    ((lines (gen-geometry-collinear-lines)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-pair :union (first lines) (second lines)))

(defproperty geometry.composition.collinear-intersection
    ((lines (gen-geometry-collinear-lines)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-pair :intersection (first lines) (second lines)))

(defproperty geometry.composition.collinear-difference
    ((lines (gen-geometry-collinear-lines)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-pair :difference (first lines) (second lines)))

(define-generator gen-geometry-steps () (lambda (value) (every #'consp value))
  (map (lambda (first others) (cons first others))
       (tuple (gen-integer-in 1 3) (gen-geometry-near-coordinate))
       (list (tuple (gen-integer-in 1 3) (gen-geometry-near-coordinate)) :max-length 3)))

(defun geometry-walk (x y steps)
  "The vertices of a path that starts at (X Y) and always moves right."
  (cons (list x y)
        (loop for (dx dy) in steps
              collect (list (incf x dx) (incf y dy)))))

(defproperty geometry.membership.rightward-polyline
    ((steps (gen-geometry-steps)) (closed (gen-boolean)))
    (:suite :mcclim.properties.geometry)
  (let ((polyline (list* :polyline closed (geometry-walk 0 0 steps))))
    (geometry-check-paths polyline (realize polyline))))

(defproperty geometry.composition.joined-polylines
    ((a (gen-geometry-steps)) (b (gen-geometry-steps)))
    (:suite :mcclim.properties.geometry)
  (let* ((a (geometry-walk 0 0 a))
         (b (destructuring-bind (x y) (alexandria:lastcar a) (geometry-walk x y b)))
         (a (list* :polyline nil a))
         (b (list* :polyline nil b)))
    (geometry-check-pair :union a b)
    (geometry-check-pair :union b a)))

(defproperty geometry.composition.polyline-union
    ((a (gen-geometry-grid-polyline)) (b (gen-geometry-grid-path)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-pair :union a b)
  (geometry-check-pair :union b a))

(defproperty geometry.composition.polyline-intersection
    ((a (gen-geometry-grid-polyline)) (b (gen-geometry-grid-path)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-pair :intersection a b)
  (geometry-check-pair :intersection b a))

(defproperty geometry.composition.polyline-difference
    ((a (gen-geometry-grid-polyline)) (b (gen-geometry-grid-path)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-pair :difference a b)
  (geometry-check-pair :difference b a))

(defproperty geometry.composition.rectangles
    ((operation (gen-geometry-operation))
     (a (gen-geometry-near-rectangle-set)) (b (gen-geometry-near-rectangle-set)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-pair operation a b))

(defproperty geometry.composition.simple-polygons
    ((operation (gen-geometry-operation))
     (a (frequency (2 (gen-simple-polygon)) (1 (gen-rectangle))))
     (b (frequency (2 (gen-simple-polygon)) (1 (gen-convex-polygon)))))
    (:suite :mcclim.properties.geometry)
  (geometry-check-pair operation a b)
  (geometry-check-pair operation b a))

(defproperty geometry.predicates.polygon-contains-rectangle
    ((points (list (tuple (gen-integer-in -6 6) (gen-integer-in -6 6))
                   :min-length 1 :max-length 7))
     (rectangle (tuple (gen-integer-in -6 5) (gen-integer-in -6 5)
                       (gen-integer-in 1 6) (gen-integer-in 1 6))))
    (:suite :mcclim.properties.geometry)
  (let ((polygon (make-polygon* (append '(-6 -6 6 -5) (reduce #'append points)))))
    (when (typep polygon 'standard-polygon)
      (destructuring-bind (x y width height) rectangle
        (let ((rectangle (make-rectangle* x y (+ x width) (+ y height))))
          (classify (if (climi::convex-polygon-p polygon) :convex :other))
          (holds (eq (and (region-contains-region-p polygon rectangle) t)
                     (and (region-equal +nowhere+ (region-difference rectangle polygon))
                          t))))))))

(defun geometry-box-region (box)
  (destructuring-bind (x y width height) box
    (make-rectangle* x y (+ x width) (+ y height))))

(defproperty geometry.predicates.intersection-contains-rectangle
    ((inside (tuple (gen-integer-in -6 5) (gen-integer-in -6 5)
                    (gen-integer-in 1 12) (gen-integer-in 1 12)))
     (outside (tuple (gen-integer-in -6 5) (gen-integer-in -6 5)
                     (gen-integer-in 1 6) (gen-integer-in 1 6)))
     (box (tuple (gen-integer-in -6 5) (gen-integer-in -6 5)
                 (gen-integer-in 1 4) (gen-integer-in 1 4))))
    (:suite :mcclim.properties.geometry)
  (flet ((covers-p (a b)
           (destructuring-bind (x y width height) a
             (destructuring-bind (u v other-width other-height) b
               (and (<= x u) (<= y v) (<= (+ u other-width) (+ x width))
                    (<= (+ v other-height) (+ y height))))))
         (touches-p (a b)
           (destructuring-bind (x y width height) a
             (destructuring-bind (u v other-width other-height) b
               (and (<= x (+ u other-width)) (<= u (+ x width))
                    (<= y (+ v other-height)) (<= v (+ y height)))))))
    (let ((complement (region-complement (geometry-box-region outside)))
          (region (geometry-box-region box)))
      (classify (if (touches-p outside box) :touching :apart))
      (holds (eq (not (touches-p outside box))
                 (and (region-contains-region-p complement region) t)))
      (holds (eq (and (covers-p inside box) (not (touches-p outside box)))
                 (and (region-contains-region-p
                       (climi::unmerged-intersection (geometry-box-region inside) complement)
                       region)
                      t))))))

(defproperty geometry.composition.nested-ellipses-end
    ((ellipses (list (tuple (gen-integer-in 10 24) (gen-integer-in 10 24)
                            (gen-integer-in 12 20) (gen-integer-in 9 16))
                     :min-length 1 :max-length 3)))
    (:suite :mcclim.properties.geometry)
  (let ((region (make-polygon* '(2 2 40 12 24 36 2 30)))
        (parts '()))
    (loop for (x y width height) in ellipses
          for ellipse = (make-ellipse* x y width 0 0 height)
          do (push ellipse parts)
             (setf region (region-intersection region ellipse)))
    (setf region (region-intersection region (make-rectangle* 6 9 31 28)))
    (loop for x from 7 below 31 by 4
          do (loop for y from 10 below 28 by 4
                   for inside = (every (lambda (part) (region-contains-position-p part x y))
                                       (list* (make-polygon* '(2 2 40 12 24 36 2 30)) parts))
                   do (holds (eq (and inside t)
                                 (and (region-contains-position-p region x y) t)))))
    (holds (typep (region-contains-region-p region (make-rectangle* 14 14 18 18)) 'boolean))))

;;; An edge from a fraction to the float next to it is not level, but the difference of its
;;; ends can be zero

(defun geometry-almost-level-box (x y width height floats)
  "A box whose four corners have the fraction Y / 3 or the float next to it."
  (flet ((corner (x thirds index)
           (make-point x (if (logbitp index floats)
                             (coerce (/ thirds 3) 'single-float)
                             (/ thirds 3)))))
    (make-polygon (list (corner x y 0) (corner (+ x width) y 1)
                        (corner (+ x width) (+ y height) 2) (corner x (+ y height) 3)))))

(define-descriptor :near-number (thirds kind)
  :valid (and (integerp thirds) (member kind '(:integer :ratio :single :double :next :previous)))
  :realize (let ((number (/ thirds 3)))
             (flet ((step-single (direction)
                      (multiple-value-bind (significand exponent sign)
                          (integer-decode-float (coerce number 'single-float))
                        (* sign (scale-float (coerce (+ significand direction) 'single-float)
                                             exponent)))))
               (ecase kind
                 (:integer (round number))
                 (:ratio number)
                 (:single (coerce number 'single-float))
                 (:double (coerce number 'double-float))
                 (:next (step-single 1))
                 (:previous (if (zerop thirds) 0.0 (step-single -1)))))))

(define-generator gen-geometry-near-number () (kind-predicate :near-number)
  (tuple :near-number (frequency (3 (gen-member 1 100)) (1 (gen-integer-in -40 40)))
         (gen-member :integer :ratio :single :double :next :previous)))

(defproperty geometry.line-stays-between-its-ends
    ((x1 (gen-geometry-near-number)) (y1 (gen-geometry-near-number))
     (x2 (gen-geometry-near-number)) (y2 (gen-geometry-near-number))
     (others (list (gen-geometry-near-number) :max-length 6)))
    (:suite :mcclim.properties.geometry)
  (let ((x1 (realize x1)) (y1 (realize y1)) (x2 (realize x2)) (y2 (realize y2)))
    (when (/= y1 y2)
      (classify (if (zerop (- y2 y1)) :no-difference :difference))
      (loop for y in (list* y1 y2 (mapcar #'realize others))
            when (or (<= y1 y y2) (<= y2 y y1))
              do (let ((x (climi::restrict-line-on-y-interval* x1 y1 x2 y2 y y)))
                   (holds (<= (min x1 x2) x (max x1 x2)))
                   (when (= y y1) (holds (= x x1)))
                   (when (= y y2) (holds (= x x2))))))))

(defproperty geometry.composition.lines-with-ends-side-by-side
    ((x1 (gen-geometry-near-number)) (y1 (gen-geometry-near-number))
     (x2 (gen-geometry-near-number)) (y2 (gen-geometry-near-number))
     (u1 (gen-geometry-near-number)) (v1 (gen-geometry-near-number))
     (u2 (gen-geometry-near-number)) (v2 (gen-geometry-near-number)))
    (:suite :mcclim.properties.geometry)
  (let ((a (make-line* (realize x1) (realize y1) (realize x2) (realize y2)))
        (b (make-line* (realize u1) (realize v1) (realize u2) (realize v2))))
    (dolist (other (list b (make-polygon* '(-2 -3 45 -1 40 38 1 30))
                         (make-ellipse* 1/3 1 9 0 0 5) (make-ellipse* 0 0 9 4 -2 5)))
      (dolist (region (list (region-intersection a other) (region-union a other)
                            (region-difference a other)))
        (holds (regionp region))))))

;;; A polygon with one corner at each integer X along its upper edge. The
;;; lower edge is always below the test line. Interpolation of the heights
;;; gives membership along the line without finding any crossings.

(defun geometry-roof-height (kind level)
  (ecase kind
    (:above (+ level 1))
    (:below (- level 1))
    (:on level)
    (:single (float level 1f0))
    (:double (float level 1d0))))

(defproperty geometry.composition.line-along-corners
    ((corners (list (gen-member :above :below :on :single :double)
                    :min-length 2 :max-length 9))
     (slope (gen-member 0 1 -1)) (swap (gen-boolean))
     (clockwise (gen-boolean)) (backwards (gen-boolean)))
    (:suite :mcclim.properties.geometry)
  (flet ((level (x) (+ 1/3 (* x slope)))
         (point (x y) (if swap (make-point y x) (make-point x y))))
    (let* ((n (length corners))
           (roof (loop for kind in corners for x from 1
                       collect (geometry-roof-height kind (level x))))
           (offsets (loop for y in roof for x from 1 collect (- (rational y) (level x))))
           (points (list* (point n (- (level n) 2)) (point 1 (- (level 1) 2))
                          (loop for y in roof for x from 1 collect (point x y))))
           ;; Retain consecutive collinear corners, even across the closing edge.
           (points (append (nthcdr 3 points) (subseq points 0 3)))
           (polygon (make-instance 'climi::standard-polygon
                                   :points (if clockwise points (reverse points))))
           (start (point 0 (level 0))) (end (point (1+ n) (level (1+ n))))
           (line (if backwards (make-line end start) (make-line start end)))
           (inside (region-intersection line polygon))
           (outside (region-difference line polygon)))
      (flet ((check (x expected)
               (multiple-value-bind (px py) (point-position (point x (level x)))
                 (holds (eq expected (geometry-member-p inside px py))
                        "intersection at ~S, heights ~S" x offsets)
                 (holds (eq (not expected) (geometry-member-p outside px py))
                        "difference at ~S, heights ~S" x offsets))))
        (check 1/2 nil)
        (check (+ n 1/2) nil)
        (loop for (a b) on offsets for x from 1 while b
              do (dolist (fraction '(1/4 1/2 3/4))
                   (let ((height (+ a (* fraction (- b a)))))
                     (unless (and (zerop height) (/= a b))
                       (check (+ x fraction) (not (minusp height)))))))))))

(defproperty geometry.composition.almost-level-edges
    ((a (tuple (gen-integer-in -8 8) (gen-integer-in -30 30)
               (gen-integer-in 1 12) (gen-integer-in 1 30) (gen-integer-in 0 15)))
     (b (tuple (gen-integer-in -8 8) (gen-integer-in -30 30)
               (gen-integer-in 1 12) (gen-integer-in 1 30) (gen-integer-in 0 15))))
    (:suite :mcclim.properties.geometry)
  (let* ((box-a (apply #'geometry-almost-level-box a))
         (box-b (apply #'geometry-almost-level-box b))
         (intersection (region-intersection box-a box-b))
         (union (region-union box-a box-b))
         (difference (region-difference box-a box-b)))
    (flet ((inside-p (box x y)
             (destructuring-bind (left top width height floats) box
               (declare (ignore floats))
               (and (< left x (+ left width)) (< top (* 3 y) (+ top height))))))
      (loop for x from -17/2 to 21
            do (loop for y from -61/6 to 21 by 1/3
                     for in-a = (inside-p a x y)
                     for in-b = (inside-p b x y)
                     do (holds (eq (and in-a in-b)
                                   (geometry-member-p intersection x y)))
                        (holds (eq (or in-a in-b) (geometry-member-p union x y)))
                        (holds (eq (and in-a (not in-b))
                                   (geometry-member-p difference x y))))))))

(defproperty geometry.composition.crossing-polygons
    ((operation (gen-geometry-operation)) (a (gen-polygon)) (b (gen-polygon)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-pair operation a b))

(defproperty geometry.composition.polygon-and-rectangle-set
    ((operation (gen-geometry-operation))
     (a (gen-simple-polygon)) (b (gen-geometry-near-rectangle-set)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-pair operation a b)
  (geometry-check-pair operation b a))

(defproperty geometry.composition.ellipse-and-polygon
    ((operation (gen-geometry-operation))
     (a (gen-geometry-full-ellipse))
     (b (frequency (1 (gen-rectangle)) (1 (gen-simple-polygon)) (1 (gen-rectangle-set)))))
    (:suite :mcclim.properties.geometry)
  (geometry-check-pair operation a b)
  (geometry-check-pair operation b a))

(defproperty geometry.composition.slice-and-polygon
    ((operation (gen-geometry-operation))
     (a (gen-geometry-slice))
     (b (frequency (1 (gen-rectangle)) (1 (gen-simple-polygon)))))
    (:suite :mcclim.properties.geometry)
  (geometry-check-pair operation a b)
  (geometry-check-pair operation b a))

(defproperty geometry.composition.ellipses
    ((operation (gen-geometry-operation))
     (a (gen-geometry-full-ellipse)) (b (gen-geometry-full-ellipse)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-pair operation a b))

(defproperty geometry.composition.line-and-rectangle
    ((operation (gen-geometry-operation))
     (line (gen-geometry-near-line)) (rectangle (gen-geometry-near-rectangle)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-path-and-area operation line rectangle))

(defproperty geometry.composition.line-and-polygon
    ((operation (gen-geometry-operation))
     (line (gen-geometry-near-line))
     (polygon (gen-simple-polygon :coordinate #'gen-geometry-near-coordinate)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-path-and-area operation line polygon))

(defproperty geometry.composition.line-and-ellipse
    ((operation (gen-geometry-operation))
     (line (gen-geometry-near-line)) (ellipse (gen-geometry-full-ellipse)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-path-and-area operation line ellipse #'geometry-check-rounded-paths))

(defproperty geometry.composition.line-and-slice
    ((operation (gen-geometry-operation))
     (line (gen-geometry-near-line)) (ellipse (gen-geometry-slice)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-path-and-area operation line ellipse #'geometry-check-rounded-paths))

(defproperty geometry.composition.path-and-rectangle-set
    ((operation (gen-geometry-operation))
     (path (gen-geometry-near-path)) (area (gen-geometry-near-rectangle-set)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-path-and-area operation path area))

(defproperty geometry.composition.polyline-and-polygon
    ((operation (gen-geometry-operation))
     (path (gen-geometry-near-polyline))
     (area (gen-simple-polygon :coordinate #'gen-geometry-near-coordinate)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-path-and-area operation path area))

(defun geometry-check-path-and-area (operation path area
                                     &optional (check-paths #'geometry-check-paths))
  "The area absorbs the path in a union; otherwise the area clips the path."
  (classify operation)
  (let ((path-region (realize path))
        (area-region (realize area)))
    (unless (eq path-region +nowhere+)
      (flet ((check-equals-area (region)
               (loop for sample in (geometry-path-samples path)
                     for (x y) = (first sample)
                     do (holds (eq (geometry-member-p area-region x y)
                                   (geometry-member-p region x y))
                               "the path does not disappear from the area"))
               (geometry-check-lattice area region)))
        (ecase operation
          (:union
           (check-equals-area (region-union path-region area-region))
           (check-equals-area (region-union area-region path-region)))
          (:difference
           (check-equals-area (region-difference area-region path-region))
           (funcall check-paths (list :difference path area)
                    (region-difference path-region area-region)))
          (:intersection
           (funcall check-paths (list :intersection path area)
                    (region-intersection path-region area-region))
           (funcall check-paths (list :intersection area path)
                    (region-intersection area-region path-region))))))))

;;; Expressions

(defun gen-geometry-expression (gen-leaf depth gen-transformation)
  (if (zerop depth)
      (funcall gen-leaf)
      (flet ((operand ()
               (chain-to (lambda ()
                           (gen-geometry-expression gen-leaf (1- depth) gen-transformation)))))
        (generator
         (frequency
          (2 (chain-to gen-leaf))
          (4 (tuple (gen-geometry-operation) (operand) (operand)))
          (1 (tuple :transform (funcall gen-transformation) (operand))))))))

(defun gen-geometry-unsliced-area ()
  (generator (frequency (2 (gen-geometry-near-rectangle))
                        (1 (gen-simple-polygon :coordinate #'gen-geometry-near-coordinate))
                        (1 (gen-geometry-full-ellipse)))))

(defproperty geometry.expression.rectangles
    ((expression (gen-geometry-expression #'gen-geometry-near-rectangle 4
                                          #'gen-rectilinear-transformation)))
    (:suite :mcclim.properties.geometry :cost :stateful)
  (geometry-check-lattice expression (realize expression)))

(defproperty geometry.expression.polygons
    ((expression (gen-geometry-expression
                  (lambda ()
                    (generator (frequency (1 (gen-geometry-near-rectangle))
                                          (1 (gen-simple-polygon
                                              :coordinate #'gen-geometry-near-coordinate)))))
                  2 #'gen-invertible-transformation)))
    (:suite :mcclim.properties.geometry :cost :stateful :max-size 10)
  (geometry-check-lattice expression (realize expression)))

(defproperty geometry.expression.areas
    ((expression (gen-geometry-expression #'gen-geometry-unsliced-area 3
                                          #'gen-invertible-transformation)))
    (:suite :mcclim.properties.geometry :cost :stateful :max-size 10)
  (geometry-check-lattice expression (realize expression)))

(defproperty geometry.expression.paths
    ((expression (gen-path-expr :depth 3)))
    (:suite :mcclim.properties.geometry :cost :stateful :max-size 10)
  (geometry-check-paths expression (realize expression)))

(defproperty geometry.expression.mixed-polygonal
    ((expression (gen-geometry-expression
                  (lambda ()
                    (generator (frequency (2 (gen-geometry-near-rectangle))
                                          (1 (gen-simple-polygon
                                              :coordinate #'gen-geometry-near-coordinate))
                                          (1 (gen-geometry-near-path))
                                          (1 (gen-point)))))
                  3 #'gen-invertible-transformation)))
    (:suite :mcclim.properties.geometry :cost :stateful :max-size 10)
  (geometry-check-lattice expression (realize expression)))

(defproperty geometry.expression.mixed
    ((expression (gen-region-expr :depth 3)))
    (:suite :mcclim.properties.geometry :cost :stateful :max-size 10)
  (geometry-check-lattice expression (realize expression)))

;;; Dimensionality

(defun geometry-check-point-on-path (path position)
  (let ((region (realize path)))
    (when (eq region +nowhere+) (discard))
    (destructuring-bind ((x1 y1) (x2 y2)) (first (geometry-path-edges path))
      (let ((point (make-point (+ x1 (* 1/4 position (- x2 x1)))
                               (+ y1 (* 1/4 position (- y2 y1))))))
        (holds (region-equal region (region-difference region point)))
        (holds (region-equal region (region-union region point)))
        (holds (region-equal region (region-union point region)))
        (holds (region-equal point (region-intersection region point)))
        (holds (eq +nowhere+ (region-difference point region)))))))

(defproperty geometry.dimension.line-loses-no-points
    ((line (gen-geometry-near-line)) (position (gen-integer-in 0 4)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-point-on-path line position))

(defproperty geometry.dimension.polyline-loses-no-points
    ((polyline (gen-geometry-near-polyline)) (position (gen-integer-in 0 4)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-point-on-path polyline position))

(defproperty geometry.dimension.area-absorbs-lower-dimensions
    ((area (frequency (1 (gen-geometry-near-rectangle)) (1 (gen-simple-polygon))
                      (1 (gen-geometry-full-ellipse)) (1 (gen-geometry-near-rectangle-set))))
     (thin (frequency (1 (gen-geometry-near-path)) (1 (gen-point)))))
    (:suite :mcclim.properties.geometry)
  (let ((area (realize area)) (thin (realize thin)))
    (holds (region-equal area (region-union area thin)))
    (holds (region-equal area (region-union thin area)))
    (holds (region-equal area (region-difference area thin)))))

(defproperty geometry.dimension.path-intersection-has-no-points
    ((a (gen-geometry-near-path)) (b (gen-geometry-near-path)))
    (:suite :mcclim.properties.geometry)
  (holds (subsetp (geometry-dimensions (region-intersection (realize a) (realize b)))
                  '(nil 1))))

(defproperty geometry.dimension.clipped-path-has-no-points
    ((path (gen-geometry-near-path))
     (area (frequency (1 (gen-geometry-near-rectangle)) (1 (gen-simple-polygon))
                      (1 (gen-geometry-full-ellipse)) (1 (gen-geometry-near-rectangle-set)))))
    (:suite :mcclim.properties.geometry)
  (holds (subsetp (geometry-dimensions (region-intersection (realize path) (realize area)))
                  '(nil 1))))

(defproperty geometry.dimension.area-intersection-is-area
    ((a (frequency (1 (gen-geometry-near-rectangle)) (1 (gen-geometry-near-rectangle-set))
                   (1 (gen-simple-polygon :coordinate #'gen-geometry-near-coordinate))))
     (b (frequency (1 (gen-geometry-near-rectangle)) (1 (gen-geometry-near-rectangle-set))
                   (1 (gen-simple-polygon :coordinate #'gen-geometry-near-coordinate)))))
    (:suite :mcclim.properties.geometry)
  (holds (subsetp (geometry-dimensions (region-intersection (realize a) (realize b)))
                  '(nil 2))))

;;; Algebra under REGION-EQUAL

(defun geometry-check-algebra (a b)
  (let ((a (realize a)) (b (realize b)))
    (holds (region-equal a a))
    (holds (region-equal (region-union a b) (region-union b a)))
    (holds (region-equal (region-intersection a b) (region-intersection b a)))
    (holds (region-equal a (region-union a a)))
    (holds (region-equal a (region-intersection a a)))
    (holds (region-equal a (region-union a +nowhere+)))
    (holds (region-equal a (region-intersection a +everywhere+)))
    (holds (region-equal a (region-difference a +nowhere+)))
    (holds (region-equal +nowhere+ (region-difference a a)))
    (holds (region-equal +nowhere+ (region-intersection a +nowhere+)))
    (holds (region-equal +nowhere+ (region-difference a +everywhere+)))
    (holds (region-equal +everywhere+ (region-union a +everywhere+)))))

(defproperty geometry.algebra.points
    ((a (gen-point :coordinate #'gen-geometry-near-coordinate))
     (b (gen-point :coordinate #'gen-geometry-near-coordinate)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-algebra a b))

(defproperty geometry.algebra.lines
    ((a (gen-geometry-near-line)) (b (gen-geometry-near-line)))
    (:suite :mcclim.properties.geometry)
  (when (geometry-collinear-lines-p a b) (discard))
  (geometry-check-algebra a b))

(defproperty geometry.algebra.polylines
    ((a (gen-geometry-grid-polyline)) (b (gen-geometry-grid-path)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-algebra a b))

(defproperty geometry.algebra.polygons
    ((a (gen-simple-polygon)) (b (gen-simple-polygon)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-algebra a b))

(defproperty geometry.algebra.ellipses
    ((a (gen-geometry-full-ellipse)) (b (gen-geometry-full-ellipse)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-algebra a b))

(defproperty geometry.algebra.mixed-dimensions
    ((a (frequency (1 (gen-point)) (1 (gen-geometry-near-line))))
     (b (frequency (1 (gen-geometry-near-rectangle)) (1 (gen-convex-polygon))
                   (1 (gen-geometry-full-ellipse)))))
    (:suite :mcclim.properties.geometry)
  (geometry-check-algebra a b)
  (geometry-check-algebra b a))

(defmacro geometry-with-sets ((&rest variables) &body body)
  `(let ,(loop for variable in variables collect `(,variable (realize ,variable)))
     (flet ((u (a b) (region-union a b))
            (i (a b) (region-intersection a b))
            (d (a b) (region-difference a b)))
       (declare (ignorable #'u #'i #'d))
       ,@body)))

(defproperty geometry.algebra.rectangle-sets
    ((a (gen-geometry-near-rectangle-set)) (b (gen-rectangle-set)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-algebra a b)
  (geometry-with-sets (a b)
    (holds (region-equal a (u a (i a b))))
    (holds (region-equal a (i a (u a b))))
    (holds (region-equal a (u (d a b) (i a b))))
    (holds (region-equal +nowhere+ (i (d a b) (d b a))))))

(defproperty geometry.algebra.rectangle-sets-associate
    ((a (gen-geometry-near-rectangle-set)) (b (gen-geometry-near-rectangle-set))
     (c (gen-geometry-near-rectangle-set)))
    (:suite :mcclim.properties.geometry)
  (geometry-with-sets (a b c)
    (holds (region-equal (u a (u b c)) (u (u a b) c)))
    (holds (region-equal (i a (i b c)) (i (i a b) c)))))

(defproperty geometry.algebra.rectangle-sets-distribute
    ((a (gen-geometry-near-rectangle-set)) (b (gen-geometry-near-rectangle-set))
     (c (gen-geometry-near-rectangle-set)))
    (:suite :mcclim.properties.geometry)
  (geometry-with-sets (a b c)
    (holds (region-equal (i a (u b c)) (u (i a b) (i a c))))
    (holds (region-equal (u a (i b c)) (i (u a b) (u a c))))))

(defproperty geometry.algebra.rectangle-sets-de-morgan
    ((a (gen-geometry-near-rectangle-set)) (b (gen-geometry-near-rectangle-set)))
    (:suite :mcclim.properties.geometry)
  (geometry-with-sets (a b)
    (let ((all (make-rectangle* -20 -20 20 20)))
      (holds (region-equal (d all (u a b)) (i (d all a) (d all b))))
      (holds (region-equal (d all (i a b)) (u (d all a) (d all b))))
      (holds (region-equal a (d all (d all a)))))))

;;; Predicates

(defun geometry-check-predicates (a b)
  (let ((a (realize a)) (b (realize b)))
    (unless (or (eq a +nowhere+) (eq b +nowhere+))
      (geometry-check-intersects a b)
      (geometry-check-contains a b)
      (geometry-check-contains b a))))

(defun geometry-check-intersects (a b)
  (let ((intersects (not (eq +nowhere+ (region-intersection a b)))))
    (classify (if intersects :intersects :disjoint))
    (holds (eq intersects (and (region-intersects-region-p a b) t)))
    (holds (eq intersects (and (region-intersects-region-p b a) t)))))

(defun geometry-check-contains (a b)
  (let ((contains (eq +nowhere+ (region-difference b a))))
    (when contains (classify :contains))
    (holds (eq contains (and (region-contains-region-p a b) t)))))

(defproperty geometry.predicates.points
    ((a (gen-point :coordinate #'gen-geometry-near-coordinate))
     (b (frequency (1 (gen-point :coordinate #'gen-geometry-near-coordinate))
                   (1 (gen-geometry-near-path)) (1 (gen-geometry-near-rectangle))
                   (1 (gen-simple-polygon)) (1 (gen-geometry-near-rectangle-set)))))
    (:suite :mcclim.properties.geometry)
  (geometry-check-predicates a b))

(defproperty geometry.predicates.paths
    ((a (gen-geometry-grid-path)) (b (gen-geometry-grid-path)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-predicates a b))

(defproperty geometry.predicates.rectangles-intersect
    ((a (gen-geometry-grid-rectangle)) (b (gen-geometry-grid-rectangle)))
    (:suite :mcclim.properties.geometry)
  (let ((a (realize a)) (b (realize b)))
    (multiple-value-bind (ax1 ay1 ax2 ay2) (rectangle-edges* a)
      (multiple-value-bind (bx1 by1 bx2 by2) (rectangle-edges* b)
        (let ((touching (and (<= (max ax1 bx1) (min ax2 bx2))
                             (<= (max ay1 by1) (min ay2 by2))))
              (overlapping (geometry-rectangles-overlap-p a b)))
          (classify (cond (overlapping :overlapping) (touching :touching) (t :apart)))
          (holds (eq touching (and (region-intersects-region-p a b) t)))
          (holds (eq overlapping (not (eq +nowhere+ (region-intersection a b))))))))))

(defproperty geometry.predicates.rectangles-contain
    ((a (gen-geometry-grid-rectangle)) (b (gen-geometry-grid-rectangle)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-contains (realize a) (realize b)))

(defproperty geometry.predicates.rectangle-sets
    ((a (gen-geometry-near-rectangle-set)) (b (gen-geometry-near-rectangle-set)))
    (:suite :mcclim.properties.geometry)
  (when (and (rectanglep (realize a)) (rectanglep (realize b)))
    (discard))
  (geometry-check-predicates a b))

(defproperty geometry.predicates.polygons
    ((a (gen-simple-polygon))
     (b (frequency (2 (gen-simple-polygon)) (1 (gen-geometry-near-rectangle)))))
    (:suite :mcclim.properties.geometry)
  (geometry-check-predicates a b))

(defproperty geometry.predicates.ellipses
    ((a (gen-geometry-full-ellipse))
     (b (frequency (2 (gen-geometry-full-ellipse)) (1 (gen-geometry-near-rectangle))
                   (1 (gen-simple-polygon)))))
    (:suite :mcclim.properties.geometry)
  (geometry-check-predicates a b))

(defproperty geometry.predicates.ellipse-contains-ellipse
    ((a (gen-geometry-full-ellipse)) (b (gen-geometry-full-ellipse)))
    (:suite :mcclim.properties.geometry)
  (when (region-contains-region-p (realize a) (realize b))
    (classify :contains)
    (loop for (x y) in (geometry-lattice b)
          when (eq :in (geometry-model-member b x y))
            do (holds (not (eq :out (geometry-model-member a x y)))
                      "~S is in ~S only" (list x y) b))))

(defproperty geometry.predicates.path-and-area
    ((path (gen-geometry-near-path))
     (area (frequency (1 (gen-geometry-near-rectangle)) (1 (gen-simple-polygon))
                      (1 (gen-geometry-near-rectangle-set)))))
    (:suite :mcclim.properties.geometry)
  (geometry-check-predicates path area))

(defun geometry-check-equal-copies (descriptor)
  (let ((a (realize descriptor))
        (b (realize (geometry-copy-descriptor descriptor))))
    (holds (region-equal a b))
    (holds (region-equal b a))))

(defun geometry-copy-descriptor (tree)
  "A copy whose floats are not EQ to the originals."
  (typecase tree
    (cons (cons (geometry-copy-descriptor (car tree))
                (geometry-copy-descriptor (cdr tree))))
    (double-float (- (+ tree tree) tree))
    (t tree)))

(defproperty geometry.equality.equal-descriptors
    ((region (frequency (1 (gen-point)) (1 (gen-line)) (1 (gen-rectangle))
                        (1 (gen-polygon)) (1 (gen-rectangle-set))
                        (1 (gen-geometry-full-ellipse)))))
    (:suite :mcclim.properties.geometry)
  (classify (first region))
  (geometry-check-equal-copies region))

(defproperty geometry.equality.equal-polylines
    ((polyline (gen-geometry-grid-polyline)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-equal-copies polyline))

(defproperty geometry.equality.equal-slices
    ((slice (gen-geometry-slice)))
    (:suite :mcclim.properties.geometry)
  (geometry-check-equal-copies slice))

(defproperty geometry.equality.ellipse-representation
    ((ellipse (gen-geometry-full-ellipse)))
    (:suite :mcclim.properties.geometry)
  (destructuring-bind (cx cy r1dx r1dy r2dx r2dy start end) (rest ellipse)
    (declare (ignore start end))
    (holds (region-equal (realize ellipse)
                         (make-ellipse* cx cy r2dx r2dy r1dx r1dy)))
    (holds (region-equal (realize ellipse)
                         (make-ellipse* cx cy (- r1dx) (- r1dy) r2dx r2dy)))))

(defproperty geometry.equality.reversed-paths
    ((path (gen-geometry-near-path)))
    (:suite :mcclim.properties.geometry)
  (holds (region-equal (realize path)
                       (realize (ecase (first path)
                                  (:line (destructuring-bind (x1 y1 x2 y2) (rest path)
                                           (list :line x2 y2 x1 y1)))
                                  (:polyline (list* :polyline (second path)
                                                    (reverse (cddr path)))))))))

(defproperty geometry.equality.line-and-its-reversal
    ((line (gen-geometry-near-line)))
    (:suite :mcclim.properties.geometry)
  (destructuring-bind (x1 y1 x2 y2) (rest line)
    (let ((line (realize line))
          (reversal (make-line* x2 y2 x1 y1)))
      (holds (region-equal line reversal))
      (holds (region-equal line (region-union line reversal))))))

(defproperty geometry.equality.is-an-equivalence
    ((regions (tuple (gen-geometry-tiny-region) (gen-geometry-tiny-region)
                     (gen-geometry-tiny-region))))
    (:suite :mcclim.properties.geometry)
  (destructuring-bind (a b c) (mapcar #'realize regions)
    (flet ((same-p (a b) (and (region-equal a b) t)))
      (classify (if (same-p a b) :equal :different))
      (holds (same-p a a))
      (holds (eq (same-p a b) (same-p b a)))
      (holds (or (not (and (same-p a b) (same-p b c))) (same-p a c))))))

(defun gen-geometry-tiny-region ()
  (flet ((bit-coordinate () (gen-integer-in 0 1)))
    (generator (frequency (2 (gen-point :coordinate #'bit-coordinate))
                          (2 (gen-line :coordinate #'bit-coordinate))
                          (2 (tuple :rect (gen-integer-in 0 1) (gen-integer-in 0 1)
                                    (gen-integer-in 1 2) (gen-integer-in 1 2)))
                          (1 (tuple :polygon
                                    (tuple (gen-integer-in 0 1) (gen-integer-in 0 1))
                                    (tuple (gen-integer-in 0 1) (gen-integer-in 0 1))
                                    (tuple (gen-integer-in 0 1) (gen-integer-in 0 1))
                                    (tuple (gen-integer-in 0 1) (gen-integer-in 0 1))))))))

;;; Region sets

(defun geometry-rectangles-overlap-p (a b)
  (multiple-value-bind (ax1 ay1 ax2 ay2) (rectangle-edges* a)
    (multiple-value-bind (bx1 by1 bx2 by2) (rectangle-edges* b)
      (and (< (max ax1 bx1) (min ax2 bx2)) (< (max ay1 by1) (min ay2 by2))))))

(defproperty geometry.region-set.rectangles-do-not-overlap
    ((set (gen-geometry-near-rectangle-set)) (normalize (gen-member nil :x-banding :y-banding)))
    (:suite :mcclim.properties.geometry)
  (classify normalize)
  (let* ((region (realize set))
         (parts (region-set-regions region :normalize normalize)))
    (holds (every #'rectanglep parts))
    (loop for (a . others) on parts
          do (loop for b in others
                   do (holds (not (geometry-rectangles-overlap-p a b)) "~S ~S" a b)))
    (holds (region-equal region (reduce #'region-union parts)))
    (loop for (x y) in (geometry-lattice set)
          for expected = (geometry-model-member set x y)
          do (holds (or (eq expected :boundary)
                        (eq (eq expected :in)
                            (some (lambda (part) (geometry-member-p part x y)) parts)))))
    (let ((mapped '()))
      (map-over-region-set-regions (lambda (part) (push part mapped))
                                   region :normalize normalize)
      (holds (= (length mapped) (length parts)))
      (holds (subsetp mapped parts :test #'region-equal)))))

(defproperty geometry.region-set.banding-is-maximal
    ((set (gen-geometry-near-rectangle-set)))
    (:suite :mcclim.properties.geometry)
  (flet ((edges (normalize)
           (loop for part in (region-set-regions (realize set) :normalize normalize)
                 collect (multiple-value-list (rectangle-edges* part)))))
    (loop for (x1 y1 x2 y2) in (edges :x-banding)
          do (loop for (u1 v1 u2 v2) in (edges :x-banding)
                   do (holds (or (<= y2 v1) (<= v2 y1) (= y1 v1))
                             "bands ~S and ~S" (list y1 y2) (list v1 v2))
                      (holds (not (and (= y1 v1) (= y2 v2) (= x2 u1)))
                             "~S touches ~S" (list x1 x2) (list u1 u2))))
    (loop for (x1 y1 x2 y2) in (edges :y-banding)
          do (loop for (u1 v1 u2 v2) in (edges :y-banding)
                   do (holds (or (<= x2 u1) (<= u2 x1) (= x1 u1))
                             "bands ~S and ~S" (list x1 x2) (list u1 u2))
                      (holds (not (and (= x1 u1) (= x2 u2) (= y2 v1)))
                             "~S touches ~S" (list y1 y2) (list v1 v2))))))

(defproperty geometry.region-set.normalize-leaves-other-sets-alone
    ((a (gen-geometry-near-line)) (gap (gen-extent)) (normalize (gen-member :x-banding :y-banding)))
    (:suite :mcclim.properties.geometry)
  (destructuring-bind (x1 y1 x2 y2) (rest a)
    (when (and (= x1 x2) (= y1 y2)) (discard))
    (let ((set (region-union (make-line* x1 y1 x2 y2)
                             (make-line* (+ x1 9 gap) y1 (+ x2 9 gap) y2))))
      (holds (region-set-p set))
      (holds (equal (region-set-regions set)
                    (region-set-regions set :normalize normalize))))))

;;; Printing

(defun geometry-parts (object)
  "The class of OBJECT and all numbers that make it up."
  (list (class-of object)
        (typecase object
          (transformation (multiple-value-list (climi::get-transformation object)))
          (polyline (list (polyline-closed object) (climi::expand-point-seq (polygon-points object))))
          (polygon (climi::expand-point-seq (polygon-points object)))
          (region-set (mapcar #'geometry-parts (region-set-regions object)))
          (t (multiple-value-list (bounding-rectangle* object))))))

(defproperty geometry.printing.readable-objects-are-read-back
    ((object (frequency (1 (gen-point :coordinate #'gen-rational-coordinate)) (1 (gen-line))
                        (1 (gen-rectangle :coordinate #'gen-float-coordinate))
                        (1 (gen-simple-polygon)) (1 (gen-polyline))
                        (2 (gen-geometry-near-rectangle-set))
                        (1 (tuple :union (gen-line) (gen-ellipse :angles nil))) (1 (gen-ellipse))
                        (1 (gen-scaling))))
     (package (gen-member "CLIM-USER" "KEYWORD" "CL-USER")) (margin (gen-integer-in 20 100)))
    (:suite :mcclim.properties.geometry)
  "PRESENT with :ACCEPTABLY prints an expression like this, in whatever package is current."
  (let ((object (realize object)))
    (when (or (eq object +nowhere+) (eq object +identity-transformation+)
              (and (transformationp object) (translation-transformation-p object))
              (and (region-set-p object) (null (rest (region-set-regions object)))))
      (discard))
    (classify (class-name (class-of object)))
    (let* ((*package* (find-package package))
           (text (let ((*print-readably* t) (*print-pretty* t) (*print-right-margin* margin))
                   (prin1-to-string object))))
      (holds (equalp (geometry-parts object) (geometry-parts (read-from-string text)))))))
