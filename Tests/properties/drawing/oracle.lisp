(cl:in-package #:clim-properties)

;;; A model of what drawing may change. Each shape has a classifier, a function
;;; of a square's left, top, right and bottom that answers :IN if the square lies
;;; in the ideal shape, :OUT if their interiors are disjoint and :EDGE otherwise.
;;; It shares no code with McCLIM. Squares that only touch a shape are :OUT.

;;; Convex polygons as lists of (x y)

(defun drawing-side (a b x y)
  (- (* (- (first b) (first a)) (- y (second a)))
     (* (- (second b) (second a)) (- x (first a)))))

(defun drawing-square-meets-convex-p (points left top right bottom)
  "Whether the interiors of the square and the convex hull of POINTS meet, by
separating axes. A segment counts as its own interior."
  (and (loop for (x) in points thereis (< x right))
       (loop for (x) in points thereis (> x left))
       (loop for (nil y) in points thereis (< y bottom))
       (loop for (nil y) in points thereis (> y top))
       (loop for (a . more) on points
             for b = (or (first more) (first points))
             never (let ((low (min 0 (loop for (x y) in points
                                           minimize (drawing-side a b x y))))
                         (high (max 0 (loop for (x y) in points
                                            maximize (drawing-side a b x y))))
                         (p (drawing-side a b left top))
                         (q (drawing-side a b right top))
                         (r (drawing-side a b right bottom))
                         (s (drawing-side a b left bottom)))
                     (and (not (= 0 p q r s))
                          (or (>= (min p q r s) high) (<= (max p q r s) low)))))))

(defun drawing-square-in-convex-p (points left top right bottom)
  (let ((sides (loop for (a . more) on points
                     for b = (or (first more) (first points))
                     append (list (drawing-side a b left top) (drawing-side a b right top)
                                  (drawing-side a b right bottom)
                                  (drawing-side a b left bottom)))))
    (or (every (complement #'minusp) sides) (every (complement #'plusp) sides))))

;;; Filled shapes

(defun drawing-polygon-classifier (vertices)
  (let ((edges (loop for edge in (geometry-edges vertices t)
                     collect (list (multiple-value-list (geometry-extent edge)) edge))))
    (lambda (left top right bottom)
      (if (loop for ((x1 y1 x2 y2) edge) in edges
                  thereis (and (<= x1 right) (<= left x2) (<= y1 bottom) (<= top y2)
                               (drawing-square-meets-convex-p edge left top right bottom)))
          :edge
          (geometry-model-polygon vertices (/ (+ left right) 2) (/ (+ top bottom) 2))))))

(defun drawing-ellipse-norm (inverse dx dy)
  (multiple-value-bind (u v) (geometry-model-apply inverse dx dy)
    (+ (* u u) (* v v))))

(defun drawing-least-norm (inverse ax ay bx by)
  "The least norm on the segment from A to B; the norm is quadratic along it."
  (let* ((start (drawing-ellipse-norm inverse ax ay))
         (middle (drawing-ellipse-norm inverse (/ (+ ax bx) 2) (/ (+ ay by) 2)))
         (end (drawing-ellipse-norm inverse bx by))
         (curvature (* 2 (+ start end (* -2 middle))))
         (slope (- (* 4 middle) (* 3 start) end))
         (s (if (plusp curvature)
                (alexandria:clamp (/ (- slope) (* 2 curvature)) 0 1)
                0)))
    (+ start (* slope s) (* curvature s s))))

(defun drawing-direction (angle)
  "The unit vector at ANGLE, which grows counterclockwise on the screen."
  (list (cos (float angle 1d0)) (- (sin (float angle 1d0)))))

(defun drawing-ellipse-classifier (descriptor)
  (destructuring-bind (cx cy r1dx r1dy r2dx r2dy start end) descriptor
    (let* ((inverse (geometry-model-inverse (list r1dx r2dx r1dy r2dy 0 0)))
           (reach (* 1000 (+ (abs r1dx) (abs r1dy) (abs r2dx) (abs r2dy) 100)))
           (rays (when start
                   (loop for angle in (list start end)
                         for (dx dy) = (drawing-direction angle)
                         collect (list '(0 0) (list (* reach dx) (* reach dy)))))))
      (lambda (left top right bottom)
        (let* ((left (- left cx)) (right (- right cx))
               (top (- top cy)) (bottom (- bottom cy))
               (disc
                 (cond ((< (max (drawing-ellipse-norm inverse left top)
                                (drawing-ellipse-norm inverse right top)
                                (drawing-ellipse-norm inverse right bottom)
                                (drawing-ellipse-norm inverse left bottom))
                           1)
                        :in)
                       ((and (<= left 0 right) (<= top 0 bottom)) :edge)
                       ((>= (min (drawing-least-norm inverse left top right top)
                                 (drawing-least-norm inverse right top right bottom)
                                 (drawing-least-norm inverse right bottom left bottom)
                                 (drawing-least-norm inverse left bottom left top))
                            1)
                        :out)
                       (t :edge)))
               (sector
                 (cond ((or (null start) (eq disc :out)) :in)
                       ((loop for ray in rays
                                thereis (drawing-square-meets-convex-p
                                         ray left top right bottom))
                        :edge)
                       (t (geometry-model-sector start end (/ (+ left right) 2)
                                                 (/ (+ top bottom) 2))))))
          (cond ((or (eq disc :out) (eq sector :out)) :out)
                ((and (eq disc :in) (eq sector :in)) :in)
                (t :edge)))))))

;;; Strokes

(defvar *drawing-check-known-failures* nil
  "True to judge also the pixels of strokes that a known failure gets wrong.")

;;; A stroke is a list of pieces of the path, each a pair of points.

(defun drawing-distance (a b)
  (let ((dx (- (first b) (first a))) (dy (- (second b) (second a))))
    (sqrt (float (+ (* dx dx) (* dy dy)) 1d0))))

(defun drawing-toward (a b distance)
  "The point at DISTANCE from A on the ray through B."
  (let ((s (/ distance (drawing-distance a b))))
    (list (+ (first a) (* s (- (first b) (first a))))
          (+ (second a) (* s (- (second b) (second a)))))))

(defun drawing-band (a b half &optional (extension 0))
  "The rectangle within HALF of the segment, lengthened by EXTENSION."
  (let* ((length (drawing-distance a b))
         (ux (/ (- (first b) (first a)) length)) (uy (/ (- (second b) (second a)) length))
         (ax (- (first a) (* extension ux))) (ay (- (second a) (* extension uy)))
         (bx (+ (first b) (* extension ux))) (by (+ (second b) (* extension uy)))
         (nx (* half (- uy))) (ny (* half ux)))
    (list (list (+ ax nx) (+ ay ny)) (list (+ bx nx) (+ by ny))
          (list (- bx nx) (- by ny)) (list (- ax nx) (- ay ny)))))

(defun drawing-square-meets-disc-p (center radius left top right bottom)
  (destructuring-bind (x y) center
    (let ((dx (- x (alexandria:clamp x left right)))
          (dy (- y (alexandria:clamp y top bottom))))
      (< (+ (* dx dx) (* dy dy)) (* radius radius)))))

(defun drawing-square-in-disc-p (center radius left top right bottom)
  (destructuring-bind (x y) center
    (let ((dx (max (abs (- left x)) (abs (- right x))))
          (dy (max (abs (- top y)) (abs (- bottom y)))))
      (<= (+ (* dx dx) (* dy dy)) (* radius radius)))))

(defun drawing-miter-tip (a vertex b thickness)
  "The tip of the miter joint at VERTEX, or NIL if the path is straight there."
  (destructuring-bind ((ux uy) (wx wy))
      (loop for (from to) in (list (list a vertex) (list vertex b))
            for length = (drawing-distance from to)
            collect (list (/ (- (first to) (first from)) length)
                          (/ (- (second to) (second from)) length)))
    (let ((across (drawing-distance (list wx wy) (list ux uy)))
          (along (drawing-distance '(0 0) (list (+ ux wx) (+ uy wy)))))
      (when (and (> across 1d-6) (> along 1d-6))
        (let ((s (/ thickness along across)))
          (list (+ (first vertex) (* s (- ux wx)))
                (+ (second vertex) (* s (- uy wy)))))))))

(defun drawing-boxed (points &optional (margin 0))
  "The box around POINTS, grown by MARGIN, and POINTS as double floats."
  (let ((points (loop for (x y) in points collect (list (float x 1d0) (float y 1d0)))))
    (multiple-value-bind (left top right bottom) (geometry-extent points)
      (list (list (- left margin) (- top margin) (+ right margin) (+ bottom margin))
            points))))

(defun drawing-find-boxed (test boxed left top right bottom)
  "Whether TEST holds for one of BOXED whose box meets the square."
  (loop for ((x1 y1 x2 y2) points) in boxed
          thereis (and (< x1 right) (< left x2) (< y1 bottom) (< top y2)
                       (funcall test points left top right bottom))))

(defun drawing-stroke-classifier (pieces thickness cap &key discs tips)
  "PIECES may be inked with the caps CAP; DISCS are points around which a joint
may be inked, and TIPS pairs of a vertex and the tip of its miter."
  (let* ((half (/ thickness 2))
         (proper (remove-if (lambda (piece) (equal (first piece) (second piece))) pieces))
         (cores (loop for (a b) in proper
                      collect (drawing-boxed (drawing-band a b half))))
         (covers (loop for (a b) in (append proper tips)
                       collect (drawing-boxed
                                (drawing-band a b half (if (eq cap :square) half 0)))))
         (discs (loop for disc in (append discs
                                          (when (eq cap :round) (apply #'append proper)))
                      collect (drawing-boxed (list disc) half)))
         (specks (loop for (a b) in pieces
                       when (equal a b) collect (drawing-boxed (list a) thickness))))
    (lambda (left top right bottom)
      (flet ((find-boxed (test boxed)
               (drawing-find-boxed test boxed left top right bottom))
             (disc-test (radius)
               (lambda (points left top right bottom)
                 (drawing-square-meets-disc-p (first points) radius
                                              left top right bottom))))
        (cond ((find-boxed #'drawing-square-in-convex-p cores) :in)
              ((or (find-boxed #'drawing-square-meets-convex-p covers)
                   (find-boxed (disc-test half) discs)
                   (find-boxed (disc-test thickness) specks))
               :edge)
              (t :out))))))

(defun drawing-dash-pieces (a b dashes)
  "The inked pieces of the segment; dashing starts at A. A piece of no length at B
stands for the dash that is drawn if a gap ends there."
  (if (or (null dashes) (equal a b))
      (list (list a b))
      (let ((pattern (coerce dashes 'list)) (length (drawing-distance a b)))
        (loop with position = 0
              for index from 0
              for next = (+ position (nth (mod index (length pattern)) pattern))
              while (if *drawing-check-known-failures*
                        (< position length)
                        (<= position length))
              when (evenp index)
                collect (list (drawing-toward a b position)
                              (drawing-toward a b (min next length)))
              do (setf position next)))))

(defparameter *drawing-arc-pieces* 48)

(defun drawing-arc-points (descriptor)
  "Points along the arc from its start angle to its end angle."
  (destructuring-bind (cx cy r1dx r1dy r2dx r2dy start end) descriptor
    (let* ((turn (* 2 pi))
           (inverse (geometry-model-inverse (list r1dx r2dx r1dy r2dy 0 0)))
           (direction (if (plusp (- (* r1dx r2dy) (* r1dy r2dx))) -1 1)))
      (flet ((parameter (angle)
               (destructuring-bind (dx dy) (drawing-direction angle)
                 (multiple-value-bind (u v) (geometry-model-apply inverse dx dy)
                   (atan v u)))))
        (let* ((from (if start (parameter start) 0d0))
               (sweep (if start
                          (mod (* direction (- (parameter end) from)) turn)
                          turn)))
          (loop for index from 0 to *drawing-arc-pieces*
                for s = (+ from (* direction sweep (/ index *drawing-arc-pieces*)))
                collect (list (+ cx (* r1dx (cos s)) (* r2dx (sin s)))
                              (+ cy (* r1dy (cos s)) (* r2dy (sin s))))))))))

(defun drawing-rectangle-vertices (rectangle)
  (destructuring-bind (x y width height) (rest rectangle)
    (list (list x y) (list (+ x width) y)
          (list (+ x width) (+ y height)) (list x (+ y height)))))

(defun drawing-outline-overlaps-itself-p (vertices thickness)
  "Whether the parallel curve on one side of the closed path turns around on some
edge, because the edge is short for the thickness and the angles at its ends."
  (let ((count (length vertices)))
    (flet ((vertex (index) (nth (mod index count) vertices)))
      (loop for index below count
            for (a b c d) = (loop for offset from -1 to 2 collect (vertex (+ index offset)))
            thereis (<= (drawing-distance b c)
                        (* (/ thickness 2)
                           (+ (drawing-half-cotangent a b c)
                              (drawing-half-cotangent b c d))))))))

(defun drawing-half-cotangent (a vertex b)
  "The cotangent of half the angle at VERTEX, or a huge number if it is zero."
  (let* ((to-a (drawing-toward vertex a 1)) (to-b (drawing-toward vertex b 1))
         (apart (drawing-distance to-a to-b)))
    (/ (sqrt (max 0d0 (- 4 (* apart apart)))) (max apart 1d-9))))

(defun drawing-outline-classifier (vertices line-style)
  "Dashes may restart at a vertex, so a dashed outline is inked nowhere for sure."
  (destructuring-bind (thickness cap joint dashes) (rest line-style)
    (let* ((edges (geometry-edges vertices t))
           (tips (when (eq joint :miter)
                   (loop for (a v) in edges
                         for (nil b) in (append (rest edges) (list (first edges)))
                         for tip = (drawing-miter-tip a v b thickness)
                         when tip collect (list v tip))))
           (classifier (drawing-stroke-classifier
                        edges thickness (if dashes cap :butt)
                        :discs vertices :tips tips)))
      (if (or dashes
              (and (not *drawing-check-known-failures*)
                   (drawing-outline-overlaps-itself-p vertices thickness)))
          (drawing-without-inside classifier)
          classifier))))

(defun drawing-without-inside (classifier)
  (lambda (left top right bottom)
    (if (eq (funcall classifier left top right bottom) :out) :out :edge)))

(defun drawing-arc-joints (descriptor)
  "The points a quarter turn apart, from the start and from the long axis, at which
the renderer may join pieces of the arc."
  (destructuring-bind (cx cy r1dx r1dy r2dx r2dy start end) descriptor
    (declare (ignore end))
    (let* ((axis (/ (atan (float (* 2 (+ (* r1dx r2dx) (* r1dy r2dy))) 1d0)
                          (float (- (+ (* r1dx r1dx) (* r1dy r1dy))
                                    (+ (* r2dx r2dx) (* r2dy r2dy)))
                                 1d0))
                    2))
           (from (destructuring-bind (dx dy) (drawing-direction (or start 0))
                   (multiple-value-bind (u v)
                       (geometry-model-apply
                        (geometry-model-inverse (list r1dx r2dx r1dy r2dy 0 0)) dx dy)
                     (atan v u)))))
      (loop for base in (list from axis)
            nconc (loop for quarter below 4
                        for s = (+ base (* quarter (/ pi 2)))
                        collect (list (+ cx (* r1dx (cos s)) (* r2dx (sin s)))
                                      (+ cy (* r1dy (cos s)) (* r2dy (sin s)))))))))

(defun drawing-doubting-joints (classifier joints radius)
  (lambda (left top right bottom)
    (let ((answer (funcall classifier left top right bottom)))
      (if (and (eq answer :in)
               (loop for joint in joints
                       thereis (drawing-square-meets-disc-p joint radius
                                                            left top right bottom)))
          :edge
          answer))))

(defun drawing-arc-classifier (descriptor line-style)
  (destructuring-bind (thickness cap joint dashes) (rest line-style)
    (declare (ignore joint))
    (let* ((points (drawing-arc-points descriptor))
           (classifier (drawing-stroke-classifier
                        (geometry-edges points nil) thickness (if (eq cap :butt) :butt :round)
                        :discs (if (eq cap :square)
                                   points
                                   (butlast (rest points)))
                        :tips (when (eq cap :square)
                                (loop for (end inner) in (list (subseq points 0 2)
                                                               (reverse (last points 2)))
                                      unless (equal end inner)
                                        collect (list end (drawing-toward
                                                           end inner (- (/ thickness 2)))))))))
      (cond (dashes (drawing-without-inside classifier))
            (*drawing-check-known-failures* classifier)
            (t (drawing-doubting-joints classifier (drawing-arc-joints descriptor)
                                        thickness))))))

(defun drawing-dash-pattern (line-style)
  (line-style-dashes (realize line-style)))

(defun drawing-shape-classifier (shape filled line-style)
  "The classifier of the region descriptor SHAPE drawn as a DRAW- function does."
  (destructuring-bind (kind &rest arguments) shape
    (ecase kind
      ((:rect :polygon)
       (let ((vertices (if (eq kind :rect) (drawing-rectangle-vertices shape) arguments)))
         (if filled
             (drawing-polygon-classifier vertices)
             (drawing-outline-classifier vertices line-style))))
      (:ellipse (if filled
                    (drawing-ellipse-classifier arguments)
                    (drawing-arc-classifier arguments line-style)))
      (:line (destructuring-bind (x1 y1 x2 y2) arguments
               (drawing-stroke-classifier
                (drawing-dash-pieces (list x1 y1) (list x2 y2)
                                     (drawing-dash-pattern line-style))
                (second line-style) (third line-style))))
      (:point (let ((radius (/ (second line-style) 2)))
                (lambda (left top right bottom)
                  (cond ((drawing-square-in-disc-p arguments radius left top right bottom) :in)
                        ((drawing-square-meets-disc-p arguments radius left top right bottom)
                         :edge)
                        (t :out)))))
      (:rectangle-set
       (drawing-region-classifier shape)))))

(defun drawing-rename-answer (answer from to)
  (if (eq answer from) to answer))

(defun drawing-region-classifier (region)
  "The classifier of a region expression. An answer of :EDGE is always allowed."
  (destructuring-bind (kind &rest arguments) region
    (flet ((combine (function classifiers)
             (lambda (left top right bottom)
               (flet ((answer (classifier)
                        (drawing-rename-answer (funcall classifier left top right bottom)
                                         :edge :boundary)))
                 (drawing-rename-answer (reduce function classifiers :key #'answer)
                                  :boundary :edge)))))
      (ecase kind
        ((:rectangle-set :union)
         (combine #'geometry-model-union (mapcar #'drawing-region-classifier arguments)))
        (:intersection
         (combine #'geometry-model-intersection
                  (mapcar #'drawing-region-classifier arguments)))
        (:difference
         (combine #'geometry-model-intersection
                  (list (drawing-region-classifier (first arguments))
                        (drawing-complement-classifier
                         (drawing-region-classifier (second arguments))))))
        ((:rect :polygon :ellipse) (drawing-shape-classifier region t nil))))))

(defun drawing-complement-classifier (classifier)
  (lambda (left top right bottom)
    (ecase (funcall classifier left top right bottom)
      (:in :out) (:out :in) (:edge :edge))))

(defun drawing-operation-classifier (operation)
  (destructuring-bind (kind shape &rest arguments) operation
    (ecase kind
      ((:draw-rectangle :draw-polygon :draw-ellipse)
       (destructuring-bind (filled ink line-style) arguments
         (declare (ignore ink))
         (drawing-shape-classifier shape filled line-style)))
      ((:draw-line :draw-point)
       (drawing-shape-classifier shape nil (second arguments))))))

(defun drawing-operation-ink (operation)
  (ecase (first operation)
    ((:draw-rectangle :draw-polygon :draw-ellipse) (fourth operation))
    ((:draw-line :draw-point) (third operation))
    (:draw-text (fifth operation))))

;;; Shapes under transformations

(defun drawing-transformed-angle (matrix angle)
  (destructuring-bind (dx dy) (drawing-direction angle)
    (multiple-value-bind (dx dy)
        (geometry-model-apply (append (subseq matrix 0 4) '(0 0)) dx dy)
      (mod (atan (- dy) dx) (* 2 pi)))))

(defun drawing-transformed-shape (matrix shape)
  "The descriptor of the image of SHAPE. A rectangle becomes a polygon."
  (flet ((image (x y &optional (matrix matrix))
           (multiple-value-list (geometry-model-apply matrix x y))))
    (destructuring-bind (kind &rest arguments) shape
      (ecase kind
        (:rect (cons :polygon (loop for vertex in (drawing-rectangle-vertices shape)
                                    collect (apply #'image vertex))))
        (:polygon (cons :polygon (loop for vertex in arguments
                                       collect (apply #'image vertex))))
        (:line (cons :line (append (apply #'image (subseq arguments 0 2))
                                   (apply #'image (subseq arguments 2)))))
        (:point (cons :point (apply #'image arguments)))
        (:ellipse
         (destructuring-bind (cx cy r1dx r1dy r2dx r2dy start end) arguments
           (let ((linear (append (subseq matrix 0 4) '(0 0)))
                 (angles (when start
                           (list (drawing-transformed-angle matrix start)
                                 (drawing-transformed-angle matrix end)))))
             (append (list :ellipse) (image cx cy)
                     (image r1dx r1dy linear) (image r2dx r2dy linear)
                     (cond ((null angles) '(nil nil))
                           ((minusp (apply #'determinant (subseq matrix 0 4)))
                            (reverse angles))
                           (t angles))))))))))

(defun drawing-transformed-operation (matrix operation)
  (list* (if (eq (first operation) :draw-rectangle) :draw-polygon (first operation))
         (drawing-transformed-shape matrix (second operation))
         (cddr operation)))

;;; Images

(defparameter *drawing-background* #xFFFFFFFF)

(defun drawing-same-color-p (expected actual)
  "One level apart is the same color, because MAKE-RGB-COLOR may return a neighbor."
  (if (= expected *drawing-background*)
      (= expected actual)
      (<= (pixel-distance expected actual) 1)))

(defparameter *drawing-rounding-tolerance* 16
  "The coverage of a pixel on an edge may change with rounding.")

(defun drawing-pixel-class (classifier x y band)
  "Where the pixel's unit square, grown by BAND, lies."
  (funcall classifier (- x band) (- y band) (+ x 1 band) (+ y 1 band)))

(defmacro do-drawing-pixels ((x y image) &body body)
  `(dotimes (,y (image-height ,image))
     (dotimes (,x (image-width ,image))
       ,@body)))

(defun drawing-check-operations (image operations &key (band 1) (dx 0) (dy 0) clip)
  "Check IMAGE, on which only opaque OPERATIONS were drawn, moved by DX and DY and
clipped to the region descriptor CLIP. The last operation that may touch a pixel
decides it; where that one is not certain, any pixel will do."
  (let ((layers (loop for operation in (reverse operations)
                      collect (cons (drawing-operation-classifier operation)
                                    (ink-pixel (realize (drawing-operation-ink operation))))))
        (clip (if clip (drawing-region-classifier clip) (constantly :in)))
        (inside 0))
    (do-drawing-pixels (x y image)
      (let ((expected
              (ecase (drawing-pixel-class clip x y band)
                (:out *drawing-background*)
                (:edge nil)
                (:in (loop for (classifier . pixel) in layers
                           do (ecase (drawing-pixel-class classifier (- x dx) (- y dy) band)
                                (:in (incf inside) (return pixel))
                                (:edge (return nil))
                                (:out))
                           finally (return *drawing-background*))))))
        (when expected
          (holds (drawing-same-color-p expected (pixel image x y)) "at pixel (~D ~D)" x y))))
    (classify (if (plusp inside) :inside-sampled :nothing-inside))))

(defun drawing-image-of (operation &rest options)
  "Draw OPERATION alone, inside WITH-DRAWING-OPTIONS with OPTIONS."
  (with-raster-image (stream)
    (apply #'invoke-with-drawing-options stream
           (lambda (medium)
             (declare (ignore medium))
             (draw-op stream operation))
           options)))

(defmacro drawing-discarding-divisions (&body body)
  "Discard trials in which the geometry divides by zero while the renderer tests a
polygon against the image, which DRAWING.CLIP.POLYGONS-SIGNAL-NOTHING covers."
  `(handler-case (progn ,@body)
     (division-by-zero () (discard))))

;;; Generators

(defun gen-drawing-full-ellipse ()
  (generator (map (lambda (ellipse) (append (subseq ellipse 0 7) '(nil nil)))
                  (gen-canvas-ellipse))))

(defun gen-drawing-slice ()
  (generator (map (lambda (ellipse start extent)
                    (flet ((angle (step) (* (mod step 48) (/ pi 24))))
                      (append (subseq ellipse 0 7)
                              (list (angle start) (angle (+ start extent))))))
                  (gen-canvas-ellipse) (gen-integer-in 0 47) (gen-integer-in 1 47))))

(defun gen-drawing-solid-line-style ()
  (generator (map (lambda (style) (append (butlast style) '(nil)))
                  (gen-line-style))))

(defun gen-drawing-filled-operation (&key (ink #'gen-ink))
  (generator
   (frequency
    (3 (tuple :draw-rectangle (gen-canvas-rectangle) t (funcall ink) (gen-line-style)))
    (3 (tuple :draw-polygon (gen-canvas-polygon) t (funcall ink) (gen-line-style)))
    (2 (tuple :draw-ellipse (gen-drawing-full-ellipse) t (funcall ink) (gen-line-style))))))

(defun gen-drawing-straight-operation ()
  "Operations without curves, whose coordinates stay exact under translation."
  (generator
   (frequency
    (2 (tuple :draw-rectangle (gen-canvas-rectangle) (gen-boolean) (gen-ink)
              (gen-line-style)))
    (2 (tuple :draw-polygon (gen-canvas-polygon) (gen-boolean) (gen-ink) (gen-line-style)))
    (2 (tuple :draw-line (gen-line :coordinate #'gen-canvas-coordinate) (gen-ink)
              (gen-line-style)))
    (1 (tuple :draw-point (gen-point :coordinate #'gen-canvas-coordinate) (gen-ink)
              (gen-line-style)))
    (1 (tuple :draw-text (gen-ascii-string) (gen-canvas-coordinate) (gen-canvas-coordinate)
              (gen-ink) (gen-text-style))))))

(defun gen-drawing-operations (gen-operation max-others)
  (generator (map #'cons (funcall gen-operation)
                  (list (funcall gen-operation) :max-length max-others))))

(defun gen-drawing-clip ()
  (generator
   (frequency (1 (gen-canvas-rectangle))
              (1 (map (lambda (rectangle others) (list* :rectangle-set rectangle others))
                      (gen-canvas-rectangle)
                      (list (gen-canvas-rectangle) :max-length 3))))))

(defun gen-drawing-area ()
  "Areas that are not made of rectangles."
  (generator (frequency (1 (gen-canvas-polygon)) (1 (gen-drawing-upright-ellipse)))))

(defun gen-drawing-upright-ellipse ()
  (generator (map (lambda (cx cy rx ry) (list :ellipse cx cy rx 0 0 ry nil nil))
                  (gen-canvas-coordinate) (gen-canvas-coordinate)
                  (gen-integer-in 4 32) (gen-integer-in 4 32))))

(defun drawing-membership-band (region)
  "The band for pixels chosen by REGION-CONTAINS-POSITION-P, which counts points
up to a unit outside an ellipse as members."
  (if (eq (first region) :ellipse) 2 1))

(defun gen-drawing-offset ()
  (gen-integer-in -16 16))

(defun gen-drawing-rectilinear-transformation ()
  "Quarter turns, reflections and scalings that keep the canvas roughly in place."
  (generator
   (map (lambda (sx sy quarter-turn tx ty)
          (append (if quarter-turn (list :tr 0 (- sy) sx 0) (list :tr sx 0 0 sy))
                  (list (+ tx (if (minusp (if quarter-turn (- sy) sx)) +canvas-size+ 0))
                        (+ ty (if (minusp (if quarter-turn sx sy)) +canvas-size+ 0)))))
        (gen-member 1 -1 2 1/2 -1/2) (gen-member 1 -1 2 1/2 -1/2) (gen-boolean)
        (gen-drawing-offset) (gen-drawing-offset))))
