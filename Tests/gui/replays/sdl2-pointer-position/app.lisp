(defpackage #:sdl2-pointer-position
  (:use #:clim #:clim-lisp))

(in-package #:sdl2-pointer-position)

(defun report (control &rest arguments)
  (gui-log:note "SDL2-POINTER ~?" control arguments))

(define-application-frame sdl2-pointer-position ()
  ()
  (:pretty-name "McCLIM Pointer Position")
  (:pane :interactor))

(define-sdl2-pointer-position-command (com-where :name t) ()
  (multiple-value-bind (x y)
      (climb:pointer-screen-position (port-pointer (port *application-frame*)))
    (report "at ~D,~D" (round x) (round y))
    (let* ((pointer (port-pointer (port *application-frame*)))
           (sheet (pointer-sheet pointer)))
      (multiple-value-bind (graft-x graft-y)
          (multiple-value-call #'transform-position
            (sheet-delta-transformation sheet (graft sheet)) (pointer-position pointer))
        (report "in a sheet that is ~:[not ~;~]the screen, at ~D,~D"
                (eq sheet (graft sheet)) (round graft-x) (round graft-y))))))

(define-sdl2-pointer-position-command (com-quit :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level
 (make-application-frame 'sdl2-pointer-position :width 300 :height 200))
(report "stopped")
