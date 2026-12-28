(defpackage #:dialog-in-button (:use #:clim-lisp #:clim))
(in-package #:dialog-in-button)

(define-application-frame proof-sheet () ()
  (:menu-bar nil)
  (:panes (outer :application :scroll-bars nil :display-time nil)
          (inner :application :scroll-bars nil :display-time nil)
          (stop :push-button :label "Stop test"
                :activate-callback (lambda (button)
                                     (declare (ignore button))
                                     (gui-log:note "STOPPED")
                                     (gui-log:leave :code 1))))
  (:layouts (normal (vertically () (150 outer) inner (45 stop))))
  (:geometry :width 480 :height 360))

(defun proof-colour (stream)
  (restart-case
      (progn
        (accepting-values (stream)
          (accept 'string :stream stream :prompt "Ink" :default "black")
          (gui-log:note "INNER"))
        (gui-log:note "ACCEPTED"))
    (abort () (gui-log:note "CANCELLED"))))

(defmethod read-frame-command ((frame proof-sheet) &key &allow-other-keys)
  (let ((stream (find-pane-named frame 'outer)))
    (accepting-values (stream)
      (accept-values-command-button (stream) "Proof"
        (proof-colour (find-pane-named frame 'inner)))
      (gui-log:note "OUTER")))
  (frame-exit frame))

(run-frame-top-level (make-application-frame 'proof-sheet))
(gui-log:note "DONE")
