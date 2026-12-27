;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;; The palettes of ports, frame managers and frames, as in CLIM 2 on Genera.
;;;

(in-package #:clim-internals)

(defmethod make-palette ((port basic-port) &key (color-p t) (dynamic-p t))
  (make-instance 'standard-palette :port port :color-p color-p :dynamic-p dynamic-p))

(defgeneric port-default-palette (port)
  (:method ((port basic-port))
    (with-port-locked (port)
      (or (port-properties port :default-palette)
          (setf (port-properties port :default-palette) (make-palette port))))))

(defgeneric frame-manager-palette (frame-manager)
  (:method ((fm standard-frame-manager))
    (or (slot-value fm 'palette)
        (port-default-palette (port fm)))))

(defgeneric (setf frame-manager-palette) (palette frame-manager)
  (:method (palette (fm standard-frame-manager))
    (check-type palette palette)
    (setf (slot-value fm 'palette) palette)))

(defgeneric frame-palette (frame)
  (:method ((frame standard-application-frame))
    (or (slot-value frame 'palette)
        (frame-manager-palette (or (frame-manager frame) (find-frame-manager))))))

(defgeneric (setf frame-palette) (palette frame)
  (:method (palette (frame standard-application-frame))
    (check-type palette palette)
    (setf (slot-value frame 'palette) palette)))

(defmethod find-named-color (name (port basic-port) &rest args &key errorp)
  (declare (ignore errorp))
  (apply #'find-named-color name (port-default-palette port) args))

(defmethod find-named-color (name (fm standard-frame-manager) &rest args &key errorp)
  (declare (ignore errorp))
  (apply #'find-named-color name (frame-manager-palette fm) args))

(defmethod find-named-color (name (frame standard-application-frame)
                             &rest args &key errorp)
  (declare (ignore errorp))
  (apply #'find-named-color name (frame-palette frame) args))

(defgeneric color-stream-p (stream)
  (:documentation "Does STREAM show colors?")
  (:method (stream)
    (declare (ignore stream))
    nil)
  (:method ((stream standard-encapsulating-stream))
    (color-stream-p (encapsulating-stream-stream stream)))
  (:method ((stream extended-output-stream))
    (let ((frame (and (typep stream 'pane) (pane-frame stream)))
          (port (port stream)))
      (cond (frame (palette-color-p (frame-palette frame)))
            (port (palette-color-p (port-default-palette port)))))))

(defun repaint-frame (frame)
  "Paint the window of FRAME again, and the sheets in it that have a mirror of their own."
  (when-let ((top-level-sheet (frame-top-level-sheet frame)))
    (when (eq (frame-state frame) :enabled)
      (map-over-sheets (lambda (sheet)
                         (when (and (sheet-direct-mirror sheet) (sheet-viewable-p sheet))
                           (dispatch-repaint sheet +everywhere+)))
                       top-level-sheet))))

(defmethod note-colors-changed ((port basic-port))
  (map-over-frames #'repaint-frame :port port))
