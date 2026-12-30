(cl:in-package #:clim-properties)

(define-planted-defect render.crossings-leave-the-segments
    (:suite :mcclim.properties.render :function mcclim-render::crossing-reach)
  (lambda (half angle)
    (declare (ignore angle))
    (- half half)))

(define-planted-defect render.crossings-lose-their-triangle
    (:suite :mcclim.properties.render :function mcclim-render::crossing-reach)
  (lambda (half angle)
    (* half (tan (/ angle 2)))))

(define-planted-defect render.whole-ellipse-is-open
    (:suite :mcclim.properties.render :function mcclim-render::ellipse-path)
  (lambda (&rest arguments)
    (let ((path (apply #'call-original arguments)))
      (setf (mcclim-render::path-closed path) nil)
      path)))

(define-planted-defect render.dash-after-the-end
    (:suite :mcclim.properties.render :function mcclim-render::dash-path)
  (lambda (path lengths)
    (let ((end (first (mcclim-render::path-reversed-points path))))
      (append (call-original path lengths)
              (list (mcclim-render::make-path (car end) (cdr end)))))))

(define-planted-defect render.empty-image-has-no-size
    (:suite :mcclim.properties.render :function mcclim-render:make-image)
  (lambda (width height)
    (if (or (zerop width) (zerop height))
        (call-original 0 0)
        (call-original width height))))

(define-planted-defect render.contours-are-drawn-one-by-one
    (:suite :mcclim.properties.render :function mcclim-render::map-contour-coverage)
  (lambda (contours &rest arguments)
    (loop for contour in contours
          for (a b c d) = (multiple-value-list
                           (apply #'call-original (list contour) arguments))
          when (< a c)
            minimize a into x1 and minimize b into y1
            and maximize c into x2 and maximize d into y2
          finally (return (values (or x1 0) (or y1 0) (or x2 0) (or y2 0))))))

(define-planted-defect render.miters-are-cut-off
    (:suite :mcclim.properties.render :function mcclim-render::outer-joint-points)
  (lambda (corner in half angle joint)
    (if (and (eq joint :miter) (< 2.6 angle))
        '()
        (call-original corner in half angle joint))))

(define-planted-defect render.polygons-count-every-winding
    (:suite :mcclim.properties.render :function mcclim-render::fill-paths)
  (lambda (image design paths transformation clipping-region)
    (mcclim-render::draw-contours image design
                                  (mapcar #'mcclim-render::path-reversed-points paths)
                                  mcclim-render::+non-zero+ transformation
                                  clipping-region)))

(define-planted-defect render.rectangles-are-rounded-outwards
    (:suite :mcclim.properties.render :function mcclim-render::rectangle-pixels)
  (lambda (x1 y1 x2 y2)
    (values (floor x1) (floor y1) (ceiling x2) (ceiling y2))))

(define-planted-defect render.clearing-ignores-the-transformation
    (:suite :mcclim.properties.render
     :method (medium-clear-area (mcclim-render:render-medium-mixin t t t t)))
  (lambda (medium x1 y1 x2 y2)
    (with-identity-transformation (medium)
      (call-original medium x1 y1 x2 y2))))

(define-planted-defect render.glyphs-are-placed-further-right
    (:suite :mcclim.properties.render :function mcclim-render::draw-glyphs/fast)
  (lambda (font glyph-codes length medium x &rest arguments)
    (apply #'call-original font glyph-codes length medium (+ x 1/4) arguments)))

;;; Text pixel by pixel, the changes that a window copies, and the price of text

(define-planted-defect render.glyphs-ignore-a-round-clip
    (:suite :mcclim.properties.render :function mcclim-render::fill-image-mask)
  (lambda (pixels ink x1 y1 x2 y2 clip &rest stencil)
    (apply #'call-original pixels ink x1 y1 x2 y2
           (if (rectanglep clip) clip (bounding-rectangle clip))
           stencil)))

(define-planted-defect render.changes-above-the-bound-are-lost
    (:suite :mcclim.properties.render
     :method (mcclim-render::note-image-change
              (mcclim-render:flushed-image-mirror-mixin t t t t)))
  (lambda (mirror x1 y1 x2 y2)
    (when (< (slot-value mirror 'mcclim-render::change-count)
             mcclim-render::*most-image-changes*)
      (call-original mirror x1 y1 x2 y2))))

(define-planted-defect render.text-is-noted-at-its-origin
    (:suite :mcclim.properties.render :function mcclim-render::soft-render-composite-glyphs)
  (lambda (target x y &rest arguments)
    (apply #'call-original target x y arguments)
    (when (typep target 'mcclim-render:flushed-image-mirror-mixin)
      (setf (slot-value target 'mcclim-render::change-count) 0)
      (mcclim-render::note-image-change target 0 -20 40 5))))

(define-planted-defect render.every-glyph-adds-to-a-region
    (:suite :mcclim.properties.render :function mcclim-render::fill-image-mask)
  (let ((region +nowhere+))
    (lambda (pixels ink x1 y1 x2 y2 &rest arguments)
      (setf region (region-union region (make-rectangle* x1 y1 x2 y2)))
      (apply #'call-original pixels ink x1 y1 x2 y2 arguments))))

(define-planted-defect render.clearing-is-not-noted
    (:suite :mcclim.properties.render :function mcclim-render::%clear-image)
  (lambda (mirror x1 y1 x2 y2 ink clip)
    (mcclim-render::clear-image (pattern-array (mcclim-render:image-mirror-image mirror))
                                ink x1 y1 x2 y2 clip)))

(define-planted-defect render.whole-edges-become-ratios
    (:suite :mcclim.properties.render :function mcclim-render::first-pixel)
  (lambda (edge)
    (values (floor (+ edge 1/2)))))

(define-planted-defect render.opaque-pixels-are-blended-roughly
    (:suite :mcclim.properties.render :function mcclim-render::fill-image-mask)
  (lambda (pixels ink x1 y1 x2 y2 clip stencil dx dy)
    (let ((rough (alexandria:copy-array stencil)))
      (dotimes (index (array-total-size rough))
        (setf (ldb (byte 1 0) (row-major-aref rough index)) 0))
      (call-original pixels ink x1 y1 x2 y2 clip rough dx dy))))

(define-planted-defect render.paths-are-noted-without-their-last-column
    (:suite :mcclim.properties.render :function mcclim-render::map-contour-coverage)
  (lambda (&rest arguments)
    (multiple-value-bind (x1 y1 x2 y2) (apply #'call-original arguments)
      (values x1 y1 (max x1 (1- x2)) y2))))

(define-planted-defect render.paths-are-noted-as-the-whole-clip
    (:suite :mcclim.properties.render :function mcclim-render::map-contour-coverage)
  (lambda (&rest arguments)
    (apply #'call-original arguments)
    (values-list (subseq arguments 3 7))))

(define-planted-defect render.a-tab-is-drawn-like-a-space
    (:suite :mcclim.properties.render
     :method (climb:medium-draw-text* :around (climi::multiline-medium-mixin t t t t t t t t t t)))
  (lambda (medium string &rest arguments)
    (apply #'call-original medium (substitute #\Space #\Tab (string string)) arguments)))

(define-planted-defect render.all-text-takes-the-detour
    (:suite :mcclim.properties.render :function climi::one-piece-of-text-p)
  (lambda (string start end)
    (and end (call-original string start end))))

(define-planted-defect render.upright-strokes-are-smooth
    (:suite :mcclim.properties.render :function mcclim-render::upright-path-p)
  (constantly nil))

(define-planted-defect render.ends-of-cut-lines-stay
    (:suite :mcclim.properties.render :function mcclim-render::draw-back-ends)
  (lambda (path distance)
    (declare (ignore distance))
    path))

(define-planted-defect render.each-line-finds-its-own-direction
    (:suite :mcclim.properties.render :function climi::draw-multiline-text)
  (lambda (draw &rest arguments)
    (apply #'call-original
           (lambda (string x y start end align-x align-y toward-x toward-y)
             (flet ((near (place toward)
                      (+ place (- (climi::round-coordinate (+ place (/ (- toward place) 1000)))
                                  (climi::round-coordinate place)))))
               (funcall draw string x y start end align-x align-y
                        (near x toward-x) (near y toward-y))))
           arguments)))

(define-planted-defect render.text-turns-with-the-coordinates
    (:suite :mcclim.properties.render :function climi::text-target)
  (lambda (medium x y toward-x toward-y transform-glyphs)
    (declare (ignore medium transform-glyphs))
    (values (or toward-x (1+ x)) (or toward-y y))))

(define-planted-defect render.towards-is-ignored
    (:suite :mcclim.properties.render :function climi::toward-or-towards)
  (lambda (toward towards)
    (declare (ignore towards))
    toward))

(define-planted-defect render.pieces-of-a-text-stand-one-pixel-off
    (:suite :mcclim.properties.render :function climi::draw-multiline-text)
  (lambda (draw &rest arguments)
    (apply #'call-original
           (lambda (string x y start end align-x align-y toward-x toward-y)
             (funcall draw string (1+ x) y start end align-x align-y (1+ toward-x) toward-y))
           arguments)))

(define-planted-defect render.a-character-behind-the-last-range-is-empty
    (:suite :mcclim.properties.render :function mcclim-truetype::font-has-character-p)
  (constantly t))
