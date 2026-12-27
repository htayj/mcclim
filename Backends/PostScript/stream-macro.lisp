;;; License: LGPL-2.1+ (See file 'Copyright' for details).

(defpackage #:clim-postscript
  (:use #:clim #:clime #:climb #:clim-lisp)
  (:export #:with-output-to-postscript-stream))

(in-package #:clim-postscript)

(defmacro with-output-to-postscript-stream
    ((stream-var file-stream &rest options
      &key device-type multi-page scale-to-fit orientation header-comments
      &allow-other-keys)
     &body body)
  (declare (ignore device-type multi-page scale-to-fit orientation header-comments))
  `(with-output-to-drawing-stream (,stream-var :ps ,file-stream ,@options)
     ,@body))
