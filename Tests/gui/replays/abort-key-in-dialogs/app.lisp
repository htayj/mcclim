(defpackage #:abort-key-in-dialogs (:use #:clim-lisp #:clim))
(in-package #:abort-key-in-dialogs)

(define-application-frame dialogs () ()
  (:menu-bar nil)
  (:panes (outer :application :scroll-bars nil :display-time nil)
          (inner :interactor :scroll-bars nil))
  (:layouts (normal (vertically () (150 outer) inner)))
  (:geometry :width 480 :height 360))

(defmacro note-end (name &body body)
  `(restart-case (progn ,@body (gui-log:note "~A ACCEPTED" ,name))
     (abort () (gui-log:note "~A LEFT" ,name))))

(defun ask-in-dialog (stream)
  (note-end "INNER"
    (accepting-values (stream)
      (accept 'string :stream stream :prompt "Ink" :default "black")
      (gui-log:note "INNER SHOWN"))))

(defun ask-in-line (stream)
  (note-end "LINE"
    (gui-log:note "LINE SHOWN")
    (accept 'integer :stream stream :prompt "Number")))

(defmethod read-frame-command ((frame dialogs) &key &allow-other-keys)
  (let ((stream (find-pane-named frame 'outer))
        (inner (find-pane-named frame 'inner)))
    (loop repeat 2
          do (note-end "OUTER"
               (accepting-values (stream)
                 (accept-values-command-button (stream) "Dialog" (ask-in-dialog inner))
                 (accept-values-command-button (stream) "Number" (ask-in-line inner))
                 (accept-values-command-button (stream) "Reset"
                   (climi::av-cancel-query nil)
                   (gui-log:note "RESET"))
                 (gui-log:note "OUTER SHOWN")))))
  (frame-exit frame))

(run-frame-top-level (make-application-frame 'dialogs))
(gui-log:note "DONE")
