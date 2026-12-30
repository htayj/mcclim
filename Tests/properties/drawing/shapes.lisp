(cl:in-package #:clim-properties)

;;; Shapes

(defun drawing-check-alone (operation)
  (drawing-check-operations (drawing-image-of operation) (list operation)))

(defproperty drawing.shape.integer-rectangle-is-exact
    ((rectangle (gen-canvas-rectangle)) (ink (gen-ink)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (let ((operation (list :draw-rectangle rectangle t ink '(:line-style 1 :butt :miter nil))))
    (drawing-check-operations (drawing-image-of operation) (list operation) :band 0)))

(defproperty drawing.shape.filled-polygon
    ((operation (tuple :draw-polygon (gen-canvas-polygon) t (gen-ink) (gen-line-style))))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-alone operation))

(defproperty drawing.shape.filled-ellipse
    ((operation (tuple :draw-ellipse (gen-drawing-full-ellipse) t (gen-ink) (gen-line-style))))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-alone operation))

(defproperty drawing.shape.filled-slice
    ((operation (tuple :draw-ellipse (gen-drawing-slice) t (gen-ink) (gen-line-style))))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-alone operation))

(defproperty drawing.shape.outlined-rectangle
    ((operation (tuple :draw-rectangle (gen-canvas-rectangle) nil (gen-ink) (gen-line-style))))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-alone operation))

(defproperty drawing.shape.outline-thicker-than-the-rectangle
    ((x (gen-integer-in 8 48)) (y (gen-integer-in 8 48))
     (width (gen-integer-in 1 5)) (height (gen-integer-in 1 5)) (ink (gen-ink))
     (thickness (gen-integer-in 5 6)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-alone (list :draw-rectangle (list :rect x y width height) nil ink
                             (list :line-style thickness :butt :miter nil))))

(defproperty drawing.shape.outlined-polygon
    ((operation (tuple :draw-polygon (gen-canvas-polygon) nil (gen-ink) (gen-line-style))))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-alone operation))

(defproperty drawing.shape.outlined-ellipse
    ((operation (tuple :draw-ellipse (gen-drawing-full-ellipse) nil (gen-ink)
                       (gen-line-style))))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-alone operation))

(defproperty drawing.shape.arc
    ((operation (tuple :draw-ellipse (gen-drawing-slice) nil (gen-ink) (gen-line-style))))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-alone operation))

(defproperty drawing.shape.solid-line
    ((operation (tuple :draw-line (gen-line :coordinate #'gen-canvas-coordinate) (gen-ink)
                       (gen-drawing-solid-line-style))))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-alone operation))

(defproperty drawing.shape.dashed-line
    ((operation (map (lambda (line ink style dashes)
                       (list :draw-line line ink (append (butlast style) (list dashes))))
                     (gen-line :coordinate #'gen-canvas-coordinate) (gen-ink)
                     (gen-line-style) (gen-integer-in 0 8))))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-alone operation))

