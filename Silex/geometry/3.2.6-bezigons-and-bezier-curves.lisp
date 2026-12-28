;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 2014 Robert Strandh <robert.strandh@gmail.com>
;;;  (c) copyright 2016-2018 Cyrus Harmon <ch-github@bobobeach.com>
;;;  (c) copyright 2021 Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; 3.2.6 Bezigons and (composite) bezier curves
;;;

(in-package #:clim-internals)

;;; Basically, when the region protocol is truly integrated, the protocol class
;;; polyline should be a subclass of the protocol class polybezier and the
;;; protocol class polygon should be a subclass of the protocol class bezigon.

(defclass bezier-thing ()
  ((plist
    :type list
    :initform '()
    :accessor %bezier-thing-plist)
   (points
    :type list
    :initarg :points
    :initform '())))

(defmethod bezigon-points ((object bezier-thing))
  (slot-value object 'points))


(defmethod bezigon-order ((object bezier-thing))
  (declare (ignore object))
  4)

(defmethod map-over-bezigon-segments (function (object bezier-thing))
  (do-sequence* ((p0 p1 p2 p3) (bezigon-points object) 3)
    (funcall function
             (point-x p0) (point-y p0)
             (point-x p1) (point-y p1)
             (point-x p2) (point-y p2)
             (point-x p3) (point-y p3))))

(defun map-over-bezigon-segments* (function coord-seq order)
  (assert (= 4 order))
  (do-sequence* ((x0 y0 x1 y1 x2 y2 x3 y3) coord-seq 6)
    (funcall function x0 y0 x1 y1 x2 y2 x3 y3)))

(defclass standard-polybezier (cached-bbox-mixin bezier-thing polybezier) ())
(defclass standard-bezigon (cached-bbox-mixin bezier-thing bezigon) ())

(defun make-polybezier (point-seq)
  (assert (= (mod (length point-seq) 3) 1))
  (make-instance 'standard-polybezier :points (coerce point-seq 'list)))

(defun make-polybezier* (coord-seq)
  (assert (= (mod (length coord-seq) 6) 2))
  (make-polybezier (coord-seq->point-seq coord-seq)))

(defun make-bezigon (point-seq)
  (assert (region-equal (elt point-seq 0) (last-elt point-seq)))
  (make-instance 'standard-bezigon :points (coerce point-seq 'list)))

(defun make-bezigon* (coord-seq)
  (make-bezigon (coord-seq->point-seq coord-seq)))

(defmethod transform-region (transformation (object bezier-thing))
  (let ((points (bezigon-points object)))
    (make-instance (class-of object)
                   :points (mapcar (curry #'transform-region transformation)
                                   points))))

(defmethod bounding-rectangle* ((object bezier-thing))
  (let* ((points (bezigon-points object))
         (p0 (car points))
         (minx (point-x p0))
         (miny (point-y p0))
         (maxx minx)
         (maxy miny))
    (map-over-bezigon-segments
     (lambda (x0 y0 x1 y1 x2 y2 x3 y3)
       (multiple-value-bind (x1 x2) (cubic-bezier-dimension-min-max x0 x1 x2 x3)
         (minf minx x1)
         (maxf maxx x2))
       (multiple-value-bind (y1 y2) (cubic-bezier-dimension-min-max y0 y1 y2 y3)
         (minf miny y1)
         (maxf maxy y2)))
     object)
    (values minx miny maxx maxy)))

(defun curve-crossed-p (x y tolerance x0 y0 x1 y1 x2 y2 x3 y3)
  "Whether a ray from X, Y to the right crosses a Bezier curve an odd number of times, or :ON if
the curve goes through X, Y. The curve is halved where the box around its control points holds
the position; elsewhere its ends decide."
  (declare (type double-float x y tolerance x0 y0 x1 y1 x2 y2 x3 y3))
  (let ((left (min x0 x1 x2 x3)) (right (max x0 x1 x2 x3))
        (top (min y0 y1 y2 y3)) (bottom (max y0 y1 y2 y3)))
    (cond ((or (< (+ right tolerance) x) (< (+ bottom tolerance) y) (< y (- top tolerance)))
           nil)
          ((< x (- left tolerance))
           (not (eq (> y0 y) (> y3 y))))
          ((and (<= (- right left) tolerance) (<= (- bottom top) tolerance))
           :on)
          (t
           (flet ((middle (a b)
                    (declare (type double-float a b))
                    (/ (+ a b) 2)))
             (declare (inline middle))
             (let* ((x01 (middle x0 x1)) (x12 (middle x1 x2)) (x23 (middle x2 x3))
                    (y01 (middle y0 y1)) (y12 (middle y1 y2)) (y23 (middle y2 y3))
                    (x012 (middle x01 x12)) (x123 (middle x12 x23))
                    (y012 (middle y01 y12)) (y123 (middle y12 y23))
                    (xm (middle x012 x123)) (ym (middle y012 y123))
                    (first (curve-crossed-p x y tolerance x0 y0 x01 y01 x012 y012 xm ym)))
               (if (eq first :on)
                   :on
                   (let ((second (curve-crossed-p x y tolerance
                                                  xm ym x123 y123 x23 y23 x3 y3)))
                     (if (eq second :on)
                         :on
                         (not (eq first second)))))))))))

(defun position-and-curves (x y region)
  "Like CURVE-CROSSED-P for all the curves of REGION: true inside of a bezigon."
  (multiple-value-bind (x1 y1 x2 y2) (bounding-rectangle* region)
    (let ((tolerance (float (position-tolerance x y x1 y1 x2 y2) 1d0))
          (crossed nil))
      (when (and (<= (- x1 tolerance) x (+ x2 tolerance))
                 (<= (- y1 tolerance) y (+ y2 tolerance)))
        (map-over-bezigon-segments
         (lambda (&rest coordinates)
           (let ((result (apply #'curve-crossed-p (float x 1d0) (float y 1d0) tolerance
                                (mapcar (lambda (c) (float c 1d0)) coordinates))))
             (when (eq result :on)
               (return-from position-and-curves :on))
             (setf crossed (not (eq crossed result)))))
         region))
      crossed)))

#+ (or)
;;; Here be dragons. Basically this means: don't mix bezier things with other
;;; regions until the following methods are implemented. The existing
;;; implementation is still useful for rendering purposes though. The list of
;;; the specialized methods below is not exhaustive, i.e it is possible to
;;; represent a rectangle with a bezigon (or a polyline with a polybezier).
(progn
  ;; A default method based on region-difference should do.
  (defmethod region-equal ((r1 polybezier) (r2 polybezier))
    (error "IMPLEMENT ME!"))

  (defmethod region-equal ((r1 bezigon) (r2 bezigon))
    (error "IMPLEMENT ME!"))

  ;; Trivial
  (defmethod region-contains-region-p ((r1 polybezier) (r2 polybezier))
    (error "IMPLEMENT ME!"))

  ;; Ha ha, good luck (check out convex hull property of bezier curves).
  ;;
  ;; Alternatively throw in the bucket, polygonize everything and treat bezier
  ;; things as polygons.
  (defmethod region-contains-region-p ((r1 bezigon) (r2 bezigon))
    (error "IMPLEMENT ME!"))

  (defmethod region-contains-region-p ((r1 bezigon) (r2 bounding-rectangle))
    (error "IMPLEMENT ME!"))

  (defmethod region-contains-region-p ((r1 bounding-rectangle) (r2 bezigon))
    (error "IMPLEMENT ME!"))

  ;; This method should also check whether r2 ends at the start of r1 or whether
  ;; we could match them.
  (defmethod region-union ((r1 polybezier) (r2 polybezier))
    (error "IMPLEMENT ME!")
    (let* ((r1-points (bezigon-points r1))
           (r2-points (bezigon-points r2))
           (pn-a (last-elt r1-points))
           (pn-b (first    r2-points)))
      (if (region-equal pn-a pn-b)
          (make-instance 'standard-polybezier :points (append r1-points r2-points))
          (call-next-method))))

  ;; This method should find "equal" segments (may be also in reverse order) and
  ;; based on that split r1 into multiple bezier curves.
  (defmethod region-difference ((r1 polybezier) (r2 polybezier))
    (error "IMPLEMENT ME!"))

  ;; This method should first try to collect "equal" and if there are some
  ;; return this as an union of (possibly) disjoint curves. Otherwise it should
  ;; return a points for individual segments intersections (see "Complete
  ;; Subdivision Algorithms, I: Intersection of Bezier Curves" by Chee
  ;; K. Yap). The latter should be also applied to polylines.
  (defmethod region-intersection ((r1 polybezier) (r2 polybezier))
    (error "IMPLEMENT ME!")))

#- (or)
;;; Hacked versions of important methods (added ad-hoc).
(progn
  (defun polything<-bezierthing (region)
    (let ((result (getf (%bezier-thing-plist region) :polygon)))
      (or result
          (let* ((coords (expand-point-seq (bezigon-points region)))
                 (coords (polygonalize-bezigon coords)))
            (etypecase region
              (standard-bezigon
               (setf result (make-polygon* coords)))
              (standard-polybezier
               (setf result (make-polyline* coords :closed nil))))
            (setf (getf (%bezier-thing-plist region) :polygon) result)))))

  (defmethod region-contains-position-p ((region standard-polybezier) x y)
    (eq (position-and-curves x y region) :on))

  (defmethod region-contains-position-p ((region standard-bezigon) x y)
    (and (position-and-curves x y region) t))

  (define-commutative-method region-intersection
      ((a bounding-rectangle) (b standard-bezigon))
    (region-intersection a (polything<-bezierthing b)))

  (define-commutative-method region-difference
      ((a bounding-rectangle) (b standard-bezigon))
    (region-difference a (polything<-bezierthing b)))

  (define-commutative-method region-union
      ((a bounding-rectangle) (b standard-bezigon))
    (region-union a (polything<-bezierthing b))))

