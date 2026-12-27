(in-package "CLIM-USER")

(defvar *watch-motion-p* nil)

(define-application-frame closed-while-pressed () ()
  (:pretty-name "McCLIM Closed While Pressed")
  (:panes (canvas :application :scroll-bars nil))
  (:layouts (default canvas)))

(defmethod handle-event :before ((pane application-pane) (event pointer-motion-event))
  (when (shiftf *watch-motion-p* nil)
    (gui-log:note "BUTTONS ~D" (pointer-button-state event))))

(define-closed-while-pressed-command com-dialog ()
  (let ((name "a") (stream *query-io*))
    (accepting-values (stream :own-window t :label "A dialog")
      (setf name (accept 'string :stream stream :prompt "Name" :default name)))
    (gui-log:note "NAME ~A" name)))

(define-closed-while-pressed-command com-watch ()
  (setf *watch-motion-p* t)
  (gui-log:note "WATCHING"))

(defclass vanishing-pane (application-pane) ())

(define-application-frame vanishing ()
  ((vanish :initarg :vanish :reader vanish))
  (:pretty-name "McCLIM Vanishing")
  (:menu-bar nil)
  (:panes (canvas (make-pane 'vanishing-pane)))
  (:layouts (default canvas)))

(defmethod handle-event ((pane vanishing-pane) (event pointer-button-press-event))
  (let ((frame (pane-frame pane)))
    (funcall (vanish frame) frame)
    (gui-log:note "VANISHED ~(~A~)" (vanish frame))))

(defvar *vanishing* '()
  "Conses of a frame and its process.")

(defun open-vanishing (vanish)
  (let ((frame (make-application-frame 'vanishing :vanish vanish
                                                  :left 100 :top 60 :width 300 :height 150)))
    (push (cons frame (clim-sys:make-process (lambda () (run-frame-top-level frame))))
          *vanishing*)))

(define-closed-while-pressed-command com-hide ()
  (open-vanishing 'disable-frame))

(define-closed-while-pressed-command com-shrink ()
  (open-vanishing 'shrink-frame))

(define-closed-while-pressed-command com-quit ()
  (loop for (frame . process) in *vanishing*
        do (frame-exit frame)
           (bt:join-thread process))
  (frame-exit *application-frame*))

(make-command-table 'outer :errorp nil :menu '(("Dialog" :command com-dialog)
                                               ("Watch" :command com-watch)
                                               ("Quit" :command com-quit)
                                               ("Hide" :command com-hide)
                                               ("Shrink" :command com-shrink)))
(add-menu-item-to-command-table 'closed-while-pressed "Outer" :menu 'outer)

(run-frame-top-level
 (make-application-frame 'closed-while-pressed :left 600 :top 300 :width 600 :height 500))
(gui-log:note "STOPPED")
