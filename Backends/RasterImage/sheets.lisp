(in-package #:mcclim-raster-image)

;;; Units

(defparameter *dot-per-millimeter* 2)

(defun unit-factor (unit graft)
  (ecase unit
    (:device       1)
    (:inches       (/ 0.0393701 *dot-per-millimeter*))
    (:millimeters  (/ *dot-per-millimeter*))
    (:screen-sized (/ (raster-image-graft-width graft)))))

;;; Graft

(defclass raster-image-graft (graft)
  ((width  :initarg :width :reader raster-image-graft-width)
   (height :initarg :height :reader raster-image-graft-height)))

(defmethod graft-orientation ((graft raster-image-graft))
  :graphics)

(defmethod graft-width ((graft raster-image-graft) &key (units :device))
  (* (raster-image-graft-width graft) (unit-factor units graft)))

(defmethod graft-height ((graft raster-image-graft) &key (units :device))
  (* (raster-image-graft-height graft) (unit-factor units graft)))

;;; Top level sheet

(defclass raster-image-top-level-pane (;;sheet-mute-input-mixin
                                       sheet-mute-repainting-mixin
                                       climi::unmanaged-top-level-sheet-pane)
  ())

(defun make-raster-top-level-sheet (port)
  (check-type port raster-image-port)
  (make-instance 'raster-image-top-level-pane :enabled-p nil :port port))

;;; Stream pane

(defclass raster-image-stream (sheet-leaf-mixin
                               sheet-mute-input-mixin
                               sheet-mute-repainting-mixin
                               clim-stream-pane)
  ())

(defmethod initialize-instance :after ((sheet raster-image-stream)
                                       &key &allow-other-keys))

;;; A pane shows all of its output, wherever that is. An image begins at the origin
;;; and has the size that was asked for.

(defmethod compose-space ((pane raster-image-stream) &key width height)
  (declare (ignore width height))
  (let ((space (call-next-method)))
    (make-space-requirement :width (space-requirement-width space)
                            :height (space-requirement-height space)
                            :max-width (space-requirement-max-width space)
                            :max-height (space-requirement-max-height space)
                            :min-width 0
                            :min-height 0)))

(defmethod resize-sheet ((pane raster-image-stream) width height)
  (setf (sheet-region pane) (make-bounding-rectangle 0 0 width height)))

(defun make-raster-image-stream (port &rest args)
  (apply #'make-instance 'raster-image-stream :port port args))
