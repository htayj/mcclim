;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;; 12.6 Pixmaps and copied areas on ports that write a document
;;;
;;; Such a port has no pixels to read back. An area is copied by replaying the
;;; output history of its stream into a new output record, so later changes of
;;; the source do not reach the copy.

(in-package #:clim-internals)

(defclass output-copying-stream-mixin () ())

(defmethod pixel-transformation ((stream output-copying-stream-mixin))
  nil)

(defclass output-copying-medium-mixin () ())

(defgeneric copying-medium-stream (medium)
  (:method ((medium output-copying-medium-mixin))
    (medium-sheet medium)))

;;; The medium of the stream while it records. It has no sheet.
(defclass output-copying-context-medium (output-copying-medium-mixin basic-medium)
  ((stream :initarg :stream :reader copying-medium-stream)))

(defmethod make-context-medium ((stream output-copying-stream-mixin))
  (make-instance 'output-copying-context-medium :port (port stream) :stream stream))

(defmethod context-medium-class ((stream output-copying-stream-mixin))
  (find-class 'output-copying-context-medium))

(defclass recorded-pixmap ()
  ((width :initarg :width :reader pixmap-width)
   (height :initarg :height :reader pixmap-height)
   (stream :initarg :stream :reader recorded-pixmap-stream)
   (record :initarg :record :reader recorded-pixmap-record))
  (:default-initargs :record (make-instance 'standard-sequence-output-record)))

(defmethod pixmap-depth ((pixmap recorded-pixmap))
  32)

(defmethod allocate-pixmap ((medium output-copying-medium-mixin) width height)
  (make-instance 'recorded-pixmap :width width :height height
                                  :stream (copying-medium-stream medium)))

(defmethod deallocate-pixmap ((pixmap recorded-pixmap))
  nil)

(defgeneric copied-output (source from-x from-y width height)
  (:documentation "Returns the output record that holds the output of SOURCE, the
origin and the region of the area in the coordinates of that record, and the
background of the area or NIL.")
  (:method ((pixmap recorded-pixmap) from-x from-y width height)
    (values (recorded-pixmap-record pixmap) from-x from-y
            (region-intersection
             (make-rectangle* from-x from-y (+ from-x width) (+ from-y height))
             (make-rectangle* 0 0 (pixmap-width pixmap) (pixmap-height pixmap)))
            nil))
  (:method ((stream output-copying-stream-mixin) from-x from-y width height)
    (stream-close-text-output-record stream)
    (multiple-value-bind (x y)
        (transform-position (medium-transformation stream) from-x from-y)
      (values (stream-output-history stream) x y
              (make-rectangle* x y (+ x width) (+ y height))
              (medium-background stream)))))

(defun record-copied-output (stream source from-x from-y width height to-x to-y)
  (multiple-value-bind (record x y region background)
      (copied-output source from-x from-y width height)
    (with-output-to-output-record (stream)
      (unless (region-equal region +nowhere+)
        (with-identity-transformation (stream)
          (with-translation (stream (- to-x x) (- to-y y))
            (with-drawing-options (stream :clipping-region region)
              (when background
                (draw-design stream region :ink background))
              (replay-output-record record stream region))))))))

(defun copy-recorded-area (source from-x from-y width height stream to-x to-y)
  (multiple-value-bind (x y)
      (transform-position (medium-transformation stream) to-x to-y)
    (let ((copy (record-copied-output stream source from-x from-y width height x y)))
      (if (stream-recording-p stream)
          (stream-add-output-record stream copy)
          (with-identity-transformation (stream)
            (replay-output-record copy stream))))))

(defmethod medium-copy-area ((source output-copying-stream-mixin)
                             from-x from-y width height
                             (stream output-copying-stream-mixin) to-x to-y)
  (copy-recorded-area source from-x from-y width height stream to-x to-y))

(defmethod medium-copy-area ((source recorded-pixmap)
                             from-x from-y width height
                             (stream output-copying-stream-mixin) to-x to-y)
  (copy-recorded-area source from-x from-y width height stream to-x to-y))

(defun copy-area-to-recorded-pixmap
    (source from-x from-y width height pixmap to-x to-y)
  (add-output-record (record-copied-output (recorded-pixmap-stream pixmap) source
                                           from-x from-y width height to-x to-y)
                     (recorded-pixmap-record pixmap)))

(defmethod medium-copy-area ((source output-copying-stream-mixin)
                             from-x from-y width height
                             (pixmap recorded-pixmap) to-x to-y)
  (copy-area-to-recorded-pixmap source from-x from-y width height pixmap to-x to-y))

(defmethod medium-copy-area ((source recorded-pixmap)
                             from-x from-y width height
                             (pixmap recorded-pixmap) to-x to-y)
  (copy-area-to-recorded-pixmap source from-x from-y width height pixmap to-x to-y))

(defmethod medium-copy-area ((source output-copying-medium-mixin)
                             from-x from-y width height destination to-x to-y)
  (medium-copy-area (copying-medium-stream source) from-x from-y width height
                    destination to-x to-y))

(defmethod medium-copy-area ((source output-copying-stream-mixin)
                             from-x from-y width height
                             (destination output-copying-medium-mixin) to-x to-y)
  (medium-copy-area source from-x from-y width height
                    (copying-medium-stream destination) to-x to-y))

(defmethod medium-copy-area ((source recorded-pixmap)
                             from-x from-y width height
                             (destination output-copying-medium-mixin) to-x to-y)
  (medium-copy-area source from-x from-y width height
                    (copying-medium-stream destination) to-x to-y))

(defmethod copy-area ((stream output-copying-stream-mixin)
                      from-x from-y width height to-x to-y
                      &optional (function boole-1))
  (with-copy-function (function stream)
    (medium-copy-area stream from-x from-y width height stream to-x to-y)))

(defmethod copy-from-pixmap (pixmap from-x from-y width height
                             (stream output-copying-stream-mixin) to-x to-y
                             &optional (function boole-1))
  (with-copy-function (function stream)
    (medium-copy-area pixmap from-x from-y width height stream to-x to-y))
  pixmap)

(defmethod copy-to-pixmap ((stream output-copying-stream-mixin)
                           from-x from-y width height
                           &optional pixmap (to-x 0) (to-y 0) (function boole-1))
  (with-copy-function (function stream)
    (orf pixmap (allocate-pixmap stream (+ to-x width) (+ to-y height)))
    (medium-copy-area stream from-x from-y width height pixmap to-x to-y))
  pixmap)

(defmethod invoke-with-output-to-pixmap
    ((stream output-copying-stream-mixin) continuation &key width height)
  (let ((record (with-output-to-output-record (stream)
                  (with-identity-transformation (stream)
                    (funcall continuation stream)))))
    (with-bounding-rectangle* (:x2 x2 :y2 y2) record
      (make-instance 'recorded-pixmap :width (or width x2) :height (or height y2)
                                      :stream stream :record record))))

(defmethod invoke-with-output-to-pixmap
    ((medium output-copying-medium-mixin) continuation &key width height)
  (invoke-with-output-to-pixmap (copying-medium-stream medium) continuation
                                :width width :height height))
