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

(defun next-picture (step)
  (click 150 225)
  (wait-for-log (format nil "DONE ~A" step))
  (away)
  (snap step))

(defun wrong-colors (name &rest places)
  "PLACES are lists of a row and its color to the left and to the right of the edge between the
children, which is at column 100."
  (loop for (y expected) in places
        append (loop for x in '(90 110)
                     for actual = (color-at name x y)
                     unless (= actual expected)
                       collect (format nil "~A ~D ~D: #~6,'0X, not #~6,'0X"
                                       name x y actual expected))))

(defun exercise ()
  (settle)
  (next-picture "add-children")
  (settle)
  (let ((failures (append (progn (next-picture "draw-in-turn")
                                 (wrong-colors "draw-in-turn" '(20 #x00FF00) '(60 #x0000FF)))
                          (progn (next-picture "copy-in-turn")
                                 (wrong-colors "copy-in-turn" '(100 #xFF0000) '(130 #xFF0000)))
                          (progn (next-picture "draw-around-a-repaint")
                                 (wrong-colors "draw-around-a-repaint" '(170 #x00FF00))))))
    (click 150 225)
    (when failures
      (error "Wrong colors: ~{~A~^; ~}" failures)))
  (wait-for-log "ENDED"))
