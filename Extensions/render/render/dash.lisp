(in-package #:mcclim-render)

(defun dash-pattern (line-style medium)
  "The lengths of the dashes and gaps of LINE-STYLE, or NIL for a solid line."
  (let ((dashes (coerce (or (line-style-effective-dashes line-style medium) '()) 'vector)))
    (when (some #'plusp dashes)
      dashes)))

(defun dash-path (path lengths)
  "The dashes of PATH. A dash that would start where the path ends is left out."
  (let ((points (path-distinct-points path))
        (dashes '())
        (dash '())
        (visible t)
        (index 0)
        (missing (aref lengths 0)))
    (when (and (path-closed path) (rest points))
      (setf points (append points (list (first points)))))
    (flet ((finish-dash ()
             (when visible
               (push (%make-path dash nil (path-curved path)) dashes))))
      (push (first points) dash)
      (loop for (from to) on points
            while to
            do (multiple-value-bind (direction available) (segment-direction from to)
                 (loop with position = 0d0
                       while (< (+ missing +distinct-distance+) (- available position))
                       do (incf position missing)
                          (push (offset-point from direction 0 position) dash)
                          (finish-dash)
                          (setf dash (list (first dash))
                                visible (not visible)
                                index (mod (1+ index) (length lengths))
                                missing (aref lengths index))
                       finally (decf missing (- available position)))
                 (push to dash)))
      (finish-dash))
    (nreverse dashes)))

(defun dash-paths (paths line-style medium &optional whole-lengths-p)
  "The dashes of PATHS. WHOLE-LENGTHS-P rounds the lengths, but no dash or gap away."
  (let ((lengths (dash-pattern line-style medium)))
    (when (and lengths whole-lengths-p)
      (setf lengths (map 'vector (lambda (length)
                                   (if (plusp length) (max 1 (round length)) 0))
                         lengths)))
    (if lengths
        (loop for path in paths
              nconc (dash-path path lengths))
        paths)))
