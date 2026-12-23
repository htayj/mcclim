(cl:in-package #:clim-properties)

(defun geometry-matrix (transformation)
  (multiple-value-list (climi::get-transformation transformation)))

(define-generator gen-geometry-any-transformation () (kind-predicate :tr)
  (frequency
   (3 (gen-transformation :coordinate #'gen-rational-coordinate))
   (2 (gen-reflection))
   (2 (gen-singular-transformation))
   (1 (tuple :tr (gen-member 1 -1 0) (gen-member 0 1 -1)
             (gen-member 0 1 -1) (gen-member 1 -1 0)
             (gen-coordinate) (gen-coordinate)))))

(defmacro geometry-values= ((&rest expected) form)
  (let ((actual (gensym "ACTUAL")))
    `(let ((,actual (multiple-value-list ,form)))
       (holds (equalp (list ,@expected) ,actual)))))

(defun geometry-close-lists-p (a b)
  (and (= (length a) (length b))
       (every #'geometry-model-close-p a b)))

;;; Composition

(defproperty geometry.transform.compose-associative
    ((a (gen-transformation)) (b (gen-transformation)) (c (gen-transformation)))
    (:suite :mcclim.properties.geometry)
  (let ((a (realize a)) (b (realize b)) (c (realize c)))
    (holds (transformation-equal
            (compose-transformations a (compose-transformations b c))
            (compose-transformations (compose-transformations a b) c)))))

(defproperty geometry.transform.compose-applies-second-first
    ((a (gen-geometry-any-transformation)) (b (gen-geometry-any-transformation))
     (point (gen-point :coordinate #'gen-rational-coordinate)))
    (:suite :mcclim.properties.geometry)
  (let ((a (realize a)) (b (realize b)))
    (multiple-value-bind (x y) (point-position (realize point))
      (multiple-value-bind (bx by) (transform-position b x y)
        (multiple-value-bind (abx aby) (transform-position a bx by)
          (geometry-values= (abx aby)
            (transform-position (compose-transformations a b) x y)))))))

(defproperty geometry.transform.position-matches-matrix
    ((transformation (gen-geometry-any-transformation))
     (point (gen-point :coordinate #'gen-rational-coordinate)))
    (:suite :mcclim.properties.geometry)
  (destructuring-bind (x y) (rest point)
    (multiple-value-bind (mx my)
        (geometry-model-apply (geometry-model-matrix transformation) x y)
      (geometry-values= (mx my) (transform-position (realize transformation) x y)))))

(defproperty geometry.transform.identity-is-unit
    ((transformation (gen-geometry-any-transformation)))
    (:suite :mcclim.properties.geometry)
  (let ((transformation (realize transformation)))
    (holds (transformation-equal
            transformation
            (compose-transformations transformation +identity-transformation+)))
    (holds (transformation-equal
            transformation
            (compose-transformations +identity-transformation+ transformation)))))

(defproperty geometry.transform.inverse-composes-to-identity
    ((transformation (gen-transformation :coordinate #'gen-rational-coordinate)))
    (:suite :mcclim.properties.geometry)
  (let* ((transformation (realize transformation))
         (inverse (invert-transformation transformation)))
    (holds (eq +identity-transformation+ (compose-transformations transformation inverse)))
    (holds (eq +identity-transformation+ (compose-transformations inverse transformation)))))

(defproperty geometry.transform.inverse-matches-model
    ((transformation (gen-transformation :coordinate #'gen-rational-coordinate)))
    (:suite :mcclim.properties.geometry)
  (let ((inverse (invert-transformation (realize transformation))))
    (holds (equalp (geometry-model-inverse (geometry-model-matrix transformation))
                   (geometry-matrix inverse)))
    (holds (transformation-equal
            (realize transformation)
            (invert-transformation
             (apply #'make-transformation (geometry-matrix inverse)))))
    (holds (transformation-equal (realize transformation)
                                 (invert-transformation inverse)))))

(defproperty geometry.transform.inverse-of-composition
    ((a (gen-transformation)) (b (gen-transformation)))
    (:suite :mcclim.properties.geometry)
  (let ((a (realize a)) (b (realize b)))
    (holds (transformation-equal
            (invert-transformation (compose-transformations a b))
            (compose-transformations (invert-transformation b)
                                     (invert-transformation a))))))

(defproperty geometry.transform.invertible-iff-inverse-exists
    ((transformation (gen-geometry-any-transformation)))
    (:suite :mcclim.properties.geometry)
  (let* ((transformation (realize transformation))
         (inverts (handler-case (and (invert-transformation transformation) t)
                    (singular-transformation (condition)
                      (holds (eq transformation
                                 (climi::transformation-error-transformation condition)))
                      nil))))
    (classify (if inverts :invertible :singular))
    (holds (eq inverts (and (invertible-transformation-p transformation) t)))))

(defproperty geometry.transform.compose-with-translation-and-scaling
    ((transformation (gen-geometry-any-transformation))
     (offset (gen-point :coordinate #'gen-rational-coordinate))
     (scale-x (gen-nonzero-rational)) (scale-y (gen-nonzero-rational))
     (origin (gen-point)))
    (:suite :mcclim.properties.geometry)
  (destructuring-bind (dx dy) (rest offset)
    (let* ((matrix (geometry-model-matrix transformation))
           (transformation (realize transformation))
           (ox (second origin)) (oy (third origin))
           (translation (list 1 0 0 1 dx dy))
           (scaling (list scale-x 0 0 scale-y
                          (- ox (* scale-x ox)) (- oy (* scale-y oy))))
           (origin (realize origin)))
      (flet ((check (a b composed)
               (holds (equalp (geometry-model-product a b) (geometry-matrix composed)))))
        (check matrix translation
               (compose-translation-with-transformation transformation dx dy))
        (check translation matrix
               (compose-transformation-with-translation transformation dx dy))
        (check matrix scaling
               (compose-scaling-with-transformation transformation scale-x scale-y origin))
        (check scaling matrix
               (compose-transformation-with-scaling transformation scale-x scale-y origin))))))

(defproperty geometry.transform.compose-with-rotation
    ((transformation (gen-transformation)) (rotation (gen-rotation)) (origin (gen-point)))
    (:suite :mcclim.properties.geometry)
  (let* ((matrix (geometry-model-matrix transformation))
         (transformation (realize transformation))
         (angle (second rotation))
         (ox (second origin)) (oy (third origin))
         (rotation (geometry-model-product
                    (list 1 0 0 1 ox oy)
                    (geometry-model-product (geometry-model-matrix rotation)
                                            (list 1 0 0 1 (- ox) (- oy)))))
         (origin (realize origin)))
    (holds (geometry-close-lists-p
            (geometry-model-product matrix rotation)
            (geometry-matrix
             (compose-rotation-with-transformation transformation angle origin))))
    (holds (geometry-close-lists-p
            (geometry-model-product rotation matrix)
            (geometry-matrix
             (compose-transformation-with-rotation transformation angle origin))))))

;;; Predicates

(defun geometry-axis-aligned-image-p (matrix)
  "True if the unit square maps to a rectangle with sides along the axes."
  (let* ((corners (loop for (x y) in '((0 0) (1 0) (1 1) (0 1))
                        collect (multiple-value-list (geometry-model-apply matrix x y))))
         (xs (remove-duplicates (mapcar #'first corners)))
         (ys (remove-duplicates (mapcar #'second corners))))
    (and (= (length xs) 2) (= (length ys) 2)
         (loop for (a b) in (geometry-edges corners t)
               always (or (= (first a) (first b)) (= (second a) (second b)))))))

(defproperty geometry.transform.predicates-match-matrix
    ((transformation (frequency (3 (gen-geometry-any-transformation))
                                (1 (gen-translation))
                                (1 (gen-scaling))
                                (1 (gen-rectilinear-transformation)))))
    (:suite :mcclim.properties.geometry)
  (let ((matrix (geometry-model-matrix transformation))
        (transformation (realize transformation)))
    (destructuring-bind (mxx mxy myx myy tx ty) matrix
      (flet ((check (name expected actual)
               (when expected (classify name))
               (holds (eq (and expected t) (and actual t)) "~S of ~S" name matrix)))
        (let* ((translation (equalp (list mxx mxy myx myy) '(1 0 0 1)))
               (determinant (determinant mxx mxy myx myy))
               (scaling (and (= 0 mxy myx) (/= 0 determinant))))
          (check :identity (and translation (= 0 tx ty))
                 (identity-transformation-p transformation))
          (check :translation translation (translation-transformation-p transformation))
          (check :invertible (/= 0 determinant) (invertible-transformation-p transformation))
          (check :reflection (minusp determinant)
                 (reflection-transformation-p transformation))
          (check :rigid (and (= 1 (+ (* mxx mxx) (* myx myx)) (+ (* mxy mxy) (* myy myy)))
                             (= 0 (+ (* mxx mxy) (* myx myy))))
                 (rigid-transformation-p transformation))
          (check :scaling scaling (scaling-transformation-p transformation))
          (check :even-scaling (and scaling (= (abs mxx) (abs myy)))
                 (even-scaling-transformation-p transformation))
          (check :rectilinear (geometry-axis-aligned-image-p matrix)
                 (rectilinear-transformation-p transformation)))))))

(defproperty geometry.transform.predicates-form-a-lattice
    ((transformation (gen-geometry-any-transformation)))
    (:suite :mcclim.properties.geometry)
  (let ((transformation (realize transformation)))
    (loop for (narrow wide)
            in '((identity-transformation-p translation-transformation-p)
                 (translation-transformation-p rigid-transformation-p)
                 (translation-transformation-p even-scaling-transformation-p)
                 (even-scaling-transformation-p scaling-transformation-p)
                 (scaling-transformation-p rectilinear-transformation-p)
                 (rectilinear-transformation-p invertible-transformation-p)
                 (rigid-transformation-p invertible-transformation-p))
          do (holds (or (not (funcall narrow transformation))
                        (funcall wide transformation))
                    "~S implies ~S for ~S" narrow wide transformation))))

(defproperty geometry.transform.quarter-turn-class-is-exact
    ((turns (gen-integer-in -4 4)))
    (:suite :mcclim.properties.geometry)
  (let ((turn (make-rotation-transformation (* turns (/ pi 2)))))
    (destructuring-bind (mxx mxy myx myy tx ty) (geometry-matrix turn)
      (declare (ignore tx ty))
      (let ((rectilinear (or (= 0 mxx myy) (= 0 mxy myx))))
        (classify (if rectilinear :rectilinear :rounded))
        (holds (eq rectilinear (and (rectilinear-transformation-p turn) t)))))))

(defproperty geometry.transform.rotation-rigidity-is-exact
    ((rotation (gen-rotation)))
    (:suite :mcclim.properties.geometry)
  (let ((rotation (realize rotation)))
    (destructuring-bind (mxx mxy myx myy tx ty) (geometry-matrix rotation)
      (declare (ignore tx ty))
      (holds (eq (and (= 1 (+ (* mxx mxx) (* myx myx)) (+ (* mxy mxy) (* myy myy)))
                      (= 0 (+ (* mxx mxy) (* myx myy))))
                 (and (rigid-transformation-p rotation) t))))))

(defproperty geometry.transform.undone-rotation-equality-is-exact
    ((rotation (gen-rotation)))
    (:suite :mcclim.properties.geometry)
  (let* ((rotation (realize rotation))
         (undone (compose-transformations rotation (invert-transformation rotation)))
         (matrix (geometry-matrix undone)))
    (holds (geometry-close-lists-p '(1 0 0 1 0 0) matrix))
    (holds (eq (every #'= '(1 0 0 1 0 0) matrix)
               (and (transformation-equal +identity-transformation+ undone) t)))))

(defproperty geometry.transform.untransform-position-inverts
    ((transformation (gen-invertible-transformation :coordinate #'gen-rational-coordinate))
     (point (gen-point :coordinate #'gen-rational-coordinate)))
    (:suite :mcclim.properties.geometry)
  (let ((transformation (realize transformation)))
    (multiple-value-bind (x y) (point-position (realize point))
      (multiple-value-bind (tx ty) (transform-position transformation x y)
        (geometry-values= (x y) (untransform-position transformation tx ty)))
      (multiple-value-bind (tx ty) (untransform-position transformation x y)
        (geometry-values= (x y) (transform-position transformation tx ty))))))

(defproperty geometry.transform.distance-is-linear
    ((transformation (gen-geometry-any-transformation))
     (a (gen-point :coordinate #'gen-rational-coordinate))
     (b (gen-point)) (factor (gen-rational)))
    (:suite :mcclim.properties.geometry)
  (destructuring-bind ((ax ay) (bx by)) (list (rest a) (rest b))
    (let ((transformation (realize transformation)))
      (multiple-value-bind (dax day) (transform-distance transformation ax ay)
        (multiple-value-bind (dbx dby) (transform-distance transformation bx by)
          (geometry-values= ((+ (* factor dax) dbx) (+ (* factor day) dby))
            (transform-distance transformation (+ (* factor ax) bx) (+ (* factor ay) by))))
        (multiple-value-bind (bx* by*) (transform-position transformation bx by)
          (geometry-values= ((+ bx* dax) (+ by* day))
            (transform-position transformation (+ bx ax) (+ by ay))))
        (when (invertible-transformation-p transformation)
          (geometry-values= (ax ay) (untransform-distance transformation dax day)))))))

(defproperty geometry.transform.rectangle-matches-corners
    ((transformation (gen-geometry-any-transformation))
     (a (gen-point)) (b (gen-point :coordinate #'gen-rational-coordinate)))
    (:suite :mcclim.properties.geometry)
  (destructuring-bind ((x1 y1) (x2 y2)) (list (rest a) (rest b))
    (let ((matrix (geometry-model-matrix transformation))
          (transformation (realize transformation)))
      (cond ((geometry-axis-aligned-image-p matrix)
             (classify :rectilinear)
             (multiple-value-bind (left top right bottom)
                 (geometry-extent
                  (loop for (x y) in `((,x1 ,y1) (,x1 ,y2) (,x2 ,y1) (,x2 ,y2))
                        collect (multiple-value-list (geometry-model-apply matrix x y))))
               (geometry-values= (left top right bottom)
                 (transform-rectangle* transformation x1 y1 x2 y2)))
             (multiple-value-bind (left top right bottom)
                 (transform-rectangle* transformation x1 y1 x2 y2)
               (geometry-values= ((min x1 x2) (min y1 y2) (max x1 x2) (max y1 y2))
                 (untransform-rectangle* transformation left top right bottom))))
            (t
             (classify :not-rectilinear)
             (holds (handler-case
                        (progn (transform-rectangle* transformation x1 y1 x2 y2) nil)
                      (climi::rectangle-transformation-error () t))))))))

