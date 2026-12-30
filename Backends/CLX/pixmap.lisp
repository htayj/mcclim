(in-package #:clim-clx)

;;; Pixmap

(defun %allocate-pixmap (drawable width height depth)
  (xlib:create-pixmap :width width
                      :height height
                      :depth depth
                      :drawable drawable))

(defun %deallocate-pixmap (drawable)
  (xlib:free-pixmap drawable))

(defun %fill-pixmap (pixmap value width height)
  (let ((gcontext (xlib:create-gcontext :drawable pixmap)))
    (setf (xlib:gcontext-function gcontext) boole-1)
    (setf (xlib:gcontext-foreground gcontext) value)
    (xlib:draw-rectangle pixmap gcontext 0 0 width height t)
    (xlib:free-gcontext gcontext)))

(defclass clx-pixmap (clx-mirror)
  ((width
    :initarg :width
    :reader mirror-width
    :accessor pixmap-width)
   (height
    :initarg :height
    :reader mirror-height
    :accessor pixmap-height)
   (depth
    :initarg :depth
    :reader pixmap-depth
    :reader mirror-depth)))

(defmethod buffering-p ((pixmap clx-pixmap))
  "What is drawn on a pixmap is never held back."
  nil)

(defmethod (setf buffering-p) (new-value (pixmap clx-pixmap))
  new-value)

(defmethod allocate-pixmap ((medium clx-medium) width height)
  (when-let ((mirror (clx-drawable medium)))
    (let* ((width (ceiling width))
           (height (ceiling height))
           (depth (clx-drawable-depth mirror))
           (pixmap (%allocate-pixmap mirror width height depth)))
      (%fill-pixmap pixmap #xff0000ff width height)
      (make-instance 'clx-pixmap :mirror pixmap
                                 :width width
                                 :height height
                                 :depth depth))))

(defmethod deallocate-pixmap ((mirror clx-pixmap))
  (release-mirror-resources mirror)
  (let ((pixmap (clx-drawable mirror)))
    (%deallocate-pixmap pixmap)))

(defun create-pixmap (mirror width height depth)
  (let* ((target (clx-drawable mirror))
         (pixmap (%allocate-pixmap target width height depth)))
    (make-instance 'clx-pixmap
                   :mirror pixmap
                   :width width
                   :height height
                   :depth depth)))

(defun resize-pixmap (pixmap width height)
  (let ((old-width  (pixmap-width pixmap))
        (old-height (pixmap-height pixmap)))
    (when (or (< old-width width)
              (< old-height height))
      (let* ((depth (pixmap-depth pixmap))
             (old-pixmap (clx-drawable pixmap))
             (new-width (max width old-width))
             (new-height (max height old-height))
             (new-pixmap (%allocate-pixmap old-pixmap new-width new-height depth)))
        (deallocate-pixmap pixmap)
        (setf (mirror pixmap) new-pixmap
              (pixmap-width pixmap) new-width
              (pixmap-height pixmap) new-height))))
  pixmap)

(defun ensure-pixmap (mirror pixmap width height)
  (if (null pixmap)
      (create-pixmap mirror width height (mirror-depth mirror))
      (resize-pixmap pixmap width height)))


;;; These methods will work on mirrors (both pixmaps and windows).

;;; WIDTH and HEIGHT arguments should be integers, but we'll leave the calls
;;; to round "in" for now.

(defmethod climi::copy-functions-supported-p ((medium clx-medium))
  t)

(defun %combine-area (from gcontext fx fy w h to tx ty)
  (setf (xlib:gcontext-function gcontext) climi::*copy-function*)
  (unwind-protect (xlib:copy-area from gcontext fx fy w h to tx ty)
    (setf (xlib:gcontext-function gcontext) boole-1)))

(defmethod medium-copy-area :around ((from-drawable clx-medium) from-x from-y width height
                                     to-drawable to-x to-y)
  (declare (ignore from-x from-y width height to-drawable to-x to-y))
  (climi::when-medium-is-connected (from-drawable)
    (call-next-method)))

(defmethod medium-copy-area :around ((from-drawable clx-mirror) from-x from-y width height
                                     (to-drawable clx-medium) to-x to-y)
  (declare (ignore from-x from-y width height to-x to-y))
  (climi::when-medium-is-connected (to-drawable)
    (call-next-method)))

(defmacro with-copy-gcontext ((gcontext medium) &body body)
  "Run BODY with the graphics context for copies to MEDIUM. A copy has no use for the ink, but
only a color sets the clip; the background of a pixmap is transparent."
  `(let* ((^cleanup nil)
          (,gcontext (medium-gcontext ,medium +black+)))
     (unwind-protect (progn ,@body)
       (mapc #'funcall ^cleanup))))

(defmethod medium-copy-area ((from-drawable clx-medium) from-x from-y width height
                             (to-drawable clx-medium) to-x to-y)
  (with-transformed-position
      ((medium-native-transformation from-drawable) from-x from-y)
    (with-transformed-position
        ((medium-native-transformation to-drawable) to-x to-y)
      (multiple-value-bind (width height)
          (transform-distance (medium-transformation from-drawable) width height)
        (with-copy-gcontext (gcontext to-drawable)
          (%combine-area (clx-drawable from-drawable) gcontext
                         (round-coordinate from-x) (round-coordinate from-y)
                         (round-coordinate width) (round-coordinate height)
                         (clx-drawable to-drawable)
                         (round-coordinate to-x) (round-coordinate to-y)))))))

(defmethod medium-copy-area ((from-drawable clx-medium) from-x from-y width height
                             (to-drawable clx-mirror) to-x to-y)
  (with-transformed-position
      ((medium-native-transformation from-drawable) from-x from-y)
    (let* ((to-drawable (clx-drawable to-drawable))
           (gcontext (ensure-clx-drawable-object (to-drawable :copy-area)
                       (xlib:create-gcontext :drawable to-drawable))))
      (%combine-area (clx-drawable from-drawable)
                     gcontext
                     (round-coordinate from-x)
                     (round-coordinate from-y)
                     (round-coordinate width)
                     (round-coordinate height)
                     to-drawable
                     (round-coordinate to-x)
                     (round-coordinate to-y)))))

(defmethod medium-copy-area ((from-drawable clx-mirror) from-x from-y width height
                             (to-drawable clx-medium) to-x to-y)
  (with-transformed-position ((medium-native-transformation to-drawable) to-x to-y)
    (with-copy-gcontext (gcontext to-drawable)
      (%combine-area (clx-drawable from-drawable) gcontext
                     (round-coordinate from-x) (round-coordinate from-y)
                     (round-coordinate width) (round-coordinate height)
                     (clx-drawable to-drawable)
                     (round-coordinate to-x) (round-coordinate to-y)))))

(defun %drawable-copy-area (from fx fy w h to tx ty)
  (let ((gcontext (ensure-clx-drawable-object (to :copy-area)
                    (xlib:create-gcontext :drawable to))))
    (xlib:copy-area from gcontext fx fy w h to tx ty)))

(defmethod medium-copy-area ((from-drawable clx-mirror) from-x from-y width height
                             (to-drawable clx-mirror) to-x to-y)
  (let* ((to (clx-drawable to-drawable))
         (gcontext (ensure-clx-drawable-object (to :copy-area)
                     (xlib:create-gcontext :drawable to))))
    (%combine-area (clx-drawable from-drawable) gcontext
                   (round-coordinate from-x) (round-coordinate from-y)
                   (round-coordinate width) (round-coordinate height)
                   to
                   (round-coordinate to-x) (round-coordinate to-y))))
