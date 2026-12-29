;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 1998-2000 Michael McDonald <mikemac@mikemac.com>
;;;  (c) Copyright 2000-2014 Robert Strandh <robert.strandh@gmail.com>
;;;  (c) Copyright 1998-2002 Gilbert Baumann <unk6@rz.uni-karlsruhe.de>
;;;  (c) Copyright 2016-2018 Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------

;;; Patterns are a bounded rectangular arrangements of designs, like a
;;; checkboard. Pattern may be transformed and composed with other designs.
;;;
;;; Extensions:
;;;
;;;   IMAGE-PATTERN                                                      [class]
;;;
;;;      Represents a raster image.
;;;
;;;   TRANSFORMED-PATTERN                                                [class]
;;;
;;;      Represents a pattern which was transformed. May be recursive - pattern
;;;      which is transformed may be another transformed-pattern.
;;;
;;;   RECTANGULAR-TILE-DESIGN tile                                      [method]
;;;
;;;      Returns a design used in the rectangular tile.
;;;
;;; Internals (i.e for use by a backend):
;;;
;;;   %ARRAY-PATTERN                                                     [class]
;;;
;;;      Base class for other all patterns which are based on an array having
;;;      pattern size. In case of transformations we start from that array.
;;;      Array is immutable, transformation should allocate its own array when
;;;      needed.
;;;
;;;   %RGBA-PATTERN                                                      [class]
;;;
;;;      Internal class. Its purpose is to hold cached precomputed RGBA array
;;;      for other patterns (so we collapse designs used as inks and opacities
;;;      into their final values). Computing such an array is not necessarily
;;;      trivial, for instance an INDEXED-PATTERN may have a RECTANGULAR-TILE as
;;;      one of its designs, in which case we "blit" rectangular tile instead of
;;;      simple color to all original array elements pointing at the tile. In
;;;      case of transformations this pattern should contain final (possibly
;;;      interpolated) values. This instance may be computed lazily and cached.
;;;
;;;   %RGBA-VALUE ink                                                 [function]
;;;
;;;      Collapses ink into a single RGBA value. Use only on uniform designs.
;;;
;;;   %PATTERN-RGBA-VALUE pattern x y                                 [function]
;;;
;;;      Returns pattern color in RGBA for a point [X,Y]. Unoptimized
;;;      implementation of %COLLAPSE-PATTERN may use that function.
;;;
;;;   %COLLAPSE-PATTERN pattern x y w h                               [function]
;;;
;;;      Takes an arbitrary design and returns an IMAGE.
;;;
;;; Note: rectangular-tile is an "infinite" pattern which has a special
;;; treatment for drawing. That is a consequence of wording in 14.2: "To create
;;; an infinite pattern, apply make-rectangular-tile to a pattern".
;;;
;;; Q: Should pattern be a region?
;;;
;;;    That could make the pattern composition easier. Patterns should certainly
;;;    implement bounding-rectangle protocol. In case of rectangular-tile it
;;;    should work on its base design size (and a transformation).
;;;
;;; A: This is implied by the fact that it is advised to use TRANSFORM-REGION on
;;;    a pattern in order to transform it. See 14.5.
;;;
;;; Q: Should a pattern which is not transformed have a starting position?
;;;
;;;    Most transformations on patterns will revolve around moving them. If we
;;;    decide that pattern is a region it could be useful.

