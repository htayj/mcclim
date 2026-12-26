;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;; Inks for page description languages.
;;;

(in-package #:clim-postscript)

(defvar *drawing-extent* (constantly nil)
  "A function which returns the native coordinates of the points of the current
drawing and the distance around them that it may cover.")

(defun resolve-ink (ink)
  (if (typep ink 'indirect-ink)
      (resolve-ink (indirect-ink-ink ink))
      ink))

(defun uniform-ink-p (ink)
  (typep ink '(or color opacity climi::uniform-compositum
               climi::everywhere-region climi::nowhere-region)))

(defun uniform-ink-values (ink)
  (if (typep ink 'climi::everywhere-region)
      (uniform-ink-values (resolve-ink +foreground-ink+))
      (climi::color-rgba ink)))

(defgeneric page-extent (medium)
  (:documentation "The part of the sheet of MEDIUM that may be seen.")
  (:method (medium)
    (let ((sheet (medium-sheet medium)))
      (untransform-region (sheet-native-transformation sheet)
                          (sheet-native-region (graft sheet)))))
  (:method ((medium postscript-medium))
    (let ((sheet (medium-sheet medium)))
      (if (eq :eps (device-type (port sheet)))
          (bounding-rectangle (stream-output-history sheet))
          (call-next-method)))))

(defun drawing-extent (medium)
  (multiple-value-bind (coordinates distance) (funcall *drawing-extent*)
    (region-intersection
     (untransform-region
      (medium-native-transformation medium)
      (loop for (x y) on coordinates by #'cddr
            minimize x into x1 minimize y into y1
            maximize x into x2 maximize y into y2
            finally (return (make-rectangle* (- x1 distance) (- y1 distance)
                                             (+ x2 distance) (+ y2 distance)))))
     (page-extent medium))))

(defun ink-picture (medium ink)
  "The array of ARGB values of INK for the current drawing, and its position in
the coordinates of the sheet. NIL when nothing of the drawing is seen."
  (let ((extent (drawing-extent medium)))
    (unless (region-equal extent +nowhere+)
      (with-bounding-rectangle* (x1 y1 x2 y2) extent
        (let* ((x (floor x1)) (y (floor y1))
               (width (max 1 (- (ceiling x2) x)))
               (height (max 1 (- (ceiling y2) y)))
               (array (make-array (list height width) :element-type '(unsigned-byte 32))))
          (dotimes (row height)
            (dotimes (column width)
              (setf (aref array row column)
                    (climi::%pattern-rgba-value ink (+ x column) (+ y row)))))
          (values array x y))))))

(defun picture-transformation (medium x y height)
  "From a picture with the origin at its lower left corner to native coordinates."
  (compose-transformations
   (medium-native-transformation medium)
   (make-transformation 1 0 0 -1 x (+ y height))))

(defun argb-components (value)
  (values (ldb (byte 8 16) value) (ldb (byte 8 8) value) (ldb (byte 8 0) value)
          (ldb (byte 8 24) value)))
