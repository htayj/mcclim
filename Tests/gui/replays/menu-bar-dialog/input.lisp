(in-package "GUI-DRIVER")

(defun log-lines (start)
  (remove-if-not (lambda (line) (uiop:string-prefix-p start line))
                 (uiop:split-string (app-log) :separator '(#\Newline))))

(defun place (name)
  (mapcar #'parse-integer (rest (uiop:split-string (first (log-lines (format nil "~A " name)))))))

(defun bar-picture (name place)
  "Cut the menu bar out of the picture NAME."
  (destructuring-bind (x1 y1 x2 y2) place
    (let ((bar (format nil "~A-bar" name)))
      (uiop:run-program (list "magick" (path name) "-crop"
                              (format nil "~Dx~D+~D+~D" (- x2 x1) (- y2 y1) x1 y1)
                              "+repage" (path bar)))
      bar)))

(defun click-item (place)
  (destructuring-bind (x1 y1 x2 y2) place
    (click (floor (+ x1 x2) 2) (floor (+ y1 y2) 2))
    (away)
    (settle)))

(defun exercise ()
  (settle)
  (enter "Places")
  (wait-for-log "ASK ")
  (away)
  (settle)
  (snap "before")
  (let* ((bar (place "BAR")) (item (place "COUNT"))
         (before (bar-picture "before" bar)))
    (flet ((check-bar (name)
             (snap name)
             (let ((difference (diff before (bar-picture name bar))))
               (assert (zerop difference) () "~D pixels of the menu bar differ in ~A"
                       difference name))))
      (enter "Ask")
      (settle)
      (check-bar "open")
      (assert (plusp (diff "before" "open")) () "No dialog was opened")
      (click-item item)
      (check-bar "clicked")
      (key "ctrl+bracketleft")
      (wait-for-log "RETURNED 1")
      (settle)
      (check-bar "closed")
      (assert (null (log-lines "COUNTED")) () "The menu bar answered under the dialog")
      (click-item item)
      (wait-for-log "COUNTED")
      (assert (= 1 (length (log-lines "COUNTED")))))
    (enter "Leave")))
