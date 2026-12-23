(in-package "GUI-DRIVER")

(defvar *failures* '())

(defun red-pixels (name)
  (parse-integer
   (uiop:run-program (list "magick" (path name) "-fill" "black" "+opaque" "red"
                           "-fill" "white" "-opaque" "red" "-precision" "12"
                           "-format" "%[fx:round(mean*w*h)]" "info:")
                     :output :string)))

(defun probe-count ()
  (count #\Newline (app-log)))

(defun click-and-wait (x y)
  (let ((before (probe-count)))
    (click x y)
    (unless (wait-until (lambda () (> (probe-count) before)))
      (error "No command ran after the click at ~D,~D" x y))
    (away)
    (sleep .3)))

(defun check-red (name expected)
  (snap name)
  (let ((actual (red-pixels name)))
    (format t "~&~A: ~D red pixels, expected ~D~%" name actual expected)
    (unless (= actual expected)
      (push (list name actual expected) *failures*))))

(defun finish-checks ()
  (click 550 250)
  (wait-for-log "PROBE stopped")
  (when *failures*
    (error "Wrong number of red pixels: ~S" (reverse *failures*))))

(defun exercise ()
  (loop for (trigger . steps)
          in '(("menu" ("draw" 28 15 10000) ("erase" 94 15 0)
                ("add" 153 15 10000) ("elsewhere" 234 15 20000))
               ("button" ("draw" 50 250 10000) ("erase" 150 250 0)
                ("add" 250 250 10000) ("elsewhere" 350 250 20000)))
        do (loop for (step x y expected) in steps
                 for name = (format nil "~A-~A" trigger step)
                 do (click-and-wait x y)
                    (check-red name expected)
                    (click-and-wait 450 250)
                    (check-red (format nil "~A-flushed" name) expected))
           (click-and-wait 440 15)
           (check-red (format nil "~A-reset" trigger) 0))
  (finish-checks))
