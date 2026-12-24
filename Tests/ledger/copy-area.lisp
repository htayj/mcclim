(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.copy-area
  :in :mcclim.ledger)

(defun write-document (type drawer)
  (ecase type
    (:pdf (map 'string #'code-char
               (flexi-streams:with-output-to-sequence (stream)
                 (with-output-to-drawing-stream (output :pdf stream)
                   (funcall drawer output)))))
    (:ps (with-output-to-string (stream)
           (with-output-to-drawing-stream (output :ps stream)
             (funcall drawer output))))
    (:svg-fixed (with-output-to-string (stream)
                  (with-output-to-drawing-stream
                      (output :svg stream :width 400 :height 300)
                    (funcall drawer output))))
    (:svg (with-output-to-string (stream)
            (with-output-to-drawing-stream (output :svg stream)
              (funcall drawer output))))))

(defmacro do-documents ((stream) &body body)
  `(dolist (type '(:pdf :ps :svg :svg-fixed))
     (let ((document (write-document type (lambda (,stream) ,@body))))
       (is (plusp (length document))))))

(defun visible-rectangles (stream)
  "The coloured rectangles of the history of STREAM, cut by their clipping."
  (let ((found '()))
    (labels ((visit (record clip)
               (typecase record
                 (climi::clipping-output-record
                  (let ((clip (region-intersection
                               clip (climi::graphics-state-clip record))))
                    (map-over-output-records (lambda (child) (visit child clip)) record)))
                 (climi::draw-rectangle-output-record
                  (let ((region (region-intersection clip (bounding-rectangle record)))
                        (ink (displayed-output-record-ink record)))
                    (unless (or (region-equal region +nowhere+)
                                (eq ink (medium-background stream)))
                      (with-bounding-rectangle* (x1 y1 x2 y2) region
                        (push (mapcar #'round (list x1 y1 x2 y2)) found)))))
                 (t
                  (map-over-output-records (lambda (child) (visit child clip)) record)))))
      (visit (stream-output-history stream) +everywhere+))
    (nreverse found)))

(test ledger.copy-area.stream
  "A copied area holds the output of the source, cut to the area."
  (do-documents (stream)
    (draw-rectangle* stream 10 10 30 30 :ink +red+)
    (copy-area stream 0 0 20 40 100 50)
    (is (equal '((10 10 30 30) (110 60 120 80)) (visible-rectangles stream)))
    (draw-rectangle* stream 0 0 5 5 :ink +blue+)
    (is (equal '((10 10 30 30) (110 60 120 80) (0 0 5 5))
               (visible-rectangles stream)))))

(test ledger.copy-area.transformation
  "The two positions are transformed; the width and the height are not."
  (do-documents (stream)
    (draw-rectangle* stream 10 10 30 30 :ink +red+)
    (with-translation (stream 5 5)
      (copy-area stream 0 0 20 40 100 50))
    (is (equal '((10 10 30 30) (110 60 125 80)) (visible-rectangles stream)))))

(test ledger.copy-area.medium
  "MEDIUM-COPY-AREA works on the media of a document."
  (do-documents (stream)
    (draw-rectangle* stream 10 10 30 30 :ink +red+)
    (with-sheet-medium (medium stream)
      (medium-copy-area medium 10 10 20 20 medium 100 100))
    (is (equal '((10 10 30 30) (100 100 120 120)) (visible-rectangles stream)))))

(test ledger.copy-area.pixmap
  "Pixmaps carry output between two places of a document."
  (do-documents (stream)
    (draw-rectangle* stream 10 10 30 30 :ink +red+)
    (let ((pixmap (copy-to-pixmap stream 10 10 10 10)))
      (is (= 10 (pixmap-width pixmap)))
      (is (= 10 (pixmap-height pixmap)))
      (copy-from-pixmap pixmap 5 0 50 50 stream 100 100)
      (is (equal '((10 10 30 30) (100 100 105 110)) (visible-rectangles stream)))
      (deallocate-pixmap pixmap))))

(test ledger.copy-area.output-to-pixmap
  "Output to a pixmap is not seen until the pixmap is copied."
  (do-documents (stream)
    (let ((pixmap (with-output-to-pixmap (medium stream :width 40 :height 40)
                    (draw-rectangle* medium 10 10 60 60 :ink +red+))))
      (is (equal '() (visible-rectangles stream)))
      (copy-from-pixmap pixmap 0 0 40 40 stream 100 100)
      (is (equal '((110 110 140 140)) (visible-rectangles stream)))
      (climi::draw-pixmap* stream pixmap 200 200))))

(test ledger.copy-area.document
  "The copy is written to the document."
  (dolist (type '(:pdf :ps :svg :svg-fixed))
    (flet ((marks (copies)
             (let ((document
                     (write-document
                      type
                      (lambda (stream)
                        (draw-text* stream "QxQ" 10 20)
                        (loop repeat copies
                              for y from 100 by 50
                              do (copy-area stream 0 0 50 40 100 y))))))
               (loop for start = 0 then (1+ found)
                     for found = (search "QxQ" document :start2 start)
                     while found
                     count t))))
      (is (= 1 (marks 0)))
      (is (= 3 (marks 2)) "~s holds ~s copies" type (marks 2)))))

(test ledger.copy-area.svg-clip
  "The clipping path of a scaled document is scaled with its drawing."
  (flet ((document (&rest options)
           (with-output-to-string (stream)
             (apply #'invoke-with-output-to-drawing-stream
                    (lambda (output)
                      (draw-rectangle* output 0 0 100 50 :ink +blue+)
                      (with-translation (output 10 10)
                        (with-drawing-options
                            (output :clipping-region (make-rectangle* 0 0 10 10))
                          (draw-rectangle* output 0 0 60 30 :ink +red+))))
                    :svg stream options)))
         (clip-p (document edge size)
           (loop for format in '("~d" "~d.0")
                 thereis (search (format nil "<rect x='~@?' y='~@?' width='~@?' height='~@?'"
                                         format edge format edge format size format size)
                                 document))))
    (let ((document (document :width 400 :height 300)))
      (is (clip-p document 10 10) "~a" document))
    (let ((document (document :width 400 :height 300 :scale-to-fit t)))
      (is (clip-p document 40 40) "~a" document))))

(test ledger.copy-area.svg-font
  "A family without a font file is written to the document and can be measured."
  (dolist (type '(:svg :svg-fixed))
    (let ((document (write-document
                     type
                     (lambda (stream)
                       (draw-text* stream "text" 10 20
                                   :text-style (make-text-style "fantasy" :italic 12))))))
      (is (search "font-family='fantasy'" document) "~a" document))))
