(in-package "GUI-DRIVER")

(defun log-lines (prefix)
  (remove prefix (uiop:split-string (app-log) :separator '(#\Newline))
          :test-not #'uiop:string-prefix-p))

(defun place-of-field (number)
  "The place of the field of NUMBER in the window, or NIL if it is out of sight."
  (let ((count (length (log-lines "FIELD"))))
    (click 200 270 .3)
    (enter (format nil "Where ~D" number))
    (wait-until (lambda () (< count (length (log-lines "FIELD"))))))
  (let ((words (rest (uiop:split-string (first (last (log-lines "FIELD")))))))
    (unless (equal words '("hidden"))
      (mapcar #'parse-integer words))))

(defun wheel (button times)
  (move 100 100)
  (loop repeat times do (xd "click" button))
  (settle))

(defun pane-difference (picture other)
  "The number of pixels that differ in the dialog pane, which is above the interactor."
  (parse-integer
   (uiop:run-program (list "magick" (path picture) (path other) "-crop" "400x220+0+0" "+repage"
                           "-colorspace" "sRGB" "-type" "TrueColor"
                           "-compose" "difference" "-composite" "-channel" "RGB"
                           "-separate" "+channel" "-evaluate-sequence" "max"
                           "-threshold" "0" "-precision" "12"
                           "-format" "%[fx:round(mean*w*h)]" "info:")
                     :output :string)))

(defun expect-as-repainted (picture)
  ;; Not at a field, which would be highlighted.
  (move 200 270)
  (settle)
  (snap picture)
  (let ((count (length (log-lines "REPAINTED")))
        (other (format nil "~A-repainted" picture)))
    (click 200 270 .3)
    (enter "Repaint")
    (wait-until (lambda () (< count (length (log-lines "REPAINTED")))))
    (snap other)
    (let ((difference (pane-difference picture other)))
      (unless (zerop difference)
        (error "~A: ~D pixels are not as after a repaint" picture difference)))))

(defun change-field (number text)
  (apply #'click (place-of-field number))
  (settle)
  (key text)
  (key "Return")
  (settle))

(defun exercise ()
  (settle)
  (snap "opened")
  (unless (place-of-field 0)
    (error "The first field is out of sight"))
  (when (place-of-field 29)
    (error "The last field is in sight, so nothing scrolls"))
  (wheel "5" 60)
  (snap "scrolled")
  (let ((place (place-of-field 29)))
    (unless place
      (error "The wheel has not reached the last field"))
    (apply #'click place)
    (settle)
    (key "7")
    (key "Return")
    (wait-until (lambda ()
                  (uiop:string-suffix-p (first (last (log-lines "VALUES"))) " 28 7")))
    (unless (uiop:string-suffix-p (first (last (log-lines "VALUES"))) " 28 7")
      (error "The last field has not taken the 7: ~A" (first (last (log-lines "VALUES"))))))
  (expect-as-repainted "answered")
  (change-field 24 "3")
  (expect-as-repainted "answered-in-between")
  (wheel "4" 60)
  (change-field 0 "5")
  (expect-as-repainted "answered-at-the-beginning")
  (when (zerop (pane-difference "answered" "answered-in-between"))
    (error "The comparison does not see that a field has changed"))
  (enter "Leave"))
