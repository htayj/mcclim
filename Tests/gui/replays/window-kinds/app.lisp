(in-package "CLIM-USER")

(define-application-frame window-kinds () ()
  (:pretty-name "McCLIM Window Kinds")
  (:panes (canvas :application :scroll-bars nil))
  (:layouts (default canvas)))

(define-window-kinds-command com-dialog ()
  (let ((name "a") (stream *query-io*))
    (accepting-values (stream :own-window t :label "A dialog")
      (setf name (accept 'string :stream stream :prompt "Name" :default name)))
    (gui-log:note "NAME ~A" name)))

(define-window-kinds-command com-quit ()
  (frame-exit *application-frame*))

(make-command-table 'outer :errorp nil :menu '(("Dialog" :command com-dialog)
                                               ("Quit" :command com-quit)))
(add-menu-item-to-command-table 'window-kinds "Outer" :menu 'outer)

(run-frame-top-level
 (make-application-frame 'window-kinds :left 600 :top 300 :width 600 :height 500))
(gui-log:note "STOPPED")
