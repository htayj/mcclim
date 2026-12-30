(cl:in-package #:clim-properties)

;;; Text pixel by pixel. The reference applies the definitions of the inks, the clipping
;;; region and the blending to each pixel of each glyph, with no shortcut.

(defun render-reference-blend (fg alpha pixel)
  "FG with ALPHA over PIXEL, in octets, rounded as OCTET-BLEND-FUNCTION* rounds."
  (labels ((times (a b)
             (let ((product (+ (* a b) 128))) (ash (+ (ash product -8) product) -8)))
           (between (p q)
             (if (>= q p) (+ p (times alpha (- q p))) (- p (times alpha (- p q)))))
           (part (value position) (ldb (byte 8 position) value)))
    (let* ((below (part pixel 24))
           (opacity (- (+ alpha below) (times below alpha))))
      (loop with result = (ash opacity 24)
            for position in '(16 8 0)
            for value = (between (times (part pixel position) below) (part fg position))
            do (setf (ldb (byte 8 position) result)
                     (logand 255 (floor (* 255 value) (max 1 opacity))))
            finally (return result)))))

(defun render-reference-ink (ink x y pixel)
  "The color to blend with PIXEL at (X Y), and its opacity."
  (loop while (indirect-ink-p ink)
        do (setf ink (indirect-ink-ink ink)))
  (if (typep ink 'climi::standard-flipping-ink)
      (values (logxor pixel (climi::%rgba-value (climi::flipping-ink-design1 ink))
                      (climi::%rgba-value (climi::flipping-ink-design2 ink)))
              255 t)
      (let ((value (climi::%rgba-value (climi::design-ink* ink x y))))
        (values value (ldb (byte 8 24) value) nil))))

(defun render-clipped-p (clip x y)
  (if (rectanglep clip)
      (with-bounding-rectangle* (x1 y1 x2 y2) clip
        (not (and (< x1 (+ x 1/2)) (<= (+ x 1/2) x2) (< y1 (+ y 1/2)) (<= (+ y 1/2) y2))))
      (not (region-contains-position-p clip (+ x mcclim-render::+pixel-center+)
                                       (+ y mcclim-render::+pixel-center+)))))

(defun render-reference-glyphs (target x y ink clip direction font glyph-codes length)
  "What MCCLIM-RENDER::SOFT-RENDER-COMPOSITE-GLYPHS has to do."
  (let ((pixels (pattern-array (mcclim-render:image-mirror-image target))))
    (loop for index below length
          for info = (mcclim-truetype:font-glyph-info font (aref glyph-codes index) direction)
          for levels = (mcclim-truetype::glyph-info-pixarray info)
          for left = (- x (mcclim-truetype::glyph-info-origin-x info))
          for top = (- y (mcclim-truetype::glyph-info-origin-y info))
          do (dotimes (row (array-dimension levels 0))
               (dotimes (column (array-dimension levels 1))
                 (let ((px (+ left column)) (py (+ top row)))
                   (when (and (array-in-bounds-p pixels py px)
                              (not (render-clipped-p clip px py)))
                     (multiple-value-bind (color opacity flipping)
                         (render-reference-ink ink px py (aref pixels py px))
                       (let ((alpha (mcclim-render::octet-mult opacity
                                                               (aref levels row column))))
                         (cond ((zerop alpha))
                               ((< alpha 255)
                                (setf (aref pixels py px)
                                      (render-reference-blend color alpha (aref pixels py px))))
                               (flipping
                                (setf (aref pixels py px) color))
                               (t
                                (setf (aref pixels py px) color)))))))))
             (incf x (mcclim-truetype::glyph-info-advance-dx info))
             (incf y (mcclim-truetype::glyph-info-advance-dy info)))))

(defun call-with-reference-glyphs (function)
  (let ((original #'mcclim-render::soft-render-composite-glyphs))
    (sb-ext:without-package-locks
      (setf (fdefinition 'mcclim-render::soft-render-composite-glyphs)
            #'render-reference-glyphs))
    (unwind-protect (funcall function)
      (sb-ext:without-package-locks
        (setf (fdefinition 'mcclim-render::soft-render-composite-glyphs) original)))))

(defparameter *render-inks*
  (let ((tile (make-pattern (make-array '(3 4) :initial-contents '((0 1 2 0) (1 2 0 1) (2 0 1 2)))
                            (list +red+ +transparent-ink+
                                  (compose-in +blue+ (make-opacity 1/3)))))
        (stripes (make-pattern (make-array '(8 8) :initial-contents
                                           (loop for row below 8
                                                 collect (loop for column below 8
                                                               collect (mod (+ row (* 2 column)) 3))))
                               (list +orange+ +transparent-ink+
                                     (compose-in +blue+ (make-opacity 1/3))))))
    (list :black +black+ :green +dark-green+
          :glass (compose-in +red+ (make-opacity 1/2))
          :thin (compose-in +blue+ (make-opacity 1/10))
          :background +background-ink+
          :flipping +flipping-ink+
          :red-or-blue (make-flipping-ink +red+ +blue+)
          :pattern (transform-region (make-translation-transformation 6 5)
                                     (make-pattern (make-array '(20 25) :initial-element 0)
                                                   (list +orange+)))
          :scaled-pattern (transform-region (make-scaling-transformation 5 7/2) stripes)
          :turned-pattern (transform-region
                           (compose-rotation-with-transformation
                            (make-scaling-transformation 4 4) 1/3)
                           stripes)
          :tile (make-rectangular-tile tile 4 3)
          :moved-tile (transform-region (make-translation-transformation 1 2)
                                        (make-rectangular-tile tile 4 3)))))

(defparameter *render-clips*
  (list :none nil
        :rectangle (make-rectangle* 5 4 30 25)
        :between-pixels (make-rectangle* 41/8 33/8 243/8 201/8)
        :ellipse (make-ellipse* 20 18 14 0 0 9)
        :two (region-union (make-rectangle* 3 3 14 30) (make-rectangle* 20 10 35 22))
        :hole (region-difference (make-rectangle* 0 0 48 40) (make-rectangle* 12 8 20 24))))

(defparameter *render-motions*
  (list :none +identity-transformation+
        :moved (make-translation-transformation 3/8 21/8)
        :scaled (make-scaling-transformation 3/2 5/4)
        :turned (make-rotation-transformation* 1/2 20 20)
        :mirrored (make-reflection-transformation* 20 0 20 1)))

(defparameter *render-grounds* '(:opaque :glass :empty))

(defun gen-key (table)
  (apply #'gen-member (loop for key in table by #'cddr collect key)))

(defun render-draw-text (stream string x y style ink clip motion ground glyphs-turn)
  (let ((medium (sheet-medium stream)))
    (unless (eq ground :opaque)
      (let ((pixels (pattern-array (mcclim-render:image-mirror-image (medium-drawable medium)))))
        (dotimes (index (array-total-size pixels))
          (setf (row-major-aref pixels index)
                (if (eq ground :empty) 0 (logior #x60000000 (mod (* index 7919) #x1000000)))))))
    (destructuring-bind (family face size) style
      (with-drawing-options (stream :ink (getf *render-inks* ink)
                                    :clipping-region (or (getf *render-clips* clip) +everywhere+))
        (with-drawing-options (stream :transformation (getf *render-motions* motion))
          (draw-text* stream string x y :transform-glyphs glyphs-turn
                                        :text-style (make-text-style family face size)))))))

(defproperty render.text-is-the-same-pixel-by-pixel
    ((string (gen-member "Wj" "AVA fi" "(%@)" " " "Tay" "éß" "gjpqy|"))
     (x (generator (map #'render-eighths (gen-integer-in -80 360))))
     (y (generator (map #'render-eighths (gen-integer-in -40 360))))
     (style (tuple (gen-member :fix :serif :sans-serif) (gen-member :roman :bold :italic)
                   (gen-integer-in 6 26)))
     (ink (gen-key *render-inks*)) (clip (gen-key *render-clips*))
     (motion (gen-key *render-motions*)) (ground (apply #'gen-member *render-grounds*))
     (glyphs-turn (gen-boolean)))
    (:suite :mcclim.properties.render)
  (flet ((image ()
           (pattern-array
            (with-raster-image (stream :width 48 :height 40)
              (render-draw-text stream string x y style ink clip motion ground glyphs-turn)))))
    (let ((actual (image)) (expected (call-with-reference-glyphs #'image)))
      (classify ink) (classify clip) (classify motion) (classify ground)
      (dotimes (index (array-total-size expected))
        (holds (= (row-major-aref expected index) (row-major-aref actual index))
               "#x~8,'0X instead of #x~8,'0X at (~D ~D)" (row-major-aref actual index)
               (row-major-aref expected index) (mod index 48) (floor index 48))))))

;;; Tables and graphs measure each of their texts, so text of a single piece takes no detour.

(defun render-bytes-of-a-call (function)
  (funcall function)
  (let ((before (sb-ext:get-bytes-consed)))
    (loop repeat 1000 do (funcall function))
    (/ (- (sb-ext:get-bytes-consed) before) 1000)))

(defproperty render.a-single-piece-of-text-takes-no-detour
    ((string (gen-member "a" "abc 12" "WWW")) (separator (gen-member #\Tab #\Newline)))
    (:suite :mcclim.properties.render)
  (with-raster-image (stream :width 48 :height 40)
    (let ((medium (sheet-medium stream)))
      (flet ((detours (string)
               (loop for name in '(climi::multiline-text-size climi::multiline-text-bounds
                                   climi::draw-multiline-text)
                     for call in (list (lambda () (text-size medium string))
                                       (lambda ()
                                         (climb:text-bounding-rectangle* medium string))
                                       (lambda ()
                                         (medium-draw-text* medium string 5 20 0 nil
                                                            :baseline :baseline 6 20 nil)))
                     collect (plusp (formatting-count-calls name (constantly t) call)))))
        (holds (equal '(nil nil nil) (detours string)))
        (holds (equal '(t t t) (detours (format nil "~A~Cb" string separator))))
        (let ((bytes (render-bytes-of-a-call
                      (lambda () (climb:text-bounding-rectangle* medium string)))))
          (holds (< bytes 400) "~D bytes" (round bytes)))))))

;;; Text with tabs is drawn as its pieces are at the stops.

(defun render-tabbed-pieces (stream pieces)
  "Each of PIECES with its distance from the start of the line."
  (loop with text = ""
        for (piece . more) on pieces
        collect (list piece (nth-value 2 (text-size stream text)) 0)
        do (setf text (format nil "~A~A~:[~;~C~]" text piece more #\Tab))))

(defun render-text-steps (stream x y glyphs-turn)
  "A function that adds a distance along the text drawn at X and Y, and one across it, to a
place. Both are in the units of the letters."
  (let ((text (multiple-value-call #'climi::draw-text-transformation* stream x y
                (climi::text-target stream x y nil nil glyphs-turn) glyphs-turn))
        (medium (medium-transformation stream)))
    (lambda (x y dx dy)
      (multiple-value-bind (dx dy)
          (multiple-value-call #'untransform-distance medium (transform-distance text dx dy))
        (values (+ x dx) (+ y dy))))))

(defun render-draw-piece (stream steps piece x y dx dy glyphs-turn)
  "Draw PIECE of the text that starts at X and Y at DX and DY from there."
  (multiple-value-bind (piece-x piece-y) (funcall steps x y dx dy)
    (multiple-value-bind (toward-x toward-y) (funcall steps x y (+ dx 1000) dy)
      (draw-text* stream piece piece-x piece-y :toward-x toward-x :toward-y toward-y
                                               :transform-glyphs glyphs-turn))))

(defun render-aligned-start (stream steps text x y align-x align-y)
  "Where the first line of TEXT starts if it is drawn at X and Y."
  (multiple-value-bind (left top right bottom) (climb:text-bounding-rectangle* stream text)
    (funcall steps x y
             (ecase align-x
               (:baseline 0) (:left (- left)) (:right (- right)) (:center (/ (+ left right) -2)))
             (ecase align-y
               (:baseline 0) (:top (- top)) (:bottom (- bottom))
               (:center (/ (+ top bottom) -2))))))

(defun render-text-as-pieces-p (text pieces style motion align-x align-y glyphs-turn)
  "Whether TEXT is drawn as what the function PIECES returns for a stream: pieces with their
distances from the start of the text. The place of a piece can have another last digit than in the
whole text. That can change a gray of slanted letters by one, and nothing else."
  ;; Between two pixels the rounding errors of a rotation would decide.
  (let ((start-x 421/7) (start-y 211/7))
    (flet ((image (function)
             (with-raster-image (stream :width 240 :height 120)
               (with-drawing-options (stream :transformation (getf *render-motions* motion)
                                             :text-style (apply #'make-text-style style))
                 (funcall function stream)))))
      (zerop
       (image-diff-count
        (image (lambda (stream)
                 (draw-text* stream text start-x start-y :align-x align-x :align-y align-y
                                                         :transform-glyphs glyphs-turn)))
        (image (lambda (stream)
                 (let ((steps (render-text-steps stream start-x start-y glyphs-turn)))
                   (multiple-value-bind (x y)
                       (render-aligned-start stream steps text start-x start-y align-x align-y)
                     (loop for (piece dx dy) in (funcall pieces stream)
                           do (render-draw-piece stream steps piece x y dx dy
                                                 glyphs-turn))))))
        :tolerance (if (and glyphs-turn (eq motion :turned)) 1 0))))))

(defproperty render.text-with-tabs-is-its-pieces-at-the-stops
    ((pieces (list (gen-member "" "W" "j," "AV") :min-length 2 :max-length 4))
     (style (tuple (gen-member :fix :serif :sans-serif) (gen-member :roman :bold :italic)
                   (gen-integer-in 6 12)))
     (align-x (gen-member :baseline :left :center :right))
     (align-y (gen-member :baseline :top :center :bottom))
     (motion (gen-key *render-motions*)) (glyphs-turn (gen-boolean)))
    (:suite :mcclim.properties.render)
  (classify align-x) (classify align-y) (classify motion)
  (holds (render-text-as-pieces-p (format nil (format nil "~~{~~A~~^~C~~}" #\Tab) pieces)
                                  (lambda (stream) (render-tabbed-pieces stream pieces))
                                  style motion align-x align-y glyphs-turn)))

(defproperty render.lines-of-a-text-are-parallel
    ((lines (list (gen-member "" "WWWWWWWW" "ijklmnop" "AV AV AV") :min-length 2 :max-length 4))
     (style (tuple (gen-member :fix :serif :sans-serif) (gen-member :roman :bold :italic)
                   (gen-integer-in 6 12)))
     (align-x (gen-member :baseline :left :center :right))
     (align-y (gen-member :baseline :top :center :bottom))
     (motion (gen-key *render-motions*)) (glyphs-turn (gen-boolean)))
    (:suite :mcclim.properties.render)
  (classify motion)
  (holds (render-text-as-pieces-p (format nil "~{~A~^~%~}" lines)
                                  (lambda (stream)
                                    (loop with advance = (nth-value 3 (text-size stream
                                                                                 (format nil " ~%")))
                                          for line in lines
                                          for distance from 0 by advance
                                          collect (list line 0 distance)))
                                  style motion align-x align-y glyphs-turn)))

(defun render-text-places (function)
  "Six numbers for the place and the direction of each piece of text that FUNCTION draws, and
what FUNCTION returns."
  (let ((places '()) (result nil))
    (sb-int:encapsulate 'mcclim-truetype:text-transformation 'render-text-places
                        (lambda (text-transformation &rest arguments)
                          (let ((transformation (apply text-transformation arguments)))
                            (push (multiple-value-list (climi::get-transformation transformation))
                                  places)
                            transformation)))
    (unwind-protect (setf result (funcall function))
      (sb-int:unencapsulate 'mcclim-truetype:text-transformation 'render-text-places))
    (values (reverse places) result)))

;;; Text without a target is level in all coordinates. Only the places are transformed.

(defun render-text-toward (stream text x y target &rest options)
  (apply #'draw-text* stream text x y
         (append (and target (list :toward-x (first target) :toward-y (second target))) options)))

(defproperty render.coordinates-turn-only-the-places-of-text
    ((text (gen-member "W" "ijk" (format nil "AV~%W") (format nil "A~CV" #\Tab)))
     (x (gen-integer-in 0 28)) (y (gen-integer-in 0 28))
     (target (gen-member nil '(1 0) '(0 1) '(3 1) '(-2 -1)))
     (align-x (gen-member :baseline :left :center :right))
     (align-y (gen-member :baseline :top :center :bottom))
     (motion (gen-key *render-motions*)))
    (:suite :mcclim.properties.render)
  (classify motion) (classify (if target :target :level))
  (let* ((transformation (getf *render-motions* motion))
         ;; Between two pixels the rounding errors of a rotation would decide.
         (x (+ 60 (/ x 7))) (y (+ 40 (/ y 7)))
         (target (and target (list (+ x (first target)) (+ y (second target))))))
    (flet ((image (transformation x y target)
             (with-raster-image (stream :width 160 :height 160)
               (with-drawing-options (stream :transformation transformation)
                 (render-text-toward stream text x y target :align-x align-x :align-y align-y))))
           (place (x y)
             (multiple-value-list (transform-position transformation x y))))
      (destructuring-bind (new-x new-y) (place x y)
        (flet ((turned-text ()
                 (image transformation x y target))
               (plain-text ()
                 (image +identity-transformation+ new-x new-y (and target (apply #'place target)))))
          ;; The place of a second line or of a piece after a tab is computed in the coordinates of
          ;; the text, so that it has another last digit there. That can change a gray of slanted
          ;; letters by one.
          (multiple-value-bind (turned-places turned-image) (render-text-places #'turned-text)
            (multiple-value-bind (plain-places plain-image) (render-text-places #'plain-text)
              (let* ((several-p (find-if-not #'graphic-char-p text))
                     (slanted-p (and target
                                     (> (abs (- (second (apply #'place target)) new-y)) 1/1000)))
                     (rounded-p (and several-p slanted-p (not (eq motion :none))))
                     (count (image-diff-count turned-image plain-image
                                              :tolerance (if rounded-p 1 0))))
                (classify (if rounded-p :one-gray :exact))
                (holds (= (length turned-places) (length plain-places)
                          (if several-p 2 1)))
                (holds (every (lambda (a b)
                                (every (lambda (a b) (< (abs (- a b)) 1/1000)) a b))
                              turned-places plain-places))
                (holds (zerop count) "~D pixels differ" count)))))))))

(defproperty render.towards-is-toward
    ((target (gen-member '(1 0) '(0 1) '(3 1) '(-2 -1))) (point-p (gen-boolean)))
    (:suite :mcclim.properties.render)
  (destructuring-bind (x y) (list (+ 30 (first target)) (+ 30 (second target)))
    (flet ((image (&rest options)
             (with-raster-image (stream :width 60 :height 60)
               (if point-p
                   (apply #'draw-text stream "ijk" (make-point 30 30) options)
                   (apply #'draw-text* stream "ijk" 30 30 options)))))
      (let ((toward (if point-p (list :toward-point (make-point x y)) (list :toward-x x :toward-y y)))
            (towards (if point-p
                         (list :towards-point (make-point x y))
                         (list :towards-x x :towards-y y))))
        (holds (images-equal (apply #'image toward) (apply #'image towards)))
        (holds (typep (nth-value 1 (ignore-errors (apply #'image (append toward towards))))
                      'error))))))

(defun render-document (type function)
  "The lines of a document of TYPE on which FUNCTION draws, without its dates."
  (uiop:with-temporary-file (:pathname file :type (string-downcase type))
    (climb:with-output-to-drawing-stream (stream type file :device-type '(300 60))
      (funcall function stream))
    (with-open-file (input file :external-format :latin-1)
      (loop for line = (read-line input nil)
            while line
            unless (search "Date" line)
              collect line))))

(defproperty render.documents-have-no-tabs
    ((pieces (list (gen-member "" "W" "j," "AV") :min-length 2 :max-length 4))
     (style (tuple (gen-member :fix :serif :sans-serif) (gen-member :roman :bold :italic)
                   (gen-integer-in 6 12)))
     (type (gen-member :ps :pdf)))
    (:suite :mcclim.properties.render)
  (classify type)
  (let ((text (format nil (format nil "~~{~~A~~^~C~~}" #\Tab) (append '("x") pieces '("x"))))
        (style (apply #'make-text-style style)))
    (flet ((document (function)
             (render-document type (lambda (stream)
                                     (with-text-style (stream style)
                                       (funcall function stream))))))
      (holds (equal
              (document (lambda (stream) (draw-text* stream text 10 30)))
              (document (lambda (stream)
                          (loop for (piece distance)
                                  in (render-tabbed-pieces stream
                                                         (append '("x") pieces '("x")))
                                unless (string= piece "")
                                  do (draw-text* stream piece (+ 10 distance) 30)))))))))

;;; What a window has to copy

(defun gen-render-changes ()
  (generator (list (tuple (gen-integer-in -5 45) (gen-integer-in -5 45)
                          (gen-integer-in 0 12) (gen-integer-in 0 12))
                   :max-length 60)))

(defun make-flushed-mirror (width height)
  (let ((mirror (make-instance 'mcclim-render:flushed-image-mirror-mixin)))
    (mcclim-render::%create-mirror-image mirror width height)
    mirror))

(defun render-noted-pixels (mirror)
  "The pixels in the rectangles that MIRROR has noted, and the number of these."
  (let ((noted (make-hash-table :test #'equal)) (count 0))
    (mcclim-render:map-over-image-changes
     (lambda (x1 y1 x2 y2)
       (incf count)
       (loop for x from x1 below x2
             do (loop for y from y1 below y2 do (setf (gethash (list x y) noted) t))))
     mirror)
    (values noted count)))

(defproperty render.changes-are-noted ((changes (gen-render-changes)))
    (:suite :mcclim.properties.render)
  (let ((mirror (make-flushed-mirror 40 40)))
    (loop for (x y width height) in changes
          do (mcclim-render::note-image-change mirror x y (+ x width) (+ y height)))
    (multiple-value-bind (noted count) (render-noted-pixels mirror)
      (holds (<= count mcclim-render::*most-image-changes*))
      (loop for (x y width height) in changes
            do (loop for px from (max 0 x) below (min 40 (+ x width))
                     do (loop for py from (max 0 y) below (min 40 (+ y height))
                              do (holds (gethash (list px py) noted) "(~D ~D) is lost" px py))))
      (loop for (x y) being the hash-keys of noted
            do (holds (and (< -1 x 40) (< -1 y 40)) "(~D ~D) is outside" x y)))
    (holds (not (mcclim-render:image-changed-p mirror)))
    (holds (zerop (nth-value 1 (render-noted-pixels mirror))))))

(defproperty render.new-pixels-are-noted
    ((string (gen-member "Wj" "AVA fi" "gjpqy|"))
     (x (generator (map #'render-eighths (gen-integer-in -40 320))))
     (y (generator (map #'render-eighths (gen-integer-in 0 320))))
     (ink (gen-key *render-inks*)) (clip (gen-key *render-clips*))
     (motion (gen-key *render-motions*)) (glyphs-turn (gen-boolean)))
    (:suite :mcclim.properties.render)
  (with-raster-image (stream :width 48 :height 40)
    (let* ((mirror (change-class (sheet-mirror stream) 'mcclim-render:flushed-image-mirror-mixin))
           (pixels (pattern-array (mcclim-render:image-mirror-image mirror)))
           (before (alexandria:copy-array pixels)))
      (render-draw-text stream string x y '(:serif :roman 14) ink clip motion :opaque glyphs-turn)
      (let ((noted (render-noted-pixels mirror)))
        (dotimes (y 40)
          (dotimes (x 48)
            (holds (or (= (aref before y x) (aref pixels y x)) (gethash (list x y) noted))
                   "the new pixel at (~D ~D) is not noted" x y)))))))

(defproperty render.cleared-pixels-are-noted
    ((x (gen-render-place)) (y (gen-render-place))
     (width (gen-render-extent 1)) (height (gen-render-extent 1))
     (clip (gen-key *render-clips*)))
    (:suite :mcclim.properties.render)
  (with-raster-image (stream :width 48 :height 40)
    (let ((mirror (change-class (sheet-mirror stream) 'mcclim-render:flushed-image-mirror-mixin)))
      (draw-rectangle* stream 0 0 48 40)
      (render-noted-pixels mirror)
      (let* ((pixels (pattern-array (mcclim-render:image-mirror-image mirror)))
             (before (alexandria:copy-array pixels)))
        (with-drawing-options (stream :clipping-region (or (getf *render-clips* clip)
                                                           +everywhere+))
          (medium-clear-area (sheet-medium stream) x y (+ x width) (+ y height)))
        (let ((noted (render-noted-pixels mirror)))
          (dotimes (y 40)
            (dotimes (x 48)
              (holds (or (= (aref before y x) (aref pixels y x)) (gethash (list x y) noted))
                     "the cleared pixel at (~D ~D) is not noted" x y))))))))

(defun render-draw-path (stream kind points thickness)
  (destructuring-bind (x1 y1 x2 y2 x3 y3) points
    (ecase kind
      (:line (draw-line* stream x1 y1 x2 y2 :line-thickness thickness))
      (:dashes (draw-line* stream x1 y1 x2 y2 :line-thickness thickness :line-dashes '(3 2)))
      ((:polygon :outline)
       (draw-polygon* stream points :filled (eq kind :polygon) :line-thickness thickness
                                    :line-joint-shape :miter))
      ((:ellipse :ring)
       (draw-ellipse* stream x1 y1 (1+ (abs x2)) 0 0 (1+ (abs y2))
                      :filled (eq kind :ellipse) :line-thickness thickness))
      (:point (draw-point* stream x3 y3 :line-thickness thickness)))))

(defun gen-render-coordinate ()
  (generator (map #'render-eighths (gen-integer-in -80 400))))

(defproperty render.new-pixels-of-paths-are-noted
    ((kind (gen-member :line :dashes :polygon :outline :ellipse :ring :point))
     (points (tuple (gen-render-coordinate) (gen-render-coordinate) (gen-render-coordinate)
                    (gen-render-coordinate) (gen-render-coordinate) (gen-render-coordinate)))
     (thickness (gen-integer-in 0 6))
     (ink (gen-key *render-inks*)) (clip (gen-key *render-clips*))
     (motion (gen-key *render-motions*)))
    (:suite :mcclim.properties.render)
  (classify kind)
  (with-raster-image (stream :width 48 :height 40)
    (let* ((mirror (change-class (sheet-mirror stream) 'mcclim-render:flushed-image-mirror-mixin))
           (pixels (pattern-array (mcclim-render:image-mirror-image mirror)))
           (before (alexandria:copy-array pixels)))
      (with-drawing-options (stream :ink (getf *render-inks* ink)
                                    :clipping-region (or (getf *render-clips* clip) +everywhere+))
        (with-drawing-options (stream :transformation (getf *render-motions* motion))
          (render-draw-path stream kind points thickness)))
      (let ((noted (render-noted-pixels mirror)))
        (dotimes (y 40)
          (dotimes (x 48)
            (holds (or (= (aref before y x) (aref pixels y x)) (gethash (list x y) noted))
                   "the new pixel at (~D ~D) is not noted" x y)))))))

(defproperty render.a-line-is-noted-near-itself
    ((points (tuple (gen-render-coordinate) (gen-render-coordinate)
                    (gen-render-coordinate) (gen-render-coordinate)))
     (thickness (gen-integer-in 1 6)))
    (:suite :mcclim.properties.render)
  (with-raster-image (stream :width 48 :height 40)
    (let ((mirror (change-class (sheet-mirror stream) 'mcclim-render:flushed-image-mirror-mixin)))
      (destructuring-bind (x1 y1 x2 y2) points
        (draw-line* stream x1 y1 x2 y2 :line-thickness thickness)
        (loop for (x y) being the hash-keys of (render-noted-pixels mirror)
              do (holds (and (<= (- (min x1 x2) thickness 1) x (+ (max x1 x2) thickness 1))
                             (<= (- (min y1 y2) thickness 1) y (+ (max y1 y2) thickness 1)))
                        "the pixel at (~D ~D) is noted far from the line" x y))))))

;;; The price of text, without a clock

(defparameter *render-text-bytes* 4000
  "The most bytes that a string of 17 characters may allocate.")

(defun render-text-bytes (stream strings)
  "The bytes that drawing each of STRINGS strings allocates."
  (let ((strings-drawn (coerce (loop for index below 100
                                     collect (format nil "Line ~4,'0D of text" index))
                               'simple-vector))
        (medium (sheet-medium stream)))
    (flet ((draw (count)
             (dotimes (index count)
               (draw-text* medium (svref strings-drawn (mod index 100))
                           (* 7 (mod index 40)) (+ 12 (mod (* index 13) 380))))))
      (draw 100)
      (let ((before (sb-ext:get-bytes-consed)))
        (draw strings)
        (/ (- (sb-ext:get-bytes-consed) before) strings)))))

(defproperty render.text-allocates-little ()
    (:suite :mcclim.properties.render)
  (with-raster-image (stream :width 640 :height 400)
    (let* ((first (render-text-bytes stream 500))
           (later (progn (render-text-bytes stream 2000) (render-text-bytes stream 500))))
      (holds (< first *render-text-bytes*))
      (holds (< later *render-text-bytes*))
      (holds (< later (+ first (/ *render-text-bytes* 4)))
             "~D bytes for a string, ~D with more text on the image" (round first) (round later)))))

(defproperty render.a-lacking-character-is-a-box
    ((family (gen-member :fix :sans-serif :serif)) (size (gen-integer-in 6 30))
     (code (gen-member #x1F680 #x2FFFF #x10FFFD)))
    (:suite :mcclim.properties.render)
  "A character behind the last range of a font looks and measures like one in a gap."
  (with-raster-image (stream)
    (let* ((port (climi::medium-font-port (sheet-medium stream)))
           (style (make-text-style family :roman size)))
      ;; A font keeps the pictures that it has made.
      (mcclim-truetype::invalidate-port-font-cache port)
      (let ((font (climb:text-style-mapping port style)))
        (flet ((picture (code)
                 (mcclim-truetype:glyph-info-pixarray
                  (mcclim-truetype:font-glyph-info font code :left-to-right)))
               (width (code)
                 (text-size stream (string (code-char code)) :text-style style)))
          (holds (equalp (picture #xE123) (picture code)) "~X has another picture" code)
          (holds (= (width #xE123) (width code)) "~X is ~D wide, a box ~D" code (width code)
                 (width #xE123))
          (holds (plusp (width code)) "~X cannot be seen" code))))))
