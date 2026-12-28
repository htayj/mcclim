(cl:in-package #:clim-properties)

;;; MEDIUM-COPY-AREA between sheets, recording streams and windows

(defclass copy-pane (climi::bboard-pane) ())

(define-application-frame copy-frame () ()
  (:menu-bar nil)
  (:panes (left (make-pane 'copy-pane :background +white+))
          (right (make-pane 'copy-pane :background +white+))
          (stream (make-pane 'application-pane :background +white+ :scroll-bars nil
                                               :end-of-line-action :allow
                                               :end-of-page-action :allow))
          (other-stream (make-pane 'application-pane :background +white+ :scroll-bars nil
                                                     :end-of-line-action :allow
                                                     :end-of-page-action :allow)))
  (:layouts (default (vertically (:width 160 :height 160)
                       (80 (horizontally () (80 left) (80 right)))
                       (80 (horizontally () (80 stream) (80 other-stream)))))))

(defun copy-pattern-color (column row)
  (make-rgb-color (/ (* 25 column) 255) (/ (* 25 row) 255) 1/2))

(defun copy-draw-pattern (sheet)
  "Draw a color of its own for each of 8 by 8 tiles of 10 pixels."
  (dotimes (row 8)
    (dotimes (column 8)
      (draw-rectangle* sheet (* 10 column) (* 10 row) (* 10 (1+ column)) (* 10 (1+ row))
                       :ink (copy-pattern-color column row)))))

(defun copy-call-with-frames (function)
  "Call FUNCTION with two frames in windows of their own."
  (robust-call-with-port
   '(:robust-raster)
   (lambda (port)
     (let* ((manager (find-frame-manager :port port))
            (frames (loop repeat 2
                          collect (make-application-frame 'copy-frame :frame-manager manager))))
       (unwind-protect (progn (mapc #'enable-frame frames)
                              (funcall function (first frames) (second frames)))
         (dolist (frame frames)
           (when (eq (frame-manager frame) manager)
             (disown-frame manager frame))))))))

(defun copy-sheet-pixels (sheet)
  "The pixels of SHEET, 80 by 80, as its window shows them."
  (let ((pixels (robust-window-pixels (sheet-mirror sheet)))
        (result (make-array '(80 80))))
    (multiple-value-bind (left top) (transform-position (sheet-native-transformation sheet) 0 0)
      (dotimes (y 80 result)
        (dotimes (x 80)
          (setf (aref result y x) (aref pixels (+ (round top) y) (+ (round left) x))))))))

(defun copy-user-transformation (kind)
  (ecase kind
    (:identity +identity-transformation+)
    (:moved (make-translation-transformation 7 3))
    (:scaled (make-scaling-transformation 2 2))))

(define-generator gen-copy-pane () #'symbolp
  (gen-member 'left 'right 'stream 'other-stream))

(defun copy-call-with-medium (sheet kind function)
  "Call FUNCTION with SHEET or its medium, as KIND says. The medium of a stream is that of the
window only while the stream does not record."
  (flet ((call ()
           (funcall function (if (eq kind :sheet) sheet (sheet-medium sheet)))))
    (if (and (eq kind :medium) (output-recording-stream-p sheet))
        (with-output-recording-options (sheet :record nil)
          (call))
        (call))))

(defproperty robust.raster.copies-carry-the-pixels
    ((from (gen-copy-pane)) (to (gen-copy-pane)) (other-window (gen-boolean))
     (as (tuple (gen-member :sheet :medium) (gen-member :sheet :medium)))
     (transformations (tuple (gen-member :identity :moved :scaled)
                             (gen-member :identity :moved :scaled)))
     (places (tuple (gen-integer-in 0 20) (gen-integer-in 0 20)
                    (gen-integer-in 0 20) (gen-integer-in 0 20)))
     (size (tuple (gen-integer-in 1 30) (gen-integer-in 1 30))))
    (:suite :mcclim.properties.robust :cost :heavy)
  "The positions go through the transformations of the media, the width and the height do not.
Nothing else in the target changes, and nothing is recorded."
  (classify (cond (other-window :two-windows) ((eq from to) :one-sheet) (t :one-window)))
  (copy-call-with-frames
   (lambda (frame other-frame)
     (let* ((source (find-pane-named frame from))
            (target (find-pane-named (if other-window other-frame frame) to))
            (target-transformation (copy-user-transformation (second transformations)))
            (source-transformation (if (eq source target)
                                       target-transformation
                                       (copy-user-transformation (first transformations)))))
       (copy-draw-pattern source)
       (medium-finish-output source)
       (let ((source-pixels (copy-sheet-pixels source))
             (expected (copy-sheet-pixels target))
             (records (when (output-recording-stream-p target)
                        (output-record-count (stream-output-history target)))))
         (destructuring-bind (from-x from-y to-x to-y) places
           (destructuring-bind (width height) size
             (multiple-value-bind (x1 y1) (transform-position source-transformation from-x from-y)
               (multiple-value-bind (x2 y2) (transform-position target-transformation to-x to-y)
                 (dotimes (y height)
                   (dotimes (x width)
                     (when (and (< (+ x1 x) 80) (< (+ y1 y) 80) (< (+ x2 x) 80) (< (+ y2 y) 80))
                       (setf (aref expected (+ y2 y) (+ x2 x))
                             (aref source-pixels (+ y1 y) (+ x1 x))))))))
             (copy-call-with-medium
              source (first as)
              (lambda (from)
                (copy-call-with-medium
                 target (second as)
                 (lambda (to)
                   (climi::letf (((medium-transformation source) source-transformation)
                                 ((medium-transformation target) target-transformation))
                     (medium-copy-area from from-x from-y width height to to-x to-y))))))
             (medium-finish-output target)
             (holds (equalp (copy-sheet-pixels target) expected) "Other pixels in the target")
             (when records
               (holds (= records (output-record-count (stream-output-history target)))
                      "The copy was recorded")))))))))

(define-regression robust.raster.copies-carry-the-pixels.between-windows
    robust.raster.copies-carry-the-pixels
  left right t (:medium :medium) (:identity :identity) (12 5 3 14) (25 17))

(define-regression robust.raster.copies-carry-the-pixels.between-sheets
    robust.raster.copies-carry-the-pixels
  left right nil (:sheet :sheet) (:moved :scaled) (12 5 3 14) (25 17))

(define-regression robust.raster.copies-carry-the-pixels.between-streams
    robust.raster.copies-carry-the-pixels
  stream other-stream nil (:sheet :sheet) (:scaled :moved) (12 5 3 14) (25 17))

(define-regression robust.raster.copies-carry-the-pixels.from-a-stream
    robust.raster.copies-carry-the-pixels
  stream left t (:sheet :medium) (:identity :moved) (12 5 3 14) (25 17))

(define-regression robust.raster.copies-carry-the-pixels.to-a-stream
    robust.raster.copies-carry-the-pixels
  left stream t (:medium :sheet) (:moved :identity) (12 5 3 14) (25 17))

(define-regression robust.raster.copies-carry-the-pixels.medium-to-a-sheet
    robust.raster.copies-carry-the-pixels
  right left nil (:medium :sheet) (:identity :identity) (0 0 0 0) (1 1))

(define-regression robust.raster.copies-carry-the-pixels.sheet-to-a-stream
    robust.raster.copies-carry-the-pixels
  left stream nil (:sheet :sheet) (:identity :identity) (0 0 0 0) (1 1))

(define-regression robust.raster.copies-carry-the-pixels.within-a-moved-sheet
    robust.raster.copies-carry-the-pixels
  left left nil (:sheet :sheet) (:moved :moved) (0 0 15 14) (25 17))

(define-regression robust.raster.copies-carry-the-pixels.within-a-scaled-stream
    robust.raster.copies-carry-the-pixels
  stream stream nil (:medium :medium) (:scaled :scaled) (0 0 5 4) (25 17))

(define-planted-defect robust.a-medium-is-not-copied-to-a-sheet
    (:suite :mcclim.properties.robust
     :method (medium-copy-area (climi::basic-medium t t t t sheet t t)))
  (lambda (from from-x from-y width height to to-x to-y)
    (declare (ignore from from-x from-y width height to to-x to-y))
    (error "Not implemented")))

(define-planted-defect robust.a-copy-to-a-recording-stream-is-refused
    (:suite :mcclim.properties.robust
     :method (medium-copy-area (sheet t t t t climi::standard-output-recording-stream t t)))
  (lambda (from from-x from-y width height to to-x to-y)
    (declare (ignore from from-x from-y width height to to-x to-y))
    (error "Not implemented")))

(define-planted-defect robust.the-target-is-not-moved-within-a-medium
    (:suite :mcclim.properties.robust
     :method (medium-copy-area :around (climi::transform-coordinates-mixin
                                        t t t t climi::transform-coordinates-mixin t t)))
  (lambda (from from-x from-y width height to to-x to-y)
    (multiple-value-bind (to-x to-y)
        (if (eq from to)
            (untransform-position (medium-transformation to) to-x to-y)
            (values to-x to-y))
      (call-original from from-x from-y width height to to-x to-y))))
