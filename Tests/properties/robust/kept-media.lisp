;;; A program keeps the medium of a recording stream and draws on it

(cl:in-package #:clim-properties)

(define-generator gen-kept-shape () #'symbolp
  (gen-member :rectangle :outline :polygon :lines :points :ellipse :text :cleared :pixmap))

(defun kept-draw (target shape place)
  (destructuring-bind (x y) place
    (ecase shape
      (:rectangle (draw-rectangle* target x y (+ x 30) (+ y 20)))
      (:outline (draw-rectangle* target x y (+ x 30) (+ y 20) :filled nil :line-thickness 3))
      (:polygon (draw-polygon* target (list x y (+ x 30) (+ y 5) (+ x 12) (+ y 25))))
      (:lines (draw-lines* target (list x y (+ x 30) (+ y 9) x (+ y 20) (+ x 30) (+ y 20))))
      (:points (draw-points* target (list x y (+ x 9) (+ y 9)) :line-thickness 5))
      (:ellipse (draw-ellipse* target (+ x 15) (+ y 10) 15 0 0 10))
      (:text (draw-text* target "kept" x (+ y 15) :text-size 14))
      (:cleared (medium-clear-area target x y (+ x 30) (+ y 20)))
      (:pixmap (let ((pixmap (with-output-to-pixmap (medium target :width 20 :height 10)
                               (draw-rectangle* medium 0 0 20 10 :ink +blue+))))
                 (medium-copy-area pixmap 0 0 20 10 target x y)
                 (deallocate-pixmap pixmap))))))

(defun kept-options (transformation clip ink)
  (append (list :transformation (copy-user-transformation transformation))
          (and clip (list :clipping-region (make-rectangle* 5 5 30 25)))
          (and ink (list :ink ink))))

(defun kept-window-plain-p (stream)
  (climi::plain-window-options-p (climi::%sheet-medium stream) stream))

(defproperty robust.raster.a-kept-medium-draws-like-an-unrecorded-body
    ((shape (gen-kept-shape)) (place (tuple (gen-integer-in 0 40) (gen-integer-in 0 40)))
     (transformation (gen-member :identity :moved :scaled)) (clip (gen-boolean))
     (ink (gen-member nil +red+ +background-ink+)) (on-the-stream (gen-boolean))
     (foreground (gen-boolean)) (pending (gen-boolean)))
    (:suite :mcclim.properties.robust :cost :heavy)
  "The options are those of the medium, also if the program sets them on the stream, except a
clipping region, for which the stream makes a record. Output that is recorded before is under the
drawing. Nothing is recorded, and stream and window keep their options."
  (classify shape)
  (let ((clip (and clip (not on-the-stream))))
    (copy-call-with-frames
     (lambda (frame other-frame)
       (declare (ignore other-frame))
       (let* ((stream (find-pane-named frame 'stream))
              (other (find-pane-named frame 'other-stream))
              (medium (sheet-medium stream))
              (options (kept-options transformation clip ink))
              (color (if foreground +green+ (medium-foreground medium))))
         (holds (eq stream (medium-sheet medium)) "The sheet of the medium is ~S"
                (medium-sheet medium))
         (dolist (pane (list stream other))
           (draw-rectangle* pane 0 0 80 50 :ink +yellow+))
         (finish-output other)
         (unless pending
           (finish-output stream))
         (let ((records (output-record-count (stream-output-history stream)))
               (old-color (medium-foreground medium)))
           (setf (medium-foreground medium) color)
           (climi::do-graphics-with-options-internal
            (if on-the-stream stream medium)
            (lambda (target)
              (declare (ignore target))
              (kept-draw medium shape place))
            :transformation (getf options :transformation)
            :clipping-region (getf options :clipping-region)
            :ink (getf options :ink))
           (setf (medium-foreground medium) old-color)
           (with-output-recording-options (other :record nil)
             (climi::do-graphics-with-options-internal
              other (lambda (target) (kept-draw target shape place))
              :transformation (getf options :transformation)
              :clipping-region (getf options :clipping-region)
              :ink (or (getf options :ink) color)))
           (medium-finish-output medium)
           (medium-finish-output other)
           (holds (equalp (copy-sheet-pixels stream) (copy-sheet-pixels other)) "Other pixels")
           (holds (= records (output-record-count (stream-output-history stream)))
                  "The drawing was recorded")
           (holds (climi::plain-window-options-p medium stream) "The medium keeps the options")
           (holds (kept-window-plain-p stream) "The window keeps the options")
           (finish-output stream)
           (holds (equalp (copy-sheet-pixels stream) (copy-sheet-pixels other))
                  "A flush paints over the drawing")))))))

(defproperty robust.raster.a-kept-medium-copies-within-its-window
    ((transformation (gen-member :identity :moved :scaled))
     (kinds (gen-member '(:kept :kept) '(:kept :sheet) '(:sheet :kept)
                        '(:kept :other) '(:other :kept)))
     (places (tuple (gen-integer-in 0 15) (gen-integer-in 0 15)
                    (gen-integer-in 0 15) (gen-integer-in 0 15))))
    (:suite :mcclim.properties.robust :cost :heavy)
  "A copy from or to a kept medium is the one from or to its stream in an unrecorded body."
  (classify kinds)
  (copy-call-with-frames
   (lambda (frame other-frame)
     (let ((pictures
             (loop for owner in (list frame other-frame)
                   for kept in '(t nil)
                   collect
                   (let* ((stream (find-pane-named owner 'stream))
                          (other (find-pane-named owner 'other-stream))
                          (medium (sheet-medium stream)))
                     (copy-show-pattern stream)
                     (copy-show-pattern other)
                     (flet ((drawable (kind)
                              (ecase kind
                                (:kept (if kept medium stream))
                                (:sheet stream)
                                (:other other))))
                       (with-drawing-options
                           (stream :transformation (copy-user-transformation transformation))
                         (destructuring-bind (from-x from-y to-x to-y) places
                           (medium-copy-area (drawable (first kinds)) from-x from-y 20 15
                                             (drawable (second kinds)) to-x to-y))))
                     (medium-finish-output stream)
                     (list (copy-sheet-pixels stream) (copy-sheet-pixels other))))))
       (holds (equalp (first pictures) (second pictures)) "Other pixels")))))

(defproperty robust.raster.a-kept-medium-outlives-its-window
    ((shape (gen-kept-shape)))
    (:suite :mcclim.properties.robust :cost :heavy)
  "The options can still be set. Drawing signals an error, or a process would never notice."
  (copy-call-with-frames
   (lambda (frame other-frame)
     (declare (ignore other-frame))
     (let* ((stream (find-pane-named frame 'stream))
            (medium (sheet-medium stream)))
       (disown-frame (frame-manager frame) frame)
       (setf (medium-ink medium) +red+)
       (holds (eq +red+ (medium-ink medium)))
       (medium-force-output medium)
       (holds (eq :signalled (handler-case (kept-draw medium shape '(5 5))
                               (climi::sheet-is-not-grafted () :signalled)))
              "~S on a closed window is silent" shape)))))

(defproperty robust.raster.recorded-options-leave-the-window-alone
    ((transformation (gen-member :moved :scaled)) (clip (gen-boolean)))
    (:suite :mcclim.properties.robust :cost :heavy)
  "The geometry of the window that is kept does not depend on the options of recorded output."
  (copy-call-with-frames
   (lambda (frame other-frame)
     (declare (ignore other-frame))
     (let ((stream (find-pane-named frame 'stream)))
       (copy-show-pattern stream)
       (with-output-recording-options (stream :record nil)
         (sheet-device-region stream))
       (flet ((kept ()
                (list (slot-value stream 'climi::device-transformation)
                      (slot-value stream 'climi::device-region))))
         (let ((before (kept)))
           (holds (every #'identity before) "Nothing is kept")
           (climi::do-graphics-with-options-internal
            stream #'identity :transformation (copy-user-transformation transformation)
            :clipping-region (and clip (make-rectangle* 5 5 30 25)))
           (holds (every #'eq before (kept)) "The geometry is computed again")))))))

(defproperty robust.raster.a-display-function-draws-on-a-kept-medium
    ((shape (gen-kept-shape)) (force (gen-boolean)))
    (:suite :mcclim.properties.robust :cost :heavy)
  "It ends, and records what it draws on the stream and nothing else."
  (copy-call-with-frames
   (lambda (frame other-frame)
     (declare (ignore other-frame))
     (let* ((stream (find-pane-named frame 'stream))
            (medium (sheet-medium stream)))
       (setf (climi::pane-display-function stream)
             (lambda (frame pane)
               (declare (ignore frame))
               (draw-rectangle* pane 0 0 10 10 :ink +red+)
               (kept-draw medium shape '(20 20))
               (kept-draw (sheet-medium pane) shape '(30 30))
               (draw-rectangle* pane 60 60 70 70 :ink +blue+)))
       (redisplay-frame-pane frame stream :force-p force)
       (finish-output stream)
       (holds (= 2 (output-record-count (stream-output-history stream))) "~D records"
              (output-record-count (stream-output-history stream)))
       (holds (kept-window-plain-p stream) "The window keeps the options")))))

(defvar *kept-resolution* 72)

(defclass kept-graft (sheets-graft) ())

(defmethod graft-width ((graft kept-graft) &key (units :device))
  (if (eq units :inches)
      (/ (graft-width graft) *kept-resolution*)
      (call-next-method)))

(defun kept-inked-bounds (sheet)
  "The least box around the pixels of SHEET that are not white, or NIL."
  (let ((pixels (copy-sheet-pixels sheet))
        (white nil) (left nil) (top nil) (right nil) (bottom nil))
    (setf white (aref pixels 79 79))
    (dotimes (y 80 (and left (list left top right bottom)))
      (dotimes (x 80)
        (unless (= white (aref pixels y x))
          (setf left (min x (or left x)) top (min y (or top y))
                right (max (1+ x) (or right 0)) bottom (max (1+ y) (or bottom 0))))))))

(defproperty robust.raster.a-kept-medium-clears-with-its-background
    ((color (gen-member +red+ +blue+ +white+)) (left (gen-integer-in 0 30))
     (top (gen-integer-in 0 30)))
    (:suite :mcclim.properties.robust :cost :heavy)
  "MEDIUM-CLEAR-AREA paints the background of the medium that it gets, and the window keeps its own."
  (copy-call-with-frames
   (lambda (frame other-frame)
     (declare (ignore other-frame))
     (let* ((stream (find-pane-named frame 'stream))
            (other (find-pane-named frame 'other-stream))
            (medium (sheet-medium stream))
            (background (medium-background (climi::%sheet-medium stream))))
       (setf (medium-background medium) color)
       (medium-clear-area medium left top (+ left 20) (+ top 10))
       (medium-finish-output medium)
       (with-output-recording-options (other :record nil)
         (draw-rectangle* other left top (+ left 20) (+ top 10) :ink color))
       (medium-finish-output other)
       (holds (equalp (copy-sheet-pixels stream) (copy-sheet-pixels other))
              "~S is not what is cleared" color)
       (holds (eq background (medium-background (climi::%sheet-medium stream)))
              "The window has another background")))))

(defproperty robust.raster.a-line-in-points-is-recorded-as-it-is-drawn
    ((points (gen-integer-in 1 12)) (resolution (gen-member 144 96 36))
     (upright (gen-boolean)) (rectangle (gen-boolean)))
    (:suite :mcclim.properties.robust :cost :heavy)
  "A point is a 72nd of an inch of the graft, whether the line is recorded or not. The record holds
all that the window shows, also after a repaint."
  (classify resolution)
  (copy-call-with-frames
   (lambda (frame other-frame)
     (declare (ignore other-frame))
     (let* ((stream (find-pane-named frame 'stream))
            (other (find-pane-named frame 'other-stream))
            (width (/ (* points resolution) 72)))
       (flet ((draw (pane)
                (if rectangle
                    (draw-rectangle* pane 25 25 50 50 :filled nil :line-unit :point
                                                      :line-thickness points)
                    (draw-line* pane 30 30 (if upright 30 50) (if upright 50 30)
                                :line-unit :point :line-thickness points)))
              (check (bounds when)
                (with-bounding-rectangle* (left top right bottom) (stream-output-history stream)
                  (holds (and bounds
                              (<= (floor left) (first bounds)) (<= (floor top) (second bounds))
                              (>= (ceiling right) (third bounds))
                              (>= (ceiling bottom) (fourth bounds)))
                         "~A: ~S is drawn, the record has ~S" when bounds
                         (list left top right bottom)))))
         (change-class (graft stream) 'kept-graft)
         (let ((*kept-resolution* resolution))
           (draw stream)
           (finish-output stream)
           (with-output-recording-options (other :record nil)
             (draw other))
           (medium-finish-output other)
           (let ((shown (kept-inked-bounds stream)))
             (check shown "at first")
             (holds (equalp (copy-sheet-pixels stream) (copy-sheet-pixels other))
                    "~D points: ~S recorded, ~S unrecorded" points shown
                    (kept-inked-bounds other))
             (unless rectangle
               (let ((thickness (if upright
                                    (- (third shown) (first shown))
                                    (- (fourth shown) (second shown)))))
                 (holds (<= (abs (- thickness (max 1 width))) 2)
                        "~D pixels, not ~F" thickness width)))
             (repaint-sheet stream +everywhere+)
             (medium-finish-output stream)
             (check (kept-inked-bounds stream) "after a repaint")
             (holds (equalp shown (kept-inked-bounds stream)) "A repaint draws ~S, not ~S"
                    (kept-inked-bounds stream) shown))))))))

(defproperty robust.raster.a-recorded-line-in-points-keeps-its-unit
    ((points (gen-integer-in 2 12)) (recorded (gen-member 144 96 36))
     (shown (gen-member 144 72 36)) (dashes (gen-member nil '(200 1))))
    (:suite :mcclim.properties.robust :cost :heavy)
  "A line recorded on a window is as many points thick on paper, and on a window of another resolution."
  (classify (list recorded shown))
  (copy-call-with-frames
   (lambda (frame other-frame)
     (declare (ignore other-frame))
     (let ((stream (find-pane-named frame 'stream))
           (*kept-resolution* recorded))
       (change-class (graft stream) 'kept-graft)
       (let ((record (with-new-output-record (stream)
                       (draw-line* stream 0 40 79 40 :line-unit :point :line-thickness points
                                                     :line-dashes dashes))))
         (finish-output stream)
         (dolist (backend '(:pdf :ps))
           (let ((found (drawing-line-width
                         backend (lambda (paper) (replay-output-record record paper)))))
             (holds (<= (abs (- points found)) (/ points 100))
                    "~A draws ~F units, expected ~D" backend found points)))
         (let ((*kept-resolution* shown))
           (repaint-sheet stream +everywhere+)
           (medium-finish-output stream)
           (let* ((bounds (kept-inked-bounds stream))
                  (thickness (- (fourth bounds) (second bounds)))
                  (expected (max 1 (/ (* points shown) 72))))
             (holds (<= (abs (- thickness expected)) 2)
                    "~D pixels at ~D per inch, expected ~F" thickness shown expected))))))))

(define-regression robust.raster.a-kept-medium-draws-like-an-unrecorded-body.polygon
    robust.raster.a-kept-medium-draws-like-an-unrecorded-body
  :polygon (10 10) :identity nil #.+red+ nil nil nil)

(define-regression robust.raster.a-kept-medium-draws-like-an-unrecorded-body.options
    robust.raster.a-kept-medium-draws-like-an-unrecorded-body
  :rectangle (10 10) :scaled t #.+red+ nil nil nil)

(define-regression robust.raster.a-kept-medium-draws-like-an-unrecorded-body.of-the-stream
    robust.raster.a-kept-medium-draws-like-an-unrecorded-body
  :ellipse (10 10) :moved nil #.+red+ t nil nil)

(define-regression robust.raster.a-kept-medium-draws-like-an-unrecorded-body.foreground
    robust.raster.a-kept-medium-draws-like-an-unrecorded-body
  :lines (10 10) :identity nil nil nil t nil)

(define-regression robust.raster.a-kept-medium-draws-like-an-unrecorded-body.pending
    robust.raster.a-kept-medium-draws-like-an-unrecorded-body
  :rectangle (10 10) :identity nil #.+red+ nil nil t)

(define-regression robust.raster.a-kept-medium-draws-like-an-unrecorded-body.text
    robust.raster.a-kept-medium-draws-like-an-unrecorded-body
  :text (10 10) :moved nil nil nil nil nil)

(define-regression robust.raster.a-kept-medium-draws-like-an-unrecorded-body.pixmap
    robust.raster.a-kept-medium-draws-like-an-unrecorded-body
  :pixmap (10 10) :moved t nil nil nil nil)

(define-regression robust.raster.a-kept-medium-copies-within-its-window.kept
    robust.raster.a-kept-medium-copies-within-its-window :scaled (:kept :kept) (1 2 9 7))

(define-regression robust.raster.a-kept-medium-copies-within-its-window.from-another
    robust.raster.a-kept-medium-copies-within-its-window :moved (:other :kept) (1 2 9 7))

(define-regression robust.raster.a-kept-medium-outlives-its-window.polygon
    robust.raster.a-kept-medium-outlives-its-window :polygon)

(define-regression robust.raster.recorded-options-leave-the-window-alone.moved
    robust.raster.recorded-options-leave-the-window-alone :moved t)

(define-regression robust.raster.a-display-function-draws-on-a-kept-medium.polygon
    robust.raster.a-display-function-draws-on-a-kept-medium :polygon t)

(define-regression robust.raster.a-recorded-line-in-points-keeps-its-unit.on-paper
    robust.raster.a-recorded-line-in-points-keeps-its-unit 6 96 72 nil)

(define-regression robust.raster.a-recorded-line-in-points-keeps-its-unit.coarse
    robust.raster.a-recorded-line-in-points-keeps-its-unit 12 36 144 (200 1))

(define-regression robust.raster.a-kept-medium-clears-with-its-background.red
    robust.raster.a-kept-medium-clears-with-its-background #.+red+ 10 10)

(define-regression robust.raster.a-line-in-points-is-recorded-as-it-is-drawn.level
    robust.raster.a-line-in-points-is-recorded-as-it-is-drawn 6 144 nil nil)

(define-regression robust.raster.a-line-in-points-is-recorded-as-it-is-drawn.outline
    robust.raster.a-line-in-points-is-recorded-as-it-is-drawn 6 96 nil t)

(define-regression robust.raster.a-line-in-points-is-recorded-as-it-is-drawn.coarse
    robust.raster.a-line-in-points-is-recorded-as-it-is-drawn 12 36 t nil)

(define-planted-defect robust.a-kept-medium-draws-with-the-options-of-the-window
    (:suite :mcclim.properties.robust :function climi::window-options)
  (lambda (medium stream)
    (if (typep medium 'climi::recording-context-medium)
        (climi::plain-window-options)
        (call-original medium stream))))

(define-planted-defect robust.a-kept-medium-clears-with-the-background-of-the-window
    (:suite :mcclim.properties.robust :function climi::call-with-background-of)
  (lambda (medium window-medium function)
    (declare (ignore medium))
    (funcall function window-medium)))

(define-planted-defect robust.a-kept-medium-draws-below-recorded-output
    (:suite :mcclim.properties.robust :function climi::paint-pending-output)
  (constantly nil))

(define-planted-defect robust.a-kept-medium-copies-with-one-transformation
    (:suite :mcclim.properties.robust :function climi::copy-to-kept-medium)
  (lambda (from from-x from-y width height to to-x to-y)
    (declare (ignore from))
    (climi::call-with-window-medium
     (lambda (window)
       (medium-copy-area window from-x from-y width height window to-x to-y))
     to)))

(define-planted-defect robust.a-kept-medium-is-silent-when-closed
    (:suite :mcclim.properties.robust :function climi::call-with-window-medium)
  (lambda (function medium)
    (when (climi::%sheet-medium (medium-sheet medium))
      (call-original function medium))))

(define-planted-defect robust.recorded-options-change-the-window
    (:suite :mcclim.properties.robust
     :method (climi::medium-window-sheet (climi::basic-medium)))
  (lambda (medium)
    (medium-sheet medium)))

(define-planted-defect robust.a-kept-medium-records
    (:suite :mcclim.properties.robust
     :method (medium-draw-polygon* (climi::recording-context-medium t t t)))
  (lambda (medium points closed filled)
    (medium-draw-polygon* (medium-sheet medium) points closed filled)))

(define-planted-defect robust.recorded-points-lose-their-unit
    (:suite :mcclim.properties.robust :function climi::fix-line-style-unit)
  (lambda (graphic medium)
    (prog1 (call-original graphic medium)
      (setf (climi::graphics-state-line-style graphic)
            (climi::line-style-in-device-units (climi::graphics-state-line-style graphic)
                                               medium)))))

(define-planted-defect robust.recorded-points-are-pixels
    (:suite :mcclim.properties.robust :function climi::fix-line-style-unit)
  (lambda (graphic medium)
    (let ((*kept-resolution* 72))
      (call-original graphic medium))))
