(in-package "GUI-DRIVER")

;;; The frame is in the lower right corner of a screen of 1280 x 900 pixels.

(defun geometries (label)
  "Pairs of a window and its place and size, for the lines of the log that begin with LABEL."
  (with-input-from-string (log (app-log))
    (loop for line = (read-line log nil)
          while line
          when (uiop:string-prefix-p label line)
            collect (let ((*read-eval* nil)
                          (start (length label)))
                      (multiple-value-bind (window end) (read-from-string line t nil :start start)
                        (list window (read-from-string line t nil :start end)))))))

(defun wait-for-windows (number)
  (unless (wait-until (lambda () (= (length (geometries "SHOWN ")) number)))
    (error "~D windows were shown, not ~D" (length (geometries "SHOWN ")) number))
  (settle))

(defun check-places ()
  "Each menu has its place and size when it is shown first, and keeps them."
  (let ((menus (rest (geometries "SHOWN "))))
    (loop for (window geometry) in (geometries "CHANGED ")
          for shown = (second (assoc window menus))
          do (assert (null shown) () "A menu was shown at ~S and then moved to ~S"
                     shown geometry))
    (loop for (nil (x y width height)) in menus
          do (assert (and (<= 680 x) (<= 400 y) (<= (+ x width) 1280) (<= (+ y height) 900)) ()
                     "A menu is shown at ~D ~D with ~D x ~D" x y width height))))

(defun exercise ()
  (wait-for-log "WATCHING")
  (settle)
  (let ((windows (length (geometries "SHOWN "))))
    (assert (= windows 1))
    (move 580 470)
    (xd "click" 3)
    (wait-for-windows 2)
    (check-places)
    (key "Escape")
    (click 200 200 .3)
    (click 25 15 .3)
    (wait-for-windows 3)
    (check-places)
    (click 25 77 .3)
    (wait-for-windows 4)
    (check-places))
  (snap "menus" t)
  (click 25 108 .3)
  (wait-for-log "STOPPED"))