(defproperty geometry.transform.rectangle-error-names-rectangle
    ((transformation (gen-singular-transformation)) (a (gen-point)) (b (gen-point)))
    (:suite :mcclim.properties.geometry)
  (destructuring-bind ((x1 y1) (x2 y2)) (list (rest a) (rest b))
    (handler-case (transform-rectangle* (realize transformation) x1 y1 x2 y2)
      (climi::rectangle-transformation-error (condition)
        (holds (equal (list x1 y1 x2 y2)
                      (climi::transformation-error-rect condition)))))))

(defproperty geometry.transform.sequences-match-positions
    ((transformation (gen-geometry-any-transformation))
     (points (list (gen-point :coordinate #'gen-rational-coordinate))))
    (:suite :mcclim.properties.geometry)
  (let* ((transformation (realize transformation))
         (coordinates (loop for (nil x y) in points collect x collect y))
         (expected (loop for (nil x y) in points
                         append (multiple-value-list (transform-position transformation x y)))))
    (loop for sequence in (list coordinates
                                (coerce coordinates 'simple-vector)
                                (make-array (length coordinates)
                                            :initial-contents coordinates
                                            :adjustable t))
          do (holds (equalp expected
                            (coerce (climi::transform-positions transformation sequence)
                                    'list)))
             (loop for type in '(list vector)
                   do (holds (equalp expected
                                     (coerce (climi::transform-position-sequence
                                              type transformation sequence)
                                             'list)))))
    (holds (equal coordinates (loop for (nil x y) in points collect x collect y)))))

;;; Angles

(defproperty geometry.transform.rotation-shifts-angles
    ((rotation (gen-rotation)) (angle (gen-integer-in -96 96)))
    (:suite :mcclim.properties.geometry)
  (let ((angle (* angle (/ pi 24)))
        (transformation (realize rotation)))
    (holds (geometry-same-angle-p (+ angle (second rotation))
                                  (climi::transform-angle transformation angle)))
    (holds (geometry-same-angle-p (- angle (second rotation))
                                  (climi::untransform-angle transformation angle)))))

(defproperty geometry.transform.untransform-angle-inverts
    ((transformation (gen-invertible-transformation)) (angle (gen-integer-in -96 96)))
    (:suite :mcclim.properties.geometry)
  (let ((angle (* angle (/ pi 24)))
        (transformation (realize transformation)))
    (classify (if (reflection-transformation-p transformation) :reflection :direct))
    (holds (geometry-same-angle-p
            angle
            (climi::untransform-angle transformation
                                      (climi::transform-angle transformation angle))))))

(defproperty geometry.transform.reflection-reverses-angles
    ((a (gen-point)) (direction (gen-point))
     (angle (gen-integer-in -96 96)) (step (gen-integer-in 1 47)))
    (:suite :mcclim.properties.geometry)
  (destructuring-bind ((x y) (dx dy)) (list (rest a) (rest direction))
    (when (= 0 dx dy) (discard))
    (let ((reflection (make-reflection-transformation* x y (+ x dx) (+ y dy)))
          (angle (* angle (/ pi 24)))
          (step (* step (/ pi 24))))
      (holds (geometry-same-angle-p
              (- (climi::transform-angle reflection angle) step)
              (climi::transform-angle reflection (+ angle step)))))))

;;; Constructors

(defproperty geometry.transform.three-points-determine-transformation
    ((points (tuple (gen-vertex #'gen-coordinate) (gen-vertex #'gen-coordinate)
                    (gen-vertex #'gen-coordinate)))
     (collinear (gen-member nil nil nil t))
     (images (tuple (gen-vertex #'gen-coordinate) (gen-vertex #'gen-coordinate)
                    (gen-vertex #'gen-coordinate))))
    (:suite :mcclim.properties.geometry)
  (destructuring-bind (a b c) points
    (let* ((points (if collinear
                       (list a b (list (- (* 3 (first b)) (* 2 (first a)))
                                       (- (* 3 (second b)) (* 2 (second a)))))
                       (list a b c)))
           (transformation (handler-case
                               (apply #'make-3-point-transformation*
                                      (alexandria:flatten (append points images)))
                             (transformation-underspecified () nil))))
      (classify (if (collinear-p points) :collinear :independent))
      (holds (eq (null transformation) (collinear-p points)))
      (when transformation
        (loop for (x y) in points
              for (image-x image-y) in images
              do (geometry-values= (image-x image-y)
                   (transform-position transformation x y)))
        (holds (transformation-equal
                transformation
                (apply #'make-3-point-transformation
                       (loop for (x y) in (append points images)
                             collect (make-point x y)))))))))

(defproperty geometry.transform.reflection-fixes-its-axis
    ((a (gen-point)) (b (gen-point)) (point (gen-point)))
    (:suite :mcclim.properties.geometry)
  (destructuring-bind ((x1 y1) (x2 y2) (x y)) (mapcar #'rest (list a b point))
    (let ((reflection (handler-case (make-reflection-transformation* x1 y1 x2 y2)
                        (reflection-underspecified () nil))))
      (holds (eq (null reflection) (equal a b)))
      (when reflection
        (geometry-values= (x1 y1) (transform-position reflection x1 y1))
        (geometry-values= (x2 y2) (transform-position reflection x2 y2))
        (holds (reflection-transformation-p reflection))
        (holds (rigid-transformation-p reflection))
        (holds (identity-transformation-p (compose-transformations reflection reflection)))
        (multiple-value-bind (rx ry) (transform-position reflection x y)
          (holds (= 0 (+ (* (- rx x) (- x2 x1)) (* (- ry y) (- y2 y1))))
                 "the image ~S of ~S is not across the axis" (list rx ry) (list x y)))))))
