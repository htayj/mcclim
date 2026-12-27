(in-package #:mcclim-render)

;;; MAP-CONTOUR-COVERAGE finds how much of each pixel lies inside closed contours. A
;;; place is inside if the sum of their winding numbers there has a bit in common with
;;; the mask: any bit for the ink of a line, where a place that several contours cover
;;; counts once, and the lowest one for the odd-even rule of polygons.
;;;
;;; The rows are visited from top to bottom. The edges in a row are cut into pieces
;;; at the borders of the pixels. Each row is then visited from left to right with
;;; the profile of the row: the winding number at each height, given by the changes
;;; from top to bottom. The pieces to the left make up the profile, so a pixel
;;; needs only the profile and its own pieces.
;;;
;;; Ends of pieces that meet have the same coordinates to the last bit. So what
;;; they add to the profile cancels, and it stays short.

(deftype floats () '(simple-array double-float (*)))
(deftype indices () '(simple-array fixnum (*)))

(defconstant +exact-pieces+ 24
  "A pixel with more pieces than this is cut into strips of the same height, because
the number of crossings can grow with the square of the number of pieces.")

(defconstant +strips+ 64)

(defconstant +non-zero+ -1)
(defconstant +odd-even+ 1)

(defun make-floats (size)
  (make-array size :element-type 'double-float))

(defun make-indices (size &optional (initial-element -1))
  (make-array size :element-type 'fixnum :initial-element initial-element))

(defun grow (vector)
  (replace (make-array (* 2 (length vector))
                       :element-type (array-element-type vector))
           vector))

(defstruct (edge-table (:conc-name edges-)(:constructor make-edges
                      (size &aux (x1 (make-floats size)) (y1 (make-floats size))
                                 (x2 (make-floats size)) (y2 (make-floats size))
                                 (sign (make-indices size)))))
  "Edges that are not horizontal, from their upper to their lower end. SIGN is what
the winding number changes by from the left to the right of the edge."
  (count 0 :type fixnum)
  (x1 nil :type floats) (y1 nil :type floats)
  (x2 nil :type floats) (y2 nil :type floats)
  (sign nil :type indices))

(defstruct (pixel-row (:conc-name row-)
                      (:constructor make-row
                          (width mask
                           &aux (used (make-array width :element-type 'bit
                                                        :initial-element 0))
                                (heads (make-indices width)))))
  (mask +non-zero+ :type fixnum)
  ;; The pieces of each pixel are a linked list.
  (used nil :type simple-bit-vector)
  (heads nil :type indices)
  (count 0 :type fixnum)
  (nexts (make-indices 16) :type indices)
  (signs (make-indices 16) :type indices)
  (tops (make-floats 16) :type floats)
  (bottoms (make-floats 16) :type floats)
  (top-xs (make-floats 16) :type floats)
  (bottom-xs (make-floats 16) :type floats)
  ;; The profile, in the order of the heights.
  (profile-count 0 :type fixnum)
  (profile-ys (make-floats 16) :type floats)
  (profile-changes (make-indices 16) :type indices)
  ;; Used within one pixel only.
  (cuts (make-floats 64) :type floats)
  (strip-xs (make-floats 64) :type floats)
  (strip-signs (make-indices 64) :type indices))

(defmacro ensure-room (index row &rest accessors)
  `(when (= ,index (length (,(first accessors) ,row)))
     ,@(loop for accessor in accessors
             collect `(setf (,accessor ,row) (grow (,accessor ,row))))))

(defun contour-edges (contours transformation)
  "The edges of CONTOURS and their bounds, or NIL if there are none."
  (multiple-value-bind (mxx mxy myx myy tx ty)
      (climi::get-transformation transformation)
    (let ((edges (make-edges (reduce #'+ contours :key #'length)))
          (min-x most-positive-double-float) (max-x most-negative-double-float)
          (min-y most-positive-double-float) (max-y most-negative-double-float)
          (mxx (float mxx 1d0)) (mxy (float mxy 1d0))
          (myx (float myx 1d0)) (myy (float myy 1d0))
          (tx (float tx 1d0)) (ty (float ty 1d0)))
      (declare (type double-float min-x max-x min-y max-y mxx mxy myx myy tx ty)
               (optimize speed))
      (flet ((add (x1 y1 x2 y2 sign)
               (declare (type double-float x1 y1 x2 y2))
               (let ((index (edges-count edges)))
                 (setf (aref (edges-x1 edges) index) x1
                       (aref (edges-y1 edges) index) y1
                       (aref (edges-x2 edges) index) x2
                       (aref (edges-y2 edges) index) y2
                       (aref (edges-sign edges) index) sign
                       (edges-count edges) (1+ index)
                       min-x (min min-x x1 x2) max-x (max max-x x1 x2)
                       min-y (min min-y y1) max-y (max max-y y2)))))
        (dolist (contour contours)
          (let ((last (first (last (the list contour)))))
            (flet ((place (point)
                     (let ((x (car point)) (y (cdr point)))
                       (declare (type double-float x y))
                       (values (+ (* mxx x) (* mxy y) tx)
                               (+ (* myx x) (* myy y) ty)))))
              (when last
                (multiple-value-bind (from-x from-y) (place last)
                  (declare (type double-float from-x from-y))
                  (dolist (point contour)
                    (multiple-value-bind (x y) (place point)
                      (cond ((< from-y y) (add from-x from-y x y 1))
                            ((< y from-y) (add x y from-x from-y -1)))
                      (setf from-x x from-y y)))))))))
      (when (plusp (edges-count edges))
        (values edges min-x min-y max-x max-y)))))

;; Keep the double floats in registers between the row and pixel operations.
;; Otherwise even a straight edge boxes coordinates for every row it crosses.
#+sbcl
(declaim (inline change-profile pass-piece add-piece cut-into-pieces
                 profile-coverage strip-coverage pixel-cuts pixel-coverage))

(defun change-profile (row y change)
  (declare (type pixel-row row) (type double-float y) (type fixnum change)
           (optimize speed))
  (ensure-room (row-profile-count row) row row-profile-ys row-profile-changes)
  (let* ((ys (row-profile-ys row))
         (changes (row-profile-changes row))
         (count (row-profile-count row))
         (place (loop for index of-type fixnum from count above 0
                      while (< y (aref ys (1- index)))
                      finally (return index))))
    (declare (type fixnum place count))
    (cond ((or (zerop place) (/= y (aref ys (1- place))))
           (loop for index of-type fixnum from count above place
                 do (setf (aref ys index) (aref ys (1- index))
                          (aref changes index) (aref changes (1- index))))
           (setf (aref ys place) y
                 (aref changes place) change
                 (row-profile-count row) (1+ count)))
          ((zerop (incf (aref changes (1- place)) change))
           (loop for index of-type fixnum from place below count
                 do (setf (aref ys (1- index)) (aref ys index)
                          (aref changes (1- index)) (aref changes index)))
           (setf (row-profile-count row) (1- count))))
    nil))

(defun pass-piece (row top bottom sign)
  "Add a piece to the profile. All that follows lies to the right of it."
  (declare (type double-float top bottom) (type fixnum sign))
  (when (< top bottom)
    (change-profile row top sign)
    (change-profile row bottom (- sign))))

(defun add-piece (row column x1 y1 x2 y2 sign)
  (declare (type pixel-row row) (type fixnum column sign) (type double-float x1 y1 x2 y2)
           (optimize speed))
  (when (< y2 y1)
    (rotatef x1 x2)
    (rotatef y1 y2))
  (when (< y1 y2)
    (let ((index (row-count row)))
      (ensure-room index row row-nexts row-signs row-tops row-bottoms
                   row-top-xs row-bottom-xs)
      (setf (aref (row-nexts row) index) (aref (row-heads row) column)
            (aref (row-heads row) column) index
            (aref (row-used row) column) 1
            (aref (row-signs row) index) sign
            (aref (row-tops row) index) y1
            (aref (row-bottoms row) index) y2
            (aref (row-top-xs row) index) x1
            (aref (row-bottom-xs row) index) x2
            (row-count row) (1+ index))))
  nil)

(defun cut-into-pieces (row left right x1 y1 x2 y2 sign)
  "Add the part of an edge within a row. X1 is not greater than X2."
  (declare (type pixel-row row) (type fixnum left right sign)
           (type double-float x1 y1 x2 y2) (optimize speed))
  (let ((x x1) (y y1)
        (start (float left 1d0))
        (end (float right 1d0))
        (slope (if (< x1 x2) (/ (- y2 y1) (- x2 x1)) 0d0)))
    (declare (type double-float x y slope))
    (flet ((height (x)
             (declare (type double-float x))
             (let ((y (+ y1 (* slope (- x x1)))))
               (if (< y1 y2) (max y1 (min y2 y)) (max y2 (min y1 y))))))
      (declare (inline height))
      (when (< x start)
        (let ((next (if (<= x2 start) y2 (height start))))
          (pass-piece row (min y next) (max y next) sign)
          (setf x start y next)))
      (when (<= start x2)
        (loop while (< x end)
              do (let* ((column (truncate (the (double-float 0d0 1d9) x)))
                        (border (float (1+ column) 1d0)))
                   (when (<= x2 border)
                     (add-piece row (- column left) x y x2 y2 sign)
                     (return))
                   (let ((next (height border)))
                     (add-piece row (- column left) x y border next sign)
                     (setf x border y next))))))))

(declaim (inline inside-p))
(defun inside-p (row winding)
  (declare (type pixel-row row) (type fixnum winding))
  (logtest (row-mask row) winding))

(defun profile-coverage (row bottom)
  (declare (type pixel-row row) (type double-float bottom) (optimize speed))
  (let ((coverage 0d0) (winding 0))
    (declare (type double-float coverage) (type fixnum winding))
    (dotimes (index (row-profile-count row) coverage)
      (incf winding (aref (row-profile-changes row) index))
      (when (inside-p row winding)
        (incf coverage (- (if (= (1+ index) (row-profile-count row))
                              bottom
                              (aref (row-profile-ys row) (1+ index)))
                          (aref (row-profile-ys row) index)))))))

(declaim (inline piece-x))
(defun piece-x (row index y)
  (declare (type pixel-row row) (type fixnum index) (type double-float y))
  (let ((top (aref (row-tops row) index))
        (x (aref (row-top-xs row) index)))
    (+ x (* (- (aref (row-bottom-xs row) index) x)
            (/ (- y top) (- (aref (row-bottoms row) index) top))))))

(defun strip-coverage (row first left y)
  "The part of a horizontal line at Y through a pixel that lies inside."
  (declare (type pixel-row row) (type fixnum first) (type double-float left y)
           (optimize speed))
  (let ((xs (row-strip-xs row))
        (signs (row-strip-signs row))
        (count 0)
        (winding (loop for index of-type fixnum below (row-profile-count row)
                       while (< (aref (row-profile-ys row) index) y)
                       sum (aref (row-profile-changes row) index) of-type fixnum))
        (coverage 0d0)
        (last left))
    (declare (type fixnum count winding) (type double-float coverage last))
    (loop for index of-type fixnum = first then (aref (row-nexts row) index)
          until (minusp index)
          do (when (< (aref (row-tops row) index) y (aref (row-bottoms row) index))
               (ensure-room count row row-strip-xs row-strip-signs)
               (setf xs (row-strip-xs row) signs (row-strip-signs row))
               (let ((x (piece-x row index y))
                     (place count))
                 (declare (type fixnum place))
                 (loop while (and (plusp place) (< x (aref xs (1- place))))
                       do (setf (aref xs place) (aref xs (1- place))
                                (aref signs place) (aref signs (1- place)))
                          (decf place))
                 (setf (aref xs place) x
                       (aref signs place) (aref (row-signs row) index))
                 (incf count))))
    (dotimes (index count)
      (when (inside-p row winding)
        (incf coverage (- (aref xs index) last)))
      (setf last (aref xs index))
      (incf winding (aref signs index)))
    (if (inside-p row winding)
        (+ coverage (- (+ left 1d0) last))
        coverage)))

(defun crossing-height (row a b)
  "The height at which two pieces cross, or NIL."
  (declare (type pixel-row row) (type fixnum a b) (optimize speed))
  (let ((top (max (aref (row-tops row) a) (aref (row-tops row) b)))
        (bottom (min (aref (row-bottoms row) a) (aref (row-bottoms row) b))))
    (when (< top bottom)
      (let ((above (- (piece-x row a top) (piece-x row b top)))
            (below (- (piece-x row a bottom) (piece-x row b bottom))))
        (when (or (< above 0d0 below) (< below 0d0 above))
          (+ top (* (- bottom top) (/ above (- above below)))))))))

(defun pixel-cuts (row first top bottom)
  "Collect the heights between which the pieces of a pixel do not end or cross."
  (declare (type pixel-row row) (type fixnum first) (type double-float top bottom)
           (optimize speed))
  (let ((count 0))
    (declare (type fixnum count))
    (flet ((cut (y)
             (declare (type double-float y))
             (ensure-room count row row-cuts)
             (let ((cuts (row-cuts row))
                   (place count))
               (declare (type fixnum place))
               (loop while (and (plusp place) (< y (aref cuts (1- place))))
                     do (setf (aref cuts place) (aref cuts (1- place)))
                        (decf place))
               (setf (aref cuts place) y)
               (incf count))))
      (cut top)
      (cut bottom)
      (dotimes (index (row-profile-count row))
        (cut (aref (row-profile-ys row) index)))
      (loop for a of-type fixnum = first then (aref (row-nexts row) a)
            until (minusp a)
            do (cut (aref (row-tops row) a))
               (cut (aref (row-bottoms row) a))
               (loop for b of-type fixnum = (aref (row-nexts row) a)
                       then (aref (row-nexts row) b)
                     until (minusp b)
                     do (let ((y (crossing-height row a b)))
                          (when y
                            (cut y))))))
    count))

(defun pixel-coverage (row first left top bottom)
  "The part of a pixel that lies inside. FIRST is its first piece."
  (declare (type pixel-row row) (type fixnum first) (type double-float left top bottom)
           (optimize speed))
  (let ((pieces (loop for index of-type fixnum = first then (aref (row-nexts row) index)
                      until (minusp index)
                      count t))
        (coverage 0d0))
    (declare (type double-float coverage))
    (cond ((and (= pieces 1)
                (or (zerop (row-profile-count row))
                    (and (= (row-profile-count row) 1)
                         (= top (aref (row-profile-ys row) 0)))))
           (let* ((winding (if (zerop (row-profile-count row))
                               0
                               (aref (row-profile-changes row) 0)))
                  (x (/ (+ (aref (row-top-xs row) first) (aref (row-bottom-xs row) first))
                        2d0))
                  (right (* (- (aref (row-bottoms row) first) (aref (row-tops row) first))
                            (- (+ left 1d0) x))))
             (declare (type fixnum winding))
             (when (inside-p row winding)
               (incf coverage (- 1d0 right)))
             (when (inside-p row (+ winding (aref (row-signs row) first)))
               (incf coverage right))))
          ((<= pieces +exact-pieces+)
           (let ((count (pixel-cuts row first top bottom)))
             (declare (type fixnum count))
             (loop with cuts = (row-cuts row)
                   for index of-type fixnum from 1 below count
                   for from = (aref cuts (1- index))
                   for to = (aref cuts index)
                   do (when (< from to)
                        (incf coverage
                              (* (- to from)
                                 (the double-float
                                      (strip-coverage row first left
                                                      (/ (+ from to) 2d0)))))))))
          (t
           (dotimes (strip +strips+)
             (incf coverage
                   (/ (the double-float
                           (strip-coverage row first left
                                           (+ top (/ (+ strip 0.5d0) +strips+))))
                      +strips+)))))
    coverage))

(declaim (inline coverage-alpha))
(defun coverage-alpha (coverage)
  ;; The addend keeps rounding from making a whole pixel or a half less than that.
  (declare (type double-float coverage))
  (max 0 (min 255 (the fixnum (truncate (+ (* 256 coverage) 1d-6))))))

(defun sweep-row (row left y function)
  "Call FUNCTION on the pixels of a row that has all its pieces, and empty the row."
  (declare (type pixel-row row) (type fixnum left y)
           (type (function (fixnum fixnum fixnum) *) function) (optimize speed))
  (let* ((used (row-used row))
         (top (float y 1d0))
         (bottom (+ top 1d0))
         (width (length used))
         (column 0))
    (declare (type fixnum column))
    (loop
      (let* ((next (or (position 1 used :start column) width))
             (alpha (if (or (= next column) (zerop (row-profile-count row)))
                        0
                        (coverage-alpha (profile-coverage row bottom)))))
        (declare (type fixnum next))
        (unless (zerop alpha)
          (loop for x of-type fixnum from column below next
                do (funcall function (+ left x) y alpha)))
        (when (= next width)
          (return))
        (let* ((first (aref (row-heads row) next))
               (alpha (coverage-alpha (pixel-coverage row first (float (+ left next) 1d0)
                                                      top bottom))))
          (unless (zerop alpha)
            (funcall function (+ left next) y alpha))
          (loop for index of-type fixnum = first then (aref (row-nexts row) index)
                until (minusp index)
                do (pass-piece row (aref (row-tops row) index) (aref (row-bottoms row) index)
                               (aref (row-signs row) index)))
          (setf (aref used next) 0
                (aref (row-heads row) next) -1
                column (1+ next)))))
    (setf (row-count row) 0
          (row-profile-count row) 0)
    nil))

(defun map-edge-coverage (edges mask left top right bottom function)
  (declare (type edge-table edges) (type fixnum mask left top right bottom)
           (type function function) (optimize speed))
  (let* ((count (edges-count edges))
         (row (make-row (- right left) mask))
         (starts (make-indices (- bottom top)))
         (nexts (make-indices count))
         (active (make-indices count))
         (active-count 0)
         (x1s (edges-x1 edges)) (y1s (edges-y1 edges))
         (x2s (edges-x2 edges)) (y2s (edges-y2 edges)))
    (declare (type fixnum active-count))
    (dotimes (index count)
      (when (and (< (aref y1s index) bottom) (< top (aref y2s index)))
        (let ((start (truncate (the (double-float 0d0 1d9)
                                    (- (max (aref y1s index) (float top 1d0)) top)))))
          (setf (aref nexts index) (aref starts start)
                (aref starts start) index))))
    (loop for y of-type fixnum from top below bottom
          for from = (float y 1d0)
          for to = (+ from 1d0)
          for kept of-type fixnum = 0
          do (loop for index of-type fixnum = (aref starts (- y top))
                     then (aref nexts index)
                   until (minusp index)
                   do (setf (aref active active-count) index)
                      (incf active-count))
             (dotimes (place active-count)
               (let* ((index (aref active place))
                      (x1 (aref x1s index)) (y1 (aref y1s index))
                      (x2 (aref x2s index)) (y2 (aref y2s index))
                      (sign (aref (edges-sign edges) index)))
                 (flet ((edge-x (y)
                          (declare (type double-float y))
                          (cond ((<= y y1) x1)
                                ((<= y2 y) x2)
                                (t (+ x1 (* (- x2 x1) (/ (- y y1) (- y2 y1))))))))
                   (declare (inline edge-x))
                   (let ((upper (max from y1)) (lower (min to y2))
                         (upper-x (edge-x from)) (lower-x (edge-x to)))
                     (if (<= upper-x lower-x)
                         (cut-into-pieces row left right upper-x upper lower-x lower sign)
                         (cut-into-pieces row left right lower-x lower upper-x upper sign))
                     (when (< to y2)
                       (setf (aref active kept) index)
                       (incf kept))))))
             (setf active-count kept)
             (sweep-row row left y function))))

(defun map-contour-coverage (contours mask transformation x1 y1 x2 y2 function)
  "Call FUNCTION with the column, the row and the alpha value from 1 to 255 of each
pixel from X1 Y1 below X2 Y2 that lies at least partly inside CONTOURS. The values are the
first column and row and the ones after the last of a rectangle around these pixels."
  (declare (type image-index x1 y1) (type image-dimension x2 y2))
  (multiple-value-bind (edges min-x min-y max-x max-y)
      (contour-edges contours transformation)
    (when (and edges (plusp max-x) (plusp max-y))
      (flet ((pixel-index (value)
               (floor (alexandria:clamp value 0 +image-dimension-limit+))))
        (let ((left (max x1 (pixel-index min-x)))
              (top (max y1 (pixel-index min-y)))
              (right (min x2 (1+ (pixel-index max-x))))
              (bottom (min y2 (1+ (pixel-index max-y)))))
          (when (and (< left right) (< top bottom))
            (map-edge-coverage edges mask left top right bottom function)
            (return-from map-contour-coverage (values left top right bottom)))))))
  (values 0 0 0 0))
