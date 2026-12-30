(in-package #:clim-clx-fb)

(defclass clx-fb-mirror (flushed-image-mirror-mixin clx-window-mirror)
  ((clx-image :initform nil :accessor mirror-clx-image)
   (gcontext  :initform nil :accessor mirror-gcontext)))

(defmethod window ((object clx-fb-mirror))
  (clim-clx::mirror object))

(defmethod mcclim-render::%create-mirror-image :after ((mirror clx-fb-mirror) w h)
  (declare (ignore w h))
  (let* ((data (clime:pattern-array (image-mirror-image mirror)))
         (w (array-dimension data 1))
         (h (array-dimension data 0)))
    (setf (mirror-clx-image mirror)
          (xlib:create-image :bits-per-pixel 32 :data data :depth 24
                             :width w :height h :format :z-pixmap))))

(defun image-mirror-to-x (mirror)
  (when (image-changed-p mirror)
    (with-image-locked (mirror)
      (let ((clx-image (mirror-clx-image mirror))
            (gcontext (mirror-gcontext mirror))
            (window (window mirror)))
        (flet ((put-it (x1 y1 x2 y2)
                 (xlib:put-image window gcontext clx-image
                                 :src-x x1 :src-y y1 :x x1 :y y1
                                 :width (- x2 x1) :height (- y2 y1))))
          (declare (dynamic-extent #'put-it))
          (map-over-image-changes #'put-it mirror))))))

(defun %mirror-force-output (mirror)
  (image-mirror-to-x mirror))
