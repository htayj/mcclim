(defpackage #:sdl2-start
  (:use #:clim #:clim-lisp))

(in-package #:sdl2-start)

(defun hold-lock (lock)
  "Hold LOCK for two seconds in another thread, so that SDL2 is ready before the
thread that opens the port waits for it."
  (let ((held (sb-thread:make-semaphore)))
    (clim-sys:make-process
     (lambda ()
       (clim-sys:with-lock-held (lock)
         (sb-thread:signal-semaphore held)
         (sleep 2))))
    (sb-thread:wait-on-semaphore held)))

(define-application-frame sdl2-start ()
  ()
  (:pretty-name "McCLIM Start")
  (:pane :interactor))

(define-sdl2-start-command (com-quit :name t) ()
  (frame-exit *application-frame*))

(when (find-package "MCCLIM-SDL2")
  (hold-lock (symbol-value (find-symbol "*INITIALIZED-LOCK*" "MCCLIM-SDL2"))))

(run-frame-top-level
 (make-application-frame 'sdl2-start :width 300 :height 200))
(format *trace-output* "~&SDL2-START stopped~%")
(finish-output *trace-output*)
