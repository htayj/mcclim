(in-package "GUI-DRIVER")

(defun reports ()
  (loop for line in (uiop:split-string (app-log) :separator '(#\Newline))
        when (uiop:string-prefix-p "GEOMETRY " line)
          collect (read-from-string line t nil :start 9)))

(defun window-geometry ()
  (loop for line in (rest (xd "getwindowgeometry" *win*))
        for numbers = (uiop:split-string (subseq line (+ 2 (position #\: line)))
                                         :separator ", x")
        collect (parse-integer (first numbers))
        collect (parse-integer (second numbers))))

(defun check-geometry (step)
  (let ((number (length (reports))))
    (enter "Report")
    (unless (wait-until (lambda () (< number (length (reports)))))
      (error "No report after ~A" step))
    (let ((known (first (last (reports))))
          (real (window-geometry)))
      (format t "~&~A: frame ~S, window ~S~%" step known real)
      (assert (equal known real) () "The frame does not know its place and size after ~A" step))))

(defun wait-times (count)
  (unless (wait-until (lambda ()
                        (= count (count "WAITED" (uiop:split-string (app-log)
                                                                    :separator '(#\Newline))
                                        :test #'string=))))
    (error "The application still waits"))
  (settle))

(defun exercise ()
  (check-geometry "opening")
  ;; The application handles both changes only after the second one.
  (loop for (name . action) in `(("a move and a resize"
                                  "windowmove" ,*win* 300 220 "windowsize" ,*win* 500 360)
                                 ("a resize and a move"
                                  "windowsize" ,*win* 450 320 "windowmove" ,*win* 200 150))
        for count from 1
        do (xd "type" "--delay" 14 "Wait")
           (run-xdotool '("key" "Return"))
           (unless (wait-until (lambda ()
                                 (<= count (count "WAITING" (uiop:split-string
                                                             (app-log) :separator '(#\Newline))
                                                  :test #'string=))))
             (error "The application does not wait"))
           (run-xdotool action)
           (wait-times count)
           (check-geometry name))
  (enter "Quit")
  (wait-for-log "STOPPED"))
