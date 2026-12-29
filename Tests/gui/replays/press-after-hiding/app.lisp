(in-package "CLIM-USER")

(defclass press-pane (basic-pane) ()
  (:default-initargs :background +white+))

(defmethod handle-event ((pane press-pane) (event pointer-button-event))
  (gui-log:note "~A ~:@(~A~) ~D ~D." (if (typep event 'pointer-button-press-event) "PRESS" "RELEASE")
                (pane-name pane) (pointer-event-button event) (pointer-button-state event)))

(defmethod handle-event :after ((pane press-pane) (event pointer-button-press-event))
  (when (eql (pointer-event-button event) +pointer-middle-button+)
    (frame-exit (pane-frame pane))))

(define-application-frame press-after-hiding () ()
  (:menu-bar nil)
  (:panes (left (make-pane 'press-pane :name 'left))
          (right (make-pane 'press-pane :name 'right)))
  (:layouts (default (horizontally () (150 left) (150 right))))
  (:geometry :left 0 :top 0 :width 300 :height 150)
  (:top-level (climi::simple-event-loop)))

(defmethod handle-event :after ((sheet climi::top-level-sheet-pane) (event climi::window-unmap-event))
  (gui-log:note "HIDDEN"))

(defmethod handle-event :after ((sheet climi::top-level-sheet-pane) (event climi::window-map-event))
  (gui-log:note "SHOWN"))

(run-frame-top-level (make-application-frame 'press-after-hiding))
