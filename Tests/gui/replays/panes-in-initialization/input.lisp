(in-package "GUI-DRIVER")

(defun lines (event)
  (remove event (uiop:split-string (app-log) :separator '(#\Newline))
          :test-not #'uiop:string-prefix-p))

(defun wait-for-lines (event count)
  (assert (wait-until (lambda () (= count (length (lines event))))) ()
          "~A was not logged ~D times" event count))

(defun green-pixels (name)
  (parse-integer
   (uiop:run-program (list "magick" (path name) "-colorspace" "sRGB" "-type" "TrueColor"
                           "-fill" "black" "+opaque" "#006400"
                           "-fuzz" "0" "-fill" "white" "+opaque" "black"
                           "-format" "%[fx:round(mean*w*h)]" "info:")
                     :output :string)
   :junk-allowed t))

(defun check-window (number)
  (let ((name (format nil "shown-~D" number)))
    (wait-for-lines "PLACE" number)
    (snap name)
    (let ((pixels (green-pixels name)))
      (assert (= (* 280 80) pixels) () "The rectangle has ~D pixels" pixels)))
  (apply #'click (mapcar #'parse-integer
                         (rest (uiop:split-string (first (last (lines "PLACE")))))))
  (wait-for-lines "CLOSED" number)
  (assert (= number (count "FIELD early" (lines "FIELD") :test #'string=))))

(defun exercise ()
  (check-window 1)
  (assert (equal '("CLOSED disowned") (lines "CLOSED")))
  (assert (wait-until (lambda () (and (= 2 (length (lines "PLACE")))
                                      (setf *win* (first (visible-windows)))))))
  (xd "windowfocus" *win*)
  (check-window 2)
  (assert (equal '("CLOSED disowned" "CLOSED disabled") (lines "CLOSED"))))
