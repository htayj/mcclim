(in-package #:clim-user)

(mcclim-sdl2::define-sdl2-request find-on-display-thread (port units)
  (assert (mcclim-sdl2::sdl2-thread-p))
  (find-graft :port port :units units))
