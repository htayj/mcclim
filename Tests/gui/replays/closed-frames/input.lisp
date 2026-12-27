(in-package "GUI-DRIVER")

(defun log-line (prefix)
  (wait-for-log prefix)
  (find prefix (uiop:split-string (app-log) :separator '(#\Newline))
        :test #'uiop:string-prefix-p))

(defun window-named (name)
  (or (wait-until (lambda () (first (xd "search" "--onlyvisible" "--name" name))))
      (error "There is no window ~A" name)))

(defun press (window name)
  (destructuring-bind (x y)
      (last (uiop:split-string (log-line (format nil "PLACE ~A " name))) 2)
    (xd "mousemove" "--window" window x y "sleep" ".1" "click" 1)
    (settle)))

(defun exercise ()
  (let ((open (window-named "^Open$")))
    (loop for number from 1 to 20
          do (log-line (format nil "OPEN ~D" number))
             (let ((window (window-named "^Closed$")))
               (xd "windowfocus" window)
               (settle)
               (press window "field")
               (press window "close")
               (log-line (format nil "CLOSED ~D" number))
               (settle)))
    (let ((alive (parse-integer (log-line "ALIVE ") :start 6)))
      (format t "~&ALIVE ~D~%" alive)
      (press open "quit")
      ;; SBCL scans stacks conservatively, so one or two can be left.
      (assert (<= alive 3) () "~D of 20 closed frames are still in use" alive))))
