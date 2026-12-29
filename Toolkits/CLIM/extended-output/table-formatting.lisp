;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 2001 Alexey Dejneka <adejneka@comail.ru>
;;;  (c) copyright 2003 Gilbert Baumann <unk6@rz.uni-karlsruhe.de>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Macros and functions for formatting tables and item lists.
;;;

;;; TODO:
;;;
;;; - Check types: RATIONAL, COORDINATE, REAL?
;;; - Check default values of unsupplied arguments.
;;; - Better error detection.
;;; -
;;; - Multiple columns:
;;; - - all columns are assumed to have the same width;
;;; - - all columns have the same number of rows; they should have the
;;;     same height.
;;; - :MOVE-CURSOR T support.
;;; - All types of widths, heights.
;;;   width, height too?

;;; - I would prefer if the INITIALIZE-INSTANCE would grok spacing and
;;;   all. Hmm, is that correct?

;;; The question araise if we need to support something like:
;;; (formatting-row ()
;;;   (with-output-as-presentation ()
;;;     (formatting-cell ())
;;;     (formatting-cell ())))

;;; Further: Should this table be somehow dynamic? That is when cell
;;; contents change also rerun the layout protocol? Or is that somehow
;;; covered by the incremental redisplay?

;;; Guess, we just do, it couldn't hurt.

