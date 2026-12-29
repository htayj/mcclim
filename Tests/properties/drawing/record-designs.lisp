(cl:in-package #:clim-properties)

;;; MAKE-DESIGN-FROM-OUTPUT-RECORD: a design that replays the record. To transform it is to
;;; establish the transformation before the output is recorded (CLIM II, 16.4).

(defun drawing-recorded-scene (scene offset)
  "A record of SCENE, drawn OFFSET to the right and below."
  (let ((record nil))
    (with-raster-image (stream)
      (setf record (with-output-to-output-record (stream)
                     (with-translation (stream offset offset)
                       (draw-scene stream scene)))))
    record))

(defproperty drawing.design.of-an-output-record
    ((scene (gen-scene :max-operations 5)) (offset (gen-member 0 5 200))
     (transformation (gen-drawing-rectilinear-transformation))
     (way (gen-member :record :option :design :both)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  "WAY says how the transformation reaches the design, or the record itself."
  (classify way)
  (let* ((record (drawing-recorded-scene scene offset))
         (back (make-translation-transformation (- offset) (- offset)))
         (transformation (realize transformation))
         (whole (compose-transformations transformation back))
         (expected (with-raster-image (stream)
                     (with-drawing-options (stream :transformation transformation)
                       (draw-scene stream scene))))
         (image (ecase way
                  (:record (drawing-design-image record :transformation whole))
                  (:option (drawing-design-image (make-design-from-output-record record)
                                                 :transformation whole))
                  (:design (drawing-design-image
                            (transform-region whole (make-design-from-output-record record))))
                  (:both (drawing-design-image
                          (transform-region back (make-design-from-output-record record))
                          :transformation transformation)))))
    (holds (<= (image-diff-count expected image :tolerance 64)
               (* 8 (length (second scene)))))))

(defproperty drawing.design.of-an-output-record-is-an-ink
    ((first (gen-canvas-rectangle)) (second (gen-canvas-rectangle))
     (color (gen-ink)) (other (gen-ink))
     (dx (gen-integer-in -16 16)) (dy (gen-integer-in -16 16)) (opacity (gen-member 1 1/2)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  "Each shape at its place, the later in front, and nothing where the record has no output."
  (flet ((draw (stream &rest options)
           (loop for (nil x y width height) in (list first second)
                 for ink in (list color other)
                 do (apply #'draw-rectangle* stream x y (+ x width) (+ y height)
                           :ink (realize ink) options))))
    (let* ((record nil)
           (expected (with-raster-image (stream)
                       (setf record (with-output-to-output-record (stream) (draw stream)))
                       (with-translation (stream dx dy) (draw stream))))
           (design (make-design-from-output-record record))
           (moved (transform-region (make-translation-transformation dx dy) design))
           (image (with-raster-image (stream)
                    (draw-rectangle* stream 0 0 +canvas-size+ +canvas-size+
                                     :ink (compose-in moved (make-opacity opacity))))))
      (holds (region-equal (bounding-rectangle record) (bounding-rectangle design)))
      (do-drawing-pixels (x y image)
        (let ((pixel (pixel expected x y)))
          (holds (<= (pixel-distance
                      (loop for position from 0 below 32 by 8
                            for level = (ldb (byte 8 position) pixel)
                            sum (ash (round (- 255 (* opacity (- 255 level)))) position))
                      (pixel image x y))
                     2)
                 "at pixel (~D ~D)" x y))))))
