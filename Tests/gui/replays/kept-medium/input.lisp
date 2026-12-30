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
  '(("ball" (200 90 #xFF0000) (170 90 #xFF0000) (100 90 #x000000) (200 150 #x00FF00) (40 170 #xFFFF00)
     (90 170 #x00FFFF)
     (270 30 #x000000) (10 10 #x000000))
    ("record" (200 90 #xFF0000) (270 30 #x0000FF) (10 10 #x000000))
    ("repainted" (200 90 #xFFFFFF) (270 30 #x0000FF) (10 10 #xFFFFFF))))

(defun wrong-colors (name)
  (loop for (x y expected) in (rest (assoc name *places* :test #'string=))
        for actual = (color-at name x y)
        unless (= actual expected)
          collect (format nil "~A at ~D ~D: #~6,'0X, not #~6,'0X" name x y actual expected)))

(defun exercise ()
  (wait-for-log "READY")
  (settle)
  (let ((failures (loop for (name line) in '(("ball" "THROWN well, 0 records")
                                             ("record" "RECORDED") ("repainted" "REPAINTED"))
                        do (click 150 180)
                           (wait-for-log line)
                           (away)
                           (snap name)
                        append (wrong-colors name))))
    (click 150 180)
    (when failures
      (error "Wrong colors: ~{~A~^; ~}" failures)))
  (wait-for-log "ENDED"))
