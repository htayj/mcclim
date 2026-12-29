(in-package "CLIM-USER")

(define-application-frame option-pane-keys () ()
  (:menu-bar nil)
  (:panes (options :option-pane :items '("One" "Two" "Three") :value "One"
                                :value-changed-callback
                                (lambda (gadget value)
                                  (declare (ignore gadget))
                                  (gui-log:note "VALUE ~A" value)))
          (canvas :application :scroll-bars nil))
  (:layouts (default (vertically () options (+fill+ canvas))))
  (:geometry :left 0 :top 0 :width 300 :height 300))

(defmethod note-frame-enabled :after (manager (frame option-pane-keys))
  (declare (ignore manager))
  (let ((pane (find-pane-named frame 'options)))
    (with-bounding-rectangle* (x1 y1 x2 y2)
        (transform-region (climi::sheet-delta-transformation pane (frame-top-level-sheet frame))
                          (sheet-region pane))
      (gui-log:note "PLACE ~S" (mapcar #'round (list (/ (+ x1 x2) 2) (/ (+ y1 y2) 2) y2))))))

(define-option-pane-keys-command (com-leave :keystroke #\q) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'option-pane-keys))
(gui-log:note "STOPPED")
