(take-results)

(defun signals-p (function)
  (handler-case (progn (funcall function) nil)
    (error () t)))

(defun drawn-edges (function)
  (call-with-parity-stream
   #'(lambda (stream)
       (multiple-value-list
        (bounding-rectangle* (with-new-output-record (stream) (funcall function stream)))))))

(defun coordinates (count)
  (let ((coordinates '()))
    (dotimes (i (* 2 count) (nreverse coordinates)) (push (+ 10 (* 7 i)) coordinates))))

(defvar *curve* '(10 10 20 60 60 60 70 10))

(probe "shape.bezier.accepted-points"
  (mapcar #'(lambda (count)
              (not (signals-p
                    #'(lambda ()
                        (drawn-edges #'(lambda (stream)
                                         (draw-bezier-curve* stream (coordinates count))))))))
          '(0 1 2 3 4 5 6 7 8 10)))
(probe "shape.bezier.points"
  (equal (drawn-edges #'(lambda (stream) (draw-bezier-curve* stream *curve*)))
         (drawn-edges #'(lambda (stream)
                          (draw-bezier-curve stream (list (make-point 10 10) (make-point 20 60)
                                                          (make-point 60 60)
                                                          (make-point 70 10)))))))
(probe "shape.bezier.filled"
  (drawn-edges #'(lambda (stream) (draw-bezier-curve* stream *curve* :filled t))))
(probe "shape.bezier.moved"
  (drawn-edges #'(lambda (stream)
                   (draw-bezier-curve* stream *curve* :filled t :transformation
                                       (make-translation-transformation 100 0)))))

(dolist (case '((:triangle 3) (:square 4) (:square-right 4 :handedness :right) (:hexagon 6)
                (:pair 2)))
  (probe (name-of :shape :regular-polygon (first case))
    (drawn-edges #'(lambda (stream)
                     (apply #'draw-regular-polygon* stream 100 100 140 100 (rest case))))))
(probe "shape.regular-polygon.points"
  (drawn-edges #'(lambda (stream)
                   (draw-regular-polygon stream (make-point 100 100) (make-point 140 100) 4))))
(probe "shape.regular-polygon.handedness"
  (signals-p #'(lambda ()
                 (drawn-edges #'(lambda (stream)
                                  (draw-regular-polygon* stream 100 100 140 100 4
                                                         :handedness :up))))))

(defun pixmap-edges (function)
  (drawn-edges #'(lambda (stream)
                   (funcall function stream
                            (with-output-to-pixmap (medium stream :width 30 :height 20)
                              (draw-rectangle* medium 0 0 30 20 :ink +blue+))))))
(probe "shape.pixmap"
  (let ((edges (pixmap-edges #'(lambda (stream pixmap)
                                 (draw-pixmap stream pixmap (make-point 40 50))))))
    (list edges
          (equal edges (pixmap-edges #'(lambda (stream pixmap)
                                         (medium-draw-pixmap* stream pixmap 40 50 boole-1)))))))
(probe "shape.pixmap.not-a-pixmap"
  (signals-p #'(lambda ()
                 (pixmap-edges #'(lambda (stream pixmap)
                                   (declare (ignore pixmap))
                                   (draw-pixmap stream "no" (make-point 40 50)))))))
(take-results)
