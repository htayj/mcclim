(in-package "GUI-DRIVER")

(defun color-at (name x y)
  (string-trim '(#\Space #\Newline)
               (uiop:run-program
                (list "magick" (path name) "-colorspace" "sRGB" "-type" "TrueColor" "-format"
                      (format nil "~{%[fx:round(p{~D,~D}.~A)]~^ ~}"
                              (loop for channel in '("r" "g" "b") append (list x y channel)))
                      "info:")
                :output :string)))

(defparameter *red* "1 0 0")
(defparameter *green* "0 1 0")
(defparameter *blue* "0 0 1")
(defparameter *black* "0 0 0")
(defparameter *white* "1 1 1")

(defparameter *places*
  `((15 5 ,*red*) (45 5 ,*green*) (15 35 ,*blue*) (45 35 ,*black*) (55 5 ,*white*)
    (85 5 ,*green*) (85 35 ,*black*) (105 5 ,*white*) (105 35 ,*white*)
    (155 5 ,*blue*) (185 5 ,*black*) (155 25 ,*white*) (185 25 ,*white*)
    (225 5 ,*red*) (238 17 ,*red*) (245 5 ,*white*) (225 25 ,*white*)
    (295 5 ,*red*) (305 5 ,*green*) (295 15 ,*blue*) (305 15 ,*black*)
    (285 5 ,*white*) (315 5 ,*white*) (295 25 ,*white*)))

(defun check-row (name top drawn)
  (loop for (x y color) in *places*
        for expected = (if drawn color *white*)
        for actual = (color-at name x (+ top y))
        unless (string= actual expected)
          collect (list name x (+ top y) actual expected)))

(defun check (name unrecorded)
  (settle)
  (away)
  (snap name)
  (let ((failures (append (check-row name 10 t) (check-row name 110 unrecorded))))
    (when failures
      (error "Wrong colors: ~{~S~^; ~}" failures))))

(defun exercise ()
  (settle)
  (xd "windowfocus" *win*)
  (check "displayed" nil)
  (key "d")
  (wait-for-log "DRAWN")
  (check "drawn-below" t)
  (key "r")
  (wait-for-log "REFRESHED")
  (check "refreshed" nil)
  (key "q")
  (wait-for-log "LEFT"))
