(load (merge-pathnames "setup.lisp" *load-truename*))
(in-package "FORK-SCRIPTS")

(defun load-quietly (system)
  (let ((*standard-output* (make-broadcast-stream))
        (*error-output* (make-broadcast-stream)))
    (asdf:load-system system)))

(when (equal (uiop:getenv "MCCLIM_FREETYPE_STAGE") "build")
  (asdf:load-system "mcclim")
  (asdf:load-system "mcclim-fonts/clx-freetype")
  (assert-loaded-from-checkout)
  (end-run t))

(load-quietly "mcclim")
(assert-loaded-from-checkout)

(defpackage "FREETYPE-TEST"
  (:use "CLIM" "CLIM-LISP"))
(in-package "FREETYPE-TEST")

(defconstant +width+ 400)
(defconstant +height+ 300)
(defconstant +white-pixel+ #xffffff)

(defvar *failures* 0)
(defvar *stream*)

(defun one-line (string)
  (format nil "~{~A~^ ~}"
          (remove "" (uiop:split-string string :separator '(#\Space #\Newline))
                  :test #'string=)))

(defun report (known name problem)
  "KNOWN is NIL or a part of the problem that is expected."
  (let* ((problem (and problem (one-line problem)))
         (expected (and known problem (search known problem)))
         (failed (if known (not expected) problem)))
    (when failed (incf *failures*))
    (format t "~&~A ~A~@[: ~A~]~%"
            (cond (failed "FAIL ") (known "known") (t "ok   "))
            name
            (if (and known (null problem))
                "passes now, remove it from the known failures"
                problem))
    (finish-output)))

(defmacro check ((control &rest arguments) &body body)
  "BODY returns a problem as a string, or NIL."
  `(report nil (format nil ,control ,@arguments) (problem-of (lambda () ,@body))))

(defmacro check-known-failure ((name expected) &body body)
  `(report ,expected ,name (problem-of (lambda () ,@body))))

(defun problem-of (function)
  (handler-case (funcall function)
    (error (condition) (format nil "~A: ~A" (type-of condition) condition))))

(defun open-test-window (type)
  (open-window-stream :port (find-port :server-path (list type))
                      :width +width+ :height +height+ :scroll-bars nil))

(defun pixels ()
  (finish-output *stream*)
  (let ((window (clim-clx::window (sheet-mirror *stream*))))
    (xlib:display-finish-output (xlib:window-display window))
    (xlib:image-z-pixarray
     (xlib:get-image window :x 0 :y 0 :width +width+ :height +height+ :format :z-pixmap))))

(defun ink-box ()
  "The edges of the pixels inside the window border that are not white, or NIL."
  (loop with pixels = (pixels)
        for y from 2 below (- +height+ 2)
        nconc (loop for x from 2 below (- +width+ 2)
                    unless (= +white-pixel+ (ldb (byte 24 0) (aref pixels y x)))
                      collect x into xs
                    finally (return (when xs
                                      (list (list (reduce #'min xs) y (1+ (reduce #'max xs)) (1+ y))))))
          into rows
        finally (return (when rows
                          (list (reduce #'min rows :key #'first)
                                (reduce #'min rows :key #'second)
                                (reduce #'max rows :key #'third)
                                (reduce #'max rows :key #'fourth))))))

(defun compare-boxes (expected actual tolerance)
  (unless (and actual (every (lambda (a b) (<= (abs (- a b)) tolerance)) expected actual))
    (format nil "expected ink in ~A, found ~A" (mapcar #'float expected) actual)))

(defun expected-box (string style x y align-x align-y)
  (let* ((medium (climb:make-medium (port *stream*) *stream*))
         (width (text-size medium string :text-style style))
         (ascent (text-style-ascent style medium))
         (descent (text-style-descent style medium)))
    (multiple-value-bind (left top right bottom)
        (uiop:symbol-call "CLIM-FREETYPE" "FONT-TEXT-EXTENTS"
                          (text-style-mapping (port *stream*) style) string)
      (let ((dx (ecase align-x (:left 0) (:center (- (/ width 2))) (:right (- width))))
            (dy (ecase align-y
                  (:baseline 0)
                  (:top ascent)
                  (:center (- ascent (/ (+ ascent descent) 2)))
                  (:bottom (- descent)))))
        (multiple-value-bind (x y)
            (transform-position (sheet-delta-transformation *stream* nil) (+ x dx) (+ y dy))
          (list (+ x left) (+ y top) (+ x right) (+ y bottom)))))))

(defvar *styles*
  (list (make-text-style :sans-serif :roman 24)
        (make-text-style :fix :bold 14)
        (make-text-style :serif :italic 40)))

(defun check-line-bounds (window)
  "The bounds of a string hold the space of its line, however low its letters are."
  (let ((medium (climb:make-medium (port window) window)))
    (dolist (style *styles*)
      (check ("the bounds of a line hold its font, ~A ~S" (type-of medium)
                                                          (multiple-value-list
                                                           (text-style-components style)))
        (multiple-value-bind (left top right bottom x)
            (climb:text-bounding-rectangle* medium "one" :text-style style)
          (let ((ascent (text-style-ascent style medium))
                (descent (text-style-descent style medium)))
            (unless (and (<= left 0) (<= top (- ascent)) (<= x right) (<= descent bottom))
              (format nil "~A for an ascent of ~A, a descent of ~A and a width of ~A"
                      (list left top right bottom) ascent descent x))))))))

(check ("a window with the core fonts of the X server measures the whole line")
  (check-line-bounds (open-test-window :clx))
  nil)

(check ("a :CLX-TTF window opens before the FreeType system is loaded")
  (open-test-window :clx-ttf)
  nil)

(fork-scripts::load-quietly "mcclim-fonts/clx-freetype")

(check ("a :CLX-FF window uses the FreeType medium")
  (setf *stream* (open-test-window :clx-ff))
  (sleep .5)
  (let ((medium (climb:make-medium (port *stream*) *stream*)))
    (unless (typep medium (find-symbol "CLX-FREETYPE-MEDIUM" "CLIM-FREETYPE"))
      (format nil "the medium is ~A" medium))))

(check-line-bounds *stream*)

(dolist (style *styles*)
  (dolist (align-x '(:left :center :right))
    (dolist (align-y '(:baseline :top :center :bottom))
      (check ("~{~S ~S ~S~} at ~S ~S" (multiple-value-list (text-style-components style))
                                      align-x align-y)
        (window-clear *stream*)
        (draw-text* *stream* "Hamburg" 200 150
                    :text-style style :align-x align-x :align-y align-y)
        (compare-boxes (expected-box "Hamburg" style 200 150 align-x align-y)
                       (ink-box) 2)))))

(check ("text is clipped")
  (window-clear *stream*)
  (with-drawing-options (*stream* :clipping-region (make-rectangle* 200 0 250 300))
    (draw-text* *stream* "Hamburg" 200 150 :text-style (first *styles*) :align-x :left))
  (let ((box (ink-box)))
    (unless (and box (<= 200 (first box)) (<= (third box) 252))
      (format nil "ink in ~A" box))))

(check ("text turns by a quarter with :TRANSFORM-GLYPHS")
  (flet ((extent (box) (list (- (third box) (first box)) (- (fourth box) (second box)))))
    (window-clear *stream*)
    (draw-text* *stream* "Hamburg" 200 150 :text-style (first *styles*) :align-x :left)
    (let ((upright (extent (ink-box))))
      (window-clear *stream*)
      (with-rotation (*stream* (/ pi 2) (make-point 200 150))
        (draw-text* *stream* "Hamburg" 200 150 :text-style (first *styles*)
                                               :align-x :left :transform-glyphs t))
      (let ((turned (extent (ink-box))))
        (unless (every (lambda (a b) (<= (abs (- a b)) 3)) (reverse upright) turned)
          (format nil "upright ~A, turned ~A" upright turned))))))

(check ("a glyph that is larger than a request to the server is whole")
  (window-clear *stream*)
  (draw-text* *stream* (string (code-char #x2588)) 0 290
              :text-style (make-text-style :fix :roman 700))
  (let* ((pixels (pixels))
         (white (loop for y from 10 below 280
                      sum (loop for x from 20 below 380
                                count (= +white-pixel+ (ldb (byte 24 0) (aref pixels y x)))))))
    (unless (zerop white)
      (format nil "~D pixels are white" white))))

(check ("DRAW-TEXT* with the default alignment")
  (window-clear *stream*)
  (draw-text* *stream* "Hamburg" 200 150 :text-style (first *styles*))
  (compare-boxes (expected-box "Hamburg" (first *styles*) 200 150 :left :baseline)
                 (ink-box) 2))

(check ("stream output")
  (window-clear *stream*)
  (format *stream* "Hamburg")
  (unless (ink-box) "no ink"))

(check ("TEXT-STYLE-CHARACTER-WIDTH is the width of the character")
  (let* ((medium (climb:make-medium (port *stream*) *stream*))
         (style (first *styles*))
         (width (climb:text-style-character-width style medium #\m))
         (size (text-size medium "m" :text-style style)))
    (unless (= width size)
      (format nil "~A, but TEXT-SIZE is ~A" width size))))

(let* ((style (uiop:symbol-call "CLIM-FREETYPE" "MAKE-FONT-REPLACEMENT-TEXT-STYLE"
                                :serif :roman 24 '(("DejaVu Sans" "Book"))))
       (alef (string (code-char #x627)))
       (pieces (list "one" alef "Ty"))
       (string (apply #'concatenate 'string pieces)))
  (check ("a string with a letter of another font has three pieces")
    (let ((found (mapcar #'first (uiop:symbol-call "CLIM-FREETYPE" "FIND-REPLACEMENT-FONTS"
                                                   (port *stream*) style string))))
      (unless (equal pieces found)
        (format nil "~S" found))))
  (check ("a string in two fonts is as wide as its pieces")
    (let ((medium (climb:make-medium (port *stream*) *stream*)))
      (flet ((widths (string)
               (multiple-value-bind (width height x) (text-size medium string :text-style style)
                 (declare (ignore height))
                 (list width x (nth-value 4 (climb:text-bounding-rectangle*
                                             medium string :text-style style))))))
        (let ((expected (reduce (lambda (a b) (mapcar #'+ a b)) (mapcar #'widths pieces)))
              (found (widths string)))
          (unless (every (lambda (a b) (<= (abs (- a b)) 1/100)) expected found)
            (format nil "~A, the pieces together ~A" (mapcar #'float found)
                    (mapcar #'float expected)))))))
  (dolist (align-x '(:left :center :right))
    (check ("a string in two fonts is drawn where it is measured, ~S" align-x)
      (window-clear *stream*)
      (draw-text* *stream* string 200 150 :text-style style :align-x align-x)
      (compare-boxes (expected-box string style 200 150 align-x :baseline) (ink-box) 2))))

(check ("a listed face gives the text style of its names, which draws with this face")
  (flet ((named (name objects reader)
           (or (find name objects :key reader :test #'equal)
               (error "~S is not listed" name))))
    (let* ((port (port *stream*))
           (family (named "DejaVu Serif" (clime:port-all-font-families port)
                          #'clime:font-family-name))
           (face (named "Bold" (clime:font-family-all-faces family) #'clime:font-face-name))
           (style (clime:font-face-text-style face 17))
           (found (clim-freetype::freetype-font/face (text-style-mapping port style))))
      (unless (and (clime:font-face-scalable-p face)
                   (eq style (make-text-style "DejaVu Serif" "Bold" 17))
                   (equal "Bold" (clime:font-face-name found))
                   (equal "DejaVu Serif" (clime:font-family-name (clime:font-face-family found))))
        (format nil "~S gives ~A" style found)))))

(check ("a :CLX-TTF window opens after the FreeType system is loaded")
  (open-test-window :clx-ttf)
  nil)

(format t "~&FreeType: ~D unexpected~%" *failures*)
(finish-output)
(fork-scripts::end-run (zerop *failures*) :finish-output nil)
