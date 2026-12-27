(defpackage #:sdl2-failing-requests
  (:use #:clim #:clim-lisp))

(in-package #:sdl2-failing-requests)

(defun request (name &rest arguments)
  (apply (uiop:find-symbol* name '#:mcclim-sdl2) arguments))

(defun check-loop-lives ()
  (assert (eq :pong (request '#:sdl2-ping :synchronize 10))))

(defun check-error-comes-back (synchronize)
  (handler-case (request '#:sdl2-error "asked for" :synchronize synchronize)
    (error (condition)
      (assert (search "asked for" (princ-to-string condition))))
    (:no-error (&rest values)
      (error "The failing request returned ~S" values))))

(define-application-frame sdl2-failing-requests ()
  ()
  (:pretty-name "McCLIM Failing Requests")
  (:pane :interactor))

(define-sdl2-failing-requests-command (com-fail :name t) ()
  (check-error-comes-back t)
  (check-loop-lives)
  (check-error-comes-back 10)
  (check-loop-lives)
  (request '#:sdl2-error "asked for, nobody waits")
  (check-loop-lives)
  (gui-log:note "LOOP LIVES"))

(define-sdl2-failing-requests-command (com-quit :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level
 (make-application-frame 'sdl2-failing-requests :width 300 :height 200))
(gui-log:note "STOPPED")
