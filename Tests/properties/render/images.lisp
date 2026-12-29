(cl:in-package #:clim-properties)

(defun render-numbered-image (width height)
  (let* ((image (mcclim-render::make-image width height))
         (array (climi::pattern-array image)))
    (dotimes (index (array-total-size array) image)
      (setf (row-major-aref array index) (logior #xFF000000 (* 1021 (1+ index)))))))

;;; Opaque rows, including the change from single pixels to a row at width 16

(defproperty render.opaque-rectangle-rows
    ((left (gen-integer-in -5 12)) (width (gen-member 1 15 16 17 32 55))
     (top (gen-integer-in -4 21)) (height (gen-integer-in 1 24))
     (edge (gen-member -1 0 1/2 3/2 3071/2048 3073/2048 2.25 9))
     (right (gen-member 11 23/2 26 42 43 47)))
    (:suite :mcclim.properties.render)
  (let* ((pixels (pattern-array (render-numbered-image 43 19)))
         (expected (alexandria:copy-array pixels))
         (clip (make-rectangle* edge edge right 35/2))
         (dirty (mcclim-render:fill-image pixels +blue+ left top (+ left width) (+ top height) clip))
         (x1 43) (y1 19) (x2 0) (y2 0))
    (dotimes (y 19)
      (dotimes (x 43)
        (when (and (<= left x) (< x (+ left width)) (<= top y) (< y (+ top height))
                   (< edge (+ x 1/2)) (<= (+ x 1/2) right)
                   (< edge (+ y 1/2)) (<= (+ y 1/2) 35/2))
          (setf (aref expected y x) (climi::%rgba-value +blue+)
                x1 (min x1 x) y1 (min y1 y) x2 (1+ x) y2 (1+ y)))))
    (holds (equalp expected pixels))
    (holds (region-equal dirty (if (< x1 x2) (make-rectangle* x1 y1 x2 y2) +nowhere+)))))

(define-regression render.opaque-rectangle-rows.offset
  render.opaque-rectangle-rows 3 16 2 9 3/2 26)
(define-regression render.opaque-rectangle-rows.clipped
  render.opaque-rectangle-rows -2 55 -1 24 3071/2048 47)

(define-planted-defect render.opaque-rows-stop-short
    (:suite :mcclim.properties.render :function mcclim-render:fill-image)
  (lambda (pixels ink x1 y1 x2 y2 clip)
    (when (and (typep ink 'color) (rectanglep clip) (>= (- x2 x1) 16))
      (decf x2))
    (call-original pixels ink x1 y1 x2 y2 clip)))

;;; Filling through the strips exposed by a scroll

(defun render-strip-clip (edge rectangles)
  (let ((clip (region-union (make-rectangle* 2 edge 26 10)
                            (make-rectangle* edge 3 12 18))))
    (loop for (x y width height) in rectangles
          for rect = (make-rectangle* (/ x 8) (/ y 8) (/ (+ x width) 8) (/ (+ y height) 8))
          do (setf clip (region-union clip rect)))
    clip))

(defproperty render.fill-through-strips
    ((edge (gen-member 1 3/2 5/4 3071/2048 1535/1024 3073/2048 1537/1024 2.25))
     (rectangles (list (tuple (gen-integer-in 32 192) (gen-integer-in 32 160)
                              (gen-integer-in 1 64) (gen-integer-in 1 80))
                       :max-length 8))
     (ink (gen-member :opaque :glass :flip))
     (left (gen-integer-in -4 8)) (bottom (gen-integer-in 8 22)))
    (:suite :mcclim.properties.render)
  (let* ((clip (render-strip-clip edge rectangles))
         (design (ecase ink
                   (:opaque +green+)
                   (:glass (compose-in +red+ (make-opacity 1/2)))
                   (:flip (make-flipping-ink +red+ +blue+))))
         (background (pattern-array (render-numbered-image 24 20)))
         (full (alexandria:copy-array background))
         (actual (alexandria:copy-array background)))
    (mcclim-render:fill-image full design left 0 24 bottom +everywhere+)
    (let ((dirty (mcclim-render:fill-image actual design left 0 24 bottom clip)))
      (dotimes (y 20)
        (dotimes (x 24)
          (let* ((px (+ x mcclim-render::+pixel-center+))
                 (py (+ y mcclim-render::+pixel-center+))
                 (inside (region-contains-position-p clip px py))
                 (expected (aref (if inside full background) y x)))
            (holds (= (aref actual y x) expected) "wrong pixel at (~D ~D)" x y)
            (unless (= expected (aref background y x))
              (holds (region-contains-position-p dirty px py)))))))))

(define-regression render.fill-through-strips.overlap
  render.fill-through-strips 3/2 ((90 75 33 37) (122 78 38 40)) :flip -1 21)
(define-regression render.fill-through-strips.near-center
  render.fill-through-strips 3071/2048 nil :glass 0 20)
(define-regression render.fill-through-strips.on-center
  render.fill-through-strips 1535/1024 nil :opaque 0 20)

(define-planted-defect render.strips-painted-twice
    (:suite :mcclim.properties.render :function mcclim-render:fill-image)
  (lambda (pixels ink x1 y1 x2 y2 clip)
    (when (typep clip 'climb:standard-rectangle-set)
      (call-original pixels ink x1 y1 x2 y2 clip))
    (call-original pixels ink x1 y1 x2 y2 clip)))

(defproperty render.strip-fill-allocates-by-strip ()
    (:suite :mcclim.properties.render)
  (let ((pixels (pattern-array (mcclim-render:make-image 128 96)))
        (clip (region-union (make-rectangle* 0 0 128 4) (make-rectangle* 0 4 4 96))))
    (flet ((paint () (mcclim-render:fill-image pixels +red+ 0 0 128 96 clip)))
      (paint)
      (let ((before (sb-ext:get-bytes-consed)))
        (dotimes (index 20) (paint))
        (let ((bytes (- (sb-ext:get-bytes-consed) before)))
          (holds (< bytes (* 20 8192)) "~D bytes for twenty fills through two strips" bytes))))))

(define-regression render.strip-fill-allocates-by-strip.corner render.strip-fill-allocates-by-strip)

(define-planted-defect render.strips-tested-pixel-by-pixel
    (:suite :mcclim.properties.render :function mcclim-render:fill-image)
  (lambda (pixels ink x1 y1 x2 y2 clip)
    (when (typep clip 'climb:standard-rectangle-set)
      (setf clip (make-instance 'climi::standard-region-union :regions (region-set-regions clip))))
    (call-original pixels ink x1 y1 x2 y2 clip)))

;;; A bevel like the side of a scroll bar

(defproperty render.long-edges-allocate-little ()
    (:suite :mcclim.properties.render)
  (let ((bar '(((3.25d0 . 0d0) (4.25d0 . 1d0) (4.25d0 . 399d0) (3.25d0 . 400d0))))
        (pixels 0))
    (flet ((paint ()
             (mcclim-render::map-contour-coverage
              bar mcclim-render::+odd-even+ +identity-transformation+ 0 0 10 400
              (lambda (x y alpha)
                (declare (ignore x y alpha))
                (incf pixels)))))
      (paint)
      (setf pixels 0)
      (let ((before (sb-ext:get-bytes-consed)))
        (dotimes (index 20) (paint))
        (let ((bytes (- (sb-ext:get-bytes-consed) before)))
          (holds (> pixels (* 20 790)))
          (holds (< bytes (* 20 24000)) "~D bytes for twenty narrow bevels" bytes))))))

(define-regression render.long-edges-allocate-little.bevel render.long-edges-allocate-little)

(define-planted-defect render.coverage-collects-pixels
    (:suite :mcclim.properties.render :function mcclim-render::map-contour-coverage)
  (lambda (contours mask transformation x1 y1 x2 y2 function)
    (let ((pixels nil))
      (multiple-value-prog1
          (call-original contours mask transformation x1 y1 x2 y2
                         (lambda (x y alpha) (push (list x y alpha) pixels)))
        (dolist (pixel (nreverse pixels)) (apply function pixel))))))

;;; Copies within one image

(defproperty render.copy-within-an-image
    ((function (gen-member 'mcclim-render::copy-image 'mcclim-render::blend-image))
     (from-x (gen-integer-in 0 6)) (from-y (gen-integer-in 0 6))
     (to-x (gen-integer-in 0 6)) (to-y (gen-integer-in 0 6))
     (width (gen-integer-in 1 6)) (height (gen-integer-in 1 6)))
    (:suite :mcclim.properties.render)
  (let ((image (render-numbered-image 13 13))
        (source (climi::pattern-array (render-numbered-image 13 13)))
        (expected (climi::pattern-array (render-numbered-image 13 13))))
    (dotimes (y height)
      (dotimes (x width)
        (setf (aref expected (+ to-y y) (+ to-x x)) (aref source (+ from-y y) (+ from-x x)))))
    (funcall function image from-x from-y width height image to-x to-y)
    (holds (equalp expected (climi::pattern-array image)))))

(define-regression render.copy-within-an-image.right-and-down
  render.copy-within-an-image mcclim-render::copy-image 0 0 2 1 5 4)

(define-regression render.copy-within-an-image.blended
  render.copy-within-an-image mcclim-render::blend-image 0 0 0 1 3 3)

(define-regression render.copy-within-an-image.blended-down
  render.copy-within-an-image mcclim-render::blend-image 0 3 0 4 1 2)

(define-planted-defect render.overlapping-copies-run-forward
    (:suite :mcclim.properties.render :function mcclim-render::copy-image)
  (lambda (source from-x from-y width height target to-x to-y)
    (dotimes (y height)
      (dotimes (x width)
        (setf (aref (climi::pattern-array target) (+ to-y y) (+ to-x x))
              (aref (climi::pattern-array source) (+ from-y y) (+ from-x x)))))))
