(cl:in-package #:clim-properties)

;;; DRAW-DESIGN of regions

(defun drawing-design-image (design &rest options)
  (with-raster-image (stream)
    (apply #'draw-design stream design options)))

(defun drawing-check-region (image region ink &key (band 1))
  "Check IMAGE, on which only the region descriptor was painted once with INK."
  (let ((classifier (drawing-region-classifier region))
        (pixel (ink-pixel ink)))
    (do-drawing-pixels (x y image)
      (ecase (drawing-pixel-class classifier x y band)
        (:in (classify :inside)
         (holds (= pixel (pixel image x y)) "at pixel (~D ~D)" x y))
        (:out (holds (= *drawing-background* (pixel image x y)) "at pixel (~D ~D)" x y))
        (:edge)))))

(defun drawing-dashes-begin-elsewhere-p (shape filled line-style)
  "Whether SHAPE is a dashed outline whose region has fewer points. A polygon as a region has none
within an edge, so its dashes begin at another corner."
  (and (eq (first shape) :polygon)
       (not filled)
       (fifth line-style)
       (let ((region (realize shape)))
         (not (and (polygonp region)
                   (= (length (polygon-points region)) (length (rest shape))))))))

(defproperty drawing.design.region-equals-drawing-function
    ((operation (frequency
                 (2 (tuple :draw-rectangle (gen-canvas-rectangle) (gen-boolean) (gen-ink)
                           (gen-line-style)))
                 (2 (tuple :draw-polygon (gen-canvas-polygon) (gen-boolean) (gen-ink)
                           (gen-line-style)))
                 (2 (tuple :draw-ellipse (gen-drawing-full-ellipse) t (gen-ink)
                           (gen-line-style)))
                 (1 (tuple :draw-ellipse (gen-drawing-slice) t (gen-ink)
                           (gen-line-style)))
                 (1 (tuple :draw-line (gen-line :coordinate #'gen-canvas-coordinate) (gen-ink)
                           (gen-line-style)))
                 (1 (tuple :draw-point (gen-point :coordinate #'gen-canvas-coordinate)
                           (gen-ink) (gen-line-style))))))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (let ((shape (second operation)))
    (when (and (eq (first shape) :line) (equal (subseq shape 1 3) (subseq shape 3)))
      (discard))
    (let ((image (drawing-image-of operation)))
      (destructuring-bind (filled ink line-style)
          (if (= 3 (length (cddr operation)))
              (cddr operation)
              (cons nil (cddr operation)))
        (when (drawing-dashes-begin-elsewhere-p shape filled line-style)
          (discard))
        (let ((design (drawing-design-image (realize shape)
                                            :filled filled :ink (realize ink)
                                            :line-style (realize line-style))))
          (holds (zerop (image-diff-count image design
                                          :tolerance *drawing-rounding-tolerance*))))))))

;;; The lines of curves

(defun gen-drawing-curve ()
  "The control points of one cubic curve. On a line it may go beyond its ends and back."
  (flet ((gen-place ()
           (generator (tuple (gen-canvas-coordinate) (gen-canvas-coordinate)))))
    (generator (frequency (3 (tuple (gen-place) (gen-place) (gen-place) (gen-place)))
                          (1 (map (lambda (places)
                                    (loop for (place) in places collect (list place place)))
                                  (tuple (gen-place) (gen-place) (gen-place) (gen-place))))))))

(defun drawing-curve-places (points steps)
  (loop for step from 0 to steps
        for after = (/ step (float steps 1d0))
        for before = (- 1 after)
        for weights = (list (expt before 3) (* 3 before before after)
                            (* 3 before after after) (expt after 3))
        collect (loop for axis in (list #'first #'second)
                      collect (loop for weight in weights
                                    for point in points
                                    sum (* weight (funcall axis point))))))

(defun drawing-distance-to-lines (place places)
  (loop with (x y) = place
        for ((x1 y1) (x2 y2)) on places
        while x2
        minimize (let* ((direction (complex (- x2 x1) (- y2 y1)))
                        (offset (complex (- x x1) (- y y1)))
                        (along (if (zerop direction)
                                   0
                                   (max 0 (min 1 (realpart (/ offset direction)))))))
                   (abs (- offset (* along direction))))))

(defun drawing-curve-lines (coordinates flat-p)
  "Halve the curves of COORDINATES until FLAT-P is true for both control points, given one of them
and the ends."
  (labels ((middle (a b)
             (mapcar (lambda (a b) (+ (* 0.5 a) (* 0.5 b))) a b))
           (walk (p0 p1 p2 p3 depth)
             (if (or (= depth 12)
                     (loop for (x y) in (list p1 p2)
                           always (funcall flat-p x y (first p0) (second p0)
                                           (first p3) (second p3))))
                 p3
                 (let* ((p01 (middle p0 p1)) (p12 (middle p1 p2)) (p23 (middle p2 p3))
                        (p012 (middle p01 p12)) (p123 (middle p12 p23))
                        (p0123 (middle p012 p123)))
                   (append (walk p0 p01 p012 p0123 (1+ depth))
                           (walk p0123 p123 p23 p3 (1+ depth)))))))
    (loop with points = (loop for (x y) on (coerce coordinates 'list) by #'cddr
                              collect (list x y))
          for (p0 p1 p2 p3) on points by #'cdddr
          while p3
          append (walk p0 p1 p2 p3 0) into lines
          finally (return (append (first points) lines)))))

(defun gen-curve-number ()
  (generator (frequency (3 (gen-integer-in -40 90))
                        (1 (map #'/ (gen-integer-in -400 900) (gen-member 3 7 10)))
                        (1 (map (lambda (number) (/ number 7f0)) (gen-integer-in -400 900)))
                        (1 (map (lambda (number) (/ number 7d0)) (gen-integer-in -400 900))))))

(defproperty drawing.design.curves-in-plain-numbers
    ((start (tuple (gen-curve-number) (gen-curve-number)))
     (curves (list (tuple (gen-curve-number) (gen-curve-number) (gen-curve-number)
                          (gen-curve-number) (gen-curve-number) (gen-curve-number))
                   :min-length 1 :max-length 3))
     (kind (gen-member :as-they-are 'single-float 'double-float))
     (sequence (gen-member 'list 'vector)) (tolerance (gen-member 1/8 1 1/10 0.3 0.01d0)))
    (:suite :mcclim.properties.drawing)
  (classify kind)
  (let ((coordinates (map sequence (lambda (number)
                                     (if (eq kind :as-they-are) number (coerce number kind)))
                          (reduce #'append curves :initial-value start))))
    (holds (equal (drawing-curve-lines
                   coordinates
                   (lambda (x y x1 y1 x2 y2)
                     (let* ((dx (- x2 x1)) (dy (- y2 y1))
                            (length (+ (* dx dx) (* dy dy)))
                            (along (if (zerop length)
                                       0
                                       (max 0 (min 1 (/ (+ (* (- x x1) dx) (* (- y y1) dy))
                                                        length))))))
                       (<= (+ (expt (- x (+ x1 (* along dx))) 2)
                              (expt (- y (+ y1 (* along dy))) 2))
                           (expt (* 4/3 tolerance) 2)))))
                  (climi::polygonalize-bezigon coordinates :tolerance tolerance)))))

(defproperty drawing.design.lines-stay-near-the-curve
    ((points (gen-drawing-curve)))
    (:suite :mcclim.properties.drawing)
  (let ((lines (loop for (x y) on (climi::polygonalize-bezigon (alexandria:flatten points))
                       by #'cddr
                     collect (list x y))))
    (dolist (place (drawing-curve-places points 100))
      (holds (<= (drawing-distance-to-lines place lines) 13/100) "at ~S" place))))

(defun arc-places (a b theta start end steps)
  "Places on the arc from its end to its start, as the lines go."
  (loop for step from 0 to steps
        for angle = (- (+ start (* (- end start) (/ step steps))))
        collect (multiple-value-list (climi::ellipse-point (- angle theta) 5 7 a b theta))))

(defproperty drawing.design.lines-stay-near-the-ellipse
    ((a (gen-integer-in 1 60)) (b (gen-integer-in 1 60)) (theta (gen-integer-in -31 31))
     (start (gen-integer-in 0 62)) (sweep (gen-integer-in 1 62)) (filled (gen-boolean)))
    (:suite :mcclim.properties.drawing)
  (let* ((theta (/ theta 10d0)) (start (/ start 10d0))
         (end (+ start (if (= sweep 62) (* 2 pi) (/ sweep 10d0))))
         (lines (loop for (x y) on (climi::polygonalize-ellipse* 5 7 a b theta start end filled)
                        by #'cddr
                      collect (list x y)))
         (arc (if filled (rest lines) lines))
         (places (arc-places a b theta start end 200)))
    (when filled
      (holds (equal '(5 7) (first lines))))
    (loop for (x y) in (list (first arc) (first (last arc)))
          for (expected-x expected-y) in (list (first (last places)) (first places))
          do (holds (< (+ (abs (- x expected-x)) (abs (- y expected-y))) 1d-6)))
    (dolist (place places)
      (holds (<= (drawing-distance-to-lines place arc) 13/100) "at ~S" place))
    (loop for (x y) in arc
          for along = (+ (* (cos theta) (- x 5)) (* (sin theta) (- y 7)))
          for across = (- (* (cos theta) (- y 7)) (* (sin theta) (- x 5)))
          do (holds (< (abs (- 1 (expt (/ along a) 2) (expt (/ across b) 2))) 1d-9)))))

(defproperty drawing.design.rectangle-set
    ((region (map (lambda (first others) (list* :rectangle-set first others))
                  (gen-canvas-rectangle) (list (gen-canvas-rectangle) :max-length 4)))
     (color (gen-ink)) (opacity (gen-member 1/2 1/4 3/4)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (let ((ink (compose-over (realize (list :translucent color opacity)) +white+)))
    (drawing-check-region (drawing-design-image (realize region) :ink (realize color))
                          region (realize color) :band 0)
    (let ((image (drawing-design-image (realize region)
                                       :ink (realize (list :translucent color opacity))))
          (classifier (drawing-region-classifier region)))
      (do-drawing-pixels (x y image)
        (when (eq :in (drawing-pixel-class classifier x y 0))
          (holds (<= (pixel-distance (ink-pixel ink) (pixel image x y)) 2)
                 "at pixel (~D ~D)" x y))))))

(defproperty drawing.design.union-of-opaque-areas
    ((region (tuple :union (gen-drawing-area) (gen-drawing-area))) (color (gen-ink)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-region (drawing-design-image (realize region) :ink (realize color))
                        region (realize color)))

(defproperty drawing.design.union-is-painted-once
    ((region (gen-drawing-composed-region :union))
     (color (gen-ink)) (opacity (gen-member 1/2 1/4 3/4)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (let* ((ink (compose-over (realize (list :translucent color opacity)) +white+))
         (image (drawing-design-image (realize region)
                                      :ink (realize (list :translucent color opacity))))
         (classifier (drawing-region-classifier region)))
    (do-drawing-pixels (x y image)
      (when (eq :in (drawing-pixel-class classifier x y 1))
        (holds (<= (pixel-distance (ink-pixel ink) (pixel image x y)) 2)
               "at pixel (~D ~D)" x y)))))

(defun drawing-union-image (members ink one-by-one)
  (let ((regions (mapcar #'realize members)))
    (with-raster-image (stream)
      (with-output-recording-options (stream :record nil)
        (if one-by-one
            (dolist (region regions)
              (draw-design stream region :ink ink))
            (draw-design stream (make-instance 'climi::standard-region-union :regions regions)
                         :ink ink))))))

(defproperty drawing.design.union-without-records-is-one-shape
    ((members (list (frequency (2 (gen-drawing-area)) (1 (gen-canvas-rectangle)))
                    :min-length 2 :max-length 4))
     (color (gen-ink)) (opacity (gen-member 1 1/2 1/4)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (let* ((ink (if (= opacity 1)
                  (realize color)
                  (realize (list :translucent color opacity))))
         (once (ink-pixel (if (= opacity 1) ink (compose-over ink +white+))))
         (image (drawing-union-image members ink nil))
         (separate (drawing-union-image members ink t))
         (classifiers (mapcar #'drawing-region-classifier members))
         (apart t))
    (do-drawing-pixels (x y image)
      (let* ((classes (loop for classifier in classifiers
                            collect (drawing-pixel-class classifier x y 1)))
             (touching (count :out classes :test-not #'eq)))
        (when (member :in classes)
          (holds (<= (pixel-distance once (pixel image x y)) 2) "at pixel (~D ~D)" x y))
        (if (< 1 touching)
            (setf apart nil)
            (holds (= (pixel separate x y) (pixel image x y))
                   "at pixel (~D ~D), which one member touches" x y))))
    (classify (if apart :apart :touching))))

(defun gen-drawing-composed-region (operation)
  "Compositions with an ellipse, which McCLIM does not reduce to polygons."
  (generator (tuple operation (gen-drawing-upright-ellipse) (gen-canvas-polygon))))

(defun drawing-check-composed-inside-a-clip (region color)
  (drawing-discarding-divisions
    (drawing-check-region
     (with-raster-image (stream)
       (with-drawing-options (stream :clipping-region (make-rectangle* 0 0 64 64))
         (draw-design stream (realize region) :ink (realize color))))
     region (realize color) :band 2)))

(defproperty drawing.design.intersection-inside-a-clip
    ((region (gen-drawing-composed-region :intersection)) (color (gen-ink)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-composed-inside-a-clip region color))

(defproperty drawing.design.difference-inside-a-clip
    ((region (gen-drawing-composed-region :difference)) (color (gen-ink)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-composed-inside-a-clip region color))

(defproperty drawing.design.intersection-without-a-clip
    ((region (gen-drawing-composed-region :intersection)) (color (gen-ink)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-region (drawing-design-image (realize region) :ink (realize color))
                        region (realize color) :band 2))

(defproperty drawing.design.composed-region-keeps-the-clip-of-the-caller
    ((region (frequency (1 (gen-drawing-composed-region :intersection))
                        (1 (gen-drawing-composed-region :difference))
                        (1 (tuple :outside (gen-drawing-area)))))
     (clip (gen-canvas-rectangle)) (color (gen-ink)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (classify (first region))
  (drawing-discarding-divisions
    (multiple-value-bind (design shown)
        (if (eq (first region) :outside)
            (values (compose-out (realize color) (realize (second region)))
                    (list :difference clip (second region)))
            (values (compose-in (realize color) (realize region))
                    (list :intersection clip region)))
      (drawing-check-region (drawing-design-image design :clipping-region (realize clip))
                            shown (realize color) :band 2))))

(defun drawing-check-uniform (image ink &optional (tolerance 0))
  (do-drawing-pixels (x y image)
    (holds (<= (pixel-distance (ink-pixel ink) (pixel image x y)) tolerance)
           "at pixel (~D ~D)" x y)))

(defproperty drawing.design.unbounded-designs-paint-the-plane
    ((kind (gen-member :color :opacity :everywhere :foreground :transparent :complement))
     (color (gen-ink)) (opacity (gen-member 1/2 1/4 3/4)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (classify kind)
  (ecase kind
    (:color (drawing-check-uniform (drawing-design-image (realize color)) (realize color)))
    (:opacity (drawing-check-uniform (drawing-design-image (make-opacity opacity))
                                     (make-gray-color (- 1 opacity)) 2))
    (:everywhere (drawing-check-uniform
                  (drawing-design-image +everywhere+ :ink (realize color)) (realize color)))
    (:foreground (drawing-check-uniform (drawing-design-image +foreground-ink+) +black+))
    (:transparent
     (drawing-check-uniform (drawing-design-image +transparent-ink+) +white+))
    (:complement
     (let ((image (drawing-design-image
                   (region-complement (make-rectangle* 100 100 120 120))
                   :ink (realize color))))
       (drawing-check-uniform image (realize color))))))

;;; Transparent output

(defclass drawing-counting-medium (climi::basic-medium)
  ((count :initform 0 :accessor drawing-medium-count)))

(macrolet ((define-counted (&rest names)
             `(progn
                ,@(loop for (name count) in names
                        for parameters = (loop repeat count collect (gensym))
                        collect `(defmethod ,name ((medium drawing-counting-medium) ,@parameters)
                                   (declare (ignore ,@parameters))
                                   (incf (drawing-medium-count medium)))))))
  (define-counted (medium-draw-point* 2) (medium-draw-points* 1) (medium-draw-line* 4)
    (medium-draw-lines* 1) (medium-draw-polygon* 3) (climi::medium-draw-bezigon* 3)
    (medium-draw-rectangle* 5) (medium-draw-rectangles* 2) (medium-draw-ellipse* 9)))

(defparameter *drawing-medium-operations*
  '((medium-draw-point* 3 4) (medium-draw-points* (3 4 5 6)) (medium-draw-line* 1 2 8 9)
    (medium-draw-lines* (1 2 8 9)) (medium-draw-polygon* (1 2 8 9 3 7) t t)
    (climi::medium-draw-bezigon* (1 2 3 3 5 5 8 9) nil nil)
    (medium-draw-rectangle* 1 2 8 9 t) (medium-draw-rectangles* (1 2 8 9) nil)
    (medium-draw-ellipse* 9 9 4 0 0 4 0 6 t)))

(defproperty drawing.design.only-transparent-ink-is-not-drawn
    ((operation (apply #'gen-member *drawing-medium-operations*))
     (kind (gen-member :transparent :zero-opacity :color :translucent :flipping :pattern)))
    (:suite :mcclim.properties.drawing)
  (let ((medium (make-instance 'drawing-counting-medium)))
    (setf (medium-ink medium)
          (ecase kind
            (:transparent +transparent-ink+)
            (:zero-opacity (make-opacity 0))
            (:color +red+)
            (:translucent (compose-in +red+ (make-opacity 1/9)))
            (:flipping +flipping-ink+)
            (:pattern (make-pattern #2A((0 0)) (list +transparent-ink+)))))
    (apply (first operation) medium (rest operation))
    (holds (= (drawing-medium-count medium)
              (if (member kind '(:transparent :zero-opacity)) 0 1)))))

(defproperty drawing.design.transparent-output-has-a-record
    ((rectangle (gen-canvas-rectangle)) (text (gen-boolean)) (filled (gen-boolean))
     (line-style (gen-line-style)))
    (:suite :mcclim.properties.drawing)
  (destructuring-bind (x y width height) (rest rectangle)
    (flet ((drawn (ink)
             (let* ((extent nil)
                    (image (with-raster-image (stream)
                             (setf extent
                                   (multiple-value-list
                                    (bounding-rectangle*
                                     (with-new-output-record (stream)
                                       (if text
                                           (draw-text* stream "Wj" x y :ink ink)
                                           (draw-rectangle* stream x y (+ x width) (+ y height)
                                                            :filled filled :ink ink
                                                            :line-style (realize line-style))))))))))
               (values image extent))))
      (multiple-value-bind (image extent) (drawn +transparent-ink+)
        (drawing-check-uniform image +white+)
        (holds (equalp extent (nth-value 1 (drawn +black+))))))))

(defproperty drawing.design.unbounded-designs-fill-the-clip
    ((kind (gen-member :color :everywhere)) (color (gen-ink)) (clip (gen-canvas-rectangle)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-region
   (with-raster-image (stream)
     (with-drawing-options (stream :clipping-region (realize clip))
       (if (eq kind :color)
           (draw-design stream (realize color))
           (draw-design stream +everywhere+ :ink (realize color)))))
   clip (realize color)))

(defproperty drawing.design.moved-tile-fills-the-plane
    ((size (gen-integer-in 2 20)) (dx (gen-integer-in -40 40)) (dy (gen-integer-in -40 40)))
    (:suite :mcclim.properties.drawing)
  (let* ((array (make-array (list size size) :initial-element 2))
         (tile (progn
                 (setf (aref array 0 0) 0 (aref array 0 1) 1)
                 (make-rectangular-tile (make-pattern array (list +red+ +green+ +blue+))
                                        size size))))
    (flet ((image (ink)
             (with-raster-image (stream)
               (draw-rectangle* stream 0 0 +canvas-size+ +canvas-size+ :ink ink))))
      (let ((plain (image tile))
            (moved (image (transform-region (make-translation-transformation dx dy) tile))))
        (do-drawing-pixels (x y moved)
          (holds (= (pixel moved x y) (pixel plain (mod (- x dx) size) (mod (- y dy) size)))
                 "pixel (~D ~D)" x y))))))

(defproperty drawing.design.nowhere-paints-nothing ((color (gen-ink)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-uniform (drawing-design-image +nowhere+ :ink (realize color)) +white+))

;;; Composite designs the specification requires

(defun gen-drawing-region-shape ()
  (gen-drawing-shape :lines nil))

(defproperty drawing.design.ink-in-region-paints-the-region
    ((shape (gen-drawing-shape)) (color (gen-ink)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (when (and (eq (first shape) :line) (equal (subseq shape 1 3) (subseq shape 3)))
    (discard))
  (let ((region (realize shape)))
    (holds (images-equal (drawing-design-image region :ink (realize color))
                         (drawing-design-image (compose-in (realize color) region))))))

(defproperty drawing.design.over-paints-the-background-first
    ((a (gen-drawing-region-shape)) (b (gen-drawing-region-shape))
     (ink-a (gen-ink)) (ink-b (gen-ink)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (let ((top (compose-in (realize ink-a) (realize a)))
        (bottom (compose-in (realize ink-b) (realize b))))
    (holds (images-equal (with-raster-image (stream)
                           (draw-design stream bottom)
                           (draw-design stream top))
                         (drawing-design-image (compose-over top bottom))))))

(defproperty drawing.design.region-as-ink-clips
    ((rectangle (gen-canvas-rectangle)) (shape (gen-drawing-area)) (color (gen-ink)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-region
   (drawing-design-image (realize rectangle)
                         :ink (compose-in (realize color) (realize shape)))
   (list :intersection rectangle shape) (realize color)))

(defproperty drawing.design.ink-out-of-region-clips
    ((rectangle (gen-canvas-rectangle)) (shape (gen-drawing-area)) (color (gen-ink)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-region
   (drawing-design-image (realize rectangle)
                         :ink (compose-out (realize color) (realize shape)))
   (list :difference rectangle shape) (realize color)))

;;; Colors

(defun gen-drawing-component ()
  (generator (map (lambda (n) (/ n 1000)) (gen-integer-in 0 1000))))

(defun gen-drawing-rgb ()
  (generator (tuple :rgb (gen-drawing-component) (gen-drawing-component)
                    (gen-drawing-component))))

(defun drawing-near-p (a b tolerance)
  (every (lambda (x y) (<= (abs (- x y)) tolerance)) a b))

(defproperty drawing.color.rgb-round-trip ((color (gen-drawing-rgb)))
    (:suite :mcclim.properties.drawing)
  (holds (drawing-near-p (rest color)
                         (multiple-value-list (color-rgb (realize color)))
                         1/255)))

(defproperty drawing.color.components-are-kept
    ((level (gen-integer-in 1 254)) (a (gen-integer-in -4 4)) (b (gen-integer-in -4 4)))
    (:suite :mcclim.properties.drawing)
  (flet ((gray (offset) (/ (+ level (/ offset 10)) 255)))
    (let ((first (make-gray-color (gray a))) (second (make-gray-color (gray b))))
      (holds (drawing-near-p (list (gray a) (gray b))
                             (list (color-rgb first) (color-rgb second))
                             1/10000)))))

(defproperty drawing.color.ihs-round-trip ((color (gen-drawing-rgb)))
    (:suite :mcclim.properties.drawing)
  (let ((rgb (multiple-value-list (color-rgb (realize color)))))
    (destructuring-bind (intensity hue saturation)
        (multiple-value-list (color-ihs (realize color)))
      (holds (<= 0 intensity (+ (sqrt 3d0) 1d-6)))
      (holds (<= 0 hue 1))
      (holds (<= 0 saturation 1))
      (holds (drawing-near-p rgb
                             (multiple-value-list
                              (color-rgb (make-ihs-color intensity hue saturation)))
                             1/100)))))

(defun gen-drawing-opacity ()
  (generator (map (lambda (n) (/ n 16)) (gen-integer-in 0 16))))

(define-descriptor :drawing-uniform (color opacity)
  :valid (and (or (null color) (descriptor-kind-p color :rgb)) (typep opacity '(real 0 1)))
  :realize (if color
               (compose-in (realize color) (make-opacity opacity))
               (make-opacity opacity)))

(defun gen-drawing-uniform (&key (color (gen-ink)))
  "A color with an opacity."
  (generator (tuple :drawing-uniform color (gen-drawing-opacity))))

(defun gen-drawing-colorless ()
  (generator (map (lambda (opacity) (list :drawing-uniform nil opacity))
                  (gen-drawing-opacity))))

(defun drawing-uniform-components (design)
  "Red, green, blue and opacity of a uniform design; the foreground is black."
  (let ((ink (climi::design-ink* design 0 0)))
    (multiple-value-list (climi::color-rgba ink))))

(defun drawing-model-components (descriptor)
  (destructuring-bind (color opacity) (rest descriptor)
    (append (if color (rest color) '(0 0 0)) (list opacity))))

(defun drawing-check-uniform-design (expected design)
  "Compare a design with components, whose color does not matter at opacity 0."
  (let ((actual (drawing-uniform-components design)))
    (holds (drawing-near-p (last expected) (last actual) 1/100))
    (when (plusp (fourth expected))
      (holds (drawing-near-p expected actual 1/100)))))

(defproperty drawing.color.opacity-round-trip ((opacity (gen-drawing-opacity)))
    (:suite :mcclim.properties.drawing)
  (holds (= opacity (opacity-value (make-opacity opacity)))))

(defproperty drawing.color.in-multiplies-opacities
    ((a (gen-drawing-opacity)) (b (gen-drawing-opacity)))
    (:suite :mcclim.properties.drawing)
  (flet ((opacity (design) (fourth (drawing-uniform-components design))))
    (holds (= (* a b) (opacity (compose-in (make-opacity a) (make-opacity b)))))
    (holds (= (* a (- 1 b)) (opacity (compose-out (make-opacity a) (make-opacity b)))))))

(defproperty drawing.color.in-everywhere-is-identity
    ((ink (frequency (1 (gen-ink)) (1 (gen-drawing-uniform)) (1 (gen-drawing-colorless)))))
    (:suite :mcclim.properties.drawing)
  (let ((ink (realize ink)))
    (holds (equalp (drawing-uniform-components ink)
                   (drawing-uniform-components (compose-in ink +everywhere+))))))

(defproperty drawing.color.opaque-over-is-foreground
    ((color (gen-ink))
     (background (frequency (1 (gen-ink)) (1 (gen-drawing-uniform))
                            (1 (gen-drawing-colorless)))))
    (:suite :mcclim.properties.drawing)
  (let ((color (realize color)))
    (holds (eq color (compose-over color (realize background))))))

(defun drawing-check-in (ink mask)
  (drawing-check-uniform-design
   (append (subseq (drawing-model-components ink) 0 3)
           (list (* (third ink) (third mask))))
   (compose-in (realize ink) (realize mask))))

(defun drawing-check-out (ink mask)
  (drawing-check-uniform-design
   (append (subseq (drawing-model-components ink) 0 3)
           (list (* (third ink) (- 1 (third mask)))))
   (compose-out (realize ink) (realize mask))))

(defun drawing-check-over (foreground background)
  (drawing-check-uniform-design
   (destructuring-bind ((r1 g1 b1 o1) (r2 g2 b2 o2))
       (list (drawing-model-components foreground) (drawing-model-components background))
     (let ((opacity (+ o1 (* (- 1 o1) o2))))
       (flet ((blend (a b)
                (if (zerop opacity) 0 (/ (+ (* o1 a) (* (- 1 o1) o2 b)) opacity))))
         (list (blend r1 r2) (blend g1 g2) (blend b1 b2) opacity))))
   (compose-over (realize foreground) (realize background))))

(defproperty drawing.color.colored-in-mask
    ((ink (gen-drawing-uniform))
     (mask (frequency (1 (gen-drawing-uniform)) (1 (gen-drawing-colorless)))))
    (:suite :mcclim.properties.drawing)
  (drawing-check-in ink mask))

(defproperty drawing.color.colorless-in-mask
    ((ink (gen-drawing-colorless)) (mask (gen-drawing-uniform)))
    (:suite :mcclim.properties.drawing)
  (drawing-check-in ink mask))

(defproperty drawing.color.out-of-mask
    ((ink (frequency (2 (gen-drawing-uniform)) (1 (gen-drawing-colorless))))
     (mask (frequency (1 (gen-drawing-uniform)) (1 (gen-drawing-colorless)))))
    (:suite :mcclim.properties.drawing)
  (drawing-check-out ink mask))

(defproperty drawing.color.colored-over-any
    ((foreground (gen-drawing-uniform))
     (background (frequency (1 (gen-drawing-uniform)) (1 (gen-drawing-colorless)))))
    (:suite :mcclim.properties.drawing)
  (when (= 0 (third foreground) (third background))
    (discard))
  (drawing-check-over foreground background))

(defproperty drawing.color.transparent-over-transparent
    ((foreground (gen-ink))
     (background (frequency (1 (gen-ink)) (1 (map (constantly nil) (gen-boolean))))))
    (:suite :mcclim.properties.drawing)
  (drawing-check-over (list :drawing-uniform foreground 0)
                      (list :drawing-uniform background 0)))

(defproperty drawing.color.colorless-over-colored
    ((foreground (gen-drawing-colorless)) (background (gen-drawing-uniform)))
    (:suite :mcclim.properties.drawing)
  (drawing-check-over foreground background))

;;; Text

(defun gen-drawing-words ()
  (gen-ascii-string))

(defproperty drawing.text.width-is-additive
    ((a (gen-drawing-words)) (b (gen-drawing-words)) (style (gen-text-style)))
    (:suite :mcclim.properties.drawing)
  (with-raster-image (stream :width 8 :height 8)
    (flet ((width (string)
             (values (text-size stream string :text-style (realize style)))))
      (holds (<= (abs (- (width (concatenate 'string a b)) (width a) (width b))) 1)
             "widths ~D ~D ~D" (width a) (width b) (width (concatenate 'string a b))))))

(defproperty drawing.text.cursor-motion-is-additive
    ((a (gen-drawing-words)) (b (gen-drawing-words)) (style (gen-text-style)))
    (:suite :mcclim.properties.drawing)
  (with-raster-image (stream :width 8 :height 8)
    (flet ((motion (string)
             (nth-value 2 (text-size stream string :text-style (realize style)))))
      (holds (<= (abs (- (motion (concatenate 'string a b)) (motion a) (motion b))) 1)
             "motions ~D ~D ~D" (motion a) (motion b)
             (motion (concatenate 'string a b))))))

(defproperty drawing.text.width-grows-with-the-string
    ((string (gen-drawing-words)) (style (gen-text-style)))
    (:suite :mcclim.properties.drawing)
  (with-raster-image (stream :width 8 :height 8)
    (loop for end from 0 to (length string)
          for previous = 0 then width
          for width = (text-size stream string :text-style (realize style) :end end)
          do (holds (<= previous width) "at length ~D" end))))

(defproperty drawing.text.width-is-the-cursor-motion
    ((string (gen-drawing-words)) (style (gen-text-style)))
    (:suite :mcclim.properties.drawing)
  (with-raster-image (stream :width 8 :height 8)
    (multiple-value-bind (width height x y)
        (text-size stream string :text-style (realize style))
      (declare (ignore height))
      (holds (= width x))
      (holds (= 0 y)))))

(defproperty drawing.text.glyphs-stay-in-their-rectangle
    ((string (gen-drawing-words)) (style (gen-text-style))
     (x (gen-canvas-coordinate)) (y (gen-canvas-coordinate)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (let* ((rectangle '())
         (image (with-raster-image (stream)
                  (setf rectangle (multiple-value-list
                                   (climb:text-bounding-rectangle*
                                    stream string :text-style (realize style))))
                  (draw-text* stream string x y :text-style (realize style)
                                                :align-x :baseline))))
    (destructuring-bind (left top right bottom &rest cursor) rectangle
      (declare (ignore cursor))
      (do-drawing-pixels (column row image)
        (unless (= *drawing-background* (pixel image column row))
          (classify :inked)
          (holds (and (<= (+ x left) column) (<= (+ column 1) (+ x right))
                      (<= (+ y top) row) (<= (+ row 1) (+ y bottom)))
                 "pixel (~D ~D) is outside ~S at (~D ~D)" column row rectangle x y))))))

(defun drawing-write-broken-picture (file contents)
  (ecase contents
    ((:empty :text)
     (with-open-file (stream file :direction :output :if-exists :supersede)
       (when (eq contents :text)
         (write-string "This is no picture." stream))))
    (:cut
     (write-bitmap-file file (make-array '(8 8) :initial-element 0)
                        :designs (list +red+) :format :png)
     (let ((bytes (alexandria:read-file-into-byte-vector file)))
       (alexandria:write-byte-vector-into-file (subseq bytes 0 (floor (length bytes) 2)) file
                                               :if-exists :supersede)))))

(defproperty drawing.pictures.broken-file-is-named-with-the-cause
    ((contents (gen-member :empty :text :cut)) (type (gen-member :png :jpeg :gif :tiff)))
    (:suite :mcclim.properties.drawing)
  (uiop:with-temporary-file (:pathname file :type "png")
    (drawing-write-broken-picture file contents)
    (let ((condition (handler-case (progn (make-pattern-from-bitmap-file file :format type) nil)
                       (unsupported-bitmap-format (condition) condition))))
      (holds condition "the broken file is read")
      (holds (search (pathname-name file) (princ-to-string condition)))
      (holds (some (lambda (argument) (typep argument 'error))
                   (simple-condition-format-arguments condition))))))

(defun gen-picture-color ()
  (generator (or (tuple (gen-integer-in 0 255) (gen-integer-in 0 255) (gen-integer-in 0 255))
                 (gen-member :transparent :foreground))))

(defun picture-design (color)
  (case color
    (:transparent +transparent-ink+)
    (:foreground +foreground-ink+)
    (t (apply #'make-rgb-color (mapcar (lambda (part) (/ part 255)) color)))))

(defun gen-picture ()
  "The height, the width and the numbers of the pixels, which count around if they are too few."
  (generator (tuple (gen-integer-in 1 20) (gen-integer-in 1 20)
                    (list (gen-integer-in 0 200) :min-length 1 :max-length 40))))

(defun picture-array (picture colors)
  (destructuring-bind (height width numbers) picture
    (let ((array (make-array (list height width))))
      (dotimes (index (array-total-size array) array)
        (setf (row-major-aref array index)
              (mod (+ index (nth (mod index (length numbers)) numbers)) colors))))))

(defun picture-pixels (pattern)
  (climi::pattern-array (climi::%collapse-pattern pattern 0 0 (pattern-width pattern)
                                                  (pattern-height pattern))))

(defun write-picture (file to-stream array &rest args)
  "Call WRITE-BITMAP-FILE with FILE, or with a stream of the element type TO-STREAM to it."
  (if to-stream
      (with-open-file (stream file :direction :output :if-exists :supersede
                                   :element-type to-stream)
        (apply #'write-bitmap-file stream array args))
      (apply #'write-bitmap-file file array args)))

(defproperty drawing.pictures.written-and-read-are-the-same
    ((picture (gen-picture))
     (colors (list (gen-picture-color) :min-length 1 :max-length 100))
     (format (gen-member :png :tiff :pixmap :xpm))
     (as-pixels (gen-boolean))
     (to-stream (gen-boolean)))
    (:suite :mcclim.properties.drawing)
  (let* ((array (picture-array picture (length colors)))
         ;; A TIFF file has no opacities.
         (designs (mapcar #'picture-design (if (eq format :tiff)
                                               (substitute :foreground :transparent colors)
                                               colors)))
         (pixels (picture-pixels (make-pattern array designs)))
         (stream-type (and to-stream '(unsigned-byte 8))))
    (uiop:with-temporary-file (:pathname file :type "data")
      (if as-pixels
          (write-picture file stream-type pixels :format format)
          (write-picture file stream-type array :designs designs :format format))
      (let ((read (make-pattern-from-bitmap-file file :format format)))
        (holds (equalp pixels (picture-pixels read)) "~S gives other pixels" format)))))

(defproperty drawing.pictures.bitmaps-written-and-read-are-the-same
    ((picture (gen-picture))
     (format (gen-member nil :bitmap :x11))
     (stream-type (gen-member nil 'character '(unsigned-byte 8)))
     (type (gen-member "xbm" "data")))
    (:suite :mcclim.properties.drawing)
  (let ((array (picture-array picture 2)))
    (uiop:with-temporary-file (:pathname file :type type)
      (apply #'write-picture file stream-type array (and format (list :format format)))
      (multiple-value-bind (read designs) (read-bitmap-file (or format :bitmap) file)
        (holds (equalp array read) "The numbers are ~S and not ~S" read array)
        (holds (equal (list +background-ink+ +foreground-ink+) designs)))
      (holds (equal (list (array-dimension array 1) (array-dimension array 0))
                    (let ((pattern (make-pattern-from-bitmap-file file)))
                      (list (pattern-width pattern) (pattern-height pattern))))))))

(defun picture-text (type width height colors)
  "The text of a file that names a size and has a single pixel."
  (ecase type
    (:bitmap (format nil "#define a_width ~D~%#define a_height ~D~%char a_bits[] = {~% 0x01};~%"
                     width height))
    (:xpm (format nil "/* XPM */~%static char *a[] = {~%\"~D ~D ~D 1\",~%\"X c red\",~%\"X\"};~%"
                  width height colors))))

(defproperty drawing.pictures.damaged-sizes-are-refused-at-once
    ((type (gen-member :bitmap :xpm))
     (width (gen-member 0 -1 1 9 3000 10000000))
     (height (gen-member 0 -1 1 2 10000000))
     (colors (gen-member 1 2 10000000)))
    (:suite :mcclim.properties.drawing)
  (when (and (= width height 1) (or (eq type :bitmap) (= colors 1)))
    (discard))
  (uiop:with-temporary-file (:stream stream :pathname file :type "data")
    (write-string (picture-text type width height colors) stream)
    (finish-output stream)
    (let* ((before (sb-ext:get-bytes-consed))
           (refused-p (handler-case (progn (read-bitmap-file type file) nil)
                        (unsupported-bitmap-format () t)))
           (bytes (- (sb-ext:get-bytes-consed) before)))
      (holds refused-p "It is read")
      (holds (< bytes 1000000) "~D bytes are allocated" bytes))))

;;; Comparison with the vector backends

(defun drawing-program-missing (program)
  (unless (ignore-errors
           (zerop (nth-value 2 (uiop:run-program (list program "--version")
                                                 :ignore-error-status t))))
    (format nil "~A is not on PATH" program)))

(defun drawing-rasterized (type write command)
  "Call WRITE to make a file of TYPE and return what COMMAND, a function of the
file and the PNG file to make, draws from it."
  (uiop:with-temporary-file (:pathname source :type type)
    (uiop:with-temporary-file (:pathname target :type "png")
      (funcall write source)
      (uiop:run-program (funcall command (uiop:native-namestring source)
                                 (uiop:native-namestring target)))
      (make-pattern-from-bitmap-file target :format :png))))

(defun drawing-load-svg ()
  "SVG is not among the dependencies of this system, so it is loaded on demand."
  (unless (find-package "MCCLIM-SVG")
    (let ((*standard-output* (make-broadcast-stream))
          (*error-output* (make-broadcast-stream)))
      (asdf:load-system "mcclim-svg"))))

(defun drawing-draw (stream scene)
  "Draw SCENE, which is a scene or a function of the stream."
  (if (functionp scene)
      (funcall scene stream)
      (draw-scene stream scene)))

(defun drawing-svg-image (scene)
  (drawing-load-svg)
  (drawing-rasterized
   "svg"
   (lambda (file)
     (with-output-to-drawing-stream (stream :svg file :width +canvas-size+
                                                      :height +canvas-size+)
       (drawing-draw stream scene)))
   (lambda (source target)
     (let ((size (princ-to-string +canvas-size+)))
       (list "rsvg-convert" "-b" "white" "-w" size "-h" size "-o" target source)))))

(defun drawing-pdf-image (scene)
  (drawing-rasterized
   "pdf"
   (lambda (file)
     (with-output-to-drawing-stream (stream :pdf file :device-type (list +canvas-size+
                                                                         +canvas-size+))
       (drawing-draw stream scene)))
   (lambda (source target)
     (list "gs" "-q" "-dSAFER" "-dBATCH" "-dNOPAUSE" "-sDEVICE=png16m" "-r72"
           (format nil "-g~Dx~:*~D" +canvas-size+)
           (format nil "-sOutputFile=~A" target) source))))

(defun drawing-ps-image (scene)
  (drawing-rasterized
   "ps"
   (lambda (file)
     (with-output-to-drawing-stream (stream :ps file :device-type (list +canvas-size+
                                                                        +canvas-size+))
       (drawing-draw stream scene)))
   (lambda (source target)
     (list "gs" "-q" "-dSAFER" "-dBATCH" "-dNOPAUSE" "-sDEVICE=png16m" "-r72"
           (format nil "-g~Dx~:*~D" +canvas-size+)
           (format nil "-sOutputFile=~A" target) source))))

(defun gen-drawing-portable-scene ()
  "Opaque scenes with an optional rectangular clip, which every backend can draw."
  (generator
   (map (lambda (operations clip) (list :scene operations nil clip))
        (gen-drawing-operations
         (lambda ()
           (generator
            (frequency
             (3 (gen-drawing-filled-operation))
             (1 (tuple :draw-rectangle (gen-canvas-rectangle) nil (gen-ink)
                       (gen-drawing-solid-line-style)))
             (1 (tuple :draw-polygon (gen-canvas-polygon) nil (gen-ink)
                       (gen-drawing-solid-line-style)))
             (1 (tuple :draw-line (gen-line :coordinate #'gen-canvas-coordinate) (gen-ink)
                       (gen-drawing-solid-line-style))))))
         5)
        (frequency (2 nil) (1 (gen-canvas-rectangle))))))

;;; Ghostscript makes the level 127 of the 0.5 in a document, where 127.5 is exact.
(defconstant +ghostscript-tolerance+ 1)

(defun drawing-check-scene (image scene band &optional (tolerance 0))
  (destructuring-bind (operations transformation clip) (rest scene)
    (declare (ignore transformation))
    (drawing-check-operations image operations :band band :clip clip
                                               :tolerance tolerance)))

(defproperty drawing.backend.svg-agrees-with-raster
    ((scene (gen-drawing-portable-scene)))
    (:suite :mcclim.properties.drawing :cost :heavy
     :skip-when (drawing-program-missing "rsvg-convert"))
  (drawing-check-scene (render-scene scene) scene 2)
  (drawing-check-scene (drawing-svg-image scene) scene 2))

(defproperty drawing.backend.pdf-agrees-with-raster
    ((scene (gen-drawing-portable-scene)))
    (:suite :mcclim.properties.drawing :cost :heavy
     :skip-when (drawing-program-missing "gs"))
  (drawing-check-scene (render-scene scene) scene 2)
  (drawing-check-scene (drawing-pdf-image scene) scene 2 +ghostscript-tolerance+))

(defproperty drawing.backend.ps-agrees-with-raster
    ((scene (gen-drawing-portable-scene)))
    (:suite :mcclim.properties.drawing :cost :heavy
     :skip-when (drawing-program-missing "gs"))
  (drawing-check-scene (render-scene scene) scene 2)
  (drawing-check-scene (drawing-ps-image scene) scene 2 +ghostscript-tolerance+))

(defproperty drawing.backend.documents-paint-a-union-once
    ((region (gen-drawing-composed-region :union)) (color (gen-ink))
     (opacity (gen-member 1/2 1/4 3/4)) (type (gen-member :svg :pdf :ps)))
    (:suite :mcclim.properties.drawing :cost :heavy
     :skip-when (or (drawing-program-missing "gs") (drawing-program-missing "rsvg-convert")))
  (classify type)
  (let* ((ink (realize (list :translucent color opacity)))
         (once (ink-pixel (compose-over ink +white+)))
         (classifier (drawing-region-classifier region))
         (image (funcall (ecase type
                           (:svg #'drawing-svg-image)
                           (:pdf #'drawing-pdf-image)
                           (:ps #'drawing-ps-image))
                         (lambda (stream)
                           (draw-design stream (realize region) :ink ink)))))
    (do-drawing-pixels (x y image)
      (ecase (drawing-pixel-class classifier x y 2)
        (:in (holds (<= (pixel-distance once (pixel image x y)) 3) "at pixel (~D ~D)" x y))
        (:out (holds (= *drawing-background* (pixel image x y)) "at pixel (~D ~D)" x y))
        (:edge)))))

(defproperty drawing.backend.pdf-fills-without-stroking
    ((shape (gen-drawing-area)) (ink (gen-ink)) (line-style (gen-drawing-solid-line-style)))
    (:suite :mcclim.properties.drawing
     :cost :heavy
     :skip-when (drawing-program-missing "gs"))
  (let ((scene (list :scene
                     (list (list (if (eq (first shape) :polygon) :draw-polygon :draw-ellipse)
                                 shape t ink line-style))
                     nil nil)))
    (drawing-check-scene (drawing-pdf-image scene) scene 1 +ghostscript-tolerance+)))

;;; Line widths, read from the documents

(defun drawing-number-before (text marker)
  "The number that precedes the last occurrence of MARKER in TEXT."
  (let* ((end (search marker text :from-end t))
         (start (position-if-not (lambda (character) (find character "0123456789."))
                                 text :end end :from-end t)))
    (read-from-string text t nil :start (1+ start) :end end)))

(defun drawing-line-width (backend drawer)
  "The width in device units of the last line that DRAWER draws, black, horizontal
and across column 50."
  (ecase backend
    (:raster
     (let ((image (with-raster-image (stream) (funcall drawer stream))))
       (loop for row below +canvas-size+
             sum (- 1 (/ (ldb (byte 8 0) (pixel image 50 row)) 255)))))
    (:pdf
     (drawing-number-before
      (map 'string #'code-char
           (flexi-streams:with-output-to-sequence (output)
             (with-output-to-drawing-stream (stream :pdf output)
               (funcall drawer stream))))
      (format nil " w~%")))
    (:ps
     (drawing-number-before
      (with-output-to-string (output)
        (with-output-to-drawing-stream (stream :ps output)
          (funcall drawer stream)))
      " setlinewidth"))
    (:svg
     (drawing-number-before
      (with-output-to-string (output)
        (with-output-to-drawing-stream (stream :svg output :width +canvas-size+
                                                           :height +canvas-size+)
          (funcall drawer stream)))
      "' stroke-dasharray='"))))

(defproperty drawing.line.width-in-coordinate-units
    ((half-thickness (gen-integer-in 1 6)) (scale (gen-integer-in 1 3))
     (unit (gen-member :coordinate :point)) (dashes (gen-member nil '(200 1))))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-load-svg)
  (labels ((draw (stream)
             (with-scaling (stream scale scale)
               (draw-line* stream 0 (/ 30 scale) 100 (/ 30 scale)
                           :line-thickness (* 2 half-thickness)
                           :line-unit unit :line-dashes dashes)))
           (draw-directly (stream)
             (with-output-recording-options (stream :record nil :draw t)
               (draw stream)))
           (replay-later (stream)
             (let ((record (with-output-recording-options (stream :record t :draw nil)
                             (with-new-output-record (stream) (draw stream)))))
               (with-output-recording-options (stream :draw t)
                 (with-translation (stream 1 2)
                   (replay-output-record record stream))))))
    (flet ((check (backend drawer expected)
             (let ((found (drawing-line-width backend drawer)))
               (holds (<= (abs (- expected found)) (/ expected 100))
                      "~A draws ~F units, expected ~D" backend found expected))))
      (classify unit)
      (ecase unit
        (:coordinate
         (let ((width (* 2 half-thickness scale)))
           (check :raster #'draw-directly width)
           (check :raster #'draw width)
           (check :raster #'replay-later width)
           (dolist (backend '(:pdf :ps :svg))
             (check backend #'draw width))))
        (:point
         (dolist (backend '(:pdf :ps))
           (check backend #'draw (* 2 half-thickness))))))))

;;; Text of documents in several fonts

(defun drawing-pdf-text-image (string text-style)
  "STRING drawn at once above the same string drawn by the character, each where
TEXT-SIZE ends the text before it. Twice the size of the page of 240 by 80."
  (drawing-rasterized
   "pdf"
   (lambda (file)
     (with-output-to-drawing-stream (stream :pdf file :device-type '(240 80))
       (draw-text* stream string 10 30 :text-style text-style)
       (loop for index below (length string)
             for width = (nth-value 2 (text-size stream string :text-style text-style
                                                               :end index))
             do (draw-text* stream (string (char string index)) (+ 10 width) 70
                            :text-style text-style))))
   (lambda (source target)
     (list "gs" "-q" "-dSAFER" "-dBATCH" "-dNOPAUSE" "-sDEVICE=png16m" "-r144" "-g480x160"
           (format nil "-sOutputFile=~A" target) source))))

(defparameter *drawing-mixed-characters*
  (append (coerce "aZ 9" 'list)
          (code-range #x00C0 #x00FF)
          (code-range #x03B1 #x03C9)
          (code-range #x0410 #x042F)
          (code-range #x4E00 #x4E03)
          (code-range #x1F600 #x1F603)))

(defproperty drawing.backend.pdf-text-agrees-with-text-size
    ((string (gen-string-of *drawing-mixed-characters* :max-length 10))
     (family (gen-member :fix :serif :sans-serif))
     (face (gen-member :roman :bold :italic)))
    (:suite :mcclim.properties.drawing :cost :heavy
     :skip-when (drawing-program-missing "gs"))
  (let ((image (handler-bind ((warning #'muffle-warning))
                 (drawing-pdf-text-image string (make-text-style family face 12)))))
    (flet ((inked-p (x y)
             (< (ldb (byte 8 8) (pixel image x y)) 128))
           (row-of (y) (if (< y 80) (+ y 80) (- y 80))))
      (classify (cond ((every (lambda (char) (< (char-code char) 256)) string) :latin-1)
                      ((some (lambda (char) (< (char-code char) 256)) string) :mixed)
                      (t :foreign)))
      (loop for y from 2 below 158
            do (loop for x from 2 below 478
                     when (inked-p x y)
                       do (holds (loop for dy from -2 to 2
                                       thereis (loop for dx from -2 to 2
                                                     thereis (inked-p
                                                              (+ x dx)
                                                              (max 0 (min 159 (+ (row-of y) dy))))))
                                 "pixel (~D ~D) has no counterpart" x y))))))
