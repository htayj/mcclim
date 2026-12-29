(in-package #:clim-internals)

(defun finish-light-start ()
  (clime:prepare-classes)
  (pushnew :clim *features*))
