;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 2017 by Cyrus Harmon <cyrus@bobobeach.com>
;;;
;;; ---------------------------------------------------------------------------
;;;

(in-package #:clim-pdf)

(defun put-outline (outline closed)
  (trace-outline outline closed
                 #'pdf:move-to #'pdf:line-to #'pdf:bezier-to #'pdf:close-path))

(defun pdf-clip (cell)
  (loop for (kind . outlines) in cell
        do (when (eq kind :outside)
             (put-outline *page-outline* t))
           (dolist (outline outlines)
             (put-outline outline t))
           (if (eq kind :nonzero)
               (pdf:clip-path)
               (pdf:even-odd-clip-path))
           (pdf:end-path-no-op)))

(defmacro with-pdf-drawing ((medium extent &rest kinds) &body body)
  "Evaluate BODY in each part of the clipping region of MEDIUM with the graphics
state KINDS set. EXTENT returns the values of *DRAWING-EXTENT*."
  (alexandria:with-gensyms (cell)
    (alexandria:once-only (medium)
      `(let ((*drawing-extent* (lambda () ,extent)))
         (dolist (,cell (medium-clipping-cells ,medium))
           (pdf:with-saved-state
             (pdf-clip ,cell)
             (pdf-actualize-graphics-state ,medium ,@kinds)
             ,@body))))))

(defmethod medium-draw-line* ((medium pdf-medium) x1 y1 x2 y2)
  (medium-draw-lines* medium (list x1 y1 x2 y2)))

(defmethod medium-draw-lines* ((medium pdf-medium) coord-seq)
  (let ((tr (medium-device-transformation medium)))
    (with-pdf-drawing (medium (points-extent medium coord-seq) :line-style :color)
      (map-repeated-sequence 'nil 4
                             (lambda (x1 y1 x2 y2)
                               (with-transformed-position (tr x1 y1)
                                 (with-transformed-position (tr x2 y2)
                                   (pdf:move-to x1 y1)
                                   (pdf:line-to x2 y2)
                                   (pdf:stroke))))
                             coord-seq))))

(defmethod medium-draw-point* ((medium pdf-medium) x y)
  (medium-draw-points* medium (list x y)))

(defmethod medium-draw-points* ((medium pdf-medium) coord-seq)
  (let ((tr (medium-device-transformation medium))
        (radius (/ (medium-line-thickness medium) 2)))
    (with-pdf-drawing (medium (points-extent medium coord-seq) :color)
      (map-repeated-sequence 'nil 2
                             (lambda (x y)
                               (with-transformed-position (tr x y)
                                 (pdf:circle x y radius)
                                 (pdf:fill-path)))
                             coord-seq))))

(defun draw-outline (medium outline closed filled)
  (let ((outline (transform-outline (medium-device-transformation medium) outline)))
    (with-pdf-drawing (medium
                       (values (outline-coordinates outline)
                               (if filled 0 (stroke-distance medium)))
                       :line-style :color)
      (put-outline outline closed)
      (if filled
          (pdf:even-odd-fill)
          (pdf:stroke)))))

(defmethod medium-draw-polygon* ((medium pdf-medium) coord-seq closed filled)
  (draw-outline medium (make-outline 2 (coerce coord-seq 'list) nil) closed filled))

(defmethod medium-draw-rectangle* ((medium pdf-medium) x1 y1 x2 y2 filled)
  (medium-draw-rectangles* medium (list x1 y1 x2 y2) filled))

(defmethod medium-draw-rectangles* ((medium pdf-medium) position-seq filled)
  (let ((tr (medium-device-transformation medium)))
    (with-pdf-drawing (medium (points-extent medium position-seq) :line-style :color)
      (map-repeated-sequence 'nil 4
                             (lambda (x1 y1 x2 y2)
                               (with-transformed-position (tr x1 y1)
                                 (with-transformed-position (tr x2 y2)
                                   (pdf:rectangle x1 y1 (- x2 x1) (- y2 y1))
                                   (if filled
                                       (pdf:fill-path)
                                       (pdf:stroke)))))
                             position-seq))))

(defmethod medium-draw-ellipse* ((medium pdf-medium) center-x center-y
                                 radius1-dx radius1-dy radius2-dx radius2-dy
                                 start-angle end-angle filled)
  (let ((outline (ellipse-outline center-x center-y
                                  radius1-dx radius1-dy radius2-dx radius2-dy
                                  start-angle end-angle filled)))
    (when outline
      (draw-outline medium outline
                    (<= (* 2 pi) (abs (- end-angle start-angle)))
                    filled))))

(defmethod text-size ((medium pdf-medium) string
                      &key text-style (start 0) end)
  (when (characterp string) (setq string (string string)))
  (unless end (setq end (length string)))
  (let* ((font-name (text-style-mapping (port medium)
                                        (merge-text-styles text-style
                                                           (medium-merged-text-style medium))))
         (size (clim-postscript-font:font-name-size font-name))
         (metrics-key (clim-postscript-font:font-name-metrics-key font-name)))
    (clim-postscript-font:text-size-in-font metrics-key size
                                            string start end)))

(defun medium-font (medium)
  (text-style-mapping (port medium) (medium-merged-text-style medium)))

(defmethod medium-draw-text* ((medium pdf-medium) string x y
                              start end
                              align-x align-y
                              toward-x toward-y transform-glyphs)
  (setf string (clim-postscript-font:representable-string medium (subseq (string string) start end)
                                     (medium-font medium)))
  (with-pdf-drawing (medium
                     (text-extent medium string x y toward-x toward-y transform-glyphs)
                     :color)
    (pdf:in-text-mode
      (pdf-actualize-graphics-state medium :text-style)
      (multiple-value-bind (total-width total-height
                            final-x final-y baseline)
          (let* ((font-name (medium-font medium))
                 (font (clim-postscript-font:font-name-metrics-key font-name))
                 (size (clim-postscript-font:font-name-size font-name)))
            (clim-postscript-font:text-size-in-font font size string 0 nil))
        (declare (ignore final-x final-y))
        (multiple-value-bind (mxx mxy myx myy tx ty)
            (climi::get-transformation
             ;; PDF backend can't change the text direction.
             (compose-transformations
              (medium-native-transformation medium)
              (draw-text-transformation* medium x y toward-x toward-y transform-glyphs)))
          (pdf:set-transform-matrix mxx mxy myx myy tx ty))
        (let ((x (ecase align-x
                   (:baseline 0)
                   (:left 0)
                   (:center (- (/ total-width 2)))
                   (:right (- total-width))))
              (y (ecase align-y
                   (:baseline 0)
                   (:top baseline)
                   (:center (- (- (/ total-height 2) baseline)))
                   (:bottom (- (- total-height baseline))))))
          (pdf:set-text-matrix 1 0 0 -1 x y)
          (pdf:draw-text string))))))

;;; Graphics state

(defgeneric pdf-set-graphics-state (medium kind))

(defun pdf-actualize-graphics-state (medium &rest kinds)
  "Sets the graphics parameters named in KINDS."
  (dolist (kind kinds)
    (pdf-set-graphics-state medium kind)))

;;; Line style
(defconstant +pdf-line-joints+ '(:miter 0
                                 :round 1
                                 :bevel 2
                                 :none 2))

(defconstant +pdf-line-caps+ '(:butt 0
                               :round 1
                               :square 2 ; extended butt caps
                               :No-end-point 0))

(defmethod line-style-effective-thickness (line-style (medium pdf-medium))
  (* (line-style-thickness line-style)
     (line-style-scale line-style medium)))

(defun medium-line-thickness (medium)
  (line-style-effective-thickness (medium-line-style medium) medium))

(defmethod line-style-effective-dashes (line-style (medium pdf-medium))
  (let ((dashes (line-style-dashes line-style))
        (scale (line-style-scale line-style medium)))
    (map 'list (lambda (length) (coerce (* scale length) 'single-float))
         (if (eq dashes t) '(3 3) dashes))))

(defmethod pdf-set-graphics-state (medium (kind (eql :line-style)))
  (let ((line-style (medium-line-style medium)))
    (pdf:set-line-width (line-style-effective-thickness line-style medium))
    (pdf:set-line-join (getf +pdf-line-joints+
                             (line-style-joint-shape line-style)))
    (pdf:set-line-cap (getf +pdf-line-caps+
                            (line-style-cap-shape line-style)))
    (pdf:set-miter-limit (miter-limit medium))
    (pdf:set-dash-pattern (line-style-effective-dashes line-style medium) 0)))

;;; Color

(defun hexadecimal-samples (array function)
  "The values of FUNCTION for the elements of ARRAY as ASCIIHexDecode data."
  (with-output-to-string (stream)
    (dotimes (index (array-total-size array))
      (format stream "~{~2,'0X~}~@[~%~]"
              (funcall function (row-major-aref array index))
              (zerop (mod (1+ index) 32))))
    (write-char #\> stream)))

(defun make-picture-image (array)
  (destructuring-bind (height width) (array-dimensions array)
    (flet ((image (color-space function)
             (make-instance 'pdf:image :width width :height height
                                       :color-space color-space :no-compression t
                                       :bits (hexadecimal-samples array function)))
           (alpha (value)
             (ldb (byte 8 24) value)))
      (let ((image (image "DeviceRGB"
                          (lambda (value)
                            (subseq (multiple-value-list (argb-components value)) 0 3)))))
        (unless (loop for index below (array-total-size array)
                      always (= 255 (alpha (row-major-aref array index))))
          (pdf::add-dict-value (pdf::content image) "/SMask"
                               (image "DeviceGray" (alexandria:compose #'list #'alpha))))
        image))))

(defun make-pattern-color (medium array x y)
  "Add a tiling pattern that paints ARRAY to the page and return its name."
  (flet ((dictionary (&rest values)
           (make-instance 'pdf::dictionary :dict-values values)))
    (destructuring-bind (height width) (array-dimensions array)
      (let* ((name (pdf::gen-name "/Pattern"))
             (image (make-picture-image array))
             (resources (pdf::resources pdf:*page*))
             (patterns (or (pdf::get-dict-value resources "/Pattern")
                           (let ((dictionary (dictionary)))
                             (pdf::add-dict-value resources "/Pattern" dictionary)
                             dictionary)))
             (matrix (multiple-value-bind (mxx mxy myx myy tx ty)
                         (climi::get-transformation (picture-transformation medium x y height))
                       (vector mxx myx mxy myy tx ty))))
        (pdf::add-dict-value
         patterns name
         (make-instance
          'pdf::indirect-object
          :content
          (make-instance
           'pdf::pdf-stream
           :no-compression t
           :content (format nil "~D 0 0 ~D 0 0 cm ~A Do" width height (pdf::name image))
           :dict-values `(("/Type" . "/Pattern") ("/PatternType" . 1)
                          ("/PaintType" . 1) ("/TilingType" . 1)
                          ("/BBox" . ,(vector 0 0 width height))
                          ("/XStep" . ,width) ("/YStep" . ,height)
                          ("/Matrix" . ,matrix)
                          ("/Resources"
                           . ,(dictionary (cons "/XObject"
                                                (dictionary (cons (pdf::name image) image)))))))))
        name))))

