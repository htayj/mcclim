;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 1998-2002 Gilbert Baumann <unk6@rz.uni-karlsruhe.de>
;;;  (c) copyright 1998-2000 Michael McDonald <mikemac@mikemac.com>
;;;  (c) copyright 2019 Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; This file contains implementation of the region predicate protocol
;;; for several region classes. A few rules to follow:
;;;
;;; - use coordinate functions for comparisons
;;; - when possible, provide a method for a protocol class, and when
;;;   beneficial, also provide a method for standard class
;;; - all "region" parameters must be specialized
;;; - the most general specialization is BOUNDING-RECTANGLE
;;;
;;; Regions which must be handled:
;;;
;;;   - 0 dimensions: point
;;;   - 1 dimensions: polyline, elliptical-arc
;;;   - 2 dimensions: polygon, ellipse
;;;
;;; Additionally a line and a rectangle should be handled (they are
;;; frequently used as special cases of a polyline and a polygon).
;;;
;;; Methods should be defined from the most general to the most
;;; specific. Methods specialized to REGION, methods being a
;;; consequence of the dimensionality rule and finally methods
;;; specific to a particular region type. Unbounded regions and region
;;; sets have their methods defined elsewhere.

(in-package #:climi)

;;;   REGION-INTERSECTS-REGION-P region1 region2
;;;
;;;        Returns nil if region-intersection of the two regions region1 and
;;;        region2 would be +nowhere+; otherwise, it returns t.
;;;
;;;        aka region1 and region2 are not disjoint, aka A ∩ B ≠ ∅
;;;

;;; "generic" version
(defun region-or-its-rectangle (object)
  "OBJECT, or its bounding rectangle if it is only that: an output record that a program builds on
the protocol class is no region."
  (if (typep object 'region)
      object
      (copy-bounding-rectangle object)))

(defmethod region-intersects-region-p ((a bounding-rectangle) (b bounding-rectangle))
  (if (and (typep a 'region) (typep b 'region))
      (not (region-equal +nowhere+ (region-intersection a b)))
      (region-intersects-region-p (region-or-its-rectangle a) (region-or-its-rectangle b))))

(defmethod region-intersects-region-p
    ((a standard-region-complement) (b standard-region-complement))
  (declare (ignore a b))
  t)

(define-commutative-method region-intersects-region-p
    ((a bounding-rectangle) (b standard-region-complement))
  (not (region-contains-region-p (region-complement b) a)))

(defmethod region-intersects-region-p :around
    ((a bounding-rectangle) (b bounding-rectangle))
  (multiple-value-bind (x1 y1 x2 y2) (bounding-rectangle* a)
    (multiple-value-bind (u1 v1 u2 v2) (bounding-rectangle* b)
      (cond ((and (<= u1 x2) (<= x1 u2)
                  (<= v1 y2) (<= y1 v2))
             (call-next-method))
            (t
             nil)))))

(defmethod region-intersects-region-p ((a standard-rectangle) (b standard-rectangle))
  (declare (ignorable a b))
  ;; for rectangles, the bounding rectangle test is correct, so if we
  ;; wind up here, we can just return T.
  t)

;;;   REGION-CONTAINS-REGION-P region1 region2
;;;
;;;        Returns T if all points in the region REGION1 are members of
;;;        the region REGION2; otherwise, it returns NIL.
;;;
;;;        aka region2 is a subset of region1, aka B\A = ∅
;;;

;;; "generic" version
(defmethod region-contains-region-p :around
    ((a bounding-rectangle) (b bounding-rectangle))
  (or (eq a b)
      (call-next-method)))

(defmethod region-contains-region-p ((a bounding-rectangle) (b bounding-rectangle))
  (if (and (typep a 'region) (typep b 'region))
      (region-equal +nowhere+ (region-difference b a))
      (region-contains-region-p (region-or-its-rectangle a) (region-or-its-rectangle b))))

(defmethod region-contains-region-p ((a standard-rectangle) (b bounding-rectangle))
  (with-standard-rectangle* (x1 y1 x2 y2) a
    (with-bounding-rectangle* (bx1 by1 bx2 by2) b
      (and (<= x1 bx1) (<= y1 by1) (>= x2 bx2) (>= y2 by2)))))

(defun convex-polygon-p (polygon)
  "Whether POLYGON turns to one side only, and goes around once."
  (let ((left nil) (right nil) (turns 0) (heading nil) (first-heading nil)
        (points (polygon-points polygon)))
    (loop with (a b) = (last points 2)
          for c in points
          do (multiple-value-bind (ax ay) (point-position a)
               (multiple-value-bind (bx by) (point-position b)
                 (multiple-value-bind (cx cy) (point-position c)
                   (let ((side (- (* (- bx ax) (- cy by)) (* (- by ay) (- cx bx)))))
                     (cond ((plusp side) (setf left t))
                           ((minusp side) (setf right t))))
                   (unless (= bx cx)
                     (let ((new (if (< bx cx) :right :left)))
                       (cond ((null heading) (setf first-heading new))
                             ((not (eq new heading)) (incf turns)))
                       (setf heading new))))))
             (shiftf a b c))
    (unless (eq heading first-heading)
      (incf turns))
    (and (not (and left right)) (<= turns 2))))

(defmethod region-contains-region-p ((a standard-polygon) (b standard-rectangle))
  (with-standard-rectangle* (x1 y1 x2 y2) b
    (and (region-contains-position-p a x1 y1)
         (region-contains-position-p a x2 y1)
         (region-contains-position-p a x2 y2)
         (region-contains-position-p a x1 y2)
         (or (convex-polygon-p a)
             (call-next-method)))))

(defmethod region-contains-region-p
    ((a standard-region-intersection) (b bounding-rectangle))
  (every (lambda (part) (region-contains-region-p part b))
         (standard-region-set-regions a)))

(defmethod region-contains-region-p ((a bounding-rectangle) (b standard-region-complement))
  nil)

(defmethod region-contains-region-p ((a standard-region-complement) (b bounding-rectangle))
  (not (region-intersects-region-p (region-complement a) b)))

(defmethod region-contains-region-p
    ((a standard-region-complement) (b standard-region-complement))
  (or (eq a b)
      (region-contains-region-p (region-complement b)
                                (region-complement a))))

(defmethod region-contains-region-p ((a standard-ellipse) (b standard-ellipse))
  (and (member (ellipse-outline-side a b) '(:coincident :inside))
       (or (null (ellipse-start-angle a))
           (>= (- (ellipse-end-angle a) (ellipse-start-angle a)) (* 2 pi))
           (ellipse-sector-contains-ellipse-p a b))))

(defun ellipse-sector-contains-ellipse-p (a b)
  "Returns true if the ellipse B, known to be inside the outline of the slice A,
is also between its sides. False may mean that this could not be decided."
  (if (region-equal (ellipse-center-point a) (ellipse-center-point b))
      (multiple-value-bind (a-start a-end) (ellipse-angles a)
        (multiple-value-bind (b-start b-end) (ellipse-angles b)
          (<= (+ (mod (- b-start a-start) (* 2 pi)) (- b-end b-start))
              (- a-end a-start))))
      (multiple-value-bind (acx acy) (ellipse-center-point* a)
        (multiple-value-bind (bcx bcy) (ellipse-center-point* b)
          (and (region-contains-position-p a bcx bcy)
               (let ((outline (multiple-value-call #'make-ellipse* bcx bcy
                                (values-list (ellipse-given-radii b)))))
                 (loop for angle in (multiple-value-list (ellipse-angles a))
                       for side = (multiple-value-call #'make-line* acx acy
                                    (%ellipse-angle->position a angle))
                       never (region-intersects-region-p side outline))))))))

(defun slice-contains-line-p (slice line)
  "Whether nothing is missing of LINE in SLICE. The parts of a line that is interrupted are not
exactly on it, so a comparison as sets may not see the gap."
  (let ((visible (region-intersection line slice)))
    (and (typep visible 'line)
         (region-equal line visible))))

;;; Ellipse is a convex object. That Implies that if each of the rectangle
;;; vertexes lies inside it, then whole rectangle fits as well. We take a
;;; special care for ellipses with start/end angle.
(defmethod region-contains-region-p ((a standard-ellipse) (b standard-rectangle))
  (with-standard-rectangle* (x1 y1 x2 y2) b
    (if (null (ellipse-start-angle a))
        (and (region-contains-position-p a x1 y1)
             (region-contains-position-p a x2 y1)
             (region-contains-position-p a x1 y2)
             (region-contains-position-p a x2 y2))
        (flet ((fits (l) (slice-contains-line-p a l)))
          (and (fits (make-line* x1 y1 x2 y1))
               (fits (make-line* x2 y1 x2 y2))
               (fits (make-line* x2 y2 x1 y2))
               (fits (make-line* x1 y2 x1 y1)))))))

(defmethod region-contains-region-p ((a standard-ellipse) (polygon standard-polygon))
  (if (null (ellipse-start-angle a))
      (map-over-polygon-coordinates
       #'(lambda (x y)
           (unless (region-contains-position-p a x y)
             (return-from region-contains-region-p nil)))
       polygon)
      (map-over-polygon-segments
       #'(lambda (x1 y1 x2 y2)
           (unless (slice-contains-line-p a (make-line* x1 y1 x2 y2))
             (return-from region-contains-region-p nil)))
       polygon))
  T)

(defmethod region-contains-region-p ((a polygon) (b standard-ellipse))
  (eq :inside (ellipse-polygon-side b a)))

(defmethod region-contains-region-p ((a bounding-rectangle) (b point))
  (region-contains-position-p a (point-x b) (point-y b)))

;;; "generic" version
(defmethod region-equal ((a bounding-rectangle) (b bounding-rectangle))
  (if (and (typep a 'region) (typep b 'region))
      (region-equal +nowhere+ (region-exclusive-or a b))
      (region-equal (region-or-its-rectangle a) (region-or-its-rectangle b))))

(defmethod region-equal ((a standard-region-complement) (b standard-region-complement))
  (region-equal (region-complement a) (region-complement b)))

(define-commutative-method region-equal
    ((a bounding-rectangle) (b standard-region-complement))
  nil)

;;; Dimensionality rule

(defmethod region-equal ((a point) (b path))  nil)
(defmethod region-equal ((a point) (b area))  nil)
(defmethod region-equal ((a path)  (b point)) nil)
(defmethod region-equal ((a path)  (b area))  nil)
(defmethod region-equal ((a area)  (b point)) nil)
(defmethod region-equal ((a area)  (b path))  nil)

(defmethod region-equal ((a point) (b point))
  (and (coordinate= (point-x a) (point-x b))
       (coordinate= (point-y a) (point-y b))))

(defmethod region-equal ((xs standard-rectangle-set) (ys standard-rectangle-set))
  ;; Our bands representation is canonic
  (equal (standard-rectangle-set-bands xs)
         (standard-rectangle-set-bands ys)))

(defmethod region-equal ((a standard-region-intersection) (b standard-region-intersection))
  (let ((as (region-set-regions a))
        (bs (region-set-regions b)))
    (or (and (subsetp as bs :test #'region-equal)
             (subsetp bs as :test #'region-equal))
        (call-next-method))))

(defmethod region-equal ((a standard-rectangle) (b standard-rectangle))
  (multiple-value-bind (x1 y1 x2 y2) (rectangle-edges* a)
    (multiple-value-bind (u1 v1 u2 v2) (rectangle-edges* b)
      (and (coordinate= x1 u1)
           (coordinate= y1 v1)
           (coordinate= x2 u2)
           (coordinate= y2 v2)))))

(defmethod region-equal ((a standard-rectangle) (b path)) nil)
(defmethod region-equal ((a path) (b standard-rectangle)) nil)

(defmethod region-equal ((a standard-line) (b standard-line))
  (or (and (region-equal (line-start-point a) (line-start-point b))
           (region-equal (line-end-point a) (line-end-point b)))
      (and (region-equal (line-start-point a) (line-end-point b))
           (region-equal (line-end-point a) (line-start-point b)))))

(defmethod region-equal ((a standard-elliptical-arc) (b standard-elliptical-arc))
  (and (eq :coincident (ellipse-outline-side a b))
       (ellipse-angles-equal a b)))

(defmethod region-equal ((a standard-ellipse) (b standard-ellipse))
  (and (eq :coincident (ellipse-outline-side a b))
       (ellipse-angles-equal a b)))
