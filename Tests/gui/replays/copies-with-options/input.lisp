(in-package "GUI-DRIVER")

(defun color-at (name x y)
  (let ((parts (uiop:split-string
                (uiop:run-program
                 (list "magick" (path name) "-colorspace" "sRGB" "-type" "TrueColor" "-format"
                       (format nil "~{%[fx:round(255*u.p{~D,~D}.~A)]~^ ~}"
                               (loop for channel in '("r" "g" "b")
                                     append (list x y channel)))
                       "info:")
                 :output :string)
                :separator " ")))
    (reduce (lambda (color part) (+ (* 256 color) (parse-integer part))) parts
            :initial-value 0)))

(defparameter *places*
  '(("pattern" (20 20 #xFF0000) (40 20 #x0000FF) (60 20 #xFFFFFF))
    ("moved" (107 20 #xFFFFFF) (112 12 #xFF0000) (147 27 #x0000FF) (152 20 #xFFFFFF))
    ("scaled" (157 20 #xFFFFFF) (162 12 #xFF0000) (197 27 #x0000FF) (202 20 #xFFFFFF))
    ("clipped" (215 15 #xFFFFFF) (222 12 #xFF0000) (237 17 #x0000FF) (245 15 #xFFFFFF)
     (225 25 #xFFFFFF))
    ("through a pixmap" (15 65 #xFFFFFF) (22 62 #xFF0000) (37 67 #x0000FF) (45 65 #xFFFFFF)
     (25 75 #xFFFFFF))))

(defun wrong-colors (name)
  (loop for (place . points) in *places*
        append (loop for (x y expected) in points
                     for actual = (color-at name x y)
                     unless (= actual expected)
                       collect (format nil "~A, ~A at ~D ~D: #~6,'0X, not #~6,'0X"
                                       name place x y actual expected))))

(defun exercise ()
  (wait-for-log "READY")
  (settle)
  (let ((failures (loop for name in '("recording" "plain")
                        do (click 150 150)
                           (wait-for-log (format nil "COPIED ~A" name))
                           (away)
                           (snap name)
                        append (wrong-colors name))))
    (click 150 150)
    (when failures
      (error "Wrong colors: ~{~A~^; ~}" failures)))
  (wait-for-log "ENDED"))
