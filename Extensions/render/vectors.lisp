(in-package #:mcclim-render)

(defun aa-cells-sweep/rectangle (image-array design state clipping-region)
  (let ((x1 0)
        (y1 0)
        (x2 (array-dimension image-array 1))
        (y2 (array-dimension image-array 0)))
    (with-brushes (alpha)
      (flet ((draw (x y alpha)
               (declare (type image-index x y)
                        (type fixnum alpha))
               (setf alpha (min (abs alpha) 255))
               (set-value x y)))
        (declare (dynamic-extent #'draw))
        (%aa-cells-sweep/rectangle state x1 y1 x2 y2 #'draw)))))

(declaim (inline aa-line-f))
(defun aa-line-f (state mxx mxy myx myy tx ty x1 y1 x2 y2)
  (declare (type coordinate mxx mxy myx myy tx ty))
  (let ((x1 (+ (* mxx x1) (* mxy y1) tx))
        (y1 (+ (* myx x1) (* myy y1) ty))
        (x2 (+ (* mxx x2) (* mxy y2) tx))
        (y2 (+ (* myx x2) (* myy y2) ty)))
    (aa::line-f state x1 y1 x2 y2)))

(defun aa-stroke-paths (medium image design paths line-style state transformation clip-region)
  (aa-fill-contours image design
                    (loop with thickness = (max 1 (line-style-effective-thickness
                                                   line-style medium))
                          for path in (dash-paths paths line-style medium)
                          nconc (stroke-contours path thickness
                                                 (line-style-joint-shape line-style)
                                                 (line-style-cap-shape line-style)))
                    state transformation clip-region))

(defun aa-fill-paths (image design paths state transformation clip-region)
  (aa-fill-contours image design (mapcar #'path-reversed-points paths)
                    state transformation clip-region))

(defun aa-fill-contours (image design contours state transformation clip-region)
  (vectors::state-reset state)
  (multiple-value-bind (mxx mxy myx myy tx ty)
      (climi::get-transformation transformation)
    (dolist (contour contours)
      (loop with first = (first contour)
            for (from to) on contour
            for (x1 . y1) = from
            for (x2 . y2) = (or to first)
            do (aa-line-f state mxx mxy myx myy tx ty x1 y1 x2 y2))))
  (aa-cells-sweep/rectangle (pattern-array image) design state clip-region))

(defun %aa-scanline-sweep (scanline function start end)
  "Call FUNCTION for each pixel on the polygon covered by
SCANLINE. The pixels are scanned in increasing X. The sweep can
be limited to a range by START (included) or/and END (excluded)."
  (declare (optimize speed (debug 0) (safety 0) (space 2))
           (type (function (fixnum fixnum fixnum) *) function)
           (type fixnum start end))
  (let* ((x-min (max start (aa::cell-x (first scanline))))
         (x-max x-min)
         (cover 0)
         (y (aa::scanline-y scanline))
         (cells scanline)
         (last-x nil))
    (declare (type fixnum x-min x-max)
             (type (or null fixnum) last-x))
    ;; Skip initial cells that are before START.
    (loop while (and cells (< (aa::cell-x (car cells)) start))
          do (incf cover (aa::cell-cover (car cells)))
             (setf last-x (aa::cell-x (car cells))
                   cells (cdr cells)))
    (dolist (cell cells)
      (let ((x (aa::cell-x cell)))
        (when (and last-x (> x (1+ last-x)))
          (let ((alpha (aa::compute-alpha cover 0)))
            (unless (zerop alpha)
              (let ((start-x (max start (1+ last-x)))
                    (end-x   (min end x)))
                (maxf x-max end-x)
                (loop for ix from start-x below end-x
                      do (funcall function ix y alpha))))))
        (when (>= x end)
          (return (values x-min x-max)))
        (incf cover (aa::cell-cover cell))
        (let ((alpha (aa::compute-alpha cover (aa::cell-area cell))))
          (unless (zerop alpha)
            (funcall function x y alpha)))
        (setf last-x x)))
    (values x-min x-max)))

(defun %aa-cells-sweep/rectangle (state x1 y1 x2 y2 function)
  "Call FUNCTION for each pixel on the polygon described by
previous call to LINE or LINE-F. The pixels are scanned in
increasing Y, then on increasing X. This is limited to the
rectangle region specified with (X1,Y1)-(X2,Y2) (where X2 must be
greater than X1 and Y2 must be greater than Y1, to describe a
non-empty region.)"
  (let ((scanlines (aa::freeze-state state))
        (x-min x2)
        (x-max x1)
        (y-min y2)
        (y-max y1))
    (dolist (scanline scanlines)
      (let ((y (aa::scanline-y scanline)))
        (when (<= y1 y (1- y2))
          (minf y-min y)
          (maxf y-max y)
          (multiple-value-bind (xa xb)
              (%aa-scanline-sweep scanline function x1 x2)
            (minf x-min xa)
            (maxf x-max xb)))))
    (make-rectangle* x-min y-min x-max y-max)))
