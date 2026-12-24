(in-package "CLIM-USER")

;;; The driver closes a frame by giving its window this size.
(defparameter *closing-size* '(333 222))

(defclass close-frame-event (window-manager-event) ())

(defmethod handle-event ((sheet climi::top-level-sheet-pane) (event close-frame-event))
  (frame-exit (pane-frame sheet)))

(defmethod note-sheet-region-changed :after ((sheet climi::top-level-sheet-pane)
                                             &key &allow-other-keys)
  (with-bounding-rectangle* (:width width :height height) sheet
    (when (equal (list (round width) (round height)) *closing-size*)
      (queue-event sheet (make-instance 'close-frame-event :sheet sheet)))))
