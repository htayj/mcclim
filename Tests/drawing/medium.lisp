(in-package #:clim-tests)

(def-suite* :mcclim.drawing
  :in :mcclim)

(test medium.port-and-style
  (let* ((port (make-instance 'basic-port))
         (sheet (make-instance 'graft :port port))
         (medium (make-medium port sheet))
         (original (make-text-style :serif :roman 12)))
    (is (eq port (port medium)))
    (is (eq sheet (medium-sheet medium)))
    (is (eq sheet (graft medium)))
    (is-false (graft (make-medium port nil)))
    (is (eq original (text-style-mapping port original)))
    (setf (medium-text-style medium) original)
    (with-text-style (medium '(nil :bold 15))
      (is (equal '(:serif :bold 15)
                 (multiple-value-list (text-style-components (medium-text-style medium))))))
    (is (eq original (medium-text-style medium)))))

(test medium.device-font-readers
  (let* ((port (make-instance 'basic-port))
         (style (make-device-font-text-style port "Courier")))
    (is (device-font-text-style-p style))
    (is (eq style (text-style-mapping port style)))
    (multiple-value-bind (family face size) (text-style-components style)
      (is (eql size (text-style-size style)))
      (is (eql family (text-style-family style)))
      (is (eql face (text-style-face style))))))

(test medium.native-region
  "Without a sheet it is the clipping region, moved like the drawing."
  (let ((medium (make-instance 'basic-medium)))
    (is (region-equal +everywhere+ (climb:medium-native-region medium)))
    (with-translation (medium 10 20)
      (with-scaling (medium 2 3)
        (setf (medium-clipping-region medium) (make-rectangle* 1 1 5 4))
        (is (region-equal (make-rectangle* 12 23 20 32) (climb:medium-native-region medium)))))
    (is (region-equal +everywhere+ (climb:medium-native-region medium))))
  (let* ((port (make-instance 'basic-port))
         (graft (make-instance 'graft :port port :region (make-rectangle* 0 0 100 50)))
         (medium (make-medium port graft)))
    (is (region-equal (climb:sheet-native-region graft)
                      (climb:medium-native-region medium)))))

(defclass polygon-only-medium (basic-medium)
  ((polygons :initform nil :accessor drawn-polygons)
   (clip :accessor last-polygon-clip)))

(defmethod medium-draw-polygon* ((medium polygon-only-medium) coordinates closed filled)
  (setf (last-polygon-clip medium) (medium-clipping-region medium))
  (push (list (coerce coordinates 'list) closed filled (medium-ink medium))
        (drawn-polygons medium)))

(test medium.polygon-fallbacks
  (let ((medium (make-instance 'polygon-only-medium :background +green+ :ink +red+)))
    (with-translation (medium 2 3)
      (medium-draw-line* medium 1 5 7 9)
      (medium-draw-rectangle* medium 1 5 7 9 nil)
      (medium-clear-area medium 1 5 7 9))
    (is (equal (list (list '(3 8 9 8 9 12 3 12) t t +green+)
                     (list '(3 8 9 8 9 12 3 12) t nil +red+)
                     (list '(3 8 9 12) nil nil +red+))
               (drawn-polygons medium)))
    (is (eq +red+ (medium-ink medium)))
    (is (identity-transformation-p (medium-transformation medium)))))

(test medium.round-fallbacks
  (let ((medium (make-instance 'polygon-only-medium)))
    (flet ((radius ()
             (destructuring-bind (coordinates closed filled ink) (pop (drawn-polygons medium))
               (declare (ignore closed ink))
               (is-true filled)
               (loop for (x y) on coordinates by #'cddr
                     maximize (sqrt (+ (expt (- x 3) 2) (expt (- y 7) 2)))))))
      (medium-draw-ellipse* medium 3 7 5 0 0 5 0 (* 2 pi) t)
      (is (< (abs (- 5 (radius))) 1d-6))
      (draw-point* medium 3 7 :line-thickness 2)
      (let ((small (radius)))
        (is (plusp small))
        (draw-point* medium 3 7 :line-thickness 4)
        (is (< (abs (- (* 2 small) (radius))) 1d-6))))))

(test medium.draw-transformed-design
  (let* ((medium (make-instance 'polygon-only-medium))
         (rectangle (make-rectangle* 0 0 2 1))
         (moved (make-instance 'transformed-design
                               :design rectangle :transformation (make-translation-transformation 3 1))))
    (draw-design medium moved :transformation (make-scaling-transformation 2 3)
                              :clipping-region (make-rectangle* 3 1 4 2)
                              :filled nil :ink +blue+)
    (is (equal (list (list '(6 3 10 3 10 6 6 6) t nil +blue+)) (drawn-polygons medium)))
    (is (region-equal (make-rectangle* 6 3 8 6) (last-polygon-clip medium)))
    (is (eq +everywhere+ (medium-clipping-region medium)))
    (is (identity-transformation-p (medium-transformation medium)))))

(test medium.draw-flipping-ink
  (let* ((sheet (make-instance 'basic-sheet :region (make-rectangle* 0 0 8 5)))
         (medium (make-instance 'polygon-only-medium :sheet sheet :ink +red+)))
    (draw-design medium +flipping-ink+)
    (is (equal (list (list '(0 0 8 0 8 5 0 5) t t +flipping-ink+))
               (drawn-polygons medium)))
    (is (eq +red+ (medium-ink medium)))))

(test make-text-style.cache
  "Test caching behavior of `make-text-style'."

  (let ((climi::*portable-text-styles* (climi::make-shared-table #'eql #'identity)))
    (let ((styles '()))
      (flet ((test-style (family face size
                          &optional (family2 family) (face2 face) (size2 size))
               (let ((first  (make-text-style family  face  size))
                     (second (make-text-style family2 face2 size2)))
                 (push first styles)
                 (is (eq first second)))))
        (test-style nil nil nil)
        (test-style :serif :italic :normal)
        (test-style :serif :roman 10
                    :serif :roman 10.0)
        (test-style :serif '(:bold :italic) 10
                    :serif '(:italic :bold)))
      (loop for (style1 . rest) on styles
            do (loop for style2 in rest
                     do (is (not (eq style1 style2))))))))
