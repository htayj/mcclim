(defpackage #:sdl2-pointer-position
  (:use #:clim #:clim-lisp))

(in-package #:sdl2-pointer-position)

(defun report (control &rest arguments)
  (format *trace-output* "~&SDL2-POINTER ~?~%" control arguments)
  (finish-output *trace-output*))

(define-application-frame sdl2-pointer-position ()
  ()
  (:pretty-name "McCLIM Pointer Position")
  (:pane :interactor))

(define-sdl2-pointer-position-command (com-where :name t) ()
  (multiple-value-bind (x y)
      (pointer-position (port-pointer (port *application-frame*)))
    (report "at ~D,~D" (round x) (round y))))

(define-sdl2-pointer-position-command (com-quit :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level
 (make-application-frame 'sdl2-pointer-position :width 300 :height 200))
(report "stopped")
