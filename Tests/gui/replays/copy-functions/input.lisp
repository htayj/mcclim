(in-package "GUI-DRIVER")

(defun color-at (name x y)
  (let ((parts (uiop:split-string
                (uiop:run-program
                 (list "magick" (path name) "-colorspace" "sRGB" "-type" "TrueColor" "-format"
                       (format nil "~{%[fx:round(255*u.p{~D,~D}.~A)]~^ ~}"
                               (loop for channel in '("r" "g" "b")
                                     append (list x y channel)))
                       "info:")
                 :output :string)
                :separator " ")))
    (reduce (lambda (color part) (+ (* 256 color) (parse-integer part))) parts
            :initial-value 0)))

(defun exercise ()
  (wait-for-log "PROBE refused")
  (wait-for-log "PROBE copied")
  (away)
  (snap "copied")
  (let ((failures
          (loop for function in (list boole-1 boole-2 boole-xor boole-and boole-ior
                                      boole-andc2 boole-c1 boole-clr boole-set)
                for expected = (ldb (byte 24 0) (boole function #xFF0000 #x00FFFF))
                for x from 60 by 40
                append (loop for (operator y) in '(("COPY-AREA" 20) ("COPY-FROM-PIXMAP" 70)
                                                   ("COPY-TO-PIXMAP" 120))
                             for actual = (color-at "copied" x y)
                             unless (= actual expected)
                               collect (format nil "~A ~D: #~6,'0X, not #~6,'0X"
                                               operator function actual expected)))))
    (click 250 220)
    (when failures
      (error "Wrong colors: ~{~A~^; ~}" failures))))
