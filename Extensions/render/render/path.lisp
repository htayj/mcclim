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

(defconstant +distinct-distance+ 1d-6
  "Points that are closer to each other than this are the same point.")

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
