(in-package #:clim-internals)

(defun finish-light-start (backend)
  (when (and (eq backend :sdl2) (not (member :sdl2 *server-path-search-order*)))
    (setf *server-path-search-order*
          (loop for type in *server-path-search-order*
                when (eq type :null) collect :sdl2
                collect type)))
  (clime:prepare-classes)
  (pushnew :clim *features*))
