(cl:in-package #:clim-properties)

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
  (lambda (record stream &optional (errorp t))
    (declare (ignore record stream errorp))))

(define-planted-defect records.diverted-output-moves-cursor
    (:suite :mcclim.properties.records :function climi::invoke-with-pristine-viewport)
  (lambda (stream continuation)
    (multiple-value-prog1 (call-original stream continuation)
      (stream-increment-cursor-position stream 1 0))))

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
