(in-package #:mcclim-render)

;;; STROKE-CONTOURS returns closed contours, whose winding numbers add up. Each side
;;; of the path is offset by half the thickness.

(defparameter *miter-limit* 4
  "The largest distance from a corner to the tip of its miter, in multiples of half
the thickness. What sticks out farther is cut off.")

(defun offset-point (point direction left forward)
  "The point LEFT to the side of and FORWARD from POINT, seen along DIRECTION."
  (let ((dx (car direction))
        (dy (cdr direction)))
    (cons (+ (car point) (- (* forward dx) (* left dy)))
          (+ (cdr point) (* forward dy) (* left dx)))))

(defun segment-direction (from to)
  "The unit vector from FROM to TO and their distance."
  (let* ((dx (- (car to) (car from)))
         (dy (- (cdr to) (cdr from)))
         (length (sqrt (+ (* dx dx) (* dy dy)))))
    (values (cons (/ dx length) (/ dy length)) length)))

(defun arc-points (center direction radius angle)
  "Points on a circle, from the left of DIRECTION clockwise by ANGLE, without ends."
  (loop with steps = (arc-steps radius angle)
        for step from 1 below steps
        for turn = (/ (* angle step) steps)
        collect (offset-point center direction
                              (* radius (cos turn)) (* radius (sin turn)))))

(defun outer-joint-points (corner in out half angle joint)
  "Points between the offset edges on the outer side of a corner."
  (ecase joint
    ((:bevel :none) '())
    (:round (arc-points corner in half angle))
    (:miter
     (let* ((tip (/ half (cos (/ angle 2))))
            (limit (* half *miter-limit*)))
       (if (<= tip limit)
           (list (offset-point corner in half (* half (tan (/ angle 2)))))
           (let ((forward (/ (- limit (* half (cos (/ angle 2)))) (sin (/ angle 2)))))
             (list (offset-point corner in half forward)
                   (offset-point corner out half (- forward)))))))))

(defun side-points (points closed half joint)
  "The left side of the path through POINTS, which are distinct from their neighbors.
A closed path has its first two points at its end again."
  (let ((side '())
        (corner (first points)))
    (flet ((add (direction)
             (push (offset-point corner direction half 0) side)))
      (let ((in (segment-direction corner (second points))))
        (unless closed
          (add in))
        (loop for (point next) on (rest points)
              do (setf corner point)
              while next
              do (let* ((out (segment-direction corner next))
                        (cross (- (* (car in) (cdr out)) (* (cdr in) (car out))))
                        (dot (+ (* (car in) (car out)) (* (cdr in) (cdr out)))))
                   (add in)
                   (when (minusp cross)
                     (setf side (revappend (outer-joint-points corner in out half
                                                               (atan (abs cross) dot) joint)
                                           side)))
                   (add out)
                   (setf in out)))
        (unless closed
          (add in))
        (nreverse side)))))

(defun closed-side-points (points half joint)
  (side-points (append points (list (first points) (second points))) t half joint))

(defun cap-points (end direction half cap)
  "Points between the two sides of a line that arrives at END."
  (ecase cap
    ((:butt :no-end-point) '())
    (:square (list (offset-point end direction half half)
                   (offset-point end direction (- half) half)))
    (:round (arc-points end direction half pi))))

(defun dot-contours (point half cap)
  "The caps of a line without length."
  (let ((direction '(1d0 . 0d0)))
    (ecase cap
      ((:butt :no-end-point) '())
      (:square (list (append (cap-points point direction half cap)
                             (cap-points point '(-1d0 . 0d0) half cap))))
      (:round (list (list* (offset-point point direction half 0)
                           (arc-points point direction half (* 2 pi))))))))

(defun stroke-contours (path thickness joint cap)
  (let* ((half (/ thickness 2d0))
         (closed (path-closed path))
         (joint (if (path-curved path) :round joint))
         (points (path-distinct-points path))
         (back (reverse points)))
    (cond ((null (rest points))
           (dot-contours (first points) half cap))
          (closed
           (list (closed-side-points points half joint)
                 (closed-side-points back half joint)))
          (t
           (flet ((cap (points)
                    (cap-points (first points)
                                (segment-direction (second points) (first points))
                                half cap)))
             (list (append (side-points points nil half joint)
                           (cap back)
                           (side-points back nil half joint)
                           (cap points))))))))
