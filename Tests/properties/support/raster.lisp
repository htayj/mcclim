(cl:in-package #:clim-properties)

(defmacro with-raster-image ((stream &key (width '+canvas-size+) (height '+canvas-size+))
                             &body body)
  "Run BODY with STREAM drawing on a white raster image and return the image."
  `(values (with-output-to-drawing-stream (,stream :raster :pattern
                                                   :width ,width :height ,height)
             ,@body)))

(defun render-scene (scene &key (width +canvas-size+) (height +canvas-size+))
  (with-raster-image (stream :width width :height height)
    (draw-scene stream scene)))

(defun image-width (image)
  (pattern-width image))

(defun image-height (image)
  (pattern-height image))

(defun pixel (image x y)
  "The pixel in column X, row Y as an #xAARRGGBB integer."
  (aref (climi::pattern-array image) y x))

(defun ink-pixel (ink)
  "The pixel an opaque color leaves on an image."
  (multiple-value-bind (red green blue) (color-rgb ink)
    (flet ((octet (value) (round (* 255 value))))
      (logior #xFF000000 (ash (octet red) 16) (ash (octet green) 8) (octet blue)))))

(defun pixel-distance (a b)
  "The largest difference between the channels of two pixels."
  (loop for position from 0 below 32 by 8
        maximize (abs (- (ldb (byte 8 position) a) (ldb (byte 8 position) b)))))

(defun image-diff-count (a b &key (tolerance 0))
  "The number of pixels with a channel that differs by more than TOLERANCE."
  (assert (and (= (image-width a) (image-width b)) (= (image-height a) (image-height b)))
          () "The images differ in size.")
  (loop for y below (image-height a)
        sum (loop for x below (image-width a)
                  count (> (pixel-distance (pixel a x y) (pixel b x y)) tolerance))))

(defun images-equal (a b)
  (and (= (image-width a) (image-width b))
       (= (image-height a) (image-height b))
       (zerop (image-diff-count a b))))
