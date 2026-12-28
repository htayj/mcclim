(cl:in-package #:clim-properties)

;;; Fonts that a program names by their file

(defun standard-font-file (family face)
  (let ((source (cdr (assoc (list family face) mcclim-truetype::*families/faces*
                            :test #'equal))))
    (assert source)
    source))

(defun text-geometry (stream text style)
  "How large TEXT is in STYLE, where its ink is, and the edges of its output record."
  (list (multiple-value-list (text-size stream text :text-style style))
        (multiple-value-list
         (climb:text-bounding-rectangle* (sheet-medium stream) text :text-style style))
        (multiple-value-list
         (bounding-rectangle* (with-output-to-output-record (stream)
                                (draw-text* stream text 10 20 :text-style style))))
        (multiple-value-list
         (bounding-rectangle* (with-output-to-output-record (stream)
                                (with-text-style (stream style)
                                  (write-string text stream)))))))

(defproperty drawing.device-font.file-of-a-standard-font
    ((family (gen-member :fix :serif :sans-serif)) (face (gen-member :roman :bold))
     (size (gen-integer-in 6 40)) (text (gen-member "a" "Iq" "two words")))
    (:suite :mcclim.properties.drawing)
  "The file of a standard font gives what the text style with that font gives."
  (with-raster-image (stream :width 64 :height 64)
    (let ((device (make-device-font-text-style
                   (port stream) (list (standard-font-file family face) :size size))))
      (holds (equalp (text-geometry stream text (make-text-style family face size))
                     (text-geometry stream text device))))))

(defproperty drawing.device-font.merged-with-a-style
    ((family (gen-member nil :fix)) (face (gen-member nil :bold)) (size (gen-member nil 20)))
    (:suite :mcclim.properties.drawing :cost :light)
  "A device font takes nothing from the style that it is merged with, and gives nothing."
  (with-raster-image (stream :width 16 :height 16)
    (let ((device (make-device-font-text-style (port stream)
                                               (list (standard-font-file :serif :roman)
                                                     :size 12)))
          (style (make-text-style family face size)))
      (holds (eq device (merge-text-styles device style))))))

(define-regression drawing.device-font.file-of-a-standard-font.pin
    drawing.device-font.file-of-a-standard-font
  :serif :bold 20 "two words")

(define-regression drawing.device-font.merged-with-a-style.pin
    drawing.device-font.merged-with-a-style
  :fix :bold 20)

(define-planted-defect drawing.device-font-forgets-its-size
    (:suite :mcclim.properties.drawing
     :method (make-device-font-text-style (mcclim-truetype:ttf-port-mixin t)))
  (lambda (port font)
    (call-original port (list (first font)))))
