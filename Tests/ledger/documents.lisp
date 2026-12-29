(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.documents
  :in :mcclim.ledger)

;;; Each drawing is made on the raster backend and on the document backends. The
;;; documents are rasterized and every pixel needs a like one close to its place
;;; in the other picture.

(defconstant +drawing-side+ 200)

(defvar *document-programs* '((:pdf . "gs") (:ps . "gs") (:svg . "rsvg-convert")))

(defun document-program-p (type)
  (ignore-errors
   (zerop (nth-value 2 (uiop:run-program
                        (list (cdr (assoc type *document-programs*)) "--version")
                        :ignore-error-status t)))))

(defun draw-on-white (stream drawer)
  (draw-rectangle* stream 0 0 +drawing-side+ +drawing-side+ :ink +white+)
  (with-drawing-options (stream :line-unit :coordinate)
    (funcall drawer stream)))

(defun draw-pages (stream drawers)
  (loop for (drawer . others) on drawers
        do (draw-on-white stream drawer)
           (when others
             (new-page stream))))

(defun raster-picture (drawer)
  (climi::pattern-array
   (with-output-to-drawing-stream
       (stream :raster :pattern :width +drawing-side+ :height +drawing-side+)
     (draw-on-white stream drawer))))

(defun picture-file (directory index)
  (merge-pathnames (format nil "~3,'0D.png" index) directory))

(defun run-ghostscript (source directory)
  (uiop:run-program
   `("gs" "-q" "-dSAFER" "-dBATCH" "-dNOPAUSE" "-sDEVICE=png16m" "-r72"
          "-dGraphicsAlphaBits=4" "-dTextAlphaBits=4"
          ,(format nil "-g~Dx~:*~D" +drawing-side+)
          ,(format nil "-sOutputFile=~A%03d.png" (uiop:native-namestring directory))
          ,(uiop:native-namestring source))
   :error-output :output :output :string))

(defun write-pictures (type drawers directory)
  "Make a document with a page for each of DRAWERS and a picture of each page."
  (let ((source (merge-pathnames (format nil "source.~(~A~)" type) directory)))
    (ecase type
      ((:pdf :ps)
       (with-output-to-drawing-stream
           (stream type source :device-type (list +drawing-side+ +drawing-side+))
         (draw-pages stream drawers))
       (run-ghostscript source directory))
      (:svg
       (loop for drawer in drawers
             for index from 1
             do (with-output-to-drawing-stream
                    (stream :svg source :width +drawing-side+ :height +drawing-side+
                                        :dpi 72)
                  (draw-on-white stream drawer))
                (uiop:run-program
                 (list "rsvg-convert" "-b" "white" "-w" (princ-to-string +drawing-side+)
                       "-h" (princ-to-string +drawing-side+)
                       "-o" (uiop:native-namestring (picture-file directory index))
                       (uiop:native-namestring source))))))))

(defun document-pictures (type drawers)
  (let ((directory (uiop:ensure-directory-pathname
                    (merge-pathnames (format nil "mcclim-documents-~36R"
                                             (random (expt 36 8) (make-random-state t)))
                                     (uiop:temporary-directory)))))
    (ensure-directories-exist directory)
    (unwind-protect
         (progn
           (write-pictures type drawers directory)
           (loop for index from 1 to (length drawers)
                 collect (climi::pattern-array
                          (make-pattern-from-bitmap-file (picture-file directory index)
                                                         :format :png))))
      (uiop:delete-directory-tree directory :validate t))))

(defun count-unlike-pixels (picture other)
  "The number of pixels which are not between those of the other picture at a
distance of at most 2, so that smooth and sharp edges agree."
  (declare (type (simple-array (unsigned-byte 32) (* *)) picture other)
           (optimize speed))
  (let ((count 0))
    (declare (type fixnum count))
    (flet ((between-p (a b row column)
             (declare (type (simple-array (unsigned-byte 32) (* *)) a b)
                      (type (integer 0 199) row column))
             (loop for position of-type (integer 0 16) in '(0 8 16)
                   for value of-type (unsigned-byte 8)
                     = (ldb (byte 8 position) (aref a row column))
                   always (let ((low 255) (high 0))
                            (declare (type (unsigned-byte 8) low high))
                            (loop for y of-type fixnum from (max 0 (- row 2))
                                    to (min 199 (+ row 2))
                                  do (loop for x of-type fixnum from (max 0 (- column 2))
                                             to (min 199 (+ column 2))
                                           for near of-type (unsigned-byte 8)
                                             = (ldb (byte 8 position) (aref b y x))
                                           do (setf low (min low near)
                                                    high (max high near))))
                            (<= (- low 40) value (+ high 40))))))
      (dotimes (row 200 count)
        (dotimes (column 200)
          (unless (and (between-p picture other row column)
                       (between-p other picture row column))
            (incf count)))))))

(defun check-drawings (drawings &key (types '(:pdf :ps :svg)) (allowed 60))
  "DRAWINGS is a list of (NAME DRAWER)."
  (let* ((drawers (mapcar #'second drawings))
         (expected (mapcar #'raster-picture drawers)))
    (dolist (type types)
      (if (document-program-p type)
          (loop for (name) in drawings
                for picture in expected
                for found in (document-pictures type drawers)
                for count = (count-unlike-pixels picture found)
                do (is (<= count allowed)
                       "~A on ~A: ~D pixels differ from raster" name type count))
          (skip "~A is not on PATH" (cdr (assoc type *document-programs*)))))))

(defmacro define-drawings (name (stream &rest options) &body drawings)
  "Define a test which compares DRAWINGS, each (LABEL FORM*), with the raster backend."
  `(test ,name
     (check-drawings
      (list ,@(loop for (label . forms) in drawings
                    collect `(list ,label (lambda (,stream) ,@forms))))
      ,@options)))

(defun circle-region (x y radius &rest angles)
  (apply #'make-ellipse* x y radius 0 0 radius angles))

(defun fill-drawing (stream clip &key (ink +blue+))
  (draw-rectangle* stream 0 0 200 200 :ink ink :clipping-region clip))

(define-drawings ledger.documents.clip (stream)
  ("rectangle" (fill-drawing stream (make-rectangle* 30 40 120 150)))
  ("polygon" (fill-drawing stream (make-polygon* '(20 20 180 60 60 180))))
  ("crossing polygon"
   (fill-drawing stream (make-polygon* '(100 10 155 180 10 75 190 75 45 180))))
  ("ellipse" (fill-drawing stream (make-ellipse* 100 100 60 30 -20 40)))
  ("slice"
   (fill-drawing stream (circle-region 100 100 80 :start-angle 0.3 :end-angle 2.5)))
  ("bezigon"
   (fill-drawing stream (climi::make-bezigon*
                         '(20 100 60 0 140 0 180 100 140 200 60 200 20 100))))
  ("nowhere" (fill-drawing stream +nowhere+))
  ("union" (fill-drawing stream (region-union (circle-region 80 100 50)
                                              (circle-region 120 100 50))))
  ("union of opposite polygons"
   (fill-drawing stream (region-union (make-polygon* '(20 20 120 20 120 120 20 120))
                                      (make-polygon* '(80 80 80 180 180 170 180 80)))))
  ("ring of rectangles"
   (fill-drawing stream (region-difference (make-rectangle* 20 20 180 180)
                                           (make-rectangle* 60 60 120 120))))
  ("intersection" (fill-drawing stream (region-intersection (circle-region 80 100 60)
                                                            (circle-region 120 100 60))))
  ("difference" (fill-drawing stream (region-difference (circle-region 100 100 80)
                                                        (circle-region 100 100 40))))
  ("two differences"
   (fill-drawing stream (region-difference
                         (region-difference (make-rectangle* 10 10 190 190)
                                            (circle-region 60 60 30))
                         (circle-region 140 140 30))))
  ("difference of a union"
   (fill-drawing stream (region-difference (region-union (circle-region 80 100 60)
                                                         (circle-region 120 100 60))
                                           (circle-region 100 100 20))))
  ("complement"
   (fill-drawing stream (climi::region-complement (circle-region 100 100 40))))
  ("nested"
   (with-drawing-options (stream :clipping-region (circle-region 80 100 60))
     (fill-drawing stream (circle-region 120 100 60))))
  ("ended"
   (fill-drawing stream (circle-region 60 60 40))
   (draw-rectangle* stream 100 100 180 180 :ink +red+))
  ("transformed"
   (with-rotation (stream 0.4 (make-point 100 100))
     (fill-drawing stream (make-rectangle* 50 50 150 120)))))

(define-drawings ledger.documents.fill (stream)
  ("rectangle with a thick line style"
   (draw-rectangle* stream 60 60 140 140 :ink +red+ :line-thickness 20))
  ("rotated rectangle"
   (with-rotation (stream 0.4 (make-point 100 100))
     (draw-rectangle* stream 50 60 150 140 :ink +red+)))
  ("overlapping rectangles"
   (draw-rectangles* stream '(150 10 20 100 60 60 150 180) :ink +red+))
  ("polygon with a thick line style"
   (draw-polygon* stream '(100 40 160 150 40 150) :ink +red+ :line-thickness 20))
  ("crossing polygon"
   (draw-polygon* stream '(100 10 155 180 10 75 190 75 45 180) :ink +red+))
  ("ellipse with a thick line style"
   (draw-ellipse* stream 100 100 50 0 0 40 :ink +red+ :line-thickness 24))
  ("bezigon with a thick line style"
   (climi::draw-bezigon* stream '(50 100 60 40 140 40 150 100 140 160 60 160 50 100)
                         :ink +red+ :line-thickness 20))
  ("crossing bezigon"
   (climi::draw-bezigon* stream '(40 160 260 20 -60 20 160 160 120 190 80 190 40 160)
                         :ink +red+))
  ("bezigon scaled unevenly"
   (with-scaling (stream 3 1)
     (climi::draw-bezigon* stream '(10 100 15 0 50 0 55 100 50 200 15 200 10 100)
                           :ink +red+)))
  ("points"
   (draw-point* stream 50 50 :line-thickness 30 :line-cap-shape :square)
   (draw-points* stream '(130 50 50 130) :line-thickness 30 :ink +red+)
   (draw-point* stream 130 130 :line-thickness 60)))

(define-drawings ledger.documents.arc (stream)
  ("outline" (draw-ellipse* stream 100 100 80 0 0 40 :filled nil :line-thickness 8))
  ("slice" (draw-circle* stream 100 100 80 :start-angle 0.3 :end-angle 2 :ink +red+))
  ("large slice" (draw-circle* stream 100 100 80 :start-angle 1 :end-angle 5.5 :ink +red+))
  ("slice across angle 0"
   (draw-circle* stream 100 100 80 :start-angle 5 :end-angle 7 :ink +red+))
  ("arc" (draw-circle* stream 100 100 80 :start-angle 0.3 :end-angle 2
                                         :filled nil :line-thickness 8))
  ("large arc" (draw-circle* stream 100 100 80 :start-angle 1 :end-angle 5.5
                                               :filled nil :line-thickness 8))
  ("slice of a slanted ellipse"
   (draw-ellipse* stream 100 100 60 30 -20 40 :start-angle 0.5 :end-angle 3 :ink +red+))
  ("mirrored slice"
   (with-drawing-options (stream :transformation
                                 (make-reflection-transformation* 100 0 100 1))
     (draw-circle* stream 100 100 80 :start-angle 0.5 :end-angle 2 :ink +red+))))

(define-drawings ledger.documents.line (stream)
  ("caps"
   (loop for cap in '(:butt :square :round :no-end-point)
         for y from 30 by 45
         do (draw-line* stream 50 y 150 y :line-thickness 24 :line-cap-shape cap)))
  ("joints"
   (loop for joint in '(:miter :bevel :round :none)
         for y from 0 by 45
         do (draw-polygon* stream (list 20 (+ y 15) 160 (+ y 25) 60 (+ y 50))
                           :closed nil :filled nil :line-thickness 14
                           :line-joint-shape joint)))
  ("sharp miter"
   (draw-polygon* stream '(20 90 150 100 20 110)
                  :closed nil :filled nil :line-thickness 10 :line-joint-shape :miter)
   (draw-polygon* stream '(20 30 150 34 20 38)
                  :closed nil :filled nil :line-thickness 10 :line-joint-shape :miter))
  ("dashes"
   (draw-line* stream 10 30 190 30 :line-thickness 20 :line-dashes '(20 10))
   (draw-line* stream 10 80 190 80 :line-thickness 20 :line-dashes #(30 10 5 10))
   (draw-line* stream 10 130 190 130 :line-thickness 10 :line-dashes t)
   (draw-line* stream 10 170 190 170 :line-thickness 10))
  ("dashed rectangle"
   (draw-rectangle* stream 30 30 170 170
                    :filled nil :line-dashes '(20 10) :line-thickness 8))
  ("dashed ellipse"
   (draw-ellipse* stream 100 100 80 0 0 60
                  :filled nil :line-dashes '(20 10) :line-thickness 8))
  ("scaled"
   (with-scaling (stream 2 2)
     (draw-line* stream 5 20 95 20 :line-thickness 5)
     (draw-line* stream 5 60 95 60 :line-thickness 5 :line-dashes '(10 5))))
  ("scaled unevenly"
   (with-scaling (stream 4 1)
     (draw-line* stream 10 20 40 180 :line-thickness 8)))
  ("curve"
   (climi::draw-bezigon* stream '(20 150 60 -30 140 -30 180 150)
                         :closed nil :filled nil :line-thickness 12))
  ("closed curve"
   (climi::draw-bezigon* stream '(30 150 60 -30 140 -30 170 150)
                         :closed t :filled nil :line-thickness 12))
  ("dashed curve"
   (climi::draw-bezigon* stream '(20 150 60 -30 140 -30 180 150)
                         :closed nil :filled nil :line-thickness 10 :line-dashes '(20 10)))
  ("dashed curve scaled unevenly"
   (with-scaling (stream 4 1)
     (climi::draw-bezigon* stream '(5 150 15 -30 35 -30 45 150)
                           :closed nil :filled nil :line-thickness 8 :line-dashes '(20 10)))))

(define-drawings ledger.documents.curve-on-a-line (stream :types '(:pdf :ps))
  ("out and back"
   (climi::draw-bezigon* stream '(20 60 180 60 20 60 20 60)
                         :closed nil :filled nil :line-thickness 10))
  ("beyond its end"
   (climi::draw-bezigon* stream '(20 120 140 120 140 120 40 120)
                         :closed nil :filled nil :line-thickness 10)))

(test ledger.documents.encapsulated-postscript
  "The bounding box begins at the origin and holds the drawing."
  (if (document-program-p :ps)
      (uiop:with-temporary-file (:pathname source :type "eps")
        (with-output-to-drawing-stream (stream :ps source :device-type :eps)
          (draw-rectangle* stream -30 -40 70 20 :ink +red+))
        (let ((report (uiop:run-program
                       (list "gs" "-q" "-dSAFER" "-dBATCH" "-dNOPAUSE" "-sDEVICE=bbox"
                             (uiop:native-namestring source))
                       :error-output :output :output :string)))
          (is (every (lambda (found expected) (<= (abs (- found expected)) 1))
                     (with-input-from-string (input report :start (length "%%BoundingBox:"))
                       (list (read input) (read input) (read input) (read input)))
                     '(0 0 100 60))
              "Ghostscript found ~A" report)))
      (skip "gs is not on PATH")))

;;; Text is not the same on two backends, so only its place is checked.

(defun ink-box (picture)
  "The smallest box (LEFT TOP RIGHT BOTTOM) that holds the dark pixels."
  (let ((rows '()) (columns '()))
    (dotimes (row (array-dimension picture 0))
      (dotimes (column (array-dimension picture 1))
        (when (< (ldb (byte 8 8) (aref picture row column)) 128)
          (push row rows)
          (push column columns))))
    (when rows
      (list (reduce #'min columns) (reduce #'min rows)
            (1+ (reduce #'max columns)) (1+ (reduce #'max rows))))))

(defun check-text (texts)
  "TEXTS is a list of (NAME EXPECTED-BOX DRAWER)."
  (dolist (type '(:pdf :ps :svg))
    (if (document-program-p type)
        (loop for (name expected) in texts
              for picture in (document-pictures type (mapcar #'third texts))
              for found = (ink-box picture)
              do (is (and found
                          (every (lambda (a b) (<= (abs (- a b)) 10)) expected found))
                     "~A on ~A: ink in ~A, expected ~A" name type found expected))
        (skip "~A is not on PATH" (cdr (assoc type *document-programs*))))))

(defmacro define-texts (name (stream) &body texts)
  `(test ,name
     (check-text (list ,@(loop for (label box . forms) in texts
                               collect `(list ,label ',box (lambda (,stream) ,@forms)))))))

(define-texts ledger.documents.text (stream)
  ("baseline" (103 71 126 100)
   (draw-text* stream "H" 100 100 :text-size 40 :text-family :sans-serif))
  ("top right" (74 108 97 137)
   (draw-text* stream "H" 100 100 :text-size 40 :text-family :sans-serif
                                  :align-x :right :align-y :top))
  ("bottom center" (88 62 112 91)
   (draw-text* stream "H" 100 100 :text-size 40 :text-family :sans-serif
                                  :align-x :center :align-y :bottom))
  ("downwards" (100 103 129 126)
   (draw-text* stream "H" 100 100 :text-size 40 :text-family :sans-serif
                                  :toward-x 100 :toward-y 200))
  ("second line" (103 117 126 146)
   (draw-text* stream (format nil "~%H") 100 100 :text-size 40 :text-family :sans-serif))
  ("part of a string" (103 71 126 100)
   (draw-text* stream "WWHWW" 100 100 :start 2 :end 3
                                      :text-size 40 :text-family :sans-serif))
  ("position is scaled" (103 71 126 100)
   (with-scaling (stream 2 2)
     (draw-text* stream "H" 50 50 :text-size 40 :text-family :sans-serif)))
  ("glyphs are scaled" (103 71 126 100)
   (with-scaling (stream 2 2)
     (draw-text* stream "H" 50 50 :text-size 20 :text-family :sans-serif
                                  :transform-glyphs t)))
  ("rotated with the medium" (100 103 129 126)
   (with-rotation (stream (/ pi 2) (make-point 100 100))
     (draw-text* stream "H" 100 100 :text-size 40 :text-family :sans-serif
                                    :transform-glyphs t))))

(defun document-warnings (type drawer)
  (let ((warnings '()))
    (handler-bind ((warning (lambda (warning)
                              (push warning warnings)
                              (muffle-warning warning))))
      (write-document type drawer))
    (mapcar #'princ-to-string warnings)))

(test ledger.documents.missing-glyphs
  "A character without a glyph is replaced and reported once in a document."
  (dolist (type '(:pdf :ps))
    (let ((warnings (document-warnings
                     type
                     (lambda (stream)
                       (dotimes (index 3)
                         (draw-text* stream (format nil "a~Cb" (code-char #x4E00))
                                     20 (* 20 index)))))))
      (is (= 1 (length warnings)))
      (is (search "glyph" (first warnings))))))

(defun document-ink-boxes (source)
  "The boxes (LEFT BOTTOM RIGHT TOP) of the ink on the pages of SOURCE, in points."
  (let ((report (uiop:run-program
                 (list "gs" "-q" "-dSAFER" "-dBATCH" "-dNOPAUSE" "-sDEVICE=bbox"
                       (uiop:native-namestring source))
                 :error-output :output :output :string))
        (marker "%%BoundingBox:"))
    (loop for start = (search marker report)
            then (search marker report :start2 (1+ start))
          while start
          collect (with-input-from-string (input report :start (+ start (length marker)))
                    (list (read input) (read input) (read input) (read input))))))

(defun check-pages (expected drawer &rest options)
  (dolist (type '(:pdf :ps))
    (if (document-program-p type)
        (uiop:with-temporary-file (:pathname source :type (string-downcase type))
          (apply #'climi::invoke-with-output-to-drawing-stream drawer type source options)
          (let ((found (document-ink-boxes source)))
            (is (and (= (length expected) (length found))
                     (every (lambda (box other)
                              (every (lambda (a b) (<= (abs (- a b)) 1)) box other))
                            expected found))
                "~A: ink in ~A, expected ~A" type found expected)))
        (skip "gs is not on PATH"))))

(test ledger.documents.pages
  "Each page has its own drawing."
  (check-pages '((10 792 60 822) (500 42 580 142) (0 832 10 842))
               (lambda (stream)
                 (draw-rectangle* stream 10 20 60 50)
                 (new-page stream)
                 (draw-rectangle* stream 500 700 580 800)
                 (new-page stream)
                 (draw-rectangle* stream 0 0 10 10))
               :device-type :a4))

(test ledger.documents.no-drawing-options-at-first
  "The place of the page is not a drawing option of the stream."
  (dolist (type '(:pdf :ps :svg))
    (uiop:with-temporary-file (:pathname file :type (string-downcase type))
      (climi::invoke-with-output-to-drawing-stream
       (lambda (stream)
         (is (region-equal +everywhere+ (medium-clipping-region stream)) "~A" type)
         (is (transformation-equal +identity-transformation+ (medium-transformation stream))
             "~A" type))
       type file))))

(test ledger.documents.last-line-of-a-page
  "A line of text that no newline ends belongs to its page, also when it is the last one."
  (flet ((open-line (stream)
           (write-string "ab" stream))
         (closed-line (stream)
           (write-string "ab" stream)
           (stream-close-text-output-record stream))
         (nothing (stream)
           (declare (ignore stream))))
    (dolist (type '(:pdf :ps))
      (if (document-program-p type)
          (dolist (others (list '() (list #'nothing)))
            (let ((expected (document-pictures type (list* #'closed-line others))))
              (is (plusp (count-unlike-pixels (first expected) (raster-picture #'nothing))))
              (is (equalp expected (document-pictures type (list* #'open-line others)))
                  "~A, ~D pages" type (1+ (length others)))))
          (skip "gs is not on PATH")))
    (flet ((bounding-box (drawer)
             (let* ((document (with-output-to-string (output)
                                (with-output-to-drawing-stream
                                    (stream :ps output :device-type :eps)
                                  (funcall drawer stream))))
                    (start (search "%%BoundingBox" document)))
               (subseq document start (position #\Newline document :start start)))))
      (is (string= (bounding-box #'closed-line) (bounding-box #'open-line))))))

(defun document-in-style (type family face)
  (with-output-to-string (output)
    (with-output-to-drawing-stream (stream type output :device-type :a4)
      (draw-text* stream "ab" 50 50 :text-style (make-text-style family face 12)))))

(test ledger.documents.faces
  "A text style without a font is drawn in another one, with a warning."
  (let ((bold-italic (document-in-style :ps :fix '(:bold :italic))))
    (dolist (face '((:italic :bold) :bold-italic (:bold-italic)))
      (is (string= bold-italic (document-in-style :ps :fix face))))
    (dolist (face '(:roman :bold :italic))
      (is (string/= bold-italic (document-in-style :ps :fix face)))))
  (loop for (family face . other) in '((:fix :no-such-face :fix :roman)
                                       (:no-such-family :bold :fix :bold)
                                       ("No Such Family" "Book" :fix :roman))
        do (dolist (type '(:pdf :ps))
             (is (= 1 (length (document-warnings
                               type
                               (lambda (stream)
                                 (draw-text* stream "ab" 50 50
                                             :text-style (make-text-style family face 12))))))))
           (is (string= (apply #'document-in-style :ps other)
                        (handler-bind ((warning #'muffle-warning))
                          (document-in-style :ps family face)))))
  (signals warning (document-in-style :svg :fix :no-such-face)))

(test ledger.documents.text-style-mapping-exists-p
  "A font that stands in for a missing one does not count, also after it was used."
  (with-output-to-string (output)
    (with-output-to-drawing-stream (stream :ps output :device-type :a4)
      (flet ((exists (face)
               (clim:text-style-mapping-exists-p (port stream) (make-text-style :fix face 12))))
        (is (eq t (exists :bold-italic)))
        (is (null (exists :no-such-face)))
        (signals warning (text-style-mapping (port stream) (make-text-style :fix :no-such-face 12)))
        (handler-bind ((warning #'muffle-warning))
          (text-style-mapping (port stream) (make-text-style :fix :no-such-face 12)))
        (is (null (exists :no-such-face)))))))

(test ledger.documents.landscape
  "A page in landscape orientation is as wide as the paper is high."
  (check-pages '((800 5 830 35))
               (lambda (stream)
                 (draw-rectangle* stream 800 560 830 590))
               :device-type :a4 :orientation :landscape))

(test ledger.documents.scale-to-fit
  "The drawing fills the page from its upper left corner, lines included."
  (check-pages '((0 100 200 200))
               (lambda (stream)
                 (draw-rectangle* stream 300 500 1300 1000))
               :device-type '(200 200) :scale-to-fit t)
  (check-pages '((0 0 200 200) (0 100 200 200))
               (lambda (stream)
                 (draw-rectangle* stream 5 5 15 15)
                 (new-page stream)
                 (draw-rectangle* stream 300 500 1300 1000))
               :device-type '(200 200) :scale-to-fit t)
  (check-pages '((0 0 200 200))
               (lambda (stream)
                 (draw-rectangle* stream 10 10 50 50 :filled nil :line-thickness 10
                                                     :line-unit :coordinate))
               :device-type '(200 200) :scale-to-fit t))

(defun sample-pattern (size inks function)
  (let ((array (make-array (list size size))))
    (dotimes (row size (make-pattern array inks))
      (dotimes (column size)
        (setf (aref array row column) (funcall function row column))))))

(defun corner-pattern ()
  (sample-pattern 60 (list +red+ +green+ +blue+)
                  (lambda (row column)
                    (cond ((< row 20) 0) ((< column 20) 1) (t 2)))))

(defun checked-pattern (&rest inks)
  (sample-pattern 100 inks
                  (lambda (row column)
                    (mod (+ (floor row 10) (floor column 10)) 2))))

(defun move-design (x y design)
  (transform-region (make-translation-transformation x y) design))

(defun check-corner-drawings (drawings)
  (let ((reference (raster-picture
                    (lambda (stream)
                      (draw-rectangle* stream 20 15 140 75 :ink +red+)
                      (draw-rectangle* stream 20 75 60 195 :ink +green+)
                      (draw-rectangle* stream 60 75 140 195 :ink +blue+)))))
    (loop for (name draw) in drawings
          for count = (count-unlike-pixels reference (raster-picture draw))
          do (is (zerop count) "~A on raster: ~D pixels differ from rectangles" name count))
    (check-drawings drawings :allowed 0)))

(test ledger.documents.nested-pattern
  (let* ((scale (make-scaling-transformation 2 3))
         (pattern (corner-pattern))
         (masked (compose-in pattern (make-rectangle* 0 0 60 60)))
         (ink (transform-region scale (move-design 10 5 masked))))
    (check-corner-drawings
     (list (list "pattern" (lambda (stream)
                             (draw-design stream (transform-region scale (move-design 10 5 pattern)))))
           (list "masked pattern as ink" (lambda (stream)
                                           (draw-rectangle* stream 0 0 200 200 :ink ink)))))))

(test ledger.documents.masked-pattern
  (let* ((scale (make-scaling-transformation 2 3))
         (masked (compose-in (corner-pattern) (make-rectangle* 0 0 60 60)))
         (outside (compose-out (corner-pattern) (make-rectangle* 65 0 75 60)))
         (moved (move-design 10 5 masked)))
    (check-corner-drawings
     (list (list "masked pattern as design" (lambda (stream)
                                              (draw-design stream (transform-region scale moved))))
           (list "scale as drawing option" (lambda (stream)
                                             (draw-design stream moved :transformation scale)))
           (list "outside a mask" (lambda (stream)
                                    (draw-design stream (move-design 10 5 outside)
                                                 :transformation scale)))))))

(define-drawings ledger.documents.ink (stream)
  ("pattern" (draw-rectangle* stream 0 0 200 200 :ink (corner-pattern)))
  ("moved and rotated pattern"
   (draw-rectangle* stream 0 0 200 200 :ink (move-design 20 20 (corner-pattern)))
   (draw-rectangle* stream 80 80 200 200
                    :ink (transform-region
                          (make-rotation-transformation 0.5 (make-point 130 130))
                          (move-design 100 100 (corner-pattern)))))
  ("scaled pattern"
   (draw-rectangle* stream 0 0 200 200
                    :ink (transform-region (make-scaling-transformation 3 2)
                                           (corner-pattern))))
  ("mirrored and turned patterns"
   (draw-rectangle* stream 0 0 90 90
                    :ink (move-design 80 10 (transform-region
                                             (make-scaling-transformation -1 1)
                                             (corner-pattern))))
   (draw-rectangle* stream 100 100 200 200
                    :ink (move-design 180 110 (transform-region
                                               (make-rotation-transformation (/ pi 2))
                                               (corner-pattern)))))
  ("pattern with holes"
   (draw-rectangle* stream 0 30 200 60 :ink +yellow+)
   (draw-rectangle* stream 0 0 200 200 :ink (checked-pattern +red+ +transparent-ink+)))
  ("tile"
   (draw-rectangle* stream 0 0 200 200 :ink (make-rectangular-tile (corner-pattern) 60 60)))
  ("moved tile"
   (draw-rectangle* stream 0 0 200 200
                    :ink (move-design 25 35 (make-rectangular-tile (corner-pattern) 60 60))))
  ("tile with a gap"
   (draw-rectangle* stream 0 0 200 200 :ink (make-rectangular-tile (corner-pattern) 80 80)))
  ("pattern over a color"
   (draw-rectangle* stream 20 20 180 180
                    :ink (compose-over (move-design 40 40 (corner-pattern)) +yellow+)))
  ("ellipse, line and outline"
   (let ((ink (make-rectangular-tile (corner-pattern) 60 60)))
     (draw-ellipse* stream 100 60 80 0 0 50 :ink ink)
     (draw-line* stream 10 140 190 140 :line-thickness 30 :ink ink)
     (draw-rectangle* stream 20 170 180 190 :ink ink :filled nil :line-thickness 6)))
  ("draw-pattern*"
   (draw-pattern* stream (corner-pattern) 50 70))
  ("clip"
   (draw-rectangle* stream 0 0 200 200
                    :ink (make-rectangular-tile (corner-pattern) 60 60)
                    :clipping-region (circle-region 100 100 60)))
  ("color after a pattern"
   (draw-rectangle* stream 0 0 90 90 :ink (corner-pattern))
   (draw-rectangle* stream 100 100 180 180 :ink +red+))
  ("indirect"
   (draw-rectangle* stream 0 0 90 90 :ink +foreground-ink+)
   (draw-rectangle* stream 100 100 200 200
                    :ink (checked-pattern +foreground-ink+ +background-ink+)))
  ("translucent on the background"
   (draw-rectangle* stream 0 0 90 90 :ink (compose-in +red+ (make-opacity 1/2)))
   (draw-rectangle* stream 100 0 190 90 :ink (make-opacity 1/4))
   (draw-rectangle* stream 0 100 90 190 :ink (compose-out +blue+ (make-opacity 1/4)))
   (draw-rectangle* stream 100 100 200 200
                    :ink (compose-in (checked-pattern +red+ +green+) (make-opacity 1/2))))
  ("transparent"
   (draw-rectangle* stream 0 0 90 90 :ink +red+)
   (draw-rectangle* stream 0 0 200 200 :ink +transparent-ink+)))

(define-drawings ledger.documents.translucent-ink (stream :types '(:pdf :svg))
  ("overlap"
   (draw-rectangle* stream 20 20 120 120 :ink (compose-in +red+ (make-opacity 1/2)))
   (draw-rectangle* stream 80 80 180 180 :ink (compose-in +blue+ (make-opacity 1/2))))
  ("line"
   (draw-rectangle* stream 0 80 200 120 :ink +yellow+)
   (draw-line* stream 20 20 180 180 :line-thickness 30
                                    :ink (compose-in +red+ (make-opacity 1/2))))
  ("pattern"
   (draw-rectangle* stream 0 30 200 60 :ink +yellow+)
   (draw-rectangle* stream 0 0 200 200
                    :ink (compose-in (checked-pattern +red+ +green+) (make-opacity 1/2))))
  ("clip"
   (draw-rectangle* stream 0 80 200 120 :ink +yellow+)
   (draw-rectangle* stream 0 0 200 200
                    :ink (compose-in +red+ (make-opacity 1/2))
                    :clipping-region (region-difference (circle-region 100 100 80)
                                                        (circle-region 100 100 30))))
  ("flipping"
   (draw-rectangle* stream 0 80 200 120 :ink +yellow+)
   (draw-rectangle* stream 20 20 180 180 :ink (make-flipping-ink +white+ +red+))))

(test ledger.documents.opacity-warning
  "Only PostScript cannot show what is under a translucent ink; it says so once."
  (flet ((warnings (type)
           (document-warnings
            type
            (lambda (stream)
              (dotimes (index 3)
                (draw-rectangle* stream 0 (* 20 index) 50 (+ 10 (* 20 index))
                                 :ink (compose-in +red+ (make-opacity 1/2))))))))
    (is (equal '() (warnings :pdf)))
    (is (equal '() (warnings :svg)))
    (let ((warnings (warnings :ps)))
      (is (= 1 (length warnings)))
      (is (search "opacity" (first warnings))))))

(test ledger.documents.embedded-font
  "A font is embedded in a PDF document only for characters outside Latin-1."
  (flet ((embedded-p (string)
           (and (search "/FontFile2"
                        (write-document :pdf (lambda (stream)
                                               (draw-text* stream string 20 40))))
                t))
         (string-of (&rest codes)
           (map 'string #'code-char codes)))
    (is (eq nil (embedded-p "Latin")))
    (is (eq nil (embedded-p (string-of 228 233 223))))
    (is (eq t (embedded-p (string-of 97 955 98))))
    (is (equal '() (document-warnings
                    :pdf (lambda (stream)
                           (draw-text* stream (string-of 97 955 98) 20 40)))))
    (is (eq nil (embedded-p (string-of 97 #x4E00))))
    (is (= 1 (length (document-warnings
                      :pdf (lambda (stream)
                             (draw-text* stream (string-of 97 #x4E00) 20 40))))))
    (let ((mcclim-truetype:*families/faces* '()))
      (is (eq nil (embedded-p (string-of 97 955))))
      (is (= 1 (length (document-warnings
                        :pdf (lambda (stream)
                               (draw-text* stream (string-of 97 955) 20 40)))))))))

(test ledger.documents.embedding-permission
  "The field fsType of a font decides whether it may be embedded."
  (flet ((font-file (type)
           (let ((data (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0)))
             (replace data '(0 1 0 0 0 1) :start1 0)
             (replace data '(#x4F #x53 #x2F #x32 0 0 0 0 0 0 0 32) :start1 12)
             (setf (aref data 40) (ldb (byte 8 8) type)
                   (aref data 41) (ldb (byte 8 0) type))
             data)))
    (is-true (clim-pdf::font-embeddable-p (font-file 0)))
    (is-true (clim-pdf::font-embeddable-p (font-file 4)))
    (is-true (clim-pdf::font-embeddable-p (font-file 8)))
    (is (not (clim-pdf::font-embeddable-p (font-file 2))))
    (is (not (clim-pdf::font-embeddable-p (font-file #x200))))))
