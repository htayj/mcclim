(defpackage #:sdl2-lost-window
  (:use #:clim #:clim-lisp))

(in-package #:mcclim-sdl2)

(define-sdl2-request sdl2-lost-window::make-lost-window (mirror)
  (let* ((window (sdl2-ffi.functions:sdl-create-window
                  "lost" 0 0 50 50 (autowrap:mask-apply 'sdl-window-flags '(:hidden))))
         (display (find-x11-window (sdl2-mirror-window mirror)))
         (x11-window (nth-value 1 (find-x11-window window))))
    (sdl2-ffi.functions:sdl-destroy-window window)
    (list display x11-window)))

(defun sdl2-lost-window::send-event (display x11-window)
  (cffi:with-foreign-object (event :uint8 192)
    (dotimes (index 192)
      (setf (cffi:mem-aref event :uint8 index) 0))
    (setf (cffi:mem-ref event :int) 33  ; ClientMessage
          (cffi:mem-ref event :int 48) 32) ; bits of an item, or the server refuses the event itself
    (cffi:foreign-funcall "XSendEvent" :pointer display :pointer x11-window :int 0 :long 0
                                       :pointer event :int))
  (call-x11 "XSync" display)
  (if (some #'identity (multiple-value-list (x11-window-state display x11-window)))
      :there
      :gone))

(define-sdl2-request sdl2-lost-window::send-event-in-loop (display x11-window)
  (sdl2-lost-window::send-event display x11-window))

(in-package #:sdl2-lost-window)

(define-application-frame sdl2-lost-window ()
  ()
  (:pretty-name "McCLIM Lost Window")
  (:pane :interactor))

(define-sdl2-lost-window-command (com-use :name t) ()
  (destructuring-bind (display x11-window)
      (make-lost-window (sheet-direct-mirror (frame-top-level-sheet *application-frame*))
                        :synchronize t)
    (gui-log:note "LOOP ~S" (send-event-in-loop display x11-window :synchronize t))
    (gui-log:note "OTHER PROCESS ~S" (send-event display x11-window))))

(define-sdl2-lost-window-command (com-quit :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level
 (make-application-frame 'sdl2-lost-window :width 300 :height 200))
(gui-log:note "STOPPED")
