(in-package "GUI-DRIVER")

(defun block-place (name)
  (let* ((log (app-log)) (prefix (format nil "BLOCK ~A " name)))
    (with-input-from-string (stream log :start (+ (search prefix log) (length prefix)))
      (loop repeat 4 collect (read stream)))))

(defun light-pixels (picture left top right bottom)
  "The number of pixels in the rectangle that are not black."
  (parse-integer
   (uiop:run-program (list "magick" (path picture) "-crop"
                           (format nil "~Dx~D+~D+~D" (- right left) (- bottom top) left top)
                           "+repage" "-colorspace" "Gray" "-threshold" "1%"
                           "-precision" "12" "-format" "%[fx:round(mean*w*h)]" "info:")
                     :output :string)))

(defun exercise ()
  (wait-for-log "DRAWN")
  (settle)
  (snap "blocks")
  (dolist (name '("UNIFORM" "TILE"))
    (let* ((place (block-place name)) (light (apply #'light-pixels "blocks" place)))
      (format t "~&~A ~S: ~D pixels are not black~%" name place light)
      (destructuring-bind (left top right bottom) place
        (assert (and (> (- right left) 200) (> (- bottom top) 400))))
      (assert (zerop light) () "The glyph is not whole")))
  (key "q")
  (wait-for-log "STOPPED"))
