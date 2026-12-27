(in-package "GUI-DRIVER")

(defun exercise ()
  (settle)
  (move 100 25)
  (loop for (button value) in '((5 "TWO") (5 "THREE") (4 "TWO") (4 "ONE"))
        for number from 1
        do (xd "click" button)
           (assert (wait-until
                    (lambda ()
                      (let ((lines (remove "VALUE " (uiop:split-string (app-log)
                                                                       :separator '(#\Newline))
                                           :test-not #'uiop:string-prefix-p)))
                        (and (= number (length lines))
                             (equal (first (last lines)) (format nil "VALUE ~A" value))))))
                   () "The wheel does not choose ~A" value))
  (click 150 75)
  (wait-for-log "ENDED"))
