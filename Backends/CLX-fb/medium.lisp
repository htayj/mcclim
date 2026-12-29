(in-package :clim-clx-fb)

;;; Clx-Fb-MEDIUM class

(defclass clx-fb-medium (render-medium-mixin basic-medium)
  ())

(defmethod medium-finish-output :before ((medium clx-fb-medium))
  (let ((drawable (medium-drawable medium)))
    (when (typep drawable 'clx-fb-mirror)
      (%mirror-force-output drawable))))

(defmethod medium-force-output :before ((medium clx-fb-medium))
  (let ((drawable (medium-drawable medium)))
    (when (typep drawable 'clx-fb-mirror)
      (%mirror-force-output drawable))))
