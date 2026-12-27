;;; Text fields, an input line and dialogs. A window of another client takes the keyboard.

(in-package "CLIM-USER")

(defvar *other-client*
  (let ((name (uiop:getenv "DISPLAY")))
    (xlib:open-display "" :display (parse-integer name :start (1+ (position #\: name))
                                                       :junk-allowed t))))

(defvar *foreign-window*
  (let* ((screen (xlib:display-default-screen *other-client*))
         (window (xlib:create-window :parent (xlib:screen-root screen) :x 900 :y 600
                                     :width 200 :height 100
                                     :background (xlib:screen-white-pixel screen))))
    (setf (xlib:wm-name window) "Foreign"
          (xlib:wm-hints window) (xlib:make-wm-hints :input :on)
          (xlib:wm-normal-hints window)
          (xlib:make-wm-size-hints :user-specified-position-p t :x 900 :y 600))
    window))

(defun grab-keyboard ()
  (xlib:grab-keyboard *foreign-window*)
  (sleep .3)
  (xlib:ungrab-keyboard *other-client*)
  (xlib:display-finish-output *other-client*))

(defun note-focus (gadget state)
  (gui-log:note "FOCUS ~(~A ~A~)" (gadget-id gadget) state)
  (when (eq state :out)
    (gui-log:note "LEFT FOR ~:[another sheet~;another program~]"
                  (eq gadget (port-keyboard-input-focus (port gadget))))))

(defun note-place (name sheet x y)
  (multiple-value-bind (x y) (transform-position (sheet-native-transformation sheet) x y)
    (gui-log:note "PLACE ~(~A~) ~D ~D" name (round x) (round y))))

(defun open-menu (gadget)
  (gui-log:note "MENU ~A" (menu-choose '("first" "second") :associated-window gadget)))

(define-application-frame keyboard-away () ()
  (:menu-bar nil)
  (:panes (one text-field :id :one :focus-in-callback '(note-focus :in)
                          :focus-out-callback '(note-focus :out))
          (two text-field :id :two :focus-in-callback '(note-focus :in)
                          :focus-out-callback '(note-focus :out))
          (menu push-button :id :menu :label "Menu" :activate-callback 'open-menu)
          (canvas :application :scroll-bars nil :display-function nil)
          (interactor :interactor))
  (:layouts (default (vertically () one two menu (60 canvas) (300 interactor))))
  (:geometry :left 0 :top 0 :width 600 :height 510))

(define-keyboard-away-command (com-echo :name t) ((text 'string))
  (gui-log:note "ECHO ~A" text))

(defun ask (stream own-window)
  (let ((text ""))
    (accepting-values (stream :own-window own-window :resynchronize-every-pass t)
      (multiple-value-bind (x y) (stream-cursor-position stream)
        (setf text (accept 'string :stream stream :prompt "Text" :default text))
        (note-place (if own-window "window-query" "pane-query") stream (+ x 60) (+ y 8)))
      (gui-log:note "VALUE ~A" text))
    (gui-log:note "RETURNED")))

(define-keyboard-away-command (com-ask-here :name t) ()
  (ask *standard-input* nil))

(define-keyboard-away-command (com-ask-elsewhere :name t) ()
  (ask *standard-input* t))

(defun draw-unrecorded (frame)
  (dolist (name '(canvas interactor))
    (let ((pane (find-pane-named frame name)))
      (with-output-recording-options (pane :record nil :draw t)
        (draw-rectangle* pane 300 0 400 40 :ink +green+))
      (medium-finish-output pane))))

(defun follow-orders (frame)
  (loop with one = (find-pane-named frame 'one)
        for number from 1
        for file = (merge-pathnames (format nil "order-~D.txt" number)
                                    (uiop:ensure-directory-pathname (uiop:getenv "GUI_OUTPUT")))
        do (loop until (probe-file file) do (sleep .02))
           (sleep .05)
           (let ((order (string-trim '(#\Newline #\Space) (uiop:read-file-string file))))
             (cond ((string= order "grab") (grab-keyboard))
                   ((string= order "draw") (draw-unrecorded frame))
                   ((string= order "compose")
                    (dispatch-event one (make-instance 'climi::window-ime-preedit-event
                                                       :sheet one :text "ni"
                                                       :cursor-start 0 :cursor-end 1)))
                   ((string= order "commit")
                    (dispatch-event one (make-instance 'climi::window-ime-commit-event
                                                       :sheet one :text "ni")))
                   ((string= order "tooltip")
                    (execute-frame-command frame '(com-tooltip)))
                   ((string= order "exit")
                    (frame-exit frame)
                    (return)))
             (gui-log:note "ORDER ~D TEXT ~A ~A" number (gadget-value one)
                           (gadget-value (find-pane-named frame 'two))))))

(define-keyboard-away-command (com-tooltip :name t) ()
  (mcclim-tooltips:draw-tooltip (find-pane-named *application-frame* 'interactor) "A tooltip"
                                :region (make-rectangle* 100 20 140 40))
  (gui-log:note "TOOLTIP"))

(defmethod run-frame-top-level :before ((frame keyboard-away) &key)
  (enable-frame frame)
  (dolist (name '(one two menu canvas interactor))
    (let ((pane (find-pane-named frame name)))
      (note-place name pane 200 (if (eq name 'interactor) 150 10))))
  (clim-sys:make-process (lambda () (follow-orders frame))))

(xlib:map-window *foreign-window*)
(xlib:display-finish-output *other-client*)
(run-frame-top-level (make-application-frame 'keyboard-away :pretty-name "Keyboard"))
