(cl:in-package #:clim-properties)

;;; An evaluator for region descriptors that shares no code with McCLIM. It
;;; follows the set definitions in exact arithmetic and answers :IN, :OUT or,
;;; where representations may differ, :BOUNDARY.

;;; Transformation descriptors as matrices

(defun geometry-model-matrix (descriptor)
  (ecase (first descriptor)
    (:tr (rest descriptor))
    (:rotation (let ((c (cos (second descriptor))) (s (sin (second descriptor))))
                 (list c (- s) s c 0 0)))))

(defun geometry-model-apply (matrix x y)
  (destructuring-bind (mxx mxy myx myy tx ty) matrix
    (values (+ (* mxx x) (* mxy y) tx)
            (+ (* myx x) (* myy y) ty))))

(defun geometry-model-inverse (matrix)
  (destructuring-bind (mxx mxy myx myy tx ty) matrix
    (let* ((determinant (- (* mxx myy) (* mxy myx)))
           (a (/ myy determinant)) (b (- (/ mxy determinant)))
           (c (- (/ myx determinant))) (d (/ mxx determinant)))
      (list a b c d (- (+ (* a tx) (* b ty))) (- (+ (* c tx) (* d ty)))))))

(defun geometry-model-product (a b)
  "The matrix that applies B, then A."
  (flet ((column (x y constant)
           (destructuring-bind (mxx mxy myx myy tx ty) a
             (list (+ (* mxx x) (* mxy y) (* constant tx))
                   (+ (* myx x) (* myy y) (* constant ty))))))
    (destructuring-bind (mxx mxy myx myy tx ty) b
      (destructuring-bind ((a c) (b d) (e f))
          (list (column mxx myx 0) (column mxy myy 0) (column tx ty 1))
        (list a b c d e f)))))

(defun geometry-model-close-p (a b &optional (tolerance 1d-9))
  (<= (abs (- a b)) (* tolerance (max 1 (abs a) (abs b)))))

;;; Leaves

(defun geometry-edges (vertices closed)
  (loop for (a . more) on vertices
        for b = (cond (more (first more)) (closed (first vertices)))
        when (and b (not (equal a b)))
          collect (list a b)))

(defun geometry-model-polygon (vertices x y)
  (let ((inside nil)
        (point (list x y)))
    (loop for (a b) in (geometry-edges vertices t)
          do (when (point-on-segment-p point a b)
               (return-from geometry-model-polygon :boundary))
             (when (and (not (eq (> (second a) y) (> (second b) y)))
                        (< x (+ (first a)
                                (/ (* (- y (second a)) (- (first b) (first a)))
                                   (- (second b) (second a))))))
               (setf inside (not inside))))
    (if inside :in :out)))

(defun geometry-model-rectangle (left top width height x y)
  (let ((right (+ left width)) (bottom (+ top height)))
    (cond ((and (< left x right) (< top y bottom)) :in)
          ((and (<= left x right) (<= top y bottom)) :boundary)
          (t :out))))

(defun geometry-model-sector (start end dx dy)
  "Whether a direction lies between two angles, which grow from the x axis toward
negative y, as CLIM's do on a sheet whose y grows down."
  (if (= 0 dx dy)
      :boundary
      (let* ((turn (* 2 pi))
             (angle (mod (atan (float (- dy) 1d0) (float dx 1d0)) turn))
             (offset (mod (- angle start) turn))
             (extent (mod (- end start) turn)))
        (cond ((or (< (min offset (- turn offset)) 1d-9)
                   (< (abs (- offset extent)) 1d-9))
               :boundary)
              ((< offset extent) :in)
              (t :out)))))

(defun geometry-model-intersection (a b)
  (cond ((or (eq a :out) (eq b :out)) :out)
        ((and (eq a :in) (eq b :in)) :in)
        (t :boundary)))

(defun geometry-model-union (a b)
  (cond ((or (eq a :in) (eq b :in)) :in)
        ((and (eq a :out) (eq b :out)) :out)
        (t :boundary)))

(defun geometry-model-complement (a)
  (ecase a (:in :out) (:out :in) (:boundary :boundary)))

(defun geometry-model-ellipse (descriptor x y pads)
  (destructuring-bind (cx cy r1dx r1dy r2dx r2dy start end) descriptor
    (let ((inverse (geometry-model-inverse (list r1dx r2dx r1dy r2dy 0 0)))
          (dx (- x cx)) (dy (- y cy)))
      (flet ((norm (x y)
               (multiple-value-bind (u v) (geometry-model-apply inverse x y)
                 (+ (* u u) (* v v)))))
        (let* ((norm (norm dx dy))
               (pad (loop for (px py) in pads maximize (norm px py)))
               (disc (cond ((< norm 99999/100000) :in)
                           ((<= norm (+ 100001/100000 (or pad 0))) :boundary)
                           (t :out))))
          (if start
              (geometry-model-intersection disc (geometry-model-sector start end dx dy))
              disc))))))

;;; Expressions

(defun geometry-model-member (descriptor x y &key (on-path :boundary) (pads '((1 1))))
  "Where (X Y) lies in the region DESCRIPTOR stands for. ON-PATH is the answer on
a path or point; the default suits samples meant for areas.

PADS lists the vectors by which McCLIM may widen an ellipse, one for each
coordinate system it passed through; points in the widened rim are :BOUNDARY.
Pass NIL for the ellipse of the specification."
  (flet ((recur (descriptor)
           (geometry-model-member descriptor x y :on-path on-path :pads pads))
         (on-segments-p (edges)
           (loop for (a b) in edges
                   thereis (point-on-segment-p (list x y) a b))))
    (destructuring-bind (kind &rest arguments) descriptor
      (ecase kind
        (:point (if (equal (list x y) arguments) on-path :out))
        (:rect (destructuring-bind (left top width height) arguments
                 (geometry-model-rectangle left top width height x y)))
        (:line (destructuring-bind (x1 y1 x2 y2) arguments
                 (if (on-segments-p (geometry-edges `((,x1 ,y1) (,x2 ,y2)) nil))
                     on-path
                     :out)))
        (:polygon (geometry-model-polygon arguments x y))
        (:polyline (if (on-segments-p (geometry-edges (rest arguments) (first arguments)))
                       on-path
                       :out))
        (:ellipse (geometry-model-ellipse arguments x y pads))
        (:rectangle-set (reduce #'geometry-model-union (mapcar #'recur arguments)))
        (:union (geometry-model-union (recur (first arguments)) (recur (second arguments))))
        (:intersection (geometry-model-intersection (recur (first arguments))
                                                    (recur (second arguments))))
        (:difference (geometry-model-intersection
                      (recur (first arguments))
                      (geometry-model-complement (recur (second arguments)))))
        (:transform
         (let ((inverse (geometry-model-inverse (geometry-model-matrix (first arguments)))))
           (multiple-value-bind (x y) (geometry-model-apply inverse x y)
             (geometry-model-member
              (second arguments) x y
              :on-path on-path
              :pads (when pads
                      (cons '(1 1)
                            (loop for (px py) in pads
                                  collect (multiple-value-list
                                           (geometry-model-apply
                                            (append (subseq inverse 0 4) '(0 0))
                                            px py)))))))))))))

;;; Samples

(defun geometry-model-corners (descriptor &optional (matrix '(1 0 0 1 0 0)))
  "Points whose bounding box holds every leaf of DESCRIPTOR."
  (labels ((image (points)
             (loop for (x y) in points
                   collect (multiple-value-list (geometry-model-apply matrix x y))))
           (box (x y width height)
             (image `((,x ,y) (,(+ x width) ,y) (,x ,(+ y height))
                      (,(+ x width) ,(+ y height))))))
    (destructuring-bind (kind &rest arguments) descriptor
      (ecase kind
        (:point (image (list arguments)))
        (:rect (apply #'box arguments))
        (:line (image (list (subseq arguments 0 2) (subseq arguments 2))))
        (:polygon (image arguments))
        (:polyline (image (rest arguments)))
        (:ellipse
         (destructuring-bind (cx cy r1dx r1dy r2dx r2dy start end) arguments
           (declare (ignore start end))
           (let ((rx (+ (abs r1dx) (abs r2dx))) (ry (+ (abs r1dy) (abs r2dy))))
             (box (- cx rx) (- cy ry) (* 2 rx) (* 2 ry)))))
        ((:rectangle-set :union :intersection :difference)
         (loop for argument in arguments
               append (geometry-model-corners argument matrix)))
        (:transform
         (geometry-model-corners
          (second arguments)
          (geometry-model-product matrix (geometry-model-matrix (first arguments)))))))))

(defun geometry-extent (points)
  (loop for (x y) in points
        minimize x into left minimize y into top
        maximize x into right maximize y into bottom
        finally (return (values left top right bottom))))

(defparameter *geometry-lattice* 24)

(defun geometry-lattice (descriptor)
  "Sample points over the leaves of DESCRIPTOR and a margin around them."
  (multiple-value-bind (left top right bottom)
      (geometry-extent (geometry-model-corners descriptor))
    (let ((dx (/ (+ (- right left) 2) *geometry-lattice*))
          (dy (/ (+ (- bottom top) 2) *geometry-lattice*)))
      (loop for column below *geometry-lattice*
            nconc (loop for row below *geometry-lattice*
                        collect (list (+ left -1 (* dx (+ column 1/3)))
                                      (+ top -1 (* dy (+ row 1/7)))))))))

(defun geometry-path-edges (descriptor &optional (matrix '(1 0 0 1 0 0)))
  "The edges of every path in DESCRIPTOR, transformed."
  (flet ((image (edges)
           (loop for edge in edges
                 collect (loop for (x y) in edge
                               collect (multiple-value-list
                                        (geometry-model-apply matrix x y))))))
    (destructuring-bind (kind &rest arguments) descriptor
      (ecase kind
        ((:point :rect :polygon :ellipse) '())
        (:line (image (geometry-edges (list (subseq arguments 0 2) (subseq arguments 2)) nil)))
        (:polyline (image (geometry-edges (rest arguments) (first arguments))))
        ((:rectangle-set :union :intersection :difference)
         (loop for argument in arguments
               append (geometry-path-edges argument matrix)))
        (:transform
         (geometry-path-edges
          (second arguments)
          (geometry-model-product matrix (geometry-model-matrix (first arguments)))))))))

(defun geometry-path-samples (descriptor)
  "Triples of a point on a path and its two neighbours on the same line, also
beyond the ends of the edge. A path crosses another in a point that the
dimensionality rule may add or drop, so a sample counts only if the model gives
all three the same answer for every leaf."
  (loop for (a b) in (geometry-path-edges descriptor)
        nconc (loop for position in '(-97/53 -31/89 1/97 11/53 23/59 41/67 64/83 88/89 101/83 151/59)
                    collect (loop for offset in '(0 -1/1000000 1/1000000)
                                  for s = (+ position offset)
                                  collect (loop for p in a
                                                for q in b
                                                collect (+ p (* s (- q p))))))))

(defun geometry-leaf-answers (descriptor x y)
  "What the model says of (X Y) for every leaf of DESCRIPTOR."
  (case (first descriptor)
    ((:rectangle-set :union :intersection :difference)
     (loop for argument in (rest descriptor)
           append (geometry-leaf-answers argument x y)))
    (:transform
     (multiple-value-bind (x y)
         (geometry-model-apply
          (geometry-model-inverse (geometry-model-matrix (second descriptor))) x y)
       (geometry-leaf-answers (third descriptor) x y)))
    (t (list (geometry-model-member descriptor x y :on-path :in)))))

(defun geometry-model-on-path (descriptor sample)
  (destructuring-bind (answers . others)
      (loop for (x y) in sample
            collect (geometry-leaf-answers descriptor x y))
    (if (every (lambda (other) (equal answers other)) others)
        (destructuring-bind (x y) (first sample)
          (geometry-model-member descriptor x y :on-path :in))
        :boundary)))

(defun geometry-member-p (region x y)
  (and (region-contains-position-p region x y) t))

(defun geometry-agreement-p (expected region x y)
  (or (eq expected :boundary)
      (eq (eq expected :in) (geometry-member-p region x y))))

(defun geometry-check-lattice (descriptor region &key (pads '((1 1))))
  "Compare REGION with the model of DESCRIPTOR away from paths."
  (let ((counted 0))
    (loop for (x y) in (geometry-lattice descriptor)
          for expected = (geometry-model-member descriptor x y :pads pads)
          do (holds (geometry-agreement-p expected region x y)
                    "the model of ~S says ~S" descriptor expected)
             (when (eq expected :in)
               (incf counted)))
    (classify (if (plusp counted) :area-sampled :nothing-inside))))

(defun geometry-near-segment-p (x y x1 y1 x2 y2)
  (let* ((dx (- x2 x1)) (dy (- y2 y1))
         (length (+ (* dx dx) (* dy dy)))
         (s (alexandria:clamp (/ (+ (* (- x x1) dx) (* (- y y1) dy)) length) 0 1))
         (ex (- x x1 (* s dx))) (ey (- y y1 (* s dy))))
    (< (+ (* ex ex) (* ey ey)) 1d-8)))

(defun geometry-near-path-p (region x y)
  "Whether REGION, whose paths may have rounded coordinates, holds (X Y)."
  (flet ((near-p (member) (geometry-near-path-p member x y)))
    (typecase region
      (climi::standard-region-union (some #'near-p (region-set-regions region)))
      (climi::standard-region-intersection (every #'near-p (region-set-regions region)))
      (path (map-over-polygon-segments
             (lambda (x1 y1 x2 y2)
               (when (geometry-near-segment-p x y x1 y1 x2 y2)
                 (return-from geometry-near-path-p t)))
             region)
       nil)
      (t (geometry-member-p region x y)))))

(defun geometry-check-rounded-paths (descriptor region)
  "Like GEOMETRY-CHECK-PATHS for results with rounded coordinates."
  (loop for sample in (geometry-path-samples descriptor)
        for expected = (geometry-model-on-path descriptor sample)
        for (x y) = (first sample)
        do (classify (list :on-path expected))
           (holds (or (eq expected :boundary)
                      (eq (eq expected :in) (geometry-near-path-p region x y)))
                  "~S at ~S: the model of ~S says ~S" region (list x y) descriptor expected)))

(defun geometry-check-paths (descriptor region)
  "Compare REGION with the model of DESCRIPTOR along its paths."
  (loop for sample in (geometry-path-samples descriptor)
        for expected = (geometry-model-on-path descriptor sample)
        for (x y) = (first sample)
        do (classify (list :on-path expected))
           (holds (geometry-agreement-p expected region x y)
                  "the model of ~S says ~S" descriptor expected)))

;;; Shapes

(defun geometry-dimension (region)
  "0, 1 or 2, or NIL for the empty region. Region sets take the largest
dimension of their members."
  (cond ((eq region +nowhere+) nil)
        ((pointp region) 0)
        ((pathp region) 1)
        ((areap region) 2)
        ((typep region 'climi::standard-region-complement) 2)
        ((typep region 'climi::standard-region-intersection)
         (loop for member in (region-set-regions region)
               minimize (or (geometry-dimension member) 0)))
        (t (loop for member in (region-set-regions region)
                 for dimension = (geometry-dimension member)
                 when dimension maximize dimension))))

(defun geometry-dimensions (region)
  "The dimensions of the members of a union, or of REGION itself."
  (if (typep region 'climi::standard-region-union)
      (remove-duplicates (mapcar #'geometry-dimension (region-set-regions region)))
      (list (geometry-dimension region))))

(defun geometry-same-angle-p (a b)
  (let ((difference (mod (- a b) (* 2 pi))))
    (< (min difference (- (* 2 pi) difference)) 1d-9)))
