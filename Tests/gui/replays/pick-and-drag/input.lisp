(in-package #:gui-driver)

(defun times-logged (text)
  (loop with log = (app-log)
        for start = (search text log) then (search text log :start2 (1+ start))
        while start
        count t))

(defun crop (name x y width height)
  (let ((part (format nil "~A-~D-~D" name x y)))
    (uiop:run-program (list "magick" (path name) "-crop" (format nil "~Dx~D+~D+~D" width height x y)
                            "+repage" (path part)))
    part))

(defun check-shapes ()
  "In every row a line and a circle are one presentation, and the gap between them is empty."
  (away)
  (snap "shapes")
  (loop for (kind picks boxed) in '(("NIL" 1 nil) ("T" 2 t) ("POSITION" 2 nil) ("HIGHLIGHTING" 1 t))
        for y from 30 by 50
        for picture = (format nil "pointed-~(~A~)" kind)
        for text = (format nil "SHAPE ~A;" kind)
        do (move 90 y)
           (settle)
           (snap picture)
           (assert (plusp (diff "shapes" picture)) () "~A is not highlighted" kind)
           (assert (eq boxed (plusp (diff (crop "shapes" 50 (- y 16) 20 32)
                                          (crop picture 50 (- y 16) 20 32))))
                   () "~A is highlighted ~:[in one box~;in pieces~]" kind boxed)
           (click 60 y)
           (settle)
           (click 90 y)
           (wait-for-log text)
           (settle)
           (assert (= picks (times-logged text)) () "~A was picked ~D times, not ~D"
                   kind (times-logged text) picks)))

(defun check-counters ()
  "A click on a square makes it larger."
  (loop for (x counts) in '((145 "0 0 1") (25 "1 0 1") (145 "1 0 2"))
        do (click x 235)
           (wait-for-log (format nil "COUNT ~A;" counts)))
  (away)
  (snap "counted")
  (loop for (x y green) in '((38 248 t) (42 248 nil) (88 238 t) (92 238 nil) (168 258 t) (172 258 nil))
        do (assert (eq green (string= "0,255,0" (color-at "counted" x y))) ()
                   "~D ~D is ~A" x y (color-at "counted" x y))))

(defun color-at (name x y)
  (string-trim '(#\Space #\Newline)
               (uiop:run-program
                (list "magick" (path name) "-colorspace" "sRGB" "-type" "TrueColor" "-format"
                      (format nil "~{%[fx:round(255*u.p{~D,~D}.~A)]~^,~}"
                              (loop for channel in '("r" "g" "b") append (list x y channel)))
                      "info:")
                :output :string)))

(defun drag (x1 y1 x2 y2)
  (xd "mousemove" "--window" *win* x1 y1 "mousedown" 1)
  (move (floor (+ x1 x2) 2) (floor (+ y1 y2) 2))
  (move x2 y2)
  (xd "mouseup" 1)
  (settle))

(defun check-drags ()
  "The first source goes to the second target and to a blank place, and no source to its own target."
  (drag 50 315 230 365)
  (wait-for-log "DROP 0 to 1;")
  (drag 50 365 230 365)
  (drag 50 315 350 280)
  (wait-for-log "DROP 0 to nowhere;")
  (assert (= 2 (times-logged "DROP")))
  (away)
  (snap "dropped")
  (assert (zerop (diff "counted" "dropped")) () "A drag leaves pixels"))

(defun exercise ()
  (wait-for-log "READY")
  (check-shapes)
  (check-counters)
  (check-drags)
  (close-window))
