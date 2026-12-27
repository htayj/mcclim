(in-package #:mcclim-render)

;;; A path is a sequence of points joined by straight lines. Points are pairs of
;;; double floats. A curved path stands for a smooth curve, which has no corners.

(defstruct (render-path (:conc-name path-)
                        (:constructor %make-path (reversed-points &optional closed curved)))
  (reversed-points '() :type list)
  (closed nil :type boolean)
  (curved nil :type boolean))

(defparameter *flatness* 1/128
  "The largest distance in pixels between a curve and the lines that stand for it.")

(defconstant +distinct-distance+ 1d-3
  "Points that are closer to each other than this are the same point. Transformed coordinates
are single floats, whose rounding is larger than a millionth of a pixel.")

(defun path-point (x y)
  (cons (float x 1d0) (float y 1d0)))

(defun make-path (x y)
  (%make-path (list (path-point x y))))

(defun line-to (path x y)
  (push (path-point x y) (path-reversed-points path)))

(defun close-path (path)
  (setf (path-closed path) t))

(defun same-point-p (a b)
  (and (< (abs (- (car a) (car b))) +distinct-distance+)
       (< (abs (- (cdr a) (cdr b))) +distinct-distance+)))

(defun path-distinct-points (path)
  "The points of PATH without those that repeat their neighbor."
  (let ((result '()))
    (dolist (point (path-reversed-points path))
      (unless (and result (same-point-p point (first result)))
        (push point result)))
    (if (and (path-closed path) (rest result)
             (same-point-p (first result) (first (last result))))
        (rest result)
        result)))

(defun arc-steps (radius angle)
  "The number of lines that stand for an arc of a circle."
  (if (<= radius *flatness*)
      1
      (max 1 (ceiling (abs angle)
                      (* 2 (acos (- 1 (/ *flatness* (float radius 1d0)))))))))

(defun ellipse-path (cx cy rx ry theta eta1 eta2)
  "The part of an ellipse from parameter ETA1 to ETA2. It is closed if it is all of it."
  (let* ((extent (- eta2 eta1))
         (whole (<= (- (* 2 pi) 1d-9) extent))
         (steps (max (arc-steps (max rx ry) extent) (if whole 3 1)))
         (points '()))
    (loop for step from 0 to (if whole (1- steps) steps)
          for eta = (+ eta1 (/ (* step extent) steps))
          for x = (* rx (cos eta))
          for y = (* ry (sin eta))
          do (push (path-point (+ cx (- (* x (cos theta)) (* y (sin theta))))
                               (+ cy (* x (sin theta)) (* y (cos theta))))
                   points))
    (%make-path points whole t)))

(defun ellipse-arc (cx cy rx ry theta lambda1 lambda2)
  "The part of an ellipse between two angles, both seen from its center and measured
from its first axis."
  (flet ((parameter (angle)
           (atan (/ (sin angle) ry) (/ (cos angle) rx))))
    (let* ((2pi (* 2 pi))
           (eta1 (parameter lambda1))
           (extent (mod (- (parameter lambda2) eta1) 2pi)))
      ;; Rounding can turn a very small or a whole turn into the other.
      (cond ((and (< pi (- lambda2 lambda1)) (< extent 1d-9))
             (setf extent 2pi))
            ((and (< (- lambda2 lambda1) pi) (< (- 2pi 1d-9) extent))
             (setf extent 0d0)))
      (ellipse-path cx cy rx ry theta eta1 (+ eta1 extent)))))

;;; Contours run the same way round and do not cross themselves before they are
;;; filled together with the non-zero rule. Then the union is filled, and the
;;; common edge of two neighbors cancels out.

;;; The points of a contour are pairs of double floats.

(declaim (inline point-side))
(defun point-side (a b point)
  "Positive if POINT is on one side of the line from A to B, negative on the other."
  (let ((ax (car a)) (ay (cdr a)) (bx (car b)) (by (cdr b)) (x (car point)) (y (cdr point)))
    (declare (type double-float ax ay bx by x y))
    (- (* (- bx ax) (- y ay)) (* (- by ay) (- x ax)))))

(defun contour-direction (contour)
  "Twice the area of CONTOUR, positive or negative by its direction, and whether it is convex."
  (declare (type list contour) (optimize speed))
  (let* ((origin (first contour))
         (b (first (last contour)))
         (a (first (last contour 2)))
         (area 0d0)
         (left nil)
         (right nil)
         (turns 0)
         (heading (< (the double-float (car a)) (the double-float (car b)))))
    (declare (type double-float area) (type fixnum turns))
    (dolist (c contour)
      (let ((side (point-side a b c))
            (x (car b)) (next-x (car c)))
        (declare (type double-float x next-x))
        (incf area (point-side origin b c))
        (cond ((plusp side) (setf left t))
              ((minusp side) (setf right t)))
        (unless (= x next-x)
          (let ((forward (< x next-x)))
            (unless (eq forward heading)
              (setf heading forward)
              (incf turns)))))
      (shiftf a b c))
    (values area (and (not (and left right)) (<= turns 2)))))

(defun edges-meet-p (a b c d)
  (and (<= (max (min (car a) (car b)) (min (car c) (car d)))
           (min (max (car a) (car b)) (max (car c) (car d))))
       (<= (* (point-side a b c) (point-side a b d)) 0)
       (<= (* (point-side c d a) (point-side c d b)) 0)))

(defun contour-meets-itself-p (contour)
  (let* ((count (length contour))
         (edges (loop for index from 0
                      for (a . rest) on contour
                      for b = (or (first rest) (first contour))
                      collect (list (min (cdr a) (cdr b)) (max (cdr a) (cdr b)) index a b)))
         (active '()))
    (loop for edge in (sort edges #'< :key #'first)
          for (top nil index a b) = edge
          do (setf active (delete-if (lambda (other) (< (second other) top)) active))
             (loop for (nil nil other c d) in active
                   when (and (< 1 (mod (- index other) count) (1- count))
                             (edges-meet-p a b c d))
                     do (return-from contour-meets-itself-p t))
             (push edge active))))

(defun aligned-contours (contour)
  "Contours that do not cross themselves, run the same way round and enclose what
CONTOUR encloses by the odd-even rule."
  (flet ((align (contour area)
           (if (minusp area) (reverse contour) contour)))
    (multiple-value-bind (area convex) (contour-direction contour)
      (if (or convex (not (contour-meets-itself-p contour)))
          (list (align contour area))
          (let ((region (climi::decompose-polygon
                         (make-polygon (loop for (x . y) in contour collect (make-point x y))))))
            (loop for polygon in (region-set-regions region)
                  for piece = (loop for point in (polygon-points polygon)
                                    collect (path-point (point-x point) (point-y point)))
                  collect (align piece (contour-direction piece))))))))
