(in-package "CLIM-USER")

(require "SB-POSIX")
(sb-posix:setenv "SDL_VIDEO_ALLOW_SCREENSAVER" "0" 1)

(define-application-frame screensaver () ()
  (:pane :interactor)
  (:geometry :width 300 :height 200))

(define-screensaver-command (com-ask :name t) ()
  (gui-log:note "ALLOWED ~D" (if (find-package "MCCLIM-SDL2")
                                 (cffi:foreign-funcall "SDL_IsScreenSaverEnabled" :int)
                                 0)))

(define-screensaver-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'screensaver))
(gui-log:note "STOPPED")
