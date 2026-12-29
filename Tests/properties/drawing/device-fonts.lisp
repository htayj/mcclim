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

;;; Fonts whose file is gone

(defparameter *gone-font-families* '(:fix :serif :sans-serif))
(defparameter *gone-font-faces* '(:roman :italic (:bold :italic) :bold))

(defun font-file-style (file)
  "The first style that has FILE. Bold italic is in the table in two spellings."
  (car (rassoc file mcclim-truetype:*families/faces* :test #'equal)))

(defun call-without-font-files (gone function)
  "Call FUNCTION with a port and a directory, in which the files of the styles GONE should be."
  (with-raster-image (stream :width 64 :height 64)
    (let* ((port (port stream))
           (directory (uiop:ensure-directory-pathname
                       (format nil "~Agone-~36R" (uiop:temporary-directory)
                               (random (expt 36 10) (make-random-state t)))))
           (mcclim-truetype:*families/faces*
             (loop for entry in mcclim-truetype:*families/faces*
                   for (style . file) = entry
                   collect (if (member (font-file-style file) gone :test #'equal)
                               (cons style (merge-pathnames (file-namestring file) directory))
                               entry))))
      (mcclim-truetype::invalidate-port-font-cache port)
      (unwind-protect (funcall function stream port directory)
        (mcclim-truetype::invalidate-port-font-cache port)
        (uiop:delete-directory-tree directory :validate t :if-does-not-exist :ignore)))))

(defun replacement-style (style gone)
  "The family and face that should come instead of STYLE while the files of GONE are away."
  (destructuring-bind (family face) style
    (flet ((faces-of (families)
             (loop for other in families
                   append (loop for other-face in *gone-font-faces*
                                collect (list other other-face)))))
      (find-if-not (lambda (other) (member other gone :test #'equal))
                   (append (list style) (faces-of (list family))
                           (list (list :sans-serif face)) (faces-of '(:sans-serif))
                           (loop for other in *gone-font-families* collect (list other face))
                           (faces-of *gone-font-families*))))))

(defun font-file-name (font)
  (let ((face (clime:font-face font)))
    (list (clime:font-family-name (clime:font-face-family face)) (clime:font-face-name face))))

(defun indexed-style (index)
  (multiple-value-bind (family face) (floor index 4)
    (list (nth family *gone-font-families*) (nth face *gone-font-faces*))))

(defproperty drawing.gone-font.another-one-and-one-warning
    ((asked (gen-integer-in 0 11)) (others (list (gen-integer-in 0 11) :max-length 11)))
    (:suite :mcclim.properties.drawing :cost :stateful)
  "A style whose font file is gone is drawn with the nearest font that is there."
  (let* ((style (indexed-style asked))
         (gone (remove-duplicates (cons style (mapcar #'indexed-style others)) :test #'equal))
         (expected (replacement-style style gone))
         (warnings '()))
    (unless expected (discard))
    (classify (if (eq (first expected) (first style)) :same-family :other-family))
    (call-without-font-files
     gone
     (lambda (stream port directory)
       (flet ((font (style size)
                (climb:text-style-mapping port (apply #'make-text-style (append style (list size))))))
         (handler-bind ((warning (lambda (condition)
                                   (text-size stream "In the handler")
                                   (push (princ-to-string condition) warnings)
                                   (muffle-warning condition))))
           (dolist (size '(13 17))
             (let ((font (font style size))
                   (wanted (font expected size)))
               (holds (equal (font-file-name font) (font-file-name wanted)))
               (holds (= (mcclim-truetype:font-ascent font) (mcclim-truetype:font-ascent wanted)))
               (draw-text* stream "Hello" 5 20
                           :text-style (apply #'make-text-style (append style (list size)))))))
         (holds (= 1 (length warnings)))
         (let ((file (cdr (assoc style mcclim-truetype:*families/faces* :test #'equal))))
           (holds (search (namestring file) (first warnings)))
           (holds (not (text-style-mapping-exists-p port (append style '(13)))))
           (ensure-directories-exist directory)
           (uiop:copy-file (cl-dejavu:font-pathname (file-namestring file)) file)
           (holds (typep (font style 19) 'mcclim-truetype:cached-truetype-font))
           (holds (text-style-mapping-exists-p port (append style '(19))))))))))

(defproperty drawing.gone-font.named-by-its-file
    ((damaged (gen-boolean)) (size (gen-integer-in 6 40)))
    (:suite :mcclim.properties.drawing :cost :light)
  "A font named by a file that is away or damaged is replaced by one of the default family."
  (call-without-font-files
   '()
   (lambda (stream port directory)
     (let ((file (merge-pathnames "Some-Font.ttf" directory))
           (warnings '()))
       (when damaged
         (ensure-directories-exist directory)
         (alexandria:write-string-into-file "This is no font." file))
       (handler-bind ((warning (lambda (condition)
                                 (push (princ-to-string condition) warnings)
                                 (muffle-warning condition))))
         (let ((style (make-device-font-text-style port (list file :size size))))
           (holds (equal (multiple-value-list (text-size stream "Hello" :text-style style))
                         (multiple-value-list
                          (text-size stream "Hello" :text-style
                                     (make-text-style :sans-serif :roman size)))))))
       (holds (= 1 (length warnings)))
       (holds (search "Some-Font.ttf" (first warnings)))))))

(defproperty drawing.gone-font.no-font-left
    ((asked (gen-integer-in 0 11)))
    (:suite :mcclim.properties.drawing :cost :light)
  "Without any font the error names the file of the style."
  (call-without-font-files
   (loop for index below 12 collect (indexed-style index))
   (lambda (stream port directory)
     (declare (ignore stream))
     (let* ((mcclim-truetype:*truetype-font-path* directory)
            (style (indexed-style asked))
            (file (cdr (assoc style mcclim-truetype:*families/faces* :test #'equal))))
       (holds (search (namestring file)
                      (handler-case (progn (climb:text-style-mapping
                                            port (apply #'make-text-style (append style '(13))))
                                           "no error")
                        (error (condition) (princ-to-string condition)))))))))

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

;;; Text in documents takes the room of its line

(defun call-with-document-stream (type function)
  (ecase type
    (:ps (with-output-to-drawing-stream (stream :ps (make-broadcast-stream))
           (funcall function stream)))
    (:pdf (flexi-streams:with-output-to-sequence (output)
            (with-output-to-drawing-stream (stream :pdf output)
              (funcall function stream))))))

(define-generator gen-standard-text-style () (lambda (style) (valid-descriptor-p style))
  (tuple :text-style (gen-member :fix :serif :sans-serif)
         (gen-member :roman :bold :italic '(:bold :italic)) (gen-integer-in 6 40)))

(defun first-record-inside (type record)
  (labels ((visit (record)
             (when (typep record type)
               (return-from first-record-inside record))
             (map-over-output-records #'visit record)))
    (visit record)
    (error "~S has no ~A" record type)))

(defun first-baseline (record)
  "The vertical position at which the first string in RECORD is drawn."
  (let ((text (first-record-inside 'climi::draw-text-output-record record)))
    (nth-value 1 (transform-position (climi::graphics-state-transformation text)
                                     (slot-value text 'climi::origin-x)
                                     (slot-value text 'climi::origin-y)))))

(defproperty drawing.document-text.line-is-as-high-as-its-font
    ((type (gen-member :ps :pdf)) (style (gen-standard-text-style))
     (text (gen-member "a" "xyz" "no one" ".")) (y (gen-integer-in 0 200)))
    (:suite :mcclim.properties.drawing)
  "The baseline of a line on a stream does not depend on how tall its letters are."
  (call-with-document-stream
   type
   (lambda (stream)
     (let* ((style (realize style))
            (ascent (text-style-ascent style stream))
            (baseline (first-baseline
                       (with-output-to-output-record (stream)
                         (setf (stream-cursor-position stream) (values 10 y))
                         (with-text-style (stream style)
                           (write-string text stream))))))
       (holds (<= (abs (- baseline (+ y ascent))) 1/100)
              "the baseline is at ~F, expected ~F" baseline (+ y ascent))))))

(defproperty drawing.document-text.record-holds-the-line
    ((type (gen-member :ps :pdf)) (style (gen-standard-text-style))
     (text (gen-member "a" "xyz" "Two words" "."))
     (align-x (gen-member :baseline :left :center :right))
     (align-y (gen-member :baseline :top :center :bottom)))
    (:suite :mcclim.properties.drawing)
  "The record of aligned text lies where the text is drawn and is hardly larger."
  (call-with-document-stream
   type
   (lambda (stream)
     (let ((style (realize style)))
       (multiple-value-bind (width height x y ascent)
           (text-size stream text :text-style style)
         (declare (ignore x y))
         (let ((overhang (/ (text-style-size style) 4))
               (left (- 200 (ecase align-x
                              ((:baseline :left) 0) (:center (/ width 2)) (:right width))))
               (top (- 200 (ecase align-y
                             (:baseline ascent) (:top 0) (:center (/ height 2))
                             (:bottom height)))))
           (with-bounding-rectangle* (x1 y1 x2 y2)
               (with-output-to-output-record (stream)
                 (draw-text* stream text 200 200 :text-style style
                                                 :align-x align-x :align-y align-y))
             (holds (and (<= x1 (+ left 1/100)) (<= y1 (+ top 1/100))
                         (>= x2 (+ left width -1/100)) (>= y2 (+ top height -1/100))
                         (>= x1 (- left overhang)) (>= y1 (- top overhang))
                         (<= x2 (+ left width overhang)) (<= y2 (+ top height overhang)))
                    "the line is at ~F ~F ~F ~F, the record at ~F ~F ~F ~F"
                    left top (+ left width) (+ top height) x1 y1 x2 y2))))))))

(defproperty drawing.document-text.decorations-keep-to-the-line
    ((type (gen-member :ps :pdf)) (style (gen-standard-text-style))
     (text (gen-member "a" "xyz" "Two words" ".")) (shape (gen-member :rectangle :underline)))
    (:suite :mcclim.properties.drawing)
  "A line under text is at its baseline, and a border is not far from the line of text."
  (call-with-document-stream
   type
   (lambda (stream)
     (let* ((style (realize style))
            (record (with-output-to-output-record (stream)
                      (setf (stream-cursor-position stream) (values 10 20))
                      (surrounding-output-with-border (stream :shape shape)
                        (with-text-style (stream style)
                          (write-string text stream)))))
            (baseline (first-baseline record)))
       (ecase shape
         (:underline
          (with-bounding-rectangle* (nil y1 nil y2)
              (first-record-inside 'climi::draw-line-output-record record)
            (holds (<= (abs (- baseline (/ (+ y1 y2) 2))) 1)
                   "the line is between ~F and ~F, the baseline at ~F" y1 y2 baseline)))
         (:rectangle
          (let ((room (+ 6 (/ (text-style-size style) 4))))
            (multiple-value-bind (width height x y ascent)
                (text-size stream text :text-style style)
              (declare (ignore x y))
              (with-bounding-rectangle* (x1 y1 x2 y2) record
                (let ((top (- baseline ascent)))
                  (holds (and (<= (- top room) y1 top)
                              (<= (+ top height) y2 (+ top height room))
                              (<= width (- x2 x1) (+ width room room)))
                         "the border is at ~F ~F ~F ~F, the text ~F wide from ~F to ~F"
                         x1 y1 x2 y2 width top (+ top height))))))))))))

(define-regression drawing.document-text.decorations-keep-to-the-line.under
    drawing.document-text.decorations-keep-to-the-line
  :pdf (:text-style :serif :roman 20) "a" :underline)

(define-regression drawing.document-text.decorations-keep-to-the-line.around
    drawing.document-text.decorations-keep-to-the-line
  :ps (:text-style :fix :bold 20) "a" :rectangle)

(define-regression drawing.document-text.line-is-as-high-as-its-font.ps
    drawing.document-text.line-is-as-high-as-its-font
  :ps (:text-style :serif :roman 12) "a" 20)

(define-regression drawing.document-text.line-is-as-high-as-its-font.pdf
    drawing.document-text.line-is-as-high-as-its-font
  :pdf (:text-style :sans-serif :bold 20) "xyz" 20)

(define-regression drawing.document-text.record-holds-the-line.ps
    drawing.document-text.record-holds-the-line
  :ps (:text-style :serif :roman 12) "a" :left :top)

(define-regression drawing.document-text.record-holds-the-line.pdf
    drawing.document-text.record-holds-the-line
  :pdf (:text-style :fix :roman 12) "xyz" :right :bottom)

(defun ink-of-a-document-line (medium string &key text-style (start 0) end)
  (let* ((name (text-style-mapping (port medium)
                                   (merge-text-styles text-style
                                                      (medium-merged-text-style medium))))
         (scale (/ (clim-postscript-font:font-name-size name) 1000)))
    (multiple-value-bind (width top bottom left right)
        (clim-postscript-font::psfont-text-extents
         (clim-postscript-font:font-name-metrics-key name) string
         :start start :end (or end (length string)) :medium medium)
      (values (* scale left) (* scale top) (* scale right) (* scale bottom)
              (* scale width) 0))))

(define-planted-defect drawing.document-text-is-as-high-as-its-letters
    (:suite :mcclim.properties.drawing
     :method (climb:text-bounding-rectangle* (clim-postscript-font:postscript-font-medium t)))
  (lambda (medium string &rest arguments)
    (if (string= string "")
        (apply #'call-original medium string arguments)
        (apply #'ink-of-a-document-line medium string arguments))))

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

(define-regression drawing.gone-font.another-one-and-one-warning.same-family
    drawing.gone-font.another-one-and-one-warning
  1 ())

(define-regression drawing.gone-font.another-one-and-one-warning.whole-family
    drawing.gone-font.another-one-and-one-warning
  0 (1 2 3))

(define-regression drawing.gone-font.named-by-its-file.away
    drawing.gone-font.named-by-its-file
  nil 12)

(define-regression drawing.gone-font.named-by-its-file.damaged
    drawing.gone-font.named-by-its-file
  t 12)

(define-regression drawing.gone-font.no-font-left.pin
    drawing.gone-font.no-font-left
  0)

(define-planted-defect drawing.gone-font-takes-any-font
    (:suite :mcclim.properties.drawing :function mcclim-truetype::replacement-sources)
  (lambda (port family face)
    (reverse (call-original port family face))))
