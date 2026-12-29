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

;;; PostScript takes the widths from a file of metrics and puts the font into the document.

(defun write-font-metrics (file name widths)
  (with-open-file (stream file :direction :output :if-exists :supersede)
    (format stream "StartFontMetrics 2.0~%FontName ~A~%ItalicAngle 0~%~
                    Ascender 700~%Descender -200~%StartCharMetrics ~D~%"
            name (length widths))
    (loop for width in widths
          for character across "AB?"
          for glyph in '("A" "B" "question")
          do (format stream "C ~D ; WX ~D ; N ~A ; B 10 -5 ~D 650 ;~%"
                     (char-code character) width glyph (- width 10)))
    (format stream "EndCharMetrics~%EndFontMetrics~%")))

(defproperty drawing.device-font.postscript
    ((widths (tuple (gen-integer-in 100 900) (gen-integer-in 100 900) (gen-integer-in 100 900)))
     (size (gen-integer-in 6 40)) (text (gen-member "A" "AB" "BBA" "A?")))
    (:suite :mcclim.properties.drawing)
  (uiop:with-temporary-file (:pathname metrics)
    (uiop:with-temporary-file (:pathname font)
      (write-font-metrics metrics "Test-Font" widths)
      (alexandria:write-string-into-file "%the program of the font" font
                                         :if-exists :supersede)
      (let* ((width nil)
             (document
               (with-output-to-string (output)
                 (clim-postscript:with-output-to-postscript-stream (stream output)
                   (let ((style (make-device-font-text-style
                                 (port stream)
                                 (make-instance 'clim-postscript-font:postscript-device-font-name
                                                :name "Test-Font" :size size
                                                :font-file font :metrics-file metrics))))
                     (setf width (text-size stream text :text-style style))
                     (draw-text* stream text 100 100 :text-style style))))))
        (holds (< (abs (- width (* size 1/1000
                                   (loop for character across text
                                         sum (nth (position character "AB?") widths)))))
                  1/100))
        (holds (search (format nil "/Test-Font findfont ~D scalefont" size) document))
        (holds (search "%the program of the font" document))))))

(define-regression drawing.device-font.file-of-a-standard-font.pin
    drawing.device-font.file-of-a-standard-font
  :serif :bold 20 "two words")

(define-regression drawing.device-font.merged-with-a-style.pin
    drawing.device-font.merged-with-a-style
  :fix :bold 20)

(define-regression drawing.device-font.postscript.pin
    drawing.device-font.postscript
  (700 300 500) 12 "AB")

(define-planted-defect drawing.device-font-forgets-its-size
    (:suite :mcclim.properties.drawing
     :method (make-device-font-text-style (mcclim-truetype:ttf-port-mixin t)))
  (lambda (port font)
    (call-original port (list (first font)))))

(define-planted-defect drawing.device-font-stays-out-of-the-document
    (:suite :mcclim.properties.drawing
     :function clim-postscript::write-font-to-postscript-stream)
  (constantly nil))
