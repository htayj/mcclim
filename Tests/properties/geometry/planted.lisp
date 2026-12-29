(cl:in-package #:clim-properties)

(define-planted-defect geometry.compose-swapped
    (:suite :mcclim.properties.geometry :function compose-transformations)
  (lambda (a b) (call-original b a)))

(define-planted-defect geometry.strict-rectangle
    (:suite :mcclim.properties.geometry
     :method (region-contains-position-p (standard-rectangle t t)))
  (lambda (region x y)
    (and (call-original region x y) (/= x (rectangle-min-x region)))))

(define-planted-defect geometry.inverse-is-transpose
    (:suite :mcclim.properties.geometry :function invert-transformation)
  (lambda (transformation)
    (call-original transformation)
    (destructuring-bind (mxx mxy myx myy tx ty) (geometry-matrix transformation)
      (make-transformation mxx myx mxy myy (- tx) (- ty)))))

(define-planted-defect geometry.polygon-bounds-skip-last-vertex
    (:suite :mcclim.properties.geometry :method (bounding-rectangle* (standard-polygon)))
  (lambda (region)
    (geometry-extent (loop for point in (butlast (polygon-points region))
                           collect (multiple-value-list (point-position point))))))

(define-planted-defect geometry.rectangle-set-intersection-is-union
    (:suite :mcclim.properties.geometry
     :method (region-intersection (climi::standard-rectangle-set
                                   climi::standard-rectangle-set)))
  (lambda (a b) (region-union a b)))

(define-planted-defect geometry.polygon-difference-swapped
    (:suite :mcclim.properties.geometry
     :method (region-difference (standard-polygon standard-polygon)))
  (lambda (a b) (call-original b a)))

(define-planted-defect geometry.collinear-lines-unnoticed
    (:suite :mcclim.properties.geometry
     :method (region-intersection (standard-line standard-line)))
  (lambda (a b)
    (let ((region (call-original a b)))
      (if (linep region) +nowhere+ region))))

(define-planted-defect geometry.angle-ignores-transformation
    (:suite :mcclim.properties.geometry :function climi::transform-angle)
  (lambda (transformation angle)
    (declare (ignore transformation))
    angle))

(define-planted-defect geometry.rounded-corners-lie-on-the-line
    (:suite :mcclim.properties.geometry :function climi::overcuts-line/polygon)
  (lambda (x1 y1 x2 y2 points)
    (call-original (float x1 1f0) (float y1 1f0) (float x2 1f0) (float y2 1f0)
                   (loop for point in points
                         collect (make-point (float (point-x point) 1f0)
                                             (float (point-y point) 1f0))))))

(define-planted-defect geometry.almost-level-edges-divide-by-zero
    (:suite :mcclim.properties.geometry :function climi::restrict-line-on-y-interval*)
  (lambda (x1 y1 x2 y2 top bottom)
    (flet ((x-at (y)
             (+ (* (- y y1) (/ (- x2 x1) (- y2 y1))) x1)))
      (values (x-at top) top (x-at bottom) bottom))))

(define-planted-defect geometry.every-polygon-is-convex
    (:suite :mcclim.properties.geometry :function climi::convex-polygon-p)
  (constantly t))

(define-planted-defect geometry.complement-contains-what-differs
    (:suite :mcclim.properties.geometry
     :method (region-contains-region-p (climi::standard-region-complement bounding-rectangle)))
  (lambda (a b)
    (not (region-intersects-region-p a (region-complement b)))))

(define-planted-defect geometry.interrupted-lines-are-compared-as-sets
    (:suite :mcclim.properties.geometry :function climi::slice-contains-line-p)
  (lambda (slice line)
    (region-equal line (region-intersection line slice))))

(define-planted-defect geometry.arcs-contain-what-is-near-them
    (:suite :mcclim.properties.geometry :method (region-contains-position-p (elliptical-arc t t)))
  (lambda (arc x y)
    (multiple-value-bind (x y) (untransform-position (climi::polar->screen arc) x y)
      (<= 9/10 (+ (* x x) (* y y)) 11/10))))

(define-planted-defect geometry.bezigons-are-coarse-polygons
    (:suite :mcclim.properties.geometry
     :method (region-contains-position-p (climi::standard-bezigon t t)))
  (lambda (bezigon x y)
    (region-contains-position-p (climi::polything<-bezierthing bezigon) x y)))

(define-planted-defect geometry.curves-are-their-chords
    (:suite :mcclim.properties.geometry
     :method (region-contains-position-p (climi::standard-polybezier t t)))
  (lambda (curve x y)
    (region-contains-position-p (climi::polything<-bezierthing curve) x y)))

(define-planted-defect geometry.rectangles-of-an-application-are-open
    (:suite :mcclim.properties.geometry :method (region-contains-position-p (rectangle t t)))
  (lambda (rectangle x y)
    (multiple-value-bind (x1 y1 x2 y2) (rectangle-edges* rectangle)
      (and (<= x1 x) (< x x2) (<= y1 y) (< y y2)))))

(define-planted-defect geometry.flat-arcs-divide-by-zero
    (:suite :mcclim.properties.geometry :method (region-contains-position-p (elliptical-arc t t)))
  (lambda (arc x y)
    (when (zerop (min (climi::ellipse-radius-x arc) (climi::ellipse-radius-y arc)))
      (error 'division-by-zero))
    (call-original arc x y)))

(define-planted-defect geometry.printed-objects-lose-their-first-slot
    (:suite :mcclim.properties.geometry :method (climi::simple-pprint-object-args (t t)))
  (lambda (stream object)
    (let ((text (with-output-to-string (arguments) (call-original arguments object))))
      (write-string text stream :start (or (position #\: text :start (1+ (position #\: text)))
                                           (length text))))))

(define-planted-defect geometry.thin-ellipses-are-flat
    (:suite :mcclim.properties.geometry :function climi::ellipse-normal-radii*)
  (lambda (a b c f)
    (when (< (expt (+ a c) 2) (* 1d6 (- f)))
      (call-original a b c f))))
