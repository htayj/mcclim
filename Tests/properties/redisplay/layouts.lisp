(cl:in-package #:clim-properties)

;;; Tables that change in every way between two redisplays, and what a layout does to them.

(defstruct (changing-model (:copier nil))
  (rows '()) (next-id 0) (spacing 4) (style :normal) (offset 0) (sizes '((200 160) (120 90))))

(defun changing-new-id (model)
  (incf (changing-model-next-id model)))

(defun changing-start-model (rows)
  "Each row is a list of its number and its cells, and each cell of its number and its content."
  (let ((model (make-changing-model)))
    (setf (changing-model-rows model)
          (loop for row in rows
                collect (cons (changing-new-id model)
                              (loop for content in row
                                    collect (list (changing-new-id model) content)))))
    model))

(define-generator gen-changing-content () #'symbolp
  (gen-member :word :other-word :long :lines :box :nothing :table :items :bordered :clipped
              :shade))

(define-generator gen-changing-step () #'listp
  (frequency
   (2 (tuple (gen-member :nothing)))
   (6 (tuple (gen-member :set) (gen-integer-in 0 5) (gen-integer-in 0 3) (gen-changing-content)))
   (2 (tuple (gen-member :add-row :drop-row :drop-cell) (gen-integer-in 0 5)))
   (2 (tuple (gen-member :add-cell) (gen-integer-in 0 5) (gen-integer-in 0 3)
             (gen-changing-content)))
   (2 (tuple (gen-member :move-cell) (gen-integer-in 0 9) (gen-integer-in -9 9)
             (gen-integer-in -9 9)))
   (1 (tuple (gen-member :spacing :offset) (gen-integer-in 0 12)))
   (1 (tuple (gen-member :style :size)))))

(defun changing-insert (new index list)
  (let ((index (min index (length list))))
    (append (subseq list 0 index) (list new) (nthcdr index list))))

(defun changing-cells (record)
  (append (when (cell-output-record-p record) (list record))
          (let ((children '()))
            (map-over-output-records (lambda (child) (push child children)) record)
            (mapcan #'changing-cells (nreverse children)))))

(defun changing-change (model stream record step)
  "Change MODEL, or what is recorded, by STEP."
  (symbol-macrolet ((rows (changing-model-rows model)))
    (setf rows (copy-tree rows))
    (destructuring-bind (kind &optional (a 0) (b 0) content) step
      (let ((row (when rows (nth (mod a (length rows)) rows))))
        (ecase kind
          (:nothing)
          (:set (when (rest row)
                  (setf (second (nth (mod b (length (rest row))) (rest row))) content)))
          (:add-row (setf rows (changing-insert (list (changing-new-id model)
                                                    (list (changing-new-id model) :word)
                                                    (list (changing-new-id model) :box))
                                              a rows)))
          (:drop-row (setf rows (remove row rows)))
          (:add-cell (when row
                       (setf (rest row) (changing-insert (list (changing-new-id model) content)
                                                       b (rest row)))))
          (:drop-cell (when row (setf (rest row) (rest (rest row)))))
          (:move-cell
           (let ((cells (changing-cells record)))
             (when cells
               (let ((cell (nth (mod a (length cells)) cells)))
                 (multiple-value-bind (x y) (output-record-position cell)
                   (setf (output-record-position cell) (values (+ x b) (+ y content))))))))
          (:spacing (setf (changing-model-spacing model) a))
          (:offset (setf (changing-model-offset model) a))
          (:style (setf (changing-model-style model)
                        (if (eq (changing-model-style model) :normal) :very-large :normal)))
          (:size (setf (changing-model-sizes model) (reverse (changing-model-sizes model)))
           (redisplay-set-size stream (first (changing-model-sizes model)))))))))

(defun changing-draw-content (stream content)
  (ecase content
    (:word (write-string "ab" stream))
    (:other-word (write-string "ba" stream))
    (:long (write-string "much longer" stream))
    (:lines (write-line "one" stream) (write-string "two" stream))
    (:box (draw-rectangle* stream 3 2 20 14 :ink +red+))
    (:nothing)
    (:items (formatting-item-list (stream :n-columns 2)
              (formatting-cell (stream) (write-string "x" stream))
              (formatting-cell (stream) (draw-rectangle* stream 0 0 6 6 :ink +blue+))))
    (:bordered (surrounding-output-with-border (stream) (write-string "in" stream)))
    (:clipped (with-drawing-options (stream :clipping-region (make-rectangle* 4 3 9 9))
                (draw-rectangle* stream 1 1 20 7 :ink +red+)))
    ;; The clip holds no part of the rectangle, only the center of a pixel that it covers in part.
    (:shade (with-drawing-options (stream :clipping-region (make-rectangle* 209/20 2 16 10))
              (draw-rectangle* stream 2 2 52/5 10 :ink +red+)))
    (:table (formatting-table (stream)
              (formatting-row (stream)
                (formatting-cell (stream) (write-string "in" stream))
                (formatting-cell (stream) (draw-rectangle* stream 0 0 6 6 :ink +blue+)))))))

(defun changing-display (stream model shape around cached align)
  (let ((style (changing-model-style model)) (spacing (changing-model-spacing model)))
    (labels ((cached-p (kind)
               (member cached (list kind :both)))
             (cell (cell)
               (destructuring-bind (id content) cell
                 (flet ((body ()
                          (formatting-cell (stream :align-x (first align) :align-y (second align))
                            (changing-draw-content stream content))))
                   (if (cached-p :cells)
                       (updating-output (stream :unique-id id :cache-value (list content style)
                                                :cache-test #'equal)
                         (body))
                       (body)))))
             (row (row)
               (flet ((body ()
                        (if (eq shape :columns)
                            (formatting-column (stream) (mapc #'cell (rest row)))
                            (formatting-row (stream) (mapc #'cell (rest row))))))
                 (if (cached-p :rows)
                     (updating-output (stream :unique-id (first row)
                                              :cache-value (list row style) :cache-test #'equal)
                       (body))
                     (body))))
             (table ()
               (if (eq shape :items)
                   (formatting-item-list (stream :n-columns 2 :x-spacing spacing
                                                 :y-spacing spacing)
                     (dolist (row (changing-model-rows model))
                       (mapc #'cell (rest row))))
                   (formatting-table (stream :x-spacing spacing :y-spacing spacing
                                             :multiple-columns (and (eq shape :several) 2)
                                             :equalize-column-widths (eq shape :equal))
                     (mapc #'row (changing-model-rows model))))))
      (with-text-size (stream style)
        (setf (stream-cursor-position stream) (values (changing-model-offset model) 5))
        (ecase around
          (:plain (table))
          (:border (surrounding-output-with-border (stream) (table)))
          (:presentation (with-output-as-presentation (stream model 'expression) (table)))
          (:turned (with-rotation (stream (/ pi 2)) (table)))
          (:slanted (with-rotation (stream 3/10) (table)))
          (:scaled (with-scaling (stream 2 3/2) (table))))
        (write-string "after" stream)))))

(define-generator gen-changing-align () #'listp
  (tuple (gen-member :left :right :center) (gen-member :top :bottom :center :baseline)))

(defun changing-call-with-steps (function rows steps shape around cached align)
  "Show ROWS and redisplay after each of STEPS. Call FUNCTION with the stream, the record and the
step, which is :FIRST for the first display."
  (climi::with-port (port :raster :width 1 :height 1)
    (let* ((model (changing-start-model rows))
           (stream (make-redisplay-stream port (first (changing-model-sizes model)))))
      (unwind-protect
           (let ((record (updating-output (stream :unique-id :document)
                           (changing-display stream model shape around cached align))))
             (finish-output stream)
             (funcall function stream record :first)
             (dolist (step steps)
               (classify (first step))
               (changing-change model stream record step)
               (redisplay record stream)
               (finish-output stream)
               (funcall function stream record step)))
        (destroy-redisplay-stream stream)))))

;;; The end of a layout computes only the extents that it can have changed. Computing all of them
;;; after it changes nothing. The place of an empty record does not matter.

(defun changing-compounds (record)
  (when (typep record 'climi::compound-output-record)
    (cons record
          (let ((children '()))
            (map-over-output-records (lambda (child) (push child children)) record)
            (mapcan #'changing-compounds (nreverse children))))))

(defun changing-edges (record)
  (if (climi::null-bounding-rectangle-p record)
      '(:empty)
      (mapcar #'redisplay-round (multiple-value-list (bounding-rectangle* record)))))

(defun changing-path (record)
  (loop for parent = record then (output-record-parent parent)
        while parent collect (class-name (class-of parent))))

(defun changing-call-computing-all-extents (function report)
  "Call FUNCTION. Call REPORT with each record whose extent a layout leaves wrong, and with its
edges before and after all extents are computed."
  (sb-int:encapsulate
   'climi::finish-moving-cells 'compute-all
   (lambda (finish record around)
     (multiple-value-prog1 (funcall finish record around)
       (let ((left (loop for compound in (changing-compounds record)
                         collect (cons compound (changing-edges compound)))))
         (climi::tree-recompute-extent record)
         (loop for (compound . edges) in left
               for right = (changing-edges compound)
               unless (redisplay-equal edges right)
                 do (funcall report compound edges right))))))
  (unwind-protect (funcall function)
    (sb-int:unencapsulate 'climi::finish-moving-cells 'compute-all)))

(defun changing-shade-p (record)
  "Whether a clipped record in RECORD shows only a pixel that its contents cover in part."
  (some (lambda (compound)
          (and (typep compound 'climi::clipping-output-record)
               (< 0 (bounding-rectangle-width compound) 1)))
        (changing-compounds record)))

(defproperty redisplay.layout.leaves-every-extent-right
    ((rows (list (list (gen-changing-content) :min-length 1 :max-length 3)
                 :min-length 1 :max-length 4))
     (steps (list (gen-changing-step) :max-length 5))
     (shape (gen-member :rows :rows :columns :several :equal :items))
     (around (gen-member :plain :border :presentation :turned :slanted :scaled))
     (cached (gen-member :rows :cells :both :none)) (align (gen-changing-align)))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (let ((corrected '()))
    (changing-call-computing-all-extents
     (lambda ()
       (changing-call-with-steps
        (lambda (stream record step)
          (declare (ignore stream))
          (when (changing-shade-p record) (classify :shade))
          (holds (null corrected) "after ~S ~D extents are wrong, first ~S" step
                 (length corrected) (first (last corrected))))
        rows steps shape around cached align))
     (lambda (record before after)
       (push (list (changing-path record) before after) corrected)))))

;;; A layout computes only what is around the cells that it moved. The same script is run once
;;; more with a layout that moves every cell and computes everything.

(defun changing-plain-move (move cell x y around)
  (declare (ignore move around))
  (let ((parent (output-record-parent cell)))
    (unless (or (climi::null-bounding-rectangle-p cell)
                (multiple-value-bind (old-x old-y) (output-record-position cell)
                  (and (< (abs (- x old-x)) 1/1000) (< (abs (- y old-y)) 1/1000))))
      (climi::note-moved-inside parent))
    (alexandria:if-let ((moving (when (typep parent 'climi::compound-output-record) parent)))
      (climi::letf (((slot-value moving 'climi::in-moving-p) t))
        (setf (output-record-position cell) (values x y)))
      (setf (output-record-position cell) (values x y)))))

(defun changing-plain-finish (finish record around)
  (declare (ignore finish around))
  (climi::tree-recompute-extent record)
  (climi::renew-borders-around record)
  record)

(defun changing-call-with-plain-layout (function)
  (sb-int:encapsulate 'climi::move-cell 'plain #'changing-plain-move)
  (sb-int:encapsulate 'climi::finish-moving-cells 'plain #'changing-plain-finish)
  (unwind-protect (funcall function)
    (sb-int:unencapsulate 'climi::move-cell 'plain)
    (sb-int:unencapsulate 'climi::finish-moving-cells 'plain)))

(defun changing-call-noting-repaints (function report)
  "Call REPORT with each region that a redisplay paints."
  (sb-int:encapsulate 'climi::paint-redisplayed-region 'note
                      (lambda (paint stream region)
                        (funcall report region)
                        (funcall paint stream region)))
  (unwind-protect (funcall function)
    (sb-int:unencapsulate 'climi::paint-redisplayed-region 'note)))

(defun changing-area (region)
  (let ((area 0))
    (map-over-region-set-regions
     (lambda (part)
       (unless (region-equal part +nowhere+)
         (incf area (* (bounding-rectangle-width part) (bounding-rectangle-height part)))))
     region)
    area))

(defun changing-same-area-p (a b)
  "Whether two regions cover the same, into whatever rectangles they are divided."
  (> 1/100 (+ (changing-area (region-difference a b)) (changing-area (region-difference b a)))))

(defun changing-describe-records (record)
  "Every record under RECORD, those with children too, with its extent. That of an empty one has
no place."
  (let ((parts '()))
    (labels ((visit (record)
               (push (if (and (typep record 'climi::compound-output-record)
                              (climi::null-bounding-rectangle-p record))
                         (list (type-of record) :empty)
                         (redisplay-describe-record record))
                     parts)
               (when (typep record 'climi::compound-output-record)
                 (map-over-output-records #'visit record))))
      (visit record))
    (nreverse parts)))

(defun changing-run (rows steps shape around cached align)
  "A list for each display: the step, the records, the repainted regions and the picture."
  (let ((shown '()) (painted '()))
    (changing-call-noting-repaints
     (lambda ()
       (changing-call-with-steps
        (lambda (stream record step)
          (push (list step (changing-describe-records record)
                      (reverse painted)
                      (redisplay-image stream))
                shown)
          (setf painted '()))
        rows steps shape around cached align))
     (lambda (region) (push region painted)))
    (nreverse shown)))

(defproperty redisplay.layout.equals-a-plain-layout
    ((rows (list (list (gen-changing-content) :min-length 1 :max-length 3)
                 :min-length 1 :max-length 4))
     (steps (list (gen-changing-step) :max-length 5))
     (shape (gen-member :rows :rows :columns :several :equal :items))
     (around (gen-member :plain :border :presentation :turned :slanted :scaled))
     (cached (gen-member :rows :cells :both :none)) (align (gen-changing-align)))
    (:suite :mcclim.properties.redisplay :cost :heavy)
  (classify shape)
  (loop for (step records painted image)
          in (changing-run rows steps shape around cached align)
        for (nil plain-records plain-painted plain-image)
          in (changing-call-with-plain-layout
              (lambda () (changing-run rows steps shape around cached align)))
        do (holds (redisplay-equal records plain-records) "records after ~S: ~S" step
                  (first-difference records plain-records))
           (holds (and (= (length painted) (length plain-painted))
                       (every #'changing-same-area-p painted plain-painted))
                  "painted after ~S: ~S instead of ~S"
                  step painted plain-painted)
           (holds (zerop (image-diff-count image plain-image)) "picture after ~S" step)))

;;; A body that is redisplayed by itself changes its size inside of a layout. What is around it
;;; has to end up as in a new display, on the screen too.

(defparameter *alone-layouts*
  '(:border :cell :cell-in-border :border-in-cell :items-in-cell :items-in-border-in-cell
    :table-in-cell :row :cells :all-cells :cells-in-border :cells-of-items :underlined-cell
    :right :columns :boxes-in-border
    :right-below :centered))

(defun alone-display (stream layout text)
  "TEXT is a function that returns what the kept body writes now."
  (labels ((write-cell (text)
             (formatting-cell (stream) (write-string text stream)))
           (box-cell ()
             (formatting-cell (stream)
               (draw-rectangle* stream 0 0 (* 5 (length (funcall text))) 20 :ink +red+)))
           (kept (body)
             (updating-output (stream :unique-id :kept)
               (funcall body)))
           (kept-text ()
             (kept (lambda () (write-string (funcall text) stream))))
           (kept-cells ()
             (kept (lambda () (write-cell (funcall text)) (write-cell "k"))))
           (bordered (body &optional (shape :rectangle))
             (surrounding-output-with-border (stream :shape shape) (funcall body)))
           (items ()
             (formatting-item-list (stream :n-columns 2)
               (formatting-cell (stream) (kept-text))
               (write-cell "i")))
           (around (body &key (align-x :left))
             (formatting-table (stream)
               (formatting-row (stream)
                 (formatting-cell (stream :align-x align-x) (funcall body))
                 (write-cell "right"))
               (formatting-row (stream)
                 (write-cell "below")
                 (write-cell "z")))))
    (ecase layout
      (:border (bordered #'kept-text))
      (:cell (around #'kept-text))
      (:right (around #'kept-text :align-x :right))
      (:cell-in-border (bordered (lambda () (around #'kept-text))))
      (:right-below (formatting-table (stream)
                      (formatting-row (stream)
                        (formatting-cell (stream :align-x :right) (write-string "a" stream))
                        (write-cell "right"))
                      (formatting-row (stream)
                        (formatting-cell (stream) (kept-text))
                        (write-cell "z"))))
      (:centered (formatting-table (stream)
                   (formatting-row (stream)
                     (formatting-cell (stream :align-x :center :align-y :bottom)
                       (write-string "a" stream))
                     (write-cell "right"))
                   (formatting-row (stream)
                     (formatting-cell (stream :align-x :center) (kept-text))
                     (write-cell "z"))))
      (:border-in-cell (around (lambda () (bordered #'kept-text))))
      (:items-in-cell (around #'items))
      (:items-in-border-in-cell (around (lambda () (bordered #'items))))
      (:table-in-cell (around (lambda () (around #'kept-text))))
      (:row (formatting-table (stream)
              (formatting-row (stream) (write-cell "above") (write-cell "b"))
              (kept (lambda () (formatting-row (stream) (write-cell (funcall text)) (write-cell "k"))))
              (formatting-row (stream) (write-cell "below") (write-cell "z"))))
      (:cells (formatting-table (stream)
                (formatting-row (stream) (write-cell "a") (write-cell "b") (write-cell "c"))
                (formatting-row (stream) (kept-cells) (write-cell "right"))))
      (:all-cells (formatting-table (stream)
                    (formatting-row (stream) (write-cell "a") (write-cell "b"))
                    (formatting-row (stream) (kept-cells))))
      (:cells-in-border (formatting-table (stream)
                          (formatting-row (stream) (write-cell "a") (write-cell "b"))
                          (bordered (lambda () (formatting-row (stream) (kept-cells))))))
      (:boxes-in-border (formatting-table (stream)
                          (formatting-row (stream) (write-cell "a"))
                          (bordered (lambda ()
                                      (formatting-row (stream)
                                        (kept (lambda () (box-cell) (box-cell))))))))
      (:cells-of-items (around (lambda ()
                                 (formatting-item-list (stream :n-columns 2)
                                   (kept-cells)
                                   (write-cell "i")))))
      (:underlined-cell (formatting-table (stream)
                          (bordered (lambda ()
                                      (formatting-row (stream)
                                        (formatting-cell (stream) (kept-text))
                                        (write-cell "u")))
                                    :underline)
                          (bordered (lambda ()
                                      (formatting-row (stream) (write-cell "v") (write-cell "w")))
                                    :underline)))
      (:columns (formatting-table (stream)
                  (formatting-column (stream)
                    (formatting-cell (stream) (kept-text))
                    (write-cell "below"))
                  (formatting-column (stream) (write-cell "right") (write-cell "z")))))))

(defun alone-body-in (record)
  (labels ((visit (record)
             (when (and (typep record 'updating-output-record)
                        (eq (output-record-unique-id record) :kept))
               (return-from alone-body-in record))
             (map-over-output-records #'visit record)))
    (visit record)
    nil))

(defun alone-texts (stream)
  "Each text on STREAM and its rounded place."
  (let ((texts '()))
    (labels ((visit (record)
               (if (typep record 'climi::draw-text-output-record)
                   (push (list (slot-value record 'climi::string) (changing-edges record)) texts)
                   (map-over-output-records #'visit record))))
      (visit (stream-output-history stream)))
    (sort texts #'string< :key #'prin1-to-string)))

(defproperty redisplay.layout.hears-of-a-body-redisplayed-by-itself
    ((layout (apply #'gen-member *alone-layouts*))
     (lengths (list (gen-integer-in 1 14) :min-length 2 :max-length 4)))
    (:suite :mcclim.properties.redisplay)
  (classify layout)
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((length (first lengths)))
      (flet ((show ()
               (let ((stream (make-redisplay-stream port '(500 200))))
                 (setf (stream-cursor-position stream) (values 30 40))
                 (alone-display stream layout
                               (lambda () (make-string length :initial-element #\m)))
                 (finish-output stream)
                 stream)))
        (let ((stream (show)))
          (dolist (next (rest lengths))
            (setf length next)
            (redisplay (alone-body-in (stream-output-history stream)) stream)
            (finish-output stream)
            (let* ((plain (show))
                   (texts (alone-texts stream))
                   (plain-texts (alone-texts plain)))
              (holds (redisplay-equal texts plain-texts) "texts with ~D letters: ~S" next
                     (first-difference texts plain-texts))
              (holds (images-equal (redisplay-image stream) (redisplay-image plain))
                     "~D pixels differ with ~D letters"
                     (image-diff-count (redisplay-image stream) (redisplay-image plain)) next)
              (destroy-redisplay-stream plain)))
          (destroy-redisplay-stream stream))))))

;;; A border around nothing stays at its place in the line. When only its body is redisplayed, the
;;; line is not laid out again, so the law looks at the columns. An oval is left out: the higher it is,
;;; the wider it gets, so it grows to the left around text that stays.

(defun show-bordered-body (stream shape length text in-table-p)
  (flet ((show ()
           (write-string (make-string length :initial-element #\m) stream)
           (surrounding-output-with-border (stream :shape shape)
             (updating-output (stream :unique-id :kept :cache-value (funcall text)
                                      :cache-test #'equal)
               (write-string (funcall text) stream)))))
    (if in-table-p
        (formatting-table (stream)
          (formatting-row (stream)
            (formatting-cell (stream) (show))
            (formatting-cell (stream) (write-string "beside" stream))))
        (show))))

(defun columns-of-borders-and-texts (stream)
  "The left and right edges of the borders and of the texts that draw on STREAM."
  (let ((borders '()) (texts '()))
    (labels ((visit (record)
               (with-bounding-rectangle* (left nil right nil) record
                 (when (< left right)
                   (typecase record
                     (climi::bordered-output-record (push (list left right) borders))
                     (climi::draw-text-output-record (push (list left right) texts)))))
               (unless (typep record 'climi::draw-text-output-record)
                 (map-over-output-records #'visit record))))
      (visit (stream-output-history stream)))
    (list borders texts)))

(defproperty redisplay.layout.an-empty-border-keeps-its-place
    ((shape (gen-member :rectangle :drop-shadow :underline :rounded))
     (length (gen-integer-in 0 6))
     (in-table-p (gen-member nil t))
     (texts (list (gen-member "" "" "x" "xwww") :min-length 1 :max-length 4)))
    (:suite :mcclim.properties.redisplay)
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((text (first texts)))
      (flet ((show ()
               (let ((stream (make-redisplay-stream port '(400 200))))
                 (setf (stream-cursor-position stream) (values 30 40))
                 (updating-output (stream :unique-id :all)
                   (show-bordered-body stream shape length (lambda () text) in-table-p))
                 (finish-output stream)
                 stream)))
        (let ((stream (show)))
          (loop for now in texts
                do (setf text now)
                   (redisplay (alone-body-in (stream-output-history stream)) stream)
                   (finish-output stream)
                   (let* ((plain (show))
                          (columns (columns-of-borders-and-texts stream))
                          (left (first (first (first columns)))))
                     (holds (redisplay-equal columns (columns-of-borders-and-texts plain))
                            "~S and not ~S with ~S" columns (columns-of-borders-and-texts plain) now)
                     ;; The shadow of nothing is nothing.
                     (when left
                       (setf text "x")
                       (let ((filled (show)))
                         (holds (redisplay-equal
                                 left (first (first (first (columns-of-borders-and-texts filled)))))
                                "The border begins at ~S with ~S" left now)
                         (destroy-redisplay-stream filled)))
                     (destroy-redisplay-stream plain)))
          (destroy-redisplay-stream stream))))))

;;; The places that a layout has moved are painted in few rectangles.

(define-generator gen-alone-place () #'listp
  (tuple (gen-integer-in 0 300) (gen-integer-in 0 300) (gen-integer-in 1 60) (gen-integer-in 1 60)))

(defproperty redisplay.layout.few-rectangles-cover-what-moved
    ((places (list (gen-alone-place) :max-length 40)))
    (:suite :mcclim.properties.redisplay)
  (let* ((places (loop for (x y width height) in places
                       collect (list x y (+ x width) (+ y height))))
         (rectangles (climi::few-rectangles places)))
    (holds (<= (length rectangles) 8))
    (holds (eq (null places) (null rectangles)))
    (dolist (place places)
      (holds (some (lambda (rectangle)
                     (and (every #'<= (subseq rectangle 0 2) (subseq place 0 2))
                          (every #'>= (subseq rectangle 2) (subseq place 2))))
                   rectangles)
             "~S is not in one of ~S" place rectangles))
    (when (= 1 (length places))
      (holds (equal places rectangles)))))

;;; A gadget keeps what the user has done to it only if it is not made again. A length of -1 stands
;;; for no text at all; an empty text gives its line the height of its text style.

(defclass stream-with-gadgets (sheet-mute-input-mixin climi::clim-stream-pane) ()
  (:default-initargs :end-of-line-action :allow :end-of-page-action :allow))

(defmethod change-space-requirements :around
    ((pane stream-with-gadgets) &key &allow-other-keys)
  nil)

(defclass kept-box (sheet-leaf-mixin climi::basic-pane)
  ((height :initarg :box-height :initform 40 :reader kept-box-height)))

(defmethod compose-space ((box kept-box) &key width height)
  (declare (ignore width height))
  (make-space-requirement :width 50 :height (kept-box-height box)))

(defmethod handle-repaint ((box kept-box) region)
  (declare (ignore region))
  (draw-rectangle* box 5 5 45 35 :ink +blue+))

(defun move-to-margin (stream)
  (setf (stream-cursor-position stream)
        (values 0 (nth-value 1 (stream-cursor-position stream)))))

(defun kept-display (stream content before table-p)
  "Text as BEFORE says, a body that is kept and shows a gadget as CONTENT says, and more text."
  (destructuring-bind (length size) before
    (flet ((show ()
             (unless (minusp length)
               (with-text-style (stream (make-text-style :sans-serif :roman size))
                 (write-string (make-string length :initial-element #\m) stream)))
             (updating-output (stream :unique-id :gadget :cache-value content)
               (case content
                 (:break-before (terpri stream))
                 (:margin-before (move-to-margin stream)))
               (flet ((show-gadget ()
                        (with-output-as-gadget (stream)
                          (make-instance 'kept-box))))
                 (if (eq content :border)
                     (surrounding-output-with-border (stream) (show-gadget))
                     (show-gadget)))
               (case content
                 (:break-behind (terpri stream))
                 (:margin-behind (move-to-margin stream))))
             (write-string "end" stream)))
      (if table-p
          (formatting-table (stream)
            (formatting-row (stream)
              (formatting-cell (stream) (write-string "Beside" stream))
              (formatting-cell (stream) (show))))
          (show)))))

(defun kept-gadget-place (stream)
  "The place of the one gadget on STREAM, where the user finds it."
  (holds (= 1 (length (sheet-children stream))))
  (multiple-value-list
   (transform-position (sheet-transformation (first (sheet-children stream))) 0 0)))

(defun check-kept-gadget (content table-p lines)
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((line (first lines)))
      (flet ((show ()
               (let ((stream (make-redisplay-stream port '(500 200) 'stream-with-gadgets)))
                 (values stream
                         (prog1 (updating-output (stream :unique-id :document)
                                  (kept-display stream content line table-p))
                           (finish-output stream))))))
        (multiple-value-bind (stream record) (show)
          (dolist (next (rest lines))
            (let ((gadget (first (sheet-children stream)))
                  (same-line-p (and (= (second line) (second next))
                                    (= (signum (first line)) (signum (first next))))))
              (setf line next)
              (redisplay record stream)
              (finish-output stream)
              (when (or (eq content :gadget) (and same-line-p (eq content :border)))
                (holds (eq gadget (first (sheet-children stream))) "The gadget was made again"))
              (let ((plain (show)))
                (holds (equal (kept-gadget-place stream) (kept-gadget-place plain))
                       "The gadget is at ~S, not at ~S"
                       (kept-gadget-place stream) (kept-gadget-place plain))
                (let ((texts (alone-texts stream)) (plain-texts (alone-texts plain)))
                  (holds (redisplay-equal texts plain-texts) "~S"
                         (first-difference texts plain-texts)))
                (destroy-redisplay-stream plain))))
          (destroy-redisplay-stream stream))))))

(defproperty redisplay.gadget-in-a-kept-body
    ((content (gen-member :gadget :border :break-before :break-behind
                          :margin-before :margin-behind))
     (table-p (gen-member t nil))
     (lines (list (tuple (gen-integer-in -1 9) (gen-member 10 10 24 60))
                  :min-length 2 :max-length 4)))
    (:suite :mcclim.properties.redisplay)
  (classify content)
  ;; A gadget at the margin and one that the program puts there look the same.
  (check-kept-gadget content table-p
                     (if (eq content :margin-before)
                         (loop for (length size) in lines collect (list (max 1 length) size))
                         lines)))

;;; With these sizes a letter is as wide as the first column of the table, so the column in the cell
;;; is by chance the one on the pane.
(defproperty redisplay.break-in-a-cell-at-the-column-of-the-pane
    ((table-p (gen-member t)))
    (:suite :mcclim.properties.redisplay)
  (check-kept-gadget :break-before table-p '((8 60) (9 60))))

(defproperty redisplay.border-in-a-cell-at-the-column-of-the-pane
    ((table-p (gen-member t)))
    (:suite :mcclim.properties.redisplay)
  (check-kept-gadget :border table-p '((0 59) (1 59))))

;;; A body that shows one gadget moves as a whole with any border on any line. With a line break it
;;; never does, however small the text style of the break is.

(define-generator gen-kept-border () #'symbolp
  (gen-member nil :rectangle :oval :ellipse :drop-shadow :rounded :inset :underline :crossout))

(defun show-kept-box (stream shape padding height)
  (flet ((show ()
           (with-output-as-gadget (stream)
             (make-instance 'kept-box :box-height height))))
    (if shape
        (surrounding-output-with-border (stream :shape shape :padding padding) (show))
        (show))))

(defproperty redisplay.a-gadget-is-no-line-break
    ((shape (gen-kept-border))
     (padding (gen-integer-in 0 12))
     (height (gen-integer-in 1 80))
     (before (tuple (gen-integer-in -1 5) (gen-member 6 10 24 40)))
     (break (gen-member nil nil :before :behind))
     (break-size (gen-member 4 10 24)))
    (:suite :mcclim.properties.redisplay)
  (classify (or break :none))
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((stream (make-redisplay-stream port '(500 300) 'stream-with-gadgets)))
      (flet ((break-line ()
               (with-text-style (stream (make-text-style :sans-serif :roman break-size))
                 (terpri stream))))
        (destructuring-bind (length size) before
          (with-text-style (stream (make-text-style :sans-serif :roman size))
            (unless (minusp length)
              (write-string (make-string length :initial-element #\m) stream))
            (let ((record (updating-output (stream :unique-id :gadget)
                            (when (eq break :before)
                              (break-line))
                            (show-kept-box stream shape padding height)
                            (when (eq break :behind)
                              (break-line)))))
              (holds (eq (null break) (and (climi::one-gadget-p record) t))
                     "start ~S, end ~S, shown ~S"
                     (multiple-value-list (output-record-start-cursor-position record))
                     (multiple-value-list (output-record-end-cursor-position record))
                     (multiple-value-list (bounding-rectangle* (climi::sub-record record))))))))
      (destroy-redisplay-stream stream))))

;;; The lines of a body in a cell begin at the margin of the cell. The table moves the record of the
;;; body with the cell, so its column on the pane says nothing about the column in the cell.

(defun show-break-in-a-cell (stream length size part text note-run)
  (formatting-table (stream)
    (formatting-row (stream)
      (formatting-cell (stream) (write-string text stream))
      (formatting-cell (stream)
        (with-text-style (stream (make-text-style :sans-serif :roman size))
          (write-string (make-string length :initial-element #\m) stream))
        (updating-output (stream :unique-id :kept :cache-value t)
          (funcall note-run)
          (ecase part
            (:break (terpri stream))
            (:tab (write-char #\tab stream)))
          (write-string "below" stream))))))

(defproperty redisplay.layout.a-break-in-a-cell-counts-from-the-cell
    ((lengths (list (gen-integer-in 0 12) :min-length 2 :max-length 4))
     (size (gen-member 10 30 60))
     (part (gen-member :break :tab)))
    (:suite :mcclim.properties.redisplay)
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((length (first lengths)) (text "Beside") (runs 0))
      (flet ((show ()
               (let ((stream (make-redisplay-stream port '(900 200))))
                 (values stream
                         (prog1 (updating-output (stream :unique-id :document)
                                  (show-break-in-a-cell stream length size part text
                                                        (lambda () (incf runs))))
                           (finish-output stream))))))
        (multiple-value-bind (stream record) (show)
          (dolist (next (rest lengths))
            (setf length next)
            (redisplay record stream)
            (finish-output stream)
            (let* ((plain (show)) (texts (alone-texts stream)) (plain-texts (alone-texts plain)))
              (holds (redisplay-equal texts plain-texts) "~S" (first-difference texts plain-texts))
              (destroy-redisplay-stream plain)))
          (setf text "Beside it" runs 0)
          (redisplay record stream)
          (holds (zerop runs) "The body ran though nothing before it in the cell has changed")
          (destroy-redisplay-stream stream))))))

;;; An inner body that is redisplayed by itself can get a tab or a line break, or another width, and
;;; the body around it does not run then. At the next redisplay that one may not be kept as it was.

(defun show-body-in-a-body (stream length text behind-p)
  (write-string (make-string length :initial-element #\m) stream)
  (updating-output (stream :unique-id :outer :cache-value t)
    (write-string "in" stream)
    (updating-output (stream :unique-id :kept :cache-value (funcall text) :cache-test #'equal)
      (write-string (funcall text) stream))
    (when behind-p
      (write-string "behind" stream))))

(defproperty redisplay.layout.an-inner-body-ends-elsewhere-by-itself
    ((lengths (tuple (gen-integer-in 0 9) (gen-integer-in 0 9) (gen-integer-in 0 9)))
     (new-text (gen-member (format nil "a~Cb" #\tab) (format nil "a~%b") "ab"))
     (table-p (gen-member nil t))
     (behind-p (gen-member nil t)))
    (:suite :mcclim.properties.redisplay)
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((length (first lengths)) (text "x"))
      (flet ((show ()
               (let ((stream (make-redisplay-stream port '(500 200))))
                 (flet ((display ()
                          (show-body-in-a-body stream length (lambda () text) behind-p)))
                   (values stream
                           (prog1 (updating-output (stream :unique-id :document)
                                    (if table-p
                                        (formatting-table (stream)
                                          (formatting-row (stream)
                                            (formatting-cell (stream) (write-string "Beside" stream))
                                            (formatting-cell (stream) (display))))
                                        (display)))
                             (finish-output stream)))))))
        (multiple-value-bind (stream record) (show)
          (setf length (second lengths))
          (redisplay record stream)
          (setf text new-text)
          (redisplay (alone-body-in (stream-output-history stream)) stream)
          (setf length (third lengths))
          (redisplay record stream)
          (finish-output stream)
          (let* ((plain (show)) (texts (alone-texts stream)) (plain-texts (alone-texts plain)))
            (holds (redisplay-equal texts plain-texts) "~S" (first-difference texts plain-texts))
            (destroy-redisplay-stream plain))
          (destroy-redisplay-stream stream))))))
