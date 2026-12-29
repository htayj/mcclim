(cl:in-package #:clim-properties)

(define-planted-defect formatting.table-loses-the-width-of-the-indent
    (:suite :mcclim.properties.formatting :function climi::table-body-at-cursor)
  (lambda (stream body)
    (call-original stream
                   (lambda (s)
                     (climi::with-temporary-margins (s :right '(:relative 0))
                       (funcall body s))))))

(define-planted-defect formatting.table-grid-starts-at-zero
    (:suite :mcclim.properties.formatting
     :method (climi::adjust-table-cells (climi::standard-table-output-record t)))
  (lambda (table stream)
    (multiple-value-bind (x y) (stream-cursor-position stream)
      (unwind-protect
           (progn
             (setf (stream-cursor-position stream) (values 0 0))
             (call-original table stream))
        (setf (stream-cursor-position stream) (values x y))))))

(define-planted-defect formatting.table-drifts-on-readjustment
    (:suite :mcclim.properties.formatting
     :method (climi::adjust-table-cells (climi::standard-table-output-record t)))
  (lambda (table stream)
    (call-original table stream)
    (when (output-record-parent table)
      (climi::move-output-record table 1 0))))

(define-planted-defect formatting.widths-from-the-first-row
    (:suite :mcclim.properties.formatting
     :method (climi::adjust-table-cells (climi::standard-table-output-record t)))
  (lambda (table stream)
    (call-original table stream)
    (let ((rows (slot-value table 'climi::rows))
          (x-spacing (slot-value table 'climi::x-spacing)))
      (loop for row across rows
            do (loop for cell across row
                     for first across (aref rows 0)
                     for x = 0 then (+ x width x-spacing)
                     for width = (if first (bounding-rectangle-width first) 0)
                     when cell
                       do (setf (output-record-position cell)
                                (values x (bounding-rectangle-min-y cell))))))))

(define-planted-defect formatting.x-spacing-ignored
    (:suite :mcclim.properties.formatting
     :method (climi::adjust-table-cells (climi::standard-table-output-record t)))
  (lambda (table stream)
    (let ((x-spacing (slot-value table 'climi::x-spacing)))
      (setf (slot-value table 'climi::x-spacing) 0)
      (unwind-protect (call-original table stream)
        (setf (slot-value table 'climi::x-spacing) x-spacing)))))

(define-planted-defect formatting.generation-separation-halved
    (:suite :mcclim.properties.formatting
     :method (climi::layout-graph-nodes (climi::standard-graph-output-record t t t)))
  (lambda (graph stream arc-drawer arc-drawing-options)
    (let ((separation (slot-value graph 'climi::generation-separation)))
      (when (realp separation)
        (setf (slot-value graph 'climi::generation-separation) (/ separation 2)))
      (unwind-protect (call-original graph stream arc-drawer arc-drawing-options)
        (setf (slot-value graph 'climi::generation-separation) separation)))))

(define-planted-defect formatting.fills-one-word-too-many
    (:suite :mcclim.properties.formatting :function climi::stream-text-break)
  (lambda (stream cursor record start fresh-line-p)
    (let ((break (call-original stream cursor record start fresh-line-p))
          (length (climi::text-output-record-length record)))
      (block nil
        (when break
          (climi::map-over-text-items (lambda (item index)
                                        (when (eql item #\space)
                                          (return (1+ index))))
                                      record :start (min (1+ break) length) :end length))
        break))))

(define-planted-defect formatting.fills-one-word-too-few
    (:suite :mcclim.properties.formatting :function climi::stream-text-break)
  (lambda (stream cursor record start fresh-line-p)
    (let ((break (call-original stream cursor record start fresh-line-p))
          (earlier nil))
      (climi::map-over-text-items (lambda (item index)
                                    (when (and (eql item #\space) (< (1+ index) break))
                                      (setf earlier (1+ index))))
                                  record :start start :end break)
      (or earlier break))))

(define-planted-defect formatting.conjunction-dropped
    (:suite :mcclim.properties.formatting :function format-textual-list)
  (lambda (sequence printer &rest options)
    (apply #'call-original sequence printer
           (alexandria:remove-from-plist options :conjunction))))

(define-planted-defect formatting.item-list-jumps-to-zero
    (:suite :mcclim.properties.formatting
     :method (climi::format-output-record (climi::standard-item-list-output-record t)))
  (lambda (record stream)
    (prog1 (call-original record stream)
      (when (output-record-parent record)
        (setf (output-record-position record) (values 0 0))))))

(define-planted-defect formatting.item-list-slices-too-long
    (:suite :mcclim.properties.formatting :function climi::adjust-item-list-1)
  (lambda (record cells columns rows moved)
    (call-original record cells (1+ columns) rows moved)))

(define-planted-defect formatting.equal-column-widths-ignored
    (:suite :mcclim.properties.formatting :function climi::adjust-item-list-1)
  (lambda (record cells columns rows moved)
    (setf (slot-value record 'climi::equalize-column-widths) nil)
    (call-original record cells columns rows moved)))

(define-planted-defect formatting.border-padding-dropped
    (:suite :mcclim.properties.formatting
     :function climi::invoke-surrounding-output-with-border)
  (lambda (stream continuation &rest options)
    (apply #'call-original stream continuation :padding 0
           (alexandria:remove-from-plist options :padding))))

(define-planted-defect formatting.text-begins-a-baseline-of-its-own
    (:suite :mcclim.properties.formatting
     :method (climi::stream-open-text-output-record (standard-output-recording-stream t)))
  (lambda (stream text-style)
    (climi::empty-stream-cursor stream (stream-text-cursor stream))
    (call-original stream text-style)))

(define-planted-defect formatting.border-bounds-are-rounded
    (:suite :mcclim.properties.formatting
     :function climi::%prepare-bordered-output-record)
  (lambda (border)
    (call-original border)
    (with-bounding-rectangle* (left top right bottom) border
      (setf (climi::rectangle-edges* border)
            (values (floor left) (floor top) (ceiling right) (ceiling bottom))))
    border))

(define-planted-defect formatting.margins-that-do-not-fit-change-places
    (:suite :mcclim.properties.formatting :function climi::recompute-page-region)
  (lambda (stream)
    (let ((region (call-original stream)))
      (if (zerop (bounding-rectangle-height region))
          (with-bounding-rectangle* (x1 y1 x2 y2) region
            (setf (climi::stream-page-region stream)
                  (climi::make-bounding-rectangle x1 (1- y1) x2 y2)))
          region))))

(define-planted-defect formatting.recording-measures-in-the-default-style
    (:suite :mcclim.properties.formatting
     :method (climb:text-size (climi::standard-output-recording-stream t)))
  (lambda (stream string &rest arguments &key text-style &allow-other-keys)
    (if (and (stream-recording-p stream) (null text-style))
        (apply #'call-original stream string :text-style *default-text-style* arguments)
        (apply #'call-original stream string arguments))))

(define-planted-defect formatting.character-width-is-that-of-the-ink
    (:suite :mcclim.properties.formatting
     :method (climb:text-style-character-width (t mcclim-truetype:ttf-medium-mixin t)))
  (lambda (text-style medium character)
    (multiple-value-bind (left top right)
        (climb:text-bounding-rectangle* medium (string character) :text-style text-style)
      (declare (ignore top))
      (- right left))))

(define-planted-defect formatting.character-width-comes-from-the-medium
    (:suite :mcclim.properties.formatting :method (climb:text-style-character-width (t t t)))
  (lambda (text-style sheet character)
    (climi::with-metrics-medium (medium sheet)
      (climb:text-style-character-width text-style medium character))))

(define-planted-defect formatting.table-is-a-word-of-its-line
    (:suite :mcclim.properties.formatting :function climi::format-insert-table)
  (lambda (record stream move-cursor)
    (if move-cursor
        (climi::format-insert-record record stream t)
        (call-original record stream move-cursor))))

(define-planted-defect formatting.one-root-forgets-the-orientation
    (:suite :mcclim.properties.formatting :function format-graph-from-root)
  (lambda (root printer producer &rest options)
    (apply #'call-original root printer producer :orientation :horizontal options)))

(define-planted-defect formatting.one-root-ignores-key-and-test
    (:suite :mcclim.properties.formatting :function format-graph-from-root)
  (lambda (root printer producer &rest options)
    (apply #'call-original root printer producer
           (alexandria:remove-from-plist options :key :test))))

(define-planted-defect formatting.graph-keeps-its-objects
    (:suite :mcclim.properties.formatting :function climi::forget-node-objects)
  (lambda (graph) (declare (ignore graph))))

(define-planted-defect formatting.arc-drawer-gets-the-records
    (:suite :mcclim.properties.formatting :function climi::call-arc-drawer)
  (lambda (arc-drawer stream from-node to-node x1 y1 x2 y2 options)
    (let ((climi::*arc-from-node* from-node) (climi::*arc-to-node* to-node))
      (apply arc-drawer stream from-node to-node x1 y1 x2 y2 options))))

(define-planted-defect formatting.loops-are-found-by-object
    (:suite :mcclim.properties.formatting :function climi::arrow-arc-drawer)
  (lambda (stream from to &rest arguments)
    (let* ((climi::*arc-from-node* (or climi::*arc-from-node* t))
           (climi::*arc-to-node* (if (eq from to) climi::*arc-from-node* t)))
      (apply #'call-original stream from to arguments))))

(define-planted-defect formatting.unrecorded-output-loses-the-options-around-it
    (:suite :mcclim.properties.formatting :function climi::call-with-window-options)
  (lambda (function stream options)
    (declare (ignore stream options))
    (funcall function)))

(define-planted-defect formatting.cells-tell-the-table-when-they-move
    (:suite :mcclim.properties.formatting :function climi::move-cell)
  (lambda (cell x y moved)
    (declare (ignore moved))
    (setf (output-record-position cell) (values x y))))

(define-planted-defect formatting.table-keeps-its-first-extent
    (:suite :mcclim.properties.formatting
     :method (climi::tree-recompute-extent (climi::compound-output-record)))
  #'identity)

(define-planted-defect formatting.borders-stay-when-the-cells-move
    (:suite :mcclim.properties.formatting
     :method (climi::tree-recompute-extent-aux (climi::bordered-output-record)))
  (lambda (record)
    (climi::tree-recompute-extent-aux (climi::inner-record record))
    (multiple-value-bind (x1 y1 x2 y2) (climi::%tree-recompute-extent* record)
      (setf (climi::rectangle-edges* record) (values x1 y1 x2 y2)))))

(define-planted-defect formatting.borders-look-at-the-extent-only
    (:suite :mcclim.properties.formatting
     :method (climi::note-contents-moved (climi::bordered-output-record)))
  (lambda (record) (declare (ignore record))))

(define-planted-defect formatting.every-layout-draws-the-borders
    (:suite :mcclim.properties.formatting :function climi::move-cell)
  (lambda (cell x y moved)
    (climi::note-moved-inside (output-record-parent cell))
    (call-original cell x y moved)))

(define-planted-defect formatting.every-row-is-a-compound-record
    (:suite :mcclim.properties.formatting :function climi::move-cell)
  (lambda (cell x y moved)
    (let ((row (output-record-parent cell)))
      (loop for around = row then (output-record-parent around)
            while around do (setf (gethash around moved) t))
      (setf (slot-value row 'climi::in-moving-p) t)
      (unwind-protect (setf (output-record-position cell) (values x y))
        (setf (slot-value row 'climi::in-moving-p) nil)))))

(define-planted-defect formatting.table-ends-the-line-in-use
    (:suite :mcclim.properties.formatting :function climi::note-line-used)
  (lambda (stream) (declare (ignore stream))))

(define-planted-defect formatting.fill-width-is-an-edge
    (:suite :mcclim.properties.formatting
     :method (climi::invoke-with-filling-output (climi::filling-output-mixin t t)))
  (lambda (stream continuation fresh-line-fn &rest options &key fill-width &allow-other-keys)
    (apply #'call-original stream continuation fresh-line-fn
           :fill-width (- (climi::parse-space stream fill-width :horizontal)
                          (climi::stream-cursor-initial-position stream))
           options)))

(define-planted-defect formatting.borders-around-a-table-are-not-drawn-again
    (:suite :mcclim.properties.formatting :function climi::renew-borders-around)
  (lambda (record) (declare (ignore record))))

(define-planted-defect formatting.tables-move-back-in-silence
    (:suite :mcclim.properties.formatting :function climi::move-formatted-record)
  (lambda (record x y)
    (setf (output-record-position record) (values x y))))

(define-planted-defect formatting.earlier-text-stays-high
    (:suite :mcclim.properties.formatting :function climi::raise-texts)
  (lambda (stream texts baseline) (declare (ignore stream texts baseline))))

(define-planted-defect formatting.text-is-measured-again-to-place-it
    (:suite :mcclim.properties.formatting :function climi::stream-cursor-motion-by-metrics)
  (lambda (sheet cursor record &rest metrics)
    (climi::text-metrics sheet record)
    (apply #'call-original sheet cursor record metrics)))

(define-planted-defect formatting.new-margins-compute-the-page-twice
    (:suite :mcclim.properties.formatting
     :method ((setf climi::layout-text-margins) (t climi::standard-page-layout)))
  (lambda (margins layout)
    (call-original margins layout)
    (climi::recompute-page-region (climi::layout-sheet layout))))

(define-planted-defect formatting.table-ends-above-an-exact-line
    (:suite :mcclim.properties.formatting :function climi::move-cursor-to-last-line)
  (lambda (record stream)
    (call-original record stream)
    (multiple-value-bind (x y) (stream-cursor-position stream)
      (setf (stream-cursor-position stream)
            (values x (- (+ y (formatting-recorded-height stream))
                         (climi::line-of-text-height stream)))))))

(define-planted-defect formatting.table-ends-above-a-line-of-the-stream
    (:suite :mcclim.properties.formatting :function climi::last-line-height)
  (constantly 0))

(define-planted-defect formatting.image-counts-as-text
    (:suite :mcclim.properties.formatting :function climi::last-line-height)
  (lambda (record) (max (call-original record) (bounding-rectangle-height record))))

(define-planted-defect formatting.a-line-ends-after-a-whole-step
    (:suite :mcclim.properties.formatting :function climi::search-line-end)
  (lambda (start end step advance limit)
    (let ((result (call-original start end step advance limit)))
      (if (< (+ start step) end)
          (max start (min result (+ start step)))
          result))))

(define-planted-defect formatting.the-end-of-a-line-is-looked-for-in-all-text
    (:suite :mcclim.properties.formatting :function climi::search-line-end)
  (lambda (start end step advance limit)
    (declare (ignore step))
    (climi::bisect start end (lambda (index) (<= (funcall advance index) limit)))))

(define-planted-defect formatting.all-text-is-measured-for-each-line
    (:suite :mcclim.properties.formatting :function climi::text-exceeds-line-p)
  (lambda (stream cursor record start)
    (nth-value 8 (climi::stream-cursor-motion stream cursor record :start start :end nil))))

(define-planted-defect formatting.a-piece-moves-back
    (:suite :mcclim.properties.formatting :method (climi::text-metrics (t output-record)))
  (lambda (sheet record &rest options)
    (declare (ignore sheet options))
    (with-bounding-rectangle* (:x2 x2 :y2 y2 :width width :height height) record
      (values width height x2 y2 x2 y2))))

(define-planted-defect formatting.cells-keep-an-old-height
    (:suite :mcclim.properties.formatting :function climi::note-contents-changed)
  (constantly nil))

(define-planted-defect formatting.gutters-ignore-the-least-size
    (:suite :mcclim.properties.formatting :function climi::cell-min-width)
  (constantly 0))

(define-planted-defect formatting.only-cells-hear-of-a-change
    (:suite :mcclim.properties.formatting :function climi::note-contents-changed)
  (lambda (record)
    (when (cell-output-record-p record)
      (call-original record))))

(define-planted-defect formatting.a-tab-is-as-wide-everywhere
    (:suite :mcclim.properties.formatting :function climi::tab-advance-at)
  (lambda (stream record distance)
    (declare (ignore distance))
    (call-original stream record 0)))

(define-planted-defect formatting.tabs-count-from-the-pane
    (:suite :mcclim.properties.formatting :function climi::stream-text-offset)
  (lambda (stream cursor)
    (declare (ignore stream))
    (values (cursor-position cursor))))

(define-planted-defect formatting.a-tab-is-eight-spaces
    (:suite :mcclim.properties.formatting :function climi::make-tab-output-record)
  (lambda (stream text-style ink)
    (climi::make-draw-text-output-record
     stream (make-array 8 :element-type 'character :adjustable t :fill-pointer t
                          :initial-element #\Space)
     0 0 text-style ink)))

(define-planted-defect formatting.lines-end-after-spaces-only
    (:suite :mcclim.properties.formatting :function climi::stream-text-break)
  (lambda (stream &rest arguments)
    (climi::letf (((climi::line-break-strategy stream) '(#\Space)))
      (apply #'call-original stream arguments))))

(define-planted-defect formatting.a-tab-is-a-letter
    (:suite :mcclim.properties.formatting
     :method (stream-character-width (climi::standard-extended-output-stream t)))
  (lambda (stream character &rest text-style)
    (apply #'call-original stream (if (eql character #\Tab) #\M character) text-style)))

(define-planted-defect formatting.filled-lines-end-after-tabs
    (:suite :mcclim.properties.formatting :function climi::call-with-filled-output)
  (lambda (stream continuation &rest options)
    (apply #'call-original stream continuation
           (append options '(:break-characters (#\Space #\Tab))))))

(define-planted-defect formatting.a-bordered-part-comes-late
    (:suite :mcclim.properties.formatting :function climi::add-table-part)
  (lambda (stream record)
    (stream-add-output-record stream record)))
