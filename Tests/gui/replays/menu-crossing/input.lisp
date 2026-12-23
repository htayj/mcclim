;; Match first-rplaca/scripts/probe-mcclim-menu-boundaries.sh:103-131.
(defun exercise ()
  (assert (equal (first (xd "getwindowname" *win*)) "McCLIM Menu Boundary Probe"))
  (let ((count (parse-integer (or (fourth *opts*) "40")))
        (pause (or (fifth *opts*) "0")))
    (format t "~&Menu crossing cycles: ~d, delay per move: ~a s~%" count pause)
    (flet ((move (x y) (append (list "mousemove" "--window" *win* x y)
                               (unless (equal pause "0") (list "sleep" pause)))))
      (handler-case
          (apply #'xd "mousemove" "--window" *win* 25 15 "click" "--clearmodifiers" 1 "sleep" "0.2"
                 (loop repeat count append (append (move 25 49) (move 90 15) (move 90 49) (move 25 15))))
        (uiop:subprocess-error (c) (format t "~&XTest exited ~d~%" (uiop:subprocess-error-code c))))))
  (loop repeat 100 while (uiop:process-alive-p *proc*) do (sleep .05))
  (when (uiop:process-alive-p *proc*)
    (format t "~&Post gesture: alive, trying Quit~%")
    (snap "post" t)
    (xd "mousemove" "--window" *win* 25 15 "mousedown" 1 "sleep" "0.2"
        "mousemove" "--window" *win* 25 69 "mouseup" 1)
    (loop repeat 200 while (uiop:process-alive-p *proc*) do (sleep .05))))
