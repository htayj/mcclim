;;; The window opens after the :BEFORE methods of RUN-FRAME-TOP-LEVEL, which prepare what the
;;; display function reads and choose the field with the keyboard. It has its last size at once.

(in-package "CLIM-USER")

(define-application-frame prepared ()
  ((color :accessor prepared-color)
   (width :accessor prepared-width))
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (picture :application :width :compute :height :compute :scroll-bars nil
                                :display-function 'display-picture)
          (first-field :text-field :id :first :width 200
                                   :value-changed-callback 'note-value)
          (second-field :text-field :id :second :width 200
                                    :value-changed-callback 'note-value)
          (quit :push-button :label "Quit" :activate-callback 'leave))
  (:layouts (default (vertically () picture first-field second-field quit))))

(defun note-value (field value)
  (gui-log:note "VALUE ~(~A~) ~A" (gadget-id field) value))

(defun leave (gadget)
  (frame-exit (pane-frame gadget)))

(defun display-picture (frame pane)
  (gui-log:note "DISPLAY ~A" (slot-boundp frame 'color))
  (draw-rectangle* pane 0 0 (prepared-width frame) 120 :ink (prepared-color frame)))

(defmethod climi::note-frame-enabled :after (manager (frame prepared))
  (declare (ignore manager))
  (multiple-value-bind (width height) (bounding-rectangle-size (frame-top-level-sheet frame))
    (gui-log:note "SHOWN ~D ~D" (round width) (round height)))
  (let ((quit (find-pane-named frame 'quit)))
    (multiple-value-bind (x y)
        (transform-position (sheet-native-transformation quit)
                            (/ (bounding-rectangle-width quit) 2)
                            (/ (bounding-rectangle-height quit) 2))
      (gui-log:note "PLACE ~D ~D" (round x) (round y)))))

(defmethod run-frame-top-level :before ((frame prepared) &key)
  (gui-log:note "BEFORE ~(~A~)" (frame-state frame))
  (sleep 3)
  (setf (prepared-color frame) +dark-green+
        (prepared-width frame) 420)
  (stream-set-input-focus (find-pane-named frame 'second-field))
  (gui-log:note "PREPARED"))

(loop repeat 2
      do (run-frame-top-level (make-application-frame 'prepared :pretty-name "Prepared"))
         (gui-log:note "CLOSED"))
