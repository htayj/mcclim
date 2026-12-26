(cl:in-package #:clim-properties)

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
    (dispatch-repaint stream region)))

(define-planted-defect redisplay.direct-call-waits-for-the-flush
    (:suite :mcclim.properties.redisplay :function climi::paint-redisplayed-region)
  (lambda (stream region)
    (climi::stream-add-dirty-region stream region)))
