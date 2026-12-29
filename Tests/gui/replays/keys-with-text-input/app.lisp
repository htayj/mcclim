(in-package "CLIM-USER")

(define-application-frame keys-with-text-input () ()
  (:menu-bar nil)
  (:panes (stream :application :scroll-bars nil)
          (field :text-field :value "" :value-changed-callback
                 (lambda (gadget value)
                   (declare (ignore gadget))
                   (gui-log:note "FIELD ~S" value))))
  (:layouts (default (vertically (:width 300) (100 stream) (40 field))))
  (:geometry :left 0 :top 0 :width 300 :height 140))

(defmethod handle-event :before ((sheet application-pane) (event keyboard-event))
  (gui-log:note "~A ~:@(~A~) ~D." (if (typep event 'key-press-event) "PRESS" "RELEASE")
                (keyboard-event-key-name event) (event-modifier-state event)))

(defmethod handle-event :after ((sheet application-pane) (event key-press-event))
  (when (eq (keyboard-event-key-name event) :f10)
    (frame-exit (pane-frame sheet))))

(defmethod handle-event :before ((sheet application-pane) (event climi::window-ime-commit-event))
  (gui-log:note "TEXT ~A." (climi::ime-text event)))

(run-frame-top-level (make-application-frame 'keys-with-text-input))
