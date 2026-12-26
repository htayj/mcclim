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

(defun stroke-paths (medium image design paths line-style transformation clipping-region)
  (draw-contours image design
                 (loop with thickness = (max 1 (line-style-effective-thickness
                                                line-style medium))
                       for path in (dash-paths paths line-style medium)
                       nconc (stroke-contours path thickness
                                              (line-style-joint-shape line-style)
                                              (line-style-cap-shape line-style)))
                 +non-zero+ transformation clipping-region))

(defun fill-areas (image design contours transformation clipping-region)
  "Fill the union of what CONTOURS enclose."
  (draw-contours image design (mapcan #'aligned-contours contours)
                 +non-zero+ transformation clipping-region))

(defun fill-paths (image design paths transformation clipping-region)
  (draw-contours image design (mapcar #'path-reversed-points paths)
                 +odd-even+ transformation clipping-region))