(defun set-uniform-color (red green blue)
  (pdf:set-rgb-fill red green blue)
  (pdf:set-rgb-stroke red green blue))

(defmethod pdf-set-graphics-state (medium (kind (eql :color)))
  (let ((ink (resolve-ink (medium-ink medium))))
    (cond ((climi::flipping-ink-p ink)
           (multiple-value-bind (r1 g1 b1)
               (uniform-ink-values (resolve-ink (climi::flipping-ink-design1 ink)))
             (multiple-value-bind (r2 g2 b2)
                 (uniform-ink-values (resolve-ink (climi::flipping-ink-design2 ink)))
               (pdf:set-transparency 1.0 :difference)
               (set-uniform-color (abs (- r1 r2)) (abs (- g1 g2)) (abs (- b1 b2))))))
          ((uniform-ink-p ink)
           (multiple-value-bind (red green blue alpha) (uniform-ink-values ink)
             (set-uniform-color red green blue)
             (when (< alpha 1)
               (pdf:set-transparency (float alpha 1.0)))))
          (t
           (multiple-value-bind (array x y) (ink-picture medium ink)
             (when array
               (format pdf::*page-stream* "/Pattern cs ~A scn /Pattern CS ~:*~A SCN~%"
                       (make-pattern-color medium array x y))))))))

(defun %font-name-pdf-name (font-name)
  (etypecase font-name
    (clim-postscript-font:postscript-device-font-name
     (let ((font-info (clim-postscript-font:get-font-info font-name)))
       (unless font-info
         (error "Unknown font: ~S" font-info))
       (clim-postscript-font:font-info-name font-info)))
    (clim-postscript-font:postscript-font-name
     (clim-postscript-font:font-name-name font-name))))

(defmethod pdf-set-graphics-state (medium (kind (eql :text-style)))
  (let* ((font-name (medium-font medium))
         (font (%font-name-pdf-name font-name))
         (size (clim-postscript-font:font-name-size font-name)))
    (pushnew font (slot-value (medium-sheet medium) 'document-fonts)
             :test #'string=)
    (let ((font (pdf:get-font font)))
      (pdf:set-font font size))))
