(cl:in-package #:clim-properties)

(defmacro records-only-recording ((stream) &body body)
  `(with-output-recording-options (,stream :record t :draw nil)
     ,@body))

(defun records-keep-size (stream)
  "Cancel the layout that a history larger than the canvas asks for. It would
replace the raster image and shift the stream's origin."
  (setf (climi::needs-layout-p stream) nil))

(defun records-clear-canvas (stream)
  (with-output-recording-options (stream :record nil :draw t)
    (medium-clear-area stream 0 0 +canvas-size+ +canvas-size+)))

(defun records-replayed-image (record-output &optional (before-replay #'identity))
  "Record what RECORD-OUTPUT does to a stream without drawing it, call
BEFORE-REPLAY on the stream, and return the image its history replays to."
  (with-raster-image (stream)
    (records-only-recording (stream)
      (funcall record-output stream))
    (funcall before-replay stream)
    (records-keep-size stream)
    (stream-replay stream)))

;;; Replay

(defun records-arc-p (operation)
  (and (eq (first operation) :draw-ellipse)
       (seventh (second operation))))

(defparameter *records-stray-pixels* 8
  "How many antialiased pixels of a shape may change shade when the same shape
reaches the renderer in other numbers.")

(defun records-shows-scene-p (image scene)
  "Exact except for arcs. Their records keep the end angle above the start angle,
which changes where the renderer splits the arc and its dashes."
  (let ((arcs (count-if #'records-arc-p (second scene))))
    (<= (image-diff-count image (render-scene scene) :tolerance (if (zerop arcs) 0 64))
        (* *records-stray-pixels* arcs))))

(defproperty records.replay-equals-drawing
    ((scene (gen-scene)))
    (:suite :mcclim.properties.records :cost :heavy)
  (holds (records-shows-scene-p
          (records-replayed-image (lambda (stream) (draw-scene stream scene))) scene)))

(defproperty records.replay-restores-cleared-canvas
    ((scene (gen-scene)))
    (:suite :mcclim.properties.records :cost :heavy)
  (let ((image (with-raster-image (stream)
                 (records-only-recording (stream)
                   (draw-scene stream scene))
                 (draw-scene stream scene)
                 (records-clear-canvas stream)
                 (records-keep-size stream)
                 (stream-replay stream))))
    (holds (records-shows-scene-p image scene))))

(defproperty records.recording-stream-draws
    ((scene (gen-scene)))
    (:suite :mcclim.properties.records :cost :heavy)
  (let ((image (with-raster-image (stream)
                 (with-output-recording-options (stream :record t :draw t)
                   (draw-scene stream scene)
                   (records-keep-size stream)
                   (finish-output stream)))))
    (holds (records-shows-scene-p image scene))))

(defun gen-records-movable-scene ()
  "Scenes clipped, if at all, to a rectangle inside the canvas."
  (generator (map (lambda (scene clipping-region)
                    (list :scene (second scene) (third scene) clipping-region))
                  (gen-scene)
                  (frequency (1 nil)
                             (1 (tuple :rect (gen-integer-in 0 40) (gen-integer-in 0 40)
                                       (gen-integer-in 1 24) (gen-integer-in 1 24)))))))

(defproperty records.moved-history-replays-translated
    ((scene (gen-records-movable-scene))
     (dx (gen-integer-in -16 16)) (dy (gen-integer-in -16 16)))
    (:suite :mcclim.properties.records :cost :heavy)
  "Moving turns integer and rational coordinates into double floats."
  (let ((translated (with-raster-image (stream)
                      (with-translation (stream dx dy)
                        (draw-scene stream scene))))
        (moved (records-replayed-image
                (lambda (stream) (draw-scene stream scene))
                (lambda (stream)
                  (let ((history (stream-output-history stream)))
                    (multiple-value-bind (x y) (output-record-position history)
                      (setf (output-record-position history)
                            (values (+ x dx) (+ y dy)))))))))
    (holds (<= (image-diff-count translated moved :tolerance 2)
               (* *records-stray-pixels* (length (second scene)))))))

(defun records-count-differences (a b test)
  "The number of pixels that satisfy TEST, a function of column and row, and differ."
  (loop for y below +canvas-size+
        sum (loop for x below +canvas-size+
                  count (and (funcall test x y)
                             (/= (pixel a x y) (pixel b x y))))))

(defun records-region-replay (scene region)
  "The images of a blank canvas, of a full replay and of a replay limited to REGION."
  (flet ((replayed (region)
           (with-raster-image (stream)
             (records-only-recording (stream)
               (draw-scene stream scene))
             (records-keep-size stream)
             (when region
               (stream-replay stream region)))))
    (values (replayed nil) (replayed +everywhere+) (replayed (realize region)))))

(defproperty records.region-replay-stays-inside
    ((scene (gen-scene)) (region (gen-canvas-rectangle)))
    (:suite :mcclim.properties.records :cost :heavy)
  (multiple-value-bind (blank full limited) (records-region-replay scene region)
    (declare (ignore full))
    (destructuring-bind (left top width height) (rest region)
      (holds (zerop (records-count-differences
                     blank limited
                     (lambda (x y)
                       (not (and (<= left x (+ left width))
                                 (<= top y (+ top height)))))))))))

(defun gen-records-bounded-scene ()
  "Scenes without a clipping region, because the raster backend paints one pixel
beyond it."
  (generator (map (lambda (scene)
                    (list :scene (second scene) (third scene) nil))
                  (gen-scene))))

(defproperty records.region-replay-is-complete
    ((scene (gen-records-bounded-scene)) (region (gen-canvas-rectangle)))
    (:suite :mcclim.properties.records :cost :heavy)
  (multiple-value-bind (blank full limited) (records-region-replay scene region)
    (declare (ignore blank))
    (destructuring-bind (left top width height) (rest region)
      (holds (zerop (records-count-differences
                     full limited
                     (lambda (x y)
                       (and (<= left x (+ left width -1))
                            (<= top y (+ top height -1))))))))))

(defun records-check-bounds (operation &key (transformation +identity-transformation+))
  "OPERATION, a descriptor or a function of a stream, leaves the pixels alone that
its record's rectangle does not touch."
  (let ((edges nil))
    (labels ((draw (stream)
               (with-drawing-options (stream :transformation transformation)
                 (if (functionp operation)
                     (funcall operation stream)
                     (draw-op stream operation))))
             (image (visible)
               (with-raster-image (stream)
                 (let ((record (with-output-to-output-record (stream)
                                 (draw stream))))
                   (setf edges (records-edges record))
                   (when visible
                     (draw stream))))))
      (let ((blank (image nil))
            (drawn (image t)))
        (destructuring-bind (x1 y1 x2 y2) edges
          (holds (zerop (records-count-differences
                         blank drawn
                         (lambda (x y)
                           (or (<= (1+ x) x1) (<= x2 x) (<= (1+ y) y1) (<= y2 y)))))))))))

(defun records-check-line-bounds (line thickness cap)
  (records-check-bounds
   `(:draw-line ,line (:rgb 0 0 0) (:line-style ,thickness ,cap :miter nil))))

