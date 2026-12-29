(in-package #:mcclim-render)

(defun draw-contours (image design contours mask transformation clipping-region)
  (let* ((image-array (pattern-array image))
         (x1 0)
         (y1 0)
         (x2 (array-dimension image-array 1))
         (y2 (array-dimension image-array 0)))
    (multiple-value-call #'make-rectangle*
      (with-brushes (alpha)
        (flet ((draw (x y alpha)
                 (declare (type image-index x y)
                          (type octet alpha))
                 (set-value x y)))
          (declare (dynamic-extent #'draw))
          (setf (values x1 y1 x2 y2)
                (map-contour-coverage contours mask transformation x1 y1 x2 y2 #'draw)))))))

;;; Genera and X round the ends of a line and its thickness T, and a level line at row C then has T
;;; rows from C - floor(T/2). So there are no pixels that an upright or level line covers in part. A
;;; path with a slanted segment keeps its smooth edges as a whole, or its corners would break.

(defun upright-path-p (path)
  "Are all segments of PATH level or upright?"
  (and (not (path-curved path))
       (let ((points (path-reversed-points path)))
         (flet ((upright-p (from to)
                  (or (< (abs (- (car from) (car to))) 1d-6)
                      (< (abs (- (cdr from) (cdr to))) 1d-6))))
           (and (loop for (from to) on points
                      always (or (null to) (upright-p from to)))
                (or (not (path-closed path))
                    (upright-p (first points) (first (last points)))))))))

(defun whole-path (path transformation)
  "PATH in the coordinates of the image, rounded."
  (%make-path (loop for (x . y) in (path-reversed-points path)
                    collect (multiple-value-bind (x y) (transform-position transformation x y)
                              (path-point (climi::round-coordinate x)
                                          (climi::round-coordinate y))))
              (path-closed path)))

(defun move-contours (contours function)
  (loop for contour in contours
        collect (loop for (x . y) in contour
                      collect (cons (funcall function x) (funcall function y)))))

(defun cut-corners-p (thickness joint cap)
  "Whether a line has corners or ends that no whole pixels can show."
  (or (and (< 1 thickness) (member joint '(:bevel :none)))
      (and (< 3 thickness) (or (eq joint :round) (eq cap :round)))))

(defun draw-back-ends (path distance)
  "Move the ends of PATH back by DISTANCE to the left or up, along their segments."
  (let ((points (path-distinct-points path)))
    (flet ((moved (end next)
             (if (= (cdr end) (cdr next))
                 (cons (- (car end) distance) (cdr end))
                 (cons (car end) (- (cdr end) distance)))))
      (if (or (path-closed path) (null (rest points)))
          path
          (destructuring-bind (last before &rest others) (reverse points)
            (declare (ignore others))
            (%make-path (append (list (moved last before))
                                (rest (reverse (rest points)))
                                (list (moved (first points) (second points))))))))))

(defun upright-stroke-contours (path thickness joint cap)
  "The contours of a path from WHOLE-PATH. The edges are on whole pixels, apart from cut corners."
  (if (cut-corners-p thickness joint cap)
      (let ((offset (if (oddp thickness) 1/2 0)))
        (move-contours (stroke-contours (if (member cap '(:butt :no-end-point))
                                            (draw-back-ends path offset)
                                            path)
                                        thickness joint cap)
                       (lambda (place) (+ place offset))))
      (move-contours (stroke-contours path thickness :miter (if (eq cap :round) :square cap))
                     (lambda (place) (float (ceiling (- place 1d-6)) 1d0)))))

(defun stroke-paths (medium image design paths line-style transformation clipping-region)
  (let ((thickness (max 1 (line-style-effective-thickness line-style medium)))
        (joint (line-style-joint-shape line-style))
        (cap (line-style-cap-shape line-style)))
    (if (and (rectilinear-transformation-p transformation)
             (rigid-transformation-p transformation)
             (every #'upright-path-p paths))
        (draw-contours image design
                       (loop with thickness = (round thickness)
                             for path in (dash-paths (loop for path in paths
                                                           collect (whole-path path
                                                                               transformation))
                                                     line-style medium t)
                             nconc (upright-stroke-contours path thickness joint cap))
                       +non-zero+ +identity-transformation+ clipping-region)
        (draw-contours image design
                       (loop for path in (dash-paths paths line-style medium)
                             nconc (stroke-contours path thickness joint cap))
                       +non-zero+ transformation clipping-region))))

(defun fill-areas (image design contours transformation clipping-region)
  "Fill the union of what CONTOURS enclose."
  (draw-contours image design (mapcan #'aligned-contours contours)
                 +non-zero+ transformation clipping-region))

(defun fill-paths (image design paths transformation clipping-region)
  (draw-contours image design (mapcar #'path-reversed-points paths)
                 +odd-even+ transformation clipping-region))
