;;; License: LGPL-2.1+ (See file 'Copyright' for details).

(defpackage #:clim-pdf
  (:use #:clim #:clim-extensions #:clim-lisp #:clim-backend)
  (:export #:with-output-to-pdf-stream))

(in-package #:clim-pdf)

(defmacro with-output-to-pdf-stream
    ((stream-var file-stream &rest options) &body body)
  `(with-output-to-drawing-stream (,stream-var :pdf ,file-stream ,@options)
     ,@body))
