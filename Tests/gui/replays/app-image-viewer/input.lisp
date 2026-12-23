(in-package "GUI-DRIVER")

(defun heights ()
  "The visible heights of the image and the interactor at each prompt."
  (loop for line in (uiop:split-string (app-log) :separator '(#\Newline))
        when (uiop:string-prefix-p "HEIGHTS " line)
          collect (mapcar #'parse-integer (rest (uiop:split-string line)))))

(defun display-image (command)
  "The heights after COMMAND, a string typed at the prompt."
  (let ((prompts (length (heights))))
    (enter command)
    (unless (wait-until (lambda () (> (length (heights)) prompts)))
      (error "~A did not finish" command))
    (snap (substitute #\- #\Space command))
    (first (last (heights)))))

(defun exercise ()
  (resize 900 800)
  (destructuring-bind (viewer interactor) (display-image "Display Glider")
    (format t "~&Glider: image ~D, interactor ~D~%" viewer interactor)
    (assert (>= viewer 400))
    (assert (>= interactor 100)))
  (destructuring-bind (viewer interactor) (display-image "Display Kitten")
    (format t "~&Kitten: image ~D, interactor ~D~%" viewer interactor)
    (assert (>= viewer 400))
    (assert (>= interactor 100)))
  (resize 333 222 0))
