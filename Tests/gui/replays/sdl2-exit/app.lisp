(defpackage #:sdl2-exit
  (:use #:clim #:clim-lisp))

(in-package #:sdl2-exit)

(defun report (name)
  (format *trace-output* "~&SDL2-EXIT ~A~%" name)
  (finish-output *trace-output*))

(defun query-pointer-forever (query)
  (loop (loop repeat 50
              do (funcall query))
        (funcall query :synchronize t)))

(define-application-frame sdl2-exit ()
  ()
  (:pretty-name "McCLIM Exit")
  (:pane :interactor))

(define-sdl2-exit-command (com-query :name t) ()
  (when (find-package "MCCLIM-SDL2")
    (let ((query (find-symbol "SDL2-GET-GLOBAL-MOUSE-STATE" "MCCLIM-SDL2")))
      (clim-sys:make-process (lambda () (query-pointer-forever query))
                             :name "Pointer queries")))
  (report "querying"))

(define-sdl2-exit-command (com-quit :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level
 (make-application-frame 'sdl2-exit :width 300 :height 200))
(report "stopped")
