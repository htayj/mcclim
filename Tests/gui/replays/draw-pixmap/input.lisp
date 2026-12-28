(in-package "GUI-DRIVER")

(defun color-at (name x y)
  (string-trim '(#\Space #\Newline)
               (uiop:run-program
                (list "magick" (path name) "-colorspace" "sRGB" "-type" "TrueColor" "-format"
                      (format nil "~{%[fx:round(255*u.p{~D,~D}.~A)]~^ ~}"
                              (loop for channel in '("r" "g" "b") append (list x y channel)))
                      "info:")
                :output :string)))

(defparameter *colors*
  '((30 30 "255 0 0") (60 30 "255 255 255") (90 30 "255 0 0") (112 30 "255 255 255")
    (150 30 "255 0 0") (168 48 "255 0 0") (175 60 "255 255 255")
    (200 30 "255 0 0") (220 30 "255 255 255") (270 30 "0 255 0") (300 30 "255 255 255")
    (125 270 "0 255 0") (270 262 "0 0 255")
    (30 130 "255 0 0") (60 130 "0 255 255") (90 130 "255 255 255")))

(defun wrong-colors (name)
  (loop for (x y expected) in *colors*
        for actual = (color-at name x y)
        unless (string= actual expected)
          collect (format nil "~A ~D ~D: ~A, not ~A" name x y actual expected)))

(defun exercise ()
  (wait-for-log "PROBE displayed")
  (away)
  (snap "displayed")
  (click 125 220)
  (wait-for-log "PROBE Refresh")
  (away)
  (snap "refreshed")
  (let ((failures (append (wrong-colors "displayed") (wrong-colors "refreshed"))))
    (click 375 220)
    (when failures
      (error "Wrong colors: ~{~A~^; ~}" failures))))
