(defpackage #:sdl2-other-x-client
  (:use #:clim #:clim-lisp))

(in-package #:sdl2-other-x-client)

(sb-alien:load-shared-object "libX11.so.6" :dont-save t)

(defvar *errors* '() "The displays of the errors that came to the handler of this client.")

(cffi:defcallback count-error :int ((display :pointer) (event :pointer))
  (declare (ignore event))
  (push (cffi:pointer-address display) *errors*)
  0)

(defun fail-a-request (display)
  "Map a window that does not exist, and wait until the server has answered."
  (cffi:foreign-funcall "XMapWindow" :pointer display :unsigned-long 1 :int)
  (cffi:foreign-funcall "XSync" :pointer display :int 0 :int))

(cffi:foreign-funcall "XInitThreads" :int)
(cffi:foreign-funcall "XSetErrorHandler" :pointer (cffi:callback count-error) :pointer)
(defvar *display* (cffi:foreign-funcall "XOpenDisplay" :pointer (cffi:null-pointer) :pointer))

(defun note-errors (when)
  (gui-log:note "~A: ~D of its own, ~D of others" when
                (count (cffi:pointer-address *display*) *errors*)
                (count (cffi:pointer-address *display*) *errors* :test-not #'eql)))

(in-package #:mcclim-sdl2)

(define-sdl2-request sdl2-other-x-client::fail-in-sdl2 ()
  (sdl2-other-x-client::fail-a-request *x11-display*))

(in-package #:sdl2-other-x-client)

(define-application-frame sdl2-other-x-client ()
  ()
  (:pretty-name "McCLIM Other Client")
  (:pane :interactor))

(define-sdl2-other-x-client-command (com-use :name t) ()
  (fail-a-request *display*)
  (fail-in-sdl2 :synchronize t)
  (note-errors "OPEN"))

(define-sdl2-other-x-client-command (com-quit :name t) ()
  (frame-exit *application-frame*))

(fail-a-request *display*)
(note-errors "BEFORE")
(let ((frame (make-application-frame 'sdl2-other-x-client :width 300 :height 200)))
  (run-frame-top-level frame)
  (mapc #'destroy-port (copy-list climi::*all-ports*)))
(fail-a-request *display*)
(note-errors "AFTER")
