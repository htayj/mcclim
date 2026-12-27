(in-package "CLIM-USER")

(defvar *other-client*
  (let ((name (uiop:getenv "DISPLAY")))
    (xlib:open-display "" :display (parse-integer name :start (1+ (position #\: name))
                                                       :junk-allowed t))))

(let* ((screen (xlib:display-default-screen *other-client*))
       (window (xlib:create-window :parent (xlib:screen-root screen) :x 900 :y 600
                                   :width 200 :height 100
                                   :background (xlib:screen-white-pixel screen))))
  (setf (xlib:wm-name window) "Foreign"
        (xlib:wm-hints window) (xlib:make-wm-hints :input :on)
        (xlib:wm-normal-hints window)
        (xlib:make-wm-size-hints :user-specified-position-p t :x 900 :y 600))
  (xlib:map-window window)
  (xlib:display-finish-output *other-client*))

(define-application-frame keyboard-after-dialog () ()
  (:pane :interactor)
  (:geometry :left 0 :top 0 :width 500 :height 400))

(define-keyboard-after-dialog-command (com-ask :name t :keystroke (#\d :control)) ()
  (let ((stream *query-io*) (number 1))
    (accepting-values (stream :own-window t)
      (setf number (accept 'integer :stream stream :prompt "Number" :default number)))
    (gui-log:note "RETURNED dialog")))

(define-keyboard-after-dialog-command (com-notify :name t :keystroke (#\n :control)) ()
  (notify-user *application-frame* "Something happened")
  (gui-log:note "RETURNED notice"))

(define-keyboard-after-dialog-command (com-menu :name t :keystroke (#\e :control)) ()
  (menu-choose '("first" "second"))
  (gui-log:note "RETURNED menu"))

(define-keyboard-after-dialog-command (com-mark :name t) ((text 'string))
  (gui-log:note "MARKED ~A" text))

(define-keyboard-after-dialog-command (com-leave :name t :keystroke (#\q :control)) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'keyboard-after-dialog :pretty-name "Keyboard"))
