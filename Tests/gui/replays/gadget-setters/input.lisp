(in-package "GUI-DRIVER")

(defun places (event &optional (number 1))
  "The numbers that the application logged with EVENT for the NUMBERth time."
  (flet ((lines ()
           (remove (format nil "~A " event)
                   (uiop:split-string (app-log) :separator '(#\Newline))
                   :test-not #'uiop:string-prefix-p)))
    (assert (wait-until (lambda () (<= number (length (lines))))) () "No ~A" event)
    (mapcar #'parse-integer (rest (uiop:split-string (nth (1- number) (lines)))))))

(defun ink-pixels (name color)
  (parse-integer
   (uiop:run-program (list "magick" (path name) "-colorspace" "sRGB" "-type" "TrueColor"
                           "-fuzz" "40%" "-fill" "black" "+opaque" color
                           "-fuzz" "0" "-fill" "white" "+opaque" "black"
                           "-format" "%[fx:round(mean*w*h)]" "info:")
                     :output :string)
   :junk-allowed t))

(defun colors-around (name x y)
  "How many colors the picture NAME has in a small square around X and Y."
  (parse-integer
   (uiop:run-program (list "magick" (path name)
                           "-crop" (format nil "30x30+~D+~D" (- x 15) (- y 15))
                           "-format" "%k" "info:")
                     :output :string)
   :junk-allowed t))

(defun click-button (places index)
  (apply #'click (subseq places (+ 2 (* 2 index)) (+ 4 (* 2 index)))))

(defun step-to (places event name)
  "Press Next, which is at one of PLACES, and return the places after EVENT."
  (click-button places 1)
  (let ((new-places (places event)))
    (away)
    (snap name)
    (assert (equal (subseq places 0 2) (subseq new-places 0 2)) ()
            "~A changed the size of the window" event)
    new-places))

(defun exercise ()
  (let* ((shown (places "SHOWN"))
         (ink (progn (away) (snap "shown") (step-to shown "INK" "ink")))
         (turned (step-to ink "TURNED" "turned"))
         (other (step-to turned "OTHER" "other")))
    (assert (< 1 (colors-around "shown" (elt shown 10) (elt shown 11))) ()
            "The vertical slider is not visible")
    (assert (equal shown ink) () "Another ink moved the panes")
    (assert (zerop (ink-pixels "shown" "red")))
    (assert (plusp (ink-pixels "ink" "red")) () "The first line is not red")
    (assert (plusp (diff "ink" "turned")) () "The box and the slider were not turned")
    (assert (/= (elt ink 8) (elt turned 8)) () "The box kept its width")
    (assert (/= (elt turned 12) (elt other 12)) () "The editor kept its width")
    (assert (plusp (diff "turned" "other")))
    (click-button other 2)
    (let ((made-so (places "SHOWN" 2)))
      (settle)
      (assert (wait-until (lambda () (setf *win* (first (visible-windows))))) ()
              "No second window")
      (away)
      (snap "made-so")
      (let ((difference (diff "other" "made-so")))
        (click-button made-so 2)
        (assert (equal other made-so) () "Places ~S, made so ~S" other made-so)
        (assert (zerop difference) () "~D pixels differ from a frame made so" difference)))))
