(in-package "CLIM-USER")

(require "sb-posix")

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

(gui-log:note "PID ~D" (sb-posix:getpid))

(when (find-package "MCCLIM-SDL2")
  (sb-int:encapsulate (find-symbol "SEND-BUTTON-RELEASE" "MCCLIM-SDL2") 'watch
                      (lambda (function window button)
                        (gui-log:note "SENT ~D" button)
                        (funcall function window button))))

(run-frame-top-level (make-application-frame 'press-after-hiding))
