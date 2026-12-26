(cl:in-package #:clim-properties)

;;; Clipping

(defun drawing-check-clipped (plain clipped classifiers band)
  "CLIPPED is PLAIN inside all regions of CLASSIFIERS and untouched outside one."
  (do-drawing-pixels (x y plain)
    (let ((classes (loop for classifier in classifiers
                         collect (drawing-pixel-class classifier x y band))))
      (cond ((member :out classes)
             (holds (= *drawing-background* (pixel clipped x y))
                    "pixel (~D ~D) is outside the clipping region" x y))
            ((member :edge classes))
            (t
             (classify :inside)
             (holds (= (pixel plain x y) (pixel clipped x y))
                    "pixel (~D ~D) is inside the clipping region" x y))))))

(defun drawing-check-clip (scene clip band)
  (drawing-check-clipped
   (render-scene scene)
   (with-raster-image (stream)
     (with-drawing-options (stream :clipping-region (realize clip))
       (draw-scene stream scene)))
   (list (drawing-region-classifier clip))
   band))

(defun gen-drawing-plain-scene (&optional (max-others 5))
  (generator (map (lambda (operations) (list :scene operations nil nil))
                  (gen-drawing-operations #'gen-draw-op max-others))))

(defproperty drawing.clip.rectangles
    ((scene (gen-drawing-plain-scene)) (clip (gen-drawing-clip)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-clip scene clip 1))

(defproperty drawing.clip.integer-edges-are-exact
    ((scene (gen-drawing-plain-scene)) (clip (gen-drawing-clip)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-clip scene clip 0))

(defproperty drawing.clip.other-areas
    ((scene (gen-drawing-plain-scene)) (clip (gen-drawing-area)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-discarding-divisions
    (drawing-check-clip scene clip 1)))

(defproperty drawing.clip.polygons-signal-nothing ((clip (gen-canvas-polygon)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (with-raster-image (stream)
    (with-drawing-options (stream :clipping-region (make-rectangle* 0 0 +canvas-size+
                                                                    +canvas-size+))
      (draw-rectangle* stream 0 0 +canvas-size+ +canvas-size+
                       :clipping-region (realize clip)))))

(defproperty drawing.clip.nested-clips-intersect
    ((scene (gen-drawing-plain-scene)) (outer (gen-drawing-clip)) (inner (gen-drawing-clip)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (drawing-check-clipped
   (render-scene scene)
   (with-raster-image (stream)
     (with-drawing-options (stream :clipping-region (realize outer))
       (with-drawing-options (stream :clipping-region (realize inner))
         (draw-scene stream scene))))
   (list (drawing-region-classifier outer) (drawing-region-classifier inner))
   1))

(defun drawing-moved-classifier (classifier dx dy)
  (lambda (left top right bottom)
    (funcall classifier (- left dx) (- top dy) (- right dx) (- bottom dy))))

(defproperty drawing.clip.uses-the-new-transformation
    ((scene (gen-drawing-plain-scene)) (clip (gen-drawing-clip))
     (dx (gen-drawing-offset)) (dy (gen-drawing-offset))
     (order (gen-member :clip-first :transformation-first)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (let* ((region (realize clip))
         (translation (make-translation-transformation dx dy))
         (options (if (eq order :clip-first)
                      (list :clipping-region region :transformation translation)
                      (list :transformation translation :clipping-region region))))
    (drawing-check-clipped
     (with-raster-image (stream)
       (with-drawing-options (stream :transformation translation)
         (draw-scene stream scene)))
     (with-raster-image (stream)
       (apply #'invoke-with-drawing-options stream
              (lambda (medium)
                (declare (ignore medium))
                (draw-scene stream scene))
              options))
     (list (drawing-moved-classifier (drawing-region-classifier clip) dx dy))
     1)))

;;; Binding and restoring

(define-descriptor :drawing-options (ink line-style text-style transformation clip)
  :valid (and (or (null ink) (ink-descriptor-p ink))
              (or (null line-style) (descriptor-kind-p line-style :line-style))
              (or (null text-style) (descriptor-kind-p text-style :text-style))
              (or (null transformation) (descriptor-kind-p transformation :tr))
              (or (null clip) (descriptor-kind-p clip :rect :rectangle-set)))
  :realize (append (when ink (list :ink (realize ink)))
                   (when line-style (list :line-style (realize line-style)))
                   (when text-style (list :text-style (realize text-style)))
                   (when transformation (list :transformation (realize transformation)))
                   (when clip (list :clipping-region (realize clip)))))

(defun gen-drawing-options ()
  (generator
   (tuple :drawing-options
          (frequency (1 nil) (2 (gen-ink)) (1 (gen-translucent-ink)))
          (frequency (1 nil) (2 (gen-line-style)))
          (frequency (1 nil) (2 (gen-text-style)))
          (frequency (1 nil) (2 (gen-drawing-rectilinear-transformation)))
          (frequency (1 nil) (2 (gen-drawing-clip))))))

(defun drawing-state (medium)
  (list (medium-ink medium) (medium-line-style medium) (medium-text-style medium)
        (medium-transformation medium) (medium-clipping-region medium)))

(defun drawing-check-state (expected medium)
  (destructuring-bind (ink line-style text-style transformation clip) expected
    (holds (eq ink (medium-ink medium)))
    (holds (climi::line-style-equalp line-style (medium-line-style medium)))
    (holds (climi::text-style-equalp text-style (medium-text-style medium)))
    (holds (transformation-equal transformation (medium-transformation medium)))
    (holds (region-equal clip (medium-clipping-region medium)))))

(defun drawing-call-with-options (medium options function)
  "Call FUNCTION inside one WITH-DRAWING-OPTIONS for each of OPTIONS."
  (if (null options)
      (funcall function)
      (apply #'invoke-with-drawing-options medium
             (lambda (inner)
               (declare (ignore inner))
               (drawing-call-with-options medium (rest options) function))
             (realize (first options)))))

(defproperty drawing.options.are-restored
    ((outer (gen-drawing-options)) (options (list (gen-drawing-options) :max-length 4))
     (exit (gen-member :normal :throw :error)))
    (:suite :mcclim.properties.drawing :cost :stateful)
  (classify exit)
  (with-raster-image (stream :width 8 :height 8)
    (drawing-call-with-options
     stream (list outer)
     (lambda ()
       (let ((before (drawing-state stream)))
         (catch 'leave
           (handler-case
               (drawing-call-with-options
                stream options
                (lambda ()
                  (ecase exit
                    (:normal)
                    (:throw (throw 'leave nil))
                    (:error (error "Leaving.")))))
             (simple-error ())))
         (drawing-check-state before stream))))))

(defproperty drawing.options.are-bound
    ((outer (gen-drawing-options)) (inner (gen-drawing-options)))
    (:suite :mcclim.properties.drawing)
  (with-raster-image (stream :width 8 :height 8)
    (drawing-call-with-options
     stream (list outer)
     (lambda ()
       (destructuring-bind (old-ink old-line-style old-text-style old-transformation old-clip)
           (drawing-state stream)
         (destructuring-bind (&key (ink old-ink) (line-style old-line-style)
                                (text-style old-text-style)
                                (transformation +identity-transformation+)
                                clipping-region)
             (realize inner)
           (drawing-call-with-options
            stream (list inner)
            (lambda ()
              (let ((bound (medium-ink stream)))
                (holds (or (eq ink bound)
                           (equal (multiple-value-list (climi::color-rgba ink))
                                  (multiple-value-list (climi::color-rgba bound))))))
              (let ((bound (medium-line-style stream)))
                (holds (= (line-style-thickness line-style) (line-style-thickness bound)))
                (holds (eq (line-style-cap-shape line-style) (line-style-cap-shape bound)))
                (holds (eq (line-style-joint-shape line-style)
                           (line-style-joint-shape bound)))
                (holds (equalp (line-style-dashes line-style) (line-style-dashes bound))))
              (holds (climi::text-style-equalp
                      (merge-text-styles text-style old-text-style)
                      (medium-text-style stream)))
              (holds (transformation-equal
                      (compose-transformations old-transformation transformation)
                      (medium-transformation stream)))
              (let ((old (transform-region old-transformation old-clip))
                    (bound (transform-region (medium-transformation stream)
                                             (medium-clipping-region stream))))
                (holds (region-equal
                        (if clipping-region
                            (region-intersection
                             old (transform-region (medium-transformation stream)
                                                   clipping-region))
                            old)
                        bound)))))))))))

(defproperty drawing.options.suboptions-override
    ((style (gen-line-style)) (current (gen-line-style)) (given (gen-boolean))
     (thickness (frequency (1 nil) (1 (gen-integer-in 1 6))))
     (cap (gen-member nil :butt :square :round))
     (joint (gen-member nil :miter :bevel :round))
     (dashes (gen-member :absent nil t)))
    (:suite :mcclim.properties.drawing)
  (with-raster-image (stream :width 8 :height 8)
    (with-drawing-options (stream :line-style (realize current))
      (let ((base (realize (if given style current))))
        (apply #'invoke-with-drawing-options stream
               (lambda (medium)
                 (declare (ignore medium))
                 (let ((bound (medium-line-style stream)))
                   (holds (= (or thickness (line-style-thickness base))
                             (line-style-thickness bound)))
                   (holds (eq (or cap (line-style-cap-shape base))
                              (line-style-cap-shape bound)))
                   (holds (eq (or joint (line-style-joint-shape base))
                              (line-style-joint-shape bound)))
                   (holds (equalp (if (eq dashes :absent) (line-style-dashes base) dashes)
                                  (line-style-dashes bound)))))
               (append (when given (list :line-style (realize style)))
                       (when thickness (list :line-thickness thickness))
                       (when cap (list :line-cap-shape cap))
                       (when joint (list :line-joint-shape joint))
                       (unless (eq dashes :absent) (list :line-dashes dashes))))))))

(defproperty drawing.options.text-style-merges-with-the-current-one
    ((family (gen-member nil :fix :serif :sans-serif)) (face (gen-member nil :roman :bold))
     (size (frequency (1 nil) (1 (gen-integer-in 8 20)) (1 (gen-member :smaller :larger))))
     (current-face (gen-member nil :roman :italic))
     (current-size (gen-member nil :small 12)))
    (:suite :mcclim.properties.drawing)
  (with-raster-image (stream :width 8 :height 8)
    (let ((current (make-text-style nil current-face current-size))
          (style (make-text-style family face size)))
      (setf (medium-text-style stream) current)
      (with-drawing-options (stream :text-style style)
        (holds (equal (multiple-value-list
                       (text-style-components (merge-text-styles style current)))
                      (multiple-value-list
                       (text-style-components (medium-text-style stream)))))
        (unless (or size current-size)
          (holds (null (text-style-size (medium-text-style stream)))))))))

(defmacro drawing-check-setf-undone ((stream options reader value) &body checks)
  "Bind a component, assign VALUE to it inside and run CHECKS outside, with the
value from before in the variable BEFORE and the one from after in AFTER."
  `(with-raster-image (,stream :width 8 :height 8)
     (let ((before (,reader ,stream)))
       (with-drawing-options (,stream ,@options)
         (setf (,reader ,stream) ,value))
       (let ((after (,reader ,stream)))
         ,@checks))))

(defproperty drawing.options.assigned-ink-is-undone
    ((bound (gen-ink)) (assigned (gen-ink)))
    (:suite :mcclim.properties.drawing)
  (with-raster-image (stream :width 8 :height 8)
    (setf (medium-ink stream) (realize '(:rgb 0 0 0)))
    (with-drawing-options (stream :ink (realize bound))
      (setf (medium-ink stream) (realize assigned))
      (holds (clime:design-equalp (realize assigned) (medium-ink stream))))
    (holds (clime:design-equalp (realize '(:rgb 0 0 0)) (medium-ink stream)))))

(defproperty drawing.options.assigned-line-style-is-undone
    ((bound (gen-line-style)) (assigned (gen-line-style)))
    (:suite :mcclim.properties.drawing)
  (drawing-check-setf-undone (stream (:line-style (realize bound))
                              medium-line-style (realize assigned))
    (holds (climi::line-style-equalp before after))))

(defproperty drawing.options.assigned-text-style-is-undone
    ((bound (frequency (1 (gen-text-style)) (1 nil))) (assigned (gen-text-style)))
    (:suite :mcclim.properties.drawing)
  (drawing-check-setf-undone (stream (:text-style (if bound
                                                      (realize bound)
                                                      (medium-text-style stream)))
                              medium-text-style (realize assigned))
    (holds (climi::text-style-equalp before after))))

(defproperty drawing.options.assigned-transformation-is-undone
    ((bound (frequency (1 (gen-translation)) (1 (map (constantly '(:tr 1 0 0 1 0 0))
                                                     (gen-boolean)))))
     (assigned (gen-translation)))
    (:suite :mcclim.properties.drawing)
  (drawing-check-setf-undone (stream (:transformation (realize bound))
                              medium-transformation (realize assigned))
    (holds (transformation-equal before after))))

(defproperty drawing.options.assigned-clip-is-undone
    ((outer (gen-canvas-rectangle)) (bound (gen-canvas-rectangle))
     (assigned (gen-canvas-rectangle)))
    (:suite :mcclim.properties.drawing)
  (with-raster-image (stream :width 8 :height 8)
    (with-drawing-options (stream :clipping-region (realize outer))
      (let ((before (medium-clipping-region stream)))
        (with-drawing-options (stream :clipping-region (realize bound))
          (setf (medium-clipping-region stream) (realize assigned)))
        (holds (region-equal before (medium-clipping-region stream)))))))

(defproperty drawing.options.every-assignment-is-undone
    ((outer (gen-drawing-options)) (given (gen-drawing-options))
     (assigned (gen-drawing-options)) (record (gen-boolean)) (draw (gen-boolean))
     (exit (gen-member :normal :throw)))
    (:suite :mcclim.properties.drawing)
  (classify (if (every #'null (rest given)) :no-options :options))
  (with-raster-image (stream :width 8 :height 8)
    (with-output-recording-options (stream :record record :draw draw)
      (drawing-call-with-options
       stream (list outer)
       (lambda ()
         (let ((before (drawing-state stream)))
           (catch 'leave
             (drawing-call-with-options
              stream (list given)
              (lambda ()
                (destructuring-bind (&key ink line-style text-style transformation
                                     clipping-region)
                    (realize assigned)
                  (when ink (setf (medium-ink stream) ink))
                  (when line-style (setf (medium-line-style stream) line-style))
                  (when text-style (setf (medium-text-style stream) text-style))
                  (when transformation (setf (medium-transformation stream) transformation))
                  (when clipping-region
                    (setf (medium-clipping-region stream) clipping-region)))
                (when (eq exit :throw)
                  (throw 'leave nil)))))
           (drawing-check-state before stream)))))))

(defproperty drawing.options.text-style-is-completed-by-the-default-of-the-medium
    ((default (gen-text-style)) (family (gen-member nil :fix :serif :sans-serif))
     (face (gen-member nil :roman :bold)) (size (gen-member nil 14 :smaller :larger))
     (record (gen-boolean)))
    (:suite :mcclim.properties.drawing :cost :heavy)
  (let* ((default (realize default))
         (partial (make-text-style family face size))
         (whole (merge-text-styles partial default))
         (nulls (make-text-style nil nil nil)))
    (flet ((written (text-style)
             (let* ((measures '())
                    (image (with-raster-image (stream)
                             (setf (medium-default-text-style stream) default
                                   (medium-text-style stream) nulls)
                             (with-output-recording-options (stream :record record)
                               (with-drawing-options (stream :text-style text-style)
                                 (draw-text* stream "Mq" 4 24)
                                 (setf (stream-cursor-position stream) (values 4 30))
                                 (write-string "il" stream)
                                 (let ((current (medium-text-style stream)))
                                   (setf measures
                                         (list (stream-string-width stream "Mq")
                                               (multiple-value-list (text-size stream "Mq"))
                                               (text-style-height current stream)
                                               (text-style-ascent current stream)
                                               (multiple-value-list
                                                (stream-cursor-position stream))))))))))
               (values image measures))))
      (multiple-value-bind (partial-image partial-measures) (written partial)
        (multiple-value-bind (whole-image whole-measures) (written whole)
          (holds (equalp whole-measures partial-measures))
          (holds (zerop (image-diff-count whole-image partial-image))))))))

(defproperty drawing.options.text-size-uses-the-current-text-style
    ((text-style (gen-text-style)) (record (gen-boolean)))
    (:suite :mcclim.properties.drawing)
  (let ((text-style (realize text-style)))
    (with-raster-image (stream)
      (with-output-recording-options (stream :record record)
        (holds (equalp (multiple-value-list (text-size stream "Mq" :text-style text-style))
                       (with-drawing-options (stream :text-style text-style)
                         (multiple-value-list (text-size stream "Mq")))))))))
