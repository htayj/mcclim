(take-results)

(defvar *transformations*
  (list (cons :identity +identity-transformation+)
        (cons :translate (make-translation-transformation 10 -5))
        (cons :scale (make-scaling-transformation 2 3))
        (cons :quarter (make-rotation-transformation* (/ pi 2) 0 0))
        (cons :rotate (make-rotation-transformation* 1/2 3 4))
        (cons :reflect (make-reflection-transformation* 0 0 0 1))
        (cons :general (make-transformation 1 2 3 4 5 6))
        (cons :singular (make-transformation 1 2 2 4 0 0))))

(dolist (entry *transformations*)
  (let ((transformation (cdr entry)))
    (flet ((name (operation) (name-of "transformation" operation (car entry))))
      (probe (name "position") (transform-position transformation 7 11))
      (probe (name "distance") (transform-distance transformation 7 11))
      (probe (name "inverse-position") (untransform-position transformation 7 11))
      (probe (name "rectangle") (transform-rectangle* transformation 1 2 3 5))
      (probe (name "predicates")
        (list :identity (truth (identity-transformation-p transformation))
              :translation (truth (translation-transformation-p transformation))
              :invertible (truth (invertible-transformation-p transformation))
              :reflection (truth (reflection-transformation-p transformation))
              :rigid (truth (rigid-transformation-p transformation))
              :even-scaling (truth (even-scaling-transformation-p transformation))
              :scaling (truth (scaling-transformation-p transformation))
              :rectilinear (truth (rectilinear-transformation-p transformation)))))))

(dolist (pair '((:translate :scale) (:scale :translate) (:quarter :translate)
                (:general :scale) (:reflect :rotate)))
  (probe (name-of "transformation.compose" (first pair) (second pair))
    (transform-position (compose-transformations
                         (cdr (assoc (first pair) *transformations*))
                         (cdr (assoc (second pair) *transformations*)))
                        7 11)))

(let ((translate (cdr (assoc :translate *transformations*)))
      (scale (cdr (assoc :scale *transformations*))))
  (probe "transformation.compose-translation-with"
    (transform-position (compose-translation-with-transformation scale 10 20) 7 11))
  (probe "transformation.compose-with-translation"
    (transform-position (compose-transformation-with-translation scale 10 20) 7 11))
  (probe "transformation.compose-scaling-with"
    (transform-position (compose-scaling-with-transformation translate 2 3) 7 11))
  (probe "transformation.compose-with-scaling"
    (transform-position (compose-transformation-with-scaling translate 2 3) 7 11))
  (probe "transformation.invert-twice"
    (truth (transformation-equal translate
                                 (invert-transformation (invert-transformation translate)))))
  (probe "transformation.compose-inverse"
    (truth (identity-transformation-p
            (compose-transformations translate (invert-transformation translate)))))
  (probe "transformation.region.rectangle"
    (bounding-rectangle* (transform-region scale (make-rectangle* 1 2 3 4))))
  (probe "transformation.region.rectangle-stays-rectangle"
    (truth (rectanglep (transform-region scale (make-rectangle* 1 2 3 4)))))
  (probe "transformation.region.nowhere"
    (eq +nowhere+ (transform-region scale +nowhere+)))
  (probe "transformation.region.ellipse"
    (bounding-rectangle* (transform-region scale (make-ellipse* 5 5 2 0 0 2)))))

(probe "transformation.three-points"
  (transform-position (make-3-point-transformation* 0 0 1 0 0 1 5 5 7 5 5 8) 2 2))
(probe "transformation.three-points.collinear"
  (transform-position (make-3-point-transformation* 0 0 1 1 2 2 5 5 7 5 5 8) 2 2))

(take-results)
