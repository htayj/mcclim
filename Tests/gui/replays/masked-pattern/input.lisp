(in-package "GUI-DRIVER")

(defun exercise ()
  (away)
  (snap "patterns")
  (dolist (left '(40 160))
    (loop for (dx y color) in '((20 45 "#FF0000") (60 45 "#00FF00")
                                (20 75 "#0000FF") (60 75 "#FFFF00"))
          for x = (+ left dx)
          for sample = (uiop:run-program
                        (list "magick" (path "patterns") "-alpha" "off" "-depth" "8"
                              "-format" (format nil "#%[hex:p{~D,~D}]" x y) "info:")
                        :output :string)
          do (format t "~&PIXEL ~D ~D ~A~%" x y sample)
             (assert (string-equal color sample))))
  (xd "windowfocus" *win*)
  (enter "Leave")
  (wait-for-log "STOPPED"))
