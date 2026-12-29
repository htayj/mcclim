(in-package "CLIM-USER")

(define-application-frame held-key () ()
  (:menu-bar nil)
  (:panes (stream :application :scroll-bars nil :display-function nil))
  (:layouts (default stream))
  (:geometry :left 0 :top 0 :width 300 :height 140))

(defmethod handle-event :before ((sheet application-pane) (event keyboard-event))
  (gui-log:note "~:[RELEASE~;PRESS~] ~:@(~A~)~:[~; REPEAT~]" (typep event 'key-press-event)
                (keyboard-event-key-name event) (clime:keyboard-event-repeat-p event)))

(defmethod handle-event :after ((sheet application-pane) (event key-press-event))
  (when (eq (keyboard-event-key-name event) :f10)
    (frame-exit (pane-frame sheet))))

(defun turn-repeat-on ()
  "The X server of the replays repeats no keys unless it is asked to."
  (asdf:load-system "clx")
  (destructuring-bind (host number &rest others)
      (uiop:split-string (uiop:getenv "DISPLAY") :separator ":.")
    (declare (ignore others))
    (let ((display (uiop:symbol-call "XLIB" "OPEN-DISPLAY" host
                                     :display (parse-integer number))))
      (loop for code from (uiop:symbol-call "XLIB" "DISPLAY-MIN-KEYCODE" display)
              to (uiop:symbol-call "XLIB" "DISPLAY-MAX-KEYCODE" display)
            do (uiop:symbol-call "XLIB" "CHANGE-KEYBOARD-CONTROL" display
                                 :key code :auto-repeat-mode :on))
      (uiop:symbol-call "XLIB" "CHANGE-KEYBOARD-CONTROL" display :auto-repeat-mode :on)
      (uiop:symbol-call "XLIB" "DISPLAY-FINISH-OUTPUT" display)
      (gui-log:note "ROOT ~D" (uiop:symbol-call
                               "XLIB" "WINDOW-ID"
                               (uiop:symbol-call "XLIB" "SCREEN-ROOT"
                                                 (uiop:symbol-call "XLIB" "DISPLAY-DEFAULT-SCREEN"
                                                                   display)))))))

(turn-repeat-on)
(run-frame-top-level (make-application-frame 'held-key))
