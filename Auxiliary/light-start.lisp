(in-package #:clim-internals)

;;; Expand to the ordinary drawing protocol, so code compiled now can use
;;; either output backend once the application loads it.
(eval-when (:compile-toplevel :load-toplevel :execute)
  (unless (find-package :clim-pdf)
    (defpackage #:clim-pdf
      (:use #:clim #:clime #:climb #:clim-lisp)
      (:export #:with-output-to-pdf-stream)))
  (unless (find-package :clim-postscript)
    (defpackage #:clim-postscript
      (:use #:clim #:clime #:climb #:clim-lisp)
      (:export #:with-output-to-postscript-stream))))

(unless (macro-function 'clim-pdf:with-output-to-pdf-stream)
  (defmacro clim-pdf:with-output-to-pdf-stream ((stream file &rest options) &body body)
    `(with-output-to-drawing-stream (,stream :pdf ,file ,@options) ,@body)))

(unless (macro-function 'with-output-to-postscript-stream)
  (defmacro with-output-to-postscript-stream ((stream file &rest options) &body body)
    `(with-output-to-drawing-stream (,stream :ps ,file ,@options) ,@body)))

(defun finish-light-start (backend)
  (when (and (eq backend :sdl2) (not (member :sdl2 *server-path-search-order*)))
    (setf *server-path-search-order*
          (loop for type in *server-path-search-order*
                when (eq type :null) collect :sdl2
                collect type)))
  (clime:prepare-classes)
  (pushnew :clim *features*))
