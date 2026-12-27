(in-package #:mcclim-render)

;;; Port

(defclass render-port-mixin (ttf-port-mixin basic-port)
  ((all-font-families :initform nil :accessor all-font-families)))

;;; change geometry

(defmethod put-mirror-geometry :after
    ((port render-port-mixin) (sheet mirrored-sheet-mixin) region)
  (when-let ((mirror (sheet-direct-mirror sheet)))
    (with-image-locked (mirror)
      (with-bounding-rectangle* (:width w :height h) region
        (%set-image-region mirror (make-rectangle* 0 0 w h))))))

(defmethod set-mirror-geometry :after
    ((port render-port-mixin) (sheet mirrored-sheet-mixin) region)
  (when-let ((mirror (sheet-direct-mirror sheet)))
    (with-image-locked (mirror)
      (with-bounding-rectangle* (:width w :height h) region
        (%set-image-region mirror (make-rectangle* 0 0 w h))))))

(defmethod realize-mirror ((port render-port-mixin) (sheet mirrored-sheet-mixin))
  (let ((mirror (make-instance 'image-mirror-mixin)))
    ;; We need to update the mirror geometry to initialize the sheet native
    ;; region. Normally this is triggered by the WINDOW-CONFIGURATION-EVENT.
    ;; -- jd 2022-04-28
    (setf (sheet-direct-mirror sheet) mirror)
    (climi::update-mirror-geometry sheet)
    (dispatch-repaint sheet +everywhere+)
    mirror))

(defmethod destroy-mirror ((port render-port-mixin) (sheet mirrored-sheet-mixin))
  (let ((mirror (sheet-direct-mirror sheet)))
    (setf (image-mirror-image mirror) nil)))

(defmethod move-mirror-pixels ((port render-port-mixin) sheet x1 y1 x2 y2 dx dy)
  (let ((mirror (sheet-direct-mirror sheet))
        (to-x (+ x1 dx)) (to-y (+ y1 dy)))
    (with-image-locked (mirror)
      (let ((image (image-mirror-image mirror)))
        (when (and image
                   (<= 0 (min x1 to-x)) (<= (max x2 (+ x2 dx)) (pattern-width image))
                   (<= 0 (min y1 to-y)) (<= (max y2 (+ y2 dy)) (pattern-height image)))
          (copy-image image x1 y1 (- x2 x1) (- y2 y1) image to-x to-y)
          (note-image-change mirror to-x to-y (+ x2 dx) (+ y2 dy))
          t)))))
