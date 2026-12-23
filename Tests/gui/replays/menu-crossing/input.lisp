(in-package "GUI-DRIVER")

(defun cross-headings (cycles pause)
  (flet ((step-to (x y)
           (append (list "mousemove" "--window" *win* x y)
                   (unless (equal pause "0") (list "sleep" pause)))))
    (apply #'xd "mousemove" "--window" *win* 25 15 "click" "--clearmodifiers" 1
           "sleep" "0.2"
           (loop repeat cycles
                 append (step-to 25 49)
                 append (step-to 90 15)
                 append (step-to 90 49)
                 append (step-to 25 15)))))

(defun quit-from-menu ()
  (xd "mousemove" "--window" *win* 25 15 "mousedown" 1 "sleep" "0.2"
      "mousemove" "--window" *win* 25 69 "mouseup" 1))

(defun exercise ()
  (assert (equal (first (xd "getwindowname" *win*)) "McCLIM Menu Boundary Probe"))
  (cross-headings (parse-integer (or (first *arguments*) "40"))
                  (or (second *arguments*) "0"))
  (wait-until (lambda () (not (app-alive-p))) :timeout 5)
  (assert (app-alive-p) () "The application ended while the pointer crossed the menus")
  (snap "crossed" t)
  (quit-from-menu)
  (wait-for-log "MENU-BOUNDARY-PROBE :QUIT")
  (wait-for-log "MENU-BOUNDARY-PROBE :STOPPED"))
