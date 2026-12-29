(cl:in-package #:clim-properties)

(define-planted-defect records.leaf-counts-itself
    (:suite :mcclim.properties.records :method (output-record-count (displayed-output-record)))
  (constantly 1))

(define-planted-defect records.rebuild-loses-clip
    (:suite :mcclim.properties.records
     :method (climi::tree-recompute-extent-aux :after (climi::clipping-output-record)))
  (constantly nil))

(define-planted-defect records.clear-keeps-ids
    (:suite :mcclim.properties.records
     :method (clear-output-record :after (standard-updating-output-record)))
  (constantly nil))

(define-planted-defect records.character-changed
    (:suite :mcclim.properties.records
     :method (stream-add-character-output (standard-output-recording-stream t t t t t)))
  (lambda (stream character style width height baseline)
    (declare (ignore character))
    (call-original stream #\? style width height baseline)))

(define-planted-defect records.final-corner-is-initial
    (:suite :mcclim.properties.records :function stream-cursor-final-position)
  #'climi::stream-cursor-initial-position)

(define-planted-defect records.wrapped-replay-loses-offset
    (:suite :mcclim.properties.records
     :method (replay-output-record (climi::compound-output-record encapsulating-stream)))
  (lambda (record stream &optional region dx dy)
    (declare (ignore dx dy))
    (call-original record stream region 0 0)))

(define-planted-defect records.recorded-pixmap-loses-alpha
    (:suite :mcclim.properties.records :method (pixmap-depth (climi::recorded-pixmap)))
  (constantly 24))

(define-planted-defect records.extent-never-shrinks
    (:suite :mcclim.properties.records
     :method (recompute-extent-for-changed-child (climi::compound-output-record t t t t t)))
  (lambda (record child x1 y1 x2 y2)
    (let ((old (records-edges record)))
      (call-original record child x1 y1 x2 y2)
      (let ((new (records-edges record)))
        (setf (climi::rectangle-edges* record)
              (values (min (first old) (first new)) (min (second old) (second new))
                      (max (third old) (third new)) (max (fourth old) (fourth new)))))
      record)))

(define-planted-defect records.emptied-child-on-the-edge-is-ignored
    (:suite :mcclim.properties.records
     :method (recompute-extent-for-changed-child (climi::compound-output-record t t t t t)))
  (lambda (record child x1 y1 x2 y2)
    (destructuring-bind (ox1 oy1 ox2 oy2) (records-edges record)
      (unless (and (output-record-parent child)
                   (records-empty-edges-p (records-edges child))
                   (<= ox1 x1 x2 ox2) (<= oy1 y1 y2 oy2))
        (call-original record child x1 y1 x2 y2)))
    record))

(define-planted-defect records.deleted-child-on-the-edge-is-ignored
    (:suite :mcclim.properties.records
     :method (recompute-extent-for-changed-child (climi::compound-output-record t t t t t)))
  (lambda (record child x1 y1 x2 y2)
    (destructuring-bind (ox1 oy1 ox2 oy2) (records-edges record)
      (unless (and (null (output-record-parent child))
                   (<= ox1 x1 x2 ox2) (<= oy1 y1 y2 oy2))
        (call-original record child x1 y1 x2 y2)))
    record))

(define-planted-defect records.tree-extent-counts-empty-records
    (:suite :mcclim.properties.records
     :method (climi::%tree-recompute-extent* (standard-tree-output-record)))
  (lambda (record)
    (let ((edges (mapcar #'records-edges (records-inserted-children record))))
      (if edges
          (values (reduce #'min edges :key #'first) (reduce #'min edges :key #'second)
                  (reduce #'max edges :key #'third) (reduce #'max edges :key #'fourth))
          (values 0 0 0 0)))))

(define-planted-defect records.entries-count-instead-of-records
    (:suite :mcclim.properties.records
     :method (climi::%tree-recompute-extent* (standard-tree-output-record)))
  (lambda (record)
    (let ((entries (loop for child in (records-inserted-children record)
                         for entry = (climi::%entry-in-children-cache record child)
                         unless (climi::null-bounding-rectangle-p child)
                           collect (climi::%output-record-entry-to-spatial-tree-rectangle entry))))
      (flet ((edge (choose corner axis)
               (reduce choose entries :key (lambda (entry) (funcall axis (funcall corner entry))))))
        (if entries
            (values (edge #'min #'rectangles:lows #'first) (edge #'min #'rectangles:lows #'second)
                    (edge #'max #'rectangles:highs #'first) (edge #'max #'rectangles:highs #'second))
            (values 0 0 0 0))))))

(define-planted-defect records.recompute-keeps-old-entries
    (:suite :mcclim.properties.records
     :method (climi::note-child-edges-set (standard-tree-output-record t)))
  (lambda (record child)
    (declare (ignore record child))))

(define-planted-defect records.tree-delete-keeps-count
    (:suite :mcclim.properties.records
     :method (delete-output-record (t standard-tree-output-record)))
  (lambda (child record &optional (errorp t))
    (call-original child record errorp)
    (incf (slot-value record 'climi::child-count))))

(define-planted-defect records.move-leaves-children
    (:suite :mcclim.properties.records
     :method ((setf clim::.output-record-position-star.) :before (t t climi::compound-output-record)))
  (lambda (x y record)
    (declare (ignore x y record))))

(define-planted-defect records.replay-leaves-gadget-behind
    (:suite :mcclim.properties.records
     :method (replay-output-record (gadget-output-record t)))
  (lambda (record stream &optional region x-offset y-offset)
    (declare (ignore record stream region x-offset y-offset))))

(define-planted-defect records.replay-skips-last-child
    (:suite :mcclim.properties.records
     :method (replay-output-record (climi::compound-output-record t)))
  (lambda (record stream &optional region (x-offset 0) (y-offset 0))
    (let ((children '()))
      (map-over-output-records-overlapping-region
       (lambda (child) (push child children))
       record (or region +everywhere+) x-offset y-offset)
      (dolist (child (reverse (rest children)))
        (replay-output-record child stream region x-offset y-offset)))))

(defun records-strictly-inside-p (record x y)
  (destructuring-bind (x1 y1 x2 y2) (records-edges record)
    (and (< x1 x x2) (< y1 y y2))))

(define-planted-defect records.sequence-position-query-strict
    (:suite :mcclim.properties.records
     :method (map-over-output-records-containing-position
              (t standard-sequence-output-record t t)))
  (lambda (function record x y &optional (x-offset 0) (y-offset 0) &rest arguments)
    (call-original (lambda (child)
                     (when (records-strictly-inside-p child (+ x x-offset) (+ y y-offset))
                       (apply function child arguments)))
                   record x y x-offset y-offset)))

(define-planted-defect records.tree-position-query-strict
    (:suite :mcclim.properties.records
     :method (map-over-output-records-containing-position
              (t standard-tree-output-record t t)))
  (lambda (function record x y &optional (x-offset 0) (y-offset 0) &rest arguments)
    (call-original (lambda (child)
                     (when (records-strictly-inside-p child (+ x x-offset) (+ y y-offset))
                       (apply function child arguments)))
                   record x y x-offset y-offset)))

(define-planted-defect records.erase-keeps-record
    (:suite :mcclim.properties.records
     :method (erase-output-record (t climi::standard-output-recording-stream)))
  (constantly nil))

(define-planted-defect records.diverted-output-moves-cursor
    (:suite :mcclim.properties.records :function climi::invoke-with-pristine-viewport)
  (lambda (stream continuation)
    (multiple-value-prog1 (call-original stream continuation)
      (stream-increment-cursor-position stream 1 0))))

(define-planted-defect records.diverted-output-leaves-its-visibility
    (:suite :mcclim.properties.records :function climi::invoke-with-pristine-viewport)
  (lambda (stream continuation)
    (let* ((cursor (stream-text-cursor stream))
           (visibility (cursor-visibility cursor)))
      (multiple-value-prog1
          (call-original stream (lambda (stream)
                                  (multiple-value-prog1 (funcall continuation stream)
                                    (setf visibility (cursor-visibility cursor)))))
        (setf (cursor-visibility cursor) visibility)))))

(define-planted-defect records.equal-margins-always-keep-the-page
    (:suite :mcclim.properties.records :function climi::page-kept-p)
  (constantly t))

(define-planted-defect records.a-page-without-end-keeps-its-width
    (:suite :mcclim.properties.records :function climi::page-kept-p)
  (lambda (layout)
    (loop for (nil (nil space)) on (climi::layout-text-margins layout) by #'cddr
          always (numberp space))))

(define-planted-defect records.text-record-drops-last-character
    (:suite :mcclim.properties.records
     :method (text-displayed-output-record-string
              (climi::standard-text-displayed-output-record)))
  (lambda (record)
    (let ((string (call-original record)))
      (subseq string 0 (max 0 (1- (length string)))))))

(define-planted-defect records.members-of-a-union-do-not-move
    (:suite :mcclim.properties.records
     :method ((setf clim::.output-record-position-star.)
              :around (t t climi::draw-areas-output-record)))
  (lambda (x y record)
    (let ((areas (slot-value record 'climi::areas)))
      (multiple-value-prog1 (call-original x y record)
        (setf (slot-value record 'climi::areas) areas)))))

(define-planted-defect records.ink-stays-behind
    (:suite :mcclim.properties.records
     :method ((setf clim::.output-record-position-star.)
              :before (t t climi::gs-ink-mixin)))
  (lambda (x y record)
    (declare (ignore x y record))))

(define-planted-defect records.tree-forgets-a-changed-child
    (:suite :mcclim.properties.records
     :method (recompute-extent-for-changed-child
              :before (standard-tree-output-record t t t t t)))
  (lambda (record child x1 y1 x2 y2)
    (declare (ignore record child x1 y1 x2 y2))))

(define-planted-defect records.moved-tree-keeps-its-nodes
    (:suite :mcclim.properties.records :function climi::refresh-moved-entries)
  (lambda (record)
    (dolist (child (records-inserted-children record))
      (setf (climi::tree-output-record-entry-cached-rectangle
             (climi::%entry-in-children-cache record child))
            nil))))

(defvar *records-kept-media* (make-hash-table :weakness :key :synchronized t))

(define-planted-defect records.one-medium-for-all-records
    (:suite :mcclim.properties.records :method (climi::make-context-medium (t)))
  (lambda (stream)
    (alexandria:ensure-gethash stream *records-kept-media* (call-original stream))))

(define-planted-defect records.medium-forgets-the-state-around-it
    (:suite :mcclim.properties.records
     :method (climi::invoke-with-output-recording-options
              (climi::standard-output-recording-stream t t t)))
  (lambda (stream continuation save draw)
    (call-original stream
                   (lambda (stream)
                     (when save
                       (setf (medium-line-style (sheet-medium stream)) (make-line-style)))
                     (funcall continuation stream))
                   save draw)))
