(cl:in-package #:clim-properties)

(5am:def-suite :mcclim.properties.render :in :mcclim.properties)

;;; The renderer rounds coordinates to 1/256 of a pixel, so a pixel is judged only
;;; if it is farther than this from the edge of the ink.
(defparameter *render-margin* 1/32)

(defun render-stroke-image (function &rest line-style-options)
  "Black lines on white. FUNCTION gets the stream and a line style."
  (with-raster-image (stream)
    (funcall function stream (apply #'make-line-style line-style-options))))

(defun render-pixel-corners (x y)
  (list (list x y) (list (1+ x) y) (list (1+ x) (1+ y)) (list x (1+ y))))

(defun render-inside-segment-p (point a b half)
  "Is POINT within HALF of the line from A to B, and not beyond its ends?"
  (let* ((dx (- (first b) (first a))) (dy (- (second b) (second a)))
         (length (sqrt (float (+ (* dx dx) (* dy dy)) 1d0)))
         (px (- (first point) (first a))) (py (- (second point) (second a)))
         (along (/ (+ (* px dx) (* py dy)) length))
         (across (/ (- (* px dy) (* py dx)) length)))
    (and (<= *render-margin* along (- length *render-margin*))
         (<= (abs across) (- half *render-margin*)))))

(defun render-check-pixels (image inside-p outside-p)
  (dotimes (y +canvas-size+)
    (dotimes (x +canvas-size+)
      (let ((pixel (pixel image x y)))
        (cond ((funcall inside-p x y)
               (classify :inside)
               (holds (= #xFF000000 pixel) "a hole at (~D ~D): #x~X" x y pixel))
              ((funcall outside-p x y)
               (holds (= #xFFFFFFFF pixel) "ink at (~D ~D): #x~X" x y pixel)))))))

(defun gen-render-vertex ()
  (generator (tuple (gen-integer-in 0 10) (gen-integer-in 0 10))))

(defun render-outline-image (a b c others thickness joint cap closed)
  "An image of the outline and a predicate for the pixels that lie in a segment."
  (let* ((points (loop for (x y) in (list* a b c others)
                       collect (list (+ x 27) (+ y 27))))
         (segments (loop for (from to) on (if closed
                                              (append points (list (first points)))
                                              points)
                         when (and to (not (equal from to)))
                           collect (list from to)))
         (half (/ thickness 2)))
    (values
     (render-stroke-image (lambda (stream line-style)
                            (draw-polygon* stream (apply #'append points)
                                           :closed closed :filled nil
                                           :line-style line-style))
                          :thickness thickness :joint-shape joint :cap-shape cap)
     (lambda (x y)
       (loop for (from to) in segments
               thereis (every (lambda (corner)
                                (render-inside-segment-p corner from to half))
                              (render-pixel-corners x y)))))))

(defproperty render.outline-covers-its-segments
    ((a (gen-render-vertex)) (b (gen-render-vertex)) (c (gen-render-vertex))
     (others (list (gen-render-vertex) :max-length 3))
     (thickness (gen-integer-in 1 12)) (joint (gen-member :miter :bevel :round))
     (cap (gen-member :butt :round :square)) (closed (gen-boolean)))
    (:suite :mcclim.properties.render :cost :heavy)
  (multiple-value-bind (image inside-p)
      (render-outline-image a b c others thickness joint cap closed)
    (render-check-pixels image inside-p (constantly nil))))

;;; How dark a partly covered pixel is

(defun render-covered-levels (distance-to-ink x y)
  "The levels of ink in a pixel, by a count of 256 places in it. DISTANCE-TO-INK gives
the distance from a place to the ink, or minus the distance to its edge."
  (flet ((distance (dx dy)
           (funcall distance-to-ink (+ x (float dx 1d0)) (+ y (float dy 1d0)))))
    (let ((center (distance 1/2 1/2)))
      (cond ((< center -0.71d0) 255)
            ((< 0.71d0 center) 0)
            (t (* 255/256
                  (loop for row below 16
                        sum (loop for column below 16
                                  count (minusp (distance (/ (+ column 1/2) 16)
                                                          (/ (+ row 1/2) 16)))))))))))

(defun render-segment-distance (points closed)
  "A function that gives the distance from a place to the lines through POINTS."
  (let ((segments (loop for (from to) on (if closed
                                             (append points (list (first points)))
                                             points)
                        when to
                          collect (loop for value in (append from to)
                                        collect (float value 1d0)))))
    (lambda (x y)
      (declare (type double-float x y))
      (loop for (x1 y1 x2 y2) of-type (double-float double-float double-float double-float)
              in segments
            for dx = (- x2 x1)
            for dy = (- y2 y1)
            for square = (+ (* dx dx) (* dy dy))
            for along = (if (zerop square)
                            0d0
                            (max 0d0 (min 1d0 (/ (+ (* dx (- x x1)) (* dy (- y y1))) square))))
            for px = (- x x1 (* along dx))
            for py = (- y y1 (* along dy))
            minimize (sqrt (the (double-float 0d0) (+ (* px px) (* py py))))))))

(defun render-upright-p (points closed)
  "Are the lines through POINTS all level or upright? Their edges are on whole pixels."
  (loop for ((x1 y1) to) on (if closed (append points (list (first points))) points)
        always (or (null to) (= x1 (first to)) (= y1 (second to)))))

;;; With round caps and joints, the ink of a slanted path is what lies within half the thickness of
;;; the line. The count of places is off by at most about 16 levels for each edge.
(defproperty render.ink-is-the-covered-area
    ((a (gen-render-vertex)) (b (gen-render-vertex))
     (others (list (gen-render-vertex) :max-length 4))
     (scale (gen-integer-in 1 3)) (thickness (gen-integer-in 1 9)) (closed (gen-boolean))
     (tolerance (gen-member 40)))
    (:suite :mcclim.properties.render :cost :heavy)
  (let* ((points (loop for (x y) in (list* a b others)
                       collect (list (+ 6 (* scale x)) (+ 6 (* scale y)))))
         (distance (render-segment-distance points closed))
         (half (/ thickness 2d0))
         (image (render-stroke-image
                 (lambda (stream line-style)
                   (draw-polygon* stream (apply #'append points)
                                  :closed closed :filled nil :line-style line-style))
                 :thickness thickness :joint-shape :round :cap-shape :round)))
    (when (render-upright-p points closed)
      (discard))
    (dotimes (y 44)
      (dotimes (x 44)
        (let ((levels (render-covered-levels (lambda (x y) (- (funcall distance x y) half))
                                             x y))
              (ink (- 255 (logand 255 (pixel image x y)))))
          (classify (cond ((zerop levels) :blank) ((= levels 255) :full) (t :partial)))
          (holds (<= (abs (- levels ink)) tolerance)
                 "~D levels at (~D ~D), not ~D" ink x y (round levels)))))))

(defun render-check-closed-outline (corners thickness joint)
  (let ((segments (loop for (from to) on (append corners (list (first corners)))
                        when to collect (list from to))))
    (render-check-pixels
     (render-stroke-image (lambda (stream line-style)
                            (draw-polygon* stream (apply #'append corners)
                                           :closed t :filled nil :line-style line-style))
                          :thickness thickness :joint-shape joint)
     (lambda (x y)
       (loop for (from to) in segments
               thereis (every (lambda (corner)
                                (render-inside-segment-p corner from to (/ thickness 2)))
                              (render-pixel-corners x y))))
     (constantly nil))))

(defproperty render.small-closed-outline-has-no-hole
    ((width (gen-integer-in 1 8)) (height (gen-integer-in 1 8)) (slant (gen-integer-in -3 3))
     (thickness (gen-integer-in 1 12)) (joint (gen-member :miter :bevel :round)))
    (:suite :mcclim.properties.render :cost :heavy)
  (render-check-closed-outline
   (loop for (x y) in (list (list 0 0) (list width 0)
                            (list (+ width slant) height) (list slant height))
         collect (list (+ x 28) (+ y 28)))
   thickness joint))

;;; Half the thickness fits into each side of these rectangles, but twice that does
;;; not, by at least two pixels. So the crossings at the corners use up every side.
(defproperty render.used-up-outline-has-no-hole
    ((side (gen-integer-in 4 8)) (longer (gen-integer-in 0 2)) (upright (gen-boolean))
     (excess (gen-integer-in 2 8)) (joint (gen-member :miter :bevel :round)))
    (:suite :mcclim.properties.render :cost :heavy)
  (let* ((other (+ side longer))
         (thickness (min (* 2 side) (+ other excess))))
    (multiple-value-bind (width height)
        (if upright (values side other) (values other side))
      (render-check-closed-outline
       (list (list 28 28) (list (+ 28 width) 28)
             (list (+ 28 width) (+ 28 height)) (list 28 (+ 28 height)))
       thickness joint))))

(defun render-odd-even-levels (points size)
  "The levels of ink of the pixels of a filled polygon, from 16 lines through each row."
  (let ((levels (make-array (list size size) :initial-element 0)))
    (dotimes (line (* 16 size) levels)
      (loop with y = (/ (+ line 1/2) 16)
            for (from to) on (sort (loop for ((x1 y1) (x2 y2))
                                           on (append points (list (first points)))
                                         while x2
                                         unless (eq (< y y1) (< y y2))
                                           collect (+ x1 (* (- x2 x1)
                                                            (/ (- y y1) (- y2 y1)))))
                                   #'<)
              by #'cddr
            do (loop for x from (floor from) below to
                     do (incf (aref levels (floor y) x)
                              (* 255/16 (- (min to (1+ x)) (max from x)))))))))

;;; The specification and Genera use the odd-even rule; see genera/joints.lisp.
(defproperty render.filled-polygon-is-odd-even
    ((a (gen-render-vertex)) (b (gen-render-vertex)) (c (gen-render-vertex))
     (others (list (gen-render-vertex) :max-length 4)) (scale (gen-integer-in 1 3))
     (tolerance (gen-member 40)))
    (:suite :mcclim.properties.render :cost :heavy)
  (let* ((points (loop for (x y) in (list* a b c others)
                       collect (list (+ 2 (* scale x)) (+ 2 (* scale y)))))
         (levels (render-odd-even-levels points 34))
         (image (with-raster-image (stream)
                  (draw-polygon* stream (apply #'append points) :filled t))))
    (dotimes (y 34)
      (dotimes (x 34)
        (let ((ink (- 255 (logand 255 (pixel image x y))))
              (expected (aref levels y x)))
          (holds (<= (abs (- expected ink)) tolerance)
                 "~D levels at (~D ~D), not ~D" ink x y (round expected)))))))

;;; Genera and X draw a miter down to 11 degrees; see genera/joints.lisp.
(defproperty render.miter-is-whole-or-a-bevel
    ((degrees (gen-integer-in 4 170)) (thickness (gen-integer-in 1 5)))
    (:suite :mcclim.properties.render :cost :heavy)
  (let* ((angle (* pi (/ degrees 360)))
         (dx (* 28 (cos angle)))
         (dy (* 28 (sin angle)))
         (half (/ thickness 2))
         (tip (if (< degrees 11) (* half (sin angle)) (/ half (sin angle))))
         (last nil)
         (bounds nil)
         (image (render-stroke-image
                 (lambda (stream line-style)
                   (flet ((draw (stream)
                            (draw-polygon* stream (list (- 32 dx) (- 32 dy) 32 32
                                                        (- 32 dx) (+ 32 dy))
                                           :closed nil :filled nil :line-style line-style)))
                     (setf bounds (bounding-rectangle-max-x
                                   (with-output-to-output-record (stream) (draw stream))))
                     (draw stream)))
                 :thickness thickness)))
    (classify (if (< degrees 11) :bevel :miter))
    (dotimes (x +canvas-size+)
      (dotimes (y +canvas-size+)
        (when (< (logand 255 (pixel image x y)) 255)
          (setf last x))))
    ;; The point of a sharp miter has too little ink to darken a pixel.
    (holds (<= (- tip 3) (- (1+ last) 32) (+ tip 1)) "the ink ends at ~D, the tip at ~D"
           (- last 31) tip)
    (holds (<= (+ 32 tip) (+ bounds 1/100)) "the record ends at ~D" bounds)))

(defun render-ellipse-points (cx cy rx slant ry count)
  (loop for index below count
        for angle = (/ (* 2 pi index) count)
        collect (list (+ cx (* rx (cos angle)) (* slant (sin angle)))
                      (+ cy (* ry (sin angle))))))

(defun render-distances-to-points (points x y)
  "The least distances from one of POINTS to the nearest and to the farthest place in a pixel."
  (let ((x (float x 1d0)) (y (float y 1d0)))
    (flet ((norm (dx dy)
             (declare (type double-float dx dy))
             (sqrt (the (double-float 0d0) (+ (* dx dx) (* dy dy))))))
      (declare (inline norm))
      (loop for (px py) of-type (double-float double-float) in points
            for left of-type double-float = (- px x)
            for top of-type double-float = (- py y)
            minimize (norm (- left (max 0d0 (min 1d0 left))) (- top (max 0d0 (min 1d0 top))))
              into nearest of-type double-float
            minimize (norm (max (abs left) (abs (- 1 left))) (max (abs top) (abs (- 1 top))))
              into farthest of-type double-float
            finally (return (values nearest farthest))))))

(defproperty render.ellipse-outline-is-an-even-band
    ((rx (gen-integer-in 1 24)) (ry (gen-integer-in 1 24)) (slant (gen-integer-in -6 6))
     (dx (gen-member 0 1/2 1/3)) (dy (gen-member 0 1/2 1/3)) (thickness (gen-integer-in 1 12))
     (joint (gen-member :miter :bevel :round)) (cap (gen-member :butt :round :square)))
    (:suite :mcclim.properties.render :cost :heavy)
  (let* ((cx (+ 32 dx)) (cy (+ 32 dy)) (half (/ thickness 2))
         (points (render-ellipse-points cx cy rx slant ry 400)))
    (render-check-pixels
     (render-stroke-image (lambda (stream line-style)
                            (draw-ellipse* stream cx cy rx 0 slant ry :filled nil
                                                                      :line-style line-style))
                          :thickness thickness :joint-shape joint :cap-shape cap)
     (lambda (x y)
       (<= (nth-value 1 (render-distances-to-points points x y)) (- half *render-margin*)))
     ;; The points are at most 0.4 apart, so half of that may be missing.
     (lambda (x y)
       (< (+ half 1/4) (render-distances-to-points points x y))))))

(defproperty render.ellipse-outline-moves-by-whole-pixels
    ((rx (gen-integer-in 1 20)) (ry (gen-integer-in 1 20)) (slant (gen-integer-in -6 6))
     (dx (gen-integer-in -4 4)) (dy (gen-integer-in -4 4)) (thickness (gen-integer-in 1 6))
     (joint (gen-member :miter :bevel :round)))
    (:suite :mcclim.properties.render :cost :heavy)
  (flet ((image (cx cy)
           (render-stroke-image
            (lambda (stream line-style)
              (draw-ellipse* stream cx cy rx 0 slant ry :filled nil :line-style line-style))
            :thickness thickness :joint-shape joint)))
    (let ((image (image 32 32))
          (moved (image (+ 32 dx) (+ 32 dy))))
      (loop for y from 4 below (- +canvas-size+ 4)
            do (loop for x from 4 below (- +canvas-size+ 4)
                     for before = (pixel image x y)
                     for after = (pixel moved (+ x dx) (+ y dy))
                     do (holds (<= (pixel-distance before after) 1)
                               "pixel (~D ~D) is #x~X, moved it is #x~X" x y before after))))))

;;; The rule of genera/half-edges and genera/even-strokes

(defun render-stroke-start (place thickness)
  "The first row or column of a stroke at PLACE."
  (- (floor (+ place 1/2)) (floor thickness 2)))

(defun render-upright-piece (level-p along across length thickness longer)
  "The columns and rows, the last ones left out, of a line. LONGER makes it longer at both ends by
half of its thickness."
  (let* ((start (if longer
                    (render-stroke-start along thickness)
                    (floor (+ along 1/2))))
         (end (if longer
                  (+ (render-stroke-start (+ along length) thickness) thickness)
                  (floor (+ along length 1/2))))
         (side (render-stroke-start across thickness)))
    (if level-p
        (list start side end (+ side thickness))
        (list side start (+ side thickness) end))))

(defproperty render.upright-strokes-have-whole-pixels
    ((kind (gen-member :level :upright :outline))
     (x (gen-integer-in 32 80)) (y (gen-integer-in 32 80))
     (width (gen-integer-in 8 100)) (height (gen-integer-in 8 100))
     (thickness (gen-member 1 2 3 4 5 6 7 1/4 3/2 5/2 7/2)) (cap (gen-member :butt :square))
     (joint (gen-member :miter :round :bevel :none)))
    (:suite :mcclim.properties.render)
  "Places and sizes are in quarters. The corners of an outline can be cut."
  (classify kind)
  (let* ((x (/ x 4)) (y (/ y 4)) (width (/ width 4)) (height (/ height 4))
         (whole (max 1 (round thickness)))
         (image (render-stroke-image
                 (lambda (stream line-style)
                   (ecase kind
                     (:level (draw-line* stream x y (+ x width) y :line-style line-style))
                     (:upright (draw-line* stream x y x (+ y height) :line-style line-style))
                     (:outline (draw-rectangle* stream x y (+ x width) (+ y height)
                                                :filled nil :line-style line-style))))
                 :thickness thickness :cap-shape cap :joint-shape joint))
         (longer (eq cap :square))
         (cut (and (eq kind :outline)
                   (or (and (eq joint :round) (< 3 whole))
                       (and (member joint '(:bevel :none)) (< 1 whole)))))
         (pieces (ecase kind
                   (:level (list (render-upright-piece t x y width whole longer)))
                   (:upright (list (render-upright-piece nil y x height whole longer)))
                   (:outline (list (render-upright-piece t x y width whole t)
                                   (render-upright-piece t x (+ y height) width whole t)
                                   (render-upright-piece nil y x height whole t)
                                   (render-upright-piece nil y (+ x width) height whole t))))))
    (flet ((corner-p (column row)
             (loop for (x1 y1 x2 y2) in pieces
                   for level-p = (< (- y2 y1) (- x2 x1))
                   for rows = (<= y1 row (1- y2))
                   for columns = (<= x1 column (1- x2))
                   count (and rows columns level-p) into level
                   count (and rows columns (not level-p)) into upright
                   finally (return (and (plusp level) (plusp upright))))))
      (dotimes (row +canvas-size+)
        (dotimes (column +canvas-size+)
          (let ((wanted (if (loop for (x1 y1 x2 y2) in pieces
                                    thereis (and (<= x1 column (1- x2)) (<= y1 row (1- y2))))
                            #xFF000000
                            #xFFFFFFFF))
                (found (pixel image column row)))
            (unless (and cut (= wanted #xFF000000) (corner-p column row))
              (holds (= wanted found) "~8,'0X instead of ~8,'0X at (~D ~D)"
                     found wanted column row))))))))

(defproperty render.open-corners-end-on-whole-pixels
    ((thickness (gen-integer-in 1 9)) (joint (gen-member :miter :round :bevel :none))
     (cap (gen-member :butt :no-end-point)))
    (:suite :mcclim.properties.render)
  "The two ends of an angle are cut off between two pixels."
  (let ((image (render-stroke-image
                (lambda (stream line-style)
                  (draw-polygon* stream '(12 12 40 12 40 40) :closed nil :filled nil
                                                             :line-style line-style))
                :thickness thickness :joint-shape joint :cap-shape cap)))
    (holds (equal '(#xFFFFFFFF #xFF000000 #xFF000000 #xFFFFFFFF)
                  (list (pixel image 11 12) (pixel image 12 12)
                        (pixel image 40 39) (pixel image 40 40))))))

(defproperty render.dashed-line-is-its-dashes
    ((pattern (list (tuple (gen-integer-in 1 8) (gen-integer-in 7 12))
                    :min-length 1 :max-length 2))
     (periods (gen-integer-in 1 3)) (extra (gen-integer-in 0 6)) (vertical (gen-boolean))
     (thickness (gen-integer-in 1 6)) (cap (gen-member :butt :round :square)))
    (:suite :mcclim.properties.render :cost :heavy)
  (let* ((lengths (apply #'append pattern))
         (length (+ extra (* periods (reduce #'+ lengths))))
         (dashes (loop with position = 0
                       for index from 0
                       for next = (+ position (nth (mod index (length lengths)) lengths))
                       while (< position length)
                       when (evenp index)
                         collect (list position (min next length))
                       do (setf position next))))
    (classify (if (zerop extra) :ends-with-a-gap :ends-with-a-dash))
    (flet ((image (lines &rest options)
             (apply #'render-stroke-image
                    (lambda (stream line-style)
                      (loop for (start end) in lines
                            do (if vertical
                                   (draw-line* stream 9 (+ 4 start) 9 (+ 4 end)
                                               :line-style line-style)
                                   (draw-line* stream (+ 4 start) 9 (+ 4 end) 9
                                               :line-style line-style))))
                    :thickness thickness :cap-shape cap options)))
      (holds (images-equal (image dashes)
                           (image (list (list 0 length)) :dashes lengths))))))

(defproperty render.image-has-the-requested-size
    ((operations (list (gen-draw-op) :min-length 1 :max-length 5))
     (width (frequency (1 :compute) (1 (gen-integer-in 1 80))))
     (height (frequency (1 :compute) (1 (gen-integer-in 1 80)))))
    (:suite :mcclim.properties.render :cost :heavy)
  (let* ((scene (list :scene operations nil nil))
         (image (render-scene scene :width width :height height))
         (fixed (render-scene scene :width 200 :height 200)))
    (classify (if (or (zerop (image-width image)) (zerop (image-height image)))
                  :nothing-visible
                  :visible))
    (when (integerp width)
      (holds (= width (image-width image))))
    (when (integerp height)
      (holds (= height (image-height image))))
    (dotimes (y (image-height fixed))
      (dotimes (x (image-width fixed))
        (cond ((and (< x (image-width image)) (< y (image-height image)))
               (holds (= (pixel fixed x y) (pixel image x y)) "at (~D ~D)" x y))
              ((and (or (eq width :compute) (< x width))
                    (or (eq height :compute) (< y height)))
               (holds (= #xFFFFFFFF (pixel fixed x y)) "(~D ~D) was cut off" x y)))))))

(defproperty render.empty-image-has-the-requested-size
    ((distance (gen-integer-in 1 10)) (side (gen-member :left :above))
     (size (gen-integer-in 1 80)))
    (:suite :mcclim.properties.render :cost :heavy)
  (flet ((image (x y width height)
           (render-scene `(:scene ((:draw-point (:point ,x ,y) (:rgb 0 0 0)
                                                (:line-style 1 :butt :miter nil)))
                                  nil nil)
                         :width width :height height)))
    (ecase side
      (:left (holds (= size (image-height (image (- distance) 0 :compute size)))))
      (:above (holds (= size (image-width (image 0 (- distance) size :compute))))))))


(defun render-eighths (count)
  (/ count 8))

(defun gen-render-extent (least)
  (generator (map #'render-eighths (gen-integer-in least 80))))

(defun gen-render-place ()
  (generator (map #'render-eighths (gen-integer-in 8 64))))

(defun render-ink-levels (size function)
  "A function that gives the level of ink of a pixel after FUNCTION drew on a stream."
  (let ((image (with-raster-image (stream :width size :height size)
                 (funcall function stream))))
    (lambda (x y) (- 255 (logand 255 (pixel image x y))))))

(defun render-rectangle-levels (kind offset x1 y1 x2 y2)
  "The levels of ink of a rectangle. A cleared one is cut out of black and inverted."
  (let* ((x1 (- x1 offset)) (y1 (- y1 offset)) (x2 (- x2 offset)) (y2 (- y2 offset))
         (levels (render-ink-levels
                  24 (lambda (stream)
                       (when (eq kind :clear)
                         (draw-rectangle* stream 0 0 24 24))
                       (with-translation (stream offset offset)
                         (ecase kind
                           (:rectangle (draw-rectangle* stream x1 y1 x2 y2))
                           (:rectangles (draw-rectangles* stream (list x1 y1 x2 y2)))
                           (:clear (medium-clear-area stream x1 y1 x2 y2))))))))
    (if (eq kind :clear)
        (lambda (x y) (- 255 (funcall levels x y)))
        levels)))

(defun render-check-rectangle (levels inside-p)
  (dotimes (y 24)
    (dotimes (x 24)
      (holds (= (if (funcall inside-p x y) 255 0) (funcall levels x y))
             "~D levels at (~D ~D)" (funcall levels x y) x y))))

(defproperty render.rectangle-is-its-pixel-centers
    ((kind (gen-member :rectangle :rectangles :clear))
     (offset (gen-member 0 1/8 1/2 7/8 3))
     (x (gen-render-place)) (y (gen-render-place))
     (width (gen-render-extent 1)) (height (gen-render-extent 1)))
    (:suite :mcclim.properties.render)
  (classify kind)
  (flet ((inside-p (start length index)
           (and (< start (+ index 1/2)) (<= (+ index 1/2) (+ start length)))))
    (render-check-rectangle
     (render-rectangle-levels kind offset x y (+ x width) (+ y height))
     (lambda (column row)
       (and (inside-p x width column) (inside-p y height row))))))

(defproperty render.rectangle-covers-the-pixels-of-its-polygon
    ((kind (gen-member :rectangle :rectangles :clear))
     (offset (gen-member 0 1/8 1/2 7/8 3))
     (x (gen-render-place)) (y (gen-render-place))
     (width (gen-render-extent 16)) (height (gen-render-extent 16)))
    (:suite :mcclim.properties.render)
  (let* ((x2 (+ x width)) (y2 (+ y height))
         (polygon (render-ink-levels
                   24 (lambda (stream)
                        (draw-polygon* stream (list x y x2 y x2 y2 x y2)))))
         (columns (loop for column below 24
                        collect (loop for row below 24
                                      maximize (funcall polygon column row))))
         (rows (loop for row below 24
                     collect (loop for column below 24
                                   maximize (funcall polygon column row)))))
    (classify (if (or (find 128 columns) (find 128 rows)) :edge-on-a-center :other))
    (flet ((inside-p (levels index)
             (let ((level (nth index levels)))
               (or (< 128 level)
                   (and (= level 128) (= index (position 0 levels :test #'< :from-end t)))))))
      (render-check-rectangle
       (render-rectangle-levels kind offset x y x2 y2)
       (lambda (column row)
         (and (inside-p columns column) (inside-p rows row)))))))

(defproperty render.pattern-shows-every-pixel-once
    ((x (gen-render-place)) (y (gen-render-place))
     (width (gen-integer-in 1 6)) (height (gen-integer-in 1 6)))
    (:suite :mcclim.properties.render)
  (let ((levels (render-ink-levels
                 24 (lambda (stream)
                      (draw-pattern* stream
                                     (make-pattern (make-array (list height width)
                                                               :initial-element 0)
                                                   (list +black+))
                                     x y)))))
    (render-check-rectangle
     levels
     (lambda (column row)
       (and (< -1 (- column (floor (+ x 1/2))) width)
            (< -1 (- row (floor (+ y 1/2))) height))))))

(defproperty render.text-moves-with-a-rectangle
    ((x (gen-render-place)) (y (gen-render-place)))
    (:suite :mcclim.properties.render)
  (flet ((text (x y)
           (render-ink-levels 32 (lambda (stream) (draw-text* stream "Wj" x (+ y 12))))))
    (let* ((rectangle (render-rectangle-levels :rectangle 0 x y (+ x 16) (+ y 16)))
           (left (position-if (lambda (column) (plusp (funcall rectangle column 12)))
                              (alexandria:iota 24)))
           (top (position-if (lambda (row) (plusp (funcall rectangle 12 row)))
                             (alexandria:iota 24)))
           (levels (text x y))
           (expected (text left top)))
      (classify (if (or (= 1/2 (mod x 1)) (= 1/2 (mod y 1))) :edge-on-a-center :other))
      (dotimes (row 32)
        (dotimes (column 32)
          (holds (= (funcall expected column row) (funcall levels column row))
                 "at (~D ~D)" column row))))))
