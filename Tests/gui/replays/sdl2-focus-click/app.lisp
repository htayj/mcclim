(defpackage #:sdl2-focus-click
  (:use #:clim #:clim-lisp))

(in-package #:sdl2-focus-click)

(defclass click-pane (basic-pane) ())

(defmethod handle-event ((pane click-pane) (event pointer-button-press-event))
  (format *trace-output* "~&FOCUS-CLICK pressed~%")
  (finish-output *trace-output*)
  (when (eql (pointer-event-button event) +pointer-right-button+)
    (frame-exit (pane-frame pane))))

(define-application-frame sdl2-focus-click ()
  ()
  (:pretty-name "McCLIM Focus Click")
  (:pane (make-pane 'click-pane :background +beige+)))

(run-frame-top-level
 (make-application-frame 'sdl2-focus-click :width 400 :height 300))
