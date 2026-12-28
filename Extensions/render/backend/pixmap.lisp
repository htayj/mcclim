(in-package #:mcclim-render)

(defclass image-pixmap-mixin (image-mirror-mixin) ())

(defmethod pixmap-width ((pixmap image-pixmap-mixin))
  (pattern-width (image-mirror-image pixmap)))

(defmethod pixmap-height ((pixmap image-pixmap-mixin))
  (pattern-height (image-mirror-image pixmap)))

(defmethod pixmap-depth ((pixmap image-pixmap-mixin))
  (declare (ignore pixmap))
  32)

(defmethod allocate-pixmap ((medium render-medium-mixin) width height)
  (let ((pixmap (make-instance 'image-pixmap-mixin)))
    (%create-mirror-image pixmap width height)
    pixmap))

(defmethod deallocate-pixmap ((pixmap image-pixmap-mixin))
  (setf (image-mirror-image pixmap) nil))

(defmethod climi::copy-functions-supported-p ((medium render-medium-mixin))
  t)

(defun %combine-pixels (function from-array from-x from-y width height to-array to-x to-y)
  "Applies FUNCTION to the color of the pixels. Their opacity does not change."
  (let ((source (make-array (list height width))))
    (dotimes (y height)
      (dotimes (x width)
        (setf (aref source y x) (aref from-array (+ from-y y) (+ from-x x)))))
    (dotimes (y height)
      (dotimes (x width)
        (symbol-macrolet ((pixel (aref to-array (+ to-y y) (+ to-x x))))
          (setf (ldb (byte 24 0) pixel)
                (ldb (byte 24 0) (boole function (aref source y x) pixel))))))))

(defun %combine-images (target source x y width height to-x to-y)
  (if (eql climi::*copy-function* boole-1)
      (%medium-draw-image target source x y width height to-x to-y)
      (let ((x (climi::round-coordinate x)) (y (climi::round-coordinate y))
            (width (climi::round-coordinate width)) (height (climi::round-coordinate height))
            (to-x (climi::round-coordinate to-x)) (to-y (climi::round-coordinate to-y)))
        (with-image-locked (target)
          (let ((from-array (pattern-array (image-mirror-image source)))
                (to-array (pattern-array (image-mirror-image target))))
            (when (%check-coords from-array to-array x y to-x to-y width height)
              (%combine-pixels climi::*copy-function* from-array x y width height
                               to-array to-x to-y)
              (note-image-change target to-x to-y (+ to-x width) (+ to-y height))))))))

(defun %medium-sheet-transformation (medium)
  "The transformation of the sheet of MEDIUM. The medium of a pixmap has no sheet."
  (if-let ((sheet (medium-sheet medium)))
    (sheet-transformation sheet)
    +identity-transformation+))

(defmethod medium-copy-area ((from-drawable render-medium-mixin) from-x from-y
                             width height
                             (to-drawable render-medium-mixin) to-x to-y)
  (medium-finish-output from-drawable)
  (multiple-value-bind (w h)
      (multiple-value-call #'transform-distance
        (%medium-sheet-transformation to-drawable)
        (untransform-distance (medium-transformation from-drawable)
                              width height))
    (with-bounding-rectangle* (min-x min-y max-x max-y)
        (region-intersection
         (medium-device-region to-drawable)
         (transform-region (medium-native-transformation to-drawable)
                           (make-rectangle* to-x to-y (+ to-x w) (+ to-y h))))
      (multiple-value-bind (x1 y1)
          (transform-position (medium-native-transformation to-drawable)
                              to-x to-y)
        (multiple-value-bind (x2 y2)
            (transform-position
             (medium-native-transformation from-drawable)
             from-x from-y)
          (%combine-images (medium-drawable to-drawable)
                           (medium-drawable from-drawable)
                           (+ x2 (- min-x x1))
                           (+ y2 (- min-y y1))
                           (- max-x min-x) (- max-y min-y)
                           min-x min-y))))))

(defmethod medium-copy-area ((from-drawable render-medium-mixin) from-x from-y
                             width height
                             (to-drawable image-pixmap-mixin) to-x to-y)
  (multiple-value-bind (w h)
      (untransform-distance (medium-transformation from-drawable)
                            width height)
    (with-bounding-rectangle* (min-x min-y max-x max-y)
        (region-intersection
         (make-rectangle* 0 0
                          (pixmap-width to-drawable)
                          (pixmap-height to-drawable))
         (make-rectangle* to-x to-y (+ to-x w) (+ to-y h)))
      (multiple-value-bind (x2 y2)
          (transform-position
           (medium-native-transformation from-drawable)
           from-x from-y)
        (%combine-images to-drawable
                         (medium-drawable from-drawable)
                         (+ x2 (- min-x to-x))
                         (+ y2 (- min-y to-y))
                         (- max-x min-x) (- max-y min-y)
                         min-x min-y)))))

(defmethod medium-copy-area ((from-drawable image-pixmap-mixin) from-x from-y
                             width height
                             (to-drawable render-medium-mixin) to-x to-y)
  (when (medium-drawable to-drawable)
    (let ((to-native (medium-native-transformation to-drawable))
          (to-transformation (%medium-sheet-transformation to-drawable)))
      (multiple-value-bind (w h)
          (transform-distance to-transformation width height)
        (with-bounding-rectangle* (min-x min-y max-x max-y)
            (region-intersection
             (climi::medium-device-region to-drawable)
             (transform-region to-native
                               (make-rectangle* to-x to-y (+ to-x w) (+ to-y h))))
          (multiple-value-bind (x1 y1)
              (transform-position to-native to-x to-y)
            (%combine-images (medium-drawable to-drawable)
                             from-drawable
                             (+ from-x (- min-x x1))
                             (+ from-y (- min-y y1))
                             (- max-x min-x) (- max-y min-y)
                             min-x min-y)))))))

(defmethod medium-copy-area ((from-drawable image-pixmap-mixin) from-x from-y
                             width height
                             (to-drawable image-pixmap-mixin) to-x to-y)
  (%combine-images to-drawable from-drawable
                   from-x from-y width height to-x to-y))