(in-package #:clim-internals)

(defclass %array-pattern (pattern)
  ((array :initarg :array :reader pattern-array))
  (:documentation "Abstract class for all patterns based on an array (indexed
pattern, stencil, image etc)."))

(defmethod print-object ((object %array-pattern) stream)
  (print-unreadable-object (object stream :type t :identity nil)
    (format stream ":WIDTH ~s :HEIGHT ~S"
            (pattern-width object)
            (pattern-height object))))

(defmethod pattern-width ((pattern %array-pattern))
  (array-dimension (pattern-array pattern) 1))

(defmethod pattern-height ((pattern %array-pattern))
  (array-dimension (pattern-array pattern) 0))

(defmethod bounding-rectangle* ((pattern %array-pattern))
  (let ((width (pattern-width pattern))
        (height (pattern-height pattern)))
    (values 0 0 width height)))

(defclass %rgba-pattern (%array-pattern)
  ((array :type (simple-array (unsigned-byte 32) 2)))
  (:documentation "Helper class of RGBA result of another pattern."))

(defmethod design-ink ((pattern %rgba-pattern) x y)
  (let ((array (pattern-array pattern)))
    (declare (type (array (unsigned-byte 32) 2) array))
    (if (array-in-bounds-p array y x)
        (argb32-to-ink (aref array y x))
        +transparent-ink+)))


;;; Rectangular patterns

(defclass indexed-pattern (%array-pattern)
  ((designs :initarg :designs :reader pattern-designs))
  (:documentation "Indexed pattern maps numbers in array to designs."))

(defun make-pattern (array designs)
  (check-type array array)
  (check-type designs sequence)
  (if (emptyp designs)
      (make-instance 'image-pattern :array array)
      (make-instance 'indexed-pattern :array array :designs designs)))

(defmethod design-ink ((pattern indexed-pattern) x y)
  (let ((array (pattern-array pattern)))
    ;; An INDEXED-PATTERN may be used as a design in a RECTANGULAR-TILE. If it
    ;; is bigger than our pattern we return +transparent-ink+.
    (if (array-in-bounds-p array y x)
        (elt (pattern-designs pattern) (aref array y x))
        +transparent-ink+)))

(defclass stencil (%array-pattern)
  ((array :type (simple-array (single-float 0.0f0 1.0f0) 2)))
  (:documentation "Stencil pattern provides opacity mask."))

(defun make-stencil (array)
  (make-instance 'stencil :array array))

(defmethod design-ink ((pattern stencil) x y)
  (let ((array (pattern-array pattern)))
    (if (array-in-bounds-p array y x)
        (make-opacity (aref array y x))
        +transparent-ink+)))

;;; If we had wanted to convert stencil to indexed array these functions would
;;; come handy what would not serve much purpose though.
#+(or)
(defun indexed-pattern-array ((pattern stencil))
  (let ((array (make-array (list (pattern-height pattern)
                                 (pattern-width pattern)))))
    (dotimes (i (pattern-height pattern))
      (dotimes (j (pattern-width pattern))
        (setf (aref array i j) (+ (* i (array-dimension array 1)) j))))
    array))

#+(or)
(defun indexed-pattern-designs ((pattern stencil))
  (with-slots (array) pattern
    (let ((designs (make-array (* (pattern-height pattern)
                                  (pattern-width pattern)))))
      (dotimes (i (length designs))
        (setf (aref designs i) (make-opacity (row-major-aref array i))))
      array)))

(defclass %ub8-stencil (%array-pattern)
  ((array :type (simple-array (unsigned-byte 8) 2)))
  (:documentation "Internal class analogous to a stencil, but whose
array is of type (unsigned-byte 8), rather than a float from 0 to
1."))

(defclass rectangular-tile (pattern)
  ((width  :initarg :width   :reader pattern-width)
   (height :initarg :height  :reader pattern-height)
   (design :initarg :design  :reader rectangular-tile-design))
  (:documentation "Rectangular tile repeats a rectangular portion of a design
throughout the drawing plane. This is most commonly used with patterns."))

(defun make-rectangular-tile (design width height)
  (make-instance 'rectangular-tile
                 :width  width
                 :height height
                 :design design))

(defmethod design-ink ((pattern rectangular-tile) x y
                       &aux
                         (x (mod x (pattern-width pattern)))
                         (y (mod y (pattern-height pattern))))
  (design-ink (rectangular-tile-design pattern) x y))

(defmethod bounding-rectangle* ((pattern rectangular-tile))
  (values 0 0 (pattern-width pattern) (pattern-height pattern)))


;;; Bitmap images (from files)
;;;
;;; Based on CLIM 2.2, with an extension permitting the definition of
;;; new image formats by the user.

(defclass image-pattern (%rgba-pattern) ()
  (:documentation "RGBA pattern. Class defined for specialization. Instances of
this class may be returned by MAKE-PATTERN-FROM-BITMAP-FILE."))

(defvar *bitmap-file-readers* (make-hash-table :test 'equalp)
  "A hash table mapping keyword symbols naming bitmap image formats to a
function that can read an image of that format. The functions will be called
with one argument, the pathname of the file to be read. The functions should
return two values as per READ-BITMAP-FILE.")

(defvar *bitmap-file-writers* (make-hash-table :test 'equalp)
  "A hash table mapping keyword symbols naming bitmap image formats to a
function that can write an image of that format. The functions will be called
with two arguments, the image pattern and the pathname to which the file to be
wrote. The functions should return the pathname.")

(defmacro define-bitmap-file-reader (bitmap-format (&rest args) &body body)
  "Define a method for reading bitmap images of format BITMAP-FORMAT that will
be used by READ-BITMAP-FILE and MAKE-PATTERN-FROM-BITMAP-FILE. BODY should
return two values as per `read-bitmap-file'."
  `(setf (gethash ,bitmap-format *bitmap-file-readers*)
         #'(lambda (,@args) ,@body)))

(defmacro define-bitmap-file-writer (format (&rest args) &body body)
  "Define a method for writing bitmap images of format FORMAT that will be used
by WRITE-BITMAP-FILE. BODY should return a pathname written."
  `(setf (gethash ,format *bitmap-file-writers*)
         #'(lambda (,@args) ,@body)))

(defun bitmap-format-supported-p (format)
  "Return true if FORMAT is supported by READ-BITMAP-FILE."
  (not (null (gethash format *bitmap-file-readers*))))

(defun bitmap-output-supported-p (format)
  "Return true if FORMAT is supported by WRITE-BITMAP-FILE."
  (not (null (gethash format *bitmap-file-writers*))))

(define-condition unsupported-bitmap-format (simple-error) ()
  (:default-initargs :format-control "Unsupported bitmap format")
  (:documentation "This condition is signaled when trying to read or write a
bitmap file whose format is not supported." ))

(defgeneric read-bitmap-file (type pathname &key &allow-other-keys)
  (:documentation "Read a bitmap file named by PATHNAME. TYPE is a keyword symbol
naming the bitmap file format, and methods may be specialized on it. The default
method uses the readers defined by CLIM-EXTENSIONS:DEFINE-BITMAP-FILE-READER.

Two values are returned: pattern of type IMAGE-PATTERN or if the second value is
non-NIL returns INDEXED-PATTERN and design-inks for it.")
  (:method (type pathname &key &allow-other-keys)
    (funcall (or (gethash type *bitmap-file-readers*)
                 (and (eq type :x11) (gethash :bitmap *bitmap-file-readers*))
                 (gethash :fallback *bitmap-file-readers*)
                 (error 'unsupported-bitmap-format
                        :format-control "Load mcclim-bitmaps to read image files."))
             (truename pathname))))

(defun pixel-pattern (array)
  (make-instance 'image-pattern
                 :array (if (typep array '(simple-array (unsigned-byte 32) (* *)))
                            array
                            (let ((pixels (make-array (array-dimensions array)
                                                      :element-type '(unsigned-byte 32))))
                              (dotimes (index (array-total-size array) pixels)
                                (setf (row-major-aref pixels index)
                                      (row-major-aref array index)))))))

(defun write-bitmap-file (pathname array &key designs (format :bitmap))
  "Write ARRAY to the file named by PATHNAME, or to a stream. DESIGNS are the inks that the
elements of ARRAY number. Without them the elements are pixels, as READ-BITMAP-FILE returns
them, or for the format :BITMAP the numbers 0 and 1."
  (make-bitmap-file-from-pattern pathname
                                 (if (emptyp designs)
                                     (pixel-pattern array)
                                     (make-pattern array designs))
                                 :format format))

(defun make-bitmap-file-from-pattern (pathname image &key (format :bitmap))
  "Write the pattern IMAGE to the file named by PATHNAME, or to a stream. FORMAT is a keyword
symbol naming a format of CLIM-EXTENSIONS:DEFINE-BITMAP-FILE-WRITER. Returns PATHNAME."
  (funcall (or (gethash format *bitmap-file-writers*)
               (and (eq format :x11) (gethash :bitmap *bitmap-file-writers*))
               (gethash :fallback *bitmap-file-writers*)
               (error 'unsupported-bitmap-format
                      :format-control "Load mcclim-bitmaps to write image files."))
           image pathname))

(defun make-pattern-from-bitmap-file
    (pathname &rest args &key designs (format :x11) (type format) &allow-other-keys)
  "Read a bitmap file named by PATHNAME. TYPE is a keyword symbol naming the
bitmap file format. FORMAT is another name for TYPE. All other keyword arguments
are passed to READ-BITMAP-FILE. Returns a pattern representing this file."
  (with-keywords-removed (args (:designs :format :type))
    (multiple-value-bind (array read-designs)
        (apply #'read-bitmap-file type pathname args)
      (if read-designs
          (make-pattern array (or designs read-designs))
          (make-instance 'image-pattern :array array)))))


;;; Transformed patterns

(defclass transformed-pattern (transformed-design pattern) ())

;;; This may be cached in a transformed-pattern slot. -- jd 2018-09-24
(defmethod bounding-rectangle* ((pattern transformed-pattern))
  (let* ((source-pattern (transformed-design-design pattern))
         (transformation (transformed-design-transformation pattern)))
    (bounding-rectangle* (transform-region transformation
                                           (bounding-rectangle source-pattern)))))

(defmethod pattern-width ((pattern transformed-pattern)
                          &aux
                            (pattern* (transformed-design-design pattern))
                            (transformation (transformed-design-transformation pattern))
                            (width (pattern-width pattern*))
                            (height (pattern-height pattern*))
                            (rectangle (make-rectangle* 0 0 width height)))
  (bounding-rectangle-width (transform-region transformation rectangle)))

(defmethod pattern-height ((pattern transformed-pattern)
                           &aux
                             (pattern* (transformed-design-design pattern))
                             (transformation (transformed-design-transformation pattern))
                             (width (pattern-width pattern*))
                             (height (pattern-height pattern*))
                             (rectangle (make-rectangle* 0 0 width height)))
  (bounding-rectangle-height (transform-region transformation rectangle)))

(defmethod transform-region (transformation (design pattern))
  (let ((old-transformation (transformed-design-transformation design)))
    (make-instance 'transformed-pattern
                   :design (transformed-design-design design)
                   :transformation (compose-transformations transformation old-transformation ))))

(defmethod design-ink ((design transformed-design) x y)
  (let* ((source-pattern (transformed-design-design design))
         (transformation (transformed-design-transformation design))
         (inv-tr (invert-transformation transformation)))
    ;; The centre of a pixel decides which cell covers it. One between two cells belongs to the
    ;; cell on its left or above it, like the edge of a filled shape. The offset is 511/1024.
    (multiple-value-bind (x y)
        (transform-position inv-tr (+ x 0.4990234375) (+ y 0.4990234375))
      (design-ink source-pattern (floor x) (floor y)))))

(defmethod pattern-array ((self transformed-design))
  (pattern-array (transformed-design-design self)))


;;; Utilities

(declaim (ftype (function (t) (values (unsigned-byte 32) &optional)) %rgba-value))
(defun %rgba-value (element)
  "Helper function collapsing uniform design into 4-byte RGBA value."
  (etypecase element
    ((unsigned-byte 32) element)
    ;; Uniform-compositium is a masked-compositum rgb + opacity
    ((or color opacity uniform-compositum)
     (argb32-from-ink element))
    (indirect-ink
     (%rgba-value (indirect-ink-ink element)))
    (everywhere-region
     (%rgba-value *foreground-ink*))))

(defun %pattern-rgba-value (pattern x y)
  (let ((ink (design-ink pattern x y)))
    (if (eq ink pattern)
        (%rgba-value ink)
        (%pattern-rgba-value ink x y))))

(defun %collapse-pattern (design x0 y0 width height)
  (when (and (typep design '%rgba-pattern)
             (zerop x0)
             (zerop y0)
             (= width (pattern-width design))
             (= height (pattern-height design)))
    (return-from %collapse-pattern design))
  (let* ((x0 (floor (+ x0 .5)))
         (y0 (floor (+ y0 .5)))
         (width (floor (+ width .5)))
         (height (floor (+ height .5)))
         (array (make-array (list height width)
                            :element-type '(unsigned-byte 32))))
    (loop for i from 0 below width
          for x from x0 do
            (loop for j below height
                  for y from y0 do
        (setf (aref array j i) (%pattern-rgba-value design x y))))
    (make-instance '%rgba-pattern :array array)))

(defun image-of-pattern (pattern)
  "An image pattern with the colors of PATTERN, for a backend that hands it to a window
system. Nothing is drawn there, so the foreground is black and the background white."
  (etypecase pattern
    (image-pattern pattern)
    (pattern
     (let ((*foreground-ink* +black+)
           (*background-ink* +white+))
       (with-bounding-rectangle* (x y :width width :height height) pattern
         (make-instance 'image-pattern
                        :array (pattern-array
                                (%collapse-pattern pattern x y width height))))))))
