(in-package "GUI-DRIVER")

(defun color-at (name x y)
  (string-trim '(#\Space #\Newline)
               (uiop:run-program
                (list "magick" (path name) "-colorspace" "sRGB" "-type" "TrueColor" "-format"
                      (format nil "~{%[fx:round(255*u.p{~D,~D}.~A)]~^ ~}"
                              (loop for channel in '("r" "g" "b") append (list x y channel)))
                      "info:")
                :output :string)))

(defun wrong-colors (name &rest expected)
  (loop for x in '(30 90 150 210)
        for color in expected
        for actual = (color-at name x 30)
        unless (string= actual color)
          collect (format nil "~A ~D: ~A, not ~A" name x actual color)))

(defun exercise ()
  (wait-for-log "PROBE displayed")
  (away)
  (snap "displayed")
  (click 125 220)
  (wait-for-log "PROBE Recolor")
  (away)
  (snap "recolored")
  (let ((failures (append (wrong-colors "displayed"
                                        "255 0 0" "0 255 0" "0 255 0" "255 255 0")
                          (wrong-colors "recolored"
                                        "0 0 255" "0 255 0" "0 255 255" "0 255 255"))))
    (click 375 220)
    (when failures
      (error "Wrong colors: ~{~A~^; ~}" failures))))
