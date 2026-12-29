(in-package "GUI-DRIVER")

(defun ink-pixels (name color)
  "How many pixels within the border of the pane have COLOR."
  (parse-integer
   (uiop:run-program (list "magick" (path name) "-colorspace" "sRGB" "-type" "TrueColor"
                           "-crop" "298x149+1+1" "+repage"
                           "-fill" "black" "+opaque" color "-fill" "white" "-opaque" color
                           "-format" "%[fx:round(mean*w*h)]" "info:")
                     :output :string)
   :junk-allowed t))

(defun exercise ()
  (settle)
  (away)
  (snap "drawn")
  (loop for (color count) in `(("blue" ,(* 20 30)) ("red" ,(* 20 30)) ("lime" ,(* 20 30))
                               ("yellow" ,(- (* 298 149) (* 3 20 30))))
        for pixels = (ink-pixels "drawn" color)
        do (assert (= count pixels) () "~D pixels are ~A and not ~D" pixels color count))
  (click 150 180))