(defproperty drawing.shape.dashes-stop-with-the-line
    ((x (gen-integer-in 4 16)) (y (gen-integer-in 4 60)) (ink (gen-ink))
     (thickness (gen-integer-in 1 6)) (cap (gen-member :square :round))
     (dashes (gen-integer-in 0 8)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (let* ((line-style (list :line-style thickness cap :miter dashes))
         (length (reduce #'+ (drawing-dash-pattern line-style))))
    (drawing-check-alone (list :draw-line (list :line x y (+ x length) y) ink line-style))))

(defproperty drawing.shape.point
    ((operation (tuple :draw-point (gen-point :coordinate #'gen-canvas-coordinate) (gen-ink)
                       (gen-line-style))))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-alone operation))

(defun drawing-path-points (shape)
  "Points at most half a unit apart along the outline of SHAPE."
  (destructuring-bind (kind &rest arguments) shape
    (loop for (a b) in (ecase kind
                         (:line (list (list (subseq arguments 0 2) (subseq arguments 2))))
                         (:rect (geometry-edges (drawing-rectangle-vertices shape) t))
                         (:polygon (geometry-edges arguments t))
                         (:ellipse (geometry-edges (drawing-arc-points arguments) nil)))
          for steps = (max 1 (ceiling (* 2 (drawing-distance a b))))
          nconc (loop for step from 0 to steps
                      collect (loop for p in a
                                    for q in b
                                    collect (+ p (* (/ step steps) (- q p))))))))

(defproperty drawing.shape.solid-strokes-have-no-gaps
    ((operation (frequency
                 (2 (map (lambda (line ink style)
                           (if (equal (subseq line 1 3) (subseq line 3))
                               (list :draw-line (append (butlast line)
                                                        (list (1+ (fifth line))))
                                     ink style)
                               (list :draw-line line ink style)))
                         (gen-line :coordinate #'gen-canvas-coordinate) (gen-ink)
                         (gen-drawing-solid-line-style)))
                 (1 (tuple :draw-rectangle (gen-canvas-rectangle) nil (gen-ink)
                           (gen-drawing-solid-line-style)))
                 (1 (tuple :draw-polygon (gen-canvas-polygon) nil (gen-ink)
                           (gen-drawing-solid-line-style)))
                 (1 (tuple :draw-ellipse (gen-drawing-full-ellipse) nil (gen-ink)
                           (gen-drawing-solid-line-style))))))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (let ((image (drawing-image-of operation)))
    (flet ((inked-near-p (x y)
             (loop for column from (- (floor x) 1) to (+ (floor x) 1)
                     thereis (loop for row from (- (floor y) 1) to (+ (floor y) 1)
                                     thereis (/= *drawing-background*
                                                 (pixel image column row))))))
      (loop for (x y) in (drawing-path-points (second operation))
            when (and (<= 1 x (- +canvas-size+ 2)) (<= 1 y (- +canvas-size+ 2)))
              do (classify :sampled)
                 (holds (inked-near-p x y))))))

;;; Scenes

(defproperty drawing.scene.last-shape-wins
    ((operations (gen-drawing-operations #'gen-drawing-filled-operation 11)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-operations (render-scene (list :scene operations nil nil)) operations))

(defproperty drawing.scene.translated-scene
    ((operations (gen-drawing-operations #'gen-drawing-filled-operation 5))
     (dx (gen-drawing-offset)) (dy (gen-drawing-offset)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-operations
   (render-scene (list :scene operations (list :tr 1 0 0 1 dx dy) nil))
   operations :dx dx :dy dy))

(defproperty drawing.scene.rendering-is-deterministic ((scene (gen-scene)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (holds (images-equal (render-scene scene) (render-scene scene))))

(defun drawing-check-shifted (image shifted dx dy tolerance)
  (do-drawing-pixels (x y image)
    (let ((u (+ x dx)) (v (+ y dy)))
      (when (and (< -1 u (image-width shifted)) (< -1 v (image-height shifted)))
        (holds (<= (pixel-distance (pixel image x y) (pixel shifted u v)) tolerance)
               "pixel (~D ~D) is #x~X, moved it is #x~X" x y
               (pixel image x y) (pixel shifted u v))))))

(defun drawing-check-translated (scene dx dy tolerance)
  (drawing-check-shifted
   (render-scene scene)
   (with-raster-image (stream)
     (with-drawing-options (stream :transformation (make-translation-transformation dx dy))
       (draw-scene stream scene)))
   dx dy tolerance))

(defproperty drawing.scene.translation-moves-the-image
    ((scene (map (lambda (scene) (append (butlast scene) (list nil)))
                 (gen-scene :operation #'gen-drawing-straight-operation)))
     (dx (gen-drawing-offset)) (dy (gen-drawing-offset)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-translated scene dx dy *drawing-rounding-tolerance*))

(defproperty drawing.scene.translation-moves-curves
    ((operation (tuple :draw-ellipse (gen-canvas-ellipse) t (gen-ink) (gen-line-style)))
     (dx (gen-drawing-offset)) (dy (gen-drawing-offset)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-translated (list :scene (list operation) nil nil) dx dy
                            *drawing-rounding-tolerance*))

(defproperty drawing.scene.translation-moves-curved-outlines
    ((operation (tuple :draw-ellipse (gen-canvas-ellipse) nil (gen-ink)
                       (gen-drawing-solid-line-style)))
     (dx (gen-drawing-offset)) (dy (gen-drawing-offset)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-translated (list :scene (list operation) nil nil) dx dy
                            *drawing-rounding-tolerance*))

(defun drawing-check-computed-size (scene size)
  (let* ((fixed (render-scene scene :width size :height size))
         (computed (with-raster-image (stream :width :compute :height :compute)
                     (draw-scene stream scene)))
         (width (min size (image-width computed)))
         (height (min size (image-height computed))))
    (classify (if (plusp (* width height)) :picture :empty))
    (do-drawing-pixels (x y fixed)
      (if (and (< x width) (< y height))
          (holds (= (pixel fixed x y) (pixel computed x y)) "at pixel (~D ~D)" x y)
          (holds (= *drawing-background* (pixel fixed x y))
                 "pixel (~D ~D) was cut off" x y)))))

(defproperty drawing.scene.computed-size-keeps-the-picture
    ((operations (gen-drawing-operations
                  (lambda ()
                    (generator (frequency
                                (1 (tuple :draw-rectangle (gen-canvas-rectangle) t (gen-ink)
                                          (gen-line-style)))
                                (1 (tuple :draw-polygon (gen-canvas-polygon) t (gen-ink)
                                          (gen-line-style))))))
                  5)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-computed-size
   (list :scene operations (list :tr 1 0 0 1 *canvas-margin* *canvas-margin*) nil)
   (+ +canvas-size+ (* 2 *canvas-margin*))))

(defproperty drawing.scene.computed-size-with-negative-coordinates
    ((operations (gen-drawing-operations #'gen-draw-op 5)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-computed-size (list :scene operations nil nil) +canvas-size+))

(defproperty drawing.scene.translucent-rectangles-blend
    ((rectangles (gen-drawing-operations #'gen-canvas-rectangle 4))
     (inks (gen-drawing-operations #'gen-translucent-ink 4)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (let ((image (with-raster-image (stream)
                 (loop for rectangle in rectangles
                       for ink in inks
                       do (draw-design stream (realize rectangle) :ink (realize ink)))))
        (layers (loop for rectangle in rectangles
                      for (nil color opacity) in inks
                      collect (list (drawing-region-classifier rectangle)
                                    (rest color) opacity))))
    (do-drawing-pixels (x y image)
      (let ((channels (list 1 1 1)))
        (loop for (classifier color opacity) in layers
              when (eq :in (drawing-pixel-class classifier x y 0))
                do (setf channels
                         (loop for foreground in color
                               for background in channels
                               collect (+ (* opacity foreground)
                                          (* (- 1 opacity) background)))))
        (holds (<= (pixel-distance (pixel image x y)
                                   (ink-pixel (apply #'make-rgb-color channels)))
                   4)
               "at pixel (~D ~D)" x y)))))

;;; Transformations

(defun drawing-check-transformed (transformation shape filled ink line-style)
  "Check drawing SHAPE under TRANSFORMATION and drawing the transformed region."
  (let* ((operation (append (list (ecase (first shape)
                                    (:rect :draw-rectangle) (:polygon :draw-polygon)
                                    (:ellipse :draw-ellipse) (:line :draw-line)
                                    (:point :draw-point))
                                  shape)
                            (unless (member (first shape) '(:line :point)) (list filled))
                            (list ink line-style)))
         (image (drawing-transformed-operation (geometry-model-matrix transformation)
                                               operation)))
    (drawing-check-operations
     (drawing-image-of operation :transformation (realize transformation)) (list image))
    (let ((region (transform-region (realize transformation) (realize shape))))
      (drawing-check-operations
       (with-raster-image (stream)
         (draw-design stream region :filled filled :ink (realize ink)
                                    :line-style (realize line-style)))
       (list image)))))

(defun gen-drawing-shape (&key (lines t))
  (if lines
      (generator (frequency (2 (gen-canvas-rectangle)) (2 (gen-canvas-polygon))
                            (2 (gen-drawing-full-ellipse))
                            (1 (gen-line :coordinate #'gen-canvas-coordinate))
                            (1 (gen-point :coordinate #'gen-canvas-coordinate))))
      (generator (frequency (1 (gen-canvas-rectangle)) (1 (gen-canvas-polygon))
                            (1 (gen-drawing-full-ellipse))))))

(defproperty drawing.transform.rectilinear-agrees-with-geometry
    ((transformation (gen-drawing-rectilinear-transformation))
     (shape (gen-drawing-shape)) (filled (gen-boolean)) (ink (gen-ink))
     (line-style (gen-drawing-solid-line-style)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-transformed transformation shape filled ink line-style))

(defproperty drawing.transform.curved-outlines-have-no-holes
    ((transformation (gen-drawing-rectilinear-transformation))
     (ellipse (gen-drawing-full-ellipse)) (ink (gen-ink))
     (line-style (gen-drawing-solid-line-style)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-transformed transformation ellipse nil ink line-style))

(defproperty drawing.transform.affine-agrees-with-geometry
    ((transformation (map (lambda (shear-x sx sy shear-y tx ty)
                            (shear-product shear-x sx sy shear-y tx ty))
                          (gen-member 0 1 -1 1/2) (gen-member 1 -1 1/2 3/2)
                          (gen-member 1 -1 1/2 3/2) (gen-member 0 1 -1 1/2)
                          (gen-integer-in 0 64) (gen-integer-in 0 64)))
     (shape (gen-drawing-shape)) (filled (gen-boolean)) (ink (gen-ink))
     (line-style (gen-drawing-solid-line-style)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-transformed transformation shape filled ink line-style))

(defproperty drawing.transform.slice-agrees-with-geometry
    ((transformation (gen-drawing-rectilinear-transformation))
     (slice (gen-drawing-slice)) (ink (gen-ink)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (let ((operation (list :draw-ellipse slice t ink '(:line-style 1 :butt :miter nil))))
    (drawing-check-operations
     (drawing-image-of operation :transformation (realize transformation))
     (list (drawing-transformed-operation (geometry-model-matrix transformation)
                                          operation)))))

(defproperty drawing.transform.coordinate-unit-scales-lines
    ((line (gen-line :coordinate (lambda () (gen-integer-in 0 20)))) (ink (gen-ink))
     (thickness (gen-integer-in 1 4)) (scale (gen-member 1 2 3)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (when (equal (subseq line 1 3) (subseq line 3))
    (discard))
  (let ((classifier (drawing-shape-classifier
                     (cons :line (loop for value in (rest line) collect (* scale value)))
                     nil (list :line-style (* scale thickness) :butt :miter nil)))
        (image (with-raster-image (stream)
                 (with-drawing-options (stream :transformation
                                               (make-scaling-transformation scale scale))
                   (destructuring-bind (x1 y1 x2 y2) (rest line)
                     (draw-line* stream x1 y1 x2 y2 :ink (realize ink)
                                                    :line-unit :coordinate
                                                    :line-thickness thickness))))))
    (do-drawing-pixels (x y image)
      (ecase (drawing-pixel-class classifier x y 1)
        (:in (holds (= (ink-pixel (realize ink)) (pixel image x y))
                    "at (~D ~D)" x y))
        (:out (holds (= *drawing-background* (pixel image x y)) "at (~D ~D)" x y))
        (:edge)))))

(defproperty drawing.shape.oval
    ((x (gen-canvas-coordinate)) (y (gen-canvas-coordinate))
     (x-radius (gen-integer-in 0 32)) (y-radius (gen-integer-in 0 32)) (ink (gen-ink)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (when (= 0 x-radius y-radius)
    (discard))
  (classify (cond ((= x-radius y-radius) :circle) ((zerop (min x-radius y-radius)) :no-width)
                  ((< y-radius x-radius) :wide) (t :tall)))
  (let* ((pixel (ink-pixel (realize ink)))
         (flat (zerop (min x-radius y-radius)))
         (radius (if flat (max x-radius y-radius) (min x-radius y-radius)))
         (dx (if flat 0 (- x-radius radius)))
         (dy (if flat 0 (- y-radius radius)))
         (image (with-raster-image (stream)
                  (draw-oval* stream x y x-radius y-radius :ink (realize ink)))))
    (do-drawing-pixels (column row image)
      (let* ((across (- (+ column 1/2) x))
             (down (- (+ row 1/2) y))
             (distance (sqrt (+ (expt (max 0 (- (abs across) dx)) 2)
                                (expt (max 0 (- (abs down) dy)) 2)))))
        (cond ((<= distance (- radius 1))
               (holds (= pixel (pixel image column row)) "at pixel (~D ~D)" column row))
              ((<= (+ radius 1) distance)
               (holds (= *drawing-background* (pixel image column row))
                      "at pixel (~D ~D)" column row)))))))

;;; Arrows, and the functions that take points

(defun drawing-pixels-alike-p (a b)
  "Whether no pixel differs by more than rounding."
  (do-drawing-pixels (x y a)
    (when (< *drawing-rounding-tolerance* (pixel-distance (pixel a x y) (pixel b x y)))
      (return-from drawing-pixels-alike-p nil)))
  t)

(defun drawing-arrow-image (from to options)
  (with-raster-image (stream)
    (apply #'draw-arrow* stream (append from to options))))

(defun drawing-off-canvas-p (image x y distance)
  "Whether something at most twice DISTANCE away from X, Y may be outside of IMAGE."
  (not (and (< (* 2 distance) x (- (image-width image) (* 2 distance)))
            (< (* 2 distance) y (- (image-height image) (* 2 distance))))))

(define-generator gen-arrow-options () #'listp
  (map (lambda (length width filled thickness)
         (list :head-length length :head-width width :head-filled filled
               :line-thickness thickness))
       (gen-integer-in 4 16) (gen-integer-in 2 12) (gen-boolean) (gen-integer-in 1 4)))

(defproperty drawing.shape.two-heads-make-a-diamond
    ((length (gen-integer-in 6 30)) (head-length (gen-integer-in 4 16))
     (head-width (gen-integer-in 2 12)) (filled (gen-boolean)))
    (:suite :mcclim.properties.drawing)
  "An arrow that is shorter than its two heads reaches both ends, and has a hole unless it is
filled or too narrow for one."
  (unless (< length (* 2 head-length))
    (discard))
  (let* ((image (drawing-arrow-image '(16 32) (list (+ 16 length) 32)
                                     (list :from-head t :to-head t :head-length head-length
                                           :head-width head-width :head-filled filled)))
         (half-width (/ (* length head-width) (* 4 head-length))))
    (flet ((painted-p (x y)
             (/= *drawing-background* (pixel image x y))))
      (holds (painted-p 16 32))
      (holds (painted-p (+ 15 length) 32))
      (let ((hole-p (not (painted-p (+ 16 (floor length 2)) 32))))
        (classify (if hole-p :hole :full))
        (when (or filled (<= half-width 1))
          (holds (not hole-p)))
        (when (and (not filled) (<= 4 half-width) (<= 12 length))
          (holds hole-p))))))

(defproperty drawing.shape.points-or-positions
    ((shape (gen-member :arrow :oval)) (x (gen-canvas-coordinate)) (y (gen-canvas-coordinate))
     (a (gen-integer-in 1 32)) (b (gen-integer-in 1 32))
     (flags (tuple (gen-boolean) (gen-boolean))) (options (gen-arrow-options)))
    (:suite :mcclim.properties.drawing)
  (classify shape)
  (flet ((check (points positions)
           (holds (equalp (climi::pattern-array (with-raster-image (stream)
                                                  (funcall points stream)))
                          (climi::pattern-array (with-raster-image (stream)
                                                  (funcall positions stream)))))))
    (destructuring-bind (one other) flags
      (ecase shape
        (:arrow
         (let ((options (list* :from-head one :to-head other options)))
           (check (lambda (stream)
                    (apply #'draw-arrow stream (make-point x y) (make-point a b) options))
                  (lambda (stream)
                    (apply #'draw-arrow* stream x y a b options)))))
        (:oval
         (check (lambda (stream) (draw-oval stream (make-point x y) a b :filled one))
                (lambda (stream) (draw-oval* stream x y a b :filled one))))))))

(defproperty drawing.shape.arrow
    ((from (tuple (gen-canvas-coordinate) (gen-canvas-coordinate)))
     (to (tuple (gen-canvas-coordinate) (gen-canvas-coordinate)))
     (from-head (gen-boolean)) (to-head (gen-boolean)) (options (gen-arrow-options)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (when (equal from to)
    (discard))
  (classify (list from-head to-head))
  (let* ((image (drawing-arrow-image from to (list* :from-head from-head :to-head to-head
                                                    options)))
         (thickness (getf options :line-thickness))
         (dx (- (first to) (first from))) (dy (- (second to) (second from)))
         (length (sqrt (+ (* dx dx) (* dy dy))))
         (slope (/ (getf options :head-width) 2 (getf options :head-length)))
         (reach (max length (getf options :head-length)))
         (overshoot 3/2)
         ;; A head has the width that it is given, whatever the thickness of the line.
         (half-width (+ 1 (max (/ thickness 2) (if (or from-head to-head)
                                                   (/ (getf options :head-width) 2)
                                                   0)))))
    (holds (drawing-pixels-alike-p
            image (drawing-arrow-image to from (list* :from-head to-head :to-head from-head
                                                      options)))
           "the arrow drawn from its other end differs")
    (when (< (* 3 (getf options :head-length)) length)
      (dolist (end (list (list from 1 from-head) (list to -1 to-head)))
        (destructuring-bind ((x y) direction head) end
          (let* ((barb (- (/ (getf options :head-width) 2)
                          (* thickness (sqrt (+ 1 (* slope slope))))))
                 (away (/ (* direction (- (getf options :head-length) thickness)) length))
                 (side (/ barb length)))
            (flet ((painted-p (sign)
                     (let ((column (floor (+ x (* away dx) (* sign side dy))))
                           (row (floor (- (+ y (* away dy)) (* sign side dx)))))
                       (and (< -1 column (image-width image)) (< -1 row (image-height image))
                            (/= *drawing-background* (pixel image column row))))))
              (when (< (+ 2 (/ thickness 2)) barb)
                (holds (or head (not (painted-p 1))) "a head at ~S" (list x y))
                (holds (or (not head) (painted-p 1)
                           (drawing-off-canvas-p image x y (getf options :head-length)))
                       "no head at ~S" (list x y))))))))
    (if (or from-head to-head)
        (do-drawing-pixels (x y image)
          (unless (= *drawing-background* (pixel image x y))
            (let* ((right (- (+ x 1/2) (first from))) (down (- (+ y 1/2) (second from)))
                   (along (/ (+ (* right dx) (* down dy)) length))
                   (across (/ (- (* right dy) (* down dx)) length)))
              (holds (<= (abs across) half-width) "at (~D ~D)" x y)
              (holds (<= (if from-head (- overshoot) (- (- length reach) 3/2)) along)
                     "at (~D ~D)" x y)
              (holds (<= along (if to-head (+ length overshoot) (+ reach 3/2)))
                     "at (~D ~D)" x y))))
        (holds (drawing-pixels-alike-p
                image (with-raster-image (stream)
                        (apply #'draw-line* stream
                               (append from to (list :line-thickness thickness)))))
               "an arrow without heads is not a line"))))
