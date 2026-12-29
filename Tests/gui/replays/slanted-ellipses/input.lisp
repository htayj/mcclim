(in-package "GUI-DRIVER")

(defun clearly-different-pixels (reference image)
  "Smooth edges may differ a little, so a pixel counts when it differs by more than half."
  (parse-integer
   (uiop:run-program
    (list "magick" (path reference) (path image) "-colorspace" "sRGB" "-type" "TrueColor"
          "-compose" "difference" "-composite" "-channel" "RGB" "-separate" "+channel"
          "-evaluate-sequence" "max" "-threshold" "50%" "-precision" "12"
          "-format" "%[fx:round(mean*w*h)]" "info:")
    :output :string)))

(defun exercise ()
  (wait-for-log "READY")
  (settle)
  (snap "ellipses")
  (click 200 280)
  (away)
  (wait-for-log "STEP polygons")
  (settle)
  (snap "polygons")
  (let ((count (clearly-different-pixels "ellipses" "polygons")))
    (format t "~&CLEARLY DIFFERENT: ~D pixels~%" count)
    (assert (< count 150) () "~D pixels of the ellipses are in the wrong place" count))
  (click 200 280))
