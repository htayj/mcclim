(in-package "GUI-DRIVER")

(defun log-lines (prefix)
  (remove prefix (uiop:split-string (app-log) :separator '(#\Newline))
          :test-not #'uiop:string-prefix-p))

(defun color-at (name x y)
  (string-trim '(#\Space #\Newline)
               (uiop:run-program
                (list "magick" (path name) "-colorspace" "sRGB" "-type" "TrueColor" "-format"
                      (format nil "~{%[fx:round(255*u.p{~D,~D}.~A)]~^ ~}"
                              (loop for channel in '("r" "g" "b") append (list x y channel)))
                      "info:")
                :output :string)))

(defun buttons ()
  "The latest places of the three buttons."
  (loop for line in (last (log-lines "BUTTON ") 3)
        for (nil id x y) = (uiop:split-string line)
        collect (list id (parse-integer x) (parse-integer y))))

(defun expect-colors (picture)
  (snap picture)
  (loop for (id x y) in (buttons)
        for expected in '("255 0 0" "0 255 0" "0 0 255")
        for color = (color-at picture x y)
        do (unless (equal expected color)
             (error "~A: ~A has the color ~A and not ~A" picture id color expected))))

(defun expect-faded-red (picture)
  "The red picture of the inactive button on white is halfway between the two."
  (destructuring-bind (x y)
      (mapcar #'parse-integer (rest (uiop:split-string (first (last (log-lines "INACTIVE "))))))
    (let ((color (mapcar #'parse-integer (uiop:split-string (color-at picture x y)))))
      (unless (every (lambda (part wanted) (<= (abs (- part wanted)) 3)) color '(255 128 128))
        (error "~A: the inactive button has the color ~S" picture color)))))

(defun press (id value)
  (settle)
  (destructuring-bind (x y) (rest (assoc id (buttons) :test #'string=))
    (click x y .3))
  (wait-for-log (format nil "VALUE ~A" value))
  (settle)
  (pause .6))

(defun dialog (command first-value second-value)
  (let ((shown (length (log-lines "SHOWN"))))
    (enter command)
    (wait-until (lambda () (< shown (length (log-lines "SHOWN")))))
    (settle)
    (expect-colors (format nil "~A-open" command))
    (expect-faded-red (format nil "~A-open" command))
    (press "BLUE" first-value)
    (expect-colors (format nil "~A-blue" command))
    (press "GREEN" second-value)
    (expect-colors (format nil "~A-green" command))
    (key "ctrl+bracketleft")
    (wait-for-log (format nil "RETURNED ~A" second-value))
    (settle)))

(defun exercise ()
  (settle)
  (dialog "One" ":BLUE" ":GREEN")
  (dialog "Some" "(:RED :BLUE)" "(:RED :GREEN :BLUE)")
  (enter "Leave"))
