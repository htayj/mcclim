(in-package #:mcclim-render)

(defclass render-medium-mixin (ttf-medium-mixin basic-medium)
  ((%buffer% ;; stores the drawn string glyph ids.
    :initform (make-array 1024
                          :element-type 'mcclim-truetype::glyph-code
                          :adjustable nil
                          :fill-pointer nil)
    :accessor render-medium-%buffer%
    :type (simple-array mcclim-truetype::glyph-code))))

(defun glyph-codes-buffer (medium length)
  (let ((buffer (render-medium-%buffer% medium)))
    (when (< (length (the (simple-array mcclim-truetype::glyph-code)
                          (render-medium-%buffer% medium)))
             length)
      (setf buffer (make-array length
                               :element-type 'mcclim-truetype::glyph-code
                               :adjustable nil :fill-pointer nil)
            (render-medium-%buffer% medium) buffer))
    buffer))

(defun %medium-stroke-paths (medium paths)
  (when-let ((mirror (medium-drawable medium)))
    (%stroke-paths medium mirror paths
                   (medium-line-style medium)
                   (medium-device-transformation medium)
                   (medium-device-region medium)
                   (transform-region (medium-native-transformation medium)
                                     (medium-ink medium)))))

(defvar *collect-contour* nil
  "A function that takes the outline of a shape in the coordinates of the mirrored sheet when a
medium would fill the shape, or NIL. The transformation of the medium is the identity then.")

(defun %medium-fill-paths (medium paths)
  (if *collect-contour*
      (dolist (path paths)
        (funcall *collect-contour* (path-reversed-points path)))
      (when-let ((mirror (medium-drawable medium)))
        (%fill-paths mirror paths
                     (medium-device-transformation medium)
                     (medium-device-region medium)
                     (transform-region (medium-native-transformation medium)
                                       (medium-ink medium))))))

(defun %medium-draw-image (target source x y width height to-x to-y)
  (%draw-image target source
               (climi::round-coordinate x) (climi::round-coordinate y)
               (climi::round-coordinate width) (climi::round-coordinate height)
               (climi::round-coordinate to-x) (climi::round-coordinate to-y)))

(defun rectangle-contour (medium x1 y1 x2 y2)
  "The outline of the pixels of a rectangle, in the coordinates of the mirrored sheet."
  (let ((transformation (medium-native-transformation medium)))
    (flet ((corner (x y)
             (multiple-value-call #'path-point (untransform-position transformation x y))))
      (multiple-value-bind (x1 y1 x2 y2) (rectangle-pixels x1 y1 x2 y2)
        (list (corner x1 y1) (corner x2 y1) (corner x2 y2) (corner x1 y2))))))

(defun %medium-fill-image (medium x1 y1 x2 y2)
  (if *collect-contour*
      (funcall *collect-contour* (rectangle-contour medium x1 y1 x2 y2))
      (when-let ((mirror (medium-drawable medium)))
        (%fill-image mirror x1 y1 x2 y2
                     (transform-region (medium-native-transformation medium)
                                       (medium-ink medium))
                     (medium-device-region medium)))))

;;; standard medium protocol

(defmethod medium-miter-limit ((medium render-medium-mixin))
  +miter-limit+)

(defmethod medium-clear-area ((medium render-medium-mixin) x1 y1 x2 y2)
  (when-let ((mirror (medium-drawable medium)))
    (climi::with-transformed-positions* ((medium-device-transformation medium) x1 y1 x2 y2)
      (when (< x2 x1) (rotatef x2 x1))
      (when (< y2 y1) (rotatef y2 y1))
      (%clear-image mirror x1 y1 x2 y2
                    (medium-background medium) (medium-device-region medium)))))

(defun rectangle-path (transformation x1 y1 x2 y2)
  "The outline of the rectangle from X1 Y1 to X2 Y2, which are its least and its greatest
coordinates. An upright one starts at its upper left corner in the window and goes to the right,
whatever TRANSFORMATION does, since its dashes start there."
  (multiple-value-bind (mxx mxy myx myy) (climi::get-transformation transformation)
    (let* ((upright (rectilinear-transformation-p transformation))
           (turned (and upright (zerop mxx))))
      (when (and upright (minusp (if turned myx mxx)))
        (rotatef x1 x2))
      (when (and upright (minusp (if turned mxy myy)))
        (rotatef y1 y2))
      (let ((path (make-path x1 y1)))
        (if turned
            (line-to path x1 y2)
            (line-to path x2 y1))
        (line-to path x2 y2)
        (if turned
            (line-to path x2 y1)
            (line-to path x1 y2))
        (close-path path)
        path))))

(defmethod medium-draw-rectangle* ((medium render-medium-mixin) x1 y1 x2 y2 filled)
  (let ((transformation (medium-device-transformation medium)))
    (if (and filled (rectilinear-transformation-p transformation))
        (climi::with-transformed-positions* (transformation x1 y1 x2 y2)
          (when (< x2 x1) (rotatef x2 x1))
          (when (< y2 y1) (rotatef y2 y1))
          (%medium-fill-image medium x1 y1 x2 y2))
        (let ((path (rectangle-path transformation x1 y1 x2 y2)))
          (if filled
              (%medium-fill-paths medium (list path))
              (%medium-stroke-paths medium (list path)))))))

(defmethod medium-draw-polygon* ((medium render-medium-mixin) coord-seq closed filled)
  (let ((x (elt coord-seq 0))
        (y (elt coord-seq 1)))
    (let ((path (make-path x y)))
      (do ((v 2 (+ 2 v)))
          ((>= v (length coord-seq)))
        (let ((x (elt coord-seq v))
              (y (elt coord-seq (1+ v))))
          (line-to path x y)))
      (when closed
        (close-path path))
      (if filled
          (%medium-fill-paths medium (list path))
          (%medium-stroke-paths medium (list path))))))

(defmethod climi::medium-draw-areas* ((medium render-medium-mixin) areas)
  (when-let ((mirror (medium-drawable medium)))
    (let ((contours '()))
      (let ((*collect-contour* (lambda (contour) (push contour contours))))
        (dolist (area areas)
          (draw-design medium area)))
      (%fill-areas mirror contours
                   (medium-native-transformation medium)
                   (medium-device-region medium)
                   (transform-region (medium-native-transformation medium)
                                     (medium-ink medium))))))

(defmethod medium-draw-line* ((medium render-medium-mixin) x1 y1 x2 y2)
  (let ((path (make-path x1 y1)))
    (line-to path x2 y2)
    (%medium-stroke-paths medium (list path))))

(defmethod medium-draw-point* ((medium render-medium-mixin) x y)
  (let* ((line-style (medium-line-style medium))
         (thickness (line-style-effective-thickness line-style medium))
         (radius (max 1 (/ thickness 2)))
         (path (ellipse-path x y radius radius 0 0 (* 2 pi))))
    (%medium-fill-paths medium (list path))))

(defun arc-path (transformation cx cy rx ry theta start-angle end-angle)
  "The outline of an ellipse or of an arc of it. In the window it runs clockwise, from END-ANGLE to
START-ANGLE, whatever TRANSFORMATION does, since its dashes start there."
  (let* ((extent (- end-angle start-angle))
         (whole (<= (- (* 2 pi) 1d-9) extent))
         (start (- (if (and whole (not (translation-transformation-p transformation)))
                       (multiple-value-bind (dx dy)
                           (untransform-distance transformation
                                                 (cos end-angle) (- (sin end-angle)))
                         (atan dy dx))
                       (- (* 2 pi) end-angle))
                   theta))
         (path (ellipse-arc cx cy rx ry theta start (+ start extent))))
    (when (reflection-transformation-p transformation)
      (let ((points (path-reversed-points path)))
        (setf (path-reversed-points path)
              (if (path-closed path)
                  (append (reverse (butlast points)) (last points))
                  (reverse points)))))
    path))

(defmethod medium-draw-ellipse* ((medium render-medium-mixin) center-x center-y
                                 radius-1-dx radius-1-dy
                                 radius-2-dx radius-2-dy
                                 start-angle end-angle filled
                                 &aux (el (make-ellipse*
                                           center-x center-y
                                           radius-1-dx radius-1-dy
                                           radius-2-dx radius-2-dy
                                           :start-angle start-angle
                                           :end-angle end-angle)))
  (when (region-equal el +nowhere+)
    (return-from medium-draw-ellipse*))
  (multiple-value-bind (cx cy hx hy theta)
      (climi::ellipse-simplified-representation el)
    (declare (ignorable cx cy))
    (let ((path (arc-path (if filled
                              +identity-transformation+
                              (medium-device-transformation medium))
                          center-x center-y hx hy theta start-angle end-angle)))
      (when (and filled (not (path-closed path)))
        (line-to path center-x center-y))
      (if filled
          (%medium-fill-paths medium (list path))
          (%medium-stroke-paths medium (list path))))))


(deftype index () `(integer 0 #.array-dimension-limit))

(defun soft-render-composite-glyphs
    (target x y ink clip direction font glyph-codes length)
  (with-image-locked (target)
    (when-let ((image (image-mirror-image target)))
      (loop
        with pixels = (pattern-array image)
        with xmin fixnum = most-positive-fixnum
        with ymin fixnum = most-positive-fixnum
        with xmax fixnum = most-negative-fixnum
        with ymax fixnum = most-negative-fixnum
        for id fixnum from 0 below length
        for code = (aref glyph-codes id)
        ;; compute coordinates
        for x0 fixnum = x then (+ x0 (glyph-info-advance-dx info))
        for y0 fixnum = y then (+ y0 (glyph-info-advance-dy info))
        for info = (font-glyph-info font code direction)
        for glyf = (glyph-info-pixarray info)
        do (let* ((x1 (- x0 (glyph-info-origin-x info)))
                  (y1 (- y0 (glyph-info-origin-y info)))
                  (x2 (+ x1 (array-dimension glyf 1)))
                  (y2 (+ y1 (array-dimension glyf 0))))
             (fill-image-mask pixels ink x1 y1 x2 y2 clip glyf (- 0 x1) (- 0 y1))
             (minf xmin x1)
             (minf ymin y1)
             (maxf xmax x2)
             (maxf ymax y2))
        finally (note-image-change target xmin ymin xmax ymax)))))

(defun draw-glyphs/fast (font glyph-codes length
                         medium x y transformation direction)
  (declare (optimize (speed 3))
           (type index length))
  (when-let ((mirror (medium-drawable medium)))
    (let ((ink (medium-ink medium))
          (clip (medium-device-region medium)))
      (climi::with-transformed-position (transformation x y)
        (setf x (first-pixel x)
              y (first-pixel y))
        (soft-render-composite-glyphs
         mirror x y ink clip direction font glyph-codes length)))))

;;; This is conceptually ~similar to what medium-xrender does.
(defun draw-glyphs/ugly (font glyph-codes length
                         medium x y transformation direction
                         xmin ymin xmax ymax)
  (declare (optimize (speed 3))
           (type index length))
  (let* ((width (- xmax xmin))
         (height (- ymax ymin))
         (x0 (- x xmin))
         (y0 (- y ymin))
         (pixmap
           (with-output-to-pixmap (new-medium medium :width width :height height)
             (draw-glyphs/fast font glyph-codes length
                               new-medium x0 y0 +identity-transformation+ direction)))
         (design (image-mirror-image pixmap))
         (transf (compose-translation-with-transformation transformation xmin ymin))
         (pattern (transform-region transf design)))
    ;; TRANSFORMATION leads to the pixels of the mirror, and DRAW-DESIGN applies the
    ;; native transformation of the medium itself.
    (draw-design medium (untransform-region (medium-native-transformation medium) pattern))))

(defmethod medium-draw-text* ((medium render-medium-mixin) string x y
                              start end
                              align-x align-y
                              toward-x toward-y transform-glyphs)
  (if (null end)
      (setf end (length string))
      (minf end (length string)))
  (unless (medium-drawable medium)
    (return-from medium-draw-text*))
  (let* ((port (port medium))
         (text-style (medium-merged-text-style medium))
         (font (text-style-mapping port text-style))
         (glyph-ids (glyph-codes-buffer medium (- end start)))
         (direction (medium-line-direction medium))
         (transformation (mcclim-truetype:text-transformation
                          medium x y toward-x toward-y
                          direction transform-glyphs)))
    (fill-glyph-indexes medium font string start end glyph-ids)
    (multiple-value-bind (x y xmin ymin xmax ymax)
        (font-prepare-glyphs medium font string start end align-x align-y)
      (with-identity-transformation (medium)
        (if (translation-transformation-p transformation)
            (draw-glyphs/fast font glyph-ids (- end start)
                              medium x y transformation direction)
            (draw-glyphs/ugly font glyph-ids (- end start)
                              medium x y transformation direction
                              xmin ymin xmax ymax))))))
