;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright (c) 2016 Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;

(in-package #:clim-internals)

(defun unreadable-bitmap-file (pathname cause)
  (error 'unsupported-bitmap-format
         :format-control "~A cannot be read as an image: ~A"
         :format-arguments (list pathname cause)))

(defmacro define-opticl-reader (name opticl-reader)
  `(defun ,name (image-pathname)
     (convert-opticl-img
      (handler-case (,opticl-reader image-pathname)
        (error (cause)
          (unreadable-bitmap-file image-pathname cause))))))

(define-opticl-reader opticl-read-bitmap-file opticl:read-image-file)
(define-opticl-reader opticl-read-gif-file opticl:read-gif-file)
(define-opticl-reader opticl-read-jpg-file opticl:read-jpeg-file)
(define-opticl-reader opticl-read-pbm-file opticl:read-pbm-file)
(define-opticl-reader opticl-read-pgm-file opticl:read-pgm-file)
(define-opticl-reader opticl-read-png-file opticl:read-png-file)
(define-opticl-reader opticl-read-pnm-file opticl:read-pnm-file)
(define-opticl-reader opticl-read-ppm-file opticl:read-ppm-file)
(define-opticl-reader opticl-read-tiff-file opticl:read-tiff-file)

(defun call-with-bitmap-output (function destination element-type)
  "Call FUNCTION with a stream that writes to DESTINATION, which is a file or a stream."
  (if (streamp destination)
      (funcall function destination)
      (with-open-file (stream destination :direction :output :if-exists :supersede
                                          :element-type element-type)
        (funcall function stream)))
  destination)

(defun call-with-bitmap-text-output (function destination)
  (if (and (streamp destination)
           (not (subtypep (stream-element-type destination) 'character)))
      (let ((text (with-output-to-string (stream) (funcall function stream))))
        (write-sequence (map '(vector (unsigned-byte 8)) #'char-code text) destination)
        destination)
      (call-with-bitmap-output function destination 'character)))

(defmacro define-opticl-image-file-writer (format fn)
  `(define-bitmap-file-writer ,format (image destination)
     (let* ((width (pattern-width image))
            (height (pattern-height image))
            (pattern (%collapse-pattern image 0 0 width height))
            (rgba-array (pattern-array pattern))
            (array (opticl:coerce-image (convert-to-opticl-img rgba-array)
                                        'opticl:8-bit-rgba-image)))
       (declare (type opticl:8-bit-rgba-image array))
       (call-with-bitmap-output (lambda (stream) (funcall ,fn stream array))
                                destination '(unsigned-byte 8)))))

(setf (gethash :fallback climi::*bitmap-file-readers*)
      #'opticl-read-bitmap-file)

(define-opticl-image-file-writer :tiff #'opticl:write-tiff-stream)
(define-opticl-image-file-writer :tif #'opticl:write-tiff-stream)
(define-opticl-image-file-writer :jpeg #'opticl:write-jpeg-stream)
(define-opticl-image-file-writer :jpg #'opticl:write-jpeg-stream)
(define-opticl-image-file-writer :png #'opticl:write-png-stream)
(define-opticl-image-file-writer :pbm #'opticl:write-pbm-stream)
(define-opticl-image-file-writer :pgm #'opticl:write-pgm-stream)
(define-opticl-image-file-writer :gif #'opticl:write-gif-stream)

(setf (gethash :fallback climi::*bitmap-file-writers*)
      (gethash :png climi::*bitmap-file-writers*))

(define-bitmap-file-writer :bitmap (image destination)
  (call-with-bitmap-text-output (lambda (stream) (write-xbm (pattern-array image) stream))
                                destination))

(define-bitmap-file-writer :pixmap (image destination)
  (call-with-bitmap-text-output (lambda (stream) (write-xpm image stream)) destination))

(dolist (format '(:xpm :pixmap-3))
  (setf (gethash format climi::*bitmap-file-writers*)
        (gethash :pixmap climi::*bitmap-file-writers*)))

(defun convert-to-opticl-img (array)
  (let* ((height (array-dimension array 0))
         (width (array-dimension array 1))
         (dest (make-array (list height width 4)
                           :element-type '(unsigned-byte 8))))
    (loop for y from 0 to (1- height)
          do (loop for x from 0 to (1- width)
                   for pixel = (aref array y x)
                   do (setf (aref dest y x 0) (ldb (byte 8 16) pixel)
                            (aref dest y x 1) (ldb (byte 8  8) pixel)
                            (aref dest y x 2) (ldb (byte 8  0) pixel)
                            (aref dest y x 3) (ldb (byte 8 24) pixel))))
    dest))

(defun convert-opticl-img (img)
  "Converts opticl image format to RGBA array."
  (let* ((height (array-dimension img 0))
         (width (array-dimension img 1))
         (array (make-array (list height width)
                            :element-type '(unsigned-byte 32))))
    (etypecase img
      (opticl:gray-image
       (opticl:do-pixels (y x) img
         (let ((v (aref img y x)))
           (setf (aref array y x) (logior (ash v     0)
                                          (ash v     8)
                                          (ash v    16)
                                          (ash #xff 24))))))

      (opticl:gray-alpha-image
       (opticl:do-pixels (y x) img
         (let ((v (aref img y x 0))
               (a (aref img y x 1)))
           (setf (aref array y x) (logior (ash v  0)
                                          (ash v  8)
                                          (ash v 16)
                                          (ash a 24))))))

      (opticl:rgb-image
       (opticl:do-pixels (y x) img
         (setf (aref array y x) (logior (ash (aref img y x 2)  0)
                                        (ash (aref img y x 1)  8)
                                        (ash (aref img y x 0) 16)
                                        (ash #xff             24)))))

      (opticl:rgba-image
       (opticl:do-pixels (y x) img
         (setf (aref array y x) (logior (ash (aref img y x 2)  0)
                                        (ash (aref img y x 1)  8)
                                        (ash (aref img y x 0) 16)
                                        (ash (aref img y x 3) 24))))))
    array))


;;; Bitmap images
;;;
;;; Based on CLIM 2.2, with an extension permitting the definition of
;;; new image formats by the user.

;;; It is also the default format, for files whose name says what they are.
(define-bitmap-file-reader :bitmap (pathname)
  (if (xbm-file-p pathname)
      (xbm-parse-file pathname)
      (opticl-read-bitmap-file pathname)))

(define-bitmap-file-reader :xpm (pathname)
  (xpm-parse-file pathname))

(define-bitmap-file-reader :pixmap (pathname)
  (read-bitmap-file :xpm pathname))

(define-bitmap-file-reader :pixmap-3 (pathname)
  (read-bitmap-file :xpm pathname))

(define-bitmap-file-reader :gif (pathname)
  (opticl-read-gif-file pathname))

(define-bitmap-file-reader :jpg (pathname)
  (opticl-read-jpg-file pathname))

(define-bitmap-file-reader :jpeg (pathname)
  (opticl-read-jpg-file pathname))

(define-bitmap-file-reader :pbm (pathname)
  (opticl-read-pbm-file pathname))

(define-bitmap-file-reader :pgm (pathname)
  (opticl-read-pgm-file pathname))

(define-bitmap-file-reader :png (pathname)
  (opticl-read-png-file pathname))

(define-bitmap-file-reader :pnm (pathname)
  (opticl-read-pnm-file pathname))

(define-bitmap-file-reader :ppm (pathname)
  (opticl-read-ppm-file pathname))

(define-bitmap-file-reader :tiff (pathname)
  (opticl-read-tiff-file pathname))
