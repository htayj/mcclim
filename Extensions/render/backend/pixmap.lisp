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

(defun copied-pixels (from-image x y width height to-image to-x to-y clip)
  "The first column and row of TO-IMAGE that a copy changes, and those after the last. Pixels
that one of the images lacks are left out. CLIP is a region of TO-IMAGE or NIL."
  (let ((dx (- to-x x)) (dy (- to-y y)))
    (multiple-value-bind (left top right bottom)
        (cond ((null clip)
               (values 0 0 (pattern-width to-image) (pattern-height to-image)))
              ((rectanglep clip)
               (multiple-value-call #'rectangle-pixels (bounding-rectangle* clip)))
              (t
               (with-bounding-rectangle* (x1 y1 x2 y2) clip
                 (values (floor x1) (floor y1) (ceiling x2) (ceiling y2)))))
      (values (max left to-x dx 0)
              (max top to-y dy 0)
              (min right (+ to-x width) (+ dx (pattern-width from-image))
                   (pattern-width to-image))
              (min bottom (+ to-y height) (+ dy (pattern-height from-image))
                   (pattern-height to-image))))))

(defun %combine-pixels (function from-array from-x from-y width height to-array to-x to-y clip)
  "Applies FUNCTION to the color of the pixels inside of CLIP, a region or NIL. Their opacity
does not change, unless FUNCTION is BOOLE-1, which copies it too."
  (declare (type argb-pixel-array from-array to-array)
           (type image-index from-x from-y width height to-x to-y))
  (let ((source (make-argb-pixel-array width height))
        (strips (fill-strips clip)))
    (%copy-image from-array source from-x from-y 0 0 width height)
    (flet ((combine (left top right bottom clip)
             (declare (type image-index left top right bottom))
             (do-regions* ((y x left top right bottom))
               (when (or (null clip)
                         (region-contains-position-p clip (+ x +pixel-center+)
                                                     (+ y +pixel-center+)))
                 (let ((new (aref source (- y to-y) (- x to-x))))
                   (if (eql function boole-1)
                       (setf (aref to-array y x) new)
                       (setf (ldb (byte 24 0) (aref to-array y x))
                             (ldb (byte 24 0) (boole function new (aref to-array y x))))))))))
      (let ((right (+ to-x width)) (bottom (+ to-y height)))
        (cond (strips
               (dolist (strip strips)
                 (multiple-value-call #'combine
                   (clip-to-rectangle to-x to-y right bottom strip) nil)))
              (t (combine to-x to-y right bottom clip)))))))

(defun %combine-images (target source x y width height to-x to-y &optional clip)
  "Copy pixels of SOURCE to TARGET, inside of the device region CLIP."
  (let* ((function climi::*copy-function*)
         (x (climi::round-coordinate x)) (y (climi::round-coordinate y))
         (width (climi::round-coordinate width)) (height (climi::round-coordinate height))
         (to-x (climi::round-coordinate to-x)) (to-y (climi::round-coordinate to-y))
         (clip (unless (typep clip 'climi::everywhere-region) clip))
         (shape (unless (or (null clip) (rectanglep clip)) clip)))
    (with-image-locked (target)
      (let ((from-image (image-mirror-image source))
            (to-image (image-mirror-image target)))
        (multiple-value-bind (x1 y1 x2 y2)
            (copied-pixels from-image x y width height to-image to-x to-y clip)
          (when (and (< x1 x2) (< y1 y2))
            (let ((from-x (+ x (- x1 to-x))) (from-y (+ y (- y1 to-y)))
                  (width (- x2 x1)) (height (- y2 y1)))
              (if (and (eql function boole-1) (null shape))
                  (copy-image from-image from-x from-y width height to-image x1 y1)
                  (%combine-pixels function (pattern-array from-image) from-x from-y width height
                                   (pattern-array to-image) x1 y1 shape)))
            (note-image-change target x1 y1 x2 y2)))))))

(defun %medium-sheet-transformation (medium)
  "The transformation of the sheet of MEDIUM. The medium of a pixmap has no sheet."
  (if-let ((sheet (medium-sheet medium)))
    (sheet-transformation sheet)
    +identity-transformation+))

(defmethod medium-copy-area ((from-drawable render-medium-mixin) from-x from-y
                             width height
                             (to-drawable render-medium-mixin) to-x to-y)
  (multiple-value-bind (w h)
      (multiple-value-call #'transform-distance
        (%medium-sheet-transformation to-drawable)
        (untransform-distance (medium-transformation from-drawable)
                              width height))
    (with-bounding-rectangle* (min-x min-y max-x max-y)
        (transform-region (medium-native-transformation to-drawable)
                          (make-rectangle* to-x to-y (+ to-x w) (+ to-y h)))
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
                           min-x min-y
                           (medium-device-region to-drawable)))))))

(defmethod medium-copy-area ((from-drawable render-medium-mixin) from-x from-y
                             width height
                             (to-drawable image-pixmap-mixin) to-x to-y)
  (multiple-value-bind (w h)
      (untransform-distance (medium-transformation from-drawable)
                            width height)
    (with-bounding-rectangle* (min-x min-y max-x max-y)
        (make-rectangle* to-x to-y (+ to-x w) (+ to-y h))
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
            (transform-region to-native
                              (make-rectangle* to-x to-y (+ to-x w) (+ to-y h)))
          (multiple-value-bind (x1 y1)
              (transform-position to-native to-x to-y)
            (%combine-images (medium-drawable to-drawable)
                             from-drawable
                             (+ from-x (- min-x x1))
                             (+ from-y (- min-y y1))
                             (- max-x min-x) (- max-y min-y)
                             min-x min-y
                             (medium-device-region to-drawable))))))))

(defmethod medium-copy-area ((from-drawable image-pixmap-mixin) from-x from-y
                             width height
                             (to-drawable image-pixmap-mixin) to-x to-y)
  (%combine-images to-drawable from-drawable
                   from-x from-y width height to-x to-y))
