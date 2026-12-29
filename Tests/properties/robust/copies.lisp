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

(defun copy-show-pattern (sheet)
  "Draw the pattern on SHEET and wait until its window shows it."
  (copy-draw-pattern sheet)
  (when (output-recording-stream-p sheet)
    (finish-output sheet))
  (medium-finish-output sheet))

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
       (copy-show-pattern source)
       (let ((source-pixels (copy-sheet-pixels source))
             (expected (copy-sheet-pixels target))
             (records (when (output-recording-stream-p target)
                        (output-record-count (stream-output-history target)))))
         (holds (/= (aref source-pixels 5 5) (aref source-pixels 75 75)) "The source is empty")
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

(define-regression robust.raster.copies-carry-the-pixels.sheet-to-a-moved-stream
    robust.raster.copies-carry-the-pixels
  left stream nil (:sheet :sheet) (:identity :moved) (12 5 3 14) (25 17))

(define-regression robust.raster.copies-carry-the-pixels.medium-to-its-moved-sheet
    robust.raster.copies-carry-the-pixels
  left left nil (:medium :sheet) (:moved :moved) (1 2 15 14) (25 17))

(define-regression robust.raster.copies-carry-the-pixels.medium-to-its-scaled-sheet
    robust.raster.copies-carry-the-pixels
  left left nil (:medium :sheet) (:scaled :scaled) (1 2 15 14) (25 17))

(define-regression robust.raster.copies-carry-the-pixels.moved-sheet-to-its-medium
    robust.raster.copies-carry-the-pixels
  left left nil (:sheet :medium) (:moved :moved) (1 2 15 14) (25 17))

(define-regression robust.raster.copies-carry-the-pixels.scaled-sheet-to-its-medium
    robust.raster.copies-carry-the-pixels
  left left nil (:sheet :medium) (:scaled :scaled) (1 2 15 14) (25 17))

(defproperty robust.raster.copies-keep-the-options-of-an-unrecorded-body
    ((kind (gen-member :identity :moved :scaled)) (inner (gen-member :identity :moved :scaled)))
    (:suite :mcclim.properties.robust :cost :heavy)
  "A copy while the stream records, inside of a body that does not, leaves the options of that
body as they are."
  (copy-call-with-frames
   (lambda (frame other-frame)
     (declare (ignore other-frame))
     (let ((stream (find-pane-named frame 'stream))
           (region (make-rectangle* 10 10 50 50)))
       (flet ((state ()
                (list (medium-transformation stream) (climi::medium-region stream))))
         (with-output-recording-options (stream :record nil :draw t)
           (copy-with-options
            stream (copy-user-transformation kind) region
            (lambda ()
              (let ((before (state)))
                (with-output-recording-options (stream :record t)
                  (copy-with-options stream (copy-user-transformation inner) nil
                                     (lambda () (copy-area stream 0 0 5 5 20 20))))
                (holds (every #'eql before (state)) "The options have changed"))))))))))

(define-regression robust.raster.copies-keep-the-options-of-an-unrecorded-body.pin-1
    robust.raster.copies-keep-the-options-of-an-unrecorded-body
  :moved :scaled)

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

;;; Copies follow the drawing options of the sheet, whether it records or not

(defun copy-with-options (sheet transformation clip function)
  "Call FUNCTION in the scope of TRANSFORMATION and then of CLIP, a region or NIL."
  (with-drawing-options (sheet :transformation transformation)
    (if clip
        (with-drawing-options (sheet :clipping-region clip)
          (funcall function))
        (funcall function))))

(defun copy-by-route (route source target from-x from-y width height to-x to-y)
  (ecase route
    (:copy-area
     (copy-area source from-x from-y width height to-x to-y))
    (:medium-copy-area
     (medium-copy-area source from-x from-y width height target to-x to-y))
    (:pixmap
     (let ((pixmap (copy-to-pixmap source from-x from-y width height)))
       (copy-from-pixmap pixmap 0 0 width height target to-x to-y)
       (deallocate-pixmap pixmap)))
    (:part-of-a-pixmap
     (let ((pixmap (allocate-pixmap source (+ width 5) (+ height 4))))
       (medium-copy-area source from-x from-y width height pixmap 5 4)
       (medium-copy-area pixmap 5 4 width height target to-x to-y)
       (deallocate-pixmap pixmap)))))

(defun copy-expected-pixels (source-pixels target-pixels transformation clip
                             from-x from-y width height to-x to-y)
  (let ((expected (alexandria:copy-array target-pixels))
        (region (if clip (transform-region transformation clip) +everywhere+)))
    (multiple-value-bind (x1 y1) (transform-position transformation from-x from-y)
      (multiple-value-bind (x2 y2) (transform-position transformation to-x to-y)
        (dotimes (y height expected)
          (dotimes (x width)
            (when (and (< (+ x1 x) 80) (< (+ y1 y) 80) (< (+ x2 x) 80) (< (+ y2 y) 80)
                       (region-contains-position-p region (+ x2 x 1/2) (+ y2 y 1/2)))
              (setf (aref expected (+ y2 y) (+ x2 x))
                    (aref source-pixels (+ y1 y) (+ x1 x))))))))))

(defproperty robust.raster.copies-follow-the-drawing-options
    ((from (gen-copy-pane)) (to (gen-copy-pane)) (recording (gen-boolean))
     (route (gen-member :copy-area :medium-copy-area :pixmap :part-of-a-pixmap))
     (kind (gen-member :identity :moved :scaled))
     (clipped (gen-boolean))
     (clip (tuple (gen-integer-in 0 25) (gen-integer-in 0 25)
                  (gen-integer-in 1 30) (gen-integer-in 1 30)))
     (places (tuple (gen-integer-in 0 20) (gen-integer-in 0 20)
                    (gen-integer-in 0 20) (gen-integer-in 0 20)))
     (size (tuple (gen-integer-in 1 30) (gen-integer-in 1 30))))
    (:suite :mcclim.properties.robust :cost :heavy)
  "Inside WITH-DRAWING-OPTIONS both positions of a copy are transformed and only what the
clipping region of the target contains changes, also while a stream records."
  (classify route)
  (classify (if recording :recording :not-recording))
  (copy-call-with-frames
   (lambda (frame other-frame)
     (declare (ignore other-frame))
     (let* ((source (find-pane-named frame from))
            (target (if (eq route :copy-area) source (find-pane-named frame to)))
            (transformation (copy-user-transformation kind))
            (region (when clipped
                      (destructuring-bind (x y width height) clip
                        (make-rectangle* x y (+ x width) (+ y height))))))
       (copy-show-pattern source)
       (let ((source-pixels (copy-sheet-pixels source))
             (target-pixels (copy-sheet-pixels target))
             (arguments (list (first places) (second places) (first size) (second size)
                              (third places) (fourth places))))
         (holds (/= (aref source-pixels 5 5) (aref source-pixels 75 75)) "The source is empty")
         (labels ((recording-if-asked (sheet function)
                    (if (output-recording-stream-p sheet)
                        (with-output-recording-options (sheet :record recording :draw t)
                          (funcall function))
                        (funcall function)))
                  (copy ()
                    (apply #'copy-by-route route source target arguments))
                  (copy-with-target-options ()
                    (recording-if-asked
                     target
                     (lambda () (copy-with-options target transformation region #'copy)))))
           (if (eq source target)
               (copy-with-target-options)
               (recording-if-asked
                source
                (lambda ()
                  (copy-with-options source transformation nil #'copy-with-target-options)))))
         (medium-finish-output target)
         (holds (equalp (copy-sheet-pixels target)
                        (apply #'copy-expected-pixels source-pixels target-pixels
                               transformation region arguments))
                "Other pixels in the target"))))))

(define-regression robust.raster.copies-follow-the-drawing-options.moved
    robust.raster.copies-follow-the-drawing-options
  stream stream t :copy-area :moved nil (0 0 1 1) (12 5 3 14) (25 17))

(define-regression robust.raster.copies-follow-the-drawing-options.clipped
    robust.raster.copies-follow-the-drawing-options
  stream stream t :copy-area :identity t (8 18 10 9) (12 5 3 14) (25 17))

(define-regression robust.raster.copies-follow-the-drawing-options.through-a-pixmap
    robust.raster.copies-follow-the-drawing-options
  stream other-stream t :pixmap :scaled t (4 15 10 9) (12 5 3 14) (25 17))

(define-regression robust.raster.copies-follow-the-drawing-options.part-of-a-pixmap
    robust.raster.copies-follow-the-drawing-options
  stream left t :part-of-a-pixmap :moved t (8 18 10 9) (12 5 3 14) (25 17))

(define-regression robust.raster.copies-follow-the-drawing-options.between-streams
    robust.raster.copies-follow-the-drawing-options
  stream other-stream t :medium-copy-area :moved t (8 18 10 9) (12 5 3 14) (25 17))

(define-regression robust.raster.copies-follow-the-drawing-options.onto-a-stream
    robust.raster.copies-follow-the-drawing-options
  left stream t :medium-copy-area :moved t (8 18 10 9) (12 5 3 14) (25 17))

(define-regression robust.raster.copies-follow-the-drawing-options.not-recording
    robust.raster.copies-follow-the-drawing-options
  stream stream nil :copy-area :moved t (8 18 10 9) (12 5 3 14) (25 17))

(defun copy-forgetting-options (stream function)
  "Call FUNCTION with the medium of the window of STREAM in its plain state."
  (with-output-recording-options (stream :record nil :draw t)
    (climi::letf (((medium-transformation stream) +identity-transformation+)
                  ((climi::medium-region stream) +everywhere+))
      (with-sheet-medium (medium stream)
        (funcall function medium)))))

(define-planted-defect robust.copy-area-while-recording-forgets-the-options
    (:suite :mcclim.properties.robust
     :method (copy-area (climi::standard-output-recording-stream t t t t t t)))
  (lambda (stream from-x from-y width height to-x to-y &optional (function boole-1))
    (copy-forgetting-options
     stream
     (lambda (medium)
       (copy-area medium from-x from-y width height to-x to-y function)))))

(define-planted-defect robust.a-copy-from-a-sheet-forgets-the-options-of-the-stream
    (:suite :mcclim.properties.robust
     :method (medium-copy-area (sheet t t t t climi::standard-output-recording-stream t t)))
  (lambda (from from-x from-y width height to to-x to-y)
    (copy-forgetting-options
     to
     (lambda (medium)
       (medium-copy-area from from-x from-y width height medium to-x to-y)))))

(define-planted-defect robust.only-the-source-is-moved-from-a-medium-to-its-sheet
    (:suite :mcclim.properties.robust
     :method (medium-copy-area :around (climi::transform-coordinates-mixin t t t t t t t)))
  (lambda (from from-x from-y width height to to-x to-y)
    (climi::with-identity-transformation* (from from-x from-y)
      (call-original from from-x from-y width height to to-x to-y))))

;;; Copies to the medium of a pixmap

(defproperty robust.raster.copies-reach-the-medium-of-a-pixmap
    ((from (gen-copy-pane)) (as (gen-member :sheet :pixmap))
     (kind (gen-member :identity :moved :scaled))
     (places (tuple (gen-integer-in 0 20) (gen-integer-in 0 20)
                    (gen-integer-in 0 20) (gen-integer-in 0 20)))
     (size (tuple (gen-integer-in 1 30) (gen-integer-in 1 30))))
    (:suite :mcclim.properties.robust :cost :heavy)
  "Inside of WITH-OUTPUT-TO-PIXMAP a sheet and another pixmap can be copied to the new pixmap."
  (classify as)
  (copy-call-with-frames
   (lambda (frame other-frame)
     (let ((source (find-pane-named frame from))
           (target (find-pane-named other-frame 'left))
           (transformation (copy-user-transformation kind)))
       (copy-show-pattern source)
       (draw-rectangle* target 0 0 80 80 :ink +white+)
       (medium-finish-output target)
       (let ((source-pixels (copy-sheet-pixels source))
             (expected (copy-sheet-pixels target)))
         (destructuring-bind ((from-x from-y to-x to-y) (width height)) (list places size)
           (multiple-value-bind (left top) (transform-position transformation to-x to-y)
             (dotimes (y height)
               (dotimes (x width)
                 (when (and (< (+ left x) 80) (< (+ top y) 80))
                   (setf (aref expected (+ top y) (+ left x))
                         (aref source-pixels (+ from-y y) (+ from-x x)))))))
           (let ((pixmap (with-output-to-pixmap (medium source :width 80 :height 80)
                           (draw-rectangle* medium 0 0 80 80 :ink +white+)
                           (with-drawing-options (medium :transformation transformation)
                             (ecase as
                               (:sheet
                                (medium-copy-area source from-x from-y width height
                                                  medium to-x to-y))
                               (:pixmap
                                (let ((part (copy-to-pixmap source from-x from-y width height)))
                                  (copy-from-pixmap part 0 0 width height medium to-x to-y)
                                  (deallocate-pixmap part))))))))
             (copy-from-pixmap pixmap 0 0 80 80 target 0 0)
             (deallocate-pixmap pixmap)))
         (medium-finish-output target)
         (holds (equalp (copy-sheet-pixels target) expected) "Other pixels in the pixmap"))))))

(define-regression robust.raster.copies-reach-the-medium-of-a-pixmap.from-a-sheet
    robust.raster.copies-reach-the-medium-of-a-pixmap
  left :sheet :moved (12 5 3 14) (25 17))

(define-regression robust.raster.copies-reach-the-medium-of-a-pixmap.from-a-pixmap
    robust.raster.copies-reach-the-medium-of-a-pixmap
  left :pixmap :moved (12 5 3 14) (25 17))

(define-planted-defect robust.a-pixmap-is-not-copied-to-the-medium-of-a-pixmap
    (:suite :mcclim.properties.robust
     :method (medium-copy-area (mcclim-render::image-pixmap-mixin
                                t t t t mcclim-render::render-medium-mixin t t)))
  (lambda (from from-x from-y width height to to-x to-y)
    (when (medium-sheet to)
      (call-original from from-x from-y width height to to-x to-y))))

(define-planted-defect robust.a-copy-takes-the-options-of-an-unrecorded-body
    (:suite :mcclim.properties.robust :function climi::call-with-window-options)
  (lambda (function stream options)
    (let ((climi::*streams-with-window-options* '()))
      (call-original function stream options))))

(define-planted-defect robust.a-copy-takes-the-options-for-plain
    (:suite :mcclim.properties.robust :function climi::copy-in-plain-window-p)
  (lambda (stream window-medium)
    (and window-medium (stream-recording-p stream))))
