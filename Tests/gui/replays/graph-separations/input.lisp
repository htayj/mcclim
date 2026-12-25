(in-package "GUI-DRIVER")

(defun show (index name)
  (click (+ 40 (* 80 index)) 680)
  (wait-for-log (format nil "PROBE ~A" name))
  (away)
  (snap name))

(defun exercise ()
  (loop for name in '("Default" "Genera" "Wide")
        for index from 0
        do (show index name))
  (let ((genera (diff "Default" "Genera"))
        (wide (diff "Default" "Wide")))
    (click 280 680)
    (assert (zerop genera) () "~D pixels differ from separations of 20 and 10" genera)
    (assert (< 1000 wide) () "Only ~D pixels change with the separations" wide)))
