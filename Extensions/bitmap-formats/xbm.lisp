;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;; The bitmap files of X11: C text with a bit for each pixel, the lowest first.
;;;

(in-package #:clim-internals)

(defun xbm-file-p (pathname)
  (with-open-file (stream pathname :external-format :latin-1)
    (let* ((start (make-string 4096))
           (end (read-sequence start stream)))
      (and (search "#define" start :end2 end)
           (not (find (code-char 0) start :end end))))))

(defun xbm-size (text suffix)
  "The number in the line of TEXT that defines a name with SUFFIX."
  (with-input-from-string (stream text)
    (loop for line = (read-line stream nil)
          while line
          do (let ((end (search suffix line :from-end t)))
               (when (and (alexandria:starts-with-subseq "#define" line) end)
                 (return (parse-integer line :start (+ end (length suffix)))))))))

(defun xbm-parse (text)
  (let* ((width (or (xbm-size text "width") (error "It has no width.")))
         (height (or (xbm-size text "height") (error "It has no height.")))
         (position (or (position #\{ text) (error "It has no pixels.")))
         (array (progn
                  (check-picture-size width height (* height (ceiling width 8) (length "0x0"))
                                      (- (length text) position))
                  (make-array (list height width) :element-type 'bit))))
    (flet ((next-byte ()
             (setf position (or (search "0x" text :start2 position :test #'char-equal)
                                (error "Pixels are missing.")))
             (multiple-value-bind (byte end)
                 (parse-integer text :start (+ position 2) :radix 16 :junk-allowed t)
               (setf position end)
               (if (typep byte '(unsigned-byte 8))
                   byte
                   (error "Only bitmaps of bytes can be read.")))))
      (dotimes (y height)
        (loop for left from 0 below width by 8
              for byte = (next-byte)
              do (loop for x from left below (min width (+ left 8))
                       for bit from 0
                       do (setf (aref array y x) (ldb (byte 1 bit) byte))))))
    (values array (list +background-ink+ +foreground-ink+))))

(defun xbm-parse-file (pathname)
  (handler-case (xbm-parse (alexandria:read-file-into-string pathname :external-format :latin-1))
    (error (cause)
      (unreadable-bitmap-file pathname cause))))

(defun write-xbm (array stream)
  (destructuring-bind (height width) (array-dimensions array)
    (unless (loop for index below (array-total-size array)
                  always (typep (row-major-aref array index) 'bit))
      (error 'unsupported-bitmap-format
             :format-control "A :BITMAP file has two colors, numbered 0 and 1. Use :PIXMAP or :PNG."))
    (format stream "#define image_width ~D~%#define image_height ~D~%" width height)
    (format stream "static unsigned char image_bits[] = {~%")
    (dotimes (y height)
      (loop for left from 0 below width by 8
            for byte = (loop for x from left below (min width (+ left 8))
                             for bit from 0
                             sum (ash (aref array y x) bit))
            do (format stream " 0x~2,'0x," byte))
      (terpri stream))
    (format stream "};~%")))