(in-package #:clim-internals)

;;; Macro argument checking

(eval-when (:compile-toplevel :load-toplevel :execute)
  ;; FORMAT-ITEMS uses FORMATTING-CELL, so we need this function at
  ;; compile-time.
  (defun %maybe-check-constant-keyword-arguments
      (record-type standard-record-type arguments valid-keywords)
    (when (and (constantp record-type)
               (eq (eval record-type) standard-record-type))
      (loop for (key nil) on arguments by #'cddr
            when (constantp key)
              do (let ((key (eval key)))
                   (unless (or (eq key :record-type)
                               (member key valid-keywords))
                     (with-current-source-form (arguments)
                       (error "~@<~S is not a valid initarg for ~S.~@:>"
                              key standard-record-type))))))))

;;; Helper macro for defining FORMATTING-* macros in the corresponding
;;; INVOKE-FORMATTING-* functions.
;;;
;;; ARGS is a list of argument specifications of the form
;;;
;;;   (name &key bindp default transform passp)
;;;
;;; where NAME specifies the name of the keyword argument in the
;;; generated function and the generated macro.
;;;
;;; BINDP controls whether NAME should be bound when BODY is evaluated
;;; even if the argument is just "passed through".
;;;
;;; DEFAULT specifies a default value for the argument. Defaulting is
;;; done in the generated function, not the macro.
;;;
;;; TRANSFORM is a form that computes a new value for the argument
;;; based on the current value (that is, the form can refer to NAME),
;;; for example normalizing the value.
;;;
;;; PASSP, which defaults to true, controls whether the argument is
;;; passed to the output record as an initarg.
(defmacro define-formatting-macro ((name standard-output-record-class &key at-cursor)
                                   args
                                   ((stream-var record-var) &body body))
  (check-type stream-var symbol)
  (check-type record-var symbol)
  (let* ((invoke-name (alexandria:symbolicate '#:invoke- name))
         (keywords '())
         (keyword-arguments '())
         (keyword-arguments/defaults '())
         (transformed-keyword-arguments '())
         (remove-keyword-arguments '()))
    (mapc (lambda (arg)
            (destructuring-bind (name &key bindp
                                           (default nil defaultp)
                                           (transform nil transformp)
                                           (passp t))
                arg
              (let ((keyword (alexandria:make-keyword name)))
                (appendf keywords (list keyword))
                (appendf keyword-arguments (list name))
                (when bindp
                  (appendf keyword-arguments/defaults
                           (list name)))
                (when (or defaultp transformp)
                  (appendf keyword-arguments/defaults
                           (list `(,name ,default))))
                (when (and passp (or defaultp transformp))
                  (appendf transformed-keyword-arguments
                           `(,keyword ,(if transformp
                                           transform
                                           name))))
                (when (or defaultp transformp (not passp))
                  (appendf remove-keyword-arguments (list keyword))))))
          args)
    `(progn
       (defun ,invoke-name (,stream-var continuation
                            &rest args
                            &key (record-type ',standard-output-record-class)
                                 ,@keyword-arguments/defaults
                            &allow-other-keys)
         (require-recording-stream ,stream-var)
         ,@(when at-cursor
             `((setf continuation (table-body-at-cursor ,stream-var continuation))))
         ((lambda (,record-var) ,@body)
          (with-keywords-removed (args (:record-type ,@remove-keyword-arguments))
            (apply #'invoke-with-output-to-output-record ,stream-var
                   (lambda (,stream-var ,record-var)
                     (declare (ignore ,record-var))
                     (funcall continuation ,stream-var))
                   record-type ,@transformed-keyword-arguments
                   args))))

       (defmacro ,name ((&optional (stream t)
                         &rest args
                         &key (record-type '',standard-output-record-class)
                              ,@keyword-arguments
                         &allow-other-keys)
                        &body body)
         (declare (ignore ,@keyword-arguments)
           #+sbcl (sb-ext:muffle-conditions sb-kernel:&optional-and-&key-in-lambda-list))
         ;; If RECORD-TYPE is the default, make sure that all keyword
         ;; arguments with constant keys correspond to known initargs.
         (%maybe-check-constant-keyword-arguments
          record-type ',standard-output-record-class args ',keywords)
         (with-stream-designator (stream '*standard-output*)
           (gen-invoke-trampoline
            ',invoke-name (list stream) args body))))))

;;; Tables and item lists have their upper left corner at the cursor. It goes on after the last
;;; cell, on a line that ends where the table ends.
(defun format-insert-table (record stream move-cursor)
  (stream-close-text-output-record stream)
  (setf (output-record-position record) (stream-cursor-position stream))
  (format-insert-record record stream nil)
  (when (and move-cursor (not (null-bounding-rectangle-p record)))
    (move-cursor-to-last-line record stream)))

(defun line-of-text-height (stream)
  (- (stream-line-height stream) (stream-vertical-spacing stream)))

(defun compute-last-line-height (record)
  "The height of the largest letters in RECORD since its last line break. A cell and an object on
a line have lines of their own."
  (let ((height 0))
    (labels ((mark (record)
               (when (typep record 'compound-output-record)
                 (setf (output-record-height-kept-p record) t)))
             (visit (record)
               (mark record)
               (typecase record
                 (standard-text-displayed-output-record (visit-text record))
                 (cell-output-record (maxf height (last-line-height record)))
                 (t (map-over-output-records #'visit record))))
             (visit-text (record)
               (let ((start (text-output-record-last-line record)))
                 (when (plusp start)
                   (setf height 0))
                 (loop with children = (output-record-children record)
                       for index from start below (length children)
                       for child = (aref children index)
                       do (maxf height (if (typep child 'draw-text-output-record)
                                           (bounding-rectangle-height child)
                                           (last-line-height child)))))
               (when (text-output-record-closed record)
                 (setf height 0))))
      (mark record)
      (if (cell-output-record-p record)
          (map-over-output-records #'visit record)
          (visit record)))
    height))

(defun move-cursor-to-last-line (record stream)
  "Move the cursor from the lower right corner of RECORD up by the height of the current line,
which RECORD is a part of. The corner lies at whole pixels, so the height is that of recorded text."
  (let* ((cursor (stream-text-cursor stream))
         (used-p (line-used-p stream))
         (height (reduce #'max (rest (cursor-line-texts cursor))
                         :key #'last-line-height
                         :initial-value (max (nth-value 1 (text-metrics stream " "))
                                             (cursor-line-size cursor)
                                             (last-line-height record)))))
    (setf (stream-cursor-position stream)
          (values (bounding-rectangle-max-x record) (- (bounding-rectangle-max-y record) height))
          (needs-scroll-p stream) t)
    (when used-p
      (note-line-used stream))
    ;; The text that follows may have a smaller text style.
    (keep-line-size stream height)))

(defun format-insert-record (record stream move-cursor)
  (if (null move-cursor)
      (cond
        ((stream-recording-p stream)
         (stream-close-text-output-record stream)
         (stream-add-output-record stream record))
        ((stream-drawing-p stream)
         ;; See #1423. --jd 2025-02-07
         (with-identity-transformation (stream)
           (replay-output-record record stream))))
      (multiple-value-bind (cx cy) (output-record-offset record)
        (set-output-record-origin record cx cy)
        (stream-write-object stream record))))

;;; Cell formatting

;;; Text occupies its line from the cursor on, even where it leaves no ink.
(defun cell-content-position (cell)
  (if (zerop (output-record-count cell))
      (values 0 0)
      (multiple-value-bind (left top) (bounding-rectangle-position cell)
        (labels ((visit (record)
                   (if (text-displayed-output-record-p record)
                       (multiple-value-bind (x y)
                           (output-record-start-cursor-position record)
                         (minf left x)
                         (minf top y))
                       (map-over-output-records #'visit record))))
          (map-over-output-records #'visit cell))
        (values left top))))

;;; STANDARD-CELL-OUTPUT-RECORD class
(defclass standard-cell-output-record (cell-output-record
                                       standard-sequence-output-record)
  ((align-x    :initarg :align-x    :reader cell-align-x)
   (align-y    :initarg :align-y    :reader cell-align-y)
   (min-width  :initarg :min-width  :accessor cell-min-width)
   (min-height :initarg :min-height :accessor cell-min-height)
   (last-line-height :initform nil :accessor cell-last-line-height))
  (:default-initargs
   :align-x :left :align-y :top :min-width 0 :min-height 0))

(defun last-line-height (record)
  "The height of COMPUTE-LAST-LINE-HEIGHT. Each cell that counts keeps its own."
  (if (typep record 'standard-cell-output-record)
      (or (cell-last-line-height record)
          (setf (cell-last-line-height record) (compute-last-line-height record)))
      (compute-last-line-height record)))

(defun note-contents-changed (record)
  "Forget the heights that the cells around a change in RECORD keep."
  ;; No cell above a record without the mark keeps a height that depends on it.
  (loop for around = record then (output-record-parent around)
        while around
        do (when (typep around 'compound-output-record)
             (unless (output-record-height-kept-p around)
               (return))
             (setf (output-record-height-kept-p around) nil))
           (when (typep around 'standard-cell-output-record)
             (setf (cell-last-line-height around) nil))))

(defun add-gutter (stream cell)
  "Add a record to CELL that draws nothing and is as large as the cell has to be."
  (multiple-value-bind (left top) (cell-content-position cell)
    (let ((width (cell-min-width cell)) (height (cell-min-height cell)))
      (if (rectilinear-transformation-p (medium-transformation stream))
          (let ((gutter (make-instance 'standard-sequence-output-record))
                (inner-stream (encapsulating-stream-stream* stream)))
            (add-output-record (make-instance 'draw-rectangle-output-record
                                              :stream inner-stream :ink +transparent-ink+
                                              :left left :top top
                                              :right (+ left (max width 1))
                                              :bottom (+ top (max height 1))
                                              :filled t)
                               gutter)
            (add-output-record gutter cell))
          (with-output-to-output-record (stream nil nil :parent cell)
            (ensure-gutter stream left top width height))))))

(defun add-table-part (stream record)
  "Add RECORD, a row, a column or a cell, behind what was written before it. One line in a border
is a word of the text line around it, which is not in the table until it is closed."
  (stream-close-text-output-record stream)
  (stream-add-output-record stream record))

(define-formatting-macro (formatting-cell standard-cell-output-record)
    ((align-x :default :left)
     (align-y :default :top)
     (min-width :default 0
                :transform (parse-space stream (or min-width 0) :horizontal))
     (min-height :default 0
                 :transform (parse-space stream (or min-height 0) :vertical)))
  ((stream record)
   (add-gutter stream record)
   (add-table-part stream record)
   record))

(defmethod note-output-record-child-changed :before
    ((record table-output-record)
     child mode old-position old-bounding-rectangle stream
     &optional erases moves draws erase-overlapping move-overlapping)
  (declare (ignore child mode old-position old-bounding-rectangle
                   erases moves draws erase-overlapping move-overlapping))
  (format-output-record record stream))

(defmethod note-output-record-child-changed :before
    ((record item-list-output-record)
     child mode old-position old-bounding-rectangle stream
     &optional erases moves draws erase-overlapping move-overlapping)
  (declare (ignore child mode old-position old-bounding-rectangle
                   erases moves draws erase-overlapping move-overlapping))
  (format-output-record record stream))

(defmethod note-output-record-child-changed :before
    ((record text-displayed-output-record)
     child mode old-position old-bounding-rectangle stream
     &optional erases moves draws erase-overlapping move-overlapping)
  (declare (ignore child mode old-position old-bounding-rectangle
                   erases moves draws erase-overlapping move-overlapping))
  (rewrap-text-output-record stream record))


;;; Generic block formatting
(defclass block-output-record-mixin ()
  ()
  (:documentation "The class representing one-dimensional blocks of cells."))

(defmethod replay-output-record ((bl block-output-record-mixin) stream
                                 &optional (region (sheet-visible-region stream))
                                           (x-offset 0) (y-offset 0))
  (with-drawing-options (stream :clipping-region region)
    (let (other-records)
      (map-over-records-to-replay
       #'(lambda (record)
           (if (cell-output-record-p record)
               (replay-output-record record stream region x-offset y-offset)
               (push record other-records)))
       bl stream region x-offset y-offset)
      (mapc #'(lambda (record)
                (replay-output-record record stream region x-offset y-offset))
            (nreverse other-records)))))

(defmethod map-over-block-cells (function (block block-output-record-mixin))
  ;; ### we need to do better -- yeah! how?
  (labels ((foo (row-record)
             (map-over-output-records
              (lambda (record)
                (if (cell-output-record-p record)
                    (funcall function record)
                    (foo record)))
              row-record)))
    (declare (dynamic-extent #'foo))
    (foo block)))


;;; Row formatting

;;; STANDARD-ROW-OUTPUT-RECORD class
(defclass standard-row-output-record (row-output-record
                                      block-output-record-mixin
                                      standard-sequence-output-record)
  ())

(defmethod map-over-row-cells (function
                               (row-record standard-row-output-record))
  (map-over-block-cells function row-record))

(define-formatting-macro (formatting-row standard-row-output-record)
    ()
  ((stream record)
   (add-table-part stream record)
   record))


;;; Column formatting

;;; STANDARD-COLUMN-OUTPUT-RECORD class
(defclass standard-column-output-record (column-output-record
                                         block-output-record-mixin
                                         standard-sequence-output-record)
  ())

(defmethod map-over-column-cells (function (column-record standard-column-output-record))
  (map-over-block-cells function column-record))

(define-formatting-macro (formatting-column standard-column-output-record)
    ()
  ((stream record)
   (add-table-part stream record)
   record))


;;; Table formatting

(defclass grid-position-mixin ()
  (;; Child changes can move both the bounds and the output record origin
   ;; before we get to lay the grid out again. Keep its last corner here.
   (anchor-x :initform nil)
   (anchor-y :initform nil)
   ;; The first cell can start inside the grid, for example when aligned right.
   (grid-inset-x :initform 0)
   (grid-inset-y :initform 0)))

;;; STANDARD-TABLE-OUTPUT-RECORD class
(defclass standard-table-output-record (table-output-record
                                        grid-position-mixin
                                        standard-sequence-output-record)
  (;; standard slots
   (x-spacing :initarg :x-spacing)
   (y-spacing :initarg :y-spacing)
   (multiple-columns :initarg :multiple-columns)
   (multiple-columns-x-spacing :initarg :multiple-columns-x-spacing)
   (equalize-column-widths :initarg :equalize-column-widths)
   ;; book keeping -- communication from adjust-table-cells to
   ;; adjust-multiple-columns
   (widths)
   (heights)                            ;needed?
   (rows))
  (:default-initargs
   :multiple-columns nil
   :multiple-columns-x-spacing nil
   :equalize-column-widths nil))

(defmethod initialize-instance :after ((table standard-table-output-record)
                                       &rest initargs)
  (declare (ignore initargs))
  (when (null (slot-value table 'multiple-columns-x-spacing))
    (setf (slot-value table 'multiple-columns-x-spacing)
          (slot-value table 'x-spacing))))

(defmethod replay-output-record ((table standard-table-output-record) stream
                                 &optional (region (sheet-visible-region stream))
                                           (x-offset 0) (y-offset 0))
  (with-drawing-options (stream :clipping-region region)
    (let (other-records)
      (map-over-records-to-replay
       #'(lambda (record)
           (if (or (column-output-record-p record)
                   (row-output-record-p record))
               (replay-output-record record stream region x-offset y-offset)
               (push record other-records)))
       table stream region x-offset y-offset)
      (mapc #'(lambda (record)
                (replay-output-record record stream region x-offset y-offset))
            (nreverse other-records)))))

(defun row-table-p (table)
  (map-over-table-elements (lambda (record)
                             (return-from row-table-p (row-output-record-p record)))
                           table :row-or-column)
  nil)

(defmethod* (setf output-record-position) :before
    (nx ny (table grid-position-mixin))
  (with-slots (anchor-x anchor-y) table
    (if anchor-x
        (with-output-record-offset (dx dy ox oy nx ny table)
          (incf anchor-x dx)
          (incf anchor-y dy))
        ;; An empty table has no corner until it is inserted.
        (setf anchor-x nx anchor-y ny))))

(defun table-anchor (table stream)
  (with-slots (anchor-x anchor-y) table
    (if anchor-x
        (values anchor-x anchor-y)
        (stream-cursor-position stream))))

(defun finish-grid-layout (table x y)
  (unless (null-bounding-rectangle-p table)
    (multiple-value-bind (left top) (output-record-position table)
      (setf (slot-value table 'anchor-x) left
            (slot-value table 'anchor-y) top)
      (unless (and (= x left) (= y top))
        (incf (slot-value table 'grid-inset-x) (- left x))
        (incf (slot-value table 'grid-inset-y) (- top y))
        ;; On first display FORMAT-INSERT-TABLE does this.
        (when (output-record-parent table)
          (move-formatted-record table x y)))))
  table)

(defun move-formatted-record (record x y)
  "Move RECORD and draw the borders around it again, also if their contents keep their extent."
  (note-moved-inside record)
  (setf (output-record-position record) (values x y))
  (renew-borders-around record))

(defmethod format-output-record ((table standard-table-output-record) stream)
  (multiple-value-bind (x y) (table-anchor table stream)
    (adjust-table-cells table stream)
    (when (and (slot-value table 'multiple-columns) (row-table-p table))
      (adjust-multiple-columns table stream))
    (finish-grid-layout table x y)))

(defun table-body-at-cursor (stream body)
  "Record the rows at the cursor where the table will be inserted. Each row
and cell still has its own viewport starting at zero."
  (stream-close-text-output-record stream)
  (multiple-value-bind (x y) (stream-cursor-position stream)
    (lambda (stream)
      ;; Move the whole page so borders and text between rows wrap as before.
      (with-bounding-rectangle* (:width width :height height) (stream-page-region stream)
        (with-temporary-margins (stream :left `(:absolute ,x) :top `(:absolute ,y)
                                        :right `(:absolute ,(+ x width))
                                        :bottom `(:absolute ,(+ y height)))
          (setf (stream-cursor-position stream) (values x y))
          (multiple-value-prog1 (funcall body stream)
            (stream-close-text-output-record stream)))))))

(define-formatting-macro (formatting-table standard-table-output-record :at-cursor t)
    ((move-cursor :default t :passp nil)
     (x-spacing :transform (parse-space stream (or x-spacing #\Space) :horizontal))
     (y-spacing :transform (parse-space stream (or y-spacing
                                                   (stream-vertical-spacing stream))
                                        :vertical))
     (multiple-columns)
     (multiple-columns-x-spacing :transform (if multiple-columns-x-spacing
                                                (parse-space stream multiple-columns-x-spacing :horizontal)
                                                x-spacing))
     (equalize-column-widths))
  ((stream record)
   (format-output-record record stream)
   (format-insert-table record stream move-cursor)
   record))

;;; Think about rewriting this using a common superclass for row and
;;; column records.

(defmethod map-over-table-elements
    (function (table-record standard-table-output-record) (type (eql :row)))
  (labels ((row-mapper (table-record)
             (map-over-output-records
              (lambda (record)
                (if (row-output-record-p record)
                    (funcall function record)
                    (row-mapper record)))
              table-record)))
    (declare (dynamic-extent #'row-mapper))
    (row-mapper table-record)))

(defmethod map-over-table-elements
    (function (table-record standard-table-output-record) (type (eql :column)))
  (labels ((col-mapper (table-record)
             (map-over-output-records
              (lambda (record)
                (if (column-output-record-p record)
                    (funcall function record)
                    (col-mapper record)))
              table-record)))
    (declare (dynamic-extent #'col-mapper))
    (col-mapper table-record)))

(defmethod map-over-table-elements (function
                                    (table-record standard-table-output-record)
                                    (type (eql :row-or-column)))
  (labels ((row-and-col-mapper (table-record)
             (map-over-output-records
              (lambda (record)
                (if (or (row-output-record-p record)
                        (column-output-record-p record))
                    (funcall function record)
                    (row-and-col-mapper record)))
              table-record)))
    (declare (dynamic-extent #'row-and-col-mapper))
    (row-and-col-mapper table-record)))


;;; Item list formatting

(defclass standard-item-list-output-record (item-list-output-record
                                            block-output-record-mixin
                                            grid-position-mixin
                                            standard-sequence-output-record)
  ((x-spacing :initarg :x-spacing)
   (y-spacing :initarg :y-spacing)
   (n-columns :initarg :n-columns)
   (n-rows :initarg :n-rows)
   (stream-width :initarg :stream-width)
   (stream-height :initarg :stream-height)
   (max-width :initarg :max-width)
   (max-height :initarg :max-height)
   (equalize-column-widths :initarg :equalize-column-widths)
   (initial-spacing :initarg :initial-spacing)
   (row-wise :initarg :row-wise))
  (:default-initargs
   :n-columns nil :n-rows nil :stream-width nil :stream-height nil
   :max-width nil :max-height nil :equalize-column-widths nil
   :initial-spacing nil :row-wise t))

(defmethod map-over-item-list-cells
    (function (item-list-record standard-item-list-output-record))
  (map-over-block-cells function item-list-record))

(define-formatting-macro (formatting-item-list standard-item-list-output-record)
    ((move-cursor :default t :passp nil)
     (x-spacing :transform (parse-space stream (or x-spacing #\Space) :horizontal))
     (y-spacing :transform (parse-space stream (or y-spacing
                                                   (stream-vertical-spacing stream))
                                        :vertical))
     (n-columns)
     (n-rows)
     (stream-width)
     (stream-height)
     (max-width)
     (max-height)
     (equalize-column-widths)
     (initial-spacing)
     (row-wise :default t))
    ((stream record)
     (format-output-record record stream)
     (format-insert-table record stream move-cursor)
     record))

;;; The blank space before the first column is part of the item list.
(defmethod tree-recompute-extent :after ((record standard-item-list-output-record))
  (unless (null-bounding-rectangle-p record)
    (with-bounding-rectangle* (x1 y1 x2 y2) record
      (setf (rectangle-edges* record)
            (values (- x1 (item-list-initial-spacing record)) y1 x2 y2)))))

(defun item-list-anchor (record)
  ;; The body of a new item list runs at zero, even outside the cells.
  (with-slots (anchor-x anchor-y) record
    (values (or anchor-x 0) (or anchor-y 0))))

(defmethod format-output-record ((item-list standard-item-list-output-record) stream)
  (multiple-value-bind (x y) (item-list-anchor item-list)
    (adjust-item-list-cells item-list stream)
    (finish-grid-layout item-list x y)))

;;; KLUDGE this function is later redefined to handle the argument
;;; PRESENTATION-TYPE.
;;; Helper function

(defun make-table-array (table-record)
  "Given a table record, creates an array of arrays of cells in row major
  order. Returns (array-of-cells number-of-rows number-of-columns)"
  (let* ((row-based (block
                        find-table-type
                      (map-over-table-elements
                       (lambda (thing)
                         (cond ((row-output-record-p thing)
                                (return-from find-table-type t))
                               ((column-output-record-p thing)
                                (return-from find-table-type nil))
                               (t
                                (error "Something is wrong."))))
                       table-record
                       :row-or-column)
                      ;; It's empty
                      (return-from make-table-array (values nil 0 0))))
         (rows (make-array (if row-based 1 0)
                           :adjustable t
                           :fill-pointer (if row-based
                                             0
                                             nil)
                           :initial-element nil))
         (number-of-columns 0))
    (if row-based
        (map-over-table-elements
         (lambda (row)
           (let ((row-array (make-array 4 :adjustable t :fill-pointer 0)))
             (map-over-row-cells (lambda (cell)
                                   (vector-push-extend cell row-array))
                                 row)
             (vector-push-extend row-array rows)
             (maxf number-of-columns (length row-array))))
         table-record
         :row)
        (let ((col-index 0))
          (map-over-table-elements
           (lambda (col)
             (let ((row-index 0))
               (map-over-column-cells
                (lambda (cell)
                  (when (>= row-index (length rows))
                    (adjust-array rows (1+ row-index) :initial-element nil))
                  (let ((row-array (aref rows row-index)))
                    (cond ((null row-array)
                           (setf row-array
                                 (make-array (1+ col-index)
                                             :adjustable t
                                             :initial-element nil))
                           (setf (aref rows row-index) row-array))
                          ((>= col-index (length row-array))
                           (adjust-array row-array (1+ col-index)
                                         :initial-element nil))
                          (t nil))
                    (setf (aref row-array col-index) cell))
                  (incf row-index))
                col))
             (incf col-index))
           table-record
           :column)
          (setq number-of-columns col-index)))
    (values rows (length rows) number-of-columns)))

;;; ROWS is a vector of vectors of cells, where NIL stands for a missing cell.
;;; Returns the widths of the columns and the heights of the rows. MOVED is for MOVE-CELL.
(defun layout-cell-grid (rows ncols x-spacing y-spacing moved &key (x0 0) (y0 0) equalize)
  (let* ((nrows    (length rows))
         (widths   (make-array ncols :initial-element 0))
         (heights  (make-array nrows :initial-element 0))
         (ascents  (make-array nrows :initial-element 0))
         (descents (make-array nrows :initial-element 0)))
    (loop for row across rows
          for i from 0 do
            (loop for cell across row
                  for j from 0
                  when cell do
                    (with-bounding-rectangle* (:width width :height height) cell
                      (maxf (aref widths j) width)
                      (maxf (aref heights i) height)
                      (when-let ((baseline (cell-baseline cell)))
                        (maxf (aref ascents i) baseline)
                        (maxf (aref descents i) (- height baseline))))))
    ;; Baseline aligned cells can force the row to be taller.
    (loop for i from 0 below nrows do
      (maxf (aref heights i) (+ (aref ascents i) (aref descents i))))
    (when equalize
      (fill widths (reduce #'max widths :initial-value 0)))
    (loop for row across rows
          for y = y0 then (+ y h y-spacing)
          for h across heights
          for ascent across ascents do
            (loop for cell across row
                  for x = x0 then (+ x w x-spacing)
                  for w across widths
                  when cell do
                    (adjust-cell* cell x y w h ascent moved)))
    (values widths heights)))

(defmethod adjust-table-cells ((table-record standard-table-output-record)
                               stream)
  (with-slots (x-spacing y-spacing equalize-column-widths widths heights rows
               grid-inset-x grid-inset-y)
      table-record
    ;; Tables by columns are laid out by rows as well.
    (multiple-value-bind (table-rows nrows ncols)
        (make-table-array table-record)
      (declare (ignore nrows))
      (let ((moved (make-hash-table :test #'eq)))
        (when table-rows
          (multiple-value-bind (x y) (table-anchor table-record stream)
            (setf rows table-rows
                  (values widths heights)
                  (layout-cell-grid table-rows ncols x-spacing y-spacing moved
                                    :x0 (- x grid-inset-x) :y0 (- y grid-inset-y)
                                    :equalize equalize-column-widths))))
        (finish-moving-cells table-record moved)))))

(defmethod adjust-multiple-columns ((table standard-table-output-record) stream
                                    &optional n-columns column-spacing)
  (with-slots (widths heights rows
               multiple-columns multiple-columns-x-spacing x-spacing y-spacing)
      table
    (let* ((multiple-columns (or n-columns multiple-columns t))
           (multiple-columns-x-spacing (if column-spacing
                                           (parse-space stream column-spacing :horizontal)
                                           multiple-columns-x-spacing))
           (mcolumn-width
             ;; total width of a column of the "meta" table.
             (+ (reduce #'+ widths)
                (* (1- (length widths)) x-spacing)
                multiple-columns-x-spacing))
           (n-columns
             (max 1
                  (if (eq multiple-columns t)
                      (floor (- (stream-text-margin stream)
                                (table-anchor table stream))
                             mcolumn-width)
                      multiple-columns)))
           (column-size (ceiling (length rows) n-columns))
           (moved (make-hash-table :test #'eq)))
      (loop with y = 0
            with dy = 0
            for row across rows
            for h across heights
            for i from 0
            do (multiple-value-bind (ci ri) (floor i column-size)
                 (when (zerop ri)
                   (setf dy (- y)))
                 (let ((dx (* ci mcolumn-width)))
                   (loop for cell across row do
                     (multiple-value-bind (x y) (output-record-position cell)
                       (move-cell cell (+ x dx) (+ y dy) moved))))
                 (incf y h)
                 (incf y y-spacing)))
      (finish-moving-cells table moved))))

;;; An item list is a grid with aligned rows and columns like a table, but its
;;; cells flow from left to right or from top to bottom.

(defun item-list-cells (record)
  (let ((cells (make-array 0 :adjustable t :fill-pointer t)))
    (map-over-item-list-cells (lambda (cell) (vector-push-extend cell cells)) record)
    cells))

(defun item-list-initial-spacing (record)
  (with-slots (initial-spacing x-spacing) record
    (if initial-spacing x-spacing 0)))

(defun item-list-extent (sizes slice-length spacing across-slices-p)
  "The extent of a grid that is filled in slices of SLICE-LENGTH cells, either
across the slices or along them."
  (let* ((count (length sizes))
         (slices (ceiling count slice-length))
         (maxima (make-array (if across-slices-p slices (min count slice-length))
                             :initial-element 0)))
    (loop for size across sizes
          for index from 0
          do (multiple-value-bind (slice position) (floor index slice-length)
               (maxf (aref maxima (if across-slices-p slice position)) size)))
    (+ (reduce #'+ maxima) (* spacing (1- (length maxima))))))

(defun item-list-dimensions (record cells stream)
  "The number of columns and the number of rows of an item list."
  (with-slots (x-spacing y-spacing n-columns n-rows stream-width stream-height
               max-width max-height row-wise equalize-column-widths)
      record
    (let ((count (length cells))
          (x0 (item-list-initial-spacing record))
          (widths (map 'vector #'bounding-rectangle-width cells))
          (heights (map 'vector #'bounding-rectangle-height cells)))
      (when equalize-column-widths
        (fill widths (reduce #'max widths)))
      (labels ((rows (columns)
                 (ceiling count columns))
               (width (columns)
                 (+ x0 (item-list-extent widths
                                         (if row-wise columns (rows columns))
                                         x-spacing (not row-wise))))
               (height (columns)
                 (item-list-extent heights
                                   (if row-wise columns (rows columns))
                                   y-spacing row-wise))
               (most-columns (max-width)
                 (let* ((step (+ (reduce #'min widths) x-spacing))
                        (limit (if (plusp step)
                                   (floor (+ max-width x-spacing) step)
                                   count)))
                   (loop for columns from (min count limit) above 1
                         when (<= (width columns) max-width)
                           return columns
                         finally (return 1))))
               (fewest-columns (max-height)
                 (loop for columns from 1 below count
                       when (<= (height columns) max-height)
                         return columns
                       finally (return count))))
        (if (and n-rows (not n-columns))
            (values (ceiling count n-rows) n-rows)
            (let ((columns
                    (cond (n-columns)
                          ((and max-width (or row-wise (not max-height)))
                           (most-columns max-width))
                          (max-height
                           (fewest-columns max-height))
                          (row-wise
                           (most-columns (or stream-width
                                             (- (stream-text-margin stream)
                                                (table-anchor record stream)))))
                          (stream-height
                           (fewest-columns stream-height))
                          (t 1))))
              (values columns (rows columns))))))))

(defun adjust-item-list-1 (record cells n-columns n-rows moved)
  (with-slots (x-spacing y-spacing row-wise equalize-column-widths) record
    (let ((rows (make-array n-rows)))
      (map-into rows (lambda () (make-array n-columns :initial-element nil)))
      (loop for cell across cells
            for index from 0
            do (multiple-value-bind (slice position)
                   (floor index (if row-wise n-columns n-rows))
                 (if row-wise
                     (setf (aref (aref rows slice) position) cell)
                     (setf (aref (aref rows position) slice) cell))))
      (multiple-value-bind (x y) (item-list-anchor record)
        (layout-cell-grid rows n-columns x-spacing y-spacing moved
                          :x0 (+ (- x (slot-value record 'grid-inset-x))
                                 (item-list-initial-spacing record))
                          :y0 (- y (slot-value record 'grid-inset-y))
                          :equalize equalize-column-widths)))))

(defmethod adjust-item-list-cells ((record standard-item-list-output-record) stream)
  (let ((cells (item-list-cells record))
        (moved (make-hash-table :test #'eq)))
    (unless (emptyp cells)
      (multiple-value-bind (n-columns n-rows)
          (item-list-dimensions record cells stream)
        (adjust-item-list-1 record cells n-columns n-rows moved)))
    (finish-moving-cells record moved)))

;;; The distance from the top of CELL to the baseline it is aligned on or NIL if
;;; it is aligned otherwise. Cells without text are aligned at the bottom.
;;;
;;; A nested table is an object on a line of text, so not every line has text.
(defun cell-baseline (cell)
  (labels ((line-with-string-p (record)
             (when (text-displayed-output-record-p record)
               (map-over-output-records
                (lambda (child)
                  (when (typep child 'draw-text-output-record)
                    (return-from line-with-string-p t)))
                record)
               nil))
           (visit (record)
             (if (line-with-string-p record)
                 (return-from cell-baseline
                   (- (+ (nth-value 1 (output-record-start-cursor-position record))
                         (output-record-offset-y record))
                      (bounding-rectangle-min-y cell)))
                 (map-over-output-records #'visit record))))
    (when (eq (cell-align-y cell) :baseline)
      (map-over-output-records #'visit cell))
    nil))

(defun move-cell (cell x y moved)
  "Move CELL without a word to the records around it, but put them into MOVED, a hash table.
Each move could take CELL off an edge of its row and that row off an edge of the table, which
then reads the extents of all rows. Whoever moves cells calls FINISH-MOVING-CELLS at the end."
  (multiple-value-bind (old-x old-y) (output-record-position cell)
    (unless (and (= x old-x) (= y old-y))
      (let ((parent (output-record-parent cell)))
        (unless (or (null-bounding-rectangle-p cell) (cell-at-p cell x y))
          (note-moved-inside parent))
        (loop for around = parent then (output-record-parent around)
              until (or (null around) (gethash around moved))
              do (setf (gethash around moved) t))
        (if (typep parent 'compound-output-record)
            (letf (((slot-value parent 'in-moving-p) t))
              (setf (output-record-position cell) (values x y)))
            (setf (output-record-position cell) (values x y)))))))

(defun finish-moving-cells (record moved)
  "Compute the extents of RECORD, a table or an item list, and of those records in it that are
in MOVED, and draw the borders in it and around it again."
  (let ((*tree-with-moves* (cons record moved)))
    (tree-recompute-extent record))
  (renew-borders-around record)
  record)

(defun cell-at-p (cell x y)
  "Whether CELL is at X, Y but for the last digits, which a layout may change each time."
  (multiple-value-bind (old-x old-y) (output-record-position cell)
    (and (< (abs (- x old-x)) 1/1000)
         (< (abs (- y old-y)) 1/1000))))

(defun adjust-cell* (cell x y w h ascent moved)
  (move-cell cell
             (case (cell-align-x cell)
               ((nil :left)   x)        ;###
               (:center (+ x (/ (- w (bounding-rectangle-width cell)) 2)))
               (:right  (- (+ x w) (bounding-rectangle-width cell))))
             (case (cell-align-y cell)
               ((nil :top) y)
               (:bottom (- (+ y h) (bounding-rectangle-height cell)))
               (:center (+ y (/ (- h (bounding-rectangle-height cell)) 2)))
               (:baseline
                (if-let ((baseline (cell-baseline cell)))
                  (+ y (- ascent baseline))
                  (- (+ y h) (bounding-rectangle-height cell)))))
             moved))
