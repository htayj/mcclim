(cl:in-package #:clim-properties)

(define-planted-defect redisplay.table-follows-the-cursor
    (:suite :mcclim.properties.redisplay :function climi::table-anchor)
  (lambda (table stream)
    (if (output-record-parent table)
        (stream-cursor-position stream)
        (call-original table stream))))

(define-planted-defect redisplay.table-starts-at-zero
    (:suite :mcclim.properties.redisplay :function climi::format-insert-table)
  (lambda (record stream move-cursor)
    (when (table-output-record-p record)
      (setf (output-record-position record) (values 0 0)))
    (call-original record stream move-cursor)))

(define-planted-defect redisplay.cache-always-valid
    (:suite :mcclim.properties.redisplay
     :method (climi::output-record-cache-test (standard-updating-output-record)))
  (lambda (record)
    (declare (ignore record))
    (constantly t)))

(define-planted-defect redisplay.cache-never-valid
    (:suite :mcclim.properties.redisplay
     :method (climi::output-record-cache-test (standard-updating-output-record)))
  (lambda (record)
    (declare (ignore record))
    (constantly nil)))

;;; Both the difference set and the dirty region of the stream cover the old
;;; positions, so the defect sits where the two meet.
(define-planted-defect redisplay.old-position-not-erased
    (:suite :mcclim.properties.redisplay
     :method (dispatch-repaint (immediate-repainting-mixin t)))
  (lambda (sheet region)
    (call-original sheet
                   (if (typep sheet 'redisplay-stream)
                       (region-intersection
                        region (bounding-rectangle (stream-output-history sheet)))
                       region))))

(define-planted-defect redisplay.cached-record-not-moved
    (:suite :mcclim.properties.redisplay :function climi::move-output-record)
  (lambda (record dx dy)
    (declare (ignore record dx dy))
    nil))

(define-planted-defect redisplay.kept-contents-creep
    (:suite :mcclim.properties.redisplay
     :function climi::compute-new-output-records/update-parent)
  (lambda (record stream &optional (dx 0) (dy 0))
    (call-original record stream dx dy)
    (alexandria:when-let ((contents (climi::sub-record record)))
      (climi::move-output-record contents 0 1/5000))))

(define-planted-defect redisplay.kept-record-moves-from-its-origin
    (:suite :mcclim.properties.redisplay :function climi::move-output-record)
  (lambda (record dx dy)
    (if (typep record 'updating-output-record)
        (multiple-value-bind (sx sy) (output-record-start-cursor-position record)
          (multiple-value-bind (ox oy) (climi::output-record-origin record)
            (call-original record (- (+ sx dx) ox) (- (+ sy dy) oy))))
        (call-original record dx dy))))

(define-planted-defect redisplay.fixed-position-ignored
    (:suite :mcclim.properties.redisplay
     :method (output-record-fixed-position (standard-updating-output-record)))
  (lambda (record)
    (declare (ignore record))
    nil))

(define-planted-defect redisplay.interrupted-bodies-count-as-displayed
    (:suite :mcclim.properties.redisplay
     :method (climi::output-record-complete-p (standard-updating-output-record)))
  (lambda (record)
    (declare (ignore record))
    t))

(define-planted-defect redisplay.stream-text-is-transformed
    (:suite :mcclim.properties.redisplay :function climi::make-draw-text-output-record)
  (lambda (stream &rest arguments)
    (let ((record (apply #'call-original stream arguments)))
      (setf (climi::graphics-state-transformation record) (medium-transformation stream))
      record)))

(define-planted-defect redisplay.each-kept-row-computes-the-old-extent
    (:suite :mcclim.properties.redisplay :function climi::discarded-output-record-p)
  (constantly nil))

(define-planted-defect redisplay.live-extents-are-not-computed
    (:suite :mcclim.properties.redisplay
     :method (recompute-extent-for-changed-child (climi::compound-output-record t t t t t)))
  (lambda (record &rest arguments)
    (declare (ignore arguments))
    record))

(define-planted-defect redisplay.region-is-painted-twice
    (:suite :mcclim.properties.redisplay :function climi::paint-redisplayed-region)
  (lambda (stream region)
    (dispatch-repaint stream region)
    (call-original stream region)))

(define-planted-defect redisplay.direct-call-waits-for-the-flush
    (:suite :mcclim.properties.redisplay :function climi::paint-redisplayed-region)
  (lambda (stream region)
    (climi::stream-add-dirty-region stream region)))

;;; What a redisplay paints

(define-planted-defect redisplay.old-place-is-not-painted
    (:suite :mcclim.properties.redisplay :function climi::changed-places)
  (lambda (old-places places)
    (loop for record being each hash-key of places using (hash-value new)
          unless (equal (rest new) (rest (gethash record old-places)))
            collect (rest new))))

(define-planted-defect redisplay.drawing-order-is-not-compared
    (:suite :mcclim.properties.redisplay :function climi::drawing-order-kept-p)
  (constantly t))

(define-planted-defect redisplay.own-replay-methods-are-trusted
    (:suite :mcclim.properties.redisplay :function climi::replay-kind)
  (lambda (record stream)
    (declare (ignore stream))
    (if (typep record 'climi::compound-output-record) :container :drawing)))

(define-planted-defect redisplay.moved-highlight-is-not-noticed
    (:suite :mcclim.properties.redisplay :function climi::left-outlines)
  (constantly '()))

(define-planted-defect redisplay.outline-stays-behind
    (:suite :mcclim.properties.redisplay :function climi::left-outlines)
  (lambda (old-highlighted highlighted)
    (loop for (record outline place) in old-highlighted
          unless (climi::same-place-p place (third (assoc record highlighted)))
            collect outline)))

(define-planted-defect redisplay.old-contents-go-into-the-new-parent
    (:suite :mcclim.properties.redisplay :function climi::leave-old-parent)
  (constantly nil))

(define-planted-defect redisplay.change-inside-a-kept-body-is-not-noticed
    (:suite :mcclim.properties.redisplay :function climi::open-bodies-around)
  (constantly nil))

(define-planted-defect redisplay.kept-bodies-are-taken-for-known
    (:suite :mcclim.properties.redisplay :function climi::body-known-p)
  (constantly t))

(define-planted-defect redisplay.kept-bodies-are-looked-at-each-time
    (:suite :mcclim.properties.redisplay :function climi::body-known-p)
  (lambda (record stream kinds)
    (climi::rem-property record :contents)
    (call-original record stream kinds)))

(define-planted-defect redisplay.outline-inside-a-kept-body-is-left-out
    (:suite :mcclim.properties.redisplay :function climi::outlines-inside)
  (constantly nil))

(define-planted-defect redisplay.other-dirt-is-dropped
    (:suite :mcclim.properties.redisplay :function climi::paint-redisplayed-region)
  (lambda (stream region)
    (climi::stream-pop-dirty-region stream)
    (call-original stream region)))

(define-planted-defect redisplay.painted-over-the-old-picture
    (:suite :mcclim.properties.redisplay :function climi::paint-redisplayed-region)
  (lambda (stream region)
    (call-original stream region)
    (climi::stream-force-output stream)
    (with-output-recording-options (stream :record nil :draw t)
      (stream-replay stream region))))

(define-planted-defect redisplay.gutters-count-as-drawn
    (:suite :mcclim.properties.redisplay :function climi::invisible-record-p)
  (constantly nil))

(define-planted-defect redisplay.whole-record-is-dirty
    (:suite :mcclim.properties.redisplay :function climi::compared-by-redisplay-p)
  (constantly nil))

(define-planted-defect redisplay.pieces-become-one-rectangle
    (:suite :mcclim.properties.redisplay :function climi::region-of-whole-pixels)
  (lambda (stream region)
    (let ((grown (call-original stream region)))
      (if (typep grown '(or climi::everywhere-region climi::nowhere-region))
          grown
          (bounding-rectangle grown)))))

;;; When a body runs

(define-planted-defect redisplay.missing-cache-value-is-compared
    (:suite :mcclim.properties.redisplay :function climi::update-output-record)
  (lambda (record stream cache-value all-new)
    (call-original record stream
                   (if (eq cache-value 'climi::no-cache-value) :missing cache-value)
                   all-new)))

(define-planted-defect redisplay.all-new-reaches-the-bodies-inside
    (:suite :mcclim.properties.redisplay :function climi::update-output-record)
  (lambda (record stream cache-value all-new)
    (when all-new (climi::clear-map record))
    (call-original record stream cache-value all-new)))

(define-planted-defect redisplay.old-record-takes-its-successor-along
    (:suite :mcclim.properties.redisplay :function climi::delete-record-from-map)
  (lambda (map record)
    (climi::delete-from-map map (output-record-unique-id record)
                            (climi::output-record-id-test record))))

(define-planted-defect redisplay.ordinary-record-is-left-out
    (:suite :mcclim.properties.redisplay
     :method (redisplay-output-record (output-record climi::updating-output-stream-mixin)))
  (constantly nil))

;;; What the caches hold

(define-planted-defect redisplay.decached-record-stays
    (:suite :mcclim.properties.redisplay
     :method (decache-child-output-record
              (climi::updating-output-map-mixin updating-output-record t)))
  (constantly nil))

(define-planted-defect redisplay.removed-record-comes-back
    (:suite :mcclim.properties.redisplay :function climi::removed-from-history-p)
  (constantly nil))

(define-planted-defect redisplay.cleared-history-keeps-its-cache
    (:suite :mcclim.properties.redisplay
     :method (clear-output-record :after (stream-output-history-mixin)))
  (constantly nil))

(define-planted-defect redisplay.cursor-stays-before-a-kept-body
    (:suite :mcclim.properties.redisplay :function climi::restore-end-cursor)
  (lambda (record stream &optional shift)
    (declare (ignore shift))
    (setf (stream-cursor-position stream) (output-record-start-cursor-position record))))

(define-planted-defect redisplay.text-begins-a-baseline-of-its-own
    (:suite :mcclim.properties.redisplay
     :method (climi::stream-open-text-output-record (standard-output-recording-stream t)))
  (lambda (stream text-style)
    (climi::empty-stream-cursor stream (stream-text-cursor stream))
    (call-original stream text-style)))

(define-planted-defect redisplay.kept-body-ignores-its-baseline
    (:suite :mcclim.properties.redisplay :function climi::first-line-shift)
  (constantly 0))

(define-planted-defect redisplay.text-stays-for-a-higher-part
    (:suite :mcclim.properties.redisplay :function climi::raise-line-texts)
  (lambda (stream cursor)
    (declare (ignore stream cursor))
    nil))

(define-planted-defect redisplay.text-stays-low-after-a-high-part
    (:suite :mcclim.properties.redisplay :function climi::settle-line)
  (lambda (stream cursor)
    (climi::raise-line-texts stream cursor)
    (setf (climi::cursor-line-texts cursor) '())))

(define-planted-defect redisplay.text-moves-twice
    (:suite :mcclim.properties.redisplay :function climi::move-last-line)
  (lambda (stream record baseline)
    (let* ((cursor (climi::record-text-cursor record))
           (old-baseline (climi::cursor-offset-y cursor)))
      (call-original stream record baseline)
      (setf (climi::cursor-offset-y cursor) old-baseline))))

(define-planted-defect redisplay.every-kept-body-stands-on-the-baseline
    (:suite :mcclim.properties.redisplay :function climi::first-line-metrics)
  (lambda (record stream)
    (multiple-value-bind (ascent descent) (call-original record stream)
      (values (or ascent 0) (or descent 0)))))

(define-planted-defect redisplay.kept-body-has-the-height-of-the-style-around-it
    (:suite :mcclim.properties.redisplay :function climi::first-line-metrics)
  (lambda (record stream)
    (multiple-value-bind (ascent descent) (call-original record stream)
      (when ascent
        (let ((text-style (medium-merged-text-style stream)))
          (values (max ascent (text-style-ascent text-style stream))
                  (max descent (text-style-descent text-style stream))))))))

(define-planted-defect redisplay.kept-body-forgets-that-it-has-set-the-cursor
    (:suite :mcclim.properties.redisplay :function climi::first-line-text)
  (lambda (record placed-p)
    (declare (ignore placed-p))
    (call-original record nil)))

(define-planted-defect redisplay.line-of-a-body-is-taken-on-trust
    (:suite :mcclim.properties.redisplay :function climi::only-line-known-p)
  (constantly t))

(define-planted-defect redisplay.unrecorded-output-loses-the-options-around-it
    (:suite :mcclim.properties.redisplay :function climi::call-with-window-options)
  (lambda (function stream options)
    (declare (ignore stream options))
    (funcall function)))

(define-planted-defect redisplay.unrecorded-bodies-always-set-the-options
    (:suite :mcclim.properties.redisplay :function climi::plain-window-options-p)
  (constantly nil))

(define-planted-defect redisplay.unrecorded-body-leaves-what-it-sets
    (:suite :mcclim.properties.redisplay :function climi::call-with-plain-window)
  (lambda (function stream medium)
    (declare (ignore stream medium))
    (funcall function)))

(define-planted-defect redisplay.unrecorded-body-is-not-marked
    (:suite :mcclim.properties.redisplay :function climi::call-with-plain-window)
  (lambda (function stream medium)
    (unwind-protect (funcall function)
      (unless (climi::plain-window-options-p medium stream)
        (climi::take-window-options medium stream)))))

(define-planted-defect redisplay.unrecorded-text-is-drawn-without-the-options
    (:suite :mcclim.properties.redisplay :function climi::call-and-close-text)
  (lambda (stream continuation)
    (funcall continuation stream)))

(define-planted-defect redisplay.repaint-keeps-the-options-around-it
    (:suite :mcclim.properties.redisplay
     :method (climi::invoke-with-repaint-state (t standard-output-recording-stream)))
  (lambda (function stream)
    (declare (ignore stream))
    (funcall function)))

(define-planted-defect redisplay.body-left-by-a-throw-forgets-the-lines-before-it
    (:suite :mcclim.properties.redisplay
     :function climi::compute-new-output-records/invoke-displayer)
  (lambda (record stream)
    (let ((ended-p nil))
      (unwind-protect (multiple-value-prog1 (call-original record stream)
                        (setf ended-p t))
        (unless ended-p
          (setf (climi::cursor-first-baseline (stream-text-cursor stream)) nil))))))

(define-planted-defect redisplay.every-text-looks-at-the-whole-line
    (:suite :mcclim.properties.redisplay :function climi::raise-line-texts)
  (lambda (stream cursor)
    (climi::raise-texts stream (rest (climi::cursor-line-texts cursor))
                        (climi::cursor-offset-y cursor))))

(define-planted-defect redisplay.highlight-stays-behind
    (:suite :mcclim.properties.redisplay :function climi::carry-highlight)
  (lambda (record dx dy)
    (declare (ignore record dx dy))
    nil))

(define-planted-defect redisplay.highlight-outlives-its-presentation
    (:suite :mcclim.properties.redisplay :function climi::drop-highlight-record)
  (lambda (record)
    (declare (ignore record))
    nil))

(define-planted-defect redisplay.highlight-moves-twice
    (:suite :mcclim.properties.redisplay :function climi::carry-highlight)
  (lambda (record dx dy)
    (let ((parent (alexandria:when-let ((drawing (climi::get-property record :highlight-record)))
                    (output-record-parent drawing))))
      (if (null parent)
          (call-original record dx dy)
          (climi::letf (((slot-value parent 'climi::in-moving-p) nil))
            (call-original record dx dy))))))

(define-planted-defect redisplay.moved-highlight-is-not-painted
    (:suite :mcclim.properties.redisplay :function climi::repaint-highlight)
  (lambda (stream region)
    (declare (ignore stream region))
    nil))

;;; What a layout computes

(define-planted-defect redisplay.layout-forgets-a-moved-cell
    (:suite :mcclim.properties.redisplay :function climi::move-cell)
  (lambda (cell x y moved)
    (declare (ignore moved))
    (call-original cell x y (make-hash-table :test #'eq))))

(define-planted-defect redisplay.layout-computes-the-row-only
    (:suite :mcclim.properties.redisplay :function climi::move-cell)
  (lambda (cell x y moved)
    (let ((around (make-hash-table :test #'eq)))
      (call-original cell x y around)
      (unless (zerop (hash-table-count around))
        (setf (gethash (output-record-parent cell) moved) t)))))

(define-planted-defect redisplay.layout-leaves-a-cell-that-is-near
    (:suite :mcclim.properties.redisplay :function climi::move-cell)
  (lambda (cell x y moved)
    (multiple-value-bind (old-x old-y) (output-record-position cell)
      (unless (and (< (abs (- x old-x)) 3) (< (abs (- y old-y)) 3))
        (call-original cell x y moved)))))

(define-planted-defect redisplay.empty-output-is-painted
    (:suite :mcclim.properties.redisplay :function climi::draws-nothing-p)
  (constantly nil))

(define-planted-defect redisplay.points-are-not-painted
    (:suite :mcclim.properties.redisplay :function climi::draws-nothing-p)
  (lambda (record)
    (climi::null-bounding-rectangle-p record)))

(define-planted-defect redisplay.tabs-are-not-looked-for
    (:suite :mcclim.properties.redisplay :function climi::text-with-tab-p)
  (constantly nil))

(define-planted-defect redisplay.tabs-in-tables-are-looked-for
    (:suite :mcclim.properties.redisplay :function table-output-record-p)
  (constantly nil))

(define-planted-defect redisplay.old-extents-are-read-after-the-body
    (:suite :mcclim.properties.redisplay :function climi::extent-before)
  (lambda (record)
    (climi::copy-bounding-rectangle record)))

(define-planted-defect redisplay.a-row-of-the-same-extent-ends-the-report
    (:suite :mcclim.properties.redisplay :function climi::moves-cells-p)
  (constantly nil))

(define-planted-defect redisplay.what-a-layout-moves-is-not-painted
    (:suite :mcclim.properties.redisplay :function climi::paint-what-moved-around)
  (constantly nil))

(define-planted-defect redisplay.moved-cells-are-not-noted
    (:suite :mcclim.properties.redisplay :function climi::note-cell-moves)
  (constantly nil))

(define-planted-defect redisplay.only-eight-moved-places-are-painted
    (:suite :mcclim.properties.redisplay :function climi::few-rectangles)
  (lambda (places)
    (subseq places 0 (min 8 (length places)))))

(define-planted-defect redisplay.an-empty-border-goes-to-the-origin
    (:suite :mcclim.properties.redisplay :function climi::return-empty-contents)
  (constantly nil))

(define-planted-defect redisplay.a-gadget-is-like-a-line-break
    (:suite :mcclim.properties.redisplay :function climi::one-gadget-p)
  (constantly nil))

(define-planted-defect redisplay.a-cursor-set-beside-a-gadget-is-not-seen
    (:suite :mcclim.properties.redisplay :function climi::one-gadget-p)
  (lambda (record)
    (and (climi::shown-gadget-record (climi::sub-record record)) t)))

(define-planted-defect redisplay.the-last-line-of-a-high-border-stays
    (:suite :mcclim.properties.redisplay :function climi::ends-on-same-line-p)
  (constantly t))

(define-planted-defect redisplay.a-high-gadget-is-like-a-line-break
    (:suite :mcclim.properties.redisplay :function climi::one-gadget-p)
  (lambda (record)
    (and (call-original record)
         (<= (- (bounding-rectangle-min-y (climi::sub-record record))
                (nth-value 1 (output-record-start-cursor-position record)))
             (second (climi::output-record-start-line record))))))

(define-planted-defect redisplay.a-break-in-a-cell-counts-from-the-pane
    (:suite :mcclim.properties.redisplay :function climi::starts-at-another-column-p)
  (lambda (record stream)
    (< 1/100 (abs (- (stream-cursor-position stream)
                     (output-record-start-cursor-position record))))))

(define-planted-defect redisplay.every-parent-is-a-compound-record
    (:suite :mcclim.properties.redisplay :function climi::moves-its-children-p)
  (lambda (record)
    (slot-value record 'climi::in-moving-p)))

(define-planted-defect redisplay.a-kept-body-stays-in-its-column
    (:suite :mcclim.properties.redisplay
     :function climi::compute-new-output-records/update-parent)
  (lambda (record stream &optional (dx 0) (dy 0))
    (declare (ignore dx))
    (call-original record stream 0 dy)))

(define-planted-defect redisplay.bodies-around-do-not-hear-of-another-ending
    (:suite :mcclim.properties.redisplay :function climi::run-bodies-around-again)
  (constantly nil))

(define-planted-defect redisplay.no-parent-hears-of-a-moved-record-of-a-program
    (:suite :mcclim.properties.redisplay :function climi::call-moving-own-record)
  (lambda (function record x y)
    (declare (ignore x y))
    (let ((climi::*record-that-moves* record))
      (funcall function))))

(define-planted-defect redisplay.a-record-of-a-program-keeps-no-highlight
    (:suite :mcclim.properties.redisplay :method (climi::set-property (t t t)))
  (lambda (object indicator value)
    (declare (ignore object indicator))
    value))

(define-planted-defect redisplay.a-record-of-a-program-is-taken-for-a-region
    (:suite :mcclim.properties.redisplay :function climi::region-or-its-rectangle)
  (lambda (object)
    (if (typep object 'region)
        object
        (error "~S is no region." object))))

(define-planted-defect redisplay.a-record-without-a-place-is-asked-for-it
    (:suite :mcclim.properties.redisplay :function climi::call-moving-own-record)
  (lambda (function record x y)
    (bounding-rectangle* record)
    (call-original function record x y)))

(define-planted-defect redisplay.a-group-of-a-program-seems-empty
    (:suite :mcclim.properties.redisplay
     :method (climi::map-over-output-records-1 (t output-record t)))
  (constantly nil))

(define-planted-defect redisplay.a-moving-group-listens-to-its-children
    (:suite :mcclim.properties.redisplay :function climi::moves-its-children-p)
  (constantly nil))
