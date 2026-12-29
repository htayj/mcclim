(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.device-fonts
  :in :mcclim.ledger)

;;; The font has two glyphs, both rectangles, so that Ghostscript shows where each one is.

(defparameter *box-font-metrics* "StartFontMetrics 2.0
FontName Boxes
ItalicAngle 0
Ascender 800
Descender -200
StartCharMetrics 2
C 97 ; WX 600 ; N a ; B 0 0 500 700 ;
C 98 ; WX 1000 ; N b ; B 100 -200 900 400 ;
EndCharMetrics
EndFontMetrics
")

(defparameter *box-font-program* "8 dict begin
/FontType 3 def /FontMatrix [.001 0 0 .001 0 0] def /FontBBox [0 -200 1000 800] def
/Encoding 256 array def
0 1 255 { Encoding exch /.notdef put } for
Encoding 97 /a put Encoding 98 /b put
/Widths 3 dict def Widths begin /.notdef 0 def /a 600 def /b 1000 def end
/Boxes 3 dict def Boxes begin
/.notdef { } def /a { 0 0 500 700 rectfill } def /b { 100 -200 800 600 rectfill } def end
/BuildChar { exch begin Encoding exch get dup Widths exch get 0 setcharwidth
Boxes exch get exec end } bind def
currentdict end /Boxes exch definefont pop
")

(defun call-with-box-font (function)
  "Call FUNCTION with a function from a stream and a size to a text style."
  (uiop:with-temporary-file (:stream metrics :pathname metrics-file)
    (write-string *box-font-metrics* metrics)
    :close-stream
    (uiop:with-temporary-file (:stream program :pathname font-file)
      (write-string *box-font-program* program)
      :close-stream
      (funcall function
               (lambda (stream size)
                 (make-device-font-text-style
                  (port stream)
                  (make-instance 'clim-postscript-font:postscript-device-font-name
                                 :name "Boxes" :size size
                                 :font-file font-file :metrics-file metrics-file)))))))

(defun draw-boxes (stream)
  "What ab of size 40 looks like at (20, 100)."
  (draw-rectangle* stream 20 72 40 100)
  (draw-rectangle* stream 48 84 80 108))

(test ledger.device-fonts.postscript-text
  "Text in a font of the document is drawn with the glyphs of its file, however the text
style reaches the medium."
  (if (document-program-p :ps)
      (call-with-box-font
       (lambda (style)
         (let ((expected (raster-picture #'draw-boxes))
               (drawings
                 (list (list "drawing option"
                             (lambda (stream)
                               (draw-text* stream "ab" 20 100
                                           :text-style (funcall style stream 40))))
                       (list "with-text-style"
                             (lambda (stream)
                               (with-text-style (stream (funcall style stream 40))
                                 (draw-text* stream "ab" 20 100))))
                       (list "assigned to the stream"
                             (lambda (stream)
                               (setf (medium-text-style stream) (funcall style stream 40))
                               (draw-text* stream "ab" 20 100)))
                       (list "stream output"
                             (lambda (stream)
                               (setf (stream-cursor-position stream) (values 20 68))
                               (with-text-style (stream (funcall style stream 40))
                                 (write-string "ab" stream))))
                       (list "aligned lines"
                             (lambda (stream)
                               (draw-text* stream (format nil "ab~%") 20 68 :align-y :top
                                           :text-style (funcall style stream 40)))))))
           (loop for (name drawer) in drawings
                 for (picture) = (document-pictures :ps (list drawer))
                 for count = (count-unlike-pixels expected picture)
                 do (is (zerop count) "~A: ~D pixels differ from rectangles" name count)))))
      (skip "gs is not on PATH")))

(test ledger.device-fonts.on-two-pages
  "The program of a font is in the document once, for several pages and sizes."
  (call-with-box-font
   (lambda (style)
     (let* ((document (write-document :ps (lambda (stream)
                                            (let ((styles (list (funcall style stream 40)
                                                                (funcall style stream 20))))
                                              (dotimes (index 2)
                                                (dolist (style styles)
                                                  (draw-text* stream "ab" 20 100
                                                              :text-style style))
                                                (new-page stream))))))
            (first (search "/Boxes exch definefont" document)))
       (is-true first)
       (is (null (and first (search "/Boxes exch definefont" document :start2 (1+ first)))))
       (is-true (search "%%DocumentSuppliedResources: font Boxes" document))
       (is-false (search "%%DocumentNeededResources: font Boxes" document))))))

(test ledger.device-fonts.text-size
  "The measures come from the file of metrics."
  (call-with-box-font
   (lambda (style)
     (write-document
      :ps
      (lambda (stream)
        (multiple-value-bind (width height x y baseline)
            (text-size stream "ab" :text-style (funcall style stream 40))
          (is (equal '(64 40 64 0 32) (list width height x y baseline)))))))))
