(cl:in-package #:clim-properties)

(define-planted-defect drawing.rectangle-shifted
    (:suite :mcclim.properties.drawing
     :method (medium-draw-rectangle* (mcclim-render:render-medium-mixin t t t t t)))
  (lambda (medium x1 y1 x2 y2 filled)
    (call-original medium (+ x1 3) y1 (+ x2 3) y2 filled)))

(define-planted-defect drawing.clip-ignored
    (:suite :mcclim.properties.drawing
     :method (climi::invoke-with-clipping-region (medium t t)))
  (lambda (medium continuation region)
    (declare (ignore region))
    (funcall continuation medium)))

(define-planted-defect drawing.ink-not-restored
    (:suite :mcclim.properties.drawing :function climi::do-graphics-with-options-internal)
  (lambda (medium function &rest options &key ink &allow-other-keys)
    (multiple-value-prog1 (apply #'call-original medium function options)
      (when ink
        (setf (medium-ink medium) ink)))))

(define-planted-defect drawing.members-of-a-union-are-drawn-alone
    (:suite :mcclim.properties.drawing
     :method (climi::medium-draw-areas* (mcclim-render:render-medium-mixin t)))
  (lambda (medium areas)
    (dolist (area areas)
      (draw-design medium area))))

(define-planted-defect drawing.outlines-of-a-union-are-not-aligned
    (:suite :mcclim.properties.drawing :function mcclim-render::aligned-contours)
  (lambda (contour)
    (list contour)))

(define-planted-defect drawing.close-colors-are-one-object
    (:suite :mcclim.properties.drawing :function make-rgb-color)
  (let ((colors (make-hash-table :test #'equal)))
    (lambda (&rest components)
      (values (alexandria:ensure-gethash (mapcar #'climi::color-octet components) colors
                                         (apply #'call-original components))))))

(define-planted-defect drawing.pixels-are-truncated
    (:suite :mcclim.properties.drawing :function climi::color-octet)
  (lambda (value)
    (values (truncate (* 255 value)))))

(define-planted-defect drawing.nulls-are-filled-from-the-default
    (:suite :mcclim.properties.drawing :function climi::do-graphics-with-options-internal)
  (lambda (medium function &rest options &key text-style &allow-other-keys)
    (if text-style
        (apply #'call-original medium function
               :text-style (merge-text-styles text-style (medium-merged-text-style medium))
               options)
        (apply #'call-original medium function options))))

(define-planted-defect drawing.assigned-transformation-leaks
    (:suite :mcclim.properties.drawing :function climi::do-graphics-with-options-internal)
  (lambda (medium function &rest options &key transformation &allow-other-keys)
    (let ((left nil))
      (multiple-value-prog1
          (apply #'call-original medium
                 (lambda (medium)
                   (multiple-value-prog1 (funcall function medium)
                     (setf left (medium-transformation medium))))
                 options)
        (when (and left (null transformation))
          (setf (medium-transformation medium) left))))))

(define-planted-defect drawing.default-text-style-is-ignored
    (:suite :mcclim.properties.drawing :method (medium-merged-text-style (medium)))
  (lambda (medium)
    (medium-text-style medium)))

(define-planted-defect drawing.oval-too-long
    (:suite :mcclim.properties.drawing :function draw-oval*)
  (lambda (medium x y x-radius y-radius &rest options)
    (let ((end (min x-radius y-radius)))
      (apply #'call-original medium x y
             (if (< y-radius x-radius) (+ x-radius end) x-radius)
             (if (< x-radius y-radius) (+ y-radius end) y-radius)
             options))))

(define-planted-defect drawing.arrow-from-point-to-point-is-turned
    (:suite :mcclim.properties.drawing :function draw-arrow)
  (lambda (sheet from to &rest options)
    (apply #'call-original sheet to from options)))

(define-planted-defect drawing.oval-at-point-is-turned
    (:suite :mcclim.properties.drawing :function draw-oval)
  (lambda (sheet center x-radius y-radius &rest options)
    (apply #'call-original sheet center y-radius x-radius options)))

(define-planted-defect drawing.arrow-has-its-head-at-the-start
    (:suite :mcclim.properties.drawing :function draw-arrow*)
  (lambda (sheet x1 y1 x2 y2 &rest options &key from-head (to-head t) &allow-other-keys)
    (apply #'call-original sheet x1 y1 x2 y2 :from-head to-head :to-head from-head options)))

(define-planted-defect drawing.arrow-overshoots
    (:suite :mcclim.properties.drawing :function draw-arrow*)
  (lambda (sheet x1 y1 x2 y2 &rest options)
    (apply #'call-original sheet x1 y1 (+ x2 (* 1/2 (- x2 x1))) (+ y2 (* 1/2 (- y2 y1)))
           options)))

(define-planted-defect drawing.short-arrow-is-always-filled
    (:suite :mcclim.properties.drawing :function draw-arrow*)
  (lambda (sheet x1 y1 x2 y2 &rest options &key &allow-other-keys)
    (apply #'call-original sheet x1 y1 x2 y2 :head-filled t options)))

(define-planted-defect drawing.short-arrow-does-not-reach-its-ends
    (:suite :mcclim.properties.drawing :function draw-arrow*)
  (lambda (sheet x1 y1 x2 y2 &rest options)
    (apply #'call-original sheet (+ x1 (* 1/10 (- x2 x1))) (+ y1 (* 1/10 (- y2 y1)))
           (- x2 (* 1/10 (- x2 x1))) (- y2 (* 1/10 (- y2 y1))) options)))

(define-planted-defect drawing.arrow-heads-grow-with-the-line
    (:suite :mcclim.properties.drawing :function draw-arrow*)
  (lambda (sheet x1 y1 x2 y2 &rest options
           &key (head-width 5) (line-thickness 1) &allow-other-keys)
    (apply #'call-original sheet x1 y1 x2 y2 :head-width (+ head-width (* 3 line-thickness))
           options)))

(define-planted-defect drawing.painters-order-reversed
    (:suite :mcclim.properties.drawing :function draw-scene)
  (lambda (stream scene)
    (destructuring-bind (operations &rest others) (rest scene)
      (call-original stream (list* :scene (reverse operations) others)))))

(define-planted-defect drawing.stroke-too-thick
    (:suite :mcclim.properties.drawing :function mcclim-render::stroke-contours)
  (lambda (path thickness joint cap)
    (call-original path (+ 4 thickness) joint cap)))

(define-planted-defect drawing.over-swaps-colors
    (:suite :mcclim.properties.drawing
     :method (compose-over (climi::uniform-compositum climi::uniform-compositum)))
  (lambda (foreground background)
    (call-original background foreground)))

(define-planted-defect drawing.text-measured-short
    (:suite :mcclim.properties.drawing
     :method (climb:text-size (mcclim-truetype:ttf-medium-mixin t)))
  (lambda (medium string &rest options)
    (destructuring-bind (width height x y baseline)
        (multiple-value-list (apply #'call-original medium string options))
      (values width height (if (> (length string) 2) (- x 4) x) y baseline))))

(define-planted-defect drawing.device-units-called-normal
    (:suite :mcclim.properties.drawing :function climi::line-style-in-device-units)
  (lambda (line-style medium)
    (let ((style (call-original line-style medium)))
      (make-line-style :unit :normal
                       :thickness (line-style-thickness style)
                       :dashes (line-style-dashes style)
                       :joint-shape (line-style-joint-shape style)
                       :cap-shape (line-style-cap-shape style)))))

(define-planted-defect drawing.foreign-glyphs-measured-narrow
    (:suite :mcclim.properties.drawing
     :method (clim-postscript-font:foreign-character-metrics (clim-pdf::pdf-medium t t)))
  (lambda (medium font-info char)
    (alexandria:when-let ((metrics (call-original medium font-info char)))
      (make-instance 'clim-postscript-font:char-metrics
                     :width (/ (clim-postscript-font::char-width metrics) 2)
                     :ascent (clim-postscript-font::char-ascent metrics)
                     :descent (clim-postscript-font::char-descent metrics)
                     :xmin (clim-postscript-font::char-xmin metrics)
                     :xmax (clim-postscript-font::char-xmax metrics)))))

(define-planted-defect drawing.translucent-ink-is-not-drawn
    (:suite :mcclim.properties.drawing
     :method (medium-draw-line* :around (climi::basic-medium t t t t)))
  (lambda (medium x1 y1 x2 y2)
    (when (typep (medium-ink medium) '(or color climi::pattern))
      (call-original medium x1 y1 x2 y2))))

(define-planted-defect drawing.transparent-ink-is-drawn
    (:suite :mcclim.properties.drawing
     :method (medium-draw-rectangle* :around (climi::basic-medium t t t t t)))
  (lambda (medium x1 y1 x2 y2 filled)
    (climi::letf (((medium-ink medium) (if (eq (medium-ink medium) +transparent-ink+)
                                           (compose-in +black+ (make-opacity 1/255))
                                           (medium-ink medium))))
      (call-original medium x1 y1 x2 y2 filled))))

(define-planted-defect drawing.curves-are-as-flat-as-an-area
    (:suite :mcclim.properties.drawing :function climi::polygonalize-bezigon)
  (lambda (coordinates &key tolerance)
    (declare (ignore tolerance))
    (drawing-curve-lines
     coordinates
     (lambda (x y x1 y1 x2 y2)
       (<= (abs (- (* (- x x1) (- y2 y1)) (* (- y y1) (- x2 x1)))) 10)))))

(define-planted-defect drawing.curves-in-double-floats
    (:suite :mcclim.properties.drawing :function climi::polygonalize-bezigon)
  (lambda (coordinates &rest options)
    (apply #'call-original (map 'list (lambda (number) (coerce number 'double-float)) coordinates)
           options)))

(defun draw-curve-with-lines (medium coordinates closed filled)
  (medium-draw-polygon* medium (climi::polygonalize-bezigon coordinates) closed filled))

(define-planted-defect drawing.curves-are-lines-in-postscript
    (:suite :mcclim.properties.drawing
     :method (climi::medium-draw-bezigon* (clim-postscript::postscript-medium t t t)))
  #'draw-curve-with-lines)

(define-planted-defect drawing.curves-are-lines-in-pdf
    (:suite :mcclim.properties.drawing
     :method (climi::medium-draw-bezigon* (clim-pdf::pdf-medium t t t)))
  #'draw-curve-with-lines)

(define-planted-defect drawing.composed-regions-forget-the-clip
    (:suite :mcclim.properties.drawing
     :method (draw-design (t climi::standard-region-complement)))
  (lambda (medium design &rest options)
    (apply #'call-original medium design
           (alexandria:remove-from-plist options :clipping-region))))

(define-planted-defect drawing.arc-design-is-drawn-whole
    (:suite :mcclim.properties.drawing :method (draw-design (t elliptical-arc)))
  (lambda (medium arc &rest options)
    (multiple-value-bind (cx cy) (ellipse-center-point* arc)
      (multiple-value-bind (r1dx r1dy r2dx r2dy) (ellipse-radii arc)
        (apply #'call-original medium (make-elliptical-arc* cx cy r1dx r1dy r2dx r2dy) options)))))

(define-planted-defect drawing.polyline-design-is-closed
    (:suite :mcclim.properties.drawing :method (draw-design (t polyline)))
  (lambda (medium polyline &rest options)
    (apply #'call-original medium (make-polyline (polygon-points polyline) :closed t) options)))

(define-planted-defect drawing.bezigon-design-has-straight-edges
    (:suite :mcclim.properties.drawing :method (draw-design (t climi::bezigon)))
  (lambda (medium bezigon &rest options)
    (apply #'draw-polygon medium (climi::bezigon-points bezigon) options)))

(define-planted-defect drawing.bezier-path-design-is-closed
    (:suite :mcclim.properties.drawing :method (draw-design (t climi::polybezier)))
  (lambda (medium path &rest options)
    (apply #'draw-polygon medium (climi::bezigon-points path) :filled nil options)))

(define-planted-defect drawing.outside-of-a-mask-is-its-inside
    (:suite :mcclim.properties.drawing :method (draw-design (t climi::out-compositum)))
  (lambda (medium design &rest options)
    (apply #'draw-design medium (compose-in (climi::compositum-ink design)
                                            (climi::compositum-mask design))
           options)))

(define-planted-defect drawing.record-is-cut-before-it-moves
    (:suite :mcclim.properties.drawing :method (draw-design (t climi::basic-output-record)))
  (lambda (medium record &rest options)
    (apply #'invoke-with-drawing-options medium
           (lambda (medium) (replay-output-record record medium))
           options)))

(define-planted-defect drawing.record-as-ink-begins-at-the-origin
    (:suite :mcclim.properties.drawing :function climi::draw-output-record-picture)
  (lambda (record)
    (transformed-design-design (call-original record))))

(define-planted-defect drawing.curves-on-a-line-end-at-their-last-point
    (:suite :mcclim.properties.drawing :function climi::polygonalize-bezigon)
  (lambda (coordinates &key (tolerance climi::*curve-tolerance*))
    (drawing-curve-lines
     coordinates
     (lambda (x y x1 y1 x2 y2)
       (<= (expt (- (* (- x x1) (- y2 y1)) (* (- y y1) (- x2 x1))) 2)
           (* (expt (* 4/3 tolerance) 2) (+ (expt (- x2 x1) 2) (expt (- y2 y1) 2))))))))

(define-planted-defect drawing.ellipses-have-long-sides
    (:suite :mcclim.properties.drawing :function climi::polygonalize-ellipse*)
  (lambda (cx cy a b theta start end filled &key tolerance)
    (declare (ignore tolerance))
    (call-original cx cy a b theta start end filled :tolerance (/ 25/2 (max a b)))))

(define-planted-defect drawing.bitmaps-begin-with-the-highest-bit
    (:suite :mcclim.properties.drawing :function climi::write-xbm)
  (lambda (array stream)
    (destructuring-bind (height width) (array-dimensions array)
      (let ((mirrored (make-array (list height width) :initial-element 0)))
        (dotimes (y height)
          (dotimes (x width)
            (let ((other (+ (* 8 (floor x 8)) (- 7 (mod x 8)))))
              (when (< other width)
                (setf (aref mirrored y other) (aref array y x))))))
        (call-original mirrored stream)))))

(define-planted-defect drawing.pictures-are-written-opaque
    (:suite :mcclim.properties.drawing :function climi::convert-to-opticl-img)
  (lambda (array)
    (let ((image (call-original array)))
      (dotimes (y (array-dimension image 0) image)
        (dotimes (x (array-dimension image 1))
          (setf (aref image y x 3) 255))))))

(define-planted-defect drawing.pixmaps-lose-low-bits-of-colors
    (:suite :mcclim.properties.drawing :function climi::xpm-color-name)
  (lambda (ink)
    (let ((name (call-original ink)))
      (if (string= name "None")
          name
          (format nil "#~C~C~C" (char name 1) (char name 5) (char name 9))))))

(define-planted-defect drawing.pictures-get-the-size-that-the-file-names
    (:suite :mcclim.properties.drawing :function climi::check-picture-size)
  (lambda (width height least-length length)
    (declare (ignore width height least-length length))
    nil))

(define-planted-defect drawing.broken-picture-without-a-cause
    (:suite :mcclim.properties.drawing :function climi::unreadable-bitmap-file)
  (lambda (pathname cause)
    (declare (ignore pathname cause))
    (error 'unsupported-bitmap-format)))

(define-planted-defect drawing.design.a-record-gives-its-text-a-target
    (:suite :mcclim.properties.drawing :function draw-text*)
  (lambda (sheet string x y &rest options &key toward-x toward-y transform-glyphs
                                          &allow-other-keys)
    (multiple-value-bind (toward-x toward-y)
        (climi::text-target sheet x y toward-x toward-y transform-glyphs)
      (apply #'call-original sheet string x y
             :toward-x toward-x :toward-y toward-y options))))

(define-planted-defect drawing.record.any-target-is-the-same
    (:suite :mcclim.properties.drawing :function climi::same-target-coordinate-p)
  (lambda (coordinate other)
    (declare (ignore coordinate other))
    t))

(define-planted-defect drawing.record.turned-text-has-the-size-of-level-text
    (:suite :mcclim.properties.drawing :function climi::draw-text-transformation*)
  (lambda (&rest arguments)
    (multiple-value-bind (x y) (transform-position (apply #'call-original arguments) 0 0)
      (make-translation-transformation x y))))
