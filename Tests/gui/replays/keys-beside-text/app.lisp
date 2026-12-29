;;; A pane that asks for the presses of the keys beside the text, one that does not, and a text field.
;;; A window of another client takes the keyboard.

(in-package "CLIM-USER")

(asdf:load-system "clx")

(defclass asking-pane (application-pane) ())

(defmethod clime:sheet-wants-key-events-p ((sheet asking-pane))
  t)

(define-application-frame keys-beside-text () ()
  (:menu-bar nil)
  (:panes (asking (make-clim-stream-pane :type 'asking-pane :name 'asking :scroll-bars nil
                                         :borders nil :display-function nil))
          (silent :application :scroll-bars nil :borders nil :display-function nil)
          (field :text-field :value ""
                             :value-changed-callback (lambda (gadget value)
                                                       (declare (ignore gadget))
                                                       (gui-log:note "FIELD ~S" value))))
  (:layouts (default (vertically (:width 300) (100 asking) (100 silent) (40 field))))
  (:geometry :left 0 :top 0 :width 300 :height 240))

(defmethod handle-event :before ((sheet application-pane) (event keyboard-event))
  (gui-log:note "~:[RELEASE~;PRESS~]~:[~; REPEAT~]" (typep event 'key-press-event)
                (clime:keyboard-event-repeat-p event)))

(defmethod handle-event :before ((sheet application-pane) (event clime:window-ime-commit-event))
  (gui-log:note "TEXT~{ ~4,'0X~}" (map 'list #'char-code (clime:ime-text event))))

(defmethod handle-event :before ((sheet application-pane) (event clime:window-ime-preedit-event))
  (gui-log:note "OPEN TEXT ~S" (clime:ime-text event)))

(defun begin-composition (sheet)
  "What the SDL2 port does when an input method begins a text. The server of the replays has none."
  (let ((port (port sheet)))
    (when (typep port (find-symbol "SDL2-PORT" "MCCLIM-SDL2"))
      (funcall (fdefinition `(setf ,(find-symbol "COMPOSITION-SHEET" "MCCLIM-SDL2"))) sheet port))))

(defmethod handle-event :after ((sheet application-pane) (event key-press-event))
  (let ((port (port sheet)))
    (case (keyboard-event-key-name event)
      (:f8 (begin-composition sheet)
       (climi::set-mirror-ime port sheet nil)
       (climi::set-mirror-ime port sheet t))
      (:f9 (begin-composition sheet)
       (clime:port-discard-composition port))
      (:f10 (frame-exit (pane-frame sheet))))))

(defvar *other-client*
  (let ((name (uiop:getenv "DISPLAY")))
    (xlib:open-display "" :display (parse-integer name :start (1+ (position #\: name))
                                                       :junk-allowed t))))

(defun turn-repeat-on ()
  "The X server of the replays repeats no keys unless it is asked to."
  (loop for code from (xlib:display-min-keycode *other-client*)
          to (xlib:display-max-keycode *other-client*)
        do (xlib:change-keyboard-control *other-client* :key code :auto-repeat-mode :on))
  (xlib:change-keyboard-control *other-client* :auto-repeat-mode :on))

(defun open-foreign-window ()
  (let* ((screen (xlib:display-default-screen *other-client*))
         (window (xlib:create-window :parent (xlib:screen-root screen) :x 900 :y 600
                                     :width 200 :height 100
                                     :background (xlib:screen-white-pixel screen))))
    (setf (xlib:wm-name window) "Foreign"
          (xlib:wm-hints window) (xlib:make-wm-hints :input :on)
          (xlib:wm-normal-hints window)
          (xlib:make-wm-size-hints :user-specified-position-p t :x 900 :y 600))
    (xlib:map-window window)))

(turn-repeat-on)
(let ((frame (make-application-frame 'keys-beside-text)))
  (clim-sys:make-process (lambda ()
                           (loop until (eq :enabled (frame-state frame)) do (sleep 1/20))
                           (sleep 1)
                           (open-foreign-window)
                           (xlib:display-finish-output *other-client*)))
  (run-frame-top-level frame))
