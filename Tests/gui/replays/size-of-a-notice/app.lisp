(in-package "CLIM-USER")

(define-application-frame noticing () ()
  (:menu-bar nil)
  (:pane :application :scroll-bars nil :display-function nil)
  (:geometry :left 0 :top 0 :width 300 :height 150)
  (:top-level (climi::simple-event-loop)))

(defmethod handle-event ((pane application-pane) (event pointer-button-press-event))
  (let ((frame (pane-frame pane)))
    (if (eql (pointer-event-button event) +pointer-middle-button+)
        (frame-exit frame)
        (notify-user frame "The text of the notice" :title "Notice"))))

(defmethod allocate-space :before ((pane climi::top-level-sheet-pane) width height)
  (gui-log:note "~:[NOTICE~;MAIN~] ~S ~S" (typep (pane-frame pane) 'noticing) width height))

(run-frame-top-level (make-application-frame 'noticing))
