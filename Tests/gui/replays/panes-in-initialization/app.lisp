;;; The methods that initialize a frame find its panes, with a frame manager and without one: they
;;; put text into a field and draw into a pane. The pane options read what such a method sets.

(in-package "CLIM-USER")

(define-application-frame early ()
  ((width :accessor early-width))
  (:menu-bar nil)
  (:pointer-documentation nil)
  (:panes (picture :application :width (early-width *application-frame*) :height 120
                                :scroll-bars nil :display-time nil)
          (field :text-field :width 200)
          (quit :push-button :label "Quit" :activate-callback 'leave))
  (:layouts (default (vertically () picture field quit))))

(defun leave (gadget)
  (gui-log:note "FIELD ~A" (gadget-value (find-pane-named (pane-frame gadget) 'field)))
  (frame-exit (pane-frame gadget)))

(defmethod initialize-instance :after ((frame early) &key)
  (setf (early-width frame) 360))

(defmethod initialize-instance :around ((frame early) &key)
  (call-next-method)
  (setf (gadget-value (find-pane-named frame 'field)) "early")
  (draw-rectangle* (get-frame-pane frame 'picture) 40 20 320 100 :ink +dark-green+))

(defmethod climi::note-frame-enabled :after (manager (frame early))
  (declare (ignore manager))
  (let ((quit (find-pane-named frame 'quit)))
    (multiple-value-bind (x y)
        (transform-position (sheet-native-transformation quit)
                            (/ (bounding-rectangle-width quit) 2)
                            (/ (bounding-rectangle-height quit) 2))
      (gui-log:note "PLACE ~D ~D" (round x) (round y)))))

(dolist (options (list '() (list :frame-manager (find-frame-manager))))
  (let ((frame (apply #'make-application-frame 'early :pretty-name "Early" options)))
    (run-frame-top-level frame)
    (gui-log:note "CLOSED ~(~A~)" (frame-state frame))
    (sleep 1)))
