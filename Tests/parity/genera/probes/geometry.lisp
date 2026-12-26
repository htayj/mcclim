(take-results)

(defun signals-p (function)
  (handler-case (progn (funcall function) nil)
    (error () t)))

(probe "geometry.edges"
  (let ((box (make-bounding-rectangle 10 20 41 60)))
    (list (bounding-rectangle-left box) (bounding-rectangle-top box)
          (bounding-rectangle-right box) (bounding-rectangle-bottom box))))
(probe "geometry.center"
  (bounding-rectangle-center* (make-bounding-rectangle 10 20 40 60)))
(probe "geometry.center.odd"
  (bounding-rectangle-center* (make-bounding-rectangle 10 20 41 60)))
(probe "geometry.center.ellipse"
  (bounding-rectangle-center* (make-ellipse* 10 10 5 0 0 5)))
(probe "geometry.center.point"
  (point-position (bounding-rectangle-center (make-bounding-rectangle 10 20 40 60))))
(probe "geometry.set-position"
  (let ((box (make-bounding-rectangle 10 20 41 60)))
    (list (truth (eq box (bounding-rectangle-set-position box 100 200)))
          (multiple-value-list (bounding-rectangle* box)))))
(probe "geometry.set-position.line"
  (signals-p #'(lambda () (bounding-rectangle-set-position (make-line* 1 2 3 4) 100 200))))
(probe "geometry.set-position.rectangle"
  (signals-p #'(lambda () (bounding-rectangle-set-position (make-rectangle* 1 2 3 4) 100 200))))

(probe "geometry.fix-coordinate"
  (mapcar #'fix-coordinate
          (list 0 1 -1 0.4 0.5 0.6 1.5 2.5 -0.5 -0.6 -1.5 1/2 3/2 -1/2 -3/2 7.0d0 2.5d0)))
(probe "geometry.fix-coordinate.nil"
  (signals-p #'(lambda () (fix-coordinate nil))))
(probe "geometry.fix-coordinates"
  (let ((a 1.5) (b 2) (c -0.7))
    (list (multiple-value-list (fix-coordinates a b c)) a b c)))
(probe "geometry.translate-coordinates"
  (let ((a 1) (b 2) (c 3) (d 4) (n 0))
    (list (multiple-value-list (translate-coordinates (incf n 10) 20 a b c d)) a b c d n)))
(probe "geometry.translate-positions"
  (let ((a 1/2) (b 2) (c 3) (d 4) (n 0))
    (list (multiple-value-list (translate-positions (incf n) 1/4 a b c d)) a b c d n)))
(take-results)
