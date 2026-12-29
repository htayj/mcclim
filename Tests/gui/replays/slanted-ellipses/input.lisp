(in-package "GUI-DRIVER")

(defun stray-pixels (image other)
  "The number of dark or blue pixels of IMAGE with none like them in OTHER at a distance of one.
X rounds the corners of lines to whole pixels, so an edge may be one pixel beside the other."
  (flet ((ink (name)
           (list "(" (path name) "-crop" "440x255+0+0" "+repage" "-colorspace" "sRGB"
                 "-type" "TrueColor" "-channel" "RGB" "-negate" "-separate" "+channel"
                 "-evaluate-sequence" "max" "-threshold" "50%" ")")))
    (parse-integer
     (uiop:run-program
      (append '("magick") (ink image)
              '("(") (ink other) '("-morphology" "Dilate" "Square:1" "-negate" ")")
              '("-compose" "Darken" "-composite" "-precision" "12"
                "-format" "%[fx:round(mean*w*h)]" "info:"))
      :output :string))))

(defun exercise ()
  (wait-for-log "READY")
  (settle)
  (snap "ellipses")
  (click 200 280)
  (away)
  (wait-for-log "STEP polygons")
  (settle)
  (snap "polygons")
  (let ((outside (stray-pixels "ellipses" "polygons"))
        (missing (stray-pixels "polygons" "ellipses")))
    (format t "~&STRAY: ~D pixels outside, ~D missing~%" outside missing)
    (assert (= 0 outside missing) ()
            "~D pixels of the ellipses are in the wrong place and ~D are missing" outside missing))
  (click 200 280))
