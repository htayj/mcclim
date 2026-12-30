(cl:in-package #:clim-properties)

;;; Cell descriptors: (:cell CONTENT ALIGN-X ALIGN-Y), where CONTENT is a word,
;;; (:box WIDTH HEIGHT) or (:table OPTIONS ROW...). OPTIONS is
;;; (:options X-SPACING Y-SPACING EQUALIZE) and a row is (:row CELL...).

(defun formatting-box-p (value)
  (and (consp value) (eq (first value) :box) (= (length value) 3)
       (every (lambda (extent) (typep extent '(integer 1))) (rest value))))

(defun formatting-options-p (value)
  (and (consp value) (eq (first value) :options) (= (length value) 4)
       (typep (second value) '(integer 0)) (typep (third value) '(integer 0))
       (typep (fourth value) 'boolean)))

(defun formatting-cell-p (value)
  (and (consp value) (eq (first value) :cell) (= (length value) 4)
       (or (formatting-word-p (second value)) (formatting-box-p (second value))
           (formatting-table-p (second value)))
       (member (third value) '(:left :center :right))
       (member (fourth value) '(:baseline :top :center :bottom))
       t))

(defun formatting-row-p (value)
  (and (consp value) (eq (first value) :row) (rest value)
       (every #'formatting-cell-p (rest value))))

(defun formatting-table-p (value)
  (and (consp value) (eq (first value) :table) (rest (rest value))
       (formatting-options-p (second value))
       (every #'formatting-row-p (rest (rest value)))))

(define-generator gen-formatting-box () #'formatting-box-p
  (tuple :box (gen-integer-in 1 60) (gen-integer-in 1 40)))

(define-generator gen-formatting-options () #'formatting-options-p
  (tuple :options (gen-integer-in 0 20) (gen-integer-in 0 20) (gen-boolean)))

(define-generator gen-formatting-cell (&key (nested nil)) #'formatting-cell-p
  (tuple :cell
         (if nested
             (generator (frequency (3 (gen-formatting-word)) (3 (gen-formatting-box))
                                   (1 (chain () (gen-formatting-table)))))
             (generator (frequency (1 (gen-formatting-word)) (1 (gen-formatting-box)))))
         (gen-member :left :center :right)
         (gen-member :baseline :top :center :bottom)))

(define-generator gen-formatting-row (&key (nested nil)) #'formatting-row-p
  (map (lambda (first others) (list* :row first others))
       (gen-formatting-cell :nested nested)
       (list (gen-formatting-cell :nested nested) :max-length 4)))

(define-generator gen-formatting-table (&key (nested nil)) #'formatting-table-p
  (map (lambda (options first others) (list* :table options first others))
       (gen-formatting-options)
       (gen-formatting-row :nested nested)
       (list (gen-formatting-row :nested nested) :max-length 5)))

(defun formatting-table-rows (table)
  (mapcar #'rest (rest (rest table))))

(defun formatting-full-table (table)
  "TABLE with every row cut to the length of the shortest."
  (let* ((rows (formatting-table-rows table))
         (columns (reduce #'min rows :key #'length)))
    (list* :table (second table)
           (loop for row in rows collect (cons :row (subseq row 0 columns))))))

;;; Drawing tables

(defun formatting-draw-content (stream content)
  (cond ((stringp content) (write-string content stream))
        ((eq (first content) :box)
         (draw-rectangle* stream 0 0 (second content) (third content)))
        (t (formatting-draw-table stream content))))

(defun formatting-draw-cell (stream cell)
  (destructuring-bind (content align-x align-y) (rest cell)
    (formatting-cell (stream :align-x align-x :align-y align-y)
      (formatting-draw-content stream content))))

(defun formatting-draw-table (stream table &key by-columns multiple-columns wrap)
  "Draw TABLE by rows, or take each of its rows as a column if BY-COLUMNS. WRAP
puts a presentation around every row and every cell."
  (destructuring-bind (x-spacing y-spacing equalize) (rest (second table))
    (flet ((draw-cells (stream cells)
             (dolist (cell cells)
               (if wrap
                   (with-output-as-presentation (stream 0 'integer)
                     (formatting-draw-cell stream cell))
                   (formatting-draw-cell stream cell)))))
      (flet ((draw-line (stream cells)
               (if by-columns
                   (formatting-column (stream) (draw-cells stream cells))
                   (formatting-row (stream) (draw-cells stream cells)))))
        (formatting-table (stream :x-spacing x-spacing :y-spacing y-spacing
                                  :equalize-column-widths equalize
                                  :multiple-columns multiple-columns)
          (dolist (cells (formatting-table-rows table))
            (if wrap
                (with-output-as-presentation (stream 0 'integer)
                  (draw-line stream cells))
                (draw-line stream cells))))))))

(defun formatting-table-lines (record)
  "The cell records of the table RECORD, one list for each row or column."
  (loop for line in (formatting-find-records
                     (lambda (record)
                       (or (row-output-record-p record) (column-output-record-p record)))
                     record)
        collect (formatting-find-records #'cell-output-record-p line)))

(defun formatting-first-table (record)
  (first (formatting-find-records #'table-output-record-p record)))

(defun formatting-transpose (lines)
  "Transpose a list of lists. Missing elements at the end of a list become NIL."
  (loop for index from 0 below (reduce #'max lines :key #'length :initial-value 0)
        collect (loop for line in lines collect (nth index line))))

(defmacro formatting-table-capture ((stream) &body body)
  `(formatting-first-table (formatting-capture (,stream) ,@body)))

;;; The table model

(defun formatting-overlap-p (a b)
  (destructuring-bind (ax1 ay1 ax2 ay2) (formatting-edges a)
    (destructuring-bind (bx1 by1 bx2 by2) (formatting-edges b)
      (and (< (+ ax1 1/1000) bx2) (< (+ bx1 1/1000) ax2)
           (< (+ ay1 1/1000) by2) (< (+ by1 1/1000) ay2)))))

(defun formatting-check-disjoint (records)
  (loop for (a . others) on records
        do (dolist (b others)
             (holds (not (formatting-overlap-p a b)) "~S and ~S overlap"
                    (formatting-edges a) (formatting-edges b)))))

(defun formatting-check-alignment (alignment low high from to)
  "Check that the interval LOW, HIGH is aligned in the slot from FROM to TO."
  (holds (<= (- from 1/1000) low))
  (holds (<= high (+ to 1/1000)))
  (ecase alignment
    ((:left :top) (holds (formatting-close-p low from)))
    ((:right :bottom) (holds (formatting-close-p high to)))
    (:center (holds (formatting-close-p (+ low high) (+ from to))))))

(defun formatting-column-widths (rows equalize)
  "The width of each column as the specification defines it: that of its widest
cell or, if EQUALIZE, of the widest cell of the table."
  (let ((widths (loop for column in (formatting-transpose rows)
                      collect (loop for cell in column
                                    when cell
                                      maximize (bounding-rectangle-width cell)))))
    (if equalize
        (mapcar (constantly (reduce #'max widths)) widths)
        widths)))

(defun formatting-check-columns (rows descriptors left x-spacing widths)
  (loop for (row . nil) on rows
        for (cells . nil) on descriptors
        do (loop for record in row
                 for cell in cells
                 for width in widths
                 for x = left then (+ x previous-width x-spacing)
                 for previous-width = width
                 do (formatting-check-alignment (third cell) (formatting-left record)
                                                (formatting-right record)
                                                x (+ x width)))))

(defun formatting-check-rows (rows descriptors y-spacing)
  "Check the vertical layout. The slot of a row is the extent of its cells."
  (loop for row in rows
        for cells in descriptors
        for top = (reduce #'min row :key #'formatting-top)
        for bottom = (reduce #'max row :key #'formatting-bottom)
        for previous = nil then previous-bottom
        for previous-bottom = bottom
        do (when previous
             (holds (formatting-close-p (- top previous) y-spacing)))
           (loop for record in row
                 for cell in cells
                 unless (eq (fourth cell) :baseline)
                   do (formatting-check-alignment (fourth cell) (formatting-top record)
                                                  (formatting-bottom record) top bottom))
           (let ((texts (loop for record in row
                              for (nil content nil align-y) in cells
                              when (and (stringp content) (eq align-y :baseline))
                                collect (formatting-top record))))
             (holds (or (null texts) (= (reduce #'min texts) (reduce #'max texts)))
                    "the baselines differ"))))

(defun formatting-content-size (record)
  "The size of the output in a cell, taken from its displayed output records."
  (let ((edges (mapcar #'formatting-edges
                       (formatting-find-records #'displayed-output-record-p record))))
    (list (- (reduce #'max edges :key #'third) (reduce #'min edges :key #'first))
          (- (reduce #'max edges :key #'fourth) (reduce #'min edges :key #'second)))))

(defun formatting-check-contents (rows descriptors)
  (loop for row in rows
        for cells in descriptors
        do (loop for record in row
                 for (nil content) in cells
                 for (width height) = (list (bounding-rectangle-width record)
                                            (bounding-rectangle-height record))
                 do (cond ((stringp content)
                           (holds (string= content
                                           (formatting-text-string
                                            (first (formatting-find-records
                                                    #'formatting-text-record-p record))))))
                          ((eq (first content) :box)
                           (holds (formatting-close-p width (second content)))
                           (holds (formatting-close-p height (third content))))
                          (t (formatting-check-table (formatting-first-table record)
                                                     content))))))

(defun formatting-check-table (record table &key by-columns)
  "Check the table record made for the descriptor TABLE."
  (destructuring-bind (x-spacing y-spacing equalize) (rest (second table))
    (let ((rows (formatting-table-lines record))
          (descriptors (formatting-table-rows table)))
      (when by-columns
        (setf rows (formatting-transpose rows)
              descriptors (formatting-transpose descriptors)))
      (holds (equal (mapcar #'length descriptors) (mapcar #'length rows)))
      (formatting-check-contents rows descriptors)
      (formatting-check-columns rows descriptors
                                (reduce #'min (apply #'append rows) :key #'formatting-left)
                                x-spacing (formatting-column-widths rows equalize))
      (formatting-check-rows rows descriptors y-spacing)
      (formatting-check-disjoint (apply #'append rows)))))

(defun formatting-left-aligned (table)
  "TABLE with a left-aligned first column, which fixes the left edge of the table."
  (list* :table (second table)
         (loop for ((nil content nil align-y) . others) in (formatting-table-rows table)
               collect (list* :row (list :cell content :left align-y) others))))

;;; Table properties

(defproperty formatting.table.rows-and-columns-align
    ((table (gen-formatting-table)) (wrap (gen-boolean)))
    (:suite :mcclim.properties.formatting :max-size 12)
  (let ((table (formatting-left-aligned table)))
    (classify (if (fourth (second table)) :equalized :natural))
    (formatting-check-table (formatting-table-capture (stream)
                              (formatting-draw-table stream table :wrap wrap))
                            table)))

(defproperty formatting.table.nested-tables-align
    ((table (gen-formatting-table :nested t)))
    (:suite :mcclim.properties.formatting :max-size 6)
  (labels ((align (table)
             (list* :table (second table)
                    (loop for cells in (formatting-table-rows (formatting-left-aligned table))
                          collect (cons :row (mapcar #'align-cell cells)))))
           (align-cell (cell)
             (destructuring-bind (content align-x align-y) (rest cell)
               (if (and (consp content) (eq (first content) :table))
                   (progn (classify :nested)
                          (list :cell (align content) align-x align-y))
                   cell))))
    (let ((table (align table)))
      (formatting-check-table (formatting-table-capture (stream)
                                (formatting-draw-table stream table))
                              table))))

(defproperty formatting.table.columns-equal-transposed-rows
    ((table (gen-formatting-table)))
    (:suite :mcclim.properties.formatting :max-size 12)
  (let* ((table (formatting-full-table table))
         (transposed (list* :table (second table)
                            (loop for column in (formatting-transpose
                                                 (formatting-table-rows table))
                                  collect (cons :row column)))))
    (flet ((positions (lines)
             (loop for line in lines collect (mapcar #'formatting-edges line))))
      (holds (equalp (positions (formatting-table-lines
                                 (formatting-table-capture (stream)
                                   (formatting-draw-table stream table))))
                     (positions (formatting-transpose
                                 (formatting-table-lines
                                  (formatting-table-capture (stream)
                                    (formatting-draw-table stream transposed
                                                           :by-columns t))))))))))

(defproperty formatting.table.uneven-columns-align
    ((table (gen-formatting-table)))
    (:suite :mcclim.properties.formatting :max-size 12)
  (destructuring-bind ((x-spacing y-spacing equalize) first-column . others)
      (list* (rest (second table)) (rest (rest table)))
    (declare (ignore y-spacing))
    (let* ((table (list* :table (second table)
                         (cons :row (loop for (nil content nil align-y) in (rest first-column)
                                          collect (list :cell content :left align-y)))
                         others))
           (columns (formatting-table-lines
                     (formatting-table-capture (stream)
                       (formatting-draw-table stream table :by-columns t))))
           (widths (formatting-column-widths (formatting-transpose columns) equalize)))
      (holds (equal (mapcar #'length (formatting-table-rows table))
                    (mapcar #'length columns)))
      (formatting-check-disjoint (apply #'append columns))
      (loop for column in columns
            for cells in (formatting-table-rows table)
            for width in widths
            for left = 0 then (+ left previous-width x-spacing)
            for previous-width = width
            do (loop for record in column
                     for cell in cells
                     do (formatting-check-alignment
                         (third cell) (formatting-left record) (formatting-right record)
                         left (+ left width)))))))

(defun formatting-blocks (rows)
  "Split ROWS where a row starts above the one before it."
  (let ((blocks '()))
    (loop for row in rows
          for top = (reduce #'min row :key #'formatting-top)
          for previous = nil then previous-top
          for previous-top = top
          do (if (or (null previous) (<= top previous))
                 (push (list row) blocks)
                 (push row (first blocks))))
    (nreverse (mapcar #'nreverse blocks))))

(defproperty formatting.table.multiple-columns-keep-rows
    ((table (gen-formatting-table)) (count (gen-integer-in 1 5)))
    (:suite :mcclim.properties.formatting :max-size 12)
  (destructuring-bind (x-spacing y-spacing equalize) (rest (second table))
    (let* ((table (formatting-left-aligned (formatting-full-table table)))
           (descriptors (formatting-table-rows table))
           (rows (formatting-table-lines
                  (formatting-table-capture (stream)
                    (formatting-draw-table stream table :multiple-columns count))))
           (blocks (formatting-blocks rows))
           (widths (formatting-column-widths rows equalize))
           (block-width (+ (reduce #'+ widths) (* x-spacing (length widths)))))
      (classify (length blocks))
      (holds (equal (mapcar #'length descriptors) (mapcar #'length rows)))
      (holds (<= (length blocks) count))
      (formatting-check-contents rows descriptors)
      (formatting-check-disjoint (apply #'append rows))
      (loop for block in blocks
            for left = 0 then (+ left block-width)
            do (formatting-check-columns block descriptors left x-spacing widths)
               (formatting-check-rows block descriptors y-spacing)
               (setf descriptors (nthcdr (length block) descriptors))))))

(defproperty formatting.table.multiple-columns-accept-uneven-columns
    ((table (gen-formatting-table)) (count (gen-integer-in 1 5)))
    (:suite :mcclim.properties.formatting :max-size 12)
  (flet ((columns (count)
           (loop for column in (formatting-table-lines
                                (formatting-table-capture (stream)
                                  (formatting-draw-table stream table :by-columns t
                                                                      :multiple-columns count)))
                 collect (mapcar #'formatting-edges column))))
    (let ((columns (columns count)))
      (holds (equal (mapcar #'length (formatting-table-rows table))
                    (mapcar #'length columns)))
      (holds (equalp columns (columns nil))))))

(defproperty formatting.table.optimal-columns-fit-the-page
    ((table (gen-formatting-table)))
    (:suite :mcclim.properties.formatting :max-size 12)
  (let* ((table (formatting-full-table table))
         (record (formatting-table-capture (stream)
                   (formatting-draw-table stream table :multiple-columns t)))
         (rows (formatting-table-lines record)))
    (classify (if (rest (formatting-blocks rows)) :several :one))
    (holds (= (length (formatting-table-rows table)) (length rows)))
    (formatting-check-disjoint (apply #'append rows))
    (holds (<= (formatting-right record) *formatting-page-width*))))

(defun formatting-placement (table lines indentation &rest options)
  "The position of the upper left corner of TABLE and that of the cursor before it."
  (multiple-value-bind (record x y)
      (formatting-capture (stream)
        (dotimes (line lines)
          (terpri stream))
        (stream-increment-cursor-position stream indentation 0)
        (multiple-value-prog1 (stream-cursor-position stream)
          (apply #'climi::invoke-formatting-table stream
                 (lambda (stream)
                   (dolist (row (formatting-table-rows table))
                     (formatting-row (stream)
                       (dolist (cell row)
                         (formatting-draw-cell stream cell)))))
                 options)
          (finish-output stream)))
    (let ((cells (formatting-find-records #'cell-output-record-p record)))
      (values (list (reduce #'min cells :key #'formatting-left)
                    (reduce #'min cells :key #'formatting-top))
              (list x y)))))

(defun formatting-table-places (table)
  (mapcar #'formatting-edges (cons table (formatting-find-records #'cell-output-record-p table))))

(defun formatting-check-placement (table lines indentation &rest options)
  (destructuring-bind ((left top) (x y))
      (multiple-value-list (apply #'formatting-placement table lines indentation options))
    (holds (formatting-close-p left x))
    (holds (formatting-close-p top y))))

(defproperty formatting.table.keeps-the-page-width
    ((nested (gen-boolean)) (x (gen-integer-in 130 180)) (text (gen-boolean)))
    (:suite :mcclim.properties.formatting)
  (let ((*formatting-page-width* 200) (inner nil))
    (formatting-capture (stream)
      (labels ((row ()
                 (surrounding-output-with-border (stream :padding 0)
                   (formatting-row (stream)
                     (formatting-cell (stream) (draw-rectangle* stream 0 0 42 12)))))
               (show ()
                 (setf (stream-cursor-position stream) (values x 19))
                 (with-end-of-line-action (stream :wrap)
                   (setf inner (formatting-table (stream)
                                 (row)
                                 (when text (write-string "one two three" stream))
                                 (row)
                                 (holds (= (nth-value 1 (stream-cursor-position stream)) 19)))))
                 (holds (= (formatting-left inner) x))
                 (dolist (cell (formatting-find-records #'cell-output-record-p inner))
                   (holds (= (formatting-left cell) (1+ x))))
                 (when text
                   (holds (= (length (formatting-lines inner)) 1)))))
        (if nested
            (formatting-table (stream)
              (formatting-row (stream) (formatting-cell (stream) (show))))
            (show))
        (let ((before (formatting-table-places inner)))
          (climi::format-output-record inner stream)
          (holds (equalp (formatting-table-places inner) before)))))))

(defproperty formatting.table.graphics-outside-the-rows
    ((relative (gen-boolean)) (x (gen-integer-in 5 50)) (y (gen-integer-in 5 30)))
    (:suite :mcclim.properties.formatting)
  (let* ((table (formatting-table-capture (stream)
                  (setf (stream-cursor-position stream) (values x y))
                  (formatting-table (stream)
                    (multiple-value-bind (u v) (if relative
                                                   (stream-cursor-position stream)
                                                   (values 0 0))
                      (draw-rectangle* stream u v (+ u 5) (+ v 5)))
                    (formatting-row (stream)
                      (formatting-cell (stream) (draw-rectangle* stream 0 0 8 10))))))
         (cell (first (first (formatting-table-lines table)))))
    (holds (= (formatting-left table) x))
    (holds (= (formatting-top table) y))
    (holds (= (formatting-left cell) (if relative x (+ x x))))
    (holds (= (formatting-top cell) (if relative y (+ y y))))))

(defun formatting-table-with-gap (stream kind width &optional (first-width 5))
  "A table whose first visible cell can start inside the grid."
  (flet ((first-cell ()
           (formatting-cell (stream :align-x (if (eq kind :center) :center :right)
                                    :align-y :bottom
                                    :min-width (if (eq kind :minimum) 12 0)
                                    :min-height (if (eq kind :minimum) 15 0))
             (unless (eq kind :empty-cell)
               (draw-rectangle* stream 0 0 first-width 8))))
         (last-cell ()
           (formatting-cell (stream) (draw-rectangle* stream 0 0 width 12))))
    (formatting-table (stream :equalize-column-widths (member kind '(:right :center :narrower))
                              :x-spacing 4 :y-spacing 3)
      (if (eq kind :empty-column)
          (progn
            (formatting-column (stream))
            (formatting-column (stream) (first-cell))
            (formatting-column (stream) (last-cell)))
          (progn
            (when (eq kind :empty-row) (formatting-row (stream)))
            (formatting-row (stream) (first-cell) (last-cell)))))))

(defproperty formatting.table.adjusting-again-keeps-the-cells-in-place
    ((kind (gen-member :right :center :narrower :empty-column :empty-row :empty-cell :minimum))
     (width (gen-integer-in 18 45)))
    (:suite :mcclim.properties.formatting)
  (classify kind)
  (formatting-capture (stream)
    (setf (stream-cursor-position stream) (values 28 19))
    (let* ((shrink (eq kind :narrower))
           (table (formatting-table-with-gap stream kind width (if shrink width 5)))
           (before (formatting-table-places table))
           (cells (formatting-find-records #'cell-output-record-p table))
           (cell (if shrink (first cells) (second cells))))
      (dotimes (i 3)
        (adjust-table-cells table stream)
        (holds (equalp (formatting-table-places table) before)))
      (climi::move-output-record table 7 11)
      (if shrink
          (progn
            (clear-output-record cell)
            (with-output-to-output-record (stream nil nil :parent cell)
              (draw-rectangle* stream 47 30 52 38)))
          ;; Record at zero, as in the fresh cell. Drawing at a half pixel
          ;; rounds the two edges outwards and makes a wider record.
          (let ((drawing (with-output-to-output-record (stream)
                           (draw-rectangle* stream 0 0 (+ width 10) 12))))
            (setf (output-record-position drawing) (output-record-position cell))
            (add-output-record drawing cell)
            (holds (= (bounding-rectangle-width cell) (+ width 10)))))
      (climi::format-output-record table stream)
      (setf (stream-cursor-position stream) (values 35 30))
      (let* ((fresh (formatting-table-with-gap stream kind (if shrink width (+ width 10))))
             (expected (formatting-table-places fresh)))
        (holds (equalp (formatting-table-places table) expected))
        (dotimes (i 3)
          (adjust-table-cells table stream)
          (holds (equalp (formatting-table-places table) expected)))))))

(defproperty formatting.table.text-starts-at-the-cursor
    ((words (gen-formatting-words)) (lines (gen-integer-in 0 3))
     (indentation (gen-integer-in 0 50)))
    (:suite :mcclim.properties.formatting :max-size 6)
  (formatting-check-placement
   (list :table '(:options 5 5 nil)
         (cons :row (loop for word in (rest words)
                          collect (list :cell word :left :baseline))))
   lines indentation))

(defproperty formatting.table.graphics-start-at-the-cursor
    ((box (gen-formatting-box)) (lines (gen-integer-in 0 3))
     (indentation (gen-integer-in 0 50)))
    (:suite :mcclim.properties.formatting)
  (formatting-check-placement
   (list :table '(:options 5 5 nil) (list :row (list :cell box :left :top)))
   lines indentation))

(defproperty formatting.table.starts-at-the-cursor-it-does-not-move
    ((table (gen-formatting-table)) (lines (gen-integer-in 0 3))
     (indentation (gen-integer-in 0 50)))
    (:suite :mcclim.properties.formatting :max-size 6)
  (formatting-check-placement table lines indentation :move-cursor nil))

(defproperty formatting.table.text-goes-on-at-the-last-line
    ((table (gen-formatting-table)) (lines (gen-integer-in 0 3)))
    (:suite :mcclim.properties.formatting :max-size 6)
  (formatting-capture (stream)
    (dotimes (line lines)
      (terpri stream))
    (let* ((record (climi::invoke-formatting-table
                    stream (lambda (stream)
                             (dolist (row (formatting-table-rows table))
                               (formatting-row (stream)
                                 (dolist (cell row)
                                   (formatting-draw-cell stream cell)))))))
           (height (formatting-recorded-height stream)))
      (when (climi::null-bounding-rectangle-p record)
        (discard))
      (multiple-value-bind (x y) (stream-cursor-position stream)
        (holds (formatting-close-p x (bounding-rectangle-max-x record)))
        (holds (formatting-close-p (+ y height) (bounding-rectangle-max-y record))))
      (terpri stream)
      (holds (<= (bounding-rectangle-max-y record)
                 (nth-value 1 (stream-cursor-position stream)))))))

;;; Tables one after another on a line

(defun formatting-draw-one-cell (stream form content)
  (flet ((cell ()
           (formatting-cell (stream)
             (ecase content
               (:letters (write-string "ab" stream))
               (:large (with-text-size (stream :very-large) (write-string "ag" stream)))
               (:box (draw-rectangle* stream 0 0 20 30))
               (:flat-box (draw-rectangle* stream 0 0 20 5))))))
    (ecase form
      (:rows (formatting-table (stream) (formatting-row (stream) (cell))))
      (:columns (formatting-table (stream) (formatting-column (stream) (cell))))
      (:item-list (formatting-item-list (stream) (cell))))))

(defproperty formatting.table.several-stand-on-a-line
    ((form (gen-member :rows :columns :item-list))
     (content (gen-member :letters :large :box :flat-box))
     (count (gen-integer-in 1 3)) (before (gen-boolean)))
    (:suite :mcclim.properties.formatting)
  (classify content)
  (formatting-capture (stream)
    (setf (stream-cursor-position stream) (values 50 30))
    (when before (write-string "xx" stream))
    (let* ((line (formatting-recorded-height stream))
           (tables (loop repeat count collect (formatting-draw-one-cell stream form content)))
           (height (bounding-rectangle-height (first tables)))
           (step (if (member content '(:letters :large)) 0 (- height line))))
      (loop for table in tables
            for top = 30 then (+ top step)
            for left = (formatting-left (first tables)) then right
            for right = (formatting-right table)
            do (holds (formatting-close-p left (formatting-left table)))
               (holds (formatting-close-p top (formatting-top table))
                      "a table at ~S, expected at ~S" (formatting-top table) top)
            finally (holds (equal (list (formatting-round right) (formatting-round (+ top step)))
                                  (mapcar #'formatting-round
                                          (multiple-value-list
                                           (stream-cursor-position stream))))))
      (terpri stream)
      (holds (formatting-close-p (+ (formatting-bottom (alexandria:lastcar tables))
                                    (stream-vertical-spacing stream))
                                 (nth-value 1 (stream-cursor-position stream)))))))

;;; Letters of two sizes

(defun formatting-write-lines (stream lines)
  "Each line is a list of :SMALL, :LARGE and :BOX."
  (loop for (line . more) on lines
        do (dolist (part line)
             (ecase part
               (:small (write-string "ab" stream))
               (:large (with-text-size (stream :very-large) (write-string "ag" stream)))
               (:box (draw-rectangle* stream 0 0 20 30))))
           (when more (terpri stream))))

(define-generator gen-formatting-sized-row () #'listp
  (list (gen-member '((:small)) '((:large)) '((:small :large)) '((:large :small))
                    '((:small) (:large)) '((:large) (:small)))
        :min-length 1 :max-length 3))

(defproperty formatting.table.ends-above-the-largest-letters-of-the-line
    ((rows (list (gen-formatting-sized-row) :min-length 1 :max-length 3)) (boxes (gen-boolean))
     (before (gen-member nil :small :large)))
    (:suite :mcclim.properties.formatting)
  (formatting-capture (stream)
    (when before
      (formatting-write-lines stream `((,before))))
    (let* ((small (formatting-recorded-height stream))
           (large (with-text-size (stream :very-large) (formatting-recorded-height stream)))
           (table (formatting-table (stream)
                    (dolist (row rows)
                      (formatting-row (stream)
                        (dolist (lines row)
                          (formatting-cell (stream) (formatting-write-lines stream lines)))
                        (when boxes
                          (formatting-cell (stream) (formatting-write-lines stream '((:box)))))))
                    (when boxes
                      (formatting-row (stream)
                        (formatting-cell (stream) (formatting-write-lines stream '((:box))))))))
           (last-lines (loop for row in rows append (mapcar #'alexandria:lastcar row)))
           (large-p (or (eq before :large)
                        (some (lambda (line) (member :large line)) last-lines))))
      (classify (if large-p :large :small))
      (holds (formatting-close-p (- (formatting-bottom table) (if large-p large small))
                                 (nth-value 1 (stream-cursor-position stream)))))))

(define-generator gen-formatting-cell-change () #'listp
  (tuple (gen-integer-in 0 5) (gen-boolean) (gen-member :small :large :newline :delete :clear :to-the-next)))

(defun formatting-change-cell (stream cells inner index inner-p change)
  "Change one of CELLS by hand, or the presentation that INNER lists for it."
  (let* ((index (mod index (length cells)))
         (record (elt (if inner-p inner cells) index)))
    (ecase change
      ((:small :large :newline)
       (let ((added (with-output-to-output-record (stream)
                      (formatting-write-lines stream (if (eq change :newline)
                                                         '((:small) ())
                                                         `((,change)))))))
         (setf (output-record-position added) (bounding-rectangle-position record))
         (add-output-record added record)))
      (:delete
       (let ((count (output-record-count record)))
         (when (plusp count)
           (delete-output-record (elt (output-record-children record) (1- count)) record))))
      (:clear (clear-output-record record))
      (:to-the-next
       (let ((group (elt inner index)))
         (when (output-record-parent group)
           (delete-output-record group (output-record-parent group)))
         (add-output-record group (elt cells (mod (1+ index) (length cells)))))))))

(defproperty formatting.table.a-changed-cell-has-the-height-of-its-new-text
    ((rows (list (gen-formatting-sized-row) :min-length 1 :max-length 3)) (nested (gen-boolean))
     (asked (gen-boolean))
     (changes (list (gen-formatting-cell-change) :min-length 1 :max-length 6)))
    (:suite :mcclim.properties.formatting)
  (formatting-capture (stream)
    (let* ((inner '())
           (table (flet ((write-table ()
                           (formatting-table (stream)
                             (dolist (row rows)
                               (formatting-row (stream)
                                 (dolist (lines row)
                                   (formatting-cell (stream)
                                     (draw-rectangle* stream 0 0 300 200)
                                     (push (with-output-as-presentation (stream lines t)
                                             (formatting-write-lines stream lines))
                                           inner))))))))
                    (if nested
                        (formatting-table (stream)
                          (formatting-row (stream)
                            (formatting-cell (stream) (write-table))))
                        (write-table))))
           (cells (loop for record in inner
                        collect (loop for around = (output-record-parent record)
                                        then (output-record-parent around)
                                      until (cell-output-record-p around)
                                      finally (return around)))))
      (holds (formatting-close-p (records-last-line-height table)
                                 (climi::last-line-height table)))
      (loop for ((index inner-p change) . more) on changes
            do (classify change)
               (formatting-change-cell stream cells inner index inner-p change)
            when (or asked (null more))
            do (holds (formatting-close-p (records-last-line-height table)
                                          (climi::last-line-height table))
                      "~S leaves the height ~S, expected ~S" change
                      (climi::last-line-height table) (records-last-line-height table))))))

;;; The record that keeps a cell as large as it has to be

(defun formatting-record-parts (record)
  "The class and the edges of RECORD and what is in it."
  (list* (class-name (class-of record))
         (mapcar #'formatting-round (multiple-value-list (bounding-rectangle* record)))
         (mapcar #'formatting-round (multiple-value-list (output-record-position record)))
         (when (typep record 'climi::gs-ink-mixin)
           (list (climi::graphics-state-ink record)
                 (slot-value record 'stream)))
         (append
          (when (typep record 'climi::gs-line-style-mixin)
            (list (climi::graphics-state-line-style record)))
          (when (typep record 'climi::draw-rectangle-output-record)
            (list (slot-value record 'climi::filled)
                  (loop for slot in '(climi::left climi::top climi::right climi::bottom)
                        collect (formatting-round (slot-value record slot)))))
          (let ((parts '()))
            (map-over-output-records (lambda (child) (push (formatting-record-parts child) parts))
                                     record)
            parts))))

(defun formatting-call-with-turned-stream (stream turn function)
  (ecase turn
    ((nil) (funcall function))
    (:moved (with-translation (stream 7 -3) (funcall function)))
    (:scaled (with-scaling (stream 2 3) (funcall function)))
    (:mirrored (with-scaling (stream -1 1) (funcall function)))
    (:quarter (with-rotation (stream (/ pi 2)) (funcall function)))
    (:slanted (with-rotation (stream 3/10) (funcall function)))))

(defproperty formatting.table.a-gutter-is-a-transparent-rectangle
    ((content (or (tuple :word (gen-formatting-word)) (gen-formatting-box) (gen-member nil)))
     (place (tuple (gen-integer-in -20 20) (gen-integer-in -20 20)))
     (size (tuple (gen-integer-in 0 60) (gen-integer-in 0 60)))
     (turn (gen-member nil :moved :scaled :mirrored :quarter :slanted))
     (thickness (gen-integer-in 1 5)) (wrapped (gen-integer-in 0 2)))
    (:suite :mcclim.properties.formatting)
  (classify turn)
  (formatting-capture (stream)
    (loop repeat wrapped
          do (setf stream (make-instance 'standard-encapsulating-stream :stream stream)))
    (with-drawing-options (stream :line-thickness thickness :ink +red+)
      (formatting-call-with-turned-stream
       stream turn
       (lambda ()
         (flet ((make-cell ()
                  (with-output-to-output-record (stream 'climi::standard-cell-output-record nil
                                                        :min-width (first size)
                                                        :min-height (second size))
                    (with-translation (stream (first place) (second place))
                      (when content
                        (if (eq (first content) :word)
                            (write-string (second content) stream)
                            (formatting-draw-content stream content)))))))
           (let ((drawn (make-cell)) (made (make-cell)))
             (multiple-value-bind (left top) (climi::cell-content-position drawn)
               (with-output-to-output-record (stream nil nil :parent drawn)
                 (climi::ensure-gutter stream left top (first size) (second size))))
             (climi::add-gutter stream made)
             (let ((expected (formatting-record-parts drawn))
                   (found (formatting-record-parts made)))
               (holds (equalp expected found) "the parts are ~S, expected ~S"
                      found expected)))))))))

(defproperty formatting.table.an-image-on-the-line-is-no-text
    ((height (gen-integer-in 20 200)) (word (gen-formatting-word)))
    (:suite :mcclim.properties.formatting)
  (formatting-capture (stream)
    (setf (stream-cursor-position stream) (values 0 300))
    (climi::stream-write-object stream (with-output-to-output-record (stream)
                                         (draw-rectangle* stream 0 0 10 height)))
    (stream-close-text-output-record stream)
    (let ((table (formatting-table (stream)
                   (formatting-row (stream)
                     (formatting-cell (stream) (write-string word stream))))))
      (holds (formatting-close-p (formatting-top table)
                                 (nth-value 1 (stream-cursor-position stream)))))))

(defproperty formatting.table.graphics-align-at-the-bottom
    ((boxes (tuple (gen-formatting-box) (gen-formatting-box))))
    (:suite :mcclim.properties.formatting)
  (let ((bottoms (mapcar #'formatting-bottom
                         (first (formatting-table-lines
                                 (formatting-table-capture (stream)
                                   (formatting-table (stream)
                                     (formatting-row (stream)
                                       (dolist (box boxes)
                                         (formatting-cell (stream :align-y :baseline)
                                           (formatting-draw-content stream box)))))))))))
    (holds (apply #'= bottoms))))

(defproperty formatting.table.nested-tables-align-on-their-text
    ((boxes (list (gen-formatting-box) :max-length 3)) (word (gen-formatting-word))
     (textp (gen-boolean)) (y-spacing (gen-integer-in 0 20)))
    (:suite :mcclim.properties.formatting)
  (flet ((baseline-cell (content) (list :cell content :left :baseline))
         (text-top (record)
           (formatting-top (first (formatting-find-records
                                   #'formatting-text-record-p record)))))
    (let* ((contents (append (or boxes '((:box 1 1))) (and textp (list word))))
           (nested (list* :table (list :options 0 y-spacing nil)
                          (loop for content in contents
                                collect (list :row (baseline-cell content)))))
           (row (list :row (baseline-cell nested) (baseline-cell word)
                      (baseline-cell '(:box 5 50))))
           (lines (formatting-table-lines
                   (formatting-table-capture (stream)
                     (formatting-draw-table stream (list :table '(:options 0 0 nil) row))))))
      (destructuring-bind (nested word box) (subseq (first lines) 0 3)
        (if textp
            (holds (formatting-close-p (text-top nested) (text-top word)))
            (holds (formatting-close-p (formatting-bottom nested)
                                       (formatting-bottom box))))))))

(defproperty formatting.table.cells-default-to-the-top
    ((cells (list (tuple :cell (or (gen-formatting-word) (gen-formatting-box))
                         (gen-member :default :nil :top))
                  :min-length 2 :max-length 6)))
    (:suite :mcclim.properties.formatting)
  (let ((tops (mapcar #'formatting-top
                      (first (formatting-table-lines
                              (formatting-table-capture (stream)
                                (formatting-table (stream)
                                  (formatting-row (stream)
                                    (loop for (nil content align-y) in cells
                                          do (flet ((draw (stream)
                                                      (formatting-draw-content stream content)))
                                               (ecase align-y
                                                 (:default (formatting-cell (stream)
                                                             (draw stream)))
                                                 (:nil (formatting-cell (stream :align-y nil)
                                                         (draw stream)))
                                                 (:top (formatting-cell (stream :align-y :top)
                                                         (draw stream))))))))))))))
    (holds (apply #'= tops))))

;;; Cells

(defproperty formatting.cell.minimum-size
    ((content (gen-formatting-box)) (width (gen-integer-in 0 100))
     (height (gen-integer-in 0 100)))
    (:suite :mcclim.properties.formatting)
  (let ((cell (first (first (formatting-table-lines
                             (formatting-table-capture (stream)
                               (formatting-table (stream)
                                 (formatting-row (stream)
                                   (formatting-cell (stream :min-width width
                                                            :min-height height)
                                     (formatting-draw-content stream content))))))))))
    (holds (formatting-close-p (bounding-rectangle-width cell) (max width (second content))))
    (holds (formatting-close-p (bounding-rectangle-height cell)
                               (max height (third content))))))

(defproperty formatting.cell.accepts-nil-minimum
    ((option (gen-member :min-width :min-height)))
    (:suite :mcclim.properties.formatting)
  (formatting-capture (stream)
    (formatting-table (stream)
      (formatting-row (stream)
        (flet ((draw (stream)
                 (write-string "a" stream)))
          (climi::invoke-formatting-cell stream #'draw option nil))))))

(defproperty formatting.cell.fits-its-output
    ((x (gen-integer-in 0 30)) (y (gen-integer-in 0 30)) (box (gen-formatting-box)))
    (:suite :mcclim.properties.formatting)
  (destructuring-bind (width height) (rest box)
    (let ((cell (first (first (formatting-table-lines
                               (formatting-table-capture (stream)
                                 (formatting-table (stream)
                                   (formatting-row (stream)
                                     (formatting-cell (stream)
                                       (draw-rectangle* stream x y (+ x width)
                                                        (+ y height)))))))))))
      (holds (formatting-close-p (bounding-rectangle-width cell) width))
      (holds (formatting-close-p (bounding-rectangle-height cell) height)))))

;;; Item lists

(defun formatting-boxes-p (value)
  (and (consp value) (eq (first value) :boxes) (rest value)
       (every #'formatting-box-p (rest value))))

(define-generator gen-formatting-boxes () #'formatting-boxes-p
  (map (lambda (first others) (list* :boxes first others))
       (gen-formatting-box) (list (gen-formatting-box))))

(defun formatting-grid-to-adjust (stream kind width &optional (second-width width))
  (flet ((item (i)
           (formatting-cell (stream :align-x :right)
             (draw-rectangle* stream 0 0 (cond ((= i 1) second-width) ((oddp i) width) (t 5)) 10))))
    (if (eq kind :table)
        (formatting-table (stream :multiple-columns t :multiple-columns-x-spacing 4)
          (dotimes (i 6) (formatting-row (stream) (item i))))
        (formatting-item-list (stream :n-columns (unless (eq kind :automatic) 2)
                                     :row-wise (not (eq kind :columns))
                                     :initial-spacing (eq kind :initial)
                                     :equalize-column-widths (member kind '(:gap :initial))
                                     :x-spacing 4)
          (dotimes (i 6) (item i))))))

(defproperty formatting.grid-keeps-its-place-when-a-cell-grows
    ((kind (gen-member :rows :columns :gap :initial :automatic :table))
     (x (gen-integer-in 20 35)) (width (gen-integer-in 15 25)))
    (:suite :mcclim.properties.formatting)
  (classify kind)
  (let ((*formatting-page-width* 150))
    (formatting-capture (stream)
      (setf (stream-cursor-position stream) (values x 19))
      (let* ((grid (formatting-grid-to-adjust stream kind width))
             (cell (second (formatting-find-records #'cell-output-record-p grid))))
        (climi::move-output-record grid 7 11)
        (setf (stream-cursor-position stream) (values 142 95))
        (let ((left (formatting-left cell)) (top (formatting-top cell)))
          (with-output-to-output-record (stream nil nil :parent cell)
            (draw-rectangle* stream left top (+ left width 10) (+ top 10))))
        (climi::format-output-record grid stream)
        (setf (stream-cursor-position stream) (values (+ x 7) 30))
        (let* ((fresh (formatting-grid-to-adjust stream kind width (+ width 10)))
               (expected (formatting-table-places fresh)))
          (holds (equalp (formatting-table-places grid) expected))
          (climi::format-output-record grid stream)
          (holds (equalp (formatting-table-places grid) expected)))))))

(defun formatting-item-list-cells (boxes &rest options)
  "The cell records of an item list of BOXES aligned at the top left."
  (formatting-find-records
   #'cell-output-record-p
   (formatting-capture (stream)
     (apply #'climi::invoke-formatting-item-list stream
            (lambda (stream)
              (dolist (box (rest boxes))
                (formatting-cell (stream :align-x :left :align-y :top)
                  (formatting-draw-content stream box))))
            options))))

(defun formatting-slices (cells start end)
  "Split CELLS, in order, where one does not start after the end of the last."
  (let ((slices '()))
    (loop for cell in cells
          for previous = nil then before
          for before = cell
          do (if (or (null previous)
                     (< (funcall start cell) (- (funcall end previous) 1/1000)))
                 (push (list cell) slices)
                 (push cell (first slices))))
    (nreverse (mapcar #'nreverse slices))))

(defun formatting-item-list-rows (items columns rows row-wise)
  "The rows of a grid of COLUMNS and ROWS that ITEMS fill in order."
  (loop for row from 0 below rows
        collect (loop for column from 0 below columns
                      for index = (if row-wise
                                      (+ column (* row columns))
                                      (+ row (* column rows)))
                      when (< index (length items))
                        collect (nth index items))))

(defun formatting-item-list-width (boxes columns x-spacing row-wise)
  (let ((widths (loop for column in (formatting-transpose
                                     (formatting-item-list-rows
                                      (rest boxes) columns
                                      (ceiling (length (rest boxes)) columns) row-wise))
                      collect (reduce #'max (remove nil column) :key #'second))))
    (+ (reduce #'+ widths) (* x-spacing (1- (length widths))))))

(defun formatting-item-list-height (boxes columns y-spacing row-wise)
  (let ((heights (loop for row in (formatting-item-list-rows
                                   (rest boxes) columns
                                   (ceiling (length (rest boxes)) columns) row-wise)
                       when row
                         collect (reduce #'max row :key #'third))))
    (+ (reduce #'+ heights) (* y-spacing (1- (length heights))))))

(defun formatting-check-item-list (cells boxes columns rows
                                   &key row-wise x-spacing y-spacing equalize)
  "Check that CELLS fill a grid in which rows and columns line up."
  (holds (= (length (rest boxes)) (length cells)))
  (flet ((rows (items)
           (remove nil (formatting-item-list-rows items columns rows row-wise))))
    (let ((records (rows cells))
          (descriptors (rows (loop for box in (rest boxes)
                                   collect (list :cell box :left :top)))))
      (formatting-check-contents records descriptors)
      (formatting-check-columns records descriptors 0 x-spacing
                                (formatting-column-widths records equalize))
      (formatting-check-rows records descriptors y-spacing)
      (formatting-check-disjoint cells))))

(defproperty formatting.item-list.equalized-columns-are-as-wide-as-the-widest-cell
    ((boxes (gen-formatting-boxes)) (row-wise (gen-boolean))
     (limit (gen-member :n-columns :n-rows :max-width)) (count (gen-integer-in 1 6))
     (x-spacing (gen-integer-in 0 20)) (y-spacing (gen-integer-in 0 20))
     (function (gen-member :formatting-item-list :format-items)))
    (:suite :mcclim.properties.formatting)
  (classify (list limit (if row-wise :row-wise :column-wise)))
  (let* ((items (rest boxes))
         (number (length items))
         (widest (reduce #'max items :key #'second))
         (size (+ 60 (* 40 count)))
         (options (list limit (if (eq limit :max-width) size count)
                        :equalize-column-widths t :row-wise row-wise
                        :x-spacing x-spacing :y-spacing y-spacing))
         (cells (if (eq function :format-items)
                    (formatting-find-records
                     #'cell-output-record-p
                     (formatting-capture (stream)
                       (apply #'format-items items
                              :stream stream :cell-align-x :left :cell-align-y :top
                              :printer (lambda (box stream)
                                         (formatting-draw-content stream box))
                              options)))
                    (apply #'formatting-item-list-cells boxes options))))
    (flet ((fits-p (columns)
             (let ((used (if row-wise
                             (min number columns)
                             (ceiling number (ceiling number columns)))))
               (<= (+ (* used widest) (* (1- used) x-spacing)) size))))
      (let ((columns (ecase limit
                       (:n-columns count)
                       (:n-rows (ceiling number count))
                       (:max-width (or (loop for columns from number downto 1
                                             when (fits-p columns) return columns)
                                       1)))))
        (formatting-check-item-list cells boxes columns
                                    (if (eq limit :n-rows) count (ceiling number columns))
                                    :row-wise row-wise :equalize t
                                    :x-spacing x-spacing :y-spacing y-spacing)))))

(defproperty formatting.item-list.items-flow-in-order
    ((boxes (gen-formatting-boxes)) (row-wise (gen-boolean))
     (limit (gen-member :n-columns :n-rows :max-width :max-height nil))
     (count (gen-integer-in 1 6))
     (x-spacing (gen-integer-in 0 20)) (y-spacing (gen-integer-in 0 20)))
    (:suite :mcclim.properties.formatting)
  (let* ((size (+ 60 (* 40 count)))
         (items (length (rest boxes)))
         (cells (apply #'formatting-item-list-cells boxes
                       :row-wise row-wise :x-spacing x-spacing :y-spacing y-spacing
                       (ecase limit
                         ((:n-columns :n-rows) (list limit count))
                         ((:max-width :max-height) (list limit size))
                         ((nil) '())))))
    (classify (list limit (if row-wise :row-wise :column-wise)))
    (flet ((fits-p (columns)
             (if (eq limit :max-height)
                 (<= (formatting-item-list-height boxes columns y-spacing row-wise) size)
                 (<= (formatting-item-list-width boxes columns x-spacing row-wise)
                     (if limit size *formatting-page-width*)))))
      (let ((columns (cond ((eq limit :n-columns) count)
                           ((eq limit :n-rows) (ceiling items count))
                           ((eq limit :max-height)
                            (or (loop for columns from 1 to items
                                      when (fits-p columns) return columns)
                                items))
                           ((or limit row-wise)
                            (or (loop for columns from items downto 1
                                      when (fits-p columns) return columns)
                                1))
                           (t 1))))
        (formatting-check-item-list cells boxes columns
                                    (if (eq limit :n-rows) count (ceiling items columns))
                                    :row-wise row-wise :x-spacing x-spacing
                                    :y-spacing y-spacing)))))

(defproperty formatting.item-list.initial-spacing
    ((boxes (gen-formatting-boxes)) (columns (gen-integer-in 1 6))
     (x-spacing (gen-integer-in 0 20)) (y-spacing (gen-integer-in 0 20)))
    (:suite :mcclim.properties.formatting)
  (dolist (cells (formatting-slices
                  (formatting-item-list-cells boxes :n-columns columns :initial-spacing t
                                                    :x-spacing x-spacing
                                                    :y-spacing y-spacing)
                  #'formatting-left #'formatting-right))
    (holds (formatting-close-p (formatting-left (first cells)) x-spacing))))

(defproperty formatting.item-list.too-many-items-ignore-n-rows
    ((boxes (gen-formatting-boxes)) (columns (gen-integer-in 1 4))
     (rows (gen-integer-in 1 4)) (row-wise (gen-boolean)))
    (:suite :mcclim.properties.formatting)
  (let ((slices (formatting-slices
                 (formatting-item-list-cells boxes :n-columns columns :n-rows rows
                                                   :row-wise row-wise)
                 (if row-wise #'formatting-left #'formatting-top)
                 (if row-wise #'formatting-right #'formatting-bottom))))
    (when (> (length (rest boxes)) (* columns rows))
      (holds (<= (if row-wise (reduce #'max slices :key #'length) (length slices))
                 columns)))))

(defproperty formatting.item-list.columns-align
    ((boxes (gen-formatting-boxes)) (columns (gen-integer-in 1 4)))
    (:suite :mcclim.properties.formatting)
  (let ((cells (formatting-item-list-cells boxes :n-columns columns)))
    (loop for cell in cells
          for below in (nthcdr columns cells)
          do (holds (formatting-close-p (formatting-left cell) (formatting-left below))))))

(defproperty formatting.item-list.skips-intervening-records
    ((boxes (gen-formatting-boxes)) (rows (gen-integer-in 1 5)))
    (:suite :mcclim.properties.formatting)
  (flet ((edges (record)
           (mapcar #'formatting-edges
                   (formatting-find-records #'cell-output-record-p record)))
         (draw-items (stream)
           (dolist (box (rest boxes))
             (formatting-cell (stream)
               (formatting-draw-content stream box)))))
    (holds (equalp (edges (formatting-capture (stream)
                            (formatting-item-list (stream :n-rows rows)
                              (draw-items stream))))
                   (edges (formatting-capture (stream)
                            (formatting-item-list (stream :n-rows rows)
                              (with-output-as-presentation (stream 0 'integer)
                                (draw-items stream)))))))))

(defproperty formatting.item-list.format-items-matches-the-macro
    ((boxes (gen-formatting-boxes)) (columns (gen-integer-in 1 5)) (vector (gen-boolean))
     (align-x (gen-member :left :center :right)) (align-y (gen-member :top :center :bottom)))
    (:suite :mcclim.properties.formatting)
  (flet ((edges (record)
           (mapcar #'formatting-edges
                   (formatting-find-records #'cell-output-record-p record)))
         (print-box (box stream)
           (formatting-draw-content stream box)))
    (holds (equalp (edges (formatting-capture (stream)
                            (formatting-item-list (stream :n-columns columns)
                              (dolist (box (rest boxes))
                                (formatting-cell (stream :align-x align-x :align-y align-y)
                                  (print-box box stream))))))
                   (edges (formatting-capture (stream)
                            (format-items (if vector
                                              (coerce (rest boxes) 'vector)
                                              (rest boxes))
                                          :stream stream :printer #'print-box
                                          :n-columns columns
                                          :cell-align-x align-x
                                          :cell-align-y align-y)))))))

;;; Extents

(defvar *formatting-extent-reads* 0)

(defclass formatting-counted-record () ())

(defmethod bounding-rectangle* :before ((record formatting-counted-record))
  (incf *formatting-extent-reads*))

(defclass formatting-counted-cell
    (formatting-counted-record climi::standard-cell-output-record) ())
(defclass formatting-counted-row
    (formatting-counted-record climi::standard-row-output-record) ())
(defclass formatting-counted-column
    (formatting-counted-record climi::standard-column-output-record) ())

(defun formatting-draw-counted (stream kind count)
  "COUNT cells in rows of one, in one column, in rows that are folded, or in a list."
  (flet ((draw-cell (index)
           (formatting-cell (stream :record-type 'formatting-counted-cell)
             (draw-rectangle* stream 0 0 (+ 5 (mod index 7)) (+ 5 (mod index 3))))))
    (ecase kind
      ((:rows :multiple-columns)
       (formatting-table (stream :multiple-columns (when (eq kind :multiple-columns) 4))
         (dotimes (index count)
           (formatting-row (stream :record-type 'formatting-counted-row)
             (draw-cell index)))))
      (:column
       (formatting-table (stream)
         (formatting-column (stream :record-type 'formatting-counted-column)
           (dotimes (index count) (draw-cell index)))))
      (:item-list
       (formatting-item-list (stream :n-columns 4)
         (dotimes (index count) (draw-cell index)))))))

(defun formatting-extent-reads (kind count)
  (let ((*formatting-extent-reads* 0))
    (formatting-capture (stream) (formatting-draw-counted stream kind count))
    *formatting-extent-reads*))

(defproperty formatting.extents-are-read-a-few-times-for-each-cell
    ((kind (gen-member :rows :column :multiple-columns :item-list)))
    (:suite :mcclim.properties.formatting :cost :heavy)
  (let ((few (/ (formatting-extent-reads kind 40) 40))
        (many (/ (formatting-extent-reads kind 160) 160)))
    (holds (< many (* 3/2 few)) "~S for each of 40 cells, ~S for each of 160" few many)))

(defun formatting-check-extents (record)
  "RECORD and all in it are as large as their children together."
  (when (typep record 'climi::compound-output-record)
    (unless (or (zerop (output-record-count record))
                (typep record 'climi::stream-output-history-mixin))
      (holds (every #'formatting-close-p
                    (multiple-value-list (climi::%tree-recompute-extent* record))
                    (formatting-edges record))
             "record ~S" record))
    (map-over-output-records #'formatting-check-extents record)))

(defproperty formatting.table.extents-cover-the-cells
    ((table (gen-formatting-table :nested t)) (by-columns (gen-boolean))
     (multiple-columns (gen-member nil 2 3)) (wrap (gen-boolean)))
    (:suite :mcclim.properties.formatting)
  (formatting-check-extents
   (formatting-table-capture (stream)
     (formatting-draw-table stream table :by-columns by-columns :wrap wrap
                                         :multiple-columns multiple-columns))))

;;; Borders

(defun formatting-draw-bordered-table (stream table place &rest options)
  "Draw TABLE with a border around each row, each cell or the output in each cell."
  (flet ((call-with-border (here function)
           (if (eq here place)
               (apply #'climi::invoke-surrounding-output-with-border stream function
                      :move-cursor nil options)
               (funcall function stream))))
    (destructuring-bind (x-spacing y-spacing equalize) (rest (second table))
      (formatting-table (stream :x-spacing x-spacing :y-spacing y-spacing
                                :equalize-column-widths equalize)
        (dolist (cells (formatting-table-rows table))
          (call-with-border
           :row
           (lambda (stream)
             (formatting-row (stream)
               (loop for (content align-x align-y) in (mapcar #'rest cells)
                     do (call-with-border
                         :cell
                         (lambda (stream)
                           (formatting-cell (stream :align-x align-x :align-y align-y)
                             (call-with-border
                              :content
                              (lambda (stream)
                                (formatting-draw-content stream content)))))))))))))))

(defun formatting-check-border (border)
  "What is drawn around the contents of BORDER lies where a new border would."
  (let ((contents (formatting-edges (climi::inner-record border)))
        (offsets '(-4 -4 4 4)))
    (holds (every #'formatting-close-p
                  (formatting-edges border)
                  (mapcar (lambda (edge offset)
                            (if (minusp offset)
                                (1- (+ edge offset))
                                (1+ (+ edge offset))))
                          contents offsets))
           "a border at ~S around ~S" (formatting-edges border) contents)))

(defproperty formatting.table.borders-surround-what-the-table-moved
    ((table (gen-formatting-table)) (place (gen-member :row :cell :content))
     (again (gen-boolean)))
    (:suite :mcclim.properties.formatting :max-size 6)
  (classify place)
  (formatting-capture (stream)
    (setf (stream-cursor-position stream) (values 20 10))
    (let ((record (formatting-draw-bordered-table stream table place)))
      (when again
        (climi::format-output-record record stream))
      (let ((borders (formatting-find-records
                      (lambda (record) (typep record 'climi::bordered-output-record))
                      record)))
        (holds borders)
        (mapc #'formatting-check-border borders)
        (formatting-check-extents record)))))

(defun formatting-replace-by-box (stream cell width)
  "Replace the output in CELL by a box at the same place, drawn at zero for whole pixels."
  (let ((left (formatting-left cell))
        (top (formatting-top cell))
        (box (with-output-to-output-record (stream)
               (draw-rectangle* stream 0 0 width 10))))
    (clear-output-record cell)
    (setf (output-record-position box) (values left top))
    (add-output-record box cell)))

(defun formatting-check-text-lines (border)
  "Each line that BORDER draws lies at its text."
  (let ((texts (formatting-find-records #'formatting-text-record-p
                                        (climi::inner-record border)))
        (lines (formatting-line-records border)))
    (holds (= (length texts) (length lines)))
    (loop for text in texts
          for line in lines
          do (holds (formatting-close-p (formatting-left text) (formatting-left line) 1)
                    "a line at ~S, its text at ~S" (formatting-edges line)
                    (formatting-edges text))
             (holds (formatting-close-p (formatting-right text) (formatting-right line) 1))
             (holds (<= (formatting-top text) (formatting-top line)
                        (formatting-bottom line) (+ (formatting-bottom text) 1))))))

(defproperty formatting.table.lines-follow-the-text-inside-a-row
    ((shape (gen-member :underline :crossout))
     (words (tuple (gen-formatting-word) (gen-formatting-word) (gen-formatting-word)))
     (difference (gen-integer-in 3 30)) (empty (gen-boolean)))
    (:suite :mcclim.properties.formatting)
  (classify shape)
  (formatting-capture (stream)
    (let* ((boxes '())
           (table (formatting-table (stream :x-spacing 5 :y-spacing 5)
                    (surrounding-output-with-border (stream :shape shape :move-cursor nil)
                      (formatting-row (stream)
                        (dolist (word words)
                          (formatting-cell (stream) (write-string word stream)))
                        (when empty
                          (formatting-cell (stream)))))
                    (formatting-row (stream)
                      (dolist (width '(100 100 100))
                        (push (formatting-cell (stream)
                                (draw-rectangle* stream 0 0 width 10))
                              boxes)))))
           (row (first (formatting-find-records #'row-output-record-p table)))
           (border (first (formatting-find-records
                           (lambda (record) (typep record 'climi::bordered-output-record))
                           table)))
           (before (formatting-edges row)))
      (formatting-check-text-lines border)
      (formatting-replace-by-box stream (third boxes) (+ 100 difference))
      (formatting-replace-by-box stream (second boxes) (- 100 difference))
      (adjust-table-cells table stream)
      (holds (every #'formatting-close-p before (formatting-edges row)))
      (formatting-check-text-lines border)
      (let ((drawn (slot-value border 'climi::over)))
        (adjust-table-cells table stream)
        (holds (eq drawn (slot-value border 'climi::over))
               "the border was drawn again although nothing moved")))))

;;; A border around a whole table, or around more than that

(defun formatting-draw-moving-table (stream words boxes)
  "A row of WORDS over a row of three boxes, which are pushed on the vector BOXES."
  (formatting-table (stream :x-spacing 5 :y-spacing 5)
    (formatting-row (stream)
      (dolist (word words)
        (formatting-cell (stream) (when word (write-string word stream)))))
    (formatting-row (stream)
      (dotimes (i 3)
        (vector-push (formatting-cell (stream) (draw-rectangle* stream 0 0 100 10))
                     boxes)))))

(defproperty formatting.table.lines-follow-the-text-inside-a-table
    ((shape (gen-member :underline :crossout)) (change (gen-member :table :nested :column))
     (words (tuple (gen-formatting-word) (gen-formatting-word)))
     (difference (gen-integer-in 3 30)))
    (:suite :mcclim.properties.formatting)
  (classify change)
  (formatting-capture (stream)
    (let* ((boxes (make-array 3 :fill-pointer 0))
           (words (cons nil words))
           (table nil)
           (border
             (surrounding-output-with-border (stream :shape shape :move-cursor nil)
               (ecase change
                 (:table (setf table (formatting-draw-moving-table stream words boxes)))
                 (:nested
                  (formatting-table (stream)
                    (formatting-row (stream)
                      (formatting-cell (stream)
                        (setf table (formatting-draw-moving-table stream words boxes))))))
                 (:column
                  (draw-rectangle* stream 0 0 600 60 :filled nil)
                  (setf table (formatting-draw-moving-table stream words boxes))))))
           (contents (climi::inner-record border))
           (before (formatting-edges contents)))
      (flet ((lay-out ()
               (if (eq change :column)
                   (climi::format-output-record table stream)
                   (adjust-table-cells table stream))))
        (formatting-check-text-lines border)
        (cond ((eq change :column)
               ;; Nothing is left at the edge of the table, which moves back to its place.
               (clear-output-record
                (first (formatting-find-records #'cell-output-record-p table)))
               (clear-output-record (aref boxes 0)))
              (t
               (formatting-replace-by-box stream (aref boxes 2) (+ 100 difference))
               (formatting-replace-by-box stream (aref boxes 1) (- 100 difference))))
        (lay-out)
        (holds (every #'formatting-close-p before (formatting-edges contents)))
        (formatting-check-text-lines border)
        (let ((drawn (slot-value border 'climi::over)))
          (lay-out)
          (holds (eq drawn (slot-value border 'climi::over))
                 "the border was drawn again although nothing moved"))))))

;;; A row that a program makes from the protocol class alone

(defclass formatting-own-row (row-output-record)
  ((parent :initform nil :accessor output-record-parent)
   (cells :initform '() :accessor output-record-children)))

(defmethod bounding-rectangle* ((row formatting-own-row))
  (let ((cells (output-record-children row)))
    (if (null cells)
        (values 0 0 0 0)
        (values (reduce #'min cells :key #'formatting-left)
                (reduce #'min cells :key #'formatting-top)
                (reduce #'max cells :key #'formatting-right)
                (reduce #'max cells :key #'formatting-bottom)))))

(defmethod output-record-position ((row formatting-own-row))
  (bounding-rectangle-position row))

(climi::defmethod* (setf output-record-position) (x y (row formatting-own-row))
  (multiple-value-bind (old-x old-y) (output-record-position row)
    (dolist (cell (output-record-children row))
      (climi::move-output-record cell (- x old-x) (- y old-y))))
  (values x y))

(defmethod add-output-record (cell (row formatting-own-row))
  (setf (output-record-children row) (append (output-record-children row) (list cell))
        (output-record-parent cell) row))

(defmethod output-record-count ((row formatting-own-row))
  (length (output-record-children row)))

(defmethod climi::map-over-output-records-1 (function (row formatting-own-row) arguments)
  (dolist (cell (output-record-children row))
    (apply function cell arguments)))

(defmethod map-over-row-cells (function (row formatting-own-row))
  (mapc function (output-record-children row)))

(defmethod recompute-extent-for-changed-child ((row formatting-own-row) cell x1 y1 x2 y2)
  (declare (ignore cell x1 y1 x2 y2))
  row)

(defproperty formatting.table.rows-of-an-own-class-are-laid-out
    ((table (gen-formatting-table)))
    (:suite :mcclim.properties.formatting :max-size 6)
  (destructuring-bind (x-spacing y-spacing equalize) (rest (second table))
    (flet ((places (row-type)
             (mapcar #'formatting-edges
                     (formatting-find-records
                      #'cell-output-record-p
                      (formatting-capture (stream)
                        (formatting-table (stream :x-spacing x-spacing :y-spacing y-spacing
                                                  :equalize-column-widths equalize)
                          (dolist (cells (formatting-table-rows table))
                            (formatting-row (stream :record-type row-type)
                              (dolist (cell cells)
                                (formatting-draw-cell stream cell))))))))))
      (holds (equalp (places 'climi::standard-row-output-record)
                     (places 'formatting-own-row))))))

;;; What stands in a border is laid out where it was written.

(defun formatting-around-part (stream around body)
  (ecase around
    (:nothing (funcall body))
    (:border (surrounding-output-with-border (stream) (funcall body)))
    (:border-off-the-line
     (surrounding-output-with-border (stream :move-cursor nil) (funcall body)))
    (:outline (surrounding-output-with-border (stream :outline-p t) (funcall body)))
    (:presentation (with-output-as-presentation (stream around 'symbol) (funcall body)))))

(define-generator gen-formatting-around () #'symbolp
  (gen-member :nothing :border :border-off-the-line :outline :presentation))

(defproperty formatting.table.parts-stay-in-order
    ((parts (gen-member :rows :columns :cells :column-cells :items))
     (arounds (list (gen-formatting-around) :min-length 2 :max-length 5))
     (lines (gen-integer-in 1 3)))
    (:suite :mcclim.properties.formatting)
  (classify parts)
  (formatting-capture (stream)
    (let ((cells '()))
      (labels ((cell ()
                 (push (formatting-cell (stream)
                         (loop repeat (1- lines) do (write-line "ab" stream))
                         (write-string "ab" stream))
                       cells))
               (row () (formatting-row (stream) (cell)))
               (column () (formatting-column (stream) (cell)))
               (all (part)
                 (dolist (around arounds)
                   (formatting-around-part stream around part))))
        (ecase parts
          (:rows (formatting-table (stream) (all #'row)))
          (:columns (formatting-table (stream) (all #'column)))
          (:cells (formatting-table (stream) (formatting-row (stream) (all #'cell))))
          (:column-cells (formatting-table (stream) (formatting-column (stream) (all #'cell))))
          (:items (formatting-item-list (stream :n-columns 1) (all #'cell)))))
      (let ((places (loop for cell in (reverse cells)
                          collect (multiple-value-bind (x y) (output-record-position cell)
                                    (if (member parts '(:columns :cells)) x y)))))
        (holds (apply #'< places) "The places of the cells in the order they are written: ~S"
               places)))))
