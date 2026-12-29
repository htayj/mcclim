(in-package #:clim-tests)

(def-suite* :mcclim.design
  :in :mcclim)

(defvar *mcclim.design/foo*)

(test design.contrasting-inks-limit
  (let* ((limit (contrasting-inks-limit (make-instance 'basic-port)))
         (inks (make-contrasting-inks limit)))
    (is (>= limit 8))
    (is (vectorp inks))
    (is (= limit (length (remove-duplicates inks))))
    (loop for ink across inks for i from 0
          do (is (typep ink 'design))
             (is-false (member ink (list +foreground-ink+ +background-ink+)))
             (is (eq ink (make-contrasting-inks limit i))))
    (setf (aref inks 0) nil)
    (is-true (aref (make-contrasting-inks limit) 0))
    (signals error (make-contrasting-inks (1+ limit)))))

(test design.indirect-and-empty-inks
  (let ((climi::*foreground-ink* +red+)
        (climi::*background-ink* +blue+))
    (flet ((rgba (design)
             (multiple-value-list (color-rgba design))))
      (is (equalp (rgba +red+) (rgba +everywhere+)))
      (is (equalp (rgba +transparent-ink+) (rgba +nowhere+)))
      (is (= 0 (opacity-value +nowhere+)))
      (is (= 0 (opacity-value (compose-in +blue+ +nowhere+))))
      (is (eq +blue+ (compose-out +blue+ +nowhere+)))
      (is (eq +red+ (compose-in +red+ +background-ink+)))
      (is (= 0 (opacity-value (compose-out +red+ +background-ink+))))
      (is (eq +red+ (compose-over +foreground-ink+ +blue+)))
      (is (equalp '(1 0 0 1/2) (rgba (compose-out +foreground-ink+ (make-opacity 1/2)))))
      (is (equalp '(1/2 0 1/2 1)
                  (rgba (design-ink (compose-over (make-opacity 1/2) +background-ink+) 0 0)))))))

(test design.flipping-ink
  (dolist (ink (list (make-flipping-ink +foreground-ink+ +background-ink+)
                     (make-flipping-ink +background-ink+ +foreground-ink+)))
    (is (eq +flipping-ink+ ink))
    (is (eq ink (design-ink ink 2 -5)))))

(test opacity-value.standard-color
  "Test that the standard-color is a solid design."
  (is (= 1 (opacity-value +red+))))

(test color-rgb.standard-color
  "Smoke test for color-rgb."
  (is (equalp '(1.0 1.0 1.0) (multiple-value-list (color-rgb +white+)))))

(test color-rgba.standard-color
  "Smoke test for color-rgba."
  (is (equalp '(1.0 1.0 1.0 1.0) (multiple-value-list (color-rgba +white+)))))

(test color-rgba.indirect-ink
  "Test that color-rgba works on indirect inks."
  (let ((ink (make-instance 'climi::indirect-ink
                            :default clim:+white+
                            :symbol '*mcclim.design/foo*)))
    (is (equalp '(1.0 1.0 1.0 1.0) (multiple-value-list (color-rgba ink))))
    (let ((*mcclim.design/foo* +brown+))
      (is (equalp (multiple-value-list (color-rgba ink))
                  (multiple-value-list (color-rgba +brown+)))))
    (let ((*mcclim.design/foo* +flipping-ink+))
      (signals error (color-rgba ink)))))

(test design-ink.standard-color
  "Smoke test for design-ink."
  (is (eql +red+ (design-ink +red+ 0 0))))

(test design-ink.region
  "Test that regions can be treated as inks."
  (let ((region (make-rectangle* 10 10 20 20)))
    (is (= 0 (opacity-value (design-ink region 0 0))))
    (is (= 1 (opacity-value (design-ink region 15 15))))))

;;; Transformed patterns

(defun drawn-cells (design width height &key (x 0) (y 0))
  "Rows of the letters that the inks of DESIGN stand for. A dot is transparent."
  (loop for j from y below (+ y height)
        collect (coerce (loop for i from x below (+ x width)
                              for ink = (climi::design-ink* design i j)
                              collect (cond ((eq ink +red+) #\r)
                                            ((eq ink +green+) #\g)
                                            ((eq ink +blue+) #\b)
                                            ((eq ink +yellow+) #\y)
                                            (t #\.)))
                        'string)))

(defun four-cells ()
  (make-pattern #2A((0 1) (2 3)) (list +red+ +green+ +blue+ +yellow+)))

(test design.masked-pattern
  (let* ((pattern (make-pattern #2A((0 1 0) (1 0 1)) (list +red+ +blue+)))
         (mask (make-rectangle* 1 0 2 1))
         (masked (compose-in pattern mask))
         (moved (transform-region (make-translation-transformation 2 1) pattern)))
    (is (= 3 (pattern-width masked)))
    (is (= 2 (pattern-height masked)))
    (is (equal '(1 0 2 1) (multiple-value-list (bounding-rectangle* masked))))
    (is (equal '(".br" ".rb") (drawn-cells masked 3 2)))
    (is (eq (pattern-array pattern) (pattern-array moved)))
    (is (eq moved (effective-transformed-design moved)))))

(test design.successive-transforms
  (let* ((masked (compose-in (four-cells) (make-rectangle* 0 0 2 2)))
         (move (make-translation-transformation 3 1))
         (scale (make-scaling-transformation 2 3))
         (moved (transform-region scale (transform-region move masked))))
    (is (eq masked (transformed-design-design moved)))
    (is (transformation-equal (compose-transformations scale move)
                              (transformed-design-transformation moved)))
    (is (equal '("rrgg" "rrgg" "rrgg" "bbyy" "bbyy" "bbyy")
               (drawn-cells moved 4 6 :x 6 :y 3)))))

(test design-ink.transformed-pattern.scaled
  "Each cell covers exactly its pixels, and nothing outside of the pattern."
  (flet ((scaled (sx sy)
           (transform-region (make-scaling-transformation sx sy) (four-cells))))
    (is (equal '("......" ".rrgg." ".rrgg." ".bbyy." ".bbyy." "......")
               (drawn-cells (scaled 2 2) 6 6 :x -1 :y -1)))
    (is (equal '("rrrggg." "rrrggg." "rrrggg." "bbbyyy." "bbbyyy." "bbbyyy." ".......")
               (drawn-cells (scaled 3 3) 7 7)))
    (is (equal '("rrrgggrrrggg." "rrrgggrrrggg.")
               (drawn-cells (transform-region (make-scaling-transformation 3.0 2)
                                              (make-pattern #2A((0 1 0 1))
                                                            (list +red+ +green+)))
                            13 2)))
    (is (equal '("...." ".r.." "...." "....")
               (drawn-cells (scaled 1/2 1/2) 4 4 :x -1 :y -1)))))

(test design-ink.transformed-pattern.turned
  "Quarter turns and reflections move whole cells."
  (flet ((moved (transformation)
           (drawn-cells (transform-region transformation (four-cells)) 4 4 :x -2 :y -2)))
    (is (equal '("...." "...." "..rg" "..by") (moved +identity-transformation+)))
    (is (equal '("...." "...." "br.." "yg..") (moved (make-rotation-transformation (/ pi 2)))))
    (is (equal '("yb.." "gr.." "...." "....") (moved (make-rotation-transformation pi))))
    (is (equal '("..gy" "..rb" "...." "....")
               (moved (make-rotation-transformation (* 3 (/ pi 2))))))
    (is (equal '("...." "...." "gr.." "yb..") (moved (make-scaling-transformation -1 1))))
    (is (equal '("..by" "..rg" "...." "....") (moved (make-scaling-transformation 1 -1))))))

(test design-ink.transformed-pattern.moved
  "After a move by half a pixel the pattern begins at the later pixel, like a rectangle."
  (loop for (dx dy column row) in '((1 2 1 2) (-1 0 -1 0) (1/2 0 1 0) (0.5 1.5 1 2)
                                    (-1/2 -0.5 0 0) (1.25 0.75 1 1))
        for moved = (transform-region (make-translation-transformation dx dy) (four-cells))
        do (is (equal '("...." ".rg." ".by." "....")
                      (drawn-cells moved 4 4 :x (1- column) :y (1- row))))))

(test design-ink.transformed-pattern.nested
  "Scaling a pattern leaves the patterns in its cells as they are."
  (let ((stripes (make-rectangular-tile (make-pattern #2A((0 1)) (list +red+ +blue+)) 2 1)))
    (is (equal '("rbrgggrbr" "rbrgggrbr" "rbrgggrbr" ".........")
               (drawn-cells (transform-region (make-scaling-transformation 3 3)
                                              (make-pattern #2A((0 1 0)) (list stripes +green+)))
                            9 4)))))

(defun color-components (color)
  (multiple-value-list (color-rgb color)))

(test make-rgb-color.close-colors
  "A color has its own components, whatever colors were made before it."
  (let ((half (make-gray-color 1/2)) (close (make-gray-color 128/255)))
    (is (equal '(1/2 1/2 1/2) (color-components half)))
    (is (equal '(128/255 128/255 128/255) (color-components close)))
    (is (not (clime:design-equalp half close)))
    (is (clime:design-equalp half (make-gray-color 0.5)))))

(test make-named-color.names
  "A color keeps the name that it was made with."
  (let* ((first (climi::make-named-color "close-first" 1/2 1/4 3/4))
         (second (climi::make-named-color "close-second" 1/2 1/4 3/4)))
    (is (search "\"close-first\"" (prin1-to-string first)))
    (is (search "\"close-second\"" (prin1-to-string second)))
    (is (clime:design-equalp first second))
    (is (eq first (climi::make-named-color "close-first" 1/2 1/4 3/4)))))

(defvar *color-literals*)

(test color-literals
  "Colors that are literals in compiled files are the same colors when they are loaded."
  (flet ((load-literals ()
           (uiop:with-temporary-file (:stream stream :pathname source :type "lisp")
             (format stream "(cl:in-package #:clim-tests)~@
                             (setf *color-literals*
                                   '(#.(make-rgb-color 1/2 0.25 3/4) #.+red+ #.+ghost-white+))")
             (finish-output stream)
             (uiop:with-temporary-file (:pathname fasl :type "fasl")
               (compile-file source :output-file fasl :verbose nil :print nil)
               (load fasl)
               *color-literals*))))
    (destructuring-bind (color red white) (load-literals)
      (is (equal '(1/2 0.25 3/4) (color-components color)))
      (is (string= (princ-to-string (make-rgb-color 1/2 0.25 3/4)) (princ-to-string color)
                   :end1 30 :end2 30))
      (is (eq +red+ red))
      (is (eq +ghost-white+ white))
      (is (eq red (second (load-literals)))))))

(test argb32-from-ink.rounds
  "A pixel has the nearest levels to the components of an ink."
  (is (= #xFF804000 (climi::argb32-from-ink (make-rgb-color 1/2 1/4 0))))
  (is (= #x80FF0000 (climi::argb32-from-ink (compose-in +red+ (make-opacity 1/2)))))
  (loop for octet from 0 to 255
        do (is (= octet (ldb (byte 8 0) (climi::argb32-from-ink
                                         (make-gray-color (/ octet 255.0))))))))
