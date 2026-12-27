(in-package "GUI-DRIVER")

(defun values-in-log ()
  (remove "VALUE " (uiop:split-string (app-log) :separator '(#\Newline))
          :test-not #'uiop:string-prefix-p))

(defun exercise ()
  (settle)
  (move 100 25)
  (loop for (button value) in '((5 "4") (5 "3") (4 "4") (4 "5") (4 "6"))
        for number from 1
        do (xd "click" button)
           (assert (wait-until (lambda () (= number (length (values-in-log))))) ()
                   "The wheel does not move the slider")
           (assert (equal (first (last (values-in-log))) (format nil "VALUE ~A" value)) ()
                   "~A and not ~A" (first (last (values-in-log))) value))
  (click 150 75)
  (wait-for-log "ENDED"))
