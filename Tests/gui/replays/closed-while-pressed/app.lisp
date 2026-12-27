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

(define-closed-while-pressed-command com-quit ()
  (frame-exit *application-frame*))

(make-command-table 'outer :errorp nil :menu '(("Dialog" :command com-dialog)
                                               ("Watch" :command com-watch)
                                               ("Quit" :command com-quit)))
(add-menu-item-to-command-table 'closed-while-pressed "Outer" :menu 'outer)

(run-frame-top-level
 (make-application-frame 'closed-while-pressed :left 600 :top 300 :width 600 :height 500))
(gui-log:note "STOPPED")
