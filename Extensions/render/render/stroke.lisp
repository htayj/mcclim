(in-package #:mcclim-render)

;;; STROKE-CONTOURS returns contours that together cover the ink of a line: all that is
;;; within half the thickness of a segment, in a joint or in a cap. They may overlap,
;;; but none of them winds around a place in both directions, so no ink is lost.
;;;
;;; Several segments share one contour, a run. On the inner side of a corner the offset
;;; edges cross, and the contour turns at the crossing. That cuts a triangle off each
;;; of the two segments, which has to lie within the other one. If a segment is too
;;; short for that, the run ends at the corner, the next one starts there, and the
;;; joint gets a contour of its own.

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

(defun corner-turn (in out)
  "The angle between two directions, and true if the turn is to the left."
  (let ((cross (- (* (car in) (cdr out)) (* (cdr in) (car out))))
        (dot (+ (* (car in) (car out)) (* (cdr in) (cdr out)))))
    (values (atan (abs cross) dot) (plusp cross))))

(defun joint-points (corner in out half joint)
  "The offset points on the outer side of a corner in the order of the line, and true
if that is the left side."
  (multiple-value-bind (angle left-turn) (corner-turn in out)
    (if left-turn
        ;; Seen from the other end of the line, the outer side is the left one.
        (flet ((back (direction)
                 (cons (- (car direction)) (- (cdr direction)))))
          (values (nreverse (outer-points corner (back out) (back in) half angle joint))
                  nil))
        (values (outer-points corner in out half angle joint) t))))

(defun outer-points (corner in out half angle joint)
  (append (list (offset-point corner in half 0))
          (outer-joint-points corner in out half angle joint)
          (list (offset-point corner out half 0))))

(defun joint-contour (corner in out half joint)
  (multiple-value-bind (points left) (joint-points corner in out half joint)
    (cons corner (if left points (nreverse points)))))

(defun crossing-reach (half angle)
  "How far the triangles that the crossing at a corner cuts off reach along both
segments."
  (max (* half (tan (/ angle 2))) (* half (sin angle))))

(defun run-contours (points half joint)
  "Contours of the segments between POINTS and of the joints between them."
  (let ((contours '())
        (left '())
        (right '())
        (used 0d0))
    (multiple-value-bind (in in-length)
        (segment-direction (first points) (second points))
      (flet ((start-run (point direction)
               (setf left (list (offset-point point direction half 0) point)
                     right (list (offset-point point direction (- half) 0))
                     used 0d0))
             (finish-run (point direction)
               (push (offset-point point direction half 0) left)
               (push point left)
               (push (offset-point point direction (- half) 0) right)
               (push (append (reverse left) right) contours)))
        (start-run (first points) in)
        (loop for (corner next) on (rest points)
              while next
              do (multiple-value-bind (out out-length) (segment-direction corner next)
                   (multiple-value-bind (angle left-turn) (corner-turn in out)
                     (let ((back (* half (tan (/ angle 2))))
                           (reach (crossing-reach half angle)))
                       (cond ((and (<= (+ used reach) in-length) (<= reach out-length))
                              (let ((outer (joint-points corner in out half joint))
                                    (inner (offset-point corner in (if left-turn half (- half))
                                                         (- back))))
                                (if left-turn
                                    (setf left (cons inner left)
                                          right (revappend outer right))
                                    (setf left (revappend outer left)
                                          right (cons inner right))))
                              (setf used reach))
                             (t
                              (finish-run corner in)
                              (push (joint-contour corner in out half joint) contours)
                              (start-run corner out)))))
                   (setf in out
                         in-length out-length))
              finally (finish-run corner in))))
    contours))

(defun cap-points (end direction half cap)
  "Points between the two sides of a line that arrives at END."
  (ecase cap
    ((:butt :no-end-point) '())
    (:square (list (offset-point end direction half half)
                   (offset-point end direction (- half) half)))
    (:round (arc-points end direction half pi))))

(defun cap-contour (end direction half cap)
  (list* end
         (offset-point end direction half 0)
         (append (cap-points end direction half cap)
                 (list (offset-point end direction (- half) 0)))))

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
         (joint (if (path-curved path) :round joint))
         (points (path-distinct-points path))
         (first (first points))
         (second (second points)))
    (cond ((null second)
           (dot-contours first half cap))
          ((path-closed path)
           (list* (joint-contour first
                                 (segment-direction (first (last points)) first)
                                 (segment-direction first second)
                                 half joint)
                  (run-contours (append points (list first)) half joint)))
          (t
           (destructuring-bind (last before &rest others) (reverse points)
             (declare (ignore others))
             (list* (cap-contour first (segment-direction second first) half cap)
                    (cap-contour last (segment-direction before last) half cap)
                    (run-contours points half joint)))))))
