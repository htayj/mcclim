(cl:in-package #:clim-properties)

(defun redisplay-check-records (session)
  (with-full-display (full session)
    (holds (redisplay-equal (redisplay-flat-records session)
                            (redisplay-flat-records full)))))

(defun redisplay-check-image (session)
  (with-full-display (full session)
    (let ((count (image-diff-count (redisplay-image (session-stream session))
                                   (redisplay-image (session-stream full)))))
      (holds (zerop count) "rows ~S" (session-rows session)))))

;;; Incremental redisplay equals full display

(defproperty redisplay.flow.records-match-full-display
    ((document (gen-redisplay-document :kinds *redisplay-flow-kinds*))
     (script (gen-redisplay-script :kinds *redisplay-flow-kinds*)))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (do-redisplay-steps (session ran document script)
    (redisplay-check-records session)))

(defproperty redisplay.flow.image-matches-full-display
    ((document (gen-redisplay-document :kinds *redisplay-flow-kinds*))
     (script (gen-redisplay-script :kinds *redisplay-flow-kinds*)))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (do-redisplay-steps (session ran document script)
    (redisplay-check-image session)))

(defproperty redisplay.flow.image-without-overlap-check
    ((document (gen-redisplay-document :kinds *redisplay-separate-kinds*))
     (script (gen-redisplay-script :kinds *redisplay-separate-kinds*)))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (do-redisplay-steps (session ran document script :check-overlapping nil)
    (redisplay-check-image session)))

(defproperty redisplay.table.records-match-full-display
    ((document (gen-redisplay-document :kinds '(:table :text)))
     (script (gen-redisplay-script :kinds '(:table :text))))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (do-redisplay-steps (session ran document script)
    (redisplay-check-records session)))

(defproperty redisplay.table.image-matches-full-display
    ((document (gen-redisplay-document :kinds '(:table :text)))
     (script (gen-redisplay-script :kinds '(:table :text))))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (do-redisplay-steps (session ran document script)
    (redisplay-check-image session)))

;;; Caching

(defproperty redisplay.only-changed-bodies-run
    ((document (gen-redisplay-document :kinds '(:text :rectangle :nested :table)))
     (script (gen-redisplay-script :kinds '(:text :rectangle :nested :table))))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (do-redisplay-steps (session ran document script)
    (let* ((old (redisplay-cached-parts (session-previous-rows session)))
           (expected (append (redisplay-uncached-parts (session-rows session))
                             (loop for part in (redisplay-cached-parts (session-rows session))
                                   unless (member part old :test #'equal)
                                     collect (first part)))))
      (classify (if (= (length ran) (length (redisplay-cached-parts (session-rows session))))
                    :all-run
                    :some-cached))
      (holds (null (set-exclusive-or ran expected :test #'equal))
             "ran ~S, expected ~S" ran expected)
      (holds (= (length ran) (length expected))))))

(defproperty redisplay.idempotent
    ((document (gen-redisplay-document :kinds '(:text :rectangle :overhang :nested :table)))
     (script (gen-redisplay-script :kinds '(:text :rectangle :overhang :nested :table))))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (do-redisplay-steps (session ran document script)
    (let* ((image (redisplay-image (session-stream session)))
           (records (redisplay-flat-records session))
           (ran-again (redisplay-update session)))
      (holds (null (set-exclusive-or ran-again
                                     (redisplay-uncached-parts (session-rows session))
                                     :test #'equal)))
      (holds (redisplay-equal records (redisplay-flat-records session)))
      (holds (images-equal image (redisplay-image (session-stream session)))))))

(defproperty redisplay.many-redisplays-without-a-change-move-nothing
    ((document (gen-redisplay-document :kinds '(:text :rectangle :overhang :nested :table)))
     (script (gen-redisplay-script :kinds '(:text :rectangle :overhang :nested :table))))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((session (redisplay-start port (realize document) (first *redisplay-sizes*))))
      (dolist (step (realize script))
        (redisplay-edit session step)
        (redisplay-update session))
      (let ((records (redisplay-flat-records session)))
        (dotimes (count 50)
          (redisplay-update session))
        (holds (redisplay-equal records (redisplay-flat-records session))
               "~S" (first-difference (redisplay-flat-records session) records)))
      (destroy-redisplay-stream (session-stream session)))))

;;; Fixed positions

(defun redisplay-fixed-rectangles (session)
  "The rectangles of the fixed rows by id, read from the caches of the document."
  (loop for (id kind) in (session-rows session)
        when (eq kind :fixed)
          collect (let ((record (climi::find-child-output-record
                                 (session-record session) nil 'updating-output-record
                                 :unique-id id :unique-id-test #'eql)))
                    (cons id (mapcar #'redisplay-round
                                     (multiple-value-list (bounding-rectangle* record)))))))

(defproperty redisplay.fixed.rows-stay
    ((document (gen-redisplay-document :kinds '(:fixed :rectangle :text)))
     (script (gen-redisplay-script :kinds '(:fixed :rectangle :text))))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (let ((before '()))
    (do-redisplay-steps (session ran document script)
      (let ((after (redisplay-fixed-rectangles session)))
        (loop for (id . rectangle) in after
              for old = (assoc id before)
              when (and old (not (member (list id) ran :test #'equal)))
                do (classify :kept)
                   (holds (redisplay-equal rectangle (rest old)) "row ~D" id))
        (setf before after)))))

;;; CLIM on Genera returns to where the cursor was after a fixed body when it last
;;; ran if the body is cached. A body that runs starts at the present cursor.
;;; genera/fixed.lisp holds the forms.
(defproperty redisplay.fixed.cursor-after-fixed-rows
    ((document (gen-redisplay-document :kinds '(:fixed :rectangle :text)))
     (script (gen-redisplay-script :kinds '(:fixed :rectangle :text))))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (do-redisplay-steps (session ran document script)
    (loop for (id expected found) in (session-fixed-cursors session)
          for cached = (not (member (list id) ran :test #'equal))
          for old = (third (assoc id (session-previous-fixed-cursors session)))
          do (classify (if cached :cached :ran))
             (holds (redisplay-equal found (if cached old expected)) "row ~D" id))))

(defproperty redisplay.fixed-last.records-match-full-display
    ((document (gen-redisplay-document :kinds '(:fixed :rectangle :text)))
     (script (gen-redisplay-script :kinds '(:fixed :rectangle :text))))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (let ((*redisplay-fixed-last* t))
    (do-redisplay-steps (session ran document script)
      (redisplay-check-records session))))

(defproperty redisplay.fixed-last.image-matches-full-display
    ((document (gen-redisplay-document :kinds '(:fixed :rectangle :text)))
     (script (gen-redisplay-script :kinds '(:fixed :rectangle :text))))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (let ((*redisplay-fixed-last* t))
    (do-redisplay-steps (session ran document script)
      (redisplay-check-image session))))

;;; Cursor

(defproperty redisplay.cursor-matches-full-display
    ((document (gen-redisplay-document :kinds '(:text :rectangle :overhang :nested :table)))
     (script (gen-redisplay-script :kinds '(:text :rectangle :overhang :nested :table))))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (do-redisplay-steps (session ran document script)
    (with-full-display (full session)
      (holds (redisplay-equal (mapcar #'redisplay-round (session-cursor session))
                              (mapcar #'redisplay-round (session-cursor full)))))))

(defproperty redisplay.stream-cursor-is-preserved
    ((document (gen-redisplay-document :kinds '(:text :rectangle :overhang :nested :table)))
     (script (gen-redisplay-script :kinds '(:text :rectangle :overhang :nested :table))))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (let ((before nil))
    (do-redisplay-steps (session ran document script)
      (let ((after (multiple-value-list (stream-cursor-position (session-stream session)))))
        (when before
          (holds (equal before after)))
        (setf before after)))))

;;; Glyphs

(defparameter *redisplay-letters* "aWwMmvyfjk")

(defun call-with-redisplay-text (function string)
  "Show STRING and call FUNCTION with the stream and a function that shows
another string by redisplay."
  (climi::with-port (port :raster :width 1 :height 1)
    (let* ((stream (make-redisplay-stream port '(64 64)))
           (record (updating-output (stream)
                     (updating-output (stream :unique-id :text :cache-value string
                                              :cache-test #'equal)
                       (with-drawing-options (stream :text-style *redisplay-text-style*)
                         (write-string string stream))))))
      (unwind-protect
           (funcall function stream
                    (lambda (new)
                      (setf string new)
                      (redisplay record stream)))
        (destroy-redisplay-stream stream)))))

(defproperty redisplay.text.replaced-text-is-erased
    ((string (gen-string-of *redisplay-letters*)))
    (:suite :mcclim.properties.redisplay)
  (call-with-redisplay-text
   (lambda (stream show)
     (funcall show "")
     (let* ((image (redisplay-image stream))
            (background (pixel image 63 63))
            (left-over (loop for y below (image-height image)
                             sum (loop for x below (image-width image)
                                       count (/= background (pixel image x y))))))
       (holds (zerop left-over))))
   string))

(defproperty redisplay.text.unchanged-text-looks-the-same
    ((string (gen-string-of *redisplay-letters*)))
    (:suite :mcclim.properties.redisplay)
  (call-with-redisplay-text
   (lambda (stream show)
     (let ((image (redisplay-image stream)))
       (funcall show string)
       (let ((changed (image-diff-count image (redisplay-image stream))))
         (holds (zerop changed)))))
   string))

(defun call-with-redisplay-tabs (function before kind)
  "Show BEFORE and a text with a tab behind it that does not change. Call FUNCTION with a
function for the places of all text, one that shows another BEFORE by redisplay and one for how
often the text with the tab was written."
  (climi::with-port (port :raster :width 1 :height 1)
    (let* ((runs 0)
           (stream (make-redisplay-stream port '(400 64)))
           (record
             (flet ((write-tabbed (stream)
                      (incf runs)
                      (format stream "b~Cc" #\Tab)))
               (updating-output (stream)
                 (updating-output (stream :unique-id :before :cache-value before
                                          :cache-test #'equal)
                   (write-string before stream))
                 (updating-output (stream :unique-id :after :cache-value t)
                   (ecase kind
                     (:text (write-tabbed stream))
                     (:nested
                      (write-string "d" stream)
                      (updating-output (stream :unique-id :inner :cache-value t)
                        (write-tabbed stream)))
                     (:presentation
                      (with-output-as-presentation (stream 1 'integer)
                        (write-tabbed stream)))
                     (:table
                      (formatting-table (stream)
                        (formatting-row (stream)
                          (formatting-cell (stream) (write-tabbed stream)))))))))))
      (unwind-protect
           (funcall function
                    (lambda ()
                      (mapcar (lambda (text)
                                (mapcar #'formatting-round
                                        (multiple-value-list (bounding-rectangle* text))))
                              (formatting-find-records #'formatting-text-record-p record)))
                    (lambda (new)
                      (setf before new)
                      (redisplay record stream))
                    (lambda () runs))
        (destroy-redisplay-stream stream)))))

(defproperty redisplay.text.a-tab-follows-the-text-before-it
    ((texts (list (gen-member "a" "abcd" "WWW" "abcdefghijk") :min-length 2 :max-length 4))
     (kind (gen-member :text :nested :presentation :table)))
    (:suite :mcclim.properties.redisplay)
  (classify kind)
  (call-with-redisplay-tabs
   (lambda (places show runs)
     (loop for (before text) on texts
           for runs-before = (funcall runs)
           while text
           do (funcall show text)
              (holds (equal (call-with-redisplay-tabs (lambda (places show runs)
                                                        (declare (ignore show runs))
                                                        (funcall places))
                                                      text kind)
                            (funcall places))
                     "~S after ~S" text before)
              (when (or (eq kind :table) (string= before text))
                (holds (= runs-before (funcall runs)) "it ran for ~S after ~S" text before))))
   (first texts) kind))

;;; The columns and rows that a repaint may touch

(defun redisplay-inside-p (rectangle column row)
  "The center of a pixel decides. A center on an edge belongs to the left and upper side."
  (destructuring-bind (x y width height) rectangle
    (and (< x (+ column 1/2)) (<= (+ column 1/2) (+ x width))
         (< y (+ row 1/2)) (<= (+ row 1/2) (+ y height)))))

(defun redisplay-draw-sample (stream kind)
  (ecase kind
    (:rectangle (draw-rectangle* stream 3 3 60 60 :ink +red+))
    (:ellipse (draw-ellipse* stream 32 32 27 5 -3 24 :ink +blue+))
    (:outline (draw-circle* stream 32 32 20 :filled nil :line-thickness 9))
    (:text (draw-text* stream "WMW" 4 44
                       :text-style (make-text-style :sans-serif :bold 32)))))

(defproperty redisplay.clip.paints-the-pixels-inside
    ((kind (gen-member :rectangle :ellipse :outline :text))
     (x (gen-integer-in 0 63)) (y (gen-integer-in 0 63))
     (width (gen-integer-in 1 64)) (height (gen-integer-in 1 64))
     (scale (gen-member 1 1/2 1/3)) (hole (gen-member nil t)))
    (:suite :mcclim.properties.redisplay)
  (let* ((outer (list (* scale x) (* scale y) width height))
         (inner (list (+ (* scale x) 1) (+ (* scale y) 1)
                      (max 0 (- width 2)) (max 0 (- height 2))))
         (region (flet ((region (rectangle)
                          (destructuring-bind (x y width height) rectangle
                            (make-rectangle* x y (+ x width) (+ y height)))))
                   (if hole
                       (region-difference (region outer) (region inner))
                       (region outer))))
         (open (with-raster-image (stream) (redisplay-draw-sample stream kind)))
         (blank (with-raster-image (stream) (finish-output stream)))
         (clipped (with-raster-image (stream)
                    (with-drawing-options (stream :clipping-region region)
                      (redisplay-draw-sample stream kind)))))
    (dotimes (row (image-height open))
      (dotimes (column (image-width open))
        (let ((inside (and (redisplay-inside-p outer column row)
                           (not (and hole (redisplay-inside-p inner column row))))))
          (holds (= (pixel clipped column row)
                    (pixel (if inside open blank) column row))
                 "column ~D, row ~D" column row))))))

(defparameter *redisplay-overhanging-letters* (format nil "aWJfj~C" (code-char #x301))
  "Some of these stick out of the space between the cursor positions around them.")

(defproperty redisplay.text.ink-stays-in-its-record
    ((string (gen-string-of *redisplay-overhanging-letters*))
     (family (gen-member :fix :serif :sans-serif)) (face (gen-member :roman :italic))
     (size (gen-integer-in 6 24)))
    (:suite :mcclim.properties.redisplay)
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((stream (make-redisplay-stream port '(1000 80))))
      (unwind-protect
           (with-drawing-options (stream :text-style (make-text-style family face size))
             (setf (stream-cursor-position stream) (values 40 20))
             (write-string string stream)
             (let* ((image (redisplay-image stream))
                    (background (pixel image 999 79)))
               (with-bounding-rectangle* (x1 y1 x2 y2) (stream-output-history stream)
                 (dotimes (row (image-height image))
                   (dotimes (column (image-width image))
                     (unless (= background (pixel image column row))
                       (holds (and (<= x1 column) (<= (1+ column) x2)
                                   (<= y1 row) (<= (1+ row) y2))
                              "column ~D, row ~D" column row)))))))
        (destroy-redisplay-stream stream)))))

;;; Bodies without a unique id

(defproperty redisplay.unnamed-bodies-are-cached
    ((values (list (gen-redisplay-value))))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (climi::with-port (port :raster :width 1 :height 1)
    (let* ((*redisplay-log* '())
           (stream (make-redisplay-stream port '(64 64)))
           (record (updating-output (stream)
                     (dolist (value values)
                       (updating-output (stream :cache-value value)
                         (redisplay-ran value)
                         (redisplay-draw-block stream value))))))
      (unwind-protect
           (progn
             (setf *redisplay-log* '())
             (redisplay record stream)
             (holds (null *redisplay-log*)))
        (destroy-redisplay-stream stream)))))

(defproperty redisplay.unnamed-bodies-are-numbered
    ((before (list (gen-redisplay-value))) (after (list (gen-redisplay-value))))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (climi::with-port (port :raster :width 1 :height 1)
    (let* ((*redisplay-log* '())
           (values before)
           (stream (make-redisplay-stream port '(64 64)))
           (record (updating-output (stream)
                     (loop for value in values
                           for position from 0
                           do (updating-output (stream :cache-value value)
                                (redisplay-ran position)
                                (redisplay-draw-block stream value))))))
      (unwind-protect
           (progn
             (setf *redisplay-log* '()
                   values after)
             (redisplay record stream)
             (holds (equal (reverse *redisplay-log*)
                           (loop for value in after
                                 for position from 0
                                 unless (eql value (nth position before))
                                   collect (list position)))))
        (destroy-redisplay-stream stream)))))

(defun redisplay-interruptible-rows (stream values interrupted)
  "Show VALUES. INTERRUPTED is called with the position and the part of a row."
  (with-drawing-options (stream :text-style *redisplay-text-style*)
    (loop for value in values
          for position from 0
          do (updating-output (stream :unique-id position :cache-value value)
               (funcall interrupted position :start)
               (with-output-as-presentation (stream value 'integer)
                 (redisplay-write-text stream value)
                 (funcall interrupted position :text))
               (terpri stream)
               (redisplay-draw-block stream value)
               (funcall interrupted position :end)))))

(defproperty redisplay.interrupted-redisplay-is-completed
    ((before (list (gen-redisplay-value) :max-length 6))
     (after (list (gen-redisplay-value) :max-length 6))
     (last (list (gen-redisplay-value) :max-length 6))
     (row (gen-integer-in 0 5)) (part (gen-member :start :text :end)))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (climi::with-port (port :raster :width 1 :height 1)
    (let* ((size (first *redisplay-sizes*))
           (stream (make-redisplay-stream port size))
           (full (make-redisplay-stream port size))
           (values before)
           (interrupted (constantly nil))
           (record (updating-output (stream)
                     (redisplay-interruptible-rows stream values interrupted))))
      (unwind-protect
           (progn
             (setf values after
                   interrupted (lambda (position place)
                                 (when (and (= position row) (eq place part))
                                   (classify :interrupted)
                                   (throw 'interrupted nil))))
             (catch 'interrupted
               (redisplay record stream))
             (setf values last
                   interrupted (constantly nil))
             (redisplay record stream)
             (updating-output (full)
               (redisplay-interruptible-rows full last interrupted))
             (holds (images-equal (redisplay-image full) (redisplay-image stream))))
        (destroy-redisplay-stream full)
        (destroy-redisplay-stream stream)))))

(defproperty redisplay.text.transformation-does-not-move-stream-text
    ((string (gen-string-of *redisplay-letters*))
     (dx (gen-integer-in -20 20)) (dy (gen-integer-in -20 20))
     (scale (gen-member 1 2 1/2)) (quarters (gen-integer-in 0 3)))
    (:suite :mcclim.properties.redisplay)
  (climi::with-port (port :raster :width 1 :height 1)
    (flet ((show (transformation)
             (let ((stream (make-redisplay-stream port '(64 64))))
               (unwind-protect
                    (progn
                      (setf (stream-cursor-position stream) (values 20 30))
                      (with-drawing-options (stream :transformation transformation
                                                    :text-style *redisplay-text-style*)
                        (write-string string stream))
                      (list (redisplay-image stream)
                            (multiple-value-list
                             (bounding-rectangle* (stream-output-history stream)))
                            (redisplay-cursor stream)))
                 (destroy-redisplay-stream stream)))))
      (destructuring-bind (image bounds cursor) (show +identity-transformation+)
        (destructuring-bind (moved-image moved-bounds moved-cursor)
            (show (compose-transformations
                   (make-translation-transformation dx dy)
                   (compose-transformations
                    (make-scaling-transformation scale scale)
                    (make-rotation-transformation (* quarters pi 1/2)))))
          (holds (equal bounds moved-bounds))
          (holds (equal cursor moved-cursor))
          (holds (images-equal image moved-image)))))))

;;; Unions of areas

(defproperty redisplay.union.shows-its-members
    ((before (list (gen-drawing-area) :min-length 2 :max-length 3)) (after (gen-drawing-area))
     (opacity (gen-member 1 1/2)))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((stream (make-redisplay-stream port '(64 64)))
          (fresh (make-redisplay-stream port '(64 64)))
          (areas before))
      (flet ((draw (stream)
               (draw-design stream (make-instance 'climi::standard-region-union
                                                  :regions (mapcar #'realize areas))
                            :ink (compose-in +blue+ (make-opacity opacity)))))
        (unwind-protect
             (let ((record (updating-output (stream)
                             (updating-output (stream :unique-id 'union :cache-value areas
                                                      :cache-test #'equal)
                               (draw stream)))))
               (let ((image (redisplay-image stream)))
                 (redisplay record stream)
                 (holds (images-equal image (redisplay-image stream))))
               (setf areas (append (rest before) (list after)))
               (redisplay record stream)
               (draw fresh)
               (holds (zerop (image-diff-count (redisplay-image stream)
                                               (redisplay-image fresh)))))
          (destroy-redisplay-stream stream)
          (destroy-redisplay-stream fresh))))))

;;; Extents

(defun check-extents (record)
  "Each record of the redisplay is as large as its children together."
  (when (member (class-name (class-of record))
                '(climi::standard-sequence-output-record climi::standard-updating-output-record))
    (holds (redisplay-equal
            (mapcar #'redisplay-round
                    (multiple-value-list (climi::%tree-recompute-extent* record)))
            (mapcar #'redisplay-round
                    (multiple-value-list (bounding-rectangle* record))))
           "record ~S" record))
  (map-over-output-records #'check-extents record))

(defproperty redisplay.extents-cover-the-children
    ((document (gen-redisplay-document)) (script (gen-redisplay-script)))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (do-redisplay-steps (session ran document script)
    (check-extents (session-record session))))

(defvar *extent-reads* 0)

(defclass counted-row (standard-updating-output-record) ())

(defmethod bounding-rectangle* :before ((record counted-row))
  (incf *extent-reads*))

(defun count-extent-reads (row-count first-row change)
  "How often the extents of ROW-COUNT rows are read when one is added at FIRST-ROW or all change."
  (climi::with-port (port :raster :width 1 :height 1)
    (let* ((stream (make-redisplay-stream port (first *redisplay-sizes*)))
           (ids (alexandria:iota row-count))
           (value 1)
           (record (updating-output (stream :unique-id :rows)
                     (dolist (id ids)
                       (updating-output (stream :unique-id id :cache-value (list id value)
                                                :cache-test #'equal :record-type 'counted-row)
                         (redisplay-draw-block stream value))))))
      (ecase change
        (:one-new
         (setf ids (append (subseq ids 0 first-row) (list :new) (nthcdr first-row ids))))
        (:all-smaller (setf value 0))
        (:all-larger (setf value 2)))
      (unwind-protect
           (let ((*extent-reads* 0))
             (redisplay record stream)
             *extent-reads*)
        (destroy-redisplay-stream stream)))))

(defproperty redisplay.extents-are-read-a-few-times-for-each-row
    ((place (gen-member :first :middle :last))
     (change (gen-member :one-new :all-smaller :all-larger)))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (flet ((reads (count)
           (/ (count-extent-reads count
                                  (ecase place
                                    (:first 0)
                                    (:middle (floor count 2))
                                    (:last count))
                                  change)
              count)))
    (let ((few (reads 40)) (many (reads 160)))
      (holds (< many (* 3/2 few)) "~S for each of 40 rows, ~S for each of 160" few many))))

(defproperty redisplay.kept-body-in-a-changed-row-keeps-its-record
    ((before (list (gen-integer-in 0 4) :min-length 1 :max-length 5))
     (after (list (gen-integer-in 0 4) :min-length 1 :max-length 5)))
    (:suite :mcclim.properties.redisplay)
  "Rows get larger, smaller or empty around a body that stays. 0 is an empty row."
  (climi::with-port (port :raster :width 1 :height 1)
    (let* ((stream (make-redisplay-stream port '(64 120)))
           (full (make-redisplay-stream port '(64 120)))
           (values before)
           (runs 0))
      (labels ((show (stream)
                 (loop for value in values
                       for id from 0
                       do (updating-output (stream :unique-id id :cache-value value)
                            (when (plusp value)
                              (updating-output (stream :unique-id :kept :cache-value 0)
                                (incf runs)
                                (redisplay-draw-block stream 1))
                              (redisplay-draw-block stream (1- value))))))
               (kept (record)
                 (let ((kept '()))
                   (climi::map-over-updating-output
                    (lambda (record)
                      (when (eq :kept (output-record-unique-id record)) (push record kept)))
                    record nil)
                   kept)))
        (unwind-protect
             (let* ((record (updating-output (stream) (show stream)))
                    (old (kept record))
                    (staying (loop for a in before for b in after
                                   count (and (plusp a) (plusp b)))))
               (setf values after runs 0)
               (redisplay record stream)
               (holds (= staying (length (intersection old (kept record)))))
               (holds (= runs (- (count-if #'plusp after) staying)))
               (show full)
               (holds (images-equal (redisplay-image full) (redisplay-image stream))))
          (destroy-redisplay-stream full)
          (destroy-redisplay-stream stream))))))

;;; Long sessions. An error of a few pixels in one redisplay adds up in the next ones.

(defun long-block (stream value)
  "Something whose height and width depend on VALUE."
  (redisplay-draw-block stream value))

(defmacro long-cached ((stream id value) &body body)
  `(updating-output (,stream :unique-id ,id :id-test #'equal
                             :cache-value ,value :cache-test #'equal)
     ,@body))

(defun long-cells (stream row)
  (destructuring-bind (id value) row
    (formatting-cell (stream) (long-cached (stream (list id :a) id) (long-block stream (mod id 4))))
    (formatting-cell (stream) (long-cached (stream (list id :b) value) (long-block stream value)))))

(defun long-plain-cells (stream row)
  (destructuring-bind (id value) row
    (formatting-cell (stream) (long-block stream (mod id 4)))
    (formatting-cell (stream) (long-block stream value))))

(defun long-table (stream rows)
  (formatting-table (stream)
    (dolist (row rows)
      (long-cached (stream (first row) row)
        (formatting-row (stream) (long-plain-cells stream row))))))

(defun long-display (stream layout head rows)
  "Display ROWS below a block of the height HEAD, so that all of LAYOUT moves with HEAD."
  (long-cached (stream :head head) (long-block stream head))
  (ecase layout
    (:rows-cached (long-table stream rows))
    (:cells-cached
     (formatting-table (stream)
       (dolist (row rows)
         (formatting-row (stream) (long-cells stream row)))))
    (:both-cached
     (formatting-table (stream)
       (dolist (row rows)
         (long-cached (stream (first row) row)
           (formatting-row (stream) (long-cells stream row))))))
    (:table-cached
     (long-cached (stream :table rows) (long-table stream rows)))
    (:table-in-table
     (formatting-table (stream)
       (loop for name in '(:upper :lower)
             for part in (list (subseq rows 0 (ceiling (length rows) 2))
                               (subseq rows (ceiling (length rows) 2)))
             do (long-cached (stream name part)
                  (formatting-row (stream)
                    (formatting-cell (stream) (long-block stream 1))
                    (formatting-cell (stream)
                      (when part (long-table stream part))
                      (long-block stream 2)))))))
    (:item-list
     (formatting-item-list (stream :n-columns 2)
       (dolist (row rows)
         (long-cached (stream (first row) row)
           (formatting-cell (stream) (long-block stream (second row)))))))
    (:graph
     (format-graph-from-roots
      (list (first rows))
      (lambda (row stream)
        (long-cached (stream (first row) row) (long-block stream (second row))))
      (lambda (row) (when (eq row (first rows)) (rest rows)))
      :stream stream)))
  (long-cached (stream :foot nil) (long-block stream 0)))

(defun long-description (record)
  "The cursors and the extent of each updating output record, and the leaves."
  (let ((parts '()))
    (labels ((rounded (function record)
               (mapcar #'redisplay-round (multiple-value-list (funcall function record))))
             (visit (record)
               (when (typep record 'updating-output-record)
                 (push (list (output-record-unique-id record)
                             :start (rounded #'output-record-start-cursor-position record)
                             :end (rounded #'output-record-end-cursor-position record)
                             :extent (rounded #'bounding-rectangle* record))
                       parts))
               (if (typep record 'climi::compound-output-record)
                   (map-over-output-records #'visit record)
                   (push (redisplay-describe-record record) parts))))
      (visit record))
    (nreverse parts)))

(define-descriptor :long-row (id value)
  :valid (and (typep id '(integer 0 9)) (redisplay-value-p value))
  :realize (list id value))

(define-generator gen-long-row () (lambda (value) (descriptor-kind-p value :long-row))
  (tuple :long-row (gen-integer-in 0 9) (gen-redisplay-value)))

(define-descriptor :long-edit (kind place value)
  :valid (and (member kind '(:head :set :swap)) (typep place '(integer 0 9))
              (redisplay-value-p value))
  :realize (list kind place value))

(define-generator gen-long-edit () (lambda (value) (descriptor-kind-p value :long-edit))
  (tuple :long-edit (gen-member :head :set :set :swap) (gen-integer-in 0 9)
         (gen-redisplay-value)))

(defun first-difference (new expected)
  (let ((index (mismatch new expected :test #'redisplay-equal)))
    (when index
      (list index (nth index new) :instead-of (nth index expected)))))

(defproperty redisplay.many-redisplays-equal-a-new-display
    ((layout (gen-member :rows-cached :cells-cached :both-cached :table-cached
                         :table-in-table :item-list :graph))
     (rows (list (gen-long-row) :max-length 4)) (edits (list (gen-long-edit) :max-length 4))
     (count (gen-integer-in 30 60)))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (let ((rows (remove-duplicates (mapcar #'realize rows) :key #'first))
        (edits (mapcar #'realize edits))
        (head 0))
    (when (null rows) (discard))
    (classify layout)
    (climi::with-port (port :raster :width 1 :height 1)
      (let* ((stream (make-redisplay-stream port '(64 64)))
             (record (updating-output (stream :unique-id :document)
                       (long-display stream layout head rows))))
        (dotimes (step count)
          (when edits
            (destructuring-bind (kind place value) (nth (mod step (length edits)) edits)
              (let ((index (mod place (length rows))))
                (setf rows (copy-tree rows))
                (ecase kind
                  (:head (setf head (mod (+ head value) *redisplay-values*)))
                  (:set (setf (second (nth index rows))
                              (mod (+ (second (nth index rows)) value) *redisplay-values*)))
                  (:swap (rotatef (nth index rows) (nth (mod value (length rows)) rows)))))))
          (redisplay record stream)
          (finish-output stream)
          (let ((full (make-redisplay-stream port '(64 64))))
            (let ((new (long-description record))
                  (expected (long-description
                             (updating-output (full :unique-id :document)
                               (long-display full layout head rows)))))
              (destroy-redisplay-stream full)
              (holds (redisplay-equal new expected) "redisplay ~D: ~S" (1+ step)
                     (first-difference new expected)))))
        (destroy-redisplay-stream stream)))))

;;; Output after a table

(defvar *after-cached* t
  "False to display without UPDATING-OUTPUT.")

(defmacro after-cached ((stream id value) &body body)
  `(flet ((display () ,@body))
     (if *after-cached*
         (updating-output (,stream :unique-id ,id :id-test #'equal
                                   :cache-value ,value :cache-test #'equal)
           (display))
         (display))))

(defun after-cell (stream value)
  (formatting-cell (stream) (redisplay-write-text stream value)))

(defun after-table (stream rows)
  (formatting-table (stream)
    (dolist (row rows)
      (after-cached (stream (first row) row)
        (formatting-row (stream)
          (after-cell stream (third row))
          (after-cell stream 1))))))

(defun after-two-rows-at-least (stream rows)
  "One line in a border counts as a word, so that a break after it passes the border only in
the same text record."
  (after-table stream (append rows '((:first :text 1) (:second :text 0)))))

(defun after-shape (stream shape rows)
  (ecase shape
    (:rows (after-table stream rows))
    (:columns
     (formatting-table (stream)
       (dolist (row rows)
         (after-cached (stream (first row) row)
           (formatting-column (stream)
             (after-cell stream (third row))
             (after-cell stream 1))))))
    (:cells
     (formatting-table (stream)
       (dolist (row rows)
         (formatting-row (stream)
           (after-cached (stream (first row) row) (after-cell stream (third row)))
           (after-cell stream 1)))))
    (:whole
     (after-cached (stream :whole rows) (after-table stream rows)))
    (:item-list
     (formatting-item-list (stream :n-columns 2)
       (dolist (row rows)
         (after-cached (stream (first row) row) (after-cell stream (third row))))))
    (:table-in-table
     (formatting-table (stream)
       (dolist (row rows)
         (after-cached (stream (list :outer (first row)) rows)
           (formatting-row (stream)
             (after-cell stream (third row))
             (formatting-cell (stream)
               (after-table stream (list row (list (list :lower (first row)) :text 2)))))))))
    (:border
     (surrounding-output-with-border (stream) (after-two-rows-at-least stream rows)))
    (:whole-border
     (after-cached (stream :whole rows)
       (surrounding-output-with-border (stream) (after-two-rows-at-least stream rows))))
    (:lines
     (dolist (row rows)
       (after-cached (stream (first row) row)
         (redisplay-write-text stream (third row))
         (terpri stream))))
    (:words
     (dolist (row rows)
       (after-cached (stream (first row) row)
         (if (evenp (third row))
             (surrounding-output-with-border (stream :padding 6)
               (redisplay-write-text stream (third row)))
             (redisplay-write-text stream (third row))))
       (after-cached (stream (list :break (first row)) 0) (terpri stream))))
    (:graphics
     (dolist (row rows)
       (after-cached (stream (first row) row)
         (with-room-for-graphics (stream)
           (draw-rectangle* stream 0 0 10 (* 10 (1+ (third row))))))
       (after-cached (stream (list :break (first row)) 0) (terpri stream))))
    (:graph
     (format-graph-from-roots
      (list rows)
      (lambda (node stream)
        (let ((value (if (consp (first node)) 0 (third node))))
          (after-cached (stream (first node) node) (redisplay-write-text stream value))))
      (lambda (node) (when (consp (first node)) node))
      :stream stream))))

(defun after-following (stream following)
  (ecase following
    (:text (redisplay-write-text stream 1))
    (:line (terpri stream) (redisplay-write-text stream 1))
    (:cached-line
     (after-cached (stream :following 1) (terpri stream) (redisplay-write-text stream 1)))))

(defun after-display (stream shape following rows)
  "Return the cursor after the shape and at the end."
  (with-drawing-options (stream :text-style *redisplay-text-style*)
    (redisplay-write-text stream 2)
    (terpri stream)
    (when rows
      (after-shape stream shape rows))
    (let ((after (redisplay-cursor stream)))
      (after-following stream following)
      (list after (redisplay-cursor stream)))))

(defun check-after-display (shape following document script)
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((stream (make-redisplay-stream port '(200 200)))
          (rows (realize document))
          (cursors '()))
      (flet ((check (what)
               (finish-output stream)
               (let* ((*after-cached* nil)
                      (plain (make-redisplay-stream port '(200 200)))
                      (expected (after-display plain shape following rows)))
                 (finish-output plain)
                 (holds (redisplay-equal cursors expected) "~A: ~S instead of ~S" what cursors expected)
                 (holds (zerop (image-diff-count (redisplay-image stream)
                                                 (redisplay-image plain)))
                        "~A: another picture" what)
                 (destroy-redisplay-stream plain))))
        (let ((record (updating-output (stream :unique-id :document)
                        (setf cursors (after-display stream shape following rows)))))
          (check :first)
          (dolist (step (realize script))
            (dolist (edit step)
              (setf rows (redisplay-edit-rows rows edit)))
            (redisplay record stream)
            (check step))))
      (destroy-redisplay-stream stream))))

(defproperty redisplay.table-with-no-rows-at-first
    ((x (gen-integer-in 5 50)) (y (gen-integer-in 5 30)))
    (:suite :mcclim.properties.redisplay)
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((stream (make-redisplay-stream port '(200 200)))
          (rows nil) (body nil) (table nil))
      (unwind-protect
           (progn
             (setf (stream-cursor-position stream) (values x y))
             (setf table (formatting-table (stream)
                           (setf body (updating-output (stream :unique-id :rows)
                                        (when rows
                                          (dotimes (i 2)
                                            (formatting-row (stream)
                                              (formatting-cell (stream)
                                                (draw-rectangle* stream 0 0 10 8)))))))))
             (write-string "after" stream)
             (finish-output stream)
             (setf rows t)
             (redisplay body stream)
             (let ((corner (multiple-value-list (output-record-position table))))
               (holds (equalp corner (list x y))))
             (holds (>= (bounding-rectangle-height table) 16)))
        (destroy-redisplay-stream stream)))))

;;; A table at a nonzero cursor should not move each cached row to the
;;; origin and back. Count moves of the rows, not the placement of cells.

(defclass counted-table-row (standard-row-output-record) ())

(defvar *table-row-moves* nil)
(defvar *table-bodies-drawn*)
(defvar *moving-table* nil)

(climi::defmethod* (setf output-record-position) :before (x y (row counted-table-row))
  (when *table-row-moves*
    (multiple-value-bind (old-x old-y) (output-record-position row)
      (unless (and (= x old-x) (= y old-y))
        (incf *table-row-moves*)))))

(defun origin-table-cell (stream kind)
  (holds (equal (redisplay-cursor stream) '(0 0)))
  (formatting-cell (stream :align-y (if (eq kind :baseline) :baseline :top))
    (holds (equal (redisplay-cursor stream) '(0 0)))
    (case kind
      (:nested (formatting-table (stream)
                 (formatting-row (stream)
                   (formatting-cell (stream) (write-string "inner" stream)))))
      (:offset (draw-rectangle* stream 7 9 18 21))
      ((:kept-row :kept-cell) (write-line "one" stream) (write-string "two" stream))
      (otherwise (write-string "A" stream)))))

(defun origin-table (stream kind)
  (let* ((before (redisplay-cursor stream))
         (stay (eq kind :stay))
         (*table-row-moves* 0)
         (table
           (formatting-table (stream :move-cursor (not stay)
                                     :multiple-columns (and (eq kind :columns) 2))
             (holds (equal (redisplay-cursor stream) before))
             (dotimes (i 3)
               (if (eq kind :kept-cell)
                   (formatting-row (stream :record-type 'counted-table-row)
                     (updating-output (stream :unique-id i :cache-value i)
                       (incf *table-bodies-drawn*)
                       (origin-table-cell stream kind)))
                   (updating-output (stream :unique-id i :cache-value i)
                     (incf *table-bodies-drawn*)
                     (formatting-row (stream :record-type 'counted-table-row)
                       (origin-table-cell stream kind)
                       (formatting-cell (stream) (write-string "second" stream)))))))))
    (let ((position (multiple-value-list (output-record-position table))))
      (holds (equal before (mapcar #'redisplay-round position))))
    (when stay (holds (equal before (redisplay-cursor stream))))
    ;; An enclosing object can itself have moved the rows after layout.
    (unless (member kind '(:items :border :graph))
      (holds (<= *table-row-moves* (if *moving-table* 3 0))
             "~D moves of three rows" *table-row-moves*))))

(defun display-origin-table (stream kind x y)
  (setf (stream-cursor-position stream) (values x y))
  (flet ((table (stream) (origin-table stream kind)))
    (case kind
      (:line (write-string "before" stream) (table stream))
      (:indent (indenting-output (stream 22) (table stream)))
      (:items (formatting-item-list (stream :n-columns 2)
                (formatting-cell (stream) (write-string "item" stream))
                (formatting-cell (stream) (table stream))))
      (:border (surrounding-output-with-border (stream :shape :rectangle) (table stream)))
      (:graph (format-graph-from-roots '(1) (lambda (node stream)
                                              (declare (ignore node))
                                              (table stream))
                                       (constantly nil) :stream stream))
      (otherwise (table stream))))
  (write-string "after" stream))

(defproperty redisplay.table-lays-out-rows-in-place
    ((kind (gen-member :plain :stay :line :indent :columns :baseline :offset
                       :items :border :graph :nested :slanted :kept-row :kept-cell))
     (x (gen-integer-in 1 40)) (y (gen-integer-in 1 30)))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (classify kind)
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((stream (make-redisplay-stream port '(320 180)))
          (*table-bodies-drawn* 0))
      (unwind-protect
           (progn
             (when (eq kind :slanted)
               (setf (sheet-transformation stream) (make-transformation 1 1/4 0 1 0 0)))
             (let* ((record (updating-output (stream :unique-id :document)
                              (display-origin-table stream kind x y)))
                    (picture (redisplay-image stream))
                    (description (long-description record)))
               (redisplay record stream)
               (holds (= 3 *table-bodies-drawn*))
               (holds (zerop (image-diff-count picture (redisplay-image stream))))
               (holds (equal description (long-description record)))
               (when (member kind '(:nested :kept-row :kept-cell))
                 (incf x 13)
                 (let ((*moving-table* t))
                   (redisplay record stream))
                 (holds (= 3 *table-bodies-drawn*))
                 (let ((fresh (make-redisplay-stream port '(320 180))))
                   (unwind-protect
                        (let ((new (updating-output (fresh :unique-id :document)
                                     (display-origin-table fresh kind x y))))
                          (holds (equal (long-description record) (long-description new)))
                          (holds (zerop (image-diff-count (redisplay-image stream)
                                                          (redisplay-image fresh)))))
                     (destroy-redisplay-stream fresh))))))
        (destroy-redisplay-stream stream)))))

(defproperty redisplay.after-table.equals-plain-output
    ((shape (gen-member :rows :columns :cells :whole :item-list :table-in-table :border
                        :whole-border :graph :lines))
     (following (gen-member :text :line :cached-line))
     (document (gen-redisplay-document :kinds '(:text)))
     (script (gen-redisplay-script :kinds '(:text))))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (classify shape)
  (check-after-display shape following document script))

(defproperty redisplay.after-high-line.equals-plain-output
    ((shape (gen-member :words :graphics))
     (document (gen-redisplay-document :kinds '(:text)))
     (script (gen-redisplay-script :kinds '(:text))))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (classify shape)
  (check-after-display shape :cached-line document script))

;;; Text stands on the baseline of its line, whatever begins there, and moves down with it
;;; for a higher part that follows.

(defun draw-line-part (stream part)
  (destructuring-bind (kind size around) part
    (flet ((draw (stream)
             (ecase kind
               (:text (with-text-size (stream size) (write-string "ag" stream)))
               (:border (surrounding-output-with-border (stream)
                          (with-text-size (stream size) (write-string "ag" stream))))
               (:box (with-room-for-graphics (stream)
                       (draw-rectangle* stream 0 0 8 size :ink +blue+))))))
      (ecase (and *after-cached* around)
        ((nil) (draw stream))
        (:presentation (with-output-as-presentation (stream part 'expression) (draw stream)))
        (:updating (updating-output (stream) (draw stream)))
        (:both (updating-output (stream)
                 (with-output-as-presentation (stream part 'expression) (draw stream))))))))

(defun draw-line-parts (stream lines)
  "Return the cursor after each part."
  (with-drawing-options (stream :text-style *redisplay-text-style*)
    (loop for (first . parts) in lines
          append (loop for part in (cons first parts)
                       do (draw-line-part stream part)
                       collect (redisplay-cursor stream))
          do (terpri stream))))

(defun join-neighbours (places)
  "Strings that touch are one string if nothing begins between them."
  (let ((joined '()))
    (dolist (place places (reverse joined))
      (destructuring-bind (x1 y1 x2 y2 type) place
        (let ((last (first joined)))
          (if (and last (eq type 'climi::draw-text-output-record)
                   (equal (rest last) (list y1 x1 y2 type)))
              (setf (third last) x2)
              (push (list x1 y1 x2 y2 type) joined)))))))

(defun line-part-places (stream)
  "What the stream holds, each with its place, from top to bottom and left to right."
  (let ((places '()))
    (labels ((visit (record)
               (cond ((or (not (displayed-output-record-p record))
                          (text-displayed-output-record-p record))
                      (map-over-output-records #'visit record))
                     ;; A line break can leave an empty string.
                     ((plusp (bounding-rectangle-width record))
                      (push (append (mapcar #'redisplay-round
                                            (multiple-value-list (bounding-rectangle* record)))
                                    (list (type-of record)))
                            places)))))
      (visit (stream-output-history stream)))
    (join-neighbours (sort places (lambda (a b)
                                    (or (< (second a) (second b))
                                        (and (= (second a) (second b))
                                             (< (first a) (first b)))))))))

(define-generator gen-line-part () (lambda (part) (and (consp part) (symbolp (first part))))
  (tuple (gen-member :text :border :box) (gen-integer-in 8 16)
         (gen-member nil :presentation :updating :both)))

(define-generator gen-high-line-part () (lambda (part) (and (consp part) (symbolp (first part))))
  (tuple (gen-member :text :border :box) (gen-integer-in 34 48)
         (gen-member nil :presentation :updating :both)))

(defproperty redisplay.line.parts-stand-on-its-baseline
    ((highest (list (gen-high-line-part) :min-length 1 :max-length 3))
     (parts (list (gen-line-part) :max-length 4)))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (climi::with-port (port :raster :width 1 :height 1)
    (let* ((stream (make-redisplay-stream port '(300 260)))
           (plain (make-redisplay-stream port '(300 260)))
           (lines (loop for part in highest
                        collect (cons part parts)
                        collect (append parts (list part)))))
      (let ((cursors (draw-line-parts stream lines))
            (expected (let ((*after-cached* nil)) (draw-line-parts plain lines))))
        (finish-output stream)
        (finish-output plain)
        (holds (equal cursors expected) "~S instead of ~S" cursors expected)
        (holds (equal (line-part-places stream) (line-part-places plain))))
      (destroy-redisplay-stream stream)
      (destroy-redisplay-stream plain))))

(defun leave-a-body (stream)
  "Leave an UPDATING-OUTPUT body on STREAM before its end."
  (catch 'left
    (updating-output (stream)
      (throw 'left nil))))

(defproperty redisplay.line.kept-text-moves-for-a-part-after-it
    ((sizes (list (gen-integer-in 4 40) :min-length 2 :max-length 4))
     (kind (gen-member :text :border :box))
     (texts (list (gen-member "ag" (format nil "ag~%ag") :presentation :left)
                  :min-length 1 :max-length 3))
     (after (gen-member nil "ag")) (end-p (gen-member t nil)))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((stream (make-redisplay-stream port '(200 260)))
          (fresh (make-redisplay-stream port '(200 260)))
          (plain (make-redisplay-stream port '(200 260)))
          (runs 0))
      (flet ((display (stream size)
               (with-drawing-options (stream :text-style *redisplay-text-style*)
                 (loop for text in texts
                       for id from 0
                       do (updating-output (stream :unique-id id :cache-value 1)
                            (incf runs)
                            (case text
                              (:presentation
                               (with-output-as-presentation (stream 1 'integer)
                                 (write-string "ag" stream)))
                              (:left (format stream "ag~%ag")
                               (leave-a-body stream))
                              (t (write-string text stream)))))
                 (updating-output (stream :unique-id :part :cache-value size)
                   (draw-line-part stream (list kind size nil)))
                 (when after
                   (updating-output (stream :unique-id :after :cache-value 1)
                     (incf runs)
                     (write-string after stream)))
                 (when end-p
                   (terpri stream)
                   (write-string "end" stream))))
             (display-plain (stream size)
               (with-drawing-options (stream :text-style *redisplay-text-style*)
                 (dolist (text texts)
                   (write-string (case text
                                   (:presentation "ag")
                                   (:left (format nil "ag~%ag"))
                                   (t text))
                                 stream))
                 (draw-line-part stream (list kind size nil))
                 (when after
                   (write-string after stream))
                 (when end-p
                   (terpri stream)
                   (write-string "end" stream)))))
        (let* ((size (first sizes))
               (record (updating-output (stream :unique-id :all) (display stream size))))
          (dolist (next (rest sizes))
            (setf size next
                  runs 0)
            (redisplay record stream)
            (holds (zerop runs) "~D bodies ran for ~D." runs size)
            (window-clear fresh)
            (updating-output (fresh :unique-id :all) (display fresh size))
            (finish-output fresh)
            (window-clear plain)
            (display-plain plain size)
            (finish-output plain)
            (holds (equal (line-part-places fresh) (line-part-places plain)))
            (let ((drawn (redisplay-image fresh)))
              (holds (zerop (image-diff-count (redisplay-image stream) drawn))
                     "Another picture with ~D" size)
              (window-refresh fresh)
              (finish-output fresh)
              (holds (zerop (image-diff-count drawn (redisplay-image fresh)))
                     "A repaint changes the picture with ~D" size)))))
      (destroy-redisplay-stream stream)
      (destroy-redisplay-stream fresh)
      (destroy-redisplay-stream plain))))

(defvar *line-text-looks* nil
  "How often the place of a text record was asked for, or NIL if nobody counts.")

(defun call-counting-looks (function)
  (sb-int:encapsulate 'climi::record-text-cursor 'line-text-looks
                      (lambda (original record)
                        (when *line-text-looks*
                          (incf *line-text-looks*))
                        (funcall original record)))
  (unwind-protect (funcall function)
    (sb-int:unencapsulate 'climi::record-text-cursor 'line-text-looks)))

(defproperty redisplay.line.looks-at-every-text-equally-often
    ((kind (gen-member :written :kept :redisplayed)) (count (gen-integer-in 5 20)))
    (:suite :mcclim.properties.redisplay)
  (climi::with-port (port :raster :width 1 :height 1)
    (flet ((looks (count)
             (let ((stream (make-redisplay-stream port '(100 60))))
               (setf (stream-end-of-line-action stream) :allow)
               (flet ((pieces (stream)
                        (dotimes (id count)
                          (if (eq kind :written)
                              (with-new-output-record (stream)
                                (write-string "a" stream))
                              (updating-output (stream :unique-id id :cache-value 1)
                                (write-string "a" stream))))))
                 (unwind-protect
                      (let ((record (when (eq kind :redisplayed)
                                      (updating-output (stream :unique-id :all)
                                        (pieces stream))))
                            (*line-text-looks* 0))
                        (if record
                            (redisplay record stream)
                            (pieces stream))
                        *line-text-looks*)
                   (destroy-redisplay-stream stream))))))
      (call-counting-looks
       (lambda ()
         (let ((once (looks count)) (twice (looks (* 2 count))) (often (looks (* 4 count))))
           (holds (plusp once))
           (holds (<= (- often twice) (* 2 (- twice once)))
                  "~D, ~D and ~D looks" once twice often)))))))

(defproperty redisplay.line.kept-body-moves-with-its-baseline
    ((before (gen-integer-in 4 48)) (after (gen-integer-in 4 48))
     (lines (gen-integer-in 1 3)) (size (gen-integer-in 8 20)))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((stream (make-redisplay-stream port '(200 200)))
          (fresh (make-redisplay-stream port '(200 200)))
          (runs 0))
      (flet ((display (stream height)
               (with-drawing-options (stream :text-style *redisplay-text-style*)
                 (setf (stream-cursor-position stream) (values 20 30))
                 (updating-output (stream :unique-id :box :cache-value height)
                   (with-room-for-graphics (stream)
                     (draw-rectangle* stream 0 0 30 height)))
                 (updating-output (stream :unique-id :body :cache-value 1)
                   (incf runs)
                   (with-text-size (stream size)
                     (write-string "one" stream)
                     (loop repeat (1- lines)
                           do (terpri stream)
                              (write-string "two" stream))))
                 (write-string "end" stream))))
        (let* ((height before)
               (record (updating-output (stream :unique-id :all) (display stream height))))
          (dolist (next (list after before))
            (setf height next)
            (redisplay record stream)
            (holds (= 1 runs) "The body ran ~D times." runs)
            (window-clear fresh)
            (updating-output (fresh :unique-id :all) (display fresh height))
            (finish-output fresh)
            (setf runs 1)
            (holds (zerop (image-diff-count (redisplay-image stream) (redisplay-image fresh)))
                   "Another picture with ~D" height))))
      (destroy-redisplay-stream stream)
      (destroy-redisplay-stream fresh))))

;;; How often a redisplay paints

(defvar *redisplay-painted* '()
  "The regions that a redisplay stream was asked to paint, most recent first.")

(defmethod handle-repaint :before ((stream redisplay-stream) region)
  (push region *redisplay-painted*))

(defun cached-blocks (stream values)
  (loop for value in values
        for id from 0
        do (updating-output (stream :unique-id id :cache-value value)
             (redisplay-draw-block stream value))))

(defproperty redisplay.paints-its-region-once
    ((before (list (gen-redisplay-value) :min-length 1 :max-length 5))
     (after (list (gen-redisplay-value) :min-length 1 :max-length 5))
     (check-overlapping (gen-member t nil)))
    (:suite :mcclim.properties.redisplay)
  (climi::with-port (port :raster :width 1 :height 1)
    (let* ((stream (make-redisplay-stream port '(64 64)))
           (full (make-redisplay-stream port '(64 64)))
           (values before)
           (record (updating-output (stream) (cached-blocks stream values))))
      (unwind-protect
           (progn
             (finish-output stream)
             (setf values after
                   *redisplay-painted* '())
             (redisplay record stream :check-overlapping check-overlapping)
             (finish-output stream)
             (holds (if (equal before after)
                        (null *redisplay-painted*)
                        (= 1 (length *redisplay-painted*)))
                    "painted ~S" *redisplay-painted*)
             (cached-blocks full after)
             (holds (images-equal (redisplay-image full) (redisplay-image stream))))
        (destroy-redisplay-stream full)
        (destroy-redisplay-stream stream)))))

(defproperty redisplay.a-direct-call-paints-at-once
    ((value (gen-redisplay-value)) (list (gen-member :erases :draws :erase-overlapping)))
    (:suite :mcclim.properties.redisplay)
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((stream (make-redisplay-stream port '(64 64))))
      (unwind-protect
           (let* ((record (with-new-output-record (stream)
                            (redisplay-draw-block stream value)))
                  (change (list (list record (climi::copy-bounding-rectangle record)))))
             (finish-output stream)
             (setf *redisplay-painted* '())
             (incremental-redisplay stream nil
                                    (when (eq list :erases) change)
                                    '()
                                    (when (eq list :draws) change)
                                    (when (eq list :erase-overlapping) change)
                                    '())
             (holds (= 1 (length *redisplay-painted*)) "painted ~S" *redisplay-painted*)
             (holds (region-contains-region-p (first *redisplay-painted*)
                                              (climi::copy-bounding-rectangle record))))
        (destroy-redisplay-stream stream)))))

;;; What a redisplay shows is what a repaint of the whole stream shows

(defvar *mark-value* 0
  "What the look of a MARKED-RECORD depends on, besides its contents.")

(defclass marked-record (climi::standard-sequence-output-record)
  ())

(defmethod replay-output-record :after
    ((record marked-record) stream &optional region (x-offset 0) (y-offset 0))
  (declare (ignore region x-offset y-offset))
  (with-bounding-rectangle* (x1 y1 x2 y2) record
    (with-identity-transformation (stream)
      (draw-rectangle* stream x1 y1 x2 y2 :filled nil :ink (redisplay-ink *mark-value*)))))

(defparameter *overhanging-style* (make-text-style :serif :italic 20))

(defun draw-piece (stream kind value x y)
  (let ((ink (redisplay-ink value))
        (size (+ 8 (* 3 value))))
    (ecase kind
      (:solid (draw-rectangle* stream x y (+ x size) (+ y size) :ink ink))
      (:translucent (draw-ellipse* stream (+ x 8) (+ y 8) size 0 0 (/ size 2)
                                   :ink (compose-in ink (make-opacity 1/2))))
      (:text (draw-text* stream (aref #("fjf" "Jf" "f" "jj") value) x (+ y 16)
                         :text-style *overhanging-style* :ink ink))
      (:written (setf (stream-cursor-position stream) (values x y))
       (with-drawing-options (stream :ink ink :text-style *redisplay-text-style*)
         (write-string (aref #("W" "aW" "a" "WWW") value) stream)))
      (:border (surrounding-output-with-border (stream :shape :drop-shadow)
                 (draw-rectangle* stream x y (+ x size) (+ y size) :ink ink)))
      (:marked (with-new-output-record (stream 'marked-record)
                 (draw-rectangle* stream x y (+ x size) (+ y size) :ink ink))))))

(define-descriptor :piece (id kind value x y)
  :valid (and (typep id '(integer 0 5))
              (member kind '(:solid :translucent :text :written :border :marked))
              (redisplay-value-p value) (typep x '(integer 0 40)) (typep y '(integer 0 40)))
  :realize (list id kind value x y))

(define-generator gen-piece () (lambda (value) (descriptor-kind-p value :piece))
  (tuple :piece (gen-integer-in 0 5)
         (gen-member :solid :solid :translucent :translucent :text :written :border :marked)
         (gen-redisplay-value) (gen-integer-in 0 40) (gen-integer-in 0 40)))

(defparameter *piece-edits*
  '(:value :place :swap :hide :highlight :highlight-group :mark :stray :stray-and-value :nothing))

(define-descriptor :piece-edit (kind index a b)
  :valid (and (member kind *piece-edits*) (typep index '(integer 0 5))
              (typep a '(integer 0 40)) (typep b '(integer 0 40)))
  :realize (list kind index a b))

(define-generator gen-piece-edit () (lambda (value) (descriptor-kind-p value :piece-edit))
  (tuple :piece-edit
         (gen-member :value :value :place :place :swap :swap :hide :highlight
                     :highlight-group :mark :stray :stray-and-value :nothing)
         (gen-integer-in 0 5) (gen-integer-in 0 40) (gen-integer-in 0 40)))

(defun piece-record (root id)
  "The updating output record of the piece ID below ROOT."
  (climi::map-over-updating-output
   (lambda (record)
     (when (and (not (eq record root)) (eql (output-record-unique-id record) id))
       (return-from piece-record record)))
   root nil))

(defun edit-pieces (pieces edit)
  (destructuring-bind (kind index a b) edit
    (let* ((pieces (copy-tree pieces))
           (piece (nth (mod index (length pieces)) pieces)))
      (case kind
        ((:value :stray-and-value)
         (setf (third piece) (mod (+ (third piece) a) *redisplay-values*)))
        (:place (setf (fourth piece) a (fifth piece) b))
        (:swap (rotatef (nth (mod index (length pieces)) pieces)
                        (nth (mod a (length pieces)) pieces))))
      pieces)))

(defproperty redisplay.shows-what-a-repaint-shows
    ((pieces (list (gen-piece) :min-length 1 :max-length 5))
     (edits (list (gen-piece-edit) :min-length 1 :max-length 6))
     (count (gen-integer-in 5 40)) (check-overlapping (gen-member t nil)))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (climi::with-port (port :raster :width 1 :height 1)
    (let* ((stream (make-redisplay-stream port '(64 64)))
           (*mark-value* 0)
           (pieces (mapcar #'copy-list
                           (remove-duplicates (mapcar #'realize pieces) :key #'first)))
           (hidden '())
           (stray nil)
           (erase-stray-p nil)
           (record nil))
      (flet ((show ()
               (when erase-stray-p
                 (erase-output-record stray stream nil)
                 (setf erase-stray-p nil))
               (loop for piece in pieces
                     for (id kind value x y) = piece
                     unless (member id hidden)
                       do (updating-output (stream :unique-id id :cache-value (copy-list piece)
                                                   :cache-test #'equal)
                            (draw-piece stream kind value x y)))))
        (unwind-protect
             (progn
               (setf stray (with-new-output-record (stream)
                             (draw-rectangle* stream 50 50 64 64 :ink +orange+))
                     record (updating-output (stream) (show)))
               (finish-output stream)
               (dotimes (step count)
                 (let* ((edit (realize (nth (mod step (length edits)) edits)))
                        (id (first (nth (mod (second edit) (length pieces)) pieces)))
                        (piece (piece-record record id)))
                   (classify (first edit))
                   (when (and (member (first edit) '(:stray :stray-and-value))
                              (output-record-parent stray))
                     (setf erase-stray-p t))
                   (case (first edit)
                     (:hide (setf hidden (if (member id hidden)
                                             (remove id hidden)
                                             (cons id hidden))))
                     (:highlight
                      (when piece
                        (highlight-output-record piece stream
                                                 (if (climi::get-property piece :highlight)
                                                     :unhighlight
                                                     :highlight))))
                     (:highlight-group
                      ;; The next redisplay makes a new group and keeps the pieces in it.
                      (highlight-output-record (climi::sub-record record) stream :highlight))
                     (:mark (setf *mark-value* (mod (third edit) *redisplay-values*)))
                     (t (setf pieces (edit-pieces pieces edit))))
                   (when (member (first edit) '(:highlight :highlight-group))
                     (let ((shown (redisplay-image stream)))
                       (dispatch-repaint stream +everywhere+)
                       (holds (images-equal (redisplay-image stream) shown)
                              "step ~D, ~S, before the redisplay" step edit)))
                   (redisplay record stream :check-overlapping check-overlapping)
                   (let ((shown (redisplay-image stream)))
                     (dispatch-repaint stream +everywhere+)
                     (holds (images-equal (redisplay-image stream) shown)
                            "step ~D, ~S" step edit)))))
          (destroy-redisplay-stream stream))))))

(defmacro with-redisplay-stream ((stream &optional (port (gensym "PORT"))) &body body)
  `(climi::with-port (,port :raster :width 1 :height 1)
     (let ((,stream (make-redisplay-stream ,port '(64 64))))
       (unwind-protect (progn ,@body)
         (destroy-redisplay-stream ,stream)))))

;;; Bodies in bodies. What does not run is not looked at, but everything that changes is seen.

(defun call-counting-visits (function)
  "How many records are visited while FUNCTION runs."
  (let ((visits 0) (process sb-thread:*current-thread*))
    (sb-int:encapsulate 'climi::map-over-output-records-1 'count-visits
      (lambda (original visitor &rest arguments)
        (if (eq process sb-thread:*current-thread*)
            (apply original (lambda (&rest visited)
                              (incf visits)
                              (apply visitor visited))
                   arguments)
            (apply original visitor arguments))))
    (unwind-protect (funcall function)
      (sb-int:unencapsulate 'climi::map-over-output-records-1 'count-visits))
    visits))

(defun count-group-visits (size nested)
  "The records that a redisplay visits with three groups of SIZE that stay as they are."
  (with-redisplay-stream (stream)
    (let ((changing 0))
      (labels ((block-of (id value)
                 (updating-output (stream :unique-id id :cache-value value)
                   (redisplay-draw-block stream value)))
               (group (id value count)
                 (updating-output (stream :unique-id id :cache-value value)
                   (dotimes (i count)
                     (if nested
                         (updating-output (stream :unique-id i :cache-value 0)
                           (block-of :inner 1))
                         (block-of i 1)))
                   (updating-output (stream :unique-id :changing :cache-value value)
                     (multiple-value-bind (x y) (stream-cursor-position stream)
                       (draw-rectangle* stream x y (+ x 9) (+ y 9)
                                        :ink (redisplay-ink value)))))))
        (let ((record (updating-output (stream)
                        (group :first 0 size)
                        (group :second 0 size)
                        (group :small changing 2)
                        (group :last 0 size))))
          (redisplay record stream)
          (list (call-counting-visits (lambda () (redisplay record stream)))
                (progn (setf changing 1)
                       (call-counting-visits (lambda () (redisplay record stream))))))))))

(defproperty redisplay.kept-bodies-are-not-looked-at
    ((nested (gen-member t nil)) (count (gen-integer-in 5 12)))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  "Ten times as many records in the bodies that neither run nor move make no difference, when
nothing changes and when a small group changes."
  (let ((few (count-group-visits count nested))
        (many (count-group-visits (* 10 count) nested)))
    (holds (equal few many) "~S visits for groups of ~D, ~S for ten times as many"
           few count many)))

(define-generator gen-hand-edit () (lambda (value) (member value '(nil :move :add :delete)))
  (gen-member nil nil :move :add :delete))

(defun change-by-hand (stream record how)
  "Change the contents of RECORD without its body."
  (let ((contents (climi::sub-record record)))
    (ecase how
      (:add (add-output-record (with-output-to-output-record (stream)
                                 (draw-rectangle* stream 20 0 27 9 :ink +magenta+))
                               contents))
      ((:move :delete)
       (when (plusp (output-record-count contents))
         (let ((child (elt (output-record-children contents) 0)))
           (if (eq how :delete)
               (delete-output-record child contents)
               (climi::move-output-record child 5 3))))))))

(defun check-outlines (record)
  "Each highlighted record inside of RECORD has its outline where it is."
  (climi::map-over-output-records
   (lambda (inner)
     (climi::when-let ((outline (climi::get-property inner :highlight)))
       (holds (climi::same-place-p (multiple-value-list (bounding-rectangle* outline))
                                   (multiple-value-list (bounding-rectangle* inner)))
              "~S has its outline at ~S" inner (bounding-rectangle outline)))
     (check-outlines inner))
   record))

(defproperty redisplay.groups.show-what-a-repaint-shows
    ((pieces (list (gen-piece) :min-length 1 :max-length 6))
     (edits (list (gen-piece-edit) :min-length 1 :max-length 5))
     (by-hand (gen-hand-edit)) (nested (gen-member t nil)) (count (gen-integer-in 3 15)))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  "Groups of cached pieces that change, move, change places, are highlighted, or hold records
that a program moves, adds or deletes while the body around them does not run."
  (climi::with-port (port :raster :width 1 :height 1)
    (let* ((stream (make-redisplay-stream port '(64 64)))
           (*mark-value* 0)
           (pieces (mapcar #'copy-list
                           (remove-duplicates (mapcar #'realize pieces) :key #'first)))
           (lines 0)
           (hand-id nil)
           (record nil))
      (labels ((group-of (piece) (mod (first piece) 2))
               (members (group) (remove group pieces :key #'group-of :test-not #'eql))
               (show-group (group)
                 (loop for piece in (members group)
                       for (id kind value x y) = piece
                       do (updating-output (stream :unique-id id :cache-value (copy-list piece)
                                                   :cache-test #'equal)
                            (draw-piece stream kind value x y))))
               (show ()
                 (dotimes (line lines) (terpri stream))
                 (dolist (group (remove-duplicates (mapcar #'group-of pieces) :from-end t))
                   (let ((value (copy-tree (members group))))
                     (updating-output (stream :unique-id (list :group group) :id-test #'equal
                                              :cache-value value :cache-test #'equal)
                       (if nested
                           (updating-output (stream :unique-id :inner :cache-value value
                                                    :cache-test #'equal)
                             (show-group group))
                           (show-group group)))))
                 (when hand-id
                   (change-by-hand stream (piece-record climi::*current-updating-output* hand-id)
                                   by-hand))))
        (unwind-protect
             (progn
               (setf record (updating-output (stream) (show)))
               (finish-output stream)
               (dotimes (step count)
                 (let* ((edit (realize (nth (mod step (length edits)) edits)))
                        (id (first (nth (mod (second edit) (length pieces)) pieces)))
                        (piece (piece-record record id)))
                   (classify (first edit))
                   (case (first edit)
                     (:highlight
                      (highlight-output-record piece stream
                                               (if (climi::get-property piece :highlight)
                                                   :unhighlight
                                                   :highlight)))
                     (:highlight-group
                      (highlight-output-record (climi::sub-record piece) stream :highlight))
                     (:mark (setf *mark-value* (mod (third edit) *redisplay-values*)))
                     (:hide (setf lines (mod (third edit) 3)))
                     (t (setf pieces (edit-pieces pieces edit))))
                   (finish-output stream)
                   (setf hand-id (and by-hand (oddp step) id))
                   (redisplay record stream)
                   (check-outlines record)
                   (let ((shown (redisplay-image stream)))
                     (dispatch-repaint stream +everywhere+)
                     (holds (images-equal (redisplay-image stream) shown)
                            "step ~D, ~S" step edit)))))
          (destroy-redisplay-stream stream))))))

(defproperty redisplay.paints-near-the-change
    ((values (list (gen-redisplay-value) :max-length 5))
     (index (gen-integer-in 0 7)) (cached (gen-member :rows :cells)))
    (:suite :mcclim.properties.redisplay)
  "A cell gets another color and nothing moves: the other rows are not painted."
  (climi::with-port (port :raster :width 1 :height 1)
    (let* ((stream (make-redisplay-stream port '(64 200)))
           (values (list* 1 2 1 values))
           (changed (mod index (length values)))
           (inks (make-list (length values) :initial-element +red+)))
      (labels ((cell (row column)
                 (let ((ink (if (= column 1) (nth row inks) +blue+)))
                   (formatting-cell (stream)
                     (flet ((draw ()
                              (draw-rectangle* stream 0 0 10 (+ 4 (nth row values)) :ink ink)))
                       (if (eq cached :cells)
                           (updating-output (stream :unique-id column :cache-value ink) (draw))
                           (draw))))))
               (row (row)
                 (formatting-row (stream)
                   (dotimes (column 3) (cell row column))))
               (show ()
                 (formatting-table (stream)
                   (dotimes (row (length values))
                     (if (eq cached :rows)
                         (updating-output (stream :unique-id row :cache-value (nth row inks))
                           (row row))
                         (updating-output (stream :unique-id row) (row row)))))))
        (unwind-protect
             (let ((record (updating-output (stream) (show))))
               (finish-output stream)
               (setf inks (substitute-if +green+ (constantly t) inks :start changed
                                                                     :end (1+ changed))
                     *redisplay-painted* '())
               (redisplay record stream)
               (finish-output stream)
               (holds (= 1 (length *redisplay-painted*)))
               (holds (<= (bounding-rectangle-height (first *redisplay-painted*))
                          (+ 6 (nth changed values)))
                      "painted ~S" *redisplay-painted*))
          (destroy-redisplay-stream stream))))))

(defproperty redisplay.pieces-of-a-repaint-stay-apart
    ((lefts (list (gen-integer-in 0 5) :min-length 1 :max-length 6))
     (offset (gen-member 0 1/2 0.3)))
    (:suite :mcclim.properties.redisplay)
  "A repaint covers half a pixel around each piece, and nothing between the pieces."
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((stream (make-redisplay-stream port '(200 40))))
      (unwind-protect
           (let* ((pieces (loop for left in lefts
                                for x from 4 by 30
                                collect (make-rectangle* (+ x left offset) 10
                                                         (+ x left offset 6) 16)))
                  (grown (climi::region-of-whole-pixels
                          stream (reduce #'region-union pieces))))
             (holds (eq +everywhere+ (climi::region-of-whole-pixels stream +everywhere+)))
             (holds (eq +nowhere+ (climi::region-of-whole-pixels stream +nowhere+)))
             (dolist (piece pieces)
               (with-bounding-rectangle* (x1 y1 x2 y2) piece
                 (holds (region-contains-region-p
                         grown (make-rectangle* (- x1 1/2) (- y1 1/2)
                                                (+ x2 1/2) (+ y2 1/2))))
                 (holds (not (region-contains-position-p grown (- (floor x1) 2) 13)))
                 (holds (not (region-contains-position-p grown (+ (ceiling x2) 2) 13))))))
        (destroy-redisplay-stream stream)))))

;;; Changes in place

(defun copied-extent (record)
  "As Documentation/Fork/reports/redisplay-surplus.md tells applications to do it:
BOUNDING-RECTANGLE returns the record itself."
  (multiple-value-call #'make-bounding-rectangle (bounding-rectangle* record)))

(defproperty redisplay.reported-change-is-shown
    ((change (gen-member :move :delete :add)) (value (gen-redisplay-value))
     (x (gen-integer-in 0 40)) (y (gen-integer-in 0 40)))
    (:suite :mcclim.properties.redisplay)
  "A program changes what a body with a kept cache value has drawn, and reports it."
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((stream (make-redisplay-stream port '(64 64))) (inner nil))
      (unwind-protect
           (let ((record (updating-output (stream)
                           (setf inner
                                 (updating-output (stream :unique-id 1 :cache-value 1)
                                   (draw-piece stream :translucent value 10 10)
                                   (draw-piece stream :solid 1 5 5))))))
             (finish-output stream)
             (let* ((parent (climi::sub-record inner))
                    (child (elt (output-record-children parent) 0))
                    (old (copied-extent child))
                    (mode :change))
               (ecase change
                 (:move (setf (output-record-position child) (values x y)
                              mode :move))
                 (:delete (delete-output-record child parent)
                  (setf mode :delete))
                 (:add (setf child (with-output-to-output-record (stream)
                                     (draw-piece stream :solid value x y))
                             old (copied-extent child)
                             mode :add)
                  (add-output-record child parent)))
               (note-output-record-child-changed
                parent child mode nil old stream
                '() '()
                (unless (eq change :delete)
                  (list (list child (bounding-rectangle child))))
                (unless (eq change :add) (list (list child old)))
                '())
               (let ((shown (redisplay-image stream)))
                 (dispatch-repaint stream +everywhere+)
                 (holds (images-equal (redisplay-image stream) shown)))
               (redisplay record stream)
               (let ((shown (redisplay-image stream)))
                 (dispatch-repaint stream +everywhere+)
                 (holds (images-equal (redisplay-image stream) shown)))))
        (destroy-redisplay-stream stream)))))

;;; When a body runs

(defproperty redisplay.body-without-a-cache-value-runs
    ((widths (list (gen-integer-in 1 60) :min-length 2 :max-length 5))
     (test (gen-member :eql :always)))
    (:suite :mcclim.properties.redisplay)
  "A cache without a cache value is never valid, whatever the test says."
  (with-redisplay-stream (stream)
    (let* ((width (first widths))
           (test (ecase test (:eql #'eql) (:always (constantly t))))
           (record (updating-output (stream)
                     (updating-output (stream :unique-id :row :cache-test test)
                       (draw-rectangle* stream 0 0 width 5)))))
      (dolist (next (rest widths))
        (setf width next)
        (redisplay record stream)
        (holds (= next (bounding-rectangle-width record)))))))

(defproperty redisplay.all-new-runs-its-own-body-only
    ((steps (list (tuple (gen-member t nil) (gen-member t nil)) :min-length 1 :max-length 6))
     (rows (gen-integer-in 1 14)))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  "CLIM on Genera keeps the bodies inside whose cache value is the same, see
genera/when-bodies-run.lisp. The specification and Franz let them run."
  (with-redisplay-stream (stream)
    (let* ((new-p nil) (value 0) (seen 0) (width 1) (shown 1) (ran '())
           (record (updating-output (stream)
                     (updating-output (stream :unique-id :section :cache-value 0 :all-new new-p)
                       (push :section ran)
                       (dotimes (row rows)
                         (updating-output (stream :unique-id row :cache-value value)
                           (push row ran)
                           (draw-rectangle* stream 0 (* 4 row) width (+ 3 (* 4 row)))))))))
      (loop for (flag change-p) in steps
            do (setf new-p flag ran '())
               (incf width)
               (when change-p (incf value))
               (redisplay record stream)
               (let ((inside-p (and flag (/= value seen))))
                 (classify (cond (inside-p :inside-too) (flag :own-body) (t :kept)))
                 (when inside-p (setf seen value shown width))
                 (holds (equal (reverse ran)
                               (append (when flag (list :section))
                                       (when inside-p (alexandria:iota rows)))))
                 (holds (= shown (bounding-rectangle-width record))))))))

(defproperty redisplay.ordinary-record-is-replayed
    ((kind (gen-member :leaf :group :cached)) (value (gen-redisplay-value))
     (x (gen-integer-in 0 30)) (y (gen-integer-in 0 30)))
    (:suite :mcclim.properties.redisplay)
  "To redisplay a record that no UPDATING-OUTPUT has made is to replay it."
  (with-redisplay-stream (stream)
    (let* ((ran 0)
           (record (with-new-output-record (stream)
                     (if (eq kind :cached)
                         (updating-output (stream :unique-id :piece)
                           (incf ran)
                           (draw-piece stream :solid value x y))
                         (draw-piece stream :solid value x y))))
           (record (if (eq kind :leaf) (elt (output-record-children record) 0) record))
           (records (long-description (stream-output-history stream)))
           (image (redisplay-image stream)))
      (with-output-recording-options (stream :record nil :draw t)
        (draw-rectangle* stream 0 0 64 64 :ink +white+))
      (holds (not (images-equal image (redisplay-image stream))))
      (redisplay record stream)
      (holds (images-equal image (redisplay-image stream)))
      (holds (= ran (if (eq kind :cached) 1 0)))
      (holds (equal records (long-description (stream-output-history stream)))))))

;;; What the caches hold

(defproperty redisplay.decached-record-is-not-found
    ((test (gen-member 'eq 'eql 'equal 'equalp)) (other-test (gen-member 'eq 'eql 'equal 'equalp))
     (others (gen-integer-in 0 14)))
    (:suite :mcclim.properties.redisplay)
  "Records in one cache may compare their ids with different functions."
  (with-redisplay-stream (stream)
    (flet ((show (id test)
             (updating-output (stream :unique-id id :id-test (fdefinition test))
               (draw-rectangle* stream 0 0 5 5)))
           (find-record (id test)
             (find-child-output-record stream nil 'updating-output-record
                                       :unique-id id :unique-id-test (fdefinition test))))
      (let ((record (show :record test))
            (records (loop for id below others collect (show id other-test))))
        (holds (eq record (find-record :record test)))
        (decache-child-output-record stream record t)
        (holds (null (find-record :record test)))
        (loop for other in records
              for id from 0
              do (holds (eq other (find-record id other-test))))
        (let ((new (show :record test)))
          (holds (not (eq new record)))
          (decache-child-output-record stream record t)
          (holds (eq new (find-record :record test))))))))

(defproperty redisplay.output-after-a-clear-is-new
    ((cleared (gen-member :history :group :group-in-group)) (before (gen-redisplay-value))
     (after (gen-redisplay-value)) (count (gen-integer-in 1 12)))
    (:suite :mcclim.properties.redisplay)
  "What CLEAR-OUTPUT-RECORD has removed does not come back, and does not hinder new output."
  (with-redisplay-stream (stream port)
    (let ((full (make-redisplay-stream port '(64 64)))
          (outer nil))
      (flet ((show (stream value)
               (dotimes (id count)
                 (updating-output (stream :unique-id id :cache-value value)
                   (draw-piece stream :solid value (* 4 id) (* 3 id))))))
        (unwind-protect
             (progn
               (ecase cleared
                 (:history (show stream before)
                  (setf outer (stream-output-history stream)))
                 (:group (setf outer (with-new-output-record (stream) (show stream before))))
                 (:group-in-group
                  (setf outer (with-new-output-record (stream)
                                (with-new-output-record (stream) (show stream before))))))
               (clear-output-record outer)
               (dispatch-repaint stream +everywhere+)
               (when (eq cleared :history)
                 (dotimes (id count)
                   (holds (null (find-child-output-record
                                 stream nil 'updating-output-record
                                 :unique-id id :unique-id-test #'eql)))))
               (show stream after)
               (show full after)
               (holds (images-equal (redisplay-image full) (redisplay-image stream)))
               (let ((shown 0))
                 (climi::map-over-updating-output
                  (lambda (record) (declare (ignore record)) (incf shown))
                  (stream-output-history stream) nil)
                 (holds (= count shown))))
          (destroy-redisplay-stream full))))))

;;; What is laid out on its own does not stand on the baseline of the line around it, and of
;;; several text records on a line not all move by the same distance.

(defun write-unrecorded (stream)
  (with-output-recording-options (stream :record nil :draw nil)
    (with-text-size (stream 40)
      (write-string "BIG" stream))))

(defun draw-line-layout (stream kind)
  (flet ((lines (stream)
           (format stream "one~%two")))
    (ecase kind
      (:table (formatting-table (stream :move-cursor nil)
                (formatting-row (stream)
                  (formatting-cell (stream) (lines stream)))))
      (:item-list (formatting-item-list (stream :move-cursor nil)
                    (formatting-cell (stream) (lines stream))))
      (:border (surrounding-output-with-border (stream :move-cursor nil) (lines stream)))
      ((:records :presented)
       (with-text-size (stream 8)
         (write-string "x" stream))
       (if (eq kind :records)
           (stream-close-text-output-record stream)
           (with-output-as-presentation (stream 2 'integer)
             (write-string "p" stream)))
       (with-text-size (stream 48)
         (write-string "Y" stream)))
      (:large-then-small
       (with-text-size (stream 48)
         (write-string "" stream)
         (with-text-size (stream 8)
           (write-string "x" stream))))
      (:graphics (write-string "x" stream)
       (with-room-for-graphics (stream)
         (draw-rectangle* stream 0 0 8 40)))
      (:placed (stream-increment-cursor-position stream 0 20)
       (write-string "x" stream))
      (:drawing-below (format stream "one~%")
       (draw-rectangle* stream 150 150 200 180))
      ((:drawing-from-start :column :first-line-again :far-below :left-far-below)
       (multiple-value-bind (x y) (stream-cursor-position stream)
         (write-string "one" stream)
         (ecase kind
           (:drawing-from-start
            (terpri stream)
            (draw-rectangle* stream x (+ y 60) (+ x 20) (+ y 80)))
           (:column
            (setf (stream-cursor-position stream) (values (+ x 60) y)))
           (:first-line-again
            (format stream "~%two")
            (setf (stream-cursor-position stream) (values (+ x 60) y)))
           ((:far-below :left-far-below)
            (format stream "~%two")
            (setf (stream-cursor-position stream) (values (+ x 60) (+ y 100)))
            (when (eq kind :left-far-below)
              (leave-a-body stream))))))
      (:baseline (setf (stream-baseline stream) 60)
       (write-string "one" stream))
      (:baseline-of-the-cursor (write-string "one" stream)
       (stream-close-text-output-record stream)
       (setf (climi::cursor-offset-y (stream-text-cursor stream)) 60))
      (:unrecorded-after (write-string "one" stream)
       (write-unrecorded stream))
      (:unrecorded-before (write-unrecorded stream)
       (format stream "one~%two"))
      (:graph (format-graph-from-roots '(1) (lambda (node stream)
                                              (declare (ignore node))
                                              (lines stream))
                                       (constantly '()) :stream stream :move-cursor nil)))))

(defproperty redisplay.line.kept-layout-keeps-its-place
    ((kind (gen-member :table :item-list :border :graph :records :presented :large-then-small
                       :graphics :placed :drawing-below :drawing-from-start :column
                       :first-line-again :far-below :left-far-below :baseline :baseline-of-the-cursor
                       :unrecorded-after :unrecorded-before))
     (around (gen-member nil :presentation))
     (heights (list (gen-integer-in 4 48) :min-length 2 :max-length 4)))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (classify kind)
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((stream (make-redisplay-stream port '(200 200)))
          (fresh (make-redisplay-stream port '(200 200))))
      (flet ((display (stream height)
               (with-drawing-options (stream :text-style *redisplay-text-style*)
                 (updating-output (stream :unique-id :box :cache-value height)
                   (with-room-for-graphics (stream)
                     (draw-rectangle* stream 0 0 30 height)))
                 (updating-output (stream :unique-id :layout :cache-value 1)
                   (if around
                       (with-output-as-presentation (stream 1 'integer)
                         (draw-line-layout stream kind))
                       (draw-line-layout stream kind)))
                 (format stream "end~%next"))))
        (let* ((height (first heights))
               (record (updating-output (stream :unique-id :all) (display stream height))))
          (dolist (next (rest heights))
            (setf height next)
            (redisplay record stream)
            (window-clear fresh)
            (updating-output (fresh :unique-id :all) (display fresh height))
            (finish-output fresh)
            (holds (zerop (image-diff-count (redisplay-image stream) (redisplay-image fresh)))
                   "Another picture with ~D" height))))
      (destroy-redisplay-stream stream)
      (destroy-redisplay-stream fresh))))

(defun draw-after-border (stream text body-kept-p after-kept-p)
  (flet ((body () (write-string text stream))
         (after () (write-string "after" stream)))
    (surrounding-output-with-border (stream)
      (if body-kept-p
          (updating-output (stream :unique-id :body :cache-value text :cache-test #'equal)
            (body))
          (body)))
    (if after-kept-p
        (updating-output (stream :unique-id :after :cache-value 1)
          (after))
        (after))
    (terpri stream)
    (updating-output (stream :unique-id :below :cache-value 1)
      (write-string "below" stream))))

(defproperty redisplay.line.text-follows-a-border-that-grows
    ((texts (list (gen-member "x" "xwwwwwwww" (format nil "x~%x~%x") (format nil "xwww~%x"))
                  :min-length 2 :max-length 4))
     (body-kept-p (gen-member nil t))
     (after-kept-p (gen-member nil t)))
    (:suite :mcclim.properties.redisplay)
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((stream (make-redisplay-stream port '(300 200)))
          (fresh (make-redisplay-stream port '(300 200))))
      (flet ((display (stream text)
               (with-drawing-options (stream :text-style *redisplay-text-style*)
                 (draw-after-border stream text body-kept-p after-kept-p))))
        (let* ((text (first texts))
               (record (updating-output (stream :unique-id :all) (display stream text))))
          (dolist (next (rest texts))
            (setf text next)
            (redisplay record stream)
            (window-clear fresh)
            (updating-output (fresh :unique-id :all) (display fresh text))
            (finish-output fresh)
            (holds (zerop (image-diff-count (redisplay-image stream) (redisplay-image fresh)))
                   "Another picture with ~S" text))))
      (destroy-redisplay-stream stream)
      (destroy-redisplay-stream fresh))))

(defproperty redisplay.line.kept-text-has-the-height-of-its-own-style
    ((sizes (list (gen-integer-in 8 30) :min-length 2 :max-length 4))
     (style-around (gen-integer-in 8 48))
     (size (gen-member nil 8 14 24)))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((stream (make-redisplay-stream port '(200 200)))
          (fresh (make-redisplay-stream port '(200 200)))
          (runs 0))
      (flet ((display (stream before)
               (with-drawing-options (stream :text-style *redisplay-text-style*)
                 (with-text-size (stream before)
                   (write-string "ag" stream))
                 (with-text-size (stream style-around)
                   (updating-output (stream :unique-id :kept :cache-value 1)
                     (incf runs)
                     (when size
                       (with-text-size (stream size)
                         (write-string "x" stream)))))
                 (write-string "end" stream)
                 (terpri stream)
                 (write-string "next" stream))))
        (let* ((before (first sizes))
               (record (updating-output (stream :unique-id :all) (display stream before))))
          (dolist (next (rest sizes))
            (setf before next
                  runs 0)
            (redisplay record stream)
            (holds (or (null size) (zerop runs)) "The body ran for ~D." before)
            (window-clear fresh)
            (updating-output (fresh :unique-id :all) (display fresh before))
            (finish-output fresh)
            (holds (zerop (image-diff-count (redisplay-image stream) (redisplay-image fresh)))
                   "Another picture with ~D" before))))
      (destroy-redisplay-stream stream)
      (destroy-redisplay-stream fresh))))

;;; Output that is not recorded is drawn as the drawing options around it say.

(defun call-with-options-around (stream options function)
  (if (null options)
      (funcall function stream)
      (flet ((inside (stream)
               (call-with-options-around stream (rest options) function)))
        (ecase (first options)
          (:ink (with-drawing-options (stream :ink +red+) (inside stream)))
          (:line-style (with-drawing-options (stream :line-thickness 5) (inside stream)))
          (:text-style (with-text-size (stream 24) (inside stream)))
          (:transformation (with-translation (stream 10 7) (inside stream)))
          (:clipping-region
           (with-drawing-options (stream :clipping-region (make-rectangle* 8 8 34 40))
             (inside stream)))))))

(defun gen-options-around ()
  (generator (list (gen-member :ink :line-style :text-style :transformation :clipping-region)
                   :min-length 1 :max-length 3)))

(defproperty redisplay.unrecorded-output.has-the-options-around-it
    ((options (gen-options-around)))
    (:suite :mcclim.properties.redisplay)
  (climi::with-port (port :raster :width 1 :height 1)
    (flet ((image (record)
             (let ((stream (make-redisplay-stream port '(80 60))))
               (unwind-protect
                    (progn
                      (call-with-options-around
                       stream options
                       (lambda (stream)
                         (with-output-recording-options (stream :record record :draw t)
                           (draw-rectangle* stream 4 4 24 20)
                           (draw-line* stream 4 30 40 30)
                           (draw-text* stream "ag" 30 20)
                           (setf (stream-cursor-position stream) (values 20 25))
                           (write-string "ag" stream))))
                      (redisplay-image stream))
                 (destroy-redisplay-stream stream)))))
      (holds (zerop (image-diff-count (image t) (image nil)))))))

;;; Animations open a body for each shape, so one without options has to be cheap.

(defun bytes-of-unrecorded-bodies (stream count)
  (let ((before (sb-ext:get-bytes-consed)))
    (dotimes (index count)
      (with-output-recording-options (stream :record nil :draw t)))
    (- (sb-ext:get-bytes-consed) before)))

(defproperty redisplay.unrecorded-output.allocates-little-without-options
    ((count (gen-integer-in 2000 4000)))
    (:suite :mcclim.properties.redisplay)
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((stream (make-redisplay-stream port '(80 60))))
      (unwind-protect
           (progn
             (bytes-of-unrecorded-bodies stream 10)
             (holds (< (bytes-of-unrecorded-bodies stream count) (* 128 count))))
        (destroy-redisplay-stream stream)))))

(defun set-stream-option (stream option)
  (ecase option
    (:ink (setf (medium-ink stream) +red+))
    (:line-style (setf (medium-line-style stream) (make-line-style :thickness 5)))
    (:text-style (setf (medium-text-style stream) (make-text-style :serif :bold 24)))
    (:transformation
     (setf (medium-transformation stream) (make-translation-transformation 10 7)))
    (:clipping-region
     (setf (medium-clipping-region stream) (make-rectangle* 8 8 34 40)))))

(defproperty redisplay.unrecorded-output.leaves-the-options-as-they-were
    ((options (gen-options-around)))
    (:suite :mcclim.properties.redisplay)
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((stream (make-redisplay-stream port '(80 60))))
      (unwind-protect
           (flet ((options-now ()
                    (climi::window-options (climi::%sheet-medium stream) stream)))
             (let ((plain (options-now)))
               (with-output-recording-options (stream :record nil :draw t)
                 (dolist (option options)
                   (set-stream-option stream option))
                 (let ((set (options-now)))
                   (holds (not (equal plain set)))
                   (with-output-recording-options (stream :record t :draw t)
                     (with-output-recording-options (stream :record nil :draw t)
                       (setf (medium-ink stream) +green+)))
                   (holds (equal set (options-now)))))
               (holds (equal plain (options-now)))))
        (destroy-redisplay-stream stream)))))

;;; A repaint shows the same whatever the program is drawing at that moment.

(defun repaint-in-the-midst (stream how region)
  (ecase how
    (:finish-output (climi::stream-add-dirty-region stream region)
     (finish-output stream))
    (:handle-repaint (handle-repaint stream region))
    (:dispatch-repaint (dispatch-repaint stream region))))

(defproperty redisplay.repaint.ignores-the-options-around-it
    ((options (gen-options-around)) (record (gen-member t nil))
     (order (gen-member :inside :outside))
     (how (gen-member :finish-output :handle-repaint :dispatch-repaint)))
    (:suite :mcclim.properties.redisplay)
  (climi::with-port (port :raster :width 1 :height 1)
    (flet ((image (options paint-p)
             (let ((stream (make-redisplay-stream port '(80 60))))
               (unwind-protect
                    (flet ((paint (stream)
                             (when paint-p
                               (repaint-in-the-midst stream how (make-rectangle* 10 10 50 44)))))
                      (draw-rectangle* stream 4 4 30 30 :ink +blue+)
                      (draw-line* stream 4 40 60 20)
                      (draw-text* stream "ag" 30 30)
                      (finish-output stream)
                      (with-output-recording-options (stream :record nil :draw t)
                        (draw-rectangle* stream 2 2 80 60 :ink +green+))
                      (ecase order
                        (:inside
                         (with-output-recording-options (stream :record record :draw t)
                           (call-with-options-around stream options #'paint)))
                        (:outside
                         (call-with-options-around
                          stream options
                          (lambda (stream)
                            (with-output-recording-options (stream :record record :draw t)
                              (paint stream))))))
                      (redisplay-image stream))
                 (destroy-redisplay-stream stream)))))
      (let ((expected (image '() t)))
        (holds (plusp (image-diff-count expected (image '() nil))))
        (holds (zerop (image-diff-count expected (image options t))))))))

;;; Output that is empty has no place, and nothing is painted for it.

(defun write-empty-output (stream kind)
  (flet ((point (ink)
           (draw-rectangle* stream 20 20 20 20 :ink ink)))
    (ecase kind
      (:group (with-new-output-record (stream)))
      (:nested (with-new-output-record (stream)
                 (with-new-output-record (stream))
                 (with-new-output-record (stream))))
      (:clipping (with-drawing-options (stream :clipping-region (make-rectangle* 9 9 40 40))))
      (:kept (updating-output (stream :unique-id :empty :cache-value t)))
      (:invisible (point +transparent-ink+))
      (:invisible-inside (with-new-output-record (stream)
                           (point +transparent-ink+)))
      (:point (point +red+))
      (:point-inside (with-new-output-record (stream)
                       (point +red+))))))

(defproperty redisplay.only-what-draws-is-painted
    ((kind (gen-member :group :nested :clipping :kept :invisible :invisible-inside
                       :point :point-inside))
     (erase-p (gen-member t nil)))
    (:suite :mcclim.properties.redisplay)
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((stream (make-redisplay-stream port '(64 64))))
      (unwind-protect
           (progn
             (when erase-p
               (write-empty-output stream kind))
             (finish-output stream)
             (setf *redisplay-painted* '())
             (if erase-p
                 (erase-output-record (elt (output-record-children (stream-output-history stream))
                                           0)
                                      stream)
                 (write-empty-output stream kind))
             (finish-output stream)
             (holds (eq (null *redisplay-painted*)
                        (not (member kind '(:point :point-inside))))
                    "painted ~S" *redisplay-painted*))
        (destroy-redisplay-stream stream)))))

;;; The frame of a highlighted presentation is where the presentation is, however that has moved,
;;; and it goes with the presentation.

(eval-when (:compile-toplevel :load-toplevel :execute)
  (define-presentation-type marked-integer () :inherit-from 'integer))

(define-presentation-method highlight-presentation ((type marked-integer) record stream state)
  "A drawing of its own that is larger than the record."
  (when (eq state :highlight)
    (with-bounding-rectangle* (x1 y1 x2 y2) record
      (draw-rectangle* stream (- x1 3) (- y1 2) (+ x2 6) (+ y2 4) :filled nil :ink +red+))))

(define-generator gen-highlight-step () #'listp
  (frequency
   (3 (tuple (gen-member :lines) (gen-integer-in 0 3)))
   (2 (tuple (gen-member :move) (gen-integer-in 0 30) (gen-integer-in 0 30)))
   (2 (tuple (gen-member :move-group) (gen-integer-in 0 30) (gen-integer-in 0 30)))
   (1 (tuple (gen-member :move-all) (gen-integer-in 0 30) (gen-integer-in 0 30)))
   (1 (tuple (gen-member :unhighlight :highlight)))
   (1 (tuple (gen-member :repaint)))))

(defun find-record-if (test record)
  (labels ((visit (record)
             (when (funcall test record)
               (return-from find-record-if record))
             (climi::map-over-output-records #'visit record)))
    (visit record)
    nil))

(defun highlighted-stream (port box type steps end)
  "A stream with a presentation that is highlighted and moved by STEPS, and the presentation."
  (let* ((stream (make-redisplay-stream port '(260 260)))
         (lines 0)
         (version 1)
         (shown-p t)
         (record (updating-output (stream)
                   (dotimes (index lines)
                     (terpri stream))
                   (when shown-p
                     (updating-output (stream :unique-id :group :cache-value version)
                       (updating-output (stream :unique-id :inner :cache-value version)
                         (format stream "above~%")
                         (with-output-as-presentation (stream 1 type :single-box box)
                           (write-string "present" stream))
                         (terpri stream))))))
         (presentation (find-record-if #'presentationp record))
         (group (output-record-parent presentation)))
    (flet ((move (record dx dy)
             (let ((region (climi::copy-bounding-rectangle record)))
               (multiple-value-bind (x y) (output-record-position record)
                 (setf (output-record-position record) (values (+ x dx) (+ y dy))))
               (dispatch-repaint stream region)
               (dispatch-repaint stream (climi::copy-bounding-rectangle record))))
           (take-out (record)
             (delete-output-record record (output-record-parent record))
             (dispatch-repaint stream (climi::copy-bounding-rectangle record))))
      (highlight-output-record presentation stream :highlight)
      (dolist (step steps)
        (destructuring-bind (operation &rest arguments) step
          (ecase operation
            (:lines (setf lines (first arguments))
             (redisplay record stream))
            (:move (apply #'move presentation arguments))
            (:move-group (apply #'move group arguments))
            (:move-all (apply #'move (stream-output-history stream) arguments))
            ((:highlight :unhighlight)
             (highlight-output-record presentation stream operation))
            (:repaint (dispatch-repaint stream +everywhere+))))
        (finish-output stream))
      (ecase end
        (:stay)
        (:delete (take-out presentation))
        (:delete-group (take-out group))
        (:rewrite (incf version)
         (redisplay record stream))
        (:leave-out (setf shown-p nil)
         (redisplay record stream))
        (:clear (window-clear stream)))
      (finish-output stream)
      (values stream presentation))))

(defproperty redisplay.highlight.is-where-the-presentation-is
    ((box (gen-member t nil :position :highlighting)) (type (gen-member 'integer 'marked-integer))
     (steps (list (gen-highlight-step) :max-length 5)))
    (:suite :mcclim.properties.redisplay)
  (climi::with-port (port :raster :width 1 :height 1)
    (multiple-value-bind (stream presentation) (highlighted-stream port box type steps :stay)
      (unwind-protect
           (flet ((image-after (state)
                    (highlight-output-record presentation stream state)
                    (dispatch-repaint stream +everywhere+)
                    (finish-output stream)
                    (redisplay-image stream)))
             (let ((highlighted-p (not (eq :unhighlight
                                           (first (find-if (lambda (step)
                                                             (member (first step)
                                                                     '(:highlight :unhighlight)))
                                                           steps :from-end t)))))
                   (found (redisplay-image stream))
                   (plain (image-after :unhighlight))
                   (drawn (progn
                            (with-output-recording-options (stream :record nil :draw t)
                              (climi::highlight-presentation
                               presentation (presentation-type presentation) stream :highlight))
                            (finish-output stream)
                            (redisplay-image stream)))
                   (highlighted (image-after :highlight)))
               (holds (plusp (image-diff-count plain highlighted)))
               (when (member box '(t :highlighting))
                 (holds (zerop (image-diff-count drawn highlighted))))
               (holds (zerop (image-diff-count found (if highlighted-p highlighted plain))))))
        (destroy-redisplay-stream stream)))))

(defproperty redisplay.highlight.goes-with-the-presentation
    ((box (gen-member t nil :position :highlighting)) (type (gen-member 'integer 'marked-integer))
     (steps (list (gen-highlight-step) :max-length 3))
     (end (gen-member :delete :delete-group :rewrite :leave-out :clear)))
    (:suite :mcclim.properties.redisplay)
  (climi::with-port (port :raster :width 1 :height 1)
    (flet ((image (steps)
             (let ((stream (highlighted-stream port box type steps end)))
               (unwind-protect (redisplay-image stream)
                 (destroy-redisplay-stream stream)))))
      (holds (zerop (image-diff-count (image steps)
                                      (image (append steps '((:unhighlight))))))))))

;;; A record of a program that is based on OUTPUT-RECORD alone has none of our slots.

(defclass highlight-own-group (output-record)
  ((parent :initform nil :accessor output-record-parent)
   (children :initform '() :accessor output-record-children)))

(defmethod bounding-rectangle* ((group highlight-own-group))
  (alexandria:if-let ((children (output-record-children group)))
    (bounding-rectangle* (reduce #'region-union children :key #'bounding-rectangle))
    (values 0 0 0 0)))

(defmethod add-output-record (child (group highlight-own-group))
  (push child (output-record-children group))
  (setf (output-record-parent child) group))

(defmethod recompute-extent-for-changed-child ((group highlight-own-group) child x1 y1 x2 y2)
  (declare (ignore child x1 y1 x2 y2))
  group)

(defproperty redisplay.highlight.moves-inside-a-record-of-the-program
    ((dx (gen-integer-in -20 30)) (dy (gen-integer-in -20 30)))
    (:suite :mcclim.properties.redisplay)
  (climi::with-port (port :raster :width 1 :height 1)
    (multiple-value-bind (stream presentation)
        (highlighted-stream port t 'marked-integer '() :stay)
      (unwind-protect
           (let ((drawing (climi::get-property presentation :highlight-record))
                 (group (make-instance 'highlight-own-group)))
             (delete-output-record drawing (output-record-parent drawing))
             (add-output-record drawing group)
             (multiple-value-bind (x y) (output-record-position drawing)
               (climi::move-output-record presentation dx dy)
               (multiple-value-bind (new-x new-y) (output-record-position drawing)
                 (holds (redisplay-equal (list (+ x dx) (+ y dy)) (list new-x new-y))
                        "The drawing went from ~S to ~S" (list x y) (list new-x new-y)))))
        (destroy-redisplay-stream stream)))))

(defproperty redisplay.highlight.leaves-no-outline-in-empty-space
    ((space (gen-integer-in 0 20)) (lines (gen-integer-in 0 3)) (shown-p (gen-member t nil)))
    (:suite :mcclim.properties.redisplay)
  "The outline of a group runs around the space in it, where its body draws nothing."
  (climi::with-port (port :raster :width 1 :height 1)
    (let* ((stream (make-redisplay-stream port '(120 120)))
           (group nil)
           (above 0)
           (show-p t)
           (record (updating-output (stream)
                     (dotimes (index above)
                       (terpri stream))
                     (when show-p
                       (updating-output (stream :unique-id :body :cache-value 1)
                         (setf group (with-new-output-record (stream)
                                       (draw-rectangle* stream 10 0 (+ 30 space) (+ 20 space)
                                                        :ink +transparent-ink+)
                                       (draw-rectangle* stream 12 2 28 18 :ink +red+)))
                         (terpri stream))))))
      (unwind-protect
           (progn
             (highlight-output-record group stream :highlight)
             (finish-output stream)
             (setf above lines show-p shown-p)
             (redisplay record stream)
             (finish-output stream)
             (let ((shown (redisplay-image stream)))
               (dispatch-repaint stream +everywhere+)
               (holds (images-equal (redisplay-image stream) shown))))
        (destroy-redisplay-stream stream)))))
