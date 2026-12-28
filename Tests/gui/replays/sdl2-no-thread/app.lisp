(in-package "CLIM-USER")

(define-application-frame threadless () ()
  (:menu-bar nil)
  (:pane :push-button :label "Close"
         :activate-callback (lambda (button) (frame-exit (gadget-client button))))
  (:geometry :width 300 :height 200))

(defmethod handle-event :after ((sheet top-level-sheet-mixin)
                                (event window-configuration-event))
  (multiple-value-bind (width height) (bounding-rectangle-size sheet)
    (gui-log:note "SIZE ~D ~D" (round width) (round height))))

;;; SDL2 copies the variable when it is loaded.
(progv (list 'clim-sys:*multiprocessing-p* (uiop:find-symbol* "*MULTIPROCESSING-P*" "MCCLIM-SDL2"))
    '(nil nil)
  (let ((port (find-port)))
    (run-frame-top-level (make-application-frame 'threadless))
    (gui-log:note "CLOSED")
    (destroy-port port)
    (gui-log:note "PORT DESTROYED")))
