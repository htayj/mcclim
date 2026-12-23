(in-package "GUI-DRIVER")

(defun white-image (name &rest operations)
  (uiop:run-program (append '("magick" "-size" "60x40" "xc:white") operations
                            (list (path name)))))

(defun check-arguments ()
  (assert (member *arguments* '(("one" "2") ("three")) :test #'equal) ()
          "*ARGUMENTS* is ~S, not a line of the file runs" *arguments*))

(defun check-diff ()
  (white-image "gray")
  (white-image "gray-square" "-fill" "gray50" "-draw" "rectangle 5,5 14,14")
  (white-image "red-square" "-fill" "red" "-draw" "rectangle 5,5 14,14")
  (loop for (reference image expected)
          in '(("gray" "red-square" 100) ("red-square" "gray" 100)
               ("gray" "gray-square" 100) ("gray-square" "gray" 100)
               ("gray" "gray" 0) ("red-square" "red-square" 0))
        for actual = (diff reference image)
        unless (= actual expected)
          collect (list reference image actual expected) into failures
        finally (assert (null failures) () "Wrong DIFF results: ~S" failures)))

(defun exercise ()
  (click 550 250)
  (wait-for-log "PROBE stopped")
  (let ((failures (loop for check in '(check-arguments check-diff)
                        for message = (handler-case (progn (funcall check) nil)
                                        (error (condition) (princ-to-string condition)))
                        when message collect message)))
    (when failures
      (error "~{~A~^; ~}" failures))))
