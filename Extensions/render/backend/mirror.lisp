(in-package #:mcclim-render)

(defclass image-mirror-mixin ()
  ((image
    :initform nil
    :accessor image-mirror-image)
   (image-lock
    :initform (clim-sys:make-lock "image"))))

(defparameter *most-image-changes* 32
  "The number of rectangles above which a mirror notes only the rectangle around them.")

(defclass flushed-image-mirror-mixin (image-mirror-mixin)
  ((changes
    :initform (make-array (* 4 *most-image-changes*) :element-type 'fixnum)
    :type (simple-array fixnum (*))
    :documentation "The first and the next to last column and row of each rectangle.")
   (change-count
    :initform 0
    :type fixnum))
  (:documentation "A mirror whose image is copied to a window from time to time. It
notes which parts of the image have changed since then."))

(defmethod image-mirror-image ((sheet sheet))
  (when-let ((mirror (sheet-mirror sheet)))
    (image-mirror-image mirror)))

(defmethod (setf image-mirror-image) (image (sheet sheet))
  (when-let ((mirror (sheet-mirror sheet)))
    (setf (image-mirror-image mirror) image)))

(defmacro with-image-locked ((mirror) &body body)
  `(clim-sys:with-lock-held ((slot-value ,mirror 'image-lock))
     ,@body))

;;; implementation

(defun %set-image-region (mirror region)
  (let ((image (image-mirror-image mirror)))
    (with-bounding-rectangle* (:width w :height h) region
      (setf w (ceiling w))
      (setf h (ceiling h))
      (if (or (null image)
              (/= w (pattern-width image))
              (/= h (pattern-height image)))
          (%create-mirror-image mirror w h)
          image))))

(defmethod %create-mirror-image (mirror width height)
  (setf width (ceiling width))
  (setf height (ceiling height))
  (let ((new-image  (make-image width height)))
    (setf (image-mirror-image mirror) new-image)
    new-image))

(defmethod %create-mirror-image :after ((mirror flushed-image-mirror-mixin) width height)
  (declare (ignore width height))
  (setf (slot-value mirror 'change-count) 0))

(defgeneric note-image-change (mirror x1 y1 x2 y2)
  (:documentation "Note that pixels from column X1 and row Y1 below X2 and Y2 are new. The
image is locked.")
  (:method (mirror x1 y1 x2 y2)
    (declare (ignore mirror x1 y1 x2 y2))))

(defmethod note-image-change ((mirror flushed-image-mirror-mixin) x1 y1 x2 y2)
  (declare (type fixnum x1 y1 x2 y2))
  (when (and (< x1 x2) (< y1 y2))
    (with-slots (changes change-count) mirror
      (let* ((changes changes)
             (count change-count)
             (end (* 4 count)))
        (declare (type (simple-array fixnum (*)) changes)
                 (type fixnum count end))
        (flet ((store (place x1 y1 x2 y2)
                 (setf (aref changes place) x1
                       (aref changes (+ place 1)) y1
                       (aref changes (+ place 2)) x2
                       (aref changes (+ place 3)) y2)))
          (loop for place of-type fixnum from 0 below end by 4
                for a = (aref changes place)
                for b = (aref changes (+ place 1))
                for c = (aref changes (+ place 2))
                for d = (aref changes (+ place 3))
                do (cond ((and (<= a x1) (<= b y1) (<= x2 c) (<= y2 d))
                          (return-from note-image-change))
                         ((and (<= x1 a) (<= y1 b) (<= c x2) (<= d y2))
                          (store place x1 y1 x2 y2)
                          (return-from note-image-change))))
          (cond ((< end (length changes))
                 (store end x1 y1 x2 y2)
                 (setf change-count (1+ count)))
                (t
                 (loop for place of-type fixnum from 0 below end by 4
                       do (minf x1 (aref changes place))
                          (minf y1 (aref changes (+ place 1)))
                          (maxf x2 (aref changes (+ place 2)))
                          (maxf y2 (aref changes (+ place 3))))
                 (store 0 x1 y1 x2 y2)
                 (setf change-count 1))))))))

(defun note-image-region (mirror region)
  (with-bounding-rectangle* (x1 y1 x2 y2) region
    (note-image-change mirror (floor x1) (floor y1) (ceiling x2) (ceiling y2))))

(defun image-changed-p (mirror)
  (plusp (slot-value mirror 'change-count)))

(defun map-over-image-changes (function mirror)
  "Forget the changes of the image and call FUNCTION with X1, Y1, X2 and Y2 of each
rectangle, clipped to the image. The image is locked."
  (with-slots (changes change-count) mirror
    (let* ((image (image-mirror-image mirror))
           (width (if image (pattern-width image) 0))
           (height (if image (pattern-height image) 0)))
      (loop repeat (shiftf change-count 0)
            for place from 0 by 4
            for x1 = (max 0 (aref changes place))
            for y1 = (max 0 (aref changes (+ place 1)))
            for x2 = (min width (aref changes (+ place 2)))
            for y2 = (min height (aref changes (+ place 3)))
            when (and (< x1 x2) (< y1 y2))
              do (funcall function x1 y1 x2 y2)))))

;;; XXX: this is used for scroll
(defun %draw-image (target source x y width height to-x to-y)
  (with-image-locked (target)
    (let* ((src-image (image-mirror-image source))
           (dst-image (image-mirror-image target))
           (region (copy-image src-image x y width height dst-image to-x to-y)))
      (note-image-region target region))))

(defun %fill-image-mask (mirror x1 y1 x2 y2 ink clip-region
                         stencil x-dest y-dest)
  (with-image-locked (mirror)
    (when-let ((image (image-mirror-image mirror)))
      (fill-image-mask (pattern-array image) ink x1 y1 x2 y2 clip-region
                       (pattern-array stencil) x-dest y-dest))))

(defun %fill-image (mirror x1 y1 x2 y2 ink clip-region)
  (with-image-locked (mirror)
    (when-let ((image (image-mirror-image mirror)))
      (let ((region (fill-image (pattern-array image)
                                ink x1 y1 x2 y2 clip-region)))
        (note-image-region mirror region)))))

(defun %clear-image (mirror x1 y1 x2 y2 ink clip-region)
  (with-image-locked (mirror)
    (when-let ((image (image-mirror-image mirror)))
      (let ((region (clear-image (pattern-array image)
                                 ink x1 y1 x2 y2 clip-region)))
        (note-image-region mirror region)))))

(defun %fill-paths (mirror paths transformation region ink)
  (with-image-locked (mirror)
    (when-let ((image (image-mirror-image mirror)))
      (let ((region (fill-paths image ink paths transformation region)))
        (note-image-region mirror region)))))

(defun %stroke-paths (medium mirror paths line-style transformation region ink)
  (with-image-locked (mirror)
    (when-let ((image (image-mirror-image mirror)))
      (let ((region (stroke-paths medium image ink paths line-style
                                  transformation region)))
        (note-image-region mirror region)))))
