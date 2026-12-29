(cl:in-package #:clim-properties)

;;; DRAW-DESIGN of arcs, polylines and Bezier curves

(defun drawing-check-classifier (image classifier ink &key (band 1))
  "Check IMAGE, on which only the shape of CLASSIFIER was painted once with INK."
  (let ((pixel (ink-pixel ink)))
    (do-drawing-pixels (x y image)
      (ecase (drawing-pixel-class classifier x y band)
        (:in (classify :inside)
         (holds (= pixel (pixel image x y)) "at pixel (~D ~D)" x y))
        (:out (holds (= *drawing-background* (pixel image x y)) "at pixel (~D ~D)" x y))
        (:edge)))))

(defun drawing-check-same-output (function design transformation options)
  "FUNCTION draws on a stream with drawing options what DESIGN stands for, however
TRANSFORMATION comes in. Returns the image without a transformation."
  (let ((transformation (realize transformation))
        (options (append options (list :line-joint-shape :round))))
    (flet ((image (draw)
             (with-raster-image (stream) (funcall draw stream)))
           (same-p (a b)
             (<= (image-diff-count a b :tolerance *drawing-rounding-tolerance*) 8)))
      (let ((plain (image (lambda (stream) (apply #'draw-design stream design options))))
            (expected (image (lambda (stream)
                               (apply function stream :transformation transformation
                                      options)))))
        (holds (same-p plain (image (lambda (stream) (apply function stream options)))))
        (holds (same-p expected
                       (image (lambda (stream)
                                (apply #'draw-design stream
                                       (transform-region transformation design) options)))))
        (holds (same-p expected
                       (image (lambda (stream)
                                (apply #'draw-design stream design
                                       :transformation transformation options)))))
        plain))))

(defproperty drawing.design.elliptical-arc
    ((ellipse (frequency (1 (gen-drawing-full-ellipse)) (2 (gen-drawing-slice))))
     (ink (gen-ink)) (thickness (gen-integer-in 1 6))
     (transformation (gen-drawing-rectilinear-transformation)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  "An arc is a path, so that it is stroked and :FILLED has no effect."
  (destructuring-bind (cx cy r1dx r1dy r2dx r2dy start end) (rest ellipse)
    (let ((arc (make-elliptical-arc* cx cy r1dx r1dy r2dx r2dy
                                     :start-angle start :end-angle end))
          (angles (when start (list :start-angle start :end-angle end)))
          (options (list :ink (realize ink) :line-thickness thickness)))
      (drawing-check-classifier
       (drawing-check-same-output
        (lambda (stream &rest options)
          (apply #'draw-ellipse* stream cx cy r1dx r1dy r2dx r2dy
                 :filled nil (append angles options)))
        arc transformation options)
       (drawing-arc-classifier (rest ellipse) (list :line-style thickness :butt :round nil))
       (realize ink))
      (holds (images-equal (drawing-design-image arc :ink (realize ink) :filled t)
                           (drawing-design-image arc :ink (realize ink) :filled nil))))))

(defun drawing-near-path-classifier (vertices ends thickness)
  "The stroke of the path through VERTICES, with round joints. ENDS are positions around
which it is not known what is painted."
  (let ((half (/ thickness 2)) (edges (geometry-edges vertices nil)))
    (lambda (left top right bottom)
      (let* ((x (/ (+ left right) 2)) (y (/ (+ top bottom) 2))
             (radius (drawing-distance (list left top) (list x y)))
             (distance (loop for (a b) in edges
                             minimize (geometry-distance-to-edge x y a b))))
        (cond ((<= (+ half radius) distance) :out)
              ((loop for end in ends
                       thereis (<= (drawing-distance end (list x y)) (+ half radius)))
               :edge)
              ((<= (+ distance radius) half) :in)
              (t :edge))))))

(defproperty drawing.design.polyline
    ((polyline (gen-polyline :coordinate #'gen-canvas-coordinate))
     (ink (gen-ink)) (thickness (gen-integer-in 1 6))
     (transformation (gen-drawing-rectilinear-transformation)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (destructuring-bind (closed . vertices) (rest polyline)
    (classify (if closed :closed :open))
    (let ((options (list :ink (realize ink) :line-thickness thickness)))
      (drawing-check-classifier
       (drawing-check-same-output
        (lambda (stream &rest options)
          (apply #'draw-polygon* stream (alexandria:flatten vertices)
                 :closed closed :filled nil options))
        (realize polyline) transformation options)
       (drawing-near-path-classifier (if closed
                                         (append vertices (list (first vertices)))
                                         vertices)
                                     (unless closed
                                       (list (first vertices) (alexandria:lastcar vertices)))
                                     thickness)
       (realize ink) :band 1/4))))

(defun gen-drawing-curves ()
  "The positions after the first of a composite curve, three for each segment."
  (flet ((gen-curve ()
           (generator (tuple (gen-canvas-coordinate) (gen-canvas-coordinate)
                             (gen-canvas-coordinate) (gen-canvas-coordinate)
                             (gen-canvas-coordinate) (gen-canvas-coordinate)))))
    (generator (map #'cons (gen-curve) (list (gen-curve) :max-length 2)))))

(defproperty drawing.design.bezier-curve
    ((curves (gen-drawing-curves)) (shape (gen-member :path :outline :area))
     (ink (gen-ink)) (thickness (gen-integer-in 1 6))
     (transformation (gen-drawing-rectilinear-transformation)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (classify shape)
  (let* ((closed (not (eq shape :path)))
         (filled (eq shape :area))
         (segments (geometry-curve-segments curves closed))
         (coordinates (geometry-curve-coordinates segments))
         (vertices (geometry-curve-vertices segments 32)))
    (drawing-check-classifier
     (drawing-check-same-output
      (lambda (stream &rest options)
        (apply #'climi::draw-bezigon* stream coordinates :closed closed :filled filled options))
      (if closed
          (climi::make-bezigon* coordinates)
          (climi::make-polybezier* coordinates))
      transformation
      (list* :ink (realize ink) :line-thickness thickness
             (when closed (list :filled filled))))
     (if filled
         (drawing-polygon-classifier vertices)
         (drawing-near-path-classifier vertices
                                       (list (first vertices) (alexandria:lastcar vertices))
                                       thickness))
     (realize ink) :band (if filled 1 1/4))))

(defproperty drawing.design.ink-out-of-region-paints-the-rest
    ((shape (gen-drawing-area)) (color (gen-ink))
     (transformation (gen-drawing-rectilinear-transformation)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (let ((design (compose-out (realize color) (realize shape)))
        (everything '(:rect -8 -8 80 80)))
    (drawing-check-region (drawing-design-image design)
                          (list :difference everything shape) (realize color) :band 2)
    (drawing-check-region
     (drawing-design-image design :transformation (realize transformation))
     (list :difference everything
           (drawing-transformed-shape (geometry-model-matrix transformation) shape))
     (realize color) :band 2)))

(defun document-operators (type drawer)
  "The last word of each line in the document that DRAWER draws."
  (uiop:with-temporary-file (:pathname file :type (string-downcase type))
    (let ((pdf:*compress-streams* nil))
      (climi::invoke-with-output-to-drawing-stream drawer type file))
    (loop for line in (uiop:read-file-lines file :external-format :latin-1)
          collect (subseq line (1+ (or (position #\Space line :from-end t) -1))))))

(defproperty drawing.design.curve-stays-a-curve-in-a-document
    ((type (gen-member :ps :pdf)) (curves (gen-drawing-curves))
     (shape (gen-member :path :outline :area)) (width (gen-member 1 1/2 3)))
    (:suite :mcclim.properties.drawing)
  (let* ((closed (not (eq shape :path)))
         (filled (eq shape :area))
         (segments (geometry-curve-segments curves closed)))
    (flet ((operators (drawer)
             (document-operators type (lambda (stream)
                                        (with-scaling (stream width 1)
                                          (funcall drawer stream))))))
      (let ((found (operators (lambda (stream)
                                (climi::draw-bezigon*
                                 stream (geometry-curve-coordinates segments)
                                 :closed closed :filled filled))))
            (of-an-ellipse (operators (lambda (stream)
                                        (draw-ellipse* stream 30 30 20 0 0 20
                                                       :filled filled)))))
        (holds (= (length segments) (count "c" found :test #'string=)))
        (holds (= (count "l" of-an-ellipse :test #'string=)
                  (count "l" found :test #'string=)))))))
