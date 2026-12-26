(in-package "GUI-DRIVER")

(defun pixels-of-color (image color)
  (let* ((histogram (uiop:run-program
                     (list "magick" (path image) "-alpha" "off" "-depth" "8"
                           "-format" "%c" "histogram:info:")
                     :output :lines))
         (line (find-if (lambda (line) (search color line)) histogram)))
    (if line (parse-integer line :junk-allowed t) 0)))

(defun exercise ()
  (away)
  (snap "patterns")
  (loop for (name color expected) in '(("yellow" "#FFFF00" 2560) ("blue" "#0000FF" 2560)
                                       ("green" "#00FF00" 4480))
        for pixels = (pixels-of-color "patterns" color)
        do (format t "~&PIXELS ~A ~D~%" name pixels)
        collect (= pixels expected) into right
        finally (unless (every #'identity right)
                  (error "The stripes do not show through the cells as they are")))
  (xd "windowfocus" *win*)
  (enter "Leave")
  (wait-for-log "STOPPED"))
