(in-package #:asdf-user)

(defsystem "mcclim-sdl2"
  :author "Daniel Kochmański"
  :description "SDL2 backend"
  :depends-on ("mcclim" "mcclim-render" "sdl2" "log4cl" "lparallel" "cl-opengl")
  :serial t
  :components ((:file "packages")
               (:file "utilities")      ; sdl2 glue
               (:file "resources")      ; sdl2 memory
               (:file "port")           ; sdl2 <-> clim
               (:file "pointer")        ; touch, mouse, cursors
               (:file "text-input")     ; keysyms, input methods
               (:file "keyboard")       ; keyboard
               (:file "screen")         ; screen dimensions and root window
               (:file "window")         ; mirrors
               (:file "medium-sw")      ; soft renderer (slow)
               ;; (:file "medium-hw")   ; sdl2 renderer (fast)
               (:file "plain-sheet")))  ; testing

(defsystem "mcclim-sdl2/opengl"
  :depends-on ("mcclim-sdl2" "cl-opengl")
  :components ((:file "medium-gl")))