(defproperty records.arc-stays-in-bounds
    ((ellipse (gen-canvas-ellipse)) (filled (gen-boolean)))
    (:suite :mcclim.properties.records :cost :heavy)
  (records-check-bounds
   `(:draw-ellipse ,ellipse ,filled (:rgb 0 0 0) (:line-style 1 :butt :miter nil))))

(defproperty records.transformed-arc-stays-in-bounds
    ((ellipse (gen-canvas-ellipse)) (filled (gen-boolean))
     (sx (gen-member 1 2 1/2 -1 -2)) (sy (gen-member 1 2 1/2 -1 -2)))
    (:suite :mcclim.properties.records :cost :heavy)
  (records-check-bounds
   `(:draw-ellipse ,ellipse ,filled (:rgb 0 0 0) (:line-style 1 :butt :miter nil))
   :transformation (make-scaling-transformation* sx sy (/ +canvas-size+ 2)
                                                 (/ +canvas-size+ 2))))

(defproperty records.line-stays-in-bounds
    ((line (gen-line :coordinate #'gen-canvas-coordinate)) (thickness (gen-integer-in 1 6))
     (cap (gen-member :butt :round)))
    (:suite :mcclim.properties.records :cost :heavy)
  (records-check-line-bounds line thickness cap))

(defproperty records.square-cap-stays-in-bounds
    ((line (gen-line :coordinate #'gen-canvas-coordinate)) (thickness (gen-integer-in 1 6)))
    (:suite :mcclim.properties.records :cost :heavy)
  (records-check-line-bounds line thickness :square))

(defproperty records.outline-stays-in-bounds
    ((shape (gen-member :lines :open :closed :arc))
     (points (tuple (gen-canvas-coordinate) (gen-canvas-coordinate)
                    (gen-canvas-coordinate) (gen-canvas-coordinate)
                    (gen-canvas-coordinate) (gen-canvas-coordinate)
                    (gen-canvas-coordinate) (gen-canvas-coordinate)))
     (thickness (gen-integer-in 1 6))
     (cap (gen-member :butt :round :square)) (joint (gen-member :miter :bevel :round))
     (dashes (gen-boolean)))
    (:suite :mcclim.properties.records :cost :heavy)
  (let ((line-style (make-line-style :thickness thickness :cap-shape cap
                                     :joint-shape joint :dashes dashes)))
    (classify (list shape cap))
    (records-check-bounds
     (lambda (stream)
       (ecase shape
         (:lines (draw-lines* stream points :line-style line-style))
         ((:open :closed)
          (draw-polygon* stream points :closed (eq shape :closed) :filled nil
                                       :line-style line-style))
         (:arc
          (destructuring-bind (cx cy rx ry start extent . others) points
            (declare (ignore others))
            (draw-ellipse* stream cx cy (1+ (abs rx)) 0 0 (1+ (abs ry))
                           :start-angle (/ (abs start) 12)
                           :end-angle (/ (+ (abs start) 1 (abs extent)) 12)
                           :filled nil :line-style line-style))))))))

(defproperty records.clipped-output-keeps-bounds
    ((shape (tuple :rect (gen-integer-in -96 96) (gen-integer-in -96 96)
                   (gen-integer-in 1 96) (gen-integer-in 1 96)))
     (clip (tuple :rect (gen-integer-in -96 96) (gen-integer-in -96 96)
                  (gen-integer-in 1 96) (gen-integer-in 1 96))))
    (:suite :mcclim.properties.records)
  (with-raster-image (stream)
    (records-only-recording (stream)
      (with-drawing-options (stream :clipping-region (realize clip))
        (draw-op stream (list :draw-rectangle shape t '(:rgb 0 0 0)
                              '(:line-style 1 :butt :miter nil)))))
    (destructuring-bind (x1 y1 x2 y2)
        (records-edges (elt (output-record-children (stream-output-history stream)) 0))
      (destructuring-bind ((sx sy sw sh) (cx cy cw ch)) (list (rest shape) (rest clip))
        (let ((left (max sx cx)) (top (max sy cy))
              (right (min (+ sx sw) (+ cx cw))) (bottom (min (+ sy sh) (+ cy ch))))
          (when (and (< left right) (< top bottom))
            (classify :visible)
            (holds (<= x1 left right x2))
            (holds (<= y1 top bottom y2))))))))

;;; Erasing. Each operation gets a record of its own, so that its index in the
;;; scene finds it.

(defun gen-records-cell-operation ()
  "A filled opaque shape with corners at (2 2) and (13 13) at most."
  (generator
   (map (lambda (x y width height ink kind)
          (let ((line-style '(:line-style 1 :butt :miter nil)))
            (ecase kind
              (:rectangle
               (list :draw-rectangle (list :rect x y width height) t ink line-style))
              (:triangle
               (list :draw-polygon
                     (list :polygon (list x y) (list (+ x width) y) (list x (+ y height)))
                     t ink line-style))
              (:ellipse
               (list :draw-ellipse
                     (list :ellipse (+ x (/ width 2)) (+ y (/ height 2))
                           (/ width 2) 0 0 (/ height 2) nil nil)
                     t ink line-style)))))
        (gen-integer-in 2 7) (gen-integer-in 2 7) (gen-integer-in 1 6) (gen-integer-in 1 6)
        (gen-ink) (gen-member :rectangle :triangle :ellipse))))

(defun records-draw-cells (stream operations &key except)
  "Draw each operation in its own 16 by 16 cell and return their records."
  (loop for operation in operations
        for index from 0
        for (row column) = (multiple-value-list (floor index 4))
        unless (eql index except)
          collect (with-new-output-record (stream)
                    (with-translation (stream (* 16 column) (* 16 row))
                      (draw-op stream operation)))))

(defproperty records.erase-removes-one-shape
    ((operations (list (gen-records-cell-operation) :min-length 1 :max-length 16))
     (index (gen-integer-in 0 15)))
    (:suite :mcclim.properties.records :cost :heavy)
  (let* ((index (mod index (length operations)))
         (records '())
         (erased (records-replayed-image
                  (lambda (stream)
                    (setf records (records-draw-cells stream operations)))
                  (lambda (stream)
                    (erase-output-record (nth index records) stream)))))
    (holds (null (output-record-parent (nth index records))))
    (holds (images-equal erased
                         (records-replayed-image
                          (lambda (stream)
                            (records-draw-cells stream operations :except index)))))))

(defproperty records.erase-checks-membership
    ((operations (list (gen-records-cell-operation) :max-length 16))
     (foreign (gen-records-cell-operation)))
    (:suite :mcclim.properties.records :cost :heavy)
  (with-raster-image (stream)
    (records-only-recording (stream)
      (records-draw-cells stream operations))
    (let ((history (records-inserted-children (stream-output-history stream)))
          (record (with-output-to-output-record (stream)
                    (draw-op stream foreign))))
      (holds (records-signals-error-p (lambda () (erase-output-record record stream))))
      (erase-output-record record stream nil)
      (holds (equal (records-inserted-children (stream-output-history stream)) history)))))

;;; WITH-OUTPUT-TO-OUTPUT-RECORD

(defun records-stream-state (stream)
  (list :cursor (multiple-value-list (stream-cursor-position stream))
        :ink (medium-ink stream)
        :transformation (multiple-value-list
                         (climi::get-transformation (medium-transformation stream)))
        :clipping-region (medium-clipping-region stream)
        :line-style (medium-line-style stream)
        :text-style (medium-text-style stream)
        :recording (stream-recording-p stream)
        :drawing (stream-drawing-p stream)))

(defun records-text-records (record)
  "The text records below RECORD in the order they were added."
  (if (text-displayed-output-record-p record)
      (list record)
      (alexandria:mappend #'records-text-records (records-inserted-children record))))

(defun records-text-strings (record)
  (mapcar #'text-displayed-output-record-string (records-text-records record)))

(defproperty records.moved-record-takes-its-ink-along
    ((kind (gen-member :color :translucent :flipping :foreground :pattern :tile))
     (x (gen-integer-in 0 20)) (y (gen-integer-in 0 20))
     (dx (gen-integer-in -9 9)) (dy (gen-integer-in -9 9)) (text (gen-boolean)))
    (:suite :mcclim.properties.records)
  (let* ((pattern (make-pattern #2A((0 1 1 0 1) (1 1 0 0 0) (0 0 1 1 1)) (list +red+ +blue+)))
         (ink (ecase kind
                (:color +red+)
                (:translucent (compose-in +blue+ (make-opacity 1/2)))
                (:flipping +flipping-ink+)
                (:foreground +foreground-ink+)
                (:pattern (transform-region (make-translation-transformation x y) pattern))
                (:tile (make-rectangular-tile pattern 5 3)))))
    (flet ((draw (stream ink)
             (if text
                 (draw-text* stream "Wj" x (+ y 12) :ink ink)
                 (draw-rectangle* stream x y (+ x 20) (+ y 15) :ink ink))))
      (let ((moved (with-raster-image (stream)
                     (let ((record (with-output-to-output-record (stream) (draw stream ink))))
                       (setf (output-record-position record)
                             (multiple-value-bind (left top) (output-record-position record)
                               (values (+ left dx) (+ top dy))))
                       (replay-output-record record stream))))
            (drawn (with-raster-image (stream)
                     (with-translation (stream dx dy)
                       (draw stream (transform-region (make-translation-transformation dx dy)
                                                      ink))))))
        (holds (zerop (image-diff-count moved drawn)))))))

(defproperty records.output-to-record-leaves-stream-alone
    ((scene (gen-scene)) (before (gen-ascii-string)) (inside (gen-ascii-string))
     (ink (gen-ink)) (text-style (gen-text-style)) (dx (gen-records-coordinate)))
    (:suite :mcclim.properties.records :cost :heavy)
  (let ((ink (realize ink)))
    (flet ((run (divert)
             (let ((result nil))
               (with-raster-image (stream)
                 (records-only-recording (stream)
                   (with-drawing-options (stream :ink ink
                                                 :text-style (realize text-style)
                                                 :transformation
                                                 (make-translation-transformation dx 0))
                     (write-string before stream)
                     (when divert
                       (let ((record (with-output-to-output-record (stream)
                                       (holds (equal (multiple-value-list
                                                      (stream-cursor-position stream))
                                                     '(0 0)))
                                       (write-string inside stream)
                                       (draw-scene stream scene))))
                         (holds (null (output-record-parent record)))
                         (holds (equal (apply #'concatenate 'string
                                              (records-text-strings record))
                                       inside))))
                     (stream-close-text-output-record stream)
                     (let ((history (stream-output-history stream)))
                       (holds (eq (stream-current-output-record stream) history))
                       (setf result (list (records-stream-state stream)
                                          (output-record-count history)
                                          (records-edges history)
                                          (records-text-strings history)))))))
               result)))
      (holds (equalp (run t) (run nil))))))

;;; The cursor of the stream around diverted output

(defun cursor-places (stream)
  (let ((cursor (stream-text-cursor stream)))
    (list (cursor-visibility cursor)
          (multiple-value-list (cursor-position cursor))
          (multiple-value-list (climi::cursor-offset cursor))
          (multiple-value-list (climi::cursor-extent cursor))
          (climi::cursor-line-size cursor)
          (climi::cursor-used-line cursor)
          (climi::cursor-line-texts cursor)
          (climi::cursor-first-baseline cursor)
          (climi::stream-text-margins stream)
          (multiple-value-list (bounding-rectangle* (climi::stream-page-region stream))))))

(defun change-cursor-place (stream place value)
  (let ((cursor (stream-text-cursor stream)))
    (ecase place
      (:visibility (setf (cursor-visibility cursor) (if (evenp value) :off nil)))
      (:position (setf (cursor-position cursor) (values value (1+ value))))
      (:offset (setf (climi::cursor-offset cursor) (values value (1+ value))))
      (:extent (setf (climi::cursor-extent cursor) (values value (1+ value))))
      (:line-size (setf (climi::cursor-line-size cursor) value))
      (:used-line (setf (climi::cursor-used-line cursor) value))
      (:line-texts (setf (climi::cursor-line-texts cursor) (list value)))
      (:first-baseline (setf (climi::cursor-first-baseline cursor) value))
      (:margins (setf (climi::stream-text-margins stream) `(:left (:absolute ,value)))))))

(defun gen-cursor-changes ()
  (generator (list (tuple (gen-member :visibility :position :offset :extent :line-size :used-line
                                      :line-texts :first-baseline :margins)
                          (gen-integer-in 1 9)))))

(defproperty records.diverted-output-leaves-every-place-of-the-cursor
    ((before (gen-cursor-changes)) (inside (gen-cursor-changes)) (thrown (gen-boolean)))
    (:suite :mcclim.properties.records)
  (with-raster-image (stream)
    (records-only-recording (stream)
      (flet ((change (changes)
               (loop for (place value) in changes
                     do (change-cursor-place stream place value))))
        (change before)
        (let ((places (cursor-places stream)))
          (catch 'leave
            (with-output-to-output-record (stream)
              (change inside)
              (when thrown (throw 'leave nil))))
          (holds (equal places (cursor-places stream))))))))

(defproperty records.a-saved-cursor-is-read-once
    ((changes (gen-cursor-changes)))
    (:suite :mcclim.properties.records)
  (with-raster-image (stream)
    (let ((places (cursor-places stream)) (reads 0))
      (climi::with-cursor-off ((progn (incf reads) (stream-text-cursor stream)))
        (loop for (place value) in changes
              unless (member place '(:used-line :margins))
                do (change-cursor-place stream place value)))
      (holds (= 1 reads))
      (holds (equal places (cursor-places stream))))))

;;; The page of a stream

(defun gen-page-margins ()
  "Margins for some edges. None is in lines: a line is as long as the page that is computed."
  (generator (list (tuple (gen-member :left :top :right :bottom) (gen-member :absolute :relative)
                          (frequency (1 (gen-integer-in 0 6))
                                     (1 (gen-member '(1 :character) '(2 :character))))))))

(defun gen-page-steps ()
  "Margins to set, :AGAIN for those that are set, a text size, or a region of the sheet."
  (generator (list (frequency
                    (3 (tuple :margins (gen-page-margins)))
                    (3 (gen-member '(:again)))
                    (2 (tuple :size (gen-integer-in 6 20)))
                    (2 (tuple :region (frequency (1 (gen-integer-in 20 60))
                                                 (1 (gen-member :everywhere)))))))))

(defun page-edges (stream)
  (multiple-value-list (bounding-rectangle* (climi::stream-page-region stream))))

(defun page-edges-computed-anew (stream)
  (setf (climi::layout-last-viewport (climi::stream-page-layout stream)) +nowhere+)
  (page-edges stream))

(defun call-with-sheet-region (function region)
  (sb-int:encapsulate 'climi::page-sheet-region 'page-steps
                      (lambda (original sheet)
                        (declare (ignore original sheet))
                        (funcall region)))
  (unwind-protect (funcall function)
    (sb-int:unencapsulate 'climi::page-sheet-region 'page-steps)))

(defproperty records.margins-set-the-page-of-the-moment
    ((steps (gen-page-steps)))
    (:suite :mcclim.properties.records)
  (with-raster-image (stream)
    (let ((region (make-rectangle* 0 0 40 30)))
      (call-with-sheet-region
       (lambda ()
         (loop for (kind value) in steps
               do (ecase kind
                    (:margins (setf (climi::stream-text-margins stream)
                                    (loop for (edge from space) in value
                                          append (list edge (list from space)))))
                    (:again (setf (climi::stream-text-margins stream)
                                  (climi::stream-text-margins stream)))
                    (:size (setf (medium-text-style stream) (make-text-style :fix :roman value)))
                    (:region (setf region (if (eq value :everywhere)
                                              +everywhere+
                                              (make-rectangle* 0 0 value (* 2 value))))))
                  (when (member kind '(:margins :again))
                    (let ((edges (page-edges stream)))
                      (holds (equalp edges (page-edges-computed-anew stream)))))))
       (lambda () region)))))

;;; Text records

(defun gen-records-text ()
  "A list of strings, characters and :FINISH, which ends the current record."
  (generator
   (list (frequency
          (4 (gen-string-of (cons #\Newline *ascii-characters*)))
          (2 (gen-string-of (list #\a #\Newline)))
          (2 (map (lambda (character) (string character))
                  (gen-member #\a #\Newline #\Space)))
          (1 (gen-member :finish))))))

(defun records-write-text (stream pieces)
  (dolist (piece pieces)
    (cond ((eq piece :finish) (finish-output stream))
          ((= (length piece) 1) (write-char (char piece 0) stream))
          (t (write-string piece stream))))
  (finish-output stream))

(defproperty records.text-records-hold-the-text
    ((pieces (gen-records-text)))
    (:suite :mcclim.properties.records :cost :heavy)
  (let ((text (apply #'concatenate 'string (remove :finish pieces)))
        (position 0)
        (strings '()))
    (with-raster-image (stream)
      (records-only-recording (stream)
        (records-write-text stream pieces))
      (setf strings (records-text-strings (stream-output-history stream))))
    (classify (min 3 (count #\Newline text)))
    (flet ((skip-newlines ()
             (setf position (or (position #\Newline text :start position :test #'char/=)
                                (length text)))))
      (dolist (string strings)
        (holds (not (find #\Newline string)))
        (when (plusp (length string))
          (skip-newlines)
          (let ((end (min (length text) (+ position (length string)))))
            (holds (string= string (subseq text position end)))
            (setf position end))))
      (skip-newlines)
      (holds (= position (length text))))))

(defproperty records.text-replay-equals-drawing
    ((text (gen-ascii-string)))
    (:suite :mcclim.properties.records :cost :heavy)
  (holds (images-equal
          (with-raster-image (stream)
            (write-string text stream))
          (records-replayed-image (lambda (stream) (write-string text stream))))))

(defproperty records.character-output-obeys-recording
    ((text (gen-ascii-string)) (last (gen-member #\X #\y #\Space)))
    (:suite :mcclim.properties.records :cost :heavy)
  (with-raster-image (stream)
    (records-only-recording (stream)
      (with-end-of-line-action (stream :allow)
        (let* ((style (medium-merged-text-style stream))
               (height (text-style-height style stream))
               (baseline (text-style-ascent style stream)))
          (flet ((emit (char)
                   (stream-add-character-output stream char style
                                                (stream-character-width stream char)
                                                height baseline)))
            (map nil #'emit text)
            (emit last)
            (setf (stream-recording-p stream) nil)
            (holds (not (stream-recording-p stream)))
            (holds (null (climi::stream-current-text-output-record stream)))
            (emit #\!)
            (setf (stream-recording-p stream) t)
            (holds (stream-recording-p stream))
            (emit last)
            (stream-close-text-output-record stream)
            (let ((history (stream-output-history stream)))
              (holds (equal (list (concatenate 'string text (string last)) (string last))
                            (records-text-strings history)))
              (holds (= (stream-baseline stream)
                        (output-record-baseline (car (last (records-text-records history)))))))))))))

(defproperty records.page-corners-and-baseline
    ((right (gen-boolean)) (down (gen-boolean)) (vertical (gen-boolean))
     (width (gen-integer-in 10 40)) (height (gen-integer-in 10 40)))
    (:suite :mcclim.properties.records)
  (with-raster-image (stream)
    (let ((horizontal-direction (if right :left-to-right :right-to-left))
          (vertical-direction (if down :top-to-bottom :bottom-to-top))
          (x (+ 2 width)) (y (+ 3 height)))
      (setf (climi::stream-text-margins stream)
            `(:left (:absolute 2) :right (:absolute ,x) :top (:absolute 3) :bottom (:absolute ,y))
            (climi::stream-line-direction stream) (if vertical vertical-direction horizontal-direction)
            (climi::stream-page-direction stream) (if vertical horizontal-direction vertical-direction))
      (holds (= width (stream-line-width stream)))
      (multiple-value-bind (fx fy) (stream-cursor-final-position stream)
        (holds (= fx (if right x 2)))
        (holds (= fy (if down y 3))))
      (setf (climi::cursor-offset (stream-text-cursor stream)) (values 1 2)
            (stream-baseline stream) 7)
      (holds (= 7 (stream-baseline stream)))
      (multiple-value-bind (bx by) (climi::cursor-offset (stream-text-cursor stream))
        (holds (= bx (if vertical 7 1)))
        (holds (= by (if vertical 2 7)))))))

(defproperty records.wrapped-replay-is-drawing-the-design
    ((x (gen-integer-in 2 15)) (y (gen-integer-in 2 15))
     (dx (gen-integer-in 1 8)) (dy (gen-integer-in 1 8)))
    (:suite :mcclim.properties.records :cost :heavy)
  (let ((record nil))
    (with-raster-image (stream)
      (records-only-recording (stream)
        (let* ((wrapper (make-instance 'standard-encapsulating-stream :stream stream))
               (outer wrapper)
               (style (make-text-style :fix :bold :normal)))
          (holds (not (stream-redisplaying-p wrapper)))
          (let ((empty (make-instance 'basic-output-record)))
            (highlight-output-record-tree empty stream :highlight)
            (holds (zerop (output-record-count (stream-output-history stream)))))
          (with-text-style (wrapper style)
            (holds (eq wrapper outer))
            (holds (eq :bold (text-style-face (medium-text-style stream))))
            (setf record
                  (with-new-output-record (wrapper 'standard-sequence-output-record group)
                    (holds (eq wrapper outer))
                    (holds (eq group (stream-current-output-record stream)))
                    (draw-rectangle* wrapper x y (+ x 8) (+ y 5) :ink +blue+))))
          (holds (eq (output-record-parent record) (stream-output-history stream)))
          (holds (= 1 (output-record-count record))))))
    (let ((expected (with-raster-image (stream)
                      (draw-rectangle* stream (+ x dx) (+ y dy) (+ x dx 8) (+ y dy 5)
                                       :ink +blue+))))
      (holds (images-equal expected
                           (with-raster-image (stream)
                             (let ((wrapper (make-instance 'standard-encapsulating-stream
                                                           :stream stream)))
                               (replay-output-record record wrapper +everywhere+ dx dy)))))
      (holds (images-equal expected
                           (with-raster-image (stream)
                             (draw-design stream record
                                          :transformation (make-translation-transformation dx dy))))))))

(defproperty records.pixmap-copy-bypasses-history
    ((width (gen-integer-in 2 20)) (height (gen-integer-in 2 20)))
    (:suite :mcclim.properties.records :cost :heavy)
  (with-raster-image (stream)
    (let* ((medium (make-instance 'climi::output-copying-context-medium
                                  :port (port stream) :stream stream))
           (recorded (allocate-pixmap medium width height))
           (pixmap (allocate-pixmap stream width height)))
      (unwind-protect
           (records-only-recording (stream)
             (dolist (map (list recorded pixmap))
               (holds (>= (pixmap-width map) width))
               (holds (>= (pixmap-height map) height))
               (holds (= 32 (pixmap-depth map))))
             (copy-to-pixmap stream 0 0 width height pixmap)
             (holds (eq pixmap (copy-from-pixmap pixmap 0 0 width height stream 3 4)))
             (holds (stream-recording-p stream))
             (holds (not (stream-drawing-p stream)))
             (holds (zerop (output-record-count (stream-output-history stream)))))
        (deallocate-pixmap pixmap)
        (deallocate-pixmap recorded)))))

;;; Without recording

(defproperty records.disabled-recording-keeps-history
    ((scene (gen-scene)))
    (:suite :mcclim.properties.records :cost :heavy)
  (with-raster-image (stream)
    (with-output-recording-options (stream :record nil :draw t)
      (draw-scene stream scene)
      (finish-output stream))
    (holds (zerop (output-record-count (stream-output-history stream))))))

(defproperty records.disabled-recording-keeps-text-out
    ((pieces (gen-records-text)))
    (:suite :mcclim.properties.records :cost :heavy)
  (with-raster-image (stream)
    (with-output-recording-options (stream :record nil :draw t)
      (records-write-text stream pieces))
    (holds (null (records-text-strings (stream-output-history stream))))))

(defproperty records.switched-recording-keeps-its-text
    ((pieces (list (tuple :text (gen-boolean) (gen-string-of (list #\a #\b #\Space #\Newline))))))
    (:suite :mcclim.properties.records :cost :heavy)
  "Only the text written while recording is on enters the history, and all of it
moves the cursor. Where a text record ends can change the width of the text, so
the run that records everything closes its records at the same places."
  (flet ((run (record-everything)
           (let ((result nil))
             (with-raster-image (stream)
               (with-output-recording-options (stream :record t :draw nil)
                 (with-end-of-line-action (stream :allow)
                   (loop for ((nil recordp string) (nil next-recordp)) on pieces
                         do (with-output-recording-options
                                (stream :record (or recordp record-everything) :draw nil)
                              (write-string string stream))
                            (when (and record-everything
                                       (not (and recordp next-recordp)))
                              (stream-close-text-output-record stream)))
                   (finish-output stream)
                   (setf result
                         (list (remove #\Newline
                                       (apply #'concatenate 'string
                                              (records-text-strings
                                               (stream-output-history stream))))
                               (multiple-value-list (stream-cursor-position stream)))))))
             result)))
    (destructuring-bind ((text cursor) (all-text all-cursor)) (list (run nil) (run t))
      (declare (ignore all-text))
      (holds (string= text
                      (remove #\Newline
                              (apply #'concatenate 'string
                                     (loop for (nil recordp string) in pieces
                                           when recordp collect string)))))
      (holds (equal cursor all-cursor)))))

(defproperty records.offset-replay-is-complete
    ((kind (gen-member :sequence :tree :table))
     (cells (list (gen-records-cell-operation) :min-length 1 :max-length 16))
     (dx (gen-integer-in -48 48)) (dy (gen-integer-in -48 48)))
    (:suite :mcclim.properties.records :cost :heavy)
  "A replay with offsets that is limited to the canvas draws all that is on it."
  (flet ((replayed (region)
           (with-raster-image (stream)
             (let ((record
                     (with-output-to-output-record
                         (stream (if (eq kind :tree)
                                     'standard-tree-output-record
                                     'standard-sequence-output-record))
                       (if (eq kind :table)
                           (formatting-table (stream)
                             (loop for row on cells by (lambda (cells) (nthcdr 4 cells))
                                   do (formatting-row (stream)
                                        (loop for operation in row
                                              repeat 4
                                              do (formatting-cell (stream)
                                                   (draw-op stream operation))))))
                           (records-draw-cells stream cells)))))
               (replay-output-record record stream region dx dy)))))
    (holds (images-equal (replayed (make-rectangle* 0 0 +canvas-size+ +canvas-size+))
                         (replayed +everywhere+)))))

;;; Unions of areas

(defun gen-records-areas ()
  (generator (list (frequency (2 (gen-drawing-area)) (1 (gen-canvas-rectangle)))
                   :min-length 2 :max-length 4)))

(defun records-draw-union (stream areas opacity)
  (draw-design stream (make-instance 'climi::standard-region-union
                                     :regions (mapcar #'realize areas))
               :ink (compose-in +red+ (make-opacity opacity))))

(defun records-of (stream)
  (let ((records '()))
    (map-over-output-records (lambda (record) (push record records))
                             (stream-output-history stream))
    records))

(defproperty records.union.is-one-record
    ((areas (gen-records-areas)) (opacity (gen-member 1 1/2))
     (dx (gen-integer-in -16 16)) (dy (gen-integer-in -16 16)))
    (:suite :mcclim.properties.records :cost :heavy)
  (flet ((drawn (dx dy)
           (with-raster-image (stream)
             (with-output-recording-options (stream :record nil)
               (with-translation (stream dx dy)
                 (records-draw-union stream areas opacity)))))
         (replayed (dx dy)
           (records-replayed-image
            (lambda (stream) (records-draw-union stream areas opacity))
            (lambda (stream)
              (let ((records (records-of stream)))
                (holds (= 1 (length records)))
                (multiple-value-bind (x y) (output-record-position (first records))
                  (setf (output-record-position (first records))
                        (values (+ x dx) (+ y dy)))))))))
    (holds (images-equal (drawn 0 0) (replayed 0 0)))
    (holds (<= (image-diff-count (drawn dx dy) (replayed dx dy) :tolerance 2)
               (* *records-stray-pixels* (length areas))))))

(defproperty records.union.equal-if-the-members-are
    ((areas (gen-records-areas)) (other (gen-drawing-area)) (index (gen-integer-in 0 3)))
    (:suite :mcclim.properties.records)
  (flet ((record (areas)
           (let ((record nil))
             (records-replayed-image (lambda (stream) (records-draw-union stream areas 1))
                                     (lambda (stream)
                                       (setf record (first (records-of stream)))))
             record)))
    (let* ((place (mod index (length areas)))
           (changed (append (subseq areas 0 place) (list other) (nthcdr (1+ place) areas)))
           (record (record areas)))
      (holds (climi::output-record-equal record (record areas)))
      (holds (climi::match-output-records record :areas (mapcar #'realize areas)))
      (unless (region-equal (realize other) (realize (nth place areas)))
        (holds (not (climi::output-record-equal record (record changed))))))))

;;; The medium that records

(defun records-medium-state (medium)
  (list (medium-ink medium) (medium-line-style medium) (medium-text-style medium)
        (medium-transformation medium) (climi::medium-region medium)))

(defun records-change-medium (medium ink thickness size offset)
  (setf (medium-ink medium) (ecase ink
                              (:red +red+) (:blue +blue+) (:foreground +foreground-ink+))
        (medium-line-style medium) (make-line-style :thickness thickness)
        (medium-text-style medium) (make-text-style :serif :bold size)
        (medium-transformation medium) (make-translation-transformation offset (- offset))
        (climi::medium-region medium) (make-rectangle* 0 0 (+ 10 offset) 20)))

(defproperty records.changes-inside-a-record-stay-inside
    ((changes (list (tuple (gen-member :red :blue :foreground) (gen-integer-in 1 5)
                           (gen-integer-in 8 30) (gen-integer-in 0 50))
                    :min-length 1 :max-length 4)))
    (:suite :mcclim.properties.records)
  (with-raster-image (stream)
    (let ((seen '()))
      (labels ((state ()
                 (records-medium-state (sheet-medium stream)))
               (nest (changes)
                 (when changes
                   (let ((around (state)))
                     (with-output-recording-options (stream :record t :draw nil)
                       (let ((medium (sheet-medium stream)))
                         (holds (every #'eq around (state)))
                         (holds (not (member medium seen)))
                         (push medium seen)
                         (apply #'records-change-medium medium (first changes))
                         (nest (rest changes))))
                     (holds (every #'eq around (state)))))))
        (nest changes)
        (nest (reverse changes))))))
