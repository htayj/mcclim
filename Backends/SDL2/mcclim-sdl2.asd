(in-package #:asdf-user)

(defsystem "mcclim-sdl2"
  :author "Daniel Kochmański"
  :description "SDL2 backend"
  :depends-on ("mcclim-sdl2/base" "mcclim-sdl2/slow"))

(defsystem "mcclim-sdl2/base"
  :depends-on ("clim-core"
               "mcclim-null"
               "sdl2"
               "log4cl"
               "lparallel"
               "float-features")
  :serial t
  :components ((:file "packages")
               (:file "utilities")      ; sdl2 glue
               (:file "resources")      ; sdl2 memory
               (:file "port")           ; sdl2 <-> clim
               (:file "clipboard")
               (:file "saved-image")
               (:file "pointer")        ; touch, mouse, cursors
               (:file "text-input")     ; keysyms, input methods
               (:file "keyboard")       ; keyboard
               (:file "screen")         ; screen dimensions and root window
               (:file "window")         ; mirrors
               ))

;;; Soft renderer (slow)
(defsystem "mcclim-sdl2/slow"
  :depends-on ("mcclim-sdl2/base" "mcclim-render")
  :components ((:file "medium-sw")
               (:file "kept-dispatch" :depends-on ("medium-sw"))))

;;; SDL2 renderer (fast)
(defsystem "mcclim-sdl2/fast"
  :depends-on ("mcclim-sdl2/base")
  :components ((:file "medium-hw")))

;;; Hack fixed function OpenGL renderer
(defsystem "mcclim-sdl2/opengl"
  :depends-on ("mcclim-sdl2/base"
               "mcclim-fonts/truetype"
               "cl-opengl")
  :components ((:file "medium-gl")))

(defsystem "mcclim-sdl2/full"
  :depends-on ("mcclim"
               "mcclim-sdl2/base"
               "mcclim-sdl2/slow"
               "mcclim-sdl2/fast"
               "mcclim-sdl2/opengl")
  :components ((:file "plain-sheet")))  ; testing
