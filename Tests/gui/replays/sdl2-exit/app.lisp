(defpackage #:sdl2-exit
  (:use #:clim #:clim-lisp))

(in-package #:sdl2-exit)

(defun report (name)
  (format *trace-output* "~&SDL2-EXIT ~A~%" name)
  (finish-output *trace-output*))

(defun warp-pointer-forever (warp)
  (loop (loop repeat 50
              do (funcall warp 100 100))
        (funcall warp 100 100 :synchronize t)))

(define-application-frame sdl2-exit ()
  ()
  (:pretty-name "McCLIM Exit")
  (:pane :interactor))

(define-sdl2-exit-command (com-warp :name t) ()
  (when (find-package "MCCLIM-SDL2")
    (let ((warp (find-symbol "SDL2-WARP-MOUSE-GLOBAL" "MCCLIM-SDL2")))
      (clim-sys:make-process (lambda () (warp-pointer-forever warp))
                             :name "Pointer warps")))
  (report "warping"))

(define-sdl2-exit-command (com-quit :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level
 (make-application-frame 'sdl2-exit :width 300 :height 200))
(report "stopped")
