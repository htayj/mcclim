(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.drawing
  :in :mcclim.ledger)

(defclass text-noting-medium (basic-medium)
  ((texts :initform '() :accessor medium-texts)))

(defmethod medium-draw-text* ((medium text-noting-medium) string x y start end
                              align-x align-y toward-x toward-y transform-glyphs)
  (push (list string x y start end align-x align-y toward-x toward-y transform-glyphs)
        (medium-texts medium)))

(test ledger.medium-draw-string
  "The text goes to the medium; a direction that is NIL is that of the line."
  (let ((medium (make-instance 'text-noting-medium)))
    (clim:medium-draw-string* medium "hello" 50 60 1 3 :right :top nil nil nil)
    (clim:medium-draw-character* medium #\h 50 60 :left :baseline 50 70 t)
    (is (equal '(("hello" 50 60 1 3 :right :top 51 60 nil)
                 ("h" 50 60 0 1 :left :baseline 50 70 t))
               (reverse (medium-texts medium))))))

(test ledger.contrasting-dash-patterns-limit
  "The limit is the largest number of patterns that can be made."
  (let ((limit (clim:contrasting-dash-patterns-limit (find-port :server-path '(:null)))))
    (is (<= 8 limit))
    (is (= limit (length (make-contrasting-dash-patterns limit))))
    (signals error (make-contrasting-dash-patterns (1+ limit)))))

(test ledger.with-medium-state-cached
  (let ((medium (make-instance 'basic-medium)) (inks '()))
    (is (equal '(1 2) (multiple-value-list
                       (clim:with-medium-state-cached (medium)
                         (setf (medium-ink medium) +red+)
                         (values 1 2)))))
    (is (eq +red+ (medium-ink medium)))
    (signals error (clim:with-medium-state-cached (medium)
                     (clim:with-medium-state-cached (medium) (push 1 inks))))
    (is (null inks))
    (catch 'out (clim:with-medium-state-cached (medium) (throw 'out nil)))
    (is (eq :again (clim:with-medium-state-cached (medium) :again)))))

(test ledger.draw-triangle
  "A triangle is a closed polygon, also when it is not filled."
  (with-ledger-frame (frame 'stream-options-frame)
    (let ((stream (find-pane-named frame 'plain)))
      (flet ((edges (function)
               (multiple-value-list
                (bounding-rectangle* (with-output-to-output-record (stream)
                                       (funcall function))))))
        (is (equalp '(1 2 30 60)
                    (edges (lambda () (clim:draw-triangle* stream 1 2 30 4 5 60)))))
        (is (equalp (edges (lambda () (draw-polygon* stream '(1 2 30 4 5 60) :filled nil)))
                    (edges (lambda ()
                             (clim:draw-triangle stream (make-point 1 2) (make-point 30 4)
                                                 (make-point 5 60) :filled nil)))))))))

(defun pixmap-colors (function points)
  "The colors that FUNCTION leaves at POINTS of a white image of 100 by 100."
  (let ((image (with-output-to-drawing-stream (stream :raster :pattern :width 100 :height 100)
                 (draw-rectangle* stream 0 0 100 100 :ink +white+)
                 (funcall function stream
                          (with-output-to-pixmap (medium stream :width 30 :height 20)
                            (draw-rectangle* medium 0 0 30 20 :ink +blue+))))))
    (loop for (x y) in points
          collect (loop for color in (list +white+ +blue+ +red+)
                        for name in '(:white :blue :red)
                        when (equalp (multiple-value-list (color-rgb color))
                                     (mapcar #'float
                                             (multiple-value-list
                                              (color-rgb (climi::design-ink image x y)))))
                          return name))))

(test ledger.draw-pixmap
  "The transformation moves the pixmap, the clipping region cuts it."
  (flet ((colors (points &rest options)
           (pixmap-colors (lambda (stream pixmap)
                            (apply #'clim:draw-pixmap stream pixmap (make-point 10 20) options))
                          points)))
    (is (equal '(:white :blue :blue :white) (colors '((9 20) (10 20) (39 39) (40 39)))))
    (is (equal '(:white :blue :blue)
               (colors '((10 20) (30 20) (59 39))
                       :transformation (make-translation-transformation 20 0))))
    (is (equal '(:white :blue :blue :white)
               (colors '((10 20) (20 40) (49 59) (50 60))
                       :transformation (make-scaling-transformation 2 2))))
    (is (equal '(:blue :white)
               (colors '((10 20) (25 20)) :clipping-region (make-rectangle* 0 0 20 100))))))

(defvar *pixmap-events*)

(defmethod allocate-pixmap :around ((medium clim-null:null-medium) width height)
  (declare (ignore width height))
  (let ((pixmap (call-next-method)))
    (when (boundp '*pixmap-events*)
      (push (list :allocated pixmap) *pixmap-events*))
    pixmap))

(defmethod deallocate-pixmap :before ((pixmap clim-null::null-pixmap))
  (when (boundp '*pixmap-events*)
    (push (list :deallocated pixmap) *pixmap-events*)))

(test ledger.with-output-to-pixmap.leaves-nothing
  "A pixmap that nobody gets is deallocated, once. One that is returned is not."
  (with-ledger-frame (frame 'stream-options-frame)
    (let* ((stream (find-pane-named frame 'plain)))
      (dolist (target (list stream (climi::%sheet-medium stream)))
        (flet ((events (body)
                 (let* ((*pixmap-events* '())
                        (result (catch 'left
                                  (handler-case
                                      (climi::invoke-with-output-to-pixmap
                                       target body :width 30 :height 20)
                                    (division-by-zero () :error)))))
                   (values (mapcar #'first (reverse *pixmap-events*))
                           (remove-duplicates (mapcar #'second *pixmap-events*))
                           result))))
          (multiple-value-bind (events pixmaps result)
              (events (lambda (medium) (draw-point* medium 1 1)))
            (is (equal '(:allocated) events))
            (is (equal pixmaps (list result))))
          (dolist (body (list (lambda (medium)
                                (declare (ignore medium))
                                (error 'division-by-zero))
                              (lambda (medium)
                                (declare (ignore medium))
                                (throw 'left :thrown))))
            (multiple-value-bind (events pixmaps result) (events body)
              (is (equal '(:allocated :deallocated) events))
              (is (= 1 (length pixmaps)))
              (is (member result '(:error :thrown))))))))))

(test ledger.draw-pixmap.record
  "The record of a pixmap holds the pixmap, its place and the function."
  (with-ledger-frame (frame 'stream-options-frame)
    (let* ((stream (find-pane-named frame 'plain))
           (pixmap (with-output-to-pixmap (medium stream :width 30 :height 20)
                     (draw-point* medium 1 1)))
           (other (with-output-to-pixmap (medium stream :width 30 :height 20)
                    (draw-point* medium 1 1))))
      (flet ((record (pixmap &rest options)
               (let ((parent (with-output-to-output-record (stream)
                               (apply #'clim:draw-pixmap stream pixmap (make-point 40 50)
                                      options))))
                 (elt (output-record-children parent) 0))))
        (is (equalp '(40 50 70 70) (edges (record pixmap))))
        (is (equalp '(140 50 170 70)
                    (edges (record pixmap :transformation
                                   (make-translation-transformation 100 0)))))
        (is (eq +red+ (displayed-output-record-ink (record pixmap :ink +red+))))
        (is (climi::output-record-equal (record pixmap) (record pixmap)))
        (is (not (climi::output-record-equal (record pixmap) (record other))))
        (is (eql boole-xor (climi::pixmap-output-record-function
                            (record pixmap :function boole-xor))))
        (signals error (record pixmap :function nil))
        (with-output-recording-options (stream :record nil)
          (is (null (clim:draw-pixmap stream pixmap (make-point 1 1)))))))))

(defun drawn-edges (function)
  (with-ledger-frame (frame 'stream-options-frame)
    (let ((stream (find-pane-named frame 'plain)))
      (mapcar #'round (edges (with-output-to-output-record (stream)
                               (funcall function stream)))))))

(test ledger.draw-regular-polygon
  "The first side is given; the others lie to its left or right."
  (flet ((drawn (sides &rest options)
           (drawn-edges (lambda (stream)
                          (apply #'clim:draw-regular-polygon* stream 100 100 140 100 sides
                                 options)))))
    (is (equal '(100 100 140 140) (drawn 4)))
    (is (equal '(100 60 140 100) (drawn 4 :handedness :right)))
    (is (equal '(80 100 160 170) (drawn 6)))
    (is (equal '(100 100 140 135) (drawn 3)))
    (signals error (drawn 4 :handedness :up)))
  (is (equal '(100 100 140 140)
             (drawn-edges (lambda (stream)
                            (clim:draw-regular-polygon stream (make-point 100 100)
                                                       (make-point 140 100) 4))))))

(test ledger.draw-bezier-curve
  "A curve has 3n+1 points and is a line unless it is filled."
  (flet ((drawn (count)
           (drawn-edges (lambda (stream)
                          (clim:draw-bezier-curve*
                           stream (loop for i below (* 2 count) collect (+ 10 (* 7 i))))))))
    (dolist (count '(1 4 7 10)) (finishes (drawn count)))
    (dolist (count '(0 2 3 5 6 8)) (signals error (drawn count))))
  (let ((points (mapcar (lambda (place) (apply #'make-point place))
                        '((10 10) (20 60) (60 60) (70 10)))))
    (flet ((colors (places &rest options)
             (pixmap-colors (lambda (stream pixmap)
                              (declare (ignore pixmap))
                              (apply #'clim:draw-bezier-curve stream points :ink +red+ options))
                            places)))
      (is (equal '(:white :red) (colors '((40 30) (40 47)) :line-thickness 5)))
      (is (equal '(:red :white) (colors '((40 30) (40 52)) :filled t))))))

(test ledger.dashed-outline-of-one-point
  "A box that the user begins to pull open has no size yet."
  (dolist (thickness '(1 8))
    (with-output-to-drawing-stream (stream :raster :pattern :width 40 :height 40)
      (finishes
        (draw-rectangle* stream 20 20 20 20
                         :filled nil :line-dashes t :line-thickness thickness)
        (draw-polygon* stream '(10 10 10 10 10 10)
                       :filled nil :line-dashes '(4 2) :line-thickness thickness)))))
