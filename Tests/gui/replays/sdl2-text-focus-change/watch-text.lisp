(in-package "MCCLIM-SDL2")

(defmethod handle-sdl2-event :before ((key (eql :textinput)) event)
  (sdl2-text-probe:log-probe "text event"))

(define-sdl2-request pump-events-for-a-while ()
  (sdl2-text-probe:log-probe "holding")
  (loop repeat 300
        do (sdl2-ffi.functions:sdl-pump-events)
           (sleep .01))
  (sdl2-text-probe:log-probe "released"))

(defun sdl2-text-probe:hold-events ()
  (pump-events-for-a-while))
