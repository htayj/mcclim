;;; Nobody hears the bell of the X server of the replays, so the program watches the calls.

(in-package "CLIM-USER")

(define-application-frame beeping () ()
  (:menu-bar nil)
  (:pane :application :scroll-bars nil :display-function nil)
  (:geometry :left 0 :top 0 :width 200 :height 100)
  (:top-level (climi::simple-event-loop)))

(defmethod handle-event ((pane application-pane) (event pointer-button-press-event))
  (gui-log:note "PRESS")
  (case (pointer-event-button event)
    (#.+pointer-left-button+ (beep pane))
    (#.+pointer-right-button+ (let ((*standard-output* pane))
                                (beep)))
    (#.+pointer-middle-button+ (frame-exit (pane-frame pane)))))

(if (find-package "MCCLIM-SDL2")
    (sb-int:encapsulate (find-symbol "CALL-X11" "MCCLIM-SDL2") 'watch
                        (lambda (function name &rest pointers)
                          (when (equal name "XBell")
                            (gui-log:note "BELL"))
                          (apply function name pointers)))
    (sb-int:encapsulate (find-symbol "BELL" "XLIB") 'watch
                        (lambda (function &rest arguments)
                          (gui-log:note "BELL")
                          (apply function arguments))))

(run-frame-top-level (make-application-frame 'beeping))
