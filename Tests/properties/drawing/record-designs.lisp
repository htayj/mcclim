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

;;; A record keeps whether its text has a target. Text without one is level wherever the record is
;;; replayed, and a target turns with the record.

(defun drawing-placed-text (string size target)
  "A function that draws STRING on a stream, toward TARGET from its place if there is one."
  (lambda (stream)
    (apply #'draw-text* stream string 30 34
           :text-style (make-text-style :serif :roman size)
           (and target (list :toward-x (+ 30 (first target)) :toward-y (+ 34 (second target)))))))

(defun drawing-recorded-text (stream draw recorded)
  "The record of the text that DRAW draws in the coordinates RECORDED, whatever those of STREAM are."
  (let ((record (with-output-to-output-record (stream)
                  (climi::with-identity-transformation (stream)
                    (with-drawing-options (stream :transformation recorded)
                      (funcall draw stream))))))
    (first (drawing-record-leaves record))))

(defun drawing-record-leaves (record)
  (let ((leaves '()))
    (labels ((visit (record)
               (if (displayed-output-record-p record)
                   (push record leaves)
                   (map-over-output-records #'visit record))))
      (visit record))
    leaves))

(defun drawing-turn (name)
  (ecase name
    (:none +identity-transformation+)
    (:quarter (make-transformation 0 -1 1 0 64 0))
    (:mirrored (make-transformation 0 1 1 0 0 0))
    (:left-to-right (make-transformation -1 0 0 1 64 0))
    (:upside-down (make-transformation -1 0 0 -1 64 64))
    (:turned (make-rotation-transformation* 1/2 32 32))))

(defun gen-drawing-turn ()
  (gen-member :none :quarter :mirrored :left-to-right :upside-down :turned))

(defproperty drawing.record.text-is-drawn-as-if-recorded-there
    ((string (gen-member "#" "Wj" "]q>b")) (size (gen-member 14 20))
     (target (gen-member nil '(1 0) '(0 1) '(3 1) '(-2 -1)))
     (recorded (gen-drawing-turn)) (turn (gen-drawing-turn)))
    (:suite :mcclim.properties.drawing)
  (classify (if target :target :level))
  (let ((draw (drawing-placed-text string size target))
        (recorded (drawing-turn recorded))
        (turn (drawing-turn turn)))
    (flet ((image (function)
             (with-raster-image (stream)
               (with-drawing-options (stream :transformation turn)
                 (funcall function stream)))))
      ;; The rounding errors of a rotation can move the edge of a letter by one step.
      (holds (<= (image-diff-count
                  (image (lambda (stream)
                           (with-drawing-options (stream :transformation recorded)
                             (funcall draw stream))))
                  (image (lambda (stream)
                           (replay-output-record (drawing-recorded-text stream draw recorded)
                                                 stream)))
                  :tolerance 64)
                 2)))))

(defproperty drawing.record.turned-text-stays-in-its-record
    ((string (gen-member "#" "Wj" "]q>b")) (size (gen-member 14 20))
     (target (gen-member nil '(1 0) '(0 1) '(3 1) '(-2 -1))) (recorded (gen-drawing-turn)))
    (:suite :mcclim.properties.drawing)
  (let* ((draw (drawing-placed-text string size target)) (record nil)
         (image (with-raster-image (stream)
                  (setf record (drawing-recorded-text stream draw (drawing-turn recorded)))
                  (replay-output-record record stream))))
    (with-bounding-rectangle* (left top right bottom) record
      (do-drawing-pixels (x y image)
        (unless (= *drawing-background* (pixel image x y))
          (holds (and (<= (- left 2) x (+ right 1)) (<= (- top 2) y (+ bottom 1)))
                 "at pixel (~D ~D)" x y))))))

(defproperty drawing.record.text-with-another-target-is-another-text
    ((target (gen-member nil '(1 0) '(0 1) '(3 1)))
     (other (gen-member nil '(1 0) '(0 1) '(3 1))) (recorded (gen-drawing-turn)))
    (:suite :mcclim.properties.drawing)
  (with-raster-image (stream)
    (flet ((record (target)
             (drawing-recorded-text stream (drawing-placed-text "Wj" 14 target)
                                    (drawing-turn recorded))))
      (holds (eq (equal target other)
                 (and (climi::output-record-equal (record target) (record other)) t)))
      (holds (eq (equal target other)
                 (and (climi::match-output-records
                       (record target)
                       :toward-x (and other (+ 30 (first other)))
                       :toward-y (and other (+ 34 (second other))))
                      t))))))

(defproperty drawing.record.documents-draw-its-text-as-if-recorded-there
    ((target (gen-member nil '(0 1) '(3 1))) (turn (gen-drawing-turn))
     (kind (gen-member :pdf :ps :svg)))
    (:suite :mcclim.properties.drawing :cost :heavy
     :skip-when (or (drawing-program-missing "gs") (drawing-program-missing "rsvg-convert")))
  (classify kind)
  (let ((draw (drawing-placed-text "Wj" 14 target)) (turn (drawing-turn turn)))
    (flet ((image (function)
             (funcall (ecase kind
                        (:pdf #'drawing-pdf-image)
                        (:ps #'drawing-ps-image)
                        (:svg #'drawing-svg-image))
                      (lambda (stream)
                        (with-drawing-options (stream :transformation turn)
                          (funcall function stream))))))
      (let ((direct (image draw)))
        (holds (plusp (image-diff-count direct (with-raster-image (stream) stream)
                                        :tolerance 64)))
        (holds (<= (image-diff-count
                    direct
                    (image (lambda (stream)
                             (replay-output-record
                              (drawing-recorded-text stream draw +identity-transformation+)
                              stream)))
                    :tolerance 64)
                   2))))))
